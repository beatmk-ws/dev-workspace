# task-management 애플리케이션용 Vault 정책
# Spring Boot가 접근할 수 있는 시크릿 경로 정의

# KV v2 시크릿 엔진 — 애플리케이션 설정
path "secret/data/task-management/*" {
  capabilities = ["read", "list"]
}

path "secret/metadata/task-management/*" {
  capabilities = ["read", "list"]
}

# PKI — 인증서 발급
path "pki_int/issue/task-management" {
  capabilities = ["create", "update"]
}

path "pki_int/certs" {
  capabilities = ["list"]
}

# Transit — 암호화/복호화 (KMS)
path "transit/encrypt/task-management" {
  capabilities = ["update"]
}

path "transit/decrypt/task-management" {
  capabilities = ["update"]
}
