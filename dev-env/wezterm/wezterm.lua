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

-- ========== resurrect.wezterm plugin — 비활성 (Windows 호환성 issue) ==========
-- 이 plugin (내부 namespace dev.wezterm) 은 init 시 '명령 구문이 올바르지 않습니다'
-- × 3 cmd 에러 발생 (Windows 호환성 문제). 기능 자체 검증 못 한 상태라 일단 비활성.
--
-- 영향:
--   - 자동 layout disk 저장 X
--   - Ctrl+Alt+S / Ctrl+Alt+R 단축키 동작 X (handler 가 no-op)
--   - GUI 종료 후 재실행 = mux daemon 살아있으면 layout 보존 (정상)
--   - PC 재시작 시 = layout 잃음. Ctrl+Shift+1..9 로 즉시 재구성 (1-2초)
--
-- 추후 검토 옵션:
--   - 다른 plugin (smol.wezterm 등)
--   - Native Lua 로 직접 구현
--   - plugin issue tracking
local ok_resurrect = false
local resurrect = nil

-- ========== 사용자 매핑 (직접 편집) ==========
-- LAYOUTS — Ctrl+Shift+<key> (또는 Ctrl+Shift+Alt+<key>) 단축키로 spawn 되는
-- 모든 layout 을 하나의 테이블로 관리. type 으로 종류 구분.
--
-- type 종류:
--   'workspace'       — WezTerm Workspace 격리 환경 진입/생성. siblings 있으면
--                       Ctrl+Shift+Alt+<key> 가 형제 서비스 패널 자동 split.
--   'workspaces-grid' — workspace entries (type='workspace') 의 master claude
--                       처음 max_panes 개를 grid 로 spawn (Monitor 같은 hub).
--   'static'          — panes array 의 명시 panes 를 순서대로 split (Search,
--                       Git lazygit, Dashboard 등 자유 layout).
--
-- 추가/삭제/순서변경 시 wezterm 재시작 (또는 Ctrl+Shift+R 로 reload config).
local LAYOUTS = {
  ---------- Workspace 격리 환경 (type='workspace') ----------
  -- Ctrl+Shift+1 — cir-cti (현재 활성 — workspace 모델 + Agent Teams)
  {
    key = '1', type = 'workspace',
    name = 'cir-cti',
    path = 'c:/Users/erako/Documents/dev/cir-cti-workspace',
    siblings = {
      { role = 'fe', path = 'c:/Users/erako/Documents/dev/cir-cti-fe' },
      { role = 'be', path = 'c:/Users/erako/Documents/dev/cir-cti-be' },
    },
  },
  -- Ctrl+Shift+2 — cir-forensic (legacy — dashboard 이 entry, integrated-context 모델)
  -- 추후 workspace 모델로 마이그레이션 예정 시 path 를 cir-forensic-workspace 로 변경.
  {
    key = '2', type = 'workspace',
    name = 'cir-forensic',
    path = 'c:/Users/erako/Documents/dev/cir-forensic-ai-dashboard',
    siblings = {
      { role = 'be',        path = 'c:/Users/erako/Documents/dev/cir-forensic-ai-be' },
      { role = 'container', path = 'c:/Users/erako/Documents/dev/cir-forensic-ai-container' },
    },
  },
  -- Ctrl+Shift+3 — cir-pentest (legacy — dashboard 이 entry, integrated-context 모델)
  {
    key = '3', type = 'workspace',
    name = 'cir-pentest',
    path = 'c:/Users/erako/Documents/dev/cir-pentest-ai-dashboard',
    siblings = {
      { role = 'be',        path = 'c:/Users/erako/Documents/dev/cir-pentest-ai-be' },
      { role = 'extension', path = 'c:/Users/erako/Documents/dev/cir-pentest-ai-extension' },
      { role = 'scanner',   path = 'c:/Users/erako/Documents/dev/cir-pentest-ai-scanner' },
    },
  },
  -- Ctrl+Shift+4 — dev-workspace (메타 repo: templates / infra / skills 작업)
  -- 0 (Monitor) grid 에도 자동 포함되지만 4 로 직접 진입해서 code 작업 가능.
  {
    key = '4', type = 'workspace',
    name = 'dev-workspace',
    path = 'c:/Users/erako/Documents/dev/dev-workspace',
    siblings = {}, -- 메타 repo 라 서비스 형제 없음
  },

  ---------- 멀티-패널 프리셋 (type='workspaces-grid' / 'static') ----------
  -- Ctrl+Shift+0 — 🔭 Monitor (모든 workspace 의 master claude grid)
  {
    key = '0', type = 'workspaces-grid',
    title = '🔭 Monitor',
    description = 'All workspace masters grid (up to 4, 2x2)',
    max_panes = 4,
  },
  -- Ctrl+Shift+/ — 🔍 Search (claude + codex 좌우 분할)
  -- 주의: cwd 는 dev 부모 (any project 와 무관) + fresh claude (--continue X)
  --       이유: cir-cti 등 main project conv 와 같은 jsonl 동시 write 방지
  --             (race condition + 의도치 않은 /compact 발생 회피).
  --       Search 는 one-off 검색/리서치 용도라 multi-turn 안 이어져도 OK.
  {
    key = '/', type = 'static',
    title = '🔍 Search',
    description = 'Claude + Codex side-by-side (cross-model 검색, isolated cwd)',
    panes = {
      { args = { 'cmd.exe', '/k', 'claude' }, cwd = 'c:/Users/erako/Documents/dev' },
      { args = { 'cmd.exe', '/k', 'codex' },  cwd = 'c:/Users/erako/Documents/dev', direction = 'Right' },
    },
  },
  -- 추가 예시 — 주석 해제 + 수정:
  -- { key = 'g', type = 'static', title = '🐙 Git', panes = {
  --     { args = { 'cmd.exe', '/k', 'lazygit' } } } },
  -- { key = 'd', type = 'static', title = '📊 Dashboard', panes = {
  --     { args = { 'cmd.exe', '/k', 'start http://grafana.internal:3000' } },
  --     { args = { 'cmd.exe', '/k', 'docker stats' }, direction = 'Right' } } },
}

-- ========== 내부: type='workspace' entries 만 추출 (workspaces-grid 등에서 사용) ==========
local workspaces = {}
for _, e in ipairs(LAYOUTS) do
  if e.type == 'workspace' then table.insert(workspaces, e) end
end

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
-- 일반 split (Ctrl+Shift+D/S) / 일반 새 tab (Ctrl+Shift+T) = plain shell at dev/.
-- claude 가 필요하면 명시 단축키 사용 — Ctrl+Shift+1..9 (workspace), 0 (Monitor),
-- / (Search), Alt+N (workspace+sibling). gradle/yarn 같은 BE/FE 서비스도 같은
-- 원리 — 사용자가 plain shell 에서 직접 실행, mux 가 보존.
config.default_prog = { 'cmd.exe', '/k' }
config.default_cwd = 'c:/Users/erako/Documents/dev'  -- 부모 dir (특정 workspace X)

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
        -- siblings 는 WORKSPACES[N].siblings 에서 explicit 으로 받음 (자동 발견 X)
        local siblings = ws.siblings or {}
        local current = ws_pane
        for j, sib in ipairs(siblings) do
          if j > 3 then break end -- 최대 3 sibling (2x2 grid 의 우측 3 패널)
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

-- ========== Workspace picker (Ctrl+Shift+Space) ==========
table.insert(config.keys, {
  key = ' ',
  mods = 'CTRL|SHIFT',
  action = act.ShowLauncherArgs {
    flags = 'FUZZY|WORKSPACES',
    title = '🔀 Switch Workspace',
  },
})

-- ========== Multi-pane preset spawn helper (type='workspaces-grid' / 'static') ==========
-- Find-or-create: 현재 workspace 에 같은 title 의 tab 있으면 그쪽으로 switch,
-- 없으면 새로 생성. → Search/Monitor tab 중복 방지.
local function find_tab_by_title(mux_win, title)
  for _, tab in ipairs(mux_win:tabs()) do
    if tab:get_title() == title then return tab end
  end
  return nil
end

local function spawn_preset(preset)
  return wezterm.action_callback(function(window, current_pane)
    local mux_win = window:mux_window()
    local default_cwd = (workspaces[1] and workspaces[1].path) or wezterm.home_dir

    -- 이미 같은 title 의 tab 있으면 거기로 switch (새로 만들지 않음)
    local existing = find_tab_by_title(mux_win, preset.title)
    if existing then
      existing:activate()
      return
    end

    if preset.type == 'workspaces-grid' then
      if #workspaces == 0 then return end
      local max = preset.max_panes or 4
      local tab, first_pane = mux_win:spawn_tab {
        cwd = workspaces[1].path,
        args = { 'cmd.exe', '/k', 'claude', '--continue' },
      }
      tab:set_title(preset.title)
      local current = first_pane
      for i = 2, math.min(#workspaces, max) do
        local dir
        if i == 2 then dir = 'Right'
        elseif i == 3 then dir = 'Bottom'; current = first_pane
        else dir = 'Bottom' end
        current = current:split {
          direction = dir,
          cwd = workspaces[i].path,
          args = { 'cmd.exe', '/k', 'claude', '--continue' },
        }
      end

    elseif preset.type == 'static' then
      if not preset.panes or #preset.panes == 0 then return end
      local tab, first_pane = mux_win:spawn_tab {
        cwd = preset.panes[1].cwd or default_cwd,
        args = preset.panes[1].args,
      }
      tab:set_title(preset.title)
      local current = first_pane
      for i = 2, #preset.panes do
        local p = preset.panes[i]
        current = current:split {
          direction = p.direction or 'Right',
          cwd = p.cwd or default_cwd,
          args = p.args,
        }
      end
    end
  end)
end

-- ========== LAYOUTS 통합 keybinding 등록 — type 으로 분기 ==========
for _, entry in ipairs(LAYOUTS) do
  if not entry.key then goto continue end

  if entry.type == 'workspace' then
    -- Ctrl+Shift+<key>: workspace 단독 master pane
    table.insert(config.keys, {
      key = entry.key,
      mods = 'CTRL|SHIFT',
      action = switch_or_create_workspace(entry, false),
    })
    -- Ctrl+Shift+Alt+<key>: workspace + sibling 서비스 패널
    table.insert(config.keys, {
      key = entry.key,
      mods = 'CTRL|SHIFT|ALT',
      action = switch_or_create_workspace(entry, true),
    })
  elseif entry.type == 'workspaces-grid' or entry.type == 'static' then
    -- Preset: Ctrl+Shift+<key>
    table.insert(config.keys, {
      key = entry.key,
      mods = 'CTRL|SHIFT',
      action = spawn_preset(entry),
    })
  end

  ::continue::
end

-- ========== Diagnostic — log 에 매핑된 workspace 기록 ==========
-- 보기: wezterm -- show-log (검색: "Workspace mapping")
local function discover_summary()
  if #workspaces == 0 then
    return 'NONE — WORKSPACES list 가 비어있음. wezterm.lua 상단에서 매핑 추가 필요.'
  end
  local parts = {}
  for _, ws in ipairs(workspaces) do
    local k = ws.key or '?'
    table.insert(parts, '[Ctrl+Shift+' .. k .. '] ' .. ws.name .. ' → ' .. ws.path .. ' (siblings: ' .. #(ws.siblings or {}) .. ')')
  end
  return table.concat(parts, '\n')
end
wezterm.log_info('Workspace mapping: ' .. discover_summary())

-- ========== Startup ==========
-- gui-startup handler 제거 — wezterm 의 default 동작에 위임:
--   default_prog + default_cwd (위에서 plain cmd at dev/) 가 첫 window 자동 spawn.
-- 이전 구현은 default 와 충돌해서 2개 tab spawn 됐음 (dev-workspace + dev).
-- mux 살아있는 동안 layout 보존 + Ctrl+Shift+1..9 / Ctrl+Alt+R 로 명시 진입.
--
-- 참고: resurrect plugin 의 auto-restore (resurrect_on_gui_startup) 비활성 유지.
--   복원은 Ctrl+Alt+R 로 수동 트리거.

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
