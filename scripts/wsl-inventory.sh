#!/usr/bin/env bash

set -u

# ==========================================
# WSL INVENTORY
# Inventario del entorno Linux en WSL
# ==========================================

REPORT="wsl-inventory-$(date +%Y%m%d-%H%M%S).txt"

exec > >(tee "$REPORT") 2>&1

section() {
  echo
  echo "=========================================="
  echo " $1"
  echo "=========================================="
}

command_info() {
  if command -v "$1" >/dev/null 2>&1; then
    printf "%-15s %s\n" "$1" "$(command -v "$1")"
    "$1" --version 2>&1 | head -n 1 || true
  else
    printf "%-15s %s\n" "$1" "NO INSTALADO"
  fi
}

section "SISTEMA"
echo "Fecha: $(date)"

echo "Usuario: $(whoami)"
echo "Shell configurado: $SHELL"
echo "Shell actual: $0"
echo "Hostname: $(hostname)"

if command -v zsh >/dev/null 2>&1; then
  echo "Versión Zsh: $(zsh --version)"
else
  echo "Zsh: NO INSTALADO"
fi

echo "Distribución:"
cat /etc/os-release 2>/dev/null
echo
echo "Kernel:"
uname -a

section "WSL"
if grep -qi microsoft /proc/version; then
  echo "Entorno: WSL"
  grep -i microsoft /proc/version
else
  echo "No se detectó WSL mediante /proc/version"
fi

echo "WSL variables:"
env | grep -E '^(WSL|WSLENV)' || true

section "HARDWARE Y RECURSOS"
echo "CPU:"
grep -m 1 'model name' /proc/cpuinfo || true

echo
echo "Memoria:"
free -h

echo
echo "Almacenamiento:"
df -hT

section "PAQUETES INSTALADOS"
if command -v dpkg-query >/dev/null 2>&1; then
  dpkg-query -W -f='${binary:Package}\t${Version}\n' 2>/dev/null |
    sort
elif command -v rpm >/dev/null 2>&1; then
  rpm -qa | sort
elif command -v pacman >/dev/null 2>&1; then
  pacman -Q
else
  echo "Gestor de paquetes no identificado."
fi

section "HERRAMIENTAS DE DESARROLLO"
for tool in \
  zsh oh-my-posh starship \
  fzf zoxide eza \
  bat htop tmux \
  git curl wget jq \
  gcc g++ make cmake \
  python3 pip3 \
  node npm npx \
  java javac \
  go rustc cargo \
  docker podman \
  code; do
  command_info "$tool"
done

section "LENGUAJES Y RUNTIMES"
echo "Python:"
python3 --version 2>/dev/null || true

echo "Node:"
node --version 2>/dev/null || true

echo "Java:"
java -version 2>&1 | head -n 3 || true

echo "Go:"
go version 2>/dev/null || true

echo "Rust:"
rustc --version 2>/dev/null || true

section "SERVICIOS"
if command -v systemctl >/dev/null 2>&1; then
  systemctl list-units --type=service --state=running --no-pager 2>/dev/null ||
    echo "No se pudo consultar systemd."
else
  echo "systemctl no disponible."
fi

section "RED"
echo "Interfaces:"
ip -brief address 2>/dev/null || true

echo
echo "Rutas:"
ip route 2>/dev/null || true

echo
echo "DNS:"
cat /etc/resolv.conf 2>/dev/null || true

section "VARIABLES DE ENTORNO RELEVANTES"
env | grep -E '^(PATH|HOME|SHELL|LANG|LC_|JAVA_HOME|ANDROID_HOME|GOPATH|VIRTUAL_ENV)' |
  sort || true

section "REPOSITORIOS Y DIRECTORIOS"
echo "Directorios del usuario:"
find "$HOME" -maxdepth 1 -mindepth 1 -type d -printf '%f\n' 2>/dev/null |
  sort

section "CONFIGURACIÓN ZSH"

echo "Versión:"
zsh --version 2>/dev/null || true

echo
echo "Archivos de configuración:"

for file in \
  "$HOME/.zshrc" \
  "$HOME/.zprofile" \
  "$HOME/.zshenv" \
  "$HOME/.zlogin" \
  "$HOME/.zlogout"; do
  if [ -f "$file" ]; then
    echo "[EXISTE] $file"
  else
    echo "[NO EXISTE] $file"
  fi
done

echo
echo "Frameworks y plugins detectados:"

for item in \
  "$HOME/.oh-my-zsh" \
  "$HOME/.zinit" \
  "$HOME/.zplug" \
  "$HOME/.antidote"; do
  if [ -e "$item" ]; then
    echo "[DETECTADO] $item"
  fi
done

echo
echo "Plugins y configuración relevante:"

if [ -f "$HOME/.zshrc" ]; then
  grep -nE \
    '^(plugins=|ZSH=|source |eval |export PATH=|alias )' \
    "$HOME/.zshrc" || true
fi

section "FIN DEL INVENTARIO"
echo "Reporte generado: $REPORT"
