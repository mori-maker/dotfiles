local wezterm = require 'wezterm'
local act = wezterm.action
local claude = require 'claude'
local workspace = require 'workspace'

local M = {}

M.keys = {
  -- ============================================
  -- Emacs-style cursor movement (terminal input)
  -- ============================================
  { key = 'f', mods = 'CTRL', action = act.SendKey { key = 'RightArrow' } },
  { key = 'b', mods = 'CTRL', action = act.SendKey { key = 'LeftArrow' } },
  { key = 'n', mods = 'CTRL', action = act.SendKey { key = 'DownArrow' } },
  { key = 'p', mods = 'CTRL', action = act.SendKey { key = 'UpArrow' } },
  { key = 'a', mods = 'CTRL', action = act.SendKey { key = 'Home' } },
  { key = 'e', mods = 'CTRL', action = act.SendKey { key = 'End' } },

  -- Word movement (Alt/Meta + f/b)
  { key = 'f', mods = 'ALT', action = act.SendKey { key = 'RightArrow', mods = 'ALT' } },
  { key = 'b', mods = 'ALT', action = act.SendKey { key = 'LeftArrow', mods = 'ALT' } },

  -- ============================================
  -- Emacs-style editing (terminal input)
  -- ============================================
  { key = 'd', mods = 'CTRL', action = act.SendKey { key = 'Delete' } },
  { key = 'h', mods = 'CTRL', action = act.SendKey { key = 'Backspace' } },
  { key = 'k', mods = 'CTRL', action = act.SendString '\x0b' },
  { key = 'u', mods = 'CTRL', action = act.SendString '\x15' },
  { key = 'w', mods = 'CTRL', action = act.SendString '\x17' },
  { key = 'y', mods = 'CTRL', action = act.SendString '\x19' },
  { key = 't', mods = 'CTRL', action = act.SendString '\x14' },
  { key = 'd', mods = 'ALT', action = act.SendString '\x1bd' },

  -- Cancel - C-g
  { key = 'g', mods = 'CTRL', action = act.SendKey { key = 'Escape' } },

  -- Set mark - C-@ (send NUL character for Emacs set-mark-command)
  { key = '@', mods = 'CTRL', action = act.SendString '\x00' },
  { key = '@', mods = 'CTRL|SHIFT', action = act.SendString '\x00' },
  { key = '2', mods = 'CTRL|SHIFT', action = act.SendString '\x00' },  -- US keyboard: Shift+2 = @

  -- ============================================
  -- macOS standard shortcuts (Cmd)
  -- ============================================
  { key = 'c', mods = 'CMD', action = act.CopyTo 'Clipboard' },
  { key = 'v', mods = 'CMD', action = act.PasteFrom 'Clipboard' },
  { key = 'n', mods = 'CMD', action = act.SpawnWindow },
  { key = 't', mods = 'CMD', action = act.SpawnTab 'CurrentPaneDomain' },
  { key = 'w', mods = 'CMD', action = act.CloseCurrentTab { confirm = true } },
  { key = '{', mods = 'CMD|SHIFT', action = act.ActivateTabRelative(-1) },
  { key = '}', mods = 'CMD|SHIFT', action = act.ActivateTabRelative(1) },
  { key = '+', mods = 'CMD|SHIFT', action = act.IncreaseFontSize },
  { key = '-', mods = 'CMD', action = act.DecreaseFontSize },
  { key = '0', mods = 'CMD', action = act.ResetFontSize },
  { key = 'f', mods = 'CMD', action = act.Search 'CurrentSelectionOrEmptyString' },

  -- ============================================
  -- Pane management
  -- ============================================
  { key = 'd', mods = 'CMD', action = act.SplitVertical { domain = 'CurrentPaneDomain' } },
  { key = 'd', mods = 'CMD|SHIFT', action = act.SplitHorizontal { domain = 'CurrentPaneDomain' } },
  { key = 'w', mods = 'CMD|SHIFT', action = act.CloseCurrentPane { confirm = true } },
  { key = '[', mods = 'CMD', action = act.ActivatePaneDirection 'Prev' },
  { key = ']', mods = 'CMD', action = act.ActivatePaneDirection 'Next' },

  -- ============================================
  -- Copy mode (Emacs-style)
  -- ============================================
  { key = 'x', mods = 'CMD|SHIFT', action = act.ActivateCopyMode },

  -- ============================================
  -- Claude Code / Shell の起動
  -- ============================================
  -- 現在の cwd を引き継いで新しいタブに Claude Code を起動
  {
    key = 'c',
    mods = 'CMD|SHIFT',
    action = wezterm.action_callback(function(window, pane)
      claude.spawn_claude(window, pane)
    end),
  },

  -- 現在の cwd を引き継いで新しいシェルタブを開く
  {
    key = 'Enter',
    mods = 'CMD|SHIFT',
    action = wezterm.action_callback(function(window, pane)
      claude.spawn_shell(window, pane)
    end),
  },

  -- ============================================
  -- Workspace
  -- ============================================
  -- Workspace の切り替え（ファジー検索）
  { key = 's', mods = 'CMD|SHIFT', action = workspace.switch },
  -- Workspace の新規作成
  { key = 'n', mods = 'CMD|SHIFT', action = workspace.create },
}

M.key_tables = {
  copy_mode = {
    -- Exit copy mode
    { key = 'g', mods = 'CTRL', action = act.CopyMode 'Close' },
    { key = 'Escape', mods = 'NONE', action = act.CopyMode 'Close' },

    -- Cursor movement
    { key = 'f', mods = 'CTRL', action = act.CopyMode 'MoveRight' },
    { key = 'b', mods = 'CTRL', action = act.CopyMode 'MoveLeft' },
    { key = 'n', mods = 'CTRL', action = act.CopyMode 'MoveDown' },
    { key = 'p', mods = 'CTRL', action = act.CopyMode 'MoveUp' },

    -- Line navigation
    { key = 'a', mods = 'CTRL', action = act.CopyMode 'MoveToStartOfLine' },
    { key = 'e', mods = 'CTRL', action = act.CopyMode 'MoveToEndOfLineContent' },

    -- Word movement
    { key = 'f', mods = 'ALT', action = act.CopyMode 'MoveForwardWord' },
    { key = 'b', mods = 'ALT', action = act.CopyMode 'MoveBackwardWord' },

    -- Page movement
    { key = 'v', mods = 'CTRL', action = act.CopyMode 'PageDown' },
    { key = 'v', mods = 'ALT', action = act.CopyMode 'PageUp' },

    -- Buffer navigation
    { key = '<', mods = 'ALT|SHIFT', action = act.CopyMode 'MoveToScrollbackTop' },
    { key = '>', mods = 'ALT|SHIFT', action = act.CopyMode 'MoveToScrollbackBottom' },

    -- Selection (set mark)
    { key = '@', mods = 'CTRL', action = act.CopyMode { SetSelectionMode = 'Cell' } },

    -- Copy selection (M-w)
    {
      key = 'w',
      mods = 'ALT',
      action = act.Multiple {
        { CopyTo = 'ClipboardAndPrimarySelection' },
        { CopyMode = 'Close' },
      },
    },
  },
}

return M
