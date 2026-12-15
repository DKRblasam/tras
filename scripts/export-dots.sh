#!/usr/bin/env bash

set -u

SOURCE="$HOME"
DEST="/home/Davolin/Tools/Exporters/Davo-Dots"

mkdir -p "$DEST"/{zsh,git,shell,terminal,wsl}

copy_file() {
  local source="$1"
  local destination="$2"

  if [[ -f "$source" ]]; then
    cp -p "$source" "$destination"
    echo "[COPIADO] $source"
  else
    echo "[NO EXISTE] $source"
  fi
}

echo "=================================="
echo " DAVO DOTS - EXPORTER"
echo "=================================="

# ZSH
for file in .zshrc .zprofile .zshenv .zlogin .zlogout; do
  copy_file "$SOURCE/$file" "$DEST/zsh/$file"
done

# GIT
copy_file "$SOURCE/.gitconfig" "$DEST/git/.gitconfig"

# TERMINAL
copy_file "$SOURCE/.inputrc" "$DEST/terminal/.inputrc"

# SHELL PERSONALIZADO
copy_file "$SOURCE/.aliases" "$DEST/shell/.aliases"
copy_file "$SOURCE/.functions" "$DEST/shell/.functions"

# WSL
if [[ -f /etc/wsl.conf ]]; then
  sudo cp -p /etc/wsl.conf "$DEST/wsl/wsl.conf"
  echo "[COPIADO] /etc/wsl.conf"
fi

echo
echo "=================================="
echo " EXPORTACIÓN COMPLETADA"
echo "=================================="
echo "Destino: $DEST"

find "$DEST" -type f -printf '%P\n' | sort
