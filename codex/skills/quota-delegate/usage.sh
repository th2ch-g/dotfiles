#!/usr/bin/env bash
set -eu

[[ ${CODEX_THREAD_ID:-} =~ ^[a-zA-Z0-9_-]+$ ]] || exit 1
for log in "${CODEX_HOME:-$HOME/.codex}"/sessions/????/??/??/rollout-*-"$CODEX_THREAD_ID".jsonl; do
    [[ -f "$log" ]] || continue
    tail -c 2097152 "$log" | jq -Rnec '
        last(inputs | fromjson?
            | select(.type == "event_msg" and .payload.type == "token_count")
            | .timestamp as $time | .payload.rate_limits | select(. != null)
            | {observed_at: $time, limit_id, windows: [
                .primary, .secondary | select(.window_minutes == 300 or .window_minutes == 10080)
                | {window_minutes, used_percent, resets_at}
            ]}) // error("No recent rate limits for this thread")
    '
    exit
done
exit 1
