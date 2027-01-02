# Vláčky architecture

An orientation map for people and agents. Maintained by hand: a commit that changes subsystem boundaries, adds a significant module or increases `world_store.VERSION` updates this file in the same commit. It requires neither a generator nor a CI check. State of reads and known deviations: [work/world-state.md](work/world-state.md). Audit and final maintenance evaluation: [work/maintenance-audit.md](work/maintenance-audit.md), [work/maintenance-v.md](work/maintenance-v.md).

## Data ownership

- **`WorldState`** (`scripts/world_state.gd`) owns the game data of one layout: tracks, trains, stations, items, buildings, switches, road vehicles, boats, the content of roads, streams, lakes and landscape, and the shared environment and pause. Views read them through DTOs (`read_*`, `scan_*`).
- **The `roads`, `streams`, `walkways`, `landscape` nodes** do not own content. They hold the draw cache and spatial indexes, which are rebuilt after an edit. Derived things (`rail_bridges`, `road_forest_active`) are not saved. Their default `WorldState.new()` is overwritten by `Main` (`Main._ready()` in `scripts/main.gd`), which is guarded by `assert(model == world_state)` in `Main._ready()` and in `_ready()` of all four layers.
- **Three different meanings of `crossings`:** railway level crossings are `WorldState.road_crossings` (`Feature` nodes), crossings of a road with a track are `Roads.rail_crossings`, and pedestrian crossings/footbridges are `Walkways.pedestrian_crossings` (on `Roads` and `Walkways`, the backward-compatible `crossings` properties remain, referring to the same containers).
- **`Main`** (`scripts/main.gd`) is the composition root and edit coordinator: it creates nodes, connects signals, and drives input and saving.
- **`WorldStore`** (`scripts/world_store.gd`, `VERSION := 46`) converts the world to JSON and back: writing through a temporary file with a `.bak` backup, validation and migration. It shares common value fields (environment, stations, kind-specific building properties and value/reference fields of cargo) with `HistoryState` through the neutral module **`EntityState`** (`scripts/entity_state.gd`). The automation countdowns (`season_auto_remaining`, II-C `day_progress`) belong only in the world JSON, never in Undo/Redo snapshots. Person appearance (`"look"`) and the world counter (`"look_counter"`) are optional keys; assignment, migration of old worlds and the reference mode are held by **`PersonLookAssign`** (`scripts/person_look_assign.gd`).
- **`HistoryState`** (`scripts/history_state.gd`) holds, for Undo/Redo, node identity, the original `Curve2D` and the live simulation state, not JSON.

## Subsystems

| Subsystem | Entry files | Contracts and boundaries | Test profiles |
|---|---|---|---|
| World state and coordination | `main.gd`, `world_state.gd`, `feature_kinds.gd` | `WorldState` owns the data; `Main` coordinates edits and provides `is_editing()`, `is_pointer_busy()`, and `step_figure_aside()`. Debt: 1,139 direct `world._*` accesses in 48 files, 0 production `world._a._b` chains (definition below the table) | `Full`, `Play` |
| Input, building, previews, aids | `main.gd` (input, building), `building_aids.gd`, `road_sidewalks.gd` | `Main` is the only owner of Android Back: `quit_on_go_back` is off from `_enter_tree` to `_exit_tree`, and each request is one step of `_back_step()` (modal panel → new-world question → parents subpage → open toolbar menu → cinema → `ViewMode.go_back_step()`), then 3D → map (`leave_to_map()`; in a paused bare 3D view the first request only resumes, like a tap on the map button, while an active drive or an open panel is still closed first; while 3D is prepared, the bare view ignores it but open menus and panels still close). On the bare map it does nothing: Back never ends the game, and going to the background saves (`Main._notification`). Escape runs `escape_step()`: it drops a held toolbar press, takes the same step, then its own extras (3D → map, unfinished work, selections), and never quits. New closable UI joins `_back_step()` or `go_back_step()` and never handles these keys itself; modal panels implement `go_back()`. Gestures and previews live in `Main`; `Toolbar` exposes public layout and state queries (`active_tool()`, `ui_scale()`, `panel_node()`, `zoom_control()`, `music_controls()`, top controls); UI/overlay scripts type `world: Node2D` | `UI`, `Quick`, `Full` |
| Geometry: tracks, roads, sidewalks, bridges, level crossings | `track_connections.gd`, `track_erasing.gd`, `track_repair.gd`, `rail_junction.gd`, `rail_network.gd`, `roads.gd`, `road_network.gd`, `road_geometry.gd`, `road_signs.gd`, `traffic_lights.gd`, `walkways.gd`, `walkway_crossings.gd`, `bridge_profile.gd`, `road_lift.gd` | Pure geometry and graphs (`Roads.rail_crossings`, `Walkways.pedestrian_crossings`). Public index queries: `Roads.rail_index()` / `configure_bridge_rails()` / `crossing_snap()`, `Landscape.near_rail()`, `Walkways.path_length()`. `traffic_lights.gd` is pure geometry: it re-matches the saved junction positions after every network rebuild, groups the arms into phases, places the posts and links nearby zebras. `road_lift.gd` holds the road height rules (contacts, carried supports, level-crossing easing) shared by the 3D infrastructure and zebra eligibility. Grid traversals have different corner contracts: do not merge blindly | `Railway`, `Quick`, `Full` |
| Simulation: trains, cars, boats, figures | `train.gd`, `road_traffic.gd`, `road_car.gd`, `boat.gd`, `cargo.gd`, `figure_walks.gd`, `produce_takers.gd`, `crate_wishes.gd` | **Shared rules: always delegate.** `road_traffic.gd` (3,945 lines; targeted refactorings only for specific changes or a proven problem, not blanket splitting) is the riskiest; cross-module traffic queries (`capsule_gap`, `blocks`, `bind_car`, `on_crossing` etc.) and `StationHelpers.free_spot()` are public. Mutual-block recovery is one per-vehicle patience rule (`_weigh_patience`, every `ASK_SECONDS`). Patience is the default: a standing vehicle runs out of it unless it queues behind a leader or a rule holds it (`_held_by_rule`: zebra, closed gate, red light, a running STOP clock, a junction held by a solid or `held` vehicle). It then gets a trial as `impatient` (`trying`) that stands only if the vehicle gets `PATIENCE_REACH` away, so no code has to find out who refused it; a failed trial waiting at a junction tries `_free_exit` while still impatient. An impatient vehicle passes other vehicles' bodies and claims, never a rule, a solid vehicle (stopped by the child, boarding) or one marked `held`. A queue takes the mark from its leader, however long it is; a failed trial near a solid vehicle sets it too, and then it lasts only while the vehicle stands there. A vehicle on a level crossing ignores others' junction reservations and right of way to get off the rails; the closed gate of the next crossing group still holds it. A junction owner that has stood `PATIENCE_SECONDS` loses its reservation only to a vehicle that has waited longer; waiting for a junction another one holds fills patience at `TURN_SHARE`. `road_traffic.gd` also runs the traffic light controllers (phases, demand, pedestrian greens) inside its fixed step; `capture_signal_states()` / `restore_signal_states()` bring them back when a road stroke is cancelled. Shared scale (`world_scale.gd`) and wake geometry (`boat_wake.gd`) without a dependency on `view3d/` (0 preload cycles in `scripts/` and `tests/`, decoupled in tests via `tests/boat_test_support.gd`) | `Cargo`, `Play`, `Full`, `Simulation`, `Story` |
| Navigation, reservations, collisions, indexes | `road_network.gd`, `road_way.gd` (shortest way over the roads), `road_traffic.gd`, `walkways.gd`, `lake_navigation.gd`, `stream_network.gd`, `road_sidewalks.gd` | Each subsystem has its own index (`BUCKET` 64, `CELL` 128, `SegmentIndex` 64) | `Play`, `Simulation`, `Story`, `Full` |
| Saving, migration, Undo/Redo | `world_store.gd`, `world_save_job.gd`, `history_state.gd`, `entity_state.gd`, `person_look_assign.gd` | `VERSION := 46` (the observatory kind; its dome state is live and never saved). `"traffic_lights"` is an optional JSON key (junction positions only); live phases are never saved. `"mud"` of a road vehicle is an optional key as well (0..1, absent = clean). Common properties of the environment (including `season_auto`/`season_auto_minutes`, II-C `day_phase`/`day_auto`/`day_auto_minutes`), stations, buildings and cargo (capture, apply, validate) are shared by `EntityState`; `season_auto_remaining` and `day_progress` are saved only by `WorldStore`, and automatic transitions of season and day phase do not create a history step — environment fields that a step preserves unchanged are kept live by Undo/Redo on restore (`Main._apply_history_state`; the same applies to Redo of steps without environment — stroke, erasing and joint); JSON migration/structure belongs to `WorldStore`, node identity and live state to `HistoryState`. Person appearance is an optional `look` on the cargo record, the world counter is `look_counter`; `PersonLookAssign` assigns new ones, migrates old ones and carries the reference switch for A/B | `Saving`, `Story`, `Cargo`, `view_core`, `view_ui`, `view_models`, `view_cache`, `Full` |
| Generated and finished worlds | `world_generator.gd`, `world_presets/world_presets.gd` | The generator returns plain ground data. A layout (`village.gd`, `town.gd`, `waterside.gd`) draws a `plan.gd` from the seed; `builder.gd` realises it in the freshly emptied world through the placement functions of the game (`place_near`, magnets, `RoadSidewalks`, `plan_auto_crossing`), so nothing refused can appear. Only the village has an observatory: `village.gd` lists spots away from the street lamps and `builder.gd` takes the first that passes both the magnet's rule and `can_place`; `checklist.gd` requires it and refuses a variant with a lamp light within 200 of it. `checklist.gd` counts the finished world against the required content of its kind; anything missing or refused gives up the variant and builds the next one, in the end the fixed `FALLBACK_SEEDS`, which the tests prove complete. Nothing of it is saved: the result is ordinary world data and one Undo step | `Play` (`play_world`) |
| Astronomical sky and Noc (Night) mode | `scripts/astronomy/` (`sky_math.gd`, `star_catalog.gd`, `sky_time.gd`, `sky_state.gd`, `sun_moon.gd`, `day_light.gd`, `sky_visibility.gd`, `planets.gd`), `scripts/view3d/astronomical_sky.gd`, `scripts/view3d/starfield.gdshader`, `scripts/view3d/milky_way_layer.gd`, `scripts/view3d/milky_way.gdshader`, `scripts/view3d/planet_layer.gd`, `scripts/view3d/planets.gdshader`, `data/astronomy/` (HYG v4.1 AST1 `hyg_stars.bin` under CC BY-SA 4.0 + LICENSE/manifest; Stage III `milky_way.png` + `MILKY_WAY_MANIFEST.json`), `tools/astronomy/` | Pure model without `view3d/`/`Node` (JD, GMST, precession Basis det = +1 N = −Z, B−V colors; II-C `SunMoon` ephemerides/events and `DayLight` continuous light); `day_phase` (`morning`/`day`/`evening`/`night`) in `WorldState` with a live `lights_on` behind the compatible `evening` getter (no new dynamic lights), `WorldStore.VERSION := 44`; the single source of date/time is `SkyTime` — manual phases anchor to astronomical events of the current date (1× run to the edge of the window), the automation (`day_auto`, `day_progress`, 10/20/40/60 min) derives the phase from the Sun's altitude and direction with hysteresis, without a history step and without saving; `seasonal_day_length` (preference) chooses uniform civil hours instead of balanced warping by segments between events; renderer choice `AstronomicalSky.pick_renderer` (pattern of `PersonWalk.pick_technique`): shader, or a shader-free `standard` fallback (1 merged mesh only above the horizon) on PowerVR BXM (`DeviceProfile.shadow_workaround_required`), can be forced with `--sky-renderer=`; sky preferences only in the `[sky]` section of `GraphicsSettings`, never in the saved world; 3D stars on a sphere just below `camera.far` (natural depth, geometry occludes); Stage III (Deep Sky, 0.40.0): the Milky Way and planets as top-level layers over the same `SkyVisibility` model (automatic twilight 0°/−6°/−12°/−18°, manual anchors of Stages I–II preserved), shader and `standard` fallback, switches only in `[sky]`, outside the saved world; the classic sky explicitly hides the stars, Milky Way, planets, Sun and Moon; `visible_sky_objects()` returns uniform descriptors; Stage IV (Planetarium, 0.41.0): `ConstellationCatalog` (pure model, 88 constellations of Stellarium `western`, CC BY-SA 4.0, supplementary stars only for geometry, affine placement of FAL 1.3 illustrations) and `ConstellationLayer` (top-level layer, connecting lines in 1 mesh, illustrations lazy per constellation via `ResourceLoader.load_threaded_request` (at most 1 request, a cancelled one is discarded), shader and `standard`), `SkyPicker` (pure angular picking with priorities and cycling), `SkyExplorer` (`scripts/view3d/sky_explorer.gd`: observation mode over `ViewMode`, delegates camera ownership, snapshot/restore, HUD/popover handoff and input clearing exclusively through `ViewMode`'s public override API — `begin_camera_override()`, `end_camera_override()`, `apply_camera_override()`, `capture_camera_snapshot()`, `restore_camera_snapshot()`, `has_open_popover()`, `camera_focus()` — with 0 accesses to private `ViewMode` fields, consumes all input while active, Android Back and Escape come from `Main` through `ViewMode.go_back_step()` and `SkyExplorer.handle_go_back()`, always by one level (telescope detail → real view → observation → landscape), `auto_accept_quit` belongs to `Main`), `SkyVoice` (`scripts/sky_voice.gd`, lazy asynchronous loading, off by default, `data/voice/<jazyk>/`), the `SkyTelescope` telescope (`scripts/view3d/sky_telescope.gd`, its own 3D nodes in a SubViewport, planet detail returns to the real view on setting): `JupiterMoons`, `PlanetDisc`, `StarCatalog.stars_in_cone` over `hyg_faint_stars.bin`, textures `data/astronomy/telescope/`; everything lazy, without changing `WorldStore.VERSION` | `UI`, `Astronomy`, `Full` (suites `astronomy`, `view_core`, `view_ui`; modules `tests/astronomy_checks.gd` and others), `Saving` |
| 2D and 3D rendering, LOD, seasons | 2D: `landscape.gd`, `*_art.gd` (signals `traffic_light_art.gd`), `batch_canvas.gd`. 3D: `scripts/view3d/` (`world_view.gd`, `render_options.gd`, `scenery.gd`, `field_crops.gd`, `infrastructure.gd`, `view_mode.gd`, `model_lod.gd`, `forest_hlod.gd`, `ground_shadows.gd`, `traffic_light_models.gd`, `road_vehicle_models.gd`; figures `character_models.gd`, human `person_model.gd`, animals `animal_model.gd`), appearance catalog `scripts/person_looks.gd` and assignment/saving `scripts/person_look_assign.gd`, shared `device_profile.gd`, `weather.gd` | `WorldView` owns an isolated instance configuration `options: RenderOptions` (0 global mutable switches; the game profile `"gameplay"` is separated from the historical diagnostic `"tablet"`). `forest_hlod.gd` (140 lines) contains only the active HLOD v2 (the rejected HLOD v1 was removed in IV-D). `road_vehicle_models.gd` builds rounded wooden-toy bus and flatbed truck bodies at runtime across LOD 0–2 (≤ 3000 / 900 / 250 triangles, single packed surface, winter roof snow for both long kinds, `_recoloured`-compatible palette); `actors.gd` freezes their `LAMP_LOOKS`. Bus doors are live state (`RoadCar.doors_open()` → `VehiclePose.doors_open`): `WorldView._sync_bus_doors` moves the progress and `ModelLOD.set_bus_doors` swaps in the lazily built open body and two leaves at LOD 0–1 only, so a closed or far bus stays one draw call. `WorldView` reads geometry and entities through `WorldState` DTOs; `view_mode.gd` types `world: Node2D`. The rebuild signature excludes live state. The human model cache holds shapes (look × LOD × cap) and color variants with an LRU ceiling; `WorldState.generation` releases the cache on reset/new world. Renders with `model_lod_enabled = true` | `UI`, `Full` (suites `view_core`, `view_ui`, `view_models`, `view_cache`), `view_models_test.gd`, `character_lod_checks.gd` |
| UI and tools | `toolbar.gd`, `ui/icons.gd`, `vehicle_controls.gd`, `selection_hint.gd`, `cab_picker.gd` | Large touch tools independent of the camera. Identical building groups are shared by `feature_kinds.gd`, icon keys are constants in `ui/icons.gd` | `UI`, `Full` |
| Localization | `translations/ui.csv` (generated `ui.cs.translation`, `ui.en.translation`), `scripts/language_settings.gd`, display texts in `scripts/toolbar.gd`, startup/switch in `scripts/main.gd` (`_set_language`) | Czech is the source language: CSV columns `,cs,en`, keys are the Czech strings shown to the player (the car uses the key `Car` -> cs `Auto`, because the automatic modes share the Czech word `Auto` but read differently in English). The project fallback locale is `cs`, so a missing entry shows the Czech source, never a bare key. CSV was chosen over PO: a `.po` file produced no imported resources under headless `--import` on Godot 4.7.2, while the `csv_translation` importer works headless and the generated `.translation` resources are packed by every export preset (`export_filter=all_resources`; the filters exclude only tests/tools/work/markdown). The import runs uncompressed (`compress=0`) so tests can enumerate messages. The choice (`auto`/`cs`/`en`) lives in `user://language.cfg` `[ui]` (`LanguageSettings`), a device setting next to `audio.cfg`/`graphics.cfg` — never in the world save, `world_store.VERSION` is unchanged. `auto` follows the device locale: `cs` and `sk` read Czech, every other locale English. Switching applies live (`TranslationServer.set_locale` + toolbar text refresh; the world, selected tool and running trains are untouched). The switch is its own ☰ section (the second, after Vzhled ovládání) with the fixed bilingual caption `Jazyk / Language` (Auto with a globe, Čeština with the Czech flag and English with the British flag, both drawn by `ui/icons.gd`; the language names are never translated and every language lives in the one `Toolbar.LANGUAGES` table, so a third language later turns the row into Auto + chosen language + a list page without rewriting the menu; adding a language needs exactly: one `LANG_XX` value in the `Action` enum (enum values stay explicit), one `LANGUAGE_ACTIONS` entry mapping it to its choice string, one `LANGUAGES` row `{choice, name, flag}`, one flag drawing function in `ui/icons.gd` dispatched by that flag key, the locale-to-choice mapping for `auto` in `scripts/language_settings.gd`, and `translations/ui.csv` rows for any new UI strings) so a parent who cannot read the current language finds it at a glance; it is not hold-gated (the Pro rodiče buttons behind the ☰ padlock row still are, Obloha included). The five world choices are no longer in ☰: they sit in their own panel behind the new-world button immediately left of ☰ (`Toolbar.NEW_WORLD_ACTIONS`, with the meadow picture for the empty world), opening either top-right panel closes the other, and each button shows its open state. Registration is idempotent by the bundled resource (`TranslationServer.has_translation`); a malformed `language.cfg` is replaced by an explicit save, and a failed save tells the parent on screen that the choice holds only until closing. Step 1 covers the bottom bar and its submenus, top-row tooltips, the ☰ menu with section titles, the new-world confirmation and the environment panel. Step 2 part A adds what a player meets while playing: every `Main` notice (save notices and play notices, carried by Czech source key through `Toolbar.show_play_notice_key`/`set_save_notice_key` and re-read on a switch), the 3D HUD (`ViewMode` tooltips, its environment popover captions and the steering popover, refreshed by `ViewMode.refresh_texts` from `Main._set_language`) and the cab picker (`CabPicker.refresh_texts`); the driving HUD has no translatable texts (key hints and km/h read the same), station/stop names are the toolbar labels of step 1, no other text is drawn into the 2D world or 3D outside the planetarium, and the person-look names in `person_looks.gd` are internal catalogue data that no player-facing code displays. Step 2 part B adds the sky: the sky settings panel, date bar caption, explorer marker and selection names, telescope/atlas names and facts and the Sun warning, and the compass letters all read in the effective language (constellation names from the catalog JSON's `name_en`, never the CSV; planet/star names and facts through `ui.csv` at display time), refreshed live by `ViewMode.refresh_texts` (explorer, date bar, atlas) and the panel's own redraw loop. The Czech spoken sky names stay silent unless the effective language is Czech, by the resolved locale in both `SkyVoice` and the explorer, the saved preference untouched. Step 2 part C adds the parents' panels: the audio panel (painted texts and the scrolling credits, rebuilt by `AudioSettingsPanel.refresh_texts`) and the music popover read in the effective language, track and playlist titles through `MusicCatalog.title_of`/`playlist_title` at display time (authors, licence names and URLs are never translated) and the update panel, whose texts the updater passes as Czech source keys with args through `UpdatePanel.show_status_key` and re-reads on a switch via `Updater.refresh_texts` (the native plugin and Windows installer sentences double as their own keys, event ids and error codes stay ids, and nothing sent to Sentry or written to logs changes); the crash consent panel rebuilds through `CrashReports.show_settings`/`refresh_texts` with the privacy meaning of `PRIVACY.md` kept exact. World sharing has no panel of its own (the ☰ toggle and its notices, part A). The English texts are complete; what remains of the agreed order is recorded speech for the spoken sky names and further languages. Every panel whose texts all go through `tr()` by hand keeps a root Control (or, in `ViewMode`, the HUD subtrees) with `auto_translate_mode=DISABLED`, children inherit it, so Godot never translates a formatted text twice. Saved data, action ids and every string used as an identifier stay untranslated. Tests pin Czech in `TestSupport.fresh_world` (`language_choice = "cs"`; worlds without persistence also default to Czech in `Main`), so suites asserting Czech texts are locale-independent | `UI`, `Full` (locale checks in `view_ui`) |
| Diagnostics, updates, platforms | `scripts/updates/*`, `scripts/diagnostics/crash_reports.gd`, `addons/` (Sentry), `server/upload-worker/` | Verification of signatures and SHA-256, parental consent. Tests in `world_input_test.gd` (`crash_report_checks`, `update_checks`) | `UI`, `Quick`, `Full` |

**Definition of the `world._*` metrics** (updated 2026-12-16 in VIII-C at revision `23f070e9` via `tools/audit/`): the number of occurrences of `world._<identifikátor>` in `scripts/**/*.gd` after removing comments and string literals = **1,139 in 48 files** (in `tests/**/*.gd`: 2,204 in 37 files). General `._*` in `scripts/` = **1,553 occurrences** (228 calls in 68 files; down from 1,593 / 235 calls in 69 files). Production `world._a._b` chains = **0** (down from 3); `SkyExplorer` accesses to private `ViewMode` members = **0** (down from 36, of which 12 writes); dependency graph = **0 cycles and 0 self-loads** (removed `animal_model.gd:119`).

## Free Drive

`Main` owns the temporary road vehicle session (`free_drive.gd`) and invalidates its
128-unit static obstacle grid (`free_drive_obstacles.gd`) on confirmed geometry
edits, geometry restores, and changes to layout-affecting render options. The grid is built on demand from detached `WorldState.Geometry` and
the confirmed stream pool banks. `tree_layout.gd` provides the forest and grove
placement used by both the grid and 3D `Scenery`. The capsule and Chase arm
query the same grid in map coordinates, with height intervals for the camera.
When a confirmed edit displaces a meadow-parked car, both changes belong to
that edit's Undo step. Detached cars remain in `WorldState.road_cars` and are
ignored by AI traffic. Detached vehicles use the same world format as lane-bound ones.

**Bridges** (`free_drive_bridges.gd`) are the raised road sections, with heights
from the same `Infrastructure` that renders them (configured without a
renderer; its piers, from `road_pier_offsets`/`rail_pier_offsets`, are
obstacles). A car is carried by a deck (`FreeDrive.support`: road, offset,
height) only by driving up a ramp along the road (its middle crosses the low
boundary within the same road before and after, using a forward probe for
the longer bus), when taken over on a bridge or
on a ramp foot, or when recovery finds a parked car standing on one. While
carried it ignores what lies below the deck and is held between the side rails;
at a junction of decks at about the same height the guard also leaves the
inner corner open where the renderer leaves the rails out (a straight chamfer
between the two strips, only at steep junctions where it cannot reach the
first real railing post), and an
open end of one road is a wall only when no other deck at that height carries
the point.
Otherwise a ramp is a bank. Underpasses require room for the roof and the
beam (0.42 road deck height for a car, 1.13 for a bus). The car stays unbound (`road = -1`);
`RoadCar.support_road/support_offset` (kept by history snapshots and stored
as an optional `deck` hint in world JSON for detached vehicles only) reach the view as `VehiclePose.support_road/
support_offset`, from which `Infrastructure.pose_frame` takes height and pitch.
The Chase arm also stops at deck beams, ramp banks and side rails from above.

**Railway:** the grid holds the rails as a soft corridor, open at level
crossings (each opening cuts only its own track, longer at a shallower angle),
over tunnels and under rail decks whose beam clears the car roof.
`free_drive_crossings.gd` adds a gate zone across the road while
`RoadTraffic.crossing_blocked` says the crossing is closed or occupied, asking
only for crossings whose zones the car could reach before the next look. A car
inside a zone that closes is guided off the nearest closed rails along the road,
never further towards another closed track, until it is clear; overlapping zones
of crossings close together along one track count as one crossing only when
their local rail tangents point in the same general direction (positive dot
product). Opposing legs of a tight loop stay separate. A new session reads the
gates afresh.

On load, `FreeDrive.restore_deck` checks the hinted road and offset against
the rebuilt deck and capsule clearance. Missing or stale hints leave the
vehicle on the ground unless normal obstacle recovery is needed. A switch
inside the crossing extends its opening to a connected branch endpoint.
`RailFeature.crossing_branches` shares those ports with the visible barrier,
AI traffic and Free Drive. Road edits and rail network revisions invalidate
the list. Removing a switch also invalidates the grid.
For an AI car already on the crossing, the train stops before the nearest
point ahead on its selected route among the car's main-track projection
and the crossing's branch contacts. This protects both directions through
a fork where the route can miss the main-track projection.
The grid retains the cut rail segments for parking, recovery and handback.
While driving across them the vehicle holds incoming trains on their selected
route via `RoadTraffic.train_crossing_limit`, independently of AI road lookup.

**Flatbed trucks and roadside warehouses.** `road_kind.gd` defines the truck kind and two fixed bed slots.
Version 44 reuses the `RoadCar.Seat` parent and road slot JSON record
(`"bus"`, car index, seat index); version 45 adds the roadside `"warehouse"`
building (`scripts/warehouse.gd`, `scripts/warehouse_art.gd`) and `"warehouse"`
cargo parent record for crates resting on its 4-slot raised loading ramp.
Migration from version 44 preserves all fields.
The version bump prevents older readers from falling back to an older backup
and overwriting a primary containing the new vehicle or building kind. Only crates can occupy truck slots or warehouse ramps and
only characters can occupy car and bus slots. The live Cargo nodes follow
the bed through traffic, drag, history and Free Drive. `RoadTraffic` stops AI trucks at bound warehouses (mirroring bus stops while keeping buses and trucks separate) and `StationHelpers.arrive_truck` calmly slides crates between bed and ramp. When a warehouse sits within `StationHelpers.TRANSSHIP_REACH` (280 map units) of a station, they link automatically as a transshipment point (without changing `WorldStore.VERSION := 45`): `Warehouse` shows a subtle 2D rail-link cue (and placement previews show a dotted connector line), `StationHelpers.arrive` calmly unloads crates from wagons onto free ramp slots and loads waiting ramp crates onto empty wagons alongside passengers when `station.helpers and station.automatic_departure` (skipping crates unloaded in the same visit and any crate claimed by another active visit), and `Cargo.slide_height_now()` drives smooth live 3D `PayloadPose.height` interpolation between wagon (`0.63`), truck bed (`0.48`) and ramp (`0.32`) with zero static rebuilds; `HistoryState.apply` resets in-flight boarding/slide state via `reset_pending_visits()` while keeping active visits alive across unrelated Undo/Redo edits. Free Drive treats the shed and ramp as solid obstacles while keeping the host lane clear. The truck shares
the bus capsule, bridge clearance and steering radius, without doors,
passenger service, parking manoeuvres or overtaking.

**Observatory.** Version 46 adds the `"observatory"` building (`scripts/observatory.gd`, `scripts/observatory_art.gd`, 3D in `scripts/view3d/observatory.gd` called from `Scenery._observatory`): a round white tower with a slit dome, freely placed and turned like a house (house Grid/Magnet with a short entrance footpath, `FeatureKinds.LANDSCAPE_BUILDINGS` clearance, a solid obstacle for figures and Free Drive, no cargo slots in part 1). The dome (`dome_open` shutter slide over about 1.75 s, `dome_turn` slow night turn) is live state like a depot door: never saved, never in Undo snapshots and excluded from the 3D rebuild signature; `WorldState.read_observatories()` feeds `Scenery.sync_observatories()`, which moves only the dome group, shutter and telescope. Portholes glow in the shared house-window night colour; a Hand tap enters the sky observation (see “Planetarium and telescope”).

**Figures visiting the observatory.** `scripts/tower_gazing.gd` (owned by `FigureWalks.gazing`) chooses who goes when and times the look and the stay; the way there is an ordinary walk with the goal slots `look_left`/`look_right` (spots beside the step) and `enter` (the door), reach as for a house door. A wait counted on the 0.5 s walk tick only while a tower stands (mean 90 s in the evening and at night, 360 s otherwise, own seeded generator) picks one figure standing on the ground, or one that has played `PLAY_WISH_SECONDS` in a yard. This wait, not the room inside, sets how often figures go, which keeps playgrounds and gardens lively. After dark the figure only gets the wish `observatory` (in `FigureWalks.WISHES`; not in the playground/garden rotation) and the walks carry it, by train and bus too (`plan_transit`, `journey_wish`); daybreak turns nobody back. By day the walk starts at once, without a bubble. Half of the figures lean to going in; with no free spot everybody goes in. `gazing.goals(item)` and `can_visit(item)` answer whether a tower can take a figure and where (reusable for lifts).

The door goal ends clear in front of the step and is rechecked like a spot; only `_enter` walks through the door, so no link reaches it through the wall. A cancelled walk clears `journey_wish`. Saved observatory goals that name no tower or no figure are dropped on load. Occupancy is listed once per wish pass or planning session. Every way in or out of the door leads over the point in front of the step (`front`): a figure dropped or sent there is put on it first, and one coming out walks to it and then forward between the spots (`OUT`) or to another point whose straight way misses the tower; with none clear it waits inside. With the ground in front of the step blocked nobody goes in either. One saved mid-exit is restored as an ordinary figure on the front point; any idle figure there is asked aside after `AWAY_TRIES`, and after as many again those inside walk out past it. One walking through the door is still in the 3D payload snapshot until it is hidden. The 3D view offers the spots and the door to a picked figure (`Main.observatory_goals`, `request_figure_move`).

A spot is taken while a figure stands on it or walks to it, and is no spot while water, a road, a rail bed, a building or a station covers it; the last link to it is checked against the same, once more just before the figure starts that link. A figure looks for 15–30 simulated seconds (pause holds it), then steps to free ground off the spots; one that cannot tries again. The visit ends as soon as the figure is moved (`Cargo.movement_stamp()`), the tower moves or goes, or a history state is put back.

A figure inside is a hidden child of the tower with `play_slot = Cargo.TOWER` (`Cargo.inside()`), saved like a house resident as `parent: "observatory"` (an additive value within world version 46); it follows a moved or turned tower and is nobody's home. At most `INSIDE_MAX` (6) fit, those walking to the door counted. `gazing.step` counts its saved `play_time` while it is hidden (`Main` counts none) and that times the stay (30–60 s, drawn anew after a load); figures come out one at a time, at least `OUT_GAP` apart, and wait inside while the door is blocked. Deleting the tower leaves them on its ground. Dropping a figure on the tower puts it inside, beside it on a free spot (either one when the other is full). No visit itself is an Undo step, and the dome is independent of the visitors.

**Manual buses.** The same grid accepts a 58 × 26 bus capsule and a 1.0-high
roof. Its turning radius is 1.5 times the car's. `DrivingHUD` emits a door
request through `Main.request_bus_doors`. A stationary bus with open doors
stays put. `FreeDrive.platform` looks for the bay of a bound stop or terminal
(see Service bays). Only on opening there does it call the existing
`StationHelpers.arrive_bus`. A Door tap at up to `CREEP_SPEED` (18 u/s) first
stops the bus. Gas held for 0.15 s shuts the doors and drives on; while someone
is walking, `leaving_platform` lets nobody else set off and the doors shut after
the walker. Releasing the pedal forgets the wish. `service_road` preserves trip connectivity while
detached, starting with the takeover road and changing at a served stop.
Closing by the button waits for walkers. Takeover and handback cancel the visit, release
its hold and return pending boarders to their platform. World saves also use
their platform positions until boarding completes. While a manual visit is
active, another bus arriving there skips the exchange for that stop. Each
successful seat or platform transfer requests an autosave even if the driver
stays parked with the doors open. Doors are session state;
`FreeDrive` mirrors them to the transient `RoadCar.manual_doors_open` for the views.

**Joyriders.** Only for a bus with `free_drive` does `StationHelpers` relax its
boarding: after the real trips (`_trip_ready`), idle figures on the platform or
within `PLATFORM_MARGIN` (14 units) of it take the free seats, also with a single
stop or disconnected roads. Whoever wishes for another bus stop may come along even
when no road leads there; whoever waits for a train stays. A rider without `trip_to` carries the transient
`boarded_stop` meta, so it stays aboard at that stop and gets off at any other
one; it is never saved. A figure from beside the shelter becomes a child of the
stop before it walks, so an interrupted walk or a save leaves it on the
platform. Buses driven by the traffic keep to real trips.

**Service bays (Free Drive II, Stage C).** `FreeDrive.nearby_service_bay` returns
`{feature, ready}` for the driven kind within 160 units: stops and terminals for
a bus, warehouses for a truck, nothing for a car or on a bridge deck. `ready`
means inside the stopping box (platform ±60 × ±34 and ±0.95 rad, a stop from
the opposite direction ±48 × ±28, a ramp ±64 × ±38 either way round); a bus's
own side beats a facing stop, and a vehicle across the rails of a level crossing
(`on_rails`) is never ready. `refresh_service`, called by `step` and by `Main` while
paused, refreshes `active_bay_feature`/`active_bay_ready`, ends the service of a stop
or ramp that was moved away or removed (then `service_road` is -1),
from which the HUD draws the gold rim even while rolling, and on a change only
publishes `WorldState.ServiceBay` (`service_bay_revision`). It is live state outside
`WorldView.signature()`: `WorldView._sync_service_bay` moves one lazy, unshaded,
shadowless mesh (one draw call, no rebuild) and `Main._bay_glow` draws the same
shape from `service_bay_art.gd` on the 2D road. In 3D an approached bay also has an
arrow above it in the same mesh, because the driven vehicle hides the lane ahead.

**Manual truck at a ramp.** Standing 0.45 s in the bay without pedals starts
`StationHelpers.arrive_truck` once per arrival (`_warehouse_served_once`, forgotten
beyond 80 units or in a new session; also set when the child drags a crate there). The Cargo button, in the Doors slot, emits
`cargo_requested` → `Main.request_truck_cargo` and after a finished exchange asks for
the other direction (`preferred_action`); a running one is left to finish. Any
movement calls `cancel_vehicle_visit` (`cancel_bus_visit` is its alias): a sliding
crate returns to where it came from, ramp or bed, and the hold is released.
An AI truck never takes over a manual exchange. While the truck stands at the ramp,
`RoadCar.can_board` also lets the child move its crates by hand. Each landed crate
requests an autosave. The world format is unchanged.

**Speedometer.** The bottom HUD slot holds a non-interactive digital
speedometer (whole km/h, horizontal bar, reverse arrow). `FreeDrive` owns the
toy scale (`METERS_PER_MAP_UNIT`, 32 units ≈ 4 m), `display_kmh`, the per-kind
`max_forward_speed_for` and `speedometer_ratio`, all read from the actual
`drive_speed`, never the pedal; the meadow factor does not rescale them.
`DrivingHUD` places it once per layout, clear of every control in all modes
(falling back above the pedals on narrow screens). Its plate, fixed gradient
bar and arrow paint only on layout/theme changes; a new speed resizes the bar's
clip and rewrites the number only when the whole km/h changes.

**Steering modes (Free Drive II, Stage B).** `DrivingHUD` has three equal,
live-switchable modes: `wheel` (default), `arrows` (two tactile pads with a
progressive ramp, single-pointer slide across the groove, and a round Horn
button) and `tilt` (a wooden level bar whose puck moves by transform only).
`DrivingHUD.set_steering_mode` releases only steering/horn pointers, never
pedals, keyboard throttle/brake, `drive_speed` or `_reverse_armed`, and no
mode redraws per frame. The pure `TiltSteering` processor
(`scripts/view3d/tilt_steering.gd`, injectable sensor/platform seams)
prefers gravity over the accelerometer, rejects NaN/Inf and zero vectors,
EMA-filters a lap-and-upright `asin` roll angle (τ = 0.055 s), applies a
±3° dead zone remapped over `FreeDrive`'s own 0.05 floor with full lock at 19.5°
(sensitivity 1.0), undoes `FreeDrive.STEER_CURVE` so that the car's steering grows
evenly with the tilt from zero at 3° (10° ≈ 0.45, 15° ≈ 0.74; `curved_steer` itself sets in
from zero just outside its dead zone, and so does the puck), auto-calibrates
(±25° clamp) on entry and on a bar tap, damps 180° orientation flips for
0.25 s, and reports unavailable after 0.6 s without samples so the HUD
falls back to `wheel`. Godot 4.7.2 already rotates Android sensor vectors
into screen coordinates, so screen-right is `vec.x` in both landscape
orientations (`screen_right_component` is the single isolated hook);
`input_devices/sensors/enable_gravity` and `enable_accelerometer` are on
in `project.godot`, without which Android never registers the sensors.
The top-left Free Drive row carries one steering-mode button (mode
pictogram) opening a 3-icon popover in `ViewMode` (mutually exclusive with
the Environment panel and cab picker, dimmed tilt tile while unsupported);
its taps claim only their own pointer. The choice and `tilt_sensitivity`
(0.6–1.6) are device preferences in `user://graphics.cfg` (`[free_drive]`
in `GraphicsSettings`, sanitized on load/save), loaded by `Main` and
applied via `Main.request_free_drive_steering_mode`; a runtime tilt
fallback never overwrites the saved preference. `WorldStore.VERSION`
stays 45 and `world.json` is untouched.

**Driving Assistant (Free Drive II, Stage D).** `free_drive_assist.gd`
(`FreeDrive.assist`) is an optional co-pilot. `FreeDrive.step` asks it once per
step only while `assist_enabled`; off, driving is exactly the manual one. It returns
`steer_nudge` (added to the child's curved steering while rolling forward),
`speed_cap` with `cap_decel` (an upper limit in the gas and coast branches of
`_step_speed`, never throttle, never touching the brake or reverse) and a discrete
`cue_state` (`IDLE`/`LANE`/`YIELD`). It only reads the road network, obstacle
grid, gates, signals, walkers and cars; AI traffic keeps ignoring the driven vehicle.
The child always wins: following the road the nudge is at most 0.85 of full steering and
slew limited only on its way in. Steering against it fades it out between 0.04 and 0.32 of the child's own
steering; in the same direction both add up monotonically to `nudge + own * (1 - nudge)`
(`nudge_share`). Leaning, however firmly, towards a road that turns off within the known
route picks that exit: while the child leans that way, the nudge makes the sum of both what
the turn needs, up to full steering, so there it may exceed 0.85 or take back a part of a wheel
held too far (`_picks_way`, `_choice`). A hand that lets go keeps the picked exit for 0.5 s, with the nudge
within 0.85 again; steering the other way ends it, and its blinker, in the same step. Anywhere else firm steering away from the lane for 0.25 s, or any firm steering
for 0.8 s while held at a light or zebra, lets go of the road until it was really
left or the vehicle runs along it again. The road is taken up within 0.55 of its
width and 40°, and let go beyond 0.85 and 55° (wider while turning at a junction).
- *Road and bends:* the followed edge is a hint moved along each step; only a lost
  hint searches the network. The route covers 150 units, picks junction exits by the
  heading and the child's lean. The guide (`_build_guide`) is a cached `Curve2D` of the lanes
  along it with corners at junctions rounded off (a long body swings out before a right turn);
  a pure pursuit follows it, looking 22–46 units ahead and less in tight bends. The real curvature
  of the next 140 units caps the speed so that the nudge can hold every bend, never below 0.28 of
  the top speed. A right-angled bend of a 34-unit centre radius is held in both lanes, also by a bus.
- *Obstacles:* capsule probes up to 84 units ahead along the lane (or the present arc
  off the road), including closed gates and bridge rails; also on the meadow.
- *Stops and ramps:* easing to 42 u/s from 115 units, then none for that place until
  the vehicle is 125 units away (`last_departed`).
- *Traffic:* the stop line of AI traffic (`RoadTraffic.stop_line_trim`, up to 6 units
  earlier for a bus or truck so its nose stays off the crossing road), occupied zebras
  and vehicles ahead on the same level.
- *Cost:* gates, walkers, bays and nearby cars are collected at 10 Hz; bend, obstacles
  and stop lines take turns, one per step, and their distances shrink in between.

The preference is `[free_drive] assist_enabled` in `user://graphics.cfg` (default off),
applied live via `Main.request_free_drive_assist`; live state is reset by `start`, `stop`
and the toggle and is never saved. `ViewMode._assist_button` repaints only when on/off,
easing or the theme changes. The HUD wheel shows the child's steering plus
`FreeDrive.assist_steer()`, eased; that share never enters `steer_value` or `steer_input`. On narrow phones it and the steering-mode button take a
second row under the view pill.

**Driving feel (Free Drive II, Stage E).** `FreeDrive._step_feel` runs after the vehicle
has moved and only writes results: `RoadCar.steer_visual` (at most ±0.44 rad), `susp_pitch`,
`susp_roll`, `susp_bounce`, `surface_kind` and `signal_side`. They never change how the
vehicle drives (its turning radius at full steering is 25 units when slow to 56 at top speed, 1.35
times that for a long body), are zeroed by `start` and `stop`, and live neither in `world.json`,
`HistoryState` nor the 3D rebuild signature. `VehiclePose` carries them for the driven
vehicle only (`driven`).
- *Ground:* deck, then level crossing, forest track, asphalt, field or meadow; in winter
  everything soft is `snow`. Rails are looked up at 4 Hz.
- *Wheels, 2D:* a driven vehicle with turned wheels is drawn directly (steps of 3°);
  every other one keeps the shared `VehicleAtlas`.
- *Wheels, 3D:* `ModelLOD.set_steering` swaps the driven vehicle to a body without front
  wheels plus two wheel meshes at LOD 0–1 (two more draw calls); `release_steering` restores
  the plain mesh and frees them. The baked car is split by whole triangles
  (`CAR_WHEEL_BOX`), which relies on its tyres and hubcaps being closed separate pieces;
  a new car model must keep that. Bus doors share the same live-body path.
- *Springs:* `WorldView.sprung` tilts only the model, about the axle height. Cameras follow
  `pose_frame`, which knows nothing of it, so the horizon stays still in Chase and Cab.
- *Puffs:* one pooled `MultiMesh` of at most eight opaque shapes without a shadow, hidden
  whenever none is in the air; not raised on asphalt, a deck or rails, when slow, or at LOD 2.
- *Blinkers:* `free_drive_signals.gd` (`FreeDrive.signals`) decides `signal_side`, shown by the
  ordinary `RoadCar.blinker_lit`. Only rolling forward on asphalt, a bridge or a crossing counts:
  a turn at a junction with a road on that side (or `FreeDriveAssist.turn_side`), a stop or ramp
  ahead beside the road (until the vehicle has stood there), turning in to a car park, fuel
  station or depot, and slowly pulling over to the edge. Steering is compared with what the bend
  of the road itself needs, so following a curve never blinks; pulling over means at least 19 units
  off the middle of the road (the lane runs at 13), 8° outwards and below 38 u/s or braking, so
  corrections within the lane do not blink either. While the assistant steers, only its own turns
  signal a junction. Once begun, a junction signal may cross
  the 12 units of grass inside the corner. Nearby junctions and buildings are cached
  at 4 Hz and forgotten with the obstacle grid, a new `RoadNetwork.serial` or on the way up or
  down a bridge; roads on another level are ignored. A bus terminal
  has no side of the road and gives no signal.
- *Tracks:* `drive_tracks.gd` (owned by `Main`, `WorldState.drive_tracks`) is a ring of 2048
  samples fed only by `FreeDrive`: two tyres on meadow and snow, one path in a field, nothing
  on asphalt, forest tracks, decks and crossings, when standing or across a jump. They hold
  180 s and fade for 40 s of play (the constants of `field_crops.gd`); a pause stops their
  clock. Transient: not in `world.json`, `HistoryState` or `WorldView.signature()`; dropped with
  another world or season, kept across 2D/3D, a new drive and a 3D rebuild. After an edit of
  the obstacle geometry (`invalidate_free_drive_obstacles`), samples on changed or built-over
  ground go (64 a step); what only covers a side of a track is drawn above it in 2D and 3D. Drawn by `drive_tracks_2d.gd` (parts
  redrawn on growth or a fade step) and `view3d/drive_track_ribbon.gd` (chunk meshes; a new
  sample writes only its corners, fading only moves the texture, multiplied with the ground).
- *Pressed crops:* `view3d/drive_crops.gd` calls `field_crops.press` under the vehicle and along
  the field samples the crops do not know yet: new ones, those driven on the map, and after a
  rebuild (`builds`) all living ones, a few a frame. It alone steps the crops, by the clock of
  the tracks. In a field without snow the ribbon is one bed on the ground below the stalks.
  `tools/drive_tracks_capture.gd` renders tracks, crops and the Zvuk panel.
- *Piles:* `drive_piles.gd` (owned by `Main`, `WorldState.drive_piles`) keeps at most five piles
  and scattered rests (leaves in autumn beside a forest, snow in winter anywhere on open
  meadow, hay in summer beside a field, none in spring). While the child drives, it tries every
  0.25 s: in winter one random spot in reach, in autumn/summer up to 20 random points (sampled
  from 220, so a source cell nearer than the 320 minimum pile distance can still be found) until
  one lands on a forest/field cell, then a walk in a random cardinal direction through cells of
  that kind only to a meadow cell directly beside them and a pile a little beyond it — at most
  about 94 from that cell's middle by construction, with `open_meadow` keeping it clear of the
  wood or field itself; any other kind along the walk ends the sample, and no such cell in reach
  means no pile. Then the same checks
  as before: open meadow only (`open_meadow`, at most once per try), out of
  the picture (`Main.out_of_sight`) or far away in 3D, where the pile grows in. `drive()` finds
  a hit and returns its force; `FreeDrive` only adds a little rock to the bounce, never touching
  path or speed. Transient like the tracks; an edit of obstacles rechecks the ground
  (`recheck()`), a full world change clears all, pause stops its clock. The look and the flight
  of a piece are a closed-form function of its age in `drive_pile_art.gd`, shared by
  `drive_piles_2d.gd` and `view3d/drive_pile_batch.gd` (three MultiMeshes of fixed capacity, the
  shared vertex material, warmed up at the end of a rebuild).
  `tools/drive_piles_capture.gd` renders it, [measurements](work/drive-piles.md).
- *Sound:* `free_drive_audio.gd` (owned by `Main`) has three players on the SFX bus (engine,
  ground, one-shots) and, on the `Ambient` bus, the rustle of a field and one voice for piles. Loops are synthesised once
  per vehicle kind on a worker thread and shared. Pause, background, muted effects and the end
  of the drive are silence. Two independent device switches: **Zvuky jízdy** is the vehicle
  (all three SFX players), **Zvuky okolí** the rustle and the piles. The rustle replaces the ground sound in
  a field without snow once it is made, in an equal-power crossfade; with Zvuky okolí off the ordinary grass sound of Zvuky jízdy is back.
  Without a slider of their own both also follow the volume and mute of game sounds.

`tools/driving_feel_capture.gd` renders all of it in four seasons;
`play_free_drive_test.gd -- --feel-only` runs just its checks.

**Giving a figure a lift.** `lift_wishes.gd` (`Main._lifts`, stepped after `FreeDrive.step`,
only for a driven car) owns the whole transient state: the figure asking by the road
(`waiting`), its circle, the passenger, its goal and the way there. Nothing of it is saved, in
Undo or in the rebuild signature. The passenger is simply whoever sits in the driven car, so
one put there by hand or loaded with the world gets a goal as well.

- *Asking:* a look around takes one small step a frame (one figure, then one goal), after a
  quiet of a minute or more. `FigureWalks._can_start` and `Main._wish_for` leave `waiting`
  alone; every other change of it is noticed by the next `step` and releases it. Edits, Undo,
  load and reset end the drive first and `request_free_drive_stop` calls `stop()`. A figure on
  its way to the car is saved at its own place (`resting_place`). The goal is looked at once a
  second and again before boarding; once somebody else has the last place, the invitation ends.
- *Observatory:* a goal only after dark (`gazing.dark()`), never by day; a ride under way at
  daybreak ends there all the same. All towers together are one draw among the goals (`_places`),
  the other towers come last. Room and places come from `gazing.goals(item)`. The circle needs open
  ground to a free spot or to the ground before the door, never through the tower; this is looked
  at again once a second and when getting out, with the reach measured from the same point
  (`_approach`). If it is lost, another circle is tried, never the refused one, then another goal.
  Darkness is checked again when a goal is taken; an invitation already waving outlasts dawn.
- *Circles* (`circle_near`) lie on level road away from junctions, rails, water, zebras and the
  bays of buses and trucks, with open ground between the kerb and the figure or the entrance.
- *Way:* `road_way.gd` runs one shortest-path search from the goal; the arrow then only reads
  its table of distances (10× a second), also after leaving the way. The table is kept by edge
  and direction, so no way turns round on the road, except where the car is. A new search needs a new
  goal or a changed network (`RoadNetwork.serial`).
- *Getting out:* in the goal's circle through `FigureWalks._set_off`, so the walk and the rest
  follow the existing rules; on a tap (`Main.request_passenger_out`) at `FigureWalks.spot_beside`.
  What the world does by itself (a figure arrives, somebody takes a crate) is never an undo
  step and keeps Redo (`Main.commit_automatic_change`); a step would also end the drive.
- *Views:* `WorldState.lift_circle` (with `lift_circle_revision`), `lift_way` and
  `lift_passenger`. `lift_art.gd` holds the circle for 2D (`Main._bay_glow`) and 3D and the arrow
  mesh; `view3d/lift_guide.gd` shows both in 3D, warmed up at the end of a rebuild;
  `view3d/passenger_portrait.gd` is the picture in the driving HUD.

`tools/lift_capture.gd` renders all of it in the complete game;
`play_free_drive_test.gd -- --lift-only` runs just its checks.

**Mud and the wash.** `car_wash.gd` (`Main._car_wash`, stepped once a frame, not while paused)
is the only writer of `RoadCar.mud` (0..1), `foam`, `shine` and `wash_clock`.

- *Mud:* the driven vehicle gets dirty by the distance covered off asphalt, bridges and level
  crossings; rain takes a little off every dirty vehicle, never quite all. It is a look only.
  `mud` is saved in the vehicle's record in the world and in history (no key when clean, so
  `WorldStore.VERSION` did not grow; an older game loads such a world and shows clean vehicles).
  Foam and glint are not saved. None of it makes an undo step.
- *Wash:* any dirty vehicle with its middle under the roof (`FuelStation.roof_above`), also one that
  drove there by itself; `CarParking` keeps that one at the pump until `washing()` ends. Moving on, dragging it, carrying or losing the station lets the foam fade; edits that end
  the drive, Undo and load call `clear()`.
- *Station:* `fuel_station.gd` holds the roof, its two back posts and the heights for the 2D and
  3D picture and for `free_drive_obstacles.gd`. No post may stand in the way of the cars. The 2D
  roof (`MAP_CANOPY`) is smaller than the real one, so that it does not hide the vehicles.
- *Camera:* `Main._sync_wash_camera()` puts the driver of the chase view into the cab under the
  roof and back after it. A view chosen by hand (`set_chase_camera`) ends that; the temporary view
  is never the saved preference.
- *Views:* they read `mud_step` (`RoadCar.MUD_STEPS` steps), `foam`, `shine` and `wash_clock` from
  `VehiclePose`; nothing is in the rebuild signature. `wash_art.gd` holds the shared places,
  colours and the 2D picture (mud is painted over the cached picture of the vehicle),
  `car_wash_2d.gd` the foam on the map. In 3D `view3d/vehicle_mud.gd` puts one shared overlay
  material per kind, step and season on the vehicle (LOD 0 and 1), `view3d/wash_foam.gd` draws foam,
  bubbles and the glint for two washes, the driven vehicle always among them, in MultiMeshes warmed up at the end of a rebuild,
  and `view3d/wash_windscreen.gd` the foam and a small glint on the glass of the cab, under the HUD.
  A glint seen only there comes once more over the vehicle when the view returns behind it.
- *Sound:* a bubbling loop of `free_drive_audio.gd` on the `Ambient` bus, only for the driven vehicle.

`tools/wash_capture.gd` renders all of it in the complete game;
`play_free_drive_test.gd -- --wash-only` runs just its checks.

## Planetarium and telescope (orientation)

The detailed contract is in the “Astronomical sky and Noc (Night) mode” row above; here only where to look:

- **Observation mode and camera ownership:** `scripts/view3d/view_mode.gd` owns camera state, snapshot/restore (`capture_camera_snapshot`, `restore_camera_snapshot`), override handoff (`begin_camera_override`, `end_camera_override`, `apply_camera_override`), popover state (`has_open_popover`) and the overview focus query (`camera_focus`). `scripts/view3d/sky_explorer.gd` drives observation exclusively through this public API (0 accesses to private `ViewMode` fields; return level by level via `handle_go_back()`); voice `scripts/sky_voice.gd`. Observation is always from a balloon: entry rises above the overview centre (or, from the cab, above the subject's place at that moment, no ride-along), the float height is the highest static-scenery top plus a clearance (recomputed on entry and after a static rebuild, one landscape near plane), looking down reaches −60°, and a landscape tap below the horizon flies the balloon there clamped to the world (selection and aim kept). The mode also opens by day (Sun in the entry button; no auto-exit on the day phase - only an empty sky exits). An observatory is the second way in (`scripts/observatory_visit.gd`, owned by `Main`): a Hand tap opens its dome (live state), from the map prepares the landscape view, then calls `ViewMode.enter_observation(origin)`, i.e. the same `SkyExplorer.enter` with an origin. The explorer first glides the camera (through the same override) to just above that dome; the eye stays there, without balloon, flight or ring. Leaving calls the origin back, which shuts the dome and returns to the map if the tap came from there. The visit owns cancelling by a press for the pending entry and the glide (also while a static rebuild makes `ViewMode` ignore input); the pointer that cancelled cannot start a new visit with its release. Sky availability is checked again before 3D is requested and at the handoff. Another press during the pending entry or glide, Back/Escape (one step in `Main._back_step`), Undo, a new world or removal of the tower ends it; a modal panel or going to the background drops a pending entry; while paused a tap only resumes. From the map, whether the sky can be observed is `AstronomicalSky.observable()`, the rule of `explorer_available()` evaluated without a 3D view; if not, the dome opens a third and shuts. While at least one figure is inside (`Observatory.is_occupied()`), live state outside the 3D rebuild signature lights the round door window with a silhouette and a soft step spill (`ObservatoryArt.draw_door_window_glow` above the 2D night veil in `Atmosphere.EveningPaint`, and two cached unshaded meshes synced by `Scenery._sync_observatory_occupancy` in 3D).
- **Filtered Sun and eclipse:** the catalog Sun is `telescope: "solar"` and the resolver's `telescope_ok` offers only the filtered path, through the one shared `SkyVisibility.sun_view_ok` rule (geometric altitude above the horizon and the atlas disc visibility past `SUN_VIEW_MIN`); the telescope's enter/end gate uses the same function, so snow/rain/fog disable the atlas button and end a showing view instead of opening into a refusal. In `sky_telescope.gd` the unfiltered iris rule is unchanged for every other path (`open("sun")`/detail guards strip the Sun); the solar path (`open_solar`) slides a dark filter over the eyepiece, then draws a textured Sun sphere at its true angular size (standard material in both renderers, lazy, textures released on close) with the Moon's black silhouette at its true topocentric offset where it overlaps. The atlas Sun card carries the telescope button, the safety `warning_cs`, and the eclipse button (bitten Sun pictogram, hidden where the 2026-08-12 eclipse does not overlap at apparent Sun altitude ≥ 2° or the jump would be refused); the best instant is the pure, cached `SunMoon.eclipse_2026_08_12_best` at the player's place, taken via `Main.go_to_sky_instant`.
- **Sun surface (Stage C):** the filtered sphere is oriented by P/B0/L0 (`scripts/astronomy/solar_rotation.gd`, Meeus ch. 28/29, example 28.a pinned in tests) with a rotating basis around the solar pole, so spots drift with the date; a non-rotating multiply overlay sphere re-adds limb darkening. Surfaces are real NASA SDO composites (HMI white light 2048×1024 + AIA 304 Å 1024×512 + radial glow, ~373 kB total) built reproducibly by `tools/astronomy/build_sun_maps.py` (manifest `data/astronomy/telescope/SUN_MANIFEST.json` with input hashes and the NASA/SDO credit; raw images never shipped, no network at runtime). The summer-2026 surface is illustrative on other dates (documented in the player docs). The red big-picture toggle (amber frame, Back one step) shows the 304 Å sphere with the off-limb glow; the Moon silhouette exists only in the filtered white-light view. Steady solar frame cost is a handful of extra draw calls over the planet detail (one sphere + overlay; detail adds glow quad).
- **Celestial Atlas** ([work/celestial-atlas.md](work/celestial-atlas.md)): static targets in `scripts/astronomy/celestial_catalog.gd`, their current state only through `celestial_resolver.gd` (reads `AstronomicalSky.atlas_context()`, no ephemeris of its own), good observing time in `observation_finder.gd` (pure, runs on `WorkerThreadPool`). `scripts/view3d/celestial_guide.gd` holds the target, marker mode and the throttled state, `celestial_markers.gd` the overlay geometry, `celestial_atlas_panel.gd` the shelf. The camera stays with `sky_explorer.gd` (`select_target`, `start_glide`, `open_telescope_for_atlas`); the only way to change the sky time from the atlas is `Main.go_to_sky_instant(jd)` (one undoable step). Marker mode is the device preference `celestial_markers_mode`. Pictures: `data/astronomy/atlas/` from `tools/astronomy/build_atlas_pictures.py`. Tests: `tests/celestial_atlas_checks.gd`, `tests/celestial_ui_checks.gd` (suite `astronomy`).
- **Telescope:** `scripts/view3d/sky_telescope.gd` (its own 3D nodes in a SubViewport), models `scripts/astronomy/jupiter_moons.gd` and `planet_disc.gd`, faint stars via `StarCatalog.stars_in_cone` (`scripts/astronomy/star_catalog.gd`).
- **Sky layers:** `scripts/view3d/constellation_layer.gd`, `planet_layer.gd`, `milky_way_layer.gd`, all driven by `scripts/view3d/astronomical_sky.gd` (shader + `standard` fallback); the pure model and object picking in `scripts/astronomy/` (`sky_picker.gd`, `constellation_catalog.gd`, `sky_visibility.gd`).
- **Telescope assets:** the scene tree owns task IDs until the main thread collects completed jobs. Each worker returns one private CPU image or faint catalog. Source solar maps use Godot's Keep File import mode. The telescope loads GPU-compressed planetary maps on the main thread as the aim needs them, with the same one-texture-per-frame limit, and releases them on solar entry. The telescope uploads at most one map per frame, abandons session jobs on close, and reuses uploaded maps across renderer switches. Day entry and Sun selection can decode solar maps ahead of the view. The filter plate stays covered through white-light warm-up, and optional visuals require their own maps.
- **Tests:** tree checks in `tests/astronomy_test.gd` (`_sky_explorer_checks`, `_sky_explorer_cab_checks`, `_telescope_checks`, `_sky_panel_3d_checks`, `_standard_renderer_tree_checks`); pure model in `tests/astronomy_checks.gd`, `constellation_checks.gd`, `planet_checks.gd`, `sun_moon_checks.gd`, `milky_way_checks.gd`, `deep_sky_integration_checks.gd`, `visibility_checks.gd` (suite `astronomy`; profiles `Astronomy`, `UI`, `Full`); `sky_voice_checks.gd` runs through the `advanced_play` suite (profiles `Play`, `Full`).

## Figure animation

Figure walking in the 3D view has one shared animation state and three admissible rendering techniques; when no safe technique is available, the static model remains. In the actual game, animation is enabled by default with automatic technique selection (`RenderOptions.gameplay()` sets both groups to `auto`); diagnostic profiles have it disabled and production drawing is then exactly as without animation. The vertex shader remains the preferred technique on compatible devices; rigid parts are, by the user's decision, the long-term compatible fallback (functionally verified VI-A2 prototype on Moto G73), and skeletal animation remains a possible future main technique. The ceiling of simultaneously animated figures is configurable (`RenderOptions.person_walk_max_animated`, steps 0/8/16/32, normalization `PersonWalk.normalize_animated_limit`, default limit by device from `DeviceProfile.default_walk_limit` (Galaxy Tab A7: 16, others: 32); the hard ceiling `PersonWalk.MAX_ANIMATED_LIMIT = 32` remains a constant and limit 0 is equivalent to disabled animation including UV2 baking); leg shadows of rigid parts remain enabled, disabling them is only a future performance candidate.

- **Shared state (`scripts/view3d/person_walk.gd`):** `PersonWalk` is the sole owner of the per-figure state — phase from `walk_distance` and the step `STRIDE_3D` (0.35 m), animation strength and its ramp-up/ramp-down, slots with a ceiling and a minimum hold time, decay of a retired figure and the LOD 0/1 gate (LOD 2 and standing figures have one mesh and one draw call). The only output for rendering is `swing` (and strength), computed by the shape of the `cubic` profile from `swing_for` (the default profile accepted in VI-A3, common to the shader and the rigid parts; `baseline`/`flat` remain switchable via `RenderOptions.person_gait_profile` and apply only when animation is enabled). Selection of the nearest animated figures with the effective ceiling (16 or 32 by device) and hysteresis runs in a single pass `WorldView._refresh_walk_slots` (`scripts/view3d/world_view.gd`) over this state and is shared by all techniques; the ground-contact rules (`body_drop`, lowering the frame by `ground_lift` and bobbing proportional to strength) live in `PersonWalk`/`WorldView`, not in the techniques. Neither the simulation nor the DTO (`PayloadPose`) knows anything about the technique.
- **Technique interface:** a small object with four methods over the figure state `st` (the state is owned by `PersonWalk`, the technique only reads it and writes for its own application state) — `attach(st, model, plain_material)`, `apply(st, model, swing)`, `release(st, model, plain_material)`, `is_rendered(st, model)` plus teardown `destroy(st, model)` (the shader destroys the instance directly, the swap only for a live model; see the inner classes `Technique`/`ShaderTechnique`/`RigidTechnique` in `person_walk.gd`). The shader technique (instance uniform plus instance swap because of slots) and the rigid parts (body + two legs, hip pivots, standard material) are two implementations; there is neither a hierarchy beyond that nor a registry. A future skeletal technique will fit the same interface without changing the state.
- **Technique selection by capability:** a single pure function `PersonWalk.pick_technique(requested, powervr_required)` → NONE / SHADER / RIGID: the requested technique → if it is unsafe on the device (shader on the PowerVR workaround, while `POWERVR_VARIANT_VERIFIED = false`; VLACKY-5), then rigid parts → otherwise NONE. `RenderOptions.person_walk_request` (`scripts/view3d/render_options.gd`) holds only the request `"off"` (default) / `"auto"` / `"shader"` / `"rigid"`; it is called by `WorldView._walk_technique()` (live technique) and the second call `ModelLOD._walk_on()` (`scripts/view3d/model_lod.gd`), which bakes UV2 into templates according to the same decision. Fallback order: **shader → rigid parts → static model**; a future skeleton may be the main technique, and the shader and rigid parts will remain fallbacks.
- **Source of truth for limbs (`scripts/view3d/person_rig.gd`):** part codes in UV2.x (body, leg L/R, arm L/R, half of skirt/coat L/R), hip and shoulder pivots, amplitudes and the single `limb_transform(part, swing)`; the baked weight is UV2.y from `person_model.gd`. The shader substitutes its constants from this source into placeholders (`%HIP_PIVOT_ZPOS%` etc. in `world_view.gd`) and is a GLSL copy of `limb_transform` + `PersonWalk.body_drop`; the rigid parts take the mesh split and pivots from there, and a future skeleton can map the part code to a bone index and UV2.y to the bone weight.
- **No separate catalog:** both techniques are derived from the same cached variant mesh (`model_lod.gd`, LRU 540 with unchanged keys — shared geometry, seasonal clothing). Rigid parts of people and little animals share one derived cache (`RIGID_CACHE_LIMIT` 64, the key is the source mesh, the record carries the group). An item is pinned by a live holder of either group; it is released on template invalidation, FIFO eviction or reset, and for a pinned one the release is deferred and completed when the last holder detaches. Detaching alone or `forget` does not delete the item (the mesh is not split again). Switching the technique of one group does not delete the other's items.

Entry points: state and techniques `scripts/view3d/person_walk.gd`, rig `scripts/view3d/person_rig.gd`, UV2 baking `scripts/view3d/person_model.gd` + `scripts/view3d/model_lod.gd`, request `scripts/view3d/render_options.gd`, slot selection and material `scripts/view3d/world_view.gd`. Checks: `tests/character_lod_checks.gd` (suite `view_models`).

**Animals (VI-C)** use the existing `PersonWalk` in LOD 0/1. `RenderOptions.animal_walk_request` has the default value `off` and uses `PersonWalk.pick_technique` to choose the technique.

**Common rules of both groups:**

- One effective limit (`person_walk_max_animated`, the name stayed for compatibility) and one selection of the nearest. Shader, rigid parts and holders still running out count toward occupancy. No per-group quotas. Limit 0 disables both groups including UV2 baking.
- The shader uniform block belongs to an instance until its destruction. At the end of a sync and of a LOD pass, physical instances ≤ shader holders ≤ limit holds (`PersonWalk.physical_shader_instances()`, limited diagnostic records). The game has a single `WorldView`; the budget is not summed across views. Another concurrent 3D view would have to solve it anew.
- A change of the effective technique rebuilds only the models of the affected group and preserves their LOD. While the change is waiting for `sync()` (return from the map), the LOD hook does not select slots.
- The walk height correction is stored only where placement used it (passengers in a vehicle do not have it).

`animal_model.gd` writes part marks into UV2. `animal_rig.gd` determines pivots and motion, and `animal_walk.gd` draws it with a vertex shader or with rigid parts from the cache. The phase comes from `PayloadPose.walk_distance`. Four species, when walking animated on open terrain, compensate the original bobbing according to the drawn strength. The bunny keeps its hop. Passengers and little animals on supports release the slot immediately. Details are in [Character Art VI-C](work/character-art-vi-c.md).

## Map of `scripts/main.gd` (7,686 lines, 341 functions)

By function names (line ranges go stale quickly). `Main` is the composition root: it holds constants and state, compatibility property getters delegating to `world_state` (keep them as long as modules read `world._*`) and the public `request_*` facade.

| Area | Key functions |
|---|---|
| Initialization | `_ready()` (injection of `model` + `assert`, signals), `_exit_tree()`, `_notification()` |
| Saving and main loop | `_save_world()`, `_request_save()`, `_schedule_save()`, `_autosave_world()`, `_poll_save_job()`, `_save_completed()`, `_close_and_save()`, `is_editing()`, `is_pointer_busy()`, `_process()` (including the countdown of automatic season cycling) |
| Input and gestures | `_unhandled_input()`, `_touch()`, `_mouse_button()`, `_begin_interaction()`, `_move_interaction()`, `_end_interaction()`, `_select_tool()`, `_cancel_interaction()` |
| Building and placement | `_begin_feature()`, `_finish_feature()`, `_place_train()`, `_place_car()`, `_place_person()`, `_place_boat()`, `_finish_drawing()`, `_begin_erasing()`, `_finish_erasing()` |
| Tracks, roads, bridges, water | `_connect_tracks()`, `_create_junction()`, `_finish_road()`, `_finish_walkway()`, `_finish_stream()`, `_set_bridge_span()`, `_stretch_bridge()` (track drawing and repairs are delegated to `track_*.gd`, `rail_*.gd`) |
| Cargo and wishes | `_pick_up_cargo()`, `_drop_cargo()`, `_unload_train()`, `_refresh_wishes()`, `_wish_for()` |
| Season, day, weather, holidays | `_set_season()`, `advance_season_cycle()` (incl. the CLI preview `--season-cycle-seconds=`), `_set_day_phase()`, `advance_day_clock()`, `_set_christmas()`, `_set_weather()`, `_refresh_day_light()`; audio and settings via `_apply_audio_settings()` etc. |
| Undo/Redo history | `_push_history()`, `_apply_history_state()`, `_redo_last_action()` |
| Camera, cinema, new world | `_update_camera_follow()`, `_start_cinema()`, `_stop_cinema()`, `_reset_world()`, `_request_world_reset()` |
| Drawing | `_draw()` — overlay only (grid, snapping) |
| Facade for views and the game | `step_figure_aside()`, `request_vehicle_drive()`, `request_vehicle_speed()`, `request_vehicle_turn()`, `request_boat_drive()`, `request_figure_move()`, `request_play_tap()`, `request_train_action()`, `request_switch_toggle()`, `request_road_vehicle_action()` |

## Invariants

- `WorldView` reads geometry and entities through DTOs from `WorldState` (the environment directly from `WorldState`, UI/camera are handled by `view_mode.gd` over `Main`); live state (doors, barriers, pressed crops) is outside the 3D rebuild signature.
- DTOs and records are `RefCounted` without references to nodes; returned data from `read_payloads()` / `read_payloads_run()` are detached copies and changing them must not change the game. The view-sync fast path `read_payloads_into(target, pool)` (and `WorldView.pose_for()` / `_live_payload_poses` for payloads) reuses pooled `PayloadPose` instances that are borrowed only until the next sync with the same pool.
- `PayloadPose.height` for a support carries the height of its surface in meters. The model and the camera share the anchor on the support or seat in `WorldView`. The scale and tilt of a seated animal are carried into the camera, the hop is animated by the model.
- `ModelLOD` shares the animal mesh and material by species and LOD level. Without distance LOD an animal uses the same LOD 0 template. A change of `WorldState.generation` releases the templates. 2D portraits are drawn by `character_art.gd`.
- Views change the game only through `Main.request_*` commands; an invalid command returns `false`.
- Record IDs are stable during the life of an entity, including Undo/Redo.
- Traffic lights: `WorldState.traffic_lights` holds the saved records and `traffic_light_marks` the derived posts (part of the 3D `signature()`). The live `traffic_light_aspects` and `traffic_light_revision` are excluded from `signature()`: a colour change redraws only the 2D signal overlay and rewrites the 3D lens batches, never rebuilds the world.
- Sign and signal posts: saved records resolve from road topology only; water and bridges never drop or rematch them. Where each post stands is derived by `Roads.rebuild_control_marks()` with `scripts/control_posts.gd` (road decks, water, manual and stream rail bridges) after every road, water or rail-bridge change and shared by 2D, the hover preview and 3D. Each mark carries `road` / `offset`; `view3d/post_mounts.gd` turns that into road height, a deck bracket or a ramp footing.
- Crate wishes (`scripts/crate_wishes.gd`): calm, ephemeral live invitations at houses, gardens, and playgrounds (`MAX_ACTIVE := 1`, never saved, `WorldStore.VERSION := 45` unchanged, never pushed to Undo, leaving crates in place). Only ground crates (`parent == _cargo_layer`) fulfill or suppress wishes, garden wishes require plain crates (`produce.is_empty()`), Free Drive keeps existing wishes quiet without spawning or fulfilling mid-drive, and at most one nearby figure plays `react()` audio (up to two more cheer silently). `WorldState.crate_wishes` and `crate_wish_revision` are excluded from `signature()`; the 2D overlay draws only on state/zoom/celebration changes, and `WorldView._sync_crate_wishes()` reuses the shared `_wish_viewport` atlas (`"crate"` / `"crate_gift"`) with zero static 3D rebuilds.
- Derived caches are not serialized. `WorldStore.VERSION` changes only together with a migration and an update of this file.
- Pause (`Main.set_simulation_paused`): `_process` simulation returns early, and tween-driven gameplay motion of figures and crates is held by `Cargo.sync_pause()` with a zero speed scale, so it still counts as running (`is_moving()`, `saved_position()`, helper waiting lists); a new gameplay tween on a figure goes through it too. What answers the child keeps running: the `place()` settle, and walks and reactions whose caller passes `by_child` (house drop and release, 3D send-to-door, pick-up, tap, horn); it defaults to false, so autonomous calls wait. Other tap tweens, appear/disappear animations, UI and music keep running.
- Turning a view off must not hide simulation entities or stop the simulation; a camera belongs to a specific view.
- Tests never load or overwrite `user://world.json`.

## Where to look when changing something

| Change | Where |
|---|---|
| New building or object | Behavior `scripts/<název>.gd`; 2D drawing `scripts/<název>_art.gd`; 3D and LOD `scripts/view3d/` (shared models and groups); tool in `toolbar.gd`, icon in `ui/icons.gd`; saving in `world_store.gd` and `history_state.gd`; seasons in 2D and 3D (checklist: [docs/dev/release-and-hygiene.md](docs/dev/release-and-hygiene.md)) |
| New saved field | Shared value field (station, building, figure, environment): `entity_state.gd` (capture, apply, validate); JSON-only / migration: `world_store.gd` (`VERSION`, `_upgrade`); live state / identity: `history_state.gd`; parity test in `tests/world_store_test.gd` (old save, reload, Undo/Redo, validation) |
| Traffic or sidewalk rule | `road_traffic.gd`, `walkways.gd`, `road_sidewalks.gd`. Shared rule: delegate; profiles `Full` and `Play` |
| Choose the Way (exit picked by the child) | `RoadTraffic.way_ahead()` / `choose_way()` with the transient `RoadCar.way`; `_plan`, `_exit_arm` and `_free_exit` read it through `_wished_port()`. Facade `Main.vehicle_way()` / `request_vehicle_way()`. View: `view3d/way_arrows.gd`, polled for the followed vehicle only by `view_mode.gd`. Never saved. Design: [work/choose-the-way.md](work/choose-the-way.md) |
| Train switches (alternation, arrows, 3D gold) | Shared query `RailNetwork.switch_ahead()` (next stem switch from the leading vehicle, ~4 s look-ahead, plain joints and branch entries passed). Live unsaved junction state `last_taken`/`by_hand` in `rail_junction.gd`. Route of a formation: the leading vehicle decides, everything behind it follows `train._route_choices`. A leading locomotive (loco-first or bare) takes the live `selected` when it crosses in `RailNetwork.move_head()`; leading wagons take it in `RailNetwork.enter_switches()`, called right before the head really moves (each chunk of `move_head()`, and the last bit to a station or shed door). Either way a stem entry is the one passage event (`last_taken`, `by_hand` = false); a locomotive behind its wagons follows their choice and records nothing, also when a formation was only placed across the points. A choice left for a switch outside the formation is stale but harmless: it is replaced on entry, and `_tail_slack()` reads the live `selected` beyond the tail. Contact rule: `walk()`, `enter_switches()` and `move_head()` count a switch as crossed only when passed by more than 0.001; a head that would stop within 0.001 before the points crosses them, and a leading locomotive placed exactly there still has them ahead (`_next(..., contact)`). A station stop is kept 0.02 clear of the points (`stop_clear_of_points()`), and a stop behind a switch is reached through it (`reach_stop()`). Every query and placement (`walk`, `_locate_cars`, `_tail_slack`, `switch_ahead`, `route_ahead`, `train_way`) is read-only. Manual `toggle()`/`choose_route()` set `by_hand`, `flip_auto()` does not. A: `RailNetwork.auto_flip_for()` (only `auto_drive`, running or timed wait, active, unlocked, nearest train — the other train's search budget is the candidate's own distance; no Undo/save), throttled 10/s by `Train._maybe_flip_switch()` before the crossing limit. Close to the switch (<280) it still flips on short stems unless the proposed route meets a road crossing (branch crossings included) within 270 of the leading vehicle (`_route_crossing_near` tests the crossings against one `route_ahead()` through the proposed exit). B: `RailNetwork.train_way()` / `choose_train_way()` under the same offer contract (`from` = entry port 0, `intended` is the actual `selected`); a real change commits the manual-toggle Undo frame in `Main.request_vehicle_way()`, confirming the shown route only sets `by_hand`. Undo: only a manual-toggle frame restores a route, and only its own switch — the frame stores the toggled junction object (`toggle_switch`) and `HistoryState.apply(..., restore_selected)` restores just that switch's recorded route, never while it is `locked` right now. Every other frame keeps all live routes (and an unchanged running train keeps its live route memory); see `Main._apply_history_state()`. The 2D tap takes its before-state directly before the toggle. C: `WorldView._switch_routes` live gold meshes (stem + both exits on the rail heads, crossfaded by the junction blade `shown` in `sync()`, opaque at rest and transparent only during the blend); `SwitchData.ports` carry the static port geometry, `shown`/`selected` stay out of `signature()` so a flip never rebuilds. Save format unchanged (`WorldStore.VERSION` 45). Tests: `advanced_play_test.gd` `_train_switch_choices` + `_train_switch_round2` + `_train_switch_round3` + `_train_switch_routes` + `_train_switch_stations`, `view_ui_test.gd` `_train_way_arrows_e2e_checks`, `view_core_test.gd` `_switch_route_overlay_checks`; pictures: `tools/train_ways_capture.gd` |
| Traffic lights | Placement, phase groups, zebra links: `traffic_lights.gd`, `roads.gd` (`apply_traffic_light()`, `resolve_traffic_lights()`). Controller and vehicle/pedestrian rules: `road_traffic.gd` (`_step_signals()`, `sync_signals()`), `walkways.gd` (`pedestrian_signal_wait()`); delegate. Drawing: `traffic_light_art.gd` (2D), `view3d/traffic_light_models.gd` (3D, LOD, snow). Tests: `tests/traffic_lights_checks.gd`, `play_roads_test.gd`, `view_core_test.gd`, `view_cache_test.gd`, `world_store_test.gd`. Design: [work/traffic-lights.md](work/traffic-lights.md) |
| Railway signals | Records, sections, aspects, queue and the 20 s let-through: `rail_signals.gd` (positions-only records like traffic lights, optional `train_signals` JSON key, `WorldStore.VERSION` unchanged; re-matched to tracks on every edit, dropped with their track, held as Undo state; evaluated centrally at ~10/s from `Main._process`, trains read the cached limit in `train.gd` — smooth stop 14 before the signal by the leading vehicle, `signal_held` is not `stopped`, held trains alone queue; hand tap modes like a switch's `by_hand`, live only, no Undo/save). Drawing: `rail_signal_art.gd` (2D overlay + preview + icon), `view3d/rail_signal_models.gd` (3D mast LOD batches, live arm/lamp outside `signature()`); tap facade `Main.request_rail_signal_toggle()` / play tap kind `signal`. Tests: `advanced_play_test.gd` `_train_signals`, `world_store_test.gd` `_rail_signal_saves`, `view_core_test.gd` `_rail_signal_view_checks`; long runs `tools/train_signals_simulation.gd`; pictures `tools/train_signals_capture.gd` |
| 3D field crops | `view3d/field_crops.gd` (`WorldView.field_crops`): looks per season, MultiMesh blocks, their detail once per `ModelLOD` pass, and the live state `press()` / `step()` / `clear()`, never saved. `scenery.gd` collects the cells and keeps the layouts in its region cache, whose keys must contain the place of the region. Checks: `tests/field_crop_checks.gd` (suite `view_cache`); pictures: `tools/field_crops_capture.gd`; study: [work/field-crops.md](work/field-crops.md) |
| New 3D detail | `view3d/scenery.gd` or `model_lod.gd`; a small detail with `distance_detail`; a value changing at runtime as a live value |
| New command from a view | `Main.request_*` in `scripts/main.gd` (facade in the map above), which calls `WorldState` |
| Planetarium (observation mode, constellations, voice) | Production: `scripts/view3d/sky_explorer.gd`, `constellation_layer.gd`, `scripts/sky_voice.gd`. Tests: `tests/astronomy_test.gd` (`_sky_explorer_checks`, `_sky_explorer_cab_checks`, `_sky_panel_3d_checks`), `tests/constellation_checks.gd`, `tests/astronomy_checks.gd`; `sky_voice_checks.gd` through the `advanced_play` suite (profiles `Play`, `Full`) |
| Telescope and planets | Production: `scripts/view3d/sky_telescope.gd`, `planet_layer.gd`, `scripts/astronomy/jupiter_moons.gd`, `planet_disc.gd`, `planets.gd`. Tests: `tests/astronomy_test.gd` (`_telescope_checks`), `tests/planet_checks.gd`, `tests/milky_way_checks.gd`, `tests/deep_sky_integration_checks.gd` |
| Astronomical model (time, ephemerides, visibility) | Production: `scripts/astronomy/` (`sky_math.gd`, `sky_time.gd`, `sky_state.gd`, `sun_moon.gd`, `day_light.gd`, `sky_visibility.gd`, `star_catalog.gd`, `sky_picker.gd`). Tests: `tests/sun_moon_checks.gd`, `tests/visibility_checks.gd`, `tests/astronomy_checks.gd` (profiles `UI`, `Full`) |

## Tool safety isolation and archive

- `tools/upload_probe.gd`, before `add_child(uploader)`, isolates `config_path`, `queue_directory` and `legacy_credentials_path` into its own temporary folder outside `user://` and `res://` (without passing through symlinks/junctions) and cleans it up after finishing and also in `_exit_tree()` (fix A12, covered by the regression test `_upload_probe` + `_upload_probe_profile`).
- `archive/historical-probes/` (under `archive/.gdignore`, outside Godot's import) keeps 29 one-off historical probes and capture scripts without active callers; the procedure for restoring from revision `559a07f` is in [archive/README.md](archive/README.md).
