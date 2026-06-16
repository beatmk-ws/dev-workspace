# `templates/claude-config/agents/` — Subagent Templates

Master workspace 의 `.claude/agents/` 에 deploy 될 subagent 정의들의 template.

`/setup --kind=workspace <name>` skill 이 변수 치환 후 deploy.

## Layered Subagent Model

```
Layer 1 (generic roles)  — ~/.claude/agents/ (선택)
  reviewer / planner / checker / orchestrator
  — 우리 워크플로는 /cross-review · /milestone · /release skill 로 cover. 별도 subagent 없어도 OK.

Layer 2 (stack-typed templates, 이 디렉토리)  — templates/claude-config/agents/
  fe-developer.template.md / be-developer.template.md / infra-developer.template.md
  — 변수 슬롯 포함. /setup 이 인스턴스화

Layer 3 (project-instantiated, deployed)  — <workspace>/.claude/agents/
  frontend-dev.md / backend-dev.md / infra-dev.md
  — Layer 2 template 의 인스턴스. description / 키워드 / stack 이 그 프로젝트에 특화됨 (auto-routing 정확도 ↑)
```

## 변수 (placeholders)

`/setup --kind=workspace` 실행 시 사용자 Q&A 로 받아 치환:

| 변수 | 설명 | 예시 |
|---|---|---|
| `${WORKSPACE_NAME}` | master workspace 이름 (suffix `-workspace` 없이) | `cir-cti`, `cir-forensic` |
| `${FE_REPO_NAME}` | FE service repo 이름 | `cir-cti-fe` |
| `${BE_REPO_NAME}` | BE service repo 이름 | `cir-cti-be` |
| `${FE_REPO_PATH}` | FE repo 경로 (workspace 기준 상대) | `../cir-cti-fe` |
| `${BE_REPO_PATH}` | BE repo 경로 | `../cir-cti-be` |
| `${FE_STACK_KEYWORDS}` | FE stack 키워드 (description + trigger) | `React/Vite/TS`, `Vue/Vite/TS` |
| `${BE_STACK_KEYWORDS}` | BE stack 키워드 | `Kotlin/Spring/GraphQL`, `Node/Apollo/TS`, `Python/FastAPI/Strawberry` |
| `${FE_BUILD_VERIFY}` | FE 검증 명령 | `npx tsc --noEmit && npx vite build` |
| `${BE_BUILD_VERIFY}` | BE 검증 명령 | `./gradlew build`, `npm run build && npm test` |
| `${DB_MIGRATION_TOOL}` | DB 마이그레이션 도구 | `Flyway`, `Liquibase`, `Prisma migrate` |
| `${DOMAIN_NAME}` | 프로젝트 도메인 이름 | `CTI`, `Forensic`, `Pentest` |
| `${DOMAIN_KEYWORDS_UI}` | FE auto-route trigger 키워드 | `UI / dashboard / page / component / form / chart` |
| `${DOMAIN_KEYWORDS_API}` | BE auto-route trigger 키워드 | `API / endpoint / GraphQL schema / DB / migration / Spring / Kotlin / STIX schema` |
| `${DOMAIN_ENTITY_HINTS}` | BE 도메인 모델 예시 | `Indicator / Observable / Relationship / IntrusionSet (STIX 2.1)` |
| `${DOMAIN_REFERENCES}` | 외부 reference URL | `https://github.com/OpenCTI-Platform/opencti`, `https://docs.oasis-open.org/cti/stix/v2.1/...` |
| `${EXTRA_NOTES}` | 프로젝트 특화 caveats | `Spring Security RBAC 필수`, `MIT license 호환만 reference` 등 |

## /setup --kind=workspace 의 처리 흐름

```
1. 사용자 Q&A — 위 변수 값 수집 (또는 default + override)
2. 각 template 파일 read → 변수 치환 (sed / envsubst) → <workspace>/.claude/agents/<name>.md 작성
3. Master 의 settings.json 의 additionalDirectories 에 ${FE_REPO_PATH}, ${BE_REPO_PATH} 추가
4. 첫 milestone 파일 (.context/milestones/v0.1.x.json) 에 "agents 셋업 완료" 기록
```

## 추가 / 제거 가이드

- 새 role agent 추가하려면: `<role>.template.md` 신규 + /setup skill 의 deploy list 갱신
- 프로젝트별로 agent 불필요하면 (예: BE 없는 프로젝트): /setup 의 Q&A 가 skip 옵션 제공해야 함
- agent 정의 패턴은 모두 같은 구조 유지: frontmatter (proactive description) + 작업 범위 + Workflow + 주의 + Tools 사용 룰
