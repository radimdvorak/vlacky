extends SceneTree
## Real game pictures of the tree trunk styles (Scenery.trunk_style 0 box, 1 low-poly,
## 2 low-poly with painted bark): the same cameras, light and trees in summer, autumn,
## winter and at dusk: one tree close up, the cab of a train, the view of a car,
## near and far overview, a dense forest. Prints the number of trunk instances and the
## triangles per trunk. Needs a window (not --headless).
##   godot --path . --script res://tools/trunk_capture.gd -- --fixture=regular --out=C:/temp/trunk
const Experiment := preload("res://experiments/view3d/experiment.gd")
const Scenery := preload("res://scripts/view3d/scenery.gd")

var _out := ""


func _initialize() -> void:
	_run.call_deferred()


func _shot(name: String) -> void:
	await create_timer(0.5).timeout
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(name + ".png"))


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): _out = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(_out)
	var experiment := Experiment.new()
	root.add_child(experiment)
	for i in 80:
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
	var focus := Vector2.ZERO
	var count := 0
	for cell in geometry.landscape:
		if geometry.landscape[cell] == "forest":
			focus += (Vector2(cell) + Vector2(0.5, 0.5)) * 48.0
			count += 1
	focus /= maxf(1.0, count)
	var height := root.get_visible_rect().size.y
	var car_index := -1
	for i in experiment._catalog.size():
		if experiment._catalog[i].kind == "car" and car_index < 0: car_index = i
	# Where to look: trunks standing 1 to 2.5 units from a track or a road, found once.
	view.options.trunk_style = 1
	view.scenery._meshes.erase("trunk1")
	view.rebuild(world.world_state)
	await create_timer(1.5).timeout
	var painted_mesh: Mesh = view.scenery._mesh("trunk")
	var trunk_points: Array = []
	for node in view.static_root.find_children("*", "MultiMeshInstance3D", true, false):
		if node.multimesh != null and node.multimesh.mesh == painted_mesh:
			for i in node.multimesh.instance_count: trunk_points.append(node.multimesh.get_instance_transform(i).origin)
	var curves: Array = []
	for track in world._tracks:
		var line := PackedVector3Array()
		for i in range(0, int(track.curve.get_baked_length()), 25): line.append(view.point(track.to_global(track.curve.sample_baked(float(i)))))
		curves.append(["rail", line])
	for id in view.infrastructure.road_curves.size():
		var road: Curve2D = view.infrastructure.road_curves[id]
		var line := PackedVector3Array()
		for i in range(0, int(road.get_baked_length()), 25): line.append(view.point(road.sample_baked(float(i))))
		curves.append(["road", line])
	var spots: Dictionary = {"rail": [], "road": []}
	for curve in curves:
		var line: PackedVector3Array = curve[1]
		for point in trunk_points:
			var best := INF
			var at := 0
			for i in line.size():
				var d := Vector2(line[i].x - point.x, line[i].z - point.z).length()
				if d < best:
					best = d
					at = i
			if best > 1.0 and best < 2.4 and at > 2 and at < line.size() - 2:
				var ahead := Vector2(line[at + 1].x - line[at - 1].x, line[at + 1].z - line[at - 1].z).normalized()
				spots[curve[0]].append([point, line[at], ahead])
	for kind in spots:
		var picked: Array = []
		for spot in spots[kind]:
			var apart := true
			for other in picked: apart = apart and Vector2(spot[0].x - other[0].x, spot[0].z - other[0].z).length() > 8.0
			if apart: picked.append(spot)
			if picked.size() >= 3: break
		spots[kind] = picked
	print("SPOTS rail=%d road=%d trunks=%d" % [spots.rail.size(), spots.road.size(), trunk_points.size()])
	var free := Camera3D.new()
	free.fov = 62.0
	free.near = 0.05
	free.far = 250.0
	view.add_child(free)
	for style in [0, 1, 2]:
		view.options.trunk_style = style
		view.scenery._meshes.erase("trunk")
		view.scenery._meshes.erase("trunk1")
		view.scenery._meshes.erase("trunk2")
		view.rebuild(world.world_state)
		await create_timer(1.5).timeout
		var trunk_mesh: Mesh = view.scenery._mesh("trunk")
		var instances := 0
		var tree_positions: Array = []
		for node in view.static_root.find_children("*", "MultiMeshInstance3D", true, false):
			if node.multimesh != null and node.multimesh.mesh == trunk_mesh:
				instances += node.multimesh.instance_count
				if tree_positions.size() < 40:
					for i in mini(3, node.multimesh.instance_count): tree_positions.append(node.multimesh.get_instance_transform(i).origin)
		var tris := 0
		for s in trunk_mesh.get_surface_count(): tris += trunk_mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX].size() / 3
		print("TRUNK style=%d instances=%d triangles_per_trunk=%d aabb=%s" % [style, instances, tris, trunk_mesh.get_aabb()])
		var tag := "t%d" % style
		for state in [["summer", "summer", false], ["autumn", "autumn", false], ["winter", "winter", false], ["dusk", "summer", true]]:
			world._set_season(state[1])
			world._set_evening(state[2])
			view.sync()
			await create_timer(1.2).timeout
			experiment.set_mode(1)
			var spot_i := 0
			free.current = false
			view.camera.make_current()
			for pose in [["near", 9.0, 0.35], ["far", 24.0, 0.35], ["dense", 6.0, 1.2]]:
				experiment.controller._focus = Experiment.View.point(focus + (Vector2(120, 0) if pose[0] == "dense" else Vector2.ZERO))
				experiment.controller._distance = pose[1]
				experiment.controller._yaw = pose[2]
				experiment.controller._update_camera(0)
				view.model_lod.update(height, true)
				await _shot("%s_%s_%s" % [tag, state[0], pose[0]])
			experiment.set_mode(1)
			var shots: Array = []
			for k in spots.rail.size(): shots.append(["cab%d" % k, spots.rail[k], 0.78, 5.0, 0.35])
			for k in spots.road.size(): shots.append(["car%d" % k, spots.road[k], 0.42, 4.0, 0.25])
			if not spots.rail.is_empty():
				shots.append(["detail", spots.rail[0], 0.3, 1.5, 0.35])
				shots.append(["macro", spots.rail[0], 0.16, 0.55, 0.16])
			for shot in shots:
				var spot: Array = shot[1]
				var side := Vector3(-spot[2].y, 0, spot[2].x)
				var eye: Vector3 = spot[1] - Vector3(spot[2].x, 0, spot[2].y) * shot[3] + Vector3(0, shot[2], 0)
				if shot[0] in ["detail", "macro"]: eye = spot[0] + side * shot[3] * signf(side.dot(spot[1] - spot[0]) * -1.0 + 0.001) + Vector3(0, shot[2], 0) - Vector3(spot[2].x, 0, spot[2].y) * 0.3
				free.global_position = eye
				free.look_at(spot[0] + Vector3(0, shot[4], 0), Vector3.UP)
				free.make_current()
				view.model_lod.update(height, true)
				await _shot("%s_%s_%s" % [tag, state[0], shot[0]])
			view.camera.make_current()
	quit()
