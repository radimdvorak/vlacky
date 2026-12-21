# Traffic performance II: stages 0 to 3

Branch `perf/traffic-ii` (base `ebd32991`). No production code changed in these stages; `scripts/` is untouched. Data: [stage 0](benchmarks/traffic-performance-ii-stage0-2026-12-20.json), [stage 1](benchmarks/traffic-performance-ii-stage1-2026-12-21.json). Harness: `tools/diag/traffic-performance-ii/` and `experiments/view3d/traffic_ii_bench.gd`, `traffic_instrument.gd`.

## Stage 0: A (474de118) vs B (ebd32991), Galaxy Tab A7

Arms built from local commits on top of each revision (diag harness `788d9262` `cand-harness.patch`, which applied to both without adaptation). Each arm launched with its own `performance_android.ps1` / `experiment-3d-android.ps1`; installed APK SHA-256 verified for every run. Order A,B,B,A. Battery 26.5-28.0 °C. All 24 road cars moved in every protocol 1 window (train travel 12,082-12,246, 75 signal changes in each).

| Protocol | View | A P95 (two runs) | B P95 (two runs) | A mean | B mean |
|---|---|---|---|---:|---:|
| 1: `stress_with_signals`, guard off, 1280×768, 30 s fresh | cab | 40.54, 40.62 | 41.23, 40.06 | 34.35 | 34.94 |
| 1 | overview | 39.20, 38.05 | 38.57, 38.19 | 34.11 | 33.91 |
| 2: hitch stress (32 cars, no lights), guard on, daylight pin, 60 s | cab | 44.00, 45.22 | 48.34, 45.36 | 37.47 | 38.44 |

Protocol 1 full rows (mean / P50 / P95 / P99 / max / share >40 ms) are in the JSON. Examples, cab: A 34.23 / 34.03 / 40.54 / 48.02 / 74.3 / 6.3 % and B 35.11 / 34.95 / 41.23 / 51.47 / 78.7 / 8.2 %. Protocol 2 settled (frames after 15 s, guard level 2, 1120×672): A 42.37, 43.70; B 44.18, 43.68.

**Verdict.** The 40 vs 44 ms gap is mostly setup, high confidence: on the old code `474de118` protocol 2 gives P95 44.0-45.2 ms (settled 42.4-43.7), the same as the planetarium main numbers (43.5-44.4), while the same code in protocol 1 gives 40.5-40.6. Protocol 2 differs in fixture (32 cars, no lights), guard on with its first-15-s transient inside the window, 60 s, and the viewport. Drift since 474de118: protocol 1 P95 is equal within the run spread on both arms (cab B−A +0.06 ms, overview −0.24 ms), and today's A arm is 0.9 ms above the 2026-12-18 cab reading (39.6-39.8), inside the between-run spread. Protocol 2 shows B about 1 ms slower in mean (+1.22 and +0.72 in the two pairs, +2.6 %) and 0.9 ms in settled P95; protocol 1 cab shows +0.59 ms mean. This is a small cab-only regression signal of unknown cause (medium-low confidence, two pairs). The current P95 of the lit stress cab is 40.1-41.2 ms, so it is still about 0-1 ms over the limit. No foreign run was detected between my windows (no lock wait logged; runs contiguous); the one gap (23:55-23:59) is my own, a foreign run in it cannot be excluded.

## Stage 1: attribution

`traffic_instrument.gd` is a subclass of `road_traffic.gd` that the benchmark swaps in with `set_script`; every override calls `super` unchanged. When it is not installed the production class runs untouched (zero cost by construction). `count` = call counters, per-frame record, per-car-step class and one timer per car step; `timed` adds a timer around ~37 methods (inclusive).

**Inertness (PC).** Separate processes, same seeds, 3,000 seeded-delta frames in the stress_with_signals world (24 cars all moving, 203 signal changes): the SHA-256 of the full traffic state matched at the start and at 12 checkpoints for off, off (repeat), count and timed. Overhead, replay with traffic-only timer, one pass per frame: off 2.72 ms, count 3.28 ms (+21 %), timed 3.46 ms (+27 %) per frame on PC. A7 live whole-frame mean: off 34.96, count 35.45 (+0.49 ms), timed 38.61 (+3.65 ms; the timed A7 build was the first version without the per-class scope split).

**Where the time goes.** A7 count windows: road traffic 13.35 ms of a 35.45 ms frame (about 37 %); PC 4.2-4.9 ms of 11-13 ms. Car steps by class (A7 / PC cab / PC overview share of steps; A7 ms per frame):

| Class | A7 steps/frame | A7 share | PC share | A7 ms/frame |
|---|---:|---:|---:|---:|
| near junction | 5.46 | 22.8 % | 21 % | 2.74 |
| free straight (fast-path population) | 5.75 | 24.0 % | 29 % | 1.98 |
| on rail crossing zone | 2.23 | 9.3 % | 9 % | 1.69 |
| leader within reach | 2.84 | 11.8 % | 9-10 % | 1.38 |
| zebra / signal / rail / bus-stop limit | 3.17 | 13.2 % | 13-14 % | 1.06 |
| turning in junction | 3.52 | 14.7 % | 15 % | 0.72 |
| pose refused (spacing) / idle | 1.03 | 4.3 % | 1-4 % | 0.28 |

81 % of free-class steps do not change speed. No bend ahead and no overtaking occurred in this world. Grid spacing: 27.5 queries per frame, mean 5.0 candidates (max bin 9-12), 2.0 exact checks per frame. Junction hold results per frame: none 14.1, give way 3.5, owned 1.7, own 0.26, free 0.19.

**Substep distribution.** A7 (1,717 frames in the off windows, 1,625 in count/timed): every delta was between 25 and 50 ms, i.e. one 1/20 pass; 11 frames (0.64 %) ran 2 passes, all directly after a >50 ms frame (mean 57.5 ms vs 35.0 ms for 1-pass frames); no frame took 16.7-25 ms. PC 2000×1200 (11-13 ms frames): 1 pass except 0.04-9 % of frames (varies by segment) with delta 16.7-25 ms (19 ms vs 12 ms frame time when 2 passes). Note: a delta just above 1/60 already doubles the passes on 60 FPS devices (`ceil(delta * 60)`).

**Ranked candidates** (ms per frame; A7 timed numbers contain about 1.3 µs timer cost per call; estimates are labelled, never added and never used to adjust data):

| Rank | Candidate | A7 measured | PC measured | A7 estimated saving |
|---:|---|---|---|---|
| 1 | (c3) crossing queries `on_crossing`, `_crossing_limit`, `_crossing_clear` by per-edge precondition | 4.50 (95 calls, 351 block visits per frame) | 1.2-1.4 | 1.1-1.8 (overlaps b) |
| 2 | (b) fast path for free-flowing cars | class 1.98 | class 0.77-0.93 | 0.6-0.9 |
| 3 | `clear_cars_grid` per-query overhead | 2.01 (66 µs per 5-candidate query) | 0.6-0.7 | 0.3-0.6 |
| 4 | (d) signal demand cadence (behaviour change) | `_step_signals` 1.84, demand 1.42 | 0.57-0.68 | 1.0-1.3 |
| 5 | (c2) static geometry memo `_trim`, `_bend_speed`, `_plan_speed` | 0.91 | 0.32-0.37 | 0.4-0.55 |
| 6 | per-substep infrastructure (ped blocks, grid, lead index, car indexing) | 1.41 | 0.42-0.47 | 0.3-0.6 |
| 7 | (a) substep hysteresis | 11 two-pass frames of 1,717 | 0.04-9 % frames | 0.09 mean, no P95 effect |
| 8 | (c1) per-car Dictionary allocation | 24 literals + 3 results per frame × 0.28 µs | negligible | <0.02 |

In the PC timed per-class split a free step spends 30 % in `clear_pose` (spacing, must stay), 12 % `_crossing_limit`, 9 % `_cruise_speed`, 8 % `_ped_signal_limit`, 7 % `on_crossing`, 5 % `_junction_hold`, 3 % `_trim`, 2 % `_leader`, 1 % bus stop; about 24 % is the `_advance` body, `car.pose()` and `refresh_visual()` plus timer cost.

## Stage 2: exact traffic optimisations (PC only)

One change per commit on `perf/traffic-ii`, each behind a switch of `RoadTraffic` (`opt_*`, in the style of the `idx_*` flags) where it can be switched, each with the same answers as before. The A7 was not used in stage 2; stage 3 does the A7 A/B/B/A.

**Review fixes.** Three rounds on the straight-edge bend bypass of c2, then dropped. Round 1 (`eb29a332`) found a sub-unit kink the whole-unit sampling missed (road (100,300), (240.25,300), (240.25,300.25), (240.5,300.25), (500,300.25), progress 84.5: original cap 35.7 u/s, memo INF) and rebuilt the certificate from baked chord offsets; round 2 (`514b5c3a`) found that Godot sums its distance cache in float32, so rebuilt offsets can drift past a narrow spike (points every 2 units, a slow lift, a 0.004 hop at float32 offset 2048.0; progress 1992.0, cap 35.73) and changed to a padded segment-direction certificate; round 3 found float32-flattened chords versus interpolated cached tangents (road (0, 67108856) -> (169, 67108864) -> (225, 67108864) with a junction at the middle point: a car at progress 0 on the 56-unit clipped edge gets 205.6 u/s from the full calculation, the memo gave INF) and showed the pad is only heuristic. Per the workflow (recurring edge cases: simplify and remove the state) `_edge_straight`, `_straight_edges`, `_straight_serial` and the bypass line are gone and `_bend_speed` is the base logic again; only the exact `_trim` cache stays in `opt_static_memo`. The three roads are kept in `_static_geometry_memo` as plain bend-limit regression checks. Removing the bypass costs about 2.8 points of the 4.3 % in-process saving of c2 (trim cache alone: -1.4 % and -1.5 % on the stress fixture, bypass and cache together -4.3 % on `c3908255`); replay A/B of the two commits with identical hashes was inside the PC noise (stress median 3,923 vs 3,773 us, regular 1,521 vs 1,423 us, min 3,410 vs 3,499 and 1,338 vs 1,306). The review rounds also hardened the tests: a turning car swept reservation versus a full scan in the grid check, a positive occupied-again check for the restored crossing, the zebra-link shortcut compared in `play_roads`, and `_fast_path_stores_at_reach` with a live reservation held by a second car that is advanced first, so the fast path cannot be masked by the owner reclaiming the junction (a fast path that clears `_owners`, or a reach shifted by 20 units, fails it).

**Parity.** `tools/diag/traffic-performance-ii/pc-replay.ps1` drives the frozen benchmark world with 3,000 seeded frames (1- and 2-pass deltas) and hashes the full traffic state (cars, owners, signal states, gates, trains, walkers) at the start and every 250 frames. The hashes of `stress_with_signals`, `regular_with_signals`, `stress_no_signals` and `regular_no_signals` are identical to the stage 1 base (`0f0f6d6b`) after every commit; the reference hashes are in `work/benchmarks/traffic-performance-ii-stage2-2026-12-21.json`. The replay is independent of the camera, so cab and overview give the same traffic time; one live pair of cab/overview runs was inconclusive (base-to-base drift 3.6 -> 4.7 ms is larger than the effect).

**Per commit** (median of three interleaved rounds, traffic microseconds per frame, replay with mixed passes; the in-process column alternates the switch frame by frame at one pass per frame, which cancels machine noise):

| Commit | Change | Replay stress | Replay regular | In-process on/off |
|---|---|---:|---:|---:|
| `0f0f6d6b` | base | 4,075 | 1,317 | - |
| `ed4c3d85` c3 | position cells before `on_crossing` / `_crossing_obstacle`, range test before `_in_block` in `_crossing_limit`, zebra-link test before the aspect in `_ped_signal_limit` | 3,837 (-4.3 %) | 1,247 (-4.5 %) | -4.1 % (cells alone -1.2 %) |
| `b3c04df9` b | far from the junction `_advance` stores the HOLD_NONE state itself; `_ped_signal_limit` asked only on edges that carry a link (set collected once per step) | 3,786 (-5.5 %) | 1,234 (-5.6 %) | -1.9 % |
| `dbd6727c` grid | `_clear_cars_grid` works out lane and spacing only inside `near_sq`, inline detached test | 3,670 (-8.4 %) | 1,229 (-5.9 %) | about -2.5 % (temporary switch) |
| `89d49637` c2 | `_trim` answers from its cache first; `_bend_speed` skipped on edges whose road heading stays within 0.005 rad (the bend bypass was dropped again after review round 3, see Review fixes; the trim cache stays) | 3,549 (-12.8 %) | 1,210 (-8.0 %) | -4.3 % with the bypass, -1.4 % trim cache alone |
| `2861b078` infra | `signal_aspect` reads one arm without building the aspects array | 3,579 (-12.2 %, noise) | 1,222 (-7.5 %) | about -1.3 to -1.8 % |

The series runs were taken in two sets of interleaved rounds (the base is the same checkout in both); the medians of the second set are used for the last two rows. Replay absolute numbers drift 5-20 % between sessions on this PC, so only same-set comparisons count. Expected effect on the A7: the saved work is GDScript call and lookup overhead, which scaled by 3.4-3.8x from PC to A7 in the stage 1 timed tables; a 12 % cut of the 13.35 ms traffic share would be about 1.6 ms of the 35.5 ms frame. That is an estimate until stage 3 measures it.

**Why the position cells gain little.** The stress fixture holds 14 crossing blocks and 16 rail crossings on four long roads, so the block bounds and the 110-130 unit search disks cover about half of the road length; the cells still skip those calls, but in-zone cars (about a third of the steps) need the exact tests anyway.

**New checks** (existing suites): `play_traffic` `_crossing_query_shortcuts` (first and second crossing, road removal, save and restore, a parked train at four offsets; position cells and zebra-link shortcut equal the full searches), `_static_geometry_memo` (remembered trims and bend speeds equal the freshly worked out ones across two layouts with stale values injected and across a traffic light; gentle 0.03 rad bend included), pose-level grid versus scan comparison inside `_traffic_index_equivalence`, whose two worlds now also switch `opt_crossing_queries`, `opt_free_fast_path` and `opt_static_memo`; `play_roads` `_free_fast_path_equivalence` (lit crossroads with a linked zebra, link removed and laid again, skips on and off give identical states) and `_signal_aspect_lookup`. The crossing, fast-path, static-memo and aspect checks were each made to fail by mutating the code under test (stale cells, always-skip, stale trim cache, wrong aspect; the straight-edge cache and bend threshold of the dropped bypass were mutation-tested as well); the pose-level grid comparison was not mutated.

**Not done / dropped.** No candidate was dropped for parity or test failure. Left out on purpose: (a) hysteresis and (c1) Dictionary allocation (data say negligible), #4 signal-demand cadence (behaviour change, owner approval needed). Not attempted because they are not exact or not cheap: the per-substep pedestrian block rebuild (depends on walker positions every substep), `_publish_signal` (compares a freshly built state; its skip key is fragile), an `on_crossing` memo per car and substep (about 20 of 44 calls would hit; the key costs about as much as the cells path). What remains per PC timed frame after stage 2: `_step_signals` about 12 % (demand 8.5 %), `clear_pose` about 22 %, `on_crossing` about 10 %.

## Stage 3: verification

Result of record: the A7 re-run on the final code (review round 3 dropped the bend bypass; `6b46da98`). The first series, on `eb29a332` with the bypass, is kept below as history.

**Final code, `6b46da98`.** `tests/run.ps1 -Profile Full` once: 19,006 checks, 0 failed suites, 210 s, provenance verified (`Dirty=False`, `TreeChangedDuringRun=False`). Hash parity on the 4 fixtures (3,000 replay frames, 12 checkpoints each) is identical to the base; `-Suite play_traffic,play_roads`: 1,139 and 704 checks.

**A7 A/B/B/A** (Galaxy Tab A7, `R9TR30LB53J`, `-KeepInstalled`, SDK adb, adb lock respected; one foreign lock before the series, none between windows). A = `0f0f6d6b` (production code identical to `ebd32991`), APK SHA-256 `576e71a0619c3dda96b89453db50973e4d7d62d0121efb88bf18439fcb2c7cec`; B = `6b46da98`, APK SHA-256 `8da89bfba6eda616ed192cbb802d44cfadc2bc412eb50aeb20eaeb3c6b95ed74`, built from a local commit with the benchmark entry patch (`8db5de51`). Protocol 1: 1280x768, guard off, fresh fixture, 30 s windows, probes off, lit stress; regular view not re-measured (31 ms P95 in the first series, far from the limit). Every window had the expected APK hash, all 24 road cars moved, 75 signal changes, road distance 29,800-30,430 and train distance 12,060-12,240 units.

| Window | Side | Mean | P50 | P95 | P99 | Max | > 40 ms | Moving | Battery C |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| stress cab 1 | A | 34.60 | 34.53 | 40.34 | 43.39 | 55.79 | 6.0 % | 24/24 | 26.5-26.5 |
| stress overview 1 | A | 34.01 | 34.03 | 38.88 | 51.19 | 72.86 | 3.3 % | 24/24 | 26.5-27.0 |
| stress cab 2 | B | 33.55 | 33.56 | 39.35 | 42.09 | 53.08 | 3.0 % | 24/24 | 27.0-27.0 |
| stress overview 2 | B | 32.67 | 32.97 | 36.92 | 39.66 | 63.04 | 0.9 % | 24/24 | 27.0-27.5 |
| stress cab 3 | B | 33.57 | 33.59 | 39.56 | 46.82 | 69.62 | 3.8 % | 24/24 | 27.5-27.5 |
| stress overview 3 | B | 32.78 | 33.08 | 37.12 | 40.07 | 55.19 | 1.2 % | 24/24 | 27.5-27.5 |
| stress cab 4 | A | 34.74 | 34.69 | 40.36 | 51.29 | 66.99 | 6.0 % | 24/24 | 27.5-28.0 |
| stress overview 4 | A | 33.97 | 34.37 | 38.31 | 42.34 | 55.61 | 1.6 % | 24/24 | 28.0-28.0 |

Per view (mean of the two windows of a side):

| View | A mean / P95 | B mean / P95 | Over 40 ms (A -> B) | Verdict against P95 <= 40 ms |
|---|---:|---:|---:|---|
| stress cab | 34.67 / 40.35 | 33.56 / 39.45 | 6.0 % -> 3.4 % | met by about 0.5 ms (windows 39.35 and 39.56); A did not meet it |
| stress overview | 33.99 / 38.59 | 32.73 / 37.02 | 2.4 % -> 1.0 % | met, margin about 3 ms |

B is about 1.1 ms lower in mean and 0.9 ms lower in cab P95 than A (1.6 ms in overview P95); dropping the bypass cost about 0.4 ms of cab P95 against the first series (39.1 -> 39.45), in line with its roughly 0.1 ms per PC frame x 3.5 estimate. The cab margin is thin: both B windows are within 0.6 ms of the limit and the device warmed from 26.5 to 28.0 C during the series.

**History: first series on `eb29a332` (bypass in).** Full 18,992 checks, 0 failed suites. Per view P95 A -> B: stress cab 40.62 -> 39.11, stress overview 38.87 -> 37.26, regular overview 31.00 -> 31.33.

| Window | Side | Mean | P50 | P95 | P99 | Max | > 40 ms |
|---|---|---:|---:|---:|---:|---:|---:|
| stress cab 1 | A | 34.78 | 34.74 | 40.88 | 46.35 | 57.08 | 7.5 % |
| stress cab 2 | B | 33.48 | 33.51 | 39.34 | 42.29 | 53.60 | 3.2 % |
| stress cab 3 | B | 33.38 | 33.51 | 38.88 | 41.64 | 54.09 | 2.7 % |
| stress cab 4 | A | 34.62 | 34.60 | 40.37 | 45.92 | 57.66 | 6.0 % |
| stress overview 1 | A | 34.46 | 34.47 | 39.32 | 56.44 | 83.40 | 3.6 % |
| stress overview 2 | B | 32.73 | 32.68 | 37.70 | 44.63 | 76.87 | 1.9 % |
| stress overview 3 | B | 32.71 | 33.00 | 36.82 | 42.83 | 72.61 | 1.5 % |
| stress overview 4 | A | 33.81 | 33.92 | 38.42 | 42.84 | 52.48 | 2.3 % |
| regular overview | A | 27.11 | 27.37 | 31.00 | 32.28 | 41.74 | 0.1 % |
| regular overview | B | 27.13 | 27.36 | 31.33 | 32.62 | 54.09 | 0.3 % |


**Moto G73.** Not measured: the SDK `adb devices` listed only the A7 (no `adb connect`). Its limit would be 33.3 ms.

**Hysteresis.** Measured and dropped: on the A7 11 of 1,717 frames (0.64 %) were two-pass, all after a frame over 50 ms; about 0.09 ms mean effect, no P95 effect.

Raw run JSON: `work/benchmarks/traffic-performance-ii-stage3-2026-12-21-runs/` (first series) and `...-rerun-runs/` (final), summary `work/benchmarks/traffic-performance-ii-stage3-2026-12-21.json` (block `final`), analysis `tools/diag/traffic-performance-ii/analyze_stage3.py`.

## Open and unverified

- Stage 0/1: one A7 probe run only (cab); the per-class scope split is PC-only; A7 estimates apply PC shares to A7 class costs.
- PC numbers drift 1-3 ms between segments (noisy machine); only replay-based and share-based figures are used for conclusions.
- Protocol 2 B−A mean difference (+0.7 to +1.2 ms) is from two pairs; cause not investigated.
- The instrument changed after the A7 APK was built (per-class scope split added to the timed level); the PC data used the final version.
- Moto G73 was not measured (not connected).
- The live PC pair was inconclusive because of machine drift.
- Stage 3: two windows per side per stress view; the cab margin to 40 ms (about 0.5 ms) is thin and the device warmed by 1.5-2.5 C during each series. The regular view was not re-measured after the bypass was dropped.
