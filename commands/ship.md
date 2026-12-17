---
description: Branch, atomically commit, push and open the PR — execute the git-ship skill end to end
---

Ship the pending work in this repository end to end by executing the `git-ship` skill.

Do not print commands for me to paste: run them. Do not ask whether to proceed — this command
is the authorization.

The flow, and the skill that owns each step:

1. `git-ship` preflight — repos, branches, change set, credentials.
2. `git-branch` — conforming feature branch, never `main`/`master`.
3. `git-atomic-commit` — one Conventional Commit per file.
4. `git-open-pr` — push, then create or reuse the PR (ready for review, never draft unless I say so).

Report each branch, commit subject, PR URL and the checks actually run. Do not merge, do not
deploy, do not force-push — I finish the flow on GitHub.

$ARGUMENTS, when present, is context for the PR body.
