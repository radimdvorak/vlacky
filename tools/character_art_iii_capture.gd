extends SceneTree
## Character Art III: catalogue looks, geometry audit, real renders and a PC manifest.
##
## Geometry audit without rendering:
##   godot --headless --path . --script res://tools/character_art_iii_capture.gd -- --measure
## Captures need a real renderer and a window:
##   godot --path . --script res://tools/character_art_iii_capture.gd -- --out=%TEMP%\vlacky-character-art-iii\raw --manifest=work/benchmarks/character-art-iii-2026-12-08.json
## `--looks=0,2,8` limits the run; `--tag=before` prefixes every file; `--character-variant=G`
## draws a performance variant (display only); `--only=catalogue,lods`
## runs only the named stages (catalogue, lods, details, groups, play, vehicles, christmas,
## winter, nolod, 2d, measure).
const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const View := preload("res://scripts/view3d/world_view.gd")
const ModelLOD := preload("res://scripts/view3d/model_lod.gd")
const CharacterModels := preload("res://scripts/view3d/character_models.gd")
const Looks := preload("res://scripts/person_looks.gd")
const PersonLookAssign := preload("res://scripts/person_look_assign.gd")
const VIEW_SIZE := Vector2i(960, 720)
const SHIRT := Color("cf825b")
const CAP_RED := Color("c8322b")

var _out := ""
var _manifest := ""
var _tag := ""
var _looks: Array = []
var _only: Array = []
var _viewport: SubViewport
var _view
var _world
var _stage: Node3D
var _stage_origin := Vector3.ZERO
var _group_ids: Array = []
var _wagon_ids: Array = []
var _walk_ids: Array = []
var _bus_ids: Array = []
var _car_ids: Array = []
var _boat_ids: Array = []
var _play_ids: Array = []
var _garden_ids: Array = []
var _playground: Node2D
var _garden: Node2D
var _bus_id := 0
var _car_id := 0
var _observer_id := 0
var _metrics: Dictionary = {}
var _capture_names: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): _out = arg.trim_prefix("--out=")
		if arg.begins_with("--manifest="): _manifest = arg.trim_prefix("--manifest=")
		if arg.begins_with("--tag="): _tag = arg.trim_prefix("--tag=") + "-"
		if arg.begins_with("--only="): _only = Array(arg.trim_prefix("--only=").split(","))
		if arg.begins_with("--looks="):
			_looks = []
			for part in arg.trim_prefix("--looks=").split(","): _looks.append(int(part))
	if _looks.is_empty():
		for i in Looks.count(): _looks.append(i)
	# Character Art III performance variants (display only): `--character-variant=G`.
	if not PersonLookAssign.apply_cli(OS.get_cmdline_user_args()):
		push_error("Unknown --character-variant")
		quit(1)
		return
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


## Prints the exact merged-mesh triangles, surfaces, AABB, chest colour and build time of
## every look, LOD and cap. Also the look_for_seed_v1 distribution, cache growth and the
## cost of a colour variant by copying vertex colours against a full template build.
func _measure() -> void:
	var view = View.new()
	view.model_lod_enabled = true
	root.add_child(view)
	await process_frame
	view.model_lod.configure(view)
	var shapes: Dictionary = {}
	for look in Looks.count():
		var look_row := []
		for lod in 3:
			for cap in [false, true]:
				view.christmas = cap
				var template: Dictionary = view.model_lod.mesh("person", SHIRT, lod, look)
				var mesh: Mesh = template.mesh
				var aabb: AABB = mesh.get_aabb()
				var arrays: Array = mesh.surface_get_arrays(0)
				var exact := _chest_exact(arrays[Mesh.ARRAY_VERTEX], arrays[Mesh.ARRAY_COLOR], SHIRT, lod)
				var row := {"lod": lod, "cap": cap, "triangles": _triangles(mesh), "surfaces": mesh.get_surface_count(),
					"material": template.material == view.vertex_material(), "height": aabb.position.y + aabb.size.y,
					"aabb_position": _vec(aabb.position), "aabb_size": _vec(aabb.size), "chest_exact": exact,
					"vertices": arrays[Mesh.ARRAY_VERTEX].size(), "indices": _index_count(arrays)}
				look_row.append(row)
				print("MEASURE look=%d name=%s lod=%d cap=%d tris=%d surfaces=%d mat=%s chest=%d height=%.4f aabb=(%.4f,%.4f,%.4f) size=(%.4f,%.4f,%.4f)" % [
					look, Looks.look(look).name, lod, int(cap), row.triangles, row.surfaces, row.material, exact, row.height,
					aabb.position.x, aabb.position.y, aabb.position.z, aabb.size.x, aabb.size.y, aabb.size.z])
		shapes[look] = look_row
	# The first build of every look, all three levels together, on a cold cache.
	view.christmas = false
	var timings := []
	var shape_timings := []
	var variant_timings := []
	for look in Looks.count():
		var local = ModelLOD.new()
		local.configure(view)
		var started := Time.get_ticks_usec()
		for lod in 3: local.mesh("person", SHIRT, lod, look)
		var ms := (Time.get_ticks_usec() - started) / 1000.0
		timings.append(ms)
		shape_timings.append(local.shape_ms)
		variant_timings.append(local.variant_ms)
		print("BUILD look=%d name=%s ms=%.3f shape_ms=%.3f variant_ms=%.3f" % [look, Looks.look(look).name, ms, local.shape_ms, local.variant_ms])
	var distribution := {}
	for i in 5000:
		var look := Looks.look_for_seed_v1(i)
		distribution[look] = distribution.get(look, 0) + 1
	print("DISTRIBUTION ", distribution)
	print("CACHE look=0 person_templates=", _person_templates(view.model_lod))
	# Cache growth for 10, 50, 200 and 400 passengers, seeded look and cycling colour.
	var growth := {}
	for count in [10, 50, 100, 200, 400]:
		var local = ModelLOD.new()
		local.configure(view)
		local.templates.clear()
		var started := Time.get_ticks_usec()
		for i in count:
			var look := Looks.look_for_seed_v1(9000 + i)
			var colour: Color = Main.TRAIN_COLORS[i % Main.TRAIN_COLORS.size()]
			for lod in 3: local.mesh("person", colour, lod, look)
		var ms := (Time.get_ticks_usec() - started) / 1000.0
		growth[count] = {"templates": _person_templates(local), "shapes": local.person_shape_count(),
			"variants": local.person_variant_count(), "mesh_bytes": _template_bytes(local),
			"cache_bytes": local.person_cache_bytes(), "ms": ms}
		print("GROWTH passengers=%d templates=%d shapes=%d variants=%d bytes=%d cache_bytes=%d ms=%.2f" % [count, growth[count].templates, growth[count].shapes, growth[count].variants, growth[count].mesh_bytes, growth[count].cache_bytes, ms])
	# The whole catalogue in every palette, cold; the same loop again is the warm hit path.
	var cold = ModelLOD.new()
	cold.configure(view)
	var cold_started := Time.get_ticks_usec()
	for look in Looks.count():
		for lod in 3:
			for colour in Main.TRAIN_COLORS: cold.mesh("person", colour, lod, look)
	var cold_ms := (Time.get_ticks_usec() - cold_started) / 1000.0
	var warm_started := Time.get_ticks_usec()
	for look in Looks.count():
		for lod in 3:
			for colour in Main.TRAIN_COLORS: cold.mesh("person", colour, lod, look)
	var warm_ms := (Time.get_ticks_usec() - warm_started) / 1000.0
	_metrics["cold_warm_catalogue"] = {"cold_ms": cold_ms, "warm_ms": warm_ms, "shapes": cold.person_shape_count(),
		"variants": cold.person_variant_count(), "cache_bytes": cold.person_cache_bytes()}
	print("CATALOGUE cold_ms=%.2f warm_ms=%.2f shapes=%d variants=%d cache_bytes=%d" % [cold_ms, warm_ms, cold.person_shape_count(), cold.person_variant_count(), cold.person_cache_bytes()])
	# Copying a built mesh and swapping the exact clothes colour is much cheaper than
	# building the same shapes again. Only the exact base colour is swapped here; a real
	# production recolour would also need the derived shades (trousers, trims) mapped.
	view.christmas = false
	var variant_colour := Color("648fc0")
	var full_ms := []
	var copy_ms := []
	for look in Looks.count():
		var local = ModelLOD.new()
		local.configure(view)
		var started := Time.get_ticks_usec()
		for lod in 3: local.mesh("person", variant_colour, lod, look)
		full_ms.append((Time.get_ticks_usec() - started) / 1000.0)
		started = Time.get_ticks_usec()
		for lod in 3:
			var source: Mesh = view.model_lod.mesh("person", SHIRT, lod, look).mesh
			var arrays: Array = source.surface_get_arrays(0)
			var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR].duplicate()
			for i in colours.size():
				if (colours[i] as Color).is_equal_approx(SHIRT): colours[i] = variant_colour
			arrays[Mesh.ARRAY_COLOR] = colours
			var variant := ArrayMesh.new()
			variant.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			if variant.get_surface_count() != 1: push_error("Colour variant lost its surface")
		copy_ms.append((Time.get_ticks_usec() - started) / 1000.0)
	var full_total := 0.0
	var copy_total := 0.0
	for value in full_ms: full_total += value
	for value in copy_ms: copy_total += value
	_metrics["color_variant"] = {"looks": Looks.count(), "full_build_ms": full_ms, "copy_ms": copy_ms,
		"full_total_ms": full_total, "copy_total_ms": copy_total,
		"full_average_ms": full_total / Looks.count(), "copy_average_ms": copy_total / Looks.count(),
		"note": "Production variants use the stored recipe (`shape_ms` / `variant_ms`); this old copy benchmark swaps only the exact base colour."}
	print("COLOR_VARIANT full_total_ms=%.2f copy_total_ms=%.2f full_avg_ms=%.2f copy_avg_ms=%.2f" % [full_total, copy_total, full_total / Looks.count(), copy_total / Looks.count()])
	_metrics["shapes"] = shapes
	_metrics["build_ms"] = timings
	_metrics["shape_ms"] = shape_timings
	_metrics["variant_ms"] = variant_timings
	_metrics["distribution_5000"] = distribution
	_metrics["cache_growth"] = growth
	_write_manifest()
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
	if _wants("catalogue"): await _capture_catalogue()
	if _wants("lods"): await _capture_lods()
	if _wants("details"): await _capture_details()
	if _wants("groups"): await _capture_groups()
	if _wants("play"): await _capture_play()
	if _wants("vehicles"): await _capture_vehicles()
	if _wants("christmas"): await _capture_christmas()
	if _wants("winter"): await _capture_winter()
	if _wants("nolod"): await _capture_without_lod()
	if _wants("2d"): await _capture_2d()
	if _wants("measure"): await _measure_scene()
	_metrics["captures"] = _capture_names
	_write_manifest()
	print("CAPTURE done: ", _capture_names.size(), " raw images in ", _out)
	_view.queue_free()
	_world.queue_free()
	_viewport.queue_free()
	await process_frame
	await process_frame
	await create_timer(0.3).timeout


## A straight line, a station with a platform, a train, a footpath, a road with a bus
## and a car and a pond with a rowing boat, each with seated passengers.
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
			_add_person(_world._trains[0].cars[i], Vector2.ZERO, i + 2, _wagon_ids, i * 4)
	# Twenty passengers on the platform in two staggered rows, six on the footpath: 26 people.
	var station = _world._station
	for i in 20:
		var row := i / 10
		var at := Vector2(-126 + (i % 10) * 28 + row * 14, -48 - row * 20)
		_add_person(station, at, i, _group_ids, i)
	for i in 6:
		var item := _add_ground_person(Vector2(470 + i * 55, 470), 20 + i, _walk_ids, 20 + i)
		_group_ids.append(item.get_instance_id())
	# The observer for the figure-eye shot stands clear of the footpath group, so no
	# neighbour's head fills the camera.
	var observer := _add_ground_person(Vector2(880, 470), 7, [], 4)
	_observer_id = observer.get_instance_id()
	_seat_vehicles()
	_seat_boat()
	_place_play()
	_world._toolbar.close_menus()
	_world.visible = false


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
			var item := _add_person(car.seats[i], Vector2.ZERO, i + 3 + row[2].size(), row[2], i + 2)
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
	for seat in Main.Boat.SEAT_LOCALS.size():
		var item := Main.Cargo.new()
		item.character_kind = "person"
		item.person_color = _world.TRAIN_COLORS[(seat + 4) % _world.TRAIN_COLORS.size()]
		item.look = 6 + seat * 6
		boat.add_child(item)
		item.place(boat, Main.Boat.SEAT_LOCALS[seat], false)
		boat.seat_item(item, seat)
		_world._cargo.append(item)
		_boat_ids.append(item.get_instance_id())


## A playground and a garden with figures on every slot: the bench, the slide, the swing,
## the carousel and the garden beds, so the catalogue looks are seen at play too.
func _place_play() -> void:
	for row in [[Main.Toolbar.Action.PLAYGROUND, Vector2(250, 215)], [Main.Toolbar.Action.GARDEN, Vector2(1010, 640)]]:
		var before: int = _world._features.size()
		_world._select_tool(row[0])
		_world._begin_feature(row[1])
		_world._finish_feature()
		_world._cancel_feature()
		# A new feature grows in from zero scale; finish that animation before the 3D build.
		Support.settle_animations(self)
		if _world._features.size() == before:
			push_error("Capture: the play feature was not placed")
			continue
		var feature = _world._features[-1]
		if feature.kind == "playground": _playground = feature
		else: _garden = feature
	var looks := [2, 10, 9, 16, 1, 6]
	if _playground != null:
		var slots: Array = Main.Playground.Art.SLOTS.keys()
		for i in slots.size():
			var item := _add_person(_world._cargo_layer, Vector2.ZERO, i + 1, _play_ids, looks[i % looks.size()])
			_playground.attach(item, slots[i])
	if _garden != null:
		var garden_looks := [5, 14, 12]
		var garden_slots := ["bench", "bed_a", "bed_b"]
		for i in garden_slots.size():
			var item := _add_person(_world._cargo_layer, Vector2.ZERO, i + 2, _garden_ids, garden_looks[i])
			_garden.attach(item, garden_slots[i])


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


func _add_ground_person(at: Vector2, colour_index: int, ids: Array, look: int) -> Node2D:
	var item := Main.Cargo.new()
	item.character_kind = "person"
	item.person_color = _world.TRAIN_COLORS[colour_index % _world.TRAIN_COLORS.size()]
	item.look = look % Looks.count()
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


## Front, back and three-quarter renders of every catalogue look on the same board.
func _capture_catalogue() -> void:
	_world.visible = false
	_view.christmas = false
	_view.sync()
	await _settle()
	for look in _looks:
		_stage_one(look, false)
		await _shoot_stage("look-%02d-front" % look, Vector3(0.95, 0.42, 0.0))
		await _shoot_stage("look-%02d-back" % look, Vector3(-0.95, 0.42, 0.0))
		await _shoot_stage("look-%02d-three-quarter" % look, Vector3(0.68, 0.45, 0.68))
	_stage_clear()


## LOD 0, 1 and 2 side by side for every look.
func _capture_lods() -> void:
	for look in _looks:
		for child in _stage.get_children():
			if child.has_meta("lod_model"): child.queue_free()
		await process_frame
		for lod in 3:
			var template: Dictionary = _view.model_lod.mesh("person", SHIRT, lod, look)
			var node := MeshInstance3D.new()
			node.mesh = template.mesh
			node.material_override = template.material
			node.position = Vector3(0, 0.1, 0.48 - lod * 0.48)
			node.set_meta("lod_model", true)
			_stage.add_child(node)
		await _shoot_stage("lod-%02d" % look, Vector3(1.55, 0.55, 0.0), Vector3(0, 0.36, 0.0), 40.0)
		for child in _stage.get_children():
			if child.has_meta("lod_model"): child.queue_free()
		await process_frame


## Close-ups: hairstyles from the front three-quarter and from behind, clothes from the
## front three-quarter, the elderly faces from the front.
func _capture_details() -> void:
	for look in [2, 4, 5, 6, 10, 12, 14, 16, 17]:
		_stage_one(look, false)
		await _shoot_stage("hair-%02d-front" % look, Vector3(0.62, 0.58, 0.4), Vector3(0, 0.46, 0.0), 38.0)
		await _shoot_stage("hair-%02d-back" % look, Vector3(-0.64, 0.6, -0.36), Vector3(0, 0.45, 0.0), 38.0)
	for look in [1, 2, 3, 6, 8, 9, 13, 14, 17]:
		_stage_one(look, false)
		await _shoot_stage("clothes-%02d" % look, Vector3(0.78, 0.46, 0.55), Vector3(0, 0.31, 0.0), 40.0)
	_stage_clear()


func _stage_one(look: int, christmas: bool) -> void:
	_stage_clear()
	_view.christmas = christmas
	var template: Dictionary = _view.model_lod.mesh("person", SHIRT, 0, look)
	var node := MeshInstance3D.new()
	node.mesh = template.mesh
	node.material_override = template.material
	node.position = Vector3(0, 0.1, 0)
	node.set_meta("look_model", true)
	_stage.add_child(node)


func _stage_clear() -> void:
	for child in _stage.get_children():
		if child.has_meta("look_model") or child.has_meta("lod_model"): child.queue_free()


## The platform crowd in the diverse and the all-C variants, the footpath group and the
## figure-eye camera. Positions and colours stay the same between the two variants.
func _capture_groups() -> void:
	_world.visible = true
	_view.christmas = false
	_set_looks(_group_ids, true)
	_view.sync()
	await _settle()
	var group := _centre(_group_ids, 0.3)
	await _shoot("platform-diverse", group + Vector3(2.2, 1.45, 3.8), group + Vector3(0, 0.02, 0), 58.0)
	var walk := _centre(_walk_ids, 0.3)
	await _shoot("walkway", walk + Vector3(1.4, 0.75, 2.1), walk, 55.0)
	if _view.payloads.has(_observer_id):
		var observer: Node3D = _view.payloads[_observer_id]
		_view.set_cab_subject(_observer_id)
		var eye: Vector3 = observer.global_position + Vector3(0, 0.46, 0)
		await _shoot("figure-eye", eye, group, 50.0)
		var own: MeshInstance3D = observer.get_child(0)
		print("FIGURE_EYE eye_height=0.46 own_layers=%d camera_mask=%d hidden=%s" % [own.layers, _view.camera.cull_mask, (own.layers & _view.camera.cull_mask) == 0])
		_view.set_cab_subject(0)
	_set_looks(_group_ids, false)
	_view.sync()
	await _settle()
	await _shoot("platform-uniform", group + Vector3(2.2, 1.45, 3.8), group + Vector3(0, 0.02, 0), 58.0)


## The playground (slide, swing, carousel, bench) and the garden bench and beds.
func _capture_play() -> void:
	_world.visible = true
	_view.christmas = false
	# The 3D scan skips features hidden in the 2D tree, so rebuild with the world visible.
	await _view.rebuild(_world.world_state)
	_view.sync()
	await _settle()
	if _playground != null and not _play_ids.is_empty():
		var at := _centre(_play_ids, 0.25)
		await _shoot("playground", at + Vector3(1.9, 1.5, 2.6), at, 50.0)
		await _shoot("playground-close", at + Vector3(1.0, 0.7, 1.35), at, 50.0)
	if _garden != null and not _garden_ids.is_empty():
		var bench: Vector3 = (_view.payloads[_garden_ids[0]] as Node3D).global_position
		await _shoot("garden-bench", bench + Vector3(0.95, 0.55, 0.75), bench + Vector3(0, 0.3, 0), 45.0)
		var beds := _centre(_garden_ids, 0.25)
		await _shoot("garden", beds + Vector3(1.6, 1.3, 2.2), beds, 50.0)
	for id in _play_ids + _garden_ids:
		var model: Node3D = _view.payloads.get(id)
		var item = _cargo_by_id(id)
		if model != null and item != null:
			print("PLAY look=%d slot=%s feet_y=%.3f visible=%s" % [item.look, item.play_slot, model.global_position.y, model.visible])
	_world.visible = false


func _capture_vehicles() -> void:
	_world.visible = true
	_view.christmas = false
	_assign(_wagon_ids, [4, 6, 12])
	_assign(_bus_ids, [8, 2, 17, 10, 6, 13, 12, 16])
	_assign(_car_ids, [8, 13])
	_assign(_boat_ids, [6, 16])
	_view.sync()
	await _settle()
	_clearance_table()
	var wagon := _centre(_wagon_ids, 0.0)
	await _shoot("wagon", wagon + Vector3(0.8, 0.62, 1.35), wagon + Vector3(0, 0.15, 0), 50.0)
	await _shoot("wagon-side", wagon + Vector3(0.0, 0.45, 1.8), wagon + Vector3(0, 0.3, 0), 50.0)
	for row in [["bus", _bus_id, _bus_ids, Vector3(0.75, 0.95, 1.45)], ["car", _car_id, _car_ids, Vector3(0.55, 0.6, 0.95)]]:
		if _view.models.has(row[1]):
			var body: Vector3 = (_view.models[row[1]] as Node3D).global_position
			await _shoot(row[0], body + row[3], _centre(row[2], 0.25), 50.0)
			var roof: float = body.y + (0.9 if row[0] == "bus" else 0.02 + 0.4 * 0.7425)
			for id in row[2]:
				var seated: Node3D = _view.payloads.get(id)
				if seated == null: continue
				var top: float = (seated.global_transform * (seated.get_child(0) as MeshInstance3D).mesh.get_aabb()).end.y
				print("ROOF vehicle=%s head_top=%.3f roof_underside=%.3f clearance=%.3f" % [row[0], top, roof, roof - top])
	if not _boat_ids.is_empty():
		_world.visible = true
		_view.sync()
		var seats := _centre(_boat_ids, 0.0)
		await _shoot("boat", seats + Vector3(0.9, 0.75, 1.1), seats + Vector3(0, 0.18, 0), 50.0)
		print("BOAT boats_in_view=%d" % _view._boats.size())
	_world.visible = false


## The Christmas cap on a bun, pigtails, a hat and a railway cap, plus the car.
func _capture_christmas() -> void:
	_world.visible = false
	_set_looks(_wagon_ids, true)
	# The car gets a bun and pigtails: the two hairstyles the cap must fit over.
	for i in _car_ids.size():
		var item = _cargo_by_id(_car_ids[i])
		if item != null: item.look = 6 if i == 0 else 2
	_view.christmas = true
	_view.sync()
	await _settle()
	for look in [2, 4, 6, 8, 12, 17]:
		_stage_one(look, true)
		await _shoot_stage("christmas-%02d" % look, Vector3(0.62, 0.5, 0.42), Vector3(0, 0.42, 0.0), 45.0)
	_stage_clear()
	# Every look with the cap, one image per LOD, in a 6 x 3 grid on a wider board.
	var wide := MeshInstance3D.new()
	var wide_box := BoxMesh.new()
	wide_box.size = Vector3(1.8, 0.2, 2.3)
	wide.mesh = wide_box
	wide.material_override = _view.material(Color("d9c9a8"))
	wide.set_meta("lod_model", true)
	_stage.add_child(wide)
	for lod in 3:
		for child in _stage.get_children():
			if child.has_meta("lod_model") and child != wide: child.queue_free()
		await process_frame
		for look in Looks.count():
			var template: Dictionary = _view.model_lod.mesh("person", SHIRT, lod, look)
			var node := MeshInstance3D.new()
			node.mesh = template.mesh
			node.material_override = template.material
			node.position = Vector3(0.5 - (look / 6) * 0.5, 0.1, -0.9 + (look % 6) * 0.36)
			node.set_meta("lod_model", true)
			_stage.add_child(node)
		await _shoot_stage("christmas-grid-lod%d" % lod, Vector3(2.9, 1.9, 0.0), Vector3(-0.05, 0.25, 0.0), 44.0)
	for child in _stage.get_children():
		if child.has_meta("lod_model"): child.queue_free()
	await process_frame
	_world.visible = true
	# A look with a bun in the car: the cap is taller than the car roof, a known CA II limit.
	if _view.models.has(_car_id):
		var body: Vector3 = (_view.models[_car_id] as Node3D).global_position
		await _shoot("car-christmas", body + Vector3(0.55, 0.62, 0.95), _centre(_car_ids, 0.25), 50.0)
		var roof: float = body.y + 0.02 + 0.4 * 0.7425
		for id in _car_ids:
			var seated: Node3D = _view.payloads.get(id)
			if seated == null: continue
			var top: float = (seated.global_transform * (seated.get_child(0) as MeshInstance3D).mesh.get_aabb()).end.y
			print("ROOF vehicle=car-christmas head_top=%.3f roof_underside=%.3f clearance=%.3f" % [top, roof, roof - top])
	_view.christmas = false
	_view.sync()
	_world.visible = false


## One control render of the crowd in winter; the figures themselves do not change.
func _capture_winter() -> void:
	_world.visible = true
	_set_looks(_group_ids, true)
	_world._set_season("winter")
	await _view.rebuild(_world.world_state)
	_view.christmas = false
	_view.sync()
	await _settle()
	var group := _centre(_group_ids, 0.3)
	await _shoot("winter-platform", group + Vector3(2.2, 1.45, 3.8), group + Vector3(0, 0.02, 0), 58.0)
	_world._set_season("summer")
	await _view.rebuild(_world.world_state)
	_view.sync()
	await _settle()


func _capture_without_lod() -> void:
	_view.model_lod_enabled = false
	_view.christmas = false
	_world.visible = true
	_set_looks(_group_ids, true)
	await _view.rebuild(_world.world_state)
	_view.sync()
	await _frame()
	var walk := _centre(_walk_ids, 0.3)
	await _shoot("nolod-walkway", walk + Vector3(1.4, 0.75, 2.1), walk, 50.0)
	var group := _centre(_group_ids, 0.3)
	await _shoot("nolod-platform", group + Vector3(2.2, 1.45, 3.8), group + Vector3(0, 0.02, 0), 58.0)
	_view.christmas = true
	_view.sync()
	await _frame()
	await _shoot("nolod-christmas", group + Vector3(2.2, 1.45, 3.8), group + Vector3(0, 0.02, 0), 58.0)
	_view.christmas = false
	_view.model_lod_enabled = true
	await _view.rebuild(_world.world_state)
	_view.sync()
	await _settle()


func _capture_2d() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(960, 1000)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var grid: Node2D = load("res://tools/character_art_iii_2d.gd").new()
	viewport.add_child(grid)
	await _frames(4)
	viewport.get_texture().get_image().save_png(_out.path_join(_tag + "2d-looks.png"))
	_capture_names.append("2d-looks.png")
	grid.queue_free()
	viewport.queue_free()
	await process_frame


## Draw calls, primitives, unique meshes and materials for the reference (C) and the
## catalogue (O), cold/warm preparation medians, the longest incremental slice and the
## Christmas switch. Also the cache shape/variant/byte counts.
func _measure_scene() -> void:
	_world.visible = true
	_view.christmas = false
	var both := (_centre(_group_ids, 0.3) + _centre(_wagon_ids, 0.55)) * 0.5
	await _place_camera(both + Vector3(2.4, 1.35, 3.4), both + Vector3(0, 0.25, 0), 50.0)
	var scenes := {}
	for variant in ["C", "O"]:
		PersonLookAssign.reference_only = variant == "C"
		_set_looks(_group_ids + _wagon_ids, true)
		_view.sync()
		await _settle()
		await _frame()
		var draws := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		var primitives := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		var meshes := {}
		var materials := {}
		var person_looks := {}
		var people := 0
		for model in _view.payloads.values():
			if model.has_meta("character_kind") and model.get_meta("character_kind") == "person":
				people += 1
				person_looks[model.get_meta("character_look", -1)] = true
			if model.get_child_count() == 0: continue
			var part: MeshInstance3D = model.get_child(0)
			if part.mesh != null: meshes[part.mesh] = true
			if part.material_override != null: materials[part.material_override] = true
		scenes[variant] = {"draw_calls": int(draws), "primitives": int(primitives),
			"people": people, "unique_person_looks": person_looks.size(),
			"unique_meshes": meshes.size(), "unique_materials": materials.size(),
			"person_templates": _person_templates(_view.model_lod),
			"shapes": _view.model_lod.person_shape_count(),
			"variants": _view.model_lod.person_variant_count(),
			"mesh_bytes": _template_bytes(_view.model_lod),
			"cache_bytes": _view.model_lod.person_cache_bytes()}
		await _save("measure-" + variant)
		print("SCENE %s people=%d unique_person_looks=%d draw_calls=%d" % [variant, people, person_looks.size(), int(draws)])
	_metrics["scene"] = scenes
	PersonLookAssign.reference_only = false

	# Five cold runs on fresh views and five warm rebuilds on each same view.
	var preparations := {}
	for variant in ["C", "O"]:
		PersonLookAssign.reference_only = variant == "C"
		_set_looks(_group_ids + _wagon_ids, true)
		var cold: Array = []
		var warm: Array = []
		var cache := {}
		for run in 5:
			var fresh = View.new()
			fresh.model_lod_enabled = true
			root.add_child(fresh)
			var started := Time.get_ticks_usec()
			await fresh.rebuild(_world.world_state)
			cold.append((Time.get_ticks_usec() - started) / 1000.0)
			if run == 0:
				cache = {"shapes": fresh.model_lod.person_shape_count(), "variants": fresh.model_lod.person_variant_count(),
					"person_templates": _person_templates(fresh.model_lod),
					"mesh_bytes": _template_bytes(fresh.model_lod), "cache_bytes": fresh.model_lod.person_cache_bytes()}
			started = Time.get_ticks_usec()
			await fresh.rebuild(_world.world_state)
			warm.append((Time.get_ticks_usec() - started) / 1000.0)
			fresh.queue_free()
			await process_frame
		preparations[variant] = {"cold_ms": cold, "cold_median_ms": _median(cold),
			"warm_ms": warm, "warm_median_ms": _median(warm), "cache": cache}
		if scenes.has(variant):
			for key in cache: scenes[variant][key] = cache[key]
		print("PREPARE %s cold_median_ms=%.2f warm_median_ms=%.2f" % [variant, preparations[variant].cold_median_ms, preparations[variant].warm_median_ms])
	PersonLookAssign.reference_only = false

	# The longest single slice of an incremental cold build (the picture is not blocked).
	var slices := {}
	for variant in ["C", "O"]:
		PersonLookAssign.reference_only = variant == "C"
		_set_looks(_group_ids + _wagon_ids, true)
		var fresh = View.new()
		fresh.model_lod_enabled = true
		fresh.incremental_build = true
		root.add_child(fresh)
		await fresh.rebuild(_world.world_state)
		slices[variant] = {"longest_slice_ms": fresh.longest_slice_ms}
		fresh.queue_free()
		await process_frame
		print("PREPARE_SLICE %s longest_ms=%.2f" % [variant, slices[variant].longest_slice_ms])
	PersonLookAssign.reference_only = false
	_metrics["prepare_ms"] = preparations
	_metrics["prepare_slice_ms"] = slices

	# Switching Christmas builds the missing cap shapes in small sync slices; measure
	# the worst single frame and the number of frames until every figure has its cap.
	var switches := {}
	for variant in ["C", "O"]:
		PersonLookAssign.reference_only = variant == "C"
		_set_looks(_group_ids + _wagon_ids, true)
		_view.christmas = false
		_view.sync()
		await _settle()
		var poses: Array = _view.source.read_payloads()
		var on_frames := 0
		var on_max := 0.0
		var on_total := 0.0
		_view.christmas = true
		while on_frames < 600:
			var started := Time.get_ticks_usec()
			_view.sync()
			var ms := (Time.get_ticks_usec() - started) / 1000.0
			on_max = maxf(on_max, ms)
			on_total += ms
			on_frames += 1
			if _view.model_lod.pending_person_shapes(poses, true) == 0: break
			await process_frame
		var off_frames := 0
		var off_max := 0.0
		var off_total := 0.0
		_view.christmas = false
		while off_frames < 600:
			var started := Time.get_ticks_usec()
			_view.sync()
			var ms := (Time.get_ticks_usec() - started) / 1000.0
			off_max = maxf(off_max, ms)
			off_total += ms
			off_frames += 1
			if _view.model_lod.pending_person_shapes(poses, false) == 0: break
			await process_frame
		switches[variant] = {"on_frames": on_frames, "on_max_frame_ms": on_max, "on_total_ms": on_total,
			"off_frames": off_frames, "off_max_frame_ms": off_max, "off_total_ms": off_total,
			"shapes": _view.model_lod.person_shape_count(), "variants": _view.model_lod.person_variant_count()}
		print("SWITCH %s on_frames=%d on_max_ms=%.2f on_total_ms=%.2f off_frames=%d off_max_ms=%.2f" % [variant, on_frames, on_max, on_total, off_frames, off_max])
	PersonLookAssign.reference_only = false
	_view.christmas = false
	_view.sync()
	_metrics["christmas_switch"] = switches

	# Repeated world loads: every cycle uses a different look/colour population and a
	# fresh view, then frees it. The cache must not grow with the cycle count.
	var cycles := []
	for cycle in 6:
		for i in _group_ids.size():
			var item = _cargo_by_id(_group_ids[i])
			if item != null:
				item.look = (i + cycle) % Looks.count()
				item.person_color = Main.TRAIN_COLORS[(i + cycle) % Main.TRAIN_COLORS.size()]
		var fresh = View.new()
		fresh.model_lod_enabled = true
		root.add_child(fresh)
		await fresh.rebuild(_world.world_state)
		cycles.append({"cycle": cycle, "shapes": fresh.model_lod.person_shape_count(),
			"variants": fresh.model_lod.person_variant_count(),
			"cache_bytes": fresh.model_lod.person_cache_bytes(),
			"static_memory": OS.get_static_memory_usage()})
		fresh.queue_free()
		await process_frame
		await create_timer(0.1).timeout
	_metrics["world_cycles"] = cycles
	_set_looks(_group_ids, true)
	_view.sync()
	_metrics["looks"] = Looks.count()
	_metrics["train_colors"] = Main.TRAIN_COLORS.size()
	# Prototype P (5265d61) measured by the previous study; kept for the C/P/O table.
	_metrics["P_source"] = {
		"revision": "5265d61",
		"source": "work/benchmarks/character-art-iii-2026-12-08.json",
		"scene": {"draw_calls": 291, "primitives_diverse": 144458, "primitives_uniform": 138385,
			"unique_meshes_diverse": 35, "unique_meshes_uniform": 14, "materials": 1,
			"person_templates": 188, "mesh_bytes": 7468520},
		"prepare_ms": {"diverse": 227.307, "uniform": 103.974},
		"build_ms": {"per_look_avg": 5.9, "all_18": 99.667},
		"color_variant": {"full_total_ms": 99.667, "copy_total_ms": 3.465},
		"cache_growth": {"10": [30, 1178344], "50": [126, 4996328], "200": [252, 10023376], "400": [264, 10497352]},
		"note": "One run per preparation; warm runs and Christmas slicing were not measured."
	}


func _median(values: Array) -> float:
	var sorted := values.duplicate()
	sorted.sort()
	return float(sorted[sorted.size() / 2]) if sorted.size() % 2 == 1 else (float(sorted[sorted.size() / 2 - 1]) + float(sorted[sorted.size() / 2])) * 0.5


func _wants(stage: String) -> bool:
	return _only.is_empty() or _only.has(stage)


func _assign(ids: Array, looks: Array) -> void:
	for i in ids.size():
		var item = _cargo_by_id(ids[i])
		if item != null: item.look = looks[i % looks.size()]


## Head room above every look in the car and the bus: the roof underside minus the top of
## the seated figure, at every LOD, with and without the Christmas cap. Prints the lowest
## value per vehicle and the look that sets it.
func _clearance_table() -> void:
	for row in [["bus", _bus_id, _bus_ids, 0.9], ["car", _car_id, _car_ids, 0.02 + 0.4 * 0.7425]]:
		if not _view.models.has(row[1]) or row[2].is_empty(): continue
		var body: Vector3 = (_view.models[row[1]] as Node3D).global_position
		var seated: Node3D = _view.payloads.get(row[2][0])
		if seated == null: continue
		var roof: float = body.y + row[3]
		for cap in [false, true]:
			var lowest := INF
			var lowest_look := -1
			for look in Looks.count():
				_view.christmas = cap
				for lod in 3:
					var top: float = (seated.global_transform * _view.model_lod.mesh("person", SHIRT, lod, look).mesh.get_aabb()).end.y
					if roof - top < lowest:
						lowest = roof - top
						lowest_look = look
			print("CLEARANCE vehicle=%s cap=%d lowest=%.4f look=%d scale=%.3f roof_underside=%.3f" % [row[0], int(cap), lowest, lowest_look, seated.global_transform.basis.get_scale().y, roof])
			_metrics["clearance_%s_%s" % [row[0], "cap" if cap else "plain"]] = {"clearance": lowest, "look": lowest_look}
	_view.christmas = false


func _set_looks(ids: Array, diverse: bool) -> void:
	for i in ids.size():
		var item = _cargo_by_id(ids[i])
		if item != null: item.look = (i % Looks.count()) if diverse else 0


func _cargo_by_id(id: int):
	for item in _world._cargo:
		if item.get_instance_id() == id: return item
	return null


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
	_viewport.get_texture().get_image().save_png(_out.path_join(_tag + name + ".png"))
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
		var arrays: Array = mesh.surface_get_arrays(surface)
		var indices = arrays[Mesh.ARRAY_INDEX]
		count += (indices.size() if indices != null and not indices.is_empty() else arrays[Mesh.ARRAY_VERTEX].size()) / 3
	return count


func _index_count(arrays: Array) -> int:
	var indices = arrays[Mesh.ARRAY_INDEX]
	return 0 if indices == null else indices.size()


func _person_templates(model_lod) -> int:
	var count := 0
	for key in model_lod.templates:
		if key is Array and key.size() > 0 and key[0] == "person": count += 1
	return count


func _template_bytes(model_lod) -> int:
	var seen := {}
	var total := 0
	for key in model_lod.templates:
		if not (key is Array and key.size() > 0 and key[0] == "person"): continue
		var mesh: Mesh = model_lod.templates[key].mesh
		if seen.has(mesh): continue
		seen[mesh] = true
		total += _mesh_bytes(mesh)
	return total


func _mesh_bytes(mesh: Mesh) -> int:
	var arrays: Array = mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	return (vertices.size() * 12) + (normals.size() * 12) + (colours.size() * 16) + (_index_count(arrays) * 4)


func _vec(value: Vector3) -> Array:
	return [value.x, value.y, value.z]


func _write_manifest() -> void:
	if _manifest.is_empty(): return
	var absolute := _manifest
	if not absolute.is_absolute_path(): absolute = ProjectSettings.globalize_path("res://").path_join(_manifest)
	DirAccess.make_dir_recursive_absolute(absolute.get_base_dir())
	var existing: Dictionary = {}
	if FileAccess.file_exists(absolute):
		var file := FileAccess.open(absolute, FileAccess.READ)
		if file != null:
			var parsed = JSON.parse_string(file.get_as_text())
			if parsed is Dictionary: existing = parsed
	for key in _metrics: existing[key] = _metrics[key]
	existing["study"] = "character-art-iii"
	existing["date"] = "2026-12-08"
	existing["engine"] = Engine.get_version_info().string
	# A headless measurement keeps the renderer string from the windowed capture run.
	if DisplayServer.get_name() != "headless":
		existing["renderer"] = "Compatibility (OpenGL), " + str(RenderingServer.get_video_adapter_name())
	var file := FileAccess.open(absolute, FileAccess.WRITE)
	file.store_string(JSON.stringify(existing, "\t"))
	file.close()
	print("MANIFEST ", absolute)
