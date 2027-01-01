extends Node
const RoadKind := preload("res://scripts/road_kind.gd")
## In-game 3D views over the one shared simulation: the 2D map, a 3D overview
## of the landscape and the cab of a chosen vehicle. Built on first use; the
## 2D world keeps running and owns every edit, the top toolbar stays usable.
const View := preload("res://scripts/view3d/world_view.gd")
const WashWindscreen := preload("res://scripts/view3d/wash_windscreen.gd")
const Icons := preload("res://scripts/ui/icons.gd")
const Probe := preload("res://scripts/cpu_probe.gd")
const VehiclePick := preload("res://scripts/view3d/vehicle_pick.gd")
const CabPicker := preload("res://scripts/view3d/cab_picker.gd")
const SkyExplorer := preload("res://scripts/view3d/sky_explorer.gd")
const SkyDateBar := preload("res://scripts/view3d/sky_date_bar.gd")
const CelestialAtlasPanel := preload("res://scripts/view3d/celestial_atlas_panel.gd")
const ToolbarScript := preload("res://scripts/toolbar.gd")
const Train := preload("res://scripts/train.gd")
const FigureMove := preload("res://scripts/view3d/figure_move.gd")
const DrivingHUD := preload("res://scripts/view3d/driving_hud.gd")
const PersonOutfits := preload("res://scripts/person_outfits.gd")
const WayArrows := preload("res://scripts/view3d/way_arrows.gd")
const MAP := 0
const LANDSCAPE := 1
const CAB := 2
## Canvas items carrying this bit stay visible while the window culls 2D.
const OVERLAY_BIT := 1 << 1
const ALL_LAYERS := 0xFFFFF
signal changed(mode: int, subject: int)

const RenderOptions := preload("res://scripts/view3d/render_options.gd")
# The experiment supplies its header and synchronous benchmark preparation;
# camera, gestures, rendering and geometry still use this single controller.
## Výchozí konfigurace 3D vykreslování pro `WorldView`, použitá při inicializaci
## v `_ready()` (nastav před `add_child()`). Pozdější úprava neaplikuje znovu
## přepínače pohledu (`model_lod_enabled`, malované stíny, kompaktní stíny, MSAA).
var render_options: RenderOptions = RenderOptions.gameplay()
## Pojmenovaný profil nad `render_options` (`""` / `"gameplay"` nebo diagnostický
## profil). Nastav před `add_child()`, než `_ready()` inicializuje `WorldView`.
var render_profile: String:
	get: return "" if render_options.is_gameplay() else render_options.profile
	set(value):
		render_options = RenderOptions.from_profile(value)
		if view != null: view.options = render_options.copy()
## Pixels of the 3D picture per logical (canvas) pixel; 0 chooses automatically.
## 1 draws at the logical size, which the window then stretches (soft on dense
## displays); the window's pixel ratio is native sharpness at a higher cost.
var render_factor := 0.0
const FrameGuard := preload("res://scripts/view3d/frame_guard.gd")
const DeviceProfile := preload("res://scripts/device_profile.gd")
## Lowers the picture's resolution while real frame times stay over budget.
var frame_guard := FrameGuard.new()
var frame_guard_enabled := true
## Diagnostics: frame budget in ms instead of the device's own (0 = automatic).
var guard_budget_override := 0.0
var _motion_until_msec := 0
var _subject_kind := ""
var _applied_factor := 0.0
## Adapter name and its measured factors; the GPU does not change while running.
var _android_factor_set := false
var _android_factor_adapter := ""
var _android_factor := 1.0
var _android_still_factor := 1.0
var _android_overview_share := 1.0
## Diagnostics and tests: replaces the device's overview share (0 = the device's own).
var overview_share_override := 0.0
## Last camera transform written by the controller; a still view keeps it.
var _camera_pose := Transform3D.IDENTITY
var _camera_pose_set := false
## Edge smoothing (Viewport.MSAA_*); -1 chooses automatically: 2x on desktop,
## none on Android.
var render_msaa := -1
## Measured Android render factors; the rules live in DeviceProfile.
const ANDROID_GPU_FACTORS := DeviceProfile.ANDROID_GPU_FACTORS
const ANDROID_STILL_FACTORS := DeviceProfile.ANDROID_GPU_STILL_FACTORS
## How long after the last gesture the picture is still drawn at the moving factor.
const MOTION_HOLD_MSEC := 500
## The close landscape view shows the meadow details and stays at the base factor:
## standing still at 1.25 there reached P95 45-48 ms on the Galaxy Tab A7.
const STILL_MIN_DISTANCE := 26.0
const MAX_FACTOR := 2.0
## Engine fog costs about 8 ms a frame on the Galaxy Tab A7 whatever its density, and
## fewer pixels are what removes it (85 % of each side halves it; see work/fog-cost.md).
## The fog hides detail, so the softer picture is hardly noticed.
const FOG_FACTOR := 0.85
var overlay_layer := 15
var synchronous_preparation := false
var allow_paused_navigation := false
var input_blocker: Callable
var subject_provider: Callable
var show_game_toolbar := true
var last_sync_ms := 0.0

var world: Node2D
var mode := MAP
var view: View
var figure_move: FigureMove
var viewport: SubViewport
var container: SubViewportContainer
var subject_id := 0  # Pose id of the vehicle whose cab is shown.
## True while a notice covers the first (or changed) 3D build and warm-up.
var preparing := false
var _pending_subject := 0
var _pending := MAP
var _notice: PanelContainer
var _notice_progress: ProgressBar
var _layer := CanvasLayer.new()
var _windscreen := WashWindscreen.new()
var _controls := CanvasLayer.new()
var _look_reset: Button
var _chase_button: Button
var _turn_button: Button
var _slower_button: Button
var _faster_button: Button
var _auto_button: Button
## Free Drive entry (cars and buses, right after the speed buttons).
var _wheel_button: Button
## Toy-car driving HUD while a Free Drive session is active.
var _driving_hud
## "Choose the Way" exit arrows for the followed road vehicle or train
## (cab and chase), polled at most 10x/s while eligible. The offer/request
## providers are injectable for tests and captures; by default both go
## through Main's facade in `_query_vehicle_way`.
var _way_arrows
var _way_clock := 0.0
## Last size/scale handed to the way arrows by `_resize`, and the
## Environment/entry rects they were blocked by: `_sync_way_blocked`
## re-lays the arrows out only when one of those rects changes (the
## sky entry star can appear after the last resize, see there).
var _way_layout_size := Vector2.ZERO
var _way_layout_scale := 1.0
var _way_blocked_env_rect := Rect2()
var _way_blocked_entry_rect := Rect2()
var _way_blocked_seen := false
var way_offer_provider: Callable
var way_request_provider: Callable
var _free_drive_shown := false
var _free_chase_arm := INF
var _free_keys: Dictionary = {}
## Quick switch between the bird's-eye view and the cab, big and always at the bottom.
var _bird_button: Button
var _cab_button: Button
## Quick Environment popover in 3D (II-F follow-up): one always-visible
## sun/moon button and a compact panel with the same day-phase and season
## rows as the 2D Environment menu. Replaces the Etapa I star panel.
## Free Drive steering-mode selector (Stage B): one top-bar button
## showing the active mode's pictogram and a compact 3-icon popover
## (wheel / arrows / tilt) beneath it. Routed like the Environment
## popover; opening, tapping or closing it claims only its own
## pointer and never touches held pedals.
var _steer_button: Button
var _steer_panel: PanelContainer
var _steer_plate: StyleBoxFlat
var _steer_open := false
var _steer_buttons: Dictionary = {}
## Pointers that dismissed the steering popover from outside: each
## drag and release stays swallowed here until that finger lifts
## (several fingers can overlap dismissals at once).
var _steer_dismiss_pointers: Dictionary = {}
var _steer_sig := ""
## Driving Assistant toggle beside the steering-mode button (Stage D).
var _assist_button: Button
var _assist_sig := -1
var _env_button: Button
var _env_panel: PanelContainer
var _env_plate: StyleBoxFlat
var _env_captions: Array[Label] = []
var _env_open := false
var _env_clock := 0.0
var _env_shown_state := ""
var _env_dark_cached := false
var _env_phase_buttons: Dictionary = {}
var _env_season_buttons: Dictionary = {}
var _env_now_button: Button
const CHASE_DISTANCE := {"car": 2.1, "bus": 3.2, RoadKind.TRUCK: 3.2, "locomotive": 4.4, "boat": 2.3}
const CHASE_HEIGHT := {"car": 0.5, "bus": 0.9, RoadKind.TRUCK: 0.9, "locomotive": 1.1, "boat": 0.85}
## A figure is smaller than a vehicle: the camera stands closer and lower behind it.
const FIGURE_CHASE_DISTANCE := 1.4
const FIGURE_CHASE_HEIGHT := 0.65
const FIGURE_CHASE_AIM_HEIGHT := 0.32
## Kinds that are vehicles or boats, not figures. A future figure kind needs no change.
const VEHICLE_KINDS := ["car", "bus", RoadKind.TRUCK, "locomotive", "wagon", "boat"]
## The view aims this far below the boat's pivot, so the hull clears the vehicle row.
## The camera stands straight behind the stern, as behind every vehicle; the sail then
## lies in the line of sight and is seen edge-on.
const CHASE_AIM_DROP := {"boat": 0.5}
## The eye in the view from the boat, in the hull's frame (+X the bow): on the centre
## line just behind the stern bench, about where a seated passenger's eyes are, so the
## bow and the water ahead stay in sight. The passengers are hidden there as in a cab.
const BOAT_EYE := Vector3(-0.5, 0.45, 0.0)
## Under a bridge the eye sinks to this height above the hull's water line: the lowest
## deck a boat may pass is about 0.28 above it (StreamNetwork.BOAT_REACH + DECK_CLEARANCE).
const BOAT_EYE_UNDER := 0.2
## Depth precision of the overview. The lake layers are 1 cm apart and field tiles sit 1 cm
## above the ground plate; with the old 0.05 near plane a 24-bit depth buffer cannot tell
## those surfaces apart from about 30 units on, so they flicker while zooming
## (work/3d-surface-flicker.md). The overview never gets closer than 6 units, where 0.5
## still clips nothing; the cab keeps 0.05 for the vehicle body right in front of the eye.
const LANDSCAPE_NEAR := 0.5
const CAB_NEAR := 0.05
const FREE_CHASE_RELEASE := 5.0
const FREE_CHASE_MIN_ARM := 0.43
const FREE_CHASE_LIFT := 0.15
var _cab_picker: CabPicker
## Single-row bottom bar ("thumb zones"): capsule backdrop behind
## the mode pill, its rect for input blocking and the row top used
## as the focus-fit clearance. Set by `_resize`.
var _pill_backdrop: Control
var _pill_rect := Rect2()
var _hud_bottom_top := 0.0
var _env_visual_sig := ""
var _env_preview_clock := 0.0
var _env_was_visible := false
## Sky Explorer observation mode (Etapa IV-C); built in _ready, inert
## while inactive.
var _explorer
## Child-friendly Sky Date control (Moon entry button + year card):
## built in _ready, routed manually like the cab picker, active in
## landscape, cab and Planetarium alike.
var _sky_date_bar
var _atlas_panel
## Android Back ownership, shared by the Planetarium and the Sky
## Date card: while either owns the session, quit_on_go_back is
## false (Back arrives as a notification and steps back one level
## instead of quitting). The value saved by the first claimant is
## restored deferred when the LAST owner lets go; the token keeps a
## stale deferred restore from clobbering a re-claimed session, so
## closing the card inside the Planetarium keeps Back owned there.
var _go_back_token := 0
var _go_back_held := false
var _go_back_release_pending := false
var _go_back_saved_value := true
var _picker_clock := 0.0
var _view_before: Dictionary = {}
var _focus := Vector3.ZERO
var _distance := 26.0
var _distance_limit := 150.0
var _yaw := 0.0
## Height of the overview camera per unit of distance above its focus. The game
## keeps 0.85; a benchmark may lower it to an eye-level view among people.
var landscape_lift := 0.85
var _cab_angle := 0.0
var _cab_pitch := 0.0
var _cab_angle_velocity := 0.0
var _cab_pitch_velocity := 0.0
## Natural frequency of the cab heading and pitch spring (rad/s). A vehicle
## turns at up to ~300 deg/s in a tight bend and its heading starts and stops
## at once; a critically damped spring turns that into a smooth swing whose
## lag behind the vehicle is about 2 / frequency seconds.
var cab_turn_response := 11.0
## Road vehicles report the heading they will have `cab_look_ahead` seconds
## further on, so the camera can ease into a bend much more gently (a lower
## frequency) and still arrive with the vehicle: lag is about 2 / frequency.
var cab_look_ahead := 0.4
var cab_look_ahead_response := 5.0
## Orientation of the camera behind a vehicle; it lags the vehicle a little so bends and ramps swing in softly.
var _chase_rotation := Quaternion.IDENTITY
## Higher follows faster (per second); the camera stays at its fixed distance from the vehicle.
## 0 pins the camera rigidly to the vehicle's frame (geometry checks).
var chase_turn_rate := 3.0
var _look_yaw := 0.0
var _look_pitch := 0.0
var _snap := true
var _touches: Dictionary = {}
var _drag_mouse := MOUSE_BUTTON_NONE
## Pointers `_gesture` swallowed while the Free Drive chase camera was
## locked (see the locked branch there): tracked separately so their
## drags and releases stay consumed, while a press that started on the
## toolbar or HUD keeps its release for `Main`.
var _swallowed_touches: Dictionary = {}
var _swallowed_mouse := MOUSE_BUTTON_NONE
var _tap_start := Vector2.ZERO
var _tap_possible := false
var _tap_snapshot: Dictionary = {}
## Press tracked by the manual HUD routing (touch and mouse alike); -2 = none.
var _hud_pointer := -2
var _hud_button: Button:
	set(value):
		if _hud_button != null and _hud_button == _wheel_button:
			_wheel_button.accent_state = BaseButton.DRAW_NORMAL
		_hud_button = value
		if value != null and value == _wheel_button:
			_wheel_button.accent_state = BaseButton.DRAW_PRESSED


func _init(owner_world: Node2D) -> void:
	world = owner_world


func _ready() -> void:
	process_priority = 100
	# Under the game toolbar (layer 20), above every 2D world layer.
	_layer.layer = overlay_layer
	add_child(_layer)
	_controls.layer = overlay_layer + 2
	add_child(_controls)
	container = SubViewportContainer.new()
	# The picture is drawn at its own pixel size and scaled to the logical
	# canvas by the container's scale (see _resize).
	container.stretch = false
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(container)
	_layer.add_child(_windscreen)
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.msaa_3d = current_msaa()
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	container.add_child(viewport)
	view = View.new()
	view.sky_state = world.get("sky_state")
	view.options = render_options.copy()
	view.model_lod_enabled = view.options.uses_model_lod()
	if view.options.uses_painted_ground(OS.get_name(), RenderingServer.get_video_adapter_name()): view.use_painted_shadows()
	set_shadows_enabled(world.shadows_3d)
	# Tablets use the cheaper orthogonal shadow measured in the experiment.
	view.compact_shadows = view.options.uses_compact_shadows(OS.get_name())
	viewport.add_child(view)
	figure_move = FigureMove.new(self)
	view.add_child(figure_move)
	# Capsule backdrop of the bottom mode pill, under every HUD
	# button (drawn only, routed through `_blocked`).
	_pill_backdrop = PillBackdrop.new()
	_controls.add_child(_pill_backdrop)
	# Way arrows sit under every HUD button (their layout never covers
	# one) and route by hand in `_input`, like the HUD buttons.
	_way_arrows = WayArrows.new()
	_way_arrows.chosen.connect(_on_way_chosen)
	_controls.add_child(_way_arrows)
	_look_reset = CabPicker.ToyButton.new()
	_look_reset.icon_name = Icons.VIEW_FORWARD
	_look_reset.tooltip_text = "Vrátit pohled dopředu"
	_look_reset.focus_mode = Control.FOCUS_NONE
	_look_reset.custom_minimum_size = Vector2(48, 48)
	_look_reset.pressed.connect(reset_look)
	_controls.add_child(_look_reset)
	# HUD buttons are routed manually in `_input`: a STOP Button never fires
	# on touch while touch-to-mouse emulation is off, and it eats chords.
	_look_reset.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chase_button = _toy_button(Icons.VIEW_CHASE, "Pohled zpoza vozidla", toggle_chase)
	_turn_button = _toy_button(Icons.TURN_AROUND, "Otočit vozidlo", _turn_vehicle)
	_slower_button = _toy_button(Icons.SLOWER, "Pomaleji", _change_speed.bind(-1))
	_faster_button = _toy_button(Icons.FASTER, "Rychleji", _change_speed.bind(1))
	_auto_button = _toy_button(Icons.AUTO_DRIVE, "Jede sám", _toggle_auto)
	_wheel_button = _toy_button(Icons.STEERING_WHEEL, "Volant – jezdit sám", _toggle_free_drive)
	_wheel_button.accent = true
	_bird_button = _toy_button(Icons.VIEW_LANDSCAPE, "Ptačí pohled", func(): set_mode(LANDSCAPE))
	_bird_button.plate_visible = false
	_cab_button = _toy_button(Icons.VIEW_CAB, "Sledovat zblízka", _open_cab)
	_cab_button.plate_visible = false
	_cab_picker = CabPicker.new()
	_cab_picker.toggle_requested.connect(_toggle_cab_picker)
	_cab_picker.selected.connect(_select_cab)
	_cab_picker.drive_requested.connect(_drive_vehicle)
	_cab_picker.opened_changed.connect(func(_opened):
		cancel_input(false)
		_sync_quit_on_go_back())
	_controls.add_child(_cab_picker)
	_driving_hud = DrivingHUD.new()
	_driving_hud.horn_requested.connect(_free_drive_horn)
	_driving_hud.doors_requested.connect(func(): world.request_bus_doors())
	_driving_hud.cargo_requested.connect(func(): world.request_truck_cargo())
	_driving_hud.passenger_requested.connect(func():
		if not world.request_passenger_out(): _driving_hud.answer_passenger())
	_driving_hud.exit_requested.connect(func(): world.request_free_drive_stop(false))
	_controls.add_child(_driving_hud)
	_driving_hud.visible = false
	_build_steering_popover()
	_notice = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.13, 0.23, 0.21, 0.94)
	style.set_corner_radius_all(18)
	style.set_content_margin_all(22)
	_notice.add_theme_stylebox_override("panel", style)
	var notice_box := VBoxContainer.new()
	notice_box.add_theme_constant_override("separation", 12)
	var label := Label.new()
	label.text = "Připravuji 3D krajinu…"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 26)
	label.add_theme_color_override("font_color", Color("eef2e6"))
	notice_box.add_child(label)
	_notice_progress = ProgressBar.new()
	_notice_progress.min_value = 0.0
	_notice_progress.max_value = 1.0
	_notice_progress.value = 0.0
	_notice_progress.show_percentage = false
	_notice_progress.custom_minimum_size = Vector2(280, 12)
	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color(0.08, 0.15, 0.14, 0.95)
	bar_bg.set_corner_radius_all(6)
	var bar_fill := StyleBoxFlat.new()
	bar_fill.bg_color = Color("b6d89c")
	bar_fill.set_corner_radius_all(6)
	_notice_progress.add_theme_stylebox_override("background", bar_bg)
	_notice_progress.add_theme_stylebox_override("fill", bar_fill)
	notice_box.add_child(_notice_progress)
	_notice.add_child(notice_box)
	_controls.add_child(_notice)
	_notice.hide()
	_build_env_panel()
	_sky_date_bar = SkyDateBar.new(self)
	_sky_date_bar.opened_changed.connect(_on_sky_date_bar_opened_changed)
	_controls.add_child(_sky_date_bar)
	_atlas_panel = CelestialAtlasPanel.new(self)
	_atlas_panel.opened_changed.connect(_on_atlas_opened_changed)
	_controls.add_child(_atlas_panel)
	view.build_progress_changed.connect(_set_notice_progress)
	container.hide()
	_look_reset.hide()
	_chase_button.hide()
	_turn_button.hide()
	_slower_button.hide()
	_faster_button.hide()
	_auto_button.hide()
	_wheel_button.hide()
	_bird_button.hide()
	_cab_button.hide()
	_explorer = SkyExplorer.new(self)
	add_child(_explorer)
	_explorer.build(_controls)
	_explorer.bind_atlas_panel(_atlas_panel)
	# Keep the atlas shelf above _explorer._overlay so sky marker rings
	# and selection rings never paint over the open shelf card.
	_controls.move_child(_atlas_panel, -1)
	_mark_overlay(_layer)
	_mark_overlay(_controls)
	get_viewport().size_changed.connect(_resize)
	_resize()


func active() -> bool:
	return mode != MAP


## Drops every tracked 3D pointer; with `close_popovers` the cab picker and
## the Environment popover close too. Called on focus loss, mode changes,
## rebuilds and whenever a modal panel takes over the input.
func cancel_input(close_popovers := true) -> void:
	_clear_local_input()
	if _explorer != null: _explorer.cancel_pointer()
	if is_instance_valid(_atlas_panel): _atlas_panel.cancel_pointer()
	if close_popovers:
		if is_instance_valid(_cab_picker): _cab_picker.close()
		_close_steering_popover()
		_close_env_panel()
		_close_sky_date_bar()
		_close_atlas_panel()


## Read-only input state for `Main.input_state_snapshot()` and diagnostics.
func input_state_snapshot() -> Dictionary:
	var bar_snap: Dictionary = _sky_date_bar.snapshot() if is_instance_valid(_sky_date_bar) else {}
	return {
		"mode": mode,
		"preparing": preparing,
		"env_open": _env_open,
		"steering_mode": str(_driving_hud.steering_mode) if _driving_hud != null else "wheel",
		"steering_popover_open": _steer_open,
		"cab_picker_open": _cab_picker.opened if is_instance_valid(_cab_picker) else false,
		"cab_pointer": _cab_picker._pointer if is_instance_valid(_cab_picker) else -2,
		"hud_pointer": _hud_pointer,
		"way_pointer": _way_arrows.pointer if _way_arrows != null else -2,
		"way_visible": _way_arrows.visible if _way_arrows != null else false,
		"sky_explorer": _explorer.snapshot() if _explorer != null else {},
		"sky_date_bar_open": bool(bar_snap.get("opened", false)),
		"sky_date_bar_pointer": int(bar_snap.get("pointer", -2)),
		"sky_date_bar_scrubbing": bool(bar_snap.get("scrubbing", false)),
		"atlas_open": _atlas_open(),
		"free_active": _free_drive_active(),
		"free_drive": _driving_hud.snapshot() if _driving_hud != null else {},
		"drag_mouse": _drag_mouse,
		"touches": _touches.duplicate(),
	}


func _sky_date_bar_open() -> bool:
	return is_instance_valid(_sky_date_bar) and _sky_date_bar.opened


func _atlas_open() -> bool:
	return is_instance_valid(_atlas_panel) and _atlas_panel.opened


func _close_atlas_panel() -> void:
	if is_instance_valid(_atlas_panel) and _atlas_panel.opened:
		_atlas_panel.close()


## Public Sky Date bar state for sibling overlays (the explorer
## closes the card through these instead of reaching inside).
func is_date_bar_open() -> bool:
	return _sky_date_bar_open()


func close_date_bar() -> void:
	_close_sky_date_bar()


## Main ended the Sky Date preview (commit or external-mutation
## cancel): drop the bar's armed gesture so its stale release
## commits nothing.
func _notify_sky_date_preview_ended(_generation: int) -> void:
	if is_instance_valid(_sky_date_bar):
		_sky_date_bar.invalidate_preview()


func _close_sky_date_bar() -> void:
	if is_instance_valid(_sky_date_bar) and _sky_date_bar.opened:
		_sky_date_bar.close()


## The Sky Date bar opened or closed (Planetarium only): opening
## closes the rival popovers and takes full gesture ownership, so a
## finger held down on the sky when the card opens cannot release
## into a camera drag or a HUD press afterwards. The bottom row is
## never hidden for the card — inside the Planetarium the 3D HUD is
## already gone, and outside it the bar does not exist.
func _on_sky_date_bar_opened_changed(is_open: bool) -> void:
	if is_open:
		_close_env_panel()
		_close_atlas_panel()
		if is_instance_valid(_cab_picker):
			_cab_picker.close()
		# Clearing local input never closes the bar itself.
		_clear_local_input()
		if _explorer != null:
			_explorer.cancel_pointer()
	_sync_quit_on_go_back()


func _on_atlas_opened_changed(is_open: bool) -> void:
	if is_open:
		_close_sky_date_bar()
		_close_env_panel()
		if is_instance_valid(_cab_picker):
			_cab_picker.close()
		if _explorer != null:
			_explorer.cancel_pointer()
	_sync_quit_on_go_back()


func set_shadows_enabled(enabled: bool) -> void:
	view.shadows_enabled = enabled and render_options.allows_shadows()
	apply_shadows()


## The sun shadow follows the chosen 3D shadows, except in the landscape view
## on weak GPUs (see View.shadows_in_landscape).
func apply_shadows() -> void:
	view.landscape_shadows_active = mode == LANDSCAPE
	if view.landscape_shadow_range > 0.0:
		view.sun.directional_shadow_max_distance = view.landscape_shadow_range if mode == LANDSCAPE else (45.0 if view.compact_shadows else 100.0)
	view.sun.shadow_enabled = view.shadows_enabled and (mode != LANDSCAPE or view.shadows_in_landscape)
	view.refresh_sun()
	view.set_fake_shadows_visible(view.fake_shadows and not view.painted_shadows and not view.sun.shadow_enabled and mode != MAP)
	if view.painted_shadows or view.hybrid_shadows: view.ground_shadows.refresh(view)


func set_mode(value: int, vehicle_id := 0) -> void:
	if world._crash_reports != null: world._crash_reports.record("view_request", {"mode": value})
	# A real mode change always ends the observation mode first
	# (without restoring its snapshot: this call rebuilds the camera).
	# A same-mode request (e.g. set_mode(LANDSCAPE) over LANDSCAPE)
	# would return early below without rebuilding anything, so a
	# plain exit(false) would strand the explorer's zoomed FOV, clip
	# planes and hidden HUD: restore the snapshot synchronously and
	# return instead.
	if _explorer_on():
		if value == mode and value != CAB:
			_explorer.exit(true)
			return
		_explorer.exit(false)
	if figure_move != null: figure_move.clear()
	if preparing:
		_pending = value
		_pending_subject = vehicle_id
		return
	if not synchronous_preparation and mode == MAP and value != MAP and view.needs_build(world.world_state):
		# Building takes a noticeable moment on tablets: say so first, then
		# show 3D only after its first frames have compiled their shaders.
		_prepare(value, vehicle_id)
		return
	# Leaving the cab (or switching its subject) hands the toy car back; a
	# same-subject rebuild keeps the session (its inputs were cleared).
	if _free_drive_active() and (value != CAB or (vehicle_id != 0 and vehicle_id != subject_id)):
		world.request_free_drive_stop(false)
	var before_mode := mode
	var before_subject := subject_id
	if value == CAB:
		if vehicle_id != 0: subject_id = vehicle_id
		elif not _choose_subject(): value = LANDSCAPE if mode == MAP else mode
	if value == mode and value != CAB: return
	if mode == MAP and value != MAP:
		world._cancel_interaction()
		_view_before = {"position": world._camera.position, "zoom": world._camera.zoom}
		view.ensure_built(world.world_state, true)
		_focus = View.point(view.bounds.get_center())
		_distance = clampf(maxf(view.bounds.size.x, view.bounds.size.y) * View.SCALE * 0.75, 12, 100)
		_distance_limit = 150.0
	mode = value
	# Popovers close only on a real mode/subject change, so a rebuild that
	# lands in the same cab (automatic season change) keeps the popover.
	cancel_input(value != before_mode or subject_id != before_subject)
	reset_look()
	var shown := mode != MAP
	world._weather_effects.set_spatial_view(shown, _layer.layer + 1)
	container.visible = shown
	_look_reset.visible = mode == CAB and not _free_drive_chase_locked()
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if shown else SubViewport.UPDATE_DISABLED
	if shown:
		if show_game_toolbar:
			_mark_overlay(world._toolbar)
		# Every modal panel (CanvasLayer 30) must survive the 3D canvas
		# cull mask too, or opening it from 3D leaves it invisible while
		# still consuming every tap and click.
		if world.has_method("modal_panels"):
			for panel in world.modal_panels():
				_mark_overlay(panel)
		elif world.get("_sky_panel") != null:
			_mark_overlay(world._sky_panel)
	if not show_game_toolbar: world._toolbar.visible = not shown
	# The 2D world keeps simulating; only its drawing is culled in 3D.
	get_viewport().canvas_cull_mask = OVERLAY_BIT if shown else ALL_LAYERS
	# Figures, yards and vehicles skip their 2D drawing while culled; draw their current state once now.
	if not shown:
		view.end_wish_warm()
		get_tree().call_group("cargo_culled_figures", "redraw_after_cull")  # Cargo.CULLED_FIGURES
		get_tree().call_group("playground_culled_draws", "redraw_after_cull")  # Playground.CULLED_DRAWS
		get_tree().call_group("boat_culled_draws", "redraw_after_cull")  # Boat.CULLED_DRAWS
		get_tree().call_group("rail_crossing_culled_draws", "redraw_after_cull")  # RailFeature.CULLED_CROSSINGS
		get_tree().call_group("rail_crossings_culled_draws", "redraw_after_cull")  # RailCrossings.CULLED_DRAWS
		get_tree().call_group("train_culled_indicators", "redraw_after_cull")  # Train.CULLED_INDICATORS
		get_tree().call_group("road_car_culled_draws", "redraw_after_cull")  # RoadCar.CULLED_DRAWS
		world._roads.refresh_signal_visuals()
	world._toolbar.set_view(mode)
	if not shown and not _view_before.is_empty():
		world._camera.position = _view_before.position
		world._camera.zoom = _view_before.zoom
		world._camera.force_update_scroll()
	var followed = current_vehicle() if mode == CAB else null
	_subject_kind = followed.kind if followed != null else ""
	view.set_cab_subject(subject_id if _cab_from_inside() else 0)
	_snap = true
	apply_shadows()
	frame_guard.restart(Time.get_ticks_msec())
	_update_camera(0)
	_refresh_cab_picker()
	_update_env_panel(0.0)
	changed.emit(mode, subject_id)


func _set_notice_progress(value: float) -> void:
	if _notice_progress != null:
		_notice_progress.value = clampf(value, 0.0, 1.0)


func _prepare(value: int, vehicle_id := 0) -> void:
	preparing = true
	_pending = value
	_pending_subject = vehicle_id
	# Pointers die with the rebuild; the Environment popover is left alone
	# here and closes only if set_mode lands in another mode/subject.
	cancel_input(false)
	var already_active := active()
	if already_active: viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	world._cancel_interaction()
	_set_notice_progress(0.0)
	_resize()
	_notice.show()
	await get_tree().process_frame
	await get_tree().process_frame
	view.incremental_build = true
	# An edit or a new season during the build waits for its end; 3D is shown only with
	# the latest world. A child who went back to the map does not wait for another build.
	while true:
		while view.build_running: await get_tree().process_frame
		await view.ensure_built(world.world_state, true)
		if _pending == MAP or not view.needs_build(world.world_state): break
	view.incremental_build = false
	preparing = false
	if _pending == mode and _pending_subject == subject_id and _explorer_on():
		# Same-mode rebuild (season change, edit): stay in the
		# planetarium. set_mode would exit the explorer; instead
		# the rebuild lands around it - the balloon height follows
		# the new geometry (the explorer re-measures on the build
		# counter), the selection and an open telescope survive,
		# and the sky re-snaps for the new world state (review P2-4).
		if already_active:
			viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active() else SubViewport.UPDATE_DISABLED
			_refresh_cab_picker()
		if view != null and is_instance_valid(view) and view.astronomical_sky != null:
			view.astronomical_sky.snap_to(world.world_state)
		_update_camera(0)
	else:
		set_mode(_pending, _pending_subject)
		if already_active:
			viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active() else SubViewport.UPDATE_DISABLED
			_refresh_cab_picker()
			_update_camera(0)
	for i in 3:
		_set_notice_progress(0.98 + 0.02 * float(i + 1) / 3.0)
		await get_tree().process_frame
	if not preparing:
		view.end_wish_warm()  # Also after a preparation that was cancelled.
		_notice.hide()


func _choose_subject() -> bool:
	subject_id = subject_provider.call() if subject_provider.is_valid() else world.cab_subject_id()
	return subject_id != 0


## Any followable pose (vehicle, boat or figure) for an id, or null.
func _cab_pose(id: int):
	if id == 0:
		return null
	for pose in world.world_state.read_vehicles():
		if pose.id == id:
			return pose
	var boat = _boat_pose(id)
	if boat != null:
		return boat
	return _figure_pose(id)


## A wagon id resolves to its locomotive (the cab always follows
## the engine, as `world.cab_subject_id()` does for a followed
## wagon); every other followable id resolves to itself.
func _resolved_cab_id(id: int) -> int:
	var pose = _cab_pose(id)
	if pose != null and str(pose.kind) == "wagon":
		for train in world._trains:
			for car in train.cars:
				if car.get_instance_id() == id and not train.cars.is_empty():
					return train.cars[0].get_instance_id()
	return id


## The one resolved follow target shared by the landscape pill's
## cab portrait and the cab button's tap, so the button always
## depicts exactly what it will enter: the figure picked in the
## landscape first, then the world's own subject choice (the
## subject provider, else `cab_subject_id()` - the current follow
## target, which is also what a subject-less entry resolves to),
## then the current valid subject when the world has no choice.
func _landscape_cab_target_id() -> int:
	var picked: int = figure_move.selected if figure_move != null else 0
	if picked != 0 and _figure_pose(picked) != null:
		return picked
	var provided: int = 0
	if subject_provider.is_valid():
		provided = subject_provider.call()
	if provided != 0 and _cab_pose(provided) != null:
		return _resolved_cab_id(provided)
	var world_id: int = world.cab_subject_id()
	if world_id != 0 and _cab_pose(world_id) != null:
		return _resolved_cab_id(world_id)
	if subject_id != 0 and _cab_pose(subject_id) != null:
		return _resolved_cab_id(subject_id)
	return 0


## The bottom button follows the resolved landscape cab target.
func _open_cab() -> void:
	var target := _landscape_cab_target_id()
	if target != 0:
		set_mode(CAB, target)
	elif _cab_picker.has_choices():
		set_mode(CAB)


func current_vehicle():
	for pose in world.world_state.read_vehicles():
		if pose.id == subject_id: return pose
	var boat = _boat_pose(subject_id)
	if boat != null: return boat
	return _figure_pose(subject_id)


## A sailing boat that can be followed: a boat carried in a hand is not.
func _boat_pose(id: int):
	for boat in world.world_state.read_boats():
		if boat.id == id and not boat.held: return boat
	return null


## A figure still outside, standing, walking or riding in a vehicle or boat.
func _figure_pose(id: int):
	for pose in world.world_state.read_payloads():
		if pose.id == id and _is_figure_pose(pose): return pose
	return null


static func _is_figure_pose(pose) -> bool:
	return pose != null and _is_figure_kind(pose.kind)


static func _is_figure_kind(kind: String) -> bool:
	return not kind.is_empty() and kind != "crate" and not kind in VEHICLE_KINDS


## Whether the followed subject is a boat, which has no speed, turn or auto controls.
func _subject_is_boat() -> bool:
	return mode == CAB and _subject_kind == "boat"


## Whether the followed subject is a figure: driving controls do not apply to it.
func _subject_is_figure() -> bool:
	return mode == CAB and _is_figure_kind(_subject_kind)


## The cab from inside the vehicle; for a boat the view from its stern bench.
func _cab_from_inside() -> bool:
	return mode == CAB and not world.chase_camera


## Everything the picker lists: road and rail vehicles, then the boats that are not carried,
## then the figures outside (standing, walking or riding).
func _picker_poses() -> Array:
	# An untyped copy: the vehicle list is typed and cannot take a boat or a figure.
	var poses: Array = []
	poses.append_array(world.world_state.read_vehicles())
	for boat in world.world_state.read_boats():
		if not boat.held: poses.append(boat)
	for pose in world.world_state.read_payloads():
		if _is_figure_pose(pose): poses.append(pose)
	return poses


func _refresh_cab_picker() -> void:
	_cab_picker.sync(_picker_poses(), subject_id, world._appearance.dark, world.christmas_active())
	_look_reset.dark = world._appearance.dark
	_look_reset.queue_redraw()
	_sync_look_reset_alpha()
	_bird_button.chosen = mode == LANDSCAPE
	_cab_button.chosen = mode == CAB
	_cab_button.modulate.a = 1.0 if _cab_picker.has_choices() else 0.4
	# The pill's right half shows the exact portrait of the cab
	# target a tap will follow (`_landscape_cab_target_id`, the
	# same resolution `_open_cab` uses) - not merely the selector's
	# current subject, which is empty on first entry and stale
	# behind a picked figure. Without any target it falls back to
	# the faded inside-view icon.
	# In the cab the selector solely paints the right half (its
	# portrait over this button's chosen highlight); the cab
	# button keeps its visible/chosen state but paints no content.
	_cab_button.suppress_content = mode == CAB
	var target_btn := _cab_picker._buttons.get(_landscape_cab_target_id()) as CabPicker.ToyButton
	if target_btn != null:
		_cab_button.vehicle_kind = target_btn.vehicle_kind
		_cab_button.vehicle_color = target_btn.vehicle_color
		_cab_button.figure_look = target_btn.figure_look
		_cab_button.figure_christmas = target_btn.figure_christmas
		_cab_button.is_figure = target_btn.is_figure
		_cab_button.icon_name = ""
	else:
		_cab_button.vehicle_kind = ""
		_cab_button.is_figure = false
		_cab_button.icon_name = Icons.VIEW_CAB
	_sync_env_preview()
	for button in [_chase_button, _turn_button, _slower_button, _faster_button, _auto_button, _wheel_button, _bird_button, _cab_button]:
		button.dark = world._appearance.dark
		button.queue_redraw()
	_sync_steering_button()
	_wheel_button.chosen = _free_drive_active()
	if _driving_hud != null: _driving_hud.set_dark(bool(world._appearance.dark))
	_auto_button.chosen = world.vehicle_auto_state(subject_id) == 1
	_auto_button.visible = _slower_button.visible and world.vehicle_auto_state(subject_id) >= 0
	# At either end of the range the speed button fades.
	var level: int = world.vehicle_speed_level(subject_id)
	_slower_button.modulate.a = 0.45 if level == 0 else 1.0
	_faster_button.modulate.a = 0.45 if level == Train.SPEED_STEPS.size() - 1 else 1.0
	# The button shows where it leads: the wheel from behind, the car from inside.
	_chase_button.icon_name = Icons.VIEW_CAB if world.chase_camera else Icons.VIEW_CHASE
	if _subject_is_boat(): _chase_button.tooltip_text = "Pohled z loďky" if world.chase_camera else "Pohled zpoza loďky"
	elif _subject_is_figure(): _chase_button.tooltip_text = "Pohled postavičky" if world.chase_camera else "Pohled za postavičkou"
	else: _chase_button.tooltip_text = "Pohled z kabiny" if world.chase_camera else "Pohled zpoza vozidla"
	_cab_picker.visible = active() and _cab_picker.has_choices() and not _explorer_on() and not _sky_date_bar_open()
	_sync_drive_button()
	if not _cab_picker.visible: _cab_picker.close()
	_resize()


## The reset-look button stays subtly dimmed while the view still
## looks straight ahead and only lights up once the child has
## looked sideways (or up/down).
func _sync_look_reset_alpha() -> void:
	if _look_reset != null:
		_look_reset.modulate.a = 0.55 if _look_yaw == 0.0 and _look_pitch == 0.0 else 1.0


## The Environment button's live "window outside" preview: the
## current scene's season and day phase plus the current sky Moon
## (through the Sky Date bar's cached Moon state). Redraws only
## when the visual signature actually changes (zero idle cost);
## the Moon phase is quantized so flowing time alone does not
## repaint it every frame.
func _sync_env_preview() -> void:
	# Nothing to preview while the button cannot be seen: never
	# poll the lunar state in MAP, while preparing, inside the
	# Planetarium override, or while the button is hidden. The
	# rising-edge sync in `_update_env_panel` catches up at once
	# when it becomes visible again.
	if not active() or preparing or _explorer_on():
		return
	if _env_button == null or not _env_button.visible or world == null:
		return
	var moon: Dictionary = _sky_date_bar._current_moon() if is_instance_valid(_sky_date_bar) else {}
	var moon_phase := float(moon.get("phase", 0.0))
	var waxing := bool(moon.get("waxing", true))
	var sig := "%s|%s|%d|%s" % [str(world.get("_season")), str(world.get("_day_phase")), roundi(moon_phase * 100.0), str(waxing)]
	if sig == _env_visual_sig:
		return
	_env_visual_sig = sig
	_env_button.env_season = str(world.get("_season"))
	_env_button.env_phase = str(world.get("_day_phase"))
	_env_button.env_moon_phase = moon_phase
	_env_button.env_moon_waxing = waxing
	_env_button.dark = world._appearance.dark
	_env_button.queue_redraw()


func _toggle_cab_picker() -> void:
	if not active() or preparing or (world.simulation_paused and not allow_paused_navigation): return
	if _cab_picker.opened:
		_cab_picker.close()
		_sync_quit_on_go_back()
		return
	world._toolbar.close_menus()
	_close_steering_popover()
	_close_env_panel()
	_close_sky_date_bar()
	_refresh_cab_picker()
	_cab_picker.open()
	_sync_quit_on_go_back()


func _toy_button(icon: String, tip: String, action: Callable) -> Button:
	var button := CabPicker.ToyButton.new()
	button.icon_name = icon
	button.tooltip_text = tip
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(48, 48)
	button.pressed.connect(action)
	_controls.add_child(button)
	button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.hide()
	return button


## Quick Environment popover for 3D: an always-visible sun/moon button
## (top right, under the game toolbar) opening the same two rows as the
## 2D Environment menu — day phases with Automaticky, then seasons with
## Auto — drawn with the toolbar's own ToolButtons so icons and the
## full/soft highlights match 2D exactly. Every tap goes through the
## same Main API as 2D, so Zpět/Znovu steps are identical. This replaces
## the Etapa I star panel (its pause/star-style/sky-mode choices live in
## the advanced Obloha panel).
func _build_env_panel() -> void:
	_env_button = CabPicker.ToyButton.new()
	_env_button.icon_name = Icons.ENVIRONMENT
	_env_button.tooltip_text = "Prostředí"
	_env_button.focus_mode = Control.FOCUS_NONE
	_env_button.custom_minimum_size = Vector2(52, 52)
	_env_button.pressed.connect(_toggle_env_panel)
	_env_button.mouse_force_pass_scroll_events = false
	_controls.add_child(_env_button)
	# Routed manually in `_input` like every HUD button (touch included).
	_env_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_env_button.hide()
	_env_panel = PanelContainer.new()
	_env_panel.mouse_force_pass_scroll_events = false
	_env_plate = StyleBoxFlat.new()
	_env_plate.set_corner_radius_all(14)
	_env_plate.set_content_margin_all(12)
	_env_panel.add_theme_stylebox_override("panel", _env_plate)
	_controls.add_child(_env_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	_env_panel.add_child(box)
	# "Teď" (Variant A1): the same full-width live-outside button as
	# the top of the 2D Environment menu, drawn by the shared
	# ToolButton artwork.
	_env_now_button = ToolbarScript.ToolButton.new()
	_env_now_button.action = ToolbarScript.Action.ENVIRONMENT_NOW
	_env_now_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_env_now_button.focus_mode = Control.FOCUS_NONE
	_env_now_button.tooltip_text = "Teď"
	_env_now_button.custom_minimum_size = Vector2(334, 52)
	_env_now_button.set_process(false)
	_env_now_button.pressed.connect(_env_now_pressed)
	if world != null and world.has_method("real_now_preview_info"):
		_env_now_button.now_info_provider = Callable(world, "real_now_preview_info")
		# No preview read at build time (menus closed = zero idle work);
		# the button refreshes on popover open and on its 1 s timer.
	box.add_child(_env_now_button)
	_env_phase_buttons = _env_row(box, "Světlo ve scéně", [ToolbarScript.Action.MORNING, ToolbarScript.Action.DAY, ToolbarScript.Action.EVENING, ToolbarScript.Action.NIGHT, ToolbarScript.Action.DAY_AUTO])
	_env_season_buttons = _env_row(box, "Roční období", [ToolbarScript.Action.SPRING, ToolbarScript.Action.SUMMER, ToolbarScript.Action.AUTUMN, ToolbarScript.Action.WINTER, ToolbarScript.Action.SEASON_AUTO])
	_env_panel.hide()
	_apply_env_appearance()


func _env_row(parent: Container, caption: String, actions: Array) -> Dictionary:
	var label := Label.new()
	label.text = caption
	label.add_theme_font_size_override("font_size", 14)
	parent.add_child(label)
	_env_captions.append(label)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	var buttons: Dictionary = {}
	for action in actions:
		var button := ToolbarScript.ToolButton.new()
		button.action = action
		button.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(62, 58)
		button.pressed.connect(_env_action.bind(action))
		row.add_child(button)
		buttons[action] = button
	return buttons


func _apply_env_appearance() -> void:
	var dark: bool = world._appearance.dark if world != null else false
	_env_dark_cached = dark
	if _env_plate != null:
		_env_plate.bg_color = Color("303d3d") if dark else Color("fff6df")
	for label in _env_captions:
		label.add_theme_color_override("font_color", Color("dce5d2") if dark else Color("4d6343"))
	_env_button.dark = dark
	_env_button.queue_redraw()
	if _env_now_button != null:
		_env_now_button.dark = dark
		_env_now_button.queue_redraw()
	for buttons in [_env_phase_buttons, _env_season_buttons]:
		for button in buttons.values():
			button.dark = dark
			button.queue_redraw()


func _toggle_env_panel() -> void:
	if not active() or preparing: return
	_env_open = not _env_open
	if _env_now_button != null:
		_env_now_button.set_process(_env_open)
	if _env_open:
		_close_steering_popover()
		_close_sky_date_bar()
		_cab_picker.close()
		if _way_arrows != null: _way_arrows.hide_now()
		_env_clock = 1.0
		_update_env_panel(0.0)
		if _env_now_button != null:
			_env_now_button.refresh_now_preview()
	else:
		_env_panel.hide()
	_sync_quit_on_go_back()


func _close_env_panel() -> void:
	if not _env_open: return
	_env_open = false
	if _env_now_button != null:
		_env_now_button.set_process(false)
	_env_panel.hide()
	_env_button.chosen = false
	_env_button.queue_redraw()
	_sync_quit_on_go_back()


## Steering-mode selector (Stage B): the top-bar button and its
## compact 3-icon popover, built once and routed manually like the
## Environment popover. None of these helpers touches the driving
## HUD's pointers: opening, tapping or closing claims only the
## tapping finger and can never cancel held Gas/Brake pedals.
func _build_steering_popover() -> void:
	_steer_button = CabPicker.ToyButton.new()
	_steer_button.icon_name = Icons.STEERING_WHEEL
	_steer_button.tooltip_text = "Režim řízení"
	_steer_button.focus_mode = Control.FOCUS_NONE
	_steer_button.custom_minimum_size = Vector2(52, 52)
	_steer_button.pressed.connect(_toggle_steering_popover)
	_steer_button.mouse_force_pass_scroll_events = false
	_controls.add_child(_steer_button)
	_steer_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_steer_button.hide()
	_assist_button = _toy_button(Icons.DRIVE_ASSIST, "Asistent řízení", _toggle_assist)
	_steer_panel = PanelContainer.new()
	_steer_panel.mouse_force_pass_scroll_events = false
	_steer_plate = StyleBoxFlat.new()
	_steer_plate.set_corner_radius_all(14)
	_steer_plate.set_content_margin_all(10)
	_steer_panel.add_theme_stylebox_override("panel", _steer_plate)
	_controls.add_child(_steer_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_steer_panel.add_child(row)
	var tiles := {
		"wheel": [Icons.STEERING_WHEEL, "Volant"],
		"arrows": [Icons.STEER_ARROWS, "Šipky"],
		"tilt": [Icons.STEER_TILT, "Naklánění"],
	}
	for mode in tiles:
		var tile := CabPicker.ToyButton.new()
		tile.icon_name = tiles[mode][0]
		tile.tooltip_text = tiles[mode][1]
		tile.focus_mode = Control.FOCUS_NONE
		tile.custom_minimum_size = Vector2(58, 58)
		tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.pressed.connect(_select_steering_mode.bind(mode))
		row.add_child(tile)
		_steer_buttons[mode] = tile
	_steer_panel.hide()


func _toggle_steering_popover() -> void:
	if not _free_drive_active() or preparing or _explorer_on(): return
	if _steer_open:
		_close_steering_popover()
		return
	_close_env_panel()
	if is_instance_valid(_cab_picker): _cab_picker.close()
	_steer_open = true
	_resize()
	_sync_steering_button()
	_sync_quit_on_go_back()


func _close_steering_popover() -> void:
	if not _steer_open: return
	_steer_open = false
	if _steer_panel != null: _steer_panel.hide()
	_sync_steering_button()
	_sync_quit_on_go_back()


func _select_steering_mode(mode: String) -> void:
	if mode == "tilt" and _driving_hud != null and not _driving_hud.is_tilt_selectable():
		return
	if world != null and world.has_method("request_free_drive_steering_mode"):
		world.request_free_drive_steering_mode(mode)
	elif _driving_hud != null:
		_driving_hud.set_steering_mode(mode)
	_close_steering_popover()
	_sync_steering_button()


## Button pictogram, tile highlights and the dimmed unsupported tilt
## tile, refreshed only when the shown signature actually changes.
func _sync_steering_button() -> void:
	if _steer_button == null or _driving_hud == null: return
	var dark_theme: bool = world._appearance.dark if world != null else false
	var mode := str(_driving_hud.steering_mode)
	var tilt_ok: bool = _driving_hud.is_tilt_selectable()
	var sig := "%s|%s|%s|%s" % [mode, _steer_open, dark_theme, tilt_ok]
	if sig == _steer_sig: return
	_steer_sig = sig
	_steer_button.icon_name = {"wheel": Icons.STEERING_WHEEL, "arrows": Icons.STEER_ARROWS, "tilt": Icons.STEER_TILT}.get(mode, Icons.STEERING_WHEEL)
	_steer_button.dark = dark_theme
	_steer_button.chosen = _steer_open
	_steer_button.queue_redraw()
	for tile_mode in _steer_buttons:
		var tile: Button = _steer_buttons[tile_mode]
		tile.dark = dark_theme
		tile.chosen = tile_mode == mode
		tile.modulate.a = 0.35 if tile_mode == "tilt" and not tilt_ok else 1.0
		tile.queue_redraw()
	if _steer_plate != null:
		_steer_plate.bg_color = Color("303d3d") if dark_theme else Color("fff6df")
	if _steer_panel != null:
		_steer_panel.visible = _steer_open and _free_drive_active() and not _explorer_on()


func _toggle_assist() -> void:
	if not _free_drive_active() or preparing or _explorer_on(): return
	world.request_free_drive_assist(not world._free_drive.assist_enabled)


## Repainted only when the assistant is switched, starts or stops easing the
## vehicle off, or the theme changes; called every frame.
func _sync_assist_button() -> void:
	if _assist_button == null or world == null or world._free_drive == null: return
	var drive = world._free_drive
	var on: bool = drive.assist_enabled
	var easing: bool = on and drive.active and drive.cue_state == drive.Assist.Cue.YIELD
	var dark_theme: bool = world._appearance.dark
	var sig := int(on) | int(easing) << 1 | int(dark_theme) << 2
	if sig == _assist_sig: return
	_assist_sig = sig
	_assist_button.chosen = on
	_assist_button.easing = easing
	_assist_button.dark = dark_theme
	_assist_button.queue_redraw()


func _env_now_pressed() -> void:
	if world != null and world.has_method("activate_real_now"):
		world.activate_real_now()
	_env_clock = 1.0
	_update_env_panel(0.0)


func _env_action(action: int) -> void:
	if world == null: return
	var phase_of := {ToolbarScript.Action.MORNING: "morning", ToolbarScript.Action.DAY: "day", ToolbarScript.Action.EVENING: "evening", ToolbarScript.Action.NIGHT: "night"}
	var season_of := {ToolbarScript.Action.SPRING: "spring", ToolbarScript.Action.SUMMER: "summer", ToolbarScript.Action.AUTUMN: "autumn", ToolbarScript.Action.WINTER: "winter"}
	if phase_of.has(action):
		if world.has_method("_set_day_phase"): world._set_day_phase(phase_of[action])
	elif action == ToolbarScript.Action.DAY_AUTO:
		if world.has_method("set_day_auto"): world.set_day_auto(not world._day_auto)
	elif season_of.has(action):
		if world.has_method("_set_season"): world._set_season(season_of[action])
	elif action == ToolbarScript.Action.SEASON_AUTO:
		if world.has_method("_set_season_auto"): world._set_season_auto(not world._season_auto)
	_env_clock = 1.0
	_update_env_panel(0.0)


func _explorer_on() -> bool:
	return _explorer != null and _explorer.active


## Drops every pointer tracked by this controller (camera touches,
## mouse drag, tap speculation and the manual HUD claim) plus the cab
## picker's own press. Shared by cancel_input, the picker toggle, and
## the camera-override handoff below.
func _clear_local_input() -> void:
	_touches.clear()
	_drag_mouse = MOUSE_BUTTON_NONE
	_swallowed_touches.clear()
	_swallowed_mouse = MOUSE_BUTTON_NONE
	_tap_possible = false
	_tap_snapshot.clear()
	_hud_pointer = -2
	_hud_button = null
	# Dismissed fingers stay swallowed while Free Drive runs (their
	# drag/release must not leak); clearing happens when it ends.
	if not _free_drive_active():
		_steer_dismiss_pointers.clear()
	_free_keys.clear()
	if _driving_hud != null: _driving_hud.cancel_all()
	if _way_arrows != null: _way_arrows.hide_now()
	if is_instance_valid(_cab_picker): _cab_picker.cancel_pointer()
	if is_instance_valid(_sky_date_bar): _sky_date_bar.cancel_pointer()


## Any open menu surface that owns the screen corners: the Environment
## popover, the cab subject picker, the cinema letterbox and the game
## toolbar's menus. The Sky Explorer entry star stays away from all.
func has_open_popover() -> bool:
	if _steer_open: return true
	if _env_open: return true
	if is_instance_valid(_cab_picker) and _cab_picker.opened: return true
	if world != null and world._cinema: return true
	if world != null and world._toolbar != null and world._toolbar.picker_open(): return true
	return false


## The landscape overview focus (the observer stands below it).
func camera_focus() -> Vector3:
	return _focus


## Value-only copy of exactly the camera state a restore owns and
## puts back: `mode`, `subject_id`, the landscape `focus`, `distance`
## and `yaw`, the cab `look_yaw` and `look_pitch`, the projection
## `camera_fov`, and the game toolbar's `toolbar_visible` and `tool`
## (applied by end_camera_override and restore_camera_snapshot
## respectively). The cab spring angles/velocities and the near/far
## planes are deliberately excluded: restoring snaps the spring to
## the live subject and derives the canonical planes for the
## restored mode (see restore_camera_snapshot).
func capture_camera_snapshot() -> Dictionary:
	var toolbar_visible := true
	var tool: int = ToolbarScript.Action.HAND
	if world != null and world._toolbar != null:
		toolbar_visible = world._toolbar.visible
		tool = world._toolbar.active_tool()
	var snapshot := {
		"mode": mode,
		"subject_id": subject_id,
		"focus": _focus,
		"distance": _distance,
		"yaw": _yaw,
		"look_yaw": _look_yaw,
		"look_pitch": _look_pitch,
		"toolbar_visible": toolbar_visible,
		"tool": tool,
	}
	if view != null and view.camera != null:
		snapshot["camera_fov"] = view.camera.fov
	return snapshot


## Puts a captured snapshot back and snaps the camera onto it. Only
## the fields capture_camera_snapshot owns are restored; the snap
## (`_snap = true`) pulls the cab heading/pitch onto the live,
## possibly moving subject and zeroes the spring velocities, and
## _place_camera derives the canonical near/far planes for the
## restored mode, so neither is snapshot state. A cab subject that
## vanished while the override ran falls back to the overview
## inside _update_camera, exactly as a live cab would.
func restore_camera_snapshot(snapshot: Dictionary) -> void:
	if snapshot.is_empty(): return
	mode = int(snapshot.get("mode", mode))
	subject_id = int(snapshot.get("subject_id", subject_id))
	_focus = snapshot.get("focus", _focus)
	_distance = float(snapshot.get("distance", _distance))
	_yaw = float(snapshot.get("yaw", _yaw))
	_look_yaw = float(snapshot.get("look_yaw", _look_yaw))
	_look_pitch = float(snapshot.get("look_pitch", _look_pitch))
	if view != null and view.camera != null:
		if snapshot.has("camera_fov"): view.camera.fov = float(snapshot["camera_fov"])
	if world != null and world._toolbar != null and snapshot.has("tool"):
		if world._toolbar.active_tool() != int(snapshot["tool"]):
			world._toolbar.set_tool(int(snapshot["tool"]))
	if mode == CAB:
		var followed = current_vehicle()
		if followed != null:
			_subject_kind = followed.kind
			if view != null: view.set_cab_subject(subject_id if _cab_from_inside() else 0)
		else:
			_subject_kind = ""
			if view != null: view.set_cab_subject(0)
	else:
		_subject_kind = ""
		if view != null: view.set_cab_subject(0)
	_snap = true
	_update_camera(0)


## Hands the camera to an override (the Sky Explorer): open menus
## close, every pointer this controller tracked is dropped (its
## release inside the override never reaches _gesture), the game
## toolbar and the whole 3D HUD hide, and Android Back becomes the
## override's own "leave" instead of a quit for the session. The
## simulation below is untouched. Returns the snapshot to hand back
## to end_camera_override.
func begin_camera_override() -> Dictionary:
	if world != null and world._toolbar != null:
		world._toolbar.close_menus()
	if world != null and world._cinema:
		world._stop_cinema()
	_close_steering_popover()
	_close_env_panel()
	_close_sky_date_bar()
	if is_instance_valid(_cab_picker):
		_cab_picker.close()
	var snapshot := capture_camera_snapshot()
	_clear_local_input()
	_claim_quit_on_go_back()
	if world != null and world._toolbar != null:
		world._toolbar.visible = false
	for button in [_look_reset, _bird_button, _cab_button, _chase_button, _turn_button, _slower_button, _faster_button, _auto_button, _wheel_button, _env_button, _steer_button, _assist_button]:
		if button != null: button.hide()
	if _steer_panel != null: _steer_panel.visible = false
	_sync_free_drive_hud()
	# The pill capsule backdrop belongs to the 3D HUD row: it must
	# not linger behind the override (Planetarium/Telescope) until
	# the next resize.
	if _pill_backdrop != null: _pill_backdrop.hide()
	if is_instance_valid(_cab_picker):
		_cab_picker.visible = false
	if _env_panel != null:
		_env_panel.visible = false
	return snapshot


## Takes the camera back from an override. The toolbar visibility
## and the projection FOV always come back (a mode change rebuilds
## the pose itself but never touches the FOV, so a zoomed override
## FOV must not leak into it); with `restore_camera` the captured
## mode, subject and camera parameters come back too. The regular
## refresh then brings the HUD row back exactly as this mode has it.
func end_camera_override(snapshot: Dictionary, restore_camera := true) -> void:
	_close_sky_date_bar()
	_clear_local_input()
	if world != null and world._toolbar != null:
		world._toolbar.visible = bool(snapshot.get("toolbar_visible", true))
	if not snapshot.is_empty() and snapshot.has("camera_fov") and view != null and view.camera != null:
		view.camera.fov = float(snapshot["camera_fov"])
	if restore_camera and not snapshot.is_empty():
		restore_camera_snapshot(snapshot)
	_sync_quit_on_go_back()
	# set_mode would set this, but a plain override return restores
	# the mode directly; _resize re-shows the other buttons, not this one.
	_look_reset.visible = mode == CAB and not _free_drive_chase_locked()
	_refresh_cab_picker()
	_sync_free_drive_hud()
	_resize()
	if restore_camera:
		_update_env_panel(0.0)


## Writes one override camera step: projection and pose land on the
## view camera, and the controller's own pose cache follows, so the
## still-view shortcut in _place_camera keeps working afterwards.
func apply_camera_override(pose: Transform3D, fov_deg: float, near: float, far: float) -> void:
	if view == null or view.camera == null: return
	if view.camera.near != near: view.camera.near = near
	if view.camera.far != far: view.camera.far = far
	if not is_equal_approx(view.camera.fov, fov_deg): view.camera.fov = fov_deg
	if view.camera.global_transform != pose: view.camera.global_transform = pose
	_camera_pose = view.camera.transform
	_camera_pose_set = true


## Main calls this after the Obloha switch flips: snap the sphere now.
func apply_sky_mode() -> void:
	if view == null or view.astronomical_sky == null or view.source == null: return
	view.astronomical_sky.snap_to(view.source)


func _update_env_panel(delta: float) -> void:
	_sync_steering_button()
	_sync_assist_button()
	var show: bool = active() and not preparing and not _explorer_on()
	var became_visible := show and not _env_was_visible
	_env_button.visible = show
	_env_was_visible = show
	if became_visible:
		_sync_env_preview()
	if not show:
		_env_panel.visible = false
		if not preparing: _env_open = false
		return
	if _env_button.chosen != _env_open:
		_env_button.chosen = _env_open
		_env_button.queue_redraw()
	_env_panel.visible = _env_open
	if bool(world._appearance.dark) != _env_dark_cached:
		_apply_env_appearance()
	if not _env_panel.visible:
		return
	_env_clock += delta
	# Refresh at once when the shown state changed (same instant feel as
	# the 2D menu); the throttle only guards unchanged idle frames.
	var shown_state := "%s|%s|%s|%s|%s" % [world._day_phase, world._day_auto, world._season, world._season_auto, world.sky_state.time_mode if world.get("sky_state") != null else ""]
	if _env_clock < 0.25 and shown_state == _env_shown_state:
		return
	_env_clock = 0.0
	_env_shown_state = shown_state
	# Same highlights as the 2D Environment menu: a manual phase/season is
	# fully selected; in automatic day the current phase only glows softly.
	var phase_of := {ToolbarScript.Action.MORNING: "morning", ToolbarScript.Action.DAY: "day", ToolbarScript.Action.EVENING: "evening", ToolbarScript.Action.NIGHT: "night"}
	for action in _env_phase_buttons:
		var button = _env_phase_buttons[action]
		if phase_of.has(action):
			button.selected = not world._day_auto and world._day_phase == phase_of[action]
			button.soft_selected = world._day_auto and world._day_phase == phase_of[action]
		elif action == ToolbarScript.Action.DAY_AUTO:
			button.selected = world._day_auto
		button.queue_redraw()
	var season_of := {ToolbarScript.Action.SPRING: "spring", ToolbarScript.Action.SUMMER: "summer", ToolbarScript.Action.AUTUMN: "autumn", ToolbarScript.Action.WINTER: "winter"}
	var real_now: bool = world.has_method("is_real_now_active") and bool(world.is_real_now_active())
	for action in _env_season_buttons:
		var button = _env_season_buttons[action]
		if season_of.has(action):
			button.selected = world._season == season_of[action] and not world._season_auto and not real_now
			button.soft_selected = real_now and world._season == season_of[action]
		elif action == ToolbarScript.Action.SEASON_AUTO:
			button.selected = world._season_auto
		button.queue_redraw()
	# Lightweight flags only here: the live artwork (Sun/Moon/clock)
	# refreshes through the button's own visibility-gated path — once
	# on popover open, then its single 1 s timer while open.
	if _env_now_button != null:
		if _env_now_button.now_active != real_now:
			_env_now_button.now_active = real_now
			_env_now_button.queue_redraw()


## Third person (behind the vehicle) or from inside the cab; the choice is remembered.
func toggle_chase() -> void:
	world.set_chase_camera(not world.chase_camera)


func apply_chase() -> void:
	if mode != CAB: return
	view.set_cab_subject(subject_id if _cab_from_inside() else 0)
	reset_look()
	_snap = true
	# Arrows on offer stay through the switch; a pending gap or a passed junction does not.
	if _way_arrows != null and _way_arrows.offer.is_empty(): _way_arrows.hide_now()
	_refresh_cab_picker()
	_resize()


func _toggle_auto() -> void:
	if mode != CAB or preparing or _subject_is_figure(): return
	world.request_train_auto(subject_id)
	_refresh_cab_picker()


## Whether a Free Drive session is running in the simulation (the HUD and
## the moved top-left pill follow it; toggling Chase/Cab never ends it).
func _free_drive_active() -> bool:
	return world != null and world.has_method("is_free_drive_active") and world.is_free_drive_active()


## While the child drives by hand, the chase camera stays locked steadily
## behind the vehicle: no look-around orbit and no smoothed lag.
func _free_drive_chase_locked() -> bool:
	return mode == CAB and _free_drive_active() and world != null and world.chase_camera


## Main calls this after a Free Drive start/stop from any surface: the
## driving HUD, the pill row and the normal cab buttons re-layout at once.
func notify_free_drive_changed() -> void:
	if _way_arrows != null: _way_arrows.hide_now()
	_free_chase_arm = INF
	_swallowed_touches.clear()
	_swallowed_mouse = MOUSE_BUTTON_NONE
	if _free_drive_active():
		# Snap straight behind the car even when Chase was already on
		# before the drive started (set_chase_camera then early-returns
		# and apply_chase never runs).
		_look_yaw = 0.0
		_look_pitch = 0.0
		_sync_look_reset_alpha()
		_touches.clear()
		_drag_mouse = MOUSE_BUTTON_NONE
		_tap_possible = false
		_tap_snapshot.clear()
		_snap = true
	_sync_free_drive_hud()
	_sync_quit_on_go_back()
	_refresh_cab_picker()


func _sync_free_drive_hud() -> void:
	var active_now := _free_drive_active()
	if _driving_hud != null:
		if active_now and not _driving_hud.driving_active:
			# Re-apply the saved device preference on every entry (a
			# runtime tilt fallback never overwrote it in Main).
			if world != null and world.get("free_drive_steering_mode") != null:
				_driving_hud.set_tilt_sensitivity(float(world.get("free_drive_tilt_sensitivity")))
				_driving_hud.set_steering_mode(str(world.get("free_drive_steering_mode")))
			_driving_hud.set_active(true, world._free_drive)
		elif not active_now and _driving_hud.driving_active:
			_close_steering_popover()
			_steer_dismiss_pointers.clear()
			_driving_hud.set_active(false)
		_driving_hud.visible = active_now and not _explorer_on()
		_driving_hud.set_dark(bool(world._appearance.dark))
		if _driving_hud.driving_active and world != null:
			# The one suspension condition (pause, modal or lost
			# focus) lives in Main; syncing it every frame — plus the
			# synchronous calls on transitions — makes tilt suspend
			# and resume (with recalibration) exactly once per edge.
			var suspended_now := bool(world.simulation_paused)
			if world.has_method("free_drive_input_suspended"):
				suspended_now = bool(world.call("free_drive_input_suspended"))
			_driving_hud.set_suspended(suspended_now)
			var state = world.world_state
			_driving_hud.show_passenger(state.lift_passenger, PersonOutfits.dress_for(state.season, world.christmas_active()), world.christmas_active())
	_sync_steering_button()
	_sync_assist_button()
	_free_drive_shown = active_now


func _toggle_free_drive() -> void:
	if mode != CAB or preparing: return
	if _free_drive_active():
		world.request_free_drive_stop(false)
	else:
		world.request_free_drive_start(subject_id)
	_refresh_cab_picker()


func _free_drive_horn() -> void:
	var driven = world.free_drive_car() if world.has_method("free_drive_car") else null
	if driven != null: driven.honk()


## PC keys, scoped to the active Free Drive only (never the landscape WASD):
## W/Up gas, S/Down brake-or-reverse, Space brake-only, A/D steer, H horn,
## C chase/cab, Esc exit once open popovers above have had their claim.
func _handle_free_drive_key(event: InputEventKey) -> bool:
	var code := event.physical_keycode
	if code == KEY_ESCAPE:
		if not event.pressed or event.echo: return false
		if world._toolbar.picker_open(): return false
		world.request_free_drive_stop(false)
		_driving_hud.show_key_hints()
		return true
	# Drive keys are tracked per physical key and combined, so releasing W
	# while Up is still held (or A while Left is held) keeps the action.
	if code in [KEY_W, KEY_UP, KEY_S, KEY_DOWN, KEY_SPACE, KEY_A, KEY_LEFT, KEY_D, KEY_RIGHT]:
		if event.pressed: _free_keys[code] = true
		else: _free_keys.erase(code)
		_driving_hud.set_key_gas(_free_keys.has(KEY_W) or _free_keys.has(KEY_UP))
		_driving_hud.set_key_brake(_free_keys.has(KEY_S) or _free_keys.has(KEY_DOWN))
		_driving_hud.set_key_space(_free_keys.has(KEY_SPACE))
		_driving_hud.set_key_steer(_free_keys.has(KEY_A) or _free_keys.has(KEY_LEFT), _free_keys.has(KEY_D) or _free_keys.has(KEY_RIGHT))
		_driving_hud.show_key_hints()
		return true
	match code:
		KEY_H:
			if event.pressed and not event.echo: _free_drive_horn()
		KEY_C:
			if event.pressed and not event.echo: toggle_chase()
		_:
			return false
	_driving_hud.show_key_hints()
	return true


func _change_speed(direction: int) -> void:
	if mode != CAB or preparing or _subject_is_figure(): return
	world.request_vehicle_speed(subject_id, direction)
	_refresh_cab_picker()


func _turn_vehicle() -> void:
	if mode != CAB or preparing or _subject_is_figure(): return
	# Turned round, what lies ahead is no follow-up to the junction shown before: no gap.
	if world.request_vehicle_turn(subject_id) and _way_arrows != null:
		_way_arrows.hide_now()
		refresh_way_arrows()
	_refresh_cab_picker()


func _select_cab(vehicle_id: int) -> void:
	if _free_drive_active() and vehicle_id != subject_id:
		world.request_free_drive_stop(false)
	for pose in world.world_state.read_vehicles():
		if pose.id == vehicle_id and pose.kind in ["car", "bus", RoadKind.TRUCK, "locomotive"]:
			set_mode(CAB, vehicle_id)
			return
	if _boat_pose(vehicle_id) != null:
		set_mode(CAB, vehicle_id)
		return
	if _figure_pose(vehicle_id) != null:
		set_mode(CAB, vehicle_id)
		return
	# A vehicle or figure may disappear while its old button is still under the finger.
	_refresh_cab_picker()


func _sync_drive_button() -> bool:
	var action := ""
	if subject_id != 0 and active() and not preparing and not _subject_is_figure() and not _free_drive_active():
		action = world.vehicle_drive_action(subject_id)
	return _cab_picker.sync_drive(subject_id, action, world._appearance.dark)


func _drive_vehicle(vehicle_id: int, action: String) -> void:
	if not active() or preparing or vehicle_id != subject_id: return
	_cab_picker.close()
	world.request_vehicle_drive(vehicle_id, action)
	_refresh_cab_picker()


## The one place that talks to Main's way facade: an injected provider
## (tests, captures) wins. Empty/false for anything but a live AI road
## vehicle is the facade's own contract.
func _query_vehicle_way(vehicle_id: int) -> Dictionary:
	if way_offer_provider.is_valid():
		var offered = way_offer_provider.call(vehicle_id)
		return offered if offered is Dictionary else {}
	return world.vehicle_way(vehicle_id)


func _request_vehicle_way(vehicle_id: int, node: int, from_key: int, exit_key: int) -> bool:
	if way_request_provider.is_valid():
		return bool(way_request_provider.call(vehicle_id, node, from_key, exit_key))
	return world.request_vehicle_way(vehicle_id, node, from_key, exit_key)


## Arrows show only in the cab/chase view on a followed road vehicle
## or train: never in the landscape or map, while preparing or paused,
## in Free Drive, under the Planetarium/camera override, a modal, or
## any open picker/popover (the bottom row and toolbar have their own
## claims). Boats and figures never reach the provider.
func _way_arrows_eligible() -> bool:
	if mode != CAB or preparing or _explorer_on():
		return false
	if _subject_kind not in RoadKind.ALL and _subject_kind != "locomotive":
		return false
	if _free_drive_active():
		return false
	if world != null and world.simulation_paused:
		return false
	if world != null and world.has_method("has_modal_open") and world.has_modal_open():
		return false
	if has_open_popover() or _sky_date_bar_open() or _atlas_open():
		return false
	if is_instance_valid(_cab_picker) and _cab_picker.opened:
		return false
	return true


## Polls the followed road vehicle at most 10x/s (never every frame,
## never for another vehicle) and hides the arrows at once when they
## stop being eligible. Zero cost while nothing is offered beyond the
## throttled empty answer: the component stays hidden and unrevealed.
func _sync_way_arrows(delta: float) -> void:
	if _way_arrows == null:
		return
	if not _way_arrows_eligible():
		_way_clock = 0.0
		# Faded-out arrows are forgotten too, so no gap follows a pause or a picker.
		if _way_arrows.visible or _way_arrows.pointer != -2 or not _way_arrows.offer.is_empty() or _way_arrows.remembers_junction():
			_way_arrows.hide_now()
		return
	_way_clock -= delta
	if _way_clock > 0.0:
		return
	_way_clock = 0.1
	_refresh_way_offer()


## Reads the offer for the current subject now and hands it (with the
## theme) to the arrows; also the capture/test entry point.
func _refresh_way_offer() -> void:
	if _way_arrows == null or not _way_arrows_eligible():
		return
	_way_clock = 0.1
	_way_arrows.set_offer(_query_vehicle_way(subject_id), bool(world._appearance.dark) if world != null else false)


func refresh_way_arrows() -> void:
	_way_clock = 0.0
	_refresh_way_offer()


func _on_way_chosen(node: int, from_key: int, exit_key: int) -> void:
	if _request_vehicle_way(subject_id, node, from_key, exit_key):
		_refresh_way_offer()


## Rects the arrows must never cover: the toolbar band, the always
## visible Environment button and the sky entry star under it. The
## bottom HUD row is handed over separately as `_hud_bottom_top`.
func _way_blocked_rects(size: Vector2) -> Array:
	var blocked: Array = []
	if show_game_toolbar and world != null and world._toolbar != null and world._toolbar.visible:
		var home: Rect2 = world._toolbar.home_rect()
		if home.size.x > 0.0:
			blocked.append(Rect2(0.0, 0.0, size.x, home.end.y))
	var env_rect := _way_env_rect()
	if env_rect.size.x > 0.0:
		blocked.append(env_rect)
	var entry := _way_entry_rect()
	if entry.size.x > 0.0:
		blocked.append(entry)
	return blocked


## The Environment button rect while it shows, else empty. Read
## every frame by `_sync_way_blocked` (a value copy, no allocation).
func _way_env_rect() -> Rect2:
	if _env_button != null and _env_button.visible:
		return _env_button.get_global_rect()
	return Rect2()


## The sky entry star rect while it shows, else empty.
func _way_entry_rect() -> Rect2:
	if _explorer != null and _explorer._entry_visible:
		return _explorer.entry_rect()
	return Rect2()


## The entry star appears and moves without any resize (its
## `refresh_entry` flips `_entry_visible` per frame in `_process`),
## and the Environment button can move with it: when either rect
## differs from the one the arrows were last laid out with, hand
## the arrows the fresh blocked rects. Only on change: an unchanged
## frame builds no array and touches no plate.
func _sync_way_blocked() -> void:
	if _way_arrows == null or _way_layout_size.x <= 0.0:
		return
	var env_rect := _way_env_rect()
	var entry_rect := _way_entry_rect()
	if _way_blocked_seen and env_rect == _way_blocked_env_rect and entry_rect == _way_blocked_entry_rect:
		return
	_way_blocked_env_rect = env_rect
	_way_blocked_entry_rect = entry_rect
	_way_blocked_seen = true
	_way_arrows.layout(_way_layout_size, _way_layout_scale, _hud_bottom_top, _way_blocked_rects(_way_layout_size))


func _process(delta: float) -> void:
	# Every frame, not only on drive toggles: the unified suspension
	# condition (pause/modal/focus) must reach the HUD the frame a
	# modal closes or focus returns, resuming tilt with recalibration.
	var drive_toggled := _free_drive_active() != _free_drive_shown
	_sync_free_drive_hud()
	if drive_toggled:
		_sync_quit_on_go_back()
		_refresh_cab_picker()
	_update_env_panel(delta)
	_env_preview_clock += delta
	if _env_preview_clock >= 1.0:
		_env_preview_clock = 0.0
		_sync_env_preview()
	if _explorer != null: _explorer.refresh_entry()
	if is_instance_valid(_sky_date_bar): _sky_date_bar.refresh_entry()
	_sync_way_blocked()
	_sync_way_arrows(delta)
	if mode == MAP or preparing:
		_windscreen.sync(null)
		return
	# Season changes can also need new masks. Keep the old picture under the
	# preparation notice while that work is spread over frames.
	if not synchronous_preparation and (view.painted_shadows or view.hybrid_shadows or view.model_lod_enabled) and view._geometry_dirty and view.needs_build(world.world_state):
		_prepare(mode, subject_id)
		return
	var started := Time.get_ticks_usec()
	Probe.begin("controller.process")
	view.sync(delta)
	view.update_live(delta, world.simulation_paused)
	Probe.begin("controller.camera")
	var subject = view.pose_for(subject_id) if mode == CAB else null
	_update_camera(delta, subject)
	_windscreen.sync(subject if view._cab_subject != 0 and subject is View.State.VehiclePose else null, world._day_phase)
	Probe.end()
	if _sync_drive_button(): _refresh_cab_picker()
	if frame_guard_enabled:
		frame_guard.budget_ms = guard_budget()
		frame_guard.frame_floor_ms = 1000.0 / Engine.max_fps if Engine.max_fps > 0 else 0.0
		frame_guard.feed(delta * 1000.0, Time.get_ticks_msec())
	_refresh_factor()
	if _cab_picker.dark != world._appearance.dark: _refresh_cab_picker()
	if world.simulation_paused and not allow_paused_navigation: _cab_picker.close()
	if _cab_picker.opened:
		_picker_clock += delta
		if _picker_clock >= 0.25:
			_picker_clock = 0
			_refresh_cab_picker()
	else: _picker_clock = 0
	Probe.end()
	last_sync_ms = (Time.get_ticks_usec() - started) / 1000.0


func _update_camera(delta: float, vehicle = null) -> void:
	if mode == MAP: return
	# Sky Explorer owns the camera while active; the shared finish
	# (model LOD, spatial snow) still runs around its pose.
	if _explorer_on():
		_explorer.update_camera(delta)
		view.follow_ground(view.camera.position)
		_finish_camera(delta)
		return
	if mode == CAB:
		if vehicle == null: vehicle = current_vehicle()
		if vehicle == null:
			# The followed vehicle or figure left the world: fall back to the overview.
			set_mode(LANDSCAPE)
			return
		# The still frame of the chassis. The driven body squats and leans only in its
		# model (`WorldView.sprung`), so neither Chase nor Cab ever rocks the horizon.
		var frame: Transform3D = view.pose_frame(vehicle)
		view.follow_ground(frame.origin)
		var figure := _is_figure_pose(vehicle)
		var pitch := asin(clampf(frame.basis.x.y, -1, 1))
		# A figure's frame is already its facing; a vehicle keeps its 2D rotation and
		# may look ahead along its road or rail.
		var target_angle: float = atan2(frame.basis.x.z, frame.basis.x.x) if figure else vehicle.transform.get_rotation()
		if _snap:
			_cab_angle = target_angle
			_cab_pitch = pitch
			_cab_angle_velocity = 0.0
			_cab_pitch_velocity = 0.0
		else:
			var target: float = target_angle
			var response: float = cab_turn_response
			if not figure:
				var ahead: float = world.world_state.read_heading_ahead(vehicle.id, cab_look_ahead)
				if not is_nan(ahead):
					target = ahead
					response = cab_look_ahead_response
			var heading := _spring(_cab_angle, target, _cab_angle_velocity, delta, true, response)
			_cab_angle = heading.x
			_cab_angle_velocity = heading.y
			var tilt := _spring(_cab_pitch, pitch, _cab_pitch_velocity, delta, false, cab_turn_response)
			_cab_pitch = tilt.x
			_cab_pitch_velocity = tilt.y
		var yaw := _cab_angle + _look_yaw
		var elevation := clampf(_cab_pitch + _look_pitch, deg_to_rad(-80), deg_to_rad(80))
		var forward := Vector3(cos(yaw) * cos(elevation), sin(elevation), sin(yaw) * cos(elevation))
		if world.chase_camera:
			# Follow the orientation smoothly: rail joints, bends and sudden turns of a
			# walking figure would otherwise jerk the view. The camera swings like an arm.
			var target := frame.basis.get_rotation_quaternion()
			if _snap or chase_turn_rate <= 0.0 or _free_drive_chase_locked(): _chase_rotation = target
			else: _chase_rotation = _chase_rotation.slerp(target, 1.0 - exp(-delta * chase_turn_rate))
			var chase_basis := Basis(_chase_rotation)
			if figure:
				# Close and low behind the figure, still above its head. Looking around
				# orbits it and is reset by the same forward button as in a vehicle.
				var orbit_forward: Vector3 = chase_basis * Vector3(cos(_look_yaw), 0, sin(_look_yaw))
				var lift := clampf(deg_to_rad(10) + _look_pitch, deg_to_rad(-30), deg_to_rad(70))
				var back: float = FIGURE_CHASE_DISTANCE
				var desired_position: Vector3 = frame.origin - orbit_forward * back * cos(lift) + Vector3.UP * (FIGURE_CHASE_HEIGHT + back * sin(lift) * 0.45)
				var aim: Vector3 = frame.origin + Vector3.UP * FIGURE_CHASE_AIM_HEIGHT + orbit_forward * 0.55
				_place_camera(desired_position, aim, Vector3.UP, CAB_NEAR, 250.0)
			else:
				var kind: String = vehicle.kind
				var back := CHASE_DISTANCE.get(kind, 2.5) as float
				var height := CHASE_HEIGHT.get(kind, 0.6) as float
				# Bring the camera down and into the same clear strip as the boat
				# before either end of the chase view can reach a bridge.
				var under := 0.0
				if kind == "boat":
					var reach := back / View.SCALE
					under = 1.0 - smoothstep(reach, reach + 35.0, vehicle.deck_distance)
					back = lerpf(back, 1.55, under)
				var pivot: Vector3 = frame.origin + chase_basis * Vector3(0, height * 0.45, 0)
				# Under a bridge the look-around eases back to straight behind the stern.
				var orbit := lerp_angle(_look_yaw, 0.0, under)
				var orbit_forward: Vector3 = chase_basis * Vector3(cos(orbit), 0, sin(orbit))
				var lift := deg_to_rad(18) + _look_pitch
				# A boat's camera never sinks below the lake: at a low lift it would sit under the surface.
				if kind == "boat": lift = maxf(lift, deg_to_rad(5))
				# Clear following wagon roofs even where the ramp bends below the nose.
				var desired_position: Vector3 = pivot - orbit_forward * back * cos(lift) + chase_basis.y * (back * sin(lift) + height)
				# Leave room for the route ahead instead of centring the locomotive.
				var aim: Vector3 = pivot + orbit_forward * back * 0.5 - chase_basis.y * CHASE_AIM_DROP.get(kind, 0.0)
				desired_position.y = lerpf(desired_position.y, 0.19, under)
				aim.y = lerpf(aim.y, 0.15, under)
				if kind in RoadKind.ALL and _free_drive_shown:
					desired_position.y = maxf(desired_position.y, CAB_NEAR + 0.02)
					desired_position = _protect_free_chase(pivot, desired_position, delta)
				_place_camera(desired_position, aim, chase_basis.y, CAB_NEAR, 250.0)
		else:
			_free_chase_arm = INF
			if figure:
				var desired_position := view.figure_eye_position(vehicle, frame)
				_place_camera(desired_position, desired_position + forward, Vector3.UP, CAB_NEAR, 250.0)
			else:
				var eye := 1.25 if vehicle.kind == "locomotive" else (1.1 if vehicle.kind in RoadKind.LONG else (0.34 if view.model_lod_enabled else 0.72))
				var desired_position: Vector3 = frame.origin + Vector3.UP * eye
				if vehicle.kind == "boat":
					# The eye sits on the stern bench and sinks before any part of the hull
					# can reach a deck, so it never meets a bridge (and never the water).
					var under := 1.0 - smoothstep(0.0, 35.0, vehicle.deck_distance)
					desired_position = frame * Vector3(BOAT_EYE.x, lerpf(BOAT_EYE.y, BOAT_EYE_UNDER, under), BOAT_EYE.z)
				_place_camera(desired_position, desired_position + forward, Vector3.UP, CAB_NEAR, 250.0)
		view.set_detail_zoom(0.0)
	else:
		var axes := Vector2.ZERO
		if Input.is_physical_key_pressed(KEY_W): axes.y -= 1
		if Input.is_physical_key_pressed(KEY_S): axes.y += 1
		if Input.is_physical_key_pressed(KEY_A): axes.x -= 1
		if Input.is_physical_key_pressed(KEY_D): axes.x += 1
		_focus += (Vector3(cos(_yaw), 0, -sin(_yaw)) * axes.x + Vector3(sin(_yaw), 0, cos(_yaw)) * axes.y) * delta * _distance * 0.5
		var desired_position: Vector3 = _focus + Vector3(sin(_yaw), landscape_lift, cos(_yaw)) * _distance
		_place_overview(desired_position)
		view.set_detail_zoom(_distance)
	_finish_camera(delta)


## Outside the layout the top corners see the most distant ground. Cover
## them at any yaw and aspect, including when the old far plane would clip
## the ground first. Ease across the plate's empty border so the full
## margin is available as soon as the focus crosses its edge.
func _place_overview(eye: Vector3) -> void:
	var far := maxf(250.0, _distance * 3.0)
	var margin := View.GROUND_MARGIN
	var center := Vector2(_focus.x, _focus.z)
	var interior := view.ground_plate_metres().grow(-View.GROUND_MARGIN)
	var outside := center.distance_to(center.clamp(interior.position, interior.end))
	if outside > 0.0:
		var blend := smoothstep(0.0, View.GROUND_MARGIN, outside)
		var local_ray := view.camera.project_local_ray_normal(Vector2.ZERO)
		var ray := Basis.looking_at(_focus - eye, Vector3.UP) * local_ray
		# A low-angle sky capture may look above the horizon.
		var reach := (eye.y + 0.02) / -ray.y if ray.y < -0.01 else far / -local_ray.z
		var radius := (eye + ray * reach).distance_to(_focus)
		far = lerpf(far, maxf(far, -local_ray.z * reach + 1.0), blend)
		margin = lerpf(margin, maxf(_distance, radius - View.HORIZON_OFFSETS[-1] + 1.0), blend)
	_place_camera(eye, _focus, Vector3.UP, LANDSCAPE_NEAR, far)
	view.follow_ground(_focus, margin)


## Shared tail of every camera step: LOD follows the written pose
## and the spatial snow follows the camera (also under the Sky
## Explorer's own pose).
func _finish_camera(delta: float) -> void:
	if view.model_lod_enabled and not view.build_running:
		Probe.begin("controller.model_lod")
		view.model_lod.update(get_viewport().get_visible_rect().size.y, _snap)
		Probe.end()
	Probe.begin("controller.snow")
	world._weather_effects.sync_spatial_snow(view.camera, delta)
	Probe.end()
	_snap = false


## Immediate pull-in, eased release. At an extreme corner use the clear
## space above the car instead of extending the arm through the obstruction.
func _protect_free_chase(pivot: Vector3, desired: Vector3, delta: float) -> Vector3:
	var drive = world._free_drive
	drive.ensure_obstacles()
	var arm := desired - pivot
	var length := arm.length()
	if length < 0.00001: return desired
	var limit: float = drive.obstacles.camera_fraction(pivot, desired, CAB_NEAR) * length
	if limit <= _free_chase_arm:
		_free_chase_arm = limit
	else:
		_free_chase_arm = lerpf(_free_chase_arm, limit, 1.0 - exp(-delta * FREE_CHASE_RELEASE))
	var position := pivot + arm * (_free_chase_arm / length)
	if _free_chase_arm >= FREE_CHASE_MIN_ARM: return position
	var lift := FREE_CHASE_LIFT * (1.0 - _free_chase_arm / FREE_CHASE_MIN_ARM)
	var raised := position + Vector3.UP * lift
	var open: float = drive.obstacles.camera_fraction(pivot, raised, CAB_NEAR)
	if open >= 1.0: return raised
	var vertical := pivot + Vector3.UP * FREE_CHASE_LIFT
	var above: float = drive.obstacles.camera_fraction(pivot, vertical, CAB_NEAR)
	return pivot.lerp(vertical, above)


## Moves the camera only when its pose really changes; a still view just keeps
## the existing transform. Near and far are cheap scalar assignments.
func _place_camera(position: Vector3, target: Vector3, up: Vector3, near: float, far: float) -> void:
	if view.camera.near != near: view.camera.near = near
	if view.camera.far != far: view.camera.far = far
	# Skip only when the camera still holds exactly the pose we last wrote and
	# the wanted pose did not change; an external camera move is always applied.
	var wanted := Transform3D(Basis.looking_at(target - position, up), position)
	if _camera_pose_set and view.camera.transform == _camera_pose and wanted == _camera_pose: return
	view.camera.position = position
	view.camera.look_at(target, up)
	_camera_pose = view.camera.transform
	_camera_pose_set = true


## One step of a critically damped spring pulling `value` to `target`
## (exact for any step length). Returns (value, velocity). An angle takes the
## short way round.
func _spring(value: float, target: float, velocity: float, delta: float, angle: bool, omega: float) -> Vector2:
	var error := angle_difference(target, value) if angle else value - target
	var decay := exp(-omega * delta)
	var impulse := (velocity + omega * error) * delta
	var new_error := (error + impulse) * decay
	var new_velocity := (velocity - omega * impulse) * decay
	return Vector2(wrapf(target + new_error, -PI, PI) if angle else target + new_error, new_velocity)


func reset_look() -> void:
	_look_yaw = 0.0
	_look_pitch = 0.0
	_sync_look_reset_alpha()
	_touches.clear()
	_tap_possible = false
	_tap_snapshot.clear()
	_drag_mouse = MOUSE_BUTTON_NONE
	_swallowed_touches.clear()
	_swallowed_mouse = MOUSE_BUTTON_NONE
	_hud_pointer = -2
	_hud_button = null
	if mode == CAB: _update_camera(0)


## Fit the child's construction, as on the map, without changing the overview's yaw.
## Eight corners include room above the ground for roofs, bridges and tree crowns.
func focus_railway() -> void:
	if mode != LANDSCAPE: return
	_cab_picker.close()
	reset_look()
	world._follow = null
	var bounds: Rect2 = world._scene_bounds(not world._landscape.generated, true)
	if not bounds.has_area(): bounds = Rect2(-240, -160, 480, 320)
	_focus = View.point(bounds.get_center(), 2.25)
	_distance = 6.0
	_update_camera(0)
	var size := get_viewport().get_visible_rect().size
	var scale := maxf(1.0, size.x / maxf(1, get_window().size.x))
	var top: float = world._toolbar.home_rect().end.y + 16 * scale if show_game_toolbar else 16 * scale
	var bottom: float = (_hud_bottom_top - 16 * scale) if _hud_bottom_top > 0.0 else size.y - 16 * scale
	# Use a centred rectangle wholly inside the free screen; even a rotated long
	# railway stays clear of the top controls and the bottom vehicle selector.
	var half_width := maxf(1, size.x * 0.5 - 16 * scale)
	var half_height := maxf(1, minf(size.y * 0.5 - top, bottom - size.y * 0.5))
	var projection: Projection = view.camera.get_camera_projection()
	var slope_x := half_width / (size.x * 0.5 * projection.x.x)
	var slope_y := half_height / (size.y * 0.5 * projection.y.y)
	var inverse: Basis = view.camera.basis.inverse()
	var length := 6.0 * Vector3(0, 0.85, 1).length()
	for x in [bounds.position.x, bounds.end.x]:
		for z in [bounds.position.y, bounds.end.y]:
			for height in [0.0, 4.5]:
				var local: Vector3 = inverse * (View.point(Vector2(x, z), height) - _focus)
				length = maxf(length, local.z + maxf(absf(local.x) / slope_x, absf(local.y) / slope_y))
	_distance = length / Vector3(0, 0.85, 1).length() * 1.04
	_distance_limit = maxf(150.0, _distance * 2.0)
	note_motion()
	_update_camera(0)
	if world._crash_reports != null: world._crash_reports.camera_changed()


func _input(event: InputEvent) -> void:
	if mode == MAP or preparing: return
	# A modal panel (Obloha, Zvuk, Aktualizace, Hlášení chyb) owns every
	# event: the camera, the picker and the HUD must not see them at all.
	if world.has_method("has_modal_open") and world.has_modal_open():
		cancel_input(false)
		return
	# Pausing and resuming, the toolbar and its menus stay with the game.
	if not allow_paused_navigation and (world.simulation_paused or not world._resume_pointers.is_empty()):
		cancel_input(true)
		return
	# A fresh press reusing a pointer index whose release was lost (cancelled
	# by the OS, delivered outside) must not inherit the old claim: clear
	# that index from the driving controls and the camera touches first,
	# whatever this press turns out to hit. Other fingers keep their claims.
	if (event is InputEventScreenTouch and event.pressed and not event.canceled) or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed):
		var fresh_pointer: int = event.index if event is InputEventScreenTouch else -1
		if _driving_hud != null: _driving_hud.clear_pointer(fresh_pointer)
		if _touches.has(fresh_pointer):
			_touches.erase(fresh_pointer)
			_tap_possible = false
			_tap_snapshot.clear()
		_swallowed_touches.erase(fresh_pointer)
		if _hud_pointer == fresh_pointer:
			_hud_pointer = -2
			_hud_button = null
		_steer_dismiss_pointers.erase(fresh_pointer)
		if _way_arrows != null: _way_arrows.clear_pointer(fresh_pointer)
	# The finger that dismissed the steering popover from outside
	# stays swallowed here until it lifts: its press already closed
	# the popover, so its drags and release must never leak onward.
	if not _steer_dismiss_pointers.is_empty():
		var dismiss_pointer := -2
		var dismiss_released := false
		var dismiss_drag := false
		if event is InputEventScreenTouch:
			dismiss_pointer = event.index
			dismiss_released = not event.pressed
		elif event is InputEventScreenDrag:
			dismiss_pointer = event.index
			dismiss_drag = true
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			dismiss_pointer = -1
			dismiss_released = not event.pressed
		elif event is InputEventMouseMotion:
			dismiss_pointer = -1
			dismiss_drag = true
		if dismiss_pointer != -2 and _steer_dismiss_pointers.has(dismiss_pointer) and (dismiss_released or dismiss_drag):
			if dismiss_released:
				_steer_dismiss_pointers.erase(dismiss_pointer)
			get_viewport().set_input_as_handled()
			return
	# Sky Explorer active (IV-C): it owns every gesture in the mode -
	# the toolbar is hidden then, so nothing else may claim the sky.
	# Behind the modal/pause locks above. The inactive entry star is
	# offered the event only further down, after the open popovers
	# (toolbar menus, cab picker, environment) had their claim, so
	# the star can never steal a tap meant for a menu (review P1 #3).
	# The two Planetarium cards are mutually exclusive: whichever
	# one is open owns its taps first (an open Sky Date card before
	# the explorer leaves; an open Atlas shelf before the Sky Date
	# entry peeking near its Telescope button). With both closed,
	# the Sky Date entry claims its tap here.
	if is_instance_valid(_sky_date_bar) and _sky_date_bar.opened and _sky_date_bar.handle(event):
		get_viewport().set_input_as_handled()
		return
	if is_instance_valid(_atlas_panel) and _atlas_panel.handle(event):
		get_viewport().set_input_as_handled()
		return
	if is_instance_valid(_sky_date_bar) and _sky_date_bar.handle(event):
		get_viewport().set_input_as_handled()
		return
	if _explorer_on() and _explorer.handle_input(event):
		get_viewport().set_input_as_handled()
		return
	# A press that belongs to the game toolbar (or to the Environment button
	# area underneath its open menu) stays with Main's toolbar routing.
	if (event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT)) and event.pressed and not (event is InputEventScreenTouch and event.canceled):
		var toolbar_point: Vector2 = event.position
		var under_menu: bool = world._toolbar.picker_open() and _env_button != null and _env_button.visible and _env_button.get_global_rect().has_point(toolbar_point)
		if world._toolbar.contains(toolbar_point) or under_menu:
			if _cab_picker.opened: _cab_picker.close()
			_close_steering_popover()
			_close_env_panel()
			_close_sky_date_bar()
			cancel_input(false)
			return
	# A same-finger press the 3D view claims (picker, HUD, camera) whose
	# earlier toolbar-owned press in Main lost its release: drop the stale
	# Main record first, or it would pinch every later toolbar tap.
	if event is InputEventScreenTouch and event.pressed and world.has_method("_drop_stale_touch"):
		world.call("_drop_stale_touch", event.index)
	if _cab_picker.handle(event):
		get_viewport().set_input_as_handled()
		return
	if _cab_picker.opened:
		if event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
			_cab_picker.close()
			get_viewport().set_input_as_handled()
		return
	# Steering popover (Free Drive): Escape or a press outside it (and
	# outside its button) closes it whole, claiming only that finger;
	# presses inside fall through to the mode tiles below. Closing
	# never cancels the driving HUD, so held pedals keep rolling.
	if _steer_open and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		_close_steering_popover()
		get_viewport().set_input_as_handled()
		return
	if _steer_open and (event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT)) and event.pressed:
		var steer_point: Vector2 = event.position
		if not _steer_panel.get_global_rect().has_point(steer_point) and not (_steer_button.visible and _steer_button.get_global_rect().has_point(steer_point)):
			_close_steering_popover()
			_steer_dismiss_pointers[event.index if event is InputEventScreenTouch else -1] = true
			if not world._toolbar.contains(steer_point):
				get_viewport().set_input_as_handled()
				return
	# Environment popover: Escape or a press outside it closes it whole, so
	# the tap never reaches the camera; presses inside fall through to its
	# buttons (_blocked keeps them off the camera). A press on the game
	# toolbar only closes the popover and stays with the toolbar.
	if _env_open and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		_close_env_panel()
		get_viewport().set_input_as_handled()
		return
	if _env_open and (event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT)) and event.pressed:
		var point: Vector2 = event.position
		if not _env_panel.get_global_rect().has_point(point) and not (_env_button.visible and _env_button.get_global_rect().has_point(point)):
			_close_env_panel()
			if not world._toolbar.contains(point):
				get_viewport().set_input_as_handled()
				return
	# Free Drive: its pointers (wheel, pedals, exit) and scoped keys claim
	# before the ordinary HUD buttons, the planetarium entry star and the
	# camera, but only behind the modal/pause locks, the planetarium
	# surfaces, toolbar hits and any open cab-picker shelf or Environment
	# popover handled above. Esc here exits the drive (popovers first);
	# outside Free Drive the generic Esc-to-MAP below still applies.
	if _free_drive_active() and _driving_hud != null and not _explorer_on():
		if event is InputEventKey:
			if _handle_free_drive_key(event):
				get_viewport().set_input_as_handled()
				return
		elif _driving_hud.handle(event):
			get_viewport().set_input_as_handled()
			return
	# The Sky Explorer entry star (inactive): only reached when no
	# popover above claimed the event (review P1 #3).
	if _explorer != null and _explorer.handle_input(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		if world._toolbar.picker_open(): return  # Main closes the menu instead.
		set_mode(MAP)
		get_viewport().set_input_as_handled()
		return
	# Way arrows claim their own pointer behind every popover and the
	# sky entry star, before the HUD buttons and the camera gesture:
	# a press on an arrow never turns the camera, a second finger
	# elsewhere still falls through to the gesture below.
	if _way_arrows != null and _way_arrows.handle(event):
		get_viewport().set_input_as_handled()
		return
	if _handle_hud_button(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenDrag or event is InputEventScreenTouch or event is InputEventMouseButton or event is InputEventKey or (event is InputEventMouseMotion and event.button_mask != 0): note_motion()
	if _gesture(event): get_viewport().set_input_as_handled()


## The 3D HUD buttons (look, chase, turn, speed, auto, bird/cab, Environment
## and the popover rows) are routed here for touch and mouse alike: with
## touch-to-mouse emulation off a GUI Button never fires on a touch. A press
## claims the pointer; the release over the same button emits `pressed`.
func _handle_hud_button(event: InputEvent) -> bool:
	if event.device == InputEvent.DEVICE_ID_EMULATION: return false
	if event is InputEventMouseMotion and _wheel_button.visible and _hud_button == null:
		_wheel_button.accent_state = BaseButton.DRAW_HOVER if _wheel_button.get_global_rect().has_point(event.position) else BaseButton.DRAW_NORMAL
	var pointer := -2
	var pressed := false
	var canceled := false
	var point := Vector2.ZERO
	if event is InputEventScreenTouch:
		pointer = event.index
		pressed = event.pressed
		canceled = event.canceled
		point = event.position
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		pointer = -1
		pressed = event.pressed
		point = event.position
	else:
		return false
	if pressed:
		if canceled: return false
		var button := _hud_button_at(point)
		if button == null:
			if _hud_pointer == pointer:
				_hud_pointer = -2
				_hud_button = null
			return false
		# A fresh press steals the claim from a stuck earlier pointer.
		_hud_pointer = pointer
		_hud_button = button
		return true
	if _hud_pointer != pointer: return false
	var button := _hud_button
	_hud_pointer = -2
	_hud_button = null
	if not canceled and is_instance_valid(button) and button.is_visible_in_tree() and button.get_global_rect().has_point(point):
		button.pressed.emit()
	return true


func _hud_buttons() -> Array:
	# The Environment popover draws above the HUD row, so it routes first.
	var buttons: Array = []
	if _steer_open:
		buttons.append_array(_steer_buttons.values())
	if _env_open:
		if _env_now_button != null:
			buttons.append(_env_now_button)
		buttons.append_array(_env_phase_buttons.values())
		buttons.append_array(_env_season_buttons.values())
	buttons.append_array([_look_reset, _chase_button, _turn_button, _slower_button, _faster_button, _auto_button, _wheel_button, _bird_button, _cab_button, _env_button, _steer_button, _assist_button])
	return buttons


func _hud_button_at(point: Vector2) -> Button:
	if _steer_open and _steer_panel != null and _steer_panel.visible and _steer_panel.get_global_rect().has_point(point):
		for button in _steer_buttons.values():
			if button.is_visible_in_tree() and button.get_global_rect().has_point(point): return button
		return null
	if _env_open and _env_panel.visible and _env_panel.get_global_rect().has_point(point):
		# Inside the popover: only its own buttons route; the covered HUD
		# row underneath must not activate through it.
		var panel_buttons: Array = []
		if _env_now_button != null:
			panel_buttons.append(_env_now_button)
		panel_buttons.append_array(_env_phase_buttons.values())
		panel_buttons.append_array(_env_season_buttons.values())
		for button in panel_buttons:
			if button.is_visible_in_tree() and button.get_global_rect().has_point(point): return button
		return null
	for button in _hud_buttons():
		if button != null and button.is_visible_in_tree() and button.get_global_rect().has_point(point): return button
	return null


func _gesture(event: InputEvent) -> bool:
	# Native touch owns its gesture; its emulated mouse must not act twice.
	if event.device == InputEvent.DEVICE_ID_EMULATION: return false
	if _free_drive_chase_locked():
		# The camera stays locked behind the driven vehicle: empty-sky
		# touches and mouse drags never look around, yet they are still
		# consumed here so they never leak through to the 2D map. Only
		# pointers this branch actually claimed are swallowed through
		# their drag and release (`_swallowed_touches`/`_swallowed_mouse`,
		# never `_touches`/`_drag_mouse`): a press that started on the
		# toolbar or another blocked surface keeps its drag and release
		# for `Main`, even when it ends over empty sky. The mouse wheel
		# is always swallowed in 3D, as in the normal path below.
		if event is InputEventScreenTouch:
			if event.pressed and not event.canceled:
				if _blocked(event.position): return false
				_swallowed_touches[event.index] = true
				return true
			if _swallowed_touches.has(event.index):
				_swallowed_touches.erase(event.index)
				return true
			return false
		if event is InputEventScreenDrag:
			return _swallowed_touches.has(event.index)
		if event is InputEventMouseButton:
			if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				# Even with the camera locked, the wheel over an open
				# toolbar menu panel scrolls the panel (as in 2D).
				if not event.shift_pressed and world._toolbar.wheel_scroll_at(event.position, (-72.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 72.0) * event.factor): return true
				return true
			if event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
				if event.pressed:
					if _blocked(event.position): return false
					if _swallowed_mouse == MOUSE_BUTTON_NONE: _swallowed_mouse = event.button_index
					return true
				if _swallowed_mouse == event.button_index:
					_swallowed_mouse = MOUSE_BUTTON_NONE
					return true
				return false
			return false
		if event is InputEventMouseMotion and _swallowed_mouse != MOUSE_BUTTON_NONE:
			if not event.button_mask & (1 << (_swallowed_mouse - 1)):
				_swallowed_mouse = MOUSE_BUTTON_NONE
				return false
			return true
		return false
	if event is InputEventScreenTouch:
		if event.pressed and not event.canceled:
			if _blocked(event.position): return false
			if _touches.has(event.index):
				_touches.erase(event.index)
				_tap_possible = false
				_tap_snapshot.clear()
			if mode == CAB and not _touches.is_empty(): return true
			_touches[event.index] = event.position
			if _touches.size() == 1:
				_tap_start = event.position
				_tap_possible = mode == LANDSCAPE
				_capture_tap(event.position)
			else:
				_tap_possible = false
				_tap_snapshot.clear()
			return true
		if not _touches.has(event.index): return false
		_touches.erase(event.index)
		if _touches.is_empty():
			var select: bool = _tap_possible and not event.canceled and _tap_start.distance_to(event.position) <= 8
			_tap_possible = false
			if select: _pick_cab(event.position)
			_tap_snapshot.clear()
		return true
	if event is InputEventScreenDrag:
		if not _touches.has(event.index): return false
		if event.position.distance_to(_tap_start) > 8:
			_tap_possible = false
			_tap_snapshot.clear()
		var old: Array = _touches.values()
		_touches[event.index] = event.position
		if mode == CAB:
			if event.index == _touches.keys()[0]: _turn(event.relative)
			return true
		var points: Array = _touches.values()
		var movement: Vector2 = points[0] - old[0]
		if points.size() >= 2:
			movement = (points[0] + points[1] - old[0] - old[1]) * 0.5
			var span: float = points[0].distance_to(points[1])
			if span > 12:
				_distance = clampf(_distance * old[0].distance_to(old[1]) / span, 6, _distance_limit)
				if world._crash_reports != null: world._crash_reports.camera_changed()
		_pan(movement)
		return true
	if event is InputEventMouseButton:
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			# Wheel over an open toolbar menu panel scrolls the panel
			# (this runs before Main's handler, so it must do it here);
			# wheel over any other overlay is simply consumed, so it
			# never falls through to the 2D zoom either.
			if not event.shift_pressed and world._toolbar.wheel_scroll_at(event.position, (-72.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 72.0) * event.factor): return true
			if _blocked(event.position): return true
			_tap_possible = false
			_tap_snapshot.clear()
			if mode == LANDSCAPE:
				_distance = clampf(_distance * (0.9 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1 / 0.9), 6, _distance_limit)
				if world._crash_reports != null: world._crash_reports.camera_changed()
			return true
		if event.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]: return false
		if not event.pressed:
			if event.button_index != _drag_mouse: return false
			_drag_mouse = MOUSE_BUTTON_NONE
			var select: bool = _tap_possible and _tap_start.distance_to(event.position) <= 8
			_tap_possible = false
			if select and not _blocked(event.position): _pick_cab(event.position)
			_tap_snapshot.clear()
			return true
		if _drag_mouse == event.button_index:
			_drag_mouse = MOUSE_BUTTON_NONE
			_tap_possible = false
			_tap_snapshot.clear()
		if _blocked(event.position): return false
		if _drag_mouse == MOUSE_BUTTON_NONE:
			_drag_mouse = event.button_index
			_tap_start = event.position
			_tap_possible = mode == LANDSCAPE and event.button_index == MOUSE_BUTTON_LEFT
			_capture_tap(event.position)
		return true
	if event is InputEventMouseMotion and _drag_mouse != MOUSE_BUTTON_NONE:
		if event.position.distance_to(_tap_start) > 8:
			_tap_possible = false
			_tap_snapshot.clear()
		if not event.button_mask & (1 << (_drag_mouse - 1)):
			_drag_mouse = MOUSE_BUTTON_NONE
			return false
		if mode == CAB: _turn(event.relative)
		elif _drag_mouse == MOUSE_BUTTON_RIGHT: _yaw -= event.relative.x * 0.006
		else: _pan(event.relative)
		return true
	return false


func _capture_tap(position: Vector2) -> void:
	_tap_snapshot.clear()
	if not _tap_possible: return
	var scale := Vector2(viewport.size) / (container.size * container.scale)
	_tap_snapshot = VehiclePick.capture(view, (position - container.position) * scale)


## A changed picked figure changes the landscape cab target, so
## the pill portrait follows at once (both picking and clearing).
func _refresh_picker_if_selection_changed(before: int) -> void:
	if figure_move != null and figure_move.selected != before:
		_refresh_cab_picker()


func _pick_cab(position: Vector2) -> void:
	if mode != LANDSCAPE or _blocked(position): return
	var scale := Vector2(viewport.size) / (container.size * container.scale)
	var at := (position - container.position) * scale
	var picked := VehiclePick.pick(view, at, _tap_snapshot)
	if picked == 0:
		var sel_before: int = figure_move.selected if figure_move != null else 0
		# A railway signal arm under the tap flips the signal (like a
		# playful tap), ahead of sending a picked figure to its foot.
		var signal_play := VehiclePick.pick_play(view, at)
		if signal_play.get("kind") == "signal":
			world.request_play_tap("signal", int(signal_play.id))
			figure_move.clear()
			_refresh_picker_if_selection_changed(sel_before)
			return
		# No vehicle: a picked figure goes to the place tapped; otherwise a figure
		# is picked and hops, a swing swings.
		if figure_move.send_to(at):
			_refresh_picker_if_selection_changed(sel_before)
			return
		# A standing snowman leans and rings its bells (the Christmas one, or one the child built in winter).
		var snowman: Node3D = view.snowman_at(view.camera.project_ray_origin(at), view.camera.project_ray_normal(at))
		if snowman != null:
			view.wobble_snowman(snowman)
			world.ring_snowman_bells(0.8)
			_refresh_picker_if_selection_changed(sel_before)
			return
		var play := VehiclePick.pick_play(view, at)
		if play.is_empty():
			figure_move.clear()
		else:
			world.request_play_tap(play.kind, play.id, play.get("bed", 0))
			if play.kind == "cargo": figure_move.select(play.id)
			else: figure_move.clear()
		_refresh_picker_if_selection_changed(sel_before)
		return
	figure_move.clear()
	set_mode(CAB, picked)


func _blocked(position: Vector2) -> bool:
	if is_instance_valid(_sky_date_bar) and _sky_date_bar.hit_test(position): return true
	if is_instance_valid(_atlas_panel) and _atlas_panel.hit_test(position): return true
	# The pill capsule's own surface (gaps between its halves): a
	# tap there must never leak into the 3D camera.
	if _pill_rect.size.x > 0.0 and active() and not _explorer_on() and _pill_rect.has_point(position): return true
	if input_blocker.is_valid() and input_blocker.call(position): return true
	if _env_button != null and _env_button.visible and _env_button.get_global_rect().has_point(position): return true
	if _env_panel != null and _env_panel.visible and _env_panel.get_global_rect().has_point(position): return true
	if _steer_button != null and _steer_button.visible and _steer_button.get_global_rect().has_point(position): return true
	if _steer_panel != null and _steer_panel.visible and _steer_panel.get_global_rect().has_point(position): return true
	if _driving_hud != null and _driving_hud.hit_test(position): return true
	if _way_arrows != null and _way_arrows.hit_test(position): return true
	return world._toolbar.contains(position) or world._toolbar.picker_open() or _cab_picker.hit_test(position) or [_look_reset, _chase_button, _turn_button, _slower_button, _faster_button, _auto_button, _wheel_button, _bird_button, _cab_button, _env_button, _steer_button, _assist_button].any(func(button): return button != null and button.visible and button.get_global_rect().has_point(position))


func _pan(movement: Vector2) -> void:
	var right := Vector3(cos(_yaw), 0, -sin(_yaw))
	var down := Vector3(sin(_yaw), 0, cos(_yaw))
	_focus -= (right * movement.x + down * movement.y) * _distance * 0.0015


func _turn(movement: Vector2) -> void:
	if _free_drive_chase_locked(): return
	# Scaled by the logical screen so a swipe feels alike on PC and tablet.
	var size := get_viewport().get_visible_rect().size
	var sensitivity := 3.0 / maxf(1, minf(size.x, size.y))
	_look_yaw = clampf(_look_yaw + movement.x * sensitivity, deg_to_rad(-160), deg_to_rad(160))
	_look_pitch = clampf(_look_pitch - movement.y * sensitivity, deg_to_rad(-60), deg_to_rad(60))
	_sync_look_reset_alpha()
	_update_camera(0)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		cancel_input(true)
	# Android Back (review P2 #5/#1 round 2): while observing,
	# quit_on_go_back is false (saved at entry), so Back reaches us
	# as a notification instead of a quit and steps back ONE level
	# (telescope detail -> real view -> observing -> landscape).
	# auto_accept_quit is NEVER touched: Main owns it (false, so
	# every close runs _close_and_save). Outside the explorer
	# nothing changes: Back still quits through Main.
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and _sky_date_bar_open():
		# One Back step: close the Sky Date card first, never leave
		# the Planetarium (or quit) on the same press.
		get_viewport().set_input_as_handled()
		_sky_date_bar.close()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and _atlas_open():
		get_viewport().set_input_as_handled()
		_atlas_panel.close()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and _cab_picker != null and _cab_picker.opened:
		get_viewport().set_input_as_handled()
		_cab_picker.close()
		_sync_quit_on_go_back()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and _steer_open:
		get_viewport().set_input_as_handled()
		_close_steering_popover()
		_sync_quit_on_go_back()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and _env_open:
		get_viewport().set_input_as_handled()
		_toggle_env_panel()
		_sync_quit_on_go_back()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and _explorer_on():
		get_viewport().set_input_as_handled()
		_explorer.handle_go_back()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and _free_drive_active():
		# Never quit the app mid-drive: one Back ends the toy session
		# cleanly (handback), the next Back quits as usual.
		get_viewport().set_input_as_handled()
		world.request_free_drive_stop(false)
		_sync_quit_on_go_back()


## Claims Back ownership for the Planetarium / Sky Date card: the
## first claimant saves the current quit_on_go_back value; every
## claim bumps the token so a pending deferred restore from an
## earlier release goes stale.
func _claim_quit_on_go_back() -> void:
	# A same-frame re-entry (the previous release's deferred
	# restore has not run yet, quit_on_go_back still false) must
	# not recapture the cleared value over the saved one.
	if not _go_back_held and not _go_back_release_pending:
		_go_back_saved_value = get_tree().quit_on_go_back
	_go_back_held = true
	_go_back_release_pending = false
	_go_back_token += 1
	get_tree().quit_on_go_back = false


## Reconciles Back ownership with the two owners: claimed while
## the Planetarium is on or the Sky Date card is open, released
## (deferred, token-guarded) when the last owner lets go.
func _sync_quit_on_go_back() -> void:
	if _explorer_on() or _sky_date_bar_open() or _atlas_open() or _free_drive_active() or (_cab_picker != null and _cab_picker.opened) or _env_open or _steer_open:
		_claim_quit_on_go_back()
	elif _go_back_held:
		_go_back_held = false
		_go_back_release_pending = true
		call_deferred("_restore_quit_on_go_back", _go_back_token, _go_back_saved_value)


## Deferred restore of the saved quit_on_go_back value; ignored
## when a newer claim already started (its saved value must win).
func _restore_quit_on_go_back(token: int, value: bool) -> void:
	if token != _go_back_token or _go_back_held:
		return
	_go_back_release_pending = false
	get_tree().quit_on_go_back = value


## Physical window pixels per logical canvas pixel.
func pixel_ratio() -> float:
	var logical := get_viewport().get_visible_rect().size
	if logical.x <= 0.0: return 1.0
	return maxf(1.0, float(get_window().size.x) / logical.x)


## Pixels of the 3D picture per logical pixel: an explicit render_factor,
## half for the diagnostic "balanced" profile, otherwise automatic.
func current_render_factor() -> float:
	var cap: float = render_options.scale_cap()
	if cap > 0.0: return cap
	if render_factor > 0.0: return render_factor
	var base := _automatic_factor()
	return scaled_factor(base, overview_share(), _guard_scale())


## The automatic factor without the device's overview share: the "original"
## resolution that benchmarks and the guard's lowest step are measured against.
func original_render_factor() -> float:
	return scaled_factor(_automatic_factor(), 1.0, _guard_scale())


## Share of the original resolution the current view draws at: only the landscape
## overview of a measured device draws below 1. Read after _automatic_factor().
func overview_share() -> float:
	if mode != LANDSCAPE: return 1.0
	return overview_share_override if overview_share_override > 0.0 else _android_overview_share


## The guard lowers a reduced view only down to its own lowest step of the
## original resolution (0.8 and 0.7 give 0.7, never 0.56).
static func scaled_factor(base: float, share: float, guard: float) -> float:
	var lowest: float = FrameGuard.SCALES.back()
	return maxf(0.5, base * clampf(share * guard, minf(lowest, share), share))


func _guard_scale() -> float:
	return frame_guard.scale() if frame_guard_enabled else 1.0


## Frame time the guard tries to stay within (P95): 33.3 ms (30 FPS), 40 ms (25 FPS)
## on weak GPUs, and never tighter than the frame cap of the battery saver allows.
## The 1.22 margin keeps the 30 FPS cap itself (33.3 ms plus jitter) from looking
## like overload while still catching a scene that really runs at ~24 FPS.
func guard_budget() -> float:
	if guard_budget_override > 0.0: return guard_budget_override
	var budget := 40.0 if view.weak_gpu else 33.3
	if Engine.max_fps > 0: budget = maxf(budget, 1000.0 / Engine.max_fps * 1.22)
	return budget


func _automatic_factor() -> float:
	if OS.get_name() == "Android":
		var adapter := RenderingServer.get_video_adapter_name()
		if not _android_factor_set or adapter != _android_factor_adapter:
			_android_factor_set = true
			_android_factor_adapter = adapter
			_android_factor = android_factor(adapter)
			_android_still_factor = android_still_factor(adapter)
			_android_overview_share = DeviceProfile.overview_share("Android", adapter)
		var factor := _android_factor
		if not is_moving() and _still_sharpening_allowed(): factor = maxf(factor, _android_still_factor)
		if world.world_state.weather == "fog": factor *= FOG_FACTOR
		return minf(pixel_ratio(), factor)
	return minf(pixel_ratio(), MAX_FACTOR)


## Where the picture may sharpen while the camera stands still: the wide
## landscape view and the locomotive cab. The close landscape view shows the
## meadow details, and the car and bus cabs are the heaviest views (P95 34-35 ms
## on the Moto G73 at 1.5, 45-48 ms close up on the Galaxy Tab A7 at 1.25).
func _still_sharpening_allowed() -> bool:
	if mode == LANDSCAPE: return _distance >= STILL_MIN_DISTANCE
	return mode == CAB and _subject_kind == "locomotive"


## Factor for an Android GPU while the camera stands still (see ANDROID_STILL_FACTORS).
static func android_still_factor(adapter: String) -> float:
	return DeviceProfile.android_still_factor(adapter)


## The player is dragging, zooming, looking around or pressing keys.
func note_motion() -> void:
	_motion_until_msec = Time.get_ticks_msec() + MOTION_HOLD_MSEC


func is_moving() -> bool:
	return Time.get_ticks_msec() < _motion_until_msec


## Resizes the picture when the camera started or stopped moving.
func _refresh_factor() -> void:
	var wanted := current_render_factor()
	if is_equal_approx(wanted, _applied_factor): return
	_applied_factor = wanted
	frame_guard.defer(Time.get_ticks_msec())
	_resize()


## The diagnostic profiles keep their meaning ("original" smooths, "no_msaa",
## "balanced" and "no_shadows" do not); everything else follows the automatic rule.
func current_msaa() -> int:
	if render_msaa >= 0: return render_msaa
	var msaa: int = render_options.msaa_override()
	if msaa >= 0: return msaa
	if OS.get_name() == "Android": return android_msaa(RenderingServer.get_video_adapter_name())
	return Viewport.MSAA_2X


## Android keeps MSAA off: it blanks the 3D picture on PowerVR BXM-8-256 and no
## measured Android GPU gains from it (see `render_msaa`).
static func android_msaa(_adapter: String) -> int:
	return Viewport.MSAA_DISABLED


## Render factor for an Android GPU name; 1 for GPUs that were not measured.
static func android_factor(adapter: String) -> float:
	return DeviceProfile.android_factor(adapter)


func _resize() -> void:
	var size := get_viewport().get_visible_rect().size
	var factor := current_render_factor()
	_applied_factor = factor
	viewport.size = Vector2i(maxi(2, roundi(size.x * factor)), maxi(2, roundi(size.y * factor)))
	container.position = Vector2.ZERO
	container.size = Vector2(viewport.size)
	container.scale = Vector2(size.x / viewport.size.x, size.y / viewport.size.y)
	var scale := maxf(1.0, size.x / maxf(1, get_window().size.x))
	var together: bool = _cab_picker.visible and mode == CAB
	# Free Drive parks the ordinary cab controls: the pill row moves to the
	# top-left (below), its drive button hides, and the driving HUD owns the
	# bottom corners instead.
	var free_active := _free_drive_active()
	# A boat or a figure has no speed, turn or auto choices: the camera choice and the look reset stay beside it.
	var controls := together and not free_active and not _subject_is_boat() and not _subject_is_figure()
	var has_drive := false if free_active else _cab_picker.has_drive()
	var show_auto: bool = controls and world.vehicle_auto_state(subject_id) >= 0
	# The steering wheel joins cars and buses right after the faster button.
	var show_wheel: bool = controls and _subject_kind in RoadKind.ALL and not _explorer_on()
	# Single bottom row (Variant B): the mode pill at the bottom
	# left, then on the same row the drive button, the driving
	# controls and the camera group. Everything scales down
	# together (`k`) so the row never overlaps or clips, even on a
	# narrow phone. Logical (unscaled) widths:
	var btn0 := 64.0
	var gap0 := 10.0
	var group0 := 22.0
	var pill_w0 := 212.0
	var margin0 := 18.0
	var drive_gap0 := 12.0
	# Measure the same sequence we place, with no trailing gap.
	var drive_buttons: Array[Button] = []
	if has_drive: drive_buttons.append(_cab_picker._drive)
	if controls:
		drive_buttons.append_array([_turn_button, _slower_button, _faster_button])
		if show_auto: drive_buttons.append(_auto_button)
	var wheel0 := btn0 * 1.16
	var top0 := drive_buttons.size() * (btn0 + gap0) - gap0 if not drive_buttons.is_empty() else 0.0
	if show_wheel: top0 += group0 + wheel0
	var bottom0 := pill_w0
	if together: bottom0 += group0 + btn0 + (0.0 if _free_drive_chase_locked() else gap0 + btn0)
	# The steering-mode and assistant buttons join the Free Drive top row
	# right after the visible chase/look group so the row shrinks via `k`
	# and never reaches the Environment button at the top-right. Where that
	# would shrink it (and the pedals with it) too much, on a narrow phone,
	# they take a second row under the pill instead.
	var options0 := 2.0 * (gap0 + btn0)
	var show_options := free_active and together and not _explorer_on()
	var options_below := show_options and (size.x / scale - margin0 * 2.0 - 84.0) / (bottom0 + options0) < 0.8
	if show_options and not options_below: bottom0 += options0
	var total0 := bottom0 + (drive_gap0 + top0 if top0 > 0 else 0.0)
	# Very narrow phones (full train controls need k < 0.55 for one
	# row): wrap cleanly into two compact centred rows instead of
	# clipping - drive/drive-controls on top, pill + camera group
	# on the bottom row. Normal phones/tablets stay single-row.
	var avail0 := size.x / scale - margin0 * 2.0
	var wrapped := avail0 / maxf(total0, 1.0) < 0.55
	if free_active: wrapped = false ## The compact top row always fits.

	# While Free Drive runs, the top-left row shares its line with the
	# Environment button at the top-right: reserve that button (62), its
	# right margin (12) and a gap in the row budget so the shrink-to-fit
	# scale never slides the camera group underneath it on narrow phones.
	var row_avail := avail0 - 84.0 if free_active else avail0
	var k: float = minf(1.0, row_avail / maxf(maxf(top0, bottom0), 1.0)) if wrapped else clampf(row_avail / maxf(total0, 1.0), 0.55, 1.0)
	var unit := btn0 * k * scale
	var gap := gap0 * k * scale
	var group_gap := group0 * k * scale
	var margin := margin0 * scale
	var bottom_row_y := size.y - unit - margin
	var row_y := bottom_row_y - unit - gap if wrapped else bottom_row_y
	# While Free Drive runs, the whole pill row sits compactly at the top-left
	# under the game toolbar, mirroring the Environment button at the top-right.
	var top_y: float = world._toolbar.home_rect().end.y + 12.0 * scale if show_game_toolbar else 12.0 * scale
	var pill := Rect2(margin, top_y, pill_w0 * k * scale, unit) if free_active else Rect2(margin, bottom_row_y, pill_w0 * k * scale, unit)
	_pill_rect = pill
	var wheel_unit := wheel0 * k * scale
	var wheel_y := row_y + unit - wheel_unit
	_hud_bottom_top = wheel_y if show_wheel else row_y
	if free_active: _hud_bottom_top = pill.end.y + (gap + unit if options_below else 0.0) + 8.0 * scale
	if _pill_backdrop != null:
		_pill_backdrop.position = Vector2.ZERO
		_pill_backdrop.size = size
		_pill_backdrop.pill = pill
		_pill_backdrop.pill_scale = scale * k
		_pill_backdrop.dark = world._appearance.dark if world != null else false
		_pill_backdrop.visible = active() and not _explorer_on()
		_pill_backdrop.queue_redraw()
	# Pill halves: bird's-eye on the left, the cab subject on the
	# right. In the landscape the selector shrinks to the chevron
	# end of the right half (the portrait area stays the cab
	# button); in the cab the selector owns the whole right half
	# and routes first, while the cab button keeps its chosen
	# place underneath.
	var pad := 5.0 * k * scale
	var left_w := pill.size.x * 0.43
	var bird_rect := Rect2(pill.position.x + pad, pill.position.y + pad, left_w - pad, unit - pad * 2.0)
	var right_rect := Rect2(pill.position.x + left_w + 2.0 * k * scale, pill.position.y + pad, pill.size.x - left_w - pad - 2.0 * k * scale, unit - pad * 2.0)
	_bird_button.custom_minimum_size = bird_rect.size
	_bird_button.size = bird_rect.size
	_bird_button.position = bird_rect.position
	_bird_button.visible = active() and not _explorer_on()
	var chevron_w := unit * 0.58
	var cab_rect := right_rect
	var sel_rect := right_rect
	if mode != CAB and _cab_picker.visible:
		cab_rect = Rect2(right_rect.position, Vector2(right_rect.size.x - chevron_w, right_rect.size.y))
		sel_rect = Rect2(right_rect.position.x + right_rect.size.x - chevron_w, right_rect.position.y, chevron_w, right_rect.size.y)
	_cab_picker._selector.chevron_only = mode != CAB and _cab_picker.visible
	_cab_button.custom_minimum_size = cab_rect.size
	_cab_button.size = cab_rect.size
	_cab_button.position = cab_rect.position
	_cab_button.visible = active() and not _explorer_on()
	# The fleet shelf anchors above the topmost HUD row (the
	# wrapped upper row on very narrow phones), never over _drive.
	_cab_picker.layout(size, sel_rect, scale * k, _hud_bottom_top, free_active)
	# Right of the pill on the same row: drive, driving controls,
	# then (after a group gap) the camera group. Wrapped (very
	# narrow): drive + driving controls form a centred top row,
	# the camera group stays on the pill's bottom row.
	_turn_button.visible = controls
	_slower_button.visible = controls
	_faster_button.visible = controls
	_auto_button.visible = show_auto
	_wheel_button.visible = show_wheel
	_chase_button.visible = together
	_look_reset.visible = together and not _free_drive_chase_locked()
	var x := (size.x - top0 * k * scale) * 0.5 if wrapped else pill.end.x
	for button in drive_buttons:
		if button != drive_buttons.front(): x += gap
		elif not wrapped: x += drive_gap0 * k * scale
		button.custom_minimum_size = Vector2(unit, unit)
		button.size = Vector2(unit, unit)
		button.position = Vector2(x, row_y)
		x += unit
	if show_wheel:
		x += group_gap
		_wheel_button.custom_minimum_size = Vector2(wheel_unit, wheel_unit)
		_wheel_button.size = Vector2(wheel_unit, wheel_unit)
		_wheel_button.position = Vector2(x, wheel_y)
		x += wheel_unit
	if together:
		if wrapped: x = pill.end.x
		x += gap if free_active else group_gap
		for button in [_chase_button, _look_reset]:
			button.custom_minimum_size = Vector2(unit, unit)
			button.size = Vector2(unit, unit)
			button.position = Vector2(x, pill.position.y)
			if button.visible: x += unit + gap
		if show_options:
			if options_below: x = pill.position.x
			for button in [_steer_button, _assist_button]:
				if button == null: continue
				button.custom_minimum_size = Vector2(unit, unit)
				button.size = Vector2(unit, unit)
				button.position = Vector2(x, pill.position.y + (unit + gap if options_below else 0.0))
				x += unit + gap
	if _steer_button != null: _steer_button.visible = show_options
	if _assist_button != null: _assist_button.visible = show_options
	if _steer_panel != null:
		for tile_mode in _steer_buttons:
			var tile: Button = _steer_buttons[tile_mode]
			var tile_w := 58.0 * scale * k
			tile.custom_minimum_size = Vector2(tile_w, tile_w)
		var steer_panel_size := _steer_panel.get_combined_minimum_size()
		_steer_panel.size = steer_panel_size
		if _steer_button != null and _steer_button.visible:
			_steer_panel.position = Vector2(
				clampf(_steer_button.position.x, 8.0 * scale, maxf(8.0 * scale, size.x - steer_panel_size.x - 8.0 * scale)),
				clampf(_steer_button.position.y + unit + 8.0 * scale, 8.0 * scale, maxf(8.0 * scale, size.y - steer_panel_size.y - 8.0 * scale)))
		_steer_panel.visible = _steer_open and free_active and not _explorer_on()
	if _notice != null: _notice.position = (size - _notice.get_combined_minimum_size()) * 0.5
	if _env_button != null:
		var env_unit := 62.0 * scale
		_env_button.custom_minimum_size = Vector2(env_unit, env_unit)
		_env_button.size = Vector2(env_unit, env_unit)
		var env_top: float = world._toolbar.home_rect().end.y + 12.0 * scale if show_game_toolbar else 12.0 * scale
		_env_button.position = Vector2(size.x - env_unit - 12.0 * scale, env_top)
		var env_button_w := minf(62.0 * scale, maxf(44.0 * scale, (size.x - 48.0 * scale) / 5.0))
		for buttons in [_env_phase_buttons, _env_season_buttons]:
			for button in buttons.values():
				button.custom_minimum_size = Vector2(env_button_w, 58.0 * scale)
		if _env_now_button != null:
			# Full panel width: the five tiles plus their gaps.
			_env_now_button.custom_minimum_size = Vector2(5.0 * env_button_w + 24.0 * scale, 52.0 * scale)
		if _env_panel != null:
			var panel_size := _env_panel.get_combined_minimum_size()
			_env_panel.size = panel_size
			_env_panel.position = Vector2(
				clampf(size.x - panel_size.x - 12.0 * scale, 8.0 * scale, maxf(8.0 * scale, size.x - panel_size.x - 8.0 * scale)),
				clampf(env_top + env_unit + 8.0 * scale, 8.0 * scale, maxf(8.0 * scale, size.y - panel_size.y - 8.0 * scale)))
	# Sky Explorer HUD shares the right column: the entry star sits
	# under the Environment button (same spacing), the in-mode
	# compass column starts at the top edge.
	if _explorer != null:
		var explorer_top := 12.0 * scale
		if show_game_toolbar and _env_button != null:
			explorer_top = world._toolbar.home_rect().end.y + (12.0 + 62.0 + 12.0) * scale
		_explorer.layout(size, scale, explorer_top)
	if is_instance_valid(_sky_date_bar):
		_sky_date_bar.layout(size, scale)
	if is_instance_valid(_atlas_panel):
		_atlas_panel.layout(size, scale)
	if _driving_hud != null:
		_driving_hud.layout(size, scale * k, _safe_bottom_margin(size, scale))
	if _way_arrows != null:
		_way_layout_size = size
		_way_layout_scale = scale
		_way_blocked_env_rect = _way_env_rect()
		_way_blocked_entry_rect = _way_entry_rect()
		_way_blocked_seen = true
		_way_arrows.layout(size, scale, _hud_bottom_top, _way_blocked_rects(size))


## Bottom safe-area inset in logical pixels (Android gesture bar), with a
## guaranteed minimum so the pedals never sit under the system gesture zone.
func _safe_bottom_margin(size: Vector2, ui_scale: float) -> float:
	var fallback := 20.0 * ui_scale
	var area := DisplayServer.get_display_safe_area()
	var win := get_window().size
	if area.size.x > 0.0 and area.size.y > 0.0 and win.x > 0 and area.end.x <= float(win.x) + 1.0 and area.end.y <= float(win.y) + 1.0:
		var logical := get_viewport().get_visible_rect().size
		var ratio := float(win.x) / logical.x if logical.x > 0.0 else 1.0
		if ratio > 0.0:
			var inset := (float(win.y) - float(area.end.y)) / ratio
			return maxf(fallback, minf(inset, size.y * 0.12))
	return fallback


func _mark_overlay(node: Node) -> void:
	if node is CanvasItem: node.visibility_layer |= OVERLAY_BIT
	for child in node.get_children(true): _mark_overlay(child)


## Capsule backdrop of the bottom mode pill (Variant B): one clean
## rounded surface under the bird/cab halves, themed light/dark.
## Drawn only; taps on its gaps are blocked in `_blocked`.
class PillBackdrop extends Control:
	var pill := Rect2()
	var dark := false
	var pill_scale := 1.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if pill.size.x <= 0.0:
			return
		var s := pill_scale
		var shadow := StyleBoxFlat.new()
		shadow.bg_color = Color(0.04, 0.07, 0.06, 0.24)
		shadow.set_corner_radius_all(roundi(pill.size.y * 0.48))
		draw_style_box(shadow, Rect2(pill.position + Vector2(0, 3.0 * s), pill.size))
		var outer := StyleBoxFlat.new()
		outer.bg_color = Color("2a3737", 0.94) if dark else Color("f3ead2", 0.96)
		outer.set_corner_radius_all(roundi(pill.size.y * 0.48))
		outer.set_border_width_all(maxi(2, roundi(2.0 * s)))
		outer.border_color = Color("556a62") if dark else Color("d4c4a2")
		draw_style_box(outer, pill)
