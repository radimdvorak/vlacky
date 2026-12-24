extends RefCounted
## Raised road decks and ramps as the Free Drive car meets them. Heights come
## from the same Infrastructure that renders them. A car that drives up a ramp
## from its foot is carried by the deck (soft side rails, water below ignored);
## any other car meets the ramp as a bank and passes under a high enough deck.
## Nothing here is saved, and the queries allocate nothing while driving.

const Infrastructure := preload("res://scripts/view3d/infrastructure.gd")
const SCALE := preload("res://scripts/world_scale.gd").SCALE

## Heights are 3D view units, distances map units.
const GROUND := 0.03
## An earth bank this high stops a car that did not come up the ramp.
const BANK := 0.12
## A deck this high clears the toy car underneath.
const UNDERPASS := 0.42
## Half the carried width; the rendered side rails stand at 29.
const DECK_HALF := 27.5
## Half the width of the rendered ramp bank.
const BANK_HALF := 26.0
## A car picks a ramp up by crossing this height on its way up the road; past it
## nothing lifts a car that slanted in from the side.
const ENTRY_LOW := 0.05
## The deck beam below the road surface and the side rails above it, as
## `Infrastructure` renders them.
const BEAM_DEPTH := 0.13
const BEAM_HALF := 30.0
const RAIL_OFFSET := 29.0
const RAIL_HALF := 1.5
const RAIL_TOP := 0.32
## The Chase eye stays this much further off a surface than its near plane, as
## it does off the ground.
const SURFACE_CLEAR := 0.02
## Cosine of the widest angle between the motion and the uphill direction.
const ENTRY_ALIGN := 0.6
## Heights this close belong to the same deck under one car.
const SAME_DECK := 0.25
## A carried car keeps following its own road this far along, whatever the
## height does, so a very short ramp cannot shake it off.
const FOLLOW := 24.0
const STEP := 8.0
const CELL := 48.0
const REACH := 40.0
const ALONG_SLACK := 3.0


class Support extends RefCounted:
	var road := -1
	var offset := 0.0
	var height := 0.0


var _road := PackedInt32Array()
var _from := PackedFloat32Array()
var _to := PackedFloat32Array()
var _a := PackedVector2Array()
var _b := PackedVector2Array()
var _ha := PackedFloat32Array()
var _hb := PackedFloat32Array()
## The segment is a rendered deck, not an earth bank.
var _deck := PackedByteArray()
## Bit 1: the deck stops in the air at `a`; bit 2: at `b`. Bit 4: the renderer
## leaves the side rails out here.
var _open := PackedByteArray()
var _cells: Dictionary = {}
## Marks the segments one camera ray has already tested.
var _seen := PackedInt32Array()
var _stamp := 0

## Result of the last `_project`: position along the segment (map units past `a`,
## unclamped), distance to the clamped closest point, and the height there.
var _along := 0.0
var _distance := 0.0
var _height := 0.0
var _closest := Vector2.ZERO
## Result of the last `guard` or `bank`: the way back to the free side.
var normal := Vector2.ZERO


func clear() -> void:
	_road.clear()
	_from.clear()
	_to.clear()
	_a.clear()
	_b.clear()
	_ha.clear()
	_hb.clear()
	_deck.clear()
	_open.clear()
	_cells.clear()
	_seen.clear()


func is_empty() -> bool:
	return _road.is_empty()


## `infrastructure` must be configured from the same geometry.
func build(infrastructure: Infrastructure) -> void:
	clear()
	var ids: Array = infrastructure.road_spans.keys()
	for id in infrastructure.road_supports.keys():
		if not ids.has(id): ids.append(id)
	ids.sort()
	for id: int in ids:
		if id < 0 or id >= infrastructure.road_curves.size(): continue
		var curve: Curve2D = infrastructure.road_curves[id]
		var length := curve.get_baked_length()
		var closed := curve.get_point_position(0).is_equal_approx(curve.get_point_position(curve.point_count - 1))
		var spans: Array = infrastructure.road_spans.get(id, [])
		var offsets := infrastructure.road_offsets(id, STEP)
		var previous := infrastructure.road_height(id, offsets[0])
		for i in offsets.size() - 1:
			var from := offsets[i]
			var to := offsets[i + 1]
			var low := previous
			var high := infrastructure.road_height(id, to)
			previous = high
			if to - from < 0.01 or maxf(low, high) <= GROUND: continue
			var open := 0
			if not closed and from <= 0.01 and low > GROUND: open |= 1
			if not closed and to >= length - 0.01 and high > GROUND: open |= 2
			if not (infrastructure.road_guard_clear(id, from) and infrastructure.road_guard_clear(id, to)): open |= 4
			_add(id, from, to, curve.sample_baked(from), curve.sample_baked(to), low, high,
				infrastructure._under_deck(spans, (from + to) * 0.5, length, closed), open)


func _add(road: int, from: float, to: float, a: Vector2, b: Vector2, low: float, high: float, deck: bool, open: int) -> void:
	var index := _road.size()
	_road.append(road)
	_from.append(from)
	_to.append(to)
	_a.append(a)
	_b.append(b)
	_ha.append(low)
	_hb.append(high)
	_deck.append(1 if deck else 0)
	_open.append(open)
	_seen.append(0)
	var bounds := Rect2(a, b - a).abs().grow(REACH)
	var first := Vector2i((bounds.position / CELL).floor())
	var last := Vector2i((bounds.end / CELL).floor())
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var key := Vector2i(x, y)
			if not _cells.has(key): _cells[key] = PackedInt32Array()
			var bucket: PackedInt32Array = _cells[key]
			bucket.append(index)
			_cells[key] = bucket


func _project(index: int, point: Vector2) -> void:
	var a := _a[index]
	var span := _b[index] - a
	var length := span.length()
	var axis := span / maxf(length, 0.001)
	_along = (point - a).dot(axis)
	var clamped := clampf(_along, 0.0, length)
	_closest = a + axis * clamped
	_distance = point.distance_to(_closest)
	_height = lerpf(_ha[index], _hb[index], clamped / maxf(length, 0.001))


## The nearest segment to `point` whose height there is within SAME_DECK of
## `near_height` (any height when it is negative) or which continues
## `near_road` around `near_offset`; -1 when there is none. Leaves `_project`'s
## results for the returned segment.
func _nearest(point: Vector2, near_height: float, near_road := -1, near_offset := 0.0, required_road := -1) -> int:
	var bucket = _cells.get(Vector2i((point / CELL).floor()))
	if bucket == null: return -1
	var best := -1
	var best_distance := INF
	for index: int in bucket:
		if required_road >= 0 and _road[index] != required_road: continue
		_project(index, point)
		if near_height >= 0.0 and absf(_height - near_height) > SAME_DECK \
			and (_road[index] != near_road or absf(_from[index] - near_offset) > FOLLOW): continue
		if _distance >= best_distance: continue
		best = index
		best_distance = _distance
	if best >= 0: _project(best, point)
	return best


## The raised deck a car standing at `point` is on, or null. `near_height`
## picks between decks crossing above one another; `height` is what the caller
## already knows from the road the car stood on.
func support_at(point: Vector2, near_height := -1.0, required_road := -1) -> Support:
	var index := _nearest(point, near_height, -1, 0.0, required_road)
	if index < 0 or _distance > DECK_HALF or _height <= GROUND: return null
	var support := Support.new()
	_take(support, index)
	return support


func _take(support: Support, index: int) -> void:
	var length := _a[index].distance_to(_b[index])
	support.road = _road[index]
	support.offset = lerpf(_from[index], _to[index], clampf(_along / maxf(length, 0.001), 0.0, 1.0))
	support.height = _height


## Follows the carried car's centre along the deck.
func update(support: Support, center: Vector2) -> void:
	var index := _nearest(center, support.height, support.road, support.offset)
	if index >= 0 and _distance <= DECK_HALF + 4.0: _take(support, index)
	else: support.height = 0.0


## Picking up a ramp: the middle of the car crosses the low boundary uphill,
## within the same road before and after, with the leading end further up. A car
## coming from the side or from under the deck never satisfies all of that.
func entry(from: Vector2, center: Vector2, lead: Vector2, motion: Vector2, half_width: float) -> Support:
	var lead_index := _nearest(lead, -1.0)
	if lead_index < 0 or _distance > half_width or _height <= GROUND: return null
	var lead_road := _road[lead_index]
	var lead_height := _height
	var lead_point := _closest
	var index := _nearest(from, -1.0)
	if index < 0 or _distance > half_width or _height > ENTRY_LOW: return null
	var road := _road[index]
	if lead_road != road: return null
	index = _nearest(center, -1.0)
	if index < 0 or _road[index] != road or _distance > half_width or _height <= ENTRY_LOW or lead_height <= _height + 0.002: return null
	var uphill := lead_point - _closest
	if uphill.length_squared() < 1.0 or motion.dot(uphill.normalized()) < ENTRY_ALIGN: return null
	var support := Support.new()
	_take(support, index)
	return support


## Deck beams, earth ramps and side rails as the Chase arm meets them: the first
## hit along the ray as a length fraction, at most `hit`. A ray going up from
## below a deck to look over it is left alone, as passing under always was.
func camera_fraction(from: Vector3, to: Vector3, margin: float, hit: float) -> float:
	var a := Vector2(from.x, from.z) / SCALE
	var b := Vector2(to.x, to.z) / SCALE
	var reach := margin / SCALE
	var low := Vector2i((a.min(b) / CELL).floor())
	var high := Vector2i((a.max(b) / CELL).floor())
	var lowest := minf(from.y, to.y) - margin
	var highest := maxf(from.y, to.y) + margin
	_stamp += 1
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var bucket = _cells.get(Vector2i(x, y))
			if bucket == null: continue
			for index: int in bucket:
				if _seen[index] == _stamp: continue
				_seen[index] = _stamp
				var top := maxf(_ha[index], _hb[index]) + SURFACE_CLEAR
				# An earth ramp is solid down to the ground, a deck is only its beam.
				var bottom := minf(_ha[index], _hb[index]) - BEAM_DEPTH if _deck[index] == 1 else 0.0
				if bottom > highest or top + RAIL_TOP < lowest: continue
				var start := _a[index]
				var span := _b[index] - start
				var length := span.length()
				var axis := span / maxf(length, 0.001)
				var side := axis.orthogonal()
				var along := clip_axis((a - start).dot(axis), (b - a).dot(axis), -reach - 2.0, length + reach + 2.0)
				var across := (a - start).dot(side)
				var drift := (b - a).dot(side)
				hit = _slab(from.y, to.y, bottom - margin, top + margin, along,
					clip_axis(across, drift, -BEAM_HALF - reach, BEAM_HALF + reach), hit)
				if _deck[index] == 0 or _open[index] & 4: continue
				for rail in 2:
					var offset := RAIL_OFFSET if rail == 0 else -RAIL_OFFSET
					hit = _slab(from.y, to.y, bottom - margin, top - SURFACE_CLEAR + RAIL_TOP + margin, along,
						clip_axis(across, drift, offset - RAIL_HALF - reach, offset + RAIL_HALF + reach), hit)
	return hit


static func _slab(from_y: float, to_y: float, bottom: float, top: float, along: Vector2, across: Vector2, hit: float) -> float:
	if from_y < bottom and to_y > top: return hit
	var height := clip_axis(from_y, to_y - from_y, bottom, top)
	var first := maxf(0.0, maxf(height.x, maxf(along.x, across.x)))
	var last := minf(hit, minf(height.y, minf(along.y, across.y)))
	return first if first <= last else hit


## The part of a line `start + delta * t` within [low, high], as a range of `t`.
static func clip_axis(start: float, delta: float, low: float, high: float) -> Vector2:
	if absf(delta) < 0.000001:
		return Vector2(-INF, INF) if start >= low and start <= high else Vector2(INF, -INF)
	var a := (low - start) / delta
	var b := (high - start) / delta
	return Vector2(minf(a, b), maxf(a, b))


## Whether the whole car has come down to level ground.
func grounded(a: Vector2, center: Vector2, b: Vector2, support: Support) -> bool:
	return _low(a, support) and _low(center, support) and _low(b, support)


func _low(point: Vector2, support: Support) -> bool:
	var index := _nearest(point, support.height, support.road, support.offset)
	return index < 0 or _distance > DECK_HALF or _height <= GROUND


## How far one end or the middle of a carried car reaches past the deck's side
## rail or open end. `normal` points back onto the deck.
func guard(a: Vector2, center: Vector2, b: Vector2, support: Support, radius: float) -> float:
	var deepest := 0.0
	for i in 3:
		var point := a if i == 0 else (center if i == 1 else b)
		var index := _nearest(point, support.height, support.road, support.offset)
		if index < 0:
			# Far from every deck at this height: allowed only off the foot.
			if support.height <= SAME_DECK * 0.5: continue
			normal = (center - point).normalized() if point != center else Vector2.UP
			return DECK_HALF
		var length := _a[index].distance_to(_b[index])
		var past := 0.0
		if _open[index] & 1 and _along < 0.0: past = -_along
		elif _open[index] & 2 and _along > length: past = _along - length
		if past > 0.0:
			if past > deepest:
				deepest = past
				var axis := (_b[index] - _a[index]).normalized()
				normal = axis if _along < 0.0 else -axis
			continue
		if _height <= GROUND: continue
		var over := _distance - (DECK_HALF - radius)
		if over <= deepest or _distance <= 0.001: continue
		deepest = over
		normal = (_closest - point) / _distance
	return deepest


## How far an unsupported car reaches into a ramp bank or a deck too low to
## pass under. `normal` points away from it.
func bank(a: Vector2, center: Vector2, b: Vector2, radius: float, headroom := UNDERPASS) -> float:
	var deepest := 0.0
	for i in 3:
		var point := a if i == 0 else (center if i == 1 else b)
		var bucket = _cells.get(Vector2i((point / CELL).floor()))
		if bucket == null: continue
		for index: int in bucket:
			_project(index, point)
			if _height < BANK or (_deck[index] == 1 and _height >= headroom): continue
			var length := _a[index].distance_to(_b[index])
			if _along < -ALONG_SLACK or _along > length + ALONG_SLACK: continue
			var over := BANK_HALF + radius - _distance
			if over <= deepest: continue
			deepest = over
			if _distance > 0.001: normal = (point - _closest) / _distance
			else: normal = (_b[index] - _a[index]).orthogonal().normalized()
	return deepest
