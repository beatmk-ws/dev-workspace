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

INPUT=$(cat)
COMMAND=$(echo "$INPUT" | jq -r '.tool_input.command // empty')

# git commit 또는 git push 명령인지 확인
# 체인된 명령(&&, ;)에서도 감지하도록 패턴 확장
if echo "$COMMAND" | grep -qE '(^|\s|&&|;)\s*git\s+(commit|push)'; then

  # 현재 브랜치 확인
  CURRENT_BRANCH=$(git rev-parse --abbrev-ref HEAD 2>/dev/null)

  if [[ "$CURRENT_BRANCH" == "main" || "$CURRENT_BRANCH" == "master" ]]; then
    jq -n \
      --arg branch "$CURRENT_BRANCH" \
      '{
        hookSpecificOutput: {
          hookEventName: "PreToolUse",
          permissionDecision: "deny",
          permissionDecisionReason: ("ERROR: Direct commits/pushes to " + $branch + " are forbidden.\nCreate a feature branch first: git checkout -b vX.Y.Z-<feature-slug>\nExample: git checkout -b v0.7.0-daemon\nThen commit/push on the feature branch. PR to main when ready.")
        }
      }'
    exit 0
  fi
fi

# git commit/push가 아니거나, protected 브랜치가 아니면 통과
exit 0
