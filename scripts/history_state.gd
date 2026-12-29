extends RefCounted
## In-memory undo snapshots keep object identity and original Curve2D resources.
const Boat := preload("res://scripts/boat.gd")
const EntityState := preload("res://scripts/entity_state.gd")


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
	var station_nodes: Array = world._all_stations()
	for station in station_nodes:
		var record := {"node": station, "transform": station.transform, "track": station.attached_track, "offset": station.dock_offset}
		record.merge(EntityState.capture_station(station))
		stations.append(record)
	var cargo: Array = []
	for item in world._cargo:
		# A figure that only lies on a boat is no passenger: it is kept on the ground.
		var parent = item.get_parent()
		var position: Vector2 = world._helpers.platform_position(item) if world._helpers != null else item.saved_position()
		var seat: int = parent.seat_index_of(item) if parent is Boat else -1
		if parent is Boat and seat < 0:
			parent = world._cargo_layer
			position = world._cargo_layer.to_local(item.global_position)
		var record := {"node": item, "parent": parent, "position": position, "person_color": item.person_color,
			"play_slot": item.play_slot, "play_progress": item.play_progress,
			"walk": world._walks.goal_record(item), "seat": seat}
		record.merge(EntityState.capture_cargo(item, world._features, station_nodes))
		cargo.append(record)
	var loose: Array = []
	for wagon in world._loose_wagons:
		loose.append({"node": wagon, "track": wagon.loose_track, "offset": wagon.loose_offset, "transform": wagon.transform})
	var switches: Array = []
	for junction in world._switches:
		switches.append({"node": junction, "ports": junction.ports.duplicate(true), "selected": junction.selected})
	var features: Array = []
	for feature in world._features:
		var record := {"node": feature, "transform": feature.transform, "track": feature.attached_track, "offset": feature.dock_offset, "length": feature.half_length, "host": feature.host, "socket": feature.socket}
		record.merge(EntityState.capture_feature(feature, true))
		features.append(record)
	var cars: Array = []
	for car in world._cars:
		cars.append({"node": car, "motion": car.capture_motion(), "dwell": car.dwell_remaining,
			"waiting_stop": car.waiting_stop, "last_stop": car.last_stop, "since_stop": car.since_stop,
			"parked_lot": car.parked_lot, "parked_slot": car.parked_slot, "auto_parked": car.auto_parked})
	var boats: Array = []
	for boat in world._boats:
		boats.append({"node": boat, "state": boat.capture_state(), "processing": boat.is_processing()})
	var state := {"tracks": paths, "trains": trains, "stations": stations, "cargo": cargo, "loose": loose, "switches": switches, "features": features, "color": world._color_i, "look_counter": world.look_counter, "landscape": world._landscape.cells.duplicate(), "streams": world._streams.paths.duplicate(), "lakes": world._streams.lakes.duplicate(), "pools": world._streams.pools.duplicate(), "generated_ground": world._landscape.generated, "roads": world._roads.paths.duplicate(), "forest_roads": world._roads.forest.duplicate(), "road_signs": world._roads.signs.duplicate(true), "traffic_lights": world._roads.traffic_lights.duplicate(true), "train_signals": world._train_signals.duplicate(true), "walkways": world._walkways.paths.duplicate(), "cars": cars, "boats": boats}
	state.merge(EntityState.capture_environment(world))
	# In-memory undo only (never written to the world file): the sky
	# time source + session date offset ride along so undoing a "Teď"
	# tap or a season/phase source switch restores the exact source.
	# The day-clock position rides along too: undoing a source switch
	# must restore the exact time of day (date AND instant), not only
	# the date — most visible while the sky clock is paused.
	if world.get("sky_state") != null:
		state["sky_time_mode"] = world.sky_state.time_mode
		state["sky_date_offset_days"] = world.sky_state.time.date_offset_days
		state["sky_day_progress"] = world._day_progress
		state["sky_manual_elapsed"] = world.sky_state.time.manual_elapsed_seconds
		state["sky_cycle_floor"] = world.sky_state.time.get_cycle_floor()
		state["sky_day_date_offset"] = world.sky_state.time.day_date_offset
	return state


## `restore_selected` false keeps the live route of every switch that
## already exists here (an automatic flip after the snapshot survives);
## only an explicit toggle frame or a full world restore asks for the
## recorded routes back.
static func apply(world, state: Dictionary, restore_sky := false, obstacle_geometry_changed := true, restore_selected := false) -> void:
	if world._helpers != null: world._helpers.reset_pending_visits()
	if world._crate_wishes != null: world._crate_wishes.reset()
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
	world._roads.traffic_lights = state.get("traffic_lights", []).duplicate(true)
	world._train_signals = state.get("train_signals", []).duplicate(true)
	world._roads.set_forest(state.get("forest_roads", []))
	# Assign only: a rebuild here would read the new roads against the old network
	# and bridges. The refresh below runs once everything is back.
	world._walkways.paths = state.get("walkways", []).duplicate()
	var previous_trains: Array = world._trains.duplicate()
	var previous_switches: Array = world._switches.duplicate()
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
		if restore_selected or not (record.node in previous_switches):
			record.node.selected = record.selected
		record.node.show()
		world._switches.append(record.node)
	world._network.refresh()
	world._trains.clear()
	for record in state.trains:
		var train = record.node
		train.network = world._network
		var same: bool = train in previous_trains and train.track == record.track and train.cars == record.cars and train.facing == record.facing and train._car_spacing == record.spacing
		# An unchanged running train keeps its live route memory: the
		# route it took since the snapshot (through switches flipped
		# after it) is the one it is actually on.
		if not same:
			train._route_choices = record.choices.duplicate(true)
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
		EntityState.apply_station(record.node, record)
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
		record.node.host = record.get("host")
		record.node.socket = record.get("socket", -1)
		EntityState.apply_feature(record.node, record, true)
		record.node.show()
		world._features.append(record.node)
	EntityState.apply_environment(world, state)
	# History-only sky source (never in world files): restored ONLY
	# here and ONLY on request (the environment undo/redo path), so
	# WorldStore load/import can never override the device sky
	# preference or session offset through apply_environment, and
	# track draw/erase redo keeps the live sky source untouched.
	if restore_sky and state.has("sky_time_mode") and world.get("sky_state") != null:
		var sky_mode := str(state["sky_time_mode"])
		if sky_mode in ["game", "real", "custom", "real_date_game_time"]:
			world.sky_state.time_mode = sky_mode
	if restore_sky and state.has("sky_date_offset_days") and world.get("sky_state") != null:
		world.sky_state.time.date_offset_days = int(state["sky_date_offset_days"])
	world._cargo.clear()
	var station_nodes: Array = world._all_stations()
	for i in state.cargo.size():
		var record: Dictionary = state.cargo[i]
		var item = record.node
		item.place(record.parent, record.position, false)
		item.person_color = record.person_color
		item.play_slot = record.get("play_slot", "")
		item.play_progress = record.get("play_progress", 0.0)
		# After the place is known, so that the time it played survives.
		EntityState.apply_cargo(item, record, world._features, station_nodes, i)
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
	world.look_counter = maxi(0, int(state.get("look_counter", 0)))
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
	if obstacle_geometry_changed: world.invalidate_free_drive_obstacles()
	world.world_state.notify_edited()
	world.queue_redraw()
