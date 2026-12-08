# sdd-workflow

Spec Kit + test-first agent workflow for Claude Code.

| Agent | Writes to (default) | Guards |
|---|---|---|
| `sdd-workflow:planner` | `specs/*` | read-only shell + `.specify/scripts/bash/*` |
| `sdd-workflow:test-writer` | `tests/*` | can't modify `src/` via shell, no commit/push |
| `sdd-workflow:implementer` | `src/*`, `specs/*/tasks.md` | can't modify `tests/` via shell, no commit/push, can't stop while build/tests are red |
| `sdd-workflow:reviewer` | nothing | read-only shell allowlist |

Plugin agents can't carry `hooks:` or `permissionMode:` frontmatter, so the guards are
plugin-level hooks (`hooks/hooks.json`) that read `agent_type` from the hook input and apply
the matching role's rules. A small blocklist (recursive force `rm`, hard reset, `git clean`,
`.env` access, piping curl into a shell) also applies to the main session in projects where
the plugin is enabled.

## Branch rules (everyone, including the main session)

- No commit or push on a protected branch (`protectedBranches`, default `main`/`master`).
- No force pushes, `+refspec`, remote branch deletion, `--mirror` or `--all`.
- No `gh pr merge`: a human merges.
- Subagents can't commit or push at all.

Commits and pushes on feature branches are otherwise unrestricted, so a project can allow
them without prompts in `.claude/settings.json`.

Back these up with GitHub branch protection on `main` (pull request + required CI check):
the hooks only cover what Claude runs locally.

## Autonomous runs

`/sdd-workflow:feature "<description>" [--assume]` runs specify → plan → test-writer →
implementer → reviewer per task group, runs build/test itself before every commit, commits
each approved group, pushes the branch and opens a pull request. It stops (and opens a draft
PR describing why) on ambiguity, a red baseline, an unplanned dependency, or more than
3 review rounds on one group. Without `--assume` it stops on any open question in the spec.
It only runs when you type it.

## Per-project setup

1. `specify init` (Spec Kit) so `.specify/` and the speckit-* skills exist.
2. Copy `templates/config.json` to `.claude/sdd-workflow/config.json` and set:
   - `build` / `test`: shell commands; the implementer can't stop while they fail.
   - `writable`, `shellProtected`: per-role path scopes (defaults shown in the template).
   - `readonlyCommands`: extra regexes the reviewer/planner may run (e.g. `dotnet (build|test)`).
   - `bashBlocklist`: extra forbidden-command regexes for everyone.
   - `protectedBranches`: branches nobody may commit or push to (default `["main", "master"]`).
3. Optionally add `.claude/sdd-workflow/notes/<role>.md` with stack- and domain-specific
   rules (see `templates/notes/`). Agents read them; the constitution still wins.
4. Enable at project scope: `claude plugin install sdd-workflow@personal --scope project`.
