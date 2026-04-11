#!/bin/bash
# Windows hosts 파일에 로컬 도메인 추가
# Caddyfile에서 도메인을 자동 추출
#
# 관리자 권한으로 실행 필요:
#   # Git Bash (관리자):
#   cd infra && ./scripts/setup-hosts.sh
#
#   # PowerShell (관리자):
#   bash ./infra/scripts/setup-hosts.sh

SCRIPT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
CADDYFILE="$SCRIPT_DIR/config/caddy/Caddyfile"
HOSTS_FILE="/c/Windows/System32/drivers/etc/hosts"
MARKER="# === shared-local-infra ==="
END_MARKER="# === end ==="

# Caddyfile에서 도메인 추출
DOMAINS=$(grep -h "^http://" "$CADDYFILE" 2>/dev/null | sed 's|http://||;s| {||' | sort)

if [ -z "$DOMAINS" ]; then
  echo "No domains found in $CADDYFILE"
  exit 1
fi

# 이미 존재하면 기존 블록 제거 후 재생성
if grep -q "$MARKER" "$HOSTS_FILE" 2>/dev/null; then
  echo "Updating existing hosts entries..."
  sed -i "/$MARKER/,/$END_MARKER/d" "$HOSTS_FILE"
fi

echo "Adding local domains to hosts file..."

echo "" >> "$HOSTS_FILE"
echo "$MARKER" >> "$HOSTS_FILE"
echo "127.0.0.1  $(echo $DOMAINS | tr '\n' ' ')" >> "$HOSTS_FILE"
echo "$END_MARKER" >> "$HOSTS_FILE"

echo "Done. Added domains:"
echo "$DOMAINS" | sed 's/^/  /'
