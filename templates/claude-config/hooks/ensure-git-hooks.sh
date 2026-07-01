#!/usr/bin/env bash
# ensure-git-hooks.sh — SessionStart hook
#
# 매 Claude Code 세션 시작 시 idempotent 실행:
#   1. core.hooksPath = .githooks (팀 공유 hooks 활성)
#   2. .claude/hooks/.project-cache.json (Project board field ID 캐시)
#
# 안 되어있을 때만 설정 — 이미 되어있으면 조용히 skip.
# 사용자가 매 clone 후 수동으로 명령 칠 필요 X.
#
# Bypass (rare, 예: hooks 일시 비활성):
#   ENSURE_GIT_HOOKS_SKIP=1 를 셸 env 로 export

set -uo pipefail

# Bypass
[[ "${ENSURE_GIT_HOOKS_SKIP:-0}" == "1" ]] && exit 0

# Git repo 안이어야 (다른 곳에서 실행되면 조용히 skip)
git rev-parse --git-dir >/dev/null 2>&1 || exit 0

# 1. core.hooksPath 활성
CURRENT_HOOKS_PATH=$(git config --local core.hooksPath 2>/dev/null || echo "")
if [[ "$CURRENT_HOOKS_PATH" != ".githooks" ]] && [[ -d .githooks ]]; then
    git config --local core.hooksPath .githooks
    echo "✓ core.hooksPath = .githooks (auto-activated)" >&2
fi

# 2. bootstrap-project-cache (한 번만)
CACHE=".claude/hooks/.project-cache.json"
BOOTSTRAP=".claude/hooks/bootstrap-project-cache.sh"
if [[ ! -f "$CACHE" ]] && [[ -x "$BOOTSTRAP" ]]; then
    echo "→ Bootstrapping Project board cache..." >&2
    bash "$BOOTSTRAP" >&2 2>&1 || echo "  ⚠ bootstrap-project-cache 실패 (수동 확인 필요)" >&2
fi

exit 0
