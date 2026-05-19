# Claude Code Multi-Repo Project Initializer

> **사용법**: dev-workspace 프로젝트의 Claude Code 세션에서 이 파일의 절차에 따라 프로젝트를 초기화합니다.
> "XX 프로젝트를 초기화해줘"라고 말하면, 아래 섹션을 순서대로 실행합니다.

---

## 0. 사용자 입력 (세션에서 제공)

아래 변수를 사용자가 세션에서 지정합니다. 누락 시 반드시 질문.

```yaml
SERVICE_NAME: ""           # 서비스명 (예: segan, forensic-ai, my-saas)
GITHUB_ORG: ""             # GitHub org 또는 username (기본: leeseunghyeon-eralish)
BASE_DIR: ""               # 로컬 작업 디렉토리 (기본: ~/Documents/dev/personal)
PRIMARY_REPO: ""           # 메인 채팅 세션 프로젝트 (보통 FE, 예: segan-fe)
REPOS: []                  # 대상 레포 목록 (예: [segan-fe, segan-be, segan-program])
REPO_STACKS: {}            # 각 레포의 스택 (예: { segan-fe: "React+Vite+TS", segan-be: "Kotlin+Spring" })
REPO_TYPES: {}             # 각 레포의 타입 (예: { segan-fe: "fe", segan-be: "be" })
DESCRIPTION: ""            # 서비스 한줄 설명
MODE: "full"               # "full" = 레포 생성부터, "claude-only" = 기존 레포에 Claude 설정만 추가
```

---

## 1. GitHub 레포지토리 생성/확인

### MODE: "full" -- 새 레포 생성

```bash
for repo in ${REPOS[@]}; do
  cd ${BASE_DIR}
  gh repo create ${GITHUB_ORG}/${repo} --private --description "${DESCRIPTION}" --clone
  cd ${repo}
  echo "# ${repo}" > README.md
  git add README.md && git commit -m "chore: initial commit"
  git push -u origin main
done
```

### MODE: "claude-only" -- 기존 레포에 Claude Code 설정 추가

레포가 이미 존재하는 경우. gh 생성을 건너뛰고 섹션 2~6만 실행한다.

```bash
# 각 레포가 로컬에 존재하는지 확인
for repo in ${REPOS[@]}; do
  if [ ! -d "${BASE_DIR}/${repo}" ]; then
    echo "ERROR: ${BASE_DIR}/${repo} not found. Clone first or switch to MODE=full"
    exit 1
  fi
  # 이미 .claude/가 있으면 백업 후 덮어쓰기
  if [ -d "${BASE_DIR}/${repo}/.claude" ]; then
    echo "WARN: ${repo}/.claude/ already exists -- will merge (not overwrite existing files)"
  fi
done
```

**주의사항 (claude-only 모드)**:
- 기존 `.claude/settings.json`이 있으면 보존 (프로젝트별 allow 설정이 있을 수 있음)
- 기존 `CLAUDE.md`가 있으면 사용자에게 덮어쓸지 확인
- 기존 `.gitignore`는 머지 (누락된 항목만 추가)
- 기존 코드, 디렉토리 구조, 커밋 히스토리는 절대 건드리지 않음

---

## 2. `.claude/` 디렉토리 초기화

각 레포에 `.claude/` 디렉토리를 생성하고 아래 파일을 배치.
**템플릿 파일 경로**: `dev-workspace/templates/claude-config/`

### 모든 레포에 생성:
- `.claude/settings.json` -- 공유 설정 + **hooks** (tracked)
  - 소스: `settings.template.json` (PreToolUse hook으로 main/master 브랜치 커밋/푸시 차단)
- `.claude/settings.local.json` -- 개인 auto-allow 설정 (**gitignored**)
  - 소스: `settings-local.template.json`
- `.claude/hooks/check-git-branch.sh` -- 브랜치 보호 hook 스크립트
  - 소스: `hooks/check-git-branch.sh`
  - `git commit` 또는 `git push` 실행 시 현재 브랜치 검사, main/master이면 차단
- `.context/context.json` -- 프로젝트 컨텍스트
  - 소스: `context.template.json`, 플레이스홀더를 REPO_STACKS/REPO_TYPES로 치환
- `.context/plan.json` -- 개발 로드맵
  - 소스: `plan.template.json`
- `context/references.json` -- 외부 레퍼런스
  - 소스: `references.template.json`

### PRIMARY_REPO에만 추가 생성:
- `.context/integrated-context.json` -- 통합 컨텍스트
  - 소스: `integrated-context.template.json`, 모든 REPOS 정보 포함

---

## 3. `.gitignore` 업데이트

각 레포의 `.gitignore`에 아래 항목을 추가 (기존 파일이 있으면 머지).
**템플릿 파일 경로**: `dev-workspace/templates/gitignore.template`

핵심 항목:
```
.claude/settings.local.json
.claude/settings.local
*.local
.env
.env.local
.env.*.local
```

---

## 4. Agent instruction files 생성

각 레포의 루트에 model-neutral agent 파일을 생성한다.

- `AGENTS.md` -- Codex/agent 공통 세션 부트스트랩과 repo contract
- `CODEX.md` -- Codex master/worker 실행 가이드
- `CLAUDE.md` -- Claude Code 전용 skill/Agent Teams/View 가이드

Workspace repo 와 service repo 는 서로 다른 템플릿을 사용한다:

- workspace: `templates/codex-md/AGENTS.workspace.template.md`, `templates/codex-md/CODEX.workspace.template.md`
- service: `templates/codex-md/AGENTS.service.template.md`, `templates/codex-md/CODEX.service.template.md`

Codex 의 slash 목록은 Claude Code skill 과 1:1 대응하지 않는다. `/setup`, `/issue`, `/milestone`, `/hotfix`, `/release` 의 실제 계약은 GitHub Issue/Project + `.context/` + hooks 에 있고, Claude skill 은 그 계약을 실행하는 wrapper 로 취급한다.

Codex 에서 issue/start/branch/commit/finish/release-check lifecycle 을 실행할 수 있도록 아래 공통 command 를 각 repo 에 복사한다:

```powershell
New-Item -ItemType Directory -Force -Path scripts
Copy-Item <dev-workspace>\scripts\codex-workflow.ps1 scripts\codex-workflow.ps1
```

## 4-1. `CLAUDE.md` 생성

각 레포의 루트에 `CLAUDE.md`를 생성.
**조합 방식**: 아래 템플릿 파일을 순서대로 조합하여 하나의 CLAUDE.md를 생성.

1. `templates/claude-md/base.md` -- 기본 구조 (플레이스홀더 치환)
2. `templates/claude-md/fe-conventions.md` 또는 `be-conventions.md` -- 스택별 컨벤션
3. `templates/claude-md/agent-directives.md` -- Agent Directives (검증 명령어를 스택에 맞게 조정)

### 플레이스홀더 치환 규칙:
- `${SERVICE_NAME}` -> 사용자 입력
- `${REPO_NAME}` -> 현재 레포명
- `${DESCRIPTION}` -> 사용자 입력
- `${IF_PRIMARY: ...}` -> PRIMARY_REPO이면 포함, 아니면 제거
- `${REPO_TABLE}` -> REPOS 목록에서 테이블 생성
- `${TECH_STACK_SECTION}` -> REPO_STACKS에서 해당 레포의 스택 상세
- `${BUILD_CMD}` -> 스택에 따라 자동 결정
- `${CONVENTIONS_SECTION}` -> fe-conventions.md 또는 be-conventions.md 내용
- `${AGENT_DIRECTIVES}` -> agent-directives.md 내용 (TYPE_CHECK_CMD/LINT_CMD 치환)

---

## 5. Additional Directory 연결

PRIMARY_REPO에서 Claude Code 실행 시, 다른 서비스 레포 + dev-workspace를 Additional Directory로 연결.

**dev-workspace를 항상 포함한다** — BE의 인프라 정보, 템플릿 업데이��� 등을 실시간으로 참조하기 위함.

### VS Code (`${PRIMARY_REPO}/.vscode/settings.json`):
```json
{
  "claude-code.additionalDirectories": [
    "${BASE_DIR}/${OTHER_REPO_1}",
    "${BASE_DIR}/${OTHER_REPO_2}",
    "${BASE_DIR}/dev-workspace"
  ]
}
```

### CLI:
```bash
cd ${BASE_DIR}/${PRIMARY_REPO}
claude --add-dir ${BASE_DIR}/${OTHER_REPO_1} --add-dir ${BASE_DIR}/${OTHER_REPO_2} --add-dir ${BASE_DIR}/dev-workspace
```

---

## 6. 공유 인프라 연동 (BE 레포가 있는 경우)

BE 레포가 있으면, 자체 DB/Cache 컨테이너를 만들지 않고 `shared-local-infra`에 연결한다.

### 인프라 인지 메커니즘

```
dev-workspace/infra/registry.json   <-- Single Source of Truth (전체 인프라 정보)
        │
        │  [init 시점] PROJECT-INIT가 registry를 읽어서 주입
        ▼
┌─────────────────────────────────────────────────────────────┐
│ BE 프로젝트에 주입되는 것들:                                 │
│                                                             │
│ 1. .context/context.json                                     │
���    └─ infraDependencies: { db, cache, search 접속 정보 }    │
│                                                             │
│ 2. CLAUDE.md                                                │
│    └─ "로컬 ���프라 연동" 섹션 (호스트, 포트, DB명, 기동 명령)│
│                                                             │
│ 3. docker-compose.yml                                       │
│    └─ shared-infra 네트워크 연결, 환경���수 세팅              │
│                                                             │
│ 4. application.yml (또는 .env)                              │
│    └─ spring.datasource.url, redis.host 등 실제 접속 값     │
└─────────────────────────────────────────────────────────────┘
        │
        │  [런타임] PRIMARY_REPO 세션에서 dev-workspace가 Additional Directory로 연결
        ▼
┌─────────────────────────────────────────────────────────────┐
│ 세션 중 인프라 변경이 필요할 때:                             │
│                                                             │
│ Claude가 dev-workspace/infra/registry.json을 직접 읽어서    │
│ 현재 사용 가능한 서비스, 포트, DB 목록을 실시간으로 확인     │
│                                                             │
│ 새 DB가 필요하면:                                           │
│ 1. registry.json databases에 정보 추가 (참고용)             │
│ 2. BE docker-compose에 db-init 프로파일 작성                │
│ 3. dev-workspace .env.example에서 root 정보 복사            │
│ 4. BE의 context.json + application.yml 업데이트             │
└─────────────────────────────────────────────────────────────┘
```

### 6-1. registry.json에서 BE 접속 정보 결정

`dev-workspace/infra/registry.json`을 읽어서 새 BE 프로젝트에 필요한 ��비스를 결정한다:

```bash
# 사용자에게 질문: "이 BE는 어떤 인프라가 필요하세요?"
# 예: PostgreSQL, Redis
```

registry에 해당 프로젝트의 DB가 없으면 **새로 추가**:
1. `registry.json`의 해당 서비스에 database 항목 추가 (참고/문서 용도)
2. BE 프로젝트의 docker-compose.yml에 `db-init` 프로파일 작성 (root로 접속하여 자기 DB+유저 생성)
3. `dev-workspace/infra/.env.example`에서 root 접속 정보 복사

**원칙**: dev-workspace는 컨테이너 + root 계정만 관리. DB/유저/테이블은 각 BE 프로젝트 책임.

### 6-2. BE 레포에 docker-compose.yml 생성

BE 레포의 docker-compose.yml에 두 가지 프로파일:

1. **db-init** 프로파일: root 계정으로 접속하여 자기 DB + 유저 생성
   - root 접속 정보는 `dev-workspace/infra/.env.example`에서 복사
2. **app** 프로파일: BE 앱 컨테이너 (필요 시)

- 자체 DB/Redis/OpenSearch 컨테이너 정의 **없음** (shared-infra 사용)
- 로컬 IDE 실행 시 `localhost:{port}`로 접속 (포트 매핑)

### 6-3. BE의 context.json에 인프라 정보 주입

```json
// BE의 .context/context.json에 추가
{
  "infraDependencies": {
    "source": "dev-workspace/infra/registry.json",
    "postgres": {
      "host": "postgres",
      "port": 5432,
      "database": "${DB_NAME}",
      "user": "${DB_USER}",
      "profile": "${SERVICE_NAME}"
    },
    "startCommand": "cd dev-workspace/infra && docker compose --profile ${SERVICE_NAME} up -d"
  }
}
```

### 6-4. BE의 application.yml 생성/업데이트

```yaml
# Spring Boot 예시
spring:
  datasource:
    url: jdbc:postgresql://localhost:5432/${DB_NAME}
    # Docker 네트워크 내��에서는 postgres:5432
    # 로컬 IDE 실��� 시에는 localhost:5432 (포트 매핑)
    username: ${DB_USER}
    password: ${DB_PASS}
```

### 6-5. integrated-context.json 업데이트

PRIMARY_REPO의 `.context/integrated-context.json`에 인프라 의존성 ��가:

```json
{
  "infraDependencies": {
    "databases": [
      {
        "type": "postgres",
        "database": "${DB_NAME}",
        "consumer": "${SERVICE_NAME}-be",
        "profile": "${SERVICE_NAME}",
        "registryRef": "dev-workspace/infra/registry.json"
      }
    ]
  }
}
```

### 6-6. 개발 워크플로우

```bash
# 1. 인프라 먼저 기동 (dev-workspace/infra/ 에서)
cd dev-workspace/infra
docker compose --profile ${SERVICE_NAME} up -d

# 2. BE 앱 실행 (IDE���서 직접 또는 Docker)
cd ${SERVICE_NAME}-be
./gradlew bootRun   # localhost:5432 로 접속
# 또는
docker compose up -d  # postgres:5432 로 접속 (Docker 네트워크)
```

---

## 6.5 Issue-driven Workflow 인프라 (필수, 새 추가)

> **이 단계는 dev-workspace 의 핵심 가치.** 새 프로젝트가 시작부터 issue-driven workflow 로 운영되도록 git/issue 인프라를 자동 셋업.

각 레포에서 (또는 PRIMARY_REPO 의 `/setup` skill 호출):

### A. `.github/` 템플릿 배치

각 레포에 `.github/` 디렉토리 생성 + 다음 파일 복사 (소스: `dev-workspace/templates/github/`):

- `.github/pull_request_template.md` — Closes #N 필수 + Series checkbox + Priority + Validation status + Cross-repo + Test plan
- `.github/ISSUE_TEMPLATE/bug.md` — Priority + Importance + Validation status + 검증 시나리오
- `.github/ISSUE_TEMPLATE/feature.md` — Series + Priority + Importance + Acceptance criteria + Validation status
- `.github/ISSUE_TEMPLATE/hotfix.md` — Release ritual checklist + 회귀 발생 릴리즈 명시
- `.github/ISSUE_TEMPLATE/chore.md` — refactor/docs/build/deps/ci/convention 분류
- `.github/ISSUE_TEMPLATE/config.yml` — blank issue 차단

### B. `memory/feedback-*.md` 배치

PRIMARY_REPO 의 `~/.claude/projects/<encoded>/memory/` 또는 프로젝트 `.claude/memory/` 에 4 + 1 파일 (소스: `dev-workspace/templates/memory/`):

- `feedback-version-series-identity.md` — 시리즈 정체성 (사용자가 입력한 시리즈로 채움)
- `feedback-cross-version-fix-branching.md` — 다른 시리즈 fix hotfix 분기
- `feedback-branch-naming-version-suffix.md` — `vX.Y.Z-hotfix` 컨벤션
- `feedback-issue-driven-workflow.md` — Refs/Closes #N 룰 + Validation 추적
- `feedback-plan-vs-issue-source-of-truth.md` — Tasks=Issues, Phases=Milestones (multi-repo 만)
- `MEMORY.md` — 위 파일들 인덱스

### C. GitHub Labels (각 레포)

```bash
for repo in $REPOS; do
  for label in bug feature hotfix chore docs api-contract \
               P0-critical P1-high P2-medium P3-low \
               series:v0.X.x series:v0.Y.x series:v0.Z.x \
               track:<id1> track:<id2> track:<id3>; do
    gh label create "$label" --repo "$GITHUB_ORG/$repo" --color "..." 2>/dev/null
  done
done
```

### D. GitHub Milestones (현재 + 다음 + 그 다음)

```bash
for repo in $REPOS; do
  for ms in "v0.X.0:첫 release" "v0.X.1:다음 patch" "v0.Y.0:다음 시리즈"; do
    title="${ms%%:*}"; desc="${ms#*:}"
    gh api -X POST "repos/$GITHUB_ORG/$repo/milestones" -f title="$title" -f description="$desc"
  done
done
```

### E. GitHub Project + Custom fields

```bash
PROJECT_NUM=$(gh project create --owner "$GITHUB_ORG" --title "$SERVICE_NAME" --format json | jq -r '.number')
gh project field-create $PROJECT_NUM --owner "$GITHUB_ORG" --name "Series" --data-type SINGLE_SELECT --single-select-options "v0.X.x,v0.Y.x,v0.Z.x"
gh project field-create $PROJECT_NUM --owner "$GITHUB_ORG" --name "Track" --data-type SINGLE_SELECT --single-select-options "<track1>,<track2>,<track3>"
gh project field-create $PROJECT_NUM --owner "$GITHUB_ORG" --name "Priority" --data-type SINGLE_SELECT --single-select-options "P0-critical,P1-high,P2-medium,P3-low"
gh project field-create $PROJECT_NUM --owner "$GITHUB_ORG" --name "Validation Status" --data-type SINGLE_SELECT --single-select-options "Not Started,In Progress,Pending User Verification,Verified,Released"
```

→ Project URL 을 plan.json `sourceOfTruth.kanban` 에 기록.

### F. Git hooks — commit-msg + post-commit (강제 layer standard)

각 레포에 `.githooks/` 생성 (소스: `dev-workspace/templates/githooks/`) + `git config core.hooksPath .githooks` 설정. 두 hook 활성:

- `commit-msg` — `Refs/Closes/Fixes/Resolves #N` 없는 commit reject. cross-repo `org/repo#N` 인식. bypass: `--no-verify` (권장 X).
- `post-commit` — commit message 의 `#N` 추출 → 그 issue 의 Project Status `Todo` → `In Progress` 자동 (idempotent — 이미 In Progress / Done 이면 skip). cross-repo refs 처리. cache 부재 시 자동 bootstrap.

```bash
for repo in $REPOS; do
  cd ${BASE_DIR}/${repo}
  mkdir -p .githooks .claude/hooks
  cp ${DEV_WORKSPACE}/templates/githooks/commit-msg .githooks/
  cp ${DEV_WORKSPACE}/templates/githooks/post-commit .githooks/
  cp ${DEV_WORKSPACE}/templates/claude-config/hooks/bootstrap-project-cache.sh .claude/hooks/
  chmod +x .githooks/* .claude/hooks/*.sh
  git config core.hooksPath .githooks
  # PRIMARY repo (full plan.json 가짐) 가 아니면 project-config.json 도 복사
  if [[ "$repo" != "$PRIMARY_REPO" ]]; then
    cp ${DEV_WORKSPACE}/templates/context/project-config.template.json .context/project-config.json
    sed -i "s|{{GITHUB_OWNER}}|${GITHUB_ORG}|g; s|{{PROJECT_NUMBER}}|${PROJECT_NUM}|g" .context/project-config.json
  fi
done
```

### F2. Claude PreToolUse hook — check-commit-issue (강제 layer paranoid)

각 레포의 `.claude/hooks/check-commit-issue.sh` + `.claude/settings.json` PreToolUse 등록. Claude 가 `git commit` 호출 직전 검증. commit-msg 보다 빠른 피드백 (Bash tool 실행 자체 차단).

```bash
for repo in $REPOS; do
  cp ${DEV_WORKSPACE}/templates/claude-config/hooks/check-commit-issue.sh ${BASE_DIR}/${repo}/.claude/hooks/
  chmod +x ${BASE_DIR}/${repo}/.claude/hooks/check-commit-issue.sh
done
# settings.json 의 PreToolUse Bash matcher 에 entry 추가 (templates/claude-config/settings.template.json 에 이미 포함)
```

### G. GitHub Action `pr-issue-check` (강제 layer strict)

각 레포에 `.github/workflows/pr-issue-check.yml` 배치 (소스: `dev-workspace/templates/github/workflows/pr-issue-check.yml`). PR body/title 에 `Closes/Refs #N` 없으면 merge gate 차단. cross-repo `org/repo#N` 인식.

### H. Skills 복사 (PRIMARY_REPO 또는 모든 레포)

`dev-workspace/.claude/skills/` 의 4 skills 를 새 프로젝트 `.claude/skills/` 에 복사:
- `setup/SKILL.md` — 재실행 / 다른 repo 추가 시
- `release/SKILL.md` — `/release vX.Y.Z` 자동 ritual
- `hotfix/SKILL.md` — `/hotfix vX.Y.Z` 자동 분기
- `issue/SKILL.md` — `/issue <description>` 작업 중 새 issue 생성

> **이 모든 단계는 PRIMARY_REPO 에서 `/setup` skill 호출 한 번으로 자동화됨**.
> 6.5 의 A~H 는 `/setup` 의 phases 내부 구현.
> Init 시 `/setup --milestones=v0.X.0,v0.X.1 --series=...` 식으로 호출.

---

## 7. 실행 체크리스트

### MODE: full (새 프로젝트)

- [ ] 각 레포에 GitHub repo 생성 완료
- [ ] 각 레포에 `.claude/` 디렉토리 생성 (settings.json, settings.local.json, context.json, plan.json, references.json)
- [ ] 각 레포에 `.claude/hooks/check-git-branch.sh` 생성 (main/master 브랜치 보호)
- [ ] 각 레포의 `.claude/settings.json`에 hooks 설정 포함 확인
- [ ] PRIMARY_REPO에 `.context/integrated-context.json` 생성
- [ ] 각 레포의 `.gitignore`에 `settings.local.json` 포함 확인
- [ ] 각 레포에 `CLAUDE.md` 생성 (base + conventions + agent-directives)
- [ ] PRIMARY_REPO에 Additional Directory 설정
- [ ] BE 레포에 `docker-compose.yml` 생성 (shared-infra 네트워크 연결, 자체 DB 없음)
- [ ] `dev-workspace/infra/init/`에 DB 초기화 SQL 추가
- [ ] `dev-workspace/context/context.json` infraServices에 consumer 추가
- [ ] 각 레포에서 initial commit + push
- [ ] `dev-workspace/context/context.json`의 `relatedProjects` 업데이트

### MODE: claude-only (기존 레포에 Claude 설정 추가)

- [ ] 각 레포 로컬 존재 확인
- [ ] 기존 `.claude/` 존재 여부 확인 (있으면 머지, 없으면 새로 생성)
- [ ] `.claude/settings.json`에 hooks 설정 머지 (기존 allow 보존 + hooks 추가)
- [ ] `.claude/hooks/check-git-branch.sh` 생성 (main/master 브랜치 보호)
- [ ] `.claude/settings.local.json` 생성 (기존 있으면 보존)
- [ ] `.context/context.json` 생성 (기존 코드 구조를 분석하여 directoryStructure 채움)
- [ ] `.context/plan.json` 생성
- [ ] `context/references.json` 생성
- [ ] PRIMARY_REPO에 `.context/integrated-context.json` 생성
- [ ] `.gitignore`에 Claude 관련 항목 머지 (누락된 것만 추가)
- [ ] 기존 `CLAUDE.md` 존재 여부 확인 -> 없으면 생성, 있으면 사용자에게 덮어쓸지 확인
- [ ] `CLAUDE.md` 생성 시 **기존 코드를 분석**하여 스택/컨벤션/디렉토리 구조를 자동 감지
- [ ] PRIMARY_REPO에 Additional Directory 설정
- [ ] BE 레포의 docker-compose.yml 확인 -> 자체 DB 컨테이너가 있으면 shared-infra 마이그레이션 안내
- [ ] 각 레포에서 Claude 설정 커밋 (`chore: add claude code project configuration`)
- [ ] `dev-workspace/context/context.json`의 `relatedProjects` 업데이트

---

## 8. 예시

### 예시 A: 완전 새 프로젝트 (MODE: full)

> "segan 프로젝트를 초기화해줘:
> - 레포: [segan-fe, segan-be, segan-program]
> - 스택: { segan-fe: React+Vite+TS+Jotai, segan-be: Kotlin+Spring, segan-program: Tauri+React }
> - PRIMARY: segan-fe
> - 설명: 뮤지컬/연극 관람 기록 소셜 플랫폼"

-> 섹션 1~7 전체 실행, 3개 레포 모두 gh 생성 + Claude Code 구조 셋업.

### 예시 B: 기존 레포에 Claude 설정 추가 (MODE: claude-only)

> "segan 프로젝트에 Claude Code 설정을 추가해줘:
> - 레포: [segan-fe, segan-be, segan-program] (이미 존재)
> - PRIMARY: segan-fe
> - 설명: 뮤지컬/연극 관람 기록 소셜 플랫폼"

-> 섹션 1 스킵, 기존 코드를 분석하여 context.json 자동 채움, 섹션 2~7 실행.
