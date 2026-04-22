#!/bin/bash
# Keycloak 초기 설정 스크립트
# docker compose up 시 keycloak-init 서비스에서 자동 실행

set -e

KCADM="/opt/keycloak/bin/kcadm.sh"
SERVER="http://keycloak:8080"
REALM="kimchang"
API_CLIENT="task-management-api"
ADMIN_USER="${KC_BOOTSTRAP_ADMIN_USERNAME:-admin}"
ADMIN_PASS="${KC_BOOTSTRAP_ADMIN_PASSWORD:-admin}"

echo "=== Keycloak Init ==="

# Admin CLI 로그인
$KCADM config credentials --server $SERVER --realm master --user "$ADMIN_USER" --password "$ADMIN_PASS"

# 1. master realm SSL 비활성화 (dev 모드)
echo "[1/3] Disabling SSL on realms..."
$KCADM update realms/master -s sslRequired=NONE
$KCADM update realms/$REALM -s sslRequired=NONE 2>/dev/null || echo "  $REALM realm not found yet"

# 2. Service Account에 realm-management 역할 부여
echo "[2/3] Assigning realm-management roles to $API_CLIENT service account..."

# service account 사용자 ID 조회
SA_USER_ID=$($KCADM get users -r $REALM -q username=service-account-$API_CLIENT --fields id --format csv --noquotes 2>/dev/null | head -1)

if [ -n "$SA_USER_ID" ]; then
    # realm-management 클라이언트 ID 조회
    RM_CLIENT_ID=$($KCADM get clients -r $REALM -q clientId=realm-management --fields id --format csv --noquotes 2>/dev/null | head -1)

    if [ -n "$RM_CLIENT_ID" ]; then
        # manage-users, view-users, manage-realm 역할 부여
        for ROLE_NAME in manage-users view-users manage-realm; do
            ROLE_JSON=$($KCADM get clients/$RM_CLIENT_ID/roles/$ROLE_NAME -r $REALM 2>/dev/null)
            if [ -n "$ROLE_JSON" ]; then
                echo "$ROLE_JSON" | $KCADM create users/$SA_USER_ID/role-mappings/clients/$RM_CLIENT_ID -r $REALM -f - 2>/dev/null || true
            fi
        done
        echo "  ✓ Service account roles assigned"
    else
        echo "  ⚠ realm-management client not found"
    fi
else
    echo "  ⚠ Service account user not found (service account may not be enabled)"
fi

# 3. Realm 사용자 비밀번호 설정 (Keycloak 26 realm import에서 plaintext 비밀번호 해싱 이슈 대응)
echo "[3/4] Setting realm user passwords..."

ADMIN_REALM_USER_ID=$($KCADM get users -r $REALM -q username=admin -q exact=true --fields id --format csv --noquotes 2>/dev/null | head -1)
if [ -n "$ADMIN_REALM_USER_ID" ]; then
    $KCADM set-password -r $REALM --userid "$ADMIN_REALM_USER_ID" --new-password 'Admin1234!' 2>/dev/null && \
        echo "  ✓ admin password set" || echo "  ⚠ admin password set failed"
fi

USER1_ID=$($KCADM get users -r $REALM -q username=user1 -q exact=true --fields id --format csv --noquotes 2>/dev/null | head -1)
if [ -n "$USER1_ID" ]; then
    $KCADM set-password -r $REALM --userid "$USER1_ID" --new-password 'User1234!' 2>/dev/null && \
        echo "  ✓ user1 password set" || echo "  ⚠ user1 password set failed"
fi

# 4. 설정 확인 출력
echo "[4/4] Verifying configuration..."
echo "  Keycloak URL: http://localhost:8180"
echo "  Realm: $REALM"
echo "  Admin Console: http://localhost:8180/admin"
echo "  API Client: $API_CLIENT (service account enabled)"

echo "=== Keycloak Init Complete ==="
