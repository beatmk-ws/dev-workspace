# ${REPO_NAME} Agent Instructions

This is a service repo for `${SERVICE_NAME}`.

Master workspace: `${WORKSPACE_PATH}`
Service role: `${SERVICE_ROLE}`

## Session Bootstrap

Read these first:

1. `AGENTS.md`
2. `CODEX.md`
3. `CLAUDE.md`
4. `.context/context.json`
5. Master workspace `.context/plan.json`
6. Master workspace `.context/milestones/{currentMilestone}.json`
7. `git status --short`
8. `git log --oneline -5`

## Service Contract

- Implement only this service's code.
- Product scope, milestones, release decisions, and cross-repo routing belong to
  the master workspace.
- GitHub issues are mandatory before non-trivial commits.
- Commit messages must reference issues with `Refs #N`, `Closes #N`, or
  cross-repo `Refs OWNER/REPO#N`.
- Work on milestone branches: `vX.Y.Z-<slug>`.
- Natural-language "커밋해" means use the workflow command and include the
  issue reference.
- Natural-language "완료 처리" means verify first, then ask/confirm with the
  workspace master before closing.

## Completion Report

When finishing an issue, report:

- Issue number
- Branch name
- Commit SHA
- Changed files
- Verification commands and results
- Any follow-up risks or suggested issues
