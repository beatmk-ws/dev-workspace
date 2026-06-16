#!/bin/bash
# .claude/hooks/check-git-branch.sh
# PreToolUse hook: 두 가지 강제
#   1. main/master 브랜치에서 git commit/push 차단
#   2. 새 branch 생성 (git checkout -b / switch -c / branch <name>) 시
#      vX.Y.Z-<slug> 컨벤션 검증 — feature/ prefix, issue-N 슬러그 등 차단
#
# 컨벤션: templates/memory/feedback-branch-naming-version-suffix.md
# bypass (rare): BRANCH_NAME_BYPASS=1 환경변수로 검증 skip
#
# stdin으로 들어오는 JSON 형태:
#   { "tool_input": { "command": "git commit -m '...'" } }
#
# Why node (not jq):
#   jq 부재 시 command substitution 이 실패 → COMMAND 빈 문자열 → grep 매치 X →
#   main 브랜치 commit/push 가 silent fail-open. Claude Code 환경은 node 보장.

set -uo pipefail

INPUT=$(cat)

# node 로 안전 JSON 파싱. node 도 부재면 fail-closed (deny).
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
  cat <<'EOF'
{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"check-git-branch.sh: node not available — cannot safely parse payload. Install node first."}}
EOF
  exit 0
fi

# ========== 검증 1: main/master 직접 commit/push 차단 ==========

if echo "$COMMAND" | grep -qE '(^|\s|&&|;)\s*git\s+(commit|push)'; then
  CURRENT_BRANCH=$(git rev-parse --abbrev-ref HEAD 2>/dev/null)

  if [[ "$CURRENT_BRANCH" == "main" || "$CURRENT_BRANCH" == "master" ]]; then
    cat <<EOF
{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"ERROR: Direct commits/pushes to ${CURRENT_BRANCH} are forbidden.\nCreate a feature branch first: git checkout -b vX.Y.Z-<feature-slug>\nExample: git checkout -b v0.7.0-daemon\nThen commit/push on the feature branch. PR to main when ready."}}
EOF
    exit 0
  fi
fi

# ========== 검증 2: 새 branch 생성 시 이름 패턴 ==========
# Bypass: BRANCH_NAME_BYPASS=1
#
# 주의: git commit/push 의 message body 안에 'git checkout -b ...' 같은 텍스트가
# 들어있을 수 있어 false positive 가능 → 명령의 첫 토큰이 commit/push 이면 skip.

if [[ "${BRANCH_NAME_BYPASS:-0}" != "1" ]] && ! echo "$COMMAND" | grep -qE '(^|[[:space:]])BRANCH_NAME_BYPASS=1'; then

  # COMMAND 의 첫 git 서브커맨드 가 commit/push/log/show/diff/status 면 새 branch
  # 생성 아님 → skip. env-var prefix (FOO=bar git ...) 제거 후 판정.
  # (commit message body 의 documentation 텍스트가 매치되는 false positive 회피)
  CLEAN_HEAD=$(echo "$COMMAND" | head -1 | sed -E 's/^([[:space:]]*[A-Z_][A-Z0-9_]*=[^[:space:]]+[[:space:]]+)+//')
  FIRST_GIT_CMD=$(echo "$CLEAN_HEAD" | sed -nE 's/^[[:space:]]*git[[:space:]]+([a-zA-Z-]+).*/\1/p')
  if [[ "$FIRST_GIT_CMD" == "commit" || "$FIRST_GIT_CMD" == "push" || "$FIRST_GIT_CMD" == "log" || "$FIRST_GIT_CMD" == "show" || "$FIRST_GIT_CMD" == "diff" || "$FIRST_GIT_CMD" == "status" || "$FIRST_GIT_CMD" == "add" || "$FIRST_GIT_CMD" == "rm" || "$FIRST_GIT_CMD" == "mv" || "$FIRST_GIT_CMD" == "stash" || "$FIRST_GIT_CMD" == "rebase" || "$FIRST_GIT_CMD" == "merge" || "$FIRST_GIT_CMD" == "tag" || "$FIRST_GIT_CMD" == "fetch" || "$FIRST_GIT_CMD" == "pull" || "$FIRST_GIT_CMD" == "remote" || "$FIRST_GIT_CMD" == "config" || "$FIRST_GIT_CMD" == "init" || "$FIRST_GIT_CMD" == "clone" || "$FIRST_GIT_CMD" == "reset" ]]; then
    exit 0
  fi


  # `git checkout -b <name>`, `git switch -c <name>`, `git branch <name> [start-point]` 감지
  # `git checkout <existing-name>` (no -b) 는 통과 — 기존 branch 이동은 허용
  NEW_BRANCH=""
  if echo "$COMMAND" | grep -qE 'git[[:space:]]+checkout[[:space:]]+(-[bB]|-[bB][[:space:]])'; then
    NEW_BRANCH=$(echo "$COMMAND" | sed -nE 's/.*git[[:space:]]+checkout[[:space:]]+-[bB][[:space:]]+([^[:space:]]+).*/\1/p')
  elif echo "$COMMAND" | grep -qE 'git[[:space:]]+switch[[:space:]]+(-[cC]|-[cC][[:space:]])'; then
    NEW_BRANCH=$(echo "$COMMAND" | sed -nE 's/.*git[[:space:]]+switch[[:space:]]+-[cC][[:space:]]+([^[:space:]]+).*/\1/p')
  elif echo "$COMMAND" | grep -qE 'git[[:space:]]+branch[[:space:]]+[^-]'; then
    # `git branch <name>` (옵션 없이 생성). `git branch -m`, `git branch -d` 등은 -X 라 매치 X.
    NEW_BRANCH=$(echo "$COMMAND" | sed -nE 's/.*git[[:space:]]+branch[[:space:]]+([^-][^[:space:]]*).*/\1/p')
  fi

  if [[ -n "$NEW_BRANCH" ]]; then
    # main / master / HEAD 는 통과 (방어적)
    case "$NEW_BRANCH" in
      main|master|HEAD)
        :
        ;;
      *)
        # 패턴 검증: vX.Y.Z 또는 vX.Y.Z-<slug>
        # slug = kebab-case, 영문 시작. issue-<digit>-... 형태는 별도 거부.
        VALID_PATTERN='^v[0-9]+\.[0-9]+\.[0-9]+(-[a-z][a-z0-9-]*)?$'
        ISSUE_SLUG_PATTERN='^v[0-9]+\.[0-9]+\.[0-9]+-issue-[0-9]'

        REJECT_REASON=""
        if [[ "$NEW_BRANCH" =~ $ISSUE_SLUG_PATTERN ]]; then
          REJECT_REASON="slug 가 'issue-<숫자>' 로 시작. branch 는 의미 (action/feature) 로 작명. 이슈 번호는 commit msg 의 'Refs/Closes #N' 으로 연동."
        elif [[ ! "$NEW_BRANCH" =~ $VALID_PATTERN ]]; then
          REJECT_REASON="컨벤션 vX.Y.Z-<slug> 와 불일치. 예: v0.7.0-daemon, v0.5.3-hotfix, v0.7.0-rc1. feature/ prefix 금지."
        fi

        if [[ -n "$REJECT_REASON" ]]; then
          cat <<EOF
{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"ERROR: branch 이름 '${NEW_BRANCH}' 가 컨벤션 위반.\n\n${REJECT_REASON}\n\n룰 (templates/memory/feedback-branch-naming-version-suffix.md):\n  - 패턴: vX.Y.Z-<slug>  (slug = kebab-case 영문, 의미 위주)\n  - 예: v0.7.0-daemon / v0.5.3-hotfix / v0.7.0-rc1 / v0.9.0-codex-p2-fixes\n  - 금지: feature/<...>, vX.Y.Z-issue-<N>-..., bare 슬러그\n  - 이슈 연동: branch 이름 대신 commit msg 의 Refs/Closes #N\n\nBypass (rare): BRANCH_NAME_BYPASS=1 git checkout -b ${NEW_BRANCH}"}}
EOF
          exit 0
        fi
        ;;
    esac
  fi

fi  # BRANCH_NAME_BYPASS guard

# 모든 검증 통과
exit 0
