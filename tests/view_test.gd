extends "res://tests/view_suite_base.gd"
## Ruční vizuální a diagnostické režimy (mimo profily). Běžné sady jsou view_*, astronomy a perf_timing.

const ViewMode := preload("res://scripts/view3d/view_mode.gd")
const SkyExplorer := preload("res://scripts/view3d/sky_explorer.gd")
const SkyMath := preload("res://scripts/astronomy/sky_math.gd")
const AstronomicalSky := preload("res://scripts/view3d/astronomical_sky.gd")
const PlanetDisc := preload("res://scripts/astronomy/planet_disc.gd")
const JupiterMoons := preload("res://scripts/astronomy/jupiter_moons.gd")
const WorldView := preload("res://scripts/view3d/world_view.gd")
const State := preload("res://scripts/world_state.gd")
const Scenery := preload("res://scripts/view3d/scenery.gd")
const RailsideBlockers := preload("res://scripts/railside_blockers.gd")
const Infrastructure := preload("res://scripts/view3d/infrastructure.gd")
const RenderOptions := preload("res://scripts/view3d/render_options.gd")
const AnimalModel := preload("res://scripts/view3d/animal_model.gd")
const Train := preload("res://scripts/train.gd")
const Probe := preload("res://scripts/cpu_probe.gd")


func _run() -> void:
	_timing_enabled = ("--timing" in OS.get_cmdline_user_args()) or OS.get_environment("VLACKY_VIEW_TIMING") == "1"
	var figure_output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--figure-renders="): figure_output = arg.trim_prefix("--figure-renders=")
	if not figure_output.is_empty():
		await _figure_render_only(figure_output)
		await _finish()
		return
	if "--cull-only" in OS.get_cmdline_user_args():
		var cull_checks = load("res://tests/cull_render_checks.gd")
		var cull_output := ""
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--cull-renders="): cull_output = arg.trim_prefix("--cull-renders=")
		await cull_checks.run(self, cull_output)
		await cull_checks.cleanup(self)
		await _finish()
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--b1-visual="):
			if DisplayServer.get_name() == "headless":
				push_error("The VI-B1 visual board needs a real window (run without --headless).")
				quit(1)
				return
			await preload("res://tests/b1_visual_checks.gd").run(self, arg.trim_prefix("--b1-visual="))
			await _finish()
			return
	if "--garden-only" in OS.get_cmdline_user_args():
		await preload("res://tests/garden_view_checks.gd").run(self)
		await _finish()
		return
	if "--playground-only" in OS.get_cmdline_user_args():
		await preload("res://tests/playground_view_checks.gd").run(self)
		await _finish()
		return
	if "--boats-only" in OS.get_cmdline_user_args():
		await preload("res://tests/boat_view_checks.gd").run(self)
		await _finish()
		return
	if "--forest-only" in OS.get_cmdline_user_args():
		await preload("res://tests/forest_view_checks.gd").run(self)
		await _finish()
		return
	if "--christmas-only" in OS.get_cmdline_user_args():
		await preload("res://tests/christmas_view_checks.gd").run(self)
		await _finish()
		return
	if "--snowman-only" in OS.get_cmdline_user_args():
		await preload("res://tests/snowman_checks.gd").view(self, _check)
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--snowman-renders="): await preload("res://tests/snowman_checks.gd").renders(self, arg.trim_prefix("--snowman-renders="))
		await _finish()
		return
	if "--walkway-crossings-only" in OS.get_cmdline_user_args():
		var output := ""
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--forest-renders="): output = arg.trim_prefix("--forest-renders=")
		await preload("res://tests/walkway_crossing_view_checks.gd").run(self, output)
		await _finish()
		return
	if "--water-only" in OS.get_cmdline_user_args():
		await preload("res://tests/water_view_checks.gd").run(self)
		await _finish()
		return
	if "--terminal-only" in OS.get_cmdline_user_args():
		await preload("res://tests/bus_terminal_view_checks.gd").run(self)
		await _finish()
		return
	if "--bridges-only" in OS.get_cmdline_user_args():
		var output := ""
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--bridge-renders="): output = arg.trim_prefix("--bridge-renders=")
		await preload("res://tests/bridge_height_view_checks.gd").run(self, output)
		await _finish()
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--sky-ui-3d-screenshot="):
			if DisplayServer.get_name() == "headless":
				push_error("The 3D sky UI captures need a real window (run without --headless).")
				quit(1)
				return
			await _env_3d_screenshots(arg.trim_prefix("--sky-ui-3d-screenshot="))
			await _finish()
			return
	print("view_test.gd is now only a manual/visual entry point; use the view_*, astronomy or perf_timing suites.")
	quit(0)


func _env_3d_screenshots(base: String) -> void:
	_world = await TestSupport.fresh_world(self, _world)
	var Action = Main.Toolbar.Action
	_world._roads.replace([PackedVector2Array([Vector2(70, 620), Vector2(1210, 620)])])
	_world._select_tool(Action.TRACK)
	var loop := PackedVector2Array()
	for i in 33: loop.append(Vector2(640, 360) + Vector2.from_angle(TAU * i / 32) * Vector2(360, 190))
	_stroke(loop)
	_world._select_tool(Action.TRAIN)
	_tap(Vector2(1000, 360))
	var size := Vector2i(2400, 1080)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--sky-shot-size="):
			var parts := arg.trim_prefix("--sky-shot-size=").split("x")
			size = Vector2i(parts[0].to_int(), parts[1].to_int())
	root.size = size
	await process_frame
	await process_frame
	_world._toolbar.activate(Action.VIEW_3D)
	await _settle()
	var view: ViewMode = _world.view_mode
	view.set_mode(ViewMode.LANDSCAPE)
	await _settle()
	_world._set_day_phase("night")
	for i in 3: await process_frame
	_tap(view._env_button.get_global_rect().get_center())
	for i in 3: await process_frame
	_check(view._env_open and Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(view._env_panel.get_global_rect()), "3D Environment popover fits %s" % str(size))
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(base.replace(".png", "-landscape-night.png"))
	_tap(view._env_phase_buttons[Action.DAY].get_global_rect().get_center())
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(base.replace(".png", "-landscape-day.png"))
	view._cab_button.pressed.emit()
	await _settle()
	_check(view.mode == ViewMode.CAB and view._env_button.visible, "3D screenshot cab entered")
	_tap(view._env_button.get_global_rect().get_center())
	for i in 3: await process_frame
	_tap(view._env_phase_buttons[Action.NIGHT].get_global_rect().get_center())
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(base.replace(".png", "-cab-night.png"))
	_tap(view._env_phase_buttons[Action.DAY].get_global_rect().get_center())
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(base.replace(".png", "-cab-day.png"))

func _figure_render_only(output: String) -> void:
	_world = await TestSupport.fresh_world(self, _world)
	var Action = Main.Toolbar.Action
	_world._roads.replace([PackedVector2Array([Vector2(70, 620), Vector2(1210, 620)])])
	_world._select_tool(Action.CAR)
	_world._place_car(Vector2(430, 633))
	_world._select_tool(Action.BUS)
	_world._place_car(Vector2(900, 607))
	_world._select_tool(Action.TRACK)
	var loop := PackedVector2Array()
	for i in 33: loop.append(Vector2(640, 360) + Vector2.from_angle(TAU * i / 32) * Vector2(360, 190))
	_stroke(loop)
	_world._select_tool(Action.TRAIN)
	_tap(Vector2(1000, 360))
	var walker := Main.Cargo.new()
	walker.character_kind = "person"
	walker.person_color = Color("648fc0")
	_world._cargo_layer.add_child(walker)
	_world._cargo.append(walker)
	walker.position = Vector2(700, 680)
	walker.set_wish("house")
	var cat := Main.Cargo.new()
	cat.character_kind = "cat"
	_world._cargo_layer.add_child(cat)
	_world._cargo.append(cat)
	cat.position = Vector2(620, 680)
	var bus = _world._cars.filter(func(car): return car.kind == "bus")[0]
	bus.stopped = true
	var rider := Main.Cargo.new()
	rider.character_kind = "person"
	rider.person_color = Color("c06464")
	_world._cargo_layer.add_child(rider)
	rider.place(bus.seats[0], Vector2.ZERO, false)
	bus.seats[0].load_item = rider
	_world._cargo.append(rider)
	_world._toolbar.activate(Action.VIEW_3D)
	await _settle()
	var view: ViewMode = _world.view_mode
	view.view.model_lod_enabled = true
	view.view.sync()
	_check(view.view.model_lod_enabled, "The figure camera render uses the real LOD models")
	DirAccess.make_dir_recursive_absolute(output)
	_world.set_chase_camera(true)
	view.set_mode(ViewMode.CAB, walker.get_instance_id())
	view._snap = true
	view._update_camera(0)
	for i in 6: await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(output.path_join("figure-camera-third.png")) == OK, "Saved the third-person figure render")
	_world.set_chase_camera(false)
	view.set_mode(ViewMode.CAB, walker.get_instance_id())
	view._snap = true
	view._update_camera(0)
	for i in 6: await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(output.path_join("figure-camera-first.png")) == OK, "Saved the first-person figure render")
	view.set_mode(ViewMode.LANDSCAPE)
	view._refresh_cab_picker()
	view._cab_picker.open()
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(output.path_join("figure-camera-picker.png")) == OK, "Saved the vehicle and figure picker render")
	_world.set_chase_camera(true)
	print("Figure camera renders: ", output)
