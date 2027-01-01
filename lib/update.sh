# Sourced by setup.sh after resolving the checkout.
source ./lib/utils.sh
source ./lib/links.sh

queue_config() {
    # shellcheck disable=SC2154
    local id="config:${#task_ids[@]}" label=$1
    shift
    task_add "$id" "$label" "" normal "$@"
    config_tasks+=" $id"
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
    if [[ -e .git && ("$src" == "$PWD"/codex/skills/* || "$src" == "$PWD"/agy/skills/*) ]]; then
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

select_packages() {
    local flag=$1 status
    if DOTFILES_WORKER=check ./install.sh "$flag"; then
        flags+=("$flag")
    else
        status=$?
        if [[ "$status" == 1 ]]; then
            print_info "skipping $flag (no listed packages installed)"
        else
            print_error "could not check installed packages for $flag"
            if [[ "$check_status" == 0 ]]; then check_status=$status; fi
            if [[ "$FAIL_FAST" == 1 ]]; then return "$status"; fi
        fi
    fi
}

inspect_tools() {
    local flags=()
    if need_cmd pixi; then
        flags+=(--pixi)
        select_packages --pixi-pkgs
    fi
    if need_cmd uv; then
        flags+=(--uv)
        select_packages --python3
    fi
    if need_cmd cargo; then
        if need_cmd rustup; then flags+=(--cargo); fi
        select_packages --cargo-pkgs
    fi
    if need_cmd gh; then select_packages --gh-ext; fi
    if need_cmd claude; then flags+=(--claude-code); fi
    if need_cmd codex; then flags+=(--codex); fi
    if need_cmd agy; then flags+=(--agy); fi
    if [[ "$OS" == Mac ]]; then
        if need_cmd brew; then
            flags+=(--brew)
            select_packages --brew-pkgs
        fi
        if ./install_scripts/warpd.sh --check-update; then flags+=(--warpd); fi
    fi
    queue_installs "$config_tasks" "${flags[@]}"
}

run_update() {
    local config_tasks="" check_status=0
    export DOTFILES_DIR="$PWD" DOTFILES_UPDATE_ONLY=1 NONINTERACTIVE
    print_section "configurations"
    inspect_configs
    print_section "installed tools and packages"
    inspect_tools
    run_tasks UPDATE "$FAIL_FAST"
    if [[ "$check_status" != 0 ]]; then
        print_error "Update incomplete. Some package lists could not be checked."
        return "$check_status"
    fi
}
