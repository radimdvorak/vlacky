extends RefCounted
const Main := preload("res://scripts/main.gd")
const Action := Main.Toolbar.Action
const Support := preload("res://tests/test_support.gd")


static func run(t) -> void:
	await t._fresh()
	var world = t._world
	t._tool(Action.COTTAGE)
	t._stroke([Vector2(700, 350)])
	t._check(world._features.size() == 1 and world._features[0].is_house(), "House tool places a cottage")
	if world._features.size() != 1: return
	var house = world._features[0]
	t._tool(Action.PERSON)
	t._stroke([Vector2(300, 300)])
	t._tool(Action.PERSON)
	t._stroke([Vector2(300, 450)])
	t._check(world._cargo.size() == 2 and house.resident() == null and house.door_hint == 0, "An empty house shows no resident and no door hint")
	if world._cargo.size() != 2: return
	var first = world._cargo[0]
	var second = world._cargo[1]
	var first_start: Vector2 = first.global_position

	# While carried, the free door invites and lights up under the finger.
	t._mouse(true, t._screen(first_start))
	var motion := InputEventMouseMotion.new()
	motion.position = t._screen(Vector2(450, 250))
	t.root.push_input(motion, true)
	t._check(house.door_hint == 1, "A carried character makes a free door show its ring")
	motion = InputEventMouseMotion.new()
	motion.position = t._screen(house.to_global(Vector2(0, -10)))
	t.root.push_input(motion, true)
	t._check(house.door_hint == 2, "Hovering the house lights its door")
	t._mouse(false, t._screen(house.to_global(Vector2(0, -10))))
	Support.settle_animations(t)
	t._check(house.resident() == first and first.inside() and not first.visible and house.door_hint == 0, "Dropping a character on the house sends it indoors")
	t._check(first in world._cargo and first.get_parent() == house, "The resident stays in the world's cargo, owned by the house")
	var poses: Array = world.world_state.read_payloads()
	var drawn := false
	for pose in poses: drawn = drawn or pose.id == first.get_instance_id()
	t._check(not drawn, "A resident indoors is not drawn in the 3D view")

	# A house holds one resident; the second is returned where it came from.
	var second_start: Vector2 = second.global_position
	t._stroke([second_start, house.to_global(Vector2(0, -10))])
	Support.settle_animations(t)
	t._check(house.resident() == first and second.get_parent() == world._cargo_layer and second.global_position.distance_to(second_start) < 2.0, "An occupied house refuses a second character")

	# Someone home: the doorway is open with their head; a tap lets them out in front.
	world._cargo.erase(second)
	second.hide()
	var door: Vector2 = house.door_global()
	var exit_spot: Vector2 = house.exit_global()
	t._tap_world(house.to_global(Vector2(0, -15)))
	t._check(house.resident() == null and first.visible and not first.inside(), "Tapping an occupied house lets the resident out")
	Support.settle_animations(t)
	t._check(first.get_parent() == world._cargo_layer and first.global_position.distance_to(exit_spot) < 2.0 and door.distance_to(exit_spot) > 20.0, "The resident stops in front of the door")
	t._check(first in world._cargo, "The resident is an ordinary character again")
	# The released character can be carried like any other, and can go home again.
	t._stroke([first.global_position, house.to_global(Vector2(0, -10))])
	Support.settle_animations(t)
	t._check(house.resident() == first and first.inside(), "A character that came out can go back in")

	# History and saving.
	world._undo_last_track()
	Support.settle_animations(t)
	t._check(house.resident() == null and first.visible and first.get_parent() == world._cargo_layer, "Undo brings the character out again")
	world._redo_last_action()
	Support.settle_animations(t)
	t._check(house.resident() == first and not first.visible, "Redo sends it indoors again")
	var saved := Main.WorldStore.capture(world)
	var records: Array = saved.cargo.filter(func(record): return record.parent == "house")
	t._check(Main.WorldStore.validate(saved) and records.size() == 1, "A save with a resident indoors validates")
	var bad: Dictionary = saved.duplicate(true)
	var twin: Dictionary = records[0].duplicate(true)
	bad.cargo.append(twin)
	t._check(not Main.WorldStore.validate(bad), "A save rejects two residents in one house")
	bad = saved.duplicate(true)
	for record in bad.cargo:
		if record.parent == "house": record.feature = 99
	t._check(not Main.WorldStore.validate(bad), "A save rejects a resident of a missing house")
	var old: Dictionary = saved.duplicate(true)
	old.version = 30
	old.cargo = old.cargo.filter(func(record): return record.parent != "house")
	t._check(Main.WorldStore.validate(Main.WorldStore._upgrade(old)), "Version 30 worlds migrate without residents")
	# A broken home in a save is refused.
	var broken_home: Dictionary = saved.duplicate(true)
	broken_home.cargo[0].home = 999
	t._check(not Main.WorldStore.validate(broken_home), "A save rejects a home that is not in the world")
	broken_home = saved.duplicate(true)
	broken_home.cargo[0].home = -5
	t._check(not Main.WorldStore.validate(broken_home), "A save rejects a home below the list")
	broken_home = saved.duplicate(true)
	broken_home.features[0].kind = "lamp"
	t._check(not Main.WorldStore.validate(broken_home), "A save rejects a home that is not a house")
	await t._fresh()
	world = t._world
	Main.WorldStore.restore(world, saved)
	house = world._features[0]
	var restored = house.resident()
	t._check(restored != null and restored.inside() and not restored.visible, "Reloading keeps the resident indoors and hidden")
	if restored == null: return

	# The house moves with its resident; deleting it leaves the resident outside.
	var before_door: Vector2 = house.door_global()
	t._stroke([house.to_global(Vector2(0, -15)), house.to_global(Vector2(0, -15)) + Vector2(120, 40)])
	t._check(house.resident() == restored and house.door_global().distance_to(before_door + Vector2(120, 40)) < 4.0, "Moving the house carries its resident along")
	var trash: Vector2 = world._screen_to_world(world._toolbar._remove.get_global_rect().get_center())
	t._stroke([house.to_global(Vector2(0, -15)), trash])
	Support.settle_animations(t)
	t._check(house not in world._features and restored in world._cargo and restored.visible and restored.get_parent() == world._cargo_layer, "Deleting a house sets its resident on the meadow")
	world._undo_last_track()
	Support.settle_animations(t)
	t._check(house in world._features and house.resident() == restored and not restored.visible, "Undo restores the house with its resident indoors")

	# The thought bubble: only for a character in front of a house, only for a place that exists.
	await t._fresh()
	world = t._world
	t._tool(Action.COTTAGE)
	t._stroke([Vector2(520, 330)])
	var cottage = world._features[0]
	var front: Vector2 = cottage.exit_global()
	t._tool(Action.PERSON)
	t._stroke([front])
	t._tool(Action.PERSON)
	t._stroke([front + Vector2(420, 120)])
	var near_person = world._cargo[0]
	var far_person = world._cargo[1]
	world._refresh_wishes()
	t._check(near_person.wish == "" and far_person.wish == "house", "Away from the door a figure wishes for the free house")
	t._tool(Action.PLAYGROUND)
	t._stroke([Vector2(900, 520)])
	world._refresh_wishes()
	t._check(near_person.wish == "playground" and far_person.wish == "playground", "With a playground both characters want to go there, also away from a door")
	t._tool(Action.GARDEN)
	t._stroke([Vector2(900, 150)])
	world._refresh_wishes()
	t._check(near_person.wish in ["playground", "garden"] and far_person.wish in ["playground", "garden"], "With both places each character wishes for one that exists")
	var chosen: String = near_person.wish
	world._refresh_wishes()
	t._check(near_person.wish == chosen, "The wish is stable between refreshes")
	var garden_feature = world._features.filter(func(feature): return feature.kind == "garden")[0]
	world._features.erase(garden_feature)
	garden_feature.hide()
	world._refresh_wishes()
	t._check(near_person.wish == "playground" and far_person.wish == "playground", "A removed garden is no longer wished for")
	var playground_feature = world._features.filter(func(feature): return feature.kind == "playground")[0]
	world._features.erase(playground_feature)
	playground_feature.hide()
	world._refresh_wishes()
	t._check(near_person.wish == "" and far_person.wish == "house", "With no play place the loose figure wishes for the free house")
	world._features.append(playground_feature)
	playground_feature.show()
	world._refresh_wishes()
	t._check(near_person.wish == "playground" and far_person.wish == "playground", "The bubbles return when a place exists again")
	# A full playground is not wished for, at a door or on the ground.
	var fillers: Array = []
	for slot in playground_feature.Art.SLOTS:
		var filler := Main.Cargo.new()
		filler.character_kind = "person"
		filler.person_color = Main.TRAIN_COLORS[world._cargo.size() % Main.TRAIN_COLORS.size()]
		world._cargo_layer.add_child(filler)
		world._cargo.append(filler)
		playground_feature.attach(filler, slot)
		fillers.append(filler)
	world._refresh_wishes()
	t._check(near_person.wish == "" and far_person.wish == "house", "A full playground is not wished for")
	var bench_filler = fillers.filter(func(filler): return filler.play_slot == "bench")[0]
	bench_filler.place(world._cargo_layer, Vector2(200, 700), false)
	world._refresh_wishes()
	t._check(near_person.wish == "playground" and far_person.wish == "playground", "A freed place brings the wish back")
	for filler in fillers:
		filler.visible = false
		world._cargo.erase(filler)
		filler.queue_free()
	# Zoomed out, the bubble grows so it stays as readable on screen as at 100 %.
	t._check(is_equal_approx(near_person.wish_scale, 1.0), "At 100 percent the bubble has its normal size")
	world._zoom_at(Vector2(640, 360), 0.4)
	world._process(0.0)
	t._check(is_equal_approx(near_person.wish_scale, 2.5), "Zoomed out to 40 percent the bubble is 2.5 times larger")
	world._zoom_at(Vector2(640, 360), 2.0)
	world._process(0.0)
	t._check(is_equal_approx(near_person.wish_scale, 1.0), "Zoomed in the bubble keeps its normal size")
	world._zoom_at(Vector2(640, 360), 1.0)
	world._process(0.0)
	# Picking the character up clears it at once; indoors there is none.
	t._mouse(true, t._screen(near_person.global_position))
	t._check(near_person.wish == "", "A carried character shows no bubble")
	t._mouse(false, t._screen(near_person.global_position))
	world._refresh_wishes()
	t._stroke([near_person.global_position, cottage.to_global(Vector2(0, -10))])
	Support.settle_animations(t)
	world._refresh_wishes()
	t._check(cottage.resident() == near_person and near_person.wish == "", "A character indoors shows no bubble")
	# A house that already has its resident is not taken over at the door.
	var guest := Main.Cargo.new()
	guest.character_kind = "person"
	world._cargo_layer.add_child(guest)
	world._cargo.append(guest)
	guest.place(world._cargo_layer, world._cargo_layer.to_local(cottage.exit_global()), false)
	world._refresh_wishes()
	t._check(cottage.resident() == near_person and guest.home != cottage, "An occupied house is not taken as home by a figure at its door")
	# A figure standing on a footpath or elsewhere on the ground also wishes for a place.
	await t._fresh()
	world = t._world
	t._tool(Action.PLAYGROUND)
	t._stroke([Vector2(900, 520)])
	world._walkways.paths.append(PackedVector2Array([Vector2(240, 300), Vector2(760, 300)]))
	world._walkways.refresh()
	t._tool(Action.PERSON)
	t._stroke([Vector2(480, 300)])
	var path_walker = world._cargo[0]
	world._refresh_wishes()
	t._check(path_walker.wish == "playground", "A figure standing on a footpath wishes for the playground")
	var path_park = world._features[0]
	world._walkways.paths.append(PackedVector2Array([path_walker.global_position, Vector2(820, 300), path_park.position + Vector2(-260, -160), path_park.position + Vector2(-300, 295), path_park.to_global(Vector2(0, 115.0))]))
	world._walkways.refresh()
	var path_engine = world._walks
	path_engine.set_process(false)
	t._check(path_engine.start(path_walker), "A figure on a footpath sets off for its wish")
	world._refresh_wishes()
	t._check(path_walker.is_moving() and path_walker.wish == "playground" and is_equal_approx(path_walker.wish_alpha(), Main.Cargo.WISH_WALK_ALPHA), "The wish stays visible and fainter while walking")
	path_walker.place(world._cargo_layer, Vector2(320, 650), false)
	world._refresh_wishes()
	t._check(path_walker.wish == "playground" and is_equal_approx(path_walker.wish_alpha(), 1.0), "A figure elsewhere on the ground still wishes for it")
	# With only a house, a figure that belongs to it wishes to go home.
	await t._fresh()
	world = t._world
	t._tool(Action.COTTAGE)
	t._stroke([Vector2(520, 330)])
	var home_anywhere = world._features[0]
	t._tool(Action.PERSON)
	t._stroke([Vector2(300, 600)])
	var homing = world._cargo[0]
	homing.home = home_anywhere
	world._refresh_wishes()
	t._check(homing.wish == "house", "Without a playground or garden a figure with a home wishes to go home")
	# A figure with nowhere to go and no home keeps a quiet head.
	homing.home = null
	world._refresh_wishes()
	t._check(homing.wish == "house", "A figure without a home can wish for a free house")
	# Playing for a while: the figure wishes to go home.
	await t._fresh()
	world = t._world
	t._tool(Action.COTTAGE)
	t._stroke([Vector2(520, 330)])
	var home = world._features[0]
	t._tool(Action.PLAYGROUND)
	t._stroke([Vector2(900, 520)])
	var park = world._features.filter(func(feature): return feature.kind == "playground")[0]
	t._tool(Action.PERSON)
	t._stroke([home.exit_global()])
	var player = world._cargo[0]
	world._refresh_wishes()
	t._check(player.home == home, "A figure in front of a house belongs to it")
	# Now it plays on the swing.
	player.place(park, park.Art.project(park.slot_pose("swing")), false)
	player.play_slot = "swing"
	player.play_time = 0.0
	park.refresh()
	t._check(player.play_slot == "swing" and player.play_time == 0.0, "A figure on the swing starts playing")
	world._process(6.0)
	t._check(player.play_time > 5.0, "The time a figure plays passes")
	world._refresh_wishes()
	t._check(player.wish == "", "A playing figure does not wish for a home yet")
	world._process(Main.PLAY_WISH_SECONDS)
	world._refresh_wishes()
	t._check(player.wish == "house", "After a long play the figure wishes to go home")
	# The time it played survives saving.
	var played := Main.WorldStore.capture(world)
	t._check(Main.WorldStore.validate(played), "A save of a playing figure validates")
	await t._fresh()
	world = t._world
	Main.WorldStore.restore(world, played)
	var reloaded = world._cargo[0]
	t._check(reloaded.play_time > 5.0 and reloaded.play_slot == "swing", "Reloading keeps the figure playing for as long as it had")
	world._refresh_wishes()
	t._check(reloaded.wish == "house", "The reloaded figure still wishes to go home")
	player = reloaded
	home = world._features.filter(func(feature): return feature.is_house())[0]
	t._check(player.home == home, "The reloaded figure still belongs to its house")
	# A pause stops the time it plays.
	world.simulation_paused = true
	var playing: float = player.play_time
	world._process(5.0)
	t._check(is_equal_approx(player.play_time, playing), "A pause stops the time a figure plays")
	world.simulation_paused = false
	# Without a house in the world there is nobody to go home to.
	var bin: Vector2 = world._screen_to_world(world._toolbar._remove.get_global_rect().get_center())
	t._stroke([home.to_global(Vector2(0, -15)), bin])
	Support.settle_animations(t)
	world._refresh_wishes()
	t._check(player.wish == "", "Without a house the figure wishes for nothing")
	t._check(player.home == null, "The deleted house is not the figure's home any more")
	world._undo_last_track()
	Support.settle_animations(t)
	world._refresh_wishes()
	t._check(player.wish == "house", "The wish for home returns with the house")
	# Carrying the figure clears the wish at once.
	t._mouse(true, t._screen(player.global_position))
	t._check(player.wish == "", "A carried figure shows no wish")
	t._mouse(false, t._screen(player.global_position))

	# A touched figure answers: a small reaction, never the same twice in a row.
	await t._fresh()
	world = t._world
	t._tool(Action.PERSON)
	t._stroke([Vector2(400, 300)])
	var answerer = world._cargo[0]
	t._check(answerer.react_time == 0.0 and answerer.react_variant == -1, "A new figure waits quietly")
	t._mouse(true, t._screen(answerer.global_position))
	t._check(answerer.react_time > 0.0 and not answerer.react_kind.is_empty(), "A touched figure answers with a reaction")
	var first_variant: int = answerer.react_variant
	t._mouse(false, t._screen(answerer.global_position))
	answerer.react()
	t._check(answerer.react_variant != first_variant, "The same reaction never follows itself")
	answerer._process(1.0)
	t._check(answerer.react_time == 0.0 and answerer.react_kind.is_empty(), "The reaction ends by itself")
	t._check(not answerer.is_processing(), "A quiet figure sleeps again")
	# The wishes alternate: the playground first, the garden next, and the wish
	# for home in between does not skip the turn.
	await t._fresh()
	world = t._world
	t._tool(Action.COTTAGE)
	t._stroke([Vector2(400, 300)])
	var two_places = world._features[0]
	t._tool(Action.PLAYGROUND)
	t._stroke([Vector2(900, 300)])
	t._tool(Action.GARDEN)
	t._stroke([Vector2(900, 600)])
	t._tool(Action.PERSON)
	t._stroke([Vector2(300, 500)])
	var wanderer = world._cargo[0]
	wanderer.place(world._cargo_layer, two_places.exit_global(), false)
	world._refresh_wishes()
	var first_wish: String = wanderer.wish
	t._check(first_wish in ["playground", "garden"], "A figure in front of the house wishes for a place that exists")
	wanderer.play_slot = "swing"
	wanderer.play_time = Main.PLAY_WISH_SECONDS
	world._refresh_wishes()
	t._check(wanderer.wish == "house", "A figure that played long enough wishes to go home")
	wanderer.play_slot = ""
	wanderer.place(world._cargo_layer, two_places.exit_global(), false)
	world._refresh_wishes()
	t._check(wanderer.wish != first_wish and wanderer.wish in ["playground", "garden"], "The next wish names the other place")
	# A figure walking past a free house does not take it as home.
	wanderer.home = null
	wanderer.place(world._cargo_layer, two_places.exit_global(), false)
	wanderer.walk_to(wanderer.position + Vector2(160, 0), 2.0)
	world._refresh_wishes()
	t._check(wanderer.is_moving() and wanderer.home == null, "A walking figure does not take a house it only passes")
	wanderer.place(world._cargo_layer, Vector2(300, 500), false)
	world._refresh_wishes()
	# A figure that rides in a vehicle wishes for nothing, even when the
	# vehicle passes a house.
	wanderer.reparent(two_places, false)
	world._refresh_wishes()
	t._check(wanderer.wish == "", "A figure that rides in a vehicle wishes for nothing")
	wanderer.reparent(world._cargo_layer, false)
	world._refresh_wishes()
	t._check(wanderer.wish != "", "Back on the ground it wishes again")
	# A figure without a house of its own takes the nearest free one.
	wanderer.home = null
	wanderer.play_slot = "swing"
	wanderer.play_time = Main.PLAY_WISH_SECONDS
	world._refresh_wishes()
	t._check(wanderer.wish == "house", "A figure without a house of its own still wishes to go home")
	# It looks for a free house to walk to, not only for the one it lost.
	var doors: Array = world._walks._goals(wanderer)
	t._check(doors.size() == 1 and doors[0].slot == "door", "The figure looks for a door to walk to")
	t._check(doors[0].feature == two_places.get_instance_id(), "Without a house of its own it walks to the free one")
	# The figure that wishes to go home walks there by itself along a footpath.
	await t._fresh()
	world = t._world
	t._tool(Action.COTTAGE)
	t._stroke([Vector2(520, 330)])
	var house2 = world._features[0]
	t._tool(Action.PLAYGROUND)
	t._stroke([Vector2(900, 520)])
	var yard = world._features.filter(func(feature): return feature.kind == "playground")[0]
	t._tool(Action.PERSON)
	t._stroke([house2.exit_global()])
	var walker = world._cargo[0]
	world._refresh_wishes()
	t._check(walker.home == house2, "The figure in front of the house belongs to it")
	walker.place(yard, yard.Art.project(yard.slot_pose("swing")), false)
	walker.play_slot = "swing"
	world._process(Main.PLAY_WISH_SECONDS)
	world._refresh_wishes()
	t._check(walker.wish == "house", "The playing figure wishes to go home")
	# A footpath from the playground gate to the door: the figure walks home by itself.
	var yard_gate: Vector2 = yard.to_global(Vector2(0, 115.0))
	world._walkways.paths.append(PackedVector2Array([walker.global_position, yard_gate, yard_gate + Vector2(-260, 140), house2.door_global()]))
	world._walkways.refresh()
	var walks = world._walks
	walks.set_process(false)
	for i in 12: walks._process(0.5)
	t._check(walker.is_moving() or walker.inside(), "The figure leaves the playground and walks home by itself")
	for i in 160:
		Support.advance_animations(t, 0.5)
		if walker.inside(): break
	t._check(walker.inside() and walker.get_parent() == house2, "The figure walks to the door and goes inside")

	# A figure placed in the meadow without a home can choose and enter a free house.
	await t._fresh()
	world = t._world
	t._tool(Action.COTTAGE)
	t._stroke([Vector2(700, 330)])
	var free_house = world._features[0]
	t._tool(Action.PERSON)
	t._stroke([Vector2(300, 450)])
	var loose = world._cargo[0]
	world._walks.set_process(false)
	world._refresh_wishes()
	t._check(loose.home == null and loose.wish == "house", "A loose figure wishes for a free house")
	world._walkways.paths.append(PackedVector2Array([loose.global_position, free_house.door_global()]))
	world._walkways.refresh()
	t._check(world._walks.start(loose), "A loose figure sets off for a free house")
	for i in 160:
		Support.advance_animations(t, 0.5)
		if loose.inside(): break
	t._check(loose.inside() and loose.get_parent() == free_house, "A loose figure reaches the free house")

	# A figure leaving a house must not return just because the yard is unreachable.
	await t._fresh()
	world = t._world
	t._tool(Action.COTTAGE)
	t._stroke([Vector2(520, 330)])
	var door_house = world._features[0]
	t._tool(Action.PLAYGROUND)
	# Clear of the bottom toolbar, which grows with every new tool group.
	t._stroke([Vector2(1050, 450)])
	t._check(world._features.any(func(feature): return feature.kind == "playground"), "The unreachable playground is built away from the toolbar")
	t._tool(Action.PERSON)
	t._stroke([door_house.exit_global()])
	var departing = world._cargo[0]
	world._walks.set_process(false)
	world._refresh_wishes()
	world._walkways.paths.append(PackedVector2Array([departing.global_position, door_house.door_global()]))
	world._walkways.refresh()
	t._check(departing.wish == "playground" and not world._walks.start(departing) and not departing.inside(), "An unreachable playground does not send a figure straight back indoors")
