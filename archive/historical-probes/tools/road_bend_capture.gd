extends SceneTree
## Pictures of the road shoulder around sharp bends: a right angle, a hairpin turn, an S-bend and a closed
## loop, in plain ground colour so the shoulder edge is easy to see. Needs a window (not --headless).
##   godot --path . --script res://tools/road_bend_capture.gd -- --fixture=demo --out=C:/temp/bend
const Experiment := preload("res://experiments/view3d/experiment.gd")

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
	world._roads.replace([
		PackedVector2Array([Vector2(150, 1500), Vector2(520, 1500), Vector2(520, 1800), Vector2(300, 1800), Vector2(300, 1700)]),
		PackedVector2Array([Vector2(700, 1500), Vector2(900, 1500), Vector2(1000, 1600), Vector2(1100, 1700), Vector2(1300, 1700)]),
		PackedVector2Array([Vector2(700, 1900), Vector2(1000, 1900), Vector2(1000, 2100), Vector2(700, 2100), Vector2(700, 1900)])])
	view.rebuild(world.world_state)
	await create_timer(1.5).timeout
	experiment.set_mode(1)
	for shot in [["all", Vector2(750, 1800), 28.0, 0.0], ["corner", Vector2(520, 1500), 5.0, 0.0], ["hairpin", Vector2(400, 1800), 5.0, 0.0], ["s", Vector2(1000, 1600), 5.0, 0.0], ["loop", Vector2(700, 1900), 5.0, 0.0], ["loop_far", Vector2(850, 2000), 10.0, 0.0]]:
		experiment.controller._focus = Experiment.View.point(shot[1])
		experiment.controller._distance = shot[2]
		experiment.controller._yaw = shot[3]
		experiment.controller._update_camera(0)
		await _shot(shot[0])
	quit()
