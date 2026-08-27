local wezterm = require 'wezterm'
local claude = require 'claude'
local config = wezterm.config_builder()



config.keys = require("keybinds").keys
config.key_tables = require("keybinds").key_tables

config.automatically_reload_config = true
config.font_size = 15.0
config.use_ime = true
config.window_background_opacity = 0.85
config.macos_window_background_blur =20
config.window_decorations = "RESIZE"

config.window_frame = {
  inactive_titlebar_bg = "none",
  active_titlebar_bg = "none",
  font_size = 15.0,
}

config.window_background_gradient = {
   colors = { "#000000" },
 }

config.show_new_tab_button_in_tab_bar = false

-- Pane split line
config.colors = {
  split = '#ffaa00',
}
config.inactive_pane_hsb = {
  saturation = 0.8,
  brightness = 0.6,
}

local SOLID_LEFT_ARROW = wezterm.nerdfonts.ple_lower_right_triangle
local SOLID_RIGHT_ARROW = wezterm.nerdfonts.ple_upper_left_triangle



wezterm.on("format-tab-title", function(tab, tabs, panes, config, hover, max_width)
   local background = "#5c6d74"
   local foreground = "#FFFFFF"
   local edge_background = "none"

   if tab.is_active then
     background = "#ae8b2d"
     foreground = "#FFFFFF"
   end

   -- 非アクティブタブで対応が必要な Claude は背景色でも目立たせる（waiting / done のみ）
   local attention = claude.attention_bg(tab)
   if attention ~= nil then
     background = attention
     foreground = "#FFFFFF"
   end

   local edge_foreground = background

   -- waiting / done のときだけ先頭に記号を付ける。
   -- working / idle / 状態なしのときは記号を付けず、監視機能導入前と同じ表示にする
   local prefix = claude.status_prefix(tab)
   local title
   if prefix ~= nil then
     -- 記号は左の余白に置く。こうするとタイトルの開始位置が通常のタブと揃う
     title = " " .. prefix .. " " .. wezterm.truncate_right(tab.active_pane.title, max_width - 3) .. "   "
   else
     -- 状態が無いタブ（Shell / working / idle）は監視機能を入れる前と完全に同じ表示
     title = "   " .. wezterm.truncate_right(tab.active_pane.title, max_width - 1) .. "   "
   end

   return {
     { Background = { Color = edge_background } },
     { Foreground = { Color = edge_foreground } },
     { Text = SOLID_LEFT_ARROW },
     { Background = { Color = background } },
     { Foreground = { Color = foreground } },
     { Text = title },
     { Background = { Color = edge_background } },
     { Foreground = { Color = edge_foreground } },
     { Text = SOLID_RIGHT_ARROW },

   }
 end)


-- 現在の Workspace 名だけを表示する（従来どおりの見た目）
local function workspace_only_status(window)
  return wezterm.format {
    { Foreground = { Color = "#9aa5aa" } },
    { Text = " " .. window:active_workspace() .. "  " },
  }
end

-- ウィンドウ内の全タブ・全 pane を走査し、CLAUDE_STATUS を持つ pane を集める。
-- 「CLAUDE_STATUS を持つ pane 1つ = Claude セッション1つ」として数える
local function collect_claude_sessions(window)
  local sessions = {}

  local mux_window = window:mux_window()
  if mux_window == nil then
    return sessions
  end

  for _, tab_info in ipairs(mux_window:tabs_with_info()) do
    for _, pane in ipairs(tab_info.tab:panes()) do
      local status = pane:get_user_vars().CLAUDE_STATUS
      if status ~= nil and status ~= '' then
        table.insert(sessions, {
          name = claude.claude_name(pane),
          status = status,
          tab_index = tab_info.index,
        })
      end
    end
  end

  return sessions
end

-- 同名セッションが複数あるときは「名前#<タブ番号>」で区別する
-- （タブ番号は tab_index + 1）。渡された配列を破壊的に更新する
local function disambiguate_names(sessions)
  local counts = {}
  for _, s in ipairs(sessions) do
    counts[s.name] = (counts[s.name] or 0) + 1
  end

  for _, s in ipairs(sessions) do
    if counts[s.name] > 1 then
      s.display_name = s.name .. '#' .. (s.tab_index + 1)
    else
      s.display_name = s.name
    end
  end
end

-- タブバーが使っているおおよその幅を見積もる（各タブのタイトル幅 + 4 桁程度）
local function estimate_tab_bar_width(mux_window)
  local width = 0
  for _, tab_info in ipairs(mux_window:tabs_with_info()) do
    -- タブタイトルは未設定のことが多いので、その場合は実際に描画される
    -- アクティブ pane のタイトルを使う
    local title = tab_info.tab:get_title() or ''
    if title == '' then
      local ok, pane_title = pcall(function()
        return tab_info.tab:active_pane():get_title()
      end)
      if ok and pane_title ~= nil then
        title = pane_title
      end
    end
    width = width + wezterm.column_width(title) + 4
  end
  return width
end

-- Claude の状態を集計して右ステータスの文字列を組み立てる。
-- 表示順は ●N（working 数） → "! 名前"（waiting） → "✓ 名前"（done） → Workspace 名
-- 幅が足りないときは Workspace 名 → ●N → done の名前 の順に落とす（waiting は最後まで残す）
local function right_status(window)
  local mux_window = window:mux_window()
  local workspace_name = window:active_workspace()

  if mux_window == nil then
    return workspace_only_status(window)
  end

  local sessions = collect_claude_sessions(window)

  -- Claude の状態が1つも無いときは、従来どおり Workspace 名だけを表示する
  if #sessions == 0 then
    return workspace_only_status(window)
  end

  local working_count = 0
  local display_sessions = {}

  for _, s in ipairs(sessions) do
    if s.status == 'working' then
      working_count = working_count + 1
    elseif s.status == 'waiting' or s.status == 'done' then
      table.insert(display_sessions, s)
    end
    -- idle と状態なしは表示しない
  end

  -- 名前の重複解決は、実際に名前を表示する waiting / done の間だけで行う
  disambiguate_names(display_sessions)

  local waiting_names = {}
  local done_names = {}
  for _, s in ipairs(display_sessions) do
    if s.status == 'waiting' then
      table.insert(waiting_names, s.display_name)
    else
      table.insert(done_names, s.display_name)
    end
  end

  -- 幅の見積もり: 端末の桁数からタブバーの使用幅を引いた残りを予算とする概算
  local cols = 0
  local ok, dims = pcall(function() return window:active_pane():get_dimensions() end)
  if ok and dims ~= nil then
    cols = dims.cols
  end
  local budget = math.max(cols - estimate_tab_bar_width(mux_window), 0)

  local show_workspace = true
  local show_working = working_count > 0
  local visible_done = {}
  for _, n in ipairs(done_names) do
    table.insert(visible_done, n)
  end

  -- 表示する要素（segment）を今の状態から組み立てる
  local function build_segments()
    local segs = {}

    if show_working then
      table.insert(segs, { text = '●' .. working_count, color = '#9aa5aa' })
    end

    for _, n in ipairs(waiting_names) do
      table.insert(segs, { text = '! ' .. n, color = '#ff8a75' })
    end

    for _, n in ipairs(visible_done) do
      table.insert(segs, { text = '✓ ' .. n, color = '#7fc98f' })
    end

    if show_workspace then
      -- Workspace 名の前だけ区切りを広めにとる（従来の右ステータスの見た目に合わせる）
      table.insert(segs, { text = ' ' .. workspace_name, color = '#9aa5aa' })
    end

    return segs
  end

  local function segments_width(segs)
    local w = 0
    for i, seg in ipairs(segs) do
      w = w + wezterm.column_width(seg.text)
      if i > 1 then
        w = w + 2 -- 区切りのスペース2つ
      end
    end
    return w
  end

  local segs = build_segments()

  -- ①Workspace 名 → ②●N → ③done の名前 の順に落とす（waiting の名前は落とさない）
  if segments_width(segs) > budget and show_workspace then
    show_workspace = false
    segs = build_segments()
  end

  if segments_width(segs) > budget and show_working then
    show_working = false
    segs = build_segments()
  end

  while segments_width(segs) > budget and #visible_done > 0 do
    table.remove(visible_done)
    segs = build_segments()
  end

  if #segs == 0 then
    return workspace_only_status(window)
  end

  local formatted = { { Text = ' ' } }
  for i, seg in ipairs(segs) do
    if i > 1 then
      table.insert(formatted, { Text = '  ' })
    end
    table.insert(formatted, { Foreground = { Color = seg.color } })
    table.insert(formatted, { Text = seg.text })
  end
  table.insert(formatted, { Text = '  ' })

  return wezterm.format(formatted)
end

wezterm.on("update-right-status", function(window, pane)
  window:set_right_status(right_status(window))
end)

-- Claude Code の状態が変わったら、通知の判定とタブバーの再描画を行う
wezterm.on("user-var-changed", function(window, pane, name, value)
  if name ~= "CLAUDE_STATUS" then
    return
  end

  -- 動作確認とトラブルシュート用（WezTerm の GUI ログに残る）
  wezterm.log_info("CLAUDE_STATUS pane=" .. pane:pane_id() .. " value=" .. tostring(value))

  claude.on_status_changed(window, pane)

  -- 右ステータスを更新して即座に再描画させる
  window:set_right_status(right_status(window))
end)

return config
