-- WezTerm config — Claude Code multi-workspace TUI on Windows
--
-- Install:
--   winget install wez.wezterm
--
-- Apply (one-time):
--   PowerShell:
--     New-Item -ItemType SymbolicLink `
--       -Path "$env:USERPROFILE\.wezterm.lua" `
--       -Target "c:\Users\erako\Documents\dev\dev-workspace\infra\wezterm\wezterm.lua"
--   또는 그냥 복사:
--     copy c:\Users\erako\Documents\dev\dev-workspace\infra\wezterm\wezterm.lua %USERPROFILE%\.wezterm.lua
--
-- Launch:
--   wezterm
--
-- 자세한 설명: ../docs/CLI-SETUP.md

local wezterm = require 'wezterm'
local config = wezterm.config_builder()
local act = wezterm.action

-- ========== Appearance ==========
config.font = wezterm.font 'Cascadia Code'
config.font_size = 11.0
config.color_scheme = 'Tokyo Night'
config.window_decorations = 'RESIZE'
config.tab_bar_at_bottom = false
config.use_fancy_tab_bar = true
config.show_new_tab_button_in_tab_bar = true
config.adjust_window_size_when_changing_font_size = false

-- ========== Tab title: cwd 의 마지막 디렉토리명 + bell flag (cmux 의 attention ring 흉내) ==========
wezterm.on('format-tab-title', function(tab, tabs, panes, conf, hover, max_width)
  local pane = tab.active_pane
  local cwd_uri = pane.current_working_dir
  local cwd_short = 'shell'
  if cwd_uri then
    local p = cwd_uri.file_path or tostring(cwd_uri)
    cwd_short = p:match('([^/\\]+)[/\\]?$') or 'shell'
  end
  -- bell flag — agent 가 attention 필요 (background tab 에서만 표시)
  local bell = (pane.has_unseen_output and not tab.is_active) and ' 🔔' or ''
  -- Claude / claude 표시
  local title = pane.title or ''
  local agent_icon = title:lower():find('claude') and '🤖 ' or ''
  return ' ' .. (tab.tab_index + 1) .. ': ' .. agent_icon .. cwd_short .. bell .. ' '
end)

-- ========== Bell → Windows toast notification (cmux 의 notification ring 대체) ==========
wezterm.on('bell', function(window, pane)
  window:toast_notification(
    'Claude attention needed',
    'pane ' .. tostring(pane:pane_id()) .. ' (' .. (pane:get_title() or 'agent') .. ')',
    nil,
    4000
  )
end)

-- ========== Keybindings ==========
config.keys = {
  -- 패널 분할 (cmux 의 split 단축키)
  { key = 'd', mods = 'CTRL|SHIFT', action = act.SplitHorizontal { domain = 'CurrentPaneDomain' } },
  { key = 's', mods = 'CTRL|SHIFT', action = act.SplitVertical   { domain = 'CurrentPaneDomain' } },

  -- 패널 사이 이동 (Ctrl+Shift+화살표)
  { key = 'LeftArrow',  mods = 'CTRL|SHIFT', action = act.ActivatePaneDirection 'Left' },
  { key = 'RightArrow', mods = 'CTRL|SHIFT', action = act.ActivatePaneDirection 'Right' },
  { key = 'UpArrow',    mods = 'CTRL|SHIFT', action = act.ActivatePaneDirection 'Up' },
  { key = 'DownArrow',  mods = 'CTRL|SHIFT', action = act.ActivatePaneDirection 'Down' },

  -- 패널 크기 조정 (Alt+화살표)
  { key = 'LeftArrow',  mods = 'ALT', action = act.AdjustPaneSize { 'Left', 3 } },
  { key = 'RightArrow', mods = 'ALT', action = act.AdjustPaneSize { 'Right', 3 } },
  { key = 'UpArrow',    mods = 'ALT', action = act.AdjustPaneSize { 'Up', 3 } },
  { key = 'DownArrow',  mods = 'ALT', action = act.AdjustPaneSize { 'Down', 3 } },

  -- 패널 닫기
  { key = 'w', mods = 'CTRL|SHIFT', action = act.CloseCurrentPane { confirm = true } },

  -- Workspace 단축키 — 새 tab 으로 spawn (Ctrl+Shift+1/2/3)
  { key = '1', mods = 'CTRL|SHIFT', action = act.SpawnCommandInNewTab {
    label = 'dev-workspace',
    cwd = 'c:\\Users\\erako\\Documents\\dev\\dev-workspace',
    args = { 'cmd.exe', '/k', 'claude', '--continue' },
  }},
  { key = '2', mods = 'CTRL|SHIFT', action = act.SpawnCommandInNewTab {
    label = 'cir-cti-workspace',
    cwd = 'c:\\Users\\erako\\Documents\\dev\\cir-cti-workspace',
    args = { 'cmd.exe', '/k', 'claude', '--continue' },
  }},
  { key = '3', mods = 'CTRL|SHIFT', action = act.SpawnCommandInNewTab {
    label = 'cir-forensic',  -- 예시 — 필요 시 cir-forensic-workspace 경로로
    cwd = 'c:\\Users\\erako\\Documents\\dev\\cir-forensic-ai-dashboard',
    args = { 'cmd.exe', '/k', 'claude', '--continue' },
  }},

  -- Quick launcher (cmux 의 launch menu 와 유사)
  { key = 'L', mods = 'CTRL|SHIFT', action = act.ShowLauncher },

  -- Command palette
  { key = 'P', mods = 'CTRL|SHIFT', action = act.ActivateCommandPalette },
}

-- ========== Launch menu (Ctrl+Shift+L 또는 마우스로 호출) ==========
config.launch_menu = {
  {
    label = '🤖 Claude · dev-workspace',
    cwd = 'c:\\Users\\erako\\Documents\\dev\\dev-workspace',
    args = { 'cmd.exe', '/k', 'claude', '--continue' },
  },
  {
    label = '🛡️ Claude · cir-cti-workspace',
    cwd = 'c:\\Users\\erako\\Documents\\dev\\cir-cti-workspace',
    args = { 'cmd.exe', '/k', 'claude', '--continue' },
  },
  {
    label = '🤖 Claude · cir-cti-fe',
    cwd = 'c:\\Users\\erako\\Documents\\dev\\cir-cti-fe',
    args = { 'cmd.exe', '/k', 'claude', '--continue' },
  },
  {
    label = '🤖 Claude · cir-cti-be',
    cwd = 'c:\\Users\\erako\\Documents\\dev\\cir-cti-be',
    args = { 'cmd.exe', '/k', 'claude', '--continue' },
  },
  {
    label = '📜 PowerShell · dev-workspace',
    cwd = 'c:\\Users\\erako\\Documents\\dev\\dev-workspace',
    args = { 'powershell.exe', '-NoLogo' },
  },
}

-- ========== Startup: dev + cir-cti 자동 좌우 분할 ==========
wezterm.on('gui-startup', function(cmd)
  local _, dev_pane, window = wezterm.mux.spawn_window {
    cwd = 'c:\\Users\\erako\\Documents\\dev\\dev-workspace',
    args = { 'cmd.exe', '/k', 'claude', '--continue' },
  }
  dev_pane:split {
    direction = 'Right',
    cwd = 'c:\\Users\\erako\\Documents\\dev\\cir-cti-workspace',
    args = { 'cmd.exe', '/k', 'claude', '--continue' },
  }
end)

-- ========== Misc ==========
config.scrollback_lines = 10000
config.enable_scroll_bar = true
config.mouse_bindings = {
  -- Ctrl+클릭으로 URL 열기 (default 이지만 명시)
  {
    event = { Up = { streak = 1, button = 'Left' } },
    mods = 'CTRL',
    action = act.OpenLinkAtMouseCursor,
  },
}

return config
