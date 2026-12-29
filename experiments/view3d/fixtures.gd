extends RefCounted
## Deterministic larger worlds using the existing simulation and placement rules.
const Main := preload("res://scripts/main.gd")
const Junction := preload("res://scripts/rail_junction.gd")
const WorldPresets := preload("res://scripts/world_presets/world_presets.gd")
## The finished worlds of the menu, built by the game's own builder with seed 1.
const PRESET_KINDS := ["village", "town", "waterside"]
const SIZE := Vector2(2496, 1728)
const ORIGINS := [Vector2.ZERO, Vector2(1248, 0), Vector2(0, 864), Vector2(1248, 864)]

static func populate(world, kind: String) -> void:
	if kind in PRESET_KINDS:
		_populate_preset(world, kind)
		return
	seed(37511)
	var history: bool = world.record_object_history
	world.record_object_history = false
	for origin in ORIGINS:
		var loop := Main.Track.new()
		var curve := Curve2D.new()
		for i in 17:
			var angle := PI + i * TAU / 16
			var p: Vector2 = origin + Vector2(640, 400) + Vector2(cos(angle) * 420, sin(angle) * 180)
			var handle := Vector2(-sin(angle) * 420, cos(angle) * 180) * (4.0 / 3 * tan(TAU / 64))
			curve.add_point(p, -handle, handle)
		loop.use_curve(curve, true)
		world._track_layer.add_child(loop)
		world._tracks.append(loop)
		var branch := Main.Track.new()
		curve = Curve2D.new()
		for p in [Vector2(640, 220), Vector2(820, 165), Vector2(1040, 105)]: curve.add_point(origin + p)
		branch.use_curve(curve, false)
		world._track_layer.add_child(branch)
		world._tracks.append(branch)
		var junction := Junction.new()
		junction.position = origin + Vector2(640, 220)
		junction.selected = 1
		junction.z_index = 12
		var offset := loop.curve.get_closest_offset(junction.position)
		for direction in [-1, 1]:
			junction.ports.append({"track": loop, "origin": loop, "offset": offset, "direction": float(direction), "tangent": loop.curve.sample_baked_with_rotation(offset).x * direction})
		junction.ports.append({"track": branch, "origin": branch, "offset": 0.0, "direction": 1.0, "tangent": branch.curve.sample_baked_with_rotation(0).x})
		world.add_child(junction)
		world._switches.append(junction)
	for x in 52:
		for y in 36:
			var local := Vector2i(x % 26, y % 18)
			if (local.x < 9 and local.y >= 6 and local.y < 16) or (local.x >= 18 and local.y < 6): world.world_state.landscape_cells[Vector2i(x, y)] = "forest"
			elif local.x >= 14 and local.x < 22 and local.y >= 8 and local.y < 14: world.world_state.landscape_cells[Vector2i(x, y)] = "field"
	for x in [0, 1248]:
		world.world_state.stream_paths.append(PackedVector2Array([Vector2(x + 1130, 100), Vector2(x + 1160, 350), Vector2(x + 1120, 650), Vector2(x + 1140, 850), Vector2(x + 1130, 964), Vector2(x + 1160, 1214), Vector2(x + 1120, 1514), Vector2(x + 1140, 1660)]))
	for origin in ORIGINS:
		var lake := PackedVector2Array()
		for p in [Vector2(520, 640), Vector2(710, 625), Vector2(780, 690), Vector2(620, 750), Vector2(500, 710)]: lake.append(origin + p)
		world.world_state.lakes.append(lake)
	world._roads.replace([PackedVector2Array([Vector2(120, 390), Vector2(2448, 390)]), PackedVector2Array([Vector2(120, 1254), Vector2(2448, 1254)]), PackedVector2Array([Vector2(650, 390), Vector2(650, 1684)]), PackedVector2Array([Vector2(1898, 390), Vector2(1898, 1684)])])
	world._refresh_station_stops()
	for origin in ORIGINS:
		world._select_tool(Main.Toolbar.Action.SMALL_STATION)
		world._begin_station_placement(origin + Vector2(370, 220))
		world._finish_station_placement()
		if world._station != null: world._station.automatic_departure = true
		for placement in [[Main.Toolbar.Action.COTTAGE, Vector2(780, 440)], [Main.Toolbar.Action.FARM, Vector2(500, 300)], [Main.Toolbar.Action.TOWNHOUSE, Vector2(850, 510)], [Main.Toolbar.Action.BUS_STOP, Vector2(920, 350)], [Main.Toolbar.Action.BRIDGE, Vector2(1040, 390)], [Main.Toolbar.Action.TUNNEL, Vector2(900, 140)]]:
			world._select_tool(placement[0])
			world._begin_feature(origin + placement[1])
			world._finish_feature()
	var train_count := 5 if kind == "stress" else 3
	for i in train_count:
		world._place_train(ORIGINS[i % 4] + (Vector2(900, 280) if i == 4 else Vector2(430, 550)))
	for train in world._trains: train.set_stopped(false)
	var target := 32 if kind == "stress" else 10
	for wave in 30:
		for road in world._roads.network.curves:
			if world._cars.size() >= target: break
			var offset := 70.0 + wave * 85
			if offset > road.get_baked_length() - 70: continue
			var at: Transform2D = road.sample_baked_with_rotation(offset)
			var side := 1.0 if (wave + world._cars.size()) % 2 == 0 else -1.0
			world._select_tool(Main.Toolbar.Action.BUS if world._cars.size() < 2 else Main.Toolbar.Action.CAR)
			world._place_car(at.origin + Vector2(-at.x.y, at.x.x) * side * 13)
		if world._cars.size() >= target: break
	for car in world._cars: world.request_road_vehicle_action(car.get_instance_id(), "depart")
	# Keep genuine wagon and bus payloads in the larger fixture.
	for i in world._trains.size():
		var wagon = world._trains[i].cars[1]
		for item in world._cargo:
			if not item.is_person and item.get_parent() is Main.Station:
				item.place(wagon, Vector2.ZERO, false)
				wagon.load_item = item
				break
	for car in world._cars:
		if car.kind != "bus": continue
		for item in world._cargo:
			if item.is_person and item.get_parent().get("kind") == "bus_stop":
				item.place(car.seats[0], Vector2.ZERO, false)
				car.seats[0].load_item = item
				break
	world.record_object_history = history
	world._landscape.invalidate_clearance()
	world._landscape.queue_redraw()
	world.world_state.notify_edited()
	world._select_tool(Main.Toolbar.Action.HAND)
	assert(world._trains.size() == train_count and world._cars.size() == target, "Larger fixture did not reach the requested vehicle counts")


## A finished world (village, town or waterside) with seed 1, built exactly as the menu builds it:
## the empty-world reset, then `WorldPresets.build` on its history record. Trains and cars are
## explicitly sent off, as in the larger fixture, so every measured view has live traffic.
static func _populate_preset(world, kind: String) -> void:
	var history: bool = world.record_object_history
	world.record_object_history = false
	world._reset_world()
	var empty: Dictionary = world._capture_history_state()
	var built = WorldPresets.build(world, kind, 1, empty)
	for train in world._trains: train.set_stopped(false)
	for car in world._cars: world.request_road_vehicle_action(car.get_instance_id(), "depart")
	world._frame_view(built.plan.view)
	world.record_object_history = history
	world._landscape.invalidate_clearance()
	world._landscape.queue_redraw()
	world.world_state.notify_edited()
	world._select_tool(Main.Toolbar.Action.HAND)
	assert(world._trains.size() >= 1 and world._cars.size() >= 2, "Preset fixture %s did not reach its vehicles" % kind)
