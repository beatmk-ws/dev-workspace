# Shared Local Dev Infrastructure

여러 BE 프로젝트가 공유하는 로컬 Docker 인프라.

## 문제

각 BE 프로젝트가 자체 docker-compose로 동일한 인프라 컨테이너를 중복 실행:
- MariaDB x4 (task-management, manman-market, erabot, backend-template)
- PostgreSQL x2 (forensic-ai, pentest-ai)
- Redis x3 (task-management, pentest-ai, backend-template)
- OpenSearch x2 (erabot, forensic-ai)

## 해결

하나의 공유 인프라에서 Docker Compose profiles로 선택적 기동:

```bash
# DB만
docker compose --profile db up -d

# 특정 프로젝트에 필요한 것만
docker compose --profile segan up -d

# 전부
docker compose --profile all up -d
```

## 구조

```
infra/
  docker-compose.yml          # 메인 (공통 네트워크)
  docker-compose.db.yml       # MariaDB + PostgreSQL
  docker-compose.cache.yml    # Redis
  docker-compose.search.yml   # OpenSearch
  docker-compose.monitor.yml  # Prometheus + Grafana + Loki + Tempo
  .env                        # 환경변수
  init/
    mariadb/                  # DB별 초기화 SQL
    postgres/
  config/
    prometheus/
    grafana/
    loki/
    opensearch/
  scripts/
    start.sh
    status.sh
```

## Status: Phase 2에서 구현 예정

`dev-workspace/context/plan.json`의 `phase-2-shared-infra` 참조.
