---
name: upgrade-claude-setup
description: 기존 프로젝트의 Claude Code 하네스(.claude/hooks, .githooks, memory/, .github, 템플릿 파생 파일)를 dev-workspace 의 현재 templates/ 최신본으로 동기화. 인프라 파일은 자동 갱신, 사용자 커스텀 파일은 diff 후 확인, 신규 파일은 스캐폴딩. kind(workspace/service) 자동 감지. /setup 이 만든 프로젝트가 dev-workspace 템플릿 갱신을 선택적으로 가져오는 sync 도구.
allowed_tools: [Bash, Read, Edit, Write, AskUserQuestion]
---

# `/upgrade-claude-setup [--dry-run] [--dev-workspace=<path>]` — 기존 프로젝트 하네스 동기화

`/setup` 으로 부트스트랩한 프로젝트는 시간이 지나면 dev-workspace 의 `templates/` 가 앞서간다.
이 스킬은 그 drift 를 **파일 정책별로** 메꾼다 — 인프라는 자동, 사용자 콘텐츠는 확인, 신규는 스캐폴딩.

**Why**: 템플릿이 갱신될 때마다 N 개 기존 프로젝트를 손으로 동기화하면 누락/불일치 발생.
파일 종류별 정책(sync/review/add)으로 안전하게 일괄 반영. `/setup` 의 역방향 op.

**대상**: 현재 디렉토리(CWD)의 프로젝트. dev-workspace **자신**에는 실행 금지 (소스 = 타겟).

---

## 파일 관리 정책 (manifest)

| 파일 / 그룹 | 소스 (dev-workspace) | 정책 |
|---|---|---|
| `.claude/hooks/*.sh` | `templates/claude-config/hooks/` | **SYNC** (drift 시 자동 overwrite — 머신 관리 인프라) |
| `.githooks/{commit-msg,post-commit}` | `templates/githooks/` | **SYNC** |
| `.github/workflows/pr-issue-check.yml` | `templates/github/workflows/` | **SYNC** |
| `.github/ISSUE_TEMPLATE/*`, `pull_request_template.md` | `templates/github/` | **SYNC** |
| `.gitattributes` | `templates/gitattributes.template` | **ADD** (없으면 추가) |
| `memory/*.md` | `templates/memory/` | **ADD** (없으면 추가 — 있으면 사용자 편집 보존) |
| `.claude/skills/*` (kind=workspace 만) | live `$DEV_WORKSPACE/.claude/skills/` + `templates/claude-config/skills/` | **SYNC** |
| `.claude/settings.json` | `templates/claude-config/settings.template.json` | **REVIEW** (프로젝트 allow/hook 커스텀 — diff 후 확인) |
| `CLAUDE.md` | `templates/claude-md/` 조립본 | **REVIEW** (프로젝트별 — diff 후 확인) |
| `.context/*.json` | `templates/context/` | **건드리지 않음** (프로젝트 데이터 — /milestone·/release 가 관리) |

- **SYNC**: 템플릿과 byte-diff 나면 자동 덮어씀. 사용자가 인프라 hook 을 수정했을 일은 없다는 전제 (수정했으면 REVIEW 로 승격).
- **ADD**: 타겟에 없을 때만 생성. 존재하면 skip (사용자 편집 보존).
- **REVIEW**: diff 를 보여주고 `AskUserQuestion` 으로 keep / replace / skip.

---

## Phase 0 — Pre-flight

```bash
# 1. git repo + 자기 자신 가드
git rev-parse --git-dir >/dev/null 2>&1 || { echo "❌ Not a git repo. cd into target project first."; exit 1; }
TARGET_ROOT=$(git rev-parse --show-toplevel)
[[ "$(basename "$TARGET_ROOT")" == "dev-workspace" ]] && { echo "❌ dev-workspace 자신에는 실행 금지 (소스=타겟)."; exit 1; }

# 2. DEV_WORKSPACE 해석 (env → 알려진 경로 → ask)
DEV_WORKSPACE="${DEV_WORKSPACE:-$ARG_DEV_WORKSPACE}"
if [[ -z "$DEV_WORKSPACE" ]]; then
  for c in ~/Documents/dev/personal/dev-workspace ~/Documents/dev/dev-workspace ../dev-workspace; do
    [[ -d "$c/templates" ]] && DEV_WORKSPACE="$(cd "$c" && pwd)" && break
  done
fi
[[ -d "$DEV_WORKSPACE/templates" ]] || { echo "❌ dev-workspace 못 찾음. --dev-workspace=<path> 지정."; exit 1; }
echo "✓ source: $DEV_WORKSPACE"
echo "✓ target: $TARGET_ROOT"

# 3. dev-workspace 최신화 권고 (소스가 stale 이면 무의미)
echo "ℹ dev-workspace 가 최신 master 인지 확인 권장 (git -C $DEV_WORKSPACE pull)"

# 4. kind 감지 — .context/services.json 있으면 workspace, 없으면 service
if [[ -f "$TARGET_ROOT/.context/services.json" ]]; then KIND=workspace; else KIND=service; fi
echo "✓ kind: $KIND"

# 5. 브랜치 — feature 브랜치에서 작업 (main 직접 금지)
cd "$TARGET_ROOT"
CUR=$(git branch --show-current)
echo "current branch: $CUR"
```

`--dry-run` 이면 이후 Phase 의 실제 파일 쓰기/커밋을 생략하고 plan 만 출력.

---

## Phase 1 — Drift 스캔 + 분류

각 manifest 항목을 타겟 vs 소스 비교해 `IDENTICAL` / `DRIFT` / `MISSING` 로 분류.

```bash
SYNC_DRIFT=(); ADD_MISSING=(); REVIEW_DRIFT=()

cmp_file() { # $1=target rel, $2=source abs, $3=policy
  local t="$TARGET_ROOT/$1" s="$2" pol="$3"
  if [[ ! -e "$t" ]]; then
    [[ "$pol" == "ADD" || "$pol" == "SYNC" ]] && echo "MISSING"
    return
  fi
  diff -q "$t" "$s" >/dev/null 2>&1 && echo "IDENTICAL" || echo "DRIFT"
}

# SYNC 그룹 — hooks
for f in "$DEV_WORKSPACE"/templates/claude-config/hooks/*.sh; do
  rel=".claude/hooks/$(basename "$f")"
  case $(cmp_file "$rel" "$f" SYNC) in
    DRIFT) SYNC_DRIFT+=("$rel|$f");;
    MISSING) ADD_MISSING+=("$rel|$f");;
  esac
done
# githooks, github workflows/templates, gitattributes 도 동일 루프 (생략 — 같은 패턴)
# memory/*.md → ADD only
for f in "$DEV_WORKSPACE"/templates/memory/*.md; do
  rel="memory/$(basename "$f")"
  [[ ! -e "$TARGET_ROOT/$rel" ]] && ADD_MISSING+=("$rel|$f")
done
# settings.json, CLAUDE.md → REVIEW (drift 시)
```

> 실행 시 master(나)가 이 패턴을 manifest 표 전체에 적용해 3 배열을 채운다.
> kind=service 면 `.claude/skills/*` 와 `.context/services.json` 스캔 제외.

---

## Phase 2 — Plan 보고 + 진행 confirm

```
📋 upgrade plan ($TARGET_ROOT, kind=$KIND)

SYNC (자동 갱신, 인프라):     N 개  — .claude/hooks/check-git-branch.sh, .githooks/post-commit, ...
ADD  (신규 스캐폴딩):          M 개  — memory/feedback-*.md ×6, .gitattributes, ...
REVIEW (사용자 확인 필요):     K 개  — CLAUDE.md, .claude/settings.json
IDENTICAL (변경 없음):         X 개
```

`AskUserQuestion`: "이대로 진행? (SYNC 자동 / ADD 자동 / REVIEW 는 개별 확인)" → 진행 / dry-run 출력만 / 취소.

---

## Phase 3 — SYNC 적용 (인프라 자동 갱신)

```bash
for entry in "${SYNC_DRIFT[@]}"; do
  rel="${entry%%|*}"; src="${entry##*|}"
  mkdir -p "$(dirname "$TARGET_ROOT/$rel")"
  cp "$src" "$TARGET_ROOT/$rel"
  echo "  ↻ $rel"
done
# .sh 는 실행권한 유지
find "$TARGET_ROOT/.claude/hooks" "$TARGET_ROOT/.githooks" -name '*.sh' -o -name 'commit-msg' -o -name 'post-commit' 2>/dev/null | xargs -r chmod +x
```

---

## Phase 4 — REVIEW 파일 (diff + 개별 확인)

각 REVIEW_DRIFT 파일마다:

```bash
diff -u "$TARGET_ROOT/$rel" "$src" | head -60
```

`AskUserQuestion` (파일별):
- `Keep (현재 유지)` — 변경 안 함
- `Replace (템플릿으로 교체)` — 사용자 커스텀 손실 주의
- `Skip / 나중에` — 보류

CLAUDE.md 는 보통 프로젝트별 섹션이 섞여 있어 **Keep 기본 권장** + 갱신된 표준 섹션만 수동 graft 안내.

---

## Phase 5 — ADD (신규 스캐폴딩)

```bash
for entry in "${ADD_MISSING[@]}"; do
  rel="${entry%%|*}"; src="${entry##*|}"
  mkdir -p "$(dirname "$TARGET_ROOT/$rel")"
  cp "$src" "$TARGET_ROOT/$rel"
  echo "  + $rel"
done
```

memory/ 가 신규 추가되면 `memory/MEMORY.md` 인덱스가 포함되는지 확인.

---

## Phase 6 — Issue + commit (issue-driven)

업그레이드도 작업 단위 → issue 참조 필수 (commit hook 강제).

```bash
# 기존 "harness upgrade" 류 open issue 검색, 없으면 /issue 로 생성 권장
gh issue list --search "upgrade claude setup in:title" --state open --json number,title
```

`AskUserQuestion`: 참조할 issue 번호 (기존 / 신규 `/issue` / Refs 직접 입력).

```bash
git checkout -b chore/upgrade-claude-setup 2>/dev/null || true   # main 직접 금지
git add -A
git commit -m "chore: sync Claude harness to dev-workspace templates (upgrade-claude-setup)

SYNC: <목록>  ADD: <목록>  REVIEW: <결정 요약>

Refs #<N>

Co-Authored-By: Claude <noreply@anthropic.com>"
git push -u origin chore/upgrade-claude-setup
```

`--dry-run` 이면 commit/push 생략.

---

## Phase 7 — Verification report

```
✅ upgrade-claude-setup 완료 ($TARGET_ROOT)

SYNC 갱신:   N 파일 (hooks/workflows/...)
ADD 추가:    M 파일 (memory/ ×6, .gitattributes)
REVIEW:      keep K / replace J / skip L
IDENTICAL:   변경 없음 X

브랜치: chore/upgrade-claude-setup → PR 후 main merge
다음: 멀티-repo workspace 면 sibling service repos 각각에서 /upgrade-claude-setup 반복
```

---

## Multi-repo (workspace) 안내

workspace repo 업그레이드 후, 등록된 sibling service repos 도 각각 동기화 필요:

```bash
jq -r '.services[].gh' .context/services.json   # 대상 목록
# 각 service repo 클론/cd 후 /upgrade-claude-setup 실행 (kind=service 자동 감지)
```

service repo 는 `.claude/skills/*` 와 `.context/services.json` 동기화 대상 아님 (workspace 전용).
