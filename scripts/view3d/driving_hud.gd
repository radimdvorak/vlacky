extends Control
## Free Drive HUD: a lightweight 2D Control tree for the toy car,
## built for the Galaxy Tab A7. Nothing redraws per frame: the halo, horn hub,
## pedals, exit button and pips paint once (layout/theme/state changes only),
## and steering is a plain Control rotation of the rim layer. Pointers are
## tracked independently per control, so the wheel can be dragged with one
## finger while another holds Gas; a further finger on empty sky is
## swallowed by the locked chase camera without looking around.
## Routing lives in `ViewMode._input`; this control only claims touches in
## its own zones and never touches the camera.
signal horn_requested
signal exit_requested
signal doors_requested

const Icons := preload("res://scripts/ui/icons.gd")

const FreeDrive := preload("res://scripts/free_drive.gd")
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
var _last_parked := Vector2.INF
var gas_rect := Rect2()
var brake_rect := Rect2()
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
var _pips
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
	_pips = Pips.new()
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
	for control in [_halo, _rotator, _hub, _pips, _gas_pedal, _brake_pedal, _exit_button, _door_button, _arrow_left_pad, _arrow_right_pad, _horn_button, _tilt_bar]:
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
	pips_rect = Rect2(viewport_size.x * 0.5 - 48.0 * _scale, bottom - 14.0 * _scale, 96.0 * _scale, 20.0 * _scale)
	if pips_rect.intersects(wheel_rect) or pips_rect.intersects(exit_rect) or pips_rect.intersects(brake_rect) or pips_rect.intersects(gas_rect):
		pips_rect.position = Vector2(gas_rect.end.x - pips_rect.size.x, gas_rect.position.y - gap - pips_rect.size.y)
	_place(_halo, wheel_rect)
	_place(_rotator, wheel_rect)
	_rotator.pivot_offset = wheel_rect.size * 0.5
	var hub_size := diameter * 0.39
	_place(_hub, Rect2(center - Vector2.ONE * hub_size * 0.5, Vector2.ONE * hub_size))
	_hub.pivot_offset = Vector2.ONE * hub_size * 0.5
	door_rect = Rect2(brake_rect.position.x, brake_rect.position.y - gap - exit_size.y, brake_w, exit_size.y)
	if pips_rect.intersects(door_rect):
		pips_rect.position.y = door_rect.position.y - gap - pips_rect.size.y
	_place(_pips, pips_rect)
	_place(_gas_pedal, gas_rect)
	_build_gas_indicator()
	_update_gas_indicator()
	_place(_brake_pedal, brake_rect)
	_place(_exit_button, exit_rect)
	_place(_door_button, door_rect)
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
	_place(_arrow_left_pad, arrow_left_rect)
	_place(_arrow_right_pad, arrow_right_rect)
	_place(_horn_button, horn_rect)
	_place(_tilt_bar, tilt_rect)
	_update_tilt_puck()
	for control in [_halo, _rim, _hub, _pips, _gas_pedal, _brake_pedal, _exit_button, _door_button, _arrow_left_pad, _arrow_right_pad, _horn_button, _tilt_bar]:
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
	var horn_size := 48.0 * _scale
	if steering_mode == "tilt" and tilt_rect.size.x > 0.0:
		return Rect2(tilt_rect.get_center().x - horn_size * 0.5, tilt_rect.position.y - 12.0 * _scale - horn_size, horn_size, horn_size)
	if arrows_rect.size.x > 0.0:
		return Rect2(arrows_rect.position.x + arrow_left_rect.size.x * 0.5 - horn_size * 0.5, arrows_rect.position.y - 12.0 * _scale - horn_size, horn_size, horn_size)
	return Rect2(16.0 * _scale, 16.0 * _scale, horn_size, horn_size)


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
		_apply_wheel_rotation()
		_update_tilt_puck()
		# Step is skipped while suspended, so the session would keep
		# its last inputs and coast on turning; clear them at entry.
		# clear_inputs leaves drive_speed and _reverse_armed intact.
		if drive != null: drive.clear_inputs()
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
	var cx := _tilt_bar.size.x * 0.5 + steer_value * travel
	_tilt_puck.position = Vector2(cx, _tilt_bar.size.y * 0.5)
	_tilt_puck.scale = Vector2.ONE * puck_r * (1.0 + 0.30 * _puck_pop)


func set_active(value: bool, for_drive = null) -> void:
	driving_active = value
	if for_drive != null: drive = for_drive
	visible = value
	if not value:
		cancel_all()
	else:
		_ensure_controls()
		if tilt != null: tilt.reset_runtime_availability()
		if steering_mode == "tilt" and tilt != null and not tilt.is_available() and not tilt.is_unavailable():
			tilt.activate()
		_apply_mode_visibility()
		_door_button.visible = drive != null and drive.bus
		_last_parked = Vector2.INF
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
	for control in [_halo, _rim, _hub, _pips, _gas_pedal, _brake_pedal, _exit_button, _door_button, _arrow_left_pad, _arrow_right_pad, _horn_button, _tilt_bar]:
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
	if _door_button != null and _door_button.visible and door_rect.size.x > 0.0:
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
	if _door_button != null and _door_button.visible and door_rect.size.x > 0.0 and door_rect.grow(pad).has_point(point): return false
	if point.distance_to(wheel_center()) <= wheel_radius() * 1.35: return true
	if point.x > wheel_rect.end.x + 12.0 * _scale or point.y < wheel_rect.position.y - 12.0 * _scale: return false
	return true


func hit_test(point: Vector2) -> bool:
	if not driving_active or not visible: return false
	if _door_button.visible and door_rect.has_point(point): return true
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
	}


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
		_rotator.rotation = deg_to_rad(steer_value * 85.0)


## The per-frame half: keyboard steering ramps, a released wheel springs
## back over roughly 0.3 s, inputs mirror into the session, pips refresh.
## Steering itself is only a Control rotation here — never a `_draw`.
func _process(delta: float) -> void:
	step(delta)


func step(delta: float) -> void:
	if not driving_active or delta <= 0.0 or _input_suspended: return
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
		_sync_doors()
		_brake_shows_reverse = drive.drive_speed < -0.5 or (absf(drive.drive_speed) <= 0.5 and not gas_held and not brake_held)
		_sync_inputs()
		var speed := absf(float(drive.drive_speed))
		var lit := 0 if speed < 1.0 else clampi(roundi(speed / FreeDrive.MAX_FORWARD_SPEED * 4.0), 0, 4)
		if _pips != null: _pips.set_state(lit, drive.drive_speed < -0.5)


func _sync_doors() -> void:
	if not _door_button.visible or not is_instance_valid(drive.car): return
	var stopped: bool = drive.drive_speed == 0.0 and drive.car.speed == 0.0
	if not stopped: _last_parked = Vector2.INF
	if stopped and _last_parked != drive.car.position:
		_last_parked = drive.car.position
		_door_button.at_stop = drive.platform() != null
		_door_button.queue_redraw()
	_door_button.show_state(stopped, drive.doors_open)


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
		if _door_button.visible and door_rect.has_point(point):
			if _door_pointer == -2: _door_pointer = pointer
			elif _door_pointer != pointer: _swallowed_pointers[pointer] = true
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
			if not canceled and door_rect.has_point(point): doors_requested.emit()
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
	if pointer == _brake_pointer or pointer == _exit_pointer or pointer == _door_pointer: return true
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


## Four quiet speed pips; repainted only when the lit count or the reverse
## state changes (the caller compares, `set_state` guards again).
class Pips extends Control:
	var dark := false
	var ui_scale := 1.0
	var _lit := -1
	var _reverse := false

	func set_state(lit: int, reverse: bool) -> void:
		if lit == _lit and reverse == _reverse: return
		_lit = lit
		_reverse = reverse
		queue_redraw()

	func _draw() -> void:
		var s := ui_scale
		var ink := Color("dce5d2") if dark else Color("4d6343")
		var on := Color("d85a44") if _reverse else (Color("a4c58a") if dark else Color("6da34e"))
		var step := 24.0 * s
		var r := 5.5 * s
		var start_x := size.x * 0.5 - step * 1.5
		for i in 4:
			var c := Vector2(start_x + step * float(i), size.y * 0.5)
			draw_circle(c, r, Color(on, 0.92) if i < _lit else Color(ink, 0.28))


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


## The two leaves part when open. A gold rim marks a nearby platform.
class DoorButton extends Control:
	var dark := false
	var ui_scale := 1.0
	var at_stop := false
	var stopped := false
	var opened := false

	func show_state(can_open: bool, is_open: bool) -> void:
		if stopped == can_open and opened == is_open: return
		stopped = can_open
		opened = is_open
		queue_redraw()

	func _draw() -> void:
		var s := ui_scale
		var plate := StyleBoxFlat.new()
		plate.bg_color = Color("528844") if opened else Color("367891")
		if not stopped: plate.bg_color = Color("647272", 0.75)
		if dark: plate.bg_color = plate.bg_color.darkened(0.16)
		plate.border_color = Color("f6c451") if stopped and at_stop else Color("294c50")
		plate.set_border_width_all(maxi(1, roundi((4 if stopped and at_stop else 2) * s)))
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
