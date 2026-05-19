-- WezTerm config — Claude Code multi-workspace TUI on Windows
-- Generic: c:/Users/erako/Documents/dev/*-workspace 자동 discover
--
-- 추가 / 삭제 시 wezterm 만 재시작하면 launcher + 키바인딩 자동 갱신.
-- 새 workspace 생성: dev-workspace 의 /setup --kind=workspace <name> →
-- 그 결과로 lab 또는 dev/ 아래 <name>-workspace 디렉토리 생성됨 → 자동 인식.
--
-- Install:
--   winget install wez.wezterm
-- Apply:
--   PowerShell (관리자): mklink /D 또는 New-Item -ItemType SymbolicLink
--     -Path $env:USERPROFILE\.wezterm.lua
--     -Target c:\Users\erako\Documents\dev\dev-workspace\infra\wezterm\wezterm.lua
-- 또는 단순 copy
--
-- 자세한 설명: ../docs/CLI-SETUP.md

local wezterm = require 'wezterm'
local config = wezterm.config_builder()
local act = wezterm.action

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

-- ========== Appearance ==========
config.font = wezterm.font 'Cascadia Code'
config.font_size = 11.0
config.color_scheme = 'Tokyo Night'
config.window_decorations = 'RESIZE'
config.tab_bar_at_bottom = false
config.use_fancy_tab_bar = true
config.show_new_tab_button_in_tab_bar = true

-- ========== Tab title: cwd 마지막 dir + 🤖 (claude) + 🔔 (bell) ==========
wezterm.on('format-tab-title', function(tab, tabs, panes, conf, hover, max_width)
  local pane = tab.active_pane
  local cwd_short = 'shell'
  if pane.current_working_dir then
    local p = pane.current_working_dir.file_path or tostring(pane.current_working_dir)
    cwd_short = p:match('([^/\\]+)[/\\]?$') or 'shell'
  end
  local bell = (pane.has_unseen_output and not tab.is_active) and ' 🔔' or ''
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
config.keys = {
  -- 패널 분할 / 이동 / 크기 / 닫기
  { key = 'd', mods = 'CTRL|SHIFT', action = act.SplitHorizontal { domain = 'CurrentPaneDomain' } },
  { key = 's', mods = 'CTRL|SHIFT', action = act.SplitVertical   { domain = 'CurrentPaneDomain' } },
  { key = 'LeftArrow',  mods = 'CTRL|SHIFT', action = act.ActivatePaneDirection 'Left' },
  { key = 'RightArrow', mods = 'CTRL|SHIFT', action = act.ActivatePaneDirection 'Right' },
  { key = 'UpArrow',    mods = 'CTRL|SHIFT', action = act.ActivatePaneDirection 'Up' },
  { key = 'DownArrow',  mods = 'CTRL|SHIFT', action = act.ActivatePaneDirection 'Down' },
  { key = 'LeftArrow',  mods = 'ALT', action = act.AdjustPaneSize { 'Left', 3 } },
  { key = 'RightArrow', mods = 'ALT', action = act.AdjustPaneSize { 'Right', 3 } },
  { key = 'UpArrow',    mods = 'ALT', action = act.AdjustPaneSize { 'Up', 3 } },
  { key = 'DownArrow',  mods = 'ALT', action = act.AdjustPaneSize { 'Down', 3 } },
  { key = 'w', mods = 'CTRL|SHIFT', action = act.CloseCurrentPane { confirm = true } },

  -- Launcher + Command palette
  { key = 'L', mods = 'CTRL|SHIFT', action = act.ShowLauncher },
  { key = 'P', mods = 'CTRL|SHIFT', action = act.ActivateCommandPalette },
}

-- Workspace shortcuts: Ctrl+Shift+1 → 첫 번째 discovered (=dev-workspace), 2, 3, ..., 9
for i, ws in ipairs(workspaces) do
  if i <= 9 then
    table.insert(config.keys, {
      key = tostring(i),
      mods = 'CTRL|SHIFT',
      action = act.SpawnCommandInNewTab {
        label = ws.name,
        cwd = ws.path,
        args = { 'cmd.exe', '/k', 'claude', '--continue' },
      },
    })
  end
end

-- ========== Diagnostic — 시작 시 발견된 workspace 목록 toast + log ==========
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

-- wezterm log (보기: wezterm.log 또는 wezterm -- show-log)
wezterm.log_info('Workspace discovery: ' .. discover_summary())

-- ========== Startup ==========
-- 1개 워크스페이스만 있으면 단독, 2개 이상이면 첫 두 개 좌우 분할.
-- 사용자가 원하면 Ctrl+Shift+L 로 추가 workspace launch.
wezterm.on('gui-startup', function(cmd)
  if #workspaces == 0 then
    -- workspace 미발견 — 사용자에게 알림 + 빈 shell 만
    local _, _, window = wezterm.mux.spawn_window {
      cwd = WORKSPACE_ROOTS[1],
      args = { 'cmd.exe', '/k', 'echo No workspace discovered under ' .. WORKSPACE_ROOTS[1] .. ' (looking for ' .. WORKSPACE_GLOB .. ')' },
    }
    return
  end

  local first = workspaces[1]
  local _, left_pane, window = wezterm.mux.spawn_window {
    cwd = first.path,
    args = { 'cmd.exe', '/k', 'claude', '--continue' },
  }

  -- toast on first GUI window — 발견된 workspace 명시
  window:gui_window():toast_notification(
    'WezTerm — ' .. #workspaces .. ' workspaces found',
    discover_summary(),
    nil,
    6000
  )

  if workspaces[2] then
    left_pane:split {
      direction = 'Right',
      cwd = workspaces[2].path,
      args = { 'cmd.exe', '/k', 'claude', '--continue' },
    }
  end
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
