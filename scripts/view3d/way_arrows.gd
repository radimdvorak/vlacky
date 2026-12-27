extends Control
## "Choose the Way" arrows (work/choose-the-way.md §4): one big round
## toy-like arrow per exit of the junction ahead of the followed road
## vehicle, shown in the 3D cab/chase view. The view owns polling and
## layout inputs; this control only consumes one offer dictionary
## (`node/from/distance/locked/chosen/exits[{exit,angle}]`), draws the
## plates and claims its own pointer exactly like the manual HUD
## buttons (touch-to-mouse emulation is off, so a GUI Button would never
## fire on touch). Nothing redraws per frame: plates repaint only when
## offer, choice, theme or plate size change, and the fade/scale
## animation moves transform and modulate only.
signal chosen(node: int, from_key: int, exit_key: int)
## Layout variant for the user to judge; positions only, one drawing.
## (All exits are always shown, however many a junction offers:
## plates are created as needed and the layout shrinks or wraps.)
## "fan" (gentle arc under the toolbar), "row" (centred row above the
## bottom HUD row) or "sides" (left/right edges at thumb height,
## straight on at the top middle). Losers are deleted after the verdict.
var layout_style := "fan":
	set(value):
		layout_style = value
		if _viewport_size.x > 0.0 and not _exits.is_empty():
			_fit_plate_size()
			_reposition()
			_sync_plates()
## The last accepted offer ({} while nothing is on offer).
var offer: Dictionary = {}
## Pointer claiming an arrow press (touch index, -1 for the mouse,
## -2 = none), mirroring ViewMode's HUD claim.
var pointer := -2
## Index into the sorted exits of the currently pressed arrow, or -1.
var pressed_index := -1
## Fade progress 0..1 (about 0.3 s in and out).
var appear := 0.0
## Plate repaints requested by this control (tests/diagnostics: an
## unchanged offer must not repaint).
var redraw_requests := 0
const FADE_SECONDS := 0.3
## Touch target size in logical units before fitting: 112 on a
## tablet (the sky above the road is empty room), shrinking on a
## narrow phone but never below 64.
const TARGET_SIZE := 112.0
const MIN_SIZE := 64.0
## Minimum display separation between neighbouring arrow angles, so a
## skewed pair of exits with nearly equal angles still reads apart.
const MIN_ANGLE_SEPARATION := 0.24
const MAX_DISPLAY_ANGLE := 2.4
## |angle| at or below this counts as "straight on" in the sides layout.
const STRAIGHT_ANGLE := 0.30
var _plates: Array = []
var _exits: Array = []
var _display_angles: Array = []
var _node := 0
## Incoming lane key at the junction (`from` of the offer). Part of
## the junction identity: a short loop can return to the same node
## by another arm, which is a different choice situation.
var _from := 0
var _locked := false
var _chosen_exit := -1
var _target_appear := 0.0
var _viewport_size := Vector2.ZERO
var _ui_scale := 1.0
var _hud_bottom_top := 0.0
var _blocked: Array = []
var _plate_size := TARGET_SIZE
var _centres: Array = []
var dark := false
## Node, incoming lane and exit key remembered at press time: a
## press survives distance/chosen changes at its junction, but is
## dropped (still swallowing its pointer until it lifts) when the
## offer moves to another junction (other node or other incoming
## lane) or that exit vanishes.
var _pressed_node := 0
var _pressed_from := 0
var _pressed_exit := -1
## True while a fade or a plate scale/alpha still has to be applied;
## once settled, `_animate` returns without touching any plate.
var _anim_pending := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visibility_layer = 2
	hide()


func _process(delta: float) -> void:
	_animate(delta)


## Feeds one offer and the theme. An identical offer (same node, exits,
## angles, choice, lock and theme) repaints nothing; an empty offer
## fades the last plates out (not hittable, emitting nothing) and
## drops any pressed pointer. A new junction identity (other node or
## other exit keys) never morphs the old plates: it starts from a
## fresh fade-in even when it replaces the old offer directly.
func set_offer(new_offer: Dictionary, dark_theme: bool) -> void:
	if new_offer.is_empty() or not new_offer.has("exits"):
		dark = dark_theme
		_clear_offer()
		return
	var exits: Array = []
	for entry in new_offer.get("exits", []):
		if entry is Dictionary and entry.has("exit") and entry.has("angle"):
			exits.append(entry)
	if exits.size() < 2:
		dark = dark_theme
		_clear_offer()
		return
	exits = exits.duplicate()
	exits.sort_custom(func(a, b): return float(a["angle"]) < float(b["angle"]))
	# Never drop an exit: however many arms the junction has, every
	# one gets a plate (the layout shrinks or wraps to fit them).
	var chosen := int(new_offer.get("chosen", -1))
	var locked := bool(new_offer.get("locked", false))
	var node := int(new_offer.get("node", 0))
	var from_key := int(new_offer.get("from", 0))
	var raw_angles: Array = []
	for entry in exits:
		raw_angles.append(float(entry["angle"]))
	var angles := spread_angles(raw_angles)
	if _same_offer(node, from_key, locked, chosen, exits, angles, dark_theme):
		if _target_appear < 1.0:
			_anim_pending = true
		_target_appear = 1.0
		visible = true
		return
	var identity_changed := _exits.is_empty() or node != _node or from_key != _from or not _same_exit_keys(exits)
	dark = dark_theme
	offer = new_offer.duplicate(true)
	_node = node
	_from = from_key
	_locked = locked
	_chosen_exit = chosen
	_exits = exits
	_display_angles = angles
	# A press held across an offer change survives only the same
	# junction (node and incoming lane) and exit (distance/chosen
	# may move); otherwise it is dropped but its pointer stays
	# claimed until it lifts, so the release can neither choose
	# nor turn the camera.
	if pressed_index >= 0 and (node != _pressed_node or from_key != _pressed_from or pressed_index >= exits.size() or int(exits[pressed_index]["exit"]) != _pressed_exit):
		pressed_index = -1
	if identity_changed:
		appear = 0.0
	_target_appear = 1.0
	visible = true
	_anim_pending = true
	_fit_plate_size()
	_reposition()
	_sync_plates()
	_animate(0.0)


## Empty offer: the last plates stay drawn for the 0.3 s fade-out
## (not hittable while `_target_appear` is 0, emitting nothing); the
## drawn set is kept so the same junction can resume mid-fade and a
## different junction is recognised as a fresh identity.
func _clear_offer() -> void:
	_cancel_pointer()
	if offer.is_empty() and _exits.is_empty():
		_target_appear = 0.0
		return
	offer = {}
	_target_appear = 0.0
	_anim_pending = true


## Hides at once (pause, mode or vehicle change, camera override, a
## popover opening): no fade, no drawn set and no pointer survive.
func hide_now() -> void:
	_cancel_pointer()
	offer = {}
	_from = 0
	_exits = []
	_display_angles = []
	_chosen_exit = -1
	_locked = false
	_target_appear = 0.0
	appear = 0.0
	_anim_pending = false
	for plate in _plates:
		plate.visible = false
	hide()


func cancel_pointer() -> void:
	_cancel_pointer()


## Drops one pointer's claim (a fresh press reusing a lost index, as in
## ViewMode's stale-touch cleanup).
func clear_pointer(which: int) -> void:
	if pointer == which:
		_cancel_pointer()


func _cancel_pointer() -> void:
	if pointer != -2 or pressed_index >= 0:
		_anim_pending = true
	pointer = -2
	pressed_index = -1
	_pressed_node = 0
	_pressed_from = 0
	_pressed_exit = -1


## Routes one touch/mouse event like the HUD buttons: a press inside an
## arrow claims its pointer (camera never turns under it, a second
## finger elsewhere still reaches the camera), drags of the claimed
## pointer are swallowed, and the release emits only over the pressed
## arrow itself. Returns true when the event was claimed.
func handle(event: InputEvent) -> bool:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return false
	# A claimed pointer stays swallowed through its drag even when
	# its press was dropped by an offer change (pressed_index -1).
	if event is InputEventScreenDrag:
		return pointer == event.index
	if event is InputEventMouseMotion:
		if pointer != -1:
			return false
		if not event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_cancel_pointer()
			return false
		return true
	var which := -2
	var pressed := false
	var canceled := false
	var point := Vector2.ZERO
	if event is InputEventScreenTouch:
		which = event.index
		pressed = event.pressed
		canceled = event.canceled
		point = event.position
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		which = -1
		pressed = event.pressed
		point = event.position
	else:
		return false
	if pressed:
		if canceled:
			return false
		if _target_appear <= 0.0 or not visible:
			return false
		if pointer != -2 and pointer != which:
			return false
		var hit := hit_index(point)
		if hit < 0:
			if pointer == which:
				_cancel_pointer()
			return false
		pointer = which
		pressed_index = hit
		_pressed_node = _node
		_pressed_from = _from
		_pressed_exit = int(_exits[hit]["exit"])
		_anim_pending = true
		return true
	if pointer != which:
		return false
	var was := pressed_index
	_cancel_pointer()
	if canceled or _locked or was < 0:
		return true
	if hit_index(point) == was:
		chosen.emit(_node, _from, int(_exits[was]["exit"]))
	return true


## Index of the arrow under a global point, or -1. Uses the plate's
## current (animated) scale, so the enlarged chosen arrow is hittable
## over its whole visible plate.
func hit_index(point: Vector2) -> int:
	if _target_appear <= 0.0 or _exits.is_empty():
		return -1
	for i in range(_centres.size() - 1, -1, -1):
		if i >= _exits.size():
			continue
		var plate = _plates[i]
		var half: float = _plate_size * float(plate.scale.x) * 0.5
		if Rect2(_centres[i] - Vector2.ONE * half, Vector2.ONE * half * 2.0).has_point(point):
			return i
	return -1


func hit_test(point: Vector2) -> bool:
	return hit_index(point) >= 0


## Unscaled logical rect of one arrow (layout and overlap checks).
func plate_rect(index: int) -> Rect2:
	if index < 0 or index >= _centres.size():
		return Rect2()
	return Rect2(_centres[index] - Vector2.ONE * _plate_size * 0.5, Vector2.ONE * _plate_size)


func plate_rects() -> Array:
	var out: Array = []
	for i in _exits.size():
		out.append(plate_rect(i))
	return out


func display_angles() -> Array:
	return _display_angles.duplicate()


## Spreads nearly equal angles apart just enough to tell them apart,
## keeping the order and staying inside the drawable range.
static func spread_angles(raw: Array) -> Array:
	var out: Array = []
	for value in raw:
		out.append(clampf(float(value), -MAX_DISPLAY_ANGLE, MAX_DISPLAY_ANGLE))
	for i in range(1, out.size()):
		if out[i] < out[i - 1] + MIN_ANGLE_SEPARATION:
			out[i] = out[i - 1] + MIN_ANGLE_SEPARATION
	if not out.is_empty() and out[-1] > MAX_DISPLAY_ANGLE:
		var shift: float = out[-1] - MAX_DISPLAY_ANGLE
		for i in out.size():
			out[i] -= shift
	if not out.is_empty() and out[0] < -MAX_DISPLAY_ANGLE:
		var shift: float = -MAX_DISPLAY_ANGLE - out[0]
		for i in out.size():
			out[i] += shift
	return out


## Lays the plates out for a viewport: `hud_bottom_top` is the top of
## the bottom HUD row and `blocked` holds the toolbar band, the
## Environment button and the sky entry star rects the arrows must
## never cover.
func layout(size: Vector2, ui_scale: float, hud_bottom_top: float, blocked: Array) -> void:
	var same := size == _viewport_size and is_equal_approx(ui_scale, _ui_scale) and is_equal_approx(hud_bottom_top, _hud_bottom_top) and blocked == _blocked
	_viewport_size = size
	_ui_scale = maxf(ui_scale, 0.05)
	_hud_bottom_top = hud_bottom_top
	_blocked = blocked.duplicate()
	if same and _centres.size() == _exits.size():
		return
	_fit_plate_size()
	_reposition()
	if not _exits.is_empty():
		_sync_plates()


func _same_offer(node: int, from_key: int, locked: bool, chosen: int, exits: Array, angles: Array, dark_theme: bool) -> bool:
	if _exits.is_empty() or node != _node or from_key != _from or locked != _locked or chosen != _chosen_exit or exits.size() != _exits.size() or dark_theme != dark:
		return false
	for i in exits.size():
		if int(exits[i]["exit"]) != int(_exits[i]["exit"]) or not is_equal_approx(float(exits[i]["angle"]), float(_exits[i]["angle"])):
			return false
	return true


## Same exit keys in the same sorted order as the drawn set (the
## junction identity together with the node).
func _same_exit_keys(exits: Array) -> bool:
	if exits.size() != _exits.size():
		return false
	for i in exits.size():
		if int(exits[i]["exit"]) != int(_exits[i]["exit"]):
			return false
	return true


## Creates plates on demand: however many exits the junction
## offers, every one gets a plate (plates beyond the offer stay
## hidden and are reused by the next junction).
func _ensure_plates(count: int) -> void:
	while _plates.size() < count:
		var plate := ArrowPlate.new()
		plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# The 3D canvas cull shows only OVERLAY_BIT items; a plate
		# would otherwise keep the default layer 1 and vanish.
		plate.visibility_layer = 2
		add_child(plate)
		_plates.append(plate)


func _sync_plates() -> void:
	_ensure_plates(_exits.size())
	for i in _plates.size():
		var plate = _plates[i]
		if i >= _exits.size():
			plate.visible = false
			continue
		plate.visible = visible
		var is_chosen_plate := int(_exits[i]["exit"]) == _chosen_exit
		# Stepping back is a muted opaque colour, not permanent
		# transparency: translucent plates let the stem, head and
		# shadow primitives show through each other (a dark dot at
		# the arrow foot where the round cap overlapped the stem).
		var stepped_back := not is_chosen_plate and (_locked or _chosen_exit != -1)
		var sig := "%d|%s|%s|%s|%.4f|%.1f|%s" % [int(_exits[i]["exit"]), str(is_chosen_plate), str(_locked), str(dark), float(_display_angles[i]), _plate_size, str(stepped_back)]
		if plate.state_sig != sig:
			plate.state_sig = sig
			plate.angle = float(_display_angles[i])
			plate.chosen = is_chosen_plate
			plate.locked = _locked
			plate.dimmed = stepped_back
			plate.dark = dark
			redraw_requests += 1
			plate.queue_redraw()
		if i < _centres.size():
			plate.position = _centres[i] - Vector2.ONE * _plate_size * 0.5
			plate.size = Vector2.ONE * _plate_size
			plate.pivot_offset = Vector2.ONE * _plate_size * 0.5


## Plates that fit one row at the minimum size (the layout wraps
## to a second row/arc beyond this instead of shrinking below the
## minimum or dropping an exit).
func _row_capacity() -> int:
	if _viewport_size.x <= 0.0:
		return maxi(_exits.size(), 1)
	var gap := 10.0 * _ui_scale
	var available := _viewport_size.x - 24.0 * _ui_scale
	if available <= 0.0:
		return 1
	return maxi(1, floori((available + gap) / (MIN_SIZE * _ui_scale + gap)))


## Plates that fit one side-stack column at the minimum size.
func _side_per_column(available_h: float) -> int:
	if available_h <= 0.0:
		return 1
	var gap := 10.0 * _ui_scale
	return maxi(1, floori((available_h + gap) / (MIN_SIZE * _ui_scale + gap)))


## Top line of each side group (left, middle, right): the right
## stack must also clear the Environment/entry column at the right
## edge, not just the toolbar line.
func _side_tops() -> Array:
	var gap := 10.0 * _ui_scale
	var right_top := _top_limit()
	for blocked in _blocked:
		var b: Rect2 = blocked
		if b.position.x <= 0.5 and b.size.x >= _viewport_size.x * 0.9:
			continue
		if b.end.x >= _viewport_size.x - 24.0 * _ui_scale:
			right_top = maxf(right_top, b.end.y + gap)
	return [_top_limit(), _top_limit(), right_top]


func _fit_plate_size() -> void:
	var n := maxi(_exits.size(), 1)
	var scale := _ui_scale
	var desired := TARGET_SIZE * scale
	var minimum := MIN_SIZE * scale
	var gap := 10.0 * scale
	var fitted := desired
	if layout_style == "sides":
		var groups := _side_groups()
		var tops := _side_tops()
		var bottom := _bottom_limit()
		for gi in groups.size():
			var group: Array = groups[gi]
			if group.size() > 1:
				var avail_h := bottom - float(tops[gi])
				# One column shows `shown` plates; a group too tall
				# for one column at the minimum size wraps into a
				# second column at the same minimum size.
				var shown := mini(group.size(), _side_per_column(avail_h))
				var available := avail_h - float(shown - 1) * gap
				if available > 0.0:
					fitted = minf(fitted, available / float(shown))
	else:
		var available_w := _viewport_size.x - 24.0 * scale
		if available_w > 0.0 and n > 0:
			# Shrink to one row while every plate stays above the
			# minimum; beyond the row capacity at the minimum size
			# the layout wraps instead of dropping an exit.
			var per_row := mini(n, _row_capacity())
			fitted = minf(desired, (available_w - float(per_row - 1) * gap) / float(per_row))
		if layout_style == "fan" and _viewport_size.y > 0.0:
			# The fan hangs over the road ahead: on a short landscape
			# phone cap it to a share of the height so it cannot eat
			# the road view (the 64 minimum still wins below that).
			fitted = minf(fitted, 0.17 * _viewport_size.y)
	_plate_size = clampf(fitted, minimum, desired) if _viewport_size.x > 0.0 else desired


func _side_groups() -> Array:
	var left: Array = []
	var middle: Array = []
	var right: Array = []
	for i in _display_angles.size():
		var angle := float(_display_angles[i])
		if angle < -STRAIGHT_ANGLE:
			left.append(i)
		elif angle > STRAIGHT_ANGLE:
			right.append(i)
		else:
			middle.append(i)
	return [left, middle, right]


func _toolbar_bottom() -> float:
	var out := 12.0 * _ui_scale
	for rect in _blocked:
		var r: Rect2 = rect
		if r.position.x <= 0.5 and r.size.x >= _viewport_size.x * 0.9:
			out = maxf(out, r.end.y)
	return out


func _top_limit() -> float:
	return _toolbar_bottom() + 8.0 * _ui_scale


func _bottom_limit() -> float:
	if _hud_bottom_top > 0.0:
		return _hud_bottom_top - 8.0 * _ui_scale
	return _viewport_size.y - 12.0 * _ui_scale


func _reposition() -> void:
	_centres = []
	var n := _exits.size()
	if n == 0 or _viewport_size.x <= 0.0:
		return
	var scale := _ui_scale
	var gap := 10.0 * scale
	var d := _plate_size
	var half := d * 0.5
	match layout_style:
		"row":
			# One centred row, wrapping to a second row above it
			# when the minimum size would not fit them all.
			var cap := maxi(_row_capacity(), 1)
			var rows := (n + cap - 1) / cap
			for i in n:
				var r := i / cap
				var count_r := mini(cap, n - r * cap)
				var total_r := float(count_r) * d + float(count_r - 1) * gap
				var x0_r := (_viewport_size.x - total_r) * 0.5
				var cy_r := _bottom_limit() - half - float(rows - 1 - r) * (d + gap)
				_centres.append(Vector2(x0_r + half + float(i % cap) * (d + gap), cy_r))
		"sides":
			_centres.resize(n)
			var groups := _side_groups()
			var tops := _side_tops()
			var thumb_cy := _bottom_limit() - half - 120.0 * scale
			thumb_cy = clampf(thumb_cy, _top_limit() + half, _bottom_limit() - half)
			var stacks := [groups[0], groups[2]]
			for g in stacks.size():
				var group: Array = stacks[g]
				if group.is_empty():
					continue
				var top_line := float(tops[g * 2])
				var avail_h := _bottom_limit() - top_line
				var per_col := _side_per_column(avail_h)
				var cols := (group.size() + per_col - 1) / per_col
				for j in group.size():
					var col := j / per_col
					var col_count := mini(per_col, group.size() - col * per_col)
					var col_h := float(col_count) * d + float(col_count - 1) * gap
					var col_top: float
					if cols == 1:
						col_top = clampf(thumb_cy - col_h * 0.5, _top_limit(), _bottom_limit() - col_h)
					else:
						# A wrapped stack centres in its whole
						# band; further columns step inwards.
						var mid := top_line + avail_h * 0.5
						col_top = clampf(mid - col_h * 0.5, top_line, maxf(top_line, _bottom_limit() - col_h))
					var x := 12.0 * scale + half + float(col) * (d + gap) if g == 0 else _viewport_size.x - 12.0 * scale - half - float(col) * (d + gap)
					_centres[group[j]] = Vector2(x, col_top + half + float(j % per_col) * (d + gap))
			var middle: Array = groups[1]
			if not middle.is_empty():
				var cap_m := maxi(_row_capacity(), 1)
				for j in middle.size():
					var r_m := j / cap_m
					var count_m := mini(cap_m, middle.size() - r_m * cap_m)
					var total_m := float(count_m) * d + float(count_m - 1) * gap
					var x0_m := (_viewport_size.x - total_m) * 0.5
					_centres[middle[j]] = Vector2(x0_m + half + float(j % cap_m) * (d + gap), _top_limit() + half + float(r_m) * (d + gap))
			while _centres.size() < n:
				_centres.append(Vector2(_viewport_size.x * 0.5, _top_limit() + half))
		_: # fan
			# One arc, wrapping to a second arc below it when the
			# minimum size would not fit them all in one row.
			var cap_f := maxi(_row_capacity(), 1)
			var arc_drop := 44.0 * scale
			var widest := mini(n, cap_f)
			var total_widest := float(widest) * d + float(widest - 1) * gap
			var x0_widest := (_viewport_size.x - total_widest) * 0.5
			var top_cy := _top_limit() + half
			# On a narrow screen the fan's right end reaches the
			# Environment/entry column: drop the whole arc below that
			# column instead of pushing only its right plates down.
			for blocked in _blocked:
				var b: Rect2 = blocked
				if b.position.x <= 0.5 and b.size.x >= _viewport_size.x * 0.9:
					continue
				if x0_widest + total_widest > b.position.x - gap and x0_widest < b.end.x + gap:
					top_cy = maxf(top_cy, b.end.y + gap + half)
			for i in n:
				var r_f := i / cap_f
				var count_f := mini(cap_f, n - r_f * cap_f)
				var total_f := float(count_f) * d + float(count_f - 1) * gap
				var x0_f := (_viewport_size.x - total_f) * 0.5
				var share := clampf(absf(float(_display_angles[i])) / (PI * 0.5), 0.0, 1.0)
				# The row pitch includes the arc drop, so the arc
				# variance inside one row cannot reach the next row.
				var cy_f := top_cy + float(r_f) * (d + gap + arc_drop) + share * arc_drop
				_centres.append(Vector2(x0_f + half + float(i % cap_f) * (d + gap), cy_f))
	_avoid_blocked()


## Pushes any plate off a blocked rect and clamps it inside the
## screen margins. Every blocked rect is a top-edge control (toolbar
## band, Environment button, sky entry star; the bottom row is the
## `_bottom_limit` clamp), so a collision always resolves downward:
## pushing by centre comparison would bounce a plate between the
## Environment button and the entry star under it. A plate pushed
## onto an earlier plate pushes later plates down after it (the
## sides stacks), never back up into the control.
func _avoid_blocked() -> void:
	var margin := 8.0 * _ui_scale
	var gap := 6.0 * _ui_scale
	var half := _plate_size * 0.5
	for attempt in 6:
		for i in _centres.size():
			var rect := plate_rect(i)
			for blocked in _blocked:
				var b: Rect2 = blocked
				if not rect.intersects(b.grow(gap)):
					continue
				rect.position.y = b.end.y + gap
				_centres[i] = rect.get_center()
			for j in i:
				var other := plate_rect(j)
				if rect.intersects(other.grow(gap * 0.5)):
					rect.position.y = other.end.y + gap
					_centres[i] = rect.get_center()
			_centres[i].x = clampf(_centres[i].x, margin + half, maxf(margin + half, _viewport_size.x - margin - half))
			var max_y := _bottom_limit() - half
			var min_y := _top_limit() - 8.0 * _ui_scale + half
			_centres[i].y = clampf(_centres[i].y, minf(min_y, max_y), max_y) if max_y >= min_y else max_y


## Fade and scale only: per-plate transform and modulate, no redraw.
## Once the fade finished and every plate reached its target scale
## and alpha, `_anim_pending` clears and later calls return without
## touching any plate (zero cost while an offer simply stays shown).
func _animate(delta: float) -> void:
	if _target_appear > appear:
		appear = minf(1.0, appear + delta / FADE_SECONDS)
	elif _target_appear < appear:
		appear = maxf(0.0, appear - delta / FADE_SECONDS)
	if not _anim_pending:
		return
	if _target_appear <= 0.0 and appear <= 0.0:
		if visible:
			visible = false
		_anim_pending = false
		return
	if not visible:
		visible = true
	var ease := appear * appear * (3.0 - 2.0 * appear)
	var settled := is_equal_approx(appear, _target_appear)
	for i in _plates.size():
		var plate = _plates[i]
		if i >= _exits.size():
			plate.visible = false
			continue
		plate.visible = true
		var is_chosen := int(_exits[i]["exit"]) == _chosen_exit
		var target_scale := 1.12 if is_chosen else 1.0
		if i == pressed_index:
			target_scale *= 0.94
		plate.scale_now = move_toward(plate.scale_now, target_scale, maxf(delta, 0.001) * 5.0) if delta > 0.0 else target_scale
		# Alpha is only the fade in/out (the `ease` factor below):
		# dimmed plates step back through their muted opaque colours
		# (see `_sync_plates`), never through permanent transparency.
		var target_alpha := 1.0
		plate.alpha_now = move_toward(plate.alpha_now, target_alpha, maxf(delta, 0.001) * 5.0) if delta > 0.0 else target_alpha
		if not is_equal_approx(plate.scale_now, target_scale) or not is_equal_approx(plate.alpha_now, target_alpha):
			settled = false
		plate.scale = Vector2.ONE * (0.82 + 0.18 * ease) * plate.scale_now
		var shade := 0.92 if i == pressed_index else 1.0
		plate.modulate = Color(shade, shade, shade, ease * plate.alpha_now)
	if settled:
		_anim_pending = false


class ArrowPlate extends Control:
	var angle := 0.0
	var chosen := false
	var locked := false
	## Stepped back because another exit is chosen or the offer is
	## locked: drawn with muted opaque colours, never with alpha.
	var dimmed := false
	var dark := false
	var state_sig := ""
	var scale_now := 1.0
	var alpha_now := 1.0

	## One round toy plate with a bending stem and a clear head: the
	## head points along `angle` (0 up, negative left, positive right).
	## The arrow glyph is a single opaque outline (stem, head and the
	## round foot in one polygon), so no two primitives of the glyph
	## can blend over each other and darken a joint; every colour is
	## opaque and only the plate fade animates alpha.
	func _draw() -> void:
		if size.x <= 0.0:
			return
		var d := size.x
		var unit := d / TARGET_SIZE
		var centre := size * 0.5
		var shadow := StyleBoxFlat.new()
		shadow.bg_color = Color(0.04, 0.07, 0.06, 0.16 if dimmed else 0.24)
		shadow.set_corner_radius_all(roundi(d * 0.38))
		draw_style_box(shadow, Rect2(Vector2(0, 3.0 * unit), size))
		var plate := StyleBoxFlat.new()
		if chosen:
			plate.bg_color = Color("f4c95d") if not dark else Color("e8b64c")
			plate.border_color = Color("a8731c") if not dark else Color("c99a34")
		elif dimmed:
			plate.bg_color = Color("454f4c") if dark else Color("d9d6c3")
			plate.border_color = Color("5d6a64") if dark else Color("a3ad94")
		else:
			plate.bg_color = Color("3b4b49") if dark else Color("fff6df")
			plate.border_color = Color("60736a") if dark else Color("8fa07c")
		plate.set_corner_radius_all(roundi(d * 0.38))
		plate.set_border_width_all(maxi(2, roundi(3.0 * unit)))
		draw_style_box(plate, Rect2(Vector2.ZERO, size))
		var ink := Color("5a3d12") if chosen else (Color("a7b39c") if dimmed and dark else Color("87977a") if dimmed else Color("dce5d2") if dark else Color("4d6343"))
		var dir := Vector2(sin(angle), -cos(angle))
		# The stem starts shifted away from the turn, so even a strong
		# turn (past 100 degrees) crosses the plate's width instead of
		# hooking cramped in its corner; straight on stays centred.
		var start := centre + Vector2(-dir.x * d * 0.18, d * 0.28)
		var head_centre := centre + dir * d * 0.16
		var tip := centre + dir * d * 0.33
		# Cubic stem: rise straight up from the bottom, then bend so
		# the end tangent points along `dir` into the head. (A plain
		# quadratic made the side arrows short hooks, and a control
		# pushed past the head broke the straight arrow entirely.)
		var control1 := start + Vector2(0, -d * 0.22)
		var control2 := head_centre - dir * d * 0.14
		var width := d * 0.135
		var samples: Array = []
		for step in 13:
			var t := float(step) / 12.0
			var u := 1.0 - t
			samples.append(u * u * u * start + 3.0 * u * u * t * control1 + 3.0 * u * t * t * control2 + t * t * t * head_centre)
		# One outline for the whole glyph: up the left side of the
		# stem, out around the head (barb, tip, barb), back down the
		# right side and around the round foot. No separate cap
		# circle or head triangle overlaps the stem.
		var left_side := PackedVector2Array()
		var right_side := PackedVector2Array()
		for i in samples.size():
			var tangent: Vector2 = (samples[min(i + 1, samples.size() - 1)] - samples[max(i - 1, 0)]).normalized()
			if tangent == Vector2.ZERO:
				tangent = dir
			left_side.append(samples[i] + tangent.orthogonal() * width * 0.5)
			right_side.append(samples[i] - tangent.orthogonal() * width * 0.5)
		var head_tangent: Vector2 = (samples[samples.size() - 1] - samples[samples.size() - 2]).normalized()
		if head_tangent == Vector2.ZERO:
			head_tangent = dir
		var head_side := head_tangent.orthogonal()
		var barb := d * 0.205
		var outline := PackedVector2Array()
		outline.append_array(left_side)
		outline.append(head_centre + head_side * barb)
		outline.append(tip)
		outline.append(head_centre - head_side * barb)
		for i in range(right_side.size() - 1, -1, -1):
			outline.append(right_side[i])
		# Round foot: the semicircle behind `start` joining the right
		# side back to the left side (both endpoints already drawn).
		var foot_tangent: Vector2 = (samples[1] - samples[0]).normalized()
		if foot_tangent == Vector2.ZERO:
			foot_tangent = dir
		var foot_side := foot_tangent.orthogonal()
		for step in range(1, 8):
			var phi := PI * float(step) / 8.0
			outline.append(start + (-foot_side * cos(phi) - foot_tangent * sin(phi)) * width * 0.5)
		draw_colored_polygon(outline, ink)
