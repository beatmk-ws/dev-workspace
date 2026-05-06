---
name: issue
description: 작업 중 새 기능/버그 idea 가 나오면 자연어 description 으로 GitHub Issue 즉시 생성. 시리즈/milestone/priority/repo 자동 추측 + 사용자 confirm + Project board 추가 + (옵션) 즉시 branch 분기. 한 issue 에 여러 fix 섞이는 것 방지 (별도 issue 강제).
allowed_tools: [Bash, Read, AskUserQuestion]
---

# `/issue <description>` — 작업 중 새 issue 빠른 생성

작업 중 사용자가 "파일트리에 검색 기능 추가하자" 식의 새 idea 를 말할 때 → 즉시 GitHub Issue + milestone + project + (옵션) branch 까지 한 번에. 머릿속에 두지 말고 issue 화 강제.

**Why**: 작업 흐름 중 나오는 신규 idea 를 그 자리에서 issue 로 박지 않으면 (a) 잊어버리거나 (b) 현재 작업에 섞여서 release scope 망가지거나 (c) 사용자 kanban 에만 적고 GitHub 와 sync 안 됨. `/issue` 는 마찰 줄여서 매번 issue 로 박는 습관 강제.

---

## Args

`$ARGUMENTS` — 필수: 자연어 description (예: `파일트리에 현재 폴더 기준 하위 검색 추가`)

옵션 flag:
- `--milestone=v0.X.Y` — milestone 명시 (없으면 추측 + confirm)
- `--repo=<name>` — repo 명시 (multi-repo 만)
- `--label=feature|bug|chore|hotfix` — type 명시 (없으면 추측)
- `--priority=P0|P1|P2|P3` — priority 명시 (없으면 추측)
- `--branch` — issue 생성 후 즉시 작업 브랜치 분기 (`vX.Y.Z-issue-N-slug`)
- `--no-confirm` — 추측값 그대로 (사용자 빠른 진행, 위험)

---

## Phase 0 — Context 로드

```bash
# .claude/plan.json 에서 currentSeries 읽기 (manifest only)
PLAN=$(cat .claude/plan.json 2>/dev/null)
[[ -z "$PLAN" ]] && { echo "⚠ plan.json 없음. /setup 먼저 실행 권장"; exit 1; }

# 현재 시리즈 manifest 추출 (Claude 가 JSON parse)
# - currentSeries.* 의 active milestone / next milestone
# - milestoneRefs (description)
# - maintenanceBranches

# multi-repo 감지
[[ "$(echo "$PLAN" | jq -r .sourceOfTruth.tasks)" =~ "{" ]] && IS_MULTI_REPO=true

# memory/feedback-version-series-identity.md 의 시리즈 정체성 로드 (Claude 가 read)
```

---

## Phase 1 — Description parse + 추측

자연어 `$ARGUMENTS` 을 분석 → title / type / series / milestone / priority / repo 추측.

### Type 추측 (키워드 기반)

| 키워드 | Type |
|---|---|
| "추가", "구현", "개발", "신규", "지원", "support" | `feature` |
| "fix", "수정", "버그", "회귀", "안 됨", "에러" | `bug` (또는 hotfix 면 `hotfix`) |
| "리팩토링", "정리", "문서", "deps", "build" | `chore` |
| "회귀", + 릴리즈된 시리즈 멘션 | `hotfix` |

### Series 추측 (정체성 기반)

memory/feedback-version-series-identity.md 의 시리즈 정체성 + description 키워드 매칭:

| 키워드 | 시리즈 추측 |
|---|---|
| (시리즈 정체성 키워드) | 매칭되는 시리즈 |
| 모호하면 | currentSeries 의 active 시리즈 default |

예시 (CIR Forensic):
- "파일트리 검색" → `track:forensic` keyword → `series:v0.5.x` → milestone 후보 `v0.5.5`
- "워크스페이스 단축키" → `track:workspace` → `series:v0.6.x` → `v0.6.3`
- "hex viewer 가속" → `track:perf` → `series:v0.7.x` → `v0.7.0`

### Priority 추측

| description 패턴 | Priority |
|---|---|
| "보안", "데이터 손실", "차단", "release blocker" | P0-critical |
| "사용자 워크플로 영향", "자주 사용", "필수" | P1-high |
| 일반 기능 추가 | P2-medium (default) |
| "nice-to-have", "여유 시간", "polish" | P3-low |

### Repo 추측 (multi-repo)

| description 키워드 | Repo |
|---|---|
| "UI", "버튼", "페이지", "화면", "툴팁", "drawer" | dashboard (FE) |
| "API", "endpoint", "DB", "쿼리", "마이그레이션", "ORM" | be |
| "container", "C++", "파서", "엔진", "이미지 분석" | container |
| 모호 / cross-repo | 사용자에게 질문 |

### Title 자동 생성

`[milestone] description (정리)` — description 을 simple title 형태로 트리밍.
예: "파일트리에 현재 폴더 기준 하위 검색 추가" → `[v0.5.5] 파일트리 현재 폴더 기준 하위 검색`

---

## Phase 2 — 추측 결과 사용자 confirm

`AskUserQuestion`:
```
새 issue 추측 결과:

  Title:     [v0.5.5] 파일트리 현재 폴더 기준 하위 검색
  Type:      feature
  Series:    v0.5.x (forensic engine)
  Milestone: v0.5.5
  Priority:  P2-medium (일반 기능 추가)
  Repo:      cir-forensic-ai-dashboard
  Labels:    feature, series:v0.5.x, track:forensic, P2-medium

이 정보로 issue 생성?
- yes — 그대로 진행
- edit — 어떤 field 를 수정할지 묻기
- cancel
```

`--no-confirm` 이면 그대로 진행.

---

## Phase 3 — Issue body 자동 생성

Type 별 template 사용 (`.github/ISSUE_TEMPLATE/{type}.md`). description 을 적절한 섹션에 채움.

### Feature template body 예시

```markdown
## Why
[description 에서 motivation 추출. 모호하면 "TBD — 사용자 확인 필요"]

## What
[description 의 구체적 요구사항]

## Series & Track
- [x] v0.5.x (forensic engine) ← 추측
- [ ] v0.6.x (dev-workspace)
- [ ] v0.7.x (EnCase perf overhaul)

## Priority
- [ ] P0 — critical
- [ ] P1 — high
- [x] P2 — medium ← 추측
- [ ] P3 — low

## Importance / Justification
[Claude 가 priority 근거 짧게 — "분석가 자주 쓰는 파일트리 navigation 개선"]

## Scope
- [x] Dashboard (FE) ← 추측
- [ ] BE
- [ ] Container

## Validation status
- [ ] 사양 / 디자인 confirmed
- [ ] 구현 완료
- [ ] type-check / lint / build 통과
- [ ] Acceptance criteria 통과
- [ ] 사용자 UAT 통과

## Acceptance criteria
- [ ] [Claude 가 description 기반 1~3 개 추측, 모호하면 placeholder]
- [ ]

## Out of scope
- (해당 없음 / 사용자 명시 시)
```

---

## Phase 4 — Issue 생성 + Project 추가

```bash
# Issue 생성
ISSUE_URL=$(gh issue create \
  --repo "$OWNER/$REPO" \
  --milestone "$MILESTONE" \
  --label "$LABELS" \
  --title "$TITLE" \
  --body "$BODY" \
  | tail -1)

# Project 추가
PROJECT_NUM=$(cat .claude/plan.json | jq -r '.sourceOfTruth.kanban' | grep -oE 'projects/[0-9]+' | grep -oE '[0-9]+')
gh project item-add $PROJECT_NUM --owner "$OWNER" --url "$ISSUE_URL"

# Custom field 갱신 (Series, Track, Priority)
ITEM_ID=$(gh project item-list $PROJECT_NUM --owner "$OWNER" --format json | jq -r ".items[] | select(.content.url==\"$ISSUE_URL\") | .id")
# Series field 업데이트
gh project item-edit --id "$ITEM_ID" --project-id "$PROJECT_ID" --field-id "$SERIES_FIELD_ID" --single-select-option-id "$SERIES_OPTION_ID"
# Priority field
gh project item-edit --id "$ITEM_ID" --project-id "$PROJECT_ID" --field-id "$PRIORITY_FIELD_ID" --single-select-option-id "$PRIORITY_OPTION_ID"
# Validation Status = "Not Started"
gh project item-edit --id "$ITEM_ID" --project-id "$PROJECT_ID" --field-id "$VALIDATION_FIELD_ID" --single-select-option-id "$NOT_STARTED_OPTION_ID"

echo "✅ Issue created: $ISSUE_URL"
```

---

## Phase 5 — plan.json manifest 갱신 (필요 시)

새 milestone 인 경우 (예: 다음 시리즈 첫 issue) plan.json 의 `currentSeries.<series>.openMilestones` 또는 `next` 갱신:

```bash
# milestone 이 plan.json 에 없으면 추가 (사용자에게 confirm)
EXISTING=$(cat .claude/plan.json | jq -r ".currentSeries[\"$SERIES\"].openMilestones[]" | grep -c "^$MILESTONE$")
if [[ "$EXISTING" == "0" ]]; then
  echo "⚠ Milestone $MILESTONE 가 plan.json 에 없음. 추가할까?"
  # AskUserQuestion → yes 면 plan.json 갱신
fi
```

---

## Phase 6 — (옵션) 즉시 branch 분기

`--branch` flag 또는 사용자가 "지금 작업 시작할까?" 에 yes:

```bash
# Branch name: vX.Y.Z-issue-N-slug
SLUG=$(echo "$TITLE" | tr -cd '[:alnum:][:space:]_-' | tr ' ' '-' | tr '[:upper:]' '[:lower:]' | cut -c1-30)
BRANCH="${MILESTONE}-issue-${ISSUE_NUM}-${SLUG}"

# 현재 작업 dirty 면 stash
[[ -n "$(git status --short)" ]] && {
  echo "⚠ 현재 working tree dirty. stash 후 분기?"
  # AskUserQuestion → yes 면 stash
}

git checkout -b "$BRANCH"
echo "✅ Branch $BRANCH 분기. 작업 시작 가능."
```

---

## Phase 7 — 결과 report

```
✅ Issue 생성 완료

  #N  $TITLE
       $ISSUE_URL

  Milestone:   $MILESTONE
  Series:      $SERIES (track: $TRACK)
  Priority:    $PRIORITY
  Repo:        $REPO
  Project #N:  added with custom fields

[--branch flag 시]
  Branch:      $BRANCH (분기 완료, working tree 준비)

다음 단계:
- 코드 작업 → commit (Refs #N) → 마지막 commit (Closes #N)
- /release $MILESTONE 로 릴리즈
```

---

## 한 issue 에 여러 fix 섞기 방지

사용자가 작업 중 `/issue` 를 *여러 번* 부를 때:
- 매번 별도 issue 강제 (한 description = 한 issue)
- "이거 #N 에 추가해도 돼?" 식 요청은 **거절**: "scope 분리 위해 별도 issue 권장"
- 정말 같은 issue 에 추가가 맞다면 (예: acceptance criteria 보강) → `gh issue edit #N` 으로 body 수정 (별도 skill 또는 manual)

---

## 실패 시 복구

- gh CLI 인증 실패: `gh auth login`
- milestone 없음: `gh api -X POST repos/$OWNER/$REPO/milestones -f title="$MILESTONE"` 자동 생성 옵션 + 사용자 confirm
- label 없음: 자동 create
- Project 추가 실패: issue 는 생성됬으니 사용자 manual `gh project item-add`
- Branch 분기 실패: dirty / 같은 이름 존재 → 사용자 명시적 옵션
