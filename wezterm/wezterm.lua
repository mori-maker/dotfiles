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

   -- 非アクティブタブで対応が必要な Claude は背景色でも目立たせる
   local attention = claude.attention_bg(tab)
   if attention ~= nil then
     background = attention
     foreground = "#FFFFFF"
   end

   local edge_foreground = background

   -- 状態記号を先頭に置く（状態が無いときは空白で桁を揃える）
   local icon = claude.status_icon(tab)
   local title = "  " .. icon .. " " .. wezterm.truncate_right(tab.active_pane.title, max_width - 4) .. "   "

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


-- 右ステータスに現在の Workspace 名を表示する
local function right_status(window)
  return wezterm.format {
    { Foreground = { Color = "#9aa5aa" } },
    { Text = " " .. window:active_workspace() .. "  " },
  }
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
