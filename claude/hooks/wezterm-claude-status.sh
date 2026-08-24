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
