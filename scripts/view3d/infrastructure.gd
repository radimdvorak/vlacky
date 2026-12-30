extends RefCounted
const RoadKind := preload("res://scripts/road_kind.gd")
## Derived presentation heights. Never changes routes or 2D simulation data.
const CrossingGeometry := preload("res://scripts/crossing_geometry.gd")
const BridgeProfile := preload("res://scripts/bridge_profile.gd")
const RoadLift := preload("res://scripts/road_lift.gd")
const RoadSurface := preload("res://scripts/view3d/road_surface.gd")
const Network := preload("res://scripts/road_network.gd")
const PondArt := preload("res://scripts/pond_art.gd")
const RAIL_HEIGHT := 2.1
const ROAD_HEIGHT := 0.35
const RAIL_RAMP := 260.0
const ROAD_RAMP := 70.0
const OPEN_WIDTH := 0.85
const OPEN_HEIGHT := 1.65
const PIER_ROAD_CLEAR := 42.0
const PIER_WALKWAY_CLEAR := 30.0
const PIER_TRACK_CLEAR := 44.0
## Only the short piece of the bridge's own rail/road at the pier is ignored;
## another arm of a loop crossing below is still checked. It must cover the
## clear radius plus one indexed segment, or a neighbouring own segment trips it.
const PIER_LOCAL_CLEAR := 68.0
## Rail and road segments are indexed at this step for track ends, piers,
## contacts and the surfaces under a bridge; one long road chord cannot hide
## a distant part of itself under a pier.
const RAIL_INDEX_STEP := 24.0
## Spacing of the height samples along a road or rail. The asphalt, the ballast
## bed, the embankments under them and what lies on the asphalt share it: another
## spacing gives other chords, which cross at the foot and crest of a steep ramp.
const SURFACE_STEP := 10.0
const ROAD_INDEX_STEP := RoadLift.INDEX_STEP
## Longest stretch of the search for road contacts in one go during a build in slices, in us.
const CONTACT_SLICE := 2000
## Path indexes stay bounded on huge saved worlds. When an index is truncated,
## no pier is placed and an uncertain bridge keeps the conservative height.
const MAX_INDEX_SEGMENTS := 20000
const MAX_INDEX_ENTRIES := 240000
const MAX_PIER_CHECKS := 4096
const MAX_BASE_CHECKS := 4096
const MAX_CONNECT_CHECKS := RoadLift.MAX_CONTACT_CHECKS
const MAX_BRIDGE_BASE := 4.5
## Half the wheelbase in map units, measured on the rendered models: the
## wagon's wheels 0.72 x 0.5 (18), the locomotive's -0.34..0.32 (16.5), the
## car's 0.576 x 0.4 (11.5) and the bus's 1.16 x 0.32 (18.56).
const RAIL_AXLE_HALF := {"wagon": 18.0, "locomotive": 16.5}
const ROAD_AXLE_HALF := {"car": 11.5, "bus": 18.56, RoadKind.TRUCK: 18.56}
const DEPOT_LENGTH := BridgeProfile.SHED_LENGTH
## Asphalt half width of a road plus a margin an earth slope keeps clear.
const EMBANKMENT_ROAD_CLEAR := 29.0
## A road piece this short that cannot be proven high counts as low.
const EMBANKMENT_LOW_PIECE := 0.05
## Grid cell of the plans that cut embankments, in map units.
const EMBANKMENT_COVER_CELL := 128.0
var view
var geometry
var tracks: Dictionary = {}
var road_curves: Array[Curve2D] = []
var rail_spans: Dictionary = {}
var road_spans: Dictionary = {}
var supports: Dictionary = {}
var crossings: Array = []
var road_levels: Dictionary = {}
var road_supports: Dictionary = {}
var road_junctions: Dictionary = {}
var gates: Dictionary = {}
var bridge_count := 0
var tunnel_count := 0
var road_pier_count := 0
var road_contact_checks := 0
var _boxes: Dictionary = {}
# [post, arm] meshes shared by every crossing gate of one build.
var _gate_meshes: Array = []
# Height profiles sampled every PROFILE_STEP units for moving vehicles; the
# smooth ramps span tens of units, so interpolation matches them closely.
const PROFILE_STEP := 2.0
var _profiles: Dictionary = {}
var _polylines: Dictionary = {}
# Roads with a level crossing are evaluated exactly; a uniform cached profile
# cannot represent the tight step at a deck edge.
var _road_exact: Dictionary = {}
# Per-road values road_height() recomputes identically on every call: the
# curve length and closed flag, and per level crossing the span relations
# that do not depend on the sampled offset. Built at the end of configure(),
# when spans, levels and supports are final; cleared with them.
var _road_lengths: PackedFloat32Array = []
var _road_closed_flags: Array[bool] = []
var _road_calc: Dictionary = {}
var _road_calc_ready := false
# Segment indexes of every rail, road and footpath, shared by track ends, piers,
# road contacts and the surfaces under a bridge. Rebuilt with the world; never
# stored or simulated.
var _rail_segments: Array = []
var _rail_buckets: Dictionary = {}
var _rail_index_complete := true
var _road_segments: Array = []
var _road_buckets: Dictionary = {}
var _road_index_complete := true
var _walkway_segments: Array = []
var _walkway_buckets: Dictionary = {}
var _walkway_index_complete := true
var _surfaces: Dictionary = {}
var _surfaces_complete := true
var _pond_footings: Array = []
var _rail_features: Array = []
var _rail_fallbacks: Array = []
var _mid_joins: Dictionary = {}
var configure_cache_hits := 0
var configure_cache_misses := 0
var _configure_signature: Array = []

## Everything configure() reads, with no live value kept by reference: every
## geometry read creates new arrays and track objects, so only their values count.
static func _configure_key(data, active_crossings: Array) -> Array:
	var track_shapes: Array = []
	for track in data.tracks:
		track_shapes.append([track.id, track.transform, track.closed, track.curve.get_baked_points().duplicate()])
	var roads: Array = []
	for path in data.roads: roads.append(path.duplicate())
	var walkways: Array = []
	for path in data.walkways: walkways.append(path.duplicate())
	var lakes: Array = []
	for lake in data.lakes: lakes.append(lake.duplicate())
	var road_bridges: Array = []
	for span in data.road_bridges: road_bridges.append([span.road, span.interval])
	var bridge_features: Array = []
	for feature in data.features:
		if feature.kind != "bridge": continue
		bridge_features.append([feature.track_id, feature.offset, feature.half_length])
	# An engine shed shapes the stream ramp of its track end.
	var depots: Array = []
	for feature in data.features:
		if feature.kind == "depot": depots.append(feature.transform)
	var crossing_values: Array = []
	for crossing in active_crossings:
		# The gate id and its arm direction only matter to build(), which always
		# reads the current crossings; they must not force a height recompute.
		crossing_values.append([crossing.transform, crossing.track_id,
			crossing.offset, crossing.road_origin])
	return [track_shapes, roads, walkways, lakes, data.streams.duplicate(), data.pools.duplicate(), road_bridges, bridge_features, crossing_values, depots]

func clear_cache() -> void:
	_configure_signature.clear()

func configure(renderer, data, active_crossings: Array) -> void:
	_polylines.clear()
	var sig := _configure_key(data, active_crossings)
	if not _configure_signature.is_empty() and sig == _configure_signature:
		# Rail, road and water structures are unchanged; only the landscape or
		# buildings moved. Refresh the live references and the per-build profiles.
		configure_cache_hits += 1
		view = renderer
		geometry = data
		crossings = active_crossings
		tracks.clear()
		for track in data.tracks: tracks[track.id] = track
		_profiles.clear()
		return
	configure_cache_misses += 1
	view = renderer
	geometry = data
	tracks.clear()
	road_curves.clear()
	rail_spans.clear()
	road_spans.clear()
	supports.clear()
	road_levels.clear()
	road_supports.clear()
	road_junctions.clear()
	_profiles.clear()
	_road_exact.clear()
	_road_lengths.clear()
	_road_closed_flags.clear()
	_road_calc.clear()
	_road_calc_ready = false
	crossings = active_crossings
	for track in data.tracks: tracks[track.id] = track
	for path in data.roads:
		var curve := Curve2D.new()
		for p in path: curve.add_point(p)
		road_curves.append(curve)
	# Tracks and curves are complete from here on, so a height asked for between two
	# slices is at worst flat, never an error.
	_index_rails()
	_index_mid_joins()
	await _rest()
	_index_roads()
	await _rest()
	_index_walkways()
	_surfaces = BridgeProfile.surfaces()
	_pond_footings.clear()
	for centre in data.pools:
		var bank := PondArt.outline(PondArt.StreamNetwork.pool_course(centre, data.streams), PondArt.BANK_GROW)
		if not bank.is_empty(): _pond_footings.append_array(Geometry2D.offset_polygon(bank, 18.0))
	for path in data.walkways: BridgeProfile.add_path(_surfaces, "walkways", path)
	for path in data.roads: BridgeProfile.add_path(_surfaces, "roads", path)
	for lake in data.lakes: BridgeProfile.add_path(_surfaces, "lakes", lake)
	for path in data.streams: BridgeProfile.add_path(_surfaces, "streams", path)
	BridgeProfile.use_rails(_surfaces, _rail_segments, _rail_buckets)
	_surfaces_complete = _rail_index_complete and _road_index_complete and _walkway_index_complete
	_surfaces["complete"] = _surfaces_complete
	_rail_features.clear()
	_rail_fallbacks.clear()
	for feature in data.features:
		if feature.kind != "bridge" or not tracks.has(feature.track_id): continue
		var record := {"track_id": feature.track_id, "offset": feature.offset, "half": feature.half_length}
		if _rail_features.size() < BridgeProfile.MAX_PROFILE_BRIDGES:
			_rail_features.append(record)
		else:
			_rail_fallbacks.append(record)
	_index_road_levels()
	var road_profiles := 0
	for span in data.road_bridges:
		if not road_spans.has(span.road): road_spans[span.road] = []
		if road_profiles < BridgeProfile.MAX_PROFILE_BRIDGES:
			road_profiles += 1
			road_spans[span.road].append(_road_span(span))
		else:
			# Beyond the profile budget a road bridge stays at the safe lake
			# height; missing a mast clearance would be worse than a tall ramp.
			road_spans[span.road].append({"center": (span.interval.x + span.interval.y) * 0.5,
				"half": (span.interval.y - span.interval.x) * 0.5,
				"height": BridgeProfile.ROAD_LAKE_HEIGHT,
				"ramp": BridgeProfile.ROAD_LAKE_HEIGHT * BridgeProfile.RAMP_PER_HEIGHT, "lake": true})
	for id in road_curves.size():
		if not road_levels.get(id, []).is_empty(): _road_exact[id] = true
	# Road supports and junctions settle first, then the rail decks can clear an
	# already raised road. Rail-over-rail bases get three bounded iterations.
	await _rest()
	await _connect_roads()
	await _rest()
	for iteration in 3:
		_build_rail_spans()
		supports.clear()
		_connect_ends()
	_build_road_calc()
	_configure_signature = sig

## Hands the thread back during a build in slices; without a view, or outside such a
## build, configure() stays synchronous.
func _rest() -> void:
	if view is Node and view.has_method("yield_if_due"): await view.yield_if_due()


func _build_rail_spans() -> void:
	var next: Dictionary = {}
	for feature in _rail_features:
		var id: int = feature.track_id
		if not next.has(id): next[id] = []
		next[id].append(_rail_span(id, feature.offset, feature.half))
	for feature in _rail_fallbacks:
		var id: int = feature.track_id
		if not next.has(id): next[id] = []
		# The old full bridge is the safe fallback for a pathological count.
		next[id].append({"center": feature.offset, "half": feature.half,
			"height": RAIL_HEIGHT, "ramp": RAIL_RAMP, "under": BridgeProfile.Under.RAIL, "lake": false})
	rail_spans = next

## A rail span takes the height of the highest surface under its whole deck and
## shortens naturally into a tight space. The minimum keeps boats and buses out
## of the deck even when an open end or a level crossing leaves almost no ramp.
## A surface that is itself raised (a lake road bridge, another rail bridge)
## adds its height, so the deck clears it rather than the bare meadow.
func _rail_span(id: int, center: float, half: float) -> Dictionary:
	var track = tracks[id]
	var length: float = track.length()
	var closed: bool = track.closed
	var sampler := func(offset: float) -> Vector2: return sample(id, offset).origin
	var points := BridgeProfile.sample_span(sampler, length, closed, center, half)
	_surfaces["work"] = 0
	_surfaces["complete"] = _surfaces_complete
	var survey := BridgeProfile.rail_survey(_surfaces, points, id, center, half, length, closed)
	var target := BridgeProfile.meadow_rail_target(survey.stream)
	var minimum := BridgeProfile.meadow_rail_minimum(survey.stream)
	var under := BridgeProfile.Under.MEADOW
	var base_seen := 0.0
	if survey.road:
		var road_base := _road_base_under(points)
		base_seen = maxf(base_seen, road_base)
		if road_base + BridgeProfile.RAIL_TARGET[BridgeProfile.Under.ROAD] > target:
			target = road_base + BridgeProfile.RAIL_TARGET[BridgeProfile.Under.ROAD]
			under = BridgeProfile.Under.ROAD
		minimum = maxf(minimum, road_base + BridgeProfile.RAIL_MINIMUM[BridgeProfile.Under.ROAD])
	if survey.rail:
		var current := 0.0
		for span in rail_spans.get(id, []):
			if absf(float(span.center) - center) <= 0.01 and absf(float(span.half) - half) <= 0.01:
				current = float(span.height)
				break
		var rail_base := _rail_base_under(points, id, center, half, length, closed, current)
		base_seen = maxf(base_seen, rail_base)
		var need := rail_base + BridgeProfile.RAIL_TARGET[BridgeProfile.Under.RAIL]
		if need > target:
			target = need
			under = BridgeProfile.Under.RAIL
		minimum = maxf(minimum, rail_base + BridgeProfile.RAIL_MINIMUM[BridgeProfile.Under.RAIL])
	if survey.lake:
		var need := float(BridgeProfile.RAIL_TARGET[BridgeProfile.Under.LAKE])
		if need > target:
			target = need
			under = BridgeProfile.Under.LAKE
		minimum = maxf(minimum, BridgeProfile.RAIL_MINIMUM[BridgeProfile.Under.LAKE])
	if survey.walkway:
		var need := float(BridgeProfile.RAIL_TARGET[BridgeProfile.Under.WALKWAY])
		if need > target:
			target = need
			under = BridgeProfile.Under.WALKWAY
		minimum = maxf(minimum, BridgeProfile.RAIL_MINIMUM[BridgeProfile.Under.WALKWAY])
	if not survey.complete:
		# A truncated scan keeps the highest base found and every already known
		# raised road/rail deck plus the full rail clearance; it never degrades
		# to the bare meadow.
		base_seen = maxf(base_seen, _max_known_base(id, center, half))
		target = maxf(target, base_seen + BridgeProfile.RAIL_TARGET[BridgeProfile.Under.RAIL])
		minimum = maxf(minimum, base_seen + BridgeProfile.RAIL_MINIMUM[BridgeProfile.Under.RAIL])
		under = BridgeProfile.Under.RAIL
	target = clampf(target, 0.0, MAX_BRIDGE_BASE + BridgeProfile.RAIL_TARGET[BridgeProfile.Under.RAIL])
	minimum = clampf(minimum, 0.0, target)
	var profile := BridgeProfile.rail_profile_for(target, minimum,
		BridgeProfile.rail_available(length, closed, center, half, crossings, id), under, base_seen,
		BridgeProfile.stream_rail_ramp(survey, under))
	var result := {"center": center, "half": half, "height": profile.height,
		"ramp": profile.ramp, "under": under, "lake": bool(survey.lake) or not survey.complete,
		"stream": profile.stream}
	if profile.stream:
		var levels: Array = []
		for crossing in crossings:
			if crossing.track_id == id: levels.append(float(crossing.offset))
		var sheds: Array = [false, false]
		var joins: Array = [false, false]
		if not closed:
			for i in 2:
				sheds[i] = _depot_at(sample(id, 0.0 if i == 0 else length).origin)
				joins[i] = _mid_joined(id, i == 0)
		BridgeProfile.ground_rail_span(result, levels, length, closed, sheds, joins)
	return result


## Open track ends that join another track away from its ends (a switch), as
## track id -> [start joined, end joined]. Track ids are 64-bit instance ids and
## stay integer keys; a float vector would merge neighbouring ids.
func _index_mid_joins() -> void:
	_mid_joins.clear()
	for track in tracks.values():
		if track.closed: continue
		for index in 2:
			var p: Vector2 = sample(track.id, 0.0 if index == 0 else track.length()).origin
			var seen := {track.id: true}
			for cell in _query_cells(Rect2(p, Vector2.ZERO).grow(BridgeProfile.JOIN_SEARCH)):
				for id in _rail_buckets.get(cell, []):
					var other_id: int = _rail_segments[id].track_id
					if seen.has(other_id): continue
					seen[other_id] = true
					var other = tracks[other_id]
					if BridgeProfile.end_joins_mid(p, other.curve, other.transform, other.closed):
						if not _mid_joins.has(track.id): _mid_joins[track.id] = [false, false]
						_mid_joins[track.id][index] = true


func _mid_joined(id: int, start: bool) -> bool:
	return bool(_mid_joins.get(id, [false, false])[0 if start else 1])


func _depot_at(point: Vector2) -> bool:
	for feature in geometry.features:
		if feature.kind == "depot" and feature.transform.origin.distance_to(point) < 4.0: return true
	return false


## A road deck over water clears the folded rig of a stream boat or the full lake mast.
func _road_span(span: Dictionary) -> Dictionary:
	var id: int = span.road
	var curve: Curve2D = road_curves[id]
	var closed: bool = curve.get_point_position(0).is_equal_approx(curve.get_point_position(curve.point_count - 1))
	var length := curve.get_baked_length()
	var center: float = (span.interval.x + span.interval.y) * 0.5
	var half: float = (span.interval.y - span.interval.x) * 0.5
	var sampler := func(offset: float) -> Vector2: return curve.sample_baked(offset)
	var points := BridgeProfile.sample_span(sampler, length, closed, center, half)
	_surfaces["work"] = 0
	_surfaces["complete"] = _surfaces_complete
	var over_lake := BridgeProfile.in_lake(_surfaces, points, BridgeProfile.ROAD_HALF)
	var over_stream := not over_lake and BridgeProfile.path_under(_surfaces, "streams", points, BridgeProfile.ROAD_STREAM_REACH)
	if not bool(_surfaces["complete"]): over_lake = true
	var profile := BridgeProfile.road_profile(over_lake,
		BridgeProfile.road_available(length, closed, center, half, road_levels.get(id, [])), over_stream)
	var result := {"center": center, "half": half, "height": profile.height,
		"ramp": profile.ramp, "lake": over_lake, "stream": profile.stream}
	if profile.stream:
		BridgeProfile.ground_road_span(result, road_levels.get(id, []), center, half, length, closed)
	return result

## The highest road deck crossing below a rail deck. `road_height` already has
## the lake lift, its supports and the level-crossing easing.
func _road_base_under(points: PackedVector2Array) -> float:
	if _road_index_complete == false: return MAX_BRIDGE_BASE
	var box := BridgeProfile.bounds(points).grow(BridgeProfile.ROAD_REACH)
	if _too_many_cells(box): return MAX_BRIDGE_BASE
	var budget := [0]
	var best := 0.0
	var seen := {}
	for cell in _query_cells(box):
		for id in _road_buckets.get(cell, []):
			if seen.has(id): continue
			seen[id] = true
			var segment: Dictionary = _road_segments[id]
			var near := _near_deck(points, segment.a, segment.b, BridgeProfile.ROAD_REACH, budget)
			if near < 0: return MAX_BRIDGE_BASE
			if near == 0: continue
			var closest_offset := float(segment.offset) + float(segment.length) * 0.5
			var closest_distance := INF
			for point in points:
				budget[0] = int(budget[0]) + 1
				if int(budget[0]) > MAX_BASE_CHECKS: return MAX_BRIDGE_BASE
				var closest := Geometry2D.get_closest_point_to_segment(point, segment.a, segment.b)
				var distance := closest.distance_to(point)
				if distance < closest_distance:
					closest_distance = distance
					closest_offset = float(segment.offset) + segment.a.distance_to(closest)
			best = maxf(best, road_height(int(segment.road), closest_offset))
	return best

## The highest rail deck crossing below another rail. The bridge's own span is
## left out, so a loop passing under itself does not lift the deck by itself.
func _rail_base_under(points: PackedVector2Array, exclude_track: int, center: float,
		half: float, length: float, closed: bool, current := 0.0) -> float:
	if _rail_index_complete == false: return MAX_BRIDGE_BASE
	var box := BridgeProfile.bounds(points).grow(BridgeProfile.TRACK_REACH)
	if _too_many_cells(box): return MAX_BRIDGE_BASE
	var budget := [0]
	var best := 0.0
	var seen := {}
	for cell in _query_cells(box):
		for id in _rail_buckets.get(cell, []):
			if seen.has(id): continue
			seen[id] = true
			var segment: Dictionary = _rail_segments[id]
			var same := int(segment.track_id) == exclude_track
			if same and _distance(float(segment.offset), center, length, closed) <= half + BridgeProfile.SELF_CLEARANCE:
				continue
			var near := _near_deck(points, segment.a, segment.b, BridgeProfile.TRACK_REACH, budget)
			if near < 0: return MAX_BRIDGE_BASE
			if near == 0: continue
			var base := _rail_height_without(exclude_track, float(segment.offset), center, half) if same \
				else rail_height(int(segment.track_id), float(segment.offset))
			if base > best:
				if current > 0.01 and base > current - 0.01:
					if absf(base - current) > 0.01: continue
					# Two equal crossing decks: only the deterministic lower one
					# is used as a base, so neither bridge lifts the other forever.
					if same:
						if float(segment.offset) >= center: continue
					elif int(segment.track_id) >= exclude_track:
						continue
				best = base
	return best

## Conservative base for a truncated survey: the highest raised road or rail
## deck already known, excluding the deck currently being planned.
func _max_known_base(exclude_track: int, center: float, half: float) -> float:
	var best := 0.0
	for id in road_spans:
		for span in road_spans[id]:
			best = maxf(best, float(span.height))
	for id in rail_spans:
		for span in rail_spans[id]:
			if int(id) == exclude_track and absf(float(span.center) - center) <= 0.01 and absf(float(span.half) - half) <= 0.01:
				continue
			best = maxf(best, float(span.height))
	for id in road_supports:
		for support in road_supports[id]:
			best = maxf(best, float(support.height))
	for id in supports:
		if int(id) == exclude_track: continue
		for support in supports[id]:
			best = maxf(best, float(support.height))
	return minf(best, MAX_BRIDGE_BASE)


func _rail_height_without(id: int, offset: float, center: float, half: float) -> float:
	var track = tracks[id]
	var spans: Array = []
	for span in rail_spans.get(id, []):
		if absf(float(span.center) - center) <= 0.01 and absf(float(span.half) - half) <= 0.01: continue
		spans.append(span)
	var height := BridgeProfile.span_height(spans, offset, track.length(), track.closed)
	for support in supports.get(id, []):
		var d := _distance(offset, support.offset, track.length(), track.closed)
		height = maxf(height, support.height * (1 - smoothstep(0, RAIL_RAMP, d)))
	return height

## 1 when a deck point touches the segment, 0 when clear, -1 when the budget ran
## out: a truncated search must never silently count as clear.
func _near_deck(points: PackedVector2Array, a: Vector2, b: Vector2, reach: float,
		budget: Array) -> int:
	var squared := reach * reach
	for point in points:
		budget[0] = int(budget[0]) + 1
		if int(budget[0]) > MAX_BASE_CHECKS: return -1
		if Geometry2D.get_closest_point_to_segment(point, a, b).distance_squared_to(point) <= squared:
			return 1
	return 0

func _too_many_cells(box: Rect2) -> bool:
	var low := Vector2i((box.position / 128).floor())
	var high := Vector2i((box.end / 128).floor())
	return (high.x - low.x + 1) * (high.y - low.y + 1) > BridgeProfile.MAX_QUERY_CELLS


func _query_cells(box: Rect2) -> Array:
	var cells: Array = []
	var low := Vector2i((box.position / 128).floor())
	var high := Vector2i((box.end / 128).floor())
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			cells.append(Vector2i(x, y))
			if cells.size() >= BridgeProfile.MAX_QUERY_CELLS: return cells
	return cells

## Every rail as 24-unit segments in 128-unit cells. Extreme saved tracks stay
## bounded: this is the same walk the old end matching did, now reused for piers
## and for the surfaces under a bridge.
func _index_rails() -> void:
	_rail_segments.clear()
	_rail_buckets.clear()
	_rail_index_complete = true
	var entries := 0
	for track in tracks.values():
		var length: float = track.length()
		var steps := maxi(1, ceili(length / RAIL_INDEX_STEP))
		for i in steps:
			if _rail_segments.size() >= MAX_INDEX_SEGMENTS:
				_rail_index_complete = false
				return
			var a_offset: float = length * i / steps
			var b_offset: float = length * (i + 1) / steps
			var a: Vector2 = sample(track.id, a_offset).origin
			var b: Vector2 = sample(track.id, b_offset).origin
			var segment := _rail_segments.size()
			_rail_segments.append({"track_id": track.id, "offset": a_offset, "a": a, "b": b})
			for cell in Network.cells(a, b):
				if not _rail_buckets.has(cell): _rail_buckets[cell] = []
				_rail_buckets[cell].append(segment)
				entries += 1
				if entries > MAX_INDEX_ENTRIES:
					_rail_index_complete = false
					return

## Roads and footpaths in the same bounded cells, so piers and road contacts
## never walk every stroke of an extreme saved world.
func _index_roads() -> void:
	var found := RoadLift.index(geometry.roads)
	_road_segments.assign(found.segments)
	_road_buckets = found.buckets
	_road_index_complete = found.complete

func _index_walkways() -> void:
	_walkway_segments.clear()
	_walkway_buckets.clear()
	_walkway_index_complete = true
	var entries := 0
	for id in geometry.walkways.size():
		var points: PackedVector2Array = geometry.walkways[id]
		if points.size() < 2: continue
		for i in range(1, points.size()):
			if _walkway_segments.size() >= MAX_INDEX_SEGMENTS:
				_walkway_index_complete = false
				return
			var a: Vector2 = points[i - 1]
			var b: Vector2 = points[i]
			if a.distance_to(b) < 0.001: continue
			var segment := _walkway_segments.size()
			_walkway_segments.append({"path": id, "a": a, "b": b})
			for cell in Network.cells(a, b):
				if not _walkway_buckets.has(cell): _walkway_buckets[cell] = []
				_walkway_buckets[cell].append(segment)
				entries += 1
				if entries > MAX_INDEX_ENTRIES:
					_walkway_index_complete = false
					return

func _distance(a: float, b: float, length: float, closed: bool) -> float:
	return absf(fposmod(a - b + length * 0.5, length) - length * 0.5) if closed else absf(a - b)

func _envelope(at: float, spans: Array, length: float, closed: bool) -> float:
	return BridgeProfile.span_height(spans, at, length, closed)

## Everything rail_height() reads, in a form a cache can compare exactly. The crossing
## objects are recreated by every geometry read, so only their values are kept.
func rail_signature() -> Array:
	var track_shapes: Array = []
	for id in tracks:
		var track = tracks[id]
		track_shapes.append([id, track.length(), track.closed])
	track_shapes.sort_custom(func(a, b): return a[0] < b[0])
	var crossing_values: Array = []
	for crossing in crossings: crossing_values.append([crossing.track_id, crossing.offset])
	return [track_shapes, rail_spans.duplicate(true), supports.duplicate(true), crossing_values]

func rail_height(id: int, offset: float) -> float:
	if not tracks.has(id): return 0
	var track = tracks[id]
	var length: float = track.length()
	var deck := _envelope(offset, rail_spans.get(id, []), length, track.closed)
	var lifted := 0.0
	for support in supports.get(id, []):
		var d := _distance(offset, support.offset, length, track.closed)
		lifted = maxf(lifted, support.height * (1 - smoothstep(0, RAIL_RAMP, d)))
	# A real level crossing remains at road level even near a bridge approach.
	# The easing starts only outside the deck: its full height, including the
	# safe minimum, must survive to the deck edge. A ramp that already ends
	# before the crossing, or was shortened toward it, is not eased again, so
	# two descents never multiply into a steeper one.
	for crossing in crossings:
		if crossing.track_id != id: continue
		var gap := INF
		var reach := INF
		var covered := false
		var shortened := false
		for span in rail_spans.get(id, []):
			var d_center := _distance(span.center, crossing.offset, length, track.closed)
			if d_center <= span.half:
				covered = true
				break
			var room: float = d_center - span.half
			var delta := float(crossing.offset) - float(span.center)
			if track.closed: delta = wrapf(delta, -length * 0.5, length * 0.5)
			var before := delta < 0.0
			var side := "ramp_before" if before else "ramp_after"
			if span.has(side) and room < float(span.ramp) + BridgeProfile.LEVEL_MARGIN:
				shortened = true
				continue
			gap = minf(gap, room)
			if room < BridgeProfile.side_ramp(span, before) + BridgeProfile.LEVEL_MARGIN or \
					BridgeProfile.flat_end(span, before, length, track.closed):
				reach = minf(reach, room)
		if covered or (shortened and not is_finite(gap)): continue
		var d := _distance(offset, crossing.offset, length, track.closed)
		var edge := minf(RAIL_RAMP, reach)
		if is_finite(reach) and edge > 0.0 and d < edge:
			deck *= smoothstep(minf(20.0, edge - 0.001), edge, d)
		var support_edge := minf(RAIL_RAMP, gap)
		if support_edge > 0.0 and d < support_edge:
			lifted *= smoothstep(minf(20.0, support_edge - 0.001), support_edge, d)
	return maxf(deck, lifted)

## The offset-independent part of road_height(): curve length and closed
## flag, support reach, and per level crossing the span relations (nearest
## deck edge, deck edge distance, deck coverage, eased support radius).
## This runs once per configure(), after spans, levels and supports settle,
## so every later road_height() call reuses the identical values.
func _build_road_calc() -> void:
	_road_lengths.resize(road_curves.size())
	_road_closed_flags.resize(road_curves.size())
	_road_calc.clear()
	for id in road_curves.size():
		var curve := road_curves[id]
		var closed := curve.point_count > 0 and curve.get_point_position(0).is_equal_approx(curve.get_point_position(curve.point_count - 1))
		var length := curve.get_baked_length() if curve.point_count > 0 else 0.0
		_road_closed_flags[id] = closed
		_road_lengths[id] = length
		var reach := ROAD_RAMP
		for support in road_supports.get(id, []):
			reach = maxf(reach, support.get("ramp", ROAD_RAMP))
		var entries: Array = []
		for crossing in road_levels.get(id, []):
			var deck_edge := INF
			var nearest := INF
			var covered := false
			for span in road_spans.get(id, []):
				var d_center := _distance(span.center, crossing.offset, length, closed)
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
			var support_radius := reach if not is_finite(nearest) else clampf(nearest - float(crossing.half), 0.0, reach)
			entries.append({"offset": float(crossing.offset), "half": float(crossing.half), "nearest": nearest, "deck_edge": deck_edge, "covered": covered, "support_radius": support_radius})
		if not entries.is_empty(): _road_calc[id] = entries
	_road_calc_ready = true


func road_height(id: int, offset: float) -> float:
	if id < 0 or id >= road_curves.size(): return 0
	var length: float
	var closed: bool
	if _road_calc_ready:
		length = _road_lengths[id]
		closed = _road_closed_flags[id]
	else:
		var curve := road_curves[id]
		closed = curve.get_point_position(0).is_equal_approx(curve.get_point_position(curve.point_count - 1))
		length = curve.get_baked_length()
	var deck := _envelope(offset, road_spans.get(id, []), length, closed)
	var lifted := 0.0
	var support_reach := ROAD_RAMP
	for support in road_supports.get(id, []):
		var support_ramp: float = support.get("ramp", ROAD_RAMP)
		support_reach = maxf(support_reach, support_ramp)
		lifted = maxf(lifted, support.height * (1 - smoothstep(0, support_ramp, _distance(offset, support.offset, length, closed))))
	if _road_calc_ready:
		for crossing in _road_calc.get(id, []):
			if crossing.covered: continue
			var d := _distance(offset, crossing.offset, length, closed)
			var support_radius: float = crossing.support_radius
			if support_radius > 0.0 and d < crossing.half + support_radius:
				lifted *= smoothstep(crossing.half, crossing.half + support_radius, d)
			elif support_radius <= 0.0 and d < crossing.nearest:
				lifted = 0.0
			if not is_finite(crossing.deck_edge): continue
			var room: float = crossing.deck_edge - crossing.half
			if room <= 0.0:
				if d < crossing.deck_edge:
					deck = 0.0
				continue
			var radius := minf(ROAD_RAMP, room)
			if d >= crossing.half + radius: continue
			deck *= smoothstep(crossing.half, crossing.half + radius, d)
		return maxf(deck, lifted)
	return RoadLift.height(offset, road_spans.get(id, []), road_supports.get(id, []), road_levels.get(id, []), length, closed)


## Sample offsets along a rail with explicit breaks at every deck edge, so a
## sampled deck never cuts a corner off its own span.
func rail_offsets(id: int, step: float) -> PackedFloat32Array:
	var track = tracks[id]
	var length: float = track.length()
	var breaks: Array = [0.0, length]
	for span in rail_spans.get(id, []):
		for value in [float(span.center) - float(span.half), float(span.center) + float(span.half)]:
			breaks.append(fposmod(value, length) if track.closed else clampf(value, 0.0, length))
	breaks.sort()
	var result := PackedFloat32Array()
	for i in breaks.size() - 1:
		var a: float = breaks[i]
		var b: float = breaks[i + 1]
		if b - a < 0.01: continue
		var steps := maxi(1, ceili((b - a) / step))
		for k in steps: result.append(lerpf(a, b, float(k) / steps))
	result.append(length)
	return result


## How far a raised junction at `offset` eases down (RoadLift.support_ramp).
func road_support_ramp(id: int, offset: float) -> float:
	return RoadLift.support_ramp(offset, road_spans.get(id, []), road_supports.get(id, []),
		road_curves[id].get_baked_length(), _road_closed(id))

## Sample offsets for a road strip, bank or profile. Bridge edges and level
## crossing edges are explicit breaks, so a tight crossing is not interpolated
## across a ten-unit grid cell. The gaps keep the requested maximum step.
func road_offsets(id: int, step: float) -> PackedFloat32Array:
	var curve := road_curves[id]
	var length := curve.get_baked_length()
	var closed := _road_closed(id)
	var breaks: Array = [0.0, length]
	for span in road_spans.get(id, []):
		for value in [span.center, float(span.center) - float(span.half), float(span.center) + float(span.half)]:
			breaks.append(fposmod(float(value), length) if closed else clampf(float(value), 0.0, length))
	for level in road_levels.get(id, []):
		for value in [level.offset, float(level.offset) - float(level.half), float(level.offset) + float(level.half)]:
			breaks.append(fposmod(float(value), length) if closed else clampf(float(value), 0.0, length))
	breaks.sort()
	var unique: Array = []
	for value in breaks:
		if unique.is_empty() or absf(float(value) - float(unique[-1])) > 0.01:
			unique.append(float(value))
	if unique.is_empty() or float(unique[0]) > 0.01: unique.push_front(0.0)
	if float(unique[-1]) < length - 0.01: unique.append(length)
	var result := PackedFloat32Array()
	for i in unique.size() - 1:
		var a: float = unique[i]
		var b: float = unique[i + 1]
		result.append(a)
		var at := a + step
		while at < b - 0.001:
			result.append(at)
			at += step
	result.append(length)
	# Far along a long road, two offsets may become one 32-bit float.
	var distinct := PackedFloat32Array()
	for value in result:
		if distinct.is_empty() or value > distinct[-1]: distinct.append(value)
	return distinct


## How many equal steps a rail of `length` is sampled in.
static func rail_steps(length: float) -> int:
	return maxi(1, ceili(length / SURFACE_STEP))

## A road as its asphalt is built: {"offsets", "points", "heights"}. Built once
## per rebuild.
func road_polyline(id: int) -> Dictionary:
	if _polylines.has(id): return _polylines[id]
	var curve := road_curves[id]
	var offsets := road_offsets(id, SURFACE_STEP)
	var points := PackedVector2Array()
	var heights := PackedFloat32Array()
	for at in offsets:
		points.append(curve.sample_baked(at))
		heights.append(road_height(id, at))
	_polylines[id] = {"offsets": offsets, "points": points, "heights": heights}
	return _polylines[id]

func sample(id: int, offset: float) -> Transform2D:
	var track = tracks[id]
	var length: float = track.length()
	return track.sample(fposmod(offset, length) if track.closed else clampf(offset, 0, length))

func pose_frame(pose) -> Transform3D:
	var direction := Vector2.from_angle(pose.transform.get_rotation())
	var y := 0.0
	var slope := 0.0
	# A Free Drive car carried by a raised road: it is not bound to that road
	# (`road` stays -1), so its heading may be at any angle to it.
	var supported: bool = pose.road < 0 and pose.support_road >= 0 and pose.support_road < road_curves.size()
	# Rails and roads without spans or supports stay at ground level.
	var raised: bool = (rail_spans.has(pose.track_id) or supports.has(pose.track_id)) if tracks.has(pose.track_id) else (road_spans.has(pose.road) or road_supports.has(pose.road))
	if supported:
		var tangent: Vector2 = road_curves[pose.support_road].sample_baked_with_rotation(pose.support_offset).x.normalized()
		var along := tangent.dot(direction)
		var reach: float = ROAD_AXLE_HALF.get(pose.kind, ROAD_AXLE_HALF.car) * along
		var support_length := _road_lengths[pose.support_road] if _road_calc_ready else road_curves[pose.support_road].get_baked_length()
		var frame := _axle_frame(false, pose.support_road, pose.support_offset, reach, support_length, _road_closed(pose.support_road))
		y = frame.x
		# A slanted car climbs only the share of the ramp it heads up.
		slope = frame.y * absf(along)
	elif not raised: pass
	elif tracks.has(pose.track_id):
		# A rigid car rests on its two axles: its height and pitch come from the
		# rail under both wheel sets, so no end hangs above or sinks into a ramp.
		var tangent: Vector2 = sample(pose.track_id, pose.track_offset).x.normalized()
		var sign := 1.0 if tangent.dot(direction) >= 0 else -1.0
		var track = tracks[pose.track_id]
		var axle: float = RAIL_AXLE_HALF.get(pose.kind, RAIL_AXLE_HALF.wagon)
		var frame := _axle_frame(true, pose.track_id, pose.track_offset, sign * axle, track.length(), track.closed)
		y = frame.x
		slope = frame.y
	elif pose.road >= 0 and pose.road < road_curves.size():
		var at: Transform2D = road_curves[pose.road].sample_baked_with_rotation(pose.road_offset)
		var sign := 1.0 if at.x.dot(direction) >= 0 else -1.0
		var axle: float = ROAD_AXLE_HALF.get(pose.kind, ROAD_AXLE_HALF.car)
		var road_length := _road_lengths[pose.road] if _road_calc_ready else road_curves[pose.road].get_baked_length()
		var frame := _axle_frame(false, pose.road, pose.road_offset, sign * axle, road_length, _road_closed(pose.road))
		y = frame.x
		slope = frame.y
	var forward := Vector3(direction.x, slope, direction.y).normalized()
	var across := forward.cross(Vector3.UP).normalized()
	return Transform3D(Basis(forward, across.cross(forward).normalized(), across), view.point(pose.transform.origin, y))

## Height under the vehicle centre and its pitch from the rail or road under both
## wheel sets. Near an open end the wheel sets are clipped to the line, and the
## pitch and centre height use the real distance between them.
func _axle_frame(rail: bool, id: int, offset: float, reach: float, length: float, closed: bool) -> Vector2:
	var oa := offset - reach
	var ob := offset + reach
	if not closed:
		oa = clampf(oa, 0.0, length)
		ob = clampf(ob, 0.0, length)
	var ya := _profiled(rail, id, oa)
	var yb := _profiled(rail, id, ob)
	if absf(ob - oa) < 0.5: return Vector2(_profiled(rail, id, offset), 0.0)
	var slope: float = (yb - ya) / ((ob - oa) * view.SCALE) * signf(reach)
	return Vector2(lerpf(ya, yb, (offset - oa) / (ob - oa)), slope)


## Reuses heights a rebuild already sampled along a rail or road.
func seed_profile(rail: bool, id: int, heights: PackedFloat32Array, length: float, closed: bool) -> void:
	if heights.size() >= 2: _profiles[[rail, id]] = {"heights": heights, "length": length, "closed": closed, "steps": heights.size() - 1}


func _profiled(rail: bool, id: int, offset: float) -> float:
	if not rail and _road_exact.get(id, false):
		return road_height(id, offset)
	var key := [rail, id]
	if not _profiles.has(key):
		var length: float = tracks[id].length() if rail else road_curves[id].get_baked_length()
		var closed: bool = tracks[id].closed if rail else road_curves[id].get_point_position(0).is_equal_approx(road_curves[id].get_point_position(road_curves[id].point_count - 1))
		var steps := maxi(1, ceili(length / PROFILE_STEP))
		var heights := PackedFloat32Array()
		for i in steps + 1: heights.append(rail_height(id, length * i / steps) if rail else road_height(id, length * i / steps))
		_profiles[key] = {"heights": heights, "length": length, "closed": closed, "steps": steps}
	var profile: Dictionary = _profiles[key]
	if profile.length <= 0.0: return profile.heights[0]
	var at: float = fposmod(offset, profile.length) if profile.closed else clampf(offset, 0, profile.length)
	var position: float = at / profile.length * profile.steps
	var index := mini(floori(position), profile.steps - 1)
	return lerpf(profile.heights[index], profile.heights[index + 1], position - index)

func _connect_ends() -> void:
	# The shared segment index avoids comparing every endpoint with every curve.
	var links: Array = []
	for track in tracks.values():
		if track.closed: continue
		for end in [0.0, track.length()]:
			var p: Vector2 = sample(track.id, end).origin
			for id in _rail_buckets.get(Vector2i((p / 128).floor()), []):
				var segment: Dictionary = _rail_segments[id]
				if int(segment.track_id) == track.id or Geometry2D.get_closest_point_to_segment(p, segment.a, segment.b).distance_to(p) > 2: continue
				var other = tracks[segment.track_id]
				var offset: float = other.curve.get_closest_offset(other.transform.affine_inverse() * p)
				if sample(other.id, offset).origin.distance_to(p) < 2:
					links.append([track.id, end, other.id, offset])
	for iteration in 16:
		var changed := false
		for link in links:
			var y := maxf(rail_height(link[0], link[1]), rail_height(link[2], link[3]))
			if y < 0.001: continue
			for pair in [[link[0], link[1]], [link[2], link[3]]]:
				if not supports.has(pair[0]): supports[pair[0]] = []
				var found := false
				for support in supports[pair[0]]:
					if absf(support.offset - pair[1]) > 0.1: continue
					if y > support.height + 0.0001:
						support.height = y
						changed = true
					found = true
					break
				if not found:
					supports[pair[0]].append({"offset": pair[1], "height": y})
					changed = true
		if not changed: break

func build() -> void:
	bridge_count = 0
	tunnel_count = 0
	road_pier_count = 0
	_boxes.clear()
	gates.clear()
	_gate_meshes.clear()
	for id in rail_spans:
		for span in rail_spans[id]: _rail_bridge(id, span)
	for id in road_spans:
		for span in road_spans[id]: _road_bridge(id, span)
	await view._phase("infra_bridges")
	_embankments()
	await view._phase("infra_embankments")
	for feature in geometry.features:
		if feature.kind == "tunnel" and tracks.has(feature.track_id): _tunnel(feature)
	await view._phase("infra_tunnels")
	for crossing in crossings: _gate(crossing)
	await view._phase("infra_gates")
	for color in _boxes:
		await view.yield_if_due()
		var mesh := BoxMesh.new()
		mesh.size = Vector3.ONE
		mesh.material = view.material(Color(color))
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = mesh
		multi.instance_count = _boxes[color].size()
		for i in multi.instance_count: multi.set_instance_transform(i, _boxes[color][i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = multi
		view.static_root.add_child(node)

func _beam(a: Vector3, b: Vector3, width: float, depth: float, color := "a98957") -> void:
	var x := (b - a).normalized()
	if a.distance_to(b) < 0.001: return
	var z := x.cross(Vector3.UP).normalized()
	if z.length() < 0.1: z = Vector3.FORWARD
	var y := z.cross(x).normalized()
	if not _boxes.has(color): _boxes[color] = []
	_boxes[color].append(Transform3D(Basis(x * a.distance_to(b), y * depth, z * width), (a + b) * 0.5))

## A vertical pier: its wide side runs across the deck and its thin side along
## the travel direction, so it supports the span without forming a wall under it.
func _pier(base: Vector3, top: Vector3, across: Vector3, width: float, depth: float) -> void:
	var length := base.distance_to(top)
	if length < 0.001: return
	var x := (top - base) / length
	var z := across.normalized()
	if z.length() < 0.1: z = Vector3.FORWARD
	var y := z.cross(x).normalized()
	var color := "998567"
	if not _boxes.has(color): _boxes[color] = []
	_boxes[color].append(Transform3D(Basis(x * length, y * depth, z * width), (base + top) * 0.5))

## The rendered deck of a span: the span itself, extended to a near open end
## that its stream deck stays level to.
static func deck_range(span: Dictionary, length: float, closed: bool) -> Vector2:
	var low: float = float(span.center) - float(span.half)
	var high: float = float(span.center) + float(span.half)
	if BridgeProfile.flat_end(span, true, length, closed): low = 0.0
	if BridgeProfile.flat_end(span, false, length, closed): high = length
	return Vector2(low, high)


## How far the beam of a rail deck hangs below its travel surface.
static func rail_beam_depth(span: Dictionary) -> float:
	return BridgeProfile.DECK_BEAM.rail if bool(span.get("stream", false)) else BridgeProfile.RAIL_BEAM


func _rail_bridge(id: int, span: Dictionary) -> void:
	bridge_count += 1
	var track = tracks[id]
	var deck := deck_range(span, track.length(), track.closed)
	var steps := maxi(1, ceili((deck.y - deck.x) / 16))
	var depth := rail_beam_depth(span)
	for i in steps:
		var a_offset: float = lerpf(deck.x, deck.y, float(i) / steps)
		var b_offset: float = lerpf(deck.x, deck.y, float(i + 1) / steps)
		var a: Transform2D = sample(id, a_offset)
		var b: Transform2D = sample(id, b_offset)
		var pa: Vector3 = view.point(a.origin, rail_height(id, a_offset))
		var pb: Vector3 = view.point(b.origin, rail_height(id, b_offset))
		_beam(pa - Vector3.UP * depth * 0.5, pb - Vector3.UP * depth * 0.5, 0.95, depth)
		for side in [-1, 1]:
			var va: Vector3 = Vector3(-a.x.y, 0, a.x.x).normalized() * side * 0.48
			var vb: Vector3 = Vector3(-b.x.y, 0, b.x.x).normalized() * side * 0.48
			_beam(pa + va + Vector3.UP * 0.35, pb + vb + Vector3.UP * 0.35, 0.06, 0.06)
			if i % 2 == 0: _beam(pa + va, pa + va + Vector3.UP * 0.4, 0.065, 0.065)
	for offset in rail_pier_offsets(id, span):
		var at: Transform2D = sample(id, offset)
		var top: Vector3 = view.point(at.origin, rail_height(id, offset)) - Vector3.UP * depth
		_pier(view.point(at.origin, 0), top, Vector3(-at.x.y, 0, at.x.x).normalized(), 0.6, 0.25)


## Where the piers of one rail span stand, shared by the 3D build and the Free
## Drive obstacles.
func rail_pier_offsets(id: int, span: Dictionary) -> PackedFloat32Array:
	var track = tracks[id]
	var deck := deck_range(span, track.length(), track.closed)
	var steps := maxi(1, ceili((deck.y - deck.x) / 16))
	var pier_step: int = 9 if bool(span.get("lake", false)) else 4
	var result := PackedFloat32Array()
	for i in steps:
		if i % pier_step != 0: continue
		var offset: float = lerpf(deck.x, deck.y, float(i) / steps)
		if _pier_clear(sample(id, offset).origin, id, offset): result.append(offset)
	# A deck kept level to an open end rests on a pier under that end.
	if deck.y >= track.length() - 0.01 and deck.y > float(span.center) + float(span.half) + 0.01:
		if _pier_clear(sample(id, deck.y).origin, id, deck.y): result.append(deck.y)
	return result

## A pier may stand only where its footing keeps a road, a footpath or another
## rail clear. Only the bridge's own local piece is ignored: the other arm of a
## loop crossing below is a real obstacle. A truncated index skips the pier.
func _pier_clear(p: Vector2, exclude_track := -1, exclude_track_offset := -1.0,
		exclude_road := -1, exclude_road_offset := -1.0) -> bool:
	if not _rail_index_complete or not _road_index_complete or not _walkway_index_complete: return false
	_surfaces["work"] = 0
	_surfaces["complete"] = true
	if BridgeProfile.path_under(_surfaces, "streams", PackedVector2Array([p]), BridgeProfile.STREAM_HALF + 18.0): return false
	if not _surfaces["complete"]: return false
	for bank in _pond_footings:
		if Geometry2D.is_point_in_polygon(p, bank): return false
	var cell := Vector2i((p / 128).floor())
	var budget := [0]
	for id in _road_buckets.get(cell, []):
		var segment: Dictionary = _road_segments[id]
		if int(segment.road) == exclude_road:
			var road_length := road_curves[int(segment.road)].get_baked_length()
			if _segment_local(segment.offset, segment.length, exclude_road_offset, road_length, _road_closed(int(segment.road))):
				continue
		budget[0] = int(budget[0]) + 1
		if int(budget[0]) > MAX_PIER_CHECKS or Geometry2D.get_closest_point_to_segment(p, segment.a, segment.b).distance_to(p) < PIER_ROAD_CLEAR:
			return false
	for id in _walkway_buckets.get(cell, []):
		var segment: Dictionary = _walkway_segments[id]
		budget[0] = int(budget[0]) + 1
		if int(budget[0]) > MAX_PIER_CHECKS or Geometry2D.get_closest_point_to_segment(p, segment.a, segment.b).distance_to(p) < PIER_WALKWAY_CLEAR:
			return false
	for id in _rail_buckets.get(cell, []):
		var segment: Dictionary = _rail_segments[id]
		if int(segment.track_id) == exclude_track:
			var track = tracks[int(segment.track_id)]
			var segment_length: float = segment.a.distance_to(segment.b)
			if _segment_local(segment.offset, segment_length, exclude_track_offset, track.length(), track.closed):
				continue
		budget[0] = int(budget[0]) + 1
		if int(budget[0]) > MAX_PIER_CHECKS or Geometry2D.get_closest_point_to_segment(p, segment.a, segment.b).distance_to(p) < PIER_TRACK_CLEAR:
			return false
	return true


## The bridge's own piece is the segment whose offset span contains the pier
## (or lies within the local clearance); a long straight road is one such piece.
func _segment_local(start: float, length: float, offset: float, total: float, closed: bool) -> bool:
	var middle := start + length * 0.5
	return _distance(middle, offset, total, closed) <= length * 0.5 + PIER_LOCAL_CLEAR

func _road_closed(id: int) -> bool:
	if _road_calc_ready: return _road_closed_flags[id]
	var curve := road_curves[id]
	return curve.get_point_position(0).is_equal_approx(curve.get_point_position(curve.point_count - 1))

func _road_bridge(id: int, span: Dictionary) -> void:
	bridge_count += 1
	var curve := road_curves[id]
	var closed := _road_closed(id)
	var length := curve.get_baked_length()
	var deck := deck_range(span, length, closed)
	var steps := maxi(1, ceili((deck.y - deck.x) / 16))
	for i in steps:
		var oa: float = lerpf(deck.x, deck.y, float(i) / steps)
		var ob: float = lerpf(deck.x, deck.y, float(i + 1) / steps)
		if closed:
			oa = fposmod(oa, length)
			ob = fposmod(ob, length)
		var a := curve.sample_baked_with_rotation(oa)
		var b := curve.sample_baked_with_rotation(ob)
		var pa: Vector3 = view.point(a.origin, road_height(id, oa))
		var pb: Vector3 = view.point(b.origin, road_height(id, ob))
		var depth: float = BridgeProfile.DECK_BEAM.road
		var beam_offset := Vector3.UP * (depth - 0.06)
		_beam(pa - beam_offset, pb - beam_offset, 1.2, 0.12)
		if not road_guard_clear(id, oa) or not road_guard_clear(id, ob): continue
		for side in [-1, 1]:
			var va: Vector3 = Vector3(-a.x.y, 0, a.x.x) * side * 0.58
			var vb: Vector3 = Vector3(-b.x.y, 0, b.x.x) * side * 0.58
			_beam(pa + va + Vector3.UP * 0.28, pb + vb + Vector3.UP * 0.28, 0.04, 0.04)
			if i % 2 == 0: _beam(pa + va, pa + va + Vector3.UP * 0.32, 0.055, 0.055)
	for offset in road_pier_offsets(id, span):
		var at := curve.sample_baked_with_rotation(offset)
		_pier(view.point(at.origin, 0), view.point(at.origin, road_height(id, offset)) - Vector3.UP * 0.12,
			Vector3(-at.x.y, 0, at.x.x).normalized(), 0.6, 0.3)
		road_pier_count += 1


## Where the piers of one road span stand, shared by the 3D build and the Free
## Drive obstacles.
func road_pier_offsets(id: int, span: Dictionary) -> PackedFloat32Array:
	var curve := road_curves[id]
	var closed := _road_closed(id)
	var length := curve.get_baked_length()
	var deck := deck_range(span, length, closed)
	var steps := maxi(1, ceili((deck.y - deck.x) / 16))
	var pier_step: int = 9 if bool(span.get("lake", false)) else 4
	var result := PackedFloat32Array()
	# A raised deck over a lake would float without simple stone piers.
	if float(span.height) > ROAD_HEIGHT + 0.01:
		for i in range(0, steps, pier_step):
			var oa: float = lerpf(deck.x, deck.y, float(i) / steps)
			var ob: float = lerpf(deck.x, deck.y, float(i + 1) / steps)
			if closed:
				oa = fposmod(oa, length)
				ob = fposmod(ob, length)
			if not road_guard_clear(id, oa) or not road_guard_clear(id, ob): continue
			if _pier_clear(curve.sample_baked(oa), -1, -1.0, id, oa): result.append(oa)
	if deck.y > float(span.center) + float(span.half) + 0.01 and road_guard_clear(id, deck.y):
		if _pier_clear(curve.sample_baked(deck.y), -1, -1.0, id, deck.y): result.append(deck.y)
	return result


## Whether `offset` lies under a rendered deck rather than on an earth bank.
func _under_deck(spans: Array, offset: float, length: float, closed: bool) -> bool:
	for span in spans:
		var deck := deck_range(span, length, closed)
		if closed:
			if _distance(offset, span.center, length, closed) <= span.half: return true
		elif offset >= deck.x and offset <= deck.y: return true
	return false

## How far the earth slope beside a ramp may reach sideways: `default_foot` in
## open terrain, less where it would spill over a lower road. It stops at the
## first point of the cross-section within EMBANKMENT_ROAD_CLEAR of that road,
## but never closer than a nearly vertical wall just outside the top. A road
## about as high as the crown (a joined one on the same ramp) does not count.
## An incomplete index or a spent budget keeps the wall: never silently clear.
func _embankment_foot(origin: Vector2, side_dir: Vector2, top_width: float, default_foot: float,
		crown_height: float, exclude_road := -1, exclude_road_offset := -1.0) -> float:
	var wall := top_width + 2.0
	if not _road_index_complete: return wall
	var from := origin + side_dir * top_width
	var to := origin + side_dir * default_foot
	var reach := default_foot
	var limit := crown_height - 0.02
	var checks := 0
	# A piece farther than this along either axis cannot come within reach. Plain
	# 64-bit floats: a Rect2 would round these edges far from the origin.
	var pad := EMBANKMENT_ROAD_CLEAR + 1.0
	var min_x := minf(from.x, to.x) - pad
	var max_x := maxf(from.x, to.x) + pad
	var min_y := minf(from.y, to.y) - pad
	var max_y := maxf(from.y, to.y) + pad
	# Index buckets already carry a one-cell margin, so the cell in the middle
	# holds every road within reach of this short cross-section.
	var bucket: Array = _road_buckets.get(Vector2i(((from + to) * 0.5 / Network.CELL).floor()), [])
	# Only a bucket this full can spend the budget, which counts far pieces too.
	var counted := bucket.size() > MAX_PIER_CHECKS
	for index in bucket:
		var segment: Dictionary = _road_segments[index]
		var a: Vector2 = segment.a
		var b: Vector2 = segment.b
		var reaches := maxf(a.x, b.x) >= min_x and minf(a.x, b.x) <= max_x \
				and maxf(a.y, b.y) >= min_y and minf(a.y, b.y) <= max_y
		if not reaches and not counted: continue
		var road := int(segment.road)
		if road == exclude_road and _segment_local(segment.offset, segment.length, exclude_road_offset,
				road_curves[road].get_baked_length(), _road_closed(road)):
			continue
		checks += 1
		if checks > MAX_PIER_CHECKS: return wall
		if not reaches: continue
		var hit := _first_within(from, to, segment.a, segment.b, EMBANKMENT_ROAD_CLEAR)
		if hit < 0.0: continue
		var distance := lerpf(top_width, default_foot, hit)
		if distance >= reach: continue
		var closest := Geometry2D.get_closest_point_to_segment(origin + side_dir * distance, segment.a, segment.b)
		if road_height(road, float(segment.offset) + segment.a.distance_to(closest)) < limit:
			reach = distance
			continue
		# The nearest point is high, but the piece may drop further along.
		var cuts := _profile_cuts(road, float(segment.offset), float(segment.offset) + float(segment.length))
		var best := inverse_lerp(top_width, default_foot, reach)
		for i in cuts.size() - 1:
			# Read just inside the piece: the profile may step at a cut. A sliver
			# too thin for that is read in its middle, and counts as low when no
			# middle lies strictly between its ends.
			var h0 := -INF
			var h1 := -INF
			if cuts[i + 1] - cuts[i] > EMBANKMENT_LOW_PIECE:
				h0 = road_height(road, cuts[i] + 0.001)
				h1 = road_height(road, cuts[i + 1] - 0.001)
			else:
				var middle: float = (cuts[i] + cuts[i + 1]) * 0.5
				if middle > cuts[i] and middle < cuts[i + 1]:
					h0 = road_height(road, middle)
					h1 = h0
			best = _low_part_hit(segment, cuts[i], cuts[i + 1], h0, h1, limit, from, to, best)
		reach = lerpf(top_width, default_foot, best)
	return maxf(reach, wall)


## The offsets from `start` to `end` with every point between where the road
## profile may step: where a level crossing with no room left for easing drops
## the deck or the junction lift to zero, and opposite each deck of a loop,
## where the deck's two ramps meet and may differ.
func _profile_cuts(id: int, start: float, end: float) -> Array[float]:
	var closed := _road_closed(id)
	var length := road_curves[id].get_baked_length()
	var points: Array[float] = []
	for crossing in _road_calc.get(id, []):
		if crossing.covered: continue
		var steps: Array[float] = []
		if crossing.support_radius <= 0.0: steps.append(float(crossing.nearest))
		if is_finite(crossing.deck_edge) and crossing.deck_edge <= crossing.half: steps.append(float(crossing.deck_edge))
		for reach in steps:
			for at in [crossing.offset - reach, crossing.offset + reach]:
				points.append(fposmod(at, length) if closed else at)
	if closed:
		for span in road_spans.get(id, []): points.append(fposmod(float(span.center) + length * 0.5, length))
	var cuts: Array[float] = [start, end]
	for at in points:
		# Two steps often share a point; a piece of no width would count as low.
		if at > start and at < end and not cuts.has(at): cuts.append(at)
	cuts.sort()
	return cuts


## A bound on how fast road_height() changes between two neighbouring cuts. The
## height is the larger of the eased deck and the eased junction lift, so the
## steeper of the two bounds it. Each is a ramp S, at most `peak` high and
## sloping at most 1.5 x height / ramp length, times crossing easings E within
## 0..1, each sloping at most 1.5 / its radius, and
## |(S E1 E2)'| <= |S'| + peak (|E1'| + |E2'|).
## Only the ramps and easings that reach into the stretch count.
func _road_slope(id: int, start: float, end: float) -> float:
	# Without the built crossing records nothing about their easing is known.
	if not _road_calc_ready and not road_levels.get(id, []).is_empty(): return INF
	var closed := _road_closed(id)
	var length := road_curves[id].get_baked_length()
	var middle := (start + end) * 0.5
	var spread := (end - start) * 0.5
	var lift := 0.0
	var lift_peak := 0.0
	for support in road_supports.get(id, []):
		var ramp := float(support.get("ramp", ROAD_RAMP))
		lift_peak = maxf(lift_peak, float(support.height))
		if _distance(middle, support.offset, length, closed) - spread < ramp:
			lift = maxf(lift, 1.5 * float(support.height) / ramp)
	var deck := 0.0
	var deck_peak := 0.0
	for span in road_spans.get(id, []):
		var half := float(span.half)
		var delta := middle - float(span.center)
		if closed: delta = wrapf(delta, -length * 0.5, length * 0.5)
		deck_peak = maxf(deck_peak, float(span.height))
		for before in [true, false]:
			# How far the stretch reaches from the deck centre toward this side.
			var toward := -delta if before else delta
			var ramp := BridgeProfile.side_ramp(span, before)
			if not closed:
				if BridgeProfile.flat_end(span, before, length, closed): continue
				ramp = maxf(1.0, minf(ramp, BridgeProfile.end_room(span, before, length, closed)))
			if toward + spread > half and toward - spread < half + ramp:
				deck = maxf(deck, 1.5 * float(span.height) / ramp)
	for crossing in _road_calc.get(id, []):
		if crossing.covered: continue
		var half: float = crossing.half
		var distance := _distance(middle, crossing.offset, length, closed)
		var radius: float = crossing.support_radius
		if radius > 0.0 and distance + spread > half and distance - spread < half + radius:
			lift += lift_peak * 1.5 / radius
		# No room for easing is a step, which _profile_cuts() cuts at.
		if not is_finite(crossing.deck_edge) or crossing.deck_edge <= half: continue
		radius = minf(ROAD_RAMP, float(crossing.deck_edge) - half)
		if distance + spread > half and distance - spread < half + radius:
			deck += deck_peak * 1.5 / radius
	return maxf(lift, deck)


## `best` (a fraction of from..to) lowered to where the part of a road piece
## below `limit` comes within reach. `start`..`end` are road offsets on
## `segment` with no profile cut between, `h0` and `h1` the heights there.
## A piece is left out only when it cannot come closer than `best`, or when
## falling at its steepest slope over its whole length from the lower end stays
## at or above `limit`. Otherwise it is halved; a short rest counts as low.
func _low_part_hit(segment: Dictionary, start: float, end: float, h0: float, h1: float,
		limit: float, from: Vector2, to: Vector2, best: float) -> float:
	var a: Vector2 = segment.a.lerp(segment.b, (start - segment.offset) / segment.length)
	var b: Vector2 = segment.a.lerp(segment.b, (end - segment.offset) / segment.length)
	var hit := _first_within(from, to, a, b, EMBANKMENT_ROAD_CLEAR)
	if hit < 0.0 or hit >= best: return best
	var lowest := minf(h0, h1)
	if lowest >= limit and lowest - _road_slope(int(segment.road), start, end) * (end - start) >= limit: return best
	if end - start <= EMBANKMENT_LOW_PIECE: return hit
	var middle := (start + end) * 0.5
	var height := road_height(int(segment.road), middle)
	best = _low_part_hit(segment, start, middle, h0, height, limit, from, to, best)
	return _low_part_hit(segment, middle, end, height, h1, limit, from, to, best)


## The fraction of from..to where it first comes within `radius` of a..b, or -1.
static func _first_within(from: Vector2, to: Vector2, a: Vector2, b: Vector2, radius: float) -> float:
	if Geometry2D.get_closest_point_to_segment(from, a, b).distance_to(from) < radius: return 0.0
	if from.is_equal_approx(to): return -1.0
	var best := INF
	for end in [a, b]:
		var at := Geometry2D.segment_intersects_circle(from, to, end, radius)
		if at >= 0.0: best = minf(best, at)
	# A point-like piece is the circle alone.
	if not a.is_equal_approx(b):
		var edge := (b - a).orthogonal().normalized() * radius
		for shift in [edge, -edge]:
			var hit = Geometry2D.segment_intersects_segment(from, to, a + shift, b + shift)
			if hit != null: best = minf(best, from.distance_to(hit) / from.distance_to(to))
	return best if is_finite(best) else -1.0


## Foot reach at every sample along one side of a ramp. Neighbouring quads share
## a sample, so the slope has no cracks; each sample also takes its neighbours'
## limits, so both ends of a quad that would reach over a road are pulled in.
## `frame` returns the Transform2D of sample i; `road` and `offsets` name the
## embankment's own road, whose local piece does not count. `decks` marks the
## steps under a bridge deck, which have no slope.
func _embankment_feet(frame: Callable, heights: PackedFloat32Array, decks: Array[bool], closed: bool, side: int,
		top_width: float, default_foot: float, road := -1, offsets := PackedFloat32Array()) -> PackedFloat32Array:
	var count := heights.size()
	var raw := PackedFloat32Array()
	raw.resize(count)
	raw.fill(default_foot)
	# A road shorter than the offset tolerance has one sample and no step.
	if count < 2 or decks.is_empty(): return raw
	for i in count:
		# No road lies meaningfully below a crown this low.
		if heights[i] <= 0.02: continue
		var before := i - 1 if i > 0 else (count - 2 if closed else 0)
		var after := i if i < count - 1 else (0 if closed else count - 2)
		if decks[before] and decks[after]: continue
		var origin: Vector2 = frame.call(i).origin
		var across := Vector2.ZERO
		# Along the cross-section of the step on either side, as the banks run.
		for step in [before, after]:
			var along: Vector2 = frame.call(step + 1).origin - frame.call(step).origin
			var next := Vector2(-along.y, along.x).normalized() * side
			if next == Vector2.ZERO or next.dot(across) > 0.9999: continue
			across = next
			raw[i] = minf(raw[i], _embankment_foot(origin, across, top_width,
				default_foot, heights[i], road, offsets[i] if road >= 0 else -1.0))
	var result := raw.duplicate()
	for i in count:
		var before := i - 1 if i > 0 else (count - 2 if closed else 0)
		var after := i + 1 if i < count - 1 else (1 if closed else i)
		result[i] = minf(raw[i], minf(raw[before], raw[after]))
	return result


## rail_height() at every step boundary; the renderer usually seeded it already.
func _rail_step_heights(id: int, length: float, steps: int) -> PackedFloat32Array:
	var seeded: Dictionary = _profiles.get([true, id], {})
	if not seeded.is_empty() and seeded.steps == steps and seeded.length == length: return seeded.heights
	var heights := PackedFloat32Array()
	for i in steps + 1: heights.append(rail_height(id, length * i / steps))
	return heights


func _embankments() -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := 0
	for track in tracks.values():
		var steps := rail_steps(track.length())
		# Each boundary height is shared by two neighbouring steps.
		var heights := _rail_step_heights(track.id, track.length(), steps)
		var frames: Array[Transform2D] = []
		for i in steps + 1: frames.append(sample(track.id, track.length() * i / steps))
		var frame := func(i: int) -> Transform2D: return frames[i]
		var decks: Array[bool] = []
		for i in steps:
			decks.append(_under_deck(rail_spans.get(track.id, []), track.length() * (i + 0.5) / steps, track.length(), track.closed))
		var left := _embankment_feet(frame, heights, decks, track.closed, -1, 22.0, 55.0)
		var right := _embankment_feet(frame, heights, decks, track.closed, 1, 22.0, 55.0)
		var radial := func(i: int, toward: Vector2) -> float:
			return 55.0 if heights[i] <= 0.02 else _embankment_foot(frames[i].origin, toward, 22.0, 55.0, heights[i])
		count += _banks(surface, frames, heights, decks, track.closed, 22.0, 19.0, left, right, radial)
	for id in road_curves.size():
		var curve := road_curves[id]
		var closed := _road_closed(id)
		var length := curve.get_baked_length()
		var line := road_polyline(id)
		var offsets: PackedFloat32Array = line.offsets
		var heights: PackedFloat32Array = line.heights
		var frames: Array[Transform2D] = []
		for at in offsets: frames.append(curve.sample_baked_with_rotation(at))
		var frame := func(i: int) -> Transform2D: return frames[i]
		var decks: Array[bool] = []
		for i in offsets.size() - 1:
			decks.append(_under_deck(road_spans.get(id, []), (offsets[i] + offsets[i + 1]) * 0.5, length, closed))
		var left := _embankment_feet(frame, heights, decks, closed, -1, 28.0, 45.0, id, offsets)
		var right := _embankment_feet(frame, heights, decks, closed, 1, 28.0, 45.0, id, offsets)
		var radial := func(i: int, toward: Vector2) -> float:
			return 45.0 if heights[i] <= 0.02 else _embankment_foot(frames[i].origin, toward, 28.0, 45.0, heights[i], id, offsets[i])
		count += _banks(surface, frames, heights, decks, closed, 28.0, 28.0, left, right, radial)
	if count > 0:
		surface.generate_normals()
		# A little darker and greener than the meadow, so slopes stand out from it.
		view._surface(surface, view.Palette.ground(geometry.season).lerp(view.Palette.forest(geometry.season), 0.4))

## The earth under one rail or road, `width` to each side on top. Every step off a
## deck that rises above the ground has the cross-section of its own deck, so it
## cannot fold however sharp the bend; wedges round the outside of the bends. What
## would lie under or over the ballast or asphalt (`bed` to each side) of another
## step is cut away: that step has its own earth. `radial` gives the foot reach
## from a sample in any direction. Returns how many steps it built.
func _banks(surface: SurfaceTool, frames: Array[Transform2D], heights: PackedFloat32Array, decks: Array[bool],
		closed: bool, width: float, bed: float, left: PackedFloat32Array, right: PackedFloat32Array, radial: Callable) -> int:
	var count := decks.size()
	var drawn: Array[bool] = []
	for i in count: drawn.append(not decks[i] and maxf(heights[i], heights[i + 1]) >= 0.02)
	if not drawn.has(true): return 0
	# Only what lies near a step with earth can cut it.
	var raised := Rect2()
	for i in count:
		if not drawn[i]: continue
		var box := Rect2(frames[i].origin, Vector2.ZERO).expand(frames[i + 1].origin).grow(60.0)
		raised = box if raised.size == Vector2.ZERO else raised.merge(box)
	var cover := _cover(frames, closed, bed, raised)
	var grid := _cover_grid(cover)
	var ranges: Dictionary = {}
	# The wedges first: what lies in their sector also shortens the feet that the
	# two steps beside them share with them.
	var wedges: Dictionary = {}
	for i in count:
		var before := i - 1 if i > 0 else (count - 1 if closed else -1)
		if before < 0 or not drawn[i] or not drawn[before]: continue
		var from := frames[i].origin
		var along := (frames[i + 1].origin - from).normalized()
		var into := (from - frames[before].origin).normalized()
		for side in [-1.0, 1.0]:
			var last: Vector2 = Vector2(-into.y, into.x) * side
			# Only the outside of a bend leaves a gap between the two steps.
			if along.dot(last) >= -0.0001: continue
			var turn: float = last.angle_to(Vector2(-along.y, along.x) * side)
			var parts := maxi(1, ceili(absf(turn) / RoadSurface.JOIN_STEP))
			var feet := left if side < 0 else right
			var rays: Array[Vector2] = []
			var found := PackedFloat32Array()
			for k in parts + 1:
				rays.append(last.rotated(turn * k / parts))
				found.append(feet[i] if k == 0 or k == parts else radial.call(i, rays[k]))
			# Each triangle of the wedge takes the limit of both its rays.
			var reach := found.duplicate()
			for k in parts + 1: reach[k] = minf(found[k], minf(found[maxi(k - 1, 0)], found[mini(k + 1, parts)]))
			var ends := minf(reach[0], reach[parts])
			reach[0] = ends
			reach[parts] = ends
			feet[i] = ends
			if i == 0 and closed: feet[count] = ends
			if side < 0: left = feet
			else: right = feet
			wedges[Vector2i(i, int(side))] = [rays, reach]
	var built := 0
	for i in count:
		var from := frames[i].origin
		var to := frames[i + 1].origin
		var along := (to - from).normalized()
		var others: Array = []
		if drawn[i]:
			# As far as the feet of this step reach, and no further.
			var reach := maxf(maxf(left[i], left[i + 1]), maxf(right[i], right[i + 1])) + 1.0
			others = _cover_near(cover, grid, ranges, Rect2(from, Vector2.ZERO).expand(to).grow(reach), i, [i, (i + 1) % count if closed else i + 1])
		for side in [-1.0, 1.0]:
			if drawn[i]:
				var feet := left if side < 0 else right
				var aside: Vector2 = Vector2(-along.y, along.x) * side
				_bank(surface, others, i, bed, [from, to], [aside, aside], [heights[i], heights[i + 1]],
					[feet[i], feet[i + 1]], width, side)
			var wedge: Array = wedges.get(Vector2i(i, int(side)), [])
			if wedge.is_empty(): continue
			var rays: Array[Vector2] = wedge[0]
			var reach: PackedFloat32Array = wedge[1]
			var farthest := width
			for value in reach: farthest = maxf(farthest, value)
			var around := _cover_near(cover, grid, ranges, Rect2(from, Vector2.ZERO).grow(farthest + 1.0), -1, [i])
			for k in rays.size() - 1:
				_bank(surface, around, -1, bed, [from, from], [rays[k], rays[k + 1]], [heights[i], heights[i]],
					[reach[k], reach[k + 1]], width, side)
		if drawn[i]: built += 1
	return built

## The plans of a way's decks and round joins that may reach into `area`:
## [box, plan, step or -1, joint or -1, inward edges].
func _cover(frames: Array[Transform2D], closed: bool, bed: float, area: Rect2) -> Array:
	var count := frames.size() - 1
	var result: Array = []
	for i in count:
		var from := frames[i].origin
		var to := frames[i + 1].origin
		if from.distance_squared_to(to) <= 0.000001 or not area.intersects(Rect2(from, Vector2.ZERO).expand(to).grow(bed)): continue
		result.append(_covered(RoadSurface.deck_plan(from, to, bed), i, -1))
		var before := i - 1 if i > 0 else (count - 1 if closed else -1)
		if before < 0: continue
		var join := RoadSurface.join_plan(from, from - frames[before].origin, to - from, bed)
		if not join.is_empty(): result.append(_covered(join, -1, i))
	return result

static func _covered(plan: PackedVector2Array, step: int, joint: int) -> Array:
	var box := Rect2(plan[0], Vector2.ZERO)
	for p in plan: box = box.expand(p)
	return [box, plan, step, joint, RoadSurface.edges_of(plan)]

static func _cover_grid(cover: Array) -> Dictionary:
	var grid: Dictionary = {}
	for index in cover.size():
		var cells := _cover_cells(cover[index][0])
		for x in range(cells.position.x, cells.end.x + 1):
			for y in range(cells.position.y, cells.end.y + 1):
				if not grid.has(Vector2i(x, y)): grid[Vector2i(x, y)] = []
				grid[Vector2i(x, y)].append(index)
	return grid

static func _cover_cells(box: Rect2) -> Rect2i:
	var first := Vector2i((box.position / EMBANKMENT_COVER_CELL).floor())
	return Rect2i(first, Vector2i((box.end / EMBANKMENT_COVER_CELL).floor()) - first)

## The plans within `box`, without the deck of `step` and the joins of `joints`.
## `ranges` keeps the ordered plan indices of every block of cells asked for.
static func _cover_near(cover: Array, grid: Dictionary, ranges: Dictionary, box: Rect2, step: int, joints: Array) -> Array:
	var cells := _cover_cells(box)
	if not ranges.has(cells):
		var found: Dictionary = {}
		for x in range(cells.position.x, cells.end.x + 1):
			for y in range(cells.position.y, cells.end.y + 1):
				for index in grid.get(Vector2i(x, y), []): found[index] = true
		var order := found.keys()
		order.sort()
		ranges[cells] = order
	var result: Array = []
	for index: int in ranges[cells]:
		var entry: Array = cover[index]
		if box.intersects(entry[0]) and (entry[2] < 0 or entry[2] != step) and (entry[3] < 0 or not joints.has(entry[3])):
			result.append(entry)
	return result

## One side of an embankment between two cross-sections: its flat top from the
## middle of the way to the shoulder, and the slope from there to the feet.
func _bank(surface: SurfaceTool, others: Array, own: int, bed: float, origins: Array, asides: Array,
		crowns: Array, feet: Array, width: float, side: float) -> void:
	var middle: Array[Vector3] = []
	var top: Array[Vector3] = []
	var bottom: Array[Vector3] = []
	for end in 2:
		var origin: Vector2 = origins[end]
		var shoulder: Vector2 = origin + asides[end] * width
		var foot: Vector2 = origin + asides[end] * feet[end]
		middle.append(Vector3(origin.x, origin.y, crowns[end] - 0.01))
		top.append(Vector3(shoulder.x, shoulder.y, crowns[end] - 0.01))
		bottom.append(Vector3(foot.x, foot.y, -0.02))
	# The deck above the step itself covers its top out to `bed`: earth under it
	# stays as it is, and only what reaches beyond may be cut.
	var covered := minf(bed, width) if own >= 0 else 0.0
	var edge := middle
	if covered > 0.0:
		edge = []
		for end in 2:
			var at: Vector2 = origins[end] + asides[end] * covered
			edge.append(Vector3(at.x, at.y, crowns[end] - 0.01))
		_earth(surface, _strip(middle, edge, side), [])
	if covered < width: _earth(surface, _strip(edge, top, side), others)
	_earth(surface, [top[0], bottom[0], bottom[1], top[1]] if side < 0 else [top[0], top[1], bottom[1], bottom[0]], others)

## The quad between two lines along a way, wound to face up on its `side`.
static func _strip(inner: Array[Vector3], outer: Array[Vector3], side: float) -> Array:
	return [outer[0], outer[1], inner[1], inner[0]] if side < 0 else [inner[0], inner[1], outer[1], outer[0]]

## Adds a quad of (map x, map y, height) but for what `others` cover.
func _earth(surface: SurfaceTool, quad: Array, others: Array) -> void:
	var near: Array = [] if others.is_empty() else _reaching(others, _plan_of(quad))
	if near.is_empty():
		_emit(surface, quad[0], quad[1], quad[2])
		_emit(surface, quad[0], quad[2], quad[3])
	else:
		_lay(surface, [quad[0], quad[1], quad[2]], near)
		_lay(surface, [quad[0], quad[2], quad[3]], near)

static func _plan_of(corners: Array) -> PackedVector2Array:
	var flat := PackedVector2Array()
	for v: Vector3 in corners: flat.append(Vector2(v.x, v.y))
	return flat

## The plans of `others` that may cut something within the hull of `flat`.
static func _reaching(others: Array, flat: PackedVector2Array) -> Array:
	var box := Rect2(flat[0], Vector2.ZERO)
	for p in flat: box = box.expand(p)
	var result: Array = []
	for entry in others:
		if box.intersects(entry[0]) and not RoadSurface.misses(flat, entry[4]): result.append(entry)
	return result

## Adds a whole triangle of (map x, map y, height), unless it has no plan area.
func _emit(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	if absf((b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)) < 0.000001: return
	for v in [a, b, c]: surface.add_vertex(view.point(Vector2(v.x, v.y), v.z))

## Adds a triangle of (map x, map y, height) but for what `others` cover.
func _lay(surface: SurfaceTool, triangle: Array, others: Array) -> void:
	var a: Vector3 = triangle[0]
	var flat := _plan_of(triangle)
	var one := flat[1] - flat[0]
	var two := flat[2] - flat[0]
	var area := one.cross(two)
	if absf(area) < 0.000001: return
	var cutting := _reaching(others, flat)
	if cutting.is_empty():
		_emit(surface, triangle[0], triangle[1], triangle[2])
		return
	var pieces: Array = [flat]
	for entry in cutting:
		if pieces.is_empty(): break
		var next: Array = []
		for piece: PackedVector2Array in pieces:
			next.append_array(RoadSurface.split_edges(piece, entry[4])[1])
		pieces = next
	for piece: PackedVector2Array in pieces:
		var vertices := PackedVector3Array()
		for p in piece:
			var u := (p - flat[0]).cross(two) / area
			var v := one.cross(p - flat[0]) / area
			vertices.append(view.point(p, a.z + u * (triangle[1].z - a.z) + v * (triangle[2].z - a.z)))
		for k in range(1, vertices.size() - 1):
			if (piece[k] - piece[0]).cross(piece[k + 1] - piece[0]) == 0.0: continue
			for vertex in [vertices[0], vertices[k], vertices[k + 1]]: surface.add_vertex(vertex)

func _quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for vertex in [a, b, c, a, c, d]: surface.add_vertex(vertex)

func _tunnel(feature) -> void:
	tunnel_count += 1
	var track = tracks[feature.track_id]
	var start: float = feature.offset - feature.half_length
	var end: float = feature.offset + feature.half_length
	if not track.closed:
		start = maxf(0, start)
		end = minf(track.length(), end)
	var steps := maxi(2, ceili((end - start) / 10))
	var outer := SurfaceTool.new()
	var inner := SurfaceTool.new()
	outer.begin(Mesh.PRIMITIVE_TRIANGLES)
	inner.begin(Mesh.PRIMITIVE_TRIANGLES)
	# One arch profile per step boundary instead of re-sampling every ring.
	var profiles: Array = []
	for i in steps + 1: profiles.append(_arch_profile(track.id, lerpf(start, end, float(i) / steps)))
	for i in steps:
		var a: Array = profiles[i]
		var b: Array = profiles[i + 1]
		for ring in 12:
			_quad(outer, a[0][ring], a[0][ring + 1], b[0][ring + 1], b[0][ring])
			_quad(inner, a[1][ring + 1], a[1][ring], b[1][ring], b[1][ring + 1])
	outer.generate_normals()
	inner.generate_normals()
	_tunnel_shell(outer, Color("e0e8e4") if geometry.season == "winter" else Color("8fa676"), track.id, start, end, steps)
	view._surface(inner, Color("9a907e"))
	var portal := SurfaceTool.new()
	portal.begin(Mesh.PRIMITIVE_TRIANGLES)
	for end_i in 2:
		var profile: Array = profiles[0] if end_i == 0 else profiles[-1]
		for ring in 12:
			if end_i == 0:
				_quad(portal, profile[1][ring], profile[1][ring + 1], profile[0][ring + 1], profile[0][ring])
			else:
				_quad(portal, profile[1][ring], profile[0][ring], profile[0][ring + 1], profile[1][ring + 1])
	portal.generate_normals()
	view._surface(portal, Color("c5bda9"))

## Gap between the visible outer shell and the slightly smaller shell that casts its shadow.
const TUNNEL_SHADOW_INSET := 0.12


## The visible outer shell casts no shadow: with a low sun its curved surface would shade
## itself in triangle stripes (shadow acne). A shell TUNNEL_SHADOW_INSET smaller, drawn only
## into the shadow map, still darkens the inside of the tunnel and the ground beside it.
func _tunnel_shell(outer: SurfaceTool, color: Color, id: int, start: float, end: float, steps: int) -> void:
	var shell := MeshInstance3D.new()
	shell.mesh = outer.commit()
	shell.material_override = view.material(color)
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shell.set_meta("merged", true)
	shell.set_meta("tunnel_shell", true)
	view.static_root.add_child(shell)
	var caster := SurfaceTool.new()
	caster.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = []
	for i in steps + 1:
		var offset := lerpf(start, end, float(i) / steps)
		var at := sample(id, offset)
		var height := rail_height(id, offset)
		var ring: Array[Vector3] = []
		for k in 13: ring.append(_arch_point(at, height, k * PI / 12, false, TUNNEL_SHADOW_INSET))
		rings.append(ring)
	for i in steps:
		for k in 12: _quad(caster, rings[i][k], rings[i][k + 1], rings[i + 1][k + 1], rings[i + 1][k])
	caster.generate_normals()
	var shadow := MeshInstance3D.new()
	shadow.mesh = caster.commit()
	shadow.material_override = view.material(color)
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	shadow.set_meta("merged", true)
	shadow.set_meta("tunnel_shadow", true)
	view.static_root.add_child(shadow)


func _arch(id: int, offset: float, theta: float, inside: bool) -> Vector3:
	return _arch_point(sample(id, offset), rail_height(id, offset), theta, inside)


## Outside and inside points for the 13 ring angles k * PI / 12.
func _arch_profile(id: int, offset: float) -> Array:
	var at := sample(id, offset)
	var height := rail_height(id, offset)
	var outside: Array[Vector3] = []
	var inside: Array[Vector3] = []
	for ring in 13:
		outside.append(_arch_point(at, height, ring * PI / 12, false))
		inside.append(_arch_point(at, height, ring * PI / 12, true))
	return [outside, inside]


func _arch_point(at: Transform2D, height: float, theta: float, inside: bool, inset := 0.0) -> Vector3:
	var across := Vector2(-at.x.y, at.x.x).normalized()
	var width := OPEN_WIDTH if inside else 1.4 - inset
	var y: float = height + sin(theta) * OPEN_HEIGHT if inside else (height + 2.1 - inset) * sin(theta)
	return view.point(at.origin + across * cos(theta) * width / view.SCALE, y)

func _gate(crossing) -> void:
	var arm: Vector2 = CrossingGeometry.arm(crossing.road_direction)
	var pivots: Array = []
	for side in [-1, 1]:
		var at: Vector2 = crossing.transform * CrossingGeometry.post(crossing.road_origin, crossing.road_direction, side)
		var post := Node3D.new()
		view.static_root.add_child(post)
		post.position = view.point(at)
		var pivot := Node3D.new()
		pivot.set_meta("animated", true)
		post.add_child(pivot)
		pivot.position.y = 0.54
		var direction: Vector2 = arm.rotated(crossing.transform.get_rotation()) * side
		pivot.rotation.y = -direction.angle()
		pivot.scale.x = arm.length() / CrossingGeometry.WIDTH
		# Every gate looks alike: assemble the post and arm once, then share.
		if _gate_meshes.is_empty():
			view.box(post, Vector3(0.12, 0.55, 0.12), Vector3(0, 0.275, 0), Color("9a6b55"))
			view.box(pivot, Vector3(1.24, 0.07, 0.07), Vector3(0.62, 0, 0), Color("f3e9cf"))
			for x in [0.2, 0.55, 0.9]: view.box(pivot, Vector3(0.16, 0.075, 0.075), Vector3(x, 0, 0), Color("c96b54"))
			view.pack_meshes(pivot)
			view.pack_meshes(post)
			for node in [post, pivot]:
				for child in node.get_children():
					if child is MeshInstance3D: _gate_meshes.append(child.mesh)
		else:
			for i in 2:
				var part := MeshInstance3D.new()
				part.mesh = _gate_meshes[i]
				part.material_override = view.vertex_material()
				(post if i == 0 else pivot).add_child(part)
		pivots.append(pivot)
	gates[crossing.id] = pivots
	# Initialise the new arms from the record that built them; no shared live
	# feature scan is needed while the static world is being created.
	for pivot in pivots:
		pivot.set_meta("sync_barrier", crossing.barrier)
		pivot.rotation.z = (1.0 - crossing.barrier) * PI * 0.5


func sync_gates(crossings: Array = []) -> void:
	if gates.is_empty(): return
	for crossing in (crossings if not crossings.is_empty() else view.source.read_crossings()):
		var angle: float = (1 - crossing.barrier) * PI * 0.5
		for pivot in gates.get(crossing.id, []):
			# Compare the simulation input, not the stored 32-bit transform:
			# an open arm at PI/2 would otherwise be rewritten every frame.
			if pivot.get_meta("sync_barrier", NAN) == crossing.barrier: continue
			pivot.set_meta("sync_barrier", crossing.barrier)
			pivot.rotation.z = angle


func _index_road_levels() -> void:
	road_levels = RoadLift.levels(crossings, road_curves)


func road_guard_clear(id: int, offset: float) -> bool:
	var length := road_curves[id].get_baked_length()
	for opening in road_levels.get(id, []) + road_junctions.get(id, []):
		if _distance(offset, opening.offset, length, _road_closed(id)) <= opening.half + 4: return false
	return true


func _connect_roads() -> void:
	var scan := RoadLift.ContactScan.new(_road_segments, _road_buckets)
	if view is Node and view.get("incremental_build") == true:
		while not scan.run(CONTACT_SLICE): await _rest()
	else: scan.run()
	road_contact_checks = scan.checks
	var links := RoadLift.links(scan.pairs, road_curves)
	for link in links:
		var angle := absf(road_curves[link[0]].sample_baked_with_rotation(link[1]).x.normalized().cross(road_curves[link[2]].sample_baked_with_rotation(link[3]).x.normalized()))
		if angle < 0.15: continue
		for pair in [[link[0], link[1]], [link[2], link[3]]]:
			if not road_junctions.has(pair[0]): road_junctions[pair[0]] = []
			road_junctions[pair[0]].append({"offset": pair[1], "half": 35.0 / angle})
	RoadLift.spread(links, road_supports, road_height, road_support_ramp)
