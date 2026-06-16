#!/usr/bin/env bash
# check-no-raw-issue-create.sh — PreToolUse hook for Bash (Claude side enforcement)
#
# Claude 가 `gh issue create` 를 raw 로 호출하면 block. /issue skill 사용 강제.
#
# Why: raw `gh issue create` 는 issue 만 만들고 Project board #5 add + Status/Series/Track/
# Priority/Validation field 설정 누락 → 보드 누락 → todowrite-issue-sync.sh silent fail.
# v0.4.6 작업 시 이 룰 위반으로 22+ issue 보드 누락 사고 발생 (2026-05-12).
# memory rule 만으로는 강제력 부족 — hook 으로 tool layer 차단.
#
# 등록 위치: .claude/settings.json hooks.PreToolUse[].hooks[]
# Bypass: --bypass-issue-skill (사용자 manual 명시 시, 거의 사용 X)

set -uo pipefail

PAYLOAD=$(cat 2>/dev/null || true)
[[ -z "$PAYLOAD" ]] && exit 0

TOOL_NAME=$(echo "$PAYLOAD" | grep -oE '"tool_name":\s*"[^"]+"' | head -1 | sed 's/.*"\([^"]*\)"$/\1/')
[[ "$TOOL_NAME" != "Bash" ]] && exit 0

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

# `gh issue create` 패턴만 차단. gh issue list/view/edit/close 등은 통과.
# 앞에 올 수 있는 문자: 줄 시작, whitespace, ;, &&, ||, $(, `(backtick), |, (, &
echo "$COMMAND" | grep -qE '(^|[^[:alnum:]_-])gh[[:space:]]+issue[[:space:]]+create([[:space:]]|$)' || exit 0

# Manual bypass
echo "$COMMAND" | grep -q -- '--bypass-issue-skill' && exit 0

cat <<'EOF' >&2

❌ raw `gh issue create` 차단 — `/issue` skill 사용 필수.

   Why:
     raw gh issue create 는 issue 만 만들고 Project board #5 add + Status/
     Series/Track/Priority/Validation field 설정 누락. 보드 누락 사고 재발 방지.

   올바른 사용:
     - Skill('issue', ...)  →  자동으로 issue + board add + 모든 field 채움

   참고: memory/feedback-issue-driven-workflow.md

   Bypass (rare): 명령 끝에 `--bypass-issue-skill` 추가 (권장 X — 보드 누락 가능)
EOF
exit 2
