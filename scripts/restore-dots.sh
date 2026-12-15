#!/usr/bin/env bash

set -euo pipefail

DEST="/home/Davolin/Tools/Exporters/Davo-Dots"
HOME_DIR="$HOME"

restore_file() {
  local src="$1"
  local dst="$2"

  if [[ -f "$src" ]]; then
    mkdir -p "$(dirname "$dst")"
    cp -a "$src" "$dst"
    echo "[RESTAURADO] $dst"
  fi
}

restore_dir() {
  local src="$1"
  local dst="$2"

  if [[ -d "$src" ]]; then
    mkdir -p "$dst"
    cp -a "$src/." "$dst/"
    echo "[RESTAURADO] $dst"
  fi
}

echo "=== DAVO DOTS RESTORE ==="

# ZSH
for file in .zshrc .zprofile .zshenv .zlogin .zlogout; do
  restore_file "$DEST/zsh/$file" "$HOME_DIR/$file"
done

restore_dir "$DEST/zsh/.oh-my-zsh" "$HOME_DIR/.oh-my-zsh"
restore_dir "$DEST/zsh/.zinit" "$HOME_DIR/.zinit"
restore_dir "$DEST/zsh/.zplug" "$HOME_DIR/.zplug"
restore_dir "$DEST/zsh/.antidote" "$HOME_DIR/.antidote"

# VIM
restore_file "$DEST/vim/.vimrc" "$HOME_DIR/.vimrc"
restore_file "$DEST/vim/.gvimrc" "$HOME_DIR/.gvimrc"
restore_dir "$DEST/vim/.vim" "$HOME_DIR/.vim"

# NEOVIM
restore_dir "$DEST/nvim/.config/nvim" "$HOME_DIR/.config/nvim"

# GIT
restore_file "$DEST/git/.gitconfig" "$HOME_DIR/.gitconfig"
restore_file "$DEST/git/.gitignore_global" "$HOME_DIR/.gitignore_global"

# SHELL
for file in .aliases .functions .bashrc .bash_profile; do
  restore_file "$DEST/shell/$file" "$HOME_DIR/$file"
done

# TERMINAL
for file in .inputrc .tmux.conf; do
  restore_file "$DEST/terminal/$file" "$HOME_DIR/$file"
done

# CONFIGURACIONES
restore_dir "$DEST/config/.config" "$HOME_DIR/.config"

# WSL
if [[ -f "$DEST/wsl/wsl.conf" ]]; then
  sudo cp -a "$DEST/wsl/wsl.conf" /etc/wsl.conf
  echo "[RESTAURADO] /etc/wsl.conf"
fi

echo
echo "Restauración terminada."
echo "Revisa las dependencias de tus configuraciones."
