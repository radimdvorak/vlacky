extends SceneTree
## PC-only capture and frame-time probe for Character Art VI-C.
const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const View := preload("res://scripts/view3d/world_view.gd")
const Fixtures := preload("res://experiments/view3d/fixtures.gd")
const KINDS := ["rabbit", "cat", "dog", "turtle", "deer"]
const FPS := 24
const SIZE := Vector2i(864, 540)
const WALK_SPEED := 70.0
const CLOSE_FOCUS := Vector2(700, 570)
const VILLAGE_FOCUS := Vector2(855, 465)

var _out := ""
var _world
var _view
var _viewport: SubViewport
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _argument(name: String, fallback := "") -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(name + "="):
			return arg.trim_prefix(name + "=")
	return fallback


func _run() -> void:
	var action := _argument("--action", "capture")
	var mode := _argument("--mode", "shader")
	var shot := _argument("--shot", "all")
	_out = _argument("--out")
	if DisplayServer.get_name() == "headless" or _out.is_empty():
		push_error("A real renderer and --out=<directory> are required.")
		quit(1)
		return
	if mode not in ["off", "shader", "rigid"]:
		push_error("Invalid --mode.")
		quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(_out) != OK:
		push_error("Could not create " + _out)
		quit(1)
		return
	AudioServer.set_bus_mute(0, true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	if action == "measure":
		await _setup(true)
		await _measure()
	elif shot == "village":
		await _setup(true)
		await _capture("village", KINDS, mode, true)
	else:
		await _setup(false)
		if shot == "group":
			await _capture("group", KINDS, mode, true)
		elif shot == "all" or shot == "pilot":
			var kinds: Array = ["rabbit", "dog"] if shot == "pilot" else KINDS
			for kind in kinds:
				await _capture(kind, [kind], mode)
		elif shot in KINDS:
			await _capture(shot, [shot], mode)
		else:
			push_error("Invalid --shot.")
			_failed = true
	_viewport.queue_free()
	_world.queue_free()
	await process_frame
	quit(1 if _failed else 0)


func _setup(village: bool) -> void:
	_world = await Support.fresh_world(self, null)
	_world.automatic_updates_enabled = false
	_world.set_simulation_paused(true)
	_world._soundscape.set_enabled(false)
	_world._set_appearance("light")
	_world._set_evening(false)
	_world._set_weather("clear")
	_world._set_season("summer")
	if village:
		Fixtures.populate(_world, "regular")
	_world.hide()
	_viewport = SubViewport.new()
	_viewport.size = SIZE
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.own_world_3d = true
	root.add_child(_viewport)
	var display := TextureRect.new()
	display.texture = _viewport.get_texture()
	display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	display.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	root.add_child(display)
	display.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view = View.new()
	_view.model_lod_enabled = true
	_viewport.add_child(_view)
	await process_frame
	await _view.rebuild(_world.world_state)
	_view.sync()
	await RenderingServer.frame_post_draw


func _spawn(kind: String, at: Vector2) -> Main.Cargo:
	var item := Main.Cargo.new()
	item.character_kind = kind
	_world._cargo_layer.add_child(item)
	_world._cargo.append(item)
	item.place(_world._cargo_layer, at, false)
	return item


func _set_mode(mode: String) -> void:
	_view.options.animal_walk_request = mode


func _camera(at: Vector2, height: float, offset: Vector3, fov: float) -> void:
	var focus := View.point(at, height)
	_view.camera.global_position = focus + offset
	_view.camera.look_at(focus, Vector3.UP)
	_view.camera.fov = fov


func _walk(items: Array[Main.Cargo], direction: Vector2, seconds: float) -> void:
	for item in items:
		item.walk_to(item.position + direction * WALK_SPEED * seconds, seconds)


func _capture(name: String, kinds: Array, mode: String, group := false) -> void:
	var items: Array[Main.Cargo] = []
	var village := name == "village"
	var anchor := VILLAGE_FOCUS if village else CLOSE_FOCUS
	var start := anchor - Vector2(90.0 if village else 224.0, 0)
	for i in kinds.size():
		var offset := Vector2(i * 39.0 - 78.0, (i % 2) * 29.0 - 14.5) if group else Vector2.ZERO
		items.append(_spawn(kinds[i], start + offset))
	var dir := _out.path_join(mode + "-" + name)
	DirAccess.make_dir_recursive_absolute(dir)
	_set_mode(mode)
	var lod_frames := {}
	var active_frames := {}
	for kind in kinds:
		lod_frames[kind] = [0, 0, 0]
		active_frames[kind] = 0
	var movement_px := 0.0
	var last := items[0].position
	var seconds := int(_argument("--seconds", "18"))
	for frame in seconds * FPS:
		await process_frame
		if frame == FPS:
			_walk(items, Vector2.RIGHT, 2.4 if village else 5.0)
		if frame == 8 * FPS:
			_walk(items, Vector2.LEFT, 2.4 if village else 5.0)
		if frame == 15 * FPS:
			_walk(items, Vector2.RIGHT, 2.0)
		var focus_at := items[0].position + (Vector2(78, 0) if group else Vector2.ZERO)
		if village:
			_camera(focus_at, 0.10, Vector3(0, 5.2, 3.9), 40.0)
		elif group:
			_camera(focus_at, 0.15, Vector3(0.35, 1.65, 3.25), 47.0)
		else:
			var angle := smoothstep(5.5 * FPS, 7.7 * FPS, float(frame))
			var side := lerpf(0.65, -0.65, angle)
			_camera(focus_at, 0.20, Vector3(side, 0.42, 1.26), 43.0)
		# Preview frames have a fixed simulation step. Use the same step for
		# the shared walk ramp, which normally tracks wall-clock frame time.
		_view.set("_walk_last_msec", Time.get_ticks_msec() - int(round(1000.0 / FPS)))
		_view.sync()
		_view.model_lod.update(720.0, frame == 0)
		var helper = _view.get("_person_walk")
		for item in items:
			var id := item.get_instance_id()
			var kind := item.character_kind
			var model: Node3D = _view.payloads.get(id)
			if model != null:
				lod_frames[kind][int(model.get_meta("lod_level", 0))] += 1
			if helper != null and model != null and helper.rendered_strength(id, model) > 0.0:
				active_frames[kind] += 1
		movement_px += last.distance_to(items[0].position)
		last = items[0].position
		await RenderingServer.frame_post_draw
		var result := _viewport.get_texture().get_image().save_jpg(dir.path_join("frame_%04d.jpg" % frame), 0.94)
		if result != OK:
			push_error("Could not save frame for " + name)
			_failed = true
			break
	print("CAPTURE %s %s frames=%s active=%s distance_px=%.1f" % [name, mode, lod_frames, active_frames, movement_px])
	if (mode != "off" and 0 in active_frames.values()) or (seconds >= 3 and movement_px < 70.0):
		push_error("Missing expected motion for " + name)
		_failed = true
	for item in items:
		_world._cargo.erase(item)
		item.queue_free()
	_view.sync()
	await process_frame


func _measure() -> void:
	print("ADAPTER ", RenderingServer.get_video_adapter_name(), " driver=", RenderingServer.get_current_rendering_driver_name(), " size=", SIZE)
	var counts := [5, 20, 64]
	var modes := ["off", "shader", "rigid", "rigid", "shader", "off"]
	var frames := int(_argument("--samples", "150"))
	_camera(VILLAGE_FOCUS, 0.12, Vector3(0.0, 5.2, 4.1), 48.0)
	for count in counts:
		for mode in modes:
			await _measure_segment(count, mode, frames)


func _measure_segment(count: int, mode: String, frames: int) -> void:
	var items: Array[Main.Cargo] = []
	for i in count:
		var col := i % 8
		var row := i / 8
		var at := VILLAGE_FOCUS + Vector2(col * 23.0 - 117.0, row * 22.0 - 77.0)
		items.append(_spawn(KINDS[i % KINDS.size()], at))
	var from := items[0].position
	_set_mode(mode)
	_walk(items, Vector2.RIGHT, 4.0)
	# Keep the sampled poses identical in every technique. The route
	# tween still supplies the DTO's position and travelled distance.
	for item in items:
		item._settle.pause()
	_view.sync()
	_view.model_lod.update(720.0, true)
	var times: Array = []
	var sync_times: Array = []
	var draws: Array = []
	var prims: Array = []
	var total_draws: Array = []
	var slots: Array = []
	var last := Time.get_ticks_usec()
	for frame in frames + 35:
		await process_frame
		var now := Time.get_ticks_usec()
		for item in items:
			item._settle.custom_step(1.0 / 120.0)
			# The DTO sees a route as moving only while its tween runs.
			item._settle.play()
		var sync_start := Time.get_ticks_usec()
		_view.sync()
		_view.model_lod.update(720.0)
		var sync_end := Time.get_ticks_usec()
		for item in items:
			item._settle.pause()
		await RenderingServer.frame_post_draw
		if frame >= 35:
			times.append((now - last) / 1000.0)
			sync_times.append((sync_end - sync_start) / 1000.0)
			draws.append(_viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
			prims.append(_viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
			total_draws.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
			var helper = _view.get("_person_walk")
			slots.append(helper.slot_count() if helper != null else 0)
		last = now
	for values in [times, sync_times, draws, prims, total_draws, slots]:
		values.sort()
	var distance := from.distance_to(items[0].position)
	var lods := [0, 0, 0]
	for item in items:
		var model: Node3D = _view.payloads.get(item.get_instance_id())
		if model != null:
			lods[int(model.get_meta("lod_level", 0))] += 1
	print("BENCH ", JSON.stringify({
		"count": count, "mode": mode, "samples": frames, "pixels": distance,
		"frame_p50": _quantile(times, 0.50), "frame_p95": _quantile(times, 0.95),
		"sync_lod_p95": _quantile(sync_times, 0.95), "visible_draws_p50": _quantile(draws, 0.50),
		"visible_primitives_p50": _quantile(prims, 0.50), "total_draws_p50": _quantile(total_draws, 0.50),
		"slots_p50": _quantile(slots, 0.50), "slots_max": slots.back(),
		"lods_end": lods,
	}))
	if distance < 8.0 or (mode != "off" and _quantile(slots, 0.50) <= 0):
		push_error("Benchmark did not exercise expected motion for " + mode)
		_failed = true
	for item in items:
		_world._cargo.erase(item)
		item.queue_free()
	_view.sync()
	await process_frame


func _quantile(sorted: Array, q: float) -> float:
	return float(sorted[clampi(ceili(q * sorted.size()) - 1, 0, sorted.size() - 1)])
