#!/bin/bash
# 로컬 도메인을 hosts 파일에 추가
# Caddyfile에서 도메인을 자동 추출
#
# macOS / Linux:
#   sudo bash infra/scripts/setup-hosts.sh
#
# Windows (Git Bash, 관리자):
#   cd infra && ./scripts/setup-hosts.sh

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
CADDYFILE="$SCRIPT_DIR/config/caddy/Caddyfile"
MARKER="# === shared-local-infra ==="
END_MARKER="# === end ==="

# OS별 hosts 파일 경로
if [[ "$OSTYPE" == "darwin"* ]] || [[ "$OSTYPE" == "linux-gnu"* ]]; then
  HOSTS_FILE="/etc/hosts"
elif [[ "$OSTYPE" == "msys" ]] || [[ "$OSTYPE" == "cygwin" ]]; then
  HOSTS_FILE="/c/Windows/System32/drivers/etc/hosts"
else
  echo "Unsupported OS: $OSTYPE"
  exit 1
fi

# 권한 체크
if [[ "$OSTYPE" == "darwin"* ]] || [[ "$OSTYPE" == "linux-gnu"* ]]; then
  if [ "$EUID" -ne 0 ]; then
    echo "Error: sudo 권한이 필요합니다."
    echo "  sudo bash $0"
    exit 1
  fi
fi

# Caddyfile에서 도메인 추출
DOMAINS=$(grep -h "^http://" "$CADDYFILE" 2>/dev/null | sed 's|http://||;s| {||' | sort)

if [ -z "$DOMAINS" ]; then
  echo "No domains found in $CADDYFILE"
  exit 1
fi

# 이미 존재하면 기존 블록 제거 후 재생성
if grep -q "$MARKER" "$HOSTS_FILE" 2>/dev/null; then
  echo "Updating existing hosts entries..."
  # macOS sed와 GNU sed 호환
  if [[ "$OSTYPE" == "darwin"* ]]; then
    sed -i '' "/$MARKER/,/$END_MARKER/d" "$HOSTS_FILE"
  else
    sed -i "/$MARKER/,/$END_MARKER/d" "$HOSTS_FILE"
  fi
fi

echo "Adding local domains to hosts file ($HOSTS_FILE)..."

{
  echo ""
  echo "$MARKER"
  echo "$DOMAINS" | while read -r domain; do
    echo "127.0.0.1  $domain"
  done
  echo "$END_MARKER"
} >> "$HOSTS_FILE"

echo "Done. Added domains:"
echo "$DOMAINS" | sed 's/^/  /'

# macOS: DNS 캐시 플러시
if [[ "$OSTYPE" == "darwin"* ]]; then
  echo ""
  echo "Flushing DNS cache..."
  dscacheutil -flushcache
  killall -HUP mDNSResponder 2>/dev/null || true
  echo "DNS cache flushed."
fi
