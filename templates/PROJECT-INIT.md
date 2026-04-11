# Claude Code Multi-Repo Project Initializer

> **사용법**: dev-workspace 프로젝트의 Claude Code 세션에서 이 파일의 절차에 따라 프로젝트를 초기화합니다.
> "XX 프로젝트를 초기화해줘"라고 말하면, 아래 섹션을 순서대로 실행합니다.

---

## 0. 사용자 입력 (세션에서 제공)

아래 변수를 사용자가 세션에서 지정합니다. 누락 시 반드시 질문.

```yaml
SERVICE_NAME: ""           # 서비스명 (예: segan, forensic-ai, my-saas)
GITHUB_ORG: ""             # GitHub org 또는 username (기본: leeseunghyeon-eralish)
BASE_DIR: ""               # 로컬 작업 디렉토리 (기본: c:/Users/pc773/Documents/dev/personal)
PRIMARY_REPO: ""           # 메인 채팅 세션 프로젝트 (보통 FE, 예: segan-fe)
REPOS: []                  # 생성할 레포 목록 (예: [segan-fe, segan-be, segan-electron])
REPO_STACKS: {}            # 각 레포의 스택 (예: { segan-fe: "React+Vite+TS", segan-be: "Kotlin+Spring" })
REPO_TYPES: {}             # 각 레포의 타입 (예: { segan-fe: "fe", segan-be: "be" })
DESCRIPTION: ""            # 서비스 한줄 설명
```

---

## 1. GitHub 레포지토리 생성

각 REPO에 대해 `gh` CLI로 private repo를 생성하고 로컬에 clone.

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

---

## 2. `.claude/` 디렉토리 초기화

각 레포에 `.claude/` 디렉토리를 생성하고 아래 파일을 배치.
**템플릿 파일 경로**: `dev-workspace/templates/claude-config/`

### 모든 레포에 생성:
- `.claude/settings.json` -- 공유 설정 (빈 allow, tracked)
- `.claude/settings.local.json` -- 개인 auto-allow 설정 (**gitignored**)
  - 소스: `settings-local.template.json`
- `.claude/context.json` -- 프로젝트 컨텍스트
  - 소스: `context.template.json`, 플레이스홀더를 REPO_STACKS/REPO_TYPES로 치환
- `.claude/plan.json` -- 개발 로드맵
  - 소스: `plan.template.json`
- `.claude/references.json` -- 외부 레퍼런스
  - 소스: `references.template.json`

### PRIMARY_REPO에만 추가 생성:
- `.claude/integrated-context.json` -- 통합 컨텍스트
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

## 4. `CLAUDE.md` 생성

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

PRIMARY_REPO에서 Claude Code 실행 시 다른 레포를 Additional Working Directory로 연결.

### VS Code (`${PRIMARY_REPO}/.vscode/settings.json`):
```json
{
  "claude-code.additionalDirectories": [
    "${BASE_DIR}/${OTHER_REPO_1}",
    "${BASE_DIR}/${OTHER_REPO_2}"
  ]
}
```

### CLI:
```bash
cd ${BASE_DIR}/${PRIMARY_REPO}
claude --add-dir ${BASE_DIR}/${OTHER_REPO_1} --add-dir ${BASE_DIR}/${OTHER_REPO_2}
```

---

## 6. 공유 인프라 연동

BE 레포가 있는 경우, `dev-workspace/infra/`의 shared-local-infra와 연결:

1. `dev-workspace/.claude/context.json`의 `infraServices`에 새 consumer 추가
2. `infra/init/`에 해당 프로젝트의 DB 초기화 스크립트 추가
3. BE 레포의 `CLAUDE.md`에 인프라 연결 정보 반영

---

## 7. 실행 체크리스트

- [ ] 각 레포에 GitHub repo 생성 완료
- [ ] 각 레포에 `.claude/` 디렉토리 생성 (settings.json, settings.local.json, context.json, plan.json, references.json)
- [ ] PRIMARY_REPO에 `.claude/integrated-context.json` 생성
- [ ] 각 레포의 `.gitignore`에 `settings.local.json` 포함 확인
- [ ] 각 레포에 `CLAUDE.md` 생성 (base + conventions + agent-directives)
- [ ] PRIMARY_REPO에 Additional Directory 설정
- [ ] BE 레포가 있으면 `dev-workspace/infra/` 연동 설정
- [ ] 각 레포에서 initial commit + push
- [ ] `dev-workspace/.claude/context.json`의 `relatedProjects` 업데이트

---

## 8. 예시

> "segan 프로젝트를 초기화해줘:
> - 레포: [segan-fe, segan-be, segan-electron]
> - 스택: { segan-fe: React+Vite+TS+Jotai, segan-be: Kotlin+Spring, segan-electron: Electron+React }
> - PRIMARY: segan-fe
> - 설명: 뮤지컬/연극 관람 기록 소셜 플랫폼"

-> 섹션 1~7 자동 실행, 3개 레포 모두 일관된 Claude Code 구조로 셋업.
