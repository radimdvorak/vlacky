extends "res://experiments/view3d/comparison.gd"
const Layout := preload("res://experiments/lamps/layout.gd")
const Lamps := preload("res://experiments/lamps/runtime.gd")
var destination := ""
var repeats := 2
var capture_only := false
var hybrid_cases := false
var mobile_log := false

func prepare(snapshot: Dictionary, camera_mode: String, count: int, lights: int, season := "summer", weather := "clear", evening := true, technique := ""):
	var experiment = await spawn(snapshot, true)
	if experiment == null: return null
	experiment.world.set_simulation_paused(true)
	experiment.world._set_season(season)
	experiment.world._set_evening(evening)
	experiment.world._set_weather(weather)
	experiment.controller.frame_guard_enabled = false
	experiment.controller.render_factor = 1.0
	experiment.controller._refresh_factor()
	if camera_mode == "driver":
		var id: int = experiment.world._cars[mini(2, experiment.world._cars.size() - 1)].get_instance_id()
		for i in experiment._catalog.size():
			if experiment._catalog[i].id == id: experiment.select_train(i); break
	else: experiment.select_train(0)
	experiment.set_mode(1 if camera_mode in ["overview", "wide"] else 2)
	if camera_mode in ["overview", "wide"]:
		experiment.controller._focus = experiment.View.point(Vector2(650, 390))
		experiment.controller._distance = 32.0 if camera_mode == "wide" else 9.0
		experiment.controller._yaw = -0.5
		experiment.controller._update_camera(0)
	await experiment.view.rebuild(experiment.world.world_state)
	var candidates := Layout.candidates(experiment.world, experiment.view)
	var entries := Layout.choose(candidates, count)
	var saved := JSON.stringify(Store.capture(experiment.world))
	var lamps := Lamps.new()
	experiment.view.add_child(lamps)
	var start := Time.get_ticks_usec()
	lamps.hybrid = technique in ["cached", "hybrid"]
	lamps.baked_only = technique == "cached"
	lamps.configure(experiment.view, entries, lights)
	lamps.set_meta("build_ms", (Time.get_ticks_usec() - start) / 1000.0)
	experiment.set_meta("lamps", lamps)
	experiment.set_meta("layout_sha256", var_to_str(entries).sha256_text())
	assert(saved == JSON.stringify(Store.capture(experiment.world)), "Lamp experiment must not change the saved world")
	return experiment

func resume(experiment) -> void:
	var world = experiment.world
	world._traffic.set_process(true)
	for train in world._trains:
		train.set_process(true)
		train.set_stopped(false)
	for car in world._cars: world.request_road_vehicle_action(car.get_instance_id(), "depart")
	for feature in world.world_state.features + world.world_state.road_crossings + world.world_state.rail_bridges:
		if feature.has_meta("benchmark_manual_tick"):
			feature.remove_meta("benchmark_manual_tick")
			feature.set_process(true)
	world.set_simulation_paused(false)

func run() -> Dictionary:
	if DisplayServer.get_name() == "headless": push_error("Lamp benchmark needs real rendering"); return {}
	DirAccess.make_dir_recursive_absolute(destination)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	profile = "" if mobile_log else "original"
	game_ui = true
	var pilot = await spawn({}, true)
	if pilot == null: return {}
	pilot.world._set_evening(true)
	var snapshot: Dictionary = Store.capture(pilot.world)
	await dispose(pilot)
	if capture_only:
		await captures(snapshot)
		return {"captures": true}
	var results: Array = []
	var variants := [["none", 0, 0], ["cheap20", 20, 0], ["cheap80", 80, 0], ["lights2_20", 20, 2], ["lights4_20", 20, 4], ["lights2_80", 80, 2], ["lights4_80", 80, 4]]
	if hybrid_cases:
		variants = [["none", 0, 0], ["cheap80", 80, 0], ["live4", 80, 4], ["cached", 80, 0, "cached"], ["hybrid", 80, 4, "hybrid"]]
	for repeat in repeats:
		var ordered := variants.duplicate()
		if repeat % 2 == 1: ordered.reverse()
		for camera_mode in (["cab", "driver", "overview", "wide"] if hybrid_cases else ["cab", "driver", "overview"]):
			for variant in ordered:
				var experiment = await prepare(snapshot, camera_mode, variant[1], variant[2], "summer", "clear", true, variant[3] if variant.size() > 3 else "")
				if experiment == null: return {}
				var lamps = experiment.get_meta("lamps")
				var warm_started := Time.get_ticks_usec()
				while Time.get_ticks_usec() - warm_started < warmup_seconds * 1000000:
					await get_tree().process_frame
					await RenderingServer.frame_post_draw
				if mobile_log and repeat == 0 and camera_mode in ["driver", "overview"] and variant[0] in ["live4", "hybrid"]:
					print("MODEL_CAPTURE lamp_", camera_mode, "_", variant[0])
					await get_tree().create_timer(3.0).timeout
				var world = experiment.world
				resume(experiment)
				var previous := Time.get_ticks_usec()
				var started := previous
				var times: Array[float] = []
				var draws := 0.0
				var primitives := 0.0
				var active := 0.0
				var active_max := 0
				var train_distance := 0.0
				var car_distance := 0.0
				var subject_distance := 0.0
				var last_trains: Array = world._trains.map(func(t): return t.cars[0].global_position)
				var last_cars: Array = world._cars.map(func(c): return c.global_position)
				var subject = world._cars[mini(2, world._cars.size() - 1)] if camera_mode == "driver" else world._trains[0].cars[0]
				var last_subject: Vector2 = subject.global_position
				while Time.get_ticks_usec() - started < measure_seconds * 1000000:
					await get_tree().process_frame
					await RenderingServer.frame_post_draw
					var now := Time.get_ticks_usec()
					if lamps.hybrid: assert(experiment.view.camera.cull_mask & lamps.static_light.STATIC_LAYER, "Lighting must never hide static scenery")
					times.append((now - previous) / 1000.0)
					previous = now
					draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
					primitives += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
					var lit: int = lamps.active_lights()
					active += lit
					active_max = maxi(active_max, lit)
					for i in world._trains.size():
						var at: Vector2 = world._trains[i].cars[0].global_position
						train_distance += at.distance_to(last_trains[i])
						last_trains[i] = at
					for i in world._cars.size():
						var at: Vector2 = world._cars[i].global_position
						car_distance += at.distance_to(last_cars[i])
						last_cars[i] = at
					subject_distance += subject.global_position.distance_to(last_subject)
					last_subject = subject.global_position
				assert(train_distance > 1 and car_distance > 1 and subject_distance > 1, "Lamp benchmark requires moving road and rail traffic and its selected subject")
				times.sort()
				var mean: float = times.reduce(func(a, b): return a + b, 0.0) / times.size()
				var result := {"variant": variant[0], "lamps": variant[1], "light_limit": variant[2], "view": camera_mode, "repeat": repeat + 1, "frames": times.size(), "mean_ms": mean, "fps": 1000.0 / mean, "p95_ms": times[ceili(times.size() * 0.95) - 1], "max_ms": times[-1], "draw_calls_mean": draws / times.size(), "primitives_mean": primitives / times.size(), "active_lights_mean": active / times.size(), "active_lights_max": active_max, "build_ms": lamps.get_meta("build_ms"), "train_distance": train_distance, "car_distance": car_distance, "subject_distance": subject_distance, "layout_sha256": experiment.get_meta("layout_sha256"), "viewport": [experiment.viewport_3d.size.x, experiment.viewport_3d.size.y], "video_memory_bytes": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)}
				result["cache_ms"] = lamps.static_light.build_ms if is_instance_valid(lamps.static_light) else 0.0
				result["cache_vertices"] = lamps.static_light.vertices if is_instance_valid(lamps.static_light) else 0
				result["cache_size"] = var_to_str(lamps.static_light.size) if is_instance_valid(lamps.static_light) else ""
				result["msaa"] = experiment.viewport_3d.msaa_3d
				results.append(result)
				if mobile_log:
					var compact := result.duplicate()
					for key in ["layout_sha256", "video_memory_bytes", "primitives_mean", "cache_size", "cache_vertices"]: compact.erase(key)
					compact["mode"] = camera_mode + "_" + variant[0] + "_" + str(repeat + 1)
					compact["profile"] = "lamps"
					for key in compact:
						if compact[key] is float: compact[key] = snappedf(compact[key], 0.001)
					print("BENCH_3D ", JSON.stringify(compact))
				else: print("LAMP_CASE ", JSON.stringify(result))
				var partial := FileAccess.open(destination.path_join("partial.json"), FileAccess.WRITE)
				partial.store_string(JSON.stringify(results, "\t"))
				partial.close()
				await dispose(experiment)
	if mobile_log:
		return {"fixture": fixture, "cases": results.size(), "clock": "realtime", "seconds": measure_seconds, "warmup_seconds": warmup_seconds, "gpu": RenderingServer.get_video_adapter_name(), "snapshot_sha256": JSON.stringify(snapshot).sha256_text(), "guard": false, "vsync": DisplayServer.window_get_vsync_mode(), "fps_cap": Engine.max_fps, "audio_muted": true, "results": results}
	return {"metadata": {"fixture": fixture, "clock": "realtime", "seconds": measure_seconds, "warmup_seconds": warmup_seconds, "repeats": repeats, "gpu": RenderingServer.get_video_adapter_name(), "cpu": OS.get_processor_name(), "renderer": renderer_description(), "snapshot_sha256": JSON.stringify(snapshot).sha256_text(), "vsync": DisplayServer.window_get_vsync_mode(), "fps_cap": Engine.max_fps, "msaa": "2x", "viewport": [1280, 720], "guard": false, "evening": true, "weather": "clear", "audio_muted": true}, "results": results}

func captures(snapshot: Dictionary) -> void:
	var records: Array = []
	for season in ["spring", "summer", "autumn", "winter"]:
		for camera_mode in (["overview", "cab", "driver"] if season == "summer" else ["overview"]):
			for variant in ([["live4", 80, 4], ["cached", 80, 0, "cached"], ["hybrid", 80, 4, "hybrid"]] if hybrid_cases else [["none", 0, 0], ["cheap", 80, 0], ["lit2", 80, 2], ["lit", 80, 4]]):
				var experiment = await prepare(snapshot, camera_mode, variant[1], variant[2], season, "clear", true, variant[3] if variant.size() > 3 else "")
				for i in 40:
					await get_tree().process_frame
					await RenderingServer.frame_post_draw
				var suffix: String = "" if camera_mode == "overview" else "-" + camera_mode
				var file: String = season + suffix + "-" + variant[0] + ".png"
				experiment.viewport_3d.get_texture().get_image().save_png(destination.path_join(file))
				records.append({"file": file, "season": season, "view": camera_mode, "variant": variant[0], "camera": var_to_str(experiment.view.camera.global_transform), "snapshot_sha256": JSON.stringify(snapshot).sha256_text(), "layout_sha256": experiment.get_meta("layout_sha256")})
				if variant[0] == "lit" and camera_mode == "overview":
					var map := preload("res://experiments/lamps/map_preview.gd").new()
					map.entries = experiment.get_meta("lamps").entries
					map.winter = season == "winter"
					map.z_index = 8
					experiment.world.add_child(map)
					experiment.set_mode(0)
					for i in 8:
						await get_tree().process_frame
						await RenderingServer.frame_post_draw
					experiment.get_viewport().get_texture().get_image().save_png(destination.path_join(season + "-map.png"))
				await dispose(experiment)
	var out := FileAccess.open(destination.path_join("captures.json"), FileAccess.WRITE)
	out.store_string(JSON.stringify(records, "\t"))
