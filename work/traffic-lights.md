# Traffic Lights I — Automatically Controlled Road Signals

Concept, architecture, and staged implementation plan for automatically controlled road and pedestrian traffic lights in Vláčky (`feature/traffic-lights`, branched from `origin/main` at `c1364192`).

## 1. Goal and Game Direction

Traffic Lights I brings calm, automatically controlled road traffic lights to Vláčky, requested by a child who plays the game.

- **One-tap simplicity:** The player picks **Semafor** in the **Doprava** (`Action.SIGNS`) menu and taps any supported road junction (3-arm T/Y or 4-arm X, at any rotation angle). The game automatically inspects the junction geometry, places all signal posts, assigns compatible phase groups, and starts automatic traffic control.
- **No manual timing or simulator clutter:** No manual phase switching, interval editors, green waves, turn-arrow phase tables, fines, scores, or railway signals.
- **Playful and observable:** Unmistakable Czech signal sequence (**Red → Red+Yellow → Green → Yellow → Red** with an all-red clearance gap), tuned to Vláčky's vehicle speeds so a preschool child can watch queues form, colors cycle, and vehicles move smoothly without long waits.
- **Safe and backward compatible:** Signals never replace existing collision or reservation guards; junctions without traffic lights behave identically to `main`; older saved worlds load cleanly; worlds without traffic lights incur negligible runtime overhead.

## 2. Existing Architecture Fit

The implementation builds directly on existing Vláčky subsystems:

| Area | Existing Pattern | Traffic Lights I Reuse |
|---|---|---|
| Junction topology & anchoring | `scripts/road_signs.gd` (`RoadSigns`) anchors priority signs by junction position (`{"at": Vector2}`) and re-matches them after every `RoadNetwork.rebuild()`. | `scripts/traffic_lights.gd` (`TrafficLights`) stores position-anchored records (`{"at": Vector2}`), re-matches after every network rebuild, computes phase groups and post geometry (`marks`). |
| Traffic simulation | `scripts/road_traffic.gd` (`RoadTraffic`) runs deterministic fixed-step `step(delta, max_step)`, maintains `_lead_buckets` (O(1) incoming lane index), `_owners[node]` exclusive junction reservation, `_junction_hold` / `_hold_speed` smooth braking, `_maneuver_clear`, and oncoming left-turn yielding. | Signal FSM advances inside `RoadTraffic.step()` using `dt` (automatic pause, pointer-busy, and determinism). Demand uses `_incoming(lane_key)` (zero whole-world scans). Red/Red+Yellow/stopping Yellow holds via `HOLD_GIVE_WAY`; active turns always finish. |
| Pedestrian crossings | `scripts/walkways.gd` (`occupied_road_crossings()`, `rail_wait()`) and `scripts/figure_walks.gd` (`_step()` waiting before rail crossings). Zebras stand at `ROAD_JUNCTION_CLEAR = 74.0` px outside junctions. | Stage D links existing zebras within `PED_SIGNAL_REACH = 150.0` px of a signalized junction arm. `Walkways.pedestrian_signal_wait()` mirrors `rail_wait()`; figures already on the zebra finish safely; turning vehicles check exit zebras. |
| World state & persistence | `WorldState` owns saved arrays and derived marks (`road_signs` / `road_sign_marks`); `WorldStore` (`VERSION := 43`) validates optional keys (`road_signs`, `walkways`, `forest_roads`); `HistoryState` snapshots value arrays for Undo/Redo. | `WorldState.traffic_lights` (saved), `traffic_light_marks` (derived static placement, in 3D `signature()`), `traffic_light_aspects` + `traffic_light_revision` (derived live state, **excluded** from 3D `signature()`). Optional JSON key `"traffic_lights"` in `VERSION := 43` keeps full backward compatibility. |
| 2D & 3D rendering | `RoadSignArt` + `Roads._draw()`, `Walkways._crossing_overlay`, `SignModels` (`MultiMeshInstance3D` per cell + visibility range), `Actors.road_lamps` (shared unshaded bright lamp materials). | Dedicated `Roads._signal_overlay` `Node2D` redrawn only on aspect change (never re-runs `Roads._draw()`). `scripts/view3d/traffic_light_models.gd` builds static poles/housings/snow caps with LOD 0/1 and updates all live glowing lenses across the world via shared unshaded `MultiMeshInstance3D` batches (no dynamic light sources). |

## 3. Supported Geometry & Automatic Phase Grouping

A junction node `node` in `RoadNetwork` is valid for Traffic Lights I when:
1. `ports.size() == 3` or `ports.size() == 4`.
2. Arms are non-degenerate: every pair of outward unit arm directions satisfies `axes[a].dot(axes[b]) < 0.94` (≥ ~20° separation) and at least one pair satisfies `absf(axes[a].dot(axes[b])) < 0.866` (not a near-parallel retrace).
3. World limit not exceeded (`MAX_TRAFFIC_LIGHTS := 128`).

Unsupported taps (not near a junction, `< 3` or `> 4` arms, degenerate acute arms, already signalized, or limit reached) are safely rejected with visual feedback (brief red rejection marker / preview) and a clear Czech notice.

**Mutual exclusion with priority signs:**
- Placing traffic lights on a junction removes any existing `road_signs` at that junction in the same single Undo/Redo operation.
- Placing `SIGN_MAIN` or `SIGN_STOP` on a signalized junction removes its traffic lights in the same single Undo/Redo operation.
- Tapping `SIGN_ERASE` ("Guma" in **Doprava**) removes either signs or traffic lights (or both) at that junction in one Undo/Redo step, restoring default right-of-way rules.

**Orientation-independent phase grouping (`TrafficLights.phase_groups(axes)`):**
- **4-arm junction:** Sort arms cyclically by `angle()`. Form opposite pairs `P0 = [order[0], order[2]]` and `P1 = [order[1], order[3]]`.
  - If a pair is reasonably opposite (`axes[a].dot(axes[b]) <= -0.15`), keep it as one 2-arm phase.
  - If a strongly skewed 4-arm fan produces a pair with `dot > -0.15`, split that pair into two single-arm phases so acute neighbors never share green.
  - Order the straightest pair (smallest `dot`, tie-broken by smallest arm angle) as Phase 0 for deterministic canonical ordering.
- **3-arm junction (T / Y):** Find the straightest pair `(i, j)` minimizing `axes[i].dot(axes[j])`.
  - If `axes[i].dot(axes[j]) <= -0.35` (standard T or gentle Y): 2 phases — `[i, j]` (through road) and `[k]` (stem).
  - Otherwise (unusual fan): 3 single-arm phases `[0]`, `[1]`, `[2]`.

## 4. Stage A — Automatic Traffic Control FSM

Each signalized junction runs a deterministic FSM inside `RoadTraffic.step(delta, max_step)`:

- **Vehicle aspects:** `ASPECT_RED = 0`, `ASPECT_RED_YELLOW = 1`, `ASPECT_GREEN = 2`, `ASPECT_YELLOW = 3`.
- **FSM states:** `STATE_GREEN`, `STATE_YELLOW`, `STATE_ALL_RED`, `STATE_RED_YELLOW`.
- **Default timings** (tuned to `Car.MAX_SPEED = 80`, bus `65` px/s, deterministic `dt`):
  - `MIN_GREEN := 4.5` s
  - `MAX_GREEN := 8.5` s (maximum green while any conflicting group has vehicle or pedestrian demand)
  - `GAP_SWITCH := 0.4` s (after `MIN_GREEN`, switch promptly when the active group is empty and a conflicting group waits)
  - `YELLOW_TIME := 1.4` s
  - `ALL_RED_MIN := 0.6` s (extends dynamically while any vehicle holds `_owners[node]` mid-turn or a pedestrian is still finishing a conflicting zebra crossing; capped only by physical clearing — an active turning car always clears because `_owners[node]` is exclusive)
  - `RED_YELLOW_TIME := 1.0` s
- **Adaptive demand & fairness:**
  - Demand per incoming arm uses `_incoming(lane_key)` (`_lead_buckets`) within `maxf(PRIORITY_REACH, _key_trim(key) + 70.0)`. A lane whose front vehicle is manually stopped (`car.stopped`), retreating from a rail crossing, or dwelling/loading at a bus stop does not falsely trigger demand. A vehicle held before a railway crossing block that this junction's red keeps closed calls only through `_block_entry_demand`, while the block's exit is clear.
  - **No conflicting demand:** The junction stays calmly in `STATE_GREEN` without needless switching.
  - **Conflicting demand present:** Once `elapsed >= MIN_GREEN` and (`elapsed >= MAX_GREEN` or (`active_idle` and `conflict_wait >= GAP_SWITCH`)), transition `STATE_GREEN → STATE_YELLOW → STATE_ALL_RED → STATE_RED_YELLOW → STATE_GREEN` for the next cyclic phase with demand `(phase + 1 .. groups.size() - 1) mod groups.size()`. Round-robin cyclic selection guarantees bounded wait and zero starvation across 2- or 3-phase junctions.
- **Vehicle compliance & safety:**
  - **Already committed (`not car.turn.is_empty()`):** Always completes its turn; never stops inside the intersection.
  - **RED / RED_YELLOW:** Never claims `_owners[node]`, releases any unentered `_owners[node]`, brakes smoothly to the stop line via `HOLD_GIVE_WAY`, shows brake lights and turn blinker while waiting, and skips `_free_exit()` so waiting vehicles never run a red light.
  - **YELLOW:** Vehicles already within `YELLOW_COMMIT_DIST = 16.0` px of the stop line moving at `>= 35.0` px/s during the first half of yellow (`elapsed < YELLOW_TIME * 0.5`) may commit if `_maneuver_clear` and junction free; all others treat yellow as stop and brake smoothly. `ALL_RED` waits for committed vehicles to clear the junction before switching.
  - **GREEN:** Existing `_owners[node]`, `_maneuver_clear`, `_turn_blocked`, `_entry_reserved`, and `pedestrian_limit` still enforce collision-free entry and prevent blocking an occupied junction or blocked exit. Within a 2-arm green phase, oncoming left-turn yielding (`left_turn_rule` + `_left_turn_winner`) still operates safely while ignoring red arms.
  - **Stop line & bus clearance:** Signalized junctions use `SIGNAL_APPROACH := 52.0` px (capped like `_junction_trim` for short edges and never below acute trim), keeping even long buses (`BUS_HALF_LENGTH = 29` px) clear of cross-street asphalt and keeping the signal post clearly visible ahead from vehicle cabs.

## 5. Stage B — Controls, 2D Rendering, Persistence & Lifecycle

- **UI tool:** `Toolbar.Action.TRAFFIC_LIGHT` ("Semafor") added to `Action.SIGNS` ("Doprava") alongside `SIGN_MAIN`, `SIGN_STOP`, and `SIGN_ERASE`. Recognizable three-light traffic signal icon drawn via `TrafficLightArt.draw_icon`.
- **Placement preview & validation:**
  - Selecting `Action.TRAFFIC_LIGHT` highlights supported 3- and 4-arm junctions on the map.
  - Hovering/pressing over a valid junction previews all signal post positions around its arms; tapping an invalid spot or unsupported 5+-arm junction displays a rejection indicator and Czech hint.
  - One tap places or erases the whole junction's traffic lights as one Undo/Redo step (`_commit_object_action()`).
- **2D rendering (`scripts/traffic_light_art.gd`):**
  - Drawn on a dedicated `Roads._signal_overlay` child `Node2D` (above roads/signs, below cars or cleanly layered beside shoulders), redrawn only when `traffic_light_revision` or layout/season changes — zero impact on `Roads._draw()`.
  - Readable red, yellow, green lenses with subtle night/evening glow, winter snow cap on top of the housing, and consistent palette across all four seasons.
- **Persistence & road edits:**
  - `WorldStore` saves `"traffic_lights": [{"at": [x, y]}, ...]` as an optional key in `VERSION := 43` with strict `_valid_traffic_lights` validation. Worlds without `"traffic_lights"` load with `[]`.
  - `HistoryState` captures and restores `traffic_lights` alongside `road_signs`.
  - Road edits (adding/removing an arm, erasing a junction, Undo/Redo): `Roads.prepare_network()` calls `resolve_traffic_lights(commit)` (with `commit = false` during road preview strokes). Adding a 4th arm upgrades 3→4; removing an arm downgrades 4→3; dropping below 3 arms or exceeding 4 arms cleanly removes the signal on commit so no floating posts remain, and Undo restores both road and signals.

## 6. Stage C — 3D Models, LOD, Seasons & Live Sync

- **Module:** `scripts/view3d/traffic_light_models.gd`, driven by `WorldView`.
- **Static structure:** Shared cached `ArrayMesh`es per `(kind, lod, winter)` in cell-chunked `MultiMeshInstance3D`s (same pattern as `SignModels`):
  - **LOD 0 (0..22 m):** Slim pole with collar, charcoal vertical housing, 3 hooded visors, recessed dark backing discs, winter snow cap on housing top.
  - **LOD 1 (22..56 m):** Simplified pole + housing + winter snow cap (no visors).
  - Hidden beyond 56 m.
  - **Four seasons:** Spring/Summer/Autumn share the warm toy palette (no foliage on signal posts); Winter adds snow caps in both 2D and 3D.
- **Live glowing lenses (no dynamic lights):**
  - 3 shared `MultiMeshInstance3D`s for vehicle lenses (Red, Yellow, Green) + 2 for pedestrian lenses in Stage D — at most 3–5 draw calls for the entire world.
  - Slightly convex proud unshaded bright lenses (`SHADING_MODE_UNSHADED`) so active lights read clearly from bird's-eye overview, car/bus cabs, day, evening, night, fog, and snowfall.
  - `WorldView._sync_traffic_lights()` checks `source.traffic_light_revision == _synced_signal_revision` (O(1) integer compare; zero work when unchanged, zero work in worlds without traffic lights). Live aspect state is excluded from `WorldView.signature()`.
- **Post positioning for any angle:** Default `ALONG := 32.0` px, `SIDE := 34.0` px to the right of the approaching driver, slid outward along the arm when an acute adjacent arm's asphalt would overlap, keeping posts cleanly on the curb/shoulder and visible from approaching/waiting cabs.

## 7. Stage D — Pedestrian Traffic Lights

Analysis of `walkways.gd`, `walkway_crossings.gd`, and `figure_walks.gd` confirms Stage D integrates cleanly without invasive changes to figure pathfinding:

- **Attachment:** Existing zebra crossings (`Walkways.pedestrian_crossings.roads`, which sit at `>= 74.0` px from junctions) within `PED_SIGNAL_REACH := 150.0` px along an arm of a signalized junction are automatically linked to `(node, arm)`. No new crossings are ever created automatically.
- **Phasing:** The pedestrian crossing on arm `i` (which belongs to vehicle group `G`) shows **GREEN** (green figure) while the junction is in `STATE_GREEN` of any conflicting phase `G' != G`, and **RED** (red figure) during phase `G` and during all transitions (`STATE_YELLOW`, `STATE_ALL_RED`, `STATE_RED_YELLOW`), giving a guaranteed 3.0 s clearance window (a 52 px crossing takes ~0.75 s at `WALK_SPEED = 70` px/s).
- **Pedestrian waiting & demand:** `Walkways.pedestrian_signal_wait(from, to)` is called in `FigureWalks._step()` alongside `rail_wait()`. Figures already inside the zebra finish crossing safely; figures before a red pedestrian signal wait at the curb and register pedestrian demand for a phase where their crossing is green so traffic cannot starve pedestrians.
- **Vehicle safety & turning yield:**
  - On a signalized zebra with RED pedestrian signal, figures waiting legally at the curb do not trigger `occupied_road_crossings()`, while figures physically on the roadway still trigger it.
  - On a signalized zebra with GREEN pedestrian signal, incoming vehicles on that arm stop before the zebra (`_signal_stop_limit` / red signal), and vehicles turning from cross arms onto that arm check exit-zebra occupancy in `_turn_blocked()` and yield via `_pedestrian_limit()` so turning vehicles (including long buses) never endanger crossing figures.
- **Visuals:** Compact 2-lens pedestrian signal heads (red standing figure / green walking figure) in both 2D (`TrafficLightArt`) and 3D (`TrafficLightModels`, LOD 0/1, winter snow cap, shared MultiMesh live lenses).
- **Unsignalized crossings:** Completely unchanged.

## 8. Stage E — Verification, Performance & Independent Review

- **Automated regression tests** (added to existing thematic suites `play_roads`, `play_traffic`, `world_store`, `building`, `view_core`, `view_ui`, `view_cache`):
  - T and X junctions, rotated/oblique orientations, unsupported 5-arm rejection.
  - Empty junction stability, one-way traffic, multi-direction simultaneous arrival, strongly asymmetric traffic, long queues.
  - Left turns on green, long buses, signal change mid-crossing / dilemma zone, blocked exit, safe completion.
  - Pedestrian waiting, crossing completion, turning-vehicle yield, anti-starvation, unsignalized crossing parity.
  - Multiple signalized junctions in one world, road/sign/walkway edits, Undo/Redo, Save/Load, legacy world compatibility, pause freeze, 2D/3D consistency, determinism, no regressions on unsignalized junctions.
- **Stress simulation:** Extended heavy-traffic multi-junction simulation verifying zero collisions, zero deadlocks, and bounded waiting times.
- **Performance A/B (`main` vs `feature/traffic-lights`):**
  1. Regular world without traffic lights (target: negligible delta).
  2. Regular world with several signalized junctions.
  3. Dense traffic stress world with many signalized junctions.
  4. Cab view driving through a signalized junction.
  - Track P50, P95, P99 frame times and CPU/GPU breakdown on PC (and Android Galaxy Tab A7 / Moto G73 via `-KeepInstalled` if connected; otherwise clearly documented as open item).
- **Visual captures (`model_lod_enabled = true`):** 2D and 3D screenshots across all four seasons (spring/summer/autumn/winter), day and night, plus car/bus cab views.
- **Independent review:** Primary independent review via **Codex GPT-6.2 Sol Medium** (`readOnly: true`) covering traffic algorithm safety/liveness, conflicts, deadlocks/starvation, lifecycle, architecture, per-frame cost, backward compatibility, and preschool usability; confirmed findings fixed and re-verified.

## 9. Out of Scope (Traffic Lights I)

Manual signal switching, custom interval settings, green waves, central urban traffic coordination, separate turn-arrow phases, traffic tasks/points/fines/economy, railway signals, and unrelated large refactorings.

---

## 10. Implementation Progress & Measurements

*(Updated after each completed stage.)*

### Stages A–E at a glance

| Stage | Content | Commits |
|---|---|---|
| Plan | Concept and staged plan | `6685d858` |
| A | Signal model, phase groups, automatic traffic control | `e34613b7` |
| B | Controls, 2D rendering, persistence, lifecycle | `71873c40` |
| C | 3D models, LOD, seasons, live sync | `5b8cfcfe` |
| D | Pedestrian traffic lights | `9a8f1031` |
| E, review fixes | Findings of the review rounds | `dc1036ad`, `41fbd33e`, `2110c020`, `1fea761a`, `a6d19fde` |
| E, measurement | Benchmark tool, PC data, this summary (no production change) | `36d2fea9`, `2dd80747` |
| E, final Full | Full profile (18 suites, 17,403 checks, 0 failures, verified provenance) | `2dd80747` |

### Stage E — PC performance A/B (2026-12-18)

Baseline `main` `c1364192` against `feature/traffic-lights` `a6d19fde`. All runs, provenance and per-run values: [benchmarks/traffic-lights-pc-2026-12-18.json](benchmarks/traffic-lights-pc-2026-12-18.json).

Conditions: i7-13700H, GeForce RTX 4060 Laptop, Windows 11, Godot 4.7.2, `gl_compatibility`, 1280×720, 120 Hz, rendered in a window in real time, saving off, model LOD on unless noted. "Paced" is normal play with vsync (one frame = 8.33 ms); "uncapped" has no vsync and shows the cost hidden below the refresh rate. Times are ms. Target: P95 ≤ 33.3 ms.

**Part A — world without traffic lights, `tools/experiment-3d.ps1 -Benchmark -Fixture regular -Gameplay -MeasureSeconds 8`**, order A/B/B/A, mean of two runs per side, worst single frame in Max. "Driven" is the summed distance of the cars in map units.

| View | Side | Paced mean / P50 / P95 / P99 / Max | Uncapped mean / P50 / P95 / P99 / Max | Driven (paced) |
|---|---|---|---|---|
| near | main | 8.33 / 8.33 / 8.49 / 8.60 / 16.39 | 5.75 / 5.68 / 6.70 / 7.21 / 19.10 | 3684 |
| near | feature | 8.33 / 8.33 / 8.49 / 8.59 / 17.96 | 6.10 / 6.10 / 6.89 / 7.35 / 19.60 | 3678 |
| cab (train) | main | 8.35 / 8.33 / 8.50 / 8.78 / 47.62 | 6.26 / 6.05 / 7.49 / 8.32 / 34.08 | 3676 |
| cab (train) | feature | 8.34 / 8.33 / 8.49 / 8.73 / 34.53 | 5.94 / 5.84 / 6.74 / 7.34 / 33.49 | 3676 |
| driver (car) | main | 8.33 / 8.33 / 8.49 / 8.65 / 16.93 | 6.28 / 6.26 / 7.11 / 7.55 / 20.10 | 3680 |
| driver (car) | feature | 8.33 / 8.33 / 8.48 / 8.61 / 16.00 | 6.26 / 6.24 / 7.02 / 7.65 / 21.43 | 3680 |

The other four views (2D map, parking, depot, driver in fog) are in the JSON and agree. No consistent difference: uncapped differences go both ways and are smaller than the spread between two runs of the same revision (up to about 1 ms). The isolated long frames occur on both sides. CPU A/B with `-CpuCost` (a historical profile with model LOD **off**, diagnostic only): `traffic.process` 1.13 on main and 1.12 on the feature branch, `view.sync` 1.00 on both.

**Part B — `tools/traffic_lights_bench.gd`**, 2.5 s warm-up and 12 s measured, one process per run. `_no_signals` is the same layout with the same zebras and walkers, without lights. Medians of 2 paced and 3 uncapped runs; Max is the worst single frame. Regular: 4 junctions (2 X, 2 T), 8 vehicles. Stress: 2×3 grid, 6 junctions, 20 cars and 4 buses, 5 trains. Every junction has a zebra with two pacing figures. All vehicles moved in every run.

| Scenario | Side | Paced mean / P50 / P95 / P99 / Max | Uncapped mean / P50 / P95 / P99 / Max | Driven (paced) | Signal state changes |
|---|---|---|---|---|---|
| `regular_no_signals` | main | 8.33 / 8.33 / 8.48 / 8.59 / 14.42 | 6.01 / 5.84 / 6.69 / 7.25 / 11.21 | 6176 | – |
| `regular_no_signals` | feature | 8.33 / 8.33 / 8.49 / 8.78 / 12.24 | 6.28 / 6.13 / 7.48 / 7.88 / 12.87 | 6179 | – |
| `regular_with_signals` | feature | 8.33 / 8.33 / 8.48 / 8.65 / 11.56 | 6.63 / 6.46 / 7.72 / 8.29 / 12.01 | 4677 | 16 |
| `stress_no_signals` | feature | 8.96 / 8.92 / 10.26 / 10.94 / 15.49 | 9.52 / 9.38 / 11.12 / 12.18 / 20.06 | 14991 | – |
| `stress_with_signals` | feature | 9.39 / 9.48 / 10.68 / 12.59 / 15.36 | 9.36 / 9.39 / 10.80 / 12.58 / 16.67 | 11795 | 29 |
| `cab_through_signal` | feature | 8.33 / 8.33 / 8.48 / 8.76 / 13.37 | 5.70 / 5.64 / 6.84 / 7.61 / 11.80 | 5041 | 17 |

All 30 of these runs meet P95 ≤ 33.3 ms with no frame over 33.3 ms, no overlapping vehicles and the frame guard at full resolution. In the cab ride the car stopped at red after 3.9 s, got green at 7.5 s and had left the junction at 10.7 s.

CPU probes, separate runs with probes on and LOD on, ms per frame (median):

| Scenario | Side | `traffic.process` | of it `traffic.advance` | `view.sync` | `view.traffic_lights` |
|---|---|---|---|---|---|
| `regular_no_signals` | main | 0.91 | 0.77 | 1.12 | – |
| `regular_no_signals` | feature | 0.96 | 0.82 | 1.16 | – |
| `regular_with_signals` | feature | 1.20 | 0.79 | 1.02 | 0.002 |
| `stress_no_signals` | feature | 2.90 | 2.49 | 1.67 | – |
| `stress_with_signals` | feature | 3.54 | 2.79 | 1.58 | 0.003 |
| `cab_through_signal` | feature | 1.15 | 0.76 | 1.00 | 0.002 |

The lights cost about 0.2 ms (regular) to 0.6 ms (stress) of traffic CPU per frame, roughly a fifth to a quarter more `traffic.process`; the 3D sync of the lenses is negligible. This is the part to watch on the tablets.

**Disturbed runs.** 3 of the 24 runs with probes had P95 above target: `stress_with_signals` 66.0 and 50.0 ms, `stress_no_signals` 39.3 ms. All probes, also unrelated ones, were 3–4× slower there and the frame guard lowered the resolution. It hit worlds with and without lights; two of the three ran back to back while the system load peaked at 89 % and the CPU clock dropped. The cause on this PC was not identified. The runs are in the JSON, marked `disturbed`, and only left out of the CPU medians.

**Standstill without lights (already on `main`).** Not a smoothness result, but found by the benchmark's 240 s liveness check (an active car within 20 map units for over 40 s): the **unsignalized** stress grid locked up at the middle junctions in 2 of 2 runs on `main` and 1 of 2 on the feature branch (longest wait 225 s, 10 cars stuck). The same grid **with** lights ran 3 of 3 without a stall (longest wait 21.5 s), as did the regular signalized world (12.7 s). Not caused by this feature and not fixed here.

### Galaxy Tab A7 A/B follow-up (2026-12-19)

Compared `main` at `783c0ad4` and the feature at `f40161b5` on the Galaxy Tab A7 (SM-T500, Compatibility, model LOD enabled). Both APKs used the same adapted benchmark fixture with an isolated package and `-Device` / `-KeepInstalled`. Each fixed-resolution matrix ran in mirrored order (main with lights absent, feature with lights off, feature with lights on, then the reverse). Main has no implementation of traffic lights, so its world with the same roads, zebras and vehicle counts is the lights-off control. Regular had eight road vehicles and four junctions. Stress had 24 road vehicles and six junctions. The overview used 1280×768 and the junction view 1024×614 with the frame guard off.

The table gives ranges across two 25 s probe-free windows for each fixed-resolution view. CPU is the mean inclusive `traffic.process` per frame in separate 12 s probe windows.

| World | Revision and lights | Cab P95 (ms) | Overview P95 (ms) | Junction P95 (ms) | Traffic CPU, overview / junction (ms) |
|---|---|---:|---:|---:|---:|
| Regular | main, off | 26.54–26.66 | 31.74–31.75 | 24.87–24.92 | 3.55–3.56 / 6.11–6.17 |
| Regular | feature, off | 26.63–26.89 | 31.75–31.80 | 25.07–25.12 | 3.60–3.70 / 6.20–6.21 |
| Regular | feature, on | 29.78–29.87 | 32.50 | 27.76–28.40 | 4.67–4.79 / 7.43–7.69 |
| Stress | main, off | – | 34.81–35.70 | 33.73–33.98 | 10.42–10.46 / 10.46–11.23 |
| Stress | feature, off | – | 34.92–35.35 | 33.60–33.62 | 10.44–10.46 / 10.69–11.06 |
| Stress | feature, on | – | 43.75–46.79 | 46.55–46.57 | 12.54–12.60 / 13.66–13.76 |

With lights absent, regular P95 increased by at most 0.35 ms in a paired comparison and regular traffic CPU by at most 0.15 ms/frame. The stress comparisons did not show a consistent increase with lights absent. With lights on, traffic CPU increased by about 1.1–1.4 ms/frame in regular and 2.1–2.8 ms/frame in stress, using the means of the two repeats for each view on the feature branch. Lens synchronization took 0.02–0.05 ms/frame. Regular P95 met the 40 ms tablet target with lights on. Stress with lights on exceeded it at fixed resolution, with a mean around 34 ms and P99 around 49–50 ms. The longest single frame in the regular lights-off matrix was 94 ms on main and 102 ms on the feature branch (cab).

In the production guard-on stress pair, P95 was 35.5/34.2 ms (overview/junction) on main without lights and 46.9/46.3 ms on the feature with lights. The feature reached guard level 2. Both signalized windows moved all 24 road vehicles and registered over 60 signal changes, with pedestrian signals linked at all six junctions. The separate CPU measurements and the guard-on pair point to CPU cost. The cost of the individual signal steps was not measured.

The APK hashes match the installed packages in all 14 measured runs. One completed stress run was recovered following a host ADB interruption. It has no post-run device snapshot, and the interruption left a gap before the last main stress run. The guard-on comparison has one run per side. The tablet runs covered summer in clear daytime weather, with no stress cab or long liveness window.

Raw per-run frame times, probes, travelled distances, live signal changes, APK hashes, run order and logs are in `%TEMP%\vlacky-tl-a7\`. The Moto G73 benchmark remains open.

### Stage E — Visual captures

`tools/traffic_lights_capture.gd` at `a6d19fde` production code, windowed, `model_lod_enabled = true`: 16 pictures in `%TEMP%\vlacky-tl-final\` (2D and 3D in four seasons, night, fog, snowfall, car and bus cab, pedestrian close-ups). Checked by eye for content; the look is judged by the user. At the overview distance of the night picture a lit lens is only 1–3 pixels, so the colour is visible but faint; cabs and close-ups read clearly.

The final gallery added a 2D summer night screenshot and three 18-second live gameplay clips at `f40161b5`. The 2D map, 3D overview and car cab used the benchmark's `cab_through_signal` world. In each clip, pedestrians crossed the zebra, the car stopped at red around 3.7–3.9 s, the signal turned green around 7.5 s, and the car cleared the junction around 10.7 s. 3D model LOD was enabled. The local gallery and clips are in `%TEMP%\vlacky-tl-review-20261219\`. The user approved the visuals on 2026-12-19.

### Stage E — Independent review

Codex GPT-6.2 Sol Medium, reviews #1–#6. All 3 P1, 6 P2 and follow-up findings were resolved; 0 P1 / 0 P2 remain at `a6d19fde`. One minor P3 is left open: the float tolerance when comparing arm pairings at `scripts/road_traffic.gd:1989`.

### Stage E — Final Full test verification

- Command: `.\tests\run.ps1 -Profile Full -Jobs 4` on clean commit `2dd80747` (`ProvenanceStatus: verified`, Godot `4.7.2.stable.official.ed1daf0bf`).
- Result: **18/18 suites PASS, 17,403 checks, 0 failed suites, 121.58 s total** (`play_roads` 684, `play_traffic` 1126, `play_world` 1085, `world_store` 547, `building` 986, `world_input` 332, `view_core` 743, `view_ui` 868, `view_models` 4521, `view_cache` 182, `astronomy` 4709, `advanced_play` 1178, `zoom` 94, `erasing` 63, `track_connections` 112, `continuous_erasing` 76, `loading` 50, `station_placement` 47).

### Four seasons and LOD checklist

Per [release-and-hygiene.md](../docs/dev/release-and-hygiene.md) §A.

| Item | 2D | 3D |
|---|---|---|
| Spring, summer, autumn | Rendered; one shared palette (the posts have no plants) | Rendered; one shared palette |
| Winter | Rendered; snow cap on the housing | Rendered; snow cap on the housing in both LOD levels |
| Night, fog, snowfall | Night captured in the final gallery | Rendered |
| LOD | – | Vehicle and pedestrian posts LOD 0 / 1, hidden beyond 56 m |
| Live state | Overlay redraw on a revision change | Outside the rebuild signature; synced by revision |

### Stage D — Pedestrian traffic lights (implemented, on `feature/traffic-lights` base `5b8cfcfe`)

- Existing zebras within `PED_SIGNAL_REACH = 150.0` px along an arm of a signalized junction link to `(node, arm, group)` (`TrafficLights.attach_pedestrian_crossings`); no crossing is ever created. Each linked zebra gets two pedestrian posts (`TrafficLights.marks`, after the unchanged vehicle marks) on opposite curbs, shifted to the zebra's side edge and facing across the road.
- Phasing: pedestrian green only during a conflicting phase's `STATE_GREEN`; red during its own group's phase and through yellow/all-red/red+yellow (3.0 s clearance). Published as `ped_green` inside `traffic_light_aspects[node]`, bumping `traffic_light_revision` on any change.
- Waiting figures (`Walkways.pedestrian_signal_wait`, called beside `rail_wait` in `FigureWalks._step`) stop at the curb and register demand (`PED_DEMAND_HOLD = 0.6` s, refreshed every 0.15 s): while the blocked group runs, every conflicting group counts as demanded, so a continuous car stream cannot starve pedestrians past `MAX_GREEN`. Figures already on the roadway finish; all-red waits for them (cap `ALL_RED_MAX_PED = 4.0` s).
- Vehicle safety: on a red pedestrian signal only figures physically on the roadway (`PED_ROAD_HALF = 28.0`) occupy the zebra; green (and every unsignalized zebra) keeps the full reach. Cars on a red aspect stop before the linked zebra (lane demand reach extends past it), and `_turn_blocked` holds a turning car/bus whose exit zebra is occupied within reach of the junction.
- Visuals: 2D two-lens housing with standing/walking figures (`TrafficLightArt.draw_pedestrian_signal`, shorter post, winter snow cap, night halo); 3D compact post (housing 0.34..0.58, LOD 0/1, winter snow cap) with two shared unshaded figure lens batches allocated only while pedestrian marks exist.
- Tests: `play_roads` (`_traffic_light_pedestrians`: linking/marks, phasing, waiting, on-zebra finish, anti-starvation, turning car/bus, red-stop, unsignalized parity) — 498 checks; `view_core` (`_traffic_light_pedestrian_view_checks`: LOD batches, figure lenses, snow cap, published-state consistency) — 735 checks. Combined verification `play_roads, play_traffic, play_world, view_core, view_cache`: play_traffic 1126, play_world 1085, view_cache 182 checks, 0 failures. Capture: `tools/traffic_lights_capture.gd` (west-arm zebra on the X, close-ups, `model_lod_enabled = true`) to `%TEMP%\vlacky-tl-stage-d\`.
