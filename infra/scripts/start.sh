#!/bin/bash
# 공유 인프라 시작
# 사용법: ./scripts/start.sh [profile]
# 예시:
#   ./scripts/start.sh              # db 프로파일 (MariaDB + PostgreSQL)
#   ./scripts/start.sh all          # 전체
#   ./scripts/start.sh manman       # manman-market에 필요한 서비스만
#   ./scripts/start.sh segan        # segan에 필요한 서비스만

cd "$(dirname "$0")/.."

PROFILE="${1:-db}"

echo "Starting shared-local-infra (profile: $PROFILE)..."
docker compose --profile "$PROFILE" up -d

echo ""
echo "Status:"
docker compose ps --format "table {{.Name}}\t{{.Status}}\t{{.Ports}}"
