extends Node
## A tap on an observatory as a door to the sky: the dome opens, the 3D
## landscape is prepared if the tap came from the map, and the Sky Explorer
## is entered with this tower as its origin (the glide, the observation and
## the camera belong to the explorer and ViewMode). Nothing here is saved
## or enters Undo; Back and Escape reach it only through `Main._back_step`.

const ViewMode := preload("res://scripts/view3d/view_mode.gd")
const AstronomicalSky := preload("res://scripts/view3d/astronomical_sky.gd")
## IDLE; REFUSED: a third open, then shut; OPENING and PREPARING: a pending
## entry; INSIDE: the explorer glides or observes. Cancelling by a press is
## owned here for every stage up to the end of the glide (`_input`), and the
## pointer that cancelled never starts a visit with its own release.
enum { IDLE, REFUSED, OPENING, PREPARING, INSIDE }
const REFUSED_OPEN := 0.33
const REFUSED_WAIT := 0.9
## Eye height above the tower's ground, metres: just over the dome (top 1.75).
const EYE_HEIGHT := 2.35

var state := IDLE
var from_map := false
var _world: Node2D
var _feature: Node2D
var _generation := 0
var _wait := 0.0
## Pointers (touch index, -1 the mouse) whose press cancelled a visit.
var _spent: Dictionary = {}
var _releasing := -2


func _init(owner_world: Node2D) -> void:
	_world = owner_world


## An entry not yet under way: the view has not been handed to the explorer.
func pending() -> bool:
	return state == OPENING or state == PREPARING


func tap(feature: Node2D) -> void:
	if state == INSIDE or _spent.has(_releasing): return
	if state != IDLE: _close()
	_feature = feature
	_generation = _world.world_state.generation
	from_map = not _world.in_3d()
	_wait = 0.0
	if not _observable():
		state = REFUSED
		feature.set_dome_open(REFUSED_OPEN)
		return
	state = OPENING
	feature.open_dome()


func _gliding() -> bool:
	if state != INSIDE: return false
	var explorer = _world.view_mode._explorer
	return explorer.from_observatory() and explorer.approaching


## Drops a pending entry or turns back from the glide, and returns whether
## there was either. From the map a preparation under way ends on the map.
func cancel() -> bool:
	if _gliding():
		_world.view_mode.leave_observation()  # `_on_left` closes the visit.
		return true
	if not pending(): return false
	var back_to_map := state == PREPARING and from_map
	_close()
	if back_to_map and _world.view_mode != null: _world.view_mode.set_mode(ViewMode.MAP)
	return true


## An outside change (Undo, a new world): also ends the glide or observation.
func abort() -> void:
	if state == INSIDE: _world.view_mode.leave_observation()
	elif not cancel() and state == REFUSED: _close()


func _close() -> void:
	state = IDLE
	if is_instance_valid(_feature): _feature.close_dome()
	_feature = null


## The live 3D sky answers in 3D; on the map the same rule is evaluated
## from the world, without building or switching anything.
func _observable() -> bool:
	if _world.in_3d():
		var sky = _world.view_mode.view.astronomical_sky
		return sky != null and sky.explorer_available()
	return AstronomicalSky.observable(_world.world_state, _world.sky_state)


func _alive() -> bool:
	return is_instance_valid(_feature) and _world._features.has(_feature) and _world.world_state.generation == _generation


func _process(delta: float) -> void:
	if state == IDLE: return
	if not _alive():
		abort()
		if state != IDLE: _close()
		return
	if pending() and _world.has_modal_open():
		cancel()
		return
	match state:
		REFUSED:
			if _feature.dome_open < REFUSED_OPEN - 0.001: return
			_wait += delta
			if _wait >= REFUSED_WAIT: _close()
		OPENING:
			if _world.in_3d() == from_map:
				cancel()  # The view changed under the opening dome.
				return
			if _feature.dome_open < 0.999: return
			# The sky may have gone while the dome opened: no view change then.
			if not _observable():
				_close()
				return
			state = PREPARING
			if from_map: _world.set_view_mode(ViewMode.LANDSCAPE)
		PREPARING:
			_enter()


func _enter() -> void:
	var view: ViewMode = _world.view_mode
	if view.preparing: return
	if view.mode != ViewMode.LANDSCAPE:
		_close()  # The player asked for another view; leave them there.
		return
	# A view just shown has not faded its stars in yet.
	view.apply_sky_mode()
	# The slit faces local +Y on the map, turned by the live dome azimuth. The
	# camera comes in from that side and keeps going, so the heading is opposite.
	var turn: float = _feature.dome_turn - _feature.global_rotation
	var origin := {
		"base": view.view.point(_feature.global_transform * _feature.Art.GROUND_CENTER),
		"eye_height": EYE_HEIGHT,
		"az_deg": fposmod(-rad_to_deg(turn), 360.0),
		"left": _on_left,
	}
	state = INSIDE
	if not view.enter_observation(origin):
		var home := from_map
		_close()
		if home: view.set_mode(ViewMode.MAP)


## The explorer has handed the camera back; `go_home` is false when a view
## change of the player's own ended it.
func _on_left(go_home: bool) -> void:
	var home := go_home and from_map
	_close()
	if home: _world.view_mode.set_mode(ViewMode.MAP)


## Sees presses before ViewMode and Main, so a static rebuild (ViewMode then
## ignores input) cannot lose one. A pending entry is dropped and the press
## goes on to do its own work; during the glide the press is consumed, like
## every other input there. A press that only resumes a paused game, or that
## belongs to a modal panel, leaves the glide alone.
func _input(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION: return
	if not (event is InputEventScreenTouch or event is InputEventMouseButton): return
	var pointer: int = event.index if event is InputEventScreenTouch else -1
	if not event.pressed:
		_releasing = pointer
		return
	_spent.erase(pointer)
	if _gliding():
		if _world.simulation_paused or not _world._resume_pointers.is_empty() or _world.has_modal_open(): return
		get_viewport().set_input_as_handled()
	if cancel(): _spent[pointer] = true
