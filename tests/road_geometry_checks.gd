extends RefCounted
const Geometry := preload("res://scripts/road_geometry.gd")
const Network := preload("res://scripts/road_network.gd")


static func run(check: Callable) -> void:
	var base := PackedVector2Array([Vector2(200, 350), Vector2(1100, 350)])
	var branch := PackedVector2Array([Vector2(650, 150), Vector2(650, 349.4)])
	var paths := Geometry.normalize([base, branch])
	check.call(paths.all(func(path): return path.has(Vector2(650, 350))), "Road geometry stores the same literal junction anchor on both roads")
	check.call(Geometry.normalize(paths) == paths, "Canonical geometry is stable across repeated loading and editing")
	var graph := Network.new()
	graph.rebuild([base, branch])
	check.call(graph.edges.size() == 2, "Routing never invents a connection across a gap")
	graph.rebuild(paths)
	check.call(graph.edges.size() == 3 and graph.junctions.size() == 1, "Exact shared geometry builds a drivable T junction")
	var facing := Geometry.normalize([PackedVector2Array([Vector2(200, 350), Vector2(620, 350)]), PackedVector2Array([Vector2(640, 350), Vector2(1100, 350)])])
	check.call(facing.size() == 1 and facing[0][0] == Vector2(200, 350) and facing[0][-1] == Vector2(1100, 350), "Almost touching facing ends become one continuous stored road")
	var overlapping := Geometry.normalize([base, PackedVector2Array([Vector2(400, 350), Vector2(1200, 350)])])
	check.call(overlapping.size() == 1 and overlapping[0][0] == Vector2(200, 350) and overlapping[0][-1] == Vector2(1200, 350), "Partial retraces are stored once and keep both unique continuations")
	var reversed := base.duplicate()
	reversed.reverse()
	check.call(Geometry.normalize([base, reversed]) == [base], "A reversed duplicate road never creates a second pair of lanes")
	var dense := PackedVector2Array()
	for i in 81: dense.append(Vector2(200 + i * 10, 350))
	var dense_duplicate := Geometry.normalize([dense, dense])
	check.call(dense_duplicate.size() == 1 and dense_duplicate[0][0] == dense[0] and dense_duplicate[0][-1] == dense[-1], "Dense overlapping strokes preserve the full road instead of contracting every shared segment")
	var near_retrace := Geometry.normalize([base, PackedVector2Array([Vector2(400, 351), Vector2(800, 351), Vector2(1200, 351)])])
	check.call(near_retrace.size() == 1 and near_retrace[0][0] == base[0] and near_retrace[0][-1] == Vector2(1200, 351), "Slightly displaced overlapping strokes share one stored centreline and retain their unique extension")
	var chain: Array = []
	for i in 40: chain.append(PackedVector2Array([Vector2(i * 50, 50), Vector2((i + 1) * 50, 50)]))
	var joined_chain := Geometry.normalize(chain)
	check.call(joined_chain.size() == 1 and Geometry.normalize(joined_chain) == joined_chain, "A long chain joins completely in one operation and remains stable on restart")
	var small_loop := [base, PackedVector2Array([Vector2(600, 350), Vector2(604, 347), Vector2(608, 350), Vector2(608, 150)])]
	var cleaned := Geometry.normalize(small_loop)
	graph.rebuild(cleaned)
	check.call(graph.junctions.size() == 1 and graph.edges.size() == 3, "A hidden double junction is reduced to one shared anchor")
	var loop := PackedVector2Array([Vector2(500, 350), Vector2(500, 100), Vector2(900, 100), Vector2(900, 350)])
	var real_loop := Geometry.normalize([base, loop])
	graph.rebuild(real_loop)
	check.call(graph.junctions.size() == 2 and real_loop.size() == 2, "A child's large road loop retains both junctions and its independent route")
	var parallel := [base, PackedVector2Array([Vector2(200, 430), Vector2(1100, 430)])]
	check.call(Geometry.normalize(parallel) == parallel, "Distinct parallel roads keep their own geometry")
	var mapped := Geometry.remap(overlapping, [base, PackedVector2Array([Vector2(400, 350), Vector2(1200, 350)])], 1, 100, 1)
	check.call(mapped.road == 0 and absf(mapped.offset - 300) < 0.01 and mapped.direction == 1, "Vehicle on a merged retrace retains its world location and direction")
	_clustered_retraces(check)
	_retrace_beyond_end(check)
	_folded_spur(check)


static func _folded_spur(check: Callable) -> void:
	# RoadsStress seed 202612051: an 18 px spur from the main road, and a return stroke onto it.
	var stub := PackedVector2Array([Vector2(600.11, 598.3), Vector2(600.09, 607.91), Vector2(600.05, 616.33), Vector2(600.0, 598.3)])
	check.call(Geometry.folds_back(stub), "A short road that returns along its own spur to the main road is a fold")
	var hairpin := PackedVector2Array()
	for i in 17: hairpin.append(Vector2(600, 500) + Vector2.from_angle(PI * 0.5 + PI * i / 16.0) * 40.0)
	check.call(not Geometry.folds_back(hairpin), "A hairpin whose arms are 80 px apart is not a fold")
	var straight := PackedVector2Array([Vector2(200, 598.3), Vector2(600, 598.3), Vector2(900, 598.3)])
	check.call(not Geometry.folds_back(straight), "A straight road is not a fold")
	var facing := PackedVector2Array([Vector2(200, 350), Vector2(620, 350), Vector2(640, 350), Vector2(1100, 350)])
	check.call(not Geometry.folds_back(facing), "Two facing ends joined into one road are not a fold")


static func _clustered_retraces(check: Callable) -> void:
	# RoadsStress seed 101, reduced from the short retraces left by the eraser.
	var south := Vector2(933, 670)
	var north := Vector2(896, 508)
	var east := Vector2(976, 582.129)
	var junction := Vector2(905.929, 582.129)
	var seam := Vector2(907.386, 590.613)
	var paths := Geometry.normalize([
		PackedVector2Array([south, Vector2(908.0044, 596.19244), seam]),
		PackedVector2Array([seam, junction]),
		PackedVector2Array([Vector2(906.788, 588.288), Vector2(906.444, 585.821)]),
		PackedVector2Array([north, junction, Vector2(906.442, 585.811)]),
		PackedVector2Array([junction, east]),
	])
	var total := 0
	for path in paths: total += path.size()
	var compact := total <= 16
	check.call(compact, "Nearby retrace endpoints do not multiply into backtracking fragments")
	check.call(compact and Geometry.normalize(paths) == paths, "Clustered retraces stay stable when normalized again")
	var graph := Network.new()
	graph.rebuild(paths)
	for endpoint in [north, south, east]:
		check.call(graph.nodes.any(func(node): return node.position == endpoint and node.ports.size() == 1),
			"Clustered retraces keep the road continuation at %s" % endpoint)
	check.call(graph.junctions.has(junction), "Clustered retraces preserve the drivable junction")


static func _retrace_beyond_end(check: Callable) -> void:
	# Both a sub-edge gap (seed 319) and a longer shared approach to the junction.
	var junction := Vector2(200, 0)
	var continuations := [
		PackedVector2Array([Vector2(205.2229, 0.016222), Vector2(405.2083, 2.42924)]),
		PackedVector2Array([Vector2(197.064, 11.968), Vector2(396.964, 18.292)]),
	]
	for continuation in continuations:
		var paths := Geometry.normalize([
			PackedVector2Array([Vector2.ZERO, junction]),
			continuation,
			PackedVector2Array([junction, Vector2(200, 150)]),
		])
		var graph := Network.new()
		graph.rebuild(paths)
		check.call(graph.nodes.size() == 4 and graph.edges.size() == 3
			and graph.nodes.any(func(node): return node.position == junction and node.ports.size() == 3),
			"A near-parallel continuation just beyond a junction shares its three-way anchor at %s" % continuation[0])
		check.call(Geometry.normalize(paths) == paths, "The connection beyond a junction survives renormalization")
