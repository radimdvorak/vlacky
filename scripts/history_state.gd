extends RefCounted
## In-memory undo snapshots keep object identity and original Curve2D resources.
const RailFeature := preload("res://scripts/rail_feature.gd")
const Station := preload("res://scripts/station.gd")
const Boat := preload("res://scripts/boat.gd")


static func capture(world) -> Dictionary:
	var paths: Array = []
	for track in world._tracks:
		paths.append({"node": track, "curve": track.curve, "closed": track.closed, "sources": track.sources.duplicate()})
	var trains: Array = []
	for train in world._trains:
		trains.append({"node": train, "track": train.track, "cars": train.cars.duplicate(),
			"head": train._head, "facing": train.facing, "direction": train._dir, "spacing": train._car_spacing,
			"processing": train.is_processing(), "choices": train._route_choices.duplicate(true)})
	var stations: Array = []
	for station in world._all_stations():
		stations.append({"node": station, "transform": station.transform, "track": station.attached_track, "offset": station.dock_offset,
			"automatic_departure": station.automatic_departure, "helpers": station.helpers, "flag": station.flag, "small": station.small})
	var cargo: Array = []
	for item in world._cargo:
		# A figure that only lies on a boat is no passenger: it is kept on the ground.
		var parent = item.get_parent()
		var position: Vector2 = item.saved_position()
		var seat: int = parent.seat_index_of(item) if parent is Boat else -1
		if parent is Boat and seat < 0:
			parent = world._cargo_layer
			position = world._cargo_layer.to_local(item.global_position)
		cargo.append({"node": item, "parent": parent, "position": position, "person_color": item.person_color,
			"character": item.character_kind, "play_slot": item.play_slot, "play_progress": item.play_progress, "produce": item.produce,
			"play_time": item.play_time, "home": world._features.find(item.home) if item.home != null else -1,
			"trip": world._all_stations().find(item.trip_to) if is_instance_valid(item.trip_to) and item.trip_to is Station else -1,
			"trip_stop": world._features.find(item.trip_to) if is_instance_valid(item.trip_to) and item.trip_to is RailFeature else -1,
			"journey": item.journey_wish,
			"walk": world._walks.goal_record(item), "arrived": item.arrived,
			"seat": seat})
	var loose: Array = []
	for wagon in world._loose_wagons:
		loose.append({"node": wagon, "track": wagon.loose_track, "offset": wagon.loose_offset, "transform": wagon.transform})
	var switches: Array = []
	for junction in world._switches:
		switches.append({"node": junction, "ports": junction.ports.duplicate(true), "selected": junction.selected})
	var features: Array = []
	for feature in world._features:
		features.append({"node": feature, "transform": feature.transform, "track": feature.attached_track, "offset": feature.dock_offset, "length": feature.half_length, "creates_water": feature.creates_water, "host": feature.host, "socket": feature.socket, "open": feature.get("door_open") if feature.kind == "depot" else null, "swing": Vector2(feature.swing_angle, feature.swing_speed) if feature.kind == "playground" else Vector2.ZERO, "carousel": Vector2(feature.carousel_angle, feature.carousel_speed) if feature.kind == "playground" else Vector2.ZERO, "variant": feature.variant if feature.kind in ["rocks", "snowman"] else null, "flag": feature.flag, "growth": feature.growth.duplicate() if feature.kind == "garden" else []})
	var cars: Array = []
	for car in world._cars:
		cars.append({"node": car, "motion": car.capture_motion(), "dwell": car.dwell_remaining,
			"waiting_stop": car.waiting_stop, "last_stop": car.last_stop, "since_stop": car.since_stop,
			"parked_lot": car.parked_lot, "parked_slot": car.parked_slot, "auto_parked": car.auto_parked})
	var boats: Array = []
	for boat in world._boats:
		boats.append({"node": boat, "state": boat.capture_state(), "processing": boat.is_processing()})
	return {"tracks": paths, "trains": trains, "stations": stations, "cargo": cargo, "loose": loose, "switches": switches, "features": features, "evening": world._evening, "season": world._season, "christmas": world._christmas, "weather": world._weather, "color": world._color_i, "landscape": world._landscape.cells.duplicate(), "streams": world._streams.paths.duplicate(), "lakes": world._streams.lakes.duplicate(), "pools": world._streams.pools.duplicate(), "generated_ground": world._landscape.generated, "roads": world._roads.paths.duplicate(), "forest_roads": world._roads.forest.duplicate(), "road_signs": world._roads.signs.duplicate(true), "walkways": world._walkways.paths.duplicate(), "cars": cars, "boats": boats}


static func apply(world, state: Dictionary) -> void:
	for car in world._cars: car.hide()
	world._cars.clear()
	for boat in world._boats:
		boat.hide()
		boat.set_process(false)
		boat.clear_seats()
	world._boats.clear()
	world._landscape.cells = state.get("landscape", {}).duplicate()
	world._landscape.generated = state.get("generated_ground", false)
	world._streams.paths = state.get("streams", []).duplicate()
	world._streams.lakes = state.get("lakes", []).duplicate()
	world._streams.pools = state.get("pools", []).duplicate()
	world._roads.paths = state.get("roads", []).duplicate()
	world._roads.signs = state.get("road_signs", []).duplicate(true)
	world._roads.set_forest(state.get("forest_roads", []))
	world._walkways.replace(state.get("walkways", []).duplicate())
	var previous_trains: Array = world._trains.duplicate()
	var old_curves: Dictionary = {}
	for track in world._tracks:
		old_curves[track] = track.curve
	for item in world._cargo:
		var parent = item.get_parent()
		if parent is Boat:
			parent.unseat(item)
		elif "load_item" in parent:
			parent.load_item = null
		item.hide()
	for track in world._tracks:
		track.hide()
	for train in world._trains:
		train.hide()
		for car in train.cars: car.hide()
		train.set_process(false)
	for wagon in world._loose_wagons: wagon.hide()
	for junction in world._switches: junction.hide()
	for feature in world._features: feature.hide()
	for station in world._all_stations():
		station.hide()
	world._tracks.clear()
	for record in state.tracks:
		record.node.use_curve(record.curve, record.closed)
		record.node.sources = record.sources.duplicate()
		record.node.show()
		world._tracks.append(record.node)
	world._switches.clear()
	for record in state.switches:
		record.node.ports = record.ports.duplicate(true)
		record.node.selected = record.selected
		record.node.show()
		world._switches.append(record.node)
	world._network.refresh()
	world._trains.clear()
	for record in state.trains:
		var train = record.node
		train.network = world._network
		train._route_choices = record.choices.duplicate(true)
		var same: bool = train in previous_trains and train.track == record.track and train.cars == record.cars and train.facing == record.facing and train._car_spacing == record.spacing
		var point: Vector2 = train.cars[0].position
		train.cars.assign(record.cars)
		for car in train.cars:
			if car.get_parent() != train:
				car.reparent(train, false)
			car.show()
		if not same:
			train.track = record.track
			train._length = record.track.length()
			train.restore_parked(record.head, record.facing, record.direction, record.spacing)
		elif old_curves.get(record.track) != record.track.curve:
			train.rebind_track(record.track, record.track.curve.get_closest_offset(point), false)
		train.show()
		train.set_process(record.processing)
		world._trains.append(train)
	world._station = null
	world._stations.clear()
	for record in state.stations:
		record.node.transform = record.transform
		record.node.attached_track = record.track
		record.node.dock_offset = record.offset
		record.node.automatic_departure = record.automatic_departure
		record.node.helpers = record.get("helpers", false)
		record.node.flag = record.get("flag", -1)
		record.node.small = record.small
		record.node.show()
		world._station = record.node
		world._stations.append(record.node)
	world._loose_wagons.clear()
	for record in state.loose:
		var wagon = record.node
		if wagon.get_parent() != world._cargo_layer: wagon.reparent(world._cargo_layer, false)
		wagon.transform = record.transform
		wagon.loose_track = record.track
		wagon.loose_offset = record.offset
		wagon.show()
		world._loose_wagons.append(wagon)
	world._features.clear()
	for record in state.features:
		record.node.transform = record.transform
		record.node.attached_track = record.track
		record.node.dock_offset = record.offset
		record.node.half_length = record.length
		record.node.creates_water = record.get("creates_water", true)
		record.node.host = record.get("host")
		record.node.socket = record.get("socket", -1)
		if record.node.kind in ["rocks", "snowman"]: record.node.variant = record.variant
		record.node.flag = record.get("flag", -1)
		if record.node.kind == "playground":
			record.node.swing_angle = record.swing.x
			record.node.swing_speed = record.swing.y
			record.node.swing_held = false
			record.node.carousel_angle = fposmod(record.carousel.x, TAU)
			record.node.carousel_speed = record.carousel.y
			record.node.carousel_held = false
		if record.node.kind == "garden":
			record.node.set_growth(record.get("growth", []))
		if record.get("open") != null:
			record.node.door_open = record.open
			record.node.barrier = 1.0 if record.open else 0.0
			record.node.refresh()
		record.node.show()
		world._features.append(record.node)
	world._evening = state.evening
	world._season = state.get("season", "summer")
	world._christmas = state.get("christmas", false)
	world._weather = state.get("weather", "clear")
	world._apply_environment()
	world._cargo.clear()
	for record in state.cargo:
		var item = record.node
		item.place(record.parent, record.position, false)
		item.person_color = record.person_color
		item.character_kind = record.character
		item.play_slot = record.get("play_slot", "")
		item.play_progress = record.get("play_progress", 0.0)
		item.produce = record.get("produce", "")
		item.arrived = record.get("arrived", false) == true
		item.journey_wish = record.get("journey", "")
		# After the place is known, so that the time it played survives.
		item.play_time = maxf(0.0, float(record.get("play_time", 0.0)))
		# A figure without a house or a goal in the restored state drops the link it has now: the old object may be gone.
		var home_index := int(record.get("home", -1))
		item.home = world._features[home_index] if home_index >= 0 and home_index < world._features.size() else null
		var trip := int(record.get("trip", -1))
		var trip_stop := int(record.get("trip_stop", -1))
		item.trip_to = null
		if trip >= 0 and trip < world._all_stations().size(): item.trip_to = world._all_stations()[trip]
		if trip_stop >= 0 and trip_stop < world._features.size(): item.trip_to = world._features[trip_stop]
		item.show()
		if item.inside(): item.hide()
		var seat: int = int(record.get("seat", -1))
		if record.parent is Boat and seat >= 0:
			record.parent.seat_item(item, seat)
		elif "load_item" in record.parent:
			record.parent.load_item = item
		world._walks.restore_goal(item, record.get("walk", {}))
		world._cargo.append(item)
	world._color_i = state.color
	# Reset alone records the view, so undo can return to the old railway.
	if state.has("view"):
		world._camera.position = state.view.position
		world._camera.zoom = state.view.zoom
		world._camera.force_update_scroll()
	world._roads.prepare_network()
	world._roads.queue_redraw()
	world._refresh_station_stops()
	# The walk graph must see the restored water before figures resume their walks.
	if world._walkways != null: world._walkways.refresh()
	for record in state.get("cars", []):
		record.node.restore_motion(record.motion)
		record.node.dwell_remaining = record.dwell
		record.node.waiting_stop = record.waiting_stop
		record.node.last_stop = record.last_stop
		record.node.since_stop = record.since_stop
		record.node.parked_lot = record.get("parked_lot")
		record.node.parked_slot = record.get("parked_slot", -1)
		record.node.auto_parked = record.get("auto_parked", false)
		record.node.refresh_visual()
		record.node.show()
		world._cars.append(record.node)
	for record in state.get("boats", []):
		record.node.restore_state(record.state)
		record.node.held = false
		record.node.modulate = Color.WHITE
		record.node.show()
		record.node.set_process(record.get("processing", true))
		world._boats.append(record.node)
	world._settle_boats()
	# Boats must be restored before a walk finds its pier again.
	world._walks.resume_all()
	world._traffic.adopt_network()
	world._parking.adopt()
	world.world_state.notify_edited()
	world.queue_redraw()
