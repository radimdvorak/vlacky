extends SceneTree
## Far-forest thinning (Scenery.far_thin) on a saved world: how many trees are drawn from far and
## near, how the number changes along a zoom (to see that it does not jump), what the level-of-detail
## update costs, and pictures of the same views with and without it. Needs a window.
##   godot --path . --script res://tools/grove_thin_probe.gd -- --world=<world.json> --out=C:/temp/thin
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


## Instances of tree parts that are drawn now.
func _drawn(view) -> Dictionary:
	var counts := {"crown": 0, "shrub": 0, "trunk": 0, "cone": 0}
	for node in view.static_root.find_children("*", "MultiMeshInstance3D", true, false):
		var kind: String = node.get_meta("scenery_kind", "")
		if not counts.has(kind) or not node.visible: continue
		var multi: MultiMesh = node.multimesh
		counts[kind] += multi.visible_instance_count if multi.visible_instance_count >= 0 else multi.instance_count
	return counts


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): _out = arg.trim_prefix("--out=")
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
	var plate: Rect2 = view._ground_plate
	var focus := plate.get_center()
	var wide := maxf(plate.size.x, plate.size.y) * Experiment.View.SCALE * 0.48
	var height := root.get_visible_rect().size.y
	for thin in [0.0, 0.7]:
		view.options.far_thin = thin
		view.rebuild(world.world_state)
		await create_timer(2.0).timeout
		experiment.set_mode(1)
		var tag := "t%02d" % int(thin * 100)
		for pose in [["wide", focus, wide], ["mid", focus, wide * 0.55], ["near", focus, 9.0]]:
			experiment.controller._focus = Experiment.View.point(pose[1])
			experiment.controller._distance = pose[2]
			experiment.controller._yaw = 0.35
			experiment.controller._update_camera(0)
			var started := Time.get_ticks_usec()
			view.model_lod.update(height, true)
			var spent := (Time.get_ticks_usec() - started) / 1000.0
			print("THIN %s %s drawn=%s update_ms=%.1f" % [tag, pose[0], _drawn(view), spent])
			await _shot("%s_%s" % [tag, pose[0]])
		# A zoom from near to far: the drawn tree count must grow and shrink smoothly.
		var series := []
		for k in 40:
			var d: float = lerpf(9.0, wide, float(k) / 39.0)
			experiment.controller._focus = Experiment.View.point(focus)
			experiment.controller._distance = d
			experiment.controller._update_camera(0)
			view.model_lod.update(height, true)
			var drawn := _drawn(view)
			series.append(drawn.crown + drawn.shrub + drawn.trunk + drawn.cone)
		print("THIN %s zoom_series %s" % [tag, series])
		# The same zoom as pictures, the way a drive towards the forest would look.
		for k in 6:
			var d: float = lerpf(wide, 12.0, float(k) / 5.0)
			experiment.controller._focus = Experiment.View.point(focus + Vector2(-300, 200))
			experiment.controller._distance = d
			experiment.controller._yaw = 0.35
			experiment.controller._update_camera(0)
			view.model_lod.update(height, true)
			await _shot("%s_zoom%d" % [tag, k])
		experiment.select_train(0)
		experiment.set_mode(2)
		view.model_lod.update(height, true)
		await _shot("%s_cab" % tag)
		experiment.set_mode(1)
	quit()
