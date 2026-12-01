extends RefCounted
const Main := preload("res://scripts/main.gd")
const Action := Main.Toolbar.Action
const Support := preload("res://tests/test_support.gd")

static func run(t) -> void:
	await t._fresh()
	var world = t._world
	t._tool(Action.GARDEN)
	t._stroke([Vector2(600,350)])
	t._check(world._features.size() == 1 and world._features[0].kind == "garden" and world._tool == Action.HAND,"Garden tool places a plot and returns to hand")
	if world._features.size() != 1: return
	var garden = world._features[0]
	t._check(garden.Art.TREE_SITES.size() == 2 and garden.Art.BEDS.size() == 2,"Garden has two trees and two beds")
	var before: Transform2D = garden.transform
	t._stroke([garden.to_global(Vector2(-105,59)),garden.to_global(Vector2(-105,59))+Vector2(-80,15)])
	t._check(garden.transform != before,"Hand moves the entire garden")
	world._undo_last_track()
	t._check(garden.transform == before,"Undo restores garden placement")
	world._house_rotation.select_house(garden)
	var handle: Vector2 = world._house_rotation.handle_position()
	t._stroke([handle])
	t._check(is_equal_approx(garden.rotation,PI/4),"Garden rotates with the ordinary house handle")
	world._undo_last_track()
	world._redo_last_action()
	t._check(is_equal_approx(garden.rotation,PI/4),"Redo restores rotated garden")
	world._undo_last_track()
	var start: Vector2 = garden.to_global(Vector2(-105,59))
	var trash: Vector2 = world._screen_to_world(world._toolbar._remove.get_global_rect().get_center())
	t._stroke([start,trash])
	t._check(garden not in world._features,"Garden can be dropped into trash")
	world._undo_last_track()
	t._check(garden in world._features,"Undo restores trashed garden")
	var snapshot := Main.WorldStore.capture(world)
	t._check(Main.WorldStore.validate(snapshot),"Garden snapshot validates")
	await t._fresh()
	world = t._world
	Main.WorldStore.restore(world,snapshot)
	t._check(world._features.size() == 1 and world._features[0] is Main.Garden,"Save restore constructs a real garden")
	var old: Dictionary = snapshot.duplicate(true)
	old.version = 28
	old.features.clear()
	t._check(Main.WorldStore.validate(Main.WorldStore._upgrade(old)),"Version 28 migrates without adding a garden")
	# Both placement directions protect plots, not merely previews over roads.
	var center: Vector2 = world._features[0].position
	t._check(world._roads.footprint_blocked(world._features[0],Rect2(-1,-1,2,2)) == false,"Garden ignores its own placement footprint")
	t._tool(Action.COTTAGE)
	t._stroke([center])
	t._check(world._features.size() == 1,"House cannot be placed in garden")
	t._tool(Action.GARDEN)
	t._stroke([center])
	t._check(world._features.size() == 1,"Garden cannot overlap another plot")
	t._tool(Action.TRACK)
	t._stroke([center-Vector2(250,0),center+Vector2(250,0)])
	t._check(world._tracks.is_empty(),"Rails cannot be drawn through an existing garden")
	t._tool(Action.ROAD)
	t._stroke([center-Vector2(250,0),center+Vector2(250,0)])
	t._check(world._roads.paths.is_empty(),"Roads cannot be drawn through an existing garden")
	t._tool(Action.STREAM)
	t._stroke([center-Vector2(250,0),center+Vector2(250,0)])
	t._check(world._streams.paths.is_empty(),"Water cannot be drawn through an existing garden")
	await t._fresh()
	world = t._world
	t._tool(Action.ROAD)
	t._stroke([Vector2(200,350),Vector2(1000,350)])
	t._tool(Action.GARDEN)
	t._stroke([Vector2(600,350)])
	t._check(world._features.is_empty(),"Garden cannot be placed over an existing road")
	# Characters in the garden: a scripted watering walk along a bed, and the bench.
	await t._fresh()
	world = t._world
	t._tool(Action.GARDEN)
	t._stroke([Vector2(600,350)])
	var plot = world._features[0]
	var bed_center: Vector2 = plot.to_global(plot.Art.project(Vector3(plot.Art.BEDS[0].x,plot.Art.BEDS[0].y,0)))
	t._tool(Action.PERSON)
	t._stroke([bed_center])
	t._check(world._cargo.size() == 1 and world._cargo[0].play_slot == "bed_a" and plot.is_processing(),"A character put on a bed starts watering it")
	if world._cargo.size() != 1: return
	var gardener = world._cargo[0]
	plot.set_process(false)
	var start_x: float = gardener.position.x
	plot.step(1.0)
	t._check(is_equal_approx(gardener.play_progress,0.2) and gardener.position.x > start_x,"The watering walk moves along the bed")
	t._check(plot._fx != null and plot.payload_pose(gardener).z >= 0.0,"The can and water drops are drawn on their own layer")
	world.simulation_paused = true
	var held: Vector2 = gardener.position
	plot.step(1.0)
	t._check(gardener.position == held,"Pause freezes the watering walk")
	world.simulation_paused = false
	var mid := Main.WorldStore.capture(world)
	t._check(Main.WorldStore.validate(mid),"A save during watering validates")
	var broken: Dictionary = mid.duplicate(true)
	broken.cargo[0].progress = 2
	t._check(not Main.WorldStore.validate(broken),"A save rejects an invalid watering progress")
	broken = mid.duplicate(true)
	broken.cargo.append(broken.cargo[0].duplicate(true))
	t._check(not Main.WorldStore.validate(broken),"A save rejects two characters on one bed")
	await t._fresh()
	world = t._world
	Main.WorldStore.restore(world,mid)
	plot = world._features[0]
	gardener = world._cargo[0]
	t._check(gardener.play_slot == "bed_a" and is_equal_approx(gardener.play_progress,0.2) and plot.is_processing(),"Reloading resumes the watering walk")
	plot.set_process(false)
	plot.step(10.0)
	var finish: Vector2 = plot.Art.project(plot.Art.slot_pose("bed_a",1.0))
	t._check(gardener.play_slot == "" and gardener.position.distance_to(finish) < 0.01,"The walk ends at the end of the bed")
	# Under snow the character only walks past: no water, but the same walk.
	world._season = "winter"
	t._check(not plot.shows_water(),"No water is poured in winter")
	var slot_pose_before: Vector3 = plot.Art.slot_pose("bed_b",0.0)
	t._tool(Action.PERSON)
	t._stroke([plot.to_global(plot.Art.project(Vector3(plot.Art.BEDS[1].x,plot.Art.BEDS[1].y,0)))])
	var walker = world._cargo.filter(func(item): return item.play_slot == "bed_b")[0]
	plot.set_process(false)
	plot.step(2.0)
	t._check(walker.play_progress > 0.3 and walker.position.x > plot.Art.project(slot_pose_before).x,"In winter the character still walks along the bed")
	var dry_growth: float = plot.growth[1]
	plot.step(10.0)
	t._check(walker.play_slot == "","The winter walk ends like the summer one")
	t._check(plot.wet[1] <= 0.0 and is_equal_approx(plot.growth[1],dry_growth),"The winter walk leaves the bed dry and the growth alone")
	world._season = "summer"
	t._check(plot.shows_water(),"Water returns with the warm seasons")
	# Carry the gardener to the bench: seated, upright, and raised in 3D.
	var bench: Vector2 = plot.to_global(plot.Art.project(plot.Art.slot_pose("bench")))
	t._stroke([gardener.global_position,bench])
	Support.settle_animations(t)
	t._check(gardener.play_slot == "bench" and gardener.get_parent() == plot,"A character carried to the bench sits down")
	plot.rotation = PI / 4
	plot.refresh()
	t._check(is_equal_approx(gardener.rotation,-plot.global_rotation),"A seated character stays upright when the garden turns")
	var raised := false
	for pose in world.world_state.read_payloads(): raised = raised or (pose.id == gardener.get_instance_id() and pose.height > 0.3)
	t._check(raised,"The bench lifts the character in the 3D view")
	# Deleting the garden leaves the character standing on the meadow.
	var seat_pose: Vector3 = plot.Art.slot_pose("bench")
	var seat: Vector2 = plot.to_global(Vector2(seat_pose.x,seat_pose.y))
	var bin: Vector2 = world._screen_to_world(world._toolbar._remove.get_global_rect().get_center())
	t._stroke([plot.to_global(Vector2(-105,-60)),bin])
	Support.settle_animations(t)
	t._check(plot not in world._features and gardener in world._cargo and gardener.get_parent() == world._cargo_layer and gardener.global_position.distance_to(seat) < 3.0,"Deleting the garden leaves its character on the meadow")
	# The carrot bed: it grows on its own, water only makes it faster, and a
	# ripe carrot can be picked into a crate.
	await t._fresh()
	world = t._world
	t._tool(Action.GARDEN)
	t._stroke([Vector2(600,350)])
	plot = world._features[0]
	var bed_point: Vector2 = plot.to_global(plot.Art.project(Vector3(plot.Art.BEDS[0].x,plot.Art.BEDS[0].y,0)))
	t._check(plot.growth[0] < 0.2 and plot.Art.stage_of(plot.growth[0]) == 0,"A new garden starts with a sown bed")
	t._check(plot.Art.growth_scale(0.0) < plot.Art.growth_scale(1.0),"The plants of the bed grow with it")
	plot.step(plot.Art.GROW_TIME)
	t._check(plot.growth[0] >= 1.0 and plot.Art.ripe(plot.growth[0]),"The bed ripens on its own")
	t._check(plot.growth[1] >= 1.0,"Both beds of the garden grow the same vegetable")
	# The carrot shows only at full growth, and the bed must repaint then.
	plot.growth[0] = plot.Art.STAGE_AT[3]
	plot._stage[0] = plot.Art.stage_of(plot.growth[0])
	plot.step(plot.Art.GROW_TIME)
	t._check(plot.growth[0] >= 1.0 and plot._stage[0] == plot.Art.stage_of(1.0) and plot.Art.stage_of(1.0) != plot.Art.stage_of(plot.Art.STAGE_AT[3]),"The bed notices the ripe carrot and repaints")
	plot.growth[0] = 0.0
	plot.step(plot.Art.GROW_TIME * 0.5)
	var dry: float = plot.growth[0]
	plot.wet[0] = plot.Art.WET_TIME
	plot.step(plot.Art.GROW_TIME * 0.1)
	t._check(plot.growth[0] > dry + 0.1,"Wet soil grows faster than dry soil")
	world._season = "winter"
	var frozen: float = plot.growth[0]
	plot.step(plot.Art.GROW_TIME)
	t._check(is_equal_approx(plot.growth[0],frozen),"Under snow the bed does not grow")
	world._season = "summer"
	# Watering leaves the soil wet and pushes the bed on.
	plot.growth[0] = 0.0
	t._tool(Action.COTTAGE)
	t._stroke([Vector2(300, 200)])
	t._tool(Action.PERSON)
	t._stroke([bed_point])
	var waterer = world._cargo[0]
	plot.set_process(false)
	plot.step(plot.Art.WATER_TIME + 0.1)
	t._check(waterer.play_slot == "" and plot.wet[0] > 0.0 and plot.growth[0] >= plot.Art.WATER_BOOST,"Watering wets the soil and feeds the bed")
	# The figure stays in the garden and, after a while, wants to go home.
	t._check(waterer.get_parent() == plot and waterer.play_slot.is_empty(),"The figure stays in the garden when the watering is done")
	world._process(Main.PLAY_WISH_SECONDS)
	world._refresh_wishes()
	t._check(waterer.wish == "house","A figure that stayed in the garden wishes to go home")
	# A ripe carrot is picked into a crate and the bed starts again.
	plot.growth[0] = 1.0
	var before_cargo: int = world._cargo.size()
	t._stroke([bed_point])
	var crate = world._cargo.back()
	t._check(world._cargo.size() == before_cargo + 1 and crate.produce == "carrot" and crate.character_kind.is_empty(),"A ripe carrot becomes a crate")
	t._check(plot.growth[0] == 0.0 and not plot.Art.ripe(plot.growth[0]) and plot.growth[1] >= 1.0,"The picked bed starts again from the seed and the other one keeps its carrots")
	t._check(crate.global_position.distance_to(bed_point) < 90.0,"The crate lies on the bed it was picked from")
	world._undo_last_track()
	t._check(world._cargo.size() == before_cargo and is_equal_approx(plot.growth[0],1.0),"Undo takes the carrot back into the bed")
	world._redo_last_action()
	t._check(world._cargo.size() == before_cargo + 1 and plot.growth[0] == 0.0,"Redo picks the carrot again")
	# The growth and the crate survive saving.
	plot.growth[0] = 0.42
	var grown := Main.WorldStore.capture(world)
	t._check(Main.WorldStore.validate(grown),"A garden with a growing bed saves")
	var bad_growth: Dictionary = grown.duplicate(true)
	bad_growth.features[0].growth = [2.0, 0.0]
	t._check(not Main.WorldStore.validate(bad_growth),"A save rejects an impossible growth")
	await t._fresh()
	world = t._world
	Main.WorldStore.restore(world,grown)
	plot = world._features[0]
	t._check(is_equal_approx(plot.growth[0],0.42) and world._cargo.size() == before_cargo + 1,"The growth and the harvested crate survive saving")
	await run_trees(t)


## The fruit trees: they grow and ripen by themselves, a figure waters them, a tap picks the
## apples into a crate, and the state survives saving (also from a garden saved before).
static func run_trees(t) -> void:
	await t._fresh()
	var world = t._world
	t._tool(Action.GARDEN)
	t._stroke([Vector2(600,350)])
	var plot = world._features[0]
	var Art = plot.Art
	t._check(plot.growth.size() == 4 and plot.growth[2] < 1.0 and not Art.ripe(plot.growth[2]), "A new garden has two trees whose fruit is not ripe yet")
	t._check(Art.is_plot("tree_a") and Art.produce_of("tree_b") == "apple" and Art.produce_of("bed_a") == "carrot", "Trees are plots that bear apples, beds bear carrots")
	plot.set_process(false)
	plot.step(Art.TREE_GROW_TIME)
	t._check(Art.ripe(plot.growth[2]) and Art.ripe(plot.growth[3]), "The fruit of the trees ripens on its own")
	# A figure put under a tree waters it and speeds the fruit up.
	plot.growth[2] = 0.3
	var tree_spot: Vector2 = plot.to_global(Art.project(Art.slot_pose("tree_a")))
	t._tool(Action.PERSON)
	t._stroke([tree_spot])
	var waterer = world._cargo[0]
	t._check(waterer.play_slot == "tree_a", "A figure dropped under a tree starts to water it")
	plot.step(Art.WATER_TIME + 0.1)
	t._check(waterer.play_slot == "" and plot.wet[2] > 0.0 and plot.growth[2] >= 0.3 + Art.WATER_BOOST - 0.001, "Watering wets the ground under the tree and feeds the fruit")
	# A ripe tree is picked with a tap: a crate with apples, and the tree starts again.
	plot.growth[2] = 1.0
	var fruit: Vector2 = plot.to_global(Art.fruit_point(0))
	t._check(plot.ripe_at(fruit) == "tree_a", "The ripe fruit can be tapped")
	var before: int = world._cargo.size()
	t._stroke([fruit])
	var crate = world._cargo.back()
	t._check(world._cargo.size() == before + 1 and crate.produce == "apple" and crate.character_kind.is_empty(), "A tap on the ripe fruit makes a crate of apples")
	t._check(plot.growth[2] < 0.1 and not Art.ripe(plot.growth[2]) and Art.ripe(plot.growth[3]), "The picked tree starts again and the other keeps its fruit")
	var data := Main.WorldStore.capture(world)
	t._check(Main.WorldStore.validate(data) and data.features[0].growth.size() == 4, "A garden with its trees saves")
	var broken: Dictionary = data.duplicate(true)
	broken.features[0].growth = [0.0, 0.0, 0.0]
	t._check(not Main.WorldStore.validate(broken), "A growth list of the wrong length is refused")
	var old: Dictionary = data.duplicate(true)
	old.features[0].growth = [0.4, 0.6]
	t._check(Main.WorldStore.validate(old), "A garden saved before the trees grew still loads")
	await t._fresh()
	world = t._world
	Main.WorldStore.restore(world, old)
	t._check(world._features[0].growth[2] >= 1.0 and world._features[0].growth[3] >= 1.0 and is_equal_approx(world._features[0].growth[0], 0.4), "Such a garden keeps its trees ripe, as they looked before")
