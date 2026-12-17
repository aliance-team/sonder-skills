---
name: git-ship
description: >-
  Ship finished work from a dirty tree to open pull requests in one pass, without asking
  permission and without handing back commands the user must run. Use whenever the user says
  "commit and push", "branch commit and PR", "ship it", "open the PRs", or points at work that is
  already done. Multi-repo is the normal case. Orchestrates git-branch, git-atomic-commit and
  git-open-pr; it owns the flow, not their rules.
license: MIT
metadata:
  pairs_with: git-branch, git-atomic-commit, git-open-pr, git-pr-flow
  requires: git, gh (or ssh), write access to the target branch
---

# Ship

`commit and push` and `branch commit and PR` are **authorization to execute**. The failure this
skill exists to kill is the confident, complete, useless answer: a perfect paste-ready block
followed by "say the word and I'll run it" — after the user already said it.

It is the **controller**. The rules for cutting a branch, splitting commits and opening a PR
live in three separate skills; this document only sequences them, carries state between them,
and reports the result.

Invoked as `/ship`, this is the procedure. The command's wording ("do not print commands for me
to paste: run them") is the same contract.

## The flow

| # | Step | Owner | Carries forward |
|---|---|---|---|
| 0 | Preflight: repos, branches, change set, auth | this skill | repo list, file list |
| 1 | Branch each repo onto a conforming branch | `git-branch` | branch name per repo |
| 2 | One Conventional Commit per file | `git-atomic-commit` | commit SHAs and subjects |
| 3 | Push, then open or reuse the PR | `git-open-pr` | PR URL per repo |
| 4 | Report evidence and stop | this skill | — |

Load each skill at its step. Do not restate its rules here; if a rule is wrong, it is wrong in
one place.

## Phase 0 — Preflight (one batched call)

For each repo in scope:

```
git -C <repo> rev-parse --show-toplevel
git -C <repo> branch --show-current
git -C <repo> remote -v | head -2
git -C <repo> status --short
git -C <repo> log --oneline @{u}..HEAD
```

Once: `gh auth status`.

Decide from the output:

- **Change set** = files this session created or edited, taken from the session's own edits.
  Never infer it from `git status`: a dirty tree often also holds a parallel session's work.
- **Repo set** = the git toplevel of every path in the change set. A monorepo change and a
  sibling site change are two ships in one pass.
- A `status` entry outside the change set is **not yours**. Leave it; name it in the report.

**Resolving the scope word.** "This repo", "only this repo", "ship this" means the repo whose
`git diff` the user is looking at — the changes they can see on screen. That diff is the change
set, and its toplevel is the repo set. Another dirty repo is not in scope unless the user names
it; mention it in one line and move on.

Conversation recency is not a signal: where the session edited most recently has nothing to do
with which diff is on the user's screen.

If `gh auth status` fails, still branch, commit and push; report the PR step as blocked once.

## Phase 1 — Branch

Use `git-branch`. Per repo, it returns `branch <name> (created|reused)`. Never commit on
`main`/`master`; if the switch fails, stop that repo and keep the others moving.

## Phase 2 — Commit

Use `git-atomic-commit`: one file per commit, Conventional Commits, sequential in one shell
(parallel git calls collide on `.git/index.lock`; on a lock, `sleep 2` and retry that file once).
A `test(...)` change stays its own commit; a docblock tweak inside a test file belongs to that
test commit, not to a config commit.

If a commit boundary turns out wrong after it is pushed, report the defect and the local fix.
Do not force-push to beautify history.

## Phase 3 — Push and PR

Use `git-open-pr` per repo. A rejected push stops that repo before the PR step. An already open
PR is reused, never duplicated.

## Phase 4 — Report

One message, evidence only, per repo:

```
repo      <path>
branch    <name>
commits   <sha> <subject>  (one line each)
pr        <url> (<state>)
checks    <command> -> <result>
left      <files not touched, and why>
pending   <merge | deploy | force-push — outside this session>
```

Then stop. Do not ask whether to merge.

## Fail closed, not closed-minded

| Situation | Action |
|---|---|
| No change set | say so and stop; do not invent commits |
| Unrelated dirty files | commit only yours, name theirs |
| Protected branch, switch refused | report that repo; do not commit on `main` |
| Credential denial | report once with the exact command; never retry |
| Push rejected (non-fast-forward) | report; never force |
| `gh` unauthenticated | ship the branch, report the PR command |
| Guard refused a command | read the reason, change the command shape (literal name, split the line), retry once |
| Scope word has no path anchor and two repos are dirty | preflight both, ask once in that same message; never choose by conversation recency |
| A commit touches more than one file | the commit is wrong by definition — `git reset --soft <base>` and redo through `git-atomic-commit` |

A genuine blocker is stated once. Everything else is executed. Never end a ship with a question
the user already answered.

## Failure log

Every entry is a ship that had to be undone. Read before starting.

| Date | Symptom | Root cause | Rule that now prevents it |
|---|---|---|---|
| 2026-12-09 | Shipped the API monorepo while the user meant the sibling website repo; a commit landed on `main` and had to be reset | The scope word "only this repo" was resolved from the repo of the last forty turns instead of the paths in the user's message and SCM screenshot (`assets/`, `utils/`, `index.php`) | Phase 0 *Resolving the scope word*: paths on screen outrank recency; two anchors absent → ask once before writing |
| 2026-12-09 | A five-file feature landed as one commit; every commit had `files>1` | Hand-grouping by "logical unit" instead of delegating the split | Phase 2 defers to `git-atomic-commit`; the `files=1` verification loop is part of the report, not optional |
