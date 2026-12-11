extends Node
## Character Art VI-A reduced Android walk benchmark (probe APK main scene
## via tools/android.ps1 -WalkProbe; wrapper tools/character-walk-android.ps1).
## Same regular fixture, overhead camera and 90 walking figures as the PC
## `--measure-frame` tool mode, A/B/B/A over the walk switch, plus a
## start/stop churn segment, a camera orbit segment and a close-up segment
## (the wrapper screenshots the close-up on the WALKPROBE_CLOSEUP marker).
## Prints one `WALKBENCH {...}` JSON per segment and `WALKPROBE_DONE` at the
## end; also runnable on PC: godot --path . res://experiments/view3d/walk_benchmark.tscn
const Main := preload("res://scripts/main.gd")
const View := preload("res://scripts/view3d/world_view.gd")
const Fixtures := preload("res://experiments/view3d/fixtures.gd")
const ShadowCompatibility := preload("res://scripts/view3d/shadow_compatibility.gd")
const WALKERS := 90
const SEGMENT_FRAMES := 240
const WALK_SPEED := 70.0

var _world
var _view
var _viewport: SubViewport
var _people: Array = []
var _center := Vector3.ZERO


func _ready() -> void:
	AudioServer.set_bus_mute(0, true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_run.call_deferred()


func _percentile(sorted_values: Array, q: float) -> float:
	if sorted_values.is_empty():
		return 0.0
	var idx := clampi(int(ceil(q * sorted_values.size())) - 1, 0, sorted_values.size() - 1)
	return float(sorted_values[idx])


func _run() -> void:
	var powervr: bool = ShadowCompatibility.required(OS.get_name(), RenderingServer.get_current_rendering_method(), RenderingServer.get_video_adapter_name())
	print("WALKBENCH ", JSON.stringify({
		"start": true, "os": OS.get_name(), "adapter": RenderingServer.get_video_adapter_name(),
		"powervr_required": powervr, "walkers": WALKERS,
	}))
	_world = load("res://main.tscn").instantiate()
	_world.persistence_enabled = false
	add_child(_world)
	_world._soundscape.set_enabled(false)
	_world._set_appearance("light")
	_world._set_evening(false)
	_world._set_weather("clear")
	_world._set_season("summer")
	Fixtures.populate(_world, "regular")
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(1280, 720) if OS.get_name() != "Android" else Vector2i(get_window().size)
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.own_world_3d = true
	add_child(_viewport)
	_view = View.new()
	_view.model_lod_enabled = true
	_viewport.add_child(_view)
	await get_tree().process_frame
	await _view.rebuild(_world.world_state)
	_view.sync()
	var focus: Vector3 = _view.point(Vector2(820, 520), 0.2)
	_center = focus
	_view.camera.global_position = focus + Vector3(0.0, 7.5, 5.0)
	_view.camera.look_at(focus, Vector3.UP)
	_view.camera.fov = 50.0
	for i in WALKERS:
		var at := Vector2(700 + (i % 14) * 24, 545 + (i / 14) * 26)
		_people.append(_person(i % 18, Color("cf825b") if i < 20 else Color("648fc0"), at, at + Vector2(3000, 0)))
	_view.sync()
	_view.model_lod.update(720.0, true)
	await _settle(4)
	for round_no in 2:
		for walk_on in ([false, true, true, false] if round_no == 0 else [true, false, false, true]):
			await _segment("walk90", walk_on)
	await _churn_segment()
	await _orbit_segment()
	await _closeup_segment()
	print("WALKPROBE_DONE")
	get_tree().quit(0)


func _person(look: int, color: Color, at: Vector2, walk_to: Vector2) -> Main.Cargo:
	var item := Main.Cargo.new()
	item.character_kind = "person"
	item.person_color = color
	item.look = look
	_world._cargo_layer.add_child(item)
	_world._cargo.append(item)
	item.place(_world._cargo_layer, at, false)
	item.walk_to(walk_to, at.distance_to(walk_to) / WALK_SPEED)
	return item


func _settle(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw


func _helper():
	return _view.get("_person_walk")


## Keep every figure walking inside the camera's animated range for the
## whole run: routes are long and eight segments outlast them, and walkers
## drifting far east would fall to LOD 2 and stop being candidates.
func _ensure_walking() -> void:
	for i in _people.size():
		var item: Main.Cargo = _people[i]
		var home := Vector2(760 + (i % 14) * 24, 545 + (i / 14) * 26)
		if item.is_walking_route() and item.position.distance_to(home) < 500.0:
			continue
		# Teleport home (benchmark only): walking back from a far route end
		# would take longer than the segment itself.
		item.place(_world._cargo_layer, home, false)
		var target: Vector2 = home + Vector2(900, float((i % 7) - 3) * 40.0)
		item.walk_to(target, item.position.distance_to(target) / WALK_SPEED)


func _segment(label: String, walk_on: bool, frames := SEGMENT_FRAMES, orbit := false) -> void:
	_ensure_walking()
	_view.options.person_walk_animation = walk_on
	_view.sync()
	await _settle(3)
	var helper = _helper()
	var applies0: int = int(helper.material_applies) if helper != null else 0
	var releases0: int = int(helper.slot_releases) if helper != null else 0
	var refreshes0: int = _view.walk_refreshes
	var times: Array = []
	var sync_times: Array = []
	var main_times: Array = []
	var draws: Array = []
	var prims: Array = []
	var slots_max := 0
	var last := Time.get_ticks_usec()
	var seg_start := 0
	var orbit_angle := 0.0
	for i in frames:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		if i >= 10:
			if seg_start == 0:
				seg_start = now
			times.append((now - last) / 1000.0)
			draws.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
			prims.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
			var h = _helper()
			if h != null:
				slots_max = maxi(slots_max, h.slot_count())
		last = now
		if orbit:
			orbit_angle += TAU / float(frames)
			var target := _center + Vector3(sin(orbit_angle) * 9.0, 4.0, cos(orbit_angle) * 9.0)
			_view.camera.global_position = target
			_view.camera.look_at(_center, Vector3.UP)
		var sync0 := Time.get_ticks_usec()
		_view.sync()
		sync_times.append((Time.get_ticks_usec() - sync0) / 1000.0)
		var main0 := Time.get_ticks_usec()
		_view.model_lod.update(720.0)
		main_times.append((Time.get_ticks_usec() - main0) / 1000.0)
	times.sort()
	sync_times.sort()
	main_times.sort()
	draws.sort()
	prims.sort()
	var helper2 = _helper()
	var elapsed_s := float(Time.get_ticks_usec() - seg_start) / 1000000.0 if seg_start > 0 else 0.0
	var applies_delta: int = (int(helper2.material_applies) - applies0) if helper2 != null else 0
	var releases_delta: int = (int(helper2.slot_releases) - releases0) if helper2 != null else 0
	print("WALKBENCH ", JSON.stringify({
		"label": label, "walk_on": walk_on,
		"ms_p50": _percentile(times, 0.5), "ms_p95": _percentile(times, 0.95), "ms_p99": _percentile(times, 0.99),
		"view_sync_ms_p50": _percentile(sync_times, 0.5),
		"main_update_ms_p50": _percentile(main_times, 0.5),
		"draws_med": int(draws[draws.size() / 2]) if not draws.is_empty() else 0,
		"prims_med": int(prims[prims.size() / 2]) if not prims.is_empty() else 0,
		"video_kb": int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / 1024,
		"static_mem_kb": int(Performance.get_monitor(Performance.MEMORY_STATIC)) / 1024,
		"slots_max": slots_max,
		"slots_now": int(helper2.slot_count()) if helper2 != null else 0,
		"applies_delta": applies_delta,
		"releases_delta": releases_delta,
		"applies_per_sec": applies_delta / elapsed_s if elapsed_s > 0.0 else 0.0,
		"releases_per_sec": releases_delta / elapsed_s if elapsed_s > 0.0 else 0.0,
		"refreshes_delta": _view.walk_refreshes - refreshes0,
		"frames": frames, "seconds": elapsed_s,
	}))


## Repeatedly starts and stops subsets of the crowd (walk on): slot
## assignment/release churn rate and the cap under turnover.
func _churn_segment() -> void:
	# Recentre the crowd first: after the A/B rounds most figures stand at
	# their route ends far outside the camera's animated range. Teleporting
	# is fine here (benchmark only) and guarantees churn subsets start in range.
	for i in _people.size():
		var item: Main.Cargo = _people[i]
		var home := Vector2(760 + (i % 14) * 24, 545 + (i / 14) * 26)
		item.place(_world._cargo_layer, home, false)
		item.walk_to(home + Vector2(900, 0), 900.0 / WALK_SPEED)
	_view.options.person_walk_animation = true
	_view.sync()
	await _settle(3)
	var helper = _helper()
	var applies0: int = int(helper.material_applies) if helper != null else 0
	var releases0: int = int(helper.slot_releases) if helper != null else 0
	var refreshes0: int = _view.walk_refreshes
	var times: Array = []
	var slots_max := 0
	var cycles := 0
	var last := Time.get_ticks_usec()
	var started := Time.get_ticks_msec()
	var step := 20
	while Time.get_ticks_msec() - started < 12000:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		if cycles > 4:
			times.append((now - last) / 1000.0)
		last = now
		_view.sync()
		_view.model_lod.update(720.0)
		var h = _helper()
		if h != null:
			slots_max = maxi(slots_max, h.slot_count())
		if cycles % 2 == 0:
			for j in 10:
				var item: Main.Cargo = _people[(step + j) % _people.size()]
				item.place(_world._cargo_layer, item.position, true)
		else:
			for j in 10:
				var item2: Main.Cargo = _people[(step + 30 + j) % _people.size()]
				var target: Vector2 = item2.position + Vector2(400, 0)
				item2.walk_to(target, target.distance_to(item2.position) / WALK_SPEED)
		step += 10
		cycles += 1
		await get_tree().create_timer(0.5).timeout
		# Frame-time samples measure post_draw to post_draw excluding the
		# deliberate churn pause above.
		last = Time.get_ticks_usec()
	times.sort()
	var helper2 = _helper()
	var churn_applies: int = (int(helper2.material_applies) - applies0) if helper2 != null else 0
	var churn_releases: int = (int(helper2.slot_releases) - releases0) if helper2 != null else 0
	print("WALKBENCH ", JSON.stringify({
		"label": "churn", "walk_on": true, "seconds": 12.0,
		"ms_p50": _percentile(times, 0.5), "ms_p95": _percentile(times, 0.95), "ms_p99": _percentile(times, 0.99),
		"slots_max": slots_max,
		"applies_delta": churn_applies,
		"releases_delta": churn_releases,
		"applies_per_sec": churn_applies / 12.0,
		"releases_per_sec": churn_releases / 12.0,
		"refreshes_delta": _view.walk_refreshes - refreshes0,
		"cycles": cycles,
	}))


func _orbit_segment() -> void:
	await _segment("orbit90", true, 300, true)


## Close tracking shot of the nearest walker; the wrapper screenshots on
## the WALKPROBE_CLOSEUP marker to prove the shader really deforms limbs.
func _closeup_segment() -> void:
	_view.options.person_walk_animation = true
	_view.sync()
	await _settle(3)
	print("WALKPROBE_CLOSEUP")
	var helper = _helper()
	var applies0: int = int(helper.material_applies) if helper != null else 0
	var releases0: int = int(helper.slot_releases) if helper != null else 0
	var times: Array = []
	var slots_max := 0
	var last := Time.get_ticks_usec()
	var seg_start := 0
	for i in 360:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		if i >= 10:
			if seg_start == 0:
				seg_start = now
			times.append((now - last) / 1000.0)
		last = now
		_view.sync()
		_view.model_lod.update(720.0)
		var h = _helper()
		if h != null:
			slots_max = maxi(slots_max, h.slot_count())
		var focus_item: Main.Cargo = null
		var focus_d := INF
		for item in _people:
			var node: Node3D = _view.payloads.get(item.get_instance_id())
			if node == null:
				continue
			var d := node.global_position.distance_squared_to(_view.camera.global_position)
			if d < focus_d:
				focus_d = d
				focus_item = item
		if focus_item != null:
			var node2: Node3D = _view.payloads[focus_item.get_instance_id()]
			var feet := node2.global_position
			_view.camera.global_position = feet + Vector3(0.4, 0.42, 2.0)
			_view.camera.look_at(feet + Vector3(0.0, 0.26, 0.0), Vector3.UP)
			_view.camera.fov = 45.0
	times.sort()
	var helper2 = _helper()
	var closeup_s := float(Time.get_ticks_usec() - seg_start) / 1000000.0 if seg_start > 0 else 0.0
	var closeup_applies: int = (int(helper2.material_applies) - applies0) if helper2 != null else 0
	var closeup_releases: int = (int(helper2.slot_releases) - releases0) if helper2 != null else 0
	print("WALKBENCH ", JSON.stringify({
		"label": "closeup", "walk_on": true,
		"ms_p50": _percentile(times, 0.5), "ms_p95": _percentile(times, 0.95), "ms_p99": _percentile(times, 0.99),
		"slots_max": slots_max, "frames": 360, "seconds": closeup_s,
		"applies_delta": closeup_applies, "releases_delta": closeup_releases,
		"applies_per_sec": closeup_applies / closeup_s if closeup_s > 0.0 else 0.0,
		"releases_per_sec": closeup_releases / closeup_s if closeup_s > 0.0 else 0.0,
	}))
