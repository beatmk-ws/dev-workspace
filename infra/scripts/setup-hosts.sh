#!/bin/bash
# Windows hosts 파일에 로컬 도메인 추가
# sites/*.caddy 파일에서 도메인을 자동 추출
#
# 관리자 권한으로 실행 필요:
#   # Git Bash (관리자):
#   cd infra && ./scripts/setup-hosts.sh
#
#   # PowerShell (관리자):
#   bash ./infra/scripts/setup-hosts.sh

SCRIPT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
SITES_DIR="$SCRIPT_DIR/config/caddy/sites"
HOSTS_FILE="/c/Windows/System32/drivers/etc/hosts"
MARKER="# === shared-local-infra ==="
END_MARKER="# === end ==="

# sites/*.caddy에서 도메인 추출
DOMAINS=$(grep -h "^http://" "$SITES_DIR"/*.caddy 2>/dev/null | sed 's|http://||;s| {||' | sort)

if [ -z "$DOMAINS" ]; then
  echo "No domains found in $SITES_DIR/*.caddy"
  exit 1
fi

# 이미 존재하면 기존 블록 제거 후 재생성
if grep -q "$MARKER" "$HOSTS_FILE" 2>/dev/null; then
  echo "Updating existing hosts entries..."
  # 기존 블록을 제거하는 임시 파일
  sed -i "/$MARKER/,/$END_MARKER/d" "$HOSTS_FILE"
fi

echo "Adding local domains to hosts file..."

echo "" >> "$HOSTS_FILE"
echo "$MARKER" >> "$HOSTS_FILE"
echo "127.0.0.1  $(echo $DOMAINS | tr '\n' ' ')" >> "$HOSTS_FILE"
echo "$END_MARKER" >> "$HOSTS_FILE"

echo "Done. Added domains:"
echo "$DOMAINS" | sed 's/^/  /'
