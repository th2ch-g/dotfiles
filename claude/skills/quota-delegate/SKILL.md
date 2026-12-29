---
name: quota-delegate
description: >-
  Ask the user to select a subagent model, delegate the task, and pause at
  95% of the five-hour or weekly quota until reset. Use for /quota-delegate
  or an explicit request for quota-aware delegation.
---

# Quota Delegate

## Choose the model first

For every new task, first ask “Which model should the subagents use?” in the
user's language. Use `AskUserQuestion` with single selection and the model
aliases supported by the current `Agent` tool. If unavailable, ask in chat
with a numbered list. If no list is available, ask for a model name.

Include any model the user already suggested if supported. Wait for an
explicit answer before inspecting the workspace, checking usage or starting
work. A default, timeout or dismissal is never a choice.

## Delegate and monitor

- Check usage before dispatch, on every result and periodically during long
  runs. Use bounded waits and smaller batches as either limit approaches 95%.
- After selection, enable this session's usage snapshot by running the
  following command once. The dotfiles status line writes `usage.json` in
  this directory on its next update.

  ```bash
  mkdir -p -m 700 "${XDG_CACHE_HOME:-$HOME/.cache}/quota-delegate/${CLAUDE_SESSION_ID}"
  ```

- Read that file at each check. Under `limits`, use `five_hour` and
  `seven_day`, each with `used_percentage` and epoch-second `resets_at`.
  Check `observed_at` for freshness. If stale or absent, wait for an update
  or use live plan usage if available. Monitor the windows the plan reports.
  Never infer zero from missing data. If no reliable reading is available,
  pause and explain the gap.
- Assign the actual work to one or more background `Agent` workers. Set
  `model` to the chosen alias every time. Supply the task, constraints,
  scope and stop conditions. Tell workers to stop and report any 95%
  reading immediately. Only the coordinator asks questions and schedules
  resumption. If the model is unavailable, ask for a replacement.
- Run as many independent workers as useful within host limits. Keep write
  scopes disjoint. Make routine decisions, integrate and verify results.
  Ask only for indispensable user decisions or required authorization.

## Pause and resume

1. At **95% used or higher** in either window, stop dispatch immediately.
   Use `TaskStop` on this task's active workers and pause its background jobs
   safely. Record the task, chosen model, completed work, in-flight changes,
   next steps and blocking reset times in the conversation. If a reset time
   is missing, refresh usage before scheduling.
2. For the **latest reset of the blocking windows**, use `CronCreate` with
   `recurring: false` for the first local minute after reset, avoiding
   minutes 00 and 30 to prevent early firing. Tell the wake-up prompt to
   recheck usage and continue this checkpoint with the selected model.
   Verify the scheduled time, tell the user to keep the session open and
   yield. If scheduling is unavailable, use a supported timed wait. If
   neither works, state that manual continuation is needed.
3. On wake, check fresh usage again. Confirm every blocking window reset and
   all applicable windows are below 95%. Repeat the wait if still blocked.
   Check for cancellation and reconcile partial changes before restarting
   unfinished work with the same model, without asking again.
4. On completion or cancellation, remove this session's `usage.json` and
   its empty session directory. Cancel any outstanding wake-up for this task.
