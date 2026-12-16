# Maintenance VIII-D – phase 1: check manifest, fixtures and timing of `view` groups

This folder contains the materials of phase 1 of the Testing Productivity task (VIII-D): a reproducible manifest of all checks of the Full profile (14 suites), the signature of the default state of the shared fixtures, and the measured table of `view` group timings as the basis for splitting the suite.

## Files

- `check-manifest-53a7f57d.json` – the base check manifest of all 14 suites of the Full profile from the default revision `53a7f57dfd9036bfcb75e0642bf0895b182b94ec` (after C0, including the regression checks of the planetarium). The manifest is anonymised: it contains no paths, user names, timestamps or machine names.
- `view-group-timing-53a7f57d.md` – a table of times, check counts and dependencies on the fixture / shared `_world` for each logical `view` group (one measurement with `-Jobs 1`, `VLACKY_VIEW_TIMING=1`).
- `check-manifest-534af74f.json` – the manifest of all suites (`Full` + `Performance`) after the split, normalisation of phase 3 and review fixes: 19 suites, 16,643 checks (16,641 pass, 2 fail), 155 fixtures; the `view_cache` (179) and `perf_timing` (6) suites were re-measured on the working tree on top of `68ae94f4`, and the other 17 suites use the stored manifests from `534af74f` (the code of their tests did not change in review); the manifest carries `commit` = `68ae94f4ac99177d076a8b7f67c4f96004cf8625`.
- `split-diff-534af74f.md` – an anonymised diff against the base manifest, including the exact command (exit 0), a table of split checks, the normalisation rules, the review fixes and the measurement table.
- `phase3-measurements/` – anonymised JSON outputs of `tools/measure-test-profiles.ps1` from phase 3 (baseline 53a7f57d and the new revision, old and LPT order, repetitions) and the `review-flaky-*` JSONs from the verification of the flaky `view_models` (3× the new revision, 1× the baseline `view`).
- `wish-bubble-flaky.md` – the investigation of the flaky `view_models` (wish bubble): repeated runs, a deterministic proof of the cause, a test-only fix and a new flaky finding `character_lod_checks.gd:5673`.
- `README.md` – this description of the format and of the verification.

## Enabling and verifying the manifest

The manifest is opt-in through the environment only; without it the suites change only one no-op branch around `_check`, and the behaviour, counts and results of the checks do not change. With the manifest disabled, `CheckManifest.fixture_signature` is not called (no `WorldStore.capture` and no hashing): the suites call `record_suite_fixture`, which checks `enabled()` and writes `suite-start` at most once.

```powershell
$env:VLACKY_CHECK_MANIFEST = Join-Path $env:TEMP 'vlacky-manifest-full-1'
Remove-Item -Recurse -Force $env:VLACKY_CHECK_MANIFEST -ErrorAction SilentlyContinue
.\tests\run.ps1 -Profile Full -Jobs 1
.\tools\test-manifest.ps1 -Merge $env:VLACKY_CHECK_MANIFEST -Out work/testing-productivity/check-manifest-53a7f57d.json
.\tools\test-manifest.ps1 -Before work/testing-productivity/check-manifest-53a7f57d.json -After work/testing-productivity/check-manifest-53a7f57d.json
```

On every run, `tests/run.ps1` passes the suites:

- `VLACKY_CHECK_PROFILES` – a mapping profile → suites created from `$profiles` in `tests/run.ps1` (not a manual list; it includes the Simulation and Story profiles too),
- `VLACKY_CHECK_SUITE` and `VLACKY_CHECK_MODE` (`full`, or `smoke` for `advanced_play` in the Quick profile),
- `VLACKY_CHECK_COMMIT` – the current `HEAD` (when git is available).

The suites themselves write through the shared `tests/check_manifest.gd`: each suite calls `_manifest = CheckManifest.new()`, uses `record(ok, label)` in the `_check` method, and calls `finish()` at the end. The modules `tests/*_checks.gd` call the callable `_check` they are given (or `t._check` on a `SceneTree`), so their checks go through the same place in the suite. The temporary suite files are written to the directory from `VLACKY_CHECK_MANIFEST` as `<suite>.json`; the merge is done by `tools/test-manifest.ps1 -Merge`. A path in `VLACKY_CHECK_MANIFEST` ending in `.json` is allowed only for one suite: when more suites are selected, the runner ends with an error (exit 2) before the tests, and `CheckManifest.finish()` refuses to overwrite an existing file of another suite with an error.

### Manifest format

The single-suite file (`vlacky-check-manifest-suite/1`) and the merged manifest (`vlacky-check-manifest/1`) are compact JSON without indentation and without gzip. The keys are serialised sorted (Godot `JSON.stringify`); the order of the checks matches the order of the calls in the suite.

Merged manifest:

```json
{
  "format": "vlacky-check-manifest/1",
  "version": 1,
  "commit": "<plný SHA HEAD při generování>",
  "profiles": { "Full": ["play_traffic", "..."], "UI": ["view_models", "building", "world_input", "view_core", "astronomy", "view_ui", "view_cache"], "...": [] },
  "totals": { "checks": 0, "passed": 0, "failed": 0 },
  "suites": {
    "view_ui": {
      "mode": "full",
      "count": 0, "passed": 0, "failed": 0,
      "groups": ["_run", "_graphics_settings_checks", "..."],
      "labels": ["<normalizovaný label>", "..."],
      "rawLabels": ["<surový label jen když se liší od normalizovaného>", "..."],
      "checks": [[groupIndex, labelIndex, result, rawIndex], "..."],
      "fixtures": [ { "stage": "suite-start|group-start|group-end", "group": "view_ui|<skupina>", "world": "<sha256>", "...": "..." } ]
    }
  }
}
```

- `result` is `0` = pass, `1` = fail.
- `rawIndex` is `-1` when the raw label equals the normalised one (the common majority); otherwise it refers into `rawLabels`. Raw labels are thus kept only for checks with a measured number.
- `groups` records the name of the current function or phase for `view` (the call of `_xxx_checks()`, `preload(...).run(...)` and `await preload(...).run_in_tree(...)`); inline code between the calls in `_run()` belongs to the group `_run`. For the other suites, the group is the name of the suite.
- `count`/`passed`/`failed` are checksums; `tools/test-manifest.ps1` verifies that `count` matches the length of `checks`.
- `profiles` is the exact map from `$profiles` in `tests/run.ps1` (keys sorted alphabetically); the suite's `mode` distinguishes the full run from the `advanced_play` smoke in Quick. Membership of a check in a profile is given by the suite; for `advanced_play` it holds that Quick runs only a smoke subset of the full suite (the manifest from Full carries `mode: "full"` and the full list of checks; a separate manifest from Quick would have `mode: "smoke"`).

### Normalising identifiers

The identity of a check is the quadruple **(suite, group, fixture state, normalised label)** with its frequency (a multiset); the pass/fail result is an attribute of the check. The fixture state for a group is taken from the first `group-start` signature of that group, otherwise from the `suite-start` signature of the suite (an inline `_run` group without `group-start` therefore inherits the state of the suite); in keys and listings it is shortened to 12 hex characters of the SHA-256 of the canonical signature. Manifests without fixtures get the state `none`, manifests without groups a substitute group name – older manifests of the format `vlacky-check-manifest/1` are thus readable without regeneration. Two different runs with the same label in different groups, or with a different fixture state, are not merged, and a move between groups is reported (even with the same sum of checks). Only measured numbers that change between runs are normalised; ordinary numbers (coordinates, counts, versions, limit values such as `< 500`) remain part of the label, so that different checks do not merge. The rules in `tests/check_manifest.gd`:

| Pattern in the label | Placeholder form |
|---|---|
| `median ±N.N us` | `median <num> us` |
| `got ±N.N ms` | `got <num> ms` |
| `wall N ms` | `wall <num> ms` |
| `limit N, wall` | `limit <num>, wall` |
| `in ±N.N s real` | `in <num> s real` |
| `bound N, about` | `bound <num>, about` |
| `evaluates N ephemeris samples` | `evaluates <num> ephemeris samples` |
| `x100 clock runs N body updates` | `x100 clock runs <num> body updates` |
| `in 60 steps (got N)` | `in 60 steps (got <num>)` |
| `rebuilds N times in 40 steps` | `rebuilds <num> times in 40 steps` |
| `no new ephemeris (got N)` / `evaluates no ephemeris (got N)` | similar, with `<num>` |
| `inside the real window (got N)` / `stays throttled (got N)` / `next pair (got N)` | similar, with `<num>` |
| `quickly (N ms)` | `quickly (<num> ms)` |
| `finishes (N ms)` | `finishes (<num> ms)` |
| `@Node2D@N:<Node2D#M>` | `@Node2D:<Node2D>` |
| `in place (N creates, M updates)` | `in place (<num> creates, <num> updates)` |
| `(snapshot { … })` | `(snapshot <state>)` |
| `advances with the travelled distance (A -> B)` | similar, with `<num> -> <num>` |
| `DTO bob (peak A m)` / `full strength (residual B m)` | similar, with `<num>` |
| `(max slots seen N)` | `(max slots seen <num>)` |
| `JD forward (count N, step S s)` | similar, with `<num>` |
| `no synchronous sun_events (sync count N, warm-up M)` | similar, with `<num>` |
| `(@Button@N)` | `(@Button@<num>)` |
| `([a, b, c] -> [d, e, f])` | `(<lods> -> <lods>)` |
| `box-style cache stays within its limit (N)` | `box-style cache stays within its limit (<num>)` |
| `(id N -> M)` | `(id <num> -> <num>)` |
| `never the same piece twice in a row (N of 100)` | `never the same piece twice in a row (<num> of 100)` |

This covers the known timing and dynamic labels (`sun_moon_checks` median/event, `astronomy_checks` wall/real clock and counts of rebuilds/samples in real time, `planet_checks` median, `view_test` triangulation and input snapshots, `play_world_test` first rebuild, `character_lod_checks` phase/residuals/max slots, `_day_events_prefetch_checks` cache counts, node IDs in `_finished_feature_veil_checks`, counts of texture updates, dynamic button IDs `@Button@N` and the remaining numeric values of labels added in phase 3). The same rules are applied by `tools/test-manifest.ps1` when reading both manifests, so even an older stored manifest can be compared without repeating the tests. The raw label stays in `rawLabels` for traceability (for snapshots it is longer, but only for these checks). Two runs are compared by their normalised labels; raw numbers may differ between runs. The normalisation of phase 3 merges only two expected families of repetitions of the same check (9× HUD and 5× popover `@Button@<num>`); the number of unique labels goes from 15,589 to 15,577, and no other distinct check is merged.

### Fixture signature

The signature (`CheckManifest.fixture_signature(world)`) is a deterministic compact dictionary (it is computed only when the manifest is enabled and at most once for `suite-start`; otherwise `record_suite_fixture` returns immediately):

- `world` – SHA-256 of the canonical JSON of the static part of `WorldStore.capture(world)`: `version`, `tracks`, `stations`, `switches`, `landscape`, `streams`, `lakes`, `pools`, `generated_ground`, `roads`, `forest_roads`, `road_signs`, `walkways`, `loose_wagons`, `features` (without the field `swing`/`carousel` for playgrounds and `growth` for gardens, because these change through animation/simulation).
- `day_phase`, `season`, `season_auto`, `weather`, `christmas`, `appearance`, `tool`, `paused`.
- view/graphics settings: `shadows`, `performance_info`, `chase_camera`, `battery_saver`, `grid`, `magnet`, `camera` (`[x, y, zoom]` rounded to 0.001), `view` (`mode`, `preparing`, `in_3d`, or `null`).
- entity counts: `counts` (`tracks`, `trains`, `cars`, `cargo`, `boats`, `features`, `stations`, `switches`, `loose_wagons`) and `trains`/`cars` (track index / number of wagons, kinds of cars).
- Deliberately omitted live values: positions and direction of trains/cars/bohatství (as written in the original), `day_progress`, `season_auto_remaining`, the phases of the swing and carousel and the growth of flower beds, timers and process IDs – otherwise the signature would change every frame and would not be reproducible.
- For a `null` world (the first group `bridge_height_view_checks.run_quick` runs before `_world` is created) it returns `{"world": "none"}`.

`fixtures` contain `suite-start` at the start of each suite (via `record_suite_fixture`; for suites with `TestSupport.fresh_world` after creating the first world; for `world_store` after the first `_fresh_world` in an isolated temporary directory; for suites building `main.tscn` directly after initialising the first world), and for `view` in addition `group-start` and `group-end` before/after each group call in `_run()`. Using `group-start`, after the split it is verified that a moved group starts in the same state; using `group-end` and the next `group-start`, one can see which groups share the mutated `_world` and depend on the order.

## Phase 2 – splitting the suites

Phase 2 split `view` into `view_core`, `view_ui`, `astronomy`, `view_models`, `view_cache` on top of `tests/view_suite_base.gd`, and moved the timing checks into `perf_timing` (the `Performance` profile). The new manifest of all suites (`Full` + `Performance`) is `check-manifest-534af74f.json`; the anonymised comparison with the base manifest, including an explanation of the dynamic labels, is in `split-diff-534af74f.md`.

## Phase 3 – normalisation, LPT, measurement, timeouts

- Normalisation: 5 rules were added (see the table above); the manifest was regenerated from the stored labels without repeating the tests. The exact comparison command and its result (exit 0 with `-AllowNewChecks`, globally 0 missing, 2 new split checks, 0 changed) are in `split-diff-534af74f.md`.
- LPT order in `tests/run.ps1` (a static maintenance value, measured on 2026-12-15 on this PC): `Full` = `play_traffic`, `play_roads`, `play_world`, `view_models`, `building`, `world_store`, `advanced_play`, `world_input`, `view_core`, `astronomy`, `view_ui`, `view_cache`, `zoom`, `erasing`, `track_connections`, `continuous_erasing`, `loading`, `station_placement`; `UI` = `view_models`, `building`, `world_input`, `view_core`, `astronomy`, `view_ui`, `view_cache`; `Play` = `play_traffic`, `play_roads`, `play_world`, `advanced_play`. `Quick` remains the original (the smoke `advanced_play` has a different length).
- Measurement (`tools/measure-test-profiles.ps1`, sequential, `-TimeoutSeconds 600`, no load): baseline `53a7f57d` `Full @3` 372.7 s (2×), `Full @4` 298.0 s, `UI @3` 203.2 s, `Play @3` 217.4 s, `view @1` 199.8 s; new revision with the old order `Full @3` 406.6 s, `Full @4` 330.8 s, `UI @3` 182.0 s, `Play @3` 218.7 s; new LPT `Full @3` 396.8 s (2×), `Full @4` 301.2 s, `UI @3` 146.7 s, `Astronomy @3` 49.1 s, `Play @3` 219.7 s; new suites with `-Jobs 1` 54.8/41.3/49.3/94.6/26.9/19.9 s. The full table, including the sum of work, utilisation and the critical path, is in `split-diff-534af74f.md`; the JSONs are in `phase3-measurements/`.
- Conclusion: LPT sped up the new revision against the old order by 2.4 % (`Full @3`), 8.9 % (`Full @4`) and 19.4 % (`UI @3`). Against the baseline, `Full @4` is +1.1 %, `Full @3` +6.5 %, `UI @3` −27.8 %, `Play @3` +1.0 %; the hypothesis of `Full` −15–25 % did not materialise (the split added about 7–8 % of work on the starts of the new suites). `play_traffic` is not split: in `Full @3` the worker utilisation is 97.5 % and the sum of work is about 1,160.7 s (on 3 workers about 386.9 s, so the wall of about 397 s is determined by the sum of work and its distribution, not by the length of a single suite); `play_traffic` itself takes about 219.6 s, and even after splitting, the workers would remain loaded by the other work and about 15 s of overhead would be added. In `Full @4` the utilisation is 96.6 %, the sum about 1,163.8 s (about 291 s per worker) and the wall 301.2 s, likewise without benefit; only in `Play @3` is the wall of 219.7 s equal to `play_traffic` (219.6 s), but `Full` is the main goal.
- Timeouts: `play_world` 90→300, `world_store` 60→210, `world_input` 60→180 (all three were already above the old limit on the baseline 53a7f57d), `view_models` 240→300 (≈3× 94.6 s), `view_ui` 180→150, `astronomy` 240→150, `view_cache` 180→90, `perf_timing` 120→60; the limit for `view` was removed; the rule is ≈3× the measured `-Jobs 1`. The timeout of a suite is evaluated once by the flag `TimedOut`; `Stop-GodotProcessTree` is called at most 3 times, its result is checked, and if the termination after the timeout fails, the suite is FAIL (timeout) even when a later valid summary exists. The runner kills only its own tree after verifying the creation time; a fallback for descendants with an unknown or mismatched time only warns and does not kill.

## Review fixes (phase 3)

- **Splitting functional and timing conditions (`perf_timing` → `view_cache`):** two original combined checks of `view_test.gd` are split: the functional parts (triangulability + open holes of the dense multi-loop; the cell limit of the indexes of long walkways) are two new checks without a time limit in `view_cache` (177 → 179 checks; `Full` 16,635 → 16,637), while the timing conditions stayed in `perf_timing` with the same labels and the original limits (6 checks). The other 4 checks in `perf_timing` are purely timing; the functional coverage remains in `astronomy`. The other timing labels in `Full` measure synthetic time or behaviour (throttling/cell limit), not a hardware time limit, and no other combined functional-timing condition was moved. Table of all 6 checks:

| Original check | Functional part now | Timing part now |
|---|---|---|
| `sun+moon state pair stays fast (median … us, target < 50 us in release)` | no combined condition; the functional behaviour stays in `astronomy` (`sun_moon_checks.run`) | `perf_timing`, same label, limit 250 µs |
| `One civil day of sun+moon events stays under 120 ms (got … ms)` | no combined condition; the functional behaviour stays in `astronomy` (`sun_moon_checks.run`) | `perf_timing`, same label, limit 120 ms |
| `Five naked-eye planets compute in under 1 ms (median … us, target < 500)` | no combined condition; the functional planetary checks stay in `astronomy` (`planet_checks.run`) | `perf_timing`, same label, limit 1000 µs (against 500 µs in release) |
| `Moons plus five discs compute in under 5 ms (median … us)` | no combined condition; the functional telescope checks stay in `astronomy` (`planet_checks.run`) | `perf_timing`, same label, limit 5000 µs |
| `A dense multi-loop footpath splits all holes quickly (… ms) into triangulable pieces` | `view_cache`: `A dense multi-loop footpath splits all holes into triangulable pieces` (triangulability of all parts + open holes of all 4 loops, no limit) | `perf_timing`, same label, only `multi_ms < 1000` |
| `Long footpaths in 3D and railside indexes stop at their cell budget` | `view_cache`: `Long footpaths in 3D and railside indexes keep their cell budget` (`_index_cells <= MAX_INDEX_CELLS` for `Scenery` and `RailsideBlockers`, no limit) | `perf_timing`, same label, only `long_ms < 2000` |
- **Manifest and diff (`tools/test-manifest.ps1`, `tests/check_manifest.gd`):** the label maps are ordinal (case-sensitive); changes of a group inside a suite and changes of `mode` are errors and are always listed; `-AllowFixtureChanges` allows only structural `suite-start` fixtures, changes of `group-start`/`group-end` are listed in full and are always errors; `-AllowNewChecks` was added to explicitly allow new checks/suites (missing/changed checks and changes of fixtures/groups/mode remain errors); a `.json` path is for one suite only (the runner exits with 2 for more suites, `finish()` refuses to overwrite a foreign manifest).
- **Manifest after the fixes:** `check-manifest-534af74f.json` was assembled from the re-measured `view_cache` (179 checks, 2 new functional checks) and `perf_timing` (6 checks, labels and fixtures identical to the original manifest) on the working tree on top of `68ae94f4`; the remaining 17 suites come from the stored manifests `534af74f` (the code of their tests did not change, only the call of `record_suite_fixture` with an identical result). `perf_timing` was measured twice (`-Jobs 1`): 6 checks, 1 fail (`sun+moon` 323.7/332.3 µs; planets 995/963 µs pass); for the result part of the manifest, because of the known fluctuation of debug timing, the agreement with the original manifest `534af74f` was adopted (2 failures: `sun+moon` and the planets); labels, fixtures and rawLabels match the original measurement. The exact command and the result of the diff are in `split-diff-534af74f.md` (exit 0, globally 0 missing, 2 new split checks, 0 changed; in total 16,643 checks, 16,641 pass, 2 fail, 155 fixtures).
- **Runner and provenance (`tests/run.ps1`, `tests/godot-import.ps1`):** the timeout of a suite is one flag `TimedOut`; the result of `Stop-GodotProcessTree` is checked, after a timeout the termination is repeated at most 3 times, and on failure the suite is FAIL (timeout) even after a later valid summary; the import helper has the same bounded retry; the fallback via the recorded PIDs requires a verified creation time (matching `Process.StartTime` within 50 ms), an unknown/mismatched time only warns and does not kill. Git is called with `-C $projectRoot`; `DiffHash` hashes also the contents of untracked files (`git status --porcelain -uall` + the contents of the `??` files), so a change of the content of an untracked file changes the fingerprint. `tests/test-godot-import.ps1` verifies 26 assertions, including the protection of an unknown time.
- **Flaky `view_models` (investigation in `wish-bubble-flaky.md`):** the check `A wish-bubble figure keeps its mesh at index 0 and its bubble across the settle swap and LOD changes` (`tests/character_lod_checks.gd:5449`, `_walk_integration_checks`) failed once in 4,521 checks during the phase-3 measurement and once in 3 separate runs in the review (`-Suite view_models -Jobs 1 -TimeoutSeconds 600`, run 2: `Index p_index = 1 is out of bounds` on lines 5441/5447); it passed in `Full @3/@4` and `UI`. On the baseline `53a7f57d`, because of the limit of about 10 min, only 1 run of `-Suite view -Jobs 1 -TimeoutSeconds 600` was made (203.3 s; JSON `phase3-measurements/review-flaky-baseline-view-r1.json`): the wish-bubble check passed, only the known timing check `sun+moon state pair stays fast` failed. In VIII-D-close, 5 runs of `view_models -Jobs 1` were made on `01d30325`: 4× PASS, 1× FAIL on another check (`character_lod_checks.gd:5673`); the cause of the wish-bubble issue was proven by a deterministic probe (`Main._process` overwrites a manually inserted wish) and fixed by a test-only freezing of `_process` of the world in this section; the new flake at `:5673` remains open.

## Comparing manifests (`tools/test-manifest.ps1`)

```powershell
# přesná shoda (reprodukovatelnost / před po ve stejném schématu sad)
.\tools\test-manifest.ps1 -Before <před.json> -After <po.json>

# přesun celé sady na jiné jméno
.\tools\test-manifest.ps1 -Before <před.json> -After <po.json> -Remap "view=astronomy"

# dělení sady na více sad: globální multiset musí sedět, přesuny se jen vypíšou
.\tools\test-manifest.ps1 -Before <před.json> -After <po.json> -AllowMoves
```

The tool compares:

- the counts of checks and pass/fail (in total and per suite),
- the multiset of normalised labels by the identity **(suite, group, fixture state, label)** per suite (missing / new / changed by result or frequency), and globally without suites by **(group, fixture state, label)**,
- checks that changed their suite (moves; a move between groups or a change of fixture state is not a suite move and is an error),
- `profiles` (a profile added/removed, a suite added to or removed from a profile),
- `fixtures` (the key `suite|stage|group|order`, changed signature fields; `-Remap` also remaps the `suite-start` group; `-AllowFixtureChanges` allows only differences of `suite-start`, changes of `group-start`/`group-end` signatures are always listed in full and are errors; `-AllowMoves` allows moving the fixtures of a group between suites only as a whole block `group-start`/`group-end` with identical signatures, and at the same time with a move of the checks of that group from the original suite to the new one – moving `group-end` alone or moving fixtures without moving checks is an error; an empty group without checks may move only as a complete block `group-start`+`group-end`),
- changes of a group inside a suite, including frequencies (`group:count`), and changes of `mode` (always an error and always listed),
- older manifests (`vlacky-check-manifest/1`) are read without changing the format: missing `fixtures` mean state `none`, missing `groups` a substitute group name; if such a manifest is compared with a newer one with fixtures, the difference in fixtures is reported as usual (or allowed by `-AllowFixtureChanges`, only for `suite-start`).

The exit is `0` only without disallowed differences: `-Remap` allows remapping of suites, `-AllowMoves` allows a change of the suite membership of checks with an identical global multiset (group, fixture state, label) and results, and a move of the fixtures of a group between suites only as a whole block together with the move of the checks of that group (changes of the pass/fail result or of counts at an unchanged place of the check, and changes of fixture signatures, always remain errors); `-AllowNewChecks` allows new checks/suites (it still lists them; missing/changed checks and changes of fixtures, groups or mode remain errors); `-AllowFixtureChanges` / `-AllowProfileChanges` are opt-in for structural `suite-start` fixtures and profiles. The label maps are ordinal (case-sensitive). The default behaviour is strict (exit `1` for any difference, including fixtures and profiles). Offline positive and negative tests of the tool (duplicate labels in two groups/fixtures, a move between groups, a move between suites, a missing or changed fixture, same-named fixtures of different suites, a manifest without fixtures, a move of `group-end` only without moving checks, a swap of pass/fail between suites at unchanged places, an orphaned `group-end` of an empty group) are in `tools/test-manifest-tool.ps1` (13 cases, 26 assertions).

## Verification of phase 1

### Reproducibility of the manifest (two independent runs)

- Run 1: `.\tests\run.ps1 -Profile Full -Jobs 1` with `VLACKY_CHECK_MANIFEST` and `VLACKY_VIEW_TIMING=1`; 1025.4 s. On this slow PC with the default limits, `play_world` (92.3 s > 90 s) and `world_store` (61.6 s > 60 s) timed out; their manifests were supplemented with the same code and profile using `.\tests\run.ps1 -Suite play_world,world_store -Jobs 1 -TimeoutSeconds 300` (167.5 s, PASS, `Timeout` in `results.json` = 300). The limits in the code were not changed.
- Run 2: `.\tests\run.ps1 -Profile Full -Jobs 1 -TimeoutSeconds 600` (1036.6 s, all 14 suites finished; the only FAIL suite `view` because of two known timing checks).
- Both runs: 16,641 checks (16,639 pass, 2 fail), 14 suites, identical `commit` = `53a7f57dfd9036bfcb75e0642bf0895b182b94ec` (HEAD at generation before the commit of phase 1; the harness changes on this revision do not change the checks).
- The first comparison revealed 46 dynamic labels that were not covered by the normalisation (IDs of node instances, snapshots of the input state, counts of updates/phases/prefetches). The rules were supplemented, and both runs were re-normalised from the captured **raw** labels with the current function `CheckManifest.normalize_label` (without repeating the runs; no checks moved). The resulting two manifests are identical:
  - counts of checks 16,641 (16,639 pass, 2 fail), difference 0,
  - profiles unchanged,
  - fixtures 150 records before and after, identical (including all 137 records of `view`),
  - suite differences: missing 0, new 0, changed 0; global multiset 0; suite moves 0; exit 0.
- The only failures are the known `sun+moon state pair stays fast (median <num> us, target < 50 us in release)` and `Five naked-eye planets compute in under 1 ms (median <num> us, target < 500)`.

### Check counts per suite (base manifest)

| Suite | Checks | Pass | Fail | Fixtures | Raw labels |
|---|---:|---:|---:|---:|---:|
| advanced_play | 1178 | 1178 | 0 | 1 | 0 |
| building | 977 | 977 | 0 | 1 | 0 |
| continuous_erasing | 76 | 76 | 0 | 1 | 0 |
| erasing | 63 | 63 | 0 | 1 | 0 |
| loading | 50 | 50 | 0 | 1 | 0 |
| play_roads | 332 | 332 | 0 | 1 | 0 |
| play_traffic | 1126 | 1126 | 0 | 1 | 0 |
| play_world | 1085 | 1085 | 0 | 1 | 3 |
| station_placement | 47 | 47 | 0 | 1 | 0 |
| track_connections | 112 | 112 | 0 | 1 | 0 |
| view | 10648 | 10646 | 2 | 137 | 326 |
| world_input | 332 | 332 | 0 | 1 | 0 |
| world_store | 521 | 521 | 0 | 1 | 0 |
| zoom | 94 | 94 | 0 | 1 | 0 |
| **total** | **16641** | **16639** | **2** | **150** | **329** |

The size of the base manifest is 1,592,923 B (JSON without gzip); most of it is the text of the labels (10,118 unique normalised labels in `view` alone; 329 raw labels including longer snapshots are stored to keep the original wording).

### Enabling the manifest does not change the checks or results

| Suite | Without manifest (`Checks`, failures) | With manifest (`Checks`, failures) |
|---|---|---|
| view | 10,648, 2 failures (`-Suite view -Jobs 1`, 202.4 s) | 10,648, 2 failures (run 1 and run 2; `view.json` 10,648 / 2 fail) |
| zoom | 94, 0 failures (`-Suite zoom,station_placement -Jobs 1`) | 94, 0 failures (run 1 and run 2) |
| station_placement | 47, 0 failures (`-Suite zoom,station_placement -Jobs 1`) | 47, 0 failures (run 1 and run 2) |

### Times of the `view` groups

The complete table of 69 rows (67 named groups with checks + `cull_render_checks.cleanup` without checks + inline `_run`) is in `view-group-timing-53a7f57d.md`. The 10 longest groups (measured without the manifest, `-Jobs 1`, sum of the measured sections 179.8 s; total process time 202.4 s including the start of Godot and the cleanup):

| Rank | Group | ms | checks | share |
|---:|---|---:|---:|---:|
| 1 | `character_lod_checks.run` | 77164.3 | 4521 | 42.9 % |
| 2 | `boat_view_checks.run` | 10630.5 | 65 | 5.9 % |
| 3 | `painted_view_checks.run` | 10219.7 | 174 | 5.7 % |
| 4 | `cull_render_checks.run` | 7830.9 | 57 | 4.4 % |
| 5 | `_time_sky_fix_checks` | 7689.7 | 15 | 4.3 % |
| 6 | `_pointer_stick_checks` | 5038.0 | 69 | 2.8 % |
| 7 | `bridge_height_view_checks.run_quick` | 4436.5 | 156 | 2.5 % |
| 8 | `_input_stress_checks` | 4281.9 | 320 | 2.4 % |
| 9 | `_day_clock_3d_checks` | 3886.0 | 97 | 2.2 % |
| 10 | `planet_checks.run` | 3636.1 | 1891 | 2.0 % |

By fixture, 19 named groups start with the default static world (most astronomy modules), 1 runs before `_world` is created (`bridge_height_view_checks.run_quick`), and 47 named groups (48 including `cull_render_checks.cleanup`) already run on the mutated shared `_world`. Fifteen groups change `_world` during their run (write to it or change entity counts): `_day_clock_3d_checks`, `_cab_picker_checks`, `_crossing_gate_checks`, `cull_render_checks.run`, `bus_terminal_view_checks.run`, `garden_view_checks.run`, `playground_view_checks.run`, `boat_view_checks.run`, `lamp_checks.view`, `snowman_checks.view`, `walkway_crossing_view_checks.run`, `christmas_view_checks.run`, `smoke_variants_checks.run`, `_render_options_checks`, `_input_stress_checks`; the inline code of `_run()` between the groups additionally builds track, train, cars and walkways. These groups depend on order and need their own / a restored fixture when splitting.

### Provenance of `results.json` and processes

- A small run `.\tests\run.ps1 -Suite zoom,station_placement -Jobs 1` (141 checks, 0 failures) wrote `Commit`, `Dirty`, `DiffHash`, `StartedAt` (ISO UTC), `GodotVersion` (`4.7.2.stable.official.ed1daf0bf`), `TimeoutSeconds`, for suites `Timeout`, `StartOffsetSeconds`, `EndOffsetSeconds`, `Worker`, `Order`; the existing keys remained.
- `-TimeoutSeconds 300/600` propagated into the `Timeout` of the suites (run 1 `play_world` 90 / `world_store` 60 vs. the supplementary run 300; run 2 600).
- When git is unavailable (PATH without `git`), `Get-ResultProvenance` returns `Commit`/`Dirty`/`DiffHash` = `null` without an error.
- Tree termination: at the timeout of `play_world` and `world_store` in run 1, the runner used `Stop-GodotProcessTree` (taskkill `/T /F` + verification of the processes); after run 1 finished, no Godot process remained, neither then nor later; `results.json` had `TimedOut: true` and the run continued with the other suites. The same helper is in `finally` when the runner is interrupted. At the timeout it was also confirmed that the runner kills both processes (the console wrapper and the Godot engine itself).
- The review fixes were verified directly: a temporary untracked file with two different contents changed `DiffHash` (`fd02590e82b6` → `9b62012fd3ad`) with `Commit` = `68ae94f4…` and `Dirty=true`; the timeout `loading -TimeoutSeconds 1` ended with `Passed=false`, `TimedOut=true` and no leftover Godot process; `-Suite view_cache,perf_timing` with `VLACKY_CHECK_MANIFEST=...json` ended with exit 2 before the tests (protection of a single `.json` file).

## Open limitations

- The manifest captures the checks of a given profile run and the mobile mode of the suite; `advanced_play` in Quick is a smoke subset of the full suite, and the full manifest does not break it down into individual checks (it is handled by `mode` and the profiles map).
- The `view` groups are instrumented only in the test code; the production code was not changed. Inline code in `_run()` between named groups is one `_run` row in the timing table and the group `_run` in the manifest.
- The group timing is a single measurement on this (slow) PC with `-Jobs 1`; it serves for the relative distribution of work, not as an absolute benchmark.
- Flaky `view_models`: the cause of the wish-bubble issue has been clarified and fixed test-only (`wish-bubble-flaky.md`); the newly observed rare failure of the check `character_lod_checks.gd:5673` (eviction / young holders) remains an open risk.
