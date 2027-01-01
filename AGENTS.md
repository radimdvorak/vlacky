# Working in the repository

Godot 4, GDScript, world drawn via `_draw()`.

An agent in the lead role (or whoever decides on delegation) **must read [work/ai-workflow.md](work/ai-workflow.md) in full before choosing a model, delegating and the first change to code**; a worker agent reads the required parts: §2 points 7–8, §3.7 Task brief/Base revision/Isolation, §3.8 intro + Practical conclusions (worker), §3.9 `message_lead`. Before starting a stage, verify the remote revision (the lead verifies `origin/main`; the worker compares their `HEAD` with the assigned SHA — procedure in §3.7 of the workflow). The lead passes the rules for the reviewer in the review brief.

## Required reading by task

Before the given action, you must read the topic guide:

| Action | Guide |
|---|---|
| Leading a task, delegation, first change to code | [work/ai-workflow.md](work/ai-workflow.md) |
| Subsystems, new building, vehicle or saved field | [ARCHITECTURE.md](ARCHITECTURE.md) |
| Work on Linux, WSL or a server | [docs/dev/linux-wsl.md](docs/dev/linux-wsl.md) |
| Tests, `TestSupport`, simulations | [docs/dev/testing.md](docs/dev/testing.md) |
| Measuring on tablet or phone (Family Link, Tailscale) | [docs/dev/android-perf.md](docs/dev/android-perf.md) |
| New visual object, `CHANGELOG.md` / `CHANGELOG.en.md`, release, cleanup | [docs/dev/release-and-hygiene.md](docs/dev/release-and-hygiene.md) |
| Older studies and benchmarks | [work/INDEX.md](work/INDEX.md) |

## Operating system

The rules below name the Windows commands. On Linux (WSL, server) use these instead; never look for a way to run the `.ps1` scripts there:

| Windows | Linux |
|---|---|
| `tests/run.ps1 -Profile X` / `-Suite a,b` | `python3 tools/vlacky.py test --profile X` / `--suite a,b` |
| `tools/simulate_building.ps1`, `simulate_play.ps1`, `performance_probe.ps1` | `python3 tools/vlacky.py simulate-building`, `simulate-play`, `performance-probe` |
| `tools/android.ps1` | `python3 tools/vlacky.py build --platform android` |
| `tools/performance_android.ps1`, `experiment-3d-android.ps1` with `-KeepInstalled` | `python3 tools/vlacky.py benchmark --kind performance\|view3d --keep-installed --device <id>` |
| `%TEMP%\vlacky-*` | `${TMPDIR:-/tmp}/vlacky-*` |

- First run `python3 tools/vlacky.py doctor`. Setup and the full command list: [docs/dev/linux-wsl.md](docs/dev/linux-wsl.md).
- A Linux machine without a GPU does not decide 3D looks or smoothness: record the check as unverified and leave it for the user's PC, tablet or phone.
- Signing keys, the local `tools/release.ps1` and players' worlds stay on the user's PC; releases from Linux go only through GitHub Actions.

## Game direction

A calm children's game (inspired by Pok Pok): free building and discovery with no points, no losing, no time pressure and no mandatory tasks; cargo has no prescribed delivery place. Building runs at the same time as the train is driving. Slow animations, gentle sounds, response to touch, controls discoverable without reading. Develop in small playable steps, try things on the tablet.

## Communication and handoff

- At the start, on an important finding, a change of approach or a blocker: 1–2 sentences. An investigation's conclusion with `file:line`; do not copy dumps, code or logs into chat.
- A helper agent posts status only on an important finding, a change of approach or a blocker. Final report: result, files, branch and commit SHA (for work without changes, the verified revision), tests and measurements, open risks and unverified items.
- The lead summarizes reports; the user does not get the same report from every agent. At the end of a reply, briefly state the result, verification and open risk. Do not conceal failures or verification that was not performed.
- **Language (permanent standard):** agent-to-agent communication (briefs, delegation, statuses, handoff and review reports) and developer documentation are in English; game texts, user documentation, `CHANGELOG.md` (English counterpart `CHANGELOG.en.md`), the lead's communication with the user and final reports to the user are in Czech; `README.md`, `PRIVACY.md` and the player guide are bilingual Czech/English. Details: [work/ai-workflow.md](work/ai-workflow.md) §3.7 “Language”.

## Delegation and isolation

- **Always delegate** changes to the shared simulation (traffic, trains, characters, collisions, reservations), architecture, saving and world format, and complex algorithms or geometry. The lead implements alone only under the conditions of the exception in `work/ai-workflow.md`.
- **Default lineup and review:** see [work/ai-workflow.md](work/ai-workflow.md) §1 and §2 point 3 (single source of truth).
- Write only in your own worktree (`worktree: true`), never by silently changing the main checkout. One branch or worktree has one writer at any given time.
- **The user's explicit consent** is required for paid credits or Extra Usage, an account change or a paid API, merge into `main`, a version change, tag and release. Neither green tests nor finished documentation count as consent. A larger change to looks or game rules first gets a short plan (what, why, how it will be verified) and approval.

## Documentation

- `README.md` (bilingual Czech/English): introduction, installation, saving, development commands; no history or test counts. `docs/hrani.md` (Czech): controls and game elements, without “doplněk” (addendum) paragraphs; `docs/how-to-play.md`: its shorter English counterpart, updated in the same change.
- `PRIVACY.md` (Czech and English): on every change to data sent or to network features. `PLAN.md`: only upcoming things, remove a finished item. `CHANGELOG.md` and `CHANGELOG.en.md`: see below.
- `ARCHITECTURE.md`: on a change of subsystem boundaries, entry points or `world_store.VERSION`, in the same commit.
- Maintenance of AI instructions: see [work/ai-workflow.md](work/ai-workflow.md) §4 (history + consolidation, metrics for both roles in `work/maintenance-viii.md`).

## Verification

- GitHub CI on push to `main` skips selected purely documentation changes (`paths-ignore` in `tests.yml`); agents by default do not use `[skip ci]` or other markers that suppress CI. Production changes, tests, tools and configuration must pass the corresponding verification (manual, release and nightly runs remain). For purely documentation changes with no functional impact, local game tests are not necessary.
- After a small change, run only the profile of the affected area via `tests/run.ps1` (`UI`, `Astronomy`, `Navigation`, `Railway`, `Cargo`, `Saving`, `Play`, or `-Suite`). `Full` before handing off a larger change to game state, after modifying shared helpers, or where a targeted suite does not cover the impact; do not run `Quick` before a needed `Full`. `Performance` is only for time limits dependent on hardware/build, and `view` is no longer a suite (it is split into `view_core`, `view_ui`, `astronomy`, `view_models`, `view_cache`).
- Do not repeat a successful run without a new change, failure or doubt. Verify a minor visual detail with one render, without a new suite. New checks only for new behavior/a fixed regression, added to an existing topic suite; do not copy coverage between suites.
- Tests never load or overwrite `user://world.json`. Regular suites have `persistence_enabled = false`; the saving test uses its own temporary directory.
- After adding a `.gd` or an asset, run `Godot --headless --path . --import`, check `git status` and commit the `.uid` / `.import` files.
- A 3D render for judging looks must have `view.model_lod_enabled = true`; tests of vehicle looks must also have a variant with LOD.
- `Simulation` and `Story` are exploratory, outside `Full`. A non-zero result or a replay is not success.
- Engine: the `-Godot` parameter, `GODOT_CONSOLE`, or `godot` / `godot4` in PATH.

## Measuring on tablet and phone (Family Link)

- Every run of `tools/performance_android.ps1` and `tools/experiment-3d-android.ps1` with **`-KeepInstalled`**, also when repeating via `-Apk`. Keep the benchmark `cz.vlacky.hra.benchmark` installed, do not uninstall it without the user's explicit instruction. With multiple devices, always `-Device <id>`.
- Keep Family Link notifications on; do not consider their suppression during an update verified until it is confirmed on the tablet.
- 3D smoothness = P95 of the whole frame under real traffic: **Galaxy Tab A7 ≤ 40 ms** (25 FPS), **Moto G73 and PC ≤ 33.3 ms** (30 FPS). Report the average and outliers separately. A fixed 1/60 s step is only a diagnostic, its FPS is not smoothness. Explicitly start the vehicles moving and verify the distance travelled.

## New objects: seasons and LOD

For a new building, plant or vehicle, state the status of the four seasons (winter, spring, summer, autumn) in both 2D and 3D and of LOD in 3D; mark a missing variant as a gap and verify with a real render of all four seasons in both 2D and 3D. Winter has a snow variant; spring/autumn plant colors match in 2D and 3D. Trees and cars from the shared paths with LOD, not hand-made boxes. Live state (doors, barriers) does not belong in the 3D rebuild signature. Checklist: [docs/dev/release-and-hygiene.md](docs/dev/release-and-hygiene.md).

## Cleanup and temp

- Logs, screenshots, exports, APKs and clones belong only in `%TEMP%\vlacky-*`, never in the repository or a worktree.
- Delete only outputs of your own work; leave alone items younger than 30 minutes and anything used by another thread or agent. `user://` and the main checkout are never deleted. Worktrees via `git worktree remove` and `git worktree prune`, only if clean and merged or on explicit instruction.

## News and releases

- Record a change the player will notice in both changelogs in the same change: `CHANGELOG.md`, section `## [Nevydáno]`, in Czech, and `CHANGELOG.en.md`, section `## [Unreleased]`, in English (the same bullets in the same order); briefly, from the player's point of view.
- Start a release `x.y.z` only on the user's explicit instruction, **primarily via GitHub Actions** (workflow `release.yml`; the user approves the deployment). The local `tools/release.ps1` is only a backup. Procedure and limits (140 / 2000 characters): [docs/dev/release-and-hygiene.md](docs/dev/release-and-hygiene.md).
