extends RefCounted
## Christmas state in 2D and 3D: the station, the crate and the 3D decorations follow
## the mode only in winter in December, the decorations are distance-detail nodes
## under the model LOD, their lights follow the evening, and nothing changes when the
## mode is off. Renders go to the directory given by --christmas-renders=<dir>.

const Support := preload("res://tests/test_support.gd")
const Main := preload("res://scripts/main.gd")
const WorldView := preload("res://scripts/view3d/world_view.gd")
const ChristmasModels := preload("res://scripts/view3d/christmas_models.gd")
const CharacterModels := preload("res://scripts/view3d/character_models.gd")


static func run(t) -> void:
	t._world = await Support.fresh_world(t, t._world, true, true)
	var world = t._world
	world.set_calendar_month(12)
	world._set_season("winter")
	var track := Main.Track.new()
	var curve := Curve2D.new()
	curve.add_point(Vector2(100, 400))
	curve.add_point(Vector2(1100, 400))
	track.use_curve(curve, false)
	world._track_layer.add_child(track)
	world._tracks.append(track)
	world._network.refresh()
	world._select_tool(world.Toolbar.Action.STATION)
	world._begin_station_placement(Vector2(440, 400))
	world._finish_station_placement()
	var station = world._stations.back()
	var crate := Main.Cargo.new()
	world._cargo_layer.add_child(crate)
	crate.position = Vector2(440, 300)
	world._cargo.append(crate)

	# 2D: the mode reaches the station and the crate, and only while it is shown.
	world._set_christmas(false)
	t._check(not station.christmas and not crate._christmas_shown(), "Christmas off leaves the station and crate as before")
	world._set_christmas(true)
	t._check(station.christmas and crate._christmas_shown(), "Christmas on in winter December decorates the station and wraps the crate")
	world._set_evening(true)
	t._check(station.evening and station.christmas, "The evening lights the station decorations")
	world._set_evening(false)
	world._set_season("summer")
	t._check(not station.christmas and not crate._christmas_shown(), "Summer never shows the Christmas decorations")
	world._set_season("winter")
	world.set_calendar_month(1)
	t._check(world._christmas and not world.christmas_active() and not station.christmas, "January keeps the saved choice but shows nothing")
	world.set_calendar_month(12)

	# 3D: decorations are distance-detail nodes that exist only when the mode is shown.
	var view := WorldView.new()
	view.model_lod_enabled = true
	world.add_child(view)
	await view.rebuild(world.world_state)
	view.sync()
	t._check(view.model_lod_enabled, "The Christmas 3D check runs with the model LOD on")
	var decor: Array = _decor(view)
	t._check(not decor.is_empty(), "Christmas in 3D adds decoration nodes to the static world")
	t._check(decor.all(func(node): return node.get_meta("distance_detail", false) and node.visibility_range_end > 0.0), "Decorations hide with the far details, not at every distance")
	world._set_evening(false)
	view.sync()
	t._check(_emission(decor).all(func(v): return is_zero_approx(v)) and not _emission(decor).is_empty(), "Decoration lights stay dark in daylight")
	world._set_evening(true)
	view.sync()
	t._check(_emission(decor).any(func(v): return v > 0.0), "Decoration lights glow in the evening")
	world._set_evening(false)
	world._set_christmas(false)
	await view.rebuild(world.world_state)
	view.sync()
	t._check(_decor(view).is_empty(), "With Christmas off the 3D world has no decorations")
	world._set_christmas(true)
	world._set_season("summer")
	await view.rebuild(world.world_state)
	view.sync()
	t._check(_decor(view).is_empty(), "Summer 3D has no Christmas decorations even when the mode is on")
	world._set_season("winter")
	await view.rebuild(world.world_state)
	view.sync()
	t._check(not _decor(view).is_empty(), "Winter December 3D shows the decorations again")
	view.queue_free()
	await t.process_frame
	await _details_3d(t, world)

	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--christmas-renders="): output = arg.trim_prefix("--christmas-renders=")
	if output.is_empty(): return
	world._toolbar.close_menus()
	world._set_season("winter")
	world._set_view_anchor(Vector2(440, 400), Vector2(640, 360), 1.0)
	for christmas in [false, true]:
		for evening in [false, true]:
			world._set_christmas(christmas)
			world._set_evening(evening)
			world._toolbar.activate(world.Toolbar.Action.VIEW_MAP)
			await t._settle()
			# The Christmas button floats in over 1.8 s; the render waits until it rests.
			Support.advance_animations(t, 2.0)
			await t.process_frame
			await RenderingServer.frame_post_draw
			t.root.get_texture().get_image().save_png(output.path_join("xmas-2d-%s-%s.png" % [_label(christmas), _label(evening)]))
			world._toolbar.activate(world.Toolbar.Action.VIEW_3D)
			await t._settle()
			var mode = world.view_mode
			mode._focus = mode.View.point(Vector2(440, 400))
			mode._distance = 9.0
			mode._yaw = 0.0
			mode._update_camera(0)
			await t._settle()
			_refresh_lod(t, mode.view)
			Support.advance_animations(t, 2.0)
			await RenderingServer.frame_post_draw
			t.root.get_texture().get_image().save_png(output.path_join("xmas-3d-%s-%s.png" % [_label(christmas), _label(evening)]))
			t._check(mode.view.model_lod_enabled, "The 3D render uses the model LOD")
			if christmas:
				# A close look at the people: the detailed model shows only within about 4 m of them.
				mode._focus = _people_centre(mode.view)
				mode._distance = 2.6
				mode._update_camera(0)
				await t._settle()
				_refresh_lod(t, mode.view)
				t._check(_people_at_detail(mode.view) > 0, "Close 3D people use the detailed LOD0 model")
				Support.advance_animations(t, 2.0)
				await RenderingServer.frame_post_draw
				t.root.get_texture().get_image().save_png(output.path_join("xmas-3d-close-%s-%s.png" % [_label(christmas), _label(evening)]))
				mode._focus = mode.View.point(Vector2(440, 400))
				mode._distance = 9.0
				mode._update_camera(0)
			world._toolbar.activate(world.Toolbar.Action.VIEW_MAP)
			await t._settle()
	# Close looks at the smoking cottage (with its snowman beside it), 2D and 3D, day and evening.
	var cottage = _find_cottage(world)
	if cottage != null:
		var target: Vector2 = cottage.global_position + Vector2(0, -20)
		for evening in [false, true]:
			world._set_evening(evening)
			world._set_christmas(true)
			world._toolbar.activate(world.Toolbar.Action.VIEW_MAP)
			await t._settle()
			world._set_view_anchor(target, Vector2(640, 360), 2.4)
			await t.create_timer(4.0).timeout  # The smoke puffs one after another: let a few seconds pass in real time.
			Support.advance_animations(t, 2.0)
			await t.process_frame
			await RenderingServer.frame_post_draw
			t.root.get_texture().get_image().save_png(output.path_join("xmas-2d-cottage-close-%s.png" % _label(evening)))
			world._toolbar.activate(world.Toolbar.Action.VIEW_3D)
			await t._settle()
			var mode = world.view_mode
			mode._focus = mode.View.point(target)
			mode._distance = 3.2
			mode._yaw = 0.6
			mode._update_camera(0)
			await t._settle()
			_refresh_lod(t, mode.view)
			await t.create_timer(4.0).timeout  # The smoke puffs one after another: let a few seconds pass in real time.
			Support.advance_animations(t, 2.0)
			await RenderingServer.frame_post_draw
			t.root.get_texture().get_image().save_png(output.path_join("xmas-3d-cottage-close-%s.png" % _label(evening)))
			world._toolbar.activate(world.Toolbar.Action.VIEW_MAP)
			await t._settle()
	world._set_christmas(false)
	world._set_evening(false)
	world.set_calendar_month(0)


static func _find_cottage(world):
	for feature in world._features:
		if feature.kind == "cottage": return feature
	return null


## The gameplay refreshes the model LOD every frame, throttled and sliced over frames. A
## render moves the camera once, so it runs one forced pass and finishes its slices here;
## otherwise the people keep the coarse level they had before the camera moved.
static func _refresh_lod(t, view) -> void:
	var height: float = t.root.get_visible_rect().size.y
	view.model_lod.update(height, true)
	var guard := 0
	while view.model_lod._cursor != 0 and guard < 500:
		view.model_lod.update(height)
		guard += 1
	view.sync()


## Where the people stand, a little above the ground.
static func _people_centre(view) -> Vector3:
	var sum := Vector3.ZERO
	var count := 0
	for model in view.payloads.values():
		if model.has_meta("character_kind"):
			sum += model.global_position
			count += 1
	return sum / maxi(count, 1) + Vector3(0, 0.3, 0)


## People drawn with their detailed (level 0) model.
static func _people_at_detail(view) -> int:
	var count := 0
	for model in view.payloads.values():
		if model.has_meta("character_kind") and int(model.get_meta("lod_level", 2)) == 0: count += 1
	return count


static func _label(on: bool) -> String:
	return "on" if on else "off"


## Every decoration node the Christmas mode placed in the static world.
static func _decor(view) -> Array:
	var nodes: Array = []
	for child in view.static_root.get_children():
		if child.has_meta("christmas"): nodes.append(child)
	return nodes


## The emission strength of every lit material the decorations carry.
static func _emission(nodes: Array) -> Array:
	var values: Array = []
	for node in nodes:
		for surface in node.mesh.get_surface_count():
			var material = node.mesh.surface_get_material(surface)
			if material is StandardMaterial3D and material.emission_enabled:
				values.append(material.emission_energy_multiplier)
	return values


## Snowmen, the cap and the chimney smoke in 3D: the snowmen and the smoke follow the mode in
## winter December; the cap is part of the person's own merged mesh at LOD 0 and 1 (no new
## nodes, no new surfaces); the smoke is one shared MultiMesh that leaves when no house smokes.
static func _details_3d(t, world) -> void:
	var checks := preload("res://tests/christmas_checks.gd")
	world.set_calendar_month(12)
	world._set_season("winter")
	world._set_christmas(true)
	var cottage = checks._place_feature(world, Main.Toolbar.Action.COTTAGE, Vector2(700, 640))
	var playground = checks._place_feature(world, Main.Toolbar.Action.PLAYGROUND, Vector2(1150, 900))
	t._check(cottage != null and playground != null, "The 3D checks place a cottage and a playground")
	if cottage == null or playground == null: return

	var view := WorldView.new()
	view.model_lod_enabled = true
	world.add_child(view)
	await view.rebuild(world.world_state)
	view.sync()
	var snowmen := _snowmen(view)
	t._check(snowmen.size() == 2, "Winter December 3D puts one snowman beside the cottage and one beside the playground")
	t._check(snowmen.all(func(node): return node.get_meta("distance_detail", false) and node.visibility_range_end > 0.0), "The 3D snowmen hide with the far details")

	# A tap ray through the snowman's body finds it; a ray beside it finds nothing.
	var node: Node3D = snowmen[0]
	var body: Vector3 = node.global_position + Vector3(0, 0.45, 0)
	t._check(view.snowman_at(body + Vector3(0, 0, 4), Vector3(0, 0, -1)) == node, "A tap ray through the 3D snowman finds it")
	t._check(view.snowman_at(body + Vector3(0.6, 0, 4), Vector3(0, 0, -1)) == null, "A tap ray beside the 3D snowman finds nothing")
	view.wobble_snowman(node)
	Support.advance_animations(t, 0.3)
	t._check(absf(node.rotation.z) > 0.001, "The 3D snowman leans while it sways")
	Support.settle_animations(t)
	t._check(is_zero_approx(node.rotation.z), "The 3D snowman settles upright")

	# The cap: LOD 0 and LOD 1 merge into one mesh with the same node count, and only at Christmas.
	for lod in [0, 1]:
		var on := _person_parts(view, lod, true)
		var off := _person_parts(view, lod, false)
		t._check(on.nodes == 1 and off.nodes == 1 and on.surfaces == 1 and off.surfaces == 1, "A person at LOD %d stays one merged mesh with the cap (no new node)" % lod)
		# The painted eyes have white highlights too, so the cap shows as more white, not as the first white.
		t._check(on.red and on.white > off.white and not off.red, "The person at LOD %d wears a red cap with a white pom-pom only at Christmas" % lod)

	# The smoke: one shared MultiMesh; it puffs from the occupied cottage and leaves when the house empties.
	var item = preload("res://scripts/cargo.gd").new()
	item.character_kind = "person"
	world._cargo_layer.add_child(item)
	world._cargo.append(item)
	cottage.enter(item)
	for i in 60: view.update_live(0.05, false)
	var smoke = view.chimney_smoke
	var active_node = smoke.cloud_node if preload("res://scripts/smoke_variants.gd").is_variant() else smoke.node
	t._check(smoke.alive() > 0 and active_node != null and active_node.visible, "An occupied cottage puffs chimney smoke in 3D")
	var expected_count: int = preload("res://scripts/smoke_variants.gd").POOL if preload("res://scripts/smoke_variants.gd").is_variant() else smoke.SLOTS
	t._check(active_node.multimesh.instance_count == expected_count, "The 3D smoke is one shared MultiMesh")
	var frozen: int = smoke.alive()
	view.update_live(5.0, true)
	t._check(smoke.alive() == frozen, "The smoke stands still while the simulation is paused")
	cottage.release_resident(false)
	view.update_live(0.05, false)
	t._check(smoke.alive() == 0 and not active_node.visible, "An emptied cottage stops its smoke at once")
	cottage.enter(item)
	for i in 4: view.update_live(0.05, false)

	# Off again: no snowman, no smoke, and the 3D world is the same as before the mode.
	world._set_christmas(false)
	await view.rebuild(world.world_state)
	view.sync()
	view.update_live(0.05, false)
	t._check(_snowmen(view).is_empty() and not active_node.visible and smoke.alive() == 0, "With the Christmas mode off the 3D world has no snowmen and no smoke")
	view.queue_free()
	await t.process_frame


static func _snowmen(view) -> Array:
	var nodes: Array = []
	for child in view.static_root.get_children():
		if child.has_meta("snowman"): nodes.append(child)
	return nodes


## Builds one person at a LOD and reports its node count, surface count and whether its
## vertex colours carry the red cap and the white pom-pom. The model is removed again.
static func _person_parts(view, lod: int, christmas: bool) -> Dictionary:
	var model: Node3D = CharacterModels.new().build(view, "person", Color("648fc0"), lod, christmas)
	view.pack_meshes(model)
	var part: MeshInstance3D = model.get_child(0)
	var colours: PackedColorArray = part.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var result := {"nodes": model.get_child_count(), "surfaces": part.mesh.get_surface_count(), "red": false, "white": 0}
	for colour in colours:
		if colour.is_equal_approx(Color("c8322b")): result.red = true
		if colour.is_equal_approx(Color.WHITE): result.white += 1
	view.payload_root.remove_child(model)
	model.queue_free()
	return result
