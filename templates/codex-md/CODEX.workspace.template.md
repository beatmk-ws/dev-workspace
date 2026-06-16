# Codex Workspace Guide

`${WORKSPACE_NAME}` is a master workspace for `${SERVICE_NAME}`.

## Source Of Truth

1. GitHub Project and Issues
2. `.context/services.json`
3. `.context/plan.json`
4. `.context/milestones/{currentMilestone}.json`
5. `AGENTS.md` / `CLAUDE.md`

## Supported Flows

- Setup service repo: follow `.claude/skills/setup/SKILL.md` with
  `--kind=service --workspace=<this repo>`.
- Create issue: use the workspace issue workflow and target the correct service
  repo.
- Start milestone: update `plan.json`, current milestone file, and GitHub
  milestones across registered services.
- Hotfix: create a workspace tracking issue, target service issue, and hotfix
  branch.
- Release: verify all registered service repos, issue status, and review gates.
- Cross-review: review the commit/diff and write findings to the current
  milestone `codeReviews` map when appropriate.

## Hard Gates

- Coding requires a GitHub issue, active milestone, and milestone branch.
- Commits require issue references.
- Closing requires verification and master review.
- Release requires no open milestone issues across registered services.

If the global Codex skill `$issue-driven-workflow` is installed, use it for
natural-language issue, milestone, start, commit, finish, and release requests.

## Workflow Command

If `scripts/codex-workflow.ps1` exists in this workspace, use it for basic
lifecycle actions:

```powershell
.\scripts\codex-workflow.ps1 status
.\scripts\codex-workflow.ps1 start -Milestone v0.1.0 -Title "indicator api"
.\scripts\codex-workflow.ps1 issue -Title "..." -Body "..." -Repo owner/service-repo
.\scripts\codex-workflow.ps1 branch -Milestone v0.1.0 -Title "indicator api"
.\scripts\codex-workflow.ps1 commit -Issue 12 -Message "feat: implement indicator api"
.\scripts\codex-workflow.ps1 finish -Issue 12 -All -Message "feat: complete indicator api"
.\scripts\codex-workflow.ps1 release-check -Milestone v0.1.x
```

The script is the Codex command surface for issue-linked commits and branch
discipline. Claude slash skills remain the richer workflow wrappers.

## Worker Packet

When delegating or running a focused worker task, include:

- Workspace path
- Service repo path
- GitHub issue URL or `OWNER/REPO#N`
- Current milestone
- Required branch name
- Acceptance criteria
- Relevant files
- Verification command

The worker should not decide product scope. It should implement the issue and
report back.
