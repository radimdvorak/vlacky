extends RefCounted
## Derived centreline graph. Each edge has two directed, right-hand lane ports.
const CELL := 128.0
const LANE_OFFSET := 13.0
## Roads are polylines. The heading of a lane is the chord of its road this far to both
## sides, so that it turns gradually through a corner and the lane beside it neither
## jumps nor runs backwards there. At a corner of `a` degrees between straight pieces the
## inner lane still moves on when this exceeds LANE_OFFSET * tan(a / 2) / cos(a / 2):
## 18.4 for a right angle.
const HEADING_REACH := 19.5
## Where a road turns back onto itself, at a point sharper than this, a chord over that
## point says nothing: there the heading of the drawn line holds, and over FOLD_EASE more
## the chord takes over again. A corner, however sharp, is no such place.
const FOLD_ANGLE := deg_to_rad(140.0)
const FOLD_EASE := 6.0
const CONTACT_EPSILON := 0.001  # Floating point precision, never a road connection.
var curves: Array[Curve2D] = []
var nodes: Array = []
var edges: Array = []
var junctions: Array[Vector2] = []
var segments: Array = []
var road_segments: Array = []
var road_lengths := PackedFloat32Array()
## Roads that end where they begin: the heading runs on over their seam.
var closed_roads := PackedByteArray()
## Offsets along each road where it turns back onto itself (mostly none).
var folds: Array[PackedFloat32Array] = []
var buckets: Dictionary = {}
var _node_cells: Dictionary = {}
var _previous_paths: Array = []
var _contacts: Array = []
## Counts the rebuilds, so data cached per junction can tell that the network changed.
var serial := 0


func rebuild(paths: Array) -> void:
	serial += 1
	var unchanged: Array[bool] = []
	for i in paths.size(): unchanged.append(i < _previous_paths.size() and paths[i] == _previous_paths[i])
	_previous_paths = paths.duplicate()
	_contacts = _contacts.filter(func(contact): return contact.a < unchanged.size() and contact.b < unchanged.size() and unchanged[contact.a] and unchanged[contact.b])
	# An unchanged road keeps its curve and the points baked into it; only the others are made again.
	var previous_curves: Array[Curve2D] = curves.duplicate()
	curves.clear()
	nodes.clear()
	edges.clear()
	junctions.clear()
	segments.clear()
	road_segments.clear()
	road_lengths = PackedFloat32Array()
	closed_roads = PackedByteArray()
	folds.clear()
	buckets.clear()
	_node_cells.clear()
	var cuts: Array = []
	for road in paths.size():
		var points: PackedVector2Array = paths[road]
		var curve: Curve2D = previous_curves[road] if unchanged[road] else _make_curve(points)
		curves.append(curve)
		var offset := 0.0
		var per_road := PackedInt32Array()
		var turns_back := PackedFloat32Array()
		var heading := Vector2.ZERO
		for i in points.size() - 1:
			var span := points[i].distance_to(points[i + 1])
			if span < 0.001: continue
			var id := segments.size()
			segments.append({"road": road, "a": points[i], "b": points[i + 1], "start": offset, "span": span, "part": i})
			per_road.append(id)
			var way := (points[i + 1] - points[i]) / span
			if heading.dot(way) < cos(FOLD_ANGLE): turns_back.append(offset)
			heading = way
			for cell in cells(points[i], points[i + 1]):
				if not buckets.has(cell): buckets[cell] = []
				buckets[cell].append(id)
			offset += span
		road_segments.append(per_road)
		folds.append(turns_back)
		road_lengths.append(offset)
		closed_roads.append(1 if points.size() > 3 and points[0] == points[-1] and offset > HEADING_REACH * 4.0 else 0)
		cuts.append([Vector2(0, _node_at(points[0])), Vector2(offset, _node_at(points[-1]))])
	for id in segments.size():
		var a: Dictionary = segments[id]
		if unchanged[a.road]: continue
		for other in candidates(a.a, a.b):
			if other == id: continue
			var b: Dictionary = segments[other]
			if not unchanged[b.road] and other < id: continue
			if a.road == b.road and absi(a.part - b.part) <= 1: continue
			if not Rect2(a.a, a.b - a.a).abs().grow(CONTACT_EPSILON).intersects(Rect2(b.a, b.b - b.a).abs().grow(CONTACT_EPSILON)): continue
			# Endpoint intersections can round differently with reversed operands.
			# Use the same order for incremental and complete rebuilds.
			var first: Dictionary = a if id < other else b
			var second: Dictionary = b if id < other else a
			var at = Geometry2D.segment_intersects_segment(first.a, first.b, second.a, second.b)
			if at == null:
				for point in [first.a, first.b]:
					if point == second.a or point == second.b: at = point; break
			if at == null: continue
			_contacts.append({"a": first.road, "b": second.road, "at": at, "offset_a": first.start + first.a.distance_to(at), "offset_b": second.start + second.a.distance_to(at)})
	for contact in _contacts:
		var node := _node_at(contact.at)
		cuts[contact.a].append(Vector2(contact.offset_a, node))
		cuts[contact.b].append(Vector2(contact.offset_b, node))
	for road in cuts.size():
		cuts[road].sort_custom(func(a, b): return a.x < b.x)
		var previous: Vector2 = cuts[road][0]
		for cut in cuts[road]:
			if cut.x - previous.x < 0.1: continue
			if cut.y == previous.y and cut.x - previous.x <= CONTACT_EPSILON: continue
			var id := edges.size()
			var a := int(previous.y)
			var b := int(cut.y)
			edges.append({"road": road, "from": a, "to": b, "start": previous.x, "end": cut.x, "length": cut.x - previous.x})
			nodes[a].ports.append({"edge": id, "direction": 1})
			nodes[b].ports.append({"edge": id, "direction": -1})
			previous = cut
	# Near-parallel retraces in older saves are not broad, unmarked junctions.
	for node in nodes:
		if node.ports.size() < 3: continue
		var axes: Array[Vector2] = []
		for port in node.ports:
			var edge: Dictionary = edges[port.edge]
			var at: float = edge.start if port.direction > 0 else edge.end
			var look: float = minf(48, edge.length * 0.5) * port.direction
			var axis: Vector2 = (curves[edge.road].sample_baked(at + look) - node.position).normalized()
			axes.append(axis)
		if axes.any(func(a): return axes.any(func(b): return absf(a.dot(b)) < 0.866)):
			junctions.append(node.position)


static func _make_curve(points: PackedVector2Array) -> Curve2D:
	var curve := Curve2D.new()
	curve.bake_interval = 4
	for point in points: curve.add_point(point)
	return curve


static func cells(a: Vector2, b: Vector2) -> Dictionary:
	# Walk long segments instead of allocating their whole diagonal bounding box.
	var result: Dictionary = {}
	var steps := maxi(1, ceili(a.distance_to(b) / (CELL * 0.5)))
	for i in steps + 1:
		var cell := Vector2i((a.lerp(b, float(i) / steps) / CELL).floor())
		for y in range(-1, 2):
			for x in range(-1, 2): result[cell + Vector2i(x, y)] = true
	return result


func candidates(a: Vector2, b: Vector2) -> Dictionary:
	return query_buckets(buckets, a, b)


static func query_buckets(index: Dictionary, a: Vector2, b: Vector2) -> Dictionary:
	var result: Dictionary = {}
	var low := Vector2i((a.min(b) / CELL).floor())
	var high := Vector2i((a.max(b) / CELL).floor())
	# Stored segments already include a one-cell margin. Small queries need
	# only their own rectangle, not a second margin in all nine neighbours.
	if (high.x - low.x + 1) * (high.y - low.y + 1) <= 16:
		for y in range(low.y, high.y + 1):
			for x in range(low.x, high.x + 1):
				for id in index.get(Vector2i(x, y), []): result[id] = true
		return result
	for cell in cells(a, b):
		for id in index.get(cell, []): result[id] = true
	return result


func _node_at(point: Vector2) -> int:
	var cell := Vector2i((point / 2).floor())
	for y in range(-1, 2):
		for x in range(-1, 2):
			for id in _node_cells.get(cell + Vector2i(x, y), []):
				if nodes[id].position.distance_to(point) <= CONTACT_EPSILON: return id
	var id := nodes.size()
	nodes.append({"position": point, "ports": []})
	if not _node_cells.has(cell): _node_cells[cell] = []
	_node_cells[cell].append(id)
	return id


func near(point: Vector2, radius: float, exclude_road := -1, road_limit := 2147483647) -> bool:
	var bucket = buckets.get(Vector2i((point / CELL).floor()))
	if bucket == null: return false
	for id in bucket:
		var segment: Dictionary = segments[id]
		if segment.road == exclude_road or segment.road >= road_limit: continue
		if Geometry2D.get_closest_point_to_segment(point, segment.a, segment.b).distance_to(point) <= radius: return true
	return false


func snap(point: Vector2, radius: float, road_limit := 2147483647) -> Vector2:
	var result := point
	var best := radius
	# Radius can grow when zoomed out, so search the swept region, not one bucket.
	for id in candidates(point - Vector2.ONE * radius, point + Vector2.ONE * radius):
		var segment: Dictionary = segments[id]
		if segment.road >= road_limit: continue
		var at := Geometry2D.get_closest_point_to_segment(point, segment.a, segment.b)
		var distance := point.distance_to(at)
		if distance < best:
			best = distance
			result = at
	return result


## The lane point as a frame without building a dictionary: `x` is the heading
## (what sample_lane calls "direction"), `origin` the position. The edge must
## exist and the direction must be 1 or -1. The offsets along the road stay those of
## the drawn polyline, only the heading is smoothed (see HEADING_REACH).
func lane_frame(edge_id: int, direction: int, distance: float) -> Transform2D:
	var edge: Dictionary = edges[edge_id]
	var road: int = edge.road
	var curve := curves[road]
	var progress := clampf(distance, 0, edge.length)
	var offset: float = edge.start + progress if direction > 0 else edge.end - progress
	var before := offset - HEADING_REACH
	var after := offset + HEADING_REACH
	var length := road_lengths[road]
	if before < 0.0 or after > length:
		if closed_roads[road]:
			if before < 0.0: before += length
			if after > length: after -= length
		else:
			before = maxf(before, 0.0)
			after = minf(after, length)
	var chord := curve.sample_baked(after) - curve.sample_baked(before)
	var span := chord.length()
	var tangent := chord * (direction / span) if span > 0.001 else Vector2.ZERO
	if span <= 0.001 or not folds[road].is_empty():
		var drawn := curve.sample_baked_with_rotation(offset).x * direction
		var gap := INF if span > 0.001 else 0.0
		for fold in folds[road]: gap = minf(gap, absf(offset - fold))
		tangent = drawn.lerp(tangent, smoothstep(HEADING_REACH, HEADING_REACH + FOLD_EASE, gap)).normalized()
		if tangent == Vector2.ZERO: tangent = drawn
	return Transform2D(tangent, Vector2.ZERO, curve.sample_baked(offset) + Vector2(-tangent.y, tangent.x) * LANE_OFFSET)


func sample_lane(edge_id: int, direction: int, distance: float) -> Dictionary:
	if edge_id < 0 or edge_id >= edges.size() or direction not in [-1, 1]: return {}
	var frame := lane_frame(edge_id, direction, distance)
	return {"position": frame.origin, "direction": frame.x, "node": edges[edge_id].to if direction > 0 else edges[edge_id].from}


func outgoing(node: int, incoming_edge := -1) -> Array:
	if node < 0 or node >= nodes.size(): return []
	return nodes[node].ports.filter(func(port): return port.edge != incoming_edge)


func locate(road: int, offset: float, direction: int) -> Dictionary:
	var result: Dictionary = {}
	for id in edges.size():
		var edge: Dictionary = edges[id]
		if edge.road != road or offset < edge.start - 0.01 or offset > edge.end + 0.01: continue
		var progress: float = offset - edge.start if direction > 0 else edge.end - offset
		result = {"edge": id, "progress": clampf(progress, 0, edge.length)}
		if progress < edge.length - 0.01: return result
	return result
