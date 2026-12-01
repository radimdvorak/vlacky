extends RefCounted
## Extra gameplay objects for the isolated, non-saving Android benchmark.
const Main := preload("res://scripts/main.gd")

static func populate(world) -> Dictionary:
	var history: bool = world.record_object_history
	world.record_object_history = false
	for point in [Vector2(350, 470), Vector2(1550, 470)]:
		world._select_tool(Main.Toolbar.Action.PARKING)
		world._begin_feature(point)
		world._finish_feature()
	var lots: Array = world._features.filter(func(feature): return feature.kind == "parking")
	assert(lots.size() == 2, "Gameplay fixture requires two parking lots")
	for car in world._cars:
		if car.kind != "car": continue
		car.stopped = true
		for seat in car.seats:
			world._select_tool(Main.Toolbar.Action.PERSON)
			world._place_person(seat.global_position)
			assert(seat.load_item != null, "Gameplay fixture must fill car seats")
	# Park the last two cars; the earlier cars and buses remain in traffic.
	for slot in 2:
		var car = world._cars[-1 - slot]
		car.parked_lot = lots[0]
		car.parked_slot = slot
		car.road = -1
		car.turn = {}
		car.plan = {}
		car.speed = 0.0
		car.stopped = true
	lots[0].pose_cars()
	var track := Main.Track.new()
	var curve := Curve2D.new()
	curve.add_point(Vector2(1320, 800))
	curve.add_point(Vector2(1700, 800))
	track.use_curve(curve, false)
	world._track_layer.add_child(track)
	world._tracks.append(track)
	world._network.refresh()
	world._select_tool(Main.Toolbar.Action.DEPOT)
	world._begin_feature(Vector2(1690, 825))
	world._finish_feature()
	var depots: Array = world._features.filter(func(feature): return feature.kind == "depot")
	assert(depots.size() == 1, "Gameplay fixture requires an engine shed")
	depots[0].door_open = true
	depots[0].barrier = 1.0
	world._refresh_station_stops()
	world.record_object_history = history
	world._landscape.invalidate_clearance()
	world.world_state.notify_edited()
	world._select_tool(Main.Toolbar.Action.HAND)
	return {"parking_lots": lots.size(), "parked_cars": 2, "depots": depots.size(),
		"car_passengers": world._cars.filter(func(car): return car.kind == "car").size() * 2}
