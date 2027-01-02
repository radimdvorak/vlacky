extends Node
## Sky Explorer observation mode (Etapa IV-C): a calm first-person sky
## look inside the existing 3D view, owned by ViewMode. Observation
## always happens from a balloon (never from a figure or vehicle):
## one big star button enters it from the landscape overview (the
## balloon floats above the view centre) and from the cab (the
## balloon rises above the subject's place at that moment and stays
## there; it does not follow). The balloon floats just above the
## highest static scenery, so roofs and trees stay a foreground at
## the bottom of the frame instead of hiding the sky. A tap on the
## landscape below the horizon sends the balloon floating there.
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
## An observatory is the second way in (`enter` with an origin, see
## observatory_visit.gd): the camera first glides from where it is to
## just above that tower's dome, then the same observation begins.
## The eye stays there (no balloon, no flight), and leaving tells the
## origin, which closes the dome and may return to the map. A press
## during the glide leaves at once.
##
## Inactive cost: no _process of its own (ViewMode's loop drives
## `update_camera` only while active), one hidden overlay Control
## that redraws only when the entry visibility flips.
##
## Constellations (IV-A/B merged, Variant B thumb zones): one
## 3-state button cycles off -> lines -> lines+artwork through
## AstronomicalSky's set_constellation_* convenience (which writes
## SkyState, the source refresh() syncs the lazily created layer
## from). Entering stages state 1 - kids scope, lines on for every
## available constellation, artwork only for the selected one -
## and leaving restores whatever modes were set before. A tap that
## lands in a constellation's radius (SkyPicker ranks it below
## every point object) selects it and reveals its style-C artwork
## with the layer's own fade; picking anything else, or empty sky,
## deselects. The compass disc's visibility stays with the sky
## preference (Obloha), not with a HUD slot. A picked point object
## inside a constellation keeps the point selection (ring on the
## star) but also marks that constellation in the layer, so its
## lines are gently boosted - the child sees where the star belongs.

const SkyPicker := preload("res://scripts/astronomy/sky_picker.gd")
const VehiclePick := preload("res://scripts/view3d/vehicle_pick.gd")
const SkyVoiceScript := preload("res://scripts/sky_voice.gd")
const SkyTelescope := preload("res://scripts/view3d/sky_telescope.gd")
const CelestialCatalog := preload("res://scripts/astronomy/celestial_catalog.gd")
const CelestialResolver := preload("res://scripts/astronomy/celestial_resolver.gd")
const CelestialGuide := preload("res://scripts/view3d/celestial_guide.gd")
const CelestialMarkers := preload("res://scripts/view3d/celestial_markers.gd")
const SkyMath := preload("res://scripts/astronomy/sky_math.gd")
const SunMoon := preload("res://scripts/astronomy/sun_moon.gd")
const WorldScale := preload("res://scripts/world_scale.gd")
const Icons := preload("res://scripts/ui/icons.gd")

signal sky_object_selected(descriptor: Dictionary)
signal sky_selection_cleared

## Pitch limits: down to -60 degrees so the child can see and tap
## the landscape below the balloon, up to the zenith; the yaw/pitch
## basis construction has no singularity at the zenith, so looking
## straight up never flips.
const MIN_EL_DEG := -60.0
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
## Balloon float height: just above the highest static scenery top
## plus this clearance, with a sensible minimum over an empty
## meadow. Measured on the gallery village: at eye y >= 3.85 no
## azimuth is hidden, while at 7.6 the built landscape vanishes
## from the frame - so just above the roofs, not higher.
const BALLOON_CLEARANCE := 1.5
const BALLOON_MIN_HEIGHT := 4.0
## Landscape taps clamp to the world ground plate grown by this
## margin (3D units): taps near the horizon would otherwise fly away.
const BALLOON_MARGIN := 8.0
const SKY_FAR := 250.0
## The glide to an observatory: calm, a little longer from far away.
const APPROACH_MIN_SECONDS := 2.4
const APPROACH_MAX_SECONDS := 3.6
## Lower than the balloon's 35°: the horizon stays in the frame.
const OBSERVATORY_EL_DEG := 18.0
## Height of the tower's slit above its ground, the glide's first aim.
const SLIT_HEIGHT := 1.45
const _INERTIA_DECAY := 2.5

var active := false
## True while the camera still glides to an observatory: no HUD yet.
var approaching := false
## The observatory entered from ({} = the balloon), see `enter`.
var _origin: Dictionary = {}
var _approach_from := Transform3D.IDENTITY
var _approach_control := Vector3.ZERO
var _approach_elapsed := 0.0
var _approach_duration := APPROACH_MIN_SECONDS
var _approach_fov := 60.0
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
var _saved_camera: Dictionary = {}
var _saved_constellation: Dictionary = {}
var _from_mode := -1
var _eye := Vector3.ZERO
## Balloon state: float height above the ground (recomputed on
## entry and after a static rebuild, never per frame) and the
## current eased flight to a tapped landscape destination.
var _balloon_height := BALLOON_MIN_HEIGHT
var _balloon_from := Vector3.ZERO
var _balloon_to := Vector3.ZERO
var _balloon_m0 := Vector3.ZERO
var _balloon_vel := Vector3.ZERO
var _balloon_elapsed := 0.0
var _balloon_duration := 1.0
var _balloon_flying := false
var _balloon_ring_msec := 0
var _static_builds_seen := -1
## Completed ModelLOD passes recorded when a rebuild was first
## noticed; -1 = no rebuild pending (see _step_balloon).
var _lod_passes_seen := -1
## Balloon-height scenery scans so far (diagnostics/tests):
## exactly one per entry and per finished rebuild - the height
## is measured once, never polled (review P2-1).
var balloon_height_scans := 0
var _vel_az := 0.0
var _vel_el := 0.0
var _glide_active := false
var _glide_elapsed := 0.0
var _glide_duration := 1.0
var _glide_start_az := 0.0
var _glide_start_el := 0.0
var _glide_target_az := 0.0
var _glide_target_el := 0.0
var _glide_provider: Callable = Callable()
var _guide := CelestialGuide.new()
var _atlas_panel = null
var _atlas_restore_after_telescope := false
var _drawn_marker_ids: Dictionary = {}
var _markers_painted := false
## Per-locale caches for the compass letters and marker names, so a
## frame never re-translates them; rebuilt on a language switch
## (refresh_texts clears them, the locale compare is the backstop).
var _compass_cache: Dictionary = {}
var _compass_cache_locale := ""
var _marker_name_cache: Dictionary = {}
var _marker_name_locale := ""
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
	# Out-of-scope HUD (localization step 2): stays Czech in English mode.
	_overlay.auto_translate_mode = Control.AUTO_TRANSLATE_MODE_DISABLED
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
	var margin := 16.0 * s
	# Entry medallion (inactive): 62 px under the Environment button,
	# at the same right margin (12 px) as that button.
	var entry_unit := 62.0 * s
	_rects["entry"] = Rect2(size.x - entry_unit - 12.0 * s, top_y, entry_unit, entry_unit)
	# Thumb zones (Variant B): compass at the top-right, then the
	# Layers group (constellations, markers), a group gap with a
	# divider, and the Tools group (telescope, Sky Date entry under
	# it - that rect is owned by the Sky Date bar). On short screens
	# the whole column shrinks together so everything fits above the
	# bottom margin; at normal heights the sizes are unchanged.
	var compass_d := 116.0 * s
	var btn := 64.0 * s
	var gap := 12.0 * s
	var top_gap := 14.0 * s
	var group_gap := 22.0 * s
	var column_inner := compass_d + top_gap + btn + gap + btn + group_gap + btn + gap + btn
	var column_h := margin + column_inner + margin
	if column_h > size.y and column_inner > 0.0:
		var factor := clampf((size.y - margin * 2.0) / column_inner, 0.45, 1.0)
		compass_d *= factor
		btn *= factor
		gap *= factor
		top_gap *= factor
		group_gap *= factor
	var compass_rect := Rect2(size.x - compass_d - margin, margin, compass_d, compass_d)
	_rects["compass"] = compass_rect
	var slot_x := size.x - btn - margin
	var y := compass_rect.end.y + top_gap
	_rects["constellations"] = Rect2(slot_x, y, btn, btn)
	y += btn + gap
	_rects["markers"] = Rect2(slot_x, y, btn, btn)
	y += btn + group_gap
	_rects["telescope"] = Rect2(slot_x, y, btn, btn)
	# Bottom-left thumb zone: Back (74 px) with the atlas button
	# (64 px) directly above it, both shrinking together on short
	# screens like the right column.
	var back := 74.0 * s
	var lbtn := 64.0 * s
	var lgap := 12.0 * s
	var left_inner := back + lgap + lbtn
	if margin + left_inner + margin > size.y and left_inner > 0.0:
		var lf := clampf((size.y - margin * 2.0) / left_inner, 0.45, 1.0)
		back *= lf
		lbtn *= lf
		lgap *= lf
	var back_rect := Rect2(margin, size.y - back - margin, back, back)
	_rects["back"] = back_rect
	_rects["atlas"] = Rect2(margin + (back - lbtn) * 0.5, back_rect.position.y - lgap - lbtn, lbtn, lbtn)
	if _overlay != null:
		_overlay.queue_redraw()


func compass_rect() -> Rect2:
	return _rects.get("compass", Rect2())


func entry_rect() -> Rect2:
	return _rects.get("entry", Rect2())


func telescope_rect() -> Rect2:
	return _rects.get("telescope", Rect2())


func atlas_button_rect() -> Rect2:
	return _rects.get("atlas", Rect2())


func markers_button_rect() -> Rect2:
	return _rects.get("markers", Rect2())


func constellations_button_rect() -> Rect2:
	return _rects.get("constellations", Rect2())


## 3-state toggle value for the icon dots: 0 = off, 1 = lines
## (artwork for the selected constellation only), 2 = lines plus
## artwork for all. Any other live combination (e.g. a pick that
## revealed the selected artwork while the lines are off) reads as
## the middle state it most resembles.
func constellation_toggle_state() -> int:
	var modes := _constellation_modes()
	if modes.is_empty():
		return 0
	if str(modes.get("lines", "off")) == "off" and str(modes.get("art", "off")) == "off":
		return 0
	if str(modes.get("art", "")) == "all":
		return 2
	return 1


## Markers toggle value for the icon dots: 0 = off, 1 = symbols,
## 2 = names.
func markers_toggle_state() -> int:
	match markers_mode():
		"symbols":
			return 1
		"names":
			return 2
		_:
			return 0


func guide() -> CelestialGuide:
	return _guide


func bind_atlas_panel(panel) -> void:
	_atlas_panel = panel
	if _atlas_panel != null and _atlas_panel.has_method("bind"):
		_atlas_panel.bind(self, _guide)
	if _atlas_panel != null:
		_atlas_panel.object_tapped.connect(_on_atlas_object_tapped)
		_atlas_panel.find_requested.connect(_on_atlas_find_requested)
		_atlas_panel.telescope_requested.connect(_on_atlas_telescope_requested)
		_atlas_panel.good_time_requested.connect(_on_atlas_good_time_requested)
		_atlas_panel.good_time_accepted.connect(_on_atlas_good_time_accepted)
		if _atlas_panel.has_signal("eclipse_requested"):
			_atlas_panel.eclipse_requested.connect(_on_atlas_eclipse_requested)


func _atlas_open() -> bool:
	return _atlas_panel != null and bool(_atlas_panel.opened)


## True when the open Atlas shelf's card covers `rect` (narrow
## portrait: the full-width shelf lifts only above the left
## thumb zone, so it can reach the right column). Covered
## controls hide instead of peeking from under the shelf - the
## same rule the Sky Date entry already follows, and the shelf
## owns those taps while open (review P2-1).
func _atlas_covers(rect: Rect2) -> bool:
	if rect.size.x <= 0.0 or not _atlas_open():
		return false
	if not is_instance_valid(_atlas_panel) or not _atlas_panel.has_method("card_rect"):
		return false
	return _atlas_panel.card_rect().intersects(rect)


## True while a finger (or the mouse) is held on the sky: the atlas
## shelf asks before arming a press of its own.
func has_active_touch() -> bool:
	return not _touches.is_empty() or _mouse_drag


## True while a pointer *other than* `pointer` is held on the sky
## (mouse drag counts as pointer -1): a new press of the same index
## proves an older lost-release record of that index is stale, so it
## must not block the press — see drop_stale_touch.
func has_active_touch_other(pointer: int) -> bool:
	for idx in _touches.keys():
		if int(idx) != pointer:
			return true
	return _mouse_drag and pointer != -1


## Drops the sky record of `pointer` (touch index, or -1 for the
## mouse): called when a fresh press of the same index arrives on
## the atlas shelf, which proves the earlier touch is gone above.
func drop_stale_touch(pointer: int) -> void:
	if pointer == -1:
		if _mouse_drag:
			_mouse_drag = false
			_mouse_button_index = MOUSE_BUTTON_NONE
			_press_target = ""
			_tap_possible = false
		return
	if _touches.has(pointer):
		_touches.erase(pointer)
	if _drag_pointer == pointer:
		if _touches.is_empty():
			_drag_pointer = -2
			_press_target = ""
			_tap_possible = false
		else:
			_drag_pointer = int(_touches.keys()[0])
			_tap_possible = false


## A fresh press of the panel's held index on the sky proves the
## shelf record of that index is stale (its release was lost).
func _drop_stale_atlas_pointer(pointer: int) -> void:
	if _atlas_panel != null and _atlas_panel.has_method("held_pointer") \
			and int(_atlas_panel.held_pointer()) == pointer \
			and _atlas_panel.has_method("drop_stale_pointer"):
		_atlas_panel.drop_stale_pointer(pointer)


## Kills the pending tap/HUD activation of the sky touch in progress
## (a shelf finger took part): the touch may still drag, but its
## release counts as no tap.
func invalidate_tap() -> void:
	_tap_possible = false
	_press_target = ""


## A press on the atlas shelf stops a running glide, like a sky press.
func cancel_glide() -> void:
	_cancel_glide()


## True while a *different* finger than `pointer` is held on the
## atlas shelf (split multi-touch: such a sky touch never taps).
func _atlas_pointer_held_by_other(pointer: int) -> bool:
	if _atlas_panel == null or not _atlas_panel.has_method("held_pointer"):
		return false
	var held: int = int(_atlas_panel.held_pointer())
	return held != -2 and held != pointer


func _sky_state():
	return _vm.world.sky_state if _vm != null and _vm.world != null else null


func markers_mode() -> String:
	return _guide.markers_mode(_sky_state())


func set_markers_mode(mode_value: String) -> void:
	var st = _sky_state()
	if st == null or mode_value not in st.MARKER_MODES:
		return
	st.celestial_markers_mode = mode_value
	_guide.previous_label_sides.clear()
	if mode_value == "off":
		_guide.last_drawn_markers = []
		_drawn_marker_ids.clear()
		_markers_painted = false
	if _vm != null and _vm.world != null and _vm.world.has_method("_save_sky_preference"):
		_vm.world._save_sky_preference()
	var sky = _vm.view.astronomical_sky if _vm != null and _vm.view != null else null
	if sky != null and _guide.is_needed(st, _atlas_open()):
		_guide.refresh(sky, _atlas_open(), true)
	if _overlay != null:
		_overlay.queue_redraw()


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
	return _vm != null and _vm.has_open_popover()


func refresh_entry() -> void:
	# Auto-exit (review P2 #13): the sky went classic or off, or it
	# emptied (night with no Moon and no stars) - the observation
	# mode ends itself (with the usual state restore) instead of
	# showing an empty sky in a mode the child cannot leave but
	# backwards. Day alone never exits: by day the astronomical
	# sky still shows the Sun (and the Moon), so the mode stays.
	if active and _vm != null:
		var sky_now = _vm.view.astronomical_sky if _vm.view != null else null
		if sky_now == null or not sky_now.explorer_available():
			exit()
			return
	var show := false
	# The Environment popover hangs over this corner of the sky:
	# while it is open the star neither draws nor takes taps, so
	# popover buttons under it stay reachable (regression IV-C).
	if not active and _vm != null and _vm.active() and not _vm.preparing and not _popovers_open():
		var sky = _vm.view.astronomical_sky if _vm.view != null else null
		if sky != null:
			show = sky.explorer_available()
	if show != _entry_visible:
		_entry_visible = show
		if _overlay != null:
			_overlay.queue_redraw()
	# A star that stops showing forgets any press still armed on it,
	# so the held finger's later release cannot open the mode after
	# the star returns (e.g. across a cab-picker round trip).
	if not show and _press_target == "entry":
		_press_target = ""
		_entry_pointer = -2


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
		"target_id": _guide.target_id,
		"markers_mode": markers_mode(),
		"atlas_open": _atlas_open(),
		"glide_active": _glide_active,
		"resolve_calls": _guide.resolve_calls,
		"from_mode": _from_mode,
		"eye": _eye,
		"balloon_height": _balloon_height,
		"balloon_flying": _balloon_flying,
		"balloon_to": _balloon_to,
		"telescope": _telescope.snapshot() if _telescope != null and is_instance_valid(_telescope) else {},
		"constellation": _constellation_modes(),
		"constellation_toggle_state": constellation_toggle_state(),
		"markers_toggle_state": markers_toggle_state(),
	}


## --- Enter / leave ---

func from_observatory() -> bool:
	return active and not _origin.is_empty()


## `origin` ({} = the balloon): {"base": ground point of the tower,
## "eye_height", "az_deg": first heading, "left": Callable(go_home)}.
func enter(origin: Dictionary = {}) -> bool:
	if active or _vm == null or _vm.mode == _vm.MAP or _vm.preparing:
		return false
	# Both refusals stand before the handoff, so a failed entry has
	# no side effects (no closed menus, no hidden HUD).
	var sky = _vm.view.astronomical_sky
	if sky == null or not sky.explorer_available():
		return false
	# Entering the observation mode closes every open menu surface
	# (review P1 #3) and hands the camera over; the explorer owns
	# the whole screen from here.
	_saved_camera = _vm.begin_camera_override()
	_saved_constellation = _constellation_modes()
	_from_mode = _vm.mode
	var camera: Camera3D = _vm.view.camera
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
	_cancel_glide()
	_atlas_restore_after_telescope = false
	_origin = origin
	approaching = false
	if origin.is_empty():
		_balloon_height = compute_balloon_height()
		var entry_xz := _entry_xz()
		# The entry point clamps into the flight bounds already here
		# (review P2-2): the overview focus or a cab subject can sit
		# outside the ground plate, and the first flight must ease
		# from inside with no jump. The exact return pose is already
		# safe in the saved-camera snapshot above.
		_eye = _clamp_balloon_xz(Vector3(entry_xz.x, _balloon_height, entry_xz.y))
	else:
		_start_approach(camera)
	_balloon_from = _eye
	_balloon_to = _eye
	_balloon_flying = false
	_balloon_elapsed = 0.0
	_balloon_ring_msec = 0
	_static_builds_seen = _geometry_builds()
	_lod_passes_seen = -1
	active = true
	_touches.clear()
	_drag_pointer = -2
	_mouse_drag = false
	_press_target = ""
	_entry_pointer = -2
	_tap_possible = false
	_style_forced = false
	_pre_pick_style = ""
	_selected_refresh_msec = 0
	if not approaching:
		_begin_observing()
	if _overlay != null:
		_overlay.queue_redraw()
	return true


## The observation itself: layers, art and telescope warm-up.
func _begin_observing() -> void:
	var sky = _vm.view.astronomical_sky
	_apply_constellation_defaults()
	_set_highlighted_layer("")
	if sky.has_method("warm_up_constellation_art"):
		sky.warm_up_constellation_art()
	if sky.sun_dir.y > 0.0:
		# Day entry with the Sun up: decode the solar maps early.
		_ensure_telescope().preload_solar_textures()


func _start_approach(camera: Camera3D) -> void:
	var base: Vector3 = _origin["base"]
	az_deg = fposmod(float(_origin["az_deg"]), 360.0)
	el_deg = OBSERVATORY_EL_DEG
	_approach_fov = camera.fov
	fov_deg = 60.0
	_eye = base + Vector3.UP * float(_origin["eye_height"])
	_approach_from = camera.global_transform
	# The path bends to come in from the slit's side, above the roofs.
	_approach_control = _eye - forward_of(az_deg, 0.0) * 4.0 + Vector3.UP * 1.6
	_approach_elapsed = 0.0
	_approach_duration = clampf(APPROACH_MIN_SECONDS + _approach_from.origin.distance_to(_eye) * 0.03, APPROACH_MIN_SECONDS, APPROACH_MAX_SECONDS)
	approaching = true


## One glide step: eased along a curve, first turning to the open slit,
## then tilting up into the sky where the observation starts.
func _step_approach(delta: float) -> void:
	_vm.note_motion()
	_approach_elapsed += maxf(0.0, delta)
	var u := clampf(_approach_elapsed / _approach_duration, 0.0, 1.0)
	var t := smoothstep(0.0, 1.0, u)
	var at := _approach_from.origin.lerp(_approach_control, t).lerp(_approach_control.lerp(_eye, t), t)
	var slit: Vector3 = Vector3(_origin["base"]) + Vector3.UP * SLIT_HEIGHT
	var aim := slit.lerp(_eye + forward_of(az_deg, el_deg) * 6.0, smoothstep(0.5, 1.0, u))
	var turn := Basis.looking_at(aim - at, Vector3.UP).get_rotation_quaternion()
	var facing := _approach_from.basis.get_rotation_quaternion().slerp(turn, smoothstep(0.0, 0.4, u))
	var pose := Transform3D(Basis(facing), at)
	if u >= 1.0:
		approaching = false
		pose = Transform3D(basis_of(az_deg, el_deg), _eye)
		_begin_observing()
	_vm.apply_camera_override(pose, lerpf(_approach_fov, fov_deg, t), _vm.LANDSCAPE_NEAR, SKY_FAR)
	if _overlay != null:
		_overlay.queue_redraw()


## Leaves the mode. With `restore` the saved 3D state comes back
## (camera parameters, subject, tool); a mode change through
## ViewMode.set_mode passes false because that call rebuilds the
## camera pose itself - only the hidden UI is handed back. The
## camera FOV is restored either way (after the telescope closes,
## so its own restore cannot overwrite it): set_mode rebuilds the
## pose but never touches the FOV, and the eyepiece/pinch FOV
## would otherwise survive into the landscape view.
func exit(restore := true, go_home := true) -> void:
	if not active:
		return
	var origin := _origin
	_origin = {}
	approaching = false
	if _telescope != null and is_instance_valid(_telescope):
		_telescope.close()
	active = false
	_touches.clear()
	_drag_pointer = -2
	_mouse_drag = false
	_press_target = ""
	_entry_pointer = -2
	_tap_possible = false
	_cancel_glide()
	_balloon_flying = false
	_balloon_vel = Vector3.ZERO
	_balloon_m0 = Vector3.ZERO
	_balloon_ring_msec = 0
	_vel_az = 0.0
	_vel_el = 0.0
	_highlighted = ""
	_style_forced = false
	_pre_pick_style = ""
	_atlas_restore_after_telescope = false
	if _atlas_panel != null and _atlas_panel.opened:
		_atlas_panel.close()
	_guide.reset_on_exit()
	_drawn_marker_ids.clear()
	_markers_painted = false
	_clear_selection()
	_set_highlighted_layer("")
	# Leaving the Planetarium closes the Sky Date card UI; a date
	# shifted inside stays active for the session (Main keeps the
	# offset/source — only the card closes).
	if _vm != null and _vm.has_method("close_date_bar"):
		_vm.close_date_bar()
	_stop_voice()
	_restore_constellation(_saved_constellation)
	_saved_constellation = {}
	var saved_camera := _saved_camera
	_saved_camera = {}
	_vm.end_camera_override(saved_camera, restore)
	if _overlay != null:
		_overlay.queue_redraw()
	if not origin.is_empty() and origin.has("left"):
		origin["left"].call(restore and go_home)


## --- Camera ---

## Ground-plane point (XZ as Vector2) the balloon rises above on
## entry: above the view centre from the overview, above the
## followed subject's place at that moment from the cab. The
## balloon never follows the subject afterwards.
func _entry_xz() -> Vector2:
	if _from_mode == _vm.CAB and _vm.view != null:
		var subject = _vm.current_vehicle()
		if subject != null and _vm.view.has_method("pose_frame"):
			var origin: Vector3 = (_vm.view.pose_frame(subject) as Transform3D).origin
			return Vector2(origin.x, origin.z)
	var focus: Vector3 = _vm.camera_focus()
	return Vector2(focus.x, focus.z)


func _geometry_builds() -> int:
	if _vm != null and _vm.view != null:
		return int(_vm.view.geometry_builds)
	return -1


## Completed ModelLOD passes on the view (0 when unavailable):
## the counter the post-rebuild height scan waits on.
func _lod_passes_completed() -> int:
	if _vm != null and _vm.view != null and _vm.view.model_lod != null:
		return int(_vm.view.model_lod.passes_completed)
	return 0


func _lod_enabled() -> bool:
	return _vm != null and _vm.view != null and bool(_vm.view.model_lod_enabled)


## True while a static rebuild is still in flight (the build
## counter already moved, the new scenery is not all in place).
func _build_running() -> bool:
	if _vm != null and _vm.view != null:
		return bool(_vm.view.build_running)
	return false


## Balloon float height now: the top of the highest static scenery
## plus the clearance, at least the meadow minimum. Computed over
## `view.static_root` only - the ground plate (top ~0), the horizon
## ring (outside static_root), vehicles on bridges and every
## non-scenery helper stay out by construction.
func compute_balloon_height() -> float:
	balloon_height_scans += 1
	if _vm == null or _vm.view == null or _vm.view.static_root == null:
		return BALLOON_MIN_HEIGHT
	return balloon_height_for_top(static_top_y(_vm.view.static_root))


static func balloon_height_for_top(top_y: float) -> float:
	return maxf(BALLOON_MIN_HEIGHT, top_y + BALLOON_CLEARANCE)


## Highest world Y over the visible static meshes under `root`
## (0 when there is none). One scan per entry/rebuild, never per
## frame; merged static meshes make it a handful of AABB reads.
static func static_top_y(root: Node) -> float:
	var top := 0.0
	# Accumulated transforms (not global_transform) so the scan also
	# works on a detached subtree; under static_root the world view
	# itself sits at the origin, so accumulated == global there.
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var pair: Array = stack.pop_back()
		var node: Node = pair[0]
		var parent_tf: Transform3D = pair[1]
		var world_tf := parent_tf
		if node is Node3D:
			world_tf = parent_tf * (node as Node3D).transform
		if node is MeshInstance3D:
			var mi := node as MeshInstance3D
			# Shadow-only casters (tunnel shadow shells) are not
			# scenery: the balloon must not climb for geometry
			# nobody can see (review P3-8).
			if mi.visible and mi.mesh != null and mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
				top = maxf(top, (world_tf * mi.mesh.get_aabb()).end.y)
		elif node is MultiMeshInstance3D:
			var mmi := node as MultiMeshInstance3D
			if mmi.visible and mmi.multimesh != null and mmi.multimesh.mesh != null \
					and mmi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
				var box: AABB = mmi.multimesh.mesh.get_aabb()
				var count: int = mmi.multimesh.instance_count if mmi.multimesh.visible_instance_count < 0 else mmi.multimesh.visible_instance_count
				for i in count:
					var inst_tf: Transform3D = world_tf * mmi.multimesh.get_instance_transform(i)
					top = maxf(top, (inst_tf * box).end.y)
					if top >= 10000.0:
						break
		for child in node.get_children():
			if child is Node3D and (child as Node3D).visible:
				stack.append([child, world_tf])
	return top


## Calm flight time for a balloon hop: about 1 s for a short hop,
## up to 2.5 s across the world.
static func balloon_flight_duration(distance: float) -> float:
	return clampf(0.9 + maxf(0.0, distance) * 0.018, 1.0, 2.5)


## Clamps a balloon XZ position to the grown world bounds (the
## same area landscape taps clamp to); unchanged when the world
## bounds are unavailable. Used for the entry point, the flight
## target and the redirect tangent's control point - never for
## stepped positions (review P2-2).
func _clamp_balloon_xz(p: Vector3) -> Vector3:
	var grown := world_bounds_3d().grow(BALLOON_MARGIN)
	if not grown.has_area():
		return p
	return Vector3(clampf(p.x, grown.position.x, grown.end.x), p.y, clampf(p.z, grown.position.y, grown.end.y))


## Starts (or redirects) the eased balloon flight to a ground
## point at the constant float height. Heading, FOV and the sky
## selection are untouched; a drag or pinch during the flight
## keeps looking around.
func start_balloon_flight(destination: Vector3) -> void:
	_balloon_from = _eye
	_balloon_to = _clamp_balloon_xz(Vector3(destination.x, _balloon_height, destination.z))
	_balloon_elapsed = 0.0
	var distance := Vector2(_balloon_to.x - _balloon_from.x, _balloon_to.z - _balloon_from.z).length()
	_balloon_duration = balloon_flight_duration(distance)
	# Continuous redirect: a mid-flight retarget keeps the current
	# velocity as the cubic Hermite start tangent (zero when still,
	# which reduces to the plain smoothstep).
	_balloon_m0 = _balloon_vel * _balloon_duration if _balloon_flying else Vector3.ZERO
	# Bound the redirect BEFORE the curve is evaluated (review
	# P2-2): the Hermite start tangent is the first Bezier control
	# point (from + m0/3, with m1 = 0 at the target), so clamping
	# that one control point into the grown bounds keeps the whole
	# curve inside by the convex-hull property. Clipping each
	# stepped position instead would pin an axis while the
	# velocity still points out - a visible stop mid-flight.
	if _balloon_flying and _balloon_m0.length_squared() > 0.0:
		var ctrl := _clamp_balloon_xz(_balloon_from + _balloon_m0 / 3.0)
		_balloon_m0 = (ctrl - _balloon_from) * 3.0
		_balloon_m0.y = 0.0
	_balloon_flying = distance > 0.05
	_balloon_ring_msec = Time.get_ticks_msec() if _balloon_flying else 0
	if not _balloon_flying:
		_eye = _balloon_to
		_balloon_vel = Vector3.ZERO
		_balloon_m0 = Vector3.ZERO


## One balloon step per update_camera call: advance the flight
## (smoothstep, constant height) and pick up a static rebuild's
## new height. A still balloon costs one integer compare.
func _step_balloon(delta: float) -> void:
	var builds := _geometry_builds()
	# geometry_builds increments MID-rebuild (after the read/
	# configure phases, before the static root is cleared), so a
	# height measured while build_running would read the empty
	# or half-built scene. The builder has finished the static
	# scenery (the merge, batches, HLOD templates) by the time
	# build_running clears (world_view) - but the static
	# MultiMesh batches only get their final visibility from
	# the first completed ModelLOD pass after the build (grove
	# LOD switches and thin-batch instance counts run in
	# ViewMode._process afterwards, sliced over frames). That
	# pass completion is the late event: record its counter
	# when the change is first noticed and scan exactly once
	# when a newer pass has completed (review P2-1 - no settle
	# polling). With model LOD off there is no pass to wait for.
	if builds != _static_builds_seen:
		var lod_now := _lod_passes_completed()
		if _lod_passes_seen < 0:
			_lod_passes_seen = lod_now
		if not _build_running() and (lod_now > _lod_passes_seen or not _lod_enabled()):
			_static_builds_seen = builds
			_lod_passes_seen = -1
			_balloon_height = compute_balloon_height()
			_balloon_to.y = _balloon_height
			_balloon_from.y = _balloon_height
	if not _balloon_flying:
		_eye.y = _balloon_height
		return
	# The moving picture must not drop to the still-frame factor
	# while the balloon travels.
	if _vm != null:
		_vm.note_motion()
	_balloon_elapsed += maxf(0.0, delta)
	var u := clampf(_balloon_elapsed / maxf(0.01, _balloon_duration), 0.0, 1.0)
	# Cubic Hermite (m0 = entry tangent, m1 = 0 at the target);
	# with m0 = 0 this is exactly the smoothstep used before.
	var u2 := u * u
	var u3 := u2 * u
	var h00 := 2.0 * u3 - 3.0 * u2 + 1.0
	var h10 := u3 - 2.0 * u2 + u
	var h01 := -2.0 * u3 + 3.0 * u2
	_eye = _balloon_from * h00 + _balloon_m0 * h10 + _balloon_to * h01
	_eye.y = _balloon_height
	# No per-step clamp (review P2-2): entry, target and the
	# redirect tangent's control point are all inside the grown
	# bounds, so the curve itself never leaves them.
	var d00 := 6.0 * u2 - 6.0 * u
	var d10 := 3.0 * u2 - 4.0 * u + 1.0
	var d01 := -6.0 * u2 + 6.0 * u
	_balloon_vel = (_balloon_from * d00 + _balloon_m0 * d10 + _balloon_to * d01) / maxf(0.01, _balloon_duration)
	_balloon_vel.y = 0.0
	if u >= 1.0:
		_eye = _balloon_to
		_balloon_flying = false
		_balloon_vel = Vector3.ZERO
		_balloon_m0 = Vector3.ZERO


## World ground plate as a 3D XZ rect (the clamp area for tapped
## destinations), grown by BALLOON_MARGIN at the use site.
func world_bounds_3d() -> Rect2:
	var view = _vm.view if _vm != null else null
	if view == null:
		return Rect2()
	var plate: Rect2 = view._ground_plate
	if not plate.has_area():
		plate = view.bounds
	var s := float(WorldScale.SCALE)
	return Rect2(Vector2(plate.position.x * s, plate.position.y * s), Vector2(plate.size.x * s, plate.size.y * s))


## Ground-plane hit of a ray: {"ok": true, "point": Vector3} at
## y = 0, or {"ok": false} for a ray that never meets the ground
## (at/above the horizon, or from under it).
static func ray_ground_hit(origin: Vector3, dir: Vector3) -> Dictionary:
	if dir.y >= -0.001 or origin.y <= 0.0:
		return {"ok": false}
	var t := -origin.y / dir.y
	if not is_finite(t) or t <= 0.0:
		return {"ok": false}
	return {"ok": true, "point": origin + dir * t}


## Landscape destination of a tap ray: the NEAREST static-scenery
## hit when the tapped roof/tree is in the way (its XZ - tapping a
## house must not send the balloon far behind it), else the ground
## hit; either way clamped to the world bounds plus margin.
## {"ok": false} on empty sky. One tap-time raycast, capped.
func landscape_destination(dir: Vector3) -> Dictionary:
	var nd := dir.normalized()
	if nd.y >= -0.001:
		return {"ok": false}
	var bounds := world_bounds_3d()
	if not bounds.has_area():
		return {"ok": false}
	var ground := ray_ground_hit(_eye, nd)
	var ground_dist := INF
	if bool(ground.get("ok", false)):
		ground_dist = _eye.distance_to(ground["point"])
	var limit := minf(ground_dist, 400.0)
	var static_dist := INF
	if _vm != null and _vm.view != null:
		static_dist = VehiclePick.ray_static(_vm.view, _eye, nd, limit)
	var p: Vector3
	if static_dist < limit:
		p = _eye + nd * static_dist
	elif bool(ground.get("ok", false)):
		p = ground["point"]
	else:
		return {"ok": false}
	var grown := bounds.grow(BALLOON_MARGIN)
	var clamped := Vector3(clampf(p.x, grown.position.x, grown.end.x), 0.0, clampf(p.z, grown.position.y, grown.end.y))
	return {"ok": true, "point": clamped}


## One explorer camera step, driven from ViewMode._process (never
## while inactive). Drags move the heading directly; on release a
## gentle inertia carries it (decaying, and never while a finger is
## down). The go-to-north glide eases the azimuth to 0 the short way.
func update_camera(delta: float) -> void:
	if not active:
		return
	if approaching:
		_step_approach(delta)
		return
	var sky = _vm.view.astronomical_sky if _vm != null and _vm.view != null else null
	_guide.advance_animations(delta)
	if _guide.pump_finder(sky) and _atlas_panel != null and _atlas_panel.opened:
		_atlas_panel.queue_redraw()
	if _telescope_on():
		if sky != null and _telescope.target_id in ["cluster:m45", "star:hr424", "moon"]:
			_guide.refresh_one(_telescope.target_id, sky, false)
			_guide.prepare_live_rotation(sky)
	elif _guide.is_needed(_sky_state(), _atlas_open()) and sky != null:
		_guide.refresh(sky, _atlas_open(), false)
		_guide.prepare_live_rotation(sky)
	if _telescope_on():
		# Telescope owns the aim/fov this frame (tracking + true
		# field); the shared pose application below still runs.
		_telescope.prepare_aim(delta)
	elif _drag_pointer == -2 and not _mouse_drag:
		if _glide_active:
			_step_glide(delta)
		else:
			az_deg = wrapf(az_deg + _vel_az * delta, 0.0, 360.0)
			el_deg = clampf(el_deg + _vel_el * delta, MIN_EL_DEG, MAX_EL_DEG)
			var decay := exp(-_INERTIA_DECAY * delta)
			_vel_az *= decay
			_vel_el *= decay
	if _origin.is_empty():
		_step_balloon(delta)
	# One near plane for every entry: the balloon never sits inside
	# a vehicle, and LANDSCAPE_NEAR avoids the overview depth
	# flicker (see view_mode.gd).
	var near: float = _vm.LANDSCAPE_NEAR
	var basis := basis_of(az_deg, el_deg)
	var pose := Transform3D(basis, _eye)
	_vm.apply_camera_override(pose, fov_deg, near, SKY_FAR)
	# The sky sphere centres on the camera, so heading-only motion
	# needs no work beyond the overlay (ring + compass).
	refresh_selection_dir()
	if _overlay != null:
		_overlay.queue_redraw()


## Generalized eased camera glide (~1.0 s smoothstep, shortest azimuth way,
## elevation clamped, zenith-safe so az never spins near the pole).
func start_glide(target_provider: Callable, duration := 1.0) -> void:
	if not target_provider.is_valid():
		return
	var target: Variant = target_provider.call()
	if not (target is Vector2):
		return
	var tv: Vector2 = target
	_glide_provider = target_provider
	_glide_duration = maxf(0.1, duration)
	_glide_elapsed = 0.0
	_glide_start_az = az_deg
	_glide_start_el = el_deg
	_glide_target_el = clampf(tv.y, MIN_EL_DEG, MAX_EL_DEG)
	_glide_target_az = az_deg if _glide_target_el >= 89.5 else wrapf(tv.x, 0.0, 360.0)
	_glide_active = true
	_vel_az = 0.0
	_vel_el = 0.0


func _cancel_glide() -> void:
	_glide_active = false
	_glide_provider = Callable()


func _glide_to_north() -> void:
	var keep_el := el_deg
	start_glide(func() -> Vector2: return Vector2(0.0, keep_el), 1.0)


func _step_glide(delta: float) -> void:
	if _glide_provider.is_valid():
		var tv_raw: Variant = _glide_provider.call()
		if tv_raw is Vector2:
			var tv: Vector2 = tv_raw
			_glide_target_el = clampf(tv.y, MIN_EL_DEG, MAX_EL_DEG)
			if _glide_target_el < 89.5:
				_glide_target_az = wrapf(tv.x, 0.0, 360.0)
	_glide_elapsed += maxf(0.0, delta)
	var u := clampf(_glide_elapsed / _glide_duration, 0.0, 1.0)
	var t := u * u * (3.0 - 2.0 * u)
	var az_diff := rad_to_deg(angle_difference(deg_to_rad(_glide_start_az), deg_to_rad(_glide_target_az)))
	az_deg = wrapf(_glide_start_az + az_diff * t, 0.0, 360.0)
	el_deg = clampf(lerpf(_glide_start_el, _glide_target_el, t), MIN_EL_DEG, MAX_EL_DEG)
	_vel_az = 0.0
	_vel_el = 0.0
	if u >= 1.0:
		az_deg = wrapf(_glide_target_az, 0.0, 360.0)
		el_deg = _glide_target_el
		_cancel_glide()


func _exit_tree() -> void:
	_guide.cancel_finder()


## --- Input (routed by ViewMode._input ahead of every 3D gesture) ---

func handle_input(event: InputEvent) -> bool:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		# Mouse-emulated touches/duplicates stay out of the gesture
		# state machine, but while active they are still consumed
		# (review P3) so nothing leaks past the mode.
		return active
	if not active:
		return _handle_entry(event)
	if approaching:
		# The glide has nothing to tap yet: a press turns back.
		if (event is InputEventScreenTouch or event is InputEventMouseButton) and event.pressed:
			exit()
			return true
		return event is InputEventKey or event is InputEventMouseButton or event is InputEventMouseMotion \
				or event is InputEventScreenTouch or event is InputEventScreenDrag \
				or event is InputEventMagnifyGesture or event is InputEventPanGesture
	if _telescope_on():
		return _telescope.handle_input(event)
	# While active the explorer owns the input stream (review
	# P2 #12): every pointer, touch and key event is consumed here
	# so nothing leaks into Main, the toolbar or the builders.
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
		if canceled:
			# A canceled press never arms the star; a stale armed press
			# of the same pointer dies with it instead of firing on a
			# later release.
			if _press_target == "entry" and pointer == _entry_pointer:
				_press_target = ""
				_entry_pointer = -2
			return false
		if entry_rect().has_point(point):
			if _press_target == "entry" and _entry_pointer != pointer:
				# A second finger on the star must not hijack the
				# pending press of the finger already down.
				return true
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
	for name in ["back", "atlas", "constellations", "markers", "telescope"]:
		var rect: Rect2 = _rects.get(name, Rect2())
		# Controls hidden under the open Atlas shelf are not
		# tappable either (Back/Atlas are shelf-lifted clear by
		# construction and stay live regardless).
		if name in ["constellations", "markers", "telescope"] and _atlas_covers(rect):
			continue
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
		"atlas":
			if _atlas_panel != null:
				if _atlas_panel.opened:
					_atlas_panel.close()
				else:
					var sky = _vm.view.astronomical_sky if _vm != null and _vm.view != null else null
					if sky != null:
						_guide.refresh(sky, true, true)
					_atlas_panel.open()
		"markers":
			set_markers_mode(_guide.next_markers_mode(_sky_state()))
		"compass":
			_glide_to_north()
		"constellations":
			_cycle_constellations()
		"telescope":
			open_telescope()


## One Back step (Android Back, Esc, every back arrow): telescope
## detail -> telescope real view -> observing -> the landscape the
## child came from. Never more than one level per press.
func handle_go_back() -> void:
	if not active:
		return
	_cancel_glide()
	if _telescope_on():
		_telescope.go_back()
	elif _atlas_open():
		_atlas_panel.close()
	else:
		exit()


## --- Telescope sub-mode (IV-E2) ---

func _telescope_on() -> bool:
	# A freed telescope (disposal under a surviving explorer)
	# reads as off everywhere; _ensure_telescope rebuilds it.
	return _telescope != null and is_instance_valid(_telescope) and _telescope.active


## The one lazy SkyTelescope creation: discs/moons/faint stars are
## 3D instances inside the SubViewport world (under _vm.view), not
## under the explorer in the main tree.
func _ensure_telescope() -> SkyTelescope:
	if _telescope == null or not is_instance_valid(_telescope):
		_telescope = SkyTelescope.new(self)
		_vm.view.add_child(_telescope)
	return _telescope


## Opens the telescope (creating its node lazily on first use);
## aims at an observable target or live selection when there is one.
func open_telescope(target_override := "", field_override := -1.0, detail_body := "", detail_from_atlas := false) -> bool:
	if not active:
		return false
	_cancel_glide()
	if _vm != null and _vm.has_method("close_date_bar"):
		_vm.close_date_bar()
	var reopen_atlas := _atlas_open()
	if reopen_atlas:
		_atlas_restore_after_telescope = true
		_atlas_panel.close()
	_stop_voice()
	_guide.last_drawn_markers = []
	_drawn_marker_ids.clear()
	_markers_painted = false
	_ensure_telescope()
	var chosen_target := target_override
	if chosen_target.is_empty() and not _guide.target_id.is_empty():
		var sky_ref = _vm.view.astronomical_sky if _vm != null and _vm.view != null else null
		if sky_ref != null:
			_guide.refresh(sky_ref, _atlas_open(), false)
		var st := _guide.state_of(_guide.target_id)
		if bool(st.get("telescope_ok", false)):
			chosen_target = _guide.target_id
	if chosen_target == "sun":
		chosen_target = ""
	var ok: bool = _telescope.open(chosen_target, field_override)
	if ok and not detail_body.is_empty():
		# enter_detail validates the destination aim itself and only
		# then records the atlas origin (one Back leaves to the sky).
		_telescope.enter_detail(detail_body, detail_from_atlas)
	return ok


func open_telescope_for_atlas(id: String) -> bool:
	if not active or id.is_empty():
		return false
	var entry := CelestialCatalog.entry(id)
	if entry.is_empty():
		return false
	var tel_kind := str(entry.get("telescope", "none"))
	if tel_kind in ["none", "blocked"]:
		return false
	var sky = _vm.view.astronomical_sky if _vm != null and _vm.view != null else null
	if sky != null:
		_guide.refresh(sky, true, true)
	var st := _guide.state_of(id)
	if not bool(st.get("telescope_ok", false)):
		return false
	if tel_kind == "solar":
		# The Sun's card button: open the telescope on the Sun and
		# slide the filter on (the mandatory safety step is part
		# of the journey, never skipped). Same handover as
		# open_telescope (atlas closes, voice stops, markers clear).
		_cancel_glide()
		if _vm != null and _vm.has_method("close_date_bar"):
			_vm.close_date_bar()
		if _atlas_open():
			_atlas_restore_after_telescope = true
			_atlas_panel.close()
		_stop_voice()
		_guide.last_drawn_markers = []
		_drawn_marker_ids.clear()
		_markers_painted = false
		var tel = _ensure_telescope()
		return bool(tel.call("open_solar", true))
	if tel_kind == "detail" and id.begins_with("planet:"):
		var body := id.trim_prefix("planet:")
		# Hand-over field = the derived full-eyepiece limit (below it
		# the porthole shrinks and the planet gets no bigger).
		var planet_field := float(entry.get("telescope_field_deg", 0.0))
		planet_field = _ensure_telescope().full_eyepiece_field_deg()
		return open_telescope(id, planet_field if planet_field > 0.0 else -1.0, body, true)
	var field := float(entry.get("telescope_field_deg", 1.5))
	return open_telescope(id, field, "")


func on_telescope_closed() -> void:
	_guide.start_marker_fade_in()
	if _atlas_restore_after_telescope and active and _atlas_panel != null:
		_atlas_restore_after_telescope = false
		_atlas_panel.open()
	else:
		_atlas_restore_after_telescope = false
	if _overlay != null:
		_overlay.queue_redraw()


## Hook for SkyTelescope._descriptor_by_id(): supplies catalog targets such
## as cluster:m45 without altering AstronomicalSky.visible_sky_objects().
func atlas_descriptor_by_id(id: String) -> Dictionary:
	if id.is_empty() or id == "sun":
		return {}
	if id == "cluster:m45" or id == "star:hr424" or id == "moon":
		var sky = _vm.view.astronomical_sky if _vm != null and _vm.view != null else null
		if sky != null:
			_guide.refresh_one(id, sky, false)
			_guide.prepare_live_rotation(sky)
		var st := _guide.state_of(id)
		if st.is_empty() or str(st.get("status", "")) == CelestialResolver.STATUS_BELOW:
			return {}
		var dir := _guide.live_dir(id)
		if dir.length_squared() <= 0.0:
			return {}
		var aa := _guide.live_alt_az(id)
		if aa.x <= 0.0:
			return {}
		return {
			"id": id,
			"kind": "cluster" if id == "cluster:m45" else ("moon" if id == "moon" else "star"),
			"dir": dir,
			"alt_deg": aa.x,
			"az_deg": aa.y,
			"vmag": float(st.get("vmag", 0.0)),
		}
	return {}


## The telescope node when built (tests/diagnostics), else null.
func telescope() -> Node:
	return _telescope if _telescope != null and is_instance_valid(_telescope) else null


## The 3-state constellations button cycles off -> lines ->
## lines+artwork -> off (from the entry default lines: tap -> all
## artwork, tap -> off, tap -> lines). In state 1 a constellation
## pick still reveals its style-C artwork (the layer's selected
## mode) and clearing the pick restores the pre-pick style. Going
## to all artwork shows the gentle style saved at entry, not a
## forced style-C reveal, and the user owns the style choice from
## there on.
func _cycle_constellations() -> void:
	var sky = _constellation_sky()
	if sky == null or sky.state == null:
		return
	var next := (constellation_toggle_state() + 1) % 3
	match next:
		0:
			sky.set_constellation_lines_mode("off")
			sky.set_constellation_art_mode("off")
		1:
			sky.set_constellation_lines_mode("all")
			sky.set_constellation_art_mode("selected")
		2:
			sky.set_constellation_lines_mode("all")
			sky.set_constellation_art_mode("all")
			if str(sky.state.constellation_style) == "C" and _style_forced:
				var style := _pre_pick_style
				if style not in ["A", "B", "C"]:
					var saved: Dictionary = _saved_constellation
					style = str(saved.get("style", "B"))
				sky.set_constellation_style(style if style in ["A", "B", "C"] else "B")
				_style_forced = false
				_pre_pick_style = ""
	if _overlay != null:
		_overlay.queue_redraw()


func _touch(event: InputEventScreenTouch) -> bool:
	if event.pressed:
		if event.canceled:
			return false
		_drop_stale_atlas_pointer(event.index)
		_cancel_glide()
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
			# Split multi-touch: while a finger is held on the atlas
			# shelf this touch may drag but never counts as a tap.
			if _atlas_pointer_held_by_other(event.index):
				_tap_possible = false
				_press_target = ""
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
		if not event.canceled and was_single and was_drag and not _atlas_pointer_held_by_other(event.index):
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
			_cancel_glide()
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
		if event.button_index == MOUSE_BUTTON_LEFT:
			_drop_stale_atlas_pointer(-1)
		if _atlas_pointer_held_by_other(-1):
			_tap_possible = false
			_press_target = ""
		_cancel_glide()
		_vel_az = 0.0
		_vel_el = 0.0
		_last_drag_msec = Time.get_ticks_msec()
		return true
	if not _mouse_drag or event.button_index != _mouse_button_index:
		return false
	_mouse_drag = false
	if _atlas_pointer_held_by_other(-1):
		_press_target = ""
		_tap_possible = false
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
	_cancel_glide()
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
	if _telescope != null and is_instance_valid(_telescope):
		_telescope.cancel_pointer()
	_touches.clear()
	_drag_pointer = -2
	_mouse_drag = false
	_press_target = ""
	_entry_pointer = -2
	_tap_possible = false
	_cancel_glide()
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
	# Marker hit-testing before SkyPicker only when markers were actually
	# painted (never inside the telescope or after markers turned off).
	if not _telescope_on() and _markers_painted and markers_mode() != "off" and not _guide.last_drawn_markers.is_empty():
		_guide.prepare_live_rotation(sky)
		var hit_id := CelestialMarkers.hit_test(point, _guide.last_drawn_markers, _scale)
		if not hit_id.is_empty():
			var mdir := _guide.live_dir(hit_id)
			if mdir.length_squared() > 0.0 and not VehiclePick.occludes(_vm.view, _eye, mdir, SKY_FAR * 0.98):
				select_target(hit_id, true)
				if not selected.is_empty() and str(selected.get("id", "")) == hit_id:
					return selected.duplicate()
				var aa := _guide.live_alt_az(hit_id)
				return {"id": hit_id, "dir": mdir, "alt_deg": aa.x, "az_deg": aa.y}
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
		var picked_id := str(selected.get("id", ""))
		if not CelestialCatalog.entry(picked_id).is_empty():
			_guide.set_target(picked_id)
		else:
			_guide.clear_target()
		var containing := ""
		if str(selected.get("kind", "")) != "constellation":
			containing = _containing_constellation(target, ranked)
		_sync_constellation_selection(previous_kind, containing)
		_play_voice_for(selected)
		sky_object_selected.emit(selected.duplicate())
		if _overlay != null:
			_overlay.queue_redraw()
		return selected.duplicate()
	# Landscape tap (last in the order HUD -> markers -> sky
	# objects -> landscape): the balloon floats to the tapped
	# ground point, clamped to the world. The sky selection and
	# aim stay. A tap on empty sky (ray above the horizon, or the
	# ground hit outside the clamped world) clears instead.
	# From an observatory the eye stays put: no flight, no ring.
	var dest := landscape_destination(dir) if _origin.is_empty() else {"ok": false}
	if bool(dest.get("ok", false)):
		start_balloon_flight(dest["point"])
		if _overlay != null:
			_overlay.queue_redraw()
		return {}
	_guide.clear_target()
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


## True when the spoken-names preference is on (live SkyState read)
## and the effective language is Czech: the recordings are Czech
## sentences and stay silent in any other language (the saved
## preference itself is never touched).
func voice_enabled() -> bool:
	return _vm != null and _vm.world != null and _vm.world.sky_state != null \
		and _vm.world.sky_state.voice_enabled \
		and TranslationServer.get_locale().begins_with("cs")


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


## Re-reads every drawn text in the current locale (ViewMode calls
## this on a live language switch): the overlay and the open atlas
## repaint, and a spoken sentence that is playing or still loading
## stops at once when the effective language is no longer Czech.
func refresh_texts() -> void:
	_compass_cache.clear()
	_compass_cache_locale = ""
	_marker_name_cache.clear()
	_marker_name_locale = ""
	if not TranslationServer.get_locale().begins_with("cs"):
		_stop_voice()
	if _overlay != null: _overlay.queue_redraw()
	if _atlas_panel != null: _atlas_panel.refresh_texts()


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


## Selects an atlas target (survives below the horizon). When the object
## is currently visible in visible_sky_objects(), also syncs the normal
## selection (ring, voice, constellation highlight) through the existing path.
func select_target(id: String, glide := false) -> void:
	if id.is_empty() or CelestialCatalog.entry(id).is_empty():
		_guide.clear_target()
		_clear_selection()
		return
	var sky = _vm.view.astronomical_sky if _vm != null and _vm.view != null else null
	_guide.set_target(id)
	if id == "sun":
		# Decode the maps while the atlas is open.
		_ensure_telescope().preload_solar_textures()
	if sky != null:
		_guide.refresh(sky, _atlas_open(), true)
	var st := _guide.state_of(id)
	var status := str(st.get("status", ""))
	if status == CelestialResolver.STATUS_VISIBLE and sky != null:
		var matched := {}
		for entry in sky.visible_sky_objects(true, SkyPicker.DEFAULT_STAR_MAG_LIMIT):
			if str((entry as Dictionary).get("id", "")) == id:
				matched = entry
				break
		if not matched.is_empty():
			var kind := str(matched.get("kind", ""))
			if kind == "moon":
				matched["angular_radius_deg"] = rad_to_deg(sky.moon_angular_radius_rad())
			elif kind == "sun":
				matched["angular_radius_deg"] = rad_to_deg(sky.sun_angular_radius_rad())
			var previous_kind := str(selected.get("kind", ""))
			selected = matched.duplicate()
			_sync_constellation_selection(previous_kind, "")
			_play_voice_for(selected)
			sky_object_selected.emit(selected.duplicate())
		elif str(selected.get("id", "")) != id:
			_clear_selection()
	elif str(selected.get("id", "")) != id:
		_clear_selection()
	if glide and id != "earth":
		_glide_to_target(id)
	if _atlas_panel != null and _atlas_panel.opened:
		_atlas_panel._sync_layout()
	if _overlay != null:
		_overlay.queue_redraw()


func _glide_to_target(id: String) -> void:
	if id.is_empty() or id == "earth":
		return
	var sky = _vm.view.astronomical_sky if _vm != null and _vm.view != null else null
	if sky != null:
		_guide.refresh(sky, _atlas_open(), true)
	var st := _guide.state_of(id)
	if st.is_empty() or str(st.get("status", "")) == CelestialResolver.STATUS_HOME:
		return
	start_glide(func() -> Vector2:
		if _guide.state_of(id).is_empty():
			return Vector2(az_deg, el_deg)
		var sky_live = _vm.view.astronomical_sky if _vm != null and _vm.view != null else null
		if sky_live != null:
			_guide.prepare_live_rotation(sky_live)
		var aa := _guide.live_alt_az(id)
		var alt := aa.x
		var az := aa.y
		# Status "below" aims just above the horizon (§4.4); anything
		# the atlas still draws (e.g. the Sun in its disc-fade band)
		# is aimed at directly.
		var el := clampf(5.0 if str(_guide.state_of(id).get("status", "")) == CelestialResolver.STATUS_BELOW else alt, MIN_EL_DEG, MAX_EL_DEG)
		return Vector2(az, el)
	, 1.0)


func _on_atlas_object_tapped(id: String) -> void:
	select_target(id, id != "earth")


func _on_atlas_find_requested(id: String) -> void:
	_glide_to_target(id)


func _on_atlas_telescope_requested(id: String) -> void:
	open_telescope_for_atlas(id)


## Eclipse button (Sun card): jump to the best 2026-08-12 instant
## at the player's place (one undoable Main.go_to_sky_instant
## step with the daytime option for high-Sun totality; the panel
## computed and cached it once) and open the filtered solar view.
## The full destination eligibility is checked FIRST with the one
## shared SunMoon.eclipse_jump_ok rule (review P2-3): a refused
## or cloud-hidden destination changes no clock at all.
func _on_atlas_eclipse_requested(jd_utc: float) -> void:
	if not active or not is_finite(jd_utc):
		return
	if _vm == null or _vm.world == null or not _vm.world.has_method("go_to_sky_instant"):
		return
	var world = _vm.world
	var st = world.sky_state if world != null else null
	if st == null:
		return
	var sky = _vm.view.astronomical_sky if _vm != null and _vm.view != null else null
	var weather := str(sky.get("_body_weather")) if sky != null and is_instance_valid(sky) else "clear"
	if not SunMoon.eclipse_jump_ok(jd_utc, float(st.latitude_deg), float(st.longitude_deg),
			weather, bool(world.get("simulation_paused")), true,
			float(st.time.hybrid_offset_minutes_at_jd(jd_utc)), st.time.local_today_date()):
		return
	var ok: bool = bool(_vm.world.call("go_to_sky_instant", jd_utc, true))
	if not ok:
		return
	if sky != null:
		_guide.refresh(sky, _atlas_open(), true)
	select_target("sun", false)
	open_telescope_for_atlas("sun")


func _on_atlas_good_time_requested(id: String) -> void:
	var sky = _vm.view.astronomical_sky if _vm != null and _vm.view != null else null
	if sky != null:
		_guide.start_finder(id, sky)
		if _atlas_panel != null and _atlas_panel.opened:
			_atlas_panel.queue_redraw()


func _on_atlas_good_time_accepted(id: String, jd_utc: float) -> void:
	var sky_acc = _vm.view.astronomical_sky if _vm != null and _vm.view != null else null
	if sky_acc != null:
		# Last line of defence: a stale or already-passed result must
		# never move the sky (and never backwards in time). Accept
		# only the still-valid finder result itself, by exact JD.
		if _guide.drop_finder_if_stale(sky_acc):
			return
		var valid_res: Dictionary = _guide.finder_result()
		if _guide.finder_target_id() != id or _guide.finder_state() != "found" \
				or not valid_res.has("jd") or float(valid_res["jd"]) != jd_utc:
			return
		var now_jd := float(sky_acc.atlas_context().get("jd_utc", NAN))
		if not is_finite(now_jd) or jd_utc <= now_jd:
			return
	if _vm != null and _vm.world != null and _vm.world.has_method("go_to_sky_instant"):
		var ok: bool = bool(_vm.world.call("go_to_sky_instant", jd_utc))
		if ok:
			var sky = _vm.view.astronomical_sky if _vm != null and _vm.view != null else null
			if sky != null:
				_guide.refresh(sky, _atlas_open(), true)
			select_target(id, true)


## Projects a world sky direction to logical overlay coordinates, reusing
## the exact camera math of _selection_geometry() (single projection path).
func project_sky_dir(dir: Vector3, angular_radius_deg := 0.0) -> Dictionary:
	if dir.length_squared() <= 0.0 or _vm == null or _vm.view == null or _vm.view.camera == null:
		return {}
	var camera: Camera3D = _vm.view.camera
	var unit := dir.normalized()
	var target := _eye + unit * 100.0
	if camera.is_position_behind(target):
		return {}
	var center: Vector2 = _to_logical_point(camera.unproject_position(target))
	var radius_deg := angular_radius_deg if angular_radius_deg > 0.0 else 0.18
	var right := camera.global_transform.basis.x.normalized()
	var edge := _eye + (unit + right * tan(deg_to_rad(radius_deg))) * 100.0
	var edge_point: Vector2 = _to_logical_point(camera.unproject_position(edge))
	var radius_px := center.distance_to(edge_point)
	var radius := clampf(radius_px, 18.0 * _scale, 110.0 * _scale)
	return {"center": center, "radius": radius}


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
	return project_sky_dir(dir_value, SkyPicker.angular_radius_of(selected))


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
	if approaching:
		return
	if _overlay == null:
		return
	if not active:
		if _entry_visible:
			_draw_entry()
		return
	if _telescope_on():
		_markers_painted = false
		_guide.last_drawn_markers = []
		_drawn_marker_ids.clear()
		_telescope.paint(_overlay)
		return
	_drawn_marker_ids.clear()
	_markers_painted = false
	_draw_atlas_markers()
	_draw_selection_ring()
	_draw_balloon_ring()
	var state = _vm.world.sky_state
	if state != null and state.compass:
		_draw_compass()
	_draw_right_column()
	_draw_left_button("atlas")
	_draw_back()


## Unified night-glass plate (Variant B): the compass disc uses
## the idle form; the thumb buttons pass their toggle state.
func _plate(rect: Rect2) -> void:
	Icons.draw_night_circle(_overlay, rect, 0, 1, _scale)


func _star_points(center: Vector2, outer: float, inner: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 8:
		var angle := -PI * 0.5 + TAU * float(i) / 8.0
		var r := outer if i % 2 == 0 else inner
		points.append(center + Vector2(cos(angle), sin(angle)) * r)
	return points


## True while the day phase is "day" (the entry button then
## draws a Sun instead of the star, same place).
func entry_is_day() -> bool:
	return _vm != null and _vm.world != null and str(_vm.world._day_phase) == "day"


func _draw_entry() -> void:
	var rect := entry_rect()
	if rect.size.x <= 0.0:
		return
	# By day the same button carries a Sun (main's plate, day twin
	# icon); by night main's storybook entry picture.
	if entry_is_day():
		Icons.draw_planetarium_entry_day(_overlay, rect)
	else:
		Icons.draw_planetarium_entry(_overlay, rect)


func _draw_back() -> void:
	var rect: Rect2 = _rects.get("back", Rect2())
	if rect.size.x <= 0.0:
		return
	Icons.draw_night_circle(_overlay, rect, 0, 1, _scale)
	Icons.draw_back_arrow_icon(_overlay, rect.get_center(), rect.size.x * 0.28, Color(_INK, 0.95))


## Right thumb column: Layers group (3-state constellations,
## 3-state markers), a subtle divider, then the Tools group
## (telescope; the Sky Date entry under it is painted by its own
## bar). The compass disc above keeps its own painter.
func _draw_right_column() -> void:
	var const_rect: Rect2 = _rects.get("constellations", Rect2())
	var const_vis := const_rect.size.x > 0.0 and not _atlas_covers(const_rect)
	if const_vis:
		var state := constellation_toggle_state()
		Icons.draw_night_circle(_overlay, const_rect, state, 2, _scale)
		Icons.draw_constellations_3state_icon(_overlay, const_rect.get_center() + Vector2(0, -2.5 * _scale), const_rect.size.x * 0.34, state)
	var mark_rect: Rect2 = _rects.get("markers", Rect2())
	var mark_vis := mark_rect.size.x > 0.0 and not _atlas_covers(mark_rect)
	if mark_vis:
		var mstate := markers_toggle_state()
		Icons.draw_night_circle(_overlay, mark_rect, mstate, 2, _scale)
		Icons.draw_markers_3state_icon(_overlay, mark_rect.get_center() + Vector2(0, -2.5 * _scale), mark_rect.size.x * 0.34, mstate)
	var tel_rect: Rect2 = _rects.get("telescope", Rect2())
	var tel_vis := tel_rect.size.x > 0.0 and not _atlas_covers(tel_rect)
	if mark_vis and tel_vis:
		var div_y := (mark_rect.end.y + tel_rect.position.y) * 0.5
		var cx := mark_rect.get_center().x
		_overlay.draw_line(Vector2(cx - 12.0 * _scale, div_y), Vector2(cx + 12.0 * _scale, div_y), Color(_INK, 0.25), maxf(1.2, 1.6 * _scale), true)
	if tel_vis:
		Icons.draw_night_circle(_overlay, tel_rect, 0, 1, _scale)
		Icons.draw_telescope_icon(_overlay, tel_rect.get_center(), tel_rect.size.x * 0.34, _INK, true)


func _draw_left_button(name: String) -> void:
	var rect: Rect2 = _rects.get(name, Rect2())
	if rect.size.x <= 0.0:
		return
	var open := _atlas_open()
	Icons.draw_night_circle(_overlay, rect, 1 if open else 0, 1, _scale)
	Icons.draw_atlas_book_icon(_overlay, rect.get_center(), rect.size.x * 0.34, open)


func _hud_avoid_rects() -> Array:
	var out: Array = []
	for key in _rects:
		var r: Rect2 = _rects[key]
		if key != "entry" and r.size.x > 0.0:
			out.append(r)
	if _atlas_panel != null and _atlas_panel.opened:
		var cr: Rect2 = _atlas_panel.card_rect()
		if cr.size.x > 0.0:
			out.append(cr)
	if _vm != null and _vm.has_method("is_date_bar_open") and _vm.is_date_bar_open() and is_instance_valid(_vm._sky_date_bar):
		out.append(_vm._sky_date_bar.card_rect())
	# The Sky Date entry button under the telescope slot is HUD too:
	# marker labels must never draw over it while it shows.
	if _vm != null and is_instance_valid(_vm._sky_date_bar) and _vm._sky_date_bar.entry_shown():
		var er: Rect2 = _vm._sky_date_bar.entry_rect()
		if er.size.x > 0.0:
			out.append(er)
	return out


func _draw_atlas_markers() -> void:
	_guide.last_drawn_markers = []
	var mode := markers_mode()
	var atlas_on := _atlas_open()
	if (mode == "off" and (not atlas_on or _guide.target_id.is_empty())) or _guide.states_list.is_empty():
		return
	var font := _overlay.get_theme_default_font()
	var font_size := maxi(10, roundi(14.0 * _scale))
	var items: Array = []
	var screen_bounds := Rect2(Vector2.ZERO, _size)
	var shelf_rect: Rect2 = _atlas_panel.card_rect() if atlas_on and _atlas_panel != null else Rect2()
	var sky_live = _vm.view.astronomical_sky if _vm != null and _vm.view != null else null
	if sky_live != null:
		_guide.prepare_live_rotation(sky_live)
	for raw in _guide.states_list:
		var st: Dictionary = raw
		# Shared cover decision (review P2-2): a covered near-new
		# Moon gets no marker either (its disc is not drawn).
		if str(st.get("id", "")) == "moon" and sky_live != null and sky_live.moon_covered_by_sun():
			continue
		if not CelestialMarkers.should_show_marker(st, mode, _guide.target_id, atlas_on):
			continue
		var id := str(st["id"])
		var dir := _guide.live_dir(id)
		var proj := project_sky_dir(dir, float(st.get("angular_radius_deg", 0.0)))
		if proj.is_empty():
			continue
		var rad := CelestialMarkers.ring_radius_for(float(proj["radius"]), _scale)
		var pcenter: Vector2 = proj["center"]
		if not screen_bounds.grow(rad).has_point(pcenter):
			continue
		if shelf_rect.size.x > 0.0 and shelf_rect.has_point(pcenter):
			continue
		var entry := CelestialCatalog.entry(id)
		# Names are only looked up (and measured) in names mode;
		# icon-only frames never touch the catalog or translations.
		var cname := _marker_name(id) if mode == "names" else ""
		var tsize := font.get_string_size(cname, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size) if mode == "names" else Vector2.ZERO
		items.append({
			"id": id,
			"center": pcenter,
			"radius": rad,
			"marker": str(entry.get("marker", "gold")),
			"status": str(st["status"]),
			"name": cname,
			"text_size": tsize,
		})
	items = CelestialMarkers.resolve_symbol_radii(items, _scale)
	var label_layout := {}
	if mode == "names":
		label_layout = CelestialMarkers.layout_labels(items, Rect2(Vector2.ZERO, _size),
			_hud_avoid_rects(), _guide.previous_label_sides, _scale)
		_guide.previous_label_sides.clear()
		for id in label_layout:
			_guide.previous_label_sides[id] = int((label_layout[id] as Dictionary)["side"])
	CelestialMarkers.draw_markers(_overlay, items, label_layout, _scale,
		_guide.marker_fade, _guide.target_id, _guide.settle_progress(), mode == "names")
	_guide.last_drawn_markers = items if mode != "off" else []
	_markers_painted = mode != "off" and not items.is_empty()
	for item in items:
		_drawn_marker_ids[str((item as Dictionary)["id"])] = true


## Compass rim letters by azimuth degree, through context keys
## ("Sever (kompas)" and friends): a bare letter can never be a
## translation key, because Czech "S" (north) and English "S"
## (south) collide — the azimuth decides what each key means.
static func _compass_letters() -> Dictionary:
	return {
		TranslationServer.translate("Sever (kompas)"): 0.0,
		TranslationServer.translate("Východ (kompas)"): 90.0,
		TranslationServer.translate("Jih (kompas)"): 180.0,
		TranslationServer.translate("Západ (kompas)"): 270.0,
	}


## The compass letters cached per locale (the draw runs per frame).
func _compass_letters_cached() -> Dictionary:
	var loc := TranslationServer.get_locale()
	if _compass_cache_locale != loc:
		_compass_cache = _compass_letters()
		_compass_cache_locale = loc
	return _compass_cache


## A marker's display name cached per locale; only called when
## names are actually drawn (icon-only mode never looks them up).
func _marker_name(id: String) -> String:
	var loc := TranslationServer.get_locale()
	if _marker_name_locale != loc:
		_marker_name_cache.clear()
		_marker_name_locale = loc
	if not _marker_name_cache.has(id):
		_marker_name_cache[id] = CelestialCatalog.display_name(id)
	return str(_marker_name_cache[id])


func _draw_compass() -> void:
	var rect := compass_rect()
	if rect.size.x <= 0.0:
		return
	var center := rect.get_center()
	var radius := rect.size.x * 0.38
	_plate(rect)
	var font := _overlay.get_theme_default_font()
	var font_size := int(round(15.0 * _scale))
	var letters := _compass_letters_cached()
	for letter in letters:
		var world_az: float = letters[letter]
		var is_north: bool = world_az == 0.0
		var ink := Color(_NORTH, 0.95) if is_north else Color(_INK, 0.85)
		var tip := compass_point(world_az, az_deg, center, radius)
		_overlay.draw_line(center, tip, ink, maxf(1.5, 3.0 * _scale), true)
		var at := compass_point(world_az, az_deg, center, radius * 1.22)
		_overlay.draw_string(font, Vector2(at.x - 12.0 * _scale, at.y + font_size * 0.35),
			letter, HORIZONTAL_ALIGNMENT_CENTER, 24.0 * _scale, font_size, ink)
	# Polaris hint: a small four-point star rides the north arm.
	var polar := compass_point(0.0, az_deg, center, radius * 0.42)
	_overlay.draw_colored_polygon(_star_points(polar, radius * 0.16, radius * 0.06), Color(_NORTH, 0.95))
	var sky_live = _vm.view.astronomical_sky if _vm != null and _vm.view != null else null
	if sky_live != null:
		_guide.prepare_live_rotation(sky_live)
	# Markers-on compass dots for visible Moon and planets (kept clear of rim letters).
	if markers_mode() != "off":
		for raw in _guide.states_list:
			var st: Dictionary = raw
			var sid := str(st.get("id", ""))
			if sid == _guide.target_id or str(st.get("status", "")) != CelestialResolver.STATUS_VISIBLE:
				continue
			if sid == "moon" or sid.begins_with("planet:"):
				var entry := CelestialCatalog.entry(sid)
				var dp := compass_point(_guide.live_alt_az(sid).y, az_deg, center, radius * 0.60)
				_overlay.draw_circle(dp, maxf(1.8, 2.5 * _scale), CelestialMarkers.marker_color(str(entry.get("marker", "gold"))))
	# Target dot on 0.80 of arm radius with thin dark outline (hollow below horizon).
	if not _guide.target_id.is_empty() and _guide.target_id != "earth":
		var tst := _guide.state_of(_guide.target_id)
		if not tst.is_empty():
			var tentry := CelestialCatalog.entry(_guide.target_id)
			var tcol := CelestialMarkers.marker_color(str(tentry.get("marker", "gold")))
			var taa := _guide.live_alt_az(_guide.target_id)
			var tp := compass_point(taa.y, az_deg, center, radius * 0.80)
			var dot_r := maxf(3.6, 5.2 * _scale)
			var outline_col := Color(0.05, 0.08, 0.12, 0.92)
			if str(tst.get("status", "")) == CelestialResolver.STATUS_BELOW:
				_overlay.draw_circle(tp, dot_r + maxf(1.0, 1.3 * _scale), outline_col)
				_overlay.draw_circle(tp, dot_r, _PLATE)
				_overlay.draw_arc(tp, dot_r, 0.0, TAU, 16, tcol, maxf(1.5, 2.0 * _scale), true)
			else:
				_overlay.draw_circle(tp, dot_r + maxf(1.0, 1.4 * _scale), outline_col)
				_overlay.draw_circle(tp, dot_r, tcol)
	_overlay.draw_circle(center, maxf(1.5, 3.0 * _scale), Color(_INK, 0.9))


## Small soft ring on the ground at the balloon's tapped
## destination, fading out over the flight. Off-screen or behind
## the camera it simply does not draw.
func _draw_balloon_ring() -> void:
	if _balloon_ring_msec == 0:
		return
	var age := (Time.get_ticks_msec() - _balloon_ring_msec) / 1000.0
	if age < 0.0 or age > 3.0:
		_balloon_ring_msec = 0
		return
	var camera: Camera3D = _vm.view.camera
	if camera == null:
		return
	var target := Vector3(_balloon_to.x, 0.05, _balloon_to.z)
	if camera.is_position_behind(target):
		return
	var center := _to_logical_point(camera.unproject_position(target))
	if not Rect2(Vector2.ZERO, _size).grow(80.0 * _scale).has_point(center):
		return
	var fade := clampf(1.0 - age / 3.0, 0.0, 1.0)
	var grow := clampf(age / maxf(0.01, _balloon_duration), 0.0, 1.0)
	var radius := (14.0 + 30.0 * grow) * _scale
	_overlay.draw_circle(center, radius, Color(1.0, 0.97, 0.88, 0.14 * fade))
	_overlay.draw_arc(center, radius, 0.0, TAU, 40, Color(1.0, 0.97, 0.88, 0.75 * fade), maxf(1.5, 3.0 * _scale), true)


## The picked object's name in the effective language: constellations
## carry their own name_cs/name_en pair from the catalog JSON,
## everything else goes through SkyPicker.NAMES (Czech source keys).
## Cached per selected id + locale: the ring redraws it every frame.
var _selected_name_cache_key := ""
var _selected_name_cache_locale := ""
var _selected_name_cache_text := ""


func _selected_display_name() -> String:
	var locale_now := TranslationServer.get_locale()
	var key_now := "%s|%s" % [str(selected.get("id", "")), str(selected.get("name_key", ""))]
	if key_now == _selected_name_cache_key and locale_now == _selected_name_cache_locale and not _selected_name_cache_text.is_empty():
		return _selected_name_cache_text
	var text_now := ""
	if locale_now.begins_with("cs"):
		var cs_name := str(selected.get("name_cs", ""))
		text_now = cs_name if not cs_name.is_empty() else SkyPicker.display_name(str(selected.get("name_key", "")))
	else:
		var en_name := str(selected.get("name_en", ""))
		text_now = en_name if not en_name.is_empty() else TranslationServer.translate(SkyPicker.display_name(str(selected.get("name_key", ""))))
	if not text_now.is_empty():
		_selected_name_cache_key = key_now
		_selected_name_cache_locale = locale_now
		_selected_name_cache_text = text_now
	return text_now


func _draw_selection_ring() -> void:
	var sel_id := str(selected.get("id", ""))
	if not sel_id.is_empty() and _drawn_marker_ids.has(sel_id):
		# Marker already draws the ring/name for this object (avoid double draw).
		return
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
		var text := _selected_display_name()
		if not text.is_empty():
			var font := _overlay.get_theme_default_font()
			var font_size := int(round(19.0 * _scale))
			var baseline := sp.y - r - 10.0 * _scale
			var origin := Vector2(sp.x - 120.0 * _scale, baseline)
			_overlay.draw_string(font, origin + Vector2(1.5, 1.5), text, HORIZONTAL_ALIGNMENT_CENTER, 240.0 * _scale, font_size, Color(0.05, 0.08, 0.10, 0.85))
			_overlay.draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_CENTER, 240.0 * _scale, font_size, Color("f2e8ce"))
