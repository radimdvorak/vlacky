extends RefCounted
## Footpaths laid beside a new road (Action.SIDEWALK_AID). The input is the planned road pieces of `main.gd`
## `_road_plan()`, where parts already on a road are left out, so the preview and the release agree. A footpath
## stays off other roads, water, rails, buildings, stations, tunnels and entrances, does not duplicate a footpath
## already there or one of the same stroke, and joins a footpath within reach at its ends.

const Walkways := preload("res://scripts/walkways.gd")
const Track := preload("res://scripts/track.gd")
const BuildingAids := preload("res://scripts/building_aids.gd")

## Footpath centre from the road axis: half of the shoulder (30) plus half of the footpath (10).
const OFFSET := 40.0
## Spacing of the sampled road axis and of the footpath line.
const STEP := 16.0
## Lowest distance of a footpath centre from another road's axis: shoulder 30, footpath half width 10, margin 2.
const ROAD_REACH := 42.0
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
const BUILDING_KINDS := ["parking", "fuel", "depot", "bus_stop", "bus_terminal"]
const ENTRANCE_KINDS := ["garden", "playground"]
## Largest distance of a feature's footprint from its origin, roughly.
const FEATURE_REACH := 260.0
## Side of a bucket for the buildings, stations and entrances (see Context.buckets).
const BUCKET := 128.0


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
		for side in sides:
			var offset := _offset_line(axis, side)
			var keep := _keep_flags(context, index, axis, arc, grid, offset)
			var current := PackedVector2Array()
			for i in offset.size():
				if keep[i] == 1:
					current.append(offset[i])
				else:
					context.take(index, current)
					current = PackedVector2Array()
			context.take(index, current)
	return context.paths


## The footpath line at `side` (+1 right of the stroke, -1 left) of the sampled axis, a fixed distance from it.
static func _offset_line(axis: PackedVector2Array, side: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var last := axis.size() - 1
	for i in axis.size():
		var direction: Vector2 = axis[mini(i + 1, last)] - axis[maxi(i - 1, 0)]
		if direction.length_squared() < 0.000001: direction = Vector2.RIGHT
		direction = direction.normalized()
		# Right of the direction of travel; in Godot's y-down space that is (-y, x).
		out.append(axis[i] + Vector2(-direction.y, direction.x) * side * OFFSET)
	return out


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


## 1 where a footpath point may stay, 0 where it is dropped. A point folds when it comes close to a far away part of
## its own road, which happens on the inside of a tight bend; a point that turns back against the road is dropped too.
static func _keep_flags(context: Context, index: int, axis: PackedVector2Array, arc: PackedFloat32Array, grid: Dictionary, offset: PackedVector2Array) -> PackedByteArray:
	var keep := PackedByteArray()
	keep.resize(offset.size())
	for i in offset.size():
		var ok := not _folds(offset[i], arc[i], axis, arc, grid)
		if ok and i > 0 and (offset[i] - offset[i - 1]).dot(axis[i] - axis[i - 1]) < 0.0: ok = false
		if ok: ok = not context.blocked(offset[i], index, true)
		keep[i] = 1 if ok else 0
	return keep


static func _folds(point: Vector2, own_arc: float, axis: PackedVector2Array, arc: PackedFloat32Array, grid: Dictionary) -> bool:
	var center := Vector2i((point / ROAD_REACH).floor())
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			for j in grid.get(center + Vector2i(dx, dy), []):
				if absf(arc[j] - own_arc) <= NEIGHBOUR_ARC: continue
				if axis[j].distance_to(point) < ROAD_REACH: return true
	return false


## State shared by one plan: obstacles collected once, the footpaths accepted so far and the running network totals.
class Context extends RefCounted:
	var world
	var paths: Array = []
	var axes: Array = []
	var boxes: Array = []
	var tracks: Array = []
	## Buildings, stations and entrances in square buckets, so a point asks only the few entries next to it.
	var buckets: Dictionary = {}
	var tunnels: Array = []
	var accepted := SegmentIndex.new()
	var count := 0
	var points := 0
	var length := 0.0


	func _init(world_node, pieces: Array) -> void:
		world = world_node
		var area := Rect2()
		var first := true
		for piece in pieces:
			var axis: PackedVector2Array = Track._resample(piece.points, STEP)
			axes.append(axis)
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
		count = world._walkways.paths.size()
		for path in world._walkways.paths:
			points += path.size()
			length += Walkways.length(path)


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


	## Whether a footpath point may stay: no road but the own stroke's `skip` piece, water, rail, building, station,
	## tunnel or entrance lies near it, and with `duplicates` no footpath already there or of this stroke either.
	func blocked(point: Vector2, skip: int, duplicates: bool) -> bool:
		# The road network also holds the stroke being drawn (its preview pieces come after the committed roads),
		# so only the committed roads, indices below `paths.size()`, count as other roads.
		var roads = world._roads
		if roads.network.near(point, ROAD_REACH, -1, roads.paths.size()): return true
		if not roads._crossing_snap(point, ROAD_REACH).is_empty(): return true
		for index in axes.size():
			if index != skip and boxes[index].has_point(point) and near_polyline(point, axes[index], ROAD_REACH): return true
		if world._streams.near_water(point, WATER_MARGIN): return true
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


	## Whether the straight span from `a` to `b` stays clear of the obstacles above (the ends themselves excluded).
	func clear_span(a: Vector2, b: Vector2, skip: int) -> bool:
		var steps := maxi(1, ceili(a.distance_to(b) / CONNECT_STEP))
		for step in range(1, steps):
			if blocked(a.lerp(b, float(step) / steps), skip, false): return false
		return true


	## The point where a footpath end joins a footpath within `Walkways.LINK`, when the span to it is clear, or INF.
	func link(point: Vector2, skip: int) -> Vector2:
		var snap: Vector2 = world._walkways.nearest_point_on_paths(point, Walkways.LINK)
		if not snap.is_finite() or snap.distance_to(point) < 0.5: return Vector2.INF
		return snap if clear_span(point, snap, skip) else Vector2.INF


	## Keeps one run of footpath points if it is long enough, joins its ends and fits the network limits.
	func take(skip: int, run: PackedVector2Array) -> void:
		if run.size() < 2 or Walkways.length(run) < Walkways.MIN_LENGTH: return
		if world._walkways.crosses_lake(run) or world._deck_crosses_pond(run, "walk"): return
		var path := PackedVector2Array()
		var start_link := link(run[0], skip)
		var end_link := link(run[run.size() - 1], skip)
		if start_link.is_finite(): path.append(start_link)
		path.append_array(run)
		if end_link.is_finite(): path.append(end_link)
		if path.size() > Walkways.MAX_POINTS: return
		var path_length := Walkways.length(path)
		if count + 1 > Walkways.MAX_PATHS or points + path.size() > Walkways.MAX_TOTAL_POINTS or length + path_length > Walkways.MAX_TOTAL_LENGTH: return
		paths.append(path)
		accepted.add(path)
		count += 1
		points += path.size()
		length += path_length


## Short segments in a grid of cells, for "is something within reach" queries about footpaths of this plan.
class SegmentIndex extends RefCounted:
	const CELL := 64.0
	var _cells: Dictionary = {}


	func add(points: PackedVector2Array) -> void:
		for i in points.size() - 1:
			var middle := (points[i] + points[i + 1]) * 0.5
			var key := Vector2i((middle / CELL).floor())
			if not _cells.has(key): _cells[key] = []
			_cells[key].append([points[i], points[i + 1]])


	func near(point: Vector2, reach: float) -> bool:
		var center := Vector2i((point / CELL).floor())
		for dy in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				for segment in _cells.get(center + Vector2i(dx, dy), []):
					if Geometry2D.get_closest_point_to_segment(point, segment[0], segment[1]).distance_squared_to(point) <= reach * reach: return true
		return false
