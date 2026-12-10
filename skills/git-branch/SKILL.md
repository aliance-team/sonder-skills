---
name: git-branch
description: >-
  Put work on a conforming feature branch before any commit. Use when a repo is on main/master,
  when the branch name is unclear, when a branch must be reused instead of recreated, or when a
  git command was refused by the guard because of the branch. Covers the naming grammar, the
  protected-branch rule, and the literal-name requirement.
license: MIT
metadata:
  pairs_with: git-ship, git-atomic-commit, git-open-pr
  requires: git 2.23+
---

# Branch

One job: make sure the working tree sits on a feature branch whose name the repository accepts,
without ever committing on `main` or `master`.

## Naming grammar

```
<prefix>/<type>-<short-description>
```

| Part | Value |
|---|---|
| `prefix` | the repository folder name for repo-wide work, or the project directory under `apps/`, `libs/`, `packages/` for project-scoped work |
| `type` | `feat fix chore docs test refactor perf ci build style` |
| `description` | lowercase letters, digits, hyphens; starts with a letter or digit |

Examples: `api.dataemergencia.com/feat-checkout-pipeline`, `dataemergencia/chore-ci-baseline`.

## Procedure

1. Read the state:

   ```
   git -C <repo> branch --show-current
   git -C <repo> rev-parse --verify HEAD
   ```

2. If already on a conforming feature branch that owns this work, **stay**. Do not create a
   second branch for the same change set.
3. If on `main`/`master`, or on a non-conforming name, cut a new one — as its own command:

   ```
   git -C <repo> branch --list '<name>'
   git -C <repo> switch -c '<name>'      # only when the previous line printed nothing
   git -C <repo> switch '<name>'         # when it already exists
   ```

4. Confirm: `git -C <repo> branch --show-current` prints the expected literal.

## Three ways this gets refused

| Refusal | Cause | Fix |
|---|---|---|
| `protected branch main: git commit is blocked` | the command line contained both the switch and the commit | split them: switch in one command, commit in the next |
| branch check fails on a correct name | the name was a variable (`$BR`, `$(...)`, heredoc) | write the literal string in every git command |
| `fatal: a branch named … already exists` | `switch -c` on an existing branch | `switch` without `-c` |

The guard inspects raw command text. `BR=feat/x && git commit …` fails even though `feat/x` is
valid, because the evaluator sees `$BR`.

## Output

Report, one line per repo:

```
branch <name> (created|reused), base <main|master>, tree <clean|dirty: n files>
```

Never stash, never reset, never delete a branch to "start clean". A dirty tree is handled by
committing only the change set (`git-atomic-commit`), not by discarding it.
