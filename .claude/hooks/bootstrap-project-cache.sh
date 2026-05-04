#!/usr/bin/env bash
# bootstrap-project-cache.sh — populate .project-cache.json with GitHub Project IDs.
#
# todowrite-issue-sync.sh 가 처음 실행될 때 자동으로 호출. cache 파일이 이미 있으면
# 다시 호출되지 않음. 사용자가 수동으로 재빌드 원할 때 cache 파일 삭제 후 다음 hook
# trigger 시 자동 재생성.
#
# 사용 (수동):
#   bash .claude/hooks/bootstrap-project-cache.sh
#
# 의존: jq, gh CLI (인증된 상태 + project scope)

set -uo pipefail

HOOK_DIR="${CLAUDE_PROJECT_DIR:-$(pwd)}/.claude/hooks"
PLAN_FILE="${CLAUDE_PROJECT_DIR:-$(pwd)}/.claude/plan.json"
CACHE_FILE="$HOOK_DIR/.project-cache.json"

[[ ! -f "$PLAN_FILE" ]] && { echo "❌ plan.json not found at $PLAN_FILE" >&2; exit 1; }

KANBAN_URL=$(jq -r '.sourceOfTruth.kanban // empty' "$PLAN_FILE" 2>/dev/null)
[[ -z "$KANBAN_URL" ]] && { echo "❌ no kanban URL in plan.json sourceOfTruth.kanban" >&2; exit 1; }

OWNER=$(echo "$KANBAN_URL" | grep -oE 'users/[^/]+' | sed 's|users/||')
PROJECT_NUM=$(echo "$KANBAN_URL" | grep -oE 'projects/[0-9]+' | grep -oE '[0-9]+')

if [[ -z "$OWNER" || -z "$PROJECT_NUM" ]]; then
  echo "❌ failed to parse owner/project_number from: $KANBAN_URL" >&2
  exit 1
fi

# Project + Status field 조회 (user-owned project 가정 — organization 이면 query 수정 필요)
RESULT=$(gh api graphql -f query='
  query($owner: String!, $number: Int!) {
    user(login: $owner) {
      projectV2(number: $number) {
        id
        fields(first: 30) {
          nodes {
            ... on ProjectV2SingleSelectField {
              id
              name
              options { id name }
            }
          }
        }
      }
    }
  }' -f owner="$OWNER" -F number="$PROJECT_NUM" 2>&1)

PROJECT_ID=$(echo "$RESULT" | jq -r '.data.user.projectV2.id // empty' 2>/dev/null)

if [[ -z "$PROJECT_ID" ]]; then
  echo "❌ project lookup 실패. gh 인증 (project scope) 또는 project 존재 확인:" >&2
  echo "$RESULT" >&2
  exit 1
fi

STATUS_FIELD=$(echo "$RESULT" | jq -c '.data.user.projectV2.fields.nodes[]? | select(.name == "Status")' 2>/dev/null)
STATUS_FIELD_ID=$(echo "$STATUS_FIELD" | jq -r '.id // empty' 2>/dev/null)

if [[ -z "$STATUS_FIELD_ID" ]]; then
  echo "⚠ Status field 가 없음 — Project board 의 default Status 컬럼이 삭제됬거나 이름 변경됨" >&2
  exit 1
fi

# Standard 옵션 매칭 (case-insensitive)
IN_PROGRESS=$(echo "$STATUS_FIELD" | jq -r '.options[]? | select(.name | test("in.?progress"; "i")) | .id' 2>/dev/null | head -1)
TODO=$(echo "$STATUS_FIELD" | jq -r '.options[]? | select(.name | test("^(todo|to do|backlog)"; "i")) | .id' 2>/dev/null | head -1)
DONE=$(echo "$STATUS_FIELD" | jq -r '.options[]? | select(.name | test("done|closed"; "i")) | .id' 2>/dev/null | head -1)

if [[ -z "$IN_PROGRESS" ]]; then
  echo "⚠ Status field 에 'In Progress' 옵션 없음. Project board 에 추가 필요." >&2
  exit 1
fi

cat > "$CACHE_FILE" <<EOF
{
  "owner": "$OWNER",
  "project_number": $PROJECT_NUM,
  "project_id": "$PROJECT_ID",
  "status_field_id": "$STATUS_FIELD_ID",
  "status_options": {
    "todo": "$TODO",
    "in_progress": "$IN_PROGRESS",
    "done": "$DONE"
  }
}
EOF

echo "✅ Cache bootstrapped: $CACHE_FILE"
echo "   owner=$OWNER project=#$PROJECT_NUM status_field=$STATUS_FIELD_ID"
