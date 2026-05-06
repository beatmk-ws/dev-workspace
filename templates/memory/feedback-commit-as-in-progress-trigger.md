---
name: Commit = 이슈 작업 증거 = Status "In Progress" trigger
description: 모든 개발 작업은 git issue 1:1 매핑 + commit 발생 = 그 issue 작업 중 = Project Status "In Progress" 자동 전이. TodoWrite 컨벤션이 아닌 commit 자체를 신뢰 가능한 trigger 로.
type: feedback
---

모든 개발 작업은 git issue 1:1 매핑이고, **branch 위에서 issue 를 reference 하는 commit 이 생성되면 그 issue 는 "작업 중"**. Project Status "Todo" → "In Progress" 자동 전이.

**Why**:
- TodoWrite `#N 작업명` 컨벤션은 사람/AI 가 잊으면 무용. 실제 long session 에서 hook fired 안 되는 케이스 발생.
- Commit 은 모든 작업에서 발생 + message 가 항상 있음 → 100% 신뢰 가능한 trigger.
- Issue board 만 봐도 어떤 issue 가 진짜 작업 중인지 즉시 파악. release 전에도 workflow visibility 확보.
- 이상한 작업이 새로 들어오면 issue 신규 생성 강제 (`/issue` 또는 `gh issue create`) → 트래킹 0 누락.

**How to apply**:
- **모든 commit 에 `Refs #N` 또는 `Closes #N` 무조건** (`.githooks/commit-msg` 가 강제. 누락 시 reject).
- **commit message 에 `#N` 발견 시 그 issue 의 Project Status → "In Progress"** 자동 전이 (`.githooks/post-commit` 이 처리).
- 이미 In Progress / Done 인 issue 는 status 변경 X (regression 방지).
- **새 작업 단위 발견 시 즉시 새 issue 생성** — 작업 도중 "이건 다른 scope" 판단 시 사용자/Claude 가 `/issue` 또는 manual `gh issue create`. 둘 다 자연스럽게 commit-trigger 로 연결.

**Why not TodoWrite-based sync**:
- TodoWrite 컨벤션 (`#N 작업명`) 은 advisory — 사람이 잊으면 silently 무시.
- Commit-trigger 는 git 의 layer 라 우회 불가. `--no-verify` 빼면 100% coverage.

**Active enforcement layers** (전체 차단 catch-all):
- `.githooks/commit-msg` — `Refs/Closes #N` 검증 + cross-repo `org/repo#N` 인식
- `.githooks/post-commit` — Status auto-flip (idempotent — 이미 In Progress / Done 이면 skip)
- `.claude/hooks/check-commit-issue.sh` + `.claude/settings.json` PreToolUse — Claude 가 `git commit` 호출 직전 검증 (faster feedback than commit-msg)
- `.github/workflows/pr-issue-check.yml` — PR body/title 검증 (merge gate)
- (옵션) main branch protection — GitHub Pro / public repo 만 가능

**한 keyword 에 multi-#N 주의**:
- `Closes #16 #17` 한 줄은 GitHub auto-close 가 첫 한두 개만 처리. 컨벤션:
  - 각 issue 마다 keyword 분리: `Closes #16, Closes #17`
  - 또는 줄바꿈 분리: `Closes #16\nCloses #17`
- 우리 hook + Action regex 는 multi-#N 잡지만 GitHub auto-close 는 못 잡음. 따로 챙기기.
