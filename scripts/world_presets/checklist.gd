extends RefCounted
## What a finished world must contain. The builder may leave side objects out; a world that misses anything of this
## list is given up as a whole (see world_presets.gd).
static var REQUIRED := {
	"village": {"streets": 3, "forest tracks": 1, "zebras": 6, "signs": 1, "lamps": 7, "cottage": 1, "townhouse": 1, "farm": 1, "houses": 10, "playground": 1, "garden": 1,
		"fuel": 1, "depot": 1, "observatory": 1, "stations": 1, "level crossings": 2, "trains": 1, "car": 3, "truck": 1, "people": 5, "animals": 3},
	"town": {"streets": 4, "forest tracks": 1, "forest ring": 1, "zebras": 9, "signs": 1, "traffic lights": 1, "lamps": 10, "cottage": 1, "townhouse": 1, "houses": 12, "playground": 1, "garden": 1,
		"fuel": 1, "parking": 1, "depot": 1, "warehouse": 1, "warehouse sidings": 1, "stations": 2, "level crossings": 2, "bus_terminal": 1, "bus_stop": 2, "bus lines": 1,
		"bus": 1, "trains": 2, "car": 4, "truck": 1, "people": 6, "animals": 3},
	"waterside": {"streets": 3, "forest tracks": 1, "zebras": 6, "signs": 1, "lamps": 8, "cottage": 1, "townhouse": 1, "houses": 10, "playground": 1, "garden": 1, "fuel": 1,
		"depot": 1, "stations": 2, "level crossings": 2, "lakes": 1, "pools": 6, "road bridges": 2, "railway bridges": 2, "footbridges": 1, "pier": 2, "boats": 1,
		"trains": 2, "car": 4, "truck": 1, "people": 6, "animals": 4},
}
## How far an observatory stands from the light of every street lamp (the drawn pool at night reaches about 83).
const OBSERVATORY_DARK := 200.0


static func missing(world, kind: String) -> Array[String]:
	var have := counts(world)
	var result: Array[String] = []
	for part in REQUIRED[kind]:
		if have.get(part, 0) < REQUIRED[kind][part]: result.append("%d of %d %s" % [have.get(part, 0), REQUIRED[kind][part], part])
	if _observatory_lit(world): result.append("observatory in lamp light")
	return result


static func counts(world) -> Dictionary:
	var crossings = world._walkways.pedestrian_crossings
	var have := {"streets": world._roads.paths.size() - world._roads.forest.size(), "forest tracks": world._roads.forest.size(), "zebras": crossings.roads.size(),
		"footbridges": crossings.bridges.size(), "signs": world._roads.signs.size(), "traffic lights": world._roads.traffic_lights.size(),
		"level crossings": world._roads.rail_crossings.size(), "road bridges": world._roads.bridges.size(), "railway bridges": world._streams.bridges.size(),
		"lakes": world._streams.lakes.size(), "pools": world._streams.pools.size(), "stations": world._stations.size(), "trains": world._trains.size(), "boats": world._boats.size(),
		"houses": 0, "lamps": 0, "people": 0, "animals": 0, "warehouse sidings": 0, "bus lines": 0, "forest ring": 1 if _forest_ring(world) else 0}
	var terminals: Array = []
	var stops: Array = []
	for feature in world._features:
		have[feature.kind] = have.get(feature.kind, 0) + 1
		if feature.is_house(): have.houses += 1
		match feature.kind:
			"lamp": have.lamps += 1
			"bus_terminal": terminals.append(feature)
			"bus_stop": stops.append(feature)
			"warehouse": if _siding_behind(world, feature): have["warehouse sidings"] += 1
	for terminal in terminals:
		for stop in stops:
			if world._traffic.stops_connected(terminal, stop) and world._traffic.stops_connected(stop, terminal): have["bus lines"] += 1
	for car in world._cars: have[car.kind] = have.get(car.kind, 0) + 1
	for item in world._cargo:
		if item.character_kind == "person": have.people += 1
		elif not item.character_kind.is_empty(): have.animals += 1
	return have


static func _observatory_lit(world) -> bool:
	var towers: Array = world._features.filter(func(feature): return feature.kind == "observatory")
	return world._features.any(func(lamp): return lamp.kind == "lamp" and towers.any(func(tower): return lamp.to_global(Vector2(18, 0)).distance_to(tower.position) < OBSERVATORY_DARK))


## The forest tracks reach beyond the streets' box on at least three sides: the track goes around
## the settlement instead of ending at its edge. Points are the built road polylines, centre lines.
static func _forest_ring(world) -> bool:
	var forest: Array = world._roads.forest
	var streets: Array = world._roads.paths.duplicate()
	for path in forest: streets.erase(path)
	if streets.size() != world._roads.paths.size() - forest.size():
		# The committed paths need not be the drawn strokes: keep only the points off every forest track.
		streets = []
		for path in world._roads.paths:
			var kept := PackedVector2Array()
			for point in path:
				if not world._roads.rough_at(point): kept.append(point)
			if kept.size() >= 2: streets.append(kept)
	if forest.is_empty() or streets.is_empty(): return false
	var box := Rect2()
	var grown := false
	for path in streets:
		for point in path:
			if not grown:
				box = Rect2(point, Vector2.ZERO)
				grown = true
			else:
				box = box.expand(point)
	var low := Vector2.INF
	var high := Vector2(-INF, -INF)
	for path in forest:
		for point in path:
			low = low.min(point)
			high = high.max(point)
	var sides := 0
	if low.x < box.position.x - 50.0: sides += 1
	if high.x > box.end.x + 50.0: sides += 1
	if low.y < box.position.y - 50.0: sides += 1
	if high.y > box.end.y + 50.0: sides += 1
	return sides >= 3


## A dead-end track that ends right behind the warehouse, on the side away from the street.
static func _siding_behind(world, warehouse: Node2D) -> bool:
	for track in world._tracks:
		if track.closed: continue
		for end in [track.curve.sample_baked(0.0), track.curve.sample_baked(track.length())]:
			var local: Vector2 = warehouse.to_local(track.to_global(end))
			if absf(local.x) <= warehouse.BOUNDS.end.x + 20.0 and local.y > warehouse.BOUNDS.end.y and local.y < warehouse.BOUNDS.end.y + 50.0: return true
	return false
