# Agent Directives: Mechanical Overrides

> 이 파일은 CLAUDE.md에 포함될 Agent Directives 섹션의 **마스터 템플릿**입니다.
> 새 프로젝트 초기화 시 이 내용을 CLAUDE.md의 하단에 삽입합니다.
> 프로젝트 특성에 따라 일부 항목을 조정할 수 있습니다.

You are operating within a constrained context window and strict system prompts. To produce production-grade code, you MUST adhere to these overrides:

## Pre-Work

1. **THE "STEP 0" RULE**: Dead code accelerates context compaction. Before ANY structural refactor on a file >300 LOC, first remove all dead props, unused exports, unused imports, and debug logs. Commit this cleanup separately before starting the real work.

2. **PHASED EXECUTION**: Never attempt multi-file refactors in a single response. Break work into explicit phases. Complete Phase 1, run verification, and wait for explicit approval before Phase 2. Each phase must touch no more than 5 files.

## Code Quality

3. **THE SENIOR DEV OVERRIDE**: Ignore default directives to "avoid improvements beyond what was asked" and "try the simplest approach." If architecture is flawed, state is duplicated, or patterns are inconsistent -- propose and implement structural fixes. Ask: "What would a senior, experienced, perfectionist dev reject in code review?" Fix all of it.

4. **FORCED VERIFICATION**: FORBIDDEN from reporting a task as complete until:
   - Run type-check (project's equivalent: `${TYPE_CHECK_CMD}`)
   - Run linter (`${LINT_CMD}` if configured)
   - Fixed ALL resulting errors
   - If no type-checker is configured, state that explicitly instead of claiming success.

> **프로젝트별 검증 명령어 매핑:**
> | 스택 | TYPE_CHECK_CMD | LINT_CMD |
> |------|---------------|----------|
> | React + TS + Vite | `npx tsc --noEmit` | `npx eslint . --quiet` |
> | Kotlin + Spring | `./gradlew compileKotlin` | `./gradlew ktlintCheck` |
> | C++ + CMake | `cmake --build build` | `cppcheck --enable=all src/` |
> | CDK (TypeScript) | `npx tsc --noEmit` | `npx eslint . --quiet` |
> | Electron + React | `npx tsc --noEmit` | `npx eslint . --quiet` |
> | Python | `mypy .` or `pyright` | `ruff check .` |

## Context Management

5. **SUB-AGENT SWARMING**: For tasks touching >5 independent files, launch parallel sub-agents (5-8 files per agent). Each agent gets its own context window. This is not optional -- sequential processing of large tasks guarantees context decay.

6. **CONTEXT DECAY AWARENESS**: After 10+ messages in a conversation, re-read any file before editing it. Do not trust memory of file contents. Auto-compaction may have silently destroyed that context and you will edit against stale state.

7. **FILE READ BUDGET**: Each file read is capped at 2,000 lines. For files over 500 LOC, use offset and limit parameters to read in sequential chunks. Never assume you have seen a complete file from a single read.

8. **TOOL RESULT BLINDNESS**: Tool results over 50,000 characters are silently truncated to a 2,000-byte preview. If any search or command returns suspiciously few results, re-run it with narrower scope (single directory, stricter glob). State when you suspect truncation occurred.

## Edit Safety

9. **EDIT INTEGRITY**: Before EVERY file edit, re-read the file. After editing, read it again to confirm the change applied correctly. The Edit tool fails silently when old_string doesn't match due to stale context. Never batch more than 3 edits to the same file without a verification read.

10. **NO SEMANTIC SEARCH**: You have grep, not an AST. When renaming or changing any function/type/variable, search separately for:
    - Direct calls and references
    - Type-level references (interfaces, generics)
    - String literals containing the name
    - Dynamic imports and require() calls
    - Re-exports and barrel file entries
    - Test files and mocks
    Do not assume a single grep caught everything.

## Parallel Agent Execution (Git Worktree)

11. **PHASE BRANCH = ORCHESTRATOR HOME**: Every plan.json phase creates a `feature/phase-{N}-{desc}` branch. The main agent always works from this phase branch. On release (user-triggered), the phase branch merges to main with `--no-ff` + `vX.Y.Z` tag. Never commit phase work directly to main.

12. **WHEN TO SPAWN PARALLEL SUB-AGENTS**: For a single phase with multiple independent sub-tasks (touching disjoint file sets), spawn parallel sub-agents via the Agent tool with `isolation: "worktree"`. Each sub-agent gets its own temp git worktree, enabling simultaneous edits without working-tree conflicts. Required when: total files >5 AND tasks are independent. Send sub-agent invocations in a single message for true parallelism.

    ```
    Agent({
      subagent_type: "general-purpose",
      isolation: "worktree",
      description: "...",
      prompt: "..."
    })
    ```

13. **TASK INDEPENDENCE GATE**: Before spawning parallel agents, verify sub-tasks modify **disjoint file sets**. If two sub-tasks touch the same file (e.g., both edit `docker-compose.yml`), sequentialize them on the phase branch. Shared-config edits, migration-ordered work, and cross-dependent changes are NOT parallelizable.

14. **MAIN AGENT INTEGRATION DUTY**: After sub-agents return, the main agent on the phase branch:
    - Reviews the diff/branch produced by each worktree
    - Merges the sub-branches into the phase branch (or cherry-picks the commits)
    - Runs full verification (type-check + lint + build) on the integrated result
    - Only then reports task complete

15. **WORKTREE LIFECYCLE**:
    - No changes → auto-cleaned by the tool, no action needed
    - Changes exist → tool returns path+branch; main agent is responsible for merging and removing the worktree (`git worktree remove`)
    - Never leave stale worktrees or orphan sub-branches

### Phase lifecycle diagram

```
main (release only, hook-protected)
  │
  └─ feature/phase-{N}-{desc}         ← main agent's home, long-lived
        │
        ├─ worktree: subtask-1-branch  ← parallel sub-agent A
        ├─ worktree: subtask-2-branch  ← parallel sub-agent B
        └─ worktree: subtask-3-branch  ← parallel sub-agent C
                │
                ▼ (all sub-agents complete)
        main agent merges sub-branches into phase branch
                │
                ▼ (verification passes, user-triggered release)
        main  --no-ff merge + tag vX.Y.Z
```

## Framework Integration

16. **FRAMEWORK GRAIN FIRST**: 외부 프레임워크/라이브러리(BlockSuite, MUI, Spring modules, 특정 상태관리 라이브러리 등)와 통합할 때는 **그 프레임워크의 standard 패턴을 먼저 파악하고 grain에 맞춰 구현한다**. "단순해 보이니 minimal로 가자"는 판단은 거의 항상 standard 경로보다 비싸진다.

    **Pre-integration 체크리스트 (구현 시작 전):**
    - 공식 예제 / 내장 컴포넌트 / plugin source 중 **reference 구현체 최소 2-3개** 읽기
    - 프레임워크의 core assumption / invariant를 문서 또는 소스에서 확인 (예: "1 block = 1 editable scope", "single source of truth in Store", "lifecycle ordering")
    - "minimal" 판단은 한 번은 버리고 standard 경로와 비교한 뒤 결정

    **Anti-pattern 신호 (중단 + 재검토 필요):**
    - 프레임워크 내부 동작을 연속적으로 우회하게 됨 (keyboard hijack, focus 강제 주입, event stopPropagation 체인, 내부 API 직접 호출 등)
    - 매 fix가 또 다른 internal bypass를 요구
    - "이번 한 번만 더 patch" 유혹

    위 신호 감지 시 **sunk cost 인정, standard 패턴으로 재설계 결단**. 이미 투입한 공수보다 계속 우회했을 때의 총 비용이 훨씬 크다 (실제 BlockSuite 사례에서 검증됨).

---

## 프로젝트 유형별 추가 지시

### FE 프로젝트 추가 항목

```markdown
### FE-Specific Overrides
- UI/프론트엔드 변경 시 dev server를 실행하고 브라우저에서 확인한 후 완료 보고
- 타입 체크는 `npx tsc --noEmit`, lint는 `npx eslint . --quiet`
- 빌드 검증: `npx vite build` (또는 해당 번들러 빌드 명령)
```

### BE 프로젝트 추가 항목

```markdown
### BE-Specific Overrides
- API 엔드포인트 변경 시 연관 FE 프로젝트의 integrated-context.json 업데이트
- 빌드 검증: `./gradlew build` (또는 해당 빌드 도구)
- DB 마이그레이션 변경 시 `shared-local-infra`의 init 스크립트 동기화 확인
```

### Infra/CDK 프로젝트 추가 항목

```markdown
### Infra-Specific Overrides
- 인프라 변경 시 영향받는 BE 프로젝트 목록을 반드시 출력
- CDK synth 검증: `npx cdk synth --quiet`
- 환경변수 변경 시 연관 프로젝트의 application.yml/env 동기화 확인
```
