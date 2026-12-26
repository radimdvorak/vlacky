extends RefCounted
## Where the posts of junction signs and traffic lights stand on and near
## bridges. Derived only: saved records are resolved from the road topology
## alone (road_signs.gd, traffic_lights.gd) and are never dropped because of
## water or a rail bridge. 2D and 3D read the same anchor from the marks.
##
## Each mark carries "road", "offset" (the road point beside the post),
## "side" (distance from the centre line), "on_bridge" (a road deck carries it)
## and "clear" (false when only the fallback spot was left).
const Crossings := preload("res://scripts/walkway_crossings.gd")
const BridgeProfile := preload("res://scripts/bridge_profile.gd")
const TrafficLights := preload("res://scripts/traffic_lights.gd")
const RoadTraffic := preload("res://scripts/road_traffic.gd")
const RoadCar := preload("res://scripts/road_car.gd")
## A post on a deck stands just outside the 3D guard rail (30.4 px) and well
## clear of the widest vehicle (26.25 px from the centre line).
const DECK_SIDE := 33.0
## Half the drawn 2D deck ribbon.
const DECK_REACH := 36.0
## A post nearer than this to a rail deck centre line stands under the drawn 2D
## deck (its knobs reach 38 px; the 3D deck and piers are narrower).
const RAIL_CLEAR := 38.0
## A rail deck reaches this far past its own ends (pier depth).
const RAIL_END := 8.0
## A slid post keeps this far from the other arms' centre lines and from
## neighbouring posts, and never comes nearer to its junction than MIN_ALONG.
const ARM_CLEAR := 32.0
const POST_GAP := 12.0
const MIN_ALONG := 28.0
const STEP := 2.0
const SAMPLE := 8.0


class Context extends RefCounted:
	var streams
	## road -> [{"low", "high", "center", "half", "closed", "length"}]
	var spans: Dictionary = {}
	## Sampled centre lines: {"points", "box", "road"}.
	var road_decks: Array = []
	var rail_decks: Array = []


## Everything a placement pass reads about bridges and water, built once.
static func context(world) -> Context:
	var result := Context.new()
	if world == null or world._roads == null or world._streams == null: return result
	result.streams = world._streams
	_road_decks(world, result)
	_rail_decks(world, result)
	return result


static func _road_decks(world, result: Context) -> void:
	if world._roads.bridges.is_empty(): return
	var walkways: Array = world._walkways.paths if world._walkways != null else []
	var profiles := Crossings._road_bridge_profiles(world, walkways)
	for road in profiles:
		var curve: Curve2D = world._roads.network.curves[road]
		result.spans[road] = []
		for span in profiles[road]:
			var length: float = span.length
			var low := float(span.center) - float(span.half)
			var high := float(span.center) + float(span.half)
			# The same deck range as the 3D build: level to a near open end.
			if BridgeProfile.flat_end(span, true, length, span.closed): low = 0.0
			if BridgeProfile.flat_end(span, false, length, span.closed): high = length
			result.spans[road].append({"low": low, "high": high, "center": span.center, "half": span.half, "closed": span.closed, "length": length})
			var points := PackedVector2Array()
			var steps := maxi(1, ceili((high - low) / SAMPLE))
			for i in steps + 1:
				var at := lerpf(low, high, float(i) / steps)
				points.append(curve.sample_baked(fposmod(at, length) if span.closed else clampf(at, 0.0, length)))
			result.road_decks.append({"points": points, "box": BridgeProfile.bounds(points), "road": road})


## Manual and stream-made rail bridges alike.
static func _rail_decks(world, result: Context) -> void:
	var features: Array = world._features.filter(func(feature): return feature.kind == "bridge") + world._streams.bridges
	if features.is_empty(): return
	var walkways: Array = world._walkways.paths if world._walkways != null else []
	var surfaces := Crossings.bridge_surfaces(world, walkways)
	var crossings: Array = world.world_state.read_crossings()
	var profiled := 0
	for feature in features:
		var track = feature.attached_track
		if track == null or not is_instance_valid(track): continue
		var length: float = track.length()
		var closed: bool = track.closed
		var low: float = feature.dock_offset - feature.half_length
		var high: float = feature.dock_offset + feature.half_length
		profiled += 1
		if not closed and profiled <= BridgeProfile.MAX_PROFILE_BRIDGES:
			# The same deck range as the 3D build: level to a near open end.
			var span := _stream_rail_span(world, surfaces, crossings, track, feature.dock_offset, feature.half_length)
			if not span.is_empty():
				if BridgeProfile.flat_end(span, true, length, closed): low = 0.0
				if BridgeProfile.flat_end(span, false, length, closed): high = length
		low -= RAIL_END
		high += RAIL_END
		var points := PackedVector2Array()
		var steps := maxi(1, ceili((high - low) / SAMPLE))
		for i in steps + 1:
			var at := lerpf(low, high, float(i) / steps)
			points.append(track.to_global(track.curve.sample_baked(fposmod(at, length) if closed else clampf(at, 0.0, length))))
		result.rail_decks.append({"points": points, "box": BridgeProfile.bounds(points), "track": track, "center": feature.dock_offset, "low": low, "high": high})


## The profile of a rail deck over nothing but a stream, grounded as the 3D
## build grounds it, or {} for any other deck (its ramps always reach the ground).
static func _stream_rail_span(world, surfaces: Dictionary, crossings: Array, track, center: float, half: float) -> Dictionary:
	var length: float = track.length()
	var closed: bool = track.closed
	var id: int = track.get_instance_id()
	var sampler := func(offset: float) -> Vector2: return track.to_global(track.curve.sample_baked(offset))
	var points := BridgeProfile.sample_span(sampler, length, closed, center, half)
	surfaces["work"] = 0
	surfaces["complete"] = true
	var survey := BridgeProfile.rail_survey(surfaces, points, id, center, half, length, closed)
	if not survey.stream or not survey.complete or survey.road or survey.rail or survey.lake or survey.walkway: return {}
	var profile := BridgeProfile.rail_profile_for(BridgeProfile.meadow_rail_target(true), BridgeProfile.meadow_rail_minimum(true),
		BridgeProfile.rail_available(length, closed, center, half, crossings, id), BridgeProfile.Under.MEADOW, 0.0, BridgeProfile.STREAM_RAIL_RAMP)
	var span := {"center": center, "half": half, "height": profile.height, "ramp": profile.ramp, "stream": true}
	var levels: Array = []
	for crossing in crossings:
		if crossing.track_id == id: levels.append(float(crossing.offset))
	var sheds: Array = [false, false]
	var joins: Array = [false, false]
	var rails: Dictionary = world._roads.rail_index()
	for i in 2:
		var end: Vector2 = sampler.call(0.0 if i == 0 else length)
		sheds[i] = world._features.any(func(feature): return feature.kind == "depot" and feature.global_position.distance_to(end) < 4.0)
		var seen := {track: true}
		for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			for segment_id in world._roads.rail_ids_at_index(rails, end + corner * BridgeProfile.JOIN_SEARCH):
				var other = rails.segments[segment_id].track
				if seen.has(other): continue
				seen[other] = true
				if BridgeProfile.end_joins_mid(end, other.curve, other.global_transform, other.closed): joins[i] = true
	BridgeProfile.ground_rail_span(span, levels, length, closed, sheds, joins)
	return span


## Whether the road point `offset` of `road` lies on a road bridge deck.
static func on_deck(ctx: Context, road: int, offset: float) -> bool:
	for span in ctx.spans.get(road, []):
		if span.closed:
			if absf(wrapf(offset - float(span.center), -span.length * 0.5, span.length * 0.5)) <= float(span.half): return true
		elif offset >= float(span.low) and offset <= float(span.high): return true
	return false


## Whether junction `node` itself stands on a road bridge deck.
static func deck_junction(ctx: Context, network, node: int) -> bool:
	for port in network.nodes[node].ports:
		var edge: Dictionary = network.edges[port.edge]
		if on_deck(ctx, edge.road, edge.start if port.direction > 0 else edge.end): return true
	return false


static func _near(decks: Array, point: Vector2, reach: float, skip_road := -1) -> bool:
	for deck in decks:
		if skip_road >= 0 and deck.road == skip_road: continue
		if not deck.box.grow(reach).has_point(point): continue
		var points: PackedVector2Array = deck.points
		for i in points.size() - 1:
			if Geometry2D.get_closest_point_to_segment(point, points[i], points[i + 1]).distance_to(point) < reach: return true
	return false


## Places the posts of `marks` (road_signs.gd or traffic_lights.gd) and returns
## them; `others` are posts already standing elsewhere.
static func place(ctx: Context, network, marks: Array, others: Array = []) -> Array:
	var taken := PackedVector2Array()
	for mark in others: taken.append(mark.position)
	for mark in marks:
		if String(mark.get("kind", "")) == "pedestrian":
			# A pedestrian post belongs to its zebra and never slides.
			mark["on_bridge"] = on_deck(ctx, mark.road, mark.offset)
			mark["clear"] = not _near(ctx.rail_decks, mark.position, RAIL_CLEAR)
		else:
			_place_vehicle(ctx, network, mark, taken)
		taken.append(mark.position)
	return marks


## A sign or vehicle signal slides along its own arm when its usual spot lands
## in water, on a road deck or under a rail bridge. It never slides past the
## usual spot or the nose of a car waiting at the stop line, so a driver there
## still sees it. Without a clear spot it keeps a visible fallback.
static func _place_vehicle(ctx: Context, network, mark: Dictionary, taken: PackedVector2Array) -> void:
	var edge: Dictionary = network.edges[mark.edge]
	var direction: int = mark.direction
	var signal_post := String(mark.get("kind", "")) == "vehicle"
	var usual: float = mark.along
	var approach: float = RoadTraffic.SIGNAL_APPROACH if signal_post else RoadTraffic.JUNCTION_APPROACH
	var furthest: float = maxf(usual, minf(approach, edge.length * 0.3) - RoadCar.HALF_LENGTH)
	furthest = minf(furthest, maxf(usual, edge.length * 0.48))
	var on_water_deck := deck_junction(ctx, network, mark.node)
	var alongs: Array = [usual]
	var shift := STEP
	while usual - shift >= MIN_ALONG or usual + shift <= furthest:
		if usual - shift >= MIN_ALONG: alongs.append(usual - shift)
		if usual + shift <= furthest: alongs.append(usual + shift)
		shift += STEP
	var sides: Array = [float(mark.side)]
	if float(mark.side) > DECK_SIDE: sides.append(DECK_SIDE)
	for side in sides:
		for along in alongs:
			var spot := _spot(network, edge, direction, along, side)
			var deck := on_deck(ctx, edge.road, spot.offset)
			if deck and side > DECK_SIDE:
				spot = _spot(network, edge, direction, along, DECK_SIDE)
				deck = on_deck(ctx, edge.road, spot.offset)
			# A junction on dry ground keeps its posts off the bridge when it can.
			if deck and not on_water_deck: continue
			var moved: bool = along != usual or side != float(mark.side)
			if not _clear(ctx, network, mark, spot.position, deck, moved or on_water_deck, on_water_deck, taken): continue
			_apply(mark, spot, deck, true)
			return
	# Fallback: the usual place along the arm, beside the deck where there is one.
	var fallback := _spot(network, edge, direction, usual, float(mark.side))
	var carried := on_deck(ctx, edge.road, fallback.offset)
	if (carried or on_water_deck) and float(mark.side) > DECK_SIDE:
		fallback = _spot(network, edge, direction, usual, DECK_SIDE)
		carried = on_deck(ctx, edge.road, fallback.offset)
	_apply(mark, fallback, carried, _clear(ctx, network, mark, fallback.position, carried, on_water_deck, on_water_deck, taken))


static func _spot(network, edge: Dictionary, direction: int, along: float, side: float) -> Dictionary:
	var offset: float = edge.start + along if direction > 0 else edge.end - along
	var frame: Transform2D = network.curves[edge.road].sample_baked_with_rotation(offset)
	var outward: Vector2 = frame.x.normalized() * direction
	return {"along": along, "offset": offset, "side": side, "outward": outward,
		"position": frame.origin + Vector2(outward.y, -outward.x) * side}


## `spaced` also keeps the post off the other arms and the neighbouring posts.
static func _clear(ctx: Context, network, mark: Dictionary, point: Vector2, deck: bool, spaced: bool,
		on_water_deck: bool, taken: PackedVector2Array) -> bool:
	if _near(ctx.rail_decks, point, RAIL_CLEAR): return false
	if not deck:
		if not on_water_deck and _near(ctx.road_decks, point, DECK_REACH, mark.road): return false
		if ctx.streams != null and ctx.streams.near_water(point): return false
	if not spaced: return true
	for other in taken:
		if other.distance_to(point) < POST_GAP: return false
	var ports: Array = network.nodes[mark.node].ports
	for j in ports.size():
		if j == int(mark.arm): continue
		var port: Dictionary = ports[j]
		var edge: Dictionary = network.edges[port.edge]
		var curve: Curve2D = network.curves[edge.road]
		var reach := minf(128.0, edge.length * 0.5)
		var s := 0.0
		while s <= reach:
			if curve.sample_baked(edge.start + s if port.direction > 0 else edge.end - s).distance_to(point) < ARM_CLEAR: return false
			s += STEP
	return true


static func _apply(mark: Dictionary, spot: Dictionary, deck: bool, clear: bool) -> void:
	mark["along"] = spot.along
	mark["offset"] = spot.offset
	mark["side"] = spot.side
	mark["position"] = spot.position
	mark["facing"] = spot.outward
	mark["on_bridge"] = deck
	mark["clear"] = clear
