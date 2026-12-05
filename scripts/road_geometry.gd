extends RefCounted
## One persisted centreline geometry for drawing, routing and subsequent edits.
const Network := preload("res://scripts/road_network.gd")
const GRID := 0.001
const END_SNAP := 26.0
const HIDDEN_JOIN := 13.0
## A road whose later point returns this close to an earlier stretch, heading back the way it came.
const FOLD_GAP := 2.0
## Points behind a point that are compared with it; a fold is local, so this bounds the work.
const FOLD_WINDOW := 48


## Whether the centreline doubles back onto itself: a point comes back within
## FOLD_GAP of a segment it passed earlier while travelling the opposite way.
## A hairpin keeps its arms apart by the turn radius, so it is not a fold.
static func folds_back(points: PackedVector2Array) -> bool:
	for j in range(2, points.size()):
		var travel := (points[j] - points[j - 1]).normalized()
		if travel.is_zero_approx(): continue
		for i in range(maxi(0, j - FOLD_WINDOW), j - 1):
			var earlier := (points[i + 1] - points[i]).normalized()
			if earlier.is_zero_approx() or earlier.dot(travel) > -0.5: continue
			if Geometry2D.get_closest_point_to_segment(points[j], points[i], points[i + 1]).distance_to(points[j]) <= FOLD_GAP:
				return true
	return false


static func normalize(paths: Array, protected_ends: Array[Vector2] = []) -> Array:
	var result := paths.duplicate()
	for pass_index in 4:
		var next := _normalize_once(result, protected_ends)
		if next == result: return result
		result = next
	return result


static func _normalize_once(paths: Array, protected_ends: Array[Vector2]) -> Array:
	var clean: Array = []
	for path in paths:
		var points := PackedVector2Array()
		for point in path: _append(points, _quantize(point))
		if points.size() >= 2: clean.append(points)
	var index := Network.new()
	index.rebuild(clean)
	var indexed := clean.duplicate()
	var snapped := clean.duplicate()
	var pins := {}
	for road in clean.size():
		var points: PackedVector2Array = clean[road]
		if points[0] == points[-1]: continue
		for side in [0, 1]:
			var point := points[0] if side == 0 else points[-1]
			if protected_ends.any(func(anchor): return anchor.distance_to(point) < GRID * 2): continue
			if index.nodes.any(func(node): return node.position.distance_to(point) <= GRID and node.ports.size() > 1): continue
			var outward := (point - points[1 if side == 0 else -2]).normalized()
			var best := END_SNAP
			var destination := point
			var receiving := {}
			var offset := 0.0 if side == 0 else index.curves[road].get_baked_length()
			for id in index.candidates(point - Vector2.ONE * END_SNAP, point + Vector2.ONE * END_SNAP):
				var segment: Dictionary = index.segments[id]
				var at := Geometry2D.get_closest_point_to_segment(point, segment.a, segment.b)
				if protected_ends.any(func(anchor): return anchor.distance_to(at) < GRID * 2): continue
				if segment.road == road and absf(segment.start + segment.a.distance_to(at) - offset) < 60: continue
				var distance := point.distance_to(at)
				if distance > best: continue
				var transverse := absf(outward.dot((segment.b - segment.a).normalized())) < 0.866
				var retrace: bool = segment.road < road and distance <= HIDDEN_JOIN and absf(outward.dot((segment.b - segment.a).normalized())) > 0.995
				var target: PackedVector2Array = clean[segment.road]
				var target_end := at == target[0] or at == target[-1]
				var facing := target_end and outward.dot((at - point).normalized()) > 0.7
				if not transverse and not facing and not retrace: continue
				# A pair of facing ends chooses one existing anchor, not two
				# simultaneous moves that exchange their old positions.
				if target_end and segment.road > road: continue
				best = distance
				destination = _quantize(at)
				receiving = segment
			var changed: PackedVector2Array = snapped[road].duplicate()
			changed[0 if side == 0 else changed.size() - 1] = destination
			snapped[road] = changed
			if not receiving.is_empty():
				var key := Vector2i(receiving.road, receiving.part)
				if not pins.has(key): pins[key] = []
				pins[key].append(destination)
	for road in snapped.size():
		var original: PackedVector2Array = snapped[road]
		var pinned := PackedVector2Array()
		for i in original.size() - 1:
			var points: Array = pins.get(Vector2i(road, i), []).duplicate()
			points.append(original[i])
			points.sort_custom(func(a, b): return original[i].distance_squared_to(a) < original[i].distance_squared_to(b))
			for point in points: _append(pinned, point)
		_append(pinned, original[-1])
		snapped[road] = pinned
	clean = _split_overlaps(snapped, protected_ends, index if snapped == indexed else null)
	if clean != indexed: index.rebuild(clean)
	var parent: Array[int] = []
	for id in index.nodes.size(): parent.append(id)
	var pairs := {}
	for edge in index.edges:
		var pair := Vector2i(mini(edge.from, edge.to), maxi(edge.from, edge.to))
		if not pairs.has(pair): pairs[pair] = []
		pairs[pair].append(edge)
	for pair in pairs:
		var edges: Array = pairs[pair]
		if edges.size() < 2 or not edges.all(func(edge): return edge.length <= HIDDEN_JOIN * 2): continue
		if index.nodes[pair.x].position.distance_to(index.nodes[pair.y].position) > HIDDEN_JOIN: continue
		var reference: Dictionary = edges[0]
		var strip := _slice(clean[reference.road], reference.start, reference.end, index.nodes[reference.from].position, index.nodes[reference.to].position)
		# Subdivisions of an ordinary long retrace are duplicates, not tiny
		# loops: contracting all of them could erase an entire straight road.
		if edges.all(func(edge): return _same_strip(strip, _slice(clean[edge.road], edge.start, edge.end, index.nodes[edge.from].position, index.nodes[edge.to].position), GRID * 2)): continue
		parent[_root(parent, pair.y)] = _root(parent, pair.x)
	var result: Array = []
	var accepted := {}
	for road in clean.size():
		var current := PackedVector2Array()
		for edge in index.edges:
			if edge.road != road: continue
			var a := _root(parent, edge.from)
			var b := _root(parent, edge.to)
			var start := _quantize(index.nodes[a].position)
			var end := _quantize(index.nodes[b].position)
			if a == b and edge.length <= HIDDEN_JOIN * 2:
				_append(current, start)
				continue
			var piece := _slice(clean[road], edge.start, edge.end, start, end)
			var key := Vector2i(mini(a, b), maxi(a, b))
			var duplicate := false
			for previous in accepted.get(key, []):
				if _same_strip(piece, previous): duplicate = true; break
			if duplicate:
				if current.size() >= 2: result.append(current)
				current = PackedVector2Array()
				continue
			if not accepted.has(key): accepted[key] = []
			accepted[key].append(piece)
			for point in piece: _append(current, point)
		if current.size() >= 2: result.append(current)
	return _merge_seams(result, index if result == clean else null)


static func _root(parent: Array[int], id: int) -> int:
	while parent[id] != id: id = parent[id]
	return id


static func _quantize(point: Vector2) -> Vector2:
	return Vector2(roundf(point.x * 1000.0) / 1000.0, roundf(point.y * 1000.0) / 1000.0)


static func _merge_seams(paths: Array, existing = null) -> Array:
	var result := paths.duplicate()
	var graph: RefCounted = existing if existing != null else Network.new()
	if existing == null: graph.rebuild(result)
	var redirects: Array[int] = []
	for id in result.size(): redirects.append(id)
	for node in graph.nodes:
		if node.ports.size() != 2: continue
		var a := _root(redirects, graph.edges[node.ports[0].edge].road)
		var b := _root(redirects, graph.edges[node.ports[1].edge].road)
		if a == b or result[a].is_empty() or result[b].is_empty(): continue
		var first: PackedVector2Array = result[a].duplicate()
		var second: PackedVector2Array = result[b].duplicate()
		if first[0] == node.position: first.reverse()
		if second[-1] == node.position: second.reverse()
		if first[-1] != node.position or second[0] != node.position: continue
		if (first[-1] - first[-2]).normalized().dot((second[1] - second[0]).normalized()) < 0.866: continue
		if first.size() + second.size() - 1 > 4096: continue
		first.append_array(second.slice(1))
		result[a] = first
		result[b] = PackedVector2Array()
		redirects[b] = a
	return result.filter(func(path): return path.size() >= 2)


static func _append(points: PackedVector2Array, point: Vector2) -> void:
	if points.is_empty() or points[-1] != point: points.append(point)


static func _slice(points: PackedVector2Array, low: float, high: float, start: Vector2, end: Vector2) -> PackedVector2Array:
	var result := PackedVector2Array([start])
	var offset := 0.0
	for i in range(1, points.size()):
		offset += points[i - 1].distance_to(points[i])
		if offset > low + GRID and offset < high - GRID: _append(result, points[i])
	_append(result, end)
	return result


static func _split_overlaps(paths: Array, protected_ends: Array[Vector2], existing = null) -> Array:
	var index: RefCounted = existing if existing != null else Network.new()
	if existing == null: index.rebuild(paths)
	var result: Array = []
	for road in paths.size():
		var path: PackedVector2Array = paths[road]
		var on_path := {}
		for point in path: on_path[point] = true
		var closed := path[0] == path[-1]
		var anchors := {}
		var joined_ends := {}
		var cuts_by_part: Array[Dictionary] = []
		for i in path.size() - 1:
			var a: Vector2 = path[i]
			var b: Vector2 = path[i + 1]
			var axis := b - a
			var length_squared := axis.length_squared()
			var direction := axis.normalized()
			var cuts := {}
			cuts_by_part.append(cuts)
			for id in index.candidates(a, b):
				var other: Dictionary = index.segments[id]
				if absf(direction.dot((other.b - other.a).normalized())) < 0.995: continue
				var prior: PackedVector2Array = paths[other.road]
				for point in [other.a, other.b]:
					var along := axis.dot(point - a)
					if along <= 0.0 or along >= length_squared:
						if closed or other.road >= road or on_path.has(point): continue
						if point != prior[0] and point != prior[-1]: continue
						var end := 0 if along <= 0.0 else path.size() - 1
						if i != (0 if end == 0 else end - 1): continue
						var tip: Vector2 = path[end]
						var link: Vector2 = point - tip
						if link.length() > HIDDEN_JOIN or absf(direction.dot(link.normalized())) >= 0.866: continue
						if joined_ends.has(end) and tip.distance_squared_to(joined_ends[end]) <= link.length_squared(): continue
						if protected_ends.any(func(anchor): return anchor.distance_to(tip) < GRID * 2 or anchor.distance_to(point) < GRID * 2): continue
						if _side_arm_connects(index, paths, road, tip, point): joined_ends[end] = point
						continue
					var distance := Geometry2D.get_closest_point_to_segment(point, a, b).distance_to(point)
					if distance <= GRID:
						cuts[point] = along
						on_path[point] = true
						continue
					if distance > HIDDEN_JOIN or other.road >= road or on_path.has(point): continue
					if point != prior[0] and point != prior[-1]: continue
					# A displaced endpoint anchors the retrace once. Copying it
					# into every nearby span makes the stroke double back, then
					# the next pass splits and copies those new intersections.
					if not anchors.has(point) or distance < anchors[point].distance:
						anchors[point] = {"part": i, "along": along, "distance": distance}
		for point in anchors:
			if on_path.has(point): continue
			var anchor: Dictionary = anchors[point]
			cuts_by_part[anchor.part][point] = anchor.along
			on_path[point] = true
		var points := PackedVector2Array()
		for i in path.size():
			var joined: Vector2 = joined_ends.get(i, path[i])
			_append(points, path[i] if on_path.has(joined) else joined)
			if i == cuts_by_part.size(): break
			var offsets := cuts_by_part[i]
			var cuts := offsets.keys()
			cuts.sort_custom(func(first, second): return offsets[first] < offsets[second])
			for point in cuts: _append(points, point)
		if points.size() >= 2: result.append(points)
	return result


static func _side_arm_connects(index: RefCounted, paths: Array, road: int, tip: Vector2, anchor: Vector2) -> bool:
	# A snap to the side arm of a junction can leave the earlier, nearly
	# parallel arm's endpoint just outside this stroke. Use the existing
	# junction without adding a short segment that retraces the side arm.
	for id in index.candidates(tip, anchor):
		var other: Dictionary = index.segments[id]
		if other.road == road: continue
		var arm: PackedVector2Array = paths[other.road]
		if other.a == anchor and other.b == tip and other.part == 0 and arm.size() > 2: return true
		if other.b == anchor and other.a == tip and other.part == arm.size() - 2 and arm.size() > 2: return true
	return false


static func _same_strip(a: PackedVector2Array, b: PackedVector2Array, allowance := HIDDEN_JOIN) -> bool:
	for pair in [[a, b], [b, a]]:
		for point in pair[0]:
			var distance := INF
			for i in pair[1].size() - 1:
				distance = minf(distance, Geometry2D.get_closest_point_to_segment(point, pair[1][i], pair[1][i + 1]).distance_to(point))
			if distance > allowance: return false
	return true


## Rebind a centreline location after canonical roads have merged or split.
static func remap(paths: Array, previous: Array, road: int, offset: float, direction: int) -> Dictionary:
	if road < 0 or road >= previous.size(): return {}
	var source := _curve(previous[road])
	var pose := source.sample_baked_with_rotation(clampf(offset, 0, source.get_baked_length()))
	var best := END_SNAP + HIDDEN_JOIN
	var result := {}
	for id in paths.size():
		if paths[id] == previous[road]: return {"road": id, "offset": offset, "direction": direction}
		var curve := _curve(paths[id])
		var along := 0.0
		for part in paths[id].size() - 1:
			var a: Vector2 = paths[id][part]
			var b: Vector2 = paths[id][part + 1]
			var at := Geometry2D.get_closest_point_to_segment(pose.origin, a, b)
			var alignment := pose.x.dot((b - a).normalized())
			var score := pose.origin.distance_to(at) + (0.01 if alignment < 0 else 0.0) + (0.0 if id == road else 0.001)
			if absf(alignment) >= 0.5 and score < best:
				best = score
				result = {"road": id, "offset": clampf(along + a.distance_to(at), 0, curve.get_baked_length()), "direction": direction if alignment >= 0 else -direction}
			along += a.distance_to(b)
	return result


static func _curve(points: PackedVector2Array) -> Curve2D:
	var curve := Curve2D.new()
	curve.bake_interval = 4
	for point in points: curve.add_point(point)
	return curve
