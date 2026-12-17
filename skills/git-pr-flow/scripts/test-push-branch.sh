#!/usr/bin/env bash
# test-push-branch.sh — offline test for push-branch.sh.
#
# No gh, no network: a local bare repo stands in for origin, so the test proves
# the contract that matters after a failed push — exit non-zero and print NO
# pull-request command — plus the successful path, the probe and the protected
# branch refusal.
set -uo pipefail

script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
tmp=$(mktemp -d /tmp/opencode/batch-push-test.XXXXXX)
trap 'rm -rf "$tmp"' EXIT

pass=0

run() {
  local want="$1" label="$2" out="$tmp/out" err="$tmp/err" code
  shift 2
  set +e
  "$@" >"$out" 2>"$err"
  code=$?
  set -e
  if [ "$code" -ne "$want" ]; then
    echo "FAIL  $label: expected exit $want, got $code" >&2
    sed 's/^/      /' "$out" >&2
    sed 's/^/      /' "$err" >&2
    exit 1
  fi
  pass=$((pass + 1))
}

expect_contains() {
  local file="$1" needle="$2" label="$3"
  if ! grep -qF -- "$needle" "$file"; then
    echo "FAIL  $label: output is missing '$needle'" >&2
    sed 's/^/      /' "$file" >&2
    exit 1
  fi
  pass=$((pass + 1))
}

expect_absent() {
  local file="$1" needle="$2" label="$3"
  if grep -qF -- "$needle" "$file"; then
    echo "FAIL  $label: output must not contain '$needle'" >&2
    sed 's/^/      /' "$file" >&2
    exit 1
  fi
  pass=$((pass + 1))
}

git init -q --bare "$tmp/origin.git"
git init -q "$tmp/work"
cd "$tmp/work"
git config user.name "push test"
git config user.email "push-test@example.invalid"
git remote add origin "$tmp/origin.git"
printf 'one\n' > file.txt
git add -- file.txt
git commit -q -m "chore: initial"
git switch -q -c feat-test
printf 'two\n' >> file.txt
git add -- file.txt
git commit -q -m "feat: second"

# 1. Successful push proves the head and hands back the PR command.
run 0 "successful push" "$script_dir/push-branch.sh" feat-test
expect_contains "$tmp/out" "OK    origin/feat-test" "successful push"
expect_contains "$tmp/out" "gh pr create --base main --head feat-test" "successful push"
local_tip=$(git rev-parse feat-test)
remote_tip=$(git ls-remote --heads origin refs/heads/feat-test | cut -f1)
if [ "$local_tip" != "$remote_tip" ]; then
  echo "FAIL  successful push: remote head $remote_tip != local $local_tip" >&2
  exit 1
fi
pass=$((pass + 1))

# 2. A rejected push exits 1 and prints no PR command at all.
git remote set-url --push origin "$tmp/missing.git"
run 1 "rejected push" "$script_dir/push-branch.sh" feat-test
expect_contains "$tmp/err" "no pull request command printed" "rejected push"
expect_absent "$tmp/out" "gh pr create" "rejected push"
expect_absent "$tmp/err" "gh pr create --base" "rejected push"
git remote set-url --push origin "$tmp/origin.git"

# 3. Protected branches are refused before any git write.
run 2 "protected branch" "$script_dir/push-branch.sh" main
expect_contains "$tmp/err" "protected branch" "protected branch"

# 4. --probe proves a write and leaves no ref behind.
run 0 "write probe" "$script_dir/push-branch.sh" feat-test --probe
expect_contains "$tmp/out" "write transport proven" "write probe"
leftovers=$(git ls-remote --heads origin '_push-probe-*' | wc -l | tr -d ' ')
if [ "$leftovers" != "0" ]; then
  echo "FAIL  write probe: $leftovers probe ref(s) left on the remote" >&2
  exit 1
fi
pass=$((pass + 1))

# 5. --dry-run prints the command and changes nothing.
git switch -q -c feat-dry
printf 'three\n' >> file.txt
git add -- file.txt
git commit -q -m "feat: third"
run 0 "dry run" "$script_dir/push-branch.sh" feat-dry --dry-run
expect_contains "$tmp/out" "dry-run" "dry run"
if git ls-remote --heads origin refs/heads/feat-dry | grep -q .; then
  echo "FAIL  dry run: feat-dry reached the remote" >&2
  exit 1
fi
pass=$((pass + 1))

# 6. Missing local branch is a usage error, not a push attempt.
run 2 "missing branch" "$script_dir/push-branch.sh" no-such-branch
expect_contains "$tmp/err" "does not exist" "missing branch"

echo "OK    push-branch: $pass assertions passed"
