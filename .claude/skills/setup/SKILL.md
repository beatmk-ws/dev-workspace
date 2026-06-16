---
name: setup
description: 새 프로젝트 또는 기존 repo 에 issue-driven workflow 인프라를 일괄 구축. `--kind=workspace` 는 master workspace repo (Single Project A 소유, 자식 sibling service repos 통합) 부트스트랩, `--kind=service` (default) 는 단일 service repo 인프라. CLAUDE.md 컨벤션 / 시리즈 정체성 / GitHub Issues+Milestones+Project board / PR+Issue templates / git commit-msg hook / GitHub Action / branch protection 가이드 + memory feedback files 일괄.
allowed_tools: [Bash, Write, Edit, Read, Glob, Grep, AskUserQuestion]
---

# `/setup` — Issue-driven Workflow Setup

새 프로젝트 또는 기존 repo 에 다음 인프라를 일괄 구축한다:

1. **시리즈 정체성** 컨벤션 (semver train-local versioning + maintenance branches)
2. **Issue-driven workflow** — 모든 commit/PR 이 GitHub Issue 와 1:1
3. **GitHub 인프라** — Labels / Milestones / Project board (Series/Track/Priority/Validation 커스텀 필드)
4. **PR/Issue templates** with priority/validation/importance fields
5. **3중 강제 layer** — memory(advisory) + git commit-msg hook(100% local) + GitHub Action(100% PR gate) + branch protection(100% main gate)
6. **Model-neutral agent surface** — `AGENTS.md` + `CODEX.md` + `CLAUDE.md`
7. **기존 kanban/노트 → issue** 마이그레이션 (선택)

**Why this exists**: 단순 프롬프트나 CLAUDE.md 만으론 긴 세션에서 망각 발생. Memory + hook + GitHub Action 3 layer 결합 시 Claude / 사용자 manual / 외부 contributor 누구도 우회 불가능. 새 프로젝트마다 매번 같은 셋업 반복하는 노동 제거.

---

## Args

- `$ARGUMENTS` — positional + flags:
  - **positional** `<name>` — `--kind=service --workspace=<path>` 호출 시 자식 service repo 이름. 예: `/setup --kind=service --workspace=$PWD cir-cti-fe`. 그 외 (workspace 부트스트랩 / standalone service) 에서는 위치 인자 X.
  - `--kind=workspace|service` — **mode dispatch** (default: `service`). `workspace` = master orchestrator repo (Single Project A 소유 + master skills install + agents 스캐폴딩 + 빈 service registry manifest). `service` = 단일 service repo 인프라 (기존 default).
  - `--workspace=<path>` — `--kind=service` 와 함께 쓸 때, 부모 workspace repo 의 절대 경로 (보통 `$PWD` — workspace dir 에서 호출). service repo 가 workspace 의 Single Project A 에 join + workspace 의 `.context/services.json` 에 등록. workspace 없으면 standalone service.
  - `--no-hooks` — git commit-msg hook 스킵 (advisory layer 만)
  - `--no-action` — GitHub Action 스킵
  - `--no-project` — GitHub Project board 스킵 (Issues/Milestones 만). `--kind=workspace` 에서는 거의 사용 안 함 (Project A 가 핵심).
  - `--migrate-kanban=<url>` — 기존 외부 kanban URL → 사용자에게 카드 list 받아 issue 일괄 생성

---

## Mode Dispatch

`--kind=workspace` 면 [Workspace Mode](#workspace-mode) 섹션으로, 아니면 [Service Mode](#service-mode--default) (기본) 로 진행한다.

| 항목 | Workspace mode | Service mode |
|---|---|---|
| 대상 | master orchestrator repo (application code X) | 단일 service repo (FE / BE / etc.) |
| 디렉토리 layout | sibling — `dev/<name>-workspace`, `dev/<name>-fe`, `dev/<name>-be` 형제 | standalone 또는 workspace 의 sibling 으로 추가 |
| GitHub Project | **자체 소유** (Single Project A 모델) — sibling service repos 가 join | workspace 가 있으면 부모 Project A 에 join, 없으면 자체 Project |
| Master workflow skills (`/cross-review`, `/issue`, `/milestone`, `/release`, `/hotfix`, `/setup`) | install (workspace = master agent home) | install X (workspace 가 master) |
| Codex surface | `AGENTS.md` + `CODEX.md` workspace variant + `scripts/codex-workflow.ps1` | `AGENTS.md` + `CODEX.md` service variant + `scripts/codex-workflow.ps1` |
| `.claude/agents/` | base subagent 정의 스캐폴딩 (frontend-dev / backend-dev / infra-dev) | X |
| `.context/services.json` (service registry manifest) | empty array 로 생성 — 후속 `/setup --kind=service --workspace=<path>` 가 entry 추가 | X (자기 자신만) |
| `.context/plan.json` + `milestones/` | 생성 (master 가 read) | optional (workspace 가 있으면 부모가 manage) |
| Application code | X | O (실제 BE/FE) |

**Single Project A 모델**: 한 vertical (예: cir-cti) 의 모든 sibling repo 들이 *하나의* GitHub Project 를 공유. workspace 가 Project owner. 자식 service 가 add 될 때 부모 Project number 를 manifest 에서 lookup → 그 Project 에 join.

---

## Workspace Mode

`--kind=workspace` 일 때의 13 phase. 끝나면 빈 service registry + 생성된 Project A + master skills/agents 를 가진 workspace repo 가 준비됨. **이 모드는 service repo 를 생성하지 않는다** — sibling service 추가는 후속 `/setup --kind=service --workspace=<path>` 호출.

> Service Mode 와 공유되는 phase 는 명시적으로 참조 (예: `WS-9 — Service Mode Phase 4 와 동일`). 중복 작성 피한다.

### Phase WS-0 — Pre-flight

```bash
# 1. 빈 디렉토리 또는 기존 git repo
WORKSPACE_DIR="$PWD"
if [ -d ".git" ]; then
  echo "✓ Existing git repo — workspace 인프라를 추가"
elif [ -z "$(ls -A)" ]; then
  echo "✓ Empty dir — 새 workspace 부트스트랩 (`gh repo create --clone` 또는 `git init` 필요)"
else
  echo "❌ Non-git, non-empty dir. workspace 부트스트랩은 빈 dir 또는 기존 repo 에서만."
  exit 1
fi

# 2. gh CLI 인증 + project scope (Workspace mode 는 Project A 필수 → project scope 필수)
gh auth status 2>&1 | grep -q "Logged in" || { echo "❌ gh CLI 로그인 필요"; exit 1; }
gh auth status 2>&1 | grep -q "project" || { echo "❌ project scope 필요. 'gh auth refresh -s project' 후 재시작"; exit 1; }

# 3. Sibling 가능성 체크 — workspace dir 의 parent 가 dev/ 또는 유사 base 인지
PARENT=$(dirname "$WORKSPACE_DIR")
echo "✓ Sibling base: $PARENT (자식 service repos 가 여기에 추가될 것)"
```

### Phase WS-1 — Interactive Q&A

`AskUserQuestion` 으로 의미 단위 그룹화. 한 번에 다 묻지 말 것.

**Q1 — Workspace 정체성**
- workspace 이름 (예: `cir-cti-workspace` — 보통 `<vertical>-workspace` 컨벤션)
- 1-liner (예: `cir-cti — OpenCTI clone for threat intelligence`)
- GitHub OWNER (user 또는 org)

**Q2 — Sibling base & service repos 계획**
- sibling base dir (default: `dirname $PWD`, 예: `~/Documents/dev/`)
- 계획된 sibling service repo 이름 list (manifest 등록만, gh create X)
  - 예: `cir-cti-fe`, `cir-cti-be`, `cir-cti-scanner`
- 각 service 의 role 힌트 (`frontend|backend|infra|cli|...`)

**Q3 — 시리즈 정체성** (Service Mode Q3 와 동일 — 3+ 시리즈 정의)

**Q4 — 현재/다음 milestone** (Service Mode Q4 와 동일)

**Q5 — 강제 layer** (Service Mode Q5 와 동일)

**Q6 — 마이그레이션** (Service Mode Q6 와 동일, optional)

### Phase WS-2 — Workspace repo skeleton

```bash
# 빈 dir 면 gh repo create + clone
if [ ! -d ".git" ]; then
  gh repo create "$OWNER/$WORKSPACE_NAME" --private --description "$ONE_LINER" --clone
  cd "$WORKSPACE_NAME"
fi

# .gitignore + README
cat > .gitignore <<EOF
.claude/settings.local.json
.claude/hooks/.todo-state.json
.claude/hooks/.project-cache.json
.claude/hooks/sync.log
.claude/hooks/post-commit.log
node_modules/
.DS_Store
EOF

[ -f README.md ] || cat > README.md <<EOF
# $WORKSPACE_NAME

$ONE_LINER

This is a **master workspace** — orchestrator for sibling service repos. See \`.context/services.json\` for the registry.
EOF
```

### Phase WS-3 — `.context/` 스캐폴딩

```bash
mkdir -p .context/milestones

# plan.json (index)
cat > .context/plan.json <<EOF
{
  "\$usage": "Plan INDEX. master 가 세션 시작 시 load. 상세 milestone scope/issues 는 .context/milestones/v<X.Y>.x.json.",
  "version": "$CURRENT_MILESTONE",
  "lastUpdated": "$(date +%Y-%m-%d)",
  "currentMilestone": "$CURRENT_MILESTONE",
  "lastReleased": null,
  "milestones": {
    "$CURRENT_MILESTONE": { "status": "in_progress", "identity": "$CURRENT_IDENTITY", "file": "milestones/$CURRENT_MILESTONE.json" },
    "$NEXT_MILESTONE": { "status": "planned", "identity": "$NEXT_IDENTITY", "file": "milestones/$NEXT_MILESTONE.json" }
  }
}
EOF

# milestone files (current + next, scope 는 후속 /milestone 으로 codex dialog 디자인)
for ms in "$CURRENT_MILESTONE" "$NEXT_MILESTONE"; do
  cat > ".context/milestones/${ms}.json" <<EOF
{
  "version": "${ms/v/v}.0",
  "milestoneIdentity": "[Q4 답 — $ms 의 정체성]",
  "status": "$(if [ "$ms" = "$CURRENT_MILESTONE" ]; then echo in_progress; else echo planned; fi)",
  "createdAt": "$(date +%Y-%m-%d)",
  "branches": [],
  "scope": "TBD — /milestone $ms 로 codex dialog 디자인 필요",
  "issues": [],
  "decisions": [],
  "codeReviews": {},
  "releaseTag": null,
  "completedAt": null
}
EOF
done

# context.json — workspace 정체성 + 관련 인프라 manifest
cat > .context/context.json <<EOF
{
  "name": "$WORKSPACE_NAME",
  "kind": "workspace",
  "description": "$ONE_LINER",
  "owner": "$OWNER",
  "siblingBase": "$SIBLING_BASE",
  "infraServices": []
}
EOF

# services.json — empty service registry manifest (minimal schema)
cat > .context/services.json <<EOF
{
  "\$schema": "minimal service registry. /setup --kind=service --workspace=<path> 가 entry 추가.",
  "services": []
}
EOF
```

**Manifest schema (minimal)**:
```json
{
  "services": [
    {
      "name": "cir-cti-fe",
      "gh": "owner/cir-cti-fe",
      "role": "frontend",
      "localPath": "../cir-cti-fe",
      "status": "registered"
    }
  ]
}
```

`status` 값:
- `registered` — 이름만 등록, gh repo / local clone 없음
- `created` — gh repo 생성 완료, local clone X
- `cloned` — local clone 존재 (정상 작업 상태)

### Phase WS-4 — Memory feedback files

`templates/memory/` 의 6 파일을 `~/.claude/projects/<project-encoded-path>/memory/` 또는 workspace `.claude/memory/` 에 복사:

1. `feedback-version-series-identity.md` — Q3 답 채워서
2. `feedback-cross-version-fix-branching.md`
3. `feedback-branch-naming-version-suffix.md`
4. `feedback-issue-driven-workflow.md`
5. `feedback-plan-vs-issue-source-of-truth.md`
6. `feedback-commit-as-in-progress-trigger.md`

**추가 (workspace 전용)** — 새로 작성:

**`feedback-master-workspace-orchestration.md`**:
```markdown
---
name: master-workspace 오케스트레이션
description: Workspace = master agent home. sibling service repos 작업은 subagent delegation (frontend-dev/backend-dev/...). Single Project A 모델 — workspace 가 Project 소유.
type: feedback
---

## 룰

1. **Workspace 에서 직접 service repo code 편집 X** — sibling service repo 의 code 변경은 *반드시* subagent (frontend-dev / backend-dev / infra-dev) delegation.
2. **Master 가 read 만** — workspace 에서 sibling repo 를 read 해서 컨텍스트 파악 OK. Edit/Write X.
3. **Subagent 호출 시 `additionalDirectories` 로 해당 sibling 추가** — agent 정의 또는 `.claude/settings.json` 에 ACL.
4. **Single Project A** — workspace 의 Project number 가 `.context/services.json` 에 (또는 `.claude/hooks/.project-cache.json`). 자식 service repo 의 issue 가 add 될 때 같은 Project 에 join.
5. **Cross-review 트리거 시점** — subagent "done" 보고 직후 master 가 `/cross-review --commit <sha>` 호출. subagent 자체가 self-review X.

## Why
- master 가 직접 sibling code 만지면 subagent context isolation 효과 X
- 한 vertical 의 모든 작업이 단일 Project A 에 모이지 않으면 cross-repo kanban 시야 끊김

## How to apply
- 사용자가 "FE 작업 좀" 발화 → master 는 frontend-dev subagent spawn
- 작업 결과는 sibling repo 의 commit. master 는 그 commit SHA 받아 cross-review
- 새 service repo 추가는 master 가 `/setup --kind=service --workspace=$PWD <name>` 호출 (직접 gh create X)
```

**MEMORY.md 인덱스 갱신**: 7 파일 한 줄씩 추가.

### Phase WS-5 — Agent instructions (`AGENTS.md`, `CODEX.md`, `CLAUDE.md`)

Workspace 는 Claude 전용 repo 가 아니라 **model-neutral master workspace** 여야 한다. 따라서 세 파일을 모두 생성한다:

- `AGENTS.md` — Codex/agent 공통 세션 부트스트랩 + workspace contract
  - 소스: `templates/codex-md/AGENTS.workspace.template.md`
- `CODEX.md` — Codex master 세션용 실행 가이드
  - 소스: `templates/codex-md/CODEX.workspace.template.md`
- `CLAUDE.md` — Claude Code skill/Agent Teams/View용 가이드
  - 아래 workspace 변종을 생성

Codex 는 Claude slash skill 을 직접 실행하지 않는다. 대신 `AGENTS.md`/`CODEX.md` 가 `.claude/skills/*/SKILL.md` 를 executable specification 으로 참조한다. 이후 공통 script 가 생기면 Claude skill 과 Codex command surface 는 그 script 를 호출하는 thin wrapper 로 유지한다.

Codex 가 issue/start/branch/commit/finish/release-check lifecycle 을 직접 실행할 수 있도록 공통 command 를 복사한다:

```bash
mkdir -p scripts
cp "$DEV_WORKSPACE/scripts/codex-workflow.ps1" scripts/codex-workflow.ps1
```

Service Mode Phase 3 의 5 섹션 + 다음 workspace-only 섹션 추가:

```markdown
## 이 repo 는 master workspace

이 repo 는 application code 가 아니라 **master orchestrator** 다. 실제 BE/FE/CLI 는 sibling repo 들 (`.context/services.json` 참조).

### Sibling layout
$SIBLING_BASE/
├── $WORKSPACE_NAME/        ← 여기
├── <service-1>/
├── <service-2>/
└── ...

### Master Workflow 4 phase

A. **Design** — milestone scope draft → `/milestone` skill 이 codex 와 dialog → 확정
B. **Execution** — issue 분석 → subagent (frontend-dev / backend-dev / ...) delegation → sibling repo 에서 작업
C. **Review** — subagent "done" → master 가 `/cross-review --commit <sha>` 자동 트리거 → critical fix loop
D. **Release** — milestone 완료 시 `/release vX.Y.0`

자세한 룰: `memory/feedback-master-workspace-orchestration.md`

### Sibling service repo 작업 룰

- **이 workspace 에서 sibling code 직접 편집 금지** — subagent delegation 필수
- Master 는 read-only context 수집만. 편집은 subagent
- 새 service 추가: `/setup --kind=service --workspace=$PWD <service-name>`
- service registry: `.context/services.json` (master 가 자동 갱신)

### Subagent routing (description-based auto-route)

`.claude/agents/*.md` 의 description 에 "MUST be invoked when ..." 패턴. master 가 작업 분석 → 매칭되는 subagent spawn.
```

### Phase WS-6 — Master workflow skills install

workspace 의 `.claude/skills/` 에 master 가 사용할 skill 들 복사. **이 skill 들은 sibling service repo 에는 install 하지 않는다** (workspace 만 master).

```bash
mkdir -p .claude/skills
for skill in cross-review issue milestone release hotfix setup upgrade-claude-setup; do
  # dev-workspace 의 reference impl 에서 복사 (또는 templates/claude-config/skills/)
  cp -r "$DEV_WORKSPACE/.claude/skills/$skill" .claude/skills/ 2>/dev/null \
    || cp -r "$DEV_WORKSPACE/templates/claude-config/skills/$skill" .claude/skills/
done
```

`/setup` 자체도 복사 — workspace 가 자식 service 를 추가할 때 자기 안에서 `/setup --kind=service` 호출 가능.

### Phase WS-7 — `.claude/agents/` 스캐폴딩 (template instantiation)

```bash
mkdir -p .claude/agents
```

Layer 2 templates 를 변수 치환해서 Layer 3 instance 로 deploy. **Templates 위치**: `templates/claude-config/agents/` (3 templates + README).

**사용자 Q&A 로 수집할 변수** (workspace mode 의 Phase WS-1 또는 별도 step 에서):

| 변수 | 설명 | 예 (cir-cti 기준) |
|---|---|---|
| `${WORKSPACE_NAME}` | workspace 이름 (suffix `-workspace` 없이) | `cir-cti` |
| `${FE_REPO_NAME}` / `${BE_REPO_NAME}` | service repo 이름 | `cir-cti-fe` / `cir-cti-be` |
| `${FE_REPO_PATH}` / `${BE_REPO_PATH}` | service repo 상대 경로 | `../cir-cti-fe` / `../cir-cti-be` |
| `${FE_STACK_KEYWORDS}` / `${BE_STACK_KEYWORDS}` | stack 설명 | `React/Vite/TS` / `Kotlin/Spring/GraphQL` |
| `${FE_BUILD_VERIFY}` / `${BE_BUILD_VERIFY}` | 검증 명령 | `npx tsc --noEmit && npx vite build` / `./gradlew build` |
| `${DB_MIGRATION_TOOL}` | 마이그레이션 도구 | `Flyway` |
| `${DOMAIN_NAME}` | 도메인 이름 | `CTI` |
| `${DOMAIN_KEYWORDS_UI}` / `${DOMAIN_KEYWORDS_API}` | trigger 키워드 | `UI / dashboard / page / component` / `API / endpoint / GraphQL schema / STIX schema` |
| `${DOMAIN_ENTITY_HINTS}` | BE 도메인 entity 예시 | `Indicator / Observable / Relationship (STIX 2.1)` |
| `${DOMAIN_REFERENCES}` | 외부 reference URL | `https://github.com/OpenCTI-Platform/opencti` |
| `${EXTRA_NOTES}` | 프로젝트 특화 주의 | (선택) |

**Deploy 절차**:

```bash
TEMPLATES_DIR="${DEV_WORKSPACE}/templates/claude-config/agents"
DEST=".claude/agents"

# 변수는 위 Q&A 에서 채워졌다고 가정 — envsubst 또는 sed 로 치환
for tpl in fe-developer be-developer infra-developer; do
  case "$tpl" in
    fe-developer)   out_name="frontend-dev.md" ;;
    be-developer)   out_name="backend-dev.md" ;;
    infra-developer) out_name="infra-dev.md" ;;
  esac
  envsubst < "$TEMPLATES_DIR/${tpl}.template.md" > "$DEST/${out_name}"
done
```

**Skip 옵션** — Q&A 에서 "FE 없음" / "BE 없음" 선택 시 그 template 만 skip. infra-dev 는 항상 deploy.

**Description 강도** — template 의 `description:` 라인 은 `MUST be invoked when ...` 패턴 + 구체 trigger 키워드 list. auto-routing 정확도가 여기서 결정됨. 변수 치환 후 description 이 그 프로젝트만의 독특한 trigger 가지도록.

**`additionalDirectories`** — Phase WS-6 의 settings.json deploy 시점에 `${FE_REPO_PATH}`, `${BE_REPO_PATH}` 가 들어감. subagent context 가 inherit (검증됨 — frontend-dev throwaway test).

**Layered Subagent Model 전체 설명**은 `templates/claude-config/agents/README.md` 참조 (Layer 1: generic role / Layer 2: stack template / Layer 3: project instance).

### Phase WS-8 — `.github/` templates

Service Mode Phase 4 와 동일 (PR template + 4 issue template + config.yml). workspace 자체 repo 에 install. 단 PR template 의 `Cross-repo impact` 섹션은 workspace 에서 핵심 — sibling service repo 영향 모두 체크.

### Phase WS-9 — Labels + Milestones

Service Mode Phase 5 와 동일 — workspace repo 자체에만 install. 자식 service repos 는 후속 `/setup --kind=service` 가 각자 repo 에 동일 label set 복제.

### Phase WS-10 — **Single Project A 생성**

```bash
PROJECT_NUM=$(gh project create --owner "$OWNER" --title "$WORKSPACE_NAME" --format json | jq -r '.number')
echo "✓ Project #$PROJECT_NUM created (https://github.com/users/$OWNER/projects/$PROJECT_NUM)"

# Custom fields
gh project field-create $PROJECT_NUM --owner "$OWNER" --name "Series" --data-type SINGLE_SELECT --single-select-options "$(IFS=,; echo "${SERIES[*]}")"
gh project field-create $PROJECT_NUM --owner "$OWNER" --name "Track" --data-type SINGLE_SELECT --single-select-options "frontend,backend,infra,docs,perf"
gh project field-create $PROJECT_NUM --owner "$OWNER" --name "Priority" --data-type SINGLE_SELECT --single-select-options "P0-critical,P1-high,P2-medium,P3-low"
gh project field-create $PROJECT_NUM --owner "$OWNER" --name "Validation Status" --data-type SINGLE_SELECT --single-select-options "Not Started,In Progress,Pending User Verification,Verified,Failed Validation,Released"

# Project number 를 services.json + context.json 에 기록
jq --arg n "$PROJECT_NUM" '. + {projectNumber: ($n | tonumber), projectOwner: "'$OWNER'"}' .context/services.json > .context/services.json.tmp \
  && mv .context/services.json.tmp .context/services.json
```

→ 후속 `/setup --kind=service --workspace=$PWD` 가 이 project number 를 lookup → service repo 의 issue 가 같은 Project 에 join.

### Phase WS-11 — Git hooks + Claude Code hooks + (옵션) GitHub Action

Service Mode Phase 7/8/10 와 동일 install:

- `.githooks/{commit-msg, post-commit}` (templates/githooks/)
- `git config core.hooksPath .githooks`
- `.claude/hooks/*` (check-commit-issue.sh, check-git-branch.sh, todowrite-issue-sync.sh, todowrite-issue-validate.sh, post-commit-board-sync.sh, bootstrap-project-cache.sh, check-no-raw-issue-create.sh)
- `.claude/settings.json` — PreToolUse/PostToolUse hooks 등록 (templates/claude-config/settings.template.json)
- `.claude/settings.local.json` — gitignored allow-list (templates/claude-config/settings-local.template.json)
- (strict 이상) `.github/workflows/pr-issue-check.yml` (Service Mode Phase 8)

### Phase WS-12 — Verification report + next steps

```
✅ /setup --kind=workspace 완료

생성된 workspace 인프라:
- repo: $OWNER/$WORKSPACE_NAME (sibling base: $SIBLING_BASE)
- .context/: plan.json + 2 milestones + services.json (empty)
- .claude/skills/: cross-review, issue, milestone, release, hotfix, setup (6)
- .claude/agents/: frontend-dev, backend-dev, infra-dev (base scaffolding)
- .claude/hooks/: 7 hooks (commit-issue, branch, todowrite-sync/validate, post-commit board, bootstrap, no-raw-issue)
- Memory feedback: 7 files (6 standard + master-workspace-orchestration)
- AGENTS.md / CODEX.md: Codex master workspace surface
- scripts/codex-workflow.ps1: Codex issue/start/branch/commit/finish/release-check command
- CLAUDE.md: service mode 5 섹션 + master workflow 4 phase + sibling rules
- .github/: PR template + 4 issue templates + (strict 이상) pr-issue-check action
- Labels / Milestones: workspace repo 자체에 install
- Single Project A: #$PROJECT_NUM (owner: $OWNER) — 자식 service repos 가 join 할 Project
- Git hooks: commit-msg + post-commit + core.hooksPath=.githooks

Service registry: 비어있음 (`.context/services.json:services = []`).

## 다음 단계 (master 가 채워야 함)

1. **첫 sibling service repo 추가** — 각 service 마다:
   ```
   cd $SIBLING_BASE
   /setup --kind=service --workspace=$WORKSPACE_DIR <service-name>
   ```
   이 호출이:
   - sibling dir 에 service repo 부트스트랩 (gh repo create + .claude/.github/hooks)
   - workspace 의 .context/services.json 에 entry 추가
   - service repo 의 issue 가 Single Project A (#$PROJECT_NUM) 에 join

2. **첫 milestone codex dialog** — 현재 milestone scope 확정:
   ```
   /milestone $CURRENT_MILESTONE
   ```
   codex exec 와 dialog 통해 issues / dependencies / 추정 draft → 사용자 confirm → milestone 파일 채움.

3. **GitHub branch protection** (manual, UI):
   - $OWNER/$WORKSPACE_NAME → Settings → Branches → Add rule on `main`
   - Require PR + status check (pr-issue-check) + linear history + no force push

4. **첫 issue 생성** — `/issue <description>` 또는 milestone codex dialog 가 일괄 생성
```

---

## Service Mode — default

`--kind=service` (또는 flag 생략) 일 때의 phase 들. workspace 가 있으면 (`--workspace=<path>` flag) 부모 Project A 에 join, 없으면 standalone.

### Workspace-aware variant (`--workspace=<path>`)

자식 service repo 부트스트랩 모드. workspace mode 가 만든 인프라를 상속하고, 신규 Project 생성하는 대신 부모 Project A 에 join. workspace dir 에서 호출 권장 — 예: `cd ~/Documents/dev/cir-cti-workspace; /setup --kind=service --workspace=$PWD cir-cti-fe`.

**Pre-conditions** (verify Phase 0 전):
- `$WS_PATH` 디렉토리 존재 + git repo
- `$WS_PATH/.context/services.json` 존재 + 안에 `projectNumber` field
- `$WS_PATH/.context/context.json` 의 `kind == "workspace"` (안전 검사 — service repo 를 workspace 로 오인 방지)

**Sibling path 결정**:
```bash
SIBLING_PATH="$(dirname "$WS_PATH")/$SERVICE_NAME"
# 예: WS_PATH=/Users/x/dev/cir-cti-workspace, SERVICE_NAME=cir-cti-fe
#  → SIBLING_PATH=/Users/x/dev/cir-cti-fe
```

**Sibling 상태 분기** (Phase 0.5):
- `$SIBLING_PATH/.git` 존재 → 그대로 사용 (in-place install). cd 해서 진행.
- `$SIBLING_PATH` 존재 + 비어있음 → `gh repo create $OWNER/$SERVICE_NAME --private --clone` (or `git init`)
- `$SIBLING_PATH` 존재 + 비어있지 않음 + git X → **에러**, 사용자가 정리해야 함
- `$SIBLING_PATH` 부재 + gh 에 repo 존재 → `gh repo clone $OWNER/$SERVICE_NAME $SIBLING_PATH`
- `$SIBLING_PATH` 부재 + gh 에도 repo 없음 → `gh repo create $OWNER/$SERVICE_NAME --private --clone` (parent dir 로 cd 먼저)

**Phase 변경 매트릭스** (standalone 대비):

| Phase | Standalone | --workspace=<path> |
|---|---|---|
| 0 — Pre-flight | git repo / origin 확인 | + $WS_PATH validate (위 Pre-conditions). + Phase 0.5 (sibling 분기). 끝나면 `cd $SIBLING_PATH` |
| 1 — Q&A | 6 questions Q1-Q6 | **service-only Q&A**: 이름 (positional arg 또는 ask) / role (frontend/backend/infra/cli/...) / stack 힌트 (선택). 시리즈 / milestone / 강제 layer 는 workspace 에서 상속 (`cat $WS_PATH/.context/plan.json`) |
| 2 — Memory | 5 files 작성 | **SKIP** — 부모 workspace memory 가 source of truth. 자식 service repo 는 자체 memory 디렉토리 X |
| 3 — Agent instructions | full `CLAUDE.md` | **service-flavor** `AGENTS.md` + `CODEX.md` + `CLAUDE.md`: "이 repo 는 service repo, master 는 $WS_PATH" + commit/issue 컨벤션 + "구조/마일스톤 결정은 workspace 에서". 시리즈 정체성 표는 workspace 에서 복사 |
| 4 — .github/ templates | PR + 4 issue | 동일. **Cross-repo impact** 섹션에 workspace + sibling services 자동 채움 |
| 5 — Labels + Milestones | 자기 repo install | 동일 — service repo 자체에도 동일 label set + 부모와 같은 milestone (cross-repo issue mirroring) |
| 6 — Project create | 신규 Project 생성 | **SKIP**. 대신 `$WS_PATH/.context/services.json` 에서 `projectNumber` + `projectOwner` 읽어 `.claude/hooks/.project-cache.json` 채움. issue 생성 시 자동으로 그 Project 에 join. |
| 7 — commit-msg hook | install | 동일 |
| 8 — GitHub Action | install (strict 이상) | 동일 |
| 9 — Branch protection | manual 가이드 | 동일 |
| 10 — Claude hooks | install | 동일 — 단 bootstrap-project-cache.sh 가 부모 workspace 의 projectNumber/owner 사용 |
| 11 — Kanban 마이그레이션 | optional | **SKIP** (workspace 책임) |
| 12 — Verification | 자기 repo 요약 | + workspace `.context/services.json` 에 entry 추가 + workspace 에서 commit (아래 참조) |

**Cross-repo manifest write** (Phase 12 의 핵심 — 부모 workspace 갱신):

```bash
# 부모 workspace 의 services.json 에 entry 추가, 거기서 commit
cd "$WS_PATH"

# entry 가 이미 있으면 status 만 갱신, 없으면 push
node -e '
  const fs = require("fs");
  const path = ".context/services.json";
  const m = JSON.parse(fs.readFileSync(path));
  const name = process.env.SERVICE_NAME;
  const existing = m.services.findIndex(s => s.name === name);
  const entry = {
    name,
    gh: process.env.OWNER + "/" + name,
    role: process.env.ROLE,
    localPath: "../" + name,
    status: "cloned"
  };
  if (existing >= 0) m.services[existing] = entry;
  else m.services.push(entry);
  fs.writeFileSync(path, JSON.stringify(m, null, 2) + "\n");
' 

git add .context/services.json
git commit -m "chore(services): register $SERVICE_NAME ($ROLE) — Refs #<workspace-tracking-issue>"
```

→ 이후 master agent 가 workspace 세션 시작 시 services.json read → sibling 의 `localPath` 가 자동으로 subagent `additionalDirectories` 에 추가됨 (master 가 `.claude/settings.json` 갱신, 또는 agent frontmatter 동적 보강).

**Workspace 안 issue 와의 관계**:
- 자식 service repo 의 issue 는 자기 repo 에서 `gh issue create` 로 생성 (자기 milestone + labels)
- 자동으로 Single Project A 에 join (project number 가 hook cache 에 있어서 todowrite-issue-sync.sh 가 mapping)
- 한 user-visible 의미 단위가 multi-repo 변경 → workspace 에 master issue + 각 service repo 에 자식 issue (cross-reference)

---

### Phase 0 — Pre-flight checks

순서대로 실행하고 실패하면 사용자에게 알림 + 멈춤.

```bash
# 1. git repo 확인
git rev-parse --git-dir > /dev/null 2>&1 || { echo "❌ Not a git repo. cd into a repo first."; exit 1; }

# 2. gh CLI 인증 + 필요한 scope
gh auth status 2>&1 | grep -q "Logged in" || { echo "❌ gh CLI not logged in. Run: gh auth login"; exit 1; }
gh auth status 2>&1 | grep -q "project" || {
  echo "⚠ gh token 에 project scope 없음. project board 설정 위해 필요:"
  echo "  사용자가 먼저 실행: gh auth refresh -s project"
  echo "  완료 후 /setup 재시작"
  # --no-project 플래그 있으면 계속, 없으면 멈춤
}

# 3. remote origin 확인 (issue 생성 위해 필요)
ORIGIN=$(git remote get-url origin 2>/dev/null) || { echo "❌ origin remote 없음. git remote add origin ..."; exit 1; }
OWNER=$(echo "$ORIGIN" | sed -E 's|.*[:/]([^/]+)/[^/]+$|\1|' | sed 's/\.git$//')
REPO=$(echo "$ORIGIN" | sed -E 's|.*/([^/]+)$|\1|' | sed 's/\.git$//')
echo "✓ Repo: $OWNER/$REPO"
```

---

### Phase 1 — Interactive Q&A (사용자 결정 필요)

`AskUserQuestion` 으로 다음을 묻고 답을 변수에 저장. 한 번에 모두 묻지 말고 의미 단위로 그룹화.

### Q1: 프로젝트 정체성

```
프로젝트 이름과 한 줄 설명은? (예: "CIR Forensic AI — 클라우드 포렌식 분석 플랫폼")
```

### Q2: Multi-repo 여부

```
이 프로젝트가 단일 repo 인가, multi-repo 인가?
- single — 이 repo 만
- multi — 추가로 BE / Container / CDK / dashboard 등 여러 repo
  → 각 repo 의 OWNER/NAME 을 모두 입력 (한 줄에 하나)
```

→ multi 면 모든 repo 에 동일 인프라 (labels/milestones/templates) 복제.

### Q3: 시리즈 정체성

```
이 프로젝트의 minor 버전 시리즈 정체성을 정의. 각 시리즈는 한 가지 정체성만 가짐.
3 개 이상 정의 권장 (현재 + 다음 + 그 다음 메이저 트랙):

예시:
  v0.X.x = 백엔드 코어 기능
  v0.Y.x = 프론트엔드 UX 개선
  v0.Z.x = 성능 overhaul

당신 프로젝트의 시리즈:
- v0.?.x = ?
- v0.?.x = ?
- v0.?.x = ?
```

→ 시리즈 정체성을 memory 에 기록 + CLAUDE.md 에 인용 + label `series:v0.X.x` 자동 생성.

### Q4: 현재 진행 / 다음 milestone

```
현재 진행 중 / 다음 release milestone:
- 현재 활성: v0.?.? (in progress 인 작업이 들어갈 milestone)
- 다음: v0.?.? (계획 중)
- 그 다음: v0.?.? (장기)

각 milestone 의 한 줄 description (사용자 release notes 기반).
```

→ milestone 일괄 생성.

### Q5: 강제 layer 수준

```
어느 강제 layer 까지 도입?
- minimal — memory + CLAUDE.md + PR/Issue template (advisory only)
- standard — minimal + git commit-msg hook (local 100% 강제, 모든 contributor)
- strict — standard + GitHub Action (PR issue-link 검증) + branch protection 가이드
- paranoid — strict + Claude Code Hook (PreToolUse on Bash for git commit, harness 차원)
```

→ 사용자 선택에 따라 Phase 6+7 skip 여부 결정.

### Q6: 기존 칸반/노트 마이그레이션

```
기존에 외부 kanban/노트/spreadsheet 에 작성한 작업 list 가 있나?
- yes — 카드 내용 붙여넣기 (한 줄 = 한 카드, 컬럼 헤더 = milestone 힌트)
- no — 빈 milestone 으로 시작
```

→ yes 면 사용자 입력 파싱 → issue 일괄 생성. 컬럼명에서 milestone 추론, 항목 내용에서 priority/series 추론. 모호한 건 사용자에게 재질문.

---

### Phase 2 — Memory feedback 4 + 1 건 작성

사용자 home 의 `~/.claude/projects/<project-encoded-path>/memory/` 에 (또는 프로젝트 `.claude/memory/`) 4 + 1 파일 생성. 내용은 [Phase 1 답] 으로 채움.

**파일 1**: `feedback-version-series-identity.md`
```markdown
---
name: 버전 시리즈 정체성
description: 각 minor 시리즈 = 한 가지 정체성. 정체성 다른 작업은 다른 시리즈로 분리.
type: feedback
---

각 minor 시리즈는 **한 가지 정체성** 만 가진다.

## 현재 확정된 시리즈
| 시리즈 | 정체성 | 상태 |
|---|---|---|
| v0.X.x | [Q3 답] | [Q4 답] |
| v0.Y.x | [Q3 답] | [Q4 답] |
| v0.Z.x | [Q3 답] | [Q4 답] |

## Why
정체성 섞이면 release notes / hotfix 분기 / kanban 그루핑 / 사용자 커뮤니케이션
모두 혼란. minor = 한 정체성 = release artifact 한 묶음 (changelog 1줄 요약 가능).

## How to apply
- 작업 시작 시 어느 시리즈 정체성에 속하는지 먼저 판단
- 다른 시리즈 정체성이면 feedback-cross-version-fix-branching.md 룰 따라 hotfix 분기
- 새 minor 시리즈 진입 시 정체성을 plan.json + 이 메모리에 둘 다 명시 (사후 정의 금지)
- 정체성 모호한 작업은 사용자에게 명시적 질문, 추측 금지
```

**파일 2**: `feedback-cross-version-fix-branching.md`
```markdown
---
name: 다른 시리즈 fix 발견 시 hotfix 분기
description: 작업 중 다른 시리즈/이전 버전 fix 발견 시 hotfix 분기 + 양쪽 머지.
type: feedback
---

## 룰

### ❌ 금지: 현재 작업 브랜치에 그냥 추가 (release scope mixed)

### ✅ 옵션 A — 다른 시리즈 fix
```
현재: v0.6.3-edit-toolbar (workspace 작업)
발견: v0.5.3 의 회귀

→ git stash
→ git checkout main && git pull
→ git checkout -b vX.Y.Z-hotfix  (4 repo 동명, no `feature/` prefix)
→ fix → commit (Refs/Closes #N) → push
→ 검증 → main merge --no-ff + tag vX.Y.Z-hotfix
→ 현재 작업 브랜치로 돌아와 main merge (rebase 또는 merge)
→ git stash pop → 작업 계속
```

### ✅ 옵션 B — 같은 시리즈 작은 fix
- 현재 작업에 흡수 OK (단 commit 분리)

### ✅ 옵션 C — 같은 시리즈 큰 fix
- 현재 멈추고 minor 버전 올림 (v0.5.4 → v0.5.5)
```

**파일 3**: `feedback-branch-naming-version-suffix.md`
```markdown
---
name: 브랜치/태그 컨벤션 — semantic suffix
description: hotfix/stable 등 부가 트랙은 patch number bump 대신 vX.Y.Z-{suffix}. 브랜치명=태그명 1:1.
type: feedback
---

부가 트랙 (hotfix, stable, RC 등) 브랜치/태그는 **semantic suffix**:

- ✅ `v0.5.3-hotfix` (브랜치) → `v0.5.3-hotfix` (태그)
- ✅ `v0.5.3-stable` (worktree 안정 트랙)
- ✅ `v0.5.4-rc1` (release candidate)
- ❌ `feature/v0.5.3-hotfix` (feature/ prefix 금지)
- ❌ `v0.5.3.1` (4-segment patch number 금지 — semver 적으로 정식 release 카운트로 보임)

## Maintenance branch (multi-train 패턴)

semver 는 train-local 버전 증가만 보장. global 시간순 monotonic 은 보장 X.
업계 표준 (Node.js LTS / Linux kernel / Python 3.11 vs 3.12).

```
main                       = highest 시리즈 head
release-0.5                = v0.5.x long-lived 유지보수
release-0.6                = v0.6.x long-lived
release-0.7                = v0.7.x long-lived
```

각 train 에서 hotfix/feature → 그 train 의 다음 patch tag (v0.5.5, v0.7.8 등).
v0.7.8 이 v0.9.0 *후*에 나오는 것 = 정상. train 별로 독립 timeline.
```

**파일 4**: `feedback-issue-driven-workflow.md`
```markdown
---
name: Issue-driven workflow — Plan ↔ Issue 1:1 자동 sync
description: 모든 user-visible 의미 단위 = GitHub Issue 1개. TodoWrite 항목은 #N 컨벤션 + PostToolUse hook 으로 Project Status 자동 동기화. /issue 는 ad-hoc only. 검증 실패 시 reopen.
type: feedback
---

## Plan ↔ Issue 1:1 (핵심 모델)

> **모든 user-visible 의미 단위 작업 = GitHub Issue 1개.** TodoWrite plan 항목 모두 issue 와 매핑되어야 함. issue 없는 todo / todo 없는 작업 0%. 내부 sub-step (코드 디테일) 은 issue 가 아니라 commit msg 에.

### Granularity

| 단위 | Issue? | 비고 |
|---|---|---|
| 사용자에게 보이는 의미 단위 | ✅ 1 issue | 보통 1~수 commit |
| 그 issue 안의 sub-step | ❌ todo + commit msg | issue X |
| ad-hoc out-of-plan idea | ✅ 1 issue (`/issue`) | 현재 plan 과 별도 |
| Phase 전체 | ❌ milestone 1개 | 안에 issue N |

### TodoWrite content 컨벤션 (절대)

모든 TodoWrite 항목 형식: `#N 작업명` (예: `#42 PreviewBlock transform 색상`)
- `#N` = 이미 생성된 GitHub Issue 번호
- PostToolUse hook 이 parsing → Project board "Status" 자동 sync
- prefix 없는 todo: hook 이 무시 + warning

### Plan → Issue 자동 흐름

1. 작업 받으면 user-visible 단위 분해
2. 각 단위마다 즉시 `gh issue create` (현재 active milestone)
3. 받은 issue 번호로 TodoWrite plan: `#N 작업명`
4. todo `in_progress` 변경 → hook 자동 Status="In Progress"
5. 작업 완료 → commit `Closes #N` (todo `completed` 는 close trigger 아님)
6. PR merge → GitHub 자동 close

### Status sync hook

`.claude/hooks/todowrite-issue-sync.sh` (PostToolUse on TodoWrite):
- todo `pending → in_progress`: Project Status="In Progress"
- 다른 전이는 무시
- settings.json 등록 (Phase 10)

### 검증 실패 → Reopen (별도 issue X)

검증에서 회귀/실패 발견 시:
1. **새 issue 만들지 X**
2. `gh issue reopen #N`
3. Project Status="Failed Validation" (custom option 필요)
4. 다시 fix → commit `Closes #N` (재검증 통과 시 또 close)

Trigger: 사용자 "검증 실패", "회귀", "다시 안 됨" 발화 + Claude 가 closed issue 후보 매칭 → confirm 후 reopen.

## /issue skill 의 역할 (ad-hoc only)

자동 plan 분해와 헷갈리지 말 것. `/issue` 는 **현재 plan 무관한 추가 idea** 시에만:

**사용자 발화 trigger** (Claude 가 감지 시 멈추고 `/issue` 제안):
- `이것도`, `별도로 빼서`, `다음에 하자`, `근데 이거는`, `참고로 ~도 이상`, `같이 좀`, `~도 추가`, `나중에 ~도`

**작업 중 발견 trigger**:
- 다른 파일/도메인의 out-of-scope 회귀
- 코드 `// TODO` 가 별도 task
- 회귀가 *다른 시리즈* release 결과 → `/hotfix` 제안 (`/issue` 아님)

## /milestone 자동 trigger (scope 성장 시)

**Trigger 패턴**:
- 단일 milestone 안에서 ≥X 시간 / ≥Y commit 누적
- 사용자 발화: `다음 시리즈`, `v0.X.Y 부터`, `새 phase 로`
- plan 짜다 sub-issue ≥5 식별, 같은 단위
- 현재 milestone 이 `lastReleased` 인데 새 작업 시작

**Ask 패턴** (`AskUserQuestion`):
```
이 작업은 현재 milestone $CURRENT scope 를 넘는 것 같습니다.
- 현재 milestone 에 그대로
- 다음 milestone $NEXT 에 issue 생성 후 backlog
- 새 milestone $PROPOSED 로 분리 → /milestone 호출
```

## Commit / PR

- 모든 commit 에 `Refs #N` / 마지막은 `Closes #N`
- 예외 X — chore commit 도 issue 묶어서 close
- Multi-repo: 각 repo 에 동일 title issue + cross-reference
- PR body 에 `Closes #N` 무조건

## Claude 셀프 체크리스트 (매 turn)

1. 작업 지시 받음 → user-visible 단위 분해 → 각각 `gh issue create` → TodoWrite (`#N 작업명`)
2. todo `in_progress` → hook 자동 Status sync (수동 X)
3. 모든 commit 에 `Refs #N` / 마지막 `Closes #N`
4. ad-hoc idea trigger 잡으면 → 멈추고 `/issue` 제안
5. scope 성장 감지 → milestone trigger ask
6. 검증 실패 보고 → 새 issue X, reopen + Status="Failed Validation"

## 강제 layer
| Layer | 강제력 | 도입 단계 |
|---|---|---|
| memory + CLAUDE.md | advisory (Claude 망각 가능) | minimal |
| PR/Issue template | UI prompt | minimal |
| .githooks/commit-msg | local 100% (모든 contributor) | standard |
| GitHub Action pr-issue-check | PR merge gate 100% | strict |
| GitHub branch protection | main push gate 100% | strict (manual settings) |
| Claude Code PreToolUse hook (commit issue check) | harness 차원 100% | paranoid |
| Claude Code PostToolUse hook (todo→issue Status sync) | harness 차원 자동 sync | paranoid |
```

**파일 5** (선택, multi-repo 면): `feedback-plan-vs-issue-source-of-truth.md`
```markdown
---
name: plan.json vs GitHub Issue source of truth
description: Task = Issue. Phase = Milestone. 시리즈 정체성 = memory. plan.json 은 manifest only.
type: feedback
---

| 종류 | Source of truth |
|---|---|
| Task / commit 단위 작업 | GitHub Issue |
| Phase / 시리즈 묶음 | GitHub Milestone |
| 시리즈 정체성 | memory/feedback-version-series-identity.md |
| 다른 시리즈 fix 룰 | memory/feedback-cross-version-fix-branching.md |
| 릴리즈된 phase 1줄 요약 | memory/plan-archive-released.md |
| 릴리즈 detail | git tag + git log |
| 아키텍처 결정 / 절대 규칙 | CLAUDE.md + memory |
| API 계약 / 공유 타입 | .context/integrated-context.json (변경은 issue 워크플로) |
| 현재 시리즈 manifest | .context/plan.json (~50 라인 manifest only) |

plan.json 의 task-level detail 은 모두 issue 로 이전. plan.json 은 offline /
GitHub-down 상황 대비 + Claude 시작 시 빠른 컨텍스트 로드용 manifest.
```

**MEMORY.md 인덱스 갱신**: 위 5 파일 한 줄씩 추가.

---

### Phase 3 — CLAUDE.md 자동 삽입

기존 `CLAUDE.md` 가 있으면 다음 5개 섹션을 추가 (없는 섹션만, 중복 X). 없으면 신규 생성.

### 새로 추가할 섹션

```markdown
### 커밋 컨벤션

- prefix: `feat:`, `fix:`, `refactor:`, `chore:`, `docs:`, `infra:`
- Co-Authored-By trailer 포함
- **모든 commit 에 GitHub Issue 참조 필수** — `Refs #N` (진행 중) 또는 `Closes #N` (완료). 예외 없음.

### Issue-driven workflow — Plan ↔ Issue 1:1 자동 sync (필수)

> 모든 user-visible 의미 단위 = GitHub Issue 1개. TodoWrite plan 항목은 모두 issue 와 매핑. 자세한 룰: memory/feedback-issue-driven-workflow.md.

**Granularity**:
- user-visible 의미 단위 = 1 issue
- 그 안의 sub-step = todo + commit msg 만 (issue X)
- ad-hoc out-of-plan = 별도 1 issue (`/issue` skill)
- Phase 전체 = 1 milestone

**TodoWrite content 컨벤션**:
- 모든 todo 형식: `#N 작업명` (예: `#42 PreviewBlock 색상`)
- `#N` = GitHub Issue 번호
- PostToolUse hook (`.claude/hooks/todowrite-issue-sync.sh`) 이 Project "Status" 자동 sync

**Plan → Issue 자동 흐름**:
1. 작업 받으면 user-visible 단위 분해 → 각각 `gh issue create` (현재 active milestone)
2. 받은 #N 으로 TodoWrite plan
3. todo `in_progress` → hook 자동 Status="In Progress"
4. 완료 → commit `Closes #N` (close trigger)
5. PR merge → GitHub 자동 close

**검증 실패 → Reopen** (새 issue X): `gh issue reopen #N` + Status="Failed Validation". Trigger: "검증 실패", "회귀 났어", "다시 안 됨" 발화.

**`/issue` skill = ad-hoc out-of-plan only**:
- 발화 trigger: `이것도`, `별도로`, `다음에 하자`, `근데 이거는`, `~도 추가`
- 다른 시리즈 release 회귀 발견 → `/hotfix` 제안

**`/milestone` 자동 trigger** (scope 성장): 단일 milestone 안 ≥X 시간 / ≥Y commit, 사용자 `다음 시리즈/새 phase` 발화, sub-issue ≥5 클러스터 → `AskUserQuestion`: 현재 milestone 유지 / 다음 milestone 으로 / 새 milestone 분리

**Multi-repo**: 각 repo 에 동일 title 의 issue 생성 (또는 master issue + 각 repo 의 sub-issue reference)

**PR 생성 시**: PR body 에 `Closes #N` 무조건. PR template 자동 prompt.

### 버전 시리즈 정체성

각 minor 시리즈는 한 가지 정체성만 가진다. 현재 확정 (memory/feedback-version-series-identity.md):
- **v0.X.x** = [Q3 답]
- **v0.Y.x** = [Q3 답]
- **v0.Z.x** = [Q3 답]

작업이 어느 시리즈에 속하는지 시작 전 판단. 정체성 다른 작업이면 vX.Y.Z-hotfix 분기 (memory/feedback-cross-version-fix-branching.md).

### 다른 시리즈 fix 발견 시

> 현재 작업 브랜치에 섞지 않는다.

- ❌ 현재 작업 브랜치에 그냥 추가
- ✅ source 시리즈에서 hotfix 분기:
  ```
  현재 stash → main checkout → vX.Y.Z-hotfix 분기 (semantic suffix)
  → fix → main merge --no-ff + tag → 현재 작업 브랜치로 돌아와 main merge → stash pop
  ```
- ✅ 같은 시리즈 작은 fix 면 현재에 흡수 (commit 분리)
- ✅ 같은 시리즈 큰 fix 면 minor 버전 올림

### 릴리즈 ritual (매 릴리즈 반드시)

> 빼먹으면 stable 환경 깨짐.

1. 모든 milestone vX.Y.Z issue close 확인 (`gh issue list --milestone vX.Y.Z --state open`)
2. PR 생성 (`gh pr create` — body 에 changelog auto-generated from closed issues)
3. PR check 통과 (Action: pr-issue-check, CI tests, build verify)
4. 사용자 review/approve
5. `gh pr merge --no-ff` (main 머지)
6. `git tag vX.Y.Z`
7. (multi-repo + worktree 면) container retag + Caddy force-recreate + stable worktree 갱신
8. plan.json `currentSeries.lastReleased` 갱신 + memory/plan-archive-released.md 1줄 요약 추가
9. milestone close
```

---

### Phase 4 — `.github/` templates 생성

각 repo 에 다음 파일 생성. 멀티 repo 면 모든 repo 에 동일하게.

### `.github/pull_request_template.md`

```markdown
<!-- 모든 PR 은 GitHub Issue 와 1:1 매핑 (memory/feedback-issue-driven-workflow.md). -->

## Issue
<!-- 필수: PR 머지 시 자동 close. 여러 issue 면 각각 한 줄로. -->
Closes #

<!-- 부분 진행이거나 follow-up 이면 Refs #N -->
<!-- Refs # -->

## Series
<!-- 시리즈 정체성 확인. 다른 시리즈 fix 면 hotfix 분기 패턴. -->
- [ ] v0.X.x ([Q3 답])
- [ ] v0.Y.x ([Q3 답])
- [ ] v0.Z.x ([Q3 답])
- [ ] hotfix (`vX.Y.Z-hotfix` 브랜치 → main 머지 + tag)

## Priority
- [ ] P0 — critical (보안 / 사용자 차단 / 데이터 손실)
- [ ] P1 — high (사용자 워크플로 영향)
- [ ] P2 — medium (일반 기능 추가/개선)
- [ ] P3 — low (nice-to-have / refactor)

## Summary
<!-- 무엇을 / 왜. 1~3 bullet. 더 자세한 건 issue body 참조. -->
-

## Validation status
- [ ] 코드 변경 self-review 완료
- [ ] type-check / lint 통과
- [ ] build 성공
- [ ] 사용자 검증 시나리오 작성 (test plan 아래)
- [ ] 사용자 검증 통과 (release 전 필수)

## Test plan
<!-- 사용자가 검증할 방법. golden path + edge case. -->
- [ ]
- [ ]

## Cross-repo impact
<!-- multi-repo 프로젝트면 영향받는 repo 모두 체크. 양쪽 PR 링크. -->
- [ ] [repo 1]
- [ ] [repo 2]
- [ ] integrated-context 업데이트 필요

## Breaking changes
<!-- API 변경 / DB 마이그레이션 / protocol bump / 기존 데이터 영향. 없으면 "없음". -->
없음

## Release note (한 줄)
<!-- 사용자에게 보여줄 1줄 요약. changelog 자동 생성 input. -->


🤖 Generated with [Claude Code](https://claude.com/claude-code)
```

### `.github/ISSUE_TEMPLATE/bug.md`

```markdown
---
name: 🐛 Bug Report
about: 버그 / 회귀 발견 시
title: "[v0.X.Y] "
labels: ["bug"]
---

## 증상
<!-- 사용자가 본 것 / 재현 방법. 스크린샷 OK. -->


## 영향 범위
- [ ] [repo 1]
- [ ] [repo 2]

## Priority
- [ ] P0 — critical (보안 / 차단 / 데이터 손실)
- [ ] P1 — high (워크플로 영향)
- [ ] P2 — medium
- [ ] P3 — low

## Importance / Why this matters
<!-- 왜 fix 가 필요한지. 사용자 영향. -->


## 예상 근본 원인
<!-- 처음엔 모를 수 있음. 조사 후 업데이트. -->


## Fix 방향
<!-- 진단 후 채움. -->


## Validation status
- [ ] 재현 시나리오 명확
- [ ] 근본 원인 식별
- [ ] Fix 코드 작성
- [ ] type-check / build 통과
- [ ] 사용자 재현 검증
- [ ] 회귀 시나리오 (다른 케이스도 안 망가짐)

## 검증 시나리오
- [ ]
- [ ]
```

### `.github/ISSUE_TEMPLATE/feature.md`

```markdown
---
name: ✨ Feature
about: 신규 기능 / 기능 고도화
title: "[v0.X.Y] "
labels: ["feature"]
---

## Why
<!-- 왜 필요한지. 분석가/사용자 관점 1~2문장. -->


## What
<!-- 구체적으로 무엇을 만드는지. -->


## Series & Track
- [ ] v0.X.x ([Q3 답])
- [ ] v0.Y.x ([Q3 답])
- [ ] v0.Z.x ([Q3 답])

## Priority
- [ ] P0 — critical (사용자 차단 또는 데드라인)
- [ ] P1 — high (다음 릴리즈 핵심)
- [ ] P2 — medium (다음 릴리즈 포함 권장)
- [ ] P3 — low (nice-to-have)

## Importance / Justification
<!-- 왜 이 priority 인지. 분석가/사용자 가치 / 기술 부채 / 의존 관계. -->


## Scope
- [ ] [repo 1]
- [ ] [repo 2]
- [ ] integrated-context (API/타입 변경)

## Validation status
- [ ] 사양 / 디자인 confirmed
- [ ] 구현 완료
- [ ] type-check / lint / build 통과
- [ ] Acceptance criteria 통과
- [ ] 사용자 UAT 통과 (release 전)

## Acceptance criteria
- [ ]
- [ ]

## Out of scope
<!-- 같이 안 할 것. follow-up issue 로 분리. -->
-
```

### `.github/ISSUE_TEMPLATE/hotfix.md`

```markdown
---
name: 🚑 Hotfix
about: 릴리즈된 시리즈의 회귀 fix (vX.Y.Z-hotfix 분기 패턴)
title: "[vX.Y.Z-hotfix] "
labels: ["hotfix"]
---

## 회귀가 발생한 릴리즈
- 릴리즈 태그: `vX.Y.Z`
- 발견 시점:

## Priority
- [x] P0 (hotfix 는 default critical)

## 증상


## 근본 원인
<!-- 어느 commit / 어느 PR 에서 들어왔는지 git log/blame. -->


## Fix 방향


## 영향 범위
- [ ] [repo 1]
- [ ] [repo 2]

## Validation status
- [ ] 재현 시나리오 명확
- [ ] Fix 코드 작성
- [ ] build 통과
- [ ] 사용자 재현 검증
- [ ] 다른 시리즈 영향 없음 확인

## Release ritual
- [ ] `vX.Y.Z-hotfix` 브랜치 분기 (multi-repo 면 동명)
- [ ] commit + push
- [ ] 사용자 검증 시나리오 통과
- [ ] main `--no-ff` merge + tag `vX.Y.Z-hotfix`
- [ ] (worktree 패턴 있으면) container retag + stable 갱신
- [ ] 현재 작업 브랜치에도 main merge 반영

## 검증 시나리오
- [ ]
- [ ]
```

### `.github/ISSUE_TEMPLATE/chore.md`

```markdown
---
name: 🧹 Chore / Refactor / Docs
about: 기능 변경 X. 리팩토링 / 문서 / 빌드 / 의존성 / CI.
title: "[chore] "
labels: ["chore"]
---

## What


## Why
<!-- 사용자에게 직접 영향 없는 작업이라 동기 명시. -->


## Type
- [ ] refactor (동작 변경 없는 코드 정리)
- [ ] docs (문서 / README / CLAUDE.md / memory)
- [ ] build (Dockerfile / Gradle / Vite / CMake)
- [ ] deps (의존성 업그레이드)
- [ ] ci (GitHub Action / hook / template)
- [ ] convention (label / milestone / kanban 정리)

## Priority
- [ ] P1 — 다른 작업 차단
- [ ] P2 — 권장
- [ ] P3 — 시간 날 때

## Scope
- [ ] [repo 1]
- [ ] [repo 2]

## Validation
- [ ] 변경 후 build / test / type-check 통과
- [ ] 기존 동작 회귀 없음
```

### `.github/ISSUE_TEMPLATE/config.yml`

```yaml
blank_issues_enabled: false
contact_links:
  - name: 📋 Convention 참고
    url: https://github.com/[OWNER]/[REPO]/blob/main/CLAUDE.md
    about: Issue 작성 전 시리즈 정체성 / 브랜치 룰 / commit 컨벤션 확인.
```

---

### Phase 5 — Labels + Milestones (3 repo 면 모두)

```bash
# 공통 labels
for repo in $REPOS; do
  for label in \
    "bug:#d73a4a:" \
    "feature:#A2EEEF:" \
    "hotfix:#B60205:" \
    "chore:#EEEEEE:" \
    "docs:#0075ca:" \
    "api-contract:#FBCA04:Cross-repo API/타입 변경" \
    "P0-critical:#B60205:" \
    "P1-high:#D93F0B:" \
    "P2-medium:#FBCA04:" \
    "P3-low:#C2E0C6:" \
    ; do
    name="${label%%:*}"
    rest="${label#*:}"
    color="${rest%%:*}"
    desc="${rest#*:}"
    gh label create "$name" --repo "$OWNER/$repo" --color "${color#\#}" --description "$desc" 2>&1 | head -1
  done

  # 시리즈 labels (Q3 답으로)
  for series in [Q3 답 list]; do
    gh label create "series:$series" --repo "$OWNER/$repo" --color "0E8A16" --description "$identity" 2>&1 | head -1
  done

  # Track labels (선택)
  for track in forensic workspace perf infra docs; do
    gh label create "track:$track" --repo "$OWNER/$repo" --color "C2E0C6" 2>&1 | head -1
  done
done

# 공통 milestones (Q4 답)
for repo in $REPOS; do
  for ms in [Q4 답 list]; do
    title="${ms%%:*}"
    desc="${ms#*:}"
    gh api -X POST "repos/$OWNER/$repo/milestones" -f title="$title" -f description="$desc" 2>&1 | grep -E '"number"|"title"' | head -1
  done
done
```

---

### Phase 6 — GitHub Project + Custom fields

```bash
# Project 생성
PROJECT=$(gh project create --owner "$OWNER" --title "[Q1 답]" --format json | jq -r '.number')
echo "Project #$PROJECT created"

# Custom fields
gh project field-create $PROJECT --owner "$OWNER" --name "Series" --data-type "SINGLE_SELECT" --single-select-options "$(echo [Q3 답] | join ,)"
gh project field-create $PROJECT --owner "$OWNER" --name "Track" --data-type "SINGLE_SELECT" --single-select-options "forensic,workspace,perf,infra,docs"
gh project field-create $PROJECT --owner "$OWNER" --name "Priority" --data-type "SINGLE_SELECT" --single-select-options "P0-critical,P1-high,P2-medium,P3-low"
gh project field-create $PROJECT --owner "$OWNER" --name "Validation Status" --data-type "SINGLE_SELECT" --single-select-options "Not Started,In Progress,Pending User Verification,Verified,Released"
```

→ 사용자에게 "Project #X 에 'By Milestone' / 'By Series' / 'By Priority' board view 를 +New view 로 추가하라" 안내.

---

### Phase 7 — Git commit-msg hook (standard 이상)

각 repo 에 native git hook 또는 Husky 설정.

### Native git hook (의존성 0)

```bash
mkdir -p .githooks
cat > .githooks/commit-msg <<'EOF'
#!/bin/sh
# /setup 가 설치한 commit-msg hook — issue 참조 강제
# 자세한 룰은 memory/feedback-issue-driven-workflow.md

commit_msg=$(cat "$1")

# 합법적인 commit 형식:
# - Refs #N (진행 중)
# - Closes #N / Fixes #N / Resolves #N (마지막)
# - merge commits / revert commits 는 자동 통과
# - amend / rebase 도 통과
if echo "$commit_msg" | grep -qE "^(Merge|Revert)"; then
  exit 0
fi

if echo "$commit_msg" | grep -qE "(Refs|Closes|Fixes|Resolves) #[0-9]+"; then
  exit 0
fi

echo "❌ Commit message must reference a GitHub Issue."
echo "   - Use 'Refs #N' for in-progress commits"
echo "   - Use 'Closes #N' (or Fixes/Resolves) for the last commit"
echo ""
echo "   If you really need to bypass (rare), use --no-verify."
echo "   Convention: memory/feedback-issue-driven-workflow.md"
exit 1
EOF
chmod +x .githooks/commit-msg
git config core.hooksPath .githooks
```

→ commit 시점부터 issue # 없으면 reject.

---

### Phase 8 — GitHub Action (strict 이상)

`.github/workflows/pr-issue-check.yml`:

```yaml
name: PR Issue Reference Check
on:
  pull_request:
    types: [opened, edited, synchronize, reopened]
jobs:
  check:
    runs-on: ubuntu-latest
    steps:
      - name: Verify PR body has issue reference
        env:
          BODY: ${{ github.event.pull_request.body }}
        run: |
          if echo "$BODY" | grep -qE "(Closes|Fixes|Resolves|Refs) #[0-9]+"; then
            echo "✅ PR references an issue"
            exit 0
          else
            echo "::error::PR body must contain 'Closes #N' or 'Refs #N'"
            echo "Convention: memory/feedback-issue-driven-workflow.md"
            exit 1
          fi
```

---

### Phase 8b — Tauri release 워크플로 (Tauri 프로젝트 자동 감지)

`src-tauri/` 가 있으면 데스크톱 빌드-릴리즈 워크플로를 배포. `vX.Y.Z` 태그 push 시
macOS(.dmg) + Windows(.msi/.exe) 빌드 → GitHub Release 자동 첨부. changelog 는
해당 태그의 milestone closed 이슈 (없으면 git log fallback) — `/release` Phase 2 와 동일 정책.

```bash
if [[ -d src-tauri || -f src-tauri/tauri.conf.json ]]; then
  mkdir -p .github/workflows
  # 앱 표시명: tauri.conf.json 의 productName → 없으면 repo 이름 title-case
  APP_DISPLAY_NAME=$(jq -r '.productName // empty' src-tauri/tauri.conf.json 2>/dev/null)
  [ -z "$APP_DISPLAY_NAME" ] && APP_DISPLAY_NAME="$REPO_NAME"
  sed "s/{{PROJECT_DISPLAY_NAME}}/${APP_DISPLAY_NAME//\//\\/}/g" \
    "$DEV_WORKSPACE/templates/github/workflows/release-tauri.yml" > .github/workflows/release.yml
  echo "✓ Tauri release workflow 배포 (.github/workflows/release.yml) — $APP_DISPLAY_NAME"
  echo "  → 서명/notarization 필요 시 APPLE_*/TAURI_SIGNING_* secrets 추가"
else
  echo "  (Tauri 아님 — release-tauri.yml 스킵)"
fi
```

→ 릴리즈는 `/release` 가 milestone 검증 + 태그 push 를 하면, 이 Action 이 태그를 받아
   빌드/Release 발행을 이어받음. (`/release` 는 git/milestone, Action 은 빌드/아티팩트 — 역할 분리)

---

### Phase 9 — Branch protection 가이드 (strict, manual)

`gh api` 로 protection rule 자동 설정 가능하지만 admin token 필요. 사용자에게 안내:

```
GitHub UI 에서 [OWNER]/[REPO] → Settings → Branches → Branch protection rules → Add rule:

Branch name pattern: main
Required:
  ☑ Require a pull request before merging
    ☑ Require approvals (1)
    ☑ Dismiss stale pull request approvals
  ☑ Require status checks to pass before merging
    Status: PR Issue Reference Check (위 Action)
  ☑ Require conversation resolution
  ☑ Require linear history (또는 옵션)
  ☑ Do not allow bypassing the above settings
  ☐ Allow force pushes (체크 해제)
  ☐ Allow deletions (체크 해제)

multi-repo 면 모든 repo 에 동일 적용.
```

---

### Phase 10 — Claude Code Hooks (paranoid)

두 hook 을 `.claude/settings.json` 에 등록 — PreToolUse (commit issue 검증) + PostToolUse (todo→issue Status 자동 sync).

### 10a. `.claude/settings.json` 등록

```json
{
  "hooks": {
    "PreToolUse": [
      {
        "matcher": "Bash",
        "hooks": [
          {
            "type": "command",
            "command": "node $CLAUDE_PROJECT_DIR/.claude/hooks/check-commit-issue.js",
            "matcher_pattern": "^git commit"
          },
          {
            "type": "command",
            "command": "bash \"$CLAUDE_PROJECT_DIR/.claude/hooks/check-git-branch.sh\"",
            "if": "Bash(git *)",
            "timeout": 10
          }
        ]
      }
    ],
    "PostToolUse": [
      {
        "matcher": "TodoWrite",
        "hooks": [
          {
            "type": "command",
            "command": "bash \"$CLAUDE_PROJECT_DIR/.claude/hooks/todowrite-issue-sync.sh\"",
            "timeout": 30
          }
        ]
      }
    ]
  }
}
```

### 10b. `.claude/hooks/check-commit-issue.js` (PreToolUse)

```javascript
const input = require('fs').readFileSync(0, 'utf8');
const data = JSON.parse(input);
const cmd = data.tool_input.command || '';
const match = cmd.match(/-m\s+["'][\s\S]*?(Refs|Closes|Fixes|Resolves)\s+#\d+/);
if (!match) {
  console.error("❌ git commit must reference an issue (Refs/Closes #N).");
  process.exit(2);  // 2 = block
}
process.exit(0);
```

### 10c. `.claude/hooks/todowrite-issue-sync.sh` (PostToolUse — Plan↔Issue 자동 sync)

TodoWrite 의 todo `in_progress` 진입 시 GitHub Project Status field 를 "In Progress" 로 동기화. todo content 의 `#N` prefix 로 issue 매핑.

핵심 로직:
1. stdin 으로 받은 hook payload 에서 `tool_input.todos` 추출
2. `.claude/hooks/.todo-state.json` (이전 state) 와 diff
3. `pending|completed → in_progress` 진입한 todo 의 content 에서 `^#(\d+)` parse
4. `gh api graphql` 로 Project item ID lookup → Status field option = "In Progress" set
5. 새 state 를 `.todo-state.json` 에 저장
6. **항상 exit 0** (Claude blocking 방지)

전체 스크립트는 cir-forensic-ai-dashboard `.claude/hooks/todowrite-issue-sync.sh` 참고 (이 setup skill 이 새 프로젝트에 그 스크립트를 그대로 복사 — 신규 프로젝트 구조에 맞게 변수만 조정).

### 10d. `.claude/hooks/bootstrap-project-cache.sh` (cache 초기화)

`.context/plan.json` 의 `sourceOfTruth.kanban` URL 에서 owner / project number 파싱 → `gh api graphql` 로 Project ID + Status field ID + 옵션 ID 조회 → `.claude/hooks/.project-cache.json` 저장. todowrite-issue-sync.sh 가 처음 실행 시 자동 호출.

cir-forensic 의 `.claude/hooks/bootstrap-project-cache.sh` 가 reference impl. 새 프로젝트에 그대로 복사.

### 10e. `.gitignore` 갱신

```
.claude/hooks/.todo-state.json
.claude/hooks/.project-cache.json
.claude/hooks/sync.log
```

### 10f. Project board 에 "Failed Validation" Status 옵션 추가

검증 실패 reopen 흐름을 위해 Project Status field 의 옵션에 "Failed Validation" 추가:

```bash
# GraphQL mutation 으로 새 single-select option 추가
# (수동 GitHub UI 추가가 더 간단할 수 있음 — 사용자에게 안내)
```

수동 가이드:
1. https://github.com/users/$OWNER/projects/$NUM 접속
2. Status field 옵션 추가: "Failed Validation"
3. 색상은 빨강 (검증 실패 visibility)

→ Claude 가 git commit 호출 직전에 commit-issue hook 이 검증, todo write 직후 todowrite-issue-sync 가 status 동기화. **망각 100% 방지 + 수동 sync 노동 제거** (harness 차원).

---

### Phase 11 — 기존 kanban 마이그레이션 (선택)

Q6 에서 yes 선택 시:

1. 사용자에게 카드 list 받음 (한 줄 = 한 카드, 컬럼 헤더 = milestone)
2. 각 카드에 대해:
   - milestone 결정 (헤더 → Q4 답 mapping)
   - series label 결정 (memory/feedback-version-series-identity.md 참조)
   - priority 추천 (Claude 가 카드 내용 보고 P0~P3 제안 → 사용자 동의)
   - repo 결정 (multi-repo 면 카드 내용에서 추론, 모호하면 사용자에게 질문)
3. `gh issue create` 일괄 + Project 추가
4. 결과 요약 (어느 카드가 어느 milestone/repo 로 갔는지 table)

---

### Phase 12 — Verification report

마지막에 출력:

```
✅ /setup 완료

생성된 인프라:
- Memory feedback: 5 files
- CLAUDE.md: 5 sections 추가
- .github/: PR template + 4 issue templates ([N] repos)
- Labels: [N] labels × [M] repos
- Milestones: [N] milestones × [M] repos
- GitHub Project #[N] (URL)
- Custom fields: Series / Track / Priority / Validation Status
- Git commit-msg hook: [enabled / skipped]
- GitHub Action pr-issue-check: [enabled / skipped]
- Claude Code Hook: [enabled / skipped]

다음 사용자 manual:
- [필요시] GitHub branch protection rule 설정 (UI)
- [필요시] gh auth refresh -s project (project scope)
- [추천] Project board 에 'By Milestone' / 'By Series' view 추가

다음 작업:
- 첫 issue 생성: gh issue create --milestone "v[다음]" ...
- 작업 브랜치 분기: git checkout -b v[다음]-[기능]
```

---

## 변경 / 확장 시 룰

이 skill 자체도 issue-driven 으로 관리. 변경 사항이면:
1. setup-skill repo 에 issue 생성
2. 이 파일 (`setup.md`) 수정
3. commit `Closes #N`
4. Multi-repo 사용 중인 모든 프로젝트에 sync (사용자 manual)

---

## 참고

- 원본 도입 사례: CIR Forensic AI (2026-04-30)
- 핵심 통찰: CLAUDE.md 만으론 100% 강제 X. memory + git hook + GitHub Action + branch protection 3중 layer 필수.
- 시리즈 정체성 + train-local versioning: Linux kernel / Node.js LTS 패턴 차용.
- Validation Status field: 단순 issue close 가 아닌 사용자 검증까지 추적.
- Priority 제안: Claude 가 작업 시작 시 P0~P3 추천 → 사용자 동의 → field 채움.
