#!/usr/bin/env bash

set -u

safe_command() {
  if command -v "$1" >/dev/null 2>&1; then
    shift
    "$@" 2>/dev/null || true
  else
    echo "[NO DISPONIBLE]"
  fi
}

# ==========================================
# WSL INVENTORY - FEDORA / ZSH
# ==========================================

OUTPUT_DIR="$HOME/wsl-reports"
TIMESTAMP="$(date +%Y%m%d-%H%M%S)"

mkdir -p "$OUTPUT_DIR"

INVENTORY="$OUTPUT_DIR/inventario-$TIMESTAMP.txt"
INSTALLED="$OUTPUT_DIR/instalados-$TIMESTAMP.txt"

# ------------------------------------------
# Archivo 1: INVENTARIO DEL SISTEMA
# ------------------------------------------

exec 3>&1

{
  section() {
    echo
    echo "=========================================="
    echo " $1"
    echo "=========================================="
  }

  section "SISTEMA"
  date
  echo "Usuario: $(whoami)"
  echo "Hostname: $(cat /etc/hostname 2>/dev/null || uname -n)"
  echo "Shell: $SHELL"
  echo "Shell actual: $0"

  cat /etc/os-release 2>/dev/null

  echo
  echo "Kernel:"
  uname -a

  section "WSL"
  grep -i microsoft /proc/version || true
  env | grep -E '^(WSL|WSLENV)' || true

  section "HARDWARE"
  grep -m 1 'model name' /proc/cpuinfo || true
  echo
  free -h
  echo
  df -hT

  section "ZSH"
  zsh --version 2>/dev/null || true

  echo "Archivos de configuración:"
  for file in .zshrc .zprofile .zshenv .zlogin .zlogout; do
    if [ -f "$HOME/$file" ]; then
      echo "[EXISTE] $HOME/$file"
    fi
  done

  echo
  echo "Frameworks:"
  for item in .oh-my-zsh .zinit .zplug .antidote; do
    [ -e "$HOME/$item" ] && echo "[DETECTADO] $HOME/$item"
  done

  section "SERVICIOS"
  if command -v systemctl >/dev/null 2>&1; then
    systemctl list-units \
      --type=service \
      --state=running \
      --no-pager 2>/dev/null || true
  fi

  section "RED"
  ip -brief address 2>/dev/null || true
  echo
  ip route 2>/dev/null || true
  echo
  cat /etc/resolv.conf 2>/dev/null || true

  section "VARIABLES DE ENTORNO"
  env | grep -E \
    '^(PATH|HOME|SHELL|LANG|LC_|JAVA_HOME|ANDROID_HOME|GOPATH|VIRTUAL_ENV)' |
    sort || true

  section "DIRECTORIOS DEL USUARIO"
  find "$HOME" -maxdepth 1 -mindepth 1 -type d \
    -printf '%f\n' 2>/dev/null | sort

  section "FIN"
  echo "Inventario: $INVENTORY"

} >"$INVENTORY"

# ------------------------------------------
# Archivo 2: SOFTWARE INSTALADO
# ------------------------------------------

{
  section() {
    echo
    echo "=========================================="
    echo " $1"
    echo "=========================================="
  }

  section "SISTEMA DE PAQUETES"
  cat /etc/os-release 2>/dev/null

  section "PAQUETES RPM"
  if command -v rpm >/dev/null 2>&1; then
    rpm -qa --qf '%{NAME}\t%{VERSION}-%{RELEASE}.%{ARCH}\n' |
      sort
  else
    echo "RPM no disponible"
  fi

  section "PAQUETES DNF"
  if command -v dnf >/dev/null 2>&1; then
    dnf list --installed 2>/dev/null | sort
  else
    echo "DNF no disponible"
  fi

  section "FLATPAK"
  if command -v flatpak >/dev/null 2>&1; then
    flatpak list --app --columns=application,name,version 2>/dev/null
  else
    echo "Flatpak no disponible"
  fi

  section "SNAP"
  if command -v snap >/dev/null 2>&1; then
    snap list 2>/dev/null
  else
    echo "Snap no disponible"
  fi

  section "PAQUETES PYTHON"
  if command -v pip3 >/dev/null 2>&1; then
    pip3 list --format=columns 2>/dev/null
  fi

  section "PAQUETES NODE GLOBAL"
  if command -v npm >/dev/null 2>&1; then
    npm list -g --depth=0 2>/dev/null
  fi

  section "HERRAMIENTAS DETECTADAS"
  for tool in \
    git curl wget jq \
    gcc g++ make cmake \
    python python3 pip pip3 \
    node npm npx \
    java javac \
    go rustc cargo \
    docker podman \
    zsh oh-my-posh starship \
    fzf zoxide eza bat htop tmux \
    code; do
    if command -v "$tool" >/dev/null 2>&1; then
      printf '%-15s %s\n' "$tool" "$(command -v "$tool")"
    fi
  done

  section "BINARIOS EN RUTAS HABITUALES"
  for dir in /usr/local/bin /opt/bin "$HOME/.local/bin"; do
    if [ -d "$dir" ]; then
      echo
      echo "Directorio: $dir"
      find "$dir" -maxdepth 1 -type f -printf '%f\n' 2>/dev/null | sort
    fi
  done

  section "INSTALACIONES MANUALES"
  for dir in /opt /usr/local /home/"$(whoami)"/.local; do
    if [ -d "$dir" ]; then
      echo
      echo "Directorio: $dir"
      find "$dir" -maxdepth 2 -mindepth 1 \
        -printf '%y %p\n' 2>/dev/null | sort
    fi
  done

  section "FIN"
  echo "Software instalado: $INSTALLED"

} >"$INSTALLED"

echo "=========================================="
echo "REPORTES GENERADOS"
echo "=========================================="
echo "$INVENTORY"
echo "$INSTALLED"
