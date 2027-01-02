# How long tasks take which model

Data: [model-task-stats.csv](model-task-stats.csv), one row per delegated task. The lead adds a row when a task starts and completes it when it ends, including abandoned or handed-over tasks.

## How to fill a row

- **Unknown is `?`, never 0.** Empty means the column does not apply; 0 means it was checked and none occurred. Numeric columns hold only a number, `?` or nothing; bounds and doubts go to `note`. No commas in values.
- **`size`**, set before work starts: `S` one small, clearly described change; `M` several files or an unclear cause; `L` a new feature or a change over several subsystems.
- **`rounds` and `active_min`**: a round lasts from a brief or follow-up to its final answer (`rounds` = number of worker iterations). `active_min` is the sum of rounds without waiting between them (`wall_clock_seconds` of the collector includes waiting). `tablet_min` is the part of `active_min` spent measuring on a device.
- **Tokens**: `tools/agent-metrics/agent_metrics.py --client <client> --cwd <worktree>` ([guide](../docs/dev/agent-metrics.md)), only for this task's sessions; `?` when a session mixes tasks or local token logs are unavailable (currently Antigravity).
- **Limits**: used percent from Relay `usage_limits` before and after (for Antigravity Gemini models use `gemini-5h`/`gemini-weekly`); `?` if the window reset in between or was unavailable. `ran_alongside` records concurrent work on the same account: `no`, `lead`, `workers`, `lead+workers`, `?`.
- **`limit_conditions`**: `normal`, `public-promo` (see below), `reset`, `changed` (provider changed limits), `?`.
- **`review_p1` to `review_p3`**: findings of the **first** independent review (primary reviewer per [ai-workflow.md](ai-workflow.md) §2.3: `GPT-6.2 Sol Medium`), each once; later rounds and rejected findings go to `note`. In a `review` row they count what that review reported.
- **`lead_findings`**: additional faults found by the lead. Post-release faults are appended to `note` later.
- **`outcome`**: final result — `accepted`, `partly accepted`, `handed over`, or `abandoned` (with release version in parentheses when released, e.g. `accepted (0.54.0)`).
- **Lead row** (type `lead`): one per release or larger topic for the lead's tokens and time; cannot split shared limits exactly.
- **`note`**: also records a new model/client version, fast mode, non-standard effort, or quota caveats.

## Promotions and changes of limits

Check the provider's own page when a task starts and after every surprising jump.

| Provider | From | To | What |
|---|---|---|---|
| Claude | 2026-12-21 | 2027-01-04 (01:00 CET) | usage counts half towards the five-hour and weekly limits ([official page](https://support.claude.com/en/articles/19096155-holiday-2026-usage-promotion)) |

## Active worker comparison

Expanded on 2026-12-29 from the earlier Sonnet High / Ember alternation to four worker configurations (seven since 2027-01-02) on comparable small and medium (`S`/`M`) implementation tasks:

| Configuration | Relay client / model | Effort | Role in comparison |
|---|---|---|---|
| Claude Sonnet 5.6 High | `claude` / `sonnet` | `high` | Baseline alternative worker |
| Claude Sonnet 5.6 Medium | `claude` / `sonnet` | `medium` | Experimental worker, added 2027-01-02 at the user's request |
| Claude Sonnet 5.6 Low | `claude` / `sonnet` | `low` | Experimental worker, added 2027-01-02 at the user's request |
| Muse Ember 1.1 Max | `muse` / `muse-ember-1.1` | `max` | Current default worker |
| Claude Opus 5.6 Low | `claude` / `opus` | `low` | Experimental worker (`S`/`M` implementation) |
| Gemini Helium Medium | `antigravity` / `gemini-helium` | `medium` | Experimental worker for routine small tasks, added 2027-01-02 |
| Gemini Helium High | `antigravity` / `gemini-helium` | `high` | Experimental Gemini worker |

- **Selection:** the lead continuously picks suitable comparable production tasks (`S`/`M` implementation) across these seven configurations to reach **3–5 comparable rows per configuration**. Never run duplicate implementations solely for benchmarking. Capacity, risk, and workflow rules ([ai-workflow.md](ai-workflow.md)) still come first.
- **Review consistency:** `GPT-6.2 Sol Medium` remains the primary independent reviewer across compared tasks.
- **Recommendation gate:** keep the default lineup unchanged ([ai-workflow.md](ai-workflow.md) §1). Once each configuration has 3–5 comparable rows, present a data-backed recommendation to the user; verified conclusions then move into `ai-workflow.md`.

## What may be concluded

- Compare only rows of a similar type and `size`, with the same effort and a similarly strict review. Report individual results and ranges, not a ranking of models.
- **Tokens and minutes** are comparable only within the **same client**. Claude, Codex and Muse count cached input and reasoning differently, and Antigravity local tokens are unavailable (`?`); across providers, focus on `active_min`, `rounds`, review findings, `outcome`, and each provider's own quota delta.
- **Percent of limits** is only a rough guide: comparable within one provider under identical `limit_conditions` and `ran_alongside = no`. Account for concurrent activity (`ran_alongside`) and promotions (`limit_conditions`); do not recompute or rescale rows from a promotion.
- Few findings may reflect an easy task or a mild review. Rows of type `review` and `lead` are not compared with workers.

## The repository is public

Allowed: coarse percentages of limits and promotions open to everybody. Never: names, e-mails, the subscription plan, private bonuses, times when limits reset, session or thread ids (not even hashed), raw output of the collector, device serials, local paths, times of day of the work, quotes from prompts or logs.
