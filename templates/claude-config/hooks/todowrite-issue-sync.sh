#!/usr/bin/env bash
# todowrite-issue-sync.sh — PostToolUse hook for TodoWrite.
#
# Plan ↔ Issue 1:1 의 status sync 자동화. todo content 컨벤션:
#   "#N 작업명"  (N = GitHub Issue 번호)
#
# 동작:
#   - todo (pending|completed) → in_progress: Project Status field 를 "In Progress" 로
#   - 다른 전이는 무시 (close 는 commit `Closes #N` 가 함)
#   - "#N" prefix 없는 todo: warning 로그 후 무시
#
# 항상 exit 0 (Claude blocking 방지).
#
# State:  .claude/hooks/.todo-state.json    (last seen todos)
# Cache:  .claude/hooks/.project-cache.json (auto-bootstrap)
# Log:    .claude/hooks/sync.log

set -uo pipefail
trap 'exit 0' ERR

HOOK_DIR="${CLAUDE_PROJECT_DIR:-$(pwd)}/.claude/hooks"
STATE_FILE="$HOOK_DIR/.todo-state.json"
CACHE_FILE="$HOOK_DIR/.project-cache.json"
LOG_FILE="$HOOK_DIR/sync.log"

log() { echo "[$(date +%FT%T)] $*" >> "$LOG_FILE"; }

# Read payload
PAYLOAD=$(cat)
TOOL_NAME=$(echo "$PAYLOAD" | jq -r '.tool_name // empty' 2>/dev/null || echo "")
[[ "$TOOL_NAME" != "TodoWrite" ]] && exit 0

NEW_TODOS=$(echo "$PAYLOAD" | jq -c '.tool_input.todos // []' 2>/dev/null)
[[ -z "$NEW_TODOS" || "$NEW_TODOS" == "null" ]] && exit 0

# Bootstrap cache if missing
if [[ ! -f "$CACHE_FILE" ]]; then
  log "Cache missing, bootstrap..."
  bash "$HOOK_DIR/bootstrap-project-cache.sh" 2>>"$LOG_FILE" || true
fi

# Even after bootstrap, if cache still missing or incomplete → save state and exit silently
if [[ ! -f "$CACHE_FILE" ]]; then
  log "Cache absent — todo sync skipped"
  echo "$NEW_TODOS" > "$STATE_FILE"
  exit 0
fi

OWNER=$(jq -r '.owner // empty' "$CACHE_FILE")
PROJECT_NUM=$(jq -r '.project_number // empty' "$CACHE_FILE")
PROJECT_ID=$(jq -r '.project_id // empty' "$CACHE_FILE")
STATUS_FIELD_ID=$(jq -r '.status_field_id // empty' "$CACHE_FILE")
IN_PROGRESS_OPT=$(jq -r '.status_options.in_progress // empty' "$CACHE_FILE")

if [[ -z "$PROJECT_ID" || -z "$STATUS_FIELD_ID" || -z "$IN_PROGRESS_OPT" ]]; then
  log "Cache incomplete — clear for re-bootstrap"
  rm -f "$CACHE_FILE"
  echo "$NEW_TODOS" > "$STATE_FILE"
  exit 0
fi

# Previous state
OLD_TODOS="[]"
[[ -f "$STATE_FILE" ]] && OLD_TODOS=$(cat "$STATE_FILE" 2>/dev/null || echo "[]")

# Process transitions
while IFS= read -r todo; do
  [[ -z "$todo" ]] && continue

  CONTENT=$(echo "$todo" | jq -r '.content // ""' 2>/dev/null)
  STATUS=$(echo "$todo" | jq -r '.status // ""' 2>/dev/null)

  # content 매칭 — 임시 strategy (개선 여지: id 필드 사용 가능 시 활용)
  OLD_STATUS=$(echo "$OLD_TODOS" | jq -r --arg c "$CONTENT" '[.[] | select(.content == $c) | .status][0] // ""' 2>/dev/null || echo "")

  # in_progress 진입 transition 만 처리
  [[ "$STATUS" != "in_progress" ]] && continue
  [[ "$OLD_STATUS" == "in_progress" ]] && continue

  # #N prefix parse
  ISSUE_NUM=$(echo "$CONTENT" | grep -oE '^#[0-9]+' | tr -d '#' | head -1)
  if [[ -z "$ISSUE_NUM" ]]; then
    log "WARN: no #N prefix → $CONTENT"
    continue
  fi

  # Project item ID lookup (issue → project item)
  # Note: user vs organization owner — adjust query based on project owner type if needed
  ITEM_ID=$(gh api graphql -f query='
    query($owner: String!, $number: Int!) {
      user(login: $owner) {
        projectV2(number: $number) {
          items(first: 200) {
            nodes {
              id
              content { ... on Issue { number } }
            }
          }
        }
      }
    }' -f owner="$OWNER" -F number="$PROJECT_NUM" 2>>"$LOG_FILE" | \
    jq -r --argjson n "$ISSUE_NUM" '.data.user.projectV2.items.nodes[]? | select(.content.number == $n) | .id' 2>/dev/null | head -1)

  if [[ -z "$ITEM_ID" ]]; then
    log "WARN: issue #$ISSUE_NUM not in project board (recently created? multi-repo not added?)"
    continue
  fi

  # Set Status = In Progress
  gh api graphql -f query='
    mutation($project: ID!, $item: ID!, $field: ID!, $value: String!) {
      updateProjectV2ItemFieldValue(input: {
        projectId: $project
        itemId: $item
        fieldId: $field
        value: { singleSelectOptionId: $value }
      }) { projectV2Item { id } }
    }' -f project="$PROJECT_ID" -f item="$ITEM_ID" -f field="$STATUS_FIELD_ID" -f value="$IN_PROGRESS_OPT" >>"$LOG_FILE" 2>&1 \
    && log "✓ Issue #$ISSUE_NUM → In Progress" \
    || log "✗ Issue #$ISSUE_NUM update failed"
done < <(echo "$NEW_TODOS" | jq -c '.[]?' 2>/dev/null)

# Persist new state
echo "$NEW_TODOS" > "$STATE_FILE"

exit 0
