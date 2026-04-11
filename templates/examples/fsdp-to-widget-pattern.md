# FSDP → Widget Dashboard 변환 가이드

> 이 문서는 `frontend-storybook-design-pattern` (FSDP)의 디자인 시스템을
> 실제 대시보드 프로젝트에 적용할 때의 **구체적인 변환 패턴**을 정의합니다.
> `cir-forensic-ai-dashboard`에서 검증된 패턴을 기준으로 작성되었습니다.

---

## 1. 구조 변환 매핑

### FSDP 원본 → 새 FE 프로젝트 구조

```
FSDP (원본)                          새 FE 프로젝트
─────────────────────────────        ─────────────────────────────
src/components/ (50+개)         →    src/shared/ui/ (필요한 것만 선별 복사)
src/sections/ (데모)            →    src/widgets/ (도메인별 위젯)
src/theme/ (Settings-aware)     →    src/shared/theme/ (단순화)
src/layouts/                    →    src/shared/layouts/
src/stores/ (Zustand)           →    (위젯 로컬 state로 대체, 필요 시 도입)
templates/{선택}/src/routes/    →    src/app/routes/
templates/{선택}/src/auth/      →    src/auth/
```

### 선별 복사하는 FSDP 컴포넌트 (공통 필수)

| 컴포넌트 | FSDP 경로 | 복사 경로 | 용도 |
|---------|----------|----------|------|
| Iconify | `src/components/iconify/` | `src/shared/ui/iconify/` | 아이콘 |
| CustomBreadcrumbs | `src/components/custom-breadcrumbs/` | `src/shared/ui/custom-breadcrumbs/` | 네비게이션 |
| Label | `src/components/label/` | `src/shared/ui/label/` | 상태 뱃지 |
| Chart | `src/components/chart/` | `src/shared/ui/chart/` | 차트 |
| Scrollbar | `src/components/scrollbar/` | `src/shared/ui/scrollbar/` | 스크롤바 |
| LoadingScreen | `src/components/loading-screen/` | `src/shared/ui/loading-screen/` | 로딩 |
| Snackbar | `src/components/snackbar/` | `src/shared/ui/snackbar/` | 알림 |

프로젝트에 따라 추가 복사:
- DataGrid → 테이블 중심 대시보드
- HookForm → 폼 입력이 많은 경우
- Upload → 파일 업로드 기능
- Editor → 리치 텍스트 필요 시

**나머지 40+개 컴포넌트는 복사하지 않는다** — 도메인 위젯에서 직접 구현하거나 필요할 때 추가.

---

## 2. 테마 단순화 패턴

### FSDP 테마 (복잡, Settings-aware)

```tsx
// FSDP: src/theme/create-theme.ts
export function createTheme({ settingsState, themeOverrides }: CreateThemeProps) {
  // Settings 컨텍스트에서 mode, direction, contrast, fontSize 읽음
  // CSS Variables 모드 사용
  // RTL 지원
}

// FSDP: src/theme/theme-provider.tsx
const settings = useSettingsContext();  // ← Runtime 설정 의존
const theme = createTheme({ settingsState: settings.state });
```

### 새 프로젝트 테마 (단순화)

```tsx
// 새 프로젝트: src/shared/theme/create-theme.ts
const mode = themeConfig.defaultMode === 'dark' ? 'dark' : 'light';

export const baseTheme: MuiThemeOptions = {
  palette: { mode, ...palette(mode) },  // 정적 palette
  components,                            // FSDP의 component overrides 그대로 사용
  typography,                            // FSDP의 typography 그대로 사용
};

export function createTheme({ themeOverrides = {} } = {}): Theme {
  return createMuiTheme(baseTheme, themeOverrides);  // Settings 없음
}

// 새 프로젝트: src/shared/theme/theme-provider.tsx
export function ThemeProvider({ themeOverrides, children }: ThemeProviderProps) {
  const theme = createTheme({ themeOverrides });
  return (
    <MuiThemeProvider theme={theme}>
      <CssBaseline />
      {children}
    </MuiThemeProvider>
  );
}
```

### 제거하는 것

- ❌ `useSettingsContext()` — 런타임 테마 전환 UI 불필요
- ❌ CSS Variables 모드 (`cssVariables` 옵션) — 단순 palette 사용
- ❌ RTL 방향 지원 — 한국어 프로젝트에서 불필요
- ❌ Settings 페이지/패널 — 개발자가 코드에서 모드 지정

### 유지하는 것

- ✅ palette (light/dark 둘 다 정의, 코드에서 선택)
- ✅ typography (Inter, 크기/무게 체계)
- ✅ shadows, custom-shadows
- ✅ component overrides (Button, Card, TextField 등 MUI 커스터마이징)

---

## 3. Provider 스택 단순화

### FSDP (6층)

```tsx
<ThemeProvider>        // 테마 + CSS Variables
  <I18nProvider>       // 다국어
    <AuthProvider>     // 인증
      <RbacProvider>   // 역할 기반 접근 제어
        <QueryProvider> // React Query
          <RouterProvider />
        </QueryProvider>
      </RbacProvider>
    </AuthProvider>
  </I18nProvider>
</ThemeProvider>
```

### 새 프로젝트 (필요한 것만)

```tsx
// 최소 구성 (2층)
<AuthProvider>
  <ThemeProvider>
    <Snackbar />
    <RouterProvider />
  </ThemeProvider>
</AuthProvider>

// 필요에 따라 추가:
// + <I18nProvider>     — 다국어 지원 필요 시
// + <RbacProvider>     — 역할 기반 접근 제어 필요 시
// + <QueryProvider>    — TanStack Query 도입 시
```

---

## 4. Widget 패턴 상세

### Widget = 자기 완결적 페이지 단위 컴포넌트

FSDP의 `sections/`은 데모용이지만, 실제 프로젝트에서는 **Widget**이 핵심 단위가 된다.

```
src/widgets/
  ${domain}/
    index.tsx          # Widget 컴포넌트 (단일 파일, 모든 로직 포함)
```

### Widget 내부 구조

```tsx
// src/widgets/${domain}/index.tsx

// 1. 타입 정의 (또는 shared/types에서 import)
interface WidgetState { ... }

// 2. Widget 컴포넌트
export function ${Domain}View() {
  // 2-1. 로컬 상태
  const [data, setData] = useState<Type[]>([]);
  const [loading, setLoading] = useState(true);

  // 2-2. 데이터 로딩 (API 직접 호출)
  const loadData = useCallback(async () => {
    try {
      const res = await domainApi.list();
      setData(res.data.data?.content ?? []);
    } catch {
      // 에러 처리
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => { loadData(); }, [loadData]);

  // 2-3. 이벤트 핸들러 (CRUD 등)
  const handleCreate = async () => { ... };
  const handleDelete = async (id: number) => { ... };

  // 2-4. 렌더링
  return (
    <Box sx={{ p: { xs: 2, md: 5 } }}>
      <CustomBreadcrumbs heading="..." action={<Button>...</Button>} />

      {/* 위젯 콘텐츠: Card + Grid 조합 */}
      <Grid container spacing={3}>
        <Grid xs={12} md={8}>
          <Card>...</Card>
        </Grid>
        <Grid xs={12} md={4}>
          <Card>...</Card>
        </Grid>
      </Grid>
    </Box>
  );
}
```

### Widget의 특징

1. **단일 파일**: 한 위젯 = 한 index.tsx (500 LOC 이하 유지)
2. **자체 데이터 관리**: API 호출 + 로컬 state (TanStack Query 도입 시 useQuery로 대체)
3. **자체 이벤트 처리**: CRUD, 필터, 정렬 등 모든 인터랙션 포함
4. **MUI Card 기반**: Grid + Card 조합으로 일관된 레이아웃
5. **공유 UI 참조**: `shared/ui/`의 Iconify, Breadcrumbs, Chart 등만 import

### 위젯이 500 LOC를 넘길 때

내부 컴포넌트로 분할:

```
src/widgets/${domain}/
  index.tsx                    # 메인 Widget (데이터 + 레이아웃)
  ${domain}-summary-card.tsx   # 하위 카드 컴포넌트
  ${domain}-detail-table.tsx   # 하위 테이블 컴포넌트
  types.ts                     # 위젯 전용 타입
```

---

## 5. Page = 초경량 라우팅 셸

```tsx
// src/pages/dashboard/${domain}/index.tsx

import { Helmet } from 'react-helmet-async';
import { ${Domain}View } from 'src/widgets/${domain}';

export default function ${Domain}Page() {
  return (
    <>
      <Helmet>
        <title>${Domain} | ${SERVICE_NAME}</title>
      </Helmet>
      <${Domain}View />
    </>
  );
}
```

**규칙:**
- 페이지에는 로직 없음 (Helmet + Widget 1개)
- URL 파라미터가 필요하면 페이지에서 추출하여 Widget에 props로 전달
- 페이지 내에 2개 이상의 Widget을 넣지 않음 (복합 뷰가 필요하면 Widget 내부에서 조합)

---

## 6. API 레이어

FSDP에는 API 레이어가 없으므로 새로 생성:

```
src/shared/lib/
  api/
    client.ts           # axios 인스턴스 (baseURL, interceptors)
    ${domain}.ts         # 도메인별 API 함수
  hooks/                # 공통 훅 (필요 시)
```

```tsx
// src/shared/lib/api/client.ts
import axios from 'axios';

export const apiClient = axios.create({
  baseURL: import.meta.env.VITE_API_URL || 'http://localhost:8080',
});

// JWT interceptor
apiClient.interceptors.request.use((config) => {
  const token = localStorage.getItem('accessToken');
  if (token) config.headers.Authorization = `Bearer ${token}`;
  return config;
});
```

```tsx
// src/shared/lib/api/${domain}.ts
import { apiClient } from './client';

export const ${domain}Api = {
  list: (params?) => apiClient.get('/api/v1/${domain}', { params }),
  get: (id: number) => apiClient.get(`/api/v1/${domain}/${id}`),
  create: (data) => apiClient.post('/api/v1/${domain}', data),
  update: (id: number, data) => apiClient.patch(`/api/v1/${domain}/${id}`, data),
  delete: (id: number) => apiClient.delete(`/api/v1/${domain}/${id}`),
};
```

---

## 7. 라우트 구성

```tsx
// src/app/routes/config/dashboard.tsx

export const dashboardRoutes = [
  {
    path: 'dashboard',
    element: (
      <DashboardLayout>
        <Suspense fallback={<LoadingScreen />}>
          <Outlet />
        </Suspense>
      </DashboardLayout>
    ),
    children: [
      { element: <OverviewPage />, index: true },
      { path: 'overview', element: <OverviewPage /> },
      {
        path: '${domain}',
        children: [
          { element: <${Domain}ListPage />, index: true },
          { path: ':id', element: <${Domain}DetailPage /> },
        ],
      },
      // ... 도메인별 중첩 라우트
    ],
  },
];
```

---

## 8. 초기화 시 변환 체크리스트

새 FE 프로젝트를 FSDP 기반 Widget 패턴으로 초기화할 때:

- [ ] FSDP 템플릿 선택 (admin-dashboard 등)
- [ ] `src/shared/ui/` 에 필수 컴포넌트 복사 (Iconify, Breadcrumbs, Chart, Label, Scrollbar, LoadingScreen, Snackbar)
- [ ] `src/shared/theme/` 에 테마 복사 + 단순화 (Settings 제거, palette만 유지)
- [ ] `src/shared/layouts/` 에 DashboardLayout 복사
- [ ] Provider 스택 결정 (최소: Auth + Theme)
- [ ] `src/app/routes/` 라우트 구성
- [ ] `src/auth/` 인증 레이어 복사
- [ ] `src/shared/lib/api/client.ts` API 클라이언트 생성
- [ ] `src/widgets/` 디렉토리 생성
- [ ] `src/pages/dashboard/` 페이지 셸 생성
- [ ] 첫 번째 Widget 작성 (overview-dashboard)
