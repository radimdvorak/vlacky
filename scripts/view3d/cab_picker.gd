extends Control
const RoadKind := preload("res://scripts/road_kind.gd")
## One lightweight popover over the 3D picture; thumbnails reuse the 2D toys.
## Touch is owned explicitly because the game disables emulated mouse input.
const Icons := preload("res://scripts/ui/icons.gd")
const CarArt := preload("res://scripts/road_car_art.gd")
const BusArt := preload("res://scripts/bus_art.gd")
const BoatArt := preload("res://scripts/boat_art.gd")
const CharacterArt := preload("res://scripts/character_art.gd")
const PersonLookAssign := preload("res://scripts/person_look_assign.gd")
## Vehicles the picker offers; every other non-crate payload is a figure.
const VEHICLE_KINDS := ["car", "bus", RoadKind.TRUCK, "locomotive", "boat", "wagon"]
const FIGURE_NAMES := {"person": "Postavička", "cat": "Kočka", "dog": "Pes", "turtle": "Želva", "deer": "Srna", "rabbit": "Králík", "snowman": "Sněhošlápek"}
signal toggle_requested
signal selected(vehicle_id: int)
signal opened_changed(value: bool)
signal drive_requested(vehicle_id: int, action: String)
var opened := false
var dark := false
var _subject := -1
var _selector := ToyButton.new()
var _drive := ToyButton.new()
var _drive_id := 0
var _drive_action := ""
var _drive_press := {}
var _panel := PanelContainer.new()
var _scroll := ScrollContainer.new()
var _grid := GridContainer.new()
var _close := Button.new()
var _title := Label.new()
var _plate := StyleBoxFlat.new()
var _buttons: Dictionary = {}
var _members: Array = []
var _scale := 1.0
var _viewport_size := Vector2.ZERO
var _anchor := Rect2()
var _pointer := -2
var _pressed: Button
var _start := Vector2.ZERO
var _scroll_start := 0
var _scrolling := false
var _started_in_scroll := false
var _bar_drag := false


func _ready() -> void:
	# Every text here goes through tr() by hand (step 2 part A) and is
	# re-read by refresh_texts() on a language switch; native
	# auto-translation stays off so nothing translates twice.
	auto_translate_mode = Control.AUTO_TRANSLATE_MODE_DISABLED
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visibility_layer = 2
	_selector.dropdown = true
	# The selector lives inside the bottom pill capsule (landscape
	# chevron end, cab right half): the backdrop owns its surface.
	_selector.plate_visible = false
	_selector.tooltip_text = tr("Vybrat, koho sledovat")
	_selector.pressed.connect(func(): toggle_requested.emit())
	add_child(_selector)
	_drive.icon_name = Icons.PLAY
	_drive.focus_mode = Control.FOCUS_NONE
	add_child(_drive)
	_drive.hide()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visibility_layer = 2
	_panel.add_theme_stylebox_override("panel", _plate)
	add_child(_panel)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(column)
	var header := HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(header)
	_title.text = tr("Vybrat, koho sledovat")
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.visibility_layer = 2
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title)
	_close.text = "×"
	_close.tooltip_text = tr("Zavřít výběr")
	_close.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_close.visibility_layer = 2
	_close.pressed.connect(close)
	header.add_child(_close)
	_scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll.visibility_layer = 2
	_scroll.get_v_scroll_bar().visibility_layer = 2
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_scroll)
	_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grid.visibility_layer = 2
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_grid)
	_panel.hide()
	hide()


func sync(poses: Array, subject: int, dark_theme: bool, christmas := false) -> void:
	var vehicles := poses.filter(func(pose): return pose.kind in ["car", "bus", RoadKind.TRUCK, "locomotive", "boat"])
	var rank := {"car": 0, "bus": 1, RoadKind.TRUCK: 2, "locomotive": 3, "boat": 4}
	vehicles.sort_custom(func(a, b): return a.id < b.id if a.kind == b.kind else rank[a.kind] < rank[b.kind])
	# Figures follow the vehicles and boats, grouped by kind so the row stays calm.
	var figures := poses.filter(func(pose): return _is_figure(pose))
	figures.sort_custom(func(a, b):
		var a_rank: int = CharacterArt.KINDS.find(a.kind)
		var b_rank: int = CharacterArt.KINDS.find(b.kind)
		if a_rank < 0: a_rank = CharacterArt.KINDS.size()
		if b_rank < 0: b_rank = CharacterArt.KINDS.size()
		return a.id < b.id if a_rank == b_rank else a_rank < b_rank)
	var choices: Array = vehicles + figures
	var members: Array = []
	for pose in choices: members.append([pose.id, pose.kind, pose.color, int(pose.get("look")) if _is_figure(pose) else 0, christmas])
	if members == _members and subject == _subject and dark == dark_theme: return
	_subject = subject
	dark = dark_theme
	if members != _members:
		_members = members
		for button in _buttons.values():
			_grid.remove_child(button)
			button.queue_free()
		_buttons.clear()
		for pose in choices:
			var button := ToyButton.new()
			button.vehicle_kind = pose.kind
			button.vehicle_color = pose.color
			button.figure_look = PersonLookAssign.display_look(int(pose.get("look")) if _is_figure(pose) else 0)
			button.figure_christmas = christmas
			button.is_figure = _is_figure(pose)
			button.tooltip_text = _kind_tooltip(pose.kind, button.is_figure)
			button.pressed.connect(_choose.bind(pose.id))
			_grid.add_child(button)
			_buttons[pose.id] = button
	_selector.vehicle_kind = ""
	_selector.is_figure = false
	_selector.figure_look = 0
	_selector.figure_christmas = christmas
	for pose in choices:
		var button: ToyButton = _buttons[pose.id]
		button.chosen = pose.id == subject
		button.dark = dark
		button.figure_look = PersonLookAssign.display_look(int(pose.get("look")) if _is_figure(pose) else 0)
		button.figure_christmas = christmas
		button.queue_redraw()
		if pose.id == subject:
			_selector.vehicle_kind = pose.kind
			_selector.vehicle_color = pose.color
			_selector.figure_look = button.figure_look
			_selector.figure_christmas = christmas
			_selector.is_figure = _is_figure(pose)
	_selector.dark = dark
	_selector.queue_redraw()
	_plate.bg_color = Color("303d3d") if dark else Color("fff6df")
	_title.add_theme_color_override("font_color", Color("dce5d2") if dark else Color("4d6343"))
	if choices.is_empty(): close()
	layout(_viewport_size, _anchor, _scale, _panel_top_limit)


## The tooltip of one picker entry by its kind: figure kinds read
## through FIGURE_NAMES, vehicles through their own names (the car
## uses the "Car" key, like the toolbar's car tool).
func _kind_tooltip(kind: String, is_figure: bool) -> String:
	if is_figure: return tr(FIGURE_NAMES.get(kind, "Postavička"))
	return tr({"car": "Car", "bus": "Autobus", RoadKind.TRUCK: "Náklaďák", "locomotive": "Lokomotiva", "boat": "Plachetnice"}[kind])


## Re-reads every text of the picker in the current locale (called by
## ViewMode on a live language switch, also while the panel is open):
## sync() alone would keep the tooltips it built in the old language.
func refresh_texts() -> void:
	_selector.tooltip_text = tr("Vybrat, koho sledovat")
	_title.text = tr("Vybrat, koho sledovat")
	_close.tooltip_text = tr("Zavřít výběr")
	for button in _buttons.values():
		button.tooltip_text = _kind_tooltip(button.vehicle_kind, button.is_figure)
	if _drive.visible:
		_drive.tooltip_text = tr("Rozjet vybrané vozidlo" if _drive_action == "depart" else "Zastavit vybrané vozidlo")


static func _is_figure(pose) -> bool:
	return not pose.kind.is_empty() and pose.kind != "crate" and not pose.kind in VEHICLE_KINDS


func has_choices() -> bool:
	return not _buttons.is_empty()


func sync_drive(vehicle_id: int, action: String, dark_theme: bool) -> bool:
	var shown := vehicle_id != 0 and not action.is_empty()
	var layout_changed := _drive.visible != shown
	if _drive_id != vehicle_id or _drive_action != action or _drive.dark != dark_theme:
		_drive_id = vehicle_id
		_drive_action = action
		_drive.icon_name = Icons.PLAY if action == "depart" else Icons.STOP
		_drive.tooltip_text = tr("Rozjet vybrané vozidlo" if action == "depart" else "Zastavit vybrané vozidlo")
		_drive.dark = dark_theme
		_drive.queue_redraw()
	_drive.visible = shown
	return layout_changed


func has_drive() -> bool:
	return _drive.visible


func _choose(vehicle_id: int) -> void:
	selected.emit(vehicle_id)


func open() -> void:
	if not has_choices(): return
	opened = true
	_panel.show()
	_selector.expanded = true
	_selector.queue_redraw()
	opened_changed.emit(true)
	_reveal_subject.call_deferred()


func _reveal_subject() -> void:
	# Containers lay out their children after a changed vehicle list.
	await get_tree().process_frame
	if not opened: return
	for button in _buttons.values():
		if button.chosen:
			_scroll.ensure_control_visible(button)
			button.grab_focus()
			return
	if not _buttons.is_empty(): _buttons.values()[0].grab_focus()


func close() -> void:
	_cancel_pointer()
	if not opened: return
	opened = false
	_panel.hide()
	_selector.expanded = false
	_selector.queue_redraw()
	opened_changed.emit(false)


## `panel_top_limit` is the Y the shelf must clear (the top of the
## wrapped upper HUD row on very narrow phones); -1 anchors above
## the selector itself. Stored so `sync()` re-layouts identically.
var _panel_top_limit := -1.0


func layout(viewport_size: Vector2, anchor: Rect2, ui_scale: float, panel_top_limit := -1.0, below_anchor := false) -> void:
	_viewport_size = viewport_size
	size = viewport_size
	_anchor = anchor
	_scale = ui_scale
	_panel_top_limit = panel_top_limit
	_selector.position = anchor.position
	_selector.size = anchor.size
	_drive.position = Vector2(anchor.end.x + 12 * ui_scale, anchor.position.y)
	_drive.size = Vector2(anchor.size.y, anchor.size.y)
	var width := minf(440 * ui_scale, viewport_size.x - 24 * ui_scale)
	_grid.columns = maxi(1, mini(4, floori((width - 32 * ui_scale) / (96 * ui_scale))))
	var rows := ceili(float(maxi(1, _buttons.size())) / _grid.columns)
	var limit_y := anchor.position.y if panel_top_limit < 0.0 else panel_top_limit
	# Free Drive moves the pill to the top-left; its shelf then opens below
	# that row instead of above an anchor at the screen bottom.
	var height := minf((64 + rows * 84) * ui_scale, minf(300 * ui_scale, (viewport_size.y - anchor.end.y - 24 * ui_scale) if below_anchor else (limit_y - 84 * ui_scale)))
	_panel.position = Vector2((viewport_size.x - width) * 0.5, (anchor.end.y + 12 * ui_scale) if below_anchor else maxf(8.0 * ui_scale, limit_y - height - 12 * ui_scale))
	_panel.size = Vector2(maxf(1, width), maxf(1, height))
	_plate.set_corner_radius_all(roundi(16 * ui_scale))
	_plate.set_content_margin_all(12 * ui_scale)
	_title.add_theme_font_size_override("font_size", roundi(16 * ui_scale))
	_close.custom_minimum_size = Vector2(44, 40) * ui_scale
	_close.add_theme_font_size_override("font_size", roundi(24 * ui_scale))
	_grid.add_theme_constant_override("h_separation", roundi(8 * ui_scale))
	_grid.add_theme_constant_override("v_separation", roundi(8 * ui_scale))
	for button in _buttons.values(): button.custom_minimum_size = Vector2(88, 76) * ui_scale


func hit_test(point: Vector2) -> bool:
	return is_visible_in_tree() and (opened or _selector.get_global_rect().has_point(point) or (_drive.visible and _drive.get_global_rect().has_point(point)))


func handle(event: InputEvent) -> bool:
	if not is_visible_in_tree():
		_cancel_pointer()
		return false
	if event.device == InputEvent.DEVICE_ID_EMULATION: return false
	if event is InputEventKey: return false
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if not opened: return false
		_scroll.scroll_vertical += roundi((70 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -70) * _scale)
		return true
	if event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		var pointer: int = event.index if event is InputEventScreenTouch else -1
		if event.pressed:
			if _pointer == pointer:
				_cancel_pointer()  # Lost release: a fresh press of the same pointer restarts cleanly.
			elif _pointer != -2:
				if _pressed == _drive:
					_scrolling = true  # A second finger cancels a held drive action.
					return true
				if not hit_test(event.position): return false
				return true
			if not hit_test(event.position): return false
			_pointer = pointer
			_start = event.position
			_scroll_start = _scroll.scroll_vertical
			_started_in_scroll = opened and _scroll.get_global_rect().has_point(_start)
			_bar_drag = pointer == -1 and opened and _scroll.get_v_scroll_bar().is_visible_in_tree() and _scroll.get_v_scroll_bar().get_global_rect().has_point(_start)
			_pressed = _button_at(_start)
			if _pressed == _drive: _drive_press = {"id":_drive_id,"action":_drive_action}
			if _bar_drag: _move_scrollbar(_start)
			return true
		if _pointer != pointer: return false  # A foreign release belongs to its own pointer owner.
		var clicked := _pressed
		var drive_press := _drive_press.duplicate()
		var activate: bool = not _scrolling and not _bar_drag and _start.distance_to(event.position) <= 8 * _scale
		if event is InputEventScreenTouch and event.canceled: activate = false
		_cancel_pointer()
		if activate:
			if is_instance_valid(clicked) and clicked == _button_at(event.position):
				if clicked == _drive and not drive_press.is_empty(): drive_requested.emit(drive_press.id, drive_press.action)
				else: clicked.pressed.emit()
			elif opened and not _panel.get_global_rect().has_point(event.position): close()
		return true
	if event is InputEventScreenDrag or event is InputEventMouseMotion:
		var pointer: int = event.index if event is InputEventScreenDrag else -1
		if _pointer != pointer: return opened
		if _bar_drag: _move_scrollbar(event.position)
		elif event.position.distance_to(_start) > 8 * _scale:
			_scrolling = true
			if _started_in_scroll: _scroll.scroll_vertical = _scroll_start - roundi(event.position.y - _start.y)
		return true
	return opened


func _move_scrollbar(point: Vector2) -> void:
	var bar := _scroll.get_v_scroll_bar()
	var rect := bar.get_global_rect()
	_scroll.scroll_vertical = roundi(clampf((point.y - rect.position.y) / maxf(1, rect.size.y), 0, 1) * (bar.max_value - bar.page))


func _button_at(point: Vector2) -> Button:
	# An open shelf owns its whole rect first: close/tiles inside
	# the panel must never fall through to the drive button (or
	# the selector) underneath, even on narrow wrapped layouts.
	if opened and _panel.get_global_rect().has_point(point):
		if _close.get_global_rect().has_point(point): return _close
		if _scroll.get_global_rect().has_point(point):
			for button in _buttons.values():
				if button.get_global_rect().has_point(point): return button
		return null
	if _selector.get_global_rect().has_point(point): return _selector
	if _drive.visible and _drive.get_global_rect().has_point(point): return _drive
	return null


## Drops the tracked press without activating it (focus loss, modal opened).
func cancel_pointer() -> void:
	_cancel_pointer()


func _cancel_pointer() -> void:
	_drive_press.clear()
	_pointer = -2
	_pressed = null
	_scrolling = false
	_started_in_scroll = false
	_bar_drag = false


class ToyButton extends Button:
	var icon_name := ""
	var vehicle_kind := ""
	var vehicle_color := Color.WHITE
	var figure_look := 0
	var figure_christmas := false
	var is_figure := false
	var chosen := false
	var accent := false
	## A calm amber rim: the Driving Assistant is easing the vehicle off.
	var easing := false
	var accent_state := DRAW_NORMAL:
		set(value):
			if accent_state == value: return
			accent_state = value
			queue_redraw()
	var dark := false
	var dropdown := false
	var expanded := false
	## Pill halves of the single bottom row draw no plate of their
	## own (the capsule backdrop behind them owns the surface); a
	## chosen half still paints its highlight.
	var plate_visible := true
	## The selector as the pill's chevron end only (landscape): no
	## portrait, just the dropdown chevron.
	var chevron_only := false
	## Paint the plate/highlight only, no content: the cab button
	## in CAB mode, where the selector owns the right half.
	var suppress_content := false
	## Live outside preview of the Environment button, synced by
	## the view only when the visual signature changes.
	var env_season := "summer"
	var env_phase := "day"
	var env_moon_phase := 0.0
	var env_moon_waxing := true

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visibility_layer = 2
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			add_theme_stylebox_override(state, StyleBoxEmpty.new())

	func _draw() -> void:
		var unit := minf(size.y / 52.0, size.x / (52.0 if not icon_name.is_empty() else (96.0 if dropdown else 88.0)))
		if plate_visible:
			var plate := StyleBoxFlat.new()
			plate.bg_color = (Color("4c665a") if chosen else Color("3b4b49")) if dark else (Color("d5e5ba") if chosen else Color("fff6df"))
			plate.set_corner_radius_all(roundi(size.y * 0.2))
			plate.set_border_width_all(maxi(1, roundi(unit)))
			plate.border_color = Color("60736a") if dark else Color("dfd6be")
			if accent and not chosen:
				plate.bg_color = Color("2a3a2b") if dark else Color("e4eed8")
				plate.border_color = Color("7ea664") if dark else Color("6e9258")
				plate.set_border_width_all(maxi(1, roundi(2 * unit)))
				if accent_state == DRAW_HOVER: plate.bg_color = plate.bg_color.lightened(0.08)
				if accent_state == DRAW_PRESSED: plate.bg_color = plate.bg_color.darkened(0.08)
			if chosen or has_focus():
				plate.set_border_width_all(maxi(1, roundi(3 * unit)))
				plate.border_color = Color("a4c58a") if dark else Color("608450")
			if easing:
				plate.set_border_width_all(maxi(1, roundi(4 * unit)))
				plate.border_color = Color("e9b44c") if dark else Color("e0a030")
			draw_style_box(plate, Rect2(Vector2.ZERO, size))
		elif chosen or has_focus():
			# Pill half highlight over the shared capsule backdrop.
			var hl := StyleBoxFlat.new()
			hl.bg_color = Color("4f6e5f") if dark else Color("cde0ad")
			hl.set_corner_radius_all(roundi(size.y * 0.46))
			hl.set_border_width_all(maxi(1, roundi(2.2 * unit)))
			hl.border_color = Color("a4c58a") if dark else Color("5f854e")
			draw_style_box(hl, Rect2(Vector2.ZERO, size))
		if suppress_content:
			return
		var ink := Color("dce5d2") if dark else Color("4d6343")
		var center := Vector2(size.x * (0.42 if dropdown else 0.5), size.y * 0.5)
		if dropdown and chevron_only:
			draw_set_transform(Vector2(size.x * 0.5, size.y * 0.5), 0 if expanded else PI, Vector2.ONE * unit * 1.5)
			Icons.draw_icon(self, Icons.CHEVRON, Rect2(-7, -7, 14, 14), ink)
			return
		draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
		# Storybook icons keyed by the existing icon names: the
		# chase button keeps VIEW_CAB/VIEW_CHASE for its tests and
		# only its artwork changes with the direction it leads.
		var story := true
		match icon_name:
			Icons.VIEW_LANDSCAPE: Icons.draw_landscape_icon(self, center, size.y * 0.36, ink, chosen)
			Icons.VIEW_CAB: Icons.draw_cab_inside_icon(self, center, size.y * 0.35, ink, dark)
			Icons.VIEW_CHASE: Icons.draw_cab_chase_icon(self, center, size.y * 0.35, ink)
			Icons.VIEW_FORWARD: Icons.draw_reset_look_icon(self, center, size.y * 0.34, ink, dark)
			Icons.SLOWER: Icons.draw_turtle_icon(self, center, size.y * 0.34, ink, dark)
			Icons.FASTER: Icons.draw_hare_icon(self, center, size.y * 0.34, ink, dark)
			Icons.AUTO_DRIVE: Icons.draw_auto_loop_icon(self, center, size.y * 0.34, ink, chosen, dark)
			Icons.STEERING_WHEEL: Icons.draw_steering_wheel_icon(self, center, size.y * 0.36, ink, chosen, dark)
			Icons.STEER_ARROWS: Icons.draw_steer_arrows_icon(self, center, size.y * 0.36, ink, dark)
			Icons.STEER_TILT: Icons.draw_steer_tilt_icon(self, center, size.y * 0.36, ink, dark)
			Icons.ENVIRONMENT:
				var inset := size.y * 0.12
				Icons.draw_now_window_scaled(self, Rect2(Vector2(inset, inset), size - Vector2.ONE * inset * 2.0), env_season, env_phase, env_moon_phase, env_moon_waxing, ink)
			_: story = false
		if story:
			pass
		elif not icon_name.is_empty():
			draw_set_transform(center, 0, Vector2.ONE * unit)
			Icons.draw_icon(self, icon_name, Rect2(-18, -18, 36, 36), ink)
		elif is_figure:
			draw_set_transform(center, 0, Vector2.ONE * unit)
			if CharacterArt.KINDS.has(vehicle_kind):
				CharacterArt.draw_character(self, vehicle_kind, vehicle_color, figure_christmas, figure_look)
			else:
				Icons.draw_icon(self, Icons.VIEW_CAB, Rect2(-18, -18, 36, 36), Color("dce5d2") if dark else Color("4d6343"))
		else:
			draw_set_transform(center, 0, Vector2.ONE * unit)
			match vehicle_kind:
				"car":
					draw_set_transform(center, 0, Vector2.ONE * unit * 1.5)
					CarArt.draw_car(self, vehicle_color)
				"bus": BusArt.draw_bus(self, vehicle_color)
				RoadKind.TRUCK: CarArt.draw_truck_icon(self, vehicle_color)
				"locomotive": Icons.draw_icon(self, Icons.TRAIN, Rect2(-29, -20, 58, 40), vehicle_color)
				"boat":
					# The hull is about BoatArt.LENGTH map units long; the thumbnail keeps it inside the plate.
					draw_set_transform(center, 0, Vector2.ONE * unit * 0.8)
					BoatArt.draw_hull(self)
				_: Icons.draw_icon(self, Icons.VIEW_CAB, Rect2(-18, -18, 36, 36), Color("dce5d2") if dark else Color("4d6343"))
		if dropdown:
			draw_set_transform(Vector2(size.x * 0.84, size.y * 0.5), 0 if expanded else PI, Vector2.ONE * unit)
			Icons.draw_icon(self, Icons.CHEVRON, Rect2(-7, -7, 14, 14), Color("dce5d2") if dark else Color("4d6343"))
