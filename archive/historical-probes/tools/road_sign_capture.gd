extends SceneTree
## Pictures of junction signs: a T junction with give way, an X junction with
## STOP and a T junction with a bent main road and STOP, in 2D and 3D, summer
## and winter, plus the cab of a car approaching a STOP. Needs a window.
##   godot --path . --script res://tools/road_sign_capture.gd -- --out=C:/temp/signs
const Experiment := preload("res://experiments/view3d/experiment.gd")
const Action := preload("res://scripts/toolbar.gd").Action

var _out := ""


func _initialize() -> void:
	_run.call_deferred()


func _shot(name: String) -> void:
	await create_timer(0.4).timeout
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(name + ".png"))


## Puts a world point in the middle of the window at the given zoom.
func _center(world, point: Vector2, zoom: float) -> void:
	world._camera.zoom = Vector2.ONE * zoom
	for i in 3:
		world._camera.force_update_scroll()
		await process_frame
		var screen: Vector2 = world.get_canvas_transform() * point
		world._camera.position += (screen - root.get_visible_rect().size * 0.5) / zoom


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
	for car in world._cars: car.hide()
	world._cars.clear()
	world.set_simulation_paused(true)
	view.painted_shadows = true
	# The shared LOD models the game draws, not the fallback boxes.
	view.model_lod_enabled = true
	var tee := Vector2(2300, 400)
	var cross := Vector2(3300, 400)
	var bent := Vector2(2300, 1100)
	world._roads.replace([
		PackedVector2Array([Vector2(1900, 400), Vector2(2700, 400)]), PackedVector2Array([tee, Vector2(2300, 800)]),
		PackedVector2Array([Vector2(2900, 400), Vector2(3700, 400)]), PackedVector2Array([Vector2(3300, 0), Vector2(3300, 800)]),
		PackedVector2Array([Vector2(1900, 1100), Vector2(2700, 1100)]), PackedVector2Array([bent, Vector2(2300, 1500)])])
	var Signs = world._roads.Signs
	var network = world._roads.network
	world._roads.apply_sign(Signs.junction_at(network, tee, 5), "main")
	world._roads.apply_sign(Signs.junction_at(network, cross, 5), "stop")
	var node: int = Signs.junction_at(network, bent, 5)
	world._roads.apply_sign(node, "stop")
	world._roads.apply_sign(node, "main")
	world._traffic.adopt_network()
	world.world_state.notify_edited()
	# A car on the X junction's side road, a short way before the STOP.
	world._select_tool(Action.CAR)
	world._place_car(Vector2(3313, 640))
	var car = world._cars[-1] if not world._cars.is_empty() else null
	for season in ["summer", "winter"]:
		world._set_season(season)
		world._roads.queue_redraw()
		experiment.set_mode(0)
		world._select_tool(Action.SIGN_MAIN)
		for spot in [["t", tee, 1.4], ["x", cross, 1.4], ["bent", bent, 1.4], ["overview", Vector2(2800, 750), 0.45]]:
			await _center(world, spot[1], spot[2])
			await _shot("2d_%s_%s" % [season, spot[0]])
		if season == "summer":
			world._toolbar.activate(Action.SIGNS)
			await _center(world, tee + Vector2(0, 120), 1.0)
			await _shot("2d_menu")
			world._toolbar.close_menus()
		world._select_tool(Action.HAND)
		await view.rebuild(world.world_state)
		await create_timer(1.0).timeout
		experiment.set_mode(1)
		view.camera.make_current()
		for spot in [["t", tee, 5.0, 0.6], ["x", cross, 5.0, 2.3], ["bent", bent, 5.0, -0.8], ["x_far", cross, 12.0, 0.6], ["x_close", cross + Vector2(0, 60), 2.0, 0.0], ["x_close_b", cross + Vector2(60, 0), 2.0, 1.57]]:
			experiment.controller._focus = Experiment.View.point(spot[1])
			experiment.controller._distance = spot[2]
			experiment.controller._yaw = spot[3]
			experiment.controller._update_camera(0)
			view.model_lod.update(root.get_visible_rect().size.y, true)
			await _shot("3d_%s_%s" % [season, spot[0]])
		if car != null:
			experiment._refresh_trains()
			for i in experiment._catalog.size():
				if experiment._catalog[i].id == car.get_instance_id(): experiment.select_train(i)
			experiment.set_mode(2)
			experiment._process(0.0)
			view.model_lod.update(root.get_visible_rect().size.y, true)
			await _shot("3d_%s_cab" % season)
			experiment.set_mode(1)
	quit()
