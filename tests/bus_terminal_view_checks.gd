extends RefCounted
const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const State := preload("res://scripts/world_state.gd")
const TRIANGLE_CEILINGS := [3000, 900, 250]
## Lamp centres measured before the rounded models (brake pair, left blinkers,
## right blinkers). Written out here, so editing LAMP_LOOKS cannot move them.
const PLAIN_LAMPS := [
	[Vector3(-0.58, 0.38, -0.17), Vector3(-0.58, 0.38, 0.17)],
	[Vector3(0.55, 0.45, -0.245), Vector3(-0.55, 0.45, -0.245)],
	[Vector3(0.55, 0.45, 0.245), Vector3(-0.55, 0.45, 0.245)],
]
const BUS_LOD_LAMPS := [
	[Vector3(-0.58, 0.314, -0.1908), Vector3(-0.58, 0.314, 0.1908)],
	[Vector3(0.56564, 0.3728, -0.265), Vector3(-0.55064, 0.3728, -0.265)],
	[Vector3(0.56564, 0.3728, 0.265), Vector3(-0.55064, 0.3728, 0.265)],
]


static func run(t) -> void:
	t._world = await Support.fresh_world(t, t._world, true, true)
	var world = t._world
	world._traffic.set_process(false)
	world._roads.replace([PackedVector2Array([Vector2(120, 360), Vector2(700, 360)])])
	world._traffic.reconcile()
	var terminal := Main.BusTerminal.new()
	terminal.world = world
	world.add_child(terminal)
	t._check(terminal.place_near(Vector2(700, 360)), "Terminal render fixture snaps to road")
	world._features.append(terminal)
	t._check(not Geometry2D.triangulate_polygon(terminal.Art.outer()).is_empty() and not Geometry2D.triangulate_polygon(terminal.Art.island()).is_empty(), "Terminal pavement and island triangulate into real 3D surfaces")
	world._traffic.adopt_network()
	world._select_tool(Main.Toolbar.Action.BUS)
	world._place_car(Vector2(600, 373))
	var bus = world._cars[0]
	var first: Vector2 = bus.position
	for i in 800:
		world._traffic.step(1.0 / 60)
		if bus.dwell_remaining > 0: break
	t._check(bus.position.distance_to(first) > 200 and bus.dwell_remaining > 0, "Rendered bus actually drives to terminal berth")
	bus.stopped = true
	for spot in terminal.SEATS:
		var person := Main.Cargo.new()
		person.character_kind = "person"
		terminal.add_child(person)
		person.position = spot
		world._cargo.append(person)
	Support.settle_animations(t)
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--terminal-renders="): output = arg.trim_prefix("--terminal-renders=")
	var bare_top := 0.0
	for season in ["spring", "summer", "autumn", "winter"]:
		if world.view_mode != null: world.view_mode.set_mode(0)
		world._set_season(season)
		world._select_tool(Main.Toolbar.Action.HAND)
		world._set_view_anchor(terminal.to_global(terminal.Art.CENTER), Vector2(640, 330), 1.7)
		await t.process_frame
		if not output.is_empty():
			await t.process_frame
			await RenderingServer.frame_post_draw
			t.root.get_texture().get_image().save_png(output.path_join("terminal-2d-%s.png" % season))
		world._toolbar.activate(Main.Toolbar.Action.VIEW_3D)
		await t._settle()
		var mode = world.view_mode
		mode._focus = mode.View.point(terminal.to_global(terminal.Art.CENTER))
		mode._distance = 8.5
		mode._yaw = -0.3
		mode._update_camera(0)
		var view = mode.view
		t._check(view.scenery.geometry.season == season and not view.model_lod.groves.is_empty(), "Terminal tree uses shared LOD batches in %s" % season)
		var count: Array = []
		for lod in 3:
			var template: Dictionary = view.model_lod.mesh("bus", bus.color, lod)
			count.append(template.mesh.surface_get_array_len(0))
		t._check(count[0] > count[1] and count[1] > count[2] and view.models[bus.get_instance_id()].has_meta("lod_color"), "Shared bus models have three decreasing LODs in %s" % season)
		var top: float = view.model_lod.mesh("bus", bus.color, 0).mesh.get_aabb().end.y
		if season == "spring": bare_top = top
		var live: Node3D = view.models[bus.get_instance_id()]
		# The bus waits at its terminal, so it stands open in every season.
		var level: int = live.get_meta("lod_level")
		var worn: Dictionary = view.model_lod.bus_open_mesh(bus.color, level) if level < 2 else view.model_lod.mesh("bus", bus.color, 2)
		var current: bool = live.get_child(0).mesh == worn.mesh and live.get_meta("door_progress", 0.0) == 1.0
		t._check(current and (top > bare_top) == (season == "winter"), "The live bus wears the roof of %s" % season)
		for kind in ["bus", "truck"]: _long_vehicle_meshes(t, view, kind, season)
		if season in ["summer", "winter"]: _door_meshes(t, view, season)
		var builds: int = view.geometry_builds
		world._traffic.step(1.0 / 60)
		view.sync()
		t._check(view.geometry_builds == builds, "Terminal waiting does not rebuild static scene")
		await t.process_frame
		if not output.is_empty():
			await t.process_frame
			await RenderingServer.frame_post_draw
			t.root.get_texture().get_image().save_png(output.path_join("terminal-3d-%s.png" % season))
	_live_doors(t, world, bus)
	_plain_doors(t, world.view_mode.view)
	for kind in ["bus", "truck"]:
		for lod_model in [false, true]:
			var expected: Array = BUS_LOD_LAMPS if kind == "bus" and lod_model else PLAIN_LAMPS
			t._check(_lamps_match(world.view_mode.view, kind, lod_model, expected), "The %s %s lamps keep their frozen positions" % ["LOD" if lod_model else "plain", kind])


## Every level of a long road vehicle in the season the view shows.
static func _long_vehicle_meshes(t, view, kind: String, season: String) -> void:
	var color := Color("4f86b8")
	var triangles := []
	var single := true
	var inside := true
	var top := 1.0 if kind == "bus" else (0.92 if season == "winter" else 0.87)
	for lod in 3:
		var mesh: Mesh = view.model_lod.mesh(kind, color, lod).mesh
		var box := mesh.get_aabb()
		single = single and mesh.get_surface_count() == 1
		triangles.append(mesh.surface_get_array_index_len(0) / 3)
		inside = inside and box.position.x >= -0.595 and box.end.x <= 0.595 and box.position.z >= -0.265 and box.end.z <= 0.265 and box.end.y <= top
	t._check(single, "Every %s level is a single surface in %s" % [kind, season])
	t._check(triangles[0] > triangles[1] and triangles[1] > triangles[2] and triangles[0] <= TRIANGLE_CEILINGS[0] and triangles[1] <= TRIANGLE_CEILINGS[1] and triangles[2] <= TRIANGLE_CEILINGS[2], "The %s simplifies at each level within its ceilings in %s %s" % [kind, season, triangles])
	t._check(inside, "Every %s level stays inside the vehicle envelope in %s" % [kind, season])
	if season not in ["summer", "winter"]: return
	# The look names of the live view, so a wrong season would also show here.
	var look := "snow_vehicle" if season == "winter" else "vehicle"
	var shared: Array = []
	for paint in [color, Color("e6a543")]:
		shared.append(view._recoloured(look, kind, paint, func(probe: Color) -> Node3D: return view._vehicle(_pose(kind, probe))))
	var valid: bool = shared[0] != null and shared[1] != null
	if valid:
		var first: Array = shared[0].surface_get_arrays(0)
		var second: Array = shared[1].surface_get_arrays(0)
		valid = first[Mesh.ARRAY_VERTEX] == second[Mesh.ARRAY_VERTEX] and first[Mesh.ARRAY_COLOR] != second[Mesh.ARRAY_COLOR] and is_equal_approx(shared[0].get_aabb().end.y, view.model_lod.mesh(kind, color, 0).mesh.get_aabb().end.y)
	t._check(valid, "The %s shares one recoloured template in %s" % [kind, season])


## The open body and the door leaves: one surface each, recoloured templates,
## the body within the ceilings of the closed bus.
static func _door_meshes(t, view, season: String) -> void:
	var color := Color("4f86b8")
	var single := true
	var valid := true
	var triangles := []
	for lod in 2:
		var parts := [view.model_lod.bus_open_mesh(color, lod).mesh]
		var builds := [func(probe: Color) -> Node3D: return view.actors.bus_open(view, probe, lod)]
		for side in [-1.0, 1.0]:
			parts.append(view.model_lod.bus_door_leaf_mesh(color, lod, side).mesh)
			builds.append(func(probe: Color) -> Node3D: return view.actors.bus_door_leaf(view, probe, lod, side))
		for i in parts.size():
			single = single and parts[i].get_surface_count() == 1
			triangles.append(parts[i].surface_get_array_index_len(0) / 3)
			valid = valid and view._recoloured("test_door_%s_%d_%d" % [season, lod, i], "bus", color, builds[i]) != null
	t._check(single and valid, "Open bus parts are single recoloured surfaces in %s" % season)
	t._check(triangles[0] <= TRIANGLE_CEILINGS[0] and triangles[3] <= TRIANGLE_CEILINGS[1] and maxi(triangles[1], triangles[2]) <= 120 and maxi(triangles[4], triangles[5]) <= 45, "Open bus parts stay lean in %s %s" % [season, triangles])
	var closed: float = view.model_lod.mesh("bus", color, 0).mesh.get_aabb().end.y
	t._check(is_equal_approx(view.model_lod.bus_open_mesh(color, 0).mesh.get_aabb().end.y, closed), "The open bus keeps its roof in %s" % season)


## The doors of the bus waiting at the terminal, stepped by hand.
static func _live_doors(t, world, bus) -> void:
	var view = world.view_mode.view
	var model: Node3D = view.models[bus.get_instance_id()]
	var body: MeshInstance3D = model.get_child(0)
	var aim: Vector3 = model.global_position + Vector3(0, 0.45, 0)
	var builds: int = view.geometry_builds
	view.camera.look_at_from_position(aim + Vector3(1.5, 0.8, 2.0), aim)
	view.model_lod.update(720.0, true)
	view.sync(1.0)
	var leaves: Array = model.get_meta("door_leaves", [])
	var closed: Mesh = view.model_lod.mesh("bus", bus.color, 0).mesh
	var open: Mesh = view.model_lod.bus_open_mesh(bus.color, 0).mesh
	t._check(bus.doors_open() and view.pose_for(bus.get_instance_id()).doors_open and body.mesh == open and leaves.size() == 2, "A bus waiting at the terminal shows its open doorway")
	if leaves.size() != 2: return
	t._check(leaves.all(func(leaf): return leaf.visible and leaf.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		and leaves[0].position.is_equal_approx(Vector3(-0.105, 0, 0.018)) and leaves[1].position.is_equal_approx(Vector3(0.105, 0, 0.018)), "Both leaves stand apart beside the doorway without shadows")
	# Far away the plain bus is enough; the doors come back with the distance.
	view.camera.look_at_from_position(aim + Vector3(30, 20, 30), aim)
	view.model_lod.update(720.0, true)
	t._check(model.get_meta("lod_level") == 2 and body.mesh == view.model_lod.mesh("bus", bus.color, 2).mesh and leaves.all(func(leaf): return not leaf.visible), "The far open bus is the closed one-mesh model")
	view.camera.look_at_from_position(aim + Vector3(1.5, 0.8, 2.0), aim)
	view.model_lod.update(720.0, true)
	t._check(body.mesh == open and leaves.all(func(leaf): return leaf.visible), "The doors return with the near level")
	var dwell: float = bus.dwell_remaining
	bus.dwell_remaining = 0.0
	view.sync(0.2)
	var part: float = model.get_meta("door_progress")
	t._check(part > 0.4 and part < 0.7 and body.mesh == open and leaves[1].position.x > 0.0 and leaves[1].position.x < 0.105, "The doors close gradually")
	world.set_simulation_paused(true)
	view.sync(1.0)
	t._check(model.get_meta("door_progress") == part, "A pause holds the doors")
	world.set_simulation_paused(false)
	view.sync(1.0)
	t._check(body.mesh == closed and leaves.all(func(leaf): return not leaf.visible), "The closed bus is one plain mesh again")
	bus.dwell_remaining = dwell
	view.sync(1.0)
	t._check(body.mesh == open and model.get_meta("door_leaves") == leaves and view.geometry_builds == builds, "Opening again reuses the leaves without rebuilding the scene")
	world.view_mode._update_camera(0)


## Doors on a model without LOD levels, and none built before the first opening.
static func _plain_doors(t, view) -> void:
	var fresh := Color("7a5ab8")
	var lod_model: Node3D = view.model_lod.vehicle("bus", fresh)
	var early: bool = view.model_lod.templates.keys().any(func(key): return key[0] in ["bus_open", "bus_door"] and fresh in key)
	t._check(not early and lod_model.get_child_count() == 1, "A bus that never opened has no door parts")
	var plain: Node3D = view._shared_model(view.vehicle_root, "snow_vehicle" if view.season == "winter" else "vehicle", "bus", fresh, func(probe: Color) -> Node3D: return view._vehicle(_pose("bus", probe)))
	var body: MeshInstance3D = plain.get_child(0)
	var closed := body.mesh
	view.model_lod.set_bus_doors(plain, fresh, 1.0)
	var opened: bool = body.mesh == view.model_lod.bus_open_mesh(fresh, 0).mesh and plain.get_child_count() == 3
	view.model_lod.set_bus_doors(plain, fresh, 0.0)
	t._check(opened and body.mesh == closed and not plain.get_child(1).visible and not plain.get_child(2).visible, "Doors also work on a bus without LOD models")
	for model in [lod_model, plain]:
		model.get_parent().remove_child(model)
		model.queue_free()


static func _pose(kind: String, color: Color):
	var pose := State.VehiclePose.new()
	pose.kind = kind
	pose.color = color
	return pose


## Lamp centres as the game builds them on a plain or a baked LOD model.
static func _lamps_match(view, kind: String, lod_model: bool, expected: Array) -> bool:
	var pose = _pose(kind, Color("4f86b8"))
	pose.brake = true
	var model: Node3D = view.model_lod.vehicle(kind, pose.color) if lod_model else view._vehicle(pose)
	view.actors.road_lamps(view, model, pose)
	var groups: Array = model.get_meta("lamp_groups")
	var matches := groups.size() == expected.size()
	for i in mini(groups.size(), expected.size()):
		var lamps: Array = groups[i].get_children()
		matches = matches and lamps.size() == expected[i].size()
		for j in mini(lamps.size(), expected[i].size()):
			var off: Vector3 = (lamps[j].position - expected[i][j]).abs()
			matches = matches and maxf(off.x, maxf(off.y, off.z)) < 0.001
	model.get_parent().remove_child(model)
	model.queue_free()
	return matches
