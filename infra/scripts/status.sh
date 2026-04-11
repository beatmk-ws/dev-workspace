#!/bin/bash
# 공유 인프라 상태 확인
# 사용법: ./scripts/status.sh

cd "$(dirname "$0")/.."

echo "=== Shared Local Infrastructure Status ==="
echo ""
docker compose ps --format "table {{.Name}}\t{{.Status}}\t{{.Ports}}"

echo ""
echo "=== Volumes ==="
docker volume ls --filter "name=shared-local-infra" --format "table {{.Name}}\t{{.Driver}}"
