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
