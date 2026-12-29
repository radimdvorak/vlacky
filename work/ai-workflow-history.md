# AI workflow history (optional reading)

Here live the stories from which the rules in [work/ai-workflow.md](ai-workflow.md) and [AGENTS.md](../AGENTS.md) arose. The file is **not loaded automatically** and nothing in it is binding — only the normative sentences in the required documents are binding. New experience belongs here (as history with a date and limitations) and its practical conclusion is worked into an existing rule; see “Maintaining instructions” in `work/ai-workflow.md` §4.

## Relay model update and 4-way worker comparison (2026-12-29)

Relay `list_agents` updated Claude Code (`claude`) to `opus` (Opus 5.6) and `sonnet` (Sonnet 5.6), while Antigravity (`antigravity`) still exposes `claude-opus-5-5` and `claude-sonnet-5-5` and now reports `usage_limits` (`gemini-5h`/`gemini-weekly`, `3p-5h`/`3p-weekly`); OpenCode Go expired on 2026-12-17. By user decision, `Claude Opus 5.6 Low` was added as an experimental worker for small/medium implementation and the ongoing worker comparison in [model-task-stats.md](model-task-stats.md) expanded to four configurations (Sonnet 5.6 High, Ember 1.1 Max, Opus 5.6 Low, Gemini Helium High; 3–5 comparable production tasks each, no duplicate runs, default lineup unchanged pending recommendation).

## Gemini Helium availability (2026-12-18)

Relay `list_agents` listed Gemini Helium under `antigravity` as `gemini-helium`, with `low`, `medium`, `high` and `xhigh`. Quality and quota efficiency remain untested.

## “kolotoč” lead benchmark (12.–13. 12. 2026, history)

One task with one run per model compared Sol Medium, Neon Medium and Sonnet as leads; details and results are in [ai-leader-benchmark.md](ai-leader-benchmark.md). The benchmark itself declares itself inconclusive (one run proves nothing) and its ranking is not taken as a universal conclusion for other tasks.

Two outdated sentences came from it, “Sol Medium is the default lead / default for ordinary coordination”, which contradicted the user's later decision (default lead Gemini 4 Neon Medium, worker Muse Ember 1.1 Max, primary independent reviewer GPT-6.2 Sol Medium). Both sentences were removed in Maintenance VIII-B; from the benchmark only the historical experience remains that one task gives at most a hint, and the choice is governed by difficulty, availability and quotas.

## Stale local base of threads (VIII-A, 2026-12, history)

During Maintenance VIII-A the local `main` was 73 commits behind `origin/main` and Relay creates a worktree from the local HEAD, so worker threads started from a stale base and the overview of changes was misleading. Hence the binding base revision rule in `work/ai-workflow.md` §3.7 (verify `origin/main`, SHA explicitly in the brief, verify the actual `HEAD`).

## Experiences from Astronomical Sky II (2026-12, history)

- Muse Ember Max proved itself in independent implementation tasks, including several parallel threads with separate files.
- On pixel matching, a worker without a measurable tolerance gets stuck in a loop — hence the rule about measurable acceptance criteria in `work/ai-workflow.md` §3.8.
- The worker repeatedly ended a turn with a promise (“Full will finish, then I commit”) and completed the work only in the next turn — hence the completion condition (commit + finished tests) and the lead verifying the actual state (`git status`/`git log`, `results.json`, commit time against result time).
- The escalation wording at the time was “after three unsuccessful attempts, change the approach or escalate”. In Maintenance VIII-B it was unified with the stricter wording from Sky IV into one sentence (two targeted fix iterations); the three-attempt version no longer applies.
- Timeouts in `Full` with multiple workers were not evidence of a regression; only sequential A/B (`-Jobs 1`) decided.
- Capture with rendering in `--headless` renders nothing and the process hangs.
- Performance regressions that tests do not catch (a regular spike when the date shifts, creating textures at runtime) were revealed only by measurement on the A7 spread over time with A/B against the previous version.
- When targeted review repeatedly found edge cases of the same fix (deferred publishing of a date, temporary window state), it was cheaper to simplify the approach and remove the state than to keep patching it.
- When a thread crashed (provider errors), the lead took over the uncommitted diff after their own check; marked the commit as completed by the lead and ran Full at integration.
- Repeated targeted review rounds on the diff since the last revision also caught an error in a rule proposed by the lead — hence the repeated review after serious fixes.

## Experiences from Astronomical Sky IV (2026-12, history)

- Ember Max reliably handled data, licences, the gallery, measurements on A7 and G73 and routine integration and remained the main worker model.
- In the Stage IV telescope, Ember left six P1 findings in orientation and rendering (flipped planets, mirrored moons, ring clipping). Opus High fixed them in one round including behavior tests. Hence early escalation of complex geometry and math to a more capable model and the limit of two targeted fix iterations in `work/ai-workflow.md` §3.8.
- In visual tuning, wandering was prevented by renders as you go, viewed by the lead during work, and short instructions with an iteration limit (for example “at most 2–3 attempts, then record the risk”).
- Verification review after performance changes mainly found races in asynchronous loading: cancelled selection, leaving a mode, switching the renderer.

## Subscription states and quotas (December 2026, history)

State as of December 2026: ChatGPT Plus, Google AI Pro and Muse Code High Usage active, Claude Pro optional. OpenCode Go had automatic renewal cancelled; the rule is conditional — after the subscription ends (planned end **17. 12. 2026**) skip DeepSeek via OpenCode Go automatically, unless it is available in another permitted subscription. Always verify the current state via `list_agents` and `usage_limits` (`work/ai-workflow.md` §3.3), not from this historical record.

The detailed fallback table in December 2026 applied as follows (the normative core — three principles — is now in `work/ai-workflow.md` §3.6): an unknown Antigravity quota was labelled unknown, not zero or full; an exhausted short window took the group out until reset even with free weekly capacity; on a limit error the attempt was ended and the rest of the task handed to an agent with capacity along with verified findings; Extra Usage, paid credits, account change and paid API only with the user's explicit consent; after OpenCode Go ended, DeepSeek was skipped automatically; the substitute reviewer when Sol was unavailable was Neon High, Sonnet or Opus according to risk, ideally a different family than the implementer.

Antigravity quota details (December 2026): third-party models (`claude-sonnet-5-5`, `claude-opus-5-5`) had their own quota in Google AI Pro (5h + weekly), separate from both Gemini and direct Claude Pro, and were used deliberately as an alternative independent review or a narrow escalation, not for routine implementation. The Antigravity quota was not determined with unofficial scripts; the user could supply the figure, and for a snapshot the capture time and whether it shows used or remaining quota were taken into account. The binding core (an unknown quota is neither zero nor unlimited, ban on unofficial determination) remains in `work/ai-workflow.md` §3.5–§3.6. The procedure for preparing a frame at phone/tablet resolution on a PC lives in [docs/dev/android-perf.md](../docs/dev/android-perf.md), not here.
