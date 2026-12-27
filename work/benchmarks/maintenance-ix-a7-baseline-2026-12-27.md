# Galaxy Tab A7 whole-frame baseline (705101de) and S2 playground ABBA

Machine-readable data: [maintenance-ix-a7-baseline-2026-12-27.json](maintenance-ix-a7-baseline-2026-12-27.json).
Device: SM-T500 (Android 12, Adreno 610, OpenGL ES / Compatibility). Benchmark package kept installed on every run; the normal game and its saves were not touched. Moto G73 was not connected and is not measured.

## Clean baseline (probes off, FrameGuard off, 60 s windows, steady from 10 s)

Stress fixture: 32 cars, 5 trains. Vehicles were explicitly moving in every window (cars 97–101k map units, trains ~18k in 60 s).

| View | Mean | P50 | P95 | P99 | Max | Frames | Steady mean | Steady P95 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| 3D `near` (1024×614, shadows off) | 41.86 | 41.06 | 55.06 | 59.08 | 95.9 | 1434 | 40.82 | **47.43** |
| 3D `cab` (1600×960, shadows on) | 44.92 | 42.68 | 58.72 | 66.78 | 122.1 | 1336 | 43.92 | **57.11** |
| 2D `map` | 31.28 | 31.01 | 37.76 | 48.93 | 202.6 | 1919 | 30.45 | **35.80** |

All ms. Steady = frames after 10 s (cold entry excluded). The 3D stress views stay above the A7 limit of 40 ms in steady state; the 2D map is inside it. Cab 5 s-bin P95 is flat-to-good at 10–40 s (41.6–47.3 ms) and degrades late (55.5–61.8 ms at 45–60 s); near bins stay in a 39.7–54.0 ms band. Battery temperature rose 24.0 → 26.0 °C over the session.

## Attribution (same windows, CpuProbe scopes on)

Probe overhead (steady): near mean +5.29 ms, P95 +11.63 ms; cab mean +6.60 ms, P95 +4.07 ms. Render phase barely moves, so the frame is CPU-update bound. Instrumented medians (upper bounds):

| Scope (median ms) | near | cab |
|---|---:|---:|
| `traffic.process` (of which `traffic.advance`) | 15.73 (13.39) | 24.02 (20.55) |
| `view.sync` (of which `view.payloads`) | 10.38 (5.15) | 10.45 (5.13) |
| `train.process` | 3.29 | 3.25 |
| `controller.camera` / `controller.model_lod` | 0.12 / 0.03 | 0.26 / 0.03 |
| recorder rest | 6.80 | 6.92 |

In cab the median frame runs **2 traffic substeps**: one slow frame triggers a second substep, and hitch-summary follow frames are dominated by `traffic.advance` catch-up. A recurring 122–131 ms cab frame at t≈22.6 s has 75.66 ms in model LOD in the instrumented run. The cause within that scope remains open.

## S2 playground isolation and Stage C ABBA

Ordinary gameplay frame sampler, probes off, 30 s `map` windows, steady from 10 s. The separate R5 debug run is outside ABBA. A = base APK (705101de, SHA-256 `eeac23c7…38c6`), B = patched APK (e97b16bf, `90bced3c…4f63`), order A1 B1 B2 A2. Swing motion ~30.1 rad and carousel motion ~21.6 rad in all arms; activity check passed in every arm.

| Arm | Steady mean | Steady P50 | Steady P95 | Steady P99 | Steady `main_update` |
|---|---:|---:|---:|---:|---:|
| A1 (base) | 32.70 | 30.92 | 63.61 | 72.55 | 24.34 |
| B1 (patched) | 30.61 | 30.48 | 36.23 | 39.95 | 22.23 |
| B2 (patched) | 30.46 | 30.37 | 36.30 | 38.98 | 22.16 |
| A2 (base) | 32.78 | 31.05 | 64.15 | 72.52 | 24.39 |
| Idle A (no playgrounds) | 29.93 | 29.95 | 35.77 | 38.80 | 21.75 |
| Idle B (no playgrounds) | 29.89 | 29.88 | 35.84 | 39.92 | 21.72 |

Predeclared gate: active medians better with mean −≥1.5 ms or P95 −≥10 ms; idle regression ≤ +0.5 ms mean / +2 ms P95. **Result: PASS** — active mean −2.20 ms, P95 −27.61 ms (tail collapses to idle level), idle Δmean −0.04 ms / ΔP95 +0.07 ms. Steady P99 is 72.5–72.6 ms in A and 39.0–40.0 ms in B. In B, whole-window P95 is 44.84–47.99 ms. Full-window maxima across the four S2 arms are 201–245 ms. Timestamps for the maxima and counts above 40 ms are unavailable in this summary. The swing and carousel counters cover all 30 s.

What changed: `PlaygroundArt.draw` now records the static prefix (ground, trees, fixed toys in sorted order) once per [season, Christmas, lit] state and replays the triangles via `BatchCanvas.append_recorded`; swing ropes/seat and carousel seat stay live in the same order. Cache bounded by the visual state itself (≤16 keys). Exact-triangle checks for all 4 seasons × Christmas on/off × lit on/off are in `tests/playground_checks.gd`.


Targeted tests: `play_world` PASS (1198 checks including the 3 new exact-triangle checks), `view_cache` PASS (192 checks, culling). Full profile was not run; integration gate is the lead's.

Idle definition: the gameplay stress map without playgrounds under the same recorder. No fixture switch exists for present-but-still playgrounds; the proxy proves no regression when the playground path is unused, and the active arms cover the used path.

## Verification and provenance

Every run carries provenance `verified`. Base APK SHA-256 `eeac23c71be2fb776cce0eb403027cfdd449ba4b31fc090728b14050895738c6` (source 705101de, clean); patched APK SHA-256 `90bced3c3cfa0ffb8918aa7ae6a97597582a0f128f82a23cbdb13fcb940b4f63` (source e97b16bf, clean). Godot 4.7.2.stable. `-ReuseInstalled` verified the installed APK hash before every repeated run.

Commands (device id omitted):

```powershell
tools/experiment-3d-android.ps1 -Fixture stress -Profile hitch_gameplay -Device <id> -KeepInstalled -NoScreenshots -FrameGuard off -MeasureSeconds 60 -SteadyFromSeconds 10 -HitchThreshold 45 -HitchViews both -HitchNoProbes -TimeoutSeconds 900
tools/experiment-3d-android.ps1 -Fixture stress -Profile hitch_gameplay -Device <id> -KeepInstalled -NoScreenshots -FrameGuard off -MeasureSeconds 60 -SteadyFromSeconds 10 -HitchThreshold 45 -HitchViews both -TimeoutSeconds 900 -Apk <built.apk> -ReuseInstalled
tools/experiment-3d-android.ps1 -Fixture stress -Scenario S2 -PeopleViews map -Device <id> -KeepInstalled -NoScreenshots -FrameGuard off -MeasureSeconds 30 -SteadyFromSeconds 10 -TimeoutSeconds 900 -Apk <arm.apk> -ReuseInstalled
```

## Gaps

- Automation measures AI traffic (fixed near camera; train cab). Manual Free Drive — player-driven car/bus/truck, obstacle grid, tilt wheel — is not exercised by these fixtures and needs its own on-device run. The cab numbers here are **not** Free Drive evidence.
- The baseline 3D runs use FrameGuard off at fixed size. The [integration report](../maintenance-ix.md#integrated-a7-with-production-frame-guard) records a separate guard-on run.
- Shader compilation on disk-cold entry and directional-atlas allocation still need isolated measurements.
- Moto G73 was not connected.

## Follow-up

Use the LOD probe split and first-use timing described in the [Maintenance IX report](../maintenance-ix.md#c-current-whole-frame-measurements). For sustained traffic cost, quantify the contribution of the second substep in identical cab windows before experimenting with scheduling. Preserve simulated elapsed time, the existing step size and gate/reservation behavior in any future comparison.
