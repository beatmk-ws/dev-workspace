---
name: release
description: 릴리즈 ritual 자동 실행. 버전 미지정 시 open milestone + 현재 브랜치 추천 select 제공. milestone vX.Y.Z 의 모든 issue close 검증 → changelog 자동 생성 → PR open + merge --no-ff → tag → (multi-repo) container retag + Caddy + stable worktree 갱신 → milestone close + plan.json/memory archive 갱신. 사용자 검증/approve 단계는 명시적으로 멈추고 묻는다.
allowed_tools: [Bash, Read, Edit, Write, AskUserQuestion]
---

# `/release [vX.Y.Z]` — 릴리즈 ritual 자동

릴리즈는 **빼먹으면 깨지는 의식**. CLAUDE.md 의 "릴리즈 ritual" 을 자동으로 순서대로 실행. **destructive 단계 전에는 반드시 사용자 confirm**.

**Why**: 매 릴리즈마다 같은 순서로 같은 명령. 빼먹으면 stable 환경이 구 이미지로 운영되거나 milestone 이 닫히지 않거나 plan.json 이 stale 됨. 자동화로 사람 실수 제거.

---

## Args

`$ARGUMENTS` — **선택**: 릴리즈 태그
- `v0.5.4` — 정규 minor release
- `v0.5.3-hotfix` — semantic suffix hotfix release
- `v0.7.0-rc1` — release candidate
- 비어 있으면 Phase 0 에서 open milestone 목록 + 현재 브랜치명 추천을 `AskUserQuestion` select 로 제시

옵션 flag:
- `--dry-run` — 실제 push/merge/tag 없이 검증만
- `--skip-validation` — 사용자 검증 단계 스킵 (위험, 권장 X)
- `--no-stable-update` — multi-repo worktree 패턴 사용 시 stable 갱신 스킵

---

## Phase 0 — Pre-flight + 버전 선택

### 0a. 버전 미지정 시 select 제공

`$ARGUMENTS` 가 비어 있으면:

```bash
CURRENT_BRANCH=$(git branch --show-current)

# Open milestone 목록 (multi-repo 면 모든 repo 합쳐서 unique)
if [[ "$IS_MULTI_REPO" == "true" ]]; then
  OPEN_MS=$(for repo in $REPOS; do
    gh api "repos/$OWNER/$repo/milestones?state=open" --jq '.[].title'
  done | sort -u)
else
  OPEN_MS=$(gh api "repos/$OWNER/$REPO/milestones?state=open" --jq '.[].title' | sort -u)
fi

# 추천 우선순위:
#   1. CURRENT_BRANCH 가 v 형태면 최상단 ("현재 브랜치")
#   2. plan.json currentSeries.*.active milestone (있으면)
#   3. 나머지 open milestone (semver 정렬)
```

`AskUserQuestion`:
```
Question header: "릴리즈할 버전 선택"
Question:
  어느 milestone 을 릴리즈?
  (현재 브랜치: $CURRENT_BRANCH)

Options (예시):
  - v0.5.3-hotfix (현재 브랜치, active hotfix)
  - v0.5.4 (next planned, log parser polish)
  - v0.5.5 (forensic 기능 추가)
  - v0.6.3 (workspace 트랙)
  - v0.7.0 (perf overhaul)
  - Other / 새 버전 입력
```

옵션 4개 초과 시 가장 우선순위 높은 3개 + "Other" 표시. "Other" 선택 시 follow-up free-form question 으로 새 태그 입력.

### 0b. 검증

```bash
TAG="$1_또는_select_결과"
[[ -z "$TAG" ]] && { echo "❌ 버전 미선택, 종료"; exit 1; }
[[ "$TAG" =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-[a-z0-9]+)?$ ]] || { echo "❌ Invalid tag format. Use vX.Y.Z or vX.Y.Z-suffix"; exit 1; }

# 현재 branch = TAG 이름과 매칭? (semantic suffix 컨벤션 — feedback-branch-naming-version-suffix.md)
CURRENT_BRANCH=$(git branch --show-current)
echo "Current branch: $CURRENT_BRANCH"
echo "Releasing: $TAG"

# 브랜치-태그 mismatch 시 경고 + confirm
if [[ "$CURRENT_BRANCH" != "$TAG" && "$CURRENT_BRANCH" != "main" ]]; then
  echo "⚠ Branch ($CURRENT_BRANCH) ≠ tag ($TAG). 진행할까?"
  # AskUserQuestion: yes / cancel
fi

# multi-repo 감지 — new plan structure: .context/services.json 의 services array
IS_MULTI_REPO=false
if [[ -f .context/services.json ]]; then
  SERVICE_COUNT=$(jq -r '.services // [] | length' .context/services.json 2>/dev/null)
  [[ "$SERVICE_COUNT" -gt 0 ]] && {
    IS_MULTI_REPO=true
    # sibling service repos 도 release 대상에 포함 (workspace mode)
    SIBLING_REPOS=$(jq -r '.services[] | .gh' .context/services.json)
    echo "Multi-repo (workspace mode) — siblings: $SIBLING_REPOS"
  }
fi

# gh auth 확인
gh auth status 2>&1 | grep -q "Logged in" || { echo "❌ gh CLI not logged in"; exit 1; }
```

---

## Phase 1 — Milestone open issue 검증

릴리즈 milestone 의 모든 issue 가 closed 상태여야 release 가능.

```bash
# Single repo
OPEN_COUNT=$(gh issue list --milestone "$TAG" --state open --json number --jq 'length')

# Multi repo
if [[ "$IS_MULTI_REPO" == "true" ]]; then
  TOTAL_OPEN=0
  for repo in $REPOS; do
    n=$(gh issue list --repo "$OWNER/$repo" --milestone "$TAG" --state open --json number --jq 'length')
    echo "  $repo: $n open"
    TOTAL_OPEN=$((TOTAL_OPEN + n))
  done
  OPEN_COUNT=$TOTAL_OPEN
fi

if [[ $OPEN_COUNT -gt 0 ]]; then
  echo "❌ $OPEN_COUNT issue(s) still open in milestone $TAG"
  echo "   Close them first or move to next milestone."
  echo ""
  echo "   gh issue list --milestone $TAG --state open"
  exit 1
fi

echo "✅ All milestone $TAG issues closed"
```

→ 미해결 issue 있으면 멈춤. 사용자가 close 또는 다른 milestone 으로 옮김 후 재시도.

---

## Phase 2 — Changelog 자동 생성

```bash
# milestone 의 모든 closed issue 를 changelog 형태로
gh issue list --milestone "$TAG" --state closed --limit 100 \
  --json number,title,labels \
  --jq '.[] | "- #\(.number) \(.title) [\(.labels | map(.name) | join(", "))]"' \
  > /tmp/changelog-$TAG.md

echo "Generated changelog:"
cat /tmp/changelog-$TAG.md

# multi-repo 면 모든 repo issue 합침
```

→ 사용자에게 changelog 보여주고 "OK?" 묻기.

---

## Phase 3 — Build / test 검증

각 repo 별로:

```bash
# Dashboard / FE
[[ -f package.json ]] && {
  echo "→ npx tsc --noEmit"
  npx tsc --noEmit || { echo "❌ tsc failed"; exit 1; }
  echo "→ vite build"
  npx vite build || { echo "❌ vite build failed"; exit 1; }
}

# BE / Kotlin
[[ -f gradlew ]] && {
  echo "→ ./gradlew build"
  ./gradlew build || { echo "❌ gradle build failed"; exit 1; }
}

# Container / C++
[[ -f Dockerfile ]] && {
  echo "→ docker buildx build (verify only)"
  docker buildx build --tag "test:$TAG" . || { echo "❌ docker build failed"; exit 1; }
}
```

→ build 실패면 **반드시 멈춤**. 사용자에게 fix 요청.

---

## Phase 4 — 사용자 검증 단계 (명시적 confirm 필요)

`AskUserQuestion`:

```
릴리즈 $TAG 의 사용자 검증 시나리오 통과했나?

각 issue 의 Validation Status field 가 "Verified" 또는 "Released" 인가?
(Project board 에서 milestone $TAG 필터 → Validation Status 확인)

검증 안 된 issue 가 있으면 release 보류 권장.
```

옵션:
- `Yes — release 진행`
- `Wait — 검증 미진. close 보류 후 사용자 manual UAT`

`--skip-validation` 플래그면 이 단계 스킵 (위험, 사용자 명시 시만).

---

## Phase 5 — PR 생성 + merge

multi-repo + non-hotfix 면 각 repo PR 생성.

```bash
# PR body = changelog
gh pr create --base main --head "$CURRENT_BRANCH" \
  --title "Release $TAG" \
  --body "$(cat <<EOF
## $TAG Release

$(cat /tmp/changelog-$TAG.md)

## Validation
- [x] Milestone issues 모두 close
- [x] Build / tests 통과
- [x] 사용자 검증 시나리오 통과

🤖 Generated with [Claude Code](https://claude.com/claude-code)
EOF
)" 2>&1 | tail -3

# CI check 통과 대기
gh pr checks --watch

# 사용자 approve 대기 (실제로는 사용자가 GitHub UI 에서 승인)
echo "Waiting for user approval on PR..."
read -p "PR approved? (y/n) " ans
[[ "$ans" != "y" ]] && exit 1

# Merge --no-ff
PR_NUM=$(gh pr view --json number --jq '.number')
gh pr merge $PR_NUM --merge --delete-branch=false 2>&1 | tail -3
```

`--dry-run` 이면 PR 생성하지 않음.

---

## Phase 6 — Tag

```bash
git checkout main && git pull --ff-only
git tag "$TAG"
git push origin "$TAG"
```

multi-repo 면 모든 repo 에 동일 tag.

---

## Phase 7 — (multi-repo + worktree 패턴) Container retag + stable 갱신

```bash
# release-all.sh 가 있으면 사용 (CIR Forensic 패턴)
if [[ -f scripts/release-all.sh ]]; then
  ./scripts/release-all.sh "$TAG"
elif [[ -d ../*-container && -f ../*-container/scripts/release-container.sh ]]; then
  cd ../*-container
  ./scripts/release-container.sh "$TAG"
fi
```

`--no-stable-update` 면 스킵.

→ 마지막에 사용자 manual: "stable BE 재시작 명령은 별도 ssh 또는 systemd"

---

## Phase 8 — Milestone close + plan.json index + milestone 파일 archive + memory

### 8a. GitHub milestone close (per repo)

```bash
for repo in $REPOS; do
  MS_NUM=$(gh api "repos/$OWNER/$repo/milestones" --jq ".[] | select(.title==\"$TAG\") | .number")
  [[ -n "$MS_NUM" ]] && gh api -X PATCH "repos/$OWNER/$repo/milestones/$MS_NUM" -f state=closed
done
```

### 8b. plan.json index 갱신 (new structure)

```bash
SERIES_KEY=$(echo "$TAG" | sed -E 's/^(v[0-9]+\.[0-9]+)\..*/\1.x/')
TODAY=$(date +%Y-%m-%d)

node -e '
  const fs = require("fs");
  const p = JSON.parse(fs.readFileSync(".context/plan.json"));
  const key = "'$SERIES_KEY'";
  p.lastUpdated = "'$TODAY'";
  p.lastReleased = "'$TAG'";
  if (p.milestones[key]) {
    p.milestones[key].status = "completed";
    p.milestones[key].releaseTag = "'$TAG'";
  }
  // currentMilestone 가 막 닫은 milestone 이면 next planned 로 옮기거나 null
  if (p.currentMilestone === key) {
    const next = Object.entries(p.milestones).find(([k,v]) => v.status === "planned");
    p.currentMilestone = next ? next[0] : null;
  }
  fs.writeFileSync(".context/plan.json", JSON.stringify(p, null, 2) + "\n");
'
```

### 8c. per-milestone file archive

```bash
MS_FILE=$(jq -r ".milestones[\"$SERIES_KEY\"].file // empty" .context/plan.json)
[ -n "$MS_FILE" ] && node -e '
  const fs = require("fs");
  const f = ".context/'$MS_FILE'";
  const m = JSON.parse(fs.readFileSync(f));
  m.status = "completed";
  m.releaseTag = "'$TAG'";
  m.completedAt = "'$TODAY'";
  fs.writeFileSync(f, JSON.stringify(m, null, 2) + "\n");
'
```

→ milestone 파일은 그대로 보존 (archive). `git mv` 등으로 옮기지 않음 — git log 가 history 임.

### 8d. memory/plan-archive-released.md append

`AskUserQuestion`: "이 release 의 1줄 요약을 적어주세요 (changelog 가 아닌 한 줄 정수):" → memory/plan-archive-released.md 에 append:

```
- **$TAG** ($TODAY) — <한 줄 요약>
```

---

## Phase 9 — Verification report

```
✅ Release $TAG 완료

PR: $PR_URL
Tag: $TAG (multi-repo: 3 repos tagged)
Container: :stable + :$TAG retagged
Stable worktree: 갱신 완료
Milestone: closed (gh) + .context/milestones/$SERIES_KEY.json status="completed"
Changelog issues: $N closed
plan.json: lastReleased="$TAG", milestones[$SERIES_KEY].status="completed"+releaseTag, currentMilestone moved
memory/plan-archive-released.md: 1줄 요약 추가

다음 사용자 manual:
- [필요시] stable BE 재시작 (port 8086)
- [필요시] 다음 milestone 진입 — `/milestone <next-version>` (codex cross-design 포함)
```

---

## 실패 시 rollback

각 phase 실패 시 사용자에게 명시:
- Phase 5 (PR merge) 실패: PR 만 남음, tag 안 됨. PR 닫고 issue 재검토.
- Phase 6 (tag push) 실패: main merge 됬으나 tag 없음. `git tag $TAG && git push origin $TAG` 수동.
- Phase 7 (container retag) 실패: tag 됬으나 stable 가 구 이미지. 수동 `release-container.sh $TAG` 재실행.
- Phase 8 (milestone close) 실패: release 완료, milestone 만 open. 수동 close OK.

destructive 작업은 모두 사용자 confirm 후. main rollback (revert merge) 은 사용자 명시 시만.
