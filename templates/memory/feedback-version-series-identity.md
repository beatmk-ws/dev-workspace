---
name: 버전 시리즈 정체성
description: 각 minor 시리즈 = 한 가지 정체성. 정체성 다른 작업은 다른 시리즈로 분리.
type: feedback
---

각 minor 시리즈는 **한 가지 정체성** 만 가진다.

## 현재 확정된 시리즈

> ⚠ 새 프로젝트 init 시 사용자 입력 받아 채움. 빈 상태로 두면 정체성 모호.

| 시리즈 | 정체성 | 상태 |
|---|---|---|
| v0.X.x | [정체성 1 — 예: "백엔드 코어 기능"] | [현재 / 다음 / 장기] |
| v0.Y.x | [정체성 2 — 예: "FE UX 개선"] | [현재 / 다음 / 장기] |
| v0.Z.x | [정체성 3 — 예: "성능 overhaul"] | [현재 / 다음 / 장기] |

## Why

- 정체성 섞이면 release notes / hotfix 분기 / kanban 그루핑 / 사용자 커뮤니케이션 모두 혼란
- minor = 한 정체성 = release artifact 한 묶음 (changelog 1줄 요약 가능)
- multi-train versioning (Linux kernel / Node.js LTS 패턴) 의 전제

## How to apply

### 작업 시작 시
- 작업이 어느 시리즈 정체성에 속하는지 먼저 판단
- 다른 시리즈 정체성이면 `feedback-cross-version-fix-branching.md` 룰 따라 hotfix 분기
- 모호한 작업은 사용자에게 명시적 질문, 추측 금지

### 새 minor 시리즈 진입 시
1. 정체성을 plan.json + 이 메모리에 둘 다 명시 (사후 정의 금지)
2. 시리즈 첫 commit 전에 명시
3. 첫 RC/태그 시점에 정체성 검토 — 그 시리즈 작업이 정체성에서 벗어나지 않았는지

### 정체성 모호한 작업
- 사용자에게 "v0.X.Y 의 X 시리즈 (정체성: Z) 에 들어갈까, 아니면 새 시리즈?" 질문
- 추측 금지
