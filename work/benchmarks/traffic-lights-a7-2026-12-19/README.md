# Traffic Lights I — Galaxy Tab A7 profiling (2026-12-19)

Diagnosis only; no production change. Device: Galaxy Tab A7 (SM-T500, Android 12), SDK adb, benchmark package
`cz.vlacky.hra.benchmark` kept installed, one writer at a time, thermal status 0 / battery 26–29 °C in every run.

Sources: `main` 783c0ad4, `feature/traffic-lights` f523e63e (game code = f40161b5), candidate baseline 814f85a2
(game code f523e63e) and candidate 474de118 (`perf/skip-culled-signal-draw`). Harness = `tools/diag/traffic-lights-a7/patches/*-harness.patch`
(`experiments/view3d/tl_a7_bench.gd` + `walk_benchmark.tscn`; feat/base/cand also carry `tl_diag_traffic.gd` and `tl_ablate_traffic.gd`);
APKs built with `tools/android.ps1 -Release -WalkProbe`. Runner: `run-a7.ps1` (plans `plan1/plan7/plan9`), analysis `analyze2.py`, `revision_offsets.py`,
`trace_summary.py`, `export_compact.py`. Raw data (APKs, traces `*.pftrace` 50 MB each, wrapper logs) stay in `%TEMP%\vlacky-tl-a7b`.

Files here: `runs-compact.json` (39 runs: request, installed APK SHA-256, device state, per-window stats, `frame_ms`, compact series),
`window-summary.txt`, `revision-offsets.txt`, `probe-tables.txt`, `trace-*.txt` (Perfetto summaries).

## Validity notes
- p1 windows share one app session; unlit stress vehicles-moving decays (24→22→21→20→17) across later windows (gridlock). Use only the first window of p1.
  p4/p7/p9 are one fresh app launch per window, 24/24 vehicles moving (regular: 7/8), trains/walkers counted in the window.
- The APK differs between groups (harness grew: p1 = first v2 build; p4 = + train distance; p7 = + 2D overlay timing/ablations; p9 base/cand = same harness at 814f85a2/474de118). Hashes per run in `runs-compact.json`.
- `p1`/`p4` windows partly pre-date the 2D draw timing; p4-05..18 were intentionally not run (re-prioritised).
- Probe windows (`*-probes`) are attribution only; probe overhead is large with lights (mean 34.7→42.3 ms) and unlit (30.9→33.5 ms).

## Result in one table (stress overview, fresh, 24/24 moving)
| arm | mean | P95 | >45 ms frames |
|---|---|---|---|
| feat unlit (ctl) | 30.6 | 34.8 | few |
| feat lit (ctl) | 34.3 | 46.0 | 72 (90 % on a light-revision frame) |
| lit, `no_overlay_redraw` (only `refresh_signal_visuals` suppressed) | 33.3 | 38.0 | 4, none at a change |
| lit, `no_live_sync` (3D lens rig only) | 34.1 | 46.1 | 67 |
| lit, `hide_lights` (posts+rig hidden) | 33.9 | 46.3 | 68 |
| lit, `no_ped_blocks` | 33.8 | 46.4 | 62 |
| lit, `walkers=0` | 31.6 | 41.6 | fewer revisions (105→77) |

The 2D signal overlay `_draw` runs on every revision-change frame while the 3D view is active: 86–88 draws per 40 s, 11.0–13.5 ms each, offset ±1 frame ≈ normal.
Candidate 474de118 A/B (p9): see `window-summary.txt` (lit overview P95 47.8/47.6 → 38.4/38.5; lit cab 47.3/47.4 → 39.6/39.8; unlit overview 34.9 → 35.7; regular lit 31.6 → 31.2).
Residual lit−unlit with the fix ≈ +2.4 ms mean (signal controller + pedestrian-signal logic, not yet split without probe inflation).

## Perfetto (non-root, Android 12; `perfetto-a7.cfg`)
Game thread (GLThread) runs 98 % of the 45 s window, runnable-wait ≈ 0.3 s, big cores only (cpu4–7), cores at 2016 MHz while it runs; no thermal/frequency drop.
Limitations: no GPU counters/render-thread slices from Godot, no app-level atrace markers, sys_stats cpufreq/thermal pollers unsupported on this perfetto, viewport GPU time reads 0 (unavailable).
