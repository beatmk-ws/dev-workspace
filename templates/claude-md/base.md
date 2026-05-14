# CLAUDE.md Base Template

> 이 파일은 모든 프로젝트의 CLAUDE.md에 공통으로 포함되는 **기본 구조 템플릿**입니다.
> `${VARIABLE}` 형식의 플레이스홀더는 초기화 시 실제 값으로 치환됩니다.

---

```markdown
# Project: ${SERVICE_NAME} (${REPO_NAME})

## Overview
${DESCRIPTION}

## Context Files
- `.context/context.json` -- 프로젝트 스택, 규칙, 패턴, 디렉토리 구조
- `.context/plan.json` -- 개발 로드맵 및 진행 상황
- `context/references.json` -- 외부 레퍼런스 및 도구
${IF_PRIMARY: - `.context/integrated-context.json` -- 멀티 레포 통합 컨텍스트}

**이 파일들은 항상 최신 상태를 유지해야 합니다.**

## Multi-Repo Architecture

| 프로젝트 | 경로 | 스택 | 역할 |
|---------|------|------|------|
${REPO_TABLE}

## Tech Stack

${TECH_STACK_SECTION}

${WORKFLOW_POLICIES}

${CONVENTIONS_SECTION}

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
| `${WORKFLOW_POLICIES}` | 워크플로우 정책 전체 삽입 | `workflow-policies.md` 내용 (세션, Git, 작업완료, 컨텍스트 규칙) |
| `${CONVENTIONS_SECTION}` | 코딩 스타일 (스택별 삽입) | `fe-conventions.md` 또는 `be-conventions.md` 내용 |
| `${AGENT_DIRECTIVES}` | Agent Directives 전체 삽입 | `agent-directives.md` 내용 (기계적 제약) |
