extends RefCounted
const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const ViewMode := preload("res://scripts/view3d/view_mode.gd")

static func run(t) -> void:
	t._world = await Support.fresh_world(t,t._world,true,true)
	var world = t._world
	world._select_tool(Main.Toolbar.Action.GARDEN)
	world._begin_feature(Vector2(370,400))
	world._finish_feature()
	world._clear_press()
	var garden = world._features[0]
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--garden-renders="): output = arg.trim_prefix("--garden-renders=")
	if not output.is_empty():
		for x in range(14,18):
			for y in range(2,5): world._landscape.cells[Vector2i(x,y)] = "forest"
		for i in 3:
			var house := Main.RailFeature.new()
			house.kind = ["cottage","townhouse","farm"][i]
			house.world = world
			house.position = Vector2(790+i*150,350)
			world.add_child(house)
			world._features.append(house)
		world._roads.replace([PackedVector2Array([Vector2(740,570),Vector2(1220,570)])])
		world._traffic.reconcile()
		var stop := Main.BusStop.new()
		stop.world = world
		world.add_child(stop)
		stop.place_near(Vector2(1040,570))
		world._features.append(stop)
	# A ripe bed, so the renders show the harvest as well.
	garden.growth[0] = 1.0
	garden.growth[1] = 1.0
	for season in ["spring","summer","autumn","winter"]:
		if world.view_mode != null: world.view_mode.set_mode(0)
		world._set_season(season)
		world._select_tool(Main.Toolbar.Action.HAND)
		world._set_view_anchor(Vector2(640,330),Vector2(640,330),1.0)
		await t.process_frame
		if not output.is_empty():
			await RenderingServer.frame_post_draw
			t.root.get_texture().get_image().save_png(output.path_join("garden-2d-%s.png" % season))
		world._toolbar.activate(Main.Toolbar.Action.VIEW_3D)
		await t._settle()
		var mode = world.view_mode
		mode._focus = mode.View.point(Vector2(680,390))
		mode._distance = 13
		mode._yaw = -0.25
		mode._update_camera(0)
		var view = mode.view
		t._check(view.scenery.tree_count >= 2 and view.model_lod.groves.size() >= 2,"Garden trees and bed foliage use shared grove LOD in %s" % season)
		t._check(view.static_root.find_children("*","GeometryInstance3D",true,false).any(func(node):return node.has_meta("distance_detail")),"Garden fruit and small details have a distance cutoff in %s" % season)
		var builds: int = view.geometry_builds
		view.sync()
		t._check(view.geometry_builds == builds,"A growing garden does not rebuild the 3D world in %s" % season)
		if season == "summer":
			# The carrot bed grows in the 3D view too: the plants change their
			# size and the ripe carrots can be tapped, all without a rebuild.
			var grove: Dictionary = view.scenery._garden_groves[garden.get_instance_id()]["grove"]
			var other_grove: Dictionary = view.model_lod.groves.filter(func(item): return item.get("trees", false))[0]
			# Start from a completed still-camera pass, so the local garden update has a
			# valid baseline to preserve.
			view.model_lod.next_update = 0
			view.model_lod.update(720, true)
			while view.model_lod._cursor != 0: view.model_lod.update(720)
			var big: float = grove.entries[0].pose.basis.get_scale().y
			var fixed_next: int = Time.get_ticks_msec() + 10000
			view.model_lod.next_update = fixed_next
			var writes_before: int = grove.writes
			# Growth rises inside one stage (0.9 -> 1.0): the plants keep their size and
			# neither the grove nor the whole scene may be invalidated.
			garden.growth[0] = 0.9
			garden.growth[1] = 0.9
			view.sync()
			t._check(grove.writes == writes_before and view.model_lod._dirty_groves.is_empty() and view.model_lod._pass_valid and view.model_lod.next_update == fixed_next, "A same-stage growth change leaves the garden grove and the completed pass untouched")
			garden.growth[0] = 1.0
			garden.growth[1] = 1.0
			view.sync()
			var other_writes: int = other_grove.writes
			var other_lods: Array = other_grove.entries.map(func(entry): return entry.lod)
			fixed_next = Time.get_ticks_msec() + 10000
			view.model_lod.next_update = fixed_next
			garden.growth[0] = 0.0
			garden.growth[1] = 0.0
			view.sync()
			var small: float = grove.entries[0].pose.basis.get_scale().y
			var queued_only_one: bool = view.model_lod._dirty_groves.size() == 1
			writes_before = grove.writes
			# The camera does not move; only the queued garden grove may be rewritten. The
			# headless renderer keeps no MultiMesh transform buffer, so the write counter
			# proves that the batch loop ran; the non-headless garden render checks pixels.
			view.model_lod.update(720)
			t._check(queued_only_one and grove.entries[0].lod >= 0 and grove.writes > writes_before and view.model_lod._dirty_groves.is_empty() and other_grove.writes == other_writes and other_grove.entries.map(func(entry): return entry.lod) == other_lods and view.model_lod._pass_valid and view.model_lod.next_update == fixed_next, "A real growth stage rewrites only the garden grove and preserves the completed pass")
			garden.growth[0] = 1.0
			garden.growth[1] = 1.0
			view.sync()
			writes_before = grove.writes
			view.model_lod.update(720)
			t._check(grove.entries[0].lod >= 0 and grove.writes > writes_before and view.model_lod.next_update == fixed_next, "A regrown garden bed reaches its MultiMesh without restarting the other groves")
			t._check(big > small * 2.0 and is_equal_approx(grove.entries[0].pose.basis.get_scale().y,big) and view.geometry_builds == builds,"A ripe bed grows its plants in the 3D view without a rebuild")
			var carrots = view.scenery._garden_carrots[garden.get_instance_id()]
			t._check(carrots[0].visible and carrots[1].visible,"Both ripe beds show their carrots in the 3D view")
			var before_cargo: int = world._cargo.size()
			world.request_play_tap("carrot",garden.get_instance_id(),0)
			t._check(world._cargo.size() == before_cargo + 1 and world._cargo.back().produce == "carrot" and garden.growth[0] == 0.0,"Tapping a carrot in the 3D view picks it into a crate")
			var carried := ""
			for pose in world.world_state.read_payloads(): carried = pose.produce
			t._check(carried == "carrot","The 3D view knows what the crate carries")
			# A building in front of the carrot hides it; its own plot does not.
			mode._focus = mode.View.point(garden.position)
			mode._distance = 6.0
			mode._update_camera(0)
			var plant: Dictionary = garden.Art.plants("summer",[1.0,1.0])[3]
			var at := Vector3(plant.at.x, plant.at.y + 10.0, 10.0)
			var carrot_point: Vector3 = view.point(garden.transform * Vector2(at.x,at.y), at.z * view.SCALE)
			var screen: Vector2 = view.camera.unproject_position(carrot_point)
			var picked: Dictionary = ViewMode.VehiclePick.pick_play(view,screen)
			t._check(picked.get("kind") == "carrot","The ripe carrot is pickable in the 3D view")
			var barrier: MeshInstance3D = view.box(view.static_root, Vector3(3,3,3), view.camera.position.lerp(carrot_point,0.5), Color.WHITE)
			picked = ViewMode.VehiclePick.pick_play(view,screen)
			barrier.get_parent().remove_child(barrier)
			barrier.queue_free()
			t._check(picked.is_empty() or picked.get("kind") != "carrot","A building in front of the carrot hides it")
			# The garden keeps its own plot under its root, so its geometry can
			# never hide the carrots of its own beds.
			var plot_root: Node3D = view.scenery._garden_roots[garden.get_instance_id()]
			var keeps_plot := false
			for child in plot_root.get_children():
				if child is MeshInstance3D and child.mesh != null: keeps_plot = true
			t._check(keeps_plot,"The garden keeps its own plot after the merge")
			# The garden's own bed must not hide the carrot standing in it: the
			# camera sits at the soil of the bed.
			view.camera.position = Vector3(carrot_point.x, 0.1, carrot_point.z + 1.0)
			view.camera.look_at(carrot_point)
			var low_screen: Vector2 = view.camera.unproject_position(carrot_point)
			var low_picked: Dictionary = ViewMode.VehiclePick.pick_play(view,low_screen)
			t._check(low_picked.get("kind") == "carrot","The garden's own soil does not hide its carrots")
			# Back to the wide view for the renders of the later seasons.
			mode._focus = mode.View.point(Vector2(680,390))
			mode._distance = 13
			mode._update_camera(0)
			view.sync()
			t._check(not carrots[0].visible and carrots[1].visible,"The picked bed loses its carrots and the other one keeps them")
			for i in 3: view.sync()
			t._check(not carrots[0].visible and carrots[1].visible, "Idle syncs keep the picked bed without carrots")
			garden.growth[0] = 1.0  # The bed grows again for the renders of the later seasons.
			view.sync()
			t._check(carrots[0].visible, "A regrown bed shows its carrots again")
			for i in 3: view.sync()
			garden.growth[0] = 0.0
			view.sync()
			garden.growth[0] = 1.0
			view.sync()
			t._check(carrots[0].visible, "A change after idle syncs still reaches the garden")
		if season == "summer":
			# Tap a figure in 3D, then a golden bed or the bench: it waters or sits as when carried there.
			var gardener := Main.Cargo.new()
			gardener.character_kind = "person"
			gardener.person_color = Main.TRAIN_COLORS[0]
			world._cargo_layer.add_child(gardener)
			world._cargo.append(gardener)
			gardener.position = garden.position + Vector2(0, 220)
			view.sync()
			var mover = mode.figure_move
			mover.select(gardener.get_instance_id())
			var slots: Array = mover._spots.map(func(spot): return spot.slot)
			t._check(slots.has("bed_a") and slots.has("bed_b") and slots.has("bench"), "A picked figure shows both garden beds and the bench")
			var bed: Dictionary = mover._spots.filter(func(spot): return spot.slot == "bed_a")[0]
			t._check(mover.send_to(view.camera.unproject_position(view.point(bed.point, bed.height + 0.05))) and gardener.play_slot == "bed_a" and gardener.get_parent() == garden, "Tapping a bed sends the figure there")
			garden.step(1.0)
			t._check(gardener.play_progress > 0.0, "The figure starts watering the bed")
			mover.select(gardener.get_instance_id())
			var bench: Dictionary = mover._spots.filter(func(spot): return spot.slot == "bench")[0]
			t._check(mover.send_to(view.camera.unproject_position(view.point(bench.point, bench.height + 0.05))) and gardener.play_slot == "bench", "Tapping the bench sits the figure down")
		if not output.is_empty():
			for i in 5: await t.process_frame
			await RenderingServer.frame_post_draw
			t.root.get_texture().get_image().save_png(output.path_join("garden-3d-%s.png" % season))
