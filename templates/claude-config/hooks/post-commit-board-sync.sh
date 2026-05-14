#!/usr/bin/env bash
# post-commit-board-sync.sh — PostToolUse hook for Bash (git commit).
#
# 사용자가 commit message 만 적고 TodoWrite 우회하는 케이스 대응. commit 직후
# 자동으로 GitHub Project board Status / Validation Status 갱신.
#
# Trigger: PostToolUse + tool_name=Bash + command contains "git commit"
# Skip:    commit 실패 (tool_response 가 error 면 noop)
#
# Parsing:
#   Refs #N / Refs ORG/REPO#N        → Status = In Progress (현재 Done 이면 유지)
#   Closes / Fixes / Resolves #N     → Status = Done + Validation = Pending User Verification
#
# Repo 추론:
#   1) command 안의 `cd <path>` 또는 `git -C <path>` 발견 시 그 경로의 repo
#   2) 없으면 CLAUDE_PROJECT_DIR 의 repo (origin URL 에서 추출)
#
# Cross-repo: ORG/REPO#N 형태는 ORG/REPO 의 issue 로 lookup. (현재 단일 board 가
# multi-repo issue 다 포함하므로 repo 이름으로 필터링.)
#
# 항상 exit 0 (Claude blocking 방지).

set -uo pipefail
trap 'exit 0' ERR

HOOK_DIR="${CLAUDE_PROJECT_DIR:-$(pwd)}/.claude/hooks"
CACHE_FILE="$HOOK_DIR/.project-cache.json"
LOG_FILE="$HOOK_DIR/sync.log"
log() { echo "[$(date +%FT%T)] [commit-sync] $*" >> "$LOG_FILE"; }

PAYLOAD=$(cat 2>/dev/null || true)
[[ -z "$PAYLOAD" ]] && exit 0

TOOL_NAME=$(echo "$PAYLOAD" | jq -r '.tool_name // empty' 2>/dev/null || echo "")
[[ "$TOOL_NAME" != "Bash" ]] && exit 0

COMMAND=$(echo "$PAYLOAD" | jq -r '.tool_input.command // empty' 2>/dev/null || echo "")
[[ -z "$COMMAND" ]] && exit 0

# git commit 만. add / log / status / push 등 통과.
echo "$COMMAND" | grep -qE '(^|[^[:alnum:]_-])git[[:space:]]+commit([[:space:]]|$)' || exit 0

# commit 실패는 skip (pre-commit hook block / nothing to commit / etc.)
TOOL_RESPONSE=$(echo "$PAYLOAD" | jq -r '.tool_response // empty' 2>/dev/null || echo "")
if echo "$TOOL_RESPONSE" | grep -qiE '(rejected|aborted|nothing to commit|hook declined|failed)'; then
  log "commit failed → skip"
  exit 0
fi

# Repo 추출 — command 의 `cd PATH && ...` 또는 `git -C PATH ...` 패턴
REPO_PATH=""
# `cd "PATH"` (따옴표) — 따옴표 안 모든 문자 허용
if [[ "$COMMAND" =~ cd[[:space:]]+\"([^\"]+)\" ]]; then
  REPO_PATH="${BASH_REMATCH[1]}"
# `cd PATH` (따옴표 없음) — &, |, ;, 공백 전까지
elif [[ "$COMMAND" =~ cd[[:space:]]+([^[:space:]\;\&\|]+) ]]; then
  REPO_PATH="${BASH_REMATCH[1]}"
# `git -C PATH`
elif [[ "$COMMAND" =~ git[[:space:]]+-C[[:space:]]+\"([^\"]+)\" ]]; then
  REPO_PATH="${BASH_REMATCH[1]}"
elif [[ "$COMMAND" =~ git[[:space:]]+-C[[:space:]]+([^[:space:]\;\&\|]+) ]]; then
  REPO_PATH="${BASH_REMATCH[1]}"
fi
[[ -z "$REPO_PATH" ]] && REPO_PATH="${CLAUDE_PROJECT_DIR:-$(pwd)}"

# Detect repo name from git remote (origin)
DEFAULT_REPO=$(git -C "$REPO_PATH" remote get-url origin 2>/dev/null | sed -E 's|.*[:/]([^/]+/[^/.]+)(\.git)?$|\1|' | sed -E 's|^([^/]+)/(.+)$|\2|')
DEFAULT_OWNER=$(git -C "$REPO_PATH" remote get-url origin 2>/dev/null | sed -E 's|.*[:/]([^/]+)/[^/]+(\.git)?$|\1|')

if [[ -z "$DEFAULT_REPO" ]]; then
  log "repo detect 실패 path=$REPO_PATH"
  exit 0
fi

# Last commit message
MSG=$(git -C "$REPO_PATH" log -1 --format=%B 2>/dev/null)
if [[ -z "$MSG" ]]; then
  log "commit message empty"
  exit 0
fi

log "commit repo=$DEFAULT_OWNER/$DEFAULT_REPO path=$REPO_PATH"

# Bootstrap cache
[[ ! -f "$CACHE_FILE" ]] && bash "$HOOK_DIR/bootstrap-project-cache.sh" 2>>"$LOG_FILE" || true
[[ ! -f "$CACHE_FILE" ]] && { log "cache absent — skip"; exit 0; }

OWNER=$(jq -r '.owner // empty' "$CACHE_FILE")
PROJECT_NUM=$(jq -r '.project_number // empty' "$CACHE_FILE")
PROJECT_ID=$(jq -r '.project_id // empty' "$CACHE_FILE")
STATUS_FIELD_ID=$(jq -r '.status_field_id // empty' "$CACHE_FILE")
IN_PROGRESS_OPT=$(jq -r '.status_options.in_progress // empty' "$CACHE_FILE")
DONE_OPT=$(jq -r '.status_options.done // empty' "$CACHE_FILE")
VALIDATION_FIELD_ID=$(jq -r '.validation_field_id // empty' "$CACHE_FILE")
PENDING_VERIFY_OPT=$(jq -r '.validation_options.pending_user_verification // empty' "$CACHE_FILE")

[[ -z "$PROJECT_ID" || -z "$STATUS_FIELD_ID" ]] && { log "cache incomplete"; exit 0; }

# Fetch all board items (paginated — items(first:100) was the silent-miss bug)
ITEMS_JSON_FILE="$(mktemp)"
echo '[]' > "$ITEMS_JSON_FILE"
CURSOR=""
while :; do
  if [[ -n "$CURSOR" ]]; then
    PAGE=$(gh api graphql -f query='
      query($owner: String!, $number: Int!, $after: String) {
        user(login: $owner) { projectV2(number: $number) {
          items(first: 100, after: $after) {
            pageInfo { hasNextPage endCursor }
            nodes { id content { ... on Issue { number repository { name } } } }
          }
        } }
      }' -f owner="$OWNER" -F number="$PROJECT_NUM" -f after="$CURSOR" 2>>"$LOG_FILE")
  else
    PAGE=$(gh api graphql -f query='
      query($owner: String!, $number: Int!) {
        user(login: $owner) { projectV2(number: $number) {
          items(first: 100) {
            pageInfo { hasNextPage endCursor }
            nodes { id content { ... on Issue { number repository { name } } } }
          }
        } }
      }' -f owner="$OWNER" -F number="$PROJECT_NUM" 2>>"$LOG_FILE")
  fi
  # process substitution `<(...)` Git Bash 에서 /proc/fd 접근 실패. temp file.
  echo "$PAGE" | jq -c '.data.user.projectV2.items.nodes // []' > "$ITEMS_JSON_FILE.page"
  jq -s 'add' "$ITEMS_JSON_FILE" "$ITEMS_JSON_FILE.page" > "$ITEMS_JSON_FILE.tmp" && mv "$ITEMS_JSON_FILE.tmp" "$ITEMS_JSON_FILE"
  rm -f "$ITEMS_JSON_FILE.page"
  HAS_NEXT=$(echo "$PAGE" | jq -r '.data.user.projectV2.items.pageInfo.hasNextPage // false')
  CURSOR=$(echo "$PAGE" | jq -r '.data.user.projectV2.items.pageInfo.endCursor // ""')
  [[ "$HAS_NEXT" != "true" ]] && break
done

apply_field() {
  local item_id="$1" field="$2" opt="$3"
  gh api graphql -f query='
    mutation($p:ID!,$i:ID!,$f:ID!,$v:String!){
      updateProjectV2ItemFieldValue(input:{
        projectId:$p, itemId:$i, fieldId:$f, value:{singleSelectOptionId:$v}
      }){projectV2Item{id}}}
  ' -f p="$PROJECT_ID" -f i="$item_id" -f f="$field" -f v="$opt" >>"$LOG_FILE" 2>&1
}

# Find item id for (repo, number)
find_item() {
  local repo="$1" num="$2"
  jq -r --argjson n "$num" --arg r "$repo" \
    '.[] | select(.content?.number == $n and .content?.repository?.name == $r) | .id' \
    "$ITEMS_JSON_FILE" 2>/dev/null | head -1
}

# Refs 처리 전 현재 Status 확인 — Done 이면 보호 (덮지 않음)
current_status() {
  local item_id="$1"
  gh api graphql -f query='
    query($i:ID!){ node(id:$i){ ... on ProjectV2Item {
      fieldValues(first:30){ nodes{
        ... on ProjectV2ItemFieldSingleSelectValue { field{... on ProjectV2SingleSelectField {name}} name }
      } }
    } } }
  ' -f i="$item_id" 2>/dev/null | jq -r '.data.node.fieldValues.nodes[] | select(.field?.name=="Status") | .name' 2>/dev/null | head -1
}

# Parse refs from commit message
# Form 1: bare #N (no owner/repo) → use DEFAULT_OWNER/DEFAULT_REPO
# Form 2: org/repo#N → that repo
# Multiple refs allowed on same keyword line, and across lines.
process_ref() {
  local keyword="$1" repo="$2" num="$3"
  local item_id
  item_id=$(find_item "$repo" "$num")
  if [[ -z "$item_id" ]]; then
    log "WARN: ${repo}#${num} not on board (keyword=$keyword)"
    return
  fi
  case "$keyword" in
    refs)
      # Refs 는 Done 상태를 덮지 않음. Todo / In Progress / null 일 때만 In Progress 로.
      CUR=$(current_status "$item_id")
      if [[ "$CUR" == "Done" ]]; then
        log "skip ${repo}#${num} Refs — already Done, protected"
      else
        apply_field "$item_id" "$STATUS_FIELD_ID" "$IN_PROGRESS_OPT" \
          && log "✓ ${repo}#${num} → In Progress (Refs, was=$CUR)"
      fi
      ;;
    closes|fixes|resolves)
      apply_field "$item_id" "$STATUS_FIELD_ID" "$DONE_OPT" \
        && log "✓ ${repo}#${num} → Done (${keyword})"
      [[ -n "$VALIDATION_FIELD_ID" && -n "$PENDING_VERIFY_OPT" ]] && \
        apply_field "$item_id" "$VALIDATION_FIELD_ID" "$PENDING_VERIFY_OPT" \
          && log "✓ ${repo}#${num} → Pending User Verification"
      # Actual issue close — GitHub 의 표준 'Closes 머지 시 close' 를 기다리지 않고
      # commit 직후 close. cross-repo 도 OK (--repo 명시).
      # 이미 close 된 issue 면 gh 가 '! Issue ... is already closed' 만 출력하고 exit 0.
      REPO_FOR_CLOSE="$DEFAULT_OWNER/$repo"
      if gh issue close "$num" --repo "$REPO_FOR_CLOSE" --reason completed 2>>"$LOG_FILE"; then
        log "✓ ${REPO_FOR_CLOSE}#${num} → closed (gh issue close)"
      else
        log "WARN: ${REPO_FOR_CLOSE}#${num} close 실패 (권한 부족 또는 not found)"
      fi
      ;;
  esac
}

# Regex: capture keyword + optional owner/repo + #N. case-insensitive.
# 한 줄에 여러 issue 가능 (e.g., "Closes #1, Closes #2", "Refs #1 #2")
while IFS= read -r line; do
  # Closes/Fixes/Resolves keywords — terminal/closing
  for kw in closes fixes resolves; do
    while [[ "$line" =~ ([Cc][Ll][Oo][Ss][Ee][Ss]|[Ff][Ii][Xx][Ee][Ss]|[Rr][Ee][Ss][Oo][Ll][Vv][Ee][Ss])[[:space:]]+(([a-zA-Z0-9_.-]+)/([a-zA-Z0-9_.-]+))?#([0-9]+) ]]; do
      KEYWORD=$(echo "${BASH_REMATCH[1]}" | tr '[:upper:]' '[:lower:]')
      REPO_PART="${BASH_REMATCH[4]:-$DEFAULT_REPO}"
      NUM="${BASH_REMATCH[5]}"
      process_ref "$KEYWORD" "$REPO_PART" "$NUM"
      line="${line/${BASH_REMATCH[0]}/}"
    done
    break
  done
  # Refs — in-progress only
  while [[ "$line" =~ [Rr][Ee][Ff][Ss][[:space:]]+(([a-zA-Z0-9_.-]+)/([a-zA-Z0-9_.-]+))?#([0-9]+) ]]; do
    REPO_PART="${BASH_REMATCH[3]:-$DEFAULT_REPO}"
    NUM="${BASH_REMATCH[4]}"
    process_ref "refs" "$REPO_PART" "$NUM"
    line="${line/${BASH_REMATCH[0]}/}"
  done
done <<< "$MSG"

rm -f "$ITEMS_JSON_FILE"
exit 0
