# Vault Server Configuration (Production-like)
# NOTE: 현재는 -dev 모드로 실행. 프로덕션 전환 시 이 설정 사용

storage "file" {
  path = "/vault/data"
}

listener "tcp" {
  address     = "0.0.0.0:8200"
  tls_disable = 1  # 프로덕션에서는 TLS 활성화 필수
}

api_addr = "http://0.0.0.0:8200"

ui = true

# PKI CA 관련 max_lease_ttl
max_lease_ttl = "87600h"  # 10년
default_lease_ttl = "8760h"  # 1년
