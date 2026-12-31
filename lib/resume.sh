# shellcheck disable=SC2154
# State is scoped to one checkout, selection and set of installer inputs.
prepare_resume() {
    local id file key dir tools_dir=${TOOLS:-${WORKS:-$HOME/works}/tools}
    [[ "$open_tasks" == *" install:"* || "$title" == UPDATE ]] || return 0
    key=$(
        {
            printf '%s\n' "$PWD" "$HOME" "$title" "$tools_dir" "${BIN:-${WORKS:-$HOME/works}/bin}" \
                "${PIXI_HOME:-$tools_dir/pixi}" "${CARGO_HOME:-$tools_dir/rust/cargo}" "${UV_TOOL_DIR:-}"
            for id in "${task_ids[@]}"; do
                if [[ "$id" == install:* ]]; then echo "$id"; fi
            done | LC_ALL=C sort
            for file in install.sh install_scripts/*.sh lib/{tasks,resume,update,update_packages,utils}.sh \
                */run.sh macos/google-ime.swift pixi/pixi-global.toml brew/Brewfile cargo/list.yaml python3/requirements.txt gh-ext/list.yaml; do
                if [[ -f "$file" ]]; then cksum "$file"; fi
            done
        } | cksum
    )
    dir="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/resume-${key%% *}"
    if [[ -L "$dir" ]] || ! (umask 077 && mkdir -p "$dir"); then
        print_warn "resume state unavailable"
        return
    fi
    checkpoint=$dir
    export DOTFILES_CHECKPOINT="$dir"
}

# Recheck a completed batch if the local inventory has changed since it ran.
package_stamp() (
    set -o pipefail
    case "$1" in
        install:python3) uv tool list --offline --color never --show-version-specifiers ;;
        install:cargo-pkgs) cargo install --list --offline ;;
        install:pixi-pkgs) pixi global list --offline --json ;;
        install:brew-pkgs) HOMEBREW_NO_AUTO_UPDATE=1 brew list --versions ;;
        install:gh-ext) gh extension list ;;
    esac | cksum
)

resume_task() {
    local id=${task_ids[$1]} cmd stamp
    [[ -n "$checkpoint" && -f "$checkpoint/done-${id//\//_}" ]] || return 1
    # Update detection has already checked the current installation.
    case "$id" in
        cli:* | pkg:* | install:macos | install:google-ime | install:iterm2) return 0 ;;
        install:claude-code) cmd=claude ;;
        install:llama-cpp)
            [[ -x "$HOME/.local/bin/llama" ]]
            return
            ;;
        install:password-store)
            [[ -x "${BIN:-${WORKS:-$HOME/works}/bin}/pass" ]]
            return
            ;;
        install:*-pkgs | install:python3 | install:gh-ext)
            stamp=$(package_stamp "$id" 2> /dev/null) || return 1
            [[ "$stamp" == "$(< "$checkpoint/done-$id")" ]]
            return
            ;;
        install:*)
            cmd=${id#install:}
            ;;
        *) return 1 ;;
    esac
    need_cmd "$cmd"
}

save_task() {
    local id=${task_ids[$1]} stamp=""
    [[ -n "$checkpoint" ]] || return 0
    case "$id" in
        install:*-pkgs | install:python3 | install:gh-ext)
            stamp=$(package_stamp "$id" 2> /dev/null) || return 0
            ;;
        install:* | cli:* | pkg:*) ;;
        *) return 0 ;;
    esac
    printf '%s\n' "$stamp" > "$checkpoint/done-${id//\//_}" || print_warn "could not save progress for $id"
}

clear_resume() {
    [[ -n "$checkpoint" ]] || return 0
    rm -f "$checkpoint"/done-* "$checkpoint"/item-*
    rmdir "$checkpoint" 2> /dev/null || true
}
