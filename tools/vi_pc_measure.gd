extends SceneTree
## Temporary PC measurement probe for Character Art VI integration
## (committed so the numbers in the handover stay reproducible).
## Measures on the real renderer (windowed, gl_compatibility):
## 1. cold rigid split: first rigid sync+LOD pass after clearing the
##    shared rigid cache — all 18 person looks (one colour, summer) and
##    all 5 animal kinds;
## 2. saturation: 24 persons + 16 animals in shader mode at the shared
##    limit 32 — slot/physical maxima and the ledger size;
## 3. churn: 40 cycles of look/season/LOD changes in rigid mode — the
##    shared rigid cache and the ledger must stay bounded;
## 4. slot swap: limit 8 with seven dummy near walkers holding the
##    other slots, two walkers alternately teleported near/far fight
##    over the last slot; the sync duration of the frame on which the
##    holder changes, minus the steady-state sync average (both reported);
## 5. draw calls: 16 walking persons static vs rigid vs rigid without
##    leg shadows (median over 60 frames per phase).
## Exact run command (PowerShell, from the repo root):
##   & $env:GODOT_CONSOLE --path . -s tools/vi_pc_measure.gd *>&1 |
##       Set-Content "$env:TEMP\vlacky-character-art-vi-integration\pc\cost.log" -Encoding UTF8
## The probe also writes pc\cost-results.json next to the log.
## Uniform-allocation errors cannot be counted from inside the engine;
## grep the saved log for "Too many instances" / "instance uniform".
const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const View := preload("res://scripts/view3d/world_view.gd")
const Fixtures := preload("res://experiments/view3d/fixtures.gd")
const OUT_DIR := "vlacky-character-art-vi-integration"
const WALK_SPEED := 70.0

var _world
var _view
var _viewport3d: SubViewport
var _spawned: Array = []
var _results := {}


func _initialize() -> void:
	_run.call_deferred()


func _helper():
	# The view creates the helper lazily; _walk_helper() forces it.
	return _view._walk_helper()


func _options(person_req: String, animal_req: String, limit: int) -> void:
	_view.options.person_walk_request = person_req
	_view.options.animal_walk_request = animal_req
	_view.options.person_walk_max_animated = limit


func _frame_sync() -> void:
	_view.sync()
	_view.model_lod.update(720.0, true)


func _frames(n: int) -> void:
	for i in n:
		await process_frame
		_frame_sync()
		await RenderingServer.frame_post_draw


func _spawn_person(look: int, at: Vector2, color := Color("cf825b")) -> Main.Cargo:
	var item := Main.Cargo.new()
	item.character_kind = "person"
	item.person_color = color
	item.look = look
	_world._cargo_layer.add_child(item)
	_world._cargo.append(item)
	item.place(_world._cargo_layer, at, false)
	_spawned.append(item)
	return item


func _spawn_animal(kind_idx: int, at: Vector2) -> Main.Cargo:
	var kinds := ["dog", "cat", "rabbit", "turtle", "deer"]
	var item := Main.Cargo.new()
	item.character_kind = kinds[kind_idx % kinds.size()]
	_world._cargo_layer.add_child(item)
	_world._cargo.append(item)
	item.place(_world._cargo_layer, at, false)
	_spawned.append(item)
	return item


func _free(item) -> void:
	_world._cargo.erase(item)
	_spawned.erase(item)
	item.queue_free()


func _free_all() -> void:
	for item in _spawned.duplicate():
		_free(item)
	await _frames(6)


## East-west pacing lane (same approach as the benchmark joint scene):
## the walker strolls between the lane ends and turns around there.
func _pace(item: Main.Cargo, center_x: float, amp: float) -> void:
	_pace_leg(item, center_x - amp, center_x + amp, item.get_instance_id() % 2 == 0)


func _pace_leg(item: Main.Cargo, lo: float, hi: float, to_hi: bool) -> void:
	if not is_instance_valid(item):
		return
	var dst := Vector2(hi if to_hi else lo, item.position.y)
	item.walk_to(dst, item.position.distance_to(dst) / WALK_SPEED,
		Callable(self, "_pace_turn").bind(item, lo, hi, not to_hi))


func _pace_turn(item: Main.Cargo, lo: float, hi: float, to_hi: bool) -> void:
	_pace_leg(item, lo, hi, to_hi)


func _place_pace(item: Main.Cargo, at: Vector2, center_x: float, amp: float) -> void:
	item.place(_world._cargo_layer, at, false)
	_pace(item, center_x, amp)


func _median_us(values: Array) -> float:
	if values.is_empty():
		return 0.0
	var sorted := values.duplicate()
	sorted.sort()
	return float(sorted[sorted.size() / 2])


func _avg(values: Array) -> float:
	if values.is_empty():
		return 0.0
	var sum := 0.0
	for v in values:
		sum += float(v)
	return sum / float(values.size())


## Cold rigid split for one figure: build the plain template in static
## mode first, wipe the helper (shared rigid cache + states), then time
## the first rigid sync and LOD pass separately (plus one warm sync for
## scale), which must split the mesh cold. Returns
## [total, sync, lod, warm_sync] in microseconds.
func _cold_one(item: Main.Cargo, person_tech: String, animal_tech: String) -> Array:
	_options("off", "off", 32)
	_helper().clear()
	await _frames(3)
	_helper().clear()
	_options(person_tech, animal_tech, 32)
	var t0 := Time.get_ticks_usec()
	_view.sync()
	var t_sync := Time.get_ticks_usec()
	_view.model_lod.update(720.0, true)
	var t_lod := Time.get_ticks_usec()
	await _frames(2)
	var t2 := Time.get_ticks_usec()
	_view.sync()
	var warm := float(Time.get_ticks_usec() - t2)
	_free(item)
	await _frames(3)
	return [float(t_lod - t0), float(t_sync - t0), float(t_lod - t_sync), warm]


func _cold_person(look: int) -> Array:
	_options("off", "off", 32)
	_helper().clear()
	var item := _spawn_person(look, Vector2(868, 623))
	_pace(item, 868.0, 60.0)
	return await _cold_one(item, "rigid", "off")


func _cold_animal(kind_idx: int) -> Array:
	_options("off", "off", 32)
	_helper().clear()
	var item := _spawn_animal(kind_idx, Vector2(868, 640))
	_pace(item, 868.0, 60.0)
	return await _cold_one(item, "off", "rigid")


func _measure_cold() -> void:
	var person_us: Array = []
	var person_sync: Array = []
	var person_lod: Array = []
	var person_warm: Array = []
	var person_by_look := {}
	for look in 18:
		var r: Array = await _cold_person(look)
		person_us.append(r[0])
		person_sync.append(r[1])
		person_lod.append(r[2])
		person_warm.append(r[3])
		person_by_look[str(look)] = r[0]
		print("COST_COLD_PERSON look=", look, " total_us=", int(r[0]), " sync_us=", int(r[1]), " lod_us=", int(r[2]), " warm_sync_us=", int(r[3]))
	var animal_us: Array = []
	var animal_sync: Array = []
	var animal_lod: Array = []
	var animal_warm: Array = []
	var animal_by_kind := {}
	var kinds := ["dog", "cat", "rabbit", "turtle", "deer"]
	for k in kinds.size():
		var r: Array = await _cold_animal(k)
		animal_us.append(r[0])
		animal_sync.append(r[1])
		animal_lod.append(r[2])
		animal_warm.append(r[3])
		animal_by_kind[kinds[k]] = r[0]
		print("COST_COLD_ANIMAL kind=", kinds[k], " total_us=", int(r[0]), " sync_us=", int(r[1]), " lod_us=", int(r[2]), " warm_sync_us=", int(r[3]))
	_results["cold_split"] = {
		"person_looks": 18, "person_avg_us": _avg(person_us),
		"person_sync_avg_us": _avg(person_sync), "person_lod_avg_us": _avg(person_lod),
		"person_warm_sync_avg_us": _avg(person_warm),
		"person_max_us": float(person_us.max()), "person_by_look_us": person_by_look,
		"animal_kinds": kinds.size(), "animal_avg_us": _avg(animal_us),
		"animal_sync_avg_us": _avg(animal_sync), "animal_lod_avg_us": _avg(animal_lod),
		"animal_warm_sync_avg_us": _avg(animal_warm),
		"animal_max_us": float(animal_us.max()), "animal_by_kind_us": animal_by_kind,
		"method": "first rigid sync and model_lod.update timed separately after helper.clear(), plain template prebuilt in static mode; persons one colour, summer",
	}
	print("COST_COLD_DONE person_avg=", int(_avg(person_us)), " animal_avg=", int(_avg(animal_us)))


func _measure_saturation() -> void:
	_options("shader", "shader", 32)
	_helper().clear()
	for i in 24:
		var at := Vector2(868.0 + (float(i % 8) - 3.5) * 36.0, 590.0 + float(i / 8) * 46.0)
		var item := _spawn_person(i % 18, at, Color("cf825b") if i % 2 == 0 else Color("648fc0"))
		_pace(item, at.x, 70.0)
	for i in 16:
		var at := Vector2(868.0 + (float(i % 8) - 3.5) * 40.0, 690.0 + float(i / 8) * 36.0)
		var item := _spawn_animal(i, at)
		_pace(item, at.x, 70.0)
	await _frames(5)
	var helper = _helper()
	var slots_max := 0
	var physical_max := 0
	for f in 480:
		await process_frame
		_frame_sync()
		await RenderingServer.frame_post_draw
		slots_max = maxi(slots_max, helper.slot_count())
		if f % 60 == 0:
			physical_max = maxi(physical_max, helper.physical_shader_instances())
	var ledger_raw := (helper.get("_physical_shader_ids") as Dictionary).size()
	_results["saturation"] = {
		"candidates": 40, "limit": 32, "slots_max": slots_max,
		"physical_max": physical_max, "slots_final": helper.slot_count(),
		"physical_final": helper.physical_shader_instances(),
		"ledger_entries_before_prune": ledger_raw,
		"invariant_ok": slots_max <= 32 and physical_max <= 32,
	}
	print("COST_SATURATION ", JSON.stringify(_results["saturation"]))
	await _free_all()


func _measure_churn() -> void:
	_options("rigid", "rigid", 32)
	_helper().clear()
	var people: Array = []
	for i in 16:
		var at := Vector2(868.0 + (float(i % 8) - 3.5) * 36.0, 600.0 + float(i / 8) * 46.0)
		var item := _spawn_person(i % 18, at)
		_pace(item, at.x, 70.0)
		people.append(item)
	for i in 8:
		var at := Vector2(868.0 + (float(i % 8) - 3.5) * 40.0, 690.0)
		var item := _spawn_animal(i, at)
		_pace(item, at.x, 70.0)
	var center: Vector3 = _view.point(Vector2(868, 623), 0.2)
	await _frames(4)
	var cache_max := 0
	var bytes_max := 0
	var helper = _helper()
	for c in 40:
		for j in people.size():
			(people[j] as Main.Cargo).look = (c + j) % 18
		_world._set_season("winter" if c % 2 == 0 else "summer")
		_view.camera.global_position = center + Vector3(0.0, 14.0, 10.0)
		_view.camera.look_at(center, Vector3.UP)
		_view.camera.fov = 50.0
		await _frames(2)
		_view.camera.global_position = center + Vector3(0.0, 3.5, 2.8)
		_view.camera.look_at(center, Vector3.UP)
		_view.camera.fov = 55.0
		await _frames(2)
		cache_max = maxi(cache_max, helper.rigid_cache_count())
		bytes_max = maxi(bytes_max, helper.rigid_cache_bytes())
	await _free_all()
	await _frames(6)
	var ledger_after := (helper.get("_physical_shader_ids") as Dictionary).size()
	_results["churn"] = {
		"cycles": 40, "cache_max_entries": cache_max, "cache_max_bytes": bytes_max,
		"ledger_after_free": ledger_after,
		"physical_after_free": helper.physical_shader_instances(),
		"cache_entries_after": helper.rigid_cache_count(),
	}
	print("COST_CHURN ", JSON.stringify(_results["churn"]))


## Poll frames until `target` holds the single slot; returns the sync
## duration (us) of the frame on which the holder changed, or -1.
func _await_holder(target: Main.Cargo) -> float:
	var helper = _helper()
	var tid := target.get_instance_id()
	for i in 90:
		await process_frame
		var t0 := Time.get_ticks_usec()
		_view.sync()
		var dt := Time.get_ticks_usec() - t0
		_view.model_lod.update(720.0, true)
		await RenderingServer.frame_post_draw
		if helper.is_holder(tid):
			return float(dt)
	return -1.0


func _measure_slot_swap() -> void:
	# The shared limit only accepts 0/8/16/32, so the swap runs at limit
	# 8 with seven dummy near walkers permanently holding the other
	# slots; A and B then fight over the last slot by distance.
	_options("off", "off", 8)
	_helper().clear()
	for i in 7:
		var dat := Vector2(790.0 + float(i % 4) * 52.0, 560.0 + float(i / 4) * 120.0)
		var dummy := _spawn_person(0, dat)
		_pace(dummy, dat.x, 50.0)
	var a := _spawn_person(0, Vector2(868, 623))
	var b := _spawn_person(2, Vector2(1388, 623))
	_pace(a, 868.0, 60.0)
	_pace(b, 1388.0, 60.0)
	var near_pos := Vector2(868, 623)
	var far_pos := Vector2(1388, 623)
	var out := {}
	for tech in ["shader", "rigid"]:
		_options(tech, "off", 8)
		_helper().clear()
		_place_pace(a, near_pos, 868.0, 60.0)
		_place_pace(b, far_pos, 1388.0, 60.0)
		await _await_holder(a)
		var samples: Array = []
		var steady: Array = []
		var timeouts := 0
		for s in 150:
			var target: Main.Cargo = b if s % 2 == 0 else a
			var other: Main.Cargo = a if target == b else b
			_place_pace(target, near_pos, 868.0, 60.0)
			_place_pace(other, far_pos, 1388.0, 60.0)
			var dt := await _await_holder(target)
			if dt < 0.0:
				timeouts += 1
			else:
				samples.append(dt)
			if s % 10 == 0:
				for k in 3:
					await process_frame
					var t0 := Time.get_ticks_usec()
					_view.sync()
					steady.append(float(Time.get_ticks_usec() - t0))
					_view.model_lod.update(720.0, true)
					await RenderingServer.frame_post_draw
		out[tech] = {
			"swaps": samples.size(), "timeouts": timeouts,
			"swap_sync_avg_us": _avg(samples), "swap_sync_median_us": _median_us(samples),
			"steady_sync_avg_us": _avg(steady),
			"delta_us": _avg(samples) - _avg(steady),
		}
		print("COST_SLOT_SWAP tech=", tech, " ", JSON.stringify(out[tech]))
	_results["slot_swap"] = out
	await _free_all()


func _measure_draws_phase() -> float:
	var samples: Array = []
	for i in 60:
		await RenderingServer.frame_post_draw
		samples.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	return _median_us(samples)


func _measure_draws() -> void:
	var people: Array = []
	for i in 16:
		var at := Vector2(868.0 + (float(i % 8) - 3.5) * 36.0, 600.0 + float(i / 8) * 46.0)
		var item := _spawn_person((i % 2) * 2, at)
		_pace(item, at.x, 60.0)
		people.append(item)
	var helper = _helper()
	_options("off", "off", 32)
	helper.rigid_leg_shadow = true
	await _frames(20)
	var static_draws := await _measure_draws_phase()
	_options("rigid", "rigid", 32)
	await _frames(20)
	var rigid_draws := await _measure_draws_phase()
	# Leg-shadow toggle needs a static sync in between (already-attached
	# pivots keep their shadow setting), same as the benchmark probe.
	_options("off", "off", 32)
	_frame_sync()
	helper.rigid_leg_shadow = false
	_options("rigid", "rigid", 32)
	await _frames(20)
	var noleg_draws := await _measure_draws_phase()
	_results["draw_calls"] = {
		"walkers": 16, "static": static_draws, "rigid": rigid_draws,
		"rigid_no_leg_shadow": noleg_draws,
		"delta_rigid_per_walker": (rigid_draws - static_draws) / 16.0,
		"delta_no_leg_shadow_per_walker": (noleg_draws - static_draws) / 16.0,
	}
	print("COST_DRAWS ", JSON.stringify(_results["draw_calls"]))
	await _free_all()


func _run() -> void:
	AudioServer.set_bus_mute(0, true)
	var out_dir := OS.get_environment("TEMP").path_join(OUT_DIR).path_join("pc")
	DirAccess.make_dir_recursive_absolute(out_dir)
	_world = await Support.fresh_world(self, null)
	Fixtures.populate(_world, "regular")
	Support.settle_animations(self)
	var host := Node3D.new()
	root.add_child(host)
	var canvas_layer := CanvasLayer.new()
	canvas_layer.layer = 100
	host.add_child(canvas_layer)
	var container := SubViewportContainer.new()
	container.stretch = true
	canvas_layer.add_child(container)
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_viewport3d = SubViewport.new()
	_viewport3d.size = Vector2i(1280, 720)
	_viewport3d.msaa_3d = Viewport.MSAA_2X
	_viewport3d.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport3d.own_world_3d = true
	container.add_child(_viewport3d)
	_view = View.new()
	_view.model_lod_enabled = true
	_viewport3d.add_child(_view)
	await _view.rebuild(_world.world_state)
	var center: Vector3 = _view.point(Vector2(868, 623), 0.2)
	_view.camera.global_position = center + Vector3(0.0, 3.5, 2.8)
	_view.camera.look_at(center, Vector3.UP)
	_view.camera.fov = 55.0
	_frame_sync()
	await _measure_cold()
	await _measure_saturation()
	await _measure_churn()
	await _measure_slot_swap()
	await _measure_draws()
	_results["memory"] = {
		"static_kb": int(Performance.get_monitor(Performance.MEMORY_STATIC)) / 1024,
		"video_kb": int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / 1024,
	}
	var json_path := out_dir.path_join("cost-results.json")
	var file := FileAccess.open(json_path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(_results, "\t"))
		file.close()
		print("COST_JSON_SAVED ", json_path)
	else:
		print("COST_JSON_SAVE_FAILED error=", FileAccess.get_open_error())
	print("COST_DONE")
	quit(0)
