# ==================================================
# ~/.zshrc
# ==================================================
# Orden de carga:
#   1. Powerlevel10k Instant Prompt (siempre primero)
#   2. Entorno: PATH, Homebrew, SDKs
#   3. Oh My Zsh
#   4. Rutas Windows/WSL, widgets, diagnóstico
#   5. Variables de rutas frecuentes
#   6. Aliases y lanzadores de apps del host
#   7. Herramientas modernas
#   8. Fastfetch
#   9. Config de p10k (al final)
#
# Requiere en /etc/wsl.conf:
#   [interop]
#   appendWindowsPath=false
# (por eso en la sección 2 se re-agregan a mano solo las rutas de Windows
#  que sí se usan)

# ==================================================
# 1. Powerlevel10k Instant Prompt
# ==================================================
# Todo lo que pida input por consola debe ir ANTES de este bloque.
if [[ -r "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh" ]]; then
  source "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh"
fi

# Evita quedar en el filesystem de Windows al abrir WSL (opcional)
# if [[ "$PWD" == /mnt/c/* ]]; then
#     cd "$HOME"
# fi

# ==================================================
# 2. Entorno
# ==================================================
# Elimina duplicados de PATH y FPATH automáticamente
typeset -U path fpath

# Rutas base (DRY: un solo lugar para el home de Windows)
WIN_HOME="/mnt/c/Users/blasi"

# Homebrew: debe cargarse ANTES de Oh My Zsh para que sus completions
# entren al fpath antes de compinit, y para que `command -v eza/bat/...`
# encuentre los binarios instalados con brew.
if [[ -x /home/linuxbrew/.linuxbrew/bin/brew ]]; then
    eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv zsh)"

    # OPCIONAL: que dnf (/usr/bin) gane sobre brew para git, python3, etc.
    # Descomenta si brew te tapa herramientas del sistema.
    # path=(${path:#/home/linuxbrew/.linuxbrew/bin} ${path:#/home/linuxbrew/.linuxbrew/sbin} \
    #       /home/linuxbrew/.linuxbrew/bin /home/linuxbrew/.linuxbrew/sbin)
fi

# fnm
FNM_PATH="$HOME/.local/share/fnm"
export BROWSER="$HOME/.local/bin/expo-browser"
[[ -d "$FNM_PATH" ]] && path=("$FNM_PATH" $path)

# pnpm (PNPM_HOME ya es el directorio de binarios, no lleva /bin)
export PNPM_HOME="$HOME/.local/share/pnpm"
[[ -d "$PNPM_HOME" ]] && path=("$PNPM_HOME" $path)

# Android SDK (instalado en Windows)
export ANDROID_HOME="$WIN_HOME/AppData/Local/Android/Sdk"
export ANDROID_SDK_ROOT="$ANDROID_HOME"   # deprecado, pero algunas herramientas aún lo leen
if [[ -d "$ANDROID_HOME" ]]; then
    path=("$ANDROID_HOME/platform-tools" "$ANDROID_HOME/emulator" $path)
fi

# PATH propio: va DESPUÉS de Android para quedar primero en el PATH.
# Ahí vive el wrapper ~/.local/bin/adb (convierte rutas WSL -> Windows).
[[ -d "$HOME/.local/bin" ]] && path=("$HOME/.local/bin" $path)

# Con appendWindowsPath=false en /etc/wsl.conf, el PATH de Windows ya no se
# mezcla. Aquí se agrega a mano SOLO lo que se usa del host, al FINAL del
# PATH para que las herramientas de Linux siempre ganen.
for _d in /mnt/c/Windows/System32 \
          /mnt/c/Windows \
          /mnt/c/Windows/System32/WindowsPowerShell/v1.0 \
          "$WIN_HOME/AppData/Local/Programs/Microsoft VS Code/bin"; do
    [[ -d "$_d" ]] && path+=("$_d")
done
unset _d

# ==================================================
# 3. Oh My Zsh
# ==================================================
export ZSH="$HOME/.oh-my-zsh"

ZSH_THEME="powerlevel10k/powerlevel10k"

# 'auto' actualiza sin preguntar, así no imprime avisos que rompan el prompt
zstyle ':omz:update' mode auto

plugins=(
    git
    sudo
    docker
    zsh-autosuggestions
    zsh-syntax-highlighting   # debe ir al final de la lista
)

source "$ZSH/oh-my-zsh.sh"

# ==================================================
# 4. Rutas Windows <-> WSL, widgets y diagnóstico
# ==================================================

# --- 4a. Conversión de rutas Windows -> Linux --------------------------
# _win_resolve: deja la ruta Linux en $REPLY y, si la unidad o el recurso
# de red no está montado, el comando para montarlo en $_WIN_MOUNT_CMD.
# Cubre: X:\ (C, D, F, USB, unidades de red mapeadas), \\servidor\recurso,
# \\wsl$\... , \\wsl.localhost\... y \\?\C:\...
function _win_resolve() {
    emulate -L zsh
    setopt extended_glob
    typeset -g _WIN_MOUNT_CMD=""
    REPLY=""
    (( $+commands[wslpath] )) || return 1

    local p="$*" out mp
    p="${${p##[[:space:]]##}%%[[:space:]]##}"   # recorta espacios
    p="${p#[\"\']}"; p="${p%[\"\']}"            # quita comillas envolventes
    p="${p#\\\\\?\\}"                           # \\?\C:\x  ->  C:\x
    [[ -n "$p" ]] || return 1

    # --- Unidad con letra: C:, D:, F:, USB, red mapeada ---
    if [[ "$p" =~ '^([A-Za-z]):(.*)$' ]]; then
        local L="${match[1]}" rest="${match[2]}"
        rest="${rest//\\//}"; rest="${rest#/}"
        out="$(wslpath -u "${L}:\\" 2>/dev/null)"
        mp="${out%/}"; [[ -n "$mp" ]] || mp="/mnt/${L:l}"
        REPLY="$mp${rest:+/$rest}"
        if (( $+commands[mountpoint] )) && ! mountpoint -q "$mp" 2>/dev/null; then
            _WIN_MOUNT_CMD="sudo mkdir -p ${(q)mp} && sudo mount -t drvfs ${L:u}: ${(q)mp}"
        fi
        return 0
    fi

    # --- Ruta UNC: \\servidor\recurso\sub ---
    if [[ "$p" =~ '^\\\\([^\\]+)\\([^\\]+)(\\(.*))?$' ]]; then
        local srv="${match[1]}" shr="${match[2]}" sub="${match[4]}"

        # \\wsl$\Fedora\... y \\wsl.localhost\... los resuelve wslpath
        if [[ "${srv:l}" == (wsl\$|wsl.localhost) ]]; then
            out="$(wslpath -u "$p" 2>/dev/null)"
            [[ -n "$out" ]] || return 1
            REPLY="$out"; return 0
        fi

        # Recurso de red: se monta en /mnt/unc/<servidor>_<recurso>
        local tag="${srv}_${shr}" unc="\\\\${srv}\\${shr}"
        tag="${tag//[^A-Za-z0-9._-]/_}"
        mp="/mnt/unc/$tag"
        sub="${sub//\\//}"
        REPLY="$mp${sub:+/$sub}"
        if (( $+commands[mountpoint] )) && ! mountpoint -q "$mp" 2>/dev/null; then
            _WIN_MOUNT_CMD="sudo mkdir -p ${(q)mp} && sudo mount -t drvfs ${(qq)unc} ${(q)mp}"
        fi
        return 0
    fi

    # --- Cualquier otra cosa: que lo intente wslpath ---
    out="$(wslpath -u "$p" 2>/dev/null)"
    [[ -n "$out" ]] || return 1
    REPLY="$out"
}

# Imprime la ruta Linux (la usa wp)
function _winpath_to_linux() {
    emulate -L zsh
    _win_resolve "$*" || return 1
    print -r -- "$REPLY"
}

# ¿Parece una ruta de Windows? (letra de unidad o UNC)
_WIN_PATH_RE='^([A-Za-z]:([\\/]|$)|\\\\)'

# cdw 'F:\Backups'   |   cdw '\\NAS\media\fotos'   (monta si hace falta)
function cdw() {
    emulate -L zsh
    _win_resolve "$*" || { print -u2 "No se pudo convertir: $*"; return 1 }
    local linux="$REPLY"
    if [[ -n "$_WIN_MOUNT_CMD" ]]; then
        print -u2 "Montando: $_WIN_MOUNT_CMD"
        eval "$_WIN_MOUNT_CMD" || return 1
    fi
    [[ -d "$linux" ]] || { print -u2 "La carpeta no existe: $linux"; return 1 }
    builtin cd -- "$linux"
}

# winmount F   |   winmount '\\NAS\media'   -> monta sin entrar
function winmount() {
    emulate -L zsh
    local arg="$1"
    [[ "$arg" == [A-Za-z] ]] && arg="${arg}:\\"
    _win_resolve "$arg" || { print -u2 "No se pudo convertir: $1"; return 1 }
    if [[ -z "$_WIN_MOUNT_CMD" ]]; then print "Ya está montada: $REPLY"
    else eval "$_WIN_MOUNT_CMD" && print "Montada en: $REPLY"; fi
}

# wp: imprime la ruta Linux -> nvim "$(wp 'D:\ruta\archivo.txt')"
function wp() { _winpath_to_linux "$*" }

# --- 4b. Widget de Enter ----------------------------------------------
# 1) `cd C:\Users\blasi\Ian` se convierte ANTES de que zsh interprete las
#    barras invertidas: funciona sin comillas y con espacios.
#    Aplica a: cd ls ll lt ltg cat bat v nvim code (solo con una ruta).
# 2) ->VARIABLE/SUBCARPETAS  =>  cd "$VARIABLE/SUBCARPETAS"
#    Prefijos aceptados: ->  =>  >  -
#    Ejemplos: ->REPO   >REPO/Desarrollo-movil   -WRP
function cd-variable-accept() {
    emulate -L zsh
    local re='^(->|=>|>|-)([A-Za-z_][A-Za-z0-9_]*)(/(.*))?$'
    local cmd_re='^[[:space:]]*(cd|ls|ll|lt|ltg|cat|bat|v|nvim|code)[[:space:]]+(.+)$'
    local var subpath target

    # --- Rutas de Windows ---
    if [[ "$BUFFER" =~ $cmd_re ]]; then
        local wcmd="${match[1]}" warg="${match[2]}" linux mcmd pre=""
        local probe="${warg#[\"\']}"
        if [[ "$probe" =~ $_WIN_PATH_RE ]]; then
            if ! _win_resolve "$warg"; then
                zle -M "No se pudo convertir: $warg"
                return 0
            fi
            linux="$REPLY"; mcmd="$_WIN_MOUNT_CMD"
            [[ -n "$mcmd" ]] && pre="$mcmd && "
            if [[ "$wcmd" == cd ]]; then
                BUFFER="${pre}cd -- ${(q)linux}"
            else
                BUFFER="${pre}${wcmd} ${(q)linux}"
            fi
            CURSOR=${#BUFFER}
            zle accept-line
            return 0
        fi
    fi

    # --- Atajo ->VARIABLE ---
    if [[ "$BUFFER" =~ $re ]]; then
        var="${match[2]}"
        subpath="${match[4]}"
        target="${(P)var}"

        if [[ -z "$target" ]]; then
            zle -M "La variable '$var' no existe o está vacía"
            return 0
        fi

        [[ -n "$subpath" ]] && target="${target%/}/${subpath}"

        if [[ -d "$target" ]]; then
            BUFFER="cd -- ${(q)target}"
            CURSOR=${#BUFFER}
            zle accept-line
            return 0
        fi

        zle -M "La carpeta '$target' no existe"
        return 0
    fi

    # Comportamiento normal de Enter
    zle accept-line
}
zle -N cd-variable-accept

# Enter
bindkey '^M' cd-variable-accept
bindkey '^J' cd-variable-accept

# --- 4c. Diagnóstico de herramientas y recursos -------------------------
# Muestra de dónde sale cada binario, duplicados y recursos.
function wsl-doctor() {
    emulate -L zsh
    local c p origin
    print -P "%B== Origen de cada binario ==%b"
    for c in node npm pnpm python3 pip pipx uv java adb git nvim docker kubectl code; do
        p="$(whence -p "$c" 2>/dev/null)"
        if [[ -z "$p" ]]; then printf '  %-8s (no encontrado)\n' "$c"; continue; fi
        case "$p" in
            /mnt/*)                    origin="WINDOWS" ;;
            /home/linuxbrew/*)         origin="brew" ;;
            *fnm*)                     origin="fnm" ;;
            *pnpm*)                    origin="pnpm" ;;
            $HOME/.cargo/*)            origin="cargo" ;;
            $HOME/.local/bin/*)        origin="local" ;;
            /usr/*|/bin/*|/sbin/*)     origin="dnf/sistema" ;;
            *)                         origin="otro" ;;
        esac
        printf '  %-8s %-13s %s\n' "$c" "[$origin]" "$p"
    done

    print -P "\n%B== Duplicados (el primero es el que gana) ==%b"
    for c in node npm python3 git adb docker; do
        (( $(whence -ap "$c" 2>/dev/null | wc -l) > 1 )) && {
            print "  $c:"; whence -ap "$c" | sed 's/^/     /'
        }
    done

    print -P "\n%B== PATH ==%b"
    print "  entradas totales: ${#path}   |   de Windows (/mnt/*): $(print -l $path | grep -c '^/mnt/')"

    print -P "\n%B== Recursos ==%b"
    free -h | sed -n '1,2p'
    df -h / | tail -1
}

# --- 4d. Integración WSL <-> Windows ------------------------------------
# Ruta de Windows de un archivo/carpeta de Linux (por defecto, la actual)
function towin() { emulate -L zsh; wslpath -w "$(realpath -m -- "${1:-.}")" }

# Portapapeles compartido (funciones, no alias, para que otras funciones
# puedan usarlas sin depender del orden de definición)
function pbcopy() {
    if (( $+commands[win32yank.exe] )); then win32yank.exe -i
    else clip.exe; fi
}
function pbpaste() {
    if (( $+commands[win32yank.exe] )); then win32yank.exe -o
    else powershell.exe -NoProfile -Command Get-Clipboard | tr -d '\r'; fi
}

# Abre en el Explorador de Windows (carpeta, archivo o URL)
function e() {
    emulate -L zsh
    local t="${1:-.}"
    [[ "$t" == http* ]] || t="$(towin "$t")"
    explorer.exe "$t"
    return 0   # explorer.exe devuelve 1 aunque abra bien
}

# Copia la ruta Windows de la carpeta actual (para pegarla en Android Studio, etc.)
function wslhere() {
    emulate -L zsh
    local w; w="$(towin "${1:-.}")"
    print -rn -- "$w" | pbcopy && print "Copiado: $w"
}

# Lanza un .exe del host en segundo plano, convirtiendo a ruta Windows los
# argumentos que existan en Linux.   _host_launch <exe> [args...]
function _host_launch() {
    emulate -L zsh
    local exe="$1"; shift
    [[ -x "$exe" ]] || { print -u2 "No encontrado: $exe"; return 1 }
    local -a args; local a
    for a in "$@"; do
        if [[ -e "$a" ]]; then args+=("$(wslpath -w "$(realpath -- "$a")")")
        else args+=("$a"); fi
    done
    ( nohup "$exe" "${args[@]}" >/dev/null 2>&1 & )
}

# ==================================================
# 5. Variables de rutas frecuentes
# ==================================================
REPO="$WIN_HOME/Ian/UPQ/4to-cuatri/Repos"
DAMR="$REPO/Desarrollo-movil"
DAWR="$WIN_HOME/Ian/Installs/installer/xampp/htdocs/Repositorios/DAW-ITIID-223--DavoBlas"

PG="$HOME/Dev"
PGI="$HOME/Dev/UPQ/Repos/DEV-APP/Proyectos-DAP"
WRP="$HOME/Dev/UPQ/Repos"
DAP="$WRP/DEV-APP/Desarrollo-movil/Apps-Moviles/"
DAW="$WRP/DEV-APP/DAW-ITIID-223--DavoBlas"
PSS="$HOME/Projects/Proyecto-SS"   # antes 'ƒ': un carácter no válido como nombre de variable

# ==================================================
# 6. Aliases y apps del host
# ==================================================
# eza / bat
if (( $+commands[eza] )); then
    # Si eza falla (p. ej. "Operation not supported" en montajes drvfs/red),
    # se cae al ls de GNU.
    function _eza_or_ls() { command eza "$@" 2>/dev/null || command ls --color=auto "$@" }
    alias ls='_eza_or_ls'
    alias ll='_eza_or_ls -lah'
    alias l='_eza_or_ls -lah'
    alias lt='eza --tree'
    alias ltg='eza --tree --git-ignore'
fi

if (( $+commands[bat] )); then
    alias cat='bat --paging=never'
elif (( $+commands[batcat] )); then      # nombre del binario en Debian/Ubuntu
    alias bat='batcat'
    alias cat='batcat --paging=never'
fi

# Generales (OMZ ya define '..', '...', ga, gc y gp, por eso no se repiten)
alias cls='clear'


# ==================================================
# Python: entornos virtuales
# ==================================================

# Crear y activar venv
function mkvenv() {
    emulate -L zsh
    local env="${1:-venv}"

    if [[ -e "$env" ]]; then
        print -u2 "Error: '$env' ya existe. No se modificó nada."
        return 1
    fi

    if ! command -v python3 >/dev/null 2>&1; then
        print -u2 "Error: python3 no está instalado."
        return 1
    fi

    python3 -m venv "$env" || {
        print -u2 "Error al crear el entorno virtual."
        return 1
    }

    print "Entorno '$env' creado correctamente."
    source "$env/bin/activate"
}

# Activar venv de la carpeta actual
function va() {
    emulate -L zsh
    local env="${1:-venv}"

    if [[ ! -f "$env/bin/activate" ]]; then
        print -u2 "Error: no existe un entorno virtual en '$env'."
        return 1
    fi

    source "$env/bin/activate"
}

# Eliminar venv de forma segura
function rmvenv() {
    emulate -L zsh
    local env="${1:-venv}"

    if [[ ! -f "$env/bin/activate" ]]; then
        print -u2 "Error: '$env' no parece ser un entorno virtual."
        return 1
    fi

    if [[ -n "$VIRTUAL_ENV" ]]; then
        local active="${VIRTUAL_ENV:A}"
        local target="${env:A}"

        if [[ "$active" == "$target" ]]; then
            print -u2 "Error: primero desactiva el entorno con vd."
            return 1
        fi
    fi

    print -n "¿Eliminar el entorno virtual '$env'? [y/N]: "
    local answer
    read -r answer

    if [[ "$answer" == [yY] ]]; then
        command rm -rf -- "$env"
        print "Entorno '$env' eliminado."
    else
        print "Operación cancelada."
    fi
}

# Desactivar entorno virtual
alias vd='deactivate'

# Mostrar Python activo
alias vp='which python'


# Git (gl sobrescribe 'git pull' del plugin git de OMZ)
alias gs='git status'
alias gl='git log --oneline --graph --decorate'

# Herramientas (solo si existen)
(( $+commands[nvim] ))    && alias v='nvim'
(( $+commands[docker] ))  && { alias d='docker'; alias dc='docker compose' }
alias k='kubectl'
(( $+commands[lazygit] )) && alias lg='lazygit'

# Programas de Windows (WSL): se abren desacoplados de la terminal y los
# argumentos que sean rutas de Linux se convierten a rutas de Windows.
#   obs ~/Dev/notas     studio ~/Dev/app     e .
OBSIDIAN_EXE="$WIN_HOME/Ian/Installs/Obsidian/Obsidian.exe"
Postman="$WIN_HOME/AppData/Local/Postman/Postman.exe"
as="$WIN_HOME/Ian/Installs/APPS/Movil/Android/Android\ Studio/bin/studio64.exe"  # verifica tu ruta
spotify="$WIN_HOME/AppData/Roaming/Spotify/spotify.exe"

function postman() { _host_launch "$Postman" "$@" }
function obs()     { _host_launch "$OBSIDIAN_EXE" "$@" }
function studio()  { _host_launch "$ANDROID_STUDIO_EXE" "$@" }   # 'as' choca con el ensamblador de GNU
function spotify() { _host_launch "$SPOTIFY_EXE" "$@" }

# --- Stack local liviano: nada corre al arrancar, todo a demanda ------------
#   srv web [puerto] [carpeta]      servidor integrado de PHP (:8000, ./public o .)
#   srv db  start|stop|status|shell|dump|import <archivo.sql>
#   srv apache [carpeta] [php]      Apache en contenedor en :8080 (.htaccess, Xdebug...)
#   srv adminer [puerto]            Adminer en :8085 (8081 lo usa Metro)
#   srv stop                        apaga db y apache
#   srv status                      qué corre y cuánta RAM usa
function srv() {
    emulate -L zsh
    local cmd="${1:-status}"
    (( $# )) && shift
    local -a dc=(docker compose -f "$HOME/.config/srv/compose.yaml")

    case "$cmd" in
        web)
            local port="${1:-8000}" root="${2:-}"
            [[ -z "$root" ]] && { [[ -d public ]] && root=public || root=. }
            print "http://localhost:$port   raiz: $root   (Ctrl+C para parar)"
            local router="$HOME/.config/srv/router.php"
            php -S "127.0.0.1:$port" -t "$root" "$router"
            ;;
        db)
            case "${1:-status}" in
                start)  "${dc[@]}" up -d db ;;
                stop)   "${dc[@]}" stop db ;;
                status) "${dc[@]}" ps db ;;
                shell)  "${dc[@]}" exec db mariadb -uroot ;;
                dump)   "${dc[@]}" exec -T db mariadb-dump -uroot --all-databases ;;
                import)
                    [[ -f "${2:-}" ]] || { print -u2 "uso: srv db import archivo.sql"; return 1 }
                    "${dc[@]}" exec -T db mariadb -uroot < "$2" ;;
                *) print -u2 "uso: srv db start|stop|status|shell|dump|import <archivo>"; return 1 ;;
            esac
            ;;
        apache)
            local root="${1:-.}" ver="${2:-8.4}"
            root="${root:A}"
            WWW="$root" PHP_VERSION="$ver" "${dc[@]}" --profile apache up -d --build web \
                && print "http://localhost:8080   raiz: $root   PHP $ver   (en tus apps, host de BD: db)"
            ;;
        adminer)
            local port="${1:-8085}" dir="$HOME/.local/share/adminer"
            if [[ ! -f "$dir/index.php" ]]; then
                mkdir -p "$dir" && curl -fsSL https://www.adminer.org/latest-mysql.php -o "$dir/index.php" || return 1
            fi
            print "http://localhost:$port   servidor: 127.0.0.1   (Ctrl+C para parar)"
            php -S "127.0.0.1:$port" -t "$dir"
            ;;
        stop)
            "${dc[@]}" --profile apache stop
            ;;
        status)
            print -P "%B== Contenedores del stack ==%b"
            "${dc[@]}" --profile apache ps --all 2>/dev/null
            print -P "%B== RAM de contenedores en marcha ==%b"
            docker stats --no-stream --format '  {{.Name}}  {{.MemUsage}}' 2>/dev/null
            print -P "%B== PHP integrado ==%b"
            local out
            out="$(ps -eo rss=,comm= | awk '$2 == "php" {printf "  %6.1f MB  %s\n", $1/1024, $2}')"
            print -r -- "${out:-  (nada corriendo)}"
            ;;
        *)
            print -u2 "uso: srv web|db|apache|adminer|stop|status"; return 1 ;;
    esac
}

# ==================================================
# 7. Herramientas modernas
# ==================================================
(( $+commands[zoxide] )) && eval "$(zoxide init zsh)"

# `fzf --zsh` requiere fzf >= 0.48
if (( $+commands[fzf] )); then
    source <(fzf --zsh)
fi

# PHP: pvm (como fnm)
export PVM_DIR="$HOME/.local/share/pvm"
[[ -d "$PVM_DIR/bin" ]] && path=("$PVM_DIR/bin" $path)
(( $+commands[pvm] )) && eval "$(pvm env)"

# Python: uv
(( $+commands[uv] )) && eval "$(uv generate-shell-completion zsh)"

# Node: fnm (con autocompletado)
if (( $+commands[fnm] )); then
    eval "$(fnm env --use-on-cd --shell zsh)"
    eval "$(fnm completions --shell zsh)"
fi

# kubectl (autocompletado)
(( $+commands[kubectl] )) && source <(kubectl completion zsh)

# ==================================================
# 8. Fastfetch (una sola vez, tras el primer prompt)
# ==================================================
if (( $+commands[fastfetch] )); then
    autoload -Uz add-zsh-hook

    function _run_fastfetch_once() {
        fastfetch
        add-zsh-hook -d precmd _run_fastfetch_once
        unfunction _run_fastfetch_once
    }
    add-zsh-hook precmd _run_fastfetch_once
fi

# ==================================================
# 9. Powerlevel10k (al final)
# ==================================================
[[ -f ~/.p10k.zsh ]] && source ~/.p10k.zsh

# pnpm
export PNPM_HOME='/home/Davolin/.local/share/pnpm'
case ":$PATH:" in
  ":$PNPM_HOME/bin:"*) ;;
  *) export PATH="$PNPM_HOME/bin:$PATH" ;;
esac
# pnpm end
