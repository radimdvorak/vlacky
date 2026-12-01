extends RefCounted
## Safe sailing water of one lake, as pure geometry.
##
## The shore is pulled in by the radius of the whole hull, so any point inside a
## part is safe for every heading: the boat may turn there without touching the
## bank. A lake whose safe water is split by a narrow neck gives several parts and
## the boat keeps to the one it is in.
##
## A path between two points starts as a straight run whenever the whole segment
## stays inside the part; otherwise it is found on a triangle graph of that part
## and shortened again with the same inside test. Nothing here is rebuilt per
## frame: graphs are made on demand and cached until the lake changes.

## Attempts to find a reachable point of open water.
const TARGET_TRIES := 30

var shore := PackedVector2Array()
## Radius of the whole hull in map units; every part keeps this far from the bank.
var radius := 0.0
## Reachable water: each entry is a simple polygon the whole hull fits into.
var parts: Array = []
var _bounds: Array[Rect2] = []
var _graphs: Array = []
var _edges: Array = []


## Builds the safe water of `lake` for a hull of `hull_radius`. When `also` is
## given (the rounded 3D water of the same lake), the result is the intersection
## of both safe areas, so the hull fits the outline of either view.
func build(lake: PackedVector2Array, hull_radius: float, also := PackedVector2Array()) -> void:
	shore = lake.duplicate()
	radius = maxf(1.0, hull_radius)
	parts = []
	_bounds = []
	_graphs = []
	_edges = []
	if lake.size() < 3: return
	# Godot's boolean/offset results use their own winding. Normalise the
	# inputs first and the outputs afterwards, so a lake drawn in either
	# direction yields the same water.
	var outline := _clockwise(lake)
	if outline.size() < 3 or is_zero_approx(_signed_area(outline)): return
	var safe: Array = filled(Geometry2D.offset_polygon(outline, -radius))
	if also.size() >= 3:
		var other := filled(Geometry2D.offset_polygon(_clockwise(also), -radius))
		var clipped: Array = []
		for first in safe:
			for second in other:
				for piece in filled(Geometry2D.intersect_polygons(first, second)):
					clipped.append(piece)
		safe = clipped
	_add_parts(safe)


## Piers cut into the safe water from the bank. The new graph can route around
## their tips while the original graph still admits the aligned docking lane.
func with_clearance(cuts: Array) -> Variant:
	var result = get_script().new()
	result.shore = shore
	result.radius = radius
	var water := parts.duplicate()
	for cut in cuts:
		var next: Array = []
		for polygon in water:
			var pieces := Geometry2D.clip_polygons(polygon, cut)
			# If a cut somehow becomes an enclosed obstacle, drop that part.
			# The simple-polygon graph may not route through holes.
			if pieces.any(func(piece): return _signed_area(piece) < 0.0): continue
			next.append_array(filled(pieces))
		water = next
	result._add_parts(water)
	return result


func _add_parts(safe: Array) -> void:
	for polygon in safe:
		if polygon.size() < 3: continue
		if _signed_area(polygon) <= 0.0: continue
		if absf(_signed_area(polygon)) < radius * radius * 0.5: continue
		parts.append(polygon)
		_bounds.append(_rect(polygon))
		_graphs.append({})
		_edges.append(_polygon_edges(polygon))


func valid() -> bool:
	return not parts.is_empty()


## Index of the part that contains `point`, or -1 for the bank.
func part_at(point: Vector2) -> int:
	for i in parts.size():
		if not _bounds[i].has_point(point): continue
		if Geometry2D.is_point_in_polygon(point, parts[i]): return i
	return -1


func contains(point: Vector2, part: int) -> bool:
	if part < 0 or part >= parts.size(): return false
	if not _bounds[part].has_point(point): return false
	return Geometry2D.is_point_in_polygon(point, parts[part])


## The whole straight run from `from` to `to` stays on safe water of `part`.
## Both ends must be inside and the run must not cross any edge of the polygon,
## so a thin spit or a bay can never be stepped over.
func can_see(from: Vector2, to: Vector2, part: int) -> bool:
	if part < 0 or part >= parts.size(): return false
	if not contains(from, part) or not contains(to, part): return false
	if from.distance_squared_to(to) < 1.0: return true
	var run := Rect2(from, Vector2.ZERO).expand(to)
	for edge in _edges[part]:
		var a: Vector2 = edge[0]
		var b: Vector2 = edge[1]
		# Cheap reject before the exact segment test.
		if maxf(a.x, b.x) < run.position.x or minf(a.x, b.x) > run.end.x: continue
		if maxf(a.y, b.y) < run.position.y or minf(a.y, b.y) > run.end.y: continue
		var hit = Geometry2D.segment_intersects_segment(from, to, a, b)
		if hit == null: continue
		# Touching at either end is allowed; crossing anywhere else is not.
		if hit.distance_to(from) <= 0.5 or hit.distance_to(to) <= 0.5: continue
		return false
	return true


## Waypoints from `from` to `to` inside safe water, or an empty list when the
## target is not reachable. The first point is `from`, the last one `to`.
func path(from: Vector2, to: Vector2) -> PackedVector2Array:
	var part := part_at(from)
	if part < 0 or not contains(to, part): return PackedVector2Array()
	if can_see(from, to, part): return PackedVector2Array([from, to])
	var points := _graph_path(from, to, part)
	if points.is_empty(): return PackedVector2Array()
	var result := _shorten(points, part)
	# A route with any unsafe leg is no route at all: the boat must stop instead.
	for i in result.size() - 1:
		if not can_see(result[i], result[i + 1], part): return PackedVector2Array()
	return result


## A safe point of open water that the boat can reach in a straight run, or
## `Vector2.INF` when this part has no such place (very small or very crooked).
func random_target(from: Vector2, part: int, rng: RandomNumberGenerator, tries := TARGET_TRIES) -> Vector2:
	if part < 0 or part >= parts.size(): return Vector2.INF
	var area := _bounds[part]
	for _attempt in tries:
		var candidate := Vector2(rng.randf_range(area.position.x, area.end.x), rng.randf_range(area.position.y, area.end.y))
		if candidate.distance_to(from) < radius * 2.0: continue
		if not contains(candidate, part): continue
		if can_see(from, candidate, part): return candidate
	return Vector2.INF


## A nearest safe stand-in for a point that is now on the bank, so a boat left
## ashore by an edited lake can come back to the water. NAN when there is none.
func nearest_safe(point: Vector2, reach: float) -> Vector2:
	var best := reach
	var result := Vector2.INF
	for i in parts.size():
		if not _bounds[i].grow(best).has_point(point): continue
		for vertex in parts[i]:
			var distance: float = vertex.distance_to(point)
			if distance < best:
				best = distance
				result = vertex
		# The centroid is a better stand-in than a vertex on a long bank.
		var centre := _centre(parts[i])
		if Geometry2D.is_point_in_polygon(centre, parts[i]) and centre.distance_to(point) < best:
			best = centre.distance_to(point)
			result = centre
	return result


func _graph_path(from: Vector2, to: Vector2, part: int) -> PackedVector2Array:
	var graph := _graph(part)
	var triangles: Array = graph.triangles
	if triangles.is_empty(): return PackedVector2Array()
	var polygon: PackedVector2Array = parts[part]
	var start := _triangle_at(polygon, triangles, from)
	var goal := _triangle_at(polygon, triangles, to)
	if start < 0 or goal < 0: return PackedVector2Array()
	var neighbours: Array = graph.neighbours
	var centroids: Array = graph.centroids
	var count := triangles.size()
	# Dijkstra over a few dozen triangles; an array scan is plenty.
	var cost: Array = []
	cost.resize(count)
	cost.fill(INF)
	var previous: Array = []
	previous.resize(count)
	previous.fill(-1)
	var done: Array = []
	done.resize(count)
	done.fill(false)
	cost[start] = 0.0
	while true:
		var best := -1
		var best_cost := INF
		for i in count:
			if not done[i] and cost[i] < best_cost:
				best_cost = cost[i]
				best = i
		if best < 0 or best == goal: break
		done[best] = true
		for next in neighbours[best]:
			var step: float = best_cost + (centroids[best] as Vector2).distance_to(centroids[next])
			if step < cost[next]:
				cost[next] = step
				previous[next] = best
	if is_inf(cost[goal]): return PackedVector2Array()
	var order: Array = []
	var node := goal
	while node >= 0:
		order.push_front(node)
		node = previous[node]
	var points := PackedVector2Array([from])
	for index in order:
		if index == start or index == goal: continue
		points.append(centroids[index])
	points.append(to)
	return points


## Greedy pull: from each kept point jump to the furthest one still in sight.
func _shorten(points: PackedVector2Array, part: int) -> PackedVector2Array:
	if points.size() <= 2: return points
	var result := PackedVector2Array([points[0]])
	var index := 0
	while index < points.size() - 1:
		var next := points.size() - 1
		while next > index + 1 and not can_see(points[index], points[next], part):
			next -= 1
		result.append(points[next])
		index = next
	return result


func _graph(part: int) -> Dictionary:
	if not _graphs[part].is_empty(): return _graphs[part]
	var polygon: PackedVector2Array = parts[part]
	var indices := Geometry2D.triangulate_polygon(polygon)
	var triangles: Array = []
	var centroids: Array = []
	var edges := {}
	for i in range(0, indices.size(), 3):
		var tri := [indices[i], indices[i + 1], indices[i + 2]]
		var index := triangles.size()
		triangles.append(tri)
		centroids.append((polygon[tri[0]] + polygon[tri[1]] + polygon[tri[2]]) / 3.0)
		for edge in 3:
			var a: int = tri[edge]
			var b: int = tri[(edge + 1) % 3]
			var key := Vector2i(mini(a, b), maxi(a, b))
			if not edges.has(key): edges[key] = []
			edges[key].append(index)
	var neighbours: Array = []
	for i in triangles.size(): neighbours.append([])
	for key in edges:
		var shared: Array = edges[key]
		for i in shared.size():
			for j in shared.size():
				if i != j: neighbours[shared[i]].append(shared[j])
	_graphs[part] = {"triangles": triangles, "centroids": centroids, "neighbours": neighbours}
	return _graphs[part]


static func _triangle_at(polygon: PackedVector2Array, triangles: Array, point: Vector2) -> int:
	for i in triangles.size():
		var tri: Array = triangles[i]
		var a := polygon[tri[0]]
		var b := polygon[tri[1]]
		var c := polygon[tri[2]]
		if _in_triangle(point, a, b, c): return i
	# A point on an edge can miss every triangle by rounding; take the nearest.
	var best := -1
	var best_distance := INF
	for i in triangles.size():
		var tri: Array = triangles[i]
		var centre := (polygon[tri[0]] + polygon[tri[1]] + polygon[tri[2]]) / 3.0
		var distance := centre.distance_squared_to(point)
		if distance < best_distance:
			best_distance = distance
			best = i
	return best


static func _in_triangle(point: Vector2, a: Vector2, b: Vector2, c: Vector2) -> bool:
	var ab := (b - a).cross(point - a)
	var bc := (c - b).cross(point - b)
	var ca := (a - c).cross(point - c)
	var has_negative := ab < 0.0 or bc < 0.0 or ca < 0.0
	var has_positive := ab > 0.0 or bc > 0.0 or ca > 0.0
	return not (has_negative and has_positive)


static func _polygon_edges(polygon: PackedVector2Array) -> Array:
	var edges: Array = []
	for i in polygon.size():
		edges.append([polygon[i], polygon[(i + 1) % polygon.size()]])
	return edges


## Filled polygons from a Geometry2D result. Clockwise polygons are outers,
## counter-clockwise ones are holes and are never appended as separate sailable
## parts. A result that is entirely counter-clockwise is one reversed outline and
## is simply turned around.
static func filled(polygons: Array) -> Array:
	var sign := 1.0
	var largest := 0.0
	for polygon in polygons:
		if not polygon is PackedVector2Array or polygon.size() < 3: continue
		var area := _signed_area(polygon)
		if absf(area) > largest:
			largest = absf(area)
			sign = signf(area)
	if is_zero_approx(largest): return []
	# The biggest ring is an outer, whatever winding Geometry2D chose. Flip
	# every ring when that outer is counter-clockwise, so outers end positive
	# and holes negative even for a lake drawn backwards.
	var flip := sign < 0.0
	var outers: Array = []
	var holes: Array = []
	for polygon in polygons:
		if not polygon is PackedVector2Array or polygon.size() < 3: continue
		var area := _signed_area(polygon)
		if is_zero_approx(area): continue
		var oriented: PackedVector2Array = polygon.duplicate()
		if flip: oriented.reverse()
		if (area > 0.0) == (sign > 0.0): outers.append(oriented)
		else: holes.append(oriented)
	if holes.is_empty(): return outers
	var pieces: Array = outers
	for hole in holes:
		var next: Array = []
		for piece in pieces:
			for part in Geometry2D.exclude_polygons(piece, hole):
				if part.size() >= 3 and _signed_area(part) > 0.0:
					next.append(part)
		pieces = next
		if pieces.is_empty(): break
	return pieces


static func _clockwise(polygon: PackedVector2Array) -> PackedVector2Array:
	var result := polygon.duplicate()
	if _signed_area(result) < 0.0: result.reverse()
	return result


static func _signed_area(polygon: PackedVector2Array) -> float:
	var total := 0.0
	for i in polygon.size():
		total += polygon[i].cross(polygon[(i + 1) % polygon.size()])
	return total * 0.5


static func _rect(polygon: PackedVector2Array) -> Rect2:
	var box := Rect2(polygon[0], Vector2.ZERO)
	for point in polygon: box = box.expand(point)
	return box


static func _centre(polygon: PackedVector2Array) -> Vector2:
	var centre := Vector2.ZERO
	for point in polygon: centre += point
	return centre / polygon.size()
