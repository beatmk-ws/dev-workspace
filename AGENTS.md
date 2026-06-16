# dev-workspace Agent Instructions

This repository is a harness factory for multi-repo, issue-driven projects.
It is not an application repo. Treat it as the source of truth for workspace
templates, GitHub issue/project automation, hooks, and model-neutral agent
workflow.

## Session Bootstrap

At the start of a coding session, read only this lightweight context first:

1. `CLAUDE.md`
2. `CODEX.md`
3. `.context/context.json`
4. `.context/plan.json`
5. `.context/milestones/{currentMilestone}.json`
6. `git status --short`
7. `git log --oneline -5`

Do not load older milestone files by default. Load them only when the current
task explicitly needs release history or regression context.

## Operating Model

- `dev-workspace` creates and maintains boilerplate for `*-workspace` repos.
- A `*-workspace` repo owns product-level planning, milestones, issues,
  releases, and the shared GitHub Project.
- Sibling service repos contain product code and are registered in the
  workspace `.context/services.json`.
- GitHub Issues/Projects plus `.context/` are the shared state. Model-specific
  memory is advisory, not authoritative.

## Codex Role

Codex may act as the main master session for this repo. When doing so:

- Keep user-facing planning and final integration decisions in this session.
- Use GitHub issue/project state and `.context/` as the contract.
- Use Claude-specific `.claude/skills` as reference implementations until the
  logic is moved into model-neutral scripts.
- Prefer model-neutral enforcement in this order: GitHub Actions, git hooks,
  repo scripts, then model instructions.
- For non-trivial code changes, review the diff before final response and
  record follow-up risks in the active milestone when relevant.

## Natural Language Workflow Intents

Treat common Korean/English workflow requests as mandatory lifecycle actions:

- "작업 시작", "구현해", "fix 해", "진행해", "start work":
  run `scripts/codex-workflow.ps1 start` or explicitly verify the existing
  GitHub issue, milestone, and branch before editing.
- "이슈 만들어", "`/issue <description>`", "create issue":
  run `scripts/codex-workflow.ps1 issue` unless the richer Claude `/issue`
  skill is intentionally being used.
- "브랜치 만들어", "checkout branch":
  run `scripts/codex-workflow.ps1 branch`; do not create ad hoc branch names.
- "커밋해", "commit it":
  run `scripts/codex-workflow.ps1 commit`; commits must reference an issue.
- "완료 처리", "끝났어", "close issue":
  run `scripts/codex-workflow.ps1 finish` only after verification and review.
- "릴리즈해", "`/release`":
  run the workspace release flow. Start with
  `scripts/codex-workflow.ps1 release-check`; do not merge to main while open
  milestone issues remain.

If a request would require coding but no issue exists, create or ask for the
issue first. Do not silently work outside the issue/milestone system.

## Editing Rules

- Do not delete or recreate `cir-cti-*` repos unless the user explicitly asks
  for that destructive step in the active turn.
- Do not modify unrelated sibling project files while working in
  `dev-workspace`.
- Keep setup changes template-first. If a rule must apply to future projects,
  update the template and the current reference copy when both exist.
- Before editing generated harness files, re-read the target file. These files
  are long and easy to stale-cache.

## Current Migration Goal

Move from a Claude-only harness to a Claude/Codex-compatible harness:

- Add `AGENTS.md` and `CODEX.md` surfaces to generated workspaces/services.
- Keep existing Claude skills usable as wrappers.
- Gradually extract shared behavior into repo scripts so both Claude and Codex
  can run the same setup, issue, milestone, hotfix, release, and review flows.

## Local Workflow Command

When Codex needs to create an issue, branch, commit, or finish an issue in this
repo, prefer:

```powershell
.\scripts\codex-workflow.ps1 status
.\scripts\codex-workflow.ps1 start -Milestone v0.9.0 -Title "..."
.\scripts\codex-workflow.ps1 issue -Title "..." -Body "..." -Label chore
.\scripts\codex-workflow.ps1 branch -Milestone v0.9.0 -Title "..."
.\scripts\codex-workflow.ps1 commit -Issue 19 -Message "..."
.\scripts\codex-workflow.ps1 finish -Issue 19 -All -Message "..."
.\scripts\codex-workflow.ps1 release-check -Milestone v0.9.x
```

The command enforces the same basic contract as the Claude workflow: no direct
main commits, meaningful milestone branch names, and issue-linked commit
messages.
