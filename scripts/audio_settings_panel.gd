extends CanvasLayer
## Rodičovský panel „Zvuk“: hudba, hlasitosti, seznam skladeb a licence. Modální jako aktualizace:
## vstup řeší tento uzel dřív než hra, takže se dotyky nedostanou ke stavění a emulace myši zůstává vypnutá.
const MusicCatalog := preload("res://scripts/music_catalog.gd")
const MAIN := 0
const CREDITS := 1
signal enabled_requested(value: bool)
signal music_volume_requested(value: float)
signal sfx_volume_requested(value: float)
signal playlist_requested(id: String)
## Konec gesta (posuvník, přepnutí): nastavení se teprve tehdy uloží.
signal gesture_ended
signal closed

var opened := false
var _view := MAIN
var _model: Node
var _sfx := 1.0
var _scale := 1.0
var _dark := false
var _surface: Control
var _panel := Rect2()
var _targets: Dictionary = {}
var _pressed := ""
var _pointer := -2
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
	add_child(_surface)
	_surface.draw.connect(_paint)
	get_viewport().size_changed.connect(_relayout)
	_surface.hide()
	set_dark(false)


func open(model: Node, sfx_volume: float, ui_scale := 1.0) -> void:
	_model = model
	_sfx = sfx_volume
	_scale = ui_scale
	_view = MAIN
	_scroll = 0.0
	opened = true
	_surface.show()
	_relayout()


func close() -> void:
	if not opened: return
	opened = false
	_pressed = ""
	_pointer = -2
	_surface.hide()
	closed.emit()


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
	if not opened: return
	if event is InputEventKey:
		get_viewport().set_input_as_handled()
		if event.pressed and event.keycode == KEY_ESCAPE:
			if _view == CREDITS: _show_main()
			else: close()
		return
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		get_viewport().set_input_as_handled()
		if event.pressed and _view == CREDITS:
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
		_begin(event.position)
	elif pointer == _pointer:
		var canceled: bool = event is InputEventScreenTouch and event.canceled
		_pointer = -2
		_end(event.position, not canceled)


func _begin(point: Vector2) -> void:
	_pressed = _hit(point)
	if _pressed.ends_with("_slider"): _slide(_pressed, point)
	elif _pressed == "credits_area":
		_drag_y = point.y
		_drag_scroll = _scroll


func _move(point: Vector2) -> void:
	if _pressed.ends_with("_slider"): _slide(_pressed, point)
	elif _pressed == "credits_area": _scroll_to(_drag_scroll + _drag_y - point.y)


func _end(point: Vector2, valid: bool) -> void:
	var pressed := _pressed
	_pressed = ""
	if pressed.ends_with("_slider"):
		gesture_ended.emit()
	elif pressed.is_empty() or pressed == "credits_area" or not valid:
		return
	elif _hit(point) == pressed:
		_activate(pressed)


func _hit(point: Vector2) -> String:
	for name in _targets:
		if (_targets[name] as Rect2).has_point(point): return name
	return ""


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
	elif name.begins_with("playlist_"):
		playlist_requested.emit(name.trim_prefix("playlist_"))
		gesture_ended.emit()
	_surface.queue_redraw()


func _show_main() -> void:
	_view = MAIN
	_relayout()


func _music_on() -> bool:
	return _model != null and _model.enabled and _model.volume > 0


func _scroll_to(value: float) -> void:
	var area: Rect2 = _targets.get("credits_area", Rect2())
	_scroll = clampf(value, 0.0, maxf(0.0, _credit_height - area.size.y))
	_surface.queue_redraw()


func _relayout() -> void:
	var viewport := get_viewport().get_visible_rect().size
	var s := _scale
	var width := minf(560.0 * s, viewport.x - 32.0 * s)
	var height := minf(600.0 * s, viewport.y - 32.0 * s)
	_panel = Rect2((viewport - Vector2(width, height)) * 0.5, Vector2(width, height))
	_targets.clear()
	if _view == CREDITS:
		_targets["credits_area"] = _at(24, 74, width / s - 48, height / s - 150)
		_targets["back"] = _at(width / s - 204, height / s - 64, 180, 48)
		_build_credits(_targets["credits_area"].size.x)
	else:
		_targets["music_toggle"] = _at(width / s - 214, 70, 190, 44)
		_targets["music_slider"] = _at(24, 164, width / s - 48, 46)
		_targets["sfx_slider"] = _at(24, 252, width / s - 48, 46)
		var ids: Array = MusicCatalog.playlist_ids()
		var columns := 4.0
		var cell := (width / s - 48 - 10 * (columns - 1)) / columns
		for index in ids.size():
			var row := index / 4
			var column := index % 4
			_targets["playlist_%s" % ids[index]] = _at(24 + column * (cell + 10), 346 + row * 54, cell, 44)
		_targets["credits"] = _at(24, 462, width / s - 48, 48)
		_targets["close"] = _at(width / s - 204, height / s - 64, 180, 48)
	_surface.queue_redraw()


## Rectangle in panel units (scaled) relative to the panel's top left corner.
func _at(x: float, y: float, w: float, h: float) -> Rect2:
	return Rect2(_panel.position + Vector2(x, y) * _scale, Vector2(w, h) * _scale)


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
	_text("Zvuk", _at(24, 18, 300, 40), ink, 24, HORIZONTAL_ALIGNMENT_LEFT)
	_text("Hudba", _at(24, 70, 240, 44), ink, 20, HORIZONTAL_ALIGNMENT_LEFT)
	var on := _music_on()
	_button(_targets["music_toggle"], button, ink, "Zapnuto" if on else "Vypnuto", 18)
	_text("Hlasitost hudby", _at(24, 130, 300, 30), ink, 18, HORIZONTAL_ALIGNMENT_LEFT)
	var right := _panel.size.x / _scale
	var music_level: float = _model.volume if _model != null else 0.0
	_text("%d %%" % roundi(music_level * 100), _at(right - 144, 130, 120, 30), ink, 18, HORIZONTAL_ALIGNMENT_RIGHT)
	_rail(_targets["music_slider"], ink, music_level)
	_text("Herní zvuky", _at(24, 218, 300, 30), ink, 18, HORIZONTAL_ALIGNMENT_LEFT)
	_text("%d %%" % roundi(_sfx * 100), _at(right - 144, 218, 120, 30), ink, 18, HORIZONTAL_ALIGNMENT_RIGHT)
	_rail(_targets["sfx_slider"], ink, _sfx)
	_text("Seznam skladeb", _at(24, 316, 400, 30), ink, 18, HORIZONTAL_ALIGNMENT_LEFT)
	var selected: String = _model.playlist_id if _model != null else "auto"
	for id in MusicCatalog.playlist_ids():
		var rect: Rect2 = _targets["playlist_%s" % id]
		var chosen: bool = id == selected
		_button(rect, ink if chosen else button, surface_color if chosen else ink, MusicCatalog.playlist_title(id), 16)
	_button(_targets["credits"], button, ink, "Hudba a licence", 18)
	_button(_targets["close"], button, ink, "Zavřít", 18)


func _paint_credits(ink: Color, button: Color) -> void:
	_text("Hudba a licence", _at(24, 18, 400, 40), ink, 24, HORIZONTAL_ALIGNMENT_LEFT)
	var area: Rect2 = _targets["credits_area"]
	var y := area.position.y - _scroll
	for line in _credit_lines:
		var height: float = line.height
		if y >= area.position.y and y + height <= area.end.y:
			_text(line.text, Rect2(Vector2(area.position.x, y), Vector2(area.size.x, height)), ink, line.size, HORIZONTAL_ALIGNMENT_LEFT)
		y += height
	_button(_targets["back"], button, ink, "Zpět", 18)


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
	_add_credit("Původní skladby hry (8): projekt Vláčky, licence MIT z repozitáře.", 16, font, width)
	for entry in MusicCatalog.TRACKS:
		if not entry.has("source_url"): continue
		var heading: String = entry.title
		if entry.has("original_title"): heading += " (%s)" % entry.original_title
		_add_credit(heading, 18, font, width)
		_add_credit("Autor: %s · licence %s" % [entry.author, entry.license], 15, font, width)
		_add_credit("Licence: %s" % entry.license_url, 14, font, width)
		_add_credit("Zdroj: %s" % entry.source_url, 14, font, width)
		_add_credit("Upraveno: převod do Ogg Vorbis a sjednocená hlasitost.", 14, font, width)
		_add_credit(" ", 10, font, width)
	_add_credit("CC0 1.0: dílo je volné a uvedení autora se nevyžaduje.", 15, font, width)
	_add_credit("CC BY 4.0: uveďte autora, název, odkaz na licenci a že dílo bylo upraveno.", 15, font, width)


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
