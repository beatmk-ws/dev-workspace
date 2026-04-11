# FE Conventions Template

> 프론트엔드 프로젝트의 CLAUDE.md `${CONVENTIONS_SECTION}`에 삽입되는 코딩 스타일 가이드.
> 프로젝트별로 스택에 맞게 조정합니다.

---

## 디자인 시스템 소스: FSDP

> **모든 FE 프로젝트의 컴포넌트, 테마, 프로바이더, 레이아웃은
> `frontend-storybook-design-pattern` (FSDP) 프로젝트에서 가져온다.**
>
> **상세 변환 가이드**: `dev-workspace/templates/examples/fsdp-to-widget-pattern.md`
> — FSDP → Widget 대시보드 변환의 구체적인 구조 매핑, 코드 패턴, 체크리스트 포함

FSDP 경로: `c:/Users/pc773/Documents/dev/personal/frontend-storybook-design-pattern`

FSDP가 제공하는 것:
- **MUI v6 컴포넌트**: 40+ UI 컴포넌트 (data-display, inputs, feedback, navigation, layout 등)
- **테마 시스템**: CSS Variables 모드, light/dark, 6가지 primary color preset, LTR/RTL
- **프로바이더 스택**: ThemeProvider -> I18nProvider -> AuthProvider -> RbacProvider -> QueryProvider -> Router
- **레이아웃**: DashboardLayout (sidebar + header + main), collapsible sidebar
- **프로젝트 템플릿**: 6종 (app-starter, admin-dashboard, user-app, auth-service, responsive-web, multi-tenant)
- **상태 관리**: Zustand store (UI state: sidebar, snackbar, modal, dialog)

### 새 FE 프로젝트 초기화 시

1. **FSDP 템플릿 선택**: 프로젝트 성격에 맞는 템플릿을 `templates/` 에서 선택
   - 대시보드: `admin-dashboard` (RBAC, i18n, CRUD, DataGrid, charts)
   - 모바일/사용자앱: `user-app` (BottomNav, responsive, social auth)
   - SaaS: `multi-tenant` (tenant context, plan gating, billing)
   - 최소 시작: `app-starter` (routing, theme, basic dashboard)
2. **테마 커스터마이징**: `src/theme/`에서 color palette, typography, component overrides 조정
3. **공유 컴포넌트**: FSDP의 `src/components/`에서 필요한 컴포넌트를 복사 또는 참조
4. **위젯 구조로 페이지 구성**: 아래 Widget 패턴 참조

---

## Widget 기반 대시보드 패턴

> cir-forensic-ai-dashboard에서 검증된 패턴.
> FSDP의 컴포넌트/테마를 기반으로 **위젯 단위**로 대시보드 페이지를 구성한다.

### 구조

```
src/
  sections/                        # 위젯 컴포넌트 (페이지별 그룹)
    ${domain}/
      ${domain}-widget-summary.tsx  # 요약 카드 위젯
      ${domain}-widget-chart.tsx    # 차트 위젯
      ${domain}-widget-table.tsx    # 테이블 위젯
      ${domain}-widget-list.tsx     # 리스트 위젯
      ...

  pages/
    ${domain}/
      index.tsx                    # 페이지 = 위젯들의 Grid 조합

  components/                      # FSDP에서 가져온 공유 UI 컴포넌트
  layouts/                         # FSDP에서 가져온 레이아웃
  theme/                           # FSDP에서 가져온 테마 (커스텀 오버라이드)
```

### Widget 컴포넌트 규칙

- **자기 완결적**: 하나의 위젯은 title, data, chart/table을 모두 포함
- **Props 기반**: 데이터는 props로 주입, 위젯 내부에서 API 호출하지 않음
- **Card 래핑**: 모든 위젯은 MUI Card로 감싸서 일관된 elevation/radius 유지
- **반응형**: Grid 시스템으로 배치, xs/sm/md breakpoint 대응

```tsx
// 위젯 컴포넌트 예시
interface WidgetSummaryProps {
  title: string;
  total: number;
  percent: number;
  icon: ReactNode;
  color?: string;
  chart?: { series: number[] };
}

export function DomainWidgetSummary({ title, total, percent, icon, color, chart }: WidgetSummaryProps) {
  return (
    <Card>
      {/* icon + title + total + trending + mini chart */}
    </Card>
  );
}
```

### 페이지 = 위젯 Grid 조합

```tsx
// pages/${domain}/index.tsx
export default function DomainOverviewPage() {
  const { data } = useQuery(...);  // TanStack Query로 데이터 fetch

  return (
    <Grid container spacing={3}>
      <Grid xs={12} sm={6} md={3}>
        <DomainWidgetSummary title="총 건수" total={data.total} ... />
      </Grid>
      <Grid xs={12} md={6}>
        <DomainWidgetChart title="추이" chart={data.trend} ... />
      </Grid>
      <Grid xs={12}>
        <DomainWidgetTable title="상세" rows={data.items} ... />
      </Grid>
    </Grid>
  );
}
```

---

## React + TypeScript + Vite (기본 코딩 스타일)

```markdown
### FE 코딩 스타일

- 파일명: kebab-case (`use-analysis.ts`, `file-tree.tsx`)
- 컴포넌트: PascalCase export (`FileTree`, `ArtifactViewer`)
- 훅: camelCase export (`useAnalysis`, `useFileTree`)
- useState 최소화 -> ${STATE_LIB} > custom hook > 직접 useState
- Container/Presentational 분리

### MUI 스타일링 규칙 (FSDP 기준)

- `theme.vars.palette` 사용 (CSS Variables 모드)
- 하드코딩 컬러 금지 (`#FFFFFF` X, `background.paper` O)
- `sx` prop으로 인라인 스타일, 복잡하면 `styled()` 또는 Emotion
- `forwardRef` 컴포넌트에는 반드시 `displayName` 설정
- `slots` / `slotProps` 패턴으로 컴포넌트 커스터마이징

### 프로바이더 스택 순서

App.tsx에서 아래 순서로 Provider를 중첩:
1. ThemeProvider (테마 + CSS Variables)
2. I18nProvider (다국어, 필요 시)
3. AuthProvider (인증 컨텍스트)
4. RbacProvider (역할 기반 접근 제어, 필요 시)
5. QueryProvider (TanStack Query)
6. RouterProvider (React Router v7)

### FE <-> BE 데이터 연동 패턴

- 항상 BE API와 연동 (TanStack Query + axios 또는 fetch)
- FE에서 BE 데이터가 필요하면 BE API를 동시 구현
- ID 타입: `Long` (BE) <-> `string` (FE) 변환
- enum casing: `UPPER_CASE` (BE) -> FE 어댑터에서 변환
- 위젯에서 직접 API 호출하지 않음 -> 페이지에서 fetch, 위젯에 props로 전달
```

---

## 스택별 변형

### React + MUI (기본, FSDP 기반)
```markdown
- Styling: MUI v6 + Emotion (CSS-in-JS) + CSS Variables 모드
- 테마: FSDP의 create-theme.ts 기반, 프로젝트별 palette override
- 컴포넌트: FSDP src/components/ 에서 필요한 것 복사/참조
- 레이아웃: FSDP의 DashboardLayout (sidebar + header + main)
```

### React + TailwindCSS (FSDP 미사용)
```markdown
- Styling: TailwindCSS + cn() 유틸리티
- 디자인 토큰: `tailwind.config.ts`에서 관리
- 위젯 패턴은 동일하게 적용 가능 (Card 대신 Tailwind 컨테이너)
```

### Electron + React
```markdown
- Main/Renderer 프로세스 분리
- IPC 통신: contextBridge + preload 스크립트
- Renderer에서 FSDP 테마/컴포넌트 사용 가능
- 파일명: main 프로세스 코드는 `src/main/`, renderer는 `src/renderer/`
```

---

## 플레이스홀더

| 변수 | 설명 | 예시 |
|------|------|------|
| `${STATE_LIB}` | 상태 관리 라이브러리 | `Jotai store`, `Zustand store`, `Redux store` |
| `${FSDP_TEMPLATE}` | 사용할 FSDP 템플릿 | `admin-dashboard`, `app-starter`, `multi-tenant` |
