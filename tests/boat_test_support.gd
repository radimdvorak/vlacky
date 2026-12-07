extends RefCounted
## Shared lake and boat placement helpers for boat test suites.

const Main := preload("res://scripts/main.gd")
const Boat := preload("res://scripts/boat.gd")
const Action := Main.Toolbar.Action
const WATER := Vector2(640, 380)


static func lake(t, centre := WATER, radii := Vector2(205, 140), steps := 40) -> void:
	var shore: Array[Vector2] = []
	for i in steps:
		shore.append(centre + Vector2.from_angle(TAU * i / steps) * radii)
	t._tool(Action.LAKE)
	t._stroke(shore)


static func boat_on(t, point: Vector2) -> Boat:
	t._tool(Action.BOAT)
	t._stroke([point])
	return t._world._boats[-1] if not t._world._boats.is_empty() else null
