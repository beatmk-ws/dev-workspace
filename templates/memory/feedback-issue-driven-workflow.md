---
name: Issue-driven workflow
description: 모든 작업 = GitHub Issue 1:1. commit/PR 에 Refs/Closes #N 무조건. 강제 layer 점진 도입.
type: feedback
---

## 룰

### 새 작업 시작 시
1. **코드 작업 *전* `gh issue create`** — 사용자 요청 받자마자 (또는 `/issue <description>` skill 호출)
2. issue 에 채울 필드:
   - title: `[v0.X.Y] 작업 요약`
   - body: Why / What / Scope / **Priority (P0~P3)** / **Validation Status** / Acceptance criteria
   - milestone: 시리즈 다음 release
   - label: `bug`/`feature`/`hotfix`/`chore` + `series:v0.X.x` + `track:*` + `P0~P3`
3. issue 번호 받아서 작업 시작

### 작업 중 새 이슈 발견
- 현재 issue 와 다른 이슈면 **즉시 별도** `gh issue create` (또는 `/issue` skill)
- 한 issue 에 여러 fix 섞지 X
- 사용자가 추가 ask 하면 → 새 issue 또는 같은 issue refs

### 새 작업 판단 (세션 시작 / 작업 종료 후 다음)

**GitHub Issues 가 source of truth**. plan.json 에서 manifest (currentSeries.next milestone) 확인 후:

```bash
gh issue list --milestone <next> --state open --json number,title,labels,assignees
```

multi-repo 면 모든 repo 모두. priority 가장 높은 것부터 또는 사용자 명시.

### Commit
- 모든 commit 에 `Refs #N` (진행 중) 또는 `Closes #N` (마지막)
- 예외 X — chore commit 도 issue 묶어서 close
- Multi-repo: 각 repo 에 동일 title issue 생성 + cross-reference

### PR
- PR body 에 `Closes #N` 무조건
- multi-issue: `Closes #N, Closes #M`
- PR template 자동 prompt

### Validation 추적
- 매 작업의 Acceptance criteria 가 검증되면 issue 의 Validation Status field 갱신
- 사용자에게 "검증 시나리오 통과?" 질문 후 close
- 검증 미진이면 close 보류 + Validation Status="Pending User Verification"

### Priority 제안
- 작업 시작 시 Claude 가 P0~P3 추천 (근거: 보안/사용자 워크플로 차단/단순 nice-to-have)
- 사용자 동의 후 issue 의 Priority field 채움
- Backlog 정리 시 priority 기반 sort

## 강제 Layer (망각 방지)

| Layer | 강제력 | 도입 단계 | 어떻게 |
|---|---|---|---|
| memory + CLAUDE.md | advisory (Claude 망각 가능) | minimal | 이 파일 + CLAUDE.md 인용 |
| `.github/` PR/Issue template | UI prompt | minimal | `.github/pull_request_template.md` + `ISSUE_TEMPLATE/*.md` |
| `.githooks/commit-msg` | local 100% (모든 contributor) | standard | `git config core.hooksPath .githooks` |
| GitHub Action `pr-issue-check` | PR merge gate 100% | strict | `.github/workflows/pr-issue-check.yml` |
| GitHub branch protection (main) | main push gate 100% | strict (manual UI) | Settings → Branches → Add rule |
| Claude Code Hook PreToolUse on Bash | harness 차원 100% | paranoid | `.claude/settings.json` PreToolUse |

## How to apply

### 사용자가 작업 지시 시
1. 작업 요청을 issue 형태로 분해
2. `gh issue create --title "[v0.X.Y] ..." --milestone "v0.X.Y" --label "..." --body "..."` (또는 `/issue` skill)
3. issue 번호 받아서 작업 시작
4. 모든 commit 에 `Refs #N` 또는 `Closes #N` 포함

### 사용자가 이미 issue/kanban 만들었으면
- issue 번호 확인 후 그 번호 사용 (새로 만들지 X)
- kanban 에만 있으면 GitHub issue 도 만들어서 sync (또는 GitHub Projects 로 마이그레이션)

### Multi-repo 작업
- 같은 작업이 여러 repo 건드리면 각 repo 에 동일 title 의 issue 생성 (cross-reference)
- 또는 master issue + 각 repo 의 sub-issue
