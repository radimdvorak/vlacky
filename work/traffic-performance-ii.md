# Traffic performance II: stages 0 and 1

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

## Open and unverified

- One A7 probe run only (cab, 30 s windows, one APK); the overview was measured on PC only. The per-class scope split is PC-only; A7 estimates apply PC shares to A7 class costs.
- PC numbers drift 1-3 ms between segments (noisy machine); only replay-based and share-based figures are used for conclusions.
- Protocol 2 B−A mean difference (+0.7 to +1.2 ms) is from two pairs; cause not investigated.
- The instrument changed after the A7 APK was built (per-class scope split added to the timed level); the PC data used the final version.
- Moto G73 and a regular fixture were not measured.
