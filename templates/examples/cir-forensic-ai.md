# 예시: cir-forensic-ai 프로젝트 (실제 적용 사례)

> 이 문서는 `cir-forensic-ai-dashboard` 프로젝트에서 실제로 사용된 `.claude/` 구조를 레퍼런스로 정리한 것입니다.
> 새 프로젝트 초기화 시 참고용으로 활용합니다.

## 프로젝트 구성

| 레포 | 스택 | 역할 |
|------|------|------|
| cir-forensic-ai-dashboard (PRIMARY) | React + MUI + Vite | 포렌식 분석 대시보드 |
| cir-forensic-ai-be | Kotlin + Spring Boot 4.0 | API 서버 + 오케스트레이션 |
| cir-forensic-ai-cdk | AWS CDK (TypeScript) | 인프라 |
| cir-forensic-ai-container | C++20 | 고속 포렌식 분석 엔진 |

## `.claude/` 파일 구성 (Dashboard)

```
.claude/
  settings.json              # curl 명령 auto-allow (BE API 테스트용)
  context.json               # FE 스택, 컨벤션, 디렉토리 구조
  plan.json                  # 6단계 개발 로드맵 (phase-1~6)
  references.json            # 포렌식/DFIR 오픈소스 도구 레퍼런스
  components.json            # 컴포넌트/위젯/페이지 레지스트리 (FE 전용)
  integrated-context.json    # 4개 레포 통합 (API 계약, 인프라 의존성)
  test-cases/                # 테스트 케이스 디렉토리
```

## 특징

- **4개 레포 통합 컨텍스트**: PRIMARY에서 API 계약, 인프라 의존성, 공유 타입을 통합 관리
- **components.json**: FE 전용으로 컴포넌트 레지스트리 관리 (다른 프로젝트에는 불필요할 수 있음)
- **references.json**: 포렌식 도메인 특화 외부 도구/문서 레퍼런스 (도메인별로 내용이 다름)
- **Agent Directives**: CLAUDE.md 하단에 10개 Mechanical Override 포함
- **Git 브랜칭**: main 직접 커밋 금지, feature/* 브랜치에서 작업, --no-ff 머지
