#!/usr/bin/env bash
# push-branch.sh — push ONE branch, prove the remote head, and only then hand
# back (or run) the `gh pr create` command.
#
# Fail-closed: a rejected push exits 1 and prints NO pull-request command.
# `gh pr create` against an unpushed branch fails with
#   Head sha can't be blank, Base sha can't be blank,
#   No commits between main and <branch>, Head ref must be a branch
# which reads like a branch problem and hides the transport error. That
# confusion is the single most expensive step in this flow, so it is made
# impossible here: the head is verified on the remote before any PR step.
#
# A read check is not a write check: `git ls-remote` can pass while pushes are
# denied (read-only deploy key, branch protection). Use --probe for a real
# write proof; it creates and deletes a throwaway ref and touches no branch.
#
# usage:
#   push-branch.sh <branch> [--base main] [--via auto|ssh|gh]
#                           [--title "..."] [--body-file FILE]
#                           [--create-pr] [--probe] [--dry-run]
#
# --via gh uses the already-authenticated gh token over HTTPS. That is a
# credential-path change, so it is never automatic: `auto` follows the origin
# push URL and only reports the gh option when ssh fails.
#
# exit: 0 pushed (or probe passed), 1 transport/PR failure, 2 usage.
set -uo pipefail

script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
. "$script_dir/lib/transport.sh"

branch=""
base="main"
via="auto"
title=""
body_file=""
create_pr=0
probe=0
dry_run=0

usage() { awk 'NR>1 && /^#/ {sub(/^# ?/,""); print; next} NR>1 {exit}' "$0"; }

while [ $# -gt 0 ]; do
  case "$1" in
    --base) base="${2:-main}"; shift ;;
    --via) via="${2:-auto}"; shift ;;
    --title) title="${2:-}"; shift ;;
    --body-file) body_file="${2:-}"; shift ;;
    --create-pr) create_pr=1 ;;
    --probe) probe=1 ;;
    --dry-run) dry_run=1 ;;
    --help|-h) usage; exit 0 ;;
    -*) echo "unknown argument: $1" >&2; exit 2 ;;
    *)
      if [ -z "$branch" ]; then branch="$1"; else echo "unexpected argument: $1" >&2; exit 2; fi
      ;;
  esac
  shift
done

[ -n "$branch" ] || { usage >&2; exit 2; }
case "$branch" in
  main|master) echo "FAIL  refusing to push a protected branch ($branch)" >&2; exit 2 ;;
esac
case "$via" in
  auto|ssh|gh) ;;
  *) echo "FAIL  --via must be auto, ssh or gh" >&2; exit 2 ;;
esac

repo=$(git rev-parse --show-toplevel 2>/dev/null) || { echo "FAIL  not inside a git repository" >&2; exit 2; }
cd "$repo"

if [ "$probe" != "1" ]; then
  git rev-parse --verify -q "refs/heads/$branch" >/dev/null \
    || { echo "FAIL  local branch '$branch' does not exist" >&2; exit 2; }
fi

push_url=$(git remote get-url --push origin 2>/dev/null || true)
[ -n "$push_url" ] || { echo "FAIL  origin has no push URL" >&2; exit 2; }
slug=$(github_slug "$push_url")

if [ "$via" = "auto" ]; then
  case "$push_url" in
    git@*|ssh://*) via=ssh ;;
    *) via=https ;;
  esac
fi

export GIT_TERMINAL_PROMPT=0
export SSH_ASKPASS_REQUIRE=never
# BatchMode prevents ssh-askpass from grabbing the keyboard during an unattended
# push. A configured core.sshCommand is preserved and only extended, because git
# appends the host after this string.
if [ -n "$(git config --get core.sshCommand 2>/dev/null || true)" ]; then
  export GIT_SSH_COMMAND="$(git config --get core.sshCommand) -o BatchMode=yes"
elif [ -z "${GIT_SSH_COMMAND:-}" ]; then
  export GIT_SSH_COMMAND="ssh -o BatchMode=yes"
fi

if [ "$via" = "gh" ]; then
  git_url="https://github.com/$slug.git"
  # An empty helper AFTER the real one resets the list and drops it; the reset
  # must come first so only the gh helper is used.
  cred_args=(-c credential.helper= -c credential.helper='!gh auth git-credential')
  note="gh credential helper over HTTPS"
else
  git_url="origin"
  cred_args=()
  note="ssh ($push_url)"
fi

src_ref=$(git rev-parse --verify -q "refs/heads/${branch:-HEAD}" 2>/dev/null || git rev-parse HEAD)
if [ "$probe" = "1" ]; then
  target_ref="refs/heads/_push-probe-$(date +%s)-$$"
else
  target_ref="refs/heads/$branch"
fi

git_argv=(git)
if [ ${#cred_args[@]} -gt 0 ]; then git_argv+=("${cred_args[@]}"); fi

push_argv=("${git_argv[@]}" push --no-verify "$git_url" "$src_ref:$target_ref")

if [ "$dry_run" = "1" ]; then
  printf 'dry-run (%s): ' "$note"
  printf '%q ' "${push_argv[@]}"
  printf '\n'
  exit 0
fi

err_file=$(mktemp "${TMPDIR:-/tmp}/push-branch.XXXXXX")
trap 'rm -f "$err_file"' EXIT

if ! "${push_argv[@]}" >"$err_file" 2>&1; then
  class=$(transport_class "$err_file")
  echo "FAIL  push rejected via $note" >&2
  sed 's/^/      /' "$err_file" >&2
  echo "      cause: $(transport_cause "$class")" >&2
  ssh_fix=$(transport_ssh_fix "$class")
  if [ -n "$ssh_fix" ]; then echo "      fix:   $ssh_fix" >&2; fi
  if [ "$via" != "gh" ] && command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
    echo "      alternative: gh is authenticated, so HTTPS push is available." >&2
    echo "      A credential-path change needs your explicit choice:" >&2
    echo "        git remote set-url --push origin https://github.com/$slug.git" >&2
    echo "        gh auth setup-git" >&2
    echo "        $0 $branch --via gh" >&2
  fi
  echo "FAIL  no pull request command printed: the head never reached the remote" >&2
  exit 1
fi

if [ "$probe" = "1" ]; then
  landed=$("${git_argv[@]}" ls-remote --heads "$git_url" "$target_ref" 2>/dev/null | cut -f1)
  "${git_argv[@]}" push --no-verify "$git_url" --delete "$target_ref" >/dev/null 2>&1 \
    || echo "WARN  could not delete $target_ref; remove it manually" >&2
  if [ "$landed" != "$src_ref" ]; then
    echo "FAIL  probe ref did not land (got '${landed:-<missing>}', expected $src_ref)" >&2
    exit 1
  fi
  echo "OK    write transport proven via $note (probe ref created and deleted)"
  exit 0
fi

# Verify over the SAME transport that carried the push. Reading origin (often
# the ssh URL) after an HTTPS push reports a phantom failure: the head landed,
# ls-remote cannot authenticate, and the run exits 1 for no reason.
local_tip=$(git rev-parse "refs/heads/$branch")
remote_tip=$("${git_argv[@]}" ls-remote --heads "$git_url" "refs/heads/$branch" 2>/dev/null | cut -f1)
if [ "$git_url" = "origin" ]; then
  verified_label="origin/$branch"
else
  verified_label="$branch on $git_url"
fi
if [ "$remote_tip" != "$local_tip" ]; then
  echo "FAIL  $verified_label is '${remote_tip:-<missing>}', expected '$local_tip'" >&2
  echo "FAIL  the push reported success but the ref did not land; do not open a PR" >&2
  exit 1
fi
echo "OK    $verified_label at ${local_tip:0:7}"
if [ "$git_url" != "origin" ]; then
  echo "WARN  origin's push URL is still $push_url; this push used $note only" >&2
  echo "WARN  git status will report no upstream for $branch until that URL is changed" >&2
fi

pr_args=(pr create --base "$base" --head "$branch")
if [ -n "$title" ]; then pr_args+=(--title "$title"); else pr_args+=(--fill); fi
if [ -n "$body_file" ]; then pr_args+=(--body-file "$body_file"); fi

if [ "$create_pr" = "1" ]; then
  # Idempotent: re-running against a branch that already has an open PR must
  # report that PR, not fail with GitHub's "already exists" error and look like
  # a broken push.
  existing=$(gh pr list --head "$branch" --state open --json url --jq '.[0].url // empty' 2>/dev/null || true)
  if [ -n "$existing" ]; then
    echo "OK    pull request already open: $existing"
    exit 0
  fi
  if ! gh "${pr_args[@]}"; then
    echo "FAIL  gh pr create failed after the head landed at ${local_tip:0:7}" >&2
    echo "      the branch is on the remote; rerun only the PR step" >&2
    exit 1
  fi
  exit 0
fi

printf 'ready: '
printf '%q ' gh "${pr_args[@]}"
printf '\n'
