extends "res://scripts/rail_feature.gd"
## Shared footprint validation for freely placed plots.
const Station := preload("res://scripts/station.gd")
const FeatureKinds := preload("res://scripts/feature_kinds.gd")
const BuildingAids := preload("res://scripts/building_aids.gd")

func can_place() -> bool:
	if world._streams.footprint_wet(self, placement_footprint()) or world._roads.footprint_blocked(self, placement_footprint()): return false
	# The fence must not land across an existing footpath: the walk graph would
	# sever the crossing there. A footpath through the gate opening stays
	# allowed, and a move ignores the entrance footpath it sheds on commit.
	if world._walks != null and world._walkways != null and fence_crosses_walkway(): return false
	for track in world._tracks:
		var points: PackedVector2Array = track.curve.get_baked_points()
		for i in points.size() - 1:
			if blocks_segment(track.to_global(points[i]), track.to_global(points[i + 1]), 24): return false
	for node in world._features + world._all_stations():
		if node == world._feature_original or node == self or ("kind" in node and node.kind == "rocks"): continue
		# Lamps standing in this yard's sockets move with it and never block its move.
		if "host" in node and node.host != null and node.host == world._feature_original: continue
		var bounds: Rect2 = node.bounds_rect() if node is Station else (node.art_bounds() if node.can_rotate() else (node.BOUNDS if node.kind in FeatureKinds.ROAD_BUILDINGS else Rect2(-45, -45, 90, 90)))
		if overlaps(node, bounds.grow(10)): return false
	return true

## Whether an existing footpath segment crosses this yard's fence outside the
## gate opening, at the placement now posed. Only segments near the fence are
## asked (through the walkway buckets), grown past the gate posts that
## overhang the fence line. Only the footpath a move of this yard will shed
## on commit is ignored (like in assisted placement); a rotation sheds
## nothing, so no footpath is skipped while turning.
func fence_crosses_walkway() -> bool:
	var fence: Array = self.Art.FENCE
	if fence.is_empty(): return false
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for point in fence:
		var at: Vector2 = to_global(point)
		low = low.min(at)
		high = high.max(at)
	var query := Rect2(low, high - low).grow(6.0)
	var skip_paths := BuildingAids.own_entrance_paths(world, world._feature_original)
	for id in world._walkways.candidates(query.position, query.end):
		if skip_paths.has(world._walkways._segment_paths[id]): continue
		if world._walks.crosses_yard_fence(world._walkways._segment_points[id * 2], world._walkways._segment_points[id * 2 + 1], self): return true
	return false

func overlaps(node: Node2D, bounds: Rect2) -> bool:
	var polygon := PackedVector2Array()
	for p in [bounds.position, Vector2(bounds.end.x, bounds.position.y), bounds.end, Vector2(bounds.position.x, bounds.end.y)]: polygon.append(to_local(node.to_global(p)))
	return not Geometry2D.intersect_polygons(polygon, PackedVector2Array([placement_footprint().position, Vector2(placement_footprint().end.x, placement_footprint().position.y), placement_footprint().end, Vector2(placement_footprint().position.x, placement_footprint().end.y)])).is_empty()

func blocks_segment(a: Vector2, b: Vector2, margin: float) -> bool:
	a = to_local(a)
	b = to_local(b)
	var box := placement_footprint().grow(margin)
	if box.has_point(a) or box.has_point(b): return true
	var corners := [box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]
	for i in 4:
		if Geometry2D.segment_intersects_segment(a, b, corners[i], corners[(i + 1) % 4]) != null: return true
	return false

