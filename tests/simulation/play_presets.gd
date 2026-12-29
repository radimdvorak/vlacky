extends RefCounted
## The Presets profile: the three finished worlds of the menu (village, town, waterside) built by the
## game's own reset path from the seed, then lived in by the shared operations of play_ops.gd. Every
## seed goes through all three kinds (`KINDS` in play_simulation_test.gd fixes their order); the kind
## is recorded in the trace and in the report, so a replay rebuilds the same world.
const Build := preload("res://tests/simulation/play_build.gd")


## The world already stands (the harness reset it with this kind and seed). Counts of what really
## stands in it, for the report.
static func build(world, kind: String) -> Dictionary:
	var result: Dictionary = Build._counts(world)
	result["preset_kind"] = kind
	return result
