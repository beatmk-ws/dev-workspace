---
name: 브랜치/태그 컨벤션 — semantic suffix
description: hotfix/stable 등 부가 트랙은 patch number bump 대신 vX.Y.Z-{suffix}. 브랜치명 = 태그명 1:1.
type: feedback
---

부가 트랙 (hotfix, stable, RC 등) 브랜치/태그는 **semantic suffix**:

- ✅ `v0.5.3-hotfix` (브랜치) → `v0.5.3-hotfix` (태그)
- ✅ `v0.5.3-stable` (worktree 가 보는 안정 트랙)
- ✅ `v0.5.4-rc1` (release candidate)
- ❌ `feature/v0.5.3-hotfix` 처럼 `feature/` prefix
- ❌ `v0.5.3.1` 처럼 4-segment patch number bump

**Why:**
- patch number bump (v0.5.3.1) 은 "릴리즈가 또 하나 더 나갔다" 라는 인상 — semver 적으로 정식 공개 릴리즈 카운트가 늘어 보임
- semantic suffix (-hotfix) 는 "vX.Y.Z 의 즉시 패치 트랙" 임을 명확히 표현
- 브랜치명 = 태그명 1:1 매칭 → release ritual 단순화 (`git tag $BRANCH_NAME`)
- worktree 패턴 (dev/stable) 과 자연스럽게 맞물림

**How to apply:**
- 새 hotfix 시작: `git checkout -b vX.Y.Z-hotfix` (multi-repo 동명, `feature/` prefix 없음)
- 정규 phase/track 작업은 그대로 `feature/phase-N-{desc}` 또는 `feature/vX.Y.Z-{topic}` 유지
- 릴리즈 시 `git tag $BRANCH_NAME && git push origin $BRANCH_NAME`
- container retag 도 동일 (`forensic-engine:vX.Y.Z-hotfix`)
- `release-all.sh` 호출 시 인자도 같음: `./release-all.sh v0.5.3-hotfix`

## Maintenance branch (multi-train versioning)

semver 는 train-local 버전 증가만 보장. global 시간순 monotonic 은 보장 X. 업계 표준 (Node.js LTS / Linux kernel / Python 3.11 vs 3.12 vs 3.11.9 release order).

```
main                       = highest 시리즈 head
release-0.5                = v0.5.x long-lived 유지보수
release-0.6                = v0.6.x long-lived
release-0.7                = v0.7.x long-lived
```

각 train 에서 hotfix/feature → 그 train 의 다음 patch tag (v0.5.5, v0.7.8 등). v0.7.8 이 v0.9.0 *후*에 나오는 것 = 정상. train 별로 독립 timeline.

GitHub Releases UI 는 tags 시간순 / 태그명순 둘 다 지원. changelog 도 train 별로 따로 만들 수 있음.
