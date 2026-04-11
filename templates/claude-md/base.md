# CLAUDE.md Base Template

> 이 파일은 모든 프로젝트의 CLAUDE.md에 공통으로 포함되는 **기본 구조 템플릿**입니다.
> `${VARIABLE}` 형식의 플레이스홀더는 초기화 시 실제 값으로 치환됩니다.

---

```markdown
# Project: ${SERVICE_NAME} (${REPO_NAME})

## Overview
${DESCRIPTION}

## Context Files
- `.claude/context.json` -- 프로젝트 스택, 규칙, 패턴, 디렉토리 구조
- `.claude/plan.json` -- 개발 로드맵 및 진행 상황
- `.claude/references.json` -- 외부 레퍼런스 및 도구
${IF_PRIMARY: - `.claude/integrated-context.json` -- 멀티 레포 통합 컨텍스트}

**이 파일들은 항상 최신 상태를 유지해야 합니다.**

## Multi-Repo Architecture

| 프로젝트 | 경로 | 스택 | 역할 |
|---------|------|------|------|
${REPO_TABLE}

## Tech Stack

${TECH_STACK_SECTION}

## Rules

### 새 세션 시작 시 (필수)
> 새 세션이 시작되면 아래 파일들을 먼저 읽고 전체 컨텍스트를 파악한 후 작업을 시작한다.

1. 이 파일 (`CLAUDE.md`)
2. `.claude/context.json`, `.claude/plan.json`
${IF_PRIMARY: 3. `.claude/integrated-context.json` (통합 컨텍스트)}
${CROSS_REPO_READS}

### 최우선 규칙 (Every Task Completion)
1. **레지스트리 업데이트**: 변경사항 발생 시 `.claude/*.json` 즉시 반영
${IF_PRIMARY: 2. **통합 컨텍스트 업데이트**: API/인프라/공유 타입 변경 시 `integrated-context.json` 갱신}
3. **빌드 검증**: 변경된 프로젝트 빌드 확인 (`${BUILD_CMD}`)
4. **커밋**: 각 작업 단위 완료 시 커밋

### 절대 규칙
- 동작하는 코드를 전체 다시 작성하지 않는다. Edit으로 필요한 부분만 수정
- 전면 리팩토링은 사용자가 명시적으로 지시한 경우에만 허용
- 변경은 항상 점진적으로. 한 번에 하나의 관심사만 수정
- 보안 우선: 파라미터 검증 필수, 인젝션 방지

### 컨벤션 자동 업데이트
- 새 컴포넌트/모듈 추가 시 -> `.claude/context.json` 자동 업데이트
- 작업 진행/완료 시 -> `.claude/plan.json` 자동 업데이트
${IF_PRIMARY: - API/인프라 변경 시 -> `.claude/integrated-context.json` 자동 업데이트}
- **사용자에게 물어보지 않고 자동으로 반영**

${CONVENTIONS_SECTION}

### 커밋 컨벤션
- prefix: `feat:`, `fix:`, `refactor:`, `chore:`, `docs:`, `infra:`
- Co-Authored-By trailer 포함
- 각 프로젝트 디렉토리에서 개별 커밋

${GIT_BRANCHING_SECTION}

${AGENT_DIRECTIVES}
```

---

## 플레이스홀더 설명

| 변수 | 설명 | 예시 |
|------|------|------|
| `${SERVICE_NAME}` | 서비스명 | `segan` |
| `${REPO_NAME}` | 레포명 | `segan-fe` |
| `${DESCRIPTION}` | 서비스 설명 | `뮤지컬/연극 관람 기록 소셜 플랫폼` |
| `${IF_PRIMARY: ...}` | PRIMARY_REPO에서만 포함 | 통합 컨텍스트 관련 항목 |
| `${REPO_TABLE}` | 멀티 레포 테이블 | `\| **FE** \| path \| React \| 대시보드 \|` |
| `${TECH_STACK_SECTION}` | 스택별 컨벤션 (fe/be/infra) | 아래 참조 |
| `${BUILD_CMD}` | 빌드 검증 명령어 | `npx vite build` |
| `${CONVENTIONS_SECTION}` | 코딩 스타일 (스택별 삽입) | `fe-conventions.md` 또는 `be-conventions.md` 내용 |
| `${GIT_BRANCHING_SECTION}` | Git 브랜칭 전략 (선택) | main 보호 + feature branch 전략 |
| `${CROSS_REPO_READS}` | 다른 레포의 CLAUDE.md 경로 | `N. \`path/CLAUDE.md\`` |
| `${AGENT_DIRECTIVES}` | Agent Directives 전체 삽입 | `agent-directives.md` 내용 |
