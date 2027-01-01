extends Control
var dark := false
## Temporary camera HUD; mouse and touch are routed by the world's shared input.

signal zoom_requested(value: float)
signal reset_requested

const MIN_ZOOM := 0.4
const MAX_ZOOM := 2.5
const HIDE_DELAY := 3.0
const FADE_TIME := 0.25

var value := 1.0
var ui_scale := 1.0
var _pressed := false
var _dragging := false
var _reset_pressed := false
var _gesture_active := false
var _press_origin := Vector2.ZERO
var _hide_timer := Timer.new()
var _fade: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hide_timer.one_shot = true
	_hide_timer.wait_time = HIDE_DELAY
	_hide_timer.timeout.connect(_fade_out)
	add_child(_hide_timer)
	hide()


func present(zoom: float) -> void:
	value = clampf(zoom, MIN_ZOOM, MAX_ZOOM)
	if _fade != null: _fade.kill()
	modulate.a = 1.0
	show()
	_hide_timer.stop()
	if not _pressed and not _gesture_active: _hide_timer.start()
	queue_redraw()


func set_gesture_active(active: bool) -> void:
	_gesture_active = active
	if active:
		_hide_timer.stop()
		if is_visible_in_tree(): present(value)
	elif is_visible_in_tree() and not _pressed:
		_hide_timer.start()


func dismiss() -> void:
	_hide_timer.stop()
	if _fade != null: _fade.kill()
	hide()


func contains(point: Vector2) -> bool:
	return is_visible_in_tree() and get_global_rect().has_point(point)


func slider_rect() -> Rect2:
	return Rect2(Vector2(68, 8) * ui_scale, Vector2(size.x - 156 * ui_scale, 40 * ui_scale))


func reset_rect() -> Rect2:
	return Rect2(Vector2(size.x - 80 * ui_scale, 6 * ui_scale), Vector2(74, 44) * ui_scale)


func begin_interaction(point: Vector2) -> bool:
	if not contains(point): return false
	_pressed = true
	_press_origin = point
	var local := point - global_position
	_reset_pressed = reset_rect().has_point(local)
	_dragging = not _reset_pressed and slider_rect().grow(6 * ui_scale).has_point(local)
	present(value)
	if _dragging: _slide(point)
	return true


func move_interaction(point: Vector2) -> void:
	if not _pressed: return
	if point.distance_to(_press_origin) > 24 * ui_scale: _reset_pressed = false
	if _dragging: _slide(point)
	queue_redraw()


func end_interaction(point: Vector2) -> void:
	if not _pressed: return
	if _dragging: _slide(point)
	if _reset_pressed and reset_rect().has_point(point - global_position):
		reset_requested.emit()
	cancel_interaction()


func cancel_interaction() -> void:
	var was_pressed := _pressed
	_pressed = false
	_dragging = false
	_reset_pressed = false
	if was_pressed and is_visible_in_tree() and not _gesture_active: _hide_timer.start()
	queue_redraw()


func _slide(point: Vector2) -> void:
	var rail := slider_rect()
	var fraction := clampf((point.x - global_position.x - rail.position.x) / rail.size.x, 0, 1)
	zoom_requested.emit(lerpf(MIN_ZOOM, MAX_ZOOM, fraction))


func _fade_out() -> void:
	if _pressed or _gesture_active: return
	_fade = create_tween()
	_fade.tween_property(self, "modulate:a", 0.0, FADE_TIME)
	_fade.tween_callback(hide)


func _draw() -> void:
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color(0.15, 0.2, 0.2, 0.88) if dark else Color(1.0, 0.97, 0.89, 0.74)
	plate.set_corner_radius_all(roundi(16 * ui_scale))
	plate.set_border_width_all(maxi(1, roundi(ui_scale)))
	plate.border_color = Color(0.35, 0.46, 0.30, 0.16)
	draw_style_box(plate, Rect2(Vector2.ZERO, size))
	var ink := Color("dce5d2") if dark else Color("4d6343")
	var rail := slider_rect()
	var start := Vector2(rail.position.x, size.y * 0.5)
	var end := Vector2(rail.end.x, start.y)
	var fraction := inverse_lerp(MIN_ZOOM, MAX_ZOOM, value)
	var thumb := start.lerp(end, fraction)
	draw_line(start, end, Color(ink, 0.22), 4 * ui_scale, true)
	draw_line(start, thumb, Color(ink, 0.75), 4 * ui_scale, true)
	var normal := start.lerp(end, inverse_lerp(MIN_ZOOM, MAX_ZOOM, 1.0))
	draw_line(normal + Vector2(0, -6) * ui_scale, normal + Vector2(0, 6) * ui_scale, Color(ink, 0.45), 1.5 * ui_scale, true)
	draw_circle(thumb + Vector2(0, 1) * ui_scale, 7 * ui_scale, Color(0, 0, 0, 0.12))
	draw_circle(thumb, 6 * ui_scale, Color("8fa98b") if dark else Color("fff9e9"))
	draw_arc(thumb, 6 * ui_scale, 0, TAU, 24, ink, 1.5 * ui_scale, true)
	var reset_plate := StyleBoxFlat.new()
	reset_plate.bg_color = Color(ink, 0.3 if _reset_pressed else 0.12)
	reset_plate.set_corner_radius_all(roundi(12 * ui_scale))
	draw_style_box(reset_plate, reset_rect())
	_text(tr("%d %%") % roundi(value * 100), Rect2(Vector2(6, 0) * ui_scale, Vector2(56 * ui_scale, size.y)), ink)
	_text("100 %", reset_rect(), ink)


func _text(label: String, rect: Rect2, color: Color) -> void:
	var font := ThemeDB.fallback_font
	var font_size := roundi(16 * ui_scale)
	var extent := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var baseline := rect.get_center() - extent * 0.5 + Vector2(0, font.get_ascent(font_size))
	draw_string(font, baseline, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
