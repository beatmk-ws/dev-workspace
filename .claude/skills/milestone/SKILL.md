---
name: milestone
description: 새 milestone (vX.Y.Z 또는 phase-N-name) 시작 시 인프라 일괄 셋업 — GitHub milestone 생성 (multi-repo 동시) + 작업 브랜치 분기 + plan.json openMilestones 갱신. 새 시리즈 진입 시 정체성 확인 + 메모리 hint. 빈 arg 시 plan.json 의 next 추천 + 직접 입력 select.
allowed_tools: [Bash, Read, Edit, Write, AskUserQuestion]
---

# `/milestone [name]` — 새 milestone + branch 시작

새 작업 단위 시작 시 매번 같은 잡일 (gh milestone create × N repos + git branch × N repos + plan.json edit + 시리즈 정체성 메모리) 자동화. `/release` 가 닫는 것의 반대 방향 — milestone 의 lifecycle start.

**Why**: 새 minor release 진입 시 4 repo 각각 milestone 만들고 4 repo 각각 branch 만들고 plan.json 손대고... 빼먹기 쉽고 4 repo 사이에 이름 typo 도 자주. `/milestone v0.5.4` 한 번이면 끝.

---

## Args

`$ARGUMENTS` — **선택**: milestone 이름
- `v0.5.4` — 정규 minor (branch 동명 `v0.5.4`)
- `v0.7.0` — 새 시리즈 첫 milestone (정체성 확인 phase 추가)
- `v0.5.4-hotfix` — hotfix 형태 (단, hotfix 는 `/hotfix` 권장 — stash 로직 포함)
- `phase-7-graph` — 장기 phase 트랙 (branch `feature/phase-7-graph`, milestone optional)
- 비어 있으면 Phase 0 에서 plan.json `next` 추천 + 직접 입력 select

옵션 flag:
- `--no-branch` — milestone 만 생성, branch 안 만듦
- `--description="..."` — milestone description (기본: plan.json `milestoneRefs[name]` 또는 사용자 입력)
- `--repos=dashboard,be,container` — 특정 repo 만 (default: 모든 multi-repo)
- `--from=main` — branch base (default: main)
- `--no-confirm` — 추측값 그대로 진행 (위험)
- `--no-plan-update` — plan.json 갱신 스킵

---

## Phase 0 — Pre-flight + 이름 선택

### 0a. plan.json + multi-repo 감지

```bash
PLAN=$(cat .context/plan.json 2>/dev/null)
[[ -z "$PLAN" ]] && { echo "❌ plan.json 없음. /setup 먼저 실행"; exit 1; }

# multi-repo 감지
if echo "$PLAN" | grep -q "{dashboard,be,container}\|{dashboard,be}"; then
  IS_MULTI_REPO=true
  # plan.json sourceOfTruth.tasks 에서 repo 패턴 파싱
  # 또는 사용자 working directory 의 sibling 폴더에서 추론
fi

# gh auth
gh auth status 2>&1 | grep -q "Logged in" || { echo "❌ gh CLI 인증 필요"; exit 1; }
```

### 0b. 빈 arg 시 next 추천 + select

`$ARGUMENTS` 가 비어 있으면:

```bash
# plan.json 의 currentSeries.*.next 와 openMilestones[0] 수집 (이미 열린 것은 제외)
NEXT_CANDIDATES=$(echo "$PLAN" | jq -r '
  .currentSeries | to_entries[] |
  .value.next // empty
' | grep -v '^$')

# 기존 open milestone (서버에서 중복 확인)
EXISTING_OPEN=$(for repo in $REPOS; do
  gh api "repos/$OWNER/$repo/milestones?state=open" --jq '.[].title'
done | sort -u)
```

`AskUserQuestion`:

```
Question header: "새 milestone 이름"

Question:
  어떤 milestone 으로 시작? (이미 open 인 것은 제외)

  plan.json next 추천:
    - v0.5.4 (log parser polish)
    - v0.7.0 (perf overhaul 시작 — 새 시리즈)

Options (최대 3개 + Other):
  - v0.5.4 (next, log parser polish)
  - v0.7.0 (next, perf overhaul — 새 시리즈)
  - v0.6.3 (next, workspace 기능 추가)
  - Other / 직접 입력
```

"Other" 선택 시 follow-up free-form question:
```
Question: "milestone 이름 입력 (예: v0.5.5 / phase-8-xxx / v0.5.4-rc1):"
```

### 0c. 이름 검증 + 분류

```bash
NAME="$1_또는_select_결과"
[[ -z "$NAME" ]] && { echo "❌ 이름 미입력"; exit 1; }

# 분류
if [[ "$NAME" =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-[a-z0-9]+)?$ ]]; then
  KIND="version"
  BRANCH_NAME="$NAME"  # 예: v0.5.4 → branch v0.5.4 (no feature/ prefix)
elif [[ "$NAME" =~ ^phase-[0-9]+- ]]; then
  KIND="phase"
  BRANCH_NAME="feature/$NAME"  # 예: phase-7-graph → feature/phase-7-graph
else
  echo "❌ Invalid milestone name. v0.X.Y / v0.X.Y-suffix / phase-N-name"
  exit 1
fi

# hotfix 패턴이면 /hotfix 권장 안내
if [[ "$NAME" =~ -hotfix$ ]]; then
  echo "⚠ -hotfix 패턴은 /hotfix skill 사용 권장 (stash + main checkout 자동)"
  # AskUserQuestion: "그래도 /milestone 으로 진행할까?"
fi
```

### 0d. 시리즈 매핑

```bash
# 시리즈 추출 (v0.5.4 → v0.5.x)
if [[ "$KIND" == "version" ]]; then
  SERIES=$(echo "$NAME" | sed -E 's/^(v[0-9]+\.[0-9]+)\..*/\1.x/')
fi

# plan.json 의 currentSeries 에 이 시리즈가 이미 있나?
SERIES_EXISTS=$(echo "$PLAN" | jq -r ".currentSeries[\"$SERIES\"]")
if [[ "$SERIES_EXISTS" == "null" ]]; then
  IS_NEW_SERIES=true
  echo "⚠ 새 시리즈 $SERIES — 정체성 확인 필요"
fi
```

---

## Phase 1 — 새 시리즈면 정체성 확인

`IS_NEW_SERIES=true` 면 추가 step:

`AskUserQuestion`:
```
Question header: "새 시리즈 $SERIES 정체성"

Question:
  $SERIES 는 plan.json 에 없는 새 시리즈입니다.
  이 시리즈의 한 줄 정체성은? (memory/feedback-version-series-identity.md 에 추가됨)

  예시:
  - "포렌식 엔진 기능 고도화/추가" (v0.5.x)
  - "dev-workspace (notion-like 동시편집 도구)" (v0.6.x)
  - "EnCase 성능 overhaul + viewer" (v0.7.x)

Options:
  - free-form 입력
```

응답을 받으면 메모리 + plan.json 갱신 (Phase 5 에서).

새 시리즈가 아니면 이 phase 스킵.

---

## Phase 2 — 추측 결과 confirm

이름 / branch / repos / description 을 종합해서 사용자에게 확인:

`AskUserQuestion`:
```
새 milestone 셋업:

  Name:        $NAME
  Kind:        $KIND (version | phase)
  Series:      $SERIES (active | new)
  Branch:      $BRANCH_NAME (from $FROM_BRANCH)
  Repos:       $REPOS (cir-forensic-ai-{dashboard,be,container} | dev-workspace-only | ...)
  Description: $DESCRIPTION (자동 추측 또는 plan.json milestoneRefs)

이 설정으로 진행?

Options:
  - yes
  - edit-description (description 만 수정)
  - edit-repos (특정 repo 만 적용)
  - edit-branch (branch 이름 수정 / --no-branch 로)
  - cancel
```

`--no-confirm` 이면 그대로 진행.

---

## Phase 3 — Milestone 생성 (per repo)

```bash
for repo in $REPOS; do
  # 이미 있나?
  EXISTS=$(gh api "repos/$OWNER/$repo/milestones?state=all" --jq ".[] | select(.title==\"$NAME\") | .number")
  if [[ -n "$EXISTS" ]]; then
    echo "  ✓ $repo: milestone $NAME 이미 존재 (#$EXISTS) — 스킵"
    continue
  fi

  # 생성
  gh api -X POST "repos/$OWNER/$repo/milestones" \
    -f title="$NAME" \
    -f description="$DESCRIPTION" \
    -f state="open" 2>&1 | jq -r '.number' > /dev/null
  echo "  ✓ $repo: milestone $NAME 생성"
done
```

---

## Phase 4 — Branch 생성 (per repo)

`--no-branch` 면 스킵.

```bash
# 현재 working tree dirty 체크 (cir 만)
[[ -n "$(git status --short)" ]] && {
  # AskUserQuestion: "현재 working tree dirty. stash 후 진행 / cancel?"
  # yes 면 stash
  git stash push -u -m "milestone-$NAME-stash"
}

for repo in $REPOS; do
  cd "$repo_dir"

  # base branch up-to-date
  git fetch --quiet origin "$FROM_BRANCH"
  git checkout "$FROM_BRANCH" && git pull --ff-only

  # branch 이미 있나?
  if git branch -a | grep -q "$BRANCH_NAME"; then
    echo "  ✓ $repo: branch $BRANCH_NAME 이미 존재 — 스킵"
    continue
  fi

  git checkout -b "$BRANCH_NAME"
  git push -u origin "$BRANCH_NAME"
  echo "  ✓ $repo: branch $BRANCH_NAME 생성 + push"
done

# cir (orchestrator repo) 에서 마지막에 새 브랜치 checkout 상태로
echo "✅ Working tree 가 $BRANCH_NAME 로 전환됨"
```

---

## Phase 5 — plan.json + 메모리 갱신

`--no-plan-update` 면 스킵.

### 5a. plan.json

```bash
# currentSeries.<series>.openMilestones 에 추가 (중복 방지)
# 새 시리즈면 currentSeries.<series> 자체 추가 (identity / next / openMilestones / milestoneRefs)
```

`Edit` tool 로 plan.json 수정:
- 기존 시리즈: `openMilestones` 배열에 `$NAME` 추가 + `milestoneRefs.$NAME` = description 추가
- 새 시리즈: 새 key 통째로 추가

### 5b. 시리즈 정체성 메모리 (새 시리즈만)

`memory/feedback-version-series-identity.md` 에 한 줄 append:
```
- **$SERIES** = $IDENTITY
```

또는 `MEMORY.md` 에 새 메모리 파일 생성 (이름: `series-identity-$SERIES.md`).

---

## Phase 6 — (옵션) 초기 issue seed

> **⚠ 강제 룰 (v0.5.5 #43)**: initial issue seed 는 **반드시 `Skill('issue', ...)` 를 통해 생성**. raw `gh issue create` 직접 호출 금지. 이유:
> - `/issue` skill 이 Project add + Status=Todo + Series/Priority/Validation field 일괄 처리 (manifest-style)
> - raw gh 사용 시 Project board 누락 → post-commit hook 의 In Progress 전이가 silent fail
> - 검증 layer: `.claude/hooks/todowrite-issue-validate.sh` 가 todo 의 `#N` 존재를 PreToolUse 에서 강제 — issue 가 Project 에 없으면 다음 단계 진행 불가

`AskUserQuestion`:
```
Question header: "초기 issue seed?"

Question:
  $NAME milestone 에 미리 생성할 issue 가 있나?
  (각 issue 는 description 만 받고, /issue skill 의 추측 + body 생성 그대로 사용)

Options:
  - yes (개수 입력 → 차례로 description 받음)
  - skip — 나중에 /issue 로 추가
```

yes 면 개수만큼 반복:
```
Question: "Issue $i/$N 의 description (자연어):"
→ Skill tool 로 `/issue` 호출 (skill name='issue', args="<description> --milestone=$NAME"). raw `gh issue create` 금지.
→ skill 의 Phase 3+4+5+6 가 Project add + field 세팅까지 일괄 처리.
```

---

## Phase 7 — 결과 report

```
✅ Milestone $NAME 셋업 완료

  Milestone:  $NAME (multi-repo: 3 repos created)
              https://github.com/$OWNER/$REPO/milestone/$NUM
  Branch:     $BRANCH_NAME (3 repos pushed to origin)
              현재 working tree = $BRANCH_NAME
  plan.json:  currentSeries.$SERIES.openMilestones += [$NAME]
              currentSeries.$SERIES.milestoneRefs.$NAME = "$DESCRIPTION"
  Memory:     [새 시리즈만] $SERIES 정체성 추가
  Initial issues: $N created (또는 0)

다음 단계:
  - /issue [description] 으로 작업 분해
  - 작업 시작 → commit (Refs #N)
  - 완료 후 /release $NAME
```

---

## 실패 시 복구

- Phase 0 plan.json 없음: `/setup` 먼저
- Phase 3 milestone 이미 존재: 스킵 (재실행 안전)
- Phase 4 branch 이미 존재 origin push 충돌: 사용자 명시적 `git push -f` 또는 다른 이름
- Phase 4 working tree dirty 후 cancel: `git stash pop` 으로 복원
- Phase 5 plan.json 충돌: 사용자 manual edit 후 재실행 (`--no-plan-update` 로 5만 스킵)
- 일부 repo 만 성공: 다음 실행 시 idempotent 하게 스킵 (이미 존재 체크)

---

## /hotfix 와 차이점

| 항목 | `/milestone` | `/hotfix` |
|---|---|---|
| 트리거 | 신규 작업 단위 시작 | 릴리즈된 시리즈의 회귀 발견 |
| Branch base | main (또는 `--from`) | 항상 main |
| Branch 이름 | `vX.Y.Z` 또는 `feature/phase-N-...` | 항상 `vX.Y.Z-hotfix` |
| 현재 작업 stash | 사용자 confirm 후 | 자동 (룰) |
| Issue 생성 | 옵션 (Phase 6) | 필수 (회귀 1건) |
| Milestone | 새로 만듦 | 새로 만듦 (-hotfix) |
| 사용 빈도 | 시리즈/phase 시작 마다 | 회귀 발견할 때만 |
