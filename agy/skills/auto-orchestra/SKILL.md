---
name: auto-orchestra
description: >-
  Asks the user to select a worker model, delegates work, and pauses at 95%
  of the five-hour or weekly quota until reset. Use for /auto-orchestra or
  an explicit request for quota-aware delegation.
---

# Auto Orchestra

## Choose the model first

For each new task, first ask “Which model should the subagents use?” in
the user's language. Offer the supported worker models from the model
picker or `agy models` as a single-choice question. Include any supported
model the user suggested. If needed, use a numbered list in chat or ask
for a model name when no list is available.

Wait for an explicit answer before inspecting the workspace, checking usage
or dispatching work. Never treat a default, timeout or dismissal as consent.

## Delegate and monitor

- Check `agy usage --json` before dispatch, after each result and periodically
  during long runs. Match `command.data.groups[]` to the selected worker
  model and the coordinator. Check each applicable group's `buckets[]` with
  `window` equal to `5h` or `weekly`. Monitor the windows the plan reports.
- A `remaining_fraction` of **0.05 or less** means at least 95% used.
  Use the bucket's `reset_time` for that window. If readings are missing,
  stale or ambiguous, refresh them or check live plan usage. Pause and
  explain if there is no reliable reading. Never infer zero usage.
- Delegate the actual work to Antigravity workers using the selected model
  for every worker, including any verifier. Use a swarm for independent
  parallel work. If the chosen model cannot be used, ask for a replacement.
- Give workers disjoint write scopes, constraints and stop conditions.
  Have them stop and report any quota threshold immediately. Use smaller
  batches and bounded waits near the limit. Only the coordinator asks
  questions and manages resumption. Make routine decisions, integrate and
  verify results. Ask only for essential decisions or required authorization.

## Pause and resume

1. When any applicable window reaches 95% used, stop dispatch immediately.
   Stop this task's workers and pause its background jobs safely. Record
   the task, chosen model, completed work, partial changes, next steps and
   blocking reset times in the conversation.
2. Use the `schedule` tool to set a one-time timer just after the latest
   blocking reset. Set `DurationSeconds` from the current time and include
   the recheck and resume instructions in `Prompt`. Verify the timer, tell
   the user to keep the session running and yield. If a blocking reset time
   is missing, refresh usage first. If the time or timer is unavailable,
   leave the checkpoint and explain that manual continuation is needed.
3. On wake, check for cancellation and refresh usage. Wait again until all
   blocking windows have reset and every applicable window is below 95%.
   Reconcile partial changes and explicitly resume or relaunch unfinished
   workers with the chosen model. Cancel any remaining timer for this task
   on completion or cancellation.
