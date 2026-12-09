extends Node
## The world invites the child now and then: a person or animal standing on a platform
## waves at a train coming by. At most one wave at a time, only in the visible part of
## the world, only after a longer quiet, never while paused, drawing or carrying.
const Boat := preload("res://scripts/boat.gd")
const Probe := preload("res://scripts/cpu_probe.gd")
const CHECK_EVERY := 0.5
const QUIET := 14.0
const REACH := 420.0
var world
var _clock := 0.0
var _quiet := 8.0


func _process(delta: float) -> void:
	if Probe.detail_enabled:
		Probe.d_begin("proc:waiting_invitations.gd")
		_run_process(delta)
		Probe.d_end()
		return
	_run_process(delta)


func _run_process(delta: float) -> void:
	_quiet += delta
	_clock += delta
	if _clock < CHECK_EVERY: return
	_clock = 0.0
	if _quiet < QUIET or _busy(): return
	var thing = _waiting_figure()
	if thing != null and thing.wave(): _quiet = 0.0


func _busy() -> bool:
	return world.simulation_paused or world._drawing != null or world._erasing or world._streaming or world._road_drawing or world._dragged_cargo != null or world._active_index != -1 or world._wagon_drag != null or world._station_preview != null or world._feature_preview != null


## Something that can answer a train coming by (a figure on a platform or a bench, a
## rabbit on the ground, an empty wagon standing by), or null.
func _waiting_figure():
	var view: Rect2 = world._visible_world_rect()
	var found: Array = []
	for item in world._cargo:
		if not is_instance_valid(item) or item.character_kind.is_empty() or not item.visible or item.inside(): continue
		if item.is_moving() or item.wave_left > 0.0 or item == world._dragged_cargo or "load_item" in item.get_parent() or item.get_parent() is Boat: continue
		var parent = item.get_parent()
		var on_platform: bool = parent.has_method("helper_spots")
		var on_bench: bool = item.play_slot == "bench"
		if not (on_platform or on_bench or (item.character_kind == "rabbit" and item.play_slot.is_empty())): continue
		if on_platform and not item.play_slot.is_empty(): continue
		if _train_near(item.global_position, parent if on_platform else null, view): found.append(item)
	for train in world._trains:
		if not train.stopped or train.cars.size() < 2: continue
		for i in range(1, train.cars.size()):
			var wagon = train.cars[i]
			if wagon.load_item == null and wagon.sway_left <= 0.0 and _train_near(wagon.global_position, train, view): found.append(wagon)
	return null if found.is_empty() else found[randi() % found.size()]


## Whether another train drives toward `spot` (a station or a train to ignore), in view.
func _train_near(spot: Vector2, ignore, view: Rect2) -> bool:
	if not view.has_point(spot): return false
	for train in world._trains:
		if train.stopped or train.cars.is_empty() or (ignore != null and (train == ignore or train._waiting_station == ignore)): continue
		var distance: float = train.cars[0].global_position.distance_to(spot)
		if distance < REACH and distance > 60.0: return true
	return false
