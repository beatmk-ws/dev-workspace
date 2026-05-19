# Claude Code CLI — Windows Terminal + Session Persistence + Multi-pane

VSCode extension 은 채팅 세션이 IDE 측에 자동 보존되지만, Windows Terminal CLI 는 default 로 매번 새 세션. 이 가이드 — CLI 에서도 VSCode 수준 영속성 + multi-pane multi-workspace 환경 구축.

## 1. 세션 영속성 — `claude --continue` / `--resume`

Claude Code CLI 는 세션을 `~/.claude/projects/<project-id>/<conv-id>.jsonl` 에 자동 저장. **다음 명령으로 resume**:

| 명령 | 동작 |
|---|---|
| `claude` | 매번 fresh 세션 (default — 이전 작업 잃음) |
| `claude --continue` (`-c`) | **현재 디렉토리** 의 가장 최근 세션 이어서 |
| `claude --resume` (`-r`) | 세션 picker (해당 디렉토리의 모든 세션 list) |
| `claude --fork-session --resume` | 기존 세션 fork (원본 보존 + 새 ID) |
| `claude --name "<label>"` | 세션에 display name 부여 (picker 에서 식별 쉬움) |
| `claude --no-session-persistence` | 디스크 저장 안 함 (one-shot script 용, default X) |

**권장**: 항상 `claude -c` 로 시작. 새 작업 시작이면 in-session 에서 `/clear` 또는 새 디렉토리.

### Windows Terminal alias 권장

Windows Terminal 의 profile `commandline` 에 다음 형태:

```json
"commandline": "cmd.exe /k claude --continue"
```

또는 PowerShell profile (`$PROFILE`) 에 함수 추가:

```powershell
function ccd {
  param([string]$path)
  Set-Location $path
  claude --continue
}
# 사용: ccd c:\Users\erako\Documents\dev\cir-cti-workspace
```

## 2. Windows Terminal multi-pane multi-workspace

Claude Code 의 Agent View 는 **단일 세션 내의** subagent 목록. 여러 workspace 를 동시에 모니터링하려면 OS 레벨 split pane.

### Windows Terminal 의 split pane 단축키

- `Alt+Shift+D` — 현재 패널 분할 (auto direction)
- `Alt+Shift+=` — 수직 분할
- `Alt+Shift+-` — 수평 분할
- `Alt+화살표` — 패널 사이 이동
- `Ctrl+Shift+W` — 현재 패널 닫기

### 자동 layout — `wt` 명령

dev-workspace + cir-cti-workspace 동시 열기 1-명령:

```bash
wt new-tab --title "dev-workspace" -d "c:\Users\erako\Documents\dev\dev-workspace" cmd /k "claude --continue" `; split-pane -V --title "cir-cti-workspace" -d "c:\Users\erako\Documents\dev\cir-cti-workspace" cmd /k "claude --continue"
```

- `new-tab` 로 첫 패널 (dev-workspace, `claude -c` 자동)
- `;` (backtick escape `` ` `` 필요 PowerShell 에서) 로 다음 명령
- `split-pane -V` 수직 분할
- 각 패널이 다른 workspace + 자동 resume

**Desktop 바로가기 만들기**:
1. `wt.exe` 우클릭 → 바로가기 만들기
2. 속성 → 대상 (Target) 에 위 명령 전체 입력
3. 더블클릭 = 1-action 으로 dual workspace TUI 환경

### Windows Terminal profile JSON (settings)

`%LOCALAPPDATA%\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json` (Store) 또는 `Settings` UI:

```json
{
  "profiles": {
    "list": [
      {
        "name": "Claude · dev-workspace",
        "commandline": "cmd.exe /k claude --continue",
        "startingDirectory": "c:\\Users\\erako\\Documents\\dev\\dev-workspace",
        "icon": "🤖",
        "guid": "{generate-new-guid-1}"
      },
      {
        "name": "Claude · cir-cti-workspace",
        "commandline": "cmd.exe /k claude --continue",
        "startingDirectory": "c:\\Users\\erako\\Documents\\dev\\cir-cti-workspace",
        "icon": "🛡️",
        "guid": "{generate-new-guid-2}"
      }
    ]
  },
  "actions": [
    {
      "command": {
        "action": "splitPane",
        "split": "vertical",
        "profile": "Claude · cir-cti-workspace"
      },
      "keys": "ctrl+shift+c"
    }
  ]
}
```

→ `Ctrl+Shift+C` 누르면 현재 패널 옆에 cir-cti-workspace 패널 자동 추가.

## 3. Agent View (CLI 내장 dashboard)

각 Claude Code 세션의 **내장 TUI sidebar**. multi-pane 의 대안이 아니라 보완.

### 단축키

- **`/agents`** 슬래시 커맨드 — 직접 호출
- **← (왼쪽 화살표)** — Library / Running tab 진입 (sidebar)
- **Esc** — 메인 채팅으로 복귀
- **↑↓** — sidebar 안에서 navigation
- **Enter** — 선택
- **Shift+↓** — 세션 cycle (여러 subagent running 시)

### Workflow 활용 패턴

1. **Multi-subagent 모니터링**: master 가 frontend-dev + backend-dev 동시 spawn 시 → Library/Running tab 에서 진행상황 한눈에
2. **Subagent 가 사용자 input 대기** (`AskUserQuestion`): Agent View 에 "waiting" 표시 → 거기로 점프
3. **장시간 작업** (build/test): master 가 idle 상태일 때 Agent View 로 빠져 다른 세션 모니터링

## 4. 통합 권장 패턴

```
Windows Terminal (Maximized)
├─ Left pane: dev-workspace (메타/도구 작업)
│    claude --continue
│    └─ Agent View: 도구 codification 모니터링
└─ Right pane: cir-cti-workspace (제품 작업)
     claude --continue
     └─ Agent View: frontend-dev / backend-dev / infra-dev running 모니터링
```

이 환경 = "VSCode extension 보다 더 강한 multi-workspace 작업" — VSCode 는 한 번에 1 workspace 권장이지만 Windows Terminal multi-pane 은 여러 workspace 동시 + 각각 Agent View 까지.

## 5. 추가 — VSCode extension 와 CLI 병행

같은 워크스페이스를 **VSCode extension + CLI** 양쪽에서 동시 열어도 OK — 세션 파일 충돌 없음 (각자 다른 conv-id 사용). 단:
- VSCode 가 채팅 UI 더 풍부 (markdown rendering, file links 클릭)
- CLI 가 sub-agent / dashboard 단축키 더 빠름
- 두 곳의 변경은 git 으로만 동기화 (file system 공유)
