extends SceneTree
## Character Art II: real rendered comparisons of person styles O, A, B and C.
## The capture run needs a window (not --headless):
##   godot --path . --script res://tools/character_art_capture.gd -- --out=C:/temp/character-art
## A fast geometry audit without rendering:
##   godot --path . --headless --script res://tools/character_art_capture.gd -- --measure
## `--styles=3` limits the run to some styles, `--tag=before` prefixes the file names, so the
## same shots can be repeated before and after a change of the person model.
## The same summer light, camera framing and clothes colours are used for every style.
const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const View := preload("res://scripts/view3d/world_view.gd")
const CharacterModels := preload("res://scripts/view3d/character_models.gd")
const VIEW_SIZE := Vector2i(960, 720)
const SHIRT := Color("cf825b")
const CAPTURE_STYLE_NAMES := ["O", "A", "B", "C"]

var _out := ""
var _styles: Array = [0, 1, 2, 3]
var _tag := ""
var _viewport: SubViewport
var _view
var _world
var _people: Dictionary = {}
var _group_ids: Array = []
var _wagon_ids: Array = []
var _walk_ids: Array = []
var _bus_ids: Array = []
var _car_ids: Array = []
var _boat_ids: Array = []
var _bus_id := 0
var _car_id := 0
var _detail_id := 0
var _observer_id := 0
var _stage: Node3D
var _stage_origin := Vector3.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): _out = arg.trim_prefix("--out=")
		if arg.begins_with("--tag="): _tag = arg.trim_prefix("--tag=") + "-"
		if arg.begins_with("--styles="):
			_styles = []
			for part in arg.trim_prefix("--styles=").split(","): _styles.append(int(part))
	if "--measure" in OS.get_cmdline_user_args():
		await _measure()
		quit()
		return
	if _out.is_empty():
		push_error("Missing --out=<directory>")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	await _capture()
	quit()


## Prints the exact merged-mesh triangles, surfaces and AABB of every style, LOD and cap.
func _measure() -> void:
	var view = View.new()
	view.model_lod_enabled = true
	root.add_child(view)
	await process_frame
	view.model_lod.configure(view)
	for style in [0, 1, 2, 3]:
		view.options.character_style = style
		for lod in 3:
			for cap in [false, true]:
				view.christmas = cap
				var template: Dictionary = view.model_lod.mesh("person", SHIRT, lod)
				var mesh: Mesh = template.mesh
				var aabb: AABB = mesh.get_aabb()
				var colors: PackedColorArray = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
				var exact := 0
				for colour in colors:
					if colour.is_equal_approx(SHIRT): exact += 1
				print("MEASURE style=%d lod=%d cap=%d tris=%d surfaces=%d mat=%s clothes=%d aabb_pos=(%.4f,%.4f,%.4f) aabb_size=(%.4f,%.4f,%.4f)" % [
					style, lod, int(cap), _triangles(mesh), mesh.get_surface_count(), template.material == view.vertex_material(),
					exact, aabb.position.x, aabb.position.y, aabb.position.z, aabb.size.x, aabb.size.y, aabb.size.z])
	view.queue_free()
	await process_frame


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
	await process_frame
	for style in _styles:
		await _capture_style(style)
	for style in _styles:
		await _capture_without_lod(style)
	for style in _styles:
		await _capture_seasons(style)
	_print_summary()


## A straight line, a station with a platform, a train and a footpath around it; a road with a
## bus and a car and a pond with a rowing boat, each with two seated passengers.
func _build_world() -> void:
	var track := Main.Track.new()
	var curve := Curve2D.new()
	curve.add_point(Vector2(100, 400))
	curve.add_point(Vector2(1100, 400))
	track.use_curve(curve, false)
	_world._track_layer.add_child(track)
	_world._tracks.append(track)
	_world._network.refresh()
	_world._walkways.replace([PackedVector2Array([Vector2(380, 470), Vector2(980, 470)])])
	_world._select_tool(Main.Toolbar.Action.STATION)
	_world._begin_station_placement(Vector2(600, 400))
	_world._finish_station_placement()
	_world._place_train(Vector2(560, 400))
	var train = _world._trains[0] if not _world._trains.is_empty() else null
	if train != null:
		train.set_stopped(true)
		for car in train.cars: car.set_process(false)
	var station = _world._station
	if station != null:
		var spots: Array = station.helper_spots()
		for i in spots.size():
			_add_person(station, spots[i], i, _group_ids)
	for i in 3:
		_add_ground_person(Vector2(450 + i * 130, 470), i + 6, _walk_ids)
	# One isolated figure is the close-up subject for the front, three-quarter, back and cap shots.
	var detail := _add_ground_person(Vector2(930, 470), 11, [])
	_detail_id = detail.get_instance_id()
	if train != null:
		for i in range(1, mini(4, train.cars.size())):
			_add_person(train.cars[i], Vector2.ZERO, i + 1, _wagon_ids)
	# The observer for the figure-eye shot stands where the footpath meets the platform.
	var observer := _add_ground_person(Vector2(600, 470), 9, [])
	_observer_id = observer.get_instance_id()
	_seat_vehicles()
	_seat_boat()
	_world._toolbar.close_menus()
	_world.visible = false


## A bus and a car on a short road below the footpath, both full.
func _seat_vehicles() -> void:
	_world._roads.replace([PackedVector2Array([Vector2(100, 600), Vector2(760, 600)])])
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
		if row[0] == Main.Toolbar.Action.BUS: _bus_id = car.get_instance_id()
		else: _car_id = car.get_instance_id()
		for i in car.seats.size():
			var item := _add_person(car.seats[i], Vector2.ZERO, i + 3 + row[2].size(), row[2])
			car.seats[i].load_item = item


## A rowing boat on a pond north of the line, both seats taken.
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
	for seat in Main.Boat.SEAT_LOCALS.size():
		var item := Main.Cargo.new()
		item.character_kind = "person"
		item.person_color = _world.TRAIN_COLORS[(seat + 4) % _world.TRAIN_COLORS.size()]
		boat.add_child(item)
		item.place(boat, Main.Boat.SEAT_LOCALS[seat], false)
		boat.seat_item(item, seat)
		_world._cargo.append(item)
		_boat_ids.append(item.get_instance_id())


func _add_person(parent: Node2D, at: Vector2, colour_index: int, ids: Array) -> Node2D:
	var item := Main.Cargo.new()
	item.character_kind = "person"
	item.person_color = _world.TRAIN_COLORS[colour_index % _world.TRAIN_COLORS.size()]
	_world._cargo_layer.add_child(item)
	_world._cargo.append(item)
	item.place(parent, at, false)
	ids.append(item.get_instance_id())
	return item


func _add_ground_person(at: Vector2, colour_index: int, ids: Array) -> Node2D:
	var item := Main.Cargo.new()
	item.character_kind = "person"
	item.person_color = _world.TRAIN_COLORS[colour_index % _world.TRAIN_COLORS.size()]
	_world._cargo_layer.add_child(item)
	item.position = at
	_world._cargo.append(item)
	ids.append(item.get_instance_id())
	return item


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
	_stage_origin = _view.point(Vector2(1020, 660))
	_stage = Node3D.new()
	_stage.position = _stage_origin
	_view.add_child(_stage)
	var board := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.5, 0.2, 1.2)
	board.mesh = box
	board.position = Vector3(0, 0.0, 0)
	board.material_override = _view.material(Color("d9c9a8"))
	_stage.add_child(board)


func _capture_style(style: int) -> void:
	var tag: String = CAPTURE_STYLE_NAMES[style]
	_view.options.character_style = style
	await _view.rebuild(_world.world_state)
	_view.christmas = false
	_view.sync()
	await _settle_lod()
	# An isolated person on the footpath is the close-up subject.
	var subject: Node3D = _view.payloads.get(_detail_id)
	if subject == null: return
	var base: Vector3 = subject.global_position
	await _shoot(tag, "detail-front", base + Vector3(0.88, 0.34, 0.0), base + Vector3(0, 0.29, 0))
	await _shoot(tag, "detail-three-quarter", base + Vector3(0.66, 0.38, 0.66), base + Vector3(0, 0.29, 0))
	await _shoot(tag, "detail-back", base + Vector3(-0.88, 0.34, 0.0), base + Vector3(0, 0.29, 0))
	# Platform group, from a little above the track so the waiting people read clearly.
	var group := _centre(_group_ids, 0.3)
	await _shoot(tag, "platform-group", group + Vector3(1.7, 1.1, 2.6), group + Vector3(0, 0.02, 0))
	# The same group from about 3.5 m, the far end of LOD 0, where small details turn to dots.
	await _shoot(tag, "group-far", group + Vector3(3.3, 0.9, 0.6), group + Vector3(0, 0.05, 0))
	# Passengers in the wagons: look into the middle car from its open side.
	var wagon := _centre(_wagon_ids, 0.0)
	await _shoot(tag, "wagon", wagon + Vector3(0.8, 0.62, 1.25), wagon + Vector3(0, 0.15, 0))
	await _shoot(tag, "wagon-side", wagon + Vector3(0.0, 0.42, 1.6), wagon + Vector3(0, 0.3, 0))
	_print_wagon(style)
	# People walking on the footpath.
	var walk := _centre(_walk_ids, 0.3)
	await _shoot(tag, "walkway", walk + Vector3(1.3, 0.7, 2.0), walk)
	# The real first-person camera of another figure, at FIGURE_EYE_HEIGHT.person.
	if _view.payloads.has(_observer_id):
		var observer: Node3D = _view.payloads[_observer_id]
		_view.set_cab_subject(_observer_id)
		var eye: Vector3 = observer.global_position + Vector3(0, 0.46, 0)
		await _shoot(tag, "figure-eye", eye, group, 0.46)
		# The eye is inside the figure's own head; the view hides that figure (layer 2), so
		# neither the head nor the hair can show in its first-person camera.
		var own: MeshInstance3D = observer.get_child(0)
		print("FIGURE_EYE style=%d eye_height=0.46 own_layers=%d camera_mask=%d hidden=%s" % [style, own.layers, _view.camera.cull_mask, (own.layers & _view.camera.cull_mask) == 0])
		_view.set_cab_subject(0)
	# Seated passengers: a bus and a car seen from the kerb, and a rowing boat from the shore.
	for row in [["bus", _bus_id, _bus_ids, Vector3(0.75, 0.95, 1.45)], ["car", _car_id, _car_ids, Vector3(0.55, 0.6, 0.95)]]:
		if _view.models.has(row[1]):
			var body: Vector3 = (_view.models[row[1]] as Node3D).global_position
			await _shoot(tag, row[0], body + row[3], _centre(row[2], 0.25))
			# Roof underside: the bus roof box (0.95 - 0.05) and the car roof box of the detail
			# model (0.78 - 0.0375, part scale 0.4 on a 0.02 lift).
			var roof: float = body.y + (0.9 if row[0] == "bus" else 0.02 + 0.4 * 0.7425)
			for id in row[2]:
				var seated: Node3D = _view.payloads.get(id)
				if seated == null: continue
				var top: float = (seated.global_transform * (seated.get_child(0) as MeshInstance3D).mesh.get_aabb()).end.y
				print("ROOF style=%d vehicle=%s head_top=%.3f roof_underside=%.3f clearance=%.3f" % [style, row[0], top, roof, roof - top])
	if not _boat_ids.is_empty():
		# The view reads only boats visible in the 2D tree; the capture hides the 2D world
		# elsewhere, so it is shown for this one shot (the saved image is the 3D viewport).
		_world.visible = true
		_view.sync()
		var seats := _centre(_boat_ids, 0.0)
		await _shoot(tag, "boat", seats + Vector3(0.9, 0.75, 1.1), seats + Vector3(0, 0.18, 0))
		print("BOAT style=%d boats_in_view=%d" % [style, _view._boats.size()])
		_world.visible = false
		_view.sync()
	# The three LODs side by side on the same board and scale.
	await _stage_lods(style)
	# The Christmas cap on the same close-up.
	_view.christmas = true
	_view.sync()
	await _settle_lod()
	base = (_view.payloads[_detail_id] as Node3D).global_position
	await _shoot(tag, "christmas-cap", base + Vector3(1.0, 0.44, 0.0), base + Vector3(0, 0.38, 0))
	_view.christmas = false
	_view.sync()
	# One wide frame holds both the platform and the wagons for the draw-call sample.
	var both := (_centre(_group_ids, 0.3) + _centre(_wagon_ids, 0.55)) * 0.5
	await _place_camera(both + Vector3(2.4, 1.35, 3.4), both + Vector3(0, 0.25, 0))
	await _settle_lod()
	await _frame()
	var draws := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var primitives := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	print("SCENE style=%d draw_calls=%d primitives=%d" % [style, int(draws), int(primitives)])
	await _save(tag, "measure")


## How much of a passenger shows above the side wall of its wagon: the wall top (from the
## far wagon level, which has no posts), the head top and the eye height, all in metres
## above the wagon floor (the passenger's feet).
func _print_wagon(style: int) -> void:
	var eye := 0.455 if style < 2 else _eye_height()
	for id in _wagon_ids:
		var person: Node3D = _view.payloads.get(id)
		if person == null: continue
		var owner_id: int = _view._payload_owners.get(id, 0)
		var wagon: Node3D = _view.models.get(owner_id)
		if wagon == null: continue
		var part: MeshInstance3D = wagon.get_child(0)
		var wall: float = (wagon.global_transform * part.transform * _view.model_lod.mesh("wagon", wagon.get_meta("lod_color"), 2).mesh.get_aabb()).end.y
		var feet: float = person.global_position.y
		var top: float = feet + (person.get_child(0) as MeshInstance3D).mesh.get_aabb().end.y
		print("WAGON style=%d wall_above_feet=%.3f head_top=%.3f eye=%.3f head_above_wall=%.3f eye_above_wall=%.3f" % [style, wall - feet, top - feet, eye, top - wall, feet + eye - wall])
		return


## The painted eye centre of the current person model, from its LOD 0 template (style C):
## the darkest vertices of the face.
func _eye_height() -> float:
	var arrays: Array = _view.model_lod.mesh("person", SHIRT, 0).mesh.surface_get_arrays(0)
	var total := 0.0
	var count := 0
	for i in arrays[Mesh.ARRAY_VERTEX].size():
		var point: Vector3 = arrays[Mesh.ARRAY_VERTEX][i]
		if point.y > 0.38 and point.x > 0.05 and (arrays[Mesh.ARRAY_COLOR][i] as Color).is_equal_approx(Color("3a2c27")) or (arrays[Mesh.ARRAY_COLOR][i] as Color).is_equal_approx(Color("39494d")):
			total += point.y
			count += 1
	return total / maxi(1, count)


## The view without camera LOD (`model_lod_enabled = false`): the close-up and the group.
func _capture_without_lod(style: int) -> void:
	var tag: String = CAPTURE_STYLE_NAMES[style]
	_view.options.character_style = style
	_view.model_lod_enabled = false
	await _view.rebuild(_world.world_state)
	_view.christmas = false
	_view.sync()
	await _frame()
	var subject: Node3D = _view.payloads.get(_detail_id)
	if subject != null:
		var base: Vector3 = subject.global_position
		await _shoot(tag, "nolod-front", base + Vector3(0.66, 0.38, 0.66), base + Vector3(0, 0.29, 0))
	var group := _centre(_group_ids, 0.3)
	await _shoot(tag, "nolod-group", group + Vector3(1.7, 1.1, 2.6), group + Vector3(0, 0.02, 0))
	var person: Node3D = _view.payloads.get(_detail_id)
	if person != null:
		var parts := person.find_children("*", "MeshInstance3D", true, false)
		print("NOLOD style=%d meshes=%d" % [style, parts.size()])
	_view.model_lod_enabled = true
	await _view.rebuild(_world.world_state)
	_view.sync()


## One three-quarter frame of the close-up figure and its neighbours in every season.
func _capture_seasons(style: int) -> void:
	var tag: String = CAPTURE_STYLE_NAMES[style]
	_view.options.character_style = style
	for season in ["winter", "spring", "summer", "autumn"]:
		_world._set_season(season)
		await _view.rebuild(_world.world_state)
		_view.christmas = false
		_view.sync()
		var walk := _centre(_walk_ids, 0.3)
		await _shoot(tag, "season-" + season, walk + Vector3(1.3, 0.7, 2.0), walk)
	_world._set_season("summer")
	await _view.rebuild(_world.world_state)
	_view.sync()


func _stage_lods(style: int) -> void:
	for child in _stage.get_children():
		if child.has_meta("lod_model"): child.queue_free()
	await process_frame
	for lod in 3:
		var template: Dictionary = _view.model_lod.mesh("person", SHIRT, lod)
		var node := MeshInstance3D.new()
		node.mesh = template.mesh
		node.material_override = template.material
		node.position = Vector3(0, 0.1, 0.45 - lod * 0.45)
		node.set_meta("lod_model", true)
		_stage.add_child(node)
	var eye: Vector3 = _stage_origin + Vector3(1.8, 0.5, 0)
	await _shoot(CAPTURE_STYLE_NAMES[style], "lod-compare", eye, _stage_origin + Vector3(0, 0.4, 0))
	# The board and the models are copied for every style; keep the stage clean.
	for child in _stage.get_children():
		if child.has_meta("lod_model"): child.queue_free()
	await process_frame


func _centre(ids: Array, height: float) -> Vector3:
	var sum := Vector3.ZERO
	var count := 0
	for id in ids:
		if _view.payloads.has(id):
			sum += (_view.payloads[id] as Node3D).global_position
			count += 1
	return sum / maxi(1, count) + Vector3(0, height, 0)


func _shoot(tag: String, name: String, eye: Vector3, aim: Vector3, _note := 0.0) -> void:
	await _place_camera(eye, aim)
	await _settle_lod()
	await _save(tag, name)


func _place_camera(eye: Vector3, aim: Vector3) -> void:
	_view.camera.global_position = eye
	_view.camera.look_at(aim, Vector3.UP)
	_view.camera.make_current()
	await process_frame


func _settle_lod() -> void:
	var height := float(_viewport.size.y)
	_view.model_lod.update(height, true)
	var guard := 0
	while _view.model_lod._cursor != 0 and guard < 500:
		_view.model_lod.update(height)
		guard += 1
	_view.sync()


func _frame() -> void:
	await process_frame
	await RenderingServer.frame_post_draw


func _save(tag: String, name: String) -> void:
	await _frame()
	_viewport.get_texture().get_image().save_png(_out.path_join("%s%s-%s.png" % [_tag, name, tag]))


func _print_summary() -> void:
	print("CAPTURE done: styles=O,A,B,C shots=detail-front,detail-three-quarter,detail-back,platform-group,wagon,walkway,figure-eye,bus,car,boat,lod-compare,christmas-cap,measure")
	for style in _styles:
		_view.options.character_style = style
		for lod in 3:
			for cap in [false, true]:
				_view.christmas = cap
				var template: Dictionary = _view.model_lod.mesh("person", SHIRT, lod)
				print("TEMPLATE style=%d lod=%d cap=%d tris=%d aabb_size=(%.4f,%.4f,%.4f)" % [style, lod, int(cap), _triangles(template.mesh), template.mesh.get_aabb().size.x, template.mesh.get_aabb().size.y, template.mesh.get_aabb().size.z])
	_view.christmas = false
	_view.options.character_style = 0


func _triangles(mesh: Mesh) -> int:
	var count := 0
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var indices = arrays[Mesh.ARRAY_INDEX]
		count += (indices.size() if indices != null and not indices.is_empty() else arrays[Mesh.ARRAY_VERTEX].size()) / 3
	return count
