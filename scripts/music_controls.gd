extends Control
## Screen-sized music popover; mouse/touch use the world's common pointer owner.
const Icons := preload("res://scripts/ui/icons.gd")
const HIDE_SECONDS := 5.0
signal enabled_requested(value: bool)
signal volume_requested(value: float)
signal next_requested
var model: Node
var toolbar: CanvasLayer
var opened := false
var dark := false
var ui_scale := 1.0
var _pressed := ""
var _hovering := false
var _inside := false
var _tip := false
var _hide_timer := Timer.new()
var _hover_timer := Timer.new()


func _ready() -> void:
	# Every text goes through tr() by hand (step 2 part C); native
	# auto-translation stays off so nothing translates twice.
	auto_translate_mode = Control.AUTO_TRANSLATE_MODE_DISABLED
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 2
	_hide_timer.one_shot = true
	_hide_timer.wait_time = HIDE_SECONDS
	_hide_timer.timeout.connect(dismiss)
	add_child(_hide_timer)
	_hover_timer.one_shot = true
	_hover_timer.wait_time = 0.45
	_hover_timer.timeout.connect(func():
		if _hovering and not opened and not toolbar.picker_open() and not toolbar.reset_pending:
			_tip = true
			present(false))
	add_child(_hover_timer)
	hide()


func present(full := true) -> void:
	opened = full
	_tip = not full
	modulate.a = 1
	show()
	layout()
	_hide_timer.start()
	queue_redraw()


func dismiss() -> void:
	opened = false
	_tip = false
	_pressed = ""
	_hide_timer.stop()
	_hover_timer.stop()
	hide()
	if toolbar != null: toolbar.set_tool(toolbar._tool)


func layout() -> void:
	ui_scale = toolbar._ui_scale
	var viewport := get_viewport_rect().size
	var anchor: Rect2 = toolbar._music.get_global_rect()
	size = Vector2(minf(300 * ui_scale, viewport.x - 16 * ui_scale), (188 if opened else 52) * ui_scale)
	position = Vector2(clampf(anchor.end.x - size.x, 8 * ui_scale, viewport.x - size.x - 8 * ui_scale), minf(anchor.end.y + 8 * ui_scale, viewport.y - size.y - 8 * ui_scale))
	queue_redraw()


func contains(point: Vector2) -> bool:
	return opened and is_visible_in_tree() and get_global_rect().has_point(point)


func hover_at(point: Vector2, allowed := true) -> void:
	var hover: bool = allowed and toolbar._music.get_global_rect().has_point(point)
	if hover and not _hovering and not opened: _hover_timer.start()
	elif not hover: _hover_timer.stop()
	_hovering = hover
	var inside := allowed and contains(point)
	if inside:
		_hide_timer.stop()
	elif _inside and _pressed.is_empty() and is_visible_in_tree(): _hide_timer.start()
	_inside = inside


func slider_rect() -> Rect2:
	return Rect2(Vector2(16, 76) * ui_scale, Vector2(size.x - 32 * ui_scale, 44 * ui_scale))


func button_rect(next: bool) -> Rect2:
	var width := (size.x - 40 * ui_scale) * 0.5
	return Rect2(Vector2(16 * ui_scale + (width + 8 * ui_scale if next else 0), size.y - 60 * ui_scale), Vector2(width, 44 * ui_scale))


func begin_interaction(point: Vector2) -> bool:
	if not contains(point): return false
	_hide_timer.stop()
	var local := point - global_position
	_pressed = "volume" if slider_rect().has_point(local) else ("next" if button_rect(true).has_point(local) else ("mute" if button_rect(false).has_point(local) else "panel"))
	if _pressed == "volume": _slide(point)
	queue_redraw()
	return true


func move_interaction(point: Vector2) -> void:
	if _pressed == "volume": _slide(point)
	elif _pressed == "mute" and not button_rect(false).has_point(point - global_position): _pressed = "panel"
	elif _pressed == "next" and not button_rect(true).has_point(point - global_position): _pressed = "panel"


func end_interaction(point: Vector2) -> void:
	if _pressed == "volume": _slide(point)
	elif _pressed == "mute" and button_rect(false).has_point(point - global_position): enabled_requested.emit(not (model.enabled and model.volume > 0))
	elif _pressed == "next" and button_rect(true).has_point(point - global_position): next_requested.emit()
	cancel_interaction()


func cancel_interaction() -> void:
	_pressed = ""
	if is_visible_in_tree() and not _inside: _hide_timer.start()
	queue_redraw()


func _slide(point: Vector2) -> void:
	var rail := slider_rect()
	volume_requested.emit(clampf((point.x - global_position.x - rail.position.x) / rail.size.x, 0, 1))


## Re-reads the popover texts in the current locale (the toolbar
## calls this on a live language switch).
func refresh_texts() -> void:
	queue_redraw()


func _draw() -> void:
	if model == null: return
	var ink := Color("dce5d2") if dark else Color("4d6343")
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color("303d3d") if dark else Color("fff6df")
	plate.set_corner_radius_all(roundi(16 * ui_scale))
	draw_style_box(plate, Rect2(Vector2.ZERO, size))
	# The name only: the shuffled list has no meaningful position to count.
	var title: String = model.current_title() if not model.current_title().is_empty() else tr("Hudba")
	if not opened:
		_text(title, Rect2(Vector2(12, 0) * ui_scale, size - Vector2(24, 0) * ui_scale), ink, 16)
		return
	_text(title, Rect2(Vector2(16, 8) * ui_scale, Vector2(size.x - 32 * ui_scale, 36 * ui_scale)), ink, 18, HORIZONTAL_ALIGNMENT_LEFT)
	_text(tr("Hlasitost hudby"), Rect2(Vector2(16, 44) * ui_scale, Vector2(180, 32) * ui_scale), ink, 16, HORIZONTAL_ALIGNMENT_LEFT)
	_text(tr("%d %%") % roundi(model.volume * 100), Rect2(Vector2(size.x - 80 * ui_scale, 44 * ui_scale), Vector2(64, 32) * ui_scale), ink, 16, HORIZONTAL_ALIGNMENT_RIGHT)
	var rail := slider_rect()
	var start := Vector2(rail.position.x, rail.get_center().y)
	var end := Vector2(rail.end.x, start.y)
	var thumb := start.lerp(end, model.volume)
	draw_line(start, end, Color(ink, 0.22), 4 * ui_scale, true)
	draw_line(start, thumb, ink, 4 * ui_scale, true)
	draw_circle(thumb, 7 * ui_scale, ink)
	for next in [false, true]:
		var rect := button_rect(next)
		var button: StyleBoxFlat = plate.duplicate()
		button.bg_color = Color("46594d") if dark else Color("d5e3b6")
		draw_style_box(button, rect)
		var icon := Icons.PLAY if next else (Icons.MUSIC_OFF if model.enabled and model.volume > 0 else Icons.MUSIC)
		Icons.draw_icon(self, icon, Rect2(rect.position + Vector2(8, 11) * ui_scale, Vector2.ONE * 22 * ui_scale), ink)
		_text(tr("Další") if next else (tr("Ztišit") if model.enabled and model.volume > 0 else tr("Zapnout")), Rect2(rect.position + Vector2(30, 0) * ui_scale, rect.size - Vector2(34, 0) * ui_scale), ink, 16)


func _text(label: String, rect: Rect2, color: Color, pixels: int, alignment := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	var font := ThemeDB.fallback_font
	var font_size := roundi(pixels * ui_scale)
	font_size = mini(font_size, floori(font_size * rect.size.x / maxf(1, font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)))
	draw_string(font, Vector2(rect.position.x, rect.get_center().y + font.get_ascent(font_size) * 0.5), label, alignment, rect.size.x, font_size, color)
