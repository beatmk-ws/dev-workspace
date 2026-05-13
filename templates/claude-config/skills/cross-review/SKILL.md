---
name: cross-review
description: 외부 모델(OpenAI Codex CLI 기반 GPT-5/GPT-4o)로 현재 브랜치의 git diff 또는 지정 경로 코드를 비판적 리뷰. self-review confirmation bias 우회용. 사용자가 "/cross-review" 또는 "외부 모델로 검토" 등을 요청할 때 호출. PR 머지 전 / 보안 민감 코드 / 큰 리팩토링에 적용.
---

# /cross-review — Cross-model code review via OpenAI Codex CLI

다른 LLM (Claude 가 아닌 OpenAI GPT-5/4o) 으로 코드를 비판적 리뷰하여 self-review confirmation bias 를 우회한다.

## 인자 형식

```
/cross-review                              # git diff main..HEAD 리뷰 (기본)
/cross-review <path>                       # 특정 파일/디렉토리
/cross-review --concern security           # 보안 관점 집중
/cross-review --concern performance        # 성능 관점
/cross-review --concern regression         # 회귀/이전 패턴 위반
/cross-review --model gpt-4o               # 모델 override (default: gpt-5)
/cross-review --since <commit>             # 특정 commit 이후 변경
```

여러 옵션 조합 가능: `/cross-review src/auth --concern security --model gpt-5`

## Prerequisites (실행 전 확인)

1. `command -v codex` 으로 Codex CLI 설치 확인. 없으면 사용자에게 안내:
   ```
   npm install -g @openai/codex
   ```
2. `OPENAI_API_KEY` 환경변수 확인. 없으면 안내:
   ```
   $env:OPENAI_API_KEY = "sk-..."   (PowerShell)
   export OPENAI_API_KEY="sk-..."   (Bash)
   또는 codex auth login 으로 OAuth 인증
   ```
3. 둘 다 실패 시 skill 중단하고 사용자에게 setup 안내 제공.

## 실행 단계

### Step 1 — 리뷰 대상 추출

- 인자 없음 → `git diff origin/main...HEAD` (현재 브랜치의 main 대비 변경분)
- 인자에 path → `git diff origin/main...HEAD -- <path>` 또는 `cat <path>` (단일 파일인 경우)
- `--since` 있으면 → `git diff <commit>..HEAD`

**size guard**:
- diff 가 10000 줄 초과면 사용자에게 경고 + 진행 여부 확인. "너무 크면 결과 품질 ↓ 비용 ↑. 특정 디렉토리로 좁히기를 권장합니다."

### Step 2 — 리뷰 프롬프트 빌드

기본 템플릿:
```
You are a senior code reviewer. Review this code/diff written by another AI assistant (Claude).
Focus areas: {{concern or "general quality, security, regression risks, architectural smell"}}.

Be critical and adversarial — your job is to find issues the original author missed.
Pay special attention to:
- Patterns that violate established conventions
- Edge cases not handled
- Security vulnerabilities (injection, auth, data exposure)
- Performance bottlenecks
- Code that "works but is fragile"
- Confirmation bias the original author may have

Output format:
1. 🟢 Strengths (briefly, max 3 bullets)
2. 🔴 Critical issues (must fix before merge)
3. 🟡 Suggestions (nice-to-have improvements)
4. 🤔 Questions (clarifications needed)

For each issue, include:
- File:line reference
- Specific concern
- Suggested fix or example

Code/diff to review:
---
{{diff_content}}
---
```

### Step 3 — Codex CLI 호출

```bash
# 모델 기본: gpt-5 (없으면 gpt-4o 폴백)
MODEL="${MODEL:-gpt-5}"

# Codex CLI 호출 (정확한 명령은 codex --help 로 확인)
echo "{{prompt}}" | codex exec --model "$MODEL" 2>&1
# 또는
codex exec --model "$MODEL" --prompt-file /tmp/cross-review-prompt.md
```

CLI invocation 패턴은 Codex 버전마다 다를 수 있으니, **첫 실행 시 `codex --help` 로 정확한 subcommand 확인**.

대안 1: `codex chat` (대화형)
대안 2: `codex exec` (one-shot)
대안 3: `codex review <path>` (전용 명령이 있다면)

### Step 4 — 결과 정리해서 사용자에게 전달

Codex 응답을 마크다운으로 그대로 보여주되, **앞에 메타 정보** 추가:

```
## Cross-Review 결과

- **Reviewer**: OpenAI {{model}} (Claude 가 아닌 외부 시각)
- **Scope**: {{git diff main..HEAD | path | since commit}}
- **Concern**: {{specified or "general"}}
- **Diff size**: {{N lines}}
- **Cost estimate**: ~{{tokens}} tokens (Codex API 청구)

---

{{codex 응답 그대로}}

---

📌 **다음 단계 제안**:
- Critical issues 가 있으면 GitHub issue 생성 추천: `gh issue create --title "[review] ..."`
- Suggestions 는 task 따라 별도 commit 으로 처리
- 의문 사항은 사용자가 응답 결정 (자동 적용 X)
```

### Step 5 — (선택) 리뷰 결과 archive

사용자가 `--save` 옵션 줬으면, `context/cross-reviews/{date}-{commit-hash}.md` 에 저장:
- 회귀 분석 시 reference
- 외부 메모리 인프라의 일부 (#14 와 연결)

## Don'ts

- ❌ **Codex 응답을 그대로 적용하지 마라**. 사용자가 결정. 자동 commit 금지.
- ❌ **API key 를 commit 하지 마라**. `.env`, `~/.config/cross-review/.env` 등 gitignored 위치만 사용.
- ❌ **민감한 코드 (auth 시크릿, PII 처리) 전체 raw 로 외부 전송하지 마라**. 사용자 사전 확인.
- ❌ **모든 PR 마다 매번 호출하지 마라**. 비용 누적. 큰 변경/보안 코드/대규모 리팩토링에만.
- ❌ **diff 가 비어있으면 skill 중단**. "리뷰할 변경이 없습니다" 보고하고 종료.

## 비용 가이드

- 일반 diff 100~500 줄: GPT-5 약 ~$0.05~0.20
- 1000~5000 줄: ~$0.50~2.00
- 10000 줄 초과: 분할 권장 (또는 보안만 등 concern 좁혀서)

## 실패 처리

- `codex: command not found` → 설치 안내
- `OPENAI_API_KEY not set` → 환경변수 설정 안내
- `codex` 응답 에러 (rate limit, model unavailable 등) → 사용자에게 그대로 보고, 다른 모델 폴백 제안
- git diff 추출 실패 (e.g., main 브랜치 없음) → `git remote show origin` 으로 default branch 확인

## 통합 (다른 skill / hook 과)

- **/review** (Claude 자체 리뷰 skill) 후 보완으로 `/cross-review` 호출하는 워크플로 권장
- 향후 PreToolUse hook 으로 release 시점 자동 호출 검토 (issue #11 후속)
- subagent `reviewer-external.md` (issue #13) 가 이 skill 을 위임받아 호출

## 출력 예시 (사용자 참고용)

```
## Cross-Review 결과

- Reviewer: OpenAI gpt-5
- Scope: git diff origin/main..HEAD
- Concern: general
- Diff size: 247 lines

---

🟢 Strengths:
- Spring Security 와 Caddy CORS 가 same-origin 패턴으로 깔끔히 정렬됨
- application-stable.yml 의 override-only 패턴은 적절

🔴 Critical issues:
- src/auth/SecurityConfig.kt:42 — `@PreAuthorize("isAuthenticated()")` 가 LocalSecurityConfig 와 충돌. local profile 에서 모든 endpoint 가 401 반환됨
  Suggested fix: PreAuthorize 를 method-level 로 이동하거나 LocalSecurityConfig 에 method-security 비활성 명시

🟡 Suggestions:
- ...

🤔 Questions:
- ...

---

📌 다음 단계: Critical issue 가 1건 발견됨. GitHub issue 로 추적 권장.
```
