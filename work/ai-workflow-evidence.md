# AI workflow evidence

## Maintenance VII – consumption of the Sol lead

Read after the final measurement on 12. 12. 2026 at the approved revision `0aa472b`. The token source is the local `token_count` of the `gpt-6.2-sol` lead thread. The breakdown by stage is in the [Maintenance VII final handoff](maintenance-vii-summary.md#spotřeba-solu).

| Metric | Measured value |
|---|---:|
| Input outside cache | 835,010 tokens |
| Input from cache | 145.65 million tokens |
| Total output | 239,960 tokens |
| Reasoning included in output | 84,295 tokens |
| Weekly usage of the Codex account | 29 → 33 → 37% |

Relay showed 29% at the start of VII-D, 33% at the start of the final verification and 37% after its measurement. The figure is for the shared Codex account (Sol and Terra). **The change in weekly quota cannot be attributed to this thread alone.** Cumulative tokens of the local thread and percentages of the unified quota are two separate metrics.

## Character Art VI – agent consumption during the final integration

12. 12. 2026, from the assignment “final integration before 0.36.0” to the A7 resolution handoff. Earlier
VI stages (implementation, measurement and scaling) are not in the numbers.

| Agent and role | Tokens | Quota at start → at end |
|---|---|---|
| Claude Sonnet 5.5, lead (137+ requests) | input from cache 31.2M, cache write 0.88M, output 124K | Claude weekly 79 → 84% |
| Muse Ember 1.1 Max, worker | not determined | Muse weekly 20 → 28% |
| Claude Sonnet 5.5 via Antigravity, review of the production diff | not determined | Claude and GPT weekly 9 → 36% |
| Codex Sol 6.2 Medium, targeted review | input 643K (of which 569K from cache), output 3.9K (reasoning 0.7K) | Codex weekly 39 → 40% |

Limits of the data:

- The percentages belong to **whole accounts**, not to this task. The Codex quota is shared by Sol, Terra and other
  models and threads; the Claude quota by the lead and anything else on the account; the quota of third-party
  models in Antigravity by all their threads. The difference cannot be attributed to one agent.
- Relay reports whole percentages and short windows reset in the meantime, so I compare only
  weekly windows.
- The lead's tokens are from the local thread record at the time of reading (the conclusion is missing from them),
  Sol's tokens from the local record of its thread. These are not billing data.
- The Gemini weekly quota was 100% outside this task; Gemini was not used here.
- Paid usage was not turned on.

Notes on the run: Muse twice ended with a content filter error (only a new thread helped) and
two of its claims about the look on the G73 did not hold up under the lead's verification. The lead implemented a small
resolution change themselves (the exception in `ai-workflow.md`), so a different model reviewed it.

## Lead agent benchmark (plan, after release 0.36.0)

Recorded 12. 12. 2026. This is only a plan: the benchmark is not run and the rules in [ai-workflow.md](ai-workflow.md) do not change.

### Compared lead configurations

- Codex Sol 6.2 Medium.
- Claude Sonnet 5.5 High.
- Gemini 4 Neon Medium via Antigravity.

Sonnet via Antigravity is not automatically considered the same configuration as Sonnet in Claude Code.

### Identical conditions

- The same worker subagent Muse Ember 1.1 Max.
- Identical brief and base commit.
- A separate clean thread and worktree for each run.
- Runs go one after another, never in parallel.
- The same acceptance tests and an independent review of the result.
- The first benchmark is done with existing Relay features. An Agent Benchmark feature directly in Relay will be considered later.

### Scoring

| Metric | Weight |
|---|---:|
| Correctness and quality of the result | 35% |
| Delegation efficiency | 20% |
| Token and quota consumption | 20% |
| Total solution time | 15% |
| Autonomy and adherence to the brief | 10% |

### What is recorded for each run

- Consumption separately for the lead, worker and reviewer: tokens including cache and reasoning, and number of requests.
- Number of delegations and fix rounds and severity of findings.
- Use of short-term and weekly quotas before and after the run.
- Differences in provider billing and quota sharing between threads. A change in a shared quota cannot simply be attributed to one thread.

### Tasks and procedure

- **A.** A smaller game feature.
- **B.** A fix of a more complex bug.
- **C.** Performance optimization.

First only benchmark A will be run; B and C will be decided based on its results. If the Claude subscription were to end earlier, we will consider the first benchmark before it expires.

### Initial assumption on role division

The preferred candidate for ordinary leading is Neon Medium, because Google AI Pro is prepaid for a year. Sol Medium is an alternative and Sol High remains for demanding diagnostics.

### To add before launch

- The exact brief of task A and its acceptance tests.
- The independent reviewer model, the same for all runs.
- A scoring scale for the individual metrics, set in advance.

## Maintenance VIII-D – DeepSeek V4.1 Flash 1214 as a worker (experiment)

Task: Testing Productivity (check manifest, provenance, splitting the `view` monolith into six suites, `Astronomy`/`Performance` profiles, LPT, measurements, timeouts); 2026-12-15, 1 thread, 6 assignments. **A single stage is not an A/B benchmark** – the default strategy does not change; the comparison with Muse Ember 1.1 Max (C0, a different task) is not controlled.

| Criterion | Finding |
|---|---|
| Model and reasoning | Relay `list_agents`: `opencode-go/deepseek-v4.1-flash`, name “DeepSeek V4.1 Flash 1214”, efforts low/high/max; `max` used. **The “1214” version cannot be independently verified** – only the ID and name from Relay are verifiable; the provider does not expose the build. OpenCode Go subscription (not paid `opencode/…`/Zen); ends 17. 12. 2026 22:25 |
| Following instructions | Good: correct `HEAD`/branch (renamed to the requested one), opt-in manifest, no changes to `scripts/`, `.uid` files, anonymized data without personal paths, explicit listing of failures (targets Full −15–25% not met, stated honestly). Weaknesses: moving checks removed two functional conditions from Full (caught only by review), remaining dynamic labels |
| Autonomy | High for the manifest and tool design (phase 1 without intervention); handled the exploration, suite boundaries based on measured times, the measurement script and verification steps on its own |
| Premature terminations | **3×:** (a) a turn ended with a broken tool call (DSML tags in the text) with no result, (b) a turn ended with an empty message without a commit or tests, (c) a fix round ended with a promise “final verification is running in the background”, results arrived only later in a separate message. (a)–(b) required an instruction from the lead (2 interventions) |
| Number of lead interventions | 2 instructions due to terminations + 1 fix round after review (findings), + phase assignments; the lead did not fix code |
| Working time | Phase 1 ~2 h, phase 2 ~2.5 h incl. terminations, phase 3 ~2 h (83 min measurement alone), review fixes ~1.5 h; total ~6.5 h wall, most of it waiting for tests on a slow PC |
| Tokens and quota | Tokens unavailable (Relay). OpenCode Go after the stage: session 1%, week 3%, month 83% (initial value not measured, the month ends with the subscription) |
| Quality per Sol review | 2 rounds. Round 1: 3 important (functional conditions moved out of Full; process tree termination and timeout; provenance from another directory/`DiffHash`) + 2 minor. Round 2: 2 important (edge cases of terminating descendants; the composed manifest to be described as an inventory) + 2 minor. No critical finding; manifest and measurement methodology marked as credible, label coverage independently verified; key weakness = missing check of the content of moved conditions |
| Lead load | Low–medium: waiting, checking the diff against the revision, 2 instructions after terminations, review and processing findings |

Practical conclusion (preliminary, one task): suitable for well-scoped test/tooling work with long verification runs; in follow-up, watch for premature turn terminations (brief with an explicit “do not end without a commit and report” and a check after every turn) and content (not just count) coverage when moving tests. Do not change the default strategy.

## Maintenance VIII-E – DeepSeek, English communication and consumption (experiment)

2026-12-15/16. Lead Claude Sonnet 5.5 (Claude Code), worker DeepSeek V4.1 Flash 1214 `max` (OpenCode Go), second worker for part of the fixes Claude Sonnet 5.5 `medium` (Relay thread, at the user's suggestion), reviewer GPT-6.2 Sol `medium` (`readOnly`). **One stage, not A/B** – the default strategy Neon + Ember + Sol does not change.

### DeepSeek

- **Autonomy:** high. Delivered six parts (closing VIII-D, E1+E2, E3, E4, E5, E6) with commits and tests; the only question was justified (branch occupied by another worktree). **Premature turn terminations and promises: none** (three in VIII-D).
- **Lead interventions:** 1 answer to a question, 1 scope narrowing during a concurrency conflict; the lead did not fix code.
- **Quality of first delivery:** tests green, but review found real holes: paths to a false `PASS`/`verified` (draft verifier, provenance), standalone `character-variants-android.ps1` failed on an unloaded helper, and the tablet's serial number got into the documentation. The worker's own tests did not catch them.
- **VIII-D review and fixes:** 3 rounds (3×P2 + P3 → 2×P2 + P3 → no P1/P2).
- **VIII-E review and fixes:** 3 Sol rounds (2×P1, 8×P2, 2×P3 → 1×P1 and several P2 → 2×P2 + P3); the last three minor fixes were checked only by the lead.
- **Sonnet `medium`:** six findings in about 8 minutes; two had remaining gaps that the next round found (assigning jobs to a workflow run, a regular expression for model names) and one new P2 (`run_attempt`). Splitting by files went without conflicts.

### English communication between agents

Briefs, statuses, reports and review in English, the user and documents in Czech. No lost or misunderstood brief was observed; identifiers and Czech texts stayed in the original and workers continued to write documentation in Czech. Fix rounds arose from errors in code, not from misunderstanding. The effect on tokens and number of requests **cannot be determined from this stage**: there is no comparable Czech task with the same model.

**Hypothesis for VIII-F:** English briefs and reports will reduce coordination input and output tokens compared with Czech ones by ≥ 10% without increasing the number of fix rounds. **Experiment:** tasks T1 and T2 from the VIII-A protocol, same model, effort and base revision, both language variants of brief and report, at least 3 runs per variant in alternating order; measure with the `tools/agent-metrics/` collector (lead and worker separately), evaluate median and range, review blind to the variant.

**Note:** the planned A/B language benchmark was dropped by user decision (2026-12-16); English is the permanent standard.

### Consumption (local records, from 2026-12-15 20:00 UTC, state before the final documentation)

Assignment of sessions to roles is derived from the model and number of delegations. Metrics of different clients cannot be compared with each other or summed into a price.

| Role | Requests | Input without cache | Cache read | Cache write | Output | Reasoning | Tools |
|---|---:|---:|---:|---:|---:|---:|---:|
| DeepSeek, closing VIII-D | 159 | 620,214 | 58,888,576 | 1,796 | 105,068 | 172,217 | 248 |
| DeepSeek, VIII-E | 436 | 3,108,772 | 194,320,304 | 1,830 | 399,063 | 525,602 | 1,048 |
| Sol, 4 review threads | 79 | 430,077 | 8,099,824 | 0 | 35,870 | 8,222 | 73 |
| Claude, 3 sessions (lead, Sonnet worker, other) | 232 | 149,561 | 35,717,319 | 865,581 | 200,440 | partial | 222 |

Quotas (`usage_limits`, shared accounts): Codex week 72 → 76%, Claude week 38 → 41%, Muse 22 → 22% (not used). OpenCode Go week 3% and **month 83% unchanged throughout the stage**, so this figure apparently does not reflect ongoing consumption. No paid credits or Extra Usage were used.

## Maintenance VIII – consolidated agent effectiveness (VIII-A to VIII-F)

2026-12-16. Summary of actual observations across all Maintenance VIII stages (VIII-A, VIII-B, C0, VIII-D, VIII-E, VIII-B2, VIII-C, VIII-F). **These are heterogeneous production stages, not a controlled A/B benchmark**; cross-provider tokens are not directly comparable, and the default lineup in [ai-workflow.md](ai-workflow.md) is kept unchanged pending user approval.

### Model experience summary

- **Gemini 4 Neon (Medium/High, Antigravity):** reliable lead for complex coordination, architecture scoping (VIII-C) and final verification (VIII-F); low coordination friction and good quota headroom on Google AI Pro. Main limitation: local Antigravity blobs do not expose token/request metrics to `tools/agent-metrics/`.
- **Claude Sonnet 5.5 (Medium, Claude Code) & Haiku 5.5 (High, Claude Code):** Sonnet performed strongly as lead (VIII-B, C0, D, E, B2) and fast targeted worker (VIII-E review fixes ~8 min; VIII-B2 doc translation). Haiku 5.5 High handled parallel doc translation in VIII-B2 well with higher output/reasoning volume. Main constraint: Claude Code's 5h session window fills quickly during multi-worker bursts (92% at VIII-C start).
- **Muse Ember 1.1 Max (Muse Code):** dependable default worker with strong quota reserve (22% weekly) and full local telemetry (`session.jsonl`). Delivered C3 (2 min, 0 fix rounds) and C1 + production chain removal (9 min, 1 clean review fix round) cleanly. Earlier C0 run needed a reminder of "done = commit + tests"; explicit brief rules eliminated premature exits in VIII-C.
- **DeepSeek V4.1 Flash 1214 (OpenCode Go, `max`):** high autonomy on long tooling/test tasks (VIII-D, VIII-E), but required 2–3 review rounds for edge cases and had 3 premature turn terminations in VIII-D (0 in VIII-E). OpenCode Go subscription ends 2026-12-17; skip automatically thereafter per `ai-workflow.md` §1.
- **GPT-6.2 Sol Medium (Codex, `readOnly: true`):** consistently high-signal independent reviewer across every single stage (caught functional conditions leaving `Full` in VIII-D, false-PASS paths in VIII-E, rapid Back re-entry & cab-picker touch edge cases in VIII-C) at modest token/quota cost (~19–38 requests per 2-round review).

### Aggregate local telemetry (`tools/agent-metrics/agent_metrics.py --client all --repo vlacky --since 2026-12-15T00:00:00Z`)

Includes 2026-12-15 Stage IV finalization + Maintenance VIII-A through VIII-F (49 sessions total; snapshot taken before VIII-F final Sol review):

| Client | Sessions | Requests | Uncached input | Cache read | Cache write | Output | Reasoning | Tool calls | Delegations |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Antigravity | 3 | unavailable | unavailable | unavailable | unavailable | unavailable | unavailable | unavailable | unavailable |
| Claude Code | 16 | 1,177 | 151,381 | 207,144,692 | 4,847,162 | 1,546,427 | partial 462,136 (13/16) | 1,131 | 89 |
| Codex | 12 | 240 | 1,446,943 | 21,254,854 | 0 | 110,426 | 20,129 | 219 | 0 |
| Muse Code | 15 | 1,135 | 3,186,969 | 194,221,856 | 0 | 704,662 | 287,957 | 1,371 | 0 |
| OpenCode | 3 | 1,130 | 7,041,473 | 464,957,998 | 7,022 | 855,003 | 1,272,830 | 2,258 | 0 |

### Recommendations for future development (for user approval)

1. Keep the default lineup (`Gemini 4 Neon Medium/High` lead + `Muse Ember 1.1 Max` worker + `GPT-6.2 Sol Medium` read-only reviewer), using `Claude Sonnet 5.5 Medium` as alternative worker/lead when Claude Code's 5h session window has headroom.
2. Drop DeepSeek automatically once OpenCode Go expires (2026-12-17) unless a prepaid replacement is added.
3. Keep English as the permanent standard for agent communication and developer documentation.
