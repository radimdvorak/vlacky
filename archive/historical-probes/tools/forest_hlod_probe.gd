extends SceneTree
## Far-forest A/B on a saved world: the current far thinning, a merged low-poly canopy
## (far HLOD) for distant groves, and both together. Prints counts, draw calls and
## triangles, checks that a zoom switches groves gradually, and saves pictures of wide,
## medium, near and cab views in all seasons. Needs a window.
##   godot --path . --script res://tools/forest_hlod_probe.gd -- --world=<world.json> --out=C:/temp/hlod
const Experiment := preload("res://experiments/view3d/experiment.gd")
const Scenery := preload("res://scripts/view3d/scenery.gd")
const ModelLOD := preload("res://scripts/view3d/model_lod.gd")

var _out := ""
var _distance := 55.0
var _world_path := ""
var _seasons := ["summer", "spring", "autumn", "winter"]
var _variants: PackedStringArray = []
var _neighbors: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _shot(name: String) -> void:
	await create_timer(0.35).timeout
	for i in 2: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(name + ".png"))


func _stats(view) -> Dictionary:
	var instances := 0
	var trees := 0
	var hlod_nodes := 0
	var hlod_triangles := 0
	for node in view.static_root.find_children("*", "MultiMeshInstance3D", true, false):
		if not node.visible: continue
		var kind: String = node.get_meta("scenery_kind", "")
		var count: int = node.multimesh.visible_instance_count if node.multimesh.visible_instance_count >= 0 else node.multimesh.instance_count
		if count <= 0: continue
		instances += 1
		if kind in ["crown", "cone", "trunk", "shrub"]: trees += count
	for node in view.static_root.find_children("*", "MeshInstance3D", true, false):
		if not node.visible or not node.get_meta("forest_hlod", false): continue
		hlod_nodes += 1
		hlod_triangles += node.mesh.get_faces().size() / 3
	return {
		"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"primitives": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		"multimesh_nodes": instances, "trees": trees,
		"hlod_nodes": hlod_nodes, "hlod_triangles": hlod_triangles}


func _settle_lod(view) -> void:
	view.model_lod.next_update = 0
	view.model_lod.update(root.get_visible_rect().size.y, true)
	while view.model_lod._cursor != 0:
		view.model_lod.update(root.get_visible_rect().size.y, false)


## Trees by the flags the far thinning and the small-tree canopy use. At a far distance
## the thinning shows every tree except `thin`; the canopy hides every `inner` tree and
## redraws only `rep` of them as small trees.
func _classification(view) -> Dictionary:
	var counts := {"trees": 0, "perimeter": 0, "inner": 0, "inner_rep": 0, "thin": 0,
		"real_to_small": 0, "real_to_nothing": 0, "hidden_both": 0}
	for grove in view.model_lod.groves:
		if not grove.trees: continue
		for entry in grove.entries:
			counts.trees += 1
			if not entry.inner:
				counts.perimeter += 1
				continue
			counts.inner += 1
			if entry.rep: counts.inner_rep += 1
			if entry.thin: counts.thin += 1
			# What changes at the switch, compared with the far thinning alone.
			if entry.thin: counts.hidden_both += 1
			elif entry.rep: counts.real_to_small += 1
			else: counts.real_to_nothing += 1
	return counts


## Forest cells by the number of forest neighbours: the thinning needs 6, the small-tree
## canopy 4, so cells with 4-5 neighbours are the band where the two rules differ.
func _band_cells(world) -> Dictionary:
	var cells: Dictionary = world.world_state.landscape_cells
	var counts := {"forest": 0, "deep": 0, "band": 0, "perimeter": 0}
	for cell in cells.keys():
		if cells[cell] != "forest": continue
		counts.forest += 1
		var neighbours := 0
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				if dx == 0 and dy == 0: continue
				if cells.get(cell + Vector2i(dx, dy), "") == "forest": neighbours += 1
		if neighbours >= 6: counts.deep += 1
		elif neighbours >= 4: counts.band += 1
		else: counts.perimeter += 1
	return counts


func _pose(experiment, focus: Vector2, distance: float, yaw: float) -> void:
	experiment.controller._focus = Experiment.View.point(focus)
	experiment.controller._distance = distance
	experiment.controller._yaw = yaw
	experiment.controller._update_camera(0)
	_settle_lod(experiment.view)


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): _out = arg.trim_prefix("--out=")
		if arg.begins_with("--world="): _world_path = arg.trim_prefix("--world=")
		if arg.begins_with("--distance="): _distance = float(arg.trim_prefix("--distance="))
		if arg.begins_with("--seasons="): _seasons = arg.trim_prefix("--seasons=").split(",")
		if arg.begins_with("--variants="): _variants = arg.trim_prefix("--variants=").split(",")
		if arg.begins_with("--neighbors="): _neighbors = Array(arg.trim_prefix("--neighbors=").split(",")).map(func(v): return int(v))
	DirAccess.make_dir_recursive_absolute(_out)
	var experiment := Experiment.new()
	root.add_child(experiment)
	for i in 240:
		await process_frame
		if experiment.ready_for_play: break
	var world = experiment.world
	var view = experiment.view
	world._traffic.set_process(false)
	for train in world._trains: train.set_process(false)
	world.set_simulation_paused(true)
	view.painted_shadows = true
	view.model_lod_enabled = true
	var plate: Rect2 = view._ground_plate
	var focus := plate.get_center()
	print("HLOD cells %s" % _band_cells(world))
	var wide := maxf(plate.size.x, plate.size.y) * Experiment.View.SCALE * 0.48
	var poses := [["wide", focus, wide, 0.35], ["mid", focus, wide * 0.55, 0.35], ["near", focus, 9.0, 0.35]]
	# name, far thinning, canopy switch distance (0 = off), canopy style
	var variants := [
		["thin70", 0.7, 0.0, 0],
		["clump", 0.7, _distance, 0],
		["trees", 0.7, _distance, 1]]
	for variant in variants:
		if not _variants.is_empty() and not variant[0] in _variants: continue
		view.options.far_thin = variant[1]
		view.options.hlod_distance = variant[2]
		view.options.hlod_style = variant[3]
		for season in _seasons:
			world._set_season(season)
			# The season signal may start an incremental build; let it finish before
			# rebuilding explicitly, otherwise the picture mixes two seasons.
			await process_frame
			await process_frame
			while view.build_running: await process_frame
			var started := Time.get_ticks_usec()
			await view.rebuild(world.world_state)
			while view.build_running: await process_frame
			print("HLOD %s %s rebuild_ms %.0f hlod_build_ms %.0f hlod_attach_ms %.0f hlod_parts_ms %.0f lamp_bake_ms %.0f" % [variant[0], season, (Time.get_ticks_usec() - started) / 1000.0, view.model_lod.hlod_build_ms, view.model_lod.hlod_attach_ms, view.scenery.hlod_far_parts_ms, view.lamp_lighting.static_light.build_ms if view.lamp_lighting != null and view.lamp_lighting.static_light != null else -1.0])
			print("HLOD %s %s classification %s" % [variant[0], season, _classification(view)])
			experiment.set_mode(1)
			for pose in poses:
				_pose(experiment, pose[1], pose[2], pose[3])
				await _shot("%s_%s_%s" % [variant[0], season, pose[0]])
				print("HLOD %s %s %s %s" % [variant[0], season, pose[0], _stats(view)])
			experiment.select_train(0)
			experiment.set_mode(2)
			await _shot("%s_%s_cab" % [variant[0], season])
			print("HLOD %s %s cab %s" % [variant[0], season, _stats(view)])
			experiment.set_mode(1)
		# Zoom from near to wide: number of drawn trees and HLOD canopies must change
		# gradually, without a jump of the whole forest at once.
		var series := []
		experiment.set_mode(1)
		for k in 40:
			var d: float = lerpf(9.0, wide, float(k) / 39.0)
			_pose(experiment, focus, d, 0.35)
			var stats := _stats(view)
			series.append([stats.trees, stats.hlod_nodes])
		print("HLOD %s zoom_series %s" % [variant[0], series])
		# Pictures around the switching distance, to see whether a grove pops.
		for d in [40.0, 46.0, 52.0, 54.0, 56.0, 58.0, 66.0]:
			_pose(experiment, focus, d, 0.35)
			await _shot("%s_zoom_%02d" % [variant[0], int(d)])
	# The neighbour rule: the far thinning needs 6 forest neighbours, the small-tree
	# canopy 4. With 6 the canopy keeps the tree rows that the thinning already keeps,
	# at the price of a smaller saving.
	for needed in _neighbors:
		view.options.hlod_neighbors = needed
		view.options.far_thin = 0.7
		view.options.hlod_distance = _distance
		view.options.hlod_style = 1
		await process_frame
		await process_frame
		while view.build_running: await process_frame
		var started := Time.get_ticks_usec()
		await view.rebuild(world.world_state)
		while view.build_running: await process_frame
		print("HLOD neighbors %d rebuild_ms %.0f hlod_build_ms %.0f classification %s" % [needed, (Time.get_ticks_usec() - started) / 1000.0, view.model_lod.hlod_build_ms, _classification(view)])
		experiment.set_mode(1)
		_pose(experiment, focus, wide, 0.35)
		print("HLOD neighbors %d wide %s" % [needed, _stats(view)])
		await _shot("neighbors_%d_wide" % needed)
	quit()
