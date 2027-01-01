extends CanvasLayer
## Modal input is handled here because touch-to-mouse emulation is disabled.
signal accepted
signal dismissed
## Emitted on the closed-to-open transition only, so owners can reset any
## pointer state the opening gesture may have left behind.
signal shown
## Asked before Android Back closes the panel; true swallows it.
var back_blocked: Callable
var opened := false
var _root: Control
var _panel: Panel
var _title: Label
var _message: Label
var _primary: Button
var _close: Button
var _pressed := -1
var _pointer := -2
var _dark := false


func _ready() -> void:
	layer = 30
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Texts arrive translated through tr() (step 2 part C); native
	# auto-translation stays off so nothing translates twice (also
	# the crash-report panel's surface).
	_root.auto_translate_mode = Control.AUTO_TRANSLATE_MODE_DISABLED
	add_child(_root)
	var shade := ColorRect.new()
	shade.color = Color(0.05, 0.1, 0.1, 0.4)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel = Panel.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_panel)
	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_panel.add_child(_title)
	_message = Label.new()
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_panel.add_child(_message)
	_primary = Button.new()
	_close = Button.new()
	for button in [_primary, _close]:
		button.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.focus_mode = Control.FOCUS_NONE
		_panel.add_child(button)
	get_viewport().size_changed.connect(_layout)
	_root.hide()
	set_dark(false)
	_layout()


## Current texts by their Czech source keys (the updater's and
## crash panel's messages): translated at display time and re-read
## on a language switch while the panel is open. The legacy string
## setter clears them: a directly set text is never re-translated.
var _message_key := ""
var _message_args: Array = []
var _primary_key := ""
var _close_key := ""
var _title_key := ""


func show_status(message: String, primary := "", close := "Zavřít", title := "Aktualizace Vláčků") -> void:
	_message_key = ""
	_message_args = []
	_primary_key = ""
	_close_key = ""
	_title_key = ""
	var was_open := opened
	opened = true
	_root.show()
	_title.text = title
	_message.text = message
	_primary.text = primary
	_primary.disabled = primary.is_empty()
	_primary.visible = not primary.is_empty()
	_close.text = close
	_layout()
	if not was_open: shown.emit()


## A status by its Czech source keys (see _message_key): the
## template is translated first, then formatted with args.
func show_status_key(message_key: String, args: Array = [], primary_key: String = "",
		close_key: String = "Zavřít", title_key: String = "Aktualizace Vláčků") -> void:
	_message_key = message_key
	_message_args = args
	_primary_key = primary_key
	_close_key = close_key
	_title_key = title_key
	var was_open := opened
	opened = true
	_root.show()
	_title.text = tr(_title_key)
	_close.text = tr(_close_key)
	_apply_status()
	_layout()
	if not was_open: shown.emit()


func _apply_status() -> void:
	var message := tr(_message_key)
	if not _message_args.is_empty(): message = message % _message_args
	_message.text = message
	_primary.text = tr(_primary_key) if not _primary_key.is_empty() else ""
	_primary.disabled = _primary_key.is_empty()
	_primary.visible = not _primary_key.is_empty()


## Re-reads the shown texts in the current locale (Main calls this
## on a live language switch, open panel included); visibility and
## layout stay as they are.
func refresh_texts() -> void:
	if _message_key.is_empty(): return
	_title.text = tr(_title_key)
	_close.text = tr(_close_key)
	_apply_status()
	_layout()


func hide_panel() -> void:
	opened = false
	_pressed = -1
	_pointer = -2
	_root.hide()


## One step of Android Back: the same as the close button, unless blocked.
func go_back() -> void:
	if not (back_blocked.is_valid() and back_blocked.call()): dismissed.emit()


func set_dark(dark: bool) -> void:
	_dark = dark
	var surface := StyleBoxFlat.new()
	surface.bg_color = Color("303d3d") if dark else Color("f2e8ce")
	surface.set_corner_radius_all(18)
	_panel.add_theme_stylebox_override("panel", surface)
	var ink := Color("dce5d2") if dark else Color("4d6343")
	for label in [_title, _message]: label.add_theme_color_override("font_color", ink)
	for button in [_primary, _close]:
		var style: StyleBoxFlat = surface.duplicate()
		style.bg_color = Color("46594d") if dark else Color("d5e3b6")
		button.add_theme_stylebox_override("normal", style)
		button.add_theme_color_override("font_color", ink)


func _layout() -> void:
	var viewport := get_viewport().get_visible_rect().size
	var scale := maxf(1, viewport.x / maxf(1, get_window().size.x))
	var size := Vector2(minf(440, viewport.x / scale - 24), minf(300, viewport.y / scale - 24)) * scale
	_panel.position = (viewport - size) * 0.5
	_panel.size = size
	_title.position = Vector2(12, 14) * scale
	_title.size = Vector2(size.x - 24 * scale, 32 * scale)
	_title.add_theme_font_size_override("font_size", roundi(20 * scale))
	_message.position = Vector2(16, 48) * scale
	_message.size = Vector2(size.x - 32 * scale, size.y - 126 * scale)
	_message.add_theme_font_size_override("font_size", roundi(16 * scale))
	var width := (size.x - 40 * scale) * 0.5
	for i in 2:
		var button: Button = _close if i == 0 else _primary
		button.position = Vector2(16 * scale + i * (width + 8 * scale), size.y - 64 * scale)
		button.size = Vector2(width, 48 * scale)
		button.add_theme_font_size_override("font_size", roundi(16 * scale))


func _input(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		if opened: get_viewport().set_input_as_handled()
		return
	if not opened: return
	if event is InputEventKey:
		get_viewport().set_input_as_handled()
		if event.pressed and not event.echo and event.keycode == KEY_ESCAPE: dismissed.emit()
		return
	if event is InputEventMouseMotion or event is InputEventScreenDrag:
		get_viewport().set_input_as_handled()
		return
	if not (event is InputEventMouseButton or event is InputEventScreenTouch): return
	get_viewport().set_input_as_handled()
	if event is InputEventMouseButton and event.button_index != MOUSE_BUTTON_LEFT: return
	var pointer: int = event.index if event is InputEventScreenTouch else -1
	if event.pressed:
		if _pointer == pointer:
			_pressed = -1
			_pointer = -2
		elif _pointer != -2:
			_pressed = -1
			return
		_pointer = pointer
		_pressed = _at(event.position)
	elif pointer == _pointer:
		var action := _pressed
		_pressed = -1
		_pointer = -2
		if event is InputEventScreenTouch and event.canceled: return
		if action != _at(event.position): return
		if action == 0: dismissed.emit()
		elif action == 1: accepted.emit()


func _at(point: Vector2) -> int:
	if _close.get_global_rect().has_point(point): return 0
	if _primary.visible and not _primary.disabled and _primary.get_global_rect().has_point(point): return 1
	return -1


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		_pressed = -1
		_pointer = -2
