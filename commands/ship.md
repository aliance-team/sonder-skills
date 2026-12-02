---
description: Branch, atomically commit, push and open the PR for the pending work
---

Ship the pending work in this repository end to end. Do not print commands for me
to paste: run them.

1. Inspect `git status --short`, the current branch, and any local commits the
   remote does not have.
2. If the branch is `main` or `master`, create one that follows the convention in
   AGENTS.md: `<prefix>/<type>-<short-description>`. Never branch off a dirty tree
   you do not own — report unrelated modifications instead of committing them.
3. One Conventional Commit per file (see the `git-atomic-commit` skill). Never
   `git add -A`, never `--amend`, never `--force`.
4. Push and open the PR with:

   bash ~/.agents/skills/git-pr-flow/scripts/pr-anywhere.sh

   It selects ssh, the gh credential helper, or an interactive prompt, pushes
   first, and only then creates the PR. Do not hand-roll `git push` plus
   `gh pr create`: a failed push must never reach the PR step.
5. If the script prints `via interactive`, stop and hand me that single command.
   A password prompt needs a terminal and I have none.
6. Report the branch, each commit subject, and the PR URL. Do not merge, do not
   mark ready, do not deploy — I finish the flow on GitHub.

$ARGUMENTS, when present, is context for the PR body.
