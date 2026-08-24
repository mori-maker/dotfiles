#!/bin/bash

DOTFILES_DIR="$(cd "$(dirname "$0")" && pwd)"

# WezTerm
mkdir -p ~/.config/wezterm
ln -sf "$DOTFILES_DIR/wezterm/wezterm.lua" ~/.config/wezterm/wezterm.lua
ln -sf "$DOTFILES_DIR/wezterm/keybinds.lua" ~/.config/wezterm/keybinds.lua
ln -sf "$DOTFILES_DIR/wezterm/claude.lua" ~/.config/wezterm/claude.lua
ln -sf "$DOTFILES_DIR/wezterm/workspace.lua" ~/.config/wezterm/workspace.lua
ln -sf "$DOTFILES_DIR/wezterm/keybindings.md" ~/.config/wezterm/keybindings.md
ln -sf "$DOTFILES_DIR/wezterm/HANDOVER.md" ~/.config/wezterm/HANDOVER.md

# Claude Code hooks
mkdir -p ~/.claude/hooks
ln -sf "$DOTFILES_DIR/claude/hooks/wezterm-claude-status.sh" ~/.claude/hooks/wezterm-claude-status.sh

# Emacs
mkdir -p ~/.emacs.d
ln -sf "$DOTFILES_DIR/emacs/init.el" ~/.emacs.d/init.el
ln -sf "$DOTFILES_DIR/emacs/custom.el" ~/.emacs.d/custom.el

echo "Dotfiles installed successfully!"
echo
echo "NOTE: Claude Code のフックは settings.json への追記マージが別途必要です。"
echo "      手順は wezterm/HANDOVER.md の「付録 C」を参照してください。"
