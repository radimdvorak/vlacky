extends RefCounted
## Materialize a finite patch once; ordinary editable world data owns it afterwards.
const Landscape := preload("res://scripts/landscape.gd")
const SIZE := Vector2i(128, 96)
const CLEARING := 550.0


## The finished settlements (world_presets) reuse this country: `options.side` puts the lakes on one side (-1 up,
## 1 down), `options.water` ({"lakes", "stream"}) replaces the water and `options.forest` is the noise level where a
## forest begins (higher = smaller forests; default 0.08). `options.forest_frequency` is the grain of the forest noise
## (lower = fewer, larger coherent woods; default 0.002). Without options the result stays the same for a seed.
static func generate(seed_value: int, options := {}) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi_range(0, 2147483646)
	noise.frequency = options.get("forest_frequency", 0.002)
	noise.fractal_octaves = 2
	var forest_from: float = options.get("forest", 0.08)
	var cells: Dictionary = {}
	var side := -1.0 if rng.randf() < 0.5 else 1.0
	if options.has("side"): side = options.side
	var lake_count := rng.randi_range(1, 2)
	var lakes: Array = []
	var centers: Array[Vector2] = []
	for i in lake_count:
		var center := Vector2(rng.randf_range(-2050, -1450) if i == 0 else rng.randf_range(1450, 2050), side * rng.randf_range(1150, 1450))
		centers.append(center)
		var radii := Vector2(rng.randf_range(380, 580), rng.randf_range(260, 370))
		var phases := Vector2(rng.randf() * TAU, rng.randf() * TAU)
		var shore := PackedVector2Array()
		for j in 48:
			var angle := TAU * j / 48.0
			var wave := 1 + 0.12 * sin(angle * 3 + phases.x) + 0.06 * cos(angle * 5 + phases.y)
			shore.append(center + Vector2.from_angle(angle) * radii * wave)
		lakes.append(shore)
	var stream := PackedVector2Array()
	var anchors: Array[Vector2] = [Vector2(-3300, centers[0].y - side * 120)]
	anchors.append_array(centers)
	anchors.append(Vector2(3300, centers[-1].y + side * 160))
	for section in anchors.size() - 1:
		var a := anchors[section]
		var b := anchors[section + 1]
		var steps := maxi(2, ceili(a.distance_to(b) / 110))
		var phase := rng.randf() * TAU
		for i in steps:
			var t := float(i) / steps
			stream.append(a.lerp(b, t) + Vector2(0, sin(t * PI) * sin(t * TAU * 1.5 + phase) * 150))
	stream.append(anchors[-1])
	if not options.get("water", {}).is_empty():
		lakes = options.water.lakes
		stream = options.water.stream
	var streams: Array = [stream]
	var shores := Rect2(stream[0], Vector2.ZERO)
	for line in lakes + streams:
		for point in line: shores = shores.expand(point)
	shores = shores.grow(100)
	for y in range(-SIZE.y / 2, SIZE.y / 2):
		for x in range(-SIZE.x / 2, SIZE.x / 2):
			var cell := Vector2i(x, y)
			var point := (Vector2(cell) + Vector2.ONE * 0.5) * Landscape.CELL
			# The water is the slow question, so it comes last and only for land near it.
			if point.length() < CLEARING or noise.get_noise_2dv(point) <= forest_from: continue
			if not (shores.has_point(point) and _wet(point, lakes, stream, 70)): cells[cell] = "forest"
	# Fields are coherent rectangular parcels in open country, with grass lanes.
	var fields := 0
	for attempt in 350:
		if fields >= 24: break
		var origin := Vector2i(rng.randi_range(-57, 48), rng.randi_range(-42, 33))
		var extent := Vector2i(rng.randi_range(5, 10), rng.randi_range(4, 7))
		if cells.get(origin + extent / 2) == "forest": continue
		var parcel: Array[Vector2i] = []
		var clear := true
		for y in range(origin.y - 1, origin.y + extent.y + 1):
			for x in range(origin.x - 1, origin.x + extent.x + 1):
				var cell := Vector2i(x, y)
				var point := (Vector2(cell) + Vector2.ONE * 0.5) * Landscape.CELL
				if cells.get(cell) == "field" or point.length() < CLEARING or shores.has_point(point) and _wet(point, lakes, stream, 90): clear = false
				if x >= origin.x and x < origin.x + extent.x and y >= origin.y and y < origin.y + extent.y: parcel.append(cell)
		if not clear: continue
		for y in range(origin.y - 1, origin.y + extent.y + 1):
			for x in range(origin.x - 1, origin.x + extent.x + 1): cells.erase(Vector2i(x, y))
		for cell in parcel: cells[cell] = "field"
		fields += 1
	return {"landscape": cells, "streams": streams, "lakes": lakes, "generated_ground": true}


static func _wet(point: Vector2, lakes: Array, stream: PackedVector2Array, margin: float) -> bool:
	for lake in lakes:
		if Geometry2D.is_point_in_polygon(point, lake): return true
		for i in lake.size():
			if Geometry2D.get_closest_point_to_segment(point, lake[i], lake[(i + 1) % lake.size()]).distance_squared_to(point) < margin * margin: return true
	for i in stream.size() - 1:
		if Geometry2D.get_closest_point_to_segment(point, stream[i], stream[i + 1]).distance_squared_to(point) < margin * margin: return true
	return false
