extends SceneTree
## Real-window capture of the 3D fields: the earlier boxes (`field_style` 2) next to the
## crops of `field_crops.gd`, behind a car in a field, from a near and from a far bird
## view, with a pressed trail; `view.model_lod_enabled = true`.
##   godot --path . --script res://tools/field_crops_capture.gd -- --seasons=summer --out=%TEMP%/vlacky-field-crops
## `--styles=2,3` picks the styles, `--shots=chase,near,far,trail,shift` the pictures.
## `--phase=evening --lamp=yes` checks the light of a lamp on the crops.
## `shift` saves two camera places 1 cm apart and prints the change in the distant part of
## the field, where nothing moves by more than about a pixel: what is left is shimmer.
const Support := preload("res://tests/test_support.gd")
const View := preload("res://scripts/view3d/world_view.gd")
const ViewMode := preload("res://scripts/view3d/view_mode.gd")
const RoadCar := preload("res://scripts/road_car.gd")
const SIZE := Vector2i(1280, 720)
const FIELD := Rect2i(6, 7, 20, 20)
const MIDDLE := Vector2(780, 800)

var _out := ""
var _world
var _view
var _viewport: SubViewport


func _initialize() -> void:
	_run.call_deferred()


func _argument(name: String, fallback := "") -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(name + "="): return arg.trim_prefix(name + "=")
	return fallback


func _run() -> void:
	_out = _argument("--out", OS.get_environment("TEMP").path_join("vlacky-field-crops"))
	if DisplayServer.get_name() == "headless":
		push_error("field_crops_capture.gd requires a real window (no --headless).")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	AudioServer.set_bus_mute(0, true)
	_world = await Support.fresh_world(self, null)
	_world.automatic_updates_enabled = false
	for node in [_world, _world._traffic, _world._helpers]: node.set_process(false)
	_world._soundscape.set_enabled(false)
	_world._set_weather("clear")
	_world._set_christmas(false)
	_world._roads.replace([PackedVector2Array([Vector2(100, 600), Vector2(1700, 600)])])
	_world._roads.prepare_network()
	_world._traffic.adopt_network()
	var car := RoadCar.new()
	car.kind = "car"
	car.color = Color("2e86ab")
	car.world = _world
	car.road = 0
	car.offset = 200.0
	_world.add_child(car)
	_world._cars.append(car)
	_world._traffic.adopt_network()
	if _argument("--lamp") == "yes":
		_world._select_tool(_world.Toolbar.Action.LAMP)
		_world._begin_feature(Vector2(760, 745))
		_world._finish_feature()
	for x in range(FIELD.position.x, FIELD.end.x):
		for y in range(FIELD.position.y, FIELD.end.y): _world._landscape.cells[Vector2i(x, y)] = "field"
	_world._landscape.invalidate_clearance()
	_viewport = SubViewport.new()
	_viewport.size = SIZE
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_view = View.new()
	_view.model_lod_enabled = true
	_viewport.add_child(_view)
	await process_frame
	_world.request_free_drive_start(car.get_instance_id())
	var shots: PackedStringArray = _argument("--shots", "chase,near,far,trail,shift").split(",")
	for season in _argument("--seasons", "summer").split(","):
		_world._set_season(season)
		_world._set_day_phase(_argument("--phase", "day"))
		for style in _argument("--styles", "2,%d" % View.RenderOptions.DEFAULT_FIELD_STYLE).split(","):
			_view.options.field_style = int(style)
			await _view.rebuild(_world.world_state, true)
			await _shoot(car, "%s_%s" % [season, style], shots)
	_world.request_free_drive_stop()
	await Support.dispose_world(self, _world)
	print("FIELD_CROPS_CAPTURE_DONE ", _out)
	quit(0)


func _shoot(car: Node2D, label: String, shots: PackedStringArray) -> void:
	print(label, " terrain ms ", _view.build_phases.get("scenery_terrain"))
	car.position = Vector2(700, 720)
	car.rotation = 0.0
	_view.sync(1.0 / 60.0)
	if "chase" in shots:
		_chase(car)
		await _save(label + "_chase")
	if "near" in shots:
		_look(MIDDLE, 9.0)
		await _save(label + "_near")
	if "far" in shots:
		_look(MIDDLE, 26.0)
		await _save(label + "_far")
	if "shift" in shots:
		_chase(car)
		var first := await _save(label + "_shift1")
		_view.camera.position += _view.camera.basis.x * 0.01
		_view.model_lod.update(SIZE.y, true)
		var second := await _save(label + "_shift2")
		_print_change(label, first, second)
	if "trail" in shots:
		var path := PackedVector2Array()
		for i in 121: path.append(Vector2(380 + i * 3.2, 800 + 70 * sin(i / 120.0 * PI * 1.35)))
		for i in path.size() - 1: _view.field_crops.press(path[i], path[i + 1], 9.5)
		car.position = path[-1]
		car.rotation = (path[-1] - path[-2]).angle()
		_view.sync(1.0 / 60.0)
		_chase(car)
		await _save(label + "_trail")
		_look(Vector2(600, 800), 5.0)
		await _save(label + "_trail_top")
		_view.field_crops.clear()


## Mean change of brightness and share of clearly changed pixels in the band of the
## picture that shows the field from about 6 m on.
func _print_change(label: String, first: Image, second: Image) -> void:
	var jumps := 0
	var total := 0
	var sum := 0.0
	for y in range(212, 330):
		for x in range(640, SIZE.x, 2):
			var change := absf(first.get_pixel(x, y).get_luminance() - second.get_pixel(x, y).get_luminance())
			total += 1
			sum += change
			if change > 0.12: jumps += 1
	print(label, " distant field: mean change %.4f, clearly changed %.2f %%" % [sum / total, 100.0 * jumps / total])


## The chase camera of the game (`ViewMode._update_camera`).
func _chase(car: Node2D) -> void:
	var frame: Transform3D = _view.pose_frame(_view.pose_for(car.get_instance_id()))
	var back: float = ViewMode.CHASE_DISTANCE[car.kind]
	var height: float = ViewMode.CHASE_HEIGHT[car.kind]
	var lift := deg_to_rad(18)
	_view.camera.position = frame * Vector3(-back * cos(lift), height * 0.45 + back * sin(lift) + height, 0.0)
	_view.camera.look_at(frame * Vector3(back * 0.5, height * 0.45, 0), Vector3.UP)
	_view.camera.near = ViewMode.CAB_NEAR
	_view.model_lod.update(SIZE.y, true)


## The bird view of the game: 0.85 of the distance above the focus.
func _look(at: Vector2, distance: float) -> void:
	var focus: Vector3 = _view.point(at)
	_view.camera.position = focus + Vector3(0, 0.85 * distance, distance)
	_view.camera.look_at(focus, Vector3.UP)
	_view.camera.near = ViewMode.LANDSCAPE_NEAR
	_view.set_detail_zoom(distance)
	_view.model_lod.update(SIZE.y, true)


func _save(name: String) -> Image:
	for i in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	var image := _viewport.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	image.save_jpg(_out.path_join(name + ".jpg"), 0.92)
	print(name, " draws ", _viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME), " triangles ", _viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
	return image
