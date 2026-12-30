# Sourced by setup.sh after resolving the checkout.
source ./lib/utils.sh
source ./lib/links.sh
source ./lib/update_packages.sh

queue_config() {
    local id="config:${#task_ids[@]}" label=$1
    shift
    task_add "$id" "$label" "" normal "$@"
    config_tasks+=" $id"
}

queue_cli() {
    local name=$1 mode=normal
    shift
    [[ "$name" != warpd ]] || mode=terminal
    task_add "cli:$name" "$name" "$config_tasks" "$mode" "$@"
}

update_failed() {
    print_error "$1 failed"
    return 1
}

known_copy() {
    local path=${1#"$PWD"/} oid
    [[ -e .git ]] || return 1
    oid=$(git hash-object --no-filters -- "$2") || return 1
    git rev-list --objects HEAD -- "$path" |
        awk -v oid="$oid" '$1 == oid { found=1 } END { exit !found }'
}

# ZIP installations have no index. Exclude local state in writable config trees.
zip_files() (
    local file
    shopt -s dotglob nullglob
    for file in "$1"/*; do
        [[ ! -L "$file" ]] || continue
        case "${file#"$PWD"/}" in
            */.DS_Store | */.git | */__pycache__ | *_local) continue ;;
            zsh/.zshenv | zsh/.zshrc | zsh/.zprofile | vim/vimrc | nvim/init.lua | \
                claude/.gitignore | claude/CLAUDE.md | claude/settings.json | claude/statusline.sh | \
                claude/skills | claude/skills/*) ;;
            zsh/* | vim/* | nvim/* | claude/*) continue ;;
        esac
        if [[ -d "$file" ]]; then
            zip_files "$file"
        elif [[ -f "$file" ]]; then
            printf '%s\0' "$file"
        fi
    done
)

config_files() {
    local path=${1#"$PWD"/} file
    if [[ -f "$1" ]]; then
        printf '%s\0' "$1"
    elif [[ -e .git ]]; then
        git ls-files -z -- "$path" | while IFS= read -r -d '' file; do
            printf '%s\0' "$PWD/$file"
        done
    else
        zip_files "$1"
    fi
}

safe_destination() {
    local path=$1
    while [[ "$path" != "$HOME" && "$path" != / && -n "$path" ]]; do
        [[ ! -L "$path" ]] || return 1
        [[ "$path" == */* ]] || break
        path=${path%/*}
    done
}

place_config() {
    local mode=$1 src=$2 dest=$3
    safe_destination "$dest" || return 1
    mkdir -p "${dest%/*}" || return 1
    if [[ "$mode" == link ]]; then
        [[ ! -e "$dest" ]] && ln -s "$src" "$dest"
    else
        [[ ! -e "$dest" || -f "$dest" ]] && cp "$src" "$dest"
    fi
}

inspect_target() {
    local src=${1%/} dest=$2 file out matched=0 missing=()
    [[ -e "$src" && ! -L "$src" ]] || return 0
    if [[ -e .git && "$src" == "$PWD"/codex/skills/* ]]; then
        git ls-files --error-unmatch -- "${src#"$PWD"/}/SKILL.md" > /dev/null 2>&1 || return 0
    fi
    if [[ -L "$dest" ]]; then
        if [[ "$dest" -ef "$src" ]]; then
            print_info "linked: $dest"
            mode="link"
        else
            print_warn "keeping unrelated link: $dest"
        fi
        return 0
    fi
    safe_destination "$dest" || return 0
    if [[ ! -e "$dest" ]]; then
        absent+=("$src" "$dest")
        return 0
    fi
    [[ ! "$dest" -ef "$src" ]] || return 0
    if [[ -d "$src" && ! -d "$dest" || -f "$src" && ! -f "$dest" ]]; then
        print_warn "keeping incompatible destination: $dest"
        return 0
    fi

    while IFS= read -r -d '' file; do
        [[ -f "$file" && ! -L "$file" ]] || continue
        out="$dest${file#"$src"}"
        safe_destination "$out" || continue
        if [[ ! -e "$out" ]]; then
            missing+=("$file" "$out")
        elif [[ -f "$out" ]]; then
            if cmp -s "$file" "$out"; then
                matched=1
            elif known_copy "$file" "$out" ||
                { [[ "$NONINTERACTIVE" -eq 0 ]] && ask_yn "replace modified or unrecognized file $out?" n; }; then
                matched=1
                queue_config "copy $out" place_config copy "$file" "$out"
            else
                print_warn "keeping local file: $out"
            fi
        fi
    done < <(config_files "$src")
    if [[ "$matched" -eq 1 ]]; then
        print_info "copy detected: $dest"
        [[ -n "$mode" ]] || mode=copy
        queue_missing copy "${missing[@]}"
    fi
}

queue_missing() {
    local method=$1 src dest file
    shift
    while [[ $# -gt 0 ]]; do
        src=$1 dest=$2
        shift 2
        if [[ "$method" == link ]]; then
            queue_config "link $dest" place_config link "$src" "$dest"
        else
            while IFS= read -r -d '' file; do
                [[ -f "$file" && ! -L "$file" ]] || continue
                queue_config "copy $dest${file#"$src"}" place_config copy "$file" "$dest${file#"$src"}"
            done < <(config_files "$src")
        fi
    done
}

inspect_configs() {
    local tool mode absent
    local tools=(vim zsh tmux git alacritty neovim ssh bash codex agy claude)
    [[ "$OS" == Mac ]] && tools+=(yabai skhd aerospace)
    for tool in "${tools[@]}"; do
        mode=""
        absent=()
        each_target "$tool" inspect_target
        if [[ -n "$mode" ]]; then
            queue_missing "$mode" "${absent[@]}"
        fi
    done
}

inspect_tools() {
    local cmd installer
    for cmd in pixi uv brew cargo claude codex agy opencode; do
        need_cmd "$cmd" || continue
        [[ "$cmd" != brew || "$OS" == Mac ]] || continue
        [[ "$cmd" != cargo ]] || need_cmd rustup || continue
        installer=$cmd
        [[ "$cmd" != claude ]] || installer=claude-code
        queue_cli "$cmd" env DOTFILES_UPDATE_ONLY=1 "./install_scripts/$installer.sh"
    done
    if [[ -x "$HOME/.llama-app/llama" && -x "$HOME/.local/bin/llama" && ! -L "$HOME/.local/bin/llama" ]] &&
        cmp -s "$HOME/.llama-app/llama" "$HOME/.local/bin/llama"; then
        queue_cli "llama.cpp" env DOTFILES_UPDATE_ONLY=1 ./install_scripts/llama-cpp.sh
    fi
    for installer in warpd password-store; do
        [[ "$installer" != warpd || "$OS" == Mac ]] || continue
        if "./install_scripts/$installer.sh" --check-update; then
            queue_cli "$installer" env NONINTERACTIVE="$NONINTERACTIVE" "./install_scripts/$installer.sh" --update-only
        fi
    done
}

run_update() {
    local config_tasks=""
    export DOTFILES_DIR="$PWD"
    export TOOLS="${TOOLS:-${WORKS:-$HOME/works}/tools}" BIN="${BIN:-${WORKS:-$HOME/works}/bin}"
    export PATH="$PATH:$HOME/.local/bin:$BIN:${PIXI_HOME:-$TOOLS/pixi}/bin:${CARGO_HOME:-$HOME/.cargo}/bin"
    print_section "configurations"
    inspect_configs
    print_section "installed tools and packages"
    inspect_tools
    inspect_packages
    run_tasks UPDATE
}
