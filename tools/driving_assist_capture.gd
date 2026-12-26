extends SceneTree
## Real-window capture of the Driving Assistant button (Free Drive II, Stage D)
## in the complete 3D view: off, following the road and easing off at a red light,
## in the light and dark theme on tablet and phone screens.
##   godot --path . --script res://tools/driving_assist_capture.gd -- --out=%TEMP%/vlacky-staged-renders
## `--screens=tablet,phone,narrow` limits the screens (several runs can share the work).
const Support := preload("res://tests/test_support.gd")
const ViewMode := preload("res://scripts/view3d/view_mode.gd")
const RoadCar := preload("res://scripts/road_car.gd")
const TrafficLights := preload("res://scripts/traffic_lights.gd")
const SCREENS := {"tablet": Vector2i(1280, 768), "phone": Vector2i(1200, 540), "narrow": Vector2i(430, 900)}

var _out := ""
var _world


func _initialize() -> void:
	_run.call_deferred()


func _argument(name: String, fallback := "") -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(name + "="): return arg.trim_prefix(name + "=")
	return fallback


func _run() -> void:
	_out = _argument("--out", OS.get_environment("TEMP").path_join("vlacky-staged-renders"))
	if DisplayServer.get_name() == "headless":
		push_error("driving_assist_capture.gd requires a real window (no --headless).")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	AudioServer.set_bus_mute(0, true)
	_world = await Support.fresh_world(self, null)
	_world.automatic_updates_enabled = false
	_world._traffic.set_process(false)
	_world._helpers.set_process(false)
	_world._soundscape.set_enabled(false)
	_world._set_weather("clear")
	_world._set_season("summer")
	_world._set_day_phase("day")
	_world._set_christmas(false)
	_world._roads.replace([PackedVector2Array([Vector2(100, 400), Vector2(1300, 400)]), PackedVector2Array([Vector2(700, 100), Vector2(700, 700)])])
	_world._roads.prepare_network()
	var node := _junction()
	_world._roads.apply_traffic_light(node)
	var car := RoadCar.new()
	car.kind = "car"
	car.color = Color("d66b4e")
	car.world = _world
	car.road = 0
	car.offset = 200.0
	_world.add_child(car)
	_world._cars.append(car)
	_world._traffic.adopt_network()
	_world.set_view_mode(ViewMode.LANDSCAPE)
	var view = _world.view_mode
	await _settled(view)
	view.view.model_lod_enabled = true
	view.set_mode(ViewMode.CAB, car.get_instance_id())
	await _settled(view)
	view._wheel_button.pressed.emit()
	await _frames(3)
	var drive = _world._free_drive
	_world.simulation_paused = true
	for screen in _argument("--screens", "tablet,phone,narrow").split(","):
		root.size = SCREENS[screen]
		await _frames(3)
		view._resize()
		for theme in ["light", "dark"]:
			_world._set_appearance(theme)
			for state in ["off", "on", "yield"]:
				_world.request_free_drive_assist(state != "off")
				var info: Dictionary = _world._roads.signal_nodes[node]
				var arm := -1
				for key in info.lane_to_arm:
					var edge: Dictionary = _world._roads.network.edges[key / 2]
					if edge.road == 0 and edge.end < 650.0 and key % 2 == 1: arm = info.arm_group[info.lane_to_arm[key]]
				var lights: Dictionary = _world._traffic._signal_states[node]
				lights.state = TrafficLights.STATE_GREEN
				lights.phase = 1 - arm if state == "yield" else arm
				lights.next_phase = lights.phase
				if _world._traffic._publish_signal(node): _world.world_state.traffic_light_revision += 1
				# Real steps up to the picture; the hands stay off the wheel.
				car.position = Vector2(400, 413)
				car.rotation = 0.0
				drive.drive_speed = 60.0
				drive.assist.reset()
				drive.gas_held = true
				for i in 400 if state == "yield" else 60:
					drive.step(1.0 / 60.0)
					if state == "yield" and car.position.x > 600 and drive.drive_speed < 12.0: break
				view._snap = true
				await _frames(6)
				print("%s %s %s: cue %d at %v, %.0f u/s, lod %s, button %s" % [screen, theme, state, drive.cue_state, car.position, drive.drive_speed, view.view.model_lod_enabled, view._assist_button.get_global_rect()])
				root.get_texture().get_image().save_png(_out.path_join("assist_%s_%s_%s.png" % [screen, theme, state]))
	await Support.dispose_world(self, _world)
	print("DRIVING_ASSIST_CAPTURE_DONE ", _out)
	quit(0)


func _junction() -> int:
	for id in _world._roads.network.nodes.size():
		if _world._roads.network.nodes[id].ports.size() == 4: return id
	return -1


func _settled(view) -> void:
	for i in 1200:
		await process_frame
		if not view.preparing and i > 5: return
	push_error("The 3D view never finished preparing.")


func _frames(count: int) -> void:
	for i in count:
		await process_frame
		await RenderingServer.frame_post_draw
