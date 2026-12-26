extends RefCounted
## Derived bridge heights from the surfaces under the deck. The 2D simulation and
## the saved world never change: the 3D infrastructure and the walkway crossings
## only read the same rules, so a board deck is kept off a real bridge ramp.
##
## A bridge takes the highest category under its whole deck. Its natural ramp
## keeps the pleasant RAIL_RAMP / RAIL_HEIGHT slope; when an open track end or a
## level crossing leaves less room, the deck is lowered down to the safe minimum
## of that category instead of making the ramp unnaturally steep.

enum Under { MEADOW, WALKWAY, LAKE, ROAD, RAIL }

const RAIL_HEIGHT := 2.1
const RAIL_RAMP := 260.0
const ROAD_HEIGHT := 0.35
const ROAD_RAMP := 70.0
## A rail deck over a stream only clears the folded rig: lower than a meadow
## bridge, with a longer ramp so a train climbs it gently (about 13 degrees).
## The minimum keeps 0.02 between its beam and the bow riding on the water.
const STREAM_RAIL_TARGET := 0.44
const STREAM_RAIL_MINIMUM := 0.43
const STREAM_RAIL_RAMP := 140.0
const STREAM_ROAD_HEIGHT := 0.47
## About 17 degrees at the steepest point of the road ramp.
const STREAM_ROAD_RAMP := 115.0
const STREAM_WALK_HEIGHT := 0.35
const STREAM_WALK_RAMP := 48.0
const STREAM_HALF := 20.0
## Beam depth of the decks a boat can pass under, measured down from the travel
## surface. The thinner stream rail beam leaves 0.43 - 0.12 = 0.31 above the
## water, 0.02 over the highest bob of the bow (StreamNetwork.BOAT_REACH).
const DECK_BEAM := {"rail": 0.12, "road": 0.13, "walk": 0.04}
## Every other rail deck keeps its original deeper beam.
const RAIL_BEAM := 0.18
const STREAM_DECK_HALF := {"rail": 24.0, "road": 30.0, "walk": 13.0}
## A road deck is over a stream wherever the road gets a bridge for the water:
## half the bank (26) and half the 2D road (26). Its beam reaches the water there.
const ROAD_STREAM_REACH := 52.0
## A piece of track, road or path lying on the ground is only as wide as its
## real surface: the 3D asphalt (28, the 2D road 26), the rail bed, and a
## footpath as a thin line on the ground.
const GROUND_HALF := {"rail": 19.0, "road": 28.0, "walk": 0.0}
## Below this a deck point lies on the ground, not on a bridge.
const GROUND_HEIGHT := 0.01
## Map units of ramp for one unit of 3D height.
const RAMP_PER_HEIGHT := RAIL_RAMP / RAIL_HEIGHT
## Clear space kept between a bridge ramp and a level crossing.
const LEVEL_MARGIN := 20.0
const STREAM_RAIL_LEVEL_CLEAR := STREAM_RAIL_RAMP + LEVEL_MARGIN
const STREAM_ROAD_LEVEL_CLEAR := STREAM_ROAD_RAMP + LEVEL_MARGIN
## An open track or road end nearer than this share of a stream ramp keeps the
## deck level up to the end (a pier carries it) instead of forming a cliff.
const FLAT_END_SHARE := 0.7
## An older world can have a level crossing inside a stream ramp. The ramp then
## ends before the crossing, but it is never squeezed below this length unless
## the crossing asphalt itself is nearer: the road across the rails stays level.
const LEGACY_LEVEL_RAMP := 60.0
## Half the asphalt a level crossing lays across the rails.
const LEVEL_ROAD_HALF := 28.0
## Platforms and engine sheds stay this far past a stream rail deck (its ramp).
const STATION_RAMP_CLEAR := STREAM_RAIL_RAMP
## A deck over a lake over only water keeps the full mast and the people in
## the boat: its beam underside stays over the highest occupied boat (a seated
## figure in winter dress, hopping, on the bobbing hull) and over the raised
## mast with its pennant, each with reserve. No stream ramp, no thin beam.
const LAKE_RAIL_HEIGHT := 1.19
const ROAD_LAKE_HEIGHT := 1.14
const ROAD_LAKE_MINIMUM := 1.14

const RAIL_TARGET := [0.55, 1.00, LAKE_RAIL_HEIGHT, 1.40, 1.60]
const RAIL_MINIMUM := [0.35, 0.88, LAKE_RAIL_HEIGHT, 1.25, 1.55]
## The same clearance past a deck over a lake follows the lake deck ramp.
const LAKE_RAIL_RAMP := LAKE_RAIL_HEIGHT * RAMP_PER_HEIGHT

## Half widths in map units of what the 3D deck crosses. The rail deck is about
## 0.95 3D units wide (48 map units), a road 28, a footpath 20 and a rail bed 38.
const DECK_HALF := 24.0
const ROAD_HALF := 14.0
const WALKWAY_HALF := 10.0
const TRACK_HALF := 19.0
const ROAD_REACH := DECK_HALF + ROAD_HALF
const WALKWAY_REACH := DECK_HALF + WALKWAY_HALF
const TRACK_REACH := DECK_HALF + TRACK_HALF

## A bridge deck is sampled this often; the step grows on an extremely long deck.
const SAMPLE_STEP := 8.0
const MAX_SAMPLES := 160
## Work caps: an extreme saved world stays responsive. A lower category found
## before the cap is still a safe, if less precise, answer.
const MAX_WORK := 48000
const CELL := 128.0
const MAX_QUERY_CELLS := 512
## A stretch of the same track this close to the deck is the bridge itself.
## The deck scan reaches sideways too, so its own approach near the deck ends
## must be skipped as well.
const SELF_CLEARANCE := TRACK_REACH + 40.0
## A pathological world cannot scan thousands of bridge decks on every edit.
const MAX_PROFILE_BRIDGES := 256


## The profile of a rail bridge whose highest surface is `under`. `base` is the
## height of that surface above the terrain: the deck must clear the surface,
## not just the ground under it.
static func rail_profile(under: int, available: float, base := 0.0) -> Dictionary:
	return rail_profile_for(RAIL_TARGET[under] + base, RAIL_MINIMUM[under] + base, available, under, base)


## A profile from the already combined target/minimum needs of every surface
## under one deck. A raised road and a ground rail must not erase each other.
## `min_ramp` keeps a low stream deck from climbing faster than its gentle ramp.
static func rail_profile_for(target: float, minimum: float, available: float,
		under := Under.MEADOW, base := 0.0, min_ramp := 0.0) -> Dictionary:
	var height := target
	var ideal := target * RAMP_PER_HEIGHT
	if is_finite(available) and available < ideal:
		height = clampf(available / RAMP_PER_HEIGHT, minimum, target)
	return {"height": height, "ramp": maxf(height * RAMP_PER_HEIGHT, min_ramp),
		"target": target, "minimum": minimum, "under": under, "base": base, "stream": min_ramp > 0.0}


static func meadow_rail_target(over_stream: bool) -> float:
	return STREAM_RAIL_TARGET if over_stream else RAIL_TARGET[Under.MEADOW]


static func meadow_rail_minimum(over_stream: bool) -> float:
	return STREAM_RAIL_MINIMUM if over_stream else RAIL_MINIMUM[Under.MEADOW]


## The gentle stream ramp applies only to a deck over nothing but a stream: a
## road, a rail, a footpath or a lake below keeps its own taller profile.
static func stream_rail_ramp(survey: Dictionary, under: int) -> float:
	return STREAM_RAIL_RAMP if bool(survey.stream) and under == Under.MEADOW and bool(survey.complete) else 0.0


## The shortened ramp of an older world's stream bridge toward a level crossing
## `room` units past the deck edge. `footprint` is how far the crossing surface
## reaches toward the deck from `room`; the ramp never enters it.
static func legacy_level_ramp(ramp: float, room: float, footprint := 0.0) -> float:
	var length := maxf(room - LEVEL_MARGIN, minf(LEGACY_LEVEL_RAMP, room))
	return clampf(minf(length, room - footprint), 1.0, ramp)


## The ramp length on one side of a span.
static func side_ramp(span: Dictionary, before: bool) -> float:
	return float(span.get("ramp_before", span.ramp)) if before else float(span.get("ramp_after", span.ramp))


## Room between the deck edge and an open end on one side; INF on a loop.
static func end_room(span: Dictionary, before: bool, length: float, closed: bool) -> float:
	if closed: return INF
	return float(span.center) - float(span.half) if before else length - float(span.center) - float(span.half)


## Whether a stream deck stays level up to a near open end on that side. A side
## marked grounded (an engine shed, a switch, a level crossing in the way)
## always reaches the ground.
static func flat_end(span: Dictionary, before: bool, length: float, closed: bool) -> bool:
	if bool(span.get(grounded_key(before), false)): return false
	return bool(span.get("stream", false)) and end_room(span, before, length, closed) < side_ramp(span, before) * FLAT_END_SHARE


static func grounded_key(before: bool) -> String:
	return "grounded_before" if before else "grounded_after"


## Grounds a stream road deck the way an older world needs: a level crossing
## ({"offset", "half"}) in the longer stream ramp ends the ramp before its
## footprint instead of the ramp being cut by the crossing's easing.
static func ground_road_span(span: Dictionary, levels: Array, center: float, half: float, length: float, closed: bool) -> void:
	for level in levels:
		var delta := float(level.offset) - center
		if closed: delta = wrapf(delta, -length * 0.5, length * 0.5)
		if absf(delta) <= half: continue
		var room := absf(delta) - half - float(level.half)
		if room >= float(span.ramp) + LEVEL_MARGIN: continue
		var side := "ramp_before" if delta < 0.0 else "ramp_after"
		# A crossing touching the deck edge ends the deck there: no level deck
		# may continue past it toward an open end.
		var ramp := 1.0 if room <= 0.0 else legacy_level_ramp(span.ramp, room)
		span[side] = minf(float(span.get(side, span.ramp)), ramp)
		span[grounded_key(delta < 0.0)] = true


## Grounds a stream rail deck: a level crossing at one of `levels` (offsets on
## its track) in the approach, an engine shed at an open end or a switch there.
## `sheds` and `joins` are [start, end].
static func ground_rail_span(span: Dictionary, levels: Array, length: float, closed: bool, sheds: Array, joins: Array) -> void:
	# Older worlds can have a crossing in this approach. The ramp ends before the
	# crossing asphalt and stays down beyond it. A taller deck over a road, rail
	# or lake keeps the ordinary crossing easing.
	for offset in levels:
		var delta := float(offset) - float(span.center)
		if closed: delta = wrapf(delta, -length * 0.5, length * 0.5)
		var gap := absf(delta) - float(span.half)
		if gap <= 0.0 or gap >= float(span.ramp) + LEVEL_MARGIN: continue
		var side := "ramp_before" if delta < 0.0 else "ramp_after"
		span[side] = minf(float(span.get(side, span.ramp)), legacy_level_ramp(span.ramp, gap, LEVEL_ROAD_HALF))
		span[grounded_key(delta < 0.0)] = true
	if closed: return
	for i in 2:
		var before := i == 0
		var room := end_room(span, before, length, closed)
		var side := "ramp_before" if before else "ramp_after"
		if sheds[i]:
			# An engine shed stands on the ground: the ramp reaches the ground
			# at its doors instead of staying level into the shed.
			span[side] = minf(float(span.get(side, span.ramp)), maxf(1.0, room - SHED_LENGTH))
			span[grounded_key(before)] = true
		elif joins[i]:
			# A branch leaving a switch: a level deck would ride over the main
			# line, so the ramp reaches the ground at the switch.
			span[side] = minf(float(span.get(side, span.ramp)), maxf(1.0, room))
			span[grounded_key(before)] = true


## A track end this close to another track runs into it.
const JOIN_REACH := 2.0
## How far around a track end to look for candidate tracks: farther than any
## straight piece of a rail index strays from its curve.
const JOIN_SEARCH := 16.0


## Whether an open track end at `end` joins the track `curve` away from its ends
## (a switch). Read from the curve itself, so the 3D build and the 2D posts agree
## whatever pieces their own indexes cut the rails into.
static func end_joins_mid(end: Vector2, curve: Curve2D, transform: Transform2D, closed: bool) -> bool:
	var local := transform.affine_inverse() * end
	var offset := curve.get_closest_offset(local)
	if curve.sample_baked(offset).distance_to(local) > JOIN_REACH: return false
	return closed or (offset > 4.0 and offset < curve.get_baked_length() - 4.0)


## Length of an engine shed: a ramp ends at its doors.
const SHED_LENGTH := 70.0


## Streams clear the folded rig; a lake still clears the full mast and its
## passengers (see LAKE_RAIL_HEIGHT).
static func road_profile(over_lake: bool, available: float, over_stream := false) -> Dictionary:
	if not over_lake:
		var deck := STREAM_ROAD_HEIGHT if over_stream else ROAD_HEIGHT
		return {"height": deck, "ramp": STREAM_ROAD_RAMP if over_stream else ROAD_RAMP,
			"target": deck, "minimum": deck, "lake": false, "stream": over_stream}
	var height := ROAD_LAKE_HEIGHT
	var ideal := ROAD_LAKE_HEIGHT * RAMP_PER_HEIGHT
	if is_finite(available) and available < ideal:
		height = clampf(available / RAMP_PER_HEIGHT, ROAD_LAKE_MINIMUM, ROAD_LAKE_HEIGHT)
	return {"height": height, "ramp": height * RAMP_PER_HEIGHT,
		"target": ROAD_LAKE_HEIGHT, "minimum": ROAD_LAKE_MINIMUM, "lake": true, "stream": false}


## Ramp room on the tighter side of a rail bridge. Open ends limit both sides;
## a level crossing blocks the side it stands on minus its safety margin.
static func rail_available(length: float, closed: bool, center: float, half: float,
		crossings: Array, track_id: int) -> float:
	var left := INF
	var right := INF
	if not closed:
		left = maxf(0.0, center - half)
		right = maxf(0.0, length - center - half)
	for crossing in crossings:
		if int(crossing.track_id) != track_id:
			continue
		var delta: float = center - float(crossing.offset)
		if closed:
			var along := fposmod(delta, length)
			left = minf(left, along - half - LEVEL_MARGIN)
			right = minf(right, length - along - half - LEVEL_MARGIN)
		elif delta >= 0.0:
			left = minf(left, delta - half - LEVEL_MARGIN)
		else:
			right = minf(right, -delta - half - LEVEL_MARGIN)
	if not is_finite(left) and not is_finite(right):
		return INF
	return maxf(0.0, minf(left, right))


## The same room for a road bridge, measured from the road level crossings.
static func road_available(length: float, closed: bool, center: float, half: float,
		levels: Array) -> float:
	var left := INF
	var right := INF
	if not closed:
		left = maxf(0.0, center - half)
		right = maxf(0.0, length - center - half)
	for level in levels:
		var delta: float = center - float(level.offset)
		var clear: float = half + float(level.half) + LEVEL_MARGIN
		if closed:
			var along := fposmod(delta, length)
			left = minf(left, along - clear)
			right = minf(right, length - along - clear)
		elif delta >= 0.0:
			left = minf(left, delta - clear)
		else:
			right = minf(right, -delta - clear)
	if not is_finite(left) and not is_finite(right):
		return INF
	return maxf(0.0, minf(left, right))


## World-space samples along a bridge deck, at most MAX_SAMPLES of them.
static func sample_span(sample: Callable, length: float, closed: bool,
		center: float, half: float) -> PackedVector2Array:
	var span := half * 2.0
	var steps := mini(MAX_SAMPLES, maxi(1, ceili(span / SAMPLE_STEP)))
	var points := PackedVector2Array()
	for i in steps + 1:
		var offset := center - half + span * i / steps
		offset = fposmod(offset, length) if closed else clampf(offset, 0.0, length)
		points.append(sample.call(offset))
	return points


## The deck height of one set of spans at an offset. Shared by the 3D build and
## the 2D walkway crossings so both see the same bridge footprint.
static func span_height(spans: Array, offset: float, length: float, closed: bool) -> float:
	var height := 0.0
	for span in spans:
		var delta := offset - float(span.center)
		if closed: delta = wrapf(delta, -length * 0.5, length * 0.5)
		var d := absf(delta)
		var before := delta < 0.0
		var ramp := side_ramp(span, before)
		if not closed:
			if flat_end(span, before, length, closed):
				height = maxf(height, span.height)
				continue
			ramp = maxf(1, minf(ramp, end_room(span, before, length, closed)))
		height = maxf(height, span.height * (1 - smoothstep(0, ramp, maxf(0, d - span.half))))
	return height


## Empty surface set for one 3D build or one walkway rebuild.
static func surfaces() -> Dictionary:
	return {"roads": [], "walkways": [], "lakes": [], "streams": [], "rails": [], "rail_buckets": {}, "work": 0, "complete": true}


static func add_path(surfaces: Dictionary, key: String, points: PackedVector2Array) -> void:
	if points.size() < 2:
		return
	surfaces[key].append({"points": points, "bounds": bounds(points)})


static func use_rails(surfaces: Dictionary, segments: Array, buckets: Dictionary) -> void:
	surfaces["rails"] = segments
	surfaces["rail_buckets"] = buckets


static func bounds(points: PackedVector2Array) -> Rect2:
	if points.is_empty():
		return Rect2()
	var box := Rect2(points[0], Vector2.ZERO)
	for point in points:
		box = box.expand(point)
	return box


## The highest surface under `points` (a sampled deck). Rail wins over a road,
## a road over a lake, and a lake over a footpath; a plain meadow is the default.
static func rail_category(surfaces: Dictionary, points: PackedVector2Array, track_id: int,
		center: float, half: float, length: float, closed: bool) -> int:
	if rail_under(surfaces, points, TRACK_REACH, track_id, center, half, length, closed):
		return Under.RAIL
	var under := Under.MEADOW
	if path_under(surfaces, "roads", points, ROAD_REACH):
		under = Under.ROAD
	elif in_lake(surfaces, points, DECK_HALF):
		under = Under.LAKE
	elif path_under(surfaces, "walkways", points, WALKWAY_REACH):
		under = Under.WALKWAY
	# Incomplete scanning is never an empty meadow: keep the conservative
	# maximum so a missed rail cannot leave a deck too low.
	return Under.RAIL if not bool(surfaces.get("complete", true)) else under


## Which surfaces are present under a deck. Unlike rail_category this does not
## stop at the highest one: a raised road under one part must still add its own
## base even when a ground rail under another part wins the category.
static func rail_survey(surfaces: Dictionary, points: PackedVector2Array, track_id: int,
		center: float, half: float, length: float, closed: bool) -> Dictionary:
	var found := {"rail": false, "road": false, "lake": false, "walkway": false, "stream": false, "complete": true}
	found.rail = rail_under(surfaces, points, TRACK_REACH, track_id, center, half, length, closed)
	found.road = path_under(surfaces, "roads", points, ROAD_REACH)
	found.lake = in_lake(surfaces, points, DECK_HALF)
	found.walkway = path_under(surfaces, "walkways", points, WALKWAY_REACH)
	found.stream = path_under(surfaces, "streams", points, DECK_HALF + STREAM_HALF)
	found.complete = bool(surfaces.get("complete", true))
	return found


static func rail_under(surfaces: Dictionary, points: PackedVector2Array, reach: float,
		exclude_track: int, center: float, half: float, length: float, closed: bool) -> bool:
	if points.is_empty():
		return false
	var box := bounds(points).grow(reach)
	var rails: Array = surfaces["rails"]
	if rails.is_empty():
		return false
	var buckets: Dictionary = surfaces["rail_buckets"]
	var seen := {}
	for cell in _cells(box, surfaces):
		for id in buckets.get(cell, []):
			if seen.has(id):
				continue
			seen[id] = true
			if not _spend(surfaces):
				return false
			var segment: Dictionary = rails[id]
			var a: Vector2 = segment.a
			var b: Vector2 = segment.b
			if not Rect2(a, Vector2.ZERO).expand(b).grow(reach).intersects(box):
				continue
			if int(segment.track_id) == exclude_track and \
					_arc_distance(float(segment.offset), center, length, closed) <= half + SELF_CLEARANCE:
				continue
			if _near_polyline(surfaces, points, a, b, reach):
				return true
	return false


static func path_under(surfaces: Dictionary, key: String, points: PackedVector2Array,
		reach: float) -> bool:
	if points.is_empty():
		return false
	var box := bounds(points).grow(reach)
	for path in surfaces[key]:
		if not _spend(surfaces):
			return false
		var path_bounds: Rect2 = path.bounds
		if not path_bounds.grow(reach).intersects(box):
			continue
		var line: PackedVector2Array = path.points
		for i in line.size() - 1:
			if not _spend(surfaces):
				return false
			var a: Vector2 = line[i]
			var b: Vector2 = line[i + 1]
			if not Rect2(a, Vector2.ZERO).expand(b).grow(reach).intersects(box):
				continue
			if _near_polyline(surfaces, points, a, b, reach):
				return true
	return false


## Whether a lake reaches under the deck. `reach` is the half width of the deck:
## a shore crossing under the deck edge counts, not only water on the centre line.
## Whole deck segments are tested against the shore, so a tip between two samples
## cannot slip through.
static func in_lake(surfaces: Dictionary, points: PackedVector2Array, reach: float) -> bool:
	if points.is_empty():
		return false
	var box := bounds(points)
	var squared := reach * reach
	for lake in surfaces["lakes"]:
		if not _spend(surfaces):
			return false
		if not lake.bounds.grow(reach).intersects(box):
			continue
		var polygon: PackedVector2Array = lake.points
		for i in points.size():
			if not _spend(surfaces):
				return false
			if Geometry2D.is_point_in_polygon(points[i], polygon):
				return true
		for i in points.size() - 1:
			if not _spend(surfaces):
				return false
			var a: Vector2 = points[i]
			var b: Vector2 = points[i + 1]
			for j in polygon.size():
				if not _spend(surfaces):
					return false
				var c: Vector2 = polygon[j]
				var d: Vector2 = polygon[(j + 1) % polygon.size()]
				if Geometry2D.segment_intersects_segment(a, b, c, d) != null:
					return true
				if _segment_distance_squared(a, b, c, d) <= squared:
					return true
	return false


static func _segment_distance_squared(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> float:
	var best := INF
	for point in [a, b]:
		best = minf(best, Geometry2D.get_closest_point_to_segment(point, c, d).distance_squared_to(point))
	for point in [c, d]:
		best = minf(best, Geometry2D.get_closest_point_to_segment(point, a, b).distance_squared_to(point))
	return best


static func _near_polyline(surfaces: Dictionary, points: PackedVector2Array,
		a: Vector2, b: Vector2, reach: float) -> bool:
	var squared := reach * reach
	for point in points:
		if not _spend(surfaces):
			return false
		if Geometry2D.get_closest_point_to_segment(point, a, b).distance_squared_to(point) <= squared:
			return true
	return false


static func _spend(surfaces: Dictionary) -> bool:
	surfaces["work"] = int(surfaces["work"]) + 1
	if int(surfaces["work"]) <= MAX_WORK:
		return true
	surfaces["complete"] = false
	return false


static func _cells(box: Rect2, surfaces: Dictionary) -> Array:
	var cells: Array = []
	var low := Vector2i((box.position / CELL).floor())
	var high := Vector2i((box.end / CELL).floor())
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			cells.append(Vector2i(x, y))
			if cells.size() >= MAX_QUERY_CELLS:
				surfaces["complete"] = false
				return cells
	return cells


static func _arc_distance(a: float, b: float, length: float, closed: bool) -> float:
	return absf(fposmod(a - b + length * 0.5, length) - length * 0.5) if closed else absf(a - b)
