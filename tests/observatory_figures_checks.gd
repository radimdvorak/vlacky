extends RefCounted
## Figures visiting the observatory (scripts/tower_gazing.gd): called by play_world.
const Main := preload("res://scripts/main.gd")
const Action := Main.Toolbar.Action
const Support := preload("res://tests/test_support.gd")
const Cargo := preload("res://scripts/cargo.gd")
const Playground := preload("res://scripts/playground.gd")
const Garden := preload("res://scripts/garden.gd")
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
	await _everybody_gets_a_turn(t)
	await _clear_ground(t)
	await _passer_by(t)
	await _left_alone(t)
	await _replays(t)
	await _blocked_visitor_leaves_later(t)
	await _built_across_the_way(t)
	await _restored_on_bad_ground(t)
	await _wish(t)
	await _wish_and_history(t)
	await _by_hand(t)
	await _from_far_away(t)
	await _inside(t)
	await _inside_kept(t)
	await _sent_from_3d(t)
	await _stay_on_the_clock(t)
	await _review_findings(t)
	await _second_review(t)
	await _last_remainders(t)
	await _occupancy_sign(t)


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
	# Outside visits only, unless a check asks otherwise.
	world._walks.gazing.inside_share = 0.0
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
	t._check(person.walk_goal.get("node") == tower and person.is_moving() and person.wish == "observatory", "By itself a figure sets off for the observatory, showing where it goes")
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
	var third: Array = world._cargo.filter(func(item): return item.walk_goal.get("slot") == "enter")
	t._check(third.size() == 1, "With both spots taken the third heads for the door")
	_walk_out(t, world)
	t._check(walking.size() == 2 and walking.all(func(item): return not _at_spot(item, tower).is_empty()) and _at_spot(walking[0], tower) != _at_spot(walking[1], tower), "Both stand on their own spot")
	t._check(third.size() == 1 and third[0].inside() and not third[0].visible, "and goes in")
	t._check(walking.all(func(item): return not item.inside()), "Standing visitors keep their spots")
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
		t._check(world._features.any(func(feature): return feature.kind == "observatory") and gazing._visits.all(gazing._lasts), "Undo brings the tower back without a stale visit")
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
			t._check(person.global_position.distance_to(where) < 1.0 and person.walk_goal.is_empty() and world._walks.gazing._visits.size() == 1, "A figure saved during a look loads on its spot and goes on looking")
			world._walks.gazing.step(Gazing.LOOK_MAX + 1.0)
			Support.settle_animations(t)
			t._check(world._walks.gazing._visits.is_empty() and _at_spot(person, tower).is_empty(), "A loaded visitor steps off its spot too")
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


## One pass of the walks in simulated time, as the frame loop would make it.
static func _run_for(t, world, seconds: float, seen: Callable) -> void:
	for i in int(seconds / 0.5):
		world._walks._process(0.5)
		Support.advance_animations(t, 0.5)
		seen.call()


## A bare world: a tower, a footpath and three figures with nowhere else to go.
static func _everybody_gets_a_turn(t) -> void:
	var setup: Array = await _world_with_tower(t, 3)
	var world = setup[0]
	var tower = setup[1]
	world._walks.set_process(false)
	world._set_day_phase("evening")
	var turns := {}
	var longest := {}
	var on_spot := {}
	_run_for(t, world, 3600.0, func() -> void:
		for item in world._cargo:
			if not _at_spot(item, tower).is_empty():
				on_spot[item] = on_spot.get(item, 0.0) + 0.5
				turns[item] = true
				longest[item] = maxf(longest.get(item, 0.0), on_spot[item])
			else: on_spot[item] = 0.0)
	t._check(turns.size() == 3, "Every figure of a bare world gets its turn (%d)" % turns.size())
	t._check(longest.values().all(func(value): return value <= Gazing.LOOK_MAX + 2.0), "No visitor stays on a spot after its look (%s)" % str(longest.values()))
	t._check(world._cargo.all(func(item): return tower.BOUNDS.grow(-1.0).has_point(tower.to_local(item.global_position)) == false), "Figures that stepped away stand outside the tower")


static func _clear_ground(t) -> void:
	# A road between the only footpath and the spots: no visit across it.
	var setup: Array = await _world_with_tower(t)
	var world = setup[0]
	var tower = setup[1]
	world._walks.set_process(false)
	var person = world._cargo[0]
	var below: float = tower.to_global(Gazing.SPOTS["look_left"]).y
	world._walkways.paths[0] = PackedVector2Array([Vector2(300, below + 110), Vector2(700, below + 110)])
	world._walkways.refresh()
	person.place(world._cargo_layer, Vector2(300, below + 110), false)
	world._roads.replace([PackedVector2Array([Vector2(200, below + 55), Vector2(1200, below + 55)])])
	_send(world)
	t._check(person.walk_goal.is_empty() and not person.is_moving(), "No visitor crosses a road off the footpath to a spot")
	# A road or a building on a spot takes it away.
	world._roads.replace([PackedVector2Array([Vector2(200, below), Vector2(1200, below)])])
	t._check(world._walks.gazing.spot(tower, "look_left", person).is_empty(), "A spot under a road is no spot")
	world._roads.replace([])
	t._check(not world._walks.gazing.spot(tower, "look_left", person).is_empty(), "The spot is back without the road")
	t._tool(Action.COTTAGE)
	t._stroke([Vector2(300, 150)])
	var house = world._features.filter(func(feature): return feature.is_house())[0]
	house.position = tower.to_global(Gazing.SPOTS["look_left"])
	t._check(world._walks.gazing.spot(tower, "look_left", person).is_empty(), "A spot inside a building is no spot")
	# Rails.
	setup = await _world_with_tower(t)
	world = setup[0]
	tower = setup[1]
	world._walks.set_process(false)
	t._tool(Action.TRACK)
	t._stroke([Vector2(200, 600), Vector2(1100, 600)])
	tower.position.y += 600.0 - tower.to_global(Gazing.SPOTS["look_left"]).y
	t._check(world._walks.gazing.spot(tower, "look_left", world._cargo[0]).is_empty(), "A spot on a rail bed is no spot")
	# Built over while the figure is on its way: it does not stop there.
	setup = await _world_with_tower(t)
	world = setup[0]
	tower = setup[1]
	world._walks.set_process(false)
	person = world._cargo[0]
	_send(world)
	var at: Vector2 = tower.to_global(Gazing.SPOTS[person.walk_goal.slot])
	world._roads.replace([PackedVector2Array([Vector2(200, at.y), Vector2(1200, at.y)])])
	_walk_out(t, world)
	t._check(world._walks.gazing._visits.is_empty() and person.walk_goal.is_empty(), "Arriving at a built-over spot starts no look")


static func _passer_by(t) -> void:
	var setup: Array = await _world_with_tower(t, 2)
	var world = setup[0]
	var tower = setup[1]
	world._walks.set_process(false)
	var other = world._cargo[1]
	other.place(world._cargo_layer, world._cargo_layer.to_local(tower.to_global(Gazing.SPOTS["look_left"])), false)
	other.walk_goal = {"node": world._features[0], "slot": "elsewhere"}
	t._check(not world._walks.gazing.spot(tower, "look_left", world._cargo[0]).is_empty(), "A passer-by does not take a spot")
	other.walk_goal = {}
	t._check(world._walks.gazing.spot(tower, "look_left", world._cargo[0]).is_empty(), "A figure standing there does")


static func _left_alone(t) -> void:
	var setup: Array = await _world_with_tower(t)
	var world = setup[0]
	var tower = setup[1]
	world._walks.set_process(false)
	var person = world._cargo[0]
	_send(world)
	_walk_out(t, world)
	var lifts = world._lifts
	t._check(not lifts._can_ask(person), "Free Drive invites no visitor by itself")
	t._tool(Action.COTTAGE)
	t._stroke([Vector2(300, 150)])
	var house = world._features.filter(func(feature): return feature.is_house())[0]
	house.position += person.global_position - house.door_global() - Vector2(0, 20)
	world._refresh_wishes()
	t._check(world._walks.gazing.holds(person) and person.home == null and person.wish.is_empty(), "A visitor takes no house for its home")
	world._walks.gazing.forget_visits()
	world._refresh_wishes()
	t._check(person.home == house and lifts._can_ask(person), "Without the visit the same figure does both")


static func _replays(t) -> void:
	var setup: Array = await _world_with_tower(t, 3)
	var world = setup[0]
	var data := Main.WorldStore.capture(world)
	var runs: Array = []
	for run in 2:
		await t._fresh()
		world = t._world
		# The generator of the second load has already been used.
		for i in run * 3: world._walks.gazing._rng.randf()
		Main.WorldStore.restore(world, data)
		world._walks.set_process(false)
		world._set_day_phase("evening")
		var gazing = world._walks.gazing
		var trace: Array = []
		for i in 600:
			world._walks._process(0.5)
			Support.advance_animations(t, 0.5)
			if i % 40 == 0: trace.append([snappedf(gazing._due, 0.001), world._cargo.map(func(item): return item.global_position.round())])
		runs.append(trace)
	t._check(runs[0] == runs[1], "A loaded world replays its visits alike")
	world._reset_world()
	t._check(world._walks.gazing._due < 0.0 and world._walks.gazing._rng.seed == Gazing.SEED and world._walks.gazing._visits.is_empty(), "A new world starts the visits afresh")


static func _blocked_visitor_leaves_later(t) -> void:
	var setup: Array = await _world_with_tower(t)
	var world = setup[0]
	var tower = setup[1]
	world._walks.set_process(false)
	var person = world._cargo[0]
	_send(world)
	_walk_out(t, world)
	var at: Vector2 = person.global_position
	world._roads.replace([PackedVector2Array([Vector2(200, at.y), Vector2(1200, at.y)])])
	var gazing = world._walks.gazing
	for i in 240:
		gazing.step(0.5)
		Support.advance_animations(t, 0.5)
	t._check(person.global_position.distance_to(at) < 0.5 and gazing.holds(person), "A boxed-in visitor waits, neither moved nor forgotten")
	world._roads.replace([])
	for i in 50:
		gazing.step(0.5)
		Support.advance_animations(t, 0.5)
	t._check(_at_spot(person, tower).is_empty() and gazing._visits.is_empty(), "Once the road is gone the blocked visitor leaves the spot")


## A road laid across the last link, and over a link of a few pixels, while the walk is on.
static func _built_across_the_way(t) -> void:
	for short in [false, true]:
		var setup: Array = await _world_with_tower(t)
		var world = setup[0]
		var tower = setup[1]
		world._walks.set_process(false)
		var person = world._cargo[0]
		var spot: Vector2 = tower.to_global(Gazing.SPOTS["look_left"])
		var end := spot + Vector2(0, 3) if short else spot + Vector2(0, 110)
		world._walkways.paths[0] = PackedVector2Array([Vector2(300, end.y), end])
		world._walkways.refresh()
		person.place(world._cargo_layer, Vector2(300, end.y), false)
		# Only the left spot is free: the right one is held.
		t._walker_at(tower.to_global(Gazing.SPOTS["look_right"]))
		_send(world)
		t._check(person.walk_goal.get("slot") == "look_left", "The figure sets off for the left spot")
		var across: float = spot.y if short else spot.y + 55.0
		world._roads.replace([PackedVector2Array([Vector2(200, across), Vector2(1200, across)])])
		_walk_out(t, world)
		t._check(person.global_position.distance_to(spot) > (0.5 if short else 60.0) and person.walk_goal.is_empty() and not person.is_moving() and not world._walks.gazing.holds(person), "A road built on the way stops the visit before the last link (%s)" % ("short" if short else "long"))


static func _restored_on_bad_ground(t) -> void:
	for case in ["house", "company"]:
		var setup: Array = await _world_with_tower(t)
		var world = setup[0]
		var tower = setup[1]
		world._walks.set_process(false)
		_send(world)
		_walk_out(t, world)
		var spot: Vector2 = world._cargo[0].global_position
		if case == "house":
			t._tool(Action.COTTAGE)
			t._stroke([Vector2(300, 150)])
			world._features.filter(func(feature): return feature.is_house())[0].position = spot
		else:
			t._walker_at(spot)
		var data := Main.WorldStore.capture(world)
		await t._fresh()
		world = t._world
		world._walks.set_process(false)
		Main.WorldStore.restore(world, data)
		Support.settle_animations(t)
		var gazing = world._walks.gazing
		var there: Array = world._cargo.filter(func(item): return item.global_position.distance_to(spot) < 0.5)
		if case == "house":
			t._check(there.is_empty() and gazing._visits.is_empty(), "A restored figure under a building starts no look and steps out")
		else:
			t._check(there.size() == 1 and gazing._visits.size() == 1, "Of two restored figures on one spot only one looks, the other steps off")


## An evening world with a wisher: the visit is due and handed out.
static func _wishing(t, people := 1) -> Array:
	var setup: Array = await _world_with_tower(t, people)
	var world = setup[0]
	world._walks.set_process(false)
	world._set_day_phase("evening")
	_send(world)
	var wishers: Array = world._cargo.filter(func(item): return item.wish == "observatory")
	return [world, setup[1], wishers[0] if not wishers.is_empty() else null]


static func _wish(t) -> void:
	var setup: Array = await _wishing(t)
	var world = setup[0]
	var tower = setup[1]
	var person = setup[2]
	t._check(person != null and not person.is_moving() and person.walk_goal.is_empty(), "In the evening a figure first wishes for the observatory")
	if person == null: return
	var walks = world._walks
	world._refresh_wishes()
	t._check(person.wish == "observatory", "The wish holds while it is dark and a spot is free")
	t._walk_clock(walks, 1.0)
	t._check(not person.is_moving(), "The bubble is there a while before the figure sets off")
	world.set_simulation_paused(true)
	t._walk_clock(walks, 10.0)
	world._refresh_wishes()
	t._check(not person.is_moving() and person.wish == "observatory", "A paused game keeps the wish and starts no walk")
	world.set_simulation_paused(false)
	t._walk_clock(walks, 4.0)
	world._refresh_wishes()
	t._check(person.is_moving() and person.walk_goal.get("node") == tower and person.wish == "observatory" and person.wish_alpha() < 1.0, "On the way the bubble stays, fainter")
	world._set_day_phase("day")
	world._refresh_wishes()
	t._check(person.is_moving() and person.wish == "observatory", "Daybreak does not turn a figure back")
	_walk_out(t, world)
	world._refresh_wishes()
	t._check(walks.gazing.looking(person) and person.wish.is_empty() and person.journey_wish.is_empty(), "It arrives, looks up and wishes for nothing")

	# No wish by day, and a standing wisher lets it go at daybreak.
	setup = await _wishing(t)
	world = setup[0]
	person = setup[2]
	world._set_day_phase("day")
	world._refresh_wishes()
	t._check(person.wish != "observatory", "By day nobody wishes for the observatory")
	_send(world)
	t._check(person.wish != "observatory" and person.walk_goal.get("slot", "") in Gazing.SPOTS, "A visit by day stays silent")
	world._refresh_wishes()
	t._check(person.wish.is_empty(), "and shows no bubble on the way")

	# No footpath, no free spot.
	setup = await _world_with_tower(t)
	world = setup[0]
	tower = setup[1]
	world._walks.set_process(false)
	world._set_day_phase("night")
	world._walkways.paths.clear()
	world._walkways.refresh()
	_send(world)
	t._check(world._cargo[0].wish != "observatory", "Without a footpath there is no observatory wish")
	setup = await _wishing(t, 3)
	world = setup[0]
	tower = setup[1]
	person = setup[2]
	var others: Array = world._cargo.filter(func(item): return item != person)
	for i in 2: others[i].place(world._cargo_layer, world._cargo_layer.to_local(tower.to_global(Gazing.SPOTS.values()[i])), false)
	world._refresh_wishes()
	t._check(person.wish == "observatory", "With both spots taken the door still draws the wish")

	# From a playground after playing long enough.
	setup = await _world_with_tower(t, 1)
	world = setup[0]
	tower = setup[1]
	world._walks.set_process(false)
	world._set_day_phase("evening")
	person = world._cargo[0]
	t._tool(Action.PLAYGROUND)
	t._stroke([Vector2(1000, 280)])
	var park = world._features.filter(func(feature): return feature.kind == "playground")[0]
	world._walkways.paths.append(PackedVector2Array([Vector2(700, tower.door_global().y + 40), Vector2(800, 450), park.to_global(Vector2(0, 170)), park.to_global(Vector2(0, 115))]))
	world._walkways.refresh()
	world._walkways.refresh()
	park.attach(person, park.Art.SLOTS.keys()[0])
	person.play_time = Main.PLAY_WISH_SECONDS + 1.0
	_send(world)
	world._refresh_wishes()
	t._check(person.wish == "observatory" and person.get_parent() == park, "A figure that has played enough can wish for the observatory")
	t._walk_clock(world._walks, 5.0)
	world._refresh_wishes()
	_walk_out(t, world)
	t._check(world._walks.gazing.looking(person), "and walks there from the playground")


static func _wish_and_history(t) -> void:
	# The tower goes or moves under a wished walk, and before it.
	for walking in [false, true]:
		var setup: Array = await _wishing(t)
		var world = setup[0]
		var tower = setup[1]
		var person = setup[2]
		if walking: t._walk_clock(world._walks, 5.0)
		_trash(t, tower)
		Support.settle_animations(t)
		world._refresh_wishes()
		t._check(person.wish != "observatory" and person.walk_goal.is_empty() and not person.is_moving(), "Erasing the tower ends the wish (%s)" % ("walking" if walking else "standing"))
		world._undo_last_track()
		Support.settle_animations(t)
		world._refresh_wishes()
		t._check(world._walks.gazing._visits.is_empty(), "Undo of the erasing leaves no visit")
	var setup: Array = await _wishing(t)
	var world = setup[0]
	var tower = setup[1]
	var person = setup[2]
	t._walk_clock(world._walks, 5.0)
	tower.position += Vector2(40, 0)
	world._walkways.paths[0] = PackedVector2Array([Vector2(250, tower.door_global().y + 40), Vector2(tower.door_global().x, tower.door_global().y + 40), tower.door_global()])
	world._walkways.refresh()
	world._walks.reroute_feature(tower)
	world._refresh_wishes()
	_walk_out(t, world)
	t._check(world._walks.gazing.looking(person) and not _at_spot(person, tower).is_empty(), "A tower moved under a wished walk is visited where it stands")
	# Saved on the way with its bubble.
	setup = await _wishing(t)
	world = setup[0]
	person = setup[2]
	t._walk_clock(world._walks, 5.0)
	var data := Main.WorldStore.capture(world)
	await t._fresh()
	world = t._world
	world._walks.set_process(false)
	Main.WorldStore.restore(world, data)
	person = world._cargo[0]
	world._refresh_wishes()
	t._check(person.is_moving() and person.wish == "observatory", "A loaded walk to the observatory shows its bubble")


static func _by_hand(t) -> void:
	var setup: Array = await _world_with_tower(t, 4)
	var world = setup[0]
	var tower = setup[1]
	var gazing = world._walks.gazing
	world._walks.set_process(false)
	var person = world._cargo[0]
	var start: Vector2 = person.global_position
	var history: int = world._history.size()
	var drop: Vector2 = tower.to_global(Gazing.SPOTS["look_left"] + Vector2(-10, 8))
	t._check(not tower.house_hit(drop), "The drop point is beside the tower")
	t._mouse(true, t._screen(start))
	var motion := InputEventMouseMotion.new()
	motion.position = t._screen(Vector2(450, 150))
	t.root.push_input(motion, true)
	t._check(tower.door_hint == 1, "A carried figure makes a free observatory show its ring")
	motion = InputEventMouseMotion.new()
	motion.position = t._screen(drop)
	t.root.push_input(motion, true)
	t._check(tower.door_hint == 2, "Over the observatory the ring is strong")
	t._mouse(false, t._screen(drop))
	Support.settle_animations(t)
	t._check(tower.door_hint == 0 and _at_spot(person, tower) == "look_left" and gazing.looking(person), "Let go beside the tower by day, it takes the nearer spot and looks up")
	t._check(world._history.size() == history + 1, "The drop is one Undo step")
	world._undo_last_track()
	Support.settle_animations(t)
	person = world._cargo.filter(func(item): return item.global_position.distance_to(start) < 1.0)
	t._check(person.size() == 1 and gazing._visits.is_empty(), "Undo puts it back where it was")
	world._redo_last_action()
	Support.settle_animations(t)
	gazing.step(0.1)
	t._check(gazing._visits.size() == 1, "Redo puts it back to look")
	if gazing._visits.size() != 1: return
	person = gazing._visits[0].item
	# A tap on a visitor moves it nowhere and it looks on.
	var at: Vector2 = person.global_position
	t._tap_world(at)
	Support.settle_animations(t)
	gazing.step(0.1)
	t._check(person.global_position.distance_to(at) < 0.5 and gazing.looking(person), "A tapped visitor keeps looking")
	# The second takes the other spot, the third stays where it is let go.
	var second = world._cargo.filter(func(item): return item != person)[0]
	t._stroke([second.global_position, tower.to_global(Gazing.SPOTS["look_right"] + Vector2(10, 8))])
	Support.settle_animations(t)
	t._check(_at_spot(second, tower) == "look_right" and gazing.looking(second), "The second takes the other spot")
	var third = world._cargo.filter(func(item): return item != person and item != second)[0]
	var there: Vector2 = tower.to_global(Gazing.SPOTS["look_left"] + Vector2(-18, 10))
	t._stroke([third.global_position, there])
	Support.settle_animations(t)
	t._check(third.inside() and third.get_parent() == tower, "With both spots taken a figure let go beside the tower goes in")
	# Carrying a visitor away.
	var spot := _at_spot(person, tower)
	t._stroke([person.global_position, Vector2(250, 600)])
	Support.settle_animations(t)
	gazing.step(0.1)
	t._check(not gazing.looking(person) and person.global_position.distance_to(Vector2(250, 600)) < 1.0 and not gazing.spot(tower, spot, third).is_empty(), "A visitor can be carried away")
	# Close to a spot is enough, away from the tower is not.
	var fourth = world._cargo.filter(func(item): return item != person and item != second and item != third)[0]
	t._check(gazing.tower_under(tower.to_global(Gazing.SPOTS["look_left"] + Vector2(-20, 10))) == tower and gazing.tower_under(tower.to_global(Vector2(-90, 110))) == null and fourth != null, "The reach of a drop is the tower and a little around its spots")


## The bus journey: a footpath to a stop, the ride, and the last walk to the tower.
static func _from_far_away(t) -> void:
	await t._fresh()
	var world = t._world
	world._traffic.set_process(false)
	world._walks.set_process(false)
	t._tool(Action.ROAD)
	t._stroke([Vector2(200, 350), Vector2(1100, 350)])
	for x in [380, 900]:
		t._control_tap(Action.ROADS, true)
		await t.process_frame
		t._control_tap(Action.BUS_STOP, true)
		t._stroke([Vector2(x, 410)])
	world._walks.gazing.inside_share = 0.0
	var stops: Array = world._features.filter(func(f): return f.kind == "bus_stop")
	for stop in stops:
		for child in stop.get_children().duplicate():
			if "character_kind" in child:
				world._cargo.erase(child)
				child.queue_free()
	t._tool(Action.BUS)
	t._mouse(true, t._screen(Vector2(260, 363)))
	t._mouse(false, t._screen(Vector2(260, 363)))
	var bus = world._cars[0]
	await t._loose_to_hub(stops[0], "bus")
	t._tool(Action.OBSERVATORY)
	t._stroke([Vector2(1040, 560)])
	var tower = world._features.filter(func(f): return f.kind == "observatory")[0]
	var stop0: Vector2 = stops[0].to_global(stops[0].helper_spots()[0])
	var stop1: Vector2 = stops[1].to_global(stops[1].helper_spots()[0])
	world._walkways.paths.clear()
	world._walkways.paths.append(PackedVector2Array([Vector2(240, 590), Vector2(310, 520), stop0 + Vector2(0, 10)]))
	world._walkways.paths.append(PackedVector2Array([stop1 + Vector2(0, 10), Vector2(880, 700), tower.door_global() + Vector2(0, 40), tower.door_global()]))
	world._walkways.refresh()
	var person = t._walker_at(Vector2(240, 590))
	world._set_day_phase("evening")
	_send(world)
	world._refresh_wishes()
	t._check(person.wish == "observatory", "A figure across the water of footpaths wishes for the distant observatory")
	t._check(world._walks.start(person) and person.journey_wish == "observatory", "It sets off to the bus stop with the observatory in mind")
	var data := Main.WorldStore.capture(world)
	t._check(Main.WorldStore.validate(data), "A journey to the observatory saves a valid world")
	var history = Main.HistoryState.capture(world)
	for i in 80:
		Support.advance_animations(t, 0.5)
		if person.get_parent() == stops[0]: break
	world._refresh_wishes()
	t._check(person.get_parent() == stops[0] and person.trip_to == stops[1] and person.wish == "bus%d" % stops[1].flag, "At the stop it waits for the bus towards the tower")
	# Daybreak on the way changes nothing.
	world._set_day_phase("day")
	for i in 1200:
		world._traffic.step(1.0 / 60)
		if bus.waiting_stop == stops[0]: break
	t._run_helpers()
	for i in 3000:
		world._traffic.step(1.0 / 60)
		world._helpers._process(1.0 / 60)
		if bus.waiting_stop == stops[1]: break
	t._run_helpers()
	world._refresh_wishes()
	t._check(person.get_parent() == stops[1] and person.wish == "observatory", "Off the bus it wishes to walk on to the observatory")
	t._check(world._walks.start(person), "It walks from the stop to the tower")
	for i in 80:
		Support.advance_animations(t, 0.5)
		if world._walks.gazing.looking(person): break
	t._check(world._walks.gazing.looking(person) and not _at_spot(person, tower).is_empty() and person.journey_wish.is_empty(), "It arrives at its spot and the journey is over")
	# Undo to the journey under way, then the tower goes.
	Main.HistoryState.apply(world, history)
	Support.settle_animations(t)
	var traveller: Array = world._cargo.filter(func(item): return item.journey_wish == "observatory")
	t._check(traveller.size() == 1 and world._walks.gazing._visits.is_empty(), "History puts the journey back")
	if traveller.size() != 1: return
	person = traveller[0]
	person.place(stops[1], stops[1].helper_spots()[0], false)
	person.journey_wish = "observatory"
	world._features.filter(func(f): return f.kind == "observatory")[0].visible = false
	world._refresh_wishes()
	t._check(person.journey_wish.is_empty() and person.wish != "observatory", "Without the observatory the journey is given up")


## Lets the figure at `item` go on the tower.
static func _drop_on(t, item, tower) -> void:
	t._stroke([item.global_position, tower.to_global(Vector2(0, 5))])
	Support.settle_animations(t)


static func _inside_of(world) -> Array:
	return world._cargo.filter(func(item): return item.inside())


static func _inside(t) -> void:
	# The playground has a slot of its own called "tower"; playing there is not indoors.
	t._check(not Playground.Art.SLOTS.has(Cargo.TOWER) and not Garden.Art.SLOTS.has(Cargo.TOWER), "The slot inside is no playground or garden slot")
	var setup: Array = await _world_with_tower(t, 8)
	var world = setup[0]
	var tower = setup[1]
	var gazing = world._walks.gazing
	world._walks.set_process(false)
	var people: Array = world._cargo.duplicate()
	var history: int = world._history.size()
	_drop_on(t, people[0], tower)
	t._check(people[0].inside() and not people[0].visible and people[0].home == null, "A figure let go on the tower goes in, and it is no home of its")
	t._check(world._history.size() == history + 1, "Going in by hand is one Undo step")
	for i in range(1, 6):
		_drop_on(t, people[i], tower)
	t._check(gazing.inside_count(tower) == Gazing.INSIDE_MAX and _inside_of(world).size() == 6, "Six fit inside")
	_drop_on(t, people[6], tower)
	t._check(not people[6].inside() and gazing.looking(people[6]) and not _at_spot(people[6], tower).is_empty(), "A full tower gives a figure let go on it a spot")
	t._check(gazing.can_visit(people[7]), "With one spot free it can still be visited")
	_drop_on(t, people[7], tower)
	var ninth = t._walker_at(Vector2(250, 600))
	t._check(not gazing.can_visit(ninth) and gazing.drop_goal(ninth, tower.door_global()).is_empty(), "Only with no spot and no room it takes nobody")

	# Coming out one after another, never onto each other; not in a pause.
	setup = await _world_with_tower(t, 3)
	world = setup[0]
	tower = setup[1]
	gazing = world._walks.gazing
	world._walks.set_process(false)
	people = world._cargo.duplicate()
	for item in people:
		_drop_on(t, item, tower)
	gazing._due = 1000.0
	_live(t, world, 20.0)
	t._check(_inside_of(world).size() == 3, "Before their time they stay inside")
	world.set_simulation_paused(true)
	_live(t, world, 100.0)
	t._check(_inside_of(world).size() == 3, "Nobody comes out in a pause")
	world.set_simulation_paused(false)
	var left_at: Array = []
	for i in 200:
		_live(t, world, 0.5)
		while left_at.size() < 3 - _inside_of(world).size(): left_at.append(i * 0.5)
		if left_at.size() == 3: break
	var spaced := left_at.size() == 3
	for i in range(1, left_at.size()): spaced = spaced and left_at[i] - left_at[i - 1] >= Gazing.OUT_GAP - 0.01
	t._check(spaced, "All come out by themselves, one after another")
	_live(t, world, 10.0)
	var out: Array = world._cargo.filter(func(item): return item.visible)
	var apart := out.size() == 3
	for i in out.size():
		apart = apart and out[i].global_position.distance_to(tower.door_global()) > Gazing.TAKEN_REACH
		for k in range(i + 1, out.size()):
			apart = apart and out[i].global_position.distance_to(out[k].global_position) >= Gazing.TAKEN_REACH
	t._check(apart, "All are out, away from the door and from each other")

	# A blocked door: wait inside and try again.
	setup = await _world_with_tower(t, 2)
	world = setup[0]
	tower = setup[1]
	gazing = world._walks.gazing
	world._walks.set_process(false)
	people = world._cargo.duplicate()
	_drop_on(t, people[0], tower)
	gazing._due = 1000.0
	people[1].place(world._cargo_layer, world._cargo_layer.to_local(tower.door_global()), false)
	_live(t, world, Gazing.STAY_MAX + 20.0)
	t._check(not people[0].inside() and people[1].global_position.distance_to(tower.door_global()) >= Gazing.TAKEN_REACH, "Whoever idles in the door is asked aside and the visitor comes out")

	# A wished walk that ends inside.
	setup = await _world_with_tower(t, 1)
	world = setup[0]
	tower = setup[1]
	gazing = world._walks.gazing
	gazing.inside_share = 1.0
	world._walks.set_process(false)
	world._set_day_phase("evening")
	var person = world._cargo[0]
	_send(world)
	world._refresh_wishes()
	t._check(person.wish == "observatory", "A figure that leans to going in wishes for the tower too")
	t._walk_clock(world._walks, 5.0)
	_walk_out(t, world)
	t._check(person.inside() and not person.visible and person.journey_wish.is_empty() and person.wish.is_empty(), "and walks through the door")


static func _inside_kept(t) -> void:
	var setup: Array = await _world_with_tower(t, 3)
	var world = setup[0]
	var tower = setup[1]
	world._walks.set_process(false)
	for item in world._cargo.duplicate():
		_drop_on(t, item, tower)
	world._undo_last_track()
	Support.settle_animations(t)
	t._check(_inside_of(world).size() == 2, "Undo takes the last one out again")
	world._redo_last_action()
	Support.settle_animations(t)
	t._check(_inside_of(world).size() == 3 and _inside_of(world).all(func(item): return not item.visible), "and Redo puts it back in")

	# Moved and turned, the tower keeps them.
	tower.position += Vector2(30, 20)
	tower.rotation = PI / 2.0
	t._check(_inside_of(world).size() == 3 and _inside_of(world).all(func(item): return item.get_parent() == tower), "A moved and turned tower keeps those inside")

	# Saved and loaded.
	tower.rotation = 0.0
	var data := Main.WorldStore.capture(world)
	t._check(Main.WorldStore.validate(data) and data.cargo.filter(func(record): return record.parent == "observatory").size() == 3, "Figures inside are saved as in the tower")
	var crowded: Dictionary = data.duplicate(true)
	for i in 4: crowded.cargo.append(crowded.cargo[0].duplicate(true))
	t._check(not Main.WorldStore.validate(crowded), "A save with more than fit inside is refused")
	await t._fresh()
	world = t._world
	world._walks.set_process(false)
	Main.WorldStore.restore(world, data)
	tower = world._features.filter(func(feature): return feature.kind == "observatory")[0]
	t._check(_inside_of(world).size() == 3 and _inside_of(world).all(func(item): return item.get_parent() == tower and not item.visible), "A loaded world has them inside")
	world._walks.gazing._due = 1000.0
	_live(t, world, Gazing.STAY_MAX + 10.0)
	t._check(_inside_of(world).is_empty(), "and they come out in their time")
	for item in world._cargo.duplicate():
		_drop_on(t, item, tower)

	# Deleted: everybody on free ground.
	_trash(t, tower)
	Support.settle_animations(t)
	var ground: Array = world._cargo.duplicate()
	var free: bool = ground.size() == 3 and ground.all(func(item): return item.visible and item.get_parent() == world._cargo_layer and not item.inside())
	for i in ground.size():
		for k in range(i + 1, ground.size()):
			free = free and ground[i].global_position.distance_to(ground[k].global_position) > 10.0
	t._check(free, "A deleted tower leaves them standing, each by itself")
	world._undo_last_track()
	Support.settle_animations(t)
	t._check(_inside_of(world).size() == 3 and world._cargo.size() == 3, "Undo of the erasing puts them back")


## The 3D view sends a picked figure to a spot or through the door, as to a playground.
static func _sent_from_3d(t) -> void:
	# Between two lookers a figure comes out forward, and 3D shows it walking in.
	var ahead: Array = await _world_with_tower(t, 3)
	var around = ahead[0]
	var tall = ahead[1]
	around._walks.set_process(false)
	around._walks.gazing._due = 1000.0
	var three: Array = around._cargo.duplicate()
	around.request_figure_move(three[0].get_instance_id(), tall.get_instance_id(), "enter", true)
	var shown := func() -> int: return around.world_state.read_payloads().size()
	t._check(three[0].inside() and shown.call() == 3, "Walking through the door it is still shown in 3D")
	Support.settle_animations(t)
	t._check(shown.call() == 2, "Once inside it is not")
	around.request_figure_move(three[1].get_instance_id(), tall.get_instance_id(), "look_left", true)
	around.request_figure_move(three[2].get_instance_id(), tall.get_instance_id(), "look_right", true)
	Support.settle_animations(t)
	three[0].play_time = Gazing.STAY_MAX + 1.0
	around._walks.gazing.step(0.1)
	for i in 10: Support.advance_animations(t, 0.5)
	var out_at: Vector2 = tall.to_local(three[0].global_position)
	t._check(not three[0].inside() and out_at.y > Gazing.SPOT_Y, "Between two lookers it comes out forward, not along the wall (%s)" % out_at)
	for slot in ["look_left", "enter"]:
		var setup: Array = await _world_with_tower(t)
		var world = setup[0]
		var tower = setup[1]
		world._walks.set_process(false)
		var person = world._cargo[0]
		var goals: Array = world.observatory_goals(person)
		t._check(goals.size() == 3, "A picked figure is offered both spots and the door")
		var history: int = world._history.size()
		t._check(world.request_figure_move(person.get_instance_id(), tower.get_instance_id(), slot, true), "It can be sent to %s" % slot)
		Support.settle_animations(t)
		world._walks.gazing.step(0.1)
		if slot == "enter":
			t._check(person.inside() and not person.visible, "Sent to the door it goes in")
		else:
			t._check(_at_spot(person, tower) == slot and world._walks.gazing.looking(person), "Sent to a spot it looks up")
		t._check(world._history.size() == history + 1, "Being sent is one Undo step")


## The game's own clock: `Main._process`, the walks and the figures' steps.
static func _live(t, world, seconds: float, step := 0.5) -> void:
	for i in int(ceilf(seconds / step - 0.001)):
		world._process(step)
		world._walks._process(step)
		Support.advance_animations(t, step)


## Simulated seconds until nobody is inside, at most `limit`.
static func _until_out(t, world, limit: float) -> float:
	var passed := 0.0
	while passed < limit and not _inside_of(world).is_empty():
		_live(t, world, 0.5)
		passed += 0.5
	return passed


## Nothing sets the time of a hidden visitor but the game itself.
static func _stay_on_the_clock(t) -> void:
	# In by its own wish, out by itself.
	var setup: Array = await _world_with_tower(t, 1)
	var world = setup[0]
	var gazing = world._walks.gazing
	gazing.inside_share = 1.0
	world._walks.set_process(false)
	world._set_day_phase("evening")
	var person = world._cargo[0]
	_send(world)
	gazing._due = 1000.0
	for i in 120:
		_live(t, world, 0.5)
		if person.inside() and not person.visible: break
	t._check(person.inside() and not person.visible, "A wishing figure walks in on the game's clock")
	var passed := _until_out(t, world, Gazing.STAY_MAX + 10.0)
	t._check(person.visible and not person.inside() and passed >= Gazing.STAY_MIN - 1.0, "and comes out by itself after its stay (%.1f s)" % passed)

	# Six inside, a pause, a save in the middle.
	setup = await _world_with_tower(t, 6)
	world = setup[0]
	var tower = setup[1]
	world._walks.set_process(false)
	world._walks.gazing._due = 1000.0
	for item in world._cargo.duplicate(): _drop_on(t, item, tower)
	_live(t, world, 20.0)
	world.set_simulation_paused(true)
	_live(t, world, 120.0)
	t._check(_inside_of(world).size() == 6, "A pause stops the stay")
	world.set_simulation_paused(false)
	var data := Main.WorldStore.capture(world)
	await t._fresh()
	world = t._world
	world._walks.set_process(false)
	Main.WorldStore.restore(world, data)
	world._walks.gazing._due = 1000.0
	t._check(_inside_of(world).size() == 6 and _inside_of(world).all(func(item): return item.play_time >= 19.0), "The time already spent inside is saved")
	passed = _until_out(t, world, Gazing.STAY_MAX + 30.0)
	t._check(_inside_of(world).is_empty() and world._cargo.all(func(item): return item.visible), "All six come out by themselves after a load (%.1f s)" % passed)


## Findings of the review: a damaged save, a journey cut short, a path behind the tower.
static func _review_findings(t) -> void:
	# A saved goal naming a house must not put a second figure into it.
	var setup: Array = await _world_with_tower(t, 2)
	var world = setup[0]
	var tower = setup[1]
	world._walks.set_process(false)
	t._tool(Action.COTTAGE)
	t._stroke([Vector2(1000, 250)])
	var house = world._features.filter(func(feature): return feature.is_house())[0]
	house.enter(world._cargo[0])
	Support.settle_animations(t)
	world._walkways.paths.append(PackedVector2Array([Vector2(300 + 60, tower.door_global().y + 40), Vector2(house.door_global().x, tower.door_global().y + 40), house.door_global()]))
	world._walkways.refresh()
	var data := Main.WorldStore.capture(world)
	var index: int = world._features.find(house)
	for record in data.cargo:
		if record.parent == "ground": record.merge({"walk_feature": index, "walk_station": -1, "walk_slot": "enter"}, true)
	t._check(Main.WorldStore.validate(data), "A goal of the observatory naming a house does not reject the world")
	await t._fresh()
	world = t._world
	world._walks.set_process(false)
	Main.WorldStore.restore(world, data)
	Support.settle_animations(t)
	var ground: Array = world._cargo.filter(func(item): return not item.inside())
	t._check(ground.size() == 1 and ground[0].walk_goal.is_empty() and not ground[0].is_moving() and Main.WorldStore.validate(Main.WorldStore.capture(world)), "The goal is dropped and the world can still be saved")

	# The tower goes under the last leg of a journey.
	setup = await _world_with_tower(t)
	world = setup[0]
	tower = setup[1]
	world._walks.set_process(false)
	world._set_day_phase("evening")
	var person = world._cargo[0]
	_send(world)
	world._refresh_wishes()
	person.journey_wish = "observatory"
	t._check(world._walks.start(person), "The last leg starts")
	_trash(t, tower)
	Support.settle_animations(t)
	t._check(person.journey_wish.is_empty(), "A cancelled last leg ends the journey")

	# A footpath behind the tower leads to the door around it, never through the wall.
	setup = await _world_with_tower(t)
	world = setup[0]
	tower = setup[1]
	var gazing = world._walks.gazing
	world._walks.set_process(false)
	person = world._cargo[0]
	var back: float = tower.to_global(Vector2(0, -110)).y
	world._walkways.paths.clear()
	world._walkways.paths.append(PackedVector2Array([Vector2(250, back), Vector2(tower.position.x, back)]))
	world._walkways.refresh()
	person.place(world._cargo_layer, Vector2(300, back), false)
	gazing.inside_share = 1.0
	_send(world)
	var through := false
	for i in 120:
		Support.advance_animations(t, 0.1)
		var local: Vector2 = tower.to_local(person.global_position)
		if not person.inside() and absf(local.x) < 18.0 and local.y < 24.0 and local.y > -40.0: through = true
	t._check(not through, "No walk goes through the back wall")


## Second review: a platform that fills up on the way, and the ways through the door.
static func _second_review(t) -> void:
	await t._fresh()
	var world = t._world
	world._walks.set_process(false)
	t._tool(Action.ROAD)
	t._stroke([Vector2(200, 350), Vector2(1100, 350)])
	t._control_tap(Action.ROADS, true)
	await t.process_frame
	t._control_tap(Action.BUS_STOP, true)
	t._stroke([Vector2(600, 410)])
	var stop = world._features.filter(func(f): return f.kind == "bus_stop")[0]
	for i in 40:
		var free = world._helpers.free_spot(stop)
		if free == null: break
		t._walker_at(Vector2(100, 600)).place(stop, free, false)
	t._check(world._helpers.free_spot(stop) == null, "The platform is full")
	var late = t._walker_at(Vector2(600, 500))
	late.journey_wish = "garden"
	world._walks._arrive(late, {"feature": stop.get_instance_id(), "slot": "platform", "dest": stop, "transfer": true, "point": stop.global_position})
	t._check(late.journey_wish.is_empty() and late.walk_goal.is_empty(), "A full platform at the end of the walk ends the journey")

	# Sent to the door from behind the tower.
	var setup: Array = await _world_with_tower(t)
	world = setup[0]
	var tower = setup[1]
	world._walks.set_process(false)
	var person = world._cargo[0]
	person.place(world._cargo_layer, world._cargo_layer.to_local(tower.to_global(Vector2(0, -110))), false)
	world.request_figure_move(person.get_instance_id(), tower.get_instance_id(), "enter", true)
	var through := _crosses_wall(t, world, person, tower, 1.0)
	t._check(not through and person.inside() and not person.visible, "Sent from behind it goes in from the front, not through the wall")

	# Coming out with the front taken and a footpath only behind the tower.
	world._walks.gazing._due = 1000.0
	var door: Vector2 = tower.door_local()
	var front := Vector2(0, Gazing.SPOT_Y)
	var taken: Array = []
	for away in Gazing.AWAY:
		taken.append(door + away)
		taken.append(front + away)
	for away in Gazing.OUT: taken.append(door + away)
	for local in taken: t._walker_at(Vector2(100, 600)).place(world._cargo_layer, world._cargo_layer.to_local(tower.to_global(local)), false)
	world._walkways.paths.clear()
	var back: float = tower.to_global(Vector2(0, -75)).y
	world._walkways.paths.append(PackedVector2Array([Vector2(tower.position.x - 60, back), Vector2(tower.position.x + 10, back)]))
	world._walkways.refresh()
	person.play_time = Gazing.STAY_MAX + 1.0
	world._walks.gazing.step(0.1)
	through = _crosses_wall(t, world, person, tower, 5.0)
	t._check(not through and person.inside(), "With no clear way out it waits inside")


## Whether the figure is ever seen in the wall while its steps play out.
static func _crosses_wall(t, world, person, tower, seconds: float) -> bool:
	var through := false
	for i in int(seconds / 0.05):
		var local: Vector2 = tower.to_local(person.global_position)
		if person.visible and absf(local.x) < 25.0 and local.y < 24.0 and local.y > -40.0: through = true
		Support.advance_animations(t, 0.05)
	return through


static func _in_doorway(world, tower) -> int:
	var front: Vector2 = tower.to_global(Vector2(0, Gazing.SPOT_Y))
	return world._cargo.filter(func(item): return item.visible and item.global_position.distance_to(front) < Gazing.TAKEN_REACH).size()


## Saved or undone half-way out, an idler on the front, and a blocked front.
static func _last_remainders(t) -> void:
	# One caught half-way out stands on the front like anybody; it locks nobody in.
	for history in [false, true]:
		var setup: Array = await _world_with_tower(t, 2)
		var world = setup[0]
		var tower = setup[1]
		world._walks.set_process(false)
		world._walks.gazing._due = 1000.0
		_drop_on(t, world._cargo[0], tower)
		_drop_on(t, world._cargo[1], tower)
		for i in 900:
			if _inside_of(world).size() < 2: break
			_live(t, world, 0.1, 0.1)
		_live(t, world, 0.2, 0.1)
		var data = Main.HistoryState.capture(world) if history else Main.WorldStore.capture(world)
		if history:
			_live(t, world, 5.0)
			Main.HistoryState.apply(world, data)
		else:
			await t._fresh()
			world = t._world
			world._walks.set_process(false)
			Main.WorldStore.restore(world, data)
		world._walks.gazing._due = 1000.0
		var how := "undone" if history else "loaded"
		t._check(_inside_of(world).size() == 1, "With one %s half-way out, the other is still inside" % how)
		_live(t, world, Gazing.STAY_MAX + 60.0)
		t._check(_inside_of(world).is_empty() and world._cargo.all(func(item): return item.visible), "and comes out in its time (%s)" % how)

	# An ordinary figure the child put in front of the step is nobody's visitor.
	for history in [false, true]:
		var ahead: Array = await _world_with_tower(t, 1)
		var there = ahead[0]
		var tall = ahead[1]
		there._walks.set_process(false)
		there._walks.gazing._due = 1000.0
		var idler = there._cargo[0]
		var at: Vector2 = tall.to_global(Vector2(0, Gazing.SPOT_Y))
		idler.place(there._cargo_layer, there._cargo_layer.to_local(at), false)
		idler.journey_wish = "garden"
		if history:
			Main.HistoryState.apply(there, Main.HistoryState.capture(there))
		else:
			var data := Main.WorldStore.capture(there)
			await t._fresh()
			there = t._world
			there._walks.set_process(false)
			Main.WorldStore.restore(there, data)
			there._walks.gazing._due = 1000.0
		idler = there._cargo[0]
		_live(t, there, 5.0)
		t._check(idler.global_position.distance_to(at) < 0.5 and idler.journey_wish == "garden", "After %s an ordinary figure at the front stays, with its journey" % ("an Undo" if history else "a load"))

	var setup: Array = await _world_with_tower(t, 2)
	var world = setup[0]
	var tower = setup[1]
	world._walks.set_process(false)
	world._walks.gazing._due = 1000.0
	var people: Array = world._cargo.duplicate()
	_drop_on(t, people[0], tower)
	people[1].place(world._cargo_layer, world._cargo_layer.to_local(tower.to_global(Vector2(0, Gazing.SPOT_Y))), false)
	people[1].journey_wish = "garden"
	_live(t, world, Gazing.STAY_MAX + 60.0)
	t._check(people[1].journey_wish == "garden", "Being asked aside keeps the journey")
	t._check(people[0].visible and not people[0].inside() and _in_doorway(world, tower) == 0, "An idle figure on the front locks nobody in")

	setup = await _world_with_tower(t, 2)
	world = setup[0]
	tower = setup[1]
	world._walks.set_process(false)
	world._walks.gazing._due = 1000.0
	# A road just in front of the step, clear of the spots beside it.
	var y: float = tower.to_global(Vector2(0, Gazing.SPOT_Y)).y
	world._roads.replace([PackedVector2Array([Vector2(tower.position.x, y), Vector2(tower.position.x, y + 250)])])
	var front: Vector2 = tower.to_global(Vector2(0, Gazing.SPOT_Y))
	t._check(not world._walks.ground_clear(front), "The front of the step is blocked")
	var person = world._cargo[0]
	var at: Vector2 = tower.to_global(Vector2(0, 5))
	_drop_on(t, person, tower)
	t._check(not person.inside() and person.visible, "Let go on a tower with a blocked front nobody goes in")


## Occupancy door window sign: empty -> first enters -> one of two leaves -> last leaves,
## across save/load and Undo, and in 3D without triggering a static rebuild.
static func _occupancy_sign(t) -> void:
	const View3D := preload("res://scripts/view3d/world_view.gd")
	var setup: Array = await _world_with_tower(t, 2)
	var world = setup[0]
	var tower = setup[1]
	world._walks.set_process(false)
	world._walks.gazing._due = 1000.0
	var people: Array = world._cargo.duplicate()

	t._check(not tower.is_occupied(), "Empty observatory has occupancy sign off")
	var view = View3D.new()
	view.model_lod_enabled = true
	t.root.add_child(view)
	await view.rebuild(world.world_state)
	view.sync()
	var sig_empty: String = str(View3D.signature(world.world_state.read_geometry(), world.world_state.read_crossings(), view.options))
	var builds_before: int = view.geometry_builds
	var built: Dictionary = view.scenery._observatories.get(tower.get_instance_id(), {})
	t._check(not built.is_empty() and not built.occ_door_spill.visible, "3D starts with door spill hidden when empty")
	t._check(built.occ_door_win.material_override == view.scenery._obs_door_empty_mat, "3D starts with unlit door window when empty")

	# First figure enters.
	_drop_on(t, people[0], tower)
	Support.settle_animations(t)
	t._check(tower.is_occupied(), "First figure inside turns occupancy sign on")
	view.sync()
	t._check(str(View3D.signature(world.world_state.read_geometry(), world.world_state.read_crossings(), view.options)) == sig_empty and view.geometry_builds == builds_before, "Occupancy turning on does not change signature or rebuild 3D")
	t._check(built.occ_door_spill.visible and built.occ_door_win.material_override == view.scenery._obs_door_occ_mat, "3D shows lit door window and spill when occupied")

	# Second figure enters; then one leaves -> sign must remain on.
	_drop_on(t, people[1], tower)
	Support.settle_animations(t)
	var stay_map: Dictionary = world._walks.gazing._stay
	stay_map[people[0].get_instance_id()] = 1.0
	stay_map[people[1].get_instance_id()] = 999.0
	_live(t, world, 3.0)
	t._check(_inside_of(world).size() == 1 and tower.is_occupied(), "Sign stays on while one of two leaves")
	view.sync()
	t._check(built.occ_door_spill.visible and built.occ_door_win.material_override == view.scenery._obs_door_occ_mat, "3D keeps door window lit while one visitor remains")

	# Save/load preserves occupied sign state without rebuilding on sync.
	var saved_occ := Main.WorldStore.capture(world)
	var snap_occ := Main.HistoryState.capture(world)
	# Last figure leaves.
	stay_map[people[1].get_instance_id()] = 1.0
	_live(t, world, 5.0)
	t._check(_inside_of(world).is_empty() and not tower.is_occupied(), "Sign turns off when the last figure leaves")
	view.sync()
	t._check(view.geometry_builds == builds_before and not built.occ_door_spill.visible and built.occ_door_win.material_override == view.scenery._obs_door_empty_mat, "3D turns door window off without rebuilding when last leaves")

	# Undo back to occupied state restores the sign immediately.
	Main.HistoryState.apply(world, snap_occ)
	t._check(tower.is_occupied(), "Undo restores occupied sign state")
	view.sync()
	t._check(built.occ_door_spill.visible and built.occ_door_win.material_override == view.scenery._obs_door_occ_mat, "3D reflects Undo back to occupied state")
	view.queue_free()

	# Fresh world load while occupied opens 3D directly in occupied state.
	await t._fresh()
	world = t._world
	world._walks.set_process(false)
	Main.WorldStore.restore(world, saved_occ)
	tower = world._features.filter(func(feature): return feature.kind == "observatory")[0]
	t._check(tower.is_occupied(), "Load restores occupied sign state")
	var view2 = View3D.new()
	view2.model_lod_enabled = true
	t.root.add_child(view2)
	await view2.rebuild(world.world_state)
	view2.sync()
	var built2: Dictionary = view2.scenery._observatories.get(tower.get_instance_id(), {})
	t._check(not built2.is_empty() and built2.occ_door_spill.visible and built2.occ_door_win.material_override == view2.scenery._obs_door_occ_mat, "Opening 3D while already occupied immediately shows lit door window")

	# Verify actual 3D door window textures differ and the lit one contains the silhouette.
	var occ_img: Image = view2.scenery._obs_door_occ_mat.albedo_texture.get_image()
	var emp_img: Image = view2.scenery._get_obs_door_mat(false).albedo_texture.get_image()
	var lit_px := occ_img.get_pixel(20, 20)
	var emp_px := emp_img.get_pixel(20, 20)
	var sil_px := occ_img.get_pixel(31, 33)
	t._check(lit_px.r > emp_px.r + 0.35 and lit_px.g > emp_px.g + 0.25, "Lit 3D door window texture is clearly warmer and brighter than empty texture")
	t._check(sil_px.r < 0.45 and sil_px.g < 0.35 and sil_px.b < 0.25, "Lit 3D door window texture contains the dark visitor silhouette")
	view2.queue_free()

	# Verify 2D drawing and night overlay fade (occupied vs empty in the same scene).
	var rec_occ := _DrawRecorder.new()
	var rec_emp := _DrawRecorder.new()
	Art.draw(rec_occ, "summer", false, false, 0.0, 0.0, 1)
	Art.draw(rec_emp, "summer", false, false, 0.0, 0.0, 0)
	t._check(rec_occ.has_color(Art.DOOR_LIT_DAY) and rec_occ.has_color(Art.DOOR_SIL), "2D occupied tower draws lit pane and silhouette")
	t._check(not rec_emp.has_color(Art.DOOR_LIT_DAY) and not rec_emp.has_color(Art.DOOR_SIL) and rec_emp.has_color(Art.DOOR_UNLIT), "2D empty tower draws unlit glass without silhouette")
	var rec_zero := _DrawRecorder.new()
	var rec_twilight := _DrawRecorder.new()
	var rec_full := _DrawRecorder.new()
	Art.draw_door_window_glow(rec_zero, Transform2D.IDENTITY, 1.0, 0.0)
	Art.draw_door_window_glow(rec_twilight, Transform2D.IDENTITY, 1.0, 0.05)
	Art.draw_door_window_glow(rec_full, Transform2D.IDENTITY, 1.0, 1.0)
	t._check(rec_zero.colors.is_empty(), "Night overlay draws nothing at zero glow")
	t._check(not rec_twilight.colors.is_empty() and rec_twilight.max_alpha() <= 0.06, "Night overlay fades smoothly from zero at twilight")
	t._check(rec_full.has_color(Art.DOOR_LIT) and rec_full.has_color(Art.DOOR_SIL), "Night overlay draws full lit pane and silhouette at night")

	# EveningPaint owns a single glow per occupied tower: before, during, and after drag,
	# none for an empty tower in the same scene, and turns off when the last visitor leaves mid-drag.
	const Atmosphere := preload("res://scripts/atmosphere.gd")
	var empty_tower := preload("res://scripts/observatory.gd").new()
	empty_tower.world = world
	empty_tower.position = AT + Vector2(220, 0)
	world.add_child(empty_tower)
	world._features.append(empty_tower)
	var paint := Atmosphere.EveningPaint.new()
	paint.world = world
	var view_rect := Rect2(-2000, -2000, 6000, 6000)

	var rec_before := _DrawRecorder.new()
	paint.draw_observatory_glows(rec_before, view_rect, 1.0, 1.0)
	t._check(rec_before.count_color(Art.DOOR_LIT) == 1, "EveningPaint draws exactly one glow before drag (none for empty tower)")

	world._select_tool(Action.HAND)
	world._begin_feature(tower.door_global(), tower)
	var preview = world._feature_preview
	t._check(preview != null and preview.preview_of == tower and preview.is_occupied(), "Dragging an occupied tower links preview to original live occupancy")
	preview.position += Vector2(100, 0)
	preview.step(0.016)
	var rec_drag := _DrawRecorder.new()
	paint.draw_observatory_glows(rec_drag, view_rect, 1.0, 1.0)
	var expected_pos: Vector2 = (world.get_canvas_transform() * preview.global_transform) * Art.DOOR_WINDOW_POS
	t._check(rec_drag.count_rgb(Art.DOOR_LIT) == 1 and rec_drag.has_rgb_circle_at(Art.DOOR_LIT, expected_pos) and is_equal_approx(rec_drag.count_rgb_max_alpha(Art.DOOR_LIT), preview.modulate.a), "EveningPaint draws exactly one glow during drag, at the preview")

	# Invalid drag dims the glow via the preview's own modulate.a.
	preview.modulate.a = 0.5
	var rec_dim := _DrawRecorder.new()
	paint.draw_observatory_glows(rec_dim, view_rect, 1.0, 1.0)
	t._check(rec_dim.count_rgb_max_alpha(Art.DOOR_LIT) <= 0.51, "EveningPaint dims the preview glow by preview modulate.a")
	preview.modulate.a = 1.0

	# Last visitor leaves during the drag -> preview goes dark and redraws.
	var visitors := _inside_of(world)
	for v in visitors:
		v.place(world._cargo_layer, Vector2(0, 0), false)
		v.play_slot = ""
		v.show()
	preview.step(0.016)
	t._check(not preview.is_occupied() and not preview._was_occupied, "Preview updates live occupancy when last visitor leaves during drag")
	var rec_left := _DrawRecorder.new()
	paint.draw_observatory_glows(rec_left, view_rect, 1.0, 1.0)
	t._check(rec_left.count_color(Art.DOOR_LIT) == 0, "EveningPaint draws no glow when last visitor leaves during drag")

	# Restore visitor and cancel drag -> glow returns cleanly to the original (still 1).
	for v in visitors:
		v.place(tower, tower.door_local(), false)
		v.play_slot = Cargo.TOWER
		v.hide()
	world._cancel_interaction()
	var rec_after := _DrawRecorder.new()
	paint.draw_observatory_glows(rec_after, view_rect, 1.0, 1.0)
	var orig_pos: Vector2 = (world.get_canvas_transform() * tower.global_transform) * Art.DOOR_WINDOW_POS
	t._check(rec_after.count_color(Art.DOOR_LIT) == 1 and rec_after.has_circle_at(Art.DOOR_LIT, orig_pos), "EveningPaint draws one glow at the original after cancelling drag")
	paint.free()
	world._features.erase(empty_tower)
	empty_tower.free()

	# Paused game still updates the 2D occupancy dirty flag in step() (e.g. after Undo/load).
	var psetup: Array = await _world_with_tower(t, 1)
	world = psetup[0]
	tower = psetup[1]
	var paused_fig = world._cargo[0]
	world.set_simulation_paused(true)
	tower.step(0.016)
	t._check(not tower._was_occupied, "Paused empty tower tracks unoccupied state")
	paused_fig.place(tower, tower.door_local(), false)
	paused_fig.play_slot = Cargo.TOWER
	paused_fig.hide()
	tower.step(0.016)
	t._check(tower.is_occupied() and tower._was_occupied, "Paused tower updates 2D occupancy state immediately when a figure enters")


class _DrawRecorder extends RefCounted:
	var colors: Array[Color] = []
	var circles: Array = []

	func draw_colored_polygon(_pts: PackedVector2Array, color: Color) -> void:
		colors.append(color)

	func draw_line(_a: Vector2, _b: Vector2, color: Color, _w := -1.0, _aa := false) -> void:
		colors.append(color)

	func draw_polyline(_pts: PackedVector2Array, color: Color, _w := -1.0, _aa := false) -> void:
		colors.append(color)

	func draw_circle(pos: Vector2, _r: float, color: Color, _filled := true, _w := -1.0, _aa := false) -> void:
		colors.append(color)
		circles.append([pos, color])

	func draw_style_box(_box: StyleBox, _rect: Rect2) -> void:
		pass

	func has_color(target: Color) -> bool:
		for c in colors:
			if c.is_equal_approx(target): return true
		return false

	func count_rgb(target: Color) -> int:
		var n := 0
		for c in colors:
			if is_equal_approx(c.r, target.r) and is_equal_approx(c.g, target.g) and is_equal_approx(c.b, target.b): n += 1
		return n

	func has_rgb_circle_at(target: Color, pos: Vector2) -> bool:
		for entry in circles:
			var c: Color = entry[1]
			if is_equal_approx(c.r, target.r) and is_equal_approx(c.g, target.g) and is_equal_approx(c.b, target.b) and entry[0].distance_to(pos) < 0.5: return true
		return false

	func count_color(target: Color) -> int:
		var n := 0
		for c in colors:
			if c.is_equal_approx(target): n += 1
		return n

	func has_circle_at(target: Color, pos: Vector2) -> bool:
		for entry in circles:
			if entry[1].is_equal_approx(target) and entry[0].distance_to(pos) < 0.5: return true
		return false

	func count_rgb_max_alpha(target: Color) -> float:
		var m := 0.0
		for c in colors:
			if is_equal_approx(c.r, target.r) and is_equal_approx(c.g, target.g) and is_equal_approx(c.b, target.b):
				m = maxf(m, c.a)
		return m

	func max_alpha() -> float:
		var m := 0.0
		for c in colors:
			m = maxf(m, c.a)
		return m
