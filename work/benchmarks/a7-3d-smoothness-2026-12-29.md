# Galaxy Tab A7 3D smoothness (Track 1: A2 + A2b + A3) — 2026-12-29

Device: **Samsung Galaxy Tab A7 (SM-T500)**, Android 12, Adreno (TM) 610, OpenGL ES (`gl_compatibility`).
Godot `4.7.2.stable.official.ed1daf0bf`, base revision `a559783a50ea057c6e76140ad5787cb3cb002251`.
Benchmark package kept installed (`-KeepInstalled`, explicit `-Device`); provenance `verified` on every device run. All `car_distance_world > 0` and `train_distance_world > 0`. Full numbers: [a7-3d-smoothness-2026-12-29.json](a7-3d-smoothness-2026-12-29.json).

## Branches and changes

- **`perf/a7-3d-smoothness`** (lossless, zero intended visual change):
  - `1f9d5b35` (**A2**):
    - Prewarm open-door templates (`bus_open_mesh` / `bus_door_leaf_mesh`) for live buses during `WorldView.rebuild()` (`lod_templates`), leaving `ModelLOD.vehicle()` lazy for arbitrary new colors.
    - Replace over-tessellated Godot `CylinderMesh`/`SphereMesh` scenery primitives with exact low-poly `ArrayMesh`es: `blade` (`16 → 4` tris), `pebble` (`25 → 15` tris), `cone` (`40 → 16` tris with bottom cap and two-tone gradient), `bloom` (`80 → 24` tris), far `shrub` LOD 2 (`48 → 24` tris).
    - Drop hidden `trunk` top cap (`30 → 24` tris) and interior `fieldtile` sides (`32 → 26/24` tris, keeping outer border skirts via `_ground_skirt`).
    - Switch `FieldCrops` far stalks (`> 11 m`) from 6-tri spindles to 3-tri tapered pyramids (`136.8k → 68.4k` tris in `village cab`).
    - Merge non-HLOD static MultiMeshes (`groundtile`, `fieldtile`, `slab`, `wash`, `shrub`) into `2×2` super-chunks in `Scenery._flush()` without mutating `_batches` or the chunk cache.
  - `4335aef4` (**A2b**):
    - Batch painted ground shadow tiles (`ground_shadows.gd`) into `<= 2048×2048` L8 atlas pages (`1` draw call per day/dusk mask set instead of ~185 separate `MeshInstance3D` draw calls in `town overview`), keeping the per-tile `Image` cache and identical UV math.
  - `c415ccf5` (**harness fix**):
    - `experiments/view3d/tablet_entry.gd:719` had `comparison.hlod_groves = false` for `gameplay`, `hitch_gameplay`, and `drive_preset`, so `comparison.gd:323` forced `opts.hlod_distance = 0.0` (forest HLOD OFF) in all prior Android `gameplay`/`drive_preset` runs. Enabling it measures true in-game behavior (`hlod_distance = 55.0`).
- **`exp/a7-3d-look-tradeoffs`** (separate optional A3 experiment, Adreno 610 Android only):
  - `83b6fbc9` (**A3**): disable locomotive cab `1.25×` still-sharpening (`1600×960 → 1280×768`), pull `hlod_distance` `55 → 38 m`, tighten `FieldCrops` far range/density (`42 → 26 m`, `THIN_FROM 16 → 11 m`, `THIN_LEAST 0.5 → 0.35`).
  - `b1e7938a`: same 2-line `tablet_entry.gd` HLOD harness fix.

## Stress cab recurring hitch (eliminated in A2)

| Run | Worst frame | Max `lod_ms` (60 s) | Draws | Prims |
|---|---:|---:|---:|---:|
| Baseline (`a559783a`, t=22.65 s) | 133.5 ms | **74.6 ms** (11 LOD changes) | — | — |
| **A2 (`1f9d5b35`)** | **99.0 ms** | **4.9 ms** | 294.6 | 154k |

## True in-game results (HLOD ON — matches production game)

Target on Samsung Galaxy Tab A7: whole-frame **P95 ≤ 40 ms**. Each cell states P95, viewport, HLOD state, draws, and prims so matched vs non-matched comparisons remain explicit.

| World / view | Baseline *(HLOD `off`)* | A2b *(lossless, HLOD `55 m`)* | A3 *(Adreno 610, HLOD `38 m`)* |
|---|---|---|---|
| `town overview` | 41.3 ms · `1120×672` · HLOD `off` · 646d · 425k | **38.79 ms** ✅ · `1280×768` · HLOD `55 m` · 401d · 239k | **38.09 ms** ✅ · `1280×768` · HLOD `38 m` · 408d · 220k |
| `town cab` | 42.0 ms · `1600×960` · HLOD `off` · 371d · 305k | 40.19 ms · `1600×960` · HLOD `55 m` · 279d · 196k | **29.48 ms** ✅ · `1280×768` · HLOD `38 m` · 278d · 157k |
| `town driver` | 34.5 ms · `1088×653` · HLOD `off` · 336d · 227k | **32.25 ms** ✅ · `1280×768` · HLOD `55 m` · 255d · 158k | **30.61 ms** ✅ · `1280×768` · HLOD `38 m` · 257d · 143k |
| `village overview` | 50.0 ms · `1280×768` · HLOD `off` · 608d · 418k | **36.47 ms** ✅ · `1280×768` · HLOD `55 m` · 365d · 227k | **35.32 ms** ✅ · `1280×768` · HLOD `38 m` · 373d · 209k |
| `village cab` | 55.2 ms · `1600×960` · HLOD `off` · 418d · 385k | 50.37 ms *(p50 33.65)* · `1600×960` · HLOD `55 m` · 301d · 236k | **31.43 ms** ✅ · `1280×768` · HLOD `38 m` · 291d · 167k |
| `village driver` | 35.8 ms · `1280×768` · HLOD `off` · 407d · 269k | **32.36 ms** ✅ · `1280×768` · HLOD `55 m` · 305d · 179k | **30.66 ms** ✅ · `1280×768` · HLOD `38 m` · 309d · 148k |
| `waterside overview` | ~44.0 ms · `1280×768` · HLOD `off` | **39.80 ms** ✅ · `1280×768` · HLOD `55 m` · 390d · 240k | **38.46 ms** ✅ · `1280×768` · HLOD `38 m` · 396d · 222k |
| `waterside cab` | ~42.1 ms · `1600×960` · HLOD `off` | 41.25 ms · `1600×960` · HLOD `55 m` · 305d · 206k | **30.04 ms** ✅ · `1280×768` · HLOD `38 m` · 302d · 171k |
| `waterside driver` | — | **32.87 ms** ✅ · `1280×768` · HLOD `55 m` · 302d · 217k | **29.37 ms** ✅ · `1280×768` · HLOD `38 m` · 298d · 177k |

## HLOD-off results (viewport, HLOD, P95 / draws / prims)

Matched settings: `village overview` (`1280×768`), `waterside overview` (`1280×768`), and Baseline/A2/A2b `*_cab` (`1600×960`). Differing viewports: `town overview` (Baseline `1120×672` vs A2/A2b/A3 `1280×768`) and A3 `*_cab` (`1280×768` vs Baseline/A2/A2b `1600×960`).

| World / view | Viewport | HLOD | Baseline | A2 | A2b *(+ shadow atlas)* | A3 *(HLOD `off` in harness)* |
|---|---|---|---|---|---|---|
| `town overview` | Base `1120×672`; A2/A2b/A3 `1280×768` | `off` | 41.3 ms / 646d / 425k | 41.92 ms / 549d / 305k | 41.40 ms / **367d** / 305k | 41.34 ms / 367d / 305k |
| `town cab` | `1600×960` (A3: `1280×768`) | `off` | 42.0 ms / 371d / 305k | 40.26 ms / 339d / 212k | **39.04 ms** / **273d** / 212k | **30.86 ms** / 268d / 188k |
| `village overview` | `1280×768` | `off` | 50.0 ms / 608d / 418k | **38.86 ms** / 513d / 295k | 49.10 ms *(p50 32.8)* / **332d** / 295k | 50.76 ms *(p50 32.6)* / 332d / 295k |
| `village cab` | `1600×960` (A3: `1280×768`) | `off` | 55.2 ms / 418d / 385k | 50.30 ms / 370d / 256k | 50.06 ms / **293d** / 257k | **32.73 ms** / 279d / 203k |
| `waterside overview` | `1280×768` | `off` | ~44.0 ms | 41.82 ms / 534d / 310k | 41.03 ms / **358d** / 310k | 41.69 ms / 358d / 310k |
| `waterside cab` | `1600×960` (A3: `1280×768`) | `off` | ~42.1 ms | 42.48 ms / 374d / 229k | 40.76 ms / **299d** / 229k | **32.41 ms** / 290d / 209k |

`regular` gameplay on A2 (HLOD `off`): `cab` (`1600×960`) **29.24 ms**, `driver` (`1280×768`) **29.62 ms**, `near` (`1024×614`) **28.09 ms** (no regression).
`drive_preset` on A2b (`1280×768`, HLOD `off`, all `driven > 7,800`): `village` **38.64 ms**, `town` **41.36 ms**, `waterside` **37.92 ms**.

## Post-review spot-check (`65d582ca`, mip-free `filter_linear` `PAGE_CELLS = 8` shadow pages)

Verified on **Samsung Galaxy Tab A7 (SM-T500)** (`gl_compatibility/OpenGL ES`, single reused APK, `Provenance: verified`, `0` script/shader/GL errors across all 4 logs, HLOD `55 m`, all `car_distance_world > 0` and `train_distance_world > 0`):

| World / view | Viewport | HLOD | P95 | Mean | p50 | Draws | Prims | Travel (car / train) |
|---|---|---|---:|---:|---:|---:|---:|---:|
| `town map` | `1280×768` | `55 m` | **23.19 ms** ✅ | 18.99 | 18.46 | 291.3 | 123,674 | 7,246.7 / 1,113.1 |
| `town overview` | `1280×768` | `55 m` | **38.38 ms** ✅ | 30.81 | 30.56 | 433.7 | 238,576 | 7,286.0 / 1,135.8 |
| `town near` | `1024×614` | `55 m` | **31.40 ms** ✅ | 26.27 | 26.25 | 307.6 | 180,668 | 7,287.4 / 1,135.2 |
| `town cab` | `1600×960` | `55 m` | **39.68 ms** ✅ | 31.34 | 30.66 | 291.0 | 195,431 | 7,265.3 / 1,131.7 |
| `town driver` | `1280×768` | `55 m` | **30.92 ms** ✅ | 25.24 | 24.26 | 264.0 | 156,388 | 7,250.2 / 1,111.2 |
| `village map` | `1280×768` | `55 m` | **17.96 ms** ✅ | 16.93 | 16.64 | 234.9 | 76,513 | 4,971.0 / 727.0 |
| `village overview` | `1280×768` | `55 m` | **35.57 ms** ✅ | 30.46 | 30.49 | 399.1 | 227,230 | 5,073.6 / 727.0 |
| `village near` | `1024×614` | `55 m` | **30.95 ms** ✅ | 26.05 | 26.96 | 260.3 | 187,437 | 5,076.0 / 727.0 |
| `village cab` | `1600×960` | `55 m` | 49.46 ms | 33.78 | 33.92 | 315.2 | 234,604 | 4,998.7 / 727.0 |
| `village driver` | `1280×768` | `55 m` | **31.72 ms** ✅ | 27.01 | 24.89 | 322.9 | 177,636 | 4,746.3 / 727.0 |
| `waterside map` | `1280×768` | `55 m` | **19.87 ms** ✅ | 17.82 | 17.31 | 249.7 | 93,680 | 6,209.0 / 3,199.2 |
| `waterside overview` | `1280×768` | `55 m` | **38.98 ms** ✅ | 32.49 | 31.95 | 422.3 | 239,831 | 6,253.1 / 3,217.9 |
| `waterside near` | `1024×614` | `55 m` | **30.05 ms** ✅ | 26.07 | 26.44 | 275.1 | 179,831 | 6,246.0 / 3,212.2 |
| `waterside cab` | `1600×960` | `55 m` | 41.40 ms | 33.17 | 32.74 | 319.0 | 204,505 | 6,243.8 / 3,208.4 |
| `waterside driver` | `1280×768` | `55 m` | **33.12 ms** ✅ | 27.23 | 26.41 | 313.6 | 214,327 | 6,210.5 / 3,204.4 |
| `village drive_preset` | `1280×768` | `55 m` | **38.40 ms** ✅ | 30.21 | 29.71 | 302.7 | 204,369 | 15,151.7 / 6,198.3 *(driven 8,211.7)* |

- All three `overview` P95s improved vs the single-page `c415ccf5` run (`town` `38.79 → 38.38 ms`, `village` `36.47 → 35.57 ms`, `waterside` `39.80 → 38.98 ms`), and `village drive_preset` max frame dropped `1,657.51 → 375.72 ms` with HLOD `55 m` active.
- **Moto G73 5G (PowerVR BXM-8-256):** **Unverified** on `65d582ca` — wireless debugging over Tailscale timed out (`10060`) on both initial check and post-A7 retry.

## A3 visual comparison renders

PC renders matching A7 settings (`model_lod_enabled = true`, `use_painted_shadows()`; not device screenshots) stitched side-by-side in `%TEMP%\vlacky-a7-a3-visuals\side-by-side\`:
`town_overview_summer.png`, `town_cab_summer.png`, `village_overview_summer.png`, `village_cab_summer.png`, `village_cab_winter.png`, `village_cab_spring.png`, `village_cab_autumn.png`, `waterside_overview_summer.png`, `waterside_cab_summer.png`.

Note: in `*_cab_*.png`, the left image (`BEFORE`) is `1600×960` and the right image (`AFTER`) is `1280×768` (reflecting the actual viewport change).

## Integrated verification (`integration/a7-3d-perf`, 2026-12-30)

Both approved branches merged on `a559783a` (merge commits `9eec3b57` + `8b9fa08f`, documentation commit `c175d9df`): lossless A2/A2b smoothness plus the sliced first-entry build. One benchmark APK built from `c175d9df`, reused on both devices (`-ReuseInstalled`, SHA-256 verified); provenance `verified` on every run, benchmark package kept installed, 0 GL/shader error lines in the run logs, all car and train distances > 0. `Full` on `c175d9df`: 23,302 checks, 18/18 suites PASS, provenance `verified`.

**Galaxy Tab A7** (`gameplay`, HLOD `55 m`; target whole-frame P95 ≤ 40 ms):

| World / view | Viewport | P95 | Mean | Draws | Prims | Travel (car / train) |
|---|---|---:|---:|---:|---:|---:|
| `town map` | `1280×768` | **23.09 ms** ✅ | 18.86 | 291.6 | 123,712 | 7,250.2 / 1,107.7 |
| `town overview` | `1280×768` | **38.38 ms** ✅ | 30.84 | 433.7 | 238,576 | 7,282.1 / 1,124.9 |
| `town near` | `1024×614` | **31.19 ms** ✅ | 26.37 | 307.6 | 180,667 | 7,284.4 / 1,130.5 |
| `town cab` | `1600×960` | **38.78 ms** ✅ | 31.13 | 291.0 | 195,362 | 7,293.4 / 1,130.5 |
| `town driver` | `1280×768` | **30.67 ms** ✅ | 24.99 | 263.5 | 155,929 | 7,292.6 / 1,126.8 |
| `village map` | `1280×768` | **17.73 ms** ✅ | 16.92 | 235.0 | 76,537 | 4,976.1 / 727.0 |
| `village overview` | `1280×768` | **35.77 ms** ✅ | 30.50 | 399.1 | 227,230 | 5,077.2 / 727.0 |
| `village near` | `1024×614` | **30.80 ms** ✅ | 26.17 | 260.3 | 187,437 | 5,076.1 / 727.0 |
| `village cab` | `1600×960` | 49.63 ms | 33.90 | 315.2 | 234,624 | 4,998.9 / 727.0 |
| `village driver` | `1280×768` | **31.20 ms** ✅ | 25.21 | 320.5 | 176,478 | 4,992.2 / 727.0 |

The integrated `town overview` P95 (38.38 ms) settles the single-run 43.9 ms outlier of the entry-build branch as noise: with both changes merged, the overview stays ≤ 40 ms, as does the town cab. The lossless `village cab` stays over the limit (49.63 ms, as before); the A3 look-tradeoff experiment remains the separate optional lever.

**Galaxy Tab A7** (`town`, `prepare`): first build **3,215.1 ms** (baseline 4,755.6 ms, −32 %; entry-build branch alone 3,273.7/3,261.2 ms), rebuild without region cache 2,400.1 ms, warm rebuilds 1,082.4 / 1,099.0 / 1,111.9 / 1,105.8 ms. Sliced builds: longest slice **47.5 / 45.6 / 45.7 ms** (baseline 552–561 ms), worst frame 204.9 / 60.4 / 58.7 ms, wall time 2,411.9 / 2,061.1 / 2,015.4 ms over 68 / 66 / 67 frames. Both the ≤ 40 ms overview gains and the −31 % / −92 % entry-build gains hold in the merged tree.

**Moto G73 5G, PowerVR BXM-8-256** (`town`, `gameplay`, HLOD `55 m`; target P95 ≤ 33.3 ms): the mip-free L8 spatial shadow atlas, lean meshes, super-batches and merged entry build render cleanly with 0 GL/shader error lines.

| View | Viewport | P95 | Mean | Draws | Prims | Travel (car / train) |
|---|---|---:|---:|---:|---:|---:|
| `map` | `2000×900` | **21.47 ms** ✅ | 17.22 | 290.3 | 125,376 | 7,282.4 / 1,115.6 |
| `overview` | `2400×1080` | **23.03 ms** ✅ | 17.75 | 432.9 | 238,427 | 7,294.6 / 1,118.2 |
| `near` | `2000×900` | **23.22 ms** ✅ | 17.70 | 329.8 | 187,956 | 7,284.9 / 1,112.0 |
| `cab` | `2400×1080` | 33.312 ms | 30.70 | 318.5 | 204,097 | 6,583.3 / 679.7 |
| `driver` | `2000×900` | **29.93 ms** ✅ | 23.02 | 285.4 | 169,426 | 7,128.1 / 1,019.0 |

The `cab` P95 is 33.312 ms against the 33.3 ms target (over by 0.012 ms, i.e. at the limit within noise; mean 30.70 ms). `village` gameplay on the Moto G73 is **not measured** in this verification: the wireless connection dropped during the run and the phone then refused new connections, so no village numbers are claimed; the town run on the same APK verifies the PowerVR path.
