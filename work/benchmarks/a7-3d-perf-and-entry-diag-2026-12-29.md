# A7 3D smoothness and cold first 3D entry — diagnostics (2026-12-29)

Source revision `a559783a50ea057c6e76140ad5787cb3cb002251` (`origin/main`).
Device: Samsung Galaxy Tab A7 (SM-T500), Android 12, Adreno 610; benchmark
package kept installed (`-KeepInstalled`, explicit `-Device`); only
`pm clear cz.vlacky.hra.benchmark` was used before the cold entry run.
Provenance `verified` on every device run. One benchmark APK was built and
reused (`-ReuseInstalled`, SHA-256 verified per run) for all device runs.
Full numbers: `a7-3d-perf-and-entry-diag-2026-12-29.json` (same folder).
PC census runs are marked PC; their scene geometry is identical to the
device, camera/LOD states were settled with forced completed LOD passes.

## A1 — 3D smoothness breakdown

### Baseline on this revision (preset gameplay, 18 s per view, live traffic)

| World / view |-mean ms| P95 ms | main_update ms | draws | prims | viewport |
|---|---:|---:|---:|---:|---:|---|
| town overview | 33.4 | 41.3 | 14.8 | 646 | 424,533 | 1120×672 (guard) |
| town cab | 36.6 | 42.0 | 15.6 | 371 | 304,712 | 1600×960 |
| town driver | 30.4 | 34.5 | 14.2 | 336 | 227,458 | 1088×653 |
| village overview | 35.0 | 50.0 | 12.3 | 608 | 417,936 | 1280×768 |
| village cab | 37.0 | 55.2 | 14.4 | 418 | 384,804 | 1600×960 |
| village driver | 34.9 | 35.8 | 11.8 | 407 | 269,252 | 1280×768 |

These reproduce Round 4 of `finished-worlds-a7-2026-12-29.json` within run
noise (town overview P95 41.4 there; village cab 55.2 there). Car and train
distances were > 0 in every case. The A7 P95 limit is 40 ms.

### Resolution sensitivity: fill is a minor part; still-sharpening is small

`hitch_gameplay` on the `regular` fixture (guard off, 45 s cab, probes on),
physical 3D viewport scaled by one factor:

| Cab viewport | mean ms | P95 ms | main_update ms | render_phase ms |
|---|---:|---:|---:|---:|
| 1600×960 (1.25× still) | 27.8 | 31.7 | 17.3 | 6.28 |
| 1280×768 (1.0×) | 25.9 | 29.3 | 18.0 | 5.71 |
| 1024×614 (0.8×) | 25.7 | 29.2 | 17.9 | 5.70 |

Dropping the still-sharpening 1.25× in the train cab (1600×960 → 1280×768)
buys **2.4 ms P95** on `regular`; going further to 1024×614 buys nothing.
CPU (main_update) is constant across scales, as expected.

Overview is not fill-bound at all: town overview with the guard on
(1120×672) and off (1280×768) has the same P95 (41.3 vs 41.6 ms); in
village the guard never engages (1280×768 both ways, P95 50.0 vs 50.1 ms).
So the overview >40 ms cost is **vertex throughput, draw calls and CPU**,
not pixel fill. On the `regular` cab the same conclusion holds below
1280×768; the village cab excess over `regular` (P95 55.2 vs 31.7 ms at the
same 1600×960) comes with 2.2× the primitives (385k vs 178k) at similar
draw calls and main_update — geometry volume in the cab frustum, not fill.

### What the draw calls and primitives are (PC census, estimated per category)

Totals below are the census estimates at the settled cameras; the measured
PC totals at those instants and the A7 means are in the JSON. Category
shares are the transferable part. Overview has no shadow pass on the A7
(landscape rule); the cab does (estimated shadow triangles ≈ 128k in both
worlds, ≈ 105–133 shadow draws).

Town overview (est. 325k tris; largest groups):

| Group | draws | tris | instances |
|---|---:|---:|---:|
| tree_parts (trunks+cones) | 96 | 101,760 | 2,859 |
| ground_cover (meadow discs etc.) | 132 | 75,626 | 9,237 |
| groves (crowns/shrubs, non-HLOD) | 94 | 63,648 | 1,503 |
| infrastructure (roads/rails/buildings merged) | 34 | 32,801 | 360 |
| fields | 23 | 25,856 | 808 |
| far_canopy (HLOD) | 36 | 18,342 | 36 |
| vehicles+payload | 41 | 6,590 | 41 |

Village cab (est. 397k tris; the heaviest cab):

| Group | draws | tris | instances |
|---|---:|---:|---:|
| ground_cover | 93 | 185,044 | 12,983 |
| tree_parts | 47 | 60,870 | 1,727 |
| details (tufts/blooms/pebbles) | 11 | 49,455 | 2,334 |
| groves (non-HLOD) | 50 | 46,628 | 1,088 |
| fields | 17 | 23,680 | 740 |
| infrastructure | 34 | 21,959 | 250 |
| far_canopy (HLOD) | 12 | 7,470 | 12 |

Town cab is dominated by ground_cover (85k), tree_parts (66k) and details
(37k) of 263k est. tris. Vehicles and figures are negligible in triangle
terms everywhere (< 2%).

HLOD census at `hlod_distance` 55 (production default): town has 95 groves;
36 are on the merged canopy in overview (1,551 trees) and 59 groves stay
outside it (1,378 tree entries, mostly at the far LOD level); in the cab
only 19 groves are on the canopy (1,016 trees) and 76 groves / 1,913 entries
remain real geometry near the track. Village: 96 groves, 35 on canopy in
overview (1,571 trees), 17 in cab (877 trees); 2,211 entries outside in cab.
3851 (town) / 3992 (village) trees exist in total per `scenery.tree_count`;
`model_lod.drawn_trees` (real models drawn) is 708/782 in overview and
1056/1215 in cab.

### Recurring stress cab LOD hitch (reproduced a third time)

`hitch_gameplay` stress cab, 60 s, probes on: the worst frame is
**133.5 ms at t = 22.651 s** (same place as Maintenance IX: 22.63–22.70 s,
122–131 ms). That frame: `controller.model_lod` **74.6 ms** with **11 LOD
changes** and 0 builds, traffic 24.5 ms, view sync 12.2 ms, train 3.9 ms;
render_before+draw_wait ≈ 8.6 ms of the frame is outside update. Grove
slices are budgeted at 4 ms per frame (`model_lod.slice_us`), so a 74.6 ms
LOD frame with 11 changes cannot be grove slicing — it is the head pass
(vehicles/figures) doing unbudgeted work. The lazy open-bus template is
the prime suspect: on PC its first build+pack costs **25.2 ms CPU**
(cached: 0.01 ms; door leaves 1.5 ms first, 0.0 cached) at
`scripts/view3d/model_lod.gd:359` (`bus_open_mesh` → `_packed_template`
`pack_meshes`). The A7 CPU is slower, so one first-open build plus mesh
commit/first draw plausibly fills most of the 74.6 ms; this is inference
from PC timing + device frame counters, not a direct on-device timing of
the template build. Character walk finalization is inside the same head
pass and is not separable with the current probes (no sub-scopes inside
`controller.model_lod`).

## B1 — Cold first 3D entry (town, `prepare` profile)

First synchronous build after `pm clear` (cold) vs an immediately following
warm-process run: build 4755.6 vs 4709.8 ms — the disk shader cache is not
the lever here. Phase buckets (cold, first build):

| Phase | ms |
|---|---:|
| scenery_terrain | 1362.9 |
| scenery_meadow | 757.5 |
| sync | 690.9 |
| roads_stations | 537.2 |
| scenery_houses | 460.2 |
| lamps | 273.2 |
| configure | 265.1 |
| scenery (other) | 180.7 |
| markings+merge+index+rails+rest | ≈ 228 |

Rebuilds with the chunk cache warm take 1329–1426 ms (terrain/meadow drop
to ≈ 51/25 ms); a cache-cleared rebuild inside the same process takes
3887 ms. First rendered frames after the build: **871.3 ms cold vs
844.2 ms warm** (then ≈ 25/19 ms). That first-frame cost — shader
compilation in-process, mesh/texture upload and first shadow-atlas use —
is therefore mostly *not* removed by a warm disk cache; the harness does
not isolate the shadow atlas or the walk shaders separately (see risks).

Production-style sliced build (still warm slice entries): wall 1865–1948 ms
in 34–35 frames, but the **worst frame is 569–582 ms** and the longest
single slice is 552–560 ms against a 14 ms slice budget — one phase
overruns the budget by ~40× (phase not recorded per slice; likely the
final sync/upload, unverified). The switch probe (`-SwitchDiag`, town)
adds: cache-cleared synchronous re-entry first frame 7855 ms (build
7414 ms); warm 2D→3D re-entry first frames 378 / 109 / 90 ms over three
cycles; warm 3D→2D ≈ 76–85 ms.

Frames > 100 ms early in 3D (harness warmup maxima, town gameplay):
map 750 ms, overview 1811 ms, near 2146 ms, **cab 7258 ms**, driver
1094 ms. The cab warmup spike is the first cab-visible asset/shadow work
of the process at 1600×960. During measured windows there were also
isolated outliers (town driver max 1746 ms in the guard-on run; village
driver max 1577 ms) — first-use draws inside steady play, not P95.

Bucket summary for “tap 3D → first smooth frame”: scene build work
≈ 4.76 s cold-cache (≈ 1.33 s chunk-cache-warm, sync path), first drawn
frame ≈ 0.85–0.87 s on top, plus in the sliced production path a ≈ 0.57 s
single overrun frame inside a ≈ 1.9 s wall (warm cache). Steps 3 (shadow
atlas) and 4 (walk shaders) of the brief are inside the 0.85 s first
frame and could not be isolated with existing probes.

## Ranked recommendations

Track 1 (smoothness; lossless = no look change):

1. **Lossless — prebuild lazy bus templates in the sliced build.**
   `bus_open_mesh`/`bus_door_leaf_mesh` first builds (25.2 ms PC CPU each
   open body) land in the LOD head pass and likely cause the recurring
   75 ms stress hitch frame. Building them during world preparation
   (stock colour set) removes the spike; verify by re-running stress cab.
2. **Lossless — enforce the slice budget on the overrunning phase.**
   One ≈ 560 ms slice defeats the 14 ms budget in both build and entry.
   Identify the phase (add per-slice phase timing), then yield inside it.
3. **Lossless — merge more static batches per kind in overview.** 608–646
   draw calls at 418–425k prims with P95 41–50 ms while fill changes
   nothing: fewer, larger MultiMesh draws (tree_parts/ground_cover are
   132+96 small draws in town overview) attack the actual bottleneck.
4. **Small look change — drop cab still-sharpening 1.25×→1.0× on A7.**
   Saves 2.4 ms P95 (regular cab). Village cab stays > 40 ms (its excess
   is geometry volume: ground_cover 185k tris in frustum), so this alone
   does not fix village cab; treat as a minor lever.
5. **Look-changing, last resort — stronger far thinning / smaller
   ground_cover+details density in cab/overview frustums.** The tri95k+
   ground_cover and details in village cab are the biggest single term;
   reducing them changes the meadow look, so only with user approval.

Track 2 (cold entry):

1. Terrain (1363 ms) + meadow (758 ms) + sync (691 ms) + roads/stations
   (537 ms) dominate the 4.76 s cold build; the chunk cache already cuts
   rebuilds to 1.33 s. First-entry work is inherent scene construction,
   not cache misses that a warmer disk cache can fix (871 vs 844 ms).
2. Fix the ≈ 560 ms slice overrun (same item as Track 1.2): it is the
   single worst freeze inside the sliced entry after the build itself.
3. Overlap the remaining first-frame costs with the existing “preparing”
   notice instead of serialising them after the build: prewarm the shadow
   atlas and walk shaders during the sliced build so the 0.85 s first
   frame shrinks; measure separately before/after (needs a dedicated
   probe — current harness cannot isolate steps 3–4).

## Risks and unverified items

- PC census cameras are settled approximations (cab at spawn departure,
  not 60 s of travel; PC overview sun shadows on, A7 off). Category
  shares and grove counts were cross-checked against A7 draw/primitive
  means; exact per-frame cab contents vary along the route.
- Bus-template attribution on the A7 is inferred (PC CPU timing + hitch
  counters), not timed on device; head-pass sub-split (vehicles vs
  figures/walk finalization) is not measurable with current probes.
- Shadow-atlas first allocation and walk-shader first compilation are
  inside the 0.85 s first frame but not isolated; cold-vs-warm disk cache
  made no measurable difference (871 vs 844 ms), so per-shader buckets
  need a dedicated first-entry probe.
- Cold-cache *sliced* wall time was not measured (sliced entries ran with
  warm chunk cache); the production cold entry wall is ≥ the 4.76 s sync
  work spread over frames, plus the slice overrun.
- One stress cab run (hitch at the same t for the third recorded time);
  Moto G73 not measured in this diagnostic.
- The diagnostic probe `experiments/view3d/a7_diag_probe.gd` (+ `.tscn`,
  `.uid`) is new; production scripts are untouched. `view_cache` suite
  passes (236 checks).
