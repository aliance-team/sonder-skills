#!/usr/bin/env bash
# Portable push + PR handoff.
#
# Works on a machine with no ssh key, no gh login and no git config: it picks
# the first transport that can actually reach GitHub, and when nothing is
# preconfigured it falls back to plain HTTPS so git prompts for the credentials
# itself (username + personal access token) on the terminal.
#
#   pr-anywhere.sh [branch]
#
# Exit: 0 ok, 1 push/PR failed, 2 refused.
set -uo pipefail

branch=${1:-$(git rev-parse --abbrev-ref HEAD)}
base=${BASE:-$(git symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null | sed 's#^origin/##')}
[ "$base" = "$branch" ] && base=
if [ -z "$base" ]; then
  for candidate in main master; do
    git show-ref --verify --quiet "refs/remotes/origin/$candidate" && { base=$candidate; break; }
  done
fi
base=${base:-main}

case "$branch" in
  main|master) echo "refusing protected branch '$branch'" >&2; exit 2 ;;
esac

origin=$(git remote get-url origin 2>/dev/null) || { echo "no 'origin' remote" >&2; exit 2; }
slug=$(printf '%s' "$origin" | sed -E 's#^(git@|ssh://git@|https://)github\.com(-[A-Za-z0-9._-]+)?[:/]##; s#\.git$##')

# 1. ssh with a key already in the agent: no prompt, no config.
if ssh -o BatchMode=yes -o ConnectTimeout=5 -T git@github.com 2>&1 | grep -qi 'successfully authenticated'; then
  via=ssh
  url=git@github.com:$slug.git
  cred=()
# 2. gh already logged in: token over HTTPS, still no prompt.
elif gh auth status >/dev/null 2>&1; then
  via=gh
  url=https://github.com/$slug.git
  cred=(-c credential.helper= -c 'credential.helper=!gh auth git-credential')
# 3. nothing configured: git prompts on the terminal. Manual, but portable.
else
  via=interactive
  url=https://github.com/$slug.git
  cred=(-c credential.helper=)
fi

echo "via $via ($slug, branch $branch -> base $base)"
GIT_TERMINAL_PROMPT=1 git "${cred[@]}" push "$url" "$branch" || exit 1

# Give the branch a normal upstream only when origin already points at the URL
# we pushed, so `git status` never records a bare URL as its tracking ref.
if [ "$(git remote get-url --push origin 2>/dev/null)" = "$url" ]; then
  git branch --set-upstream-to="origin/$branch" "$branch" >/dev/null 2>&1
fi

if gh auth status >/dev/null 2>&1; then
  existing=$(gh pr list --head "$branch" --state open --json url --jq '.[0].url // empty')
  if [ -n "$existing" ]; then
    echo "PR $existing"
    exit 0
  fi
  gh pr create --base "$base" --head "$branch" \
    --title "${TITLE:-$(git log -1 --pretty=%s)}" \
    ${BODY_FILE:+--body-file "$BODY_FILE"} ${BODY_FILE:---fill} || exit 1
  exit 0
fi

# No gh: the push landed, so hand over the compare URL. Title and body are
# prefilled from the last commit message when the caller passes nothing.
echo "OPEN https://github.com/$slug/compare/$base...$branch?expand=1"
echo "no gh login on this machine: open the URL above to create the PR"
