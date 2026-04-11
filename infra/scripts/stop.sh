#!/bin/bash
# 공유 인프라 중지
# 사용법: ./scripts/stop.sh

cd "$(dirname "$0")/.."

echo "Stopping shared-local-infra..."
docker compose down

echo "Done."
