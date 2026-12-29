extends RefCounted
## What a finished world must contain. The builder may leave side objects out; a world that misses anything of this
## list is given up as a whole (see world_presets.gd).
const REQUIRED := {
	"village": {"streets": 3, "forest tracks": 1, "zebras": 6, "signs": 1, "lamps": 7, "cottage": 1, "townhouse": 1, "farm": 1, "houses": 10, "playground": 1, "garden": 1,
		"fuel": 1, "depot": 1, "stations": 1, "level crossings": 2, "trains": 1, "car": 3, "truck": 1, "people": 5, "animals": 3},
	"town": {"streets": 4, "forest tracks": 1, "zebras": 9, "signs": 1, "traffic lights": 1, "lamps": 10, "cottage": 1, "townhouse": 1, "houses": 12, "playground": 1, "garden": 1,
		"fuel": 1, "parking": 1, "depot": 1, "warehouse": 1, "warehouse sidings": 1, "stations": 2, "level crossings": 2, "bus_terminal": 1, "bus_stop": 2, "bus lines": 1,
		"bus": 1, "trains": 2, "car": 4, "truck": 1, "people": 6, "animals": 3},
	"waterside": {"streets": 3, "forest tracks": 1, "zebras": 6, "signs": 1, "lamps": 8, "cottage": 1, "townhouse": 1, "houses": 10, "playground": 1, "garden": 1, "fuel": 1,
		"depot": 1, "stations": 2, "level crossings": 2, "lakes": 1, "pools": 6, "road bridges": 2, "railway bridges": 2, "footbridges": 1, "pier": 2, "boats": 1,
		"trains": 2, "car": 4, "truck": 1, "people": 6, "animals": 4},
}


static func missing(world, kind: String) -> Array[String]:
	var have := counts(world)
	var result: Array[String] = []
	for part in REQUIRED[kind]:
		if have.get(part, 0) < REQUIRED[kind][part]: result.append("%d of %d %s" % [have.get(part, 0), REQUIRED[kind][part], part])
	return result


static func counts(world) -> Dictionary:
	var crossings = world._walkways.pedestrian_crossings
	var have := {"streets": world._roads.paths.size() - world._roads.forest.size(), "forest tracks": world._roads.forest.size(), "zebras": crossings.roads.size(),
		"footbridges": crossings.bridges.size(), "signs": world._roads.signs.size(), "traffic lights": world._roads.traffic_lights.size(),
		"level crossings": world._roads.rail_crossings.size(), "road bridges": world._roads.bridges.size(), "railway bridges": world._streams.bridges.size(),
		"lakes": world._streams.lakes.size(), "pools": world._streams.pools.size(), "stations": world._stations.size(), "trains": world._trains.size(), "boats": world._boats.size(),
		"houses": 0, "lamps": 0, "people": 0, "animals": 0, "warehouse sidings": 0, "bus lines": 0}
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


## A dead-end track that ends right behind the warehouse, on the side away from the street.
static func _siding_behind(world, warehouse: Node2D) -> bool:
	for track in world._tracks:
		if track.closed: continue
		for end in [track.curve.sample_baked(0.0), track.curve.sample_baked(track.length())]:
			var local: Vector2 = warehouse.to_local(track.to_global(end))
			if absf(local.x) <= warehouse.BOUNDS.end.x + 20.0 and local.y > warehouse.BOUNDS.end.y and local.y < warehouse.BOUNDS.end.y + 50.0: return true
	return false
