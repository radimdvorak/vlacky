extends SceneTree
## Real-window capture of the Choose the Way arrows in the complete 3D
## view (cab and chase): every layout variant ("fan", "row", "sides")
## at a T junction and a four-way junction (nothing chosen, left
## chosen) on the tablet screen, plus fan extras on phone and narrow
## screens, in the dark theme at night, in winter snow, at a skewed
## five-exit junction and following a bus. The offer comes from the
## injected provider, so no traffic wish is needed yet.
##   godot --path . --script res://tools/way_arrows_capture.gd -- --out=%TEMP%/vlacky-way-renders
const Support := preload("res://tests/test_support.gd")
const ViewMode := preload("res://scripts/view3d/view_mode.gd")
const RoadCar := preload("res://scripts/road_car.gd")
const SCREENS := {"tablet": Vector2i(1280, 768), "phone": Vector2i(1200, 540), "narrow": Vector2i(430, 900)}
func _roads_cross() -> Array:
	return [PackedVector2Array([Vector2(100, 400), Vector2(1300, 400)]), PackedVector2Array([Vector2(700, 100), Vector2(700, 700)])]


func _roads_tee() -> Array:
	return [PackedVector2Array([Vector2(100, 400), Vector2(1300, 400)]), PackedVector2Array([Vector2(700, 100), Vector2(700, 400)])]


func _roads_five() -> Array:
	return [PackedVector2Array([Vector2(100, 400), Vector2(1300, 400)]), PackedVector2Array([Vector2(700, 100), Vector2(700, 700)]), PackedVector2Array([Vector2(700, 400), Vector2(380, 90)]), PackedVector2Array([Vector2(700, 400), Vector2(1020, 90)])]

var _out := ""
var _world
var _view
var _car
var _bus
var _offer: Dictionary = {}
var _requests: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _argument(name: String, fallback := "") -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(name + "="): return arg.trim_prefix(name + "=")
	return fallback


func _read_offer(_vehicle_id: int) -> Dictionary:
	return _offer.duplicate(true)


func _apply_request(_vehicle_id: int, _node: int, exit_key: int) -> bool:
	_requests.append(exit_key)
	for entry in _offer.get("exits", []):
		if int(entry["exit"]) == exit_key:
			_offer["chosen"] = exit_key
			return true
	return false


func _make_offer(chosen: int, angles: Array) -> Dictionary:
	var keys := [11, 22, 33, 44, 55]
	var exits: Array = []
	for i in angles.size():
		exits.append({"exit": keys[i], "angle": float(angles[i])})
	return {"node": 7, "from": 3, "distance": 150.0, "locked": false, "chosen": chosen, "exits": exits}


func _run() -> void:
	_out = _argument("--out", OS.get_environment("TEMP").path_join("vlacky-way-renders"))
	if DisplayServer.get_name() == "headless":
		push_error("way_arrows_capture.gd requires a real window (no --headless).")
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
	_world._set_appearance("light")
	_world._set_christmas(false)
	# A little scenery: forest and field patches clear of the roads.
	for cell in [Vector2i(16, 7), Vector2i(17, 7), Vector2i(16, 8), Vector2i(28, 7), Vector2i(29, 7), Vector2i(29, 8), Vector2i(16, 17), Vector2i(17, 17), Vector2i(17, 16), Vector2i(28, 17), Vector2i(29, 17), Vector2i(28, 16)]:
		_world.world_state.landscape_cells[cell] = "forest"
	for cell in [Vector2i(20, 5), Vector2i(21, 5), Vector2i(20, 19), Vector2i(21, 19), Vector2i(10, 12), Vector2i(11, 12)]:
		_world.world_state.landscape_cells[cell] = "field"
	_world._roads.replace(_roads_cross())
	_world._roads.prepare_network()
	_car = RoadCar.new()
	_car.kind = "car"
	_car.color = Color("d66b4e")
	_car.world = _world
	_car.road = 0
	_car.offset = 450.0
	_world.add_child(_car)
	_world._cars.append(_car)
	_world._traffic.adopt_network()
	_world.set_view_mode(ViewMode.LANDSCAPE)
	_view = _world.view_mode
	await _settled(_view)
	_view.view.model_lod_enabled = true
	_view.set_mode(ViewMode.CAB, _car.get_instance_id())
	await _settled(_view)
	_view.way_offer_provider = Callable(self, "_read_offer")
	_view.way_request_provider = Callable(self, "_apply_request")
	var t_offer := _make_offer(-1, [-1.5708, 0.0])
	var cross_none := _make_offer(-1, [-1.5708, 0.0, 1.5708])
	var cross_left := _make_offer(11, [-1.5708, 0.0, 1.5708])
	var five_offer := _make_offer(-1, [-2.2, -1.2, -0.2, 0.5, 1.8])
	for style in ["fan", "row", "sides"]:
		for chase in [false, true]:
			await _shot("%s_cross_none_%s" % [style, "chase" if chase else "cab"], style, cross_none, chase, "tablet")
			await _shot("%s_cross_left_%s" % [style, "chase" if chase else "cab"], style, cross_left, chase, "tablet")
	# T junction (left and straight only) in every variant.
	await _rebuild_roads(_roads_tee())
	for style in ["fan", "row", "sides"]:
		for chase in [false, true]:
			await _shot("%s_tee_%s" % [style, "chase" if chase else "cab"], style, t_offer, chase, "tablet")
	# Fan extras: phone, narrow, dark night, winter snow.
	await _rebuild_roads(_roads_cross())
	await _shot("fan_cross_none_cab_phone", "fan", cross_none, false, "phone")
	await _shot("fan_cross_none_cab_narrow", "fan", cross_none, false, "narrow")
	root.size = SCREENS["tablet"]
	await _frames(3)
	_view._resize()
	_world._set_appearance("dark")
	_world._set_day_phase("night")
	await _frames(4)
	await _shot("fan_cross_none_cab_dark_night", "fan", cross_none, false, "tablet")
	_world._set_appearance("light")
	_world._set_day_phase("day")
	for cell in [Vector2i(12, 10), Vector2i(13, 10), Vector2i(26, 10), Vector2i(27, 10), Vector2i(12, 15), Vector2i(13, 15), Vector2i(26, 15), Vector2i(27, 15)]:
		_world.world_state.landscape_cells[cell] = "snow"
	_world._set_season("winter")
	_world._set_weather("snow")
	await _settled(_view)
	await _frames(20)
	await _shot("fan_cross_none_cab_snow", "fan", cross_none, false, "tablet")
	_world._set_season("summer")
	_world._set_weather("clear")
	await _settled(_view)
	# Skewed junction with five exits, then a bus as the subject.
	await _rebuild_roads(_roads_five())
	await _shot("fan_five_cab", "fan", five_offer, false, "tablet")
	await _shot("fan_five_chase", "fan", five_offer, true, "tablet")
	_bus = RoadCar.new()
	_bus.kind = "bus"
	_bus.color = Color("4e7fd6")
	_bus.world = _world
	_bus.road = 0
	_bus.offset = 750.0
	_world.add_child(_bus)
	_world._cars.append(_bus)
	_world._traffic.adopt_network()
	_view.set_mode(ViewMode.CAB, _bus.get_instance_id())
	await _settled(_view)
	await _shot("fan_bus_cab", "fan", cross_none, false, "tablet")
	_make_contact_sheets()
	await Support.dispose_world(self, _world)
	print("WAY_ARROWS_CAPTURE_DONE ", _out, " requests ", _requests)
	quit(0)


## Contact sheets for judging the variants: one 2x2 per layout (cab
## nothing chosen, cab left chosen, chase nothing chosen, chase left
## chosen; four-way on the tablet) and one vertical sheet with the
## remaining fan scenes scaled to the same width.
func _make_contact_sheets() -> void:
	for style in ["fan", "row", "sides"]:
		var sheet := Image.create(2560, 1536, false, Image.FORMAT_RGBA8)
		var names := ["%s_cross_none_cab" % style, "%s_cross_left_cab" % style, "%s_cross_none_chase" % style, "%s_cross_left_chase" % style]
		for idx in names.size():
			var img := _load_png(names[idx])
			if img != null:
				sheet.blit_rect(img, Rect2i(0, 0, 1280, 768), Vector2i((idx % 2) * 1280, (idx / 2) * 768))
		sheet.save_png(_out.path_join("sheet_%s.png" % style))
	var more_names := ["fan_cross_none_cab_phone", "fan_cross_none_cab_narrow", "fan_cross_none_cab_dark_night", "fan_cross_none_cab_snow", "fan_five_cab", "fan_bus_cab", "fan_tee_cab"]
	var parts: Array = []
	var total_h := 0
	for name in more_names:
		var img := _load_png(name)
		if img == null:
			continue
		img.resize(1280, maxi(1, roundi(1280.0 * float(img.get_height()) / float(img.get_width()))), Image.INTERPOLATE_BILINEAR)
		parts.append(img)
		total_h += img.get_height()
	if not parts.is_empty():
		var sheet := Image.create(1280, total_h, false, Image.FORMAT_RGBA8)
		var y := 0
		for img in parts:
			sheet.blit_rect(img, Rect2i(0, 0, img.get_width(), img.get_height()), Vector2i(0, y))
			y += img.get_height()
		sheet.save_png(_out.path_join("sheet_fan_more.png"))
	print("contact sheets written to ", _out)


func _load_png(name: String) -> Image:
	var img := Image.load_from_file(_out.path_join("way_%s.png" % name))
	if img == null:
		push_warning("missing capture way_%s.png" % name)
		return null
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	return img


func _rebuild_roads(roads: Array) -> void:
	_world._roads.replace(roads)
	_world._roads.prepare_network()
	_world._traffic.adopt_network()
	await _settled(_view)


func _place_subjects() -> void:
	_car.position = Vector2(550, 413)
	_car.rotation = 0.0
	if _bus != null and is_instance_valid(_bus):
		_bus.position = Vector2(850, 387)
		_bus.rotation = PI


func _shot(name: String, style: String, offer: Dictionary, chase: bool, screen: String) -> void:
	_offer = offer.duplicate(true)
	_view._way_arrows.layout_style = style
	root.size = SCREENS[screen]
	await _frames(3)
	_view._resize()
	if _world.chase_camera != chase:
		_view.toggle_chase()
		await _frames(3)
	_place_subjects()
	_view._snap = true
	_view.refresh_way_arrows()
	_view._way_arrows._animate(0.35)
	await _frames(5)
	_place_subjects()
	_view._snap = true
	await _frames(3)
	var rects: Array = _view._way_arrows.plate_rects()
	print("%s: style %s chase %s screen %s lod %s rects %s" % [name, style, chase, screen, _view.view.model_lod_enabled, str(rects)])
	root.get_texture().get_image().save_png(_out.path_join("way_%s.png" % name))


func _settled(view) -> void:
	for i in 1200:
		await process_frame
		if not view.preparing and i > 5: return
	push_error("The 3D view never finished preparing.")


func _frames(count: int) -> void:
	for i in count:
		await process_frame
		await RenderingServer.frame_post_draw
