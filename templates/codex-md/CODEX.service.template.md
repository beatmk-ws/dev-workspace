# Codex Service Guide

`${REPO_NAME}` is a `${SERVICE_ROLE}` service under `${WORKSPACE_NAME}`.

## Before Coding

1. Confirm the GitHub issue.
2. Confirm the current milestone from the workspace.
3. Create or switch to the milestone branch.
4. Read the relevant files immediately before editing.

If the global Codex skill `$issue-driven-workflow` is installed, use it for
natural-language start, branch, commit, and finish requests.

## During Coding

- Keep the patch scoped to the issue.
- Follow this repo's existing stack and patterns.
- Do not update workspace planning files from the service repo unless the master
  explicitly asks.
- Prefer focused tests or verification commands that match the changed surface.

## After Coding

- Run verification where feasible.
- Commit with an issue reference.
- Return the commit SHA and verification result to the workspace master.

## Workflow Command

If available, use the shared workflow command:

```powershell
.\scripts\codex-workflow.ps1 status
.\scripts\codex-workflow.ps1 start -Milestone v0.1.0 -Title "..."
.\scripts\codex-workflow.ps1 branch -Milestone v0.1.0 -Title "..."
.\scripts\codex-workflow.ps1 commit -Issue 12 -Message "..."
.\scripts\codex-workflow.ps1 finish -Issue 12 -All -Message "..."
```

Do not close an issue unless the workspace master asked you to finish it.
