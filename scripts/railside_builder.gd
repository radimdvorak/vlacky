extends RefCounted
## Generates the railside decorations (see Railside for the styles). One generator for both
## views: the 2D map and the 3D scenery take the same world geometry and get the same list,
## and a decoration stands on the same spot in both. The work can run in slices
## (`run(budget_usec)`), so the 2D map can spread it over several frames; the result does not
## depend on how it was sliced.
##
## Placement depends only on where a spot is in the world (not on the order of the tracks
## or on the rest of the world), so moving a track elsewhere never reshuffles a verge.
const Railside := preload("res://scripts/railside.gd")
const Blockers := preload("res://scripts/railside_blockers.gd")

const NOTHING := []

## The decorations so far; complete once `run` has returned true.
var items: Array = []
var _lines: Array = []
var _season := ""
var _winter := false
var _free: Callable
var _params: Dictionary = {}
var _taken: Dictionary = {}
var _line := 0
var _vertex := 1
var _walked := 0.0
var _next := 0.0
var _total := 0.0
var _last_flower := {}
var _started := false
## Holds what `free` points into (a callable does not keep its object alive).
var _keep = null


## The decorations of a whole world (`WorldState.Geometry`), in one go.
static func build_for(geometry, season: String) -> Array:
	var builder = for_geometry(geometry, season)
	builder.run()
	return builder.items


## A builder for a whole world, to be run in slices. Reading the geometry and indexing the
## obstacles happens here; the placing happens in `run`.
static func for_geometry(geometry, season: String):
	var blockers := Blockers.new(geometry)
	var lines: Array = []
	for track in geometry.tracks:
		var points := PackedVector2Array()
		points.append_array(track.transform * track.curve.get_baked_points())
		if points.size() >= 2: lines.append({"points": points, "id": track.id, "closed": track.closed, "skips": blockers.skips(track.id)})
	# A fixed order, whatever order the tracks were made in.
	lines.sort_custom(func(a, b): return a.points[0].x < b.points[0].x or (a.points[0].x == b.points[0].x and a.points[0].y < b.points[0].y))
	return new(lines, season, blockers.free_at, blockers)


## `lines`: Array of PackedVector2Array (the centre lines of the tracks in world units) or of
## {points, id, closed, skips} (skips: arc-length ranges where nothing may stand).
## `free`: Callable(point: Vector2, kind: int) -> bool, whether a decoration of that kind may
## stand there.
static func build(lines: Array, season: String, free: Callable) -> Array:
	var builder = new(lines, season, free)
	builder.run()
	return builder.items


func _init(lines: Array, season: String, free: Callable, keep = null) -> void:
	_keep = keep
	_lines = lines
	_season = season
	_winter = season == "winter"
	_free = free
	_params = Railside.STYLES.get(Railside.style, {})


## Places decorations until the budget in microseconds is used (a negative budget: all of
## them). Returns true when the list is complete.
func run(budget_usec := -1) -> bool:
	if _params.is_empty(): return true
	var deadline := Time.get_ticks_usec() + budget_usec
	while _line < _lines.size():
		var line = _lines[_line]
		var points: PackedVector2Array = line if line is PackedVector2Array else line.points
		if points.size() < 2:
			_line += 1
			continue
		if not _started:
			_started = true
			_vertex = 1
			_walked = 0.0
			_next = _params.step * 0.5
			_last_flower = {-1: -1000.0, 1: -1000.0}
			_total = 0.0
			for i in range(1, points.size()): _total += points[i - 1].distance_to(points[i])
		var id: int = 0 if line is PackedVector2Array else line.id
		var skips: Array = [] if line is PackedVector2Array else line.skips
		var closed: bool = false if line is PackedVector2Array else line.closed
		while _vertex < points.size():
			var a := points[_vertex - 1]
			var b := points[_vertex]
			var length := a.distance_to(b)
			if length >= 0.001:
				var direction := (b - a) / length
				var normal := Vector2(-direction.y, direction.x)
				while _next <= _walked + length:
					var at := a + direction * (_next - _walked)
					if not _skipped(skips, _next, _total, closed):
						var bend := _bend(points, _vertex)
						for side in [-1, 1]: _verge(at, normal * side, side, id, _next, bend)
					_next += _params.step
					if budget_usec >= 0 and Time.get_ticks_usec() >= deadline:
						return false
				_walked += length
			_vertex += 1
		_line += 1
		_started = false
	return true


## Turning of the line around vertex `i`, in radians, over about twelve units each way.
static func _bend(points: PackedVector2Array, i: int) -> float:
	var back := maxi(0, i - 3)
	var ahead := mini(points.size() - 1, i + 3)
	var before := points[i] - points[back]
	var after := points[ahead] - points[i]
	if before.length_squared() < 0.0001 or after.length_squared() < 0.0001: return 0.0
	return absf(before.angle_to(after))


static func _skipped(skips: Array, offset: float, total: float, closed: bool) -> bool:
	for range in skips:
		if offset >= range[0] and offset <= range[1]: return true
		if closed and ((offset + total >= range[0] and offset + total <= range[1]) or (offset - total >= range[0] and offset - total <= range[1])): return true
	return false


func _verge(at: Vector2, outward: Vector2, side: int, id: int, offset: float, bend: float) -> void:
	var params := _params
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(roundi(at.x * 0.25), roundi(at.y * 0.25), side * 7 + Railside.style))
	# Pebbles lie against the bed and thin out outwards.
	if rng.randf() < params.pebble:
		var count := 1 + (1 if rng.randf() < params.pebble_more else 0) + (1 if rng.randf() < params.pebble_more * 0.4 else 0)
		for k in count:
			var reach: float = Railside.BED_HALF + 0.6 + pow(rng.randf(), 2.0) * params.pebble_reach
			var spot := at + outward * reach + outward.orthogonal() * rng.randf_range(-6.0, 6.0)
			var stone: bool = rng.randf() < params.stone
			var size: float = rng.randf_range(2.8, 3.5) if stone else rng.randf_range(params.pebble_size[0], params.pebble_size[1])
			var palette: Array = Railside.WINTER_SOFT if (_winter and Railside.style == 3) else Railside.PEBBLE_COLOURS[_season]
			var colour := Color(palette[rng.randi() % palette.size()])
			if stone: colour = colour.darkened(0.28)
			colour = Color.from_hsv(colour.h, colour.s, clampf(colour.v * rng.randf_range(0.94, 1.05), 0.0, 1.0))
			if _fits(spot, Railside.PEBBLE, size * 1.6) and _free.call(spot, Railside.PEBBLE):
				_take(spot, Railside.PEBBLE)
				items.append([Railside.PEBBLE, spot, size, rng.randf() * PI, colour, 0.0, id, offset])
	# Grass grows a little further out, in irregular tufts and the odd pair.
	var tuft_chance: float = params.tuft * (0.7 if _winter else 1.0)
	if rng.randf() < tuft_chance:
		var count := 2 if rng.randf() < params.pair else 1
		for k in count:
			var reach: float = rng.randf_range(params.tuft_reach[0], params.tuft_reach[1])
			var spot := at + outward * reach + outward.orthogonal() * (rng.randf_range(-8.0, 8.0) + k * 7.0)
			var dryness: float = params.dry * rng.randf() if (params.dry > 0.0 and _season != "spring" and not _winter) else 0.0
			if _fits(spot, Railside.TUFT, 9.0) and _free.call(spot, Railside.TUFT):
				_take(spot, Railside.TUFT)
				items.append([Railside.TUFT, spot, rng.randf_range(params.tuft_size[0], params.tuft_size[1]), 0.0, Color.WHITE, dryness, id, offset])
	# A few small flowers (in autumn fallen leaves instead; none under snow). The calm style
	# keeps them apart along the track and leaves bends out, so they never form a border.
	var flower_chance: float = params.flower * (params.spring if _season == "spring" else (0.7 if _season == "autumn" else 1.0))
	var roll := rng.randf()
	if not _winter and roll < flower_chance and bend <= params.bend_limit and offset - _last_flower[side] >= params.flower_gap:
		var reach: float = rng.randf_range(params.flower_reach[0], params.flower_reach[1])
		var middle := at + outward * reach + outward.orthogonal() * rng.randf_range(-8.0, 8.0)
		var colour_index := 0 if rng.randf() < 0.55 else (1 if rng.randf() < 0.6 else 2)
		var placed := false
		for k in params.cluster:
			var spot := middle + Vector2(rng.randf_range(-3.5, 3.5), rng.randf_range(-3.5, 3.5)) * (1.0 if k > 0 else 0.0)
			if not _fits(spot, Railside.FLOWER, 5.0) or not _free.call(spot, Railside.FLOWER): continue
			_take(spot, Railside.FLOWER)
			placed = true
			if _season == "autumn":
				items.append([Railside.FLOWER, spot, rng.randf_range(1.1, 1.7), rng.randf() * PI, Color(Railside.LEAF_COLOURS[rng.randi() % Railside.LEAF_COLOURS.size()]), 3.0, id, offset])
			else:
				var pick := colour_index if rng.randf() < 0.8 else rng.randi() % 3
				items.append([Railside.FLOWER, spot, rng.randf_range(0.9, 1.15), 0.0, Railside.FLOWER_COLOURS[pick], float(pick), id, offset])
		if placed: _last_flower[side] = offset


## Keeps decorations of one kind apart (also where two tracks or the inside of a bend crowd
## the same spot).
func _fits(spot: Vector2, kind: int, gap: float) -> bool:
	var cell := Vector2i((spot / 8.0).floor())
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			for other in _taken.get(cell + Vector2i(dx, dy), NOTHING):
				if other[0] == kind and other[1].distance_squared_to(spot) < gap * gap: return false
	return true


func _take(spot: Vector2, kind: int) -> void:
	var cell := Vector2i((spot / 8.0).floor())
	if not _taken.has(cell): _taken[cell] = []
	_taken[cell].append([kind, spot])
