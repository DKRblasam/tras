#!/usr/bin/env bash
#
# BACKUPS LIMPIOS PARA WSL
# Inventario Markdown + árbol TXT + ZIP independientes.
#
# Uso:
#   ./crear-backups-limpios.sh inventory
#   ./crear-backups-limpios.sh zip
#
# Requisitos:
#   bash 4+, find, sort, zip, unzip
#
# Política:
#   - No modifica los originales.
#   - Excluye dependencias, cachés y artefactos regenerables.
#   - Backups: conserva exclusivamente Backups/zips.
#   - Inventario y ZIP utilizan los mismos filtros.
#   - No considera completo un ZIP con errores de lectura.
#

set -Eeuo pipefail
IFS=$'\n\t'
umask 077

# ============================================================
# CONFIGURACIÓN
# ============================================================

SOURCE_ROOT="$(pwd -P)"
OUTPUT_DIR="/mnt/f/Archivos de contenido"

TIMESTAMP="$(date '+%Y%m%d-%H%M%S')"
MODE="${1:-inventory}"

ERROR_FILE="$OUTPUT_DIR/errores-inventario-$TIMESTAMP.log"
TREE_FILE="$OUTPUT_DIR/inventario-$TIMESTAMP.md"
TREE_TXT="$OUTPUT_DIR/arbol-$TIMESTAMP.txt"
SUMMARY_FILE="$OUTPUT_DIR/resumen-backup-$TIMESTAMP.md"

# Entradas de origen.
ITEMS=(
  "Backups"
  "Dev"
  "Notes"
  "Pictures"
  "Projects"
  "Scripts"
  "Tools"
  "wsl-inventory-20261214-233142.txt"
  "wsl-reports"
  "xampp-dump.sql"
  "dnf-php-paquetes.txt"
)

# Directorios excluidos en TODOS los niveles.
EXCLUDED_DIRS=(
  .git
  .svn
  .hg
  .bzr

  node_modules
  bower_components
  vendor
  .npm
  .pnpm-store
  .yarn-cache

  __pycache__
  .pytest_cache
  .mypy_cache
  .ruff_cache
  .tox
  .nox
  .venv
  venv
  env
  site-packages
  .ipynb_checkpoints

  .gradle
  target
  build
  out
  bin
  obj
  CMakeFiles

  .next
  .nuxt
  .output
  .angular
  .svelte-kit
  coverage
  storybook-static
  .turbo
  .parcel-cache
  .vite

  .terraform
  .vagrant
  .docker

  .cache
  cache
  tmp
  temp

  .rustup
  .cargo-registry
  .cargo-git

  .history
  .fleet

  lost+found
  RECYCLER
  '\$RECYCLE.BIN'
  'System Volume Information'
  '.Trash-*'
)

# Directorios excluidos únicamente por nombre.
# Se conserva .idea y .vscode intencionalmente.
EXCLUDED_FILES=(
  '*.log'
  '*.tmp'
  '*.temp'
  '*.bak'
  '*.old'
  '*.swp'
  '*.swo'
  '*~'
  '*.pid'
  '*.seed'
  '*.stackdump'
  '*.core'

  '.DS_Store'
  'Thumbs.db'
  'desktop.ini'
  '.directory'

  'CMakeCache.txt'
)

# ============================================================
# FUNCIONES GENERALES
# ============================================================

log() {
  printf '\n[%s] %s\n' "$(date '+%H:%M:%S')" "$*"
}

warn() {
  printf '\nAVISO: %s\n' "$*" >&2
}

die() {
  printf '\nERROR: %s\n' "$*" >&2
  exit 1
}

# Evita interpretar rutas como opciones.
require_command() {
  command -v "$1" >/dev/null 2>&1 ||
    die "Falta el comando '$1'."
}

check_dependencies() {
  require_command find
  require_command sort
  require_command zip
  require_command unzip
  require_command mktemp

  [[ -d "$SOURCE_ROOT" ]] ||
    die "El directorio de origen no existe."

  [[ -d /mnt/f ]] ||
    die "No existe /mnt/f. Comprueba el montaje de Windows."

  mkdir -p "$OUTPUT_DIR" ||
    die "No se pudo crear el directorio de destino."

  [[ -w "$OUTPUT_DIR" ]] ||
    die "No hay permisos de escritura en $OUTPUT_DIR"

  # Evitar escribir los respaldos dentro del origen.
  case "$OUTPUT_DIR/" in
  "$SOURCE_ROOT/"*)
    die "El destino no puede estar dentro del origen."
    ;;
  esac
}

check_sources() {
  log "Comprobando entradas..."

  local item

  for item in "${ITEMS[@]}"; do
    if [[ ! -e "$SOURCE_ROOT/$item" ]]; then
      warn "No existe: $item"
    fi
  done
}

init_logs() {
  : >"$ERROR_FILE"
}

# ============================================================
# FILTROS COMPARTIDOS
# ============================================================

# Construye los argumentos de exclusión de find.
#
# Uso:
#   find_exclusion_args args
#
# Resultado:
#   -type d \( -name ... -o ... \) -prune -o
#   -type f \( -name ... -o ... \) -prune -o

find_exclusion_args() {
  local -n result="$1"
  local first

  result=()

  result+=(
    -type d
    \(
  )

  first=1

  local pattern

  for pattern in "${EXCLUDED_DIRS[@]}"; do
    if ((first)); then
      first=0
    else
      result+=(-o)
    fi

    result+=(-name "$pattern")
  done

  result+=(
    \)
    -prune
    -o
    -type f
    \(
  )

  first=1

  for pattern in "${EXCLUDED_FILES[@]}"; do
    if ((first)); then
      first=0
    else
      result+=(-o)
    fi

    result+=(-name "$pattern")
  done

  result+=(
    \)
    -prune
    -o
  )
}

# Devuelve archivos relativos al directorio indicado.
#
# El mismo filtro se utiliza para inventario y compresión.
#
# Uso:
#   find_clean ROOT FORMAT
#
# FORMAT:
#   text = rutas legibles
#   null = rutas terminadas en NUL

find_clean() {
  local root="$1"
  local format="$2"

  local -a filters=()

  find_exclusion_args filters

  if [[ "$format" == "null" ]]; then
    find "$root" \
      -mindepth 1 \
      "${filters[@]}" \
      -type f \
      -printf '%P\0'
  else
    find "$root" \
      -mindepth 1 \
      "${filters[@]}" \
      -printf '%P\n'
  fi
}

# ============================================================
# REGLA ESPECIAL PARA BACKUPS
# ============================================================

# Backups solo permite Backups/zips.
#
# El resto de Backups no se recorre.
# Las rutas del ZIP conservan el prefijo zips/.

get_source_for_item() {
  local item="$1"

  if [[ "$item" == "Backups" ]]; then
    printf '%s\n' "$SOURCE_ROOT/Backups/zips"
  else
    printf '%s\n' "$SOURCE_ROOT/$item"
  fi
}

get_archive_root() {
  local item="$1"

  if [[ "$item" == "Backups" ]]; then
    printf '%s\n' "$SOURCE_ROOT/Backups"
  else
    printf '%s\n' "$SOURCE_ROOT"
  fi
}

# ============================================================
# INVENTARIO
# ============================================================

generate_inventory() {
  log "FASE 1: INVENTARIO LIMPIO"

  local item
  local source
  local relative
  local temp_list

  temp_list="$(mktemp "$OUTPUT_DIR/.inventory.XXXXXX")"

  {
    echo "# Inventario limpio WSL"
    echo
    echo "- Fecha: $(date '+%Y-%m-%d %H:%M:%S')"
    echo "- Origen: \`$SOURCE_ROOT\`"
    echo "- Destino: \`$OUTPUT_DIR\`"
    echo
    echo "## Árbol de archivos"
    echo
    echo '```text'

    for item in "${ITEMS[@]}"; do
      source="$(get_source_for_item "$item")"

      printf '\n===== %s =====\n' "$item"

      if [[ ! -e "$source" ]]; then
        echo "NO ENCONTRADO"
        continue
      fi

      if [[ -f "$source" ]]; then
        printf '%s\n' "$item"
        continue
      fi

      if [[ ! -d "$source" ]]; then
        echo "TIPO DE ENTRADA NO SOPORTADO"
        continue
      fi

      if ! find_clean "$source" text \
        >"$temp_list" 2>>"$ERROR_FILE"; then
        warn "Error recorriendo: $item"
        echo "INVENTARIO INCOMPLETO"
        continue
      fi

      if [[ "$item" == "Backups" ]]; then
        echo "zips/"
      fi

      while IFS= read -r relative; do
        if [[ "$item" == "Backups" ]]; then
          printf 'zips/%s\n' "$relative"
        else
          printf '%s/%s\n' "$item" "$relative"
        fi
      done <"$temp_list"

    done

    echo '```'
    echo
    echo "## Exclusiones"
    echo
    echo "- Dependencias y paquetes descargables."
    echo "- Cachés y temporales."
    echo "- Artefactos de compilación."
    echo "- Directorios de control de versiones."
    echo "- Logs y archivos de intercambio."
    echo "- Backups: exclusivamente Backups/zips."
    echo
    echo "## Incidencias"
    echo

    if [[ -s "$ERROR_FILE" ]]; then
      echo "Se detectaron errores. Consultar:"
      echo
      echo "\`$(basename "$ERROR_FILE")\`"
    else
      echo "Sin errores registrados."
    fi

  } >"$TREE_FILE"

  {
    for item in "${ITEMS[@]}"; do
      source="$(get_source_for_item "$item")"

      printf '\n===== %s =====\n' "$item"

      if [[ ! -e "$source" ]]; then
        echo "NO ENCONTRADO"
        continue
      fi

      if [[ -f "$source" ]]; then
        printf '%s\n' "$item"
        continue
      fi

      if [[ ! -d "$source" ]]; then
        continue
      fi

      if ! find_clean "$source" text \
        >"$temp_list" 2>>"$ERROR_FILE"; then
        echo "INVENTARIO INCOMPLETO"
        continue
      fi

      if [[ "$item" == "Backups" ]]; then
        echo "zips/"
      fi

      while IFS= read -r relative; do
        if [[ "$item" == "Backups" ]]; then
          printf 'zips/%s\n' "$relative"
        else
          printf '%s/%s\n' "$item" "$relative"
        fi
      done <"$temp_list"

    done
  } >"$TREE_TXT"

  rm -f "$temp_list"

  log "Markdown: $TREE_FILE"
  log "Árbol TXT: $TREE_TXT"
  log "Errores: $ERROR_FILE"
}

# ============================================================
# COMPRESIÓN ZIP
# ============================================================

generate_zip_for_item() {
  local item="$1"
  local source
  local archive_root
  local archive
  local relative
  local temp_list
  local error_before

  local count=0

  source="$(get_source_for_item "$item")"
  archive_root="$(get_archive_root "$item")"

  [[ -e "$source" ]] || {
    warn "Se omite $item: no existe."
    return 0
  }

  archive="$OUTPUT_DIR/${item//\//_}-$TIMESTAMP.zip"

  temp_list="$(mktemp "$OUTPUT_DIR/.zip-list.XXXXXX")"

  log "Preparando: $item"

  # Los archivos individuales se seleccionan con find.
  # Se usa NUL para admitir espacios y caracteres especiales.
  if [[ -f "$source" ]]; then
    printf '%s\0' "$(basename "$source")" >"$temp_list"
    archive_root="$(dirname "$source")"
  else
    if ! find_clean "$source" null \
      >"$temp_list" \
      2>>"$ERROR_FILE"; then

      warn "No se pudo recorrer completamente $item."
      rm -f "$temp_list"
      return 1
    fi

    if [[ "$item" == "Backups" ]]; then
      # find parte de Backups/zips.
      # El ZIP conserva la ruta zips/...
      :
    fi
  fi

  if [[ ! -s "$temp_list" ]]; then
    warn "No hay archivos para comprimir en $item."
    rm -f "$temp_list"
    return 0
  fi

  # Crear en archivo temporal para no dejar ZIP incompletos.
  local temp_archive="${archive%.zip}.partial.zip"

  rm -f "$temp_archive"

  error_before="$(wc -l <"$ERROR_FILE")"

  while IFS= read -r -d '' relative; do
    local archive_path

    if [[ -f "$source" ]]; then
      archive_path="$relative"
    elif [[ "$item" == "Backups" ]]; then
      archive_path="zips/$relative"
    else
      archive_path="$item/$relative"
    fi

    if ! (
      cd "$archive_root"
      zip -q -X "$temp_archive" "$archive_path"
    ); then
      warn "No se pudo añadir: $archive_path"
      rm -f "$temp_archive" "$temp_list"
      return 1
    fi

    count=$((count + 1))

  done <"$temp_list"

  rm -f "$temp_list"

  local error_after
  error_after="$(wc -l <"$ERROR_FILE")"

  if ((error_after > error_before)); then
    warn "Hay incidencias de lectura en $item. ZIP descartado."
    rm -f "$temp_archive"
    return 1
  fi

  if ! unzip -tqq "$temp_archive" >/dev/null 2>&1; then
    warn "El ZIP no superó la validación: $item"
    rm -f "$temp_archive"
    return 1
  fi

  mv -f "$temp_archive" "$archive"

  printf 'OK: %s (%s archivos)\n' "$archive" "$count"
}

generate_zips() {
  log "FASE 2: GENERACIÓN DE ZIP"

  local item
  local count=0
  local failed=0

  for item in "${ITEMS[@]}"; do
    if generate_zip_for_item "$item"; then
      count=$((count + 1))
    else
      failed=$((failed + 1))
    fi
  done

  log "Procesados correctamente: $count"
  log "Con errores: $failed"

  if ((failed > 0)); then
    warn "Hay respaldos pendientes de revisión."
    return 1
  fi
}

# ============================================================
# RESUMEN
# ============================================================

generate_summary() {
  log "GENERANDO RESUMEN"

  {
    echo "# Resumen de respaldo WSL"
    echo
    echo "- Fecha: $(date '+%Y-%m-%d %H:%M:%S')"
    echo "- Origen: \`$SOURCE_ROOT\`"
    echo "- Destino: \`$OUTPUT_DIR\`"
    echo
    echo "## ZIP generados"
    echo

    local item
    local archive

    for item in "${ITEMS[@]}"; do
      archive="$OUTPUT_DIR/${item//\//_}-$TIMESTAMP.zip"

      if [[ -f "$archive" ]]; then
        printf -- '- `%s` (%s bytes)\n' \
          "$(basename "$archive")" \
          "$(stat -c '%s' "$archive")"
      fi
    done

    echo
    echo "## Política aplicada"
    echo
    echo "- Exclusiones idénticas para inventario y ZIP."
    echo "- Sin dependencias descargables."
    echo "- Sin cachés."
    echo "- Sin artefactos de compilación."
    echo "- Sin archivos temporales."
    echo "- Backups: exclusivamente Backups/zips."
    echo "- No se modificaron los originales."
    echo
    echo "## Errores de lectura"
    echo

    if [[ -s "$ERROR_FILE" ]]; then
      echo "Se registraron errores. Revisar:"
      echo
      echo "\`$(basename "$ERROR_FILE")\`"
    else
      echo "Sin errores registrados."
    fi

  } >"$SUMMARY_FILE"

  log "Resumen: $SUMMARY_FILE"
}

# ============================================================
# EJECUCIÓN PRINCIPAL
# ============================================================

main() {
  check_dependencies
  check_sources
  init_logs

  case "$MODE" in
  inventory)
    generate_inventory

    echo
    echo "Inventario terminado."
    echo "No se generaron ZIP."
    echo "Revisa los archivos Markdown y el registro de errores."
    ;;

  zip)
    generate_inventory
    generate_zips
    generate_summary
    ;;

  *)
    die "Uso: $0 [inventory|zip]"
    ;;
  esac

  log "Proceso terminado."
}

main "$@"
