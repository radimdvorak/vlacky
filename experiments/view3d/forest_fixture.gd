extends RefCounted

## Forest tracks laid beside the traffic: `count` winding roads of 700 units, each
## drawn as a forest track. Every count has the same terrain extent and camera.
static func populate(world, count: int) -> void:
	world._landscape.cells[Vector2i(82, 34)] = "meadow"
	var paths: Array = world._roads.paths.duplicate()
	var strokes: Array = []
	for i in count:
		var points := PackedVector2Array()
		for step in 18:
			var x := 2900.0 + step * 40.0
			points.append(Vector2(x, 450.0 + i * 130.0 + sin(step * 0.7 + i) * 24.0))
		paths.append(points)
		strokes.append(points)
	if strokes.is_empty(): return
	world._roads.replace(paths)
	for points in strokes: world._roads.add_forest(points)
	world._landscape.invalidate_clearance()
	world.world_state.notify_edited()
