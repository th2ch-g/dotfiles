#!/usr/bin/env bash
#
# Claude Code custom statusLine. Reads the session JSON from stdin and prints a
# status of up to four lines hung off a left rail (╭─ ├─ ╰─):
#   line 1 (identity):  ◆ <model> v<cli-version> │ effort <lvl> │ style <name>
#                       │ ✻ think │ <account> │ ⌂ <host> [ssh]
#   line 2 (location):  ⎇ <branch> │ <repo> │ <cwd> │ «<session-name>»
#                       │ PR#<n> <state> │ +<add> -<rem>
#   line 3 (context):   ctx <gauge> <pct>% <used>k used / <free>k free │ out <n>k
#                       │ cache <create>k/<read>k │ compact ~<n>% │ ◷ <elapsed>
#                       │ $<cost>
#   line 4 (usage):     5h <gauge> <pct>% ↻<reset> │ 7d <gauge> <pct>% ↻<reset>
#                       │ <model> <gauge> <pct>% ↻<reset> │ msg <HH:MM> (<ago>)
#                       │ rsp <HH:MM> (<ago>)
# Schema: https://code.claude.com/docs/en/statusline
#
# Glyphs stay within box drawing / block / geometric shapes so they render
# without a Nerd Font (no Private Use Area icons, no wide emoji). Colors are
# 256-color, tuned for a dark (Iceberg-like) background.
#
# No `set -e` on purpose: Claude Code blanks the status line on any non-zero
# exit, so we degrade gracefully (missing fields just drop out, and trailing
# lines collapse when empty) instead of failing hard. Must stay bash 3.2
# compatible (macOS /bin/bash): no namerefs or case-modifying expansions.

input=$(cat)

c_rail=$'\033[38;5;240m'
c_track=$'\033[38;5;238m'
c_dim=$'\033[38;5;245m'
c_white=$'\033[38;5;255m'
c_blue=$'\033[38;5;110m'
c_cyan=$'\033[38;5;116m'
c_green=$'\033[38;5;150m'
c_yellow=$'\033[38;5;222m'
c_red=$'\033[38;5;210m'
c_purple=$'\033[38;5;183m'
bold=$'\033[1m'
pill_ssh=$'\033[1;38;5;235;48;5;222m'
reset=$'\033[0m'
sep="${c_rail} │ ${reset}"
nl=$'\n'

# Compact "6d3h" / "1h23m" / "45m" / "30s" from a second count; clamps to 0.
# Days are carried so 7-day reset windows don't render as a huge hour count.
fmt_dur() {
    local s=$1 d h m
    [[ "$s" =~ ^-?[0-9]+$ ]] || {
        printf '0s'
        return
    }
    [ "$s" -lt 0 ] && s=0
    d=$((s / 86400))
    h=$(((s % 86400) / 3600))
    m=$(((s % 3600) / 60))
    if [ "$d" -gt 0 ]; then
        printf '%dd%dh' "$d" "$h"
    elif [ "$h" -gt 0 ]; then
        printf '%dh%dm' "$h" "$m"
    elif [ "$m" -gt 0 ]; then
        printf '%dm' "$m"
    else
        printf '%ds' "$s"
    fi
}

# ISO 8601 UTC ("2026-07-10T05:12:34.567Z") -> "<epoch> <HH:MM local>".
# GNU date (Linux) and BSD date (macOS) need different invocations. Prints
# nothing when the timestamp cannot be parsed.
iso_local() {
    local ts=$1 ep hhmm
    ts=${ts%%.*}
    ts=${ts%Z}
    if date --version > /dev/null 2>&1; then
        ep=$(date -u -d "$ts" +%s 2> /dev/null)
        hhmm=$(date -d "@${ep}" '+%H:%M' 2> /dev/null)
    else
        ep=$(date -j -u -f '%Y-%m-%dT%H:%M:%S' "$ts" +%s 2> /dev/null)
        hhmm=$(date -r "$ep" '+%H:%M' 2> /dev/null)
    fi
    [ -n "$ep" ] && [ -n "$hhmm" ] && printf '%s %s' "$ep" "$hhmm"
}

# Append segment $2 to the line variable named $1, joined by the separator.
add() {
    local cur=${!1}
    printf -v "$1" '%s' "${cur:+${cur}${sep}}$2"
}

# Set lvl_c to green / yellow / red for a percentage (60% / 80% marks).
level_color() {
    local p=${1%.*}
    [[ "$p" =~ ^[0-9]+$ ]] || p=0
    if [ "$p" -ge 80 ]; then
        lvl_c=$c_red
    elif [ "$p" -ge 60 ]; then
        lvl_c=$c_yellow
    else
        lvl_c=$c_green
    fi
}

# Set gauge_s to a <width>-cell bar for a percentage. Filled cells are tinted
# by their own position (so the bar heats up as it fills) over a dim track;
# empty when the percentage is not numeric. Pure bash: it runs on every render.
gauge() {
    local p=${1%.*} w=$2 fill i
    gauge_s=""
    [[ "$p" =~ ^[0-9]+$ ]] || return 0
    [ "$p" -gt 100 ] && p=100
    fill=$(((p * w + 50) / 100))
    for ((i = 0; i < w; i++)); do
        if [ "$i" -lt "$fill" ]; then
            level_color $((i * 100 / w))
            gauge_s+="${lvl_c}━"
        else
            gauge_s+="${c_track}━"
        fi
    done
    gauge_s+=$reset
}

# Set limit_s to "<label> <gauge> <pct>% ↻<left>" for a usage limit; the pct
# takes color $4 when given, else its own level color. $3 is the reset epoch.
limit_s=""
limit_seg() {
    local label=$1 p=$2 rs=$3 pc=$4
    gauge "$p" 5
    if [ -z "$pc" ]; then
        level_color "$p"
        pc=$lvl_c
    fi
    limit_s="${c_dim}${label}${reset} ${gauge_s:+${gauge_s} }${pc}${p%.*}%${reset}"
    [[ "$rs" =~ ^[0-9]+$ ]] && limit_s+=" ${c_dim}↻$(fmt_dur $((rs - now)))${reset}"
}

# jq powers the rich status; without it (e.g. a minimal Linux host) fall back
# to directory + branch only, on a SINGLE line, so the bar never silently
# blanks.
if ! command -v jq > /dev/null 2>&1; then
    branch=$(git branch --show-current 2> /dev/null)
    printf '%s%s%s%s' "$c_blue" "${PWD/#"$HOME"/\~}" "$reset" "${branch:+ ${c_green}⎇ ${branch}${reset}}"
    exit 0
fi

# One jq pass, one field per line. A while-read loop preserves empty fields;
# `read -a` with a whitespace IFS would collapse an empty middle field (e.g. a
# missing cwd) and shift every later column. Keep this list and the index
# assignments below in lock-step.
fields=()
while IFS= read -r f; do
    fields+=("$f")
done < <(
    printf '%s' "$input" | jq -r \
        '.model.display_name // "?",
		 (.effort.level // ""),
		 (.output_style.name // ""),
		 (.thinking.enabled // false),
		 .workspace.current_dir // .cwd // "",
		 (.workspace.repo.owner // ""),
		 (.workspace.repo.name // ""),
		 (.session_name // ""),
		 (.context_window.used_percentage // ""),
		 (.context_window.total_input_tokens // ""),
		 (.context_window.total_output_tokens // ""),
		 (.context_window.context_window_size // ""),
		 (.pr.number // ""),
		 (.pr.review_state // ""),
		 (.cost.total_lines_added // ""),
		 (.cost.total_lines_removed // ""),
		 (.cost.total_cost_usd // ""),
		 (.cost.total_duration_ms // ""),
		 (.rate_limits.five_hour.used_percentage // ""),
		 (.rate_limits.five_hour.resets_at // ""),
		 (.rate_limits.seven_day.used_percentage // ""),
		 (.rate_limits.seven_day.resets_at // ""),
		 (.context_window.current_usage.cache_creation_input_tokens // ""),
		 (.context_window.current_usage.cache_read_input_tokens // ""),
		 (.transcript_path // ""),
		 (.version // ""),
		 (.session_id // ""),
		 (.rate_limits | {five_hour, seven_day} | tojson)'
)
model=${fields[0]}
effort=${fields[1]}
style=${fields[2]}
thinking=${fields[3]}
cwd=${fields[4]}
repo_owner=${fields[5]}
repo_name=${fields[6]}
session_name=${fields[7]}
used_pct=${fields[8]}
in_tok=${fields[9]}
out_tok=${fields[10]}
win_size=${fields[11]}
pr_num=${fields[12]}
pr_state=${fields[13]}
lines_add=${fields[14]}
lines_rem=${fields[15]}
cost=${fields[16]}
duration_ms=${fields[17]}
rl5=${fields[18]}
rl5_reset=${fields[19]}
rl7=${fields[20]}
rl7_reset=${fields[21]}
cache_create=${fields[22]}
cache_read=${fields[23]}
transcript=${fields[24]}
cli_version=${fields[25]}
session_id=${fields[26]}

[ -z "$cwd" ] && cwd=$PWD
# Full path, with $HOME abbreviated to ~ to keep it short.
disp_dir=${cwd/#"$HOME"/\~}
# Git branch is NOT in the JSON; query it from the session's directory.
branch=$(git -C "$cwd" branch --show-current 2> /dev/null)
# Account identity is NOT in the stdin JSON either; read it from ~/.claude.json
# (a small file, so a single keyed lookup is cheap). Prefer the email address,
# fall back to the displayName; empty if neither is present (e.g. API-key auth
# without an oauthAccount), in which case the segment simply drops out.
account=$(jq -r '.oauthAccount.emailAddress // .oauthAccount.displayName // empty' "$HOME/.claude.json" 2> /dev/null)
# Hostname is NOT in the JSON either; read the short name locally (works on
# both macOS and Linux). Empty on failure, in which case the segment drops out.
host=$(hostname -s 2> /dev/null)
now=$(date +%s)

quota_dir="${XDG_CACHE_HOME:-$HOME/.cache}/auto-orchestra/$session_id"
if [[ "$session_id" =~ ^[a-zA-Z0-9_-]+$ && -d "$quota_dir" ]]; then
    (
        snapshot=$(mktemp "$quota_dir/usage.XXXXXX") || exit
        trap 'rm -f "$snapshot"' EXIT
        printf '{"observed_at":%s,"limits":%s}\n' "$now" "${fields[27]}" > "$snapshot" &&
            mv -f "$snapshot" "$quota_dir/usage.json"
    ) 2> /dev/null
fi

# ---- Line 1: identity (model+version / effort / style / think / account / host)
# The CLI version rides next to the model as one segment ("Opus 5 v2.1.90") so
# it reads as an attribute of the running client rather than a separate column.
line1="${bold}${c_purple}◆ ${model}${reset}"
[ -n "$cli_version" ] && line1+=" ${c_dim}v${cli_version}${reset}"
[ -n "$effort" ] && add line1 "${c_dim}effort${reset} ${c_yellow}${effort}${reset}"
[ -n "$style" ] && add line1 "${c_dim}style${reset} ${c_purple}${style}${reset}"
[ "$thinking" = "true" ] && add line1 "${c_purple}✻ think${reset}"
[ -n "$account" ] && add line1 "${c_white}${account}${reset}"
# Host segment, tagged with an "ssh" pill when this session was launched over
# SSH. Detection relies on SSH_CONNECTION/SSH_TTY, which Claude Code inherits
# from the shell that started it; absent when claude runs locally.
host_seg="${host:+${c_cyan}⌂ ${host}${reset}}"
if [ -n "$SSH_CONNECTION" ] || [ -n "$SSH_TTY" ]; then
    host_seg="${host_seg:+${host_seg} }${pill_ssh} ssh ${reset}"
fi
[ -n "$host_seg" ] && add line1 "$host_seg"

# ---- Line 2: location (branch / repo / cwd / session / PR / diff) -----------
line2=""
[ -n "$branch" ] && add line2 "${c_green}⎇ ${branch}${reset}"
[ -n "$repo_owner" ] && [ -n "$repo_name" ] && add line2 "${bold}${c_blue}${repo_owner}/${repo_name}${reset}"
add line2 "${c_blue}${disp_dir}${reset}"
[ -n "$session_name" ] && add line2 "${c_purple}«${session_name}»${reset}"

# Open PR for the current branch, colored by review state.
if [ -n "$pr_num" ]; then
    case "$pr_state" in
        approved) pr_c=$c_green ;;
        changes_requested) pr_c=$c_red ;;
        pending) pr_c=$c_yellow ;;
        *) pr_c=$c_white ;;
    esac
    pr_seg="${pr_c}PR#${pr_num}${reset}"
    [ -n "$pr_state" ] && pr_seg+=" ${c_dim}${pr_state}${reset}"
    add line2 "$pr_seg"
fi

# Lines changed this session (added green / removed red); shown only when nonzero.
diff_seg=""
[[ "$lines_add" =~ ^[0-9]+$ ]] && [ "$lines_add" -gt 0 ] && diff_seg="${c_green}+${lines_add}${reset}"
[[ "$lines_rem" =~ ^[0-9]+$ ]] && [ "$lines_rem" -gt 0 ] && diff_seg="${diff_seg:+${diff_seg} }${c_red}-${lines_rem}${reset}"
[ -n "$diff_seg" ] && add line2 "$diff_seg"

# ---- Line 3: context (ctx / out / cache / compact / elapsed / cost) ---------
line3=""

# Context window: gauge, % used, then used vs free tokens.
if [ -n "$used_pct" ]; then
    pct=${used_pct%.*}
    [ -z "$pct" ] && pct=0
    level_color "$pct"
    gauge "$pct" 10
    ctx_seg="${c_dim}ctx${reset} ${gauge_s} ${bold}${lvl_c}${pct}%${reset}"
    # Guard arithmetic against non-numeric input before computing token counts.
    if [[ "$in_tok" =~ ^[0-9]+$ ]] && [[ "$win_size" =~ ^[0-9]+$ ]] && [ "$win_size" -gt 0 ]; then
        ctx_seg+=" ${c_white}$((in_tok / 1000))k${reset} ${c_dim}used /${reset}"
        ctx_seg+=" ${c_white}$(((win_size - in_tok) / 1000))k${reset} ${c_dim}free${reset}"
    fi
    add line3 "$ctx_seg"
    # Output tokens from the most recent response. Gate on >=1000 so sub-1k
    # counts don't render a misleading "out 0k".
    if [[ "$out_tok" =~ ^[0-9]+$ ]] && [ "$out_tok" -ge 1000 ]; then
        add line3 "${c_dim}out${reset} ${c_cyan}$((out_tok / 1000))k${reset}"
    fi
    # Cache breakdown (creation/read) from the last API call's current_usage;
    # absent before the first call and right after /compact (current_usage null).
    if [[ "$cache_create" =~ ^[0-9]+$ ]] && [[ "$cache_read" =~ ^[0-9]+$ ]] &&
        [ $((cache_create + cache_read)) -gt 0 ]; then
        add line3 "${c_dim}cache${reset} ${c_cyan}$((cache_create / 1000))k/$((cache_read / 1000))k${reset}"
    fi

    # Approx. headroom until auto-compact. The threshold is NOT in the JSON:
    # Claude Code auto-compacts around 95% of the window by default (reported
    # lower, ~84%, in practice). Override with CLAUDE_AUTOCOMPACT_PCT_OVERRIDE.
    compact_pct=${CLAUDE_AUTOCOMPACT_PCT_OVERRIDE:-95}
    [[ "$compact_pct" =~ ^[0-9]+$ ]] || compact_pct=95
    until_c=$((compact_pct - pct))
    [ "$until_c" -lt 0 ] && until_c=0
    if [ "$until_c" -le 10 ]; then
        cc=$c_red
    elif [ "$until_c" -le 25 ]; then
        cc=$c_yellow
    else
        cc=$c_green
    fi
    add line3 "${c_dim}compact${reset} ${cc}~${until_c}%${reset}"
fi

# Session wall-clock elapsed time.
if [[ "$duration_ms" =~ ^[0-9]+$ ]] && [ "$duration_ms" -gt 0 ]; then
    add line3 "${c_cyan}◷ $(fmt_dur $((duration_ms / 1000)))${reset}"
fi

# Session cost: shown only once it rounds to at least $0.01 (cuts noise).
if [ -n "$cost" ]; then
    cost_fmt=$(printf '%.2f' "$cost" 2> /dev/null)
    [ -n "$cost_fmt" ] && [ "$cost_fmt" != "0.00" ] && add line3 "${c_yellow}\$${cost_fmt}${reset}"
fi

# ---- Line 4: usage (limits / msg / rsp) -------------------------------------
line4=""

# Subscription usage limits with time-until-reset (Claude.ai Pro/Max only;
# absent on API-key auth). resets_at is Unix epoch seconds.
if [ -n "$rl5" ]; then
    limit_seg 5h "$rl5" "$rl5_reset"
    add line4 "$limit_s"
fi
if [ -n "$rl7" ]; then
    limit_seg 7d "$rl7" "$rl7_reset"
    add line4 "$limit_s"
fi

# Model-scoped weekly limits (e.g. the separate Fable/Opus weekly cap) are NOT
# in the stdin JSON; the CLI caches the full /usage payload in ~/.claude.json
# under cachedUsageUtilization. Show every weekly_scoped entry that names a
# model, its % colored by the payload's own severity. A cache older than 6h is
# skipped as stale (the CLI refreshes it while running). resets_at here is ISO
# 8601 with a +00:00 offset (not epoch like the stdin limits); jq normalizes
# the offset to Z and converts, emitting "" on failure so the segment just
# loses its countdown instead of breaking.
scoped=$(jq -r --argjson now "$now" '
    .cachedUsageUtilization
    | select(. != null and ($now - (.fetchedAtMs / 1000)) < 21600)
    | .utilization.limits[]?
    | select(.kind == "weekly_scoped" and .scope.model.display_name != null)
    | [(.scope.model.display_name | ascii_downcase),
       (.percent // "" | tostring),
       (.severity // ""),
       ((.resets_at // "" | sub("\\.[0-9]+"; "") | sub("\\+00:00$"; "Z")
         | fromdateiso8601?) // "" | tostring)]
    | @tsv' "$HOME/.claude.json" 2> /dev/null)
if [ -n "$scoped" ]; then
    while IFS=$'\t' read -r sc_name sc_pct sc_sev sc_reset; do
        { [ -z "$sc_name" ] || [ -z "$sc_pct" ]; } && continue
        case "$sc_sev" in
            normal | "") sc_c=$c_purple ;;
            warning) sc_c=$c_yellow ;;
            *) sc_c=$c_red ;;
        esac
        limit_seg "$sc_name" "$sc_pct" "$sc_reset" "$sc_c"
        add line4 "$limit_s"
    done <<< "$scoped"
fi

# Times of the last user-typed message (msg) and the last assistant reply
# (rsp). Not in the stdin JSON; scan the session transcript (JSONL, via
# .transcript_path) in one jq pass. Tool results are also recorded as type
# "user" but carry an array content, while typed messages carry a string, so
# filter on the content type (and skip meta records and sidechain/subagent
# traffic). Tail by bytes so huge transcripts stay cheap, and parse with
# fromjson? so the possibly partial first line is skipped instead of aborting
# the whole jq run.
if [ -n "$transcript" ] && [ -r "$transcript" ]; then
    ts_log=$(tail -c 4000000 "$transcript" 2> /dev/null | jq -Rr '
        fromjson?
        | select(.isMeta != true and .isSidechain != true)
        | select(.type == "assistant"
            or (.type == "user" and (.message.content | type) == "string"))
        | "\(.type)\t\(.timestamp // "")"' 2> /dev/null)
    msg_ts=$(printf '%s\n' "$ts_log" | awk -F'\t' '$1 == "user" && $2 != "" { t = $2 } END { print t }')
    rsp_ts=$(printf '%s\n' "$ts_log" | awk -F'\t' '$1 == "assistant" && $2 != "" { t = $2 } END { print t }')
    for pair in "msg:$msg_ts" "rsp:$rsp_ts"; do
        label=${pair%%:*}
        ts=${pair#*:}
        [ -z "$ts" ] && continue
        read -r ep hhmm <<< "$(iso_local "$ts")"
        [ -z "$hhmm" ] && continue
        add line4 "${c_dim}${label}${reset} ${c_white}${hhmm}${reset} ${c_dim}($(fmt_dur $((now - ep))))${reset}"
    done
fi

# Join the lines onto the rail. The context and usage lines are each kept only
# when they have content, so an early session (no metrics yet) stays a clean
# two-line status; the rail's corner glyphs follow the final line count.
lines=("$line1" "$line2")
[ -n "$line3" ] && lines+=("$line3")
[ -n "$line4" ] && lines+=("$line4")
last=$((${#lines[@]} - 1))
out=""
for i in "${!lines[@]}"; do
    if [ "$i" -eq 0 ]; then
        corner="╭─"
    elif [ "$i" -eq "$last" ]; then
        corner="╰─"
    else
        corner="├─"
    fi
    out+="${out:+${nl}}${c_rail}${corner}${reset} ${lines[$i]}"
done
printf '%s' "$out"
