extends RefCounted
## Realises a plan in the live, freshly emptied world with the game's own placement rules: the same functions that
## judge what a child builds. What they refuse is left out; `failed` then names the refused required parts.
const Track := preload("res://scripts/track.gd")
const Train := preload("res://scripts/train.gd")
const Station := preload("res://scripts/station.gd")
const Cargo := preload("res://scripts/cargo.gd")
const RoadCar := preload("res://scripts/road_car.gd")
const RoadKind := preload("res://scripts/road_kind.gd")
const Boat := preload("res://scripts/boat.gd")
const Lamp := preload("res://scripts/lamp.gd")
const Streams := preload("res://scripts/streams.gd")
const Walkways := preload("res://scripts/walkways.gd")
const BuildingAids := preload("res://scripts/building_aids.gd")
const RoadSidewalks := preload("res://scripts/road_sidewalks.gd")
const WalkwayCrossings := preload("res://scripts/walkway_crossings.gd")
const PersonLookAssign := preload("res://scripts/person_look_assign.gd")
const FeatureKinds := preload("res://scripts/feature_kinds.gd")
const NODES := {"pier": preload("res://scripts/pier.gd"), "garden": preload("res://scripts/garden.gd"), "playground": preload("res://scripts/playground.gd"),
	"warehouse": preload("res://scripts/warehouse.gd"), "bus_terminal": preload("res://scripts/bus_terminal.gd"), "bus_stop": preload("res://scripts/bus_stop.gd"),
	"fuel": preload("res://scripts/fuel_station.gd"), "parking": preload("res://scripts/parking_lot.gd"), "depot": preload("res://scripts/depot.gd"),
	"lamp": Lamp, "observatory": preload("res://scripts/observatory.gd"), "cottage": preload("res://scripts/rail_feature.gd"), "townhouse": preload("res://scripts/rail_feature.gd"), "farm": preload("res://scripts/rail_feature.gd")}
var world
var plan
var failed: Array[String] = []
var refused: Array[String] = []
var discarded: Array[String] = []  # why earlier variants were given up


func _init(world_node, wanted) -> void:
	world = world_node
	plan = wanted


## The water and the painted ground of the plan already lie in the world.
func build() -> void:
	_rails()
	_roads()
	for record in plan.stations: _station(record)
	for record in plan.roadside: _feature(record)
	# Every seed starts the list of looks elsewhere.
	world.look_counter = plan.rng.randi_range(0, 999)
	_sidewalks()
	for path in plan.walkways: _walkway(path)
	world._walkways.refresh()
	for record in plan.stops: _feature(record)
	for record in plan.piers: _feature(record)
	for point in plan.pools: _pool(point)
	var entrances: Array = []
	for record in plan.plots: _plot(record, entrances)
	# Entrances join the finished footpaths and do not matter to a crossing, so both are laid at once.
	_crossings(entrances)
	for point in plan.lamps: _lamp(point)
	_junctions()
	world._traffic.adopt_network()
	for point in plan.trains: _train(point)
	for record in plan.vehicles: _vehicle(record)
	for point in plan.boats: _boat(point)
	for record in plan.people: _person(record)
	world._refresh_station_stops()
	world._traffic.adopt_network()
	world._settle_boats()
	for cell in plan.groves:
		if world._landscape._decorations(cell, "forest").is_empty(): world._landscape.cells.erase(cell)
	world._assign_flags()
	world._refresh_wishes()
	_set_off()


func _refuse(what: String, point: Vector2, required: bool) -> void:
	refused.append("%s %s" % [what, point.round()])
	if required: failed.append(refused[-1])


func _rails() -> void:
	for i in plan.rails.size(): _track(plan.rails[i], i in plan.closed)
	for spur in plan.spurs:
		var main: Track = world._tracks[spur.rail]
		var branch := _track(spur.curve, false)
		var offset: float = main.curve.get_closest_offset(branch.curve.sample_baked(0.0))
		world._create_junction({"track": main, "offset": offset, "position": main.curve.sample_baked(offset)}, branch, 0.0, 1.0)
	world._network.refresh()


func _track(curve: Curve2D, loop: bool) -> Track:
	var track := Track.new()
	world._track_layer.add_child(track)
	track.use_curve(curve, loop)
	world._tracks.append(track)
	return track


## Streets first, so that a forest track joins them. The whole network is built once.
func _roads() -> void:
	world._roads.paths = plan.streets + plan.tracks
	world._roads.set_forest(plan.tracks)
	world._roads.refresh()
	world._traffic.adopt_network()


## Footpaths on both sides of every street. The streets already lie there, so they are planned as ridden stretches.
func _sidewalks() -> void:
	var pieces: Array = []
	var network = world._roads.network
	for road in world._roads.paths.size():
		var path: PackedVector2Array = world._roads.paths[road]
		if world._roads.rough_at(network.curves[road].sample_baked(network.road_lengths[road] * 0.5)): continue
		pieces.append({"points": path, "road": road, "start_offset": 0.0, "end_offset": network.road_lengths[road], "reverse": false,
			"junction_start": _busy_node(path[0]), "junction_end": _busy_node(path[-1])})
	world._walkways.paths.append_array(RoadSidewalks.plan(world, pieces, 2))


func _busy_node(point: Vector2) -> bool:
	return world._roads.network.nodes.any(func(node): return node.ports.size() > 2 and node.position.distance_to(point) < 1.0)


func _walkway(path: PackedVector2Array) -> void:
	var walks = world._walkways
	if walks.can_add(path) and not walks.crosses_lake(path) and not world._deck_crosses_pond(path, "walk"): walks.paths.append(path)
	else: _refuse("walkway", path[0], true)


func _station(record: Dictionary) -> void:
	var station := Station.new()
	station.small = record.small
	world.add_child(station)
	var nearest := {}
	var best: float = world.STATION_SNAP_RADIUS
	for track in world._tracks:
		var offset: float = track.curve.get_closest_offset(record.at)
		var gap: float = track.curve.sample_baked(offset).distance_to(record.at)
		if gap < best:
			best = gap
			nearest = {"track": track, "offset": offset}
	var valid := not nearest.is_empty()
	if valid:
		var pose: Transform2D = nearest.track.curve.sample_baked_with_rotation(nearest.offset)
		station.snap_to(nearest.track, nearest.offset, (record.at - pose.origin).dot(pose.y) > 12.0)
		var reach: float = station.platform_rect().size.x * 0.5
		valid = not world._streams.footprint_wet(station, station.bounds_rect()) and not world._roads.footprint_blocked(station, station.bounds_rect()) \
			and not world.in_stream_ramp(nearest.track, nearest.offset - reach, nearest.offset + reach)
	if not valid:
		station.free()
		_refuse("station", record.at, true)
		return
	station.automatic_departure = true
	station.helpers = true
	world._station = station
	world._stations.append(station)
	for spot in station.cargo_spots().slice(0, 2): _item("", station, spot)
	for spot in station.passenger_spots(): _item("person", station, spot)


func _item(kind: String, parent: Node2D, local: Vector2) -> Cargo:
	var item := Cargo.new()
	item.character_kind = kind
	if not kind.is_empty():
		item.person_color = world.TRAIN_COLORS[world._cargo.size() % world.TRAIN_COLORS.size()]
		PersonLookAssign.assign_new(world, item)
	parent.add_child(item)
	item.place(parent, local, false)
	world._cargo.append(item)
	return item


func _node(kind: String) -> Node2D:
	var node: Node2D = NODES[kind].new()
	node.kind = kind
	node.world = world
	world.add_child(node)
	return node


## Buildings that find their own place beside a road, a rail end or a shore.
func _feature(record: Dictionary) -> void:
	var node := _node(record.kind)
	for spot in record.spots:
		if not node.place_near(spot): continue
		world._features.append(node)
		node.rebind(world._tracks)
		if record.kind in FeatureKinds.BUS_STOPS:
			for seat in node.SEATS: _item("person", node, seat).z_index = 1
		elif record.kind == "warehouse":
			for i in 2: _item("", node, node.SLOTS[i])
		return
	node.free()
	_refuse(record.kind, record.spots[0], record.required)


## Houses, the observatory, gardens and playgrounds face the footpath the magnet finds and get their entrance path.
func _plot(record: Dictionary, entrances: Array) -> void:
	var node := _node(record.kind)
	for spot in record.spots:
		var found: Dictionary
		if node.is_house() or record.kind == "observatory": found = BuildingAids.solve_house_magnet(world, node, spot, false, world.grid_step, 0.0, {})
		else: found = BuildingAids.solve_plot_magnet(world, node, spot, false, world.grid_step, 0.0, {})
		if not found.valid or not found.snapped: continue
		# The tower also stands by the stricter rule of a free placement, so that it stays valid with the Magnet off.
		if record.kind == "observatory" and not node.can_place(): continue
		var path := BuildingAids.entrance_walkway_path(world, node, found.marker)
		if path.is_empty(): continue
		entrances.append(path)
		world._features.append(node)
		return
	node.free()
	_refuse(record.kind, record.spots[0], record.required)


func _pool(point: Vector2) -> void:
	var found: Dictionary = world._pond_placement(point)
	if not found.valid:
		_refuse("pool", point, false)
		return
	world._streams.pools = world._streams.pools + [found.position]


## Crossings are planned against the same footpaths and laid together, each at its own spot.
func _crossings(entrances: Array) -> void:
	var laid: Array[Vector2] = []
	var heights := WalkwayCrossings.road_heights(world)
	for point in plan.crossings:
		var found := WalkwayCrossings.plan_auto_crossing(world, point, WalkwayCrossings.AUTO_TAP_REACH, heights)
		if found.is_empty() or laid.any(func(other): return other.distance_to(found.crossing.point) < WalkwayCrossings.AUTO_GAP):
			_refuse("crossing", point, false)
			continue
		laid.append(found.crossing.point)
		entrances.append(found.path)
	world._walkways.paths.append_array(entrances)
	world._walkways.refresh()


func _lamp(point: Vector2) -> void:
	var lamp := _node("lamp")
	if lamp.place_near(point):
		world._features.append(lamp)
		return
	lamp.free()
	_refuse("lamp", point, false)


func _junctions() -> void:
	var roads = world._roads
	for point in plan.lights:
		var node: int = roads.TrafficLights.junction_at(roads.network, point, 40.0)
		if not roads.apply_traffic_light(node).changed: _refuse("light", point, true)
	for point in plan.signs:
		var node: int = roads.Signs.junction_at(roads.network, point, 40.0)
		if not roads.apply_sign(node, "main"): _refuse("sign", point, false)


func _train(point: Vector2) -> void:
	var found: Dictionary = world._train_placement(point, true)
	if not found.valid:
		_refuse("train", point, true)
		return
	var train: Train = found.train
	world._train_layer.add_child(train)
	world._color_i += 1
	train.puff.connect(world._smoke.add_puff)
	train.departed.connect(world._on_train_departed)
	world._trains.append(train)


func _vehicle(record: Dictionary) -> void:
	var car := RoadCar.new()
	car.kind = record.kind
	car.world = world
	car.position = record.at
	var found: Dictionary = world._traffic.place(record.at, 60.0, car if record.kind in RoadKind.LONG else null)
	if found.is_empty():
		car.free()
		_refuse(record.kind, record.at, record.kind != "car")
		return
	car.color = world.TRAIN_COLORS[(world._cars.size() + plan.rng.randi_range(0, 1)) % world.TRAIN_COLORS.size()]
	car.road = found.road
	car.offset = found.offset
	car.direction = found.direction
	car.choice = plan.rng.randi_range(0, 2147483646)
	world.add_child(car)
	world._cars.append(car)
	world._traffic.adopt_network()


func _boat(point: Vector2) -> void:
	var found: Dictionary = world._boat_placement(point)
	if not found.valid:
		_refuse("boat", point, true)
		return
	var boat := Boat.new()
	boat.world = world
	boat.position = found.position
	boat.rotation = found.rotation
	world.add_child(boat)
	world._boats.append(boat)


func _person(record: Dictionary) -> void:
	var item := _item(record.kind, world._cargo_layer, record.at)
	item.z_index = 1


## A finished world lives at once: trains and vehicles leave without a tap.
func _set_off() -> void:
	for train in world._trains: train.set_stopped(false)
	for car in world._cars: car.stopped = false
	for boat in world._boats:
		if not boat.sailing(): boat.toggle_mode()
