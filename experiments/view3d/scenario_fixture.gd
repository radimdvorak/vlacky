extends RefCounted
## Deterministic live worlds for the VI-B1/B2 scenarios (S1-S5).
##
## Each scenario starts from the shared `regular`/`stress` snapshot the benchmark
## already builds and adds only objects the game itself places with the same tools:
## no saved world, no reduced quality and no changed simulation speed.
##   S1  one active playground
##   S2  six active playgrounds
##   S3  four sailing boats in the fixture streams
##   S4  a live world: playground, watered gardens, four sailing boats, lamps at
##       evening, a train with a running departure countdown and a train crossing
##       a level crossing
##   S5  a Christmas village: every house inhabited (chimneys smoke in Christmas
##       mode) with the moving locomotives of the stress fixture (year-round steam)
const Main := preload("res://scripts/main.gd")
const Boat := preload("res://scripts/boat.gd")
const Train := preload("res://scripts/train.gd")
const PlaygroundFixture := preload("res://experiments/view3d/playground_fixture.gd")
const GardenFixture := preload("res://experiments/view3d/garden_fixture.gd")

## The two streams of the larger fixture run at these x; two boats sit in each.
const BOAT_SITES := [Vector2(1130, 600), Vector2(1130, 1000), Vector2(2378, 600), Vector2(2378, 1000)]
## Lamps line the two vertical roads and the southern road, away from the houses,
## stations, crossings and tracks.
const LAMP_SITES := [Vector2(650, 800), Vector2(650, 1000), Vector2(1898, 800), Vector2(1898, 1000), Vector2(1100, 345), Vector2(2300, 345)]
## Where the S4 garden stands: one plot slot below the playground site.
const GARDEN_SITES := [Vector2(2950, 850), Vector2(3450, 850)]


static func populate(world, scenario: String) -> Dictionary:
	var history: bool = world.record_object_history
	world.record_object_history = false
	var stats := {"scenario": scenario}
	match scenario:
		"S1":
			stats.merge(_playgrounds(world, 1))
		"S2":
			stats.merge(_playgrounds(world, 6))
		"S3":
			stats.merge(_boats(world))
		"S4":
			stats.merge(_playgrounds(world, 1))
			stats.merge(_gardens(world))
			stats.merge(_boats(world))
			stats.merge(_lamps(world))
			stats.merge(_waiting_train(world))
			stats.merge(_crossing_train(world))
		"S5":
			stats.merge(_inhabited_houses(world))
			stats.merge(_moving_trains(world))
		_:
			push_error("Unknown benchmark scenario: " + scenario)
	world.record_object_history = history
	world._landscape.invalidate_clearance()
	world._landscape.queue_redraw()
	world.world_state.notify_edited()
	world._select_tool(Main.Toolbar.Action.HAND)
	return stats


## Every house of the stress snapshot gets one resident, so its chimney smokes in
## the Christmas mode. The figures live indoors (no extra simulation work).
static func _inhabited_houses(world) -> Dictionary:
	var houses: Array = world._features.filter(func(feature): return is_instance_valid(feature) and feature.is_house())
	var added := 0
	for house in houses:
		if house.resident() != null: continue
		var person := Main.Cargo.new()
		person.character_kind = "person"
		house.add_child(person)
		person.position = house.door_local()
		person.play_slot = Main.Cargo.HOME
		person.home = house
		person.hide()
		world._cargo.append(person)
		if house.resident() != null: added += 1
	var inhabited: int = houses.filter(func(house): return house.resident() != null).size()
	if houses.size() < 6 or inhabited != houses.size():
		push_error("Scenario S5 needs every one of at least six houses inhabited (%d/%d, added %d)" % [inhabited, houses.size(), added])
	return {"houses": houses.size(), "inhabited_houses": inhabited, "residents_added": added}


## The stress snapshot already has running trains; S5 only verifies that at least
## three of them exist and are not stopped, so their steam is really measured.
static func _moving_trains(world) -> Dictionary:
	for train in world._trains:
		if is_instance_valid(train) and train.garage == null:
			train.set_stopped(false)
	var moving: int = world._trains.filter(func(train): return is_instance_valid(train) and not train.cars.is_empty() and not train.stopped and train.garage == null).size()
	if moving < 3:
		push_error("Scenario S5 needs at least three moving locomotives (%d)" % moving)
	return {"trains": world._trains.size(), "trains_moving": moving}


static func _playgrounds(world, count: int) -> Dictionary:
	PlaygroundFixture.populate_at(world, PlaygroundFixture.SITES.slice(0, count))
	var parks: Array = world._features.filter(func(feature): return feature.kind == "playground")
	assert(parks.size() == count, "Scenario requires %d playgrounds" % count)
	# A tap on the carousel sets it turning, so the roundabout is live as well.
	for park in parks:
		park.carousel_speed = 1.6
		park.refresh()
	return {"playgrounds": parks.size()}


static func _gardens(world) -> Dictionary:
	GardenFixture.populate_at(world, GARDEN_SITES, true)
	var gardens: Array = world._features.filter(func(feature): return feature.kind == "garden")
	assert(gardens.size() == GARDEN_SITES.size(), "Scenario requires two gardens")
	var waterers := 0
	for garden in gardens:
		waterers += garden.get_children().filter(func(item): return "play_slot" in item and not item.play_slot.is_empty()).size()
	assert(waterers == gardens.size() * 2, "Every scenario bed must have a watering child")
	return {"gardens": gardens.size(), "garden_waterers": waterers}


static func _boats(world) -> Dictionary:
	for point in BOAT_SITES:
		var plan: Dictionary = world._boat_placement(point)
		if not plan.valid:
			push_error("Scenario boat cannot be placed at %s: %s" % [point, plan.get("reason", "")])
			continue
		var boat := Boat.new()
		boat.world = world
		boat.position = plan.position
		boat.rotation = plan.rotation
		world.add_child(boat)
		world._boats.append(boat)
		boat._process(0.0)
		if not boat.toggle_mode():
			push_error("Scenario boat at %s cannot sail" % plan.position)
	world._settle_boats()
	assert(world._boats.size() == BOAT_SITES.size(), "Scenario requires four boats")
	return {"boats": world._boats.size()}


static func _lamps(world) -> Dictionary:
	var before := _lamps_of(world).size()
	for point in LAMP_SITES:
		world._select_tool(Main.Toolbar.Action.LAMP)
		world._begin_feature(point)
		world._finish_feature()
	var after := _lamps_of(world).size()
	if after - before != LAMP_SITES.size():
		push_error("Scenario lamps: expected %d, placed %d" % [LAMP_SITES.size(), after - before])
	return {"lamps": after}


static func _lamps_of(world) -> Array:
	return world._features.filter(func(feature): return feature.kind == "lamp")


## Parks a train at its station with the full automatic departure countdown, so
## Train._wait_indicator draws a real, running clock instead of a still symbol.
static func _waiting_train(world) -> Dictionary:
	for train in world._trains:
		for station in world._stations:
			var offset: float = station.stop_offset_for(train)
			if offset < 0.0: continue
			train.park_at(offset)
			train._waiting_station = station
			train._departure_remaining = Train.STATION_WAIT_SECONDS
			if not train.cars.is_empty():
				train.cars[0].timed_wait = true
				train.cars[0].queue_redraw()
			train._wait_indicator.queue_redraw()
			return {"waiting_train": world._trains.find(train), "wait_seconds": Train.STATION_WAIT_SECONDS}
	push_error("Scenario S4 found no train and station to park for the countdown")
	return {"waiting_train": -1}


## Puts a moving train just before a level crossing, so its barrier really closes
## and opens inside the measured window (the other trains keep driving as well).
static func _crossing_train(world) -> Dictionary:
	var crossings: Array = world.world_state.features + world.world_state.road_crossings
	for feature in crossings:
		if feature == null or feature.kind != "crossing" or feature.attached_track == null: continue
		for train in world._trains:
			if train.track != feature.attached_track or train.garage != null: continue
			if is_instance_valid(train._waiting_station): continue
			var length: float = train.track.length()
			var offset: float = feature.dock_offset - 70.0
			if train.track.closed: offset = fposmod(offset, length)
			train.park_at(offset)
			train.set_stopped(false)
			return {"crossing_train": world._trains.find(train), "crossing_offset": snappedf(offset, 0.1)}
	push_error("Scenario S4 found no train and level crossing to close the barrier")
	return {"crossing_train": -1}
