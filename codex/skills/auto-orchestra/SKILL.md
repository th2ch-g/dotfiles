---
name: auto-orchestra
description: >-
  Ask the user to select a subagent model, delegate the task, and pause at
  95% of the five-hour or weekly quota until reset. Use for $auto-orchestra
  or an explicit request for quota-aware delegation.
---

# Auto Orchestra

## Choose the model first

For every new task, first ask “Which model should the subagents use?” in the
user's language. Get the available choices from `list_agent_models` or the
host's subagent model list. Use the available single-choice question tool
(`request_user_input_async` or `request_user_input`). Otherwise ask in chat
with a numbered list. If no list is available, ask for a model name.

Include any model the user already suggested if supported. Wait for an
explicit answer before inspecting the workspace, checking usage or starting
work. A default, timeout or dismissal is never a choice.

## Delegate and monitor

- Check usage before dispatch, on every result and periodically during long
  runs. Use bounded waits and smaller batches as either limit approaches 95%.
- Use current account usage if exposed. Otherwise run [usage.sh](usage.sh)
  from this skill's directory. It reads only the active thread's recent
  quota events. Match the applicable limit ID and `window_minutes` (300 for
  five hours, 10080 for a week). Either window can appear first.
- Use `used_percent` and epoch-second `resets_at`. Convert remaining quota to
  usage if needed. Check `observed_at` for freshness. If stale, missing or
  ambiguous, refresh via `account/rateLimits/read` when available.
  Monitor the windows the plan reports. Never infer zero from missing data.
  If no reliable reading is available, pause and explain the gap.
- Assign the actual work to one or more `spawn_agent` workers. Set `model`
  to the chosen ID for every spawn and use `fork_turns="none"` when required
  for an override. Supply the task, constraints, scope and stop conditions.
  Tell workers to stop and report any 95% reading immediately. Only the
  coordinator asks questions and manages resumption. If the model is
  unavailable, ask for a replacement.
- Run as many independent workers as useful within host limits. Keep write
  scopes disjoint. Make routine decisions, integrate and verify results.
  Ask only for indispensable user decisions or required authorization.

## Pause and resume

1. At **95% used or higher** in either window, stop dispatch immediately.
   Interrupt this task's active workers and pause its background jobs safely.
   Record the task, chosen model, completed work, in-flight changes, next
   steps and blocking reset times in the conversation.
2. Wait until the **latest reset of the blocking windows**. Use `clock.sleep`
   in supported intervals or a timed wait that returns control to this
   thread. Recompute the remaining time after early wakes. If the reset time
   is missing, refresh usage. If automatic wake-up is unavailable, leave a
   checkpoint and state that manual continuation is needed.
3. On wake, check fresh usage again. Confirm every blocking window reset and
   all applicable windows are below 95%. Repeat the wait if still blocked.
   Check for cancellation and reconcile partial changes before restarting
   unfinished work with the same model, without asking again.
