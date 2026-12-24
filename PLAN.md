# Vláčky development plan

Only open tasks and ideas. Finished features are in the [README](README.md), released changes in the [CHANGELOG](CHANGELOG.md), and earlier decision-making in Git history and the `work/` documents. When working, respect [AGENTS.md](AGENTS.md).

## Next steps

1. **Try with the child on the tablet:** the new bottom bar (four blocks, Voda (Water), Místa (Places), Doprava (Transport)), the playground, the bus turnaround, the garden, the filling station and carrying a figure by sailboat between piers, sailing on streams with pools and small bridges; verify discoverability of touches and naturalness of reactions; look over the new distant forests (HLOD) when zooming and in the cab. At the same time, through longer play, check smoothness (traffic step 1/20 s, fog at 85% resolution, switching of crown LODs), heating and behavior when returning from 3D to 2D.
2. **Picturesqueness further:** the track edges are done (B-lite, coarser gravel, seamless joints of the ballast bed and rails; [work/railside-painted-pilot.md](work/railside-painted-pilot.md)); next the water banks and the tunnel (see [below](#picturesqueness--details-and-irregularities)). Meadow, field, road verges and tree trunks are done; the headroom on A7 is small, so measure every addition first (`-Profile fieldroad_cost` and the like).
3. **Performance, open items:** see [Performance and measurement](#performance-and-measurement).
4. **Linux package:** verify the experimental Linux package in regular play on desktop Linux (e.g. Steam Deck) before possibly including it in a release.
5. **Translations of game texts:** Czech remains the source; move the texts into Godot translation tables (`tr()`, CSV/PO), English first. Decide what to do with texts drawn in `_draw()`, with names of places/figures and with longer texts in the parents' menu; make sure longer English labels fit into buttons without reading (children do not read, but parents do).
6. **Sentry on Linux:** `tools/sentry-sdk.ps1` prepares native libraries only for Windows and Android, therefore the Linux build omits error reporting. Add the Linux libraries with the same SHA-256 verification, enable the DSN in `tools/linux.sh` (the in-game default still off), verify startup and a test report, and update `PRIVACY.md` if this changes anything.
7. **First 3D shadow frame:** a one-off ~500 ms spike at the first allocation of the directional shadow atlas (it existed already before the new little-animal models). The benchmark warms it up before measuring (`experiments/view3d/animal_prewarm.gd`); solve production warm-up separately with regard to shadow masks on A7/G73, repeated re-enabling of the shadow and measurement on devices. [Details](work/character-art-iv.md#měření-první-stínové-atlasové-špičky-jen-benchmark)
8. **Further animations of figures and little animals:** idle animations and waving (VI-D), skeletal animation, torso tilting and arms on rigid parts ([VI report](work/character-art-vi-integration.md)).
9. **Freeze on first entry into 3D:** with a cold cache, on A7 the first entry into 3D and the first animated figures take 4–5 s, in a larger test world up to 8.5 s. Prepare the shaders during loading (candidate: draw the walk materials of both groups off-screen, estimate +4–5 s of cold loading) and repeat the measurement from [VI report, part B](work/character-art-vi-integration.md#b-první-spuštění-shaderů-na-a7-ve-skutečné-hře).
10. **Consistent pause:** pausing is to stop the whole game simulation, including figures and little animals already walking and other movements driven by tweens (`scripts/cargo.gd`; check `fuel_station.gd`, `rail_feature.gd`, `track.gd`, `train.gd`, `view3d/world_view.gd`). UI and music tweens are not to be paused. This is shared simulation, so delegate.

## Ideas with priority (after figures)

- **Astronomical Sky (real night sky and celestial phenomena in 3D):** a five-stage concept ([work/astronomical-sky.md](work/astronomical-sky.md)). **Stage I – Starfield + Noc (Night) mode** is released in `0.38.0`, **Stage II – Moon & Sun** in `0.39.0` (§11–§12), **Stage III – Deep Sky** (Milky Way, real planets and a shared visibility model) in `0.40.0` (§13), **Stage IV – Planetarium** (constellations with illustrations, sky observation, optional voice, telescope; IV-A–IV-E) in `0.41.0` ([§14](work/astronomical-sky.md#14-etapa-iv--planetarium-koncepce-a-plán-vedoucí-2026-12-14)). Remaining:
  1. **Verification on devices:**
     - longer live play with the child on the tablet: automatic day and seasons, sky observation and telescope;
     - physical touch controls including Android Back in observation and telescope;
     - readability of the Moon's crescent on the phone.
  2. **Planetarium voice:** the user listens to the narrated names (samples in `%TEMP%\vlacky-asky4-voice-samples\`, produced via `tools/astronomy/build_voice.py`). Based on that, regenerate individual recordings if needed. The voice remains optional and off by default.
  3. **IV-F Observatory:** a small observatory in Místa (Places) (2D and 3D, four seasons, LOD, a destination for figures, entry into observation). A separate stage; will most likely require a new building type in the saved world.
  4. **Telescope and planetarium details:**
     - phases of Venus and Mercury in the `standard` fallback;
     - occultation of planets by the Moon;
     - more pronounced Saturn rings in `standard`;
     - some illustrations almost disappear in winter snowfall, because snowfall strongly dims the stars.
  5. **Moto G73, cab:** P95 about 37 ms, above the limit of 33.3 ms. It was the same already in 0.40.0, optimize separately. Planetarium and telescope meet the limit on G73 (measured at the revision before finalization). G73 was not measured at the final revision 0.41.0, so a short check remains, including `eyepiece_bright` in `standard`. Since VIII-E, `-ReuseInstalled` verifies the SHA-256 of the installed APK; the “different APK → install” branch remains to be tried on a device.
  6. **Stage V – Sky Events:** shooting stars and meteor showers with real radiants, planetary conjunctions, lunar/solar eclipses and gentle optional notifications.
- **Precipitation intensity:** an option to set the intensity of rain / snowfall.

## Known bugs

- **P3 — `Main._begin_feature` with the Stanice (Station) tool fails on an out-of-range index** (`Toolbar.FEATURE_ACTIONS[_tool]` in the function `_begin_feature`, `scripts/main.gd`; existing since 0.38.0). It cannot be triggered by ordinary touch or mouse: the station goes through `_begin_station_placement` and the other callers are guarded. It shows up only on a direct API call in a test or tool (`_select_tool(Action.STATION)` + `_begin_feature(pos)`). Fix: a `FEATURE_ACTIONS.has(_tool)` guard directly in the function and a test.

- **Physical touch verification of the Planetarium on the tablet:** the entry-star touch edge cases from C0 (a canceled press arming the star; a second finger hijacking the pending press; an armed press surviving a cab-picker round trip; same-frame Android Back re-entry) were fixed and covered by routed-input tests in VIII-C (`scripts/view3d/sky_explorer.gd`, `scripts/view3d/view_mode.gd`, `tests/astronomy_test.gd`). Physical touch verification on the tablet (returning from the Planetarium, “Vrátit pohled dopředu” button, multi-finger touch, Android Back) and Moto G73 verification remain open; details in [work/maintenance-viii.md](work/maintenance-viii.md).

- **Open after VIII-E (tools and tests):** flaky check of figure eviction `tests/character_lod_checks.gd:5673` (1 of 5 runs, did not recur in 10 more, cause unknown); `Performance` cannot be run locally in a release environment (a Godot build with `disable_path_overrides=no` or an exported test runner is missing); `tools/performance_android.ps1` without `-KeepInstalled` still uninstalls the benchmark; some Godot launchers remain without process-tree watching (list in [work/maintenance-viii.md](work/maintenance-viii.md)).

## Known bugs from story scenarios

Uncovered by `tests/story_simulation_test.gd` (profile `Story`) and the nightly simulation.

1. **P3 (proposal) — Undo after figure steps:** a figure that picks up a crate (`scripts/produce_takers.gd:85–91`) writes a step into the Undo history. If the player makes a stroke and a figure then follows it, Undo returns the crate, not the player's stroke. To decide: whether figure steps belong in Undo. The same phenomenon prevents, in `aids_midwalk_infra_move`, restoring a deleted sidewalk via Undo after a walk, so there the child lays the sidewalk again with a stroke.
2. **Night live-play detector — uncovered situations (record only):** chain waiting behind a car stopped by the child (`tests/simulation/play_watch.gd`, `_held_set`) has the rules for the level crossing, the stop line and the junction owner verified only by hand-built tests in `play_traffic` (`_stopped_car_*`); these situations have not yet appeared in random simulations. Two deliberate limits are in [docs/dev/testing.md](docs/dev/testing.md): a car at a junction with another free exit via `_free_exit` has its waiting excused until it finds it, and a car at the stop line before a level crossing closed only by held cars is reported. First compare a finding in these situations with these limits. The detector continues to watch for real deadlock from saved worlds ≤ 0.28.
3. **Detector, rail-held excuse (P3 from review):** the child-stopped train flag relies on `train.stopped`, which the game also sets for depot and garage stops. The station and end-of-line exclusions have no dedicated test.

## Performance and measurement

Done and documented in `work/` ([cpu-cost](work/cpu-cost.md), [render-cost](work/render-cost.md), [gpu-cost](work/gpu-cost.md), [fog-cost](work/fog-cost.md), [lod-silhouette](work/lod-silhouette.md), [tree-trunk-study](work/tree-trunk-study.md), [painted-meadow-organic](work/painted-meadow-organic.md), [painted-fields-roadsides](work/painted-fields-roadsides.md)). Open:

- **3D `stress` on A7 above 40 ms (a separate performance problem):** after Maintenance VI (VI-E, 2026-12-10), P95 on Galaxy Tab A7 in `stress` `near` is 42.1 ms and `cab` 44.2 ms (steady state 40.9 / 41.7), map 33.6 ms. This is the total frame load (simulation, `view.sync`), not stutters or needless drawing; it is addressed by the follow-up tasks in [Performance after Maintenance VI](#performance-after-maintenance-vi-separate-tasks). Data: [work/benchmarks/maintenance-vi-e-final-a7-2026-12-10.json](work/benchmarks/maintenance-vi-e-final-a7-2026-12-10.json).
- **Frame guard in the A7 overview:** steps 1 and 2 give the same 70% of the original resolution, so the return to 80% takes one calm window longer (the wait can even double). Adjust only if it is visible on the tablet ([VI report](work/character-art-vi-integration.md)).
- **CPU `stress` on A7:** the ≈ 5 ms of update outside the probes has no proven cause (hypotheses in `work/cpu-cost.md`); measure directly on A7, only then consider changing the data model (transferring only changed vehicles to 3D).
- **Traffic after turning left on A7:** giving way to oncoming traffic (`acbe51c` vs `577c50d`, 2026-12-01) added in 3D `stress`/`gameplay` ≈ 1 ms of CPU update (+3.5%) and 1–2 ms of P95 in scenes with traffic; the car park crossed the 40 ms limit (P95 39.8 → 41.8). In 2D only +0.08 ms of traffic computation. First, on A7, use the `cpu_probe` probe to split the time between the priority computation (`road_traffic.gd`) and the switching of car lights in 3D, then save in a targeted way (e.g. consider only cars near the line, change lights only on a state change) and re-measure against `577c50d`. Low priority, imperceptible to the eye.
- **GPU:** `regular` in the overview is pixel-bound; there is no direct GPU measurement on A7 (neither RenderDoc nor AGI tried). The only proven lever without changing the appearance is resolution. Reduce meadow overdraw only artistically (work the flower patches into the base, requires image comparison).
- **Fog:** the engine computes all of it in ~8 ms; for now 85% resolution. The cause of the cost is not verified.
- **Crown LOD:** after unifying the width (0.5) a jump in surface structure may remain; possibly a fine vertex structure in LOD1 and LOD2.
- **Large 3D world on Moto G73 (target P95 ≤ 33.3 ms):** measured 2026-11-26; the limit is the **GPU (fill rate of distant groves), not the CPU** (update ≈ 6–9 ms, traffic only 2 cars; the `hitch_world` recorder confirmed: even the worst frames have render 32–40 ms and no frame above 100 ms). The map is bounded by the 30 FPS ceiling (mean ≈ 33.3 ms), its P95 is only jitter. HLOD v2 is verified on the phone as a benefit (−3.4…−5 ms, switching without spikes), v1 was removed in Maintenance IV-D. Overview/close-up remain ≈ 37–41 ms mean / 51–56 ms P95. Thinning of distant forests is measured (`grove_diag`): ≈ 1.3 ms per 10%, the default 70% is already at the 30 FPS ceiling in the overview; the main headroom is missing **close up** (≈ 53 ms), where forests hardly matter. The close-up cost was mainly the sun shadow; since 2026-11-28 the phone has painted masks in the overview (close up 33.3 / 39.9 ms at 2000×900, previously 42.5 / 53.4 ms at 1400×630), cab with sun 34.1 / 44.5 ms. What remains is to verify the cab P95 in actual play. [work/3d-phone-large-world.md](work/3d-phone-large-world.md).
- **HLOD v2 with the child on the tablet:** try zoom around 55 units, camera movement, four seasons and evening in ordinary play; assess whether the change of shape of distant crowns does not matter in a picture the child knows.
- **3D rebuild after an edit on A7:** after caching `configure`, lamps and shadow masks, editing one cell of a large world takes ≈ 1.0–1.3 s (previously 3.1–3.7 s), a cold build ≈ 2.9–3.0 s. Since 2026-11-28 masks are drawn 4× faster, on first opening of 3D and switching to evening on worker threads after display, and the evening set only on switching (on Moto G73: masks filled in within 1.2 s, evening within 2.2–2.5 s, edit +40–100 ms). On A7 re-measure `painted_prepare` and the edit; `ground_shadows` during an edit was 0.4–0.6 s.
- **3D world preparation:** cold entry ≈ 0.7 s and first frame ≈ 1 s, the expensive phases are `scenery_terrain` and `scenery_meadow`; improve only with a measured reason (profile `prepare`).
- **Post-maintenance verification on devices (deferred, was not a blocker before releasing 0.32.0; the new figures are measured on A7 and Moto G73 in [work/character-art-iii.md](work/character-art-iii.md)):**
  - **Galaxy Tab A7 (`4f20c08` vs `4bca66f` A/B without detectable regression, target P95 ≤ 40 ms, [3d-gameplay-tab-a7-2026-12-07.json](work/benchmarks/3d-gameplay-tab-a7-2026-12-07.json)):** 1 run per configuration (smaller differences are within noise, not a proven speed-up/slow-down); `regular` 7/7 ≤ 40 ms (`22,2–34,6 ms`, Δ −0.85 to +0.10 ms, guard 0), `gameplay_forest` (HLOD v2) 6/6 ≤ 40 ms (`18,5–25,4 ms`, guard 0); `stress` exceeds 40 ms in 6/7 cases on both revisions (an existing CPU limit of 29–30 ms update already before maintenance, not a new regression).
  - **Moto G73 (target P95 ≤ 33.3 ms):** 3 gameplay runs measured at `7fa4150` ([3d-gameplay-moto-g73-2026-12-07.json](work/benchmarks/3d-gameplay-moto-g73-2026-12-07.json): `regular` 6/7 ≤ 33.3 ms, `cab` 33.9 ms / first segment 42.0 ms; `stress` 5/7 ≤ 33.3 ms, `cab` 35.8 ms / first segment 50.5 ms, `driver` 33.5 ms, `driver_fog` segment 39.9 ms; `gameplay_forest` 6/6 ≤ 33.3 ms). Remaining: paired A/B on Moto G73 against `4bca66f` and the remaining items of the matrix from [work/maintenance-iv.md](work/maintenance-iv.md) (a separate verification activity before release).
- **Aliasing of fields in the distance:** fine furrows and crop rows below one pixel gently ripple when the camera moves. The depth part is fixed; a possible distance LOD for crops and furrows wants its own A/B and approval of the appearance, not a speculative change ([work/3d-surface-flicker.md](work/3d-surface-flicker.md)).

**Commands for measuring on A7** (serial number from `adb devices`; keep the benchmark installed because of Family Link):

```powershell
adb devices
$device = "SERIOVE_CISLO_Z_ADB_DEVICES"
.\tools\experiment-3d-android.ps1 -Device $device -KeepInstalled -Fixture regular -Profile gameplay
.\tools\experiment-3d-android.ps1 -Device $device -KeepInstalled -Fixture stress -Profile gameplay
# A/B s herním vykreslováním: -Profile lod_cost | trunk_cost | meadow_cost | fieldroad_cost | fog_cost | gpu_cost | render_cost
```

The benchmark must not install/overwrite the regular game or its user layout, nor turn off Family Link notifications. Do not label a profile with a fixed simulation step as real FPS. The `tablet` profiles (`gpu_cost`, `render_cost`) disable model LOD; game rendering is used by `gameplay` and the `*_cost` profiles except these two. A purely documentation change needs no game tests.

### Performance after Maintenance VI (separate tasks)

Maintenance VI (separating 2D and 3D rendering) is **completed** ([work/maintenance-vi.md](work/maintenance-vi.md#15-závěrečné-shrnutí)). The only production change is VI-B1; on A7 it sped up 3D worlds with playgrounds (S2 `near` P95 82 → 49 ms) and boats (S3 57 → 43 ms), the ordinary `stress` only slightly. Follow-up tasks, each separately and with approval (not started):

- **`view.sync`, remaining costs:** the transfer already skips unchanged transforms. After making vehicle height cheaper, the costs of reading cargo DTOs and a detailed breakdown of active animations are open. See [Maintenance VII-D](work/maintenance-vii-d.md).
- **Drawing of active playgrounds in 2D** (below).
- **Planetarium hitches on A7 (2026-12-21):** the eclipse button's day→evening jump (`Main.go_to_sky_instant` with the full `_apply_environment`, same path as the atlas's exact-time jump on main) costs one 453 ms frame; the first Jupiter telescope open costs one 169 ms frame (texture load 5 ms, the rest first draw). Measure both on main first, then spread the work. Data: [work/benchmarks/planetarium-balloon-a7-2026-12-20.json](work/benchmarks/planetarium-balloon-a7-2026-12-20.json).

**Drawing of active playgrounds in 2D:** active playgrounds are redrawn every frame in 2D (`Playground._draw` ≈ 1 ms/f on PC and ≈ 4.5 ms/f on A7 per playground); with six playgrounds the A7 2D map has P50 68 ms against 28 ms in `stress`. B1A does not address this (3D only). A separate future task (do not implement yet; first measure in 2D on A7 with scenario S2, do not worsen the appearance or the timing of the swing/merry-go-round). Possible directions:
  - separate static and dynamic drawing of the playground (base, structure, snow vs. swing, merry-go-round, children);
  - cache of the fixed geometry (precomputed triangles/`BatchCanvas` as with O2 for figures);
  - update only the moving parts (separate nodes or drawing layers for the swing and merry-go-round, redraw only on an angle change);
  - reuse prepared draw commands (a recorded `CanvasItem` with a transform instead of a new tessellated batch every frame).

## Picturesqueness — details and irregularities

**The first artistic pilot, once the rendering cost has been determined:**

The track edges are done; remaining:

1. **Banks:** small stones, reeds, cattails, occasionally water lilies; follow on from the already existing sandy bank. Do not confuse with the planned gentle movement of drawn strokes on water.
2. **Buildings and stations:** restrained variants of window boxes, shutters, benches, chimneys and climbing greenery, without covering doors or passengers.
3. **Fields and seasons:** a few straw bales, uneven rows, spring petals, autumn leaves and winter tracks.
4. **Later:** a gentle breeze in nearby grass, reeds and little flags; test as a separate cheap animation.

The same seed and position of decorations in 2D and 3D; shared atlases in 2D, opaque shared meshes/`MultiMesh` and distance hiding in 3D, changes only of affected chunks. Respect seasons and LOD according to `AGENTS.md`. First a visual comparison of all seasons and both views, then an A/B performance test of `regular`/`stress`. Do not keep any newly added details if readability or performance worsens.

## Open verification on devices

- **Play with the child:** playground and merry-go-round (including touches when zoomed out), bus turnaround and two buses, a figure's path between playground/garden/house, garden and harvest, filling station and its interactions. Watch for understandability without reading and whether automation does not disturb free play.
- **Traffic and building:** overtaking and slowing of cars in bends; T/X connections and sharp roads, forest paths and rocking; building under vehicles, moving a train set with cargo, previews, trash bin and Undo/Redo. In dense worlds check the response to longer strokes and exceptionally long frames.
- **3D on Moto G73 and Galaxy Tab A7:** level crossings across bridges, tunnels, cab and the camera from behind a vehicle, looking around and vehicle selection, LOD when zooming, winter and evening light. A long run with real traffic, heating and battery. In particular the cab in fog and the return of sharpness after the guard intervenes; after releasing 0.20.2, verify that the regular stutters when looking at the landscape have disappeared. [gameplay measurement](work/3d-gameplay-tablet.md), [fog](work/3d-fog-guard.md), [masks](work/3d-painted-tablet.md).
- **Sailing on streams:** measured on A7 (scene `gameplay_boat_streams`, P95 ≤ 37 ms). Remaining: Moto G73, readability of the hourglass on the tablet display and longer play with several boats and pools.
- **Water when zooming on Moto G73:** on A7 the fix is verified including distant surfaces (a real lake beyond the focus at 252.9 units, synthetically 333.3; [work/3d-surface-flicker.md](work/3d-surface-flicker.md)). On the phone the same profile remains, mainly PowerVR and switching the resolution 1.25 ↔ 1.5.
- **Content and stability:** on A7 complete verification of rocks, playgrounds, lamps and the garden in 2D/3D and during rebuilds; for lamps, placing rows and light on facades/bridges. Go through the new zebra crossings, wooden pedestrian crossings, footbridges and adaptive heights of 3D bridges with the child (including performance measurement on A7): a figure waiting for a train, a car braking, underpasses below bridges and snowy variants. Saving during walking or play, going to background, pause, music, optional Sentry diagnostics. [Crash reports](work/crash-reporting.md).
- **Planetarium from a balloon on the tablet:** a landscape tap flies the balloon, Android Back leaves the planetarium and the telescope (adb taps do not reach the buttons, so this needs a finger); readability of the Sun warning on a small portrait screen.
- **Compatibility:** APK and MSI updates preserving the saved world, switching the control appearance, other GPUs and window sizes. A possible Mobile/Vulkan comparison on A7 exclusively as an isolated benchmark, not a change of the game's renderer.

## Junctions and signs

Gradually, try each step before the next:

1. **Try the signs on the tablet:** discoverability of tapping a junction and cycling the main road, readability of signs at normal zoom and in 3D (the yellow area of the main road is darker in 3D), the length of the 8 s guard on a busy main road. Readability of the blinker and brake lights of waiting cars (2D and 3D) and the length of waiting of left-turning cars in a stream of oncoming traffic (about 1.5 s).
2. **Traffic lights on devices:** try placement and touch preview with the child on Galaxy Tab A7 and Moto G73. Measure Moto G73 with `-KeepInstalled` and use the [whole-frame profiling report](work/performance-profiling.md#ranked-costs-and-next-performance-window) to prioritize the next performance window.
3. Later consider simultaneous passage of non-crossing paths through an unsignalized junction, if priority signs and traffic lights alone are not enough.

### Dense unsignalized grid deadlock

- Reproduce in a separate checkout of the recorded baseline `c1364192` with Godot 4.7.2. Import project assets first if needed. Run the benchmark script from the Traffic Lights I checkout by absolute path, in a window:

  ```powershell
  & $env:GODOT_CONSOLE --path "$baseline" --resolution 1280x720 --script "$trafficLightsCheckout/tools/traffic_lights_bench.gd" -- --scenario=stress_no_signals --seconds=12 --liveness=240
  ```

- The fixture builds a 2×3 grid with six unsignalized junctions and six zebras, then starts 20 cars, four buses and five trains. A stall means an active car stays within 20 map units for over 40 simulated seconds. Inspect the `TL_BENCH` output, especially `liveness.longest_wait` and `stalled_now`. On the recorded baseline the queue formed near the middle junction at `(1248, 1254)` in 2/2 runs, with 10 vehicles still stuck at 240 s and a longest wait of 225.3 s. The feature branch reproduced it in 1/2 runs with the signals off. See `long_liveness_240s` in the [raw PC results](work/benchmarks/traffic-lights-pc-2026-12-18.json).
- Isolate the reservation or queue cycle, reduce it to a deterministic regression case, and verify recovery on an unsignalized layout while preserving collision clearance.

### Mutual-block recovery follow-ups

- **Device verification**. Galaxy Tab A7, stress cab, A/B/B/A on 2026-12-23: P95 40.68 ms with the patience rule against 40.61 ms before it, so both are just over the 40 ms limit. Since then the traffic light demand is evaluated only in the green window where it can matter and unchanged signal states are not republished (PC bench, six junctions: `_step_signals` mean about 127 → 68–71 µs, demand calls −24%, publish calls 7,200 → 20 per 1,200 steps); sampling demand at intervals was rejected because it delayed one switch by 1.27 s in a late-arrival scene. The effect on the A7 stress cab is not measured yet: an A/B/B/A run on the tablet remains (limit 40 ms). Moto G73 is not measured.
- **Overlap of oncoming vehicles in tight bends**. The `_oncoming` spacing exception lets bodies overlap briefly, and a turn may start from that overlap. It clears by itself; revalidate if tight-bend overlaps feel frequent in play.
- **Linked zebra on a hairpin**. Add a full patience-recovery scene with a red linked zebra. The existing `play_roads` case covers queue release after green.
- **Long overlaps while passing**. A passing vehicle must still complete its STOP, so it can stand inside a vehicle waiting at the same line, and a bus crawls slowly through a tight bend: up to 5.5 s on 24 measured starts and 3.6 s in the `hairpin_bus_car_lanes` scene; most are under 3 s. Two impatient vehicles going the same way can also travel on top of each other until their ways part (21 s once in 146 starts); looks only.
- **Trains and turning vehicles**. A vehicle turning beside the track is held by neither the gates nor the train, so their bodies can touch. This predates the patience rule and happens about as often as before it: 233 episodes against 231 on 24 measured starts.
- **Cars placed right in front of a held train**. Two cars put on the rails just before a train that is held from the first frame can shuffle back and forth there for good (one measured start; it also jams without the patience rule). Accepted, no rule for it.

## Driving road vehicles

The current Free Drive contract is in [ARCHITECTURE.md](ARCHITECTURE.md#free-drive).

**Upcoming:**

1. **Verify active Free Drive on devices.** Drive cars, buses and loaded trucks near and on bridges and level crossings in 3D on Galaxy Tab A7 (frame P95 ≤ 40 ms, no headroom in the cab) and Moto G73 (≤ 33.3 ms). The [Moto G73 comparison](work/benchmarks/free-drive-moto-g73-2026-12-24.json) met the target with AI traffic, with only 0.170 ms to spare in one cab run. Check the cost of rebuilding the obstacle grid in dense forests. Then play with the child and check whether the pedals, the wheel, bus doors, the rails and the gates are understood without reading.
2. **Choose the way** (not started, separate from Free Drive): a vehicle driving by itself shows large arrows before a junction, a tap picks the exit, without a tap it draws as today. One wished exit per vehicle; `_plan` already accepts a given exit. `_free_exit` must not silently override the choice, except to clear a level crossing.

## Trucks and crates

1. **Ramp / warehouse by the road** with a pile of crates, where the truck stops like a bus.
2. **Transshipment point train ↔ warehouse ↔ truck** with little helpers as at stations.
3. **Wishes with a little crate** at houses, the garden and the playground as an invitation, not a task.

## Smoother 3D bus and flatbed truck

Status: planned, not started. 3D looks only: no change to 2D art, gameplay, saving, sizes or clearances. The user approves the look at stage 1 before the rest is built. Geometry work is delegated and reviewed.

**Today.** Both vehicles are hand-made boxes from `scripts/view3d/actors.gd` (`road_vehicle`, `_flatbed`), also with model LOD on: `model_lod.gd::_base_mesh` packs the same boxes per kind, colour, LOD (and winter for the truck). The `"bus"` branch of `detail_models.gd` is not used by the game. There are no baked bus or truck `.res` files.

### Design: rounded wooden toys

Shared: bevelled, matte bodies; dark half-round wheel arches; cream hubcaps; inset dark-framed glass; round headlights, wrap-around bumpers. Player colour stays the dominant colour. No textures or new assets.

- **Bus, one long loaf-shaped silhouette:** side profile with rounded nose and tail, raked windscreen, shallow domed cream roof with one small hatch, waist stripe, two large rounded window bays per side centred on the seats, painted door on the platform side (verify which side; the door stays static).
- **Truck, short tall cab plus low open deck:** rounded cab with raked windscreen and domed roof in the player colour, small mirrors within the envelope, grille; a visible step down to a planked deck with headboard, low rounded drop sides with stakes, tailgate and rear mudguards.

Glass stays opaque on the windscreen, rear window and truck cab. Bus side bays stay open so passengers remain visible; transparent panes (one more draw call per bus) are not part of this plan.

### Fixed anchors (model units, +X is front)

| Item | Keep |
|---|---|
| Envelope | body X ±0.58, lamps ±0.595, Z ±0.265 (mirrors included), bus top ≤ 1.0 with snow, truck top ≤ 0.87 (snow ≤ 0.92) |
| Wheels | radius 0.11, centres X ±0.371, Y 0.13, Z ±0.23; matches `ROAD_AXLE_HALF` in `infrastructure.gd` |
| Bus passengers | seats X ±0.24, floor Y 0.38 (`road_car.gd`, `_seat_height`); window sill ≤ 0.50, header ≥ 0.86, no pillar in front of a face |
| Truck crates | exactly two live crates at X −0.38 and −0.04, base `BED_HEIGHT` 0.48, scale 0.70; nothing solid above Y 0.48 inside their footprint, rails ≤ 0.57; no painted or baked extra crates |
| Lamps | current brake and blinker positions; headlights and tail lamps at the current Y/Z |
| Interaction | cab-picker tap point (0.33, 0.8, 0) stays on the truck cab; camera heights in `view_mode.gd` unchanged |

### Implementation

- New `scripts/view3d/road_vehicle_models.gd` builds both bodies at runtime for LOD 0–2. `actors.road_vehicle` keeps its signature and delegates the two long kinds to it; the car is untouched. Both the LOD path (`model_lod`) and the no-LOD path (`world_view._vehicle`) keep using it.
- Profiles with arch cut-outs are concave: triangulate with `Geometry2D.triangulate_polygon`, not the fan in `detail_models._prism` (the rounded-box code in `_box` can be reused). Confirm that `pack_meshes` merges the result into one surface and one draw call.
- Use only the player colour, its `darkened(0.25)` and fixed colours. `world_view._recoloured` rejects other derived colours and falls back to a separate build per model.
- Lamps: LOD bus lamps are derived from the mesh bounds (`actors._baked_lamps`), so mirrors or bumpers would move them. Give bus and truck explicit `LAMP_LOOKS` entries with today's effective positions.
- Keep wheels detectable for `tests/bridge_height_view_checks.gd` (cylinders at Y 0.13 before packing), or update the measurement together with the model.
- On completion update `ARCHITECTURE.md` (new module) and `CHANGELOG.md`.

### Stages

1. **Look, LOD 0 only.** Add `tools/road_vehicle_capture.gd` (real window, `view.model_lod_enabled = true`, output in `%TEMP%\vlacky-*`). Capture before, then after, from identical cameras: three-quarter front and rear, side, top, normal play distance, two player colours, bus with two passengers, truck empty and with two crates. Record triangles per vehicle. Show the pairs and wait for approval (at most three visual rounds).
2. **LOD and seasons.** LOD 1 keeps silhouette, arches and glass, drops mirrors, stakes and trim; LOD 2 keeps body, roof, cab/deck split and wheels. Proposed triangle ceilings per vehicle: 3000 / 900 / 250. Check there is no visible popping when zooming.
   - Winter: snow on both roofs. The bus has none today, so add the season to its template key and extend the winter rebuild and `"snow_truck"` look in `world_view.gd` to the bus.
   - Spring, summer, autumn: identical by design. 2D is unchanged; the 2D bus has no winter variant (existing gap, out of scope).
   - Render 3D and 2D in all four seasons, plus evening with brake lamps and blinkers, bridge underpass, forest road and terminal.
3. **Verification.** Run `tests/run.ps1 -Profile UI`; extend existing view suites only: both kinds simplify at each LOD, envelope and top height hold, bus winter swaps live, passengers and crates stay on their anchors, lamps keep position, Free Drive and cab picking work.
4. **Performance.** Paired before/after runs on one fixture with at least two buses and two loaded trucks actually moving (current fixtures have buses only, so add trucks for both revisions). Limits for whole-frame P95: Galaxy Tab A7 ≤ 40 ms, Moto G73 and PC ≤ 33.3 ms. A7 `stress` already exceeds its limit, so require no measurable regression there. Use `-KeepInstalled`; report unmeasured devices.

### Risks

- A7 headroom is small: rounded geometry may cost more than expected, especially in shadows. Lower LOD 0/1 segment counts first.
- Arches and rounded corners can take room from crates, passengers or the clearance envelope.
- Small details may vanish or shimmer at play distance; judge the look there, not only in close-ups.

## Seasonal themes

An optional festive layer tied to the season and calendar, without changing game rules and without burdening the readability of tracks or performance on the tablet (shared models and layers in 2D and 3D, verify in both views and in Večer (Evening)).

1. **Try Advent / Christmas with the child:** the arrival of the little star button, Christmas decorations, a snowman, caps and stylized smoke on the tablet (performance on Galaxy Tab A7 is measured within the limit P95 ≤ 40 ms: [work/christmas-a7-perf.md](work/christmas-a7-perf.md), [work/chimney-smoke-experiment.md](work/chimney-smoke-experiment.md)).
2. **A small wreath on the front of the locomotive (after trying on the tablet).**
3. **Further times of year (later):**
   - **Spring / Easter:** colored eggs by bushes and in the garden (reaction to touch), blossoming trees, dandelions, a bow/basket for the bunny.
   - **Summer / holidays:** parasols and blankets by lake shores and piers, flag garlands at stations/playground, strawberries/cherries in the garden, evening fireflies by the forest and water.
   - **Autumn / harvest and lanterns:** pumpkins by houses and in the garden (a gently glowing lantern in the evening), paper kites, straw bales in fields, piles of leaves with a reaction to touch.

## Further prepared work

- **3D preparation and reliability:** shorten only proven expensive phases, verify splitting of work during rebuilds and the first GPU frame on the tablet. Keep an eye on shadow masks when houses, terrain, season and weather change; address projection of masks onto raised objects only on a real visual need. [Preparation](work/3d-preparation.md), [shadow masks](work/3d-painted-tablet.md).
- **3D models:** A/B verify painted details in an opaque atlas instead of needless geometry, and fine vertex colors on vehicles or tunnels. Extend LOD to locomotives, buses and little animals after separate verification of scale, cab, boarding and cargo; [models](work/3d-models-all-platforms.md), [figures](work/3d-character-lod.md), [painted human](work/character-art-ii.md). Check readability of edges and flickering of details in motion; for tunnels, in particular the crossing of the shell in a sharp bend ([diagnostics](work/3d-tunnel-surface.md)).
- **Landscape and appearance:** slow drawn strokes on water, possibly two gentle layers of distant hills; always first a visual experiment with performance measurement. Extend 3D garden watering with a watering can, drops and darker wet soil as in 2D; extend the garden further with flowers or a gazebo only according to the child's play. [Garden](work/garden.md).
- **Lamps and filling station:** consider lamps along adjoining segments and on bridges, limiting expensive preparatory operations, switching off a lamp individually. In 3D, add to the filling station a hose, a reaction of the pump stand and evening light, only if the current quality and performance allow; [lamps](work/lamps-hybrid.md).
- **Stutters outside 3D:** verify long building sequences and road previews; split a possible expensive preparation of a large 2D world into frames. For the garden, investigate half-second 2D frames, although they were recorded even without it. [2D performance](work/performance-report.md).
- **Nature sounds:** a separate `Ambient` slider does not exist yet and is not shown in the Zvuk (Sound) panel. The `Ambient` bus is ready; add the slider only with the first ambient sound.
- **Android diagnostics:** verify a Sentry message, offline queue, native crash and symbols; if needed, add classification of termination due to memory using `ApplicationExitInfo`. Do not take the absence of a crash report as proof of OOM. [Procedure](work/crash-reporting.md).
- **Invitations to play:** gentle connected reactions of the surroundings (the gardener waves to a passing train, the bunny reacts to a little crate, a child on the slide waves); possibly rocking of a wagon also in 3D. Must not trigger further tasks or several concurrent distracting animations. Later an alternating switch with priority of a manual tap and an observation mode “Nech to běžet” (Let it run). Verify that automation does not take the game away from the child.

## Building aids

The first stage and Stages E, F and G (90°/45° Grid for roads/paths/sidewalks, Magnet and Grid for houses, gardens, playgrounds and lamps, carrying over access paths when moving, automatic sidewalks along new and existing roads with footbridges over streams, inserting pedestrian crossings by tapping a road in the Chodník (Sidewalk) tool, and the `Village` simulation profile) are in `main` ([work/building-aids.md](work/building-aids.md)).

- **Building Aids II ([concept](work/building-aids-2.md)):** remaining, in a separate branch:
  1. **Stage H:** Grid for tracks (straight segments, parallel lines and smooth curves respecting radii and connections).
- **Verification on devices:** try the Grid (90° and 45°), Magnet, automatic sidewalks, tapping a crossing on a road (including threshold sensitivity when zoomed out), snapping of gardens/playgrounds and lamp rows with the child on a small phone and a tablet (discoverability of buttons, connecting in bends, readability of signs).
- **Further measurement of 2D building:** on A7 the road draw cache, the obstacle prefilter, lightweight `Landscape` invalidation, sidewalks, lamp rows, a long road stroke and automatic sidewalks are measured ([results](work/building-aids.md#doplňující-měření-2d-stavění-na-a7-chodník-dlouhý-tah-lampy)). What remains is to measure the same 2D load on Moto G73 ([Benchmark](tools/road_preview_diagnostics/README.md)) and the impact of the 45° grid (`road_grid45`, `open_road_grid45`) and other aids from Building Aids II on A7 and Moto G73.
- **Later:** country road, village/town street and avenue; plots, fences, front gardens, village greens and squares.

## Unordered ideas

- **Passengers in the boat:** weights and choice of destination by length of voyage.
- **Turning the boat in a pool.** Examine the possibility of safely reversing direction in the middle of a stream when the boat in a pool has enough room to turn.

- A separate garage for cars with an opening door (different from the locomotive depot).
- A bus station with several bays and transferring passengers.
- A narrowed bus turnaround in the shape of a drop ([study](work/bus-turnaround-concepts.html)).
- More characters (e.g. a bear), benches and further small reactions of animals or passengers.
- Manual barriers and signals; a switch lever and choosing a car's direction at a junction.
- Editing lake shores with a brush and moving watercourses.
- **Boats on the pond — further stages.** A steamer with slow paddle wheels, puffing, a short toot and a lit cabin at night. A detail: measure the integrated boat with a passenger on Moto G73.
- Optional automatic adding of a train and a station, gentle zoom snapping around 100%.
- **Known limitation of priority at junctions:** when two cars without mutual priority arrive in the same simulation step, who goes first can depend by one tick on the order in which cars are processed (live membership in the approach lane, state set during the step, assignment of a free reservation). It causes neither a collision nor a deadlock (exclusive reservation and a free-space check). A complete solution = two-phase evaluation with duplicated car state in `road_traffic.gd` (`_advance`, `_junction_state`); do it only on a visible problem.

## Deferred

- Hills and real elevation terrain (slopes, ramps); original proposal in commit `a6dc78d` and [study](work/landscape-concept.html).
- A different toy: a space expedition (rocket, planets, narrated interesting facts).
