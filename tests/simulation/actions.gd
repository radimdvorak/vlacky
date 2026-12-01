extends RefCounted
## Stateful grammar: choose endpoints/middles of the world that really exists.
const ORDER := ["rail_extend", "road_extend", "rail_branch", "road_t", "rail_join", "road_x", "rail_loop", "road_loop", "road_retrace", "rail_cross", "history", "road_cancel", "rail_cancel", "rail_erase", "road_erase", "rail_connect_ends", "road_connect_ends", "road_parallel", "rail_repair"]
var rng := RandomNumberGenerator.new()
var origin := Vector2.ZERO
var angle := 0.0


func _init(seed_value: int) -> void:
	rng.seed = seed_value
	origin = Vector2(rng.randi_range(-800, 800), rng.randi_range(-800, 800))
	angle = rng.randf_range(-PI, PI)


func next(world, step: int) -> Dictionary:
	var pattern: String
	if step < 2:
		var y := 0 if step == 0 else 600
		return stroke("rail_base" if step == 0 else "road_base", "rail" if step == 0 else "road", [origin + Vector2(-400, y).rotated(angle), origin + Vector2(400, y).rotated(angle)])
	pattern = ORDER[step - 2] if step - 2 < ORDER.size() else ORDER[rng.randi_range(0, ORDER.size() - 1)]
	if pattern == "history": return {"kind": "history", "pattern": pattern}
	var rail := pattern.begins_with("rail")
	var tool := "rail" if rail else "road"
	if pattern.ends_with("connect_ends"):
		var ends: Array = []
		if rail:
			for track in world._tracks:
				if track.closed: continue
				for start in [true, false]:
					var at: Transform2D = track.curve.sample_baked_with_rotation(0 if start else track.length())
					ends.append({"owner": track, "position": at.origin, "direction": at.x * (-1 if start else 1)})
		else:
			for end in world._roads.free_ends: ends.append({"owner": end.road, "position": end.position, "direction": end.direction})
		var pairs: Array = []
		for a in ends:
			for b in ends:
				var distance: float = a.position.distance_to(b.position)
				if a.owner != b.owner and distance > 100 and distance < 900: pairs.append([a, b])
		if not pairs.is_empty():
			var pair: Array = pairs[rng.randi_range(0, pairs.size() - 1)]
			var reach: float = pair[0].position.distance_to(pair[1].position) * 0.35
			return stroke(pattern, tool, [pair[0].position, pair[0].position + pair[0].direction * reach, pair[1].position + pair[1].direction * reach, pair[1].position])
		pattern += "_fallback"
	var curve: Curve2D
	if rail and not world._tracks.is_empty(): curve = world._tracks[rng.randi_range(0, world._tracks.size() - 1)].curve
	elif not rail and not world._roads.network.curves.is_empty(): curve = world._roads.network.curves[rng.randi_range(0, world._roads.network.curves.size() - 1)]
	if curve == null:
		var p := origin + Vector2(rng.randf_range(-700, 700), rng.randf_range(-700, 700))
		return stroke(pattern + "_fallback", tool, [p, p + Vector2(400, 0).rotated(angle)])
	var length := curve.get_baked_length()
	var fraction := rng.randf_range(0.25, 0.75)
	var at := curve.sample_baked_with_rotation(length * fraction)
	var p := at.origin
	var side := 1.0 if rng.randf() > 0.5 else -1.0
	var n := at.y * side
	var reach := rng.randf_range(180, 350)
	var points: Array
	if pattern.ends_with("extend"):
		var start := rng.randf() > 0.5
		var end := curve.sample_baked_with_rotation(0 if start else length)
		var outward := end.x * (-1 if start else 1)
		points = [end.origin, end.origin + outward * 100, end.origin + outward * reach + n * rng.randf_range(-80, 80)]
	elif pattern.ends_with("join"):
		points = [p + n * reach, p + n * 100 + at.x * 70, p]
	elif pattern.ends_with("branch") or pattern.ends_with("_t"):
		points = [p, p + n * 100 + at.x * 70, p + n * reach]
	elif pattern.ends_with("_x") or pattern.ends_with("cross"):
		points = [p - n * reach, p, p + n * reach]
	elif pattern.ends_with("loop"):
		var center := origin + Vector2(rng.randf_range(-900, 900), -700)
		points = []
		for i in 25: points.append(center + Vector2.from_angle(i * TAU / 24) * 170)
	elif pattern.ends_with("retrace"):
		points = []
		for i in 9: points.append(curve.sample_baked(length * lerpf(0.2, 0.8, i / 8.0)))
	elif pattern.ends_with("parallel"):
		points = []
		var gap: float = [20, 50, 80, 120][rng.randi_range(0, 3)]
		for i in 9:
			var sample := curve.sample_baked_with_rotation(length * lerpf(0.2, 0.8, i / 8.0))
			points.append(sample.origin + sample.y * gap)
	elif pattern.ends_with("repair"):
		tool = "repair"
		points = [curve.sample_baked(length * 0.25), p + n * 100, curve.sample_baked(length * 0.75)]
	elif pattern.ends_with("erase"):
		tool += "_erase"
		points = [p - n * 55, p + n * 55]
	else:
		var start := origin + Vector2(rng.randf_range(-900, 900), rng.randf_range(-900, 900))
		points = [start, start + Vector2(250, 50).rotated(angle)]
	var result := stroke(pattern, tool, points)
	if pattern.ends_with("cancel"):
		result.cancel = "escape" if step < 20 else ["escape", "second_finger", "focus"][rng.randi_range(0, 2)]
		if result.cancel == "second_finger": result.input = "touch"
	return result


func stroke(pattern: String, tool: String, points: Array) -> Dictionary:
	var encoded: Array = []
	for point in points: encoded.append([point.x, point.y])
	return {"kind": "stroke", "pattern": pattern, "tool": tool, "points": encoded, "input": "touch" if rng.randf() > 0.5 else "mouse", "zoom": [0.4, 0.75, 1.0, 1.5, 2.5][rng.randi_range(0, 4)], "cancel": ""}
