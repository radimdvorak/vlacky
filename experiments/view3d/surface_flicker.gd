extends Node
## Water and field flicker check for the 3D overview, used by the Android benchmark
## (tablet_entry action "surface_flicker") and by tools/surface_flicker_runner.gd on PC.
## It builds the demo and, when a benchmark world is supplied, the large world, then:
##   - measures how many pixels move between two nearly equal zoom distances (pair) and
##     how speckled a flat surface is (speckle) inside the water or field rectangle,
##   - runs slow and fast zooms and records every picture-size change of the frame guard,
##   - captures the closest overview, a bridge, a far lake and the cab for visual review.
## Nothing is saved and the game's own world is untouched.
const Experiment := preload("res://experiments/view3d/experiment.gd")
const Store := preload("res://scripts/world_store.gd")
const View := preload("res://scripts/view3d/world_view.gd")

const ANDROID_WORLD := "/sdcard/Android/data/cz.vlacky.hra.benchmark/files/vlacky-benchmark-world.json"
## Saves PNGs and skips the long adb screenshot pauses when set (PC runs).
var out_dir := ""
## Where to read the supplied world on PC; on Android the benchmark path is used.
var world_path := ""
var include_demo := true
var include_large := true
var capture_wait := 4.0
var _results: Array = []
var _factors: Array = []
var _largest_water_distance := 0.0


func run() -> Dictionary:
	var supplied := _load_world()
	if include_demo: await _run_world("demo", {})
	if include_large and not supplied.is_empty(): await _run_world("large", supplied)
	var report := {
		"device": RenderingServer.get_video_adapter_name(),
		"os": OS.get_name(),
		"model": OS.get_model_name(),
		"renderer": RenderingServer.get_current_rendering_method() + "/" + RenderingServer.get_current_rendering_driver_name(),
		"profile": "surface_flicker",
		"largest_water_distance": _largest_water_distance,
		"supplied_world": not supplied.is_empty(),
		"results": _results,
		"factors": _factors}
	return report


func _load_world() -> Dictionary:
	var path := world_path
	if path.is_empty() and OS.get_name() == "Android": path = ANDROID_WORLD
	if path.is_empty() or not FileAccess.file_exists(path): return {}
	var loaded := Store.load_world(path)
	if loaded.status != "loaded":
		print("SURFACE_FAIL world ", path, " ", loaded.status)
		return {}
	print("SURFACE_LOAD ", path, " ", loaded.data.size())
	return loaded.data


func _run_world(label: String, snapshot: Dictionary) -> void:
	var experiment := Experiment.new()
	experiment.diagnostic_experiment = true
	experiment.render_profile = ""
	experiment.fixture_name = "demo"
	if not snapshot.is_empty(): experiment.initial_snapshot = snapshot
	get_tree().root.add_child(experiment)
	for i in 300:
		await get_tree().process_frame
		if experiment.ready_for_play: break
	if not experiment.ready_for_play:
		print("SURFACE_FAIL start ", label)
		experiment.queue_free()
		return
	var world = experiment.world
	var view = experiment.view
	world.set_simulation_paused(true)
	world._traffic.set_process(false)
	for train in world._trains: train.set_process(false)
	experiment.set_mode(1)
	while experiment.controller.preparing: await get_tree().process_frame
	while view.build_running: await get_tree().process_frame
	await get_tree().process_frame
	experiment._ui.visible = false
	world._toolbar.hide()
	experiment.controller._controls.visible = false
	view.model_lod.update(view.camera.get_viewport().size.y, true)
	await _settle(experiment)
	var state = experiment.state
	var lakes := _lake_targets(state.lakes)
	var fields := _field_targets(state)
	print("SURFACE_WORLD ", JSON.stringify({"world": label, "snapshot": snapshot.size(), "lakes": lakes.size(), "cells": state.landscape_cells.size(), "features": state.features.size(), "fields": fields.size(), "bounds": [view.bounds.size.x, view.bounds.size.y], "viewport": [view.camera.get_viewport().size.x, view.camera.get_viewport().size.y]}))
	var zoom_focus: Vector2 = lakes[0].center if not lakes.is_empty() else view.bounds.get_center()
	var stream_focus := _stream_focus(state)
	await _zoom_check(experiment, label, "lake_slow", zoom_focus, 150, 20.0, 150.0)
	await _zoom_check(experiment, label, "lake_fast", zoom_focus, 20, 20.0, 150.0)
	if stream_focus != Vector2.INF:
		await _zoom_check(experiment, label, "stream_slow", stream_focus, 150, 15.0, 150.0)
		await _zoom_check(experiment, label, "stream_fast", stream_focus, 20, 15.0, 150.0)
	if not fields.is_empty():
		await _zoom_check(experiment, label, "field_slow", fields[0].center, 150, 15.0, 150.0)
		await _zoom_check(experiment, label, "field_fast", fields[0].center, 20, 15.0, 150.0)
	if not lakes.is_empty():
		var lake: Dictionary = lakes[_largest_lake(lakes)]
		await _measure(experiment, label, {"name": "lake_closest", "focus": lake.center, "distance": 6.0, "yaw": 0.35, "target": lake.center, "radius": minf(lake.radius, 60.0), "capture": true, "note": "closest overview"})
		await _measure(experiment, label, {"name": "lake_near", "focus": lake.center, "distance": 16.0, "yaw": 0.35, "target": lake.center, "radius": minf(lake.radius, 160.0), "capture": false, "note": "near overview"})
		await _measure(experiment, label, {"name": "lake_mid", "focus": lake.center, "distance": 60.0, "yaw": 0.35, "target": lake.center, "radius": lake.radius, "capture": false, "note": "mid overview"})
		await _measure(experiment, label, {"name": "lake_far", "focus": lake.center, "distance": 150.0, "yaw": 0.35, "target": lake.center, "radius": lake.radius * 0.55, "capture": true, "note": "farthest zoom over the lake"})
		await _measure(experiment, label, {"name": "bridge", "focus": _bridge_focus(state, lake.center), "distance": 12.0, "yaw": 0.35, "target": _bridge_focus(state, lake.center), "radius": 90.0, "capture": true, "note": "water by a bridge"})
	if lakes.size() >= 2:
		var pair := _farthest_lakes(lakes)
		var one: Dictionary = pair[0]
		var two: Dictionary = pair[1]
		var away: Vector2 = (one.center - two.center).normalized()
		var yaw := atan2(away.x, away.y)
		await _measure(experiment, label, {"name": "lake_farthest", "focus": one.center, "distance": 150.0, "yaw": yaw, "target": two.center, "radius": two.radius * 0.55, "capture": true, "note": "second lake beyond the focus"})
		# The normal overview never gets beyond 150 units, but the large world can still
		# show the other lake behind the focus. A synthetic 300 units tests the depth
		# margin without claiming it is reachable in play.
		await _measure(experiment, label, {"name": "lake_300_diagnostic", "focus": one.center, "distance": 212.0, "yaw": yaw, "target": two.center, "radius": two.radius * 0.55, "capture": true, "note": "synthetic far zoom, water at about 300 units, not reachable in play"})
	if not fields.is_empty():
		var field: Dictionary = fields[0]
		await _measure(experiment, label, {"name": "field_mid", "focus": field.center, "distance": 60.0, "yaw": 0.35, "target": field.center, "radius": field.radius, "capture": false, "note": "field overview"})
		await _measure(experiment, label, {"name": "field_far", "focus": field.center, "distance": 150.0, "yaw": 0.35, "target": field.center, "radius": field.radius, "capture": false, "note": "field at the farthest zoom"})
	var vehicles = state.read_vehicles()
	if not vehicles.is_empty():
		experiment.set_mode(2)
		while experiment.controller.preparing: await get_tree().process_frame
		await get_tree().create_timer(0.5).timeout
		await _capture(experiment, label + "_cab")
		print("SURFACE_CAB ", JSON.stringify({"world": label, "near": experiment.view.camera.near, "factor": experiment.controller.current_render_factor(), "viewport": [experiment.view.camera.get_viewport().size.x, experiment.view.camera.get_viewport().size.y]}))
		experiment.set_mode(1)
		await _settle(experiment)
	experiment.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame


func _settle(experiment) -> void:
	var view = experiment.view
	view.model_lod.next_update = 0
	view.model_lod.update(view.camera.get_viewport().size.y, true)
	await get_tree().create_timer(0.35).timeout
	for i in 2: await get_tree().process_frame


func _apply_pose(experiment, pose: Dictionary) -> void:
	var controller = experiment.controller
	controller._focus = View.point(pose.focus)
	controller._distance = pose.distance
	controller._yaw = pose.yaw
	controller._update_camera(0)
	experiment.view.model_lod.next_update = 0
	experiment.view.model_lod.update(experiment.view.camera.get_viewport().size.y, true)


func _measure(experiment, world_label: String, pose: Dictionary) -> void:
	var view = experiment.view
	_apply_pose(experiment, pose)
	await _settle(experiment)
	var one := await _image(view)
	var area := _rect(view, pose.target, pose.radius)
	if area.size.x < 3 or area.size.y < 3:
		print("SURFACE_SKIP ", JSON.stringify({"name": pose.name, "world": world_label, "reason": "off screen"}))
		return
	_apply_pose(experiment, pose.merged({"distance": pose.distance + 0.35}, true))
	await _settle(experiment)
	var two := await _image(view)
	var pair := _pair_difference(one, two, area)
	_apply_pose(experiment, pose)
	await _settle(experiment)
	var busy := _speckle(one, area)
	var at: float = view.camera.position.distance_to(View.point(pose.target, 0.0))
	if str(pose.name).begins_with("lake"): _largest_water_distance = maxf(_largest_water_distance, at)
	var entry := {
		"world": world_label, "name": world_label + "_" + str(pose.name),
		"distance": pose.distance, "water_distance": at, "pair": pair, "speckle": busy,
		"rect": [area.position.x, area.position.y, area.size.x, area.size.y],
		"near": view.camera.near, "factor": experiment.controller.current_render_factor(),
		"viewport": [view.camera.get_viewport().size.x, view.camera.get_viewport().size.y],
		"note": pose.note}
	_results.append(entry)
	print("SURFACE_FLICKER ", JSON.stringify(entry))
	if pose.name in ["lake_far", "lake_farthest", "lake_300_diagnostic", "field_far"]:
		await _measure_old_near(experiment, world_label, pose, pair, busy)
	if pose.capture: await _capture(experiment, world_label + "_" + str(pose.name))


## Same pose with the pre-fix near plane, without changing geometry: a jump in pair or
## speckle here proves that the remaining motion is depth, not edges or aliasing.
func _measure_old_near(experiment, world_label: String, pose: Dictionary, pair: float, busy: float) -> void:
	var view = experiment.view
	experiment.set_process(false)
	_apply_pose(experiment, pose)
	view.camera.near = 0.05
	await _settle(experiment)
	var one := await _image(view)
	var area := _rect(view, pose.target, pose.radius)
	if area.size.x >= 3:
		_apply_pose(experiment, pose.merged({"distance": pose.distance + 0.35}, true))
		view.camera.near = 0.05
		await _settle(experiment)
		var two := await _image(view)
		var old_pair := _pair_difference(one, two, area)
		_apply_pose(experiment, pose)
		view.camera.near = 0.05
		await _settle(experiment)
		var old_busy := _speckle(one, area)
		print("SURFACE_AB ", JSON.stringify({"world": world_label, "name": world_label + "_" + str(pose.name), "distance": pose.distance, "pair": pair, "pair_old": old_pair, "speckle": busy, "speckle_old": old_busy, "near": 0.5, "near_old": 0.05}))
	experiment.set_process(true)
	_apply_pose(experiment, pose)
	await get_tree().process_frame


func _capture(experiment, name: String) -> void:
	if not out_dir.is_empty():
		var image := await _image(experiment.view)
		DirAccess.make_dir_recursive_absolute(out_dir)
		image.save_png(out_dir.path_join(name + ".png"))
		return
	print("MODEL_CAPTURE ", name)
	await get_tree().create_timer(capture_wait).timeout


func _image(view) -> Image:
	await RenderingServer.frame_post_draw
	return view.camera.get_viewport().get_texture().get_image()


func _zoom_check(experiment, world_label: String, name: String, focus: Vector2, frames: int, from: float, to: float) -> void:
	var controller = experiment.controller
	controller._focus = View.point(focus)
	controller._yaw = 0.35
	var last_factor := -1.0
	var last_size := Vector2i.ZERO
	var times: Array = []
	for i in frames:
		controller._distance = lerpf(from, to, float(i) / float(frames - 1))
		controller.note_motion()
		var started := Time.get_ticks_usec()
		await get_tree().process_frame
		times.append((Time.get_ticks_usec() - started) / 1000.0)
		var factor: float = controller.current_render_factor()
		var size: Vector2i = controller.viewport.size
		if not is_equal_approx(factor, last_factor) or size != last_size:
			var entry := {"world": world_label, "name": name, "phase": "moving", "frame": i, "factor": factor, "viewport": [size.x, size.y], "distance": controller._distance, "near": experiment.view.camera.near}
			_factors.append(entry)
			print("SURFACE_FACTOR ", JSON.stringify(entry))
			last_factor = factor
			last_size = size
	await get_tree().create_timer(1.3).timeout
	var factor: float = controller.current_render_factor()
	var size: Vector2i = controller.viewport.size
	var entry := {"world": world_label, "name": name, "phase": "still", "factor": factor, "viewport": [size.x, size.y], "distance": controller._distance}
	_factors.append(entry)
	print("SURFACE_FACTOR ", JSON.stringify(entry))
	times.sort()
	print("SURFACE_ZOOM ", JSON.stringify({"world": world_label, "name": name, "frames": times.size(), "mean_ms": _mean(times), "p95_ms": times[ceili(times.size() * 0.95) - 1], "max_ms": times[-1], "from": from, "to": to}))


static func _mean(values: Array) -> float:
	var total := 0.0
	for value in values: total += value
	return total / maxf(1.0, values.size())


static func _pair_difference(a: Image, b: Image, area: Rect2i, threshold := 10) -> float:
	var changed := 0
	var seen := 0
	var step := maxi(1, int(area.size.x / 80.0))
	for y in range(area.position.y, area.end.y, step):
		for x in range(area.position.x, area.end.x, step):
			var one := a.get_pixel(x, y)
			var two := b.get_pixel(x, y)
			var delta: float = maxf(maxf(absf(one.r - two.r), absf(one.g - two.g)), absf(one.b - two.b)) * 255.0
			seen += 1
			if delta > threshold: changed += 1
	return float(changed) / maxf(1, seen)


static func _speckle(image: Image, area: Rect2i, threshold := 10) -> float:
	var busy := 0
	var seen := 0
	var step := maxi(1, int(area.size.x / 80.0))
	for y in range(area.position.y, area.end.y, step):
		for x in range(area.position.x + 1, area.end.x - 1, step):
			var centre := image.get_pixel(x, y)
			var left := image.get_pixel(x - 1, y)
			var right := image.get_pixel(x + 1, y)
			var dl: float = maxf(maxf(absf(centre.r - left.r), absf(centre.g - left.g)), absf(centre.b - left.b)) * 255.0
			var dr: float = maxf(maxf(absf(centre.r - right.r), absf(centre.g - right.g)), absf(centre.b - right.b)) * 255.0
			seen += 1
			if dl > threshold and dr > threshold: busy += 1
	return float(busy) / maxf(1, seen)


static func _rect(view, centre: Vector2, radius: float) -> Rect2i:
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for i in 8:
		var angle := TAU * i / 8.0
		var point := centre + Vector2(cos(angle), sin(angle)) * radius
		var screen: Vector2 = view.camera.unproject_position(View.point(point, 0.0))
		low = low.min(screen)
		high = high.max(screen)
	var area := Rect2i(Vector2i(low.floor()), Vector2i((high - low).ceil()))
	return area.intersection(Rect2i(Vector2i.ZERO, view.camera.get_viewport().size))


static func _lake_targets(lakes: Array) -> Array:
	var found: Array = []
	for lake in lakes:
		if lake.size() < 3: continue
		var centre := Vector2.ZERO
		for point in lake: centre += point
		centre /= lake.size()
		var radius := 0.0
		for point in lake: radius = maxf(radius, point.distance_to(centre))
		found.append({"center": centre, "radius": radius * 1.15})
	return found


static func _largest_lake(lakes: Array) -> int:
	var best := 0
	for i in lakes.size():
		if lakes[i].radius > lakes[best].radius: best = i
	return best


## The two lakes farthest apart, so the second one can be seen behind the focus.
static func _farthest_lakes(lakes: Array) -> Array:
	var best := [lakes[0], lakes[1]]
	var best_distance := 0.0
	for i in lakes.size():
		for j in range(i + 1, lakes.size()):
			var distance: float = lakes[i].center.distance_to(lakes[j].center)
			if distance > best_distance:
				best_distance = distance
				best = [lakes[i], lakes[j]]
	return best


static func _field_targets(state) -> Array:
	var chunks := {}
	for cell in state.landscape_cells:
		if state.landscape_cells[cell] != "field": continue
		var chunk := Vector2i(floori(cell.x / 16.0), floori(cell.y / 16.0))
		chunks[chunk] = chunks.get(chunk, 0) + 1
	if chunks.is_empty(): return []
	var best: Vector2i = chunks.keys()[0]
	for chunk in chunks:
		if chunks[chunk] > chunks[best]: best = chunk
	var centre := (Vector2(best) + Vector2(0.5, 0.5)) * 16.0 * 48.0
	return [{"center": centre, "radius": 16.0 * 48.0 * 0.42}]


static func _stream_focus(state) -> Vector2:
	if state.stream_paths.is_empty(): return Vector2.INF
	var path: PackedVector2Array = state.stream_paths[0]
	if path.is_empty(): return Vector2.INF
	return path[path.size() / 2]
static func _bridge_focus(state, fallback: Vector2) -> Vector2:
	for feature in state.features:
		if feature.kind == "bridge" or feature.kind == "crossing": return feature.transform.origin
	return fallback