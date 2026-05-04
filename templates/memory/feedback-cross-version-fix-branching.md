---
name: 다른 시리즈 fix 발견 시 hotfix 분기
description: 작업 중 다른 시리즈/이전 버전 fix 발견 시 현재 브랜치에 섞지 말고 source 시리즈에서 hotfix 분기. main merge 후 현재 작업 브랜치에도 merge.
type: feedback
---

작업 중에 **다른 시리즈/이전 버전 기능 관련 fix** 가 필요해지면 현재 작업 브랜치에 섞지 말 것.

## 룰

### ❌ 금지
- 현재 작업 브랜치에 그냥 추가 — release scope mixed → release notes 깨짐, rollback 어려움, code review 산만

### ✅ 옵션 A — 다른 시리즈 fix
```
현재: v0.6.3-edit-toolbar (workspace 작업)
발견: v0.5.3 의 회귀

→ git stash
→ git checkout main && git pull
→ git checkout -b vX.Y.Z-hotfix       (semantic suffix, 4 repo 동명)
→ /hotfix skill 자동 분기 가능
→ fix → commit (Refs/Closes #N) → push
→ 사용자 검증 → /release vX.Y.Z-hotfix → main merge --no-ff + tag
→ git checkout v0.6.3-edit-toolbar
→ git merge main (또는 git rebase main)
→ git stash pop → 작업 계속
```

### ✅ 옵션 B — 같은 시리즈 작은 fix
- 같은 시리즈 정체성에 속하고 작은 fix 면 현재 작업에 흡수 OK
- 단 commit 분리 필수 (`fix(...): ...` separate commit + Refs #N)

### ✅ 옵션 C — 같은 시리즈 큰 fix
- 같은 시리즈인데 fix 가 크고 release urgency 가 다르면:
  - 현재 작업 멈추고 minor 버전 올림 (v0.5.4 → v0.5.5)
  - 또는 hotfix 분기 (옵션 A 와 동일 패턴이지만 같은 시리즈 안에서)

## Why

- **release scope 일관성**: 한 release 가 한 정체성만 담아야 changelog 가 쓸만함
- **rollback 가능성**: hotfix 가 별도 commit/tag 로 있어야 그 fix 만 cherry-pick / revert 가능
- **사용자 검증 단위**: 검증할 때 "이 release 에 뭐가 들어갔는지" 가 명확해야 함

## How to apply

### 작업 시작 전
- 시리즈 정체성 (`feedback-version-series-identity.md`) 확인
- 현재 작업 브랜치 ↔ 작업 정체성 일치 확인
- 불일치 시 위 옵션 A 패턴 (또는 `/hotfix` skill 자동)

### 발견 시점
- "이거 다른 시리즈 작업이네" 라고 인지하면 즉시 stash + 분기
- 한두 커밋만 더 하고 정리하자 X — 한두 커밋이 두세 커밋 되고 mixed branch 됨

### 머지 시점
- main merge 는 `--no-ff` (CLAUDE.md 규칙)
- 현재 작업 브랜치로 돌아와서 main 의 hotfix 반영 필수 (rebase 또는 merge)
- 안 하면 충돌 + duplicate fix

### Multi-repo 동기화
- hotfix 가 BE+FE+container 같이 건드리면 모든 repo 동일 브랜치명 (`vX.Y.Z-hotfix`)
- 머지/태그/push 도 모두 같이
- `/hotfix vX.Y.Z` skill 이 multi-repo 동시 분기 자동
