#!/bin/bash

DOTFILES_DIR="$(cd "$(dirname "$0")" && pwd)"

# WezTerm
mkdir -p ~/.config/wezterm
ln -sf "$DOTFILES_DIR/wezterm/wezterm.lua" ~/.config/wezterm/wezterm.lua
ln -sf "$DOTFILES_DIR/wezterm/keybinds.lua" ~/.config/wezterm/keybinds.lua
ln -sf "$DOTFILES_DIR/wezterm/keybindings.md" ~/.config/wezterm/keybindings.md

# Emacs
mkdir -p ~/.emacs.d
ln -sf "$DOTFILES_DIR/emacs/init.el" ~/.emacs.d/init.el
ln -sf "$DOTFILES_DIR/emacs/custom.el" ~/.emacs.d/custom.el

echo "Dotfiles installed successfully!"
