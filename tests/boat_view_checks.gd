extends RefCounted
## Sailboats in the 3D landscape: shared meshes, LOD, the wake and winter ice.
const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const Scenery := preload("res://scripts/view3d/scenery.gd")
const Boat := preload("res://scripts/boat.gd")
const Cargo := preload("res://scripts/cargo.gd")
const PersonLookAssign := preload("res://scripts/person_look_assign.gd")
const ViewMode := preload("res://scripts/view3d/view_mode.gd")


static func run(t) -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stern-renders="):
			await _stern_renders(t, arg.trim_prefix("--stern-renders="))
			return
		if arg.begins_with("--pier-renders="):
			await _pier_renders(t, arg.trim_prefix("--pier-renders="))
			return
		if arg.begins_with("--passenger-renders="):
			await _passenger_renders(t, arg.trim_prefix("--passenger-renders="))
			return
		if arg.begins_with("--wish-renders="):
			await _wish_renders(t, arg.trim_prefix("--wish-renders="))
			return
	t._world = await Support.fresh_world(t, t._world, true, true)
	var world = t._world
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--boat-renders="): output = arg.trim_prefix("--boat-renders=")
	var shore := PackedVector2Array()
	for i in 40: shore.append(Vector2(640, 380) + Vector2.from_angle(TAU * i / 40.0) * Vector2(215, 145))
	world._streams.lakes.append(shore)
	var second_shore := PackedVector2Array()
	for i in 40: second_shore.append(Vector2(1080, 250) + Vector2.from_angle(TAU * i / 40.0) * Vector2(150, 110))
	world._streams.lakes.append(second_shore)
	world._streams.refresh()
	world._place_boat(Vector2(640, 380))
	world._place_boat(Vector2(1080, 250))
	t._check(world._boats.size() == 2 and world._boats[1].autonomous, "Two boats stand on their own lakes")
	var first: Boat = world._boats[0]
	var second: Boat = world._boats[1]
	first.set_process(false)
	second.set_process(false)
	first.toggle_mode()
	for i in 30: first._process(0.1)
	t._check(first.sailing() and first.wake_visible, "A sailing boat made a wake of its own")
	world._select_tool(Main.Toolbar.Action.HAND)
	world._set_view_anchor(Vector2(640, 380), Vector2(640, 380), 1.0)
	await t.process_frame
	world._toolbar.activate(Main.Toolbar.Action.VIEW_3D)
	await t._settle()
	var mode = world.view_mode
	mode._focus = mode.View.point(Vector2(640, 380))
	mode._distance = 3.0
	mode._yaw = 0.0
	mode._update_camera(0)
	var view = mode.view
	await t.process_frame
	view.sync()
	t._check(view._boats.size() == 2, "The 3D view shows both boats")
	_seated_bow(t, world, view, first)
	var bare_slot: int = view._wish_slot("boat")
	var flagged_slot: int = view._wish_slot("boat1")
	t._check(bare_slot >= 0 and flagged_slot >= 0 and bare_slot != flagged_slot, "Plain boat and destination-pier boat wishes get distinct billboard slots")
	t._check(view._wish_slot("boat") == bare_slot and view._wish_slot("boat1") == flagged_slot, "Repeated boat wishes reuse their cached billboard atlas slots")
	var probe := Node3D.new()
	view._add_wish_bubble(probe, "boat1")
	var sprite: Sprite3D = probe.get_child(0) as Sprite3D if probe.get_child_count() > 0 else null
	t._check(sprite != null and sprite.billboard == BaseMaterial3D.BILLBOARD_ENABLED and sprite.region_enabled, "Boat 3D wish bubble uses a camera-facing billboard sprite")
	probe.free()
	var builds: int = view.geometry_builds
	for i in 5:
		first._process(0.1)
		view.sync()
	t._check(view.geometry_builds == builds, "Sailing never rebuilds the static 3D world")
	t._check(view._boat_art != null and view._boat_meshes.size() >= 1, "Boat meshes are built once and shared")
	var hull_a: MeshInstance3D = view._boats[first.get_instance_id()].get_meta("hull")
	var hull_b: MeshInstance3D = view._boats[second.get_instance_id()].get_meta("hull")
	# Close to the camera the boat is at the finest level and shows its wake.
	var near_lod: int = view._boats[first.get_instance_id()].get_meta("lod")
	var near_wake: MeshInstance3D = view._boats[first.get_instance_id()].get_meta("wake")
	t._check(near_lod == 0 and near_wake.visible, "Near the camera the boat is detailed and leaves a wake")
	# Far away the boat drops to the coarse level and hides the wake.
	mode._distance = 90.0
	mode._update_camera(0)
	view.sync()
	var far_lod: int = view._boats[first.get_instance_id()].get_meta("lod")
	var far_wake: MeshInstance3D = view._boats[first.get_instance_id()].get_meta("wake")
	t._check(far_lod == 2 and not far_wake.visible, "Far away the boat uses the simplest level and no wake")
	t._check(hull_a.mesh == hull_b.mesh, "Two boats share the very same mesh at one level")
	mode._distance = 9.0
	mode._update_camera(0)
	view.sync()
	# A waiting boat leaves no wake even up close.
	while first.sailing():
		first._process(0.2)
		if first.speed <= 0.0: break
	first.toggle_mode()
	for i in 10: first._process(0.2)
	view.sync()
	t._check(not first.wake_visible and not near_wake.visible, "A waiting boat draws no wake")
	# Winter: the boat stands on ice, keeps its winter mesh and no wake.
	world._set_season("winter")
	await t.process_frame
	view.sync()
	var winter_mesh: ArrayMesh = hull_a.mesh
	t._check(winter_mesh == view._boat_mesh(int(view._boats[first.get_instance_id()].get_meta("lod")), true), "A frozen boat uses its winter mesh")
	t._check(winter_mesh != view._boat_mesh(int(view._boats[first.get_instance_id()].get_meta("lod")), false), "The winter mesh differs from the summer one")
	t._check(not first.sailing() and not near_wake.visible, "A frozen boat draws no wake")
	world._set_season("summer")
	await t.process_frame
	view.sync()
	if not output.is_empty():
		# Sail again for the renders: a moving boat shows its wake.
		if not first.sailing(): first.toggle_mode()
		# Sail from the middle, where the whole wake stays on deep water.
		first.position = Vector2(560, 385)
		first.rotation = 0.0
		first.speed = 0.0
		first._path = PackedVector2Array()
		first._waypoint = 0
		for i in 20: first._process(0.1)
		view.sync()
		for pose in world.world_state.read_boats():
			if pose.id != first.get_instance_id(): continue
			t._check(pose.wake, "The sailing boat's pose carries a wake to the 3D view")
		# A close look at the boat and its wake, then the whole lake in every season.
		for shot in [["close", 3.0, 0.6], ["wide", 9.0, 0.0]]:
			mode._focus = mode.View.point(first.position if shot[0] == "close" else Vector2(640, 380))
			mode._distance = shot[1]
			mode._yaw = shot[2]
			mode._update_camera(0)
			view.sync()
			for i in 3: await t.process_frame
			await RenderingServer.frame_post_draw
			t.root.get_texture().get_image().save_png(output.path_join("boats-3d-%s.png" % shot[0]))
		for season in ["winter"]:
			world._set_season(season)
			await t._settle()
			mode._focus = mode.View.point(Vector2(640, 380))
			mode._distance = 9.0
			mode._yaw = 0.0
			mode._update_camera(0)
			view.sync()
			for i in 3: await t.process_frame
			await RenderingServer.frame_post_draw
			t.root.get_texture().get_image().save_png(output.path_join("boats-3d-%s.png" % season))
		world._set_season("summer")
		world._set_evening(true)
		await t._settle()
		mode._distance = 9.0
		mode._update_camera(0)
		view.sync()
		for i in 3: await t.process_frame
		await RenderingServer.frame_post_draw
		t.root.get_texture().get_image().save_png(output.path_join("boats-3d-evening.png"))
		world._set_evening(false)
		await t._settle()
	if not output.is_empty():
		# The map: the same boats with their mode marks, in summer and in winter.
		world.view_mode.set_mode(0)
		for season in ["summer", "winter"]:
			world._set_season(season)
			for boat in world._boats: boat._process(0.1)
			world._select_tool(Main.Toolbar.Action.HAND)
			world._set_view_anchor(Vector2(640, 380), Vector2(640, 380), 1.6)
			await t._settle()
			await t.process_frame
			await RenderingServer.frame_post_draw
			t.root.get_texture().get_image().save_png(output.path_join("boats-2d-%s.png" % season))
		world._set_season("summer")
		await t._settle()
	# Last: the stern view builds its own world, which frees the one used above.
	await _stern_checks(t)


## A seated figure turns with the hull: its X axis is the bow at any heading. The
## headings are away from zero, so a figure that ignores the hull's heading fails.
static func _seated_bow(t, world, view, boat: Boat) -> void:
	var passenger := Cargo.new()
	passenger.character_kind = "person"
	passenger.person_color = Color("648fc0")
	passenger.look = 6
	boat.add_child(passenger)
	passenger.place(boat, Boat.SEAT_LOCALS[0], false)
	boat.seat_item(passenger, 0)
	world._cargo.append(passenger)
	var counter_before: int = world.look_counter
	view.sync()
	var stored_look: int = view.payloads[passenger.get_instance_id()].get_meta("character_look")
	var before_reference := PersonLookAssign.reference_only
	PersonLookAssign.reference_only = true
	view.sync()
	var shown_look: int = view.payloads[passenger.get_instance_id()].get_meta("character_look")
	PersonLookAssign.reference_only = before_reference
	view.sync()
	t._check(stored_look == 6 and shown_look == 0, "The reference switch also maps a boat passenger to look 0 (stored %d, shown %d)" % [stored_look, shown_look])
	var before: float = boat.rotation
	for heading in [PI, PI * 0.5]:
		boat.rotation = heading
		view.sync()
		var pivot: Node3D = view._boats[boat.get_instance_id()].get_meta("pivot")
		var bow: Vector3 = pivot.global_transform.basis.x.normalized()
		var figure: Vector3 = view.payloads[passenger.get_instance_id()].basis.x.normalized()
		t._check(figure.distance_to(bow) < 0.01 and bow.distance_to(Vector3.RIGHT) > 0.5, "A seated figure faces the bow of a boat turned to %.2f rad" % heading)
	boat.rotation = before
	boat.unseat(passenger)
	world._cargo.erase(passenger)
	passenger.queue_free()
	view.sync()
	t._check(passenger.look == 6 and world.look_counter == counter_before,
		"Leaving a boat keeps the passenger's look and the world counter")


static func _pier_renders(t, output: String) -> void:
	t._world = await Support.fresh_world(t, t._world, true, true)
	var world = t._world
	var shore := PackedVector2Array([Vector2(360, 275), Vector2(500, 230), Vector2(805, 240),
		Vector2(940, 300), Vector2(920, 470), Vector2(795, 525), Vector2(485, 536), Vector2(352, 480)])
	world._streams.lakes.append(shore)
	world._streams.refresh()
	for point in [Vector2(358, 369), Vector2(930, 381)]:
		world._select_tool(Main.Toolbar.Action.PIER)
		world._begin_feature(point)
		world._finish_feature()
		world._cancel_feature()
	var piers: Array = world.piers_at(0)
	t._check(piers.size() == 2, "The real render scene has two placed piers")
	if piers.size() != 2: return
	world._place_boat(Vector2(515, 335))
	var boat: Boat = world._boats[0]
	boat.set_process(false)
	for step in 400:
		boat._process(0.1)
		if boat.docked_pier() != null: break
	t._check(boat.docked_pier() == piers[0], "The render depicts a boat that actually docked")
	world._select_tool(Main.Toolbar.Action.PERSON)
	world._place_person(piers[0].waiting_points()[1])
	world._select_tool(Main.Toolbar.Action.HAND)
	for state in ["spring", "summer", "autumn", "winter", "evening"]:
		world._set_season("summer" if state == "evening" else state)
		world._set_evening(state == "evening")
		boat._process(0.1)
		if world.view_mode != null: world.view_mode.set_mode(0)
		world._set_view_anchor(Vector2(640, 380), t.root.get_visible_rect().size * 0.5, 1.65)
		await t._settle()
		await _capture(t, output.path_join("piers-2d-%s.png" % state))
		world._toolbar.activate(Main.Toolbar.Action.VIEW_3D)
		await t._settle()
		var mode = world.view_mode
		mode._focus = mode.View.point(Vector2(640, 380))
		mode._distance = 11.0
		mode._yaw = 0.20
		mode._update_camera(0)
		mode.view.sync()
		await _capture(t, output.path_join("piers-3d-%s.png" % state))
		if state == "summer":
			mode._focus = mode.View.point((piers[0].position + boat.position) * 0.5)
			mode._distance = 5.0
			mode._yaw = -0.55
			mode._update_camera(0)
			mode.view.sync()
			await _capture(t, output.path_join("piers-3d-detail.png"))


## Real renders of the two boat bubbles: a plain sailboat on the ground and a
## sailboat with the destination pennant for a passenger on the planks.
static func _wish_renders(t, output: String) -> void:
	t._world = await Support.fresh_world(t, t._world, true, true)
	var world = t._world
	var shore := PackedVector2Array([Vector2(360, 275), Vector2(500, 230), Vector2(805, 240),
		Vector2(940, 300), Vector2(920, 470), Vector2(795, 525), Vector2(485, 536), Vector2(352, 480)])
	world._streams.lakes.append(shore)
	world._streams.refresh()
	for point in [Vector2(358, 369), Vector2(930, 381)]:
		world._select_tool(Main.Toolbar.Action.PIER)
		world._begin_feature(point)
		world._finish_feature()
		world._cancel_feature()
	var piers: Array = world.piers_at(0)
	t._check(piers.size() == 2, "The wish render scene has two placed piers")
	if piers.size() != 2: return
	var west = piers[0]
	world._place_boat(Vector2(515, 335))
	var boat: Boat = world._boats[0]
	boat.set_process(false)
	for step in 400:
		boat._process(0.1)
		if boat.docked_pier() != null: break
	# A figure on the meadow wishes for a free trip; a passenger on the planks
	# wishes for the boat to the other pier.
	var sailor := Main.Cargo.new()
	sailor.character_kind = "person"
	world._cargo_layer.add_child(sailor)
	sailor.place(world._cargo_layer, world._cargo_layer.to_local(Vector2(262, 316)), false)
	world._cargo.append(sailor)
	world._select_tool(Main.Toolbar.Action.PERSON)
	world._place_person(west.waiting_points()[1])
	var passenger = world._cargo[-1]
	world._select_tool(Main.Toolbar.Action.HAND)
	world._refresh_wishes()
	t._check(sailor.wish == "boat", "The render shows a plain boat wish on the ground")
	t._check(passenger.get_parent() == west and passenger.wish.begins_with("boat") and passenger.wish != "boat", "The render shows a boat wish with the destination pennant")
	var focus := Vector2(315, 345)
	for season in ["spring", "summer", "autumn", "winter"]:
		world._set_season(season)
		world._refresh_wishes()
		if season == "winter":
			t._check(sailor.wish == "" and passenger.wish == "", "In winter neither boat wish is shown")
		await t._settle()
		if world.view_mode != null: world.view_mode.set_mode(0)
		world._set_view_anchor(focus, t.root.get_visible_rect().size * 0.5, 2.6)
		await t._settle()
		await _capture(t, output.path_join("boat-wish-2d-%s.png" % season))
		world._toolbar.activate(Main.Toolbar.Action.VIEW_3D)
		await t._settle()
		var mode = world.view_mode
		mode._focus = mode.View.point(focus)
		mode._distance = 2.8
		mode._yaw = -0.25
		mode._update_camera(0)
		mode.view.sync()
		await _capture(t, output.path_join("boat-wish-3d-%s.png" % season))
	world._set_season("summer")
	world._refresh_wishes()
	t._check(passenger.wish.begins_with("boat"), "After the thaw the waiting passenger asks for the boat again")
	if world.view_mode != null: world.view_mode.set_mode(0)
	await t._settle()


static func _passenger_renders(t, output: String) -> void:
	t._world = await Support.fresh_world(t, t._world, true, true)
	var world = t._world
	var shore := PackedVector2Array([Vector2(360, 275), Vector2(500, 230), Vector2(805, 240),
		Vector2(940, 300), Vector2(920, 470), Vector2(795, 525), Vector2(485, 536), Vector2(352, 480)])
	world._streams.lakes.append(shore)
	world._streams.refresh()
	for point in [Vector2(358, 369), Vector2(930, 381)]:
		world._select_tool(Main.Toolbar.Action.PIER)
		world._begin_feature(point)
		world._finish_feature()
		world._cancel_feature()
	var piers: Array = world.piers_at(0)
	t._check(piers.size() == 2, "The passenger render scene has two placed piers")
	if piers.size() != 2: return
	var west = piers[0]
	var east = piers[1]
	world._place_boat(Vector2(515, 335))
	var boat: Boat = world._boats[0]
	boat.set_process(false)
	for step in 500:
		boat._process(0.1)
		if boat.docked_pier() != null: break
	t._check(boat.docked_pier() == west, "The waiting render shows a boat that really docked")
	world._select_tool(Main.Toolbar.Action.PERSON)
	world._place_person(west.waiting_points()[0])
	var person = world._cargo[0]
	world._place_person(west.waiting_points()[1])
	var companion = world._cargo[-1]
	world._select_tool(Main.Toolbar.Action.HAND)
	t._check(person.get_parent() == west and person.wish.begins_with("boat"), "The waiting render shows the boat wish")
	t._check(companion.get_parent() == west and companion != person, "The waiting render shows a second figure on the pier")
	await _render_passenger_state(t, world, output, "waiting", (west.position + boat.position) * 0.5, 2.4, 5.0)

	# The boarding walk starts after a real docking; pause it halfway for the shots.
	for step in 10:
		boat._process(0.1)
		if boat._transfer_phase == "boarding": break
	t._check(boat._transfer_phase == "boarding", "The boarding render walks to the docked boat")
	Support.advance_animations(t, 0.45)
	if person._settle != null: person._settle.pause()
	await _render_passenger_state(t, world, output, "boarding", person.global_position, 3.0, 3.6)

	# Finish boarding: both figures take their own seats, then the boat carries them away.
	if person._settle != null: person._settle.play()
	Support.settle_animations(t)
	for step in 2000:
		if boat._transfer_phase == "boarding":
			Support.settle_animations(t)
			await t.process_frame
		boat._process(0.1)
		if boat.passengers().size() == 2: break
	Support.settle_animations(t)
	t._check(person.get_parent() == boat and companion.get_parent() == boat and boat.seat_index_of(person) != boat.seat_index_of(companion), "The riding render has both passengers on their own seats")
	t._check(boat.service_flag() == east.flag, "The riding render shows the destination flag on the mast")
	var sailed := 0
	while sailed < 300 and boat.position.distance_to(west.position) < 90.0:
		boat._process(0.1)
		sailed += 1
	t._check(boat.position.distance_to(west.position) >= 90.0, "The riding render shows a real crossing")
	await _render_passenger_state(t, world, output, "riding", boat.position, 2.6, 3.4)
	# A close 3D look at the two seated figures shows which way they face.
	await _render_passenger_state(t, world, output, "seated", boat.position, 2.6, 1.3, false)
	var model3d = world.view_mode.view._boats.get(boat.get_instance_id())
	t._check(model3d != null and model3d.get_meta("service").visible and model3d.get_meta("service_flag") == east.flag, "The 3D boat flies the destination pennant while it carries passengers")

	# Arrive at the other pier and pause the step down onto its deck.
	for step in 2000:
		boat._process(0.1)
		if person.get_parent() == east and not boat.has_passengers(): break
	t._check(person.get_parent() == east and person.arrived and companion.get_parent() == east, "The exiting render brings both passengers to the other pier")
	Support.advance_animations(t, 0.4)
	if person._settle != null: person._settle.pause()
	await _render_passenger_state(t, world, output, "exiting", east.position, 2.8, 4.0)
	var model_done = world.view_mode.view._boats.get(boat.get_instance_id())
	t._check(model_done != null and not model_done.get_meta("service").visible, "The 3D boat drops its pennant once both passengers have stepped off")
	world._set_season("summer")
	world._set_evening(false)
	if world.view_mode != null: world.view_mode.set_mode(0)
	await t._settle()


static func _render_passenger_state(t, world, output: String, state: String, focus: Vector2, zoom: float, distance: float, two_d := true) -> void:
	var weathers := [["spring", "spring", false], ["summer", "summer", false], ["autumn", "autumn", false],
		["winter", "winter", false], ["summer", "evening", true]]
	for weather in (weathers if two_d else []):
		world._set_season(weather[0])
		world._set_evening(weather[2])
		# The fixture boats do not run _process, so the season reaches them only through
		# their water refresh, as it does in the game (ice stops the boat and its service).
		for boat in world._boats: boat._refresh_water()
		await t._settle()
		if world.view_mode != null: world.view_mode.set_mode(0)
		world._select_tool(Main.Toolbar.Action.HAND)
		world._set_view_anchor(focus, t.root.get_visible_rect().size * 0.5, zoom)
		await t._settle()
		await _capture(t, output.path_join("passengers-2d-%s-%s.png" % [state, weather[1]]))
	world._toolbar.activate(Main.Toolbar.Action.VIEW_3D)
	await t._settle()
	var mode = world.view_mode
	for weather in weathers:
		world._set_season(weather[0])
		world._set_evening(weather[2])
		# The fixture boats do not run _process, so the season reaches them only through
		# their water refresh, as it does in the game (ice stops the boat and its service).
		for boat in world._boats: boat._refresh_water()
		await t._settle()
		mode._focus = mode.View.point(focus)
		mode._distance = distance
		mode._yaw = -0.55
		mode._update_camera(0)
		mode.view.sync()
		# Character LOD refreshes in time slices; a still picture needs the whole pass now.
		var pass_height: float = mode.get_viewport().get_visible_rect().size.y
		mode.view.model_lod.update(pass_height, true)
		var slices := 0
		while mode.view.model_lod._cursor != 0 and slices < 200:
			mode.view.model_lod.update(pass_height)
			slices += 1
		if state in ["riding", "seated"]:
			var figures := 0
			for payload in mode.view.payloads.values():
				if not payload.has_meta("character_kind"): continue
				figures += 1
				t._check(int(payload.get_meta("lod_level")) == 0, "A riding figure is drawn at LOD 0 in " + weather[1])
			t._check(figures >= 2, "Both riding figures are drawn as characters in " + weather[1])
		await _capture(t, output.path_join("passengers-3d-%s-%s.png" % [state, weather[1]]))
	world._set_season("summer")
	world._set_evening(false)
	await t._settle()


## The stern view of a boat: a tap picks its hull (not the wake, and not behind a
## building), the chase camera stands straight behind the stern and looks forward over
## the boat, its passengers stay drawn, the look-around resets, the view from the boat
## sits on the stern bench, controls a boat does not need stay hidden, and the camera
## returns to the overview when the boat goes.
static func _stern_checks(t) -> void:
	t._world = await Support.fresh_world(t, t._world, true, true)
	var world = t._world
	var shore := PackedVector2Array()
	for i in 40: shore.append(Vector2(640, 380) + Vector2.from_angle(TAU * i / 40.0) * Vector2(215, 145))
	world._streams.lakes.append(shore)
	world._streams.refresh()
	world._place_boat(Vector2(640, 380))
	var boat: Boat = world._boats[0]
	boat.set_process(false)
	boat._refresh_water()
	t._check(world._trains.is_empty() and world._cars.is_empty(), "The stern fixture has no train or car, so the boat is the only vehicle")
	world._toolbar.activate(Main.Toolbar.Action.VIEW_3D)
	await t._settle()
	var mode = world.view_mode
	var view = mode.view
	var id: int = boat.get_instance_id()
	mode._focus = mode.View.point(Vector2(640, 380))
	mode._distance = 9.0
	mode._yaw = 0.0
	mode._update_camera(0)
	view.sync()
	t._check(mode._cab_picker.has_choices() and mode._cab_button.modulate.a > 0.9, "A lone boat makes the cab button active")
	t._check(world.cab_subject_id() == id, "The cab button chooses the lone boat")
	t._check(view.pose_for(id) != null and view.pose_for(id).id == id, "After a sync the view finds the boat's own pose for the followed subject")

	# Picking: the hull is found with and without a press snapshot, the wake is not.
	var model: Node3D = view._boats[id]
	var hull_center: Vector3 = model.global_position + Vector3(0, 0.2, 0)
	var screen: Vector2 = view.camera.unproject_position(hull_center)
	t._check(ViewMode.VehiclePick.pick(view, screen) == id, "Ray picking finds a waiting boat by its hull")
	var snapshot: Dictionary = ViewMode.VehiclePick.capture(view, screen)
	t._check(ViewMode.VehiclePick.pick(view, screen, snapshot) == id, "A press snapshot finds the same boat hull")
	boat.toggle_mode()
	for i in 30: boat._process(0.1)
	view.sync()
	var wake: MeshInstance3D = model.get_meta("wake")
	t._check(wake.visible, "The sailing boat shows its wake")
	var wake_point: Vector3 = wake.global_transform * wake.mesh.get_aabb().get_center()
	t._check(ViewMode.VehiclePick.pick(view, view.camera.unproject_position(wake_point)) == 0, "The wake of a boat is not picked")
	boat.toggle_mode()
	for i in 4: boat._process(0.1)
	view.sync()
	var barrier: MeshInstance3D = view.box(view.static_root, Vector3(3, 3, 3), view.camera.position.lerp(hull_center, 0.5), Color.WHITE)
	t._check(ViewMode.VehiclePick.pick(view, screen) == 0 and ViewMode.VehiclePick.pick(view, screen, snapshot) == 0, "A building in front of the boat blocks the pick, also with a snapshot")
	barrier.get_parent().remove_child(barrier)
	barrier.queue_free()

	# A tap on the hull enters the stern view, exactly as the 3D picture receives it.
	world.set_chase_camera(true)
	var logical: Vector2 = mode.container.position + screen * mode.container.scale
	mode._pick_cab(logical)
	t._check(mode.mode == ViewMode.CAB and mode.subject_id == id and mode._subject_kind == "boat", "A tap on the boat enters its view from behind")
	mode.view.sync()
	mode._update_camera(0)

	# Behind the stern, above the water, looking forward over the hull, with the boat in frame.
	var forward: Vector3 = model.global_transform.basis.x.normalized()
	var stern: Vector3 = model.global_position
	var camera_position: Vector3 = view.camera.global_position
	var look: Vector3 = -view.camera.global_transform.basis.z
	var distance := camera_position.distance_to(stern)
	t._check((camera_position - stern).dot(forward) < -1.5, "The camera stands behind the stern of the boat")
	t._check(camera_position.y > stern.y + 0.8 and distance > 2.0 and distance < 3.5, "The camera hangs above the water at a sensible distance from the stern")
	var side: Vector3 = model.global_transform.basis.z.normalized()
	t._check(absf((camera_position - stern).dot(side)) < 0.01, "The camera stands straight behind the stern, not off to one side")
	t._check(Vector3(look.x, 0, look.z).normalized().dot(forward) > 0.99 and absf(look.dot(side)) < 0.01 and view.camera.is_position_in_frustum(stern), "The camera looks straight forward over the boat, which stays in frame")

	# The boat and a seated passenger are on the visible layer of the chase camera.
	var passenger := Cargo.new()
	passenger.character_kind = "person"
	passenger.person_color = Color("648fc0")
	boat.add_child(passenger)
	passenger.place(boat, Boat.SEAT_LOCALS[0], false)
	boat.seat_item(passenger, 0)
	world._cargo.append(passenger)
	view.sync()
	var hull: MeshInstance3D = model.get_meta("hull")
	var figure: Node3D = view.payloads[passenger.get_instance_id()]
	var figure_layers := true
	for mesh in figure.get_children():
		if mesh is VisualInstance3D and (mesh.layers & view.camera.cull_mask) == 0: figure_layers = false
	t._check((hull.layers & view.camera.cull_mask) != 0 and figure_layers, "The boat and its passenger stay drawn for the chase camera")
	boat.unseat(passenger)
	world._cargo.erase(passenger)
	passenger.queue_free()
	view.sync()

	# Looking around drags the camera; the reset brings back the view forward.
	var forward_pose: Transform3D = view.camera.transform
	mode._turn(Vector2(60, -20))
	t._check(mode._look_yaw != 0.0 and not view.camera.transform.is_equal_approx(forward_pose), "Dragging looks around the boat")
	mode.reset_look()
	t._check(is_zero_approx(mode._look_yaw) and view.camera.transform.is_equal_approx(forward_pose), "The look reset returns to the view forward over the stern")
	# Looking as far down as the drag allows keeps the boat's camera above the lake.
	mode._look_pitch = -deg_to_rad(60)
	mode._update_camera(0)
	t._check(view.camera.global_position.y > model.global_position.y + 0.3, "Looking down keeps the boat's camera above the lake")
	mode.reset_look()
	# Near a bridge the chase camera comes down straight behind the stern, even while looking around.
	var near_deck = view.pose_for(id)
	near_deck.deck_distance = 0.0
	mode._look_yaw = 0.8
	mode._update_camera(0, near_deck)
	var low_position: Vector3 = view.camera.global_position
	t._check(absf((low_position - stern).dot(side)) < 0.01 and low_position.y < 0.25, "Under a bridge the chase camera is low and straight behind the stern")
	mode.reset_look()

	# The view from the boat: the eye sits on the centre line over the stern bench, above
	# the water, looks along the bow, and the seated passengers are hidden as in a cab.
	world.set_chase_camera(false)
	t._check(mode._cab_from_inside(), "Switching the camera choice shows the view from the boat")
	var seat_passenger := Cargo.new()
	seat_passenger.character_kind = "person"
	seat_passenger.person_color = Color("c06464")
	boat.add_child(seat_passenger)
	seat_passenger.place(boat, Boat.SEAT_LOCALS[1], false)
	boat.seat_item(seat_passenger, 1)
	world._cargo.append(seat_passenger)
	view.sync()
	mode._update_camera(0)
	var eye: Vector3 = model.global_transform.affine_inverse() * view.camera.global_position
	var inside_look: Vector3 = -view.camera.global_transform.basis.z
	t._check(eye.x < -0.3 and eye.x > -0.7 and absf(eye.z) < 0.01 and eye.y > 0.3 and eye.y < 0.6, "The eye in the boat sits on the centre line over the stern bench")
	t._check(inside_look.dot(forward) > 0.99, "The view from the boat looks along its bow")
	var bow: Vector3 = model.global_transform * Vector3(0.8, 0.2, 0)
	t._check(view.camera.is_position_in_frustum(bow), "The bow of the boat is in sight from inside")
	var seated: Node3D = view.payloads[seat_passenger.get_instance_id()]
	var seated_hidden := true
	for mesh in seated.get_children():
		if mesh is VisualInstance3D and (mesh.layers & view.camera.cull_mask) != 0: seated_hidden = false
	t._check(seated_hidden and (hull.layers & view.camera.cull_mask) != 0, "From inside the hull stays drawn while the seated passengers are hidden")
	var rig_node: MeshInstance3D = model.get_meta("rig")
	var pennant: MeshInstance3D = model.get_meta("service")
	t._check((rig_node.layers & view.camera.cull_mask) == 0 and (pennant.layers & view.camera.cull_mask) == 0, "From inside the mast, sail and pennant do not stand in the middle of the view")
	# Following a riding passenger keeps the hull as a bonnet, hides the passenger
	# and keeps the mast and pennant out of the eye.
	mode.set_mode(ViewMode.CAB, seat_passenger.get_instance_id())
	var passenger_hidden: bool = view.payloads[seat_passenger.get_instance_id()].find_children("*", "VisualInstance3D", true, false).all(func(mesh): return (mesh.layers & view.camera.cull_mask) == 0)
	t._check(mode._subject_is_figure() and passenger_hidden and (rig_node.layers & view.camera.cull_mask) == 0 and (pennant.layers & view.camera.cull_mask) == 0 and (hull.layers & view.camera.cull_mask) != 0, "A boat passenger's first person hides the passenger and rig but keeps the hull")
	mode.set_mode(ViewMode.CAB, id)
	boat.unseat(seat_passenger)
	world._cargo.erase(seat_passenger)
	seat_passenger.queue_free()
	view.sync()
	var inside_pose: Transform3D = view.camera.transform
	mode._turn(Vector2(60, -20))
	t._check(mode._look_yaw != 0.0 and not view.camera.transform.is_equal_approx(inside_pose), "Dragging looks around from inside the boat")
	mode.reset_look()
	t._check(view.camera.transform.is_equal_approx(inside_pose), "The look reset returns to the view along the bow")
	near_deck = view.pose_for(id)
	near_deck.deck_distance = 0.0
	mode._update_camera(0, near_deck)
	var under_eye: Vector3 = model.global_transform.affine_inverse() * view.camera.global_position
	t._check(under_eye.y > 0.15 and under_eye.y < 0.25 and absf(under_eye.z) < 0.01, "Under a bridge the eye sinks below the deck but stays above the water")
	mode._update_camera(0)
	world.set_chase_camera(true)
	t._check((rig_node.layers & view.camera.cull_mask) != 0, "Behind the stern the mast and sail are drawn again")

	# Choosing the boat from the picker opens the same stern view as a tap does.
	mode.set_mode(ViewMode.LANDSCAPE)
	mode._cab_picker._buttons[id].pressed.emit()
	t._check(mode.mode == ViewMode.CAB and mode.subject_id == id, "Choosing the boat in the vehicle picker opens its stern view")

	# The camera choice, look reset and drive buttons apply: the turn, speed and auto controls are hidden.
	mode._refresh_cab_picker()
	t._check(mode._look_reset.visible and mode._chase_button.visible and not mode._turn_button.visible and not mode._slower_button.visible and not mode._faster_button.visible and not mode._auto_button.visible, "A boat shows the camera choice and hides the turn, speed and auto controls")
	var chase_rect := Rect2(mode._chase_button.position, mode._chase_button.size)
	var reset_rect := Rect2(mode._look_reset.position, mode._look_reset.size)
	var screen_rect: Rect2 = mode.get_viewport().get_visible_rect()
	t._check(not chase_rect.intersects(reset_rect) and chase_rect.position.x < reset_rect.position.x and screen_rect.encloses(chase_rect) and screen_rect.encloses(reset_rect), "The boat's camera choice sits before the look reset, both on screen")
	t._check(mode._chase_button.tooltip_text == "Pohled z loďky", "The camera choice of a boat speaks of the boat")
	t._check(mode._cab_picker._buttons.has(id) and mode._cab_picker._buttons[id].vehicle_kind == "boat" and mode._cab_picker._buttons[id].tooltip_text == "Plachetnice", "The picker lists the boat as Plachetnice")

	# Drive: a waiting boat departs, a sailing boat anchors; in winter and for a second boat there is no button.
	t._check(boat.mode == Boat.MODE_WAIT and mode._cab_picker.has_drive() and world.vehicle_drive_action(id) == "depart", "A waiting boat offers to depart")
	mode._drive_vehicle(id, "depart")
	t._check(boat.mode == Boat.MODE_SAIL and world.vehicle_drive_action(id) == "stop", "Departing switches the boat to sailing")
	mode._sync_drive_button()
	t._check(mode._cab_picker.has_drive() and mode._cab_picker._drive_action == "stop", "A sailing boat offers to stop")
	mode._drive_vehicle(id, "stop")
	t._check(boat.mode == Boat.MODE_WAIT, "Stopping anchors the boat again")
	world._set_season("winter")
	boat._refresh_water()
	mode._refresh_cab_picker()
	t._check(boat.frozen and not mode._cab_picker.has_drive(), "On the winter ice the drive button is hidden")
	world._set_season("summer")
	boat._refresh_water()
	boat.autonomous = false
	mode._refresh_cab_picker()
	t._check(not mode._cab_picker.has_drive(), "A boat that does not sail by itself has no drive button")
	boat.autonomous = true
	mode._refresh_cab_picker()

	# A lifted boat or a removed one returns the camera to the overview without error.
	mode.set_mode(ViewMode.CAB, id)
	boat.held = true
	view.sync()
	t._check(view.pose_for(id) == null, "A lifted boat has no pose for the followed subject")
	mode._update_camera(0)
	t._check(mode.mode == ViewMode.LANDSCAPE, "A lifted boat returns the camera to the overview")
	boat.held = false
	mode.set_mode(ViewMode.CAB, id)
	t._check(mode.mode == ViewMode.CAB, "The boat can be followed again once it is put down")
	world._remove_boat(boat)
	mode._update_camera(0)
	t._check(mode.mode == ViewMode.LANDSCAPE and not mode._cab_picker.has_choices(), "A removed boat returns the camera to the overview and leaves the picker empty")
	view.sync()
	t._check(not view._boats.has(id), "The removed boat's model is freed from the 3D view")
	if world.view_mode != null: world.view_mode.set_mode(0)
	await t._settle()


## Real renders of the stern view: a sailboat on open water with two passengers
## and the destination pennant, in every season and in the evening.
static func _stern_renders(t, output: String) -> void:
	t._world = await Support.fresh_world(t, t._world, true, true)
	var world = t._world
	var shore := PackedVector2Array([Vector2(360, 275), Vector2(500, 230), Vector2(805, 240),
		Vector2(940, 300), Vector2(920, 470), Vector2(795, 525), Vector2(485, 536), Vector2(352, 480)])
	world._streams.lakes.append(shore)
	world._streams.refresh()
	for point in [Vector2(358, 369), Vector2(930, 381)]:
		world._select_tool(Main.Toolbar.Action.PIER)
		world._begin_feature(point)
		world._finish_feature()
		world._cancel_feature()
	var piers: Array = world.piers_at(0)
	t._check(piers.size() == 2, "The stern render scene has two placed piers")
	if piers.size() != 2: return
	var west = piers[0]
	var east = piers[1]
	world._place_boat(Vector2(515, 335))
	var boat: Boat = world._boats[0]
	boat.set_process(false)
	for step in 400:
		boat._process(0.1)
		if boat.docked_pier() != null: break
	t._check(boat.docked_pier() == west, "The stern render shows a boat that really docked")
	world._select_tool(Main.Toolbar.Action.PERSON)
	world._place_person(west.waiting_points()[0])
	world._place_person(west.waiting_points()[1])
	world._select_tool(Main.Toolbar.Action.HAND)
	for step in 10:
		boat._process(0.1)
		if boat._transfer_phase == "boarding": break
	for step in 2000:
		if boat._transfer_phase == "boarding":
			Support.settle_animations(t)
			await t.process_frame
		boat._process(0.1)
		if boat.passengers().size() == 2: break
	Support.settle_animations(t)
	t._check(boat.passengers().size() == 2 and boat.service_flag() == east.flag, "The stern render has two passengers aboard, bound for the other pier")
	var sailed := 0
	while sailed < 300 and boat.position.distance_to(west.position) < 90.0:
		boat._process(0.1)
		sailed += 1
	# Sailing mode leaves the passenger run as it is; it only chooses how the boat rides on.
	if boat.mode == Boat.MODE_WAIT: boat.toggle_mode()
	t._check(boat.sailing() and boat.position.distance_to(west.position) >= 90.0, "The stern render shows a sailing boat under way on open water")
	world._toolbar.activate(Main.Toolbar.Action.VIEW_3D)
	await t._settle()
	var mode = world.view_mode
	mode.set_mode(ViewMode.CAB, boat.get_instance_id())
	var weathers := [["spring", "spring", false], ["summer", "summer", false], ["autumn", "autumn", false],
		["winter", "winter", false], ["summer", "evening", true]]
	for weather in weathers:
		world._set_season(weather[0])
		world._set_evening(weather[2])
		# The fixture boat does not run _process, so the season reaches it through its water refresh.
		boat._refresh_water()
		await t._settle()
		mode.view.sync()
		mode._update_camera(0)
		var pass_height: float = mode.get_viewport().get_visible_rect().size.y
		mode.view.model_lod.update(pass_height, true)
		var slices := 0
		while mode.view.model_lod._cursor != 0 and slices < 200:
			mode.view.model_lod.update(pass_height)
			slices += 1
		for chase in [true, false]:
			world.set_chase_camera(chase)
			mode.view.sync()
			mode._update_camera(0)
			mode.view.model_lod.update(pass_height, true)
			slices = 0
			while mode.view.model_lod._cursor != 0 and slices < 200:
				mode.view.model_lod.update(pass_height)
				slices += 1
			await _capture(t, output.path_join("boat-%s-%s.png" % ["stern" if chase else "inside", weather[1]]))
	world.set_chase_camera(false)
	world._set_season("summer")
	world._set_evening(false)
	if world.view_mode != null: world.view_mode.set_mode(0)
	await t._settle()


static func _capture(t, path: String) -> void:
	for i in 3: await t.process_frame
	await RenderingServer.frame_post_draw
	t._check(t.root.get_texture().get_image().save_png(path) == OK, "The game view renders to " + path.get_file())
