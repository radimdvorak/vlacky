# First 3D scene build on Galaxy Tab A7, before and after (2026-12-29)

The date in the title and file name (2026-12-29) is the overnight study date; the four A7 runs
behind this report ran on 2026-12-30 UTC.

Device: Samsung Galaxy Tab A7 (SM-T500), Android 12, Adreno 610. Measured revision
`4d2aa5a3b3876fe8f50f229b23df6d05bbeca765`, baseline `a559783a` (diagnostics of the same day,
branch `diag/a7-3d-perf-and-entry`). One benchmark APK for all four runs, provenance `verified`,
package kept installed, no `pm clear`. Data: [a7-3d-entry-build-2026-12-29.json](a7-3d-entry-build-2026-12-29.json).

**The measurement ran before the review fixes** (one owner of a build, guards for freed nodes,
footpath boxes, timing without waits). They are not measured on the A7.

## Town, `prepare`

Before: after `pm clear` / second run. After: two runs.

| ms | Before | After | Change |
|---|---:|---:|---:|
| First build | 4755.6 / 4709.8 | 3273.7 / 3261.2 | −31 % |
| Rebuild without region cache | 3886.6 / 3869.2 | 2417.6 / 2407.3 | −38 % |
| Rebuild with warm cache | 1311–1426 | 1106–1146 | ≈ −16 % |
| Longest slice (warm cache) | 552–561 | 45.9–47.4 | −92 % |
| Worst frame of a sliced build | 569–582 | 60.9–67.9 | −89 % |
| Wall time of a sliced build (warm cache) | 1843–1948 | 2064–2232 | **+13 %** |
| Frames of a sliced build | 34–35 | 67–70 | |
| First frame after the first build | 871 / 844 | 840 / 828 | about the same |

| Phase of the first build, ms | Before (after `pm clear`) | After (two runs) |
|---|---:|---:|
| `scenery_terrain` | 1362.9 | 705.2 / 706.9 |
| `scenery_meadow` | 757.5 | 338.9 / 342.0 |
| `sync` | 690.9 | 670.6 / 666.9 |
| `roads_stations`, now `roads` + `walkways` + `stations` | 537.2 | 339.3 (first run) |
| `scenery_houses` | 460.2 | 428.5 / 427.6 |
| `lamps` | 273.2 | 274.6 / 264.1 |
| `configure` | 265.1 | 118.9 / 121.6 |

The stall was `roads_stations`, which ran without a single yield. The longer wall time is the price
of about twice as many yields, each of which waits for the next frame.

## Village, `prepare` (one run, no baseline)

First build 2568.5 ms, without region cache 1927.0 ms, warm 719–740 ms. Sliced with a warm cache:
longest slice 26.8–29.2 ms, worst frame 39.9–65.3 ms, wall time 1419–1568 ms.

## Town, `gameplay` (one run, live traffic, frame guard on)

| View | P95 before, guard on / off | P95 after | Mean after | Cars / trains travelled |
|---|---:|---:|---:|---:|
| map | 23.1 / 22.9 | 23.8 | 19.2 | 7248 / 1107 |
| overview | 41.3 / 41.6 | **43.9** | 35.6 | 7278 / 1121 |
| near | 35.8 / 35.8 | 35.5 | 28.8 | 7303 / 1124 |
| cab | 42.0 / 40.8 | 41.4 | 33.1 | 7285 / 1133 |
| driver | 34.5 / 33.9 | 34.4 | 26.8 | 7300 / 1131 |

## Open points

- **Overview:** P95 is about 2.5 ms higher in a single run. Draw calls and primitives are the same and
  the mean equals the baseline with the guard off, so noise is likely but not proven; A/B/B/A would decide.
  Overview and cab were over the 40 ms limit before as well.
- **A cold sliced entry is not measured on the A7:** `prepare` builds in slices only with a warm cache.
- `prepare` uses the older settings without model LOD, so its `sync` builds all figures in one step
  (≈ 670 ms); the game spreads that work over `lod_templates` and `character_templates`.
- The slice budget of 14 ms is still exceeded by steps that cannot be divided.
- In this revision the phase times of a sliced build contained the frames waited for inside a phase; the
  phase table above comes from builds in one go and is not affected.
