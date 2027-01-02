extends RefCounted
## Figures visiting the observatory (scripts/tower_gazing.gd): called by play_world.
const Main := preload("res://scripts/main.gd")
const Action := Main.Toolbar.Action
const Support := preload("res://tests/test_support.gd")
const Gazing := preload("res://scripts/tower_gazing.gd")
const Art := preload("res://scripts/observatory_art.gd")
const AT := Vector2(700, 300)


static func run(t) -> void:
	await _no_observatory(t)
	await _whole_visit(t)
	await _spots(t)
	await _rotated(t)
	await _child_in_charge(t)
	await _save_and_load(t)


## A world with a tower at `AT`, a footpath from its door to the left, and figures along it.
static func _world_with_tower(t, people := 1):
	await t._fresh()
	var world = t._world
	t._tool(Action.OBSERVATORY)
	t._stroke([AT])
	var tower = world._features.filter(func(feature): return feature.kind == "observatory")[0]
	var door: Vector2 = tower.door_global()
	world._walkways.paths.clear()
	world._walkways.paths.append(PackedVector2Array([Vector2(250, door.y + 40), Vector2(door.x, door.y + 40), door]))
	world._walkways.refresh()
	for i in people:
		t._walker_at(Vector2(300 + 60 * i, door.y + 40))
	if world._toolbar.picker_open(): t._tap_world(Vector2(1100, 600))
	world._select_tool(Action.HAND)
	return [world, tower]


## Makes the next visit due and lets the walks decide once.
static func _send(world) -> void:
	world._walks.gazing._due = 0.0001
	world._walks.gazing.tick(0.5)


## Walks everybody to the end of the route and lets the visits notice.
static func _walk_out(t, world) -> void:
	for i in 120:
		Support.advance_animations(t, 0.5)
	world._walks.gazing.step(0.0)


static func _at_spot(person, tower) -> String:
	for slot in Gazing.SPOTS:
		if person.global_position.distance_to(tower.to_global(Gazing.SPOTS[slot])) < 1.0: return slot
	return ""


static func _no_observatory(t) -> void:
	await t._fresh()
	var world = t._world
	world._walkways.paths.append(PackedVector2Array([Vector2(250, 400), Vector2(800, 400)]))
	world._walkways.refresh()
	var person = t._walker_at(Vector2(300, 400))
	var gazing = world._walks.gazing
	var state: int = gazing._rng.state
	world._walks.set_process(false)
	t._walk_clock(world._walks, 600.0)
	t._check(not person.is_moving() and person.walk_goal.is_empty() and gazing._visits.is_empty(), "Without an observatory nobody is sent anywhere")
	t._check(gazing._rng.state == state and gazing._due < 0.0, "Without an observatory the visits draw no random number and keep no time")


static func _whole_visit(t) -> void:
	var setup: Array = await _world_with_tower(t)
	var world = setup[0]
	var tower = setup[1]
	var person = world._cargo[0]
	var gazing = world._walks.gazing
	var history: int = world._history.size()
	world._set_day_phase("evening")
	history = world._history.size()
	world._refresh_wishes()
	Engine.time_scale = 8.0
	for i in 600:
		await t.process_frame
		if gazing._due >= 0.0: break
	t._check(gazing._due > 0.0, "With an observatory the wait for a visit runs in the frame loop")
	gazing._due = 0.01
	for i in 2000:
		await t.process_frame
		if not person.walk_goal.is_empty(): break
	t._check(person.walk_goal.get("node") == tower and person.is_moving() and person.wish.is_empty(), "By itself a figure sets off for the observatory, without a bubble")
	for i in 4000:
		await t.process_frame
		if not gazing._visits.is_empty() and gazing._visits[0].faced: break
	var slot := _at_spot(person, tower)
	t._check(not slot.is_empty() and gazing._visits.size() == 1 and person.get_parent() == world._cargo_layer, "It arrives at a spot beside the step and stays")
	if gazing._visits.is_empty():
		Engine.time_scale = 1.0
		return
	var length: float = gazing._visits[0].left
	t._check(length > 14.0 and length <= Gazing.LOOK_MAX, "The look lasts between 15 and 30 seconds (%.1f)" % length)
	var heading := angle_difference(person.walk_heading(), (tower.to_global(Art.GROUND_CENTER) - person.global_position).angle())
	t._check(absf(heading) < 0.01, "It stands facing the tower")
	var stood := 0.0
	var disturbed := false
	while not gazing._visits.is_empty() and stood < 60.0:
		await t.process_frame
		stood += t.root.get_process_delta_time()
		if not gazing._visits.is_empty() and (not person.wish.is_empty() or person.is_moving()): disturbed = true
	t._check(not disturbed, "While looking up it neither wishes nor walks")
	t._check(stood > length - 2.0 and stood < length + 2.0, "The visit ends after its time (%.1f of %.1f s)" % [stood, length])
	t._check(tower.dome_wanted == 0.0 and tower.dome_open == 0.0, "A visit leaves the dome shut")
	t._check(world._history.size() == history, "A walk to the observatory and back is no undo step")
	# It goes on with its day: with a house along the footpath it wishes and walks again.
	gazing._due = 100.0
	t._tool(Action.COTTAGE)
	t._stroke([Vector2(380, 180)])
	var house = world._features.filter(func(feature): return feature.is_house())[0]
	world._walkways.paths.append(PackedVector2Array([house.door_global(), Vector2(house.door_global().x, tower.door_global().y + 40)]))
	world._walkways.refresh()
	for i in 4000:
		await t.process_frame
		if person.inside(): break
	t._check(person.inside(), "After the visit it goes on like after any walk")
	Engine.time_scale = 1.0


static func _spots(t) -> void:
	var setup: Array = await _world_with_tower(t, 3)
	var world = setup[0]
	var tower = setup[1]
	world._walks.set_process(false)
	_send(world)
	_send(world)
	var walking: Array = world._cargo.filter(func(item): return item.walk_goal.get("node") == tower)
	t._check(walking.size() == 2 and walking[0].walk_goal.slot != walking[1].walk_goal.slot, "Two visitors head for two different spots")
	_send(world)
	t._check(world._cargo.filter(func(item): return item.walk_goal.get("node") == tower).size() == 2, "A third figure has no spot and stays")
	_walk_out(t, world)
	t._check(walking.size() == 2 and walking.all(func(item): return not _at_spot(item, tower).is_empty()) and _at_spot(walking[0], tower) != _at_spot(walking[1], tower), "Both stand on their own spot")
	_send(world)
	t._check(world._cargo.all(func(item): return not item.is_moving()), "Standing visitors keep their spots")
	var door: Vector2 = tower.door_local()
	for slot in Gazing.SPOTS:
		var local: Vector2 = Gazing.SPOTS[slot]
		t._check(absf(local.x) > 19.0 + 8.0 and local.distance_to(door) > 24.0 and not tower.BOUNDS.has_point(local), "The spot %s leaves the step and the door free" % slot)
	# No way to the tower: nobody sets off.
	setup = await _world_with_tower(t)
	world = setup[0]
	world._walks.set_process(false)
	world._walkways.paths.clear()
	world._walkways.paths.append(PackedVector2Array([Vector2(150, 650), Vector2(400, 650)]))
	world._walkways.refresh()
	world._cargo[0].place(world._cargo_layer, Vector2(200, 650), false)
	_send(world)
	t._check(not world._cargo[0].is_moving() and world._cargo[0].walk_goal.is_empty(), "An unreachable observatory gets no visitor")
	t._check(world._walks.gazing._due > 0.0 and world._walks.gazing._due <= Gazing.RETRY_WAIT / Gazing.WAIT_DARK, "Failing to reach it waits a little before the next try")
	# By day the wait runs several times slower than in the evening.
	var gazing = world._walks.gazing
	world._set_day_phase("day")
	gazing._due = 1.0
	gazing.tick(Gazing.WAIT_LIGHT * 0.1)
	t._check(absf(gazing._due - 0.9) < 0.001, "By day the wait runs slowly")
	world._set_day_phase("night")
	gazing._due = 1.0
	gazing.tick(Gazing.WAIT_DARK * 0.5)
	t._check(absf(gazing._due - 0.5) < 0.001, "At night a visit comes much sooner")


static func _rotated(t) -> void:
	for quarter in 4:
		var setup: Array = await _world_with_tower(t, 2)
		var world = setup[0]
		var tower = setup[1]
		world._walks.set_process(false)
		tower.rotation = quarter * PI * 0.5
		var door: Vector2 = tower.door_global()
		var outward: Vector2 = (door - tower.global_position).normalized()
		var lane: Vector2 = door + outward * 40.0
		world._walkways.paths.clear()
		world._walkways.paths.append(PackedVector2Array([Vector2(250, 520), Vector2(520, lane.y), lane, door]) if quarter != 2 else PackedVector2Array([Vector2(250, 160), Vector2(lane.x - 150, lane.y), lane, door]))
		world._walkways.refresh()
		var start: Vector2 = world._walkways.paths[0][0]
		world._cargo[0].place(world._cargo_layer, start, false)
		world._cargo[1].place(world._cargo_layer, start + Vector2(30, 0), false)
		_send(world)
		_send(world)
		_walk_out(t, world)
		var slots: Array = world._cargo.map(func(item): return _at_spot(item, tower))
		t._check("look_left" in slots and "look_right" in slots, "Both spots are reached with the tower turned %d°" % (quarter * 90))
		for item in world._cargo:
			t._check(not tower.BOUNDS.has_point(tower.to_local(item.global_position)) and item.global_position.distance_to(door) > 24.0, "A visitor of the turned tower stands clear of it and its door")


static func _child_in_charge(t) -> void:
	# Lifting the walking figure, then the standing one.
	var setup: Array = await _world_with_tower(t, 2)
	var world = setup[0]
	var tower = setup[1]
	var gazing = world._walks.gazing
	world._walks.set_process(false)
	var person = world._cargo[0]
	world._cargo[1].hide()
	_send(world)
	Support.advance_animations(t, 0.5)
	t._stroke([person.global_position, Vector2(250, 600)])
	Support.settle_animations(t)
	t._check(person.walk_goal.is_empty() and not gazing.holds(person), "A walking visitor picked up forgets the visit")
	person.place(world._cargo_layer, Vector2(300, tower.door_global().y + 40), false)
	_send(world)
	_walk_out(t, world)
	var slot := _at_spot(person, tower)
	t._check(gazing._visits.size() == 1 and not slot.is_empty(), "The figure is looking up")
	t._stroke([person.global_position, Vector2(250, 600)])
	Support.settle_animations(t)
	gazing.step(0.1)
	t._check(gazing._visits.is_empty() and not gazing.spot(tower, slot, world._cargo[1]).is_empty(), "Picking the visitor up ends the visit and frees the spot")

	# Pause holds both the walk and the look.
	person.place(world._cargo_layer, Vector2(300, tower.door_global().y + 40), false)
	_send(world)
	world.set_simulation_paused(true)
	var held: Vector2 = person.global_position
	Support.advance_animations(t, 20.0)
	t._check(person.global_position.distance_to(held) < 0.01 and person.walk_goal.get("node") == tower, "Pause holds the walk to the observatory")
	world.set_simulation_paused(false)
	_walk_out(t, world)
	t._check(gazing._visits.size() == 1, "After pause it arrives")
	if gazing._visits.is_empty(): return
	var left: float = gazing._visits[0].left
	world.set_simulation_paused(true)
	gazing.step(100.0)
	t._check(gazing._visits.size() == 1 and gazing._visits[0].left == left, "Pause holds the time of the look")
	world.set_simulation_paused(false)
	gazing.step(1.0)
	t._check(is_equal_approx(gazing._visits[0].left, left - 1.0), "Play lets it run on")

	# Moving and turning the tower ends the visit.
	tower.rotation = PI * 0.5
	gazing.step(0.1)
	t._check(gazing._visits.is_empty(), "Turning the tower ends the visit")
	tower.rotation = 0.0

	# Turned under a walk: the walker goes to the spot's new place.
	person.place(world._cargo_layer, Vector2(300, tower.door_global().y + 40), false)
	_send(world)
	var chosen: String = person.walk_goal.get("slot", "")
	tower.position += Vector2(40, 0)
	world._walkways.paths[0] = PackedVector2Array([Vector2(250, tower.door_global().y + 40), Vector2(tower.door_global().x, tower.door_global().y + 40), tower.door_global()])
	world._walkways.refresh()
	world._walks.reroute_feature(tower)
	_walk_out(t, world)
	t._check(not chosen.is_empty() and _at_spot(person, tower) == chosen and gazing._visits.size() == 1, "A tower moved under a walk is visited where it now stands")
	tower.position -= Vector2(40, 0)
	gazing.step(0.1)
	t._check(gazing._visits.is_empty(), "Moving the tower ends the visit")

	# Erasing it under a walk and under a look; Undo and Redo.
	for looking in [false, true]:
		setup = await _world_with_tower(t)
		world = setup[0]
		tower = setup[1]
		gazing = world._walks.gazing
		world._walks.set_process(false)
		person = world._cargo[0]
		_send(world)
		if looking: _walk_out(t, world)
		else: Support.advance_animations(t, 0.5)
		_trash(t, tower)
		Support.settle_animations(t)
		gazing.step(0.1)
		t._check(not world._features.any(func(feature): return feature.kind == "observatory"), "The observatory is erased")
		t._check(person.walk_goal.is_empty() and not person.is_moving() and not gazing.holds(person) and person.visible, "Erasing the tower leaves an ordinary standing figure (%s)" % ("looking" if looking else "walking"))
		world._undo_last_track()
		Support.settle_animations(t)
		t._check(world._features.any(func(feature): return feature.kind == "observatory") and gazing._visits.is_empty(), "Undo brings the tower back without a stale visit")
		world._redo_last_action()
		Support.settle_animations(t)
		t._check(not world._features.any(func(feature): return feature.kind == "observatory") and gazing._visits.is_empty(), "Redo erases it again")

	# A new world forgets the visit.
	setup = await _world_with_tower(t)
	world = setup[0]
	world._walks.set_process(false)
	_send(world)
	_walk_out(t, world)
	world._reset_world()
	world._walks.gazing.step(0.1)
	world._walks.gazing.tick(0.5)
	t._check(world._walks.gazing._visits.is_empty(), "A new world has no visit left over")


static func _save_and_load(t) -> void:
	for looking in [true, false]:
		var setup: Array = await _world_with_tower(t)
		var world = setup[0]
		var tower = setup[1]
		world._walks.set_process(false)
		_send(world)
		if looking: _walk_out(t, world)
		else: Support.advance_animations(t, 0.5)
		var where: Vector2 = world._cargo[0].global_position
		var data := Main.WorldStore.capture(world)
		t._check(Main.WorldStore.validate(data), "A world with a visitor saves a valid snapshot")
		await t._fresh()
		world = t._world
		world._walks.set_process(false)
		Main.WorldStore.restore(world, data)
		tower = world._features.filter(func(feature): return feature.kind == "observatory")[0]
		var person = world._cargo[0]
		if looking:
			t._check(person.global_position.distance_to(where) < 1.0 and person.walk_goal.is_empty() and world._walks.gazing._visits.is_empty(), "A figure saved during a look loads as an ordinary figure on its spot")
		else:
			t._check(person.walk_goal.get("node") == tower and person.is_moving(), "A figure saved on its way goes on to the observatory")
			_walk_out(t, world)
			t._check(not _at_spot(person, tower).is_empty() and world._walks.gazing._visits.size() == 1, "It arrives and looks up")


## Carries the tower to the trash bin by Hand, as the child erases a building.
static func _trash(t, tower) -> void:
	var world = t._world
	world._select_tool(Action.HAND)
	var bin: Vector2 = world.get_canvas_transform().affine_inverse() * world._toolbar._remove.get_global_rect().get_center()
	t._stroke([tower.global_position, tower.global_position + Vector2(40, 60), bin])
