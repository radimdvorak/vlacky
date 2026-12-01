extends "res://tests/building_simulation_test.gd"
const ProfiledRoads := preload("res://tests/simulation/profiled_roads.gd")
var _timings: Array = []


func _step(op: Dictionary) -> bool:
	if _trace.steps.size() == 1:
		# Each seed starts in an empty isolated world, before any construction.
		_world._roads.set_script(ProfiledRoads)
		_world._roads.world = _world
	_world._roads.profile.clear()
	var started := Time.get_ticks_usec()
	var result := await super._step(op)
	_timings.append({"seed": _seed, "step": _trace.steps.size(), "pattern": op.pattern,
		"wall_ms": (Time.get_ticks_usec() - started) / 1000.0,
		"timings": _world._roads.profile.duplicate(true)})
	_write("road-profile.json", _timings)
	return result
