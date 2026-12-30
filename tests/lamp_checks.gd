extends RefCounted
const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const LampLight := preload("res://scripts/view3d/static_lamp_light.gd")
const LampLighting := preload("res://scripts/view3d/lamp_lighting.gd")
const ShadowCompatibility := preload("res://scripts/view3d/shadow_compatibility.gd")
const Action := Main.Toolbar.Action

static func gesture(world, from: Vector2, to: Vector2) -> void:
	var canvas: Transform2D = world.get_canvas_transform()
	world._begin_interaction(0, canvas * from)
	world._move_interaction(0, canvas * to)
	world._end_interaction(0, canvas * to)

static func building(tree, check: Callable) -> void:
	var world = await Support.fresh_world(tree, tree._world, true)
	tree._world = world
	world._roads.replace([PackedVector2Array([Vector2(200, 300), Vector2(1100, 300)])])
	world._select_tool(Action.LAMP)
	check.call(world._toolbar._buttons.has(Action.LAMP) and Main.Toolbar.group_of(Action.LAMP) == Action.PLACES, "Lamp belongs to the building menu")
	gesture(world, Vector2(350, 300), Vector2(830, 300))
	var lamps: Array = world._features.duplicate()
	check.call(lamps.size() == 5 and world._history.size() == 1 and world._tool == Action.HAND, "One stroke builds five lamps and one undo step, then returns to Hand")
	if lamps.size() != 5: return
	check.call(lamps.all(func(lamp): return is_equal_approx(lamp.position.y, 340)) and is_equal_approx(lamps[1].position.x - lamps[0].position.x, 120), "Road lamps keep arc-length spacing and stand outside the carriageway")
	world._undo_last_track()
	check.call(world._features.is_empty(), "One undo removes the complete row")
	world._redo_last_action()
	check.call(world._features == lamps and lamps.all(func(lamp): return lamp.is_visible_in_tree()), "Redo restores the same lamps")
	world._house_rotation.clear_selection()
	var lamp: Node2D = lamps[2]
	var before: Vector2 = lamp.position
	gesture(world, before, Vector2(650, 460))
	check.call(lamp.position.distance_to(Vector2(650, 460)) < 1 and world._features.size() == 5, "Hand moves a lamp without adding another one")
	world._undo_last_track()
	check.call(lamp.position.is_equal_approx(before), "Undo restores the previous lamp position")
	world._redo_last_action()
	world._house_rotation.select_house(lamp)
	var rotation: float = lamp.rotation
	var handle: Vector2 = world._house_rotation.handle_position()
	gesture(world, handle, handle)
	check.call(not is_equal_approx(rotation, lamp.rotation), "Lamp arm can be rotated with the normal handle")
	world._undo_last_track()
	check.call(is_equal_approx(rotation, lamp.rotation), "Undo restores the lamp direction")
	world._select_tool(Action.LAMP)
	var depth: int = world._history.size()
	world._begin_interaction(0, world.get_canvas_transform() * Vector2(950, 300))
	world._move_interaction(0, world.get_canvas_transform() * Vector2(1070, 300))
	world._cancel_interaction()
	check.call(world._features.size() == 5 and world._history.size() == depth and world._lamp_stroke == null, "Cancelling a lamp stroke leaves no committed objects or undo step")
	var snapshot := Main.WorldStore.capture(world)
	check.call(Main.WorldStore.validate(snapshot), "Saved lamps pass world validation")
	world = await Support.fresh_world(tree, world, true)
	tree._world = world
	Main.WorldStore.restore(world, snapshot)
	check.call(world._features.size() == 5 and world._features.all(func(f): return f is Main.Lamp), "Loading restores real lamp objects")
	check.call(Main.WorldStore.capture(world).features == snapshot.features, "Lamp positions and rotations survive a save/load round trip")
	world._select_tool(Action.HAND)
	world._house_rotation.clear_selection()
	lamp = world._features[-1]
	var screen: Vector2 = world.get_canvas_transform() * lamp.position
	world._begin_interaction(0, screen)
	var trash: Vector2 = world._toolbar._remove.get_global_rect().get_center()
	world._move_interaction(0, trash)
	world._end_interaction(0, trash)
	check.call(world._features.size() == 4, "A lamp can be carried into the trash")
	world._undo_last_track()
	check.call(world._features.size() == 5, "Undo restores a trashed lamp")
	var probe := Main.Lamp.new()
	probe.world = world
	world.add_child(probe)
	probe.position = Vector2(750, 300)
	check.call(not probe.can_place(), "A lamp post cannot block the road")
	probe.position = world._features[0].position
	check.call(not probe.can_place(), "Overlapping lamp posts are rejected")
	probe.queue_free()
	world._select_tool(Action.LAMP)
	gesture(world, Vector2(150, 470), Vector2(150, 470))
	check.call(world._features.size() == 6 and world._features[-1].position.is_equal_approx(Vector2(150, 470)), "A lamp can also stand freely away from roads")
	var track := Main.Track.new()
	track.add_point(Vector2(100, 110))
	track.add_point(Vector2(1100, 110))
	track.finalize()
	world._track_layer.add_child(track)
	world._tracks.append(track)
	world._select_tool(Action.LAMP)
	gesture(world, Vector2(300, 110), Vector2(660, 110))
	check.call(world._features.size() == 10 and world._features.slice(-4).all(func(f): return is_equal_approx(f.position.y, 152)), "Rows also follow railway shoulders without blocking trains")
	world = await Support.fresh_world(tree, world, true)
	tree._world = world
	world._roads.replace([PackedVector2Array([Vector2(150, 400), Vector2(450, 400), Vector2(450, 200), Vector2(800, 200)])])
	world._select_tool(Action.LAMP)
	world._begin_interaction(0, world.get_canvas_transform() * Vector2(700, 200))
	world._move_interaction(0, world.get_canvas_transform() * Vector2(250, 400))
	var first: Vector2 = world._feature_preview.position
	world._move_interaction(0, world.get_canvas_transform() * Vector2(180, 400))
	check.call(world._feature_preview.position.is_equal_approx(first), "A reversed stroke around bends stays anchored at the initial lamp")
	world._end_interaction(0, world.get_canvas_transform() * Vector2(180, 400))
	check.call(world._features.size() >= 4 and world._features.all(func(f): return f.can_place()), "A curved row skips obstructed shoulders and keeps valid lamp posts clear")
	world._streams.paths.append(PackedVector2Array([Vector2(600, 500), Vector2(800, 500)]))
	world._streams.refresh()
	probe = Main.Lamp.new()
	probe.world = world
	probe.position = Vector2(700, 500)
	world.add_child(probe)
	check.call(not probe.can_place(), "Lamp posts cannot be placed in water")
	probe.queue_free()

static func view(tree, check: Callable) -> void:
	await static_light_checks(tree, check)
	var world = await Support.fresh_world(tree, tree._world)
	tree._world = world
	var lamp := Main.Lamp.new()
	lamp.world = world
	lamp.position = Vector2(600, 340)
	world.add_child(lamp)
	world._features.append(lamp)
	var depot := Main.Depot.new()
	depot.world = world
	depot.position = Vector2(350, 340)
	world.add_child(depot)
	world._features.append(depot)
	world._set_evening(false)
	world.set_view_mode(1)
	await ready(tree, world)
	var renderer = world.view_mode.view
	var lighting = renderer.lamp_lighting
	check.call(lighting != null and lighting.hybrid and lighting.entries.size() == 1 and lighting.static_light != null, "The real game derives hybrid 3D lighting from saved lamp features")
	if lighting == null: return
	var builds: int = renderer.geometry_builds
	var doors: Array = renderer.scenery._depot_doors[depot.get_instance_id()]
	check.call(doors.size() == 2 and doors.all(func(door): return is_instance_valid(door) and door.layers == 1), "Shed doors remain live meshes outside the baked static lamp layer")
	var closed: Vector3 = doors[0].position
	depot.barrier = 1
	renderer.scenery.sync_depots()
	check.call(doors[0].position != closed and renderer.geometry_builds == builds, "Shed doors slide under lamp illumination without rebuilding the world")
	var field = lighting.static_light.field
	check.call(lighting.slots.is_empty(), "A daytime 3D build defers the live reflectors")
	world.view_mode._focus = renderer.point(lamp.position)
	world.view_mode._distance = 8.0
	world.view_mode._yaw = -0.35
	world.view_mode._update_camera(0)
	world._set_evening(true)
	await tree.create_timer(0.6).timeout
	check.call(lighting.active_lights() > 0 and renderer.geometry_builds == builds, "Evening near a lamp creates live reflectors without rebuilding the world")
	check.call(lighting.static_light.field == field and lighting.static_light.materials.all(func(m): return m.emission_energy_multiplier == 1), "The evening switch keeps the prepared field and lights it without a rebuild")
	world._set_evening(false)
	for i in 3: await tree.process_frame
	check.call(lighting.static_light.materials.all(func(m): return m.emission_energy_multiplier == 0) and renderer.geometry_builds == builds, "Daylight disables baked lamp illumination without rebuilding the game")
	world._set_evening(true)
	for i in 3: await tree.process_frame
	check.call(lighting.static_light.field == field and lighting.static_light.materials.all(func(m): return m.emission_energy_multiplier == 1), "Evening reuses the prepared lamp illumination")
	world.set_view_mode(0)
	lamp.position.x += 200
	world.world_state.notify_edited()
	world.set_view_mode(1)
	await ready(tree, world)
	check.call(renderer.geometry_builds > builds and renderer.lamp_lighting.entries[0].position.is_equal_approx(lamp.position), "Editing a lamp refreshes its 3D position and static light field")
	world.set_view_mode(0)
	world._features.erase(lamp)
	lamp.queue_free()
	world.world_state.notify_edited()
	world.set_view_mode(1)
	await ready(tree, world)
	check.call(renderer.lamp_lighting == null and not (renderer.camera.cull_mask & 16), "Removing the last lamp clears both lighting and its camera layer")

## Only the lamps and the ground plate define the field. A rebuild that changes the
## scenery but leaves both alone must reuse the texture; every real lamp change drops it.
static func field_cache_checks(tree, check: Callable) -> void:
	LampLight.clear_cache()
	var view := LampView.new()
	view._ground_plate = Rect2(-10, -10, 20, 20)
	tree.root.add_child(view)
	var light = LampLight.new()
	view.add_child(light)
	var ground := _lamp_ground("groundtile", Vector3(0.0, 0.0, 0.0))
	view.static_root.add_child(ground)
	var entries := [
		{"head": Vector3(0.0, 1.4, 0.0)},
		{"head": Vector3(0.9, 1.4, 0.4)},
	]
	light.bake(view, entries)
	var field = light.field
	var bounds: Rect2 = light.bounds
	var pitch: float = light.pitch
	var first_material: StandardMaterial3D = ground.material_override
	var marker := MeshInstance3D.new()
	marker.mesh = BoxMesh.new()
	marker.position = Vector3(60.0, 0.0, 60.0)
	view.static_root.add_child(marker)
	var rebuilt = LampLight.new()
	view.add_child(rebuilt)
	rebuilt.bake(view, entries)
	check.call(rebuilt.field == field and rebuilt.bounds == bounds and rebuilt.pitch == pitch, "An unchanged lamp set and ground plate reuse the baked field texture")
	# Only the plate moves; the same heads must still invalidate the field.
	var current = rebuilt.field
	view._ground_plate = Rect2(-9, -10, 20, 20)
	rebuilt.bake(view, entries)
	check.call(rebuilt.field != current, "Moving only the ground plate invalidates the baked field")
	current = rebuilt.field
	rebuilt.bake(view, [{"head": Vector3(0.01, 1.4, 0.0)}, entries[1]])
	check.call(rebuilt.field != current, "Moving one lamp invalidates the baked field")
	current = rebuilt.field
	var added := entries.duplicate(true)
	added.append({"head": Vector3(5.0, 1.4, 5.0)})
	rebuilt.bake(view, added)
	check.call(rebuilt.field != current, "Adding a lamp invalidates the baked field")
	current = rebuilt.field
	rebuilt.bake(view, [entries[0]])
	check.call(rebuilt.field != current, "Removing a lamp invalidates the baked field")
	current = rebuilt.field
	var attached: StandardMaterial3D = ground.material_override
	LampLight.clear_cache()
	check.call(attached != null and attached.emission_texture == current, "clear_cache() leaves the attached material reading the old field")
	rebuilt.bake(view, entries)
	check.call(rebuilt.field != current and attached.emission_texture == current, "A fresh bake gets a new field while the old material still reads the original")
	check.call(first_material != null and first_material.emission_texture == field, "The first bake's ground material keeps its own field after later bakes")
	LampLight.clear_cache()
	view.queue_free()

## Both near checks now use the lamp AABB and the existing 3.2 m cells. They must
## return exactly what the original linear pass over every lamp returned, including
## the low/flat case and boxes touching a cell corner.
static func near_box_checks(tree, check: Callable) -> void:
	var view := LampView.new()
	view._ground_plate = Rect2(-20, -20, 40, 40)
	tree.root.add_child(view)
	var light = LampLight.new()
	view.add_child(light)
	var entries := [
		{"head": Vector3(-6.0, 1.4, -6.4)},
		{"head": Vector3(0.0, 1.4, 0.0)},
		{"head": Vector3(3.2, 1.4, 3.2)},
		{"head": Vector3(9.6, 1.4, -3.2)},
	]
	light.bake(view, entries)
	var same := true
	var cases := [
		[Vector3(3.3, 1.4, 0.0), Vector3(0.2, 0.2, 0.2)],
		[Vector3(3.1, 1.4, 0.0), Vector3(0.2, 0.2, 0.2)],
		[Vector3(0.0, -2.5, 0.0), Vector3(0.6, 0.6, 0.6)],
		[Vector3(3.1, -2.5, 0.0), Vector3(0.6, 0.6, 0.6)],
		[Vector3(3.3, -2.5, 0.0), Vector3(0.6, 0.6, 0.6)],
		[Vector3(0.0, 4.7, 0.0), Vector3(0.6, 0.6, 0.6)],
		[Vector3(3.2, 1.4, 3.2), Vector3(0.4, 0.4, 0.4)],
		[Vector3(6.3, 1.4, 3.2), Vector3(0.2, 0.2, 0.2)],
		[Vector3(50.0, 0.0, 50.0), Vector3(1.0, 1.0, 1.0)],
		[Vector3(0.0, 20.0, 0.0), Vector3(100.0, 100.0, 100.0)],
		[Vector3(0.0, 70.0, 0.0), Vector3(100.0, 100.0, 100.0)],
		[Vector3(0.0, 0.0, 0.0), Vector3(100.0, 1.0, 100.0)],
	]
	for item in cases:
		var node := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = item[1]
		node.mesh = mesh
		node.position = item[0]
		view.static_root.add_child(node)
		if light._near_lamp(node) != _reference_near_lamp(light, node): same = false
		node.free()
	check.call(same, "The lamp AABB and cell acceleration of _near_lamp matches the linear reference for boundary, low and far boxes")
	var ground_same := true
	for at in [Vector3(0.0, 0.0, 0.0), Vector3(3.1, 0.0, 0.0), Vector3(3.3, 0.0, 0.0), Vector3(-6.0, 0.0, -6.4), Vector3(50.0, 0.0, 50.0)]:
		var node := _lamp_ground("wash", at)
		view.static_root.add_child(node)
		if light._near_lamp_ground(node) != _reference_near_lamp_ground(light, node): ground_same = false
		node.free()
	var parent := Node3D.new()
	parent.position = Vector3(3.2, 0.0, 0.0)
	view.static_root.add_child(parent)
	var moved := _lamp_ground("wash", Vector3.ZERO)
	parent.add_child(moved)
	if light._near_lamp_ground(moved) != _reference_near_lamp_ground(light, moved): ground_same = false
	check.call(ground_same, "The XZ acceleration of _near_lamp_ground matches the linear reference, including a transformed parent")
	# A low box whose nearest point is 3.1999999 from a lamp: a Rect2.grow().end test
	# can lose this to float rounding, while the original linear check keeps it.
	var edge_view := LampView.new()
	edge_view._ground_plate = Rect2(-8, -8, 16, 16)
	tree.root.add_child(edge_view)
	var edge_light = LampLight.new()
	edge_view.add_child(edge_light)
	edge_light.bake(edge_view, [{"head": Vector3(-1.3, 1.4, 0.0)}, {"head": Vector3(0.41, 1.4, 0.0)}])
	var edge := MeshInstance3D.new()
	var edge_mesh := BoxMesh.new()
	edge_mesh.size = Vector3(0.2, 0.6, 0.6)
	edge.mesh = edge_mesh
	edge.position = Vector3(3.709999895, -2.5, 0.0)
	edge_view.static_root.add_child(edge)
	var edge_expected := _reference_near_lamp(edge_light, edge)
	check.call(edge_expected and edge_light._near_lamp(edge), "A low box just inside LAMP_RANGE survives the integer cell bounds where a grown Rect2 could round it away")
	edge_view.queue_free()
	view.queue_free()

static func _reference_near_lamp(light, node: MeshInstance3D) -> bool:
	var box: AABB = node.global_transform * node.mesh.get_aabb()
	var reach: float = LampLight.LAMP_RANGE * LampLight.LAMP_RANGE
	var low := box.position.y < 0.3
	for entry in light.lamps:
		var head: Vector3 = entry.head
		var closest := Vector3(
			clampf(head.x, box.position.x, box.end.x),
			clampf(head.y, box.position.y, box.end.y),
			clampf(head.z, box.position.z, box.end.z))
		if closest.distance_squared_to(head) < reach: return true
		if low:
			var flat := Vector2(
				clampf(head.x, box.position.x, box.end.x) - head.x,
				clampf(head.z, box.position.z, box.end.z) - head.z)
			if flat.length_squared() < reach: return true
	return false

static func _reference_near_lamp_ground(light, node: MultiMeshInstance3D) -> bool:
	var local: AABB = node.get_meta("ground_aabb", AABB())
	if local.size == Vector3.ZERO: local = node.get_aabb()
	if local.size == Vector3.ZERO and node.multimesh != null: local = node.multimesh.custom_aabb
	if local.size == Vector3.ZERO: return false
	var box: AABB = node.global_transform * local
	var reach: float = LampLight.LAMP_RANGE * LampLight.LAMP_RANGE
	for entry in light.lamps:
		var head: Vector3 = entry.head
		var flat := Vector2(
			clampf(head.x, box.position.x, box.end.x) - head.x,
			clampf(head.z, box.position.z, box.end.z) - head.z)
		if flat.length_squared() < reach: return true
	return false

static func _reference_contribution(at: Vector3, normal: Vector3, light: Vector3) -> float:
	var ray := light - at
	var distance := ray.length()
	if distance < 0.001 or distance >= 3.2: return 0.0
	var direction := ray / distance
	var cone := smoothstep(cos(deg_to_rad(48)), cos(deg_to_rad(38)), direction.y)
	return cone * maxf(0, normal.dot(direction)) * pow(1.0 - distance / 3.2, 2) * 0.65

## Directly compares sample_at() with the original contribution formula, using
## overlapping lamps on both sides of a cell border and a cell corner.
static func sample_reference_checks(check: Callable) -> void:
	var view := LampView.new()
	view._ground_plate = Rect2(-8, -8, 16, 16)
	var light = LampLight.new()
	view.add_child(light)
	var entries := [
		{"head": Vector3(3.1, 1.4, 0.0)},
		{"head": Vector3(3.3, 1.4, 0.0)},
		{"head": Vector3(0.0, 1.4, 3.2)},
		{"head": Vector3(3.2, 1.4, 3.2)},
	]
	light.bake(view, entries)
	var worst := 0.0
	for at in [
		Vector3(3.19, 0.06, 0.0), Vector3(3.2, 0.06, 0.0), Vector3(3.21, 0.06, 0.0),
		Vector3(3.2, 0.06, 3.2), Vector3(3.19, 0.06, 3.19), Vector3(0.01, 0.06, 3.19),
		Vector3(6.4, 0.06, 3.2), Vector3(-0.01, 0.06, -0.01)]:
		var expected := 0.0
		for entry in entries: expected += _reference_contribution(at, Vector3.UP, entry.head)
		worst = maxf(worst, absf(light.sample_at(at, Vector3.UP) - clampf(expected, 0.0, 1.0)))
	check.call(worst < 0.00001, "sample_at matches the original formula and a linear sum of overlapping lamps across cell borders")
	view.free()

## Hybrid lighting never shows the ground-glow quads; the non-hybrid path must keep
## them. Live reflectors wait for evening instead of being built in daylight.
static func halo_checks(check: Callable) -> void:
	var view := LampView.new()
	view.source.evening = false
	var lamps = LampLighting.new()
	view.add_child(lamps)
	var entries := [{"position": Vector2(0.0, 0.0), "outward": Vector2(1.0, 0.0), "height": 0.0}]
	lamps.hybrid = true
	lamps.configure(view, entries, 2)
	check.call(lamps.static_light != null and lamps._halos.get_child_count() == 0, "Hybrid lamps create no ground-glow MultiMesh")
	check.call(lamps.slots.is_empty(), "A daytime build defers the live reflectors")
	view.source.evening = true
	lamps._update_lit()
	check.call(lamps.slots.size() == 2 and lamps.slots.all(func(slot): return slot.node is SpotLight3D and slot.node.light_cull_mask == 3), "Evening creates the live reflectors on demand")
	check.call(not lamps._halos.visible, "Hybrid ground glow stays hidden")
	lamps.hybrid = false
	lamps.configure(view, entries, 1)
	check.call(lamps._halos.get_child_count() == 1 and lamps._halos.get_child(0) is MultiMeshInstance3D and lamps._halos.visible, "The non-hybrid path still builds and shows the ground-glow MultiMesh")
	view.free()

## The sparse bake must produce exactly the field the old full grid produced: every
## pixel of the two overlapping lamp footprints, the black rest and the bottom ramp.
static func field_raster_checks(check: Callable) -> void:
	var view := LampView.new()
	view._ground_plate = Rect2(-10, -10, 20, 20)
	var light = LampLight.new()
	view.add_child(light)
	var entries := [
		{"head": Vector3(0.0, 1.4, 0.0)},
		{"head": Vector3(0.9, 1.4, 0.4)},
	]
	light.bake(view, entries)
	var image: Image = light.field.get_image()
	check.call(image.get_size() == Vector2i(light.size.x, light.image_height), "The baked field has the sparse image size")
	var worst := 0
	var nonzero := 0
	for y in light.size.y:
		for x in light.size.x:
			var at: Vector2 = light.bounds.position + Vector2(x + 0.5, y + 0.5) * light.pitch
			var value := 0.0
			for entry in entries:
				value += _reference_contribution(Vector3(at.x, 0.06, at.y), Vector3.UP, entry.head)
			var expected := Color(clampf(value, 0, 1), clampf(value, 0, 1), clampf(value, 0, 1)).linear_to_srgb()
			var got := image.get_pixel(x, y)
			worst = maxi(worst, maxi(absi(roundi(got.r * 255.0) - roundi(expected.r * 255.0)), maxi(absi(roundi(got.g * 255.0) - roundi(expected.g * 255.0)), absi(roundi(got.b * 255.0) - roundi(expected.b * 255.0)))))
			if got.r > 0.0: nonzero += 1
	check.call(worst <= 1, "Every sparse field pixel matches the reference sRGB conversion within 1 LSB")
	check.call(nonzero > 0 and nonzero < light.size.x * light.size.y / 10, "Only the overlapping lamp footprints are written; the empty neighbour pixels stay black")
	check.call(image.get_pixel(0, 0).r == 0.0 and image.get_pixel(light.size.x - 1, light.size.y - 1).r == 0.0, "The empty corners of the field stay black")
	var gap := 0
	for x in light.size.x: gap = maxi(gap, roundi(image.get_pixel(x, light.size.y).r * 255.0))
	check.call(gap == 0, "The gap row between the field and its ramp stays black")
	var ramp := 0
	for x in light.size.x:
		var value := float(x) / maxf(light.size.x - 1, 1)
		var expected := Color(value, value, value).linear_to_srgb()
		var got := image.get_pixel(x, light.image_height - 1)
		ramp = maxi(ramp, absi(roundi(got.r * 255.0) - roundi(expected.r * 255.0)))
	check.call(ramp <= 1, "The whole bottom ramp row is written exactly like the reference")
	view.free()

## Five overlapping lamps add far more than 1.0 at the centre; the image must clamp.
static func field_clamp_check(check: Callable) -> void:
	var view := LampView.new()
	view._ground_plate = Rect2(-8, -8, 16, 16)
	var light = LampLight.new()
	view.add_child(light)
	var entries: Array = []
	for i in 5: entries.append({"head": Vector3(0.0, 1.4, 0.0)})
	light.bake(view, entries)
	var pixel := Vector2i(
		floori((0.0 - light.bounds.position.x) / light.pitch),
		floori((0.0 - light.bounds.position.y) / light.pitch))
	var at: Vector2 = light.bounds.position + (Vector2(pixel) + Vector2(0.5, 0.5)) * light.pitch
	var raw := 0.0
	for entry in entries:
		raw += _reference_contribution(Vector3(at.x, 0.06, at.y), Vector3.UP, entry.head)
	var got: Color = light.field.get_image().get_pixel(pixel.x, pixel.y)
	check.call(raw > 1.0 and got.r == 1.0 and got.g == 1.0 and got.b == 1.0, "Five lamps over one pixel saturate the field exactly at 1.0")
	view.free()

## The duplicated StandardMaterial3D must keep every source property and add exactly
## the world-space UV2 field used by the baked lamp light.
static func _ground_material_ok(material: StandardMaterial3D, light, source: StandardMaterial3D) -> bool:
	if material == null or source == null or material == source: return false
	var sx: float = 1.0 / (light.pitch * float(light.size.x))
	var sz: float = 1.0 / (light.pitch * float(light.image_height))
	var origin: Vector2 = light.bounds.position
	return (material.emission_enabled
		and material.emission == Color("ffd597")
		and material.emission_operator == BaseMaterial3D.EMISSION_OP_MULTIPLY
		and material.emission_on_uv2
		and material.emission_texture == light.field
		and material.emission_energy_multiplier == 1.0
		and not material.texture_repeat
		and material.uv2_triplanar
		and material.uv2_world_triplanar
		and material.uv2_triplanar_sharpness == 10.0
		and material.uv2_scale.is_equal_approx(Vector3(sx, 0.0, sz))
		and material.uv2_offset.is_equal_approx(Vector3(-origin.x * sx, 0.0, -origin.y * sz))
		and material.specular_mode == source.specular_mode
		and is_equal_approx(material.metallic_specular, source.metallic_specular)
		and material.cull_mode == source.cull_mode
		and material.vertex_color_use_as_albedo == source.vertex_color_use_as_albedo
		and material.vertex_color_is_srgb == source.vertex_color_is_srgb)

## World bounds of ground batches: overhanging washes, transformed parents and the
## fallbacks used by MultiMeshes that Scenery did not create.
static func ground_bounds_checks(tree, check: Callable) -> void:
	var view := LampView.new()
	tree.root.add_child(view)
	var light = LampLight.new()
	view.add_child(light)
	# A wash from the block ending at x = 1 still reaches the lamp at x = 4.21 (3.21
	# beyond the block). The old cell rectangle would have dropped this batch.
	var overhang := _lamp_ground("wash", Vector3(2.5, 0.0, 0.5))
	overhang.set_meta("ground_aabb", AABB(Vector3(-0.5, -0.005, -0.5), Vector3(6.0, 0.01, 2.0)))
	overhang.set_meta("ground_rect", Rect2(0, 0, 1, 1))
	view.static_root.add_child(overhang)
	var disc := _lamp_ground("flatdisc", Vector3(2.5, 0.0, 0.5))
	disc.set_meta("ground_aabb", AABB(Vector3(-0.5, -0.005, -0.5), Vector3(6.0, 0.01, 2.0)))
	view.static_root.add_child(disc)
	var far := _lamp_ground("wash", Vector3(0.5, 0.0, 0.5))
	far.remove_meta("ground_aabb")
	far.multimesh.custom_aabb = AABB(Vector3(0.0, -0.005, 0.0), Vector3(1.0, 0.01, 1.0))
	view.static_root.add_child(far)
	# The local AABB only reaches the lamp through the parent transform.
	var parent := Node3D.new()
	parent.position = Vector3(10.0, 0.0, 0.0)
	view.static_root.add_child(parent)
	var moved := _lamp_ground("groundtile", Vector3.ZERO)
	parent.add_child(moved)
	# No metadata: the MultiMesh's own custom AABB is the engine fallback.
	var custom := _lamp_ground("wash", Vector3(20.0, 0.0, 0.5))
	custom.remove_meta("ground_aabb")
	custom.multimesh.custom_aabb = AABB(Vector3(19.5, -0.005, 0.0), Vector3(1.0, 0.01, 1.0))
	view.static_root.add_child(custom)
	light.bake(view, [
		{"head": Vector3(4.21, 1.4, 0.5)},
		{"head": Vector3(10.0, 1.4, 0.5)},
		{"head": Vector3(20.0, 1.4, 0.5)},
	])
	check.call(overhang.material_override is StandardMaterial3D and disc.material_override is StandardMaterial3D, "A wash or flat disc whose real AABB overhangs the cell block still gets the lamp material 3.21 units beyond the block")
	check.call(moved.material_override is StandardMaterial3D, "A ground batch moved by a transformed parent is found by its world AABB")
	check.call(custom.material_override is StandardMaterial3D, "A MultiMesh without ground_aabb metadata falls back to its custom AABB")
	check.call(far.material_override == null and far.layers == 16, "A small batch ending at the old block edge stays standard at the same lamp")
	view.remove_child(light)
	light.free()
	view.queue_free()

## The production Scenery batches: real bounds, no shadow casting and the material
## duplicate chosen from the actual StandardMaterial3D (matte and glossy/cull_disabled).
static func scenery_ground_checks(tree, check: Callable) -> void:
	var matte := GroundSceneryView.new()
	tree.root.add_child(matte)
	var light = LampLight.new()
	matte.add_child(light)
	var scenery := preload("res://scripts/view3d/scenery.gd").new()
	scenery.view = matte
	var tile_basis := Basis.IDENTITY.scaled(Vector3(48.0 * GroundSceneryView.SCALE, 0.008, 48.0 * GroundSceneryView.SCALE))
	var tile: MultiMeshInstance3D = scenery._flush_batch("groundtile", {
		"poses": [Transform3D(tile_basis, Vector3(18.0, -0.014, 0.5))],
		"colors": PackedColorArray([Color("6f8a55")]), "thin": PackedByteArray([0]), "chunk": Vector2i.ZERO})
	var wash: MultiMeshInstance3D = scenery._flush_batch("wash", {
		"poses": [Transform3D(Basis.IDENTITY.scaled(Vector3(8.0, 0.002, 8.0)), Vector3(17.0, -0.006, 0.5))],
		"colors": PackedColorArray([Color("80ae65")]), "thin": PackedByteArray([0]), "chunk": Vector2i.ZERO})
	var far: MultiMeshInstance3D = scenery._flush_batch("flatdisc", {
		"poses": [Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, 0.002, 1.0)), Vector3(0.5, -0.006, 0.5))],
		"colors": PackedColorArray([Color("80ae65")]), "thin": PackedByteArray([0]), "chunk": Vector2i.ZERO})
	await light.bake(matte, [{"head": Vector3(18.57, 1.4, 0.5)}])
	var wash_box: AABB = wash.get_meta("ground_aabb", AABB())
	var far_box: AABB = far.get_meta("ground_aabb", AABB())
	var tile_material: StandardMaterial3D = tile.material_override as StandardMaterial3D
	var wash_material: StandardMaterial3D = wash.material_override as StandardMaterial3D
	var tile_source: StandardMaterial3D = tile.multimesh.mesh.surface_get_material(0) as StandardMaterial3D
	var tile_mesh: Mesh = tile.multimesh.mesh
	var tile_ok := tile_mesh is ArrayMesh
	var tile_vertices := PackedVector3Array()
	var tile_normals := PackedVector3Array()
	var tile_indices := PackedInt32Array()
	if tile_ok:
		var arrays: Array = (tile_mesh as ArrayMesh).surface_get_arrays(0)
		if arrays[Mesh.ARRAY_VERTEX] != null and arrays[Mesh.ARRAY_NORMAL] != null and arrays[Mesh.ARRAY_INDEX] != null:
			tile_vertices = arrays[Mesh.ARRAY_VERTEX]
			tile_normals = arrays[Mesh.ARRAY_NORMAL]
			tile_indices = arrays[Mesh.ARRAY_INDEX]
	var counts_ok := tile_ok and tile_vertices.size() == 4 and tile_normals.size() == 4 and tile_indices.size() == 6
	check.call(counts_ok, "A ground tile is an ArrayMesh with four vertices, four normals and six indices")
	if counts_ok:
		var corners := {}
		for vertex in tile_vertices: corners[Vector2(vertex.x, vertex.z)] = true
		var flat_top := corners.size() == 4
		for corner in [Vector2(-0.5, -0.5), Vector2(-0.5, 0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5)]:
			flat_top = flat_top and corners.has(corner)
		for vertex in tile_vertices: flat_top = flat_top and is_equal_approx(vertex.y, 0.5)
		for normal in tile_normals: flat_top = flat_top and normal.dot(Vector3.UP) > 0.9999
		var first := (tile_vertices[tile_indices[1]] - tile_vertices[tile_indices[0]]).cross(tile_vertices[tile_indices[2]] - tile_vertices[tile_indices[0]])
		var second := (tile_vertices[tile_indices[4]] - tile_vertices[tile_indices[3]]).cross(tile_vertices[tile_indices[5]] - tile_vertices[tile_indices[3]])
		var field_arrays: Array = scenery._field_tile_mesh().surface_get_arrays(0)
		var field_vertices: PackedVector3Array = field_arrays[Mesh.ARRAY_VERTEX]
		var field_indices: PackedInt32Array = field_arrays[Mesh.ARRAY_INDEX]
		var field_cross := (field_vertices[field_indices[1]] - field_vertices[field_indices[0]]).cross(field_vertices[field_indices[2]] - field_vertices[field_indices[0]])
		var half := 48.0 * GroundSceneryView.SCALE * 0.5
		var expected := AABB(Vector3(18.0 - half, -0.010, 0.5 - half), Vector3(half * 2.0, 0.0, half * 2.0))
		var tile_box: AABB = tile.get_meta("ground_aabb", AABB())
		var tile_custom: AABB = tile.multimesh.custom_aabb
		check.call(flat_top, "The ground tile has exact unit-square XZ corners at y = 0.5 and up normals")
		check.call(first.y < 0.0 and second.y < 0.0 and first.normalized().is_equal_approx(second.normalized()) and first.normalized().is_equal_approx(field_cross.normalized()), "Both ground tile triangles wind clockwise from above, matching the field tile")
		check.call(tile_box.position.is_equal_approx(expected.position) and tile_box.size.is_equal_approx(expected.size)
			and tile_custom.position.is_equal_approx(expected.position) and tile_custom.size.is_equal_approx(expected.size), "A ground tile at production scale keeps the exact top AABB and a positive custom AABB")
	else:
		check.call(false, "Ground tile corners, winding and bounds can be inspected")
	check.call(tile.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and wash.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "Production ground and wash batches cast no shadow")
	check.call(tile_material != null and tile_material.emission_on_uv2 and tile_material.uv2_world_triplanar, "The ground tile receives the triplanar world-space lamp field")
	check.call(tile_material != null and tile_material == wash_material and _ground_material_ok(tile_material, light, tile_source), "Production ground and wash batches near a lamp share one StandardMaterial3D with the world-space UV2 field")
	check.call(tile_material != null and tile_material.specular_mode == BaseMaterial3D.SPECULAR_DISABLED and tile_material.cull_mode == BaseMaterial3D.CULL_BACK and is_equal_approx(tile_material.metallic_specular, 0.15), "The matte source material keeps its specular and culling on the duplicate")
	check.call(wash_box.position.x <= 18.57 and wash_box.end.x >= 18.57 and wash_box.position.z <= 0.5 and wash_box.end.z >= 0.5, "A scaled wash keeps its real overhanging AABB")
	check.call(far.material_override == null and far_box.end.x < 18.57, "A far production flat disc keeps its standard material")
	matte.remove_child(light)
	light.free()
	matte.queue_free()
	var glossy := GroundSceneryView.new()
	glossy.matte_lighting = false
	glossy.closed_primitive_culling = false
	tree.root.add_child(glossy)
	var light2 = LampLight.new()
	glossy.add_child(light2)
	var scenery2 := preload("res://scripts/view3d/scenery.gd").new()
	scenery2.view = glossy
	var wash2: MultiMeshInstance3D = scenery2._flush_batch("wash", {
		"poses": [Transform3D(Basis.IDENTITY.scaled(Vector3(2.0, 0.002, 2.0)), Vector3.ZERO)],
		"colors": PackedColorArray([Color("80ae65")]), "thin": PackedByteArray([0]), "chunk": Vector2i.ZERO})
	var tile2: MultiMeshInstance3D = scenery2._flush_batch("groundtile", {
		"poses": [Transform3D(Basis.IDENTITY, Vector3(0.5, -0.014, 0.5))],
		"colors": PackedColorArray([Color("6f8a55")]), "thin": PackedByteArray([0]), "chunk": Vector2i.ZERO})
	await light2.bake(glossy, [{"head": Vector3(0.0, 1.4, 0.0)}])
	var wash2_material: StandardMaterial3D = wash2.material_override as StandardMaterial3D
	var wash2_source: StandardMaterial3D = wash2.multimesh.mesh.surface_get_material(0) as StandardMaterial3D
	var tile2_material: StandardMaterial3D = tile2.material_override as StandardMaterial3D
	var tile2_source: StandardMaterial3D = tile2.multimesh.mesh.surface_get_material(0) as StandardMaterial3D
	check.call(wash2_material != null and wash2_source != null and wash2_source.specular_mode == BaseMaterial3D.SPECULAR_SCHLICK_GGX and wash2_source.cull_mode == BaseMaterial3D.CULL_DISABLED and _ground_material_ok(wash2_material, light2, wash2_source), "A glossy cull_disabled source material keeps both properties and gets the world-space field")
	check.call(tile2_material != null and tile2_source != null and tile2_source.cull_mode == BaseMaterial3D.CULL_DISABLED and _ground_material_ok(tile2_material, light2, tile2_source), "A top-quad ground tile with closed culling off keeps its cull_disabled source and gets the same world-space field")
	glossy.remove_child(light2)
	light2.free()
	glossy.queue_free()

## The real terrain build: a forest cell beside meadow makes one top and four upright
## side instances in the same groundtile batch. Repainting a neighbour across a chunk
## boundary must rebuild the border chunk and make the shared side appear and disappear.
static func terrain_ground_checks(tree, check: Callable) -> void:
	var view := GroundSceneryView.new()
	tree.root.add_child(view)
	var scenery := preload("res://scripts/view3d/scenery.gd").new()
	scenery.view = view
	scenery.geometry = {"landscape": {Vector2i(8, 8): "forest"}, "season": "summer", "lakes": []}
	scenery._tree_layout.begin(scenery.geometry)
	await scenery._terrain()
	var batch: Dictionary = scenery._batches["groundtile"][Vector2i(0, 0)]
	check.call(batch.poses.size() == 5 and _normal_count(batch, Vector3.UP) == 1
		and _normal_count(batch, Vector3.RIGHT) == 1 and _normal_count(batch, Vector3.LEFT) == 1
		and _normal_count(batch, Vector3.BACK) == 1 and _normal_count(batch, Vector3.FORWARD) == 1,
		"A forest cell beside meadow builds one top and four outward side quads in one ground batch")
	var mesh: ArrayMesh = scenery._mesh("groundtile")
	var arrays: Array = mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var centre := Vector2(8.5, 8.5) * 48.0 * GroundSceneryView.SCALE
	var side_count := 0
	var sides_ok := true
	var geometry_ok := true
	for pose in batch.poses:
		var normal: Vector3 = (pose.basis * Vector3.UP).normalized()
		if normal.dot(Vector3.UP) > 0.999: continue
		side_count += 1
		var box: AABB = pose * mesh.get_aabb()
		# Each of the four sides must be 0.96 wide, 8 mm tall and stand on its own
		# cell edge, with the skirt hanging from y = -0.010 down to y = -0.018.
		# The flat axis keeps a sub-millimetre mesh-AABB epsilon, so only the wide
		# axis is compared to 0.96 exactly.
		var width_ok := is_equal_approx(maxf(box.size.x, box.size.z), 0.96)
		var ends_ok := is_equal_approx(box.position.y, -0.018) and is_equal_approx(box.position.y + box.size.y, -0.010)
		var edge_ok: bool
		if absf(normal.x) > 0.99:
			edge_ok = is_equal_approx(box.position.x, centre.x + signf(normal.x) * 0.48)
		else:
			edge_ok = is_equal_approx(box.position.z, centre.y + signf(normal.z) * 0.48)
		geometry_ok = geometry_ok and width_ok and ends_ok and edge_ok
		var first: Vector3 = pose * vertices[indices[0]]
		var second: Vector3 = pose * vertices[indices[1]]
		var third: Vector3 = pose * vertices[indices[2]]
		var front := (second - first).cross(third - first).normalized()
		sides_ok = sides_ok and front.dot(normal) < -0.99
	check.call(side_count == 4 and geometry_ok, "Every side is 0.96 wide, 8 mm tall and on its own cell edge (y from -0.018 to -0.010)")
	check.call(sides_ok, "Every rotated side keeps its clockwise front face outward")
	var node: MultiMeshInstance3D = scenery._flush_batch("groundtile", batch)
	var chunk_box: AABB = node.get_meta("ground_aabb", AABB())
	var expected := AABB(Vector3(centre.x - 0.48, -0.018, centre.y - 0.48), Vector3(0.96, 0.008, 0.96))
	check.call(chunk_box.position.distance_to(expected.position) < 0.0001 and chunk_box.size.distance_to(expected.size) < 0.0001
		and node.multimesh.custom_aabb.position.distance_to(expected.position) < 0.0001 and node.multimesh.custom_aabb.size.distance_to(expected.size) < 0.0001, "The ground batch AABB includes the upright sides and keeps the cell footprint")
	view.queue_free()

	var edge_view := GroundSceneryView.new()
	tree.root.add_child(edge_view)
	var edge := preload("res://scripts/view3d/scenery.gd").new()
	edge.view = edge_view
	edge.geometry = {"landscape": {Vector2i(15, 0): "forest"}, "season": "summer", "lakes": []}
	edge._tree_layout.begin(edge.geometry)
	await edge._terrain()
	var edge_batch: Dictionary = edge._batches["groundtile"][Vector2i(0, 0)]
	check.call(_normal_count(edge_batch, Vector3.RIGHT) == 1, "A forest cell at the chunk edge builds its east side")
	edge.geometry.landscape[Vector2i(16, 0)] = "forest"
	edge._batches.clear()
	edge._used_keys.clear()
	edge.cache_misses = 0
	await edge._terrain()
	edge_batch = edge._batches["groundtile"][Vector2i(0, 0)]
	check.call(edge.cache_misses > 0 and _normal_count(edge_batch, Vector3.RIGHT) == 0, "Repainting the neighbour across the chunk border removes the shared side and rebuilds the chunk")
	edge.geometry.landscape.erase(Vector2i(16, 0))
	edge._batches.clear()
	edge._used_keys.clear()
	await edge._terrain()
	edge_batch = edge._batches["groundtile"][Vector2i(0, 0)]
	check.call(_normal_count(edge_batch, Vector3.RIGHT) == 1, "Repainting the neighbour back to meadow restores the shared side")
	edge_view.queue_free()

static func _normal_count(batch: Dictionary, normal: Vector3) -> int:
	var count := 0
	for pose in batch.poses:
		if (pose.basis * Vector3.UP).normalized().dot(normal) > 0.999: count += 1
	return count

## PowerVR BXM needs the alpha-scissor opaque path. Check the source material marker
## and the view flag, and that an unmarked source stays fully opaque.
static func alpha_scissor_checks(tree, check: Callable) -> void:
	var view := LampView.new()
	tree.root.add_child(view)
	var light = LampLight.new()
	view.add_child(light)
	var marked := _lamp_ground("groundtile", Vector3.ZERO)
	var marked_source := marked.multimesh.mesh.material as StandardMaterial3D
	ShadowCompatibility.configure_opaque(marked_source)
	view.static_root.add_child(marked)
	var plain := _lamp_ground("groundtile", Vector3(0.5, 0.0, 0.0))
	view.static_root.add_child(plain)
	light.bake(view, [{"head": Vector3(0.0, 1.4, 0.0)}])
	var marked_material: StandardMaterial3D = marked.material_override as StandardMaterial3D
	var plain_material: StandardMaterial3D = plain.material_override as StandardMaterial3D
	check.call(marked_material != null and marked_material.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR and marked_material.alpha_scissor_threshold == 0.0 and ShadowCompatibility.is_opaque(marked_material), "A material marked by ShadowCompatibility becomes an opaque alpha-scissor duplicate")
	check.call(plain_material != null and plain_material.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and ShadowCompatibility.is_opaque(plain_material), "An unmarked ground source stays a plain opaque duplicate")
	check.call(marked_material != plain_material, "Alpha-scissor and plain ground batches keep separate StandardMaterial3D duplicates")
	view.remove_child(light)
	light.free()
	view.queue_free()
	var forced := LampView.new()
	forced.shadow_compatibility = true
	tree.root.add_child(forced)
	var light2 = LampLight.new()
	forced.add_child(light2)
	var node := _lamp_ground("wash", Vector3.ZERO)
	forced.static_root.add_child(node)
	light2.bake(forced, [{"head": Vector3(0.0, 1.4, 0.0)}])
	var forced_material: StandardMaterial3D = node.material_override as StandardMaterial3D
	check.call(forced_material != null and forced_material.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR and forced_material.alpha_scissor_threshold == 0.0 and ShadowCompatibility.is_opaque(forced_material), "shadow_compatibility on the view forces the alpha-scissor duplicate for an unmarked ground batch")
	forced.remove_child(light2)
	light2.free()
	forced.queue_free()

## The bake visits every static instance so all of them keep layer 16 for the live
## spotlights (mask 3), but only meshes within a lamp's reach pay for UV2 and a material copy.
static func static_light_checks(tree, check: Callable) -> void:
	field_raster_checks(check)
	field_clamp_check(check)
	field_cache_checks(tree, check)
	near_box_checks(tree, check)
	sample_reference_checks(check)
	halo_checks(check)
	ground_bounds_checks(tree, check)
	await scenery_ground_checks(tree, check)
	await terrain_ground_checks(tree, check)
	alpha_scissor_checks(tree, check)
	var view := LampView.new()
	tree.root.add_child(view)
	var light = LampLight.new()
	view.add_child(light)
	var near := _lamp_surface()
	near.position = Vector3(0.4, 0.4, 0)
	view.static_root.add_child(near)
	var far := _lamp_surface()
	far.position = Vector3(40.0, 0.4, 0)
	view.static_root.add_child(far)
	var canopy := _lamp_surface()
	canopy.position = Vector3(0.7, 0.4, 0)
	canopy.set_meta("forest_hlod", true)
	view.static_root.add_child(canopy)
	var far_canopy := _lamp_surface()
	far_canopy.position = Vector3(40.0, 0.4, 0)
	far_canopy.set_meta("forest_hlod", true)
	view.static_root.add_child(far_canopy)
	var low := _lamp_surface()
	low.position = Vector3(0, -2.5, 0)
	view.static_root.add_child(low)
	var shared_ground := StandardMaterial3D.new()
	shared_ground.albedo_color = Color.WHITE
	shared_ground.vertex_color_use_as_albedo = true
	shared_ground.vertex_color_is_srgb = true
	shared_ground.roughness = 0.95
	shared_ground.metallic_specular = 0.15
	shared_ground.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	shared_ground.cull_mode = BaseMaterial3D.CULL_BACK
	var ground := {}
	for kind in ["groundtile", "fieldtile", "wash", "flatdisc", "slab"]:
		var node := _lamp_ground(kind, Vector3(0.5, 0.0, 0.4), shared_ground)
		view.static_root.add_child(node)
		ground[kind] = node
	ground["groundtile"].material_override = shared_ground
	var far_ground := _lamp_ground("groundtile", Vector3(40.0, 0.0, 0.0), shared_ground)
	view.static_root.add_child(far_ground)
	var shared_surface := StandardMaterial3D.new()
	shared_surface.albedo_color = Color("c8b49a")
	var other_surface := StandardMaterial3D.new()
	other_surface.albedo_color = Color("7a9ac8")
	var shared_a := _lamp_surface()
	shared_a.material_override = shared_surface
	shared_a.position = Vector3(0.2, 0.4, 0.2)
	view.static_root.add_child(shared_a)
	var shared_b := _lamp_surface()
	shared_b.material_override = shared_surface
	shared_b.position = Vector3(0.3, 0.7, 0.2)
	view.static_root.add_child(shared_b)
	var separate := _lamp_surface()
	separate.material_override = other_surface
	separate.position = Vector3(0.2, 1.0, 0.3)
	view.static_root.add_child(separate)
	view.source.evening = true
	var near_mesh: Mesh = near.mesh
	var far_mesh: Mesh = far.mesh
	var canopy_mesh: Mesh = canopy.mesh
	var far_canopy_mesh: Mesh = far_canopy.mesh
	var low_mesh: Mesh = low.mesh
	light.bake(view, [{"head": Vector3(0, 1.4, 0)}])
	var baked: Array = near.mesh.surface_get_arrays(0) if near.mesh is ArrayMesh else []
	var baked_material: StandardMaterial3D = near.mesh.surface_get_material(0) if near.mesh is ArrayMesh else null
	var low_baked: Array = low.mesh.surface_get_arrays(0) if low.mesh is ArrayMesh else []
	var shared_a_material: StandardMaterial3D = shared_a.mesh.surface_get_material(0) if shared_a.mesh is ArrayMesh else null
	var shared_b_material: StandardMaterial3D = shared_b.mesh.surface_get_material(0) if shared_b.mesh is ArrayMesh else null
	var separate_material: StandardMaterial3D = separate.mesh.surface_get_material(0) if separate.mesh is ArrayMesh else null
	check.call(near.layers == 16 and near.mesh != near_mesh and not baked.is_empty() and baked[Mesh.ARRAY_TEX_UV2] != null and baked_material != null and baked_material.emission_enabled and baked_material.emission_on_uv2, "A surface within a lamp's reach is baked on the static layer")
	check.call(shared_a_material != null and shared_a_material == shared_b_material and separate_material != null and separate_material != shared_a_material, "Two surfaces with the same source share one baked material; a different source keeps its own")
	check.call(far.layers == 16 and far.mesh == far_mesh and not light.originals.any(func(item): return item.node == far), "A static mesh beyond every lamp gets the layer but keeps its original mesh")
	check.call(canopy.layers == 16 and canopy.mesh != canopy_mesh, "A forest canopy beside a lamp is baked like any other static mesh")
	check.call(far_canopy.layers == 16 and far_canopy.mesh == far_canopy_mesh and not light.originals.any(func(item): return item.node == far_canopy), "A far canopy gets the static layer without baking its crowns")
	check.call(low.layers == 16 and low.mesh != low_mesh and not low_baked.is_empty() and low_baked[Mesh.ARRAY_TEX_UV2] != null, "A low surface under a lamp is baked even when its 3D distance is too large")
	var near_ground: Array = ["groundtile", "fieldtile", "wash", "flatdisc"]
	check.call(near_ground.all(func(kind):
		var node: MultiMeshInstance3D = ground[kind]
		var material: StandardMaterial3D = node.material_override as StandardMaterial3D
		return node.layers == 16 and _ground_material_ok(material, light, shared_ground)), "Ground tiles, fields, washes and flat discs beside a lamp get a duplicate with the shared world-space UV2 field")
	check.call(ground["groundtile"].material_override == ground["fieldtile"].material_override and ground["fieldtile"].material_override == ground["wash"].material_override and ground["wash"].material_override == ground["flatdisc"].material_override, "All near ground layers with the same source share one StandardMaterial3D duplicate")
	check.call(ground["slab"].material_override == null and far_ground.material_override == null and far_ground.layers == 16, "Fences, crop rows and far ground keep their original material and only get the static layer")
	check.call((ground["fieldtile"].material_override as StandardMaterial3D).emission_energy_multiplier == 1.0 and far_ground.layers == 16, "The ground duplicate starts lit with the evening field")
	check.call(view.camera.cull_mask == 1 | 16, "The bake enables the static layer on the camera")
	light.set_lit(false)
	check.call(light.materials.all(func(material): return material.emission_energy_multiplier == 0.0) and light.ground_materials.all(func(material): return material.emission_energy_multiplier == 0.0), "Daylight switches off the baked emission on both meshes and ground duplicates")
	light.set_lit(true)
	check.call(light.materials.all(func(material): return material.emission_energy_multiplier == 1.0) and light.ground_materials.all(func(material): return material.emission_energy_multiplier == 1.0), "Evening switches the baked emission back on for meshes and ground duplicates")
	view.remove_child(light)
	light.free()
	check.call(near.mesh == near_mesh and far.mesh == far_mesh and canopy.mesh == canopy_mesh and far_canopy.mesh == far_canopy_mesh and low.mesh == low_mesh and near.layers == 1 and far.layers == 1 and canopy.layers == 1 and far_canopy.layers == 1 and low.layers == 1 and view.camera.cull_mask == 1, "Leaving the tree restores every mesh, layer and the camera mask")
	check.call(ground["groundtile"].material_override == shared_ground and ground["fieldtile"].material_override == null and ground["wash"].material_override == null and ground["flatdisc"].material_override == null and ground["slab"].material_override == null and far_ground.material_override == null and ground["groundtile"].layers == 1 and far_ground.layers == 1, "Leaving the tree restores the original ground material overrides and layers")
	view.queue_free()

static func _lamp_surface() -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.6, 0.6, 0.6)
	node.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("b9c4bc")
	node.material_override = material
	return node

## A flat ground batch like Scenery makes it: one instance, sRGB instance colour and
## the real local AABB the lamp light uses to decide whether the block is near.
## A shared source material models the production view.material() cache.
static func _lamp_ground(kind: String, at: Vector3, source: StandardMaterial3D = null) -> MultiMeshInstance3D:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.8, 0.01, 0.8)
	var material := source
	if material == null:
		material = StandardMaterial3D.new()
		material.albedo_color = Color.WHITE
		material.vertex_color_use_as_albedo = true
		material.vertex_color_is_srgb = true
		material.roughness = 0.95
		material.metallic_specular = 0.15
		material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		material.cull_mode = BaseMaterial3D.CULL_BACK
	mesh.material = material
	multi.mesh = mesh
	multi.instance_count = 1
	multi.set_instance_transform(0, Transform3D(Basis.IDENTITY, at))
	multi.set_instance_color(0, Color("80ae65"))
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.set_meta("scenery_kind", kind)
	node.set_meta("ground_aabb", AABB(Vector3(at.x - 0.4, -0.005, at.z - 0.4), Vector3(0.8, 0.01, 0.8)))
	return node

class LampView extends Node3D:
	var static_root := Node3D.new()
	var camera := Camera3D.new()
	var _ground_plate := Rect2(-12, -12, 24, 24)
	const SCALE := 1.0
	var matte_lighting := true
	var shadow_compatibility := false
	var source := {"evening": false, "season": "summer"}
	var _materials := {}

	func _init() -> void:
		add_child(static_root)
		camera.cull_mask = 1
		add_child(camera)

	## Enough of WorldView for lamp_lighting.configure() in the halo checks.
	func material(color: Color, closed := false, tinted := false) -> StandardMaterial3D:
		var key := "%s|%s|%s" % [color.to_html(), closed, tinted]
		if not _materials.has(key):
			var mat := StandardMaterial3D.new()
			mat.albedo_color = color
			mat.vertex_color_use_as_albedo = tinted
			mat.vertex_color_is_srgb = tinted
			mat.roughness = 0.95
			mat.metallic_specular = 0.15
			mat.cull_mode = BaseMaterial3D.CULL_BACK if closed else BaseMaterial3D.CULL_DISABLED
			_materials[key] = mat
		return _materials[key]

	func vertex_material() -> StandardMaterial3D:
		if not _materials.has("vertex"):
			var mat := StandardMaterial3D.new()
			mat.vertex_color_use_as_albedo = true
			mat.vertex_color_is_srgb = true
			mat.roughness = 0.95
			mat.metallic_specular = 0.15
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			_materials["vertex"] = mat
		return _materials["vertex"]

	func box(parent: Node3D, size: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
		var node := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = size
		node.mesh = mesh
		node.material_override = material(color)
		node.position = at
		parent.add_child(node)
		return node

	func cylinder(parent: Node3D, radius: float, height: float, at: Vector3, color: Color) -> MeshInstance3D:
		var node := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = radius
		mesh.bottom_radius = radius
		mesh.height = height
		mesh.radial_segments = 12
		node.mesh = mesh
		node.material_override = material(color)
		node.position = at
		parent.add_child(node)
		return node

	func pack_meshes(_parent: Node3D, _textured := false) -> void:
		pass

	func point(p: Vector2, height := 0.0) -> Vector3:
		return Vector3(p.x * SCALE, height, p.y * SCALE)

## Enough of WorldView for Scenery._flush_batch and the lamp bake. The material method
## follows WorldView.material(), so the source material really carries the tested flags.
class GroundSceneryView extends Node3D:
	const Palette := preload("res://scripts/view3d/palette.gd")
	var static_root := Node3D.new()
	var camera := Camera3D.new()
	var _ground_plate := Rect2(-200, -200, 400, 400)
	const SCALE := 0.02
	var matte_lighting := true
	var closed_primitive_culling := true
	var shadow_compatibility := false
	var source := {"evening": true}
	var model_lod_enabled := false
	var distance_details := false
	var painted_shadows := false
	var lite_casters := false
	var fake_shadows := false
	var fake_shadows_visible := false
	var detail_range := 24.0
	var _materials := {}

	func _init() -> void:
		add_child(static_root)
		camera.cull_mask = 1
		add_child(camera)

	func point(p: Vector2, height := 0.0) -> Vector3:
		return Vector3(p.x * SCALE, height, p.y * SCALE)

	func yield_if_due() -> void:
		await get_tree().process_frame

	func material(color: Color, closed := false, tinted := false) -> StandardMaterial3D:
		var key := "%s|%s|%s|%s|%s" % [color.to_html(), closed, tinted, matte_lighting, closed_primitive_culling]
		if not _materials.has(key):
			var mat := StandardMaterial3D.new()
			mat.albedo_color = color
			mat.vertex_color_use_as_albedo = tinted
			mat.vertex_color_is_srgb = tinted
			mat.roughness = 0.95
			mat.metallic_specular = 0.15
			if matte_lighting: mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
			mat.cull_mode = BaseMaterial3D.CULL_BACK if (closed and closed_primitive_culling) else BaseMaterial3D.CULL_DISABLED
			_materials[key] = mat
		return _materials[key]

static func ready(tree, world) -> void:
	for i in 100:
		await tree.process_frame
		if world.view_mode.active() and not world.view_mode.preparing: return
	assert(false, "Lamp test: 3D view did not finish preparing")
