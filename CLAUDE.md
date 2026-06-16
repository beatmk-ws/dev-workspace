# Project: dev-workspace

## Overview

Claude Code 프로젝트 초기화 템플릿 + 공유 로컬 개발 인프라 + **issue-driven workflow 인프라 자동화** 메타 프로젝트.
새 서비스를 개발할 때 이 프로젝트의 채팅 세션에서 초기화하면, 모든 레포가 일관된 Claude Code 구조 + GitHub Issues/Milestones/Project board + git/PR/Issue templates + commit-msg hook + GitHub Action 까지 셋업된다.

## 4 Skills (`.claude/skills/`)

| Skill | 호출 | 역할 |
|---|---|---|
| **`/setup`** | `/setup [--no-hooks] [--no-action] [--no-project] [--migrate-kanban=URL]` | 새 프로젝트 init 또는 기존 repo 마이그레이션. Memory + CLAUDE.md + .github/ + labels + milestones + Project + (옵션) git hook + Action 일괄. |
| **`/issue`** | `/issue <description> [--milestone=X] [--repo=X] [--priority=PN] [--branch]` | 작업 중 새 idea 를 즉시 issue 화. 시리즈/milestone/priority/repo 자동 추측 + 사용자 confirm + Project 추가. |
| **`/release`** | `/release vX.Y.Z [--dry-run]` | 릴리즈 ritual 자동: milestone close 검증 → changelog → PR → tag → container retag → stable. |
| **`/hotfix`** | `/hotfix vX.Y.Z [--no-issue]` | 다른 시리즈 회귀 발견 시: stash → main → vX.Y.Z-hotfix 분기 → issue 생성. multi-repo 동시. |

**templates/ 와 함께 사용**: `templates/PROJECT-INIT.md` 가 `/setup` skill 을 호출하여 git/issue 인프라까지 한 번에 init. 새 프로젝트는 dev-workspace 를 *참조*하지 X — 모든 인프라가 새 프로젝트에 self-contained 로 복사됨.

## Context Files

- `AGENTS.md` -- Codex/agent 공통 세션 부트스트랩과 model-neutral 운영 규칙
- `CODEX.md` -- Codex master/worker 실행 가이드
- `.context/context.json` -- 프로젝트 구조, 관련 프로젝트 목록, 인프라 서비스 정보
- `.context/plan.json` -- 개발 로드맵 및 진행 상황

**이 파일들은 항상 최신 상태를 유지해야 합니다.**

## 이 프로젝트의 두 가지 역할

### 1. Claude Code 프로젝트 템플릿 (`templates/`)

새 서비스를 시작할 때 사용하는 초기화 시스템:
- `templates/PROJECT-INIT.md` -- 메인 초기화 컨텍스트 (세션에 업로드하여 사용)
- `templates/claude-md/` -- CLAUDE.md 구성 요소 (base + agent-directives + 스택별 컨벤션)
- `templates/claude-config/` -- `.claude/` 디렉토리 JSON 템플릿
- `templates/examples/` -- 실제 프로젝트 적용 예시

**사용법**: 이 프로젝트의 Claude Code 세션에서 "segan 프로젝트를 초기화해줘" 라고 말하면,
`templates/PROJECT-INIT.md`의 절차에 따라 gh repo 생성부터 CLAUDE.md, .claude/ 구조까지 자동으로 셋업된다.

### 2. 공유 로컬 개발 인프라 (`infra/`)

여러 BE 프로젝트가 공유하는 Docker 인프라:
- MariaDB 11 (task-management, manman-market, erabot)
- PostgreSQL 16 (forensic-ai, pentest-ai, segan)
- Redis 7 (task-management, pentest-ai)
- OpenSearch 2.x (erabot, forensic-ai)
- Monitoring (Prometheus, Grafana, Loki, Tempo)

Docker Compose profiles로 필요한 서비스만 선택적 기동.

## Session Lifecycle (세션 생명주기)

### 세션 시작 시 (필수 -- 작업 전에 반드시 실행)

1. 이 파일 (`CLAUDE.md`)
2. `AGENTS.md`, `CODEX.md` (Codex/main-agent 호환 표면)
3. `.context/context.json`
4. **`.context/plan.json` (index)** — 마일스톤 목록 + 현재 milestone 포인터
5. **`.context/milestones/{plan.currentMilestone}.json`** — 현재 milestone 의 상세 (이슈/결정/리뷰)
6. `git status`, `git log --oneline -5` — 마지막 작업 상태
7. Branch-aware 자동 감지: 현재 git branch 가 `vX.Y.Z-<slug>` 형태면 X.Y.x 가 active. `plan.json.currentMilestone` 와 다르면 사용자에게 분기 확인 prompt.
8. 작업 대상에 따라:
   - 템플릿 작업: `templates/PROJECT-INIT.md` 읽기
   - 인프라 작업: `infra/docker-compose*.yml` 읽기
9. 사용자에게 현재 상태 브리핑

### Context Loading 룰 (selective)

**MUST load** (모든 세션):
- `CLAUDE.md` / `AGENTS.md` / `CODEX.md` / `.context/context.json` / `.context/plan.json` (index, 경량) / `.context/milestones/{current}.json`

**DO NOT load by default** (context 비용):
- 다른 마일스톤 파일 (`.context/milestones/v0.X.x.json` for X != current)
- subagent 정의 (`.claude/agents/*.md`) 는 master 가 routing 결정 시 description 만 참고. 본문은 호출 시 spawn 된 subagent 가 자기 정의 read

**Subagent 도 동일 룰 적용** — 작업 시작 시 master 의 plan.json + current milestone 만 load. 다른 milestone 또는 sibling subagent 정의는 무관심.

## Master Workflow (master agent 의 표준 절차)

### A. Milestone Design (codex 협업)

1. 사용자 의도 → master 가 milestone scope draft (issues + dependencies + 추정)
2. **`/milestone` skill 호출** — draft + project context 를 `codex exec` 로 critique
3. Codex 반환 (missing concerns / over-scoped / edge cases) → master 가 통합
4. 사용자 review/iterate → 확정
5. `.context/milestones/v<X.Y>.x.json` 신규 작성 + gh issue 일괄 생성 + Project board attach + plan.json index 갱신

### B. Issue Execution (subagent delegation)

1. master 가 issue 분석 → 어느 subagent 가 적합한지 판단 (description 기반 auto-route)
2. **subagent 호출** (frontend-dev / backend-dev / etc.)
3. subagent 가 자기 repo 에서 작업 → commit (`Refs #N` / `Closes #N`)
4. `post-commit-board-sync.sh` hook 이 자동:
   - Project Status = In Progress (Refs) / Done (Closes)
   - `gh issue close $N` (Closes 의 경우, actual close)
5. subagent 가 master 에게 완료 보고 (변경 파일 list + 검증 결과 + commit SHA)

### C. Code Review (codex cross-review) — **auto-trigger**

1. subagent 의 "done" 보고 (commit SHA + issue #N 포함) 직후 master 가 **자동 호출**:
   ```
   Skill('cross-review', '--commit <sha> --issue <N>')
   ```
2. `/cross-review` skill (Step 1 `--commit` 분기): `git show <sha>` 의 변경만 codex 에게 review 요청
3. Skill 의 Step 6 가 findings 를 자동으로 `.context/milestones/<currentMilestone>.json` 의 `codeReviews[<N>]` 에 write
   - format: `{commit, reviewer, findings: [...], appliedFixes: [], reviewedAt}`
   - **Idempotent** — 같은 issue 다회 호출 시 덮어쓰기
4. Master 가 findings 를 보고 분기:
   - **Critical (P0-P1)** 1+ → subagent 재호출해서 fix → 새 commit → 1-3 반복 (재호출은 같은 issue)
   - **Important (P2)** 만 → 사용자에게 critical 없음 + P2 list 보여주고 issue 완료 처리 또는 후속 issue 분리 결정
   - **Suggestion** 만 → 진행
5. 모든 critical 해소 후 issue truly complete 로 간주 (subagent 의 자기 self-review = confirmation bias, 신뢰 X)

**스킵 조건** (auto-trigger 안 해도 되는 경우):
- chore/docs/typo commit (`subagent 가 명시적으로 "no-review" 신호` 또는 commit 이 `chore:` prefix + 변경 < 20 줄)
- codex CLI 부재 (Step 1 prereq 실패 — graceful skip)
- 같은 commit 에 이미 cross-review 있음 (`codeReviews[<N>].commit == <sha>`) — 단 P0/P1 가 남아있으면 재실행

이 룰을 어기면 (cross-review 안 거치고 issue close): 사용자가 검증 시 미발견 회귀 발생 risk ↑. confirmation bias = 검증된 anti-pattern.

### D. Release (milestone 완료)

1. milestone 의 모든 issue close + 검증 완료 시 `/release vX.Y.0` skill
2. milestone 파일 status=completed + releaseTag 갱신
3. plan.json index lastReleased + currentMilestone 다음 (또는 next milestone draft 시작)
4. 모든 변경 main 으로 `--no-ff` merge + tag vX.Y.0

### 워크플로 invariants

- **subagent 의 직접 code review 금지** — master 가 항상 codex cross-review 트리거 (subagent self-review = confirmation bias)
- **codex 응답 그대로 적용 X** — master 가 sanity check 후 결정 (codex 도 실수 가능)
- **milestone 단위 file scope** — 한 commit 이 여러 milestone 의 파일 동시 수정하는 케이스 회피 (불명확한 progression)
- **branch 이름 = milestone 표시** — `vX.Y.Z-<slug>` 의 X.Y.x 가 그 commit 의 활성 milestone (post-commit hook 이 plan.json 과 cross-check 가능)

### Context Compact 발생 시

1. 작업 중이던 파일을 re-read (편집 전 반드시)
2. `.claude/*.json` 파일들이 최신 상태인지 확인
3. 현재 진행 중인 task의 상태를 재확인

## Git Workflow

### 브랜칭 전략

> **main 브랜치는 릴리즈 전용. 직접 커밋 절대 금지.**

- **main**: 사용자가 릴리즈 시점을 결정하면 그때만 `--no-ff` 머지
- **vX.Y.Z-<feature-slug>**: 모든 개발 branch 의 유일한 형태

**Branch 이름 규칙 (mechanical enforced — `.claude/hooks/check-git-branch.sh`)**:

| 케이스 | 형태 | 예 |
|---|---|---|
| Feature work | `vX.Y.Z-<slug>` | `v0.9.0-codex-p2-fixes`, `v0.7.0-daemon` |
| Hotfix | `vX.Y.Z-hotfix` | `v0.5.3-hotfix` |
| Stable worktree | `vX.Y.Z-stable` | `v0.5.3-stable` |
| RC | `vX.Y.Z-rcN` | `v0.7.0-rc1` |
| Milestone tag (release 시점) | `vX.Y.Z` (branch X, tag O) | `v0.7.0` (tag at main HEAD) |

**금지** (`check-git-branch.sh` 가 `git checkout -b` / `git switch -c` / `git branch <name>` 검사 후 차단):
- ❌ `feature/<...>` prefix
- ❌ `vX.Y.Z-issue-<N>-...` (이슈 번호 슬러그 — 이슈는 commit msg 의 `Refs/Closes #N` 으로 연동)
- ❌ bare 슬러그 (예: `random-feature`) — version prefix 필수

**한 milestone 안에 여러 슬러그 branch 가능** (큰 milestone 의 review scope 분리 목적):
- 예: v0.9.0 = `v0.9.0-master-workspace-experiment` + `v0.9.0-codex-p2-fixes` + ...
- 각 branch 가 1+ issue 처리. commit msg 에서 `Refs #N` (진행) / `Closes #N` (완료)

**Issue close 시점**: `Closes #N` 은 main 머지 시 fire — feature branch 의 commit 만으로는 close X. release ritual (`/release`) 이 branch → main merge 를 처리하면 일괄 close.

**Bypass (극히 드문 경우)**: `BRANCH_NAME_BYPASS=1 git checkout -b <비표준>`

자세한 컨벤션: `templates/memory/feedback-branch-naming-version-suffix.md`

### 커밋 정책

매 작업 단위(task) 완료 시 즉시 커밋 + 푸시:
- prefix: `feat:`, `fix:`, `refactor:`, `chore:`, `docs:`, `infra:`
- 하나의 커밋에 하나의 관심사만 포함
- Co-Authored-By trailer 포함
- 커밋 후 반드시 push

### 릴리즈 정책

릴리즈는 사용자가 명시적으로 지시한 경우에만 — `/release vX.Y.Z` skill 호출:
1. milestone vX.Y.Z 의 모든 issue close 검증
2. changelog 자동 생성 (closed issues)
3. PR 생성 → CI check → 사용자 approve → `git merge --no-ff`
4. 시맨틱 버전 태그 (`v{major}.{minor}.{patch}` 또는 `vX.Y.Z-hotfix` semantic suffix)
5. multi-repo 면 모든 repo 동시 tag
6. milestone close + plan.json `currentSeries.lastReleased` 갱신 + memory/plan-archive-released.md 1줄 추가

자세한 ritual: `.claude/skills/release/SKILL.md`.

## Task Completion (작업 완료 규칙)

매 작업 완료 시 반드시:
1. 컨텍스트 업데이트: `.context/context.json` (구조 변경 시)
2. 플랜 업데이트: `.context/plan.json` (manifest only, currentSeries.next 등)
3. **GitHub Issue 갱신**: Validation Status field 갱신, 완료 시 close (commit `Closes #N` 으로 자동)
4. 커밋 + 푸시 (`Refs #N` 진행 중 / `Closes #N` 마지막 — 무조건 issue 참조)
5. `git status` 확인 -- unstaged/untracked 파일이 없는 상태

아래 상황에서는 절대 "완료"로 보고하지 않는다:
- 빌드/타입 체크 실패
- `.claude/*.json` 미반영
- 커밋/푸시 미완료
- **Issue 참조 없는 commit**
- 사용자 검증 시나리오 미진 (Validation Status="Pending User Verification" 으로 두고 close 보류)

## Code Change Policy

### 절대 규칙

- 동작하는 코드를 전체 다시 작성하지 않는다. Edit으로 필요한 부분만 수정
- 전면 리팩토링은 사용자가 명시적으로 지시한 경우에만 허용
- 변경은 항상 점진적으로. 한 번에 하나의 관심사만 수정
- 보안 우선: 파라미터 검증 필수, 인젝션 방지
- 템플릿 변경 시 기존 프로젝트에 자동 적용하지 않는다 (사용자 지시 시에만)
- 인프라 변경 시 영향받는 BE 프로젝트 목록을 반드시 안내

### 컨벤션 자동 업데이트 (물어보지 않고 실행)

| 이벤트 | 업데이트 대상 |
|--------|-------------|
| 새 템플릿 파일 추가 | `context.json` |
| task 시작/완료 | `plan.json` |
| 인프라 서비스 추가 | `context.json` (infraServices) |
| 새 로컬 도메인 추가 | Caddyfile + `registry.json` (routing) + 사용자에게 `setup-hosts.sh` 실행 안내 |

### 프로젝트 초기화 요청 시

사용자가 "XX 프로젝트를 초기화해줘"라고 하면:
1. `templates/PROJECT-INIT.md`의 섹션 0(사용자 입력)을 확인
2. 누락된 정보가 있으면 질문
3. MODE 판별: 레포가 이미 존재하면 `claude-only`, 아니면 `full`
4. 해당 MODE의 섹션을 순서대로 실행
5. Workflow Policies는 `templates/claude-md/workflow-policies.md`에서 가져옴
6. Agent Directives는 `templates/claude-md/agent-directives.md`에서 가져옴
7. 스택별 컨벤션은 `templates/claude-md/`의 해당 파일에서 가져옴
8. `.claude/settings.local.json` 자동 생성 + `.gitignore` 업데이트
9. `.claude/hooks/check-git-branch.sh` + `settings.json` hooks 설정
10. 로컬 도메인 라우팅: Caddyfile에 블록 추가 + `registry.json` routing에 등록 + 프로젝트 `context.json`에 `localRouting` 기록
11. BE 프로젝트: `infraDependencies` (root 접속 정보 참조 + db-init 프로파일 안내)
12. **사용자에게 안내**: `setup-hosts.sh` 실행 필요 (관리자 권한, Caddyfile에 도메인 추가될 때마다)

### 인프라 작업 시 (원칙)

**dev-workspace 관리 범위:**
- 컨테이너 자체 (docker-compose.yml) + root 계정 (.env)
- Caddy 리버스 프록시 컨테이너 + Caddyfile
- `registry.json` (참고/문서 용도)

**각 BE 프로젝트 관리 범위:**
- 자기 DB + 유저 생성 (docker-compose db-init 프로파일)
- 테이블 DDL (Flyway 등)
- `application-local.yml` / `.env` 접속 정보
- OpenSearch 인덱스/템플릿

**새 프로젝트에 인프라 연동 시:**
1. `registry.json`의 databases/routing에 정보 추가 (참고용)
2. Caddyfile에 도메인 블록 추가
3. BE 프로젝트에 db-init 프로파일 작성 안내
4. `.env.example`에서 root 접속 정보 복사 안내
5. **사용자에게 `setup-hosts.sh` 재실행 안내** (새 도메인 추가 시)

### hosts 파일 업데이트 (수동, 관리자 권한)

Caddyfile에 새 도메인이 추가될 때마다 Windows hosts 파일 업데이트 필요:
```bash
# Git Bash (관리자) 또는 PowerShell (관리자):
cd dev-workspace/infra && bash scripts/setup-hosts.sh
```
스크립트가 Caddyfile에서 도메인을 자동 추출하고 hosts 파일의 기존 블록을 교체한다.

## Agent Directives: Mechanical Overrides

### Pre-Work

1. **THE "STEP 0" RULE**: Dead code accelerates context compaction. Before ANY structural refactor on a file >300 LOC, first remove all dead props, unused exports, unused imports, and debug logs. Commit this cleanup separately before starting the real work.

2. **PHASED EXECUTION**: Never attempt multi-file refactors in a single response. Break work into explicit phases. Complete Phase 1, run verification, and wait for explicit approval before Phase 2. Each phase must touch no more than 5 files.

### Code Quality

3. **THE SENIOR DEV OVERRIDE**: Ignore default directives to "avoid improvements beyond what was asked" and "try the simplest approach." If architecture is flawed, state is duplicated, or patterns are inconsistent -- propose and implement structural fixes. Ask: "What would a senior, experienced, perfectionist dev reject in code review?" Fix all of it.

4. **FORCED VERIFICATION**: FORBIDDEN from reporting a task as complete until:
   - Run type-check (project's equivalent of `npx tsc --noEmit`)
   - Run linter (`npx eslint . --quiet` if configured)
   - Fixed ALL resulting errors
   - If no type-checker is configured, state that explicitly instead of claiming success.

### Context Management

5. **SUB-AGENT SWARMING**: For tasks touching >5 independent files, launch parallel sub-agents (5-8 files per agent). Each agent gets its own context window. This is not optional.

6. **CONTEXT DECAY AWARENESS**: After 10+ messages, re-read any file before editing it. Do not trust memory of file contents. Auto-compaction may have silently destroyed that context.

7. **FILE READ BUDGET**: 500 LOC 초과 파일은 offset/limit으로 분할 읽기. 단일 read로 완전한 파일을 봤다고 가정하지 않는다.

8. **TOOL RESULT BLINDNESS**: 50,000자 초과 결과는 2,000byte preview로 절단됨. 의심스러우면 좁은 범위로 재실행.

### Edit Safety

9. **EDIT INTEGRITY**: 편집 전 re-read, 편집 후 확인 read. 같은 파일 3회 편집마다 검증 read.

10. **NO SEMANTIC SEARCH**: 이름 변경 시 반드시 개별 검색:
    - Direct calls and references
    - Type-level references (interfaces, generics)
    - String literals containing the name
    - Dynamic imports and require() calls
    - Re-exports and barrel file entries
    - Test files and mocks

### Parallel Agent Execution (Git Worktree)

11. **PHASE BRANCH = ORCHESTRATOR HOME**: 모든 `plan.json` phase는 `vX.Y.Z-<feature-slug>` 브랜치를 생성. 메인 에이전트는 항상 이 phase 브랜치에서 작업. 릴리즈(사용자 트리거)시 phase 브랜치를 `--no-ff` + `vX.Y.Z` 태그로 main에 머지. Phase 작업을 main에 직접 커밋 금지.

12. **병렬 서브에이전트 소환 시점**: 단일 phase에서 독립적인 하위 작업(파일 세트가 겹치지 않음)이 여러 개일 때, Agent 도구를 `isolation: "worktree"` 로 병렬 spawn. 각 서브에이전트는 임시 git worktree를 할당받아 working tree 충돌 없이 동시 편집. **필수 조건**: 총 파일 수 >5 AND 작업이 서로 독립적. 서브에이전트 호출은 **한 메시지에 여러 Agent 툴 콜**로 묶어야 진짜 병렬 실행.

    ```
    Agent({
      subagent_type: "general-purpose",
      isolation: "worktree",
      description: "...",
      prompt: "..."
    })
    ```

13. **독립성 게이트**: 병렬 spawn 전 서브태스크가 **서로 다른 파일 집합**을 건드리는지 확인. 두 서브태스크가 같은 파일을 수정하면(예: 둘 다 `docker-compose.yml` 편집) phase 브랜치에서 **순차 실행**. 공유 config 변경, 마이그레이션 순서, 상호 의존 작업은 병렬화 금지.

14. **메인 에이전트의 통합 책임**: 서브에이전트들이 반환된 후, phase 브랜치의 메인 에이전트는:
    - 각 worktree에서 생성된 diff/브랜치를 검토
    - 서브 브랜치를 phase 브랜치에 머지 (또는 커밋을 cherry-pick)
    - 통합된 결과에 대해 full 검증 실행 (type-check + lint + build)
    - 그 후에만 작업 완료 보고

15. **Worktree 생명주기**:
    - 변경사항 없음 → 도구가 자동 정리, 별도 조치 불필요
    - 변경사항 있음 → 도구가 path + branch 반환; 메인 에이전트가 머지 + worktree 제거 책임 (`git worktree remove`)
    - 오래된 worktree 또는 고아 서브브랜치 방치 금지

### Phase 라이프사이클 다이어그램

```
main (릴리즈 전용, hook 보호)
  │
  └─ vX.Y.Z-<feature-slug>         ← 메인 에이전트의 home, long-lived
        │
        ├─ worktree: subtask-1-branch  ← 병렬 서브에이전트 A
        ├─ worktree: subtask-2-branch  ← 병렬 서브에이전트 B
        └─ worktree: subtask-3-branch  ← 병렬 서브에이전트 C
                │
                ▼ (모든 서브에이전트 완료)
        메인 에이전트가 서브 브랜치들을 phase 브랜치에 머지
                │
                ▼ (검증 통과, 사용자 릴리즈 지시)
        main  --no-ff merge + tag vX.Y.Z
```

### Agent Teams (experimental — Claude Code 2.1.32+)

`.claude/settings.json` 의 `env.CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1` 로 활성. 활성 시 `TeamCreate` / `SendMessage` / `TeamDelete` tool 노출됨.

**plain Agent + worktree 와 차이**:
| 항목 | plain Agent | Agent Teams |
|---|---|---|
| 통신 | subagent → master 단방향 보고 | subagent ↔ subagent 메시징 + shared task list |
| 작업 분배 | master 가 spawn 시점에 명시 | teammates 가 task list 에서 autonomous claim |
| 컨텍스트 | 각 subagent 독립 | 독립 + 공유 task board |
| 비용 | spawn 횟수에 비례 | 메시징 오버헤드 추가 |

**언제 어느 것?**:
- 사실상 모든 master workspace 작업은 **divide-and-conquer** (frontend-dev 는 FE repo, backend-dev 는 BE repo) → plain Agent + `isolation: "worktree"` 충분. **기본값으로 plain Agent 사용.**
- Agent Teams 가 의미있는 케이스 (드물어야 함):
  - 같은 issue 에 cross-layer change (frontend/backend 가 API contract 협상 필요)
  - 경쟁 가설 디버깅 (여러 subagent 가 동시에 다른 root cause 추적, 결과 비교)
  - 새 module/feature 의 design 단계에서 영역 분리 (parallel exploration)
- 순차 작업 / 같은 파일 편집 / 강한 의존성 → Agent Teams 도 plain Agent 도 X. 단일 세션에서.

**Master 가 Team 을 쓰기로 한 경우**: `TeamCreate({ members: [...] })` 로 팀 생성 → 각 member 에게 task list seed → master 는 monitor + integration 역할만. Team 결과는 plain Agent 와 동일하게 phase branch 에 머지.

### Agent View (CLI dashboard)

현재 세션에서 **왼쪽 화살표 ←** 키로 모든 Claude Code 세션 목록 dashboard 진입. running / waiting / idle 상태 한눈에. Esc 로 빠지면 세션은 그대로 backgrounded.

- **Shift+↓**: 세션 사이 cycle
- **새 세션 dispatch**: dashboard 에서 직접
- **수신 받기**: 어느 subagent 가 input 대기 중인지 표시 → 거기로 점프

**Master workspace pattern 과 사용**:
- 여러 subagent 가 worktree 에서 작업 중일 때 progress 모니터링
- subagent 가 사용자에게 질문 (`AskUserQuestion`) 했을 때 master 가 즉시 인지 → 응답 후 master 로 복귀
- 장시간 작업 (build/test) 도는 동안 master 가 idle 상태 — dashboard 로 빠져나가서 다른 작업

### Framework Integration

16. **FRAMEWORK GRAIN FIRST**: 외부 프레임워크/라이브러리와 통합할 때는 그 프레임워크의 standard 패턴을 먼저 파악하고 grain에 맞춰 구현한다. "단순해 보이니 minimal로 가자"는 판단은 거의 항상 standard 경로보다 비싸진다.

    **Pre-integration 체크리스트 (구현 시작 전):**
    - 공식 예제 / 내장 컴포넌트 / plugin source 중 reference 구현체 **최소 2-3개** 읽기
    - 프레임워크의 core assumption / invariant를 문서 또는 소스에서 확인 (예: "1 block = 1 editable scope", "single source of truth in Store", "lifecycle ordering")
    - "minimal" 판단은 한 번은 버리고 standard 경로와 비교한 뒤 결정

    **Anti-pattern 신호 (중단 + 재검토 필요):**
    - 프레임워크 내부 동작을 연속적으로 우회하게 됨 (keyboard hijack, focus 강제 주입, event stopPropagation 체인, 내부 API 직접 호출 등)
    - 매 fix가 또 다른 internal bypass를 요구
    - "이번 한 번만 더 patch" 유혹

    위 신호 감지 시 **sunk cost 인정, standard 패턴으로 재설계 결단**. 이미 투입한 공수보다 계속 우회했을 때의 총 비용이 훨씬 크다 (실제 BlockSuite 통합 사례에서 검증).
