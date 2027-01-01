extends Control
## Free Drive HUD: a lightweight 2D Control tree for the toy car,
## built for the Galaxy Tab A7. Nothing redraws per frame: the halo, horn hub,
## pedals, exit button and speedometer paint once (layout/theme changes and
## discrete state flips only),
## and steering is a plain Control rotation of the rim layer. Pointers are
## tracked independently per control, so the wheel can be dragged with one
## finger while another holds Gas; a further finger on empty sky is
## swallowed by the locked chase camera without looking around.
## Routing lives in `ViewMode._input`; this control only claims touches in
## its own zones and never touches the camera.
signal horn_requested
signal exit_requested
signal doors_requested
signal cargo_requested
signal passenger_requested

const Icons := preload("res://scripts/ui/icons.gd")

const FreeDrive := preload("res://scripts/free_drive.gd")
const RoadKind := preload("res://scripts/road_kind.gd")
const PassengerPortrait := preload("res://scripts/view3d/passenger_portrait.gd")
const TiltSteering := preload("res://scripts/view3d/tilt_steering.gd")
const GAS_END_PADDING := 0.12
## The fill never shrinks below this share: a held pedal always shows it.
const GAS_FILL_MIN := 0.20
## How long a released wheel distinctly remembers its lock while a small
## hand re-grips for another hold, before the usual spring-back resumes.
const REGRIP_HOLD_SECONDS := 0.16
## Gentle throttle to full throttle: meadow green to warm lime gold.
const GAS_FILL_LOW := Color("8cc063")
const GAS_FILL_HIGH := Color("e3dc4c")
const GAS_FILL_LOW_DARK := Color("76a854")
const GAS_FILL_HIGH_DARK := Color("ccc444")
const UPPER_CHEVRON_GROW := 0.18
const FULL_LOCK_RAD := 1.2217 ## ~70 degrees of finger travel.

var drive ## The active FreeDrive session, bound by ViewMode (`world._free_drive`).
var dark := false
var driving_active := false
var key_hints_shown := false
## One of "wheel" / "arrows" / "tilt" (live-switchable, see
## `set_steering_mode`); a runtime tilt fallback may switch the
## effective mode back to "wheel" without touching the saved
## device preference held by Main.
var steering_mode := "wheel"
## Pure tilt processor (created in `_ensure_controls`); tests inject
## `tilt.sensor_source` for deterministic sensor samples.
var tilt
## Effective driving inputs (pointer or keyboard), mirrored into `drive`.
var steer_value := 0.0
## The assistant's share of the shown wheel angle, eased. Display only: it never
## enters `steer_value`, or the session would count it twice.
var _assist_shown := 0.0
var gas_held := false
var gas_throttle := 1.0
var brake_held := false
var reverse_held := false

var wheel_rect := Rect2()
## Bottom-left steering footprints of the alternatives: the dual
## arrow pads (one combined hit area, groove included), the shared
## round Horn button of arrows/tilt, and the tilt level bar.
var arrow_left_rect := Rect2()
var arrow_right_rect := Rect2()
var arrows_rect := Rect2()
var horn_rect := Rect2()
var tilt_rect := Rect2()
var exit_rect := Rect2()
var door_rect := Rect2()
var _door_pointer := -2
var _door_button: DoorButton
## Truck only, in the same place as the bus doors (`door_rect`).
var _cargo_button: CargoButton
## The round picture of the passenger beside the speedometer, only while there is one.
var passenger_rect := Rect2()
var _passenger_pointer := -2
var _portrait: PassengerPortrait
var gas_rect := Rect2()
var brake_rect := Rect2()
var speedometer_rect := Rect2()
## The speedometer took the former speed pips' slot; kept equal to
## `speedometer_rect` for existing layout checks.
var pips_rect := Rect2()

var _scale := 1.0
var _safe_bottom := 0.0
## Extra fingers rejected by an already-owned control: their whole
## press-drag-release cycle is swallowed here instead of leaking on.
var _swallowed_pointers: Dictionary = {}
var _wheel_pointer := -2
var _arrow_pointer := -2
var _arrow_side := 0
var _horn_pointer := -2
var _tilt_pointer := -2
var _puck_pop := 0.0
var _gas_pointer := -2
var _pointer_throttle := 1.0
var _brake_pointer := -2
var _exit_pointer := -2
var _key_gas := false
var _key_brake := false
var _key_space := false
var _key_left := false
var _key_right := false
var _regrip_grace := 0.0
var _horn_candidate := false
var _horn_start := Vector2.ZERO
var _horn_press_msec := 0
var _prev_vec := Vector2.ZERO
var _suspended := false
## Set by ViewMode while the game is paused or a modal owns input:
## `step` then neither samples tilt nor writes steering at all.
var _input_suspended := false
var _brake_shows_reverse := false

var _halo
var _rotator: Control
var _rim: WheelRim
var _layout_valid := false
var _hub
var _speedometer: Speedometer
var _gas_pedal
## The rising fill and the two chevrons above it: cached shapes, only moved,
## scaled and tinted.
var _gas_fill: Polygon2D
var _upper_chevron: Line2D
var _lower_chevron: Line2D
## What the indicator shows now, and how often it had to change.
var indicator_updates := 0
var _shown_held := false
var _shown_throttle := -1.0
var _shown_scale := 0.0
var _shown_dark := false
var _shown_size := Vector2.ZERO
var _brake_pedal
var _arrow_left_pad: ArrowPad
var _arrow_right_pad: ArrowPad
var _horn_button: HornButton
var _tilt_bar: TiltBar
## Polygon2D puck (like the gas fill): transform-only motion, its
## cached polygon never repaints while it rides the bar.
var _tilt_puck: Polygon2D
var _tilt_puck_gold: Polygon2D
var _exit_button
var _gas_hint: Label
var _brake_hint: Label
var _exit_hint: Label


func _ready() -> void:
	# No translatable texts here (key hints and the km/h unit read the
	# same in English; step 2 part A checked every label), so the
	# boundary simply keeps native translation from touching anything.
	auto_translate_mode = Control.AUTO_TRANSLATE_MODE_DISABLED
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visibility_layer = 2
	_ensure_controls()


func _ensure_controls() -> void:
	if _halo != null: return
	_halo = Halo.new()
	_rotator = Control.new()
	_rim = WheelRim.new()
	_rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rim.visibility_layer = 2
	_rotator.add_child(_rim)
	_rim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hub = HornHub.new()
	_speedometer = Speedometer.new()
	_gas_pedal = Pedal.new()
	_gas_pedal.set("is_gas", true)
	# Shapes are built at layout; a Node2D keeps them cached while it moves.
	_gas_fill = Polygon2D.new()
	_gas_fill.antialiased = true
	_gas_fill.visibility_layer = 2
	_gas_fill.hide()
	_gas_pedal.add_child(_gas_fill)
	_upper_chevron = _make_chevron()
	_lower_chevron = _make_chevron()
	_brake_pedal = Pedal.new()
	_brake_pedal.set("is_gas", false)
	_exit_button = ExitButton.new()
	_door_button = DoorButton.new()
	_door_button.hide()
	_cargo_button = CargoButton.new()
	_cargo_button.hide()
	_portrait = PassengerPortrait.new()
	_portrait.hide()
	_arrow_left_pad = ArrowPad.new()
	_arrow_left_pad.set("pad_side", -1)
	_arrow_right_pad = ArrowPad.new()
	_arrow_right_pad.set("pad_side", 1)
	_horn_button = HornButton.new()
	_tilt_bar = TiltBar.new()
	_tilt_puck = _make_disc(1.0, Color("fff6df"))
	_tilt_puck_gold = _make_disc(0.78, Color("efbd60"))
	_tilt_puck.add_child(_tilt_puck_gold)
	var puck_dot := _make_disc(0.30, Color("fff6df"))
	_tilt_puck_gold.add_child(puck_dot)
	_tilt_bar.add_child(_tilt_puck)
	if tilt == null: tilt = TiltSteering.new()
	for control in [_halo, _rotator, _hub, _speedometer, _gas_pedal, _brake_pedal, _exit_button, _door_button, _cargo_button, _portrait, _arrow_left_pad, _arrow_right_pad, _horn_button, _tilt_bar]:
		control.mouse_filter = Control.MOUSE_FILTER_IGNORE
		control.visibility_layer = 2
		add_child(control)
	_gas_hint = _make_hint("W")
	_brake_hint = _make_hint("S")
	_exit_hint = _make_hint("Esc")


## A unit disc Polygon2D (radius 1, scaled by its owner): the tilt
## puck and its gold inset, moved purely by transform.
func _make_disc(radius: float, color: Color) -> Polygon2D:
	var disc := Polygon2D.new()
	disc.antialiased = true
	disc.visibility_layer = 2
	disc.color = color
	var points := PackedVector2Array()
	for i in 24:
		points.append(Vector2.from_angle(TAU * float(i) / 24.0) * radius)
	disc.polygon = points
	return disc


func _make_chevron() -> Line2D:
	var chevron := Line2D.new()
	chevron.default_color = Color("fff6df")
	chevron.antialiased = true
	chevron.joint_mode = Line2D.LINE_JOINT_ROUND
	chevron.begin_cap_mode = Line2D.LINE_CAP_ROUND
	chevron.end_cap_mode = Line2D.LINE_CAP_ROUND
	chevron.visibility_layer = 2
	_gas_pedal.add_child(chevron)
	return chevron


## The indicator's shapes for the pedal's size: the fill hangs from its own
## bottom edge, so scaling it raises it; each chevron scales about its middle.
func _build_gas_indicator() -> void:
	var s := _scale
	var inset := 6.0 * s
	var width := gas_rect.size.x - inset * 2.0
	var height := gas_rect.size.y - inset * 2.0 - 2.0 * s
	var radius := minf(10.0 * s, minf(width, height) * 0.4)
	var outline := PackedVector2Array()
	var corners := [Vector2(width - radius, -radius), Vector2(radius, -radius),
		Vector2(radius, -height + radius), Vector2(width - radius, -height + radius)]
	for i in 4:
		for step in 5: outline.append(corners[i] + Vector2.from_angle(PI * 0.5 * (i + step / 4.0)) * radius)
	_gas_fill.polygon = outline
	_gas_fill.position = Vector2(inset, gas_rect.size.y - inset)
	var half := 15.0 * s
	var lift := 8.0 * s
	var chevrons := [_upper_chevron, _lower_chevron]
	for i in 2:
		var chevron: Line2D = chevrons[i]
		chevron.width = maxf(2.0, 4.5 * s)
		chevron.points = PackedVector2Array([Vector2(-half, lift), Vector2(0, -lift), Vector2(half, lift)])
		chevron.position = Vector2(gas_rect.size.x * 0.5, gas_rect.size.y * (0.42 + 0.18 * i))


func _make_hint(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.visibility_layer = 2
	label.add_theme_color_override("font_color", Color("fff6df"))
	label.visible = false
	add_child(label)
	return label


func wheel_center() -> Vector2:
	return wheel_rect.get_center()


func wheel_radius() -> float:
	return wheel_rect.size.x * 0.5


## Places every zone for the current viewport. Draws happen only here (and on
## theme/state changes), never while steering.
func layout(viewport_size: Vector2, ui_scale: float, safe_bottom: float) -> void:
	var layout_scale := minf(maxf(0.5, ui_scale), viewport_size.x / 360.0)
	var layout_bottom := maxf(0.0, safe_bottom)
	if _layout_valid and size == viewport_size and _scale == layout_scale and _safe_bottom == layout_bottom: return
	_layout_valid = true
	_scale = layout_scale
	_safe_bottom = layout_bottom
	size = viewport_size
	position = Vector2.ZERO
	_ensure_controls()
	var usable_h := viewport_size.y - _safe_bottom
	var margin := 16.0 * _scale
	var gap := 12.0 * _scale
	var pedal_gap := 16.0 * _scale
	var exit_gap := 18.0 * _scale
	var bottom := viewport_size.y - _safe_bottom - margin
	var gas_w := 78.0 * _scale
	var gas_h := minf(150.0 * _scale, usable_h * 0.55)
	var brake_w := 70.0 * _scale
	var brake_h := minf(118.0 * _scale, usable_h * 0.45)
	gas_rect = Rect2(viewport_size.x - margin - gas_w, bottom - gas_h, gas_w, gas_h)
	brake_rect = Rect2(gas_rect.position.x - pedal_gap - brake_w, bottom - brake_h, brake_w, brake_h)
	var exit_size := Vector2(70.0, 52.0) * _scale
	var wheel_space := brake_rect.position.x - margin - gap
	var diameter := minf(clampf(usable_h * 0.36, 148.0 * _scale, 212.0 * _scale), wheel_space)
	var exit_beside := diameter + exit_gap + exit_size.x <= wheel_space
	if not exit_beside:
		diameter = minf(diameter, bottom - margin - exit_gap - exit_size.y)
	var center := Vector2(margin + diameter * 0.5, bottom - diameter * 0.5)
	wheel_rect = Rect2(center - Vector2.ONE * diameter * 0.5, Vector2.ONE * diameter)
	if exit_beside:
		exit_rect = Rect2(Vector2(wheel_rect.end.x + exit_gap, center.y + diameter * 0.16 - exit_size.y * 0.5), exit_size)
	else:
		exit_rect = Rect2(Vector2(margin, wheel_rect.position.y - exit_gap - exit_size.y), exit_size)
	_place(_halo, wheel_rect)
	_place(_rotator, wheel_rect)
	_rotator.pivot_offset = wheel_rect.size * 0.5
	var hub_size := diameter * 0.39
	_place(_hub, Rect2(center - Vector2.ONE * hub_size * 0.5, Vector2.ONE * hub_size))
	_hub.pivot_offset = Vector2.ONE * hub_size * 0.5
	door_rect = Rect2(brake_rect.position.x, brake_rect.position.y - gap - exit_size.y, brake_w, exit_size.y)
	_place(_gas_pedal, gas_rect)
	_build_gas_indicator()
	_update_gas_indicator()
	_place(_brake_pedal, brake_rect)
	_place(_exit_button, exit_rect)
	_place(_door_button, door_rect)
	_place(_cargo_button, door_rect)
	# Alternative steering footprints share the wheel's bottom-left
	# zone: dual arrow pads with a crisp groove, and the tilt level
	# bar. The round Horn button sits above whichever pad is showing,
	# always inside the wheel footprint width so it can never reach
	# the Exit button beside it or the pedals across the screen.
	var groove := 10.0 * _scale
	var pad_h := minf(clampf(diameter * 0.52, 68.0 * _scale, 104.0 * _scale), maxf(44.0 * _scale, usable_h * 0.30))
	var arrows_w := minf(diameter, 2.0 * 92.0 * _scale + groove)
	# Keep a neutral thumb gap to the Brake pedal at every size.
	arrows_w = minf(arrows_w, maxf(brake_rect.position.x - margin - 18.0 * _scale, 88.0 * _scale))
	var pad_w := maxf(1.0, (arrows_w - groove) * 0.5)
	arrows_rect = Rect2(margin, bottom - pad_h, arrows_w, pad_h)
	arrow_left_rect = Rect2(arrows_rect.position, Vector2(pad_w, pad_h))
	arrow_right_rect = Rect2(arrows_rect.position + Vector2(pad_w + groove, 0.0), Vector2(pad_w, pad_h))
	var tilt_w := minf(150.0 * _scale, diameter)
	var tilt_h := 48.0 * _scale
	tilt_rect = Rect2(margin, bottom - tilt_h, tilt_w, tilt_h)
	horn_rect = _horn_rect_for_mode()
	speedometer_rect = _speedometer_slot(viewport_size, bottom, margin)
	pips_rect = speedometer_rect
	_place(_speedometer, speedometer_rect)
	_speedometer.restyle(dark, _scale)
	passenger_rect = _passenger_slot(viewport_size, margin)
	_place(_portrait, passenger_rect)
	_portrait.pivot_offset = passenger_rect.size * 0.5
	_place(_arrow_left_pad, arrow_left_rect)
	_place(_arrow_right_pad, arrow_right_rect)
	_place(_horn_button, horn_rect)
	_place(_tilt_bar, tilt_rect)
	_update_tilt_puck()
	for control in [_halo, _rim, _hub, _gas_pedal, _brake_pedal, _exit_button, _door_button, _cargo_button, _portrait, _arrow_left_pad, _arrow_right_pad, _horn_button, _tilt_bar]:
		control.set("dark", dark)
		control.set("ui_scale", _scale)
		control.queue_redraw()
	_place_hint(_gas_hint, gas_rect)
	_place_hint(_brake_hint, brake_rect)
	_place_hint(_exit_hint, exit_rect)
	_apply_wheel_rotation()
	_apply_mode_visibility()


func _place(control: Control, rect: Rect2) -> void:
	control.position = rect.position
	control.custom_minimum_size = rect.size
	control.size = rect.size


func _place_hint(label: Label, rect: Rect2) -> void:
	if label == null: return
	label.add_theme_font_size_override("font_size", roundi(12.0 * _scale))
	label.position = rect.position + Vector2(0, 5.0 * _scale)
	label.size = Vector2(rect.size.x, 16.0 * _scale)
	label.custom_minimum_size = label.size
	label.visible = key_hints_shown and driving_active


## Where the shared round Horn button sits for the current mode
## (above the left arrow pad, or above the tilt bar).
func _horn_rect_for_mode() -> Rect2:
	return _horn_rect_for(steering_mode)


func _horn_rect_for(mode: String) -> Rect2:
	var horn_size := 48.0 * _scale
	if mode == "tilt" and tilt_rect.size.x > 0.0:
		return Rect2(tilt_rect.get_center().x - horn_size * 0.5, tilt_rect.position.y - 12.0 * _scale - horn_size, horn_size, horn_size)
	if arrows_rect.size.x > 0.0:
		return Rect2(arrows_rect.position.x + arrow_left_rect.size.x * 0.5 - horn_size * 0.5, arrows_rect.position.y - 12.0 * _scale - horn_size, horn_size, horn_size)
	return Rect2(16.0 * _scale, 16.0 * _scale, horn_size, horn_size)


## One speedometer spot for all steering modes and for cars and buses alike
## (the Door slot always counts), so it never jumps. Preference: bottom centre,
## the bottom gap between steering and Brake, above the pedals and Door, and
## last centred above everything low.
func _speedometer_slot(viewport_size: Vector2, bottom: float, margin: float) -> Rect2:
	var slot := Vector2(158.0, 49.0) * _scale
	var clearance := 8.0 * _scale
	var left: Array[Rect2] = [wheel_rect, arrows_rect, tilt_rect, _horn_rect_for("arrows"), _horn_rect_for("tilt"), exit_rect]
	var zones: Array[Rect2] = left.duplicate()
	zones.append_array([brake_rect, gas_rect, door_rect])
	var centred := Vector2((viewport_size.x - slot.x) * 0.5, bottom - slot.y)
	if _slot_clear(viewport_size, Rect2(centred, slot), zones, clearance): return Rect2(centred, slot)
	# Only controls reaching down into the bottom strip bound the gap.
	var gap_left := margin
	for zone in left:
		if zone.end.y + clearance > centred.y: gap_left = maxf(gap_left, zone.end.x + clearance)
	var gap_right := brake_rect.position.x - clearance
	if gap_right - gap_left >= slot.x:
		var between := Rect2(Vector2((gap_left + gap_right - slot.x) * 0.5, centred.y), slot)
		if _slot_clear(viewport_size, between, zones, clearance): return between
	var pedals_top := minf(door_rect.position.y, gas_rect.position.y)
	var above_pedals := Rect2(Vector2(gas_rect.end.x - slot.x, pedals_top - clearance - slot.y), slot)
	if _slot_clear(viewport_size, above_pedals, zones, clearance): return above_pedals
	var raised := Rect2(centred, slot)
	# Each pass lifts the slot above one more blocking control.
	for i in zones.size():
		for zone in zones:
			if raised.intersects(zone.grow(clearance - 0.01)):
				raised.position.y = zone.position.y - clearance - slot.y
	raised.position.y = maxf(margin, raised.position.y)
	return raised


## The passenger's picture with its cloud: left of the speedometer, right of it, or above
## it, whichever is clear of every control first; at last above Brake, where a car has no
## button of its own.
func _passenger_slot(viewport_size: Vector2, margin: float) -> Rect2:
	var clearance := 8.0 * _scale
	var room := PassengerPortrait.CLOUD_ROOM * _scale
	var picture := Vector2.ONE * PassengerPortrait.RADIUS * 2.0 * _scale
	var zones: Array[Rect2] = [wheel_rect, arrows_rect, tilt_rect, _horn_rect_for("arrows"), _horn_rect_for("tilt"), exit_rect, brake_rect, gas_rect, speedometer_rect]
	var meter := speedometer_rect
	var bottom := minf(meter.end.y, viewport_size.y - margin - _safe_bottom)
	var places: Array[Vector2] = [
		Vector2(meter.position.x - clearance - picture.x, bottom - picture.y),
		Vector2(meter.end.x + clearance + room.x, bottom - picture.y),
		Vector2(meter.get_center().x - picture.x * 0.5, meter.position.y - clearance - picture.y),
		Vector2(meter.end.x - picture.x, meter.position.y - clearance - picture.y),
	]
	for place in places:
		if _slot_clear(viewport_size, Rect2(place - room, picture + room), zones, clearance): return Rect2(place, picture)
	return Rect2(Vector2(brake_rect.get_center().x - picture.x * 0.5, brake_rect.position.y - clearance - picture.y), picture)


func _slot_clear(viewport_size: Vector2, slot: Rect2, zones: Array[Rect2], clearance: float) -> bool:
	if not Rect2(Vector2.ZERO, viewport_size).encloses(slot): return false
	for zone in zones:
		if slot.intersects(zone.grow(clearance - 0.01)): return false
	return true


func _apply_mode_visibility() -> void:
	var wheel_vis := steering_mode == "wheel"
	if _halo != null: _halo.visible = wheel_vis
	if _rotator != null: _rotator.visible = wheel_vis
	if _hub != null: _hub.visible = wheel_vis
	if _arrow_left_pad != null: _arrow_left_pad.visible = steering_mode == "arrows"
	if _arrow_right_pad != null: _arrow_right_pad.visible = steering_mode == "arrows"
	if _horn_button != null: _horn_button.visible = steering_mode != "wheel"
	if _tilt_bar != null: _tilt_bar.visible = steering_mode == "tilt"


## Releases only the steering-owned pointers (wheel/arrows/horn/tilt
## and the re-grip grace). Pedals, keyboard throttle/brake keys and
## the session's speed and reverse state are never touched, so a
## live mode switch mid-cruise cannot brake, reverse or stick.
func _release_steering_pointers() -> void:
	# A finger still down on the old steering control keeps its whole
	# drag/release cycle swallowed, so the switch can never leak it
	# into the new mode, the camera or Main.
	if driving_active:
		for released_pointer in [_wheel_pointer, _arrow_pointer, _horn_pointer, _tilt_pointer]:
			if released_pointer != -2:
				_swallowed_pointers[released_pointer] = true
	_wheel_pointer = -2
	_arrow_pointer = -2
	_arrow_side = 0
	_horn_pointer = -2
	_tilt_pointer = -2
	_regrip_grace = 0.0
	_horn_candidate = false
	_suspended = false
	if _hub != null: _hub.scale = Vector2.ONE
	if _arrow_left_pad != null: _arrow_left_pad.set_pressed(false)
	if _arrow_right_pad != null: _arrow_right_pad.set_pressed(false)
	if _horn_button != null: _horn_button.set_pressed(false)


## Live-switches the steering mode. Entering tilt calibrates neutral
## from the current holding angle at once.
func set_steering_mode(mode: String) -> void:
	_ensure_controls()
	var clean := mode if mode in ["wheel", "arrows", "tilt"] else "wheel"
	steering_mode = clean
	_release_steering_pointers()
	if tilt != null:
		if clean == "tilt":
			tilt.activate()
		else:
			tilt.deactivate()
	horn_rect = _horn_rect_for_mode()
	if _horn_button != null: _place(_horn_button, horn_rect)
	_apply_mode_visibility()
	_apply_wheel_rotation()
	_update_tilt_puck()
	for control in [_arrow_left_pad, _arrow_right_pad, _horn_button, _tilt_bar, _tilt_puck]:
		if control != null: control.queue_redraw()
	_update_speedometer()


func set_tilt_sensitivity(value: float) -> void:
	_ensure_controls()
	if tilt != null: tilt.sensitivity = value


func set_tilt_sensor_source(source: Callable) -> void:
	_ensure_controls()
	if tilt != null: tilt.sensor_source = source


func is_tilt_supported() -> bool:
	_ensure_controls()
	return tilt != null and tilt.is_supported()


## Platform support plus runtime sensor health: false after a tilt
## fallback in this session, true again on Free Drive re-entry.
func is_tilt_selectable() -> bool:
	_ensure_controls()
	return tilt != null and tilt.is_tilt_selectable()


## Pause/modal suspension: tilt stops sampling at once and `step`
## writes nothing; resuming re-arms tilt recalibration so the
## holding posture after the pause becomes the fresh neutral.
func set_suspended(value: bool) -> void:
	_input_suspended = value
	_ensure_controls()
	if value:
		steer_value = 0.0
		_assist_shown = 0.0
		_apply_wheel_rotation()
		_update_tilt_puck()
		# Step is skipped while suspended, so the session would keep
		# its last inputs and coast on turning; clear them at entry.
		# clear_inputs leaves drive_speed and _reverse_armed intact.
		if drive != null: drive.clear_inputs()
	_update_speedometer()
	if tilt == null: return
	if value:
		tilt.suspend()
	else:
		tilt.resume()


## Tilt sensors died mid-drive: fall back to the wheel (the saved
## preference in Main is untouched) and let the wheel spring-back
## decay steering calmly to zero.
func _fallback_from_tilt() -> void:
	if steering_mode != "tilt": return
	steering_mode = "wheel"
	_release_steering_pointers()
	if tilt != null: tilt.deactivate()
	horn_rect = _horn_rect_for_mode()
	if _horn_button != null: _place(_horn_button, horn_rect)
	_apply_mode_visibility()
	_apply_wheel_rotation()
	_update_tilt_puck()
	for control in [_arrow_left_pad, _arrow_right_pad, _horn_button, _tilt_bar, _tilt_puck]:
		if control != null: control.queue_redraw()


func _sync_arrow_pads() -> void:
	var side := _arrow_side if _arrow_pointer != -2 else 0
	if _arrow_left_pad != null: _arrow_left_pad.set_pressed(side == -1)
	if _arrow_right_pad != null: _arrow_right_pad.set_pressed(side == 1)


func _update_arrow_side(point: Vector2) -> void:
	if arrow_left_rect.size.x <= 0.0 or arrow_right_rect.size.x <= 0.0:
		_arrow_side = 0
		return
	var mid_x := (arrow_left_rect.end.x + arrow_right_rect.position.x) * 0.5
	_arrow_side = -1 if point.x < mid_x else 1


## Moves the tilt puck by transform only (never a redraw): its centre
## follows steer_value along the bar, and a tap-to-calibrate pops it
## briefly via scale. The puck is a unit-disc Polygon2D, so neither
## motion nor the pop ever repaints it.
func _update_tilt_puck() -> void:
	if _tilt_bar == null or _tilt_puck == null: return
	var puck_r := 15.0 * _scale
	var travel := maxf(0.0, _tilt_bar.size.x * 0.5 - puck_r - 6.0 * _scale)
	# Steering starts past the dead zone; the puck leaves the middle from there, without a hop.
	var beyond := maxf(0.0, absf(steer_value) - FreeDrive.STEER_DEAD_ZONE) / (1.0 - FreeDrive.STEER_DEAD_ZONE)
	var cx := _tilt_bar.size.x * 0.5 + signf(steer_value) * beyond * travel
	_tilt_puck.position = Vector2(cx, _tilt_bar.size.y * 0.5)
	_tilt_puck.scale = Vector2.ONE * puck_r * (1.0 + 0.30 * _puck_pop)


func set_active(value: bool, for_drive = null) -> void:
	driving_active = value
	if for_drive != null: drive = for_drive
	visible = value
	_ensure_controls()
	_update_speedometer()
	if not value:
		cancel_all()
		_door_button.hide()
		_cargo_button.hide()
		show_passenger(null)
	else:
		_ensure_controls()
		if tilt != null: tilt.reset_runtime_availability()
		if steering_mode == "tilt" and tilt != null and not tilt.is_available() and not tilt.is_unavailable():
			tilt.activate()
		_apply_mode_visibility()
		var kind: String = drive.car.kind if drive != null and is_instance_valid(drive.car) else ""
		_door_button.visible = kind == "bus"
		_cargo_button.visible = kind == RoadKind.TRUCK
		_sync_doors()
		_sync_inputs()
		for label in [_gas_hint, _brake_hint, _exit_hint]:
			if label != null: label.visible = key_hints_shown


## Drops every held pointer and key state (focus loss, pause, modal, exit).
## The wheel itself springs back in `step`; inputs read as released at once.
func cancel_all() -> void:
	# Tilt suspension is owned solely by set_suspended (driven from
	# Main's unified condition); a cancel only arms recalibration so
	# the next valid sample after resuming becomes the neutral.
	if tilt != null and tilt.is_active(): tilt.arm_recalibration()
	_wheel_pointer = -2
	_arrow_pointer = -2
	_arrow_side = 0
	_horn_pointer = -2
	_tilt_pointer = -2
	if _arrow_left_pad != null: _arrow_left_pad.set_pressed(false)
	if _arrow_right_pad != null: _arrow_right_pad.set_pressed(false)
	if _horn_button != null: _horn_button.set_pressed(false)
	_gas_pointer = -2
	_brake_pointer = -2
	_exit_pointer = -2
	_door_pointer = -2
	_passenger_pointer = -2
	_key_gas = false
	_key_brake = false
	_key_space = false
	_key_left = false
	_key_right = false
	_regrip_grace = 0.0
	_horn_candidate = false
	_suspended = false
	if _hub != null: _hub.scale = Vector2.ONE
	_sync_inputs()
	if not driving_active:
		# Rejected fingers stay tracked while the drive continues, so a
		# still-held extra finger cannot leak after a mid-drive cancel;
		# leaving Free Drive ends their cycle for good.
		_swallowed_pointers.clear()
		steer_value = 0.0
		_assist_shown = 0.0
		_apply_wheel_rotation()


## Drops a stale claim for one pointer index (its release was lost and the
## OS reused the index): the control reads as released, no horn or exit
## fires, and every other finger keeps its claim.
func clear_pointer(pointer: int) -> void:
	_swallowed_pointers.erase(pointer)
	var had := false
	if _wheel_pointer == pointer:
		_wheel_pointer = -2
		_regrip_grace = 0.0
		_horn_candidate = false
		_suspended = false
		if _hub != null: _hub.scale = Vector2.ONE
		had = true
	if _gas_pointer == pointer:
		_gas_pointer = -2
		had = true
	if _brake_pointer == pointer:
		_brake_pointer = -2
		had = true
	if _door_pointer == pointer:
		_door_pointer = -2
		had = true
	if _passenger_pointer == pointer:
		_passenger_pointer = -2
		had = true
	if _exit_pointer == pointer:
		_exit_pointer = -2
		had = true
	if _arrow_pointer == pointer:
		_arrow_pointer = -2
		_arrow_side = 0
		_sync_arrow_pads()
		had = true
	if _horn_pointer == pointer:
		_horn_pointer = -2
		if _horn_button != null: _horn_button.set_pressed(false)
		had = true
	if _tilt_pointer == pointer:
		_tilt_pointer = -2
		had = true
	if had: _sync_inputs()


func show_key_hints() -> void:
	if key_hints_shown: return
	key_hints_shown = true
	for label in [_gas_hint, _brake_hint, _exit_hint]:
		if label != null: label.visible = driving_active


func set_dark(value: bool) -> void:
	if dark == value: return
	dark = value
	if _speedometer != null: _speedometer.restyle(dark, _scale)
	for control in [_halo, _rim, _hub, _gas_pedal, _brake_pedal, _exit_button, _door_button, _cargo_button, _portrait, _arrow_left_pad, _arrow_right_pad, _horn_button, _tilt_bar]:
		if control != null:
			control.set("dark", dark)
			control.queue_redraw()
	if _tilt_puck_gold != null:
		_tilt_puck_gold.color = Color("d9a84a") if dark else Color("efbd60")
	if _gas_fill != null: _update_gas_indicator()


## Pedal touches forgive a near miss, but the slop keeps a neutral dead
## gap at the midpoint to the neighbouring pedal (and clearance below the
## Door button), so no pedal can ever steal another control's touch.
func _gas_hit_rect() -> Rect2:
	var rect := gas_rect.grow(6.0 * _scale)
	if brake_rect.size.x > 0.0 and gas_rect.size.x > 0.0:
		var mid_x := (brake_rect.end.x + gas_rect.position.x) * 0.5
		rect.position.x = maxf(rect.position.x, mid_x + 2.0 * _scale)
	return rect


func _brake_hit_rect() -> Rect2:
	var rect := brake_rect.grow(6.0 * _scale)
	if gas_rect.size.x > 0.0 and brake_rect.size.x > 0.0:
		var mid_x := (brake_rect.end.x + gas_rect.position.x) * 0.5
		rect.end.x = minf(rect.end.x, mid_x - 2.0 * _scale)
	if _vehicle_button_shown() and door_rect.size.x > 0.0:
		rect.position.y = maxf(rect.position.y, door_rect.end.y + 2.0 * _scale)
	return rect


## The wheel halo, plus a bottom-left corner apron for a thumb that lands
## near the bezel. Every other control's effective zone, padded by the
## same margin, is excluded for both, so a neutral strip always separates
## the wheel zone from Exit, the pedals and the Door button.
func _wheel_hit(point: Vector2) -> bool:
	if wheel_rect.size.x <= 0.0: return false
	var pad := 4.0 * _scale
	if exit_rect.size.x > 0.0 and exit_rect.grow(pad).has_point(point): return false
	if gas_rect.size.x > 0.0 and _gas_hit_rect().grow(pad).has_point(point): return false
	if brake_rect.size.x > 0.0 and _brake_hit_rect().grow(pad).has_point(point): return false
	if _vehicle_button_shown() and door_rect.size.x > 0.0 and door_rect.grow(pad).has_point(point): return false
	if _portrait_shown() and passenger_rect.grow(pad).has_point(point): return false
	if point.distance_to(wheel_center()) <= wheel_radius() * 1.35: return true
	if point.x > wheel_rect.end.x + 12.0 * _scale or point.y < wheel_rect.position.y - 12.0 * _scale: return false
	return true


func hit_test(point: Vector2) -> bool:
	if not driving_active or not visible: return false
	if _vehicle_button_shown() and door_rect.has_point(point): return true
	if _portrait_shown() and passenger_rect.has_point(point): return true
	if exit_rect.size.x > 0.0 and exit_rect.has_point(point): return true
	if gas_rect.size.x > 0.0 and _gas_hit_rect().has_point(point): return true
	if brake_rect.size.x > 0.0 and _brake_hit_rect().has_point(point): return true
	match steering_mode:
		"arrows":
			if _horn_button != null and _horn_button.visible and horn_rect.has_point(point): return true
			return arrows_rect.size.x > 0.0 and arrows_rect.has_point(point)
		"tilt":
			if _horn_button != null and _horn_button.visible and horn_rect.has_point(point): return true
			return tilt_rect.size.x > 0.0 and tilt_rect.has_point(point)
	return _wheel_hit(point)


func snapshot() -> Dictionary:
	return {
		"active": driving_active,
		"steering_mode": steering_mode,
		"wheel_pointer": _wheel_pointer,
		"arrow_pointer": _arrow_pointer,
		"arrow_side": _arrow_side,
		"horn_pointer": _horn_pointer,
		"tilt_pointer": _tilt_pointer,
		"tilt_supported": is_tilt_supported(),
		"tilt_selectable": is_tilt_selectable(),
		"tilt_unavailable": tilt != null and tilt.is_unavailable(),
		"gas_pointer": _gas_pointer,
		"brake_pointer": _brake_pointer,
		"exit_pointer": _exit_pointer,
		"door_pointer": _door_pointer,
		"steer": steer_value,
		"gas": gas_held,
		"gas_throttle": gas_throttle,
		"brake": brake_held,
		"reverse": reverse_held,
		"wheel_rect": wheel_rect,
		"arrow_left_rect": arrow_left_rect,
		"arrow_right_rect": arrow_right_rect,
		"arrows_rect": arrows_rect,
		"horn_rect": horn_rect,
		"tilt_rect": tilt_rect,
		"gas_rect": gas_rect,
		"brake_rect": brake_rect,
		"exit_rect": exit_rect,
		"speed_kmh": displayed_kmh(),
		"speed_ratio": speedometer_ratio(),
		"speed_reversing": speedometer_reversing(),
	}


## What the speedometer shows right now.
func displayed_kmh() -> int:
	return _speedometer.displayed_kmh() if _speedometer != null else 0


func speedometer_ratio() -> float:
	return _speedometer.speedometer_ratio() if _speedometer != null else 0.0


func speedometer_reversing() -> bool:
	return _speedometer != null and _speedometer.speedometer_reversing()


## Reads the session's actual speed (never the pedal), also while suspended.
## Costs nothing while the shown values stay the same.
func _update_speedometer() -> void:
	if _speedometer == null: return
	if driving_active and drive != null and is_instance_valid(drive):
		_speedometer.show_speed(FreeDrive.display_kmh(drive.drive_speed), drive.speedometer_ratio(), drive.is_reversing())
	else:
		_speedometer.show_speed(0, 0.0, false)


## Keyboard state, written by ViewMode while Free Drive is active. Space is
## brake-only (`brake_held` without `reverse_held`) and can never reverse.
func set_key_gas(value: bool) -> void:
	_key_gas = value
	_sync_inputs()


func set_key_brake(value: bool) -> void:
	_key_brake = value
	_sync_inputs()


func set_key_space(value: bool) -> void:
	_key_space = value
	_sync_inputs()


func set_key_steer(left: bool, right: bool) -> void:
	_key_left = left
	_key_right = right
	if left or right: _regrip_grace = 0.0


func _sync_inputs() -> void:
	gas_held = _gas_pointer != -2 or _key_gas
	gas_throttle = 1.0 if _key_gas or not gas_held else _pointer_throttle
	var pedal_brake := _brake_pointer != -2 or _key_brake
	brake_held = pedal_brake or _key_space
	reverse_held = pedal_brake
	if _gas_pedal != null:
		_gas_pedal.set_state(gas_held, false)
		_update_gas_indicator()
	if _brake_pedal != null: _brake_pedal.set_state(brake_held, _brake_shows_reverse)
	if drive != null and is_instance_valid(drive):
		drive.gas_held = gas_held
		drive.gas_throttle = gas_throttle
		drive.brake_held = brake_held
		drive.reverse_held = reverse_held


## Fill height and warmth follow the throttle; the upper chevron wakes with it.
## Called every frame, writes only when something shown actually changed.
func _update_gas_indicator() -> void:
	if gas_held == _shown_held and gas_throttle == _shown_throttle and _scale == _shown_scale \
			and dark == _shown_dark and gas_rect.size == _shown_size: return
	_shown_held = gas_held
	_shown_throttle = gas_throttle
	_shown_scale = _scale
	_shown_dark = dark
	_shown_size = gas_rect.size
	indicator_updates += 1
	var share := clampf(gas_throttle, 0.0, 1.0) if gas_held else 0.0
	_gas_fill.visible = gas_held
	_gas_fill.scale = Vector2(1.0, lerpf(GAS_FILL_MIN, 1.0, share))
	_gas_fill.modulate = GAS_FILL_LOW_DARK.lerp(GAS_FILL_HIGH_DARK, share) if dark else GAS_FILL_LOW.lerp(GAS_FILL_HIGH, share)
	_upper_chevron.modulate.a = lerpf(0.35, 1.0, share) if gas_held else 1.0
	_upper_chevron.scale = Vector2.ONE * (1.0 + UPPER_CHEVRON_GROW * share)


func _set_pointer_throttle(y: float) -> void:
	var pad := gas_rect.size.y * GAS_END_PADDING
	_pointer_throttle = clampf(inverse_lerp(gas_rect.end.y - pad, gas_rect.position.y + pad, y), 0.0, 1.0)
	_sync_inputs()


func _apply_wheel_rotation() -> void:
	if _rotator != null:
		_rotator.rotation = deg_to_rad(clampf(steer_value + _assist_shown, -1.0, 1.0) * 85.0)


## Turns the wheel with the assistant, at the pace of the vehicle's front wheels.
func _follow_assist(delta: float) -> void:
	var target: float = drive.assist_steer()
	if _assist_shown == target: return
	_assist_shown = lerpf(_assist_shown, target, 1.0 - exp(-FreeDrive.STEER_FOLLOW * delta))
	if absf(_assist_shown - target) < 0.001: _assist_shown = target
	_apply_wheel_rotation()


## The per-frame half: keyboard steering ramps, a released wheel springs
## back over roughly 0.3 s, inputs mirror into the session, the speedometer
## refreshes.
## Steering itself is only a Control rotation here — never a `_draw`.
func _process(delta: float) -> void:
	step(delta)


func step(delta: float) -> void:
	if not driving_active or delta <= 0.0: return
	if _input_suspended:
		_update_speedometer()
		return
	var key_target := 0.0
	if _key_left and not _key_right: key_target = -1.0
	elif _key_right and not _key_left: key_target = 1.0
	match steering_mode:
		"arrows":
			# Keyboard steering always overrides the pads; otherwise a
			# held pad ramps in gently then firmly, release re-centres.
			if key_target != 0.0:
				steer_value = move_toward(steer_value, key_target, delta * 3.0)
			elif _arrow_pointer != -2:
				var rate := 1.8 if absf(steer_value) < 0.35 else 3.2
				steer_value = move_toward(steer_value, float(_arrow_side), delta * rate)
			else:
				steer_value *= exp(-8.0 * delta)
				if absf(steer_value) < 0.01: steer_value = 0.0
		"tilt":
			if tilt != null:
				var tilt_out: float = tilt.step(delta)
				if tilt.is_unavailable():
					_fallback_from_tilt()
				elif key_target != 0.0:
					steer_value = move_toward(steer_value, key_target, delta * 3.0)
				else:
					steer_value = tilt_out
			if _puck_pop > 0.0:
				_puck_pop = maxf(0.0, _puck_pop - delta * 3.0)
			_update_tilt_puck()
		_:
			if _wheel_pointer == -2:
				if _key_left or _key_right: _regrip_grace = 0.0
				if key_target != 0.0 or _key_left or _key_right:
					steer_value = move_toward(steer_value, key_target, delta * 3.0)
				else:
					# Split the step at grace expiry: the slow hold rate applies
					# only until the grace ends, the fast spring-back after it.
					var rest := delta
					if _regrip_grace > 0.0:
						var hold := minf(rest, _regrip_grace)
						_regrip_grace -= hold
						steer_value *= exp(-1.5 * hold)
						rest -= hold
					if rest > 0.0:
						steer_value *= exp(-10.0 * rest)
						if absf(steer_value) < 0.01: steer_value = 0.0
				_apply_wheel_rotation()
	if drive != null and is_instance_valid(drive):
		drive.steer_input = steer_value
		_follow_assist(delta)
		_sync_doors()
		_brake_shows_reverse = drive.drive_speed < -0.5 or (absf(drive.drive_speed) <= 0.5 and not gas_held and not brake_held)
		_sync_inputs()
	_update_speedometer()


## Whether the one contextual button above Brake is there: bus doors or truck
## cargo, never both and nothing for a car.
func _vehicle_button_shown() -> bool:
	return _door_button != null and _cargo_button != null and (_door_button.visible or _cargo_button.visible)


## Who rides along (or null), in the clothes of the season.
func show_passenger(passenger, dress := 0, christmas := false) -> void:
	_ensure_controls()
	_portrait.show_passenger(passenger, dress, christmas)
	if passenger == null: _passenger_pointer = -2


## The passenger cannot get out here.
func answer_passenger() -> void:
	if _portrait != null: _portrait.answer()


func _portrait_shown() -> bool:
	return _portrait != null and _portrait.visible and passenger_rect.has_area()


func _sync_doors() -> void:
	if not _vehicle_button_shown() or drive == null or not is_instance_valid(drive.car): return
	var slow: bool = drive.can_serve(true)
	if _cargo_button.visible: _cargo_button.show_state(slow and drive.active_bay_ready, drive.active_bay_ready)
	else: _door_button.show_state(slow, drive.doors_open, drive.active_bay_ready)


## Claims one pointer for one zone; anything else falls through to the
## camera look-around, so a third finger on empty sky still steers the view.
func handle(event: InputEvent) -> bool:
	if not driving_active or event.device == InputEvent.DEVICE_ID_EMULATION: return false
	var pointer := -2
	var pressed := false
	var released := false
	var canceled := false
	var point := Vector2.ZERO
	var relative := Vector2.ZERO
	if event is InputEventScreenTouch:
		pointer = event.index
		pressed = event.pressed and not event.canceled
		released = not event.pressed
		canceled = event.canceled
		point = event.position
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		pointer = -1
		pressed = event.pressed
		released = not event.pressed
		point = event.position
	elif event is InputEventScreenDrag:
		pointer = event.index
		point = event.position
		relative = event.relative
	elif event is InputEventMouseMotion:
		pointer = -1
		point = event.position
		relative = event.relative
	else:
		return false
	if pressed:
		if _vehicle_button_shown() and door_rect.has_point(point):
			if _door_pointer == -2: _door_pointer = pointer
			elif _door_pointer != pointer: _swallowed_pointers[pointer] = true
			return true
		if _portrait_shown() and passenger_rect.has_point(point):
			if _passenger_pointer == -2: _passenger_pointer = pointer
			elif _passenger_pointer != pointer: _swallowed_pointers[pointer] = true
			return true
		if exit_rect.size.x > 0.0 and exit_rect.has_point(point):
			if _exit_pointer == -2: _exit_pointer = pointer
			elif _exit_pointer != pointer: _swallowed_pointers[pointer] = true
			return true
		if gas_rect.size.x > 0.0 and _gas_hit_rect().has_point(point):
			if _gas_pointer == -2:
				_gas_pointer = pointer
				_set_pointer_throttle(point.y)
			elif _gas_pointer != pointer: _swallowed_pointers[pointer] = true
			return true
		if brake_rect.size.x > 0.0 and _brake_hit_rect().has_point(point):
			if _brake_pointer == -2: _brake_pointer = pointer
			elif _brake_pointer != pointer: _swallowed_pointers[pointer] = true
			_sync_inputs()
			return true
		if steering_mode == "arrows":
			if _horn_button != null and _horn_button.visible and horn_rect.size.x > 0.0 and horn_rect.has_point(point):
				if _horn_pointer == -2:
					_horn_pointer = pointer
					_horn_button.set_pressed(true)
				elif _horn_pointer != pointer: _swallowed_pointers[pointer] = true
				return true
			if arrows_rect.size.x > 0.0 and arrows_rect.has_point(point):
				# One pointer owns the whole dual-pad area, groove
				# included; a second finger is swallowed whole.
				if _arrow_pointer != -2:
					if _arrow_pointer != pointer: _swallowed_pointers[pointer] = true
					return true
				_arrow_pointer = pointer
				_update_arrow_side(point)
				_sync_arrow_pads()
				return true
		elif steering_mode == "tilt":
			if _horn_button != null and _horn_button.visible and horn_rect.size.x > 0.0 and horn_rect.has_point(point):
				if _horn_pointer == -2:
					_horn_pointer = pointer
					_horn_button.set_pressed(true)
				elif _horn_pointer != pointer: _swallowed_pointers[pointer] = true
				return true
			if tilt_rect.size.x > 0.0 and tilt_rect.has_point(point):
				if _tilt_pointer != -2:
					if _tilt_pointer != pointer: _swallowed_pointers[pointer] = true
					return true
				_tilt_pointer = pointer
				return true
		if steering_mode == "wheel" and wheel_rect.size.x > 0.0 and _wheel_hit(point):
			# A second finger on the halo or apron never hijacks a drag
			# already owned by another pointer; it is swallowed whole.
			if _wheel_pointer != -2:
				if _wheel_pointer != pointer: _swallowed_pointers[pointer] = true
				return true
			var offset := point - wheel_center()
			var radius := wheel_radius()
			_regrip_grace = 0.0
			_wheel_pointer = pointer
			_horn_candidate = offset.length() <= radius * 0.36
			_horn_press_msec = Time.get_ticks_msec()
			_horn_start = point
			_prev_vec = offset
			_suspended = false
			if _horn_candidate and _hub != null: _hub.scale = Vector2.ONE * 1.12
			return true
		return false
	if released:
		if _swallowed_pointers.has(pointer):
			_swallowed_pointers.erase(pointer)
			return true
		var claimed := false
		if pointer == _gas_pointer:
			_gas_pointer = -2
			_sync_inputs()
			claimed = true
		elif pointer == _brake_pointer:
			_brake_pointer = -2
			_sync_inputs()
			claimed = true
		elif pointer == _door_pointer:
			_door_pointer = -2
			claimed = true
			if not canceled and door_rect.has_point(point):
				if _cargo_button.visible: cargo_requested.emit()
				elif _door_button.visible: doors_requested.emit()
		elif pointer == _passenger_pointer:
			_passenger_pointer = -2
			claimed = true
			if not canceled and passenger_rect.has_point(point): passenger_requested.emit()
		elif pointer == _exit_pointer:
			_exit_pointer = -2
			claimed = true
			if not canceled and exit_rect.has_point(point): exit_requested.emit()
		elif pointer == _arrow_pointer:
			_arrow_pointer = -2
			_arrow_side = 0
			_sync_arrow_pads()
			claimed = true
		elif pointer == _horn_pointer:
			_horn_pointer = -2
			if _horn_button != null: _horn_button.set_pressed(false)
			claimed = true
			if not canceled and horn_rect.has_point(point): horn_requested.emit()
		elif pointer == _tilt_pointer:
			_tilt_pointer = -2
			claimed = true
			if not canceled and tilt_rect.has_point(point):
				if tilt != null: tilt.calibrate_now()
				_puck_pop = 1.0
				_update_tilt_puck()
		elif pointer == _wheel_pointer:
			_wheel_pointer = -2
			claimed = true
			if not canceled and not _key_left and not _key_right and absf(steer_value) > 0.15: _regrip_grace = REGRIP_HOLD_SECONDS
			if _horn_candidate and not canceled and point.distance_to(_horn_start) <= 16.0 * _scale and Time.get_ticks_msec() - _horn_press_msec <= 350:
				horn_requested.emit()
			_horn_candidate = false
			_suspended = false
			if _hub != null: _hub.scale = Vector2.ONE
		return claimed
	# Dragging / mouse motion: only the pointer that owns a zone acts.
	if _swallowed_pointers.has(pointer): return true
	if pointer == _gas_pointer:
		_set_pointer_throttle(point.y)
		return true
	if pointer == _brake_pointer or pointer == _exit_pointer or pointer == _door_pointer or pointer == _passenger_pointer: return true
	if pointer == _arrow_pointer:
		# Sliding across the groove switches direction in place.
		_update_arrow_side(point)
		_sync_arrow_pads()
		return true
	if pointer == _horn_pointer or pointer == _tilt_pointer: return true
	if pointer != _wheel_pointer: return false
	var center := wheel_center()
	var radius := wheel_radius()
	var cur := point - center
	if _horn_candidate:
		if point.distance_to(_horn_start) > 16.0 * _scale:
			_horn_candidate = false
			_prev_vec = cur
			_suspended = cur.length() < radius * 0.40
			if _hub != null: _hub.scale = Vector2.ONE
		return true
	if cur.length() < radius * 0.40:
		# Inside the hub the angle would flip 180 degrees: suspend and
		# rebase once outside instead of accumulating a jump.
		_suspended = true
		return true
	if _suspended:
		_prev_vec = cur
		_suspended = false
		return true
	# Godot 2D cross is positive for clockwise motion (right turn). On the
	# top arc a sideways sweep blends with the rim turning; below it a
	# sweep must still steer the same way, so everywhere except a vertical
	# arc traced along the left or right edge the sideways motion drives.
	# A fast step clean across the hub skips the suspension zone above and
	# would wrap the angle by ~180 degrees; the segment check catches it
	# and uses the sideways motion alone.
	var circular := atan2(_prev_vec.cross(cur), _prev_vec.dot(cur))
	var horiz := clampf(relative.x / maxf(radius, 1.0), -0.35, 0.35)
	var upper := cur.y <= -radius * 0.15
	var crossed_hub := cur.length() >= radius * 0.40 \
			and Geometry2D.get_closest_point_to_segment(Vector2.ZERO, _prev_vec, cur).length() < radius * 0.40
	var delta_angle := circular
	var outer_trace := absf(cur.x) >= radius * 0.72 and cur.length() >= radius * 0.75 \
			and absf(relative.y) >= absf(relative.x) * 1.5
	if crossed_hub:
		delta_angle = horiz
	elif outer_trace:
		delta_angle = circular
	elif upper:
		delta_angle = lerpf(circular, horiz, 0.6) if circular * horiz >= 0.0 else horiz
	elif cur.y >= radius * 0.25:
		delta_angle = horiz
	else:
		delta_angle = lerpf(lerpf(circular, horiz, 0.6), horiz, inverse_lerp(-radius * 0.15, radius * 0.25, cur.y))
		if delta_angle * horiz < 0.0: delta_angle = horiz
	steer_value = clampf(steer_value + delta_angle / FULL_LOCK_RAD, -1.0, 1.0)
	_prev_vec = cur
	_apply_wheel_rotation()
	if drive != null and is_instance_valid(drive): drive.steer_input = steer_value
	return true


## Soft circular plate under the wheel, painted once per layout/theme.
class Halo extends Control:
	var dark := false
	var ui_scale := 1.0

	func _draw() -> void:
		var c := size * 0.5
		var r := size.x * 0.5
		draw_circle(c, r, Color("fff6df", 0.16 if dark else 0.30))
		draw_arc(c, r - 2.0 * ui_scale, 0.0, TAU, 48, Color("dce5d2", 0.45) if dark else Color("4d6343", 0.35), maxf(1.5, 2.5 * ui_scale), true)


## The rotating rim and three wooden spokes. Steering sets only `rotation`
## on the parent Control. Godot invalidates the rotating Control itself, but
## the child retains its draw commands under that transform.
class WheelRim extends Control:
	const ALIGNMENT_GOLD := Color("efbd60")

	var dark := false
	var ui_scale := 1.0

	func _draw() -> void:
		var c := size * 0.5
		var radius := size.x * 0.5
		var rim_r := radius * 0.90
		var w := maxf(2.5, radius * 0.17)
		var wood := Color("9c7350") if dark else Color("8a6242")
		draw_arc(c, rim_r, 0.0, TAU, 48, wood, w, true)
		draw_arc(c, rim_r - w * 0.30, -2.4, -0.7, 24, Color(1.0, 0.95, 0.85, 0.35), maxf(1.2, w * 0.28), true)
		for spoke_deg in [0.0, 180.0, 90.0]:
			var dir := Vector2.from_angle(deg_to_rad(spoke_deg))
			draw_line(c + dir * radius * 0.28, c + dir * (rim_r - w * 0.30), wood.darkened(0.08), w * 0.78, true)
		draw_circle(c, radius * 0.30, wood)
		var stripe := alignment_stripe()
		draw_line(stripe.position, stripe.end, ALIGNMENT_GOLD, w * 0.42, true)

	func alignment_stripe() -> Rect2:
		var r := size.x * 0.5
		return Rect2(size * 0.5 - Vector2(0, r * 0.96), Vector2(0, r * 0.12))


## Stationary terracotta horn hub with its cream collar, painted once.
class HornHub extends Control:
	var dark := false
	var ui_scale := 1.0

	func _draw() -> void:
		var c := size * 0.5
		var u := size.x / 80.0
		draw_circle(c, size.x * 0.46, Color("fff6df"))
		draw_circle(c, size.x * 0.37, Color("d85a44"))
		var cream := Color("fff6df")
		draw_colored_polygon(PackedVector2Array([
			c + Vector2(-9.0, -3.0) * u, c + Vector2(1.0, -7.0) * u,
			c + Vector2(9.0, -11.0) * u, c + Vector2(9.0, 11.0) * u,
			c + Vector2(1.0, 7.0) * u, c + Vector2(-9.0, 3.0) * u]), cream)
		draw_line(c + Vector2(-14.0, 0.0) * u, c + Vector2(-9.0, 0.0) * u, cream, 4.0 * u, true)


## The painterly digital speedometer: whole km/h over a horizontal speed bar,
## with a small arrow while reversing. The plate, track, gradient bar and arrow
## paint on layout and theme changes only. A new speed just resizes the clip
## over the static bar and swaps the label text when the whole number changes.
class Speedometer extends Control:
	const BAR_STEP_PX := 0.25
	const GREEN := Color("579e4e")
	const YELLOW := Color("e5c149")
	const ORANGE := Color("e0853a")
	const RED := Color("c45448")
	const DEEP_RED := Color("b4423a")

	var dark := false
	var ui_scale := 1.0
	## Fixed along the whole bar; the clip only reveals more of it. Orange
	## holds up to 0.80 (a car's full meadow speed), red begins above that.
	var gradient := Gradient.new()
	var _displayed_kmh := 0
	var _ratio := 0.0
	var _reversing := false
	var _track := Rect2()
	var _kmh_label: Label
	var _unit_label: Label
	var _reverse_arrow: ReverseArrow
	var _bar_clip: Control
	var _bar: SpeedBar

	func _init() -> void:
		gradient.offsets = PackedFloat32Array([0.0, 0.42, 0.72, 0.80, 0.86, 1.0])
		gradient.colors = PackedColorArray([GREEN, YELLOW, ORANGE, ORANGE, RED, DEEP_RED])
		_kmh_label = _make_label("0", HORIZONTAL_ALIGNMENT_RIGHT)
		_unit_label = _make_label("km/h", HORIZONTAL_ALIGNMENT_LEFT)
		_reverse_arrow = ReverseArrow.new()
		_reverse_arrow.hide()
		_bar_clip = Control.new()
		_bar_clip.clip_contents = true
		_bar = SpeedBar.new()
		_bar.gradient = gradient
		_bar_clip.add_child(_bar)
		for control in [_reverse_arrow, _bar_clip, _bar]:
			control.mouse_filter = Control.MOUSE_FILTER_IGNORE
			control.visibility_layer = 2
		add_child(_reverse_arrow)
		add_child(_bar_clip)

	func _make_label(text: String, alignment: HorizontalAlignment) -> Label:
		var label := Label.new()
		label.text = text
		label.horizontal_alignment = alignment
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.visibility_layer = 2
		add_child(label)
		return label

	## Places the parts for the current size and repaints the static layers.
	func restyle(for_dark: bool, for_scale: float) -> void:
		dark = for_dark
		ui_scale = for_scale
		var s := ui_scale
		var ink := Color("fff2d6") if dark else Color("2f3b2c")
		var digits := maxi(8, roundi(26.0 * s))
		var unit := maxi(6, roundi(14.0 * s))
		var middle := size.x * 0.5
		for label in [_kmh_label, _unit_label]:
			label.add_theme_color_override("font_color", ink)
		_kmh_label.add_theme_font_size_override("font_size", digits)
		_unit_label.add_theme_font_size_override("font_size", unit)
		# Digits and the small unit stand on one shared baseline.
		var font := _kmh_label.get_theme_font("font")
		var baseline := 27.0 * s
		_kmh_label.position = Vector2(middle - 39.0 * s, baseline - font.get_ascent(digits))
		_kmh_label.size = Vector2(46.0 * s, font.get_height(digits))
		_unit_label.position = Vector2(middle + 11.0 * s, baseline - font.get_ascent(unit))
		_unit_label.size = Vector2(50.0 * s, font.get_height(unit))
		_reverse_arrow.position = Vector2(middle - 51.0 * s, 10.5 * s)
		_reverse_arrow.size = Vector2(19.0 * s, 16.0 * s)
		_reverse_arrow.ui_scale = s
		# `set_dark` may restyle before the first layout, while size is zero.
		var track_w := maxf(0.0, size.x - 28.0 * s)
		_track = Rect2(14.0 * s, 33.5 * s, track_w, 10.0 * s)
		_bar_clip.position = _track.position
		_bar_clip.size = Vector2(_track.size.x * _ratio, _track.size.y)
		_bar.size = _track.size
		queue_redraw()
		_bar.queue_redraw()
		_reverse_arrow.queue_redraw()

	func show_speed(kmh: int, ratio: float, reversing: bool) -> void:
		kmh = maxi(0, kmh)
		ratio = clampf(ratio, 0.0, 1.0) if is_finite(ratio) else 0.0
		if kmh != _displayed_kmh:
			_displayed_kmh = kmh
			_kmh_label.text = str(kmh)
		if reversing != _reversing:
			_reversing = reversing
			_reverse_arrow.visible = reversing
		_ratio = ratio
		var width := _track.size.x * ratio
		var change := absf(width - _bar_clip.size.x)
		# Both ends land exactly; in between skip sub-pixel changes.
		if change >= BAR_STEP_PX or (change > 0.0 and (ratio <= 0.0 or ratio >= 1.0)):
			_bar_clip.size.x = width

	func displayed_kmh() -> int:
		return _displayed_kmh

	func speedometer_ratio() -> float:
		return _ratio

	func speedometer_reversing() -> bool:
		return _reversing

	func gradient_color_at(ratio: float) -> Color:
		return gradient.sample(clampf(ratio, 0.0, 1.0))

	func _draw() -> void:
		if size.x <= 0.0 or size.y <= 0.0: return
		var s := ui_scale
		var plate := StyleBoxFlat.new()
		plate.bg_color = Color("23282c", 0.84) if dark else Color("fff6df", 0.92)
		plate.border_color = Color("dce5d2", 0.35) if dark else Color("9c7350", 0.80)
		plate.set_border_width_all(maxi(1, roundi(2.0 * s)))
		plate.set_corner_radius_all(roundi(size.y * 0.42))
		draw_style_box(plate, Rect2(Vector2.ZERO, size))
		if _track.size.x > 0.0:
			var slot := StyleBoxFlat.new()
			slot.bg_color = Color(0.0, 0.0, 0.0, 0.45) if dark else Color("4d6343", 0.24)
			var rim := 1.5 * s
			slot.set_corner_radius_all(roundi(_track.size.y * 0.5 + rim))
			draw_style_box(slot, _track.grow(rim))


## The full-width gradient capsule inside the track, painted once; the clip
## above it decides how much shows.
class SpeedBar extends Control:
	var gradient: Gradient

	func _draw() -> void:
		if gradient == null: return
		var radius := size.y * 0.5
		if radius <= 0.0 or size.x <= size.y: return
		# Samples follow both round ends and hit every gradient stop exactly.
		var xs: Array[float] = []
		for i in 7:
			var bend := radius * (1.0 - cos(PI * 0.5 * i / 6.0))
			xs.append(bend)
			xs.append(size.x - bend)
		for offset in gradient.offsets:
			if offset * size.x > radius and offset * size.x < size.x - radius: xs.append(offset * size.x)
		xs.sort()
		for i in xs.size() - 1:
			var a := xs[i]
			var b := xs[i + 1]
			if b - a < 0.01: continue
			var ha := _half_height(a, radius)
			var hb := _half_height(b, radius)
			var ca := gradient.sample(a / size.x)
			var cb := gradient.sample(b / size.x)
			var points := PackedVector2Array([Vector2(a, radius - ha), Vector2(b, radius - hb)])
			var colors := PackedColorArray([ca, cb])
			if hb > 0.01:
				points.append(Vector2(b, radius + hb))
				colors.append(cb)
			if ha > 0.01:
				points.append(Vector2(a, radius + ha))
				colors.append(ca)
			if points.size() >= 3:
				draw_polygon(points, colors)

	func _half_height(x: float, radius: float) -> float:
		var from_end := minf(x, size.x - x)
		if from_end >= radius: return radius
		return sqrt(maxf(0.0, radius * radius - (radius - from_end) * (radius - from_end)))


## A small drawn "backwards" arrow (no font glyph), shown only while reversing.
class ReverseArrow extends Control:
	var ui_scale := 1.0

	func _draw() -> void:
		var cy := size.y * 0.5
		var color := Color("d85a44")
		draw_line(Vector2(size.x * 0.40, cy), Vector2(size.x, cy), color, maxf(2.0, 4.0 * ui_scale), true)
		draw_colored_polygon(PackedVector2Array([
			Vector2(0.0, cy), Vector2(size.x * 0.52, 0.0), Vector2(size.x * 0.52, size.y)]), color)


## One tall pedal. The gas plate carries the fill and chevrons as child shapes;
## the brake pedal shows stop bars while moving or braking and a downward
## reverse arrow once stopped (the two-step reverse). Repainted only when its
## state changes.
class Pedal extends Control:
	var is_gas := true
	var pressed_flag := false
	var reversing := false
	var dark := false
	var ui_scale := 1.0

	func set_state(pressed: bool, show_reverse: bool) -> void:
		if pressed == pressed_flag and show_reverse == reversing: return
		pressed_flag = pressed
		reversing = show_reverse
		queue_redraw()

	func _draw() -> void:
		var s := ui_scale
		var base := (Color("4e8a3c") if is_gas else Color("b04a38")) if dark else (Color("5d9c46") if is_gas else Color("c2503e"))
		if pressed_flag: base = base.darkened(0.18)
		var plate := StyleBoxFlat.new()
		plate.bg_color = base
		plate.border_color = Color(0.16, 0.20, 0.15, 0.55)
		plate.set_border_width_all(maxi(1, roundi(2.0 * s)))
		plate.set_corner_radius_all(roundi(14.0 * s))
		var rect := Rect2(Vector2(0, 2.0 * s) if pressed_flag else Vector2.ZERO, size - Vector2(0, 2.0 * s) if pressed_flag else size)
		draw_style_box(plate, rect)
		var cream := Color("fff6df")
		var cx := size.x * 0.5
		if is_gas: return
		if reversing:
			draw_line(Vector2(cx, size.y * 0.26), Vector2(cx, size.y * 0.58), cream, maxf(2.5, 6.0 * s), true)
			var tip_y := size.y * 0.78
			draw_colored_polygon(PackedVector2Array([
				Vector2(cx - 15.0 * s, size.y * 0.56), Vector2(cx + 15.0 * s, size.y * 0.56),
				Vector2(cx, tip_y)]), cream)
		else:
			for i in 2:
				var y := size.y * (0.36 + 0.17 * float(i))
				draw_rect(Rect2(Vector2(cx - 16.0 * s, y - 3.5 * s), Vector2(32.0 * s, 7.0 * s)), cream)


## The two leaves part when open. A gold rim marks a platform the bus can serve,
## already while it rolls in. Repainted on a state change only.
class DoorButton extends Control:
	var dark := false
	var ui_scale := 1.0
	var at_stop := false
	var stopped := false
	var opened := false

	func show_state(can_open: bool, is_open: bool, near_stop: bool) -> void:
		if stopped == can_open and opened == is_open and at_stop == near_stop: return
		stopped = can_open
		opened = is_open
		at_stop = near_stop
		queue_redraw()

	func _draw() -> void:
		var s := ui_scale
		var plate := StyleBoxFlat.new()
		plate.bg_color = Color("528844") if opened else Color("367891")
		if not stopped: plate.bg_color = Color("647272", 0.75)
		if dark: plate.bg_color = plate.bg_color.darkened(0.16)
		plate.border_color = Color("f6c451") if at_stop else Color("294c50")
		plate.set_border_width_all(maxi(1, roundi((4 if at_stop else 2) * s)))
		plate.set_corner_radius_all(roundi(14.0 * s))
		draw_style_box(plate, Rect2(Vector2.ZERO, size))
		var cream := Color("fff6df") if stopped else Color("dce5d2", 0.65)
		for side in [-1, 1]:
			var center := size * 0.5 + Vector2(side * (18 if opened else 8), 0) * s
			draw_rect(Rect2(center - Vector2(6.5, 16) * s, Vector2(13, 32) * s), cream)
			draw_rect(Rect2(center - Vector2(4, 13) * s, Vector2(8, 16) * s), plate.bg_color)
			var tip := size * 0.5 + Vector2(side * (3 if opened else 26), 0) * s
			var dx: float = side * (5 if opened else -5) * s
			draw_polyline(PackedVector2Array([tip + Vector2(dx, -6 * s), tip, tip + Vector2(dx, 6 * s)]), cream, 3 * s, true)


## Truck cargo: a wooden crate over the ramp edge, with an arrow each way (onto
## the bed and off it). The gold rim marks a warehouse ramp within reach.
## Repainted on a state change only.
class CargoButton extends Control:
	var dark := false
	var ui_scale := 1.0
	var enabled := false
	var at_ramp := false

	func show_state(can_load: bool, near_ramp: bool) -> void:
		if enabled == can_load and at_ramp == near_ramp: return
		enabled = can_load
		at_ramp = near_ramp
		queue_redraw()

	func _draw() -> void:
		var s := ui_scale
		var plate := StyleBoxFlat.new()
		plate.bg_color = Color("367891") if enabled else Color("647272", 0.75)
		if dark: plate.bg_color = plate.bg_color.darkened(0.16)
		plate.border_color = Color("f6c451") if at_ramp else Color("294c50")
		plate.set_border_width_all(maxi(1, roundi((4 if at_ramp else 2) * s)))
		plate.set_corner_radius_all(roundi(14.0 * s))
		draw_style_box(plate, Rect2(Vector2.ZERO, size))
		var fade := 1.0 if enabled else 0.65
		var cream := Color("fff6df") if enabled else Color("dce5d2", fade)
		var center := size * 0.5
		# Crate with a frame and one diagonal board.
		var crate := Rect2(center + Vector2(-11, -16) * s, Vector2(22, 22) * s)
		draw_rect(crate, Color("8a5f3a", fade))
		draw_rect(crate.grow(-3.0 * s), Color("d9a866", fade))
		draw_line(crate.position + Vector2(4, 18) * s, crate.position + Vector2(18, 4) * s, Color("8a5f3a", fade), maxf(1.5, 3.0 * s), true)
		# The ramp edge it stands on.
		draw_line(center + Vector2(-26, 11) * s, center + Vector2(26, 11) * s, cream, maxf(2.0, 3.5 * s), true)
		for side in [-1.0, 1.0]:
			var tip := center + Vector2(side * 27.0, -5.0) * s
			draw_line(tip - Vector2(side * 11.0, 0) * s, tip, cream, maxf(1.5, 3.0 * s), true)
			draw_polyline(PackedVector2Array([tip + Vector2(side * -5.0, -5.0) * s, tip, tip + Vector2(side * -5.0, 5.0) * s]), cream, maxf(1.5, 3.0 * s), true)


## One tactile arrow pad of Arrows mode. Repainted only when its
## pressed state flips; the pressed pad sinks slightly and darkens.
class ArrowPad extends Control:
	var dark := false
	var ui_scale := 1.0
	var pad_side := -1
	var pressed_flag := false

	func set_pressed(value: bool) -> void:
		if pressed_flag == value: return
		pressed_flag = value
		queue_redraw()

	func _draw() -> void:
		var s := ui_scale
		var base := Color("7d9b6a") if dark else Color("a5c48b")
		if pressed_flag: base = base.darkened(0.20)
		var plate := StyleBoxFlat.new()
		plate.bg_color = base
		plate.border_color = Color("a4c58a") if dark else Color("608450")
		plate.set_border_width_all(maxi(1, roundi(2.0 * s)))
		plate.set_corner_radius_all(roundi(14.0 * s))
		var rect := Rect2(Vector2(0, 2.0 * s) if pressed_flag else Vector2.ZERO, size - Vector2(0, 2.0 * s) if pressed_flag else size)
		draw_style_box(plate, rect)
		var side := 1.0 if pad_side >= 0 else -1.0
		var c := rect.get_center()
		var half_w := size.x * 0.20
		var half_h := size.y * 0.26
		var tip := c + Vector2(side * half_w, 0.0)
		var arm_x := c.x - side * half_w * 0.65
		var cream := Color("fff6df")
		draw_polyline(PackedVector2Array([
			Vector2(arm_x, c.y - half_h), tip, Vector2(arm_x, c.y + half_h)]), cream, maxf(2.5, 5.0 * s), true)


## The round terracotta Horn button shared by Arrows and Tilt modes:
## the wheel hub's look, standalone. Repainted on press changes only.
class HornButton extends Control:
	var dark := false
	var ui_scale := 1.0
	var pressed_flag := false

	func set_pressed(value: bool) -> void:
		if pressed_flag == value: return
		pressed_flag = value
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var r := size.x * 0.5
		var press_offset := Vector2(0, 2.0 * ui_scale) if pressed_flag else Vector2.ZERO
		draw_circle(c + press_offset + Vector2(0, 2.5 * ui_scale), r, Color(0.02, 0.04, 0.08, 0.35))
		draw_circle(c + press_offset, r, Color("fff6df"))
		var red := Color("c94a36") if pressed_flag else Color("d85a44")
		draw_circle(c + press_offset, r * 0.82, red.darkened(0.16) if dark else red)
		var u := size.x / 80.0
		var cream := Color("fff6df")
		var o := c + press_offset
		draw_colored_polygon(PackedVector2Array([
			o + Vector2(-9.0, -3.0) * u, o + Vector2(1.0, -7.0) * u,
			o + Vector2(9.0, -11.0) * u, o + Vector2(9.0, 11.0) * u,
			o + Vector2(1.0, 7.0) * u, o + Vector2(-9.0, 3.0) * u]), cream)
		draw_line(o + Vector2(-14.0, 0.0) * u, o + Vector2(-9.0, 0.0) * u, cream, 4.0 * u, true)


## The calm wooden level bar of Tilt mode: painted once per
## layout/theme; the puck (a child) moves by transform only.
class TiltBar extends Control:
	var dark := false
	var ui_scale := 1.0

	func _draw() -> void:
		var s := ui_scale
		var plate := StyleBoxFlat.new()
		plate.bg_color = Color("6e5138") if dark else Color("9c7350")
		plate.border_color = Color("dce5d2", 0.5) if dark else Color("4d6343", 0.45)
		plate.set_border_width_all(maxi(1, roundi(2.0 * s)))
		plate.set_corner_radius_all(roundi(size.y * 0.48))
		draw_style_box(plate, Rect2(Vector2.ZERO, size))
		var cream := Color("fff6df")
		var cy := size.y * 0.5
		draw_line(Vector2(size.x * 0.5, size.y * 0.18), Vector2(size.x * 0.5, size.y * 0.82), Color("efbd60"), maxf(2.0, 3.5 * s), true)
		for tick_x in [size.x * 0.22, size.x * 0.78]:
			draw_line(Vector2(tick_x, cy - 6.0 * s), Vector2(tick_x, cy + 6.0 * s), Color(cream, 0.75), maxf(1.5, 2.5 * s), true)


## The `[wheel x]` exit: chosen sage plate, a small wheel glyph and a red
## close badge in the corner. Painted once per layout/theme.
class ExitButton extends Control:
	var dark := false
	var ui_scale := 1.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visibility_layer = 2

	func _draw() -> void:
		var s := ui_scale
		var plate := StyleBoxFlat.new()
		plate.bg_color = Color("4c665a") if dark else Color("d5e5ba")
		plate.border_color = Color("a4c58a") if dark else Color("608450")
		plate.set_border_width_all(maxi(2, roundi(3.0 * s)))
		plate.set_corner_radius_all(roundi(size.y * 0.24))
		draw_style_box(plate, Rect2(Vector2.ZERO, size))
		var ink := Color("dce5d2") if dark else Color("4d6343")
		Icons.draw_steering_wheel_icon(self, Vector2(size.x * 0.36, size.y * 0.5), size.y * 0.30, ink, false, dark)
		var badge := Vector2(size.x - 11.0 * s, 11.0 * s)
		draw_circle(badge, 9.0 * s, Color("d85a44"))
		var x := 4.0 * s
		draw_line(badge + Vector2(-x, -x), badge + Vector2(x, x), Color("fff6df"), maxf(1.5, 2.2 * s), true)
		draw_line(badge + Vector2(x, -x), badge + Vector2(-x, x), Color("fff6df"), maxf(1.5, 2.2 * s), true)
