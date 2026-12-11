extends SceneTree
## Character Art VI-A pilot captures: the vertex-shader walk cycle in the real
## game light (`model_lod_enabled = true`, walk switch on), as frame sequences
## the caller encodes to MP4/GIF with ffmpeg. Raw PNGs stay in `--out`.
##
##   godot --path . --rendering-driver opengl3 --script res://tools/character_walk_capture.gd -- \
##     --out=%TEMP%\vlacky-cha6-media\frames
##   godot --path . --headless --script res://tools/character_walk_capture.gd -- \
##     --out=%TEMP%\vlacky-cha6-media --measure
##
## Clips: front / side / three-quarter / overhead tracking walks of look 0,
## stand-walk-stand, a winter-coated look 0, a dress look, a walking group,
## an LOD ladder of stills and a same-pose animated-vs-static comparison
## (which also pixel-diffs the walk material at strength 0 against the plain
## vertex material). `--measure` prints cache/timing numbers instead.
const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const View := preload("res://scripts/view3d/world_view.gd")
const ViewportSize := Vector2i(640, 400)
const WALK_SPEED := 70.0

var _out := ""
var _world
var _view
var _viewport: SubViewport
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): _out = arg.trim_prefix("--out=")
	if _out.is_empty():
		push_error("Missing --out=<directory>")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	if "--measure" in OS.get_cmdline_user_args():
		await _measure()
		quit(1 if _failed else 0)
		return
	if DisplayServer.get_name() == "headless":
		push_error("Walk captures require a real renderer.")
		quit(1)
		return
	AudioServer.set_bus_mute(0, true)
	_world = await Support.fresh_world(self, null)
	_world.automatic_updates_enabled = false
	_world.set_simulation_paused(true)
	_world._soundscape.set_enabled(false)
	_world._set_appearance("light")
	_world._set_evening(false)
	_world._set_weather("clear")
	_world._set_season("summer")
	await _make_view(true)
	if "--contact" in OS.get_cmdline_user_args():
		await _capture_contact()
		print("CAPTURE contact done failed=", _failed)
		_view.queue_free()
		_world.queue_free()
		_viewport.queue_free()
		await process_frame
		quit(1 if _failed else 0)
		return
	if "--group-only" in OS.get_cmdline_user_args():
		await _clip_group()
		print("CAPTURE group-only done failed=", _failed)
		_view.queue_free()
		_world.queue_free()
		_viewport.queue_free()
		await process_frame
		quit(1 if _failed else 0)
		return
	if "--ab-only" in OS.get_cmdline_user_args():
		await _capture_ab()
		print("CAPTURE ab-only done failed=", _failed)
		_view.queue_free()
		_world.queue_free()
		_viewport.queue_free()
		await process_frame
		quit(1 if _failed else 0)
		return
	await _clip_walk("walk-front", 0, Color("cf825b"), "front", 300.0)
	await _clip_walk("walk-side", 0, Color("cf825b"), "side", 300.0)
	await _clip_walk("walk-threequarter", 0, Color("cf825b"), "threequarter", 300.0)
	await _clip_walk("walk-overhead", 0, Color("cf825b"), "overhead", 300.0)
	await _clip_start_stop()
	await _clip_walk("walk-dress", 2, Color("648fc0"), "side", 300.0, Vector2(600, 700))
	await _clip_group()
	await _capture_lod_ladder()
	await _capture_ab()
	_world._set_season("winter")
	await _view.rebuild(_world.world_state)
	_view.sync()
	await _settle()
	await _clip_walk("walk-winter", 0, Color("cf825b"), "side", 300.0, Vector2(600, 700))
	print("CAPTURE done failed=", _failed)
	_view.queue_free()
	_world.queue_free()
	_viewport.queue_free()
	await process_frame
	quit(1 if _failed else 0)


func _make_view(walk_on: bool) -> void:
	_viewport = SubViewport.new()
	_viewport.size = ViewportSize
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.own_world_3d = true
	root.add_child(_viewport)
	_view = View.new()
	_view.options.person_walk_animation = walk_on
	_view.model_lod_enabled = true
	_viewport.add_child(_view)
	await process_frame
	await _view.rebuild(_world.world_state)
	_view.sync()
	await _settle()


func _settle(frames := 4) -> void:
	for i in frames:
		await process_frame
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw


## One person on the cargo layer, optionally walking east at the game speed.
func _person(look: int, color: Color, at: Vector2, walk_to := Vector2.INF) -> Main.Cargo:
	var item := Main.Cargo.new()
	item.character_kind = "person"
	item.person_color = color
	item.look = look
	_world._cargo_layer.add_child(item)
	_world._cargo.append(item)
	item.place(_world._cargo_layer, at, false)
	if walk_to.is_finite():
		item.walk_to(walk_to, at.distance_to(walk_to) / WALK_SPEED)
	return item


func _drop(items: Array) -> void:
	for item in items:
		if is_instance_valid(item):
			_world._cargo.erase(item)
			item.queue_free()
	_view.sync()
	await _settle(2)


## Tracking camera offset per shot kind, in the walker's own frame (x =
## facing, z = side), plus the aim height above the feet.
func _shot_offset(kind: String) -> Array:
	match kind:
		"front":
			return [Vector3(1.7, 0.38, 0.0), 0.26]
		"threequarter":
			return [Vector3(1.25, 0.75, 1.25), 0.24]
		"overhead":
			return [Vector3.ZERO, 0.0]
		_:
			return [Vector3(0.15, 0.38, 1.9), 0.26]


## Captures every second process frame while the figure walks; returns the
## frame count. The camera tracks the figure (overhead keeps a fixed game-like
## offset in world space), so the ground flows past the walking cycle.
func _capture_frames(name: String, items: Array, focus: Main.Cargo, kind: String, delay := 0.0, seconds := 0.0) -> int:
	var dir := _out.path_join(name)
	DirAccess.make_dir_recursive_absolute(dir)
	var model: Node3D = _view.payloads[focus.get_instance_id()]
	var offset: Array = _shot_offset(kind)
	var total := seconds
	if total <= 0.0:
		total = 0.2
	var elapsed := 0.0
	var frame := 0
	var saved := 0
	var lod0 := 0
	var lod1 := 0
	var lod2 := 0
	var last_now := Time.get_ticks_msec()
	while elapsed < total:
		await process_frame
		var now := Time.get_ticks_msec()
		elapsed += (now - last_now) / 1000.0
		last_now = now
		if elapsed < delay:
			_view.sync()
			continue
		_view.sync()
		_view.model_lod.update(720.0)
		if not is_instance_valid(model) or not _view.payloads.has(focus.get_instance_id()):
			push_error("Capture %s lost its model" % name)
			_failed = true
			break
		model = _view.payloads[focus.get_instance_id()]
		var feet := model.global_position
		var basis := model.global_basis
		if kind == "overhead":
			_view.camera.global_position = feet + Vector3(0.0, 5.2, 3.4)
			_view.camera.look_at(feet + Vector3(0.0, 0.1, 0.0), Vector3.UP)
		else:
			var off: Vector3 = offset[0]
			_view.camera.global_position = feet + basis * off
			_view.camera.look_at(feet + Vector3(0.0, float(offset[1]), 0.0), Vector3.UP)
		_view.camera.fov = 45.0
		await RenderingServer.frame_post_draw
		frame += 1
		if frame % 2 != 0:
			continue
		var lod: int = int(model.get_meta("lod_level", 0))
		if lod == 0: lod0 += 1
		elif lod == 1: lod1 += 1
		else: lod2 += 1
		var image: Image = _viewport.get_texture().get_image()
		image.save_png(dir.path_join("frame_%04d.png" % saved))
		saved += 1
	print("CLIP %s frames=%d lod0=%d lod1=%d lod2=%d" % [name, saved, lod0, lod1, lod2])
	return saved


## One tracking walk of `length` world units east from `start`.
func _clip_walk(name: String, look: int, color: Color, kind: String, length: float, start := Vector2(600, 700)) -> void:
	var target := start + Vector2(length, 0)
	var item := _person(look, color, start, target)
	_view.sync()
	await _settle(2)
	await _capture_frames(name, [item], item, kind, 0.15, length / WALK_SPEED + 0.3)
	_drop([item])


## Standing beat, walk, standing beat: shows the strength ramp up and the
## limbs settling back to neutral when the figure stops.
func _clip_start_stop() -> void:
	var start := Vector2(600, 700)
	var target := start + Vector2(210, 0)
	var item := _person(0, Color("cf825b"), start)
	_view.sync()
	await _settle(2)
	await _capture_frames("walk-start-stop", [item], item, "side", 0.0, 0.6)
	item.walk_to(target, start.distance_to(target) / WALK_SPEED)
	await _capture_frames("walk-start-stop-cont", [item], item, "side", 0.0, 3.0 + 1.2)
	_drop([item])


## Five figures in a loose group walking the same way, tracked on the middle.
func _clip_group() -> void:
	var looks := [0, 2, 4, 6, 10]
	var colors := [Color("cf825b"), Color("648fc0"), Color("7a5c8f"), Color("d8a441"), Color("3f6f8a")]
	var items: Array = []
	for i in looks.size():
		var start := Vector2(560 + i * 34, 688 + (i % 2) * 26)
		items.append(_person(looks[i], colors[i], start, start + Vector2(260, 0)))
	_view.sync()
	await _settle(2)
	await _capture_frames("walk-group", items, items[2], "side", 0.15, 260.0 / WALK_SPEED + 0.3)
	_drop(items)


## Still frames at the three real LOD levels of a mid-swing pose: search the
## camera distance that lands each level, so the ladder is measured, not assumed.
func _capture_lod_ladder() -> void:
	var item := _person(0, Color("cf825b"), Vector2(600, 700), Vector2(900, 700))
	_view.sync()
	await _settle(2)
	# Walk to mid-stride, then hold a zero-length walk so the phase and
	# strength freeze while `is_moving` stays true for the helper.
	for i in 90:
		await process_frame
		_view.sync()
	item.walk_to(item.position, 10.0)
	_view.sync()
	var model: Node3D = _view.payloads[item.get_instance_id()]
	var instance: MeshInstance3D = model.get_child(0)
	var feet := model.global_position
	for want in [0, 1, 2]:
		var got := -1
		var dist_used := 0.0
		for dist in [1.9, 2.6, 3.6, 5.0, 7.0, 10.0, 14.0, 20.0, 28.0]:
			_view.camera.global_position = feet + Vector3(0.35, 0.42, dist)
			_view.camera.look_at(feet + Vector3(0.0, 0.26, 0.0), Vector3.UP)
			_view.camera.fov = 45.0
			_view.model_lod.update(720.0, true)
			_view.sync()
			got = int(model.get_meta("lod_level", -1))
			dist_used = dist
			if got == want:
				break
		await RenderingServer.frame_post_draw
		var image: Image = _viewport.get_texture().get_image()
		image.save_png(_out.path_join("lod%d.png" % want))
		print("LOD still want=%d got=%d dist=%.1f strength_param=%s phase_param=%s" % [want, got, dist_used, instance.get_instance_shader_parameter("walk_strength"), instance.get_instance_shader_parameter("walk_phase")])
		if got != want:
			_failed = true
	_drop([item])


## Same frozen mid-stride pose three ways: animated, walk material at strength
## 0, and the plain vertex material. The last two must be pixel-identical.
func _capture_ab() -> void:
	var item := _person(0, Color("cf825b"), Vector2(600, 700), Vector2(900, 700))
	_view.sync()
	await _settle(2)
	for i in 90:
		await process_frame
		_view.sync()
	var model: Node3D = _view.payloads[item.get_instance_id()]
	var instance: MeshInstance3D = model.get_child(0)
	var feet := model.global_position
	_view.camera.global_position = feet + Vector3(0.2, 0.42, 2.0)
	_view.camera.look_at(feet + Vector3(0.0, 0.26, 0.0), Vector3.UP)
	_view.camera.fov = 45.0
	_view.model_lod.update(720.0, true)
	_view.sync()
	await RenderingServer.frame_post_draw
	var animated: Image = _viewport.get_texture().get_image()
	animated.save_png(_out.path_join("ab-animated.png"))
	print("ABPIX animated strength_param=%s" % [instance.get_instance_shader_parameter("walk_strength")])
	item.walk_to(item.position, 10.0)
	instance.set_instance_shader_parameter("walk_strength", 0.0)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var static_walk: Image = _viewport.get_texture().get_image()
	static_walk.save_png(_out.path_join("ab-static-walkmat.png"))
	instance.material_override = _view.vertex_material()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var plain: Image = _viewport.get_texture().get_image()
	plain.save_png(_out.path_join("ab-static-plain.png"))
	var changed := 0
	var max_delta := 0
	var da: PackedByteArray = static_walk.get_data()
	var db: PackedByteArray = plain.get_data()
	for i in mini(da.size(), db.size()):
		var d: int = absi(int(da[i]) - int(db[i]))
		if d > 0:
			changed += 1
			max_delta = maxi(max_delta, d)
	print("ABPIX diff strength0-vs-plain changed_bytes=%d max_delta=%d total=%d" % [changed, max_delta, da.size()])
	var both := Image.create(animated.get_width() * 2 + 8, animated.get_height(), false, Image.FORMAT_RGBA8)
	both.fill(Color(0.2, 0.2, 0.2))
	both.blit_rect(animated, Rect2i(0, 0, animated.get_width(), animated.get_height()), Vector2i.ZERO)
	both.blit_rect(static_walk, Rect2i(0, 0, static_walk.get_width(), static_walk.get_height()), Vector2i(animated.get_width() + 8, 0))
	both.save_png(_out.path_join("ab-compare.png"))
	_drop([item])


## Every catalogue look in summer and winter dress at maximum stride
## (phase PI/2, strength 1): one still per look x dress for the contact board.
func _capture_contact() -> void:
	var dir := _out.path_join("contact")
	DirAccess.make_dir_recursive_absolute(dir)
	var instance := MeshInstance3D.new()
	_viewport.add_child(instance)
	_view.camera.global_position = Vector3(0.12, 0.34, 1.35)
	_view.camera.look_at(Vector3(0.0, 0.27, 0.0), Vector3.UP)
	_view.camera.fov = 40.0
	for look in 18:
		for dress in [0, 4]:
			var entry: Dictionary = _view.model_lod.mesh("person", Color("cf825b"), 0, look, dress)
			instance.mesh = entry.mesh
			instance.material_override = entry.material
			instance.set_instance_shader_parameter("walk_phase", PI / 2.0)
			instance.set_instance_shader_parameter("walk_strength", 1.0)
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var image: Image = _viewport.get_texture().get_image()
			image.save_png(dir.path_join("look%02d-dress%d.png" % [look, dress]))
	print("CONTACT captured 36 stills")
	instance.queue_free()


## `--measure`: cache bytes and sync cost with the switch off vs on, standing
## and walking, at 20 and 90 figures. Alternates off/on/on/off so a consistent
## direction across rounds is not machine drift. Prints MEASURE lines.
func _measure() -> void:
	_world = await Support.fresh_world(self, null)
	_world.automatic_updates_enabled = false
	_world.set_simulation_paused(true)
	_view = View.new()
	_view.model_lod_enabled = true
	root.add_child(_view)
	await _view.rebuild(_world.world_state)
	_view.sync()
	for walk_on in [false, true]:
		_measure_cache(walk_on)
	var people: Array = []
	for i in 20:
		people.append(_person(i % 18, Color("cf825b"), Vector2(200 + (i % 10) * 30, 300 + (i / 10) * 40)))
	_view.sync()
	await _settle(2)
	_measure_syncs("stand20", people)
	for i in range(20, 90):
		people.append(_person(i % 18, Color("648fc0"), Vector2(200 + (i % 14) * 26, 380 + (i / 14) * 34)))
	_view.sync()
	await _settle(2)
	_measure_syncs("stand90", people)
	for item in people:
		item.walk_to(item.position + Vector2(4000, 0), 4000.0 / WALK_SPEED)
	# Camera close to the crowd so the real LOD pass lands figures on LOD 0/1
	# (the write path); without it everyone stays at the initial LOD 2.
	var focus: Vector3 = _view.point(Vector2(340, 360), 0.3)
	_view.camera.global_position = focus + Vector3(0.0, 0.6, 2.2)
	_view.camera.look_at(focus, Vector3.UP)
	_view.model_lod.update(720.0, true)
	await _measure_walk_syncs("walk90", 120)
	print("MEASURE done")
	_view.queue_free()
	_world.queue_free()
	await process_frame


func _measure_cache(walk_on: bool) -> void:
	_view.options.person_walk_animation = walk_on
	_view.model_lod.release_world_cache()
	_view.sync()
	var verts := 0
	var tris := 0
	var uv2_bytes := 0
	var templates := 0
	var walk_mats := 0
	for look in [0, 2, 6]:
		for lod in 3:
			var entry: Dictionary = _view.model_lod.mesh("person", Color("cf825b"), lod, look)
			var mesh: ArrayMesh = entry.mesh
			var arrays: Array = mesh.surface_get_arrays(0)
			verts += arrays[Mesh.ARRAY_VERTEX].size()
			tris += arrays[Mesh.ARRAY_INDEX].size() / 3
			var uv2 = arrays[Mesh.ARRAY_TEX_UV2]
			if uv2 != null:
				uv2_bytes += uv2.size() * 8
			templates += 1
			if entry.material is ShaderMaterial:
				walk_mats += 1
	var shape_bytes := 0
	for key in _view.model_lod.shapes.keys():
		shape_bytes += _view.model_lod.shapes[key].bytes()
	print("MEASURE cache walk_on=%s templates=%d walk_mats=%d verts=%d tris=%d uv2_bytes=%d shape_bytes=%d shape_ms=%.2f variant_ms=%.2f" % [
		walk_on, templates, walk_mats, verts, tris, uv2_bytes, shape_bytes,
		_view.model_lod.shape_ms, _view.model_lod.variant_ms])


func _percentile(sorted_ms: Array, q: float) -> float:
	if sorted_ms.is_empty():
		return 0.0
	var idx := clampi(int(ceil(q * sorted_ms.size())) - 1, 0, sorted_ms.size() - 1)
	return sorted_ms[idx]


## Alternating off/on/on/off sync timings over the standing scene.
func _measure_syncs(label: String, _people: Array) -> void:
	for round_no in 2:
		for walk_on in ([false, true, true, false] if round_no == 0 else [true, false, false, true]):
			_view.options.person_walk_animation = walk_on
			_view.sync()
			var writes0: int = _view._person_walk.param_writes
			var times: Array = []
			for i in 120:
				var t0 := Time.get_ticks_usec()
				_view.sync()
				times.append((Time.get_ticks_usec() - t0) / 1000.0)
			times.sort()
			print("MEASURE sync %s walk_on=%s writes=%d ms_p50=%.3f ms_p95=%.3f ms_p99=%.3f ms_max=%.3f" % [
				label, walk_on, _view._person_walk.param_writes - writes0,
				_percentile(times, 0.5), _percentile(times, 0.95), _percentile(times, 0.99), times[times.size() - 1]])


## Walking figures: syncs interleaved with real process frames so the sim
## tweens actually move the figures between syncs.
func _measure_walk_syncs(label: String, count: int) -> void:
	for walk_on in [false, true, true, false]:
		_view.options.person_walk_animation = walk_on
		_view.sync()
		var writes0: int = _view._person_walk.param_writes
		var times: Array = []
		for i in count:
			await process_frame
			var t0 := Time.get_ticks_usec()
			_view.sync()
			times.append((Time.get_ticks_usec() - t0) / 1000.0)
		times.sort()
		print("MEASURE sync %s walk_on=%s writes=%d ms_p50=%.3f ms_p95=%.3f ms_p99=%.3f ms_max=%.3f" % [
			label, walk_on, _view._person_walk.param_writes - writes0,
			_percentile(times, 0.5), _percentile(times, 0.95), _percentile(times, 0.99), times[times.size() - 1]])
