---
name: 브랜치/태그 컨벤션 — semantic suffix + feature 서브이름
description: 브랜치는 항상 vX.Y.Z-<descriptive-slug> 형태 (feature 작업 / hotfix / stable / rc 모두). 태그만 plain vX.Y.Z. 멀티 repo 동일 이름.
type: feedback
originSessionId: 7f5ad692-f242-49fb-8b9e-c6389207da45
---
## 최신 모델 (2026-05-12 갱신)

**한 줄 룰**: 브랜치 이름은 항상 `vX.Y.Z-<descriptive-slug>`. 태그만 plain `vX.Y.Z`.

### 형태

| 종류 | 브랜치 이름 | 태그 |
|---|---|---|
| Feature work (v0.7.0 의 일부) | `v0.7.0-ruleset-audit`, `v0.7.0-daemon`, `v0.7.0-mft-cache`, ... | (없음) |
| Hotfix | `v0.5.5-hotfix` | `v0.5.5-hotfix` |
| Stable worktree | `v0.5.3-stable` | (없음 — worktree만) |
| RC | `v0.7.0-rc1` | `v0.7.0-rc1` |
| Milestone tag at release | (브랜치 X) | `v0.7.0` |

### Slug 규칙

- kebab-case 영문
- 2–4 단어, action 또는 feature 위주
- 이슈 번호 X (브랜치는 *의미* 로 부르고, 안에 든 이슈는 commit/PR 에 `Refs/Closes #N`)
- multi-repo 4 repo 동일 이름

### 예시 (v0.7.0)

- `v0.7.0-ruleset-audit` — container#18 (extract_artifacts 룰셋 audit)
- `v0.7.0-daemon` — container#8 (Task 1 daemon + RPC) + 관련 sub-issue들
- `v0.7.0-mft-cache` — container#9 (Task 2)
- `v0.7.0-lcn-pipeline` — container#10 (Task 3 + extract_artifacts 통합)
- `v0.7.0-processing` — container#11
- `v0.7.0-image-formats` — container#12 (vhdx) + container#14 (vmdk)
- `v0.7.0-kape-default-toggle` — container#19 + be#3

### Workflow

1. main 에서 새 feature 시작: `git checkout main && git pull && git checkout -b vX.Y.Z-<slug>` (4 repo 동일)
2. 1+ 이슈가 이 branch 에 배정 — commit msg 에 `Refs #N` / `Closes #N`
3. 완성 시 PR → main (`gh pr create --base main --head vX.Y.Z-<slug>`)
4. CI pass + 사용자 검토 → merge → branch 자동 삭제
5. milestone 의 모든 issue close 시 `git tag vX.Y.Z` at main HEAD (한 번만, 모든 feature branch merge 후)

### 안 하는 것

- ❌ plain `vX.Y.Z` branch (milestone-wide 작업용) — 의미 없음, 태그로 충분
- ❌ `feature/` prefix (`feature/v0.7.0-daemon`) — redundant, semver prefix 가 이미 트랙 정보
- ❌ `vX.Y.Z` branch 하나에 milestone 의 모든 issue 섞기 — 이슈 → 브랜치 매핑 불명확

### 왜 한 milestone 안에서 여러 branch?

- 이슈가 큰 milestone 일수록 (v0.7.0 처럼 9 issue) 한 branch 면 release scope 가 거대해 review 어려움
- feature 별 branch 면 PR 단위가 의미적으로 묶여 review 빠름
- 한 feature 완료 시 즉시 main 에 안착 → 다음 feature 가 그 위에서 작업 (의존 시)
- milestone tag 는 모든 PR 머지 후 main HEAD 에 한 번만

### Hotfix 와의 일관성

`vX.Y.Z-hotfix` 도 같은 패턴의 instance. slug = "hotfix". 다른 점: release ritual 도 따로 (`/hotfix` skill). 그 외 brand 같은 컨벤션.

### Multi-repo

4 repo (dashboard / be / container / cdk) 가 같은 feature 명 사용. cross-repo 변경 추적 쉽고 `release-all.sh vX.Y.Z` 같은 tooling 도 단순.

### 근거 + 변경 이력

- 2026-04-30 v0.5.3 release: patch bump (v0.5.3.1) 대신 `vX.Y.Z-hotfix` 컨벤션 채택.
- 2026-05-12 update: milestone 단위 단일 branch (`v0.7.0` 통째) → feature 별 sub-branch (`v0.7.0-<slug>`) 로 전환. 이유 = "어떤 branch 가 어떤 작업인지 알아야 이슈를 branch 에 배정 쉬움" (사용자).
