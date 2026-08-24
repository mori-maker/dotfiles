local wezterm = require 'wezterm'
local act = wezterm.action

local M = {}

-- ログインシェル。Finder から WezTerm を起動すると PATH に
-- /opt/homebrew/bin が入らないため、claude は必ずログインシェル経由で起動する
local login_shell = os.getenv('SHELL') or '/bin/zsh'

-- claude 終了時に状態表示を確実に消すためのエスケープシーケンス。
-- SessionEnd フックの発火に依存しないための保険（§16 Test 8）
local CLEAR_STATUS = 'printf "\\033]1337;SetUserVar=CLAUDE_STATUS=\\007"'

-- ============================================
-- 状態の定義
-- ============================================
-- 色だけでなく記号でも判別できるようにする（§8）
local STATUS = {
  working = { icon = '●', label = 'WORKING', bg = '#3a6ea5' },
  waiting = { icon = '!', label = 'WAITING', bg = '#b04a2f' },
  done    = { icon = '✓', label = 'DONE',    bg = '#3f7d4f' },
  idle    = { icon = '○', label = 'IDLE',    bg = nil },
}

-- 通知を出す状態（§10）
local NOTIFY_ON = { waiting = true, done = true }

-- ============================================
-- 作業ディレクトリ
-- ============================================

-- "%20" などのパーセントエンコードを元に戻す
local function url_decode(str)
  return (str:gsub('%%(%x%x)', function(hex)
    return string.char(tonumber(hex, 16))
  end))
end

-- ペインの現在の作業ディレクトリを取得する。
-- WezTerm のバージョンによって Url オブジェクトと文字列のどちらも返りうるため
-- 両方を扱い、取得できなければ nil を返す（呼び出し側は既定の cwd に任せる）
function M.current_cwd(pane)
  local ok, cwd = pcall(function()
    return pane:get_current_working_dir()
  end)
  if not ok or cwd == nil then
    return nil
  end

  -- 新しい WezTerm は Url オブジェクトを返す
  if type(cwd) == 'userdata' then
    return cwd.file_path
  end

  -- 古い WezTerm は "file://host/path" 形式の文字列を返す
  if type(cwd) == 'string' then
    return url_decode((cwd:gsub('^file://[^/]*', '')))
  end

  return nil
end

-- ============================================
-- タブの起動
-- ============================================

-- 現在の cwd を引き継いで新しいタブを開く。
-- args が nil のときは既定のプログラム（ログインシェル）が起動する
local function spawn_in_new_tab(window, pane, args)
  window:perform_action(
    act.SpawnCommandInNewTab {
      cwd = M.current_cwd(pane),
      args = args,
    },
    pane
  )
end

-- 現在の cwd で Claude Code を新しいタブに起動する。
-- claude 終了後は状態表示を消したうえでシェルに戻し、
-- スクロールバックを失わずに再起動できるようにする
function M.spawn_claude(window, pane)
  spawn_in_new_tab(window, pane, {
    login_shell,
    '-l',
    '-c',
    'claude; ' .. CLEAR_STATUS .. '; exec ' .. login_shell .. ' -l',
  })
end

-- 現在の cwd で新しいシェルタブを開く
function M.spawn_shell(window, pane)
  spawn_in_new_tab(window, pane, nil)
end

-- ============================================
-- 状態の取得とタブ表示
-- ============================================

-- タブの状態を返す。format-tab-title に渡るのは Pane ではなく
-- PaneInformation なので、メソッドではなく user_vars フィールドを読む
function M.status_of(tab)
  local pane = tab.active_pane
  if pane == nil or pane.user_vars == nil then
    return nil
  end

  local status = pane.user_vars.CLAUDE_STATUS
  if status == nil or status == '' then
    return nil
  end

  return STATUS[status]
end

-- タイトルの先頭に付ける状態記号を返す（状態が無ければ空白で桁を揃える）
function M.status_icon(tab)
  local status = M.status_of(tab)
  if status == nil then
    return ' '
  end
  return status.icon
end

-- 非アクティブタブで注意が必要な状態のときに使う背景色を返す（§9）。
-- 見ていないタブほど目立たせたいので、非アクティブ時のみ色を上書きする
function M.attention_bg(tab)
  if tab.is_active then
    return nil
  end

  local status = M.status_of(tab)
  if status == nil then
    return nil
  end

  return status.bg
end

-- ============================================
-- macOS 通知（§10）
-- ============================================

-- pane_id ごとに直前の状態を覚えておき、変化した瞬間だけ通知する
local last_status = {}

local function notify(title, message)
  wezterm.background_child_process {
    '/usr/bin/osascript',
    '-e',
    string.format(
      'display notification %q with title %q',
      message,
      title
    ),
  }
end

-- user var が変化したときに呼ばれる。タブバーを即座に再描画させ、
-- 必要ならバックグラウンドのタブについて通知する
function M.on_status_changed(window, pane)
  local pane_id = pane:pane_id()
  local status = pane:get_user_vars().CLAUDE_STATUS

  local previous = last_status[pane_id]
  last_status[pane_id] = status

  -- 状態が変わっていなければ何もしない（同じ状態の連投を防ぐ）
  if status == previous then
    return
  end

  if not NOTIFY_ON[status] then
    return
  end

  -- 今見ているペインは通知しない。バックグラウンドのものだけ知らせる（§9, §10）
  local active_pane = window:active_pane()
  if active_pane ~= nil and active_pane:pane_id() == pane_id then
    return
  end

  local info = STATUS[status]
  notify('Claude Code: ' .. info.label, pane:get_title())
end

return M
