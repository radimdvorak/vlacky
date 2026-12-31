extends RefCounted
## The plain data of one finished world before the game's rules see it. A layout (village.gd, town.gd,
## waterside.gd) fills the lists from its seed; builder.gd realises them. Layouts write every point in one
## unmirrored drawing; `at()` mirrors it, so each layout exists in four orientations for free.
const Generator := preload("res://scripts/world_generator.gd")
const Landscape := preload("res://scripts/landscape.gd")
const HOUSES := ["cottage", "cottage", "townhouse"]
const TOWN := ["townhouse", "townhouse", "cottage"]
## Forests of the finished worlds: smaller than in the plain generated country (level 0.08), gathered into coherent woods
## (lower noise frequency than its 0.002), so more forest cells are interior ones, where 3D far thinning and the far
## canopy apply. Before HLOD back-face culling and skipping culled 2D RoadCar redraws, Galaxy Tab A7 exceeded the 40 ms P95
## limit in village overview (39.9-45.4 ms) and town cab (40.1-40.7 ms): work/benchmarks/larger-forests-v1-a7-2026-12-31.json.
## With those optimizations (e2c80069), village overview is 35.03-35.11 ms (45 s hitch_gameplay: P95 35.73 ms, 2.27% >= 40 ms),
## town cab is 39.69-39.80 ms, and waterside overview/cab are 38.49 / 39.77 ms:
## work/benchmarks/larger-forests-v1-opt-a7-2026-12-31.json.
const FOREST_FROM := 0.22
const FOREST_FREQUENCY := 0.0013
## Handle length of a quarter circle drawn as one Bezier curve.
const ARC := 0.5523
var rng := RandomNumberGenerator.new()
var variant := 0
## The name of the street plan the seed chose; a kind has one or more clearly different ones.
var drawing := ""
var flip := Vector2.ONE
## Where passengers wait on a platform south of its street (unmirrored): -1 left, 1 right. A mirrored drawing turns
## the station round, it does not mirror it.
var platform_side := 1.0
var ground := {}
## Asphalt streets get footpaths on both sides; tracks are forest roads.
var streets: Array = []
var tracks: Array = []
var rails: Array = []  # Curve2D, the closed ones listed in `closed`
var closed: Array = []
var spurs: Array = []  # {"rail", "curve"}: a branch that leaves rail `rail` at its first point
var stations: Array = []  # {"at", "small"}
## {"kind", "spots", "required"}: the first spot the rules accept is used.
var roadside: Array = []  # beside a road, before the footpaths are laid
var stops: Array = []  # over the footpaths
var plots: Array = []  # playgrounds, gardens and houses, joined to a footpath
var piers: Array = []
var pools: Array = []
var walkways: Array = []
var crossings: Array = []
var lamps: Array = []
var lights: Array = []
var signs: Array = []
var trains: Array = []
var vehicles: Array = []  # {"kind", "at"}
var boats: Array = []
var people: Array = []  # {"kind", "at"}
var groves: Array[Vector2i] = []  # planted cells; those without room for a tree become meadow again
var view := Rect2()


func _init(seed_value: int, attempt := 0) -> void:
	variant = attempt
	rng.seed = seed_value + variant * 7919
	flip = Vector2(-1 if rng.randf() < 0.5 else 1, -1 if rng.randf() < 0.5 else 1)
	platform_side = -flip.x * flip.y


## For layouts whose railway side works only one way round: passengers then always wait on the right.
func turn_platform_right() -> void:
	flip.x = -flip.y
	platform_side = 1.0


func at(x: float, y: float) -> Vector2:
	return Vector2(x, y) * flip


func box(x: float, y: float, width: float, height: float) -> Rect2:
	return Rect2(at(x, y), Vector2(width, height) * flip).abs()


func chance(share: float) -> bool:
	return rng.randf() < share


## A road through `corners` (unmirrored) with rounded bends.
func road(corners: Array, radius := 110.0, loop := false) -> PackedVector2Array:
	var result := PackedVector2Array()
	var count := corners.size()
	for i in count:
		var corner: Vector2 = corners[i]
		if not loop and i in [0, count - 1]:
			result.append(corner * flip)
			continue
		var before: Vector2 = corners[posmod(i - 1, count)] - corner
		var after: Vector2 = corners[(i + 1) % count] - corner
		var turn := absf(before.angle_to(after))
		if turn > PI - 0.02:
			result.append(corner * flip)
			continue
		var reach := minf(radius / tan(turn * 0.5), minf(before.length(), after.length()) * 0.48)
		var a := corner + before.normalized() * reach
		var b := corner + after.normalized() * reach
		var steps := maxi(3, ceili((PI - turn) * radius / 16.0))
		# A quadratic curve is close enough to an arc and always meets both straights smoothly.
		for step in steps + 1:
			var t := float(step) / steps
			result.append(a.lerp(corner, t).lerp(corner.lerp(b, t), t) * flip)
	if loop: result.append(result[0])
	return result


## A closed railway: a rectangle with round corners.
func rail_loop(area: Rect2, radius: float) -> Curve2D:
	var curve := Curve2D.new()
	curve.bake_interval = 4.0
	var corners := [area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)]
	for i in 4:
		var corner: Vector2 = corners[i]
		var before: Vector2 = (corners[posmod(i - 1, 4)] - corner).normalized()
		var after: Vector2 = (corners[(i + 1) % 4] - corner).normalized()
		curve.add_point((corner + before * radius) * flip, Vector2.ZERO, -before * radius * ARC * flip)
		curve.add_point((corner + after * radius) * flip, -after * radius * ARC * flip, Vector2.ZERO)
	curve.add_point((corners[0] + (corners[3] - corners[0]).normalized() * radius) * flip)
	return curve


## A dead-end siding: from `start` alongside the rail, over to a parallel line, straight to `end`.
func siding(start: Vector2, end: Vector2, bend: float) -> Curve2D:
	var curve := Curve2D.new()
	curve.bake_interval = 4.0
	var along := Vector2(signf(end.x - start.x) * bend, 0)
	curve.add_point(start * flip, Vector2.ZERO, along * 0.5 * flip)
	curve.add_point(Vector2(start.x + along.x, end.y) * flip, -along * 0.5 * flip, Vector2.ZERO)
	curve.add_point(end * flip)
	return curve


func place(list: Array, kind: String, spots: Array, required := false) -> void:
	list.append({"kind": kind, "spots": spots.map(func(spot): return spot * flip), "required": required})


## Houses at an even distance along a street side; `y` is the row of the houses, `kinds` what may stand there.
func houses(from: Vector2, step: Vector2, count: int, kinds := HOUSES) -> void:
	for i in count:
		place(plots, kinds[rng.randi_range(0, kinds.size() - 1)], [from + step * i])


## Houses along a street from `from` to `to` in the row `y`, evenly spaced, with a gap at every `avoid` (side streets,
## stops, paths).
func row(y: float, from: float, to: float, gap: float, avoid: Array = [], kinds := HOUSES) -> void:
	var count := maxi(1, floori((to - from) / gap) + 1)
	var step := (to - from) / maxi(1, count - 1)
	for i in count:
		var x := from + step * i
		if avoid.all(func(other): return absf(x - other) >= 68.0): place(plots, kinds[rng.randi_range(0, kinds.size() - 1)], [Vector2(x, y)])


## Lamps in the gaps of such a row, `y` beside the footpath.
func lamps_between(y: float, from: float, to: float, gap: float, avoid: Array = []) -> void:
	var count := maxi(1, floori((to - from) / gap) + 1)
	var step := (to - from) / maxi(1, count - 1)
	for i in count - 1:
		var x := from + step * (i + 0.5)
		if avoid.all(func(other): return absf(x - other) >= 40.0): lamps.append(Vector2(x, y) * flip)


func points(list: Array, unmirrored: Array) -> void:
	for point in unmirrored: list.append(point * flip)


func person(kind: String, x: float, y: float) -> void:
	people.append({"kind": kind, "at": at(x, y)})


func vehicle(kind: String, x: float, y: float) -> void:
	vehicles.append({"kind": kind, "at": at(x, y)})


## The surrounding country of Náhodná krajina with the settlement cut out: `open` are unmirrored areas kept as a
## meadow. Trees keep their own distance from roads; fields stay wholly off them. Lakes lie on the side away from
## the settlement (`lake_side`, unmirrored).
func country(seed_value: int, open: Array, lake_side: float, water := {}) -> void:
	ground = Generator.generate(seed_value, {"side": lake_side * flip.y, "water": water, "forest": FOREST_FROM, "forest_frequency": FOREST_FREQUENCY})
	var cells: Dictionary = ground.landscape
	var areas: Array = open.map(func(area): return Rect2(area.position * flip, area.size * flip).abs())
	for cell in cells.keys():
		var point := (Vector2(cell) + Vector2.ONE * 0.5) * Landscape.CELL
		if areas.any(func(area): return area.has_point(point)): cells.erase(cell)
	var lines: Array = streets + tracks
	for rail in rails: lines.append(rail.get_baked_points())
	for line in lines:
		for i in line.size() - 1:
			var steps := maxi(1, ceili(line[i].distance_to(line[i + 1]) / 24.0))
			for step in steps:
				var home := Vector2i((line[i].lerp(line[i + 1], float(step) / steps) / Landscape.CELL).floor())
				for y in range(-1, 2):
					for x in range(-1, 2): cells.erase(home + Vector2i(x, y))


## A few trees between houses and gardens.
func grove(x: float, y: float, width := 1, height := 1) -> void:
	var home := Vector2i((at(x, y) / Landscape.CELL).floor())
	for dy in height:
		for dx in width:
			groves.append(home + Vector2i(dx * int(flip.x), dy * int(flip.y)))
			ground.landscape[groves[-1]] = "forest"


func field(x: float, y: float, width: int, height: int) -> void:
	var home := Vector2i((at(x, y) / Landscape.CELL).floor())
	for dy in height:
		for dx in width: ground.landscape[home + Vector2i(dx * int(flip.x), dy * int(flip.y))] = "field"
