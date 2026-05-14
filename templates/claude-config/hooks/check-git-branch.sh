#!/bin/bash
# .claude/hooks/check-git-branch.sh
# PreToolUse hook: main/master 브랜치에서 git commit/push를 차단한다.
#
# 동작 원리:
#   Claude Code가 Bash 도구로 git commit 또는 git push를 실행하려 할 때,
#   이 스크립트가 먼저 실행되어 현재 브랜치를 검사한다.
#   main/master이면 "deny" 응답을 반환하여 명령 실행을 차단한다.
#
# stdin으로 들어오는 JSON 형태:
#   { "tool_input": { "command": "git commit -m '...'" } }
#
# Why node (not jq):
#   jq 부재 시 command substitution 이 실패 → COMMAND 빈 문자열 → grep 매치 X →
#   main 브랜치 commit/push 가 silent fail-open 됨 (#15 codex review P2-3).
#   Claude Code 환경은 node 보장이라 node 로 통일.

set -uo pipefail

INPUT=$(cat)

# node 로 안전 JSON 파싱. node 도 부재면 fail-closed (deny) — 안전 측 결정.
if command -v node >/dev/null 2>&1; then
  COMMAND=$(node -e '
let raw = "";
process.stdin.on("data", d => raw += d);
process.stdin.on("end", () => {
  try {
    const j = JSON.parse(raw);
    const cmd = j && j.tool_input && j.tool_input.command;
    if (cmd) process.stdout.write(String(cmd));
  } catch (e) {}
});
' <<< "$INPUT")
else
  # node 없음 → 파싱 불가 → 안전상 모든 git commit/push 차단 (fail-closed).
  # Claude Code 환경에서는 거의 발생하지 않음.
  cat <<'EOF'
{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"check-git-branch.sh: node not available — cannot safely parse payload. Install node or bypass via --no-verify (not recommended)."}}
EOF
  exit 0
fi

# git commit 또는 git push 명령인지 확인 (체인된 명령에서도 감지)
if echo "$COMMAND" | grep -qE '(^|\s|&&|;)\s*git\s+(commit|push)'; then

  CURRENT_BRANCH=$(git rev-parse --abbrev-ref HEAD 2>/dev/null)

  if [[ "$CURRENT_BRANCH" == "main" || "$CURRENT_BRANCH" == "master" ]]; then
    cat <<EOF
{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"ERROR: Direct commits/pushes to ${CURRENT_BRANCH} are forbidden.\nCreate a feature branch first: git checkout -b vX.Y.Z-<feature-slug>\nExample: git checkout -b v0.7.0-daemon\nThen commit/push on the feature branch. PR to main when ready."}}
EOF
    exit 0
  fi
fi

# git commit/push가 아니거나, protected 브랜치가 아니면 통과
exit 0
