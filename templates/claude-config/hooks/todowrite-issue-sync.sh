#!/usr/bin/env bash
# todowrite-issue-sync.sh — PostToolUse hook for TodoWrite.
#
# Plan ↔ Issue 1:1 의 status sync 자동화. todo content 컨벤션:
#   "#N 작업명"  또는  "org/repo#N 작업명" (cross-repo)
#
# 동작:
#   - todo (pending|completed) → in_progress: Project Status field 를 "In Progress" 로
#   - 다른 전이는 무시 (close 는 commit `Closes #N` 가 함)
#   - "#N" 패턴 없는 todo: warning 로그 후 무시
#
# 항상 exit 0 (Claude blocking 방지).
#
# Dependencies: node, gh (jq 의존 X — Windows bash 환경 호환).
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
PAYLOAD=$(cat 2>/dev/null || true)
[[ -z "$PAYLOAD" ]] && exit 0

# tool_name + todos extract via node (jq 불요)
TOOL_NAME=$(node -e '
let raw="";process.stdin.on("data",d=>raw+=d);process.stdin.on("end",()=>{
  try{ const j=JSON.parse(raw); process.stdout.write(j.tool_name||""); }catch(e){}
});' <<< "$PAYLOAD")
[[ "$TOOL_NAME" != "TodoWrite" ]] && exit 0

# todos 를 줄 단위로 emit — 각 줄: "<status>\t<content>"
TODO_LINES=$(node -e '
let raw="";process.stdin.on("data",d=>raw+=d);process.stdin.on("end",()=>{
  try{
    const j=JSON.parse(raw);
    const todos=(j.tool_input&&j.tool_input.todos)||[];
    for(const t of todos){
      const s=(t&&t.status)||"";
      const c=(t&&t.content)||"";
      if(s&&c) process.stdout.write(s+"\t"+c.replace(/\r?\n/g," ")+"\n");
    }
  }catch(e){}
});' <<< "$PAYLOAD")

[[ -z "$TODO_LINES" ]] && exit 0

# Bootstrap cache if missing
if [[ ! -f "$CACHE_FILE" ]]; then
  log "Cache missing, bootstrap..."
  bash "$HOOK_DIR/bootstrap-project-cache.sh" 2>>"$LOG_FILE" || true
fi

if [[ ! -f "$CACHE_FILE" ]]; then
  log "Cache absent — todo sync skipped"
  exit 0
fi

# Cache 파싱 — grep 으로 (jq 불요).
extract_val() {
  local key="$1"
  grep -oE "\"$key\":[[:space:]]*\"[^\"]+\"" "$CACHE_FILE" | head -1 | sed -E 's/.*"([^"]+)"$/\1/'
}
extract_num() {
  local key="$1"
  grep -oE "\"$key\":[[:space:]]*[0-9]+" "$CACHE_FILE" | head -1 | grep -oE '[0-9]+'
}
extract_in_progress_opt() {
  # nested: .status_options.in_progress
  grep -A 5 '"status_options"' "$CACHE_FILE" | grep -oE '"in_progress":[[:space:]]*"[^"]+"' | head -1 | sed -E 's/.*"([^"]+)"$/\1/'
}

OWNER=$(extract_val "owner")
PROJECT_NUM=$(extract_num "project_number")
PROJECT_ID=$(extract_val "project_id")
STATUS_FIELD_ID=$(extract_val "status_field_id")
IN_PROGRESS_OPT=$(extract_in_progress_opt)

if [[ -z "$PROJECT_ID" || -z "$STATUS_FIELD_ID" || -z "$IN_PROGRESS_OPT" ]]; then
  log "Cache incomplete (owner=$OWNER pid=$PROJECT_ID fid=$STATUS_FIELD_ID opt=$IN_PROGRESS_OPT)"
  rm -f "$CACHE_FILE"
  exit 0
fi

# Default repo 이름 (cross-repo prefix 없는 todo 용)
DEFAULT_REPO=$(cd "${CLAUDE_PROJECT_DIR:-$(pwd)}" 2>/dev/null && \
  git config --get remote.origin.url 2>/dev/null | \
  sed -E 's|^.*[:/][^/]+/([^/.]+)(\.git)?$|\1|')

# Previous state — content 별 마지막 status 매핑 (간단 grep 기반).
declare -A OLD_STATUS_MAP
if [[ -f "$STATE_FILE" ]]; then
  while IFS=$'\t' read -r s c; do
    [[ -z "$s" || -z "$c" ]] && continue
    OLD_STATUS_MAP["$c"]="$s"
  done < "$STATE_FILE"
fi

# Process transitions
while IFS=$'\t' read -r STATUS CONTENT; do
  [[ -z "$STATUS" || -z "$CONTENT" ]] && continue

  OLD_STATUS="${OLD_STATUS_MAP[$CONTENT]:-}"

  # in_progress 진입 transition 만 처리
  [[ "$STATUS" != "in_progress" ]] && continue
  [[ "$OLD_STATUS" == "in_progress" ]] && continue

  # #N parse (anchor 없음, cross-repo prefix 허용).
  REF=$(echo "$CONTENT" | grep -oE '([a-zA-Z0-9_.-]+/[a-zA-Z0-9_.-]+)?#[0-9]+' | head -1)
  if [[ -z "$REF" ]]; then
    log "WARN: no #N pattern → $CONTENT"
    continue
  fi
  ISSUE_NUM=$(echo "$REF" | grep -oE '[0-9]+$' | head -1)
  if [[ "$REF" =~ ^([a-zA-Z0-9_.-]+/([a-zA-Z0-9_.-]+))#[0-9]+$ ]]; then
    ISSUE_REPO="${BASH_REMATCH[2]}"
  else
    ISSUE_REPO="$DEFAULT_REPO"
  fi

  # Project item ID lookup — gh --jq 로 서버측 파싱 (local jq 불요).
  ITEM_ID=$(gh api graphql \
    -f owner="$OWNER" -F number="$PROJECT_NUM" \
    -f query='
      query($owner: String!, $number: Int!) {
        user(login: $owner) {
          projectV2(number: $number) {
            items(first: 100) {
              nodes {
                id
                content { ... on Issue { number repository { name } } }
              }
            }
          }
        }
      }' \
    --jq '.data.user.projectV2.items.nodes[]? | select(.content.number == ('"$ISSUE_NUM"') and (.content.repository.name == "'"$ISSUE_REPO"'" or "'"$ISSUE_REPO"'" == "")) | .id' \
    2>>"$LOG_FILE" | head -1)

  if [[ -z "$ITEM_ID" ]]; then
    log "WARN: $ISSUE_REPO#$ISSUE_NUM not in project board (skip)"
    continue
  fi

  # Set Status = In Progress
  if gh api graphql -f query='
    mutation($project: ID!, $item: ID!, $field: ID!, $value: String!) {
      updateProjectV2ItemFieldValue(input: {
        projectId: $project
        itemId: $item
        fieldId: $field
        value: { singleSelectOptionId: $value }
      }) { projectV2Item { id } }
    }' -f project="$PROJECT_ID" -f item="$ITEM_ID" -f field="$STATUS_FIELD_ID" -f value="$IN_PROGRESS_OPT" >>"$LOG_FILE" 2>&1; then
    log "✓ $ISSUE_REPO#$ISSUE_NUM → In Progress"
  else
    log "✗ $ISSUE_REPO#$ISSUE_NUM update failed"
  fi
done <<< "$TODO_LINES"

# Persist new state (TSV format)
: > "$STATE_FILE"
while IFS=$'\t' read -r STATUS CONTENT; do
  [[ -z "$STATUS" || -z "$CONTENT" ]] && continue
  printf "%s\t%s\n" "$STATUS" "$CONTENT" >> "$STATE_FILE"
done <<< "$TODO_LINES"

exit 0
