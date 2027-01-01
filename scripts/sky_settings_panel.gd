extends CanvasLayer
## Pokročilý panel „Obloha“ (☰ → Obloha): zdroj a délka herního dne, poloha,
## styl oblohy a stavový řádek. Modální jako panel Zvuk: vstup řeší tento
## uzel dřív než hra, v mapě i ve 3D, takže se dotyky nedostanou ke stavění
## a emulace myši zůstává vypnutá. Preference mění `sky_state` a hlásí je
## signálem `preference_changed` (Main je uloží přes GraphicsSettings [sky]);
## volby světa jdou přes API II-C v Main (`set_day_auto`, `_set_day_phase`,
## `_set_season`).
const SkyMath := preload("res://scripts/astronomy/sky_math.gd")
const CelestialCatalog := preload("res://scripts/astronomy/celestial_catalog.gd")
const BODY_TOP := 64.0
const BODY_FOOT := 76.0
const CONTENT_HEIGHT := 1452.0
const TAP_DISTANCE := 16.0
## Zeměpisné předvolby: výchozí střední Evropa a tři srovnávací šířky na
## stejném poledníku 16° v. d., aby se měnila jen šířka.
const PRESETS := {"europe": [49.0, 16.0], "equator": [0.0, 16.0], "norway": [69.6, 16.0], "south": [-35.0, 16.0]}
const PRESET_LABELS := {"europe": "Střední Evropa", "equator": "Rovník", "norway": "Severní Norsko", "south": "Jižní polokoule"}
## Styl Měsíce (II-B): hodnoty pole `moon_style` v `sky_state.gd`
## (`SkyState.MOON_STYLES`); výchozí B viz `GraphicsSettings.sky_defaults`.
## Volba jde přes `preference_changed` do `to_dict` a přežije restart.
const MOON_STYLE_CANDIDATES := ["A", "B", "C"]
const MOON_STYLE_LABELS := {"A": "realistická", "B": "stylizovaná", "C": "výrazná"}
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
	# Every painted text goes through tr() by hand (step 2 part B) and
	# the 0.5 s redraw loop picks a language switch up at once; native
	# auto-translation stays off so nothing translates twice.
	_surface.auto_translate_mode = Control.AUTO_TRANSLATE_MODE_DISABLED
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
	if world != null and world.has_method("_reset_pointer_state"): world.call("_reset_pointer_state", true)


func close() -> void:
	if not opened: return
	opened = false
	_pressed = ""
	_pointer = -2
	_moved = false
	_surface.hide()
	closed.emit()


## One step of Android Back or Escape.
func go_back() -> void:
	close()


## Re-reads every painted text in the current locale (Main calls
## this on a live language switch; the redraw loop would catch up
## within half a second anyway).
func refresh_texts() -> void:
	if opened: _surface.queue_redraw()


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
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		if opened: get_viewport().set_input_as_handled()
		return
	if not opened: return
	if event is InputEventKey:
		get_viewport().set_input_as_handled()
		if event.pressed and not event.echo and event.keycode == KEY_ESCAPE: go_back()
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
		if _pointer == pointer:
			_pressed = ""
			_moved = false
			_pointer = -2
		elif _pointer != -2: return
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


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		_pointer = -2
		_pressed = ""
		_moved = false
		if _surface != null: _surface.queue_redraw()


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
	# Etapa III: Milky Way band and planet toggles share one row under
	# the Moon style (half-width cells like the custom-hour steppers).
	_targets["milky_way"] = _row(0, 382, bw * 0.5 - 3.0, 44)
	_targets["planets"] = _row(bw * 0.5 + 3.0, 382, bw * 0.5 - 3.0, 44)
	# Automatic cycle and its length. The day phases themselves live only
	# in the children's Environment menu, not in this parent panel.
	_targets["day_auto_toggle"] = _row(0, 460, bw, 44)
	for index in 4:
		var minutes_cell := (bw - 20.0) / 4.0
		_targets["day_minutes_%d" % [10, 20, 40, 60][index]] = _row(index * (minutes_cell + 6.0), 538, minutes_cell, 44)
	# Time source (all four modes in a clean 2x2 grid so the Czech
	# labels never clip) and the custom date/time steppers. Every row
	# below the source grid shifted down by the grid's extra row.
	var source_cell := (bw - 8.0) * 0.5
	for index in 4:
		_targets["time_%s" % ["real_date_game_time", "game", "real", "custom"][index]] = _row((index % 2) * (source_cell + 6.0), 616 + (index / 2) * 52, source_cell, 44)
	var step_cell := (bw - 20.0) / 4.0
	for index in 4:
		_targets[["custom_day_minus", "custom_day_plus", "custom_month_minus", "custom_month_plus"][index]] = _row(index * (step_cell + 6.0), 748, step_cell, 44)
	_targets["custom_hour_minus"] = _row(0, 800, bw * 0.5 - 3.0, 44)
	_targets["custom_hour_plus"] = _row(bw * 0.5 + 3.0, 800, bw * 0.5 - 3.0, 44)
	var today_cell := (bw - 14.0) / 3.0
	_targets["custom_today"] = _row(0, 852, today_cell, 44)
	_targets["custom_year_minus"] = _row(today_cell + 6.0, 852, today_cell, 44)
	_targets["custom_year_plus"] = _row(2.0 * (today_cell + 6.0), 852, today_cell, 44)
	_targets["seasonal_length"] = _row(0, 904, bw, 44)
	_targets["sky_pause"] = _row(0, 956, bw, 44)
	# Place presets and fine latitude/longitude steps.
	var preset_cell := (bw - 8.0) * 0.5
	for index in 4:
		_targets["preset_%s" % PRESETS.keys()[index]] = _row((index % 2) * (preset_cell + 6.0), 1034 + (index / 2) * 52, preset_cell, 44)
	_targets["lat_minus"] = _row(bw - 170, 1138, 80, 44)
	_targets["lat_plus"] = _row(bw - 80, 1138, 80, 44)
	_targets["lon_minus"] = _row(bw - 170, 1190, 80, 44)
	_targets["lon_plus"] = _row(bw - 80, 1190, 80, 44)
	# Etapa I development row: season comparison for sky checks. (The
	# legacy night hour is gone: after II-C the phase anchors override
	# it, so it would only pretend to move the sky.)
	for index in 4:
		var season_cell := (bw - 20.0) / 4.0
		_targets["season_%s" % ["spring", "summer", "autumn", "winter"][index]] = _row(index * (season_cell + 6.0), 1268, season_cell, 44)
	# Etapa IV-C: the observation-mode compass and the optional
	# object names after a tap (default off).
	_targets["compass"] = _row(0, 1348, bw * 0.5 - 3.0, 44)
	_targets["names"] = _row(bw * 0.5 + 3.0, 1348, bw * 0.5 - 3.0, 44)
	# Etapa IV-D: spoken Czech names (default off; full-width row).
	_targets["voice"] = _row(0, 1400, bw, 44)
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
	elif target == "milky_way":
		state.milky_way_enabled = not state.milky_way_enabled
		_changed()
	elif target == "planets":
		state.planets_enabled = not state.planets_enabled
		_changed()
	elif target == "compass":
		state.compass = not state.compass
		_changed()
	elif target == "names":
		state.names_enabled = not state.names_enabled
		_changed()
	elif target == "voice":
		# Spoken names are Czech recordings: in any other effective
		# language the row stays inert (the saved preference is kept).
		if TranslationServer.get_locale().begins_with("cs"):
			state.voice_enabled = not state.voice_enabled
			_changed()
	elif target == "day_auto_toggle":
		if _world.has_method("set_day_auto"): _world.set_day_auto(not _world._day_auto)
		_surface.queue_redraw()
	elif target.begins_with("day_minutes_"):
		if _world.has_method("set_day_auto"): _world.set_day_auto(_world._day_auto, target.trim_prefix("day_minutes_").to_int())
		_surface.queue_redraw()
	elif target.begins_with("time_"):
		state.time_mode = target.trim_prefix("time_")
		if target == "time_real_date_game_time":
			# Picking today's date starts cleanly at Today (the
			# session offset is never persisted either way).
			state.date_offset_days = 0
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
		"custom_year_minus", "custom_year_plus":
			var step := 1 if target == "custom_year_plus" else -1
			year += step
			day = mini(day, state.time.days_in_month(year, month))
		"custom_today":
			var today: Array = state.time.local_today_date()
			state.set_custom_datetime(int(today[0]), int(today[1]), int(today[2]), state.custom_hour, state.custom_minute, state.custom_second, state.utc_offset_minutes)
			_changed()
			return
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


## Bez pole `moon_style` tlačítko jen ukáže hlášku; s polem cyklicky
## přepíná A → B → C a hlásí změnu preference (uložení přes Main).
func _cycle_moon_style() -> void:
	var state = _state()
	if state == null: return
	if not _has_moon_style(state):
		_notice = "Styl Měsíce není v této verzi k dispozici."
		_surface.queue_redraw()
		return
	var current := str(state.get("moon_style"))
	var next: String = MOON_STYLE_CANDIDATES[(MOON_STYLE_CANDIDATES.find(current) + 1) % MOON_STYLE_CANDIDATES.size()] if MOON_STYLE_CANDIDATES.has(current) else MOON_STYLE_CANDIDATES[0]
	state.set("moon_style", next)
	_changed()


func _moon_style_label(state) -> String:
	if state != null and _has_moon_style(state):
		var style := str(state.get("moon_style"))
		return tr("Styl Měsíce: %s (%s)") % [style, tr(str(MOON_STYLE_LABELS.get(style, "")))]
	return tr("Styl Měsíce (nedostupný)")


func _lat_text(value: float) -> String:
	var word := tr("j. š.") if value < 0.0 else tr("s. š.")
	return "%s° %s" % [_degrees(absf(value)), word]


func _lon_text(value: float) -> String:
	var word := tr("z. d.") if value < 0.0 else tr("v. d.")
	return "%s° %s" % [_degrees(absf(value)), word]


func _degrees(value: float) -> String:
	var text := "%.1f" % value
	return text.replace(".", ",") if TranslationServer.get_locale().begins_with("cs") else text


func _custom_text(state) -> String:
	if TranslationServer.get_locale().begins_with("cs"):
		return "%d. %d. %d %02d:%02d" % [state.custom_day, state.custom_month, state.custom_year, state.custom_hour, state.custom_minute]
	return "%d %s %d %02d:%02d" % [state.custom_day, CelestialCatalog.month_name(state.custom_month), state.custom_year, state.custom_hour, state.custom_minute]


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
	_text(tr("Obloha"), _at(24, 14, 360, 40), ink, 24, HORIZONTAL_ALIGNMENT_LEFT)
	var state = _state()
	var bw := _body_rect.size.x / _scale
	# Status block: date/time, sunrise/sunset, Moon illumination, place.
	var status: Dictionary = _world.sky_panel_status() if _world != null and _world.has_method("sky_panel_status") else {}
	_label_in_body(tr("Stav oblohy"), _row(0, 0, bw, 24), section_color, 16)
	_label_in_body("%s · %s" % [str(status.get("date", "")), str(status.get("time", ""))], _row(0, 26, bw, 22), ink, 17)
	_label_in_body(tr("Východ Slunce %s · Západ %s") % [str(status.get("sunrise", "—")), str(status.get("sunset", "—"))], _row(0, 48, bw, 22), ink, 17)
	_label_in_body(tr("Měsíc osvětlený z %d %%") % int(status.get("moon_percent", 0)), _row(0, 70, bw, 22), ink, 17)
	if state != null:
		var place_line := tr(_notice) if not _notice.is_empty() else (tr("Poloha %s, %s") % [_lat_text(state.latitude_deg), _lon_text(state.longitude_deg)])
		_label_in_body(place_line, _row(0, 92, bw, 22), ink, 17)
	_label_in_body(tr("Obloha"), _row(0, 122, bw, 24), section_color, 16)
	_button("sky_mode", button_color, ink, surface_color, tr("Astronomická obloha") if state != null and state.is_astronomical() else tr("Klasická obloha"), state != null and state.is_astronomical(), 17)
	_label_in_body(tr("Stylizace hvězd"), _row(0, 200, bw, 24), section_color, 16)
	for index in 3:
		var style: String = ["subtle", "storybook", "vivid"][index]
		_button("style_%s" % style, button_color, ink, surface_color, [tr("Jemná"), tr("Malebná"), tr("Výrazná")][index], state != null and state.style_preset == style, 16)
	_button("twinkle", button_color, ink, surface_color, tr("Blikání hvězd"), state != null and state.twinkle_enabled, 17)
	_button("moon_style", button_color, ink, surface_color, _moon_style_label(state), false, 17)
	_button("milky_way", button_color, ink, surface_color, tr("Mléčná dráha"), state != null and state.milky_way_enabled, 17)
	_button("planets", button_color, ink, surface_color, tr("Planety"), state != null and state.planets_enabled, 17)
	_label_in_body(tr("Automatický běh dne"), _row(0, 434, bw, 24), section_color, 16)
	var auto_now: bool = bool(_world.get("_day_auto")) if _world != null else false
	_button("day_auto_toggle", button_color, ink, surface_color, tr("Automatický běh dne"), auto_now, 17)
	_label_in_body(tr("Délka herního dne"), _row(0, 512, bw, 24), section_color, 16)
	var minutes_now := int(_world.get("_day_auto_minutes")) if _world != null else 20
	for index in 4:
		var minutes: int = [10, 20, 40, 60][index]
		_button("day_minutes_%d" % minutes, button_color, ink, surface_color, tr("%d min") % minutes, minutes_now == minutes, 16)
	_label_in_body(tr("Zdroj času"), _row(0, 590, bw, 24), section_color, 16)
	for index in 4:
		var mode: String = ["real_date_game_time", "game", "real", "custom"][index]
		_button("time_%s" % mode, button_color, ink, surface_color, [tr("Dnešní datum"), tr("Podle období"), tr("Skutečný čas"), tr("Vlastní")][index], state != null and state.time_mode == mode, 16)
	if state != null:
		_label_in_body(tr("Vlastní datum a čas: %s") % _custom_text(state), _row(0, 720, bw, 24), ink, 16)
	for index in 4:
		_button(["custom_day_minus", "custom_day_plus", "custom_month_minus", "custom_month_plus"][index], button_color, ink, surface_color, [tr("Den −1"), tr("Den +1"), tr("Měsíc −1"), tr("Měsíc +1")][index], false, 15)
	_button("custom_hour_minus", button_color, ink, surface_color, tr("Hodina −1"), false, 15)
	_button("custom_hour_plus", button_color, ink, surface_color, tr("Hodina +1"), false, 15)
	_button("custom_today", button_color, ink, surface_color, tr("Dnes"), false, 16)
	_button("custom_year_minus", button_color, ink, surface_color, tr("Rok −1"), false, 15)
	_button("custom_year_plus", button_color, ink, surface_color, tr("Rok +1"), false, 15)
	_button("seasonal_length", button_color, ink, surface_color, tr("Sezónní délka dne"), state != null and state.seasonal_day_length, 17)
	_button("sky_pause", button_color, ink, surface_color, tr("Pauza času oblohy"), state != null and state.time_paused, 17)
	_label_in_body(tr("Zeměpisná poloha"), _row(0, 1008, bw, 24), section_color, 16)
	for key in PRESETS.keys():
		var place: Array = PRESETS[key]
		var chosen := state != null and is_equal_approx(state.latitude_deg, float(place[0])) and is_equal_approx(state.longitude_deg, float(place[1]))
		_button("preset_%s" % key, button_color, ink, surface_color, tr(PRESET_LABELS[key]), chosen, 15)
	if state != null:
		_label_in_body(tr("Šířka"), _row(0, 1148, 110, 24), ink, 16)
		_label_in_body(_lat_text(state.latitude_deg), _row(120, 1148, bw - 300, 24), ink, 16)
		_label_in_body(tr("Délka"), _row(0, 1200, 110, 24), ink, 16)
		_label_in_body(_lon_text(state.longitude_deg), _row(120, 1200, bw - 300, 24), ink, 16)
	_button("lat_minus", button_color, ink, surface_color, "−1°", false, 16)
	_button("lat_plus", button_color, ink, surface_color, "+1°", false, 16)
	_button("lon_minus", button_color, ink, surface_color, "−1°", false, 16)
	_button("lon_plus", button_color, ink, surface_color, "+1°", false, 16)
	_label_in_body(tr("Období (vývoj)"), _row(0, 1242, bw, 24), section_color, 16)
	var season_now := str(_world.get("_season")) if _world != null else ""
	for index in 4:
		var season: String = ["spring", "summer", "autumn", "winter"][index]
		_button("season_%s" % season, button_color, ink, surface_color, [tr("Jaro"), tr("Léto"), tr("Podzim"), tr("Zima")][index], season_now == season, 16)
	_label_in_body(tr("Pozorování oblohy"), _row(0, 1320, bw, 24), section_color, 16)
	_button("compass", button_color, ink, surface_color, tr("Kompas"), state != null and state.compass, 17)
	_button("names", button_color, ink, surface_color, tr("Názvy objektů"), state != null and state.names_enabled, 17)
	var voice_czech := TranslationServer.get_locale().begins_with("cs")
	var voice_label := tr("Namluvené názvy") + ("" if voice_czech else tr(" (jen česky)"))
	if voice_czech:
		_button("voice", button_color, ink, surface_color, voice_label, state != null and state.voice_enabled, 17)
	else:
		# Muted, clearly inert: the plate color with dimmed text, so
		# the row never looks like a button that works in English.
		_button("voice", surface_color, section_color, surface_color, voice_label, false, 17)
	if state != null:
		var voice_on: bool = state.voice_enabled and voice_czech
		_speaker_icon(_targets["voice"], surface_color if voice_on else (ink if voice_czech else section_color), voice_on)
	_button("close", button_color, ink, surface_color, tr("Zavřít"), false, 18)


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


## Small speaker glyph at the left of the voice row: body plus two
## sound arcs when on, body only when off. Parents only - the
## observation mode itself carries no extra voice icon.
func _speaker_icon(rect: Rect2, color: Color, on: bool) -> void:
	if not _body_rect.encloses(rect):
		return
	var s := _scale
	var x := rect.position.x + 16.0 * s
	var cy := rect.get_center().y
	var body := PackedVector2Array([
		Vector2(x, cy - 4.0 * s), Vector2(x + 6.0 * s, cy - 4.0 * s),
		Vector2(x + 12.0 * s, cy - 10.0 * s), Vector2(x + 12.0 * s, cy + 10.0 * s),
		Vector2(x + 6.0 * s, cy + 4.0 * s), Vector2(x, cy + 4.0 * s),
	])
	_surface.draw_colored_polygon(body, color)
	if on:
		_surface.draw_arc(Vector2(x + 12.0 * s, cy), 7.0 * s, -0.9, 0.9, 10, color, maxf(1.5, 2.0 * s), true)
		_surface.draw_arc(Vector2(x + 12.0 * s, cy), 12.0 * s, -0.9, 0.9, 12, color, maxf(1.5, 2.0 * s), true)


func _text(label: String, rect: Rect2, color: Color, pixels: int, alignment: HorizontalAlignment) -> void:
	var font := ThemeDB.fallback_font
	var font_size := roundi(pixels * _scale)
	var width := rect.size.x if rect.size.x > 0 else _panel.size.x
	font_size = mini(font_size, floori(font_size * width / maxf(1, font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)))
	var position := Vector2(rect.position.x, rect.get_center().y + font.get_ascent(font_size) * 0.5)
	_surface.draw_string(font, position, label, alignment, width, font_size, color)
