# Index of the `work/` folder

The folder contains working studies, benchmarks and proposals. Do not read all of it. First find the group below and open only the relevant file. Historical studies are closed background material for decisions, not current rules.

Historical studies remain in Czech.

## 1. Active references

Files that are read during work and are maintained.

- `ai-workflow.md`: agent roles, delegation, Relay and quotas
- `ai-workflow-evidence.md`: measured consumption and quotas when using the AI workflow
- `model-task-stats.md` + `.csv`: time, tokens, limits and review findings of delegated tasks by model (one row per task)
- `maintenance-audit.md`: audit of architecture and AI efficiency (Maintenance I)
- `maintenance-benchmarks.md`: frozen tasks T1–T4 and measurement protocol (Maintenance II)
- `maintenance-ii.md`: results of Maintenance II (probe isolation, AI context, test splitting)
- `maintenance-iii-a.md`: results of Maintenance III-A (preload cycles, dead 3D code, Main/WorldState interface, DDA O(1), unified constants)
- `maintenance-iii-b.md`: results of Maintenance III-B (narrowing of private contracts, saving/history parity `entity_state.gd`, instance `RenderOptions`, A/B measurement of PC performance and release export)
- `maintenance-iv.md`: results of Maintenance IV (test stability, determinism and traffic in simulations, CI cache + `upload-worker`, archiving of probes, removal of HLOD v1, PC A/B performance and the matrix of on-device measurements)
- `maintenance-v.md`: final evaluation of the whole maintenance window I–V (metrics before/after, tokens T1–T2, CI cache, ABBA PC performance, open mobile debt and long-term mode)
- `maintenance-vi.md`: Maintenance VI (completed 2026-12-10): audit of needless 2D/3D work, results of stages VI-A to VI-E and final summary (ch. 15); source material `maintenance-vi-a-2d-audit.md`, `maintenance-vi-a-3d-audit.md`, `maintenance-vi-a-measurement.md`
- `maintenance-vi-b1-benchmarks.md`: VI-B1 phase 1, fixtures S1–S4 and activity verification; `maintenance-vi-b1-results.md`: VI-B1 phase 2, A/B measurement of B1A–B1D on PC and A7, diagnostics and limits; `maintenance-vi-b1-final-a7.md`: protocol of the final A7 ABBA with the guard off, and memory
- `maintenance-vi-b2-smoke.md`: VI-B2-A (rejected) experiment E3, cost of 2D smoke and steam in 3D, scenario S5, A–D and decision
- `maintenance-vi-b2-landscape-atlas.md`: VI-B2-B/C (rejected) analysis of `Landscape._prepare_pending`, `VehicleAtlas` and `RoadCar`; PC landscape measurement: [benchmarks/maintenance-vi-b2-b-pc-2026-12-09.json](benchmarks/maintenance-vi-b2-b-pc-2026-12-09.json)
- `maintenance-vi-b2-mobile.md`: VI-B2 mobile measurement on Moto G73 5G (smoke S5 A/B/C/D, B2B on S4, production tablet/gameplay, switching and memory); Galaxy Tab A7 not verified
- `maintenance-vi-c-results.md`: VI-C (diagnostics, closed without change) residual work of the 3D tree in 2D: lamps, static lamp, FigureMove, mask run-out, memory and reset; PC + one A7 run; JSON [benchmarks/maintenance-vi-c-2d-after-3d-2026-12-09.json](benchmarks/maintenance-vi-c-2d-after-3d-2026-12-09.json)
- `maintenance-vi-e5-plan.md`: proposal of E5, diagnostics of slow frames on A7 (P50 vs P95), minimal measurement set; carried out, see results
- `maintenance-vi-e-results.md`: VI-E final shortened A/B 0.32.0 (`O1+O2`) vs production VI (`stress`, S2, S3 on A7, 30 s window + steady part), without regression; Moto G73 not measured
- `maintenance-vi-e5-results.md`: E5 results, harness `hitch_gameplay` (probes and also `-HitchNoProbes`), M0 probe overhead and M1 attribution of slow frames on A7 (primary vs consequent, H1–H5, clean run without probes); optional `-SteadyFromSeconds` in the ordinary benchmark
- `maintenance-vii-a.md`: Galaxy Tab A7, diagnostics of slow frames in the Character Art VI scene, load isolation in `regular` and a paired comparison with source 0.35.0
- `maintenance-vii-b.md`: optimization of wish refresh, functional parity, CPU breakdown on PC and smoothness comparison on Galaxy Tab A7
- `maintenance-vii-c.md`: Galaxy Tab A7, comparison of the physical 3D buffer, frame guard and frames from the display
- `maintenance-vii-d.md`: breakdown of 3D synchronization, road height precomputation and confirmation of the CPU saving on Galaxy Tab A7
- `maintenance-vii-summary.md`: final joint measurement on Galaxy Tab A7 and handoff of Maintenance VII for integration
- `maintenance-viii.md`: Maintenance VIII (**closed 2026-12-17**) — static audit and baseline (VIII-A), AI context consolidation (VIII-B), Planetarium bugfix (VIII-C0), testing productivity (VIII-D), tooling & automation (VIII-E), English developer documentation (VIII-B2), architecture & modularity (VIII-C), and final verification & closure (VIII-F); data [benchmarks/maintenance-viii-a-static-2026-12-15.json](benchmarks/maintenance-viii-a-static-2026-12-15.json), [benchmarks/maintenance-viii-a-testing-2026-12-15.json](benchmarks/maintenance-viii-a-testing-2026-12-15.json), [benchmarks/maintenance-viii-c-a7-2026-12-16.json](benchmarks/maintenance-viii-c-a7-2026-12-16.json)
- `character-art-vi.md`: Character Art VI — VI-A walk animation by vertex shader, VI-A2 rigid parts without a custom shader (long-term compatible fallback, functionally verified on Moto G73), VI-A3 gait (profile `cubic` accepted by the user as the default when animation is on; torso tilting only a documented experiment), A7 joint verification of the shader and rigid parts on Galaxy Tab A7, limit of animated figures and realistic A7 measurement (24 walkers, limits 32/16)
- `character-art-vi-b-plan.md`: original proposal of VI-B (carried out, the actual result is in `character-art-vi-b.md`)
- `character-art-vi-b.md`: VI-B animation of all 18 looks and seasonal clothing, geometry audit, PC A/B
- `character-art-vi-c.md`: VI-C animation of five little wooden animals by shader and rigid parts
- `character-art-vi-integration.md`: VI-Integration I — common limit, cache and instance lifetime, review, measurement on PC, A7 and G73 (`benchmarks/character-art-vi-integration-{pc,mobile,scaling}-2026-12-12.json`)
- `world-state.md`: read API and ownership of world state
- `release-actions.md`: releasing from GitHub Actions
- `crash-reporting.md`: error reporting via Sentry
- `building-aids.md`, `building-aids-2.md`: building aids and their second stage

## 2. Performance, benchmarks and measurement reports

Measured numbers and profiles. Numbers are not adjusted by estimate; new measurements belong in `benchmarks/`.

- [Maintenance IX](maintenance-ix.md) records the current A7 and PC evidence, traffic liveness, pause behavior and integration checks.

- [3D normals, embankments and steep ramps on Galaxy Tab A7](benchmarks/3d-normals-and-roads-a7-2026-12-27.json) – paired before/after (`bb34181c` vs `f6a9efe8` / `acb3b813` / `cdfe5a2f`) on Galaxy Tab A7 (`SM-T500`, `regular` gameplay + `large-3d.world.json` + `surface_flicker`, provenance verified; Moto G73 unmeasured)
- [Smoother 3D bus and flatbed truck on PC and Moto G73](benchmarks/road-vehicles-3d-2026-12-25.json) – paired before/after (`b0613e72` vs `9f4617c5`) on shared `regular` and `stress` worlds with 2 moving buses and 2 moving loaded trucks (PC ABBA `gameplay`, Moto G73 `large_world`; Galaxy Tab A7 unmeasured)
- [Choose the Way arrows on PC](benchmarks/choose-the-way-pc-2026-12-27.json) – A/B/B/A frame cost vs `d9d61856` following an AI car through a dense 24-vehicle junction grid (cab: feature median mean/P95 5.88/7.27 ms vs base 4.98/5.85 ms; chase: 6.45/7.56 ms vs 6.16/7.09 ms; 0 frames over 33.3 ms in all 8 runs) plus `vehicle_way` microbenchmarks (cached 7.3 µs, cold after a network change 42.6 µs mean; traffic step 1.90 ms with 0 wishes vs 1.97 ms with 1); a follow-up within-process ablation on the integrated tip finds no arrow cost above ~0.03 ms (frozen cab shown vs neither pooled 2.275 vs 2.274 ms), so the cab A/B delta is not the arrows — see `ablation_2026_12_27` in the JSON; PC only in that file, devices measured separately below
- [Choose the Way arrows on Moto G73](benchmarks/choose-the-way-g73-2026-12-27.json) – in-process on/off probe (two runs, cab+chase, 5 s blocks): medians on vs off 16.73/16.83 ms cab and 16.98/17.05 ms chase, on-P95 ≤21.3 ms against the 33.3 ms limit, guard never engaged; no A/B/B/A triggered
- [Choose the Way arrows on Galaxy Tab A7](benchmarks/choose-the-way-a7-2026-12-27.json) – same probe on SM-T500 (two runs): medians on vs off 16.92/16.91 ms cab and 19.22/19.22 ms chase, on-P95 ≤22.2 ms against the 40 ms limit, battery 21→20 % charging, thermal 0; no A/B/B/A triggered
- [Free Drive on Moto G73](benchmarks/free-drive-moto-g73-2026-12-24.json) – regular gameplay and 25 s cab A/B/B/A with AI traffic, plus a separate PC diagnostic of active driving and forest obstacle grid rebuilds
- [Benchmark of lead AI agents](ai-leader-benchmark.md) – course, quotas and independent assessment of the merry-go-round fix in three runs
- `benchmarks/`: JSON measurement results (Tab A7, Moto G73, PC); `latest/` is the last run, `optimization-baseline/` the initial state; Maintenance VIII-C Tab A7 check: `maintenance-viii-c-a7-2026-12-16.json` (`23f070e9`); final maintenance runs: `3d-gameplay-tab-a7-2026-12-07.json` (A/B `4bca66f` vs `4f20c08`), characters O/C on Tab A7 `character-art-ii-tab-a7-2026-12-08.json` (`9a664de`) and the check of the fine-tuned C `character-art-ii-tab-a7-final-2026-12-08.json` (`0ef71a6`) with the geometry manifest `character-art-ii-final-2026-12-08.json`, `3d-gameplay-moto-g73-2026-12-07.json` (`7fa4150`), character cache C/P/O `character-art-iii-v2-2026-12-08.json`, A/B of varied looks C/D on Tab A7 `character-art-iii-a7-2026-12-08.json`, Performance Recovery of character variants C/D/E/F/G/GA on PC `character-art-iii-perf-pc-2026-12-08.json` and on Moto G73 `character-art-iii-perf-moto-g73-2026-12-08.json` (`da0a86a`), final verification of Character Art III on Moto G73 `character-art-iii-final-g73-2026-12-08.json` (`9204c1b`) and on Tab A7 `character-art-iii-final-a7-2026-12-08.json` (`8ba046c`), reference PC audit of 2D/3D overhead (Maintenance VI-A) `maintenance-vi-a-pc-2026-12-09.json` (`e9d7262`, `5e54db9`) and measurement on Galaxy Tab A7 `maintenance-vi-a-a7-2026-12-09.json`; VI-B1 phase 2: `maintenance-vi-b1-pc-2026-12-09.json` (`307dfc0`), `maintenance-vi-b1-a7-2026-12-09.json` (`9fedc13`), diagnostics `maintenance-vi-b1-diag-2026-12-09.json`; VI-B2-A experiment E3 `maintenance-vi-b2-smoke-pc-2026-12-09.json`, VI-B2 mobile G73 `maintenance-vi-b2-mobile-g73-2026-12-09.json`; E5 M0 PC `maintenance-vi-e5-m0-pc-2026-12-09.json`, E5 M1 A7 `maintenance-vi-e5-a7-2026-12-09.json`; VI-C residual 3D work in 2D `maintenance-vi-c-2d-after-3d-2026-12-09.json`, VI-E final A/B on Tab A7 `maintenance-vi-e-final-a7-2026-12-10.json`
- `simulations/`: simulation results (`latest.json`, `road-profile-comparison.json`)
- Costs and performance: `performance-report.md`, `maintenance-vi-a-measurement.md`, `cpu-cost.md`, `gpu-cost.md`, `render-cost.md`, `fog-cost.md`, `weather-performance.md`, `simulation-performance.md`, `christmas-a7-perf.md`, `android-frame-hitches.md`, `powervr-shadows.md`, `lamps-pc.md`, `forest-road.md`
- [Whole-frame profiling on Galaxy Tab A7](performance-profiling.md): Traffic Lights I A/B, frame-time chronology and previous CPU/render studies.
- 3D measurement: `3d-camera-performance.md`, `3d-fog-guard.md`, `3d-pc-experiment.md`, `3d-tablet-experiment.md`, `3d-renderer-comparison.md`, `3d-phone-large-world.md`, `large-3d-world.md`
- Comparison JSON: `3d-pc-comparison.json`, `3d-tablet-comparison.json`, `3d-tablet-after-drawing.json`, `3d-tablet-after-merging.json`, `3d-tablet-after-simulation.json`, `3d-tablet-after-traffic.json`
- Test and simulation reports: `test-suite-report.md`, `building-simulation-report.md`, `story-simulation-report.md`

## 3. Game feature designs

Concepts and decisions about game features.

- Boats and sailboats: `boats-concept.md`, `boats-free-sailing.md`, `boats-model-proposal.md`, `boats-passengers-mvp.md`, `boats-piers.md`, `boat-streams.md`
- Celestial Atlas: `celestial-atlas.md` (concept, architecture and results of the Planetarium atlas, markers and object finding)
- Astronomical sky: `astronomical-sky.md` (concept of Astronomical Sky I–V, survey of data sources, architecture, prototypes and results of Stage I, contract and results of Stage II in §6–§12, summary of Stage III Deep Sky in §13); A/B performance benchmark PC + Tab A7: [benchmarks/astronomical-sky-i-2026-12-13.json](benchmarks/astronomical-sky-i-2026-12-13.json); Stage II: [Tab A7](benchmarks/astronomical-sky-ii-a7-2026-12-13.json), [Tab A7 after review](benchmarks/astronomical-sky-ii-a7-final-2026-12-13.json), [Moto G73](benchmarks/astronomical-sky-ii-g73-2026-12-13.json), [interim A7](benchmarks/astronomical-sky-ii-interim-a7-2026-12-13.json); Stage III: [Tab A7 A/B/B/A + PC A/B + standard](benchmarks/astronomical-sky-iii-a7-2026-12-14.json); Stage IV: [Tab A7 A/B/B/A + planetarium/telescope + standard + auto cycle](benchmarks/astronomical-sky-iv-a7-2026-12-15.json), [Moto G73 A/B/B/A + planetarium/telescope (standard)](benchmarks/astronomical-sky-iv-g73-2026-12-15.json); Celestial Atlas P3 benchmarks: [Tab A7](benchmarks/celestial-atlas-a7-2026-12-19.json), [PC](benchmarks/celestial-atlas-pc-2026-12-19.json); Celestial Atlas final measurement (72b69158): [Tab A7](benchmarks/celestial-atlas-final-a7-2026-12-19.json); Outer planets (Uranus/Neptune telescope): [Tab A7](benchmarks/celestial-atlas-outer-a7-2026-12-19.json); Planetarium from a balloon + safe Sun (branch 118c9689 vs main aa2d4c51, ABBA cab/near + six new scenes): [Tab A7](benchmarks/planetarium-balloon-a7-2026-12-20.json)
- Landscape and game elements: `garden.md`, `playground.md`, `rocks.md`, `road-geometry.md`, `traffic-lights.md` (PC A/B benchmark: [benchmarks/traffic-lights-pc-2026-12-18.json](benchmarks/traffic-lights-pc-2026-12-18.json))
- Tablet and controls: `3d-gameplay-tablet.md` (car park, depot, passengers), `3d-cab-selection.md` (switching cabs), `choose-the-way.md` (Choose the Way I: arrows that pick the exit of a self-driving vehicle), `free-drive-ii.md` (Free Drive II – Driving Experience concept and technical plan, Stages A–E)

## 4. Historical visual and 3D studies, HTML concepts

Studies of appearance, LOD and 3D views. Their conclusions are reflected in the code only partially; verify against `ARCHITECTURE.md` and the current code.

- LOD and models: `3d-model-lod-proposal.md`, `3d-model-lod-tablet.md`, `3d-model-lod-phone.md`, `3d-models-all-platforms.md`, `3d-model-textures-phone.md`, `3d-character-lod.md`, `3d-character-phone.md`, `character-art-ii.md`, `character-art-iii.md`, `character-art-iv.md`, `3d-detail-plan.md`, `lod-silhouette.md`, `forest-hlod.md`
- Character Art IV-A/IV-B (pilot and final variant C of all five species): `character-art-iv.md`, frames `character-art-iv/` (final `final-*.jpg`), geometry `benchmarks/character-art-iv-geometry-2026-12-10.json`, PC A/B O/C `benchmarks/character-art-iv-b-pc-2026-12-10.json`, repeated PC A/B `benchmarks/character-art-iv-b-review-pc-2026-12-10.json`, benchmark warm-up of the shadow spike `benchmarks/character-art-iv-b-perf-fix-pc-2026-12-10.json`
- Review IV-B (supports, seating and camera, LOD and style swap): `character-art-iv.md#review-iv-b`, PC A/B `benchmarks/character-art-iv-b-review-pc-2026-12-10.json`
- Character Art IV-C (final verification in the real Main and A7 O/C): `character-art-iv.md`, sheet `character-art-iv/final-verify.jpg`, maps `character-art-iv/final-map-O.jpg` and `final-map-C.jpg`, eye-level view `character-art-iv/final-animal-eye-O.jpg` and `final-animal-eye-C.jpg`, A7 O/C `benchmarks/character-art-iv-c-a7-2026-12-10.json`
- [Character Art IV-C cleanup](character-art-iv.md#iv-c-úklid): final C models in production, verification tool and [archive of variants O/A/B/C](https://github.com/radimdvorak/vlacky/tree/archive/character-art-iv-variants).
- [Character Art V](character-art-v.md) (seasonal clothing: pilot, production of all 18 looks in 2D and 3D and verification on Galaxy Tab A7; merged and released in 0.35.0): `character-art-v.md`, renders in `%TEMP%\vlacky-character-art-v-b-renders3\`, geometry measurement in `%TEMP%\vlacky-character-art-v-b-measure4\measure.json`, A7 runs in `%TEMP%\vlacky-tablet-3d-*\results.json` and `%TEMP%\vlacky-character-art-v-c-final\`; archived 2D winter optimization in branch `experiment/character-art-v-2d-optimization` (rejected, this branch remains in production)
- Traffic performance II (stage 0 A/B 474de118 vs ebd32991 on A7, stage 1 attribution of the road traffic cost, stage 2 exact optimisations, stage 3 A7 A/B/B/A verification): `traffic-performance-ii.md`, `benchmarks/traffic-performance-ii-stage0-2026-12-20.json`, `benchmarks/traffic-performance-ii-stage1-2026-12-21.json`, `benchmarks/traffic-performance-ii-stage2-2026-12-21.json`, `benchmarks/traffic-performance-ii-stage3-2026-12-21.json` (+ `-runs/`), harness `tools/diag/traffic-performance-ii/`
- Free Drive over raised road junctions and the assistant's wheel (A7 A/B/B/A, 053efecb vs b02aa3c8): `benchmarks/free-drive-raised-junctions-a7-2026-12-27.json`
- Single long frames in Free Drive on A7 (what caused each one, proposed fixes, 32e0bf15; two done, one dropped, PC numbers): `free-drive-hitches.md`, data `benchmarks/free-drive-hitches-a7-2026-12-28.json`
- Appearance and environment: `3d-visual-quality.md`, `3d-view-design.md`, `3d-preparation.md`, `3d-painted-tablet.md`, `3d-groves-light.md`, `3d-snow.md`, `3d-weather-phone.md`, `3d-surface-flicker.md`, `3d-road-surface.md`, `3d-tunnel-surface.md`, `hybrid-grove-shadows.md`, `lamps-hybrid.md`, `chimney-smoke-experiment.md`
- 3D field crops that lie down under a vehicle (looks, cost and pressing on Galaxy Tab A7, A/B/B/A): `field-crops.md`, `benchmarks/field-crops-a7-2026-12-27.json`; tracks of a really driven car and the return from the map: `benchmarks/drive-tracks-a7-2026-12-27.json`
- Piles that burst under a driven vehicle (decisions, cost and bursts on Galaxy Tab A7, A/B/B/A): `drive-piles.md`, `benchmarks/drive-piles-a7-2026-12-28.json`
- Muddy vehicles and foam wash at the filling station (`drive_wash` after PowerVR `unshaded` mud fix `d07177dc`, A/B/B/A): [Moto G73](benchmarks/drive-wash-g73-2026-12-28.json), [Galaxy Tab A7](benchmarks/drive-wash-a7-2026-12-28.json)
- Finished worlds (Vesnička, Městečko, U vody) on Galaxy Tab A7, four rounds from the first build to the final one (map P95 57 -> 23 ms in the town after cached figure pictures and faster routes; train cab 42-45 ms over a minute and the view from above 41-50 ms stay slightly over 40 ms, trees are about two thirds of the triangles): [finished-worlds-a7-2026-12-29.json](benchmarks/finished-worlds-a7-2026-12-29.json)
- Railway signals cost on Galaxy Tab A7 (`train_signals`, stress, off/on/on/off per view, two runs): [train-signals-a7-2026-12-29.json](benchmarks/train-signals-a7-2026-12-29.json)
- First 3D scene build on Galaxy Tab A7 before and after (town first build 4.76 -> 3.27 s, longest slice 560 -> 47 ms; measured before the review fixes): [report](benchmarks/a7-3d-entry-build-2026-12-29.md), [data](benchmarks/a7-3d-entry-build-2026-12-29.json)
- Painting and surroundings: `painted-fields-roadsides.md`, `painted-meadow.md`, `painted-meadow-organic.md`, `railside-painted-pilot.md`, `tree-trunk-study.md`
- HTML concepts: `bus-turnaround-concepts.html`, `landscape-concept.html`, `landscape-menu-proposal.html`, `landscape-proposal.html`, `seasons-proposal.html`, `3d-vehicle-controls.html`
- Images and frames (folders with the same name as the study): `forest-hlod/`, `large-3d-world/`, `lod-silhouette/`, `painted-fields-roadsides/`, `painted-meadow-organic/`, `railside-painted-pilot/`, `tree-trunk-study/`, `character-art-ii/`, `character-art-iii/`, `release-0.20.0-tablet-check.jpg`

The `.gdignore` in this folder prevents Godot from importing the contents of `work/`.
