#!/usr/bin/env bash
# bootstrap-project-cache.sh — populate .project-cache.json with GitHub Project IDs.
#
# post-commit hook 가 처음 실행될 때 자동으로 호출. cache 파일이 이미 있으면
# 다시 호출되지 않음. 사용자가 수동으로 재빌드 원할 때 cache 파일 삭제 후 다음 hook
# trigger 시 자동 재생성.
#
# 사용 (수동):
#   bash .claude/hooks/bootstrap-project-cache.sh
#
# 의존: gh CLI (인증된 상태 + project scope). jq 불필요 (pure shell + gh --jq).

set -uo pipefail

REPO_ROOT="${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}"
HOOK_DIR="$REPO_ROOT/.claude/hooks"
PLAN_FILE="$REPO_ROOT/.context/plan.json"
PROJECT_CFG="$REPO_ROOT/.claude/project-config.json"
CACHE_FILE="$HOOK_DIR/.project-cache.json"

# Find kanban URL — env var override / plan.json (dashboard) / project-config.json (BE/container).
# Sequential check: env → plan.json → project-config. plan.json 에 kanban 필드 없으면
# (legacy plan) project-config.json fallback.
KANBAN_URL="${KANBAN_URL:-}"

extract_kanban_from() {
  local f="$1"
  [[ -f "$f" ]] || { echo ""; return; }
  grep -oE '"kanban":\s*"[^"]+"' "$f" \
    | sed 's/.*"\([^"]*\)"$/\1/' \
    | grep -oE 'https://[^[:space:]]*projects/[0-9]+' \
    | head -1
}

if [[ -z "$KANBAN_URL" ]]; then
  KANBAN_URL=$(extract_kanban_from "$PLAN_FILE")
fi
if [[ -z "$KANBAN_URL" ]]; then
  KANBAN_URL=$(extract_kanban_from "$PROJECT_CFG")
fi

if [[ -z "$KANBAN_URL" ]]; then
  echo "❌ kanban URL not found. Provide one of:" >&2
  echo "    - .context/plan.json (sourceOfTruth.kanban)" >&2
  echo "    - .claude/project-config.json ({\"kanban\": \"https://github.com/users/.../projects/N\"})" >&2
  echo "    - env var KANBAN_URL=..." >&2
  exit 1
fi

OWNER=$(echo "$KANBAN_URL" | grep -oE 'users/[^/]+' | sed 's|users/||')
PROJECT_NUM=$(echo "$KANBAN_URL" | grep -oE 'projects/[0-9]+' | grep -oE '[0-9]+')

if [[ -z "$OWNER" || -z "$PROJECT_NUM" ]]; then
  echo "❌ failed to parse owner/project_number from: $KANBAN_URL" >&2
  exit 1
fi

# Project + Status field 조회 (user-owned project — organization 이면 query 수정 필요).
RESULT=$(gh api graphql -F owner="$OWNER" -F number="$PROJECT_NUM" -f query='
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
  }' 2>/dev/null)

PROJECT_ID=$(echo "$RESULT" | grep -oE '"id":\s*"PVT_[^"]+"' | head -1 | sed 's/.*"\([^"]*\)"$/\1/')

if [[ -z "$PROJECT_ID" ]]; then
  echo "❌ project lookup failed. gh CLI 인증 (project scope) 또는 project 존재 확인:" >&2
  echo "$RESULT" >&2
  exit 1
fi

# Status field block 추출. gh --jq 로 직접 query.
STATUS_FIELD_ID=$(gh api graphql -F owner="$OWNER" -F number="$PROJECT_NUM" -f query='
  query($owner: String!, $number: Int!) {
    user(login: $owner) {
      projectV2(number: $number) {
        fields(first: 30) {
          nodes {
            ... on ProjectV2SingleSelectField { id name }
          }
        }
      }
    }
  }' --jq '.data.user.projectV2.fields.nodes[] | select(.name == "Status") | .id' 2>/dev/null | head -1)

if [[ -z "$STATUS_FIELD_ID" ]]; then
  echo "❌ Status field not found in project" >&2
  exit 1
fi

# Status field options. extract options array via gh --jq with regex match.
TODO_OPT=$(gh api graphql -F owner="$OWNER" -F number="$PROJECT_NUM" -f query='
  query($owner: String!, $number: Int!) {
    user(login: $owner) {
      projectV2(number: $number) {
        fields(first: 30) {
          nodes {
            ... on ProjectV2SingleSelectField {
              name
              options { id name }
            }
          }
        }
      }
    }
  }' --jq '.data.user.projectV2.fields.nodes[] | select(.name == "Status") | .options[] | select(.name | test("^(Todo|To Do|Backlog)$"; "i")) | .id' 2>/dev/null | head -1)

IN_PROGRESS_OPT=$(gh api graphql -F owner="$OWNER" -F number="$PROJECT_NUM" -f query='
  query($owner: String!, $number: Int!) {
    user(login: $owner) {
      projectV2(number: $number) {
        fields(first: 30) {
          nodes {
            ... on ProjectV2SingleSelectField {
              name
              options { id name }
            }
          }
        }
      }
    }
  }' --jq '.data.user.projectV2.fields.nodes[] | select(.name == "Status") | .options[] | select(.name | test("in.?progress"; "i")) | .id' 2>/dev/null | head -1)

DONE_OPT=$(gh api graphql -F owner="$OWNER" -F number="$PROJECT_NUM" -f query='
  query($owner: String!, $number: Int!) {
    user(login: $owner) {
      projectV2(number: $number) {
        fields(first: 30) {
          nodes {
            ... on ProjectV2SingleSelectField {
              name
              options { id name }
            }
          }
        }
      }
    }
  }' --jq '.data.user.projectV2.fields.nodes[] | select(.name == "Status") | .options[] | select(.name | test("^(Done|Closed)$"; "i")) | .id' 2>/dev/null | head -1)

if [[ -z "$IN_PROGRESS_OPT" ]]; then
  echo "❌ 'In Progress' option not found in Status field" >&2
  exit 1
fi

# Validation Status field (optional — pentest 보드에 있음, 다른 프로젝트에 없을 수 있음)
VALIDATION_FIELD_ID=$(gh api graphql -F owner="$OWNER" -F number="$PROJECT_NUM" -f query='
  query($owner: String!, $number: Int!) {
    user(login: $owner) {
      projectV2(number: $number) {
        fields(first: 30) {
          nodes {
            ... on ProjectV2SingleSelectField { id name }
          }
        }
      }
    }
  }' --jq '.data.user.projectV2.fields.nodes[] | select(.name != null and (.name | test("validation"; "i"))) | .id' 2>/dev/null | head -1)

PENDING_VERIFY_OPT=""
VERIFIED_OPT=""
if [[ -n "$VALIDATION_FIELD_ID" ]]; then
  PENDING_VERIFY_OPT=$(gh api graphql -F owner="$OWNER" -F number="$PROJECT_NUM" -f query='
    query($owner: String!, $number: Int!) {
      user(login: $owner) {
        projectV2(number: $number) {
          fields(first: 30) {
            nodes {
              ... on ProjectV2SingleSelectField {
                name
                options { id name }
              }
            }
          }
        }
      }
    }' --jq '.data.user.projectV2.fields.nodes[] | select(.name != null and (.name | test("validation"; "i"))) | .options[] | select(.name | test("pending.+verif"; "i")) | .id' 2>/dev/null | head -1)
  VERIFIED_OPT=$(gh api graphql -F owner="$OWNER" -F number="$PROJECT_NUM" -f query='
    query($owner: String!, $number: Int!) {
      user(login: $owner) {
        projectV2(number: $number) {
          fields(first: 30) {
            nodes {
              ... on ProjectV2SingleSelectField {
                name
                options { id name }
              }
            }
          }
        }
      }
    }' --jq '.data.user.projectV2.fields.nodes[] | select(.name != null and (.name | test("validation"; "i"))) | .options[] | select(.name == "Verified") | .id' 2>/dev/null | head -1)
fi

mkdir -p "$HOOK_DIR"
cat > "$CACHE_FILE" <<EOF
{
  "owner": "$OWNER",
  "project_number": $PROJECT_NUM,
  "project_id": "$PROJECT_ID",
  "status_field_id": "$STATUS_FIELD_ID",
  "status_options": {
    "todo": "$TODO_OPT",
    "in_progress": "$IN_PROGRESS_OPT",
    "done": "$DONE_OPT"
  },
  "validation_field_id": "$VALIDATION_FIELD_ID",
  "validation_options": {
    "pending_user_verification": "$PENDING_VERIFY_OPT",
    "verified": "$VERIFIED_OPT"
  }
}
EOF

echo "✅ Cache bootstrapped: $CACHE_FILE"
echo "   owner=$OWNER project=#$PROJECT_NUM status_field=$STATUS_FIELD_ID"
echo "   options: todo=$TODO_OPT in_progress=$IN_PROGRESS_OPT done=$DONE_OPT"
echo "   validation_field=$VALIDATION_FIELD_ID pending=$PENDING_VERIFY_OPT verified=$VERIFIED_OPT"
