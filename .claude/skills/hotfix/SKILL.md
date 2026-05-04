---
name: hotfix
description: 릴리즈된 시리즈의 회귀 fix workflow 자동 분기. memory/feedback-cross-version-fix-branching.md 룰 따라 — 현재 작업 stash → main checkout → vX.Y.Z-hotfix 분기 (4 repo 동명, no `feature/` prefix) → hotfix issue 생성 (template). 사용자가 코드 fix 끝나면 commit/push/release 는 사용자 또는 /release skill 호출.
allowed_tools: [Bash, Read, Write, AskUserQuestion]
---

# `/hotfix vX.Y.Z` — Hotfix 분기 자동

작업 중 다른 시리즈의 회귀 발견 → **현재 작업 brand 에 섞지 말고** hotfix 분기. memory/feedback-cross-version-fix-branching.md 룰 자동 실행.

**Why**: 사용자가 v0.6.3 작업 중 v0.5.3 회귀 발견 → 그 자리에서 fix 하면 release scope mixed. 매번 stash + checkout main + 분기 + issue 생성 반복하기 귀찮 → 자동화. 분기 이후 코드 fix 는 사용자/Claude 가 진행, release ritual 은 `/release vX.Y.Z-hotfix`.

---

## Args

`$ARGUMENTS` — 필수: hotfix 대상 릴리즈 태그 (semantic suffix `-hotfix` 자동 부착)
- `v0.5.3` — `v0.5.3-hotfix` 브랜치 생성
- `v0.6.2` — `v0.6.2-hotfix`
- `v0.5.3-rc1-hotfix` — 그대로 사용 (-hotfix 이미 있으면)

옵션 flag:
- `--no-issue` — issue 생성 스킵 (사용자가 별도 생성 예정)
- `--issue=<N>` — 기존 issue 번호 재사용

---

## Phase 0 — Pre-flight

```bash
RELEASED="$1"  # 예: v0.5.3
[[ -z "$RELEASED" ]] && { echo "❌ Usage: /hotfix vX.Y.Z"; exit 1; }
[[ "$RELEASED" =~ ^v[0-9]+\.[0-9]+\.[0-9]+ ]] || { echo "❌ Invalid version format"; exit 1; }

# -hotfix 자동 부착
HOTFIX_BRANCH="${RELEASED}"
[[ ! "$HOTFIX_BRANCH" =~ -hotfix$ ]] && HOTFIX_BRANCH="${HOTFIX_BRANCH}-hotfix"
echo "Hotfix branch: $HOTFIX_BRANCH"

# 해당 release tag 가 실제로 존재하는지 확인
if ! git tag -l | grep -q "^$RELEASED$"; then
  echo "⚠ Tag $RELEASED 가 local 에 없음. fetch tags..."
  git fetch --tags
  if ! git tag -l | grep -q "^$RELEASED$"; then
    echo "❌ Tag $RELEASED 존재 안 함. 먼저 그 release 가 됬는지 확인."
    exit 1
  fi
fi

# multi-repo 감지
if [[ -f .claude/plan.json ]] && grep -q "{dashboard,be,container}" .claude/plan.json; then
  IS_MULTI_REPO=true
  echo "Multi-repo project — 모든 repo 에 동명 hotfix 브랜치 분기"
fi
```

---

## Phase 1 — 현재 작업 안전 보관

`AskUserQuestion`:
```
현재 진행 중인 작업이 있나?

- yes (in-progress, dirty working tree) — git stash 로 보관
- yes-committed — feature 브랜치에 commit 됨, 그대로 두면 됨
- no — clean working tree
```

```bash
# yes 응답이면
git status --short
git stash push -u -m "hotfix-$HOTFIX_BRANCH-stash $(date +%F-%H%M)"
echo "✅ Stashed. 작업 끝나면 git stash pop 으로 복원"
```

---

## Phase 2 — main checkout + hotfix 분기

```bash
git checkout main
git pull --ff-only

# Hotfix 브랜치 이미 있으면 (재시도 케이스) checkout, 없으면 -b
if git branch -a | grep -q "$HOTFIX_BRANCH"; then
  git checkout "$HOTFIX_BRANCH"
  echo "✅ Existing $HOTFIX_BRANCH checked out"
else
  git checkout -b "$HOTFIX_BRANCH"
  echo "✅ New $HOTFIX_BRANCH created"
fi
```

multi-repo 면 모든 repo 에 동일:
```bash
for repo in $REPOS; do
  cd "$repo_dir"
  git checkout main && git pull --ff-only
  git checkout -b "$HOTFIX_BRANCH" 2>/dev/null || git checkout "$HOTFIX_BRANCH"
done
```

---

## Phase 3 — Hotfix issue 생성 (필요 시)

`--no-issue` 플래그 또는 `--issue=N` 으로 재사용 시 스킵.

`AskUserQuestion`:
```
회귀 증상을 한 줄로 설명:
(예: "4 partition 분석 시 stage row 1개로 축소")
```

```bash
SYMPTOM="$ANSWER"

# multi-repo 면 어느 repo 가 home 인가?
if [[ "$IS_MULTI_REPO" == "true" ]]; then
  # 사용자에게 묻기 (또는 가장 영향 큰 repo 선택)
  echo "어느 repo 가 hotfix 의 primary home?"
  echo "(다른 repo 는 PR 만 생성)"
  read PRIMARY_REPO
fi

# Issue body 는 hotfix template 기반
gh issue create --repo "$OWNER/$PRIMARY_REPO" \
  --milestone "$HOTFIX_BRANCH" \
  --label "hotfix,bug,P0-critical" \
  --title "[$HOTFIX_BRANCH] $SYMPTOM" \
  --body "$(cat <<EOF
## 회귀가 발생한 릴리즈
- 릴리즈 태그: \`$RELEASED\`
- 발견 시점: $(date +%F)

## Priority
- [x] P0 (hotfix default critical)

## 증상
$SYMPTOM

## 근본 원인
(조사 후 채움)

## Fix 방향
(조사 후 채움)

## 영향 범위
$(echo "$REPOS" | tr ' ' '\n' | sed 's/^/- [ ] /')

## Validation status
- [ ] 재현 시나리오 명확
- [ ] 근본 원인 식별
- [ ] Fix 코드 작성
- [ ] build 통과
- [ ] 사용자 재현 검증
- [ ] 다른 시리즈 영향 없음 확인

## Release ritual
- [ ] \`$HOTFIX_BRANCH\` 브랜치 분기 (이미 완료)
- [ ] commit + push
- [ ] 사용자 검증
- [ ] /release $HOTFIX_BRANCH 실행
- [ ] 현재 작업 브랜치에도 main merge 반영
EOF
)" 2>&1 | tail -1

# Project board 추가
PROJECT_NUM=$(gh project list --owner "$OWNER" --format json | jq -r '.projects[] | select(.title | contains("'$PROJECT_NAME'")) | .number')
gh project item-add $PROJECT_NUM --owner "$OWNER" --url "$ISSUE_URL"
```

milestone 이 없으면 (해당 series 의 hotfix milestone 미생성) 자동 생성:
```bash
gh api -X POST "repos/$OWNER/$PRIMARY_REPO/milestones" -f title="$HOTFIX_BRANCH" -f description="$RELEASED 의 회귀 fix"
```

---

## Phase 4 — 다음 단계 안내

```
✅ Hotfix 분기 준비 완료

브랜치: $HOTFIX_BRANCH (4 repo 동명)
Issue: #$N ($URL)
Milestone: $HOTFIX_BRANCH
이전 작업: stashed ($STASH_REF)

다음 사용자 작업:
1. 코드 fix (Claude 와 함께 또는 manual)
2. 모든 commit 에 'Refs #$N' 또는 'Closes #$N' 포함 (commit-msg hook 강제)
3. push 후 검증
4. 사용자 검증 시나리오 통과 시:
   /release $HOTFIX_BRANCH

작업 끝나면:
- 현재 작업 브랜치로 돌아가기:
  git checkout $ORIGINAL_BRANCH && git merge main && git stash pop
```

---

## 실패 시 복구

- Phase 1 stash 실패: working tree 정리 후 재시도
- Phase 2 checkout main 실패: local main 이 ahead. push or reset 후 재시도
- Phase 3 issue 생성 실패: gh CLI 인증 / milestone 부재 / label 부재. 각각 수동 fix
- Phase 2 hotfix 브랜치 이미 있고 origin 에도 있으면: 기존 브랜치 reuse 또는 사용자에게 새 이름 받기

분기까지 완료 후 코드 fix 가 잘못되면 그건 commit revert 로 처리, hotfix 브랜치 자체는 유지.
