extends RefCounted
const TowerGazing := preload("res://scripts/tower_gazing.gd")
const RoadKind := preload("res://scripts/road_kind.gd")
## Datový snímek dokončeného světa a zápis přes dočasný soubor s platnou zálohou.

const Track := preload("res://scripts/track.gd")
const FeatureKinds := preload("res://scripts/feature_kinds.gd")
const Train := preload("res://scripts/train.gd")
const Station := preload("res://scripts/station.gd")
const Cargo := preload("res://scripts/cargo.gd")
const Junction := preload("res://scripts/rail_junction.gd")
const RailFeature := preload("res://scripts/rail_feature.gd")
const Pier := preload("res://scripts/pier.gd")
const Landscape := preload("res://scripts/landscape.gd")
const Appearance := preload("res://scripts/appearance.gd")
const Streams := preload("res://scripts/streams.gd")
const StreamNetwork := preload("res://scripts/stream_network.gd")
const Roads := preload("res://scripts/roads.gd")
const Walkways := preload("res://scripts/walkways.gd")
const RoadSigns := preload("res://scripts/road_signs.gd")
const TrafficLights := preload("res://scripts/traffic_lights.gd")
const RailSignals := preload("res://scripts/rail_signals.gd")
const RoadCar := preload("res://scripts/road_car.gd")
const BusStop := preload("res://scripts/bus_stop.gd")
const BusTerminal := preload("res://scripts/bus_terminal.gd")
const Warehouse := preload("res://scripts/warehouse.gd")
const Observatory := preload("res://scripts/observatory.gd")
const Lamp := preload("res://scripts/lamp.gd")
const Snowman := preload("res://scripts/snowman.gd")
const Garden := preload("res://scripts/garden.gd")
const Playground := preload("res://scripts/playground.gd")
const ParkingLot := preload("res://scripts/parking_lot.gd")
const FuelStation := preload("res://scripts/fuel_station.gd")
const Depot := preload("res://scripts/depot.gd")
const RockCluster := preload("res://scripts/rock_cluster.gd")
const Boat := preload("res://scripts/boat.gd")
const Soundscape := preload("res://scripts/soundscape.gd")
const EntityState := preload("res://scripts/entity_state.gd")
const PersonLookAssign := preload("res://scripts/person_look_assign.gd")
const SkyTime := preload("res://scripts/astronomy/sky_time.gd")
const VERSION := 46
## Passing pools (tůňky) a stream may hold; each is a centre point on the stream.
const MAX_POOLS := 16
const MAX_FILE_BYTES := 64 * 1024 * 1024
# The live walk can differ by one 0.002 nudge, so this clamped walk allows a little more.
const TAIL_FIT_TOLERANCE := 0.005


## Omitting terrain is only for SaveJob, which receives its own cell dictionary.
static func capture(world, include_landscape := true) -> Dictionary:
	var tracks: Array = []
	for track in world._tracks:
		var points: Array = []
		for i in track.curve.point_count:
			var point: Vector2 = track.curve.get_point_position(i)
			var incoming: Vector2 = track.curve.get_point_in(i)
			var outgoing: Vector2 = track.curve.get_point_out(i)
			points.append([point.x, point.y, incoming.x, incoming.y, outgoing.x, outgoing.y])
		tracks.append({"points": points, "closed": track.closed, "bake": track.curve.bake_interval})
	var trains: Array = []
	for train in world._trains:
		var routes: Array = []
		for junction in train._route_choices:
			var switch_index: int = world._switches.find(junction)
			if switch_index < 0: continue
			for entry in train._route_choices[junction]:
				routes.append([switch_index, entry, train._route_choices[junction][entry]])
		trains.append({"track": world._tracks.find(train.track), "color": [train.color.r, train.color.g, train.color.b, train.color.a],
			"wagons": train.cars.size() - 1, "spacing": train._car_spacing, "head": clampf(train._head, train._min_head, train._max_head) if train.garage != null else train._head,
			"garage": world._features.find(train.garage) if train.garage != null else -1,
			"facing": train.facing, "direction": train._dir, "routes": routes, "speed_scale": train.speed_scale, "auto_drive": train.auto_drive})
	var stations: Array = []
	var station_nodes: Array = world._all_stations()
	for station in station_nodes:
		var station_record := {"position": _v(station.position), "rotation": station.rotation,
			"track": world._tracks.find(station.attached_track), "offset": station.dock_offset}
		station_record.merge(EntityState.capture_station(station))
		stations.append(station_record)
	var cargo: Array = []
	for item in world._cargo:
		var tint: Color = item.person_color
		var record := {"parent": "ground", "position": _v(world._lifts.resting_place(item)), "person": item.is_person,
			"color": [tint.r, tint.g, tint.b, tint.a]}
		record.merge(EntityState.capture_cargo(item, world._features, station_nodes))
		if item.get_parent() is RoadCar.Seat:
			var bus = item.get_parent().get_parent()
			record.parent = "bus"
			record["car"] = world._cars.find(bus)
			record["seat"] = bus.seats.find(item.get_parent())
		elif item.get_parent() is Boat and item.get_parent().seat_index_of(item) >= 0:
			record.parent = "boat"
			record["boat"] = world._boats.find(item.get_parent())
			record["seat"] = item.get_parent().seat_index_of(item)
		elif item.get_parent() is Boat:
			# A figure that only lies on a boat is no passenger: it stays on the ground.
			record.position = _v(world._cargo_layer.to_local(item.global_position))
		elif item.get_parent() is Pier:
			record.parent = "pier"
			record["feature"] = world._features.find(item.get_parent())
		elif item.get_parent() is BusStop or item.get_parent() is BusTerminal:
			record.parent = "bus_stop"
			record.position = _v(world._helpers.platform_position(item))
			record["feature"] = world._features.find(item.get_parent())
		elif item.get_parent() is Warehouse:
			record.parent = "warehouse"
			record.position = _v(world._helpers.platform_position(item))
			record["feature"] = world._features.find(item.get_parent())
		elif item.get_parent().has_method("is_house") and item.get_parent().is_house():
			record.parent = "house"
			record["feature"] = world._features.find(item.get_parent())
		elif item.play_slot == Cargo.TOWER:
			record.parent = "observatory"
			record["feature"] = world._features.find(item.get_parent())
		elif item.get_parent() is Playground or item.get_parent() is Garden:
			record.parent = "playground" if item.get_parent() is Playground else "garden"
			record["feature"] = world._features.find(item.get_parent())
			record["slot"] = item.play_slot
			record["progress"] = item.play_progress
		elif item.get_parent() is Station and item.get_parent() in station_nodes:
			record.parent = "station"
			record["station"] = station_nodes.find(item.get_parent())
		elif item.get_parent() is Train.Car and item.get_parent() in world._loose_wagons:
			record.parent = "loose"
			record["wagon"] = world._loose_wagons.find(item.get_parent())
		else:
			for i in world._trains.size():
				var wagon: int = world._trains[i].cars.find(item.get_parent())
				if wagon >= 0:
					record.parent = "wagon"
					record["train"] = i
					record["wagon"] = wagon
					break
		if record.parent == "ground": record.merge(world._walks.goal_record(item))
		cargo.append(record)
	var loose: Array = []
	for wagon in world._loose_wagons:
		loose.append({"track": world._tracks.find(wagon.loose_track), "offset": wagon.loose_offset,
			"position": _v(wagon.position), "rotation": wagon.rotation,
			"color": [wagon.color.r, wagon.color.g, wagon.color.b, wagon.color.a]})
	var switches: Array = []
	for junction in world._switches:
		var ports: Array = []
		for port in junction.ports:
			ports.append({"track": world._tracks.find(port.track), "offset": port.offset, "direction": port.direction, "tangent": _v(port.tangent)})
		switches.append({"position": _v(junction.position), "ports": ports, "selected": junction.selected})
	var features: Array = []
	for feature in world._features:
		var record := {"kind": feature.kind, "position": _v(feature.position), "rotation": feature.rotation,
			"track": world._tracks.find(feature.attached_track), "offset": feature.dock_offset, "length": feature.half_length}
		record.merge(EntityState.capture_feature(feature))
		if feature.kind == "lamp" and feature.host != null:
			record["host"] = world._features.find(feature.host)
			record["socket"] = feature.socket
		features.append(record)
	var landscape: Array = []
	if include_landscape:
		for cell in world._landscape.cells: landscape.append([cell.x, cell.y, world._landscape.cells[cell]])
	var streams: Array = []
	for path in world._streams.paths:
		var points: Array = []
		for point in path: points.append(_v(point))
		streams.append(points)
	var pools: Array = []
	for centre in world._streams.pools: pools.append(_v(centre))
	var roads: Array = []
	var lakes: Array = []
	for lake in world._streams.lakes:
		var points: Array = []
		for point in lake: points.append(_v(point))
		lakes.append(points)
	for path in world._roads.paths:
		var points: Array = []
		for point in path: points.append(_v(point))
		roads.append(points)
	var forest: Array = []
	for path in world._roads.forest:
		var points: Array = []
		for point in path: points.append(_v(point))
		forest.append(points)
	var signs: Array = []
	for sign in world._roads.signs:
		signs.append({"at": _v(sign.at), "main": [_v(sign.main[0]), _v(sign.main[1])], "stop": sign.stop})
	var traffic_lights: Array = []
	for record in world._roads.traffic_lights:
		traffic_lights.append({"at": _v(record.at)})
	# Railway signals: an optional key with positions only (track centre
	# and valid heading), like traffic_lights above; an older game
	# ignores it and loads the world without signals (written at VERSION 45,
	# so its backup rotation is unaffected), a newer one drops a signal
	# whose track is gone on resolve.
	var train_signals: Array = []
	for record in world._train_signals:
		train_signals.append({"at": _v(record.at), "heading": _v(record.heading)})
	var walkways: Array = []
	for path in world._walkways.paths:
		var points: Array = []
		for point in path: points.append(_v(point))
		walkways.append(points)
	var cars: Array = []
	for car in world._cars:
		var record: Dictionary = car.capture_motion()
		# Keep just a hint. The derived deck and its height are rebuilt on load.
		if car.live_support(): record["deck"] = {"road": car.support_road, "offset": car.support_offset}
		record.erase("support_road")
		record.erase("support_offset")
		record.erase("support_at")
		if car.mud <= 0.0: record.erase("mud")  # Optional: without it the vehicle is clean.
		record.position = _v(record.position)
		record.color = [car.color.r, car.color.g, car.color.b, car.color.a]
		if not record.turn.is_empty():
			var points: Array = []
			for point in record.turn.points: points.append(_v(point))
			record.turn.points = points
		if car.parked_lot != null: record["parked"] = {"lot": world._features.find(car.parked_lot), "slot": car.parked_slot, "auto": car.auto_parked}
		cars.append(record)
	var boats: Array = []
	for boat in world._boats:
		boats.append(boat.capture_state())
	var snapshot := {"version": VERSION, "tracks": tracks, "trains": trains, "stations": stations, "cargo": cargo, "switches": switches, "landscape": landscape,
		"streams": streams, "lakes": lakes, "pools": pools, "generated_ground": world._landscape.generated, "roads": roads, "forest_roads": forest, "road_signs": signs, "traffic_lights": traffic_lights, "train_signals": train_signals, "walkways": walkways, "cars": cars, "boats": boats, "features": features, "appearance": world._appearance.mode, "battery_saver": world.battery_saver, "loose_wagons": loose, "camera": {"position": _v(world._camera.position), "zoom": world._camera.zoom.x}, "color_index": world._color_i, "look_counter": world.look_counter}
	snapshot.merge(EntityState.capture_environment(world))
	# The cycle countdown is saved with the world (never in undo snapshots) and
	# clamped to the chosen interval, so a preview override cannot write a
	# remaining time that validation would reject on the next load.
	var minutes := int(world._season_auto_minutes) if world._season_auto_minutes in Appearance.SEASON_AUTO_INTERVALS else Appearance.SEASON_AUTO_DEFAULT_MINUTES
	snapshot["season_auto_minutes"] = minutes
	snapshot["season_auto_remaining"] = clampf(float(world._season_auto_remaining), 0.0, float(minutes) * 60.0) if is_finite(float(world._season_auto_remaining)) else float(minutes) * 60.0
	# The game-day clock position is saved with the world only (like the
	# season countdown above), never in an undo snapshot.
	var day_minutes := int(world._day_auto_minutes) if world._day_auto_minutes in [10, 20, 40, 60] else 20
	snapshot["day_auto_minutes"] = day_minutes
	snapshot["day_progress"] = fposmod(float(world._day_progress), 1.0) if is_finite(float(world._day_progress)) else SkyTime.ANCHOR_PROGRESS.get(world._day_phase, SkyTime.ANCHOR_PROGRESS["day"])
	return snapshot


static func restore(world, data: Dictionary) -> void:
	# Volá se jen nad kompletně ověřenými daty a novým prázdným světem.
	# A full restore replaces the world: views drop per-world model caches even when
	# the new static content happens to be identical (empty reset).
	world.world_state.generation += 1
	data = data.duplicate(true)
	# Optional: older saves keep the uncapped default.
	world.battery_saver = data.get("battery_saver", false)
	Engine.max_fps = 30 if world.battery_saver else 0
	world._toolbar.set_battery_saver(world.battery_saver)
	# Missing in older worlds: start above the saved cargo so new figures do not
	# repeat the first seed run. A valid counter is kept exactly.
	world.look_counter = PersonLookAssign.restored_counter(data)
	world._landscape.generated = data.generated_ground
	for lake in data.lakes: world._streams.lakes.append(_car_points(lake))
	for cell in data.landscape: world._landscape.cells[Vector2i(int(cell[0]), int(cell[1]))] = cell[2]
	for record in data.streams:
		var points := PackedVector2Array()
		for point in record: points.append(_point(point))
		world._streams.paths.append(points)
	for record in data.get("pools", []): world._streams.pools.append(_point(record))
	for record in data.roads:
		var points := PackedVector2Array()
		for point in record: points.append(_point(point))
		world._roads.paths.append(points)
	var original_roads: Array = world._roads.paths.duplicate()
	var forest: Array = []
	for record in data.get("forest_roads", []):
		var points := PackedVector2Array()
		for point in record: points.append(_point(point))
		forest.append(points)
	world._roads.set_forest(forest)
	# Older worlds have no signs: their junctions keep the right-hand rule.
	var signs: Array = []
	for record in data.get("road_signs", []):
		# Directions are unit vectors; a damaged one is normalised or, with no length, dropped.
		var first := _point(record.main[0])
		var second := _point(record.main[1])
		if first.length() < 0.001 or second.length() < 0.001: continue
		signs.append({"at": _point(record.at), "main": PackedVector2Array([first.normalized(), second.normalized()]), "stop": record.stop})
	world._roads.signs = signs
	# Older worlds have no traffic lights: their junctions run unsignalized.
	var traffic_lights: Array = []
	for record in data.get("traffic_lights", []):
		traffic_lights.append({"at": _point(record.at)})
	world._roads.traffic_lights = traffic_lights
	# Older worlds have no railway signals: their tracks run unsignalized.
	var train_signals: Array = []
	for record in data.get("train_signals", []):
		var heading := _point(record.heading)
		if heading.length() < 0.001: continue
		train_signals.append({"at": _point(record.at), "heading": heading.normalized()})
	world._train_signals = train_signals
	var walkways: Array = []
	for record in data.get("walkways", []):
		var points := PackedVector2Array()
		for point in record: points.append(_point(point))
		walkways.append(points)
	# Assign only: crossings need the road network and rails built further below.
	world._walkways.paths = walkways
	for record in data.tracks:
		var track := Track.new()
		world._track_layer.add_child(track)
		track.use_curve(_curve(record), record.closed)
		world._tracks.append(track)
	for record in data.switches:
		var junction := Junction.new()
		junction.position = _point(record.position)
		junction.selected = int(record.selected)
		junction.z_index = 12
		for port in record.ports:
			junction.ports.append({"track": world._tracks[int(port.track)] if port.track >= 0 else null,
				"origin": world._tracks[int(port.track)] if port.track >= 0 else null,
				"offset": port.offset, "direction": port.direction, "tangent": _point(port.tangent)})
		world.add_child(junction)
		world._switches.append(junction)
	world._network.refresh()
	for record in data.trains:
		var train := Train.new()
		train.network = world._network
		var color: Array = record.color
		train.setup(world._tracks[int(record.track)], Color(color[0], color[1], color[2], color[3]), int(record.wagons))
		for route in record.routes:
			var junction = world._switches[int(route[0])]
			if not train._route_choices.has(junction): train._route_choices[junction] = {}
			train._route_choices[junction][int(route[1])] = int(route[2])
		train.restore_parked(record.head, record.facing, record.direction, record.spacing)
		train.speed_scale = clampf(float(record.get("speed_scale", 1.0)), 0.5, 2.0)
		train.set_auto_drive(record.get("auto_drive", false) == true)
		train.puff.connect(world._smoke.add_puff)
		world._train_layer.add_child(train)
		world._trains.append(train)
	for record in data.stations:
		var station := Station.new()
		world.add_child(station)
		station.position = _point(record.position)
		station.rotation = record.rotation
		station.attached_track = world._tracks[int(record.track)] if record.track >= 0 else null
		station.dock_offset = record.offset
		EntityState.apply_station(station, record)
		station.z_index = 1
		world._station = station
		world._stations.append(station)
	for record in data.loose_wagons:
		var wagon := Train.Car.new()
		wagon.color = Color(record.color[0], record.color[1], record.color[2], record.color[3])
		world._cargo_layer.add_child(wagon)
		wagon.position = _point(record.position)
		wagon.rotation = record.rotation
		wagon.loose_track = world._tracks[int(record.track)] if record.track >= 0 else null
		wagon.loose_offset = record.offset
		world._loose_wagons.append(wagon)
	for record in data.features:
		var feature := Observatory.new() if record.kind == "observatory" else Pier.new() if record.kind == "pier" else Garden.new() if record.kind == "garden" else Lamp.new() if record.kind == "lamp" else Snowman.new() if record.kind == "snowman" else Playground.new() if record.kind == "playground" else RockCluster.new() if record.kind == "rocks" else (Warehouse.new() if record.kind == "warehouse" else (BusTerminal.new() if record.kind == "bus_terminal" else (BusStop.new() if record.kind == "bus_stop" else (FuelStation.new() if record.kind == "fuel" else (ParkingLot.new() if record.kind == "parking" else (Depot.new() if record.kind == "depot" else RailFeature.new()))))))
		feature.kind = record.kind
		feature.world = world
		feature.position = _point(record.position)
		feature.rotation = record.rotation
		feature.attached_track = world._tracks[int(record.track)] if record.track >= 0 else null
		feature.dock_offset = record.offset
		feature.half_length = clampf(record.get("length", feature.half_length), RailFeature.TUNNEL_MIN_HALF * 0.5, RailFeature.TUNNEL_MAX_HALF)
		EntityState.apply_feature(feature, record)
		world.add_child(feature)
		world._features.append(feature)
	# Lamps in playground sockets refer to their yard by position in the list.
	for i in data.features.size():
		var record: Dictionary = data.features[i]
		if record.has("host"):
			world._features[i].host = world._features[int(record.host)]
			world._features[i].socket = int(record.socket)
	world._appearance.set_mode(data.appearance)
	EntityState.apply_environment(world, data)
	world._color_i = int(data.color_index)
	world._camera.position = _point(data.camera.position)
	world._camera.zoom = Vector2.ONE * clampf(data.camera.zoom, 0.4, 2.5)
	world._camera.force_update_scroll()
	world._streams.absorb_legacy_water()
	# Prepare the road graph before the one shared water/bridge/crossing refresh.
	world._roads.prepare_network()
	world._refresh_station_stops()
	# The footpath graph depends on lakes too; rebuild it once the restored water
	# and rails are in place, before any walker starts from the saved route.
	if world._walkways != null: world._walkways.refresh()
	for i in data.trains.size():
		var shed: int = int(data.trains[i].get("garage", -1))
		if shed >= 0: world._trains[i].enter_garage(world._features[shed])
	for record in data.cars:
		var state: Dictionary = record.duplicate(true)
		# Never pass raw history fields to restore_motion.
		for key in ["support_road", "support_offset", "support_at"]: state.erase(key)
		state.position = _point(record.position)
		state.color = Color(record.color[0], record.color[1], record.color[2], record.color[3])
		if original_roads != world._roads.paths and state.road >= 0:
			var mapped := Roads.Geometry.remap(world._roads.paths, original_roads, int(state.road), state.offset, int(state.direction))
			if not mapped.is_empty(): state.merge(mapped, true)
			if not state.turn.is_empty():
				var target := Roads.Geometry.remap(world._roads.paths, original_roads, int(state.turn.road), state.turn.offset, int(state.turn.direction))
				if not target.is_empty(): state.turn.merge(target, true)
		state.stopped = true  # Like restored trains, restart waits for a child's tap.
		if not state.turn.is_empty(): state.turn.points = _car_points(state.turn.points)
		var car := RoadCar.new()
		car.kind = record.kind
		car.world = world
		world.add_child(car)
		car.restore_motion(state)
		if record.has("parked"):
			car.parked_lot = world._features[int(record.parked.lot)]
			car.parked_slot = int(record.parked.slot)
			car.auto_parked = record.parked.get("auto", false) == true
			car.refresh_visual()
		world._cars.append(car)
	for record in data.get("boats", []):
		var boat := Boat.new()
		boat.world = world
		world.add_child(boat)
		boat.restore_state(record)
		world._boats.append(boat)
	world._settle_boats()
	var station_nodes: Array = world._all_stations()
	for i in data.cargo.size():
		var record: Dictionary = data.cargo[i]
		var parent: Node2D = world._cargo_layer
		if record.parent == "station":
			parent = world._stations[int(record.station)]
		elif record.parent == "wagon":
			parent = world._trains[int(record.train)].cars[int(record.wagon)]
		elif record.parent == "loose":
			parent = world._loose_wagons[int(record.wagon)]
		elif record.parent == "bus":
			parent = world._cars[int(record.car)].seats[int(record.seat)]
		elif record.parent == "boat" and _boat_seat(record) >= 0:
			parent = world._boats[int(record.boat)]
		elif record.parent in ["bus_stop", "warehouse", "pier", "playground", "garden", "house", "observatory"]:
			parent = world._features[int(record.feature)]
		var item := Cargo.new()
		item.is_person = record.person
		item.character_kind = record.character
		item.person_color = Color(record.color[0], record.color[1], record.color[2], record.color[3])
		parent.add_child(item)
		# A boat passenger sits at its seat, whatever position an older save remembers.
		var local := _point(record.position)
		if parent is Boat: local = Boat.SEAT_LOCALS[_boat_seat(record)]
		item.place(parent, local, false)
		if record.parent in ["playground", "garden"]:
			item.play_slot = record.slot
			item.play_progress = record.progress
		if record.parent == "house":
			item.play_slot = Cargo.HOME
			item.hide()
		elif record.parent == "observatory":
			item.play_slot = Cargo.TOWER
			item.hide()
		# After the place is known, so that the time it played survives.
		EntityState.apply_cargo(item, record, world._features, station_nodes, i)
		if parent is Boat:
			parent.seat_item(item, _boat_seat(record))
		elif record.parent in ["wagon", "loose", "bus"]:
			parent.load_item = item
		if record.parent == "ground": world._walks.restore_goal(item, record)
		world._cargo.append(item)
	world._walks.gazing.reset()
	world._walks.resume_all()
	world._traffic.adopt_network()
	world._parking.adopt()
	for feature in world._features:
		if feature.kind in ["playground", "garden"]: feature.refresh()
	world._toolbar.set_can_undo(false)
	world.world_state.notify_edited()
	world.invalidate_free_drive_obstacles()
	for i in data.cars.size():
		var car = world._cars[i]
		var deck = data.cars[i].get("deck")
		if car.road >= 0 or car.parked_lot != null or not deck is Dictionary: continue
		if not _index(deck.get("road"), 0, world._roads.paths.size() - 1) or not _number(deck.get("offset")): continue
		world._free_drive.restore_deck(car, int(deck.road), float(deck.offset))
	world.recover_free_drive_parking()
	# Signals match the restored tracks and start automatic (live hand
	# state is never saved, so a load always returns them to automatic).
	if world.get("_rail_signals") != null: world._rail_signals.reset_live()
	world.queue_redraw()


static func load_world(path: String) -> Dictionary:
	var primary := _read_document(path)
	if _future_version(primary):
		return {"status": "unsupported"}
	if validate(primary):
		return {"status": "loaded", "data": primary, "recovered": false}
	var backup := _read_document(path + ".bak")
	if _future_version(backup):
		return {"status": "unsupported"}
	if validate(backup):
		return {"status": "loaded", "data": backup, "recovered": true}
	return {"status": "invalid" if FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak") else "missing"}


## Hudební pole uložená ve světě před verzí 39 pro jednorázový přenos do `audio.cfg`.
## Čte se bez ověření celého světa, takže i nepoužitelný svět může předat nastavení zvuku.
static func legacy_audio(path: String) -> Dictionary:
	var data := _read_document(path)
	if data.is_empty(): data = _read_document(path + ".bak")
	var result := {}
	if data.get("music_enabled") is bool: result["music_enabled"] = data.music_enabled
	if _number(data.get("music_volume")): result["music_volume"] = float(data.music_volume)
	return result


static func save_world(path: String, data: Dictionary) -> Error:
	if not validate(data):
		return ERR_INVALID_DATA
	return _save_encoded(path, encode(data))


## A detached snapshot may be encoded/validated/written by a single worker.
## The caller owns the snapshot and must not mutate it while this runs.
static func save_snapshot(path: String, data: Dictionary, previous := "") -> Dictionary:
	if not validate(data): return {"error": ERR_INVALID_DATA, "encoded": ""}
	var encoded := encode(data)
	var error := OK
	if encoded != previous or not FileAccess.file_exists(path): error = _save_encoded(path, encoded)
	return {"error": error, "encoded": encoded}


static func _save_encoded(path: String, encoded: String) -> Error:
	# Read and validate the primary once; both the block precedence and
	# the backup rotation below work from that same document.
	var primary := _read_document(path)
	var primary_valid := validate(primary)
	var reason := _blocked_reason(primary, primary_valid, path)
	if reason == "newer_format":
		return ERR_UNAVAILABLE
	if reason == "unreadable":
		# Neznámá či poškozená data bez použitelné zálohy automaticky nepřepisovat.
		return ERR_FILE_CORRUPT
	if primary_valid:
		var backup_error := _write_atomic(path + ".bak", encode(primary))
		if backup_error != OK:
			return backup_error
	return _write_atomic(path, encoded)


static func encode(data) -> String:
	return JSON.stringify(data, "", true, true)


static func _write_atomic(path: String, contents: String) -> Error:
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var stored := file.store_string(contents)
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK:
		return error
	if not stored:
		return ERR_FILE_CANT_WRITE
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(path + ".tmp"), ProjectSettings.globalize_path(path))


static func _read_document(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_FILE_BYTES:
		return {}
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK or not json.data is Dictionary:
		return {}
	var data := _upgrade(json.data)
	if data.get("version") == VERSION and data.get("boats") is Array:
		for record in data.boats:
			if record is Dictionary and not _valid_boat_route(record):
				record.erase("route")
				record.erase("leg")
				record.erase("goal")
				record.erase("turn")
	return data


static func _upgrade(data: Dictionary) -> Dictionary:
	if data.get("version") == 1:
		data = data.duplicate(true)
		data["stations"] = [data.station] if data.get("station") is Dictionary else []
		data.erase("station")
		if data.get("cargo") is Array:
			for item in data.cargo:
				if item is Dictionary and item.get("parent") == "station":
					item["station"] = 0
		data.version = 2
	if data.get("version") == 2:
		data["loose_wagons"] = data.get("loose_wagons", [])
		if data.get("cargo") is Array:
			for item in data.cargo:
				if item is Dictionary: item["person"] = item.get("person", false)
		data.version = 3
	if data.get("version") == 3:
		data["switches"] = data.get("switches", [])
		if data.get("trains") is Array:
			for train in data.trains:
				if train is Dictionary: train["routes"] = train.get("routes", [])
		data.version = 4
	if data.get("version") == 4:
		data["features"] = data.get("features", [])
		data["evening"] = data.get("evening", false)
		data.version = 5
	if data.get("version") == 5:
		if data.get("stations") is Array:
			for station in data.stations:
				if station is Dictionary: station["automatic_departure"] = false
		data.version = 6
	if data.get("version") == 6:
		if data.get("cargo") is Array:
			var tint := Color("648fc0")
			for item in data.cargo:
				if item is Dictionary: item["color"] = [tint.r, tint.g, tint.b, tint.a]
		data.version = 7
	if data.get("version") == 7:
		if data.get("cargo") is Array:
			for item in data.cargo:
				if item is Dictionary: item["character"] = "person" if item.get("person", false) == true else ""
		data.version = 8
	if data.get("version") == 8:
		if data.get("cargo") is Array and data.get("features") is Array:
			var features: Array = []
			for feature in data.features:
				if feature is Dictionary and feature.get("kind") == "animal":
					data.cargo.append({"parent": "ground", "position": feature.get("position"),
						"person": false, "character": "rabbit", "color": [0.39, 0.56, 0.75, 1.0]})
				else:
					features.append(feature)
			data.features = features
		data.version = 9
	if data.get("version") == 9:
		data["landscape"] = []
		data.version = 10
	if data.get("version") == 10:
		data["season"] = "summer"
		data["appearance"] = "auto"
		data.version = 11
	if data.get("version") == 11:
		data.version = 12
	if data.get("version") == 12:
		if data.get("stations") is Array:
			for station in data.stations:
				if station is Dictionary: station["small"] = false
		data.version = 13
	if data.get("version") == 13:
		data["streams"] = []
		data.version = 14
	if data.get("version") == 14:
		data["roads"] = []
		data.version = 15
	if data.get("version") == 15:
		data["cars"] = []
		data.version = 16
	if data.get("version") == 16:
		data["music_enabled"] = true
		data.version = 17
	if data.get("version") == 17:
		data["lakes"] = []
		data["generated_ground"] = false
		data.version = 18
	if data.get("version") == 18:
		if data.get("cars") is Array:
			for car in data.cars:
				if car is Dictionary: car["kind"] = "car"
		data.version = 19
	if data.get("version") == 19:
		data["weather"] = "clear"
		data.version = 20
	if data.get("version") == 20:
		if data.get("features") is Array:
			for feature in data.features:
				if feature is Dictionary and feature.get("kind") == "bridge": feature["creates_water"] = true
		data.version = 21
	if data.get("version") == 21:
		data["music_volume"] = Soundscape.DEFAULT_VOLUME
		data.version = 22
	if data.get("version") == 22:
		data.version = 23  # Parking lots and parked cars are new optional records.
	if data.get("version") == 23:
		data.version = 24  # Engine sheds are a new feature kind with an optional door state.
	if data.get("version") == 24:
		data.version = 25  # Passengers may also sit in cars.
	if data.get("version") == 25:
		data.version = 26  # Rock clusters store their chosen shape.
	if data.get("version") == 26:
		data.version = 27  # Terminal loops may store multi-segment manoeuvres.
	if data.get("version") == 27:
		data.version = 28  # Playground passengers retain their slot and slide progress.
	if data.get("version") == 28:
		data.version = 29  # Lamps are an optional scenery feature.
	if data.get("version") == 29:
		data.version = 30  # Garden plots join lamp-equipped worlds.
	if data.get("version") == 30:
		data.version = 31  # A character may wait indoors, owned by a house.
	if data.get("version") == 31:
		data.version = 32  # A lamp may stand in a playground socket and follow it.
	if data.get("version") == 32:
		data.version = 33  # Small sailboats on lakes are a new saved toy.
		data["boats"] = []
	if data.get("version") == 33:
		data.version = 34  # Pier poses and characters standing on their decks.
	if data.get("version") == 34:
		data.version = 35  # A passenger can ride on a sailboat.
	if data.get("version") == 35:
		data.version = 36  # A sailboat has two seats; a passenger records its seat.
		for record in data.get("cargo", []):
			if record is Dictionary and record.get("parent") == "boat": record["seat"] = 0
	if data.get("version") == 36:
		data.version = 37  # A sailboat may sail a stream; passing pools are new on streams.
		data["pools"] = []
		for record in data.get("boats", []):
			if record is Dictionary:
				record["stream"] = null
				record["route"] = []
	if data.get("version") == 37:
		data.version = 38  # The Christmas mode is off in older worlds.
		data["christmas"] = false
	if data.get("version") == 38:
		data.version = 39  # Music settings moved to audio.cfg; old music fields are ignored.
	if data.get("version") == 39:
		data.version = 40  # Snowmen are a new toy the child builds; the winter look is shown from the season.
	if data.get("version") == 40:
		data.version = 41  # Automatic season cycling starts off, ten minutes per season.
		data["season_auto"] = false
		data["season_auto_minutes"] = Appearance.SEASON_AUTO_DEFAULT_MINUTES
		data["season_auto_remaining"] = float(Appearance.SEASON_AUTO_DEFAULT_MINUTES) * 60.0
	if data.get("version") == 41:
		data.version = 42  # The light phase is explicit now: day, evening or night.
		data["day_phase"] = "evening" if data.get("evening", false) else "day"
	if data.get("version") == 42:
		data.version = 43  # Morning joins the cycle; the day may cycle automatically.
		data["day_auto"] = false
		data["day_auto_minutes"] = 20
		var phase: String = data.get("day_phase", "day") if data.get("day_phase", "day") in ["morning", "day", "evening", "night"] else "day"
		data["day_progress"] = SkyTime.ANCHOR_PROGRESS.get(phase, SkyTime.ANCHOR_PROGRESS["day"])
	if data.get("version") == 43:
		# Truck slots reuse the road seat record. A v43 reader rejects the
		# new vehicle kind, so mark the file newer before backup recovery.
		data.version = 44
	if data.get("version") == 44:
		# Roadside warehouse building and warehouse-parented crates.
		data.version = 45
	if data.get("version") == 45:
		# Observatory building; its dome state is live and never saved.
		data.version = 46
	return data


## The seat a saved passenger records on a boat, or -1 when the record names none.
static func _boat_seat(record: Dictionary) -> int:
	if record.get("parent") != "boat": return -1
	var seat := int(record.get("seat", -1))
	return seat if seat >= 0 and seat < Boat.SEAT_LOCALS.size() else -1


static func _future_version(data: Dictionary) -> bool:
	return _number(data.get("version")) and data.version > VERSION


## Why writing a fresh snapshot over path can never succeed, or "" when it
## may. Mirrors load_world precedence and the _save_encoded guard in one
## place: a newer format in the primary, or in the backup while the
## primary is missing/invalid, is "newer_format" (refused with
## ERR_UNAVAILABLE so a newer backup is never rotated away); an invalid
## primary with no usable backup is "unreadable" (ERR_FILE_CORRUPT). A
## valid primary or a valid same-format backup (ordinary recovery) leaves
## saving free, as does a missing primary with no newer backup.
static func blocked_save_reason(path: String) -> String:
	var primary := _read_document(path)
	return _blocked_reason(primary, validate(primary), path)


## The precedence above over an already read primary: reading and
## validating it again here would double the cost of every healthy save.
static func _blocked_reason(primary: Dictionary, primary_valid: bool, path: String) -> String:
	if _future_version(primary):
		return "newer_format"
	if primary_valid:
		return ""
	var backup := _read_document(path + ".bak")
	if _future_version(backup):
		return "newer_format"
	if validate(backup):
		return ""
	if FileAccess.file_exists(path):
		return "unreadable"
	return ""


static func validate(data: Dictionary) -> bool:
	if not _index(data.get("version"), VERSION, VERSION) or not _index(data.get("color_index"), 0, 2147483647):
		return false
	for key in ["tracks", "trains", "cargo", "stations", "loose_wagons", "switches", "features", "landscape", "streams", "lakes", "pools", "roads", "cars", "boats"]:
		if not data.get(key) is Array:
			return false
	if data.pools.size() > MAX_POOLS: return false
	for centre in data.pools:
		if not _vector(centre): return false
	if data.tracks.size() > 8192 or data.trains.size() > 8192 or data.cargo.size() > 65536:
		return false
	if not EntityState.validate_environment(data): return false
	# Music fields come only from worlds saved before version 39; new worlds do not carry them.
	if data.has("music_enabled") and not data.music_enabled is bool: return false
	if data.has("battery_saver") and not data.battery_saver is bool: return false
	if data.has("music_volume") and (not _number(data.music_volume) or data.music_volume < 0 or data.music_volume > 1): return false
	if not data.get("generated_ground") is bool or not _valid_lakes(data.lakes): return false
	if data.get("appearance") not in Appearance.MODES: return false
	if data.landscape.size() > Landscape.MAX_CELLS: return false
	if not _valid_roads(data.roads): return false
	if data.has("forest_roads") and not (data.forest_roads is Array and _valid_roads(data.forest_roads)): return false
	if data.has("walkways") and not (data.walkways is Array and _valid_walkways(data.walkways)): return false
	if data.has("road_signs") and not (data.road_signs is Array and _valid_road_signs(data.road_signs)): return false
	if data.has("traffic_lights") and not (data.traffic_lights is Array and _valid_traffic_lights(data.traffic_lights)): return false
	if data.has("train_signals") and not (data.train_signals is Array and _valid_train_signals(data.train_signals)): return false
	if not _valid_cars(data): return false
	if not _valid_boats(data.boats): return false
	if data.streams.size() > Streams.MAX_PATHS: return false
	var water_points := 0
	var water_length := 0.0
	for path in data.streams:
		if not path is Array or path.size() < 2 or path.size() > Streams.MAX_POINTS: return false
		water_points += path.size()
		if water_points > Streams.MAX_TOTAL_POINTS: return false
		var path_length := 0.0
		for i in path.size():
			if not _vector(path[i]): return false
			if i > 0: path_length += _point(path[i]).distance_to(_point(path[i - 1]))
		if path_length < 0.01: return false
		water_length += path_length
		if water_length > 262144: return false
	var painted: Dictionary = {}
	for cell in data.landscape:
		if not cell is Array or cell.size() != 3: return false
		if not _index(cell[0], -1000000, 1000000) or not _index(cell[1], -1000000, 1000000) or cell[2] not in ["forest", "field"]: return false
		var key := Vector2i(int(cell[0]), int(cell[1]))
		if painted.has(key): return false
		painted[key] = true
	var camera = data.get("camera")
	if not camera is Dictionary or not _vector(camera.get("position")) or not _number(camera.get("zoom")):
		return false
	if camera.zoom < 0.3999 or camera.zoom > 2.5001:
		return false
	var lengths: Array = []
	var total_points := 0
	var baking_budget := 0.0
	for record in data.tracks:
		if not record is Dictionary or not record.get("closed") is bool or not record.get("points") is Array:
			return false
		if not _number(record.get("bake")) or record.bake < 1.0 or record.bake > 16.0 or record.points.size() < 2:
			return false
		total_points += record.points.size()
		if total_points > 500000:
			return false
		var previous: Array = []
		for point in record.points:
			if not point is Array or point.size() != 6:
				return false
			for component in point:
				if not _number(component):
					return false
			if not previous.is_empty():
				var a := Vector2(previous[0], previous[1])
				var b := a + Vector2(previous[4], previous[5])
				var d := Vector2(point[0], point[1])
				var c := d + Vector2(point[2], point[3])
				# Omezit práci ještě před nativním bake, i pro číselně platný obří segment.
				baking_budget += (a.distance_to(b) + b.distance_to(c) + c.distance_to(d)) / record.bake
				if baking_budget > 1000000:
					return false
			previous = point
		var curve := _curve(record)
		var length := curve.get_baked_length()
		if not is_finite(length) or length < 0.01:
			return false
		if record.closed and curve.get_point_position(0).distance_to(curve.get_point_position(curve.point_count - 1)) > 0.01:
			return false
		lengths.append(length)
	for junction in data.switches:
		if not junction is Dictionary or not _vector(junction.get("position")) or not junction.get("ports") is Array: return false
		if junction.ports.size() < 2 or junction.ports.size() > 3 or not _index(junction.get("selected"), 1, junction.ports.size() - 1): return false
		for port in junction.ports:
			if not port is Dictionary or not _index(port.get("track"), -1, lengths.size() - 1): return false
			if not _number(port.get("offset")) or not _vector(port.get("tangent")) or port.get("direction") not in [-1.0, 1.0]: return false
			if port.offset < 0 or (port.track >= 0 and port.offset > lengths[int(port.track)] + 0.01): return false
	for record in data.trains:
		if not record is Dictionary or not _index(record.get("track"), 0, lengths.size() - 1) or not _index(record.get("wagons"), 0, Train.MAX_WAGONS):
			return false
		if not record.get("color") is Array or record.color.size() != 4:
			return false
		for component in record.color:
			if not _number(component) or component < 0.0 or component > 1.0:
				return false
		if not _number(record.get("spacing")) or record.spacing <= 0.0 or record.spacing > Train.CAR_SPACING + 0.001:
			return false
		if not _number(record.get("facing")) or not _number(record.get("direction")) or not _number(record.get("head")):
			return false
		if record.facing not in [-1.0, 1.0] or record.direction not in [-1.0, 1.0]:
			return false
		if record.has("auto_drive") and not record.auto_drive is bool: return false
		var length: float = lengths[int(record.track)]
		if record.head < 0.0 or record.head > length + 0.01:
			return false
		if record.has("garage"):
			if not _index(record.garage, -1, data.features.size() - 1): return false
			if record.garage >= 0 and (data.features[int(record.garage)].get("kind") != "depot" or data.tracks[int(record.track)].closed): return false
		if not record.get("routes") is Array: return false
		for route in record.routes:
			if not route is Array or route.size() != 3 or not _index(route[0], 0, data.switches.size() - 1): return false
			if not _index(route[1], 0, data.switches[int(route[0])].ports.size() - 1) or not _index(route[2], 0, data.switches[int(route[0])].ports.size() - 1): return false
		# Only now are route indices safe to walk. A formation may legally
		# straddle an inner switch past the nominal single-track span limit
		# while its tail travels on the continuation route; what must fit is
		# the whole span along that walked route. Garage formations slide
		# into the shed past the rail end by design and keep the head clamp.
		if int(record.get("garage", -1)) < 0 and not data.tracks[int(record.track)].closed and not _tail_fits(data, record, lengths):
			return false
	for station in data.stations:
		if not station is Dictionary or not _vector(station.get("position")) or not _number(station.get("rotation")):
			return false
		if not EntityState.validate_station(station):
			return false
		if not _index(station.get("track"), -1, lengths.size() - 1) or not _number(station.get("offset")) or station.offset < 0.0:
			return false
		if station.track >= 0 and station.offset > lengths[int(station.track)] + 0.01:
			return false
	var occupied: Dictionary = {}
	for feature in data.features:
		if not feature is Dictionary: return false
		if feature.get("kind") not in ["animal", "crossing", "bridge", "tunnel", "bus_stop", "warehouse", "parking", "fuel", "depot", "rocks", "bus_terminal", "playground", "lamp", "garden", "observatory", "pier", "snowman"] and feature.get("kind") not in RailFeature.HouseArt.KINDS: return false
		if not EntityState.validate_feature(feature): return false
		if not _vector(feature.get("position")) or not _number(feature.get("rotation")) or not _number(feature.get("offset")): return false
		if feature.kind == "pier" and (feature.get("track") != -1 or feature.offset not in [-1.0, 1.0] or not _index(feature.get("flag"), 0, Pier.Flags.COLORS.size() - 1)): return false
		if feature.has("length") and not _number(feature.length): return false
		if feature.has("host"):
			if feature.kind != "lamp" or not _index(feature.get("host"), 0, data.features.size() - 1) or not _index(feature.get("socket"), 0, Playground.Art.LAMP_SOCKETS.size() - 1): return false
			if data.features[int(feature.host)].get("kind") != "playground": return false
			var socket_key := "lamp:%d:%d" % [int(feature.host), int(feature.socket)]
			if occupied.has(socket_key): return false
			occupied[socket_key] = true
		if not _index(feature.get("track"), -1, lengths.size() - 1): return false
	for record in data.loose_wagons:
		if not record is Dictionary or not _index(record.get("track"), -1, lengths.size() - 1): return false
		if not _vector(record.get("position")) or not _number(record.get("rotation")) or not _number(record.get("offset")): return false
		if not record.get("color") is Array or record.color.size() != 4: return false
		for component in record.color:
			if not _number(component) or component < 0 or component > 1: return false
	for record in data.cargo:
		if not record is Dictionary or not _vector(record.get("position")):
			return false
		if not EntityState.validate_cargo(record, data.features):
			return false
		if record.has("walk_slot") and (not record.walk_slot is String or not _number(record.get("walk_feature")) or not _number(record.get("walk_station"))): return false
		if not record.get("color") is Array or record.color.size() != 4:
			return false
		for component in record.color:
			if not _number(component) or component < 0.0 or component > 1.0:
				return false
		match record.get("parent"):
			"playground":
				if record.character.is_empty() or not _index(record.get("feature"), 0, data.features.size() - 1) or data.features[int(record.feature)].kind != "playground": return false
				if record.get("slot") != "" and not Playground.Art.SLOTS.has(record.get("slot")): return false
				if not _number(record.get("progress")) or record.progress < 0 or record.progress > 1: return false
				if not record.slot.is_empty():
					var slot := "playground:%d:%s" % [int(record.feature), record.slot]
					if occupied.has(slot): return false
					occupied[slot] = true
			"house":
				if record.character.is_empty() or not _index(record.get("feature"), 0, data.features.size() - 1): return false
				if data.features[int(record.feature)].kind not in RailFeature.HouseArt.KINDS: return false
				var home := "house:%d" % int(record.feature)
				if occupied.has(home): return false
				occupied[home] = true
			"observatory":
				if record.character.is_empty() or not _index(record.get("feature"), 0, data.features.size() - 1) or data.features[int(record.feature)].kind != "observatory": return false
				var tower := "observatory:%d" % int(record.feature)
				occupied[tower] = int(occupied.get(tower, 0)) + 1
				if occupied[tower] > TowerGazing.INSIDE_MAX: return false
			"garden":
				if record.character.is_empty() or not _index(record.get("feature"), 0, data.features.size() - 1) or data.features[int(record.feature)].kind != "garden": return false
				if record.get("slot") != "" and not Garden.Art.SLOTS.has(record.get("slot")): return false
				if not _number(record.get("progress")) or record.progress < 0 or record.progress > 1: return false
				if not record.slot.is_empty():
					var garden_slot := "garden:%d:%s" % [int(record.feature), record.slot]
					if occupied.has(garden_slot): return false
					occupied[garden_slot] = true
			"bus":
				if not _index(record.get("car"), 0, data.cars.size() - 1) or not _index(record.get("seat"), 0, 1): return false
				# The historical "bus" parent covers every road vehicle slot.
				if record.character.is_empty() != (data.cars[int(record.car)].kind == RoadKind.TRUCK): return false
				var slot := "bus:%d:%d" % [int(record.car), int(record.seat)]
				if occupied.has(slot): return false
				occupied[slot] = true
			"pier":
				if record.character.is_empty() or not _index(record.get("feature"), 0, data.features.size() - 1) or data.features[int(record.feature)].kind != "pier": return false
			"boat":
				if record.character.is_empty() or not _index(record.get("boat"), 0, data.boats.size() - 1) or not _index(record.get("seat"), 0, 1): return false
				var seat := "boat:%d:%d" % [int(record.boat), int(record.seat)]
				if occupied.has(seat): return false
				occupied[seat] = true
			"bus_stop":
				if not _index(record.get("feature"), 0, data.features.size() - 1): return false
				if data.features[int(record.feature)].kind not in FeatureKinds.BUS_STOPS: return false
			"warehouse":
				if not record.character.is_empty(): return false
				if not _index(record.get("feature"), 0, data.features.size() - 1): return false
				if data.features[int(record.feature)].kind != "warehouse": return false
			"ground":
				pass
			"station":
				if not _index(record.get("station"), 0, data.stations.size() - 1):
					return false
			"wagon":
				if not _index(record.get("train"), 0, data.trains.size() - 1):
					return false
				if not _index(record.get("wagon"), 1, int(data.trains[int(record.train)].wagons)):
					return false
				var slot := Vector2i(int(record.train), int(record.wagon))
				if occupied.has(slot):
					return false
				occupied[slot] = true
			"loose":
				if not _index(record.get("wagon"), 0, data.loose_wagons.size() - 1): return false
				var slot := Vector2i(-1, int(record.wagon))
				if occupied.has(slot): return false
				occupied[slot] = true
			_:
				return false
	return true


## Whether the whole span fits along the walked route behind the saved head,
## following remembered route choices where present and switch settings
## otherwise. A route that loops back to a visited segment never dead-ends.
static func _tail_fits(data: Dictionary, record: Dictionary, lengths: Array) -> bool:
	var span: float = record.wagons * record.spacing
	var track := int(record.track)
	var offset: float = record.head
	var direction := -float(record.facing)
	var total := 0.0
	var visited := {}
	for iteration in 128:
		var key := "%d:%s:%d" % [track, str(direction), roundi(offset * 100.0)]
		if visited.has(key): return true
		visited[key] = true
		var best := INF
		var best_junction := -1
		var best_entry := -1
		var best_offset := 0.0
		for j in data.switches.size():
			var ports: Array = data.switches[j].ports
			# A junction with a disconnected port (track -1) is inactive in the
			# live graph and never crossed, mirroring RailNetwork._next.
			var disconnected := false
			for port in ports:
				if int(port.track) < 0:
					disconnected = true
					break
			if disconnected: continue
			for i in ports.size():
				var port: Dictionary = ports[i]
				if int(port.track) != track: continue
				if float(port.direction) != -direction: continue
				var dist: float = (float(port.offset) - offset) * direction
				if dist > 0.001 and dist < best:
					best = dist
					best_junction = j
					best_entry = i
					best_offset = float(port.offset)
		var boundary: float = lengths[track] if direction > 0 else 0.0
		if best_junction >= 0: boundary = best_offset
		total += absf(boundary - offset)
		if total + TAIL_FIT_TOLERANCE >= span: return true
		if best_junction < 0:
			if not data.tracks[track].closed: return false
			offset = 0.002 if direction > 0 else lengths[track] - 0.002
			total += 0.002
			continue
		var exit_port := -1
		for route in record.routes:
			if int(route[0]) == best_junction and int(route[1]) == best_entry:
				exit_port = int(route[2])
				break
		var ports: Array = data.switches[best_junction].ports
		if exit_port < 0:
			exit_port = 1 - best_entry if ports.size() == 2 else (int(data.switches[best_junction].selected) if best_entry == 0 else 0)
		var out_port: Dictionary = ports[exit_port]
		if int(out_port.track) < 0: return false
		track = int(out_port.track)
		direction = float(out_port.direction)
		var out_offset := clampf(float(out_port.offset), 0.0, lengths[track])
		offset = clampf(out_offset + direction * 0.002, 0.0, lengths[track])
		total += absf(offset - out_offset)
	return true


static func _car_points(source: Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	for point in source: result.append(_point(point))
	return result


static func _valid_lakes(lakes: Array) -> bool:
	if lakes.size() > Streams.MAX_LAKES: return false
	var total := 0
	var area := 0.0
	for lake in lakes:
		if not lake is Array or lake.size() < 3 or lake.size() > Streams.MAX_LAKE_POINTS: return false
		total += lake.size()
		if total > Streams.MAX_TOTAL_LAKE_POINTS: return false
		for point in lake:
			if not _vector(point): return false
		var polygon := _car_points(lake)
		var bounds := Streams.shore_bounds(polygon)
		area += bounds.get_area()
		if bounds.size.x > Streams.MAX_LAKE_SPAN or bounds.size.y > Streams.MAX_LAKE_SPAN or area > Streams.MAX_LAKE_BOUNDS_AREA: return false
		if not Streams.valid_shore(polygon): return false
	return true


static func _valid_cars(data: Dictionary) -> bool:
	if data.cars.size() > 32: return false
	var lengths: Array = []
	for path in data.roads: lengths.append(Streams.length(_car_points(path)))
	var stalls := {}
	for car in data.cars:
		if not car is Dictionary or not _index(car.get("road"), -1, data.roads.size() - 1): return false
		if car.get("kind") not in RoadKind.ALL: return false
		if not _index(car.get("direction"), -1, 1) or car.direction == 0: return false
		if not _number(car.get("offset")) or car.offset < 0: return false
		if car.road >= 0 and car.offset > lengths[int(car.road)] + 0.01: return false
		if not car.get("stopped") is bool or (car.road < 0 and not car.stopped): return false
		if not _index(car.get("choice"), 0, 2147483647) or not _vector(car.get("position")) or not _number(car.get("rotation")): return false
		if not car.get("color") is Array or car.color.size() != 4: return false
		for component in car.color:
			if not _number(component) or component < 0 or component > 1: return false
		if car.has("mud") and (not _number(car.mud) or car.mud < 0 or car.mud > 1): return false
		if not car.get("turn") is Dictionary: return false
		if car.has("parked"):
			var parked = car.parked
			if not parked is Dictionary or car.road >= 0 or car.kind != "car" or not car.turn.is_empty(): return false
			if not _index(parked.get("lot"), 0, data.features.size() - 1) or data.features[int(parked.lot)].get("kind") not in ["parking", "fuel"]: return false
			if not _index(parked.get("slot"), 0, ParkingLot.STALL_COUNT - 1): return false
			if parked.has("auto") and not parked.auto is bool: return false
			var stall := "%d:%d" % [int(parked.lot), int(parked.slot)]
			if stalls.has(stall): return false
			stalls[stall] = true
		if car.turn.is_empty(): continue
		var turn: Dictionary = car.turn
		if car.road < 0 or not _index(turn.get("road"), 0, data.roads.size() - 1): return false
		if not _index(turn.get("direction"), -1, 1) or turn.direction == 0: return false
		if not _number(turn.get("offset")) or turn.offset < 0 or turn.offset > lengths[int(turn.road)] + 0.01: return false
		var terminal: bool = turn.get("terminal", false) == true
		if turn.has("terminal") and not turn.terminal is bool: return false
		if not turn.get("points") is Array or turn.points.size() != (13 if terminal else 4): return false
		if terminal and (not _number(turn.get("stop_at")) or not turn.get("served") is bool): return false
		for point in turn.points:
			if not _vector(point): return false
		if not _number(turn.get("distance")) or turn.distance < 0 or turn.distance > (2048 if terminal else 256): return false
		var span := RoadCar.curve_from(_car_points(turn.points)).get_baked_length()
		if span < 0.01 or span > (2048 if terminal else 256) or turn.distance > span + 0.01: return false
		if terminal and (turn.stop_at <= 0 or turn.stop_at >= span or car.road != turn.road or car.direction != -turn.direction): return false
	return true


static func _valid_boats(boats: Array) -> bool:
	# Main.MAX_BOATS; the store does not preload the game scene.
	if boats.size() > 8: return false
	for record in boats:
		if not record is Dictionary: return false
		if not _vector(record.get("position")) or not _number(record.get("rotation")): return false
		if record.get("mode") not in ["wait", "sail"]: return false
		if not _index(record.get("seed"), 0, 2147483647): return false
		# A running sail also stores its speed, goal, remaining route and the
		# exact generator state, so it continues instead of drawing a new goal.
		if record.has("speed") and not _number(record.speed): return false
		if record.has("target") and record.target != null and not _vector(record.target): return false
		if record.has("path"):
			if not record.path is Array or record.path.size() > 64: return false
			for point in record.path:
				if not _vector(point): return false
		if record.has("waypoint") and not _index(record.waypoint, 0, 64): return false
		if record.has("rng") and not (record.rng is String and record.rng.is_valid_int()): return false
		if record.has("autonomous") and not record.autonomous is bool: return false
		if not _valid_stream_boat(record): return false
	return true


## A boat on a stream stores where it sails, the route it follows through the network,
## its goal and a turn in progress. Each part is checked, so a broken record never loads.
static func _valid_stream_boat(record: Dictionary) -> bool:
	var stream = record.get("stream")
	if stream != null:
		if not stream is Dictionary: return false
		if not _index(stream.get("path"), 0, 255) or not _number(stream.get("u")): return false
		if stream.get("dir") not in [1, -1, 1.0, -1.0]: return false
	if record.has("lateral") and not _number(record.lateral): return false
	if record.has("cooldown") and not _number(record.cooldown): return false
	return _valid_boat_route(record)


static func _valid_boat_route(record: Dictionary) -> bool:
	var route = record.get("route", [])
	if not route is Array or route.size() > 512: return false
	for leg in route:
		if not StreamNetwork.valid_leg_record(leg): return false
		if leg.t == "l":
			if not leg.get("pts") is Array or leg.pts.size() > 4096: return false
			for point in leg.pts:
				if not _vector(point): return false
	if record.has("leg") and not _index(record.leg, 0, route.size()): return false
	var goal = record.get("goal")
	if goal != null and not goal is Dictionary: return false
	if goal is Dictionary and goal.has("pos") and not _vector(goal.pos): return false
	var turn = record.get("turn")
	if turn != null and not turn is Dictionary: return false
	if turn is Dictionary and not _number(turn.get("target", 0.0)): return false
	return true


static func _valid_walkways(paths: Array) -> bool:
	if paths.size() > Walkways.MAX_PATHS: return false
	var total := 0
	for points in paths:
		if not points is Array or points.size() < 2 or points.size() > Walkways.MAX_POINTS: return false
		total += points.size()
		if total > Walkways.MAX_TOTAL_POINTS: return false
		for point in points:
			if not _vector(point): return false
	return true


static func _valid_road_signs(signs: Array) -> bool:
	if signs.size() > RoadSigns.MAX_SIGNS: return false
	for sign in signs:
		if not sign is Dictionary or not _vector(sign.get("at")) or not sign.get("stop") is bool: return false
		if not sign.get("main") is Array or sign.main.size() != 2 or not _vector(sign.main[0]) or not _vector(sign.main[1]): return false
	return true


static func _valid_traffic_lights(lights: Array) -> bool:
	if lights.size() > TrafficLights.MAX_TRAFFIC_LIGHTS: return false
	for record in lights:
		if not record is Dictionary or not _vector(record.get("at")): return false
	return true


static func _valid_train_signals(signals: Array) -> bool:
	if signals.size() > RailSignals.MAX_SIGNALS: return false
	for record in signals:
		if not record is Dictionary or not _vector(record.get("at")) or not _vector(record.get("heading")): return false
		if _point(record.heading).length() < 0.001: return false
	return true


static func _valid_roads(paths: Array) -> bool:
	if paths.size() > Roads.MAX_PATHS: return false
	var total := 0
	var length := 0.0
	for points in paths:
		if not points is Array or points.size() < 2 or points.size() > Roads.MAX_POINTS: return false
		total += points.size()
		if total > Roads.MAX_TOTAL_POINTS: return false
		var span := 0.0
		for i in points.size():
			if not _vector(points[i]): return false
			if i > 0: span += _point(points[i - 1]).distance_to(_point(points[i]))
		if span < 0.01: return false
		length += span
		if length > Roads.MAX_LENGTH: return false
	return true


static func _curve(record: Dictionary) -> Curve2D:
	var curve := Curve2D.new()
	curve.bake_interval = record.bake
	for point in record.points:
		curve.add_point(Vector2(point[0], point[1]), Vector2(point[2], point[3]), Vector2(point[4], point[5]))
	return curve


static func _number(value) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and absf(float(value)) <= 100000000.0


static func _index(value, low: int, high: int) -> bool:
	# Integer state (including random seeds) has its own explicit bounds;
	# the coordinate limit in _number must not truncate valid 31-bit seeds.
	return (value is int or value is float) and is_finite(float(value)) and value >= low and value <= high and value == floorf(value)


static func _vector(value) -> bool:
	return value is Array and value.size() == 2 and _number(value[0]) and _number(value[1])


static func _v(point: Vector2) -> Array:
	return [point.x, point.y]


static func _point(value: Array) -> Vector2:
	return Vector2(value[0], value[1])
