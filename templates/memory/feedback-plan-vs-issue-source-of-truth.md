---
name: plan.json vs GitHub Issue/Milestone — source of truth 분리
description: Task = Issue. Phase = Milestone. 시리즈 정체성 = memory. plan.json 은 manifest only (~50 라인). integrated-context.json 은 reference data 로 유지.
type: feedback
---

각 종류의 정보가 **어디에 source of truth 로 살아야 하는지** 명확히 분리.

## 분류 표

| 종류 | Source of truth | 이유 |
|---|---|---|
| 개별 task / commit 단위 작업 | **GitHub Issue** | 1:1 매핑, body=description, comment=진행, close=완료 |
| Phase / 시리즈 단위 묶음 | **GitHub Milestone** | milestone 안 issue 가 task list, open/closed 비율=진행률 |
| Roadmap 시각 view | **GitHub Project board** | kanban 자동 동기화, 다중 view (By Status / By Milestone / By Series) |
| 시리즈 정체성 (v0.X.x = ...) | **memory/feedback-version-series-identity.md** | 영구 컨벤션, issue 가 아님 |
| 다른 시리즈 fix 분기 룰 | **memory/feedback-cross-version-fix-branching.md** | 영구 컨벤션 |
| 릴리즈된 phase 1줄 요약 | **memory/plan-archive-released.md** | glance 용 요약, detail 은 git tag/log |
| 릴리즈된 phase 상세 변경 | **git tag + git log** | 진실의 원천. 메모리에 중복 X |
| 아키텍처 결정 / 절대 규칙 | **CLAUDE.md + memory** | 영구 컨벤션 |
| API 계약 / 공유 타입 | **`.context/integrated-context.json`** | reference data, 매 코드 수정 시 Claude 가 읽음 |
| 인프라 의존성 | **`.context/integrated-context.json`** | 동일 |
| 현재 시리즈 manifest (active branch / next release) | **`.context/plan.json`** (~50 라인) | offline / GitHub 의존도 낮춤 / 시작 시 즉시 로드 |

## plan.json 의 새 역할 — manifest only

```json
{
  "version": "0.X.Y",
  "lastUpdated": "YYYY-MM-DD",
  "_note": "Task-level detail 은 GitHub Issues + Milestones + Project. 아래는 manifest only.",

  "sourceOfTruth": {
    "tasks": "GitHub Issues",
    "milestones": "GitHub Milestones (per repo)",
    "kanban": "https://github.com/users/<owner>/projects/<N>",
    "seriesIdentity": "memory/feedback-version-series-identity.md",
    "issueWorkflow": "memory/feedback-issue-driven-workflow.md"
  },

  "currentSeries": {
    "v0.X.x": { "identity": "...", "lastReleased": "v0.X.Y", "next": "v0.X.Y+1", "openMilestones": [...] },
    "v0.Y.x": { ... },
    "v0.Z.x": { ... }
  },

  "maintenanceBranches": {
    "release-0.X": "v0.X.x long-lived",
    ...
  }
}
```

Detail 은 모두 GitHub Issue/Milestone + memory + git log.

## integrated-context.json — 그대로 유지

reference data (API contracts / shared types / infra deps). 매 코드 수정 시 Claude 가 읽음. **변경은 issue 워크플로 따름** — API 추가 → issue → BE/FE commit Refs #N → 마지막 commit 에 integrated-context.json 업데이트 + Closes #N.

## Why plan.json 완전 삭제 안 함

- **오프라인 가능성** — gh CLI 인증/네트워크 필요. plan.json manifest 는 로컬 file
- **Claude 시작 시 컨텍스트 효율** — manifest 50라인 즉시 로드 vs `gh api` 여러 번 호출
- **GitHub 의존도 낮춤** — repo 마이그레이션 / GitHub down 시에도 prim 정보 유지
