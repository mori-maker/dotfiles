local wezterm = require 'wezterm'
local act = wezterm.action

local M = {}

-- Workspace の切り替え。ファジー検索付きのランチャを開く
M.switch = act.ShowLauncherArgs { flags = 'FUZZY|WORKSPACES' }

-- Workspace の新規作成。名前を入力すると、その名前の workspace に切り替わる
-- （存在しなければ作成される）
M.create = act.PromptInputLine {
  description = 'New workspace name:',
  action = wezterm.action_callback(function(window, pane, line)
    if line ~= nil and line ~= '' then
      window:perform_action(act.SwitchToWorkspace { name = line }, pane)
    end
  end),
}

return M
