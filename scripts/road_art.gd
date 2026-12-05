extends RefCounted
## Static warm grey ribbons, two lanes and narrow timber bridges.
const Stroke := preload("res://scripts/stream_art.gd")
const DrawBatch := preload("res://scripts/draw_batch.gd")
const WIDTH := 52.0
const SHOULDER := 60.0
## A junction this near a centre marking or a railing piece removes it.
const JUNCTION_REACH := 42.0
## A road this near a railing piece or post removes it.
const ROAD_REACH := WIDTH * 0.5 + 3
## Road count limit that admits every road of a network.
const ALL_ROADS := 2147483647


## Drawing data of the committed roads: the first `count` curves of a network, the
## ones a preview stroke never changes. `junctions` are the junctions of those roads
## alone; the drawing adds what a preview contributes on top of them.
class Cache extends RefCounted:
	var count := 0
	var junctions: Array = []
	## Per committed road: `outline`, the `box` of its curve and its centre `marks` (point pairs).
	var roads: Array = []
	## Bridge parts of the committed roads by road and interval, as of the last drawing.
	var bridges: Dictionary = {}


static func draw_strip(canvas, points: PackedVector2Array, winter: bool) -> void:
	Stroke.ribbon(canvas, points, SHOULDER, Color("d7ded4") if winter else Color("c6bea4"))
	Stroke.ribbon(canvas, points, WIDTH, Color("aaaeb0") if winter else Color("a8a397"))
	var curve := Curve2D.new()
	for point in points: curve.add_point(point)
	var at := 24.0
	while at + 20 < curve.get_baked_length() - 12:
		canvas.draw_polyline(_piece(curve, Vector2(at, at + 20)), Color("eee7d5"), 2, true)
		at += 48


static func _piece(curve: Curve2D, interval: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	var steps := maxi(1, ceili((interval.y - interval.x) / 8))
	var length := curve.get_baked_length()
	for i in steps + 1:
		var offset := lerpf(interval.x, interval.y, float(i) / steps)
		points.append(curve.sample_baked(fposmod(offset, length) if offset > length else offset))
	return points


## The drawing data of the first `count` curves of `network`, which must be the committed roads.
static func build_cache(network, count: int, committed_junctions: Array) -> Cache:
	var cache := Cache.new()
	cache.count = count
	cache.junctions = committed_junctions
	for road in count:
		var baked: PackedVector2Array = network.curves[road].get_baked_points()
		cache.roads.append({"outline": DrawBatch.simplify(baked), "box": _box(baked), "marks": _road_marks(network, road, committed_junctions)})
	return cache


static func draw_roads(canvas, network, bridges: Array, winter: bool, cache: Cache = null) -> void:
	var shoulder := Color("d7ded4") if winter else Color("c6bea4")
	var pavement := Color("aaaeb0") if winter else Color("a8a397")
	var junctions: Array = network.junctions
	var roads: int = network.curves.size()
	# The committed roads come from the cache while their junctions still hold; otherwise
	# every road is drawn from the network itself.
	var committed := 0
	var added = []
	if cache != null and cache.count <= roads:
		var found = _junctions_added(cache.junctions, junctions)
		if found != null:
			committed = cache.count
			added = found
	var previews: Array = []
	for road in range(committed, roads): previews.append(_box(network.curves[road].get_baked_points()))
	# Straight stretches need few vertices; dense baked points multiplied the
	# antialiased ribbon geometry the tablet GPU draws every frame.
	var outlines: Array = []
	for road in roads:
		outlines.append(cache.roads[road].outline if road < committed else DrawBatch.simplify(network.curves[road].get_baked_points()))
	var parts: Array = []
	var kept: Dictionary = {}
	for bridge in bridges:
		var road: int = bridge.road
		var part: Dictionary
		if road < committed:
			var key := "%d@%s" % [road, bridge.interval]
			part = cache.bridges.get(key, {})
			if part.is_empty(): part = _bridge_parts(network, road, _bridge_shape(network, road, bridge.interval), cache.junctions, cache.count)
			kept[key] = part
			# A preview that does not reach this bridge leaves its railing and posts as cached.
			if _reaches_points(part.box, added) or _reaches_boxes(part.box, previews):
				part = _bridge_parts(network, road, part, junctions, ALL_ROADS, true)
		else:
			part = _bridge_parts(network, road, _bridge_shape(network, road, bridge.interval), junctions, ALL_ROADS)
		parts.append(part)
	if cache != null and committed > 0: cache.bridges = kept
	for points in outlines: Stroke.ribbon(canvas, points, SHOULDER, shoulder)
	for part in parts:
		Stroke.ribbon(canvas, part.piece, 72, Color("ad8f65"))
		if not part.planks.is_empty(): canvas.draw_multiline(part.planks, Color("d6bd8d"), 3, true)
	for points in outlines: Stroke.ribbon(canvas, points, WIDTH, pavement)
	var marks := PackedVector2Array()
	for road in roads:
		if road >= committed:
			marks.append_array(_road_marks(network, road, junctions))
		elif _reaches_points(cache.roads[road].box, added):
			marks.append_array(_marks_clear(cache.roads[road].marks, junctions))
		else:
			marks.append_array(cache.roads[road].marks)
	if not marks.is_empty(): canvas.draw_multiline(marks, Color("eee7d5"), 2, true)
	for part in parts:
		for side in part.sides:
			if not side.rail.is_empty(): canvas.draw_multiline(side.rail, Color("cbb080"), 4, true)
			side.posts.paint(canvas)


## Centre markings of one road as point pairs, every 48 px, where no other road
## covers them and no junction lies near.
static func _road_marks(network, road: int, junctions: Array) -> PackedVector2Array:
	var curve: Curve2D = network.curves[road]
	var length: float = curve.get_baked_length()
	var marks := PackedVector2Array()
	var start := 24.0
	while start + 20 < length - 12:
		var a: Vector2 = curve.sample_baked(start)
		var b: Vector2 = curve.sample_baked(start + 20)
		if not _covered(network, road, a, b) and not _junction_on_segment(junctions, a, b):
			marks.append(a)
			marks.append(b)
		start += 48
	return marks


## Whether a road with a lower index runs alongside the stretch a-b.
static func _covered(network, road: int, a: Vector2, b: Vector2) -> bool:
	for id in network.candidates(a, b):
		var segment: Dictionary = network.segments[id]
		if segment.road >= road or absf((b - a).normalized().dot((segment.b - segment.a).normalized())) < 0.866: continue
		if Geometry2D.get_closest_point_to_segment((a + b) * 0.5, segment.a, segment.b).distance_to((a + b) * 0.5) < WIDTH * 0.5: return true
	return false


## The marking pairs that no junction in `junctions` lies near.
static func _marks_clear(marks: PackedVector2Array, junctions: Array) -> PackedVector2Array:
	var kept := PackedVector2Array()
	for i in range(0, marks.size(), 2):
		if _junction_on_segment(junctions, marks[i], marks[i + 1]): continue
		kept.append(marks[i])
		kept.append(marks[i + 1])
	return kept


static func _junction_on_segment(junctions: Array, a: Vector2, b: Vector2) -> bool:
	for point in junctions:
		if Geometry2D.get_closest_point_to_segment(point, a, b).distance_squared_to(point) < JUNCTION_REACH * JUNCTION_REACH: return true
	return false


static func _junction_within(junctions: Array, at: Vector2, reach: float) -> bool:
	for point in junctions:
		if point.distance_squared_to(at) < reach * reach: return true
	return false


## The junctions of `full` that `committed` lacks, or null when a committed junction is gone
## (then the cache cannot be trusted for this drawing).
static func _junctions_added(committed: Array, full: Array):
	if committed == full: return []
	for point in committed:
		if not _junction_within(full, point, 0.01): return null
	var added: Array = []
	for point in full:
		if not _junction_within(committed, point, 0.01): added.append(point)
	return added


## Whether any of the points lies within the reach of a junction-sensitive drawing in `box`.
static func _reaches_points(box: Rect2, points: Array) -> bool:
	var reach := box.grow(JUNCTION_REACH + 1.0)
	for point in points:
		if reach.has_point(point): return true
	return false


static func _reaches_boxes(box: Rect2, others: Array) -> bool:
	var reach := box.grow(JUNCTION_REACH + 1.0)
	for other in others:
		if reach.intersects(other): return true
	return false


static func _box(points: PackedVector2Array) -> Rect2:
	if points.is_empty(): return Rect2()
	var box := Rect2(points[0], Vector2.ZERO)
	for point in points: box = box.expand(point)
	return box


static func _planks(curve: Curve2D, interval: Vector2) -> PackedVector2Array:
	var length := curve.get_baked_length()
	var at: float = interval.x
	var planks := PackedVector2Array()
	while at <= interval.y:
		var sample := curve.sample_baked_with_rotation(fposmod(at, length) if at > length else at)
		planks.append_array(PackedVector2Array([sample.origin - sample.y * 34, sample.origin + sample.y * 34]))
		at += 16
	return planks


## Deck, planks and the two railing sides of a bridge before the neighbouring roads and junctions are considered.
static func _bridge_shape(network, road: int, interval: Vector2) -> Dictionary:
	var curve: Curve2D = network.curves[road]
	var length := curve.get_baked_length()
	var sides := [PackedVector2Array(), PackedVector2Array()]
	var steps := maxi(1, ceili((interval.y - interval.x) / 8))
	for i in steps + 1:
		var at := lerpf(interval.x, interval.y, float(i) / steps)
		var sample := curve.sample_baked_with_rotation(fposmod(at, length) if at > length else at)
		var taper := smoothstep(0, 18, minf(at - interval.x, interval.y - at))
		for side in 2: sides[side].append(sample.origin + sample.y * (-1 if side == 0 else 1) * lerpf(29, 35, taper))
	var shape := {"piece": _piece(curve, interval), "planks": _planks(curve, interval), "sides": [], "box": _box(sides[0]).merge(_box(sides[1]))}
	for points in sides: shape.sides.append({"points": points})
	return shape


## The drawn parts of a bridge. With `narrow`, only the railing and post candidates
## that the shape already kept are checked again.
static func _bridge_parts(network, road: int, shape: Dictionary, junctions: Array, limit: int, narrow := false) -> Dictionary:
	var parts := {"piece": shape.piece, "planks": shape.planks, "box": shape.box, "sides": []}
	for shape_side in shape.sides:
		var points: PackedVector2Array = shape_side.points
		var rail_from: PackedInt32Array = shape_side.rail_idx if narrow else _ids(0, points.size() - 1, 1)
		var post_from: PackedInt32Array = shape_side.post_idx if narrow else _ids(2, points.size() - 2, 3)
		var rail_idx := _rail_pass(points, rail_from, road, junctions, network, limit)
		var post_idx := _post_pass(points, post_from, road, junctions, network, limit)
		parts.sides.append({"points": points, "rail_idx": rail_idx, "post_idx": post_idx, "rail": _rail_points(points, rail_idx), "posts": _post_batch(points, post_idx)})
	return parts


static func _ids(start: int, stop: int, step: int) -> PackedInt32Array:
	var ids := PackedInt32Array()
	for i in range(start, stop, step): ids.append(i)
	return ids


## The railing pieces (point i to i + 1) of `candidates` that stay clear of junctions and other roads.
static func _rail_pass(points: PackedVector2Array, candidates: PackedInt32Array, road: int, junctions: Array, network, limit: int) -> PackedInt32Array:
	var kept := PackedInt32Array()
	for i in candidates:
		var mid: Vector2 = (points[i] + points[i + 1]) * 0.5
		if _junction_within(junctions, mid, JUNCTION_REACH) or network.near(mid, ROAD_REACH, road, limit): continue
		kept.append(i)
	return kept


static func _post_pass(points: PackedVector2Array, candidates: PackedInt32Array, road: int, junctions: Array, network, limit: int) -> PackedInt32Array:
	var kept := PackedInt32Array()
	for i in candidates:
		if _junction_within(junctions, points[i], JUNCTION_REACH) or network.near(points[i], ROAD_REACH, road, limit): continue
		kept.append(i)
	return kept


static func _rail_points(points: PackedVector2Array, indices: PackedInt32Array) -> PackedVector2Array:
	var railing := PackedVector2Array()
	for i in indices:
		railing.append(points[i])
		railing.append(points[i + 1])
	return railing


static func _post_batch(points: PackedVector2Array, indices: PackedInt32Array):
	var posts := DrawBatch.new()
	for i in indices:
		posts.circle(points[i], 3.5, Color("927b5b"))
		posts.circle(points[i] - Vector2.ONE, 2, Color("ead5a7"))
	return posts
