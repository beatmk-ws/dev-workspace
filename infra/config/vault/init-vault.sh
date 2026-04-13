#!/bin/bash
# =============================================================
# Vault 초기 설정 스크립트 — Spring Boot 연동용 Secret + PKI + Transit
# docker compose up 시 vault-init 서비스에서 자동 실행
# =============================================================

set -euo pipefail

VAULT_ADDR="${VAULT_ADDR:-http://vault:8200}"
VAULT_TOKEN="${VAULT_TOKEN:-dev-root-token}"
DOMAIN="${DOMAIN:-kimchang.local}"

export VAULT_ADDR VAULT_TOKEN

echo "=== Vault 초기 설정 시작 ==="
echo "VAULT_ADDR: $VAULT_ADDR"

# Vault 준비 대기
echo "Vault 준비 대기 중..."
until vault status >/dev/null 2>&1; do
  sleep 1
done
echo "Vault 준비 완료"

# 1. KV v2 시크릿 엔진 활성화
echo ""
echo "--- [1/5] KV v2 시크릿 엔진 ---"
vault secrets enable -path=secret -version=2 kv 2>/dev/null || echo "KV v2 이미 활성화됨"

# Spring Boot 프로퍼티 이름으로 시크릿 저장 (spring.config.import: vault://secret/task-management)
vault kv put secret/task-management \
  spring.datasource.url="jdbc:mariadb://127.0.0.1:3306/task_management" \
  spring.datasource.username="taskman" \
  spring.datasource.password="taskman_dev" \
  spring.data.redis.host="localhost" \
  spring.data.redis.port="6379" \
  jwt.secret="your-256-bit-secret-key-for-jwt-signing-must-be-at-least-32-chars" \
  jwt.access-token-expiration="3600" \
  jwt.refresh-token-expiration="604800" \
  app.admin.email="admin@localhost" \
  app.admin.password="Admin1234!" \
  app.admin.name="Administrator"

echo "✓ Spring Boot 시크릿 저장 완료"

# 2. Transit 엔진 (KMS — 암호화/복호화)
echo ""
echo "--- [2/5] Transit 엔진 (KMS) ---"
vault secrets enable transit 2>/dev/null || echo "Transit 이미 활성화됨"

vault write -f transit/keys/task-management \
  type=aes256-gcm96 2>/dev/null || echo "Transit 키 이미 존재"

echo "✓ Transit KMS 키 생성 완료"

# 3. Root CA (PKI)
echo ""
echo "--- [3/5] Root CA ---"
vault secrets enable -path=pki pki 2>/dev/null || echo "PKI Root 이미 활성화됨"
vault secrets tune -max-lease-ttl=87600h pki 2>/dev/null

vault write -field=certificate pki/root/generate/internal \
  common_name="$DOMAIN Root CA" \
  issuer_name="root-ca" \
  ttl=87600h > /tmp/root-ca.crt 2>/dev/null || echo "Root CA 이미 존재"

vault write pki/config/urls \
  issuing_certificates="$VAULT_ADDR/v1/pki/ca" \
  crl_distribution_points="$VAULT_ADDR/v1/pki/crl" 2>/dev/null

echo "✓ Root CA 생성 완료"

# 4. Intermediate CA (PKI)
echo ""
echo "--- [4/5] Intermediate CA ---"
vault secrets enable -path=pki_int pki 2>/dev/null || echo "PKI Intermediate 이미 활성화됨"
vault secrets tune -max-lease-ttl=43800h pki_int 2>/dev/null

vault write -field=csr pki_int/intermediate/generate/internal \
  common_name="$DOMAIN Intermediate CA" \
  issuer_name="intermediate-ca" > /tmp/pki_int.csr 2>/dev/null

vault write -field=certificate pki/root/sign-intermediate \
  csr=@/tmp/pki_int.csr \
  format=pem_bundle \
  ttl=43800h > /tmp/intermediate.cert.pem 2>/dev/null

vault write pki_int/intermediate/set-signed \
  certificate=@/tmp/intermediate.cert.pem 2>/dev/null

vault write pki_int/roles/task-management \
  allowed_domains="$DOMAIN,localhost" \
  allow_subdomains=true \
  allow_localhost=true \
  max_ttl=8760h 2>/dev/null

echo "✓ Intermediate CA + 인증서 Role 생성 완료"

# 5. 정책 + AppRole
echo ""
echo "--- [5/5] 정책 + AppRole ---"
vault policy write task-management /vault/policies/task-management.hcl 2>/dev/null

vault auth enable approle 2>/dev/null || echo "AppRole 이미 활성화됨"

vault write auth/approle/role/task-management \
  token_policies="task-management" \
  token_ttl=1h \
  token_max_ttl=4h 2>/dev/null

echo "✓ 정책 + AppRole 생성 완료"

echo ""
echo "=== Vault 초기 설정 완료 ==="
echo ""
echo "시크릿 조회 테스트:"
echo "  vault kv get secret/task-management"
echo ""
echo "KMS 암호화 테스트:"
echo "  vault write transit/encrypt/task-management plaintext=\$(echo 'hello' | base64)"
