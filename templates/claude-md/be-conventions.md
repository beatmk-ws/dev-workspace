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

### 인프라 연동

- DB: `shared-local-infra`의 공유 컨테이너 사용 (port ${DB_PORT})
- Database: `${DB_NAME}` / User: `${DB_USER}`
- 로컬 개발 시 `docker compose --profile ${PROFILE} up -d` 로 인프라 기동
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
