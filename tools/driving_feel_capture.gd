extends SceneTree
## Real-window capture of the driving feel (Free Drive II, Stage E): a car, bus and
## truck really driven with the wheel turned, on the meadow and on a forest track, in
## 2D and 3D across all four seasons, with `view.model_lod_enabled = true`; then
## close-ups of the wheel direction, the lean and the blinkers.
##   godot --path . --script res://tools/driving_feel_capture.gd -- --out=%TEMP%/vlacky-stagee-renders
## `--seasons=winter,summer` limits the seasons, `--closeups=no` leaves those out;
## only a run with all four seasons writes sheet_2d.png and sheet_3d.png.
const Support := preload("res://tests/test_support.gd")
const View := preload("res://scripts/view3d/world_view.gd")
const ViewMode := preload("res://scripts/view3d/view_mode.gd")
const RoadCar := preload("res://scripts/road_car.gd")
const RoadKind := preload("res://scripts/road_kind.gd")
const SIZE := Vector2i(1280, 720)
const CELL := Vector2i(480, 320)
const KINDS := ["car", "bus", RoadKind.TRUCK]
const COLORS := {"car": Color("2e86ab"), "bus": Color("e6a543"), RoadKind.TRUCK: Color("d66b4e")}
const MEADOW_FROM := Vector2(300, 440)
const TRACK_Y := 300.0

var _out := ""
var _world
var _view
var _viewport: SubViewport
var _display: TextureRect


func _initialize() -> void:
	_run.call_deferred()


func _argument(name: String, fallback := "") -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(name + "="): return arg.trim_prefix(name + "=")
	return fallback


func _run() -> void:
	_out = _argument("--out", OS.get_environment("TEMP").path_join("vlacky-stagee-renders"))
	if DisplayServer.get_name() == "headless":
		push_error("driving_feel_capture.gd requires a real window (no --headless).")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	AudioServer.set_bus_mute(0, true)
	root.size = SIZE
	_world = await Support.fresh_world(self, null)
	_world.automatic_updates_enabled = false
	_world.set_process(false)
	_world._traffic.set_process(false)
	_world._helpers.set_process(false)
	_world._soundscape.set_enabled(false)
	_world._toolbar.hide()
	_world._set_appearance("light")
	_world._set_weather("clear")
	_world._set_christmas(false)
	var track := PackedVector2Array([Vector2(100, TRACK_Y), Vector2(1700, TRACK_Y)])
	_world._roads.forest = [track]
	_world._roads.replace([track, PackedVector2Array([Vector2(100, 600), Vector2(1700, 600)])])
	_world._roads.prepare_network()
	_world._traffic.adopt_network()
	var cars := {}
	for kind in KINDS:
		var car := RoadCar.new()
		car.kind = kind
		car.color = COLORS[kind]
		car.world = _world
		car.road = 1
		car.offset = 200.0 + 200.0 * cars.size()
		_world.add_child(car)
		_world._cars.append(car)
		cars[kind] = car
	_world._traffic.adopt_network()
	_viewport = SubViewport.new()
	_viewport.size = SIZE
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	var layer := CanvasLayer.new()
	layer.layer = 50
	root.add_child(layer)
	_display = TextureRect.new()
	_display.texture = _viewport.get_texture()
	_display.size = Vector2(SIZE)
	_display.hide()
	layer.add_child(_display)
	_view = View.new()
	_view.model_lod_enabled = true
	_viewport.add_child(_view)
	await process_frame
	var seasons: PackedStringArray = _argument("--seasons", "winter,spring,summer,autumn").split(",")
	var flat: Array = []
	var deep: Array = []
	for season in seasons:
		_world._set_season(season)
		_world._set_day_phase("day")
		await _view.rebuild(_world.world_state)
		for kind in KINDS:
			for ground in ["meadow", "track"]:
				await _drive(cars[kind], ground, 1.0 if ground == "meadow" else -1.0)
				var label := "%s_%s_%s" % [season, kind, ground]
				flat.append(await _shoot_2d(cars[kind], "2d_" + label))
				deep.append(await _shoot_3d(cars[kind], "3d_" + label))
				_park(cars[kind])
	if seasons.size() == 4:
		_sheet(flat, 6, "sheet_2d")
		_sheet(deep, 6, "sheet_3d")
	if _argument("--closeups", "yes") == "yes": await _closeups(cars, seasons[-1])
	await Support.dispose_world(self, _world)
	print("DRIVING_FEEL_CAPTURE_DONE ", _out)
	quit(0)


## Really drives: gas along the ground, then the wheel turned to `side`.
func _drive(car: Node2D, ground: String, side: float) -> void:
	_world.request_free_drive_start(car.get_instance_id())
	var drive = _world._free_drive
	car.position = MEADOW_FROM if ground == "meadow" else Vector2(300, TRACK_Y + 8.0)
	car.rotation = 0.0
	drive.gas_held = true
	for i in 130:
		drive.steer_input = side if i >= (75 if ground == "meadow" else 112) else 0.0
		drive.step(1.0 / 60.0)
		_view.sync(1.0 / 60.0)
		_chase(car)
	print(car.kind, " ", ground, " ", car.surface_kind, " steer %.2f pitch %.1f roll %.1f lift %.4f blinker %d puffs %s" % [car.steer_visual, rad_to_deg(car.susp_pitch), rad_to_deg(car.susp_roll), car.susp_bounce, car.blinker_lit(), _view.puffs != null and _view.puffs.visible])


func _shoot_2d(car: Node2D, name: String, zoom := 6.0) -> Image:
	_display.hide()
	var camera: Camera2D = _world._camera
	camera.zoom = Vector2.ONE * zoom
	camera.position = car.position - Vector2(SIZE) * 0.5 / camera.zoom if camera.anchor_mode == Camera2D.ANCHOR_MODE_FIXED_TOP_LEFT else car.position
	camera.force_update_scroll()
	_world.queue_redraw() # The ground is painted for the visible part only.
	return await _save(name)


## Ends the drive and leaves the vehicle by the asphalt road, out of the pictures.
func _park(car: Node2D) -> void:
	_world.request_free_drive_stop()
	car.position = Vector2(700.0 + 200.0 * KINDS.find(car.kind), 608.0)
	car.rotation = 0.0
	_view.sync(1.0 / 60.0)


## The chase camera of the game (`ViewMode._update_camera`).
func _chase(car: Node2D) -> void:
	var frame: Transform3D = _view.pose_frame(_view.pose_for(car.get_instance_id()))
	var back: float = ViewMode.CHASE_DISTANCE[car.kind]
	var height: float = ViewMode.CHASE_HEIGHT[car.kind]
	var lift := deg_to_rad(18)
	_view.camera.position = frame * Vector3(-back * cos(lift), height * 0.45 + back * sin(lift) + height, 0.0)
	_view.camera.look_at(frame * Vector3(back * 0.5, height * 0.45, 0), Vector3.UP)
	_view.model_lod.update(SIZE.y, true)


## From the chase camera, or from `eye` in the vehicle's own frame.
func _shoot_3d(car: Node2D, name: String, eye := Vector3.INF, up := Vector3.UP) -> Image:
	_chase(car)
	if eye.is_finite():
		var frame: Transform3D = _view.pose_frame(_view.pose_for(car.get_instance_id()))
		_view.camera.position = frame * eye
		_view.camera.look_at(frame * Vector3(0.0, 0.3, 0.0), up)
	_view.model_lod.update(SIZE.y, true)
	_display.show()
	return await _save(name)


func _save(name: String) -> Image:
	for i in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.save_png(_out.path_join(name + ".png"))
	return image


## Both directions of every vehicle from above and from the front corner.
func _closeups(cars: Dictionary, season: String) -> void:
	var images: Array = []
	for kind in KINDS:
		for side in [-1.0, 1.0]:
			await _drive(cars[kind], "meadow", side)
			var label := "closeup_%s_%s_%s" % [season, kind, "left" if side < 0.0 else "right"]
			images.append(await _shoot_2d(cars[kind], label + "_2d", 11.0))
			var forward: Vector3 = _view.pose_frame(_view.pose_for(cars[kind].get_instance_id())).basis.x
			images.append(await _shoot_3d(cars[kind], label + "_top", Vector3(0.01, 2.4, 0.0), forward))
			images.append(await _shoot_3d(cars[kind], label + "_front", Vector3(1.7, 0.55, 0.75 * side)))
			images.append(await _shoot_3d(cars[kind], label + "_behind", Vector3(-1.9, 0.45, 0.0)))
			_park(cars[kind])
	_sheet(images, 4, "sheet_closeups")


## The middle of every picture, in rows.
func _sheet(images: Array, columns: int, name: String) -> void:
	var sheet := Image.create(CELL.x * columns, CELL.y * ceili(float(images.size()) / columns), false, Image.FORMAT_RGB8)
	for i in images.size():
		var picture: Image = images[i].get_region(Rect2i((SIZE - Vector2i(960, 640)) / 2, Vector2i(960, 640)))
		picture.convert(Image.FORMAT_RGB8)
		picture.resize(CELL.x, CELL.y, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(picture, Rect2i(Vector2i.ZERO, CELL), Vector2i(i % columns, i / columns) * CELL)
	sheet.save_png(_out.path_join(name + ".png"))
