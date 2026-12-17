#!/usr/bin/env bash
# lib/transport.sh — classify a failed git transport and name the fix.
#
# Sourced by preflight.sh and push-branch.sh. Read-only: it inspects local
# state and a captured stderr file, never contacts a remote and never edits a
# config. Keeping the classification in one place is what stops the flow from
# answering "Permission denied (publickey)" with a wrong remedy.
#
# Two failures cost the most time in a batch run:
#   1. `Permission denied (publickey)` — reported as if the branch were wrong.
#   2. `Head sha can't be blank ... No commits between main and <branch>` —
#      emitted by `gh pr create` AFTER a push failed, hiding the auth error.
set -uo pipefail

# github_slug <push-url> -> owner/repo (empty when unrecognizable)
github_slug() {
  printf '%s' "${1:-}" \
    | sed -E 's#^(git@[^:]+:|ssh://[^/]+/|https?://[^/]+/)##; s#\.git$##; s#/*$##'
}

# transport_class <stderr-file> -> no-agent | publickey | https-credential |
#                                   network | not-found | unknown
transport_class() {
  local err="$1"
  if grep -qi 'create or update workflow' "$err" 2>/dev/null; then
    # The push authenticated fine; the credential is simply not allowed to
    # write .github/workflows/*. A token without `workflow` scope fails here and
    # nowhere else, so it must not be reported as a transport failure.
    printf 'workflow-scope'
  elif grep -qi 'permission denied (publickey)' "$err" 2>/dev/null; then
    if [ -z "${SSH_AUTH_SOCK:-}" ] || ! ssh-add -l >/dev/null 2>&1; then
      printf 'no-agent'
    else
      printf 'publickey'
    fi
  elif grep -qi 'could not read Username\|Authentication failed\|403 Forbidden\|invalid username or password' "$err" 2>/dev/null; then
    printf 'https-credential'
  elif grep -qi 'could not resolve hostname\|connection timed out\|network is unreachable\|temporary failure in name resolution' "$err" 2>/dev/null; then
    printf 'network'
  elif grep -qi 'repository not found\|does not appear to be a git repository\|could not read from remote' "$err" 2>/dev/null; then
    printf 'not-found'
  else
    printf 'unknown'
  fi
}

# transport_cause <class> -> one line naming what actually failed
transport_cause() {
  case "$1" in
    no-agent)         printf 'no ssh-agent key is loaded in this shell (agent unset or empty), so SSH has nothing to present' ;;
    publickey)        printf 'the ssh-agent key was rejected: not authorized for this repo, or a read-only deploy key' ;;
    workflow-scope)   printf 'the credential authenticated but may not write .github/workflows: its token lacks the workflow scope' ;;
    https-credential) printf 'the HTTPS credential was rejected or absent' ;;
    network)          printf 'DNS/network failure, not a credential failure' ;;
    not-found)        printf 'the host was reached but the repository is not visible to this identity' ;;
    *)                printf 'unrecognized transport failure; read the error above' ;;
  esac
}

# transport_ssh_fix <class> -> the SSH-side remedy (empty when not applicable)
transport_ssh_fix() {
  case "$1" in
    no-agent)  printf 'eval "$(ssh-agent -s)" && ssh-add ~/.ssh/id_ed25519   # use your own key name, then retry' ;;
    publickey) printf 'ssh-add -l   # confirm GitHub knows the loaded key, or add the right one with ssh-add' ;;
    workflow-scope) printf 'gh auth refresh -s workflow   # interactive browser/device login, then retry; or push with an SSH key' ;;
    *)         printf '' ;;
  esac
}
