#!/bin/bash
#
# setup.sh - interactive bootstrap for the th2ch-g/dotfiles repository.
#
# Remote (rustup-style one-liner):
#   curl -fsSL https://raw.githubusercontent.com/th2ch-g/dotfiles/main/setup.sh | bash
# Local (from a checkout):
#   ./setup.sh
#
# It prompts for how to fetch the repo (HTTPS clone / SSH clone / ZIP download),
# a profile (full / standard / guest / customize / update), and optional
# developer setup (origin -> SSH, make setup), then delegates to link.sh and
# install.sh. Missing prerequisites (git / zsh / unzip) can be installed on the
# spot after a confirmation prompt.
#
# When run as `curl ... | bash`, the script text itself occupies stdin, so every
# interactive prompt is read from /dev/tty (the same trick rustup uses).
#
# Non-interactive use (CI / containers):
#   SETUP_PROFILE=full|standard|guest|update
#   SETUP_FETCH=https|ssh|zip           choose the fetch method (default https)
#   SETUP_DIR=/path                     install directory (default ~/works/dotfiles)
#
# Flags (highest precedence; override the env vars above). Run --help for the
# full list. The essentials:
#   --profile full|standard|guest|update   choose the profile (customize: tty only)
#   --fetch https|ssh|zip           choose the fetch method
#   --dir /path                     install directory
#   -y, --yes                       skip the final confirm (implies non-interactive)
#   -h, --help                      print help and exit
# Any link.sh / install.sh toggle is also accepted to pick components directly
# (e.g. --zsh --git --pixi --uv). Over `curl ... | bash`, pass flags after -s --:
#   curl -fsSL .../setup.sh | bash -s -- --profile standard
#
# This script is self-contained on purpose: during a `curl | bash` run the
# repository (and lib/utils.sh) does not exist yet, so it ships its own tiny
# logging / OS-detect helpers and only delegates to link.sh / install.sh once
# the repository is available.
#
set -e

REPO_SLUG="th2ch-g/dotfiles"
REPO_NAME="${REPO_SLUG##*/}"
BRANCH="main"
REPO_HTTPS="https://github.com/${REPO_SLUG}.git"
REPO_SSH="git@github.com:${REPO_SLUG}.git"
REPO_ZIP="https://github.com/${REPO_SLUG}/archive/refs/heads/${BRANCH}.zip"
CLONE_DEST="${SETUP_DIR:-${HOME}/works/dotfiles}"
TTY="/dev/tty"

# Selection state (populated as we go).
OS=""
NONINTERACTIVE=0
PROFILE=""
JOBS=""
FAIL_FAST=0
CLONE_PROTO="" # https | ssh | zip ; empty when an existing checkout is reused
REPO_DIR=""
DO_SETURL_SSH=0
DO_MAKE_SETUP=0
LINK_TOOLS=()
INSTALL_FLAGS=()
PM_CMD=()
PM_DISPLAY=""

# Flag-driven selection (populated by parse_args). Component toggles are gathered
# here and appended to LINK_TOOLS / INSTALL_FLAGS *after* build_selection, so a
# profile base (which assigns those arrays with =) is not clobbered.
DIR_FLAG=""            # --dir value; applied to CLONE_DEST after parsing
PROFILE_FROM_FLAG=""   # holds "customize" so choose_profile honors it (tty run)
HAVE_COMPONENT_FLAGS=0 # 1 when any link/install toggle was seen (manual mode)
FLAG_LINK_TOOLS=()     # link.sh toggles collected from flags
FLAG_INSTALL_FLAGS=()  # install.sh toggles collected from flags

# --- self-contained helpers (lib/utils.sh is not available pre-clone) ---

# ANSI colors for the log helpers below (gated per-call on TTY + NO_COLOR).
_LOG_GREEN=$'\033[32m'
_LOG_YELLOW=$'\033[33m'
_LOG_RED=$'\033[31m'
_LOG_RESET=$'\033[0m'
_LOG_BOLD=$'\033[1m'

# Print "<icon> <msg>" to the current stream, wrapping it in <color>...reset
# only when the target fd ($4) is a TTY and NO_COLOR is unset. This keeps
# piped/redirected output and NO_COLOR users on plain, un-escaped text.
_log() {
    local color="$1" icon="$2" msg="$3" fd="$4"
    if [ -z "${NO_COLOR:-}" ] && [ "${TERM:-dumb}" != dumb ] && [ -t "$fd" ]; then
        printf '%s%s %s%s\n' "$color" "$icon" "$msg" "$_LOG_RESET"
    else
        printf '%s %s\n' "$icon" "$msg"
    fi
}

print_info() { _log "$_LOG_GREEN" '✔' "$1" 1; }
print_warn() { _log "$_LOG_YELLOW" '⚠' "$1" 2 >&2; }
print_error() { _log "$_LOG_RED" '✖' "$1" 2 >&2; }

# Section header. Mirrors print_section in lib/utils.sh; setup.sh ships its own
# copy because lib/utils.sh does not exist during a pre-clone curl|bash run.
print_section() {
    local title="$1"
    if [ -z "${NO_COLOR:-}" ] && [ "${TERM:-dumb}" != dumb ] && [ -t 1 ]; then
        local cols width line
        cols=$(tput cols 2> /dev/null || echo 80)
        [ "$cols" -gt 80 ] && cols=80
        width=$((cols - ${#title} - 4))
        [ "$width" -lt 0 ] && width=0
        line=$(printf '%*s' "$width" '')
        printf '%s── %s %s%s\n' "$_LOG_BOLD" "$title" "${line// /─}" "$_LOG_RESET"
    else
        printf -- '-- %s --\n' "$title"
    fi
}

need_cmd() { command -v "$1" > /dev/null 2>&1; }

detect_os() {
    case "$(uname -s)" in
        Darwin) OS="Mac" ;;
        Linux*) OS="Linux" ;;
        *)
            print_error "Unsupported platform: $(uname -s)"
            exit 1
            ;;
    esac
}

# Read a single line from the terminal into the named variable.
# Usage: prompt_read <var-name> <prompt-text>
prompt_read() {
    local __var="$1" __prompt="$2" __ans=""
    printf '%s' "$__prompt" > "$TTY"
    IFS= read -r __ans < "$TTY" || __ans=""
    printf -v "$__var" '%s' "$__ans"
}

# Yes/no prompt. Usage: ask_yn <prompt> <recommended:y|n> ; returns 0 for yes.
# An explicit y/n is required: empty input (Enter) re-asks instead of taking the
# recommended value, so the choice is always made on purpose.
ask_yn() {
    local prompt="$1" rec="$2" ans="" hint
    if [[ "$rec" == "y" ]]; then
        hint="[y/n] (recommended: y)"
    else
        hint="[y/n] (recommended: n)"
    fi
    while :; do
        prompt_read ans "  ${prompt} ${hint} "
        case "$ans" in
            [yY] | [yY][eE][sS]) return 0 ;;
            [nN] | [nN][oO]) return 1 ;;
            *) printf '  please answer y or n\n' > "$TTY" ;;
        esac
    done
}

# --- prerequisite installation ---

# Run a command as root: directly if already root, else via sudo.
run_root() {
    if [[ "$(id -u)" -eq 0 ]]; then
        "$@"
    elif need_cmd sudo; then
        sudo "$@"
    else
        print_error "root privileges required to run: $*"
        return 1
    fi
}

# Detect the platform package manager. Sets PM_CMD (install command, array) and
# PM_DISPLAY (human-readable). Returns non-zero when none is available.
detect_pm() {
    PM_CMD=()
    PM_DISPLAY=""
    if [[ "$OS" == "Mac" ]]; then
        PM_DISPLAY="xcode-select --install"
        return 0
    fi
    if need_cmd apt-get; then
        PM_CMD=(apt-get install -y)
    elif need_cmd dnf; then
        PM_CMD=(dnf install -y)
    elif need_cmd pacman; then
        PM_CMD=(pacman -S --noconfirm)
    elif need_cmd zypper; then
        PM_CMD=(zypper install -y)
    elif need_cmd apk; then
        PM_CMD=(apk add)
    else
        return 1
    fi
    PM_DISPLAY="${PM_CMD[*]}"
    return 0
}

# Install one package via the detected package manager. On macOS this triggers
# the Command Line Tools installer (which is an async GUI flow).
pm_install() {
    if [[ "$OS" == "Mac" ]]; then
        print_info "triggering Command Line Tools install: xcode-select --install"
        xcode-select --install 2> /dev/null || true
        if [[ "$NONINTERACTIVE" -eq 0 ]]; then
            local _ignore=""
            prompt_read _ignore "Press Enter once the Command Line Tools install finishes... "
        fi
        return 0
    fi
    if [[ "${PM_CMD[0]}" == "apt-get" ]]; then
        print_info "running: apt-get update"
        run_root apt-get update || true
    fi
    print_info "running: ${PM_DISPLAY} $*"
    run_root "${PM_CMD[@]}" "$@"
}

# Ensure <cmd> exists; offer to install <pkg> if missing. Exits on failure.
# Usage: ensure_tool <cmd> <pkg> <why>
ensure_tool() {
    local cmd="$1" pkg="$2" why="$3"
    need_cmd "$cmd" && return 0

    print_warn "${cmd} not found (${why})"
    if ! detect_pm; then
        print_error "no supported package manager found."
        print_error "install '${pkg}' manually, then re-run setup.sh"
        exit 1
    fi
    if [[ "$NONINTERACTIVE" -eq 0 ]]; then
        if ! ask_yn "install ${pkg} via '${PM_DISPLAY}'?" y; then
            print_error "install '${pkg}' manually, then re-run setup.sh"
            exit 1
        fi
    fi
    pm_install "$pkg"

    if ! need_cmd "$cmd"; then
        print_error "${cmd} is still missing; install '${pkg}' and re-run setup.sh"
        exit 1
    fi
}

ensure_zsh() { ensure_tool zsh zsh "install.sh runs under zsh"; }

# --- argument parsing ---

USAGE='
setup.sh:
    interactive bootstrap for the th2ch-g/dotfiles repository

USAGE:
    ./setup.sh [FLAGS]
    curl -fsSL .../setup.sh | bash -s -- [FLAGS]

EXAMPLE:
    ./setup.sh                                   fully interactive
    ./setup.sh --profile guest                   non-interactive profile
    ./setup.sh --profile update                  update installed tools and active package lists
    ./setup.sh --profile full --fetch ssh --yes  no prompts at all
    ./setup.sh --dir ~/dev/dotfiles              pre-seed dir, still interactive
    ./setup.sh --zsh --git --pixi --uv --yes     pick components directly (manual)

OPTIONS:
    -h, --help          print help
    -j, --jobs N        concurrent tasks (default: up to 4, 1 for serial)
        --fail-fast     stop scheduling on the first task failure (default: continue)
                        running tasks finish. Both modes return nonzero on failure
    -y, --yes           skip the final confirm (implies non-interactive)
        --profile <p>   profile: full | standard | guest | update
                        (customize is interactive-only; rejected without a tty)
                        update requires an existing checkout or extracted ZIP,
                        pulls Git with --ff-only and accepts no component toggles
                        syncs a full package list only if a listed item is installed
                        Pixi and Homebrew sync can remove unlisted items
        --fetch <m>     fetch method: https | ssh | zip (default https)
        --dir <path>    install directory (default ~/works/dotfiles)

    Component toggles below are also accepted and routed to the matching step.
    They extend a --profile base, or without a profile drive a manual selection
    (e.g. --zsh --git --pixi --uv). For per-flag detail see ./link.sh --help /
    ./install.sh --help. The --codex and --agy flags install the CLIs.
    Use --profile customize to link their settings.

    link passthrough (-> ./link.sh):
        --vim           vim config
        --zsh           zsh + sheldon config
        --tmux          tmux config
        --git           git config
        --alacritty     alacritty config
        --neovim        neovim config
        --ssh           ssh config (copied, not linked)
        --bash          bash profile (not recommended)
        --yabai         yabai config (Mac only)
        --skhd          skhd config (Mac only)
        --aerospace     aerospace config
        --claude        claude config

    install passthrough (-> ./install.sh):
        --pixi          install pixi
        --pixi-pkgs     sync pixi global packages and prune unlisted environments
        --uv            install uv
        --brew          Homebrew (Mac only)
        --brew-pkgs     sync Homebrew packages with cleanup (Mac only)
        --cargo         Rust toolchain
        --cargo-pkgs    cargo packages
        --warpd         warpd (Mac only)
        --claude-code   claude-code
        --codex         codex
        --agy           Google Antigravity CLI
        --python3       python packages
        --gh-ext        gh extensions
        --macos         apply macOS defaults and system settings
        --dockutil      remove all Dock items and rebuild the Dock (Mac only)
        --google-ime    enable and select Hiragana (Google) on macOS
        --iterm2        iTerm2 (Mac only)

ENVIRONMENT (lower precedence than flags):
    SETUP_PROFILE=full|standard|guest|update   SETUP_FETCH=https|ssh|zip   SETUP_DIR=/path
'

set_jobs() {
    if [[ ! "$1" =~ ^[1-9][0-9]*$ || "${#1}" -gt 9 ]]; then
        print_error "--jobs requires a positive integer (1-999999999)"
        exit 1
    fi
    JOBS=$1
}

# Validate + apply a --profile value. Named profiles force non-interactive
# (like SETUP_PROFILE); customize is deferred to choose_profile and needs a tty.
set_profile_flag() {
    if [[ -z "$1" ]]; then
        print_error "--profile requires an argument"
        exit 1
    fi
    case "$1" in
        full | standard | guest | update)
            if [[ -n "${SETUP_PROFILE:-}" && "$SETUP_PROFILE" != "$1" ]]; then
                print_warn "--profile overrides SETUP_PROFILE=${SETUP_PROFILE}"
            fi
            SETUP_PROFILE="$1"
            NONINTERACTIVE=1
            ;;
        customize)
            if { exec 3< "$TTY"; } 2> /dev/null; then
                exec 3<&-
                PROFILE_FROM_FLAG="customize"
            else
                print_error "--profile customize requires an interactive terminal"
                exit 1
            fi
            ;;
        *)
            print_error "--profile must be full|standard|guest|customize|update"
            exit 1
            ;;
    esac
}

# Validate + apply a --fetch value (pre-seeds, does not force non-interactive).
set_fetch_flag() {
    case "$1" in
        https | ssh | zip)
            SETUP_FETCH="$1"
            CLONE_PROTO="$1"
            ;;
        *)
            print_error "--fetch must be https|ssh|zip"
            exit 1
            ;;
    esac
}

# Apply a --dir value, expanding a leading ~ (word-splitting does not).
set_dir_flag() {
    local val="$1"
    if [[ -z "$val" ]]; then
        print_error "--dir requires an argument"
        exit 1
    fi
    if [[ "$val" == \~ || "$val" == \~/* ]]; then
        val="${HOME}${val#\~}"
    fi
    DIR_FLAG="$val"
}

# Parse CLI flags (mirrors link.sh / install.sh). Recognised link.sh/install.sh
# toggles are collected into FLAG_LINK_TOOLS / FLAG_INSTALL_FLAGS; value flags set
# the same SETUP_* vars the env-var paths read, so "flag > env" needs no rewiring.
parse_args() {
    while :; do
        case $1 in
            -h | --help)
                echo "$USAGE" >&1
                exit 0
                ;;
            -j | --jobs)
                set_jobs "${2:-}"
                shift
                ;;
            -j*) set_jobs "${1#-j}" ;;
            --jobs=*) set_jobs "${1#*=}" ;;
            --fail-fast) FAIL_FAST=1 ;;
            -y | --yes)
                NONINTERACTIVE=1
                ;;
            --profile)
                if [[ -z "${2:-}" || "$2" == -* ]]; then
                    print_error "--profile requires an argument"
                    exit 1
                fi
                set_profile_flag "$2"
                shift
                ;;
            --profile=*)
                set_profile_flag "${1#*=}"
                ;;
            --fetch)
                if [[ -z "${2:-}" || "$2" == -* ]]; then
                    print_error "--fetch requires an argument"
                    exit 1
                fi
                set_fetch_flag "$2"
                shift
                ;;
            --fetch=*)
                set_fetch_flag "${1#*=}"
                ;;
            --dir)
                if [[ -z "${2:-}" || "$2" == -* ]]; then
                    print_error "--dir requires an argument"
                    exit 1
                fi
                set_dir_flag "$2"
                shift
                ;;
            --dir=*)
                set_dir_flag "${1#*=}"
                ;;
            # link.sh passthrough toggles
            --vim | --zsh | --tmux | --git | --alacritty | --neovim | --ssh | --bash | \
                --yabai | --skhd | --aerospace | --claude)
                FLAG_LINK_TOOLS+=("$1")
                HAVE_COMPONENT_FLAGS=1
                ;;
            # install.sh passthrough toggles
            --pixi | --pixi-pkgs | --uv | --brew | --brew-pkgs | --cargo | --cargo-pkgs | \
                --warpd | --claude-code | --codex | --agy | --python3 | --gh-ext | \
                --macos | --dockutil | --google-ime | --iterm2)
                FLAG_INSTALL_FLAGS+=("$1")
                HAVE_COMPONENT_FLAGS=1
                ;;
            --)
                shift
                break
                ;;
            -?*)
                print_error "Unknown option: $1"
                exit 1
                ;;
            *)
                break
                ;;
        esac
        shift
    done
}

# --- phases ---

validate_env() {
    if [[ -n "${SETUP_PROFILE:-}" ]]; then
        case "$SETUP_PROFILE" in
            full | standard | guest | update) ;;
            *)
                print_error "SETUP_PROFILE must be full|standard|guest|update (got: ${SETUP_PROFILE})"
                exit 1
                ;;
        esac
        NONINTERACTIVE=1
    fi
    # Flags (-y / --profile) or the env var above may have forced non-interactive.
    [[ "$NONINTERACTIVE" -eq 1 ]] && return
    # Interactive run: make sure we can actually reach the terminal.
    if ! { exec 3< "$TTY"; } 2> /dev/null; then
        print_error "No interactive terminal (/dev/tty) available."
        print_error "Run ./setup.sh from a terminal, or set SETUP_PROFILE=full|standard|guest|update."
        exit 1
    fi
    exec 3<&-
}

choose_fetch_method() {
    if [[ "$NONINTERACTIVE" -eq 1 ]]; then
        case "${SETUP_FETCH:-https}" in
            https | ssh | zip) CLONE_PROTO="${SETUP_FETCH:-https}" ;;
            *)
                print_error "SETUP_FETCH must be https|ssh|zip (got: ${SETUP_FETCH})"
                exit 1
                ;;
        esac
        return
    fi
    # A --fetch flag (or SETUP_FETCH) pre-seeds the choice; skip the prompt.
    if [[ -n "${SETUP_FETCH:-}" ]]; then
        case "$SETUP_FETCH" in
            https | ssh | zip)
                CLONE_PROTO="$SETUP_FETCH"
                return
                ;;
        esac
    fi
    local choice=""
    prompt_read choice "How to fetch dotfiles?  [1] HTTPS clone (default)  [2] SSH clone  [3] ZIP (no git) : "
    case "$choice" in
        2 | ssh | SSH) CLONE_PROTO="ssh" ;;
        3 | zip | ZIP) CLONE_PROTO="zip" ;;
        *) CLONE_PROTO="https" ;;
    esac
}

# Abort if the destination already holds non-checkout content.
guard_dest() {
    [[ -e "$CLONE_DEST" ]] || return 0
    [[ -d "$CLONE_DEST/.git" ]] && return 0
    if [[ -n "$(find "$CLONE_DEST" -mindepth 1 -maxdepth 1 -print -quit 2> /dev/null)" ]]; then
        print_error "destination exists and is not a dotfiles checkout: $CLONE_DEST"
        print_error "remove it or choose another directory (SETUP_DIR=...)"
        exit 1
    fi
}

# Download + extract the branch ZIP (the "without git" path from the README).
fetch_zip() {
    ensure_tool unzip unzip "to extract the ZIP archive"
    local dl=""
    if need_cmd curl; then
        dl="curl"
    elif need_cmd wget; then
        dl="wget"
    else
        ensure_tool curl curl "to download the ZIP archive"
        dl="curl"
    fi

    local tmpd=""
    tmpd="$(mktemp -d)"
    print_info "downloading ${REPO_ZIP}"
    if [[ "$dl" == "curl" ]]; then
        curl -fsSL -o "$tmpd/dotfiles.zip" "$REPO_ZIP"
    else
        wget -qO "$tmpd/dotfiles.zip" "$REPO_ZIP"
    fi
    unzip -q "$tmpd/dotfiles.zip" -d "$tmpd"
    # an empty pre-existing dir would make `mv` nest the source inside it
    [[ -d "$CLONE_DEST" ]] && rmdir "$CLONE_DEST"
    mv "$tmpd/${REPO_NAME}-${BRANCH}" "$CLONE_DEST"
    rm -rf "$tmpd"
    print_info "extracted to ${CLONE_DEST}"
}

fetch_repo() {
    guard_dest
    mkdir -p "$(dirname "$CLONE_DEST")"
    case "$CLONE_PROTO" in
        ssh)
            ensure_tool git git "to clone the repository"
            print_info "cloning ${REPO_SSH} -> ${CLONE_DEST}"
            git clone "$REPO_SSH" "$CLONE_DEST"
            ;;
        zip)
            fetch_zip
            ;;
        *)
            ensure_tool git git "to clone the repository"
            print_info "cloning ${REPO_HTTPS} -> ${CLONE_DEST}"
            git clone "$REPO_HTTPS" "$CLONE_DEST"
            ;;
    esac
}

# Decide which directory holds the repo: reuse a local checkout or fetch.
resolve_repo() {
    if [[ -f "$PWD/link.sh" && -f "$PWD/install.sh" && -f "$PWD/setup.sh" ]] &&
        [[ "$PROFILE" != update || -z "$DIR_FLAG${SETUP_DIR:-}" ]]; then
        REPO_DIR="$PWD"
        print_info "using current checkout: $REPO_DIR"
        if [[ -n "$DIR_FLAG" || -n "${SETUP_FETCH:-}" ]]; then
            print_warn "reusing current checkout; --fetch/--dir ignored"
        fi
        return
    fi

    # Clone destination: default ~/works/dotfiles, overridable via the SETUP_DIR
    # env var, the --dir flag (already applied to CLONE_DEST), or, in interactive
    # runs without such a pre-seed, by typing a path at the prompt.
    if [[ "$NONINTERACTIVE" -eq 0 && -z "$DIR_FLAG" && -z "${SETUP_DIR:-}" ]]; then
        local dest_in=""
        prompt_read dest_in "Install directory? [${CLONE_DEST}] : "
        if [[ -n "$dest_in" ]]; then
            # expand a leading ~ (read does not perform tilde expansion)
            if [[ "$dest_in" == \~ || "$dest_in" == \~/* ]]; then
                dest_in="${HOME}${dest_in#\~}"
            fi
            CLONE_DEST="$dest_in"
        fi
    fi

    if [[ "$PROFILE" == update ]]; then
        if [[ ! -f "$CLONE_DEST/setup.sh" || ! -f "$CLONE_DEST/link.sh" || ! -f "$CLONE_DEST/install.sh" ]]; then
            print_error "update requires an existing dotfiles directory: $CLONE_DEST"
            exit 1
        fi
        REPO_DIR="$CLONE_DEST"
        return
    fi
    if [[ -d "$CLONE_DEST/.git" ]]; then
        REPO_DIR="$CLONE_DEST"
        print_info "reusing existing clone: $REPO_DIR"
        return
    fi

    choose_fetch_method
    fetch_repo
    REPO_DIR="$CLONE_DEST"
}

choose_profile() {
    # Precedence: --profile customize > profile (flag/env) > manual toggles > menu.
    if [[ -n "$PROFILE_FROM_FLAG" ]]; then
        PROFILE="$PROFILE_FROM_FLAG"
        print_info "profile from flag: $PROFILE"
        return
    fi
    if [[ -n "${SETUP_PROFILE:-}" ]]; then
        PROFILE="$SETUP_PROFILE"
        print_info "non-interactive profile: $PROFILE"
        return
    fi
    if [[ "$HAVE_COMPONENT_FLAGS" -eq 1 ]]; then
        PROFILE="manual"
        print_info "manual selection from flags"
        return
    fi
    # -y/--yes alone with nothing selected: skip the menu (confirm_and_run exits).
    if [[ "$NONINTERACTIVE" -eq 1 ]]; then
        PROFILE=""
        return
    fi
    local ans=""
    {
        printf '\n'
        print_section "install profile"
        printf '  1) full       everything for this machine\n'
        printf '  2) standard   core tools (pixi, uv, cargo, claude-code, ...)\n'
        printf '  3) guest      link-only (zsh, vim, tmux, nvim)\n'
        printf '  4) customize  toggle each component\n'
        printf '  5) update     update existing configurations and tools, sync active package lists\n'
    } > "$TTY"
    prompt_read ans "> "
    case "$ans" in
        1 | full) PROFILE="full" ;;
        2 | standard) PROFILE="standard" ;;
        3 | guest) PROFILE="guest" ;;
        4 | customize) PROFILE="customize" ;;
        5 | update) PROFILE="update" ;;
        *)
            print_warn "invalid choice, defaulting to standard"
            PROFILE="standard"
            ;;
    esac
}

build_full() {
    LINK_TOOLS=(--zsh --git --tmux --vim --neovim --ssh --aerospace)
    if [[ "$OS" == "Mac" ]]; then
        INSTALL_FLAGS=(
            --pixi --pixi-pkgs --uv --cargo --cargo-pkgs
            --brew --brew-pkgs --warpd --claude-code --codex --agy
            --python3 --gh-ext --iterm2 --macos --dockutil --google-ime
        )
    else
        INSTALL_FLAGS=(
            --pixi --pixi-pkgs --uv --cargo --cargo-pkgs
            --claude-code --codex --agy --python3 --gh-ext
        )
    fi
    DO_SETURL_SSH=1
    DO_MAKE_SETUP=1
}

build_standard() {
    LINK_TOOLS=(--git --zsh --tmux --vim --neovim --ssh --aerospace)
    INSTALL_FLAGS=(--pixi --pixi-pkgs --uv --cargo --cargo-pkgs --claude-code --codex --agy --python3)
    DO_SETURL_SSH=0
    DO_MAKE_SETUP=0
}

build_guest() {
    LINK_TOOLS=(--zsh --vim --tmux --neovim)
    INSTALL_FLAGS=()
    DO_SETURL_SSH=0
    DO_MAKE_SETUP=0
}

# Interactive per-component toggles.
customize() {
    {
        printf '\n'
        print_section "link components"
    } > "$TTY"
    if ask_yn "link zsh?" y; then LINK_TOOLS+=(--zsh); fi
    if ask_yn "link git?" y; then LINK_TOOLS+=(--git); fi
    if ask_yn "link tmux?" y; then LINK_TOOLS+=(--tmux); fi
    if ask_yn "link vim?" y; then LINK_TOOLS+=(--vim); fi
    if ask_yn "link neovim?" y; then LINK_TOOLS+=(--neovim); fi
    if ask_yn "link ssh config?" y; then LINK_TOOLS+=(--ssh); fi
    if ask_yn "link aerospace?" y; then LINK_TOOLS+=(--aerospace); fi
    if ask_yn "link alacritty?" n; then LINK_TOOLS+=(--alacritty); fi
    if [[ "$OS" == "Mac" ]]; then
        if ask_yn "link yabai?" n; then LINK_TOOLS+=(--yabai); fi
        if ask_yn "link skhd?" n; then LINK_TOOLS+=(--skhd); fi
    fi
    if ask_yn "link codex?" n; then LINK_TOOLS+=(--codex); fi
    if ask_yn "link Antigravity CLI settings, instructions and skills?" n; then LINK_TOOLS+=(--agy); fi
    if ask_yn "link claude?" n; then LINK_TOOLS+=(--claude); fi
    if ask_yn "link bash profile? (not recommended)" n; then LINK_TOOLS+=(--bash); fi

    {
        printf '\n'
        print_section "install components"
    } > "$TTY"
    if ask_yn "install pixi + global pkgs?" y; then INSTALL_FLAGS+=(--pixi --pixi-pkgs); fi
    if ask_yn "install uv?" y; then INSTALL_FLAGS+=(--uv); fi
    if ask_yn "install cargo + pkgs?" y; then INSTALL_FLAGS+=(--cargo --cargo-pkgs); fi
    if ask_yn "install claude-code?" y; then INSTALL_FLAGS+=(--claude-code); fi
    if ask_yn "install codex?" y; then INSTALL_FLAGS+=(--codex); fi
    if ask_yn "install Antigravity CLI (agy)?" y; then INSTALL_FLAGS+=(--agy); fi
    if ask_yn "install python pkgs?" y; then INSTALL_FLAGS+=(--python3); fi
    if ask_yn "install gh extensions?" y; then INSTALL_FLAGS+=(--gh-ext); fi
    if [[ "$OS" == "Mac" ]]; then
        if ask_yn "install Homebrew + pkgs?" y; then INSTALL_FLAGS+=(--brew --brew-pkgs); fi
        if ask_yn "install warpd?" n; then INSTALL_FLAGS+=(--warpd); fi
        if ask_yn "configure iTerm2?" n; then INSTALL_FLAGS+=(--iterm2); fi
        if ask_yn "configure macOS defaults (--macos)?" n; then INSTALL_FLAGS+=(--macos); fi
        if ask_yn "remove all Dock items and rebuild the Dock (--dockutil)?" n; then INSTALL_FLAGS+=(--dockutil); fi
        if ask_yn "enable Google Japanese Input (--google-ime)?" y; then INSTALL_FLAGS+=(--google-ime); fi
    fi
}

build_selection() {
    case "$PROFILE" in
        full) build_full ;;
        standard) build_standard ;;
        guest) build_guest ;;
        customize) customize ;;
        manual) ;; # components come from flag toggles, merged in main()
    esac
}

# Optional developer setup. Only meaningful for git checkouts (ZIP has no .git).
choose_dev_steps() {
    if [[ ! -d "$REPO_DIR/.git" ]]; then
        DO_SETURL_SSH=0
        DO_MAKE_SETUP=0
        return
    fi
    if [[ "$NONINTERACTIVE" -eq 1 ]]; then
        return
    fi
    local d1 d2
    if [[ "$DO_SETURL_SSH" -eq 1 ]]; then d1="y"; else d1="n"; fi
    if [[ "$DO_MAKE_SETUP" -eq 1 ]]; then d2="y"; else d2="n"; fi
    {
        printf '\n'
        print_section "developer setup"
    } > "$TTY"
    if ask_yn "set git origin to SSH (for committing)?" "$d1"; then
        DO_SETURL_SSH=1
    else
        DO_SETURL_SSH=0
    fi
    if ask_yn "run 'make setup' (pre-commit hooks)?" "$d2"; then
        DO_MAKE_SETUP=1
    else
        DO_MAKE_SETUP=0
    fi
}

run_steps() {
    cd "$REPO_DIR"
    source ./lib/utils.sh
    source ./lib/tasks.sh
    queue_components
    if [[ "$DO_SETURL_SSH" -eq 1 && -d ".git" ]]; then
        task_add dev:origin "switch origin to SSH" "$open_tasks" normal git remote set-url origin "$REPO_SSH"
    fi
    if [[ "$DO_MAKE_SETUP" -eq 1 && -d ".git" ]]; then
        if need_cmd make; then
            task_add dev:hooks "make setup" "$open_tasks" normal make setup
        else
            print_warn "make not found, skipping 'make setup'"
        fi
    fi
    run_tasks SETUP "$FAIL_FAST"
}

warn_package_cleanup() {
    if [[ "$PROFILE" == update || " ${INSTALL_FLAGS[*]} " == *" --pixi-pkgs "* ]]; then
        print_warn "Pixi sync removes global environments outside the manifest if Pixi is installed."
    fi
    if [[ "$OS" == Mac && ("$PROFILE" == update || " ${INSTALL_FLAGS[*]} " == *" --brew-pkgs "*) ]]; then
        print_warn "Homebrew sync removes packages outside the Brewfile if Homebrew is installed."
    fi
}

confirm_and_run() {
    if [[ "${#LINK_TOOLS[@]}" -eq 0 && "${#INSTALL_FLAGS[@]}" -eq 0 ]]; then
        print_warn "nothing selected, exiting"
        exit 0
    fi

    printf '\n'
    print_section "planned actions (repo: $REPO_DIR, profile: $PROFILE)"
    [[ "${#LINK_TOOLS[@]}" -gt 0 ]] && printf '  link    : ./link.sh %s\n' "${LINK_TOOLS[*]}"
    [[ "${#INSTALL_FLAGS[@]}" -gt 0 ]] && printf '  install : ./install.sh %s\n' "${INSTALL_FLAGS[*]}"
    [[ "$DO_SETURL_SSH" -eq 1 ]] && printf '  remote  : git remote set-url origin (ssh)\n'
    [[ "$DO_MAKE_SETUP" -eq 1 ]] && printf '  hooks   : make setup\n'
    printf '\n'
    warn_package_cleanup

    if [[ "$NONINTERACTIVE" -eq 0 ]]; then
        if ! ask_yn "proceed?" y; then
            print_info "aborted"
            exit 0
        fi
    fi
    run_steps
    print_info "done"
}

update_existing() {
    if [[ "$HAVE_COMPONENT_FLAGS" -eq 1 ]]; then
        print_error "update cannot be combined with component flags"
        return 1
    fi
    cd "$REPO_DIR"
    print_section "update existing configurations, CLIs and managed packages ($PWD)"
    if [[ -e .git ]]; then
        print_info "git pull --ff-only"
    else
        print_info "using local files (no Git checkout)"
    fi
    print_info "Sync a full package list only when at least one listed item is installed."
    warn_package_cleanup
    if [[ "$NONINTERACTIVE" -eq 0 ]] && ! ask_yn "proceed?" y; then
        print_info "aborted"
        return 0
    fi
    if [[ -e .git ]]; then
        git pull --ff-only < /dev/null
    fi
    # Load the updated definitions only after the fast-forward.
    if [[ ! -f lib/update.sh ]]; then
        print_error "this dotfiles directory does not support update: $PWD"
        return 1
    fi
    source ./lib/tasks.sh
    source ./lib/update.sh
    run_update
}

main() {
    parse_args "$@"
    [[ -n "$DIR_FLAG" ]] && CLONE_DEST="$DIR_FLAG"
    detect_os
    print_info "detected ${OS} ($(uname -m))"
    validate_env
    choose_profile
    resolve_repo
    if [[ "$PROFILE" == update ]]; then
        update_existing
        return
    fi
    build_selection
    # Append flag toggles after build_selection: build_* assign LINK_TOOLS /
    # INSTALL_FLAGS with =, so merging any earlier would be clobbered.
    [[ "${#FLAG_LINK_TOOLS[@]}" -gt 0 ]] && LINK_TOOLS+=("${FLAG_LINK_TOOLS[@]}")
    [[ "${#FLAG_INSTALL_FLAGS[@]}" -gt 0 ]] && INSTALL_FLAGS+=("${FLAG_INSTALL_FLAGS[@]}")
    if [[ "${#INSTALL_FLAGS[@]}" -gt 0 ]]; then
        ensure_zsh
    fi
    choose_dev_steps
    confirm_and_run
}

main "$@"
