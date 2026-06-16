# Codex Harness Notes

Codex can be the primary master agent for this repository and for generated
`*-workspace` repositories. The stable contract is file and GitHub based, not
model-memory based.

## Source Of Truth

Use these in order:

1. GitHub Issues, Milestones, and Project status
2. `.context/plan.json`
3. `.context/milestones/{currentMilestone}.json`
4. `.context/context.json`
5. `.context/services.json` in workspace repos
6. `CLAUDE.md`, `AGENTS.md`, and model-specific notes

Claude home memory files can be read when useful, but they are not required for
correct operation and should not be the only place important state is stored.

## Master Workflow

1. Design: draft milestone/issue scope compactly, then run or request
   cross-design critique when the work is large or ambiguous.
2. Execute: create or resolve the GitHub issue first, then work on the matching
   milestone branch.
3. Review: inspect the diff/commit critically. For subagent or external worker
   commits, review only the supplied commit unless asked to broaden scope.
4. Integrate: update `.context/` and GitHub Project state, then release through
   the workspace flow.

## Hard Workflow Gates

- Before coding: confirm the active milestone, GitHub issue, and branch. If no
  issue exists, create one first.
- Before committing: ensure the message references the issue with `Refs`,
  `Closes`, `Fixes`, or `Resolves`.
- Before closing: run relevant verification and review the diff.
- Before release/main merge: check that milestone issues are closed across the
  workspace and registered services.

Natural-language requests map to these gates:

- "issue 생성", "`/issue ...`", "create issue" -> `codex-workflow.ps1 issue`
- "작업 시작", "구현해", "진행해" -> `codex-workflow.ps1 start`
- "커밋해" -> `codex-workflow.ps1 commit`
- "완료/close 처리" -> `codex-workflow.ps1 finish`
- "릴리즈해", "`/release`" -> `codex-workflow.ps1 release-check`, then the
  workspace release flow

The global Codex skill `$issue-driven-workflow` is installed for these intents.
Use it when the user speaks naturally about issues, milestones, starting work,
committing, finishing, or releasing.

## Workspace Rules

In a generated `*-workspace` repo:

- Do not put application code in the workspace repo.
- Keep service repo metadata in `.context/services.json`.
- Create product-level milestones from the workspace.
- Create implementation issues in the target service repo, then add them to the
  workspace-owned Project.
- Record cross-repo decisions in the workspace current milestone file.

## Service Rules

In a generated service repo:

- Implement only that service's code.
- Follow the workspace milestone and branch naming.
- Commit messages must reference GitHub issues with `Refs #N`, `Closes #N`, or
  cross-repo `Refs OWNER/REPO#N`.
- Report changed files, tests, commit SHA, and blockers back to the master
  workspace session.

## Command Surface

Claude slash skills are not Codex commands. Until shared scripts are extracted,
use the skill files as executable specifications:

- `.claude/skills/setup/SKILL.md`
- `.claude/skills/issue/SKILL.md`
- `.claude/skills/milestone/SKILL.md`
- `.claude/skills/hotfix/SKILL.md`
- `.claude/skills/release/SKILL.md`
- `.claude/skills/cross-review/SKILL.md`

When adding new behavior, prefer a model-neutral script plus thin Claude/Codex
instructions over a Claude-only skill.

## Codex Workflow Command

Use `scripts/codex-workflow.ps1` for the minimum issue/branch/commit lifecycle:

```powershell
# Inspect current repo, branch, milestone, and project wiring
.\scripts\codex-workflow.ps1 status

# Create issue when needed and switch to the milestone branch
.\scripts\codex-workflow.ps1 start -Milestone v0.9.0 -Title "Codex workflow command" -Body "..."

# Create a milestone branch
.\scripts\codex-workflow.ps1 branch -Milestone v0.9.0 -Title "codex harness"

# Create an issue and add it to the configured Project when possible
.\scripts\codex-workflow.ps1 issue -Title "Codex workflow command" -Body "..." -Label chore -Priority P2

# Commit staged changes with an issue reference
.\scripts\codex-workflow.ps1 commit -Issue 19 -Message "chore(codex): add workflow command"

# Stage all changes, commit with Closes, and close the issue
.\scripts\codex-workflow.ps1 finish -Issue 19 -All -Message "chore(codex): complete workflow command"

# Check release readiness before main merge/release
.\scripts\codex-workflow.ps1 release-check -Milestone v0.9.x
```

This command is intentionally small. It does not replace `/issue`,
`/milestone`, `/hotfix`, or `/release`; it gives Codex a reliable model-neutral
entrypoint for the lifecycle actions that Claude hooks used to nudge.
