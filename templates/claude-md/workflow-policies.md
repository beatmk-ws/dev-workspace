# Workflow Policies Template

> 이 파일은 CLAUDE.md에 포함될 **워크플로우 정책** 섹션의 마스터 템플릿입니다.
> Agent Directives (기계적 제약)와 별개로, 작업 흐름/프로세스에 대한 규칙을 정의합니다.
> 프로젝트 특성에 따라 일부 항목을 조정할 수 있습니다.

---

## Session Lifecycle (세션 생명주기)

### 세션 시작 시 (필수 — 작업 전에 반드시 실행)

새 세션이 시작되면, 코드를 한 줄이라도 작성하기 전에 아래를 순서대로 수행한다.

**Source 의 역할 분담**:
- `CLAUDE.md` / memory = 컨벤션 / 룰 (영구)
- `.context/plan.json` = manifest (currentSeries, milestones, refs to memory) — 현재 어디 있는지
- `git log` = 발자국 (방금 무엇을 지나왔는지)
- **GitHub Issues (open) = 할 일 list (앞으로 무엇을 작업해야 하는지)**
- **GitHub Milestones = 시리즈/release 단위 그루핑**

순서:

1. **컨벤션 로딩**: `CLAUDE.md` -> `memory/feedback-*.md` (시리즈 정체성 / branching / issue-driven) 읽기
2. **Manifest 로딩**: `.context/plan.json` (manifest only, 어느 시리즈/milestone 진행 중인지)
${IF_PRIMARY}
3. **통합 컨텍스트 로딩**: `.context/integrated-context.json` 읽기 (API 계약 / 공유 타입)
4. **크로스 레포 컨텍스트**: 각 연관 레포의 `CLAUDE.md` 읽기
${END_IF_PRIMARY}
5. **최근 진행 파악**: `git status`, `git log --oneline -10` 로 방금 무엇이 commit 됬는지
6. **다음 작업 list 로드 (필수)**: `gh issue list --milestone <currentSeries.next> --state open --json number,title,labels,assignees` — **다음에 무엇을 작업해야 하는지 GitHub Issues 가 source of truth**.
   - multi-repo 면 각 repo 모두: `for repo in $REPOS; do gh issue list --repo $OWNER/$repo --milestone <next> --state open; done`
   - Project board (`gh project item-list <N> --owner $OWNER`) 로 status / priority / validation 확인
7. **사용자에게 브리핑**: "현재 milestone vX.Y.Z 진행 중. open issue N 개 (P0 a / P1 b / P2 c). 어떤 것부터 시작할까요? 또는 새 작업 추가?" — 사용자가 issue # 명시 또는 새 idea 면 `/issue` skill 호출.

### Context Compact 발생 시

자동 컨텍스트 압축이 발생하면:
1. 작업 중이던 파일을 **re-read** (편집 전 반드시)
2. `.claude/*.json` 파일들이 최신 상태인지 확인
3. 현재 진행 중인 task의 상태를 재확인

---

## Git Workflow (Git 작업 규칙)

### 브랜칭 전략 — 시리즈 정체성 + Semantic suffix

> **main 브랜치는 배포 브랜치다. 직접 커밋 절대 금지.**
> **각 minor 시리즈는 한 가지 정체성만 가진다.** (memory/feedback-version-series-identity.md)

- **main**: 최신 시리즈의 head. 릴리즈 시점에만 머지.
- **vX.Y.Z-<feature-slug>**: 일반 개발 작업 브랜치.
- **vX.Y.Z-hotfix**: 릴리즈된 시리즈의 회귀 fix (semantic suffix, no `vX.Y.Z-<feature-slug>` prefix).
- **vX.Y.Z-stable** / **vX.Y.Z-rc1**: 부가 트랙 (semantic suffix).
- **release-X.Y**: 시리즈 long-lived 유지보수 브랜치 (선택, multi-train 시).
- **멀티 레포**: 모든 레포에서 동일한 브랜치 이름.

```bash
# 새 phase 시작 시
git checkout -b vX.Y.Z-<feature-slug>phase-1-foundation

# 다른 시리즈 회귀 fix (작업 중 발견 시)
git stash
git checkout main && git pull
git checkout -b v0.5.3-hotfix          # semantic suffix, no vX.Y.Z-<feature-slug> prefix
# ... fix ...
git push -u origin v0.5.3-hotfix

# 릴리즈 시 (사용자가 명시적으로 지시한 경우에만)
git checkout main
git merge --no-ff vX.Y.Z-<feature-slug>phase-1-foundation
git tag v0.1.0
git push origin main --tags
```

### 시리즈 정체성 (필수)

각 minor 시리즈는 **한 가지 정체성** 만 가진다. 정체성 다른 작업이 발견되면 다른 시리즈로 분리하거나 hotfix 분기.

- **새 시리즈 진입 시**: 정체성을 plan.json + memory/feedback-version-series-identity.md 에 둘 다 명시 (사후 정의 금지)
- **모호한 작업**: 사용자에게 명시적 질문, 추측 금지
- **정체성 일치 안 함**: 현재 작업 브랜치에 섞지 말고 hotfix 분기 (memory/feedback-cross-version-fix-branching.md)

### 다른 시리즈 fix 발견 시

> **현재 작업 브랜치에 섞지 않는다.** release scope 가 mixed → release notes / rollback 깨짐.

```bash
# ❌ 금지: 현재 작업에 그냥 추가
# ✅ 옵션 A: source 시리즈에서 hotfix 분기
git stash → git checkout main → git checkout -b vX.Y.Z-hotfix
→ fix → main merge --no-ff + tag → 현재 작업 브랜치 돌아와 main merge → stash pop

# ✅ 옵션 B: 같은 시리즈 작은 fix 면 현재에 흡수 (commit 분리)
# ✅ 옵션 C: 같은 시리즈 큰 fix 면 minor 버전 올림
```

### Maintenance branch 패턴 (multi-train versioning)

semver 는 **train-local 버전 증가**만 보장. global 시간순 monotonic 은 보장 X. 업계 표준 (Node.js LTS / Linux kernel / Python 3.11 vs 3.12).

```
main                       = 최신 시리즈 head
release-0.5                = v0.5.x long-lived 유지보수 브랜치
release-0.6                = v0.6.x long-lived
release-0.7                = v0.7.x long-lived
```

각 train 에서 hotfix/feature → 그 train 의 다음 patch tag (v0.5.5, v0.7.8 등). v0.7.8 이 v0.9.0 *후*에 나오는 것 = 정상. train 별로 독립 timeline.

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
- **모든 commit 에 GitHub Issue 참조 필수** — `Refs #N` (진행 중) 또는 `Closes #N` (완료). 예외 없음. (`.githooks/commit-msg` 강제 시 `--no-verify` 절대 금지)

---

## Issue-driven Workflow (필수 — 모든 작업 단위)

> **모든 작업은 GitHub Issue 와 1:1 매핑.**
> Source of truth: Tasks = Issues, Phases = Milestones, Roadmap = Project board.
> plan.json 은 manifest only (~50 라인). detail = memory/feedback-issue-driven-workflow.md.

### 새 작업 시작 시 (코드 변경 *전*)

1. **`gh issue create`** — 사용자 요청 받자마자 (또는 `/issue` skill 호출)
2. issue 에 채울 필드:
   - title: `[v0.X.Y] 작업 요약`
   - body: Why / What / Scope / **Priority (P0~P3)** / **Validation Status** / Acceptance criteria
   - milestone: 시리즈 다음 release
   - label: `bug`/`feature`/`hotfix`/`chore` + `series:v0.X.x` + `track:*` + `P0~P3`
3. issue 번호 받아서 작업 시작 (branch 분기, 코드)

### 작업 중 새 이슈 발견

- 현재 issue 와 **다른 이슈면 즉시 별도** `gh issue create` (또는 `/issue` skill)
- 한 issue 에 여러 fix 섞지 X
- 사용자가 추가 ask 하면 → 새 issue (cross-reference 가능)

### Commit / PR

- **모든** commit 에 `Refs #N` (진행 중) 또는 `Closes #N` / `Fixes #N` (마지막)
- PR body 에 `Closes #N` 무조건 (`.github/pull_request_template.md` 자동 prompt)
- multi-issue: `Closes #N, Closes #M`

### Validation 추적

- 매 issue 의 Acceptance criteria 가 검증되면 Validation Status field 갱신
- close 전 사용자 검증 시나리오 통과 확인
- 미진이면 close 보류 + Validation Status="Pending User Verification"

### Priority 제안

- 작업 시작 시 Claude 가 P0~P3 추천 (근거: 보안 / 사용자 워크플로 차단 / nice-to-have)
- 사용자 동의 후 issue 의 Priority field 채움
- Backlog 정리 시 priority 기반 sort

### 새 작업 판단 (세션 시작 / 작업 종료 후)

`gh issue list --milestone <next> --state open` 로 다음 작업 후보 확인 → priority 가장 높은 것부터 또는 사용자 명시.

### 강제 Layer (망각 방지)

**Proactive (작업 시작 시점)** + **Reactive (commit/merge 시점)** 다층 harness. v0.5.5 #43 에서 proactive layer 추가됨.

| Layer | 시점 | 강제력 | 동작 |
|---|---|---|---|
| memory + CLAUDE.md | 사용 가이드 | advisory (Claude 망각 가능) | 컨벤션 문서화. 기억 의존 |
| `.github/` PR/Issue template | issue/PR 작성 | UI prompt | 사용자가 issue/PR 작성 시 자동 prompt |
| **`.claude/hooks/todowrite-issue-validate.sh` (PreToolUse)** | **TodoWrite 직전** | **Claude 100%** | todo content 가 `#N` 패턴 + 실제 issue 존재 검증. 없으면 block + `/issue` 가이드. 작업 시작 자체를 막음 (proactive) |
| `.claude/hooks/check-commit-issue.sh` (PreToolUse) | git commit 직전 | **Claude 100%** | Claude 가 `git commit` 호출 직전 검증. commit-msg 보다 빠른 피드백 |
| `.githooks/commit-msg` | commit 시점 | **local 100%** | 1) `Refs/Closes/Fixes/Resolves #N` 패턴 검증 누락 시 reject. 2) **v0.5.5 #43**: 실제 issue 존재 (`gh issue view N`) 검증. cross-repo `org/repo#N` 인식. bypass: `--no-verify` |
| `.githooks/post-commit` | commit 직후 | **local 100%** | commit message 의 `#N` 추출 → 그 issue Project Status `Todo` → `In Progress` 자동. **v0.5.5 #43**: Project item 부재 시 `addProjectV2ItemById` 로 자동 추가 + Status=Todo 초기화 (safety net) |
| `/issue` skill | 사용자 의도 | Claude orchestration | issue 생성 + Project add + Series/Priority/Validation field 일괄. `/milestone` Phase 6 도 이걸 강제 호출 (raw `gh issue create` 금지) |
| `/milestone` skill | 새 작업 단위 | Claude orchestration | milestone + branch + plan.json + initial issue seed (via `/issue`) |
| `/release` skill | 릴리즈 | Claude orchestration | milestone close 검증 → PR → tag → container retag |
| GitHub Action `pr-issue-check` | PR open/edit | **PR merge gate 100%** | PR body/title 에 issue ref 없으면 fail |
| GitHub Project workflow "Item closed" | issue close | **Project 100%** | 자동 Status=Done (already enabled per project) |
| GitHub branch protection (main) | main push | strict (사용자 UI manual) | private repo 는 GitHub Pro 필요. 대체: 컨벤션 + PR Action |

**Active enforcement** = TodoWrite validate (Layer 1, proactive) + commit-msg verify (Layer 3) + post-commit auto-add fallback (Layer 4) + 기타 reactive layer. 새 프로젝트 `/setup` 시 일괄 도입.

**원칙**:
- Proactive (todo 작성 시점) 이 정도가 가장 효과적 — 작업 시작 자체를 막아 issue-driven 강제.
- Reactive (commit/merge 시점) 는 안전망 — proactive 우회 케이스 catch.
- 모든 layer 가 idempotent — 이미 처리된 항목 다시 안 건드림.

**중요 컨벤션 — `Closes #N` multi-issue**:
- `Closes #16 #17 #19` 한 줄에 여러 #N 은 GitHub auto-close 가 첫 1-2개만 처리.
- 정석: `Closes #16, Closes #17, Closes #19` (각 keyword 분리) 또는 줄바꿈.
- 우리 hook + Action regex 는 잡지만 GitHub auto-close 만 못 잡음.

**Bootstrap (각 repo)**:
```
git config core.hooksPath .githooks    # commit-msg + post-commit hook 활성
bash .claude/hooks/bootstrap-project-cache.sh   # post-commit 첫 호출 시 자동 (수동 호출도 가능)
```

`/setup` skill 이 자동 적용. dashboard 는 plan.json 의 `sourceOfTruth.kanban` 사용. BE/container 같이 minimal config repo 는 `.context/project-config.json` 의 `kanban` 사용 (template: `templates/context/project-config.template.json`).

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
4. 컨텍스트 업데이트  .context/context.json (구조 변경 시)
5. 플랜 업데이트     .context/plan.json (task 상태 변경)
6. 통합 컨텍스트     .context/integrated-context.json (API/인프라 변경 시, PRIMARY만)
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
