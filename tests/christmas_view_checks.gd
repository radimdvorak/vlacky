extends RefCounted
## Christmas state in 2D and 3D: the station, the crate and the 3D decorations follow
## the mode only in winter in December, the decorations are distance-detail nodes
## under the model LOD, their lights follow the evening, and nothing changes when the
## mode is off. Renders go to the directory given by --christmas-renders=<dir>.

const Support := preload("res://tests/test_support.gd")
const Main := preload("res://scripts/main.gd")
const WorldView := preload("res://scripts/view3d/world_view.gd")
const ChristmasModels := preload("res://scripts/view3d/christmas_models.gd")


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
	world._set_christmas(false)
	world._set_evening(false)
	world.set_calendar_month(0)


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
