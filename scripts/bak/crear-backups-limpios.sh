#!/usr/bin/env bash
#
# BACKUPS LIMPIOS - FEDORA 44 / WSL
# Lanzador del motor Python.
#
# Uso:
#   ./crear-backups-limpios.sh inventory
#   ./crear-backups-limpios.sh zip
#

set -Eeuo pipefail
IFS=$'\n\t'
umask 077

SCRIPT_DIR="$(
  cd -- "$(dirname -- "${BASH_SOURCE[0]}")" &&
    pwd -P
)"

SOURCE_ROOT="$(pwd -P)"
OUTPUT_DIR="/mnt/e/Respaldo-de-lenovo/WSL-Respaldo/02-Dotfiles"
ENGINE="$SCRIPT_DIR/backup_engine.py"

MODE="${1:-inventory}"

log() {
  printf '\n[%s] %s\n' "$(date '+%H:%M:%S')" "$*"
}

die() {
  printf '\nERROR: %s\n' "$*" >&2
  exit 1
}

case "$MODE" in
inventory | zip)
  ;;
*)
  die "Uso: $0 [inventory|zip]"
  ;;
esac

command -v python3 >/dev/null 2>&1 ||
  die "Python 3 no está instalado. Usa: sudo dnf install python3"

[[ -f "$ENGINE" ]] ||
  die "No se encuentra el motor: $ENGINE"

[[ -d /mnt/f ]] ||
  die "La unidad F: no está montada en /mnt/f."

mkdir -p "$OUTPUT_DIR" ||
  die "No se pudo crear el directorio de destino."

[[ -w "$OUTPUT_DIR" ]] ||
  die "Sin permisos de escritura en $OUTPUT_DIR"

case "$OUTPUT_DIR/" in
"$SOURCE_ROOT/"*)
  die "El destino no puede estar dentro del origen."
  ;;
esac

log "Sistema: Fedora 44 / WSL"
log "Bash: $BASH_VERSION"
log "Python: $(python3 --version)"
log "Origen: $SOURCE_ROOT"
log "Destino: $OUTPUT_DIR"
log "Modo: $MODE"

exec python3 "$ENGINE" \
  "$MODE" \
  "$SOURCE_ROOT" \
  "$OUTPUT_DIR"
