# AI agents' work on Vláčky

Choose models by task, availability and quota. See [optional history](ai-workflow-history.md) (§4).

## 1. Model roles

**Default lineup:**

- **Lead:** Gemini 4 Neon Medium (more complex tasks: Neon High).
- **Worker:** Muse Ember 1.1 Max.
- **Primary independent reviewer:** GPT-6.2 Sol Medium (Codex).

Choose alternatives by fit. OpenCode Go expired (2026-12-17); use DeepSeek only through another permitted subscription.

| Model | Suitable for |
|---|---|
| Muse Ember 1.1 (`muse` / `muse-ember-1.1`) | Main worker. Default Max; High for routine work |
| GPT-6.2 Sol Medium (`codex` / `gpt-6.2-sol`, ChatGPT Plus) | **Primary independent reviewer**; analyses, diagnostics |
| GPT-6.2 Sol High | Exceptionally complex/risky review; escalation, geometry, performance |
| Gemini 4 Neon Medium/High (`antigravity` / `gemini-4-neon`, Google AI Pro) | **Default lead** (High for more complex tasks); analyses, coordination; alt. reviewer |
| ChatGPT | Consultation, diagnostic briefs, screenshots with the user |
| GPT-6.1 Terra Medium/High (`codex` / `gpt-6.1-terra`, ChatGPT Plus) | Worker reserve (High for more complex tasks); shares capacity with Sol |
| Gemini Helium (`antigravity` / `gemini-helium`, Google AI Pro) | Preferred Gemini worker. Medium routine, High complex/experimental, XHigh demanding algorithms/diagnostics; shares Gemini capacity with Neon |
| Gemini Hydrogen (`antigravity` / `gemini-4-hydrogen`, Google AI Pro) | Fallback only if Helium is unavailable. Medium routine, High complex |
| Claude Sonnet 5.6 Medium/High (`claude` / `sonnet`) | Alternative lead/reviewer; High experimental worker; shares Claude capacity (Antigravity 3P: §3.5) |
| Claude Opus 5.6 Low/High (`claude` / `opus`) | **Low:** experimental worker for S/M implementation. **High:** expert escalation (architecture, debugging, critical review); not the default lead (quota) |
| Claude Haiku 5.5 Medium/High/Xhigh (`claude` / `haiku`, optional) | Worker reserve (High/Xhigh); Medium only light exploration; shares Claude capacity |

## 2. Collaboration rules

1. **Implementation → worker agent** per §1. If the solution is correct and verified, a stronger model is not necessary.
   - **Exception: the lead implements alone** only if **all** conditions are met: cause known and verified (not a hypothesis); necessary context loaded; change is local; low regression risk; simple verification (targeted test/profile); delegation overhead disproportionate. Judgment decides, not line count; if a condition is missing, the lead delegates. In the conclusion the lead justifies that the conditions were met, and decides on review per point 3.
   - **Always delegate:** the list in [AGENTS.md](../AGENTS.md) (“Delegation and isolation”, the only source); the exception does not apply to it. The lead designs and scopes, the worker implements.
2. **Demanding design and diagnostics → strong model** (Sol/Neon/Sonnet Medium; High for complexity or when Medium is not enough; Opus exceptionally). Sol High only for demanding diagnostics/architecture/risks: ordinary coordination with it consumes a significant part of the weekly quota.
3. **Primary independent reviewer → GPT-6.2 Sol Medium (Codex).**
   - First choice for non-trivial production changes (including the lead's); preferably a separate `readOnly: true` thread with clean context, a brief (including the reviewer rules from this point) and the diff (against the target branch, files, risks, tests).
   - The reviewer does not fix code (the lead delegates fixes); after serious findings are fixed, an explicitly repeated independent review of the resulting diff.
   - Sol High only for exceptionally complex/architecturally significant/risky changes. If Sol is the lead/implementer, prefer a different family; if Sol is unavailable, Neon High/Sonnet/Opus — always an agent that did not implement the change and has capacity until the reset for the whole review scope.
   - Purely documentation and trivial changes: a check by the lead is enough. The lead is responsible for the relevance of findings, the quality of fixes, tests and final integration.
4. **Screenshots and visual quality → user.** The user judges the look and the “like a toy” impression (possibly with ChatGPT); the agent prepares a comparison, but does not itself approve the look.
5. **Benchmarks and verification → worker agent** per §1 and the scripts. Numbers are not adjusted by estimate. Preparing a frame at device resolution: [docs/dev/android-perf.md](../docs/dev/android-perf.md) (PC at device resolution; a preview does not replace the device, label the result as such).
6. **Escalation** (unclear cause, change to shared architecture, cannot be verified, repeated failure) follows the single sentence in §3.8; a worker model does not start a large refactoring “as a trial”.
7. **One branch = one agent**, no parallel writes. Before handoff the tree is clean or committed, including `.uid`/`.import` from `--import`.
8. **A handoff contains:** branch and SHA (without changes, the verified revision), changes, tests/measurements with results, risks and unverified items. Without this it is not accepted.
9. **Merge, version, tag and release only on the user's explicit instruction** ([AGENTS.md](../AGENTS.md)); neither green tests nor documentation count as consent.

## 3. Hierarchical management in Relay

### 3.1 Lead, selection and delegation

- **Default lineup** see §1 and §2 point 3. Alternative leads: Sonnet 5.6 Medium/High, Sol Medium. Opus High only for expert escalation, not a default choice.
- **Worker selection** by the lead, if the user does not decide; respect an explicit choice and, if it is unavailable, do not substitute without consent. The user may give a small clear task directly to a worker.
- **Worker comparison & stats:** log delegated tasks and select comparable S/M production tasks across the compared worker configurations per [model-task-stats.md](model-task-stats.md); keep the default lineup unchanged until a data-backed recommendation is approved.
- **Delegation** by separate Relay threads (`start_threads`); provider/model/reasoning per `list_agents`, without routinely asking the user, order per §1. Only active subscriptions, not paid API. Threads are not native subagents; respect Relay approvals.

### 3.2 Effort

- Routine work/exploration/tests/benchmarks with a cheaper model, more complex implementation/diagnostics with a stronger one (table §1). Only the offered reasoning levels; do not raise them without reason, watch speed, correctness and consumption per completed task.

### 3.3 Subscription availability

- At the start of a larger task or on a change, check `list_agents` and `usage_limits`.
- Installation/login/presence of a model, as well as an unknown quota, are **not** proof of an active subscription or safe billing. Only prepaid accounts without automatic use of credits; if billing cannot be verified, prefer a verified account.
- Confirm a change of state with the user once, not before every task; skip an inactive subscription or an agent that is not logged in. Claude is not a mandatory part of the workflow.

### 3.4 Choice by quota

- The limiting long window (`weekly`/`monthly`) and the **pace reserve**: `reserve = (remaining % / max(remaining days, 1)) / (100% / window length)`; `> 1×` surplus before the reset, `< 1×` conserve. Watch the short `session` window (for Muse Code also 5h) and the absolute remainder as a safeguard.
- With comparable suitability, prefer a worker with a higher reserve from a **different** subscription than the lead's; shared groups per §1, also take into account separate limits of individual models, if the provider reports them. Do not check limits repeatedly without reason (not at all while waiting, §3.9). Roles are not strict; review by a different family than the implementation if possible.

### 3.5 Third-party models in Antigravity

- Via `agent: "antigravity"`, `claude-sonnet-5-5` and `claude-opus-5-5` (5.5; GPT not listed, same rule if added) run in Google AI Pro without credits. Their own quota (`3p-5h` + `3p-weekly` in `usage_limits`) is separate from both Gemini and Claude Pro; if unavailable, treat as unknown (§3.6) and **do not determine it with unofficial scripts** (for a user-supplied figure, note capture time, used vs. remaining, and reset time). §3.3 applies to them too.
- Only deliberately as an alternative review (`readOnly: true`) or a narrow escalation, not routine; default `claude-sonnet-5-5` (`medium`), Opus only for high risk.

### 3.6 Unknown and exhausted quota, fallback

1. An unknown limit (when unavailable in `usage_limits`) = **unknown**, not zero/full. Try the model when the ordinary subscription is known; when exhaustion is imminent, prefer verified capacity.
2. An exhausted short window takes the group out until the reset. On a limit/unavailability error, end the attempt and hand the rest to an agent with capacity, including findings and open points; do not retry blindly.
3. Extra Usage/credits/account change/paid API only with explicit consent; without a suitable model in the subscription, inform the user. Substitute reviewer per §2 point 3: an agent that did not implement the change, a different family than the implementer, with capacity until the reset for the whole review scope.

### 3.7 Briefs, materials, isolation and consumption

- **Task brief:** goal, base branch/revision, files and hypotheses, constraints, expected verification, concise output; without the whole history (helper per `AGENTS.md`). **The Muse client does not load `AGENTS.md` automatically** (verified 2026-12-15, VIII-B): a Muse worker's brief must therefore begin with an instruction to read `AGENTS.md` and the required parts of this document (see the `AGENTS.md` intro); likewise for every client whose automatic loading has not been verified.
- **Base revision:** before a stage the lead runs `git fetch` + verifies `origin/main`; the brief carries the branch and SHA; after creating the worktree the worker compares the actual `HEAD` with the assigned SHA; on accepting, the lead verifies the resulting diff against the `merge-base` of that revision. Mismatch: safe remedy (without a destructive reset/rewrite/others' worktrees) or escalation; do not continue blindly.
- **Materials for static review:** scope, SHA, commit/diff, files, expected output. Git refused in `readOnly` → pass the diff/files through an available channel; the reviewer marks missing parts as unverified.
- **Isolation:** write only in your own worktree (`worktree: true`), no silent return to the main checkout; no parallel writes to a branch; clean tree + commit before acceptance.
- **Number of agents:** usually one, exceptionally two for independent tasks; no recursion and no routine use. **Advisor** only for a difficult decision/dead end, normally without code; verify a diff with a targeted readOnly thread.
- **Consumption:** save context, requests and the lead's tokens; no re-scans, long logs, routine multiple reviewers or repeating successful tests (see §3.9).

- **Language:** permanent standard. English: agent-to-agent communication (briefs, delegation, coordination, status/handoff reports, review briefs and results) and developer documentation — `AGENTS.md`, `CLAUDE.md`, `ARCHITECTURE.md`, `PLAN.md`, `work/INDEX.md`, `work/ai-workflow*.md`, `work/ai-rules-map.md`, active technical plans/studies in `work/`, `docs/dev/`, future code comments (introduce gradually with relevant edits, no bulk translation). Czech: game texts, user documentation, `CHANGELOG.md` (English counterpart `CHANGELOG.en.md`), the lead's communication with the user, final reports to the user. Bilingual Czech/English: `README.md`, `PRIVACY.md`, player guide (`docs/hrani.md`, `docs/how-to-play.md`). Identifiers, errors, quotes and Czech in-game strings stay verbatim. Historical materials are translated only if still needed; do not translate whole documents and long reports without reason.

### 3.8 Acceptance and review

- The lead waits per §3.9, takes over the report, requests details selectively (`read_thread`). For more significant changes the lead verifies the diff against the base revision, dependencies and risks, without repeating the investigation.
- A riskier change by the lead is reviewed by another agent; leave cosmetics/an obviously isolated trifle without review. Confirmed findings are fixed by the original worker (or another one per capacity).

**Practical conclusions — for worker and lead:**

- Measurable criteria (tolerance, e.g. “≤ 1% of pixels > 3/255”, tests/profiles, done); without a tolerance, a worker gets stuck in a loop on pixel matching.
- Done = commit + finished tests in the same turn; “running”/a promise is not completion.
- Escalation: if the cause cannot be found, the fix reaches into shared architecture, it cannot be verified, or the same serious problem persists after two targeted fix iterations, change the approach or escalate; handle geometry/math and risky changes early with a more capable model (Opus/Sol/Neon High per availability and quotas, also when Medium is not enough).
- Timeouts of Full with multiple workers ≠ regression; A/B (`-Jobs 1`) decides. Run the listed visual procedures (cull renders, contact sheets in `docs/dev/testing.md`) without `--headless` — otherwise nothing is rendered; headless tests and `--import` are not affected.
- Visual tuning: renders as you go, an iteration limit (2–3 attempts, then record the risk). Recurring edge cases of the same fix: simplify and remove the state instead of patching.
- A7: measurement spread over time, comparison above the limit and also with the previous version (A/B), not just P95.

**Practical conclusions — for lead:**

- Verify the state yourself (`git status`/`log` in the worktree, processes, `results.json`); compare the age of `results.json` with the commit time and the number of checks with the report; wait for a running Full, then ask only for the commit and report (a blocking wait in the worker's turn).
- After a thread crashes, take over the diff only after your own check with verified suites; mark the commit as completed by the lead, Full at integration.
- Review of performance changes: look for races in async loading (cancelled selection, leaving a mode, switching the renderer).

### 3.9 Economical coordination and waiting

- While delegating, do not repeat the helper's work; in parallel, handle only a useful independent part.
- Wait for longer work with `wait_for_threads` (`timeoutSeconds: 600`), if the Relay version allows it (otherwise without polling, report only on new relevant information); after a timeout keep waiting without re-analyzing the brief or re-reading the repo; do not poll repeatedly if you can wait using a Relay mechanism.
- `message_lead` only on a blocker/decision/important finding; `read_thread` selectively, not the whole history.
- After completion: report + verified diff + review by risk; do not repeat successful tests without a new change/doubt. Save the lead's requests and tokens.

## 4. The process in practice and maintaining instructions

Goal and constraints → state (`git status`, branch) → scoping by the lead (larger change: short plan what/why/how to verify + approval for looks/game rules) → implementation in a worktree and verification → review (§2 point 3) → fixes → merge/version/tag/release only with consent. Measurements go to `work/`, news to `CHANGELOG.md` and `CHANGELOG.en.md`, open points to `PLAN.md`; state unverified things (phone, world) in the handoff.

**Maintaining instructions:** a new experience goes first into the history ([work/ai-workflow-history.md](ai-workflow-history.md)), the conclusion into an existing rule here or in `AGENTS.md`; a new paragraph only exceptionally. When changing instructions, measure both metrics (bytes; cuts in [work/maintenance-viii.md](maintenance-viii.md)) and record them there. VIII-B rules map: [work/ai-rules-map.md](ai-rules-map.md).
