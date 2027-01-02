extends RefCounted
## Assisted house placement (Grid + Magnet) using spatial bucket queries and exact OBB overlap.
const RoadArt := preload("res://scripts/road_art.gd")
const FeatureKinds := preload("res://scripts/feature_kinds.gd")
const Track := preload("res://scripts/track.gd")
const Walkways := preload("res://scripts/walkways.gd")
const FigureWalks := preload("res://scripts/figure_walks.gd")

const GAP := 6.0
const SQRT2 := 1.41421356237
const ACQUIRE_REACH := 96.0
const RELEASE_REACH := 128.0
const SIDE_HYSTERESIS := 18.0
const END_OVERSHOOT := 36.0
const MAX_GRID_SHIFT := 100.0
const WALKWAY_PREF := 14.0
const LOCK_BONUS := 20.0
const TRACK_MARGIN := Track.BED_HALF + 4.0
const STATION_MARGIN := 6.0
## Houses whose centre lies this far from the finger are checked for a garden beside them.
const HOUSE_SCAN_REACH := 320.0
## A new house, garden or playground on a footpath gets a short footpath from its entrance. Its length is
## bounded, and its far end lies on the footpath's axis (or in front of a garden's gate beside a house).
const ENTRANCE_MIN := 6.0
const ENTRANCE_MAX := 48.0
## The gate of a garden and the front of a playground, in the object's own frame (see garden_art and playground_art).
const GARDEN_GATE_Y := 104.0
const PLAYGROUND_GATE_Y := 115.0
## From the front edge of a garden to the axis of a footpath in front of it: the surface half and GAP, plus a margin.
const ENTRANCE_REACH := Walkways.WIDTH * 0.5 + GAP + 8.0

## Grid modes of the grid aid: 0 off, 1 right angles, 2 right angles and 45° diagonals.
const GRID_THRESHOLD := 0.7 # Half a cell plus 20% hysteresis, as a share of the step.
const GRID_DIAGONAL_MIN := 0.25 # Each component of a diagonal step must already lie this far (share of the step) on its side.
const GRID_CARDINAL_HALF := 25.0 # Degrees of finger direction captured by a cardinal step...
const GRID_DIAGONAL_HALF := 20.0 # ...and by a diagonal one, with no previous direction.
const GRID_HYSTERESIS := 7.0 # Extra degrees for going on in, or straight back from, the last segment's direction.
const GRID_TRAIL_AGREE := 0.8 # The finger's recent direction rules while it lies within about 37° of the way to the finger...
const GRID_TRAIL_REACH := 1.5 # ...and the finger is no further than this many steps from the cursor.
const GRID_FALLBACK_REACH := 1.35 # A step the finger's direction does not allow is taken by the way to the finger beyond this many steps.
const GRID_MAX_STEPS := 32
const GRID_DIRECTIONS := [
	Vector2(1, 0), Vector2(0.70710678, 0.70710678), Vector2(0, 1), Vector2(-0.70710678, 0.70710678),
	Vector2(-1, 0), Vector2(-0.70710678, -0.70710678), Vector2(0, -1), Vector2(0.70710678, -0.70710678),
]


## The spacing the 2D grid lines are drawn at: zoomed out below 60%, only every second line, so they do not crowd.
static func grid_visual_spacing(grid_step: float, zoom: float) -> float:
	return grid_step * 2.0 if grid_step * zoom < 72.0 else grid_step


## `angle` rounded to the grid's directions: quarter turns on the right-angle grid, eighth turns with diagonals.
static func snap_rotation(angle: float, grid_mode) -> float:
	var mode := int(grid_mode)
	if mode <= 0: return angle
	var quantum := PI * 0.5 if mode == 1 else PI * 0.25
	return roundf(angle / quantum) * quantum


## The unit direction the finger has moved in over its last `window_len` of path: from the path's point that far behind `current`
## to `current`. `count` limits `raw_points` to its first entries. ZERO when the finger has not moved.
static func grid_trail_direction(raw_points: PackedVector2Array, current: Vector2, window_len: float, count := -1) -> Vector2:
	var last := raw_points.size() if count < 0 else mini(count, raw_points.size())
	var anchor := current
	var behind := current
	var remaining := window_len
	for i in range(last - 1, -1, -1):
		var point := raw_points[i]
		var distance := anchor.distance_to(point)
		if distance >= remaining and distance > 0.0:
			behind = anchor.lerp(point, remaining / distance)
			remaining = 0.0
			break
		remaining -= distance
		anchor = point
		behind = point
	var away := current - behind
	return away.normalized() if away.length_squared() > 0.0001 else Vector2.ZERO


## The direction (of the grid's eight) a step toward `point` takes, or ZERO. The finger's recent direction `trail_dir` decides
## when it roughly agrees with the way to the point, so that a cursor lagging off the finger's line does not misread it. Cardinals
## win a little over diagonals, and the direction of the last segment (`prev_dir`) and its reverse win a little over the others.
static func grid_step_direction(cursor: Vector2, point: Vector2, prev_dir := Vector2.ZERO, trail_dir := Vector2.ZERO, grid_step := 120.0) -> Vector2:
	var away := point - cursor
	if away.length_squared() < 0.0001: return Vector2.ZERO
	var intent := away.normalized()
	if trail_dir != Vector2.ZERO and trail_dir.dot(intent) > GRID_TRAIL_AGREE and away.length() <= grid_step * GRID_TRAIL_REACH: intent = trail_dir
	var angle := intent.angle()
	var best := -1
	var best_score := INF
	for i in 8:
		var direction: Vector2 = GRID_DIRECTIONS[i]
		var score := rad_to_deg(absf(angle_difference(angle, i * PI * 0.25))) - (GRID_CARDINAL_HALF if i % 2 == 0 else GRID_DIAGONAL_HALF)
		if prev_dir != Vector2.ZERO and absf(prev_dir.dot(direction)) > 0.985: score -= GRID_HYSTERESIS
		if score < best_score:
			best_score = score
			best = i
	return GRID_DIRECTIONS[best]


## The node `cursor` moves to for `point`. Right-angle mode moves an axis once the point is past it by more than half a cell plus
## 20% hysteresis. Diagonal mode moves one step of the eight directions (a cell, or a cell diagonal) once the point is far enough along
## it, and waits otherwise: a diagonal that has not reached its threshold never turns into a square step. Call it again for a further step.
static func grid_step_toward(cursor: Vector2, point: Vector2, grid_step: float, grid_mode, prev_dir := Vector2.ZERO, trail_dir := Vector2.ZERO) -> Vector2:
	var threshold := grid_step * GRID_THRESHOLD
	if int(grid_mode) != 2:
		if absf(point.x - cursor.x) > threshold: cursor.x = roundf(point.x / grid_step) * grid_step
		if absf(point.y - cursor.y) > threshold: cursor.y = roundf(point.y / grid_step) * grid_step
		return cursor
	var away := point - cursor
	if away.length_squared() <= threshold * threshold: return cursor
	var next := _diagonal_mode_step(cursor, away, grid_step, grid_step_direction(cursor, point, prev_dir, trail_dir, grid_step))
	# A finger far from the cursor whose own direction allows no step is led by the way to it, so the cursor never falls behind.
	if next == cursor and trail_dir != Vector2.ZERO and away.length() > grid_step * GRID_FALLBACK_REACH:
		next = _diagonal_mode_step(cursor, away, grid_step, grid_step_direction(cursor, point, prev_dir, Vector2.ZERO, grid_step))
	return next


## One step of `direction` from `cursor` when `away` (the way to the finger) has gone far enough along it, else `cursor`.
static func _diagonal_mode_step(cursor: Vector2, away: Vector2, grid_step: float, direction: Vector2) -> Vector2:
	if direction == Vector2.ZERO: return cursor
	var threshold := grid_step * GRID_THRESHOLD
	if direction.x == 0.0 or direction.y == 0.0:
		return cursor + direction * grid_step if away.dot(direction) > threshold else cursor
	var sign_x := signf(direction.x)
	var sign_y := signf(direction.y)
	var minimum := grid_step * GRID_DIAGONAL_MIN
	if away.dot(direction) > threshold * SQRT2 and away.x * sign_x >= minimum and away.y * sign_y >= minimum:
		return cursor + Vector2(sign_x, sign_y) * grid_step
	return cursor


## Appends `target` to `points` on the grid. Right-angle mode joins an off-axis target through an elbow; diagonal mode
## through a cardinal and a 45° segment (an obtuse bend), the one in the direction of the previous segment first. Collinear
## segments merge, and a target back along the last segment shortens it.
static func grid_append(points: PackedVector2Array, target: Vector2, grid_mode := 1) -> void:
	if points.is_empty() or points[-1].is_equal_approx(target): return
	var from := points[-1]
	var delta := target - from
	var across := absf(delta.x)
	var down := absf(delta.y)
	if not is_zero_approx(delta.x) and not is_zero_approx(delta.y):
		if int(grid_mode) == 2:
			if absf(across - down) >= 0.01:
				var diagonal := Vector2(signf(delta.x), signf(delta.y)) * minf(across, down)
				var straight := delta - diagonal
				var elbow := from + straight
				if points.size() >= 2:
					var prior := (points[-1] - points[-2]).normalized()
					if prior.dot(diagonal.normalized()) > prior.dot(straight.normalized()): elbow = from + diagonal
				grid_append(points, elbow, grid_mode)
		else:
			var elbow := Vector2(target.x, from.y) if across >= down else Vector2(from.x, target.y)
			grid_append(points, elbow, grid_mode)
	if points.size() >= 2:
		var prior := points[-1] - points[-2]
		var next := target - points[-1]
		if prior.length_squared() > 0.0 and next.length_squared() > 0.0 and absf(prior.normalized().cross(next.normalized())) < 0.001:
			if prior.dot(next) > 0:
				points[-1] = target
				return
			if prior.dot(next) < 0:
				if next.length_squared() < prior.length_squared():
					points[-1] = target
					return
				points.remove_at(points.size() - 1)
				grid_append(points, target, grid_mode)
				return
	points.append(target)


## A nearby off-grid connection must not double back through the rounded tip.
static func grid_connect_end(points: PackedVector2Array, target: Vector2, grid_mode := 1) -> void:
	while points.size() > 1 and (target - points[-1]).dot(points[-1] - points[-2]) < 0.0:
		points.remove_at(points.size() - 1)
	grid_append(points, target, grid_mode)


## Gardens and playgrounds in assisted placement: the same exact footprint rules as houses, with
## the lamps of other playgrounds counted too. A lamp in a socket of the moved yard moves with it.
static func plot_placement_valid(world, node: Node2D) -> bool:
	return house_placement_valid(world, node, true, true)


## Shared validation for Grid/Magnet house placement and movement.
## Keeps legacy free-mode behavior separate in `main.gd`.
static func house_placement_valid(world, node: Node2D, check_walkways := true, plot := false) -> bool:
	var bounds: Rect2 = node.placement_footprint()
	if world._streams.footprint_wet(node, bounds): return false
	if world._roads.footprint_blocked(node, bounds, true): return false
	# A move ignores the footpath that its object laid at its own entrance: it starts in the footprint by design.
	if check_walkways and world._walkways.footprint_blocked(node, bounds, unblocking_entrance_paths(world, world._feature_original)): return false
	var node_xform := node.get_global_transform() if node.is_inside_tree() else node.transform
	var node_obb := _rect_obb(node_xform, bounds)
	var track_rect := bounds.grow(TRACK_MARGIN)
	var track_obb := _rect_obb(node_xform, track_rect)
	var track_low: Vector2 = track_obb.center - track_obb.ext
	var track_high: Vector2 = track_obb.center + track_obb.ext
	var track_center := track_rect.get_center()
	var th_x := track_rect.size.x * 0.5
	var th_y := track_rect.size.y * 0.5
	var track_box := Rect2(track_low, track_high - track_low)
	for track in world._tracks:
		if track.curve == null: continue
		var has_xform: bool = track.global_transform != Transform2D.IDENTITY
		if not has_xform and track._has_baked_bounds and not track._baked_bounds.grow(TRACK_MARGIN).intersects(track_box):
			continue
		var pts: PackedVector2Array = track.curve.get_baked_points()
		if pts.size() < 2: continue
		for i in pts.size() - 1:
			var p0: Vector2 = track.to_global(pts[i]) if has_xform else pts[i]
			var p1: Vector2 = track.to_global(pts[i + 1]) if has_xform else pts[i + 1]
			if maxf(p0.x, p1.x) < track_low.x or minf(p0.x, p1.x) > track_high.x or maxf(p0.y, p1.y) < track_low.y or minf(p0.y, p1.y) > track_high.y:
				continue
			if Walkways._segment_rect(node.to_local(p0) - track_center, node.to_local(p1) - track_center, th_x, th_y):
				return false
	for station in world._all_stations():
		var s_xform: Transform2D = station.get_global_transform() if station.is_inside_tree() else station.transform
		var s_obb := _rect_obb(s_xform, station.bounds_rect().grow(STATION_MARGIN))
		if _obbs_overlap(node_obb, s_obb): return false
	for feature in world._features:
		if feature == node or feature == world._feature_original or not feature.is_visible_in_tree(): continue
		if feature.is_house() or feature.kind in ["garden", "playground", "observatory"]:
			var f_xform: Transform2D = feature.get_global_transform() if feature.is_inside_tree() else feature.transform
			var f_obb := _rect_obb(f_xform, feature.placement_footprint())
			if _obbs_overlap(node_obb, f_obb): return false
		elif feature.kind in FeatureKinds.ROAD_BUILDINGS:
			var f_xform: Transform2D = feature.get_global_transform() if feature.is_inside_tree() else feature.transform
			var f_obb := _rect_obb(f_xform, feature.BOUNDS)
			if _obbs_overlap(node_obb, f_obb): return false
		elif plot and feature.kind in ["lamp", "snowman"]:
			if feature.host != null and feature.host == world._feature_original: continue
			var l_xform: Transform2D = feature.get_global_transform() if feature.is_inside_tree() else feature.transform
			var l_obb := _rect_obb(l_xform, feature.FOOT)
			if _obbs_overlap(node_obb, l_obb): return false
		elif feature.kind == "tunnel":
			# The reach is the footprint's own radius: a garden or playground reaches ~200 units from its origin.
			var reach: float = feature.half_length + feature.HILL_HALF_WIDTH + node_obb.ext.length()
			if node_obb.center.distance_squared_to(feature.global_position) <= reach * reach:
				var corners := [bounds.get_center(), bounds.position, Vector2(bounds.end.x, bounds.position.y), bounds.end, Vector2(bounds.position.x, bounds.end.y)]
				for pt in corners:
					if feature.covers(node.to_global(pt)): return false
	return true


## Proposes and validates a magnet-snapped house pose from `raw_pos` (pointer + grab).
## Preserves `preview` on the chosen valid candidate and never mutates `_feature_original`.
static func solve_house_magnet(world, preview: Node2D, raw_pos: Vector2, use_grid: bool, grid_step: float, base_rotation: float, lock: Dictionary) -> Dictionary:
	var footprint: Rect2 = preview.placement_footprint()
	var footprint_front: float = footprint.end.y
	var has_lock := not lock.is_empty()
	var search_reach := RELEASE_REACH if has_lock else ACQUIRE_REACH
	var search_sq := search_reach * search_reach
	var delta_box := Vector2(search_reach, search_reach)
	var by_route: Dictionary = {}

	var network = world._roads.network
	var road_limit: int = world._roads.paths.size()
	for id in network.candidates(raw_pos - delta_box, raw_pos + delta_box):
		var seg: Dictionary = network.segments[id]
		if seg.road >= road_limit: continue
		_consider_segment(by_route, "road", seg.road, id, seg.a, seg.b, seg.start, seg.span, raw_pos, search_sq, lock)

	var walkways = world._walkways
	for id in walkways.candidates(raw_pos - delta_box, raw_pos + delta_box):
		_consider_segment(by_route, "walkway", walkways._segment_paths[id], id, walkways._segment_points[id * 2], walkways._segment_points[id * 2 + 1], walkways._segment_starts[id], walkways._segment_spans[id], raw_pos, search_sq, lock)

	var ranked := _rank_routes(world, by_route, raw_pos, lock, WALKWAY_PREF)

	for cand in ranked:
		var surface_half: float = Walkways.WIDTH * 0.5 if cand.kind == "walkway" else RoadArt.WIDTH * 0.5
		var margin := surface_half + footprint_front + GAP
		var max_cont_shift := margin + END_OVERSHOOT
		var arc_offset: float = cand.arc_offset
		if use_grid:
			var total_length: float = cand.total_length
			var snapped_offset := roundf(arc_offset / grid_step) * grid_step
			if snapped_offset > total_length:
				snapped_offset = floorf(arc_offset / grid_step) * grid_step
			if snapped_offset >= 0.0 and snapped_offset <= total_length and absf(snapped_offset - arc_offset) <= grid_step * 0.5 + 1.0:
				var sampled := _sample_route(world, cand.kind, cand.id, cand.seg_id, snapped_offset)
				var s_tangent: Vector2 = sampled.tangent
				var s_outward: Vector2 = Vector2(-s_tangent.y, s_tangent.x) * float(cand.side)
				var s_pos: Vector2 = sampled.anchor + s_outward * margin
				if s_pos.distance_to(raw_pos) <= MAX_GRID_SHIFT:
					var s_rot := wrapf((-s_outward).angle() - PI * 0.5, -PI, PI)
					preview.position = s_pos
					preview.rotation = s_rot
					if house_placement_valid(world, preview, true):
						return _snapped_result(preview, cand, sampled.seg_id, sampled.anchor, s_tangent, s_outward, surface_half)
		var outward: Vector2 = cand.ortho * cand.side
		var pos: Vector2 = cand.closest + outward * margin
		if pos.distance_to(raw_pos) > max_cont_shift: continue
		var rot := wrapf((-outward).angle() - PI * 0.5, -PI, PI)
		preview.position = pos
		preview.rotation = rot
		if house_placement_valid(world, preview, true):
			return _snapped_result(preview, cand, cand.seg_id, cand.closest, cand.tangent, outward, surface_half)

	var fallback_pos: Vector2 = world._grid_point(raw_pos) if use_grid else raw_pos
	preview.position = fallback_pos
	preview.rotation = base_rotation
	var valid := house_placement_valid(world, preview, true)
	return {"valid": valid, "snapped": false, "position": fallback_pos, "rotation": base_rotation, "lock": {}, "marker": {}}


## Keeps the routes that are in reach (or held by the lock), sorted by their score.
static func _rank_routes(world, by_route: Dictionary, raw_pos: Vector2, lock: Dictionary, walkway_pref: float) -> Array:
	var has_lock := not lock.is_empty()
	var walkways = world._walkways
	var network = world._roads.network
	var ranked: Array = []
	for cand in by_route.values():
		var total_length: float = walkways.path_length(cand.id) if cand.kind == "walkway" else network.road_lengths[cand.id]
		var arc_offset: float = cand.start + cand.t * cand.span
		if not _route_closed(world, cand.kind, cand.id):
			var along_overshoot: float = (raw_pos - cand.closest).dot(cand.tangent)
			if arc_offset <= 0.01 and along_overshoot < -END_OVERSHOOT: continue
			if arc_offset >= total_length - 0.01 and along_overshoot > END_OVERSHOOT: continue
		var signed_dist: float = cand.ortho.dot(raw_pos - cand.closest)
		var is_locked: bool = has_lock and lock.kind == cand.kind and lock.id == cand.id
		if is_locked:
			var lock_anchor: Vector2 = lock.anchor
			if cand.closest.distance_to(lock_anchor) <= RELEASE_REACH * 1.75 and signed_dist * float(lock.side) >= -SIDE_HYSTERESIS and cand.dist <= RELEASE_REACH:
				cand.side = float(lock.side)
				cand.locked = true
			else:
				is_locked = false
		if not is_locked:
			if cand.dist > ACQUIRE_REACH: continue
			cand.side = 1.0 if signed_dist >= 0.0 else -1.0
			cand.locked = false
		cand.total_length = total_length
		cand.arc_offset = arc_offset
		cand.score = cand.dist - (walkway_pref if cand.kind == "walkway" else 0.0) - (LOCK_BONUS if cand.locked else 0.0)
		ranked.append(cand)
	ranked.sort_custom(func(a, b): return a.score < b.score)
	return ranked


## Magnet for gardens and playgrounds. Their front (+y) faces the nearest footpath; a garden can
## also stand behind a house or beside it. Returns the same shape as `solve_house_magnet`.
static func solve_plot_magnet(world, preview: Node2D, raw_pos: Vector2, use_grid: bool, grid_step: float, base_rotation: float, lock: Dictionary) -> Dictionary:
	var has_lock := not lock.is_empty()
	var search_reach := RELEASE_REACH if has_lock else ACQUIRE_REACH
	var search_sq := search_reach * search_reach
	var delta_box := Vector2(search_reach, search_reach)
	var by_route: Dictionary = {}
	var walkways = world._walkways
	for id in walkways.candidates(raw_pos - delta_box, raw_pos + delta_box):
		_consider_segment(by_route, "walkway", walkways._segment_paths[id], id, walkways._segment_points[id * 2], walkways._segment_points[id * 2 + 1], walkways._segment_starts[id], walkways._segment_spans[id], raw_pos, search_sq, lock)
	var options: Array = []
	for cand in _rank_routes(world, by_route, raw_pos, lock, 0.0):
		options.append({"score": cand.score, "route": cand, "house": null})
	if preview.kind == "garden":
		options.append_array(_house_options(world, preview, raw_pos, lock))
	options.sort_custom(func(a, b): return a.score < b.score)
	for option in options:
		var result := _plot_candidate(world, preview, option, use_grid, grid_step, raw_pos)
		if not result.is_empty(): return result
	var fallback_pos: Vector2 = world._grid_point(raw_pos) if use_grid else raw_pos
	preview.position = fallback_pos
	preview.rotation = base_rotation
	var valid := plot_placement_valid(world, preview)
	return {"valid": valid, "snapped": false, "position": fallback_pos, "rotation": base_rotation, "lock": {}, "marker": {}}


static func _plot_candidate(world, preview: Node2D, option: Dictionary, use_grid: bool, grid_step: float, raw_pos: Vector2) -> Dictionary:
	if option.house != null: return _plot_house_candidate(world, preview, option.house, option.edge)
	var cand: Dictionary = option.route
	var front: float = preview.placement_footprint().end.y
	var surface_half: float = Walkways.WIDTH * 0.5
	var margin := surface_half + front + GAP
	if use_grid:
		var arc_offset: float = cand.arc_offset
		var total_length: float = cand.total_length
		var snapped_offset: float = roundf(arc_offset / grid_step) * grid_step
		if snapped_offset > total_length:
			snapped_offset = floorf(arc_offset / grid_step) * grid_step
		if snapped_offset >= 0.0 and snapped_offset <= total_length and absf(snapped_offset - arc_offset) <= grid_step * 0.5 + 1.0:
			var sampled := _sample_route(world, cand.kind, cand.id, cand.seg_id, snapped_offset)
			var s_tangent: Vector2 = sampled.tangent
			var s_outward: Vector2 = Vector2(-s_tangent.y, s_tangent.x) * float(cand.side)
			var s_pos: Vector2 = sampled.anchor + s_outward * margin
			# The grid may move the centre half a step along the footpath. Its reach is the continuous one plus that
			# half step, so a grid point is accepted wherever the continuous snap would be.
			var grid_reach := margin + END_OVERSHOOT + grid_step * 0.5 + 1.0
			if s_pos.distance_to(raw_pos) <= grid_reach:
				preview.position = s_pos
				preview.rotation = wrapf((-s_outward).angle() - PI * 0.5, -PI, PI)
				if plot_placement_valid(world, preview):
					return _plot_result(preview, {"kind": cand.kind, "id": cand.id, "seg_id": sampled.seg_id, "side": cand.side, "anchor": sampled.anchor}, sampled.anchor, sampled.anchor + s_outward * surface_half, s_tangent, s_outward, _gate(preview))
	var outward: Vector2 = cand.ortho * cand.side
	var pos: Vector2 = cand.closest + outward * margin
	if pos.distance_to(raw_pos) > margin + END_OVERSHOOT: return {}
	preview.position = pos
	preview.rotation = wrapf((-outward).angle() - PI * 0.5, -PI, PI)
	if not plot_placement_valid(world, preview): return {}
	return _plot_result(preview, {"kind": cand.kind, "id": cand.id, "seg_id": cand.seg_id, "side": cand.side, "anchor": cand.closest}, cand.closest, cand.closest + outward * surface_half, cand.tangent, outward, _gate(preview))


static func _plot_house_candidate(world, preview: Node2D, house: Node2D, edge: int) -> Dictionary:
	var pose := _house_edge_pose(house, preview.placement_footprint(), edge)
	preview.position = pose.position
	preview.rotation = pose.rotation
	if not plot_placement_valid(world, preview): return {}
	return _plot_result(preview, {"kind": "house", "id": house.get_instance_id(), "side": edge, "anchor": pose.contact}, pose.contact, pose.contact, pose.tangent, pose.outward, pose.contact + pose.outward * GAP)


## Houses within reach of the finger with each free edge (behind, left, right) as an option.
static func _house_options(world, preview: Node2D, raw_pos: Vector2, lock: Dictionary) -> Array:
	var options: Array = []
	var footprint: Rect2 = preview.placement_footprint()
	for feature in world._features:
		if feature == preview or feature == world._feature_original or not feature.is_house() or not feature.is_visible_in_tree(): continue
		if feature.position.distance_to(raw_pos) > HOUSE_SCAN_REACH: continue
		for edge in 3:
			var pose := _house_edge_pose(feature, footprint, edge)
			var dist: float = raw_pos.distance_to(pose.position)
			var locked: bool = lock.get("kind") == "house" and lock.get("id") == feature.get_instance_id() and lock.get("side") == edge
			if dist > (RELEASE_REACH if locked else ACQUIRE_REACH): continue
			options.append({"score": dist - (LOCK_BONUS if locked else 0.0), "route": null, "house": feature, "edge": edge})
	return options


## A garden pose beside `house`, its footprint GAP away from the house. Behind the house (edge 0) it stands
## clear of the roof and is centred on the house. At the sides (1, 2) it stands clear of the walls, and its front
## edge is level with the house front, so both share one street line beside a footpath.
static func _house_edge_pose(house: Node2D, garden_fp: Rect2, edge: int) -> Dictionary:
	var house_fp: Rect2 = house.placement_footprint()
	var house_art: Rect2 = house.art_bounds()
	var local_origin := Vector2.ZERO
	var contact := Vector2.ZERO
	var outward := Vector2.UP
	var tangent := Vector2.RIGHT
	match edge:
		0:
			local_origin = Vector2(house_fp.get_center().x - garden_fp.get_center().x, house_art.position.y - GAP - garden_fp.end.y)
			contact = Vector2(house_fp.get_center().x, house_art.position.y)
		1:
			local_origin = Vector2(house_art.position.x - GAP - garden_fp.end.x, house_fp.end.y - garden_fp.end.y)
			contact = Vector2(house_art.position.x, house_fp.get_center().y)
			outward = Vector2.LEFT
			tangent = Vector2.DOWN
		_:
			local_origin = Vector2(house_art.end.x + GAP - garden_fp.position.x, house_fp.end.y - garden_fp.end.y)
			contact = Vector2(house_art.end.x, house_fp.get_center().y)
			outward = Vector2.RIGHT
			tangent = Vector2.DOWN
	var origin_world := house.to_global(Vector2.ZERO)
	return {
		"position": house.to_global(local_origin),
		"rotation": house.rotation,
		"contact": house.to_global(contact),
		"outward": (house.to_global(outward) - origin_world).normalized(),
		"tangent": (house.to_global(tangent) - origin_world).normalized(),
	}


## The garden's gate: the centre of its front (+y) edge, which faces its footpath.
static func _gate(preview: Node2D) -> Vector2:
	return preview.to_global(Vector2(0, preview.placement_footprint().end.y))


## The result of a plot snapped to a route or house. `door` is the point the marker's line runs to:
## the gate for a footpath, and the garden's own edge next to the house wall.
static func _plot_result(preview: Node2D, lock: Dictionary, anchor: Vector2, edge: Vector2, tangent: Vector2, outward: Vector2, door: Vector2) -> Dictionary:
	return {
		"valid": true,
		"snapped": true,
		"position": preview.position,
		"rotation": preview.rotation,
		"lock": lock,
		"marker": {"anchor": anchor, "edge": edge, "door": door, "tangent": tangent, "outward": outward, "kind": lock.kind},
	}


static func _snapped_result(preview: Node2D, cand: Dictionary, seg_id: int, anchor: Vector2, tangent: Vector2, outward: Vector2, surface_half: float) -> Dictionary:
	var door_pt: Vector2 = preview.door_global() if preview.has_method("door_global") else preview.position
	return {
		"valid": true,
		"snapped": true,
		"position": preview.position,
		"rotation": preview.rotation,
		"lock": {"kind": cand.kind, "id": cand.id, "seg_id": seg_id, "side": cand.side, "anchor": anchor},
		"marker": {
			"anchor": anchor,
			"edge": anchor + outward * surface_half,
			"door": door_pt,
			"tangent": tangent,
			"outward": outward,
			"kind": cand.kind,
		},
	}


static func _route_closed(world, kind: String, path_id: int) -> bool:
	var points: PackedVector2Array = world._walkways.paths[path_id] if kind == "walkway" else world._roads.paths[path_id]
	return points.size() >= 3 and points[0].is_equal_approx(points[-1])


static func _consider_segment(by_route: Dictionary, kind: String, path_id: int, seg_id: int, a: Vector2, b: Vector2, start: float, span: float, raw_pos: Vector2, search_sq: float, lock: Dictionary) -> void:
	if span < 0.001: return
	var ab := b - a
	var span_sq := ab.length_squared()
	if span_sq < 0.000001: return
	var t := clampf((raw_pos - a).dot(ab) / span_sq, 0.0, 1.0)
	var closest := a + ab * t
	var dist_sq := raw_pos.distance_squared_to(closest)
	if dist_sq > search_sq: return
	var dist := sqrt(dist_sq)
	var tangent := ab / span
	var ortho := Vector2(-tangent.y, tangent.x)
	var perp := absf(ortho.dot(raw_pos - closest)) / dist if dist > 0.001 else 1.0
	var key := path_id * 2 + (1 if kind == "walkway" else 0)
	var existing = by_route.get(key)
	if existing != null:
		var bent: bool = tangent.dot(existing.tangent) < 0.99
		var is_locked_seg: bool = not lock.is_empty() and lock.kind == kind and lock.id == path_id and lock.get("seg_id", -1) == seg_id
		var existing_locked: bool = not lock.is_empty() and lock.kind == kind and lock.id == path_id and lock.get("seg_id", -1) == existing.seg_id
		var eff_dist := dist - (2.0 if bent and is_locked_seg else 0.0)
		var existing_eff := float(existing.dist) - (2.0 if bent and existing_locked else 0.0)
		var slack := 0.05 if bent else 0.001
		if eff_dist > existing_eff + slack: return
		if absf(eff_dist - existing_eff) <= slack:
			var eff_perp := perp + (0.08 if bent and is_locked_seg else 0.0)
			var existing_perp := float(existing.perp) + (0.08 if bent and existing_locked else 0.0)
			if eff_perp <= existing_perp + 0.01: return
	by_route[key] = {
		"kind": kind,
		"id": path_id,
		"seg_id": seg_id,
		"closest": closest,
		"dist": dist,
		"perp": perp,
		"t": t,
		"start": start,
		"span": span,
		"tangent": tangent,
		"ortho": ortho,
	}


static func _sample_route(world, kind: String, path_id: int, preferred_seg: int, offset: float) -> Dictionary:
	if kind == "walkway":
		var w = world._walkways
		var ids: PackedInt32Array = w._path_segments[path_id]
		var picked := preferred_seg
		if picked < 0 or w._segment_paths[picked] != path_id or offset < w._segment_starts[picked] - 0.01 or offset > w._segment_starts[picked] + w._segment_spans[picked] + 0.01:
			picked = ids[-1]
			for id in ids:
				if offset <= w._segment_starts[id] + w._segment_spans[id] + 0.001:
					picked = id
					break
		var a: Vector2 = w._segment_points[picked * 2]
		var b: Vector2 = w._segment_points[picked * 2 + 1]
		var span: float = w._segment_spans[picked]
		var t := clampf((offset - w._segment_starts[picked]) / maxf(span, 0.001), 0.0, 1.0)
		return {"seg_id": picked, "anchor": a.lerp(b, t), "tangent": (b - a) / maxf(span, 0.001)}
	var net = world._roads.network
	var r_ids: PackedInt32Array = net.road_segments[path_id]
	var seg_id := preferred_seg
	if seg_id < 0 or net.segments[seg_id].road != path_id or offset < net.segments[seg_id].start - 0.01 or offset > net.segments[seg_id].start + net.segments[seg_id].span + 0.01:
		seg_id = r_ids[-1]
		for id in r_ids:
			var seg: Dictionary = net.segments[id]
			if offset <= seg.start + seg.span + 0.001:
				seg_id = id
				break
	var s: Dictionary = net.segments[seg_id]
	var t_r := clampf((offset - s.start) / maxf(s.span, 0.001), 0.0, 1.0)
	return {"seg_id": seg_id, "anchor": s.a.lerp(s.b, t_r), "tangent": (s.b - s.a) / maxf(s.span, 0.001)}


static func _rect_obb(xform: Transform2D, rect: Rect2) -> Dictionary:
	var scale_x := xform.x.length()
	var scale_y := xform.y.length()
	var ax := xform.x / maxf(scale_x, 0.000001)
	var ay := xform.y / maxf(scale_y, 0.000001)
	var hx := rect.size.x * 0.5 * scale_x
	var hy := rect.size.y * 0.5 * scale_y
	var ext := Vector2(absf(ax.x) * hx + absf(ay.x) * hy, absf(ax.y) * hx + absf(ay.y) * hy)
	return {"center": xform * rect.get_center(), "ax": ax, "ay": ay, "hx": hx, "hy": hy, "ext": ext}


static func _obbs_overlap(a: Dictionary, b: Dictionary) -> bool:
	var d: Vector2 = b.center - a.center
	if absf(d.x) >= a.ext.x + b.ext.x or absf(d.y) >= a.ext.y + b.ext.y: return false
	for u: Vector2 in [a.ax, a.ay, b.ax, b.ay]:
		var ra: float = absf(u.dot(a.ax)) * float(a.hx) + absf(u.dot(a.ay)) * float(a.hy)
		var rb: float = absf(u.dot(b.ax)) * float(b.hx) + absf(u.dot(b.ay)) * float(b.hy)
		if absf(u.dot(d)) >= ra + rb: return false
	return true


## Where a new object's footpath starts: the door of a house, or the gate of a garden or playground.
static func entrance_start(feature: Node2D) -> Vector2:
	if feature.is_house() or feature.kind == "observatory": return feature.door_global()
	return feature.to_global(Vector2(0, GARDEN_GATE_Y if feature.kind == "garden" else PLAYGROUND_GATE_Y))


## The short footpath from the entrance of a magnet-placed new house, garden or playground, or an empty array when
## none belongs there. `marker` is the magnet snap of the pose in `preview`. The result is a plain two-point footpath.
static func entrance_walkway_path(world, preview: Node2D, marker: Dictionary) -> PackedVector2Array:
	var none := PackedVector2Array()
	if marker.is_empty() or not (preview.is_house() or preview.kind in ["garden", "playground", "observatory"]): return none
	var end := Vector2.INF
	if marker.get("kind") == "walkway":
		end = marker.anchor
	elif marker.get("kind") == "house" and preview.kind == "garden":
		end = _gate_walkway_point(world, preview)
	if not end.is_finite(): return none
	var start := entrance_start(preview)
	var length := start.distance_to(end)
	if length < ENTRANCE_MIN or length > ENTRANCE_MAX: return none
	var path := PackedVector2Array([start, end])
	var walkways = world._walkways
	if not walkways.can_add(path) or walkways.crosses_lake(path) or world._deck_crosses_pond(path, "walk"): return none
	# A footpath already lying at the entrance is kept alone, so that the same entrance never gets a second one.
	# A move ignores the footpath its object is leaving: it starts at the same door and would block the new entrance.
	var skip := own_entrance_paths(world, world._feature_original)
	if walkways.near_walkway(start, 0.0, skip) or walkways.near_walkway(start.lerp(end, 0.35), 0.0, skip): return none
	if not _entrance_clear(world, start, end): return none
	# The short entrance path leaves through the gate; it must not cross the
	# fence of this yard or of any other yard on the way. The yard being moved
	# is left behind, so its old fence does not veto the replacement stem.
	if FigureWalks.path_crosses_yard_fence(path, preview): return none
	for feature in world._features:
		if feature == world._feature_original: continue
		if is_instance_valid(feature) and "kind" in feature and feature.kind in ["garden", "playground"] and FigureWalks.path_crosses_yard_fence(path, feature): return none
	return path


## The point of a footpath in front of a garden's gate beside a house: the garden's front edge is within reach of it,
## and the footpath lies on the garden's +y side, where the gate opens.
static func _gate_walkway_point(world, preview: Node2D) -> Vector2:
	var front: Vector2 = preview.to_global(Vector2(0, preview.placement_footprint().end.y))
	var point: Vector2 = world._walkways.nearest_point_on_paths(front, ENTRANCE_REACH)
	if not point.is_finite(): return Vector2.INF
	var forward: Vector2 = preview.to_global(Vector2(0, 1)) - preview.to_global(Vector2.ZERO)
	return point if (point - front).dot(forward) > 0.0 else Vector2.INF


## Water, roads, rails and other buildings stay clear of a new entrance footpath. Its end is already a footpath
## (a footpath beside a road lies OFFSET 40 px from the road's axis), so there only the road surface itself must stay clear.
static func _entrance_clear(world, start: Vector2, end: Vector2) -> bool:
	var mid := start.lerp(end, 0.5)
	if world._streams.near_water(end, 6.0) or world._roads.near_road(end, 0.0): return false
	for point in [start, mid]:
		if world._streams.near_water(point, 6.0) or world._roads.near_road(point, Walkways.WIDTH * 0.5): return false
	var axis := end - start
	var turn := -axis.angle()
	var half_length := axis.length() * 0.5
	var half_width := Walkways.WIDTH * 0.5
	var ribbon := _rect_obb(Transform2D(-turn, mid), Rect2(-half_length, -half_width, half_length * 2.0, half_width * 2.0))
	var rail_x := half_length + TRACK_MARGIN
	var rail_y := half_width + TRACK_MARGIN
	var rail_box := Rect2(start, Vector2.ZERO).expand(end).grow(maxf(rail_x, rail_y))
	for track in world._tracks:
		if track.curve == null: continue
		var has_xform: bool = track.global_transform != Transform2D.IDENTITY
		if not has_xform and track._has_baked_bounds and not track._baked_bounds.grow(TRACK_MARGIN).intersects(rail_box): continue
		var pts: PackedVector2Array = track.curve.get_baked_points()
		for i in pts.size() - 1:
			var p0: Vector2 = (track.to_global(pts[i]) - mid).rotated(turn)
			var p1: Vector2 = (track.to_global(pts[i + 1]) - mid).rotated(turn)
			if Walkways._segment_rect(p0, p1, rail_x, rail_y): return false
	for feature in world._features:
		# The object being moved still sits at its old place; its new entrance must not be blocked by it.
		if feature == world._feature_original or not feature.is_visible_in_tree(): continue
		var rect := Rect2()
		if feature.is_house() or feature.kind in ["garden", "playground", "observatory"]: rect = feature.placement_footprint()
		elif feature.kind in FeatureKinds.ROAD_BUILDINGS: rect = feature.BOUNDS
		else: continue
		var f_xform: Transform2D = feature.get_global_transform() if feature.is_inside_tree() else feature.transform
		if _obbs_overlap(ribbon, _rect_obb(f_xform, rect)): return false
	for station in world._all_stations():
		var s_xform: Transform2D = station.get_global_transform() if station.is_inside_tree() else station.transform
		if _obbs_overlap(ribbon, _rect_obb(s_xform, station.bounds_rect().grow(STATION_MARGIN))): return false
	return true


## Short two-point footpaths that start at the entrance of `feature` (keyed by their index), i.e. the ones laid by
## `entrance_walkway_path`. A longer footpath drawn by hand from the door is never counted, so it is never removed.
## A move of the object sheds these, so only a footpath at the current door counts, never a guess.
static func own_entrance_paths(world, feature) -> Dictionary:
	var found := {}
	if feature == null or not is_instance_valid(feature): return found
	if not (feature.is_house() or feature.kind in ["garden", "playground", "observatory"]): return found
	var start := entrance_start(feature)
	var paths: Array = world._walkways.paths
	for index in paths.size():
		var points: PackedVector2Array = paths[index]
		if points.size() == 2 and points[0].distance_to(start) < 1.0 and points[0].distance_to(points[1]) <= ENTRANCE_MAX: found[index] = true
	return found


## Footpaths that never block `feature` itself: its own entrance footpaths, which start inside the footprint. Turning a
## building leaves its entrance footpath where it was laid, and footpaths block an observatory's turn, so its magnet-laid
## footpath is also known by its exact shape around the centre, which a turn keeps: straight outward from the door's
## distance to the magnet's distance of the footpath it faces. Only for blocking: nothing may be removed by this match.
static func unblocking_entrance_paths(world, feature) -> Dictionary:
	var found := own_entrance_paths(world, feature)
	if feature == null or not is_instance_valid(feature) or feature.kind != "observatory": return found
	var center: Vector2 = feature.to_global(Vector2.ZERO)
	var inner := entrance_start(feature).distance_to(center)
	var outer: float = Walkways.WIDTH * 0.5 + feature.placement_footprint().end.y + GAP
	var paths: Array = world._walkways.paths
	for index in paths.size():
		var points: PackedVector2Array = paths[index]
		if points.size() != 2: continue
		var outward := (points[0] - center).normalized()
		if points[0].distance_to(center + outward * inner) < 1.0 and points[1].distance_to(center + outward * outer) < 1.0: found[index] = true
	return found


## Gentle snap indicator at the road/walkway edge pointing toward the door.
static func draw_magnet_hint(canvas: CanvasItem, marker: Dictionary, unit: float) -> void:
	if marker.is_empty(): return
	var edge: Vector2 = marker.edge
	var door: Vector2 = marker.door
	var tangent: Vector2 = marker.tangent
	var ink := Color("c48a32")
	var fill := Color(1.0, 0.95, 0.78, 0.85)
	canvas.draw_line(edge, door, Color(ink, 0.45), 1.8 * unit, true)
	canvas.draw_line(edge - tangent * 10.0 * unit, edge + tangent * 10.0 * unit, Color(ink, 0.75), 2.5 * unit, true)
	canvas.draw_circle(edge, 5.5 * unit, fill)
	canvas.draw_arc(edge, 5.5 * unit, 0.0, TAU, 24, ink, 2.0 * unit, true)
