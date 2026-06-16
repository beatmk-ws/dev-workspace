# Claude Code CLI — Multi-pane TUI 환경 (WezTerm 주력 · Windows Terminal 대안)

VSCode extension 은 채팅 세션이 IDE 측에 자동 보존되지만, terminal CLI 는 default 로 매번 새 세션. 이 가이드 — CLI 에서도 VSCode 수준 영속성 + multi-pane multi-workspace 환경 구축.

**선택 권장**:
- **WezTerm** (이 가이드 의 primary — cmux 풍 AI-friendly TUI, Lua scriptable, 알림/탭 정보 풍부)
- **Windows Terminal** (대안 — 기본 설치, 가볍지만 customization 부족)

> macOS 라면 [cmux](https://cmux.com) 가 명백한 정답 (libghostty 기반 native Swift, AI agent 전용). Windows 에서 그에 가장 가까운 셋업이 WezTerm + 이 repo 의 [wezterm.lua](../wezterm/wezterm.lua).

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

## 2. WezTerm 셋업 (권장)

### 설치

```powershell
winget install wez.wezterm
# 또는 https://wezfurlong.org/wezterm/install/windows.html 에서 직접
```

### config 적용 — 이 repo 의 `dev-env/wezterm/wezterm.lua` 사용

3 가지 방법 중 택 1:

**1) 심볼릭 링크 (권장 — 이 repo 갱신 시 자동 반영)**:

```powershell
# PowerShell 관리자 모드 (symbolic link 권한 필요)
New-Item -ItemType SymbolicLink `
  -Path "$env:USERPROFILE\.wezterm.lua" `
  -Target "c:\Users\erako\Documents\dev\dev-workspace\dev-env\wezterm\wezterm.lua"
```

**2) 직접 복사**:

```powershell
Copy-Item c:\Users\erako\Documents\dev\dev-workspace\dev-env\wezterm\wezterm.lua `
          -Destination $env:USERPROFILE\.wezterm.lua
```

**3) WezTerm 의 config_files 옵션**:

`$env:USERPROFILE\.wezterm.lua` 에 단 1줄:
```lua
return dofile('c:/Users/erako/Documents/dev/dev-workspace/dev-env/wezterm/wezterm.lua')
```

### 실행

```powershell
wezterm
```

→ **자동으로 dev-workspace (좌) + cir-cti-workspace (우) 좌우 분할 + 양쪽 `claude --continue` 자동 resume**.

### config 가 제공하는 기능

### 키바인딩 표 (Ctrl+Shift 베이스)

**패널 / Tab 조작**:

| 기능 | 단축키 |
|---|---|
| 패널 수직 분할 (좌우) | `Ctrl+Shift+D` |
| 패널 수평 분할 (상하) | `Ctrl+Shift+S` |
| 패널 사이 이동 | `Ctrl+Shift+←↑→↓` |
| 패널 크기 조정 | `Alt+←↑→↓` |
| 패널 닫기 | `Ctrl+Shift+W` |
| 새 tab (현재 패널 cwd) | `Ctrl+Shift+T` |
| Tab 이동 | `Ctrl+Tab` / `Ctrl+Shift+Tab` |
| **Tab 이름 변경** | `Ctrl+Shift+R` (또는 default `Ctrl+Shift+,`) |
| Launcher (workspace 메뉴) | `Ctrl+Shift+L` |
| Command palette | `Ctrl+Shift+P` |

**Workspace tab 단축 spawn** (자동 cd + `claude --continue`):

| 단축키 | 동작 |
|---|---|
| `Ctrl+Shift+1` | 1번째 discovered workspace (= dev-workspace) tab |
| `Ctrl+Shift+2` | 2번째 (e.g., cir-cti-workspace) |
| `Ctrl+Shift+3..9` | 3-9번째 (있는 만큼) |
| `Ctrl+Shift+Alt+1..9` | 위 + sibling 서비스 패널 자동 split (cir-cti-fe / cir-cti-be 등 cwd 만 — yarn/gradle 자동 실행 X) |

**Preset tab layout**:

| 단축키 | Tab 내용 |
|---|---|
| `Ctrl+Shift+0` | 🔭 **Monitor** — 모든 workspace claude 패널 grid (최대 4 = 2x2) — Agent View 로 각 workspace subagent 모니터링 |
| `Ctrl+Shift+/` | 🔍 **Search** — `claude` + `codex` 좌우 분할 (검색/리서치/cross-model 비교) |

**Layout persistence (resurrect plugin)**:

| 단축키 | 동작 |
|---|---|
| `Ctrl+Alt+S` | 현재 workspace layout disk 즉시 save (checkpoint) |
| `Ctrl+Alt+R` | 저장된 state fuzzy picker → 복원 |
| (자동) | 5분마다 auto-save + GUI 시작 시 최근 state 자동 restore |

**자동 알림**:

| 동작 | 결과 |
|---|---|
| Pane bell (claude 가 input 대기 등) | Windows toast notification + 비활성 tab title 에 🔔 표시 |
| Tab title | 사용자 명시 (`Ctrl+Shift+E`) 우선 / 아니면 `🤖 <cwd-마지막-dir>` 자동 |

### cmux 와 비교 — Windows 에서 70% 재현

| cmux 기능 | WezTerm 대응 | 갭 |
|---|---|---|
| GPU 가속 rendering | ✅ 동일 (WezTerm 도 GPU) | — |
| Vertical agent tabs | ⚠ horizontal tab bar 만 (vertical sidebar 별도 plugin 없음) | sidebar layout 만 정도로 보완 |
| Notification ring | ✅ bell → toast notification + tab title flag | "ring 깜빡임" 의 visceral UX 는 부족 |
| 내장 browser | ❌ | 별도 브라우저 창 + `wezterm cli` 로 URL 던지는 wrapper 가능 |
| Socket / CLI API | ✅ `wezterm cli` (rich) | 동등 |
| Workspace per agent | ✅ Lua 의 spawn + workspace | 동등 |
| Lua / Swift config | ✅ Lua (cmux 는 Swift) | 동등 |

### 다른 workspace 도 추가 — 신규 cir-cti-workspace 의 동등 환경

cir-cti-workspace 에서도 같은 wezterm.lua 사용하면 됨 (이미 절대 경로 명시). cir-cti-workspace 안에 별도 wezterm config 불필요 — Windows 한 PC 에 wezterm 한 번 설치 + config 한 번 → 모든 workspace 공유.

**Launcher 갱신**: 새 workspace 추가 시 `wezterm.lua` 의 `launch_menu` 와 `keys` 에 entry 추가.

## 3. Windows Terminal multi-pane multi-workspace (대안)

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

## 3.5. Mux daemon — layout + 백그라운드 process 자동 복원

WezTerm 의 **multiplexer (mux) server** 는 panes/tabs/process 상태를 메모리에 보관하는 백그라운드 daemon. GUI 창을 닫아도 mux 는 살아있어서 다음 `wezterm` 실행 시 같은 layout + 같은 process 그대로 attach.

### 모델

```
wezterm-mux-server (백그라운드)
  ├─ window 1
  │   ├─ tab 1 (dev-workspace pane: claude --continue, conv-id=abc)
  │   ├─ tab 2 (cir-cti-workspace pane: claude --continue, conv-id=def)
  │   │         + split (cir-cti-be: ./gradlew bootRun ← 실행 중)
  │   └─ tab 3 (cir-cti-fe pane: npm run dev ← 실행 중)
  │
  ├─ window 2 (사용자가 분리한 별도 창)
  │   └─ tab 1 (cir-forensic: claude --continue)
  │
  └─ ...
```

GUI 종료 (X 버튼) → mux 만 살아있음 → 다음 `wezterm` 실행 → 같은 모든 것 보임.

### 활성화 — 이 repo 의 wezterm.lua 가 이미 처리

```lua
config.unix_domains = { { name = 'main' } }
config.default_domain = 'main'
```

(Windows 에서도 'unix_domains' 라는 이름이지만 named pipe 사용)

### Workflow

1. **첫 실행**: `wezterm` → mux 'main' 자동 spawn + dev-workspace 1 pane 자동 (`claude -c`) + toast 알림
2. **자유롭게 layout 구성**: `Ctrl+Shift+D/S` 로 split, `Ctrl+Shift+T` 로 새 tab, `Ctrl+Shift+1..N` 으로 workspace, launcher (`Ctrl+Shift+L`) 로 ad-hoc
3. **사용자가 GUI 닫음**: mux 는 살아있음. 모든 process (claude, gradle, npm 등) 계속 실행
4. **나중에 `wezterm` 다시 실행**: mux 'main' 에 자동 attach. 같은 layout + process. claude 세션 그대로 (`--continue` 가 같은 conv-id 라 동일 메시지 흐름).

### 한계 + 대처

| 한계 | 대처 |
|---|---|
| OS 재부팅 시 mux 종료 | Task Scheduler 로 부팅 시 `wezterm-mux-server` 자동 실행 (아래) |
| 의도치 않은 mux 종료 (task manager 등) | `wezterm cli list` 로 상태 확인 |
| mux process 가 점유한 메모리 | `wezterm cli kill --pane-id N` 로 특정 pane 만 정리 |

### OS 재부팅 후 자동 시작 (선택)

```powershell
# Task Scheduler 등록 — 부팅 시 mux daemon 자동
$Action = New-ScheduledTaskAction -Execute "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\wez.wezterm_Microsoft.Winget.Source_8wekyb3d8bbwe\wezterm-mux-server.exe" -Argument "--daemonize"
$Trigger = New-ScheduledTaskTrigger -AtLogon
$Principal = New-ScheduledTaskPrincipal -UserId "$env:USERNAME" -LogonType Interactive -RunLevel Limited
Register-ScheduledTask -TaskName "WezTerm Mux" -Action $Action -Trigger $Trigger -Principal $Principal
```

이후 부팅 시 mux 가 자동 띄워지나 panes 는 fresh — 사용자가 처음 한 번 layout 만들면 그 다음부터 영구. (단 mux 죽으면 panes 도 사라지므로 부팅 마다 layout 재구성 필요)

### Layout 영구화 — resurrect.wezterm plugin (이 repo wezterm.lua 통합됨)

WezTerm native disk persistence 없음 → [resurrect.wezterm](https://github.com/MLFlexer/resurrect.wezterm) plugin 으로 해결. 이 repo 의 wezterm.lua 가 `wezterm.plugin.require(...)` 로 첫 실행 시 plugin 자동 install.

**자동 동작**:
- **5분마다 periodic_save** — 사용자 무의식적 보존
- **GUI startup 자동 restore** — 가장 최근 state 복원. 없으면 fallback (plain shell at dev/)
- **PC 재시작 후에도 layout 복원** (tab/pane/cwd). Process state (claude 메모리, gradle/yarn) 는 어떤 multiplexer 도 못 복원 — process 는 사용자가 재시작. claude 만 `--continue` 가 알아서 conv 부활.

**수동 단축키** (위 표 참조):
- `Ctrl+Alt+S` — 현재 state 즉시 save (manual checkpoint)
- `Ctrl+Alt+R` — fuzzy picker 로 저장된 state 선택 후 복원

State 저장 위치: `$env:LOCALAPPDATA\wezterm\plugins\resurrect.wezterm\state\` (plugin default).

**presets (A) + resurrect (B) 의 보완 관계**:
- **A** (presets, Ctrl+Shift+N) = 새 프로젝트 그룹 **1키 부트스트랩**. config 만 portable — 다른 dev 머신에서 같은 단축키 = 같은 base layout
- **B** (resurrect) = **실제 사용 중 ad-hoc 변경 (수동 split / 추가 tab) 까지 disk 보존**
- 둘 다 같이 쓰기: A 로 신규 시작, B 가 일상 변경 영속화

## 4. Agent View (CLI 내장 dashboard)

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

## 5. 통합 권장 패턴

```
WezTerm (1-실행 `wezterm`)
├─ Left pane: dev-workspace (메타/도구 작업)
│    claude --continue   ← startup 자동
│    └─ Agent View (← / /agents): 도구 codification 모니터링
└─ Right pane: cir-cti-workspace (제품 작업)
     claude --continue   ← startup 자동
     └─ Agent View: frontend-dev / backend-dev / infra-dev 모니터링
            └─ 각 subagent 작업 중 bell → toast notification (cmux 풍 attention ring)
```

이 환경 = "VSCode extension 보다 더 강한 multi-workspace TUI" — VSCode 는 한 번에 1 workspace 권장이지만 WezTerm multi-pane 은 여러 workspace 동시 + 각각 Agent View + agent attention notification 까지 한 화면.

**확장 시나리오** — 새 workspace 추가 (예: cir-forensic-workspace):
1. `wezterm.lua` 의 `launch_menu` + `keys` 에 entry 추가 (예시 — `Ctrl+Shift+3` 이미 placeholder)
2. 또는 in-session 에서 `Ctrl+Shift+L` (Launcher) 으로 ad-hoc spawn

## 6. 추가 — VSCode extension 와 CLI 병행

같은 워크스페이스를 **VSCode extension + CLI** 양쪽에서 동시 열어도 OK — 세션 파일 충돌 없음 (각자 다른 conv-id 사용). 단:
- VSCode 가 채팅 UI 더 풍부 (markdown rendering, file links 클릭)
- CLI 가 sub-agent / dashboard 단축키 더 빠름
- 두 곳의 변경은 git 으로만 동기화 (file system 공유)

## 7. TUI markdown rendering 한계

Claude Code CLI 는 markdown 을 **raw text + 기본 ANSI** 로 출력. bold / code block 정도는 색상 처리되지만 heading / list 의 구조적 rendering 은 없음. wezterm 같은 terminal emulator 는 text 만 렌더링, markdown parser 없음.

### 가능한 옵션

| 방법 | 가능성 | 비고 |
|---|---|---|
| Claude Code 의 markdown flag | ❌ 미존재 | — |
| `glow` / `mdcat` 로 pipe | ❌ interactive 세션 불가 | one-shot output 만 |
| Font 개선 (Nerd Font) | ✅ 부분 | 구조 X, 시각 ↑ |
| Wave Terminal (block-based) | ⚠ 큰 shift | 자체 AI 와 conflict |
| **VSCode extension 으로 점프** | ✅ 가장 실용 | 같은 jsonl 세션 공유 — 양쪽에서 `--continue` 하면 같은 conv 표시 |

### 권장 — 작업 종류별 분리

- **명령 heavy / 빠른 Q&A** → CLI (WezTerm + claude -c)
- **읽기 heavy / 긴 설명 / 표 검토** → VSCode extension picker 로 동일 conv 선택해 잠깐 점프
- 양쪽 변경은 **file system 공유** 라 별도 sync 불필요. 단 한 conv 를 양쪽에서 동시 입력하면 race condition 가능 — 한 쪽씩 사용 권장.
