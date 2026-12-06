extends RefCounted
## Stateful grammar: choose endpoints and middles of the world that really exists.
## Every gesture carries the aid combination it is drawn with; the harness reaches it through the real toolbar buttons,
## so a replay of the same operations sets the same toolbar state.
const ORDER := [
	"rail_extend", "road_extend", "rail_branch", "road_t", "rail_join", "road_x", "rail_loop", "road_loop", "road_retrace", "rail_cross", "history", "road_cancel", "rail_cancel", "rail_erase", "road_erase", "rail_connect_ends", "road_connect_ends", "road_parallel", "road_ride", "rail_repair",
	"aid_grid", "aid_sidewalk", "aid_sidewalk", "aid_sidewalk", "aid_magnet",
	"road_bend", "road_t", "history", "forest_road", "walk_free", "walk_join", "history", "walk_erase", "stream_cross",
	"house_cottage", "history", "house_townhouse", "house_farm", "garden", "playground", "lamp_row",
	"hand_move", "hand_move_magnet", "hand_trash", "walk_cancel", "house_cancel", "lamp_cancel", "hand_cancel",
	"aid_grid", "aid_magnet", "history",
]
## Toolbar tool of each new pattern. Rail and road patterns keep the older grammar below.
const TOOL_OF := {
	"road_bend": "road", "forest_road": "forest_road", "walk_free": "walkway", "walk_join": "walkway", "walk_cancel": "walkway",
	"walk_erase": "walkway_erase", "stream_cross": "stream", "house_cottage": "cottage", "house_townhouse": "townhouse",
	"house_farm": "farm", "house_cancel": "cottage", "garden": "garden", "playground": "playground", "lamp_row": "lamp",
	"lamp_cancel": "lamp", "hand_move": "hand", "hand_move_magnet": "hand", "hand_trash": "hand", "hand_cancel": "hand",
}
## Tools whose toolbar state (grid, magnet, sidewalk) can change what they draw.
const AID_TOOLS := ["road", "forest_road", "walkway", "cottage", "townhouse", "farm", "garden", "playground", "lamp", "hand"]
const PLACE_TOOLS := ["cottage", "townhouse", "farm", "garden", "playground", "lamp", "hand"]

var rng := RandomNumberGenerator.new()
var origin := Vector2.ZERO
var angle := 0.0


func _init(seed_value: int) -> void:
	rng.seed = seed_value
	origin = Vector2(rng.randi_range(-800, 800), rng.randi_range(-800, 800))
	angle = rng.randf_range(-PI, PI)


## Aids the seed starts with; the harness reaches them with real taps before the first step.
func initial_aids() -> Dictionary:
	return {"grid": rng.randi_range(0, 2), "magnet": rng.randi_range(0, 1), "sidewalk": rng.randi_range(0, 2)}


func next(world, step: int) -> Dictionary:
	if step < 2:
		var y := 0 if step == 0 else 600
		return stroke("rail_base" if step == 0 else "road_base", "rail" if step == 0 else "road", [origin + Vector2(-400, y).rotated(angle), origin + Vector2(400, y).rotated(angle)])
	var pattern: String = ORDER[step - 2] if step - 2 < ORDER.size() else ORDER[rng.randi_range(0, ORDER.size() - 1)]
	if pattern == "history": return {"kind": "history", "pattern": pattern}
	if pattern.begins_with("aid_"): return _aid(world, pattern)
	if TOOL_OF.has(pattern): return _placed(world, step, pattern)
	return _rail_road(world, step, pattern)


## Current toolbar state as the replay records it.
static func current_aids(world) -> Dictionary:
	return {"grid": int(world._toolbar.grid_mode), "magnet": int(world._toolbar.magnet_enabled), "sidewalk": int(world._toolbar.sidewalk_mode)}


func _aid(world, pattern: String) -> Dictionary:
	var aids := current_aids(world)
	if pattern == "aid_grid": aids.grid = (aids.grid + 1) % 3
	elif pattern == "aid_magnet": aids.magnet = 1 - aids.magnet
	else: aids.sidewalk = (aids.sidewalk + 1) % 3
	return {"kind": "aid", "pattern": pattern, "aids": aids, "input": "touch" if rng.randf() > 0.5 else "mouse"}


## Strokes and placements of the newer tools: footpaths, forest roads, streams, houses, plots, lamp rows and Hand moves.
func _placed(world, step: int, pattern: String) -> Dictionary:
	var tool: String = TOOL_OF[pattern]
	var points: Array = []
	var feature = null
	var extra := {}
	match pattern:
		"road_bend":
			var near := _beside_road(world, 60, 120)
			var leg: Vector2 = near.tangent * rng.randf_range(150, 230)
			points = [near.point, near.point + leg, near.point + leg + near.normal * rng.randf_range(120, 190)]
		"forest_road":
			var on := _beside_road(world, 0, 0)
			points = [on.point, on.point + on.normal * 100 + on.tangent * 70, on.point + on.normal * rng.randf_range(180, 260)]
		"walk_free", "walk_cancel":
			points = _walk_free_points(world)
		"walk_join":
			var paths: Array = world._walkways.paths
			if paths.is_empty():
				pattern = "walk_join_fallback"
				points = _walk_free_points(world)
			else:
				var path: PackedVector2Array = paths[rng.randi_range(0, paths.size() - 1)]
				var end: Vector2 = path[path.size() - 1]
				var dir: Vector2 = (end - path[path.size() - 2]).normalized()
				points = [end, end + dir * rng.randf_range(120, 180), end + dir * rng.randf_range(120, 180) + dir.orthogonal() * rng.randf_range(60, 120)]
		"walk_erase":
			tool = "walkway_erase"
			var walks: Array = world._walkways.paths
			if walks.is_empty():
				pattern = "walk_erase_fallback"
				var spot := _beside_road(world, 0, 0)
				points = [spot.point - spot.normal * 55, spot.point + spot.normal * 55]
			else:
				var walk: PackedVector2Array = walks[rng.randi_range(0, walks.size() - 1)]
				var index := rng.randi_range(0, walk.size() - 2)
				var middle: Vector2 = walk[index].lerp(walk[index + 1], 0.5)
				var across: Vector2 = (walk[index + 1] - walk[index]).orthogonal().normalized()
				points = [middle - across * 55, middle + across * 55]
		"stream_cross":
			var across_road := _beside_road(world, 0, 0)
			var reach := rng.randf_range(150, 230)
			points = [across_road.point - across_road.normal * reach, across_road.point + across_road.normal * reach]
		"house_cottage", "house_townhouse", "house_farm", "house_cancel":
			points = [_beside_settlement(world, 30, 60).point]
		"garden", "playground":
			points = [_beside_settlement(world, 60, 100).point]
		"lamp_row", "lamp_cancel":
			# Within reach of the road side, so that the lamp stroke follows the road (see Lamp.snap_route).
			var lane := _beside_road(world, 40, 40)
			var direction: float = 1.0 if rng.randf() > 0.5 else -1.0
			var length := rng.randf_range(160, 300)
			points = [lane.point, lane.point + lane.tangent * direction * length * 0.5, lane.point + lane.tangent * direction * length]
		"hand_move", "hand_move_magnet", "hand_trash", "hand_cancel":
			feature = _pick_feature(world)
			if feature == null:
				pattern += "_fallback"
				tool = "cottage"
				points = [_beside_road(world, 70, 140).point]
			else:
				var from: Vector2 = feature.position
				var direction := Vector2.RIGHT.rotated(rng.randf_range(-PI, PI))
				points = [from, from + direction * (60 if pattern == "hand_trash" else rng.randf_range(120, 240))]
				if pattern == "hand_trash":
					# The remove target sits in the toolbar, so its screen position is fixed; the drop goes there.
					var trash: Vector2 = world._toolbar._remove.get_global_rect().get_center()
					extra["release_screen"] = [trash.x, trash.y]
	var result := stroke(pattern, tool, points)
	result.merge(extra)
	if tool == "hand" and pattern.begins_with("hand_move_magnet") and feature != null:
		result.input = "touch"
		result["second_magnet"] = true
	return _finish(world, step, pattern, result)


func _walk_free_points(world) -> Array:
	var start := origin + Vector2(rng.randf_range(-700, 700), rng.randf_range(-700, 700))
	var first := start + Vector2.RIGHT.rotated(angle) * rng.randf_range(180, 260)
	return [start, first, first + Vector2.DOWN.rotated(angle) * rng.randf_range(120, 200)]


## Grammar of rail and road strokes, as used before the newer tools were added.
func _rail_road(world, step: int, pattern: String) -> Dictionary:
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
			return _finish(world, step, pattern, stroke(pattern, tool, [pair[0].position, pair[0].position + pair[0].direction * reach, pair[1].position + pair[1].direction * reach, pair[1].position]))
		pattern += "_fallback"
	var curve: Curve2D
	if rail and not world._tracks.is_empty(): curve = world._tracks[rng.randi_range(0, world._tracks.size() - 1)].curve
	elif not rail and not world._roads.network.curves.is_empty(): curve = world._roads.network.curves[rng.randi_range(0, world._roads.network.curves.size() - 1)]
	if curve == null:
		var p := origin + Vector2(rng.randf_range(-700, 700), rng.randf_range(-700, 700))
		return _finish(world, step, pattern + "_fallback", stroke(pattern + "_fallback", tool, [p, p + Vector2(400, 0).rotated(angle)]))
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
	elif pattern.ends_with("ride"):
		# Along an existing road, either way: the stroke rides it, so only the footpaths of its aid can be new.
		points = []
		var ride_from := rng.randf_range(0.1, 0.4)
		var ride_to := rng.randf_range(0.6, 0.9)
		for i in 9: points.append(curve.sample_baked(length * lerpf(ride_from, ride_to, i / 8.0)))
		if rng.randf() > 0.5: points.reverse()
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
	return _finish(world, step, pattern, stroke(pattern, tool, points))


## Aids are drawn per gesture: a stroke gets its grid, magnet and sidewalk states, and the harness taps the difference.
## Placements mostly keep the magnet on, since it is what lays their entrance footpath.
func _finish(world, step: int, pattern: String, result: Dictionary) -> Dictionary:
	if AID_TOOLS.has(result.tool):
		var aids := current_aids(world)
		aids.grid = rng.randi_range(0, 2)
		if PLACE_TOOLS.has(result.tool): aids.magnet = 1 if pattern.begins_with("hand_move_magnet") or result.tool == "lamp" or rng.randf() < 0.75 else 0
		# A ride along an existing road is drawn with the footpath aid on, so it always has footpaths to lay.
		if result.tool == "road": aids.sidewalk = rng.randi_range(1, 2) if pattern.ends_with("ride") else rng.randi_range(0, 2)
		result["aids"] = aids
	# A cancelled gesture is cut by Escape early in the run, later by any of the three real cancels.
	if pattern.ends_with("cancel"):
		result.cancel = "escape" if step < 20 else ["escape", "second_finger", "focus"][rng.randi_range(0, 2)]
		if result.cancel == "second_finger": result.input = "touch"
	return result


## A point beside a random road, with the road's direction and the side normal. Without a road it is a free point.
func _beside_road(world, low: float, high: float) -> Dictionary:
	var curves: Array = world._roads.network.curves
	if curves.is_empty():
		return {"point": origin + Vector2(rng.randf_range(-700, 700), rng.randf_range(-700, 700)), "tangent": Vector2.RIGHT.rotated(angle), "normal": Vector2.DOWN.rotated(angle)}
	var curve: Curve2D = curves[rng.randi_range(0, curves.size() - 1)]
	var at := curve.sample_baked_with_rotation(curve.get_baked_length() * rng.randf_range(0.25, 0.75))
	var side := 1.0 if rng.randf() > 0.5 else -1.0
	var normal: Vector2 = at.y * side
	return {"point": at.origin + normal * rng.randf_range(low, high), "tangent": at.x, "normal": normal}


## A carried object: a house, garden, playground or lamp. The selected house's rotation handle would take a press at its centre.
## A point beside a footpath (where its entrance can snap to the footpath) or, mostly when none is near, beside a road.
func _beside_settlement(world, low: float, high: float) -> Dictionary:
	var walks: Array = world._walkways.paths
	if walks.is_empty() or rng.randf() < 0.4: return _beside_road(world, low, high)
	var path: PackedVector2Array = walks[rng.randi_range(0, walks.size() - 1)]
	var index := rng.randi_range(0, path.size() - 2)
	var along: Vector2 = (path[index + 1] - path[index]).normalized()
	var normal := along.orthogonal() * (1.0 if rng.randf() > 0.5 else -1.0)
	var on: Vector2 = path[index].lerp(path[index + 1], rng.randf())
	return {"point": on + normal * rng.randf_range(low, high), "tangent": along, "normal": normal}


func _pick_feature(world):
	var choices: Array = world._features.filter(func(feature): return is_instance_valid(feature) and (feature.is_house() or feature.kind in ["garden", "playground", "lamp"]) and not world._house_rotation.hit_test(feature.position))
	if choices.is_empty(): return null
	return choices[rng.randi_range(0, choices.size() - 1)]


func stroke(pattern: String, tool: String, points: Array) -> Dictionary:
	var encoded: Array = []
	for point in points: encoded.append([point.x, point.y])
	return {"kind": "stroke", "pattern": pattern, "tool": tool, "points": encoded, "input": "touch" if rng.randf() > 0.5 else "mouse", "zoom": [0.4, 0.75, 1.0, 1.5, 2.5][rng.randi_range(0, 4)], "cancel": ""}
