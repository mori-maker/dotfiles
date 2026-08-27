# WezTerm × Claude Code 複数エージェント運用環境 — 引き継ぎ資料

WezTerm のタブバーを見るだけで、同時に動かしている複数の Claude Code の状態
（処理中 / 要対応 / 完了）が分かる環境の構築手順と設計メモ。

```
[! Claude B] [✓ Claude C] [  Claude A] [  Shell]        Project-A
```

作成日: 2026-08-24

## 構築時の環境

| 対象 | バージョン |
|---|---|
| macOS | 26.5.2 (Apple Silicon) |
| WezTerm | 20240203-110809-5046fc22 (Homebrew cask) |
| Claude Code | 2.1.223 |
| シェル | zsh |

> WezTerm は 2024-02 以降 stable のリリースがないため、この 20240203 が
> 最新安定版。「古いから更新」は不要（`brew upgrade` しても何も起きない）。

---

## 1. 仕組み

```
Claude Code
    │
    │ Hooks (UserPromptSubmit / PermissionRequest / Stop ...)
    ▼
wezterm-claude-status.sh
    │
    │ OSC 1337 SetUserVar=CLAUDE_STATUS=<base64>   ← /dev/tty へ直接書く
    ▼
WezTerm
    │
    ├─ user-var-changed イベント  → macOS 通知の判定
    └─ format-tab-title           → タブに状態記号を表示
```

### 押さえるべき2つの落とし穴

1. **フックの stdout は Claude Code が解釈する。**
   エスケープシーケンスを `echo` すると Claude Code に食われて端末に届かない。
   必ず `> /dev/tty` で制御端末に直接書く。

2. **`format-tab-title` の中では `pane:get_user_vars()` は使えない。**
   このイベントに渡るのは `Pane` ではなく `PaneInformation` で、メソッドを持たない。
   `pane.user_vars.CLAUDE_STATUS` とフィールドとして読む（`tab.panes` の各要素、
   無いバージョンでは `tab.active_pane` にフォールバック）。
   （`pane:get_user_vars()` が使えるのは `user-var-changed` 側。こちらは `Pane`）

---

## 2. ファイル構成

### WezTerm 側（`~/.config/wezterm/`）

| ファイル | 役割 |
|---|---|
| `wezterm.lua` | 全体設定。`format-tab-title` に状態表示、`user-var-changed` / `update-right-status` ハンドラ |
| `keybinds.lua` | キーバインド。Emacs 風バインドと `copy_mode` を含む |
| `claude.lua` | cwd 取得・タブ起動・状態判定・通知 |
| `workspace.lua` | Workspace の切替と作成 |

### Claude Code 側

| ファイル | 役割 |
|---|---|
| `~/.claude/hooks/wezterm-claude-status.sh` | 状態を OSC で WezTerm に通知（要 `chmod +x`） |
| `~/.claude/settings.json` | `hooks` セクションに6イベントを登録 |

---

## 3. 新しい Mac への移行手順

### Step 1. 前提のインストール

```bash
brew install --cask wezterm
brew install --cask claude-code
```

### Step 2. WezTerm 設定を配置

`~/.config/wezterm/` に以下の4ファイルをコピーする。

```
wezterm.lua  keybinds.lua  claude.lua  workspace.lua
```

`automatically_reload_config = true` なので、保存した時点で反映される。

### Step 3. フックスクリプトを配置

`~/.claude/hooks/wezterm-claude-status.sh` を作成し、実行権限を付ける。
（全文は「付録 A」）

```bash
mkdir -p ~/.claude/hooks
# ファイルを配置してから
chmod +x ~/.claude/hooks/wezterm-claude-status.sh
```

### Step 4. settings.json にフックを追記マージ

**`~/.claude/settings.json` を丸ごと上書きしないこと。** 既存のフックが消える。
`hooks` セクションに「付録 B」の6イベントを追記する。

冪等なマージスクリプトは「付録 C」。同じスクリプトが既に登録されていれば
重複追加しないので、何度実行しても安全。

### Step 5. 動作確認

「6. 動作確認」へ。

---

## 4. キーバインド

### 追加したもの

| キー | 動作 |
|---|---|
| `Cmd+Shift+C` | 現在の cwd で新しいタブに Claude Code を起動 |
| `Cmd+Shift+Enter` | 現在の cwd で新しいシェルタブ |
| `Cmd+Shift+S` | Workspace 切替（ファジー検索） |
| `Cmd+Shift+N` | Workspace 新規作成 |

これらは WezTerm デフォルト（242バインド）とも既存の Emacs 設定とも衝突しない。
**別のキーに変える場合は必ず衝突を確認すること:**

```bash
wezterm show-keys | grep -i "<調べたいキー>"
```

### 維持している Emacs 風バインド（変更禁止）

通常操作: `C-f C-b C-n C-p C-a C-e` / `M-f M-b` / `C-d C-h C-k C-u C-w C-y C-t` / `C-g` / `C-@`

Copy Mode（`Cmd+Shift+X` で起動）: `C-f C-b C-n C-p` / `C-a C-e` / `M-f M-b` / `C-v M-v` / `C-@` / `M-w` / `C-g`

---

## 5. 状態の判定

イベント名は Claude Code 2.1.223 の内蔵ドキュメントで確認したもの。
**バージョンが上がったら再確認すること**（確認方法は「8. トラブルシューティング」）。

| フック | 状態 | 記号 | 意味 |
|---|---|---|---|
| `UserPromptSubmit` | `working` | ● | 処理中 |
| `PermissionRequest` | `waiting` | ! | 許可待ち |
| `Notification` | `waiting` | ! | 入力待ち |
| `Stop` | `done` | ✓ | 完了・要確認 |
| `SessionStart` | `idle` | ○ | 待機中 |
| `SessionEnd` | （クリア） | 空白 | 表示を消す |

> タブに実際に記号が出るのは **waiting(`!`) / done(`✓`) のみ**。
> working / idle / 状態なしは記号を付けず、監視機能導入前と同じ表示にしている。
> （優先度は `waiting > done > working > idle`）

### 右ステータス（Claude 全体のサマリー）

`update-right-status` で ウィンドウ内の全タブ・全 pane を走査し、
`CLAUDE_STATUS` を持つ pane 1つを 1 セッションとして集計する。
表示は左から `●N`（working の数）→ `! 名前`（waiting）→ `✓ 名前`（done）→ Workspace 名。
`idle` と状態なしは表示しない。

```
●1  ! myapp  ✓ blog   default
```

- **名前**は pane の作業ディレクトリの末尾（`~/dotfiles` → `dotfiles`）。
  取れなければ pane タイトル、それも無ければ `claude`。16 桁超は 15 桁 + `…`
- 同名が複数あるときは `名前#タブ番号` で区別する
- **幅が足りないとき**は Workspace 名 → `●N` → done の名前 の順に落とす。
  waiting の名前は最後まで残す（対応が必要なものを消さないため）
- 幅は端末の桁数からタブバーの使用幅を引いた概算。等幅前提のため厳密ではない
- タブバーの文字サイズは `window_frame.font_size = 15.0`（本文と同じ）

### 設計上の判断

- **`PermissionRequest` を使うのが肝。** 「許可プロンプトの直前に実行」される
  イベントなので、WAITING を推測ではなく直接判定できる。
- **色だけに頼らない。** 記号でも判別できるようにしている（アクセシビリティ）。
- **非アクティブタブを目立たせる。** `waiting` / `done` のタブは非アクティブ時のみ
  背景色を上書きする。見ていないタブほど気づきたいため。
- **claude 終了時の保険。** `SessionEnd` の発火に依存せず、起動コマンド側でも
  終了直後にクリア用のエスケープシーケンスを出している。

### 通知と音

どちらも `waiting` / `done` に**遷移した瞬間だけ**発火する。
`pane_id` ごとに直前の状態を保持しているので、同じ状態の連投は起きない。
ただし対象範囲が異なる。

| | 対象 | 理由 |
|---|---|---|
| macOS 通知 | **フォーカスしていないペインのみ** | 見ているタブに出しても意味がない |
| 効果音 | **フォーカス中のペインも含めて常に** | 画面から目を離していても気づきたい |

音は状態ごとに鳴らし分ける（`STATUS` テーブルの `sound`）。

| 状態 | 音 | 意図 |
|---|---|---|
| `waiting` | `/System/Library/Sounds/Funk.aiff` | 低め・注意喚起 |
| `done` | `/System/Library/Sounds/Glass.aiff` | 高め・完了感 |

---

## 6. 動作確認

### 自動で確認できるもの

```bash
# 設定がエラーなくロードされるか
wezterm --config-file ~/.config/wezterm/wezterm.lua show-keys | head -3

# 追加キーが登録されたか（4件出れば OK）
wezterm --config-file ~/.config/wezterm/wezterm.lua show-keys \
  | grep -E "user-defined|ShowLauncherArgs|PromptInputLine"

# ログインシェル経由で claude が PATH 解決できるか
/bin/zsh -l -c 'which claude'
```

### 状態通知が届いているかの通しテスト

WezTerm を起動した状態で:

```bash
LOG=~/.local/share/wezterm/wezterm-gui-log-$(pgrep -x wezterm-gui | head -1).txt
H=~/.claude/hooks/wezterm-claude-status.sh

PANE=$(wezterm cli spawn -- /bin/zsh -l -c \
  "export TERM_PROGRAM=WezTerm; $H waiting </dev/null; sleep 6")
sleep 3
grep -a "CLAUDE_STATUS" "$LOG" | tail -3      # value=waiting が出れば OK
wezterm cli kill-pane --pane-id "$PANE"       # 後片付け
```

`wezterm.log_info` を仕込んであるので、状態が届けば GUI ログに残る。

### 手で確認するもの

- `C-a C-e C-b C-f C-p C-n` が従来どおり動く
- `Cmd+Shift+X` → Copy Mode で Emacs 操作が効く
- 日本語 IME が使える
- `Cmd+Shift+C` で Claude タブが起動し、cwd が元のタブと同じ
- Claude を3つ以上同時に起動して、タブごとに別の記号が出る

---

## 7. 他OSへの移植

WezTerm 自体は Linux / Windows でも動くが、**4か所**の書き換えが要る。

### 7.1 修飾キー（必須）

macOS の `CMD` は Linux / Windows に無い。`CTRL` 単体は Emacs バインドで
埋まっているので、`ALT|SHIFT` 系が無難。

```lua
-- keybinds.lua の CMD|SHIFT を置き換える
{ key = 'c',     mods = 'ALT|SHIFT', action = ... },
{ key = 'Enter', mods = 'ALT|SHIFT', action = ... },
{ key = 's',     mods = 'ALT|SHIFT', action = ... },
{ key = 'n',     mods = 'ALT|SHIFT', action = ... },
```

`Cmd+Shift+X`（Copy Mode）も同様に読み替えが必要。
**採用前に必ず `wezterm show-keys | grep ALT` で衝突確認すること。**

### 7.2 通知（必須）

`claude.lua` の `notify()` は `osascript` を使っており macOS 専用。
WezTerm には**クロスプラットフォームの組み込み通知**があるので、そちらに
差し替えるのが最も移植性が高い（20240203 のバイナリに存在を確認済み）。

```lua
-- 差し替え後: window を引数に取る形にする
local function notify(window, title, message)
  window:toast_notification(title, message, nil, 4000)
end

-- 呼び出し側
notify(window, 'Claude Code: ' .. info.label, pane:get_title())
```

`osascript` のまま移植する場合の代替は Linux が `notify-send`、
Windows が PowerShell のトースト。

`play_sound()` の `afplay` も macOS 専用。Linux は `paplay` / `aplay`、
Windows は PowerShell の `[console]::beep` などに読み替える。
`STATUS` テーブルの `sound` に入れているパスも OS ごとに差し替えが必要。

### 7.3 ログインシェル（Linux は概ねそのまま / Windows は要変更）

`claude.lua` は `os.getenv('SHELL')` を使う。Linux はそのまま動く。
Windows には `SHELL` が無いので、`pwsh.exe` などを直接指定する必要がある。

```lua
-- Windows の例
local login_shell = 'pwsh.exe'
```

### 7.4 `/dev/tty`（Windows のみ問題）

フックスクリプトの `> /dev/tty` は macOS / Linux では動くが、
**ネイティブ Windows には `/dev/tty` が無い。**

- **WSL 上で動かすなら変更不要**（これが一番簡単で確実）
- ネイティブ Windows は未検証。移植するなら、コンソールへ直接書く方法を
  自前で用意する必要がある

### 7.5 macOS 固有の設定（任意）

`wezterm.lua` の以下は macOS 専用。他OSでは無視されるか効かない。

```lua
config.macos_window_background_blur = 20
```

### 移植の難易度まとめ

| OS | 難易度 | 備考 |
|---|---|---|
| macOS（別マシン） | そのままコピーで動く | 「3. 移行手順」のとおり |
| Linux | 修飾キーと通知の2か所を変更 | `/dev/tty` はそのまま使える |
| WSL | Linux と同じ | 実質そのまま |
| ネイティブ Windows | 要調査 | `/dev/tty` の代替が必要 |

---

## 8. トラブルシューティング

### タブに状態が出ない

順番に切り分ける。

```bash
# 1. WezTerm 側にイベントが届いているか
LOG=~/.local/share/wezterm/wezterm-gui-log-$(pgrep -x wezterm-gui | head -1).txt
grep -a "CLAUDE_STATUS" "$LOG" | tail

# 2. Lua エラーが出ていないか
grep -aiE "ERROR|attempt to index" "$LOG" | tail

# 3. フックが登録されているか
python3 -c "import json;print(list(json.load(open('$HOME/.claude/settings.json'))['hooks']))"

# 4. スクリプトに実行権限があるか
ls -l ~/.claude/hooks/wezterm-claude-status.sh
```

1 にログが出ない場合、フックが動いていないか `TERM_PROGRAM` が `WezTerm` でない。
スクリプトは WezTerm 以外では意図的に何もしない設計。

### Claude Code のバージョンを上げた後に動かなくなった

フックのイベント名が変わった可能性がある。**推測で直さず、実バイナリから確認する。**

```bash
CLI=$(readlink -f "$(which claude)")
strings -a "$CLI" | grep -E "^\| (PreToolUse|Notification|Stop) \|"
```

イベント一覧の表が出てくるので、`settings.json` をそれに合わせる。

### `Cmd+Shift+C` を押しても何も起きない

```bash
wezterm --config-file ~/.config/wezterm/wezterm.lua show-keys | grep user-defined
```

出てこなければ設定がロードされていない。Lua の構文エラーを疑う。

```bash
luac -p ~/.config/wezterm/*.lua
```

### 起動した Claude タブの cwd が元と違う

WezTerm は macOS では OSC 7 が無くても cwd を取得できる（プロセス情報から補完）。
効かない環境では、シェルの `precmd` で OSC 7 を出す設定を足す。

```bash
# zsh の場合、.zshrc に追加
precmd() { printf '\033]7;file://%s%s\033\\' "$HOST" "$PWD" }
```

---

## 9. 元に戻す

バックアップから復元する。`<TIMESTAMP>` は実際のバックアップ名に置き換える。

```bash
# 現在の設定を退避してから差し替える
mv ~/.config/wezterm ~/.config/wezterm.old
cp -a ~/.config/wezterm.backup.<TIMESTAMP> ~/.config/wezterm
cp ~/.claude/settings.json.backup.<TIMESTAMP> ~/.claude/settings.json
```

フックスクリプト `~/.claude/hooks/wezterm-claude-status.sh` も不要なら取り除く。

設定を変える前に必ずバックアップを取ること。

```bash
TS=$(date +%Y%m%d-%H%M%S)
cp -a ~/.config/wezterm ~/.config/wezterm.backup.$TS
cp -a ~/.claude/settings.json ~/.claude/settings.json.backup.$TS
```

---

## 10. 既知の制約

- 初回通知時に macOS の通知許可が必要。`osascript` 経由のため
  「スクリプトエディタ」名義で表示されることがある
  （`window:toast_notification()` に変えれば WezTerm 名義になる）
- `TERM_PROGRAM` が `WezTerm` 以外の端末ではフックは安全に何もしない
- ペイン分割時は、タブ内の全 pane を走査し優先度
  （`waiting > done > working > idle`）が最も高い状態をタブに表示する
- 複数タブの Claude がほぼ同時に完了すると、その分だけ音が重なって鳴る
  （`afplay` をタブごとに投げるため）
- 状態はタブバーの再描画時に反映される。`update-right-status` が毎秒発火するため
  最大で1秒程度の遅れが出る

---

## 付録 A. フックスクリプト全文

`~/.claude/hooks/wezterm-claude-status.sh`（`chmod +x` を忘れずに）

```bash
#!/bin/bash
# Claude Code の状態を WezTerm の user var (CLAUDE_STATUS) として通知する。
#
# 使い方: wezterm-claude-status.sh <working|waiting|done|idle|clear>
#
# 注意: フックの stdout は Claude Code 側が解釈するため、
#       エスケープシーケンスは必ず制御端末 (/dev/tty) へ直接書き込む。

set -u

# フックは stdin から JSON を受け取るが、ここでは使わないので読み捨てる
cat >/dev/null 2>&1 || true

state="${1:-}"

# WezTerm 以外の端末では何もしない
if [ "${TERM_PROGRAM:-}" != "WezTerm" ]; then
  exit 0
fi

# 制御端末が無い場合（バックグラウンド実行など）は何もしない
if [ ! -w /dev/tty ]; then
  exit 0
fi

# clear は空文字を設定して状態表示を消す
if [ "$state" = "clear" ]; then
  state=""
fi

encoded=$(printf '%s' "$state" | base64 | tr -d '\n')

# OSC 1337 SetUserVar=NAME=BASE64VALUE
printf '\033]1337;SetUserVar=%s=%s\007' "CLAUDE_STATUS" "$encoded" > /dev/tty

exit 0
```

## 付録 B. settings.json に追記する内容

既存の `hooks` に**マージ**する。`<HOME>` は実際の絶対パスに置き換える。

```json
{
  "hooks": {
    "UserPromptSubmit": [
      { "hooks": [{ "type": "command", "command": "<HOME>/.claude/hooks/wezterm-claude-status.sh working" }] }
    ],
    "PermissionRequest": [
      { "hooks": [{ "type": "command", "command": "<HOME>/.claude/hooks/wezterm-claude-status.sh waiting" }] }
    ],
    "Notification": [
      { "hooks": [{ "type": "command", "command": "<HOME>/.claude/hooks/wezterm-claude-status.sh waiting" }] }
    ],
    "Stop": [
      { "hooks": [{ "type": "command", "command": "<HOME>/.claude/hooks/wezterm-claude-status.sh done" }] }
    ],
    "SessionStart": [
      { "hooks": [{ "type": "command", "command": "<HOME>/.claude/hooks/wezterm-claude-status.sh idle" }] }
    ],
    "SessionEnd": [
      { "hooks": [{ "type": "command", "command": "<HOME>/.claude/hooks/wezterm-claude-status.sh clear" }] }
    ]
  }
}
```

## 付録 C. マージ用スクリプト

既存のフックを壊さず、何度実行しても重複しない。

```python
#!/usr/bin/env python3
import json, io, os

p = os.path.expanduser('~/.claude/settings.json')
with io.open(p, encoding='utf-8') as f:
    cfg = json.load(f)

SCRIPT = os.path.expanduser('~/.claude/hooks/wezterm-claude-status.sh')

mapping = {
    "UserPromptSubmit":  "working",
    "PermissionRequest": "waiting",
    "Notification":      "waiting",
    "Stop":              "done",
    "SessionStart":      "idle",
    "SessionEnd":        "clear",
}

hooks = cfg.setdefault('hooks', {})
for event, state in mapping.items():
    lst = hooks.setdefault(event, [])
    already = any(SCRIPT in h.get('command', '')
                  for g in lst for h in g.get('hooks', []))
    if not already:
        lst.append({"hooks": [{"type": "command",
                               "command": "%s %s" % (SCRIPT, state)}]})

with io.open(p, 'w', encoding='utf-8') as f:
    json.dump(cfg, f, indent=2, ensure_ascii=False)
    f.write('\n')
print("done:", sorted(hooks))
```

---

## 移行チェックリスト

- [ ] WezTerm と Claude Code をインストール
- [ ] 既存設定をバックアップ
- [ ] `.lua` 4ファイルを `~/.config/wezterm/` に配置
- [ ] フックスクリプトを配置して `chmod +x`
- [ ] `settings.json` にフックを追記マージ（**上書きしない**）
- [ ] 他OSなら 修飾キー / 通知 / シェル / `/dev/tty` を書き換え
- [ ] `wezterm show-keys` で追加キー4件を確認
- [ ] 通しテストで `CLAUDE_STATUS` がログに出るのを確認
- [ ] Emacs バインドと Copy Mode を手で確認
- [ ] 日本語 IME を手で確認
