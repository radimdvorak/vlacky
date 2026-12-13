extends CanvasLayer
## Pokročilý panel „Obloha“ (☰ → Obloha): zdroj a délka herního dne, poloha,
## styl oblohy a stavový řádek. Modální jako panel Zvuk: vstup řeší tento
## uzel dřív než hra, v mapě i ve 3D, takže se dotyky nedostanou ke stavění
## a emulace myši zůstává vypnutá. Preference mění `sky_state` a hlásí je
## signálem `preference_changed` (Main je uloží přes GraphicsSettings [sky]);
## volby světa jdou přes API II-C v Main (`set_day_auto`, `_set_day_phase`,
## `_set_season`).
const SkyMath := preload("res://scripts/astronomy/sky_math.gd")
const BODY_TOP := 64.0
const BODY_FOOT := 76.0
const CONTENT_HEIGHT := 1336.0
const TAP_DISTANCE := 16.0
## Zeměpisné předvolby: výchozí střední Evropa a tři srovnávací šířky na
## stejném poledníku 16° v. d., aby se měnila jen šířka.
const PRESETS := {"europe": [49.0, 16.0], "equator": [0.0, 16.0], "norway": [69.6, 16.0], "south": [-35.0, 16.0]}
const PRESET_LABELS := {"europe": "Střední Evropa", "equator": "Rovník", "norway": "Severní Norsko", "south": "Jižní polokoule"}
## II-B připojení stylu Měsíce: až `sky_state.gd` dostane pole `moon_style`
## (a seznam stylů), nahraď tenhle seznam skutečnými hodnotami II-B.
## Do té doby je tlačítko bezpečně nečinné (pole se jen hledá přes
## get_property_list, nic se nenastavuje a nic nespadne).
const MOON_STYLE_CANDIDATES := ["storybook", "realistic", "simple"]
signal preference_changed
signal closed

var opened := false
var _world: Node
var _scale := 1.0
var _dark := false
var _surface: Control
var _panel := Rect2()
var _body_rect := Rect2()
var _targets: Dictionary = {}
var _pressed := ""
var _pointer := -2
var _press_point := Vector2.ZERO
var _moved := false
var _drag_y := 0.0
var _drag_scroll := 0.0
var _scroll := 0.0
var _clock := 0.0
var _notice := ""
var _moon_checked := false
var _moon_present := false


func _ready() -> void:
	layer = 30
	_surface = Control.new()
	_surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_surface)
	_surface.draw.connect(_paint)
	get_viewport().size_changed.connect(_relayout)
	_surface.hide()
	set_dark(false)


func open(world: Node, ui_scale := 1.0) -> void:
	_world = world
	_scale = ui_scale
	_scroll = 0.0
	_clock = 0.0
	_notice = ""
	opened = true
	_surface.show()
	_relayout()
	_surface.queue_redraw()


func close() -> void:
	if not opened: return
	opened = false
	_pressed = ""
	_pointer = -2
	_surface.hide()
	closed.emit()


func set_dark(dark: bool) -> void:
	_dark = dark
	if _surface != null: _surface.queue_redraw()


## Testy a klávesnice: stejné akce jako dotyk, bez zdroje vstupu.
func press(target: String) -> void:
	if opened and _targets.has(target): _activate(target)


func target_rect(target: String) -> Rect2:
	return _targets.get(target, Rect2())


func target_names() -> Array:
	return _targets.keys()


func contains_point(point: Vector2) -> bool:
	return opened and _panel.has_point(point)


func scroll_body(delta: float) -> void:
	_scroll_to(_scroll + delta)


func _process(delta: float) -> void:
	if not opened: return
	_clock += delta
	if _clock >= 0.5:
		_clock = 0.0
		_surface.queue_redraw()


func _input(event: InputEvent) -> void:
	if not opened: return
	if event is InputEventKey:
		get_viewport().set_input_as_handled()
		if event.pressed and event.keycode == KEY_ESCAPE: close()
		return
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		get_viewport().set_input_as_handled()
		if event.pressed:
			_scroll_to(_scroll + (-40.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 40.0) * _scale)
		return
	if event is InputEventMouseMotion or event is InputEventScreenDrag:
		get_viewport().set_input_as_handled()
		var moving_pointer: int = event.index if event is InputEventScreenDrag else -1
		if moving_pointer == _pointer: _move(event.position)
		return
	if not (event is InputEventMouseButton or event is InputEventScreenTouch): return
	get_viewport().set_input_as_handled()
	if event is InputEventMouseButton and event.button_index != MOUSE_BUTTON_LEFT: return
	var pointer: int = event.index if event is InputEventScreenTouch else -1
	if event.pressed:
		if _pointer != -2: return
		_pointer = pointer
		_pressed = _hit(event.position)
		_press_point = event.position
		_drag_y = event.position.y
		_drag_scroll = _scroll
		_moved = false
		_surface.queue_redraw()
	elif pointer == _pointer:
		var canceled: bool = event is InputEventScreenTouch and event.canceled
		_pointer = -2
		var pressed := _pressed
		_pressed = ""
		if not pressed.is_empty() and not _moved and not canceled and _hit(event.position) == pressed:
			_activate(pressed)
		_surface.queue_redraw()


func _move(point: Vector2) -> void:
	if point.distance_to(_press_point) > TAP_DISTANCE * _scale: _moved = true
	if _moved and _body_rect.has_point(_press_point): _scroll_to(_drag_scroll + _drag_y - point.y)


func _hit(point: Vector2) -> String:
	for target in _targets:
		var rect: Rect2 = _targets[target]
		if rect.has_point(point) and (target == "close" or _body_rect.encloses(rect)): return target
	return ""


func _scroll_to(value: float) -> void:
	_scroll = clampf(value, 0.0, _scroll_limit())
	_relayout()


func _scroll_limit() -> float:
	return maxf(0.0, CONTENT_HEIGHT * _scale - _body_rect.size.y)


func _relayout() -> void:
	var viewport := get_viewport().get_visible_rect().size
	var s := _scale
	var width := minf(620.0 * s, viewport.x - 32.0 * s)
	var height := minf(640.0 * s, viewport.y - 32.0 * s)
	_panel = Rect2((viewport - Vector2(width, height)) * 0.5, Vector2(width, height))
	var bw := width / s - 48.0
	_body_rect = _at(24, BODY_TOP, bw, height / s - BODY_TOP - BODY_FOOT)
	_scroll = clampf(_scroll, 0.0, _scroll_limit())
	_targets.clear()
	# Sky toggle and star style. Cell widths keep a 2-unit slack so the last
	# cell never rounds past the body's right edge (it would stop counting
	# as enclosed and vanish).
	_targets["sky_mode"] = _row(0, 148, bw, 44)
	for index in 3:
		var cell := (bw - 14.0) / 3.0
		_targets["style_%s" % ["subtle", "storybook", "vivid"][index]] = _row(index * (cell + 6.0), 226, cell, 44)
	_targets["twinkle"] = _row(0, 278, bw, 44)
	_targets["moon_style"] = _row(0, 330, bw, 44)
	# Day phase, automatic cycle and its length.
	var phase_cell := (bw - 20.0) / 4.0
	for index in 4:
		_targets["phase_%s" % ["morning", "day", "evening", "night"][index]] = _row(index * (phase_cell + 6.0), 408, phase_cell, 44)
	_targets["day_auto_toggle"] = _row(0, 460, bw, 44)
	for index in 4:
		var minutes_cell := (bw - 20.0) / 4.0
		_targets["day_minutes_%d" % [10, 20, 40, 60][index]] = _row(index * (minutes_cell + 6.0), 538, minutes_cell, 44)
	# Time source and the custom date/time steppers.
	var source_cell := (bw - 14.0) / 3.0
	for index in 3:
		_targets["time_%s" % ["game", "real", "custom"][index]] = _row(index * (source_cell + 6.0), 616, source_cell, 44)
	var step_cell := (bw - 20.0) / 4.0
	for index in 4:
		_targets[["custom_day_minus", "custom_day_plus", "custom_month_minus", "custom_month_plus"][index]] = _row(index * (step_cell + 6.0), 696, step_cell, 44)
	_targets["custom_hour_minus"] = _row(0, 748, bw * 0.5 - 3.0, 44)
	_targets["custom_hour_plus"] = _row(bw * 0.5 + 3.0, 748, bw * 0.5 - 3.0, 44)
	_targets["seasonal_length"] = _row(0, 800, bw, 44)
	_targets["sky_pause"] = _row(0, 852, bw, 44)
	# Place presets and fine latitude/longitude steps.
	var preset_cell := (bw - 8.0) * 0.5
	for index in 4:
		_targets["preset_%s" % PRESETS.keys()[index]] = _row((index % 2) * (preset_cell + 6.0), 930 + (index / 2) * 52, preset_cell, 44)
	_targets["lat_minus"] = _row(bw - 170, 1034, 80, 44)
	_targets["lat_plus"] = _row(bw - 80, 1034, 80, 44)
	_targets["lon_minus"] = _row(bw - 170, 1086, 80, 44)
	_targets["lon_plus"] = _row(bw - 80, 1086, 80, 44)
	# Etapa I development rows: season comparison and the legacy night hour.
	for index in 4:
		var season_cell := (bw - 20.0) / 4.0
		_targets["season_%s" % ["spring", "summer", "autumn", "winter"][index]] = _row(index * (season_cell + 6.0), 1164, season_cell, 44)
		_targets["night_hour_%d" % [21, 23, 1, 3][index]] = _row(index * (season_cell + 6.0), 1216, season_cell, 44)
	_targets["night_minus"] = _row(0, 1268, bw * 0.5 - 3.0, 44)
	_targets["night_plus"] = _row(bw * 0.5 + 3.0, 1268, bw * 0.5 - 3.0, 44)
	_targets["close"] = _at(width / s - 204, height / s - 64, 180, 48)
	if _surface != null: _surface.queue_redraw()


## Rectangle in panel units (scaled) relative to the panel's top left corner.
func _at(x: float, y: float, w: float, h: float) -> Rect2:
	return Rect2(_panel.position + Vector2(x, y) * _scale, Vector2(w, h) * _scale)


## Rectangle in units relative to the scrolling body.
func _row(x: float, y: float, w: float, h: float) -> Rect2:
	return Rect2(_body_rect.position + Vector2(x, y) * _scale - Vector2(0, _scroll), Vector2(w, h) * _scale)


func _state():
	return _world.get("sky_state") if _world != null else null


func _changed() -> void:
	_notice = ""
	preference_changed.emit()
	_surface.queue_redraw()


func _activate(target: String) -> void:
	var state = _state()
	if target == "close":
		close()
		return
	if state == null: return
	if target == "sky_mode":
		if _world.has_method("_set_sky_astronomical"):
			_world._set_sky_astronomical(not state.is_astronomical())
	elif target == "twinkle":
		state.twinkle_enabled = not state.twinkle_enabled
		_changed()
	elif target.begins_with("style_"):
		state.style_preset = target.trim_prefix("style_")
		_changed()
	elif target == "moon_style":
		_cycle_moon_style()
	elif target.begins_with("phase_"):
		if _world.has_method("_set_day_phase"): _world._set_day_phase(target.trim_prefix("phase_"))
		_surface.queue_redraw()
	elif target == "day_auto_toggle":
		if _world.has_method("set_day_auto"): _world.set_day_auto(not _world._day_auto)
		_surface.queue_redraw()
	elif target.begins_with("day_minutes_"):
		if _world.has_method("set_day_auto"): _world.set_day_auto(_world._day_auto, target.trim_prefix("day_minutes_").to_int())
		_surface.queue_redraw()
	elif target.begins_with("time_"):
		state.time_mode = target.trim_prefix("time_")
		_changed()
	elif target.begins_with("custom_"):
		_step_custom(target)
	elif target == "seasonal_length":
		state.seasonal_day_length = not state.seasonal_day_length
		_changed()
	elif target == "sky_pause":
		state.time_paused = not state.time_paused
		_surface.queue_redraw()
	elif target.begins_with("preset_"):
		var place: Array = PRESETS[target.trim_prefix("preset_")]
		state.latitude_deg = float(place[0])
		state.longitude_deg = float(place[1])
		_changed()
	elif target == "lat_minus":
		state.latitude_deg = clampf(state.latitude_deg - 1.0, -90.0, 90.0)
		_changed()
	elif target == "lat_plus":
		state.latitude_deg = clampf(state.latitude_deg + 1.0, -90.0, 90.0)
		_changed()
	elif target == "lon_minus":
		state.longitude_deg = fposmod(state.longitude_deg - 1.0 + 180.0, 360.0) - 180.0
		_changed()
	elif target == "lon_plus":
		state.longitude_deg = fposmod(state.longitude_deg + 1.0 + 180.0, 360.0) - 180.0
		_changed()
	elif target.begins_with("season_"):
		if _world.has_method("_set_season"): _world._set_season(target.trim_prefix("season_"))
		_surface.queue_redraw()
	elif target.begins_with("night_hour_"):
		state.night_hour = float(target.trim_prefix("night_hour_").to_int())
		_changed()
	elif target == "night_minus":
		state.night_hour = fposmod(state.night_hour - 1.0, 24.0)
		_changed()
	elif target == "night_plus":
		state.night_hour = fposmod(state.night_hour + 1.0, 24.0)
		_changed()
	_surface.queue_redraw()


## ±1 den přes kalendář (přechod přes konec měsíce), ±1 měsíc s ořezem dne
## na délku měsíce, ±1 hodina s přetečením přes půlnoc zpět na 0..23.
## Každý krok přepne zdroj času na „vlastní“ (`set_custom_datetime`).
func _step_custom(target: String) -> void:
	var state = _state()
	if state == null: return
	var year: int = state.custom_year
	var month: int = state.custom_month
	var day: int = state.custom_day
	match target:
		"custom_day_minus", "custom_day_plus":
			var step := 1.0 if target == "custom_day_plus" else -1.0
			var fields := SkyMath.calendar_from_julian_date(SkyMath.julian_date(year, month, day, 0, 0, 0.0, 0) + step)
			year = int(fields["year"])
			month = int(fields["month"])
			day = int(fields["day"])
		"custom_month_minus", "custom_month_plus":
			var step := 1 if target == "custom_month_plus" else -1
			month = clampi(month + step, 1, 12)
			day = mini(day, state.time.days_in_month(year, month))
		"custom_hour_minus":
			state.set_custom_datetime(year, month, day, posmod(state.custom_hour - 1, 24), state.custom_minute, state.custom_second, state.utc_offset_minutes)
			_changed()
			return
		"custom_hour_plus":
			state.set_custom_datetime(year, month, day, posmod(state.custom_hour + 1, 24), state.custom_minute, state.custom_second, state.utc_offset_minutes)
			_changed()
			return
		_:
			return
	state.set_custom_datetime(year, month, day, state.custom_hour, state.custom_minute, state.custom_second, state.utc_offset_minutes)
	_changed()


func _has_moon_style(state) -> bool:
	if not _moon_checked:
		_moon_checked = true
		for prop in state.get_property_list():
			if prop.get("name") == "moon_style":
				_moon_present = true
				break
	return _moon_present


## Bez pole `moon_style` (stav před sloučením II-B) tlačítko jen vysvětlí,
## že styl přijde později; s polem cyklicky přepíná kandidátní hodnoty.
func _cycle_moon_style() -> void:
	var state = _state()
	if state == null: return
	if not _has_moon_style(state):
		_notice = "Styl Měsíce zatím není k dispozici (přidá II-B)."
		_surface.queue_redraw()
		return
	var current := str(state.get("moon_style"))
	var next: String = MOON_STYLE_CANDIDATES[(MOON_STYLE_CANDIDATES.find(current) + 1) % MOON_STYLE_CANDIDATES.size()] if MOON_STYLE_CANDIDATES.has(current) else MOON_STYLE_CANDIDATES[0]
	state.set("moon_style", next)
	_changed()


func _moon_style_label(state) -> String:
	if state != null and _has_moon_style(state):
		return "Styl Měsíce: %s" % str(state.get("moon_style"))
	return "Styl Měsíce (zatím bez II-B)"


func _lat_text(value: float) -> String:
	var word := "j. š." if value < 0.0 else "s. š."
	return "%s° %s" % [_degrees(absf(value)), word]


func _lon_text(value: float) -> String:
	var word := "z. d." if value < 0.0 else "v. d."
	return "%s° %s" % [_degrees(absf(value)), word]


func _degrees(value: float) -> String:
	return ("%.1f" % value).replace(".", ",")


func _custom_text(state) -> String:
	return "%d. %d. %d %02d:%02d" % [state.custom_day, state.custom_month, state.custom_year, state.custom_hour, state.custom_minute]


func _paint() -> void:
	if not opened: return
	var ink := Color("dce5d2") if _dark else Color("4d6343")
	var surface_color := Color("303d3d") if _dark else Color("f2e8ce")
	var button_color := Color("46594d") if _dark else Color("d5e3b6")
	var section_color := Color("7f9276")
	_surface.draw_rect(Rect2(Vector2.ZERO, _surface.size), Color(0.05, 0.1, 0.1, 0.4))
	var plate := StyleBoxFlat.new()
	plate.bg_color = surface_color
	plate.set_corner_radius_all(roundi(18 * _scale))
	_surface.draw_style_box(plate, _panel)
	_text("Obloha", _at(24, 14, 360, 40), ink, 24, HORIZONTAL_ALIGNMENT_LEFT)
	var state = _state()
	var bw := _body_rect.size.x / _scale
	# Status block: date/time, sunrise/sunset, Moon illumination, place.
	var status: Dictionary = _world.sky_panel_status() if _world != null and _world.has_method("sky_panel_status") else {}
	_label_in_body("Stav oblohy", _row(0, 0, bw, 24), section_color, 16)
	_label_in_body("%s · %s" % [str(status.get("date", "")), str(status.get("time", ""))], _row(0, 26, bw, 22), ink, 17)
	_label_in_body("Východ Slunce %s · Západ %s" % [str(status.get("sunrise", "—")), str(status.get("sunset", "—"))], _row(0, 48, bw, 22), ink, 17)
	_label_in_body("Měsíc osvětlený z %d %%" % int(status.get("moon_percent", 0)), _row(0, 70, bw, 22), ink, 17)
	if state != null:
		var place_line := _notice if not _notice.is_empty() else "Poloha %s, %s" % [_lat_text(state.latitude_deg), _lon_text(state.longitude_deg)]
		_label_in_body(place_line, _row(0, 92, bw, 22), ink, 17)
	_label_in_body("Obloha", _row(0, 122, bw, 24), section_color, 16)
	_button("sky_mode", button_color, ink, surface_color, "Astronomická obloha" if state != null and state.is_astronomical() else "Klasická obloha", state != null and state.is_astronomical(), 17)
	_label_in_body("Stylizace hvězd", _row(0, 200, bw, 24), section_color, 16)
	for index in 3:
		var style: String = ["subtle", "storybook", "vivid"][index]
		_button("style_%s" % style, button_color, ink, surface_color, ["Jemná", "Malebná", "Výrazná"][index], state != null and state.style_preset == style, 16)
	_button("twinkle", button_color, ink, surface_color, "Blikání hvězd", state != null and state.twinkle_enabled, 17)
	_button("moon_style", button_color, ink, surface_color, _moon_style_label(state), false, 17)
	_label_in_body("Denní fáze a čas", _row(0, 382, bw, 24), section_color, 16)
	var phase_now := str(_world.get("_day_phase")) if _world != null else ""
	var auto_now: bool = bool(_world.get("_day_auto")) if _world != null else false
	for index in 4:
		var phase: String = ["morning", "day", "evening", "night"][index]
		_button("phase_%s" % phase, button_color, ink, surface_color, ["Ráno", "Den", "Večer", "Noc"][index], not auto_now and phase_now == phase, 16)
	_button("day_auto_toggle", button_color, ink, surface_color, "Automatický běh dne", auto_now, 17)
	_label_in_body("Délka herního dne", _row(0, 512, bw, 24), section_color, 16)
	var minutes_now := int(_world.get("_day_auto_minutes")) if _world != null else 20
	for index in 4:
		var minutes: int = [10, 20, 40, 60][index]
		_button("day_minutes_%d" % minutes, button_color, ink, surface_color, "%d min" % minutes, minutes_now == minutes, 16)
	_label_in_body("Zdroj času", _row(0, 590, bw, 24), section_color, 16)
	for index in 3:
		var mode: String = ["game", "real", "custom"][index]
		_button("time_%s" % mode, button_color, ink, surface_color, ["Herní", "Skutečný čas", "Vlastní"][index], state != null and state.time_mode == mode, 16)
	if state != null:
		_label_in_body("Vlastní datum a čas: %s" % _custom_text(state), _row(0, 668, bw, 24), ink, 16)
	for index in 4:
		_button(["custom_day_minus", "custom_day_plus", "custom_month_minus", "custom_month_plus"][index], button_color, ink, surface_color, ["Den −1", "Den +1", "Měsíc −1", "Měsíc +1"][index], false, 15)
	_button("custom_hour_minus", button_color, ink, surface_color, "Hodina −1", false, 15)
	_button("custom_hour_plus", button_color, ink, surface_color, "Hodina +1", false, 15)
	_button("seasonal_length", button_color, ink, surface_color, "Sezónní délka dne", state != null and state.seasonal_day_length, 17)
	_button("sky_pause", button_color, ink, surface_color, "Pauza času oblohy", state != null and state.time_paused, 17)
	_label_in_body("Zeměpisná poloha", _row(0, 904, bw, 24), section_color, 16)
	for key in PRESETS.keys():
		var place: Array = PRESETS[key]
		var chosen := state != null and is_equal_approx(state.latitude_deg, float(place[0])) and is_equal_approx(state.longitude_deg, float(place[1]))
		_button("preset_%s" % key, button_color, ink, surface_color, PRESET_LABELS[key], chosen, 15)
	if state != null:
		_label_in_body("Šířka", _row(0, 1044, 110, 24), ink, 16)
		_label_in_body(_lat_text(state.latitude_deg), _row(120, 1044, bw - 300, 24), ink, 16)
		_label_in_body("Délka", _row(0, 1096, 110, 24), ink, 16)
		_label_in_body(_lon_text(state.longitude_deg), _row(120, 1096, bw - 300, 24), ink, 16)
	_button("lat_minus", button_color, ink, surface_color, "−1°", false, 16)
	_button("lat_plus", button_color, ink, surface_color, "+1°", false, 16)
	_button("lon_minus", button_color, ink, surface_color, "−1°", false, 16)
	_button("lon_plus", button_color, ink, surface_color, "+1°", false, 16)
	_label_in_body("Období a noční hodina (vývoj)", _row(0, 1138, bw, 24), section_color, 16)
	var season_now := str(_world.get("_season")) if _world != null else ""
	for index in 4:
		var season: String = ["spring", "summer", "autumn", "winter"][index]
		_button("season_%s" % season, button_color, ink, surface_color, ["Jaro", "Léto", "Podzim", "Zima"][index], season_now == season, 16)
		_button("night_hour_%d" % [21, 23, 1, 3][index], button_color, ink, surface_color, ["21:00", "23:00", "01:00", "03:00"][index], state != null and is_equal_approx(state.night_hour, float([21, 23, 1, 3][index])), 15)
	_button("night_minus", button_color, ink, surface_color, "Noční hodina −1 h", false, 16)
	_button("night_plus", button_color, ink, surface_color, "Noční hodina +1 h", false, 16)
	_button("close", button_color, ink, surface_color, "Zavřít", false, 18)


func _label_in_body(text: String, rect: Rect2, color: Color, pixels: int) -> void:
	if _body_rect.encloses(rect): _text(text, rect, color, pixels, HORIZONTAL_ALIGNMENT_LEFT)


func _button(target: String, fill: Color, ink: Color, on_ink: Color, label: String, chosen: bool, pixels: int) -> void:
	var rect: Rect2 = _targets[target]
	if target != "close" and not _body_rect.encloses(rect): return
	var style := StyleBoxFlat.new()
	style.bg_color = ink if chosen else fill
	if _pressed == target: style.bg_color = style.bg_color.darkened(0.12)
	style.set_corner_radius_all(roundi(14 * _scale))
	_surface.draw_style_box(style, rect)
	_text(label, rect, on_ink if chosen else ink, pixels, HORIZONTAL_ALIGNMENT_CENTER)


func _text(label: String, rect: Rect2, color: Color, pixels: int, alignment: HorizontalAlignment) -> void:
	var font := ThemeDB.fallback_font
	var font_size := roundi(pixels * _scale)
	var width := rect.size.x if rect.size.x > 0 else _panel.size.x
	font_size = mini(font_size, floori(font_size * width / maxf(1, font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)))
	var position := Vector2(rect.position.x, rect.get_center().y + font.get_ascent(font_size) * 0.5)
	_surface.draw_string(font, position, label, alignment, width, font_size, color)
