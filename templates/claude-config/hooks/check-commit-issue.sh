#!/usr/bin/env bash
# check-commit-issue.sh — PreToolUse hook for Bash (Claude side enforcement)
#
# Claude 가 `git commit` 호출 직전에 message 검증. Refs/Closes/Fixes/Resolves #N
# 없으면 block (exit 2). git layer (commit-msg hook, #16) 보다 빠른 피드백 —
# Claude 가 Bash tool 실행 자체를 막아서 commit 시도조차 못 함.
#
# Why: 긴 세션에서 Claude 가 issue 참조 forget 가능. commit-msg hook 도 잡지만
# Claude UI 에 reject 메시지 표시되기 전에 Bash tool result error 로 보여서
# 즉시 fix 유도 가능.
#
# 자세한 룰: memory/feedback-issue-driven-workflow.md +
#           memory/feedback-commit-as-in-progress-trigger.md
# 등록 위치: .claude/settings.json hooks.PreToolUse[].hooks[]
# Bypass: --no-verify (사용자 manual 명시 시)

set -uo pipefail

# Read JSON payload from stdin
PAYLOAD=$(cat 2>/dev/null || true)
[[ -z "$PAYLOAD" ]] && exit 0

# Tool name 확인 — Bash 만 처리
TOOL_NAME=$(echo "$PAYLOAD" | grep -oE '"tool_name":\s*"[^"]+"' | head -1 | sed 's/.*"\([^"]*\)"$/\1/')
[[ "$TOOL_NAME" != "Bash" ]] && exit 0

# command 추출. Bash tool 의 tool_input.command 가 검증 대상.
# JSON 안의 command 필드가 multi-line + escape 문자 포함 가능 — node 로 안전 파싱.
COMMAND=$(node -e '
let raw = "";
process.stdin.on("data", d => raw += d);
process.stdin.on("end", () => {
  try {
    const j = JSON.parse(raw);
    const cmd = j.tool_input && j.tool_input.command;
    if (cmd) process.stdout.write(cmd);
  } catch (e) {}
});
' <<< "$PAYLOAD")

[[ -z "$COMMAND" ]] && exit 0

# git commit 만 검증. add/status/log/etc 은 통과.
# `\b` 는 BSD grep (Git Bash on Windows) 에서 미지원 — `(^|\s)` 로 portable.
echo "$COMMAND" | grep -qE '(^|\s)git\s+commit(\s|$)' || exit 0

# `--no-verify` 사용 시 사용자 명시적 우회 → 통과 (commit-msg hook 도 같이 skip 됨).
echo "$COMMAND" | grep -q -- '--no-verify' && exit 0

# git commit message 추출 — 두 가지 패턴:
#   1. -m "..." (single line)
#   2. -m "$(cat <<'EOF' ... EOF\n)" (heredoc)
#   3. amend (기존 commit 수정 — 통과, 새 ref 강제 X)
#   4. -F file (file 에서 읽음 — 통과, 검증 skip)

if echo "$COMMAND" | grep -qE 'git\s+commit\s+.*--amend'; then
  exit 0
fi
if echo "$COMMAND" | grep -qE 'git\s+commit\s+.*(-F|--file)\s'; then
  # File-based 는 검증 skip (commit-msg hook 이 잡음)
  exit 0
fi

# Extract message body — heuristic. -m "..." or heredoc.
# heredoc 케이스: "git commit -m \"\$(cat <<'EOF' ... EOF\n)\""
# 그냥 message 전체를 검증 — Refs/Closes/Fixes/Resolves #N 패턴 어디든 있으면 OK.
# command 자체에서 그 패턴 찾으면 됨 (heredoc 텍스트도 command string 안에 들어있음).

if echo "$COMMAND" | grep -qiE "(Refs|Closes|Fixes|Resolves)( [a-zA-Z0-9_.-]+/[a-zA-Z0-9_.-]+)?(\s*#[0-9]+)+"; then
  exit 0
fi

# Block — exit 2 = Claude tool blocking 시그널 + stderr 메시지가 Claude 에게 표시됨
cat <<'EOF' >&2

❌ git commit 차단 — message 가 GitHub Issue 를 참조해야 합니다.

   진행 중 commit:    Refs #N      (또는 Refs ORG/REPO#N)
   마지막 commit:     Closes #N    (또는 Fixes/Resolves)
   Cross-repo:        Refs leeseunghyeon-eralish/cir-forensic-ai-be#10

   Issue 가 없으면 먼저:
     - /issue <description>            (Claude skill, 권장)
     - gh issue create --title "..."   (manual)

   Bypass (rare): --no-verify (commit-msg hook 도 같이 skip — 권장 X)

   참고:
     - memory/feedback-issue-driven-workflow.md
     - memory/feedback-commit-as-in-progress-trigger.md
EOF
exit 2
