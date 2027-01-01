extends CanvasLayer
## Rodičovský panel „Zvuk“: hudba, hlasitosti, seznam skladeb a licence. Modální jako aktualizace:
## vstup řeší tento uzel dřív než hra, takže se dotyky nedostanou ke stavění a emulace myši zůstává vypnutá.
const MusicCatalog := preload("res://scripts/music_catalog.gd")
const MAIN := 0
const CREDITS := 1
## Panel units: the sections start below the title and scroll; the close button keeps a strip at the bottom.
const BODY_TOP := 66.0
const BODY_FOOT := 76.0
const MAIN_HEIGHT := 540.0
## The tallest panel; on a 720 px high screen every section still fits without scrolling.
const PANEL_HEIGHT := 686.0
const TAP_DISTANCE := 16.0
signal enabled_requested(value: bool)
signal music_volume_requested(value: float)
signal sfx_volume_requested(value: float)
signal playlist_requested(id: String)
signal drive_sounds_requested(value: bool)
signal ambient_sounds_requested(value: bool)
## Konec gesta (posuvník, přepnutí): nastavení se teprve tehdy uloží.
signal gesture_ended
signal closed
signal shown

var opened := false
var _view := MAIN
var _model: Node
var _sfx := 1.0
var _drive_sounds := true
var _ambient_sounds := true
var _scale := 1.0
var _dark := false
var _surface: Control
var _panel := Rect2()
## The scrolling part of the current view (screen rectangle); targets outside it are not hit or drawn.
var _body_rect := Rect2()
var _targets: Dictionary = {}
var _pressed := ""
var _pointer := -2
var _press_point := Vector2.ZERO
var _moved := false
var _drag_y := 0.0
var _drag_scroll := 0.0
var _scroll := 0.0
var _credit_lines: Array = []
var _credit_height := 0.0
var _credit_width := -1.0


func _ready() -> void:
	layer = 30
	_surface = Control.new()
	_surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Out-of-scope panel (localization step 2): native texts stay Czech
	# in English mode; children inherit this boundary.
	_surface.auto_translate_mode = Control.AUTO_TRANSLATE_MODE_DISABLED
	add_child(_surface)
	_surface.draw.connect(_paint)
	get_viewport().size_changed.connect(_relayout)
	_surface.hide()
	set_dark(false)


func open(model: Node, sfx_volume: float, ui_scale := 1.0, drive_sounds_enabled := true, ambient_sounds_enabled := true) -> void:
	_model = model
	_sfx = sfx_volume
	_drive_sounds = drive_sounds_enabled
	_ambient_sounds = ambient_sounds_enabled
	_scale = ui_scale
	_view = MAIN
	_scroll = 0.0
	opened = true
	_surface.show()
	_relayout()
	shown.emit()


func close() -> void:
	if not opened: return
	opened = false
	_pressed = ""
	_pointer = -2
	_moved = false
	_surface.hide()
	closed.emit()


## One step of Android Back or Escape: the credits return to the settings first.
func go_back() -> void:
	_pressed = ""
	if _view == CREDITS: _show_main()
	else: close()


func set_dark(dark: bool) -> void:
	_dark = dark
	_surface.queue_redraw()


## Testy a klávesnice: stejné akce jako dotyk, bez zdroje vstupu.
func press(name: String) -> void:
	if opened and _targets.has(name): _activate(name)


func set_slider(name: String, ratio: float) -> void:
	if opened and _targets.has(name): _set_slider(name, clampf(ratio, 0, 1))


func target_rect(name: String) -> Rect2:
	return _targets.get(name, Rect2())


func target_names() -> Array:
	return _targets.keys()


func showing_credits() -> bool:
	return _view == CREDITS


func credit_text() -> String:
	var text := ""
	for line in _credit_lines: text += line.text + "\n"
	return text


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
		_begin(event.position)
	elif pointer == _pointer:
		var canceled: bool = event is InputEventScreenTouch and event.canceled
		_pointer = -2
		_end(event.position, not canceled)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		_pointer = -2
		_pressed = ""
		_moved = false
		if _surface != null: _surface.queue_redraw()


## A press on a slider sets it; a press that starts inside the body scrolls it once the finger has moved,
## and such a gesture never activates the button it began on.
func _begin(point: Vector2) -> void:
	_pressed = _hit(point)
	_press_point = point
	_drag_y = point.y
	_drag_scroll = _scroll
	_moved = false
	if _pressed.ends_with("_slider"): _slide(_pressed, point)


func _move(point: Vector2) -> void:
	if _pressed.ends_with("_slider"):
		_slide(_pressed, point)
		return
	if point.distance_to(_press_point) > TAP_DISTANCE * _scale: _moved = true
	if _moved and _body_rect.has_point(_press_point): _scroll_to(_drag_scroll + _drag_y - point.y)


func _end(point: Vector2, valid: bool) -> void:
	var pressed := _pressed
	_pressed = ""
	if pressed.ends_with("_slider"):
		gesture_ended.emit()
	elif pressed.is_empty() or _moved or not valid:
		return
	elif _hit(point) == pressed:
		_activate(pressed)


## Targets that scroll with the body are hit only where they are wholly visible in it.
func _hit(point: Vector2) -> String:
	for name in _targets:
		var rect: Rect2 = _targets[name]
		if rect.has_point(point) and (_fixed(name) or _body_rect.encloses(rect)): return name
	return ""


func _fixed(name: String) -> bool:
	return name == "close" or name == "back"


func _slide(name: String, point: Vector2) -> void:
	var rect: Rect2 = _targets[name]
	var left := rect.position.x + 12 * _scale
	var width := rect.size.x - 24 * _scale
	_set_slider(name, clampf((point.x - left) / maxf(1, width), 0, 1))


func _set_slider(name: String, ratio: float) -> void:
	if name == "music_slider":
		music_volume_requested.emit(ratio)
	else:
		_sfx = ratio
		sfx_volume_requested.emit(ratio)
	_surface.queue_redraw()


func _activate(name: String) -> void:
	if name == "close": close()
	elif name == "credits":
		_view = CREDITS
		_scroll = 0.0
		_relayout()
	elif name == "back": _show_main()
	elif name == "music_toggle":
		enabled_requested.emit(not _music_on())
		gesture_ended.emit()
	elif name == "drive_sounds_toggle":
		_drive_sounds = not _drive_sounds
		drive_sounds_requested.emit(_drive_sounds)
		gesture_ended.emit()
	elif name == "ambient_sounds_toggle":
		_ambient_sounds = not _ambient_sounds
		ambient_sounds_requested.emit(_ambient_sounds)
		gesture_ended.emit()
	elif name.begins_with("playlist_"):
		playlist_requested.emit(name.trim_prefix("playlist_"))
		gesture_ended.emit()
	_surface.queue_redraw()


func _show_main() -> void:
	_view = MAIN
	_scroll = 0.0
	_relayout()


func _music_on() -> bool:
	return _model != null and _model.enabled and _model.volume > 0


func _scroll_to(value: float) -> void:
	_scroll = clampf(value, 0.0, _scroll_limit())
	_relayout()


func _scroll_limit() -> float:
	var content := _credit_height if _view == CREDITS else MAIN_HEIGHT * _scale
	return maxf(0.0, content - _body_rect.size.y)


func _relayout() -> void:
	var viewport := get_viewport().get_visible_rect().size
	var s := _scale
	var width := minf(560.0 * s, viewport.x - 32.0 * s)
	var height := minf(PANEL_HEIGHT * s, viewport.y - 32.0 * s)
	_panel = Rect2((viewport - Vector2(width, height)) * 0.5, Vector2(width, height))
	_targets.clear()
	if _view == CREDITS:
		_body_rect = _at(24, 74, width / s - 48, height / s - 150)
		_build_credits(_body_rect.size.x)
		_scroll = clampf(_scroll, 0.0, _scroll_limit())
		_targets["credits_area"] = _body_rect
		_targets["back"] = _at(width / s - 204, height / s - 64, 180, 48)
	else:
		_body_rect = _at(24, BODY_TOP, width / s - 48, height / s - BODY_TOP - BODY_FOOT)
		_scroll = clampf(_scroll, 0.0, _scroll_limit())
		var bw := width / s - 48
		# On a narrow panel the switches give up width so that their labels stay beside them.
		var toggle_w := minf(190.0, bw * 0.45)
		_targets["music_toggle"] = _row(bw - toggle_w, 0, toggle_w, 44)
		_targets["music_slider"] = _row(0, 94, bw, 46)
		_targets["sfx_slider"] = _row(0, 182, bw, 46)
		_targets["drive_sounds_toggle"] = _row(bw - toggle_w, 240, toggle_w, 44)
		_targets["ambient_sounds_toggle"] = _row(bw - toggle_w, 292, toggle_w, 44)
		var ids: Array = MusicCatalog.playlist_ids()
		var columns := 4.0
		var cell := (bw - 10 * (columns - 1)) / columns
		for index in ids.size():
			var row := index / 4
			var column := index % 4
			_targets["playlist_%s" % ids[index]] = _row(column * (cell + 10), 376 + row * 54, cell, 44)
		_targets["credits"] = _row(0, 484, bw, 48)
		_targets["close"] = _at(width / s - 204, height / s - 64, 180, 48)
	_surface.queue_redraw()


## Rectangle in panel units (scaled) relative to the panel's top left corner.
func _at(x: float, y: float, w: float, h: float) -> Rect2:
	return Rect2(_panel.position + Vector2(x, y) * _scale, Vector2(w, h) * _scale)


## Rectangle in units relative to the top left of the scrolling body.
func _row(x: float, y: float, w: float, h: float) -> Rect2:
	return Rect2(_body_rect.position + Vector2(x, y) * _scale - Vector2(0, _scroll), Vector2(w, h) * _scale)


## Re-reads every painted text in the current locale (Main calls
## this on a live language switch): the credits cache rebuilds at
## the new language's line breaks.
func refresh_texts() -> void:
	_credit_width = -1.0
	if opened: _relayout()


func _paint() -> void:
	if not opened: return
	var ink := Color("dce5d2") if _dark else Color("4d6343")
	var surface_color := Color("303d3d") if _dark else Color("f2e8ce")
	var button := Color("46594d") if _dark else Color("d5e3b6")
	var shade := Color(0.05, 0.1, 0.1, 0.4)
	_surface.draw_rect(Rect2(Vector2.ZERO, _surface.size), shade)
	var plate := StyleBoxFlat.new()
	plate.bg_color = surface_color
	plate.set_corner_radius_all(roundi(18 * _scale))
	_surface.draw_style_box(plate, _panel)
	if _view == CREDITS:
		_paint_credits(ink, button)
		return
	_text(tr("Zvuk"), _at(24, 18, 300, 40), ink, 24, HORIZONTAL_ALIGNMENT_LEFT)
	# The sections scroll below the title; a row is drawn only where it is wholly visible.
	var bw := _body_rect.size.x / _scale
	var music_level: float = _model.volume if _model != null else 0.0
	var selected: String = _model.playlist_id if _model != null else "auto"
	_text_in_body(tr("Hudba"), _switch_label_rect("music_toggle"), ink, 20, HORIZONTAL_ALIGNMENT_LEFT)
	_button_in_body("music_toggle", button, ink, tr("Zapnuto") if _music_on() else tr("Vypnuto"), 18)
	_text_in_body(tr("Hlasitost hudby"), _row(0, 60, 300, 30), ink, 18, HORIZONTAL_ALIGNMENT_LEFT)
	_text_in_body(tr("%d %%") % roundi(music_level * 100), _row(bw - 120, 60, 120, 30), ink, 18, HORIZONTAL_ALIGNMENT_RIGHT)
	_rail_in_body("music_slider", ink, music_level)
	_text_in_body(tr("Herní zvuky"), _row(0, 148, 300, 30), ink, 18, HORIZONTAL_ALIGNMENT_LEFT)
	_text_in_body(tr("%d %%") % roundi(_sfx * 100), _row(bw - 120, 148, 120, 30), ink, 18, HORIZONTAL_ALIGNMENT_RIGHT)
	_rail_in_body("sfx_slider", ink, _sfx)
	_text_in_body(tr("Zvuky jízdy"), _switch_label_rect("drive_sounds_toggle"), ink, 20, HORIZONTAL_ALIGNMENT_LEFT)
	_button_in_body("drive_sounds_toggle", button, ink, tr("Zapnuto") if _drive_sounds else tr("Vypnuto"), 18)
	_text_in_body(tr("Zvuky okolí"), _switch_label_rect("ambient_sounds_toggle"), ink, 20, HORIZONTAL_ALIGNMENT_LEFT)
	_button_in_body("ambient_sounds_toggle", button, ink, tr("Zapnuto") if _ambient_sounds else tr("Vypnuto"), 18)
	_text_in_body(tr("Seznam skladeb"), _row(0, 342, bw, 30), ink, 18, HORIZONTAL_ALIGNMENT_LEFT)
	for id in MusicCatalog.playlist_ids():
		var chosen: bool = id == selected
		_button_in_body("playlist_%s" % id, ink if chosen else button, surface_color if chosen else ink, MusicCatalog.playlist_title(id), 16)
	_button_in_body("credits", button, ink, tr("Hudba a licence"), 18)
	# The close button is in the footer, always on screen.
	_button(_targets["close"], button, ink, tr("Zavřít"), 18)


## The label of a switch row takes what its button leaves free.
func _switch_label_rect(target: String) -> Rect2:
	var button: Rect2 = _targets[target]
	var left := _body_rect.position.x
	return Rect2(left, button.position.y, button.position.x - left - 12 * _scale, button.size.y)


func _text_in_body(label: String, rect: Rect2, color: Color, pixels: int, alignment: HorizontalAlignment) -> void:
	if _body_rect.encloses(rect): _text(label, rect, color, pixels, alignment)


func _button_in_body(target: String, fill: Color, ink: Color, label: String, pixels: int) -> void:
	var rect: Rect2 = _targets[target]
	if _body_rect.encloses(rect): _button(rect, fill, ink, label, pixels)


func _rail_in_body(target: String, ink: Color, ratio: float) -> void:
	var rect: Rect2 = _targets[target]
	if _body_rect.encloses(rect): _rail(rect, ink, ratio)


func _paint_credits(ink: Color, button: Color) -> void:
	_text(tr("Hudba a licence"), _at(24, 18, 400, 40), ink, 24, HORIZONTAL_ALIGNMENT_LEFT)
	var area: Rect2 = _targets["credits_area"]
	var y := area.position.y - _scroll
	for line in _credit_lines:
		var height: float = line.height
		if y >= area.position.y and y + height <= area.end.y:
			_text(line.text, Rect2(Vector2(area.position.x, y), Vector2(area.size.x, height)), ink, line.size, HORIZONTAL_ALIGNMENT_LEFT)
		y += height
	_button(_targets["back"], button, ink, tr("Back"), 18)  # cs "Zpět": navigation, not the toolbar Undo


func _rail(rect: Rect2, ink: Color, ratio: float) -> void:
	var y := rect.get_center().y
	var start := Vector2(rect.position.x + 12 * _scale, y)
	var end := Vector2(rect.end.x - 12 * _scale, y)
	var thumb := start.lerp(end, clampf(ratio, 0, 1))
	_surface.draw_line(start, end, Color(ink, 0.22), 4 * _scale, true)
	_surface.draw_line(start, thumb, ink, 4 * _scale, true)
	_surface.draw_circle(thumb, 9 * _scale, ink)


func _button(rect: Rect2, fill: Color, ink: Color, label: String, pixels: int) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(roundi(14 * _scale))
	_surface.draw_style_box(style, rect)
	_text(label, rect, ink, pixels, HORIZONTAL_ALIGNMENT_CENTER)


func _text(label: String, rect: Rect2, color: Color, pixels: int, alignment: HorizontalAlignment) -> void:
	var font := ThemeDB.fallback_font
	var font_size := roundi(pixels * _scale)
	var width := rect.size.x if rect.size.x > 0 else _panel.size.x
	font_size = mini(font_size, floori(font_size * width / maxf(1, font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)))
	var position := Vector2(rect.position.x, rect.get_center().y + font.get_ascent(font_size) * 0.5)
	_surface.draw_string(font, position, label, alignment, width, font_size, color)


## Seznam skladeb a licencí: nové skladby s autorem, licencí, odkazem a poznámkou o úpravě.
func _build_credits(width: float) -> void:
	if is_equal_approx(width, _credit_width): return
	_credit_width = width
	_credit_lines.clear()
	_credit_height = 0.0
	var font := ThemeDB.fallback_font
	_add_credit(tr("Původní skladby hry (8): projekt Vláčky, licence MIT z repozitáře."), 16, font, width)
	for entry in MusicCatalog.TRACKS:
		if not entry.has("source_url"): continue
		var heading: String = MusicCatalog.title_of(str(entry.get("id", "")))
		if entry.has("original_title") and str(entry.original_title) != heading: heading += " (%s)" % entry.original_title
		_add_credit(heading, 18, font, width)
		_add_credit(tr("Autor: %s · licence %s") % [entry.author, entry.license], 15, font, width)
		_add_credit(tr("Licence: %s") % entry.license_url, 14, font, width)
		_add_credit(tr("Zdroj: %s") % entry.source_url, 14, font, width)
		_add_credit(tr("Upraveno: převod do Ogg Vorbis a sjednocená hlasitost."), 14, font, width)
		_add_credit(" ", 10, font, width)
	_add_credit(tr("CC0 1.0: dílo je volné a uvedení autora se nevyžaduje."), 15, font, width)
	_add_credit(tr("CC BY 4.0: uveďte autora, název, odkaz na licenci a že dílo bylo upraveno."), 15, font, width)


func _add_credit(text: String, pixels: int, font: Font, width: float) -> void:
	var size := roundi(pixels * _scale)
	var line_height := size * 1.35
	for part in _wrap(text, font, size, width):
		_credit_lines.append({"text": part, "size": size, "height": line_height})
		_credit_height += line_height


func _wrap(text: String, font: Font, size: int, width: float) -> PackedStringArray:
	var lines := PackedStringArray()
	var line := ""
	for word in text.split(" "):
		var rest: String = word
		while font.get_string_size(rest, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width and rest.length() > 1:
			var cut := 1
			while cut < rest.length() and font.get_string_size(rest.substr(0, cut + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= width:
				cut += 1
			if not line.is_empty():
				lines.append(line)
				line = ""
			lines.append(rest.substr(0, cut))
			rest = rest.substr(cut)
		var candidate := rest if line.is_empty() else line + " " + rest
		if line.is_empty() or font.get_string_size(candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= width:
			line = candidate
		else:
			lines.append(line)
			line = rest
	lines.append(line)
	return lines
