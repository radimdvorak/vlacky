extends RefCounted
## Piles the driven vehicle runs through (Free Drive): leaves in autumn beside a wood,
## snowdrifts in winter anywhere on the meadow, hay in summer beside a field, nothing in
## spring. They appear by themselves on open meadow, out of sight, burst softly when
## hit, and what is left of them lies for a while and goes. A pile already lying stays
## when its wood or field is erased later; only building over it takes it away.
## In map units; owned by Main, which steps them, and told by FreeDrive where the vehicle
## is. The map (drive_piles_2d.gd) and the 3D view (view3d/drive_pile_batch.gd) draw them.
## Transient like the tyre tracks: never saved, never in the history nor in the 3D rebuild
## signature. A hit only reports how hard it was; it never touches the vehicle.
const Art := preload("res://scripts/drive_pile_art.gd")
## Piles and their scattered rests together.
const MOST := 5
## A place is looked for this often, one try at a time, however large the meadow is.
const LOOK_SECONDS := 0.25
## How far from the vehicle a pile may appear, and how often somewhere ahead of it.
const NEAREST := 320.0
const FARTHEST := 1500.0
const AHEAD_SHARE := 0.7
const AHEAD := deg_to_rad(65.0)
## In view of the 3D camera it appears only beyond this distance, growing gently.
const UNSEEN := 1250.0
const GROW_SECONDS := 3.0
## Piles keep this far apart, and their middle this far from everything built and from
## the edge of the meadow.
const APART := 260.0
const CLEARANCE := 40.0
## Leaves lie this far from the middle of the nearest forest cell, hay from a field cell.
const NEAR_MIN := 40.0
const NEAR_MAX := 150.0
## Random points drawn in one try to find a wood or a field, cells walked to its edge
## and how far beyond the edge cell's middle the pile is set.
const SAMPLES := 20
const WALK := 12
const BEYOND := Vector2(24.0, 44.0)
## A pile left behind farther than this moves elsewhere, once out of sight.
const LEFT_BEHIND := 2000.0
const RADIUS := Vector2(18.0, 25.0)
## Seconds of driving before the first pile of a new drive, and between the next ones.
const FIRST_SECONDS := 1.0
const FIRST_STEP := 3.0
## ... and before another one takes the place of one that has gone.
const AGAIN_SECONDS := Vector2(6.0, 18.0)
## The scattered rest lies this long, then goes piece by piece.
const REST_SECONDS := 25.0
const FADE_SECONDS := 12.0
## After the drive a pile in sight stays this long and then shrinks away.
const LINGER_SECONDS := 45.0
const LEAVE_SECONDS := 4.0
## The bumper reaches this share of the radius into a pile before it bursts.
const TOUCH := 0.75
## A hit at this speed is the largest burst: full gas on the meadow.
const FULL_SPEED := 88.0
## Half of a car and of a long vehicle, along and across.
const BODIES := [Vector2(16.0, 9.5), Vector2(29.0, 13.0)]
enum { NONE, WHOLE, BURST }

class Pile:
	var state := NONE
	var at := Vector2.ZERO
	var radius := 20.0
	## Turns the pile, so that no two of them look alike.
	var turn := 0.0
	var born := 0.0
	var burst_at := 0.0
	## Which way the vehicle went, and how hard it hit (0 to 1).
	var way := Vector2.RIGHT
	var force := 0.0
	## When it begins to shrink away without a hit.
	var leaves_at := INF
	## Seconds of driving until this place may be filled again.
	var wait := 0.0
	## Grows with every new pile, burst and removal here: the views compare it.
	var serial := 0

var world: Node
var rng := RandomNumberGenerator.new()
## Seconds of play; stands still in a pause.
var clock := 0.0
var piles: Array[Pile] = []
var season := ""
## Whole piles and rests that there are now, and the changes of any of them.
var count := 0
var revision := 0
## Hits so far and how hard the last one was; the sound follows them.
var hits := 0
var last_force := 0.0
var _generation := -1
var _look := 0.0
var _parked := 0.0
var _check := false


func _init() -> void:
	rng.randomize()
	for i in MOST: piles.append(Pile.new())
	_begin()


func is_empty() -> bool:
	return count == 0


## Seconds since the pile burst.
func age(pile: Pile) -> float:
	return clock - pile.burst_at


## How much of a pile there is: it grows when it appears and shrinks when it leaves, and
## of a burst one it is the part that has not faded yet.
func share(pile: Pile) -> float:
	if pile.state == BURST: return 1.0 - clampf((age(pile) - REST_SECONDS) / FADE_SECONDS, 0.0, 1.0)
	return clampf((clock - pile.born) / GROW_SECONDS, 0.0, 1.0) * (1.0 - clampf((clock - pile.leaves_at) / LEAVE_SECONDS, 0.0, 1.0))


## One step of play. `vehicle` is the driven one or null; `delta` is 0 in a pause, in
## which edits still count.
func step(delta: float, for_season: String, generation: int, vehicle: Node2D = null, editing := false) -> void:
	if for_season != season or generation != _generation:
		season = for_season
		_generation = generation
		clear()
	if _check and not editing: _compare()
	if delta <= 0.0 or not Art.LOOKS.has(season) or (vehicle == null and count == 0): return
	clock += delta
	for pile in piles:
		if pile.state != NONE:
			if pile.state == BURST and age(pile) >= REST_SECONDS + FADE_SECONDS or clock - pile.leaves_at >= LEAVE_SECONDS: _remove(pile)
		elif vehicle != null: pile.wait -= delta
	_parked = 0.0 if vehicle != null else _parked + delta
	_look -= delta
	if _look > 0.0: return
	_look = LOOK_SECONDS
	_let_go(vehicle)
	if vehicle != null: _fill(vehicle)


func clear() -> void:
	for pile in piles: if pile.state != NONE: _remove(pile)
	_begin()


## The ground was built on or painted: a pile that no longer lies on open meadow goes.
func recheck() -> void:
	_check = count > 0


## The vehicle after one step of the drive. Returns how hard it has just hit a pile
## (0: not at all).
func drive(position: Vector2, rotation: float, speed: float, long_body: bool) -> float:
	if count == 0 or absf(speed) < 0.5: return 0.0
	var body: Vector2 = BODIES[int(long_body)]
	for pile in piles:
		if pile.state != WHOLE: continue
		var outside := (pile.at - position).rotated(-rotation).abs() - body
		if outside.max(Vector2.ZERO).length() > pile.radius * TOUCH: continue
		pile.state = BURST
		pile.burst_at = clock
		pile.way = Vector2.from_angle(rotation) * signf(speed)
		pile.force = clampf(absf(speed) / FULL_SPEED, 0.0, 1.0)
		_touch(pile)
		hits += 1
		last_force = pile.force
		return pile.force
	return 0.0


## Puts a whole pile there, if there is room for one (also for tests and captures).
func place(at: Vector2, radius: float) -> Pile:
	for pile in piles:
		if pile.state != NONE: continue
		pile.state = WHOLE
		pile.at = at
		pile.radius = radius
		pile.turn = rng.randf() * TAU
		pile.born = clock
		pile.leaves_at = INF
		count += 1
		_touch(pile)
		return pile
	return null


## Whether everything within `clearance` of the middle is open meadow: no other ground in
## the square around it, no water, road, footpath, rails, building or yard.
func open_meadow(point: Vector2, clearance := CLEARANCE) -> bool:
	if world == null: return true
	var area := Rect2(point, Vector2.ZERO).grow(clearance)
	var low := Vector2i((area.position / world._landscape.CELL).floor())
	var high := Vector2i((area.end / world._landscape.CELL).floor())
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			if world._landscape.cells.get(Vector2i(x, y), "meadow") != "meadow": return false
	var square := PackedVector2Array([area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)])
	for pool in world._streams.pond_banks():
		if pool.bounds.intersects(area) and not Geometry2D.intersect_polygons(pool.bank, square).is_empty(): return false
	return world._landscape.decoration_clear(point, clearance)


## Distance from `point` to the middle of the nearest landscape cell of `kind` (INF
## when none lies within NEAR_MAX), looking only at the cells around it.
func nearest_kind(point: Vector2, kind: String) -> float:
	if world == null: return INF
	var cell_size: float = world._landscape.CELL
	var low := Vector2i(((point - Vector2.ONE * NEAR_MAX) / cell_size).floor())
	var high := Vector2i(((point + Vector2.ONE * NEAR_MAX) / cell_size).floor())
	var nearest := INF
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			var cell := Vector2i(x, y)
			if world._landscape.cells.get(cell) != kind: continue
			var centre := (Vector2(cell) + Vector2.ONE * 0.5) * cell_size
			nearest = minf(nearest, centre.distance_to(point))
	return nearest


## The landscape kind leaves and hay belong to this season, or none.
func _wanted() -> String:
	return "forest" if season == "autumn" else "field" if season == "summer" else ""


func _begin() -> void:
	for i in MOST: piles[i].wait = FIRST_SECONDS + FIRST_STEP * i


func _touch(pile: Pile) -> void:
	pile.serial += 1
	revision += 1


func _remove(pile: Pile) -> void:
	pile.state = NONE
	pile.leaves_at = INF
	pile.wait = rng.randf_range(AGAIN_SECONDS.x, AGAIN_SECONDS.y)
	count -= 1
	_touch(pile)


## Takes away whole piles left far behind, and after a drive all of them, unseen or slowly.
func _let_go(vehicle: Node2D) -> void:
	for pile in piles:
		if pile.state != WHOLE or pile.leaves_at < INF: continue
		if vehicle != null and pile.at.distance_to(vehicle.position) < LEFT_BEHIND: continue
		if world == null or world.out_of_sight(pile.at, pile.radius): _remove(pile)
		elif _parked > LINGER_SECONDS: pile.leaves_at = clock


func _fill(vehicle: Node2D) -> void:
	for pile in piles:
		if pile.state != NONE or pile.wait > 0.0: continue
		var point := _spot(vehicle)
		if point == Vector2(INF, INF): return
		var away: float = point.distance_to(vehicle.position)
		if away < NEAREST or away > FARTHEST: return
		if piles.any(func(other): return other.state != NONE and other.at.distance_to(point) < APART): return
		var kind := _wanted()
		if kind != "":
			var near: float = nearest_kind(point, kind)
			if near < NEAR_MIN or near > NEAR_MAX: return
		if world != null and not world.out_of_sight(point, RADIUS.y, UNSEEN): return
		if open_meadow(point): place(point, rng.randf_range(RADIUS.x, RADIUS.y))
		return # One try a time.


## One place to try. In winter a random point in reach, as before. Leaves and hay draw
## random points in reach until one falls on a wood or a field, then walk from it in a
## random cardinal direction to the first meadow cell and set the pile a little beyond
## its edge; with no wood or field in reach no point is found.
func _spot(vehicle: Node2D) -> Vector2:
	var kind := _wanted()
	var tries := SAMPLES if kind != "" and world != null else 1
	for try in tries:
		var way: float = vehicle.rotation + (rng.randf_range(-AHEAD, AHEAD) if rng.randf() < AHEAD_SHARE else rng.randf() * TAU)
		var point: Vector2 = vehicle.position + Vector2.from_angle(way) * rng.randf_range(NEAREST, FARTHEST)
		if kind == "" or world == null: return point
		var cell_size: float = world._landscape.CELL
		var cell := Vector2i((point / cell_size).floor())
		if world._landscape.cells.get(cell) != kind: continue
		var step: Vector2i = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP][rng.randi() % 4]
		var edge := cell
		var found := false
		for walk in WALK:
			edge += step
			if world._landscape.cells.get(edge, "meadow") == "meadow":
				found = true
				break
		if not found: continue
		var side := Vector2(step).orthogonal()
		return (Vector2(edge) + Vector2.ONE * 0.5) * cell_size + Vector2(step) * rng.randf_range(BEYOND.x, BEYOND.y) + side * rng.randf_range(-18.0, 18.0)
	return Vector2(INF, INF)


## The footprint is the pile itself, always inside the CLEARANCE it was placed with, so
## only an edit close to it can take it away.
func _compare() -> void:
	_check = false
	for pile in piles:
		if pile.state != NONE and not open_meadow(pile.at, pile.radius): _remove(pile)
