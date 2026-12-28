# How long tasks take which model

Data: [model-task-stats.csv](model-task-stats.csv), one row per delegated task. The user asked for it on 2026-12-28, to choose models by measured numbers. The lead adds a row when a task starts and completes it when the result is accepted.

- **Unknown is `?`, never 0.** Empty means that the column does not apply.
- **`active_min`**: the sum of the rounds, each from the brief to the last answer, from the local session records. `wall_clock_seconds` of the collector also contains the waiting between rounds. `tablet_min` is the part spent measuring on a device; it is not the speed of the model.
- **Tokens**: `tools/agent-metrics/agent_metrics.py --client <client> --cwd <worktree>` ([guide](../docs/dev/agent-metrics.md)).
- **Limits**: used percent from Relay `usage_limits` before and after. They are rounded and shared by everything that runs on the account, so `ran_alongside` says what else ran.
- **Quality**: findings of the independent review, faults found by the lead, rounds. In a row of type `review` the P columns count what that review reported. Faults found after a release go into `note` later.
- **The lead has its own row** per release or larger topic (type `lead`), so that its share of the shared limit can be told from that of the workers.
- **Sonnet and Ember take turns** (agreed with the user on 2026-12-28): small, clearly described changes go to Claude Sonnet and Muse Ember alternately, both at effort `high`, until each has 3 to 5 comparable rows. No task is given twice just to compare. Capacity, risk and the rules of the workflow come first.
- Compare only tasks of a similar type and size, and draw no conclusion about a model from one task. Verified conclusions belong in [ai-workflow.md](ai-workflow.md).
- **The repository is public.** Do not write here: names, e-mails, account or subscription details, session or thread ids, device serials, local paths, times of day, quotes from prompts or logs.
