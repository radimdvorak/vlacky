extends RefCounted
## Footpaths laid beside a new road (Action.SIDEWALK_AID). The input is the planned road pieces of `main.gd`
## `_road_plan()`, where parts already on a road are left out, so the preview and the release agree. A footpath
## stays off other roads, water, rails, buildings, stations, tunnels and entrances, does not duplicate a footpath
## already there or one of the same stroke, and joins footpaths into one network: at a dead end it runs on along its
## line to a footpath within reach, at a junction it turns a rounded corner to a footpath on the same side of it.
## Where the road crosses a stream on its bridge, the footpath is pushed out past the railing and crosses the stream on
## a footbridge that `walkway_crossings.gd` builds; a part that no footbridge can carry is left out, as before.

const Walkways := preload("res://scripts/walkways.gd")
const FeatureKinds := preload("res://scripts/feature_kinds.gd")
const Track := preload("res://scripts/track.gd")
const BuildingAids := preload("res://scripts/building_aids.gd")
const WalkwayCrossings := preload("res://scripts/walkway_crossings.gd")
const RoadArt := preload("res://scripts/road_art.gd")
const StreamArt := preload("res://scripts/stream_art.gd")
const RoadNetwork := preload("res://scripts/road_network.gd")

## Footpath centre from the road axis: half of the shoulder (30) plus half of the footpath (10).
const OFFSET := 40.0
## Footpath centre at a road bridge over a stream: the footbridge (half width 13) clears the bridge railing (35) by a margin.
const STREAM_OFFSET := 54.0
## Length over which the footpath eases out from OFFSET to STREAM_OFFSET before the bridge and back after it.
const STREAM_RAMP := 72.0
## Along the road the road bridge covers the water and its approaches: the same approach that road bridges use.
const STREAM_APPROACH := 18.0
## Spacing of the samples that check a footpath for water and for the footbridge deck under it.
const FOOTBRIDGE_SAMPLE := 4.0
## Spacing of the sampled road axis and of the footpath line.
const STEP := 16.0
## Lowest distance of a footpath centre from another road's axis: shoulder 30, footpath half width 10, margin 2.
const ROAD_REACH := 42.0
## Lowest distance of a joining span from another road's axis: the shoulder edge touches the footpath at OFFSET (40).
const CONNECT_ROAD_REACH := 39.0
## Water: the footpath half width plus the stream bank margin used by footpaths (4).
const WATER_MARGIN := 14.0
## Rail bed half width (19), footpath half width (10) and a margin of 6.
const TRACK_REACH := 35.0
## Buildings and stations: footpath half width (10) and a margin of 6.
const BUILDING_MARGIN := 16.0
## Entrances (doors, gates) stay free of a footpath, so an entrance footpath is never confused with one.
const ENTRANCE_CLEAR := 16.0
## Duplicates: the same margin that footpath drawing uses for a footpath already there.
const DUPLICATE_MARGIN := 4.0
## Points of the same footpath closer in arc length than this are neighbours; a closer approach of two far apart points is a fold.
const NEIGHBOUR_ARC := 48.0
## Step of the check along a joining span.
const CONNECT_STEP := 8.0
## A footpath end where another road (or water, a building) stops it may join a footpath this far away, round a corner.
const JOIN_REACH := ROAD_REACH + 28.0
## A dead end (the road itself ends there) may extend its footpath this many CONNECT_STEP before it joins within LINK.
const EXTEND_STEPS := 2
## A dead end joins only a footpath ahead of it, within 60 degrees of its line.
const DEAD_END_FORWARD := 0.5
## Joins meet the target footpath at least this steeply (sine of about 15 degrees); a shallower meeting stays apart.
const MIN_JOIN_SINE := 0.26
## A joining span runs this far past the target footpath point, so the walking graph cuts the target there.
const OVERSHOOT := 3.0
## Within this distance of the target point the tip of a span lies in the target's own ribbon, so it is not checked.
const TIP_REACH := 4.0
## Within this distance of the target point another footpath is not a duplicate of the span joining it.
const TARGET_CLEAR := 16.0
## A point this close to a footpath vertex is that vertex.
const VERTEX_REACH := 0.5
## Tolerance for a road end that lies on the axis of the stroke it meets (the chord of a resampled axis, rounding).
const TOUCH_REACH := 2.0
const MAX_TARGETS := 4
const BUILDING_KINDS := FeatureKinds.ROAD_BUILDINGS
const ENTRANCE_KINDS := ["garden", "playground", "observatory"]
## Largest distance of a feature's footprint from its origin, roughly.
const FEATURE_REACH := 260.0
## Side of a bucket for the buildings, stations and entrances (see Context.buckets).
const BUCKET := 128.0
## Result of a footpath point: kept, dropped where the axis folds or turns back, or stopped by another obstacle.
const KEEP := 1
const DROPPED := 0
const BLOCKED := 2
## Outcome of laying one run: laid, refused for another reason, or refused because its water part has no footbridge.
const LAID := 1
const REFUSED := 0
const WATER := 2


## Footpaths to add beside `pieces` (each a Dictionary with `points`). `mode` 1 lays one on the right of the stroke,
## 2 on both sides; 0 lays none. Each returned footpath respects the limits of the footpath network already present.
static func plan(world, pieces: Array, mode: int) -> Array:
	if mode <= 0 or pieces.is_empty(): return []
	var sides: Array = [1.0] if mode == 1 else [1.0, -1.0]
	var context := Context.new(world, pieces)
	for index in pieces.size():
		var axis: PackedVector2Array = context.axes[index]
		if axis.size() < 2: continue
		var arc := _arc_lengths(axis)
		var grid := _axis_grid(axis)
		var lift := _stream_lift(world, axis, arc)
		# A ridden stretch that runs round the whole of a loop meets its own start: that seam is no fold.
		var seam: float = context.ride_loop[index] if context.ride_loop[index] > 0.0 and arc[-1] >= context.ride_loop[index] - 2.0 * STEP else 0.0
		for side in sides:
			var offset := _offset_line(axis, side, lift)
			var keep := _keep_flags(context, index, axis, arc, grid, offset, lift, seam)
			var i := 0
			while i < keep.size():
				if keep[i] != KEEP:
					i += 1
					continue
				var first := i
				while i < keep.size() and keep[i] == KEEP: i += 1
				# A run stopped by an obstacle is a junction, where a corner may turn to a footpath beside the obstacle's road.
				# A run that ends at the axis, or where the footpath folds, is a dead end.
				var from_junction: bool = (first > 0 and keep[first - 1] == BLOCKED) or (first == 0 and context.junction_start[index])
				var to_junction: bool = (i < keep.size() and keep[i] == BLOCKED) or (i == keep.size() and context.junction_end[index])
				context.take(index, offset.slice(first, i), from_junction, to_junction)
	return context.paths


## The footpath line at `side` (+1 right of the stroke, -1 left) of the sampled axis: OFFSET from the axis, pushed out to
## STREAM_OFFSET where `lift` is 1 (see `_stream_lift`).
static func _offset_line(axis: PackedVector2Array, side: float, lift: PackedFloat32Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var last := axis.size() - 1
	for i in axis.size():
		var direction: Vector2 = axis[mini(i + 1, last)] - axis[maxi(i - 1, 0)]
		if direction.length_squared() < 0.000001: direction = Vector2.RIGHT
		direction = direction.normalized()
		# Right of the direction of travel; in Godot's y-down space that is (-y, x).
		out.append(axis[i] + Vector2(-direction.y, direction.x) * side * lerpf(OFFSET, STREAM_OFFSET, lift[i]))
	return out


## How far the footpath is pushed out at each point of the axis, from 0 (the usual OFFSET) to 1 (STREAM_OFFSET): 1 over
## the road bridge across a stream, which `water_intervals` finds the same way the road bridges are made, and eased in and out
## over STREAM_RAMP. Only the water of streams is lifted over: lakes keep blocking the footpath where they are.
static func _stream_lift(world, axis: PackedVector2Array, arc: PackedFloat32Array) -> PackedFloat32Array:
	var lift := PackedFloat32Array()
	lift.resize(axis.size())
	var streams = world._streams
	if streams == null or axis.size() < 2: return lift
	streams.ensure_index()
	if not streams.has_streams(): return lift
	var curve := Curve2D.new()
	for point in axis: curve.add_point(point)
	for interval in streams.water_intervals(curve, Transform2D.IDENTITY, false, RoadArt.WIDTH * 0.5, STREAM_APPROACH):
		for i in axis.size():
			var factor := smoothstep(interval.x - STREAM_RAMP, interval.x, arc[i]) * (1.0 - smoothstep(interval.y, interval.y + STREAM_RAMP, arc[i]))
			lift[i] = maxf(lift[i], factor)
	return lift


static func _arc_lengths(axis: PackedVector2Array) -> PackedFloat32Array:
	var arc := PackedFloat32Array()
	arc.resize(axis.size())
	for i in range(1, axis.size()):
		arc[i] = arc[i - 1] + axis[i - 1].distance_to(axis[i])
	return arc


static func _axis_grid(axis: PackedVector2Array) -> Dictionary:
	var grid: Dictionary = {}
	for j in axis.size():
		var key := Vector2i((axis[j] / ROAD_REACH).floor())
		if not grid.has(key): grid[key] = []
		grid[key].append(j)
	return grid


## KEEP where a footpath point may stay, DROPPED where it folds (a point close to a far away part of its own road,
## which happens on the inside of a tight bend, or a point turning back against the road) and BLOCKED where an
## obstacle stops it.
static func _keep_flags(context: Context, index: int, axis: PackedVector2Array, arc: PackedFloat32Array, grid: Dictionary, offset: PackedVector2Array, lift: PackedFloat32Array, seam: float) -> PackedByteArray:
	var keep := PackedByteArray()
	keep.resize(offset.size())
	for i in offset.size():
		var code := KEEP
		if _folds(offset[i], arc[i], axis, arc, grid, seam) or (i > 0 and (offset[i] - offset[i - 1]).dot(axis[i] - axis[i - 1]) < 0.0):
			code = DROPPED
		# Where the footpath is pushed out over a stream, the water is no reason to stop it: its footbridge is checked when laid.
		# A ridden stretch passes its own road's arc on, so the road it rides does not stop its footpath beside it.
		elif context.blocked(offset[i], index, true, ROAD_REACH, lift[i] > 0.0, context.road_arc(index, arc[i])):
			code = BLOCKED
		keep[i] = code
	return keep


static func _folds(point: Vector2, own_arc: float, axis: PackedVector2Array, arc: PackedFloat32Array, grid: Dictionary, seam := 0.0) -> bool:
	var center := Vector2i((point / ROAD_REACH).floor())
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			for j in grid.get(center + Vector2i(dx, dy), []):
				if Context.gap(arc[j], own_arc, seam) <= NEIGHBOUR_ARC: continue
				if axis[j].distance_to(point) < ROAD_REACH: return true
	return false


## State shared by one plan: obstacles collected once, the footpaths of the network and those accepted so far, and the
## running network totals.
class Context extends RefCounted:
	var world
	var paths: Array = []
	var axes: Array = []
	## Per piece: the committed road it rides (-1 for a new piece), the road arc of its first point, its direction along the
	## road (+1 or -1) and the length of the loop it runs on (0 for an open road). See `road_arc`.
	var roads_of: Array = []
	var ride_start: Array = []
	var ride_dir: Array = []
	var ride_loop: Array = []
	## Whether the piece's start or end lies on a junction where the stroke leaves or joins another road.
	var junction_start: Array = []
	var junction_end: Array = []
	var boxes: Array = []
	var tracks: Array = []
	## Buildings, stations and entrances in square buckets, so a point asks only the few entries next to it.
	var buckets: Dictionary = {}
	var tunnels: Array = []
	## Segments of the footpaths already in the world, and of the footpaths accepted by this plan.
	var existing := SegmentIndex.new()
	var accepted := SegmentIndex.new()
	var count := 0
	var points := 0
	var length := 0.0
	## Footbridges already on the map and those this plan adds, against the budget the footbridge builder keeps.
	var bridge_count := 0
	var bridge_length := 0.0
	var bridge_planks := 0
	var bridge_posts := 0


	func _init(world_node, pieces: Array) -> void:
		world = world_node
		var area := Rect2()
		var first := true
		for piece in pieces:
			var axis: PackedVector2Array = Track._resample(piece.points, STEP)
			axes.append(axis)
			var road := int(piece.get("road", -1))
			roads_of.append(road)
			ride_start.append(float(piece.get("start_offset", 0.0)))
			ride_dir.append(-1.0 if piece.get("reverse", false) else 1.0)
			ride_loop.append(world._roads.loop_length(road) if road >= 0 else 0.0)
			junction_start.append(bool(piece.get("junction_start", false)))
			junction_end.append(bool(piece.get("junction_end", false)))
			var box := Rect2()
			for i in axis.size():
				if first:
					area = Rect2(axis[i], Vector2.ZERO)
					first = false
				else:
					area = area.expand(axis[i])
				box = Rect2(axis[i], Vector2.ZERO) if i == 0 else box.expand(axis[i])
			boxes.append(box.grow(ROAD_REACH))
		# Footpaths lie up to OFFSET from the axis, so obstacles are looked for in the band around the whole stroke.
		var near_area := area.grow(FEATURE_REACH)
		var track_area := area.grow(OFFSET + TRACK_REACH)
		var join_area := area.grow(JOIN_REACH + OFFSET)
		for track in world._tracks:
			if track.curve == null: continue
			# A rail far from the stroke is skipped by its baked bounds, before its points are transformed.
			if track.global_transform == Transform2D.IDENTITY and track._has_baked_bounds and not track._baked_bounds.grow(OFFSET + TRACK_REACH).intersects(area): continue
			var xform: Transform2D = track.get_global_transform() if track.is_inside_tree() else track.transform
			var baked: PackedVector2Array = track.curve.get_baked_points()
			if baked.size() < 2: continue
			var global := PackedVector2Array()
			var bounds := Rect2(xform * baked[0], Vector2.ZERO)
			for point in baked:
				var at: Vector2 = xform * point
				global.append(at)
				bounds = bounds.expand(at)
			if bounds.intersects(track_area):
				tracks.append({"points": global, "box": bounds.grow(TRACK_REACH)})
		for feature in world._features:
			if not feature.is_visible_in_tree(): continue
			if feature.kind == "tunnel":
				if near_area.has_point(feature.global_position): tunnels.append(feature)
				continue
			var rect := Rect2()
			if feature.is_house() or feature.kind in ENTRANCE_KINDS:
				rect = feature.placement_footprint()
				_add_entrance(BuildingAids.entrance_start(feature))
			elif feature.kind == "snowman":
				rect = feature.placement_footprint()
			elif feature.kind in BUILDING_KINDS:
				rect = feature.BOUNDS
			else:
				continue
			if not near_area.has_point(feature.global_position): continue
			var feature_xform: Transform2D = feature.get_global_transform() if feature.is_inside_tree() else feature.transform
			_add_block(feature_xform, rect.grow(BUILDING_MARGIN))
		for station in world._all_stations():
			if not near_area.has_point(station.global_position): continue
			var station_xform: Transform2D = station.get_global_transform() if station.is_inside_tree() else station.transform
			_add_block(station_xform, station.bounds_rect().grow(BUILDING_MARGIN))
		for bridge in world._walkways.pedestrian_crossings.get("bridges", []):
			bridge_count += 1
			bridge_length += bridge.high - bridge.low
			bridge_planks += WalkwayCrossings.bridge_planks(bridge)
			bridge_posts += WalkwayCrossings.bridge_posts(bridge)
		count = world._walkways.paths.size()
		for path in world._walkways.paths:
			points += path.size()
			length += Walkways.length(path)
			for i in range(path.size() - 1):
				var a: Vector2 = path[i]
				var b: Vector2 = path[i + 1]
				if Rect2(a, Vector2.ZERO).expand(b).intersects(join_area): existing.add_segment(a, b)


	func _add_block(xform: Transform2D, rect: Rect2) -> void:
		var corners := [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
		var box := Rect2(xform * corners[0], Vector2.ZERO)
		for corner in corners: box = box.expand(xform * corner)
		_add_entry(box, {"inverse": xform.affine_inverse(), "rect": rect})


	func _add_entrance(point: Vector2) -> void:
		_add_entry(Rect2(point, Vector2.ZERO).grow(ENTRANCE_CLEAR), {"point": point})


	func _add_entry(box: Rect2, entry: Dictionary) -> void:
		var low := Vector2i((box.position / BUCKET).floor())
		var high := Vector2i((box.end / BUCKET).floor())
		for y in range(low.y, high.y + 1):
			for x in range(low.x, high.x + 1):
				var key := Vector2i(x, y)
				if not buckets.has(key): buckets[key] = []
				buckets[key].append(entry)


	static func near_polyline(point: Vector2, points: PackedVector2Array, reach: float) -> bool:
		for i in points.size() - 1:
			if Geometry2D.get_closest_point_to_segment(point, points[i], points[i + 1]).distance_squared_to(point) <= reach * reach: return true
		return false


	## Whether a footpath point may stay: no road but the own stroke's `skip` piece lies within `road_reach`, and no water,
	## rail, building, station, tunnel or entrance lies near it; with `duplicates` no footpath already there or of this
	## stroke either. A `lifted` point may lie beside a stream, which its footbridge carries (see `take`).
	func blocked(point: Vector2, skip: int, duplicates: bool, road_reach := ROAD_REACH, lifted := false, own_arc := NAN) -> bool:
		# The committed roads, indices below `paths.size()`, are the other roads; the preview pieces of this stroke come after them.
		# A ridden stretch is a committed road itself, so its own road is judged along it (`_near_committed`).
		var roads = world._roads
		var own: int = roads_of[skip] if skip >= 0 else -1
		# `_along_axis` already gives the road arc, so it is not converted again.
		if own >= 0 and is_nan(own_arc): own_arc = _along_axis(point, skip)
		if _near_committed(point, road_reach, skip, own, own_arc): return true
		if not roads.crossing_snap(point, road_reach).is_empty(): return true
		for index in axes.size():
			if index != skip and roads_of[index] < 0 and boxes[index].has_point(point) and _near_axis(point, axes[index], road_reach, skip): return true
		# Same as near_water(point, WATER_MARGIN) for a point off the lifted zone: lakes and stream banks both block.
		if world._streams.near_lake(point, WATER_MARGIN): return true
		if not lifted and world._streams.near_stream_bank(point, StreamArt.BANK_WIDTH * 0.5 + WATER_MARGIN): return true
		for track in tracks:
			if track.box.has_point(point) and near_polyline(point, track.points, TRACK_REACH): return true
		for entry in buckets.get(Vector2i((point / BUCKET).floor()), []):
			if entry.has("point"):
				if entry.point.distance_to(point) < ENTRANCE_CLEAR: return true
			elif entry.rect.has_point(entry.inverse * point):
				return true
		for tunnel in tunnels:
			if tunnel.covers(point): return true
		if duplicates:
			if world._walkways.near_walkway(point, DUPLICATE_MARGIN): return true
			if accepted.near(point, Walkways.WIDTH * 0.5 + DUPLICATE_MARGIN): return true
		return false


	## Whether a committed road segment within `reach` of `point` blocks it. The own road of a ridden stretch (`own` >= 0) blocks
	## only beyond NEIGHBOUR_ARC along the road from `own_arc`, so the stretch keeps its footpath beside the stretch it rides;
	## the rest of that road, and every other road, still blocks, unless `_leaves_free` lets it pass.
	func _near_committed(point: Vector2, reach: float, skip: int, own: int, own_arc: float) -> bool:
		var roads = world._roads
		var count: int = roads.paths.size()
		var own_axis: PackedVector2Array = axes[skip] if skip >= 0 else PackedVector2Array()
		for id in roads.network.buckets.get(Vector2i((point / RoadNetwork.CELL).floor()), []):
			var segment: Dictionary = roads.network.segments[id]
			if segment.road >= count: continue
			var closest := Geometry2D.get_closest_point_to_segment(point, segment.a, segment.b)
			if closest.distance_to(point) > reach: continue
			if own >= 0 and segment.road == own:
				var along: float = segment.start + segment.a.distance_to(closest)
				if gap(along, own_arc, roads.loop_length(own)) > NEIGHBOUR_ARC: return true
				continue
			if _leaves_free(point, closest, segment.a, segment.b, own_axis): continue
			return true
		return false


	## Whether a segment of another footpath's road axis `points` blocks `point` (as `near_polyline`), bar the ends `_leaves_free` lets pass.
	func _near_axis(point: Vector2, points: PackedVector2Array, reach: float, skip: int) -> bool:
		var own_axis: PackedVector2Array = axes[skip] if skip >= 0 else PackedVector2Array()
		for i in points.size() - 1:
			var closest := Geometry2D.get_closest_point_to_segment(point, points[i], points[i + 1])
			if closest.distance_to(point) > reach: continue
			if _leaves_free(point, closest, points[i], points[i + 1], own_axis): continue
			return true
		return false


	## Whether the road segment a-b, which reaches `closest` on the own axis and runs away from `point` from there, leaves the
	## footpath at `point` free: a road that only ends on the far side of the own axis, as at a T junction, is no obstacle to the
	## free side. A road crossing the axis, or reaching the footpath's own side of it, still blocks, so the branch's corner joins.
	static func _leaves_free(point: Vector2, closest: Vector2, a: Vector2, b: Vector2, own_axis: PackedVector2Array) -> bool:
		if own_axis.size() < 2 or point.distance_to(closest) < OFFSET - TOUCH_REACH: return false
		var far := Vector2.ZERO
		if closest.distance_to(a) <= VERTEX_REACH: far = b
		elif closest.distance_to(b) <= VERTEX_REACH: far = a
		else: return false
		if _polyline_distance(closest, own_axis) > TOUCH_REACH: return false
		return (far - closest).normalized().dot((point - closest).normalized()) <= 0.1


	static func _polyline_distance(point: Vector2, points: PackedVector2Array) -> float:
		var best := INF
		for i in points.size() - 1:
			best = minf(best, Geometry2D.get_closest_point_to_segment(point, points[i], points[i + 1]).distance_to(point))
		return best


	## The distance between two arc lengths along a road, the shorter way round when the road is a loop of length `loop`.
	static func gap(a: float, b: float, loop: float) -> float:
		var distance := absf(a - b)
		return minf(distance, loop - distance) if loop > 0.0 else distance


	## The arc length along the committed road of the point at arc `along` of the axis of piece `index`, or NAN for a new piece.
	func road_arc(index: int, along: float) -> float:
		if roads_of[index] < 0: return NAN
		var loop: float = ride_loop[index]
		var at: float = ride_start[index] + ride_dir[index] * along
		return fposmod(at, loop) if loop > 0.0 else at


	## The road arc of the axis point of piece `skip` nearest to `point`: where a join span leaves a ridden stretch, no sample arc is known.
	func _along_axis(point: Vector2, skip: int) -> float:
		var axis: PackedVector2Array = axes[skip]
		var best := INF
		var along := 0.0
		var walked := 0.0
		for i in axis.size() - 1:
			var closest := Geometry2D.get_closest_point_to_segment(point, axis[i], axis[i + 1])
			if closest.distance_to(point) < best:
				best = closest.distance_to(point)
				along = walked + axis[i].distance_to(closest)
			walked += axis[i].distance_to(axis[i + 1])
		return road_arc(skip, along)


	## Whether a footpath lies within the duplicate margin of `point`, the walkways and this plan's footpaths alike.
	func walk_near(point: Vector2) -> bool:
		return world._walkways.near_walkway(point, DUPLICATE_MARGIN) or accepted.near(point, Walkways.WIDTH * 0.5 + DUPLICATE_MARGIN)


	## Whether the segment from `a` to `b` crosses the axis of a piece other than `skip`.
	func _crosses_axes(a: Vector2, b: Vector2, skip: int) -> bool:
		var box := Rect2(a, Vector2.ZERO).expand(b)
		for index in axes.size():
			if index == skip or not boxes[index].intersects(box): continue
			var axis: PackedVector2Array = axes[index]
			for i in axis.size() - 1:
				if Geometry2D.segment_intersects_segment(a, b, axis[i], axis[i + 1]) != null: return true
		return false


	## Whether the segment from `a` to `b` crosses a committed road, found through the road network's segment buckets.
	func _crosses_committed(a: Vector2, b: Vector2) -> bool:
		var roads = world._roads
		for id in roads.network.candidates(a, b):
			var segment: Dictionary = roads.network.segments[id]
			if segment.road >= roads.paths.size(): continue
			if Geometry2D.segment_intersects_segment(a, b, segment.a, segment.b) != null: return true
		return false


	## Whether every span of `chain` (after its first point, which is already known to be clear) stays clear: sampled every
	## CONNECT_STEP, no road axis is crossed, and no other footpath lies near it except at the target's own ribbon.
	func _clear_chain(chain: PackedVector2Array, skip: int, target: Vector2) -> bool:
		for i in range(1, chain.size()):
			var a := chain[i - 1]
			var b := chain[i]
			if _crosses_axes(a, b, skip) or _crosses_committed(a, b): return false
			var steps := maxi(1, ceili(a.distance_to(b) / CONNECT_STEP))
			for step in range(1, steps + 1):
				var at := a.lerp(b, float(step) / steps)
				if at.distance_to(target) <= TIP_REACH: continue
				if blocked(at, skip, false, CONNECT_ROAD_REACH): return false
				if at.distance_to(target) > TARGET_CLEAR and walk_near(at): return false
		return true


	## Points that carry a footpath end onward from `point` (running in direction `outward`) to a footpath it joins, or
	## nothing when no safe join exists. A junction (another road, water or a building stopped the footpath) may turn a
	## corner to a footpath within JOIN_REACH; a dead end runs on along its line by up to EXTEND_STEPS and joins within LINK.
	func join(point: Vector2, outward: Vector2, junction: bool, skip: int) -> PackedVector2Array:
		var reach := JOIN_REACH if junction else Walkways.LINK
		var forward := 0.0 if junction else DEAD_END_FORWARD
		var extensions := 0 if junction else EXTEND_STEPS
		for steps in range(extensions + 1):
			var chain := PackedVector2Array([point])
			for step in range(1, steps + 1): chain.append(point + outward * CONNECT_STEP * step)
			var from := chain[chain.size() - 1]
			for hit in _targets(from, reach):
				for tail in _attach(from, outward, hit, forward):
					var full: PackedVector2Array = chain + tail["points"]
					if _clear_chain(full, skip, tail["target"]): return full.slice(1)
		return PackedVector2Array()


	## Points where a footpath near `point` may be joined, the nearest first, from the footpaths of the network and of this plan.
	func _targets(point: Vector2, reach: float) -> Array:
		var hits: Array = existing.within(point, reach)
		hits.append_array(accepted.within(point, reach))
		hits.sort_custom(func(x, y): return x.distance < y.distance)
		return hits.slice(0, MAX_TARGETS)


	## The ways a join from `from` (running along `outward`) can finish at the footpath `hit`, each {"points", "target"}:
	## a span to a footpath vertex; a rounded corner through the tangent intersection; or a straight span overshooting
	## the footpath so the walking graph cuts it there.
	func _attach(from: Vector2, outward: Vector2, hit: Dictionary, forward: float) -> Array:
		var tails: Array = []
		var target: Vector2 = hit.point
		var a: Vector2 = hit.a
		var b: Vector2 = hit.b
		var vertex := false
		if target.distance_to(a) <= VERTEX_REACH:
			target = a
			vertex = true
		elif target.distance_to(b) <= VERTEX_REACH:
			target = b
			vertex = true
		var away := target - from
		var distance := away.length()
		if distance < VERTEX_REACH and not vertex: return tails
		var toward := away / distance if distance >= VERTEX_REACH else outward
		if outward.dot(toward) < forward: return tails
		var u := (b - a).normalized()
		if vertex:
			tails.append({"points": PackedVector2Array([target]), "target": target})
			# A straight span blocked by a road still turns the corner: out along `outward`, then into the footpath's end.
			var end_corner := _corner(from, outward, target, u)
			if end_corner.is_finite() and from.distance_to(end_corner) >= VERTEX_REACH and end_corner.distance_to(target) >= VERTEX_REACH and from.distance_to(end_corner) <= JOIN_REACH * 1.5:
				tails.append({"points": PackedVector2Array([end_corner, target]), "target": target})
			return tails
		var corner := _corner(from, outward, target, u)
		if corner.is_finite() and from.distance_to(corner) <= JOIN_REACH * 1.5:
			# The tangent intersection lies on the other footpath: the join meets it there, straight on, at its angle.
			if existing.near(corner, 1.0) or accepted.near(corner, 1.0):
				tails.append({"points": PackedVector2Array([corner + outward * OVERSHOOT]), "target": corner})
				return tails
			var curve := PackedVector2Array()
			for step in [1, 2, 3]:
				var t: float = float(step) * 0.25
				curve.append(from * (1.0 - t) * (1.0 - t) + corner * 2.0 * t * (1.0 - t) + target * t * t)
			var approach := target - curve[2]
			if approach.length() >= VERTEX_REACH:
				curve.append(target + approach.normalized() * OVERSHOOT)
				tails.append({"points": curve, "target": target})
		if absf(toward.cross(u)) >= MIN_JOIN_SINE:
			tails.append({"points": PackedVector2Array([target + toward * OVERSHOOT]), "target": target})
		return tails


	## Where the line from `from` along `outward` meets the footpath line through `target` with direction `u`, or INF
	## when the two are nearly parallel or the meeting lies behind `from`.
	static func _corner(from: Vector2, outward: Vector2, target: Vector2, u: Vector2) -> Vector2:
		var denominator := outward.cross(u)
		if absf(denominator) < MIN_JOIN_SINE: return Vector2.INF
		var s := (target - from).cross(u) / denominator
		if s < VERTEX_REACH: return Vector2.INF
		return from + outward * s


	## The join at one end of `run`, the start when `at_start`, running away from the run.
	func _join_end(run: PackedVector2Array, at_start: bool, junction: bool, skip: int) -> PackedVector2Array:
		var at: Vector2 = run[0] if at_start else run[run.size() - 1]
		var inner: Vector2 = run[1] if at_start else run[run.size() - 2]
		var outward := at - inner
		if outward.length_squared() < 0.000001: return PackedVector2Array()
		return join(at, outward.normalized(), junction, skip)


	static func _assemble(head: PackedVector2Array, run: PackedVector2Array, tail: PackedVector2Array) -> PackedVector2Array:
		var path := PackedVector2Array()
		for i in range(head.size() - 1, -1, -1): path.append(head[i])
		path.append_array(run)
		path.append_array(tail)
		return path


	func _fits(path: PackedVector2Array) -> bool:
		return path.size() <= Walkways.MAX_POINTS and count + 1 <= Walkways.MAX_PATHS and points + path.size() <= Walkways.MAX_TOTAL_POINTS and length + Walkways.length(path) <= Walkways.MAX_TOTAL_LENGTH


	## Keeps one run of footpath points if it is long enough, joins its ends and fits the network limits. When the joins
	## would exceed a limit, the run is kept on its own. A run whose water part no footbridge carries is laid on the dry
	## parts only, each stopped at the water.
	func take(skip: int, run: PackedVector2Array, start_junction: bool, end_junction: bool) -> void:
		if _lay(skip, run, start_junction, end_junction) != WATER: return
		var wet := _wet_points(run)
		var start := 0
		for i in range(run.size() + 1):
			if i < run.size() and wet[i] == 0: continue
			# A part cut off by water ends at an obstacle, which makes a junction for its join.
			if i - start >= 2:
				var from_junction := start_junction if start == 0 else true
				var to_junction := end_junction if i == run.size() else true
				_lay(skip, run.slice(start, i), from_junction, to_junction)
			start = i + 1


	## Lays one run as one footpath and says why it could not: REFUSED, or WATER when a stream or pond part has no footbridge.
	func _lay(skip: int, run: PackedVector2Array, start_junction: bool, end_junction: bool) -> int:
		if run.size() < 2 or Walkways.length(run) < Walkways.MIN_LENGTH: return REFUSED
		if world._walkways.crosses_lake(run) or world._deck_crosses_pond(run, "walk"): return WATER
		var head := _join_end(run, true, start_junction, skip)
		var tail := _join_end(run, false, end_junction, skip)
		var water := false
		var candidates: Array = [_assemble(head, run, tail)]
		if not head.is_empty() or not tail.is_empty(): candidates.append(run)
		for path in candidates:
			if not _fits(path): continue
			# The yard footprints already stop the sampled points; this keeps a
			# generated span from ever crossing a garden or playground fence
			# outside its gate, where the walk graph would sever it.
			if world._walks != null and world._walks.path_crosses_any_yard_fence(path): continue
			var bridges: Array = []
			if _touches_stream(path):
				var cover = _footbridge_cover(path)
				if cover == null:
					water = true
					continue
				bridges = cover
			paths.append(path)
			accepted.add_path(path)
			count += 1
			points += path.size()
			length += Walkways.length(path)
			for bridge in bridges:
				bridge_count += 1
				bridge_length += bridge.high - bridge.low
				bridge_planks += WalkwayCrossings.bridge_planks(bridge)
				bridge_posts += WalkwayCrossings.bridge_posts(bridge)
			return LAID
		return WATER if water else REFUSED


	## Which points of `run` lie in water or at a lake or pond crossing: a segment that is wet marks both its ends, so the
	## dry parts are laid without them.
	func _wet_points(run: PackedVector2Array) -> PackedByteArray:
		var wet := PackedByteArray()
		wet.resize(run.size())
		for i in range(run.size() - 1):
			var pair := PackedVector2Array([run[i], run[i + 1]])
			if _touches_stream(pair) or world._walkways.crosses_lake(pair) or world._deck_crosses_pond(pair, "walk"):
				wet[i] = 1
				wet[i + 1] = 1
		return wet


	## Whether a footpath passes through the water of a stream, sampled along its length.
	func _touches_stream(path: PackedVector2Array) -> bool:
		for i in range(path.size() - 1):
			var a := path[i]
			var b := path[i + 1]
			var steps := maxi(1, ceili(a.distance_to(b) / FOOTBRIDGE_SAMPLE))
			for step in steps:
				if world._streams.near_stream(a.lerp(b, float(step) / steps), 0.0): return true
		return world._streams.near_stream(path[path.size() - 1], 0.0)


	## The footbridges that carry the water part of `path`, or null when they do not: every sampled point in the water lies
	## on a deck, and the footbridge budget (count, length, planks, posts) still has room. The footbridge builder itself
	## refuses a crossing longer than its limit, so a stretch it cannot bridge is found here and left dry.
	func _footbridge_cover(path: PackedVector2Array):
		var bridges: Array = WalkwayCrossings._footbridges(world, [path], Walkways.WIDTH)
		var extra_length := 0.0
		var extra_planks := 0
		var extra_posts := 0
		for bridge in bridges:
			extra_length += bridge.high - bridge.low
			extra_planks += WalkwayCrossings.bridge_planks(bridge)
			extra_posts += WalkwayCrossings.bridge_posts(bridge)
		if bridge_count + bridges.size() > WalkwayCrossings.MAX_FOOTBRIDGES: return null
		if bridge_length + extra_length > WalkwayCrossings.MAX_FOOTBRIDGE_TOTAL_LENGTH: return null
		if bridge_planks + extra_planks > WalkwayCrossings.MAX_DRAW_PLANKS: return null
		if bridge_posts + extra_posts > WalkwayCrossings.MAX_DRAW_POSTS: return null
		for i in range(path.size() - 1):
			var a := path[i]
			var b := path[i + 1]
			var steps := maxi(1, ceili(a.distance_to(b) / FOOTBRIDGE_SAMPLE))
			for step in steps:
				var at := a.lerp(b, float(step) / steps)
				if world._streams.near_stream(at, 0.0) and WalkwayCrossings.footbridge_height(bridges, at) < 0.0: return null
		if world._streams.near_stream(path[path.size() - 1], 0.0) and WalkwayCrossings.footbridge_height(bridges, path[path.size() - 1]) < 0.0: return null
		return bridges


## Short segments of footpaths in a grid of cells: "which footpaths lie within reach of a point". Long segments are filed
## under pieces of PIECE length, so a lookup finds them by the middle of a piece.
class SegmentIndex extends RefCounted:
	const CELL := 64.0
	const PIECE := 32.0
	var _segments: Array = []
	var _cells: Dictionary = {}


	func add_path(points: PackedVector2Array) -> void:
		for i in points.size() - 1: add_segment(points[i], points[i + 1])


	func add_segment(a: Vector2, b: Vector2) -> void:
		var id := _segments.size()
		_segments.append([a, b])
		var pieces := maxi(1, ceili(a.distance_to(b) / PIECE))
		var filed: Dictionary = {}
		for i in pieces:
			var key := Vector2i((a.lerp(b, (i + 0.5) / pieces) / CELL).floor())
			if filed.has(key): continue
			filed[key] = true
			if not _cells.has(key): _cells[key] = []
			_cells[key].append(id)


	## Ids of the segments that may lie within `reach` of `point`.
	func _candidates(point: Vector2, reach: float) -> Array:
		var ids: Array = []
		var seen: Dictionary = {}
		var spread := Vector2.ONE * (reach + PIECE * 0.5)
		var low := Vector2i(((point - spread) / CELL).floor())
		var high := Vector2i(((point + spread) / CELL).floor())
		for y in range(low.y, high.y + 1):
			for x in range(low.x, high.x + 1):
				for id in _cells.get(Vector2i(x, y), []):
					if seen.has(id): continue
					seen[id] = true
					ids.append(id)
		return ids


	func near(point: Vector2, reach: float) -> bool:
		for id in _candidates(point, reach):
			var closest := Geometry2D.get_closest_point_to_segment(point, _segments[id][0], _segments[id][1])
			if closest.distance_to(point) <= reach: return true
		return false


	## The segments within `reach` of `point`, nearest first, as {"point", "a", "b", "distance"}.
	func within(point: Vector2, reach: float) -> Array:
		var hits: Array = []
		for id in _candidates(point, reach):
			var a: Vector2 = _segments[id][0]
			var b: Vector2 = _segments[id][1]
			var closest := Geometry2D.get_closest_point_to_segment(point, a, b)
			var distance := closest.distance_to(point)
			if distance <= reach: hits.append({"point": closest, "a": a, "b": b, "distance": distance})
		hits.sort_custom(func(x, y): return x.distance < y.distance)
		return hits
