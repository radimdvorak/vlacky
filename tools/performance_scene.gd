extends Node
## Synthetic, repeatable camera benchmark; never opens or changes the saved world.
const Main := preload("res://scripts/main.gd")


class ProbeSaveJob extends "res://scripts/world_save_job.gd":
	## Records the result of every consumed save completion, so the
	## probe verdict retains a failed measured sample even when a
	## later save succeeds and resets world._last_save_error.
	var errors: Array = []

	func finish(wait := false) -> Dictionary:
		var result: Dictionary = super.finish(wait)
		if not result.is_empty(): errors.append(result.error)
		return result
@onready var root: Window = get_tree().root
var world
var samples := 32
var landscape_script := "optimized"
var _pre_draw_usec := 0


func _ready() -> void:
	# This is a separate benchmark process; never change device volume or game preferences.
	AudioServer.set_bus_mute(0, true)
	RenderingServer.frame_pre_draw.connect(func(): _pre_draw_usec = Time.get_ticks_usec())
	_run.call_deferred()


func _run() -> void:
	print("PROBE_START ", JSON.stringify({"os": OS.get_name(), "model": OS.get_model_name(), "audio_muted": AudioServer.is_bus_mute(0)}))
	if OS.get_name() != "Android": root.size = Vector2i(1280, 720)
	else: samples = 180
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	world = load("res://main.tscn").instantiate()
	world.persistence_enabled = false
	root.add_child(world)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--landscape-script="):
			var script_path := arg.trim_prefix("--landscape-script=")
			world._landscape.free()
			world._landscape = load(script_path).new()
			world._landscape.world = world
			if "model" in world._landscape: world._landscape.model = world.world_state
			world._landscape.z_index = -5
			world.add_child(world._landscape)
			world.draw.connect(world._landscape.queue_redraw)
			landscape_script = "baseline"
	world._set_appearance("light")
	await get_tree().process_frame
	await _measure("meadow", 1.0, false)
	for row in 4:
		var track := Main.Track.new()
		var curve := Curve2D.new()
		for i in 100: curve.add_point(Vector2(-300 + i * 40, row * 310 + 160 + sin(i * 0.13) * 95))
		track.use_curve(curve, false)
		world._track_layer.add_child(track)
		world._tracks.append(track)
	for y in range(-8, 37):
		for x in range(-8, 73): world._landscape.cells[Vector2i(x, y)] = "forest" if x < 24 else "field"
	world._refresh_station_stops()
	print("FIXTURE cells=", world._landscape.cells.size(), " tracks=", world._tracks.size(), " viewport=", root.get_visible_rect().size, " vsync=off persistence=off")
	await _measure("landscape_idle", 1.0, false)
	await _measure("landscape_pan", 1.0, true)
	await _measure("wide_idle", 0.4, false)
	await _measure("wide_pan", 0.4, true)
	if OS.get_name() == "Android" or "--extended" in OS.get_cmdline_user_args():
		var start := Time.get_ticks_usec()
		var generated: Dictionary = Main.WorldGenerator.generate(731)
		world._landscape.cells = generated.landscape
		world._landscape.generated = true
		world._streams.lakes = generated.lakes
		world._streams.replace(generated.streams)
		print("GENERATION_MS ", (Time.get_ticks_usec() - start) / 1000.0)
		await _measure("generated_pan", 0.4, true)
		_build_play_fixture()
		await _profile_draw_groups()
		await _profile_components()
		await _profile_switch_passage()
		await _measure("toys_idle", 0.4, false)
		# Diagnostic only: isolate periodic redraws of otherwise static toys.
		for feature in world._features: feature.set_process(false)
		for junction in world._switches: junction.set_process(false)
		await _measure("toys_without_periodic_redraw", 0.4, false)
		for feature in world._features: feature.set_process(true)
		for junction in world._switches: junction.set_process(true)
		for train in world._trains: train.set_stopped(false)
		for car in world._cars: car.stopped = false
		await _measure("vehicles_pan", 0.4, true)
		# Autosave writes solely to this disposable probe world's own file.
		world.save_path = "user://performance-world.json" if OS.get_name() == "Android" else OS.get_environment("TEMP").path_join("vlacky-performance-world-%d.json" % OS.get_process_id())
		world.language_settings_path = "user://language.cfg" if OS.get_name() == "Android" else OS.get_environment("TEMP").path_join("vlacky-performance-language-%d.cfg" % OS.get_process_id())
		world.persistence_enabled = true
		world._persistence_ready = true
		world._save_job = ProbeSaveJob.new()
		await _measure("vehicles_save", 0.4, false, true)
		await _await_probe_save()
		world.persistence_enabled = false
		await _profile_building()
		await _profile_cold_navigation()
		await _measure_fixtures()
	world.queue_free()
	await get_tree().process_frame
	await get_tree().create_timer(0.1).timeout
	print("PROBE_DONE")
	get_tree().quit()


func _build_play_fixture() -> void:
	for track in world._tracks.duplicate():
		world._place_train(track.curve.sample_baked(1000))
		for offset in [700.0, 2400.0]:
			var feature := Main.RailFeature.new()
			feature.kind = "tunnel"
			feature.world = world
			feature.attached_track = track
			feature.dock_offset = offset
			feature.transform = track.curve.sample_baked_with_rotation(offset)
			world.add_child(feature)
			world._features.append(feature)
		var at: Transform2D = track.curve.sample_baked_with_rotation(1800)
		var branch := Main.Track.new()
		var curve := Curve2D.new()
		curve.add_point(at.origin, Vector2.ZERO, at.x * 150)
		curve.add_point(at.origin + Vector2(400, -200), Vector2(-100, 0))
		branch.use_curve(curve, false)
		world._track_layer.add_child(branch)
		world._tracks.append(branch)
		world._create_junction({"track": track, "position": at.origin, "offset": 1800.0}, branch, 0.0, 1.0)
	world._place_train(world._tracks[0].curve.sample_baked(3000))
	world._roads.replace([world._roads.shape(PackedVector2Array([Vector2(-200, 1300), Vector2(3500, 1300), Vector2(3500, 1600), Vector2(-200, 1600), Vector2(-200, 1300)]))])
	for i in 32: world._place_car(Vector2(100 + i * 100, 1313))
	for car in world._cars: car.stopped = true
	world._refresh_station_stops()
	print("PLAY_FIXTURE ", JSON.stringify({"trains": world._trains.size(), "cars": world._cars.size(), "tunnels": world._features.size(), "switches": world._switches.size(), "cells": world._landscape.cells.size()}))


func _await_probe_save() -> void:
	# The autosave runs on a worker and the game reports its failure
	# only as a warning (_save_completed), so the probe awaits the
	# disposable save itself and requires every measured save to
	# have succeeded before it may report completion. Checking only
	# _last_save_error at the end is not enough: a later successful
	# save resets it, so each consumed completion is latched in the
	# recording save job instead (no waits inside measured frames).
	for i in 1800:
		world._poll_save_job()
		if not world._save_job.active(): break
		await get_tree().process_frame
	world._poll_save_job()
	if _probe_save_failed():
		push_error("Probe disposable save did not complete successfully (active=%s error=%s path=%s)" % [world._save_job.active(), error_string(world._last_save_error), world.save_path])


func _probe_save_failed() -> bool:
	if world._save_job.active() or world._last_save_error != OK or not FileAccess.file_exists(world.save_path): return true
	if world.has_method("_autosave_world") and world._save_job is ProbeSaveJob:
		var errors: Array = world._save_job.errors
		# _measure requests exactly two background saves.
		if errors.size() < 2: return true
		for error in errors:
			if error != OK: return true
	return false


func _measure(label: String, zoom: float, pan: bool, save := false, center := Vector2.ZERO) -> void:
	print("BENCH_BEGIN ", label)
	world._camera.position = center
	world._camera.zoom = Vector2.ONE * zoom
	world._camera.force_update_scroll()
	world.queue_redraw()
	for i in 8:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
	await _settle_terrain()
	if world._landscape.has_method("preparation_pending"):
		world._landscape.prepare_usec_max = 0
		world._landscape.prepared_cells = 0
	if label in ["toys_idle", "toys_without_periodic_redraw"] and world._trains.any(func(train): return not train.is_stopped()):
		push_error("Idle benchmark must not contain moving trains")
		return
	var times: Array[float] = []
	var updates: Array[float] = []
	var renders: Array[float] = []
	var calls: Array[float] = []
	var saves: Array[float] = []
	var slow_frames: Array = []
	var background: bool = save and world.has_method("_autosave_world")
	for i in samples:
		var start := Time.get_ticks_usec()
		if pan: world._pan_world(Vector2(-6, 0))
		if save and i in [0, samples / 2]:
			var saved := Time.get_ticks_usec()
			if background: world._autosave_world()
			else:
				var error: Error = world._save_world()
				if error != OK: push_error("Probe autosave failed: " + error_string(error))
			saves.append((Time.get_ticks_usec() - saved) / 1000.0)
		await get_tree().process_frame
		var process_signal := Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		var end := Time.get_ticks_usec()
		var elapsed := (end - start) / 1000.0
		times.append(elapsed)
		updates.append(maxf(0, (_pre_draw_usec - start) / 1000.0))
		renders.append(maxf(0, (end - _pre_draw_usec) / 1000.0))
		if elapsed > 100:
			var slow := {"case": label, "frame": i, "elapsed_ms": elapsed,
				"until_process_ms": (process_signal - start) / 1000.0,
				"process_to_draw_ms": (_pre_draw_usec - process_signal) / 1000.0,
				"render_phase_ms": (end - _pre_draw_usec) / 1000.0,
				"physics_frame": Engine.get_physics_frames(), "chunks": world._landscape._chunks.size(),
				"decorations": world._landscape._decor_cache.size(), "clearance_dirty": world._landscape._index_dirty,
				"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
				"objects": Performance.get_monitor(Performance.OBJECT_COUNT)}
			slow_frames.append(slow)
			print("SLOW_FRAME ", JSON.stringify(slow))
		calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	times.sort()
	var result := {"case": label, "renderer": landscape_script, "samples": samples, "frame_ms_mean": _mean(times), "frame_ms_p95": times[ceili(samples * 0.95) - 1], "frame_ms_max": times[-1], "frames_over_33ms": times.filter(func(ms): return ms > 33.34).size(), "draw_calls_mean": _mean(calls), "update_ms_mean": _mean(updates), "render_ms_mean": _mean(renders), "save_ms": saves, "background_save": background, "slow_frames": slow_frames}
	if world._landscape.has_method("preparation_pending"):
		result.merge({"terrain_prepare_ms_max": world._landscape.prepare_usec_max / 1000.0, "terrain_prepared_cells": world._landscape.prepared_cells, "terrain_pending": world._landscape.preparation_pending(), "terrain_visible_pending": world._landscape.preparation_pending(true)})
	print("BENCH ", JSON.stringify(result))


func _settle_terrain() -> void:
	# Compare fully populated scenes; the timed pan still includes cold incoming cells.
	if not world._landscape.has_method("preparation_pending"): return
	for i in 600:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		if not world._landscape.preparation_pending(): return
	push_error("Terrain preparation did not settle before measurement")


func _profile_components() -> void:
	# Fixed simulation time, identical initial poses and camera path on both builds.
	# Pause automatic Node processing so measured substeps cannot run a second time.
	world.process_mode = Node.PROCESS_MODE_DISABLED
	var before: Dictionary = Main.HistoryState.capture(world)
	var motions: Array = world._trains.map(func(train): return train.capture_motion())
	for train in world._trains: train.set_stopped(false)
	for car in world._cars: car.stopped = false
	world._camera.zoom = Vector2.ONE * 0.4
	world._camera.position = Vector2.ZERO
	world._camera.force_update_scroll()
	world.queue_redraw()
	var traffic: Array[float] = []
	await _settle_terrain()
	var trains: Array[float] = []
	var features: Array[float] = []
	var frames: Array[float] = []
	for i in 210:
		var frame := Time.get_ticks_usec()
		world._pan_world(Vector2(-6, 0))
		var start := Time.get_ticks_usec()
		world._traffic.step(1.0 / 60.0)
		if i >= 30: traffic.append((Time.get_ticks_usec() - start) / 1000.0)
		start = Time.get_ticks_usec()
		for train in world._trains: train._process(1.0 / 60.0)
		if i >= 30: trains.append((Time.get_ticks_usec() - start) / 1000.0)
		start = Time.get_ticks_usec()
		for feature in world._features: feature._process(1.0 / 60.0)
		world._smoke._process(1.0 / 60.0)
		if i >= 30: features.append((Time.get_ticks_usec() - start) / 1000.0)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		if i >= 30: frames.append((Time.get_ticks_usec() - frame) / 1000.0)
	frames.sort()
	print("PROFILE ", JSON.stringify({"case": "fixed_traffic", "samples": frames.size(), "frame_ms_mean": _mean(frames), "frame_ms_p95": frames[ceili(frames.size() * 0.95) - 1], "frame_ms_max": frames[-1], "traffic_ms_mean": _mean(traffic), "trains_ms_mean": _mean(trains), "features_ms_mean": _mean(features)}))
	var start := Time.get_ticks_usec()
	var data: Dictionary = Main.WorldStore.capture(world)
	var capture := (Time.get_ticks_usec() - start) / 1000.0
	start = Time.get_ticks_usec()
	var encoded: String = Main.WorldStore.encode(data)
	var encoding := (Time.get_ticks_usec() - start) / 1000.0
	start = Time.get_ticks_usec()
	var valid: bool = Main.WorldStore.validate(data)
	print("PROFILE ", JSON.stringify({"case": "save_parts", "capture_ms": capture, "encode_ms": encoding, "validate_ms": (Time.get_ticks_usec() - start) / 1000.0, "valid": valid, "bytes": encoded.length()}))
	_restore_profile_state(before, motions)


func _restore_profile_state(before: Dictionary, motions: Array) -> void:
	Main.HistoryState.apply(world, before)
	# Editing history deliberately preserves live train motion. A benchmark
	# must restore it explicitly, otherwise the supposedly idle case runs trains.
	for i in world._trains.size(): world._trains[i].restore_motion(motions[i])
	world._smoke._puffs.clear()
	world._smoke.queue_redraw()
	world.process_mode = Node.PROCESS_MODE_INHERIT


func _profile_switch_passage() -> void:
	# Reproduce four simultaneous graph transitions even when idle is truly idle.
	world.process_mode = Node.PROCESS_MODE_DISABLED
	var before: Dictionary = Main.HistoryState.capture(world)
	var motions: Array = world._trains.map(func(train): return train.capture_motion())
	var targets: Array = world._trains.slice(0, 4)
	for train in targets:
		train.park_at(1700)
		train.set_stopped(false)
		train._speed = Main.Train.MAX_SPEED
	world._camera.position = Vector2.ZERO
	world._camera.zoom = Vector2.ONE * 0.4
	world._camera.force_update_scroll()
	world.queue_redraw()
	var frames: Array[float] = []
	await _settle_terrain()
	var traversed: Dictionary = {}
	var worst_train_ms := 0.0
	for i in 240:
		var started := Time.get_ticks_usec()
		for train in targets:
			train._process(1.0 / 60.0)
			if not train._route_choices.is_empty(): traversed[train] = true
		var train_ms := (Time.get_ticks_usec() - started) / 1000.0
		for feature in world._features: feature._process(1.0 / 60.0)
		world._smoke._process(1.0 / 60.0)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var elapsed := (Time.get_ticks_usec() - started) / 1000.0
		if i >= 30:
			frames.append(elapsed)
			worst_train_ms = maxf(worst_train_ms, train_ms)
			if elapsed > 100: print("SLOW_FRAME ", JSON.stringify({"case": "switch_passage", "frame": i, "elapsed_ms": elapsed, "trains_ms": train_ms}))
	if traversed.size() != 4: push_error("Switch passage probe must traverse all four switches")
	frames.sort()
	print("PROFILE ", JSON.stringify({"case": "switch_passage", "samples": frames.size(), "transitions": traversed.size(), "frame_ms_mean": _mean(frames), "frame_ms_p95": frames[ceili(frames.size() * 0.95) - 1], "frame_ms_max": frames[-1], "trains_ms_max": worst_train_ms}))
	_restore_profile_state(before, motions)


func _mean(values: Array[float]) -> float:
	var total := 0.0
	for value in values: total += value
	return snappedf(total / values.size(), 0.01)


func _profile_draw_groups() -> void:
	world.process_mode = Node.PROCESS_MODE_DISABLED
	world._camera.position = Vector2.ZERO
	world._camera.zoom = Vector2.ONE * 0.4
	world._camera.force_update_scroll()
	world.queue_redraw()
	await _settle_terrain()
	var groups := {"all": [], "without_rail_bridges": world._streams.bridges, "without_roads": [world._roads], "without_water": [world._streams]}
	for label in groups:
		for node in groups[label]: node.hide()
		for i in 8:
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
		var frames: Array[float] = []
		var calls: Array[float] = []
		for i in 32:
			var start := Time.get_ticks_usec()
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			frames.append((Time.get_ticks_usec() - start) / 1000.0)
			calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		print("PROFILE ", JSON.stringify({"case": "draw_" + label, "samples": 32, "frame_ms_mean": _mean(frames), "draw_calls_mean": _mean(calls), "rail_bridges": world._streams.bridges.size(), "road_bridges": world._roads.bridges.size()}))
		for node in groups[label]: node.show()
	world.process_mode = Node.PROCESS_MODE_INHERIT


func _profile_building() -> void:
	world.process_mode = Node.PROCESS_MODE_DISABLED
	for kind in ["road", "stream"]:
		var updates: Array[float] = []
		for i in 12:
			var points := PackedVector2Array([Vector2(900, -100), Vector2(950 + i * 8, 1800)])
			var start := Time.get_ticks_usec()
			if kind == "road": world._roads.set_preview([points])
			else: world._streams.set_preview(points)
			updates.append((Time.get_ticks_usec() - start) / 1000.0)
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
		if kind == "road": world._roads.set_preview([])
		else: world._streams.set_preview(PackedVector2Array())
		updates.sort()
		print("PROFILE ", JSON.stringify({"case": "preview_" + kind, "samples": updates.size(), "update_ms_mean": _mean(updates), "update_ms_p95": updates[-1], "update_ms_max": updates[-1]}))
	world.process_mode = Node.PROCESS_MODE_INHERIT


func _profile_cold_navigation() -> void:
	# Assets/engine are warm, but this world's nodes and terrain caches are new.
	var encoded: String = Main.WorldStore.encode(Main.WorldStore.capture(world))
	world.process_mode = Node.PROCESS_MODE_DISABLED
	world.hide()
	var start := Time.get_ticks_usec()
	var data: Dictionary = JSON.parse_string(encoded)
	if not Main.WorldStore.validate(data):
		push_error("Invalid cold restore fixture")
		return
	var cold = load("res://main.tscn").instantiate()
	cold.persistence_enabled = false
	root.add_child(cold)
	Main.WorldStore.restore(cold, data)
	cold.process_mode = Node.PROCESS_MODE_DISABLED
	cold._camera.position = Vector2.ZERO
	cold._camera.zoom = Vector2.ONE * 0.4
	cold._camera.make_current()
	cold._camera.force_update_scroll()
	cold.queue_redraw()
	var restore_ms := (Time.get_ticks_usec() - start) / 1000.0
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var first_frame_ms := (Time.get_ticks_usec() - start) / 1000.0
	var pending_frames := 0
	for i in 600:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		if not cold._landscape.preparation_pending(true): break
		pending_frames += 1
	print("PROFILE ", JSON.stringify({"case": "cold_world_restore", "restore_ms": restore_ms, "first_frame_ms": first_frame_ms, "visible_ready_ms": (Time.get_ticks_usec() - start) / 1000.0, "pending_frames": pending_frames}))
	var frames: Array[float] = []
	pending_frames = 0
	for i in 180:
		start = Time.get_ticks_usec()
		var phase := i % 120
		cold._camera.position = Vector2((phase if phase < 60 else 120 - phase) * 80, sin(i * 0.05) * 500)
		cold._camera.zoom = Vector2.ONE * [0.4, 1.0, 0.25][i / 60]
		cold._camera.force_update_scroll()
		cold.queue_redraw()
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		frames.append((Time.get_ticks_usec() - start) / 1000.0)
		if cold._landscape.preparation_pending(true): pending_frames += 1
	start = Time.get_ticks_usec()
	for i in 600:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		if not cold._landscape.preparation_pending(true): break
	frames.sort()
	print("PROFILE ", JSON.stringify({"case": "fast_navigation", "samples": frames.size(), "zoom_values": [0.4, 1.0, 0.25], "world_units_per_frame": 80, "frame_ms_mean": _mean(frames), "frame_ms_p95": frames[170], "frame_ms_max": frames[-1], "visible_pending_frames": pending_frames, "settle_ms": (Time.get_ticks_usec() - start) / 1000.0, "visible_pending_at_end": cold._landscape.preparation_pending(true), "chunks": cold._landscape._chunks.size()}))
	cold.queue_free()
	await get_tree().process_frame
	world.show()
	world._camera.make_current()
	world.process_mode = Node.PROCESS_MODE_INHERIT


func _measure_fixtures() -> void:
	# The larger worlds shared with the 3D benchmark, in the ordinary 2D game
	# with traffic running in real time and the whole world in view.
	for kind in ["regular", "stress"]:
		world.queue_free()
		await get_tree().process_frame
		world = load("res://main.tscn").instantiate()
		world.persistence_enabled = false
		world.record_object_history = false
		root.add_child(world)
		await get_tree().process_frame
		await get_tree().process_frame
		# The Android probe package carries the fixture beside this script.
		var fixture_path := "res://tools/simulation_fixture.gd" if ResourceLoader.exists("res://tools/simulation_fixture.gd") else "res://simulation_fixture.gd"
		load(fixture_path).populate(world, kind)
		world._set_appearance("light")
		# The camera anchors at its top-left corner. "wide" fits the whole
		# 2496 x 1728 world on screen; "near" is a village at 100 %.
		var screen := root.get_visible_rect().size
		var fit := minf(screen.x / 2600.0, screen.y / 1830.0)
		await _measure("fixture_" + kind + "_wide", fit, false, false, Vector2(1248, 864) - screen / fit * 0.5)
		await _measure("fixture_" + kind + "_near", 1.0, false, false, Vector2(900, 600) - screen * 0.5)
	await _measure_lake_transit()


func _curved_lake(origin: Vector2) -> PackedVector2Array:
	# Kidney-shaped lake (~32 vertices): opposite piers cannot see each other in a
	# straight line, exercising LakeNavigation's triangle graph and path shortening.
	var outer := [
		Vector2(0, 120), Vector2(30, 50), Vector2(100, 10), Vector2(210, 0),
		Vector2(340, 15), Vector2(450, 5), Vector2(540, 40), Vector2(590, 110),
		Vector2(600, 210), Vector2(570, 310), Vector2(500, 370), Vector2(400, 385),
		Vector2(320, 350), Vector2(290, 260), Vector2(260, 200), Vector2(210, 210),
		Vector2(185, 290), Vector2(140, 365), Vector2(60, 370), Vector2(10, 300),
		Vector2(-10, 210),
	]
	var pts := PackedVector2Array()
	for i in outer.size():
		var a: Vector2 = origin + outer[i]
		var b: Vector2 = origin + outer[(i + 1) % outer.size()]
		pts.append(a)
		pts.append(a.lerp(b, 0.5))
	return pts


func _measure_lake_transit() -> void:
	world.queue_free()
	await get_tree().process_frame
	world = load("res://main.tscn").instantiate()
	world.persistence_enabled = false
	world.record_object_history = false
	root.add_child(world)
	await get_tree().process_frame
	await get_tree().process_frame
	world._set_appearance("light")
	world._streams.lakes = [_curved_lake(Vector2(160, 120)), _curved_lake(Vector2(880, 120))]
	world._streams.refresh()
	var track := Main.Track.new()
	var curve := Curve2D.new()
	for i in 24: curve.add_point(Vector2(100 + i * 65, 710 + sin(i * 0.35) * 35))
	track.use_curve(curve, false)
	world._track_layer.add_child(track)
	world._tracks.append(track)
	world._roads.replace([PackedVector2Array([Vector2(120, 620), Vector2(1500, 620)])])
	world._refresh_station_stops()
	# Two piers on opposite lobes of each curved lake.
	for pos in [Vector2(165, 340), Vector2(745, 320), Vector2(885, 340), Vector2(1465, 320)]:
		world._select_tool(Main.Toolbar.Action.PIER)
		world._begin_feature(pos)
		world._finish_feature()
	# One autonomous sailing boat per lake.
	for pos in [Vector2(420, 190), Vector2(1140, 190)]:
		world._select_tool(Main.Toolbar.Action.BOAT)
		world._place_boat(pos)
	# Two bus stops, a bus, a playground connected by a walkway to the far stop.
	for placement in [
		[Main.Toolbar.Action.BUS_STOP, Vector2(420, 580)],
		[Main.Toolbar.Action.BUS_STOP, Vector2(1260, 580)],
		[Main.Toolbar.Action.PLAYGROUND, Vector2(1380, 920)],
	]:
		world._select_tool(placement[0])
		world._begin_feature(placement[1])
		world._finish_feature()
	world._select_tool(Main.Toolbar.Action.BUS)
	world._place_car(Vector2(700, 633))
	for car in world._cars:
		if car.kind == "bus": car.stopped = false
	var stops: Array = world._features.filter(func(f): return f.kind == "bus_stop")
	var parks: Array = world._features.filter(func(f): return f.kind == "playground")
	if stops.size() >= 2 and not parks.is_empty():
		var s1_pt: Vector2 = stops[1].to_global(stops[1].helper_spots()[0])
		# Reach the playground gate from outside its fence: the
		# fence-aware planner credits a transit goal only when the
		# hub's fence area holds a node with a clear last link, and
		# a path drawn straight into the yard crosses the far fence
		# outside the gate opening, which splits the areas and plans
		# no journey. Routing west and south around the yard and in
		# through the gate is the route a real entrance footpath takes.
		var park_pt: Vector2 = world._walks._yard_gate(parks[0]) + Vector2(0, 115)
		world._walkways.paths.append(PackedVector2Array([s1_pt + Vector2(0, 10), park_pt + Vector2(-330, 0), park_pt, park_pt + Vector2(0, -115)]))
		world._walkways.refresh()
	world._refresh_station_stops()
	if stops.size() >= 2:
		var spots: Array = stops[0].helper_spots()
		for i in 4:
			var person := Main.Cargo.new()
			person.character_kind = "person"
			stops[0].add_child(person)
			person.place(stops[0], spots[i % spots.size()], false)
			person.journey_wish = "playground"
			person.arrived = false
			world._cargo.append(person)
	world._refresh_wishes()
	var piers: Array = world.sailing_piers()
	var transit_figures: int = world._cargo.filter(func(c): return not c.journey_wish.is_empty() and c.wish.begins_with("bus")).size()
	if piers.size() < 4 or transit_figures < 4:
		push_error("Lake transit fixture incomplete: piers=%d boats=%d stops=%d parks=%d cars=%d transit=%d" % [piers.size(), world._boats.size(), stops.size(), parks.size(), world._cars.size(), transit_figures])
	# Direct CPU timing of _refresh_wishes() (runs every 0.4 s during normal play).
	var wish_times: Array[float] = []
	for i in 10:
		var start := Time.get_ticks_usec()
		world._refresh_wishes()
		wish_times.append((Time.get_ticks_usec() - start) / 1000.0)
	wish_times.sort()
	print("PROFILE ", JSON.stringify({
		"case": "lake_transit_wishes",
		"samples": wish_times.size(),
		"wish_ms_mean": _mean(wish_times),
		"wish_ms_p95": wish_times[ceili(wish_times.size() * 0.95) - 1],
		"wish_ms_max": wish_times[-1],
		"sailing_piers": piers.size(),
		"boats": world._boats.size(),
		"transit_figures": transit_figures,
	}))
	var screen := root.get_visible_rect().size
	await _measure("lake_transit", 1.0, false, false, Vector2(820, 440) - screen * 0.5)
