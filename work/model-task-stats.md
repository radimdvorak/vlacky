# How long tasks take which model

Data: [model-task-stats.csv](model-task-stats.csv), one row per delegated task. The user asked for it on 2026-12-28, to choose models by measured numbers. The lead adds a row when a task starts and completes it when it ends, also when it was abandoned or handed to another model.

## How to fill a row

- **Unknown is `?`, never 0.** Empty means that the column does not apply; 0 means that it was looked at and there was none. Numeric columns hold only a number, `?` or nothing; bounds and doubts go to `note`. No commas in values.
- **`size`**, set before the work starts: `S` one small, clearly described change; `M` several files or an unclear cause; `L` a new feature or a change over several subsystems.
- **`rounds`** and **`active_min`**: a round lasts from a brief or follow-up to the final answer to it. `active_min` is the sum of the rounds, without the waiting between them (`wall_clock_seconds` of the collector contains it). `tablet_min` is the part of `active_min` spent measuring on a device.
- **Tokens**: `tools/agent-metrics/agent_metrics.py --client <client> --cwd <worktree>` ([guide](../docs/dev/agent-metrics.md)), only for the sessions of this task; `?` where a session mixes more tasks.
- **Limits**: used percent from Relay `usage_limits` before and after; `?` if the window was reset in between. `ran_alongside` says what else ran on the same account: `no`, `lead`, `workers`, `?`.
- **`limit_conditions`**: `normal`, `public-promo` (see below), `reset`, `changed` (the provider changed the limits), `?`.
- **`review_p1` to `review_p3`**: findings of the **first** independent review, each once; later rounds and rejected findings go to `note`. In a row of type `review` they count what that review reported.
- **`lead_findings`**: faults that the lead found on top. Faults found after a release go to `note` later.
- **The lead has its own row** (type `lead`) per release or larger topic. It describes the lead's tokens and time; it cannot split the shared limit exactly.
- `note` also names a new version of the model or client, fast mode, or an effort that differs from the agreed one.

## Promotions and changes of limits

Check the provider's own page when a task starts and after every surprising jump.

| Provider | From | To | What |
|---|---|---|---|
| Claude | 2026-12-21 | 2027-01-04 (01:00 CET) | usage counts half towards the five-hour and weekly limits ([official page](https://support.claude.com/en/articles/19096155-holiday-2026-usage-promotion)) |

## What may be concluded

- Compare only rows of a similar type and `size`, with the same effort and a similarly strict review. Report single results and ranges, not a ranking of models.
- **Tokens and minutes** describe rows of the **same client**. Claude, Codex and Muse count cached input and reasoning differently, so totals and tokens per minute say nothing across them.
- **Percent of limits** is only a rough guide: comparable within one provider, under the same `limit_conditions`, with `ran_alongside` = `no`. Do not recompute rows from a promotion.
- Few findings may also mean an easy task or a mild review. Rows of type `review` and `lead` are not compared with workers.
- **Sonnet and Ember take turns** (agreed with the user on 2026-12-28): small, clearly described changes go to Claude Sonnet and Muse Ember alternately, both at effort `high`, until each has 3 to 5 comparable rows. That is enough for a provisional choice, not for a general verdict. No task is given twice just to compare. Capacity, risk and the rules of the workflow come first.
- Verified conclusions belong in [ai-workflow.md](ai-workflow.md).

## The repository is public

Allowed: coarse percentages of limits and promotions open to everybody. Never: names, e-mails, the subscription plan, private bonuses, times when limits reset, session or thread ids (not even hashed), raw output of the collector, device serials, local paths, times of day of the work, quotes from prompts or logs.
