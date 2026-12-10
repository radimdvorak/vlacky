extends SceneTree
## Character Art IV-C: the final in-game verification board.
##
## Real `Main` world, real game light (no studio fill), `model_lod_enabled = true`.
## Captures: paw-height ground contact with and without the sun shadow, walking on
## a path, a footbridge and a pier, seating behind the real car and bus windows,
## the animal eye view while walking and riding, and the real-distance LOD ladder.
##
##   godot --path . --script res://tools/character_art_iv_verify.gd -- \
##     --out=%TEMP%\vlacky-character-art-iv\verify
##
## Raw PNGs stay in `--out`; the composed board goes to `work/character-art-iv/final-verify.jpg`.
const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const View := preload("res://scripts/view3d/world_view.gd")
const ViewMode := preload("res://scripts/view3d/view_mode.gd")
const WalkwayCrossings := preload("res://scripts/walkway_crossings.gd")
const Board := preload("res://tools/character_art_iv_board.gd")
const KINDS := ["rabbit", "cat", "dog", "turtle", "deer"]
const KIND_NAMES := {"rabbit": "krĂˇlĂ­ÄŤek", "cat": "koÄŤiÄŤka", "dog": "pejsek", "turtle": "Ĺľelva", "deer": "srnka"}
const VIEW_SIZE := Vector2i(960, 540)
const BOARD_SIZE := Vector2i(1220, 1150)
const BOARD_CELL := Vector2(390, 260)

var _out := ""
var _repo := "res://work/character-art-iv"
var _world
var _view
var _viewport
var _cells: Array = []
var _captures: Array = []
var _car
var _bus
var _pier
var _lod_report: Dictionary = {}
var _eye_ride_riders: Array = []
var _support_report: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): _out = arg.trim_prefix("--out=")
		if arg.begins_with("--repo="):
			_repo = arg.trim_prefix("--repo=")
			if not _repo.is_absolute_path(): _repo = "res://" + _repo
	if _out.is_empty():
		push_error("Missing --out=<directory>")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_repo))
	_world = await Support.fresh_world(self, null)
	_world.automatic_updates_enabled = false
	_world.set_simulation_paused(true)
	_world._soundscape.set_enabled(false)
	_world._set_appearance("light")
	_world._set_evening(false)
	_world._set_weather("clear")
	_world._set_season("summer")
	await _build_fixture()
	await _make_view()
	await _verify_support_matrix()
	await _capture_ground()
	await _capture_walks()
	await _capture_seats()
	await _capture_eye_walk()
	await _capture_eye_ride()
	await _capture_lods()
	await _compose()
	print("VERIFY done: ", _cells.size(), " cells, lod ", JSON.stringify(_lod_report))
	_view.queue_free()
	_world.queue_free()
	_viewport.queue_free()
	await process_frame
	await create_timer(0.3).timeout
	quit()


## A road for the two vehicles, a stream with a real footbridge, a lake with a
## pier and a plain walkway for the ground and eye views. No studio stage.
func _build_fixture() -> void:
	_world._roads.replace([PackedVector2Array([Vector2(100, 600), Vector2(1100, 600)])])
	_world._select_tool(Main.Toolbar.Action.CAR)
	_world._place_car(Vector2(400, 613))
	_world._select_tool(Main.Toolbar.Action.BUS)
	_world._place_car(Vector2(620, 613))
	_world._streams.replace([PackedVector2Array([Vector2(240, 200), Vector2(240, 355)])])
	_world._streams.lakes.append(PackedVector2Array([
		Vector2(160, 730), Vector2(660, 730), Vector2(660, 1050), Vector2(160, 1050)]))
	_world._streams.refresh()
	_world._place_boat(Vector2(260, 880))
	_world._walkways.replace([
		PackedVector2Array([Vector2(140, 300), Vector2(340, 300)]),
		PackedVector2Array([Vector2(700, 700), Vector2(1020, 700)]),
	])
	_pier = Main.Pier.new()
	_pier.world = _world
	_pier.position = Vector2(360, 880)
	_world.add_child(_pier)
	_world._features.append(_pier)
	Support.settle_animations(self)
	await process_frame
	_car = _world._cars[0] if _world._cars.size() > 0 else null
	_bus = _world._cars[1] if _world._cars.size() > 1 else null
	if _car == null or _bus == null or _world._boats.is_empty():
		push_error("Verify fixture did not build the car, bus and boat")
	if _car != null: _car.speed_scale = 2.0


func _make_view() -> void:
	_viewport = SubViewport.new()
	_viewport.size = VIEW_SIZE
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_view = View.new()
	_view.model_lod_enabled = true
	_viewport.add_child(_view)
	await process_frame
	await _view.rebuild(_world.world_state)
	_view.set_animal_style(3)
	_view.sync()
	await _settle()


## An animal on the ground, an optional walk, and the board label. Parent is the
## cargo layer, a vehicle seat, the pier or a boat, exactly as in the game.
func _add_animal(kind: String, parent: Node2D, local: Vector2, walk_target := Vector2.INF, duration := 2.0) -> Main.Cargo:
	var item := Main.Cargo.new()
	item.character_kind = kind
	_world._cargo_layer.add_child(item)
	_world._cargo.append(item)
	item.place(parent, local, false)
	if walk_target != Vector2.INF:
		item.walk_to(walk_target, duration)
	return item


func _drop(items: Array) -> void:
	for item in items:
		if is_instance_valid(item):
			_world._cargo.erase(item)
			item.queue_free()
	_view.sync()
	await _settle()


## Every species on every real walking surface, standing and mid-walk: support kind,
## deck height and the model's own feet must agree. The board shows one example of
## each; this matrix covers the other species without adding twelve more cells.
func _verify_support_matrix() -> void:
	var bridge := Vector2(240, 300)
	var bridge_height: float = WalkwayCrossings.footbridge_height(_world._walkways.crossings.bridges, bridge)
	for kind in KINDS:
		await _support_row(kind, "path", _world._cargo_layer, Vector2(720, 700), "", 0.0, Vector2(720, 700), Vector2(760, 700))
		await _support_row(kind, "footbridge", _world._cargo_layer, bridge, "deck", bridge_height, bridge + Vector2(-4, 0), bridge + Vector2(4, 0))
		await _support_row(kind, "pier", _pier, Vector2.ZERO, "pier", 0.198, Vector2(-4, 0), Vector2(4, 0))
	var failed := 0
	for row in _support_report:
		if not row.ok: failed += 1
	print("VERIFY support ", JSON.stringify(_support_report))
	if failed > 0:
		push_error("Animal support matrix failed in %d rows" % failed)


func _support_row(kind: String, surface: String, parent: Node2D, at: Vector2, support: String, height: float, walk_from := Vector2.INF, walk_to := Vector2.INF) -> void:
	# A standing row first; a walking row afterwards when the surface asks for it.
	var item := _add_animal(kind, parent, at)
	_view.sync()
	await _settle()
	_record_support(kind, surface + "-stand", item, support, height)
	await _drop([item])
	if walk_from != Vector2.INF and walk_to != Vector2.INF:
		var walker := _add_animal(kind, parent, walk_from, walk_to, 1.5)
		await _advance(0.3)
		_record_support(kind, surface + "-walk", walker, support, height, true)
		await _drop([walker])


func _record_support(kind: String, surface: String, item: Main.Cargo, support: String, height: float, moving := false) -> void:
	var id: int = item.get_instance_id()
	var pose = _view.pose_for(id)
	var frame: Transform3D = _view.figure_frame(pose) if pose != null else Transform3D.IDENTITY
	var feet: float = frame.origin.y
	var model_y: float = (_view.payloads[id] as Node3D).position.y
	var actual_support: String = pose.support_kind if pose != null else "missing"
	var actual_height: float = pose.height if pose != null else -1.0
	var ok: bool = pose != null and actual_support == support and absf(actual_height - height) < 0.002 and absf(feet - height) < 0.002
	if moving: ok = ok and item.is_moving()
	_support_report.append({"kind": kind, "surface": surface, "support": actual_support,
		"height": snappedf(actual_height, 0.001), "feet": snappedf(feet, 0.001),
		"model_y": snappedf(model_y, 0.001), "moving": item.is_moving(), "ok": ok})


## Paw-height side view of all five species on the real walkway; the second frame
## removes the sun shadow so a floating foot would be obvious.
func _capture_ground() -> void:
	var items: Array = []
	for i in KINDS.size():
		items.append(_add_animal(KINDS[i], _world._cargo_layer, Vector2(760 + i * 24, 700)))
	_view.sync()
	await _settle()
	var eye: Vector3 = _view.point(Vector2(808, 850), 0.10)
	var aim: Vector3 = _view.point(Vector2(808, 700), 0.12)
	await _shoot("verify-ground-shadow", eye, aim, 45.0)
	_cells.append({"path": _out.path_join("verify-ground-shadow.png"), "label": "Dotyk zemÄ› Â· se stĂ­nem, vĂ˝Ĺˇka tlapky"})
	_view.sun.shadow_enabled = false
	_view.fake_shadows = false
	_view.fake_shadows_visible = false
	await _shoot("verify-ground-plain", eye, aim, 45.0)
	_cells.append({"path": _out.path_join("verify-ground-plain.png"), "label": "Dotyk zemÄ› Â· bez stĂ­nu"})
	_view.sun.shadow_enabled = true
	await _drop(items)


## The same real surfaces the child walks on: the plain path, the plank deck over
## the stream and the pier on the lake. The pose support is asserted, not assumed.
func _capture_walks() -> void:
	var rabbit := _add_animal("rabbit", _world._cargo_layer, Vector2(700, 700), Vector2(980, 700), 2.5)
	await _advance(1.2)
	var moving := rabbit.is_moving()
	var path_at: Vector3 = _view.payloads[rabbit.get_instance_id()].global_position
	await _shoot("verify-walk-path", path_at + Vector3(0.0, 0.34, 1.7), path_at + Vector3(0.0, 0.22, 0.0), 45.0)
	_cells.append({"path": _out.path_join("verify-walk-path.png"), "label": "ChĹŻze po cestÄ› Â· is_moving %s" % ("ano" if moving else "ne")})
	await _drop([rabbit])

	var deer := _add_animal("deer", _world._cargo_layer, Vector2(195, 300), Vector2(285, 300), 2.0)
	await _advance(0.9)
	var pose = _view.pose_for(deer.get_instance_id())
	var on_bridge: bool = pose != null and pose.support_kind == "deck" and pose.height > 0.04
	var bridge_at: Vector3 = _view.payloads[deer.get_instance_id()].global_position
	await _shoot("verify-walk-bridge", bridge_at + Vector3(0.0, 0.72, 2.2), bridge_at + Vector3(0.0, 0.24, 0.0), 45.0)
	_cells.append({"path": _out.path_join("verify-walk-bridge.png"), "label": "ChĹŻze po lĂˇvce Â· %s" % ("na palubÄ›" if on_bridge else "mimo palubu")})
	await _drop([deer])

	var turtle := _add_animal("turtle", _pier, Vector2(-40, -8), Vector2(40, 8), 2.0)
	await _advance(1.0)
	var pier_pose = _view.pose_for(turtle.get_instance_id())
	var on_pier: bool = pier_pose != null and pier_pose.support_kind == "pier"
	var pier_at: Vector3 = _view.payloads[turtle.get_instance_id()].global_position
	await _shoot("verify-walk-pier", pier_at + Vector3(0.0, 0.34, 1.0), pier_at + Vector3(0.0, 0.16, 0.0), 40.0)
	_cells.append({"path": _out.path_join("verify-walk-pier.png"), "label": "ChĹŻze po molu Â· %s" % ("na molu" if on_pier else "mimo molo")})
	await _drop([turtle])


func _ride(vehicle, kinds: Array) -> Array:
	var items: Array = []
	for i in kinds.size():
		var seat = vehicle.seats[i]
		if is_instance_valid(seat.load_item):
			_world._cargo.erase(seat.load_item)
			seat.load_item.free()
		var item := Main.Cargo.new()
		item.character_kind = kinds[i]
		_world._cargo_layer.add_child(item)
		_world._cargo.append(item)
		item.place(seat, Vector2.ZERO, false)
		seat.load_item = item
		items.append(item)
	return items


## The production car and bus keep their real glass; the animals are seen through
## the actual side windows, not a cutaway body.
func _capture_seats() -> void:
	var car_riders := _ride(_car, ["cat", "rabbit"])
	_view.sync()
	await _settle()
	await _shoot("verify-seat-car", _view.point(Vector2(400, 655), 0.48), _view.point(Vector2(400, 613), 0.24), 38.0)
	_cells.append({"path": _out.path_join("verify-seat-car.png"), "label": "Auto Â· skuteÄŤnĂ© sklo, koÄŤiÄŤka a krĂˇlĂ­ÄŤek"})

	_ride(_bus, ["dog", "deer"])
	_view.sync()
	await _settle()
	await _shoot("verify-seat-bus", _view.point(Vector2(620, 674), 0.82), _view.point(Vector2(620, 613), 0.38), 40.0)
	_cells.append({"path": _out.path_join("verify-seat-bus.png"), "label": "Autobus Â· skuteÄŤnĂ© sklo, pejsek a srnka"})
	# Keep the riders for the riding eye view; the car ones are reused below.
	_eye_ride_riders = car_riders


func _capture_eye_walk() -> void:
	var walker := _add_animal("rabbit", _world._cargo_layer, Vector2(770, 700), Vector2(930, 700), 2.5)
	var ahead := _add_animal("cat", _world._cargo_layer, Vector2(960, 700))
	await _advance(1.1)
	var id: int = walker.get_instance_id()
	var pose = _view.pose_for(id)
	var frame: Transform3D = _view.figure_frame(pose)
	var facing: Vector3 = frame.basis.x
	facing.y = 0.0
	facing = facing.normalized()
	var eye: Vector3 = _view.figure_eye_position(pose, frame, ViewMode.FIGURE_EYE_HEIGHT["rabbit"])
	_view.set_cab_subject(id)
	await _shoot("verify-eye-walk", eye, eye + facing, 55.0)
	_view.set_cab_subject(0)
	var moving := walker.is_moving()
	_cells.append({"path": _out.path_join("verify-eye-walk.png"), "label": "Pohled z oÄŤĂ­ Â· chĹŻze po cestÄ› (%s)" % ("v pohybu" if moving else "stojĂ­")})
	await _drop([walker, ahead])


## Unpause the real traffic for the ride, measure the distance the car actually
## travelled, then look through the rabbit's eyes from its seat.
func _capture_eye_ride() -> void:
	if _car == null or _eye_ride_riders.is_empty():
		push_error("No car riders for the riding eye view")
		return
	var start: Vector2 = _car.global_position
	_car.stopped = false
	_car.dwell_remaining = 0.0
	_car.speed_scale = 2.0
	_world.set_simulation_paused(false)
	var travelled: float = 0.0
	for i in 240:
		await process_frame
		travelled = start.distance_to(_car.global_position) * View.SCALE
		if travelled > 1.0:
			break
	_world.set_simulation_paused(true)
	travelled = start.distance_to(_car.global_position) * View.SCALE
	_view.sync()
	await _settle()
	var rider = _eye_ride_riders[1]
	var id: int = rider.get_instance_id()
	var pose = _view.pose_for(id)
	var frame: Transform3D = _view.figure_frame(pose)
	var facing: Vector3 = frame.basis.x
	facing.y = 0.0
	facing = facing.normalized()
	var eye: Vector3 = _view.figure_eye_position(pose, frame, ViewMode.FIGURE_EYE_HEIGHT["rabbit"])
	_view.set_cab_subject(id)
	await _shoot("verify-eye-ride", eye, eye + facing, 55.0)
	_view.set_cab_subject(0)
	_cells.append({"path": _out.path_join("verify-eye-ride.png"), "label": "Pohled z oÄŤĂ­ Â· jĂ­zda autem (%.2f m)" % travelled})
	print("VERIFY ride: car travelled %.3f m" % travelled)
	if travelled < 0.5:
		push_error("The car did not really move for the riding eye view: %.3f m" % travelled)


func _capture_lods() -> void:
	var rabbit := _add_animal("rabbit", _world._cargo_layer, Vector2(1500, 300))
	_view.sync()
	await _settle()
	var id: int = rabbit.get_instance_id()
	var model: Node3D = _view.payloads[id]
	var focus: Vector3 = _view.point(Vector2(1500, 300), 0.31)
	var levels: Array = []
	for distance in [4.0, 5.8, 6.2, 10.0, 16.7, 17.1, 25.0]:
		await _place_lod_camera(focus, distance)
		await process_frame
		_view.model_lod.update(float(VIEW_SIZE.y), true)
		levels.append([distance, int(model.get_meta("lod_level"))])
	_lod_report = {"distances": levels}
	for entry in [[4.0, 0], [10.0, 1], [25.0, 2]]:
		await _place_lod_camera(focus, entry[0])
		await _settle()
		var level: int = int(model.get_meta("lod_level"))
		var raw := "verify-lod-%d" % entry[1]
		await _shoot(raw, _view.camera.global_position, focus, 50.0)
		var crop := _crop_around(raw, model.global_position + Vector3.UP * 0.31, _crop_size(entry[1]))
		var label := "LOD %d Â· %.0f m Â· lod_level %d" % [entry[1], entry[0], level]
		_cells.append({"path": crop, "label": label})
		if level != entry[1]:
			push_error("LOD at %.1f m is %d, expected %d" % [entry[0], level, entry[1]])
	await _drop([rabbit])


func _place_lod_camera(focus: Vector3, distance: float) -> void:
	_view.camera.global_position = focus + Vector3(0.0, 0.30, distance)
	_view.camera.look_at(focus, Vector3.UP)
	_view.camera.fov = 50.0
	_view.camera.make_current()
	await process_frame


func _crop_size(lod: int) -> Vector2i:
	return [Vector2i(250, 155), Vector2i(160, 105), Vector2i(120, 90)][lod]


## The real-distance LOD 2 animal is only a few pixels tall; a nearest-neighbour
## crop keeps the actual rendered silhouette instead of inventing a close-up.
func _crop_around(raw_name: String, world_point: Vector3, size: Vector2i) -> String:
	var source := _out.path_join(raw_name + ".png")
	var image := Image.load_from_file(source)
	if image == null:
		push_error("Missing raw LOD image: " + source)
		return source
	var screen: Vector2 = _view.camera.unproject_position(world_point)
	var left: int = clampi(int(round(screen.x)) - size.x / 2, 0, maxi(0, image.get_width() - size.x))
	var top: int = clampi(int(round(screen.y)) - size.y / 2, 0, maxi(0, image.get_height() - size.y))
	var region := image.get_region(Rect2i(left, top, size.x, size.y))
	var path := _out.path_join(raw_name + "-crop.png")
	region.save_png(path)
	return path


func _shoot(name: String, eye: Vector3, aim: Vector3, fov := 45.0) -> void:
	_view.camera.global_position = eye
	_view.camera.look_at(aim, Vector3.UP)
	_view.camera.fov = fov
	_view.camera.make_current()
	await process_frame
	await _settle()
	await _frame()
	var path := _out.path_join(name + ".png")
	_viewport.get_texture().get_image().save_png(path)
	_captures.append(path)


func _advance(seconds: float) -> void:
	Support.advance_animations(self, seconds)
	await process_frame
	_view.sync()
	await process_frame


func _settle() -> void:
	var height := float(_viewport.size.y)
	_view.model_lod.update(height, true)
	var guard := 0
	while _view.model_lod._cursor != 0 and guard < 500:
		_view.model_lod.update(height)
		guard += 1
	_view.sync()
	await process_frame


func _frame() -> void:
	await process_frame
	await RenderingServer.frame_post_draw


func _compose() -> void:
	var viewport := SubViewport.new()
	viewport.size = BOARD_SIZE
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var board = Board.new()
	board.configure("Character Art IV-C â€“ finĂˇlnĂ­ ovÄ›Ĺ™enĂ­ v reĂˇlnĂ©m Main",
		"LetnĂ­ hernĂ­ svÄ›tlo, bez studiovĂ©ho fillu; skuteÄŤnĂ© postaviÄŤky, vozidla, lĂˇvka a molo.",
		_cells, 3, BOARD_CELL, BOARD_SIZE)
	viewport.add_child(board)
	for i in 4:
		await process_frame
		await RenderingServer.frame_post_draw
	var path := _repo.path_join("final-verify.jpg")
	viewport.get_texture().get_image().save_jpg(path, 0.88)
	_captures.append(path)
	print("VERIFY board: ", path)
	viewport.queue_free()
	await process_frame


