extends Control
## Child-friendly 3D Sky Date control: a live Moon-phase entry button
## (56 logical px, right column) opening a bottom-centre card with
## previous/next day buttons, a whole-year scrubber (seasonal
## gradient track, four seasonal landmarks, a glowing Today tick and
## a live Moon-phase thumb) and a picture-only Today button. Works
## in the landscape overview, the cab/chase view and the Planetarium
## (Sky Explorer); hidden in the classic sky. All interaction is
## routed manually by ViewMode (mouse-ignore Control, emulated
## device events ignored, single-pointer ownership), exactly like
## the cab picker and the explorer overlay. Date moves go through
## Main.set_sky_date_offset: scrub drags defer the Sun-events
## recomputation (the resolved JD alone shifts), taps and the
## settled release publish the new date's events at once.

const SkyMath := preload("res://scripts/astronomy/sky_math.gd")
const SunMoon := preload("res://scripts/astronomy/sun_moon.gd")
signal opened_changed(value: bool)

const HOLD_DELAY_MSEC := 380
const HOLD_REPEAT_MSEC := 180
const ENTRY_UNIT := 56.0
## Seasonal landmark days (month, day) along the year track.
const LANDMARK_DAYS := [[1, 15], [4, 15], [7, 15], [10, 15]]
const GRADIENT_STOPS := [
	[0.00, Color("a9cdea")], [0.10, Color("bcd9e8")], [0.24, Color("b7dba4")],
	[0.38, Color("9ec97f")], [0.52, Color("d9d98a")], [0.66, Color("f2c879")],
	[0.80, Color("e8a05c")], [0.92, Color("d98d6b")], [1.00, Color("a9cdea")],
]

var opened := false
var dark := false
var _vm: Node
var _size := Vector2(1280, 720)
var _scale := 1.0
var _entry_visible := false
var _entry_rect := Rect2()
var _card_rect := Rect2()
var _prev_rect := Rect2()
var _next_rect := Rect2()
var _today_rect := Rect2()
var _track_rect := Rect2()
var _pointer := -2
var _press_target := ""
var _press_point := Vector2.ZERO
var _press_msec := 0
var _hold_dir := 0
var _hold_next_msec := 0
var _hold_repeats := 0
var _scrubbing := false
var _scrub_start_offset := 0
var _moon_refresh_msec := 0


func _init(owner_vm: Node) -> void:
	_vm = owner_vm


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	hide()


## Read-only state for ViewMode.input_state_snapshot() and tests.
func snapshot() -> Dictionary:
	return {
		"opened": opened,
		"pointer": _pointer,
		"scrubbing": _scrubbing,
		"entry_visible": _entry_visible,
		"press_target": _press_target,
	}


func layout(viewport_size: Vector2, ui_scale: float) -> void:
	_size = viewport_size
	_scale = ui_scale
	var s := ui_scale
	var margin := 12.0 * s
	var left_limit := margin
	var right_limit := viewport_size.x - margin
	if _vm != null and _vm.has_method("_explorer_on") and _vm._explorer_on():
		var back: Rect2 = _vm._explorer._rects.get("back", Rect2())
		if back.size.x > 0.0:
			left_limit = maxf(left_limit, back.end.x + margin)
		var telescope: Rect2 = _vm._explorer._rects.get("telescope", Rect2())
		if telescope.size.x > 0.0:
			right_limit = minf(right_limit, telescope.position.x - margin)
	var available := right_limit - left_limit
	var width := minf(620.0 * s, available)
	if width < 220.0 * s:
		left_limit = margin
		right_limit = viewport_size.x - margin
		width = minf(620.0 * s, right_limit - left_limit)
	var height := 124.0 * s
	var x := (left_limit + right_limit - width) * 0.5
	var y := maxf(8.0 * s, viewport_size.y - height - 16.0 * s)
	_card_rect = Rect2(x, y, width, height)
	var pad := 12.0 * s
	var row_y := y + 30.0 * s
	var row_h := 68.0 * s
	_prev_rect = Rect2(x + pad, row_y, 56.0 * s, row_h)
	_today_rect = Rect2(x + width - pad - 56.0 * s, row_y, 56.0 * s, row_h)
	_next_rect = Rect2(_today_rect.position.x - 10.0 * s - 56.0 * s, row_y, 56.0 * s, row_h)
	_track_rect = Rect2(_prev_rect.end.x + 12.0 * s, row_y, _next_rect.position.x - 12.0 * s - (_prev_rect.end.x + 12.0 * s), row_h)
	_entry_rect = _compute_entry_rect()
	queue_redraw()


func entry_rect() -> Rect2:
	return _entry_rect


func card_rect() -> Rect2:
	return _card_rect


func prev_rect() -> Rect2:
	return _prev_rect


func next_rect() -> Rect2:
	return _next_rect


func today_rect() -> Rect2:
	return _today_rect


func track_rect() -> Rect2:
	return _track_rect


## Seasonal landmark hit rects in track order (winter, spring,
## summer, autumn of the displayed year).
func landmark_rects() -> Array:
	var out: Array = []
	var year := int(_displayed_date()[0])
	for day in LANDMARK_DAYS:
		var center := _track_point([year, int(day[0]), int(day[1])])
		var side := 40.0 * _scale
		out.append(Rect2(center - Vector2(side, side) * 0.5, Vector2(side, side)))
	return out


func entry_shown() -> bool:
	return _entry_visible


## Recomputed by ViewMode every frame: the entry shows in landscape,
## cab and Planetarium whenever the astronomical sky is on and no
## other popover owns the corners; the placement follows the entry
## star (or the Environment button in manual Day, or the telescope
## slot in the Planetarium). A classic sky (or a popover) closes an
## open bar instead of stranding it.
func refresh_entry() -> void:
	var world = _vm.world if _vm != null else null
	var show := false
	if _vm != null and world != null and _vm.active() and not _vm.preparing:
		var state = world.get("sky_state")
		var paused := bool(world.get("simulation_paused")) and not bool(_vm.get("allow_paused_navigation"))
		if state != null and state.is_astronomical() and not paused and not _other_popover_open():
			if _vm._explorer_on():
				show = not _vm._explorer._telescope_on()
			else:
				show = true
	if not show and opened:
		close()
	_entry_visible = show
	_entry_rect = _compute_entry_rect()
	visible = _entry_visible or opened
	var dark_now: bool = world._appearance.dark if world != null and world.get("_appearance") != null else dark
	if dark_now != dark:
		dark = dark_now
		queue_redraw()


func _other_popover_open() -> bool:
	if _vm == null:
		return false
	if _vm._env_open:
		return true
	if is_instance_valid(_vm._cab_picker) and _vm._cab_picker.opened:
		return true
	var world = _vm.world
	if world != null and world.get("_cinema"):
		return true
	if world != null and world.get("_toolbar") != null and world._toolbar.picker_open():
		return true
	return false


func _compute_entry_rect() -> Rect2:
	var s := _scale
	var unit := ENTRY_UNIT * s
	if _vm != null and _vm.has_method("_explorer_on") and _vm._explorer_on():
		var telescope: Rect2 = _vm._explorer._rects.get("telescope", Rect2())
		if telescope.size.x > 0.0:
			return Rect2(telescope.end.x - unit, telescope.end.y + 12.0 * s, unit, unit)
	if _vm != null and _vm._explorer != null and _vm._explorer.entry_shown():
		var star: Rect2 = _vm._explorer.entry_rect()
		if star.size.x > 0.0:
			return Rect2(star.end.x - unit, star.end.y + 12.0 * s, unit, unit)
	if _vm != null and _vm._env_button != null and _vm._env_button.visible:
		var env: Rect2 = _vm._env_button.get_global_rect()
		return Rect2(env.end.x - unit, env.end.y + 12.0 * s, unit, unit)
	return Rect2(maxf(0.0, _size.x - unit - 12.0 * s), 88.0 * s, unit, unit)


func hit_test(point: Vector2) -> bool:
	if _entry_visible and _entry_rect.has_point(point):
		return true
	return opened and (_card_rect.has_point(point) or _entry_rect.has_point(point))


func open() -> void:
	if opened or not _entry_visible:
		return
	# Opening the bar closes the rival popovers (ViewMode hides the
	# bottom row from the signal; the rows come back on close).
	if is_instance_valid(_vm._cab_picker):
		_vm._cab_picker.close()
	_vm._close_env_panel()
	opened = true
	visible = true
	opened_changed.emit(true)
	queue_redraw()


func close() -> void:
	cancel_pointer()
	if not opened:
		return
	opened = false
	opened_changed.emit(false)
	queue_redraw()


## Drops the tracked press (focus loss, modal, pause): a running
## scrub reverts to the date it started from, settled in full, so
## no preview state can strand.
func cancel_pointer() -> void:
	if _scrubbing:
		_scrubbing = false
		_world().call("set_sky_date_offset", _scrub_start_offset, false)
	_pointer = -2
	_press_target = ""
	_hold_dir = 0
	_hold_repeats = 0
	queue_redraw()


func _process(delta: float) -> void:
	var now := Time.get_ticks_msec()
	if _pointer != -2 and _hold_dir != 0 and now >= _hold_next_msec:
		var target := _shifted(_displayed_date(), _hold_dir)
		_world().call("set_sky_date_offset", _offset_for_date(target), true)
		_hold_repeats += 1
		_hold_next_msec = now + HOLD_REPEAT_MSEC
		queue_redraw()
	if (opened or _entry_visible) and now - _moon_refresh_msec >= 200:
		_moon_refresh_msec = now
		queue_redraw()


func _world() -> Node:
	return _vm.world if _vm != null else null


## --- Dates (all whole-day arithmetic on civil dates) ---

func _today_date() -> Array:
	var world := _world()
	if world != null and world.has_method("sky_local_today_date"):
		return world.call("sky_local_today_date")
	return _vm.world.sky_state.time.local_today_date()


func _displayed_date() -> Array:
	var world := _world()
	if world != null and world.has_method("sky_displayed_date"):
		return world.call("sky_displayed_date")
	return _vm.world.sky_state.time.clock_civil_date()


static func _noon_jd(date: Array) -> float:
	return SkyMath.julian_date(int(date[0]), int(date[1]), int(date[2]), 12, 0, 0.0, 0)


static func _shifted(date: Array, days: int) -> Array:
	var fields := SkyMath.calendar_from_julian_date(_noon_jd(date) + float(days))
	return [int(fields["year"]), int(fields["month"]), int(fields["day"])]


func _offset_for_date(date: Array) -> int:
	return roundi(_noon_jd(date) - _noon_jd(_today_date()))


func _caption() -> String:
	var date := _displayed_date()
	var text := "%d. %d. %d" % [int(date[2]), int(date[1]), int(date[0])]
	if date == _today_date():
		text += " · Dnes"
	return text


## Fraction along the displayed year (Jan 1 .. Dec 31) for a date
## of that year; clamped for foreign years.
static func _fraction_for_date(date: Array) -> float:
	var year := int(date[0])
	var span := _noon_jd([year, 12, 31]) - _noon_jd([year, 1, 1])
	if span <= 0.0:
		return 0.0
	return clampf((_noon_jd(date) - _noon_jd([year, 1, 1])) / span, 0.0, 1.0)


func _track_point(date: Array) -> Vector2:
	var fraction := _fraction_for_date(date)
	return Vector2(_track_rect.position.x + fraction * _track_rect.size.x, _track_rect.get_center().y)


func _date_at_track_x(x: float) -> Array:
	var year := int(_displayed_date()[0])
	var fraction := clampf((x - _track_rect.position.x) / maxf(1.0, _track_rect.size.x), 0.0, 1.0)
	var span_days := roundi(_noon_jd([year, 12, 31]) - _noon_jd([year, 1, 1]))
	return _shifted([year, 1, 1], roundi(fraction * float(span_days)))


## --- Input (routed manually by ViewMode, CabPicker discipline) ---

func handle(event: InputEvent) -> bool:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return false
	if not _entry_visible and not opened:
		if _pointer != -2:
			cancel_pointer()
		return false
	if event is InputEventKey:
		if opened and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
			close()
			return true
		return false
	var point := Vector2.ZERO
	var pointer := -2
	var pressed := false
	var canceled := false
	var is_button := false
	if event is InputEventScreenTouch:
		pointer = event.index
		point = event.position
		pressed = event.pressed
		canceled = event.canceled
		is_button = true
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		pointer = -1
		point = event.position
		pressed = event.pressed
		is_button = true
	elif event is InputEventScreenDrag:
		pointer = event.index
		point = event.position
	elif event is InputEventMouseMotion:
		pointer = -1
		point = event.position
	else:
		return false
	if is_button:
		if pressed:
			return _press(pointer, point, canceled)
		return _release(pointer, point, canceled)
	# Drag / motion: only the owning pointer scrubs or tracks.
	if _pointer != pointer:
		return _pointer != -2
	if _press_target == "track":
		_apply_scrub(point)
	elif _press_target in ["prev", "next"] and point.distance_to(_press_point) > 40.0 * _scale:
		_hold_dir = 0
	queue_redraw()
	return true


func _press(pointer: int, point: Vector2, canceled: bool) -> bool:
	if _pointer != -2:
		if pointer == _pointer:
			cancel_pointer()
			return true
		return true  # A second finger never hijacks the owning press.
	if canceled:
		return false
	var target := _target_at(point)
	if target.is_empty():
		if opened:
			if _rival_at(point):
				# A rival button (Environment, cab selector, game
				# toolbar) closes the bar AND keeps its own tap:
				# opening it must not lose the press to the card.
				close()
				return false
			close()
			return true
		return false
	_pointer = pointer
	_press_target = target
	_press_point = point
	_press_msec = Time.get_ticks_msec()
	_hold_repeats = 0
	if target == "track":
		_scrubbing = true
		_scrub_start_offset = _offset_for_date(_displayed_date())
		_apply_scrub(point)
	elif target == "prev":
		_hold_dir = -1
		_hold_next_msec = _press_msec + HOLD_DELAY_MSEC
	elif target == "next":
		_hold_dir = 1
		_hold_next_msec = _press_msec + HOLD_DELAY_MSEC
	queue_redraw()
	return true


func _release(pointer: int, point: Vector2, canceled: bool) -> bool:
	if _pointer != pointer:
		return false
	var target := _press_target
	var was_scrubbing := _scrubbing
	var repeats := _hold_repeats
	_pointer = -2
	_press_target = ""
	_hold_dir = 0
	_hold_repeats = 0
	_scrubbing = false
	if canceled:
		if was_scrubbing:
			_world().call("set_sky_date_offset", _scrub_start_offset, false)
		queue_redraw()
		return true
	if target == "entry":
		if _entry_rect.has_point(point):
			if opened:
				close()
			else:
				open()
	elif target == "prev" and _prev_rect.has_point(point):
		_step_day(-1, repeats)
	elif target == "next" and _next_rect.has_point(point):
		_step_day(1, repeats)
	elif target == "today" and _today_rect.has_point(point):
		_world().call("reset_sky_date_today")
	elif target.begins_with("landmark_"):
		var index := target.trim_prefix("landmark_").to_int()
		var rects := landmark_rects()
		if index >= 0 and index < rects.size() and (rects[index] as Rect2).has_point(point):
			var year := int(_displayed_date()[0])
			var day: Array = LANDMARK_DAYS[index]
			_world().call("set_sky_date_offset", _offset_for_date([year, int(day[0]), int(day[1])]), false)
	elif target == "track" and was_scrubbing:
		_world().call("set_sky_date_offset", _offset_for_date(_displayed_date()), false)
	queue_redraw()
	return true


func _step_day(direction: int, repeats: int) -> void:
	if repeats > 0:
		# The repeats already previewed every step deferred; the
		# release settles the final date in one full refresh.
		_world().call("set_sky_date_offset", _offset_for_date(_displayed_date()), false)
		return
	var target := _shifted(_displayed_date(), direction)
	_world().call("set_sky_date_offset", _offset_for_date(target), false)


func _apply_scrub(point: Vector2) -> void:
	var date := _date_at_track_x(point.x)
	if date != _displayed_date():
		_world().call("set_sky_date_offset", _offset_for_date(date), true)


func _rival_at(point: Vector2) -> bool:
	if _vm == null:
		return false
	if _vm._env_button != null and _vm._env_button.visible and _vm._env_button.get_global_rect().has_point(point):
		return true
	if is_instance_valid(_vm._cab_picker) and not _vm._cab_picker.opened and _vm._cab_picker.hit_test(point):
		return true
	var world := _world()
	if world != null and world.get("_toolbar") != null and world._toolbar.contains(point):
		return true
	return false


func _target_at(point: Vector2) -> String:
	if _entry_visible and _entry_rect.has_point(point):
		return "entry"
	if not opened:
		return ""
	var rects := landmark_rects()
	for i in rects.size():
		if (rects[i] as Rect2).has_point(point):
			return "landmark_%d" % i
	if _prev_rect.has_point(point):
		return "prev"
	if _next_rect.has_point(point):
		return "next"
	if _today_rect.has_point(point):
		return "today"
	if _track_rect.has_point(point):
		return "track"
	if _card_rect.has_point(point):
		return "card"
	return ""


## --- Painting ---

func _plate_colors() -> Array:
	if dark:
		return [Color("303d3d"), Color("57706a"), Color("dce5d2")]
	return [Color("f2e8ce"), Color("d8c9a3"), Color("4d6343")]


func _moon_at_current_jd() -> Dictionary:
	var world := _world()
	if world == null or world.get("sky_state") == null:
		return {}
	var state = world.sky_state
	var jd: float = state.resolve_jd_utc(world._season, world._season_auto, world._season_progress_for_sky())
	return SunMoon.moon_state(jd, state.latitude_deg, state.longitude_deg)


func _draw() -> void:
	if not _entry_visible and not opened:
		return
	if _entry_visible or opened:
		_draw_entry()
	if opened:
		_draw_card()


func _rounded(rect: Rect2, radius: float, fill: Color, border: Color, border_width := 1.5) -> void:
	var plate := StyleBoxFlat.new()
	plate.bg_color = fill
	plate.set_corner_radius_all(roundi(radius))
	plate.set_border_width_all(maxi(1, roundi(border_width * _scale)))
	plate.border_color = border
	draw_style_box(plate, rect)


## Live Moon phase disc: a soft dim disc (so New Moon still reads
## as a Moon) under the illuminated part bounded by the bright
## limb semicircle and the terminator ellipse.
static func draw_moon_phase(target: CanvasItem, center: Vector2, radius: float, phase: float, waxing: bool, bright: Color, dim: Color) -> void:
	target.draw_circle(center, radius, dim)
	target.draw_arc(center, radius, 0.0, TAU, 40, Color(bright, 0.55), maxf(1.0, radius * 0.06), true)
	var side := 1.0 if waxing else -1.0
	var terminator := cos(TAU * phase)
	var points := PackedVector2Array()
	var steps := 20
	for i in steps + 1:
		var y := -radius + 2.0 * radius * float(i) / float(steps)
		var half := sqrt(maxf(0.0, radius * radius - y * y))
		points.append(center + Vector2(side * half, y))
	for i in range(steps, -1, -1):
		var y := -radius + 2.0 * radius * float(i) / float(steps)
		var half := sqrt(maxf(0.0, radius * radius - y * y))
		points.append(center + Vector2(side * terminator * half, y))
	target.draw_colored_polygon(points, bright)


func _draw_entry() -> void:
	var rect := _entry_rect
	if rect.size.x <= 0.0:
		return
	var colors := _plate_colors()
	var fill: Color = colors[0]
	var border: Color = colors[1]
	var world := _world()
	var today_active: bool = world != null and world.has_method("is_sky_date_today") and bool(world.call("is_sky_date_today"))
	var shifted := false
	if world != null and world.get("sky_state") != null:
		var state = world.sky_state
		shifted = state.time_mode == "real_date_game_time" and state.time.date_offset_days != 0
	if opened:
		fill = fill.darkened(0.16)
	if _press_target == "entry" and _pointer != -2:
		fill = fill.darkened(0.12)
	if shifted and not opened:
		border = Color("e8a33d")
	_rounded(rect, 14.0 * _scale, fill, border, 2.0 if shifted else 1.5)
	var moon := _moon_at_current_jd()
	var phase := float(moon.get("phase", 0.0)) if not moon.is_empty() else 0.25
	var waxing := bool(moon.get("waxing", true)) if not moon.is_empty() else true
	var bright := Color("f7ecd0") if not dark else Color("efe6c8")
	var dim := Color(0.45, 0.50, 0.47, 0.85) if not dark else Color(0.35, 0.42, 0.42, 0.9)
	draw_moon_phase(self, rect.get_center(), rect.size.x * 0.30, phase, waxing, bright, dim)
	if today_active:
		draw_circle(rect.position + Vector2(rect.size.x - 9.0 * _scale, 9.0 * _scale), 4.0 * _scale, Color("e8a33d"))
	elif shifted:
		draw_arc(rect.get_center(), rect.size.x * 0.44, 0.0, TAU, 40, Color("e8a33d", 0.55), maxf(1.0, 2.0 * _scale), true)


func _draw_card() -> void:
	var s := _scale
	var colors := _plate_colors()
	var fill: Color = colors[0]
	var border: Color = colors[1]
	var ink: Color = colors[2]
	# Soft shadow plate, then the card itself.
	var shadow := StyleBoxFlat.new()
	shadow.bg_color = Color(0.05, 0.08, 0.07, 0.28)
	shadow.set_corner_radius_all(roundi(20.0 * s))
	var shadow_rect := _card_rect.grow(3.0 * s)
	shadow_rect.position += Vector2(0, 4.0 * s)
	draw_style_box(shadow, shadow_rect)
	_rounded(_card_rect, 20.0 * s, fill, border)
	# Caption strip: the full date stays readable, never required.
	var font := get_theme_default_font()
	var font_size := maxi(10, roundi(16.0 * s))
	var caption_rect := Rect2(_card_rect.position + Vector2(12.0 * s, 5.0 * s), Vector2(_card_rect.size.x - 24.0 * s, 22.0 * s))
	var caption := _caption()
	var width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size).x
	if width > caption_rect.size.x and width > 0.0:
		font_size = maxi(9, floori(font_size * caption_rect.size.x / width))
	draw_string(font, Vector2(caption_rect.position.x, caption_rect.get_center().y + font.get_ascent(font_size) * 0.5), caption, HORIZONTAL_ALIGNMENT_CENTER, caption_rect.size.x, font_size, ink)
	_draw_track(fill, border, ink)
	_draw_side_button(_prev_rect, "prev", ink, colors)
	_draw_side_button(_next_rect, "next", ink, colors)
	_draw_today_button(fill, border, ink)


func _gradient_at(fraction: float) -> Color:
	for i in GRADIENT_STOPS.size() - 1:
		var a: Array = GRADIENT_STOPS[i]
		var b: Array = GRADIENT_STOPS[i + 1]
		if fraction <= float(b[0]):
			var span := maxf(0.0001, float(b[0]) - float(a[0]))
			return (a[1] as Color).lerp(b[1] as Color, clampf((fraction - float(a[0])) / span, 0.0, 1.0))
	return GRADIENT_STOPS[GRADIENT_STOPS.size() - 1][1]


func _draw_track(fill: Color, border: Color, ink: Color) -> void:
	var s := _scale
	var center_y := _track_rect.get_center().y
	var x0 := _track_rect.position.x
	var x1 := _track_rect.end.x
	# Soft bed under the seasonal gradient.
	draw_line(Vector2(x0, center_y), Vector2(x1, center_y), Color(ink, 0.16), 17.0 * s, true)
	var segments := 48
	for i in segments:
		var f0 := float(i) / float(segments)
		var f1 := float(i + 1) / float(segments)
		draw_line(Vector2(lerpf(x0, x1, f0), center_y), Vector2(lerpf(x0, x1, f1), center_y), _gradient_at((f0 + f1) * 0.5), 13.0 * s, true)
	draw_circle(Vector2(x0, center_y), 6.5 * s, _gradient_at(0.0))
	draw_circle(Vector2(x1, center_y), 6.5 * s, _gradient_at(1.0))
	# Home tick: where Today sits in the displayed year.
	var today := _today_date()
	var displayed := _displayed_date()
	if int(today[0]) == int(displayed[0]):
		var home := _track_point(today)
		draw_line(home + Vector2(0, 10.0 * s), home + Vector2(0, 16.0 * s), Color("e8a33d"), 3.0 * s, true)
		draw_circle(home, 4.0 * s, Color("e8a33d"))
		draw_arc(home, 7.0 * s, 0.0, TAU, 24, Color("e8a33d"), maxf(1.0, 1.5 * s), true)
	# Seasonal landmarks with picture badges.
	var year := int(displayed[0])
	for i in LANDMARK_DAYS.size():
		var day: Array = LANDMARK_DAYS[i]
		_draw_landmark(i, _track_point([year, int(day[0]), int(day[1])]), fill, border)
	# The live Moon thumb rides the selected date.
	var thumb := _track_point(displayed)
	var radius := (27.0 if _scrubbing else 23.0) * s
	draw_circle(thumb + Vector2(0, 3.0 * s), radius, Color(0.05, 0.08, 0.07, 0.30))
	var moon := _moon_at_current_jd()
	var phase := float(moon.get("phase", 0.0)) if not moon.is_empty() else 0.25
	var waxing := bool(moon.get("waxing", true)) if not moon.is_empty() else true
	var bright := Color("f7ecd0") if not dark else Color("efe6c8")
	var dim := Color(0.45, 0.50, 0.47, 0.9) if not dark else Color(0.35, 0.42, 0.42, 0.95)
	draw_circle(thumb, radius + 2.0 * s, Color(ink, 0.20))
	draw_moon_phase(self, thumb, radius, phase, waxing, bright, dim)


func _draw_landmark(index: int, center: Vector2, fill: Color, border: Color) -> void:
	var s := _scale
	var radius := 13.0 * s
	draw_circle(center, radius, Color(fill, 0.92))
	draw_arc(center, radius, 0.0, TAU, 28, border, maxf(1.0, 1.5 * s), true)
	match index:
		0:
			# Winter snowflake: three crossed spokes.
			var ink := Color("5b84b8")
			for k in 3:
				var angle := deg_to_rad(60.0 * float(k) - 90.0)
				var dir := Vector2(cos(angle), sin(angle))
				draw_line(center - dir * radius * 0.72, center + dir * radius * 0.72, ink, maxf(1.0, 2.0 * s), true)
		1:
			# Spring blossom: five pink petals, yellow heart.
			for k in 5:
				var angle := TAU * float(k) / 5.0 - PI * 0.5
				draw_circle(center + Vector2(cos(angle), sin(angle)) * radius * 0.42, radius * 0.34, Color("f2a7bb"))
			draw_circle(center, radius * 0.22, Color("f2c14e"))
		2:
			# Summer sun: gold disc and rays.
			for k in 8:
				var angle := TAU * float(k) / 8.0
				var dir := Vector2(cos(angle), sin(angle))
				draw_line(center + dir * radius * 0.58, center + dir * radius * 0.88, Color("e8a33d"), maxf(1.0, 2.0 * s), true)
			draw_circle(center, radius * 0.42, Color("f2c14e"))
		3:
			# Autumn leaf: amber ellipse with a stem.
			var leaf := PackedVector2Array()
			for k in 13:
				var angle := TAU * float(k) / 12.0
				var point := Vector2(cos(angle) * radius * 0.72, sin(angle) * radius * 0.48).rotated(deg_to_rad(-35.0))
				leaf.append(center + point)
			draw_colored_polygon(leaf, Color("e08a3c"))
			draw_line(center + Vector2(-radius * 0.55, radius * 0.35), center + Vector2(radius * 0.62, -radius * 0.42), Color("9c5a24"), maxf(1.0, 1.6 * s), true)


func _button_plate(rect: Rect2, target: String, colors: Array) -> void:
	var fill: Color = colors[0]
	if _press_target == target and _pointer != -2:
		fill = fill.darkened(0.14)
	_rounded(rect.grow(-3.0 * _scale), 14.0 * _scale, fill, colors[1])


func _draw_side_button(rect: Rect2, target: String, ink: Color, colors: Array) -> void:
	_button_plate(rect, target, colors)
	var center := rect.get_center()
	var side := -1.0 if target == "prev" else 1.0
	var r := 11.0 * _scale
	var points := PackedVector2Array([
		center + Vector2(-side * r * 0.55, -r),
		center + Vector2(side * r * 0.75, 0),
		center + Vector2(-side * r * 0.55, r),
	])
	draw_polyline(points, ink, maxf(2.0, 4.5 * _scale), true)


func _draw_today_button(fill: Color, border: Color, ink: Color) -> void:
	var s := _scale
	var rect := _today_rect
	var world := _world()
	var active_today: bool = world != null and world.has_method("is_sky_date_today") and bool(world.call("is_sky_date_today"))
	var plate_fill := Color("f2c879") if active_today else fill
	if _press_target == "today" and _pointer != -2:
		plate_fill = plate_fill.darkened(0.12)
	_rounded(rect.grow(-3.0 * s), 14.0 * s, plate_fill, border)
	# Calendar card: body, header strip, two rings and a bright star.
	var card := Rect2(rect.get_center() - Vector2(13.0, 12.0) * s, Vector2(26.0, 24.0) * s)
	var card_ink := Color("6b4a1f") if active_today else ink
	var body := StyleBoxFlat.new()
	body.bg_color = Color(1, 1, 1, 0.28) if not active_today else Color(1, 1, 1, 0.35)
	body.set_corner_radius_all(roundi(3.0 * s))
	body.set_border_width_all(maxi(1, roundi(2.0 * s)))
	body.border_color = card_ink
	draw_style_box(body, card)
	draw_line(card.position + Vector2(0, 6.5 * s), card.position + Vector2(card.size.x, 6.5 * s), card_ink, maxf(1.0, 2.0 * s), true)
	for ring_x in [0.30, 0.70]:
		var ring := Vector2(card.position.x + card.size.x * ring_x, card.position.y - 1.0 * s)
		draw_circle(ring, 2.2 * s, card_ink)
	var star_center := card.get_center() + Vector2(0, 4.0 * s)
	var outer := 6.0 * s
	var star := PackedVector2Array()
	for k in 8:
		var angle := -PI * 0.5 + TAU * float(k) / 8.0
		var r := outer if k % 2 == 0 else outer * 0.42
		star.append(star_center + Vector2(cos(angle), sin(angle)) * r)
	draw_colored_polygon(star, Color("e8a33d") if not active_today else Color("b5721e"))


