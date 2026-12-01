extends SceneTree
## Real game pictures of the railside styles (Railside.style 0 = the current look, 1 = A calm,
## 2 = B richer), in 3D and on the 2D map, with the same cameras, light and season. Overview,
## close view beside the tracks, cab and low view, a second place with a bend, and the 2D map
## wide and close. Needs a window.
##   godot --path . --script res://tools/railside_capture.gd -- --fixture=regular --out=C:/temp/railside [--seasons=summer,spring,autumn,winter]
const Experiment := preload("res://experiments/view3d/experiment.gd")
const Railside := preload("res://scripts/railside.gd")
const RailsideBuilder := preload("res://scripts/railside_builder.gd")

var _out := ""
var _seasons := ["summer", "spring", "autumn", "winter"]


func _initialize() -> void:
	_run.call_deferred()


func _shot(name: String) -> void:
	await create_timer(0.4).timeout
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(name + ".png"))


## A point on the longest track at a share of its length, and the direction there.
func _along(geometry, share: float) -> Array:
	var best = null
	for track in geometry.tracks:
		if best == null or track.length() > best.length(): best = track
	var at: Transform2D = best.sample(best.length() * share)
	return [at.origin, at.get_rotation()]


## The calmest stretches of track: where the richest style finds room for the most
## decorations, so the pictures show the verge and not a crossing.
func _quiet_places(view, geometry, count: int) -> Array:
	var before: int = Railside.style
	Railside.style = 2
	var items: Array = RailsideBuilder.build_for(geometry, "summer")
	Railside.style = before
	var cells: Dictionary = {}
	for item in items:
		var cell := Vector2i((item[Railside.AT] / 60.0).floor())
		if not cells.has(cell): cells[cell] = []
		cells[cell].append(item[Railside.AT])
	var ranked: Array = cells.keys()
	ranked.sort_custom(func(a, b): return cells[a].size() > cells[b].size())
	var picked: Array = []
	for cell in ranked:
		var centre := Vector2.ZERO
		for point in cells[cell]: centre += point
		centre /= cells[cell].size()
		if picked.all(func(other): return other.distance_to(centre) > 220.0): picked.append(centre)
		if picked.size() >= count: break
	return picked


## Places that show what the calm style must handle: the sharpest bend on the ground, a switch
## and the ramp of a bridge. Each is [position, yaw], or empty when the world has none.
func _special_places(view, geometry) -> Dictionary:
	var places := {}
	var sharpest := 0.0
	for track in geometry.tracks:
		var length: float = track.length()
		var offset := 40.0
		while offset < length - 40.0:
			var before: Vector2 = track.sample(offset - 12.0).origin
			var here: Vector2 = track.sample(offset).origin
			var after: Vector2 = track.sample(offset + 12.0).origin
			var bend := absf((here - before).angle_to(after - here))
			if bend > sharpest and view.infrastructure.rail_height(track.id, offset) < 0.01:
				sharpest = bend
				places["bend"] = [here, track.sample(offset).get_rotation() + 0.8]
			offset += 12.0
	if not geometry.switches.is_empty(): places["switch"] = [geometry.switches[0].position, 0.7]
	for feature in geometry.features:
		if feature.kind != "bridge": continue
		for track in geometry.tracks:
			if track.id != feature.track_id: continue
			var ramp: float = maxf(feature.offset - feature.half_length - 110.0, 20.0)
			var at: Transform2D = track.sample(ramp)
			places["bridge"] = [at.origin, at.get_rotation() + 1.0]
			break
		if places.has("bridge"): break
	return places


func _stats(view) -> Dictionary:
	var pebbles := 0
	var blades := 0
	var blooms := 0
	for node in view.static_root.find_children("*", "MultiMeshInstance3D", true, false):
		if node.multimesh == null: continue
		var kind: String = node.get_meta("scenery_kind", "")
		var count: int = node.multimesh.instance_count
		if node.multimesh.mesh == view.scenery._mesh("pebble"): pebbles += count
	return {"railside_items": view.scenery.railside_count, "pebble_instances": pebbles,
		"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"primitives": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)}


func _map_pose(world, focus: Vector2, zoom: float) -> void:
	var size: Vector2 = world.get_viewport_rect().size
	world._camera.zoom = Vector2.ONE * zoom
	world._camera.force_update_scroll()
	world._camera.position = focus - size * 0.5 / zoom
	world._camera.force_update_scroll()
	world._landscape.queue_redraw()
	world.queue_redraw()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): _out = arg.trim_prefix("--out=")
		if arg.begins_with("--seasons="): _seasons = arg.trim_prefix("--seasons=").split(",")
	DirAccess.make_dir_recursive_absolute(_out)
	var experiment := Experiment.new()
	root.add_child(experiment)
	for i in 120:
		await process_frame
		if experiment.ready_for_play: break
	var world = experiment.world
	var view = experiment.view
	world._traffic.set_process(false)
	for train in world._trains: train.set_process(false)
	world.set_simulation_paused(true)
	view.painted_shadows = true
	view.model_lod_enabled = true
	var geometry = view.scenery.geometry
	var first := _along(geometry, 0.18)
	var second := _along(geometry, 0.62)
	var third := _along(geometry, 0.85)
	var quiet := _quiet_places(view, geometry, 3)
	while quiet.size() < 3: quiet.append(first[0])
	var special := _special_places(view, geometry)
	var views := [["high", quiet[0], 30.0, 0.35], ["near", quiet[0], 5.5, 0.9], ["close", quiet[0], 3.4, 2.2], ["wide", quiet[1], 8.0, 0.6], ["other", quiet[2], 5.5, -0.8]]
	for key in special: views.append([key, special[key][0], 7.0 if key != "bridge" else 11.0, special[key][1]])
	print("RAILSIDE_PLACES %s" % [special.keys()])
	for style in [0, 2, 3]:
		Railside.style = style
		var tag := "s%d" % style
		for season in _seasons:
			world._set_season(season)
			await process_frame
			await process_frame
			while view.build_running: await process_frame
			var started := Time.get_ticks_usec()
			view.rebuild(world.world_state)
			while view.build_running: await process_frame
			if season == "summer": print("RAILSIDE_BUILD %s world_build_ms=%.0f" % [tag, (Time.get_ticks_usec() - started) / 1000.0])
			await create_timer(1.0).timeout
			experiment.set_mode(1)
			var wanted: Array = ["near", "wide", "bend", "switch"] if season == "spring" else (["near", "bridge"] if season == "autumn" else (["near", "close", "bend"] if season == "winter" else []))
			var chosen: Array = views.filter(func(v): return season == "summer" or wanted.has(v[0]))
			for v in chosen:
				experiment.controller._focus = Experiment.View.point(v[1])
				experiment.controller._distance = v[2]
				experiment.controller._yaw = v[3]
				experiment.controller._update_camera(0)
				view.model_lod.update(root.get_visible_rect().size.y, true)
				await _shot("%s_%s_%s" % [tag, season, v[0]])
				if season == "summer": print("RAILSIDE %s %s %s" % [tag, v[0], _stats(view)])
			if season == "summer":
				# The cab, parked on a stretch where the verge has room (the nearest train).
				for k in 2:
					var best_train = null
					var best_offset := 0.0
					var best_distance := INF
					for train in world._trains:
						var local: Vector2 = train.track.to_local(quiet[k])
						var offset: float = train.track.curve.get_closest_offset(local)
						var distance: float = train.track.curve.sample_baked(offset).distance_to(local)
						if distance < best_distance:
							best_distance = distance
							best_train = train
							best_offset = offset
					if best_train == null or best_distance > 140.0: continue
					experiment.select_train(world._trains.find(best_train))
					experiment.set_mode(2)
					best_train.park_at(best_offset - 8.0)
					await process_frame
					experiment._process(0.0)
					await _shot("%s_summer_cab%d" % [tag, k])
			experiment.set_mode(0)
			world._landscape._railside_dirty = true
			if season == "summer":
				var map_started := Time.get_ticks_usec()
				world._landscape._build_railside()
				var map_items := 0
				for cell in world._landscape._railside_items: map_items += world._landscape._railside_items[cell].size()
				print("RAILSIDE_MAP %s items=%d build_ms=%.1f" % [tag, map_items, (Time.get_ticks_usec() - map_started) / 1000.0])
			var poses: Array = [["map_wide", quiet[0], 0.45], ["map_near", quiet[0], 1.6], ["map_other", quiet[2], 1.6]]
			if special.has("bend"): poses.append(["map_bend", special.bend[0], 1.6])
			if special.has("switch"): poses.append(["map_switch", special.switch[0], 1.6])
			if special.has("bridge"): poses.append(["map_bridge", special.bridge[0], 1.2])
			for pose in poses:
				if season == "autumn" and pose[0] != "map_near": continue
				if season == "winter" and not pose[0] in ["map_near", "map_other"]: continue
				if season == "spring" and not pose[0] in ["map_near", "map_bend", "map_switch"]: continue
				_map_pose(world, pose[1], pose[2])
				await _shot("%s_%s_%s" % [tag, season, pose[0]])
	quit()
