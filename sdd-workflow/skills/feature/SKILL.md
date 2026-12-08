---
name: feature
description: Runs the whole spec-driven, test-first loop for one feature without stopping for approval: specify, plan, then test-writer → implementer → reviewer per task group, a commit per approved group, push, and a pull request. Never merges.
argument-hint: "<feature description> [--assume]"
disable-model-invocation: true
---

# Autonomous feature run

Run the whole workflow for the feature described in `$ARGUMENTS` and finish with an open
pull request. Do not ask the user for approval between steps. Stop only at the stop
conditions below.

## Ground rules
- `.specify/memory/constitution.md` overrides everything, including this skill.
- Project settings: `.claude/sdd-workflow/config.json` (`build`, `test` commands).
- Only you (the main session) commit and push. Subagents never do. Hooks enforce this.
- Never commit or push on a protected branch (default `main`). Never force-push. Never merge
  the pull request. Hooks enforce this too.
- Keep a run log in your head of: assumptions made, review rounds, test results. It goes
  into the PR body.

## Steps

### 0. Preconditions
- The working tree must be clean (`git status --porcelain` empty). If not: STOP (see below).
- Run the `build` and `test` commands once to record the baseline. If they fail before you
  changed anything, STOP: you can't tell your breakage from existing breakage.

### 1. Specify
Run the speckit-specify workflow with the description. It creates the feature branch
(`NNN-short-name`) and `specs/<feature>/spec.md`. Confirm you are on that branch now.

### 2. Ambiguity
Look for `[NEEDS CLARIFICATION]` markers and open questions in spec.md.
- Without `--assume` in the arguments: if there are any, STOP.
- With `--assume`: resolve each one with the most conservative reasonable choice, record it
  under an `## Assumptions` section in spec.md, and continue. Still STOP if a question
  changes a business rule, money handling, or a public contract.

Commit: `docs(<feature>): add spec`.

### 3. Plan
Delegate to the `sdd-workflow:planner` agent. If its handoff lists open questions, apply
step 2's rules to them. Commit: `docs(<feature>): add plan and tasks`.

### 4. Task groups, in tasks.md order
For each group of [TEST] tasks and their matching [IMPL] tasks:

1. **Red:** delegate the [TEST] tasks to `sdd-workflow:test-writer`. Run the `test` command
   yourself and confirm the new tests fail for the stated reason. If they pass already or
   fail for an unrelated reason, send that back to the test-writer (counts as a round).
2. **Green:** delegate the [IMPL] tasks to `sdd-workflow:implementer`, including the
   test-writer's handoff. Then run `build` and `test` yourself. Do not rely on the
   implementer's own report. If red, send the failures back to the implementer.
3. **Review:** delegate to `sdd-workflow:reviewer` with the task IDs and the diff scope.
   - REQUEST_CHANGES: send each finding to the implementer, or to the test-writer if it is
     about the tests, then repeat green + review.
   - APPROVE: run `build` and `test` one more time; if green, commit the group:
     `feat(<feature>): <what the group delivers> (T0xx–T0yy)`.
4. A group may take at most **3 rounds** (a round = one send-back to any agent). Past that, STOP.

### 5. Closing tasks (Principle VII)
Run the "remove unused code" and "refactor duplication" tasks the same way, each with its
own reviewer pass and its own commit (`chore(<feature>): remove unused code`,
`refactor(<feature>): ...`). Neither may change behaviour: the test suite must stay green
with no test edits.

### 6. Pull request
- Final `build` + `test` on the branch.
- `git push -u origin <branch>`.
- `gh pr create` with title `<feature>: <summary>` and a body containing: what was built
  (per task group), requirement IDs covered, assumptions (if any), review rounds per group,
  final test results, and anything the reviewer marked minor but you did not fix.
- Report the PR URL to the user. Do not merge.

## STOP procedure
When a stop condition hits:
1. Commit nothing that the reviewer hasn't approved. Discard nothing either: leave
   unapproved work uncommitted in the working tree.
2. If the branch has at least one commit, push it and open a **draft** PR
   (`gh pr create --draft`) whose body starts with `Stopped: <reason>` and lists what is
   left to do.
3. Tell the user why you stopped, what is committed, what is uncommitted, and the exact
   question or failure that needs them.

## Stop conditions (summary)
- Dirty working tree or red baseline at the start.
- Unresolved ambiguity (always, without `--assume`; for business rules, money or contracts, even with it).
- The plan needs a dependency it doesn't list, or a constitution deviation.
- More than 3 rounds on one task group.
- A hook blocks something the workflow needs (report the hook message verbatim).
