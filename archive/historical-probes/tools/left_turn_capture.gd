extends SceneTree
## Pictures of a car waiting to turn left at a junction without signs while
## oncoming cars go straight on: brake lights and the left blinker, in 2D (day
## and evening), in the 3D overview and from the cab of the bus queuing behind.
## Needs a window.
##   godot --path . --script res://tools/left_turn_capture.gd -- --out=C:/temp/leftturn
const Experiment := preload("res://experiments/view3d/experiment.gd")
const RoadCar := preload("res://scripts/road_car.gd")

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


func _car(world, road: int, offset: float, direction: int, color: Color, kind := "car") -> Node2D:
	var car := RoadCar.new()
	car.kind = kind
	car.world = world
	car.color = color
	car.road = road
	car.offset = offset
	car.direction = direction
	world.add_child(car)
	world._cars.append(car)
	return car


## A route draw that leaves the junction ahead turning `side` (-1 left, 0 straight).
func _aim(world, car: Node2D, side: int) -> void:
	var traffic = world._traffic
	var edge: Dictionary = world._roads.network.edges[car.edge]
	var node: int = edge.to if car.direction > 0 else edge.from
	for seed in range(1, 500):
		car.choice = seed
		if traffic._turn_side(car, node, traffic._arms(node)) == side: return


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
	view.painted_shadows = true
	# The shared LOD models the game draws, not the fallback boxes.
	view.model_lod_enabled = true
	var cross := Vector2(3300, 400)
	world._roads.replace([PackedVector2Array([Vector2(2900, 400), Vector2(3700, 400)]), PackedVector2Array([Vector2(3300, 0), Vector2(3300, 800)])])
	var left := _car(world, 0, 180.0, 1, Color("2e86ab"))
	var first := _car(world, 0, 560.0, -1, Color("e07a5f"))
	var second := _car(world, 0, 660.0, -1, Color("81b29a"))
	var behind := _car(world, 0, 20.0, 1, Color("f2cc8f"), "bus")
	world._traffic.adopt_network()
	_aim(world, left, -1)
	_aim(world, first, 0)
	_aim(world, second, 0)
	world.world_state.notify_edited()
	world.set_simulation_paused(false)
	# Drive until the left turner stands at its line with the blinker lit.
	for i in 600:
		world._traffic.step(1.0 / 60)
		if left.waiting and left.junction_held and left.blinker_lit() == -1 and left.wait_seconds > 0.3: break
	print("LEFT_TURN_CAPTURE ", {"held": left.junction_held, "side": left.signal_side, "blinker": left.blinker_lit(), "brake": left.braking(), "priority_since": left.priority_since})
	world.set_simulation_paused(true)
	experiment.set_mode(0)
	for evening in [false, true]:
		world._evening = evening
		for car in world._cars: car.refresh_visual()
		world.queue_redraw()
		await _center(world, cross + Vector2(-40, 0), 2.2)
		await _shot("2d_%s_close" % ("evening" if evening else "day"))
		if not evening:
			await _center(world, cross + Vector2(60, 0), 1.2)
			await _shot("2d_day_junction")
	world._evening = false
	for car in world._cars: car.refresh_visual()
	await view.rebuild(world.world_state)
	await create_timer(1.0).timeout
	experiment.set_mode(1)
	view.camera.make_current()
	for spot in [["overview", cross, 5.0, -2.3], ["overview_b", cross, 5.0, 2.3], ["close", cross + Vector2(-60, 0), 2.4, -2.3], ["behind", cross + Vector2(-60, 0), 2.4, -0.8]]:
		experiment.controller._focus = Experiment.View.point(spot[1])
		experiment.controller._distance = spot[2]
		experiment.controller._yaw = spot[3]
		experiment.controller._update_camera(0)
		view.model_lod.update(root.get_visible_rect().size.y, true)
		view.sync()
		await _shot("3d_%s" % spot[0])
	# The cab of the car queuing behind the one that waits.
	experiment._refresh_trains()
	for i in experiment._catalog.size():
		if experiment._catalog[i].id == behind.get_instance_id(): experiment.select_train(i)
	experiment.set_mode(2)
	experiment._process(0.0)
	view.model_lod.update(root.get_visible_rect().size.y, true)
	view.sync()
	await _shot("3d_cab_behind")
	quit()
