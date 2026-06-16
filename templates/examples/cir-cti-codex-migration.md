# cir-cti Codex Migration Runbook

Use this when resetting and recreating `cir-cti` with Codex as the main master
session and Claude Agent Teams/View as optional worker UI.

## Goal

Create this sibling layout:

```text
<base>/
  cir-cti-workspace/
  cir-cti-dashboard/
  cir-cti-be/
  cir-cti-container/
  cir-cti-extension/
```

`cir-cti-workspace` owns planning, GitHub Project state, milestones, issue
routing, release flow, and cross-review records. Service repos own application
code only.

## Reset Safety

Before deleting old `cir-cti-*` repos:

1. Confirm the exact local paths.
2. Confirm whether remote GitHub repos should be archived, deleted, or reused.
3. Export any useful issues, project cards, or notes.
4. Save uncommitted work or explicitly discard it.

Do not remove local directories or remote repos from an agent session without an
explicit destructive confirmation in the same turn.

## Bootstrap Order

1. Create or enter `cir-cti-workspace`.
2. Run workspace setup:

   ```text
   /setup --kind=workspace
   ```

   Expected generated files:

   - `AGENTS.md`
   - `CODEX.md`
   - `CLAUDE.md`
   - `.context/context.json`
   - `.context/services.json`
   - `.context/plan.json`
   - `.context/milestones/v0.1.x.json`
   - `.claude/skills/*`
   - `.claude/agents/*`
   - `.githooks/*`
   - `.github/*`
   - `scripts/codex-workflow.ps1`

3. Add each service from the workspace session:

   ```text
   /setup --kind=service --workspace=$PWD cir-cti-dashboard
   /setup --kind=service --workspace=$PWD cir-cti-be
   /setup --kind=service --workspace=$PWD cir-cti-container
   /setup --kind=service --workspace=$PWD cir-cti-extension
   ```

4. Verify `.context/services.json` contains all services with role and local
   path.
5. Verify the Codex workflow command works:

   ```powershell
   .\scripts\codex-workflow.ps1 status
   .\scripts\codex-workflow.ps1 release-check -Milestone v0.1.x
   ```
6. Start the first milestone:

   ```text
   /milestone v0.1.x
   ```

   Suggested first vertical slice: Indicator ingestion API, Indicator list UI,
   basic STIX 2.1 shape, and workspace release plumbing.

## Codex Master Session Checklist

At the beginning of the Codex workspace session:

1. Read `AGENTS.md`, `CODEX.md`, `CLAUDE.md`.
2. Read `.context/context.json`, `.context/services.json`, `.context/plan.json`.
3. Read the current milestone file.
4. Check `git status --short` and `git log --oneline -5`.
5. Confirm GitHub Project number and issue sync cache.

## Issue Rules

- Workspace-level issue: product planning, cross-repo parent tasks, releases,
  hotfix coordination.
- Service-level issue: implementation work in one repo.
- Multi-repo feature: workspace parent issue plus service child issues.
- All service issues should be added to the workspace-owned GitHub Project.

## Review Rules

- Worker implementation is not complete until the master reviews the commit.
- For important changes, run Codex cross-review on the commit and record
  findings in the current milestone `codeReviews` map.
- P0/P1 findings block issue completion.
- P2 findings can become follow-up issues if the user accepts the risk.
