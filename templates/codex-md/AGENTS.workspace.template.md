# ${WORKSPACE_NAME} Agent Instructions

This repo is the master workspace for `${SERVICE_NAME}`. It owns planning,
GitHub Project state, milestones, issue routing, cross-repo release flow, and
agent orchestration for sibling service repos.

## Session Bootstrap

Read these first:

1. `CLAUDE.md`
2. `CODEX.md`
3. `.context/context.json`
4. `.context/services.json`
5. `.context/plan.json`
6. `.context/milestones/{currentMilestone}.json`
7. `git status --short`
8. `git log --oneline -5`

Do not load old milestone files unless the task asks for historical context.

## Workspace Contract

- Application code belongs in sibling service repos, not this workspace.
- Services are registered in `.context/services.json`.
- The workspace-owned GitHub Project is the shared board for all service repos.
- Product-level decisions go into `.context/milestones/{current}.json`.
- Implementation issues should be created in the target service repo and linked
  to the workspace Project.

## Codex Master Role

Codex may be the main user-facing master session:

- Translate user requests into compact milestone or issue slices.
- Keep GitHub Issues/Projects and `.context/` synchronized.
- Delegate service implementation by giving workers the target repo, issue,
  branch, acceptance criteria, and relevant files.
- Review worker commits before marking issues complete.
- Preserve Claude Agent Teams/View as optional worker UI, not source of truth.

## Natural Language Workflow Intents

- "작업 시작", "구현해", "진행해" -> ensure issue + milestone + branch with
  `scripts/codex-workflow.ps1 start`.
- "`/issue <description>`", "이슈 만들어" -> create a GitHub issue with
  `scripts/codex-workflow.ps1 issue`.
- "커밋해" -> commit through `scripts/codex-workflow.ps1 commit`.
- "완료 처리", "close issue" -> verify, review, then use
  `scripts/codex-workflow.ps1 finish`.
- "`/release`", "릴리즈해" -> run `scripts/codex-workflow.ps1 release-check`
  before merge/tag/release steps.

Do not code outside the issue/milestone/branch system.

## Service Repo Handling

When work targets a sibling repo:

- Resolve the target service from `.context/services.json`.
- Read the target repo before editing.
- Work on the milestone branch: `vX.Y.Z-<slug>`.
- Keep commits issue-linked with `Refs` or `Closes`.
- Report changed files, verification commands, commit SHA, and blockers.

## Migration Note

Claude slash skills are reference workflows. Codex should follow their contract
but prefer shared scripts once they exist.
