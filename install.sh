#!/bin/zsh
set -e

# Inherit .zshenv, then use the same Bash scheduler as link.sh and setup.sh.
if [[ -z "${BASH_VERSION:-}" ]]; then
    exec /bin/bash "$0" "$@"
fi

# cwd check
if [[ ! -e $PWD/install.sh ]]; then
    echo "install.sh is not detected"
    echo "execute ./install.sh in dotfiles directory"
    exit 1
fi

DOTFILES_DIR=$PWD
export DOTFILES_DIR
source "$DOTFILES_DIR/lib/utils.sh"

USAGE='
install.sh:
    bootstrap installer

USAGE:
    ./install.sh [FLAGS]

EXAMPLE:
    ./install.sh
    ./install.sh --pixi --uv --python3
    ./install.sh --pixi --pixi-pkgs --cargo --cargo-pkgs

OPTIONS:
    -h, --help          print help
    -j, --jobs N        concurrent tasks (default: up to 4, 1 for serial)
        --pixi          install pixi
        --pixi-pkgs     sync pixi global packages and prune unlisted environments
        --uv            install uv
        --brew          install Homebrew (Mac only)
        --brew-pkgs     sync Homebrew packages with cleanup (Mac only)
        --cargo         install Rust toolchain
        --cargo-pkgs    install cargo packages
        --warpd         install warpd (Mac only)
        --claude-code   install claude-code
        --codex         install codex
        --agy           install Google Antigravity CLI
        --python3       install python packages
        --gh-ext        install gh extensions
        --macos         apply macOS defaults and system settings
        --dockutil      remove all Dock items and rebuild the Dock (Mac only)
        --google-ime    enable and select Hiragana (Google) on macOS
        --iterm2        configure iTerm2 (Mac only)
'

: "${WORKS:=$HOME/works}"
: "${TOOLS:=$WORKS/tools}"
: "${MISC:=$WORKS/misc}"
: "${OTHERS:=$WORKS/others}"
: "${BIN:=$WORKS/bin}"
: "${SHARE:=$WORKS/share}"
: "${MNT:=$WORKS/mnt}"
: "${KEEP:=$WORKS/keep}"
export BIN
INSTALL_SCRIPTS="$DOTFILES_DIR/install_scripts"

JOBS=""
INSTALL_FLAGS=()
LINK_TOOLS=()
while [[ $# -gt 0 ]]; do
    case "$1" in
        -h | --help)
            echo "$USAGE"
            exit 0
            ;;
        -j | --jobs)
            set_jobs "${2:-}"
            shift
            ;;
        -j*) set_jobs "${1#-j}" ;;
        --jobs=*) set_jobs "${1#*=}" ;;
        --pixi | --pixi-pkgs | --uv | --brew | --brew-pkgs | --cargo | --cargo-pkgs | \
            --warpd | --claude-code | --codex | --agy | --python3 | --gh-ext | \
            --macos | --dockutil | --google-ime | --iterm2)
            INSTALL_FLAGS+=("$1")
            ;;
        --) break ;;
        *)
            print_error "Unknown option: $1"
            exit 1
            ;;
    esac
    shift
done

detect_os
worker=${DOTFILES_WORKER:-}
if [[ "$worker" != 1 && "$worker" != check ]]; then
    print_info "detected $OS ($(uname -m))"
    source ./lib/tasks.sh
    queue_components
    run_tasks INSTALL
    exit 0
fi
unset DOTFILES_WORKER

tool=${INSTALL_FLAGS[0]#--}
if [[ "${DOTFILES_UPDATE_ONLY:-}" == 1 && "$tool" == cargo* &&
    "$(command -v cargo)" == "$HOME/.cargo/bin/cargo" ]]; then
    if [[ ! -d "${CARGO_HOME:-}" ]]; then export CARGO_HOME="$HOME/.cargo"; fi
    if [[ ! -d "${RUSTUP_HOME:-}" ]]; then export RUSTUP_HOME="$HOME/.rustup"; fi
fi
if [[ "$worker" == check ]]; then
    cd "${tool%-pkgs}" || exit 2
    exec ./run.sh --check-update
fi
mkdir -p "$MISC" "$TOOLS" "$OTHERS" "$BIN" "$SHARE" "$MNT" "$KEEP"
case "$tool" in
    pixi-pkgs | brew-pkgs | cargo-pkgs) cd "${tool%-pkgs}" ;;
    python3 | gh-ext | iterm2) cd "$tool" ;;
    macos | dockutil | google-ime) exec ./macos/run.sh "--$tool" ;;
    *)
        cd "$TOOLS"
        exec "$INSTALL_SCRIPTS/$tool.sh"
        ;;
esac
exec ./run.sh
