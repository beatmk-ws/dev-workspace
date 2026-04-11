# Workflow Policies Template

> 이 파일은 CLAUDE.md에 포함될 **워크플로우 정책** 섹션의 마스터 템플릿입니다.
> Agent Directives (기계적 제약)와 별개로, 작업 흐름/프로세스에 대한 규칙을 정의합니다.
> 프로젝트 특성에 따라 일부 항목을 조정할 수 있습니다.

---

## Session Lifecycle (세션 생명주기)

### 세션 시작 시 (필수 — 작업 전에 반드시 실행)

새 세션이 시작되면, 코드를 한 줄이라도 작성하기 전에 아래를 순서대로 수행한다:

1. **컨텍스트 로딩**: `CLAUDE.md` -> `.claude/context.json` -> `.claude/plan.json` 읽기
${IF_PRIMARY}
2. **통합 컨텍스트 로딩**: `.claude/integrated-context.json` 읽기
3. **크로스 레포 컨텍스트**: 각 연관 레포의 `CLAUDE.md` 읽기
${END_IF_PRIMARY}
4. **현재 상태 파악**: `git status`, `git log --oneline -5`로 마지막 작업 상태 확인
5. **plan.json 확인**: 현재 진행 중인 phase와 task 파악
6. **사용자에게 현재 상태 브리핑**: "현재 phase-X의 Y 작업이 진행 중입니다. 이어서 할까요?" 형태로 요약

### Context Compact 발생 시

자동 컨텍스트 압축이 발생하면:
1. 작업 중이던 파일을 **re-read** (편집 전 반드시)
2. `.claude/*.json` 파일들이 최신 상태인지 확인
3. 현재 진행 중인 task의 상태를 재확인

---

## Git Workflow (Git 작업 규칙)

### 브랜칭 전략

> **main 브랜치는 배포 브랜치다. 직접 커밋 절대 금지.**

- **main**: 릴리즈 전용. 사용자가 릴리즈 시점을 결정하면 그때만 머지.
- **feature/{phase}-{description}**: 모든 개발은 feature 브랜치에서 수행.
- 멀티 레포인 경우, **모든 레포에서 동일한 브랜치 이름** 사용.

```bash
# 새 phase 시작 시
git checkout -b feature/phase-1-foundation

# 릴리즈 시 (사용자가 명시적으로 지시한 경우에만)
git checkout main
git merge --no-ff feature/phase-1-foundation
git tag v0.1.0
git push origin main --tags
```

### 커밋 정책

**매 작업 단위(task) 완료 시 즉시 커밋 + 푸시한다.**

```
feat: 새 기능 추가
fix: 버그 수정
refactor: 리팩토링 (동작 변경 없음)
chore: 빌드, 설정, 의존성 등
docs: 문서 변경
infra: 인프라/Docker/CI 변경
```

규칙:
- 하나의 커밋에 하나의 관심사만 포함
- Co-Authored-By trailer 포함
- **커밋 후 반드시 push** (로컬에만 남기지 않음)
- 멀티 레포 작업 시 **각 레포에서 개별 커밋 + 개별 푸시**

### 릴리즈 정책

릴리즈는 **사용자가 명시적으로 지시**한 경우에만 수행한다.

1. 사용자가 "릴리즈해줘" 또는 "main에 머지해줘"라고 지시
2. 현재 feature 브랜치의 모든 변경사항이 커밋 + 푸시 완료인지 확인
3. 빌드 검증 통과 확인
4. `git merge --no-ff` 로 main에 머지 (fast-forward 금지)
5. 시맨틱 버전 태그 부여 (`v{major}.{minor}.{patch}`)
6. `plan.json`의 해당 phase를 `"status": "completed"` + `"releaseTag": "vX.Y.Z"`로 업데이트
7. main에 푸시 + 태그 푸시

**절대 금지:**
- 진행 중인 작업을 main에 직접 푸시
- main에서 직접 커밋 생성
- fast-forward 머지 (반드시 `--no-ff`)
- 사용자 지시 없이 릴리즈/머지 수행

---

## Task Completion (작업 완료 규칙)

### 매 작업(task) 완료 시 반드시 수행하는 체크리스트

```
1. 빌드 검증         ${BUILD_CMD}
2. 타입 체크         ${TYPE_CHECK_CMD}
3. 린트 체크         ${LINT_CMD}
4. 컨텍스트 업데이트  .claude/context.json (구조 변경 시)
5. 플랜 업데이트     .claude/plan.json (task 상태 변경)
6. 통합 컨텍스트     .claude/integrated-context.json (API/인프라 변경 시, PRIMARY만)
7. 커밋 + 푸시       git add -> git commit -> git push
8. git status 확인   unstaged/untracked 파일이 없는 상태 확인
```

### 작업 완료로 간주하지 않는 경우

아래 상황에서는 절대 "완료"로 보고하지 않는다:
- 빌드가 실패하는 상태
- 타입 에러가 남아있는 상태
- `.claude/*.json`이 변경사항을 반영하지 않은 상태
- 커밋/푸시가 완료되지 않은 상태

---

## Code Change Policy (코드 변경 정책)

### 절대 규칙

1. **동작하는 코드를 전체 다시 작성하지 않는다.** Edit 도구로 필요한 부분만 수정. Write는 신규 파일 생성 시에만 사용.
2. **전면 리팩토링은 사용자가 명시적으로 지시한 경우에만** 허용.
3. **변경은 항상 점진적으로.** 한 번에 하나의 관심사만 수정.
4. **보안 우선**: 파라미터 검증 필수, 인젝션 방지, OWASP Top 10 준수.

### Step 0: Dead Code 정리

300 LOC 이상의 파일을 구조적으로 변경하기 전에, 먼저:
1. 사용하지 않는 import 제거
2. 사용하지 않는 export 제거
3. dead props 제거
4. 디버그 로그 제거
5. **이 정리를 별도 커밋으로 분리** (본 작업과 섞지 않음)

### Phased Execution

멀티 파일 변경은 단계별로 실행:
1. Phase당 **최대 5 파일**
2. Phase 완료 후 빌드 검증
3. 사용자 승인 후 다음 Phase 진행

---

## Context File Maintenance (컨텍스트 파일 유지보수)

### 자동 업데이트 규칙 (사용자에게 물어보지 않고 실행)

| 이벤트 | 업데이트 대상 |
|--------|-------------|
| 새 컴포넌트/모듈/페이지 추가 | `context.json` (directoryStructure) |
| 새 훅/서비스/유틸리티 추가 | `context.json` (directoryStructure) |
| task 시작/완료 | `plan.json` (task status) |
| phase 완료 | `plan.json` (phase status + summary) |
| API 엔드포인트 추가/변경 | `integrated-context.json` (apiContracts) |
| 공유 타입 변경 | `integrated-context.json` (sharedTypes) |
| 인프라 의존성 변경 | `integrated-context.json` (infraDependencies) |

### 크로스 프로젝트 변경 시

- **FE + BE 동시 수정**: 양쪽 빌드 검증 + 개별 커밋 + `integrated-context.json` 업데이트
- **BE + Infra 동시 수정**: 인프라 변경이 BE 설정에 영향 -> 양쪽 반영
- **새 API 엔드포인트**: BE Controller -> FE API hooks -> `integrated-context.json` apiContracts
- **DB 스키마 변경**: BE migration -> `shared-local-infra` init 스크립트 동기화 확인

---

## 프로젝트 유형별 검증 명령어 매핑

> `${BUILD_CMD}`, `${TYPE_CHECK_CMD}`, `${LINT_CMD}` 플레이스홀더를 아래 표로 치환합니다.

| 스택 | BUILD_CMD | TYPE_CHECK_CMD | LINT_CMD |
|------|-----------|---------------|----------|
| React + TS + Vite | `npx vite build` | `npx tsc --noEmit` | `npx eslint . --quiet` |
| Kotlin + Spring | `./gradlew build` | `./gradlew compileKotlin` | `./gradlew ktlintCheck` |
| C++ + CMake | `cmake --build build` | (빌드에 포함) | `cppcheck --enable=all src/` |
| CDK (TypeScript) | `npx cdk synth --quiet` | `npx tsc --noEmit` | `npx eslint . --quiet` |
| Electron + React | `npx vite build` | `npx tsc --noEmit` | `npx eslint . --quiet` |
| Python + FastAPI | `python -m pytest` | `mypy .` or `pyright` | `ruff check .` |
| Node.js + NestJS | `npm run build` | `npx tsc --noEmit` | `npx eslint . --quiet` |
