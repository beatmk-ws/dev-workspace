<!--
새 프로젝트의 memory 인덱스. /setup 시 이 파일과 feedback-*.md 들이
~/.claude/projects/<encoded>/memory/ 또는 .claude/memory/ 에 복사됨.
-->

- [버전 시리즈 정체성](feedback-version-series-identity.md) — 각 minor 시리즈 = 한 정체성. 새 프로젝트 init 시 사용자 입력 받아 채움.
- [다른 시리즈 fix 발견 시 hotfix 분기](feedback-cross-version-fix-branching.md) — 작업 중 다른 시리즈 fix 발견 시 source 시리즈에서 hotfix 분기.
- [브랜치/태그 컨벤션 — semantic suffix](feedback-branch-naming-version-suffix.md) — `vX.Y.Z-hotfix` / `vX.Y.Z-stable` / `vX.Y.Z-rc1`. patch number bump 금지.
- [Issue-driven workflow](feedback-issue-driven-workflow.md) — 모든 작업 = GitHub Issue 1:1. commit/PR 에 Refs/Closes #N. 강제 layer 점진 도입.
- [Commit = In Progress trigger](feedback-commit-as-in-progress-trigger.md) — branch 위 `Refs/Closes #N` commit 발생 = 그 issue Status="In Progress" 자동 전이. `.githooks/post-commit` 이 git layer 강제 (TodoWrite 컨벤션 폐기).
- [plan vs issue source of truth](feedback-plan-vs-issue-source-of-truth.md) — Tasks=Issues, Phases=Milestones, Roadmap=Project. plan.json 은 manifest only.
