extends Node2D
const RoadKind := preload("res://scripts/road_kind.gd")

const WorldState := preload("res://scripts/world_state.gd")
var world_state := WorldState.new()
## KreslenĂˇ traĹĄ â€“ prvnĂ­ hraÄŤka.
## DĂ­tÄ› prstem stavĂ­ koleje, vlak vloĹľĂ­ nĂˇstrojem, aĹľ bude pĹ™ipravenĂ©.
## Ĺ¤uknutĂ­ na vlĂˇÄŤek = houkĂˇnĂ­. ZpÄ›t vracĂ­ tahy, spojenĂ­ i gumovĂˇnĂ­.

const Track := preload("res://scripts/track.gd")
const Train := preload("res://scripts/train.gd")
const Smoke := preload("res://scripts/smoke.gd")
const Cargo := preload("res://scripts/cargo.gd")
const Station := preload("res://scripts/station.gd")
const Toolbar := preload("res://scripts/toolbar.gd")
const Connections := preload("res://scripts/track_connections.gd")
const ConnectionHint := preload("res://scripts/connection_hint.gd")
const Erasing := preload("res://scripts/track_erasing.gd")
const ErasePreview := preload("res://scripts/erase_preview.gd")
const WorldStore := preload("res://scripts/world_store.gd")
const SaveJob := preload("res://scripts/world_save_job.gd")
const HistoryState := preload("res://scripts/history_state.gd")
const PersonLookAssign := preload("res://scripts/person_look_assign.gd")
const Repair := preload("res://scripts/track_repair.gd")
const RailNetwork := preload("res://scripts/rail_network.gd")
const Junction := preload("res://scripts/rail_junction.gd")
const BRANCH_BLEND := 110.0  # length over which a branch eases off the rail
const RailCrossings := preload("res://scripts/rail_crossings.gd")
const RailFeature := preload("res://scripts/rail_feature.gd")
const RailSignals := preload("res://scripts/rail_signals.gd")
const RailSignalArt := preload("res://scripts/rail_signal_art.gd")
const BatchCanvas := preload("res://scripts/batch_canvas.gd")
const FeatureKinds := preload("res://scripts/feature_kinds.gd")
const Pier := preload("res://scripts/pier.gd")
const BusStop := preload("res://scripts/bus_stop.gd")
const BusTerminal := preload("res://scripts/bus_terminal.gd")
const Warehouse := preload("res://scripts/warehouse.gd")
const WarehouseArt := preload("res://scripts/warehouse_art.gd")
const Lamp := preload("res://scripts/lamp.gd")
const LampStroke := preload("res://scripts/lamp_stroke.gd")
const Snowman := preload("res://scripts/snowman.gd")
## Objects that the Hand carries with Grid and Magnet in addition to houses.
const HAND_AID_KINDS := ["garden", "playground", "lamp", "snowman", "observatory"]
const Garden := preload("res://scripts/garden.gd")
const Observatory := preload("res://scripts/observatory.gd")
const ObservatoryVisit := preload("res://scripts/observatory_visit.gd")
const Playground := preload("res://scripts/playground.gd")
const ParkingLot := preload("res://scripts/parking_lot.gd")
const FuelStation := preload("res://scripts/fuel_station.gd")
const Depot := preload("res://scripts/depot.gd")
const RockCluster := preload("res://scripts/rock_cluster.gd")
const HouseRotation := preload("res://scripts/house_rotation.gd")
const BuildingAids := preload("res://scripts/building_aids.gd")
var _house_rotation: Node2D
var _selection_hint: Node2D
const Atmosphere := preload("res://scripts/atmosphere.gd")
const Weather := preload("res://scripts/weather.gd")
var _weather_effects: CanvasLayer
var _weather: String:
	get: return world_state.weather
	set(value): world_state.weather = value
const Soundscape := preload("res://scripts/soundscape.gd")
const AudioSettings := preload("res://scripts/audio_settings.gd")
const AudioSettingsPanel := preload("res://scripts/audio_settings_panel.gd")
const SkySettingsPanel := preload("res://scripts/sky_settings_panel.gd")
const WorldGenerator := preload("res://scripts/world_generator.gd")
const WorldPresets := preload("res://scripts/world_presets/world_presets.gd")
const ViewMode := preload("res://scripts/view3d/view_mode.gd")
const GraphicsSettings := preload("res://scripts/view3d/graphics_settings.gd")
const LanguageSettings := preload("res://scripts/language_settings.gd")
const SkyState := preload("res://scripts/astronomy/sky_state.gd")
const SkyMath := preload("res://scripts/astronomy/sky_math.gd")
const SkyTime := preload("res://scripts/astronomy/sky_time.gd")
const SunMoon := preload("res://scripts/astronomy/sun_moon.gd")
const DayLight := preload("res://scripts/astronomy/day_light.gd")
const CelestialCatalog := preload("res://scripts/astronomy/celestial_catalog.gd")
const RoadSidewalks := preload("res://scripts/road_sidewalks.gd")
const Updater := preload("res://scripts/updates/updater.gd")
var _updater: Node
const CrashReports := preload("res://scripts/diagnostics/crash_reports.gd")
var _crash_reports: Node
var _soundscape: Node
## Předvolby zvuku v user://audio.cfg (oddělené od světa) a rodičovský panel Zvuk.
var audio_settings_path := "user://audio.cfg"
## Device language preference in user://language.cfg (separate from the
## world, like audio.cfg). `language_choice` is a startup preset: empty
## means the saved choice (or automatic by device); tests pin "cs".
var language_settings_path := "user://language.cfg"
var language_choice := ""
var _language_choice := "auto"
var _language := "cs"
## Tests: a world file imported in place of the pending Android one (the real import path runs).
var android_import_source := ""
var _audio := AudioSettings.new()
var _audio_panel: CanvasLayer
## Pokročilý panel Obloha (☰ → Obloha, II-F); preference drží sky_state.
var _sky_panel: CanvasLayer
## Session-only simulation gate. UI, editing, camera and saving keep running.
## New autonomous simulation processors should observe this alongside vehicles.
var simulation_paused: bool:
	get: return world_state.paused
	set(value): world_state.paused = value
var _in_background := false
var _window_focused := true
var _application_platform := OS.get_name()
var _resume_pointers: Dictionary = {}
var automatic_updates_enabled := true
var diagnostic_experiment := false
const Landscape := preload("res://scripts/landscape.gd")
const Streams := preload("res://scripts/streams.gd")
const Walkways := preload("res://scripts/walkways.gd")
var _streams: Node2D
const Roads := preload("res://scripts/roads.gd")
var _roads: Node2D
const RoadCar := preload("res://scripts/road_car.gd")
const Boat := preload("res://scripts/boat.gd")
const BoatArt := preload("res://scripts/boat_art.gd")
const PondArt := preload("res://scripts/pond_art.gd")
const Infrastructure := preload("res://scripts/view3d/infrastructure.gd")
const BridgeProfile := preload("res://scripts/bridge_profile.gd")
const WalkCrossings := preload("res://scripts/walkway_crossings.gd")
const LakeNavigation := preload("res://scripts/lake_navigation.gd")
const StreamNetwork := preload("res://scripts/stream_network.gd")
const StreamTraffic := preload("res://scripts/stream_traffic.gd")
## How close to a stream centre line a sailboat may be put down (the water is 40 wide).
const STREAM_PLACE_REACH := 16.0
const Scenery := preload("res://scripts/view3d/scenery.gd")
const RoadTraffic := preload("res://scripts/road_traffic.gd")
const FreeDrive := preload("res://scripts/free_drive.gd")
const FreeDriveAudio := preload("res://scripts/free_drive_audio.gd")
## CLEARANCE edits can change forest trunks, but leave the built solids alone.
enum ObstacleEdit { NONE, CLEARANCE, GEOMETRY }
const StationHelpers := preload("res://scripts/station_helpers.gd")
const ServiceBayArt := preload("res://scripts/service_bay_art.gd")
const LiftWishes := preload("res://scripts/lift_wishes.gd")
const CarWash := preload("res://scripts/car_wash.gd")
const CarWash2D := preload("res://scripts/car_wash_2d.gd")
const LiftArt := preload("res://scripts/lift_art.gd")
const DriveTracks := preload("res://scripts/drive_tracks.gd")
const DriveTracks2D := preload("res://scripts/drive_tracks_2d.gd")
const DrivePiles := preload("res://scripts/drive_piles.gd")
const DrivePiles2D := preload("res://scripts/drive_piles_2d.gd")
const WorldScale := preload("res://scripts/world_scale.gd")
const FigureWalks := preload("res://scripts/figure_walks.gd")
const CarParking := preload("res://scripts/car_parking.gd")
const ProduceTakers := preload("res://scripts/produce_takers.gd")
const CrateWishes := preload("res://scripts/crate_wishes.gd")
const WaitingInvitations := preload("res://scripts/waiting_invitations.gd")
var _traffic: Node
## Free Drive session (Stage 1): one ordinary car driven directly by the
## child; see `scripts/free_drive.gd`. Transient, never saved.
var _free_drive: FreeDrive
var _lifts: LiftWishes
var _free_drive_audio: FreeDriveAudio
## Tyre tracks and pressed paths of the driven vehicle, and their picture on the map.
var _drive_tracks := DriveTracks.new()
var _drive_tracks_2d: DriveTracks2D
var _drive_piles := DrivePiles.new()
var _drive_piles_2d: DrivePiles2D
var _car_wash := CarWash.new()
var _car_wash_2d: CarWash2D
## The driven vehicle is under the roof of a filling station; and it was the wash, not the
## child, that moved the camera into its cab.
var _under_wash := false
var _wash_cab := false
var _free_chase_before := false
var _helpers: Node
var _invitations: Node
var _walks: Node
var _parking: Node
var _takers: Node
var _crate_wishes: Node
var _cars: Array[Node2D]:
	get: return world_state.road_cars
	set(value): world_state.road_cars = value
var _placing_car := false
var _pressed_car: Node2D
var _dragged_car: Node2D
var _car_drag_before: Dictionary = {}
var _car_drag_pose: Dictionary = {}
var _car_drag_offset := Vector2.ZERO
var _car_drag_stall := {}  # {lot, slot} while the carried car hovers over a free stall.
var _car_drag_parking := {}  # Stall the carried car came from, restored if the drop fails.
var _boats: Array[Node2D]:
	get: return world_state.boats
	set(value): world_state.boats = value
var _placing_boat := false
var _placing_pond := false
var _pressed_boat: Node2D
var _dragged_boat: Node2D
var _boat_drag_before: Dictionary = {}
var _boat_drag_offset := Vector2.ZERO
## Safe water per lake index, rebuilt only when the water itself changes.
var _boat_waters := {}
var _boat_water_revision := -1
## The stream graph and the boats' traffic on it; see stream_network() and stream_traffic().
var _stream_network: StreamNetwork = null
var _waterway_revisions := Vector2i(-1, -1)
var _stream_inputs: Array = []
var _stream_deck_inputs: Array = []
var _stream_decks_dirty := true
var _pier_inputs: Array = []
var _pier_geometry_revision := 0
var _stream_traffic: StreamTraffic = null
var _traffic_dirty := true
var _traffic_frame := -1
var _pier_routes := {}
var _pier_routes_revision := -1
var _pier_routes_water_revision := -1
var _road_drawing := false
var grid_step := 120.0 # World units; capture tools may compare other spacings.
## The grid aid fixed for the active stroke (0 off, 1 right angles, 2 with 45° diagonals); `_aid_stroke_grid` is its on/off view.
var _aid_stroke_grid_mode := 0
var _aid_stroke_grid: bool:
	get: return _aid_stroke_grid_mode > 0
	set(value): _aid_stroke_grid_mode = 1 if value else 0
var _aid_grid_cursor := Vector2.ZERO
## The same for a placed object, fixed when it is pressed.
var _aid_feature_grid_mode := 0
var _aid_feature_grid: bool:
	get: return _aid_feature_grid_mode > 0
	set(value): _aid_feature_grid_mode = 1 if value else 0
var _aid_feature_magnet := false
var _aid_hand_carry := false
var _aid_hand_moved := false
var _aid_press_world := Vector2.ZERO
## World point of the last feature preview solve; a release at this point commits that displayed pose.
var _aid_last_preview_point := Vector2.INF
var _aid_second_touch_index := -1
var _aid_second_touch_origin := Vector2.ZERO
var _aid_second_touch_valid := false
var _aid_base_rotation := 0.0
var _aid_magnet_lock: Dictionary = {}
var _aid_magnet_snap: Dictionary = {}
var _aid_raw_end := Vector2.ZERO
var _aid_raw_start := Vector2.ZERO
## The finger's own path of a road stroke on the grid, sampled every 8 px; a stroke that only rides a road is planned from it.
var _aid_raw_points := PackedVector2Array()
## Footpath from the entrance of the new house, garden or playground being placed; empty when none.
var _aid_entrance_walkway := PackedVector2Array()
var _transship_hint_active := false
var _road_points := PackedVector2Array()
var _roads_before: Array = []
var _forest_before: Array = []
var _signs_before: Array = []
var _traffic_lights_before: Array = []
var _signal_states_before: Dictionary = {}
var _road_last := Vector2.ZERO
var _road_overflow := false
var _road_start_end: Dictionary = {}
var _walkways: Node2D
var _walking_draw := false
var _walk_points := PackedVector2Array()
var _walk_last := Vector2.ZERO
var _walk_tied := Vector2.INF
var _walk_erase_changed := false
var _walk_anchor_clock := 0.0
## A tap on a road in the Chodník tool plans a crossing; dragging past this slop (world units) turns the gesture into an ordinary stroke.
var _walk_crossing_plan: Dictionary = {}
var _walk_tap_max_dist := 0.0
var _walks_before: Array = []
var _streaming := false
var _stream_points := PackedVector2Array()
var _streams_before: Array = []
var _lakes_before: Array = []
var _pools_before: Array = []
var _generate_pending := false
var _preset_pending := ""
## Ends the program once `_close_and_save` has saved; tests substitute it. Empty means SceneTree.quit().
var quit_game: Callable
## SceneTree.quit_on_go_back from before this world, given back when it leaves.
var _tree_quit_on_go_back := true
var _stream_last := Vector2.ZERO
var _stream_overflow := false
const Appearance := preload("res://scripts/appearance.gd")
const WorldUploader := preload("res://scripts/world_uploader.gd")
var _appearance: Node
var _season: String:
	get: return world_state.season
	set(value): world_state.season = value
var _season_auto: bool:
	get: return world_state.season_auto
	set(value): world_state.season_auto = value
var _season_auto_minutes: int:
	get: return world_state.season_auto_minutes
	set(value): world_state.season_auto_minutes = value
var _season_auto_remaining: float:
	get: return world_state.season_auto_remaining
	set(value): world_state.season_auto_remaining = value
## PC preview only: `--season-cycle-seconds=<N>` shortens one season to N
## seconds in this run. It never changes the saved interval choice.
var season_cycle_override_seconds := 0.0
var _landscape: Node2D
var _painting := false
var _terrain_before: Dictionary = {}
var _paint_last := Vector2.ZERO
var _features: Array[Node2D]:
	get: return world_state.features
	set(value): world_state.features = value
var _evening: bool:
	get: return world_state.evening
	set(value): world_state.evening = value
## Canonical light phase ("morning" / "day" / "evening" / "night");
## `_evening` above is its live lamp-state bool view.
var _day_phase: String:
	get: return world_state.day_phase
	set(value): world_state.day_phase = value
var _day_auto: bool:
	get: return world_state.day_auto
	set(value): world_state.day_auto = value
var _day_auto_minutes: int:
	get: return world_state.day_auto_minutes
	set(value): world_state.day_auto_minutes = value
var _day_progress: float:
	get: return world_state.day_progress
	set(value): world_state.day_progress = value
## II-C day-clock bookkeeping (session only; the saved state lives in
## WorldState): Sun/Moon sampling throttle (~4x/s), the events cache key,
## the previous Sun altitude (rise/fall) and the real-clock jump flag.
var _day_sample_timer := 0.0
var _day_events_key := ""
var _day_last_season := ""
## Last time-source identity applied through `_apply_sky_preference`
## (mode + custom datetime): a change resets the day-clock floor
## (review fix3 point 1), an unrelated preference does not.
var _sky_pref_source_key := ""
## 3D Sky Date bar preview (session only, unified for scrubbing
## and arrow hold-repeat): while the child drags, only the live JD
## shift (`SkyTime.live_preview_shift_days`) moves — authoritative
## mode/offset, disk state and `_ensure_day_events` stay untouched
## and the authoritative clock keeps running underneath. Commit
## (normal release / tap) or cancel (touch cancel, focus loss,
## external clock mutation) ends it through
## `set_sky_date_offset` / `cancel_sky_date_scrub`, so no stale
## preview state can survive either way.
var _sky_date_preview_active := false
var _sky_date_preview_base_date: Array = []
var _sky_date_preview_start_offset := 0
var _sky_date_preview_start_mode := ""
## Bumped whenever a preview ends (commit or cancel); the bar's
## armed gesture is invalidated through the same notification, so
## a stale finger can never commit a preview Main already ended.
var _sky_date_preview_generation := 0
var _sun_alt_prev := NAN
var _sun_rising_prev := true
var _day_refreshing := false
var _day_snap := false
var _day_last_real_unix := 0.0
## One unified discontinuity threshold (seconds) for the day clock: a
## real-clock leap beyond the expected step OR a resolved-JD jump past
## this counts as the same time jump (formerly 120 s in one place and
## 180 s in the other, so a 3-minute leap snapped the sampling but
## never reached the discs — review P2). The jump is stamped on the
## sample with a fresh `_day_jump_id` so the sky consumes it once.
const DAY_JUMP_THRESHOLD_SECONDS := 120.0
var _day_jump_id := 0
## Tab A7 follow-up: automatic phase/lamp changes take the light path
## (`_apply_light_change`) instead of the full `_apply_environment`
## (measured 132,9 ms hitch at the Evening->Night transition there).
## In 3D the 2D layers are deferred behind `_light_dirty_2d` and flushed
## with one full apply on the first 2D frame back. The counter lets
## tests/benchmarks prove a full automatic day in 3D applies zero times.
var full_environment_applies := 0
var _light_dirty_2d := false
var _was_3d := false
## Background prefetch of the day-after-next civil date's Sun events
## (pure static math, safe on a worker): at a one-day rollover both
## the new current date and its next neighbour are already computed,
## so the main thread never pays the ~30 ms computation inside a
## frame (measured 40-62 ms hitches on A7 at fast season tempo).
var _day_prefetch_task := 0
var _day_prefetch_key := ""
var _day_prefetch_holder: Dictionary = {}
## Last requested prefetch key+date: a changed request made while
## a worker task still runs is remembered here and started by
## `_pump_day_prefetch` as soon as the slot frees — completion is
## only ever probed non-blockingly, the main thread never waits
## for a running task just to queue the next one.
var _day_prefetch_desired_key := ""
var _day_prefetch_desired_date: Array = []
## Test seam: blocks taking a finished prefetch result (the task
## keeps its result), simulating a worker that has not delivered
## the needed day yet.
var _day_prefetch_hold := false
## Synchronous SunMoon.sun_events computations on the main thread
## (cache miss without a ready prefetch): jumps, and the rare
## not-ready neighbour at a one-day step — with a ready prefetch
## a one-day step after warm-up must never increment this.
var _day_events_sync_count := 0
## Review follow-up: last sampled JD (time-jump detection and local Sun
## direction), today's culmination altitude from the events (DayLight
## branch cross-fade), and the per-date Sun-events cache (prev/cur/next).
var _day_last_jd := NAN
var _day_transit_alt := NAN
var _day_events_cache: Dictionary = {}
## The child's Christmas choice; see `christmas_active` for what is shown.
var _christmas: bool:
	get: return world_state.christmas
	set(value): world_state.christmas = value
var _lamp_stroke: LampStroke
var _feature_preview: Node2D
var _feature_original: Node2D
var _feature_valid := false
var _depots: Array = []  # Engine sheds, rebuilt with every network refresh.
var _feature_resize_side := 0
var _feature_grab := Vector2.ZERO
var _bridge_anchor: Dictionary = {}
var _pending_feature: Node2D
## A tap of a sign tool, applied on release at the junction under the press.
var _pending_sign := false
var _pressed_depot: Node2D  # Engine shed under the finger: tap toggles its door, drag moves it.
var _pressed_fuel: FuelStation
var _wish_clock := 0.0
var _wish_zoom := 0.0
var _pressed_house: Node2D  # House with someone indoors: a tap lets them out, a drag moves the house.
var _pressed_snowman: RailFeature  # Christmas snowman under the finger: a tap leans it and rings the bells.
var _pressed_garden: Node2D  # Garden with a ripe carrot under the finger: a tap picks it, a drag moves the plot.
var _network: RefCounted
var _switches: Array[Node2D]:
	get: return world_state.switches
	set(value): world_state.switches = value
var _pending_switch: Node2D
var record_object_history := true
var multiple_stations_enabled := true
var _stations: Array[Station]:
	get: return world_state.stations
	set(value): world_state.stations = value
var _moving_station: Station
var _pressed_station: Station
var _loose_wagons: Array[Node2D]:
	get: return world_state.loose_wagons
	set(value): world_state.loose_wagons = value
var _wagon_drag: Node2D
var _placing_person := false
var _placement_preview: Node2D
var _placement_point := Vector2.ZERO
var _placement_refresh := 0.0
var _redo_stack: Array[Dictionary] = []
var _action_before: Dictionary = {}
## Stamped on the frame `_commit_object_action` pushes next: only an
## explicit manual toggle of this one switch carries its route change
## into Undo/Redo (see `_apply_history_state`).
var _action_toggle_switch = null
var _repair_start: Dictionary = {}

@export var persistence_enabled := true
var save_path := "user://world.json"
var _save_timer: Timer
var _checkpoint_timer: Timer
var _persistence_ready := false
## Test isolation: when false, no WorldUploader is created at startup
## (tests must never touch the real user:// upload files).
var uploader_enabled := true
## Test opt-in for the fresh-install "Teď" init: suite runs (launched
## via `--script res://tests/...`) never start in "Teď" implicitly, so
## fixtures stay deterministic; the fresh-install checks set this.
var _fresh_real_now_opt_in := false
## True when an accepted `--sky-time-mode=` / `--sky-datetime=` CLI override
## was present at startup: a fresh install then keeps the CLI value instead
## of auto-initializing "Teď". Tests may preset it like `_fresh_real_now_opt_in`.
var _sky_time_cli_override := false
## Automatic fresh-install "Teď" activation stays in memory only until the
## first world save (or any explicit sky preference change) flushes it, so an
## interrupted first launch leaves no `graphics.cfg` behind and can cleanly
## re-initialize "Teď" next launch.
var _pending_fresh_sky_save := false
## Tests set this false so fixtures never create an Updater (no network,
## no `user://upload.*` writes); real launches keep the update check.
var updater_enabled := true
## Counts `real_now_preview_info()` reads so tests can prove the closed
## environment menus do zero idle preview work (no sky sampling).
var _real_now_preview_calls := 0
var _save_blocked := false
var _last_saved_json := ""
var _last_save_error := OK
var _save_job := SaveJob.new()
var _save_job_path := ""
var _save_pending := false
var _autosave_delay := 2.0
var _autosave_min_interval := 10.0
var _last_autosave_msec := -1000000000
var _save_dirty := false
var _view_dirty := false
var _motion_dirty := false

const MIN_POINT_DIST := 14.0     # px mezi body pĹ™i kreslenĂ­
const MIN_TRACK_LENGTH := 160.0  # kratĹˇĂ­ ÄŤmĂˇrnutĂ­ se zahodĂ­
const TAP_RADIUS := 60.0         # jak blĂ­zko vozu musĂ­ ĹĄuknutĂ­ bĂ˝t
const MOUSE_POINTER := -2
const WHEEL_STEP := 80.0
const MIN_ZOOM := 0.4
const PRESET_MIN_ZOOM := 0.55
const MAX_ZOOM := 2.5
const WHEEL_ZOOM_FACTOR := 1.12
const MIN_PINCH_SPAN := 20.0
const HOLD_TIME := 0.45
const TAP_SLOP := 24.0
## Seconds a figure plays before it wishes to go home.
const PLAY_WISH_SECONDS := 30.0
const LOAD_RADIUS := 44.0
const TRAIN_SNAP_RADIUS := 48.0
const MAX_TRAINS_PER_TRACK := 3
const MAX_TRAINS := 5
## A lake is small; more boats than this would only clutter it.
const MAX_BOATS := 8
const STATION_SNAP_RADIUS := 180.0
const ENDPOINT_SNAP_RADIUS := 40.0
const MIN_CONNECTION_LENGTH := 24.0
const ERASE_PICK_RADIUS := 30.0

const TRAIN_COLORS := [
	Color("e4572e"),  # ÄŤervenĂˇ
	Color("2e86ab"),  # modrĂˇ
	Color("f2a541"),  # ĹľlutĂˇ
	Color("3bb273"),  # zelenĂˇ
	Color("8e5ea2"),  # fialovĂˇ
]

var _tracks: Array[Track]:
	get: return world_state.tracks
	set(value): world_state.tracks = value
var _train_signals: Array:
	get: return world_state.train_signals
	set(value): world_state.train_signals = value
## Railway signal records/sections/aspects (rail_signals.gd), stepped
## from _process at ~10x/s; trains read its cached decisions.
var _rail_signals
var _rail_signal_overlay: Node2D
var _rail_signal_revision_seen := -1
var _placing_signal := false
var _signal_preview: Dictionary = {}
var _pending_signal: Dictionary = {}
var _pending_signal_erase := false
var _trains: Array[Train]:
	get: return world_state.trains
	set(value): world_state.trains = value
var _history: Array[Dictionary] = []
var _snap_start: Dictionary = {}
var _snap_end: Dictionary = {}
var _branching := false  # Stroke started on a rail's middle: it becomes a branch.
var _snap_mid: Dictionary = {}  # Plain stroke ending on another path's middle: becomes a switch.
var _hover_endpoint: Dictionary = {}
var _edit_trains: Array[Train] = []
var _draw_travel := 0.0
var _last_draw_pointer := Vector2.ZERO
var _drawing: Track = null
var _drawing_index := -1
var _erasing := false
var _erase_track: Track
var _erase_span: Dictionary = {}
var _erase_blocked := false
var _erase_last_pointer := Vector2.ZERO
var _erase_runs: Array = []
var _erase_run: Array = []
var _color_i: int:
	get: return world_state.color_index
	set(value): world_state.color_index = value
## Next seed for a new person look. Saved with the world and restored with undo;
## undo can therefore reuse the look of a figure that was undone. Animals do not use it.
var look_counter: int:
	get: return world_state.look_counter
	set(value): world_state.look_counter = value
var _touches: Dictionary = {}    # index prstu -> pozice v obrazovce
var _touch_panning := false     # trvĂˇ aĹľ do zvednutĂ­ vĹˇech prstĹŻ
var _gesture_anchor := Vector2.ZERO
var _gesture_zoom := 1.0
var _gesture_span := 0.0
var _mouse_pan_buttons := 0
var _active_index := -1
var _press_origin := Vector2.ZERO
## The camera followed a vehicle when this press began.
var _press_followed := false
var _pressed_train: Train
var _dragged_train: Train
var _train_drag_before: Dictionary = {}
var _train_drag_offset := Vector2.ZERO
var _train_drag_valid := false
var _train_drag_processing := false
var _train_drag_z := 5
var _train_drag_poses: Array = []
var _train_drag_plan: Dictionary = {}
var _train_grab_is_loco := false
var _pressed_train_direction := 0.0
var _press_time := 0.0
var _hold_done := false
var _tool := Toolbar.Action.HAND
var _ui_action := Toolbar.Action.NONE
var _ui_press_msec := 0
## A drag that began on an open menu with sections scrolls it; the touch is then no tap.
var _ui_scrolling := false
var _ui_scroll_last := Vector2.ZERO
## Parents' actions (updates, error reports, uploads) need this long a press.
var parent_gate_msec := 1500
var _uploader: WorldUploader
var _zoom_interacting := false
var _music_interacting := false
## Hand mode: a finger on empty ground moves the view instead of building.
var _hand_panning := false
## Following is an explicit contextual action; cinema chooses its own targets.
var _follow: Node2D
var _vehicle_controls: Node2D
var _follow_press := false
var _follow_action := ""
var _cinema := false
var _cinema_clock := 0.0
var _cinema_point := Vector2.ZERO
var _hand_last := Vector2.ZERO
var _placing_train := false
var _station_preview: Station
var _station_preview_valid := false
var _station_on_ramp := false
var _station_drag_offset := Vector2.ZERO
var _cargo: Array[Cargo]:
	get: return world_state.cargo
	set(value): world_state.cargo = value
var _dragged_cargo: Cargo
var _drag_offset := Vector2.ZERO
var _drag_parent: Node2D
var _drag_local_pos := Vector2.ZERO
## The boat seat a dragged passenger left, or -1; a cancelled drag returns it there.
var _drag_seat := -1
var _drag_source_train: Train
var _drag_source_bus: Node2D

var _camera: Camera2D
var _track_layer: Node2D
var _crossings: Node2D
var _snap_hints: Node2D
var _bay_glow: Node2D
var _bay_glow_revision := 0
var _preview_layer: CanvasLayer
var _hint_clock := 0.0
var _train_layer: Node2D
var _cargo_layer: Node2D
var _station: Station
var _toolbar: Toolbar
var _erase_overlay: ErasePreview
var _smoke: Smoke

var _pop := AudioSettings.sfx_player()
var _bell := AudioSettings.sfx_player()
var _clack := AudioSettings.sfx_player()


# --- Start, ukládání a snímek -------------------------------------------------

## Android Back is only ever a notification while the game runs: `_go_back`
## alone decides what it does, and it never leaves the game.
func _enter_tree() -> void:
	_tree_quit_on_go_back = get_tree().quit_on_go_back
	get_tree().quit_on_go_back = false


func _ready() -> void:
	var vehicle_atlas := preload("res://scripts/vehicle_atlas.gd").new()
	set_meta("vehicle_atlas", vehicle_atlas)
	add_child(vehicle_atlas)
	_network = RailNetwork.new()
	_network.world = self
	_rail_signals = RailSignals.new(self)
	_camera = Camera2D.new()
	_camera.anchor_mode = Camera2D.ANCHOR_MODE_FIXED_TOP_LEFT
	_camera.limit_enabled = false
	add_child(_camera)
	_camera.force_update_scroll()

	_landscape = Landscape.new()
	_landscape.world = self
	_landscape.model = world_state
	_landscape.z_index = -5
	add_child(_landscape)
	_drive_tracks.world = self
	world_state.drive_tracks = _drive_tracks
	_drive_tracks_2d = DriveTracks2D.new()
	_drive_tracks_2d.tracks = _drive_tracks
	_drive_tracks_2d.z_index = -5
	add_child(_drive_tracks_2d)
	_drive_piles.world = self
	world_state.drive_piles = _drive_piles
	_drive_piles_2d = DrivePiles2D.new()
	_drive_piles_2d.piles = _drive_piles
	_drive_piles_2d.z_index = -4
	add_child(_drive_piles_2d)
	_car_wash.world = self
	_car_wash_2d = CarWash2D.new()
	_car_wash_2d.world = self
	_car_wash_2d.z_index = 2
	add_child(_car_wash_2d)
	_streams = Streams.new()
	_streams.world = self
	_streams.model = world_state
	_streams.z_index = -3
	add_child(_streams)
	_walkways = Walkways.new()
	_walkways.world = self
	_walkways.model = world_state
	_walkways.z_index = -2
	add_child(_walkways)
	_roads = Roads.new()
	_roads.world = self
	_roads.model = world_state
	_roads.z_index = -1
	add_child(_roads)
	# Railway signals draw above the tracks and below the trains on
	# their own overlay: an aspect change redraws only this, never the
	# world (the arm animation redraws it for 0.4 s while it moves).
	_rail_signal_overlay = Node2D.new()
	_rail_signal_overlay.z_as_relative = false
	_rail_signal_overlay.z_index = 4
	_rail_signal_overlay.draw.connect(_draw_rail_signals)
	add_child(_rail_signal_overlay)
	# The Free Drive bay glows on the road, under every building and vehicle.
	_bay_glow = Node2D.new()
	_bay_glow.draw.connect(_draw_bay_glow)
	add_child(_bay_glow)
	assert(_landscape.model == world_state and _streams.model == world_state and _walkways.model == world_state and _roads.model == world_state)
	_traffic = RoadTraffic.new()
	_traffic.world = self
	add_child(_traffic)
	_free_drive = FreeDrive.new()
	_free_drive.world = self
	_free_drive.tracks = _drive_tracks
	_free_drive.piles = _drive_piles
	_lifts = LiftWishes.new()
	_lifts.world = self
	_lifts.rng.randomize()
	_free_drive_audio = FreeDriveAudio.new()
	add_child(_free_drive_audio)
	_helpers = StationHelpers.new()
	_helpers.world = self
	add_child(_helpers)
	_takers = ProduceTakers.new()
	_takers.world = self
	add_child(_takers)
	_crate_wishes = CrateWishes.new()
	_crate_wishes.world = self
	add_child(_crate_wishes)
	_parking = CarParking.new()
	_parking.world = self
	add_child(_parking)
	_walks = FigureWalks.new()
	_walks.world = self
	add_child(_walks)
	_invitations = WaitingInvitations.new()
	_invitations.world = self
	add_child(_invitations)
	_soundscape = Soundscape.new()
	add_child(_soundscape)
	_soundscape.set_season(_season)
	_appearance = Appearance.new()
	add_child(_appearance)
	draw.connect(_landscape.queue_redraw)
	_track_layer = Node2D.new()
	add_child(_track_layer)
	# Plain crossings sit just above the tracks and below trains.
	_crossings = RailCrossings.new()
	_crossings.world = self
	_crossings.z_index = 1
	_track_layer.add_child(_crossings)
	# Building previews and hints sit above the evening veil (Atmosphere,
	# layer 15), so they never darken; follow_viewport keeps their world
	# coordinates, and the default visibility layer culls them in 3D.
	_preview_layer = CanvasLayer.new()
	_preview_layer.layer = 18
	_preview_layer.follow_viewport_enabled = true
	add_child(_preview_layer)
	# While drawing, free ends and joinable rails pulse above everything else.
	_snap_hints = Node2D.new()
	_snap_hints.z_index = 12
	_snap_hints.draw.connect(_draw_snap_hints)
	_preview_layer.add_child(_snap_hints)
	_house_rotation = HouseRotation.new()
	_house_rotation.world = self
	# Editing controls remain legible above evening and night overlays.
	var house_controls := CanvasLayer.new()
	house_controls.layer = 19
	add_child(house_controls)
	house_controls.add_child(_house_rotation)
	_vehicle_controls = preload("res://scripts/vehicle_controls.gd").new()
	_vehicle_controls.world = self
	house_controls.add_child(_vehicle_controls)
	_selection_hint = preload("res://scripts/selection_hint.gd").new()
	_selection_hint.world = self
	house_controls.add_child(_selection_hint)
	_erase_overlay = ErasePreview.new()
	_erase_overlay.z_index = 12
	_erase_overlay.visible = false
	_preview_layer.add_child(_erase_overlay)
	_train_layer = Node2D.new()
	add_child(_train_layer)
	_cargo_layer = Node2D.new()
	_cargo_layer.z_index = 6
	add_child(_cargo_layer)
	_smoke = Smoke.new()
	_smoke.world = self
	add_child(_smoke)
	_placement_preview = preload("res://scripts/placement_preview.gd").new()
	_placement_preview.world = self
	_preview_layer.add_child(_placement_preview)

	_pop.stream = preload("res://sounds/pop.wav")
	_pop.volume_db = -6.0
	add_child(_pop)
	_bell.stream = preload("res://sounds/bell.wav")
	_bell.volume_db = -8.0
	add_child(_bell)
	_clack.stream = preload("res://sounds/pop.wav")
	_clack.volume_db = -12.0
	_clack.pitch_scale = 0.65
	add_child(_clack)
	_apply_initial_language()
	_toolbar = Toolbar.new()
	add_child(_toolbar)
	_toolbar.aids_changed.connect(_on_aids_changed)
	_toolbar.connect_action_visibility(Toolbar.Action.GRID_AID, queue_redraw)
	_toolbar.tool_selected.connect(_select_tool)
	_toolbar.undo_requested.connect(_undo_last_track)
	_toolbar.return_requested.connect(_return_to_railway)
	_toolbar.redo_requested.connect(_redo_last_action)
	_toolbar.christmas_requested.connect(_toggle_christmas)
	_toolbar.season_requested.connect(_set_season)
	_toolbar.season_auto_requested.connect(_set_season_auto)
	_toolbar.season_auto_minutes_requested.connect(_set_season_auto_minutes)
	_toolbar.weather_requested.connect(_set_weather)
	# II-F: one phase signal for the simple day row (a tap always sets the
	# phase by hand and leaves automatic mode); Automaticky toggles II-C.
	_toolbar.day_phase_requested.connect(_set_day_phase)
	_toolbar.day_auto_requested.connect(func(enabled: bool): set_day_auto(enabled))
	_toolbar.sky_settings_requested.connect(_open_sky_settings)
	_toolbar.appearance_requested.connect(_set_appearance)
	_toolbar.language_requested.connect(set_language)
	_toolbar.set_language_choice(_language_choice)
	_toolbar.music_requested.connect(_set_music)
	_toolbar.battery_saver_requested.connect(set_battery_saver)
	_toolbar.shadows_3d_requested.connect(set_shadows_3d)
	_toolbar.performance_info_requested.connect(set_performance_info)
	_toolbar.sky_mode_requested.connect(_set_sky_astronomical)
	_toolbar.real_now_requested.connect(func(): activate_real_now())
	_toolbar.set_real_now_provider(Callable(self, "real_now_preview_info"))
	if persistence_enabled and uploader_enabled:
		_uploader = WorldUploader.new()
		add_child(_uploader)
	_toolbar.upload_requested.connect(_set_upload)
	_toolbar.set_upload(_uploader != null and _uploader.enabled)
	if persistence_enabled: shadows_3d = GraphicsSettings.load_shadows(graphics_settings_path)
	_toolbar.set_shadows_3d(shadows_3d)
	if persistence_enabled: set_performance_info(GraphicsSettings.load_performance_info(graphics_settings_path), false)
	if persistence_enabled: chase_camera = GraphicsSettings.load_chase(graphics_settings_path)
	if persistence_enabled:
		sky_state.from_dict(GraphicsSettings.load_sky(graphics_settings_path))
	_sky_time_cli_override = _sky_time_cli_override or _has_sky_time_cli_override(OS.get_cmdline_user_args())
	sky_state.apply_cli_arguments(OS.get_cmdline_user_args())
	_toolbar.set_sky_astronomical(sky_astronomical)
	if persistence_enabled:
		var aids := GraphicsSettings.load_building_aids(graphics_settings_path)
		_toolbar.grid_mode = aids.grid
		_toolbar.magnet_enabled = aids.magnet
		_toolbar.sidewalk_mode = aids.sidewalk
		_toolbar.set_tool(_tool)
	if persistence_enabled:
		var free_drive_prefs := GraphicsSettings.load_free_drive(graphics_settings_path)
		free_drive_steering_mode = str(free_drive_prefs.steering_mode)
		free_drive_tilt_sensitivity = float(free_drive_prefs.tilt_sensitivity)
		_free_drive.assist_enabled = bool(free_drive_prefs.assist_enabled)
	_toolbar.view_requested.connect(set_view_mode)
	_toolbar.bind_music(_soundscape)
	_toolbar.music_controls().enabled_requested.connect(_set_music)
	_toolbar.music_controls().volume_requested.connect(_set_music_volume)
	_toolbar.music_controls().next_requested.connect(_soundscape.next_track)
	_toolbar.audio_settings_requested.connect(_open_audio_settings)
	_audio_panel = AudioSettingsPanel.new()
	add_child(_audio_panel)
	_audio_panel.enabled_requested.connect(_set_music)
	_audio_panel.shown.connect(func(): _reset_pointer_state(true))
	_audio_panel.music_volume_requested.connect(_set_music_volume)
	_audio_panel.sfx_volume_requested.connect(_set_sfx_volume)
	_audio_panel.playlist_requested.connect(_set_audio_playlist)
	_audio_panel.drive_sounds_requested.connect(_set_drive_sounds)
	_audio_panel.ambient_sounds_requested.connect(_set_ambient_sounds)
	_audio_panel.gesture_ended.connect(_flush_audio)
	_audio_panel.closed.connect(_flush_audio)
	_sky_panel = SkySettingsPanel.new()
	add_child(_sky_panel)
	_sky_panel.preference_changed.connect(_apply_sky_preference)
	_sky_panel.closed.connect(_on_sky_panel_closed)
	_apply_audio_settings()
	_appearance.changed.connect(_apply_appearance)
	_toolbar.reset_requested.connect(_request_world_reset)
	_toolbar.generate_requested.connect(func(): _request_world_reset(true))
	_toolbar.preset_requested.connect(func(kind): _request_world_reset(true, kind))
	_toolbar.reset_confirmed.connect(_replace_world)
	_toolbar.zoom_requested.connect(_zoom_from_control)
	_toolbar.zoom_reset_requested.connect(func(): _zoom_from_control(1.0))
	_toolbar.cinema_requested.connect(_start_cinema)
	_toolbar.pause_requested.connect(func(): set_simulation_paused(not simulation_paused))
	var atmosphere := Atmosphere.new()
	_weather_effects = Weather.new()
	_weather_effects.world = self
	add_child(_weather_effects)
	atmosphere.world = self
	add_child(atmosphere)

	get_viewport().size_changed.connect(queue_redraw)
	_crash_reports = CrashReports.new()
	_crash_reports.world = self
	add_child(_crash_reports)
	_toolbar.diagnostics_requested.connect(_crash_reports.show_settings)
	_start_persistence()
	if updater_enabled:
		_updater = Updater.new()
		_updater.world = self
		add_child(_updater)
		_toolbar.update_requested.connect(_updater.show_updates)
		_updater.available_changed.connect(_toolbar.set_update_available)
	season_cycle_override_seconds = parse_season_cycle_override(OS.get_cmdline_user_args())
	if season_cycle_override_seconds > 0.0:
		# A preview run starts each season from the shortened interval; the
		# saved minutes and the saved on/off choice stay untouched.
		_season_auto_remaining = season_cycle_override_seconds
	_apply_day_cli(OS.get_cmdline_user_args())
	_apply_environment()
	_sync_screen_awake()
	observatory_visit = ObservatoryVisit.new(self)
	add_child(observatory_visit)


## True when the command line carried an ACCEPTED sky override
## (`--sky-time-mode=<known mode>` or a parseable `--sky-datetime=`), the
## same values `SkyState.apply_cli_arguments` accepts. An explicit CLI sky
## choice always wins over automatic fresh-install "Teď" initialization.
static func _has_sky_time_cli_override(arguments: PackedStringArray) -> bool:
	for argument in arguments:
		if argument.begins_with("--sky-time-mode="):
			if argument.trim_prefix("--sky-time-mode=").strip_edges() in ["game", "real", "custom", "real_date_game_time"]:
				return true
		elif argument.begins_with("--sky-datetime="):
			if not SkyState.parse_sky_datetime(argument.trim_prefix("--sky-datetime=")).is_empty():
				return true
	return false


## Persists the current sky preference now. The pending fresh-install
## deferral clears ONLY on a successful write, so a failed save keeps
## the flag set and the flush retries on the next save/change.
func _save_sky_preference() -> void:
	if persistence_enabled and GraphicsSettings.save_sky(graphics_settings_path, sky_state.to_dict()) == OK:
		_pending_fresh_sky_save = false


## Flushes a deferred fresh-install sky save once a world exists on disk
## (or the player explicitly changes the sky preference).
func _flush_pending_fresh_sky_save() -> void:
	if _pending_fresh_sky_save:
		_save_sky_preference()


func _start_persistence() -> void:
	if not persistence_enabled:
		return
	# Local preferences come first: a world imported from outside must not become their source.
	_load_audio_settings()
	_import_android_world()
	var saved := WorldStore.load_world(save_path)
	var repaired_roads := false
	if saved.status == "loaded":
		WorldStore.restore(self, saved.data)
		var restored := WorldStore.capture(self)
		repaired_roads = restored.roads != saved.data.roads
		if not saved.recovered and not repaired_roads:
			_last_saved_json = WorldStore.encode(restored)
	elif saved.status != "missing":
		_save_blocked = true
		_toolbar.set_save_notice_key("Uložené kolejiště se nepodařilo načíst.\nPůvodní svět zůstává zachovaný, nové změny se zatím neukládají.")
		push_warning("Uložené kolejiště nelze načíst (%s). Soubory zůstávají zachované: %s" % [saved.status, save_path])
	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = _autosave_delay
	_save_timer.timeout.connect(_scheduled_autosave)
	add_child(_save_timer)
	_checkpoint_timer = Timer.new()
	_checkpoint_timer.wait_time = 30.0
	_checkpoint_timer.timeout.connect(_checkpoint_world)
	add_child(_checkpoint_timer)
	_checkpoint_timer.start()
	get_tree().auto_accept_quit = false
	get_window().close_requested.connect(_close_and_save)
	_persistence_ready = true
	# Fresh "Teď" start: NO world was loaded (the exact load result
	# above: primary world.json, world.json.bak recovery, or the
	# imported world) AND (no sky_time_mode stored yet, or the stored
	# preference is already "real" — a first launch interrupted
	# between the preference flush and the world write). Any loaded
	# world always wins (an upgraded install with a saved world but
	# no [sky] key stays on the safe "game" fallback), as does any
	# other stored preference ("game", "custom",
	# "real_date_game_time"). No CLI day/season override either:
	# start in "Teď" — today's real season, date and time.
	# activate_real_now(false) switches the source to "real" in
	# memory; the preference flushes BEFORE the first world write.
	var has_sky_mode: bool = GraphicsSettings.has_sky_time_mode(graphics_settings_path)
	var world_loaded: bool = saved.status == "loaded"
	var genuine_fresh: bool = not world_loaded and (not has_sky_mode or sky_state.time_mode == "real")
	if genuine_fresh and not _save_blocked and not _sky_time_cli_override \
			and not _has_day_season_cli_override(OS.get_cmdline_user_args()) \
			and (not _is_test_script_run() or _fresh_real_now_opt_in):
		# In-memory only until the pre-save flush: an interrupted first
		# launch re-initializes "Teď" cleanly on the next launch.
		_pending_fresh_sky_save = true
		activate_real_now(false)
	if saved.get("recovered", false) or repaired_roads:
		_request_save()


func _import_android_world(source := "") -> void:
	# Only the explicit adb migration writes this app-owned external file.
	if FileAccess.file_exists(save_path): return
	if source.is_empty(): source = android_import_source
	if source.is_empty():
		if not Engine.has_singleton("VlackyUpdates"): return
		source = Engine.get_singleton("VlackyUpdates").pending_world_path()
	if source.is_empty() or not FileAccess.file_exists(source): return
	var imported := WorldStore.load_world(source)
	if imported.status == "loaded" and WorldStore.save_world(save_path, imported.data) == OK:
		DirAccess.rename_absolute(source, source + ".imported")
	else:
		_save_blocked = true
		_toolbar.set_save_notice_key("Import kolejiště se nezdařil.\nZáloha zůstává zachovaná; nový svět se zatím neukládá.")
		push_warning("Import kolejiště se nezdařil; záloha zůstává zachovaná.")


func _request_save(edit := true) -> void:
	if not persistence_enabled or not _persistence_ready or _save_blocked: return
	if edit:
		_save_dirty = true
		_schedule_save()
	else:
		_view_dirty = true


func _autosave_remaining() -> float:
	return maxf(0, _autosave_min_interval - (Time.get_ticks_msec() - _last_autosave_msec) / 1000.0)


func _schedule_save() -> void:
	if persistence_enabled and _persistence_ready and not _save_blocked and _save_dirty:
		_save_timer.start(maxf(_autosave_delay, _autosave_remaining()))


func _scheduled_autosave() -> void:
	if not _save_dirty or _save_status() != OK: return
	var remaining := _autosave_remaining()
	if remaining > 0:
		_save_timer.start(remaining)
		return
	_autosave_world()


func _checkpoint_world() -> void:
	if _save_status() != OK or _autosave_remaining() > 0: return
	if _save_dirty or _view_dirty or _motion_dirty: _autosave_world()


func _save_status() -> Error:
	if not persistence_enabled or not _persistence_ready:
		return ERR_UNAVAILABLE
	if _save_blocked:
		return ERR_FILE_CORRUPT
	if is_editing():
		return ERR_BUSY
	return OK


## Why saving can never succeed in this run, or "" when a retry may succeed.
## "" also covers persistence being off or not ready yet, so callers keep
## their normal save-failure handling there. "unreadable" is the startup
## protection in _save_blocked (an unreadable world or a failed import);
## anything that changed on disk while running (a newer format in the
## primary or backup, a primary invalidated with no usable backup) comes
## from the same precedence WorldStore applies when loading and saving.
func save_blocked_reason() -> String:
	if not persistence_enabled or not _persistence_ready:
		return ""
	if _save_blocked:
		return "unreadable"
	return WorldStore.blocked_save_reason(save_path)


## The child is in the middle of an edit: a finger or the mouse holds a stroke,
## a drag or a preview that is not committed yet. Saving waits, and figures and
## harvest takers do not start anything that would rewrite the undo history.
func is_editing() -> bool:
	return _active_index != -1 or _drawing != null or _erasing or _streaming or _walking_draw or _road_drawing or _dragged_cargo != null or _station_preview != null or _wagon_drag != null or _feature_preview != null


## A narrower check for road traffic: a pointer/touch press is active (`_active_index`),
## the view is being panned (`_touch_panning` / `_mouse_pan_buttons`), or the reset
## confirmation is open (`_toolbar.reset_pending`). Kept separate from `is_editing()`.
func is_pointer_busy() -> bool:
	return _active_index != -1 or _touch_panning or _mouse_pan_buttons != 0 or _toolbar.reset_pending


func _autosave_world() -> void:
	if _save_status() != OK: return
	if _save_job.active():
		_save_pending = true
		return
	# Crash-safe first save: a pending fresh "Teď" preference reaches
	# graphics.cfg BEFORE the world write starts, so an interruption
	# between the two files still re-initializes cleanly next launch.
	_flush_pending_fresh_sky_save()
	_save_job_path = save_path
	var error := _save_job.start(save_path, WorldStore.capture(self, false), _last_saved_json, _landscape.cells.duplicate())
	if error == OK:
		_save_dirty = false
		_view_dirty = false
		_motion_dirty = false
		_last_autosave_msec = Time.get_ticks_msec()
		if _save_timer != null: _save_timer.stop()
	else: _save_completed({"error": error, "encoded": ""})


func _poll_save_job() -> void:
	var result := _save_job.finish()
	if result.is_empty(): return
	if _save_job_path == save_path: _save_completed(result)
	if _save_pending:
		_save_pending = false
		_autosave_world()


## Waits for an in-flight autosave worker and applies its completion, so
## no writer can still touch save_path afterwards; the pending intent is
## covered by the caller saving the newest state itself (_save_world) or
## by there being nothing left to save. The updater uses this before its
## blocked-save decision, which would otherwise skip the join entirely.
func finish_save_job() -> void:
	if _save_job.active():
		var finished := _save_job.finish(true)
		if _save_job_path == save_path: _save_completed(finished)
	_save_pending = false


## Pause, close and installer must wait for older writes, then durably save
## the latest complete state. A worker can never overwrite this newer snapshot.
func _save_world() -> Error:
	var status := _save_status()
	if status != OK: return status
	finish_save_job()
	# Crash-safe first save: flush a pending fresh "Teď" preference
	# BEFORE the world write (see _autosave_world).
	_flush_pending_fresh_sky_save()
	var result := WorldStore.save_snapshot(save_path, WorldStore.capture(self), _last_saved_json)
	_save_completed(result)
	if result.error == OK:
		_save_dirty = false
		_view_dirty = false
		_motion_dirty = false
		_last_autosave_msec = Time.get_ticks_msec()
		if _save_timer != null: _save_timer.stop()
	return result.error


func _save_completed(result: Dictionary) -> void:
	var error: Error = result.error
	if error != OK: _save_dirty = true
	if error == OK:
		_last_saved_json = result.encoded
		_toolbar.set_save_notice_key("")
		# Retry a deferred fresh-install flush the pre-write attempt
		# could not complete (the flag stays set until a write succeeds).
		_flush_pending_fresh_sky_save()
	else:
		_toolbar.set_save_notice_key("Kolejiště se teď nepodařilo uložit.\nNové změny zatím nejsou uložené.")
		if error != _last_save_error:
			push_warning("Kolejiště se nepodařilo uložit: %s (%s)" % [save_path, error_string(error)])
	_last_save_error = error


func _exit_tree() -> void:
	get_tree().quit_on_go_back = _tree_quit_on_go_back
	DisplayServer.screen_set_keep_on(false)
	# The worker owns only plain data; join it before releasing the script.
	if _save_job.active(): _save_job.finish(true)
	# Same for the Sun-events prefetch worker (a crash at quit was
	# observed with it still running); its result is plain data.
	_retire_day_prefetch()


## The way out of the game for the window's close button. Waits for a running autosave and writes the newest state
## before quitting; a later PAUSED notification only writes the same state again.
func _close_and_save() -> void:
	_cancel_interaction()
	_save_world()
	_flush_audio()
	if quit_game.is_valid(): quit_game.call()
	else: get_tree().quit()


func set_simulation_paused(value: bool) -> void:
	simulation_paused = value
	if value and _free_drive != null: _free_drive.clear_inputs()
	if value and _free_drive_audio != null: _free_drive_audio.silence()
	# Review P1.2: the day clock freezes with the simulation in every
	# source (the `real` source included) — SkyTime resolves the frozen
	# JD and `_refresh_day_light` does not sample while paused.
	sky_state.time.clock_paused = value
	for item in _cargo: item.sync_pause()
	if _toolbar != null: _toolbar.set_simulation_paused(value)
	if _soundscape != null: _soundscape.set_paused(value)
	_sync_screen_awake()
	# Suspends the driving HUD's tilt sampling in the same call stack,
	# before its next frame can step stale steering (Stage B review).
	if view_mode != null and is_instance_valid(view_mode): view_mode._sync_free_drive_hud()


func _sync_screen_awake() -> void:
	# Let the OS use its normal timeout while paused or outside the game.
	# This only controls sleep inhibition, never the display brightness.
	DisplayServer.screen_set_keep_on(not simulation_paused and not _in_background)


func _process(delta: float) -> void:
	# Season countdown follows active simulation time; one frame never counts
	# more than a tenth of a second, so waking up cannot skip a season.
	advance_season_cycle(minf(delta, 0.1))
	# II-C day clock: same cap; Sun/Moon sampling at most ~4x/s.
	_advance_day_clock(minf(delta, 0.1), false)
	_day_sample_timer += delta
	if _day_sample_timer >= 0.25 or _day_snap:
		_day_sample_timer = 0.0
		var snap := _day_snap
		# `_refresh_day_light` consumes `_day_snap` into the sample's
		# time-jump stamp; clear it only after the call so the jump
		# reaches the sample (and the discs) exactly once.
		if _refresh_day_light() or snap:
			_apply_light_change()
		_day_snap = false
	# Back on the 2D map after light changes deferred in 3D: one full
	# apply (outside the automatic transition frame itself).
	var now_3d := in_3d()
	if _was_3d and not now_3d and _light_dirty_2d:
		_apply_environment()
	_was_3d = now_3d
	_wish_clock += delta
	# A figure that plays for a while starts to wish for its home.
	if not simulation_paused:
		for item in _cargo:
			if not item.visible: continue
			if not item.play_slot.is_empty() or _in_yard(item): item.play_time += delta
	# Zooming out enlarges the bubbles at once; everything else can wait a moment.
	if _wish_clock >= 0.4 or not is_equal_approx(_wish_zoom, _camera.zoom.x):
		_wish_clock = 0.0
		_refresh_wishes()
	if _save_job.active(): _poll_save_job()
	# The pointer can stand still while a train departs or frees a wagon.
	# Refresh only during placement, at a modest UI rate, not every world frame.
	if (_placing_train or _placing_person or _dragged_train != null) and not simulation_paused:
		_placement_refresh += delta
		if _placement_refresh >= 0.1:
			if _dragged_train != null: _update_train_drag(_placement_point)
			else: _update_placement_preview(_placement_point)
	_drive_tracks.step(0.0 if simulation_paused else minf(delta, 0.1), _season, world_state.generation, is_editing())
	_drive_piles.step(0.0 if simulation_paused else minf(delta, 0.1), _season, world_state.generation, _free_drive.car if _free_drive != null and _free_drive.active else null, is_editing())
	# The toy car drives beside the AI traffic (which skips it while detached);
	# a held finger is a busy pointer, so this never waits for traffic's loop.
	if _free_drive != null and _free_drive.active:
		if not simulation_paused:
			_free_drive.step(minf(delta, 0.05))
			_lifts.step(minf(delta, 0.1))
		else: _free_drive.refresh_service() # Building goes on while paused.
	if not simulation_paused:
		_car_wash.step(minf(delta, 0.1), free_drive_car())
		_sync_wash_camera()
		# Railway signals evaluate at ~10x/s in simulation time (the
		# step throttles itself; standing still while paused).
		_rail_signals.step(minf(delta, 0.1))
	if _free_drive_audio != null: _free_drive_audio.update(_free_drive, minf(delta, 0.1), not simulation_paused and not _in_background, bool(_audio.values.drive_sounds_enabled), bool(_audio.values.ambient_sounds_enabled))
	if not in_3d():
		_drive_tracks_2d.sync(_season)
		_drive_piles_2d.sync()
		_car_wash_2d.sync()
	if _bay_glow_revision != world_state.service_bay_revision + world_state.lift_circle_revision:
		_bay_glow_revision = world_state.service_bay_revision + world_state.lift_circle_revision
		_bay_glow.queue_redraw()
	if world_state.rail_signal_revision != _rail_signal_revision_seen or _rail_signals.animating():
		_rail_signal_revision_seen = world_state.rail_signal_revision
		if _rail_signal_overlay != null: _rail_signal_overlay.queue_redraw()
	# Remember motion through its final stopped pose. Once dirty, avoid
	# scanning vehicles again until a snapshot has actually been started.
	if persistence_enabled and _persistence_ready and not _motion_dirty and not simulation_paused:
		_motion_dirty = _trains.any(func(train): return not train.is_stopped()) or _cars.any(func(car): return car.road >= 0 and not car.stopped) or _cars.any(func(car): return car.free_drive and car.speed > 0.0) or _boats.any(func(boat): return boat.sailing() or boat.speed > 0.0)
	_hint_clock += delta
	if performance_info:
		_performance_clock += delta
		if _performance_clock >= 0.5:
			_performance_clock = 0.0
			_refresh_performance_text()
	_toolbar.set_cab_available(not _trains.is_empty() or not _cars.is_empty())
	if _tool == Toolbar.Action.WALKWAY:
		_walk_anchor_clock += delta
		if _walk_anchor_clock >= 0.25:
			_walk_anchor_clock = 0.0
			_walkways.set_anchors(_walk_anchors(), _walkways.hover)
	elif not _walkways.anchors.is_empty():
		_walkways.set_anchors([])
	var drawing_road := _tool in [Toolbar.Action.ROAD, Toolbar.Action.FOREST_ROAD]
	if _roads.ends_shown != drawing_road:
		_roads.ends_shown = drawing_road
		_roads.queue_redraw()
	var placing_sign := _tool in [Toolbar.Action.SIGN_MAIN, Toolbar.Action.SIGN_STOP, Toolbar.Action.SIGN_ERASE]
	_roads.set_sign_tool(placing_sign, _tool == Toolbar.Action.SIGN_ERASE)
	var placing_traffic_light := _tool == Toolbar.Action.TRAFFIC_LIGHT
	if _roads.traffic_lights_shown != placing_traffic_light:
		_roads.traffic_lights_shown = placing_traffic_light
		if not placing_traffic_light: _roads.set_traffic_light_preview(-1)
		_roads.refresh_signal_visuals()
	if _drawing != null or _snap_hints.get_meta("shown", false):
		_snap_hints.set_meta("shown", _drawing != null)
		_snap_hints.queue_redraw()
	if is_instance_valid(_pressed_train) and not _hold_done:
		_press_time += delta
		_vehicle_controls.show_hold(_pressed_train.cars[0], _press_time / HOLD_TIME)
		if _press_time >= HOLD_TIME:
			_pressed_train.set_stopped(not _pressed_train.stopped)
			_hold_done = true
			_request_save()
	if _follow != null or _cinema: _update_camera_follow(delta)


# --- Vstup -------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_toolbar.music_controls().hover_at(event.position, _active_index == -1 and _touches.is_empty() and not _cinema)
		if _tool == Toolbar.Action.TRAFFIC_LIGHT and _active_index == -1 and _touches.is_empty() and not _cinema:
			_update_traffic_light_preview(_screen_to_world(event.position))
	var pointer_press: bool = event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT)
	if pointer_press and (simulation_paused or not _resume_pointers.is_empty()):
		var pointer: int = event.index if event is InputEventScreenTouch else MOUSE_POINTER
		if event.pressed and not simulation_paused and _resume_pointers.has(pointer):
			# Lost release: the repeated press heals the stuck resume pointer
			# and falls through as a fresh press instead of being swallowed.
			_resume_pointers.erase(pointer)
		else:
			if event.pressed:
				_resume_pointers[pointer] = true
				if simulation_paused:
					_cancel_interaction()
					set_simulation_paused(false)
					_soundscape.unlock()
			else: _resume_pointers.erase(pointer)
			get_viewport().set_input_as_handled()
			return
	if not _resume_pointers.is_empty() and (event is InputEventMouseMotion or event is InputEventScreenDrag):
		get_viewport().set_input_as_handled()
		return
	_selection_hint.refresh.call_deferred()
	if is_escape(event):
		if escape_step(event): get_viewport().set_input_as_handled()
		return
	if _cinema and (event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventKey) and event.pressed:
		# Any touch only leaves cinema; it never builds or moves anything.
		_stop_cinema()
		get_viewport().set_input_as_handled()
		return
	if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed: _soundscape.unlock()
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and not event.shift_pressed and _toolbar.wheel_scroll_at(event.position, (-72.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 72.0) * event.factor):
		# Wheel over an open menu panel scrolls the page in 2D and 3D
		# alike, instead of zooming the map and closing the menu.
		get_viewport().set_input_as_handled()
		return
	if in_3d() and _blocks_3d_pointer(event):
		if event is InputEventScreenTouch:
			if event.pressed: _drop_stale_touch(event.index)
			elif _active_index == event.index: _end_interaction(event.index, event.position, true)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenTouch:
		_touch(event)
	elif event is InputEventScreenDrag:
		_touch_drag(event)
	elif event is InputEventMouseButton:
		_mouse_button(event)
	elif event is InputEventMouseMotion:
		if not _touches.is_empty():
			return
		if _mouse_pan_buttons != 0:
			_pan_world(event.relative)
		else:
			_move_interaction(MOUSE_POINTER, event.position)
			if _active_index == -1 and _tool == Toolbar.Action.TRACK:
				_hover_endpoint = _endpoint_at(_screen_to_world(event.position)) if not _toolbar.contains(event.position) else {}
				queue_redraw()


## Ends and forgets a touch this handler still tracks, for a same-finger
## re-press whose release was lost (stolen, chorded or swallowed in 3D).
func _drop_stale_touch(index: int) -> void:
	if not _touches.has(index): return
	if _active_index == index: _end_interaction(index, _touches[index], true)
	_touches.erase(index)
	if _touches.size() < 2: _toolbar.zoom_control().set_gesture_active(false)
	if _touches.is_empty(): _touch_panning = false


## In 3D only the toolbar may reach the 2D handlers below (its buttons,
## menus, pause, music and zoom). Everything else the 3D view did not claim
## (a HUD touch, a foreign release, wheel over a panel) is swallowed here
## instead of building or panning in the hidden map.
func _blocks_3d_pointer(event: InputEvent) -> bool:
	if event is InputEventMouseMotion:
		return _active_index == -1
	if event is InputEventScreenDrag:
		return not _touches.has(event.index) and event.index != _aid_second_touch_index
	if event is InputEventScreenTouch:
		if event.pressed: return not _toolbar.contains(event.position) and not _toolbar.picker_open()
		return not _touches.has(event.index) and event.index != _aid_second_touch_index
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed: return not _toolbar.contains(event.position) and not _toolbar.picker_open()
			return _active_index != MOUSE_POINTER and not _toolbar.contains(event.position)
		if event.button_index in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			return event.pressed and not _toolbar.contains(event.position) and not _toolbar.picker_open()
		return true
	return false


## A carried house, garden, playground or lamp that has really moved shows the Magnet button.
func _is_hand_magnet_drag() -> bool:
	return _tool == Toolbar.Action.HAND and _feature_preview != null and _aid_hand_carry and _aid_hand_moved


func _can_aid_second_touch(index: int, screen_pos: Vector2) -> bool:
	return _touches.size() == 1 and not _touch_panning and _active_index != -1 and index != _active_index and not _touches.has(index) and _aid_second_touch_index == -1 and _is_hand_magnet_drag() and _toolbar.action_at(screen_pos) == Toolbar.Action.MAGNET_AID


func _touch(event: InputEventScreenTouch) -> void:
	if event.pressed:
		if _touches.has(event.index):
			# Lost release: end the stuck press cleanly, then start fresh.
			if not _touch_panning: _end_interaction(event.index, _touches[event.index], true)
			_touches.erase(event.index)
			if _touches.size() < 2: _toolbar.zoom_control().set_gesture_active(false)
			if _touches.is_empty(): _touch_panning = false
		if _can_aid_second_touch(event.index, event.position):
			_aid_second_touch_index = event.index
			_aid_second_touch_origin = event.position
			_aid_second_touch_valid = true
			_toolbar.set_held(Toolbar.Action.MAGNET_AID)
			return
		if _touches.is_empty():
			# SkuteÄŤnĂ˝ dotyk pĹ™ebĂ­rĂˇ ovlĂˇdĂˇnĂ­ od pĹ™Ă­padnĂ©ho rozpracovanĂ©ho vstupu myĹˇĂ­.
			var unfinished := _active_index != -1 or _mouse_pan_buttons != 0
			_mouse_pan_buttons = 0
			if unfinished: _cancel_interaction(false)
		_touches[event.index] = event.position
		if _touches.size() >= 2:
			_toolbar.music_controls().dismiss()
			_touch_panning = true
			_follow = null
			_cancel_interaction()
			_toolbar.zoom_control().set_gesture_active(true)
			_rebase_touch_view()
		elif not _touch_panning and _mouse_pan_buttons == 0:
			_begin_interaction(event.index, event.position)
	else:
		if event.index == _aid_second_touch_index:
			_aid_second_touch_index = -1
			var valid := not event.canceled and _aid_second_touch_valid and _toolbar.action_at(event.position) == Toolbar.Action.MAGNET_AID and _is_hand_magnet_drag()
			_aid_second_touch_valid = false
			_toolbar.set_held(Toolbar.Action.NONE)
			if valid:
				_toolbar.activate(Toolbar.Action.MAGNET_AID)
				_aid_feature_magnet = _toolbar.magnet_enabled
				_aid_magnet_lock = {}
				if not _aid_magnet_snap.is_empty():
					_aid_magnet_snap = {}
					_snap_hints.queue_redraw()
				if _touches.has(_active_index):
					_update_feature(_screen_to_world(_touches[_active_index]))
				else:
					_snap_hints.queue_redraw()
			return
		if not _touches.has(event.index):
			return
		if not _touch_panning:
			_end_interaction(event.index, event.position, event.canceled)
		_touches.erase(event.index)
		if _touches.size() < 2: _toolbar.zoom_control().set_gesture_active(false)
		if _touches.size() >= 2:
			_rebase_touch_view()
		if _touches.is_empty():
			_touch_panning = false


func _touch_drag(event: InputEventScreenDrag) -> void:
	if event.index == _aid_second_touch_index:
		if _aid_second_touch_valid and (event.position.distance_to(_aid_second_touch_origin) > TAP_SLOP or _toolbar.action_at(event.position) != Toolbar.Action.MAGNET_AID):
			_aid_second_touch_valid = false
			_toolbar.set_held(Toolbar.Action.NONE)
		return
	if not _touches.has(event.index):
		return
	_touches[event.index] = event.position
	if _touch_panning:
		if _touches.size() >= 2:
			var zoom := _gesture_zoom
			var span := _touch_span()
			if _gesture_span >= MIN_PINCH_SPAN:
				zoom *= maxf(span, 1.0) / _gesture_span
			# PevnĂ˝ zĂˇklad gesta brĂˇnĂ­ driftu pĹ™i mezĂ­ch zoomu a postupnĂ˝ch udĂˇlostech prstĹŻ.
			var previous_zoom := _camera.zoom.x
			_set_view_anchor(_gesture_anchor, _touch_center(), zoom)
			if not is_equal_approx(previous_zoom, _camera.zoom.x) or not is_equal_approx(zoom, _gesture_zoom):
				_toolbar.zoom_control().present(_camera.zoom.x)
			if _gesture_span < MIN_PINCH_SPAN and span >= MIN_PINCH_SPAN:
				_rebase_touch_view()
	else:
		_move_interaction(event.index, event.position)


func _rebase_touch_view() -> void:
	_gesture_anchor = _screen_to_world(_touch_center())
	_gesture_zoom = _camera.zoom.x
	_gesture_span = _touch_span()


func _touch_center() -> Vector2:
	var center := Vector2.ZERO
	for point in _touches.values():
		center += point
	return center / maxf(1.0, _touches.size())


func _touch_span() -> float:
	# TĹ™etĂ­ prst dĂˇl dovoluje posun, ale nemÄ›nĂ­ pĹ™iblĂ­ĹľenĂ­.
	if _touches.size() != 2:
		return 0.0
	var points := _touches.values()
	return (points[0] as Vector2).distance_to(points[1])


func _mouse_button(event: InputEventMouseButton) -> void:
	if not _touches.is_empty():
		return
	if _toolbar.reset_pending and event.button_index != MOUSE_BUTTON_LEFT:
		return
	if event.button_index == MOUSE_BUTTON_RIGHT or event.button_index == MOUSE_BUTTON_MIDDLE:
		var mask := MOUSE_BUTTON_MASK_RIGHT if event.button_index == MOUSE_BUTTON_RIGHT else MOUSE_BUTTON_MASK_MIDDLE
		if event.pressed:
			_mouse_pan_buttons |= mask
			_follow = null
			_cancel_interaction()
		else:
			_mouse_pan_buttons &= ~mask
	elif event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if _active_index == MOUSE_POINTER: _cancel_interaction(false)
			if _mouse_pan_buttons == 0:
				_begin_interaction(MOUSE_POINTER, event.position)
		else:
			_end_interaction(MOUSE_POINTER, event.position)
	elif event.pressed:
		var shift := Vector2.ZERO
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				if not event.shift_pressed:
					_cancel_interaction()
					_zoom_at(event.position, _camera.zoom.x * pow(WHEEL_ZOOM_FACTOR, event.factor))
					return
				shift = Vector2.RIGHT
			MOUSE_BUTTON_WHEEL_DOWN:
				if not event.shift_pressed:
					_cancel_interaction()
					_zoom_at(event.position, _camera.zoom.x / pow(WHEEL_ZOOM_FACTOR, event.factor))
					return
				shift = Vector2.LEFT
			MOUSE_BUTTON_WHEEL_LEFT:
				shift = Vector2.RIGHT
			MOUSE_BUTTON_WHEEL_RIGHT:
				shift = Vector2.LEFT
		if shift != Vector2.ZERO:
			_cancel_interaction()
			_pan_world(shift * WHEEL_STEP * event.factor)


func _begin_interaction(index: int, screen_pos: Vector2) -> void:
	if _active_index != -1:
		return
	_press_followed = _follow != null
	_active_index = index
	_press_origin = screen_pos
	if _toolbar.picker_open() and not _toolbar.contains(screen_pos):
		_toolbar.close_menus()
		_ui_action = Toolbar.Action.BLOCKED
		return
	if _toolbar.music_controls().begin_interaction(screen_pos):
		_music_interacting = true
		return
	if not _toolbar.reset_pending and _toolbar.zoom_control().begin_interaction(screen_pos):
		_zoom_interacting = true
		return
	if _toolbar.contains(screen_pos):
		_ui_action = _toolbar.action_at(screen_pos)
		_ui_press_msec = Time.get_ticks_msec()
		_toolbar.set_held(_ui_action)
		return
	if _vehicle_controls.hit_test(screen_pos):
		_follow_press = true
		_follow_action = _vehicle_controls.action_at(screen_pos)
		return
	# Give the world its space back as soon as building or carrying starts.
	# The pointer owns the view now; following a carried vehicle would chase
	# its preview and move the ground beneath every subsequent drag event.
	_follow = null
	_vehicle_controls.clear()
	_toolbar.zoom_control().dismiss()
	var world_pos := _screen_to_world(screen_pos)
	_action_before = _capture_history_state() if record_object_history else {}
	# A boat on the water comes first: its tap switches the mode and its drag carries it.
	var boat := _boat_at(world_pos)
	if boat != null and _tool in [Toolbar.Action.HAND, Toolbar.Action.ERASE]:
		_pressed_boat = boat
		return
	if _tool == Toolbar.Action.BOAT:
		_placing_boat = true
		_update_placement_preview(world_pos)
		return
	if _tool == Toolbar.Action.POND:
		_placing_pond = true
		_update_placement_preview(world_pos)
		return
	if _house_rotation.hit_test(world_pos):
		_house_rotation.begin(world_pos)
		return
	_house_rotation.clear_selection()
	if Toolbar.SIGN_ACTIONS.has(_tool):
		_pending_sign = true
		if _tool == Toolbar.Action.TRAFFIC_LIGHT: _update_traffic_light_preview(world_pos)
		return
	if _tool in Toolbar.ROAD_VEHICLES:
		_pressed_car = _road_car_at(world_pos)
		_placing_car = _pressed_car == null
		if _placing_car: _update_placement_preview(world_pos)
		return
	if Toolbar.ROAD_ACTIONS.has(_tool):
		_road_drawing = true
		_aid_stroke_grid_mode = _toolbar.grid_mode if _tool != Toolbar.Action.ROAD_ERASE else 0
		_aid_raw_end = world_pos
		_aid_raw_start = world_pos
		if _aid_stroke_grid: _aid_grid_cursor = _grid_point(world_pos)
		_roads_before = _roads.paths.duplicate()
		_forest_before = _roads.forest.duplicate()
		_signs_before = _roads.signs.duplicate(true)
		_traffic_lights_before = _roads.traffic_lights.duplicate(true)
		_signal_states_before = _traffic.capture_signal_states()
		_road_last = world_pos
		_road_overflow = false
		_road_start_end = _roads.free_end(world_pos, _road_end_radius()) if _tool != Toolbar.Action.ROAD_ERASE else {}
		_road_points = PackedVector2Array([_road_start_end.position if not _road_start_end.is_empty() else _roads.snap(world_pos, maxf(34, _screen_radius(24)))])
		# Kept at the real press point so a walk back to where the finger pressed unwinds to one point even when the start snapped to a free end.
		_aid_raw_points = PackedVector2Array([world_pos])
		if _aid_stroke_grid and _road_start_end.is_empty() and _tool != Toolbar.Action.ROAD_ERASE:
			var press_radius := maxf(34, _screen_radius(24))
			var press_hit: Dictionary = _roads.snap_hit(world_pos, press_radius)
			if not press_hit.is_empty():
				# A press that snapped onto a road starts on the grid line (or junction) through it, never at the raw
				# projection: a perpendicular drag then leaves the road at a right angle instead of doglegging.
				# Only the road actually hit takes part, so a neighbouring parallel road can never steal the start.
				var snapped_road: int = press_hit.road
				var junction := _committed_junction_near(world_pos, minf(press_radius, grid_step * 0.48), snapped_road)
				if not junction.is_empty():
					_road_points[0] = junction.position
				else:
					var projected := _project_onto_road(_grid_point(world_pos), snapped_road)
					if not projected.is_empty() and projected.position.distance_to(world_pos) <= grid_step * 0.55:
						_road_points[0] = projected.position
			elif _road_points[0].is_equal_approx(world_pos) and not _roads.network.near(world_pos, 0.5, -1, _roads.paths.size()) and _roads.crossing_snap(world_pos, 0.5).is_empty():
				_road_points[0] = _grid_point(world_pos)
		# The cursor belongs to the finalized start point's cell, whatever snapped it there (free end, junction,
		# road projection or grid node), so the first grid step and the walk-back stub check see the same start.
		if _aid_stroke_grid and not _road_points.is_empty(): _aid_grid_cursor = _grid_point(_road_points[0])
		_roads.targeted_ends = [] if _road_start_end.is_empty() else [_road_start_end]
		if _tool == Toolbar.Action.ROAD_ERASE: _update_road(world_pos)
		# An empty preview is nothing to clear; a reset would rebuild the network and stop the cars on it.
		elif not _roads.preview.is_empty(): _roads.set_preview([])
		return
	if Toolbar.WALK_ACTIONS.has(_tool):
		_walking_draw = true
		_aid_stroke_grid_mode = _toolbar.grid_mode if _tool == Toolbar.Action.WALKWAY else 0
		if _aid_stroke_grid: _aid_grid_cursor = _grid_point(world_pos)
		_aid_raw_end = world_pos
		_aid_raw_start = world_pos
		_walks_before = _walkways.paths.duplicate()
		_walk_last = world_pos
		var info := _walk_snap_info(world_pos)
		_walk_points = PackedVector2Array([_grid_point(world_pos) if _aid_stroke_grid and not info["snapped"] else info["point"]])
		_walk_tied = info["point"]
		_aid_raw_points = PackedVector2Array([world_pos])
		_walk_erase_changed = false
		_walk_crossing_plan = {}
		_walk_tap_max_dist = 0.0
		if _tool == Toolbar.Action.WALKWAY_ERASE: _update_walkway(world_pos)
		else:
			if _tool == Toolbar.Action.WALKWAY: _walk_crossing_plan = WalkCrossings.plan_auto_crossing(self, world_pos)
			if _walk_crossing_plan.is_empty(): _walkways.set_preview(_walk_points)
			else: _walkways.set_preview_crossing(_walk_crossing_plan.path, _walk_crossing_plan.crossing)
		return
	if Toolbar.WATER_ACTIONS.has(_tool):
		_streaming = true
		_streams_before = _streams.paths.duplicate()
		_lakes_before = _streams.lakes.duplicate()
		_pools_before = _streams.pools.duplicate()
		_stream_last = world_pos
		_stream_overflow = false
		_stream_points = PackedVector2Array([world_pos if _tool == Toolbar.Action.LAKE else _streams.snap(world_pos, _screen_radius(24))])
		if _tool == Toolbar.Action.STREAM_ERASE: _update_stream(world_pos)
		elif _tool == Toolbar.Action.LAKE: _update_lake_preview(world_pos)
		else: _streams.set_preview(_stream_points)
		return
	if Toolbar.LANDSCAPE_ACTIONS.has(_tool):
		_painting = true
		_terrain_before = _landscape.cells.duplicate()
		_paint_last = world_pos
		_landscape.paint_segment(world_pos, world_pos, Toolbar.LANDSCAPE_ACTIONS[_tool])
		queue_redraw()
		return
	if _tool == Toolbar.Action.HAND:
		var tunnel := _hand_tunnel_at(world_pos)
		if tunnel != null:
			_begin_feature(world_pos, tunnel)
			return
	if _tool in [Toolbar.Action.HAND, Toolbar.Action.ERASE]:
		# A tap on a signal flips it (or erases it with the rail eraser);
		# the post itself is the target, even while a held train waits
		# beside it. No Undo step for the flip (live state only).
		_rail_signals.resolve_if_needed()
		var signal_hit: Dictionary = _rail_signals.hit_at(world_pos, maxf(16.0, _screen_radius(26.0)))
		if not signal_hit.is_empty():
			# At minimum zoom the padded hit area can cover a held
			# train beside the post; a direct hit on the train wins
			# unless the tap really lands on the drawn signal itself.
			var padded_only: bool = float(signal_hit.get("distance", 0.0)) > 16.0 and _train_at(world_pos) != null
			if not padded_only:
				_pending_signal = signal_hit
				_pending_signal_erase = _tool == Toolbar.Action.ERASE
				return
	for junction in _switches:
		# Tapping the fork flips the route (the eraser removes it); a train standing there keeps its own tap.
		if junction.area_hit(world_pos, _screen_radius(26.0), _tool in [Toolbar.Action.HAND, Toolbar.Action.ERASE]) and _train_at(world_pos) == null:
			_pending_switch = junction
			return
	if Toolbar.FEATURE_ACTIONS.has(_tool):
		_begin_feature(world_pos)
		return
	if _tool == Toolbar.Action.REPAIR:
		_start_repair(index, world_pos)
		return
	if _tool == Toolbar.Action.WAGON:
		_begin_wagon_drag(world_pos)
		return
	if _tool == Toolbar.Action.ERASE:
		_begin_erasing(world_pos)
		return
	var item := _cargo_at(world_pos)
	# A loaded wagon must not steal a rail-building gesture from its train.
	if _tool == Toolbar.Action.TRACK and _train_at(world_pos) != null: item = null
	if item != null and _cargo_outranked(item, world_pos): item = null
	if item != null:
		_pick_up_cargo(item, world_pos)
		return
	for feature in _features:
		if _tool == Toolbar.Action.HAND and feature.kind == "playground" and feature.swing_hit(world_pos):
			_pending_feature = feature
			feature.begin_swing()
			return
		if _tool == Toolbar.Action.HAND and feature.kind == "playground" and feature.carousel_hit(world_pos):
			_pending_feature = feature
			feature.begin_carousel()
			return
		if feature.kind == "animal" and feature.position.distance_to(world_pos) < _screen_radius(28):
			_pending_feature = feature
			return
	if Toolbar.CHARACTER_ACTIONS.has(_tool):
		_placing_person = true
		_update_placement_preview(world_pos)
		return
	if _tool in [Toolbar.Action.TRACK, Toolbar.Action.HAND] and _train_at(world_pos) == null:
		_pressed_car = _road_car_at(world_pos)
		if _pressed_car != null:
			var fuel := _pressed_car.parked_lot as FuelStation
			# The car's generous touch radius also reaches the exposed part of the pump.
			if _tool == Toolbar.Action.HAND and fuel != null and fuel.pump_at(world_pos) >= 0 and not RoadCar.Art.BODY_BOUNDS.has_point(_pressed_car.to_local(world_pos)):
				_pressed_fuel = fuel
				_pressed_car = null
			return
	_pressed_train = _train_at(world_pos)
	if _pressed_train != null:
		_vehicle_controls.show_hold(_pressed_train.cars[0], 0)
		_pressed_train_direction = _pressed_train.tap_direction_at(world_pos)
		_train_grab_is_loco = _pressed_train.cars.all(func(car): return car.global_position.distance_squared_to(world_pos) >= _pressed_train.cars[0].global_position.distance_squared_to(world_pos))
		return
	for station in _all_stations():
		if station.hit_test(world_pos):
			_pressed_station = station
			return
	if _tool == Toolbar.Action.TRACK:
		for feature in _features:
			if feature.house_hit(world_pos):
				_begin_feature(world_pos, feature)
				return
	if _tool == Toolbar.Action.HAND:
		var feature := _feature_at(world_pos)
		var christmas_snowman := _snowman_at(world_pos)
		if christmas_snowman != null:
			# A built snowman under the finger takes the press itself (a tap
			# greets it, a drag carries it), even where the Christmas snowman
			# also stands: look it up directly, because _feature_at may return
			# the Christmas snowman's host (an earlier feature in the list)
			# and the greeting must not swallow the built snowman's tap.
			var built := _built_snowman_at(world_pos)
			if built == null:
				_pressed_snowman = christmas_snowman
				return
			feature = built
		if feature is FuelStation and feature.pump_at(world_pos) >= 0:
			_pressed_fuel = feature
			return
		if feature != null and feature.kind == "depot":
			_pressed_depot = feature
			return
		if feature != null and feature.is_house() and feature.resident() != null:
			_pressed_house = feature
			return
		if feature != null and feature.kind == "garden" and not feature.ripe_at(world_pos).is_empty():
			_pressed_garden = feature
			return
		if feature != null:
			_begin_feature(world_pos, feature)
			return
		if _begin_wagon_drag(world_pos, false): return
		_hand_panning = true
		_hand_last = screen_pos
		return
	if _tool == Toolbar.Action.TRAIN_SIGNAL:
		_placing_signal = true
		_update_signal_preview(world_pos)
		return
	if _tool in [Toolbar.Action.STATION, Toolbar.Action.SMALL_STATION]:
		_begin_station_placement(world_pos)
	elif _tool == Toolbar.Action.TRAIN:
		_placing_train = true
		_update_placement_preview(world_pos)
	else:
		_start_drawing(index, world_pos)


func _move_interaction(index: int, screen_pos: Vector2) -> void:
	if index != _active_index:
		return
	if _music_interacting:
		_toolbar.music_controls().move_interaction(screen_pos)
		return
	if _zoom_interacting:
		_toolbar.zoom_control().move_interaction(screen_pos)
		return
	if _follow_press: return
	if _pressed_train != null and screen_pos.distance_to(_press_origin) > TAP_SLOP: _vehicle_controls.end_hold()
	if _ui_action != Toolbar.Action.NONE:
		# Touch drags are fed to the open menu's scroll: the touch owner is this handler, not the ScrollContainer.
		if not _ui_scrolling and screen_pos.distance_to(_press_origin) > TAP_SLOP and _toolbar.scrolls_at(_press_origin):
			_ui_scrolling = true
			_ui_scroll_last = _press_origin
		if _ui_scrolling:
			_toolbar.scroll_menu_by(_ui_scroll_last.y - screen_pos.y)
			_ui_scroll_last = screen_pos
			_ui_action = Toolbar.Action.BLOCKED
			_toolbar.set_held(Toolbar.Action.NONE)
		elif _toolbar.action_at(screen_pos) != _ui_action or screen_pos.distance_to(_press_origin) > TAP_SLOP:
			_ui_action = Toolbar.Action.BLOCKED
			_toolbar.set_held(Toolbar.Action.NONE)
		return
	# The aids panel floats over the map: a stroke begun there passes beneath it instead of cancelling.
	if _toolbar.blocks_map_gesture(screen_pos):
		_cancel_interaction()
		return
	if _tool == Toolbar.Action.TRACK and (_pressed_train != null or _pressed_car != null) and screen_pos.distance_to(_press_origin) > TAP_SLOP:
		_pressed_train = null
		_pressed_car = null
		_vehicle_controls.end_hold()
		_start_drawing(index, _screen_to_world(_press_origin))
		_move_interaction(index, screen_pos)
		return
	if _placing_signal:
		_update_signal_preview(_screen_to_world(screen_pos))
		return
	if _placing_train or _placing_car or _placing_person or _placing_boat or _placing_pond:
		_update_placement_preview(_screen_to_world(screen_pos))
		return
	if _house_rotation.rotating:
		_house_rotation.move(_screen_to_world(screen_pos))
		return
	if _hand_panning:
		_pan_world(screen_pos - _hand_last)
		_hand_last = screen_pos
		return
	if _road_drawing:
		_update_road(_screen_to_world(screen_pos))
		return
	if _walking_draw:
		_update_walkway(_screen_to_world(screen_pos))
		return
	if _streaming:
		_update_stream(_screen_to_world(screen_pos))
		return
	if _painting:
		var point := _screen_to_world(screen_pos)
		_landscape.paint_segment(_paint_last, point, Toolbar.LANDSCAPE_ACTIONS[_tool])
		_paint_last = point
		queue_redraw()
	elif _erasing:
		_update_erase_preview(_screen_to_world(screen_pos))
	elif _dragged_train != null:
		_update_train_drag(_screen_to_world(screen_pos))
	elif _pending_sign:
		if _tool == Toolbar.Action.TRAFFIC_LIGHT: _update_traffic_light_preview(_screen_to_world(screen_pos))
		# A drag is no tap, even when it comes back to the junction.
		if screen_pos.distance_to(_press_origin) > TAP_SLOP: _pending_sign = false
	elif not _pending_signal.is_empty():
		if screen_pos.distance_to(_press_origin) > TAP_SLOP:
			var erase_signal := _pending_signal_erase
			_pending_signal = {}
			_pending_signal_erase = false
			# Dragging the eraser across a signal erases the rail as before.
			if erase_signal:
				_begin_erasing(_screen_to_world(_press_origin))
				_update_erase_preview(_screen_to_world(screen_pos))
	elif _pending_switch != null:
		if screen_pos.distance_to(_press_origin) > TAP_SLOP:
			_pending_switch = null
			# Dragging the eraser across a fork erases the rail as before.
			if _tool == Toolbar.Action.ERASE:
				_begin_erasing(_screen_to_world(_press_origin))
				_update_erase_preview(_screen_to_world(screen_pos))
	elif _pressed_boat != null:
		if screen_pos.distance_to(_press_origin) > TAP_SLOP:
			_dragged_boat = _pressed_boat
			_pressed_boat = null
			_boat_drag_before = _dragged_boat.capture_state()
			_boat_drag_offset = _dragged_boat.position - _screen_to_world(_press_origin)
			_dragged_boat.held = true
			_dragged_boat.speed = 0.0
			_dragged_boat.wake_visible = false
			_update_boat_drag(_screen_to_world(screen_pos))
	elif _dragged_boat != null:
		_update_boat_drag(_screen_to_world(screen_pos))
	elif _pressed_fuel != null:
		if screen_pos.distance_to(_press_origin) > TAP_SLOP:
			var fuel := _pressed_fuel
			_pressed_fuel = null
			_begin_feature(_screen_to_world(_press_origin), fuel)
			_update_feature(_screen_to_world(screen_pos))
	elif _pressed_depot != null:
		if screen_pos.distance_to(_press_origin) > TAP_SLOP:
			var depot := _pressed_depot
			_pressed_depot = null
			_begin_feature(_screen_to_world(_press_origin), depot)
			_update_feature(_screen_to_world(screen_pos))
	elif _pressed_house != null:
		if screen_pos.distance_to(_press_origin) > TAP_SLOP:
			var house := _pressed_house
			_pressed_house = null
			_begin_feature(_screen_to_world(_press_origin), house)
			_aid_hand_moved = true
			if _aid_hand_carry: _toolbar.set_hand_magnet_visible(true)
			_update_feature(_screen_to_world(screen_pos))
	elif _pressed_garden != null:
		if screen_pos.distance_to(_press_origin) > TAP_SLOP:
			var garden := _pressed_garden
			_pressed_garden = null
			_begin_feature(_screen_to_world(_press_origin), garden)
			_aid_hand_moved = true
			if _aid_hand_carry: _toolbar.set_hand_magnet_visible(true)
			_update_feature(_screen_to_world(screen_pos))
	elif _pending_feature != null:
		if _pending_feature.kind == "playground": _pending_feature.drag_play(_screen_to_world(screen_pos))
		elif screen_pos.distance_to(_press_origin) > TAP_SLOP: _pending_feature = null
	elif _feature_preview != null:
		if _aid_hand_carry and not _aid_hand_moved and screen_pos.distance_to(_press_origin) > TAP_SLOP:
			_aid_hand_moved = true
			_toolbar.set_hand_magnet_visible(true)
		_update_feature(_screen_to_world(screen_pos))
	elif _wagon_drag != null:
		_wagon_drag.position = _screen_to_world(screen_pos)
		var snap := _point_on_track(_wagon_drag.position)
		_wagon_drag.modulate = Color.WHITE if not snap.is_empty() else Color(1, 0.6, 0.5)
	elif _pressed_station != null:
		if screen_pos.distance_to(_press_origin) > TAP_SLOP:
			_begin_station_placement(_screen_to_world(_press_origin), _pressed_station)
			_pressed_station = null
			_update_station_preview(_screen_to_world(screen_pos))
	elif _station_preview != null:
		_update_station_preview(_screen_to_world(screen_pos))
	elif _dragged_cargo != null:
		_dragged_cargo.global_position = _screen_to_world(screen_pos) + _drag_offset
		_update_door_hints()
	elif _dragged_car != null:
		_update_car_drag(_screen_to_world(screen_pos))
	elif _pressed_car != null:
		if screen_pos.distance_to(_press_origin) > TAP_SLOP:
			_dragged_car = _pressed_car
			_pressed_car = null
			_car_drag_before = _dragged_car.capture_motion()
			_car_drag_offset = _dragged_car.position - _screen_to_world(_press_origin)
			_car_drag_parking = {"lot": _dragged_car.parked_lot, "slot": _dragged_car.parked_slot} if _dragged_car.parked_lot != null else {}
			_dragged_car.parked_lot = null
			_dragged_car.parked_slot = -1
			_dragged_car.road = -1
			_dragged_car.turn = {}
			_dragged_car.turn_node = -1
			_dragged_car.stopped = true
			_dragged_car.speed = 0
			_update_car_drag(_screen_to_world(screen_pos))
	elif _pressed_train != null:
		if screen_pos.distance_to(_press_origin) > TAP_SLOP:
			if _train_grab_is_loco:
				_begin_train_drag()
				_update_train_drag(_screen_to_world(screen_pos))
			elif _tool == Toolbar.Action.HAND and _pressed_train.is_stopped():
				# Pulling a wagon of a standing train uncouples it, as with the Wagons tool.
				_pressed_train = null
				if _begin_wagon_drag(_screen_to_world(_press_origin), false): _wagon_drag.position = _screen_to_world(screen_pos)
			else:
				_pressed_train = null
	elif _drawing != null:
		if _tool == Toolbar.Action.REPAIR:
			_move_repair(_screen_to_world(screen_pos))
		elif _branching:
			_move_branch(_screen_to_world(screen_pos))
		else:
			_move_drawing(_screen_to_world(screen_pos))
	var removing := _toolbar.update_remove(_carried_object() != null, screen_pos)
	if removing: _placement_preview.clear(true)
	# Over the remove target the carried object fades, showing it will disappear.
	var visual: Node2D = _feature_preview if _feature_preview != null else (_station_preview if _station_preview != null else _carried_object())
	if visual != null and removing: visual.modulate.a = 0.3
	elif visual != null and visual == _dragged_cargo: visual.modulate.a = 1.0


func _end_interaction(index: int, screen_pos: Vector2, canceled := false) -> void:
	if index != _active_index:
		return
	if canceled:
		_cancel_interaction()
		return
	if _zoom_interacting:
		_toolbar.zoom_control().end_interaction(screen_pos)
		_clear_press()
		return
	if _music_interacting:
		_toolbar.music_controls().end_interaction(screen_pos)
		_flush_audio()
		_clear_press()
		return
	if _follow_press:
		if _vehicle_controls.available() and _vehicle_controls.action_at(screen_pos) == _follow_action and screen_pos.distance_to(_press_origin) <= TAP_SLOP:
			if _follow_action == "follow": _follow = null if _follow == _vehicle_controls.target else _vehicle_controls.target
			elif _follow_action == "auto": request_train_auto(_vehicle_controls.speed_vehicle_id())
			else: request_vehicle_speed(_vehicle_controls.speed_vehicle_id(), -1 if _follow_action == "slower" else 1)
			_vehicle_controls.renew()
			_vehicle_controls.queue_redraw()
		_clear_press()
		return
	if _carried_object() != null and _toolbar.remove_contains(screen_pos):
		_remove_carried()
		return
	if _ui_action != Toolbar.Action.NONE:
		if _ui_scrolling:
			# A scroll drag ends without a tap.
			_clear_press()
			return
		var action := _ui_action
		if _toolbar.action_at(screen_pos) == action and screen_pos.distance_to(_press_origin) <= TAP_SLOP:
			_clear_press()
			if action in Toolbar.PARENT_ACTIONS and Time.get_ticks_msec() - _ui_press_msec < parent_gate_msec:
				# On the parents subpage the caption line already says
				# to hold, always in view: no notice may cover the tiles
				# being pressed. Elsewhere the notice reminds on a plate.
				if not _toolbar.parents_page_open():
					_toolbar.show_play_notice_key("Pro rodiče: podrž tlačítko déle.")
				return
			_toolbar.activate(action)
			return
	elif _toolbar.blocks_map_gesture(screen_pos):
		_cancel_interaction()
		return
	elif _house_rotation.rotating:
		_house_rotation.finish(_screen_to_world(screen_pos))
	elif _road_drawing:
		_update_road(_screen_to_world(screen_pos))
		_finish_road()
	elif _walking_draw:
		_update_walkway(_screen_to_world(screen_pos))
		_finish_walkway()
	elif _streaming:
		_update_stream(_screen_to_world(screen_pos))
		_finish_stream()
	elif _painting:
		_move_interaction(index, screen_pos)
		if _painting and _terrain_before != _landscape.cells:
			_push_history({"kind": "landscape", "before": _terrain_before, "after": _landscape.cells.duplicate()})
		_painting = false
		_terrain_before = {}
		queue_redraw()
	elif _erasing:
		var pier := _feature_at(_screen_to_world(_press_origin)) as Pier if screen_pos.distance_to(_press_origin) <= TAP_SLOP else null
		if pier != null:
			pier.release_passengers()
			pier.hide()
			_features.erase(pier)
			_refresh_station_stops()
			_commit_object_action()
		else:
			_update_erase_preview(_screen_to_world(screen_pos))
			_finish_erasing()
	elif _dragged_train != null:
		_update_train_drag(_screen_to_world(screen_pos))
		_finish_train_drag()
	elif _pending_sign:
		_apply_sign(_screen_to_world(_press_origin))
	elif not _pending_signal.is_empty():
		var erase_signal := _pending_signal_erase
		var pending_uid: int = int(_pending_signal.get("uid", 0))
		_pending_signal = {}
		_pending_signal_erase = false
		if screen_pos.distance_to(_press_origin) <= TAP_SLOP:
			if erase_signal:
				if _rail_signals.erase_at(_screen_to_world(_press_origin), maxf(16.0, _screen_radius(26.0))):
					_clack.play()
					_commit_object_action()
			else:
				# The flip itself is live state: no Undo step, no save.
				if _rail_signals.tap_uid(pending_uid): _clack.play()
	elif _pending_switch != null:
		if _network.locked(_pending_switch) or not _pending_switch.active:
			_pending_switch.blocked = 1.2
		elif _tool == Toolbar.Action.ERASE:
			# Only the fork goes; the rails it joined stay where they are.
			_pending_switch.hide()
			_switches.erase(_pending_switch)
			_network.refresh()
			_clack.play()
			_commit_object_action(ObstacleEdit.CLEARANCE)
		else:
			# The before-state is taken directly before the toggle, so
			# any automatic flip since the press is not this tap's.
			_action_before = _capture_history_state() if record_object_history else {}
			_action_toggle_switch = _pending_switch
			_pending_switch.toggle()
			_commit_object_action()
	elif _dragged_boat != null:
		_finish_boat_drag(_screen_to_world(screen_pos))
	elif _pressed_boat != null:
		var boat := _pressed_boat
		_pressed_boat = null
		if screen_pos.distance_to(_press_origin) <= TAP_SLOP:
			if _tool == Toolbar.Action.ERASE:
				_remove_boat(boat)
			else:
				if boat.toggle_mode():
					_pop.play()
					_commit_object_action()
				else:
					_toolbar.show_play_notice_key("Na tomto jezeře už pluje jiná loďka.")
	elif _pressed_house != null:
		var house := _pressed_house
		_pressed_house = null
		if screen_pos.distance_to(_press_origin) <= TAP_SLOP and house.release_resident():
			_clack.play()
			_commit_object_action()
		else:
			_begin_feature(_screen_to_world(_press_origin), house)
			if screen_pos.distance_to(_press_origin) > TAP_SLOP:
				_aid_hand_moved = true
			_update_feature(_screen_to_world(screen_pos))
			_finish_feature()
	elif _pressed_snowman != null:
		var snowman := _pressed_snowman
		_pressed_snowman = null
		if screen_pos.distance_to(_press_origin) <= TAP_SLOP and snowman.snowman_hit(_screen_to_world(_press_origin)): _greet_snowman(snowman)
	elif _pressed_garden != null:
		var garden := _pressed_garden
		_pressed_garden = null
		if screen_pos.distance_to(_press_origin) <= TAP_SLOP:
			_harvest_garden(garden,_screen_to_world(_press_origin))
		else:
			_begin_feature(_screen_to_world(_press_origin), garden)
			_aid_hand_moved = true
			_update_feature(_screen_to_world(screen_pos))
			_finish_feature()
	elif _pressed_fuel != null:
		var fuel := _pressed_fuel
		_pressed_fuel = null
		var origin := _screen_to_world(_press_origin)
		if screen_pos.distance_to(_press_origin) <= TAP_SLOP:
			var slot := fuel.pump_at(origin)
			if slot >= 0: fuel.react_at_pump(slot)
		else:
			_begin_feature(origin, fuel)
			_update_feature(_screen_to_world(screen_pos))
			_finish_feature()
	elif _pressed_depot != null:
		var depot := _pressed_depot
		_pressed_depot = null
		if screen_pos.distance_to(_press_origin) <= TAP_SLOP:
			if depot.tap():
				_clack.play()
				_commit_object_action()
		else:
			_begin_feature(_screen_to_world(_press_origin), depot)
			_update_feature(_screen_to_world(screen_pos))
			_finish_feature()
	elif _pending_feature != null:
		if _pending_feature.kind == "playground":
			_pending_feature.finish_play(screen_pos.distance_to(_press_origin) <= TAP_SLOP)
			_commit_object_action()
		else: _pending_feature.react_to_horn(_pending_feature.position)
	elif _feature_preview != null:
		var release_world := _screen_to_world(screen_pos)
		var tapped = _feature_original
		if tapped != null and tapped.kind == "snowman" and _aid_hand_carry and not _aid_hand_moved and screen_pos.distance_to(_press_origin) <= TAP_SLOP:
			# A plain tap on a standing snowman leans it instead of carrying it.
			_cancel_feature()
			if tapped.has_snowman(): _greet_snowman(tapped)
		elif tapped != null and tapped.kind == "observatory" and _tool == Toolbar.Action.HAND and _aid_hand_carry and not _aid_hand_moved and screen_pos.distance_to(_press_origin) <= TAP_SLOP:
			# A plain tap opens the dome instead of carrying the tower.
			_cancel_feature()
			if not _press_followed: observatory_visit.tap(tapped)
		elif _can_commit_displayed_feature(release_world):
			# Stationary release: commit the pose the player sees, revalidated,
			# instead of re-solving with the lock the press just acquired.
			_feature_valid = _displayed_feature_valid()
			_finish_feature()
		else:
			_update_feature(release_world)
			_finish_feature()
	elif _wagon_drag != null:
		_finish_wagon_drag(_screen_to_world(screen_pos))
	elif _placing_person:
		_place_person(_screen_to_world(screen_pos))
	elif _placing_boat:
		_place_boat(_screen_to_world(screen_pos))
	elif _placing_pond:
		_place_pond(_screen_to_world(screen_pos))
	elif _dragged_cargo != null:
		_move_interaction(index, screen_pos)
		_drop_cargo(screen_pos.distance_to(_press_origin) > TAP_SLOP)
	elif is_instance_valid(_pressed_train):
		if not _hold_done:
			_honk_train(_pressed_train, _pressed_train_direction)
		if _tool == Toolbar.Action.HAND: _vehicle_controls.select_vehicle(_pressed_train.cars[0])
	elif _pressed_station != null:
		if screen_pos.distance_to(_press_origin) <= TAP_SLOP:
			if _pressed_station.helper_hit(_screen_to_world(_press_origin)):
				_pressed_station.helpers = not _pressed_station.helpers
				_toolbar.show_play_notice_key("Pomocníčci pomáhají" if _pressed_station.helpers else "Pomocníčci odpočívají")
			else:
				_pressed_station.automatic_departure = not _pressed_station.automatic_departure
				if not _pressed_station.automatic_departure: _pressed_station.helpers = false
			_refresh_station_stops()
			_clack.play()
			_commit_object_action()
		else:
			_begin_station_placement(_screen_to_world(_press_origin), _pressed_station)
			_update_station_preview(_screen_to_world(screen_pos))
			_finish_station_placement()
	elif _station_preview != null:
		_update_station_preview(_screen_to_world(screen_pos))
		_finish_station_placement()
	elif _placing_signal:
		_apply_signal_placement(_screen_to_world(screen_pos))
	elif _placing_train:
		_place_train(_screen_to_world(screen_pos))
	elif _dragged_car != null:
		_update_car_drag(_screen_to_world(screen_pos))
		if not _car_drag_stall.is_empty():
			_dragged_car.parked_lot = _car_drag_stall.lot
			_dragged_car.parked_slot = _car_drag_stall.slot
			_dragged_car.stopped = true
			_dragged_car.road = -1
		elif _car_drag_pose.is_empty():
			_dragged_car.restore_motion(_car_drag_before)
			_restore_car_parking(_dragged_car)
		else:
			_dragged_car.road = _car_drag_pose.road
			_dragged_car.offset = _car_drag_pose.offset
			_dragged_car.direction = _car_drag_pose.direction
		_dragged_car.modulate = Color.WHITE
		_traffic.adopt_network()
		_dragged_car.refresh_visual()
		_dragged_car = null
		_car_drag_before = {}
		_car_drag_stall = {}
		_car_drag_parking = {}
		_commit_object_action()
	elif _pressed_car != null:
		if screen_pos.distance_to(_press_origin) <= TAP_SLOP:
			var departing: bool = _pressed_car.dwell_remaining > 0
			_pressed_car.honk()
			if _tool == Toolbar.Action.HAND and _pressed_car.road >= 0: _vehicle_controls.select_vehicle(_pressed_car)
			if _pressed_car.road < 0:
				if not (_pressed_car.auto_parked and _pressed_car.parked_lot is FuelStation):
					_toolbar.show_play_notice_key("Auto přenes zpátky na silnici.")
			else:
				_pressed_car.stopped = false if departing else not _pressed_car.stopped
				if departing:
					_pressed_car.dwell_remaining = 0
					_pressed_car.waiting_stop = null
				_pressed_car.queue_redraw()
				_commit_object_action()
	elif _placing_car:
		_place_car(_screen_to_world(screen_pos))
	elif _drawing != null:
		_move_interaction(index, screen_pos)
		if _tool == Toolbar.Action.REPAIR:
			_finish_deck_edit(_finish_repair)
		elif _branching:
			_finish_deck_edit(_finish_branch)
		else:
			_finish_drawing()
	_clear_press()


func _clear_press() -> void:
	_vehicle_controls.end_hold()
	_follow_press = false
	_placement_preview.clear()
	if _house_rotation != null: _house_rotation.cancel()
	_cancel_erasing()
	_cancel_station_placement()
	_active_index = -1
	_pressed_train = null
	_train_grab_is_loco = false
	_pressed_station = null
	_pressed_train_direction = 0.0
	_press_time = 0.0
	_hold_done = false
	_ui_action = Toolbar.Action.NONE
	_ui_scrolling = false
	_zoom_interacting = false
	_music_interacting = false
	_toolbar.music_controls().cancel_interaction()
	_hand_panning = false
	_placing_signal = false
	_signal_preview = {}
	_pending_signal = {}
	_pending_signal_erase = false
	if _snap_hints != null: _snap_hints.set_meta("shown", false)
	_placing_train = false
	_placing_person = false
	_placing_car = false
	_placing_boat = false
	_placing_pond = false
	_pressed_car = null
	_pressed_boat = null
	_pending_switch = null
	_pending_sign = false
	if _roads != null: _roads.set_traffic_light_preview(-1)
	_pending_feature = null
	_pressed_depot = null
	_pressed_fuel = null
	_pressed_house = null
	_pressed_snowman = null
	_pressed_garden = null
	_clear_door_hints()
	_cancel_feature()
	_action_before = {}
	if _toolbar != null:
		_toolbar.zoom_control().cancel_interaction()
		_toolbar.set_held(Toolbar.Action.NONE)
		_toolbar.update_remove(false, Vector2.ZERO)
	if _traffic != null and _traffic.dirty: _traffic.reconcile()
	if _selection_hint != null: _selection_hint.refresh()
	_schedule_save()


## Existing object currently carried by the finger, if it can be removed.
func _carried_object() -> Node2D:
	if _dragged_train != null: return _dragged_train
	if _dragged_car != null: return _dragged_car
	if _dragged_boat != null: return _dragged_boat
	if _feature_preview != null and _feature_original != null and _feature_resize_side == 0: return _feature_original
	if _dragged_cargo != null: return _dragged_cargo
	if _wagon_drag != null: return _wagon_drag
	if _station_preview != null and _moving_station != null: return _moving_station
	return null


## Dropped on the remove target: the object disappears; Zpět brings it back.
func _remove_carried() -> void:
	var target := _carried_object()
	if target != null and target == _feature_original and target.kind in ["parking", "fuel"] and target.occupied():
		# Parked cars keep their lot: it gently returns to where it stood.
		_cancel_feature()
		target.pose_cars()
		_clear_press()
		return
	if target != null and target == _feature_original and target.kind in ["depot", "bus_terminal"] and target.occupied():
		# Occupied infrastructure stays put and releases the rejected gesture.
		_cancel_feature()
		_clear_press()
		return
	var obstacle_edit := ObstacleEdit.NONE
	if target != null:
		if target == _moving_station:
			obstacle_edit = ObstacleEdit.GEOMETRY
		elif target == _feature_original:
			obstacle_edit = _feature_obstacle_edit(target.kind, target.creates_water)
	if target == _dragged_train:
		for car in target.cars:
			if car.load_item != null: _cargo.erase(car.load_item)
		target.modulate = Color.WHITE
		target.z_index = _train_drag_z
		target.hide()
		target.set_process(false)
		_trains.erase(target)
		_dragged_train = null
		_train_drag_before = {}
		_train_drag_poses.clear()
		_train_drag_plan.clear()
	elif target == _dragged_car:
		for seat in target.seats:
			if seat.load_item != null: _cargo.erase(seat.load_item)
		target.hide()
		_cars.erase(target)
		_traffic.forget_car(target)
		_dragged_car = null
		_car_drag_before = {}
		_car_drag_stall = {}
		_car_drag_parking = {}
	elif target == _dragged_boat:
		target.release_passenger_safely()
		target.held = false
		target.modulate = Color.WHITE
		target.hide()
		target.set_process(false)
		_boats.erase(target)
		_dragged_boat = null
		_boat_drag_before = {}
		_settle_boats()
	elif target == _feature_original:
		if target.kind == "warehouse" and _helpers != null: _helpers.cancel_station_visits(target)
		if target.kind in ["playground", "garden", "pier"] or target.is_house(): target.release_passengers()
		elif target.kind == "observatory" and _walks != null: _walks.gazing.leave_behind(target)
		for item in _cargo.duplicate():
			if item.get_parent() == target: _cargo.erase(item)
		_feature_original.modulate = Color.WHITE
		_feature_original.hide()
		_features.erase(_feature_original)
		if target.kind == "bus_terminal": _traffic.forget_offers()
		# Figures walking to the removed object stop where they stand.
		if _walks != null: _walks.reroute_feature(_feature_original)
		# A removed bridge, tunnel or level crossing changes what a footpath may
		# cross; the derived crossings are rebuilt from the remaining world.
		if target.kind in ["bridge", "tunnel", "crossing"]: _streams.refresh()
		_feature_original = null
		_cancel_feature()
	elif target == _dragged_cargo:
		if _drag_source_train != null: _drag_source_train.release_loading()
		if _drag_source_bus != null: _drag_source_bus.loading_holds = maxi(0, _drag_source_bus.loading_holds - 1)
		target.hide()
		_cargo.erase(target)
		_dragged_cargo = null
		_drag_parent = null
		_drag_source_train = null
		_drag_source_bus = null
	elif target == _wagon_drag:
		if target.load_item != null: _cargo.erase(target.load_item)
		_loose_wagons.erase(target)
		target.modulate = Color.WHITE
		target.hide()
		_wagon_drag = null
	elif target == _moving_station:
		if _helpers != null: _helpers.cancel_station_visits(target)
		for item in _cargo.duplicate():
			if item.get_parent() == target: _cargo.erase(item)
		_stations.erase(target)
		if _station == target: _station = _stations.back() if not _stations.is_empty() else null
		target.hide()
		# Figures walking to the removed station stop where they stand.
		if _walks != null: _walks.reroute_feature(target)
		_cancel_station_placement()
	_refresh_station_stops()
	_commit_object_action(obstacle_edit)
	_pop.play()
	_clear_press()


func _cancel_interaction(close_menus := true) -> void:
	_set_entrance_walkway()
	if _pending_feature != null and _pending_feature.kind == "playground": _pending_feature.cancel_play()
	if _vehicle_controls != null: _vehicle_controls.clear()
	if _placement_preview != null: _placement_preview.clear(true)
	if close_menus and _toolbar != null: _toolbar.close_menus()
	if _dragged_car != null:
		_dragged_car.restore_motion(_car_drag_before)
		_restore_car_parking(_dragged_car)
		_dragged_car.modulate = Color.WHITE
		_dragged_car = null
		_car_drag_stall = {}
		_car_drag_parking = {}
		_car_drag_before = {}
		_traffic.adopt_network()
	if _dragged_boat != null:
		_dragged_boat.restore_state(_boat_drag_before)
		_dragged_boat.held = false
		_dragged_boat.modulate = Color.WHITE
		_dragged_boat = null
		_boat_drag_before = {}
		_settle_boats()
	if _road_drawing:
		_road_drawing = false
		_road_start_end = {}
		var road_changed: bool = not _roads.preview.is_empty() or _roads.paths != _roads_before or _roads.forest != _forest_before or _roads.signs != _signs_before or _roads.traffic_lights != _traffic_lights_before
		_roads.targeted_ends = []
		_roads.join_marks = []
		_roads.preview = []
		_roads.clear_blockers()
		if _walkways != null: _walkways.set_preview_paths([])
		if road_changed:
			# Erasing drops the signs of a junction it cuts; a cancelled stroke keeps them.
			_roads.signs = _signs_before
			_roads.traffic_lights = _traffic_lights_before
			_roads.replace(_roads_before)
			_roads.set_forest(_forest_before)
			_traffic.restore_signal_states(_signal_states_before)
		else:
			_roads.queue_redraw()
		_road_points = PackedVector2Array()
		_aid_raw_points = PackedVector2Array()
		_roads_before = []
		_signal_states_before = {}
	if _walking_draw:
		_walking_draw = false
		_walkways.set_preview(PackedVector2Array())
		_walk_crossing_plan = {}
		if _walk_erase_changed: _walkways.replace(_walks_before)
		_walk_points = PackedVector2Array()
		_walk_tied = Vector2.INF
		_walk_erase_changed = false
		_walks_before = []
	if _streaming:
		_streaming = false
		_streams.preview = PackedVector2Array()
		_streams.clear_lake_preview()
		_streams.lakes = _lakes_before.duplicate()
		_streams.pools = _pools_before.duplicate()
		_streams.replace(_streams_before)
		# Restoring an erased lake must rebuild the walk graph and reroute walkers,
		# exactly like a finished water edit.
		if _walkways != null: _walkways.refresh()
		if _walks != null: _walks.reroute_all()
		_stream_points = PackedVector2Array()
		_streams_before = []
		_lakes_before = []
		_pools_before = []
	if _painting:
		_landscape.cells = _terrain_before
		_terrain_before = {}
		_painting = false
		queue_redraw()
	if _dragged_train != null:
		_dragged_train.modulate = Color.WHITE
		_dragged_train.z_index = _train_drag_z
		_dragged_train.restore_motion(_train_drag_before)
		_dragged_train.set_process(_train_drag_processing)
		_dragged_train = null
		_train_drag_before = {}
		_train_drag_poses.clear()
		_train_drag_plan.clear()
		_refresh_station_stops()
	_cancel_drawing()
	if _wagon_drag != null:
		_wagon_drag.modulate = Color.WHITE
		_wagon_drag = null
		if not _action_before.is_empty(): HistoryState.apply(self, _action_before)
	if _dragged_cargo != null:
		if _drag_parent is Boat:
			# The seat may be taken meanwhile: another free one, or else the pier or the ground.
			_drag_parent.return_passenger(_dragged_cargo, _drag_seat)
		elif "load_item" in _drag_parent and _drag_parent.load_item != null:
			# Original seat/wagon became occupied during drag: never overwrite it.
			var placed_safe := false
			var vehicle = _drag_parent.get_parent()
			if vehicle is RoadCar:
				for alt in vehicle.seats:
					if alt.load_item == null and (_dragged_cargo.character_kind.is_empty() == (vehicle.kind == RoadKind.TRUCK)):
						alt.load_item = _dragged_cargo
						_dragged_cargo.place(alt, Vector2.ZERO, false)
						placed_safe = true
						break
			if not placed_safe and _dragged_cargo.character_kind.is_empty():
				for feature in _features:
					if feature.kind != "warehouse": continue
					var slot = feature.nearest_free_slot(_dragged_cargo.global_position)
					if slot != null and feature.to_global(slot).distance_to(_drag_parent.global_position) < 140.0:
						_dragged_cargo.place(feature, slot, false)
						placed_safe = true
						break
			if not placed_safe:
				_dragged_cargo.place(_cargo_layer, _cargo_layer.to_local(_dragged_cargo.global_position), false)
		else:
			var from_playground: bool = "kind" in _drag_parent and _drag_parent.kind in ["playground", "garden"]
			_dragged_cargo.place(_drag_parent, _drag_local_pos, not from_playground)
			if from_playground: _drag_parent.refresh()
			if "load_item" in _drag_parent:
				_drag_parent.load_item = _dragged_cargo
		if _drag_source_train != null:
			_drag_source_train.release_loading()
		if _drag_source_bus != null: _drag_source_bus.loading_holds = maxi(0, _drag_source_bus.loading_holds - 1)
		_dragged_cargo = null
		_drag_parent = null
		_drag_source_train = null
		_drag_source_bus = null
	_clear_press()


# --- Mřížka, silnice, značky a auta -------------------------------------------

func _grid_point(point: Vector2) -> Vector2:
	return (point / grid_step).round() * grid_step


## Keep direction changes while collapsing long straight runs, including sparse input.
func _grid_append(points: PackedVector2Array, target: Vector2) -> void:
	BuildingAids.grid_append(points, target, _aid_stroke_grid_mode)


## A nearby off-grid connection must not double back through the rounded tip.
func _grid_connect_end(points: PackedVector2Array, target: Vector2) -> void:
	BuildingAids.grid_connect_end(points, target, _aid_stroke_grid_mode)


## Moves the grid cursor toward the finger and appends every node it passes to `points`, so that avoiding changing rows on small
## movements around a cell boundary holds for every direction. Stops early at `limit` points.
func _aid_grid_advance(points: PackedVector2Array, point: Vector2, limit: int) -> void:
	var diagonals := _aid_stroke_grid_mode == 2
	var trail := BuildingAids.grid_trail_direction(_aid_raw_points, point, grid_step * 0.6) if diagonals else Vector2.ZERO
	if points.size() >= limit: return
	for i in BuildingAids.GRID_MAX_STEPS if diagonals else 1:
		var next := _grid_step_toward(_aid_grid_cursor, point, _grid_last_direction(points), trail)
		if next.is_equal_approx(_aid_grid_cursor): break
		_aid_grid_cursor = next
		_grid_append(points, next)
		if points.size() >= limit: return
	# A start that is not on the grid (a joined end) is led to the cursor, but not before the cursor has moved: a first small
	# movement must not lay a stub back to the start's own node.
	if not _grid_stub_back(points, _aid_grid_cursor): _grid_append(points, _aid_grid_cursor)


## Whether leading a lone off-grid start to `cursor` would only lay a stub back to the node the start belongs to.
func _grid_stub_back(points: PackedVector2Array, cursor: Vector2) -> bool:
	return points.size() == 1 and not points[0].is_equal_approx(cursor) and cursor.is_equal_approx(_grid_point(points[0]))


## The unit direction of the last segment of `points`, or ZERO.
func _grid_last_direction(points: PackedVector2Array) -> Vector2:
	return (points[-1] - points[-2]).normalized() if points.size() >= 2 else Vector2.ZERO


## The grid cell that `cursor` moves to for `point`: see BuildingAids.grid_step_toward. `prev_dir` is the last laid direction and
## `trail_dir` the finger's own recent one; both only matter with 45° diagonals.
func _grid_step_toward(cursor: Vector2, point: Vector2, prev_dir := Vector2.ZERO, trail_dir := Vector2.ZERO) -> Vector2:
	return BuildingAids.grid_step_toward(cursor, point, grid_step, _aid_stroke_grid_mode, prev_dir, trail_dir)


## The nearest committed junction node within `radius` of `point`: a node with at least three committed ports, or a
## bent two-port corner. Empty when there is none. A straight two-port seam is no junction to prefer. With
## `road` given, only nodes that road itself passes through qualify.
func _committed_junction_near(point: Vector2, radius: float, road := -1) -> Dictionary:
	var best := radius
	var result: Dictionary = {}
	for node in _roads.network.nodes:
		var distance: float = node.position.distance_to(point)
		if distance > best: continue
		var committed: Array = node.ports.filter(func(port): return _roads.network.edges[port.edge].road < _roads.paths.size())
		if road >= 0 and not committed.any(func(port): return _roads.network.edges[port.edge].road == road): continue
		if committed.size() < 2: continue
		if committed.size() == 2:
			var axes := _junction_axes(node, committed)
			if axes.size() == 2 and absf(axes[0].dot(axes[1])) >= 0.866: continue
		best = distance
		result = {"position": node.position}
	return result


## The directions the committed arms of `node` leave it by, one per port in `committed`.
func _junction_axes(node: Dictionary, committed: Array) -> Array:
	var axes: Array = []
	for port in committed:
		var edge: Dictionary = _roads.network.edges[port.edge]
		var at: float = edge.start if port.direction > 0 else edge.end
		var look: float = minf(48.0, edge.length * 0.5) * port.direction
		var curve: Curve2D = _roads.network.curves[edge.road]
		axes.append((curve.sample_baked(at + look) - node.position).normalized())
	return axes


## Whether `point` lies on a committed road, within `tolerance`.
func _on_committed_road(point: Vector2, tolerance: float) -> bool:
	return _roads.network.near(point, tolerance, -1, _roads.paths.size())


## The distance from `point` to committed road `road` (INF when the road is gone).
func _distance_to_road(point: Vector2, road: int) -> float:
	if road < 0 or road >= _roads.network.road_segments.size(): return INF
	var best := INF
	for id in _roads.network.road_segments[road]:
		var segment: Dictionary = _roads.network.segments[id]
		best = minf(best, Geometry2D.get_closest_point_to_segment(point, segment.a, segment.b).distance_to(point))
	return best


## The closest point of committed road `road` to `point`, as {"position", "distance"}, or empty when the road is gone.
func _project_onto_road(point: Vector2, road: int) -> Dictionary:
	if road < 0 or road >= _roads.network.road_segments.size(): return {}
	var best := INF
	var at := point
	for id in _roads.network.road_segments[road]:
		var segment: Dictionary = _roads.network.segments[id]
		var closest := Geometry2D.get_closest_point_to_segment(point, segment.a, segment.b)
		var distance := closest.distance_to(point)
		if distance < best:
			best = distance
			at = closest
	return {"position": at, "distance": best}


## The perpendicular distance from `point` to the line through `a` and `b`.
static func _line_distance(point: Vector2, a: Vector2, b: Vector2) -> float:
	var delta := b - a
	return absf(delta.normalized().cross(point - a)) if delta.length_squared() > 0.0001 else point.distance_to(a)


## Where the grid stroke should end on the road: the clean grid intersection, never the raw finger projection.
## `tied` is the plain snap of `raw_end`. A last point already on a road stays there; otherwise the last grid
## segment is run on (or a step back) to meet the road it crosses, so off-grid roads and an early release
## before the grid cursor steps still join at a right angle.
func _grid_end_target(points: PackedVector2Array, raw_end: Vector2, radius: float, tied: Vector2) -> Vector2:
	# A railway-crossing snap is never overridden by a road: the crossing connection must see the tied point.
	if not _on_committed_road(tied, 0.5) and not _roads.crossing_snap(tied, 0.5).is_empty():
		return tied
	# Without a committed-road snap at the finger there is nothing to align to: keep the grid tip untouched.
	# Searching back along the last segment here would chop a road the stroke already crossed to a T-junction.
	var road_hit: Dictionary = _roads.snap_hit(raw_end, radius)
	if road_hit.is_empty(): return points[-1]
	var snapped_road: int = road_hit.road
	if points.size() >= 2 and _distance_to_road(points[-1], snapped_road) <= 1.0:
		var junction := _committed_junction_near(raw_end, grid_step * 0.48, snapped_road)
		if not junction.is_empty() and _line_distance(junction.position, points[-2], points[-1]) <= 1.0:
			return junction.position
		return points[-1]
	if points.size() >= 2:
		var crossing := _grid_line_intersection(points, raw_end, radius, snapped_road)
		if not crossing.is_empty():
			var at: Vector2 = crossing.position
			var junction := _committed_junction_near(at, grid_step * 0.48, snapped_road)
			if not junction.is_empty() and _line_distance(junction.position, points[-2], points[-1]) <= 1.0:
				at = junction.position
			return at
	if points.size() == 1:
		var projected := _project_onto_road(_grid_point(raw_end), snapped_road)
		if not projected.is_empty() and projected.position.distance_to(points[0]) > 1.0 and projected.position.distance_to(raw_end) <= grid_step * 0.55:
			return projected.position
		var junction := _committed_junction_near(raw_end, grid_step * 0.48, snapped_road)
		if not junction.is_empty() and junction.position.distance_to(points[0]) > 1.0:
			return junction.position
	return tied


## The intersection of the last grid segment's line with committed road `road`, extended forward up to
## `maxf(radius, grid_step * 0.75)` past the last point and back along the segment by up to a step.
## The candidate nearest `raw_end` within that reach wins (behind the last point only within `radius`, so an
## already-crossed arm is never chopped back); empty when the line meets no such road there.
func _grid_line_intersection(points: PackedVector2Array, raw_end: Vector2, radius: float, road: int) -> Dictionary:
	var a := points[-2]
	var b := points[-1]
	var delta := b - a
	if delta.length_squared() < 0.0001: return {}
	var direction := delta.normalized()
	var last_len := delta.length()
	var reach := maxf(radius, grid_step * 0.75)
	var t_min := last_len - minf(last_len, grid_step)
	var t_max := last_len + reach
	var line_start := a + direction * t_min
	var line_end := a + direction * t_max
	var best := reach
	var result: Dictionary = {}
	var low := line_start.min(line_end).min(raw_end) - Vector2.ONE * reach
	var high := line_start.max(line_end).max(raw_end) + Vector2.ONE * reach
	for id in _roads.network.candidates(low, high):
		var segment: Dictionary = _roads.network.segments[id]
		if segment.road != road: continue
		var candidate := Vector2.ZERO
		var at = Geometry2D.segment_intersects_segment(line_start, line_end, segment.a, segment.b)
		if at != null:
			candidate = at
		else:
			var segment_dir: Vector2 = (segment.b - segment.a).normalized()
			if segment_dir.is_zero_approx() or absf(direction.dot(segment_dir)) < 0.999: continue
			if _line_distance(segment.a, a, b) > 1.0: continue
			candidate = a + direction * clampf((raw_end - a).dot(direction), t_min, t_max)
			if Geometry2D.get_closest_point_to_segment(candidate, segment.a, segment.b).distance_to(candidate) > 0.5: continue
		var distance := candidate.distance_to(raw_end)
		var limit := radius if (candidate - a).dot(direction) < last_len else reach
		if distance <= limit and distance <= best:
			best = distance
			result = {"position": candidate}
	return result


## Whether `anchor` already sits on a committed junction node (on its host road when it carries one).
func _anchor_at_junction(anchor: Dictionary) -> bool:
	return not _committed_junction_near(anchor.position, 1.0, int(anchor.get("road", -1))).is_empty()


## A join anchor on a road, moved onto the grid line or node through it when one lies within reach on the same
## road: the nearest of the anchor's grid node projected on its host road and that road's crossings of the grid
## lines through the node (with the 45° diagonals too in 45° mode). The anchor itself wins when it already lies
## on a grid line crossing. Only the host road (the anchor's own, or the road at its position) is ever used, so
## a neighbouring parallel road can never steal the anchor.
func _grid_aligned_anchor(anchor: Dictionary) -> Vector2:
	var pos: Vector2 = anchor.position
	var host: int = int(anchor.get("road", -1))
	if host < 0 or host >= _roads.paths.size():
		var at_pos: Dictionary = _roads.snap_hit(pos, 2.0)
		if at_pos.is_empty(): return pos
		host = at_pos.road
	var reach := grid_step * 0.55
	var node := _grid_point(pos)
	var best := pos
	var best_distance := INF
	var candidates: Array = []
	if _distance_to_road(node, host) <= 1.0: candidates.append(node)
	var projected := _project_onto_road(node, host)
	if not projected.is_empty(): candidates.append(projected.position)
	var lines: Array = [
		[Vector2(node.x, pos.y - reach), Vector2(node.x, pos.y + reach)],
		[Vector2(pos.x - reach, node.y), Vector2(pos.x + reach, node.y)],
	]
	if _aid_stroke_grid_mode == 2:
		var extent := reach * 2.0
		lines.append([node - Vector2(1, 1).normalized() * extent, node + Vector2(1, 1).normalized() * extent])
		lines.append([node - Vector2(1, -1).normalized() * extent, node + Vector2(1, -1).normalized() * extent])
		# The diagonals through the neighbouring grid nodes too: the anchor's own rounded node can miss a valid
		# 45° line one cell over (e.g. x + y = 840 for an anchor at (418, 418) rounding to (360, 360)).
		for shift in [-grid_step, grid_step]:
			var down_right := node + Vector2(shift * 0.5, -shift * 0.5)
			lines.append([down_right - Vector2(1, 1).normalized() * extent, down_right + Vector2(1, 1).normalized() * extent])
			var up_right := node + Vector2(shift * 0.5, shift * 0.5)
			lines.append([up_right - Vector2(1, -1).normalized() * extent, up_right + Vector2(1, -1).normalized() * extent])
	for id in _roads.network.road_segments[host]:
		var segment: Dictionary = _roads.network.segments[id]
		for line in lines:
			var at = Geometry2D.segment_intersects_segment(line[0], line[1], segment.a, segment.b)
			if at != null: candidates.append(at)
	for candidate in candidates:
		var distance: float = pos.distance_to(candidate)
		if distance <= reach and distance < best_distance:
			best = candidate
			best_distance = distance
	return best


func _update_road(point: Vector2) -> void:
	if _tool == Toolbar.Action.ROAD_ERASE:
		_roads.erase(_road_last, point, maxf(64, _screen_radius(24)))
		_road_last = point
		return
	_aid_raw_end = point
	if _aid_stroke_grid:
		var raw_before := _aid_raw_points.size()
		_append_raw_point(point)
		# The finger walked its own path back to the start: the grid road starts over too, so no loop or footpath is left behind.
		if raw_before >= 2 and _aid_raw_points.size() <= 1:
			_road_points = PackedVector2Array([_road_points[0]])
			_aid_grid_cursor = _grid_point(_road_points[0])
		var grid_length := Streams.length(_road_points)
		_aid_grid_advance(_road_points, point, Roads.MAX_POINTS)
		# Walking back shortens the grid path: the finger's own path is cut back to where the road now ends.
		if Streams.length(_road_points) < grid_length - 0.01: _trim_raw_to(_road_points[-1])
		if _road_points.size() >= Roads.MAX_POINTS: _road_overflow = true
	elif _road_points[-1].distance_to(point) >= 8:
		if _road_points.size() >= Roads.MAX_POINTS: _road_overflow = true
		else: _road_points.append(point)
	var stroke := _road_plan(false)
	var pieces: Array = stroke.pieces
	var valid := _road_pieces_valid(pieces) and not pieces.any(func(piece): return _deck_crosses_pond(piece.points, "road"))
	_roads.show_blockers({"zones": [], "spots": []} if valid else _roads.find_blockers(pieces))
	# A stroke that only rides existing roadway has no new piece: the road network is left alone and only the footpaths move.
	if not pieces.is_empty() or not _roads.preview.is_empty():
		_roads.set_preview(pieces.map(func(piece): return piece.points), valid)
	# Footpaths beside the stroke are only previewed here; they are laid down on release, with the road.
	_walkways.set_preview_paths(_road_sidewalks(stroke, valid), true)


func _road_end_radius() -> float:
	var radius := maxf(56, _screen_radius(44))
	# On the grid a free end must not steal a stroke begun or ended at the neighbouring grid node when zoomed out.
	if _aid_stroke_grid: radius = minf(radius, grid_step * 0.48)
	return radius


## Same pieces for preview and release, as {"pieces", "ridden"}. Dead ends attract more than road sides;
## parts of the stroke on existing roadway are ridden, not built again.
func _road_plan(_final: bool) -> Dictionary:
	# A stroke that has not left (or walked back to) its press spot lays nothing, even when the start snapped to a nearby free end.
	if _aid_stroke_grid and _aid_raw_points.size() <= 1 and _aid_raw_end.distance_to(_aid_raw_start) < 24.0:
		_roads.targeted_ends = [_road_start_end] if not _road_start_end.is_empty() else []
		_roads.join_marks = []
		return {"pieces": [], "ridden": [], "closed": false}
	var stroke := _plan_road_points(_road_points, _aid_stroke_grid, _aid_raw_end if _aid_stroke_grid else _road_points[-1], _aid_raw_start if _aid_stroke_grid else _road_points[0])
	if _aid_stroke_grid and _tool == Toolbar.Action.ROAD and _toolbar.sidewalk_mode > 0 and _aid_raw_points.size() >= 2:
		stroke = _riding_stroke(stroke)
	var marks: Array = []
	var targeted: Array = []
	var start_became_join := false
	for piece in stroke.pieces:
		for anchor in [piece.start, piece.end]:
			if anchor.get("kind") == "end": targeted.append(anchor)
			elif anchor.get("kind") == "join":
				marks.append(anchor.position)
				if not _road_start_end.is_empty() and anchor.position.is_equal_approx(_road_start_end.position): start_became_join = true
	# A pressed dead end the piece turned into a corner join shows only the join mark, not a free-end ring too.
	if not _road_start_end.is_empty() and not stroke.get("closed", false) and not start_became_join:
		targeted.append(_road_start_end)
	_roads.targeted_ends = targeted
	_roads.join_marks = marks
	return stroke


## Plans one stroke from `source` points, as `_road_plan` does for the grid path or for the finger's own path.
func _plan_road_points(source: PackedVector2Array, on_grid: bool, raw_end: Vector2, raw_start: Vector2) -> Dictionary:
	var radius := maxf(34, _screen_radius(24))
	var points := source.duplicate()
	var start: Dictionary = _road_start_end
	var end: Dictionary = {}
	var closed := points.size() > 3 and Streams.length(points) > 200 and raw_end.distance_to(raw_start) < _screen_radius(18)
	if closed:
		start = {}
		points[-1] = points[0]
	elif points.size() >= 2 or on_grid:
		end = _roads.free_end(raw_end, _road_end_radius(), start)
		var tied: Vector2 = end.position if not end.is_empty() else _roads.snap(raw_end, radius)
		if on_grid:
			_grid_connect_end(points, tied if not end.is_empty() else _grid_end_target(points, raw_end, radius, tied))
		else: points[-1] = tied
	# Only a footpath aid makes a stroke ride an existing road; without it the road is split as it always was.
	var riding := _tool == Toolbar.Action.ROAD and _toolbar.sidewalk_mode > 0
	var stroke: Dictionary = _roads.plan_stroke(_roads.connect_crossings(points, radius), start, end, closed, riding, on_grid)
	stroke["closed"] = closed
	return stroke


## On the grid a stroke along a slanted road would become right-angled steps that no longer ride it. The finger's own path is
## planned instead wherever it rides an existing road, so the road keeps its direction. A stroke that rides and builds (hybrid)
## keeps its riding from the finger's path, and each new piece is laid along the grid between its own ends. `grid` is the plan
## from the grid path, which is used wherever the finger's path rides nothing.
func _riding_stroke(grid: Dictionary) -> Dictionary:
	var raw_points := _aid_raw_points.duplicate()
	if not raw_points[-1].is_equal_approx(_aid_raw_end): raw_points.append(_aid_raw_end)
	var start_anchor: Vector2 = _road_start_end.position if not _road_start_end.is_empty() else _roads.snap(_aid_raw_start, maxf(34, _screen_radius(24)))
	raw_points[0] = start_anchor
	# Cheap first: a path with no point near a road cannot ride one, so the grid plan stands.
	var near_road := false
	for point in raw_points:
		if _roads.near_road(point, Roads.CORRIDOR):
			near_road = true
			break
	if not near_road: return grid
	var raw := _plan_road_points(raw_points, false, raw_points[-1], raw_points[0])
	if raw.ridden.is_empty(): return grid
	if raw.pieces.is_empty(): return raw
	var pieces: Array = []
	for i in raw.pieces.size(): pieces.append_array(_grid_piece(raw.pieces[i], i == raw.pieces.size() - 1))
	return {"pieces": pieces, "ridden": raw.ridden, "closed": raw.get("closed", false)}


## A new piece of the finger's path laid along the grid. A start or end that joins a road is the road's own point,
## aligned onto the grid line or node through it when one lies within reach on that road. A free end is put on the
## grid cell the finger is in (`is_last`, the stroke's end) or the one the piece reached, never where the finger
## was released off the grid.
func _grid_piece(piece_in: Dictionary, is_last: bool) -> Array:
	var piece := piece_in.duplicate()
	piece.points = piece.points.duplicate()
	# An anchor already snapped onto a committed junction stays there: aligning it to a grid line would fork a
	# second junction beside the existing one instead of extending it.
	if not piece.start.is_empty() and piece.start.get("kind") == "join" and not _anchor_at_junction(piece.start):
		piece.start = piece.start.duplicate()
		piece.start.position = _grid_aligned_anchor(piece.start)
		piece.points[0] = piece.start.position
	if not piece.end.is_empty() and piece.end.get("kind") == "join" and not _anchor_at_junction(piece.end):
		piece.end = piece.end.duplicate()
		piece.end.position = _grid_aligned_anchor(piece.end)
		piece.points[-1] = piece.end.position
	var cursor := _grid_point(piece.points[0])
	var points := PackedVector2Array([piece.points[0] if not piece.start.is_empty() else cursor])
	for k in range(1, piece.points.size() - 1):
		# Several steps may be due for one finger point, as in a stroke; each node passed is laid.
		var trail := BuildingAids.grid_trail_direction(piece.points, piece.points[k], grid_step * 0.6, k) if _aid_stroke_grid_mode == 2 else Vector2.ZERO
		for step in BuildingAids.GRID_MAX_STEPS if _aid_stroke_grid_mode == 2 else 1:
			var next := _grid_step_toward(cursor, piece.points[k], _grid_last_direction(points), trail)
			if next.is_equal_approx(cursor): break
			cursor = next
			_grid_append(points, cursor)
		# An anchor off the grid is led to the cursor once the cursor has moved.
		if not _grid_stub_back(points, cursor): _grid_append(points, cursor)
	if not piece.end.is_empty():
		_grid_connect_end(points, piece.points[-1])
	else:
		_grid_append(points, _aid_grid_cursor if is_last else cursor)
	var planned: Array = _roads.plan(points, piece.start, piece.end, false, true)
	if not planned.is_empty(): return planned
	# A free end too short to reach another grid node leaves no piece; an anchored one keeps its own path.
	return [] if piece.end.is_empty() else [piece]


## Appends the finger's point to its own path. A finger that walks back along that path takes it back: while the point lies
## within reach of the last segment and behind its end, the end is cut back to where the finger is, and a segment it has walked
## back over entirely is dropped.
func _append_raw_point(point: Vector2) -> void:
	while _aid_raw_points.size() >= 2:
		var a := _aid_raw_points[-2]
		var b := _aid_raw_points[-1]
		var along := b - a
		var length_squared := along.length_squared()
		if length_squared < 0.0001:
			_aid_raw_points.resize(_aid_raw_points.size() - 1)
			continue
		var foot := a + along * clampf((point - a).dot(along) / length_squared, 0.0, 1.0)
		if point.distance_to(foot) > 24.0 or (point - b).dot(along) >= 0.0: break
		if foot.distance_to(a) > 8.0:
			_aid_raw_points[-1] = foot
			return
		_aid_raw_points.resize(_aid_raw_points.size() - 1)
	if _aid_raw_points.size() < Roads.MAX_POINTS and (_aid_raw_points.is_empty() or _aid_raw_points[-1].distance_to(point) >= 8.0):
		_aid_raw_points.append(point)


## Cuts the finger's own path back to its point nearest `target`, where the grid road now ends. The newest point is the finger
## itself and is never the cut, so what remains is always an earlier part of the path the finger walked.
func _trim_raw_to(target: Vector2) -> void:
	var best := -1
	var best_distance := INF
	for k in range(0, _aid_raw_points.size() - 1):
		var distance := _aid_raw_points[k].distance_to(target)
		if distance < best_distance:
			best_distance = distance
			best = k
	if best >= 0: _aid_raw_points.resize(best + 1)


## The footpaths beside a stroke: beside its new pieces and beside the stretches that ride an existing road, planned together
## so that they join at the ends. Empty unless the road is valid and the sidewalk aid is on for the road tool.
func _road_sidewalks(stroke: Dictionary, valid: bool) -> Array:
	if not valid or _tool != Toolbar.Action.ROAD or _toolbar.sidewalk_mode <= 0: return []
	var parts: Array = stroke.pieces + stroke.ridden
	if parts.is_empty(): return []
	return RoadSidewalks.plan(self, parts, _toolbar.sidewalk_mode)


func _road_pieces_valid(pieces: Array) -> bool:
	return not _road_overflow and _roads.can_plan(pieces)


func _finish_road() -> void:
	if _tool in [Toolbar.Action.ROAD, Toolbar.Action.FOREST_ROAD]:
		_finish_deck_edit(_finish_road_stroke)
	else:
		_finish_road_stroke()


func _finish_road_stroke() -> void:
	var valid := true
	var over_pond := false
	var pieces: Array = []
	var sidewalks: Array = []
	if _tool in [Toolbar.Action.ROAD, Toolbar.Action.FOREST_ROAD]:
		var stroke := _road_plan(true)
		pieces = stroke.pieces
		over_pond = pieces.any(func(piece): return _deck_crosses_pond(piece.points, "road"))
		valid = _road_pieces_valid(pieces) and not over_pond
		# Planned against the roads as they were before this stroke, exactly like the preview.
		sidewalks = _road_sidewalks(stroke, valid)
		if valid:
			for piece in pieces:
				_roads.commit(piece.points, piece.start, piece.end)
				if _tool == Toolbar.Action.FOREST_ROAD: _roads.add_forest(piece.points)
	# A stroke that only rides existing roadway adds no piece: the road network, its junctions, signs and cars stay as they are.
	# Erasing always changes the roads in place, so it always rebuilds them.
	var road_changed: bool = _tool not in [Toolbar.Action.ROAD, Toolbar.Action.FOREST_ROAD] or not pieces.is_empty() or not _roads.preview.is_empty()
	_road_drawing = false
	_road_start_end = {}
	_roads.targeted_ends = []
	_roads.join_marks = []
	_roads.preview = []
	_walkways.set_preview_paths([])
	if road_changed: _roads.refresh()
	# The footpaths join the road in the same history step: one Undo removes both, one Redo restores both.
	if not sidewalks.is_empty():
		_walkways.paths.append_array(sidewalks)
		_walkways.refresh()
	if road_changed: _traffic.reconcile()
	_road_points = PackedVector2Array()
	_aid_raw_points = PackedVector2Array()
	_roads_before = []
	_signal_states_before = {}
	if valid:
		_roads.clear_blockers()
		# Nothing new laid (a stroke that rides a road with footpaths already there) is no step to undo.
		if road_changed or not sidewalks.is_empty(): _commit_object_action(ObstacleEdit.CLEARANCE)
	elif over_pond:
		_toolbar.show_play_notice_key(ROAD_POND_NOTICE)
	else:
		# Keep the obstacle lit for a moment so the child sees what is in the way.
		_roads.show_blockers(_roads.find_blockers(pieces), 2.0)
		_toolbar.show_play_notice_key("Silnici blokuje červeně označená překážka." if _roads.has_blockers() else "Silnice potřebuje širší oblouk nebo volné místo mimo stavby, tunely a souběžné koleje.")


## Tracks the junction under `point` for the traffic light preview: the
## nearest junction of three or more arms within reach, or none.
func _update_traffic_light_preview(point: Vector2) -> void:
	var node: int = _roads.TrafficLights.junction_at(_roads.network, point, maxf(40.0, _screen_radius(36)))
	_roads.set_traffic_light_preview(node)


## A tap of a sign tool: only the point of a junction of three or more roads
## takes a sign. Each change is one step of undo.
func _apply_sign(point: Vector2) -> void:
	if _tool == Toolbar.Action.TRAFFIC_LIGHT:
		_apply_traffic_light(point)
		return
	var node: int = _roads.Signs.junction_at(_roads.network, point, maxf(40, _screen_radius(36)))
	if node < 0:
		_toolbar.show_play_notice_key("Značku dej na křižovatku – ťukni na světlé kolečko.")
		return
	if not _roads.apply_sign(node, Toolbar.SIGN_ACTIONS[_tool]):
		if _roads.sign_rejection == "no_room": _toolbar.show_play_notice_key("Na mostě tu pro značku není místo.")
		return
	_commit_object_action()


## A tap of the traffic light tool: a supported junction gains its signals
## as one undo step; anything else pulses red there and hints by its source key.
func _apply_traffic_light(point: Vector2) -> void:
	var node: int = _roads.TrafficLights.junction_at(_roads.network, point, maxf(40.0, _screen_radius(36)))
	var res: Dictionary = _roads.apply_traffic_light(node, false)
	if res.changed:
		_clack.play()
		_commit_object_action()
		return
	var at: Vector2 = _roads.network.nodes[node].position if node >= 0 else point
	_roads.show_traffic_light_rejection(at)
	var notices := {
		"not_junction": "Semafor dej na tříramennou nebo čtyřramennou křižovatku.",
		"too_many_arms": "Na křižovatku s více než čtyřmi rameny semafor nepatří.",
		"no_room": "Na mostě tu pro semafor není místo.",
		"degenerate": "Silnice v této křižovatce jsou příliš blízko u sebe pro semafor.",
		"already_present": "Na téhle křižovatce už semafor je.",
		"limit": "V krajině už je nejvyšší počet semaforů.",
	}
	_toolbar.show_play_notice_key(str(notices.get(res.get("reason", "not_junction"), notices["not_junction"])))


## Tracks the tap for the signal placement preview: the signal at the
## proposed post with an arrow of the direction it would be valid
## for, red where the place is refused (rail_signals.gd proposal).
func _update_signal_preview(point: Vector2) -> void:
	_signal_preview = _rail_signals.proposal(point)
	_placement_point = point
	_snap_hints.set_meta("shown", true)
	_snap_hints.queue_redraw()


## A tap of the signal tool beside a track: places the signal there
## as one Undo step (it stays on the tool for the next one).
func _apply_signal_placement(point: Vector2) -> void:
	var res: Dictionary = _rail_signals.place(point)
	_placing_signal = false
	_signal_preview = {}
	_snap_hints.set_meta("shown", false)
	if res.changed:
		_clack.play()
		_commit_object_action()
		world_state.notify_edited()
		return
	var notices := {
		"track": "Návěstidlo dej těsně vedle koleje – na tu stranu, odkud vlak přijíždí.",
		"limit": "V krajině už je nejvyšší počet návěstidel.",
		"switch": "Návěstidlo nepatří těsně k výhybce.",
		"tunnel": "V tunelu návěstidlo nepatří.",
		"crossing": "Návěstidlo nepatří těsně k přejezdu.",
		"road": "Návěstidlo nestojí na silnici.",
		"building": "Tady stojí stavba – návěstidlo patří vedle koleje.",
		"water": "Návěstidlo nestojí ve vodě.",
		"signal": "Tady už návěstidlo je.",
	}
	_toolbar.show_play_notice_key(str(notices.get(str(res.get("reason", "track")), notices["track"])))


## The placed signals with their live aspect and arm animation
## (BatchCanvas, like the road signal overlay): the lamp follows the
## aspect, the arm eases over 0.4 s of simulation time.
func _draw_rail_signals() -> void:
	if _rail_signal_overlay == null: return
	if get_viewport().canvas_cull_mask & _rail_signal_overlay.visibility_layer == 0: return
	var canvas := BatchCanvas.new(_rail_signal_overlay)
	var winter: bool = _season == "winter"
	for mark in world_state.rail_signal_marks:
		var live: Dictionary = world_state.rail_signal_aspects.get(int(mark.uid), {"green": false, "from_green": false, "changed_at": -10.0})
		RailSignalArt.draw_signal(canvas, mark, RailSignalArt.arm_t(live, world_state.rail_signal_clock), winter, world_state.lights_on)
	canvas.finish()


func _road_car_at(point: Vector2) -> Node2D:
	var nearest: Node2D
	var best := INF
	for car in _cars:
		var distance: float = car.position.distance_to(point)
		var hit: bool = distance < _screen_radius(24) + car.body_half_length() - RoadCar.HALF_LENGTH
		if car.kind == RoadKind.TRUCK: hit = hit or Rect2(-29, -13, 58, 26).has_point(car.to_local(point))
		if distance < best and hit:
			best = distance
			nearest = car
	return nearest


func _place_car(point: Vector2) -> void:
	var plan := _car_placement(point)
	if not plan.valid:
		_update_placement_preview(point)
		_placement_preview.reject()
		_toolbar.show_play_notice_key("V krajině už je 32 aut." if plan.reason == "limit_world" else "Auto polož na volný úsek silnice mimo křižovatku a přejezd.")
		return
	var at: Dictionary = plan.destination
	var car := RoadCar.new()
	car.kind = Toolbar.ROAD_VEHICLES.get(_tool, "car")
	car.world = self
	car.color = TRAIN_COLORS[_cars.size() % TRAIN_COLORS.size()]
	car.road = at.road
	car.offset = at.offset
	car.direction = at.direction
	car.choice = randi_range(0, 2147483646)
	add_child(car)
	_cars.append(car)
	_traffic.adopt_network()
	_pop.play()
	_commit_object_action()
	_return_to_hand()


func _update_car_drag(point: Vector2) -> void:
	var target := point + _car_drag_offset
	_car_drag_stall = _stall_for(target, _dragged_car)
	if not _car_drag_stall.is_empty():
		var pose: Dictionary = _car_drag_stall.lot.stall_pose(_car_drag_stall.slot)
		_car_drag_pose = {}
		_dragged_car.position = pose.position
		_dragged_car.rotation = pose.rotation
		_dragged_car.modulate = Color(1, 1, 1, 0.8)
		_dragged_car.queue_redraw()
		return
	_car_drag_pose = _traffic.place(target, _screen_radius(48), _dragged_car)
	_dragged_car.position = _car_drag_pose.get("position", target)
	if not _car_drag_pose.is_empty(): _dragged_car.rotation = _car_drag_pose.rotation
	_dragged_car.modulate = Color(1, 1, 1, 0.65) if not _car_drag_pose.is_empty() else Color(1, 0.5, 0.4, 0.65)
	_dragged_car.queue_redraw()


## A free stall near the carried car; only ordinary cars park, buses stay on the road.
func _stall_for(point: Vector2, car: Node2D) -> Dictionary:
	if car.kind != "car": return {}
	var best := {}
	var reach := maxf(34.0, _screen_radius(30))
	for feature in _features:
		if feature.kind not in ["parking", "fuel"]: continue
		var slot: int = feature.nearest_stall(point, reach, car)
		if slot < 0: continue
		reach = feature.to_local(point).distance_to(feature.stall_center(slot))
		best = {"lot": feature, "slot": slot}
	return best


func _restore_car_parking(car: Node2D) -> void:
	if _car_drag_parking.is_empty() or not _car_drag_parking.lot in _features: return
	car.parked_lot = _car_drag_parking.lot
	car.parked_slot = _car_drag_parking.slot
	car.stopped = true
	car.road = -1
	car.refresh_visual()


# --- Lodě, voda, mola a rybníčky ----------------------------------------------

## The boat under a fingertip, or null. The mode mark above it counts too.
func _boat_at(point: Vector2) -> Node2D:
	var nearest: Node2D
	var best := INF
	for boat in _boats:
		if not is_instance_valid(boat) or not boat.visible: continue
		if not boat.hit_test(point, _screen_radius(8)): continue
		var distance := boat.position.distance_squared_to(point)
		if distance < best:
			best = distance
			nearest = boat
	return nearest


## Safe water of the lake at `point`, shared by the placement preview, the boats
## and their route checks: the whole hull fits both the drawn map shore and the
## rounded 3D water. Rebuilt only when the water changes, never per frame.
func boat_water(point: Vector2) -> Dictionary:
	_check_boat_water_cache()
	for index in _streams.lakes.size():
		var lake: PackedVector2Array = _streams.lakes[index]
		if not Geometry2D.is_point_in_polygon(point, lake): continue
		return _lake_water(index)
	return {}


func _check_boat_water_cache() -> void:
	if _boat_water_revision != _streams.revision:
		_boat_water_revision = _streams.revision
		_boat_waters = {}


## The safe water of lake `index`, built once per water revision.
func _lake_water(index: int) -> Dictionary:
	_check_boat_water_cache()
	if not _boat_waters.has(index):
		var lake: PackedVector2Array = _streams.lakes[index]
		var profile: Dictionary = Scenery.lake_profile(lake)
		var nav := LakeNavigation.new()
		nav.build(lake, BoatArt.HULL_RADIUS, profile.water)
		_boat_waters[index] = {"nav": nav, "deep": profile.deep, "outline": profile.water, "index": index}
	return _boat_waters[index]


## Transit navigation of a lake (pier clearance included) for the stream network.
func lake_transit(index: int) -> LakeNavigation:
	var water := _lake_water(index)
	return pier_navigation(water)


## Check the geometry after an edit. The general edit signal also covers actions such
## as honking, and the water refresh also updates bridges without changing the water.
func _refresh_waterway_inputs() -> void:
	var revisions := Vector2i(_streams.revision, world_state.revision)
	if revisions == _waterway_revisions: return
	_waterway_revisions = revisions
	var piers: Array = []
	var bridges: Array = []
	for feature in _features:
		if feature.kind == "pier":
			piers.append([feature.get_instance_id(), feature.global_transform, feature.dock_offset])
		if feature.kind == "bridge":
			var track_id: int = feature.attached_track.get_instance_id() if is_instance_valid(feature.attached_track) else 0
			bridges.append([track_id, feature.dock_offset, feature.half_length])
		# An engine shed shapes the ramp of its track end.
		if feature.kind == "depot": bridges.append(["depot", feature.global_transform])
	if piers != _pier_inputs:
		_pier_inputs = piers
		_pier_geometry_revision += 1
	var tracks: Array = []
	for track in _tracks:
		tracks.append([track.get_instance_id(), track.global_transform, track.closed, track.curve])
	var crossings: Array = []
	for crossing in world_state.read_crossings():
		crossings.append([crossing.transform, crossing.track_id, crossing.offset, crossing.road_origin])
	var inputs := [_streams.paths.duplicate(), _streams.lakes.duplicate(), _streams.pools.duplicate(), _pier_geometry_revision]
	if inputs != _stream_inputs:
		_stream_inputs = inputs
		_stream_network = null
	var deck_inputs := [tracks, bridges, _roads.paths.duplicate(), _walkways.paths.duplicate(), crossings]
	if deck_inputs != _stream_deck_inputs:
		_stream_deck_inputs = deck_inputs
		_stream_decks_dirty = true


func pier_geometry_revision() -> int:
	_refresh_waterway_inputs()
	return _pier_geometry_revision


## The graph and its segment indices survive edits that leave its inputs unchanged.
func stream_network() -> StreamNetwork:
	_refresh_waterway_inputs()
	if _stream_network == null or _stream_decks_dirty:
		_stream_decks_dirty = false
		var decks := deck_polylines()
		# An unchanged graph means unchanged streams: its crossing scan is valid for the rebuild.
		var crossings: Array = _stream_network.deck_crossings(decks) if _stream_network != null else []
		if _stream_network != null and _stream_network.same_crossings(crossings): return _stream_network
		var network := StreamNetwork.new()
		network.build(_streams.paths, _streams.lakes, Callable(self, "lake_transit"), _streams.pools, decks, crossings)
		_stream_network = network
		_traffic_dirty = true
	return _stream_network


## Every track, road and footpath as a world polyline with its kind and the height of its deck
## above the water at each point, read from the same infrastructure the 3D build uses. Without
## a stream there is no crossing to check, so nothing is computed.
func deck_polylines() -> Array:
	var decks: Array = []
	if _streams.paths.is_empty(): return decks
	var infrastructure := Infrastructure.new()
	infrastructure.configure(null, world_state.read_geometry(), world_state.read_crossings())
	for track in _tracks:
		var curve: Curve2D = track.curve
		var id: int = track.get_instance_id()
		decks.append(_sample_deck("rail", curve, track.global_transform, func(at): return infrastructure.rail_height(id, at),
			infrastructure.rail_offsets(id, 8.0)))
	for index in _roads.paths.size():
		decks.append(_sample_deck("road", infrastructure.road_curves[index], Transform2D.IDENTITY,
			func(at): return infrastructure.road_height(index, at), infrastructure.road_offsets(index, 8.0)))
	var raised := {}
	for bridge in world_state.walkway_footbridges:
		decks.append({"points": bridge.points, "kind": "walk", "heights": bridge.heights, "half_width": bridge.width * 0.5})
		if not raised.has(bridge.path): raised[bridge.path] = []
		raised[bridge.path].append_array(Geometry2D.offset_polyline(bridge.points, 2.0, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND))
	for i in _walkways.paths.size():
		var ground: Array = [_walkways.paths[i]]
		for deck_outline in raised.get(i, []):
			var remainder: Array = []
			for piece in ground: remainder.append_array(Geometry2D.clip_polyline_with_polygon(piece, deck_outline))
			ground = remainder
		for piece in ground:
			decks.append({"points": piece, "kind": "walk", "heights": PackedFloat32Array(), "half_width": Walkways.WIDTH * 0.5})
	if not _streams.pools.is_empty():
		var blocked_pools: Array = []
		for pond in _streams.pond_banks():
			for deck in decks:
				if not _deck_touches_bank(pond.bank, deck): continue
				blocked_pools.append({"kind": "pond", "centre": pond.centre})
				break
		decks.append_array(blocked_pools)
	return decks


## A raised piece is as wide as its bridge beam, a piece on the ground only as
## wide as its real surface, so a road beside a pond does not count as a bridge.
func _deck_touches_bank(bank: PackedVector2Array, deck: Dictionary) -> bool:
	var points: PackedVector2Array = deck.points
	var heights: PackedFloat32Array = deck.heights
	var ground_half: float = BridgeProfile.GROUND_HALF[deck.kind]
	if deck.kind == "walk": ground_half = Walkways.WIDTH * 0.5
	if heights.size() != points.size(): return PondArt.deck_overlaps(bank, points, ground_half)
	if PondArt.deck_overlaps(bank, points, ground_half): return true
	var raised_half: float = deck.get("half_width", BridgeProfile.STREAM_DECK_HALF[deck.kind])
	var piece := PackedVector2Array()
	for i in points.size():
		var raised := heights[i] >= BridgeProfile.GROUND_HEIGHT or \
			(i > 0 and heights[i - 1] >= BridgeProfile.GROUND_HEIGHT) or \
			(i + 1 < points.size() and heights[i + 1] >= BridgeProfile.GROUND_HEIGHT)
		if raised:
			piece.append(points[i])
			continue
		if piece.size() >= 2 and PondArt.deck_overlaps(bank, piece, raised_half): return true
		piece = PackedVector2Array()
	return piece.size() >= 2 and PondArt.deck_overlaps(bank, piece, raised_half)


func _sample_deck(kind: String, curve: Curve2D, pose: Transform2D, height: Callable, offsets := PackedFloat32Array()) -> Dictionary:
	var points := PackedVector2Array()
	var heights := PackedFloat32Array()
	var length := curve.get_baked_length()
	if offsets.is_empty():
		var steps := maxi(1, ceili(length / 8.0))
		for i in steps + 1: offsets.append(length * i / steps)
	for at in offsets:
		points.append(pose * curve.sample_baked(at))
		heights.append(height.call(at))
	return {"points": points, "kind": kind, "heights": heights}


## Ordinary bridges clear the hull. Keep the existing world and history if a
## particular edit would introduce a low crossing that traps a boat.
func _finish_deck_edit(build: Callable) -> void:
	if _streams.paths.is_empty():
		build.call()
		return
	var previous := stream_network() if not _boats.is_empty() or not _streams.pools.is_empty() else null
	var ramp_contacts: Array = _roads.stream_ramp_conflicts.duplicate()
	var history_size := _history.size()
	var redo := _redo_stack.duplicate()
	# Pointer input already recorded the state used by the ordinary undo step.
	var before := _action_before if not _action_before.is_empty() else _capture_history_state()
	build.call()
	_waterway_revisions = Vector2i(-1, -1)
	var candidate := stream_network() if previous != null else null
	var ramp_conflict: bool = _roads.stream_ramp_conflicts.any(func(point): return not ramp_contacts.any(func(old): return old.distance_squared_to(point) < 4.0))
	var pond_conflict := candidate != null and candidate.barriers.any(func(barrier): return barrier.kind == "pond" and barrier not in previous.barriers)
	if not ramp_conflict and not pond_conflict and (candidate == null or not _new_barrier_over_boat(previous, candidate)): return
	var frame: Dictionary = _history.pop_back() if _history.size() > history_size else {}
	_restore_free_drive_parking(frame.get("parked_before", {}))
	invalidate_free_drive_obstacles()
	if frame.get("kind") == "draw":
		_tracks.erase(frame.track)
		frame.track.queue_free()
		_refresh_station_stops()
	elif frame.get("kind") == "join":
		_undo_connection(frame)
	else:
		var existing := {}
		for key in ["tracks", "switches", "features"]:
			for entry in before[key]: existing[entry.node] = true
		var added := (_tracks + _switches + _features).filter(func(node): return not existing.has(node))
		HistoryState.apply(self, frame.get("before", before))
		for node in added:
			if _feature_original == node: _feature_original = null
			node.queue_free()
	_redo_stack.assign(redo)
	_update_history_buttons()
	if pond_conflict: _toolbar.show_play_notice_key(POND_BRIDGE_NOTICE)
	elif ramp_conflict: _toolbar.show_play_notice_key("Přejezd potřebuje místo za nájezdem na most.")
	else: _toolbar.show_play_notice_key("Pod nízkým mostem by se loďka nevešla. Počkej, až odpluje.")


func _new_barrier_over_boat(previous: StreamNetwork, candidate: StreamNetwork) -> bool:
	if candidate == previous or candidate.barriers.is_empty(): return false
	for boat in _boats:
		if not is_instance_valid(boat) or not boat.visible or boat.held: continue
		var axis: Vector2 = boat.position
		var graph: StreamNetwork = boat._stream_graph
		if boat.on_stream and graph != null and boat._s_path >= 0 and boat._s_path < graph.paths.size():
			axis = graph.point_at(boat._s_path, boat._s_u)
		elif _boat_lake(axis) >= 0:
			continue
		var found := candidate.locate(axis, 2.5)
		if found.is_empty(): continue
		for barrier in candidate.barriers:
			if barrier.path != found.path or not barrier.has("low"): continue
			if found.u < barrier.low or found.u > barrier.high: continue
			if not previous.barriers.any(func(old): return old.has("low") and old.path == barrier.path and old.kind == barrier.kind and absf(old.arc - barrier.arc) < 0.5 and old.low <= barrier.low and old.high >= barrier.high):
				return true
	return false


## Who holds which stream segment; the boats register once per simulation frame.
func stream_traffic() -> StreamTraffic:
	var network := stream_network()
	if _stream_traffic == null or _stream_traffic.net != network:
		_stream_traffic = StreamTraffic.new()
		_stream_traffic.setup(network)
		_traffic_dirty = true
	return _stream_traffic


func begin_traffic_frame() -> void:
	var traffic := stream_traffic()
	var frame := Engine.get_process_frames()
	if not _traffic_dirty and frame == _traffic_frame: return
	_traffic_dirty = false
	_traffic_frame = frame
	traffic.begin(_boats)


## The stream point nearest to `point` within `reach`, or {} when no stream is that near.
func stream_locate(point: Vector2, reach: float) -> Dictionary:
	if _streams.paths.is_empty(): return {}
	return stream_network().locate(point, reach)


## Live, accessible piers of this lake. Array indices are only valid for the
## current water revision; a pier keeps its identity when another lake is erased.
func piers_at(lake_index: int, ignore: Node2D = null) -> Array:
	if lake_index < 0: return []
	return _features.filter(func(feature): return feature != ignore and feature.kind == "pier" and feature.lake_index() == lake_index)


func pier_navigation(water: Dictionary) -> LakeNavigation:
	var revision := pier_geometry_revision()
	if water.get("pier_revision", -1) != revision:
		var cuts: Array = []
		for pier in piers_at(water.index):
			cuts.append(pier.polygon(pier.manoeuvre_bounds()))
		var nav: LakeNavigation = water.nav
		water["pier_nav"] = nav if cuts.is_empty() else nav.with_clearance(cuts)
		water["pier_revision"] = revision
	return water.pier_nav


## A physical route from any safe position, including an occupied berth.
## Departure and arrival legs are straight; consumers get their full length.
func route_to_pier(from: Vector2, pier: Node2D) -> Dictionary:
	if not is_instance_valid(pier) or pier not in _features or pier.kind != "pier": return {}
	var goal: Dictionary = pier.access()
	var water := boat_water(from)
	if goal.is_empty() or water.is_empty() or goal.index != water.index: return {}
	var transit := pier_navigation(water)
	var start := from
	for source in piers_at(goal.index):
		if source.in_lane(from) and source.blocks_turn(from):
			if source == pier:
				return {"points": PackedVector2Array([from, goal.berth]), "length": from.distance_to(goal.berth)}
			start = source.access().approach
			break
	var points := transit.path(start, goal.approach)
	if points.is_empty(): return {}
	if start != from: points.insert(0, from)
	points.append(goal.berth)
	return {"points": points, "length": Streams.length(points)}


func pier_route(source: Node2D, destination: Node2D) -> Dictionary:
	if not is_instance_valid(source) or source not in _features or source.kind != "pier": return {}
	if not is_instance_valid(destination) or destination not in _features or destination.kind != "pier": return {}
	if _pier_routes_revision != world_state.revision or _pier_routes_water_revision != _streams.revision:
		_pier_routes.clear()
		_pier_routes_revision = world_state.revision
		_pier_routes_water_revision = _streams.revision
	var key := [source.get_instance_id(), destination.get_instance_id()]
	if not _pier_routes.has(key):
		var access: Dictionary = source.access()
		_pier_routes[key] = {} if access.is_empty() else route_to_pier(access.berth, destination)
	return _pier_routes[key].duplicate(true)


## The lake under a boat, including its shallows, as for manual placement.
func _boat_lake(point: Vector2) -> int:
	var water := boat_water(point)
	return int(water.get("index", -1))


func _lake_has_boat(index: int, ignore: Node2D = null) -> bool:
	for boat in _boats:
		if boat == ignore or not is_instance_valid(boat) or not boat.visible or boat.on_stream: continue
		if _boat_lake(boat.position) == index: return true
	return false


func _settle_boats() -> void:
	_traffic_dirty = true
	_repair_overlapping_boats()
	var taken := {}
	for boat in _boats:
		if not is_instance_valid(boat) or not boat.visible: continue
		var lake: int = -1 if boat.on_stream else _boat_lake(boat.position)
		if lake < 0:
			boat.autonomous = boat.on_stream or not stream_locate(boat.position, STREAM_PLACE_REACH).is_empty()
			continue
		boat.autonomous = not taken.has(lake)
		taken[lake] = true
		if not boat.autonomous:
			boat.mode = Boat.MODE_WAIT
			boat.speed = 0.0
			boat.queue_redraw()


## A legacy save may already contain overlapping hulls. Keep the earlier boat
## and give the later boat a nearby place, preferring sailable water.
func _repair_overlapping_boats() -> void:
	for i in _boats.size():
		var boat := _boats[i]
		if not is_instance_valid(boat) or not boat.visible: continue
		for j in i:
			var earlier := _boats[j]
			if not is_instance_valid(earlier) or not earlier.visible: continue
			if not BoatArt.hulls_overlap(boat.position, boat.rotation, earlier.position, earlier.rotation): continue
			_rehome_boat(boat)
			break


func _rehome_boat(boat: Node2D) -> void:
	var origin := boat.position
	var heading := boat.rotation
	var dry := Vector2.INF
	for ring in range(1, MAX_BOATS + 1):
		for ray in 16:
			var point := origin + Vector2.from_angle(ray * TAU / 16.0) * ring * BoatArt.HULL_RADIUS
			var plan := _boat_placement(point, heading, boat, true)
			if plan.valid:
				boat.teleport(plan.position)
				boat.rotation = plan.rotation
				return
			if dry == Vector2.INF and boat_pose_clear(boat, point, heading): dry = point
	if dry != Vector2.INF: boat.teleport(dry)


## Where a boat may stand. `ignore` is the boat being carried.
func _boat_placement(point: Vector2, heading := 0.0, ignore: Node2D = null, restoring := false) -> Dictionary:
	var plan := {"valid": false, "reason": "missing", "position": point, "rotation": heading, "poses": [{"position": point, "rotation": heading}], "blockers": []}
	var water := boat_water(point)
	if not water.is_empty() and pier_navigation(water).part_at(point) >= 0:
		plan.reason = "taken" if not restoring and _lake_has_boat(int(water.index), ignore) else ""
	elif not stream_locate(point, STREAM_PLACE_REACH).is_empty():
		# A stream: the boat rests on its centre line, pointing along the water it is on.
		var found := stream_locate(point, STREAM_PLACE_REACH)
		var segment := stream_network().segment_at(int(found.path), float(found.u))
		if segment < 0 or stream_network().segments[segment].barrier:
			plan.reason = "barrier"
			return plan
		var along := stream_network().tangent_at(int(found.path), float(found.u), 1).angle()
		if cos(heading - along) < 0.0: along += PI
		plan = {"valid": false, "reason": "", "position": found.pos, "rotation": along, "poses": [{"position": found.pos, "rotation": along}], "blockers": [], "stream": true}
		point = found.pos
	else:
		plan.reason = "missing"
		return plan
	if not plan.reason.is_empty(): return plan
	for other in _boats:
		if other == ignore or not is_instance_valid(other) or not other.visible: continue
		if other.position.distance_to(point) < BoatArt.HULL_RADIUS * 2.0:
			plan.reason = "overlap"
			return plan
	plan.valid = true
	plan.reason = ""
	return plan


## A carried boat occupies its original place until the drop is confirmed. Sailing
## boats cannot take that place while a cancelled drag can still put it back there.
func boat_pose_clear(boat: Node2D, point: Vector2, heading: float) -> bool:
	for other in _boats:
		if other == boat or not is_instance_valid(other) or not other.visible: continue
		var at: Vector2 = other.position
		var facing: float = other.rotation
		if BoatArt.hulls_overlap(point, heading, at, facing): return false
		if other == _dragged_boat and not _boat_drag_before.is_empty():
			at = Vector2(_boat_drag_before.position[0], _boat_drag_before.position[1])
			facing = float(_boat_drag_before.rotation)
			if BoatArt.hulls_overlap(point, heading, at, facing): return false
	return true


func _update_boat_drag(point: Vector2) -> void:
	var target := point + _boat_drag_offset
	# The carried boat must not count as the boat already standing there.
	var plan := _boat_placement(target, _dragged_boat.rotation, _dragged_boat)
	if boat_pose_clear(_dragged_boat, target, _dragged_boat.rotation):
		_dragged_boat.position = target
	_dragged_boat.modulate = Color(1, 1, 1, 0.8) if plan.valid else Color(1, 0.55, 0.45, 0.7)
	_dragged_boat.queue_redraw()


func _finish_boat_drag(point: Vector2) -> void:
	var boat := _dragged_boat
	_dragged_boat = null
	var plan := _boat_placement(point + _boat_drag_offset, boat.rotation, boat)
	boat.held = false
	boat.modulate = Color.WHITE
	if plan.valid:
		# A new place on another lake: drop the water and route of the old one.
		boat.teleport(plan.position)
		if plan.get("stream", false): boat.rotation = plan.rotation
	else:
		boat.restore_state(_boat_drag_before)
		boat.held = false
		boat.modulate = Color.WHITE
		var messages := {"taken": "Na tomto jezeře už jedna loďka pluje.", "overlap": "Tady už jiná loďka stojí."}
		_toolbar.show_play_notice_key(str(messages.get(plan.reason, "Loďka plave jen po vodě, dost daleko od břehu.")))
	boat.speed = 0.0
	boat.wake_visible = false
	boat.queue_redraw()
	_boat_drag_before = {}
	_settle_boats()
	_commit_object_action()


## A passing pool on the stream under `point`, snapped to its centre line and turned along
## it. Invalid places say why, as other placements do.
func _pond_placement(point: Vector2) -> Dictionary:
	var plan := {"valid": false, "reason": "missing", "position": point, "rotation": 0.0, "poses": [{"position": point, "rotation": 0.0}], "blockers": [], "markers": false}
	if _streams.pools.size() >= WorldStore.MAX_POOLS:
		plan.reason = "limit"
		return plan
	var found := stream_locate(point, STREAM_PLACE_REACH)
	if found.is_empty(): return plan
	var net := stream_network()
	var centre: Vector2 = found.pos
	var along := net.tangent_at(int(found.path), float(found.u), 1)
	var course := StreamNetwork.pool_course(centre, _streams.paths)
	if course.is_empty(): return plan
	plan.position = centre
	plan.rotation = along.angle()
	plan.poses = [{"position": centre, "rotation": along.angle()}]
	plan.pond_water = PondArt.outline(course)
	plan.pond_bank = PondArt.outline(course, PondArt.BANK_GROW)
	if not StreamNetwork.pool_fits(centre, _streams.paths):
		var reason := "junction"
		var length: float = net.length_of(int(found.path))
		if float(found.u) - StreamNetwork.POOL_HALF < StreamNetwork.POOL_MARGIN or float(found.u) + StreamNetwork.POOL_HALF > length - StreamNetwork.POOL_MARGIN: reason = "end"
		plan.reason = reason
		return plan
	for other in _streams.pools:
		if other.distance_to(centre) < StreamNetwork.POOL_HALF * 2.0 + StreamNetwork.POOL_MARGIN * 2.0:
			plan.reason = "overlap"
			return plan
	if _streams.near_lake(centre, StreamNetwork.POOL_PASSAGE_CLEARANCE):
		plan.reason = "lake"
		return plan
	var pond_outline: PackedVector2Array = plan.pond_bank
	if _pond_crosses_deck(pond_outline):
		plan.reason = "bridge"
		return plan
	if not _streams.can_add(pond_outline):
		plan.reason = "built"
		return plan
	plan.valid = true
	plan.reason = ""
	return plan


const POND_BRIDGE_NOTICE := "Pod mostem ani u lávky tůňka není."
const ROAD_POND_NOTICE := "Silnice musí vést kolem tůňky."


## Both orders of construction use the bank and the width the boat graph uses:
## a raised deck (with its ramp) is as wide as its beam, a piece on the ground
## only as wide as its surface.
func _pond_crosses_deck(outline: PackedVector2Array) -> bool:
	var widths := BridgeProfile.STREAM_DECK_HALF
	for track in _tracks:
		if PondArt.deck_overlaps(outline, track.global_transform * track.curve.get_baked_points(), widths.rail): return true
	for path in _roads.paths:
		if PondArt.deck_overlaps(outline, path, BridgeProfile.GROUND_HALF.road): return true
	for bridge in _roads.bridges:
		if bridge.road < 0 or bridge.road >= _roads.network.curves.size(): continue
		var curve: Curve2D = _roads.network.curves[bridge.road]
		var length := curve.get_baked_length()
		var closed := curve.get_point_position(0).is_equal_approx(curve.get_point_position(curve.point_count - 1))
		# The longest ramp a road deck can have: the lake bridge.
		var ramp := maxf(BridgeProfile.STREAM_ROAD_RAMP, BridgeProfile.ROAD_LAKE_HEIGHT * BridgeProfile.RAMP_PER_HEIGHT)
		var low: float = bridge.interval.x - ramp
		var high: float = bridge.interval.y + ramp
		if not closed:
			low = maxf(0.0, low)
			high = minf(length, high)
		var deck := PackedVector2Array()
		var steps := maxi(1, ceili((high - low) / 8.0))
		for i in steps + 1:
			var at := lerpf(low, high, float(i) / steps)
			deck.append(curve.sample_baked(fposmod(at, length) if closed else at))
		if PondArt.deck_overlaps(outline, deck, widths.road): return true
	for path in _walkways.paths:
		if PondArt.deck_overlaps(outline, path, Walkways.WIDTH * 0.5): return true
	for bridge in world_state.walkway_footbridges:
		if PondArt.deck_overlaps(outline, bridge.points, bridge.width * 0.5): return true
	return false


## The drawing tools test their own stroke: rails are raised near water, so
## they use the bridge beam; a road or a path lies on the ground there.
func _deck_crosses_pond(points: PackedVector2Array, kind: String) -> bool:
	var half: float = BridgeProfile.STREAM_DECK_HALF[kind] if kind == "rail" else (BridgeProfile.GROUND_HALF.road if kind == "road" else BridgeProfile.STREAM_DECK_HALF.walk)
	for pond in _streams.pond_banks():
		if PondArt.deck_overlaps(pond.bank, points, half): return true
	return false


func _place_pond(point: Vector2) -> void:
	var plan := _pond_placement(point)
	if not plan.valid:
		_update_placement_preview(point)
		_placement_preview.reject()
		if plan.reason == "limit":
			_toolbar.show_play_notice_key("Ve světě může být nejvýše %d tůněk.", [WorldStore.MAX_POOLS])
			return
		var messages := {"missing": "Tůňku polož na potok.", "end": "Tůňka potřebuje víc místa od konce potoka.", "junction": "Tůňka nepatří k rozvětvení ani k ústí do jezera.", "overlap": "Vedle je už jiná tůňka.", "lake": "Tůňku polož na potok, ne k jezeru.", "bridge": POND_BRIDGE_NOTICE, "built": "Tady je stavba; tůňka potřebuje volnou vodu."}
		_toolbar.show_play_notice_key(str(messages.get(plan.reason, "Tůňku tady nejde položit.")))
		return
	_streams.pools = _streams.pools + [plan.position]
	_streams.refresh()
	_pop.play()
	_commit_object_action(ObstacleEdit.GEOMETRY)
	_return_to_hand()


func _place_boat(point: Vector2) -> void:
	var plan := _boat_placement(point)
	if not plan.valid:
		_update_placement_preview(point)
		_placement_preview.reject()
		var messages := {"taken": "Na tomto jezeře už jedna loďka pluje.", "overlap": "Tady už jiná loďka stojí."}
		_toolbar.show_play_notice_key(str(messages.get(plan.reason, "Loďku polož na jezírko, dost daleko od břehu.")))
		return
	if _boats.size() >= MAX_BOATS:
		_update_placement_preview(point)
		_placement_preview.reject()
		_toolbar.show_play_notice_key("Na světě může být nejvýše %d loďek.", [MAX_BOATS])
		return
	var boat := Boat.new()
	boat.world = self
	boat.position = plan.position
	boat.rotation = plan.rotation
	add_child(boat)
	_boats.append(boat)
	_settle_boats()
	_pop.play()
	_commit_object_action()
	_return_to_hand()


## A user removal; Zpět brings the boat back where it stood.
func _remove_boat(boat: Node2D) -> void:
	boat.release_passenger_safely()
	boat.held = false
	boat.modulate = Color.WHITE
	boat.hide()
	boat.set_process(false)
	stream_traffic().leave(boat)
	_boats.erase(boat)
	_settle_boats()
	_pop.play()
	_commit_object_action()


# --- Chodníky a kreslení vody -------------------------------------------------

## The places a footpath can begin, end or join: the ends of the footpaths, the platform of every
## station, stop and terminal, the door of every house and the gate of every garden and playground.
func _walk_anchors() -> Array:
	var points: Array = []
	for path in _walkways.paths:
		points.append(path[0])
		points.append(path[path.size() - 1])
	for station in _all_stations():
		points.append(station.to_global(Vector2(0, -48)))
		if not station.small:
			for x in [-100.0, 100.0]: points.append(station.to_global(Vector2(x, -48)))
	for feature in _features:
		if not is_instance_valid(feature) or feature.preview: continue
		if feature.kind == "bus_stop": points.append(feature.to_global(Vector2(0, 14)))
		elif feature.kind == "bus_terminal": points.append(feature.to_global(Vector2(232, 0)))
		elif feature.is_house(): points.append(feature.exit_global())
		elif feature.kind in ["garden", "playground"]: points.append(feature.to_global(Vector2(0, feature.art_bounds().end.y - 4.0)))
		elif feature.kind == "pier": points.append(feature.entry_point())
	return points


## The point itself, or the anchor or existing footpath course it is close enough to
## snap to. Fixed anchors (doors, gates, ends) win over the course of a stroke.
## `snapped` stays true even when the finger is exactly on the course, so the ring
## does not disappear at the very moment it matters.
func _walk_snap_info(point: Vector2) -> Dictionary:
	var reach := maxf(34.0, _screen_radius(26))
	var anchor: Vector2 = _walkways.anchor_near(point, reach)
	if anchor.is_finite(): return {"point": anchor, "snapped": true}
	var on_path: Vector2 = _walkways.nearest_point_on_paths(point, reach)
	if on_path.is_finite(): return {"point": on_path, "snapped": true}
	return {"point": point, "snapped": false}


func _walk_snap(point: Vector2) -> Vector2:
	return _walk_snap_info(point)["point"]


## The drawn points with the last one moved to `end` (the snapped end).
func _walk_with_end(end: Vector2) -> PackedVector2Array:
	var points := _walk_points.duplicate()
	if _aid_stroke_grid:
		_grid_connect_end(points, end)
	else: points[points.size() - 1] = end
	return points


func _walk_shaped(end: Vector2) -> PackedVector2Array:
	var points := _walk_with_end(end)
	if _aid_stroke_grid and points.size() >= 3:
		var step := maxf(8.0, Walkways.length(points) / float(Walkways.MAX_POINTS - 2))
		points = Track._resample(points, step)
	return Track._smooth(points, 2, false)


func _update_walkway(point: Vector2) -> void:
	if _tool == Toolbar.Action.WALKWAY_ERASE:
		if _walkways.erase(_walk_last, point, maxf(30, _screen_radius(22)), false): _walk_erase_changed = true
		_walk_last = point
		return
	_aid_raw_end = point
	if not _walk_crossing_plan.is_empty():
		# Short of the slop this is still a tap; a stroke is always at least MIN_LENGTH long, so it never passes as one.
		_walk_tap_max_dist = maxf(_walk_tap_max_dist, point.distance_to(_aid_raw_start))
		if _walk_tap_max_dist <= minf(_screen_radius(TAP_SLOP), Walkways.MIN_LENGTH - 2.0): return
		_walk_crossing_plan = {}
		_walkways.set_preview(PackedVector2Array())
	if _aid_stroke_grid:
		_append_raw_point(point)
		_aid_grid_advance(_walk_points, point, Walkways.MAX_POINTS - 2)
	elif _walk_points[-1].distance_to(point) >= 8 and _walk_points.size() < Walkways.MAX_POINTS: _walk_points.append(point)
	var info := _walk_snap_info(point)
	var tied: Vector2 = info["point"] if info["snapped"] or not _aid_stroke_grid else _walk_points[-1]
	_walk_tied = tied
	_walkways.set_anchors(_walk_anchors(), tied if info["snapped"] else Vector2.INF)
	var shaped := _walk_shaped(tied)
	_walkways.set_preview(shaped, _walkways.can_add(shaped) and not _walkways.crosses_lake(shaped) and not _deck_crosses_pond(shaped, "walk") and (_walks == null or not _walks.path_crosses_any_yard_fence(shaped)))


func _finish_walkway() -> void:
	# A tapped crossing adds no deck over water, so it skips the deck check.
	if _tool == Toolbar.Action.WALKWAY and _walk_crossing_plan.is_empty():
		_finish_deck_edit(_finish_walkway_stroke)
	else:
		_finish_walkway_stroke()


func _finish_tapped_crossing() -> void:
	var path: PackedVector2Array = _walk_crossing_plan.path
	_walk_crossing_plan = {}
	_walking_draw = false
	_walkways.set_preview(PackedVector2Array())
	_walkways.set_anchors(_walkways.anchors, Vector2.INF)
	_walk_points = PackedVector2Array()
	_walk_tied = Vector2.INF
	_walks_before = []
	if not _walkways.can_add(path): return
	_walkways.paths.append(path)
	_walkways.refresh()
	_pop.play()
	_commit_object_action(ObstacleEdit.CLEARANCE)


func _finish_walkway_stroke() -> void:
	if not _walk_crossing_plan.is_empty():
		_finish_tapped_crossing()
		return
	var valid := true
	var changed := false
	var over_lake := false
	var over_pond := false
	var over_fence := false
	if _tool == Toolbar.Action.WALKWAY:
		var end := _walk_tied if _walk_tied.is_finite() else _walk_snap(_walk_points[-1])
		var shaped := _walk_shaped(end)
		over_lake = _walkways.crosses_lake(shaped)
		over_pond = _deck_crosses_pond(shaped, "walk")
		over_fence = _walks != null and _walks.path_crosses_any_yard_fence(shaped)
		valid = _walkways.can_add(shaped) and not over_lake and not over_pond and not over_fence
		if valid and Walkways.length(shaped) >= Walkways.MIN_LENGTH:
			_walkways.paths.append(shaped)
			changed = true
	elif _tool == Toolbar.Action.WALKWAY_ERASE:
		changed = _walk_erase_changed
	_walking_draw = false
	_walkways.set_preview(PackedVector2Array())
	_walkways.set_anchors(_walkways.anchors, Vector2.INF)
	if changed: _walkways.refresh()
	# A figure that walked over an erased stretch must not walk on through the gap: it reroutes, or stops.
	if changed and _tool == Toolbar.Action.WALKWAY_ERASE and _walks != null: _walks.reroute_all()
	_walk_points = PackedVector2Array()
	_walk_tied = Vector2.INF
	_walk_erase_changed = false
	_walks_before = []
	if _tool == Toolbar.Action.WALKWAY_ERASE:
		if changed: _commit_object_action(ObstacleEdit.CLEARANCE)
	elif valid and changed: _commit_object_action(ObstacleEdit.CLEARANCE)
	elif over_pond: _toolbar.show_play_notice_key(POND_BRIDGE_NOTICE)
	elif over_fence: _toolbar.show_play_notice_key("Přes plot zahrady nebo hřiště chodník nevede. Obejdi ho ke brance.")
	elif over_lake: _toolbar.show_play_notice_key("Přes hluboké jezero chodník nevede. Přejdi po břehu nebo po molu.")
	elif not valid: _toolbar.show_play_notice_key("Chodníků je v krajině už dost.")


func _update_stream(point: Vector2) -> void:
	if _tool == Toolbar.Action.STREAM_ERASE:
		_streams.erase(_stream_last, point, maxf(56, _screen_radius(24)))
		_stream_last = point
		return
	var spacing := clampf(_screen_radius(5), 2.0, 20.0) if _tool == Toolbar.Action.LAKE else 8.0
	if _stream_points[-1].distance_to(point) >= spacing:
		if _stream_points.size() >= Streams.MAX_POINTS: _stream_overflow = true
		else: _stream_points.append(point)
	if _tool == Toolbar.Action.LAKE:
		_update_lake_preview(point)
		return
	var shaped := Track._smooth(_stream_points, 2, false)
	_streams.set_preview(shaped, not _stream_overflow and _streams.can_add(shaped))


func _update_lake_preview(point: Vector2) -> void:
	if _stream_overflow:
		_streams.clear_lake_preview()
		return
	var stroke := _stream_points
	if stroke[-1].distance_to(point) > 0.1:
		stroke = stroke.duplicate()
		stroke.append(point)
	_streams.set_lake_preview(stroke, _screen_radius(52), _screen_radius(8))


func _finish_stream() -> void:
	var notice := ""
	var lake_changed := false
	var stream_shape := PackedVector2Array()
	var lake_shape := PackedVector2Array()
	if _tool == Toolbar.Action.STREAM:
		var points := _stream_points.duplicate()
		points[-1] = _streams.snap(points[-1], _screen_radius(24))
		var shaped := Track._smooth(points, 2, false)
		var valid: bool = not _stream_overflow and _streams.can_add(shaped)
		if valid and Streams.length(shaped) >= Streams.MIN_LENGTH: stream_shape = shaped
		if not valid: notice = "Potok potřebuje volné místo mimo stanici, domek a tunel; případně je příliš dlouhý."
	elif _tool == Toolbar.Action.LAKE:
		if not _streams.lake_preview.is_empty(): lake_shape = _streams.lake_preview
		elif not _streams.lake_blocker.is_empty(): notice = "Jezírko potřebuje volné místo mimo stavby a tunely."
		elif _stream_overflow or _streams.lake_at_limit: notice = "Zkus menší jezírko nebo uber trochu vody jinde."
		elif _streams.lake_stroke.size() >= 2: notice = "Jezírko vznikne, až se břeh uzavře a uvnitř se objeví voda."
		else: notice = "Nakresli prstem břeh a vrať se k začátku."
	_streaming = false
	_streams.preview = PackedVector2Array()
	_streams.clear_lake_preview()
	var adding := not stream_shape.is_empty() or not lake_shape.is_empty()
	var blocked_before: Array = []
	if adding:
		# The decks the preview raised are gone; measure what already stood on a ramp.
		_streams.refresh(true)
		blocked_before = _ramp_blocked_structures()
	var pools_before: Array = _streams.pools.duplicate()
	if not stream_shape.is_empty(): _streams.paths.append(stream_shape)
	if not lake_shape.is_empty():
		_streams.lakes.append(lake_shape)
		lake_changed = true
	_streams.refresh()
	if adding and _new_ramp_block(blocked_before):
		# The new water would lift a station, an engine shed or a level crossing
		# onto a bridge ramp. Nothing is removed: the stroke is not built.
		if not stream_shape.is_empty(): _streams.paths.pop_back()
		else: _streams.lakes.pop_back()
		_streams.pools = pools_before
		lake_changed = false
		_streams.refresh()
		notice = WATER_RAMP_NOTICE
	# Lakes cut the footpath graph, not only the water picture.
	if lake_changed and _walkways != null: _walkways.refresh()
	if lake_changed and _walks != null: _walks.reroute_all()
	_settle_boats()
	var changed: bool = _streams.paths != _streams_before or _streams.lakes != _lakes_before or _streams.pools != _pools_before
	_stream_points = PackedVector2Array()
	_streams_before = []
	_lakes_before = []
	_pools_before = []
	if notice.is_empty(): _commit_object_action(ObstacleEdit.GEOMETRY if changed else ObstacleEdit.NONE)
	else: _toolbar.show_play_notice_key(notice)


# --- Přenášení nákladu a přání postaviček -------------------------------------

func _cargo_at(world_pos: Vector2) -> Cargo:
	var nearest: Cargo = null
	var best := _screen_radius(Cargo.PICK_RADIUS)
	for item in _cargo:
		if item.inside(): continue
		var owner_train := item.get_parent().get_parent() as Train
		if owner_train != null and not owner_train.is_stopped():
			continue
		var owner_bus := item.get_parent().get_parent() as RoadCar
		if owner_bus != null and not owner_bus.can_board(): continue
		var distance := item.global_position.distance_to(world_pos)
		if distance <= best:
			nearest = item
			best = distance
	if nearest != null and nearest.get_parent() is Station:
		return nearest.get_parent().top_parcel_for(nearest) as Cargo
	return nearest


## Zoomed far out, screen-sized pick radii overlap neighbours; a locomotive,
## wagon or station building closer to the tap than the crate keeps the tap.
func _cargo_outranked(item: Cargo, pos: Vector2) -> bool:
	var own := item.global_position.distance_to(pos)
	if _tool == Toolbar.Action.HAND:
		for feature in _features:
			if feature.kind == "playground" and feature.swing_hit(pos) and feature.to_global(feature.Art.project(feature.Art.SWING_PIVOT)).distance_to(pos) < own - 0.5: return true
	for car in _cars:
		var nose := Rect2(8, -14, 22, 28) if car.kind == RoadKind.TRUCK else Rect2(16, -14, 16, 28) if car.kind == "bus" else Rect2(9, -10, 9, 20)
		if nose.has_point(car.to_local(pos)): return true
	for train in _trains:
		for car in train.cars:
			if car.global_position.distance_to(pos) < own - 0.5: return true
	for station in _all_stations():
		if station.hit_test(pos) and station.to_global(station.building_center()).distance_to(pos) < own: return true
	return false


## A character standing in front of a house shows a thought bubble with a place it
## could go to, but only a place that exists: a playground and/or a garden.
## A character that has been playing for a while wishes to go home instead.
func _refresh_wishes() -> void:
	var places: Array[String] = []
	for kind in ["playground", "garden"]:
		if _features.any(func(feature): return feature.kind == kind): places.append(kind)
	# A boat trip is only worth a bubble where a boat really sails to a reachable
	# pier with room for another passenger. The routes are checked once for the
	# whole pass, not once per figure.
	var piers: Array = sailing_piers()
	if not piers.is_empty(): places.append("boat")
	_assign_flags()
	if not riding_stations().is_empty(): places.append("trip")
	if not riding_bus_stops().is_empty(): places.append("bus")
	_wish_zoom = _camera.zoom.x
	var size := maxf(1.0, 1.0 / _wish_zoom)
	# One context for this pass only: yard occupancy counted once, and each
	# figure's house is computed once here (the assignment below cannot change
	# _house_in_front_of() inside _wish_for, which reads no wish/home state).
	var ctx := _wish_pass_context()
	# Who holds which place at an observatory is listed once for the pass.
	if _walks != null: _walks.gazing.begin_pass()
	for item in _cargo:
		# A figure standing in front of a free house belongs to it from then on;
		# a house that already has its resident is not taken over.
		var house := _house_in_front_of(item, ctx["houses"])
		if house != null and house.resident() == null: item.home = house
		ctx["house"] = house
		item.set_wish(_wish_for(item, places, piers, ctx), size)
	if _walks != null: _walks.gazing.end_pass()
	_refresh_wish_crowding()
	if _crate_wishes != null:
		_crate_wishes.set_view(_wish_zoom, christmas_active())
	# The switches' gold band follows the zoom (never redrawn while the
	# 2D map is hidden in 3D); each redraws only when its size changes.
	if not in_3d():
		for junction in _switches: junction.set_band_zoom(_wish_zoom)


## Retain proximity per pair, so entering and leaving a group is symmetric.
var _wish_near_pairs: Dictionary = {}

func _refresh_wish_crowding() -> void:
	var active: Array = []
	var positions: Array[Vector2] = []
	var badges: Array[String] = []
	var index_of := {}
	for item in _cargo:
		if not is_instance_valid(item): continue
		if item.wish.is_empty() or not item.visible or item.inside():
			item.wish_compact = false
			item.wish_side = ""
			item.wish_hidden = false
			item.wish_neighbor_id = 0
			continue
		# Positions and badges are read once per pass: neither changes while
		# crowding runs (wish_badge() is pure in wish/journey_wish).
		index_of[item] = active.size()
		active.append(item)
		positions.append(item.global_position)
		badges.append(item.wish_badge())
	var pairs := {}
	var neighbors := {}
	for item in active: neighbors[item] = []
	# Same i/j order and neighbor append order as before; only the work per
	# pair drops: positions are cached, and the pair key (full 64-bit ids)
	# is allocated only for pairs that can be near. Below 86 the pair always
	# counts; in the 86-108 band the previous pass decides (hysteresis).
	var enter_sq := 86.0 * 86.0
	var exit_sq := 108.0 * 108.0
	for i in active.size():
		var a: Cargo = active[i]
		for j in range(i + 1, active.size()):
			var distance_sq := positions[i].distance_squared_to(positions[j])
			# Strict predicates as in the original distance < limit*limit, so
			# a NaN distance (should one ever occur) is excluded, not paired.
			if not (distance_sq < exit_sq): continue
			var b: Cargo = active[j]
			var id_a := a.get_instance_id()
			var id_b := b.get_instance_id()
			var key := "%s:%s" % [mini(id_a, id_b), maxi(id_a, id_b)]
			if not (distance_sq < enter_sq) and not _wish_near_pairs.has(key): continue
			pairs[key] = true
			neighbors[a].append(b)
			neighbors[b].append(a)
	_wish_near_pairs = pairs
	# Connected components of equal wishes use the first cargo as stable owner.
	var visited := {}
	for item in active:
		item.wish_hidden = false
	for item in active:
		if visited.has(item): continue
		var pending := [item]
		visited[item] = true
		while not pending.is_empty():
			var current: Cargo = pending.pop_back()
			for other: Cargo in neighbors[current]:
				if visited.has(other) or other.wish != item.wish or badges[index_of[other]] != badges[index_of[item]]: continue
				visited[other] = true
				other.wish_hidden = true
				pending.append(other)
	# Compare visible representatives only; closest neighbor determines direction.
	for item: Cargo in active:
		if item.wish_hidden:
			item.wish_compact = false
			item.wish_side = ""
			item.wish_neighbor_id = 0
			continue
		var nearest: Cargo = null
		var nearest_sq := INF
		for other: Cargo in neighbors[item]:
			if other.wish_hidden: continue
			var distance := positions[index_of[item]].distance_squared_to(positions[index_of[other]])
			if distance < nearest_sq:
				nearest = other
				nearest_sq = distance
		if nearest == null:
			item.wish_compact = false
			item.wish_side = ""
			item.wish_neighbor_id = 0
			continue
		var delta := positions[index_of[nearest]] - positions[index_of[item]]
		var same_neighbor := item.wish_neighbor_id == nearest.get_instance_id()
		var horizontal := absf(delta.x) >= absf(delta.y)
		if same_neighbor and item.wish_compact:
			horizontal = absf(delta.y) <= 1.3 * absf(delta.x)
		elif same_neighbor and not item.wish_side.is_empty():
			horizontal = absf(delta.x) > 1.3 * absf(delta.y)
		if horizontal:
			item.wish_side = ""
			item.wish_compact = true
		else:
			if not same_neighbor or item.wish_side.is_empty():
				item.wish_side = "l" if delta.y > 0 else "r"
			item.wish_compact = false
		item.wish_neighbor_id = nearest.get_instance_id()


## The house whose door the figure stands at, or null. Only a figure standing
## on the ground can stand at a door; one walking past or riding in a wagon does not.
## `houses` is the per-pass [[feature, door_area], ...] list from
## _wish_pass_context() in _features order; without it (older callers, input)
## the houses are scanned live, with the same typed to_local() test either way.
func _house_in_front_of(item: Cargo, houses = null) -> Node2D:
	if item.character_kind.is_empty() or item == _dragged_cargo or item.inside() or not item.visible or item.is_moving(): return null
	# A visitor of the observatory only passes the doors it may stand by; none becomes its home.
	if item.get_parent() != _cargo_layer or (_walks != null and _walks.gazing.holds(item)): return null
	if houses != null:
		var at := item.global_position
		for pair in houses:
			if pair[1].has_point(pair[0].to_local(at)): return pair[0]
		return null
	for feature in _features:
		if not feature.is_house(): continue
		if _door_area(feature).has_point(feature.to_local(item.global_position)): return feature
	return null


## The area in front of the doors of a house.
func _door_area(feature: Node2D) -> Rect2:
	var art: Rect2 = feature.HouseArt.bounds(feature.kind)
	return Rect2(art.position.x - 24.0, art.end.y - 8.0, art.size.x + 48.0, 90.0)


## Whether the figure stands in a playground or a garden.
func _in_yard(item: Cargo) -> bool:
	var parent = item.get_parent()
	return parent != null and "kind" in parent and parent.kind in ["playground", "garden"]


## The house of a figure: its own if it still stands, otherwise the nearest free
## one. A figure without a house of its own (an older world) takes a free one.
func _home_of(item: Cargo) -> RailFeature:
	var own := item.home as RailFeature
	if own != null and is_instance_valid(own) and _features.has(own): return own
	return _nearest_free_house(item)


## The nearest house that still has room.
func _nearest_free_house(item: Cargo) -> RailFeature:
	var best: RailFeature = null
	var best_distance := INF
	for feature in _features:
		if not feature.is_house() or feature.resident() != null: continue
		var distance: float = feature.door_global().distance_to(item.global_position)
		if distance < best_distance:
			best_distance = distance
			best = feature
	return best


## `ctx` is the per-pass context from _refresh_wishes() (null for older
## callers without a precomputed pass: the house and yard occupancy are then
## read live, exactly as before).
func _wish_for(item: Cargo, places: Array[String], piers: Array, ctx = null) -> String:
	if item.character_kind.is_empty() or item == _dragged_cargo or item.inside() or not item.visible: return ""
	if item == _lifts.waiting: return _lifts.wish()
	# Looking up at an observatory a figure wishes for nothing; on its way there it shows
	# where it is going after dark (a loaded walk too), and through daybreak.
	if _walks != null:
		if _walks.gazing.looking(item): return ""
		if _walks.gazing.heading(item):
			return _walks.gazing.WISH if _walks.gazing.dark() or item.wish == _walks.gazing.WISH else ""
	# A passenger on a pier wishes for a boat to the other pier; one already
	# aboard keeps its destination quietly.
	if item.get_parent() is Boat: return ""
	if item.get_parent() is Pier: return _pier_wish(item, places, piers, ctx)
	# A figure already walking to its wish keeps it in view, only fainter (see Cargo).
	if item.is_moving() and not item.wish.is_empty(): return item.wish
	# On a platform the figure wishes for a trip to another station; in a wagon it keeps
	# its goal quietly. A figure walking keeps the wish it set off with; one standing
	# on the ground gets a fresh wish below.
	if item.get_parent() is Station or _is_bus_stop(item.get_parent()): return _trip_wish(item, places, piers, ctx)
	if not (item.get_parent() is Train.Car or item.get_parent() is RoadCar.Seat):
		item.trip_to = null
		item.arrived = false
	# The wish for the observatory is handed out by `tower_gazing.gd`; it holds while it is
	# dark and a spot is free.
	if _walks != null and item.wish == _walks.gazing.WISH and _walks.gazing.dark() and (item.get_parent() == _cargo_layer or _in_yard(item)) \
			and _walks.gazing.can_visit(item):
		return item.wish
	# One riding in a wagon or a bus passing a house has no wish.
	if item.get_parent() != _cargo_layer and item.play_slot.is_empty() and not _in_yard(item): return ""
	# Playing at a playground or a garden: after a while the figure wants to
	# go home, and says so as long as there is a house to go to.
	if not item.play_slot.is_empty() or _in_yard(item):
		if item.play_time >= PLAY_WISH_SECONDS and _home_is_free(item): return "house"
		return ""
	# Standing in front of a house: it wishes for a playground or a garden that
	# still has a free place; a full yard is not worth a bubble. The house was
	# already computed for this figure by _refresh_wishes() above; nothing on
	# the reachable path here can change that answer (only trip_to/arrived are
	# cleared, and _house_in_front_of reads neither), so reuse it when given.
	var in_front = null
	if ctx != null and ctx.has("house"):
		in_front = ctx["house"]
	elif ctx is Dictionary and ctx.has("houses"):
		in_front = _house_in_front_of(item, ctx["houses"])
	else:
		in_front = _house_in_front_of(item)
	if in_front != null:
		var open := _open_places(item, places, piers, ctx)
		if item.wish in ["trip", "bus"] and item.wish in places: return item.wish
		if open.is_empty(): open = _secondary_places(places)
		if open.is_empty(): return ""
		return _next_place_wish(item, open)
	# Anywhere on the ground — a footpath, a meadow — the figure still wants to go
	# somewhere. It only names a place that is actually free, so a full playground
	# or house does not keep it retrying, and falls back to its own free home.
	if item.get_parent() == _cargo_layer and not item.is_moving():
		var open := _open_places(item, places, piers, ctx)
		if item.wish in ["trip", "bus"] and item.wish in places: return item.wish
		if not open.is_empty(): return _next_place_wish(item, open)
		var secondary := _secondary_places(places)
		if not secondary.is_empty(): return _next_place_wish(item, secondary)
		if _home_is_free(item): return "house"
	return ""


## Piers where a boat can really carry a figure now: valid water, another
## reachable pier, a free waiting place and a sailing boat with a route here.
func sailing_piers() -> Array:
	if _boats.is_empty() or _season == "winter": return []
	var result: Array = []
	for pier in _features:
		if not is_instance_valid(pier) or pier.preview or pier.kind != "pier": continue
		if pier.access().is_empty() or pier.free_waiting_spot() == Vector2.INF: continue
		var reachable := false
		for other in piers_at(pier.lake_index()):
			if other == pier: continue
			if not pier_route(pier, other).is_empty():
				reachable = true
				break
		if not reachable: continue
		var boat_ready := false
		for boat in _boats:
			if not is_instance_valid(boat) or not boat.visible or not boat.autonomous or boat.held or boat.frozen: continue
			if not route_to_pier(boat.position, pier).is_empty():
				boat_ready = true
				break
		if boat_ready: result.append(pier)
	return result


## Hubs with a free platform and an available service.
func riding_stations() -> Array:
	return _all_stations().filter(func(station): return is_instance_valid(station) and station.flag >= 0 and _helpers.free_spot(station) != null and _trains.any(func(train): return station in train._stations and train._stations.size() >= 2))


func riding_bus_stops() -> Array:
	if not _cars.any(func(car): return is_instance_valid(car) and car.kind == "bus"): return []
	var stops := _features.filter(func(f): return is_instance_valid(f) and f.kind in FeatureKinds.BUS_STOPS and f.flag >= 0)
	return stops.filter(func(stop): return _helpers.free_spot(stop) != null and stops.any(func(other): return other != stop and _traffic.stops_connected(stop, other)))


func _secondary_places(places: Array[String]) -> Array[String]:
	var result: Array[String] = []
	for kind in ["trip", "bus"]:
		if kind in places: result.append(kind)
	return result


## Per-pass context for _refresh_wishes(), built fresh on every call and
## never cached across passes: for each playground/garden, the visible
## occupants per play slot as {"count", "sole"}, plus every house in
## _features order with its door area computed once. Nothing in a wish pass
## moves a figure or changes a play slot, so the counts stay exact for the
## pass; the public play_spots() remains the live query for input and 3D.
func _wish_pass_context() -> Dictionary:
	var occupancy := {}
	var houses: Array = []
	for feature in _features:
		if not is_instance_valid(feature): continue
		# Preview houses stay listed, exactly as the live scan sees them.
		if feature.is_house(): houses.append([feature, _door_area(feature)])
		if feature.preview: continue
		if feature.kind not in ["playground", "garden"]: continue
		var by_slot := {}
		for other in feature.get_children():
			if not ("play_slot" in other) or not other.visible: continue
			var slot: String = other.play_slot
			var entry: Dictionary = by_slot.get(slot, {"count": 0, "sole": null})
			entry["count"] = int(entry["count"]) + 1
			if int(entry["count"]) == 1: entry["sole"] = other
			by_slot[slot] = entry
		occupancy[feature.get_instance_id()] = by_slot
	# No "house" key yet: _refresh_wishes() sets it per figure before calling
	# _wish_for(), so ctx.has("house") means a computed house is present.
	return {"occupancy": occupancy, "houses": houses}


## Whether no other visible figure holds `slot` of `feature`. With a pass
## context the counts decide in O(1) (the figure never blocks its own slot);
## without one (ctx == null, older callers) the children are scanned live,
## exactly as play_spots() did.
func _play_slot_free(feature: Node2D, slot: String, item: Cargo, by_slot: Dictionary, live: bool) -> bool:
	if live:
		for other in feature.get_children():
			if other != item and "play_slot" in other and other.visible and other.play_slot == slot: return false
		return true
	var entry: Dictionary = by_slot.get(slot, {})
	if entry.is_empty(): return true
	var count := int(entry.get("count", 0))
	return count == 0 or (count == 1 and entry.get("sole") == item)


## The kinds from `places` that still have a free spot for this figure, in
## feature order (playgrounds/gardens as in _features, then piers) — the same
## order the old play_spots()-based query produced, without materializing
## every spot dict, pose and house door only to discard them. `ctx` is the
## per-pass context from _wish_pass_context(); null (older callers) reads
## occupancy live. An empty `piers` array still means "no piers", never
## "recompute the sailing piers" (that remains play_spots()'s null rule).
func _open_places(item: Cargo, places: Array[String], piers: Array, ctx = null) -> Array[String]:
	var open: Array[String] = []
	# A context without counted occupancy (like null) means: read live.
	var occupancy: Dictionary = {}
	var live: bool = true
	if ctx is Dictionary and ctx.has("occupancy"):
		occupancy = ctx["occupancy"]
		live = false
	for feature in _features:
		if not is_instance_valid(feature) or feature.preview: continue
		if feature.kind not in ["playground", "garden"]: continue
		var kind: String = feature.kind
		if kind not in places or kind in open: continue
		var by_slot: Dictionary = occupancy.get(feature.get_instance_id(), {})
		for slot in feature.Art.SLOTS:
			if _play_slot_free(feature, slot, item, by_slot, live):
				open.append(kind)
				break
	for feature in piers:
		if not is_instance_valid(feature) or feature.preview or feature not in _features: continue
		if feature == item.get_parent(): continue
		var kind: String = "boat" if feature.kind == "pier" else feature.kind
		if kind not in places or kind in open: continue
		if feature.free_waiting_spot(item) == Vector2.INF: continue
		open.append(kind)
	return open


## A home the figure can really enter (its own, or a free one for an older world).
func _home_is_free(item: Cargo) -> bool:
	var home := _home_of(item)
	return home != null and home.resident() == null


## The chosen place holds while the wish lasts; the next one alternates.
func _next_place_wish(item: Cargo, places: Array[String]) -> String:
	if item.wish in places: return item.wish
	return places[item.wish_turn % places.size()]


## The pennant colour of every station that has none yet: the first unused one.
func _assign_flags() -> void:
	_assign_flags_to(_all_stations())
	_assign_flags_to(_features.filter(func(feature): return feature.kind in FeatureKinds.BUS_STOPS))


func _assign_flags_to(places: Array) -> void:
	var used: Array = places.filter(func(place): return place.flag >= 0).map(func(place): return place.flag)
	var next := 0
	for place in places:
		if place.flag >= 0: continue
		while next in used: next += 1
		place.flag = next
		used.append(next)


func _is_bus_stop(node) -> bool:
	return node is RailFeature and node.kind in FeatureKinds.BUS_STOPS


## Resolves the next wish for a figure standing on a transit hub while it is
## on a multi-hop journey towards `item.journey_wish`.
func _journey_wish_for(item: Cargo, places: Array[String], piers: Array, mode: String, ctx = null) -> String:
	if item.journey_wish.is_empty(): return ""
	var valid := false
	if item.journey_wish == "house":
		valid = _home_is_free(item)
	elif item.journey_wish == "observatory":
		# Not bound to the dark: a figure under way at daybreak arrives and looks.
		valid = _walks.gazing.can_visit(item)
	else:
		valid = item.journey_wish in _open_places(item, places, piers, ctx)
	if not valid:
		item.journey_wish = ""
		return ""
	var step: Dictionary = _walks.plan_transit(item, item.journey_wish, piers)
	if step.is_empty():
		item.journey_wish = ""
		return ""
	if step.action == "walk_goal" or step.action == "walk_hub":
		item.trip_to = null
		return item.journey_wish
	if step.action == "ride":
		var dest: Node2D = step.hub
		item.arrived = false
		item.trip_to = dest
		if mode == "boat": return "boat%d" % dest.flag
		return ("bus%d" if mode == "bus" else "trip%d") % dest.flag
	return ""


## A figure standing on a platform wishes to ride to another station that a train
## serving this one also serves. The goal holds while it stays possible.
func _trip_wish(item: Cargo, places: Array[String], piers: Array, ctx = null) -> String:
	var here = item.get_parent()
	if not item.play_slot.is_empty() or here.flag < 0:
		item.trip_to = null
		item.journey_wish = ""
		return ""
	var bus := _is_bus_stop(here)
	if not item.journey_wish.is_empty():
		var planned := _journey_wish_for(item, places, piers, "bus" if bus else "train", ctx)
		if not planned.is_empty(): return planned
	# Just arrived: now it would like to play (or go home), so the child can carry
	# it there or it can walk / transfer on. Only a place with room counts; with
	# nowhere to go it rests instead of wishing to ride straight back.
	if item.arrived:
		item.trip_to = null
		var open := _open_places(item, places, piers, ctx)
		if not open.is_empty(): return _next_place_wish(item, open)
		if _home_is_free(item): return "house"
		return ""
	var options: Array = []
	if bus:
		for stop in _features:
			if stop != here and stop.kind in FeatureKinds.BUS_STOPS and stop.flag >= 0 and _traffic.stops_connected(here, stop): options.append(stop)
	else:
		for station in _all_stations():
			if station == here or station.flag < 0: continue
			if _trains.any(func(train): return here in train._stations and station in train._stations): options.append(station)
	if options.is_empty():
		item.trip_to = null
		return ""
	options.sort_custom(func(a, b): return a.flag < b.flag)
	if not is_instance_valid(item.trip_to) or item.trip_to not in options: item.trip_to = options[item.wish_turn % options.size()]
	return ("bus%d" if bus else "trip%d") % item.trip_to.flag


## A figure waiting on a pier wants the boat to another reachable pier. The
## chosen destination stays until it stops being possible; after leaving the
## boat the figure does not ask to go straight back, but goes on to a free
## playground, garden or its own free home.
func _pier_wish(item: Cargo, places: Array[String], piers: Array, ctx = null) -> String:
	var here = item.get_parent()
	if not here is Pier or here.lake_index() < 0:
		item.trip_to = null
		item.journey_wish = ""
		return ""
	if not item.journey_wish.is_empty():
		var planned := _journey_wish_for(item, places, piers, "boat", ctx)
		if not planned.is_empty(): return planned
	if item.arrived:
		item.trip_to = null
		# Never a boat straight back: the crossing has just ended.
		var open: Array[String] = []
		for kind in _open_places(item, places, piers, ctx):
			if kind != "boat": open.append(kind)
		if not open.is_empty(): return _next_place_wish(item, open)
		if _home_is_free(item): return "house"
		return ""
	return _boat_wish(item)


## A figure waiting on a pier asks for the boat to another reachable pier on the
## same lake. The chosen destination stays until it stops being possible; on
## winter ice the bubble hides, but the chosen pier waits for the thaw.
func _boat_wish(item: Cargo) -> String:
	if _season == "winter": return ""
	var here = item.get_parent()
	var options: Array = []
	for pier in piers_at(here.lake_index()):
		if pier == here or not is_instance_valid(pier) or pier.lake_index() != here.lake_index(): continue
		if pier_route(here, pier).is_empty(): continue
		options.append(pier)
	if options.is_empty():
		item.trip_to = null
		return ""
	options.sort_custom(func(a, b): return a.flag < b.flag)
	if not is_instance_valid(item.trip_to) or item.trip_to not in options:
		item.trip_to = options[item.wish_turn % options.size()]
	return "boat%d" % item.trip_to.flag


## While a lamp is being placed, the sockets of every playground show their rings.
func _update_socket_hints() -> void:
	var placing: bool = _feature_preview != null and _feature_preview.kind == "lamp"
	for feature in _features:
		if feature.kind == "playground": feature.set_socket_hint(placing)


## While a character is carried, free houses show their door and the hovered one lights up.
func _update_door_hints() -> void:
	var carrying := _dragged_cargo != null and not _dragged_cargo.character_kind.is_empty()
	for feature in _features:
		if not feature.is_house(): continue
		if not carrying or (feature.resident() != null and feature.resident() != _dragged_cargo): feature.set_door_hint(0)
		else: feature.set_door_hint(2 if feature.house_hit(_dragged_cargo.global_position) else 1)
	if _walks != null: _walks.gazing.update_hints(_dragged_cargo)


func _clear_door_hints() -> void:
	for feature in _features:
		if feature.is_house() or feature.kind == "observatory": feature.set_door_hint(0)


func _pick_up_cargo(item: Cargo, world_pos: Vector2) -> void:
	_dragged_cargo = item
	_drag_parent = item.get_parent() as Node2D
	_drag_local_pos = _helpers.platform_position(item) if _helpers != null else item.saved_position()
	if _helpers != null: _helpers.cancel_item_boarding(item)
	_drag_source_train = _drag_parent.get_parent() as Train
	_drag_source_bus = _drag_parent.get_parent() as RoadCar
	if _drag_source_bus != null: _drag_source_bus.loading_holds += 1
	if _drag_source_train != null:
		_drag_source_train.hold_for_loading()
	_drag_seat = -1
	if _drag_parent is Boat:
		_drag_seat = _drag_parent.unseat(item)
	elif "load_item" in _drag_parent:
		_drag_parent.load_item = null
	_drag_offset = item.global_position - world_pos
	item.journey_wish = ""
	item.reparent(_cargo_layer, true)
	item.lift()
	# The figure answers the touch before the child carries it away.
	item.react(true)
	_update_door_hints()


const DOOR_CRATE_OFFSETS := [
	Vector2(0, 22), Vector2(-34, 22), Vector2(34, 22),
	Vector2(0, 50), Vector2(-34, 50), Vector2(34, 50),
]


func _door_spot_clear_of_infra(point: Vector2) -> bool:
	if _roads != null and _roads.near_road(point, 10.0):
		return false
	for track in _tracks:
		if is_instance_valid(track) and track.curve != null:
			if track.curve.get_closest_point(point).distance_to(point) < 28.0:
				return false
	return true


func _pick_house_crate_spot(house: Node2D, exclude: Node2D) -> Vector2:
	var door: Vector2 = house.door_local()
	var fallback := Vector2.INF
	for offset in DOOR_CRATE_OFFSETS:
		var cand: Vector2 = house.to_global(door + offset)
		var occupied := false
		for item in _cargo:
			if item == exclude or not is_instance_valid(item) or not item.character_kind.is_empty() or not item.visible:
				continue
			if item.global_position.distance_to(cand) < 26.0:
				occupied = true
				break
		if occupied:
			continue
		if _door_spot_clear_of_infra(cand):
			return _cargo_layer.to_local(cand)
		if not fallback.is_finite():
			fallback = cand
	if fallback.is_finite():
		return _cargo_layer.to_local(fallback)
	return _cargo_layer.to_local(house.to_global(door + DOOR_CRATE_OFFSETS[0]))


func _drop_cargo(dragged := true) -> void:
	if not dragged and _drag_source_bus != null and _drag_source_bus.kind == RoadKind.TRUCK:
		_cancel_interaction()
		return
	if not dragged and _drag_parent != null and _drag_parent.get("kind") == "warehouse":
		_cancel_interaction()
		return
	var playground_target: Node2D
	var playground_slot := {}
	if not _dragged_cargo.character_kind.is_empty():
		for feature in _features:
			if feature.kind not in ["playground", "garden"]: continue
			var slot: Dictionary = feature.slot_at(_dragged_cargo.global_position, _dragged_cargo)
			if slot.is_empty(): continue
			if not slot.valid:
				_cancel_interaction()
				return
			playground_target = feature
			playground_slot = slot
			break
	# A character dropped on a house goes in through its door; one resident per house.
	var home: Node2D
	if not _dragged_cargo.character_kind.is_empty():
		for feature in _features:
			if not feature.is_house() or not feature.house_hit(_dragged_cargo.global_position): continue
			if feature.resident() != null:
				_cancel_interaction()
				return
			home = feature
			break
	var on_warehouse_ramp: Node2D = null
	if _dragged_cargo.character_kind.is_empty():
		for feature in _features:
			if feature.kind == "warehouse" and feature.platform_hit_test(_dragged_cargo.global_position):
				on_warehouse_ramp = feature
				break
	var wagon: Node2D = null
	var best := _screen_radius(LOAD_RADIUS)
	for train in _trains:
		var candidate := train.empty_wagon_at(_dragged_cargo.global_position, best)
		if candidate != null:
			wagon = candidate
			best = candidate.global_position.distance_to(_dragged_cargo.global_position)
	for loose in _loose_wagons:
		var distance: float = loose.position.distance_to(_dragged_cargo.position)
		if loose.load_item == null and distance < best:
			wagon = loose
			best = distance
	var seat := _bus_seat_at(_dragged_cargo.global_position, _dragged_cargo.character_kind.is_empty())
	if seat != null and on_warehouse_ramp != null:
		# A docked truck sits right beside the ramp; let the ramp win unless the
		# crate is dropped genuinely onto the truck's body/bed.
		var truck_node := seat.get_parent() as Node2D
		if truck_node == null or not Rect2(-29, -13, 58, 26).has_point(truck_node.to_local(_dragged_cargo.global_position)):
			seat = null
	if seat != null and seat.global_position.distance_to(_dragged_cargo.global_position) < best:
		# A tap can lift a nearby crate for feedback, never load the bed.
		if not dragged and _dragged_cargo.character_kind.is_empty():
			_cancel_interaction()
			return
		wagon = seat
	if home != null: wagon = null
	var bus := _road_car_at(_dragged_cargo.global_position)
	if bus != null and on_warehouse_ramp != null and not Rect2(-29, -13, 58, 26).has_point(bus.to_local(_dragged_cargo.global_position)):
		bus = null
	if home == null and wagon == null and (_train_at(_dragged_cargo.global_position, 30.0) != null or bus != null):
		# Bedna nad lokomotivou ÄŤi nepĹ™Ă­stupnĂ˝m vagonem nesmĂ­ vypadat jako naloĹľenĂˇ.
		_cancel_interaction()
		return
	if home != null:
		home.enter(_dragged_cargo, true)
	elif wagon != null:
		wagon.load_item = _dragged_cargo
		_dragged_cargo.place(wagon, Vector2.ZERO)
	else:
		var parent: Node2D = _cargo_layer
		for station in _all_stations():
			if station.platform_hit_test(_dragged_cargo.global_position):
				parent = station
				break
		for feature in _features:
			if feature.kind in FeatureKinds.BUS_STOPS and feature.platform_hit_test(_dragged_cargo.global_position): parent = feature
			elif feature.kind == "warehouse" and _dragged_cargo.character_kind.is_empty() and feature.platform_hit_test(_dragged_cargo.global_position):
				parent = feature
			if feature.kind == "pier" and not _dragged_cargo.character_kind.is_empty() and feature.platform_hit_test(_dragged_cargo.global_position):
				parent = feature
				# Putting a figure on a pier by hand is a new journey, even if it
				# has just arrived from another one.
				_dragged_cargo.arrived = false
				_dragged_cargo.trip_to = null
		var drop_local: Vector2 = parent.to_local(_dragged_cargo.global_position)
		if dragged and _dragged_cargo.character_kind.is_empty() and parent == _cargo_layer:
			for feature in _features:
				if feature.is_house() and feature.house_hit(_dragged_cargo.global_position):
					drop_local = _pick_house_crate_spot(feature, _dragged_cargo)
					break
		if "kind" in parent and parent.kind == "warehouse":
			var free_slot = parent.nearest_free_slot(_dragged_cargo.global_position)
			if free_slot == null:
				_cancel_interaction()
				return
			drop_local = free_slot
		# Let go at an observatory, a figure goes in or takes a free spot and looks up. A mere tap
		# moves nobody there, except one already standing on a spot, which looks on.
		var tower_spot := {}
		if parent == _cargo_layer and playground_target == null and _walks != null and not _dragged_cargo.character_kind.is_empty():
			var at: Vector2 = _dragged_cargo.global_position
			tower_spot = _walks.gazing.drop_goal(_dragged_cargo, at)
			if not dragged and not tower_spot.is_empty() and (tower_spot.slot == _walks.gazing.ENTER or tower_spot.point.distance_to(at) >= _walks.gazing.ON_SPOT): tower_spot = {}
			if not tower_spot.is_empty() and tower_spot.slot != _walks.gazing.ENTER: drop_local = parent.to_local(tower_spot.point)
		_dragged_cargo.place(parent, drop_local)
		if playground_target != null: playground_target.attach(_dragged_cargo, playground_slot.slot)
		if not tower_spot.is_empty(): _walks.gazing.take_dropped(_dragged_cargo, tower_spot)
	if _drag_source_train != null:
		_drag_source_train.release_loading()
	if _drag_source_bus != null: _drag_source_bus.loading_holds = maxi(0, _drag_source_bus.loading_holds - 1)
	_dragged_cargo.react_to_horn(_dragged_cargo.global_position, true)
	_dragged_cargo = null
	_drag_parent = null
	_drag_source_train = null
	_drag_source_bus = null
	_clack.play()
	_commit_object_action()


# --- Zastávky, houkání, svátky, počasí a nastavení ----------------------------

func _refresh_station_stops() -> void:
	_landscape.invalidate_clearance()
	_network.refresh()
	for train in _trains:
		_refresh_train_stations(train)
	_refresh_loose_wagons()
	for feature in _features: feature.rebind(_tracks)
	_depots = _features.filter(func(feature): return feature.kind == "depot")
	_streams.refresh()
	# Signals follow the tracks through every edit (split, joined,
	# extended, erased): re-match their records to the rebuilt rails.
	if _rail_signals != null: _rail_signals.resolve()


## Changing a train's graph edge changes its stops, not the world's geometry.
func _refresh_train_stations(train: Train) -> void:
	train.network = _network
	train._update_network_bounds()
	if multiple_stations_enabled:
		var offsets: Array[float] = []
		for station in _all_stations():
			var offset: float = station.stop_offset_for(train)
			if offset >= 0:
				offsets.append(offset)
		train.set_station_offsets(offsets)
	else:
		train.set_station_offset(_station.stop_offset_for(train) if _station != null else -1.0)
	train.configure_stations(_all_stations())


func _honk_train(train: Train, direction := 0.0) -> void:
	train.honk(direction)
	_request_save()
	for feature in _features: feature.react_to_horn(train.cars[0].global_position)
	for item in _cargo: item.react_to_horn(train.cars[0].global_position, true)


func _toggle_evening() -> void:
	_set_evening(not _evening)


func _set_evening(value: bool) -> void:
	# The bool view: true enters "evening" from "day" (and stays in "night"
	# when already there, matching the WorldState setter); false is "day".
	if value:
		if _day_phase == "day": _set_day_phase("evening")
	else:
		_set_day_phase("day")


func _open_sky_settings() -> void:
	_sky_panel.open(self, _toolbar.ui_scale())
	if view_mode != null and is_instance_valid(view_mode): view_mode._sync_free_drive_hud()


func _on_sky_panel_closed() -> void:
	if view_mode != null and is_instance_valid(view_mode): view_mode._sync_free_drive_hud()


## II-F advanced sky panel: a device preference changed in `sky_state`
## (place, time source, star style, seasonal day length…). Persist it like
## the Obloha switch, drop the cached Sun events (place/date may have
## moved) and re-sample the light so both views follow at once.
func _apply_sky_preference() -> void:
	cancel_sky_date_scrub()
	if persistence_enabled:
		_save_sky_preference()
	# Time-source change (the panel's mode buttons and custom-date
	# steppers both land here): reset the day-clock floor to the new
	# source's date before sampling, so no floor from the previous
	# source can anchor a manual phase to the wrong season's events
	# (review fix3 point 1). Place/style changes keep the floor.
	var source_key := _sky_preference_source_key()
	if source_key != _sky_pref_source_key:
		_sky_pref_source_key = source_key
		sky_state.time.reset_cycle_floor(_season, _season_auto, _season_progress_for_sky())
	_day_events_key = ""
	_apply_environment()
	if view_mode != null and is_instance_valid(view_mode) and view_mode.has_method("apply_sky_mode"):
		view_mode.apply_sky_mode()


## Identity of the day-clock date source for `_apply_sky_preference`:
## mode + custom datetime + the session date offset, so any source
## change (including resetting the offset to Today) drops the cycle
## floor before the next sample.
func _sky_preference_source_key() -> String:
	return "%s|%d-%02d-%02d %02d:%02d|%d" % [sky_state.time_mode, sky_state.custom_year, sky_state.custom_month, sky_state.custom_day, sky_state.custom_hour, sky_state.custom_minute, sky_state.time.date_offset_days]


## Today's LOCAL civil date [year, month, day] (the offset in force
## at the current instant — never the UTC date).
func sky_local_today_date() -> Array:
	return sky_state.time.local_today_date()


## The civil date the sky currently shows: the loaded events' date
## shifted by the live scrub preview while one runs, otherwise the
## day clock's used date (today + session offset, floor included).
func sky_displayed_date() -> Array:
	# During a preview the shown date rides the LIVE authoritative
	# clock date plus the shift (never a date frozen at gesture
	# start), so an automatic wrap mid-drag rolls the previewed
	# date with it and the release commit lands on the exact
	# rolled date with no backward jump.
	var authoritative := sky_state.time.clock_civil_date(_season, _season_auto, _season_progress_for_sky())
	if _sky_date_preview_active:
		return _shift_date(authoritative, roundi(sky_state.time.live_preview_shift_days))
	return authoritative


func is_sky_date_preview_active() -> bool:
	return _sky_date_preview_active


## Ends the bar's armed gesture after Main ended the preview
## (commit or external-mutation cancel): the bar drops its
## pointer/hold state so the stale finger's release commits
## nothing.
func _notify_sky_date_bar_preview_ended() -> void:
	_sky_date_preview_generation += 1
	if view_mode != null and is_instance_valid(view_mode) and view_mode.has_method("_notify_sky_date_preview_ended"):
		view_mode._notify_sky_date_preview_ended(_sky_date_preview_generation)


func is_sky_date_today() -> bool:
	# Derived from the date actually shown: after an automatic
	# rollover onto tomorrow the Today dot turns off even though
	# the session offset is still zero.
	return sky_displayed_date() == sky_local_today_date()


## The 3D Sky Date bar's one door to the sky date (session only):
## shifts today's local date by whole days while keeping the manual
## day phases and the automatic day cycle running on the shifted
## date (never a switch to the fixed "custom" source). The offset
## itself is never persisted, so the next launch starts on Today.
##
## Preview lifecycle (unified for track scrubbing AND arrow
## hold-repeat): a `defer_sun_events` call changes NOTHING
## authoritative — no time_mode switch, no offset write, no disk
## write; it only arms the preview (capturing the authoritative
## date/mode/offset) and sets the live JD shift, so the sky moves
## smoothly while `_ensure_day_events()` keeps running normally on
## the authoritative clock. The commit call (`defer_sun_events ==
## false`, used on any normal release and for discrete taps)
## clears the preview, switches into "real_date_game_time" and
## persists that mode change (only on the actual change — never
## per drag frame), resets the cycle floor and publishes the new
## date's events + light sample in the same step. Cancelling (see
## `cancel_sky_date_scrub`) restores the pre-preview state with
## zero disk writes, because the preview never touched it.
func set_sky_date_offset(offset_days: int, defer_sun_events := false) -> void:
	var time := sky_state.time
	var clamped := clampi(offset_days, -3660, 3660)
	if defer_sun_events:
		if not _sky_date_preview_active:
			_sky_date_preview_base_date = time.clock_civil_date(_season, _season_auto, _season_progress_for_sky())
			_sky_date_preview_start_offset = time.date_offset_days
			_sky_date_preview_start_mode = sky_state.time_mode
			_sky_date_preview_active = true
		var target := _shift_date(time.local_today_date(), clamped)
		# Shift against the CURRENT live authoritative date, never
		# the date captured at gesture start: after automatic wraps
		# mid-drag the rolled days must not be added a second time
		# (holding Aug 20 across 2 wraps then dragging to Sep 1
		# lands on Sep 1, not Sep 3).
		var auth_now := time.clock_civil_date(_season, _season_auto, _season_progress_for_sky())
		var base_noon := SkyMath.julian_date(int(auth_now[0]), int(auth_now[1]), int(auth_now[2]), 12, 0, 0.0, 0)
		var target_noon := SkyMath.julian_date(int(target[0]), int(target[1]), int(target[2]), 12, 0, 0.0, 0)
		time.live_preview_shift_days = target_noon - base_noon
		return
	_clear_sky_date_preview()
	_commit_hybrid_date_offset(clamped)
	if _refresh_day_light(true):
		_apply_light_change()
	if view_mode != null and is_instance_valid(view_mode) and view_mode.has_method("apply_sky_mode"):
		view_mode.apply_sky_mode()


## Clears a running Sky Date scrub preview without touching authoritative state.
func _clear_sky_date_preview() -> void:
	var was_previewing := _sky_date_preview_active
	_sky_date_preview_active = false
	_sky_date_preview_base_date = []
	_sky_date_preview_start_mode = ""
	sky_state.time.live_preview_shift_days = 0.0
	if was_previewing:
		_notify_sky_date_bar_preview_ended()


## Switches into "real_date_game_time" at `offset_days`, resets the day-clock
## floor, drops any frozen instant, and publishes the target date's Sun events.
func _commit_hybrid_date_offset(offset_days: int) -> void:
	var time := sky_state.time
	if sky_state.time_mode != "real_date_game_time":
		sky_state.time_mode = "real_date_game_time"
		if persistence_enabled:
			_save_sky_preference()
	time.date_offset_days = clampi(offset_days, -3660, 3660)
	_sky_pref_source_key = _sky_preference_source_key()
	time.reset_cycle_floor(_season, _season_auto, _season_progress_for_sky())
	if time.time_paused:
		# The frozen instant itself moves to the settled date (time
		# progression stays paused).
		time.drop_frozen()
	_day_events_key = ""
	_ensure_day_events()


## Moves the sky to an exact UTC Julian Date as one undoable step (explicit
## tap from the Celestial Atlas). Uses "real_date_game_time" with the matching
## `date_offset_days`, manual mode, and the phase derived from the instant via
## `_land_manual_on_jd`. Refuses paused simulation, non-finite / out-of-range
## instants and (unless `allow_day_phase`) phase "day". The daytime
## option exists only for the eclipse jump (high-Sun totality, e.g.
## Reykjavik): the good-time finder keeps the ordinary policy. The
## eclipse caller pre-checks the full destination with the one
## shared SunMoon.eclipse_jump_ok rule before committing anything.
func go_to_sky_instant(jd_utc: float, allow_day_phase := false) -> bool:
	if simulation_paused or not is_finite(jd_utc):
		return false
	var time := sky_state.time
	var offset_min := time.hybrid_offset_minutes_at_jd(jd_utc)
	var target_fields := SkyMath.calendar_from_julian_date(jd_utc + float(offset_min) / 1440.0)
	var target_year := int(target_fields["year"])
	if target_year < SunMoon.SUPPORTED_YEAR_MIN or target_year > SunMoon.SUPPORTED_YEAR_MAX:
		return false
	var target_date := [target_year, int(target_fields["month"]), int(target_fields["day"])]
	var today := time.local_today_date()
	var offset_days := roundi(SkyTime._date_noon_jd(target_date) - SkyTime._date_noon_jd(today))
	if absi(offset_days) > 3660:
		return false
	var sun := SunMoon.sun_state(jd_utc, sky_state.latitude_deg, sky_state.longitude_deg)
	var ahead := SunMoon.sun_state(jd_utc + 240.0 / 86400.0, sky_state.latitude_deg, sky_state.longitude_deg)
	var behind := SunMoon.sun_state(jd_utc - 240.0 / 86400.0, sky_state.latitude_deg, sky_state.longitude_deg)
	var rising := float(ahead["alt_deg"]) >= float(behind["alt_deg"])
	var target_phase := DayLight.derive_phase(float(sun["alt_deg"]), rising)
	if (target_phase == "day" and not allow_day_phase) or target_phase not in WorldState.DAY_PHASES:
		return false
	_flush_pending_fresh_sky_save()
	var before := _capture_history_state()
	_clear_sky_date_preview()
	_commit_hybrid_date_offset(offset_days)
	_day_auto = false
	world_state.set_day_phase(target_phase)
	time.clock_mode = "manual"
	_land_manual_on_jd(jd_utc)
	_day_progress = time.progress_for_jd(jd_utc)
	time.set_clock_progress(_day_progress)
	_apply_environment()
	if view_mode != null and is_instance_valid(view_mode) and view_mode.has_method("apply_sky_mode"):
		view_mode.apply_sky_mode()
	if record_object_history:
		_push_history({"kind": "state", "before": before, "after": _capture_history_state(), "restore_sky_clock": true})
	_request_save()
	return true


## Back to Today: the hybrid source at zero session offset.
func reset_sky_date_today() -> void:
	set_sky_date_offset(0, false)


## "Teď" (the Environment menu's real-now button, and the fresh-install
## start): the playable world follows the real outside — today's real
## local season, the real calendar date and the real time of day.
## One undoable, savable step like a season pick; with
## `record_history == false` (brand-new world) it only initializes.
func activate_real_now(record_history := true) -> void:
	cancel_sky_date_scrub()
	if record_history:
		# An explicit tap is an explicit sky change: flush any deferred
		# fresh-install save before switching modes below.
		_flush_pending_fresh_sky_save()
	var before: Dictionary = _capture_history_state() if record_history else {}
	var time := sky_state.time
	_season = time.real_local_season()
	_season_auto = false
	_season_auto_remaining = season_auto_interval_seconds()
	if sky_state.time_mode != "real":
		sky_state.time_mode = "real"
		# Automatic fresh-install activation (record_history == false)
		# stays in memory while a fresh save is pending; the first world
		# save (or any explicit sky change) flushes it.
		if persistence_enabled and not _pending_fresh_sky_save:
			_save_sky_preference()
	time.date_offset_days = 0
	time.live_preview_shift_days = 0.0
	if time.time_paused:
		time.drop_frozen()
	_day_auto = true
	time.reset_cycle_floor(_season, _season_auto, _season_progress_for_sky())
	_sky_pref_source_key = _sky_preference_source_key()
	_day_events_key = ""
	_apply_environment()
	if record_history:
		if record_object_history:
			_push_history({"kind": "state", "before": before, "after": _capture_history_state(), "restore_sky_clock": true})
		_request_save()


## True while the world sits exactly in "Teď": real time source, the
## automatic day cycle deriving the real phase, the real local season
## by hand, and no Planetarium date shift.
func is_real_now_active() -> bool:
	return sky_state.time_mode == "real" and _day_auto and not _season_auto \
		and _season == sky_state.time.real_local_season() \
		and sky_state.time.date_offset_days == 0


## Live outside state for the "Teď" button artwork (Okýnko ven + analog
## clock): the real local season, the phase the real sky shows right
## now, the real local hour/minute and the real Moon — computed from
## the device clock WITHOUT touching the running world, so the button
## always pictures the true outside even when the game is set elsewhere.
func real_now_preview_info() -> Dictionary:
	_real_now_preview_calls += 1
	var time := sky_state.time
	var unix_sec := time.now_unix()
	var jd := SkyMath.julian_date_from_unix(unix_sec)
	var sun_alt := float(SunMoon.sun_state(jd, sky_state.latitude_deg, sky_state.longitude_deg)["alt_deg"])
	var alt_plus := float(SunMoon.sun_state(jd + 240.0 / 86400.0, sky_state.latitude_deg, sky_state.longitude_deg)["alt_deg"])
	var alt_minus := float(SunMoon.sun_state(jd - 240.0 / 86400.0, sky_state.latitude_deg, sky_state.longitude_deg)["alt_deg"])
	var moon := SunMoon.moon_state(jd, sky_state.latitude_deg, sky_state.longitude_deg)
	var hms := time.local_now_hms()
	return {
		"season": time.real_local_season(),
		"phase": DayLight.derive_phase(sun_alt, alt_plus >= alt_minus, _day_phase),
		"hour": int(hms[0]),
		"minute": int(hms[1]),
		"moon_phase": float(moon.get("phase", 0.0)),
		"moon_waxing": bool(moon.get("waxing", true)),
		"active": is_real_now_active(),
	}


## Season picks (and the season cycle toggle) return the sky to the
## plain game source at zero date offset — ground and sky follow the
## picked season together, exactly as before "Teď" existed. Persists
## the mode only when it actually changes.
func _enter_game_season_source() -> void:
	var time := sky_state.time
	var changed := false
	if sky_state.time_mode != "game":
		sky_state.time_mode = "game"
		changed = true
	if time.date_offset_days != 0:
		time.date_offset_days = 0
		changed = true
	time.live_preview_shift_days = 0.0
	if changed:
		_sky_pref_source_key = _sky_preference_source_key()
		if persistence_enabled:
			_save_sky_preference()


## Leaving "real" by hand (a manual phase pick, or switching the day
## cycle off) keeps today's real calendar date: the hybrid source at
## zero offset, so tapping "Noc" during the day after "Teď" shows
## tonight's real sky. Any other source keeps its mode and offset.
func _leave_real_mode_for_manual_clock() -> void:
	if sky_state.time_mode != "real":
		return
	sky_state.time_mode = "real_date_game_time"
	sky_state.time.date_offset_days = 0
	_sky_pref_source_key = _sky_preference_source_key()
	if persistence_enabled:
		_save_sky_preference()


## Cancels a running preview (scrub or hold-repeat): the preview
## never changed the authoritative mode/offset or the disk, so
## cancelling only drops the JD shift and resamples the light at
## the authoritative instant — zero disk writes, no stale state.
## No-op without an active preview. External clock mutations
## (day phase picks, day-auto toggles, undo/redo, season changes,
## panel preference changes) call this first.
func cancel_sky_date_scrub() -> void:
	if not _sky_date_preview_active:
		return
	_sky_date_preview_active = false
	_sky_date_preview_base_date = []
	_sky_date_preview_start_mode = ""
	sky_state.time.live_preview_shift_days = 0.0
	_notify_sky_date_bar_preview_ended()
	if _refresh_day_light(true):
		_apply_light_change()


## Status block for the advanced sky panel: local civil date/time of the
## day-clock instant, that date's sunrise/sunset (local, "—" in polar
## day/night) and the Moon's illuminated share in percent. Everything
## derives from the displayed (possibly frozen) JD: the offset is the
## one in force at that instant and the events are those of its civil
## date, never of the still-running source behind a pause.
func sky_panel_status() -> Dictionary:
	_ensure_day_events()
	var time := sky_state.time
	var progress := _season_progress_for_sky()
	var jd := sky_state.resolve_jd_utc(_season, _season_auto, progress)
	var offset := time.offset_at_jd(jd)
	var fields := SkyMath.calendar_from_julian_date(jd + float(offset) / 1440.0)
	var shown_date := [int(fields["year"]), int(fields["month"]), int(fields["day"])]
	var events := _events_for_display_date(shown_date, jd)
	var moon: Dictionary = SunMoon.moon_state(jd, sky_state.latitude_deg, sky_state.longitude_deg)
	# Each event is formatted with the offset in force at ITS instant
	# (review P1): on a DST day the displayed hour can still be CET
	# while sunrise is already CEST (and vice versa in autumn).
	return {
		"date": CelestialCatalog.date_text(int(fields["day"]), int(fields["month"]), int(fields["year"])),
		"time": "%02d:%02d" % [int(fields["hour"]), int(fields["minute"])],
		"sunrise": _local_time_text(_event_on_date(events.get("rises_jd_utc", []), shown_date, time), time),
		"sunset": _local_time_text(_event_on_date(events.get("sets_jd_utc", []), shown_date, time), time),
		"moon_percent": roundi(clampf(float(moon.get("illuminated_fraction", 0.0)), 0.0, 1.0) * 100.0),
	}


## The stored Sun events whose civil day contains the displayed JD
## (prev/cur/next of the day clock); empty when none matches.
func _events_for_display_date(shown_date: Array, jd: float) -> Dictionary:
	var key := _day_key_for_date(shown_date)
	if _day_events_cache.has(key):
		return _day_events_cache[key]
	for events in [sky_state.time.clock_events_prev, sky_state.time.clock_events, sky_state.time.clock_events_next]:
		if events.is_empty():
			continue
		var start = events.get("day_start_jd_utc")
		var end = events.get("day_end_jd_utc")
		if (start is float or start is int) and (end is float or end is int) and float(start) <= jd and jd < float(end):
			return events
	return {}


## First event of a rises/sets list falling on the shown civil date
## (in the event's own offset — a DST-day sunrise belongs to the date
## its CEST wall clock shows, not to the CET reading before the jump).
static func _event_on_date(list: Array, shown_date: Array, sky_time) -> Variant:
	for value in list:
		if not (value is float or value is int) or not is_finite(float(value)):
			continue
		var offset_minutes: int = sky_time.offset_at_jd(float(value)) if sky_time != null else 0
		var fields := SkyMath.calendar_from_julian_date(float(value) + float(offset_minutes) / 1440.0)
		if int(fields["year"]) == int(shown_date[0]) and int(fields["month"]) == int(shown_date[1]) and int(fields["day"]) == int(shown_date[2]):
			return float(value)
	return null


func _local_time_text(jd_value, sky_time) -> String:
	if not (jd_value is float or jd_value is int) or not is_finite(float(jd_value)): return "—"
	var offset_minutes: int = sky_time.offset_at_jd(float(jd_value)) if sky_time != null else 0
	var fields := SkyMath.calendar_from_julian_date(float(jd_value) + float(offset_minutes) / 1440.0)
	return "%02d:%02d" % [int(fields["hour"]), int(fields["minute"])]


## The Obloha switch: flips between the astronomical and the classic sky
## and stores the choice as a device preference (never in the world save).
func _set_sky_astronomical(value: bool) -> void:
	if sky_astronomical == value: return
	sky_astronomical = value
	_toolbar.set_sky_astronomical(value)
	if persistence_enabled:
		_save_sky_preference()
	if view_mode != null and is_instance_valid(view_mode) and view_mode.has_method("apply_sky_mode"):
		view_mode.apply_sky_mode()


## Morning / Day / Evening / Night: one undoable, savable environment
## change. Picking a phase by hand always leaves automatic mode: a
## different phase restarts the clock at that phase's anchor (so
## re-enabling Auto later continues without a jump), while picking
## the currently derived phase only leaves automatic mode and keeps
## the instant.
## Lamps and windows follow the live `lights_on` through the `evening`
## view: manual Morning burns like Evening and Night.
func _set_day_phase(phase: String) -> void:
	if phase not in WorldState.DAY_PHASES: return
	# The same-phase no-op yields while "real" is active: an explicit
	# tap then still leaves "real" for today's real date (below).
	if not _day_auto and _day_phase == phase and sky_state.time_mode != "real": return
	cancel_sky_date_scrub()
	var before := _capture_history_state()
	# Capture the real instant BEFORE leaving "real": resolving after
	# the switch (hybrid source) near local midnight can land ~a day
	# off — 00:15 CEST is still yesterday in the game-date source.
	var jd_before := 0.0
	var was_real := sky_state.time_mode == "real"
	if was_real:
		jd_before = sky_state.resolve_jd_utc(_season, _season_auto, _season_progress_for_sky())
	# A manual phase pick leaves the real-time source for today's real
	# date at game time (tonight's sky stays tonight's date).
	_leave_real_mode_for_manual_clock()
	# Picking the phase the automatic clock currently shows only
	# leaves automatic mode: the instant stays (anchor + elapsed
	# inside its window), unlike picking another phase, which
	# restarts at that phase's anchor by design.
	var keep_instant := _day_auto and phase == _day_phase
	var progress_before := _day_progress
	if keep_instant:
		var sky_time := sky_state.time
		sky_time.clock_mode = "auto"
		sky_time.clock_phase = _day_phase
		sky_time.set_clock_progress(_day_progress)
		_ensure_day_events()
		if not was_real:
			jd_before = sky_state.resolve_jd_utc(_season, _season_auto, _season_progress_for_sky())
	_day_auto = false
	world_state.set_day_phase(phase)
	_ensure_day_events()
	if keep_instant:
		_land_manual_on_jd(jd_before)
		# Keep the automatic progress as well (day_progress is not
		# in history snapshots, the live value carries it): undoing
		# this pick returns to automatic mode at the same progress
		# instead of the phase anchor's.
		_day_progress = progress_before
	else:
		sky_state.time.set_manual_phase(phase)
		_day_progress = sky_state.time.progress_for_jd(sky_state.time.manual_anchor_jd()) if sky_state.time.manual_anchor_jd() > 0.0 else sky_state.time.anchor_progress(phase)
	sky_state.time.set_clock_progress(_day_progress)
	_apply_environment()
	if record_object_history:
		_push_history({"kind": "state", "before": before, "after": _capture_history_state(), "restore_sky_clock": true})
	_request_save()


## Lands the manual clock on `jd_before` after leaving automatic
## mode (cycle toggle off, or picking the derived phase): the
## derived phase's anchor of the cycle the instant belongs to,
## plus the exact elapsed part — preserved even outside the
## manual window (deep Night past midnight+2h, phase edges).
## The cycle is chosen by the instant's relation to the current
## cycle boundaries, never by the window end: an instant before
## this cycle's starting midnight belongs to the coming night
## (its anchor is that midnight minus 90 min), an instant at or
## past the cycle's own end to the next cycle — rolling the
## clock date forward when needed instead of anchoring a day off.
## With `seasonal_day_length` the automatic cycle spans exactly
## [midnight, midnight + 1 day), which can run past the next
## solar midnight when that span is shorter than a day: such an
## instant still belongs to THIS cycle (rolling would move the
## cycle date and undo would resume a day later), so the upper
## boundary is the mapping's own end, not the solar midnight.
func _land_manual_on_jd(jd_before: float) -> void:
	var sky_time := sky_state.time
	var bounds := sky_time._current_boundaries()
	var upper := float(bounds[bounds.size() - 1]) if not bounds.is_empty() else NAN
	if sky_time.seasonal_day_length and not bounds.is_empty():
		upper = float(bounds[0]) + 1.0
	# An instant in the previous cycle's tail (after midnight,
	# before dawn — e.g. leaving "real" at 00:15 CEST) keeps the
	# current date: the negative elapsed from the anchor resolves
	# to the exact instant without rolling the date a day ahead.
	# Only instants a full cycle away roll the date forward.
	if not bounds.is_empty() and is_finite(jd_before) \
			and (jd_before < float(bounds[0]) - 1.0 or jd_before >= upper):
		sky_time.roll_cycle_date_forward(_season, _season_auto, _season_progress_for_sky())
		_day_events_key = ""
		_ensure_day_events()
	sky_time.set_manual_phase(_day_phase, true)
	sky_time.set_manual_elapsed_for_jd(jd_before)


## Automatic day/night cycle (II-C): one undoable, savable choice like
## `season_auto`. Enabling starts from the progress of the current
## manual anchor (no time jump); changing only the speed keeps
## `day_progress`. The cycle itself never creates history steps or
## saves — see `_advance_day_clock`.
func set_day_auto(enabled: bool, minutes := -1) -> void:
	if minutes >= 0 and minutes not in WorldState.DAY_AUTO_INTERVALS: return
	var new_minutes := minutes if minutes >= 0 else _day_auto_minutes
	if enabled == _day_auto and new_minutes == _day_auto_minutes: return
	cancel_sky_date_scrub()
	var before := _capture_history_state()
	# Switching the cycle off by hand leaves "real" for today's real
	# date at game time (the current instant is kept by the landing).
	# Capture that instant while still in "real" first — resolving
	# in the hybrid source after the switch near local midnight
	# would land ~a day off (see _set_day_phase).
	var jd_before_real := NAN
	if not enabled and sky_state.time_mode == "real":
		jd_before_real = sky_state.resolve_jd_utc(_season, _season_auto, _season_progress_for_sky())
	if not enabled:
		_leave_real_mode_for_manual_clock()
	if enabled and not _day_auto:
		_ensure_day_events()
		sky_state.time.set_manual_phase(_day_phase, true)
		var jd := sky_state.resolve_jd_utc(_season, _season_auto, _season_progress_for_sky())
		sky_state.time.reset_manual_clock()
		_day_auto = true
		if minutes >= 0: _day_auto_minutes = minutes
		# An anchor before today's cycle midnight (the Night anchor)
		# inverts into the previous cycle: shift the civil date back
		# a day so the automatic mapping reproduces the same instant
		# instead of landing a day later at the same progress.
		var cycle_midnight := sky_state.time._cycle_midnight_jd()
		if is_finite(cycle_midnight) and jd < cycle_midnight:
			sky_state.time.day_date_offset -= 1
			_day_events_key = ""
		_day_progress = sky_state.time.progress_for_jd(jd)
		sky_state.time.set_clock_progress(_day_progress)
	else:
		var was_auto := _day_auto
		var jd_before := 0.0
		if was_auto and not enabled:
			# Automatic -> manual without a time jump: capture the
			# automatic instant first, then land the manual clock
			# on it (the derived phase's anchor plus the elapsed
			# part inside its window) instead of restarting at the
			# anchor. Picking a phase by hand (`_set_day_phase`)
			# still restarts at that phase's anchor by design.
			var sky_time := sky_state.time
			sky_time.clock_mode = "auto"
			sky_time.clock_phase = _day_phase
			sky_time.set_clock_progress(_day_progress)
			_ensure_day_events()
			jd_before = jd_before_real if is_finite(jd_before_real) else sky_state.resolve_jd_utc(_season, _season_auto, _season_progress_for_sky())
		_day_auto = enabled
		if minutes >= 0: _day_auto_minutes = minutes
		if was_auto and not enabled:
			_ensure_day_events()
			_land_manual_on_jd(jd_before)
	_apply_environment()
	if record_object_history:
		_push_history({"kind": "state", "before": before, "after": _capture_history_state(), "restore_sky_clock": true})
	_request_save()


## Deterministic day-clock step for tests (the `_process` twin): advances
## manual time inside its window or automatic progress, then samples the
## Sun/Moon/DayLight at once. A paused simulation ignores the step.
func advance_day_clock(seconds: float) -> void:
	_advance_day_clock(seconds, true)


func _advance_day_clock(seconds: float, force_sample: bool) -> void:
	# II-F: the Etapa I sky pause freezes the automatic clock too (manual
	# already stopped inside `advance_manual_clock`); without this the
	# progress ran on behind the frozen JD and jumped on unpause.
	if simulation_paused or sky_state.time.time_paused or not is_finite(seconds) or seconds <= 0.0:
		return
	sky_state.time.clock_phase = _day_phase
	sky_state.time.set_clock_progress(_day_progress)
	if _day_auto:
		sky_state.time.clock_mode = "auto"
		match sky_state.time_mode:
			"real":
				var now_unix := sky_state.time.now_unix()
				if _day_last_real_unix > 0.0 and absf(now_unix - _day_last_real_unix) > seconds + DAY_JUMP_THRESHOLD_SECONDS:
					_day_snap = true
				_day_last_real_unix = now_unix
			"custom":
				pass  # Fixed moment: renders/tests keep their instant.
			_:
				var minutes := _day_auto_minutes if _day_auto_minutes in WorldState.DAY_AUTO_INTERVALS else WorldState.DAY_AUTO_DEFAULT_MINUTES
				# Rollover rule (review fix3 P1, in SkyTime): the new
				# cycle date is max(seasonal date, previous cycle
				# date + 1 day) — no cumulative offset is kept, so
				# under a running season_auto the date returns to
				# the seasonal date at (almost) every wrap instead
				# of drifting out of the season window.
				var wraps := sky_state.time.add_clock_progress(seconds / (float(minutes) * 60.0), _season, _season_auto, _season_progress_for_sky())
				_day_progress = sky_state.time.clock_progress
				if wraps != 0:
					# Atomic publish (review fix3 P1): progress wrapped
					# inside `add_clock_progress` together with the
					# new cycle date, so the new date's Sun events
					# must land HERE, in the same step — not at the
					# next ~250 ms DayLight sample. Until then the
					# 3D sky would resolve the new ~0 progress
					# against the old boundaries and jump back
					# almost a day for up to a quarter second.
					_ensure_day_events()
	else:
		sky_state.time.clock_mode = "manual"
		if sky_state.time.manual_anchor_jd() <= 0.0:
			_ensure_day_events()
			sky_state.time.set_manual_phase(_day_phase, true)
		sky_state.time.advance_manual_clock(seconds, simulation_paused)
	if force_sample and _refresh_day_light():
		_apply_light_change()


func _season_progress_for_sky() -> float:
	if not _season_auto:
		return 0.0
	var interval := season_auto_interval_seconds()
	return clampf(1.0 - _season_auto_remaining / interval, 0.0, 1.0) if interval > 0.0 else 0.0


## Sun events of the current civil date plus both neighbours, cached
## by date + place + zone (SkyTime builds its ascending cycle
## boundaries around today's noon from the neighbours' event lists).
## The day-after-next's events are prefetched on a worker thread
## right after a date lands (neighbour +1 just landed synchronously
## or from the previous prefetch), so a one-day rollover normally
## finds both the new current date and its next neighbour ready.
## A manual season change (auto off)
## resets the day-clock cycle floor to the new season's date; the
## setters and the load/undo paths reset it too, this branch is the
## safety net for season changes that bypass them. Under
## `season_auto` the season transition is continuous (the next
## window starts where the previous ended) and the floor simply
## carries, so nothing accumulates across the transition.
## A neighbour whose prefetch is not ready yet is computed
## synchronously here (the rare fallback at production tempo,
## where the worker has seconds per day-step): publication is
## never deferred, so the day rollover, manual phase picks and
## loads all land their events in the same step as before.
func _ensure_day_events() -> String:
	# A Sky Date preview never suppresses this: the JD shift is a
	# purely additive live offset while the authoritative clock
	# (wrap, phase picks, undo, load) keeps publishing its events.
	var time := sky_state.time
	var progress := _season_progress_for_sky()
	if _season != _day_last_season:
		if not _season_auto:
			time.reset_cycle_floor(_season, _season_auto, progress)
		_day_last_season = _season
	var date := time.clock_civil_date(_season, _season_auto, progress)
	var key := _day_key_for_date(date)
	if key != _day_events_key:
		var prev_date := _shift_date(date, -1)
		var next_date := _shift_date(date, 1)
		var events_prev := _events_for_date_or_null(prev_date)
		var events := _events_for_date_or_null(date)
		var events_next := _events_for_date_or_null(next_date)
		if events_prev.is_empty():
			events_prev = _events_for_date(prev_date)
		if events.is_empty():
			events = _events_for_date(date)
		if events_next.is_empty():
			events_next = _events_for_date(next_date)
		var keep := [_day_key_for_date(prev_date), key, _day_key_for_date(next_date)]
		for cached_key in _day_events_cache.keys():
			if cached_key not in keep:
				_day_events_cache.erase(cached_key)
		_day_events_key = key
		time.set_clock_events(key, events, events_prev, events_next)
		_day_transit_alt = float(events.get("transit_alt_deg", NAN)) if events.get("transit_alt_deg") is float or events.get("transit_alt_deg") is int else NAN
		_start_day_prefetch(_shift_date(date, 2))
	else:
		_start_day_prefetch(_shift_date(date, 2))
	_pump_day_prefetch()
	return _day_events_key


static func _shift_date(date: Array, days: int) -> Array:
	var noon := SkyMath.julian_date(int(date[0]), int(date[1]), int(date[2]), 12, 0, 0.0, 0) + float(days)
	var fields := SkyMath.calendar_from_julian_date(noon)
	return [int(fields["year"]), int(fields["month"]), int(fields["day"])]


func _day_offset_for_date(date: Array) -> int:
	var time := sky_state.time
	if time.clock_use_eu_dst():
		return SkyTime.eu_dst_offset_minutes(int(date[0]), int(date[1]), int(date[2]))
	if sky_state.time_mode == "real":
		return time.clock_offset_minutes(_season, _season_auto, _season_progress_for_sky())
	return int(time.utc_offset_minutes)


func _day_key_for_date(date: Array) -> String:
	# The window-rule tag separates EU-rule windows from fixed-offset
	# ones at the same date+offset in the cache and the prefetch.
	return "%d-%02d-%02d|%d|%s|%.4f|%.4f" % [int(date[0]), int(date[1]), int(date[2]), _day_offset_for_date(date), sky_state.time.window_rule_tag(), sky_state.latitude_deg, sky_state.longitude_deg]


## Cache or finished-prefetch events for a date, {} when neither
## is ready — never computes on the main thread.
func _events_for_date_or_null(date: Array) -> Dictionary:
	var key := _day_key_for_date(date)
	if _day_events_cache.has(key):
		return _day_events_cache[key]
	var events := _take_day_prefetch(key)
	if not events.is_empty():
		_day_events_cache[key] = events
	return events


func _events_for_date(date: Array) -> Dictionary:
	var key := _day_key_for_date(date)
	var events := _events_for_date_or_null(date)
	if events.is_empty():
		_day_events_sync_count += 1
		events = SunMoon.sun_events(int(date[0]), int(date[1]), int(date[2]), sky_state.latitude_deg, sky_state.longitude_deg,
			_day_offset_for_date(date), sky_state.time.clock_use_eu_dst())
		_day_events_cache[key] = events
	return events


## Waits for the current prefetch task (even when stale) and clears it:
## every started task id is retired through the pool exactly once, so
## completed ids never accumulate across date changes.
func _retire_day_prefetch() -> void:
	if _day_prefetch_task != 0:
		WorkerThreadPool.wait_for_task_completion(_day_prefetch_task)
		_day_prefetch_task = 0
	_day_prefetch_key = ""
	_day_prefetch_holder = {}


## Consumes a finished prefetch for exactly this cache key, if ready.
func _take_day_prefetch(key: String) -> Dictionary:
	if _day_prefetch_hold:
		return {}
	if key != _day_prefetch_key or _day_prefetch_task == 0:
		return {}
	if not WorkerThreadPool.is_task_completed(_day_prefetch_task):
		return {}
	WorkerThreadPool.wait_for_task_completion(_day_prefetch_task)
	var raw = _day_prefetch_holder.get("events", {})
	_day_prefetch_task = 0
	_day_prefetch_key = ""
	_day_prefetch_holder = {}
	return raw if raw is Dictionary else {}


## Records the latest requested prefetch (the day-after-next
## lookahead that keeps one-day rollovers off the main thread)
## and pumps it into the single worker slot when free.
func _start_day_prefetch(target_date: Array) -> void:
	_day_prefetch_desired_key = _day_key_for_date(target_date)
	_day_prefetch_desired_date = target_date.duplicate()
	_pump_day_prefetch()


## Starts the worker computation for the last desired key as soon
## as the slot is free. A still-running task is only probed with
## the non-blocking `is_task_completed` query (called from every
## periodic sample via `_ensure_day_events`); `_retire_day_prefetch`
## is reached solely with a completed (or absent) task, so it
## never waits on a running computation.
func _pump_day_prefetch() -> void:
	if _day_prefetch_desired_key == "" or _day_prefetch_desired_key == _day_prefetch_key:
		return
	if _day_prefetch_task != 0 and not WorkerThreadPool.is_task_completed(_day_prefetch_task):
		return
	_retire_day_prefetch()
	var target_date: Array = _day_prefetch_desired_date
	if target_date.size() != 3:
		return
	var holder: Dictionary = {"events": null}
	_day_prefetch_holder = holder
	_day_prefetch_key = _day_prefetch_desired_key
	# Static bound callable, never a lambda: a lambda created here binds
	# this Main instance, and executing it on the worker after the
	# instance is freed crashed the process at quit (0xC0000005).
	_day_prefetch_task = WorkerThreadPool.add_task(Callable(SunMoon, "prefetch_events_into").bind(holder, int(target_date[0]), int(target_date[1]), int(target_date[2]), sky_state.latitude_deg, sky_state.longitude_deg, _day_offset_for_date(target_date), sky_state.time.clock_use_eu_dst()))


## Samples Sun/Moon and DayLight at the current clock instant. In manual
## mode the phase is the player's choice; in automatic mode the phase is
## derived (hysteresis) and written without a history step or a save.
## Returns true when the phase or the lamp state changed (the caller
## then applies the environment); color-only changes ride on the sample
## the views read (WorldView throttles/quantizes, Atmosphere every frame).
## While either pause is active the periodic sampling stops entirely
## (the `real` source included — resolving ahead would flip phases and
## lamps behind the player's back); forced calls from player actions
## (`_apply_environment`, weather) still sample at the frozen JD.
func _refresh_day_light(force := false) -> bool:
	if _day_refreshing:
		return false
	if not force and (simulation_paused or sky_state.time.time_paused or sky_state.time.clock_paused):
		return false
	_day_refreshing = true
	var time := sky_state.time
	time.clock_mode = "auto" if _day_auto else "manual"
	time.clock_phase = _day_phase
	time.set_clock_progress(_day_progress)
	_ensure_day_events()
	if not _day_auto:
		time.set_manual_phase(_day_phase, true)
	if _day_auto and sky_state.time_mode in ["real", "custom"]:
		# Authoritative (unshifted) JD for progress: a live date
		# preview must never perturb the real/custom clock.
		var source_jd := sky_state.resolve_authoritative_jd_utc(_season, _season_auto, _season_progress_for_sky())
		_day_progress = time.progress_for_jd(source_jd)
		time.set_clock_progress(_day_progress)
	var jd := sky_state.resolve_jd_utc(_season, _season_auto, _season_progress_for_sky())
	# The phase derivation below also reads the authoritative
	# instant, so a preview scrubbing across a season can never
	# flip the phase (or auto-exit the Planetarium for Day).
	var authoritative_jd := jd
	var sun_alt_authoritative := NAN
	if _sky_date_preview_active:
		authoritative_jd = sky_state.resolve_authoritative_jd_utc(_season, _season_auto, _season_progress_for_sky())
	var sun: Dictionary = SunMoon.sun_state(jd, sky_state.latitude_deg, sky_state.longitude_deg)
	var moon: Dictionary = SunMoon.moon_state(jd, sky_state.latitude_deg, sky_state.longitude_deg)
	var sun_alt := float(sun["alt_deg"])
	# A discontinuous instant (first sample, phase/season jump, real
	# clock leap) gets its travel direction locally from the Sun's
	# altitude a few minutes either side, never from a stale previous
	# sample; steady sampling keeps the comparison (an unchanged
	# instant keeps the last direction instead of reading as rising).
	# Unified jump detection (review P2): the JD discontinuity past the
	# shared threshold OR a pending real-clock snap from
	# `_advance_day_clock` — one flag, consumed here exactly once and
	# stamped with a fresh id so the sky snaps fade/discs on that one
	# sample instead of re-delivering the flag every frame until the
	# next sample overwrites it.
	# A scrub preview moves the JD continuously under the finger:
	# never a "jump" (the sky discs would fade on every sample).
	var time_jump := not _sky_date_preview_active and (not is_finite(_day_last_jd) or absf(jd - _day_last_jd) * 86400.0 > DAY_JUMP_THRESHOLD_SECONDS or _day_snap)
	_day_snap = false
	if time_jump:
		_day_jump_id += 1
	var rising := false
	if time_jump:
		var ahead: Dictionary = SunMoon.sun_state(jd + 240.0 / 86400.0, sky_state.latitude_deg, sky_state.longitude_deg)
		var behind: Dictionary = SunMoon.sun_state(jd - 240.0 / 86400.0, sky_state.latitude_deg, sky_state.longitude_deg)
		rising = float(ahead["alt_deg"]) >= float(behind["alt_deg"])
	else:
		rising = _sun_rising_prev if is_finite(_sun_alt_prev) and sun_alt == _sun_alt_prev else (not is_finite(_sun_alt_prev) or sun_alt > _sun_alt_prev)
	_sun_rising_prev = rising
	_sun_alt_prev = sun_alt
	_day_last_jd = jd
	var previous: Dictionary = world_state.day_light_sample
	var shadow_prev := bool(previous.get("shadow_low", false)) if not previous.is_empty() else _day_phase != "day"
	var sample := DayLight.sample(sun_alt, rising, float(moon["alt_deg"]), float(moon["illuminated_fraction"]),
		_day_auto, _day_phase, _weather, true, shadow_prev, 0.0, _day_transit_alt, time_jump)
	sample["time_jump_id"] = _day_jump_id
	if DayLight.sample_changed(previous, sample):
		world_state.day_light_revision += 1
	world_state.day_light_sample = sample
	var changed := false
	if _day_auto:
		if not is_finite(sun_alt_authoritative):
			sun_alt_authoritative = float(SunMoon.sun_state(authoritative_jd, sky_state.latitude_deg, sky_state.longitude_deg)["alt_deg"]) if authoritative_jd != jd else sun_alt
		# Rising/setting also from the authoritative instant: the
		# preview JD's direction must never flip the derived phase
		# (twilight scrubbing must not write Evening over Night).
		var derived_rising := rising
		if authoritative_jd != jd:
			var alt_plus := float(SunMoon.sun_state(authoritative_jd + 240.0 / 86400.0, sky_state.latitude_deg, sky_state.longitude_deg)["alt_deg"])
			var alt_minus := float(SunMoon.sun_state(authoritative_jd - 240.0 / 86400.0, sky_state.latitude_deg, sky_state.longitude_deg)["alt_deg"])
			derived_rising = alt_plus >= alt_minus
		var derived := DayLight.derive_phase(sun_alt_authoritative, derived_rising, _day_phase)
		if derived != _day_phase:
			world_state.set_day_phase(derived)
			changed = true
	var lights := bool(sample["lights_on"])
	if lights != world_state.lights_on:
		world_state.lights_on = lights
		changed = true
	world_state.star_visibility = float(sample["star_visibility"])
	world_state.twilight_factor = float(sample["twilight_factor"])
	_day_refreshing = false
	# The signal halo follows the lamp state: an automatic phase change
	# redraws the overlay here, manual picks redraw it with the environment.
	if changed and _roads != null: _roads.refresh_signal_visuals()
	return changed


## Session-only day overrides for tests and renders (like the sky CLI
## and `--season-cycle-seconds`): `--day-phase=`, `--day-auto=`,
## `--day-auto-minutes=`, `--day-progress=`, `--seasonal-day-length=`.
## They never write history or the saved world; the following
## `_apply_environment` in `_ready` samples them.
func _apply_day_cli(arguments: PackedStringArray) -> void:
	for argument in arguments:
		if argument.begins_with("--day-phase="):
			var phase := argument.trim_prefix("--day-phase=")
			if phase in WorldState.DAY_PHASES:
				_day_auto = false
				world_state.set_day_phase(phase)
		elif argument.begins_with("--day-auto="):
			var value := argument.trim_prefix("--day-auto=").to_lower()
			if value in ["1", "true", "yes"]:
				_day_auto = true
			elif value in ["0", "false", "no"]:
				_day_auto = false
		elif argument.begins_with("--day-auto-minutes="):
			var raw := argument.trim_prefix("--day-auto-minutes=")
			if raw.is_valid_int() and raw.to_int() in WorldState.DAY_AUTO_INTERVALS:
				_day_auto_minutes = raw.to_int()
		elif argument.begins_with("--day-progress="):
			var raw := argument.trim_prefix("--day-progress=")
			if raw.is_valid_float() and is_finite(raw.to_float()):
				_day_progress = raw.to_float()
		elif argument.begins_with("--seasonal-day-length="):
			var value := argument.trim_prefix("--seasonal-day-length=").to_lower()
			if value in ["1", "true", "yes"]:
				sky_state.seasonal_day_length = true
			elif value in ["0", "false", "no"]:
				sky_state.seasonal_day_length = false


## Vánoční mód: switched by the button in the top left corner, undoable like the season.
func _toggle_christmas() -> void:
	_set_christmas(not _christmas)
	# Switching the mode on rings the bells once (only when it shows now); switching it off is quiet.
	if _christmas: ring_sleigh_bells(1.0)


## The snowman a press lands on (2D tap area), or null. Only while the Christmas mode shows it.
func _snowman_at(pos: Vector2) -> RailFeature:
	# A snowman the child built is carried like other places; only the Christmas snowman is greeted from here.
	for feature in _features:
		if is_instance_valid(feature) and feature.kind != "snowman" and feature.snowman_hit(pos): return feature
	return null


## The built snowman a press lands on, or null: the standing one whose feet are
## nearest the press, so the choice does not depend on _features order.
func _built_snowman_at(pos: Vector2) -> RailFeature:
	var best: RailFeature = null
	var best_distance := INF
	for feature in _features:
		if is_instance_valid(feature) and feature.kind == "snowman" and feature.snowman_hit(pos):
			var distance := feature.position.distance_to(pos)
			if distance < best_distance:
				best = feature
				best_distance = distance
	return best


## A tap on a snowman (2D or 3D): it leans and lifts its hat, and the bells ring.
func _greet_snowman(feature: RailFeature) -> void:
	feature.wobble_snowman()
	ring_snowman_bells(0.8)


## A snowman's bells: the soft chime of a tap on any standing snowman, with or without the Christmas mode.
func ring_snowman_bells(strength := 1.0) -> void:
	if simulation_paused or _soundscape == null: return
	_soundscape.chime(strength)


## Sleigh bells of the Christmas mode. Silent while the simulation is paused or the mode is not shown.
func ring_sleigh_bells(strength := 1.0) -> void:
	if simulation_paused or not christmas_active() or _soundscape == null: return
	_soundscape.chime(strength)


func _on_train_departed() -> void:
	ring_sleigh_bells(0.45)


func _set_christmas(value: bool) -> void:
	if _christmas == value: return
	var before := _capture_history_state()
	_christmas = value
	_apply_environment()
	if record_object_history:
		_push_history({"kind": "state", "before": before, "after": _capture_history_state()})
	_request_save()


## Whether the Christmas mode is on and shown now (winter, December, switched on).
func christmas_active() -> bool:
	return world_state.christmas_active()


## Whether the Christmas button is offered now (winter, December).
func christmas_offered() -> bool:
	return world_state.christmas_offered()


## Tests and render scripts choose the month instead of the system clock (0 = system clock).
func set_calendar_month(month: int) -> void:
	if world_state.calendar_month == month: return
	world_state.calendar_month = month
	if is_inside_tree(): _apply_environment()


func _set_weather(value: String) -> void:
	if value not in Weather.KINDS or _weather == value: return
	var before := _capture_history_state()
	_weather = value
	# The DayLight sample depends on the weather: refresh it at once so
	# views never apply a stale-weather sample (shadow fog/strength).
	_refresh_day_light(true)
	# Screen decoration does not invalidate terrain, vehicles or bridge art.
	_toolbar.set_weather(_weather)
	_weather_effects.set_weather(_weather)
	if record_object_history: _push_history({"kind": "state", "before": before, "after": _capture_history_state()})
	_request_save()


## Seconds one season lasts under automatic cycling: the PC preview override
## when given, otherwise the chosen minutes. Pure of saved state; tests and
## the countdown read it through here.
func season_auto_interval_seconds() -> float:
	if season_cycle_override_seconds > 0.0 and is_finite(season_cycle_override_seconds):
		return season_cycle_override_seconds
	var minutes := _season_auto_minutes if _season_auto_minutes in Appearance.SEASON_AUTO_INTERVALS else Appearance.SEASON_AUTO_DEFAULT_MINUTES
	return float(minutes) * 60.0


## True when this process runs a test suite script
## (`--script res://tests/...`): fixtures must never depend on the
## wall clock, so the fresh-install "Teď" init stays off unless a
## check explicitly opts in (`_fresh_real_now_opt_in`).
static func _is_test_script_run() -> bool:
	var args := OS.get_cmdline_args()
	for i in args.size() - 1:
		if args[i] == "--script" and args[i + 1].begins_with("res://tests/"):
			return true
	return false


## True when the command line carries a day/season override
## (`--day-phase=`, `--day-auto=`, `--day-auto-minutes=`,
## `--day-progress=`, `--season-cycle-seconds=`): a preview run must
## start from its fixture, never from the fresh-install "Teď" init.
static func _has_day_season_cli_override(arguments: PackedStringArray) -> bool:
	for argument in arguments:
		if argument.begins_with("--day-phase=") or argument.begins_with("--day-auto=") \
				or argument.begins_with("--day-auto-minutes=") or argument.begins_with("--day-progress=") \
				or argument.begins_with("--season-cycle-seconds="):
			return true
	return false


## Parses `--season-cycle-seconds=<N>` from user arguments; 0 means no override.
## An invalid, non-positive or non-finite value is ignored, never fatal.
static func parse_season_cycle_override(arguments: PackedStringArray) -> float:
	var prefix := "--season-cycle-seconds="
	for argument in arguments:
		if not argument.begins_with(prefix): continue
		var raw := argument.trim_prefix(prefix)
		if not raw.is_valid_float(): return 0.0
		var value := float(raw)
		return value if is_finite(value) and value > 0.0 else 0.0
	return 0.0


## Deterministic countdown step for tests: subtracts active simulation seconds
## and applies every crossed season boundary, keeping any leftover time.
## A paused simulation or a switched-off cycle ignores the step entirely.
func advance_season_cycle(seconds: float) -> void:
	if not _season_auto or simulation_paused: return
	if not is_finite(seconds) or seconds <= 0.0: return
	var interval := season_auto_interval_seconds()
	if interval <= 0.0: return
	_season_auto_remaining -= seconds
	var changed := false
	while _season_auto_remaining <= 0.0:
		_season_auto_remaining += interval
		var index := Appearance.SEASON_CYCLE_ORDER.find(_season)
		_season = Appearance.SEASON_CYCLE_ORDER[(index + 1) % Appearance.SEASON_CYCLE_ORDER.size()] if index >= 0 else Appearance.SEASON_CYCLE_ORDER[0]
		changed = true
	if changed:
		_apply_environment()
		# One edit notice per crossed boundary batch: a showing 3D view
		# rebuilds for the new season, while plain counting stays silent.
		world_state.notify_edited()
		_request_save()


func _set_season_auto(value: bool) -> void:
	if _season_auto == value: return
	cancel_sky_date_scrub()
	var before := _capture_history_state()
	# Toggling the season cycle also returns the sky to the game
	# source (ground and sky follow the cycling season together).
	_enter_game_season_source()
	_season_auto = value
	if value: _season_auto_remaining = season_auto_interval_seconds()
	# Season-date source change (review fix3 point 2): the day-clock
	# floor resets to the NEW source's seasonal date, so turning the
	# cycle off mid-season returns the date to mid-season instead of
	# carrying the flowing date into the next wrap.
	sky_state.time.reset_cycle_floor(_season, _season_auto, _season_progress_for_sky())
	_apply_environment()
	if record_object_history: _push_history({"kind": "state", "before": before, "after": _capture_history_state(), "restore_sky_clock": true})
	_request_save()


func _set_season_auto_minutes(value: int) -> void:
	if value not in Appearance.SEASON_AUTO_INTERVALS or _season_auto_minutes == value: return
	var before := _capture_history_state()
	_season_auto_minutes = value
	# A new length starts a full interval from the season that is running now.
	_season_auto_remaining = season_auto_interval_seconds()
	# The progress restart moves the seasonal base back to the season
	# start: reset the day-clock floor to match (fix3 point 2).
	sky_state.time.reset_cycle_floor(_season, _season_auto, _season_progress_for_sky())
	_apply_environment()
	if record_object_history: _push_history({"kind": "state", "before": before, "after": _capture_history_state()})
	_request_save()


func _set_season(value: String) -> void:
	if value not in Appearance.SEASONS: return
	# Picking any season by hand switches automatic cycling off, even picking
	# the season that is already running. The only same-season no-op left is
	# the plain game source at zero date offset; from "Teď" or a shifted
	# Planetarium date the pick still returns the sky to "game".
	if _season == value and not _season_auto and sky_state.time_mode == "game" and sky_state.time.date_offset_days == 0: return
	cancel_sky_date_scrub()
	var before := _capture_history_state()
	_enter_game_season_source()
	_season = value
	_season_auto = false
	_season_auto_remaining = season_auto_interval_seconds()
	# Manual pick is a season-date source change: reset the day-clock
	# floor to the new season's date (fix3 point 2).
	sky_state.time.reset_cycle_floor(_season, _season_auto, _season_progress_for_sky())
	_apply_environment()
	if record_object_history: _push_history({"kind": "state", "before": before, "after": _capture_history_state(), "restore_sky_clock": true})
	_request_save()


func _set_appearance(value: String) -> void:
	_appearance.set_mode(value)
	_apply_appearance()
	_request_save()


## 3D views exist only after the first request; the 2D map needs none.
var view_mode: ViewMode
## The pending tap on an observatory and the observation entered from it.
var observatory_visit: ObservatoryVisit
var shadows_3d := true
## Cab view from behind the vehicle (third person) instead of from inside.
var chase_camera := false
## Free Drive steering preference (Stage B): a device setting in
## GraphicsSettings [free_drive], never part of the saved world. A
## runtime tilt fallback switches only the HUD's effective mode and
## never overwrites these.
var free_drive_steering_mode := "wheel"
var free_drive_tilt_sensitivity := 1.0
var graphics_settings_path := "user://graphics.cfg"
## The FPS and picture size readout in the top left corner (a device setting).
var performance_info := false
## Astronomical-sky state (mode, time source, place, style): a device
## preference in GraphicsSettings [sky], never part of the world save.
## Shared with WorldView/ViewMode when the 3D view is built; the bool below
## is its toolbar-facing mirror.
var sky_state: SkyState = SkyState.new()
var sky_astronomical: bool:
	get: return sky_state.is_astronomical()
	set(value): sky_state.sky_mode = "astronomical" if value else "classic"
var _performance_clock := 0.0


func set_shadows_3d(value: bool) -> void:
	if value == shadows_3d: return
	# Persist first: a driver failure after switching on must not lose the choice.
	if persistence_enabled and GraphicsSettings.save_shadows(graphics_settings_path, value) != OK:
		_toolbar.show_play_notice_key("Nastavení stínů se nepodařilo uložit. Zkuste to znovu.")
		return
	shadows_3d = value
	_toolbar.set_shadows_3d(value)
	if view_mode != null: view_mode.set_shadows_enabled(value)
	if _crash_reports != null: _crash_reports.record("shadows_3d", {"enabled": value})


func set_performance_info(value: bool, save := true) -> void:
	performance_info = value
	if save and persistence_enabled: GraphicsSettings.save_performance_info(graphics_settings_path, value)
	_toolbar.set_performance_info(value)
	_performance_clock = 0.0
	_refresh_performance_text()


## Text of the readout: frames per second, in 3D also the size of the 3D picture
## as a share of the screen's own pixels (the frame guard lowers it under load).
func performance_text() -> String:
	var text := "%d FPS" % roundi(Engine.get_frames_per_second())
	if in_3d():
		var native: float = view_mode.pixel_ratio()
		if native > 0.0: text += tr(" · 3D %d %%") % roundi(clampf(view_mode.current_render_factor() / native, 0.0, 1.0) * 100.0)
	return text


func _refresh_performance_text() -> void:
	_toolbar.set_performance_text(performance_text() if performance_info else "")


func set_chase_camera(value: bool) -> void:
	if value == chase_camera: return
	chase_camera = value
	_wash_cab = false  # The child's own choice holds until the wash is left.
	# The Free Drive chase default is transient: entering (or toggling
	# during) a drive never overwrites the player's saved preference on
	# disk, and leaving restores that preference in memory.
	if persistence_enabled and not (_free_drive != null and _free_drive.active):
		GraphicsSettings.save_chase(graphics_settings_path, value)
	if view_mode != null: view_mode.apply_chase()


## Under the roof of a filling station the view from behind moves into the cab, and back
## once the vehicle has left. A view the child chose, before or under the roof, stays.
func _sync_wash_camera() -> void:
	var driven := free_drive_car()
	var under := driven != null and _car_wash.station_over(driven, 6.0 if _under_wash else 0.0) != null
	if under == _under_wash: return
	_under_wash = under
	if under and chase_camera:
		set_chase_camera(false)
		_wash_cab = true
	elif not under and _wash_cab: set_chase_camera(true)


## Live-switches the Free Drive steering mode (wheel/arrows/tilt),
## applies it to the driving HUD at once and persists it as a device
## preference. Switching never touches pedals, speed or reverse state.
func request_free_drive_steering_mode(mode: String) -> void:
	var clean := GraphicsSettings.sanitize_free_drive({"steering_mode": mode, "tilt_sensitivity": free_drive_tilt_sensitivity})
	free_drive_steering_mode = str(clean.steering_mode)
	free_drive_tilt_sensitivity = float(clean.tilt_sensitivity)
	if view_mode != null and view_mode._driving_hud != null:
		view_mode._driving_hud.set_tilt_sensitivity(free_drive_tilt_sensitivity)
		view_mode._driving_hud.set_steering_mode(free_drive_steering_mode)
		view_mode._sync_steering_button()
	_save_free_drive_settings()


## Switches the Driving Assistant, also mid-drive: the session, the held pedals
## and the speed stay as they are. The choice lives in `FreeDrive` for the whole
## run and is remembered as a device preference.
func request_free_drive_assist(enabled: bool) -> void:
	if _free_drive == null or enabled == _free_drive.assist_enabled: return
	_free_drive.assist_enabled = enabled
	if view_mode != null and is_instance_valid(view_mode): view_mode._sync_assist_button()
	_save_free_drive_settings()


func _save_free_drive_settings() -> void:
	if not persistence_enabled: return
	GraphicsSettings.save_free_drive(graphics_settings_path, {"steering_mode": free_drive_steering_mode,
		"tilt_sensitivity": free_drive_tilt_sensitivity, "assist_enabled": _free_drive.assist_enabled if _free_drive != null else false})


func _on_aids_changed() -> void:
	queue_redraw()
	if persistence_enabled and GraphicsSettings.save_building_aids(graphics_settings_path, _toolbar.grid_mode, _toolbar.magnet_enabled, _toolbar.sidewalk_mode) != OK:
		_toolbar.show_play_notice_key("Nastavení pomůcek se nepodařilo uložit. Zkuste to znovu.")


func set_view_mode(value: int) -> void:
	if view_mode == null:
		if value == ViewMode.MAP: return
		view_mode = ViewMode.new(self)
		add_child(view_mode)
		# `_input` runs in reverse tree order: right behind the toolbar the
		# view sees every modal panel (added later) before its own gesture.
		move_child(view_mode, _toolbar.get_index() + 1)
		view_mode.input_blocker = func(_point: Vector2) -> bool:
			return has_modal_open()
	view_mode.set_mode(value)


## Any modal panel is open (Obloha, Zvuk, Aktualizace, Hlášení chyb). While
## one is open it owns all input; the 3D camera must not see any event.
## The one suspension condition for Free Drive inputs (Stage B
## review): paused simulation, an open modal panel, or a window/app
## that lost focus. ViewMode syncs it into the driving HUD both on
## transitions and per frame, so tilt suspends and resumes cleanly.
func free_drive_input_suspended() -> bool:
	return simulation_paused or has_modal_open() or not _window_focused


## Every modal panel (CanvasLayer 30) that owns all input while open, in
## draw order (the last one is on top and takes Android Back first).
## Shared by `has_modal_open()` and 3D overlay marking so no modal panel
## can ever swallow input while culled invisible in 3D.
func modal_panels() -> Array:
	var panels: Array = []
	if _audio_panel != null: panels.append(_audio_panel)
	if _sky_panel != null: panels.append(_sky_panel)
	if _crash_reports != null and is_instance_valid(_crash_reports.panel): panels.append(_crash_reports.panel)
	if _updater != null and is_instance_valid(_updater.panel): panels.append(_updater.panel)
	return panels


func has_modal_open() -> bool:
	for panel in modal_panels():
		if panel.opened: return true
	return false


## Drops every tracked pointer in Main and in the 3D view, so a lost release
## can never wedge the controls. `close_menus` also closes the toolbar menus.
func _reset_pointer_state(close_menus := true) -> void:
	_cancel_interaction(close_menus)
	_touches.clear()
	_aid_second_touch_index = -1
	_aid_second_touch_valid = false
	_touch_panning = false
	_mouse_pan_buttons = 0
	_resume_pointers.clear()
	if _toolbar != null: _toolbar.zoom_control().set_gesture_active(false)
	if view_mode != null: view_mode.cancel_input(close_menus)


## Read-only snapshot of the whole input state, on demand only (tests,
## audit, diagnostics). No per-frame cost.
func input_state_snapshot() -> Dictionary:
	var snap := {
		"active_index": _active_index,
		"touches": _touches.duplicate(),
		"touch_panning": _touch_panning,
		"mouse_pan_buttons": _mouse_pan_buttons,
		"resume_pointers": _resume_pointers.keys(),
		"modal_open": has_modal_open(),
		"modals": {
			"sky": _sky_panel != null and _sky_panel.opened,
			"audio": _audio_panel != null and _audio_panel.opened,
			"update": _updater != null and is_instance_valid(_updater.panel) and _updater.panel.opened,
			"crash_reports": _crash_reports != null and is_instance_valid(_crash_reports.panel) and _crash_reports.panel.opened,
		},
		"toolbar_picker_open": _toolbar.picker_open() if _toolbar != null else false,
		"reset_pending": _toolbar.reset_pending if _toolbar != null else false,
		"in_3d": in_3d(),
	}
	if view_mode != null: snap["view_mode"] = view_mode.input_state_snapshot()
	return snap


func in_3d() -> bool:
	return view_mode != null and view_mode.active()


## The cab follows the followed or selected vehicle, otherwise the first train.
func cab_subject_id() -> int:
	for node in [_follow, _vehicle_controls.target]:
		if node == null or not is_instance_valid(node): continue
		if node in _cars: return node.get_instance_id()
		# `_trains` is a typed array: looking a wagon or any other node up in it
		# makes the engine log an error, so only a Train is ever looked up.
		var train = node if node is Train else node.get_parent()
		if train is Train and train in _trains and not train.cars.is_empty(): return train.cars[0].get_instance_id()
	if not _trains.is_empty() and not _trains[0].cars.is_empty(): return _trains[0].cars[0].get_instance_id()
	if not _cars.is_empty(): return _cars[0].get_instance_id()
	# A sailing boat is the only vehicle left: its view follows it from behind.
	for boat in _boats:
		if is_instance_valid(boat) and boat.visible and not boat.held: return boat.get_instance_id()
	return 0


## Parent setting: a steady 30 frames per second instead of uneven 30-50
## on tablets, with less heat and battery use. Saved with the world.
var battery_saver := false


func set_battery_saver(value: bool) -> void:
	battery_saver = value
	Engine.max_fps = 30 if value else 0
	_toolbar.set_battery_saver(value)
	_request_save()


## Hudba a zvuky se ukládají do audio.cfg, ne do světa; zápis posuvníku proběhne až na konci gesta.
func _set_music(value: bool) -> void:
	if value and _soundscape.volume <= 0: _soundscape.set_volume(_soundscape.last_volume)
	_soundscape.set_enabled(value)
	_toolbar.set_music(value)
	_store_music()
	_flush_audio()


func _set_music_volume(value: float) -> void:
	_soundscape.set_volume(value)
	if value > 0: _soundscape.set_enabled(true)
	_store_music()


func _set_sfx_volume(value: float) -> void:
	_audio.set_value("sfx_volume", value)
	_audio.apply_buses()


## Only the sounds of the driven vehicle; horns and train whistles stay.
func _set_drive_sounds(value: bool) -> void:
	_audio.set_value("drive_sounds_enabled", value)
	if not value and _free_drive_audio != null: _free_drive_audio.silence_vehicle()


## Only the sounds of the landscape (so far the rustle of a field), not the vehicle's.
func _set_ambient_sounds(value: bool) -> void:
	_audio.set_value("ambient_sounds_enabled", value)
	if not value and _free_drive_audio != null: _free_drive_audio.silence_ambient()


func _set_audio_playlist(id: String) -> void:
	_soundscape.set_playlist(id)
	_store_music()
	_flush_audio()


## Startup language: an explicit preset (`language_choice`, tests pin
## Czech there) wins; otherwise the saved device choice, or automatic by
## device. Without persistence (tests and tools) and without a preset the
## Czech source language is used, so suites stay deterministic on any CI
## locale. Runs before the toolbar exists so its first texts are right.
func _apply_initial_language() -> void:
	var preset := ""
	if language_choice in LanguageSettings.CHOICES: preset = language_choice
	elif persistence_enabled: preset = LanguageSettings.load_choice(language_settings_path)
	else: preset = "cs"
	_set_language(preset, false)


## The parents' language switch (and tests): applies live without a
## restart and without touching the world, the selected tool or trains.
func set_language(choice: String) -> void:
	_set_language(choice, true)


func _set_language(choice: String, save: bool) -> void:
	_language_choice = LanguageSettings.sanitize_choice(choice)
	_language = LanguageSettings.resolve_choice(_language_choice, OS.get_locale())
	_register_ui_translations()
	TranslationServer.set_locale(_language)
	if save and persistence_enabled:
		if LanguageSettings.save_choice(language_settings_path, _language_choice) != OK:
			push_warning("Language preference could not be saved: %s" % language_settings_path)
			# Tell the parent here, not only in the log: the choice they
			# just made holds only until the game is closed. Close the
			# menus first, or the open menu covers the notice on short
			# windows.
			if is_instance_valid(_toolbar):
				_toolbar.close_menus()
				_toolbar.show_play_notice_key("Jazyk se nepodařilo uložit; platí jen do zavření hry.")
	if is_instance_valid(_toolbar):
		_toolbar.set_language_choice(_language_choice)
		_toolbar.refresh_texts()
	if is_instance_valid(view_mode):
		view_mode.refresh_texts()
	if is_instance_valid(_sky_panel) and _sky_panel.has_method("refresh_texts"):
		_sky_panel.call("refresh_texts")
	if is_instance_valid(_audio_panel) and _audio_panel.has_method("refresh_texts"):
		_audio_panel.call("refresh_texts")
	if is_instance_valid(_updater) and _updater.has_method("refresh_texts"):
		_updater.call("refresh_texts")
	if is_instance_valid(_crash_reports) and _crash_reports.has_method("refresh_texts"):
		_crash_reports.call("refresh_texts")


## Project translations auto-load in the game, but not in headless
## `--script` test runs (verified on Godot 4.7.2); registering what is
## missing makes tr() behave the same everywhere. Idempotent by the
## bundled resource itself (has_translation), not by locale lookup.
## A missing locale entry falls back to Czech via the project fallback.
func _register_ui_translations() -> void:
	for locale in ["cs", "en"]:
		var resource: Resource = load("res://translations/ui.%s.translation" % locale)
		if resource is Translation and not TranslationServer.has_translation(resource):
			TranslationServer.add_translation(resource)


func _open_audio_settings() -> void:
	_audio_panel.open(_soundscape, float(_audio.values.sfx_volume), _toolbar.ui_scale(), bool(_audio.values.drive_sounds_enabled), bool(_audio.values.ambient_sounds_enabled))


## Jednorázová migrace: bez audio.cfg se hudební pole převezmou z dřívějšího world.json (včetně false a 0).
func _load_audio_settings() -> void:
	_audio.path = audio_settings_path
	if _audio.exists():
		_audio.load_file(audio_settings_path)
	else:
		_audio.migrate(WorldStore.legacy_audio(save_path))
		_flush_audio()
	_apply_audio_settings()


func _apply_audio_settings() -> void:
	var values: Dictionary = _audio.values
	_soundscape.set_playlist(values.playlist_id)
	_soundscape.set_volume(float(values.music_volume))
	_soundscape.last_volume = float(values.music_last_volume)
	_soundscape.set_enabled(bool(values.music_enabled))
	_audio.apply_buses()
	if _toolbar != null: _toolbar.set_music(_soundscape.enabled)


func _store_music() -> void:
	_audio.set_value("music_enabled", _soundscape.enabled)
	_audio.set_value("music_volume", _soundscape.volume)
	_audio.set_value("music_last_volume", _soundscape.last_volume)
	_audio.set_value("playlist_id", _soundscape.playlist_id)


func _flush_audio() -> void:
	if not persistence_enabled or not _audio.dirty: return
	if _audio.flush() != OK:
		push_warning("Nastavení zvuku se nepodařilo uložit: %s" % audio_settings_path)


func _apply_appearance() -> void:
	_toolbar.set_appearance(_appearance.mode, _appearance.dark)
	if _updater != null: _updater.panel.set_dark(_appearance.dark)
	if _crash_reports != null: _crash_reports.panel.set_dark(_appearance.dark)
	if _sky_panel != null: _sky_panel.set_dark(_appearance.dark)
	for car in _cars: car.queue_redraw()
	for feature in _features:
		if feature.can_rotate(): feature.refresh()


func _apply_environment() -> void:
	if _free_drive != null: _free_drive.sync_obstacle_environment(_season == "winter", christmas_active())
	full_environment_applies += 1
	_light_dirty_2d = false
	# Keep the live twilight/star derivations in step with the phase, also
	# when the phase was assigned directly (tests, restore, reset).
	world_state.set_day_phase(world_state.day_phase)
	# II-C: refresh the DayLight sample for the (possibly just restored)
	# phase/clock mode; in automatic mode this may derive a new phase and
	# lamp state, which the redraws below then pick up.
	_refresh_day_light(true)
	# Snowmen are built in winter only: leaving winter drops the snowman tool back to Hand.
	if _tool == Toolbar.Action.SNOWMAN and _season != "winter": _select_tool(Toolbar.Action.HAND)
	if _soundscape != null: _soundscape.set_season(_season)
	_landscape.queue_redraw()
	_streams.queue_redraw()
	_walkways.redraw_all()
	_roads.queue_redraw()
	_roads.refresh_signal_visuals()
	for bridge in _streams.bridges: bridge.refresh()
	for feature in _features: feature.refresh()
	for station in _all_stations():
		station.winter = _season == "winter"
		station.set_christmas(christmas_active(), _evening)
	if _station_preview != null:
		_station_preview.winter = _season == "winter"
		_station_preview.set_christmas(christmas_active(), _evening)
	_toolbar.set_environment(_season, _evening, _season_auto, _season_auto_minutes, _day_phase, _day_auto)
	# Active-only mirror: with both environment menus closed this apply
	# must never read the live preview info (zero idle "Teď" work); the
	# button refreshes its artwork only while a menu is open.
	_toolbar.set_real_now_active(is_real_now_active())
	_toolbar.set_christmas(christmas_offered(), christmas_active())
	if _crate_wishes != null:
		_crate_wishes.set_view(_wish_zoom, christmas_active())
	for item in _cargo: item.queue_redraw()
	for car in _cars:
		if car.kind == RoadKind.TRUCK: car.queue_redraw()
	_toolbar.set_weather(_weather)
	_weather_effects.set_weather(_weather)
	_apply_appearance()


## Light-only environment change (automatic phase or lamp state; the
## caller has just refreshed the DayLight sample): redraws only what
## actually depends on the light. In 3D the 2D layers are not even
## touched — their redraws wait behind `_light_dirty_2d` for the first
## 2D frame back, where one full apply flushes them. The 3D side needs
## nothing here: WorldView reads the sample (and `evening`) live.
## Manual player choices keep the full `_apply_environment` above.
func _apply_light_change() -> void:
	if in_3d():
		_light_dirty_2d = true
		return
	_refresh_light_layers()
	_toolbar.set_day_phase_light(_day_phase, _day_auto)


## The 2D layers whose drawing depends on the light state: every
## feature (lamps, house windows, bus/depot/fuel/playground christmas
## lights read `_evening` in their art), station christmas lights and
## road cars (headlights). Landscape, streams, walkways, roads and
## cargo draw no light-dependent art (the Atmosphere veil tints them).
func _refresh_light_layers() -> void:
	for feature in _features: feature.refresh()
	for station in _all_stations():
		station.set_christmas(christmas_active(), _evening)
	if _station_preview != null:
		_station_preview.set_christmas(christmas_active(), _evening)
	for car in _cars: car.queue_redraw()


# --- Stavby na trati, vagony a postavičky -------------------------------------

func _structure_end_at(pos: Vector2, kind: String, only: RailFeature = null) -> Dictionary:
	var result: Dictionary = {}
	var best := _screen_radius(36)
	for feature in _features:
		if feature.kind != kind or (only != null and feature != only): continue
		var ends := [feature.mouth(-1).position, feature.mouth(1).position]
		var distances := [ends[0].distance_to(pos), ends[1].distance_to(pos)]
		# At low zoom the two hit circles can overlap over the body's centre.
		# A central grab still moves the structure instead of picking an arbitrary end.
		if absf(distances[0] - distances[1]) < _screen_radius(4) and feature._spine_distance(feature.to_local(pos)) < 35: continue
		for i in 2:
			if distances[i] < best:
				best = distances[i]
				result = {"feature": feature, "side": -1 if i == 0 else 1, "distance": best}
	return result


func _hand_tunnel_at(pos: Vector2) -> RailFeature:
	# The roof and stone portals are drawn above toys; hidden toys must not
	# steal their gestures via the more generous vehicle/cargo pick radius.
	for feature in _features:
		if feature.kind == "tunnel" and feature.covers(pos): return feature
	var end := _structure_end_at(pos, "tunnel")
	if end.is_empty(): return null
	var tunnel: RailFeature = end.feature
	for train in _trains:
		for car in train.cars:
			if not tunnel.covers(car.global_position) and car.global_position.distance_to(pos) < end.distance - 0.5: return null
	for toys in [_cars, _cargo]:
		for toy in toys:
			if not tunnel.covers(toy.global_position) and toy.global_position.distance_to(pos) < end.distance - 0.5: return null
	return tunnel


## Shows the entrance footpath of a placement, or removes it. It becomes a real footpath only when the object is placed.
func _set_entrance_walkway(path := PackedVector2Array()) -> void:
	if path == _aid_entrance_walkway: return
	_aid_entrance_walkway = path
	if _walkways != null: _walkways.set_preview(path)


## The entrance footpath for the magnet pose of a new house, garden or playground, or of one carried by Hand once it has
## moved; none when it is not valid, or when a Hand carry has not moved yet.
func _entrance_for_snap(marker: Dictionary) -> PackedVector2Array:
	if not _feature_valid: return PackedVector2Array()
	if _feature_original != null and not (_aid_hand_carry and _aid_hand_moved): return PackedVector2Array()
	return BuildingAids.entrance_walkway_path(self, _feature_preview, marker)


func _begin_feature(pos: Vector2, existing: RailFeature = null) -> void:
	# Tools without a feature kind (e.g. the station) have nothing to begin.
	if existing == null and not Toolbar.FEATURE_ACTIONS.has(_tool): return
	_set_entrance_walkway()
	var kind: String = existing.kind if existing != null else Toolbar.FEATURE_ACTIONS[_tool]
	_feature_original = existing
	_feature_resize_side = 0
	_bridge_anchor = {}
	# Both bridge ends and tunnel portals stretch along their own railway.
	if kind in ["tunnel", "bridge"]:
		var end := _structure_end_at(pos, kind, existing)
		if not end.is_empty():
			_feature_original = end.feature
			_feature_resize_side = end.side
		if _feature_original == null:
			for feature in _features:
				if feature.kind == kind and (feature.covers(pos) if kind == "tunnel" else feature._spine_distance(feature.to_local(pos)) < 35): _feature_original = feature
	# Choosing the other construction tool explicitly replaces a level crossing
	# or manual bridge. Derived crossings are rebuilt from the road geometry.
	if existing == null and kind in ["bridge", "crossing"] and _feature_original == null:
		var other := "crossing" if kind == "bridge" else "bridge"
		for feature in _features:
			if feature.kind == other and feature.position.distance_to(pos) < _screen_radius(40):
				_feature_original = feature
				break
	if _feature_original == null:
		for feature in _features:
			if feature.kind == kind and (feature.house_hit(pos) if feature.can_rotate() else (feature.BOUNDS.has_point(feature.to_local(pos)) if kind in ["parking", "fuel", "depot", "bus_terminal", "warehouse", "pier"] else feature.position.distance_to(pos) < _screen_radius(40))):
				_feature_original = feature
				break
	_feature_preview = Observatory.new() if kind == "observatory" else Pier.new() if kind == "pier" else Garden.new() if kind == "garden" else Lamp.new() if kind == "lamp" else Snowman.new() if kind == "snowman" else Playground.new() if kind == "playground" else RockCluster.new() if kind == "rocks" else (Warehouse.new() if kind == "warehouse" else (BusTerminal.new() if kind == "bus_terminal" else (BusStop.new() if kind == "bus_stop" else (FuelStation.new() if kind == "fuel" else (ParkingLot.new() if kind == "parking" else (Depot.new() if kind == "depot" else RailFeature.new()))))))
	if kind == "rocks": _feature_preview.variant = _feature_original.variant if _feature_original != null else _features.filter(func(feature): return feature.kind == "rocks").size() % 3
	if kind == "snowman" and _feature_original != null: _feature_preview.variant = _feature_original.variant
	_feature_preview.kind = kind
	_feature_preview.world = self
	_feature_preview.preview = true
	var house_tool: bool = _feature_preview.is_house() and Toolbar.HOUSE_ACTIONS.has(_tool)
	var plot_tool: bool = Toolbar.PLOT_ACTIONS.has(_tool)
	_aid_press_world = pos
	_aid_hand_carry = _tool == Toolbar.Action.HAND and _feature_original != null and (_feature_preview.is_house() or _feature_preview.kind in HAND_AID_KINDS)
	_aid_hand_moved = false
	_aid_feature_grid_mode = _toolbar.grid_mode if (house_tool or plot_tool) else 0
	_aid_feature_magnet = (house_tool or plot_tool or _aid_hand_carry) and _toolbar.magnet_enabled
	_aid_magnet_lock = {}
	_aid_magnet_snap = {}
	if kind == "bridge": _feature_preview.creates_water = false
	if _feature_original != null:
		_feature_original.modulate.a = 0.35
		_feature_preview.half_length = _feature_original.half_length
		_feature_preview.transform = _feature_original.transform
		_feature_preview.attached_track = _feature_original.attached_track
		_feature_preview.dock_offset = _feature_original.dock_offset
		if _feature_original.kind == kind: _feature_preview.creates_water = _feature_original.creates_water
		if kind == "observatory":
			_feature_preview.preview_occupied = _feature_original.is_occupied()
			_feature_preview.dome_open = _feature_original.dome_open
			_feature_preview.dome_turn = _feature_original.dome_turn
	elif kind == "bridge": _bridge_anchor = _point_on_track(pos)
	if house_tool or plot_tool or _aid_hand_carry:
		_aid_base_rotation = BuildingAids.snap_rotation(_feature_preview.rotation, _aid_feature_grid_mode)
		_feature_preview.rotation = _aid_base_rotation
	else:
		_aid_base_rotation = 0.0
	# Moving keeps the grabbed spot under the finger instead of jumping to it.
	_feature_grab = _feature_original.position - pos if _feature_original != null else Vector2.ZERO
	if kind == "crossing" and _feature_original != null and _feature_original.kind == "bridge":
		var contacts: Array = _roads._crossing_contacts().filter(func(contact): return contact.track == _feature_original.attached_track and _feature_original._spine_distance(_feature_original.to_local(contact.position)) < 2)
		contacts.sort_custom(func(a, b): return a.position.distance_squared_to(pos) < b.position.distance_squared_to(pos))
		if not contacts.is_empty(): _feature_grab = contacts[0].position - pos
	_preview_layer.add_child(_feature_preview)
	# A lamp pressed beside a playground goes to its socket instead of lining a road.
	if kind == "lamp" and _feature_original == null and Lamp.socket_near(self, pos, [_feature_preview]).is_empty():
		_lamp_stroke = LampStroke.new(self, pos, _feature_preview, _aid_feature_grid_mode, _aid_feature_magnet)
		if not _lamp_stroke.active(): _lamp_stroke = null
	_update_socket_hints()
	_update_feature(pos)


## Whether a release at `release_world` may commit the currently displayed
## magnet pose: only when the finger has not moved since that pose was
## solved, and only for the poses the magnet solver owns (houses, gardens
## and playgrounds). Anything else keeps the release solve.
func _can_commit_displayed_feature(release_world: Vector2) -> bool:
	return _aid_feature_magnet and _lamp_stroke == null and _feature_preview != null and release_world == _aid_last_preview_point and (_feature_preview.is_house() or _feature_preview.kind in ["garden", "playground", "observatory"])


## Revalidation of the displayed magnet pose, with the same checks the
## solver applied when it produced the pose. A pose that became invalid
## is refused by the caller, never silently shifted to a different one.
func _displayed_feature_valid() -> bool:
	if _feature_preview == null: return false
	# The cached entrance strip is part of the displayed pose: if the
	# world changed under it since the preview solve, refuse rather
	# than commit a strip that no longer belongs there.
	if not _aid_entrance_walkway.is_empty() and _entrance_for_snap(_aid_magnet_snap) != _aid_entrance_walkway: return false
	if _feature_preview.kind in ["garden", "playground"]: return BuildingAids.plot_placement_valid(self, _feature_preview)
	return BuildingAids.house_placement_valid(self, _feature_preview, true)


func _update_feature(pos: Vector2) -> void:
	_aid_last_preview_point = pos
	if _lamp_stroke != null:
		_lamp_stroke.update(pos)
		if _aid_feature_magnet:
			_aid_magnet_snap = _lamp_stroke.marker
			_snap_hints.queue_redraw()
		return
	_feature_valid = true
	if _feature_resize_side != 0:
		_resize_structure(pos)
		return
	if _feature_original == null and _feature_preview.kind == "bridge" and not _bridge_anchor.is_empty() and pos.distance_to(_bridge_anchor.position) > _screen_radius(TAP_SLOP):
		_stretch_bridge(pos)
		return
	if _aid_hand_carry:
		if not _aid_hand_moved and _active_index == -1 and pos.distance_to(_aid_press_world) > _screen_radius(TAP_SLOP):
			_aid_hand_moved = true
			_toolbar.set_hand_magnet_visible(true)
		if not _aid_hand_moved:
			_feature_preview.transform = _feature_original.transform
			_feature_valid = true
			_aid_magnet_lock = {}
			if not _aid_magnet_snap.is_empty():
				_aid_magnet_snap = {}
			_snap_hints.queue_redraw()
			_feature_preview.modulate = Color(1, 1, 1, 0.6)
			_feature_preview.refresh()
			return
	pos += _feature_grab
	if _feature_preview.kind == "snowman":
		# A snowman lies beside a road, track or footpath only with the magnet, one tap at a time (no row); the grid snaps it.
		_feature_preview.rotation = _aid_base_rotation
		_feature_valid = _feature_preview.place_near(pos, _aid_feature_magnet, _aid_magnet_lock, _aid_feature_grid)
		_aid_magnet_lock = _feature_preview.aid_lock
		_aid_magnet_snap = _feature_preview.aid_marker
		_snap_hints.queue_redraw()
		_feature_preview.modulate = Color(1, 1, 1, 0.6) if _feature_valid else Color(1, 0.5, 0.4, 0.5)
		_feature_preview.refresh()
		return
	if _aid_feature_magnet and _feature_preview.kind == "lamp":
		# The lamp snaps itself to a road, footpath or track; a socket and a free spot keep their own pose.
		_feature_preview.rotation = _aid_base_rotation
		_feature_valid = _feature_preview.place_near(pos, true, _aid_magnet_lock, _aid_feature_grid_mode)
		_aid_magnet_lock = _feature_preview.aid_lock
		_aid_magnet_snap = _feature_preview.aid_marker
		_snap_hints.queue_redraw()
		_feature_preview.modulate = Color(1, 1, 1, 0.6) if _feature_valid else Color(1, 0.5, 0.4, 0.5)
		_feature_preview.refresh()
		return
	if _aid_feature_magnet:
		var aid: Dictionary
		if _feature_preview.kind in ["garden", "playground"]:
			aid = BuildingAids.solve_plot_magnet(self, _feature_preview, pos, _aid_feature_grid, grid_step, _aid_base_rotation, _aid_magnet_lock)
		else:
			aid = BuildingAids.solve_house_magnet(self, _feature_preview, pos, _aid_feature_grid, grid_step, _aid_base_rotation, _aid_magnet_lock)
		_feature_preview.position = aid.position
		_feature_preview.rotation = aid.rotation
		_feature_valid = aid.valid
		_aid_magnet_lock = aid.lock
		_aid_magnet_snap = aid.marker
		_set_entrance_walkway(_entrance_for_snap(aid.marker))
		_snap_hints.queue_redraw()
		_feature_preview.modulate = Color(1, 1, 1, 0.6) if _feature_valid else Color(1, 0.5, 0.4, 0.5)
		_feature_preview.refresh()
		return
	_set_entrance_walkway()
	if _aid_hand_carry:
		_feature_preview.rotation = _aid_base_rotation
		if not _aid_magnet_snap.is_empty():
			_aid_magnet_snap = {}
			_snap_hints.queue_redraw()
	# A lamp snaps to the grid inside place_near, so that a socket or a route keeps its priority.
	if _aid_feature_grid and _feature_preview.kind != "lamp":
		pos = _grid_point(pos)
		_feature_preview.rotation = _aid_base_rotation
	_feature_preview.position = pos
	if _feature_preview.kind in ["bus_stop", "parking", "fuel", "depot", "bus_terminal", "warehouse", "pier"]:
		_feature_valid = _feature_preview.place_near(pos)
		if _feature_original != null and _feature_original.kind in ["parking", "fuel"]: _feature_original.pose_cars(_feature_preview.transform)
	if _feature_preview.kind == "lamp":
		_feature_valid = _feature_preview.place_near(pos, false, {}, _aid_feature_grid_mode)
	elif _feature_preview.kind in ["rocks", "playground", "garden"]:
		# Assisted plots use the exact footprints; free placement keeps its own rules.
		_feature_valid = BuildingAids.plot_placement_valid(self, _feature_preview) if _aid_feature_grid else _feature_preview.can_place()
	elif _feature_preview.can_rotate():
		# One validation for the observatory: the house solver's pose is what
		# preview, Grid and Magnet release all judge (free placement keeps
		# the tower's full collision rules).
		if _aid_feature_grid:
			_feature_valid = BuildingAids.house_placement_valid(self, _feature_preview, true)
		elif _feature_preview.kind == "observatory":
			_feature_valid = _feature_preview.can_place()
		else:
			_feature_valid = not _streams.footprint_wet(_feature_preview, _feature_preview.placement_footprint()) and not _roads.footprint_blocked(_feature_preview, _feature_preview.placement_footprint())
	if _feature_preview.kind not in ["animal", "bus_stop", "parking", "fuel", "depot", "bus_terminal", "warehouse", "pier"] and not _feature_preview.can_rotate():
		var snap := _point_on_track(pos)
		_feature_valid = not snap.is_empty()
		if _feature_valid:
			_feature_preview.position = snap.position
			_feature_preview.rotation = snap.track.curve.sample_baked_with_rotation(snap.offset).get_rotation()
			_feature_preview.attached_track = snap.track
			_feature_preview.dock_offset = snap.offset
			if _feature_preview.kind == "tunnel":
				_feature_valid = _tunnel_clear(_feature_preview)
			elif _feature_preview.kind == "bridge": _feature_valid = _bridge_clear(_feature_preview)
			elif _feature_preview.kind == "crossing" and _feature_original != null and _feature_original.kind == "bridge":
				_feature_valid = not _streams.near_water(snap.position, Track.BED_HALF + 18)
	_feature_preview.modulate = Color(1, 1, 1, 0.6) if _feature_valid else Color(1, 0.5, 0.4, 0.5)
	_feature_preview.refresh()
	if _feature_preview.kind == "warehouse" or _transship_hint_active:
		_snap_hints.queue_redraw()


func _tunnel_clear(tunnel: Node2D) -> bool:
	for point in tunnel.spine():
		if _streams.near_water(tunnel.to_global(point), RailFeature.HILL_HALF_WIDTH) or _roads.near_road(tunnel.to_global(point), RailFeature.HILL_HALF_WIDTH): return false
		for feature in _features:
			if feature.kind == "bridge" and feature._spine_distance(feature.to_local(tunnel.to_global(point))) < RailFeature.HILL_HALF_WIDTH + 35: return false
	return true


func _bridge_clear(bridge: Node2D) -> bool:
	if not is_instance_valid(bridge.attached_track): return false
	for feature in _features:
		if feature == _feature_original or feature.kind != "tunnel": continue
		for point in bridge.spine():
			if feature.covers(bridge.to_global(point)): return false
	return true


func _stretch_bridge(pos: Vector2) -> void:
	var track: Track = _bridge_anchor.track
	if not _bridge_pointer_near(track, pos): return
	var fixed: float = _bridge_anchor.offset
	var reach: float = track.curve.get_closest_offset(track.to_local(pos)) - fixed
	if track.closed: reach = fposmod(reach + track.length() * 0.5, track.length()) - track.length() * 0.5
	_set_bridge_span(track, fixed, reach)


func _bridge_pointer_near(track: Track, pos: Vector2) -> bool:
	var offset := track.curve.get_closest_offset(track.to_local(pos))
	if track.to_global(track.curve.sample_baked(offset)).distance_to(pos) <= _screen_radius(65): return true
	_feature_valid = false
	_feature_preview.modulate = Color(1, 0.5, 0.4, 0.5)
	_feature_preview.refresh()
	return false


func _set_bridge_span(track: Track, fixed: float, reach: float) -> void:
	var direction := -1.0 if reach < 0 else 1.0
	var span := clampf(absf(reach), RailFeature.TUNNEL_MIN_HALF * 2, RailFeature.TUNNEL_MAX_HALF * 2)
	if track.closed: span = minf(span, track.length() * 0.5)
	else:
		fixed = clampf(fixed, 0, track.length())
		span = minf(span, track.length() - fixed if direction > 0 else fixed)
	var offset := fixed + direction * span * 0.5
	if track.closed: offset = fposmod(offset, track.length())
	_feature_preview.half_length = span * 0.5
	_feature_preview.attached_track = track
	_feature_preview.dock_offset = offset
	_feature_preview.transform = track.global_transform * track.curve.sample_baked_with_rotation(offset)
	_feature_valid = span >= RailFeature.TUNNEL_MIN_HALF * 2 and _bridge_clear(_feature_preview)
	_feature_preview.modulate = Color(1, 1, 1, 0.6) if _feature_valid else Color(1, 0.5, 0.4, 0.5)
	_feature_preview.refresh()


func _resize_structure(pos: Vector2) -> void:
	var tunnel := _feature_preview
	var track: Track = _feature_original.attached_track
	if track == null or not track in _tracks: return
	var length := track.curve.get_baked_length()
	var center: float = _feature_original.dock_offset
	var fixed: float = center - _feature_resize_side * _feature_original.half_length
	var reach: float = track.curve.get_closest_offset(pos) - fixed
	if track.closed: reach = fposmod(reach + length * 0.5, length) - length * 0.5
	if tunnel.kind == "bridge":
		if not _bridge_pointer_near(track, pos): return
		_set_bridge_span(track, fixed, float(_feature_resize_side) * maxf(RailFeature.TUNNEL_MIN_HALF * 2, reach * _feature_resize_side))
		return
	var span := clampf(absf(reach), RailFeature.TUNNEL_MIN_HALF * 2.0, RailFeature.TUNNEL_MAX_HALF * 2.0)
	var direction := float(_feature_resize_side) if is_zero_approx(reach) else signf(reach)
	if direction != _feature_resize_side: span = RailFeature.TUNNEL_MIN_HALF * 2.0
	var offset := fixed + _feature_resize_side * span * 0.5
	if track.closed: offset = fposmod(offset, length)
	else:
		offset = clampf(offset, 0.0, length)
		span = absf(offset - fixed) * 2.0
	tunnel.half_length = maxf(span * 0.5, RailFeature.TUNNEL_MIN_HALF * 0.5)
	tunnel.dock_offset = offset
	tunnel.position = track.curve.sample_baked(offset)
	tunnel.rotation = track.curve.sample_baked_with_rotation(offset).get_rotation()
	tunnel.attached_track = track
	_feature_valid = _tunnel_clear(tunnel)
	tunnel.modulate = Color(1, 1, 1, 0.6) if _feature_valid else Color(1, 0.5, 0.4, 0.5)
	tunnel.refresh()


func _finish_feature() -> void:
	if is_instance_valid(_feature_preview) and _feature_preview.kind == "bridge":
		_finish_deck_edit(_finish_feature_placement)
	else:
		_finish_feature_placement()


## A finished placement keeps its placement-preview node, which lives
## on the preview CanvasLayer (18) — above the Atmosphere veil (15) —
## so placed houses drew at full day colours through Evening and
## Night while the ground stayed veiled (2D Evening regression vs
## 0.38.0, whose previews were world children below the veil). Move
## the finished node into the world canvas the moment placement is
## confirmed, before the history commit; its local transform already
## is in world coordinates under the follow-viewport preview layer,
## and a moved object (already adopted) is a no-op here.
func _adopt_finished(node: Node) -> void:
	if node != null and node.get_parent() == _preview_layer:
		_preview_layer.remove_child(node)
		add_child(node)


func _finish_feature_placement() -> void:
	var entrance := _aid_entrance_walkway
	var was_new := _feature_original == null
	# Read before the object moves: its old entrance footpaths are found from its old door.
	var old_xform: Transform2D = Transform2D.IDENTITY if was_new else _feature_original.transform
	var old_entrances: Dictionary = {} if was_new else BuildingAids.own_entrance_paths(self, _feature_original)
	_set_entrance_walkway()
	# Dropped beside the track, a moved piece simply stays where it was.
	if not _feature_valid:
		if is_instance_valid(_feature_preview) and _feature_preview.kind == "depot" and _feature_preview.on_ramp:
			_toolbar.show_play_notice_key(RAMP_DEPOT_NOTICE)
		return
	if _lamp_stroke != null:
		_lamp_stroke.commit()
		_lamp_stroke = null
		if not _aid_magnet_snap.is_empty():
			_aid_magnet_snap = {}
			_snap_hints.queue_redraw()
		_update_socket_hints()
		return
	if _feature_original != null and _feature_original.kind != _feature_preview.kind:
		if _feature_original.kind == "warehouse" and _helpers != null: _helpers.cancel_station_visits(_feature_original)
		_feature_original.modulate = Color.WHITE
		_feature_original.hide()
		_features.erase(_feature_original)
		if _feature_original.kind == "bus_terminal": _traffic.forget_offers()
		_feature_original = null
	if _feature_original == null:
		_feature_original = _feature_preview
		_feature_preview = null
		_feature_original.preview = false
		_features.append(_feature_original)
		_adopt_finished(_feature_original)
		if _feature_original.kind in FeatureKinds.BUS_STOPS:
			for point in _feature_original.SEATS:
				var person := Cargo.new()
				person.character_kind = "person"
				person.person_color = TRAIN_COLORS[_cargo.size() % TRAIN_COLORS.size()]
				PersonLookAssign.assign_new(self, person)
				_feature_original.add_child(person)
				person.position = point
				person.z_index = 1
				_cargo.append(person)
		elif _feature_original.kind == "warehouse":
			for i in 2:
				var crate := Cargo.new()
				_feature_original.add_child(crate)
				crate.place(_feature_original, _feature_original.SLOTS[i], false)
				_cargo.append(crate)
	else:
		if _feature_original.kind == "warehouse" and _helpers != null: _helpers.cancel_station_visits(_feature_original)
		_feature_original.transform = _feature_preview.transform
		_feature_original.attached_track = _feature_preview.attached_track
		_feature_original.dock_offset = _feature_preview.dock_offset
		if _feature_original.kind == "pier": _feature_original.flag = _feature_preview.flag
		_feature_original.half_length = _feature_preview.half_length
		_feature_original.creates_water = _feature_preview.creates_water
		_feature_original.host = _feature_preview.host
		_feature_original.socket = _feature_preview.socket
	_feature_original.modulate = Color.WHITE
	# Static structures keep their draw commands until their geometry changes.
	_feature_original.refresh()
	if _feature_original.kind in ["parking", "fuel"]: _feature_original.pose_cars()
	if _feature_original.kind == "depot": _refresh_station_stops()
	if _feature_original.kind in ["bus_stop", "bus_terminal", "warehouse", "pier"]: _feature_original.rebind(_tracks)
	_update_socket_hints()
	# The entrance footpath joins the same history step as the object: one Undo removes both, one Redo restores both.
	if was_new:
		if not entrance.is_empty():
			_walkways.paths.append(entrance)
			_walkways.refresh()
	elif not old_xform.is_equal_approx(_feature_original.transform):
		# A moved object sheds the footpath at its old entrance and lays one at its new entrance, in the same step.
		var walkways_changed := false
		var indices := old_entrances.keys()
		indices.sort()
		for i in range(indices.size() - 1, -1, -1):
			_walkways.paths.remove_at(indices[i])
			walkways_changed = true
		if not entrance.is_empty():
			_walkways.paths.append(entrance)
			walkways_changed = true
		if walkways_changed: _walkways.refresh()
	_commit_object_action(_feature_obstacle_edit(_feature_original.kind, _feature_original.creates_water))
	# Figures walking across the placed or moved object keep stale world points; send them anew.
	if (was_new or not old_xform.is_equal_approx(_feature_original.transform)) and _walks != null:
		_walks.reroute_feature(_feature_original)
	_landscape.invalidate_clearance()
	_return_to_hand()
	_streams.refresh()
	_aid_feature_grid_mode = 0
	_aid_feature_magnet = false
	_aid_hand_carry = false
	_aid_hand_moved = false
	_aid_second_touch_valid = false
	_toolbar.set_hand_magnet_visible(false)
	_aid_magnet_lock = {}
	if not _aid_magnet_snap.is_empty():
		_aid_magnet_snap = {}
		_snap_hints.queue_redraw()
	if _feature_original.can_rotate(): _house_rotation.select_house(_feature_original)
	if _feature_original.kind == "warehouse" and _helpers != null: _helpers.cancel_station_visits(_feature_original)
	if _feature_original.kind in FeatureKinds.BUS_STOPS or _feature_original.kind == "warehouse": _traffic.adopt_network()
	if _transship_hint_active: _snap_hints.queue_redraw()


func _cancel_feature() -> void:
	_set_entrance_walkway()
	if _lamp_stroke != null:
		_lamp_stroke.cancel()
		_lamp_stroke = null
	if _feature_preview != null:
		_feature_preview.queue_free()
		_feature_preview = null
	if _transship_hint_active: _snap_hints.queue_redraw()
	if _feature_original != null:
		_feature_original.modulate = Color.WHITE
		if _feature_original.kind in ["parking", "fuel"]: _feature_original.pose_cars()
	_feature_original = null
	_feature_valid = false
	_feature_resize_side = 0
	_feature_grab = Vector2.ZERO
	_aid_feature_grid_mode = 0
	_aid_feature_magnet = false
	_aid_hand_carry = false
	_aid_hand_moved = false
	_aid_second_touch_valid = false
	_aid_last_preview_point = Vector2.INF
	if _toolbar != null: _toolbar.set_hand_magnet_visible(false)
	_aid_base_rotation = 0.0
	_aid_magnet_lock = {}
	if not _aid_magnet_snap.is_empty():
		_aid_magnet_snap = {}
		_snap_hints.queue_redraw()
	_bridge_anchor = {}
	_update_socket_hints()


func _refresh_loose_wagons() -> void:
	for wagon in _loose_wagons:
		var match_point := _point_on_track(wagon.position)
		if match_point.is_empty() or match_point.position.distance_to(wagon.position) > 3.0:
			wagon.loose_track = null
		else:
			wagon.loose_track = match_point.track
			wagon.loose_offset = match_point.offset


func _begin_wagon_drag(pos: Vector2, create := true) -> bool:
	var best := _screen_radius(40.0)
	var source: Train
	for train in _trains:
		if not train.is_stopped(): continue
		for car in train.cars.slice(1):
			if car.global_position.distance_to(pos) < best:
				best = car.global_position.distance_to(pos)
				_wagon_drag = car
				source = train
	for wagon in _loose_wagons:
		if wagon.position.distance_to(pos) < best:
			best = wagon.position.distance_to(pos)
			_wagon_drag = wagon
			source = null
	if _wagon_drag == null:
		if not create or _point_on_track(pos).is_empty(): return false
		_wagon_drag = Train.Car.new()
		_wagon_drag.color = Color("87b5bc")
		_cargo_layer.add_child(_wagon_drag)
		_wagon_drag.position = pos
		_loose_wagons.append(_wagon_drag)
	elif source != null:
		var head := source._head
		source.cars.erase(_wagon_drag)
		_wagon_drag.reparent(_cargo_layer, true)
		_loose_wagons.append(_wagon_drag)
		source.restore_parked(head, source.facing, source._dir, source._car_spacing)
	_wagon_drag.scale = Vector2.ONE
	_wagon_drag.z_index = 15
	return true


## Existing structure or house under the finger, for moving it in hand mode.
func _feature_at(pos: Vector2) -> RailFeature:
	for feature in _features:
		if feature.kind == "animal": continue
		if feature.can_rotate():
			if feature.house_hit(pos): return feature
		elif feature.kind in ["tunnel", "bridge"]:
			if (feature.covers(pos) if feature.kind == "tunnel" else feature._spine_distance(feature.to_local(pos)) < 35) or [-1, 1].any(func(side): return feature.mouth(side).position.distance_to(pos) < _screen_radius(36)): return feature
		elif feature.kind in ["parking", "fuel", "depot", "bus_terminal", "warehouse", "pier"]:
			if feature.BOUNDS.has_point(feature.to_local(pos)): return feature
		elif feature.position.distance_to(pos) < _screen_radius(40): return feature
	return null


func _finish_wagon_drag(pos: Vector2) -> void:
	var target: Train
	var best := _screen_radius(52.0)
	for train in _trains:
		if not train.is_stopped() or train.cars.size() - 1 >= Train.MAX_WAGONS: continue
		var offset := train._head - train.cars.size() * train._car_spacing * train.facing
		var point: Vector2
		if not _switches.is_empty():
			var tail: Dictionary = _network.walk(train.track, train._head, -train.cars.size() * train._car_spacing * train.facing, train._route_choices)
			if tail.overflow > 0.001: continue
			point = tail.position
		else:
			if not train.track.closed and (offset < 0 or offset > train._length): continue
			point = train.track.curve.sample_baked(fposmod(offset, train._length) if train.track.closed else offset)
		if point.distance_to(pos) < best:
			best = point.distance_to(pos)
			target = train
	if target != null:
		_loose_wagons.erase(_wagon_drag)
		_wagon_drag.reparent(target, false)
		target.cars.append(_wagon_drag)
		target.restore_parked(target._head, target.facing, target._dir, target._car_spacing)
		_wagon_drag.loose_track = null
	else:
		var snap := _point_on_track(pos)
		if snap.is_empty():
			_cancel_interaction()
			return
		_wagon_drag.position = snap.position
		_wagon_drag.rotation = snap.track.curve.sample_baked_with_rotation(snap.offset).get_rotation()
		_wagon_drag.loose_track = snap.track
		_wagon_drag.loose_offset = snap.offset
	_wagon_drag.modulate = Color.WHITE
	_wagon_drag.z_index = 1
	_wagon_drag = null
	_refresh_station_stops()
	_commit_object_action()


func _bus_seat_at(pos: Vector2, crate := false) -> Node2D:
	var best := _screen_radius(LOAD_RADIUS)
	var result: Node2D
	for car in _cars:
		var seat: Node2D = car.empty_seat_at(pos, best, crate)
		if seat != null:
			best = seat.global_position.distance_to(pos)
			result = seat
	return result


func _person_placement(pos: Vector2) -> Dictionary:
	var parent: Node2D = _cargo_layer
	for wagon in _loose_wagons:
		if wagon.load_item == null and wagon.position.distance_to(pos) < _screen_radius(LOAD_RADIUS): parent = wagon
	for train in _trains:
		var wagon := train.empty_wagon_at(pos, _screen_radius(LOAD_RADIUS))
		if wagon != null:
			parent = wagon
			break
	var seat := _bus_seat_at(pos)
	if seat != null and (parent == _cargo_layer or seat.global_position.distance_to(pos) < parent.global_position.distance_to(pos)): parent = seat
	if parent == _cargo_layer:
		var bus := _road_car_at(pos)
		if _train_at(pos, 30) != null or bus != null:
			return {"valid": false, "reason": "full", "poses": [{"position": pos}], "parent": parent}
		for feature in _features:
			if feature.kind not in ["playground", "garden"]: continue
			var slot: Dictionary = feature.slot_at(pos)
			if not slot.is_empty(): return {"valid": slot.valid, "reason": "" if slot.valid else "full", "parent": feature, "play_slot": slot.slot, "poses": [{"position": slot.position}]}
		for station in _all_stations():
			if station.platform_hit_test(pos): parent = station
		for feature in _features:
			if feature.kind in ["bus_stop", "bus_terminal", "pier"] and feature.platform_hit_test(pos): parent = feature
	return {"valid": true, "reason": "", "parent": parent, "poses": [{"position": parent.global_position if "load_item" in parent else pos}]}


func _place_person(pos: Vector2) -> void:
	var plan := _person_placement(pos)
	if not plan.valid:
		_update_placement_preview(pos)
		_placement_preview.reject()
		return
	var parent: Node2D = plan.parent
	var person := Cargo.new()
	person.character_kind = Toolbar.CHARACTER_ACTIONS.get(_tool, "person")
	person.person_color = TRAIN_COLORS[_cargo.filter(func(item): return item.is_person).size() % TRAIN_COLORS.size()]
	PersonLookAssign.assign_new(self, person)
	parent.add_child(person)
	person.position = Vector2.ZERO if "load_item" in parent else parent.to_local(pos)
	person.z_index = 1
	if "load_item" in parent: parent.load_item = person
	if plan.has("play_slot"): parent.attach(person, plan.play_slot)
	_cargo.append(person)
	_commit_object_action()
	_return_to_hand()


func _all_stations() -> Array:
	return _stations.duplicate() if not _stations.is_empty() else ([_station] if _station != null else [])


# --- Historie Zpět a Znovu ----------------------------------------------------

func _push_history(frame: Dictionary) -> void:
	_end_free_drive_session()
	if frame.kind in ["landscape", "draw", "join", "erase"]:
		var parked_before := {}
		var change := ObstacleEdit.GEOMETRY if frame.kind == "landscape" else ObstacleEdit.CLEARANCE
		_apply_free_drive_edit(change, parked_before)
		if not parked_before.is_empty():
			frame["parked_before"] = parked_before
			if frame.kind == "landscape":
				var parked_after := {}
				for car in parked_before: parked_after[car] = car.capture_motion()
				frame["parked_after"] = parked_after
	_history.append(frame)
	_redo_stack.clear()
	_update_history_buttons()
	_request_save()


func _commit_object_action(obstacle_edit := ObstacleEdit.NONE) -> void:
	_end_free_drive_session()
	_apply_free_drive_edit(obstacle_edit)
	world_state.notify_edited()
	_refresh_wishes()
	_request_save()
	var toggle_switch = _action_toggle_switch
	_action_toggle_switch = null
	if not _action_before.is_empty():
		var after := _capture_history_state()
		# The history-only day-clock keys advance with time alone;
		# they must never turn a no-op action into an undoable frame.
		var before_cmp := _action_before.duplicate()
		before_cmp.erase("sky_day_progress")
		before_cmp.erase("sky_manual_elapsed")
		before_cmp.erase("sky_cycle_floor")
		before_cmp.erase("sky_day_date_offset")
		var after_cmp := after.duplicate()
		after_cmp.erase("sky_day_progress")
		after_cmp.erase("sky_manual_elapsed")
		after_cmp.erase("sky_cycle_floor")
		after_cmp.erase("sky_day_date_offset")
		# An automatic flip that landed during the gesture is not part
		# of it (the toggled switch's own change excepted): it must not
		# turn a no-op into an Undo step, and Undo later keeps every
		# other switch's live route anyway.
		var before_selected := {}
		for record in _action_before.get("switches", []):
			before_selected[record.get("node")] = int(record.get("selected", 1))
		after_cmp["switches"] = (after.get("switches", []) as Array).duplicate(true)
		for record in after_cmp["switches"]:
			if record.get("node") != toggle_switch and before_selected.has(record.get("node")):
				record["selected"] = before_selected[record.get("node")]
		if before_cmp != after_cmp:
			_push_history({"kind": "state", "before": _action_before, "after": after, "obstacle_edit": obstacle_edit, "toggle_switch": toggle_switch})


## A change the world made by itself (a figure arrived, somebody took a crate). It is
## saved and shown, but it is no step of Zpět, keeps Znovu, leaves an unfinished action
## of the child alone and does not end Free Drive. Undo of an earlier action restores
## its whole snapshot, so figures and crates stay consistent without a step of their own.
func commit_automatic_change() -> void:
	if not is_free_drive_active(): world_state.notify_edited()
	_refresh_wishes()
	_request_save()


func _update_history_buttons() -> void:
	world_state.notify_edited()
	_toolbar.set_can_undo(not _history.is_empty())
	_toolbar.set_can_redo(not _redo_stack.is_empty())


## Applies a "state" history frame without letting automatic season cycling
## be undone by accident: a season field this step did not change keeps its
## live value, so an automatic switch that happened after the step survives
## undo and redo of the step. Explicit changes differ between before and
## after, so they stay fully undoable; turning the cycle back on or changing
## its length restarts the countdown. The countdown itself is never restored
## from a snapshot. A world reset (`full_environment`) restores everything.
func _apply_history_state(frame: Dictionary, target: Dictionary, restore_sky_clock := false) -> void:
	_end_free_drive_session()
	cancel_sky_date_scrub()
	var before: Dictionary = frame.get("before", {})
	var after: Dictionary = frame.get("after", {})
	var merged: Dictionary = target.duplicate()
	var full := bool(frame.get("full_environment", false))
	_car_wash.clear()
	if full: # Another world.
		_drive_tracks.clear()
		_drive_piles.clear()
	if not full:
		var defaults := {"season": "summer", "season_auto": false, "season_auto_minutes": Appearance.SEASON_AUTO_DEFAULT_MINUTES,
			"day_phase": "day", "day_auto": false, "day_auto_minutes": WorldState.DAY_AUTO_DEFAULT_MINUTES,
			"sky_time_mode": "game", "sky_date_offset_days": 0, "sky_day_progress": 0.0, "sky_manual_elapsed": 0.0, "sky_cycle_floor": [], "sky_day_date_offset": 0}
		var live := {"season": _season, "season_auto": _season_auto, "season_auto_minutes": _season_auto_minutes,
			"day_phase": _day_phase, "day_auto": _day_auto, "day_auto_minutes": _day_auto_minutes,
			"sky_time_mode": sky_state.time_mode, "sky_date_offset_days": sky_state.time.date_offset_days,
			"sky_day_progress": _day_progress, "sky_manual_elapsed": sky_state.time.manual_elapsed_seconds,
			"sky_cycle_floor": sky_state.time.get_cycle_floor(), "sky_day_date_offset": sky_state.time.day_date_offset}
		for field in live:
			# Sky keys absent from both records (steps captured before
			# they existed) stay absent from the merge, so the restore
			# below leaves the live source untouched instead of
			# forcing the defaults.
			if field in ["sky_time_mode", "sky_date_offset_days", "sky_day_progress", "sky_manual_elapsed", "sky_cycle_floor", "sky_day_date_offset"] and not before.has(field) and not after.has(field):
				merged.erase(field)
				continue
			if before.get(field, defaults[field]) == after.get(field, defaults[field]):
				merged[field] = live[field]
	# Switch routes follow the same rule, one step stricter: only the
	# one switch an explicit manual toggle frame names may take its
	# recorded route, and even it must not turn while locked right now
	# (a train stands on it). Every other switch in every frame keeps
	# its live route, so an automatic flip survives undo/redo of an
	# unrelated edit and of another switch's toggle. Erased or
	# restored switches keep the target record, and a full restore
	# keeps everything.
	var toggle_switch = frame.get("toggle_switch")
	var toggle_frame: bool = toggle_switch != null
	if not full:
		var merged_switches: Array = (target.get("switches", []) as Array).duplicate(true)
		for record in merged_switches:
			var switch_node = record.get("node")
			if switch_node == null or not (switch_node in _switches): continue
			if switch_node == toggle_switch and not _network.locked(switch_node): continue
			record["selected"] = switch_node.selected
		merged["switches"] = merged_switches
	var was_season := _season
	var was_auto := _season_auto
	var was_minutes := _season_auto_minutes
	var was_sky_mode := sky_state.time_mode
	var was_sky_offset := sky_state.time.date_offset_days
	# The running sky clock (day progress, manual elapsed, cycle
	# floor + signed offset, frozen instant) is restored ONLY for
	# intentional environment/sky steps (restore_sky_clock, stamped
	# on their history pushes); undoing an ordinary building, track
	# or object edit leaves the clock completely alone — even when
	# an automatic phase transition landed mid-action.
	HistoryState.apply(self, merged, true, full or frame.get("obstacle_edit", ObstacleEdit.NONE) != ObstacleEdit.NONE, full or toggle_frame)
	# Undo/redo of a source switch (e.g. a "Teď" tap) persists the
	# restored mode like any other preference change; the session
	# date offset itself is never written.
	if sky_state.time_mode != was_sky_mode:
		_sky_pref_source_key = _sky_preference_source_key()
		if persistence_enabled:
			_save_sky_preference()
	# Time-of-day rides history-only (never in world files): on an
	# intentional environment/sky step, restore the day-clock
	# position BEFORE any frozen re-anchor below, so a paused sky
	# returns to the exact pre-step instant — date AND time of
	# day — instead of the restored date at the live clock's
	# current time (e.g. a paused Night must not come back as
	# noon). Ordinary edits skip this entirely.
	if restore_sky_clock and merged.has("sky_day_progress"):
		_day_progress = float(merged["sky_day_progress"])
		sky_state.time.set_clock_progress(_day_progress)
	if restore_sky_clock and merged.has("sky_cycle_floor"):
		sky_state.time.set_cycle_floor(merged["sky_cycle_floor"], int(merged.get("sky_day_date_offset", 0)))
	# manual_elapsed_seconds lands LATER, after events publication
	# re-anchors the manual phase below: an anchor change there
	# clamps elapsed to the window edge, which must never eat a
	# preserved deep-night elapsed (see the republish block).
	if full and not merged.has("season_auto_remaining"):
		_season_auto_remaining = season_auto_interval_seconds()
	elif _season_auto != was_auto or _season_auto_minutes != was_minutes:
		_season_auto_remaining = season_auto_interval_seconds()
	# The countdown restart above may have moved the seasonal base
	# after EntityState's reset inside HistoryState.apply: reset the
	# day-clock floor once more with the final state (fix3 point 2).
	if full or _season != was_season or _season_auto != was_auto or _season_auto_minutes != was_minutes or sky_state.time_mode != was_sky_mode or sky_state.time.date_offset_days != was_sky_offset or restore_sky_clock:
		if restore_sky_clock and merged.has("sky_cycle_floor"):
			# The exact cycle floor (+ signed offset) was already
			# restored above: a day rolled over by the automatic
			# clock survives the undo instead of re-basing onto
			# the restored source's seasonal date.
			pass
		else:
			sky_state.time.reset_cycle_floor(_season, _season_auto, _season_progress_for_sky())
		# EntityState.apply_environment already sampled above with
		# the pre-restart countdown/floor, so the stored Sun events
		# can belong to the previous source state. Publish the final
		# state's events and resample NOW, in the same step, so the
		# first normal frame after undo/redo resolves against the
		# new boundaries instead of the stale ones (fix3 point 2).
		# A flagged sky-clock restore ALWAYS republishes events and
		# re-anchors a manual phase on the restored cycle (keeping
		# the restored elapsed), even when mode/offset themselves
		# did not change — the cached anchor may belong to the
		# previous cycle (e.g. undoing a day_auto toggle at Night).
		_day_events_key = ""
		_ensure_day_events()
		if restore_sky_clock and not _day_auto:
			sky_state.time.set_manual_phase(_day_phase, true)
		# Restore the manual elapsed only NOW, after the re-anchor
		# above (whose anchor-change clamp would otherwise eat a
		# preserved deep-night elapsed past the window end), then
		# drop the frozen instant so the refresh re-freezes on the
		# restored position.
		if restore_sky_clock and merged.has("sky_manual_elapsed"):
			sky_state.time.manual_elapsed_seconds = float(merged["sky_manual_elapsed"])
		if restore_sky_clock and sky_state.time.time_paused:
			sky_state.time.drop_frozen()
		if _refresh_day_light(true):
			_apply_light_change()


func _redo_last_action() -> void:
	observatory_visit.abort()
	_end_free_drive_session()
	if _active_index != -1 or _drawing != null or _erasing:
		_cancel_interaction()
		return
	_cancel_interaction()
	if _redo_stack.is_empty():
		return
	var frame: Dictionary = _redo_stack.pop_back()
	if frame.kind == "train_move":
		frame.train.restore_motion(frame.after, true)
		_refresh_station_stops()
	elif frame.kind == "landscape":
		_landscape.cells = frame.after.duplicate()
		_landscape.queue_redraw()
		invalidate_free_drive_obstacles()
		_restore_free_drive_parking(frame.get("parked_after", {}))
	elif frame.kind == "state":
		_apply_history_state(frame, frame.after, bool(frame.get("restore_sky_clock", false)))
	else:
		# Draw/erase/join steps never change the season fields, so their redo
		# keeps the live season and countdown instead of rewinding an
		# automatic switch that landed between undo and redo.
		var merged: Dictionary = frame.redo_state.duplicate()
		merged["season"] = _season
		merged["season_auto"] = _season_auto
		merged["season_auto_minutes"] = _season_auto_minutes
		merged["day_phase"] = _day_phase
		merged["day_auto"] = _day_auto
		merged["day_auto_minutes"] = _day_auto_minutes
		# Non-environment redo never rewrites the live sky source or
		# the session date offset from the older track snapshot.
		merged["sky_time_mode"] = sky_state.time_mode
		merged["sky_date_offset_days"] = sky_state.time.date_offset_days
		HistoryState.apply(self, merged)
	_history.append(frame)
	_update_history_buttons()
	_request_save()


# --- Ruční stanice a náhled přichycení ----------------------------------------

func _begin_station_placement(world_pos: Vector2, existing: Station = null) -> void:
	_station_preview = Station.new()
	_station_preview.winter = _season == "winter"
	_station_preview.set_christmas(christmas_active(), _evening)
	_station_preview.small = _tool == Toolbar.Action.SMALL_STATION
	_preview_layer.add_child(_station_preview)
	_station_drag_offset = Vector2.ZERO
	_moving_station = existing if existing != null else (_station if not multiple_stations_enabled else null)
	if _moving_station != null:
		_station_preview.small = _moving_station.small
		_station_preview.automatic_departure = _moving_station.automatic_departure
		_station_preview.helpers = _moving_station.helpers
		_moving_station.modulate.a = 0.35
		if _moving_station.hit_test(world_pos):
			_station_drag_offset = _moving_station.to_global(_moving_station.building_center()) - world_pos
	_update_station_preview(world_pos)


const WATER_RAMP_NOTICE := "Voda by zvedla most moc blízko stanice, depa nebo přejezdu."
const RAMP_STATION_NOTICE := "Stanice potřebuje rovnou kolej, ne nájezd na most."
const RAMP_DEPOT_NOTICE := "Depo potřebuje rovnou kolej, ne nájezd na most."


## Whether the stretch [low, high] of a track reaches the long ramp of a rail
## deck over water. Platforms and engine sheds stand on the ground.
func in_stream_ramp(track: Node2D, low: float, high: float) -> bool:
	if track == null or not is_instance_valid(track): return false
	var length: float = track.length()
	for bridge in _streams.bridges:
		if bridge.attached_track != track: continue
		var ramp: float = BridgeProfile.LAKE_RAIL_RAMP if _bridge_over_lake(track, bridge) else BridgeProfile.STATION_RAMP_CLEAR
		var reach: float = bridge.half_length + ramp
		var centres: Array = [bridge.dock_offset - length, bridge.dock_offset, bridge.dock_offset + length] if track.closed else [bridge.dock_offset]
		for centre in centres:
			if centre + reach > low and centre - reach < high: return true
	return false


## A deck over a lake keeps its taller profile and its longer ramp.
func _bridge_over_lake(track: Node2D, bridge: Node2D) -> bool:
	if not _streams.has_lakes(): return false
	var steps := maxi(1, ceili(bridge.half_length * 2.0 / BridgeProfile.SAMPLE_STEP))
	for i in steps + 1:
		var offset: float = bridge.dock_offset - bridge.half_length + bridge.half_length * 2.0 * i / steps
		offset = fposmod(offset, track.length()) if track.closed else clampf(offset, 0.0, track.length())
		if _streams.near_lake(track.to_global(track.curve.sample_baked(offset)), BridgeProfile.DECK_HALF - 6.0): return true
	return false


## Stations and engine sheds of `track` that a water ramp would reach if the
## track had the shape `curve`.
func _curve_ramp_blocks(track: Track, curve: Curve2D) -> Array:
	var found: Array = []
	var length := curve.get_baked_length()
	var intervals: Array = _streams.water_intervals(curve, track.global_transform, track.closed, Track.BED_HALF, 20)
	if intervals.is_empty(): return found
	var stretches: Array = []
	for station in _all_stations():
		if station.attached_track != track: continue
		var at := curve.get_closest_offset(track.to_local(station.global_position))
		var reach: float = station.platform_rect().size.x * 0.5
		stretches.append([station, at - reach, at + reach])
	for feature in _features:
		if feature.kind != "depot" or feature.track != track: continue
		var end: float = length if feature.end_at_max else 0.0
		stretches.append([feature, end - Depot.LENGTH, end + Depot.LENGTH])
	for stretch in stretches:
		for interval in intervals:
			var low: float = interval.x - BridgeProfile.STATION_RAMP_CLEAR
			var high: float = interval.y + BridgeProfile.STATION_RAMP_CLEAR
			if high > float(stretch[1]) and low < float(stretch[2]):
				found.append(stretch[0])
				break
	return found


func _new_ramp_block(before: Array) -> bool:
	for item in _ramp_blocked_structures():
		if item is Vector2:
			if not before.any(func(old): return old is Vector2 and old.distance_squared_to(item) < 4.0): return true
		elif not before.has(item): return true
	return false


## Stations, engine sheds and level crossings a water ramp now reaches. New
## water may not lift any of them onto a ramp.
func _ramp_blocked_structures() -> Array:
	var found: Array = []
	for station in _all_stations():
		if not is_instance_valid(station.attached_track): continue
		var reach: float = station.platform_rect().size.x * 0.5
		if in_stream_ramp(station.attached_track, station.dock_offset - reach, station.dock_offset + reach): found.append(station)
	for feature in _features:
		if feature.kind != "depot" or feature.track == null or not is_instance_valid(feature.track): continue
		var end: float = feature.track.length() if feature.end_at_max else 0.0
		if in_stream_ramp(feature.track, end - Depot.LENGTH, end + Depot.LENGTH): found.append(feature)
	for point in _roads.stream_ramp_conflicts: found.append(point)
	return found


func _update_station_preview(world_pos: Vector2) -> void:
	var target := world_pos + _station_drag_offset
	var nearest: Track = null
	var offset := 0.0
	var best := STATION_SNAP_RADIUS
	for track in _tracks:
		var candidate := track.curve.get_closest_offset(track.to_local(target))
		var point := track.to_global(track.curve.sample_baked(candidate))
		var distance := point.distance_to(target)
		if distance < best:
			nearest = track
			offset = candidate
			best = distance
	_station_on_ramp = false
	_station_preview_valid = nearest != null
	if nearest != null:
		var xf := nearest.global_transform * nearest.curve.sample_baked_with_rotation(offset)
		var side := (target - xf.origin).dot(xf.y) > 12.0
		_station_preview.snap_to(nearest, offset, side)
		var reach: float = _station_preview.platform_rect().size.x * 0.5
		_station_on_ramp = in_stream_ramp(nearest, offset - reach, offset + reach)
		_station_preview_valid = not _streams.footprint_wet(_station_preview, _station_preview.bounds_rect()) and not _roads.footprint_blocked(_station_preview, _station_preview.bounds_rect()) and not _station_on_ramp
		_station_preview.modulate = Color(1, 1, 1, 0.6) if _station_preview_valid else Color(1, 0.55, 0.45, 0.5)
	else:
		_station_preview.position = target - _station_preview.building_center()
		_station_preview.rotation = 0.0
		_station_preview.modulate = Color(1, 0.55, 0.45, 0.5)
	_station_preview.z_index = 12
	_snap_hints.queue_redraw()


func _finish_station_placement() -> void:
	if not _station_preview_valid:
		if _station_on_ramp: _toolbar.show_play_notice_key(RAMP_STATION_NOTICE)
		return
	if _moving_station == null:
		_station = _station_preview
		_station_preview = null
		_stations.append(_station)
		_adopt_finished(_station)
		for spot in _station.cargo_spots():
			var item := Cargo.new()
			_station.add_child(item)
			item.place(_station, spot, false)
			_cargo.append(item)
		for spot in _station.passenger_spots():
			var person := Cargo.new()
			person.character_kind = "person"
			person.person_color = TRAIN_COLORS[_cargo.filter(func(item): return item.is_person).size() % TRAIN_COLORS.size()]
			PersonLookAssign.assign_new(self, person)
			_station.add_child(person)
			person.place(_station, spot, false)
			_cargo.append(person)
	else:
		_station = _moving_station
		if _helpers != null: _helpers.cancel_station_visits(_station)
		_station.global_transform = _station_preview.global_transform
		_station.attached_track = _station_preview.attached_track
		_station.dock_offset = _station_preview.dock_offset
	_station.modulate = Color.WHITE
	_station.z_index = 1
	_cancel_station_placement()
	_refresh_station_stops()
	_clack.play()
	_return_to_hand()
	_commit_object_action(ObstacleEdit.GEOMETRY)


func _cancel_station_placement() -> void:
	_station_on_ramp = false
	if _station_preview != null:
		_station_preview.queue_free()
		_station_preview = null
	for station in _all_stations():
		station.modulate = Color.WHITE
	_moving_station = null
	_station_preview_valid = false
	_station_drag_offset = Vector2.ZERO
	if _transship_hint_active: _snap_hints.queue_redraw()


func _unload_train(train: Train) -> void:
	for item in _cargo:
		if item.get_parent() in train.cars:
			item.get_parent().load_item = null
			item.place(_cargo_layer, _cargo_layer.to_local(item.global_position), false)


# --- Kamera, přiblížení a sledování -------------------------------------------

func _screen_to_world(screen_pos: Vector2) -> Vector2:
	return get_canvas_transform().affine_inverse() * screen_pos


func _pan_world(screen_delta: Vector2) -> void:
	if _toolbar.reset_pending: return
	_follow = null
	_camera.position -= screen_delta / _camera.zoom.x
	_camera.force_update_scroll()
	queue_redraw()
	_request_save(false)


func _zoom_at(screen_pos: Vector2, zoom: float) -> void:
	_set_view_anchor(_screen_to_world(screen_pos), screen_pos, zoom)
	if not _toolbar.reset_pending: _toolbar.zoom_control().present(_camera.zoom.x)


func _zoom_from_control(zoom: float) -> void:
	_zoom_at(get_viewport_rect().size * 0.5, zoom)


func _set_view_anchor(anchor: Vector2, to_screen: Vector2, zoom: float) -> void:
	if _toolbar.reset_pending: return
	_follow = null
	_camera.zoom = Vector2.ONE * clampf(zoom, MIN_ZOOM, MAX_ZOOM)
	_camera.force_update_scroll()
	_camera.position += anchor - _screen_to_world(to_screen)
	_camera.force_update_scroll()
	_hover_endpoint = {}
	queue_redraw()
	_request_save(false)


func _screen_radius(pixels: float) -> float:
	return pixels / _camera.zoom.x


func _visible_world_rect() -> Rect2:
	var start := _screen_to_world(Vector2.ZERO)
	return Rect2(start, _screen_to_world(get_viewport_rect().size) - start)


## Whether something this large on the ground can appear or go at `point` without being
## seen: it is out of the picture, or in 3D farther than `unseen` map units.
func out_of_sight(point: Vector2, radius: float, unseen := INF) -> bool:
	if not in_3d(): return not _visible_world_rect().grow(radius * 2.0).has_point(point)
	var camera: Camera3D = view_mode.view.camera
	var place := Vector3(point.x, 0.0, point.y) * WorldScale.SCALE
	if camera.global_position.distance_to(place) > unseen * WorldScale.SCALE: return true
	var side := camera.global_basis.x * radius * 2.0 * WorldScale.SCALE
	return not (camera.is_position_in_frustum(place) or camera.is_position_in_frustum(place - side) or camera.is_position_in_frustum(place + side))


## Eases the view toward the followed vehicle or, in cinema, a wandering point.
func _update_camera_follow(delta: float) -> void:
	if _cinema:
		_cinema_clock -= delta
		if _cinema_clock <= 0.0 or (_follow != null and not is_instance_valid(_follow)): _choose_cinema_target()
	var focus := _cinema_point
	if _follow != null and is_instance_valid(_follow): focus = _follow.global_position
	elif not _cinema:
		_follow = null
		return
	var middle := get_viewport_rect().size * 0.5 if _cinema else _toolbar.safe_view_rect().get_center()
	var ease_rate := 1.0 - exp(-delta * (1.1 if _cinema else 4.0))
	var previous := _camera.position
	_camera.position += (focus - _screen_to_world(middle)) * ease_rate
	_camera.force_update_scroll()
	queue_redraw()
	if _camera.position != previous: _request_save(false)


func _choose_cinema_target() -> void:
	_cinema_clock = randf_range(9.0, 14.0)
	var movers: Array = []
	for train in _trains:
		if not train.is_stopped(): movers.append(train.cars[0])
	for car in _cars:
		if car.road >= 0 and not car.stopped: movers.append(car)
	if movers.size() > 1: movers = movers.filter(func(node): return node != _follow)
	if not movers.is_empty():
		_follow = movers.pick_random()
		return
	_follow = null
	var area := _scene_bounds(true, true)
	_cinema_point = area.position + area.size * Vector2(randf(), randf())


func _start_cinema() -> void:
	_cancel_interaction()
	_toolbar.close_menus()
	_toolbar.zoom_control().dismiss()
	_cinema = true
	_toolbar.visible = false
	_choose_cinema_target()


func _stop_cinema() -> void:
	_cinema = false
	_follow = null
	_toolbar.visible = true


func _return_to_railway() -> void:
	if view_mode != null and view_mode.mode == ViewMode.LANDSCAPE:
		view_mode.focus_railway()
		return
	set_view_mode(ViewMode.MAP)
	_cancel_interaction()
	_follow = null
	var previous_zoom := _camera.zoom.x
	var bounds := _scene_bounds(not _landscape.generated, true)
	var view := _toolbar.safe_view_rect()
	if bounds.size.x > 0.0 and bounds.size.y > 0.0:
		# Fit the whole drawn scene into the part of the screen no control covers.
		var fit := minf(view.size.x / bounds.size.x, view.size.y / bounds.size.y)
		_camera.zoom = Vector2.ONE * clampf(fit, MIN_ZOOM, MAX_ZOOM)
		_camera.force_update_scroll()
		_camera.position = bounds.get_center() - (view.position + view.size * 0.5) / _camera.zoom.x
	else:
		_camera.zoom = Vector2.ONE
		_camera.position = -view.get_center() if _landscape.generated else Vector2.ZERO
	_camera.force_update_scroll()
	_hover_endpoint = {}
	if not is_equal_approx(previous_zoom, _camera.zoom.x): _toolbar.zoom_control().present(_camera.zoom.x)
	queue_redraw()
	_request_save(false)


## Shows `area` in the part of the screen no control covers, but never so small that houses lose their detail: a
## narrow phone then sees the middle of the area only.
func _frame_view(area: Rect2) -> void:
	var view := _toolbar.safe_view_rect()
	var fit := minf(view.size.x / area.size.x, view.size.y / area.size.y)
	_camera.zoom = Vector2.ONE * clampf(fit, PRESET_MIN_ZOOM, 1.0)
	_camera.position = area.get_center() - view.get_center() / _camera.zoom.x
	_camera.force_update_scroll()


## World-space box around everything the child has built, with room for its width.
## Home and idle Cinema frame the layout. A detached car can be arbitrarily
## far away, but remains a useful target when there is nothing else to show.
func _scene_bounds(include_nature := true, frame_layout := false) -> Rect2:
	var bounds := Rect2()
	var found := false
	var boxes: Array[Rect2] = []
	for car in _cars:
		if frame_layout and car.road < 0 and car.parked_lot == null: continue
		boxes.append(Rect2(car.position, Vector2.ZERO).grow(24))
	for points in _roads.paths:
		for point in points: boxes.append(Rect2(point, Vector2.ZERO).grow(Roads.Art.SHOULDER * 0.5))
	if include_nature:
		for points in _streams.paths + _streams.lakes:
			for point in points: boxes.append(Rect2(point, Vector2.ZERO).grow(Streams.Art.BANK_WIDTH * 0.5))
	for track in _tracks:
		if track.curve == null: continue
		var low := Vector2(INF, INF)
		var high := Vector2(-INF, -INF)
		for point in track.curve.get_baked_points():
			var at := track.to_global(point)
			low = low.min(at)
			high = high.max(at)
		boxes.append(Rect2(low, high - low).grow(26.0))
	for station in _all_stations():
		var low := Vector2(INF, INF)
		var high := Vector2(-INF, -INF)
		var station_bounds: Rect2 = station.bounds_rect()
		for corner in [station_bounds.position, station_bounds.end, Vector2(station_bounds.position.x, station_bounds.end.y), Vector2(station_bounds.end.x, station_bounds.position.y)]:
			var at: Vector2 = station.to_global(corner)
			low = low.min(at)
			high = high.max(at)
		boxes.append(Rect2(low, high - low).grow(10.0))
	for feature in _features:
		if feature.can_rotate():
			var house_bounds: Rect2 = feature.art_bounds().grow(6)
			var transformed := Rect2(feature.to_global(house_bounds.position), Vector2.ZERO)
			for corner in [house_bounds.end, Vector2(house_bounds.position.x, house_bounds.end.y), Vector2(house_bounds.end.x, house_bounds.position.y)]:
				transformed = transformed.expand(feature.to_global(corner))
			boxes.append(transformed)
			continue
		if feature.kind == "bridge" and feature.draw_legacy_water:
			for point in feature.bridge_water_points(): boxes.append(Rect2(feature.to_global(point), Vector2.ZERO).grow(Streams.Art.BANK_WIDTH * 0.5))
		if feature.kind == "crossing" and not feature.road_connected and not feature.crossing_suppressed:
			for point in feature.crossing_road_points(): boxes.append(Rect2(point, Vector2.ZERO).grow(Roads.Art.SHOULDER * 0.5))
		var reach: float = {"tunnel": 80.0, "crossing": 110.0, "bridge": 135.0}.get(feature.kind, 40.0)
		var points: PackedVector2Array = feature.spine() if feature.kind == "tunnel" else PackedVector2Array([Vector2.ZERO])
		for point in points: boxes.append(Rect2(feature.to_global(point), Vector2.ZERO).grow(reach))
	for wagon in _loose_wagons: boxes.append(Rect2(wagon.global_position, Vector2.ZERO).grow(34.0))
	for train in _trains:
		for car in train.cars: boxes.append(Rect2(car.global_position, Vector2.ZERO).grow(34.0))
	if include_nature and not _landscape.cells.is_empty():
		var low := Vector2(INF, INF)
		var high := Vector2(-INF, -INF)
		for cell in _landscape.cells:
			low = low.min(Vector2(cell) * Landscape.CELL)
			high = high.max((Vector2(cell) + Vector2.ONE) * Landscape.CELL)
		boxes.append(Rect2(low, high - low).grow(16))
	if frame_layout and boxes.is_empty():
		for car in _cars: boxes.append(Rect2(car.position, Vector2.ZERO).grow(24))
	for box in boxes:
		bounds = box if not found else bounds.merge(box)
		found = true
	return bounds


# --- Běh na pozadí a nový svět ------------------------------------------------

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST: _go_back()
	if what in [NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_WM_WINDOW_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED]:
		_in_background = false
		_window_focused = true
		_sync_screen_awake()
		if _soundscape != null: _soundscape.set_background(false)
		if _updater != null: _updater.resumed()
		if view_mode != null and is_instance_valid(view_mode): view_mode._sync_free_drive_hud()
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		_in_background = true
		_window_focused = false
		var suspend := _application_platform != "Windows" or what == NOTIFICATION_APPLICATION_PAUSED
		if suspend: set_simulation_paused(true)
		else: _sync_screen_awake()
		if _soundscape != null: _soundscape.set_background(suspend)
		if suspend and _free_drive_audio != null: _free_drive_audio.silence()
		if observatory_visit.pending(): observatory_visit.cancel()
		_reset_pointer_state(true)
		_toolbar.music_controls().dismiss()
		if _toolbar != null: _toolbar.cancel_reset()
		_save_world()
		_flush_audio()
		if view_mode != null and is_instance_valid(view_mode): view_mode._sync_free_drive_hud()


## One Android Back request: at most one step, the last one from 3D to the map.
## It never ends the game: on the bare map it does nothing. The child leaves with
## the system's Home, and going to the background saves (`_notification`).
func _go_back() -> void:
	var cancelled := _cancel_held_press()
	if _back_step() or cancelled or view_mode == null or not is_instance_valid(view_mode): return
	if view_mode.leave_to_map() or not in_3d() or view_mode.preparing or not simulation_paused: return
	# Paused, like a tap on the map button: the first request only resumes.
	set_simulation_paused(false)
	_soundscape.unlock()


## The one order shared by Android Back and Escape: modal panel, new-world
## question, parents subpage, open menu, cinema, then the 3D view's own step.
## Takes at most one step and returns whether it took one.
func _back_step() -> bool:
	if _toolbar == null: return false
	var panels := modal_panels()
	panels.reverse()
	for panel in panels:
		if panel.opened:
			panel.go_back()
			return true
	if _toolbar.reset_pending:
		_cancel_interaction()
		_toolbar.cancel_reset()
	elif _toolbar.parents_page_open(): _toolbar.activate(Toolbar.Action.MENU_BACK)
	elif _toolbar.picker_open(): _toolbar.close_menus()
	elif _cinema: _stop_cinema()
	elif observatory_visit.cancel(): pass
	else: return view_mode != null and is_instance_valid(view_mode) and view_mode.go_back_step()
	return true


## Drops a press held on the toolbar (its buttons, music or zoom), so that
## its release does nothing. Returns whether there was one.
func _cancel_held_press() -> bool:
	if _ui_action == Toolbar.Action.NONE and not _music_interacting and not _zoom_interacting: return false
	_toolbar.zoom_control().cancel_interaction()
	_cancel_interaction(false)
	return true


static func is_escape(event: InputEvent) -> bool:
	return event is InputEventKey and event.pressed and (event.keycode == KEY_ESCAPE or event.physical_keycode == KEY_ESCAPE)


## One Escape, whoever heard it first (the 3D view or this node): a held
## toolbar press is dropped, then one step in the order of Android Back, then
## the steps only Escape has (3D to the map, unfinished work, selections).
## Escape never leaves the game. A modal panel handles its own Escape.
func escape_step(event: InputEvent = null) -> bool:
	if event != null and event.is_echo(): return false
	var cancelled := _cancel_held_press()
	if _back_step(): return true
	if not cancelled and view_mode != null and is_instance_valid(view_mode) and view_mode.leave_to_map(): return true
	if not cancelled and not _has_unfinished_work(): return false
	_cancel_interaction()
	_house_rotation.clear_selection()
	_vehicle_controls.clear()
	_selection_hint.refresh()
	return true


## A stroke, placement, carried object, held press or selection that Escape drops.
func _has_unfinished_work() -> bool:
	return _drawing != null or _erasing or _painting or _streaming or _walking_draw or _road_drawing or _pressed_car != null or _dragged_car != null or _placing_car or _placing_train or _placing_person or _pressed_train != null or _dragged_train != null or _dragged_cargo != null or _wagon_drag != null or _feature_preview != null or _station_preview != null or _vehicle_controls.available() or is_instance_valid(_house_rotation.house) or _pressed_boat != null or _dragged_boat != null or _placing_boat or _placing_pond or _pending_switch != null or _pending_sign or not _pending_signal.is_empty() or _pending_signal_erase or _pending_feature != null or _placing_signal or _pressed_station != null or _pressed_house != null or _pressed_snowman != null or _pressed_garden != null or _pressed_fuel != null or _pressed_depot != null


func _request_world_reset(generated := false, preset := "") -> void:
	observatory_visit.abort()
	set_view_mode(ViewMode.MAP)
	_cancel_interaction()
	_hover_endpoint = {}
	_generate_pending = generated
	_preset_pending = preset
	_toolbar.show_reset_confirmation(generated, preset)
	queue_redraw()


## The answer to the question. A finished world takes a moment to build, so its picture is painted first.
func _replace_world() -> void:
	# The waiting frames belong to this request alone: read the pendings now, and if the question was
	# cancelled or replaced while they ran, the old world stays and the newer request owns the answer.
	var generated := _generate_pending
	var preset := _preset_pending
	if not preset.is_empty():
		_toolbar.show_building(preset)
		for i in 2: await get_tree().process_frame
		if not _toolbar.reset_pending or _preset_pending != preset or _generate_pending != generated: return
		_toolbar.cancel_reset()
	_reset_world(generated, preset)


func _set_upload(value: bool) -> void:
	if _uploader == null or not _uploader.set_enabled(value):
		_toolbar.show_play_notice_key("Posílání světů zatím není v této verzi hry nastavené.")
		return
	_toolbar.set_upload(_uploader.enabled)
	_toolbar.show_play_notice_key("Posílání světů je zapnuté." if _uploader.enabled else "Posílání světů je vypnuté.")


## The finished world is handed to the uploader (own thread) before it is replaced.
func _upload_current_world(reason: String) -> void:
	if _uploader != null and _uploader.enabled: _uploader.submit(WorldStore.capture(self, true), reason)


## `preset` names a finished settlement of world_presets/ ("" for none); it implies the generated country around it.
func _reset_world(generated := false, preset := "") -> void:
	observatory_visit.abort()
	_end_free_drive_session()
	_cancel_interaction()
	_upload_current_world("generated" if generated else "reset")
	var before := _capture_history_state()
	before["view"] = {"position": _camera.position, "zoom": _camera.zoom}
	var empty := {"tracks": [], "trains": [], "stations": [], "cargo": [], "loose": [], "switches": [], "features": [], "evening": false, "day_phase": "day", "day_auto": false, "day_auto_minutes": WorldState.DAY_AUTO_DEFAULT_MINUTES, "season": "summer", "season_auto": false, "season_auto_minutes": Appearance.SEASON_AUTO_DEFAULT_MINUTES, "color": 0, "landscape": {},
		"view": {"position": Vector2.ZERO, "zoom": Vector2.ONE}}
	var target := empty
	if generated:
		var seed_value := randi()
		_crash_reports.generation_seed = seed_value
		_crash_reports.generation_preset = preset
		_crash_reports.record("generate", {"seed": seed_value} if preset.is_empty() else {"seed": seed_value, "preset": preset})
		if preset.is_empty(): target.merge(WorldGenerator.generate(seed_value), true)
		target.view = {"position": -_toolbar.safe_view_rect().get_center(), "zoom": Vector2.ONE}
		if not preset.is_empty():
			var built := WorldPresets.build(self, preset, seed_value, empty)
			if not built.failed.is_empty():
				# Not even the fallback stood complete: the old world stays exactly as it was,
				# without a history record or a generation change, and the player is told calmly.
				HistoryState.apply(self, before)
				_toolbar.show_play_notice_key("Nový svět se nepovedlo postavit. Tvůj svět zůstal, jak byl.")
				return
			_frame_view(built.plan.view)
			target = _capture_history_state()
			target["view"] = {"position": _camera.position, "zoom": _camera.zoom}
			# Numbers only: which seed and variant really stand when they differ from the asked ones.
			var accepted_seed: int = WorldPresets.FALLBACK_SEEDS[preset] if built.plan.variant == 0 and not built.discarded.is_empty() else seed_value
			if accepted_seed != seed_value or built.plan.variant != 0:
				_crash_reports.record("generate", {"seed": accepted_seed, "preset": preset, "variant": built.plan.variant})
	if preset.is_empty(): HistoryState.apply(self, target)
	_season_auto_remaining = season_auto_interval_seconds()
	# A fresh world is a season-date source change even when the
	# previous world happened to sit on the same fields (fix3 point 2).
	sky_state.time.reset_cycle_floor(_season, _season_auto, _season_progress_for_sky())
	world_state.generation += 1
	if _walks != null: _walks.gazing.reset()
	_push_history({"kind": "state", "before": before, "after": target, "full_environment": true, "restore_sky_clock": true})
	for player in find_children("*", "AudioStreamPlayer", true, false):
		if player.get_parent() != _soundscape: player.stop()
	_smoke.clear()
	if _crate_wishes != null: _crate_wishes.reset()
	_select_tool(Toolbar.Action.HAND)
	_request_save()


func _train_at(pos: Vector2, radius := TAP_RADIUS) -> Train:
	for train in _trains:
		if train.hit_test(pos, _screen_radius(radius)):
			return train
	return null


# --- Mazání a kreslení trati --------------------------------------------------

func _begin_erasing(pos: Vector2) -> void:
	_erasing = true
	_hover_endpoint = {}
	_erase_last_pointer = pos
	var best := _screen_radius(ERASE_PICK_RADIUS)
	for track in _tracks:
		var offset := track.curve.get_closest_offset(pos)
		var distance := track.curve.sample_baked(offset).distance_to(pos)
		if distance < best:
			best = distance
			_erase_track = track
	if _erase_track != null:
		for train in _trains:
			if train.track == _erase_track:
				train.hold_for_edit(true)
				_edit_trains.append(train)
	_update_erase_preview(pos)


func _update_erase_preview(pos: Vector2) -> void:
	if _erase_track == null:
		return
	var curve := _erase_track.curve
	var blocked_points := PackedVector2Array()
	var center := pos
	_erase_blocked = false
	# I rychlĂ˝ tah s Ĺ™Ă­dkĂ˝mi udĂˇlostmi projde celou skuteÄŤnou stopu ukazatele.
	# Nespojujeme pouhĂ© vzdĂˇlenosti na kĹ™ivce: pĹ™es vnitĹ™ek okruhu by mazaly oklikou.
	var steps := maxi(1, ceili(_erase_last_pointer.distance_to(pos) / minf(12.0, _screen_radius(ERASE_PICK_RADIUS) * 0.5)))
	var max_offset_step := Erasing.HALF_SPAN + 2.0 * _erase_last_pointer.distance_to(pos) / steps
	for i in range(1, steps + 1):
		var pointer := _erase_last_pointer.lerp(pos, float(i) / steps)
		var offset := curve.get_closest_offset(pointer)
		if curve.sample_baked(offset).distance_to(pointer) >= _screen_radius(ERASE_PICK_RADIUS):
			continue
		var span := Erasing.select_span(curve, offset, _erase_track.closed)
		if _erase_plan_protected(span):
			_record_erase_sample(offset, [], max_offset_step)
			if i == steps:
				_erase_blocked = true
				blocked_points = span.points
				center = span.center
		else:
			_record_erase_sample(offset, span.cuts, max_offset_step)
	_erase_last_pointer = pos
	var cuts: Array = []
	for run: Array in _erase_runs:
		for sample: Dictionary in run:
			cuts.append_array(sample.cuts)
	var plan := Erasing.plan_cuts(curve, cuts, _erase_track.closed)
	# Ani slouÄŤenĂ­ blĂ­zkĂ˝ch Ĺ™ezĹŻ a odstranÄ›nĂ­ drobkĹŻ nesmĂ­ zasĂˇhnout soupravu.
	if plan.is_empty() or not _erase_plan_protected(plan):
		_erase_span = plan
	_erase_overlay.show_spans(_erase_span.get("strokes", []), blocked_points, center)


func _record_erase_sample(offset: float, cuts: Array, max_step: float) -> void:
	if not _erase_run.is_empty():
		var previous: float = _erase_run[-1].offset
		var delta := offset - previous
		if _erase_track.closed:
			var length := _erase_track.length()
			delta = wrapf(delta, -length * 0.5, length * 0.5)
		if absf(delta) > max_step:
			# NĂˇvrat na vzdĂˇlenou ÄŤĂˇst cesty zaklĂˇdĂˇ oddÄ›lenĂ˝ zĂˇsah, bez spojenĂ­ oklikou.
			_erase_run = []
		else:
			offset = previous + delta
			var direction := signf(previous - float(_erase_run[0].offset))
			if delta * direction < 0.0:
				# NĂˇvrat po vlastnĂ­ stopÄ› zahazuje vzorky za aktuĂˇlnĂ­m koncem vĂ˝bÄ›ru.
				while _erase_run.size() > 1 and (float(_erase_run[-1].offset) - offset) * direction > 0.001:
					_erase_run.pop_back()
	if _erase_run.is_empty():
		_erase_runs.append(_erase_run)
	var sample := {"offset": offset, "cuts": cuts}
	if not _erase_run.is_empty() and absf(float(_erase_run[-1].offset) - offset) <= 0.001:
		_erase_run[-1] = sample
	else:
		_erase_run.append(sample)


func _erase_plan_protected(plan: Dictionary) -> bool:
	for train in _trains:
		if not _switches.is_empty():
			for cut: Vector2 in plan.cuts:
				if _network.protected_span(_erase_track, {"low": cut.x, "high": cut.y}, train): return true
		if train.track == _erase_track:
			for cut: Vector2 in plan.cuts:
				if Erasing.is_protected({"low": cut.x, "high": cut.y}, train, _erase_track.closed):
					return true
	return false


func _finish_erasing() -> void:
	if _erase_span.is_empty() or _erase_plan_protected(_erase_span):
		return
	var source := _erase_track
	var pieces: Array = []
	for range_data in _erase_span.pieces:
		var piece := Erasing.make_piece(source.curve, range_data.start, range_data.length, source.closed)
		var track := Track.new()
		_track_layer.add_child(track)
		track.use_curve(piece.curve, false)
		track.sources = [source] + source.sources
		piece["track"] = track
		pieces.append(piece)
	var plans: Array = []
	for train in _trains:
		if train.track != source:
			continue
		var mapped := _erased_offset(pieces, train._head)
		if mapped.is_empty():
			# PĹ™ed potvrzenĂ­m vĹľdy musĂ­ existovat pĹ™eĹľivĹˇĂ­ cesta pro kaĹľdou soupravu.
			for piece in pieces:
				piece.track.queue_free()
			return
		mapped["train"] = train
		plans.append(mapped)
	var stations: Array = []
	for station in _all_stations():
		if station.attached_track == source:
			stations.append({"node": station, "offset": station.dock_offset, "transform": station.global_transform,
				"mapped": _erased_offset(pieces, station.dock_offset)})
	_push_history({"kind": "erase", "source": source, "order": _tracks.duplicate(), "pieces": pieces,
		"stations": stations, "train_signals": _train_signals.duplicate(true)})
	var index := _tracks.find(source)
	_tracks.remove_at(index)
	for i in pieces.size():
		_tracks.insert(index + i, pieces[i].track)
	source.visible = false
	for plan in plans:
		plan.train.rebind_track(plan.track, plan.offset, false)
	for plan in stations:
		plan.node.attached_track = plan.mapped.track if not plan.mapped.is_empty() else null
		if not plan.mapped.is_empty():
			plan.node.dock_offset = plan.mapped.offset
	_refresh_station_stops()
	_toolbar.set_can_undo(true)
	_clack.play()


func _erased_offset(pieces: Array, offset: float) -> Dictionary:
	for piece in pieces:
		var mapped := Erasing.to_piece(piece, offset)
		if mapped >= 0.0:
			var point: Vector2 = piece.source_curve.sample_baked(offset)
			mapped = Connections.closest_in_range(piece.curve, point, mapped - 12.0, mapped + 12.0)
			return {"track": piece.track, "offset": mapped}
	return {}


func _cancel_erasing() -> void:
	if not _erasing:
		return
	_erasing = false
	_erase_track = null
	_erase_span = {}
	_erase_blocked = false
	_erase_last_pointer = Vector2.ZERO
	_erase_runs.clear()
	_erase_run = []
	_erase_overlay.visible = false
	_reset_draw_snaps()


func _undo_erasing(frame: Dictionary) -> void:
	var source: Track = frame.source
	var plans: Array = []
	var station_plans: Dictionary = {}
	for piece in frame.pieces:
		for train in _trains:
			if train.track == piece.track:
				var offset := Erasing.to_source(piece, train._head)
				offset = Connections.closest_in_range(source.curve, piece.curve.sample_baked(train._head), offset - 12.0, offset + 12.0)
				plans.append({"train": train, "offset": offset})
		for station in _all_stations():
			if station.attached_track == piece.track:
				station_plans[station] = Erasing.to_source(piece, station.dock_offset)
		_retire_history_node(piece.track)
	for saved in frame.stations:
		if saved.node in _all_stations() and saved.node.attached_track == null and saved.node.global_transform.is_equal_approx(saved.transform):
			station_plans[saved.node] = saved.offset
	source.visible = true
	_tracks.assign(frame.order)
	# Signals erased with their track span come back with it (Redo
	# replays the state captured at Undo, where they are gone again).
	_train_signals = (frame.get("train_signals", _train_signals) as Array).duplicate(true)
	for plan in plans:
		plan.train.rebind_track(source, plan.offset, false)
	for station in station_plans:
		station.attached_track = source
		station.dock_offset = station_plans[station]
	_refresh_station_stops()


func _cancel_drawing() -> void:
	if _drawing != null:
		_drawing.queue_free()
		_drawing = null
	_drawing_index = -1
	_reset_draw_snaps()
	_repair_start = {}


func _start_drawing(index: int, pos: Vector2) -> void:
	# A stroke starting on a rail's middle (not at a free end) grows a branch.
	if _endpoint_at(pos).is_empty():
		var point := _point_on_track(pos)
		if not point.is_empty() and (point.track.closed or (point.offset > 30.0 and point.offset < point.track.length() - 30.0)):
			_start_branch(index, pos)
			if _drawing != null:
				_branching = true
				return
	_snap_start = _endpoint_at(pos)
	_snap_end = {}
	_hover_endpoint = {}
	_draw_travel = 0.0
	_last_draw_pointer = pos
	_drawing = Track.new()
	_drawing_index = index
	_track_layer.add_child(_drawing)
	_drawing.add_point(_snap_start.position if not _snap_start.is_empty() else pos)
	_sync_edit_holds()
	queue_redraw()
	_pop.play()


func _finish_drawing() -> void:
	_finish_deck_edit(_finish_track_stroke)


func _finish_track_stroke() -> void:
	var track := _drawing
	_drawing = null
	_drawing_index = -1

	var connecting := not _snap_start.is_empty() or not _snap_end.is_empty() or not _snap_mid.is_empty()
	var minimum := MIN_CONNECTION_LENGTH if connecting else MIN_TRACK_LENGTH
	if track.raw_length() < minimum or (connecting and _draw_travel < MIN_CONNECTION_LENGTH):
		track.fade_out()
		_reset_draw_snaps()
		return
	if _roads.rail_overlaps(track.points):
		track.fade_out()
		_reset_draw_snaps()
		_toolbar.show_play_notice_key("Koleje mohou silnici křížit, potřebují ale vlastní trasu.")
		return

	var supplied := track.points.duplicate()
	if not _snap_end.is_empty(): supplied[-1] = _snap_end.position
	if not _snap_mid.is_empty(): supplied[-1] = _snap_mid.position
	if _deck_crosses_pond(supplied, "rail"):
		track.fade_out()
		_reset_draw_snaps()
		_toolbar.show_play_notice_key(POND_BRIDGE_NOTICE)
		return
	if not _snap_mid.is_empty():
		_finish_drawing_to_track(track)
		_reset_draw_snaps()
		return
	if not _snap_end.is_empty():
		track.points[-1] = _snap_end.position
	track.finalize(not connecting)
	if _deck_crosses_pond(track.curve.get_baked_points(), "rail"):
		track.fade_out()
		_reset_draw_snaps()
		_toolbar.show_play_notice_key(POND_BRIDGE_NOTICE)
		return
	if connecting:
		_connect_tracks(track)
	else:
		_tracks.append(track)
		_refresh_station_stops()
		_push_history({"kind": "draw", "track": track})
	_reset_draw_snaps()
	_toolbar.set_can_undo(true)


## A plain stroke may end on another path's middle; it then joins it through a new switch.
func _can_join_mid(point: Dictionary) -> bool:
	if point.is_empty(): return false
	if not _snap_start.is_empty() and point.track == _snap_start.track: return false
	if not point.track.closed and (point.offset < 30.0 or point.offset > point.track.length() - 30.0): return false
	for junction in _switches:
		if junction.active and junction.position.distance_to(point.position) < 48.0: return false
	return true


func _finish_drawing_to_track(track: Track) -> void:
	var mid := _snap_mid
	track.points[-1] = mid.position
	track.finalize(false)
	var result: Track = track
	if not _snap_start.is_empty():
		var depth := _history.size()
		_connect_tracks(track)
		if _history.size() == depth: return
		# One state step covers the join and the switch, so a single ZpÄ›t removes both.
		_history.pop_back()
		result = _snap_start.track
	else:
		_tracks.append(track)
	# Shape the arrival only now: joining recomposes the whole curve.
	var points := result.curve.get_baked_points()
	var tangents := _branch_tangents(points, {}, mid)
	var curve := Curve2D.new()
	curve.bake_interval = 4.0
	for point in Track.blend_ends(points, Vector2.ZERO, tangents[1], _arrival_reach(points, tangents[1])): curve.add_point(point)
	result.use_curve(curve, false)
	_create_junction(mid, result, result.length(), -1.0)
	_refresh_station_stops()
	_commit_object_action(ObstacleEdit.CLEARANCE)
	_toolbar.set_can_undo(not _history.is_empty())


## Sharper arrivals ease in over a longer stretch.
func _arrival_reach(path: PackedVector2Array, arrival: Vector2) -> float:
	var coming := (path[-1] - _path_point(path, 50.0, true)).normalized()
	return BRANCH_BLEND * (1.0 + 0.7 * (1.0 - absf(arrival.dot(coming))))


func _endpoint_at(pos: Vector2, exclude: Dictionary = {}) -> Dictionary:
	var result: Dictionary = {}
	var nearest := _screen_radius(ENDPOINT_SNAP_RADIUS)
	for track in _tracks:
		if track.closed:
			continue
		for at_start in [true, false]:
			if not exclude.is_empty() and exclude.track == track and exclude.at_start == at_start:
				continue
			var point := track.curve.sample_baked(0.0 if at_start else track.length())
			var distance := point.distance_to(pos)
			if distance < nearest:
				result = {"track": track, "at_start": at_start, "position": point}
				nearest = distance
	return result


func _move_drawing(pos: Vector2) -> void:
	_draw_travel += _last_draw_pointer.distance_to(pos)
	_last_draw_pointer = pos
	_drawing.add_point_if_far(pos, _screen_radius(MIN_POINT_DIST))
	_snap_end = _endpoint_at(pos, _snap_start)
	_snap_mid = {}
	if _snap_end.is_empty():
		var mid := _point_on_track(pos)
		if _can_join_mid(mid):
			var path := _drawing.points.duplicate()
			path.append(mid.position)
			var eased := _eased_anchor(path, mid, true)
			_snap_mid = eased if _can_join_mid(eased) else mid
	_drawing.has_preview_end = not _snap_end.is_empty()
	if _drawing.has_preview_end:
		_drawing.preview_end = _snap_end.position
	_drawing.shaped = PackedVector2Array()
	if not _snap_mid.is_empty():
		# Preview the eased arrival alongside the rail the new switch will join.
		var preview := _drawing.points.duplicate()
		preview.append(_snap_mid.position)
		var tangents := _branch_tangents(preview, {}, _snap_mid)
		_drawing.shaped = Track.blend_ends(preview, Vector2.ZERO, tangents[1], _arrival_reach(preview, tangents[1]))
	_drawing.queue_redraw()
	_sync_edit_holds()
	queue_redraw()


func _sync_edit_holds() -> void:
	for train in _trains:
		var affected: bool = (not _snap_start.is_empty() and train.track == _snap_start.track) or (not _snap_end.is_empty() and train.track == _snap_end.track) or (not _snap_mid.is_empty() and train.track == _snap_mid.track)
		if affected and not train in _edit_trains:
			train.hold_for_edit(true)
			_edit_trains.append(train)
		elif not affected and train in _edit_trains:
			train.hold_for_edit(false)
			_edit_trains.erase(train)


func _reset_draw_snaps() -> void:
	for train in _edit_trains:
		if is_instance_valid(train):
			train.hold_for_edit(false)
	_edit_trains.clear()
	_branching = false
	_snap_start = {}
	_snap_end = {}
	_snap_mid = {}
	_hover_endpoint = {}
	_draw_travel = 0.0
	queue_redraw()


func _connect_tracks(stroke: Track) -> void:
	var parts: Array = []
	var sources: Array[Track] = []
	if not _snap_start.is_empty():
		sources.append(_snap_start.track)
		parts.append({"track": _snap_start.track, "reverse": _snap_start.at_start})
	parts.append({"track": stroke, "reverse": false, "source": false})
	var closed := false
	if not _snap_end.is_empty():
		if _snap_end.track in sources:
			closed = true
		else:
			sources.append(_snap_end.track)
			parts.append({"track": _snap_end.track, "reverse": not _snap_end.at_start})
	var base: Track = sources[0]
	var snapshots: Array = []
	for source in sources:
		snapshots.append({"track": source, "curve": source.curve, "closed": source.closed, "sources": source.sources.duplicate()})
	var joined := Connections.compose(parts, closed)
	if joined.is_empty():
		stroke.fade_out()
		return
	var before_trains: Dictionary = {}
	var plans: Array = []
	for train in _trains:
		if train.track in sources:
			before_trains[train] = train.track
			var mapped := Connections.forward(joined.maps, train.track, train._head, joined.curve)
			plans.append({"train": train, "offset": mapped.offset, "reverse": mapped.reverse})
	var station_sources: Dictionary = {}
	var station_offsets: Dictionary = {}
	for station in _all_stations():
		if station.attached_track in sources:
			station_sources[station] = station.attached_track
			station_offsets[station] = Connections.forward(joined.maps, station.attached_track, station.dock_offset, joined.curve).offset
	_push_history({"kind": "join", "base": base, "order": _tracks.duplicate(), "snapshots": snapshots,
		"maps": joined.maps, "train_sources": before_trains, "station_sources": station_sources,
		"switches": _switches.map(func(junction): return {"node": junction, "ports": junction.ports.duplicate(true)})})
	base.use_curve(joined.curve, closed)
	for source in sources:
		if source != base and source not in base.sources: base.sources.append(source)
		for ancestor in source.sources.duplicate():
			if ancestor != base and ancestor not in base.sources: base.sources.append(ancestor)
	for source in sources:
		if source != base:
			_tracks.erase(source)
			source.visible = false  # zĹŻstĂˇvĂˇ ve stromu kvĹŻli pĹ™esnĂ©mu vrĂˇcenĂ­ historie
	for plan in plans:
		plan.train.rebind_track(base, plan.offset, plan.reverse)
	for station in station_sources:
		station.attached_track = base
		station.dock_offset = station_offsets[station]
	_refresh_station_stops()
	stroke.queue_free()


func _undo_connection(frame: Dictionary) -> void:
	var base: Track = frame.base
	var result := base.curve
	var plans: Array = []
	for train in _trains:
		if train.track == base:
			var mapped := Connections.backward(frame.maps, train._head, result, frame.train_sources.get(train, base))
			mapped["train"] = train
			plans.append(mapped)
	var station_plans: Dictionary = {}
	for station in _all_stations():
		if station.attached_track == base:
			station_plans[station] = Connections.backward(frame.maps, station.dock_offset, result, frame.station_sources.get(station))
	for snapshot in frame.snapshots:
		snapshot.track.use_curve(snapshot.curve, snapshot.closed)
		snapshot.track.sources = snapshot.sources.duplicate()
		snapshot.track.visible = true
	_tracks.assign(frame.order)
	for record in frame.switches:
		record.node.ports = record.ports.duplicate(true)
	for plan in plans:
		plan.train.rebind_track(plan.track, plan.offset, plan.reverse)
	for station in station_plans:
		station.attached_track = station_plans[station].track
		station.dock_offset = station_plans[station].offset
	_refresh_station_stops()


# --- Výběr nástroje a umístění vlaků ------------------------------------------

func _return_to_hand() -> void:
	_tool = Toolbar.Action.HAND
	_toolbar.set_tool(_tool)
	_toolbar.flash_hand()

func _select_tool(tool: int) -> void:
	_cancel_interaction()
	_follow = null
	_house_rotation.clear_selection()
	_tool = tool
	_hover_endpoint = {}
	queue_redraw()
	_toolbar.set_tool(tool)
	queue_redraw()


func _begin_train_drag() -> void:
	_dragged_train = _pressed_train
	_pressed_train = null
	if record_object_history: _action_before = _capture_history_state()
	_train_drag_before = _dragged_train.capture_motion()
	_train_drag_offset = _dragged_train.cars[0].global_position - _screen_to_world(_press_origin)
	_train_drag_processing = _dragged_train.is_processing()
	_train_drag_z = _dragged_train.z_index
	_train_drag_poses = _dragged_train.cars.map(func(car): return car.global_transform)
	_dragged_train.set_process(false)
	_dragged_train.z_index = 20
	_dragged_train.set_stopped(true)
	_hold_done = true


func _update_train_drag(point: Vector2) -> void:
	_placement_point = point
	_placement_refresh = 0.0
	_train_drag_plan = preload("res://scripts/train_transfer.gd").plan(self, _dragged_train, point + _train_drag_offset, _train_drag_before, _train_drag_poses)
	_train_drag_valid = _train_drag_plan.valid
	for i in _dragged_train.cars.size():
		var car: Node2D = _dragged_train.cars[i]
		car.global_position = _train_drag_plan.poses[i].position
		car.global_rotation = _train_drag_plan.poses[i].rotation
	_dragged_train.modulate = Color(1, 1, 1, 0.85) if _train_drag_valid else Color(1, 0.65, 0.55, 0.7)
	_dragged_train._wait_indicator.queue_redraw()
	if _toolbar.remove_contains(get_canvas_transform() * point): _placement_preview.clear(true)
	else: _placement_preview.present("train", _train_drag_plan, _dragged_train.color)


func _finish_train_drag() -> void:
	if not _train_drag_valid:
		_cancel_interaction()
		return
	var train := _dragged_train
	train.modulate = Color.WHITE
	train.z_index = _train_drag_z
	train.restore_motion(_train_drag_plan.motion, true)
	train.set_process(_train_drag_processing)
	_refresh_station_stops()
	# A gentle release near the platform seats the whole formation at its stop.
	for station in [_train_drag_plan.station] if _train_drag_plan.station != null else []:
		var offset: float = station.stop_offset_for(train)
		if offset < 0: continue
		var distance := absf(offset - train._head)
		if train.track.closed: distance = minf(distance, train._length - distance)
		if distance <= _screen_radius(18.0):
			var direction := train._dir
			train.park_at(offset)
			train._dir = direction
			train._last_station = offset
			train._arrive_at_station()
			break
	var after := train.capture_motion()
	if record_object_history and (_train_drag_before.track != after.track or not is_equal_approx(_train_drag_before.head, after.head) or _train_drag_before.facing != after.facing or _train_drag_before.choices != after.choices):
		_push_history({"kind": "train_move", "train": train, "before": _train_drag_before, "after": after})
	_dragged_train = null
	_train_drag_before = {}
	_train_drag_poses.clear()
	_train_drag_plan.clear()
	_clack.play()


func _train_placement(point: Vector2, keep_node := false) -> Dictionary:
	var plan := {"valid": false, "reason": "missing", "poses": [{"position": point, "loco": true}], "blockers": []}
	var nearest: Track
	var offset := 0.0
	var best := _screen_radius(TRAIN_SNAP_RADIUS)
	for track in _tracks:
		var candidate := track.curve.get_closest_offset(track.to_local(point))
		var at := track.to_global(track.curve.sample_baked(candidate))
		if at.distance_to(point) <= best:
			nearest = track
			offset = candidate
			best = at.distance_to(point)
	if nearest == null: return plan
	var occupied: Array[Dictionary] = []
	for existing in _trains: occupied.append(_train_occupancy(existing))
	var train := Train.new()
	train.network = _network
	train.setup(nearest, TRAIN_COLORS[_color_i % TRAIN_COLORS.size()])
	train.park_at(offset)
	plan.poses = train.cars.map(func(car): return {"position": car.global_position, "rotation": car.global_rotation, "loco": car.is_loco})
	plan.reason = ""
	if _trains.size() >= MAX_TRAINS: plan.reason = "limit_world"
	elif occupied.filter(func(spans): return spans.has(nearest)).size() >= MAX_TRAINS_PER_TRACK: plan.reason = "limit_track"
	elif not _train_space_available(train, occupied): plan.reason = "occupied"
	plan.valid = plan.reason.is_empty()
	if not plan.valid:
		for existing in _trains:
			for car in existing.cars:
				if train.cars.any(func(part): return part.global_position.distance_to(car.global_position) < Train.CAR_SPACING): plan.blockers.append(car.global_position)
		for wagon in _loose_wagons:
			if train.cars.any(func(part): return part.global_position.distance_to(wagon.global_position) < Train.CAR_SPACING): plan.blockers.append(wagon.global_position)
	if keep_node and plan.valid: plan["train"] = train
	else:
		# These members are adopted by _ready only for a real train.
		train._wait_indicator.free()
		train._horn.free()
		train.free()
	return plan


func _car_placement(point: Vector2) -> Dictionary:
	var prototype: Node2D
	var kind: String = Toolbar.ROAD_VEHICLES.get(_tool, "car")
	if kind in RoadKind.LONG:
		prototype = RoadCar.new()
		prototype.kind = kind
		prototype.position = point
	var at: Dictionary = _traffic.place(point, _screen_radius(48), prototype)
	if prototype != null: prototype.free()
	var near: Dictionary = _traffic.nearest(point, _screen_radius(48))
	var reason := "" if not at.is_empty() else ("missing" if near.is_empty() else "occupied")
	if _cars.size() >= RoadTraffic.MAX_CARS: reason = "limit_world"
	return {"valid": reason.is_empty(), "reason": reason, "destination": at, "poses": [{"position": near.get("position", point), "rotation": near.get("rotation", 0.0)}], "blockers": _cars.filter(func(car): return car.position.distance_to(point) < 65).map(func(car): return car.position)}


func _update_placement_preview(point: Vector2) -> void:
	_placement_point = point
	_placement_refresh = 0.0
	if _tool == Toolbar.Action.TRAIN:
		_placement_preview.present("train", _train_placement(point), TRAIN_COLORS[_color_i % TRAIN_COLORS.size()])
	elif _tool in Toolbar.ROAD_VEHICLES:
		_placement_preview.present(Toolbar.ROAD_VEHICLES.get(_tool, "car"), _car_placement(point), TRAIN_COLORS[_cars.size() % TRAIN_COLORS.size()])
	elif _tool == Toolbar.Action.BOAT:
		_placement_preview.present("boat", _boat_placement(point), Color.WHITE)
	elif _tool == Toolbar.Action.POND:
		_placement_preview.present("pond", _pond_placement(point), Color.WHITE)
	elif Toolbar.CHARACTER_ACTIONS.has(_tool):
		var color: Color = TRAIN_COLORS[_cargo.filter(func(item): return item.is_person).size() % TRAIN_COLORS.size()]
		_placement_preview.present("person", _person_placement(point), color, Toolbar.CHARACTER_ACTIONS[_tool])


func _place_train(world_pos: Vector2) -> void:
	var plan := _train_placement(world_pos, true)
	if not plan.valid:
		_update_placement_preview(world_pos)
		_placement_preview.reject()
		var messages := {"missing": "Polož vláček na koleje.", "limit_world": "Ve světě může být nejvýše 5 vláčků.", "limit_track": "Na jednu kolej lze přidat nejvýše 3 vlaky.", "occupied": "Tady není místo pro celou soupravu."}
		_toolbar.show_play_notice_key(str(messages[plan.reason]))
		return
	var train: Train = plan.train
	_train_layer.add_child(train)
	_color_i += 1
	train.puff.connect(_smoke.add_puff)
	train.departed.connect(_on_train_departed)
	_trains.append(train)
	_refresh_station_stops()
	_toolbar.show_play_notice_key("")
	_bell.play()
	_return_to_hand()
	_commit_object_action()

func _train_occupancy(train: Train) -> Dictionary:
	# Include the couplers and any wagons still on the previous switch edge.
	var occupied: Dictionary = {}
	for i in range(ceili(train.car_span() / 12.0) + 1):
		var at: Dictionary = _network.walk(train.track, train._head, -minf(i * 12.0, train.car_span()) * train.facing, train._route_choices)
		if not occupied.has(at.track): occupied[at.track] = []
		occupied[at.track].append(at.offset)
	return occupied


func _train_space_available(train: Train, occupied: Array[Dictionary]) -> bool:
	var candidate := _train_occupancy(train)
	var obstacles := occupied.duplicate()
	for wagon in _loose_wagons:
		if wagon.loose_track != null:
			obstacles.append({wagon.loose_track: [wagon.loose_offset]})
	for other in obstacles:
		for track in candidate:
			if not other.has(track): continue
			for point in candidate[track]:
				for obstacle in other[track]:
					var distance := absf(point - obstacle)
					if track.closed: distance = minf(distance, track.length() - distance)
					if distance < Train.CAR_SPACING: return false
	return true


# --- Vracení, opravy a odbočky trati ------------------------------------------

func _undo_last_track() -> void:
	observatory_visit.abort()
	_end_free_drive_session()
	if _drawing != null or _erasing or _dragged_train != null or _painting or _streaming or _walking_draw or _road_drawing or _dragged_car != null or _pressed_car != null or _placing_car or _house_rotation.rotating:
		_cancel_interaction()
		return
	_cancel_interaction()
	if _history.is_empty():
		return
	_request_save()
	var frame: Dictionary = _history.pop_back()
	if record_object_history:
		frame["redo_state"] = _capture_history_state()
		_redo_stack.append(frame)
	if frame.kind == "train_move":
		frame.train.restore_motion(frame.before, true)
		_refresh_station_stops()
		_update_history_buttons()
		return
	if frame.kind == "state":
		_apply_history_state(frame, frame.before, bool(frame.get("restore_sky_clock", false)))
		_update_history_buttons()
		return
	_restore_free_drive_parking(frame.get("parked_before", {}))
	invalidate_free_drive_obstacles()
	if frame.kind == "landscape":
		_landscape.cells = frame.before.duplicate()
		_landscape.queue_redraw()
		_update_history_buttons()
		return
	if frame.kind == "erase":
		_undo_erasing(frame)
		_update_history_buttons()
		return
	if frame.kind == "join":
		_undo_connection(frame)
		_update_history_buttons()
		return
	var track: Track = frame.track
	_tracks.erase(track)
	for train in _trains.duplicate():
		if train.track == track:
			_unload_train(train)
			_trains.erase(train)
			_retire_history_node(train)
	for station in _all_stations():
		if station.attached_track == track:
			station.attached_track = null
	_refresh_station_stops()
	_retire_history_node(track)
	_update_history_buttons()


func _retire_history_node(node: Node2D) -> void:
	if record_object_history:
		node.hide()
		if node is Train:
			node.set_process(false)
	else:
		node.queue_free()


func _point_on_track(pos: Vector2, only: Track = null) -> Dictionary:
	var result: Dictionary = {}
	var best := _screen_radius(40.0)
	for track in _tracks:
		if only != null and track != only:
			continue
		var offset := track.curve.get_closest_offset(pos)
		var point := track.curve.sample_baked(offset)
		if point.distance_to(pos) < best:
			best = point.distance_to(pos)
			result = {"track": track, "offset": offset, "position": point}
	return result


func _start_repair(index: int, pos: Vector2) -> void:
	_repair_start = _point_on_track(pos)
	if _repair_start.is_empty():
		return
	_drawing = Track.new()
	_track_layer.add_child(_drawing)
	_drawing.modulate = Color(0.7, 0.5, 0.9, 0.8)
	_drawing.add_point(_repair_start.position)
	_drawing_index = index
	for train in _trains:
		if train.track == _repair_start.track:
			train.hold_for_edit(true)
			_edit_trains.append(train)


func _move_repair(pos: Vector2) -> void:
	_drawing.add_point_if_far(pos, _screen_radius(MIN_POINT_DIST))
	_snap_end = _point_on_track(pos, _repair_start.track)
	_drawing.has_preview_end = not _snap_end.is_empty()
	if _drawing.has_preview_end:
		_drawing.preview_end = _snap_end.position
		var low: float = minf(_repair_start.offset, _snap_end.offset)
		var high: float = maxf(_repair_start.offset, _snap_end.offset)
		if _repair_start.track.closed and high - low > _repair_start.track.length() * 0.5:
			var old_low := low
			low = high
			high = old_low + _repair_start.track.length()
		var blocked := false
		for train in _trains:
			if train.track == _repair_start.track and Erasing.is_protected({"low": low, "high": high}, train, train.track.closed):
				blocked = true
		_drawing.modulate = Color(1.0, 0.7, 0.2, 0.8) if blocked else Color(0.7, 0.5, 0.9, 0.8)
	_drawing.queue_redraw()
	queue_redraw()


func _finish_repair() -> void:
	if _repair_start.is_empty() or _snap_end.is_empty() or absf(_repair_start.offset - _snap_end.offset) < 24.0 or _drawing.raw_length() < 24.0:
		_cancel_drawing()
		return
	var source: Track = _repair_start.track
	_drawing.points[-1] = _snap_end.position
	_drawing.finalize(false)
	var result := Repair.compose(source.curve, _drawing.curve, _repair_start.offset, _snap_end.offset, source.closed)
	if _roads.rail_overlaps(result.curve.get_baked_points()):
		_cancel_drawing()
		return
	if _deck_crosses_pond(_drawing.points, "rail"):
		_cancel_drawing()
		_toolbar.show_play_notice_key(POND_BRIDGE_NOTICE)
		return
	# A reshaped track over water may not bring a bridge ramp under its own
	# station or engine shed.
	var on_ramp_before := _curve_ramp_blocks(source, source.curve)
	if _curve_ramp_blocks(source, result.curve).any(func(item): return not on_ramp_before.has(item)):
		_cancel_drawing()
		_toolbar.show_play_notice_key(WATER_RAMP_NOTICE)
		return
	for train in _trains:
		if not _switches.is_empty() and _network.protected_span(source, result, train):
			_cancel_drawing()
			return
		if train.track == source and Erasing.is_protected(result, train, source.closed):
			_cancel_drawing()
			return
	var train_points: Dictionary = {}
	for train in _trains:
		if train.track == source:
			train_points[train] = train.cars[0].position
	source.use_curve(result.curve, source.closed)
	for train in train_points:
		train.rebind_track(source, source.curve.get_closest_offset(train_points[train]), false)
	for station in _all_stations():
		if station.attached_track == source:
			station.dock_offset = source.curve.get_closest_offset(station.position)
			if source.curve.sample_baked(station.dock_offset).distance_to(station.position) > Station.DOCK_RADIUS:
				station.attached_track = null
	_refresh_station_stops()
	_commit_object_action(ObstacleEdit.CLEARANCE)
	_cancel_drawing()


func _start_branch(index: int, pos: Vector2) -> void:
	var point := _point_on_track(pos)
	if point.is_empty(): return
	for junction in _switches:
		if junction.active and junction.position.distance_to(point.position) < 40: return
	_repair_start = point
	_drawing = Track.new()
	_track_layer.add_child(_drawing)
	_drawing.add_point(point.position)
	_drawing_index = index
	for train in _trains:
		if train.track == point.track:
			train.hold_for_edit(true)
			_edit_trains.append(train)


func _move_branch(pos: Vector2) -> void:
	_drawing.add_point_if_far(pos, _screen_radius(MIN_POINT_DIST))
	_snap_end = _point_on_track(pos)
	_drawing.has_preview_end = not _snap_end.is_empty()
	if _drawing.has_preview_end: _drawing.preview_end = _snap_end.position
	var preview := _drawing.points.duplicate()
	if not _snap_end.is_empty(): preview.append(_snap_end.position)
	var ends := _eased_branch_ends(preview)
	preview[0] = ends[0].position
	if not ends[1].is_empty(): preview[-1] = ends[1].position
	var tangents := _branch_tangents(preview, ends[0], ends[1])
	_drawing.shaped = Track.blend_ends(preview, tangents[0], tangents[1], BRANCH_BLEND)
	_drawing.queue_redraw()
	queue_redraw()


func _finish_branch() -> void:
	if _drawing.raw_length() < MIN_TRACK_LENGTH:
		_cancel_drawing()
		return
	if not _snap_end.is_empty():
		if _snap_end.position.distance_to(_repair_start.position) < 48:
			_cancel_drawing()
			return
		_drawing.points[-1] = _snap_end.position
	for junction in _switches:
		if junction.active and not _snap_end.is_empty() and junction.position.distance_to(_snap_end.position) < 40:
			_cancel_drawing()
			return
	var ends := _eased_branch_ends(_drawing.points)
	_repair_start = ends[0]
	_snap_end = ends[1]
	_drawing.points[0] = _repair_start.position
	if not _snap_end.is_empty(): _drawing.points[-1] = _snap_end.position
	_drawing.finalize(false)
	# The branch leaves (and joins) the rail alongside it, then bends into the stroke.
	var tangents := _branch_tangents(_drawing.points, _repair_start, _snap_end)
	var shaped := Track.blend_ends(_drawing.points, tangents[0], tangents[1], BRANCH_BLEND)
	var curve := Curve2D.new()
	curve.bake_interval = 4.0
	for point in shaped: curve.add_point(point)
	if _roads.rail_overlaps(curve.get_baked_points()):
		_cancel_drawing()
		return
	if _deck_crosses_pond(shaped, "rail"):
		_cancel_drawing()
		_toolbar.show_play_notice_key(POND_BRIDGE_NOTICE)
		return
	_drawing.use_curve(curve, false)
	var branch: Track = _drawing
	branch.modulate = Color.WHITE
	_tracks.append(branch)
	for junction in _switches.duplicate():
		if not junction.active and (junction.position.distance_to(_repair_start.position) < 40 or (not _snap_end.is_empty() and junction.position.distance_to(_snap_end.position) < 40)):
			junction.hide()
			_switches.erase(junction)
	_create_junction(_repair_start, branch, 0.0, 1.0)
	if not _snap_end.is_empty(): _create_junction(_snap_end, branch, branch.length(), -1.0)
	_drawing = null
	for train in _edit_trains: train.set_stopped(true)
	_reset_draw_snaps()
	_repair_start = {}
	_refresh_station_stops()
	_commit_object_action(ObstacleEdit.CLEARANCE)


## Eased start/end junction points for a branch stroke (callers move the path ends).
func _eased_branch_ends(path: PackedVector2Array) -> Array:
	var start := _eased_anchor(path, _repair_start, false)
	var end := _eased_anchor(path, _snap_end, true) if not _snap_end.is_empty() else {}
	return [start, end]


## Start and arrival directions that make a branch run alongside the rails it meets.
func _branch_tangents(path: PackedVector2Array, start: Dictionary, end: Dictionary) -> Array:
	var result := [Vector2.ZERO, Vector2.ZERO]
	if path.size() < 2: return result
	var ends := [start, end]
	for i in 2:
		var point: Dictionary = ends[i]
		if point.is_empty(): continue
		var rail: Vector2 = point.track.curve.sample_baked_with_rotation(point.offset).x
		var anchor := path[0] if i == 0 else path[-1]
		var probe := _path_point(path, 50.0, i == 1)
		var away := probe - anchor
		# Start: leave towards the stroke. End: arrive coming from the stroke.
		var turn := 1.0 if rail.dot(away) >= 0 else -1.0
		result[i] = rail * turn if i == 0 else -rail * turn
	return result


## Slide a junction along its rail so a steep stroke can turn onto it in one
## smooth arc instead of an S-bend; a stroke already alongside stays put.
func _eased_anchor(path: PackedVector2Array, point: Dictionary, at_end: bool) -> Dictionary:
	if point.is_empty() or path.size() < 2: return point
	var track: Track = point.track
	var rail: Vector2 = track.curve.sample_baked_with_rotation(point.offset).x
	var anchor := path[-1] if at_end else path[0]
	var away := (_path_point(path, 80.0, at_end) - anchor).normalized()
	var along := rail.dot(away)
	var turn := 1.0 if along >= 0 else -1.0
	var shift := BRANCH_BLEND * 0.95 * (1.0 - absf(along))
	var length := track.length()
	var offset: float = point.offset - turn * shift
	if track.closed: offset = fposmod(offset, length)
	else: offset = clampf(offset, 30.0, length - 30.0)
	var eased := {"track": track, "offset": offset, "position": track.curve.sample_baked(offset)}
	for junction in _switches:
		if junction.active and junction.position.distance_to(eased.position) < 48.0: return point
	return eased


func _path_point(path: PackedVector2Array, distance: float, from_end: bool) -> Vector2:
	var walked := 0.0
	for step in range(1, path.size()):
		var a := path[path.size() - step] if from_end else path[step - 1]
		var b := path[path.size() - step - 1] if from_end else path[step]
		walked += a.distance_to(b)
		if walked >= distance: return b
	return path[0] if from_end else path[-1]


func _create_junction(point: Dictionary, branch: Track, offset: float, direction: float) -> void:
	var junction := Junction.new()
	junction.position = point.position
	junction.z_index = 12
	var directions: Array = [-1.0, 1.0]
	if point.offset < 0.1: directions = [1.0]
	elif point.offset > point.track.length() - 0.1: directions = [-1.0]
	# Port 0 is the stem: the side of the main rail the branch turns away from.
	var branch_tangent: Vector2 = branch.curve.sample_baked_with_rotation(offset).x * direction
	if directions.size() == 2 and branch_tangent.dot(point.track.curve.sample_baked_with_rotation(point.offset).x) < 0: directions = [1.0, -1.0]
	for out in directions:
		junction.ports.append({"track": point.track, "origin": point.track, "offset": point.offset, "direction": out,
			"tangent": point.track.curve.sample_baked_with_rotation(point.offset).x * out})
	junction.ports.append({"track": branch, "origin": branch, "offset": offset, "direction": direction,
		"tangent": branch.curve.sample_baked_with_rotation(offset).x * direction})
	add_child(junction)
	_switches.append(junction)


# --- Kresba pomůcek: mřížka a přichycení --------------------------------------

func _draw() -> void:
	if _toolbar != null and _toolbar.grid_mode > 0 and _toolbar.is_action_visible(Toolbar.Action.GRID_AID) and not _cinema:
		_draw_grid_aid()
	if _painting:
		draw_circle(_paint_last, Landscape.BRUSH_RADIUS, Color(1, 0.96, 0.8, 0.12))
		draw_arc(_paint_last, Landscape.BRUSH_RADIUS, 0, TAU, 48, Color(0.31, 0.48, 0.29, 0.6), _screen_radius(2), true)
	for endpoint in [_snap_start, _snap_end, _hover_endpoint, _repair_start]:
		if not endpoint.is_empty():
			draw_arc(endpoint.position, _screen_radius(28.0), 0.0, TAU, 32, Color("538565"), _screen_radius(3.0), true)


func _drawing_plain_track() -> bool:
	return _drawing != null and _tool == Toolbar.Action.TRACK


## The grid lines over the visible map; zoomed out, only every second one. With 45° diagonals, fainter diagonals through the nodes.
func _draw_grid_aid() -> void:
	var top_left := _screen_to_world(Vector2.ZERO)
	var bottom_right := _screen_to_world(get_viewport_rect().size)
	var spacing := BuildingAids.grid_visual_spacing(grid_step, _camera.zoom.x)
	var fade := clampf((_camera.zoom.x - MIN_ZOOM) / (1.0 - MIN_ZOOM), 0.0, 1.0)
	var color := Color(0.25, 0.36, 0.24, lerpf(0.08, 0.22, fade))
	var width := _screen_radius(1.0)
	var x := floorf(top_left.x / spacing) * spacing
	while x <= bottom_right.x:
		draw_line(Vector2(x, top_left.y), Vector2(x, bottom_right.y), color, width)
		x += spacing
	var y := floorf(top_left.y / spacing) * spacing
	while y <= bottom_right.y:
		draw_line(Vector2(top_left.x, y), Vector2(bottom_right.x, y), color, width)
		y += spacing
	if _toolbar.grid_mode != 2: return
	# The lines x - y = k * spacing and x + y = k * spacing run through the nodes, cut exactly to the visible rectangle.
	var faint := Color(color, color.a * 0.5)
	for k in range(ceili((top_left.x - bottom_right.y) / spacing), floori((bottom_right.x - top_left.y) / spacing) + 1):
		var c := k * spacing # x - y = c
		var x0 := maxf(top_left.x, top_left.y + c)
		var x1 := minf(bottom_right.x, bottom_right.y + c)
		if x0 < x1: draw_line(Vector2(x0, x0 - c), Vector2(x1, x1 - c), faint, width)
	for k in range(ceili((top_left.x + top_left.y) / spacing), floori((bottom_right.x + bottom_right.y) / spacing) + 1):
		var c := k * spacing # x + y = c
		var x0 := maxf(top_left.x, c - bottom_right.y)
		var x1 := minf(bottom_right.x, c - top_left.y)
		if x0 < x1: draw_line(Vector2(x0, c - x0), Vector2(x1, c - x1), faint, width)


func _draw_snap_hints() -> void:
	if _placing_signal and not _signal_preview.is_empty() and not _cinema:
		RailSignalArt.draw_preview(_snap_hints, _signal_preview, _season == "winter", world_state.lights_on)
	_transship_hint_active = false
	if not _aid_magnet_snap.is_empty() and _feature_preview != null and not _cinema:
		BuildingAids.draw_magnet_hint(_snap_hints, _aid_magnet_snap, _screen_radius(1.0))
	if not _cinema and is_instance_valid(_feature_preview) and _feature_preview.kind == "warehouse":
		var linked_st: Node2D = StationHelpers.find_linked_station(self, _feature_preview.global_position)
		if is_instance_valid(linked_st):
			_transship_hint_active = true
			WarehouseArt.draw_transship_preview(_snap_hints, _feature_preview.global_position, linked_st.global_position, _screen_radius(1.0), linked_st.helpers and linked_st.automatic_departure)
	if not _cinema and is_instance_valid(_station_preview):
		var linked_wh: Node2D = StationHelpers.find_linked_warehouse(self, _station_preview.global_position)
		if is_instance_valid(linked_wh):
			_transship_hint_active = true
			WarehouseArt.draw_transship_preview(_snap_hints, _station_preview.global_position, linked_wh.global_position, _screen_radius(1.0), _station_preview.helpers and _station_preview.automatic_departure)
	if not _drawing_plain_track(): return
	var marked: Array = []
	for snap in [_snap_start, _snap_end, _snap_mid, _repair_start if _branching else {}]:
		if snap.is_empty() or marked.any(func(other): return other.track == snap.track and absf(other.offset - snap.offset) < 1): continue
		marked.append(snap)
		ConnectionHint.draw(_snap_hints, snap.track.curve, snap.offset, _screen_radius(1), _evening, snap.track.transform)
	var ink := Color("538565")
	var pulse := 0.5 + 0.5 * sin(_hint_clock * 5.0)
	var view := _visible_world_rect()
	for end in _crossings.ends:
		if not view.has_point(end.position): continue
		if not _snap_start.is_empty() and end.track == _snap_start.track and end.at_start == _snap_start.at_start: continue
		var radius := _screen_radius(16.0 + 6.0 * pulse)
		_snap_hints.draw_circle(end.position, radius, Color(ink, 0.10 + 0.08 * pulse))
		_snap_hints.draw_arc(end.position, radius, 0.0, TAU, 32, Color(ink, 0.45 + 0.3 * pulse), _screen_radius(2.5), true)
	if not _snap_mid.is_empty():
		# Joining a rail's middle: a solid ring with a small fork tells a switch will appear.
		var center: Vector2 = _snap_mid.position
		var radius := _screen_radius(26.0)
		_snap_hints.draw_circle(center, radius, Color(1, 0.92, 0.6, 0.35))
		_snap_hints.draw_arc(center, radius, 0.0, TAU, 32, Color("c48a32"), _screen_radius(3.0), true)
		var rail: Vector2 = _snap_mid.track.curve.sample_baked_with_rotation(_snap_mid.offset).x
		var step := _screen_radius(10.0)
		_snap_hints.draw_line(center - rail * step, center + rail * step, Color("c48a32"), _screen_radius(3.0), true)
		_snap_hints.draw_line(center, center + (_drawing.points[maxi(0, _drawing.points.size() - 4)] - center).normalized() * step, Color("c48a32"), _screen_radius(3.0), true)


# --- Příkazy pro jiná zobrazení -----------------------------------------------

## Commands for alternate presentations; simulation remains the only writer.
func vehicle_drive_action(vehicle_id: int) -> String:
	if _active_index != -1: return ""
	for train in world_state.trains:
		if train.cars.is_empty() or train.cars[0].get_instance_id() != vehicle_id: continue
		if train.editing: return ""
		return "depart" if train.stopped else "stop"
	for car in world_state.road_cars:
		if car.get_instance_id() != vehicle_id: continue
		# A vehicle parked off-road (left in the meadow by Free Drive,
		# or restored there from a save) can be sent back to the nearest free
		# lane with the same Play tap. No transient state is consulted, so
		# this also works right after a reload.
		if car.road < 0:
			if car.free_drive or car.kind not in RoadKind.ALL or car.parked_lot != null: return ""
			return "depart"
		return "depart" if car.stopped or car.dwell_remaining > 0 else "stop"
	for boat in world_state.boats:
		if not is_instance_valid(boat) or boat.get_instance_id() != vehicle_id: continue
		# Only a sailing boat of its own lake, in the warm season, can be started or anchored.
		if not boat.autonomous or not boat.on_water or boat.frozen or boat.held: return ""
		return "depart" if boat.mode == Boat.MODE_WAIT else "stop"
	return ""


## Whether the child is driving a car directly right now (Free Drive, Stage 1).
func is_free_drive_active() -> bool:
	return _free_drive != null and _free_drive.active


func free_drive_car() -> Node2D:
	if _free_drive == null or not _free_drive.active: return null
	var driven = _free_drive.car
	return driven if is_instance_valid(driven) else null


## Starts Free Drive for a road vehicle: the same node detaches from AI
## traffic (never duplicated, never removed from `road_cars`), the chase
## camera takes over (the pre-drive choice is remembered for the handback),
## and there is no idle timeout. A previously driven car hands back first.
func request_free_drive_start(vehicle_id: int) -> bool:
	if simulation_paused or _active_index != -1: return false
	var car: Node2D = null
	for candidate in world_state.road_cars:
		if candidate.get_instance_id() == vehicle_id:
			car = candidate
			break
	if car == null or car.kind not in RoadKind.ALL: return false
	if _free_drive.active:
		if _free_drive.car == car: return true
		request_free_drive_stop(false)
	_free_chase_before = chase_camera
	if not _free_drive.start(car): return false
	set_chase_camera(true)
	_request_save()
	if view_mode != null: view_mode.notify_free_drive_changed()
	return true


func request_free_drive_toggle(vehicle_id: int) -> bool:
	if is_free_drive_active():
		var driven := free_drive_car()
		if driven != null and driven.get_instance_id() == vehicle_id:
			return request_free_drive_stop(false)
	return request_free_drive_start(vehicle_id)


## Ends Free Drive and hands the car back: a nearby free lane resumes AI
## driving, a car far out in the meadow stays parked exactly where the child
## left it. `return_to_road` widens the lane search. Never pushes history.
func request_free_drive_stop(return_to_road := false) -> bool:
	if _free_drive == null or not _free_drive.active: return false
	var driven = _free_drive.car
	_lifts.stop()
	var ok := _free_drive.stop(return_to_road)
	if _free_drive_audio != null: _free_drive_audio.silence()
	_under_wash = false
	_wash_cab = false
	_car_wash.end_drive()
	set_chase_camera(_free_chase_before)
	if view_mode != null and is_instance_valid(view_mode): view_mode.notify_free_drive_changed()
	if is_instance_valid(driven): _request_save()
	return ok


func _draw_bay_glow() -> void:
	var bay := world_state.read_service_bay()
	if bay != null: ServiceBayArt.draw(_bay_glow, bay.transform, bay.ready)
	var circle := world_state.lift_circle
	if circle != null: LiftArt.draw(_bay_glow, circle.position, circle.goal)


func request_bus_doors() -> bool:
	if simulation_paused or _active_index != -1 or not _free_drive.toggle_doors(): return false
	_request_save()
	return true


## The same for the crates of a truck standing (or creeping) at a warehouse ramp.
func request_truck_cargo() -> bool:
	if simulation_paused or _active_index != -1 or not is_free_drive_active() or not _free_drive.trigger_truck_cargo(): return false
	_request_save()
	return true


## A tap on the passenger's portrait: it gets out at the nearest safe place, or stays
## seated and answers softly when there is none.
func request_passenger_out() -> bool:
	if simulation_paused or _active_index != -1: return false
	if _lifts.let_out(): return true
	if is_instance_valid(_lifts.passenger): _lifts.passenger.react(true)
	return false


## Puts a meadow-parked vehicle back on the nearest free road lane.
func return_car_to_road(vehicle_id: int) -> bool:
	if simulation_paused or _free_drive == null: return false
	for car in world_state.road_cars:
		if car.get_instance_id() != vehicle_id or car.kind not in RoadKind.ALL: continue
		var ok := _free_drive.try_return_to_road(car)
		if ok:
			_request_save()
			if view_mode != null and is_instance_valid(view_mode): view_mode.notify_free_drive_changed()
		return ok
	return false


## History capture that ends a Free Drive session first: a `before` state
## taken while the toy car is still detached would restore that detached
## pose on Undo even though the handback rejoined a lane, and an `after`
## state taken mid-drive would bake the transient into Redo. Ending first
## keeps both sides of every frame clean (and pushes no extra step).
func _capture_history_state() -> Dictionary:
	_end_free_drive_session()
	return HistoryState.capture(self)


func _feature_obstacle_edit(kind: String, creates_water: bool) -> ObstacleEdit:
	# Both open or close the rail corridor.
	if kind == "tunnel" or kind == "crossing": return ObstacleEdit.CLEARANCE
	# A rail bridge changes heights and piers, with its own water or without.
	if kind == "bridge": return ObstacleEdit.GEOMETRY
	if kind in ["cottage", "townhouse", "farm", "depot", "parking", "fuel", "bus_terminal",
			"bus_stop", "warehouse", "playground", "garden", "observatory", "lamp", "snowman", "rocks"]:
		return ObstacleEdit.GEOMETRY
	return ObstacleEdit.NONE


func invalidate_free_drive_obstacles() -> void:
	if _free_drive != null: _free_drive.invalidate_obstacles()
	_drive_tracks.recheck()
	_drive_piles.recheck()


func _apply_free_drive_edit(change: ObstacleEdit, previous = null) -> void:
	if change == ObstacleEdit.NONE: return
	invalidate_free_drive_obstacles()
	recover_free_drive_parking(previous, change == ObstacleEdit.CLEARANCE)


## Confirmed geometry wins over meadow parking. For full history frames the
## caller captures the resulting poses in its usual "after" state. Track and
## landscape frames can also retain the previous poses of just the cars whose
## place or carrying deck changed.
func recover_free_drive_parking(previous = null, clearance_only := false) -> void:
	if _free_drive == null: return
	for car in _cars:
		if car.kind not in RoadKind.ALL or car.road >= 0 or car.parked_lot != null or not car.stopped: continue
		if clearance_only and car.support_road < 0 and world_state.road_bridges.is_empty() \
				and not _forest_near_parking(car.position) and not _rail_near_parking(car.position): continue
		var before: Dictionary = car.capture_motion()
		_free_drive.ensure_obstacles(true)
		_free_drive.settle_parked(car)
		if _free_drive.car_overlaps(car): _free_drive.recover_car(car)
		if previous != null and car.capture_motion() != before: previous[car] = before


## The grove can move a landmark up to 31 map units away from its site.
## Allow that plus the capsule and trunk radii when checking nearby forest.
func _forest_near_parking(position: Vector2) -> bool:
	var reach := Vector2.ONE * 56.0
	var low := Vector2i(((position - reach) / Landscape.CELL).floor())
	var high := Vector2i(((position + reach) / Landscape.CELL).floor())
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			if _landscape.cells.get(Vector2i(x, y), "") == "forest": return true
	return false


## A new or moved rail within reach of the parked car's body.
func _rail_near_parking(position: Vector2) -> bool:
	for track in _tracks:
		var local: Vector2 = track.to_local(position)
		if track.curve.get_closest_point(local).distance_squared_to(local) < 48.0 * 48.0: return true
	return false


func _restore_free_drive_parking(poses: Dictionary) -> void:
	for car in poses:
		if not is_instance_valid(car) or car not in _cars: continue
		_traffic.forget_car(car)
		car.restore_motion(poses[car])
		if car.road >= 0: _traffic.bind_car(car)
		else: car.edge = -1
		car.align_seats()


## Clean session end before a world edit, Undo/Redo, load or reset: the car
## hands back (or stays parked in the meadow) without an extra history step.
func _end_free_drive_session() -> void:
	if _free_drive != null and _free_drive.active:
		request_free_drive_stop(false)


func request_vehicle_drive(vehicle_id: int, action: String) -> bool:
	if simulation_paused or action not in ["depart", "stop"] or vehicle_drive_action(vehicle_id).is_empty(): return false
	for train in world_state.trains:
		if not train.cars.is_empty() and train.cars[0].get_instance_id() == vehicle_id:
			return request_train_action(train.get_instance_id(), action)
	for boat in world_state.boats:
		if is_instance_valid(boat) and boat.get_instance_id() == vehicle_id: return request_boat_drive(boat, action)
	return request_road_vehicle_action(vehicle_id, action)


## The same switch as a tap on the boat: waiting becomes sailing ("depart"), sailing
## anchors again ("stop").
func request_boat_drive(boat: Node2D, action: String) -> bool:
	if (action == "depart") != (boat.mode == Boat.MODE_WAIT): return false
	if not boat.toggle_mode():
		_toolbar.show_play_notice_key("Na tomto jezeře už pluje jiná loďka.")
		return false
	_pop.play()
	_commit_object_action()
	return true


## A tap in the 3D view on a standing figure or a playground swing: the figure
## hops, a swing (or the child sitting on it) is pushed off.
func request_play_tap(kind: String, id: int, extra := 0) -> bool:
	if _active_index != -1 or simulation_paused: return false
	if kind == "signal":
		return request_rail_signal_toggle(id)
	if kind == "swing":
		for feature in _features:
			if feature.kind == "playground" and feature.get_instance_id() == id: return _push_swing(feature)
		return false
	if kind == "carrot":
		for feature in _features:
			if feature.kind != "garden" or feature.get_instance_id() != id: continue
			var slot: String = feature.Art.HARVEST_SLOTS[clampi(extra, 0, feature.Art.HARVEST_SLOTS.size() - 1)]
			return _harvest_garden(feature,feature.harvest_point(slot))
		return false
	for item in _cargo:
		if item.get_instance_id() != id: continue
		var parent = item.get_parent()
		if item.play_slot == "swing" and "kind" in parent and parent.kind == "playground": return _push_swing(parent)
		return item.hop(true)
	return false


## Places of the playgrounds, gardens, houses and sailing piers a figure can be
## sent to from the 3D view: [{feature, slot, point (map), height (3D units), free}];
## `item` does not block its own place. Only piers where a boat really sails get a
## ring, and never the pier the figure already stands on.
func play_spots(item, piers = null) -> Array:
	var result: Array = []
	for feature in _features:
		if not is_instance_valid(feature) or feature.preview: continue
		if feature.kind not in ["playground", "garden"]: continue
		for slot in feature.Art.SLOTS:
			var pose: Vector3 = feature.slot_pose(slot) if feature.has_method("slot_pose") else feature.Art.slot_pose(slot)
			var free := true
			for other in feature.get_children():
				if other != item and "play_slot" in other and other.visible and other.play_slot == slot: free = false
			result.append({"feature": feature.get_instance_id(), "slot": slot, "point": feature.to_global(feature.Art.project(pose)), "approach": BuildingAids.entrance_start(feature), "height": pose.z * 0.02, "free": free})
	# The doors: the figure's own house first, then the other free houses, so
	# that a figure without a home (an older world) still has a way back.
	var own := item.home as RailFeature
	if own != null and is_instance_valid(own) and _features.has(own) and own.resident() == null:
		result.append({"feature": own.get_instance_id(), "slot": "door", "point": own.door_global(), "height": 0.0, "free": true, "own": true})
	for feature in _features:
		if not feature.is_house() or feature == own or feature.resident() != null: continue
		result.append({"feature": feature.get_instance_id(), "slot": "door", "point": feature.door_global(), "height": 0.0, "free": true, "own": false})
	# The sailing piers: the ring lies on the planks by the dry entry.
	var sailing: Array = piers if piers != null else sailing_piers()
	for feature in sailing:
		if not is_instance_valid(feature) or feature.preview or feature not in _features: continue
		if feature == item.get_parent(): continue
		var waiting: Vector2 = feature.free_waiting_spot(item)
		if waiting == Vector2.INF: continue
		result.append({"feature": feature.get_instance_id(), "slot": "pier_entry", "point": waiting, "approach": feature.entry_point(), "height": 0.158, "free": true})
	return result


## The places of the observatories a figure may be sent to: the free spots and the doors
## with room (see `tower_gazing.gd`).
func observatory_goals(item) -> Array:
	return _walks.gazing.goals(item) if _walks != null else []


## A figure standing in a slide exit steps aside (Playground asks here
## instead of reaching into the walks node).
func step_figure_aside(item) -> bool:
	return _walks != null and _walks.step_aside(item)


## A figure picked in the 3D view goes to a free swing, slide, bench, bed or pier
## deck; it starts exactly as when carried there in the map. A walk arriving by
## itself takes its place the same way, but not `by_child`.
func request_figure_move(figure_id: int, feature_id: int, slot: String, by_child := false) -> bool:
	if _active_index != -1 or simulation_paused or _dragged_cargo != null: return false
	var item = null
	for candidate in _cargo:
		if candidate.get_instance_id() == figure_id: item = candidate
	if item == null or item.character_kind.is_empty() or item.inside() or item.get_parent() == null: return false
	if "load_item" in item.get_parent() or item.get_parent() is Boat: return false  # Riding a wagon, a bus or a boat.
	for goal in observatory_goals(item):
		if goal.feature != feature_id or goal.slot != slot: continue
		if by_child: _action_before = _capture_history_state() if record_object_history else {}
		item.journey_wish = ""
		item.trip_to = null
		item.walk_goal = {}
		# A spot is stepped onto, through the door the figure walks in.
		if slot != _walks.gazing.ENTER:
			item.play_slot = ""
			item.place(_cargo_layer, _cargo_layer.to_local(goal.point), true)
			item.hop(by_child)
		_walks.gazing.take_dropped(item, goal)
		if slot == _walks.gazing.ENTER: item.hop(by_child)
		_clack.play()
		_finish_figure_move(by_child)
		return true
	for spot in play_spots(item):
		if spot.feature != feature_id or spot.slot != slot: continue
		var park: Node2D = instance_from_id(feature_id)
		if park == null: continue
		if slot == "pier_entry":
			if not park is Pier or park not in _features: return false
			if not sailing_piers().has(park): return false
			var waiting: Vector2 = park.free_waiting_spot(item)
			if waiting == Vector2.INF: return false
			if by_child: _action_before = _capture_history_state() if record_object_history else {}
			item.arrived = false
			item.trip_to = null
			item.journey_wish = ""
			item.set_wish("")
			item.place(park, park.to_local(waiting), true)
			item.hop(by_child)
			_clack.play()
			_finish_figure_move(by_child)
			return true
		if slot == "door" and park.resident() != null: return false
		if slot != "door" and not spot.free: continue
		if by_child: _action_before = _capture_history_state() if record_object_history else {}
		if slot == "door":
			# A free house: the figure walks in through the door and stays inside.
			item.journey_wish = ""
			park.enter(item, by_child)
		else:
			item.journey_wish = ""
			park.attach(item, slot)
		item.hop(by_child)
		_clack.play()
		_finish_figure_move(by_child)
		return true
	return false


func _finish_figure_move(by_child: bool) -> void:
	if not by_child:
		commit_automatic_change()
		return
	_commit_object_action()
	_action_before = {}


func _push_swing(park: Node2D) -> bool:
	_action_before = _capture_history_state() if record_object_history else {}
	park.begin_swing()
	park.finish_swing(true)
	_commit_object_action()
	_action_before = {}
	return true


## Picks the ripe carrot of a bed: a crate with the harvest appears on the spot
## and the bed starts again from the seed.
func _harvest_garden(garden, point: Vector2) -> bool:
	var slot: String = garden.ripe_at(point)
	if slot.is_empty(): return false
	_action_before = _capture_history_state() if record_object_history else {}
	var crate := Cargo.new()
	crate.produce = garden.Art.produce_of(slot)
	_cargo_layer.add_child(crate)
	crate.position = _cargo_layer.to_local(garden.harvest_point(slot))
	crate.z_index = 1
	_cargo.append(crate)
	garden.harvest(slot)
	_clack.play()
	_commit_object_action()
	_action_before = {}
	return true


## Speed level (index into Train.SPEED_STEPS) of a train or road vehicle, -1 if unknown.
func vehicle_speed_level(vehicle_id: int) -> int:
	var scale := -1.0
	for train in world_state.trains:
		if not train.cars.is_empty() and train.cars[0].get_instance_id() == vehicle_id: scale = train.speed_scale
	for car in world_state.road_cars:
		if car.get_instance_id() == vehicle_id: scale = car.speed_scale
	if scale < 0.0: return -1
	var best := 0
	for i in Train.SPEED_STEPS.size():
		if absf(Train.SPEED_STEPS[i] - scale) < absf(Train.SPEED_STEPS[best] - scale): best = i
	return best


## One step slower (-1) or faster (+1) for a single vehicle; shows the new pace.
func request_vehicle_speed(vehicle_id: int, direction: int) -> bool:
	var level := vehicle_speed_level(vehicle_id)
	if level < 0 or direction == 0: return false
	var chosen := clampi(level + signi(direction), 0, Train.SPEED_STEPS.size() - 1)
	if chosen == level:
		_toolbar.show_play_notice_key(Train.SPEED_NAMES[level] + (" – nejpomaleji" if direction < 0 else " – nejrychleji"))
		return false
	for train in world_state.trains:
		if not train.cars.is_empty() and train.cars[0].get_instance_id() == vehicle_id: train.speed_scale = Train.SPEED_STEPS[chosen]
	for car in world_state.road_cars:
		if car.get_instance_id() == vehicle_id: car.speed_scale = Train.SPEED_STEPS[chosen]
	_toolbar.show_play_notice_key(Train.SPEED_NAMES[chosen])
	world_state.notify_edited()
	_request_save()
	return true


## 1 when the train of this engine drives by itself, 0 when not, -1 for anything
## else (a car, an unknown id): only trains have the switch.
func vehicle_auto_state(vehicle_id: int) -> int:
	for train in world_state.trains:
		if not train.cars.is_empty() and train.cars[0].get_instance_id() == vehicle_id: return 1 if train.auto_drive else 0
	return -1


## Toggles driving by itself for a train. A standing train is sent off with a toot.
func request_train_auto(vehicle_id: int) -> bool:
	if _active_index != -1 or simulation_paused: return false
	for train in world_state.trains:
		if train.cars.is_empty() or train.cars[0].get_instance_id() != vehicle_id: continue
		if train.editing: return false
		train.set_auto_drive(not train.auto_drive)
		_toolbar.show_play_notice_key("Jede sám" if train.auto_drive else "Čeká na ťuknutí")
		world_state.notify_edited()
		_request_save()
		return true
	return false


## Reverses a vehicle: a train drives the other way, a car swings into the opposite lane.
func request_vehicle_turn(vehicle_id: int) -> bool:
	if _active_index != -1 or simulation_paused: return false
	for train in world_state.trains:
		if train.cars.is_empty() or train.cars[0].get_instance_id() != vehicle_id: continue
		if train.editing: return false
		_action_before = _capture_history_state() if record_object_history else {}
		train.turn_around()
		_commit_object_action()
		_action_before = {}
		world_state.notify_edited()
		return true
	for car in world_state.road_cars:
		if car.get_instance_id() != vehicle_id: continue
		_action_before = _capture_history_state() if record_object_history else {}
		var turned: bool = _traffic.turn_around(car)
		if turned: _commit_object_action()
		_action_before = {}
		if not turned: car.honk()
		return turned
	return false


## The exits offered to a vehicle driving by itself at the junction ahead: a road
## vehicle at a road junction (see RoadTraffic.way_ahead), or a train at the next
## switch entered from its stem (see RailNetwork.train_way), or {}.
func vehicle_way(vehicle_id: int) -> Dictionary:
	for car in world_state.road_cars:
		if car.get_instance_id() == vehicle_id: return _traffic.way_ahead(car)
	for train in world_state.trains:
		if not train.cars.is_empty() and train.cars[0].get_instance_id() == vehicle_id: return _network.train_way(train)
	return {}


## Chooses one of the exits `vehicle_way` offers on the approach `from`; false once it
## is no longer on offer. For a train a real change of the switch route is a manual
## toggle (Undo step and save, like the 2D tap); confirming the route the switch
## already shows only notes the child's setting and makes no Undo step.
func request_vehicle_way(vehicle_id: int, node: int, from: int, exit: int) -> bool:
	for car in world_state.road_cars:
		if car.get_instance_id() == vehicle_id: return _traffic.choose_way(car, node, from, exit)
	for train in world_state.trains:
		if train.cars.is_empty() or train.cars[0].get_instance_id() != vehicle_id: continue
		if _active_index != -1 or simulation_paused or train.editing: return false
		_action_before = _capture_history_state() if record_object_history else {}
		var result: int = _network.choose_train_way(train, node, from, exit)
		if result == 1:
			for junction in world_state.switches:
				if junction.get_instance_id() == node:
					_action_toggle_switch = junction
			_commit_object_action()
		_action_before = {}
		return result >= 0
	return false


func request_train_action(id: int, action: String) -> bool:
	if _active_index != -1: return false
	for train in world_state.trains:
		if train.get_instance_id() != id: continue
		if train.editing or action not in ["honk", "reverse", "depart", "stop"]: return false
		if action in ["depart", "stop"]: train.set_stopped(action == "stop")
		else: train.honk(-train._dir if action == "reverse" else 0.0)
		world_state.notify_edited()
		_request_save()
		return true
	return false


## A tap on a railway signal (the 3D view's play tap, by record
## index): flips what it shows with the switch click. Live state
## only — no Undo step, no save; automatic again after loading.
func request_rail_signal_toggle(index: int) -> bool:
	if _active_index != -1: return false
	if _rail_signals.tap_index(index):
		_clack.play()
		return true
	return false


func request_switch_toggle(id: int) -> bool:
	if _active_index != -1: return false
	for junction in world_state.switches:
		if junction.get_instance_id() != id: continue
		if not junction.active or _network.locked(junction): return false
		_action_before = _capture_history_state() if record_object_history else {}
		_action_toggle_switch = junction
		junction.toggle()
		_commit_object_action()
		_action_before = {}
		return true
	return false


func request_road_vehicle_action(id: int, action: String) -> bool:
	if _active_index != -1: return false
	for car in world_state.road_cars:
		if car.get_instance_id() != id: continue
		if action == "honk":
			car.honk()
			return true
		if action not in ["toggle_stop", "depart", "stop"]: return false
		if car.free_drive: return false
		# A meadow-parked car has no lane to depart from: Play tries the
		# nearest free road lane instead (see `vehicle_drive_action`).
		if car.road < 0:
			if action != "depart" or car.kind not in RoadKind.ALL: return false
			_action_before = _capture_history_state() if record_object_history else {}
			var returned: bool = return_car_to_road(id)
			if returned: _commit_object_action()
			elif _roads.network.edges.is_empty(): _toolbar.show_play_notice_key("Nakresli na mapě silnici a zkus to znovu.")
			else: _toolbar.show_play_notice_key("Návrat se nepovedl. Zkus to později nebo se vrať za volant.")
			_action_before = {}
			return returned
		var departing: bool = car.dwell_remaining > 0
		car.stopped = true if action == "stop" else (false if action == "depart" or departing else not car.stopped)
		if departing:
			car.dwell_remaining = 0
			car.waiting_stop = null
		_commit_object_action()
		return true
	return false
