extends SceneTree
## Exploratory stories of the little people and animals: they wait on a platform, ride a
## train or a bus, walk along footpaths, play, take a crate of harvest and go home.
## The run drives the world by fixed steps and watches every figure, so that a story
## which never moves on is reported instead of quietly standing still.
const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const BuildingAids := preload("res://scripts/building_aids.gd")
const Crossings := preload("res://scripts/walkway_crossings.gd")
const ViewMode := preload("res://scripts/view3d/view_mode.gd")
const Action := Main.Toolbar.Action
const STEP := 1.0 / 60.0
## A figure that walks longer than this without arriving is stuck.
const WALK_LIMIT := 25.0
## A vehicle that keeps a visit and its passengers waiting longer than this is stuck.
const VISIT_LIMIT := 30.0
## A passenger that could not get off at its goal for this long never gets there.
const ARRIVAL_LIMIT := 20.0
## A crate of harvest that lies on a platform this long with somebody near is not taken.
const CRATE_LIMIT := 45.0
## Two figures on one place for this long stand in each other's way.
const OVERLAP_LIMIT := 8.0

var _world: Main
var _checks := 0
var _failures := 0
var _seen := {}
var _tracked := {}
var _scenario := ""
var _output := ""
var _clock := 0.0
var _crates := {}
var _overlap := 0.0
## Simulated seconds of all the stepped time; a story reports how much it took.
var _spent := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	AudioServer.set_bus_mute(0, true)
	_output = OS.get_temp_dir().path_join("vlacky-stories-%s-%s" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(_output)
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--scenario="): only = arg.trim_prefix("--scenario=")
		elif arg.begins_with("--output="): _output = arg.trim_prefix("--output=")
	if only == "" or only == "train_trip": await _train_trip()
	if only == "" or only == "footpath_play": await _footpath_play()
	if only == "" or only == "harvest_crate": await _harvest_crate()
	if only == "" or only == "bus_trip": await _bus_trip()
	if only == "" or only == "helper_visit": await _helper_visit()
	if only == "" or only == "busy_platform": await _busy_platform()
	if only == "" or only == "full_platform": await _full_platform()
	if only == "" or only == "garden_water": await _garden_water()
	if only == "" or only == "full_chain": await _full_chain()
	if only == "" or only == "crate_undo": await _crate_undo()
	if only == "" or only == "new_home": await _new_home()
	if only == "" or only == "auto_train": await _auto_train()
	if only == "" or only == "crate_busy_child": await _crate_busy_child()
	if only == "" or only == "undo_midwalk": await _undo_midwalk()
	if only == "" or only == "save_midwalk": await _save_midwalk()
	if only == "" or only == "carried_midwalk": await _carried_midwalk()
	if only == "" or only == "erased_goal": await _erased_goal()
	if only == "" or only == "crowd": await _crowd()
	if only == "" or only == "winter_pause": await _winter_pause()
	if only == "" or only == "winter_snowman": await _winter_snowman_story()
	if only == "" or only == "tap_midwalk": await _tap_midwalk()
	if only == "" or only == "boat_trip": await _boat_trip()
	if only == "" or only == "aids_house_to_stop": await _aids_house_to_stop()
	if only == "" or only == "aids_stream_footbridge": await _aids_stream_footbridge()
	if only == "" or only == "aids_child_playground_return": await _aids_child_playground_return()
	if only == "" or only == "aids_midwalk_infra_move": await _aids_midwalk_infra_move()
	if only == "" or only == "aids_undo_save_story": await _aids_undo_save_story()
	if only == "" or only == "aids_existing_road_sidewalk": await _aids_existing_road_sidewalk()
	if only == "" or only == "aids_diagonal_street": await _aids_diagonal_street()
	if only == "" or only == "aids_tap_crossing": await _aids_tap_crossing()
	if only == "" or only == "soak": await _soak()
	if is_instance_valid(_world):
		for player in _world.find_children("*", "AudioStreamPlayer", true, false):
			player.stop()
			player.stream = null
		await create_timer(0.5).timeout
		_world.queue_free()
		await process_frame
	_report["checks"] = _checks
	_report["failures"] = _failures
	_write("report.json", _report)
	print("Story simulation: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


var _report := {"schema": 1, "status": "running", "scenarios": [], "findings": []}


# --- Scenarios --------------------------------------------------------------

## Two platforms, one train: the figures wait, ride, get off and want to play.
func _train_trip() -> void:
	await _fresh()
	_scenario = "train_trip"
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	_tool(Action.STATION)
	_stroke([Vector2(400, 320)])
	_tool(Action.STATION)
	_stroke([Vector2(850, 320)])
	var first = _world._stations[0]
	var second = _world._stations[1]
	_tool(Action.TRAIN)
	_stroke([Vector2(300, 430)])
	var train = _world._trains[0]
	_check(train._stations.size() == 2, "The train serves both stations")
	var people: Array = first.get_children().filter(func(child): return "character_kind" in child and not child.character_kind.is_empty())
	_check(not people.is_empty(), "The first platform has somebody waiting")
	var traveller = people[0]
	_check(traveller.trip_to == second, "The waiting figure wants the other platform")
	train.honk()
	await _simulate(240.0)
	var boarded: bool = traveller.get_parent() in train.cars or traveller.get_parent() == second
	_check(boarded or traveller.arrived, "The figure rides to the other platform")
	_check(not traveller.is_moving() or traveller.get_parent() in train.cars, "Nobody walks on the platform while the train is there")


## A house, a playground and a footpath: the figure walks there, plays and goes home.
func _footpath_play() -> void:
	await _fresh()
	_scenario = "footpath_play"
	_tool(Action.COTTAGE)
	_stroke([Vector2(320, 300)])
	_tool(Action.PLAYGROUND)
	_stroke([Vector2(900, 300)])
	var house = _world._features.filter(func(feature): return feature.is_house())[0]
	var park = _world._features.filter(func(feature): return feature.kind == "playground")[0]
	var person := Main.Cargo.new()
	person.character_kind = "person"
	_world._cargo_layer.add_child(person)
	var door: Vector2 = house.door_global()
	person.place(_world._cargo_layer, _world._cargo_layer.to_local(door + Vector2(0, 30)), false)
	_world._cargo.append(person)
	_world._refresh_wishes()
	_check(person.wish == "playground", "The figure at the door wishes for the playground")
	var gate: Vector2 = park.to_global(Vector2(0, 115.0))
	_world._walkways.paths.append(PackedVector2Array([door + Vector2(0, 30), Vector2(600, 320), gate + Vector2(-260, 140), gate]))
	_world._walkways.refresh()
	await _simulate(22.0)
	_check(person.get_parent() == park and not person.play_slot.is_empty(), "The figure walks to the playground and starts playing")
	# Past thirty seconds of play the figure wishes home, walks off and its
	# play time starts over, and when that happens within the fixed wait
	# shifts with the wish-refresh phase. Sample in short steps and remember
	# that the play time passed thirty seconds while it was still playing.
	var played_long := false
	for wait in 60:
		await _simulate(1.0)
		played_long = played_long or person.play_time > 30.0
		if played_long and person.wish == "house": break
	_check(played_long, "The figure plays for a while")
	_check(person.wish == "house", "After playing the figure wishes to go home")
	# A footpath back home from where the figure plays: it walks to its own door.
	var home: Dictionary = _world.play_spots(person).filter(func(entry): return entry.slot == "door" and entry.get("own", false))[0]
	_world._walkways.paths.append(PackedVector2Array([person.global_position, gate, gate + Vector2(-260, 140), Vector2(600, 320), door + Vector2(0, 30), door]))
	_world._walkways.refresh()
	await _simulate(60.0)
	_dump("footpath play")
	_check(person.inside() and person.get_parent() == house, "The figure walks home and goes inside")


## A crate of harvest lies on the platform: somebody comes for it.
func _harvest_crate() -> void:
	await _fresh()
	_scenario = "harvest_crate"
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	_tool(Action.STATION)
	_stroke([Vector2(600, 320)])
	var station = _world._station
	var crate := Main.Cargo.new()
	crate.produce = "apple"
	station.add_child(crate)
	crate.place(station, Vector2(-100, -52), false)
	_world._cargo.append(crate)
	var people: Array = station.get_children().filter(func(child): return "character_kind" in child and not child.character_kind.is_empty())
	_check(not people.is_empty(), "There is somebody on the platform")
	await _simulate(30.0)
	_check(not crate.visible and crate not in _world._cargo, "A person on the platform takes the crate of apples")
	_check(people[0].get_parent() == station, "The one who took it stays on the platform")


## A road with two stops and a bus: the people ride and get off at the other stop.
func _bus_trip() -> void:
	await _fresh()
	_scenario = "bus_trip"
	_tool(Action.ROAD)
	_stroke([Vector2(200, 350), Vector2(1100, 350)])
	_control_tap(Action.ROADS, true)
	await process_frame
	_control_tap(Action.BUS_STOP, true)
	_stroke([Vector2(450, 410)])
	_control_tap(Action.ROADS, true)
	await process_frame
	_control_tap(Action.BUS_STOP, true)
	_stroke([Vector2(850, 410)])
	var stops: Array = _world._features.filter(func(feature): return feature.kind == "bus_stop")
	if stops.size() != 2:
		_check(false, "Two bus stops stand by the road")
		return
	_tool(Action.BUS)
	_mouse(true, _screen(Vector2(300, 363)))
	_mouse(false, _screen(Vector2(300, 363)))
	var bus = _world._cars[0]
	_world._refresh_wishes()
	var waiting: Array = stops[0].get_children().filter(func(child): return "character_kind" in child and not child.character_kind.is_empty())
	_check(waiting.size() == 2, "People wait at the first stop")
	_check(waiting.all(func(person): return person.trip_to == stops[1]), "They want the other stop")
	var goal = waiting[0].trip_to
	var arrived := false
	for i in 18:
		await _simulate(10.0)
		if waiting.all(func(person): return person.get_parent() == goal and person.arrived): arrived = true
	_check(arrived, "At the goal the passengers get off")
	_check(bus.loading_holds == 0, "The bus is released at the goal")


## A station with helpers: the train stops, the people get off and others get on.
func _helper_visit() -> void:
	await _fresh()
	_scenario = "helper_visit"
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	_tool(Action.STATION)
	_stroke([Vector2(550, 320)])
	var station = _world._station
	station.automatic_departure = true
	station.helpers = true
	_tool(Action.TRAIN)
	_stroke([Vector2(400, 430)])
	var train = _world._trains[0]
	_check(train._stations.size() == 1, "The train serves the station")
	train.honk()
	await _simulate(120.0)
	_check(train._loading_holds == 0, "The train is not held for good")
	_check(_world._helpers._visits.is_empty(), "No visit stays open after the train left")


## Many people on one platform: only the ones in the empty wagons may ride.
func _busy_platform() -> void:
	await _fresh()
	_scenario = "busy_platform"
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	_tool(Action.STATION)
	_stroke([Vector2(500, 320)])
	_tool(Action.STATION)
	_stroke([Vector2(880, 320)])
	var first = _world._stations[0]
	var second = _world._stations[1]
	_tool(Action.TRAIN)
	_stroke([Vector2(300, 430)])
	var train = _world._trains[0]
	_check(train._stations.size() == 2, "The train serves both stations")
	# More people on the platform than the train has free wagons.
	for i in 4:
		var person := Main.Cargo.new()
		person.character_kind = "person"
		first.add_child(person)
		person.place(first, Vector2(-60 + i * 40, -52), false)
		_world._cargo.append(person)
	_world._refresh_wishes()
	var people: Array = first.get_children().filter(func(child): return "character_kind" in child and not child.character_kind.is_empty())
	_check(people.size() >= 6, "The platform is crowded")
	train.honk()
	await _simulate(180.0)
	var aboard: int = 0
	for i in range(1, train.cars.size()):
		if train.cars[i].load_item != null: aboard += 1
	_check(aboard == train.cars.size() - 1, "Every free wagon takes somebody (%d of %d)" % [aboard, train.cars.size() - 1])
	_check(train._loading_holds == 0, "The train is not held for good")
	var left: int = people.filter(func(person): return person.get_parent() == first).size()
	_check(left > 0, "The ones who did not fit stay on the platform")


## The platform is full and the train comes: the passenger cannot get off.
func _full_platform() -> void:
	await _fresh()
	_scenario = "full_platform"
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	_tool(Action.STATION)
	_stroke([Vector2(450, 320)])
	_tool(Action.STATION)
	_stroke([Vector2(900, 320)])
	var first = _world._stations[0]
	var second = _world._stations[1]
	_tool(Action.TRAIN)
	_stroke([Vector2(300, 430)])
	var train = _world._trains[0]
	_check(train._stations.size() == 2, "The train serves both stations")
	# A passenger on the way to the first station.
	var rider := Main.Cargo.new()
	rider.character_kind = "person"
	train.cars[1].add_child(rider)
	train.cars[1].load_item = rider
	rider.place(train.cars[1], Vector2.ZERO, false)
	rider.trip_to = first
	_world._cargo.append(rider)
	# The platform of the first station is full: every place is taken.
	var spots: Array = first.helper_spots()
	for i in 4:
		var person := Main.Cargo.new()
		person.character_kind = "person"
		first.add_child(person)
		person.place(first, spots[i + 2], false)
		_world._cargo.append(person)
	_check(first.helper_spots().size() == 6, "The big station has six places on the platform")
	train.honk()
	await _simulate(120.0)
	_dump("full platform")
	_check(rider.get_parent() == first, "The passenger gets off at its goal")
	_check(train._loading_holds == 0, "The train is not held for good")


## A figure in the garden waters the bed and then wishes to go home.
func _garden_water() -> void:
	await _fresh()
	_scenario = "garden_water"
	_tool(Action.COTTAGE)
	_stroke([Vector2(320, 300)])
	_tool(Action.GARDEN)
	_stroke([Vector2(900, 300)])
	var house = _world._features.filter(func(feature): return feature.is_house())[0]
	var garden = _world._features.filter(func(feature): return feature.kind == "garden")[0]
	var person := Main.Cargo.new()
	person.character_kind = "person"
	_world._cargo_layer.add_child(person)
	var door: Vector2 = house.door_global()
	person.place(_world._cargo_layer, _world._cargo_layer.to_local(door + Vector2(0, 30)), false)
	_world._cargo.append(person)
	_world._refresh_wishes()
	_check(person.wish == "garden", "The figure at the door wishes for the garden")
	var gate: Vector2 = garden.to_global(Vector2(0, 104.0))
	_world._walkways.paths.append(PackedVector2Array([door + Vector2(0, 30), Vector2(600, 320), gate + Vector2(-260, 140), gate]))
	_world._walkways.refresh()
	await _simulate(22.0)
	_check(person.get_parent() == garden, "The figure walks to the garden")
	await _simulate(32.0)
	_check(person.get_parent() == garden, "The figure stays in the garden")
	_check(person.wish == "house", "After watering the figure wishes to go home")
	await _simulate(30.0)
	_check(person.inside() and person.get_parent() == house, "The figure reaches the existing path and walks home")


## The whole story: from the door to the playground, home again, and out to play.
func _full_chain() -> void:
	await _fresh()
	_scenario = "full_chain"
	_tool(Action.COTTAGE)
	_stroke([Vector2(320, 300)])
	_tool(Action.PLAYGROUND)
	_stroke([Vector2(900, 300)])
	var house = _world._features.filter(func(feature): return feature.is_house())[0]
	var park = _world._features.filter(func(feature): return feature.kind == "playground")[0]
	var person := Main.Cargo.new()
	person.character_kind = "person"
	_world._cargo_layer.add_child(person)
	var door: Vector2 = house.door_global()
	person.place(_world._cargo_layer, _world._cargo_layer.to_local(door + Vector2(0, 30)), false)
	_world._cargo.append(person)
	_world._refresh_wishes()
	_check(person.wish == "playground", "The figure at the door wishes for the playground")
	var gate: Vector2 = park.to_global(Vector2(0, 115.0))
	_world._walkways.paths.append(PackedVector2Array([door + Vector2(0, 30), Vector2(600, 340), gate + Vector2(-260, 140), gate]))
	_world._walkways.refresh()
	await _simulate(20.0)
	_dump("full chain")
	_check(person.get_parent() == park and not person.play_slot.is_empty(), "The figure walks to the playground and plays")
	await _simulate(60.0)
	_check(person.inside(), "The figure wishes to go home, walks there and goes inside")
	# The child taps the house: the resident steps out and wants to play again.
	house.release_resident()
	_check(not person.inside() and person.get_parent() == _world._cargo_layer, "The resident comes out of the house")
	await _simulate(2.0)
	_check(person.wish == "playground", "The resident wants to play again")
	await _simulate(24.0)
	_check(person.get_parent() == park, "The resident walks back to the playground")


## Taking a crate is no undo step: Undo takes back the child's own laying of it, even after
## somebody has taken it, and Redo lays it on the platform again.
func _crate_undo() -> void:
	await _fresh()
	_scenario = "crate_undo"
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	_tool(Action.STATION)
	_stroke([Vector2(600, 320)])
	var station = _world._station
	var crate := Main.Cargo.new()
	crate.produce = "apple"
	_world._cargo_layer.add_child(crate)
	crate.global_position = Vector2(600, 600)
	_world._cargo.append(crate)
	# The child carries the crate onto the platform.
	_stroke([crate.global_position, station.to_global(Vector2(-100, -52))])
	await _support_animations()
	_check(crate.get_parent() == station, "The crate lies on the platform")
	await _simulate(20.0)
	_check(not crate.visible and crate not in _world._cargo, "A person on the platform takes the crate of apples")
	_world._undo_last_track()
	_check(_world._cargo.count(crate) == 1 and crate.get_parent() == _world._cargo_layer and crate.visible and crate.global_position.distance_to(Vector2(600, 600)) < 0.01, "Undo puts the crate back on the meadow where the child picked it up")
	_world._redo_last_action()
	_check(_world._cargo.count(crate) == 1 and crate.get_parent() == station and crate.visible, "Redo lays the crate on the platform again")


## Finishes the short animations of the world, as a real frame would.
func _support_animations() -> void:
	for i in 20:
		Support.advance_animations(self, 0.05)
		await process_frame


## The house is gone: the figure looks for another one and moves in.
func _new_home() -> void:
	await _fresh()
	_scenario = "new_home"
	_tool(Action.COTTAGE)
	_stroke([Vector2(320, 300)])
	_tool(Action.COTTAGE)
	_stroke([Vector2(1000, 300)])
	_tool(Action.PLAYGROUND)
	_stroke([Vector2(650, 480)])
	var houses: Array = _world._features.filter(func(feature): return feature.is_house())
	var home = houses[0]
	var other = houses[1]
	var park = _world._features.filter(func(feature): return feature.kind == "playground")[0]
	var person := Main.Cargo.new()
	person.character_kind = "person"
	_world._cargo_layer.add_child(person)
	var door: Vector2 = home.door_global()
	person.place(_world._cargo_layer, _world._cargo_layer.to_local(door + Vector2(0, 30)), false)
	_world._cargo.append(person)
	_world._refresh_wishes()
	_check(person.home == home, "The figure at the door takes the house for its own")
	var gate: Vector2 = park.to_global(Vector2(0, 115.0))
	_world._walkways.paths.append(PackedVector2Array([door + Vector2(0, 30), Vector2(430, 420), gate + Vector2(-260, 140), gate]))
	_world._walkways.refresh()
	await _simulate(30.0)
	_check(person.get_parent() == park, "The figure plays in the playground")
	# The child removes the house; the figure stands on the meadow again.
	home.release_passengers()
	_world._features.erase(home)
	home.hide()
	_world._refresh_wishes()
	_check(person.home == null, "The figure loses its house")
	await _simulate(40.0)
	_check(person.wish == "house", "The figure wishes for a house again")
	# A footpath to the other house: the figure moves in there.
	_world._walkways.paths.append(PackedVector2Array([person.global_position, gate, gate + Vector2(-260, 140), Vector2(760, 640), Vector2(900, 700), other.door_global()]))
	_world._walkways.refresh()
	await _simulate(40.0)
	_check(person.inside() and person.get_parent() == other, "The figure walks to the free house and moves in")


## The train drives by itself: the figures wait, ride and get off.
func _auto_train() -> void:
	await _fresh()
	_scenario = "auto_train"
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	_tool(Action.STATION)
	_stroke([Vector2(400, 320)])
	_tool(Action.STATION)
	_stroke([Vector2(850, 320)])
	var first = _world._stations[0]
	var second = _world._stations[1]
	first.automatic_departure = true
	second.automatic_departure = true
	_tool(Action.TRAIN)
	_stroke([Vector2(300, 430)])
	var train = _world._trains[0]
	train.set_auto_drive(true)
	_world._refresh_wishes()
	var people: Array = first.get_children().filter(func(child): return "character_kind" in child and not child.character_kind.is_empty())
	_check(not people.is_empty(), "Somebody waits at the first platform")
	var rider = people[0]
	_check(rider.trip_to == second, "The waiting figure wants the other platform")
	var arrived := false
	for i in 240:
		await _simulate(1.0)
		if rider.get_parent() == second and rider.arrived: arrived = true
	_check(arrived, "The train that drives by itself takes the figure to the other platform")


# --- Interruptions: the child steps into a story -----------------------------

## A house with a figure at its door, a playground and a footpath between them.
func _yard_story(name: String) -> Dictionary:
	await _fresh()
	_scenario = name
	_tool(Action.COTTAGE)
	_stroke([Vector2(320, 300)])
	_tool(Action.PLAYGROUND)
	_stroke([Vector2(900, 300)])
	var house = _world._features.filter(func(feature): return feature.is_house())[0]
	var park = _world._features.filter(func(feature): return feature.kind == "playground")[0]
	var person := Main.Cargo.new()
	person.character_kind = "person"
	_world._cargo_layer.add_child(person)
	var door: Vector2 = house.door_global()
	person.place(_world._cargo_layer, _world._cargo_layer.to_local(door + Vector2(0, 30)), false)
	_world._cargo.append(person)
	_world._refresh_wishes()
	var spot: Dictionary = _world.play_spots(person).filter(func(entry): return entry.feature == park.get_instance_id() and entry.slot == "bench")[0]
	var gate: Vector2 = park.to_global(Vector2(0, 115.0))
	_world._walkways.paths.append(PackedVector2Array([door + Vector2(0, 30), Vector2(600, 340), gate + Vector2(-260, 140), gate]))
	_world._walkways.refresh()
	return {"house": house, "park": park, "person": person, "door": door, "spot": spot}


## Every figure of the world (crates excluded).
func _figures() -> Array:
	return _world._cargo.filter(func(item): return not item.character_kind.is_empty())


## The child starts something while a figure takes a crate: the crate waits, the
## action of the child keeps its own history.
func _crate_busy_child() -> void:
	await _fresh()
	_scenario = "crate_busy_child"
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	_tool(Action.STATION)
	_stroke([Vector2(600, 320)])
	var station = _world._station
	var crate := Main.Cargo.new()
	crate.produce = "apple"
	station.add_child(crate)
	crate.place(station, Vector2(-100, -52), false)
	_world._cargo.append(crate)
	var walker: Array = []
	for i in 400:
		await _simulate(0.1)
		walker = _figures().filter(func(item): return item.is_moving())
		if not walker.is_empty(): break
	_check(not walker.is_empty(), "Somebody sets off for the crate")
	var marker := {"marker": true}
	_world._action_before = marker
	_world._road_drawing = true
	await _simulate(6.0)
	_check(crate.visible and crate in _world._cargo, "The crate stays while the child is busy")
	_check(_world._action_before == marker, "The action of the child keeps its own history")
	_world._road_drawing = false
	_world._action_before = {}
	await _simulate(40.0)
	_check(not crate.visible and crate not in _world._cargo, "The crate is taken once the child is free")


## A garden is built, undone and redone while a figure walks to the playground.
func _undo_midwalk() -> void:
	var story: Dictionary = await _yard_story("undo_midwalk")
	var person = story.person
	await _simulate(5.0)
	_check(person.is_moving(), "The figure is walking before the build")
	# Keep the new fence clear of the winding path to the playground.
	_tool(Action.GARDEN)
	_stroke([Vector2(350, 560)])
	_check(_world._features.any(func(feature): return feature.kind == "garden"), "A garden is built while the figure walks")
	_world._undo_last_track()
	_check(not _world._features.any(func(feature): return feature.kind == "garden"), "Undo removes the garden")
	# The figure's arrival adds another history entry, so redo while it is walking.
	await _simulate(1.0)
	_check(_figures().size() == 1 and is_instance_valid(person) and person in _world._cargo, "The figure is still in the world after undo")
	_check(is_instance_valid(person) and person.is_moving(), "The figure is still walking before redo")
	_world._redo_last_action()
	_check(_world._features.any(func(feature): return feature.kind == "garden"), "Redo restores the garden")
	await _simulate(30.0)
	_check(_figures().size() == 1 and is_instance_valid(person) and person in _world._cargo, "The figure is still in the world after redo")
	_check(not person.is_moving() or person.get_parent() != null, "The figure does not walk for good after undo and redo")


## The world is saved and loaded while the figure walks: nobody is lost or stuck.
func _save_midwalk() -> void:
	await _yard_story("save_midwalk")
	await _simulate(4.0)
	var before := _figures().size()
	var data := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(data), "A world saved while a figure walks is valid")
	# A saved world is loaded into a new, empty one, as the game does at start.
	await _fresh()
	Main.WorldStore.restore(_world, data)
	await process_frame
	_check(_figures().size() == before, "The same figures after loading (%d of %d)" % [_figures().size(), before])
	await _simulate(90.0)
	var person = _figures()[0]
	_check(not person.is_moving(), "The figure does not walk for ever after loading")
	# A walk interrupted by saving is not saved itself: the figure stands where it was,
	# like one the child put down. It must be a figure the child can pick up again.
	_check(person.get_parent() != null and (person.visible or person.inside()), "The figure stands where it was saved, or went on home")


## The child picks the figure up while it walks and puts it down by the house.
func _carried_midwalk() -> void:
	var story: Dictionary = await _yard_story("carried_midwalk")
	var person = story.person
	await _simulate(2.0)
	_world._pick_up_cargo(person, person.global_position)
	_check(_world._dragged_cargo == person and not person.is_moving(), "The walk stops when the child lifts the figure")
	person.global_position = story.door + Vector2(10, 40)
	_world._drop_cargo()
	await _simulate(2.0)
	_check(_world._dragged_cargo == null, "The figure is put down")
	await _simulate(60.0)
	_check(_figures().size() == 1, "The figure is still in the world")
	_check(person.get_parent() != null and (person.visible or person.inside()), "The figure stands somewhere, or lives in the house")


## The goal of the walk is erased: the figure ends up on the meadow, not lost.
func _erased_goal() -> void:
	var story: Dictionary = await _yard_story("erased_goal")
	var person = story.person
	await _simulate(30.0)
	_check(person.get_parent() == story.park, "The figure plays in the playground")
	story.park.release_passengers()
	_world._features.erase(story.park)
	story.park.hide()
	_world._refresh_wishes()
	await _simulate(30.0)
	_check(_figures().size() == 1 and (person.visible or person.inside()) and person.get_parent() != null, "The figure is not lost when its playground is gone")
	_check(person.play_slot == "" or person.play_slot == "home" or person.get_parent() == _world._cargo_layer, "The figure no longer keeps a place that is gone")


## Five figures, one house, one swing: nobody blocks anybody for good.
func _crowd() -> void:
	await _fresh()
	_scenario = "crowd"
	_tool(Action.COTTAGE)
	_stroke([Vector2(320, 300)])
	_tool(Action.PLAYGROUND)
	_stroke([Vector2(900, 300)])
	var house = _world._features.filter(func(feature): return feature.is_house())[0]
	var park = _world._features.filter(func(feature): return feature.kind == "playground")[0]
	var door: Vector2 = house.door_global()
	for i in 5:
		var person := Main.Cargo.new()
		person.character_kind = "person"
		_world._cargo_layer.add_child(person)
		person.place(_world._cargo_layer, _world._cargo_layer.to_local(door + Vector2(-60 + i * 30, 40)), false)
		_world._cargo.append(person)
	_world._refresh_wishes()
	var gate: Vector2 = park.to_global(Vector2(0, 115.0))
	_world._walkways.paths.append(PackedVector2Array([door + Vector2(0, 40), Vector2(600, 340), gate + Vector2(-260, 140), gate]))
	_world._walkways.refresh()
	await _simulate(240.0)
	_dump("crowd")
	_check(_figures().size() == 5, "All five figures are still in the world")
	_check(_figures().all(func(item): return not item.is_moving()), "Nobody walks for good in the crowd")


## In winter the figures still go home; a pause freezes every story.
func _winter_pause() -> void:
	var story: Dictionary = await _yard_story("winter_pause")
	var person = story.person
	_world._set_season("winter")
	await _simulate(30.0)
	_check(person.get_parent() == story.park, "The figure plays in the winter playground")
	_world.set_simulation_paused(true)
	var time: float = person.play_time
	var place = person.get_parent()
	await _simulate(40.0)
	_check(is_equal_approx(person.play_time, time) and person.get_parent() == place, "A pause stops the play time and every walk")
	_world.set_simulation_paused(false)
	await _simulate(60.0)
	_check(person.wish == "house" or person.inside(), "After the pause the figure wishes to go home in winter too")


## Winter adds a built snowman and a Sněhošlápek: he rides the train while the 3D camera follows him
## from behind and from his eyes, and then spring and summer hide the winter buttons without losing either.
func _winter_snowman_story() -> void:
	await _fresh()
	var story := _story_begin("winter_snowman")
	var steps: Array = []
	# Two platforms and a train, so that the Sněhošlápek has somewhere to ride.
	_stroke([Vector2(200, 430), Vector2(1150, 430)])
	_tool(Action.STATION)
	_stroke([Vector2(400, 320)])
	_tool(Action.STATION)
	_stroke([Vector2(850, 320)])
	var first = _world._stations[0]
	var second = _world._stations[1]
	_tool(Action.TRAIN)
	_stroke([Vector2(300, 430)])
	var train = _world._trains[0]
	_check(train._stations.size() == 2, "The train serves both stations")
	await _season(Action.WINTER)
	var toolbar = _world._toolbar
	_check(toolbar._buttons[Action.SNOWMAN].visible and Action.SNOWMAN in Main.Toolbar.group_options(Action.PLACES), "In winter the places menu offers the snowman")
	_check(toolbar._buttons[Action.SNOWMAN_CHARACTER].visible and Action.SNOWMAN_CHARACTER in Main.Toolbar.group_options(Action.PASSENGERS), "In winter the passenger picker offers Sněhošlápek")
	# A snowman on clear ground, built with the real places tool.
	var spot: Vector2 = _snowman_spot()
	_tool(Action.SNOWMAN)
	_stroke([spot])
	var snowmen: Array = _world._features.filter(func(feature): return is_instance_valid(feature) and feature.kind == "snowman")
	_check(snowmen.size() == 1 and snowmen[0].has_snowman(), "A tap in winter builds one standing snowman")
	if snowmen.is_empty():
		_story_end(story, steps)
		return
	var snowman = snowmen[0]
	steps.append("Sněhulák postaven v zimě a stojí")
	# The Sněhošlápek joins the first platform through the passenger picker.
	_tool(Action.SNOWMAN_CHARACTER)
	_stroke([first.to_global(_free_platform_spot(first))])
	var snowmen_people: Array = _figures().filter(func(item): return item.character_kind == "snowman")
	_check(snowmen_people.size() == 1 and snowmen_people[0].get_parent() == first, "Sněhošlápek is placed on the platform")
	if snowmen_people.is_empty():
		_story_end(story, steps)
		return
	var snowman_person = snowmen_people[0]
	_check(snowman_person.trip_to == second, "Sněhošlápek wants the other platform")
	# A tap leans him and rings the soft chime, without carrying him.
	var before_tap: Vector2 = snowman.position
	var chimes: int = _world._soundscape.chimes
	_mouse(true, _screen(snowman.position + Vector2(0, -12)))
	_mouse(false, _screen(snowman.position + Vector2(0, -12)))
	_check(_world._soundscape.chimes == chimes + 1 and snowman.position.is_equal_approx(before_tap), "A tap on the snowman rings and does not carry it")
	Support.advance_animations(self, 0.3)
	_check(absf(snowman.snow_sway) > 0.001, "The snowman leans after the tap")
	Support.settle_animations(self)
	_check(is_zero_approx(snowman.snow_sway), "The snowman settles upright again")
	steps.append("Klepnutí na sněhuláka: zacinkal a naklonil se, neodneslo ho")
	# The train takes him; watch him board, then follow him in 3D.
	train.honk()
	var boarded := false
	for i in 240:
		await _simulate(0.5)
		if snowman_person.get_parent() in train.cars:
			boarded = true
			break
	_check(boarded or snowman_person.get_parent() == second, "Sněhošlápek boards the train")
	var view_ok: bool = await _follow_snowman(snowman_person)
	_check(view_ok, "The 3D camera follows Sněhošlápek from behind and from his eyes")
	steps.append("Sněhošlápek nastoupil; 3D kamera ho sledovala ve 3. i 1. osobě")
	# The snowman tool is selected before the thaw, so leaving winter must drop it back to Hand.
	_tool(Action.SNOWMAN)
	_check(_world._tool == Action.SNOWMAN, "The snowman tool can be chosen again in winter")
	await _season(Action.SPRING)
	_check(_world._tool == Action.HAND, "Leaving winter drops the snowman tool back to Hand")
	_check(not toolbar._buttons[Action.SNOWMAN].visible and not toolbar._buttons[Action.SNOWMAN_CHARACTER].visible, "Spring hides the winter buttons")
	_check(_world._features.has(snowman) and snowman.is_visible_in_tree() and not snowman.has_snowman(), "The built snowman melts in spring but stays in the world")
	_check(_world._cargo.has(snowman_person) and is_instance_valid(snowman_person), "Sněhošlápek stays in the world in spring")
	steps.append("Jaro: zimní tlačítka zmizela, sněhulák roztál a Sněhošlápek zůstal")
	# Sněhošlápek as the picked passenger, then summer: the choice is forgotten and both stay.
	await _season(Action.WINTER)
	_tool(Action.SNOWMAN_CHARACTER)
	_check(_world._tool == Action.SNOWMAN_CHARACTER, "Sněhošlápek can be chosen again in winter")
	await _season(Action.SUMMER)
	_check(_world._tool == Action.HAND and toolbar._group_last[Action.PASSENGERS] == Action.PERSON, "Leaving winter drops Sněhošlápek's tool and choice")
	_check(not toolbar._buttons[Action.SNOWMAN].visible and not toolbar._buttons[Action.SNOWMAN_CHARACTER].visible, "Summer hides the winter buttons")
	_check(_world._features.has(snowman) and snowman.is_visible_in_tree() and not snowman.has_snowman(), "Only the hat and carrot remain in summer")
	_check(_world._cargo.has(snowman_person) and is_instance_valid(snowman_person) and (snowman_person.visible or snowman_person.inside()), "Sněhošlápek stays in the world in summer")
	steps.append("Léto: zimní volby zapomenuty, sněhulák i Sněhošlápek zůstali")
	_story_end(story, steps)


## Switches the season through the toolbar's own action; the environment menu is exercised by the play simulation.
func _season(action: int) -> void:
	_world._toolbar.activate(action)
	await process_frame
	await process_frame


## A point the game accepts for a snowman: a grid of clear ground, asked of the real placement rules.
func _snowman_spot() -> Vector2:
	var probe = Main.Snowman.new()
	probe.world = _world
	for y in range(160, 840, 40):
		for x in range(160, 1120, 40):
			probe.position = Vector2(x, y)
			if probe.can_place():
				var at: Vector2 = probe.position
				probe.free()
				return at
	probe.free()
	return Vector2(640, 700)


## A free marked place on the platform for the Sněhošlápek.
func _free_platform_spot(station) -> Vector2:
	var taken: Array = []
	for child in station.get_children():
		if "character_kind" in child and child.visible: taken.append(child.position)
	for spot in station.helper_spots():
		if taken.all(func(point): return point.distance_to(spot) >= 18.0): return spot
	return station.helper_spots()[0]


## Enters 3D, follows the figure from behind and from his eyes, and returns to the map. Every camera
## must stay finite; the first person must hide the figure. Returns whether the whole visit was sound.
func _follow_snowman(person) -> bool:
	_world._toolbar.activate(Action.VIEW_3D)
	var frames := 0
	while _world.view_mode != null and _world.view_mode.preparing and frames < 1800:
		await process_frame
		frames += 1
	for i in 4: await process_frame
	_check(_world.in_3d(), "The 3D button opens the 3D view")
	var view = _world.view_mode
	var id: int = person.get_instance_id()
	view.view.sync()
	view._refresh_cab_picker()
	_check(view._cab_picker._buttons.has(id) and view._cab_picker._buttons[id].is_figure, "The picker offers the Sněhošlápek")
	_world.set_chase_camera(true)
	view.set_mode(ViewMode.CAB, id)
	view._snap = true
	view.view.sync()
	view._update_camera(0, view.view.pose_for(id))
	var pose = view.view.pose_for(id)
	var sound := _finite_transform(view.view.camera.transform) and pose != null
	_check(sound, "The third-person camera on Sněhošlápek is finite")
	if pose != null:
		var frame: Transform3D = view.view.figure_frame(pose)
		var behind: bool = view.view.camera.position.distance_to(frame.origin) > 1.0 and view.view.camera.position.y > frame.origin.y
		_check(behind, "The third-person camera stands behind and above Sněhošlápek")
		sound = sound and behind
	_world.set_chase_camera(false)
	view.set_mode(ViewMode.CAB, id)
	view._snap = true
	view.view.sync()
	view._update_camera(0, view.view.pose_for(id))
	var finite_eye := _finite_transform(view.view.camera.transform)
	_check(finite_eye, "The first-person camera on Sněhošlápek is finite")
	sound = sound and finite_eye
	view.view.sync()
	var hidden := false
	if view.view.payloads.has(id):
		var visuals: Array = view.view.payloads[id].find_children("*", "VisualInstance3D", true, false)
		hidden = not visuals.is_empty() and visuals.all(func(mesh): return mesh.layers == 2)
	_check(hidden, "The first person hides Sněhošlápek")
	sound = sound and hidden
	_world._toolbar.activate(Action.VIEW_MAP)
	for i in 4: await process_frame
	_check(not _world.in_3d(), "The map button returns to the 2D view")
	return sound and not _world.in_3d()


func _finite_transform(transform: Transform3D) -> bool:
	var basis := transform.basis
	return is_finite(transform.origin.x) and is_finite(transform.origin.y) and is_finite(transform.origin.z) and is_finite(basis.x.x) and is_finite(basis.x.y) and is_finite(basis.x.z) and is_finite(basis.y.x) and is_finite(basis.y.y) and is_finite(basis.y.z) and is_finite(basis.z.x) and is_finite(basis.z.y) and is_finite(basis.z.z)


## The child taps the figure in 3D while it is walking: the tap wins, nobody is stuck.
func _tap_midwalk() -> void:
	var story: Dictionary = await _yard_story("tap_midwalk")
	var person = story.person
	await _simulate(2.0)
	var moved: bool = _world.request_figure_move(person.get_instance_id(), story.house.get_instance_id(), "door")
	_check(moved, "A tap on the door of the house sends the figure in")
	await _simulate(10.0)
	_check(person.inside() or not person.is_moving(), "The figure does not walk on after the tap")
	_check(_figures().size() == 1, "The figure is still in the world")


## The whole boat story: door, footpath, pier, crossing, the other pier, the
## playground and home again.
func _boat_trip() -> void:
	await _fresh()
	_scenario = "boat_trip"
	var shore: Array[Vector2] = []
	for i in 40: shore.append(Vector2(640, 380) + Vector2.from_angle(TAU * i / 40.0) * Vector2(205, 140))
	_tool(Action.LAKE)
	_stroke(shore)
	for point in [Vector2(445, 350), Vector2(835, 410)]:
		_tool(Action.PIER)
		_stroke([point])
	var piers: Array = _world.piers_at(0)
	if piers.size() != 2:
		_check(false, "The boat story needs two piers")
		return
	var west = piers[0]
	var east = piers[1]
	_tool(Action.BOAT)
	_stroke([Vector2(640, 360)])
	if _world._boats.is_empty():
		_check(false, "The boat story needs a boat")
		return
	_world._boats[0].set_process(false)
	_tool(Action.COTTAGE)
	_stroke([Vector2(190, 170)])
	_tool(Action.PLAYGROUND)
	_stroke([Vector2(1110, 300)])
	var houses: Array = _world._features.filter(func(feature): return feature.is_house())
	var parks: Array = _world._features.filter(func(feature): return feature.kind == "playground")
	if houses.is_empty() or parks.is_empty():
		_check(false, "The boat story needs a house and a playground")
		return
	var house = houses[0]
	var park = parks[0]
	var person := Main.Cargo.new()
	person.character_kind = "person"
	_world._cargo_layer.add_child(person)
	var door: Vector2 = house.door_global()
	person.place(_world._cargo_layer, _world._cargo_layer.to_local(door + Vector2(0, 30)), false)
	_world._cargo.append(person)
	person.wish_turn = 1  # The playground is first in the list; the boat follows.
	_world._refresh_wishes()
	_check(person.wish == "boat", "The figure chooses the boat from the door")
	_world._walkways.paths.append(PackedVector2Array([person.global_position, Vector2(300, 320), west.entry_point()]))
	_world._walkways.refresh()
	var reached_pier := false
	for i in 60:
		await _simulate(0.5)
		if person.get_parent() == west:
			reached_pier = true
			break
	_check(reached_pier and not person.arrived, "The figure walks along the footpath onto the pier")
	await _simulate(120.0)
	_check(person.get_parent() == east and person.arrived, "The boat carries the figure to the other pier")
	await _simulate(3.0)
	_check(person.wish == "playground", "After leaving the boat the figure wishes for the playground")
	var boat_gate: Vector2 = park.to_global(Vector2(0, 115.0))
	_world._walkways.paths.append(PackedVector2Array([east.entry_point(), park.position + Vector2(-260, 255), boat_gate]))
	_world._walkways.refresh()
	# The figure arrives within seconds and plays for PLAY_WISH_SECONDS before it wishes
	# to go home (then it walks to the pier and rides the boat to its house's shore), so both checks run in that window.
	await _simulate(15.0)
	_check(person.get_parent() == park and not person.play_slot.is_empty(), "The figure walks from the pier to the playground")
	var home_wish := false
	for i in 40:
		await _simulate(1.0)
		if person.wish == "house": home_wish = true
	_check(home_wish, "After playing the figure wishes to go home")
	_world._walkways.paths.append(PackedVector2Array([person.global_position, boat_gate, boat_gate + Vector2(-260, 140), Vector2(600, 300), door]))
	_world._walkways.refresh()
	await _simulate(60.0)
	_check(person.inside() and person.get_parent() == house, "The figure walks home from the playground")


# --- Building aids in stories: Grid, Magnet and the footpath aid -------------

## These stories use the real controls only: the aids are tapped on the toolbar, roads, houses,
## playgrounds and bus stops are drawn with strokes, and every footpath is one that an aid laid.

## Taps a building aid on the toolbar with a touch, as the child does on the tablet.
func _aid_tap(action: int) -> void:
	_control_tap(action, true)
	await process_frame


## Taps Grid or Magnet only when it is not already in the wanted state. The Grid has three states (0 off, 1 right angles,
## 2 with 45° diagonals); `true` means right angles and each tap moves it one on.
func _aid_set(action: int, wanted) -> void:
	var toolbar = _world._toolbar
	if action == Action.GRID_AID:
		var mode: int = (1 if wanted else 0) if wanted is bool else int(wanted)
		for i in 3:
			if toolbar.grid_mode == mode: return
			await _aid_tap(action)
		return
	if toolbar.magnet_enabled != wanted: await _aid_tap(action)


## Taps the footpath aid until it shows `mode`: 0 none, 1 on one side of the road, 2 on both sides.
func _sidewalk_set(mode: int) -> void:
	for i in 3:
		if _world._toolbar.sidewalk_mode == mode: return
		await _aid_tap(Action.SIDEWALK_AID)


## Starts the record of a story: its checks and simulated seconds are counted from here on.
func _story_begin(name: String) -> Dictionary:
	_scenario = name
	return {"name": name, "checks": _checks, "failures": _failures, "spent": _spent}


## Puts a finished story and the steps it took into the report.
func _story_end(story: Dictionary, steps: Array) -> void:
	var failed: int = _failures - story.failures
	_report.scenarios.append({"name": story.name, "steps": steps, "checks": _checks - story.checks, "failures": failed, "simulated_seconds": snappedf(_spent - story.spent, 0.1), "result": "passed" if failed == 0 else "failed"})


## Lays a road with the footpath aid on `mode` sides; returns how many footpaths the aid added.
func _lay_street(points: Array, mode: int, grid := 1) -> int:
	_tool(Action.ROAD)
	await _aid_set(Action.GRID_AID, grid)
	await _sidewalk_set(mode)
	var before: int = _world._walkways.paths.size()
	_stroke(points)
	return _world._walkways.paths.size() - before


## Places a house or a playground with Grid and Magnet on. Returns the feature (null when none was placed)
## and how many footpaths the placement added.
func _place_with_magnet(action: int, at: Vector2, grid := 1) -> Dictionary:
	_tool(action)
	await _aid_set(Action.GRID_AID, grid)
	await _aid_set(Action.MAGNET_AID, true)
	var features_before: int = _world._features.size()
	var walks_before: int = _world._walkways.paths.size()
	_stroke([at])
	var placed = _world._features[-1] if _world._features.size() == features_before + 1 else null
	return {"feature": placed, "walkways": _world._walkways.paths.size() - walks_before}


## A street: a road with a footpath on its south side, and a house and a playground placed by Magnet right beside that
## footpath. Each of them lays its own footpath from its entrance to the sidewalk.
func _street(road: Array, house_at: Vector2, park_at: Vector2) -> Dictionary:
	var laid: int = await _lay_street(road, 1)
	var house: Dictionary = await _place_with_magnet(Action.COTTAGE, house_at)
	var park: Dictionary = await _place_with_magnet(Action.PLAYGROUND, park_at)
	return {"laid": laid, "house": house.feature, "house_walks": house.walkways, "park": park.feature, "park_walks": park.walkways}


## A figure put on the ground at `point`, as if the child had put it there.
func _new_figure(point: Vector2):
	var person := Main.Cargo.new()
	person.character_kind = "person"
	_world._cargo_layer.add_child(person)
	person.place(_world._cargo_layer, _world._cargo_layer.to_local(point), false)
	_world._cargo.append(person)
	_world._refresh_wishes()
	return person


## Whether a point of a walk is on a footpath, or on a footbridge where the footpath crosses the water.
func _on_way(point: Vector2) -> bool:
	var bridges: Array = _world._walkways.crossings.bridges
	if _world._streams.near_stream(point, 0.0) and Crossings.footbridge_height(bridges, point) < 0.0: return false
	return _world._walkways.near_walkway(point, 12.0)


## Whether a point of a walk lies in an approach that the game allows off the footpaths: the short step from the door of
## `house` to the footpath (figure_walks REACH_START) and the crossing of the yard of `park` (within REACH_APPROACH).
func _in_approach(point: Vector2, house, park) -> bool:
	return point.distance_to(house.door_global()) <= 60.0 or point.distance_to(park.global_position) <= 240.0


## The number of points of all footpaths, to see whether an erase or an undo changed them.
func _walkway_points() -> int:
	var total := 0
	for path in _world._walkways.paths: total += path.size()
	return total

## Grid, Magnet and a footpath beside the road: the house gets its own footpath at the door, and a figure walks from
## the door along the footpaths to a bus stop.
func _aids_house_to_stop() -> void:
	await _fresh()
	var story := _story_begin("aids_house_to_stop")
	var steps: Array = []
	var laid: int = await _lay_street([Vector2(200, 350), Vector2(1100, 350)], 1)
	_check(laid >= 1, "The road lays a footpath beside it (%d)" % laid)
	steps.append("Grid a Chodník na jedné straně: silnice dostala %d úsek(y) chodníku" % laid)
	# Two bus stops on the footpath side and a bus on the road.
	for x in [330.0, 930.0]:
		_control_tap(Action.ROADS, true)
		await process_frame
		_control_tap(Action.BUS_STOP, true)
		_stroke([Vector2(x, 410)])
	var stops: Array = _world._features.filter(func(feature): return feature.kind == "bus_stop")
	_check(stops.size() == 2, "Two bus stops stand by the footpath")
	_tool(Action.BUS)
	_mouse(true, _screen(Vector2(300, 363)))
	_mouse(false, _screen(Vector2(300, 363)))
	_check(not _world._cars.is_empty() and _world._cars[0].kind == "bus", "A bus stands on the road")
	steps.append("Dvě autobusové zastávky u chodníku a autobus na silnici")
	var placed: Dictionary = await _place_with_magnet(Action.COTTAGE, Vector2(585, 480))
	var house = placed.feature
	_check(house != null and house.is_house(), "The house is placed beside the footpath")
	_check(placed.walkways == 1, "The magnet lays exactly one footpath at the door (%d)" % placed.walkways)
	_check(not BuildingAids.own_entrance_paths(_world, house).is_empty(), "The new footpath starts at the door")
	steps.append("Magnet: dům u chodníku dostal automatický přístupový chodníček od dveří (%d úsek)" % placed.walkways)
	var door: Vector2 = house.door_global()
	var child = _new_figure(door)
	_check(child.wish == "bus", "The figure at the door wishes for the bus (%s)" % child.wish)
	var walking := false
	var started_at_door := false
	var off_way := false
	var reached := false
	for i in 160:
		await _simulate(0.5)
		if child.is_moving():
			if not walking:
				walking = true
				started_at_door = child.global_position.distance_to(door) <= 40.0
			var far := true
			for stop in stops:
				if child.global_position.distance_to(stop.global_position) <= 160.0: far = false
			if far and not _on_way(child.global_position): off_way = true
		var parent = child.get_parent()
		if stops.has(parent) or parent is Main.RoadCar.Seat:
			reached = true
			break
	_check(walking and started_at_door, "The figure sets off from the door along the new footpath")
	_check(not off_way, "The figure keeps to the footpaths all the way")
	_check(reached, "The figure walks the footpath network to a bus stop")
	steps.append("Postavička od domu přes chodník až na zastávku: dorazila=%s, po chodnících=%s" % [str(reached), str(not off_way)])
	_story_end(story, steps)


## The Grid with 45° diagonals: a street with a diagonal stretch and footpaths on both sides, a house set beside its footpath
## with the Magnet, a bus on the road and a figure that walks from the door along the diagonal footpath to a bus stop.
func _aids_diagonal_street() -> void:
	await _fresh()
	var story := _story_begin("aids_diagonal_street")
	var steps: Array = []
	var laid: int = await _lay_street([Vector2(200, 240), Vector2(480, 240), Vector2(720, 480)], 2, 2)
	_check(_world._toolbar.grid_mode == 2, "The Grid button shows the 45° state")
	var road: PackedVector2Array = _world._roads.paths[0] if _world._roads.paths.size() == 1 else PackedVector2Array()
	var follows_diagonal := false
	for point in road:
		if point.distance_to(Vector2(600, 360)) < 14.0: follows_diagonal = true
	_check(follows_diagonal and laid >= 2, "The street runs along its diagonal and gets footpaths on both sides (%d)" % laid)
	steps.append("Mřížka 45° a Chodník na obou stranách: ulice s úhlopříčkou dostala %d úsek(y) chodníku" % laid)
	for x in [330.0, 430.0]:
		_control_tap(Action.ROADS, true)
		await process_frame
		_control_tap(Action.BUS_STOP, true)
		_stroke([Vector2(x, 300)])
	var stops: Array = _world._features.filter(func(feature): return feature.kind == "bus_stop")
	_check(stops.size() == 2, "Two bus stops stand by the footpath")
	_tool(Action.BUS)
	_mouse(true, _screen(Vector2(260, 253)))
	_mouse(false, _screen(Vector2(260, 253)))
	_check(not _world._cars.is_empty() and _world._cars[0].kind == "bus", "A bus stands on the road")
	var placed: Dictionary = await _place_with_magnet(Action.COTTAGE, Vector2(520, 410), 2)
	var house = placed.feature
	_check(house != null and house.is_house() and placed.walkways == 1, "The house is placed beside the diagonal footpath with its entrance footpath (%d)" % placed.walkways)
	var turned: float = absf(fposmod(house.rotation, PI * 0.5) - PI * 0.25) if house != null else 1.0
	_check(turned < 0.05, "The house stands square to the diagonal street (turn %.3f)" % [house.rotation if house != null else 0.0])
	steps.append("Magnet u úhlopříčné ulice: dům natočený o 45° s vlastním přístupovým chodníčkem")
	var bus = _world._cars[0]
	var covered := 0.0
	var last: Vector2 = bus.position
	var passed_diagonal := false
	var off_road := 0.0
	for i in 160:
		await _simulate(0.5)
		covered += last.distance_to(bus.position)
		last = bus.position
		if bus.position.distance_to(Vector2(600, 360)) < 60.0: passed_diagonal = true
		off_road = maxf(off_road, _distance_to_path(bus.position, road))
	_check(covered > 400.0 and off_road < 30.0 and passed_diagonal, "The bus drives along the street and through its diagonal (%.0f px, %.1f px off the road, diagonal %s)" % [covered, off_road, str(passed_diagonal)])
	steps.append("Autobus ujel %.0f px po ulici, od osy nejvýš %.1f px, úhlopříčkou projel=%s" % [covered, off_road, str(passed_diagonal)])
	if house != null:
		var door: Vector2 = house.door_global()
		var child = _new_figure(door)
		var reached := false
		var off_way := false
		for i in 200:
			await _simulate(0.5)
			if child.is_moving():
				var far := true
				for stop in stops:
					if child.global_position.distance_to(stop.global_position) <= 160.0: far = false
				if far and not _on_way(child.global_position): off_way = true
			var parent = child.get_parent()
			if stops.has(parent) or parent is Main.RoadCar.Seat:
				reached = true
				break
		_check(reached and not off_way, "The figure walks the diagonal footpath from its door to a bus stop (%s, %s)" % [str(reached), str(not off_way)])
		steps.append("Postavička od domu po úhlopříčném chodníku na zastávku: dorazila=%s, po chodnících=%s" % [str(reached), str(not off_way)])
	_story_end(story, steps)


## One tap with the Chodník tool on the street between a house and a playground lays a zebra crossing; the child walks
## from the door over it to the playground, and a car does not drive over the stripes while the child is on them.
func _aids_tap_crossing() -> void:
	await _fresh()
	var story := _story_begin("aids_tap_crossing")
	var steps: Array = []
	var laid: int = await _lay_street([Vector2(200, 350), Vector2(1100, 350)], 2)
	_check(laid >= 2 and _world._walkways.crossings.roads.is_empty(), "The street has footpaths on both sides and no crossing yet (%d)" % laid)
	var house_placed: Dictionary = await _place_with_magnet(Action.COTTAGE, Vector2(430, 230))
	var park_placed: Dictionary = await _place_with_magnet(Action.PLAYGROUND, Vector2(860, 480))
	var house = house_placed.feature
	var park = park_placed.feature
	_check(house != null and park != null, "A house stands north and a playground south of the street")
	if house == null or park == null:
		_story_end(story, steps)
		return
	steps.append("Ulice s chodníky po obou stranách, domek na severu a hřiště na jihu")
	var gate: Vector2 = park.to_global(Vector2(0, park.art_bounds().end.y - 4.0))
	_check(_world._walkways.route(house.exit_global(), gate, 40.0, 40.0).is_empty(), "Without a crossing the footpaths do not lead over the street")
	var walks_before: int = _world._walkways.paths.size()
	var history: int = _world._history.size()
	_tool(Action.WALKWAY)
	_mouse(true, _screen(Vector2(645, 355)))
	_check(not _world._walkways.preview_crossing.is_empty(), "A finger on the street shows the zebra preview")
	_mouse(false, _screen(Vector2(645, 355)))
	await process_frame
	_check(_world._walkways.paths.size() == walks_before + 1 and _world._walkways.crossings.roads.size() == 1 and _world._history.size() == history + 1, "One tap lays one crossing as one undo step")
	steps.append("Ťuknutí nástrojem Chodník na ulici: vznikl přechod se zebrou (chodníků %d → %d)" % [walks_before, _world._walkways.paths.size()])
	_check(not _world._walkways.route(house.exit_global(), gate, 40.0, 40.0).is_empty(), "The footpaths now lead from the door to the playground over the street")
	var zebra: Vector2 = _world._walkways.crossings.roads[0].point if not _world._walkways.crossings.roads.is_empty() else Vector2.INF
	_tool(Action.CAR)
	_mouse(true, _screen(Vector2(260, 363)))
	_mouse(false, _screen(Vector2(260, 363)))
	_check(not _world._cars.is_empty(), "A car stands on the street")
	var child = _new_figure(house.door_global())
	var crossed := false
	var on_playground := false
	var occupied := false
	var run_over := false
	var braked := false
	var probe_placed := false
	for i in 300:
		await _simulate(0.5)
		if child.global_position.distance_to(zebra) < 30.0: crossed = true
		if not _world._walkways.occupied_road_crossings().is_empty():
			occupied = true
			# A second car sets off just before the stripes while the child stands on them.
			if not probe_placed:
				probe_placed = true
				_world._place_car(Vector2(zebra.x - 70.0, 363))
			for car in _world._cars:
				if absf(car.position.x - zebra.x) < 12.0 and absf(car.speed) > 20.0: run_over = true
				if car.position.x < zebra.x - 12.0 and car.position.x > zebra.x - 90.0 and absf(car.speed) < 2.0: braked = true
		if child.get_parent() == park:
			on_playground = true
			break
	_check(crossed and on_playground, "The child walks from the door over the crossing to the playground (%s, %s)" % [str(crossed), str(on_playground)])
	_check(occupied and not run_over, "No car races over the stripes while the child is on the crossing (occupied %s)" % str(occupied))
	_check(braked, "A car before the stripes stops while the child is on the crossing")
	steps.append("Dítě od domku přes přechod na hřiště: přešlo=%s, dorazilo=%s, auto nepřejelo zebru=%s" % [str(crossed), str(on_playground), str(not run_over)])
	# Undo steps back over the car and the crossing alike.
	for i in 6:
		if _world._history.size() <= history: break
		_world._toolbar.activate(Action.UNDO)
		await process_frame
	_check(_world._walkways.crossings.roads.is_empty() and _world._walkways.paths.size() == walks_before, "Undo takes the tapped crossing away")
	steps.append("Zpět odebralo přechod")
	_story_end(story, steps)


## The distance of a point from a path.
func _distance_to_path(point: Vector2, path: PackedVector2Array) -> float:
	var best := INF
	for i in path.size() - 1: best = minf(best, point.distance_to(Geometry2D.get_closest_point_to_segment(point, path[i], path[i + 1])))
	return best


## A stream crosses the street. The road and its footpath cross it on bridges, and the footpath gets a footbridge over the
## water. A house stands on one bank and a playground on the other: the figure walks over the footbridge to the playground.
func _aids_stream_footbridge() -> void:
	await _fresh()
	var story := _story_begin("aids_stream_footbridge")
	var steps: Array = []
	_tool(Action.STREAM)
	_stroke([Vector2(640, 130), Vector2(640, 600)])
	_check(not _world._streams.paths.is_empty(), "A stream runs across the map")
	var street: Dictionary = await _street([Vector2(300, 350), Vector2(1250, 350)], Vector2(430, 470), Vector2(1030, 470))
	var bridges: Array = _world._walkways.crossings.bridges
	_check(street.laid >= 1, "The road lays a footpath beside it (%d)" % street.laid)
	_check(not bridges.is_empty(), "The footpath crosses the stream on an automatic footbridge (%d)" % bridges.size())
	_check(street.house != null and street.park != null, "A house and a playground stand on the two banks")
	_check(street.house_walks == 1 and street.park_walks == 1, "Each of them lays its own footpath at the entrance")
	steps.append("Potok přes plochu; silnice s chodníkem přes potok: %d úsek(y), %d lávka(y)" % [street.laid, bridges.size()])
	var house = street.house
	var park = street.park
	var child = _new_figure(house.door_global())
	_check(child.wish == "playground", "The figure at the door on the west bank wishes for the playground (%s)" % child.wish)
	var crossed := false
	var wet_walk := false
	var reached := false
	for i in 240:
		await _simulate(0.5)
		var at: Vector2 = child.global_position
		if child.is_moving():
			if at.x > 660.0: crossed = true
			if _world._streams.near_stream(at, 0.0) and Crossings.footbridge_height(bridges, at) < 0.0: wet_walk = true
		if child.get_parent() == park and not child.play_slot.is_empty():
			reached = true
			break
	_check(crossed, "The figure walks east across the stream")
	_check(not wet_walk, "The figure never walks through the water, only over the footbridge")
	_check(reached, "The figure crosses the footbridge and starts playing in the playground")
	steps.append("Postavička z domu přes lávku až na hřiště: přešla=%s, mimo lávku ve vodě=%s" % [str(crossed), str(wet_walk)])
	_story_end(story, steps)


## A road is built with no footpath; later the child rides it with the footpath aid on both sides. Only the footpaths are added,
## the road stays, and a house and a playground beside them are reached on foot, the figure walking along the new footpaths.
func _aids_existing_road_sidewalk() -> void:
	await _fresh()
	var story := _story_begin("aids_existing_road_sidewalk")
	var steps: Array = []
	var road := [Vector2(300, 350), Vector2(1250, 350)]
	_tool(Action.ROAD)
	await _sidewalk_set(0)
	_stroke(road)
	_check(_world._roads.paths.size() == 1 and _world._walkways.paths.is_empty(), "The road is built with no footpath beside it")
	steps.append("Silnice bez chodníku")
	var roads_before: Array = _world._roads.paths.duplicate(true)
	await _sidewalk_set(2)
	_tool(Action.ROAD)
	var laid: int = await _ride_laid(road)
	_check(laid == 2, "Riding the existing road with the footpath aid on both sides lays two footpaths (%d)" % laid)
	_check(_world._roads.paths == roads_before, "The road itself is unchanged by the footpaths laid along it")
	steps.append("Projetí existující silnice s chodníky na obou stranách: %d chodníky, silnice beze změny" % laid)
	var house: Dictionary = await _place_with_magnet(Action.COTTAGE, Vector2(430, 470))
	var park: Dictionary = await _place_with_magnet(Action.PLAYGROUND, Vector2(1030, 470))
	_check(house.feature != null and park.feature != null, "A house and a playground stand beside the new footpaths")
	var child = _new_figure(house.feature.door_global())
	_check(child.wish == "playground", "The figure at the door wishes for the playground (%s)" % child.wish)
	var reached := false
	for i in 240:
		await _simulate(0.5)
		if child.get_parent() == park.feature and not child.play_slot.is_empty():
			reached = true
			break
	_check(reached, "The figure walks out along the footpaths laid beside the existing road and starts playing")
	steps.append("Postavička z domu po dodatečných chodnících na hřiště: dosáhla=%s" % str(reached))
	_story_end(story, steps)


## Rides `points` as a stroke with the current footpath aid and returns how many footpaths the ride laid.
func _ride_laid(points: Array) -> int:
	var before: int = _world._walkways.paths.size()
	_stroke(points)
	return _world._walkways.paths.size() - before


## The child builds a street with a house and a playground: the figure walks out along the footpaths, plays, wishes for home
## and walks back to go inside.
func _aids_child_playground_return() -> void:
	await _fresh()
	var story := _story_begin("aids_child_playground_return")
	var steps: Array = []
	var street: Dictionary = await _street([Vector2(200, 350), Vector2(1100, 350)], Vector2(430, 470), Vector2(860, 470))
	_check(street.laid >= 1 and street.house_walks == 1 and street.park_walks == 1, "The street lays its footpaths beside the road and at both entrances")
	var house = street.house
	var park = street.park
	var child = _new_figure(house.door_global())
	_check(child.wish == "playground", "The child at the door wishes for the playground (%s)" % child.wish)
	var on_park := false
	var out_off_way := false
	for i in 160:
		await _simulate(0.5)
		var at: Vector2 = child.global_position
		if child.is_moving() and not _in_approach(at, house, park) and not _on_way(at): out_off_way = true
		if child.get_parent() == park and not child.play_slot.is_empty():
			on_park = true
			break
	_check(on_park, "The child walks out along the footpaths to the playground and plays")
	_check(not out_off_way, "The way out keeps to the footpaths")
	var home_wish := false
	for i in 240:
		await _simulate(0.5)
		if child.wish == "house":
			home_wish = true
			break
	_check(home_wish and child.play_time >= 30.0, "After playing the child wishes for home (%.0f s of play)" % child.play_time)
	var inside := false
	var back_off_way := false
	for i in 240:
		await _simulate(0.5)
		var at: Vector2 = child.global_position
		if child.is_moving() and not _in_approach(at, house, park) and not _on_way(at): back_off_way = true
		if child.inside():
			inside = true
			break
	_check(inside and child.get_parent() == house, "The child walks back along the footpaths and goes inside its house")
	_check(not back_off_way, "The way home keeps to the footpaths")
	steps.append("Dům → chodníčky → hřiště, hra %.0f s, přání domů, návrat a vstup dovnitř: %s" % [child.play_time, str(inside)])
	_story_end(story, steps)


## The child changes the infrastructure while the figure walks: the footpath is erased, undone, and the house is carried
## by Hand. The figure is never lost and never walks for good.
func _aids_midwalk_infra_move() -> void:
	await _fresh()
	var story := _story_begin("aids_midwalk_infra_move")
	var steps: Array = []
	var street: Dictionary = await _street([Vector2(200, 350), Vector2(1100, 350)], Vector2(430, 470), Vector2(860, 470))
	var house = street.house
	var park = street.park
	var child = _new_figure(house.door_global())
	var walking := false
	for i in 40:
		await _simulate(0.5)
		if child.is_moving():
			walking = true
			break
	_check(walking, "The figure is walking to the playground")
	# The child erases the footpath between the figure and the playground, with the eraser tool, while it walks.
	var cut := Vector2(lerpf(child.global_position.x, park.global_position.x, 0.5), 390.0)
	var points_before := _walkway_points()
	_tool(Action.WALKWAY_ERASE)
	_stroke([Vector2(cut.x, 360), Vector2(cut.x, 420)])
	_check(_walkway_points() < points_before, "Erasing removes part of the footpath during the walk")
	_check(child in _figures() and child.get_parent() != null, "The figure is not lost when its footpath is erased")
	# Its reroute leaves the footpath at the gap's edge and reaches the playground through its gate over the
	# yard, instead of walking on along the erased course or cutting through the fence. The diagonal to the
	# gate crosses the erased course once, briefly; walking on along it would stay in the band sample after sample.
	var gate_at: Vector2 = park.to_global(Vector2(0, 115.0))
	var through_gate := false
	var crossed_gap := false
	var along_gap := 0
	for i in 16:
		await _simulate(0.5)
		var at: Vector2 = child.global_position
		if at.distance_to(gate_at) <= 30.0: through_gate = true
		if at.x > cut.x and absf(at.y - 400.0) <= 8.0:
			along_gap += 1
			if along_gap >= 3: crossed_gap = true
		else:
			along_gap = 0
	_check(not crossed_gap, "A figure whose footpath is erased under it does not walk on along the erased gap")
	_check(child in _figures() and child.get_parent() != null, "The figure is still in the world after the erase")
	steps.append("Chodník pod postavičkou smazán Gumou za chůze: postavička mezeru nepřešla=%s" % str(not crossed_gap))
	var on_park := false
	for i in 160:
		await _simulate(0.5)
		if child.global_position.distance_to(gate_at) <= 30.0: through_gate = true
		if child.get_parent() == park and not child.play_slot.is_empty():
			on_park = true
			break
	_check(on_park, "The figure goes on around the erased gap to the playground")
	_check(through_gate, "After the erase the figure reaches the playground through its gate")
	steps.append("Postavička po smazání dál k hřišti: dorazila=%s" % str(on_park))
	if not on_park:
		_story_end(story, steps)
		return
	# The child lays the footpath across the gap again with a new stroke (Undo would also undo the figure's own steps).
	_tool(Action.WALKWAY)
	_stroke([Vector2(cut.x - 90.0, 400.0), Vector2(cut.x + 90.0, 400.0)])
	_check(not _world._walkways.route(Vector2(cut.x - 60.0, 400.0), Vector2(cut.x + 60.0, 400.0), 8.0, 8.0).is_empty(), "The footpath joins both sides of the erased gap again")
	steps.append("Chodník přes místo mezery položen znovu tahem")
	# Back home: the child carries the house by Hand while the figure walks to it.
	var home_wish := false
	for i in 240:
		await _simulate(0.5)
		if child.wish == "house":
			home_wish = true
			break
	_check(home_wish, "The figure wishes for home after playing")
	var house_before: Vector2 = house.position
	_tool(Action.HAND)
	await _simulate(1.0)
	_stroke([house.position, house.position + Vector2(80, 0)])
	await _simulate(1.0)
	_check(_world._features.has(house), "The house is still in the world after the Hand move")
	_check(house.position.distance_to(house_before) > 60.0, "The Hand carries the house along the footpath (%.0f px)" % house.position.distance_to(house_before))
	_check(not BuildingAids.own_entrance_paths(_world, house).is_empty(), "The moved house has a footpath at its new entrance")
	var home := false
	for i in 300:
		await _simulate(0.5)
		if child.inside():
			home = true
			break
	_check(home and child.get_parent() == house, "The figure walks home to the moved house")
	steps.append("Ruka přesunula dům za chůze domů: postavička vešla do posunutého domu=%s" % str(home))
	_story_end(story, steps)


## Undo and Redo of a road with its footpaths is one step each, while the figure walks; then the world is saved and
## loaded mid-walk, and the figure goes on.
func _aids_undo_save_story() -> void:
	await _fresh()
	var story := _story_begin("aids_undo_save_story")
	var steps: Array = []
	var street: Dictionary = await _street([Vector2(200, 350), Vector2(1100, 350)], Vector2(430, 470), Vector2(860, 470))
	var house = street.house
	var park = street.park
	var child = _new_figure(house.door_global())
	var walking := false
	for i in 40:
		await _simulate(0.5)
		if child.is_moving():
			walking = true
			break
	_check(walking, "The figure is walking to the playground")
	# A second road with its footpath is laid while the figure walks.
	var roads_before: int = _world._roads.paths.size()
	var walks_before: int = _world._walkways.paths.size()
	var added: int = await _lay_street([Vector2(300, 200), Vector2(900, 200)], 1)
	_check(added >= 1 and _world._roads.paths.size() == roads_before + 1, "A second road lays its footpath with it (%d)" % added)
	await _simulate(2.0)
	_control_tap(Action.UNDO, true)
	await process_frame
	_check(_world._roads.paths.size() == roads_before and _world._walkways.paths.size() == walks_before, "Undo removes the road and its footpath together")
	_check(not BuildingAids.own_entrance_paths(_world, house).is_empty(), "The house has a footpath at its door after Undo")
	await _simulate(2.0)
	_control_tap(Action.REDO, true)
	await process_frame
	_check(_world._roads.paths.size() == roads_before + 1 and _world._walkways.paths.size() == walks_before + added, "Redo restores the road and its footpath together")
	steps.append("Silnice s chodníkem za chůze: Zpět odstranil silnici i chodník, Znovu je vrátil spolu (%d úsek)" % added)
	# Save while the figure walks, load into a fresh world, and go on.
	await _simulate(4.0)
	var saved_roads: int = _world._roads.paths.size()
	var saved_walks: int = _world._walkways.paths.size()
	var saved_figures: int = _figures().size()
	var data := Main.WorldStore.capture(_world)
	_check(Main.WorldStore.validate(data), "A world saved while the figure walks is valid")
	await _fresh()
	Main.WorldStore.restore(_world, data)
	await process_frame
	_check(_world._roads.paths.size() == saved_roads and _world._walkways.paths.size() == saved_walks, "The footpath network and the roads come back after loading")
	_check(_figures().size() == saved_figures, "The same figures come back after loading (%d of %d)" % [_figures().size(), saved_figures])
	# The goal of a walk survives the save (world_store restores it and resumes the walkers), so the figure goes on.
	var resumed = _figures()[0]
	_check(resumed.get_parent() != null and (resumed.visible or resumed.inside()), "After loading the figure is in the world and visible")
	var arrived := false
	for i in 300:
		await _simulate(0.5)
		if resumed.inside() or resumed.play_slot != "":
			arrived = true
			break
	_check(resumed.get_parent() != null and (resumed.visible or resumed.inside()), "The figure is still in the world after its walk")
	_check(arrived and not resumed.is_moving(), "After loading the figure goes on to its goal and does not walk for good")
	steps.append("Uložení a načtení za chůze: síť i postavička zůstaly, pokračování dorazila=%s" % str(arrived))
	_story_end(story, steps)

## A long run: the walks, the crates and the figures do not pile up.
func _soak() -> void:
	var story: Dictionary = await _yard_story("soak")
	var person = story.person
	for round in 6:
		await _simulate(120.0)
		if person.inside(): story.house.release_resident()
	_check(_figures().size() == 1, "The figure survives a long run")
	_check(_world._walks._walkers.size() <= 1, "Walks do not pile up (%d)" % _world._walks._walkers.size())
	_check(_world._takers._lying.size() <= 1 and _world._takers._busy_figures.size() <= 1, "The takers keep no old records")


# --- The living world -------------------------------------------------------

## Drives the world by fixed steps and watches the figures.
func _simulate(seconds: float) -> void:
	_spent += seconds
	_pause_engine()
	var steps := int(round(seconds / STEP))
	for i in steps:
		_world._process(STEP)
		for train in _world._trains: train._process(STEP)
		for boat in _world._boats: boat._process(STEP)
		for feature in _world._features:
			if feature.has_method("_process"): feature._process(STEP)
		_world._traffic.step(STEP, _world._traffic.FINE_STEP)
		_world._helpers._process(STEP)
		_world._walks._process(STEP)
		_world._takers._process(STEP)
		_world._invitations._process(STEP)
		Support.advance_animations(self, STEP)
		_watch(STEP)
	_resume_engine()


## The engine must not drive the same world a second time while it is stepped here.
func _pause_engine() -> void:
	_world.set_process(false)
	_world._traffic.set_process(false)
	_world._helpers.set_process(false)
	_world._walks.set_process(false)
	_world._takers.set_process(false)
	_world._invitations.set_process(false)
	for train in _world._trains: train.set_process(false)
	for boat in _world._boats: boat.set_process(false)
	for feature in _world._features: feature.set_process(false)


func _resume_engine() -> void:
	_world.set_process(true)
	_world._traffic.set_process(true)
	_world._helpers.set_process(true)
	_world._walks.set_process(true)
	_world._takers.set_process(true)
	_world._invitations.set_process(true)
	for train in _world._trains: train.set_process(true)
	for boat in _world._boats: boat.set_process(true)
	for feature in _world._features: feature.set_process(true)


## Where a figure is and what it is waiting for.
func _place_of(item) -> String:
	var parent = item.get_parent()
	if parent == null: return "nowhere"
	if parent is Main.Train.Car: return "wagon"
	if parent is Main.RoadCar.Seat: return "seat"
	if "load_item" in parent: return "vehicle"
	if parent.has_method("platform_hit_test"): return "platform"
	if parent.has_method("slot_pose"): return "yard"
	if parent.has_method("is_house") and parent.is_house(): return "house"
	return "ground"


## The goal a figure waits for, as a readable name.
func _goal_of(item) -> String:
	if not is_instance_valid(item.trip_to): return ""
	return "%s:%d" % [_place_of(item.trip_to), item.trip_to.get_instance_id()]


## Watches every figure and reports a story that does not move on.
func _watch(delta: float) -> void:
	_clock += delta
	var alive := {}
	for item in _world._cargo:
		if item.character_kind.is_empty(): continue
		var id: int = item.get_instance_id()
		alive[id] = true
		var rec: Dictionary = _tracked.get(id, {})
		if rec.is_empty():
			rec = {"since": _clock, "walking": 0.0, "goal": "", "served_stop": 0.0, "served_aboard": 0.0, "aboard": "", "place": "", "idle": 0.0, "arrived": false}
			_tracked[id] = rec
		var place := _place_of(item)
		var goal := _goal_of(item)
		if item.arrived: rec.arrived = true
		# A figure that walks for a long time never arrives.
		if item.is_moving():
			rec.walking += delta
			if rec.walking > WALK_LIMIT:
				_finding("stuck_walk", "A figure walks for more than %.0f s without arriving" % WALK_LIMIT, {"place": place, "goal": goal})
		else:
			rec.walking = 0.0
		# A wish a footpath leads to, which the figure never follows.
		if item.wish in ["playground", "garden", "house"] and not item.is_moving():
			if _path_leads(item):
				rec.idle += delta
				if rec.idle > 12.0:
					_finding("wish_ignored", "A footpath leads to the place the figure wishes for, but it stays", {"wish": item.wish, "place": place})
					rec.idle = 0.0
			else:
				rec.idle = 0.0
		else:
			rec.idle = 0.0
		# A figure that waits at a platform while its train comes and goes.
		if place == "platform" and goal != "":
			if rec.goal != goal:
				rec.goal = goal
				rec.served_stop = 0.0
			var at_platform := false
			for train in _world._trains:
				if train._waiting_station != item.get_parent() or not train.stopped: continue
				if not (item.trip_to in train._stations): continue
				# A figure that just got off here waits for the next train.
				if _just_arrived(item, train): continue
				at_platform = true
				rec.served_stop = _clock
			if not at_platform and rec.served_stop > 0.0:
				# The train left: the figure is still waiting on the platform.
				if _clock - rec.served_stop > 4.0 and rec.aboard == "":
					_finding("missed_boarding", "The train left without the waiting figure", {"goal": goal, "place": place, "arrived": item.arrived})
				rec.served_stop = 0.0
		else:
			rec.goal = goal
			rec.served_stop = 0.0
		# A passenger that could not get off where it wanted to.
		if place == "wagon" or place == "seat":
			if rec.aboard != goal:
				rec.aboard = goal
				rec.served_aboard = 0.0
			if goal != "":
				for train in _world._trains:
					if not _rides(item, train): continue
					if train._waiting_station != null and item.trip_to == train._waiting_station:
						rec.served_aboard = _clock
						if _clock - rec.served_aboard > ARRIVAL_LIMIT:
							_finding("stuck_passenger", "The passenger is at its goal but cannot get off", {"goal": goal})
							rec.served_aboard = _clock
					elif rec.served_aboard > 0.0 and _clock - rec.served_aboard > 4.0:
						_finding("stuck_passenger", "The train left the goal with the passenger still aboard", {"goal": goal})
						rec.served_aboard = 0.0
		else:
			rec.aboard = ""
			rec.served_aboard = 0.0
	# Figures that vanished from the world.
	for id in _tracked.keys():
		if alive.has(id): continue
		_finding("lost_figure", "A figure is no longer part of the world", {})
		_tracked.erase(id)
	# A visit that keeps the train waiting for good.
	if not _world._helpers._visits.is_empty():
		var held: bool = _world._helpers._visits.any(func(visit): return visit.held)
		if held and _clock - _visit_since() > VISIT_LIMIT:
			_finding("stuck_visit", "A train keeps a visit open and never lets go", {})
	else:
		_visit_mark = _clock
	# Crates of harvest that nobody takes.
	for crate in _world._cargo:
		if crate.produce.is_empty() or crate.character_kind.is_empty(): continue
		var id: int = crate.get_instance_id()
		var record: Dictionary = _crates.get(id, {})
		if record.is_empty():
			record = {"since": _clock, "place": _place_of(crate)}
			_crates[id] = record
			continue
		if record.place != "platform": continue
		var near := false
		for item in _world._cargo:
			if item.character_kind.is_empty() or item.get_parent() != crate.get_parent(): continue
			if item.position.distance_to(crate.position) <= 190.0: near = true
		if near and _clock - record.since > CRATE_LIMIT:
			_finding("crate_unclaimed", "A crate of harvest lies on the platform and nobody takes it", {"place": record.place})
			record.since = _clock
	# Two figures on the same place stand in each other's way.
	var together := false
	var figures: Array = []
	for item in _world._cargo:
		if item.character_kind.is_empty() or not item.visible: continue
		figures.append(item)
	for i in figures.size():
		for j in range(i + 1, figures.size()):
			var a = figures[i]
			var b = figures[j]
			if a.get_parent() == null or a.get_parent() != b.get_parent(): continue
			# Two figures walking together may pass close; only standing still counts.
			if a.is_moving() or b.is_moving(): continue
			if a.position.distance_to(b.position) < 10.0: together = true
	if together:
		_overlap += delta
		if _overlap > OVERLAP_LIMIT:
			_finding("overlap", "Two figures stand in the same place", {})
			_overlap = 0.0
	else:
		_overlap = 0.0


var _visit_mark := 0.0


func _visit_since() -> float:
	return _visit_mark


## Whether the figure got off this train at this platform just now.
func _just_arrived(item, train) -> bool:
	for visit in _world._helpers._visits:
		if visit.station == item.get_parent() and visit.train == train and item.helper_visit == visit.id: return true
	return false


## Whether the figure rides in this train.
func _rides(item, train) -> bool:
	for car in train.cars:
		if car.load_item == item: return true
	if "seats" in train:
		for seat in train.seats:
			if seat.load_item == item: return true
	return false


## Whether a footpath leads from where the figure stands to the place it wishes for.
func _path_leads(item) -> bool:
	var walks = _world._walks
	for spot in walks._goals(item):
		var route: PackedVector2Array = _world._walkways.route(item.global_position, spot.point, walks.REACH_APPROACH, walks._reach_goal(spot), walks._approach_clear.bind(item, instance_from_id(spot.feature)))
		if not route.is_empty(): return true
	return false


# --- Bookkeeping ------------------------------------------------------------

func _finding(code: String, detail: String, extra: Dictionary) -> void:
	if _seen.has(code): return
	_seen[code] = true
	_failures += 1
	var record := {"scenario": _scenario, "code": code, "detail": detail}
	for key in extra: record[key] = extra[key]
	_report.findings.append(record)
	print("FINDING ", JSON.stringify(record))


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error(label)


## Prints what the figures and the vehicles are doing, to see where a story stops.
func _dump(label: String) -> void:
	print("-- ", label, " (", int(_clock), " s)")
	for item in _world._cargo:
		if item.character_kind.is_empty(): continue
		var parent = item.get_parent()
		print("   figure ", item.character_kind, " at ", _place_of(item), " parent=", parent.get_instance_id() if parent != null else 0, " wish=", item.wish, " goal=", _goal_of(item), " arrived=", item.arrived, " slot=", item.play_slot)
	for train in _world._trains:
		print("   train stopped=", train.stopped, " waiting=", train._waiting_station, " holds=", train._loading_holds, " visits=", _world._helpers._visits.size())
	for car in _world._cars:
		print("   ", car.kind, " stop=", car.waiting_stop, " dwell=", car.dwell_remaining, " speed=", car.speed, " road=", car.road, " holds=", car.loading_holds)


func _write(name: String, data) -> void:
	var file := FileAccess.open(_output.path_join(name), FileAccess.WRITE)
	if file == null: return
	file.store_string(JSON.stringify(data, "\t", true, true))


func _fresh() -> void:
	# The sound of a reaction must be released before the world goes away.
	if is_instance_valid(_world):
		for player in _world.find_children("*", "AudioStreamPlayer", true, false):
			player.stop()
			player.stream = null
		await create_timer(0.1).timeout
	_world = await Support.fresh_world(self, _world, true, true)
	_tracked.clear()
	_crates.clear()
	_clock = 0.0
	_visit_mark = 0.0


func _tool(action: int) -> void:
	_world._toolbar.activate(action)


func _stroke(points: Array) -> void:
	_mouse(true, _screen(points[0]))
	for point in points.slice(1):
		var event := InputEventMouseMotion.new()
		event.position = _screen(point)
		root.push_input(event, true)
	_mouse(false, _screen(points[-1]))


func _screen(point: Vector2) -> Vector2:
	return _world.get_canvas_transform() * point


func _mouse(pressed: bool, point: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = point
	root.push_input(event, true)


func _control_tap(action: int, touch := false) -> void:
	var point: Vector2 = _world._toolbar._buttons[action].get_global_rect().get_center()
	for pressed in [true, false]:
		var event: InputEvent = InputEventScreenTouch.new() if touch else InputEventMouseButton.new()
		if touch: event.index = 0
		else: event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.pressed = pressed
		root.push_input(event, true)
