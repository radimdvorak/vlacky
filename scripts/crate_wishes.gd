extends Node
## Calm, Pok Pok-style crate wishes at houses, garden, and playground.
## At most one place invites a crate at a time, with no timer penalty, no score,
## and no failure state. Delivering a crate celebrates gently and leaves the
## crate untouched in the world so the child can always keep playing with it.
## Live ephemeral state only: never saved in world.json and never pushed to Undo.
const WishArt := preload("res://scripts/wish_art.gd")
const AudioSettings := preload("res://scripts/audio_settings.gd")
const POP_SOUND := preload("res://sounds/pop.wav")

const MAX_ACTIVE := 1
const INITIAL_DELAY := 4.0
const NEXT_WISH_DELAY := 15.0
const PLACE_COOLDOWN := 90.0
const CELEBRATION_SECONDS := 2.2
const DELIVERY_RADIUS := 125.0
const FIGURE_REACT_RADIUS := 180.0
const MAX_CHEERING_FIGURES := 3
const MAX_CHEERING_AUDIO := 1
const CHECK_EVERY := 0.25

const HOUSE_HEIGHT_TOWNHOUSE := 3.15
const HOUSE_HEIGHT_DEFAULT := 2.25
const PLAYGROUND_HEIGHT := 2.20
const GARDEN_HEIGHT := 1.75

var world
var _overlay: Node2D
var _pop_player: AudioStreamPlayer
var _active_place: Node2D
var _active_id := 0
var _active_spec := ""
var _active_pos := Vector2.ZERO
var _active_bubble_offset := Vector2.ZERO
var _active_height := HOUSE_HEIGHT_DEFAULT
var _delay := INITIAL_DELAY
var _clock := 0.0
var _cooldowns: Dictionary = {}
var _visit_order: Dictionary = {}
var _visit_seq := 0
var _last_kind := ""
var _celebrations: Array[Dictionary] = []
var _wish_zoom := 1.0
var _christmas := false
var _drawn_spec := ""
var _drawn_pos := Vector2.INF
var _drawn_zoom := -1.0
var _drawn_celebrating := false


func _ready() -> void:
	_overlay = Node2D.new()
	_overlay.z_index = 7
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	_pop_player = AudioSettings.sfx_player()
	_pop_player.stream = POP_SOUND
	_pop_player.pitch_scale = 1.25
	_pop_player.volume_db = -14.0
	add_child(_pop_player)
	if world != null:
		_christmas = world.christmas_active()
	_publish_state()


func _process(delta: float) -> void:
	if world == null: return
	if world.simulation_paused: return
	if not _celebrations.is_empty():
		_advance_celebrations(delta)
	_clock += delta
	if _clock < CHECK_EVERY: return
	var elapsed := _clock
	_clock = 0.0
	step(elapsed)


## Syncs view-only parameters from Main (zoom level and Christmas mode) and
## triggers a redraw only when the visual output actually changes.
func set_view(zoom: float, christmas: bool) -> void:
	var changed := false
	if not is_equal_approx(_wish_zoom, zoom):
		_wish_zoom = zoom
		changed = true
	if _christmas != christmas:
		_christmas = christmas
		if _active_place != null:
			var next_spec := _spec_now()
			if _active_spec != next_spec:
				_active_spec = next_spec
				_publish_state()
		changed = true
	if changed and _overlay != null:
		_redraw_if_needed()


## Clears all live wishes, cooldowns, and celebrations (reset, Undo/Redo).
func reset() -> void:
	var had_state := _active_place != null or not _celebrations.is_empty() or _active_id != 0
	_active_place = null
	_active_id = 0
	_active_spec = ""
	_active_pos = Vector2.ZERO
	_active_bubble_offset = Vector2.ZERO
	_delay = INITIAL_DELAY
	_clock = 0.0
	_cooldowns.clear()
	_visit_order.clear()
	_visit_seq = 0
	_last_kind = ""
	_celebrations.clear()
	if world != null:
		_christmas = world.christmas_active()
	if had_state:
		_publish_state()
	elif world != null and world.world_state != null and not world.world_state.crate_wishes.is_empty():
		_publish_state()
	if _overlay != null:
		_drawn_spec = ""
		_drawn_pos = Vector2.INF
		_drawn_celebrating = false
		_overlay.queue_redraw()


func active_place() -> Node2D:
	if _active_place == null: return null
	var plain_ok: bool = _active_place.kind != "garden" or _has_visible_plain_crate()
	return _active_place if _is_eligible_place(_active_place, true, plain_ok) else null


func active_spec() -> String:
	return _active_spec if active_place() != null else ""


func has_celebration() -> bool:
	return not _celebrations.is_empty()


func celebration_count() -> int:
	return _celebrations.size()


func overlay_node() -> Node2D:
	return _overlay


## Advances crate-wish logic deterministically (safe for tests without waiting).
func step(delta: float, advance_celebrations := false) -> void:
	if world == null or world.simulation_paused: return
	if advance_celebrations and not _celebrations.is_empty():
		_advance_celebrations(delta)
	_tick_cooldowns(delta)
	var live_christmas: bool = world.christmas_active()
	var dirty := false
	if _christmas != live_christmas:
		_christmas = live_christmas
		if _active_place != null:
			_active_spec = _spec_now()
			dirty = true

	# Validate existing active wish against live world state.
	var has_crates := _has_visible_crate()
	var has_plain_crates := _has_visible_plain_crate() if has_crates else false
	if _active_place != null:
		if not has_crates or not _is_eligible_place(_active_place, true, has_plain_crates):
			_clear_active()
			if _delay <= 0.0:
				_delay = NEXT_WISH_DELAY
			dirty = true
		else:
			var next_pos: Vector2 = _active_place.global_position
			var next_offset := _bubble_offset_for(_active_place)
			var next_height := _height_for(_active_place)
			if not _active_pos.is_equal_approx(next_pos) or not _active_bubble_offset.is_equal_approx(next_offset) or not is_equal_approx(_active_height, next_height):
				_active_pos = next_pos
				_active_bubble_offset = next_offset
				_active_height = next_height
				dirty = true

	# Editing freezes new invitations and fulfillment.
	if world.is_editing():
		if dirty:
			_publish_state()
			_redraw_if_needed()
		return

	# Free Drive keeps any existing wish visible calmly without spawning or
	# popping celebrations mid-drive (fulfillment happens after handback).
	if world.has_method("is_free_drive_active") and world.is_free_drive_active():
		if dirty:
			_publish_state()
			_redraw_if_needed()
		return

	# Check fulfillment of the active wish.
	if _active_place != null:
		if _place_has_resting_crate(_active_place):
			_fulfill(_active_place)
			return
		if dirty:
			_publish_state()
			_redraw_if_needed()
		return

	if dirty:
		_publish_state()
		_redraw_if_needed()

	if not has_crates:
		return

	_delay = maxf(0.0, _delay - delta)
	if _delay > 0.0:
		return

	var next_place := _pick_next_place(has_plain_crates)
	if next_place != null:
		_activate(next_place)


func _tick_cooldowns(delta: float) -> void:
	if _cooldowns.is_empty(): return
	var expired: Array = []
	for id in _cooldowns:
		var left: float = float(_cooldowns[id]) - delta
		if left <= 0.0:
			expired.append(id)
		else:
			_cooldowns[id] = left
	for id in expired:
		_cooldowns.erase(id)


func _advance_celebrations(delta: float) -> void:
	var kept: Array[Dictionary] = []
	for entry in _celebrations:
		var feat: Node2D = entry.feature
		if is_instance_valid(feat) and feat.visible and not feat.preview:
			entry.position = feat.global_position
			entry.bubble_offset = _bubble_offset_for(feat)
			entry.height = _height_for(feat)
		entry.elapsed = float(entry.elapsed) + delta
		if float(entry.elapsed) < float(entry.duration):
			kept.append(entry)
	_celebrations = kept
	_publish_state()
	if _overlay != null:
		_drawn_celebrating = not _celebrations.is_empty()
		_overlay.queue_redraw()


func _has_visible_crate() -> bool:
	for item in world._cargo:
		if is_instance_valid(item) and item.character_kind.is_empty() and item.visible:
			return true
	return false


func _has_visible_plain_crate() -> bool:
	for item in world._cargo:
		if is_instance_valid(item) and item.character_kind.is_empty() and item.visible and item.produce.is_empty():
			return true
	return false


func _is_eligible_place(feature, check_membership := true, has_plain_crate := true) -> bool:
	if not is_instance_valid(feature) or not feature.visible or feature.preview: return false
	if check_membership and feature not in world._features: return false
	if feature.kind == "garden":
		return has_plain_crate
	return feature.is_house() or feature.kind == "playground"


func _is_resting_crate(item) -> bool:
	if not is_instance_valid(item) or not item.character_kind.is_empty() or not item.visible: return false
	if item == world._dragged_cargo or item.is_moving(): return false
	return item.get_parent() == world._cargo_layer


func _delivery_anchor(feature: Node2D) -> Vector2:
	if feature.is_house():
		return feature.to_global(feature.door_local() + Vector2(0, 22.0))
	if feature.kind == "garden":
		return feature.to_global(Vector2(0, 118.0))
	if feature.kind == "playground":
		return feature.to_global(Vector2(0, 128.0))
	return feature.global_position


func _place_has_resting_crate(feature: Node2D) -> bool:
	var anchor := _delivery_anchor(feature)
	var bounds: Rect2 = feature.art_bounds()
	var plain_only: bool = feature.kind == "garden"
	for item in world._cargo:
		if not _is_resting_crate(item): continue
		if plain_only and not item.produce.is_empty(): continue
		var pos: Vector2 = item.global_position
		if pos.distance_to(anchor) <= DELIVERY_RADIUS:
			return true
		if bounds.has_point(feature.to_local(pos)):
			return true
	return false


func _pick_next_place(has_plain_crates := true) -> Node2D:
	var candidates: Array[Node2D] = []
	for feature in world._features:
		if not _is_eligible_place(feature, false, has_plain_crates): continue
		var id: int = feature.get_instance_id()
		if _cooldowns.has(id): continue
		if _place_has_resting_crate(feature): continue
		candidates.append(feature)
	if candidates.is_empty(): return null
	var best: Node2D = null
	var best_order := 2147483647
	var best_same_kind := true
	for feature in candidates:
		var id: int = feature.get_instance_id()
		var order: int = int(_visit_order.get(id, 0))
		var same_kind: bool = (feature.kind == _last_kind) if not _last_kind.is_empty() else false
		if best == null or order < best_order or (order == best_order and not same_kind and best_same_kind):
			best = feature
			best_order = order
			best_same_kind = same_kind
	return best


func _activate(feature: Node2D) -> void:
	_visit_seq += 1
	var id: int = feature.get_instance_id()
	_visit_order[id] = _visit_seq
	_last_kind = feature.kind
	_active_place = feature
	_active_id = id
	_active_spec = _spec_now()
	_active_pos = feature.global_position
	_active_bubble_offset = _bubble_offset_for(feature)
	_active_height = _height_for(feature)
	_publish_state()
	_redraw_if_needed()


func _clear_active() -> void:
	_active_place = null
	_active_id = 0
	_active_spec = ""
	_active_pos = Vector2.ZERO
	_active_bubble_offset = Vector2.ZERO


func _fulfill(feature: Node2D) -> void:
	var id: int = feature.get_instance_id()
	var pos: Vector2 = feature.global_position
	var bubble_offset := _bubble_offset_for(feature)
	var height := _height_for(feature)
	_clear_active()
	_cooldowns[id] = PLACE_COOLDOWN
	_delay = NEXT_WISH_DELAY
	_celebrations.append({
		"id": id,
		"feature": feature,
		"position": pos,
		"bubble_offset": bubble_offset,
		"height": height,
		"elapsed": 0.0,
		"duration": CELEBRATION_SECONDS,
	})
	_play_pop()
	_cheer_nearby_figures(feature)
	_publish_state()
	if _overlay != null:
		_drawn_celebrating = true
		_overlay.queue_redraw()


func _play_pop() -> void:
	if _pop_player != null and _pop_player.is_inside_tree():
		_pop_player.play()


func _cheer_nearby_figures(feature: Node2D) -> void:
	var center: Vector2 = feature.global_position
	var anchor := _delivery_anchor(feature)
	var bounds: Rect2 = feature.art_bounds().grow(40.0)
	var nearby: Array = []
	for item in world._cargo:
		if not is_instance_valid(item) or item.character_kind.is_empty() or not item.visible or item.inside(): continue
		if item == world._dragged_cargo: continue
		var pos: Vector2 = item.global_position
		if pos.distance_to(center) <= FIGURE_REACT_RADIUS or pos.distance_to(anchor) <= FIGURE_REACT_RADIUS or bounds.has_point(feature.to_local(pos)):
			nearby.append(item)
	nearby.sort_custom(func(a, b) -> bool: return a.global_position.distance_to(anchor) < b.global_position.distance_to(anchor))
	var cheered := 0
	var sounded := 0
	for item in nearby:
		if cheered >= MAX_CHEERING_FIGURES: break
		var make_sound := sounded < MAX_CHEERING_AUDIO
		if make_sound:
			item.react()
			sounded += 1
		if not make_sound and item.character_kind == "rabbit":
			item.wave()
		elif not item.hop():
			item.wave()
		cheered += 1


func _spec_now() -> String:
	return "crate_gift" if _christmas else "crate"


func _bubble_offset_for(feature: Node2D) -> Vector2:
	if feature.kind == "townhouse": return Vector2(0, -86.0)
	if feature.kind == "cottage" or feature.kind == "farm": return Vector2(0, -62.0)
	if feature.kind == "playground": return Vector2(0, -76.0)
	if feature.kind == "garden": return Vector2(0, -68.0)
	return Vector2(0, -62.0)


func _height_for(feature: Node2D) -> float:
	if feature.kind == "townhouse": return HOUSE_HEIGHT_TOWNHOUSE
	if feature.kind == "playground": return PLAYGROUND_HEIGHT
	if feature.kind == "garden": return GARDEN_HEIGHT
	return HOUSE_HEIGHT_DEFAULT


func _publish_state() -> void:
	if world == null or world.world_state == null: return
	var entries: Array[Dictionary] = []
	if _active_place != null and _is_eligible_place(_active_place):
		entries.append({
			"id": _active_id,
			"position": _active_pos,
			"height": _active_height,
			"spec": _active_spec,
			"celebration": -1.0,
		})
	for c in _celebrations:
		var t := clampf(float(c.elapsed) / maxf(0.01, float(c.duration)), 0.0, 1.0)
		entries.append({
			"id": int(c.id),
			"position": c.position,
			"height": float(c.height),
			"spec": "",
			"celebration": t,
		})
	world.world_state.crate_wishes = entries
	world.world_state.crate_wish_revision += 1


func _redraw_if_needed() -> void:
	if _overlay == null: return
	var spec := _active_spec if _active_place != null else ""
	var pos := _active_pos + _active_bubble_offset
	var celebrating := not _celebrations.is_empty()
	if spec == _drawn_spec and pos.is_equal_approx(_drawn_pos) and is_equal_approx(_wish_zoom, _drawn_zoom) and celebrating == _drawn_celebrating and not celebrating:
		return
	_drawn_spec = spec
	_drawn_pos = pos
	_drawn_zoom = _wish_zoom
	_drawn_celebrating = celebrating
	_overlay.queue_redraw()


func _draw_overlay() -> void:
	var scale_draw := maxf(1.0, 1.0 / maxf(0.05, _wish_zoom)) * 0.85
	if _active_place != null and _is_eligible_place(_active_place) and not _active_spec.is_empty():
		var at := _active_pos + _active_bubble_offset
		_overlay.draw_set_transform(at, 0.0, Vector2.ONE * scale_draw)
		WishArt.draw_bubble(_overlay, _active_spec, 1.0)
		_overlay.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for c in _celebrations:
		var t := clampf(float(c.elapsed) / maxf(0.01, float(c.duration)), 0.0, 1.0)
		var origin: Vector2 = c.position + c.bubble_offset
		var alpha := sin(t * PI) if t > 0.2 else clampf(t / 0.2, 0.0, 1.0)
		var gold := Color(1.0, 0.84, 0.36, alpha * 0.95)
		var soft := Color(1.0, 0.96, 0.72, alpha * 0.85)
		for i in 7:
			var angle := i * TAU / 7.0 + t * 1.1
			var spread := (10.0 + i * 3.0) * scale_draw + t * 22.0 * scale_draw
			var lift := (t * 44.0 + (i % 3) * 14.0) * scale_draw
			var star_pos := origin + Vector2(cos(angle) * spread * 0.85, sin(angle) * spread * 0.28 - lift)
			var size := (5.0 + (i % 2) * 2.2) * (1.0 - t * 0.35) * scale_draw
			_draw_sparkle(_overlay, star_pos, size, gold if i % 2 == 0 else soft)


static func _draw_sparkle(canvas: CanvasItem, center: Vector2, r: float, color: Color) -> void:
	var inner := r * 0.34
	var pts := PackedVector2Array()
	for i in 8:
		var angle := i * PI * 0.25 - PI * 0.5
		var dist := r if i % 2 == 0 else inner
		pts.append(center + Vector2.from_angle(angle) * dist)
	canvas.draw_colored_polygon(pts, color)
