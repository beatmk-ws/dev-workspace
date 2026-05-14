---
name: issue
description: 작업 중 새 기능/버그 idea 가 나오면 자연어 description 으로 GitHub Issue 즉시 생성. description 없으면 dialog 로 입력 받음. 첨부 이미지 자동 해석. 유사 기존 issue 검색 후 supplement 또는 신규 생성. 시리즈/milestone/priority/repo 자동 추측 + 사용자 confirm + Project board 추가 + (옵션) 즉시 branch 분기.
allowed_tools: [Bash, Read, AskUserQuestion]
---

# `/issue [description]` — 작업 중 새 issue 빠른 생성

작업 중 사용자가 "파일트리에 검색 기능 추가하자" 식의 새 idea 를 말할 때 → 즉시 GitHub Issue + milestone + project + (옵션) branch 까지 한 번에. 머릿속에 두지 말고 issue 화 강제.

**Why**: 작업 흐름 중 나오는 신규 idea 를 그 자리에서 issue 로 박지 않으면 (a) 잊어버리거나 (b) 현재 작업에 섞여서 release scope 망가지거나 (c) 사용자 kanban 에만 적고 GitHub 와 sync 안 됨. `/issue` 는 마찰 줄여서 매번 issue 로 박는 습관 강제.

---

## Args

`$ARGUMENTS` — **선택**: 자연어 description (예: `파일트리에 현재 폴더 기준 하위 검색 추가`).
- 비어 있으면 Phase 1 에서 `AskUserQuestion` 으로 입력 받음.
- 직전 user 메시지에 이미지 첨부가 있으면 Phase 1 에서 자동 해석하여 description 보강.

옵션 flag:
- `--milestone=v0.X.Y` — milestone 명시 (없으면 추측 + confirm)
- `--repo=<name>` — repo 명시 (multi-repo 만)
- `--label=feature|bug|chore|hotfix` — type 명시 (없으면 추측)
- `--priority=P0|P1|P2|P3` — priority 명시 (없으면 추측)
- `--branch` — issue 생성 후 즉시 작업 브랜치 분기 (`vX.Y.Z-issue-N-slug`)
- `--no-confirm` — 추측값 그대로 (사용자 빠른 진행, 위험)
- `--no-search` — 유사 issue 검색 스킵 (Phase 2)

---

## Phase 0 — Context 로드 (new plan structure)

```bash
# .context/plan.json (index) 에서 manifest 읽기
PLAN=$(cat .context/plan.json 2>/dev/null)
[[ -z "$PLAN" ]] && { echo "⚠ plan.json 없음. /setup 먼저 실행 권장"; exit 1; }

# 현재 milestone + lastReleased + 전체 milestones map
CURRENT_MS=$(jq -r .currentMilestone <<< "$PLAN")        # 예: v0.5.x
CURRENT_MS_FILE=$(jq -r ".milestones[\"$CURRENT_MS\"].file" <<< "$PLAN")  # 예: milestones/v0.5.x.json
LAST_RELEASED=$(jq -r '.lastReleased // empty' <<< "$PLAN")

# 현재 milestone 파일 read (있으면)
[ -n "$CURRENT_MS_FILE" ] && CURRENT_MS_DATA=$(cat ".context/$CURRENT_MS_FILE" 2>/dev/null)

# Workspace mode (services.json 존재) 면 sibling service repos manifest
SERVICES=$(jq -r '.services // [] | .[] | "\(.name):\(.role):\(.gh)"' .context/services.json 2>/dev/null)

# multi-repo 감지: services.json 의 services 비어있지 않거나, services 가 1+
IS_MULTI_REPO=false
[ -n "$SERVICES" ] && IS_MULTI_REPO=true

# memory/feedback-version-series-identity.md 의 시리즈 정체성 로드 (Claude 가 read)
```

---

## Phase 1 — Input 수집 (description + 첨부 이미지)

### 1a. Description 확보

`$ARGUMENTS` 가 비어 있거나 whitespace 만 있으면 `AskUserQuestion` 으로 입력 받기:

```
Question header: "새 issue description"
Question:
  새 issue 의 내용을 자연어로 입력해주세요.

  예시:
  - "파일트리에 현재 폴더 기준 하위 검색 추가"
  - "분석 #94 에서 GPT 5 partition 인데 stage row 1개만 표시되는 회귀"
  - "EnCase 처럼 파티션별 root tree 계층 표시"

  (비워두고 cancel 하면 issue 생성 중단)
```

`AskUserQuestion` 의 옵션은 자유 입력 (single-question, free-form). 응답이 비어 있거나 사용자가 cancel 하면 skill 종료.

`$ARGUMENTS` 가 있으면 그대로 사용. 단, 이미지 해석 결과로 보강될 수 있음.

### 1b. 첨부 이미지 해석

**직전 user 메시지 (또는 직전 ~3 user 메시지) 에 이미지 첨부가 있는지 확인**한다. Claude 는 conversation context 에서 이미지를 본다 — `/issue` 호출 직전 사용자가 스크린샷이나 사진을 올렸으면 그것은 거의 항상 이 issue 의 reference.

이미지가 있으면:
1. 이미지의 핵심 요소를 한 줄로 기술 (예: "EnCase Evidence Tree, 5 GPT 파티션, NTFS root 안에 $BadClus·$Extend·SQLServer·System Volume Information 노드")
2. description 과 결합:
   - description 이 모호하면 이미지가 의미하는 바를 추론하여 description 을 명확화
   - description 이 구체적이면 이미지를 "참고 이미지" 로 부속
3. Phase 5 (Body 생성) 에서 이미지 설명을 issue body 의 "## Reference / 첨부 이미지" 섹션에 포함

**이미지가 없으면 이 step 스킵**.

---

## Phase 2 — 유사 기존 issue 검색

`--no-search` flag 가 없는 한 항상 실행.

### 2a. 키워드 추출

description (+ 이미지 해석) 에서 distinctive keywords 2~4 개 추출:
- 한국어 stop words 제거 (`은/는/이/가/을/를/에/에서/의/도/추가/구현/개발/하자/해줘`)
- 명사 위주 (예: "파일트리", "검색", "EnCase", "파티션", "stage row")
- 영문 약어/고유명사 우선

### 2b. gh search

```bash
# 멀티 repo 면 owner 단위 search
KEYWORDS="파일트리 검색"  # 예시
gh search issues --owner "$OWNER" --limit 10 --json number,title,repository,state,url --jq '.' "$KEYWORDS"

# Single repo
gh issue list --repo "$OWNER/$REPO" --search "$KEYWORDS" --state all --limit 10 --json number,title,state,url
```

여러 키워드 조합 시도 (and / 따로따로) — 가장 hit 많은 query 결과 채택.

### 2c. 사용자 confirm

검색 결과가 1+ 건이면 `AskUserQuestion`:

```
Question header: "유사 issue 발견"
Question:
  비슷한 issue 가 이미 있습니다 — 어떻게 처리할까?

Options:
  - #N1: <title> (state) — 이 issue 에 supplement (body 보강 + 새 acceptance criteria 추가)
  - #N2: <title> (state) — 이 issue 에 supplement
  - #N3: <title> (state) — 이 issue 에 supplement
  - 별도 신규 issue 생성 (기존 것과 다른 scope)
```

검색 결과 0 건이면 자동으로 신규 생성 진행.

### 2d. Supplement 모드 분기

사용자가 기존 issue 선택하면:
1. `gh issue view #N --json body,labels,milestone,assignees` 로 현재 상태 fetch
2. 기존 body 에 새 description / 이미지 설명을 **추가** (기존 내용 삭제 X):
   ```markdown
   ## Original (생성 시점)
   <기존 body 그대로>

   ## Update <YYYY-MM-DD>
   <새 description>

   ## Reference / 첨부 이미지 (있을 때)
   <이미지 해석>

   ## Additional acceptance criteria
   - [ ] <새로 추가>
   ```
3. `AskUserQuestion` 으로 "이 보강 내용으로 #N body 업데이트?" 최종 confirm
4. `gh issue edit #N --body "<merged>"` 실행
5. (옵션) 새 commit/branch 가 필요하면 그 issue 번호 그대로 사용
6. Phase 7 으로 skip — 신규 생성 단계 (Phase 3~6) 우회

신규 생성 모드면 그대로 Phase 3 진행.

---

## Phase 3 — Description parse + 추측

description (+ 이미지 해석 결과) 분석 → title / type / series / milestone / priority / repo 추측.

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
| "UI", "버튼", "페이지", "화면", "툴팁", "drawer", "evidence tree", "viewer" | dashboard (FE) |
| "API", "endpoint", "DB", "쿼리", "마이그레이션", "ORM" | be |
| "container", "C++", "파서", "엔진", "이미지 분석" | container |
| 모호 / cross-repo | 사용자에게 질문 |

### Title 자동 생성

`[milestone] description (정리)` — description 을 simple title 형태로 트리밍.
예: "파일트리에 현재 폴더 기준 하위 검색 추가" → `[v0.5.5] 파일트리 현재 폴더 기준 하위 검색`

---

## Phase 4 — 추측 결과 사용자 confirm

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
  Reference: <이미지 첨부 1건 — EnCase Evidence Tree>  ← 이미지 있을 때만

이 정보로 issue 생성?

Options:
  - yes — 그대로 진행
  - edit — 어떤 field 를 수정할지 묻기 (follow-up question)
  - cancel
```

`--no-confirm` 이면 그대로 진행.

`edit` 선택 시 follow-up `AskUserQuestion` 으로 milestone / priority / repo / type 중 어느 것 수정할지 + 새 값 받기.

---

## Phase 5 — Issue body 자동 생성

Type 별 template 사용 (`.github/ISSUE_TEMPLATE/{type}.md`). description + 이미지 해석을 적절한 섹션에 채움.

### Feature template body 예시 (이미지 첨부 + 유사 issue 참고 케이스)

```markdown
## Why
[description 에서 motivation 추출. 모호하면 "TBD — 사용자 확인 필요"]

## What
[description 의 구체적 요구사항]

## Reference / 첨부 이미지
[이미지 첨부가 있을 때만 — Claude 가 본 내용 한 단락]
예: "사용자가 첨부한 EnCase Evidence Tree 스크린샷은 5 GPT 파티션 (Recovery / EFI / MSR / Basic data 4 / Basic data 5) 을 계층적으로 보여주며, NTFS 파티션 안에 [orphan] / [root] (시스템 파일 + 사용자 폴더 + System Volume Information) / [unallocated space] 가 분리 표시됨. 이 구조가 목표 UX."

## Related issues
[Phase 2 검색 결과가 있을 때만 — 직접 supplement 는 아니지만 관련된 것들]
- 참고: #N <title> (관련 부분: <ㅁㅁ>)
- 참고: #M <title>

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
- [ ] [Claude 가 description + 이미지 기반 1~3 개 추측, 모호하면 placeholder]
- [ ]

## Out of scope
- (해당 없음 / 사용자 명시 시)
```

---

## Phase 6 — Issue 생성 + Project 추가

```bash
# Issue 생성
ISSUE_URL=$(gh issue create \
  --repo "$OWNER/$REPO" \
  --milestone "$MILESTONE" \
  --label "$LABELS" \
  --title "$TITLE" \
  --body "$BODY" \
  | tail -1)

ISSUE_NUM=$(echo "$ISSUE_URL" | grep -oE '[0-9]+$')

# Project 추가 — new plan structure 에서 project number lookup 순서:
# 1) .claude/hooks/.project-cache.json (setup 이 채움 — workspace + service 모두)
# 2) .context/services.json (workspace mode)
# 3) 부재 시 사용자 안내 + skip (issue 는 생성됨, Project add 만 fail)
PROJECT_NUM=$(jq -r '.projectNumber // empty' .claude/hooks/.project-cache.json 2>/dev/null)
PROJECT_OWNER=$(jq -r '.projectOwner // empty' .claude/hooks/.project-cache.json 2>/dev/null)
[ -z "$PROJECT_NUM" ] && PROJECT_NUM=$(jq -r '.projectNumber // empty' .context/services.json 2>/dev/null)
[ -z "$PROJECT_OWNER" ] && PROJECT_OWNER=$(jq -r '.projectOwner // empty' .context/services.json 2>/dev/null)
[ -z "$PROJECT_OWNER" ] && PROJECT_OWNER="$OWNER"

if [ -z "$PROJECT_NUM" ]; then
  echo "⚠ Project number not found in .claude/hooks/.project-cache.json or .context/services.json"
  echo "   issue 는 생성됬으나 Project add 는 skip. /setup 으로 cache 채우면 다음부터 자동."
else
  gh project item-add $PROJECT_NUM --owner "$PROJECT_OWNER" --url "$ISSUE_URL"
fi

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

Supplement 모드면 이 phase 는 `gh issue edit` 으로 대체 (Phase 2d 참조).

---

## Phase 7 — Milestone 파일 issues[] 에 entry append (new structure)

issue 생성 직후 — `.context/milestones/<vX.Y.x>.json` 의 `issues[]` 에 새 entry append. master 가 다음 세션에서 milestone 파일 read 만으로 issue list 파악.

```bash
SERIES_KEY=$(echo "$MILESTONE" | sed -E 's/^(v[0-9]+\.[0-9]+)\..*/\1.x/')
MS_FILE=".context/milestones/${SERIES_KEY}.json"

[ -f "$MS_FILE" ] && node -e '
  const fs = require("fs");
  const f = "'$MS_FILE'";
  const m = JSON.parse(fs.readFileSync(f));
  m.issues = m.issues || [];
  // 중복 방지: 같은 n 이 이미 있으면 update, 아니면 push
  const existing = m.issues.findIndex(i => i.n === '$ISSUE_NUM');
  const entry = {
    n: '$ISSUE_NUM',
    title: "'$TITLE'",
    status: "open",
    track: "'$TRACK'",
    priority: "'$PRIORITY'"
  };
  if (existing >= 0) m.issues[existing] = entry;
  else m.issues.push(entry);
  fs.writeFileSync(f, JSON.stringify(m, null, 2) + "\n");
'
```

**plan.json index 자체는 갱신 X** — index 는 milestone 의 status / file 만 가리킴 (issue list X). issue 변경마다 index 손대지 않는 게 핵심.

**새 milestone 인 경우** (사용자가 `--milestone` 으로 plan.json 에 없는 새 vX.Y.x 지정):
- `AskUserQuestion`: "Milestone $MILESTONE 가 plan.json 에 없음. /milestone $MILESTONE 로 새 milestone 인프라 셋업할까? 아니면 그대로 issue 만 생성?"
- 후자 선택 시 — 사용자 책임. plan.json + milestone 파일 없이 진행 (warning).

---

## Phase 8 — (옵션) 즉시 branch 분기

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

## Phase 9 — 결과 report

```
✅ Issue 생성 완료 (또는 supplement 완료)

  #N  $TITLE
       $ISSUE_URL

  Milestone:   $MILESTONE
  Series:      $SERIES (track: $TRACK)
  Priority:    $PRIORITY
  Repo:        $REPO
  Project #N:  added with custom fields
  Reference:   <이미지 첨부 1건 분석 포함>  ← 있을 때만
  Related:     #N1, #N2  ← 검색 결과 참고 issue 가 있을 때만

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
- 단, Phase 2 의 supplement 모드는 "기존 issue 의 자연스러운 확장" 인 경우만 허용 (예: acceptance criteria 추가, 같은 기능의 추가 케이스)
- 별도 scope 면 "다른 issue 권장" 안내 후 신규 생성

---

## 실패 시 복구

- gh CLI 인증 실패: `gh auth login`
- milestone 없음: `gh api -X POST repos/$OWNER/$REPO/milestones -f title="$MILESTONE"` 자동 생성 옵션 + 사용자 confirm
- label 없음: 자동 create
- Project 추가 실패: issue 는 생성됬으니 사용자 manual `gh project item-add`
- Branch 분기 실패: dirty / 같은 이름 존재 → 사용자 명시적 옵션
- 유사 issue 검색 결과가 너무 많음 (10+): 키워드를 좁혀서 재검색 (사용자에게 더 구체적인 키워드 묻기)
- 이미지 해석 모호 (낮은 confidence): "이미지에서 확실히 보이는 것: ... / 추측: ..." 로 분리 기재 + 사용자 확인
