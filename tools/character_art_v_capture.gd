extends SceneTree
## Character Art V-A: seasonal clothing pilot renders and measurements.
##
## Measurements without rendering (headless):
##   godot --headless --path . --script res://tools/character_art_v_capture.gd -- --out=%TEMP%\vlacky-character-art-v\measure --measure
## Real captures need a window (the game view with its lighting, LOD enabled):
##   godot --path . --script res://tools/character_art_v_capture.gd -- --out=%TEMP%\vlacky-character-art-v\raw
## Stages: boards (6 pilot looks x 5 states, front and three-quarter), details
## (winter/autumn close-ups), groups (the six as a group in the real seasonal
## scenes, overhead included) and 2d (the portrait board). `--only=boards,groups`
## limits the run.
const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const View := preload("res://scripts/view3d/world_view.gd")
const Looks := preload("res://scripts/person_looks.gd")
const Outfits := preload("res://scripts/person_outfits.gd")
const Board := preload("res://tools/character_art_iv_board.gd")
const CharacterModels := preload("res://scripts/view3d/character_models.gd")
const VIEW_SIZE := Vector2i(800, 600)
const SHIRT := Color("cf825b")
## (State name, dress) columns of the boards, in calendar order. The legacy
## plain-Christmas dress 1 is measured too (18 looks x 6 dresses x 3 LODs).
const COLUMNS := [["spring", 2], ["summer", 6], ["autumn", 3], ["winter", 4], ["christmas", 5], ["legacy_christmas", 1]]
const BOARD_COLUMNS := [["spring", 2], ["summer", 6], ["autumn", 3], ["winter", 4], ["christmas", 5]]

var _out := ""
var _only: Array = []
var _viewport: SubViewport
var _view
var _world
var _stage: Node3D
var _stage_origin := Vector3.ZERO
var _group_ids: Array = []
var _wagon_ids: Array = []
var _bus_ids: Array = []
var _car_ids: Array = []
var _boat_ids: Array = []
var _capture_names: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): _out = arg.trim_prefix("--out=")
		if arg.begins_with("--only="): _only = Array(arg.trim_prefix("--only=").split(","))
	# The pilot is off in production; only this tool (and the tests) turn it on.
	Outfits.enabled = true
	if _out.is_empty():
		push_error("Missing --out=<directory>")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	if "--measure" in OS.get_cmdline_user_args():
		var measure_ok: bool = await _measure()
		quit(0 if measure_ok else 1)
		return
	await _capture()
	quit()


func _wants(stage: String) -> bool:
	return _only.is_empty() or _only.has(stage)


## Triangles, surfaces, height, chest colour, shape build time and size of every
## pilot look x state x LOD, against the production budgets. Returns false when
## any combination exceeds its budget or the JSON cannot be written, so the
## process exit code carries the verdict.
func _measure() -> bool:
	var view = View.new()
	view.model_lod_enabled = true
	root.add_child(view)
	await process_frame
	view.model_lod.configure(view)
	var budgets := [2500, 500, 100]
	var rows: Array = []
	var ok := true
	for look in Looks.count():
		for column in COLUMNS:
			var state_name: String = column[0]
			var dress: int = column[1]
			for lod in 3:
				var started := Time.get_ticks_usec()
				var shape = CharacterModels.new().person_shape(view, lod, dress, look)
				var shape_ms := (Time.get_ticks_usec() - started) / 1000.0
				var mesh: Mesh = shape.variant(SHIRT)
				var arrays: Array = mesh.surface_get_arrays(0)
				var box: AABB = mesh.get_aabb()
				var triangles := _triangles(mesh)
				var chest := _chest_exact(arrays[Mesh.ARRAY_VERTEX], arrays[Mesh.ARRAY_COLOR], SHIRT, lod)
				var within: bool = triangles <= budgets[lod]
				if not within:
					ok = false
				var entry: Dictionary = view.model_lod.mesh("person", SHIRT, lod, look, dress)
				var material = entry.get("material")
				var shared_opaque := false
				if material is BaseMaterial3D:
					shared_opaque = material.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
				rows.append({
					"look": look, "name": Looks.look(look).name, "state": state_name, "dress": dress, "lod": lod,
					"triangles": triangles, "budget": budgets[lod], "within_budget": within,
					"surfaces": mesh.get_surface_count(), "shared_opaque_material": shared_opaque,
					"height": box.position.y + box.size.y, "aabb_size": [box.size.x, box.size.y, box.size.z],
					"aabb_position": [box.position.x, box.position.y, box.position.z],
					"chest_exact": chest, "shape_ms": shape_ms, "shape_bytes": shape.bytes(),
				})
				print("MEASURE look=%d %s state=%s dress=%d lod=%d tris=%d/%d height=%.3f chest=%d ms=%.2f bytes=%d" % [
					look, Looks.look(look).name, state_name, dress, lod, triangles, budgets[lod], box.position.y + box.size.y, chest, shape_ms, shape.bytes()])
	var path := _out.path_join("measure.json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("Could not write " + path)
		ok = false
	else:
		file.store_string(JSON.stringify({"engine": Engine.get_version_info().string, "rows": rows}, "\t"))
		file.close()
	print("MEASURE done ok=%s rows=%d -> %s" % [str(ok), rows.size(), path])
	view.queue_free()
	await process_frame
	return ok


func _capture() -> void:
	_world = await Support.fresh_world(self, null)
	_world.automatic_updates_enabled = false
	_world.set_simulation_paused(true)
	_world._soundscape.set_enabled(false)
	_world._set_appearance("light")
	_world._set_evening(false)
	_world._set_weather("clear")
	_world._set_season("summer")
	_build_world()
	await _make_view()
	if _wants("boards"): await _capture_boards()
	if _wants("details"): await _capture_details()
	if _wants("lods"): await _capture_lods()
	if _wants("groups"): await _capture_groups()
	if _wants("vehicles"): await _capture_vehicles()
	if _wants("2d"): await _capture_2d()
	print("CAPTURE done: ", _capture_names)
	_view.queue_free()
	_world.queue_free()
	_viewport.queue_free()
	await process_frame
	await process_frame
	await create_timer(0.3).timeout


## A straight line, a station with a platform and a stopped train; the six pilot
## figures stand in a row on the platform (the group shots use the real scene).
func _build_world() -> void:
	var track := Main.Track.new()
	var curve := Curve2D.new()
	curve.add_point(Vector2(100, 400))
	curve.add_point(Vector2(1100, 400))
	track.use_curve(curve, false)
	_world._track_layer.add_child(track)
	_world._tracks.append(track)
	_world._network.refresh()
	_world._walkways.replace([PackedVector2Array([Vector2(360, 470), Vector2(1000, 470)])])
	_world._select_tool(Main.Toolbar.Action.STATION)
	_world._begin_station_placement(Vector2(600, 400))
	_world._finish_station_placement()
	_world._place_train(Vector2(560, 400))
	if not _world._trains.is_empty():
		_world._trains[0].set_stopped(true)
		for car in _world._trains[0].cars: car.set_process(false)
		for i in range(1, mini(4, _world._trains[0].cars.size())):
			_add_person(_world._trains[0].cars[i], Vector2.ZERO, i + 2, _wagon_ids, [12, 17, 8][i - 1])
	_seat_vehicles()
	_seat_boat()
	var station = _world._station
	for i in Outfits.PILOT_LOOKS.size():
		var at := Vector2(-125 + i * 50, -48)
		var item := Main.Cargo.new()
		item.character_kind = "person"
		item.person_color = _world.TRAIN_COLORS[i % _world.TRAIN_COLORS.size()]
		item.look = Outfits.PILOT_LOOKS[i]
		_world._cargo_layer.add_child(item)
		_world._cargo.append(item)
		item.place(station, at, false)
		_group_ids.append(item.get_instance_id())
	_world._toolbar.close_menus()
	_world.visible = false


func _add_person(parent: Node2D, at: Vector2, colour_index: int, ids: Array, look: int) -> Node2D:
	var item := Main.Cargo.new()
	item.character_kind = "person"
	item.person_color = _world.TRAIN_COLORS[colour_index % _world.TRAIN_COLORS.size()]
	item.look = look % Looks.count()
	_world._cargo_layer.add_child(item)
	_world._cargo.append(item)
	item.place(parent, at, false)
	ids.append(item.get_instance_id())
	return item


## A bus and a car on a road, every seat filled with winter-relevant looks
## (pigtails, bun, long hair, hat and beard among them).
func _seat_vehicles() -> void:
	_world._roads.replace([PackedVector2Array([Vector2(100, 600), Vector2(760, 600)])])
	var seat_looks := [10, 6, 12, 17, 4, 2, 8, 0]
	for row in [[Main.Toolbar.Action.BUS, 260.0, _bus_ids], [Main.Toolbar.Action.CAR, 560.0, _car_ids]]:
		var before: int = _world._cars.size()
		_world._select_tool(row[0])
		_world._place_car(Vector2(row[1], 613))
		if _world._cars.size() == before:
			push_error("Capture: the vehicle was not placed")
			continue
		var car = _world._cars[-1]
		car.stopped = true
		car.set_process(false)
		for i in car.seats.size():
			var item := _add_person(car.seats[i], Vector2.ZERO, i + 3 + row[2].size(), row[2], seat_looks[(i + row[2].size()) % seat_looks.size()])
			car.seats[i].load_item = item


func _seat_boat() -> void:
	var shore := PackedVector2Array()
	for i in 40: shore.append(Vector2(760, 200) + Vector2.from_angle(TAU * i / 40.0) * Vector2(190, 110))
	_world._streams.lakes.append(shore)
	_world._streams.refresh()
	_world._select_tool(Main.Toolbar.Action.HAND)
	_world._place_boat(Vector2(760, 200))
	if _world._boats.is_empty():
		push_error("Capture: the boat was not placed")
		return
	var boat = _world._boats[-1]
	boat.set_process(false)
	var boat_looks := [12, 17, 2, 16]
	for seat in Main.Boat.SEAT_LOCALS.size():
		var item := Main.Cargo.new()
		item.character_kind = "person"
		item.person_color = _world.TRAIN_COLORS[(seat + 4) % _world.TRAIN_COLORS.size()]
		item.look = boat_looks[seat % boat_looks.size()]
		boat.add_child(item)
		item.place(boat, Main.Boat.SEAT_LOCALS[seat], false)
		boat.seat_item(item, seat)
		_world._cargo.append(item)
		_boat_ids.append(item.get_instance_id())


## LOD 0/1/2 of the same dressed figures side by side (individual cells).
func _capture_lods() -> void:
	_world.visible = false
	for row in [[8, 4, "railway-winter"], [0, 5, "c-christmas"], [12, 4, "slecna-winter"]]:
		for lod in 3:
			_stage_one(row[0], row[1], lod)
			await _shoot_stage("lodcompare-%s-lod%d" % [row[2], lod], Vector3(0.95, 0.42, 0.0))
	_stage_clear()


## Winter and Christmas passengers in the train, bus, car and boat: the new
## caps and coats must not clip through roofs or seats (known older issues
## stay separate, see the study).
func _capture_vehicles() -> void:
	_world.visible = true
	_stage_clear()
	for row in [["winter", false, "winter"], ["winter", true, "christmas"]]:
		await _set_world_season(row[0], row[1])
		var tag: String = row[2]
		var wagon := _centre(_wagon_ids, 0.3)
		await _shoot("vehicle-%s-train" % tag, wagon + Vector3(1.4, 1.1, 2.0), wagon + Vector3(0, 0.05, 0), 55.0)
		var bus := _centre(_bus_ids, 0.3)
		await _shoot("vehicle-%s-bus" % tag, bus + Vector3(1.6, 1.3, 2.2), bus + Vector3(0, 0.05, 0), 55.0)
		var car := _centre(_car_ids, 0.3)
		await _shoot("vehicle-%s-car" % tag, car + Vector3(1.2, 1.0, 1.8), car + Vector3(0, 0.05, 0), 55.0)
		var seats := _centre(_boat_ids, 0.0)
		await _shoot("vehicle-%s-boat" % tag, seats + Vector3(1.1, 0.9, 1.4), seats + Vector3(0, 0.18, 0), 50.0)
	await _set_world_season("summer", false)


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
	_stage_origin = _view.point(Vector2(1020, 660))
	_stage = Node3D.new()
	_stage.position = _stage_origin
	_view.add_child(_stage)
	var board := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.6, 0.2, 1.3)
	board.mesh = box
	board.position = Vector3(0, 0.0, 0)
	board.material_override = _view.material(Color("d9c9a8"))
	_stage.add_child(board)


## One figure of one look and dress on the stage board. The tint is the look's
## own colour from `TRAIN_COLORS` (the same one the group scenes use), so the
## boards show the variety of the pilot rows, not one brown for all.
func _stage_one(look: int, dress: int, lod := 0) -> void:
	_stage_clear()
	var pilot_index := Outfits.PILOT_LOOKS.find(look)
	var tint: Color = Main.TRAIN_COLORS[(pilot_index if pilot_index >= 0 else look) % Main.TRAIN_COLORS.size()]
	var template: Dictionary = _view.model_lod.mesh("person", tint, lod, look, dress)
	var node := MeshInstance3D.new()
	node.mesh = template.mesh
	node.material_override = template.material
	node.position = Vector3(0, 0.1, 0)
	node.set_meta("look_model", true)
	_stage.add_child(node)


func _stage_clear() -> void:
	for child in _stage.get_children():
		if child.has_meta("look_model"): child.queue_free()


## The contact boards: every look in every state, from the front and from
## three quarters, LOD 0 on the same board and light; plus labels.
func _capture_boards() -> void:
	_world.visible = false
	for column in BOARD_COLUMNS:
		var state_name: String = column[0]
		var dress: int = column[1]
		for look in Looks.count():
			_stage_one(look, dress)
			await _shoot_stage("board-%s-look%02d-front" % [state_name, look], Vector3(0.95, 0.42, 0.0))
			await _shoot_stage("board-%s-look%02d-tq" % [state_name, look], Vector3(0.68, 0.45, 0.68))
	_stage_clear()
	await _compose_board("board-front", "front")
	await _compose_board("board-tq", "tq")


## Close-ups of the winter and autumn headwear, scarf, trim and mittens.
func _capture_details() -> void:
	_world.visible = false
	for column in [[4, "winter"], [3, "autumn"], [6, "summer"]]:
		var dress: int = column[0]
		var state_name: String = column[1]
		for look in Looks.count():
			_stage_one(look, dress)
			await _shoot_stage("detail-%s-look%02d-head" % [state_name, look], Vector3(0.55, 0.62, 0.48), Vector3(0, 0.45, 0.0), 40.0)
			await _shoot_stage("detail-%s-look%02d-torso" % [state_name, look], Vector3(0.55, 0.4, 0.45), Vector3(0, 0.24, 0.0), 44.0)
	_stage_clear()
	# The railway worker at Christmas, both reasonable choices side by side:
	# winter (his railway cap stays) against Christmas (the red cap replaces it).
	_stage_one(8, 4)
	await _shoot_stage("railway-winter", Vector3(0.8, 0.45, 0.0))
	_stage_one(8, 5)
	await _shoot_stage("railway-christmas-santa", Vector3(0.8, 0.45, 0.0))
	_stage_clear()
	await _compose_board("board-details", "detail")


## The composed label board from already rendered cells (rows looks, columns states).
func _compose_board(name: String, kind: String) -> void:
	var cells: Array = []
	if kind == "detail":
		for column in [[3, "winter"], [2, "autumn"], [6, "summer"]]:
			var dress: int = column[0]
			for look in Looks.count():
				for part in ["head", "torso"]:
					var file_name := "detail-%s-look%02d-%s.png" % [column[1], look, part]
					cells.append({"path": _out.path_join(file_name), "label": "%s %s %s" % [Looks.look(look).name, column[1], part]})
	else:
		for look in Looks.count():
			for column in BOARD_COLUMNS:
				var file_name := "board-%s-look%02d-%s.png" % [column[0], look, kind]
				cells.append({"path": _out.path_join(file_name), "label": "%s · %s" % [Looks.look(look).name, column[0]]})
	var columns := 5 if kind != "detail" else 6
	var cell := Vector2(300, 235) if kind != "detail" else Vector2(260, 215)
	var rows := ceili(cells.size() / columns)
	var sheet := Vector2i(int(44 + columns * cell.x), int(92 + rows * cell.y))
	var viewport := SubViewport.new()
	viewport.size = sheet
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var board = Board.new()
	viewport.add_child(board)
	board.configure("Character Art V-B – všech 18 vzhledů podle období", "řádky: vzhledy · sloupce: jaro, léto, podzim, zima, Vánoce", cells, columns, cell, sheet)
	await process_frame
	await RenderingServer.frame_post_draw
	await process_frame
	viewport.get_texture().get_image().save_png(_out.path_join(name + ".png"))
	_capture_names.append(name + ".png")
	board.queue_free()
	viewport.queue_free()
	await process_frame


## Switch the real world to a season (and Christmas) and rebuild the view, so
## the group shots show the figures in the actual seasonal scene and lighting.
func _set_world_season(season: String, christmas: bool) -> void:
	var started := Time.get_ticks_msec()
	_world._set_season(season)
	_world.set_calendar_month(12 if christmas else 1)
	_world._set_christmas(christmas)
	await _view.rebuild(_world.world_state)
	var dress: int = Outfits.dress_for(_view.season, _view.christmas)
	var poses: Array = _view.source.read_payloads()
	var frames := 0
	var longest_batch_us := 0
	for i in 900:
		if _view.model_lod.pending_person_shapes(poses, dress) == 0: break
		var batch_started := Time.get_ticks_usec()
		_view.sync()
		longest_batch_us = maxi(longest_batch_us, int(Time.get_ticks_usec() - batch_started))
		frames += 1
		await process_frame
	_view.sync()
	await process_frame
	print("SEASONSWITCH to=%s christmas=%s dress=%d frames=%d ms=%d longest_batch_ms=%.2f" % [season, str(christmas), dress, frames, Time.get_ticks_msec() - started, longest_batch_us / 1000.0])


## The six pilot figures as a group on the platform: summer and winter scenes,
## the Christmas scene and the usual game overhead view in autumn and winter.
func _capture_groups() -> void:
	_world.visible = true
	_stage_clear()
	for row in [["summer", false, "group-summer"], ["autumn", false, "group-autumn"], ["winter", false, "group-winter"], ["winter", true, "group-christmas"]]:
		await _set_world_season(row[0], row[1])
		var group := _centre(_group_ids, 0.3)
		await _shoot(row[2], group + Vector3(2.6, 1.7, 4.6), group + Vector3(0, 0.02, 0), 58.0)
		_print_lods(row[2])
	for row in [["autumn", "overhead-autumn"], ["winter", "overhead-winter"]]:
		await _set_world_season(row[0], false)
		var group := _centre(_group_ids, 0.3)
		await _shoot(row[1], group + Vector3(0.0, 3.4, 3.4), group + Vector3(0, 0, 0), 55.0)
		_print_lods(row[1])
	await _set_world_season("summer", false)


func _print_lods(name: String) -> void:
	var levels := {}
	for id in _group_ids:
		if _view.payloads.has(id):
			var level: int = _view.payloads[id].get_meta("lod_level", -1)
			levels[level] = int(levels.get(level, 0)) + 1
	print("LODS %s %s" % [name, str(levels)])


func _capture_2d() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1700, 3260)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var grid: Node2D = load("res://tools/character_art_v_2d.gd").new()
	viewport.add_child(grid)
	await _frames(4)
	viewport.get_texture().get_image().save_png(_out.path_join("board-2d.png"))
	_capture_names.append("board-2d.png")
	grid.queue_free()
	viewport.queue_free()
	await process_frame


func _centre(ids: Array, height: float) -> Vector3:
	var sum := Vector3.ZERO
	var count := 0
	for id in ids:
		if _view.payloads.has(id):
			sum += (_view.payloads[id] as Node3D).global_position
			count += 1
	return sum / maxi(1, count) + Vector3(0, height, 0)


func _shoot_stage(name: String, offset: Vector3, aim_offset := Vector3(0, 0.38, 0), fov := 50.0) -> void:
	await _shoot(name, _stage_origin + offset, _stage_origin + aim_offset, fov)


func _shoot(name: String, eye: Vector3, aim: Vector3, fov := 50.0) -> void:
	await _place_camera(eye, aim, fov)
	await _settle()
	await _save(name)


func _place_camera(eye: Vector3, aim: Vector3, fov := 50.0) -> void:
	_view.camera.global_position = eye
	_view.camera.look_at(aim, Vector3.UP)
	_view.camera.fov = fov
	_view.camera.make_current()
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


func _save(name: String) -> void:
	await _frame()
	_viewport.get_texture().get_image().save_png(_out.path_join(name + ".png"))
	_capture_names.append(name + ".png")


func _frames(count := 1) -> void:
	for i in count:
		await process_frame
		await RenderingServer.frame_post_draw


func _frame() -> void:
	await process_frame
	await RenderingServer.frame_post_draw


func _chest_exact(vertices: PackedVector3Array, colours: PackedColorArray, shirt: Color, lod: int) -> int:
	var count := 0
	var low := 0.19 if lod == 2 else 0.22
	var high := 0.4 if lod == 2 else 0.3
	for i in vertices.size():
		var point: Vector3 = vertices[i]
		if point.x > 0.04 and absf(point.z) < 0.03 and point.y >= low and point.y <= high and (colours[i] as Color).is_equal_approx(shirt): count += 1
	return count


func _triangles(mesh: Mesh) -> int:
	var count := 0
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var indices = arrays[Mesh.ARRAY_INDEX]
		count += (indices.size() if indices != null and not indices.is_empty() else arrays[Mesh.ARRAY_VERTEX].size()) / 3
	return count
