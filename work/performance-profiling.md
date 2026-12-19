# Vláčky whole-frame profiling on Galaxy Tab A7

## Scope and comparison

The target is whole-frame P95 ≤ 40 ms on Galaxy Tab A7 during active play. The comparison uses `main` at `783c0ad4` and Traffic Lights I at `f523e63e`. The latter changes only documentation since the feature APK baseline `f40161b5`. Benchmark-only harness changes are identified separately from the game revision. Main is the control with the same roads, zebras and initial vehicle placement for the signalized feature cases. It has no signal simulation. Compare lights off/on within the feature as well, so revision differences and signal costs can be distinguished.

Use the regular and stress layouts established in [Traffic Lights I](traffic-lights.md#galaxy-tab-a7-ab-follow-up-2026-12-19). Keep camera, resolution, shadows, model LOD and real-time stepping equal within an A/B pair. Capture clean steady-state frame times separately from diagnostic samples and report mean, P50, P95, P99, maximum and share over 40 ms. Keep motion counts and distances for cars, trains and figures alongside scene counts and signal transitions. Signalized traffic naturally spends time waiting at red. Match initial conditions, report realised motion, and treat persistent gridlock as a separate outcome because it changes simulation and rendering work. The longer pre-existing gridlock has a reproduction in [PLAN.md](../PLAN.md#dense-unsignalized-grid-deadlock).

## Earlier measurements and their implications

| Study | Measured result on A7 | Relevance to this comparison |
|---|---|---|
| [Traffic Lights I A/B](traffic-lights.md#galaxy-tab-a7-ab-follow-up-2026-12-19) | In the six-junction stress world P95 went from 33.6–35.3 ms without lights to 43.7–46.8 ms with lights, compared within the feature. Stress traffic CPU rose by 2.1–2.8 ms/frame in separate probe windows. 3D lens synchronization was at most 0.05 ms/frame. | The rest of the world already uses most of the frame budget. The mean traffic cost and the change in the frame-time tail measure different things. |
| [CPU cost](cpu-cost.md) and [Maintenance VI-E5](maintenance-vi-e5-results.md) | Historical 32-car stress runs showed traffic stepping as the largest script cost. VI-E5 observed slow-frame chains in which a frame longer than about 50 ms induced a second road-traffic substep. Cold starts and render/wait outliers also occurred. In that capture P95 was about 43 ms without probes versus 51–52 ms with probes. | Count substeps by frame and check the previous frame before assigning causality. Compare clean and instrumented distributions before interpreting spikes. |
| [GPU cost](gpu-cost.md) and [Maintenance VII-C](maintenance-vii-c.md) | In an older regular scene, reducing both viewport dimensions to 75% lowered P95 from 37.8 to 28.0 ms at the same draw-call count. In a separate dense-crowd case, two guard resizes were followed by 87.8 and 71.3 ms frames. | Reduced pixel count can help a fill-limited scene. A guard transition can also add a brief cost. Measure settled fixed scales and guard transitions independently. |
| [Maintenance VII-B and VII-D](maintenance-vii-summary.md) | Sharing work in the figure wish refresh reduced the recurring cost in a separate crowd benchmark. Reusing road-height context reduced `view.sync` by about 0.7–1.2 ms across VII-D measurements, with smaller changes to frame P95. | Periodic figure work and per-frame 3D transforms are independent levers. The crowds, camera and traffic load differ from the traffic-light fixture. |
| [Maintenance VIII](maintenance-viii.md) and [Android benchmark guide](../docs/dev/android-perf.md) | The launcher checks installed APK hashes and preserves build and device provenance, including when reusing an existing APK. | Keep these checks in the device workflow. Reuse an old measurement only when its production-code revision, fixture and conditions are applicable. |

### Frame chronology from the previous stress A/B

The [previous raw A7 runs](benchmarks/traffic-lights-a7-2026-12-19.json) preserve whole-frame intervals even with probes disabled. Split each 25 s window into five 5 s bins using accumulated `frame_ms` and compute nearest-rank P95 per bin. This independent reanalysis uses `s1-03` and `s1-04` for the two fixed-resolution signalized runs and `g1-02` for the guard-on signalized run. The windows are unchanged from the prior A/B.

| Feature, six lights active | 0–5 s | 5–10 s | 10–15 s | 15–20 s | 20–25 s | Frames >40 ms | Longest run >40 ms |
|---|---:|---:|---:|---:|---:|---:|---:|
| Fixed, overview A | 41.1 | 42.9 | 42.9 | 48.6 | 48.3 | 58 | 4 |
| Fixed, overview B | 40.9 | 43.1 | 39.4 | 47.8 | 47.4 | 53 | 4 |
| Fixed, junction A | 45.0 | 43.2 | 47.6 | 46.8 | 48.3 | 64 | 2 |
| Fixed, junction B | 44.5 | 43.5 | 47.6 | 46.8 | 47.9 | 68 | 2 |
| Guard on, overview | 49.3 | 43.5 | 42.9 | 47.7 | 48.1 | 67 | 4 |
| Guard on, junction | 46.1 | 44.4 | 46.5 | 47.0 | 47.7 | 65 | 4 |

In the fixed-resolution lights-off runs on both revisions, the last two overview bins had P95 33.7–34.6 ms and the junction bins 33.6–34.9 ms. With lights active, 7 of the 23 frames over 50 ms were followed by a frame over 40 ms. The longest fixed-resolution signalized frame was 63.47 ms at 9.5 s in overview A. The late-window excess persists with the guard on. These traces show recurring short spikes rather than the extended chains observed in the older VI-E5 fixture. They carry no per-frame subsystem timestamps, so the spikes cannot yet be attributed from these traces alone.

### Script cost from the previous overview probes

The following are means of the two instrumented overview runs per condition, in ms per frame. Indented scopes are included in their parent. This comparison uses the 1280×768 overview and avoids mixing the cab renderer or the smaller junction viewport into the averages.

| Scope | Regular main | Regular feature off | Regular feature on | Stress main | Stress feature off | Stress feature on |
|---|---:|---:|---:|---:|---:|---:|
| Road traffic | 3.55 | 3.65 | 4.73 | 10.44 | 10.45 | 12.57 |
| ↳ Advance road vehicles | 2.99 | 3.07 | 3.24 | 8.69 | 8.70 | 9.30 |
| 3D controller | 6.71 | 6.68 | 6.10 | 7.99 | 7.93 | 7.76 |
| ↳ Synchronize the 3D view | 5.24 | 5.21 | 4.73 | 6.32 | 6.26 | 6.08 |
| ↳ ↳ Payload synchronization | 2.49 | 2.48 | 2.14 | 2.44 | 2.42 | 2.24 |
| ↳ ↳ ↳ Read payload state | 0.95 | 0.95 | 0.88 | 0.91 | 0.91 | 0.91 |
| ↳ ↳ Synchronize traffic lights | – | – | 0.02 | – | – | 0.04 |
| Train processing | 1.71 | 1.74 | 1.78 | 1.70 | 1.73 | 1.66 |
| **Sum of the three outer probes** | **11.98** | **12.07** | **12.61** | **20.13** | **20.11** | **21.99** |
| Draw calls per frame | 309 | 310 | 337 | 328 | 329 | 369 |

Road traffic already added about 6.9 ms per frame between the two layouts on main, as road vehicles increased from 8 to 24 and crossing geometry changed. This is a joint scaling observation. On the lit feature, `traffic.process` grew by about 2.1 ms in the stress overview, of which about 0.6 ms was inside `traffic.advance`. The unseparated traffic work cannot be attributed entirely to the state machine from these probes. Model LOD updates averaged under 0.10 ms and environment synchronization under 0.04 ms in these windows. Zero geometry builds were reported in the instrumented views. Draw calls increased with the lights, whereas light state synchronization remained small. The table does not measure renderer command submission, materials, physics, general allocation cost or GPU execution in isolation.

## Interpreting the instruments

- The game runs Godot Compatibility. Use the viewport GPU timing only when it produces a meaningful positive signal. Earlier A7 tests obtained zero from that timer. A timer delta, GPU occupancy, draw-call count, a presentation interval and a GPU frame duration are distinct measures. [Godot RenderingServer reference](https://docs.godotengine.org/en/stable/classes/class_renderingserver.html)
- Use per-frame Godot scopes to locate script work and Perfetto scheduler events to separate CPU execution, runnable time and sleeping/blocked time on identified threads. Correlate timestamps before assigning a slow game frame to system events. Android presentation data may be unavailable for an app SurfaceView. [Perfetto CPU scheduling](https://perfetto.dev/docs/data-sources/cpu-scheduling) · [Perfetto FrameTimeline](https://perfetto.dev/docs/data-sources/frametimeline)
- `CpuProbe` inclusive scopes contain their children. Use exclusive scopes for a summed breakdown, and retain an unaccounted portion for work outside measured scopes. Scheduler, render, GPU and frame intervals can overlap. A mixed trace cannot be added into one frame budget without reconciling its time boundaries.
- Isolated diagnostic switches change work and can change simulation or presentation. Keep their results alongside the baseline with the exact switch and observed activity. Preserve normal quality, population and behavior in final frame-time measurements.

## Follow-up measurement on Galaxy Tab A7

### Stress cab with all road vehicles moving

Each cab window ran first in a fresh stress fixture and all 24 road vehicles moved. Matches use the same car and its starting position, a 1280×768 3D viewport with sun shadows and model LOD enabled, the frame guard off and a 25 s clean window. With lights on the cab car follows the live traffic state, so the camera traverses a different distance. The lower draw-call count in the lit cab is a property of the sampled paths and camera positions.

| Cab condition | Mean (ms) | P50 (ms) | P95 (ms) | P99 (ms) | Max (ms) | Road travel (map units) | Frames >40 ms |
|---|---:|---:|---:|---:|---:|---:|---:|
| Main, no lights | 31.7–31.8 | 31.8–32.1 | 37.4–37.8 | 41.4–41.9 | 54.5–61.8 | 32,904–33,015 | 12–15 |
| Feature, no lights | 31.6–31.8 | 31.6–32.0 | 37.2–37.8 | 41.9–42.9 | 53.5–60.8 | 32,380–33,001 | 10–16 |
| Feature, six lights | 34.5–34.8 | 33.8–33.9 | 45.2–46.5 | 51.4–53.4 | 56.2–67.3 | 25,344–25,595 | 74–81 |

Two repeats per condition (`p1-01` to `p1-06`). No vehicle overlaps were detected. Both signalized cab windows recorded 61 state changes. Later windows without lights in this sequence had only 17–22 road vehicles moving. Their results are kept in the raw data and excluded here. The earlier overview comparison, in which all 24 moved, is the stress overview baseline.

The follow-up fresh 30 s cab windows (`p4-01` to `p4-04`) gave P95 **38.1 / 37.6 / 47.7–47.8 ms** for main without lights, feature without lights, and feature with lights. All 24 moved, with 39,241–39,307 map units of road travel without lights and 30,522–30,720 with lights. Train travel was 12,117–12,329 across all four windows. Each lit run registered 74 signal changes.

### Same-frame attribution and probe overhead

The fresh-junction triplet, measured without detailed probes, gave P95 **35.0 / 34.9 / 47.3 ms** for main without lights, feature without lights and feature with lights. All three runs had fresh starting traffic. The detailed trace uses a separate overview test at the same fixed scale. M0 retains the per-frame recorder and lightweight overlay timestamp. The probe arm enables the additional nested GDScript timing scopes.

| Overview, same diagnostic build | Mean (ms) | P50 (ms) | P95 (ms) | P99 (ms) |
|---|---:|---:|---:|---:|
| Lights off, M0 (`p7-06`) | 30.9 | 31.0 | 35.2 | 38.8 |
| Lights off, detailed probes (`p7-07`) | 33.5 | 33.6 | 37.9 | 42.5 |
| Six lights, M0 (`p7-04`) | 34.7 | 34.1 | 46.4 | 50.5 |
| Six lights, detailed probes (`p7-05`) | 42.3 | 38.6 | 57.4 | 68.3 |

Detailed probes increased P95 by 2.7 ms without lights and 11.0 ms with lights, in this single pair per condition. They also changed the number of frames in which traffic used extra substeps. Use these traces to locate work, with probes disabled for smoothness. The instrumented six-light overview spent 19.21 ms/frame in `traffic.process`, including 14.56 ms in `traffic.advance` and 2.52 ms in `_step_signals`. The latter includes 1.89 ms for demand checks and 0.32 ms for publishing. These figures are intentionally reported as instrumented and inclusive. They explain where that run spent time. The prior coarse-probe values are closer to the ordinary traffic cost.

In the six-light M0 overview, 86 of 1,154 frames executed a 2D signal overlay draw. Its median duration was **11.33 ms**, ranging from 10.96 to 13.48 ms. Frames with the draw had a whole-frame median of **47.66 ms**, versus **33.77 ms** on other frames. Of 72 frames above 45 ms, 65 included the draw on the same frame. Conversely, 65 of 86 draws crossed 45 ms. The execution path is `RoadTraffic._step_signals` → `Roads.refresh_signal_visuals` → `Roads._draw_signals`. The 3D canvas cull mask prevents drawing those pixels to the screen, but the callback still executes and builds the 2D drawing commands. Reducing the size of the 3D buffer does not save that CPU work. The separate 3D lens synchronization scope averaged about 0.04 ms per frame in the detailed run.

A separate read-only audit inspected two earlier signalized overview traces. Every frame above 45 ms in the audited sample occurred either on the revision change (112 of 121) or within the following two frames (nine). Almost every event at lag zero used one road substep. The nine trailing frames used two. This supports traffic catch-up as an amplifier on some frames, following the first slow frame. It does not account for the initial overlay draw.

### Single-factor isolation

The 40 s stress overview comparison `p7-11` → `p7-12` suppressed only queuing of the culled 2D light redraw. The state machine, published aspects, 3D lights and normal view settings remained in use. Overlay draws fell from 87 to zero and **P95 fell 46.03 → 37.96 ms, P99 51.55 → 40.68 ms, mean 34.30 → 33.32 ms**. All 24 road vehicles moved in both runs. The compared road travel was 40,612 vs 40,206 map units, train travel 12,721 vs 12,719 and signal changes 105 in both. Draw calls averaged 372.0 vs 372.7. Median 3D viewport CPU time stayed 3.43 ms. This isolates an already-culled CPU draw as the primary cause of the excess tail in this scene. The remaining mean cost is shared across traffic and other systems.

The viewport GPU timer returned zero throughout the captured Compatibility windows. These zeros are treated as unavailable. A scheduler trace in the lit stress overview showed the app's Godot game/GL thread executing for about 44.1 s in a 45.0 s interval, with about 0.29 s runnable but waiting for a core. That supports a CPU-bound game thread during this scenario. SurfaceFlinger GPU-completion waits are downstream compositor activity and do not provide the app's GPU frame time.

The two unlit 45 s traces showed similar CPU occupancy (44.0 s executing, 0.31–0.34 s runnable-wait). High game-thread utilization already existed on main. In the lit trace, almost all samples with a known frequency while that thread ran were near 2.016 GHz, and the thread ran on the faster cluster. Device snapshots reported thermal status 0 and battery temperature 26–29 °C. These measurements provide no evidence that thermal throttling or scheduler contention caused the paired P95 gap. GPU counters and a separate timed Godot render thread were unavailable. The 3D viewport CPU timer is an additional narrow measure of rendering work and must not be added to the GLThread CPU total.

Suppressing only live 3D lens synchronization (`p7-13`) or hiding the signal model roots (`p7-14`) left P95 at **46.1 / 46.3 ms**, compared with **46.0 ms** in `p7-11`. Each is one diagnostic window. They reinforce the overlay result and provide no evidence that light meshes, materials or buffer submission are the dominant source of this tail.

Removing only pedestrian blocking (`p7-16`) left P95 at **46.4 ms** with 105 state changes. Removing the 12 walkers for one diagnostic run (`p7-15`) moved P95 to **41.6 ms** and state changes to 77. That diagnostic changes both pedestrian work and the demand seen by the controller, so the 4.5 ms P95 difference is not a standalone estimate of pathfinding or animation cost. No population or safety limits were changed in production. The matching unlit overview control (`p7-17`) measured **34.8 ms P95** and **30.6 ms mean**. The residual after skipping overlay paint in the lit case is about 3.1 ms P95 and 2.7 ms mean in this comparison. It is not wholly assigned to a single subsystem.

## Ranked costs and next performance window

The order accounts for both sustained cost and large excursions. Numbers from a different historical fixture are labelled. Any estimated saving is per frame in the named workload and should be tested independently. The estimates cannot be added to predict P95.

| Priority | Evidence and scaling | Candidate and expected benefit | Effort and risk |
|---|---|---|---|
| 1. Hidden 2D signal paint on aspect changes | 11.0–13.5 ms on a redraw in the six-junction fixture, with an 8.1 ms observed P95 delta in the isolation. Every change in the base paints all installed posts in the overlay. More posts and signal changes increase the amount and frequency of work. The regular scene stayed within budget with four junctions. | Skipping hidden paint and refreshing on map return saved 9.1–9.4 ms P95 in the production stress overview pairs and 7.6–7.7 ms in the cab. | Small and localized. Return-to-map tests cover stale paint including while paused. |
| 2. Road vehicle update and reserve/crossing work | Main overview grows from 3.55 ms for eight vehicles to 10.44 ms for 24 in different layouts. About 8.69 ms of the stress result is vehicle advance. Per-vehicle work grows with active traffic and local conflicts. Changes in road and crossing geometry are mixed into these two samples. | Measure active-vehicle and candidate-set size with fixed topology. Then reuse existing per-step candidates and static geometry lookups where validity is established. A 10% reduction of observed advance would be about 0.9 ms in the stress overview and 0.3 ms in regular. | Medium to high. Collision, reservations and rail clearance need deterministic replay and targeted tests. |
| 3. 3D scene synchronization and payload updates | 4.7–5.2 ms in the regular overview and 6.1–6.3 ms in stress. Payload synchronization is 2.1–2.5 ms including state reads. Scene cost reflects world state, visible models and dynamic transforms. Model LOD updates alone average under 0.10 ms here. Historical VII-D removed about 0.7–1.2 ms from `view.sync` in its workloads. | Attribute position changes versus repeated writes and DTO reads. Reuse unchanged transforms or per-frame snapshots where the existing ownership permits. A 10% reduction in `view.sync` would be roughly 0.5–0.6 ms. | Medium. Verify culling, seasonal transitions, rebuild boundaries and cab pose interpolation. |
| 4. Signal demand and pedestrian/rail interaction | The controller alone costs 2.52 ms/frame in the heavily instrumented lit stress overview, of which 1.89 ms is demand. On the prior lighter probes, all traffic together gains 1.1–1.4 ms in regular and 2.1–2.8 ms in stress on activation. `_signal_demand` examines arms, the lead and other cars on their lanes, and connected rail feeders. The two fixtures change both junction and vehicle counts. | If needed, separate repeated queries by changed lane and stable geometry. Timing only `_publish_signal` gave 0.32 ms with detailed probes. Avoid production caching or changing demand cadence until its saving and invalidation are measured. Expected gain from publishing alone is sub-millisecond. | Moderate for publishing, high for demand caching. Guard against stale pedestrian links, rail occupancy and fairness changes. |
| 5. Rail processing | Around 1.7–1.8 ms in regular and 1.7–1.9 ms in stress in these overview probes. The number of trains rises from three to five. Terrain, consist and track movement also differ, so this observation does not isolate a marginal per-train cost. | Measure transform/occupancy work by the number of moving consists and carriages. Try retaining read-only per-track lookups. A 10% gain here would be around 0.2 ms. | Moderate to high if it touches train progression or crossings. Lower priority for this fixture. |
| 6. Figure movement, wishes and navigation | The earlier crowded VII-B figure fixture spent 51.0 ms of CPU per second on the periodic wish refresh before its accepted optimization. This is separate from the current figure mix, which retains 12 stress walkers and shows different travel on green and red. Dense traffic probes do not independently time broad pathfinding and figure animation. | Attribute walking, route choice and animation separately in a representative dense crowd after the traffic work. No current A7 saving estimate. | Medium. Preserve availability of destinations, group behavior and existing animation quality. |
| 7. Rasterization, submission and isolated engine stalls | An older A7 scene showed about 9.8 ms P95 benefit from a smaller physical viewport. The current signalized stress tail persists when the guard lowers its scale. Hiding light meshes makes little difference here. Workload and camera position affect draw calls, overdraw and shadows. | Compare fixed scales, shadow passes and presentation separately on a renderer-bound baseline, and sample shader/cache/physics events during cold or isolated stalls. Estimate for the current tail is unsupported. | Diagnostic work first. Retain the approved art, production scale policies and shadows. |

No scene geometry rebuild was recorded in the unchanged instrumented overview and junction windows. In the clear-weather overview the `view.environment` script scope was under 0.04 ms/frame. These windows give no basis for ranking active construction, weather changes, native physics or allocation churn as confirmed steady bottlenecks. Object counts are not allocation rates. Train and road motion are implemented in game scripts even with physics processing present, and the engine's coarse physics monitor cannot attribute individual allocation or physics stalls.

## Production optimization

`474de118` changes the rendering path only. In `scripts/roads.gd` the signal overlay skips painting when its canvas layer is culled. When the map returns, `scripts/view3d/view_mode.gd` restores the canvas mask and requests a fresh paint, including when time is paused. The regression check in `tests/cull_render_checks.gd` failed both without the cull guard and with the guard alone. It passed with both changes (192 checks in `view_cache`). Full on the clean candidate passed 18/18 suites and 17,413 checks with verified provenance. Independent Sol 6.2 Medium review approved, with two P3 notes about one empty redraw on map return and the limits of visual regression coverage.

A separate windowed PC check compared base and candidate at 1280×720. The fixture changed to winter and night while in 3D, set the road aspect to all red and the pedestrian aspect to green, then returned to 2D while paused. The PNGs were byte-identical (SHA-256 `0354f6df95bfe3ec9d2a6e2ba21990717622de9e012e26d20c1c9f5cc7cbed96`). This checks that one transition and scene. It does not assess on-device rendering.

The production A/B uses exact feature base `814f85a2` and candidate `474de118` with the same benchmark harness on both. Each 30 s sample starts a fresh instance of the fixture. The frame guard is disabled for a fixed-resolution comparison. Whole-frame measurements keep the detailed timing scopes and system tracing off. The test deliberately preserves the same road, train and figure populations in both arms. Per-run checks confirm APK identity, active traffic and live pedestrian and vehicle signal changes.

| Scene | Mean A → B (ms) | P50 A → B (ms) | P95 A → B (ms) | P99 A → B (ms) | Max A → B (ms) |
|---|---:|---:|---:|---:|---:|
| Stress, lights on, overview | 34.8–34.9 → 33.8 | 34.3 → 34.1–34.2 | **47.6–47.8 → 38.4–38.5** | 50.2–51.3 → 41.5–46.4 | 55.0–62.2 → 54.2–70.1 |
| Stress, lights on, cab | 35.2 → 34.0–34.1 | 34.4–34.5 → 34.1–34.3 | **47.3–47.4 → 39.6–39.8** | 52.9–53.5 → 42.0–42.6 | 56.3–73.5 → 54.7–56.8 |
| Stress, lights off, overview | 31.1 → 31.4 | 31.2 → 31.4 | 34.9 → 35.7 | 38.2 → 40.1 | 52.7 → 53.0 |
| Regular, lights on, overview | 27.2 → 27.1 | 27.3 → 27.4 | 31.6 → 31.2 | 38.6 → 32.7 | 42.3 → 39.8 |

Two paired repeats in opposite order for each lit stress view. The other rows have one pair each. All 24 road vehicles moved in every stress window, and 7 of 8 moved in each regular window. Candidate stress windows also logged 11,815–12,253 map units of train travel. The fraction of overview frames above 40 ms fell from 8.5–8.6% to 1.9–2.4%. In the cab it fell from 11.7–11.9% to 3.9–4.2%. One candidate overview had an isolated 70.1 ms frame. The lights-off stress pair differs by 0.8 ms P95 and 0.3 ms mean. The prior lights-off comparisons across game revisions also had small differences. The fix is an early return in an already-culled signal draw path. This pair does not establish a sustained regression without lights or provide enough repeats to rule out small effects.

## Release assessment

Recommend including the optimized Traffic Lights I in the next release. The candidate kept the approved visuals and behavior, passed the Full profile and independent review, and met the tablet target in the two measured signalized stress views. The stress cab is close to 40 ms and some individual frames still exceed the budget. The optimization removes a demonstrated source of those spikes. It does not consume any of the later work on traffic, 3D synchronization or crowds. A broader, separate performance window should start with the first remaining item in the ranked table and quantify overlap with the stress cab before changing production behavior. Direct app GPU frame time, isolated allocator cost, independent one-factor scaling of the junction count and Moto G73 remain open.

## Reproduction and data

- [Diagnostic commit and harness](https://github.com/radimdvorak/vlacky/tree/788d9262141d2466d87c6a744d9e0d86228266fb/tools/diag/traffic-lights-a7). The branch contains the source patches, runner, scenario plans and Perfetto config. All four harness patches were checked against their stated base revisions.
- Build in separate temporary checkouts for `main`, `feat`, `base` and `cand`, at `783c0ad4`, `f523e63e`, `814f85a2` and `474de118` respectively. Apply the corresponding harness patch and commit it locally for build provenance. From each checkout run `tools/android.ps1 -Release -WalkProbe -Output <measurement-root>/apk/<side>.apk`. Keep the device on one SDK ADB server. With the checkouts at `<measurement-root>/<side>`, run the diagnostic branch's `run-a7.ps1 -Root <measurement-root> -Plan <plan9-candidate-ab.json> -Device <serial>`. The runner invokes `performance_android.ps1` with `-KeepInstalled`. Plan 7 reproduces the fresh junction controls, recorder/probe comparison, scheduler traces and the one-factor diagnostics. Use comparison arms and not the intentionally stationary or disabled diagnostic settings as release measurements.
- [Fresh runs and analysis](https://github.com/radimdvorak/vlacky/tree/788d9262141d2466d87c6a744d9e0d86228266fb/work/benchmarks/traffic-lights-a7-2026-12-19) preserve 39 runs, raw frame-time arrays, compact per-frame probe series, request/device metadata, APK hashes, and scheduler summaries. APKs, full scheduler traces and wrapper logs are retained under `%TEMP%\vlacky-tl-a7b\`. The [previous A/B archive](benchmarks/traffic-lights-a7-2026-12-19.json) preserves 16 runs including the two pilots.
