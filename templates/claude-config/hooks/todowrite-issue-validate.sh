#!/usr/bin/env bash
# todowrite-issue-validate.sh — PreToolUse hook for TodoWrite (Claude side proactive).
#
# Issue-driven workflow 의 proactive layer:
# TodoWrite 호출 직전 각 todo content 를 검증.
#   1. `#N` 패턴 (또는 cross-repo `org/repo#N`) 포함 여부
#   2. gh CLI 로 그 issue 가 실제 존재하는지 확인
# 둘 중 하나라도 실패하면 exit 2 로 block + Claude UI 에 가이드.
#
# 효과: issue 없이 todo 작성 시도 자체를 차단 → Claude 가 작업 시작 전 /issue 강제.
# 동시에 commit/release 단계 모두 issue 가 존재함이 보장됨.
#
# 등록 위치: .claude/settings.json hooks.PreToolUse[].hooks[]
# 우회: 사용자가 직접 settings 에서 비활성화 (권장 X)
#
# 자세한 룰: memory/feedback-issue-driven-workflow.md

set -uo pipefail

# Read JSON payload from stdin
PAYLOAD=$(cat 2>/dev/null || true)
[[ -z "$PAYLOAD" ]] && exit 0

# Tool name 확인 — TodoWrite 만 검증
TOOL_NAME=$(echo "$PAYLOAD" | grep -oE '"tool_name":\s*"[^"]+"' | head -1 | sed 's/.*"\([^"]*\)"$/\1/')
[[ "$TOOL_NAME" != "TodoWrite" ]] && exit 0

# gh CLI 부재 시 silent pass (네트워크 / 권한 환경 차이 — 본질은 not blocking)
if ! command -v gh >/dev/null 2>&1; then
  exit 0
fi

# Default repo (현재 작업 repo) — cross-repo 아닌 #N 의 base.
REPO_ROOT="${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}"
DEFAULT_REPO=$(cd "$REPO_ROOT" 2>/dev/null && git config --get remote.origin.url 2>/dev/null \
  | sed -E 's|^.*[:/]([^/]+/[^/.]+)(\.git)?$|\1|' || true)

# todos array 의 content 들 모두 추출. node 로 JSON 안전 파싱.
CONTENTS=$(node -e '
let raw = "";
process.stdin.on("data", d => raw += d);
process.stdin.on("end", () => {
  try {
    const j = JSON.parse(raw);
    const todos = (j.tool_input && j.tool_input.todos) || [];
    for (const t of todos) {
      if (t && typeof t.content === "string") {
        process.stdout.write(t.content + "\n");
      }
    }
  } catch (e) {}
});
' <<< "$PAYLOAD")

[[ -z "$CONTENTS" ]] && exit 0

MISSING_REF=()
INVALID_REF=()

while IFS= read -r line; do
  [[ -z "$line" ]] && continue
  # #N 또는 org/repo#N 패턴 추출 (첫 매치)
  ref=$(echo "$line" | grep -oE '([a-zA-Z0-9_.-]+/[a-zA-Z0-9_.-]+)?#[0-9]+' | head -1)
  if [[ -z "$ref" ]]; then
    MISSING_REF+=("$line")
    continue
  fi
  if [[ "$ref" =~ ^([a-zA-Z0-9_.-]+/[a-zA-Z0-9_.-]+)#([0-9]+)$ ]]; then
    repo="${BASH_REMATCH[1]}"
    num="${BASH_REMATCH[2]}"
  else
    # ^#N$
    repo="$DEFAULT_REPO"
    num=$(echo "$ref" | tr -d '#')
  fi
  if [[ -z "$repo" || -z "$num" ]]; then
    INVALID_REF+=("$line ($ref — repo 추론 실패)")
    continue
  fi
  if ! gh api "repos/$repo/issues/$num" --jq '.number' >/dev/null 2>&1; then
    INVALID_REF+=("$line ($repo#$num — 존재 X)")
  fi
done <<< "$CONTENTS"

if [[ ${#MISSING_REF[@]} -eq 0 && ${#INVALID_REF[@]} -eq 0 ]]; then
  exit 0
fi

# Block — exit 2 = Claude tool blocking 시그널 + stderr 메시지가 Claude 에게 표시
{
  echo ""
  echo "❌ TodoWrite 차단 — todo content 가 GitHub Issue 를 참조해야 합니다."
  echo ""
  echo "   형식: \"#N <작업명>\"  또는  \"org/repo#N <작업명>\"  (cross-repo)"
  echo ""
  if [[ ${#MISSING_REF[@]} -gt 0 ]]; then
    echo "   #N 패턴 없는 todo:"
    for c in "${MISSING_REF[@]}"; do echo "     - $c"; done
    echo ""
  fi
  if [[ ${#INVALID_REF[@]} -gt 0 ]]; then
    echo "   #N 은 있으나 실제 issue 가 없는 todo:"
    for c in "${INVALID_REF[@]}"; do echo "     - $c"; done
    echo ""
  fi
  echo "   조치:"
  echo "     - issue 없으면:  /issue <description>  (Claude skill 권장)"
  echo "     - 번호 오타면:   todo content 정정 후 재시도"
  echo ""
  echo "   참고: memory/feedback-issue-driven-workflow.md"
} >&2

exit 2
