-- WezTerm config — Claude Code multi-workspace TUI on Windows
-- 위치: dev-workspace/dev-env/wezterm/wezterm.lua
--       dev 환경 셋업 (개발자 워크스테이션) — infra/ (Docker 인프라) 와 분리.
--
-- Generic: c:/Users/erako/Documents/dev/*-workspace 자동 discover
-- 추가 / 삭제 시 wezterm 만 재시작하면 launcher + 키바인딩 자동 갱신.
-- 새 workspace 생성: dev-workspace 의 /setup --kind=workspace <name> →
-- 그 결과로 lab 또는 dev/ 아래 <name>-workspace 디렉토리 생성됨 → 자동 인식.
--
-- Install:
--   winget install wez.wezterm
-- Apply:
--   PowerShell (관리자): New-Item -ItemType SymbolicLink
--     -Path $env:USERPROFILE\.wezterm.lua
--     -Target c:\Users\erako\Documents\dev\dev-workspace\dev-env\wezterm\wezterm.lua
-- 또는 단순 copy
--
-- 자세한 설명: ../docs/CLI-SETUP.md

local wezterm = require 'wezterm'
local config = wezterm.config_builder()
local act = wezterm.action

-- ========== resurrect.wezterm plugin — layout disk persistence ==========
-- 자동 install (첫 wezterm 실행 시 plugin auto-clone). 이후 layout (tab/pane/cwd)
-- 을 disk 에 저장 → 다음 실행 시 복원 (PC 재시작 후에도 유지).
--
-- Process state (claude 의 메모리, gradle/yarn) 은 복원 X — 그건 어떤 multiplexer
-- 도 못 함. claude 만 --continue 로 conv-id 자동 부활.
local ok_resurrect, resurrect = pcall(wezterm.plugin.require, 'https://github.com/MLFlexer/resurrect.wezterm')
if ok_resurrect then
  resurrect.state_manager.periodic_save() -- 디폴트 5분 간격 auto-save
end

-- ========== 사용자 환경 (필요 시 수정) ==========
local WORKSPACE_ROOTS = {
  'c:/Users/erako/Documents/dev',
  'c:/Users/erako/Documents/lab',   -- 실험 workspace 위치
}
local WORKSPACE_GLOB = '*-workspace' -- 이 패턴으로 끝나는 디렉토리만 workspace 로 인식

-- ========== Workspace discovery ==========
local function discover_workspaces()
  local found = {}
  local seen = {}
  for _, root in ipairs(WORKSPACE_ROOTS) do
    for _, dir in ipairs(wezterm.glob(WORKSPACE_GLOB, root)) do
      -- wezterm.glob returns paths relative to the root or absolute depending on input
      -- Normalize: ensure absolute path with forward slash
      local abs = dir
      if not abs:match('^[a-zA-Z]:') then
        abs = root .. '/' .. dir
      end
      abs = abs:gsub('\\', '/')
      local name = abs:match('([^/]+)$')
      if name and not seen[name] then
        seen[name] = true
        table.insert(found, { name = name, path = abs })
      end
    end
  end
  table.sort(found, function(a, b)
    -- dev-workspace 항상 첫 번째 (meta repo)
    if a.name == 'dev-workspace' then return true end
    if b.name == 'dev-workspace' then return false end
    return a.name < b.name
  end)
  return found
end

local workspaces = discover_workspaces()

-- ========== Mux server (백그라운드 daemon — GUI 닫혀도 panes/processes 유지) ==========
-- 모델: wezterm-mux-server 가 백그라운드에서 모든 pane/process 상태 보관.
-- GUI 는 mux 에 connect/disconnect 만. GUI 종료해도 claude --continue 세션 +
-- ./gradlew bootRun 같은 daemon 다 살아있음. 다음 wezterm 실행이 그 mux 에
-- 재attach → 같은 layout, 같은 process 그대로 보임.
--
-- 주의:
--   - OS 재부팅 시 mux 도 종료. 재부팅 후 첫 wezterm = fresh mux (panes 없음)
--   - mux 를 system service 로 띄우려면 Task Scheduler 활용 (별도 셋업)
--   - mux 강제 종료: `wezterm cli kill --pane-id 0` 또는 task manager
config.unix_domains = {
  { name = 'main' },
}
config.default_domain = 'main'

-- ========== Default 명령 (새 pane/tab 의 기본) ==========
-- 일반 split (Ctrl+Shift+D/S) / 일반 새 tab (Ctrl+Shift+T) = plain shell.
-- claude 가 필요하면 명시 단축키 사용 — Ctrl+Shift+1..9 (workspace), 0 (Monitor),
-- / (Search), Alt+N (workspace+sibling). gradle/yarn 같은 BE/FE 서비스도 같은
-- 원리 — 사용자가 plain shell 에서 직접 실행, mux 가 보존.
config.default_prog = { 'cmd.exe', '/k' }
config.default_cwd = 'c:/Users/erako/Documents/dev/dev-workspace'

-- ========== Appearance ==========
config.font = wezterm.font 'Cascadia Code'
config.font_size = 11.0
config.color_scheme = 'Tokyo Night'
config.window_decorations = 'RESIZE'
config.tab_bar_at_bottom = false
config.use_fancy_tab_bar = true
config.show_new_tab_button_in_tab_bar = true

-- ========== Tab title ==========
-- 1) 사용자가 명시 설정한 title (Ctrl+Shift+R 또는 set_title API) 가 있으면 그걸 우선
-- 2) 아니면 cwd 마지막 dir + 🤖 (claude) + 🔔 (bell) 로 자동
wezterm.on('format-tab-title', function(tab, tabs, panes, conf, hover, max_width)
  local pane = tab.active_pane
  local bell = (pane.has_unseen_output and not tab.is_active) and ' 🔔' or ''

  -- 사용자 명시 title 우선
  if tab.tab_title and tab.tab_title ~= '' then
    return ' ' .. (tab.tab_index + 1) .. ': ' .. tab.tab_title .. bell .. ' '
  end

  -- 자동 — cwd 기반
  local cwd_short = 'shell'
  if pane.current_working_dir then
    local p = pane.current_working_dir.file_path or tostring(pane.current_working_dir)
    cwd_short = p:match('([^/\\]+)[/\\]?$') or 'shell'
  end
  local title = pane.title or ''
  local icon = title:lower():find('claude') and '🤖 ' or ''
  return ' ' .. (tab.tab_index + 1) .. ': ' .. icon .. cwd_short .. bell .. ' '
end)

-- ========== Bell → Windows toast notification ==========
wezterm.on('bell', function(window, pane)
  window:toast_notification(
    'Claude attention needed',
    'pane ' .. tostring(pane:pane_id()) .. ' (' .. (pane:get_title() or 'agent') .. ')',
    nil,
    4000
  )
end)

-- ========== Build launch_menu from discovered workspaces ==========
config.launch_menu = {}
for _, ws in ipairs(workspaces) do
  table.insert(config.launch_menu, {
    label = '🤖 Claude · ' .. ws.name,
    cwd = ws.path,
    args = { 'cmd.exe', '/k', 'claude', '--continue' },
  })
end
-- 추가 — PowerShell 진입용 entry (각 workspace 의 fresh shell)
for _, ws in ipairs(workspaces) do
  table.insert(config.launch_menu, {
    label = '📜 PowerShell · ' .. ws.name,
    cwd = ws.path,
    args = { 'powershell.exe', '-NoLogo' },
  })
end

-- ========== Build key bindings for first N workspaces (Ctrl+Shift+1..9) ==========
-- 주의: WezTerm 의 key 는 소문자 + mods 명시. 대문자 ('R', 'L', 'P') 는 modifier 인식 꼬임.
-- WezTerm default 유지 (override X): Ctrl+Shift+R = Reload Config (config 갱신 시 유용)
config.keys = {
  -- 패널 분할 / 이동 / 닫기
  -- 일반 (Ctrl+Shift+D/S): plain shell — 현재 pane 의 cwd 상속, plain cmd
  { key = 'd', mods = 'CTRL|SHIFT', action = act.SplitHorizontal { domain = 'CurrentPaneDomain' } },
  { key = 's', mods = 'CTRL|SHIFT', action = act.SplitVertical   { domain = 'CurrentPaneDomain' } },
  -- claude variant (Ctrl+Shift+Alt+D/S): cwd 상속 + claude --continue 자동
  -- 주의: 현재 pane 이 이미 claude --continue 면 같은 conv-id race condition 위험.
  -- 보통 plain shell pane 에서 cd 한 후 claude split 하는 패턴 권장.
  { key = 'd', mods = 'CTRL|SHIFT|ALT', action = act.SplitHorizontal {
    domain = 'CurrentPaneDomain',
    args = { 'cmd.exe', '/k', 'claude', '--continue' },
  } },
  { key = 's', mods = 'CTRL|SHIFT|ALT', action = act.SplitVertical {
    domain = 'CurrentPaneDomain',
    args = { 'cmd.exe', '/k', 'claude', '--continue' },
  } },
  { key = 'LeftArrow',  mods = 'CTRL|SHIFT', action = act.ActivatePaneDirection 'Left' },
  { key = 'RightArrow', mods = 'CTRL|SHIFT', action = act.ActivatePaneDirection 'Right' },
  { key = 'UpArrow',    mods = 'CTRL|SHIFT', action = act.ActivatePaneDirection 'Up' },
  { key = 'DownArrow',  mods = 'CTRL|SHIFT', action = act.ActivatePaneDirection 'Down' },
  { key = 'w', mods = 'CTRL|SHIFT', action = act.CloseCurrentPane { confirm = true } },

  -- 패널 크기 조정 — Alt+arrow + vim 스타일 (Alt+arrow 가 shell 에 먹힐 때)
  { key = 'LeftArrow',  mods = 'ALT', action = act.AdjustPaneSize { 'Left', 3 } },
  { key = 'RightArrow', mods = 'ALT', action = act.AdjustPaneSize { 'Right', 3 } },
  { key = 'UpArrow',    mods = 'ALT', action = act.AdjustPaneSize { 'Up', 3 } },
  { key = 'DownArrow',  mods = 'ALT', action = act.AdjustPaneSize { 'Down', 3 } },
  { key = 'h', mods = 'CTRL|SHIFT|ALT', action = act.AdjustPaneSize { 'Left', 3 } },
  { key = 'l', mods = 'CTRL|SHIFT|ALT', action = act.AdjustPaneSize { 'Right', 3 } },
  { key = 'k', mods = 'CTRL|SHIFT|ALT', action = act.AdjustPaneSize { 'Up', 3 } },
  { key = 'j', mods = 'CTRL|SHIFT|ALT', action = act.AdjustPaneSize { 'Down', 3 } },

  -- Tab rename (Ctrl+Shift+E for Edit name) — Ctrl+Shift+R 은 default ReloadConfig 보존
  { key = 'e', mods = 'CTRL|SHIFT', action = act.PromptInputLine {
    description = 'Tab title (빈 값 = cwd 자동 복귀):',
    action = wezterm.action_callback(function(window, pane, line)
      if line ~= nil then
        window:active_tab():set_title(line)
      end
    end),
  }},

  -- Launcher — 우리 launch_menu + workspaces 만 (default actions 노이즈 제거)
  { key = 'l', mods = 'CTRL|SHIFT', action = act.ShowLauncherArgs {
    flags = 'FUZZY|LAUNCH_MENU_ITEMS|WORKSPACES',
    title = '🚀 Launcher (Workspaces + Custom)',
  }},
  -- Command palette (모든 wezterm action — search 가능)
  { key = 'p', mods = 'CTRL|SHIFT', action = act.ActivateCommandPalette },

  -- ===== resurrect.wezterm — layout save/load =====
  -- Ctrl+Alt+S: 현재 workspace 의 layout 을 disk 에 저장 (manual checkpoint)
  { key = 's', mods = 'CTRL|ALT', action = wezterm.action_callback(function(win, pane)
    if not ok_resurrect then
      win:toast_notification('resurrect.wezterm', 'plugin not loaded — install 확인', nil, 3000)
      return
    end
    resurrect.state_manager.save_state(resurrect.workspace_state.get_workspace_state())
    win:toast_notification('resurrect.wezterm', '✓ workspace layout saved', nil, 2000)
  end) },
  -- Ctrl+Alt+R: 저장된 layout 중 picker 로 선택 후 복원
  { key = 'r', mods = 'CTRL|ALT', action = wezterm.action_callback(function(win, pane)
    if not ok_resurrect then
      win:toast_notification('resurrect.wezterm', 'plugin not loaded', nil, 3000)
      return
    end
    resurrect.fuzzy_loader.fuzzy_load(win, pane, function(id, label)
      local type = string.match(id, '^([^/]+)')
      id = string.match(id, '([^/]+)$')
      id = string.match(id, '(.+)%..+$')
      local opts = {
        relative = true,
        restore_text = true,
        on_pane_restore = resurrect.tab_state.default_on_pane_restore,
      }
      if type == 'workspace' then
        local state = resurrect.state_manager.load_state(id, 'workspace')
        resurrect.workspace_state.restore_workspace(state, opts)
      end
    end)
  end) },
}

-- Workspace 단축키: Ctrl+Shift+1..9 → WezTerm Workspace 격리 환경 진입
-- 1번 = dev-workspace, 2번 = cir-cti-workspace, ... (discover 순서 기반, dev-workspace 항상 1)
-- 동작:
--   - 해당 workspace 가 이미 존재하면 switch (기존 tabs/panes 그대로)
--   - 없으면 새로 생성 + 첫 pane 에 master claude --continue
local function switch_or_create_workspace(ws, with_siblings)
  return wezterm.action_callback(function(window, pane)
    local existing = wezterm.mux.get_workspace_names() or {}
    local exists = false
    for _, n in ipairs(existing) do if n == ws.name then exists = true end end

    if not exists then
      -- 신규 생성 — 그 workspace 에 master claude pane spawn
      local _, ws_pane, _ = wezterm.mux.spawn_window {
        workspace = ws.name,
        cwd = ws.path,
        args = { 'cmd.exe', '/k', 'claude', '--continue' },
      }
      if with_siblings and ws_pane then
        local siblings = discover_siblings(ws.name, ws.path)
        local current = ws_pane
        for j, sib in ipairs(siblings) do
          if j > 3 then break end -- 최대 3 sibling
          current = current:split {
            direction = (j == 1) and 'Right' or 'Bottom',
            cwd = sib.path,
            args = { 'cmd.exe', '/k' },
          }
        end
      end
    end

    -- 항상 switch (생성 직후 또는 이미 존재했던 경우)
    window:perform_action(act.SwitchToWorkspace { name = ws.name }, pane)
  end)
end

for i, ws in ipairs(workspaces) do
  if i <= 9 then
    -- Ctrl+Shift+N: workspace 단독 master pane
    table.insert(config.keys, {
      key = tostring(i),
      mods = 'CTRL|SHIFT',
      action = switch_or_create_workspace(ws, false),
    })
    -- Ctrl+Shift+Alt+N: workspace + sibling 서비스 패널 자동 split
    table.insert(config.keys, {
      key = tostring(i),
      mods = 'CTRL|SHIFT|ALT',
      action = switch_or_create_workspace(ws, true),
    })
  end
end

-- Workspace picker (Ctrl+Shift+Space) — 이미 wezterm default 이나 명시
table.insert(config.keys, {
  key = ' ',
  mods = 'CTRL|SHIFT',
  action = act.ShowLauncherArgs {
    flags = 'FUZZY|WORKSPACES',
    title = '🔀 Switch Workspace',
  },
})

-- (Tab rename 은 위 config.keys 의 Ctrl+Shift+E 로 정의됨)

-- ========== Preset 1: 🔭 Monitor tab — 모든 workspace 그리드 (Ctrl+Shift+0) ==========
-- 모든 *-workspace 의 claude --continue 를 한 tab 의 grid 에 띄움. Agent View 로
-- 각 workspace 의 subagent 모니터링용.
table.insert(config.keys, {
  key = '0',
  mods = 'CTRL|SHIFT',
  action = wezterm.action_callback(function(window, current_pane)
    if #workspaces == 0 then return end
    local mux_win = window:mux_window()
    local tab, first_pane = mux_win:spawn_tab {
      cwd = workspaces[1].path,
      args = { 'cmd.exe', '/k', 'claude', '--continue' },
    }
    tab:set_title('🔭 Monitor')

    -- 최대 4개 패널까지 (2x2 grid)
    local current = first_pane
    for i = 2, math.min(#workspaces, 4) do
      local dir
      if i == 2 then dir = 'Right'    -- 우상
      elseif i == 3 then dir = 'Bottom' -- 좌하 (current = first_pane 의 split)
                       current = first_pane
      else dir = 'Bottom' end           -- 우하
      current = current:split {
        direction = dir,
        cwd = workspaces[i].path,
        args = { 'cmd.exe', '/k', 'claude', '--continue' },
      }
    end
  end),
})

-- ========== Preset 2: 🔍 Search tab — claude + codex 좌우 분할 (Ctrl+Shift+/) ==========
-- 빠른 검색 / 리서치 용. claude + codex 양쪽에 같은 질문 던져서 비교 가능.
table.insert(config.keys, {
  key = '/',
  mods = 'CTRL|SHIFT',
  action = wezterm.action_callback(function(window, current_pane)
    local mux_win = window:mux_window()
    local tab, claude_pane = mux_win:spawn_tab {
      cwd = (workspaces[1] and workspaces[1].path) or wezterm.home_dir,
      args = { 'cmd.exe', '/k', 'claude', '--continue' },
    }
    tab:set_title('🔍 Search')
    claude_pane:split {
      direction = 'Right',
      cwd = (workspaces[1] and workspaces[1].path) or wezterm.home_dir,
      args = { 'cmd.exe', '/k', 'codex' },
    }
  end),
})

-- discover_siblings 는 위 switch_or_create_workspace 에서 사용
function discover_siblings(workspace_name, workspace_path)
  local prefix = workspace_name:gsub('-workspace$', '')
  local parent = workspace_path:gsub('/[^/]+$', '')
  local siblings = {}
  for _, role in ipairs({ 'fe', 'be', 'container', 'scanner', 'extension', 'dashboard' }) do
    if wezterm.glob(prefix .. '-' .. role, parent)[1] then
      table.insert(siblings, { role = role, path = parent .. '/' .. prefix .. '-' .. role })
    end
  end
  return siblings
end

-- ========== Diagnostic — log 에 발견된 workspace 기록 ==========
-- 보기: wezterm -- show-log (검색: "Workspace discovery")
local function discover_summary()
  if #workspaces == 0 then
    return 'NONE — WORKSPACE_ROOTS check 필요'
  end
  local parts = {}
  for i, ws in ipairs(workspaces) do
    table.insert(parts, '[' .. i .. '] ' .. ws.name .. ' → ' .. ws.path)
  end
  return table.concat(parts, '\n')
end
wezterm.log_info('Workspace discovery: ' .. discover_summary())

-- ========== Startup ==========
-- 모델 (우선순위):
-- 1) mux 가 살아있고 windows 가 있으면 그것에 attach (사용자가 만든 layout 복원)
-- 2) resurrect plugin 의 disk-saved state 가 있으면 자동 복원 (PC 재시작 후 layout 복원)
-- 3) 어느 것도 없으면 plain shell 1 pane at WORKSPACE_ROOTS[1] (fresh first boot)
wezterm.on('gui-startup', function(cmd)
  local mux_windows = wezterm.mux.all_windows()
  if mux_windows and #mux_windows > 0 then
    return  -- existing mux, attach
  end

  -- 시도: resurrect 자동 복원
  if ok_resurrect and resurrect.state_manager.resurrect_on_gui_startup then
    local pcall_ok = pcall(resurrect.state_manager.resurrect_on_gui_startup, cmd)
    if pcall_ok then
      -- resurrect 가 layout 복원 시도 — 빈 mux 면 spawn 한 게 있을 것. 더 안 함.
      local after = wezterm.mux.all_windows()
      if after and #after > 0 then return end
    end
  end

  -- fallback: plain shell at dev parent dir
  wezterm.mux.spawn_window {
    cwd = WORKSPACE_ROOTS[1],
    args = { 'cmd.exe', '/k' },
  }
end)

-- ========== Misc ==========
config.scrollback_lines = 10000
config.enable_scroll_bar = true
config.mouse_bindings = {
  {
    event = { Up = { streak = 1, button = 'Left' } },
    mods = 'CTRL',
    action = act.OpenLinkAtMouseCursor,
  },
}

return config
