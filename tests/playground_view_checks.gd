extends RefCounted
const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")

static func run(t) -> void:
	t._world = await Support.fresh_world(t, t._world, true, true)
	var world = t._world
	world._select_tool(Main.Toolbar.Action.PLAYGROUND)
	world._begin_feature(Vector2(620, 370))
	world._finish_feature()
	world._clear_press()
	var park = world._features[0]
	# A house next to the yard: a figure that lives there knows its way home.
	world._select_tool(Main.Toolbar.Action.COTTAGE)
	world._begin_feature(Vector2(330, 620))
	world._finish_feature()
	world._clear_press()
	var house = world._features.filter(func(feature): return feature.is_house())[0]
	# A second, empty house, so that a figure without one of its own has a door.
	world._select_tool(Main.Toolbar.Action.COTTAGE)
	world._begin_feature(Vector2(980, 220))
	world._finish_feature()
	world._clear_press()
	for slot in ["tower", "bridge", "swing", "slide"]:
		var person := Main.Cargo.new()
		person.character_kind = "person"
		person.person_color = Main.TRAIN_COLORS[world._cargo.size()]
		world._cargo_layer.add_child(person)
		world._cargo.append(person)
		park.attach(person, slot)
		if slot == "slide": person.play_progress = 0.45
	# Someone on the bench, and a lamp in each of the three sockets.
	var sitter := Main.Cargo.new()
	sitter.character_kind = "person"
	sitter.person_color = Main.TRAIN_COLORS[world._cargo.size()]
	world._cargo_layer.add_child(sitter)
	world._cargo.append(sitter)
	park.attach(sitter, "bench")
	# A rider of the carousel, to see the seat free itself again. It lives in
	# the house, so it knows the way home.
	var rider := Main.Cargo.new()
	rider.character_kind = "person"
	rider.person_color = Main.TRAIN_COLORS[world._cargo.size() % Main.TRAIN_COLORS.size()]
	world._cargo_layer.add_child(rider)
	world._cargo.append(rider)
	house.enter(rider)
	house.release_resident()
	park.attach(rider, park.Art.CAROUSEL_SLOT)
	for socket in park.Art.LAMP_SOCKETS.size():
		world._select_tool(Main.Toolbar.Action.LAMP)
		world._begin_feature(park.socket_transform(socket).origin)
		world._finish_feature()
		world._clear_press()
	t._check(world._features.filter(func(feature): return feature.kind == "lamp" and feature.host == park).size() == 3, "Three lamps stand in the playground sockets")
	park.swing_angle = 0.3
	park.refresh()
	park.set_process(false)
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--playground-renders="): output = arg.trim_prefix("--playground-renders=")
	for season in ["spring", "summer", "autumn", "winter"]:
		if world.view_mode != null: world.view_mode.set_mode(0)
		world._set_season(season)
		park.set_process(false)
		world._select_tool(Main.Toolbar.Action.HAND)
		world._set_view_anchor(park.position + Vector2(0, -35), Vector2(640, 330), 1.3)
		await t.process_frame
		if not output.is_empty():
			await RenderingServer.frame_post_draw
			t.root.get_texture().get_image().save_png(output.path_join("playground-2d-%s.png" % season))
		world._toolbar.activate(Main.Toolbar.Action.VIEW_3D)
		await t._settle()
		var mode = world.view_mode
		mode._focus = mode.View.point(park.position)
		mode._distance = 8.5
		mode._yaw = -0.3
		mode._update_camera(0)
		var view = mode.view
		var pivot: Node3D = view.scenery._playground_swings.get(park.get_instance_id())
		t._check(pivot != null and pivot.get_child_count() == 1 and pivot.has_meta("animated"), "Swing survives static merging as one animated mesh in %s" % season)
		var carousel: Node3D = view.scenery._playground_carousels.get(park.get_instance_id())
		t._check(carousel != null and carousel.get_child_count() == 1 and carousel.has_meta("animated"), "The carousel keeps its own turning mesh in %s" % season)
		t._check(view.scenery.tree_count >= 2 and not view.model_lod.groves.is_empty(), "Playground trees share seasonal three-level LOD batches in %s" % season)
		var signature: Array = view.signature(world.world_state.read_geometry(), [])
		var builds: int = view.geometry_builds
		for i in 3: view.sync()
		park.step(0.12)
		park.set_process(false)
		view.sync()
		t._check(view.geometry_builds == builds and signature == view.signature(world.world_state.read_geometry(), []) and is_equal_approx(pivot.rotation.x, -park.swing_angle), "Moving swing and passengers update without rebuilding scenery")
		park.carousel_angle = 0.8
		view.sync()
		t._check(is_equal_approx(carousel.rotation.y, -park.carousel_angle) and view.geometry_builds == builds, "The carousel turns in 3D without a rebuild")
		for i in 3: view.sync()
		# Unchanged live angles must not rewrite the turning meshes. Nudge the
		# swing and the carousel off their targets and sync idle: a rewrite would
		# snap them back, a cached sync leaves the nudged transforms alone.
		pivot.rotation.x = 0.5
		carousel.rotation.y = 0.5
		view.sync()
		t._check(is_equal_approx(pivot.rotation.x, 0.5) and is_equal_approx(carousel.rotation.y, 0.5), "Idle syncs leave an unchanged swing and carousel unwritten")
		park.carousel_angle = 0.45
		view.sync()
		t._check(is_equal_approx(carousel.rotation.y, -park.carousel_angle), "A carousel change after idle syncs still reaches 3D")
		pivot.rotation.x = -park.swing_angle
		var item = world._cargo[0]
		var payload: Node3D = view.payloads[item.get_instance_id()]
		t._check(is_equal_approx(payload.position.y, park.payload_pose(item).z * view.SCALE + 0.04), "3D passenger stands at shared elevated platform height")
		if season == "summer": await _tap_checks(t, world, view, park)
		if season == "summer":
			# A figure that wishes for its home shows a pale balloon in 3D.
			var wishing = world._cargo[4]
			wishing.play_time = Main.PLAY_WISH_SECONDS
			world._refresh_wishes()
			view.sync()
			var bubble: GeometryInstance3D = null
			for child in view.payloads[wishing.get_instance_id()].get_children():
				if child is GeometryInstance3D and child.get_meta("wish_bubble", false) and child.position.y > 0.5: bubble = child
			t._check(wishing.wish == "house" and bubble != null, "A wishing figure shows a balloon above its head in the 3D view")
			wishing.walk_to(wishing.position + Vector2(40, 0), 2.0)
			world._refresh_wishes()
			view.sync()
			t._check(wishing.is_moving() and wishing.wish == "house" and bubble.transparency > 0.3, "A walking figure keeps a fainter wish balloon in the 3D view")
			wishing.place(wishing.get_parent(), wishing.position, false)
		await t.process_frame
		if not output.is_empty():
			await RenderingServer.frame_post_draw
			t.root.get_texture().get_image().save_png(output.path_join("playground-3d-%s.png" % season))

	# The same yard in the evening: the three lamps light it from the sockets.
	world._set_season("summer")
	world._set_evening(true)
	for mode_index in [0, 1]:
		if mode_index == 0 and world.view_mode != null: world.view_mode.set_mode(0)
		if mode_index == 1: world._toolbar.activate(Main.Toolbar.Action.VIEW_3D)
		await t._settle()
		if mode_index == 0:
			world._set_view_anchor(park.position + Vector2(0, -35), Vector2(640, 330), 1.3)
		else:
			var night = world.view_mode
			night._focus = night.View.point(park.position)
			night._distance = 8.5
			night._yaw = -0.3
			night._update_camera(0)
		await t.process_frame
		if not output.is_empty():
			await RenderingServer.frame_post_draw
			t.root.get_texture().get_image().save_png(output.path_join("playground-%s-evening.png" % ("2d" if mode_index == 0 else "3d")))
	world._set_evening(false)


## A tap in 3D: figures hop, the swing is pushed by tapping it or its rider.
static func _tap_checks(t, world, view, park) -> void:
	var VehiclePick := preload("res://scripts/view3d/vehicle_pick.gd")
	var walker = world._cargo[0]
	var model: Node3D = view.payloads[walker.get_instance_id()]
	var screen: Vector2 = view.camera.unproject_position(model.global_position + Vector3(0, 0.12, 0))
	var picked := VehiclePick.pick_play(view, screen)
	t._check(picked.get("kind", "") == "cargo" and picked.get("id", 0) == walker.get_instance_id(), "3D tap on a figure picks it")
	var base := model.position.y
	t._check(world.request_play_tap("cargo", walker.get_instance_id()) and walker.hop_left > 0.0, "Tapping a figure starts a hop")
	walker._process(0.175)
	view.sync()
	t._check(model.position.y > base + 0.05, "The hopping figure rises in 3D")
	walker._process(1.0)
	view.sync()
	t._check(walker.hop_left == 0.0 and is_equal_approx(model.position.y, base), "The hop ends back on the platform")
	park.swing_speed = 0.0
	park.swing_angle = 0.0
	var rider = world._cargo[2]
	t._check(world.request_play_tap("cargo", rider.get_instance_id()) and park.swing_speed == 1.0, "Tapping the child on the swing pushes it")
	park.swing_speed = 0.0
	t._check(world.request_play_tap("swing", park.get_instance_id()) and park.swing_speed == 1.0, "Tapping the swing pushes it")
	# Moving without dragging: pick the figure, then tap a golden place.
	var mover = world.view_mode.figure_move
	var sliding = world._cargo[3]
	sliding.place(world._cargo_layer, Vector2(900, 900), false)
	park.refresh()
	mover.select(walker.get_instance_id())
	var places: Array = mover._spots.map(func(spot): return spot.slot)
	t._check(mover.selected == walker.get_instance_id() and places.has("slide") and places.has("tower") and not places.has("bench") and not places.has("swing"), "A picked figure shows only free places, its own included")
	var slide: Dictionary = mover._spots.filter(func(spot): return spot.slot == "slide")[0]
	var slide_screen: Vector2 = view.camera.unproject_position(view.point(slide.point, slide.height + 0.05))
	t._check(mover.send_to(slide_screen) and walker.play_slot == "slide" and walker.get_parent() == park and mover.selected == 0 and walker.hop_left > 0.0, "Tapping the slide sends the picked figure there")
	mover.select(world._cargo[4].get_instance_id())
	t._check(not mover.send_to(Vector2(-500, -500)) and mover.selected != 0, "Tapping far from any place keeps the figure picked")
	mover.select(world._cargo[4].get_instance_id())
	t._check(mover.selected == 0, "Tapping the picked figure again releases it")
	# The door of the figure's own house is a place too: the figure goes home from 3D.
	var house = world._features.filter(func(feature): return feature.is_house())[0]
	var stayer = world._cargo[5]
	mover.select(stayer.get_instance_id())
	var door_places: Array = mover._spots.map(func(spot): return spot.slot)
	t._check(door_places.has("door"), "A picked figure also sees the door of a free house")
	# The door of its own house is marked with a bigger ring.
	var own_ring: MeshInstance3D = null
	var other_ring: MeshInstance3D = null
	for i in mover._spots.size():
		if mover._spots[i].slot != "door": continue
		if mover._spots[i].get("own", false): own_ring = mover._hints[i]
		else: other_ring = mover._hints[i]
	t._check(own_ring != null and other_ring != null and own_ring.mesh.get("outer_radius") > other_ring.mesh.get("outer_radius"), "The own house gets a bigger ring")
	var door: Dictionary = mover._spots.filter(func(spot): return spot.slot == "door")[0]
	var door_screen: Vector2 = view.camera.unproject_position(view.point(door.point, door.height + 0.05))
	t._check(mover.send_to(door_screen) and house.resident() == stayer and stayer.inside(), "Tapping the door of a free house sends the figure home")
	var seat: Dictionary = park.slot_at(park.to_global(park.Art.project(park.slot_pose(park.Art.CAROUSEL_SLOT))))
	t._check(stayer.inside() and seat.get("valid", false), "The figure lets the carousel seat go when it goes home")
	# A figure without a house of its own still sees the free doors.
	var homeless = world._cargo[0]
	mover.select(homeless.get_instance_id())
	var homeless_places: Array = mover._spots.map(func(spot): return spot.slot)
	t._check(homeless_places.has("door"), "A figure without a house of its own still sees the doors")
	# Sending the picked figure to the carousel seat in 3D sets it turning,
	# and the seat mesh and rider follow in the 3D view. Earlier phases of
	# this fixture leave the carousel turning (its first rider was seated
	# above) parked at a set angle, so calm it first and prove the resting
	# start before sending anyone to the free seat.
	park.carousel_speed = 0.0
	park.carousel_held = false
	t._check(is_zero_approx(park.carousel_speed) and not park.carousel_held and homeless_places.has(park.Art.CAROUSEL_SLOT), "The carousel rests with its seat free before the arrival in 3D")
	var seat_spot: Dictionary = mover._spots.filter(func(spot): return spot.slot == park.Art.CAROUSEL_SLOT)[0]
	var seat_screen: Vector2 = view.camera.unproject_position(view.point(seat_spot.point, seat_spot.height + 0.05))
	var angle_before: float = park.carousel_angle
	t._check(mover.send_to(seat_screen) and homeless.play_slot == park.Art.CAROUSEL_SLOT and homeless.get_parent() == park, "Tapping the carousel ring sends the figure to its seat")
	t._check(absf(park.carousel_speed) > 1.0, "Coming to the carousel seat in 3D sets it turning clearly")
	view.sync()
	var payload_before: Vector3 = view.payloads[homeless.get_instance_id()].position
	var builds_before: int = view.geometry_builds
	park.set_process(false)
	park.step(0.5)
	view.sync()
	var carousel_node: Node3D = view.scenery._playground_carousels.get(park.get_instance_id())
	t._check(absf(angle_difference(angle_before, park.carousel_angle)) > 0.3 and is_equal_approx(carousel_node.rotation.y, -park.carousel_angle), "The carousel turns in 3D after the figure arrives")
	t._check(view.payloads[homeless.get_instance_id()].position != payload_before and view.geometry_builds == builds_before, "The 3D rider moves along with the turning seat without a rebuild")
	mover.clear()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--playground-renders="):
			mover.select(walker.get_instance_id())
			sliding.place(world._cargo_layer, Vector2(900, 900), false)
			park.refresh()
			mover.clear()
			mover.select(walker.get_instance_id())
			view.sync()
			await t.process_frame
			await RenderingServer.frame_post_draw
			t.root.get_texture().get_image().save_png(arg.trim_prefix("--playground-renders=").path_join("playground-3d-pick.png"))
			mover.clear()
	walker.hop_left = 0.0
	park.set_process(false)
