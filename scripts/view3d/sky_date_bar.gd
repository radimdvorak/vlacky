extends Control
## Child-friendly Planetarium Sky Date control: a circular calendar
## entry button (64 logical px, under the telescope slot, its live
## Moon disc inside)
## opening a bottom-centre card with previous/next day buttons, a
## whole-year scrubber (seasonal gradient track, four seasonal
## landmarks, a glowing Today tick and a live Moon-phase thumb) and
## a picture-only Today button. Lives ONLY inside the Planetarium
## (Sky Explorer) — the landscape/cab right column stays clean, and
## a date shifted here stays active after leaving the observation
## mode. Hidden in the classic sky. All interaction is
## routed manually by ViewMode (mouse-ignore Control, emulated
## device events ignored, single-pointer ownership), exactly like
## the cab picker and the explorer overlay. Date moves go through
## Main.set_sky_date_offset: scrub drags defer the Sun-events
## recomputation (the resolved JD alone shifts), taps and the
## settled release publish the new date's events at once.

const SkyMath := preload("res://scripts/astronomy/sky_math.gd")
const SunMoon := preload("res://scripts/astronomy/sun_moon.gd")
const CelestialCatalog := preload("res://scripts/astronomy/celestial_catalog.gd")
signal opened_changed(value: bool)

const HOLD_DELAY_MSEC := 380
const HOLD_REPEAT_MSEC := 180
const ENTRY_UNIT := 64.0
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
var _landmark_y := 0.0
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
## One unified preview state for scrubbing AND arrow hold-repeat:
## set by the first deferred Main call of a gesture, honored on
## every release (commit) and cancel (revert) path.
var _previewing := false
## Cached Moon state: recomputed only when the resolved JD moved
## at least 300 s; both entry and thumb draw from this one cache,
## and redraws happen only when the visual signature changes.
var _cached_moon: Dictionary = {}
var _cached_moon_jd := 0.0
var _cached_moon_valid := false
var _moon_refreshed_last := false
var _last_flags: Array = []
var _last_signature := ""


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
	var back_rect := Rect2()
	# The explorer's rects are laid out on every resize (active or
	# not), so the card geometry is already correct for the next
	# Planetarium entry - reading them only while observing left a
	# stale bottom-anchored card after a resize in 3D.
	if _vm != null and _vm._explorer != null:
		back_rect = _vm._explorer._rects.get("back", Rect2())
		if back_rect.size.x > 0.0:
			left_limit = maxf(left_limit, back_rect.end.x + margin)
		var telescope: Rect2 = _vm._explorer._rects.get("telescope", Rect2())
		if telescope.size.x > 0.0:
			right_limit = minf(right_limit, telescope.position.x - margin)
	var available := right_limit - left_limit
	var width := minf(660.0 * s, available)
	if width < 220.0 * s:
		# Narrow portrait fallback to full width - the card then
		# lifts above the bottom-left Back thumb below.
		left_limit = margin
		right_limit = viewport_size.x - margin
		width = minf(660.0 * s, right_limit - left_limit)
	var height := 138.0 * s
	var x := (left_limit + right_limit - width) * 0.5
	var y := maxf(8.0 * s, viewport_size.y - height - 16.0 * s)
	# Whatever path widened the card, it must never sit on the
	# bottom-left thumb zone: lift it clear above Back + Atlas.
	if back_rect.size.x > 0.0:
		var atlas_rect: Rect2 = _vm._explorer._rects.get("atlas", Rect2()) if _vm._explorer != null else Rect2()
		var zone_top := back_rect.position.y if atlas_rect.size.x <= 0.0 else minf(back_rect.position.y, atlas_rect.position.y)
		var zone := Rect2(back_rect.position.x, zone_top, back_rect.size.x, back_rect.end.y - zone_top)
		if Rect2(x, y, width, height).intersects(zone.grow(6.0 * s)):
			y = maxf(8.0 * s, zone_top - height - 12.0 * s)
	_card_rect = Rect2(x, y, width, height)
	_landmark_y = y + 50.0 * s
	var pad := 12.0 * s
	# Side buttons span the landmark + track zone (y+38 .. y+114);
	# the track's own hit band is centred on the track line (y+96),
	# well clear of the landmark medallions above it (y+50).
	var row_y := y + 38.0 * s
	var row_h := 76.0 * s
	_prev_rect = Rect2(x + pad, row_y, 56.0 * s, row_h)
	_today_rect = Rect2(x + width - pad - 56.0 * s, row_y, 56.0 * s, row_h)
	_next_rect = Rect2(_today_rect.position.x - 10.0 * s - 56.0 * s, row_y, 56.0 * s, row_h)
	var track_y := y + 96.0 * s
	_track_rect = Rect2(_prev_rect.end.x + 12.0 * s, track_y - 22.0 * s, _next_rect.position.x - 12.0 * s - (_prev_rect.end.x + 12.0 * s), 44.0 * s)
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
## summer, autumn of the displayed year): medallions above the
## track line, hit targets at least 42 logical px.
func landmark_rects() -> Array:
	var out: Array = []
	var year := int(_displayed_date()[0])
	for day in LANDMARK_DAYS:
		var center := _landmark_point([year, int(day[0]), int(day[1])])
		var side := 42.0 * _scale
		out.append(Rect2(center - Vector2(side, side) * 0.5, Vector2(side, side)))
	return out


## Horizontal inset keeping the Moon thumb clear of the side
## buttons at the year ends (Jan 1 / Dec 31).
func _track_inset() -> float:
	return 24.0 * _scale


func _track_inner_left() -> float:
	return _track_rect.position.x + _track_inset()


func _track_inner_right() -> float:
	return _track_rect.end.x - _track_inset()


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
			# Planetarium only: the landscape/cab right column stays
			# clean (Environment button + entry star); the date bar
			# lives under the telescope slot inside the observation
			# mode, where browsing Moon phases belongs.
			if _vm._explorer_on() and not _vm._explorer.approaching:
				show = not _vm._explorer._telescope_on()
	var prev_visible := _entry_visible
	var prev_rect := _entry_rect
	_entry_rect = _compute_entry_rect()
	# While the Atlas shelf is open and its card reaches the entry
	# rect (narrow portrait), do not draw or hit-test the entry
	# button peeking out behind the shelf - the shelf owns those
	# taps (its Telescope button sits there). The entry returns
	# cleanly as soon as the shelf closes or stops overlapping.
	if show and _vm._atlas_open() and is_instance_valid(_vm._atlas_panel):
		var atlas_card: Rect2 = _vm._atlas_panel.card_rect()
		if atlas_card.size.x > 0.0 and atlas_card.intersects(_entry_rect):
			show = false
	if not show and opened:
		close()
	_entry_visible = show
	visible = _entry_visible or opened
	# The entry moves without any input when the Planetarium star
	# appears/hides (Night <-> manual Day): redraw at once so the
	# Moon button never lingers at the stale rect.
	if show != prev_visible or _entry_rect != prev_rect:
		queue_redraw()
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
	# Planetarium only: right under the telescope slot, at the
	# slot's own (possibly shrunk) size so the column never
	# overlaps. Outside the observation mode the entry has no
	# rect at all (never drawn, never tappable) — the
	# landscape/cab column stays clean.
	if _vm != null and _vm.has_method("_explorer_on") and _vm._explorer_on() and _vm._explorer != null:
		var telescope: Rect2 = _vm._explorer._rects.get("telescope", Rect2())
		if telescope.size.x > 0.0:
			var unit := telescope.size.x
			var gap := unit * 0.1875
			return Rect2(telescope.end.x - unit, telescope.end.y + gap, unit, unit)
	return Rect2()


func hit_test(point: Vector2) -> bool:
	if _entry_visible and _entry_rect.has_point(point):
		return true
	return opened and (_card_rect.has_point(point) or _entry_rect.has_point(point))


func open() -> void:
	if opened or not _entry_visible:
		return
	# Opening the bar closes the rival popovers (ViewMode takes full
	# gesture ownership from the opened signal).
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
## preview (scrub or hold-repeat) reverts through Main's cancel —
## the authoritative mode/offset and the disk were never touched
## by the preview, so this restores them exactly and strands
## nothing.
func cancel_pointer() -> void:
	if _previewing or _scrubbing:
		_cancel_preview()
	_scrubbing = false
	_previewing = false
	_pointer = -2
	_press_target = ""
	_hold_dir = 0
	_hold_repeats = 0
	queue_redraw()


func _cancel_preview() -> void:
	var world := _world()
	if world != null and world.has_method("cancel_sky_date_scrub"):
		world.call("cancel_sky_date_scrub")


## Main ended the preview underneath us (external clock mutation
## or our own commit): drop the armed gesture without touching
## Main again — the stale finger's release becomes foreign.
func invalidate_preview() -> void:
	_previewing = false
	_scrubbing = false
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
		_previewing = true
		_hold_repeats += 1
		_hold_next_msec = now + HOLD_REPEAT_MSEC
	if not (opened or _entry_visible):
		return
	# Idle redraws only on a real visual change: cheap state flags
	# every frame, the full date/phase signature when the cached
	# Moon refreshed (JD moved >= 300 s). Input handlers queue
	# their own redraws on interaction.
	var moon := _current_moon()
	var flags := _bar_flags()
	var dirty := flags != _last_flags
	var signature := ""
	if dirty or _moon_refreshed_last:
		signature = _full_signature(moon, flags)
		if signature != _last_signature:
			dirty = true
	if dirty:
		_last_flags = flags
		_last_signature = signature if not signature.is_empty() else _full_signature(moon, flags)
		queue_redraw()


func _bar_flags() -> Array:
	var world := _world()
	var today_active := false
	var shifted := false
	if world != null and world.get("sky_state") != null:
		var state = world.sky_state
		today_active = world.has_method("is_sky_date_today") and bool(world.call("is_sky_date_today"))
		shifted = state.time_mode == "real_date_game_time" and state.time.date_offset_days != 0
	return [opened, dark, _in_planetarium(), _press_target if _pointer != -2 else "", today_active, shifted]


func _full_signature(moon: Dictionary, flags: Array) -> String:
	var date := _displayed_date()
	return "%s|%d-%02d-%02d|%d|%d" % [str(flags), int(date[0]), int(date[1]), int(date[2]), roundi(float(moon.get("phase", 0.0)) * 200.0), 1 if bool(moon.get("waxing", true)) else 0]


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
	var text := CelestialCatalog.date_text(int(date[2]), int(date[1]), int(date[0]))
	if date == _today_date():
		text += tr(" · Dnes")
	return text


## Re-reads the caption in the current locale (ViewMode calls this on
## a live language switch; the bar redraws its card at once).
func refresh_texts() -> void:
	queue_redraw()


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
	var left := _track_inner_left()
	return Vector2(left + fraction * (_track_inner_right() - left), _track_rect.get_center().y)


## A landmark medallion centre: same calendar X as the track point,
## on the landmark row above the track line.
func _landmark_point(date: Array) -> Vector2:
	var point := _track_point(date)
	point.y = _landmark_y
	return point


func _date_at_track_x(x: float) -> Array:
	var year := int(_displayed_date()[0])
	var left := _track_inner_left()
	var fraction := clampf((x - left) / maxf(1.0, _track_inner_right() - left), 0.0, 1.0)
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
	if event is InputEventKey: return false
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
	var was_previewing := _previewing
	_pointer = -2
	_press_target = ""
	_hold_dir = 0
	_hold_repeats = 0
	_scrubbing = false
	_previewing = false
	if canceled:
		# Any cancel (touch canceled, and focus/close go through
		# cancel_pointer) reverts the whole preview — scrub or
		# hold-repeat — with zero disk writes.
		if was_previewing or was_scrubbing:
			_cancel_preview()
		queue_redraw()
		return true
	if was_previewing and _world().has_method("is_sky_date_preview_active") and bool(_world().call("is_sky_date_preview_active")):
		# Any normal release commits the previewed date, wherever
		# the finger lands (inside or outside the original
		# button/track): the preview can never strand. Guarded on
		# Main still holding the preview — an external clock
		# mutation may have ended (and invalidated) it already.
		_world().call("set_sky_date_offset", _offset_for_date(_displayed_date()), false)
		queue_redraw()
		return true
	if target == "entry":
		if _entry_rect.has_point(point):
			if opened:
				close()
			else:
				open()
	elif target == "prev" and _prev_rect.has_point(point):
		_step_day(-1)
	elif target == "next" and _next_rect.has_point(point):
		_step_day(1)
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


## A discrete tap step (no hold repeats happened — those commit
## through the unified preview path in `_release` instead).
func _step_day(direction: int) -> void:
	var target := _shifted(_displayed_date(), direction)
	_world().call("set_sky_date_offset", _offset_for_date(target), false)


func _apply_scrub(point: Vector2) -> void:
	var date := _date_at_track_x(point.x)
	if date != _displayed_date():
		_world().call("set_sky_date_offset", _offset_for_date(date), true)
		_previewing = true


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
	# Inside the Planetarium the card always wears the translucent
	# night glass (golden border, cream ink) so it harmonizes with
	# the starry sky in either UI theme; the themed plates remain
	# for any non-Planetarium use.
	if _in_planetarium():
		return [Color(0.07, 0.11, 0.18, 0.88), Color("f0be5b", 0.45), Color("f2e8ce")]
	if dark:
		return [Color("303d3d"), Color("57706a"), Color("dce5d2")]
	return [Color("f2e8ce"), Color("d8c9a3"), Color("4d6343")]


## The Moon state at the current JD, computed at most once per
## 300 s of JD movement and shared by the entry button and the
## thumb (never two `moon_state` computations in one draw frame).
func _current_moon() -> Dictionary:
	_moon_refreshed_last = false
	var world := _world()
	if world == null or world.get("sky_state") == null:
		return _cached_moon
	var state = world.sky_state
	var jd: float = state.resolve_jd_utc(world._season, world._season_auto, world._season_progress_for_sky())
	if _cached_moon_valid and absf(jd - _cached_moon_jd) * 86400.0 < 300.0:
		return _cached_moon
	_cached_moon = SunMoon.moon_state(jd, state.latitude_deg, state.longitude_deg)
	_cached_moon_jd = jd
	_cached_moon_valid = true
	_moon_refreshed_last = true
	return _cached_moon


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


## Painted lunar maria: soft organic spots (offset in unit-disc
## coordinates, radius fraction), all well inside radius * 0.65 so
## they sit gently on both the earthshine and the lit side.
static func _maria_spots() -> Array:
	return [
		[Vector2(-0.30, -0.20), 0.20], [Vector2(0.26, -0.32), 0.15],
		[Vector2(0.04, 0.26), 0.17], [Vector2(-0.40, 0.28), 0.12],
	]


## Is this unit-disc point on the illuminated side at this phase?
## The terminator ellipse bounds the lit part: lit wherever the
## (mirrored for waning) x clears cos(2π·phase)·sqrt(1−y²).
static func _moon_lit(point: Vector2, phase: float, waxing: bool) -> bool:
	var side := 1.0 if waxing else -1.0
	var half := sqrt(maxf(0.0, 1.0 - point.y * point.y))
	return side * point.x >= cos(TAU * phase) * half


## Illuminated lunar crescent/gibbous polygon for the given phase.
## Returns an empty array when the lit sliver is sub-pixel (around New
## Moon) or the radius is non-positive, and omits duplicate pole
## vertices so `draw_colored_polygon` never fails triangulation.
static func _moon_lit_polygon(center: Vector2, radius: float, phase: float, waxing: bool) -> PackedVector2Array:
	var points := PackedVector2Array()
	if not (radius > 0.0):
		return points
	var terminator := cos(TAU * phase)
	if not (radius * (1.0 - terminator) >= 0.25):
		return points
	var side := 1.0 if waxing else -1.0
	var steps := 20
	for i in steps + 1:
		var y := -radius + 2.0 * radius * float(i) / float(steps)
		var half := sqrt(maxf(0.0, radius * radius - y * y))
		points.append(center + Vector2(side * half, y))
	for i in range(steps - 1, 0, -1):
		var y := -radius + 2.0 * radius * float(i) / float(steps)
		var half := sqrt(maxf(0.0, radius * radius - y * y))
		points.append(center + Vector2(side * terminator * half, y))
	return points


## Live Moon phase disc: a soft dim disc with painted maria (so
## even New Moon unmistakably reads as a storybook Moon) under the
## illuminated part bounded by the bright limb semicircle and the
## terminator ellipse, closed by a thin luminous rim. `rim` stays
## empty only for callers that accept the automatic silver rim;
## light-mode callers pass a crisp dark-sage rim so the cream Moon
## pops off the cream card.
static func draw_moon_phase(target: CanvasItem, center: Vector2, radius: float, phase: float, waxing: bool, bright: Color, dim: Color, rim := Color(0, 0, 0, 0)) -> void:
	if not (radius > 0.0):
		return
	target.draw_circle(center, radius, dim)
	var dark_maria := dim.darkened(0.28)
	dark_maria.a = dim.a * 0.55
	for spot in _maria_spots():
		target.draw_circle(center + (spot[0] as Vector2) * radius, float(spot[1]) * radius, dark_maria)
	target.draw_arc(center, radius, 0.0, TAU, 40, Color(bright, 0.55), maxf(1.0, radius * 0.06), true)
	var lit_poly := _moon_lit_polygon(center, radius, phase, waxing)
	if lit_poly.size() >= 3:
		target.draw_colored_polygon(lit_poly, bright)
	var lit_maria := bright.darkened(0.20)
	lit_maria.a = bright.a * 0.55
	for spot in _maria_spots():
		var offset: Vector2 = spot[0]
		if _moon_lit(offset, phase, waxing):
			target.draw_circle(center + offset * radius, float(spot[1]) * radius, lit_maria)
	var rim_color := rim if rim.a > 0.0 else Color(bright, 0.80)
	target.draw_arc(center, radius, 0.0, TAU, 40, rim_color, maxf(1.2, radius * 0.07), true)


## Sky Date entry artwork (Variant B): calendar frame with header
## bar and two binder rings, the live Moon phase disc inside;
## golden today dot, or an amber header while the date is shifted.
## Lives here (not in Icons) because the disc is this file's own
## `draw_moon_phase` painter.
static func draw_sky_date_icon(canvas: CanvasItem, c: Vector2, r: float, phase: float, waxing: bool, is_today: bool) -> void:
	var ink := Color("f2e8ce")
	var gold := Color("f0be5b")
	var w := maxf(1.5, r * 0.10)
	var card := Rect2(c - Vector2(r * 0.72, r * 0.62), Vector2(r * 1.44, r * 1.32))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.14, 0.21, 0.33, 0.92)
	sb.border_color = ink
	sb.set_border_width_all(maxi(1, roundi(w)))
	sb.set_corner_radius_all(roundi(r * 0.24))
	canvas.draw_style_box(sb, card)
	canvas.draw_rect(Rect2(card.position + Vector2(w, w), Vector2(card.size.x - w * 2.0, r * 0.28)), Color(gold if not is_today else ink, 0.32))
	canvas.draw_line(card.position + Vector2(0, r * 0.34), Vector2(card.end.x, card.position.y + r * 0.34), ink, w * 0.85, true)
	for rx_f in [0.30, 0.70]:
		var rp := Vector2(card.position.x + card.size.x * rx_f, card.position.y)
		canvas.draw_line(rp + Vector2(0, -r * 0.16), rp + Vector2(0, r * 0.12), ink, w * 1.2, true)
	var mc := Vector2(c.x, card.position.y + r * 0.84)
	draw_moon_phase(canvas, mc, r * 0.38, phase, waxing, Color("f5eccb"), Color(0.32, 0.40, 0.50, 0.95), Color("f5eccb", 0.75))
	if is_today:
		canvas.draw_circle(card.position + Vector2(card.size.x - r * 0.16, r * 0.18), r * 0.10, gold)


## Night plate of a Planetarium thumb button (same palette as
## Icons.draw_night_circle, kept local to avoid a preload cycle):
## dark translucent circle, cream rim idle, golden rim active.
static func draw_night_plate(canvas: CanvasItem, rect: Rect2, active: bool, ui_scale := 1.0) -> void:
	var s := ui_scale
	var c := rect.get_center()
	var r := minf(rect.size.x, rect.size.y) * 0.5
	canvas.draw_circle(c + Vector2(0, 2.5 * s), r, Color(0.02, 0.04, 0.08, 0.45))
	canvas.draw_circle(c, r, Color(0.14, 0.21, 0.30, 0.90) if active else Color(0.08, 0.12, 0.19, 0.84))
	var rim_col := Color("f0be5b", 0.95) if active else Color(0.95, 0.91, 0.80, 0.42)
	var rim_w := maxf(2.2, 2.8 * s) if active else maxf(1.5, 2.0 * s)
	canvas.draw_arc(c, r - rim_w * 0.4, 0.0, TAU, 48, rim_col, rim_w, true)


func _in_planetarium() -> bool:
	return _vm != null and _vm.has_method("_explorer_on") and _vm._explorer_on()


## Moon paint for the current UI theme: [bright, dim, rim]. Light
## mode gets the darker slate earthshine and a crisp dark-sage rim
## so the cream Moon pops off the cream card (#f2e8ce).
func _moon_colors() -> Array:
	if dark or _in_planetarium():
		return [Color("efe6c8"), Color(0.40, 0.48, 0.52, 0.95), Color("efe6c8", 0.75)]
	return [Color("f7ecd0"), Color(0.34, 0.41, 0.45, 0.92), Color("4d6343", 0.50)]


## The entry button: a circle matching the Planetarium slots there
## (dark translucent fill, cream rim; warm gold rim and a fill lift
## when open), and a rounded square in landscape/cab — matching the
## Environment button and toolbar — with an unmistakable selected
## state while the card is open.
func _draw_entry() -> void:
	var rect := _entry_rect
	if rect.size.x <= 0.0:
		return
	var world := _world()
	var today_active: bool = world != null and world.has_method("is_sky_date_today") and bool(world.call("is_sky_date_today"))
	var shifted := false
	if world != null and world.get("sky_state") != null:
		var state = world.sky_state
		shifted = state.time_mode == "real_date_game_time" and state.time.date_offset_days != 0
	var center := rect.get_center()
	var moon := _current_moon()
	var phase := float(moon.get("phase", 0.0)) if not moon.is_empty() else 0.25
	var waxing := bool(moon.get("waxing", true)) if not moon.is_empty() else true
	var moon_colors := _moon_colors()
	var bright: Color = moon_colors[0]
	var dim: Color = moon_colors[1]
	var rim: Color = moon_colors[2]
	var pressed := _press_target == "entry" and _pointer != -2
	if _in_planetarium():
		# Variant B: night plate + calendar icon (live Moon disc
		# inside, golden today dot; amber header while shifted).
		# A press darkens the plate through the icon's own card.
		draw_night_plate(self, rect, opened or shifted, _scale)
		draw_sky_date_icon(self, center, rect.size.x * 0.34, phase, waxing, today_active)
		if pressed:
			draw_circle(center, rect.size.x * 0.5, Color(0, 0, 0, 0.12))
		return
	var colors := _plate_colors()
	var fill: Color = colors[0]
	var border: Color = colors[1]
	if opened:
		fill = Color("4b6157") if dark else Color("e4d4aa")
		border = Color("b8d9a3") if dark else Color("5f7d52")
	elif shifted:
		border = Color("e8a33d")
	if pressed:
		fill = fill.darkened(0.12)
	_rounded(rect, 14.0 * _scale, fill, border, 2.5 if opened else (2.0 if shifted else 1.5))
	draw_moon_phase(self, center, rect.size.x * 0.30, phase, waxing, bright, dim, rim)
	if today_active:
		draw_circle(rect.position + Vector2(rect.size.x - 9.0 * _scale, 9.0 * _scale), 4.0 * _scale, Color("e8a33d"))
	elif shifted:
		draw_arc(center, rect.size.x * 0.44, 0.0, TAU, 40, Color("e8a33d", 0.55), maxf(1.0, 2.0 * _scale), true)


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


## Which seasonal landmark's season contains the displayed date
## (nearest landmark on the circular year, winter wrapping).
func _active_season_index(displayed: Array) -> int:
	var fraction := _fraction_for_date(displayed)
	var year := int(displayed[0])
	var best := 0
	var best_gap := 2.0
	for i in LANDMARK_DAYS.size():
		var day: Array = LANDMARK_DAYS[i]
		var landmark := _fraction_for_date([year, int(day[0]), int(day[1])])
		# Circular distance on the year ring (Dec neighbours Jan).
		var gap := minf(absf(fraction - landmark), 1.0 - absf(fraction - landmark))
		if gap < best_gap:
			best_gap = gap
			best = i
	return best


func _draw_track(fill: Color, border: Color, ink: Color) -> void:
	var s := _scale
	var center_y := _track_rect.get_center().y
	var x0 := _track_inner_left()
	var x1 := _track_inner_right()
	# Soft bed under the seasonal gradient.
	draw_line(Vector2(x0, center_y), Vector2(x1, center_y), Color(ink, 0.16), 16.0 * s, true)
	var segments := 48
	for i in segments:
		var f0 := float(i) / float(segments)
		var f1 := float(i + 1) / float(segments)
		draw_line(Vector2(lerpf(x0, x1, f0), center_y), Vector2(lerpf(x0, x1, f1), center_y), _gradient_at((f0 + f1) * 0.5), 12.0 * s, true)
	draw_circle(Vector2(x0, center_y), 6.0 * s, _gradient_at(0.0))
	draw_circle(Vector2(x1, center_y), 6.0 * s, _gradient_at(1.0))
	var today := _today_date()
	var displayed := _displayed_date()
	# Home marker: a golden diamond centred ON the track where
	# Today sits in the displayed year.
	if int(today[0]) == int(displayed[0]):
		var home := _track_point(today)
		var diamond := PackedVector2Array([
			home + Vector2(0, -6.0 * s), home + Vector2(5.0 * s, 0),
			home + Vector2(0, 6.0 * s), home + Vector2(-5.0 * s, 0),
		])
		draw_colored_polygon(diamond, Color("e8a33d"))
		draw_circle(home, 1.8 * s, Color("fff3d0"))
	# Seasonal landmark medallions ABOVE the track (the Moon thumb
	# rides the track line far below them), each with a delicate
	# tick down toward the track; the displayed date's season wears
	# a soft warm ring.
	var year := int(displayed[0])
	var active_season := _active_season_index(displayed)
	for i in LANDMARK_DAYS.size():
		var day: Array = LANDMARK_DAYS[i]
		var medallion := _landmark_point([year, int(day[0]), int(day[1])])
		draw_line(Vector2(medallion.x, medallion.y + 15.0 * s), Vector2(medallion.x, center_y - 8.0 * s), Color(ink, 0.35), maxf(1.0, 1.5 * s), true)
		if i == active_season:
			draw_circle(medallion, 20.0 * s, Color("e8a33d", 0.16))
			draw_arc(medallion, 18.0 * s, 0.0, TAU, 36, Color("e8a33d", 0.85), maxf(1.5, 2.5 * s), true)
		_draw_landmark(i, medallion, fill, border)
	# The live Moon thumb rides the selected date along the track.
	var thumb := _track_point(displayed)
	var radius := (26.0 if _scrubbing else 22.0) * s
	draw_circle(thumb + Vector2(0, 3.0 * s), radius, Color(0.05, 0.08, 0.07, 0.30))
	var moon := _current_moon()
	var phase := float(moon.get("phase", 0.0)) if not moon.is_empty() else 0.25
	var waxing := bool(moon.get("waxing", true)) if not moon.is_empty() else true
	var moon_colors := _moon_colors()
	var bright: Color = moon_colors[0]
	var dim: Color = moon_colors[1]
	var rim: Color = moon_colors[2]
	if dark or _in_planetarium():
		draw_circle(thumb, radius + 2.0 * s, Color(ink, 0.20))
	else:
		draw_circle(thumb, radius + 2.0 * s, Color("4d6343", 0.45))
	draw_moon_phase(self, thumb, radius, phase, waxing, bright, dim, rim)


func _draw_landmark(index: int, center: Vector2, fill: Color, border: Color) -> void:
	var s := _scale
	var radius := 14.5 * s
	draw_circle(center, radius, Color(fill, 0.92))
	draw_arc(center, radius, 0.0, TAU, 28, border, maxf(1.0, 1.5 * s), true)
	match index:
		0:
			# Winter snowflake: six arms with V-crystal twigs near
			# the tips, a proper delicate crystal rather than an
			# asterisk.
			var ink := Color("5b84b8")
			for k in 6:
				var angle := deg_to_rad(60.0 * float(k) - 90.0)
				var dir := Vector2(cos(angle), sin(angle))
				var perp := dir.orthogonal()
				var tip := center + dir * radius * 0.76
				if k < 3:
					draw_line(center - dir * radius * 0.76, tip, ink, maxf(1.0, 2.0 * s), true)
				var root := center + dir * radius * 0.48
				draw_line(root, tip + perp * radius * 0.20, ink, maxf(1.0, 1.6 * s), true)
				draw_line(root, tip - perp * radius * 0.20, ink, maxf(1.0, 1.6 * s), true)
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
			# Autumn maple leaf: a pointed five-lobed polygon in
			# russet orange with a short stem and crisp centre vein
			# — immediately a leaf, never a coffee bean.
			var unit := [
				Vector2(0.00, -1.00), Vector2(0.18, -0.62), Vector2(0.42, -0.78),
				Vector2(0.38, -0.42), Vector2(0.72, -0.38), Vector2(0.50, -0.10),
				Vector2(0.78, 0.28), Vector2(0.40, 0.30), Vector2(0.34, 0.72),
				Vector2(0.10, 0.42), Vector2(0.05, 0.85), Vector2(-0.05, 0.85),
				Vector2(-0.10, 0.42), Vector2(-0.34, 0.72), Vector2(-0.40, 0.30),
				Vector2(-0.78, 0.28), Vector2(-0.50, -0.10), Vector2(-0.72, -0.38),
				Vector2(-0.38, -0.42), Vector2(-0.42, -0.78), Vector2(-0.18, -0.62),
			]
			var leaf := PackedVector2Array()
			for point in unit:
				leaf.append(center + (point as Vector2) * radius * 0.80)
			draw_colored_polygon(leaf, Color("e07a32"))
			var vein := Color("8f4518")
			draw_line(center + Vector2(0, -radius * 0.82), center + Vector2(0, radius * 0.80), vein, maxf(1.0, 1.8 * s), true)
			draw_line(center + Vector2(0, radius * 0.10), center + Vector2(-radius * 0.44, -radius * 0.18), vein, maxf(1.0, 1.3 * s), true)
			draw_line(center + Vector2(0, radius * 0.10), center + Vector2(radius * 0.44, -radius * 0.18), vein, maxf(1.0, 1.3 * s), true)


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
