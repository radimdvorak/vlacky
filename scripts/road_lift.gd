extends RefCounted
## How high a road lies, shared by the 3D build and the 2D decisions that must
## agree with it (zebras): where roads touch, how a raised junction lifts every
## road through it and how a level crossing eases a road down. No view code.
const Network := preload("res://scripts/road_network.gd")
const BridgeProfile := preload("res://scripts/bridge_profile.gd")
const INDEX_STEP := 24.0
const MAX_INDEX_SEGMENTS := 20000
const MAX_INDEX_ENTRIES := 240000
const MAX_CONTACT_CHECKS := 200000
const MAX_CONTACTS := 2048
## Ends this close to another road touch it, though the network leaves them apart.
const CONTACT_GAP := 0.1
## A road this close to the road point of a level crossing runs through it.
const LEVEL_REACH := 2.0
## Half the railway footprint, ties and rolling stock included, that such a road
## keeps level when it crosses at a right angle.
const LEVEL_FOOTPRINT := 34.0


## Short bucketed pieces of the road paths: {"segments", "buckets", "complete"}.
static func index(paths: Array) -> Dictionary:
	var segments: Array = []
	var buckets: Dictionary = {}
	var entries := 0
	for id in paths.size():
		var points: PackedVector2Array = paths[id]
		if points.size() < 2: continue
		var offset := 0.0
		for i in range(1, points.size()):
			var a: Vector2 = points[i - 1]
			var b: Vector2 = points[i]
			var span := a.distance_to(b)
			if span < 0.001: continue
			var chunks := maxi(1, ceili(span / INDEX_STEP))
			for chunk in chunks:
				if segments.size() >= MAX_INDEX_SEGMENTS: return {"segments": segments, "buckets": buckets, "complete": false}
				var chunk_a: Vector2 = a.lerp(b, float(chunk) / chunks)
				var chunk_b: Vector2 = a.lerp(b, float(chunk + 1) / chunks)
				var segment := segments.size()
				segments.append({"road": id, "offset": offset + span * chunk / chunks,
					"length": span / chunks, "a": chunk_a, "b": chunk_b})
				for cell in Network.cells(chunk_a, chunk_b):
					if not buckets.has(cell): buckets[cell] = []
					buckets[cell].append(segment)
					entries += 1
					if entries > MAX_INDEX_ENTRIES: return {"segments": segments, "buckets": buckets, "complete": false}
			offset += span
	return {"segments": segments, "buckets": buckets, "complete": true}


## Where two different roads cross or touch: {"pairs": {key: [points]}, "checks"}.
static func contacts(segments: Array, buckets: Dictionary) -> Dictionary:
	var scan := ContactScan.new(segments, buckets)
	scan.run()
	return {"pairs": scan.pairs, "checks": scan.checks}


## The search behind contacts(), which a build in slices can spread over several frames;
## the result does not depend on how it was sliced.
class ContactScan:
	var pairs: Dictionary = {}
	var checks := 0
	var _segments: Array
	var _buckets: Dictionary
	# Plain typed columns: almost every pair of a bucket is one road or far apart, and
	# must be turned down without touching the records.
	var _roads := PackedInt32Array()
	var _boxes: Array[Rect2] = []
	var _seen_pairs := {}
	var _count := 0
	var _next := 0

	func _init(segments: Array, buckets: Dictionary) -> void:
		_segments = segments
		_buckets = buckets
		for segment in segments:
			_roads.append(int(segment.road))
			# Wider than CONTACT_GAP on both sides, so a skipped pair cannot be in contact.
			_boxes.append(Rect2(segment.a, Vector2.ZERO).expand(segment.b).grow(1.0))

	## Searches until the budget in microseconds is used (negative: to the end).
	## Returns true when the search is complete.
	func run(budget_usec := -1) -> bool:
		var deadline := Time.get_ticks_usec() + budget_usec
		while _next < _segments.size():
			if not _search(_next):
				_next = _segments.size()
				break
			_next += 1
			if budget_usec >= 0 and Time.get_ticks_usec() >= deadline: break
		return _next >= _segments.size()

	## Contacts of one segment; false once a limit is spent.
	func _search(id: int) -> bool:
		var first: Dictionary = _segments[id]
		var road := _roads[id]
		var box := _boxes[id]
		for cell in Network.cells(first.a, first.b):
			for other_id: int in _buckets.get(cell, []):
				checks += 1
				if checks > MAX_CONTACT_CHECKS: return false
				if _roads[other_id] == road or not box.intersects(_boxes[other_id]): continue
				var pair_key := mini(id, other_id) * 100000 + maxi(id, other_id)
				if _seen_pairs.has(pair_key): continue
				_seen_pairs[pair_key] = true
				var second: Dictionary = _segments[other_id]
				var hit = _touch(first, second)
				if hit == null: continue
				if _count >= MAX_CONTACTS: return false
				var key := mini(road, _roads[other_id]) * 100000 + maxi(road, _roads[other_id])
				if not pairs.has(key): pairs[key] = []
				var pair_contacts: Array = pairs[key]
				if not pair_contacts.any(func(p): return p.distance_to(hit) < 1):
					pair_contacts.append(hit)
					_count += 1
		return true

	## Where two segments meet, or null. A pair is tested only once, so the ends of both
	## count; otherwise a 0.05 gap at a T junction is lost.
	static func _touch(first: Dictionary, second: Dictionary) -> Variant:
		var hit = Geometry2D.segment_intersects_segment(first.a, first.b, second.a, second.b)
		if hit != null: return hit
		for end in [first.a, first.b]:
			if Geometry2D.get_closest_point_to_segment(end, second.a, second.b).distance_to(end) < CONTACT_GAP: return end
		for end in [second.a, second.b]:
			if Geometry2D.get_closest_point_to_segment(end, first.a, first.b).distance_to(end) < CONTACT_GAP: return end
		return null


## The contacts as [road, offset, road, offset] links.
static func links(pairs: Dictionary, curves: Array) -> Array:
	var result: Array = []
	for key in pairs:
		var low := int(key / 100000)
		var high := int(key % 100000)
		for at in pairs[key]:
			result.append([low, curves[low].get_closest_offset(at), high, curves[high].get_closest_offset(at)])
	return result


## Spreads the height of every linked road point to both roads, through chains
## of junctions. `supports` (road -> [{"offset", "height", "ramp"}]) is filled
## in place; `height` and `ramp` take (road, offset) and read it back.
static func spread(road_links: Array, supports: Dictionary, height: Callable, ramp: Callable) -> void:
	for iteration in 16:
		var changed := false
		for link in road_links:
			var lift := maxf(height.call(link[0], link[1]), height.call(link[2], link[3]))
			if lift < 0.001: continue
			var slope := maxf(ramp.call(link[0], link[1]), ramp.call(link[2], link[3]))
			for pair in [[link[0], link[1]], [link[2], link[3]]]:
				if not supports.has(pair[0]): supports[pair[0]] = []
				var found := false
				for support in supports[pair[0]]:
					if absf(support.offset - pair[1]) > 0.1: continue
					if lift > support.height + 0.0001:
						support.height = lift
						changed = true
					if slope > float(support.ramp) + 0.01:
						support.ramp = slope
						changed = true
					found = true
					break
				if not found:
					supports[pair[0]].append({"offset": pair[1], "height": lift, "ramp": slope})
					changed = true
		if not changed: break


## The stretches of road that level crossings hold at ground level, as
## road -> [{"offset", "half"}]. `crossings` are the active crossing records
## (`transform` and `road_origin`), `curves` the road centre lines. An oblique
## crossing clears more of the road.
static func levels(crossings: Array, curves: Array) -> Dictionary:
	var result: Dictionary = {}
	for crossing in crossings:
		var position: Vector2 = crossing.transform * crossing.road_origin
		var rail: Vector2 = crossing.transform.x.normalized()
		for id in curves.size():
			var curve: Curve2D = curves[id]
			var offset := curve.get_closest_offset(position)
			var at := curve.sample_baked_with_rotation(offset)
			if at.origin.distance_to(position) > LEVEL_REACH: continue
			var angle := maxf(0.15, absf(at.x.normalized().cross(rail)))
			if not result.has(id): result[id] = []
			result[id].append({"offset": offset, "half": LEVEL_FOOTPRINT / angle})
	return result


## A junction raised by a stream road deck (on the deck or its ramp) eases down
## at the same gentle slope as that deck; any other raised junction keeps the
## original 70 units.
static func support_ramp(offset: float, spans: Array, supports: Array, length: float, closed: bool) -> float:
	for span in spans:
		if not bool(span.get("stream", false)): continue
		var delta: float = offset - float(span.center)
		if closed: delta = wrapf(delta, -length * 0.5, length * 0.5)
		var before := delta < 0.0
		if absf(delta) <= float(span.half) + BridgeProfile.side_ramp(span, before) or BridgeProfile.flat_end(span, before, length, closed):
			return BridgeProfile.STREAM_ROAD_RAMP
	for support in supports:
		if float(support.get("ramp", BridgeProfile.ROAD_RAMP)) > BridgeProfile.ROAD_RAMP \
				and BridgeProfile._arc_distance(offset, support.offset, length, closed) < float(support.ramp):
			return float(support.ramp)
	return BridgeProfile.ROAD_RAMP


## The road height at `offset` from its own decks `spans`, the raised junctions
## `supports` and its level crossings `levels` ([{"offset", "half"}]).
static func height(offset: float, spans: Array, supports: Array, levels: Array, length: float, closed: bool) -> float:
	var deck := BridgeProfile.span_height(spans, offset, length, closed)
	var lifted := 0.0
	var support_reach := BridgeProfile.ROAD_RAMP
	for support in supports:
		var ramp: float = support.get("ramp", BridgeProfile.ROAD_RAMP)
		support_reach = maxf(support_reach, ramp)
		lifted = maxf(lifted, support.height * (1 - smoothstep(0, ramp, BridgeProfile._arc_distance(offset, support.offset, length, closed))))
	for crossing in levels:
		# The deck keeps its full height to its edge. Outside the deck the road
		# eases down over the real free room; if the crossing footprint reaches
		# the deck edge, the last available sliver steps down at that edge. The
		# crossing itself always stays at the common zero level. A ramp that ends
		# before the crossing, or was shortened toward it, is not eased again.
		var deck_edge := INF
		var nearest := INF
		var covered := false
		for span in spans:
			var d_center := BridgeProfile._arc_distance(span.center, crossing.offset, length, closed)
			if d_center <= span.half:
				covered = true
				break
			var edge: float = d_center - span.half
			nearest = minf(nearest, edge)
			var delta := float(crossing.offset) - float(span.center)
			if closed: delta = wrapf(delta, -length * 0.5, length * 0.5)
			var before := delta < 0.0
			var side := "ramp_before" if before else "ramp_after"
			var clear: float = edge - float(crossing.half)
			if span.has(side) and clear > 0.0 and clear < float(span.ramp) + BridgeProfile.LEVEL_MARGIN: continue
			if clear >= BridgeProfile.side_ramp(span, before) + BridgeProfile.LEVEL_MARGIN and \
					not BridgeProfile.flat_end(span, before, length, closed): continue
			deck_edge = minf(deck_edge, edge)
		if covered: continue
		var d := BridgeProfile._arc_distance(offset, crossing.offset, length, closed)
		var support_radius := support_reach if not is_finite(nearest) else clampf(nearest - float(crossing.half), 0.0, support_reach)
		if support_radius > 0.0 and d < crossing.half + support_radius:
			lifted *= smoothstep(crossing.half, crossing.half + support_radius, d)
		elif support_radius <= 0.0 and d < nearest:
			lifted = 0.0
		if not is_finite(deck_edge): continue
		var room: float = deck_edge - float(crossing.half)
		if room <= 0.0:
			if d < deck_edge:
				deck = 0.0
			continue
		var radius := minf(BridgeProfile.ROAD_RAMP, room)
		if d >= crossing.half + radius: continue
		deck *= smoothstep(crossing.half, crossing.half + radius, d)
	return maxf(deck, lifted)
