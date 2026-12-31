# Bash 3.2 task queue. Commands are slices of argv, never shell strings.
source ./lib/progress.sh
source ./lib/resume.sh

task_ids=()
task_labels=()
task_needs=()
task_modes=()
task_offsets=()
task_lengths=()
task_args=()
task_states=()
task_pids=()
task_starts=()
task_times=()
open_tasks=" "

task_add() {
    local key=$1 label=$2 needs=$3 mode=$4
    shift 4
    [[ "$open_tasks" != *" $key "* ]] || return 0
    open_tasks+="$key "
    task_ids+=("$key")
    task_labels+=("$label")
    task_needs+=("$needs")
    task_modes+=("$mode")
    task_offsets+=("${#task_args[@]}")
    task_lengths+=("$#")
    task_args+=("$@")
    task_states+=(WAIT)
}

task_ready() {
    local dep
    for dep in ${task_needs[$1]}; do
        [[ "$open_tasks" != *" $dep "* ]] || return 1
    done
    return 0
}

# Identify collisions before dispatch so ln -i has exclusive use of the terminal.
check_link_prompt() {
    if [[ -L "$2" ]]; then
        [[ "$(readlink "$2")" == "$1" ]] || mode=terminal
    elif [[ -e "$2" && ! -d "$2" ]]; then
        mode=terminal
    fi
}

queue_components() {
    local flag tool mode needs copy=() base="link:zsh link:git link:ssh"
    if [[ "${#LINK_TOOLS[@]}" -gt 0 ]]; then
        source ./lib/links.sh
        mkdir -p "$XDG_CONFIG_HOME"
    fi
    if [[ "${cp_flag:-false}" == true ]]; then copy=(--cp); fi
    for flag in "${LINK_TOOLS[@]}"; do
        tool=${flag#--}
        mode=normal
        needs=""
        case "$tool" in
            vim | neovim) needs="$base install:pixi-pkgs" ;;
            yabai | skhd | aerospace)
                [[ "$OS" == Mac ]] || mode=skip
                ;;
        esac
        if [[ "$mode" != skip && "${#copy[@]}" == 0 && "$tool" != ssh ]]; then
            each_target "$tool" check_link_prompt
        fi
        task_add "link:$tool" "link $tool" "$needs" "$mode" env DOTFILES_WORKER=1 ./link.sh "${copy[@]}" "$flag"
        if [[ "$tool" == claude ]]; then
            task_add claude:setup "configure claude" "$base link:claude link:codex install:claude-code install:codex install:pixi-pkgs" \
                normal env DOTFILES_WORKER=claude-setup ./link.sh --claude
        fi
    done

    for flag in "${INSTALL_FLAGS[@]}"; do
        tool=${flag#--}
        needs=$base
        mode=normal
        case "$tool" in
            pixi-pkgs) needs+=" install:pixi" ;;
            cargo-pkgs) needs+=" install:cargo install:pixi-pkgs" ;;
            python3) needs+=" install:uv install:pixi-pkgs" ;;
            gh-ext) needs+=" install:pixi-pkgs" ;;
            codex | agy) needs+=" link:$tool" ;;
            claude-code) needs+=" link:claude" ;;
            brew) need_cmd brew || mode=terminal ;;
            warpd) mode=terminal ;;
            brew-pkgs)
                needs+=" install:brew"
                mode=terminal
                ;;
            macos | dockutil | google-ime | iterm2)
                needs+=" install:brew-pkgs"
                mode=terminal
                ;;
        esac
        if [[ "$OS" != Mac ]]; then
            case "$tool" in brew | brew-pkgs | macos | dockutil | google-ime | iterm2 | warpd) mode=skip ;; esac
        fi
        task_add "install:$tool" "install $tool" "$needs" "$mode" env DOTFILES_WORKER=1 ./install.sh "$flag"
    done
}

task_finish() {
    local i=$1 code=$2 log="$task_dir/$1.log"
    open_tasks=${open_tasks/" ${task_ids[i]} "/ }
    task_times[i]=$((SECONDS - task_starts[i]))
    task_pids[i]=""
    if [[ "$code" -ne 0 ]]; then
        task_states[i]=FAIL
        failed=$((failed + 1))
        if [[ "$result" == 0 ]]; then result=$code; fi
    else
        task_states[i]=DONE
        done_count=$((done_count + 1))
        if [[ -e "$task_dir/$i.warn" ]]; then
            task_states[i]=WARN
        else
            save_task "$i"
        fi
    fi
    progress_clear
    progress_event "$i"
    if [[ -s "$log" ]]; then
        cat "$log"
        printf '\n'
    fi
    rm -f "$log"
}

task_launch() {
    local i=$1 start=${task_offsets[$1]} size=${task_lengths[$1]} rc=0
    local argv=("${task_args[@]:start:size}")
    task_starts[i]=$SECONDS
    task_states[i]=RUN
    if [[ "${task_modes[i]}" == terminal ]]; then
        progress_clear
        progress_event "$i"
        if [[ "${NONINTERACTIVE:-0}" == 0 ]] && { true < /dev/tty; } 2> /dev/null; then
            DOTFILES_WARN_FILE="$task_dir/$i.warn" "${argv[@]}" < /dev/tty || rc=$?
        else
            DOTFILES_WARN_FILE="$task_dir/$i.warn" "${argv[@]}" < /dev/null || rc=$?
        fi
        task_finish "$i" "$rc"
        return
    fi
    if [[ "$live" == 0 ]]; then progress_event "$i"; fi
    # Give each background command a process group for signal cleanup.
    set -m
    DOTFILES_WARN_FILE="$task_dir/$i.warn" "${argv[@]}" < /dev/null > "$task_dir/$i.log" 2>&1 &
    task_pids[i]=$!
    set +m
    running=$((running + 1))
}

task_collect() {
    local i pid rc
    for i in "${!task_pids[@]}"; do
        pid=${task_pids[i]}
        [[ -n "$pid" ]] || continue
        if ! kill -0 "$pid" 2> /dev/null; then
            rc=0
            wait "$pid" || rc=$?
            running=$((running - 1))
            task_finish "$i" "$rc"
        fi
    done
}

task_cleanup() {
    local pid
    trap - EXIT WINCH
    trap '' INT TERM HUP
    progress_clear
    for pid in "${task_pids[@]}"; do
        [[ -n "$pid" ]] || continue
        kill -TERM -- "-$pid" 2> /dev/null || kill -TERM "$pid" 2> /dev/null || true
    done
    if ((running)); then sleep 0.3; fi
    for pid in "${task_pids[@]}"; do
        [[ -n "$pid" ]] || continue
        kill -KILL -- "-$pid" 2> /dev/null || true
        wait "$pid" 2> /dev/null || true
    done
    rm -rf "$task_dir"
    trap - INT TERM HUP
}

run_tasks() {
    local title=$1 total=${#task_ids[@]} i started=$SECONDS running=0 result=0
    local done_count=0 failed=0 skipped=0 live=0 drawn=0 frame=0 task_dir checkpoint=""
    local rows cols resized=0 interactive_display=0 DOTFILES_CHECKPOINT=""
    local fail_fast=${2:-1} launched
    local tools_dir=${TOOLS:-${WORKS:-$HOME/works}/tools}
    export PATH="$PATH:$HOME/.local/bin:${BIN:-${WORKS:-$HOME/works}/bin}:${PIXI_HOME:-$tools_dir/pixi}/bin:$HOME/.pixi/bin:${CARGO_HOME:-$tools_dir/rust/cargo}/bin:$HOME/.cargo/bin"
    if [[ "$OS" == Mac ]]; then export PATH="$PATH:/opt/homebrew/bin"; fi
    if [[ -z "$JOBS" ]]; then
        JOBS=$(detect_nproc 2> /dev/null || echo 1)
        [[ "$JOBS" =~ ^[1-9][0-9]*$ ]] || JOBS=1
        if ((JOBS > 4)); then JOBS=4; fi
    fi
    if [[ "$total" == 0 ]]; then
        print_info "nothing to do"
        return 0
    fi
    task_dir=$(mktemp -d "${TMPDIR:-/tmp}/dotfiles.XXXXXXXX")
    trap task_cleanup EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
    trap 'exit 129' HUP
    progress_init
    prepare_resume
    for i in "${!task_ids[@]}"; do
        if [[ "${task_modes[i]}" == failed ]]; then
            task_starts[i]=$SECONDS
            task_finish "$i" "${task_args[task_offsets[i]]}"
            continue
        elif [[ "${task_modes[i]}" == skip ]]; then
            task_labels[i]+=" (Mac only)"
        elif resume_task "$i"; then
            task_modes[i]=skip
            task_labels[i]+=" (resumed)"
        fi
        if [[ "${task_modes[i]}" == skip ]]; then
            task_states[i]=SKIP
            skipped=$((skipped + 1))
            open_tasks=${open_tasks/" ${task_ids[i]} "/ }
            progress_event "$i"
        fi
    done
    while :; do
        task_collect
        if ((done_count + failed + skipped == total)); then break; fi
        launched=0
        for i in "${!task_ids[@]}"; do
            if ((running >= JOBS || (fail_fast && result))); then break; fi
            [[ "${task_states[i]}" == WAIT ]] || continue
            task_ready "$i" || continue
            if [[ "${task_modes[i]}" == terminal && "$running" -gt 0 ]]; then continue; fi
            task_launch "$i"
            launched=1
        done
        if ((running)); then
            progress_draw
            sleep 0.1
        elif ((fail_fast && result)); then
            break
        elif ((! launched)); then
            print_error "unresolved task dependencies"
            if ((result == 0)); then result=1; fi
            break
        fi
    done
    progress_clear
    progress_summary
    if [[ "$result" == 0 ]]; then clear_resume; fi
    task_cleanup
    return "$result"
}
