#!/usr/bin/env bash

set -Eeuo pipefail

SOURCE="$HOME"
DEST="/home/Davolin/Tools/Exporters/Davo-Dots"
REPORTS="$HOME/wsl-reports"
TIMESTAMP="$(date +%Y%m%d-%H%M%S)"

BACKUP_DIR="$DEST/backups"
ZIP_FILE="$BACKUP_DIR/Davo-Dots-$TIMESTAMP.zip"

# ==========================================
# DIRECTORIOS
# ==========================================

mkdir -p \
  "$DEST/zsh" \
  "$DEST/vim" \
  "$DEST/nvim" \
  "$DEST/git" \
  "$DEST/shell" \
  "$DEST/terminal" \
  "$DEST/config" \
  "$DEST/wsl" \
  "$DEST/inventory" \
  "$DEST/scripts" \
  "$BACKUP_DIR"

echo "=========================================="
echo " DAVO DOTS - EXPORTER"
echo "=========================================="

# ==========================================
# FUNCIONES
# ==========================================

copy_file() {
  local src="$1"
  local dst="$2"

  if [[ -f "$src" ]]; then
    mkdir -p "$(dirname "$dst")"
    cp -a "$src" "$dst"
    echo "[COPIADO] $src"
  else
    echo "[NO EXISTE] $src"
  fi
}

copy_dir() {
  local src="$1"
  local dst="$2"

  if [[ ! -d "$src" ]]; then
    echo "[NO EXISTE] $src"
    return 0
  fi

  mkdir -p "$dst"

  if rsync -rlt \
    --no-owner \
    --no-group \
    --exclude='.git/' \
    --exclude='cache/' \
    --exclude='*.zwc' \
    --exclude='.DS_Store' \
    "$src/" "$dst/"; then

    echo "[COPIADO] $src/"
  else
    echo "[ERROR] Falló la copia: $src"
    return 1
  fi
}

copy_dir() {
  local src="$1"
  local dst="$2"

  if [[ ! -d "$src" ]]; then
    echo "[NO EXISTE] $src"
    return 0
  fi

  mkdir -p "$dst"

  if rsync -rlt \
    --no-owner \
    --no-group \
    --exclude='.git/' \
    --exclude='cache/' \
    --exclude='*.zwc' \
    --exclude='.DS_Store' \
    "$src/" "$dst/"; then

    echo "[COPIADO] $src/"
  else
    echo "[ERROR] Falló la copia: $src"
    return 1
  fi
}

section() {
  echo
  echo ">>> $1"
}

# ==========================================
# ZSH
# ==========================================

section "ZSH"

for file in .zshrc .zprofile .zshenv .zlogin .zlogout; do
  copy_file "$SOURCE/$file" "$DEST/zsh/$file"
done

for dir in .oh-my-zsh .zinit .zplug .antidote; do
  copy_dir "$SOURCE/$dir" "$DEST/zsh/$dir"
done

# ==========================================
# VIM
# ==========================================

section "VIM"

copy_file "$SOURCE/.vimrc" "$DEST/vim/.vimrc"
copy_file "$SOURCE/.gvimrc" "$DEST/vim/.gvimrc"
copy_dir "$SOURCE/.vim" "$DEST/vim/.vim"

# ==========================================
# NEOVIM
# ==========================================

section "NEOVIM"

copy_dir "$SOURCE/.config/nvim" "$DEST/nvim/.config/nvim"

# ==========================================
# GIT
# ==========================================

section "GIT"

copy_file "$SOURCE/.gitconfig" "$DEST/git/.gitconfig"
copy_file "$SOURCE/.gitignore_global" "$DEST/git/.gitignore_global"

# ==========================================
# SHELL
# ==========================================

section "SHELL"

for file in .aliases .functions .bashrc .bash_profile; do
  copy_file "$SOURCE/$file" "$DEST/shell/$file"
done

# ==========================================
# TERMINAL
# ==========================================

section "TERMINAL"

for file in .inputrc .tmux.conf; do
  copy_file "$SOURCE/$file" "$DEST/terminal/$file"
done

# ==========================================
# CONFIGURACIONES SELECCIONADAS
# ==========================================

section "CONFIG"

CONFIGS=(
  starship.toml
  alacritty
  kitty
  wezterm
  bat
  btop
  htop
  fastfetch
  neofetch
  ripgrep
  Code/User/settings.json
  Code/User/keybindings.json
)

for item in "${CONFIGS[@]}"; do
  if [[ -d "$SOURCE/.config/$item" ]]; then
    copy_dir "$SOURCE/.config/$item" "$DEST/config/.config/$item"
  elif [[ -f "$SOURCE/.config/$item" ]]; then
    copy_file "$SOURCE/.config/$item" "$DEST/config/.config/$item"
  fi
done

# ==========================================
# WSL
# ==========================================

section "WSL"

if [[ -f /etc/wsl.conf ]]; then
  sudo cp -a /etc/wsl.conf "$DEST/wsl/wsl.conf"
  echo "[COPIADO] /etc/wsl.conf"
fi

# ==========================================
# INVENTARIOS
# ==========================================

section "INVENTARIOS"

copy_latest_report() {
  local pattern="$1"
  local output="$2"
  local latest=""

  if [[ -d "$REPORTS" ]]; then
    latest=$(find "$REPORTS" -maxdepth 1 -type f \
      -name "$pattern" \
      -printf '%T@ %p\n' 2>/dev/null |
      sort -nr | head -n 1 | cut -d' ' -f2-)
  fi

  if [[ -n "$latest" && -f "$latest" ]]; then
    cp -a "$latest" "$DEST/inventory/$output"
    echo "[COPIADO] $latest"
  else
    echo "[NO ENCONTRADO] $pattern"
  fi
}

copy_latest_report "inventario-*.txt" "inventario.txt"
copy_latest_report "instalados-*.txt" "instalados.txt"

# ==========================================
# GUARDAR EXPORTADOR
# ==========================================

section "SCRIPTS"

SCRIPT_PATH="$(realpath "${BASH_SOURCE[0]}")"

if [[ "$SCRIPT_PATH" != "$DEST/scripts/export-dots.sh" ]]; then
  cp -a "$SCRIPT_PATH" "$DEST/scripts/export-dots.sh"
fi

# Validar que los archivos de configuración sean legibles
if find "$DEST" -type f ! -readable -print -quit | grep -q .; then
  echo "[ERROR] Hay archivos que no se pueden leer."
  exit 1
fi

# ==========================================
# GENERAR ZIP
# ==========================================

section "ZIP BACKUP"

if ! command -v zip >/dev/null 2>&1; then
  echo "[ERROR] Falta zip. Instálalo con:"
  echo "sudo dnf install zip"
  exit 1
fi

# El ZIP contiene el contenido de Davo-Dots,
# pero excluye la carpeta backups para evitar
# incluir respaldos anteriores dentro del nuevo.

(
  cd "$DEST"
  zip -qr "$ZIP_FILE" . \
    -x "backups/*" \
    -x "backups/**"
)

# ==========================================
# FINAL
# ==========================================

echo
echo "=========================================="
echo " EXPORTACION COMPLETADA"
echo "=========================================="

echo "Directorio: $DEST"
echo "ZIP: $ZIP_FILE"

echo
echo "Contenido del ZIP:"
unzip -l "$ZIP_FILE"

echo
echo "Tamaño:"
du -h "$ZIP_FILE"
