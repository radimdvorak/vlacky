extends Node
## A crate of harvest (carrots, apples) that lies on a platform of a station, a stop or a terminal is
## taken by a person or an animal standing near: it walks over, the crate is gone and the
## figure is glad. Never while the child is busy; whatever is carried or on a vehicle is left alone.
const HistoryState := preload("res://scripts/history_state.gd")
const CHECK_EVERY := 0.5
## How long a crate must lie still before somebody takes it (so the child sees it arrive).
const PATIENCE := 2.5
const REACH := 190.0
const WALK_SPEED := 60.0
var world
var _clock := 0.0
var _lying: Dictionary = {}  # crate id -> seconds it has lain there
var _busy_figures: Array = []


func _process(delta: float) -> void:
	_clock += delta
	if _clock < CHECK_EVERY: return
	var elapsed := _clock
	_clock = 0.0
	_busy_figures = _busy_figures.filter(func(item) -> bool: return is_instance_valid(item) and item.is_moving())
	if world.simulation_paused or _busy() or _driving():
		_lying.clear()
		return
	var live: Dictionary = {}
	for crate in world._cargo.duplicate():
		if not _lying_crate(crate): continue
		var id: int = crate.get_instance_id()
		live[id] = true
		_lying[id] = _lying.get(id, 0.0) + elapsed
		if _lying[id] < PATIENCE: continue
		if _send_taker(crate): _lying.erase(id)
	for id in _lying.keys():
		if not live.has(id): _lying.erase(id)


func _busy() -> bool:
	return world.is_editing()


## While the child drives a toy car, no background pickup may capture history
## (that would end the drive mid-hold): the crate simply waits, calmly, and
## the pickup happens after the handback instead.
func _driving() -> bool:
	return world != null and world.has_method("is_free_drive_active") and world.is_free_drive_active()


## A crate with a harvest that lies on a platform. On the meadow it is left alone, so that
## the child can carry it to a train or a bus.
func _lying_crate(crate) -> bool:
	if not is_instance_valid(crate) or crate.produce.is_empty() or not crate.character_kind.is_empty() or not crate.visible: return false
	if crate == world._dragged_cargo or crate.is_moving(): return false
	var parent = crate.get_parent()
	return parent != null and not "load_item" in parent and parent.has_method("platform_hit_test")


## The person or animal that can reach the crate: standing on the same ground, close by.
func _nearest_figure(crate):
	var best = null
	var nearest := REACH
	var parent = crate.get_parent()
	for item in world._cargo:
		if not is_instance_valid(item) or item.character_kind.is_empty() or not item.visible or item.inside(): continue
		if item.get_parent() != parent or item.is_moving() or item in _busy_figures or item == world._dragged_cargo: continue
		if not item.play_slot.is_empty(): continue
		var distance: float = item.position.distance_to(crate.position)
		if distance <= nearest:
			nearest = distance
			best = item
	return best


func _send_taker(crate) -> bool:
	var figure = _nearest_figure(crate)
	if figure == null: return false
	var target: Vector2 = crate.position + Vector2(-16, 6)
	_busy_figures.append(figure)
	figure.walk_to(target, clampf(figure.position.distance_to(target) / WALK_SPEED, 0.3, 3.0), func() -> void: _take(figure, crate))
	return true


## At the crate: it is taken (hidden, so Zpět can bring it back) and the figure answers.
func _take(figure, crate) -> void:
	_busy_figures.erase(figure)
	if not is_instance_valid(figure) or not is_instance_valid(crate): return
	if crate not in world._cargo or crate.get_parent() != figure.get_parent(): return
	# The child began something (or started driving) while the figure walked:
	# leave the crate and do not touch the history of that action; the figure
	# tries again later.
	if _busy() or _driving(): return
	# Taking the crate is a change of the world, so that Zpět brings it back.
	world._action_before = world._capture_history_state() if world.record_object_history else {}
	world._cargo.erase(crate)
	crate.hide()
	figure.react()
	figure.hop()
	world._commit_object_action()
	world._action_before = {}
