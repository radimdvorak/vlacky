extends RefCounted
## Pure geometry checks of the automatic traffic light module
## (scripts/traffic_lights.gd): orientation-independent phase grouping for
## X, skewed X, T and Y junctions. The live signal behaviour is checked in
## tests/play_roads_test.gd (`_traffic_lights`).

const TrafficLights := preload("res://scripts/traffic_lights.gd")


static func _axes(angles: Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	for angle in angles: result.append(Vector2.from_angle(angle))
	return result


static func _group_sets(groups: Array) -> Array:
	var sets: Array = groups.map(func(group): return PackedInt32Array(group))
	sets.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a.size() < b.size()))
	return sets


static func run(check: Callable) -> void:
	# A right-angled X: opposite arms share a phase; with equal dots the
	# pair holding the smallest arm angle (-PI, the west arm) comes first.
	var cross := _axes([0.0, PI / 2.0, PI, -PI / 2.0])
	check.call(TrafficLights.phase_groups(cross) == [[0, 2], [1, 3]], "90-degree X groups opposite arms, smallest-angle pair first")
	# The same X turned by 45 degrees (and by 90) keeps the same arm pairs.
	var turned := _axes([PI / 4.0, PI * 3.0 / 4.0, PI * 5.0 / 4.0, PI * 7.0 / 4.0])
	check.call(_group_sets(TrafficLights.phase_groups(turned)) == _group_sets(TrafficLights.phase_groups(cross)), "45-degree rotated X keeps the same phase pairs")
	var turned90 := _axes([PI / 2.0, PI, PI * 3.0 / 2.0, 0.0])
	check.call(_group_sets(TrafficLights.phase_groups(turned90)) == _group_sets(TrafficLights.phase_groups(cross)), "90-degree rotated X keeps the same phase pairs")
	# An oblique X (both pairs straight, neither axis-aligned).
	var oblique := _axes([0.3, 0.3 + PI / 2.0, 0.3 + PI, 0.3 - PI / 2.0])
	check.call(TrafficLights.phase_groups(oblique).size() == 2 and TrafficLights.phase_groups(oblique).all(func(group): return group.size() == 2), "Oblique X forms two 2-arm phases")
	# A skewed fan: one opposite pair is too bent to share green and splits,
	# the straighter pair still runs together and comes first.
	var skewed := _axes([0.0, 0.7, 1.66, 2.44])
	check.call(TrafficLights.phase_groups(skewed) == [[1, 3], [0], [2]], "Skewed X splits the bent pair and keeps the straight pair first")
	# A fan where both opposite pairs are bent: every arm alone, cyclically.
	var fan := _axes([0.0, 0.35, PI / 2.0, PI / 2.0 + 0.35])
	check.call(TrafficLights.phase_groups(fan) == [[0], [1], [2], [3]], "Doubly bent X gives every arm its own phase")
	# Standard T, at several rotations: the through road runs together.
	check.call(TrafficLights.phase_groups(_axes([0.0, PI, -PI / 2.0])) == [[0, 1], [2]], "T junction: through road first, stem second")
	check.call(TrafficLights.phase_groups(_axes([PI / 2.0, -PI / 2.0, 0.0])) == [[0, 1], [2]], "Rotated T junction keeps through road together")
	check.call(TrafficLights.phase_groups(_axes([-PI / 2.0, 0.0, PI])) == [[1, 2], [0]], "T junction with the stem first still groups the through road")
	# A Y with 120-degree arms: the first straightest pair runs together.
	check.call(TrafficLights.phase_groups(_axes([0.0, TAU / 3.0, TAU * 2.0 / 3.0])) == [[0, 1], [2]], "Y junction pairs its straightest arms")
	# An unusual 3-arm fan with no straight pair: three single phases,
	# ordered cyclically by angle.
	check.call(TrafficLights.phase_groups(_axes([0.0, 0.87, 1.75])) == [[0], [1], [2]], "Fan junction without a straight pair splits into single arms")
	# Grouping is deterministic: the same axes always give the same groups.
	check.call(TrafficLights.phase_groups(cross) == TrafficLights.phase_groups(cross), "Phase grouping is deterministic")
	# Nominal worst red-onset-to-next-green hold at minimum clearance:
	# measured from the start of all-red after an arm's own yellow, the
	# hold is the rest of that transition (all-red + red+yellow) plus,
	# for every intervening phase, one full green and one full
	# transition. A 2-phase X pays one intervening cycle (7.7 s) and a
	# 3-phase fan two (14.3 s), both ≤ 15 s. These are nominal bounds:
	# turning vehicles or pedestrians still clearing the junction can
	# extend the all-red hold beyond them for safety.
	var transition_s: float = TrafficLights.YELLOW_TIME + TrafficLights.ALL_RED_MIN + TrafficLights.RED_YELLOW_TIME
	var fan_groups: Array = TrafficLights.phase_groups(_axes([0.0, 0.87, 1.75]))
	var max_red_x: float = TrafficLights.ALL_RED_MIN + TrafficLights.RED_YELLOW_TIME + float(TrafficLights.phase_groups(cross).size() - 1) * (TrafficLights.MAX_GREEN + transition_s)
	var max_red_fan: float = TrafficLights.ALL_RED_MIN + TrafficLights.RED_YELLOW_TIME + float(fan_groups.size() - 1) * (TrafficLights.MAX_GREEN + transition_s)
	check.call(max_red_x <= 15.0, "2-phase X nominal red-onset-to-green hold stays within 15 s (%.1f s)" % max_red_x)
	check.call(max_red_fan <= 15.0, "3-phase fan nominal red-onset-to-green hold stays within 15 s (%.1f s)" % max_red_fan)
	# Post placement (P2-3): a razor-sharp 21-degree fork can never place
	# every post clear of the neighbouring roads within the slide limit,
	# so the junction is degenerate; ordinary junctions stay valid.
	var razor := _fake_network([0.0, deg_to_rad(21.0), deg_to_rad(140.0)], 420.0)
	var verdict: Dictionary = TrafficLights.validate_junction(razor, 0)
	check.call(not verdict.valid and verdict.reason == "degenerate", "A 21-degree fork is degenerate: a post would stand on the next road")
	check.call(TrafficLights.validate_junction(_fake_network([0.0, PI, -PI / 2.0], 420.0), 0).valid, "An ordinary T junction stays valid")
	check.call(TrafficLights.validate_junction(_fake_network([0.0, TAU / 3.0, TAU * 2.0 / 3.0], 420.0), 0).valid, "A 120-degree Y junction stays valid (posts slide clear)")


## A minimal straight-arm network: one junction at the origin, one edge
## per arm reaching `length` px out along its angle.
static func _fake_network(angles: Array, length: float) -> Dictionary:
	var nodes: Array = [{"position": Vector2.ZERO, "ports": []}]
	var edges: Array = []
	var curves: Array = []
	for i in angles.size():
		var curve := Curve2D.new()
		curve.add_point(Vector2.ZERO)
		curve.add_point(Vector2.from_angle(float(angles[i])) * length)
		curve.get_baked_length()
		curves.append(curve)
		edges.append({"road": i, "start": 0.0, "end": length, "length": length})
		nodes[0].ports.append({"edge": i, "direction": 1})
	return {"nodes": nodes, "edges": edges, "curves": curves}
