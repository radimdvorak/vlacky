# Rule preservation map (Maintenance VIII-B)

Every binding rule from the original `AGENTS.md` and `work/ai-workflow.md` has below a new binding location in a required document (`AGENTS.md`, `work/ai-workflow.md`) or in a topically required guide (`docs/dev/*.md`, loaded according to the table in `AGENTS.md`). **No rule ended up only in history** — [work/ai-workflow-history.md](ai-workflow-history.md) is optional and independent.

The original locations refer to revisions `6057a3e` and `1e397f7d`: both files are identical in both revisions (verified, `git diff` empty, sizes AGENTS.md 7,734 B, CLAUDE.md 524 B, ai-workflow.md 23,465 B), so one reference is enough. Roles: **L** = lead, **W** = worker, **B** = both, **R** = reviewer (receives the rules in the lead's brief). “Auto” = the client loads `AGENTS.md` (in Claude Code via the `CLAUDE.md` import) at startup; the lead must read `ai-workflow.md` in full before choosing a model, delegating and the first change to code, and the worker reads the required parts below before work.

| # | Original rule (1e397f7d) | New binding location | Role | When to load |
|---|---|---|---|---|
| R01 | Game direction: no points/losing/pressure, building+play at the same time, small steps, tablet | `AGENTS.md` “Game direction” | B | auto |
| R02 | Lead reads ai-workflow in full before choosing a model/delegating/1st change; worker the required parts incl. `message_lead` | `AGENTS.md` intro (list of parts); `work/ai-workflow.md` in full (L) / required parts (W) | L, W | before model choice / before work |
| R03 | Required topic guides by action | `AGENTS.md` “Required reading by task” | B | before the action |
| R04 | Communication 1–2 sentences, conclusion with `file:line`, no logs in chat | `AGENTS.md` “Communication and handoff” | B | auto |
| R05 | Worker's report; lead summarizes; do not conceal failures | `AGENTS.md` “Communication and handoff” | B | W before report, L on acceptance |
| R06 | **Always delegate:** shared simulation, architecture, saving/world format, complex algorithms/geometry | `AGENTS.md` “Delegation and isolation” (only source) | L | when delegating (auto) |
| R07 | Lead's exception: only if all conditions are met (cause verified, context, local, low risk, simple verification, overhead) | `work/ai-workflow.md` §2.1 | L | before own change |
| R08 | User's explicit consent: merge, version, tag, release, paid credits/Extra Usage, account change, paid API | `AGENTS.md` “Delegation and isolation”; `work/ai-workflow.md` §2.9, §3.6.3 | L | before the action |
| R09 | Larger change to looks/game rules: short plan + approval | `AGENTS.md` “Delegation and isolation”; `work/ai-workflow.md` §4 | L | before the change |
| R10 | Write only in own worktree, one writer per branch/worktree | `AGENTS.md` “Delegation and isolation”; `work/ai-workflow.md` §2.7, §3.7 “Isolation” | B | before writing (auto) |
| R11 | Documentation: README/PRIVACY/PLAN/CHANGELOG; ARCHITECTURE on a change of boundaries/`VERSION` | `AGENTS.md` “Documentation” | B | before changing code/documentation |
| R12 | CI `paths-ignore` only docs; no `[skip ci]`; production must pass verification; docs-only without game tests | `AGENTS.md` “Verification” | B | auto / before push |
| R13 | Profile of the affected area via `run.ps1`; when `Full`; no `Quick` before a needed `Full` | `AGENTS.md` “Verification”; profiles in `docs/dev/testing.md` | B | before testing |
| R14 | Do not repeat a successful run without change/failure/doubt; new checks only new behavior/regression into an existing suite | `AGENTS.md` “Verification” | B | before testing |
| R15 | Tests never `user://world.json`; regular suites `persistence_enabled = false` | `AGENTS.md` “Verification” | B | before testing |
| R16 | After adding `.gd`/asset `--headless --import`, check `git status`, commit `.uid`/`.import` | `AGENTS.md` “Verification”; `work/ai-workflow.md` §2.7 | W | before handoff |
| R17 | Look render with `model_lod_enabled = true`; LOD variants for vehicles | `AGENTS.md` “Verification”; `docs/dev/testing.md` | W | before render/test |
| R18 | `Simulation`/`Story` exploratory outside `Full`; non-zero ≠ success | `AGENTS.md` “Verification”; `docs/dev/testing.md` | B | before simulation |
| R19 | Engine: `-Godot`, `GODOT_CONSOLE`, PATH | `AGENTS.md` “Verification” | W | before a run |
| R20 | `-KeepInstalled` always; do not uninstall benchmark `cz.vlacky.hra.benchmark`; `-Device` with multiple devices | `AGENTS.md` “Measuring on tablet and phone”; `docs/dev/android-perf.md` | W | before measuring |
| R21 | Family Link notifications on; suppression unverified until confirmed on the tablet | `AGENTS.md` “Measuring on tablet and phone”; `docs/dev/android-perf.md` | W | before measuring |
| R22 | P95: A7 ≤ 40 ms, G73 and PC ≤ 33.3 ms; average/outliers separately; fixed step only diagnostic; start vehicles moving | `AGENTS.md` “Measuring on tablet and phone”; `docs/dev/android-perf.md` | W | when measuring |
| R23 | New object: 4 seasons 2D+3D, LOD, snow, plant colors, shared LOD paths, live state outside the signature | `AGENTS.md` “New objects”; checklist `docs/dev/release-and-hygiene.md` | W | before adding an object |
| R24 | Temp only `%TEMP%\vlacky-*`; delete only your own, keep < 30 min; `user://`/main never; worktree `remove`+`prune` | `AGENTS.md` “Cleanup and temp”; `docs/dev/release-and-hygiene.md` | B | before cleanup |
| R25 | `CHANGELOG.md` `[Nevydáno]` and `CHANGELOG.en.md` `[Unreleased]` for players, in the same change; release only on instruction, primarily Actions, limits 140/2000 | `AGENTS.md` “News and releases”; `docs/dev/release-and-hygiene.md` | L | before release |
| R26 | Model choice by task, availability and quota | `work/ai-workflow.md` §1 intro, §2.1 | L | when delegating |
| R27 | Default lineup: Neon Medium lead (High more complex), Ember Max worker, Sol Medium reviewer | `work/ai-workflow.md` §1, §3.1 (link from `AGENTS.md`) | L | at choice (auto via required reading) |
| R28 | Gemini worker preference, experimental workers and Hydrogen fallback; other alternatives and shared capacities | `work/ai-workflow.md` §1 table | L | at choice |
| R29 | DeepSeek/OpenCode Go: expired 2026-12-17; use DeepSeek only through another permitted subscription | `work/ai-workflow.md` §1; detail in history | L | at choice |
| R30 | Demanding design/diagnostics with a strong model (also when Medium is not enough → High); Sol High only demanding (quota) | `work/ai-workflow.md` §2.2 | L | when needed |
| R31 | Review: Sol Medium primary; `readOnly`, clean context + diff; reviewer does not fix; after fixing serious findings explicitly a repeated independent review; different family for a Sol implementer; substitute = non-implementer with capacity until reset for the whole scope; trivial/docs by the lead; lead responsible for relevance; passes rules to the reviewer in the brief | `work/ai-workflow.md` §2.3 | L, R | L before review; R in the brief |
| R32 | The user judges looks/screenshots, the agent does not approve | `work/ai-workflow.md` §2.4 | L, W | before judging looks |
| R33 | Benchmarks/verification by a worker; do not adjust numbers by estimate | `work/ai-workflow.md` §2.5 | W | before measuring |
| R34 | PC at device resolution before the device; a preview does not replace the device | `docs/dev/android-perf.md` “Preparing a frame at device resolution (PC first)”; reference `work/ai-workflow.md` §2.5 | W | before preparing a frame |
| R35 | **Escalation (one sentence):** unclear cause / change to shared architecture / cannot be verified / persists after 2 targeted iterations → change approach or escalate; geometry/math/risks early to Opus/Sol/Neon High (also when Medium is not enough) | `work/ai-workflow.md` §3.8 “Practical conclusions (worker)”; triggers also §2.6 | L, W | on a trigger |
| R36 | A worker model does not start a refactoring “as a trial” | `work/ai-workflow.md` §2.6 | W, L | on an unsolvable bug |
| R37 | One branch = one agent without parallel writes | `AGENTS.md` “Delegation and isolation” (auto, l. 35); `work/ai-workflow.md` §2.7 | B | auto |
| R38 | Clean/committed tree incl. `.uid`/`.import` before handoff | `work/ai-workflow.md` §2.7 | W | before handoff |
| R39 | Handoff: branch + SHA/revision, changes, tests/measurements, risks; without this not accepted | `work/ai-workflow.md` §2.8 | W, L | W before report, L on acceptance |
| R40 | Merge/release only on instruction (neither tests nor documentation are consent) | `work/ai-workflow.md` §2.9; `AGENTS.md` R08 | L | before merge |
| R41 | Worker chosen by the lead (incl. active worker comparison & stats via `model-task-stats.md`); respect the user's choice; direct assignment to a worker allowed | `work/ai-workflow.md` §3.1 | L | when delegating |
| R42 | Delegate by Relay threads per `list_agents` without routinely asking; only active subscriptions, not paid API; threads ≠ subagents, Relay approvals | `work/ai-workflow.md` §3.1 | L | when delegating |
| R43 | Only offered reasoning; do not raise without reason; watch consumption per task | `work/ai-workflow.md` §3.2 | L | when delegating |
| R44 | At the start of a larger task/on a change, check `list_agents` + `usage_limits` | `work/ai-workflow.md` §3.3 | L | at start / on change |
| R45 | Installation/model/unknown quota ≠ subscription; only prepaid accounts without auto-credits; unverifiable → verified account | `work/ai-workflow.md` §3.3 | L | at model choice |
| R46 | Confirm state with the user once on a change; skip an inactive subscription and a not-logged-in agent; Claude not mandatory | `work/ai-workflow.md` §3.3 | L | on a state change |
| R47 | Pace reserve: formula, window, short-window safeguards (Muse 5h + weekly) | `work/ai-workflow.md` §3.4 | L | at choice |
| R48 | Prefer a higher reserve from a different subscription; separate limits of individual models; do not check quotas repeatedly; review by a different family | `work/ai-workflow.md` §3.4 | L | at choice |
| R49 | Antigravity third parties: only alternative review/escalation, not routine; Sonnet default, Opus only risk | `work/ai-workflow.md` §3.5 | L | at choice/review |
| R50 | Antigravity quota via `usage_limits` when available; do not determine unofficially; unknown ≠ zero nor unlimited; for a user snapshot, capture time + used/remaining + reset time | `work/ai-workflow.md` §3.5, §3.6.1 | L | at choice |
| R51 | Fallback: exhaustion → hand over with findings, do not retry blindly; paid only with consent; without a model, inform; substitute reviewer = non-implementer with capacity until reset for the whole scope | `work/ai-workflow.md` §3.6 | L | on a limit error |
| R52 | Brief: goal, revision, files/hypotheses, constraints, verification, output; without the whole history; for the Muse client (no automatic loading of `AGENTS.md`) the brief begins with an instruction to read `AGENTS.md` and the required workflow parts | `work/ai-workflow.md` §3.7 “Task brief” | L, W | L when delegating, W at start |
| R53 | **Base revision:** lead `git fetch`+verify `origin/main`, SHA in the brief; worker compares `HEAD` with the assigned SHA; lead verifies the resulting diff against `merge-base`; safe remedy | `work/ai-workflow.md` §3.7 “Base revision”; briefly `AGENTS.md` intro | L, W | L before a stage/on acceptance, W at start |
| R54 | Static review materials (scope/SHA/diff/files); missing = unverified | `work/ai-workflow.md` §3.7 “Materials” | L, R | L before review |
| R55 | Write isolation in a worktree; clean tree + commit before acceptance | `work/ai-workflow.md` §3.7 “Isolation” | B | before writing/accepting |
| R56 | Number of agents usually 1 (max 2), no recursion; advisor only for difficulties, normally without code | `work/ai-workflow.md` §3.7 “Number of agents” | L | when delegating |
| R57 | Consumption: save context/requests/tokens; no re-scans, logs, routine reviewers | `work/ai-workflow.md` §3.7 “Consumption”, §3.9 | L | ongoing |
| R58 | Acceptance: wait, report, `read_thread` selectively; verify the diff against the base revision | `work/ai-workflow.md` §3.8 intro | L | on acceptance |
| R59 | A riskier change by the lead is reviewed by someone else; cosmetics may go without review | `work/ai-workflow.md` §3.8 intro | L | before merge |
| R60 | Confirmed findings fixed by the original worker (or another per capacity) | `work/ai-workflow.md` §3.8 intro | L | after review |
| R61 | Measurable acceptance criteria (tolerance, tests/profiles, done) | `work/ai-workflow.md` §3.8 “Practical conclusions (worker)” | L, W | L in the brief, W during work |
| R62 | Done = commit + finished tests; no promises of future results | `work/ai-workflow.md` §3.8 “Practical conclusions (worker)” | W, L | W before report, L on acceptance |
| R63 | Full timeouts: sequential A/B `-Jobs 1` decides | `work/ai-workflow.md` §3.8 “Practical conclusions (worker)” | L, W | on a timeout |
| R64 | Listed visual procedures (cull renders, contact sheets) without `--headless`; headless tests/`--import` unaffected | `docs/dev/testing.md` (cull + b1 sheets); `work/ai-workflow.md` §3.8 “Practical conclusions (worker)” | W | before a visual procedure |
| R65 | Renders as you go and an iteration limit for visual tuning | `work/ai-workflow.md` §3.8 “Practical conclusions (worker)” | L, W | during tuning |
| R66 | Simplify instead of patching edge cases | `work/ai-workflow.md` §3.8 “Practical conclusions (worker)” | L, W | when fixing |
| R67 | A7 measurement spread over time + A/B + frames over the limit | `docs/dev/android-perf.md` “Measurement timing” (spread over time); `work/ai-workflow.md` §3.8 “Practical conclusions (worker)” | W | when measuring |
| R68 | Lead verifies the state (`git status`/`log`, processes, `results.json` + age relative to the commit and number of checks); blocking wait | `work/ai-workflow.md` §3.8 “Practical conclusions (lead)” | L | on acceptance |
| R69 | After a thread crash verify the diff, commit by the lead, Full at integration | `work/ai-workflow.md` §3.8 “Practical conclusions (lead)” | L | after a crash/diff acceptance |
| R70 | Review of performance changes looks for async loading races | `work/ai-workflow.md` §3.8 “Practical conclusions (lead)” | L, R | during review |
| R71 | Waiting `wait_for_threads` 600 s only if the Relay version supports it; after a timeout keep waiting without re-analysis/polling; report only on new relevant information | `work/ai-workflow.md` §3.9 | L | while delegating |
| R72 | `message_lead` only for a blocker; `read_thread` selectively; after completion diff + review; do not repeat tests | `work/ai-workflow.md` §3.9 (required part also for W, `AGENTS.md` intro) | L, W | during collaboration |
| R73 | Process: plan for looks/rules, review, consent; measurements to `work/`, news to CHANGELOG, open items to PLAN | `work/ai-workflow.md` §4 | L | ongoing |
| R74 | Instruction maintenance: consolidate into rules + history, metrics into `maintenance-viii.md` (new in VIII-B) | `work/ai-workflow.md` §4; reference `AGENTS.md` “Documentation” | L, W | when changing instructions |
| R75 | Claude: delegate by Relay threads (`start_threads`, worktree), not native subagents | `CLAUDE.md` | Claude | auto |
| R76 | Claude: “do/delegate” does not mean freedom outside the rules | `CLAUDE.md` | Claude | auto |
| R77 | Claude: communication with the user and game texts in Czech; agent communication and developer documentation in English | `CLAUDE.md` | Claude | auto |
| R78 | Language (permanent standard): English for agent-to-agent communication (briefs, delegation, coordination, status/handoff reports, review briefs and results) and developer documentation (incl. future code comments, gradually, no bulk translation); Czech for game texts, user documentation, `CHANGELOG.md` (English counterpart `CHANGELOG.en.md`), the lead's communication with the user and final reports to the user; `README.md`/`PRIVACY.md`/player guide (`docs/hrani.md`, `docs/how-to-play.md`) bilingual; identifiers/errors/quotes and Czech in-game strings verbatim; historical materials translated only if still needed; whole documents and long reports not translated without reason | `AGENTS.md` “Communication and handoff” (short statement); `work/ai-workflow.md` §3.7 “Language” (detail) | L, W, R | auto; during communication, reporting and review |

Note on worker cuts: besides `AGENTS.md`, the worker must read §2 points 7–8 (R37–R39), the §3.7 bullets “Task brief”/“Base revision”/“Isolation” (R52, R53, R55), the §3.8 intro (R58–R60), “Practical conclusions — for worker and lead” (R35, R61–R67) and the §3.9 bullet `message_lead`/`read_thread` (R72); the exact definition of lines and bytes is in the VIII-B results section in [work/maintenance-viii.md](maintenance-viii.md). The lead reads `ai-workflow.md` in full before choosing a model/delegating, so the lead loads the other rows in time according to the “When to load” column.
