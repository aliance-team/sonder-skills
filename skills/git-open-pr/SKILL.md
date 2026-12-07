---
name: git-open-pr
description: >-
  Turn a finished, committed branch into an open pull request. Use when the user says "open the
  PR", "push and open a PR", "raise the PR", or when another skill reaches its PR step. Pushes
  first through the transport that actually works, reuses an existing open PR for the branch,
  and never merges, force-pushes, or opens a second PR.
license: MIT
metadata:
  pairs_with: git-ship, git-branch, git-atomic-commit, git-pr-flow
  requires: git, gh (or an SSH key, or a terminal that can prompt), a GitHub remote
---

# Open PR

Contract: **the branch is pushed, or a PR is open, or the exact blocker is reported.** Nothing
else. Merging belongs to the human; stacking belongs to `git-pr-flow`.

## Procedure

1. Confirm the branch is not protected and is not empty:

   ```
   git -C <repo> branch --show-current
   git -C <repo> log --oneline @{u}..HEAD 2>/dev/null | head -20
   ```

2. Write the body once, to a file:

   ```bash
   cat > /tmp/opencode/pr-<repo>.md <<'BODY'
   ## What
   <what changed, in behaviour terms>

   ## Why
   <the problem it solves>

   ## Verification
   <commands actually run and their real results>

   ## Not included
   <files left untouched, follow-ups, deploy steps>
   BODY
   ```

3. Push and open, with the transport-selecting helper:

   ```bash
   ( cd <repo> && TITLE="<type>(<scope>): <subject>" BODY_FILE=/tmp/opencode/pr-<repo>.md \
       bash ~/.agents/skills/git-pr-flow/scripts/pr-anywhere.sh <literal-branch> )
   ```

   The script pushes **before** attempting the PR, so a failed push never produces a PR. It
   reuses an open PR for the head branch and refuses `main`/`master`.

4. Read the output:

   | Output | Meaning | Next |
   |---|---|---|
   | `PR <url>` | already open | reuse it, report the URL, done |
   | `via ssh` / `via gh` + `PR <url>` | pushed and created | report, done |
   | `via interactive` | needs a terminal prompt | report that one command, stop this repo |
   | non-zero exit | push or PR failed | report the error once, stop this repo |

## Rules

- **Literal branch name.** The guard reads raw command text; `$BR` fails the branch check even
  with a correct value. Pass the literal string.
- **`gh` has no path flag.** Confine it in a subshell (`( cd <repo> && gh … )`), never a bare
  `cd` that leaks into the next command.
- **Ready for review by default.** `--draft` only when the user says draft.
- **Never** force-push, `--amend` a pushed commit, merge, or tag. If the branch needs rebasing,
  report it.
- **Idempotent.** Re-running must print the existing PR instead of creating a second one.

Default body sections are `What / Why / Verification / Not included`; drop a section only when
it would be empty, and never invent verification results.
