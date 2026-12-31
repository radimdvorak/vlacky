# Maintenance IX — Stability, performance and architecture

## A. Audit and baseline

The integration base is `origin/main` at `705101de4702f10dd589e55d7d411f37cc1b6310`, verified against GitHub on 2026-12-27. The Maintenance VIII closure is `b1360570`. The interval contains 370 commits (198 on the first-parent path) and touches 462 files. Test and gameplay scope grew considerably.

- Traffic added demand-driven lights, linked zebras, cheaper traffic ticks, queue/crossing recovery, and smoother AI turns. Important revisions include `f3966481`, `41185513`, `620f7c56`, `f99fbd39` and `e507eaed`.
- Free Drive grew from cars to buses and two-slot flatbeds. It gained shared crossing and deck clearance, turn inputs, tilt steering, the optional assistant, service bays, boarding and cargo transfer, an optional sound setting, and raised-junction steering. Warehouses added wagon–ramp–truck transfers and save-format version 45. See [the Free Drive contract](../ARCHITECTURE.md#free-drive) and [the Free Drive II plan](free-drive-ii.md).
- Other broad changes include the celestial atlas and observation/telescope extensions, figure and walkway navigation, batching and hidden-layer culling, rounded 3D vehicles and road embankments. Revisions `b7c1eae2` and `8b19f525` matter when comparing to older rendering and pathfinding profiles.

### CI and simulation

- [Testy 52110141272](https://github.com/radimdvorak/vlacky/actions/runs/52110141272) passed all three jobs on `a21ac802`. The only file changed from that revision to the baseline is `CHANGELOG.md`.
- [Noční simulace 52040730302](https://github.com/radimdvorak/vlacky/actions/runs/52040730302) ran on `bb34181c`. Building and Story passed. Both Town, RoadsStress and Generated seed sets and the dated Village seeds reported zero failures and zero findings. Stable Village seeds aborted at `scripts/road_lift.gd:112` during Redo, with stale road indices passed through `walkway_crossings.gd`.
- Main already contains `89524ea8` (`e8d735fd`), which refreshes crossings after the road network is in place in history application and world restore. Tests cover Undo, Redo and loading a larger road set (`tests/world_store_test.gd:943`). The original Village run with seeds 101, 2026 and 731 and 40 requested actions passed at `705101de` with 476,910 checks, zero failures and zero findings. A first local attempt stopped on missing Godot imports in the fresh worktree. The rerun used the completed Godot 4.7.2 import.
- The previous four listed nights on 2026-12-23 through 2026-12-26 succeeded on their own revisions.

### Ranked candidates

| Priority | Candidate | Evidence and value | Effort / regression risk |
|---|---|---|---|
| P1 if confirmed | Pause during automatic movement, boarding or cargo transfer | The main tick gate and separately scheduled tweens have different lifetimes. A deterministic test must observe an in-progress action and its resume through the normal pause entry. | Medium / medium, especially callback order and Undo or save interactions. |
| P2 | Intermittent overlap in the dense unsignalized grid | The long-duration queue did not recur in two 240 s runs. The first run detected two overlapping pairs. A second run with additional contact capture had zero. The overlap still needs a deterministic case. | High / high if changing road priority or clearance. |
| P2 | Sustained stress cab cost and isolated long frames | Older A7 comparisons vary with fixture and revision. Measure current whole frames separately from instrumented script sections and validate travel. | Medium diagnostic effort / risk follows the subsystem selected by the measurement. |
| P2 | Active playground 2D redraw and first 3D entry | The old A7 S2 observation was roughly 4.5 ms per active playground. The hidden-layer tessellation guard is already present (`scripts/playground.gd`). Separate steady 2D draws from cold shaders, geometry preparation and shadow-atlas allocation. | Medium for a bounded 2D change / higher for renderer warm-up and visual ordering. |
| P2 device coverage | Active Free Drive with crowded traffic, truck cargo and tilt | The latest narrow A7 raised-T fixture verifies manual cars, buses and the assistant. It leaves sustained dense load, truck cargo and hands-on tilt open. The existing G73 comparison uses AI traffic for frame timings. | Medium measurement / no game-side regression unless a change is selected. |
| P3 | Placement index boundary and direct API misuse | `scripts/plot_feature.gd:43` reaches into private walkway arrays. `scripts/main.gd:6034` still has the station-tool direct API guard gap. Existing normal UI routing avoids the latter. | Low to medium / narrow existing regressions, lower player impact. |

### Ownership and coupling

The same audit tools used in VIII report zero preload cycles and zero self-loops at the new base. Direct `world._*` production references grew from 1,139 in 48 files to 1,470 in 57. Three nested private accesses reappeared in `scripts/plot_feature.gd:43–44`, which assumes the layout of the walkway segment index. `Main` is now 8,838 lines and 394 functions, and `road_traffic.gd` is 4,210 lines and 216 functions using the audit count. Size is a scouting signal. An extraction should address an observed failure or an established ownership violation.

Free Drive already keeps assistance, crossing zones, bridge support, obstacles and signals in separate modules. Its movement needs the same tree placement and infrastructure as the rendered view. In particular, `scripts/free_drive.gd:727` reads rendering styles to keep the obstacle grid aligned with the visible world. A future interface change must preserve that source of truth and retain the invalidation paths for restored geometry and rendering preferences. Generic conversion to separate 2D and 3D traffic rules would duplicate tested crossing and support behavior.

### Dense unsignalized grid

The existing `tools/traffic_lights_bench.gd` fixture ran in a PC window at 1280×720 on the exact maintenance base. Flags were `--scenario=stress_no_signals --seconds=12 --liveness=240`. The two 4× liveness windows were diagnostics. All 24 road vehicles moved, travelling 316,427.9 and 312,371.6 map units in total. The longest waits were 16.7 and 15.0 simulated seconds, against a 40 s watchdog threshold. Neither run ended with a stalled vehicle. The first exited 1 because its capsule check counted two pairs at or below the overlap threshold. The second, with extra reporting of contact pairs in a temporary copy of the harness, exited 0 with no overlap. This was an exploratory retest of a scenario with a previous 225.3 s stall. A reproducible overlap trace and a current safety diagnosis remain open.

The initial real-time PC window before 4× simulation had 1,095 frames, 10.97 ms mean, 20.02 ms P95, 22.44 ms P99 and 24.32 ms max. Zero frames exceeded 33.3 ms and all 24 road vehicles moved a total of 14,831.8 map units. It is the dense unsignalized overview fixture on an RTX 4060 Laptop GPU and Godot 4.7.2 Compatibility, with vsync enabled and background project activity. It gives a reference for that workload and hardware; the later 4× overlap still makes the whole first liveness run a failure.

#### Deterministic overlap trace at 1×

Follow-up on `7187e57c`, Godot 4.7.2 headless on a Linux VPS. A throwaway probe reused `_build_world("stress_no_signals")` of the bench over the `stress` fixture and ran the real game loop with `--fixed-fps 60` and `Engine.time_scale = 1` for 255 simulated seconds (15,300 frames). `seed(n)` was called just before the layout was built; seed 0 means no extra call. All 24 vehicles moved in every run. "Bodies" counts pairs with a capsule axis gap under 16, "axes" pairs at or below the 0.5 limit of the bench.

| Seed | Speed | Patience | Distance | Least per vehicle | Longest wait | Bodies | Axes | Stalled at end |
|---|---|---|---:|---:|---:|---:|---:|---:|
| 0 | 1× | on | 327,049 | 10,537 | 17.5 s | 1 | 0 | 0 |
| 1 | 1× | on | 342,925 | 11,474 | 13.1 s | 0 | 0 | 0 |
| 2 | 1× | on | 323,443 | 11,247 | 16.8 s | 2 | 2 | 0 |
| 3 | 1× | on | 336,423 | 10,582 | 13.0 s | 2 | 1 | 0 |
| 2 | 4× | on | 329,044 | 11,367 | 12.9 s | 0 | 0 | 0 |
| 2 | 1× | off | 313,236 | 8,998 | 79.0 s | 0 | 0 | 5 |
| 3 | 1× | off | 336,989 | 11,291 | 13.0 s | 0 | 0 | 0 |

A second run of seed 2 gave the same episodes and the same final positions. In all five episodes one of the two vehicles was impatient in every overlapping frame, so none is a failure of the ordinary clearance.

Main trace, seed 2, both cars, indices 6 and 8, west dead end at (120, 390):

1. 176.5 s: car 8 has turned round and stops at (146, 403), right at the entry of the closed level crossing east of the dead end (`_crossing_limit` 0). The gate is a rule, so its patience stays at 0.
2. 178.3 s: car 6 arrives at (146, 377) and cannot start its turn, because car 8 stands where the turn ends. No rule holds car 6, so its patience runs.
3. 182.4 s: car 6 loses patience and turns. Bodies overlap from 183.283 s (frame 10,997) and axes from 184.150 s (frame 11,049), when car 6 is at (134.06, 396.36).
4. 185.0–189.5 s: car 6 has reached the same gate and stands at exactly (146, 403), on top of car 8. The gate opens, car 6 leaves first and the bodies part at 190.133 s. The axes overlapped for 5.7 s.

Seed 3 repeats this at the same place with cars 4 and 15 (207.05–213.07 s, axes 4.9 s). The other axis overlap (seed 2, cars 5 and 6, 237.6–239.6 s, axes 0.9 s) is an impatient car driving through a slower one in the same lane at (663, 1298). The two episodes without crossing axes had a smallest gap of 11.8.

The patience rule causes the overlaps and is also needed here: without it seed 2 has no overlap but ends with five vehicles over the 40 s threshold. The two overlapping pairs of the original 4× PC run were not recorded, so that they have the same cause is likely, not proven. No traffic rule was changed.

### Previous measurement anchors

- [Raised-junction A7 comparison](benchmarks/free-drive-raised-junctions-a7-2026-12-27.json), `053efecb` versus `b02aa3c8`: twelve car turns and twelve bus turns per revision. Short stalls fell from 7 to 0 for cars and 6 to 0 for buses. Car frame P95 was 25.77–25.90 ms on A and 25.82–25.89 ms on B. Bus P95 was 25.20–25.31 ms on A and 25.23–25.25 ms on B. B had a single 88.88 ms car maximum. The paused junction drive-step diagnostic fell from P95 2.81–2.82 ms to 0.45 ms. These are measurements from the earlier feature.
- [Moto G73 comparison](benchmarks/free-drive-moto-g73-2026-12-24.json) covers AI gameplay and cab. The separate active PC fixture measured a dense-forest obstacle rebuild P95 of 46.855 ms on its old revision.
- [A7 whole-frame profiling](performance-profiling.md) and [3D normals and roads on A7](benchmarks/3d-normals-and-roads-a7-2026-12-27.json) give matching references for traffic, sync, rendering and rebuild work. Frame measurements with probes, fixed-step diagnostics and normal whole-frame measurements answer different questions.

## B and D. Gameplay stability and the simulation boundary

The normal pause button allowed Cargo walk and slide tweens to continue. A figure could complete a route segment, reach a gameplay entry point that refuses new requests while paused, then abandon the destination. Station boarding and crate slides could also finish while the simulation was paused. The regression harness uses the real pause action.

The candidate introduces a scoped pause hook in `scripts/cargo.gd` called by `Main.set_simulation_paused`. Walk, slide and stop-bounce tweens keep their pending status at zero speed. Reactions, hops and waves keep their timers. UI, music and placement feedback continue. Treating a held tween as stopped would break pending boarding, autosave positions and movement cancellation. The world format stays at version 45. Tests cover resume, a 3D payload, Undo while paused and real station boarding.

Sonnet recorded seven failures against baseline production scripts and 18 checks passing with the first fix (`a521f1e3`). Independent Sol review found that house door movement triggered by the player and touch reactions also got frozen. Commit `0e853d35` marks the originating action while keeping automatic walking, station exchanges and crate transfers under the pause gate. The additional test reproduced five failures against the initial fix. All 31 focused assertions passed on the revised fix. Targeted results were `play_world` 1,226, `advanced_play` 1,186, `play_roads` 1,869, `view_core` 1,260 and `view_models` 4,521 checks, all passing. The view fixtures now suppress wander AI directly where they need a manual walking animation as part of the test. The tests preserve the same animation assertions.

Sol independently re-reviewed the final pause diff and found no remaining P1 or P2. A child-triggered response can expire behind a frozen autonomous wave if the player pauses immediately after a tap. A native 3D input path was inspected statically. A temporary near-LOD probe showed 0.053 units of vertical gait settling while the walk position was fixed. The pre-existing mid-drag release swallowing still needs physical reproduction. The direct `simulation_paused` setter remains a state setter; `set_simulation_paused()` is the gameplay entry point that also synchronizes live tweens.

Existing short effects still finish in pause, including the horn squash, empty-wagon sway, depot door, mast folding and interactive prop responses. Undo uses its existing endpoint representation for a captured walk. Those remaining behaviors stay visible in [the plan](../PLAN.md). The audit and this change did not alter bridge/crossing geometry, collision clearance, reservation policies, manual handback or the appearance of models.

## C. Current whole-frame measurements

### Galaxy Tab A7 stress 3D

Godot 4.7.2, verified baseline revision and APK identity, stock game rendering and real time. The 60 s clear summer windows had frame guard off. Near ran at 1024×614 with directional shadows off and cab at 1600×960 with shadows on. This is a fixed-resolution diagnostic baseline. The vehicle distances and 32 road vehicles are fixture-specific. The existing benchmarks with a different fleet, view, guard or duration are historical comparisons.

| Window | Instrumentation | Frames | Mean ms | P95 ms | P99 ms | Max ms | Road / rail distance |
|---|---|---:|---:|---:|---:|---:|---:|
| Near | Detailed probes off | 1434 | 41.86 | 55.06 | 59.08 | 95.88 | 101,074 / 18,351 |
| Cab | Detailed probes off | 1336 | 44.92 | 58.72 | 66.78 | 122.09 | 98,970 / 18,258 |
| Near | Detailed probes on | 1276 | 47.03 | 60.53 | 64.15 | 81.72 | 100,208 / 17,946 |
| Cab | Detailed probes on | 1163 | 51.61 | 62.46 | 69.43 | 131.06 | 97,451 / 18,335 |

The cab hitch repeated at 22.66 s without detailed probes and 22.63 s with them. The 131.06 ms frame included 75.66 ms in model LOD during nine LOD changes, 10.67 ms in scene sync, 22.33 ms in road traffic, 3.73 ms in trains and 5.79 ms in the recorded render phase. Inclusive topics overlap their own subscopes. Median instrumented cab times include 24.02 ms in road traffic, 10.45 ms in scene sync (5.13 ms in payload sync), and 3.25 ms in trains. These explain different problems: sustained traffic and sync cost, and a camera-triggered local LOD spike. The LOD timing does not resolve asset construction, uploads, shader compilation or a wait in the rendering backend.

Warmup maxima ranged from 1.45 to 1.88 s. The harness warms some rendering paths and does not isolate first 3D entry, first shader compilation and shadow-atlas allocation. Those remain separate test cases. The benchmark script drives normal AI traffic and uses an automated cab camera. It gives no current active Free Drive or Moto G73 frame budget result.

The measured LOD probe covers the head of the pass (figures and vehicles), the grove slices and the character-walk finalization. Ordinary actor levels are built up front. A bus switching to a near level with open doors can lazily generate and pack an open body and the door leaves (`scripts/view3d/model_lod.gd:348–393`, `:1390`). Grove updates can write MultiMesh instances without building new canopy geometry (`:1074`, `:1430`). The open-bus templates are a testable hypothesis; nine LOD changes and three additional objects do not identify their source. A targeted follow-up should time the three LOD phases and timestamp first-use template generation, mesh packing/commit and first draw in a single cab-only window. Once the source is identified, compare stock, prebuilt without drawing, and prebuilt plus a warmup draw as appropriate. Instrument entry separately from warmup to attribute shader and directional-atlas cost on a controlled benchmark cache.

### A7 S2 playground optimization

The 2D playfield was rebuilding static shapes and tessellating them every time active toys caused a redraw. Commit `e97b16bf` records the fixed ground, trees and toy structures as triangles per season and lighting state. The original drawing order, cached triangle format and live swing/roundabout motions are preserved. The cache holds at most 16 visual combinations. Targeted tests passed 1,198 `play_world` and 192 `view_cache` checks, including exact static triangles for every season and Christmas lighting combination. The cache changes only the 2D drawing path.

A/B/B/A measured the same six active playgrounds on A7 in 30 s windows, steady from 10 s. In all four arms the swing and carousel motion checks passed and the vehicles travelled. The verified clean APK on A is the original baseline. The B APK contains only the 2D optimization. The independent paused-figure fix is applied at branch integration.

| A7 steady map | A mean ms | B mean ms | A P95 ms | B P95 ms |
|---|---:|---:|---:|---:|
| Six active playgrounds, median of two runs per arm | 32.74 | 30.54 | 63.88 | 36.27 |
| Stress control without playgrounds | 29.93 | 29.89 | 35.77 | 35.84 |

The active result saves 2.20 ms mean and 27.61 ms P95 (43%). Both patched steady P95 readings were below 40 ms. Their whole-window P95 was 44.84–47.99 ms and the four arms had 201–245 ms full-window maxima. The summary does not preserve the maximum timestamps or exact counts above 40 ms. Motion counters cover all 30 s. The no-playground control checks the unused draw path and does not measure stationary playgrounds. The per-arm results, commands, travel and verified APK hashes are in the [A7 benchmark report](benchmarks/maintenance-ix-a7-baseline-2026-12-27.md). Independent review accepted the patch and checked original painter order by inspection. The automated test compares the replay against the extracted draw routine, with no legacy golden capture. The benchmark remains installed. This change has no measured effect on 3D cab or on real first-entry hitches.

### PC baseline and mode switches

Real visible window on RTX 4060 Laptop GPU and Core i7-13700H, 1280×720, Godot 4.7.2 Compatibility, 120 Hz VSync, graphics from the regular gameplay profile. Game UI, LOD and frame guard were enabled. The guard stayed at level 0. Each window had 958–961 frames over 8 s and about 3,925–3,941 road world units and 1,550 rail world units of travel.

| Regular PC gameplay | Mean ms | P95 ms | Max ms |
|---|---:|---:|---:|
| Map | 8.36 | 8.48 | 49.84 |
| Near | 8.33 | 8.51 | 16.42 |
| Train cab | 8.33 | 8.50 | 18.13 |
| AI road-vehicle camera | 8.33 | 8.51 | 13.03 |

The PC passes the 33.3 ms P95 target in these windows. VSync paces them at around 8.33 ms. The solitary above-budget map frame recurred near t=1.283 s in a second process (50.65 ms, 48.15 ms main update), while traffic and simulation timing was small for that frame. Its source is unresolved. The 3D cases had no frames above 33.3 ms.

For PC switch diagnostics, clearing the in-process chunk and ground-shadow caches and invalidating the build signature gave 351.13 ms to first 3D frame, including 326.39 ms of build. Warm 2D→3D first frames were 134.42, 19.37 and 25.18 ms. Warm 3D→2D first frames were 31.30, 16.68 and 17.00 ms. After exiting 3D in the post-3D diagnostic the 2D map measured 8.32 ms mean and 8.55 ms P95. The disk shader cache was warm throughout. These diagnostics separate the in-process build cost and post-switch frame from the unmeasured disk-cold shader compile and first directional-atlas allocation. [PC measurement data](benchmarks/maintenance-ix-pc-2026-12-27.json)

## E. Integration verification

Gameplay and test tree: `dfc2d83e93225f83d22206753182ebd1cc472ea4`. It contains the two reviewed pause commits and the integrated playground cache. Both final read-only reviews had no open P1 or P2. The A7 benchmark summary and release notes are documentation changes after the tested code.

| Check | Result | Runner time |
|---|---|---:|
| Full, 4 jobs | 21,764 checks, 18/18 suites, zero failures | 224.21 s |
| Story, 1 job | 195 checks, zero failures or findings | 36.04 s |
| Simulation, 1 job | 190 checks, zero failures or findings | 26.57 s |
| Live Village, 101 / 2026 / 731, 40 requested actions | 476,910 checks, zero failures or findings | 57.1 s wall |

The imported detached verification tree was clean before and after the runs. All profile results carry verified revision, engine and unchanged-tree provenance. Village also records the exact source revision. Local raw verification output is in `%TEMP%/vlacky-nine-stageE-runs-0110ac4a44aa4d3eb43d02598ae6cb39/` and the individual runner and simulation directories.

### Integrated A7 with production frame guard

The benchmark APK was built from the same tested `dfc2d83e` tree with verified provenance. The two 60 s clear summer stress windows used detailed probes off, real-time AI traffic, and the production frame guard. Both views moved to level 2 in two changes. Final viewport sizes were 896×538 (near) and 1120×672 (cab). Each result had about 98,000–101,000 road units and 18,300–18,400 rail units of travel.

| View | Whole mean / P95 / P99 / max (ms) | Frames >40 ms | Steady mean / P95 (ms) | Steady frames >40 ms |
|---|---|---:|---|---:|
| Near | 41.86 / 55.46 / 60.62 / 95.27 | 883 / 1434 | 40.53 / 44.89 | 736 / 1235 |
| Cab | 43.45 / 55.40 / 64.66 / 122.55 | 1000 / 1381 | 42.18 / 48.74 | 847 / 1186 |

The cab hitch repeated at 22.70 s. These two views still exceed 40 ms P95 even after omitting the first 10 s. The guard-off baseline above answers a different question from this integrated production-setting check. The matched A/B/B/A comparison applies to the separate 2D S2 study. [A7 data, including the guard-on run](benchmarks/maintenance-ix-a7-baseline-2026-12-27.json)

### Integration assessment

The branch is ready for integration of the verified stability fix and the measured 2D optimization. Version, saved-world format and release state stay at the base values. The remaining performance work is to attribute the repeated cab LOD spike and the PC map update spike, and then isolate cold shaders and initial shadow allocation. Verify active Free Drive with dense traffic, loading and touch controls on both target Android devices. Moto G73 was unavailable during this maintenance run. The two PC dense-grid liveness runs also leave an intermittent overlap to reproduce with a deterministic trace.
