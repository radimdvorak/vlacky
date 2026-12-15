extends Node
## Sky Explorer observation mode (Etapa IV-C): a calm first-person sky
## look inside the existing 3D view, owned by ViewMode. One big star
## button enters it from the landscape overview (the observer stands
## on the ground at the centre of the view, at a child's eye height,
## because the landscape the child built is the foreground of the
## sky) and from the cab (the observer rides along at cab eye height
## or stands beside the vehicle when the chase camera is used).
## Dragging turns the view through all 360 degrees of azimuth and
## from just below the horizon up to the zenith; pinch or the wheel
## zooms by field of view. A tap picks a sky object (SkyPicker, with
## mesh-raycast occlusion from VehiclePick); one unmistakable return
## button (and Escape) leaves. Entering saves the whole 3D state -
## mode, subject, camera distance/yaw, cab look, FOV and the active
## building tool - and leaving restores it; the simulation is never
## touched, trains keep driving, and no building input is evaluated
## while the mode is on (ViewMode routes every event here first and
## the game toolbar hides).
##
## Inactive cost: no _process of its own (ViewMode's loop drives
## `update_camera` only while active), one hidden overlay Control
## that redraws only when the entry visibility flips.
##
## Constellations (Etapa IV-A/B, merged): the [lines] and [pictures]
## slots cycle the layer modes through AstronomicalSky's
## set_constellation_* convenience (which writes SkyState, the
## source refresh() syncs the lazily created layer from). Entering
## stages the observation defaults - kids scope, lines on for every
## available constellation, artwork only for the selected one - and
## leaving restores whatever modes were set before. A tap that lands
## in a constellation's radius (SkyPicker ranks it below every point
## object) selects it and reveals its style-C artwork with the
## layer's own fade; picking anything else, or empty sky, deselects.
## [lines] is a plain on/off toggle; [pictures] toggles between
## artwork for all available constellations (gentle saved style)
## and only the selected one. A picked point object inside a
## constellation keeps the point selection (ring on the star) but
## also marks that constellation in the layer, so its lines are
## gently boosted - the child sees where the star belongs.

const SkyPicker := preload("res://scripts/astronomy/sky_picker.gd")
const VehiclePick := preload("res://scripts/view3d/vehicle_pick.gd")
const SkyVoiceScript := preload("res://scripts/sky_voice.gd")
const SkyTelescope := preload("res://scripts/view3d/sky_telescope.gd")

signal sky_object_selected(descriptor: Dictionary)
signal sky_selection_cleared

## Pitch limits: a little below the horizon (the landscape stays in
## frame) up to the zenith; the yaw/pitch basis construction has no
## singularity at the zenith, so looking straight up never flips.
const MIN_EL_DEG := -15.0
const MAX_EL_DEG := 90.0
const FOV_MIN_DEG := 25.0
const FOV_MAX_DEG := 75.0
## A release within this many logical pixels of the press (and one
## pointer throughout) is a tap, not a drag: a child's tap wanders
## more than the cab picker's 8 px.
const TAP_MAX_PX := 14.0
## Repeating a tap within this radius/time cycles the candidates.
const CYCLE_RADIUS_PX := 64.0
const CYCLE_WINDOW_MSEC := 1500
## How many ranked candidates one tap probes for occlusion (mesh
## raycasts are tap-time work, capped so a crowded sky stays fast).
const OCCLUSION_RAYS_MAX := 8
## Eye height of the standing child figure above the ground point.
const EYE_HEIGHT := 1.6
const SKY_FAR := 250.0
const _INERTIA_DECAY := 2.5

var active := false
## True when the IV-A/B constellation API is present (set in build());
## the lines/pictures slots then cycle real layer modes (see header).
var constellation_layer_available := false
## The picked descriptor ({} = none), for the ring and IV-D hooks.
var selected: Dictionary = {}
## Heading/elevation of the observation camera in degrees. Azimuth
## 0 is world north (-Z), growing toward east (+X), matching
## SkyMath.world_dir_to_alt_az and the compass.
var az_deg := 0.0
var el_deg := 35.0
var fov_deg := 60.0

var _vm: Node
var _overlay: Control
var _size := Vector2(1280, 720)
var _scale := 1.0
var _entry_visible := false
var _saved := {}
var _from_mode := -1
var _eye := Vector3.ZERO
var _eye_ground_assigned := false
var _vel_az := 0.0
var _vel_el := 0.0
var _goto_north := false
var _touches: Dictionary = {}
var _drag_pointer := -2
var _mouse_drag := false
var _tap_start := Vector2.ZERO
var _tap_possible := false
var _tap_msec := 0
var _pinch_span := 0.0
var _last_drag_msec := 0
var _press_target := ""
var _entry_pointer := -2
var _rects: Dictionary = {}
## Constellation id highlighted only because the picked point
## object lies inside it (cleared with the next selection change).
var _highlighted := ""
## A constellation pick forced style C only in selected-art mode;
## the pre-pick style is restored when the pick clears (nested
## picks keep the first saved style).
var _style_forced := false
var _pre_pick_style := ""
## Live-selection refresh throttle (200 ms): re-reads the picked
## object's direction by id while time flows (review P2 #8).
var _selected_refresh_msec := 0
## Etapa IV-D voice node, created lazily at the first actual play;
## null while the preference is off (nothing loaded then).
var _voice: Node = null
## Telescope sub-mode (IV-E2), created lazily at the first open;
## null until then (no nodes/textures/catalogs before that).
var _telescope: Node = null
var _last_tap_point := Vector2(-10000, -10000)
var _last_tap_msec := 0
var _cycle := 0


func _init(owner_vm: Node) -> void:
	_vm = owner_vm


## Builds the (mouse-ignore) overlay under the ViewMode controls
## layer; all interaction is routed manually in ViewMode._input.
func build(parent: Node) -> void:
	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.draw.connect(_paint)
	parent.add_child(_overlay)
	constellation_layer_available = _constellation_sky() != null


## Layout rectangles for the entry star and the in-mode HUD, in
## logical canvas pixels. `top_y` is where the right-hand column
## starts (under the Environment button while inactive).
func layout(size: Vector2, scale: float, top_y: float) -> void:
	_size = size
	_scale = scale
	var s := scale
	var unit := 64.0 * s
	var margin := 12.0 * s
	var entry_x := size.x - unit - margin
	_rects["entry"] = Rect2(entry_x, top_y, unit, unit)
	# In-mode column at the right edge: compass disc, then the three
	# small slots under it. The return button sits bottom-left.
	var compass_d := 116.0 * s
	var compass_rect := Rect2(size.x - compass_d - margin, margin, compass_d, compass_d)
	_rects["compass"] = compass_rect
	var slot := 56.0 * s
	var slot_x := compass_rect.end.x - slot
	var slot_y := compass_rect.end.y + 10.0 * s
	for name in ["compass_toggle", "lines", "pictures", "telescope"]:
		_rects[name] = Rect2(slot_x, slot_y, slot, slot)
		slot_y += slot + 10.0 * s
	var back := 76.0 * s
	_rects["back"] = Rect2(margin, size.y - back - margin, back, back)
	if _overlay != null:
		_overlay.queue_redraw()


func compass_rect() -> Rect2:
	return _rects.get("compass", Rect2())


func entry_rect() -> Rect2:
	return _rects.get("entry", Rect2())


## The IV-A/B constellation API lives on AstronomicalSky (set_* write
## SkyState, refresh() syncs the lazy layer from it every frame).
func _constellation_sky():
	if _vm == null or _vm.view == null:
		return null
	var sky = _vm.view.astronomical_sky
	if sky == null or not sky.has_method("set_constellation_lines_mode"):
		return null
	return sky


func _constellation_modes() -> Dictionary:
	var sky = _constellation_sky()
	if sky == null or sky.state == null:
		return {}
	return {
		"lines": str(sky.state.constellation_lines_mode),
		"art": str(sky.state.constellation_art_mode),
		"style": str(sky.state.constellation_style),
		"scope": str(sky.state.constellation_scope),
		"selected": str(sky.state.constellation_selected),
	}


## Observation defaults while the mode is on: every kids-scope
## constellation gets gentle lines, artwork only for the selected
## one (none selected at entry). The first enabled frame creates the
## layer through the normal refresh path.
func _apply_constellation_defaults() -> void:
	var sky = _constellation_sky()
	if sky == null:
		return
	sky.set_constellation_scope("kids")
	sky.set_constellation_lines_mode("all")
	sky.set_constellation_art_mode("selected")
	sky.set_constellation_selected("")


func _restore_constellation(saved: Dictionary) -> void:
	var sky = _constellation_sky()
	if sky == null or saved.is_empty():
		return
	sky.set_constellation_scope(str(saved.get("scope", "kids")))
	sky.set_constellation_lines_mode(str(saved.get("lines", "off")))
	sky.set_constellation_art_mode(str(saved.get("art", "off")))
	sky.set_constellation_style(str(saved.get("style", "B")))
	sky.set_constellation_selected(str(saved.get("selected", "")))


## --- Pure heading geometry (also the test surface) ---

## World forward of a heading: azimuth 0 = north (-Z), 90 = east
## (+X), elevation +90 = the zenith. Matches
## SkyMath.world_dir_to_alt_az (azimuth measured from north).
static func forward_of(azimuth_deg: float, elevation_deg: float) -> Vector3:
	var az := deg_to_rad(azimuth_deg)
	var el := deg_to_rad(elevation_deg)
	return Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el))


## Camera basis for a heading, built from an explicit right vector
## (the world's east of the heading) instead of look_at: at the
## zenith the forward is +Y and any up-vector look-at degenerates,
## while right stays horizontal and perpendicular, so the basis
## never flips or rolls unexpectedly. Screen-up at the zenith is
## the way the child was facing before lying back.
static func basis_of(azimuth_deg: float, elevation_deg: float) -> Basis:
	var az := deg_to_rad(azimuth_deg)
	var forward := forward_of(azimuth_deg, elevation_deg)
	var right := Vector3(cos(az), 0.0, sin(az))
	var back := -forward
	var up := back.cross(right)
	return Basis(right, up, back)


## Where a world direction sits on the compass disc: the direction
## the camera faces is up, north stays correct by construction
## (camera az 0 -> north up; camera az 90 -> east up).
static func compass_point(world_az_deg: float, camera_az_deg: float, center: Vector2, radius: float) -> Vector2:
	var rel := deg_to_rad(world_az_deg - camera_az_deg)
	return center + Vector2(sin(rel), -cos(rel)) * radius


## --- Entry visibility ---

## Recomputed by ViewMode every frame it runs; cheap reads of
## already-sampled sky state. The star shows in landscape and cab
## alike when the astronomical sky has something to see and the
## day phase is not manual Day (classic sky: never).
## Any open menu surface that owns the screen corners: the toolbar
## slot menu (picker_open), the cab subject picker, the cinema
## letterbox and the Environment popover. While one is open the
## entry star neither draws nor takes taps (review P1 #3), so it
## never steals a tap meant for a menu button underneath.
func _popovers_open() -> bool:
	if _vm == null:
		return false
	var world = _vm.world
	if _vm._env_open:
		return true
	if world != null and world._cinema:
		return true
	if world != null and world._toolbar != null and world._toolbar.picker_open():
		return true
	if _vm._cab_picker != null and _vm._cab_picker.opened:
		return true
	return false


func refresh_entry() -> void:
	# Auto-exit (review P2 #13): the sky went classic or off, or the
	# manual day phase emptied the sky - the observation mode ends
	# itself (with the usual state restore) instead of showing an
	# empty sky in a mode the child cannot leave but backwards.
	if active and _vm != null:
		var world_now = _vm.world
		var sky_now = _vm.view.astronomical_sky if _vm.view != null else null
		if sky_now == null or not sky_now.explorer_available() \
				or str(world_now._day_phase) == "day":
			exit()
			return
	var show := false
	# The Environment popover hangs over this corner of the sky:
	# while it is open the star neither draws nor takes taps, so
	# popover buttons under it stay reachable (regression IV-C).
	if not active and _vm != null and _vm.active() and not _vm.preparing and not _popovers_open():
		var world = _vm.world
		var sky = _vm.view.astronomical_sky if _vm.view != null else null
		if sky != null and str(world._day_phase) != "day":
			show = sky.explorer_available()
	if show != _entry_visible:
		_entry_visible = show
		if _overlay != null:
			_overlay.queue_redraw()


func entry_shown() -> bool:
	return _entry_visible and not active and not _popovers_open()


## Read-only state for Main.input_state_snapshot() and tests.
func snapshot() -> Dictionary:
	return {
		"active": active,
		"entry_visible": _entry_visible,
		"az_deg": az_deg,
		"el_deg": el_deg,
		"fov_deg": fov_deg,
		"selected_id": str(selected.get("id", "")),
		"from_mode": _from_mode,
		"telescope": _telescope.snapshot() if _telescope != null else {},
		"constellation": _constellation_modes(),
	}


## --- Enter / leave ---

func enter() -> bool:
	if active or _vm == null or _vm.mode == _vm.MAP or _vm.preparing:
		return false
	var world = _vm.world
	# Entering the observation mode closes every open menu surface
	# (review P1 #3): the explorer owns the whole screen now.
	if world != null:
		if world._toolbar != null:
			world._toolbar.close_menus()
		if world._cinema:
			world._stop_cinema()
	if _vm._env_open:
		_vm._close_env_panel()
	if _vm._cab_picker != null and _vm._cab_picker.opened:
		_vm._cab_picker.close()
	var sky = _vm.view.astronomical_sky
	if sky == null or not sky.explorer_available():
		return false
	var camera: Camera3D = _vm.view.camera
	_saved = {
		"mode": _vm.mode,
		"subject_id": _vm.subject_id,
		"focus": _vm._focus,
		"distance": _vm._distance,
		"yaw": _vm._yaw,
		"look_yaw": _vm._look_yaw,
		"look_pitch": _vm._look_pitch,
		"cab_angle": _vm._cab_angle,
		"cab_pitch": _vm._cab_pitch,
		"cab_angle_velocity": _vm._cab_angle_velocity,
		"cab_pitch_velocity": _vm._cab_pitch_velocity,
		"toolbar_visible": world._toolbar.visible,
		"tool": int(world._toolbar._tool),
		"camera_fov": camera.fov,
		"camera_near": camera.near,
		"camera_far": camera.far,
		"constellation": _constellation_modes(),
	}
	_from_mode = _vm.mode
	var forward := -camera.global_transform.basis.z.normalized()
	az_deg = fposmod(rad_to_deg(atan2(forward.x, -forward.z)), 360.0)
	if _from_mode == _vm.CAB:
		el_deg = clampf(rad_to_deg(asin(clampf(forward.y, -1.0, 1.0))), 15.0, 60.0)
	else:
		# The overview looks down at the ground; start the child
		# standing in the landscape looking up at a newcomer sky.
		el_deg = 35.0
	fov_deg = clampf(camera.fov, FOV_MIN_DEG, FOV_MAX_DEG)
	_vel_az = 0.0
	_vel_el = 0.0
	_goto_north = false
	_eye = _current_eye()
	_eye_ground_assigned = false
	active = true
	_touches.clear()
	_drag_pointer = -2
	_mouse_drag = false
	_press_target = ""
	_style_forced = false
	_pre_pick_style = ""
	_selected_refresh_msec = 0
	_apply_constellation_defaults()
	_set_highlighted_layer("")
	if sky.has_method("warm_up_constellation_art"):
		sky.warm_up_constellation_art()
	_vm._explorer_started()
	if _overlay != null:
		_overlay.queue_redraw()
	return true


## Leaves the mode. With `restore` the saved 3D state comes back
## (camera parameters, subject, tool); a mode change through
## ViewMode.set_mode passes false because that call rebuilds the
## camera pose itself - only the hidden UI is handed back. The
## camera FOV is restored either way (after the telescope closes,
## so its own restore cannot overwrite it): set_mode rebuilds the
## pose but never touches the FOV, and the eyepiece/pinch FOV
## would otherwise survive into the landscape view.
func exit(restore := true) -> void:
	if not active:
		return
	if _telescope_on():
		_telescope.close()
	active = false
	_touches.clear()
	_drag_pointer = -2
	_mouse_drag = false
	_press_target = ""
	_vel_az = 0.0
	_vel_el = 0.0
	_highlighted = ""
	_goto_north = false
	_style_forced = false
	_pre_pick_style = ""
	_clear_selection()
	_set_highlighted_layer("")
	_stop_voice()
	_restore_constellation(_saved.get("constellation", {}))
	var world = _vm.world
	world._toolbar.visible = bool(_saved.get("toolbar_visible", true))
	if not _saved.is_empty() and _saved.has("camera_fov"):
		_vm.view.camera.fov = float(_saved["camera_fov"])
	if restore and not _saved.is_empty():
		_vm.mode = int(_saved["mode"])
		_vm.subject_id = int(_saved["subject_id"])
		_vm._focus = _saved["focus"]
		_vm._distance = float(_saved["distance"])
		_vm._yaw = float(_saved["yaw"])
		_vm._look_yaw = float(_saved["look_yaw"])
		_vm._look_pitch = float(_saved["look_pitch"])
		_vm._cab_angle = float(_saved["cab_angle"])
		_vm._cab_pitch = float(_saved["cab_pitch"])
		_vm._cab_angle_velocity = float(_saved["cab_angle_velocity"])
		_vm._cab_pitch_velocity = float(_saved["cab_pitch_velocity"])
		var camera: Camera3D = _vm.view.camera
		camera.near = float(_saved["camera_near"])
		camera.far = float(_saved["camera_far"])
		if int(world._toolbar._tool) != int(_saved["tool"]):
			world._toolbar.set_tool(int(_saved["tool"]))
		_vm._snap = true
		_vm._update_camera(0)
	_saved = {}
	_vm._explorer_ended()
	if _overlay != null:
		_overlay.queue_redraw()


## --- Camera ---

## Observer eye for the source view: from the cab the observer rides
## at the vehicle's eye (a standing figure uses its own eye point);
## from the overview the observer stands on the ground at the
## centre of the view, a child's eye height up - the landscape the
## child built stays the foreground of every sky direction. With
## the chase camera the observer stands beside the vehicle at cab
## height instead of in its floating chase offset.
func _current_eye() -> Vector3:
	var view = _vm.view
	if _from_mode == _vm.CAB:
		var subject = _vm.current_vehicle()
		if subject != null:
			var frame: Transform3D = view.pose_frame(subject)
			if _vm._is_figure_pose(subject):
				return view.figure_eye_position(subject, frame)
			var eye_h := 1.25 if subject.kind == "locomotive" else (1.1 if subject.kind == "bus" else (0.34 if view.model_lod_enabled else 0.72))
			if subject.kind == "boat":
				# The stern bench, exactly as the cab (BOAT_EYE is the
				# hull-frame eye of ViewMode's inside view).
				return frame * Vector3(_vm.BOAT_EYE.x, _vm.BOAT_EYE.y, _vm.BOAT_EYE.z)
			return frame.origin + Vector3.UP * eye_h
		# The followed subject left the world: stay where it vanished
		# (on the ground under the last eye) instead of quitting.
		if not _eye_ground_assigned:
			_eye = Vector3(_eye.x, _vm._focus.y + EYE_HEIGHT, _eye.z)
			_eye_ground_assigned = true
		return _eye
	var focus: Vector3 = _vm._focus
	return Vector3(focus.x, focus.y + EYE_HEIGHT, focus.z)


## One explorer camera step, driven from ViewMode._process (never
## while inactive). Drags move the heading directly; on release a
## gentle inertia carries it (decaying, and never while a finger is
## down). The go-to-north glide eases the azimuth to 0 the short way.
func update_camera(delta: float) -> void:
	if not active:
		return
	if _telescope_on():
		# Telescope owns the aim/fov this frame (tracking + true
		# field); the shared pose application below still runs.
		_telescope.prepare_aim(delta)
	elif _drag_pointer == -2 and not _mouse_drag:
		if _goto_north:
			var diff := rad_to_deg(angle_difference(deg_to_rad(az_deg), 0.0))
			az_deg = wrapf(az_deg + diff * (1.0 - exp(-3.5 * delta)), 0.0, 360.0)
			_vel_az = 0.0
			_vel_el = 0.0
			if absf(diff) < 0.05:
				az_deg = 0.0
				_goto_north = false
		else:
			az_deg = wrapf(az_deg + _vel_az * delta, 0.0, 360.0)
			el_deg = clampf(el_deg + _vel_el * delta, MIN_EL_DEG, MAX_EL_DEG)
			var decay := exp(-_INERTIA_DECAY * delta)
			_vel_az *= decay
			_vel_el *= decay
	_eye = _current_eye()
	var camera: Camera3D = _vm.view.camera
	var near: float = _vm.CAB_NEAR if _from_mode == _vm.CAB else _vm.LANDSCAPE_NEAR
	if camera.near != near: camera.near = near
	if camera.far != SKY_FAR: camera.far = SKY_FAR
	if not is_equal_approx(camera.fov, fov_deg): camera.fov = fov_deg
	var basis := basis_of(az_deg, el_deg)
	var pose := Transform3D(basis, _eye)
	if camera.transform != pose:
		camera.global_transform = pose
	# The sky sphere centres on the camera, so heading-only motion
	# needs no work beyond the overlay (ring + compass).
	if _vm._camera_pose_set:
		_vm._camera_pose = pose
		_vm._camera_pose_set = true
	refresh_selection_dir()
	if _overlay != null:
		_overlay.queue_redraw()


## --- Input (routed by ViewMode._input ahead of every 3D gesture) ---

func handle_input(event: InputEvent) -> bool:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		# Mouse-emulated touches/duplicates stay out of the gesture
		# state machine, but while active they are still consumed
		# (review P3) so nothing leaks past the mode.
		return active
	if not active:
		return _handle_entry(event)
	if _telescope_on():
		return _telescope.handle_input(event)
	# While active the explorer owns the input stream (review
	# P2 #12): every pointer, touch and key event is consumed here
	# so nothing leaks into Main, the toolbar or the builders.
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		handle_go_back()
		return true
	if event is InputEventKey or event is InputEventMouseButton \
			or event is InputEventMouseMotion or event is InputEventScreenTouch \
			or event is InputEventScreenDrag or event is InputEventMagnifyGesture \
			or event is InputEventPanGesture:
		_consume(event)
		return true
	return false


## Gesture plumbing for one consumed event; the return value of
## handle_input (consumed) is decided by the caller, never here.
func _consume(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_touch(event)
	elif event is InputEventScreenDrag:
		_screen_drag(event)
	elif event is InputEventMouseButton:
		_mouse_button(event)
	elif event is InputEventMouseMotion and _mouse_drag:
		if event.button_mask == 0:
			_mouse_drag = false
		elif _press_target == "":
			_apply_drag(event.relative)
			if event.position.distance_to(_tap_start) > TAP_MAX_PX:
				_tap_possible = false


func _handle_entry(event: InputEvent) -> bool:
	if not entry_shown():
		# A press armed before the star hid (e.g. a second finger opened
		# a popover) must be forgotten, or a later press of the same
		# pointer would have its release eaten by the star.
		if _press_target == "entry":
			_press_target = ""
			_entry_pointer = -2
		return false
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return false
	var point := Vector2.ZERO
	var pointer := -2
	var canceled := false
	var pressed := false
	var released := false
	if event is InputEventScreenTouch:
		pointer = event.index
		point = event.position
		canceled = event.canceled
		pressed = event.pressed
		released = not event.pressed
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		pointer = -1
		point = event.position
		pressed = event.pressed
		released = not event.pressed
	else:
		return false
	if pressed:
		if entry_rect().has_point(point):
			_press_target = "entry"
			_entry_pointer = pointer
			return true
		if _press_target == "entry" and pointer == _entry_pointer:
			# The entry finger itself pressed again outside the star:
			# the armed press is stale, drop it.
			_press_target = ""
			_entry_pointer = -2
		return false
	if released and _press_target == "entry":
		if pointer != _entry_pointer:
			# Another finger lifted while the entry finger is still
			# down: not ours to consume, and the press stays armed,
			# so the held camera finger can release normally.
			return false
		_press_target = ""
		_entry_pointer = -2
		if not canceled and entry_rect().has_point(point):
			enter()
		return true
	return false


## Icon hit test for the active mode: HUD slots first, then the
## compass disc's north zone (the whole disc tolerates a child's
## tap near its top).
func _target_at(point: Vector2) -> String:
	for name in ["back", "compass_toggle", "lines", "pictures", "telescope"]:
		var rect: Rect2 = _rects.get(name, Rect2())
		if rect.has_point(point):
			return name
	var compass := compass_rect()
	if compass.has_point(point):
		var center := compass.get_center()
		var radius := compass.size.x * 0.5
		var rel := point - center
		if rel.length() <= radius * 0.4:
			return "compass"
		var north := compass_point(0.0, az_deg, center, radius)
		if point.distance_to(north) <= radius * 0.55:
			return "compass"
	return ""


func _activate(target: String) -> void:
	match target:
		"back":
			handle_go_back()
		"compass":
			_goto_north = true
			_vel_az = 0.0
			_vel_el = 0.0
		"compass_toggle":
			var state = _vm.world.sky_state
			state.compass = not state.compass
			if _vm.world.has_method("_apply_sky_preference"):
				_vm.world._apply_sky_preference()
			if _overlay != null:
				_overlay.queue_redraw()
		"lines":
			_toggle_lines()
		"pictures":
			_toggle_pictures()
		"telescope":
			open_telescope()


## One Back step (Android Back, Esc, every back arrow): telescope
## detail -> telescope real view -> observing -> the landscape the
## child came from. Never more than one level per press.
func handle_go_back() -> void:
	if not active:
		return
	if _telescope_on():
		_telescope.go_back()
	else:
		exit()


## --- Telescope sub-mode (IV-E2) ---

func _telescope_on() -> bool:
	return _telescope != null and _telescope.active


## Opens the telescope (creating its node lazily on first use);
## aims at the live selection when there is one.
func open_telescope() -> bool:
	if not active:
		return false
	_stop_voice()
	if _telescope == null:
		_telescope = SkyTelescope.new(self)
		# The telescope's discs/moons/faint stars are 3D instances:
		# they must live inside the SubViewport world (under
		# _vm.view), not under the explorer in the main tree,
		# otherwise the main camera draws them and the
		# telescope SubViewport camera never sees them.
		_vm.view.add_child(_telescope)
	return _telescope.open()


## The telescope node when built (tests/diagnostics), else null.
func telescope() -> Node:
	return _telescope


## [lines] is a plain on/off toggle over the layer modes (the
## selected constellation's lines stay boosted by the layer itself
## while lines are on). SkyState is the single source refresh()
## syncs from, so the icon state follows it.
func _toggle_lines() -> void:
	var sky = _constellation_sky()
	if sky == null or sky.state == null:
		return
	var current := str(sky.state.constellation_lines_mode)
	sky.set_constellation_lines_mode("all" if current == "off" else "off")
	if _overlay != null:
		_overlay.queue_redraw()


## [pictures] toggles between artwork for all available
## constellations and only the selected one. The all-available
## view shows in the gentle style saved at entry, not in the
## style-C reveal a constellation pick forces.
func _toggle_pictures() -> void:
	var sky = _constellation_sky()
	if sky == null or sky.state == null:
		return
	if str(sky.state.constellation_art_mode) == "all":
		sky.set_constellation_art_mode("selected")
	else:
		sky.set_constellation_art_mode("all")
		if str(sky.state.constellation_style) == "C":
			var saved: Dictionary = _saved.get("constellation", {})
			var style := str(saved.get("style", "B"))
			sky.set_constellation_style(style if style in ["A", "B", "C"] else "B")
	# The user now owns the style choice again; a later constellation
	# clear must not restore the entry style over this.
	_style_forced = false
	_pre_pick_style = ""
	if _overlay != null:
		_overlay.queue_redraw()


func _touch(event: InputEventScreenTouch) -> bool:
	if event.pressed:
		if event.canceled:
			return false
		if _touches.has(event.index):
			_touches.erase(event.index)
			_tap_possible = false
		if _touches.size() >= 2:
			# A third finger joins nothing (review P3): it is not
			# tracked at all, so releasing it cannot break the
			# pinch of the first pair and its release is ignored.
			return true
		_touches[event.index] = event.position
		if _touches.size() == 1:
			_drag_pointer = event.index
			_tap_start = event.position
			_tap_possible = true
			_press_target = _target_at(event.position)
			_vel_az = 0.0
			_vel_el = 0.0
			_last_drag_msec = Time.get_ticks_msec()
		else:
			_tap_possible = false
			_press_target = ""
			_pinch_span = _span()
		return true
	if not _touches.has(event.index):
		return false
	var was_single := _touches.size() == 1
	var was_drag := event.index == _drag_pointer
	_touches.erase(event.index)
	if _touches.is_empty():
		_drag_pointer = -2
		if not event.canceled and was_single and was_drag:
			if _press_target != "":
				if _target_at(event.position) == _press_target:
					_activate(_press_target)
			elif _tap_possible and _tap_start.distance_to(event.position) <= TAP_MAX_PX:
				tap_at(event.position)
				_vel_az = 0.0
				_vel_el = 0.0
		_press_target = ""
		_tap_possible = false
	elif was_drag:
		# One pinch finger lifted: the other keeps dragging.
		_drag_pointer = _touches.keys()[0]
		_tap_possible = false
	return true


func _span() -> float:
	var points: Array = _touches.values()
	if points.size() < 2:
		return 0.0
	return (points[0] as Vector2).distance_to(points[1] as Vector2)


func _screen_drag(event: InputEventScreenDrag) -> bool:
	if not _touches.has(event.index):
		return false
	var old_center := _center()
	_touches[event.index] = event.position
	if _press_target == "":
		if _touches.size() >= 2:
			var span := _span()
			if span > 12.0 and _pinch_span > 12.0:
				fov_deg = clampf(fov_deg * _pinch_span / span, FOV_MIN_DEG, FOV_MAX_DEG)
			_pinch_span = span
			_tap_possible = false
			_apply_drag(_center() - old_center)
		elif event.index == _drag_pointer:
			if event.position.distance_to(_tap_start) > TAP_MAX_PX:
				_tap_possible = false
			_apply_drag(event.relative)
	return true


func _center() -> Vector2:
	var center := Vector2.ZERO
	for point in _touches.values():
		center += point
	if not _touches.is_empty():
		center /= float(_touches.size())
	return center


func _mouse_button(event: InputEventMouseButton) -> bool:
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if event.pressed:
			fov_deg = clampf(fov_deg * (0.9 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 0.9), FOV_MIN_DEG, FOV_MAX_DEG)
			_vel_az = 0.0
			_vel_el = 0.0
			_vm.note_motion()
			update_camera(0.0)
		return true
	if event.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		return false
	if event.pressed:
		if _mouse_drag:
			_mouse_drag = false
			_tap_possible = false
			_press_target = ""
		_mouse_drag = true
		_mouse_button_index = event.button_index
		_tap_start = event.position
		_tap_possible = true
		_press_target = _target_at(event.position)
		_vel_az = 0.0
		_vel_el = 0.0
		_last_drag_msec = Time.get_ticks_msec()
		return true
	if not _mouse_drag or event.button_index != _mouse_button_index:
		return false
	_mouse_drag = false
	if _press_target != "":
		if _target_at(event.position) == _press_target:
			_activate(_press_target)
		_press_target = ""
		_tap_possible = false
		return true
	if _tap_possible and _tap_start.distance_to(event.position) <= TAP_MAX_PX:
		tap_at(event.position)
		_vel_az = 0.0
		_vel_el = 0.0
	_tap_possible = false
	return true


var _mouse_button_index := MOUSE_BUTTON_NONE


## Drags turn the heading directly (no lag under the finger); the
## last drag speed is remembered so the view coasts a little on
## release. Degrees per pixel follow the cab look sensitivity.
func _apply_drag(relative: Vector2) -> void:
	var sens := rad_to_deg(3.0 / maxf(1.0, minf(_size.x, _size.y)))
	var d_az := relative.x * sens
	var d_el := -relative.y * sens
	az_deg = wrapf(az_deg + d_az, 0.0, 360.0)
	el_deg = clampf(el_deg + d_el, MIN_EL_DEG, MAX_EL_DEG)
	_goto_north = false
	_vm.note_motion()
	var now := Time.get_ticks_msec()
	var dt := float(now - _last_drag_msec) / 1000.0
	_last_drag_msec = now
	if dt > 0.005 and dt < 0.5:
		var inst_az := clampf(d_az / dt, -240.0, 240.0)
		var inst_el := clampf(d_el / dt, -240.0, 240.0)
		_vel_az = lerpf(_vel_az, inst_az, 0.4)
		_vel_el = lerpf(_vel_el, inst_el, 0.4)
	update_camera(0.0)


## Drops tracked pointers (focus loss, modal takeover): the mode
## stays, the gesture just ends.
func cancel_pointer() -> void:
	if _telescope != null:
		_telescope.cancel_pointer()
	_touches.clear()
	_drag_pointer = -2
	_mouse_drag = false
	_press_target = ""
	_tap_possible = false
	_vel_az = 0.0
	_vel_el = 0.0


## --- Picking ---

## Picks whatever the tap at a logical screen point means: the
## ranked SkyPicker candidates in order, skipping the ones hidden
## behind terrain or buildings (mesh raycasts over the static
## scenery, capped per tap). A repeated tap near the same point
## cycles to the next visible candidate. Empty sky clears the
## selection. Returns the chosen descriptor ({} = none).
func tap_at(point: Vector2) -> Dictionary:
	if not active:
		return {}
	var camera: Camera3D = _vm.view.camera
	var sky = _vm.view.astronomical_sky
	if sky == null:
		return {}
	var dir := camera.project_ray_normal(_to_viewport_point(point))
	var objects: Array = sky.visible_sky_objects(true, SkyPicker.DEFAULT_STAR_MAG_LIMIT)
	for entry in objects:
		var descriptor: Dictionary = entry
		var kind := str(descriptor.get("kind", ""))
		if kind == "moon":
			descriptor["angular_radius_deg"] = rad_to_deg(sky.moon_angular_radius_rad())
		elif kind == "sun":
			descriptor["angular_radius_deg"] = rad_to_deg(sky.sun_angular_radius_rad())
		elif kind == "constellation":
			# Unify on angular_radius_deg (the picker's input name);
			# the layer descriptor carries radius_deg.
			var radius := float(descriptor.get("radius_deg", descriptor.get("angular_radius_deg", 0.0)))
			if radius > 0.0:
				descriptor["angular_radius_deg"] = radius
	var tolerance := SkyPicker.tolerance_deg(fov_deg, maxf(1.0, _size.y))
	var ranked := SkyPicker.ranked_candidates(dir, objects, tolerance, SkyPicker.DEFAULT_STAR_MAG_LIMIT)
	var now := Time.get_ticks_msec()
	var start := 0
	if not selected.is_empty() and ranked.size() > 1 \
			and point.distance_to(_last_tap_point) <= CYCLE_RADIUS_PX \
			and now - _last_tap_msec <= CYCLE_WINDOW_MSEC:
		var selected_id := str(selected.get("id", ""))
		for i in ranked.size():
			if str((ranked[i]["descriptor"] as Dictionary).get("id", "")) == selected_id:
				start = i + 1
				break
	_last_tap_point = point
	_last_tap_msec = now
	var tries := mini(ranked.size(), OCCLUSION_RAYS_MAX)
	for k in tries:
		var candidate: Dictionary = ranked[(start + k) % ranked.size()]
		var descriptor: Dictionary = candidate["descriptor"]
		var target: Vector3 = descriptor.get("dir", Vector3.ZERO)
		if target.length_squared() <= 0.0:
			continue
		# Occlusion ray: the tap ray itself for constellations (the
		# finger's actual direction, review P3), each point object's
		# own direction otherwise.
		var ray_dir := dir if str(descriptor.get("kind", "")) == "constellation" else target.normalized()
		if VehiclePick.occludes(_vm.view, _eye, ray_dir, SKY_FAR * 0.98):
			continue
		var previous_kind := str(selected.get("kind", ""))
		selected = descriptor.duplicate()
		var containing := ""
		if str(selected.get("kind", "")) != "constellation":
			containing = _containing_constellation(target, ranked)
		_sync_constellation_selection(previous_kind, containing)
		_play_voice_for(selected)
		sky_object_selected.emit(selected.duplicate())
		if _overlay != null:
			_overlay.queue_redraw()
		return selected.duplicate()
	_clear_selection()
	return {}


## Tap at the screen centre (capture tooling and tests).
func select_at_center() -> Dictionary:
	return tap_at(_size * 0.5)


## The constellation (from the ranked candidates) whose radius
## contains the picked point object's direction, "" when none.
## The point object wins the tap; this only drives the gentle
## layer highlight that follows.
func _containing_constellation(obj_dir: Vector3, ranked: Array) -> String:
	var best := ""
	var best_eff := INF
	for candidate in ranked:
		var descriptor: Dictionary = candidate["descriptor"]
		if str(descriptor.get("kind", "")) != "constellation":
			continue
		var radius := SkyPicker.angular_radius_of(descriptor)
		if radius <= 0.0:
			continue
		var center_value = descriptor.get("dir", Vector3.ZERO)
		if not center_value is Vector3:
			continue
		var effective := SkyPicker.angular_distance_deg(obj_dir, center_value) - radius
		if effective <= 0.0 and effective < best_eff:
			best_eff = effective
			best = str(descriptor.get("body_key", ""))
	return best


## Drives the constellation layer from the tap outcome:
## - a constellation pick selects it on the layer (artwork reveal);
##   the style-C reveal applies only while the art mode shows the
##   selected constellation alone - in "all" mode the gentle style
##   is never overridden (review P2 #6);
## - a point pick inside a constellation highlights its lines only,
##   via the defensive set_highlighted API when the parallel layer
##   thread has landed it (never via set_selected: no artwork);
## - any other pick or a clear hides both again, and restores the
##   style that was live before the pick forced C.
func _sync_constellation_selection(previous_kind: String, containing_id := "") -> void:
	var sky = _constellation_sky()
	if sky == null:
		return
	if str(selected.get("kind", "")) == "constellation":
		_highlighted = ""
		_set_highlighted_layer("")
		var art_mode := str(sky.state.constellation_art_mode) if sky.state != null else "selected"
		if art_mode == "off":
			sky.set_constellation_art_mode("selected")
			art_mode = "selected"
		if art_mode == "selected":
			if not _style_forced:
				_pre_pick_style = str(sky.state.constellation_style) if sky.state != null else "B"
			_style_forced = true
			sky.set_constellation_style("C")
		sky.set_constellation_selected(str(selected.get("body_key", "")))
	elif not containing_id.is_empty():
		_restore_pick_style()
		if previous_kind == "constellation":
			sky.set_constellation_selected("")
		_highlighted = containing_id
		_set_highlighted_layer(containing_id)
	elif previous_kind == "constellation" or not _highlighted.is_empty():
		_highlighted = ""
		_set_highlighted_layer("")
		_restore_pick_style()
		sky.set_constellation_selected("")


## Routes the line-only highlight through AstronomicalSky: it
## stores constellation_highlighted and re-applies it every enabled
## frame in _update_constellations (calling the layer directly
## would be erased by the next frame's sync, review P1 #1).
func _set_highlighted_layer(body_key: String) -> bool:
	var sky = _constellation_sky()
	if sky == null or not sky.has_method("set_constellation_highlighted"):
		return false
	sky.set_constellation_highlighted(body_key)
	return true


## Restores the constellation style that was live before a pick
## forced style C (only when this explorer forced it).
func _restore_pick_style() -> void:
	if not _style_forced:
		return
	_style_forced = false
	var style := _pre_pick_style
	_pre_pick_style = ""
	if style not in ["A", "B", "C"]:
		return
	var sky = _constellation_sky()
	if sky != null:
		sky.set_constellation_style(style)


## --- Spoken names (Etapa IV-D) ---
##
## The voice node is created lazily at the first real play; with the
## default-off preference nothing is loaded and no player exists.
## The live SkyState preference is synced into the node before
## every play (SkyVoice reads no file). A fast new pick replaces
## the previous sentence inside the single player (no pile-up),
## and muted SFX is honored by SkyVoice itself.


## True when the spoken-names preference is on (live SkyState read).
func voice_enabled() -> bool:
	return _vm != null and _vm.world != null and _vm.world.sky_state != null \
		and _vm.world.sky_state.voice_enabled


## The lazy voice node, or null while never played (tests/diagnostics).
func voice_node() -> Node:
	return _voice


## Plays the spoken name for a fresh pick when the preference is
## on; a no-op in the default-off state.
func _play_voice_for(descriptor: Dictionary) -> void:
	# A pick without its own sentence (or with the voice off) still
	# cancels the previous pick's sentence (playing or still loading).
	if not voice_enabled():
		_stop_voice()
		return
	var key := SkyVoiceScript.voice_key_for(descriptor)
	if key.is_empty():
		_stop_voice()
		return
	if _voice == null:
		_voice = SkyVoiceScript.new()
		add_child(_voice)
	_voice.voice_enabled = true
	_voice.play(key)


## Stops any playing sentence (mode exit, preference turned off).
func _stop_voice() -> void:
	if _voice != null:
		_voice.stop()


## --- Live selection (review P2 #8) ---

## Re-reads the picked object's direction (and constellation
## fields) by id from a fresh visible_sky_objects() snapshot,
## throttled to 200 ms and driven from update_camera. The pick
## clears itself when the object sets below the horizon or
## vanishes (day break, classic sky); the ring then follows the
## object as time flows instead of freezing at the tap moment.
func refresh_selection_dir() -> void:
	if not active or selected.is_empty():
		return
	var now := Time.get_ticks_msec()
	if _selected_refresh_msec != 0 and now - _selected_refresh_msec < 200:
		return
	_selected_refresh_msec = now
	var sky = _vm.view.astronomical_sky if _vm.view != null else null
	if sky == null:
		return
	var selected_id := str(selected.get("id", ""))
	if selected_id.begins_with("star:faint:"):
		# Telescope-only stars are not in visible_sky_objects():
		# re-point from the stored J2000 vector, clear when set.
		if selected.get("j2000_dir") is Vector3 and sky._has_basis:
			var fresh_dir: Vector3 = (sky._last_basis * (selected["j2000_dir"] as Vector3)).normalized()
			if fresh_dir.y > 0.0 and sky.explorer_available():
				selected["dir"] = fresh_dir
				return
		_clear_selection()
		return
	for entry in sky.visible_sky_objects(true, SkyPicker.DEFAULT_STAR_MAG_LIMIT):
		var fresh: Dictionary = entry
		if str(fresh.get("id", "")) != selected_id:
			continue
		var kind := str(fresh.get("kind", ""))
		if kind == "moon":
			fresh["angular_radius_deg"] = rad_to_deg(sky.moon_angular_radius_rad())
		elif kind == "sun":
			fresh["angular_radius_deg"] = rad_to_deg(sky.sun_angular_radius_rad())
		elif kind == "constellation":
			var radius := float(fresh.get("radius_deg", fresh.get("angular_radius_deg", 0.0)))
			if radius > 0.0:
				fresh["angular_radius_deg"] = radius
		selected = fresh.duplicate()
		return
	# Vanished from the visible snapshot: day broke, the sky went
	# classic, or the object set below the horizon.
	_clear_selection()


func _clear_selection() -> void:
	# Deselecting silences the old sentence, even one still loading.
	_stop_voice()
	if selected.is_empty():
		return
	var previous_kind := str(selected.get("kind", ""))
	selected = {}
	_sync_constellation_selection(previous_kind)
	sky_selection_cleared.emit()
	if _overlay != null:
		_overlay.queue_redraw()


## Exact inverse of _to_viewport_point (container offset divided
## out, viewport scale divided back): SubViewport pixels to the
## logical overlay point - used for the selection ring so it sits
## exactly where the projection puts the object (review P2 #8).
func _to_logical_point(point: Vector2) -> Vector2:
	var container: SubViewportContainer = _vm.container
	var viewport: SubViewport = _vm.viewport
	var scale := Vector2(viewport.size) / (container.size * container.scale)
	return point / scale + container.position


## Selection geometry in logical overlay pixels: {center, radius}
## of the picked object, or {} when nothing is picked or the
## object is behind the camera. The ring uses it for point
## objects; a picked constellation gets no ring (its artwork and
## lines are the feedback) but keeps the optional name label
## anchored here (review P2 #1).
func _selection_geometry() -> Dictionary:
	if selected.is_empty():
		return {}
	var dir_value = selected.get("dir", Vector3.ZERO)
	if not dir_value is Vector3:
		return {}
	var dir: Vector3 = dir_value
	if dir.length_squared() <= 0.0:
		return {}
	var camera: Camera3D = _vm.view.camera
	var target := _eye + dir.normalized() * 100.0
	if camera.is_position_behind(target):
		return {}
	var center: Vector2 = _to_logical_point(camera.unproject_position(target))
	var radius_deg := SkyPicker.angular_radius_of(selected)
	if radius_deg <= 0.0:
		radius_deg = 0.18
	# Radius from the projection of a point offset by the angular
	# radius (the exact inverse of the forward mapping, not an
	# fov approximation): a right-vector offset of tan(radius).
	var right := camera.global_transform.basis.x.normalized()
	var edge := _eye + (dir.normalized() + right * tan(deg_to_rad(radius_deg))) * 100.0
	var edge_point: Vector2 = _to_logical_point(camera.unproject_position(edge))
	var radius_px := center.distance_to(edge_point)
	var radius := clampf(radius_px, 18.0 * _scale, 110.0 * _scale)
	return {"center": center, "radius": radius}


## Ring geometry for point picks; {} for a constellation pick (no
## big ring there - artwork and lines are its feedback).
func selection_ring() -> Dictionary:
	if str(selected.get("kind", "")) == "constellation":
		return {}
	return _selection_geometry()


## Name-label anchor geometry for every pick kind, constellation
## included (review P2 #1): the label must survive the ring's
## removal for constellations.
func selection_label_geometry() -> Dictionary:
	return _selection_geometry()


## Logical canvas point to SubViewport pixels, the same mapping
## ViewMode._capture_tap uses for vehicle picking.
func _to_viewport_point(point: Vector2) -> Vector2:
	var container: SubViewportContainer = _vm.container
	var viewport: SubViewport = _vm.viewport
	var scale := Vector2(viewport.size) / (container.size * container.scale)
	return (point - container.position) * scale


## --- Overlay painting ---

const _INK := Color("f2e8ce")
const _PLATE := Color(0.10, 0.16, 0.19, 0.78)
const _NORTH := Color("d84a3a")


func _paint() -> void:
	if _overlay == null:
		return
	if not active:
		if _entry_visible:
			_draw_entry()
		return
	if _telescope_on():
		_telescope.paint(_overlay)
		return
	_draw_selection_ring()
	var state = _vm.world.sky_state
	if state != null and state.compass:
		_draw_compass()
	_draw_slot("compass_toggle", 1.0 if state != null and state.compass else 0.38)
	_draw_slot("lines", _mode_alpha("lines"))
	_draw_slot("pictures", _mode_alpha("art"))
	_draw_slot("telescope", 1.0)
	_draw_back()


func _plate(rect: Rect2) -> void:
	var center := rect.get_center()
	var radius := minf(rect.size.x, rect.size.y) * 0.5
	_overlay.draw_circle(center, radius, _PLATE)
	_overlay.draw_arc(center, radius, 0.0, TAU, 40, Color(_INK, 0.55), maxf(1.5, 2.0 * _scale), true)


func _star_points(center: Vector2, outer: float, inner: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 8:
		var angle := -PI * 0.5 + TAU * float(i) / 8.0
		var r := outer if i % 2 == 0 else inner
		points.append(center + Vector2(cos(angle), sin(angle)) * r)
	return points


func _draw_entry() -> void:
	var rect := entry_rect()
	_plate(rect)
	var center := rect.get_center()
	var r := minf(rect.size.x, rect.size.y) * 0.32
	_overlay.draw_colored_polygon(_star_points(center, r, r * 0.38), Color("f5cf6b"))
	_overlay.draw_circle(center + Vector2(r * 0.55, r * 0.45), r * 0.16, Color("f5cf6b"))


func _draw_back() -> void:
	var rect: Rect2 = _rects.get("back", Rect2())
	if rect.size.x <= 0.0:
		return
	_plate(rect)
	var center := rect.get_center()
	var r := rect.size.x * 0.5
	var ink := Color(_INK, 0.95)
	var head := PackedVector2Array([
		center + Vector2(r * 0.30, -r * 0.34),
		center + Vector2(-r * 0.22, 0.0),
		center + Vector2(r * 0.30, r * 0.34),
	])
	_overlay.draw_polyline(head, ink, maxf(2.0, 5.0 * _scale), true)
	_overlay.draw_line(center + Vector2(-r * 0.22, 0.0), center + Vector2(r * 0.38, 0.0), ink, maxf(2.0, 5.0 * _scale), true)


## Layer-mode alpha for the slot icons: full for "all", dimmed for
## "selected", faint for "off" (and whenever the API is absent).
## Field names are the keys of _constellation_modes() ("lines"/"art").
func _mode_alpha(field: String) -> float:
	var modes := _constellation_modes()
	if modes.is_empty():
		return 0.38
	match str(modes.get(field, "off")):
		"all":
			return 1.0
		"selected":
			return 0.65
		_:
			return 0.38


func _draw_slot(name: String, alpha: float) -> void:
	var rect: Rect2 = _rects.get(name, Rect2())
	if rect.size.x <= 0.0:
		return
	_plate(rect)
	var ink := Color(_INK, alpha)
	var center := rect.get_center()
	var r := rect.size.x * 0.5
	var w := maxf(1.5, 3.0 * _scale)
	match name:
		"compass_toggle":
			_overlay.draw_arc(center, r * 0.62, 0.0, TAU, 32, ink, w, true)
			var tip := PackedVector2Array([
				center + Vector2(0.0, -r * 0.52),
				center + Vector2(r * 0.16, 0.0),
				center + Vector2(-r * 0.16, 0.0),
			])
			_overlay.draw_colored_polygon(tip, Color(_NORTH, alpha))
			_overlay.draw_circle(center, r * 0.07, ink)
		"lines":
			var a := center + Vector2(-r * 0.42, r * 0.30)
			var b := center + Vector2(0.0, -r * 0.42)
			var c := center + Vector2(r * 0.42, r * 0.24)
			_overlay.draw_line(a, b, ink, w, true)
			_overlay.draw_line(b, c, ink, w, true)
			_overlay.draw_line(a, c, ink, w, true)
			for point in [a, b, c]:
				_overlay.draw_circle(point, r * 0.09, ink)
		"telescope":
			# Angled tube on a tripod: trapezoid body, small
			# eyepiece nub, two splayed legs.
			var tube := PackedVector2Array([
				center + Vector2(-r * 0.48, -r * 0.30),
				center + Vector2(r * 0.28, -r * 0.46),
				center + Vector2(r * 0.44, -r * 0.18),
				center + Vector2(-r * 0.32, -r * 0.02),
			])
			_overlay.draw_colored_polygon(tube, ink)
			_overlay.draw_line(center + Vector2(-r * 0.34, -r * 0.04), center + Vector2(-r * 0.52, r * 0.08), ink, w, true)
			_overlay.draw_line(center + Vector2(-r * 0.10, r * 0.02), center + Vector2(-r * 0.06, r * 0.44), ink, w, true)
			_overlay.draw_line(center + Vector2(-r * 0.10, r * 0.02), center + Vector2(r * 0.20, r * 0.40), ink, w, true)
		"pictures":
			var frame := Rect2(center - Vector2(r * 0.44, r * 0.36), Vector2(r * 0.88, r * 0.72))
			_overlay.draw_rect(frame, ink, false, w)
			_overlay.draw_circle(frame.position + Vector2(frame.size.x * 0.24, frame.size.y * 0.30), r * 0.09, ink)
			var hill := PackedVector2Array([
				frame.position + Vector2(0.0, frame.size.y),
				frame.position + frame.size * Vector2(0.38, 0.45),
				frame.position + frame.size * Vector2(0.68, 0.72),
				frame.position + Vector2(frame.size.x, frame.size.y),
			])
			_overlay.draw_polyline(hill, ink, w, true)


func _draw_compass() -> void:
	var rect := compass_rect()
	if rect.size.x <= 0.0:
		return
	var center := rect.get_center()
	var radius := rect.size.x * 0.38
	_plate(rect)
	var font := _overlay.get_theme_default_font()
	var font_size := int(round(15.0 * _scale))
	var letters := {"S": 0.0, "V": 90.0, "J": 180.0, "Z": 270.0}
	for letter in letters:
		var world_az: float = letters[letter]
		var is_north: bool = letter == "S"
		var ink := Color(_NORTH, 0.95) if is_north else Color(_INK, 0.85)
		var tip := compass_point(world_az, az_deg, center, radius)
		_overlay.draw_line(center, tip, ink, maxf(1.5, 3.0 * _scale), true)
		var at := compass_point(world_az, az_deg, center, radius * 1.22)
		_overlay.draw_string(font, Vector2(at.x - 12.0 * _scale, at.y + font_size * 0.35),
			letter, HORIZONTAL_ALIGNMENT_CENTER, 24.0 * _scale, font_size, ink)
	# Polaris hint: a small four-point star rides the north arm.
	var polar := compass_point(0.0, az_deg, center, radius * 0.55)
	_overlay.draw_colored_polygon(_star_points(polar, radius * 0.18, radius * 0.07), Color(_NORTH, 0.95))
	_overlay.draw_circle(center, maxf(1.5, 3.0 * _scale), Color(_INK, 0.9))


func _draw_selection_ring() -> void:
	var ring := _selection_geometry()
	if ring.is_empty():
		return
	var sp: Vector2 = ring["center"]
	var r: float = ring["radius"]
	if str(selected.get("kind", "")) != "constellation":
		_overlay.draw_circle(sp, r, Color(1.0, 0.95, 0.80, 0.10))
		_overlay.draw_arc(sp, r, 0.0, TAU, 48, Color(1.0, 0.97, 0.88, 0.95), maxf(1.5, 3.0 * _scale), true)
	var state = _vm.world.sky_state
	if state != null and state.names_enabled:
		var text := str(selected.get("name_cs", ""))
		if text.is_empty():
			text = SkyPicker.display_name(str(selected.get("name_key", "")))
		if not text.is_empty():
			var font := _overlay.get_theme_default_font()
			var font_size := int(round(19.0 * _scale))
			var baseline := sp.y - r - 10.0 * _scale
			var origin := Vector2(sp.x - 120.0 * _scale, baseline)
			_overlay.draw_string(font, origin + Vector2(1.5, 1.5), text, HORIZONTAL_ALIGNMENT_CENTER, 240.0 * _scale, font_size, Color(0.05, 0.08, 0.10, 0.85))
			_overlay.draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_CENTER, 240.0 * _scale, font_size, Color("f2e8ce"))
