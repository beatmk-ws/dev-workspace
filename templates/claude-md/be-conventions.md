# BE Conventions Template

> 백엔드 프로젝트의 CLAUDE.md `${CONVENTIONS_SECTION}`에 삽입되는 코딩 스타일 가이드.
> 프로젝트별로 스택에 맞게 조정합니다.

---

## Kotlin + Spring Boot (기본)

```markdown
### BE 코딩 스타일

- Hexagonal Architecture + CQRS Lite
- CommandService / QueryService 분리
- DTO: `CreateCommand` + `UpdateCommand` + `Info`
- Entity: `AbstractAuditingEntity` 상속 + soft delete
- Controller: `@PreAuthorize("isAuthenticated()")` 필수

### 도메인 모듈 구조

domain/{module}/
  ├── domain/              Entity + Repository Port (interface)
  ├── application/         CommandService + QueryService + dto/
  ├── adapter/
  │   ├── in/web/         REST Controller
  │   └── out/persistence/ JpaRepository (implements Port)
  └── config/             (if needed)

### 응답 포맷

- `CustomResponse<T> { success, message, data, code? }`
- API prefix: `/api/v1`

### 로컬 인프라 연동 (shared-local-infra)

> 이 프로젝트는 자체 DB/Cache 컨테이너를 띄우지 않는다.
> `dev-workspace/infra/`의 공유 인프라를 사용한다.

**접속 정보:**
- DB: `${DB_TYPE}` / Host: `${DB_HOST}` / Port: `${DB_PORT}`
- Database: `${DB_NAME}` / User: `${DB_USER}` / Password: `${DB_PASS}`
${IF_REDIS: - Redis: `redis:6379`}
${IF_OPENSEARCH: - OpenSearch: `opensearch:9200`}

**인프라 기동 방법:**
\`\`\`bash
# dev-workspace/infra/ 디렉토리에서
docker compose --profile ${PROFILE} up -d   # 이 프로젝트에 필요한 서비스만
docker compose --profile db up -d           # DB 전체
docker compose --profile all up -d          # 모든 인프라
\`\`\`

**인프라 레지스트리:** `dev-workspace/infra/registry.json`
- 모든 공유 인프라 서비스의 Single Source of Truth
- 새 DB/서비스가 필요하면 이 파일에 추가 -> init SQL 생성 -> docker-compose 반영

**인프라 변경 시 규칙:**
- `dev-workspace/infra/registry.json` 먼저 수정
- 이 프로젝트의 `application.yml`/`.env` 동기화
- `integrated-context.json`의 `infraDependencies` 업데이트
```

## 스택별 변형

### Python + FastAPI

```markdown
### BE 코딩 스타일

- Clean Architecture (domain / application / infrastructure / presentation)
- Pydantic v2 모델 사용
- async/await 기본, 동기 I/O 금지
- 의존성 주입: `Depends()` 활용
- API prefix: `/api/v1`
```

### Node.js + NestJS

```markdown
### BE 코딩 스타일

- Module/Controller/Service/Repository 패턴
- DTO: class-validator + class-transformer
- API prefix: `/api/v1`
```

## 플레이스홀더

| 변수 | 설명 | 예시 |
|------|------|------|
| `${DB_PORT}` | DB 포트 | `3306` (MariaDB), `5432` (PostgreSQL) |
| `${DB_NAME}` | 데이터베이스명 | `segan` |
| `${DB_USER}` | DB 유저명 | `segan_user` |
| `${PROFILE}` | docker compose profile | `segan`, `db`, `all` |
