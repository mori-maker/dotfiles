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
-- 色だけでなく記号でも判別できるようにする（§8）。
-- sound は音だけで用件を判別できるよう waiting / done で鳴らし分ける
local STATUS = {
  working = { icon = '●', label = 'WORKING', bg = '#3a6ea5', sound = nil },
  waiting = { icon = '!', label = 'WAITING', bg = '#b04a2f',
              sound = '/System/Library/Sounds/Funk.aiff' },
  done    = { icon = '✓', label = 'DONE',    bg = '#3f7d4f',
              sound = '/System/Library/Sounds/Glass.aiff' },
  idle    = { icon = '○', label = 'IDLE',    bg = nil,       sound = nil },
}

-- 状態の優先度（タブ内に複数 pane があるとき、数値が大きいほど優先して表示する）
-- waiting > done > working > idle
local STATUS_PRIORITY = { waiting = 4, done = 3, working = 2, idle = 1 }

-- 通知と音を出す状態（§10）
local ALERT_ON = { waiting = true, done = true }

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

-- pane または PaneInformation から作業ディレクトリを取得する。
-- Pane オブジェクトはメソッド（get_current_working_dir）、PaneInformation は
-- フィールド（current_working_dir）で持っているため、両方に対応する
local function cwd_of(pane_or_info)
  local ok, cwd = pcall(function()
    return pane_or_info:get_current_working_dir()
  end)

  if not ok then
    -- PaneInformation はメソッドを持たないただのテーブルなので、フィールドから読む
    cwd = pane_or_info.current_working_dir
  end

  if cwd == nil then
    return nil
  end

  -- 新しい WezTerm は Url オブジェクトを返す
  if type(cwd) == 'userdata' then
    local ok2, path = pcall(function() return cwd.file_path end)
    if ok2 then
      return path
    end
    return nil
  end

  -- 古い WezTerm は "file://host/path" 形式の文字列を返す
  if type(cwd) == 'string' then
    return url_decode((cwd:gsub('^file://[^/]*', '')))
  end

  return nil
end

-- pane または PaneInformation からタイトルを取得する（両対応）
local function title_of(pane_or_info)
  local ok, title = pcall(function()
    return pane_or_info:get_title()
  end)
  if ok and title ~= nil and title ~= '' then
    return title
  end

  if pane_or_info.title ~= nil and pane_or_info.title ~= '' then
    return pane_or_info.title
  end

  return nil
end

-- パスの末尾ディレクトリ名を取り出す
local function last_path_segment(path)
  if path == nil then
    return nil
  end
  local trimmed = path:gsub('/+$', '')
  return trimmed:match('([^/]+)$')
end

-- Claude セッションの表示名を返す（Pane / PaneInformation どちらも可）。
-- 作業ディレクトリの末尾ディレクトリ名 → 取れなければタイトル → それも無ければ 'claude'
-- 表示幅が16桁を超える場合は15桁に切って「…」を付ける
function M.claude_name(pane_or_info)
  local name = last_path_segment(cwd_of(pane_or_info))

  if name == nil or name == '' then
    name = title_of(pane_or_info)
  end

  if name == nil or name == '' then
    name = 'claude'
  end

  if wezterm.column_width(name) > 16 then
    name = wezterm.truncate_right(name, 15) .. '…'
  end

  return name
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

-- タブ内で最も優先度の高い状態名（'waiting' / 'done' / 'working' / 'idle'）を返す。
-- format-tab-title に渡るのは Pane ではなく PaneInformation なので、
-- メソッドではなく user_vars フィールドを読む。
-- tab.panes（全 pane の配列）があればそれを、無ければ tab.active_pane を見る
function M.status_name_of(tab)
  local panes = tab.panes
  if panes == nil then
    if tab.active_pane == nil then
      return nil
    end
    panes = { tab.active_pane }
  end

  local best_name = nil
  local best_priority = 0

  for _, pane in ipairs(panes) do
    if pane.user_vars ~= nil then
      local name = pane.user_vars.CLAUDE_STATUS
      if name ~= nil and name ~= '' then
        local priority = STATUS_PRIORITY[name]
        if priority ~= nil and priority > best_priority then
          best_priority = priority
          best_name = name
        end
      end
    end
  end

  return best_name
end

-- タブの状態（STATUS テーブルのエントリ）を返す。互換用のラッパー
function M.status_of(tab)
  local name = M.status_name_of(tab)
  if name == nil then
    return nil
  end
  return STATUS[name]
end

-- タイトル先頭に付ける記号を返す。waiting / done のときだけ記号を付け、
-- working / idle / 状態なしのときは nil（記号なし＝監視機能導入前と同じ表示）
function M.status_prefix(tab)
  local name = M.status_name_of(tab)
  if name == 'waiting' or name == 'done' then
    return STATUS[name].icon
  end
  return nil
end

-- 非アクティブタブで注意が必要な状態のときに使う背景色を返す（§9）。
-- 見ていないタブほど目立たせたいので、非アクティブ時のみ色を上書きする。
-- 対象は waiting / done のみ（working での背景上書きは廃止）
function M.attention_bg(tab)
  if tab.is_active then
    return nil
  end

  local name = M.status_name_of(tab)
  if name ~= 'waiting' and name ~= 'done' then
    return nil
  end

  return STATUS[name].bg
end

-- ============================================
-- macOS 通知と効果音（§10）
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

-- 音は afplay に投げっぱなしにする。再生完了は待たないので
-- タブバーの再描画をブロックしない
local function play_sound(path)
  if path == nil then
    return
  end

  wezterm.background_child_process { '/usr/bin/afplay', path }
end

-- user var が変化したときに呼ばれる。タブバーを即座に再描画させ、
-- 必要なら音を鳴らし、バックグラウンドのタブについて通知する
function M.on_status_changed(window, pane)
  local pane_id = pane:pane_id()
  local status = pane:get_user_vars().CLAUDE_STATUS

  local previous = last_status[pane_id]
  last_status[pane_id] = status

  -- 状態が変わっていなければ何もしない（同じ状態の連投を防ぐ）
  if status == previous then
    return
  end

  if not ALERT_ON[status] then
    return
  end

  local info = STATUS[status]

  -- 音は見ているタブでも鳴らす。画面から目を離していても気づけるようにする
  play_sound(info.sound)

  -- 通知は今見ているペインには出さない。バックグラウンドのものだけ知らせる（§9, §10）
  local active_pane = window:active_pane()
  if active_pane ~= nil and active_pane:pane_id() == pane_id then
    return
  end

  notify('Claude Code: ' .. info.label, pane:get_title())
end

return M
