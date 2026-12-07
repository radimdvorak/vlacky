extends SceneTree
## PC cost of the railside styles on a saved world: the decorations by kind, the 3D build, the
## 3D primitives and draw calls in a near view, the time the 2D list takes (reading the world
## geometry and generating), and the 2D cost of editing a track. Needs a window.
##   godot --path . --script res://tools/railside_cost.gd -- --world=<world.json>
const Experiment := preload("res://experiments/view3d/experiment.gd")
const Railside := preload("res://scripts/railside.gd")
const RailsideBuilder := preload("res://scripts/railside_builder.gd")
const Main := preload("res://scripts/main.gd")


func _initialize() -> void:
	_run.call_deferred()


func _by_kind(items: Array) -> Dictionary:
	var counts := {"pebble": 0, "tuft": 0, "flower": 0, "leaf": 0}
	for item in items:
		match item[Railside.KIND]:
			Railside.PEBBLE: counts.pebble += 1
			Railside.TUFT: counts.tuft += 1
			_: counts.leaf += 1 if item[Railside.EXTRA] == 3.0 else 0; counts.flower += 0 if item[Railside.EXTRA] == 3.0 else 1
	return counts


func _mean_usec(action: Callable, runs := 7) -> float:
	var total := 0
	for i in runs:
		var started := Time.get_ticks_usec()
		action.call()
		total += Time.get_ticks_usec() - started
	return total / 1000.0 / runs


func _run() -> void:
	var experiment := Experiment.new()
	root.add_child(experiment)
	for i in 240:
		await process_frame
		if experiment.ready_for_play: break
	var world = experiment.world
	var view = experiment.view
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	world._traffic.set_process(false)
	for train in world._trains: train.set_process(false)
	world.set_simulation_paused(true)
	view.painted_shadows = true
	view.model_lod_enabled = true
	var state = world.world_state
	var geometry = state.read_geometry()
	var longest = null
	for track in geometry.tracks:
		if longest == null or track.length() > longest.length(): longest = track
	var focus: Vector2 = longest.sample(longest.length() * 0.3).origin
	var total_length := 0.0
	for track in geometry.tracks: total_length += track.length()
	print("RAILSIDE_WORLD tracks=%d track_length=%.0f" % [geometry.tracks.size(), total_length])
	for style in [0, 2, 3]:
		Railside.style = style
		# The first build of a style warms the region cache; the second one is the comparable time.
		view.rebuild(state)
		while view.build_running: await process_frame
		var build_started := Time.get_ticks_usec()
		view.rebuild(state)
		while view.build_running: await process_frame
		var build_ms := (Time.get_ticks_usec() - build_started) / 1000.0
		experiment.set_mode(1)
		experiment.controller._focus = Experiment.View.point(focus)
		experiment.controller._distance = 5.5
		experiment.controller._yaw = 0.9
		experiment.controller._update_camera(0)
		view.model_lod.update(root.get_visible_rect().size.y, true)
		await create_timer(0.5).timeout
		for i in 3: await process_frame
		# Wall-clock frame time with vsync off, so both sides of an A/B see the same loop.
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		var frame_started := Time.get_ticks_usec()
		var measured_frames := 0
		for i in 60:
			await process_frame
			measured_frames += 1
		var frame_ms := (Time.get_ticks_usec() - frame_started) / 1000.0 / measured_frames
		var items: Array = RailsideBuilder.build_for(geometry, "summer")
		var read_ms := _mean_usec(func(): state.read_geometry())
		var setup_ms := _mean_usec(func(): RailsideBuilder.for_geometry(geometry, "summer"))
		var total_ms := _mean_usec(func(): RailsideBuilder.build_for(geometry, "summer"))
		print("RAILSIDE_COST style=%d items=%s drawn_3d=%d build_world_ms=%.0f frame_ms=%.2f read_geometry_ms=%.1f setup_ms=%.1f generate_total_ms=%.1f draw_calls=%.0f primitives=%.0f" % [style, _by_kind(items), view.scenery.railside_count, build_ms, frame_ms, read_ms, setup_ms, total_ms, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
		# Editing a track: the 2D list is made again in slices after the next draw. The frame that
		# starts it pays for reading the geometry and indexing the obstacles, then every frame
		# only a short slice.
		experiment.set_mode(0)
		world._landscape._railside_dirty = true
		var edit_started := Time.get_ticks_usec()
		world._landscape.queue_redraw()
		await process_frame
		var first_ms := (Time.get_ticks_usec() - edit_started) / 1000.0
		var frames := 1
		while world._landscape._railside_builder != null and frames < 400:
			await process_frame
			frames += 1
		var done_ms := (Time.get_ticks_usec() - edit_started) / 1000.0
		print("RAILSIDE_EDIT style=%d first_frame_ms=%.1f frames_to_finish=%d elapsed_ms=%.0f" % [style, first_ms, frames, done_ms])
	quit()
