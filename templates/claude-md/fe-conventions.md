# FE Conventions Template

> 프론트엔드 프로젝트의 CLAUDE.md `${CONVENTIONS_SECTION}`에 삽입되는 코딩 스타일 가이드.
> 프로젝트별로 스택에 맞게 조정합니다.

---

## React + TypeScript + Vite (기본)

```markdown
### FE 코딩 스타일

- 파일명: kebab-case (`use-analysis.ts`, `file-tree.tsx`)
- 컴포넌트: PascalCase export (`FileTree`, `ArtifactViewer`)
- 훅: camelCase export (`useAnalysis`, `useFileTree`)
- useState 최소화 -> ${STATE_LIB} > custom hook > 직접 useState
- Container/Presentational 분리

### FE <-> BE 데이터 연동 패턴

- 항상 BE API와 연동 (TanStack Query + axios 또는 fetch)
- FE에서 BE 데이터가 필요하면 BE API를 동시 구현
- ID 타입: `Long` (BE) <-> `string` (FE) 변환
- enum casing: `UPPER_CASE` (BE) -> FE 어댑터에서 변환
```

## 스택별 변형

### React + MUI
```markdown
- Styling: MUI v7 + Emotion (CSS-in-JS)
- 테마: MUI ThemeProvider 사용, 커스텀 팔레트 `.claude/design-tokens.json` 참조
```

### React + TailwindCSS
```markdown
- Styling: TailwindCSS + cn() 유틸리티
- 디자인 토큰: `tailwind.config.ts`에서 관리
```

### Electron + React
```markdown
- Main/Renderer 프로세스 분리
- IPC 통신: contextBridge + preload 스크립트
- 파일명: main 프로세스 코드는 `src/main/`, renderer는 `src/renderer/`
```

## 플레이스홀더

| 변수 | 설명 | 예시 |
|------|------|------|
| `${STATE_LIB}` | 상태 관리 라이브러리 | `Jotai store`, `Zustand store`, `Redux store` |
