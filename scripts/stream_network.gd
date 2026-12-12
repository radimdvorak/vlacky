extends RefCounted
const LakeNavigation := preload("res://scripts/lake_navigation.gd")
const BridgeProfile := preload("res://scripts/bridge_profile.gd")
const BoatArt := preload("res://scripts/boat_art.gd")
## Waterways as a graph for sailboats. Every stream is a chain of segments between
## nodes: stream ends (dead ends), junctions where a stream meets another, and lake
## mouths. A stream that ends in a lake is extended straight into the lake up to the
## safe water of that lake part, so the boat glides from the stream into the lake
## without a jump. Each lake part is two-dimensional and links its mouths.
##
## Pure geometry, rebuilt only when the streams or the piers change, never per frame.
## Traffic (one direction per segment, no overtaking, dead branches held exclusively)
## lives in StreamTraffic; the planner asks it whether a segment may be entered.

const JOIN_TOLERANCE := 1.5
## A stream end this close to a lake outline counts as touching the lake.
const MOUTH_REACH := 2.0
const MOUTH_SEARCH := 90.0
const MOUTH_STEP := 2.0
const POINT_CELL := 4.0
const SEGMENT_CELL := 128.0
## A reversal at a junction costs this much more than carrying on.
const TURN_PENALTY := 40.0
const ARC_EPSILON := 0.5
## A boat turning at a dead end stops this far before its tip: the hull's reach (its bow
## then touches the tip, and the turn sweeps no further than the stream end).
const TURN_BACK := 43.5
const DECK_BEAM := BridgeProfile.DECK_BEAM
## The highest point of the sailboat: its raised bow (hull top 0.26); the folded mast stays
## lower (0.19). A deck must clear the bow with DECK_CLEARANCE to be passed under.
const BOAT_TOP := 0.26
## The hull floats on the water layer (0.019) and bobs up to 0.005 while sailing
## (`RenderOptions.DEFAULT_WATER_LAYER_HEIGHTS[2]`, `WorldView.BOAT_BOB`).
const BOAT_LIFT := 0.024
const BOAT_REACH := BOAT_TOP + BOAT_LIFT
## The raised mast top above the water (0.89 in BoatModels, foot 0.13 + 0.76),
## plus the same lift as the bow.
const MAST_REACH := 0.89 + BOAT_LIFT
## Clearance a boat keeps under a deck it passes.
const DECK_CLEARANCE := 0.02
## Leave this margin beyond the hull radius where a low deck crosses the stream.
const BARRIER_MARGIN := 4.0
## A passing pool (tůňka) spans this much of the stream on each side of its centre.
const POOL_HALF := 60.0
## The hull moves into its lane before the pinch point, and leaves it gradually.
const POOL_BLEND := 40.0
const POOL_SHOULDER := POOL_HALF + POOL_BLEND + 48.0
const PASSAGE_RADIUS := 92.0
## The entire shoulder and the reserved water must have separate space.
const POOL_PASSAGE_CLEARANCE := POOL_SHOULDER + PASSAGE_RADIUS
## Pools keep this far from junctions, mouths and dead ends of the stream.
const POOL_MARGIN := 25.0

## Stream paths with their mouth extensions; the index is the stream index in the world.
var paths: Array = []
var arcs: Array = []
## Per stream: its segment ids in arc order.
var path_segments: Array = []
## Per segment: path, a0, a1 (arc), from, to (node ids), length, chain, dead.
var segments: Array = []
## Per node: pos, segments (ids), lake (-1 when none), part, kind (end, through, junction, mouth).
var nodes: Array = []
## Lake index -> transit LakeNavigation (piers cut in) that its mouths route through.
var lake_navs: Dictionary = {}
## "lake:part" -> node ids of the mouths opening into that part.
var mouths_by_part: Dictionary = {}
## Passing pools on the streams: {path, a0, a1 (arc), centre}.
var pools: Array = []
## Per stream path: sorted arcs where a track, road or footpath crosses it (a bridge over it).
var deck_arcs: Dictionary = {}
## Decks that boats cannot pass under: {path, arc, low, high} (the stream is cut around them).
var barriers: Array = []
## Low decks over a lake that a boat passes only with its mast folded:
## {a, b, half} centreline pieces, like the bridge beams over the water.
var lake_deck_zones: Array = []
var _lakes: Array = []
var _segment_grid: Dictionary = {}


## Builds the graph. `lakes` are the drawn outlines; `transit` maps a lake index to the
## LakeNavigation that boats route on (pier clearance included).
## `crossings` may carry the result of `deck_crossings(decks)` computed on a graph
## with the same streams, lakes and pools, so an edit does not scan the decks twice.
func build(stream_paths: Array, lakes: Array, transit: Callable, pool_centres: Array = [], decks: Array = [], crossings: Array = []) -> void:
	pools = []
	barriers = []
	lake_deck_zones = []
	_lakes = lakes.duplicate()
	paths = []
	arcs = []
	path_segments = []
	segments = []
	nodes = []
	lake_navs = {}
	mouths_by_part = {}
	for index in lakes.size():
		var lake: PackedVector2Array = lakes[index]
		if lake.size() >= 3: lake_navs[index] = transit.call(index)
	var mouth_info: Array = []
	for source in stream_paths:
		var points: PackedVector2Array = source
		if points.size() < 2:
			paths.append(points)
			mouth_info.append({"start": {}, "end": {}})
			continue
		var start := _mouth(points[0], points[0] - points[1], lakes)
		var end := _mouth(points[-1], points[-1] - points[-2], lakes)
		var extended := points.duplicate()
		if not end.is_empty() and end.pos.distance_to(points[-1]) > 0.01: extended.append(end.pos)
		if not start.is_empty() and start.pos.distance_to(points[0]) > 0.01: extended.insert(0, start.pos)
		paths.append(extended)
		mouth_info.append({"start": start, "end": end})
	for p in paths.size():
		arcs.append(_arc_lengths(paths[p]))
	_index_segments()
	if crossings.size() < 3: crossings = _deck_crossings(decks, lakes)
	deck_arcs = crossings[0]
	barriers = crossings[1]
	lake_deck_zones = crossings[2]
	var anchors: Array = []
	for p in paths.size():
		var path: PackedVector2Array = paths[p]
		if path.size() < 2: continue
		var start: Dictionary = mouth_info[p].start
		var end: Dictionary = mouth_info[p].end
		anchors.append({"pos": path[0], "path": p, "arc": 0.0, "lake": start.get("lake", -1), "part": start.get("part", -1), "pool": false})
		anchors.append({"pos": path[-1], "path": p, "arc": arcs[p][-1], "lake": end.get("lake", -1), "part": end.get("part", -1), "pool": false})
	# Where a stream end lands on another stream, that stream is cut there as well.
	var ends := anchors.duplicate()
	for anchor in ends: anchors.append_array(_landings(anchor.pos, int(anchor.path)))
	_add_crossings(anchors)
	# A deck a boat cannot pass is a barrier: the stream is cut on both sides of it.
	for barrier in barriers:
		var p: int = barrier.path
		if not barrier.has("low"): continue
		var low: float = barrier.low
		var high: float = barrier.high
		anchors.append({"pos": point_at(p, low), "path": p, "arc": low, "lake": -1, "part": -1, "pool": false})
		anchors.append({"pos": point_at(p, high), "path": p, "arc": high, "lake": -1, "part": -1, "pool": false})
	# A passing pool cuts its stretch of stream at both ends; the pool is one segment.
	for centre in pool_centres:
		var found := locate(centre, 1.5)
		if found.is_empty(): continue
		var p: int = found.path
		var low: float = float(found.u) - POOL_HALF
		var high: float = float(found.u) + POOL_HALF
		if low < 0.0 or high > arcs[p][-1]: continue
		pools.append({"path": p, "a0": low, "a1": high, "centre": found.pos})
		anchors.append({"pos": point_at(p, low), "path": p, "arc": low, "lake": -1, "part": -1, "pool": true})
		anchors.append({"pos": point_at(p, high), "path": p, "arc": high, "lake": -1, "part": -1, "pool": true})
	_cluster(anchors)
	_build_segments()
	_classify_chains()


## The point where a stream end `pos` reaches the water of a lake part, found by walking
## straight out from the end along the stream. {} when the end does not reach a lake.
func _mouth(pos: Vector2, outward: Vector2, lakes: Array) -> Dictionary:
	if outward.length_squared() < 0.000001: return {}
	var direction := outward.normalized()
	var best: Dictionary = {}
	var best_reach := INF
	for index in lakes.size():
		if not lake_navs.has(index): continue
		var outline: PackedVector2Array = lakes[index]
		if not Geometry2D.is_point_in_polygon(pos, outline) and _distance_to_outline(pos, outline) > MOUTH_REACH: continue
		var nav: LakeNavigation = lake_navs[index]
		var reach := 0.0
		var part := nav.part_at(pos)
		if part < 0:
			reach = MOUTH_STEP
			while reach <= MOUTH_SEARCH and nav.part_at(pos + direction * reach) < 0: reach += MOUTH_STEP
			if reach > MOUTH_SEARCH: continue
			var low := reach - MOUTH_STEP
			var high := reach
			for _refine in 10:
				var middle := (low + high) * 0.5
				if nav.part_at(pos + direction * middle) >= 0: high = middle
				else: low = middle
			reach = high
			part = nav.part_at(pos + direction * reach)
		var target := pos + direction * reach
		if part < 0 or reach >= best_reach: continue
		if not _clear_of_outline(pos, target, outline): continue
		best_reach = reach
		best = {"pos": target, "lake": index, "part": part}
	return best


func _clear_of_outline(from: Vector2, to: Vector2, outline: PackedVector2Array) -> bool:
	for i in outline.size():
		var hit = Geometry2D.segment_intersects_segment(from, to, outline[i], outline[(i + 1) % outline.size()])
		if hit != null and (hit as Vector2).distance_to(from) > MOUTH_REACH + 1.0: return false
	return true


static func _distance_to_outline(point: Vector2, outline: PackedVector2Array) -> float:
	var best := INF
	for i in outline.size():
		best = minf(best, Geometry2D.get_closest_point_to_segment(point, outline[i], outline[(i + 1) % outline.size()]).distance_to(point))
	return best


static func _arc_lengths(points: PackedVector2Array) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	result.append(0.0)
	for i in points.size() - 1: result.append(result[-1] + points[i].distance_to(points[i + 1]))
	return result


func _index_segments() -> void:
	_segment_grid = {}
	for p in paths.size():
		var path: PackedVector2Array = paths[p]
		for i in path.size() - 1:
			var box := Rect2(path[i], Vector2.ZERO).expand(path[i + 1]).grow(JOIN_TOLERANCE)
			var low := Vector2i((box.position / SEGMENT_CELL).floor())
			var high := Vector2i((box.end / SEGMENT_CELL).floor())
			for y in range(low.y, high.y + 1):
				for x in range(low.x, high.x + 1):
					var key := Vector2i(x, y)
					if not _segment_grid.has(key): _segment_grid[key] = []
					_segment_grid[key].append(Vector2i(p, i))


## Anchors where the end `pos` of stream `p` lies on another stream (within tolerance).
func _landings(pos: Vector2, p: int) -> Array:
	var result: Array = []
	var seen := {}
	var box := Rect2(pos, Vector2.ZERO).grow(JOIN_TOLERANCE)
	var low := Vector2i((box.position / SEGMENT_CELL).floor())
	var high := Vector2i((box.end / SEGMENT_CELL).floor())
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			for key in _segment_grid.get(Vector2i(x, y), []):
				var q: int = key.x
				var i: int = key.y
				if q == p or seen.has(key): continue
				seen[key] = true
				var path: PackedVector2Array = paths[q]
				var closest := Geometry2D.get_closest_point_to_segment(pos, path[i], path[i + 1])
				if closest.distance_to(pos) > JOIN_TOLERANCE: continue
				result.append({"pos": closest, "path": q, "arc": arcs[q][i] + path[i].distance_to(closest), "lake": -1, "part": -1})
	return result


## Both strokes are cut at an interior intersection, even if neither ends there.
## Each pair can share several grid cells; only its intersection cell adds anchors.
func _add_crossings(anchors: Array) -> void:
	for cell in _segment_grid:
		var bucket: Array = _segment_grid[cell]
		if bucket[0].x == bucket[-1].x: continue
		for first in bucket:
			var a: PackedVector2Array = paths[first.x]
			for second in bucket:
				if second.x <= first.x: continue
				var b: PackedVector2Array = paths[second.x]
				var hit = Geometry2D.segment_intersects_segment(a[first.y], a[first.y + 1], b[second.y], b[second.y + 1])
				if hit == null or Vector2i((hit / SEGMENT_CELL).floor()) != cell: continue
				anchors.append({"pos": hit, "path": first.x, "arc": arcs[first.x][first.y] + a[first.y].distance_to(hit), "lake": -1, "part": -1})
				anchors.append({"pos": hit, "path": second.x, "arc": arcs[second.x][second.y] + b[second.y].distance_to(hit), "lake": -1, "part": -1})


## The actual water course under a pond's saved centre, shared by its drawing,
## placement and validation. It excludes the invisible extensions into lakes.
static func pool_course(centre: Vector2, stream_paths: Array) -> Dictionary:
	var best := 1.5
	var found_path := -1
	var found_arc := 0.0
	for p in stream_paths.size():
		var path: PackedVector2Array = stream_paths[p]
		var arc := 0.0
		for i in path.size() - 1:
			var closest := Geometry2D.get_closest_point_to_segment(centre, path[i], path[i + 1])
			var distance := closest.distance_to(centre)
			if distance < best:
				best = distance
				found_path = p
				found_arc = arc + path[i].distance_to(closest)
			arc += path[i].distance_to(path[i + 1])
	if found_path < 0: return {}
	var stream: PackedVector2Array = stream_paths[found_path]
	return {"path": found_path, "points": stream, "arcs": _arc_lengths(stream), "u": found_arc}


## Whether a pool fits between the ends of its course, away from junctions.
static func pool_fits(centre: Vector2, stream_paths: Array) -> bool:
	var course := pool_course(centre, stream_paths)
	if course.is_empty(): return false
	var from := float(course.u) - POOL_HALF - POOL_MARGIN
	var to := float(course.u) + POOL_HALF + POOL_MARGIN
	if from < 0.0 or to > course.arcs[-1]: return false
	var points_on_course: PackedVector2Array = course.points
	var clearance_squared := POOL_PASSAGE_CLEARANCE * POOL_PASSAGE_CLEARANCE
	for p in stream_paths.size():
		if p == int(course.path): continue
		var points: PackedVector2Array = stream_paths[p]
		if points.size() < 2: continue
		for i in points_on_course.size() - 1:
			var a := points_on_course[i]
			var b := points_on_course[i + 1]
			if Geometry2D.get_closest_point_to_segment(centre, a, b).distance_squared_to(centre) > clearance_squared: continue
			for j in points.size() - 1:
				var hit = Geometry2D.segment_intersects_segment(a, b, points[j], points[j + 1])
				if hit != null and hit.distance_squared_to(centre) <= clearance_squared: return false
			for endpoint in [points[0], points[-1]]:
				if endpoint.distance_squared_to(centre) <= clearance_squared and Geometry2D.get_closest_point_to_segment(endpoint, a, b).distance_to(endpoint) <= JOIN_TOLERANCE: return false
		for endpoint in [points_on_course[0], points_on_course[-1]]:
			if endpoint.distance_squared_to(centre) > clearance_squared: continue
			for j in points.size() - 1:
				if Geometry2D.get_closest_point_to_segment(endpoint, points[j], points[j + 1]).distance_to(endpoint) <= JOIN_TOLERANCE: return false
	return true


## Groups the anchors into nodes. An anchor that is a lake mouth gives its part to the node.
func _cluster(anchors: Array) -> void:
	nodes = []
	var grid := {}
	for anchor in anchors:
		var cell := Vector2i((anchor.pos / POINT_CELL).floor())
		var found := -1
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				for id in grid.get(cell + Vector2i(dx, dy), []):
					if found < 0 and nodes[id].pos.distance_to(anchor.pos) <= JOIN_TOLERANCE: found = id
		if found < 0:
			found = nodes.size()
			nodes.append({"pos": anchor.pos, "segments": [], "lake": -1, "part": -1, "kind": "through", "anchors": [], "pool": false})
			if not grid.has(cell): grid[cell] = []
			grid[cell].append(found)
		if anchor.lake >= 0:
			nodes[found].lake = anchor.lake
			nodes[found].part = anchor.part
		nodes[found].anchors.append([anchor.path, anchor.arc])
		if anchor.get("pool", false): nodes[found].pool = true


func _build_segments() -> void:
	segments = []
	path_segments = []
	for p in paths.size():
		path_segments.append([])
		var cuts: Array = []
		for node_id in nodes.size():
			for hit in nodes[node_id].anchors:
				if hit[0] == p: cuts.append([hit[1], node_id])
		cuts.sort_custom(func(a, b): return a[0] < b[0])
		var unique: Array = []
		for cut in cuts:
			if not unique.is_empty() and absf(cut[0] - unique[-1][0]) <= ARC_EPSILON: continue
			unique.append(cut)
		for i in unique.size() - 1:
			var id := segments.size()
			var from: int = unique[i][1]
			var to: int = unique[i + 1][1]
			segments.append({"path": p, "a0": float(unique[i][0]), "a1": float(unique[i + 1][0]),
				"from": from, "to": to, "length": float(unique[i + 1][0]) - float(unique[i][0]), "chain": -1, "dead": false, "pool": false, "barrier": false})
			path_segments[p].append(id)
			nodes[from].segments.append(id)
			if to != from: nodes[to].segments.append(id)
	# A segment inside a passing pool's stretch is the pool itself.
	for seg in segments:
		for pool in pools:
			if pool.path == seg.path and seg.a0 >= pool.a0 - ARC_EPSILON and seg.a1 <= pool.a1 + ARC_EPSILON: seg.pool = true
		for barrier in barriers:
			if barrier.has("low") and barrier.path == seg.path and seg.a0 >= barrier.low - ARC_EPSILON and seg.a1 <= barrier.high + ARC_EPSILON: seg.barrier = true
	for ids in path_segments:
		for i in ids.size():
			var seg: Dictionary = segments[ids[i]]
			seg.pool_before = i > 0 and segments[ids[i - 1]].pool
			seg.pool_after = i + 1 < ids.size() and segments[ids[i + 1]].pool
	for node in nodes:
		node.erase("anchors")
		var degree: int = node.segments.size()
		if node.lake >= 0: node.kind = "mouth"
		elif node.pool and degree == 2: node.kind = "pool"
		elif degree <= 1: node.kind = "end"
		elif degree >= 3: node.kind = "junction"
		else: node.kind = "through"
	for node_id in nodes.size():
		var node: Dictionary = nodes[node_id]
		if node.lake < 0: continue
		var key := "%d:%d" % [node.lake, node.part]
		if not mouths_by_part.has(key): mouths_by_part[key] = []
		mouths_by_part[key].append(node_id)


## A chain is the stretch of stream between junctions, mouths and ends. A chain that
## reaches a dead end is a dead branch: one boat at a time may hold it, because a boat
## that goes in must come back out through it.
func _classify_chains() -> void:
	var chain_of: Array = []
	chain_of.resize(segments.size())
	chain_of.fill(-1)
	var dead_chains: Array = []
	var chain := 0
	for start in segments.size():
		if chain_of[start] >= 0: continue
		var dead := false
		var stack: Array = [start]
		chain_of[start] = chain
		while not stack.is_empty():
			var current: int = stack.pop_back()
			for node_id in [segments[current].from, segments[current].to]:
				var node: Dictionary = nodes[node_id]
				if node.kind == "end": dead = true
				elif node.kind == "through":
					for next in node.segments:
						if chain_of[next] < 0:
							chain_of[next] = chain
							stack.append(next)
		dead_chains.append(dead)
		chain += 1
	for id in segments.size():
		segments[id].chain = chain_of[id]
		segments[id].dead = dead_chains[chain_of[id]]


# --- Queries used at run time ------------------------------------------------

func has_streams() -> bool:
	return not segments.is_empty()


## Nearest point of the water courses within `reach`: {path, u, distance, pos} or {}.
func locate(point: Vector2, reach: float) -> Dictionary:
	var result: Dictionary = {}
	var best := reach
	var box := Rect2(point, Vector2.ZERO).grow(reach)
	var low := Vector2i((box.position / SEGMENT_CELL).floor())
	var high := Vector2i((box.end / SEGMENT_CELL).floor())
	var seen := {}
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			for key in _segment_grid.get(Vector2i(x, y), []):
				if seen.has(key): continue
				seen[key] = true
				var path: PackedVector2Array = paths[key.x]
				var i: int = key.y
				var closest := Geometry2D.get_closest_point_to_segment(point, path[i], path[i + 1])
				var distance := closest.distance_to(point)
				if distance >= best: continue
				best = distance
				result = {"path": key.x, "u": arcs[key.x][i] + path[i].distance_to(closest), "distance": distance, "pos": closest}
	return result


## The segment of stream `p` that holds arc `u` (the earlier one at a shared node).
func segment_at(p: int, u: float) -> int:
	if p < 0 or p >= path_segments.size(): return -1
	var ids: Array = path_segments[p]
	for id in ids:
		if u <= float(segments[id].a1) + ARC_EPSILON: return id
	return ids[-1] if not ids.is_empty() else -1


func segment_contains(segment: int, path: int, arc: float) -> bool:
	if segment < 0 or segment >= segments.size(): return false
	var span: Dictionary = segments[segment]
	return span.path == path and arc >= span.a0 - ARC_EPSILON and arc <= span.a1 + ARC_EPSILON


## A serialized route is disposable. Check its fields before decoding them.
static func valid_leg_record(leg) -> bool:
	if not leg is Dictionary: return false
	match leg.get("t"):
		"x": return true
		"s":
			if not _route_index(leg.get("p")) or not _route_index(leg.get("segment")): return false
			if not _route_number(leg.get("a")) or not _route_number(leg.get("b")): return false
			return leg.get("dir") in [-1, 1, -1.0, 1.0] and (leg.b - leg.a) * leg.dir >= 0.0
		"l":
			return _route_index(leg.get("lake")) and leg.get("pts") is Array
	return false


static func _route_number(value) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and absf(value) <= 100000000.0


static func _route_index(value) -> bool:
	return _route_number(value) and value >= 0 and value == floorf(value)


## Index i of the polyline piece holding arc `u`, by binary search over the arc table.
static func _index_at(table: PackedFloat32Array, u: float) -> int:
	var low := 0
	var high := table.size() - 2
	while low < high:
		var middle := (low + high + 1) >> 1
		if table[middle] <= u: low = middle
		else: high = middle - 1
	return clampi(low, 0, maxi(0, table.size() - 2))


func point_at(p: int, u: float) -> Vector2:
	return point_on(paths[p], arcs[p], u)


static func point_on(path: PackedVector2Array, table: PackedFloat32Array, u: float) -> Vector2:
	var clamped := clampf(u, 0.0, table[-1])
	var i := _index_at(table, clamped)
	var span := table[i + 1] - table[i]
	var t := 0.0 if span <= 0.0 else (clamped - table[i]) / span
	return path[i].lerp(path[i + 1], clampf(t, 0.0, 1.0))


static func lane_tangent(path: PackedVector2Array, table: PackedFloat32Array, u: float) -> Vector2:
	return (point_on(path, table, u + 7.0) - point_on(path, table, u - 7.0)).normalized()


func pool_lane_weight(span: Dictionary, arc: float) -> float:
	if span.pool: return 1.0
	var weight := 0.0
	if span.pool_before: weight = 1.0 - smoothstep(0.0, POOL_BLEND, arc - float(span.a0))
	if span.pool_after: weight = maxf(weight, 1.0 - smoothstep(0.0, POOL_BLEND, float(span.a1) - arc))
	return weight


## Unit direction of travel on stream `p` at arc `u` for direction `dir` (+1 or -1).
func tangent_at(p: int, u: float, dir: int) -> Vector2:
	var path: PackedVector2Array = paths[p]
	var table: PackedFloat32Array = arcs[p]
	var i := _index_at(table, clampf(u, 0.0, table[-1]))
	var direction: Vector2 = path[i + 1] - path[i]
	if direction.length_squared() < 0.000001: return Vector2.RIGHT * float(dir)
	return direction.normalized() * float(dir)


## Turn of the water course between here and `ahead` units further along, in radians.
func bend_ahead(p: int, u: float, dir: int, ahead: float) -> float:
	var here := tangent_at(p, u, dir)
	var there := tangent_at(p, clampf(u + dir * ahead, 0.0, arcs[p][-1]), dir)
	return absf(here.angle_to(there))


func length_of(p: int) -> float:
	return arcs[p][-1] if p >= 0 and p < arcs.size() else 0.0


func mouths_of(lake: int, part: int) -> Array:
	return mouths_by_part.get("%d:%d" % [lake, part], [])


## Whether a boat with its raised bow can pass under a deck of this kind at this height above
## the water (the height the infrastructure gives at that place).
static func deck_clears(kind: String, height: float) -> bool:
	return height - float(DECK_BEAM.get(kind, 0.0)) - BOAT_REACH >= DECK_CLEARANCE


## Whether a boat with its mast raised can pass under such a deck.
static func deck_clears_raised(kind: String, height: float) -> bool:
	return height - float(DECK_BEAM.get(kind, 0.0)) - MAST_REACH >= DECK_CLEARANCE


## Records where the decks cross each stream. `decks` are {points, kind, heights}: kind "rail",
## "road" or "walk", and heights the deck's height above the water at each point. A deck that
## a boat cannot pass under becomes a barrier at its crossing.
func same_deck_crossings(decks: Array) -> bool:
	return same_crossings(deck_crossings(decks))


func same_crossings(crossings: Array) -> bool:
	if crossings.size() < 2: return false
	if crossings[0] != deck_arcs or crossings[1] != barriers: return false
	return crossings.size() < 3 or crossings[2] == lake_deck_zones


func deck_crossings(decks: Array, lakes: Array = []) -> Array:
	return _deck_crossings(decks, lakes if not lakes.is_empty() else _lakes)


func _deck_crossings(decks: Array, lakes: Array = []) -> Array:
	var zones := _lake_deck_zones(decks, lakes)
	var clear_decks := {}
	var blocked_decks: Array = []
	# Decks far from every stream cannot cross one; most of a big world is skipped here.
	var water := Rect2()
	var found := false
	for path in paths:
		if path.size() < 2: continue
		var box := BridgeProfile.bounds(path)
		water = water.merge(box) if found else box
		found = true
	if not found: return [clear_decks, blocked_decks, zones]
	water = water.grow(BoatArt.HULL_RADIUS + BridgeProfile.STREAM_DECK_HALF.road + 1.0)
	for deck in decks:
		if deck.kind == "pond":
			var pond := locate(deck.centre, 1.5)
			if not pond.is_empty():
				var reach := POOL_SHOULDER + BoatArt.HULL_RADIUS
				_add_deck_barrier(blocked_decks, pond.path, pond.u - reach, pond.u + reach, "pond", 0.0)
			continue
		var points: PackedVector2Array = deck.points
		var kind: String = deck.kind
		var heights: PackedFloat32Array = deck.heights
		var raised_half: float = deck.get("half_width", BridgeProfile.STREAM_DECK_HALF.get(kind, 0.0))
		var ground_half: float = BridgeProfile.GROUND_HALF.get(kind, 0.0)
		var low_ranges := {}
		for i in points.size() - 1:
			var a := points[i]
			var b := points[i + 1]
			if a.is_equal_approx(b): continue
			var h0 := heights[i] if heights.size() == points.size() else 0.0
			var h1 := heights[i + 1] if heights.size() == points.size() else 0.0
			# A raised deck has the full width of its bridge beam. A piece on the ground is
			# only its real surface: it blocks a boat only where it actually enters the water.
			var ground := maxf(h0, h1) < BridgeProfile.GROUND_HEIGHT
			var half_width := ground_half if ground else raised_half
			var strip := maxf(BoatArt.HALF_WIDTH, BridgeProfile.STREAM_HALF) if ground else BoatArt.HALF_WIDTH
			var box := Rect2(a, Vector2.ZERO).expand(b).grow(half_width + BoatArt.HULL_RADIUS)
			if not box.intersects(water, true): continue
			var low := Vector2i((box.position / SEGMENT_CELL).floor())
			var high := Vector2i((box.end / SEGMENT_CELL).floor())
			var seen := {}
			for y in range(low.y, high.y + 1):
				for x in range(low.x, high.x + 1):
					for key in _segment_grid.get(Vector2i(x, y), []):
						if seen.has(key): continue
						seen[key] = true
						var path: PackedVector2Array = paths[key.x]
						var c := path[key.y]
						var d := path[key.y + 1]
						if c.is_equal_approx(d): continue
						var fold := _segment_rect_range(c, d, box)
						if fold == Vector2.INF: continue
						var wet := deck_strip_range(a, b, half_width, c, d, strip)
						var arc: float = arcs[key.x][key.y]
						var span := c.distance_to(d)
						if deck_clears(kind, maxf(h0, h1)):
							# The mast can reach the deck before the hull centre does.
							if not clear_decks.has(key.x): clear_decks[key.x] = []
							clear_decks[key.x].append(Vector2.ONE * arc + fold * span)
						if wet == Vector2.INF: continue
						var height := minf(lerpf(h0, h1, wet.x), lerpf(h0, h1, wet.y))
						if deck_clears(kind, height): continue
						var first := wet.x
						var last := wet.y
						if deck_clears(kind, h0) != deck_clears(kind, h1):
							var limit := (float(DECK_BEAM[kind]) + BOAT_REACH + DECK_CLEARANCE - h0) / (h1 - h0)
							if h0 < h1: last = minf(last, limit)
							else: first = maxf(first, limit)
						var along := (d - c) / span
						var reach := absf((b - a).normalized().orthogonal().dot(along)) * half_width
						var f := (a.lerp(b, first) - c).dot(along)
						var l := (a.lerp(b, last) - c).dot(along)
						var buffer := reach + BoatArt.HULL_RADIUS + BARRIER_MARGIN
						var interval := Vector2(arc + minf(f, l) - buffer, arc + maxf(f, l) + buffer)
						if not low_ranges.has(key.x): low_ranges[key.x] = []
						low_ranges[key.x].append({"range": interval, "height": height})
		for path in low_ranges:
			var ranges: Array = low_ranges[path]
			ranges.sort_custom(func(a, b): return a.range.x < b.range.x)
			var interval: Vector2 = ranges[0].range
			var height: float = ranges[0].height
			for scan in ranges.slice(1):
				if scan.range.x <= interval.y:
					interval.y = maxf(interval.y, scan.range.y)
					height = minf(height, scan.height)
				else:
					_add_deck_barrier(blocked_decks, path, interval.x, interval.y, kind, height)
					interval = scan.range
					height = scan.height
			_add_deck_barrier(blocked_decks, path, interval.x, interval.y, kind, height)
	for path in clear_decks:
		var ranges: Array = clear_decks[path]
		ranges.sort_custom(func(a, b): return a.x < b.x)
		var merged := PackedVector2Array()
		for interval in ranges:
			if not merged.is_empty() and interval.x <= merged[-1].y:
				merged[-1].y = maxf(merged[-1].y, interval.y)
			else:
				merged.append(interval)
		clear_decks[path] = merged
	return [clear_decks, blocked_decks, zones]


func _add_deck_barrier(result: Array, path: int, first: float, last: float, kind: String, height: float) -> void:
	var low := maxf(0.0, first)
	var high := minf(arcs[path][-1], last)
	if high - low >= 1.0:
		result.append({"path": path, "arc": (first + last) * 0.5, "kind": kind, "height": height, "low": low, "high": high})


## Portion of a deck segment whose full cross section crosses the strip on a
## stream segment. In deck coordinates, project the strip clipped to the deck width.
static func deck_strip_range(a: Vector2, b: Vector2, half_width: float, c: Vector2, d: Vector2, strip: float) -> Vector2:
	var length := a.distance_to(b)
	if length < 0.0001: return Vector2.INF
	var along := (b - a) / length
	var across := along.orthogonal()
	var normal := (d - c).normalized().orthogonal() * strip
	var u := Vector2((c - a).dot(along), (c - a).dot(across))
	var v := Vector2((d - a).dot(along), (d - a).dot(across))
	var w := Vector2(normal.dot(along), normal.dot(across))
	var rect := Rect2(0.0, -half_width, length, 2.0 * half_width)
	var corners := PackedVector2Array([u - w, u + w, v + w, v - w])
	var first := INF
	var last := -INF
	for i in 4:
		var start := corners[i]
		var end := corners[(i + 1) % 4]
		var clipped := _segment_rect_range(start, end, rect)
		if clipped == Vector2.INF: continue
		var x0 := lerpf(start.x, end.x, clipped.x)
		var x1 := lerpf(start.x, end.x, clipped.y)
		first = minf(first, minf(x0, x1))
		last = maxf(last, maxf(x0, x1))
	# If the stream strip contains the deck, their boundaries do not meet.
	var stream_along := (d - c).normalized()
	var stream_normal := stream_along.orthogonal()
	for i in 4:
		var u_deck := 0.0 if i < 2 else length
		var width := half_width if i % 2 == 0 else -half_width
		var offset := a + along * u_deck + across * width - c
		var arc := offset.dot(stream_along)
		if arc >= 0.0 and arc <= c.distance_to(d) and absf(offset.dot(stream_normal)) <= strip:
			first = minf(first, u_deck)
			last = maxf(last, u_deck)
	if first > last: return Vector2.INF
	return Vector2(first, last) / length


static func _segment_rect_range(a: Vector2, b: Vector2, rect: Rect2) -> Vector2:
	var first := 0.0
	var last := 1.0
	var direction := b - a
	for axis in 2:
		if absf(direction[axis]) < 0.0001:
			if a[axis] < rect.position[axis] or a[axis] > rect.end[axis]: return Vector2.INF
			continue
		var low := (rect.position[axis] - a[axis]) / direction[axis]
		var high := (rect.end[axis] - a[axis]) / direction[axis]
		first = maxf(first, minf(low, high))
		last = minf(last, maxf(low, high))
		if first > last: return Vector2.INF
	return Vector2(first, last)


## Distance to the zone in which any part of a hull can reach a deck.
func deck_distance(p: int, u: float) -> float:
	if not deck_arcs.has(p): return INF
	var values: PackedVector2Array = deck_arcs[p]
	var low := 0
	var high := values.size()
	while low < high:
		var middle := (low + high) >> 1
		if values[middle].y < u: low = middle + 1
		else: high = middle
	var best := INF
	if low < values.size(): best = maxf(0.0, values[low].x - u)
	if low > 0: best = minf(best, u - values[low - 1].y)
	return best


## Low deck pieces over a lake: a boat passes under them only with its mast
## folded (a raised mast would hit, the folded rig clears). A tall deck over
## the lake keeps the mast up, and a piece too low even folded is no zone:
## lake routes stay in safe water and every water deck clears the folded rig.
func _lake_deck_zones(decks: Array, lakes: Array) -> Array:
	var zones: Array = []
	if decks.is_empty() or lakes.is_empty(): return zones
	var reach_max := float(BridgeProfile.STREAM_DECK_HALF.road) + BoatArt.HULL_RADIUS
	var lake_bounds: Array = []
	for lake in lakes:
		var poly: PackedVector2Array = lake
		if poly.size() >= 3: lake_bounds.append(BridgeProfile.bounds(poly).grow(reach_max))
	if lake_bounds.is_empty(): return zones
	for deck in decks:
		if deck.kind == "pond": continue
		var points: PackedVector2Array = deck.points
		if points.size() < 2: continue
		var kind: String = deck.kind
		var heights: PackedFloat32Array = deck.heights
		var raised_half: float = float(deck.get("half_width", BridgeProfile.STREAM_DECK_HALF.get(kind, 0.0)))
		for i in points.size() - 1:
			var a: Vector2 = points[i]
			var b: Vector2 = points[i + 1]
			if a.is_equal_approx(b): continue
			var h0: float = heights[i] if heights.size() == points.size() else 0.0
			var h1: float = heights[i + 1] if heights.size() == points.size() else 0.0
			var hmin := minf(h0, h1)
			if deck_clears_raised(kind, hmin) or not deck_clears(kind, hmin): continue
			var box := Rect2(a, Vector2.ZERO).expand(b).grow(raised_half + BoatArt.HULL_RADIUS)
			var near := false
			for bounds in lake_bounds:
				if box.intersects(bounds):
					near = true
					break
			if not near: continue
			var reach := raised_half + BoatArt.HULL_RADIUS
			for lake in lakes:
				var poly: PackedVector2Array = lake
				if poly.size() >= 3 and _segment_near_polygon(a, b, poly, reach):
					zones.append({"a": a, "b": b, "half": raised_half})
					break
	return zones


static func _segment_near_polygon(a: Vector2, b: Vector2, polygon: PackedVector2Array, reach: float) -> bool:
	if Geometry2D.is_point_in_polygon(a, polygon) or Geometry2D.is_point_in_polygon(b, polygon): return true
	var squared := reach * reach
	for j in polygon.size():
		var c: Vector2 = polygon[j]
		var d: Vector2 = polygon[(j + 1) % polygon.size()]
		if Geometry2D.segment_intersects_segment(a, b, c, d) != null: return true
		var closest := Geometry2D.get_closest_points_between_segments(a, b, c, d)
		if closest[0].distance_squared_to(closest[1]) <= squared: return true
	return false


## Distance from `from` along the remaining `route` (from `waypoint` on) to
## the first low deck over a lake, where any part of the hull can reach the
## deck. Without a route ahead under a zone, the distance to the nearest zone.
func lake_deck_distance(from: Vector2, route: PackedVector2Array, waypoint: int) -> float:
	if lake_deck_zones.is_empty(): return INF
	var points := PackedVector2Array([from])
	if waypoint >= 0 and waypoint < route.size():
		for i in range(waypoint, route.size()):
			points.append(route[i])
	var travelled := 0.0
	for i in points.size() - 1:
		var a: Vector2 = points[i]
		var b: Vector2 = points[i + 1]
		var seglen := a.distance_to(b)
		if seglen < 0.001: continue
		var entry := INF
		for zone in lake_deck_zones:
			var reach: float = float(zone.half) + BoatArt.HULL_RADIUS
			var za: Vector2 = zone.a
			var zb: Vector2 = zone.b
			var at_a := Geometry2D.get_closest_point_to_segment(a, za, zb).distance_squared_to(a) <= reach * reach
			if at_a:
				entry = 0.0
				break
			if Geometry2D.get_closest_point_to_segment(b, za, zb).distance_squared_to(b) > reach * reach: continue
			var lo := 0.0
			var hi := 1.0
			for step in 18:
				var mid := (lo + hi) * 0.5
				var p := a.lerp(b, mid)
				if Geometry2D.get_closest_point_to_segment(p, za, zb).distance_to(p) <= reach: hi = mid
				else: lo = mid
			entry = minf(entry, hi * seglen)
		if entry < INF: return travelled + entry
		travelled += seglen
	var nearest := INF
	for zone in lake_deck_zones:
		var reach: float = float(zone.half) + BoatArt.HULL_RADIUS
		var d := Geometry2D.get_closest_point_to_segment(from, zone.a, zone.b).distance_to(from)
		nearest = minf(nearest, maxf(0.0, d - reach))
	return nearest


## Plans the way from `start` to `goal`. A start or goal is {"kind": "stream", "segment",
## "path", "u", "dir", "pos"} or {"kind": "lake", "lake", "part", "pos"}. `blocked(segment,
## direction)` says whether a boat may enter a segment; `lake_busy(lake)` whether another
## boat holds a lake. `node_busy(node)` filters each actual junction and mouth.
func plan(start: Dictionary, goal: Dictionary, blocked: Callable, lake_busy: Callable, node_busy := Callable()) -> Array:
	var count := nodes.size()
	var cost: Array = []
	var previous: Array = []
	var move: Array = []
	for _i in count:
		cost.append(INF)
		previous.append(-1)
		move.append({})
	var reached: Array = []
	reached.resize(count)
	reached.fill(false)
	# The first moves leave the boat's own place: along its segment, or into its lake part.
	# The boat already stands on its segment, so other boats there do not stop its way out;
	# the drive keeps the gap to them and turns round when one is in its path.
	if start.kind == "stream":
		var seg: Dictionary = segments[start.segment]
		if seg.barrier: return []
		var u: float = start.u
		var turn_forward := 0.0 if start.dir > 0 else TURN_PENALTY
		_relax(cost, previous, move, seg.to, (seg.a1 - u) + turn_forward, -1, {"kind": "start", "segment": start.segment, "dir": 1, "to_node": seg.to})
		var turn_back := 0.0 if start.dir < 0 else TURN_PENALTY
		_relax(cost, previous, move, seg.from, (u - seg.a0) + turn_back, -1, {"kind": "start", "segment": start.segment, "dir": -1, "to_node": seg.from})
	else:
		for mouth in mouths_of(start.lake, start.part):
			_relax(cost, previous, move, mouth, nodes[mouth].pos.distance_to(start.pos), -1, {"kind": "lake_start", "lake": start.lake, "part": start.part, "to_node": mouth})
	# Ways into the goal: from the ends of its segment, or from the mouths of its lake part.
	var into_goal: Dictionary = {}
	var direct := INF
	var direct_move: Dictionary = {}
	if goal.kind == "stream":
		var goal_seg: Dictionary = segments[goal.segment]
		if not blocked.call(goal.segment, 1):
			into_goal[goal_seg.from] = {"cost": float(goal.u) - goal_seg.a0, "move": {"kind": "goal", "segment": goal.segment, "dir": 1, "from_node": goal_seg.from}}
		if not blocked.call(goal.segment, -1):
			into_goal[goal_seg.to] = {"cost": goal_seg.a1 - float(goal.u), "move": {"kind": "goal", "segment": goal.segment, "dir": -1, "from_node": goal_seg.to}}
		if start.kind == "stream" and start.segment == goal.segment:
			var along: float = float(goal.u) - float(start.u)
			var dir := 1 if along >= 0.0 else -1
			if not blocked.call(start.segment, dir):
				direct = absf(along)
				direct_move = {"kind": "direct_stream", "segment": start.segment, "dir": dir, "to_node": -1}
	else:
		var same_part: bool = start.kind == "lake" and start.lake == goal.lake and start.part == goal.part
		if same_part:
			direct = start.pos.distance_to(goal.pos)
			direct_move = {"kind": "direct_lake"}
		elif not lake_busy.call(goal.lake):
			for mouth in mouths_of(goal.lake, goal.part):
				into_goal[mouth] = {"cost": nodes[mouth].pos.distance_to(goal.pos), "move": {"kind": "lake_goal", "lake": goal.lake, "part": goal.part, "from_node": mouth}}
	var best_goal := INF
	var best_goal_node := -1
	var best_goal_move: Dictionary = {}
	while true:
		var best := -1
		var best_cost := INF
		for i in count:
			if not reached[i] and cost[i] < best_cost:
				best_cost = cost[i]
				best = i
		if best < 0: break
		reached[best] = true
		if node_busy.is_valid() and node_busy.call(best): continue
		if into_goal.has(best) and best_cost + into_goal[best].cost < best_goal:
			best_goal = best_cost + into_goal[best].cost
			best_goal_node = best
			best_goal_move = into_goal[best].move
		var node: Dictionary = nodes[best]
		var came: Dictionary = move[best]
		for id in node.segments:
			var seg: Dictionary = segments[id]
			var direction := 1 if seg.from == best else -1
			var next: int = seg.to if direction > 0 else seg.from
			if next == best or blocked.call(id, direction): continue
			var step_cost: float = best_cost + seg.length
			# Turning back on the segment just driven costs more at a junction.
			if came.get("kind") == "stream" and came.get("segment") == id and node.segments.size() > 2: step_cost += TURN_PENALTY
			_relax(cost, previous, move, next, step_cost, best, {"kind": "stream", "segment": id, "dir": direction, "from_node": best, "to_node": next})
		if node.lake >= 0 and not lake_busy.call(node.lake):
			for mouth in mouths_of(node.lake, node.part):
				if mouth == best: continue
				_relax(cost, previous, move, mouth, best_cost + node.pos.distance_to(nodes[mouth].pos), best, {"kind": "lake", "lake": node.lake, "part": node.part, "from_node": best, "to_node": mouth})
	if direct < best_goal:
		best_goal = direct
		best_goal_node = -1
		best_goal_move = direct_move
	if is_inf(best_goal): return []
	# Walk back from the goal: the move that reached each node, up to the start.
	var chain: Array = [best_goal_move]
	var walk := best_goal_node
	while walk >= 0:
		chain.push_front(move[walk])
		walk = previous[walk]
	return _legs(start, goal, chain)


static func _relax(cost: Array, previous: Array, move: Array, node: int, value: float, from: int, edge: Dictionary) -> void:
	if value >= cost[node]: return
	cost[node] = value
	previous[node] = from
	move[node] = edge


## Legs the boat drives in order: {"t": "s", "p", "a", "b", "segment", "dir"} drives along
## a stream, {"t": "l", "pts", "lake"} crosses a lake, {"t": "x"} turns on the spot.
## Returns [] when a lake crossing has no route.
func _legs(start: Dictionary, goal: Dictionary, chain: Array) -> Array:
	var legs: Array = []
	var last_segment: int = start.get("segment", -1) if start.kind == "stream" else -1
	var last_dir: int = int(start.get("dir", 0))
	var at: Vector2 = start.pos
	for edge in chain:
		match edge.kind:
			"start", "stream", "goal", "direct_stream":
				var segment: int = edge.segment
				var seg: Dictionary = segments[segment]
				var dir: int = edge.dir
				var from_arc: float = float(start.u) if edge.kind == "start" or edge.kind == "direct_stream" else _arc_of(seg, edge.from_node)
				var to_arc: float = float(goal.u) if edge.kind == "goal" or edge.kind == "direct_stream" else _arc_of(seg, edge.to_node)
				if edge.kind == "start": to_arc = _arc_of(seg, edge.to_node)
				if last_segment == segment and last_dir != dir: legs.append({"t": "x"})
				if absf(to_arc - from_arc) > 0.0001 or edge.kind != "goal":
					legs.append({"t": "s", "p": seg.path, "a": from_arc, "b": to_arc, "segment": segment, "dir": dir})
				last_segment = segment
				last_dir = dir
				at = point_at(seg.path, to_arc)
			"lake", "lake_start", "lake_goal", "direct_lake":
				var from_pos := at
				if edge.kind == "lake_start": from_pos = start.pos
				var to_pos: Vector2 = goal.pos if edge.kind == "lake_goal" or edge.kind == "direct_lake" else nodes[edge.to_node].pos
				var points: PackedVector2Array = _lake_path(int(edge.get("lake", goal.get("lake", -1))), from_pos, to_pos)
				if points.size() < 2: return []
				legs.append({"t": "l", "pts": points, "lake": edge.get("lake", goal.get("lake", -1))})
				at = to_pos
				last_segment = -1
	return _stop_before_dead_ends(legs)


func _arc_of(seg: Dictionary, node_id: int) -> float:
	return float(seg.a0) if node_id == seg.from else float(seg.a1)


## Lake crossing between two points of one lake part, along its transit navigation.
func _lake_path(lake: int, from: Vector2, to: Vector2) -> PackedVector2Array:
	if not lake_navs.has(lake): return PackedVector2Array()
	return lake_navs[lake].path(from, to)


## A stream leg that ends at a dead end stops TURN_BACK short of the tip; the turn follows.
func _stop_before_dead_ends(legs: Array) -> Array:
	for i in range(legs.size() - 1):
		if legs[i].t != "s" or legs[i + 1].t != "x": continue
		var seg: Dictionary = segments[legs[i].segment]
		var end_node: int = seg.to if legs[i].dir > 0 else seg.from
		if nodes[end_node].kind != "end": continue
		var dir: int = legs[i].dir
		var stop: float = legs[i].b - dir * TURN_BACK
		legs[i].b = maxf(stop, legs[i].a) if dir > 0 else minf(stop, legs[i].a)
	return legs


## Stream segments connected to `start_segment` through the nodes (for random targets).
func reachable_segments(start_segment: int) -> Array:
	var result: Array = []
	if start_segment < 0: return result
	var seen := {start_segment: true}
	var queue: Array = [start_segment]
	while not queue.is_empty():
		var id: int = queue.pop_back()
		result.append(id)
		var seg: Dictionary = segments[id]
		for node_id in [seg.from, seg.to]:
			for next in nodes[node_id].segments:
				if seen.has(next): continue
				seen[next] = true
				queue.append(next)
	return result
