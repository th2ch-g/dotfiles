# shellcheck disable=SC2154
# The scheduler owns the task arrays and counters.
progress_size() {
    local size
    size=$(stty size <&2 2> /dev/null) || size=""
    read -r rows cols <<< "$size"
    [[ "${rows:-0}" -gt 0 ]] || rows=${LINES:-24}
    [[ "${cols:-0}" -gt 0 ]] || cols=${COLUMNS:-80}
    ((cols > 100)) && cols=100
    live=0
    if ((cols >= 54 && rows >= 8)); then live=1; fi
}

progress_init() {
    if [[ -t 1 && -t 2 && -z "${NO_COLOR:-}" && "${TERM:-dumb}" != dumb ]]; then
        interactive_display=1
        progress_size
        trap 'resized=1' WINCH
    fi
    print_section "DOTFILES  /  $title  ·  $total tasks  ·  $JOBS jobs"
}

progress_clear() {
    if ((drawn)); then
        printf '\033[%dA\r\033[J' "$drawn"
        drawn=0
    fi
}

progress_style() {
    case "$1" in
        RUN)
            local spin=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)
            icon=${spin[frame % 10]} color=96
            ;;
        DONE) icon=✔ color=92 ;;
        WARN) icon=⚠ color=93 ;;
        FAIL) icon=✖ color=91 ;;
        SKIP) icon=↷ color=93 ;;
        WAIT) icon=· color=90 ;;
    esac
}

progress_event() {
    local i=$1 state=${task_states[$1]} icon color elapsed=""
    if [[ -n "${task_times[i]}" ]]; then elapsed="  ${task_times[i]}s"; fi
    if ((live)); then
        progress_style "$state"
        printf '\033[1;%sm%s %-5s\033[0m \033[1m%s\033[0m\033[90m%s\033[0m\n' \
            "$color" "$icon" "$state" "${task_labels[i]}" "$elapsed"
    else
        printf '[%s] %s%s\n' "$state" "${task_labels[i]}" "$elapsed"
    fi
}

progress_draw() {
    local i state icon color elapsed bar filled empty line output label
    local finished=$((done_count + failed + skipped)) shown=0
    frame=$((frame + 1))
    if ((resized || (interactive_display && frame % 3 == 0))); then
        progress_clear
        progress_size
        resized=0
    fi
    ((live)) || return 0
    bar=$((cols - 30))
    printf -v filled '%*s' "$((bar * finished / total))" ''
    printf -v empty '%*s' "$((bar - ${#filled}))" ''
    printf -v output '\033[1;95m╭─ ◆ DOTFILES  /  %-12.12s\033[0m \033[96m%3d jobs  %02d:%02d\033[0m\n' \
        "$title" "$JOBS" "$(((SECONDS - started) / 60))" "$(((SECONDS - started) % 60))"
    printf -v line '│  \033[96m%s\033[90m%s\033[0m  %3d%%  %d/%d\n' \
        "${filled// /█}" "${empty// /░}" "$((100 * finished / total))" "$finished" "$total"
    output+=$line
    for state in RUN WAIT; do
        progress_style "$state"
        for i in "${!task_ids[@]}"; do
            [[ "${task_states[i]}" == "$state" ]] || continue
            if ((shown >= rows - 5 || shown >= JOBS + 2)); then break 2; fi
            elapsed=""
            if [[ "$state" == RUN ]]; then elapsed="$((SECONDS - task_starts[i]))s"; fi
            label=${task_labels[i]}
            printf -v line '│  \033[1;%sm%s %-5s\033[0m %-*.*s %6s\n' \
                "$color" "$icon" "$state" "$((cols - 22))" "$((cols - 22))" "$label" "$elapsed"
            output+=$line
            shown=$((shown + 1))
        done
    done
    printf -v line '╰─ \033[92m%d done\033[0m  \033[96m%d run\033[0m  %d wait  \033[91m%d fail\033[0m  \033[93m%d skip\033[0m\n' \
        "$done_count" "$running" "$((total - finished - running))" "$failed" "$skipped"
    progress_clear
    printf '%s%s' "$output" "$line"
    drawn=$((shown + 3))
}

progress_summary() {
    local i
    if ((live && ! result)); then
        progress_draw
        drawn=0
    fi
    if ((result)); then
        for i in "${!task_ids[@]}"; do
            case "${task_states[i]}" in
                FAIL) print_error "failed: ${task_labels[i]}" ;;
                WAIT)
                    print_warn "not started: ${task_labels[i]}"
                    skipped=$((skipped + 1))
                    ;;
            esac
        done
    fi
    print_section "$done_count done  ·  $failed failed  ·  $skipped skipped  ·  $((SECONDS - started))s"
}
