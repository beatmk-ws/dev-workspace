---
name: milestone
description: 새 milestone (vX.Y.Z 또는 phase-N-name) 시작 시 인프라 일괄 셋업 — codex 와 cross-design dialog 로 scope critique → GitHub milestone 생성 (multi-repo 동시) + 작업 브랜치 분기 + plan.json index + per-milestone 파일 작성. 새 시리즈 진입 시 정체성 확인. 빈 arg 시 plan.json 의 next 추천 + 직접 입력 select.
allowed_tools: [Bash, Read, Edit, Write, AskUserQuestion]
---

# `/milestone [name]` — 새 milestone + branch 시작 + codex cross-design

새 작업 단위 시작 시:
1. **Scope draft** — master 가 사용자와 dialog 로 issues/dependencies/estimates draft
2. **Codex cross-design** — 외부 모델 (gpt-5) 로 critique → missing concerns / over-scoped / edge cases (self-design confirmation bias 우회)
3. **사용자 review + 통합** — 1~3 iteration 후 확정
4. **인프라 일괄 셋업** — gh milestone create × N repos + git branch × N repos + plan.json index + `.context/milestones/<vX.Y.x>.json` 작성

`/release` 가 닫는 것의 반대 방향 — milestone 의 lifecycle start. Master Workflow Phase A (Design) 의 자동화.

**Why**: 빼먹기 쉬운 routine + master agent 의 design self-confirmation bias 둘 다 해결. Codex 가 다른 관점에서 보면 매번 1-2 개 critical miss 잡힘 (검증된 패턴 — cir-forensic v0.5.x 부터).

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
- `--no-cross-design` — codex critique phase 스킵 (hotfix / simple bump 또는 codex CLI 미설치 시)
- `--cross-design-iterations=N` — 최대 codex iteration 횟수 (default: 3)
- `--codex-model=gpt-5|gpt-4o` — codex 모델 (default: gpt-5)
- `--description="..."` — milestone description (기본: plan.json `milestones[name].identity` 또는 사용자 입력)
- `--repos=dashboard,be,container` — 특정 repo 만 (default: 모든 multi-repo)
- `--from=main` — branch base (default: main)
- `--no-confirm` — 추측값 그대로 진행 (위험)
- `--no-plan-update` — plan.json + milestone 파일 갱신 스킵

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

## Phase 2.1 — Scope draft (issues + dependencies + risks)

milestone 의 *내용* draft. Phase 2 가 high-level config 였다면 여기는 실제 작업 list.

Master 가 사용자와 dialog:

```yaml
# 작성 중 yaml — 사용자와 함께 갱신
milestoneName: $NAME
identity: $IDENTITY        # Phase 1 또는 Phase 2 description
issues:
  - title: "[bug] parser timeout on >1GB files"
    rationale: "사용자가 main repro 발견 — release 전 fix 필수"
    estimate: M             # S | M | L | XL
    track: backend          # frontend | backend | infra | docs | perf
    priority: P1            # P0 | P1 | P2 | P3
  - title: "[feature] retention policy editor"
    rationale: "v0.6.x deployment day 이전 사용자에게 필요"
    estimate: L
    track: frontend
    priority: P2
dependencies:
  - "retention policy editor needs DB migration v17 first"
  - "parser bug fix 가 retention work 보다 먼저 (parser 가 retention 기준 적용 대상)"
risks:
  - "1GB+ test asset 부재 — synthetic 생성 필요 (별도 chore issue)"
  - "retention editor UX 단순화 어려움 — design 미확정"
estimateSum: M + L + 2x chore = ~2 weeks
```

**Dialog 패턴**:
1. Master 가 plan.json `milestones[name].identity` + 사용자 발화 + (있으면) 이전 milestone codeReviews 를 root cause 로 issue 후보 1차 draft
2. 사용자에게 `AskUserQuestion` 으로 "이 draft 가 맞나? 추가/제외/수정할 것?" 묻기
3. 사용자 응답 반영 → 2 회 정도 iterate
4. 사용자가 "이대로 codex 에 critique" 시그널 보내면 Phase 2.5 진입

`--no-cross-design` flag 또는 codex CLI 미설치 시 — 이 phase 까지 끝내고 바로 Phase 3 으로.

---

## Phase 2.5 — Codex cross-design critique

`--no-cross-design` 면 SKIP. Self-design confirmation bias 우회용 외부 모델 critique.

### 2.5a. Codex CLI prereq

```bash
command -v codex >/dev/null || { echo "⚠ codex CLI 부재 — Phase 2.5 SKIP"; CROSS_DESIGN=false; }
[ -n "$OPENAI_API_KEY" ] || codex auth status 2>&1 | grep -q "logged" || { echo "⚠ OPENAI_API_KEY 또는 codex auth 미인증 — Phase 2.5 SKIP"; CROSS_DESIGN=false; }
```

prereq 실패 시 사용자 안내 후 Phase 3 으로 (기능적 차단 X — advisory only).

### 2.5b. Codex 호출

```bash
MODEL="${CODEX_MODEL:-gpt-5}"
PROJ_CTX=$(cat .context/context.json 2>/dev/null || echo "{}")
PLAN_IDX=$(cat .context/plan.json 2>/dev/null || echo "{}")
LAST_MS=$(jq -r '.lastReleased // empty' <<< "$PLAN_IDX")
LAST_MS_FILE=$(jq -r ".milestones[\"${LAST_MS}\"].file // empty" <<< "$PLAN_IDX")
LAST_MS_DATA=""
[ -n "$LAST_MS_FILE" ] && LAST_MS_DATA=$(cat ".context/$LAST_MS_FILE" 2>/dev/null || echo "{}")

cat > /tmp/milestone-cross-design-prompt.md <<EOF
You are a senior tech lead reviewing a milestone scope draft for a software project.

Critique this draft critically. Look for:
1. **Missing concerns** — security, perf, UX, ops, data integrity, rollback, observability, accessibility
2. **Over-scoped issues** — single "issue" that should be split into 2-3
3. **Wrong dependency ordering** — items that depend on others not listed first
4. **Missing test/validation work** — no "verify" steps for the proposed changes
5. **Underestimated efforts** — anything L that should probably be XL given the project's history
6. **Identity drift** — items that don't fit this milestone's stated identity (suggest different series)
7. **Risk gaps** — known historical risks not addressed

Output format (be concise — bullets only, no fluff):
- 🔴 Must-add: <missing critical concerns> — what + why
- 🟡 Should-split: <over-scoped items> — which item + how to split
- 🟠 Should-reorder: <dependency fixes> — A must come before B because …
- 💭 Questions: <clarifications needed> — what to ask the master
- ✅ Looks-fine: <what's already correct> — brief, max 3 bullets

---

## Draft scope

\`\`\`yaml
$DRAFT_YAML
\`\`\`

## Project context

\`\`\`json
$PROJ_CTX
\`\`\`

## Plan index

\`\`\`json
$PLAN_IDX
\`\`\`

## Last milestone (for pattern reference)

\`\`\`json
$LAST_MS_DATA
\`\`\`
EOF

codex exec --model "$MODEL" --prompt-file /tmp/milestone-cross-design-prompt.md 2>&1 | tee /tmp/milestone-cross-design-output.md
```

Codex CLI 의 정확한 argument 가 버전마다 다를 수 있음 (cross-review SKILL.md 참조). 첫 실행 시 `codex --help` 로 검증.

### 2.5c. 사용자 review + 통합

Codex 응답을 사용자에게 그대로 출력. `AskUserQuestion`:

```
Question header: "Codex critique 처리"

Question:
  Codex 가 draft 를 critique 했습니다 (위 출력 참조).
  어떻게 진행?

Options:
  - "integrate-and-rerun" — Must-add / Should-split 등을 draft 에 통합 후 codex 다시 한 번 (iteration ↑)
  - "integrate-and-proceed" — 통합 후 Phase 3 로 (codex 추가 호출 없이)
  - "partial-cherry-pick" — 어느 항목 적용할지 사용자가 선택
  - "skip-and-proceed" — codex 무시, draft 그대로 Phase 3 로
  - "abort" — milestone 셋업 중단
```

### 2.5d. Iteration cap

`--cross-design-iterations=N` (default: 3). 매 iteration 마다:
1. draft 갱신 → 사용자 confirm ("이렇게 반영해도 OK?")
2. 다시 2.5b 호출 → 2.5c
3. 사용자가 "integrate-and-proceed" 또는 "skip-and-proceed" 선택 또는 N 회 도달 → Phase 3

Iteration 도달 시 마지막 codex 응답을 milestone 파일의 `codexDesignReview` field 에 저장 (Phase 5 에서 함께 commit). 추후 추적용.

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

## Phase 5 — plan.json index + per-milestone file 작성

`--no-plan-update` 면 스킵.

신 plan 구조 — `.context/plan.json` 은 manifest only (경량 index), milestone 의 상세는 `.context/milestones/<vX.Y.x>.json` 에. 자세한 룰: `memory/feedback-plan-vs-issue-source-of-truth.md`.

### 5a. plan.json (index) 갱신

```bash
PLAN_PATH=".context/plan.json"
SERIES_KEY=$(echo "$NAME" | sed -E 's/^(v[0-9]+\.[0-9]+)\..*/\1.x/')  # v0.5.4 → v0.5.x
MS_FILE="milestones/${SERIES_KEY}.json"

# milestones[$SERIES_KEY] entry 추가/갱신, currentMilestone 도 갱신
node -e '
  const fs = require("fs");
  const p = JSON.parse(fs.readFileSync("'$PLAN_PATH'"));
  const key = "'$SERIES_KEY'";
  p.lastUpdated = new Date().toISOString().slice(0,10);
  p.currentMilestone = key;
  p.milestones = p.milestones || {};
  if (!p.milestones[key]) {
    p.milestones[key] = {
      status: "in_progress",
      identity: "'$IDENTITY'",
      file: "'$MS_FILE'"
    };
  } else {
    p.milestones[key].status = "in_progress";
    // identity 가 비어있으면 보강
    p.milestones[key].identity = p.milestones[key].identity || "'$IDENTITY'";
  }
  fs.writeFileSync("'$PLAN_PATH'", JSON.stringify(p, null, 2) + "\n");
'
```

### 5b. per-milestone file 작성

`.context/milestones/${SERIES_KEY}.json` — Phase 2.1 draft + Phase 2.5 codex review 결과 통합:

```bash
mkdir -p .context/milestones
cat > ".context/$MS_FILE" <<EOF
{
  "version": "$NAME.0",
  "milestoneIdentity": "$IDENTITY",
  "status": "in_progress",
  "createdAt": "$(date +%Y-%m-%d)",
  "branches": ["$BRANCH_NAME"],
  "scope": "$SCOPE_SUMMARY",
  "issues": $ISSUES_JSON_ARRAY,
  "decisions": $DECISIONS_JSON_ARRAY,
  "codexDesignReview": $CODEX_REVIEW_JSON,
  "codeReviews": {},
  "releaseTag": null,
  "completedAt": null
}
EOF
```

`$ISSUES_JSON_ARRAY` — Phase 2.1 draft 의 issues array. 각 issue 는 `{n, title, status, track, priority}` (n 은 Phase 6 에서 gh issue create 후 채워짐).

`$CODEX_REVIEW_JSON` — Phase 2.5 의 마지막 codex 응답 + iteration 횟수:
```json
{
  "iterations": 2,
  "model": "gpt-5",
  "lastReview": "<codex 응답 본문>",
  "appliedFindings": ["Must-add: rollback story for migration", "Should-split: retention editor into spec + impl"]
}
```

codex skip 시: `{"$note": "/milestone --no-cross-design 또는 codex CLI 미설치"}`.

### 5c. 시리즈 정체성 메모리 (새 시리즈만)

`IS_NEW_SERIES=true` 면 `memory/feedback-version-series-identity.md` 의 "현재 확정된 시리즈" 표에 한 행 append:

```
| $SERIES_KEY | $IDENTITY | in_progress |
```

`MEMORY.md` 인덱스에 이미 등록되어 있으면 추가 X.

---

## Phase 6 — Issue 일괄 생성 (Phase 2.1 draft 기반)

> **⚠ 강제 룰 (v0.5.5 #43)**: issue 는 **반드시 `Skill('issue', ...)` 를 통해 생성**. raw `gh issue create` 직접 호출 금지. 이유:
> - `/issue` skill 이 Project add + Status=Todo + Series/Priority/Validation field 일괄 처리 (manifest-style)
> - raw gh 사용 시 Project board 누락 → post-commit hook 의 In Progress 전이가 silent fail
> - 검증 layer: `.claude/hooks/todowrite-issue-validate.sh` 가 todo 의 `#N` 존재를 PreToolUse 에서 강제 — issue 가 Project 에 없으면 다음 단계 진행 불가

Phase 2.1 draft 의 `issues:` array 가 source. 각 entry 에 대해 `/issue` skill 호출 → gh issue number 받으면 milestone 파일의 issue entry 에 `n` 채움.

```
for each issue_draft in $ISSUES_DRAFT:
  → Skill tool 로 `/issue` 호출 (skill name='issue', args="<title-from-draft> <body-from-rationale> --milestone=$NAME --priority=<P-from-draft> --track=<track-from-draft>")
  → 받은 issue number 를 .context/milestones/${SERIES_KEY}.json 의 issues[i].n 에 write back
```

**Write-back 패턴**:
```bash
ISSUE_N=$(gh issue list --milestone "$NAME" --json number,title --jq ".[] | select(.title==\"$TITLE\") | .number")
node -e '
  const fs = require("fs");
  const f = ".context/'$MS_FILE'";
  const m = JSON.parse(fs.readFileSync(f));
  const idx = m.issues.findIndex(i => i.title === "'$TITLE'");
  if (idx >= 0) m.issues[idx].n = '$ISSUE_N';
  fs.writeFileSync(f, JSON.stringify(m, null, 2) + "\n");
'
```

draft 에 issue 가 없으면 (Phase 2.1 가 빈 array 였으면) — `AskUserQuestion`:

```
Question header: "Issue seed?"

Question:
  $NAME milestone 에 미리 생성할 issue 가 있나?

Options:
  - yes (개수 입력 → 차례로 description 받음, /issue skill 사용)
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

  Milestone:  $NAME (multi-repo: N repos created)
              https://github.com/$OWNER/$REPO/milestone/$NUM
  Branch:     $BRANCH_NAME (N repos pushed to origin)
              현재 working tree = $BRANCH_NAME
  Plan index: .context/plan.json — milestones.$SERIES_KEY.status = in_progress, currentMilestone = $SERIES_KEY
  Milestone file: .context/milestones/$SERIES_KEY.json
                  - scope: $SCOPE_SUMMARY
                  - issues: $ISSUE_COUNT (gh #N 매핑됨)
                  - codexDesignReview: $ITERATIONS iterations ($MODEL)
  Memory:     [새 시리즈만] $SERIES_KEY 정체성 추가
  Initial issues: $N created via /issue skill

다음 단계:
  - master agent 가 issue 분석 → subagent (frontend-dev / backend-dev) 호출하여 작업
  - 각 commit 에 Refs #N (진행 중) / 마지막 Closes #N
  - subagent "done" 보고 직후 `/cross-review --commit <sha>` 자동 트리거 (Master Workflow Phase C)
  - 모든 issue 완료 시 `/release $NAME` (Master Workflow Phase D)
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
