extends SceneTree
## Deterministic before/after pictures of the long road vehicles (truck, bus)
## for the "smoother 3D bus and flatbed truck" plan. Real window only
## (not --headless): a real Main world with persistence off and the simulation
## paused feeds a WorldView with model_lod_enabled = true in a 1280x720
## SubViewport; four display rigs stand on a straight road and identical
## cameras capture them for the before and after phases. Also prints and
## writes summary.json (triangles, AABBs, lamp placements, template sharing).
##   godot --path . --script res://tools/road_vehicle_capture.gd -- --phase=before --kind=both --out=C:/temp/vlacky-road-veh-stage1/before
## --phase=stage2 captures the reduced levels with their switching distances,
## all four seasons in 2D and 3D and the vehicles in real surroundings, built
## with the game's own tools, and writes stage2_summary.json:
##   godot --path . --script res://tools/road_vehicle_capture.gd -- --phase=stage2 --out=C:/temp/vlacky-road-veh-stage2
## --phase=bus_doors captures the plug-sliding bus doors at a real stop, in
## winter, in Free Drive and at the reduced levels, and writes
## door_summary.json:
##   godot --path . --script res://tools/road_vehicle_capture.gd -- --phase=bus_doors --out=%TEMP%/vlacky-bus-doors
const Support := preload("res://tests/test_support.gd")
const View := preload("res://scripts/view3d/world_view.gd")
const State := preload("res://scripts/world_state.gd")
const Main := preload("res://scripts/main.gd")
const Gesture := preload("res://tests/simulation/play_gesture.gd")
const Action := Main.Toolbar.Action
const CEILINGS := [3000, 900, 250]
const SEASONS := ["winter", "spring", "summer", "autumn"]
const SIZE := Vector2i(1280, 720)
## Map road centre line y and the 3D z of the vehicles on it (600 * 0.02).
const ROAD_Z := 12.0
const TRUCK_EMPTY_AT := Vector3(11.0, 0.0, ROAD_Z)
const TRUCK_LOADED_AT := Vector3(15.0, 0.0, ROAD_Z)
const BUS_C1_AT := Vector3(19.0, 0.0, ROAD_Z)
const BUS_C2_AT := Vector3(23.0, 0.0, ROAD_Z)
const TRUCK_C1 := Color("d66b4e")
const TRUCK_C2 := Color("4e8896")
const BUS_C1 := Color("d99b43")
const BUS_C2 := Color("5a8db8")
const PASSENGER_C1 := Color("b55b4d")
const PASSENGER_C2 := Color("577174")

var _out := ""
var _phase := "before"
var _kind := "both"
var _world
var _view
var _viewport: SubViewport
var _failed := false
var _rig_ids := 900001


func _initialize() -> void:
	_run.call_deferred()


func _argument(name: String, fallback := "") -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(name + "="):
			return arg.trim_prefix(name + "=")
	return fallback


func _run() -> void:
	_out = _argument("--out")
	_phase = _argument("--phase", "before")
	_kind = _argument("--kind", "both")
	if DisplayServer.get_name() == "headless" or _out.is_empty() or _phase not in ["before", "after", "stage2", "bus_doors"] or _kind not in ["both", "truck", "bus"]:
		push_error("A real window, --out=<dir>, --phase=before|after|stage2|bus_doors and --kind=both|truck|bus are required.")
		quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(_out) != OK:
		push_error("Could not create " + _out)
		quit(1)
		return
	AudioServer.set_bus_mute(0, true)
	_world = await Support.fresh_world(self, null)
	_world.automatic_updates_enabled = false
	_world.set_simulation_paused(true)
	_world._traffic.set_process(false)
	_world._soundscape.set_enabled(false)
	_world._set_appearance("light")
	_world._set_evening(false)
	_world._set_weather("clear")
	_world._set_season("summer")
	_world._roads.replace([PackedVector2Array([Vector2(80, 600), Vector2(1420, 600)])])
	if _phase == "bus_doors":
		await _bus_doors()
		if is_instance_valid(_world): await Support.dispose_world(self, _world)
		await process_frame
		quit(1 if _failed else 0)
		return
	_world.hide()
	_viewport = SubViewport.new()
	_viewport.size = SIZE
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.own_world_3d = true
	root.add_child(_viewport)
	var display := TextureRect.new()
	display.texture = _viewport.get_texture()
	display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	display.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	root.add_child(display)
	display.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view = View.new()
	_view.model_lod_enabled = true
	_viewport.add_child(_view)
	await process_frame
	await _view.rebuild(_world.world_state)
	_view.sync()
	await RenderingServer.frame_post_draw
	_build_rigs()
	var summary := _metrics()
	if _phase == "stage2":
		summary["zoom"] = {}
		for kind in ["truck", "bus"]: summary.zoom[kind] = await _lod_sheet(kind)
		_viewport.queue_free()
		display.queue_free()  # It would cover the 2D ground.
		await _surroundings(summary)
		_write_summary(summary, "stage2_summary.json")
	else:
		_write_summary(summary)
		await _capture_all()
		_viewport.queue_free()
	if is_instance_valid(_world): await Support.dispose_world(self, _world)
	await process_frame
	quit(1 if _failed else 0)


func _rig_vehicle(kind: String, color: Color, at: Vector3) -> Node3D:
	var model: Node3D = _view.model_lod.vehicle(kind, color)
	model.set_meta("kind", kind)
	model.transform = Transform3D(Basis.IDENTITY, at)
	_rig_ids += 1
	_view.models[_rig_ids] = model
	return model


func _crate(at: Vector3, offset_x: float, produce: String) -> Node3D:
	var crate: Node3D = _view.actors.payload(_view, {"kind": "crate", "christmas": false, "produce": produce})
	crate.scale = Vector3.ONE * 0.70
	crate.position = at + Vector3(offset_x, 0.48, 0.0)
	return crate


func _passenger(at: Vector3, seat_x: float, color: Color, look: int) -> Node3D:
	var person: Node3D = _view.model_lod.still_character("person", color, look)
	person.position = at + Vector3(seat_x, 0.38, 0.0)
	return person


func _build_rigs() -> void:
	var show_truck := _kind in ["both", "truck"]
	var show_bus := _kind in ["both", "bus"]
	var truck_empty := _rig_vehicle("truck", TRUCK_C1, TRUCK_EMPTY_AT)
	truck_empty.visible = show_truck
	var truck_loaded := _rig_vehicle("truck", TRUCK_C2, TRUCK_LOADED_AT)
	truck_loaded.visible = show_truck
	var apple := _crate(TRUCK_LOADED_AT, -0.38, "apple")
	apple.visible = show_truck
	var carrot := _crate(TRUCK_LOADED_AT, -0.04, "carrot")
	carrot.visible = show_truck
	var bus_c1 := _rig_vehicle("bus", BUS_C1, BUS_C1_AT)
	bus_c1.visible = show_bus
	var bus_c2 := _rig_vehicle("bus", BUS_C2, BUS_C2_AT)
	bus_c2.visible = show_bus
	for seat_x in [-0.24, 0.24]:
		_passenger(BUS_C1_AT, seat_x, PASSENGER_C1, 0).visible = show_bus
		_passenger(BUS_C2_AT, seat_x, PASSENGER_C2, 2).visible = show_bus


func _triangles(mesh: Mesh) -> int:
	var total := 0
	for s in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(s)
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		total += (index.size() if index != null else arrays[Mesh.ARRAY_VERTEX].size()) / 3
	return total


func _aabb(box: AABB) -> Dictionary:
	return {"position": [box.position.x, box.position.y, box.position.z], "end": [box.end.x, box.end.y, box.end.z], "size": [box.size.x, box.size.y, box.size.z]}


func _lamp_looks(kind: String, color: Color, lod_model: bool) -> Dictionary:
	var model: Node3D
	if lod_model:
		model = _view.model_lod.vehicle(kind, color)
		model.set_meta("kind", kind)
	else:
		var pose = State.VehiclePose.new()
		pose.kind = kind
		pose.color = color
		model = _view._vehicle(pose)
	_view.actors.road_lamps(_view, model, {"kind": kind, "id": 999999, "brake": true, "blinker": -1})
	var groups := {}
	var names := ["brake", "blinker_left", "blinker_right"]
	var lamps: Node3D = model.get_meta("lamps")
	for g in lamps.get_child_count():
		var entries: Array = []
		for lamp in lamps.get_child(g).get_children():
			var node := lamp as MeshInstance3D
			entries.append({"position": [node.position.x, node.position.y, node.position.z], "size": [node.mesh.get_aabb().size.x, node.mesh.get_aabb().size.y, node.mesh.get_aabb().size.z]})
		groups[names[g]] = entries
	model.get_parent().remove_child(model)
	model.queue_free()
	return groups


func _recoloured_ok(look: String, kind: String, color: Color) -> bool:
	var build := func(c: Color) -> Node3D:
		var pose = State.VehiclePose.new()
		pose.kind = kind
		pose.color = c
		return _view._vehicle(pose)
	return _view._recoloured(look, kind, color, build) != null


func _wheel_centres(kind: String, color: Color, lod := 0) -> Array:
	var model: Node3D = _view.actors.road_vehicle(_view, {"kind": kind, "color": color}, lod)
	var centres: Array = []
	for child in model.get_children():
		if not (child is MeshInstance3D and child.mesh is CylinderMesh):
			continue
		if absf(child.position.y - 0.13) > 0.01:
			continue
		var key := "%+.3f,%+.3f" % [child.position.x, child.position.z]
		if not centres.has(key):
			centres.append(key)
	model.get_parent().remove_child(model)
	model.queue_free()
	centres.sort()
	return centres


## Barycentric height of a triangle at an XZ point, or -INF outside it.
func _triangle_height(a: Vector3, b: Vector3, c: Vector3, x: float, z: float) -> float:
	var v0 := Vector2(b.x - a.x, b.z - a.z)
	var v1 := Vector2(c.x - a.x, c.z - a.z)
	var v2 := Vector2(x - a.x, z - a.z)
	var denom := v0.x * v1.y - v1.x * v0.y
	if absf(denom) < 0.0000001:
		return -INF
	var u := (v2.x * v1.y - v1.x * v2.y) / denom
	var v := (v0.x * v2.y - v2.x * v0.y) / denom
	if u < -0.001 or v < -0.001 or u + v > 1.001:
		return -INF
	return a.y + u * (b.y - a.y) + v * (c.y - a.y)


## Highest roughly horizontal face over the two crate footprints (bed top is
## 0.48; only faces above 0.49 would clip a crate). Triangle based, because
## a box mesh has no vertices inside the footprint at all.
func _crate_clearance(mesh: Mesh) -> Dictionary:
	var arrays: Array = mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var count := index.size() if index != null else vertices.size()
	var probes := [Vector2(-0.38, 0.0), Vector2(-0.38, 0.10), Vector2(-0.38, -0.10), Vector2(-0.38, 0.05), Vector2(-0.38, -0.05), Vector2(-0.29, 0.0), Vector2(-0.47, 0.0), Vector2(-0.04, 0.0), Vector2(-0.04, 0.10), Vector2(-0.04, -0.10), Vector2(-0.04, 0.05), Vector2(-0.04, -0.05), Vector2(0.05, 0.0), Vector2(-0.13, 0.0)]
	var top := -INF
	for t in count / 3:
		var ids := [index[t * 3] if index != null else t * 3, index[t * 3 + 1] if index != null else t * 3 + 1, index[t * 3 + 2] if index != null else t * 3 + 2]
		var a: Vector3 = vertices[ids[0]]
		var b: Vector3 = vertices[ids[1]]
		var c: Vector3 = vertices[ids[2]]
		if absf((b - a).cross(c - a).normalized().y) < 0.7:
			continue
		for probe in probes:
			top = maxf(top, _triangle_height(a, b, c, probe.x, probe.y))
	return {"highest_face_y_in_crate_footprints": top, "intrudes_above_bed": top > 0.49}


func _cab_tap(mesh: Mesh) -> Dictionary:
	var arrays: Array = mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var count := index.size() if index != null else vertices.size()
	var top := -INF
	for t in count / 3:
		var ids := [index[t * 3] if index != null else t * 3, index[t * 3 + 1] if index != null else t * 3 + 1, index[t * 3 + 2] if index != null else t * 3 + 2]
		top = maxf(top, _triangle_height(vertices[ids[0]], vertices[ids[1]], vertices[ids[2]], 0.33, 0.0))
	return {"point": [0.33, 0.8, 0.0], "surface_height_at_point": top, "point_below_cab_top": top >= 0.8}


func _metrics() -> Dictionary:
	var truck_mesh: Mesh = _view.model_lod.mesh("truck", TRUCK_C1, 0).mesh
	var bus_mesh: Mesh = _view.model_lod.mesh("bus", BUS_C1, 0).mesh
	var aabbs := {"truck_summer": _aabb(truck_mesh.get_aabb()), "bus": _aabb(bus_mesh.get_aabb())}
	var recoloured := {"truck_vehicle": _recoloured_ok("vehicle", "truck", TRUCK_C1), "bus_vehicle": _recoloured_ok("vehicle", "bus", BUS_C1)}
	var levels := {}
	for kind in ["truck", "bus"]:
		levels[kind] = {}
		for season in ["summer", "winter"]:
			_view.season = season
			var rows: Array = []
			for lod in 3:
				var mesh: Mesh = _view.model_lod.mesh(kind, TRUCK_C1 if kind == "truck" else BUS_C1, lod).mesh
				var count := _triangles(mesh)
				rows.append({"triangles": count, "surfaces": mesh.get_surface_count(), "aabb": _aabb(mesh.get_aabb()), "wheels": _wheel_centres(kind, TRUCK_C1, lod)})
				if count > CEILINGS[lod] or mesh.get_surface_count() != 1:
					push_error("%s %s LOD %d is over its limit: %d triangles" % [kind, season, lod, count])
					_failed = true
			levels[kind][season] = rows
	_view.season = "winter"
	var winter_mesh: Mesh = _view.model_lod.mesh("truck", TRUCK_C1, 0).mesh
	aabbs["truck_winter"] = _aabb(winter_mesh.get_aabb())
	aabbs["bus_winter"] = _aabb(_view.model_lod.mesh("bus", BUS_C1, 0).mesh.get_aabb())
	recoloured["truck_winter"] = _recoloured_ok("snow_vehicle", "truck", TRUCK_C1)
	recoloured["bus_winter"] = _recoloured_ok("snow_vehicle", "bus", BUS_C1)
	_view.season = "summer"
	var summary := {
		"phase": _phase,
		"kind_filter": _kind,
		"model_lod_enabled": _view.model_lod_enabled,
		"triangles_lod0": {"truck": _triangles(truck_mesh), "bus": _triangles(bus_mesh)},
		"surfaces_lod0": {"truck": truck_mesh.get_surface_count(), "bus": bus_mesh.get_surface_count()},
		"aabb_lod0": aabbs,
		"levels": levels,
		"recoloured_non_null": recoloured,
		"effective_lamps": {
			"truck_plain": _lamp_looks("truck", TRUCK_C1, false),
			"truck_lod": _lamp_looks("truck", TRUCK_C1, true),
			"bus_plain": _lamp_looks("bus", BUS_C1, false),
			"bus_lod": _lamp_looks("bus", BUS_C1, true),
		},
		"wheel_centres_y013": {"truck": _wheel_centres("truck", TRUCK_C1), "bus": _wheel_centres("bus", BUS_C1)},
		"crate_clearance_truck_lod0": _crate_clearance(truck_mesh),
		"cab_tap_truck_lod0": _cab_tap(truck_mesh),
	}
	print("SUMMARY ", JSON.stringify(summary))
	return summary


func _write_summary(summary: Dictionary, name := "summary.json") -> void:
	var file := FileAccess.open(_out.path_join(name), FileAccess.WRITE)
	if file == null:
		push_error("Could not write %s in %s" % [name, _out])
		_failed = true
		return
	file.store_string(JSON.stringify(summary, "  "))
	file.close()


func _shot(name: String, centre: Vector3, offset: Vector3, fov: float) -> void:
	var aim := centre + Vector3(0.0, 0.42, 0.0)
	_view.camera.fov = fov
	_view.camera.global_position = centre + offset
	_view.camera.look_at(aim, Vector3.UP)
	_view.model_lod.update(720.0)
	await create_timer(0.35).timeout
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var result := _viewport.get_texture().get_image().save_png(_out.path_join(name + ".png"))
	if result != OK:
		push_error("Could not save " + name)
		_failed = true
	print("SHOT ", name)


func _vehicle_shots(prefix: String, centre: Vector3) -> void:
	# Front three-quarter and the single side view are from the +Z side (the
	# bus platform side); the rear three-quarter keeps +Z so the deck, tail
	# and crates read together with that side.
	await _shot(prefix + "_3q_front", centre, Vector3(1.55, 0.90, 1.55), 42.0)
	await _shot(prefix + "_3q_rear", centre, Vector3(-1.55, 0.90, 1.55), 42.0)
	await _shot(prefix + "_side", centre, Vector3(0.0, 0.50, 1.95), 42.0)
	await _shot(prefix + "_top", centre, Vector3(0.0, 2.05, 0.52), 42.0)


func _capture_all() -> void:
	if _kind in ["both", "truck"]:
		await _vehicle_shots("truck_empty", TRUCK_EMPTY_AT)
		await _vehicle_shots("truck_loaded", TRUCK_LOADED_AT)
		await _shot("truck_play", TRUCK_LOADED_AT, Vector3(6.5, 5.5, 6.5), 55.0)
	if _kind in ["both", "bus"]:
		await _vehicle_shots("bus_c1", BUS_C1_AT)
		await _shot("bus_c2_3q_front", BUS_C2_AT, Vector3(1.55, 0.90, 1.55), 42.0)
		await _shot("bus_c2_3q_rear", BUS_C2_AT, Vector3(-1.55, 0.90, 1.55), 42.0)
		await _shot("bus_c2_side", BUS_C2_AT, Vector3(0.0, 0.50, 1.95), 42.0)
		await _shot("bus_c2_side_back", BUS_C2_AT, Vector3(0.0, 0.50, -1.95), 42.0)
		await _shot("bus_c2_top", BUS_C2_AT, Vector3(0.0, 2.05, 0.52), 42.0)
		await _shot("bus_play", BUS_C1_AT, Vector3(6.5, 5.5, 6.5), 55.0)
	var midpoint := Vector3(17.0, 0.0, ROAD_Z)
	if _kind == "truck":
		midpoint = Vector3(13.0, 0.0, ROAD_Z)
	elif _kind == "bus":
		midpoint = Vector3(21.0, 0.0, ROAD_Z)
	await _shot("play_distance", midpoint, Vector3(7.5, 6.5, 7.5), 55.0)


# --- Stage 2: levels of detail, seasons and surroundings --------------------

func _save(image: Image, name: String) -> void:
	if image.save_png(_out.path_join(name + ".png")) != OK:
		push_error("Could not save " + name)
		_failed = true
	print("SHOT ", name)


## One vehicle of the rig alone, `level` forced (or -1 for the game's choice).
func _lod_view(model: Node3D, distance: float, level: int) -> Image:
	var kind: String = model.get_meta("kind")
	var aim := model.position + Vector3(0.0, 0.45, 0.0)
	_view.camera.fov = 42.0
	_view.camera.global_position = aim + Vector3(1.0, 0.55, 1.0).normalized() * distance
	_view.camera.look_at(aim, Vector3.UP)
	_view.model_lod.update(720.0, true)
	if level >= 0: model.get_child(0).mesh = _view.model_lod.mesh(kind, model.get_meta("lod_color"), level).mesh
	else: level = model.get_meta("lod_level")
	for i in 2: await process_frame
	await RenderingServer.frame_post_draw
	if level != int(model.get_meta("lod_level")): model.set_meta("lod_level", -1)
	var image := _viewport.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	return image


## Top row: LOD 0, 1 and 2 close up. Then the two switching distances of the
## game, each with the finer level, the coarser level and both enlarged.
## Returns the levels the game chose while zooming out and back in.
func _lod_sheet(kind: String) -> Dictionary:
	var at := TRUCK_LOADED_AT if kind == "truck" else BUS_C1_AT
	var model: Node3D
	for candidate in _view.models.values():
		if candidate.position.is_equal_approx(at): model = candidate
	var cell := Vector2i(426, 360)
	var sheet := Image.create_empty(cell.x * 3, cell.y * 3, false, Image.FORMAT_RGB8)
	for level in 3:
		var close := await _lod_view(model, 2.6, level)
		var part := close.get_region(Rect2i(Vector2i(SIZE - Vector2i(780, 660)) / 2, Vector2i(780, 660)))
		part.resize(cell.x, cell.y, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(part, Rect2i(Vector2i.ZERO, cell), Vector2i(level * cell.x, 0))
	var scale := 720.0 / (2.0 * tan(deg_to_rad(21.0)))
	var report := {"switches": [], "zoom_out": [], "zoom_in": []}
	for step in 2:
		# Zooming out, the level drops at 0.85 of the limit in pixels.
		var pixels: float = [160.0, 60.0][step] * 0.85
		var distance := 1.2 * scale / pixels
		var fine := await _lod_view(model, distance, step)
		var coarse := await _lod_view(model, distance, step + 1)
		var side := int(pixels * 1.5)
		var region := Rect2i(Vector2i(SIZE.x - side, SIZE.y - side * cell.y / cell.x) / 2, Vector2i(side, side * cell.y / cell.x))
		var changed := 0
		for y in region.size.y:
			for x in region.size.x:
				var a := fine.get_pixelv(region.position + Vector2i(x, y))
				var b := coarse.get_pixelv(region.position + Vector2i(x, y))
				if maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b))) > 0.2: changed += 1
		report.switches.append({"from": step, "to": step + 1, "distance": distance, "vehicle_pixels": pixels, "strongly_changed_share": float(changed) / (region.size.x * region.size.y)})
		var row := (step + 1) * cell.y
		for i in 2:
			var part: Image = [fine, coarse][i].get_region(region)
			# The true size on screen sits in the left cell, one above the other.
			var small := part.duplicate()
			sheet.blit_rect(small, Rect2i(Vector2i.ZERO, small.get_size()), Vector2i((cell.x - small.get_width()) / 2, row + 6 + i * cell.y / 2))
			part.resize(cell.x, cell.y, Image.INTERPOLATE_NEAREST)
			sheet.blit_rect(part, Rect2i(Vector2i.ZERO, cell), Vector2i((i + 1) * cell.x, row))
	for direction in ["zoom_out", "zoom_in"]:
		var distances := [3.0, 5.0, 6.5, 7.5, 9.0, 12.0, 16.0, 19.0, 23.0, 30.0]
		if direction == "zoom_in": distances.reverse()
		for distance in distances:
			await _lod_view(model, distance, -1)
			report[direction].append({"distance": distance, "lod": model.get_meta("lod_level")})
	_save(sheet, "lod_" + kind)
	return report


func _stroke(action: int, points: Array, aids := {}) -> void:
	if not aids.is_empty(): await Gesture.aids(self, _world, action, aids)
	await Gesture.select(self, _world, action)
	var op := {"points": Gesture.encode(points), "input": "mouse", "zoom": 1.0}
	op["view"] = Gesture.view_for(op.points, 1.0)
	Gesture.frame(_world, op)
	Gesture.gesture(self, _world, op)
	Support.settle_animations(self)
	await Gesture.idle(self)


## A vehicle with a full load, placed in the lane below the road centre (+X).
func _spawn(action: int, at: Vector2, color: Color) -> Node2D:
	_world._select_tool(action)
	var before: int = _world._cars.size()
	_world._place_car(at)
	if _world._cars.size() == before:
		push_error("Could not place a vehicle at %s" % at)
		_failed = true
		return null
	var car: Node2D = _world._cars[-1]
	car.color = color
	car.stopped = true
	for slot in car.seats:
		var item := Main.Cargo.new()
		if action == Action.BUS: item.character_kind = "person"
		slot.add_child(item)
		slot.load_item = item
		_world._cargo.append(item)
	return car


func _frames(count: int) -> void:
	for i in count:
		await process_frame
		await RenderingServer.frame_post_draw


func _open_3d() -> void:
	_world.set_view_mode(1)
	for i in 1800:
		await process_frame
		if _world.view_mode.active() and not _world.view_mode.preparing: break
	_world.view_mode.view.model_lod_enabled = true
	await _frames(5)


## A picture of the game's own 3D view from a free camera, without controls.
func _view_shot(name: String, at: Vector2, offset: Vector3, fov := 42.0) -> void:
	var mode = _world.view_mode
	mode._focus = mode.View.point(at)
	mode._distance = 9.0
	mode._update_camera(0)
	mode.view.sync()
	await create_timer(1.2).timeout
	mode.set_process(false)
	var aim: Vector3 = mode.View.point(at) + Vector3(0, 0.45, 0)
	mode.view.camera.fov = fov
	mode.view.camera.near = 0.05
	mode.view.camera.global_position = aim + offset
	mode.view.camera.look_at(aim, Vector3.UP)
	for i in 8:
		mode.view.model_lod.update(720.0, true)
		await _frames(1)
	_save(mode.viewport.get_texture().get_image(), name)
	mode.set_process(true)


func _surroundings(summary: Dictionary) -> void:
	_world = await Support.fresh_world(self, _world, true, true)
	_world.automatic_updates_enabled = false
	_world._soundscape.set_enabled(false)
	_world._set_appearance("light")
	_world._set_season("summer")
	_world._set_weather("clear")
	_world._set_evening(false)
	_world.set_calendar_month(6)
	const FREE := {"grid": false, "magnet": false, "sidewalk": 0}
	await _stroke(Action.TRACK, [Vector2(1100, 60), Vector2(1100, 200), Vector2(1100, 360), Vector2(1100, 520), Vector2(1100, 760)], FREE)
	await _stroke(Action.BRIDGE, [Vector2(1100, 360)])
	await _stroke(Action.ROAD, [Vector2(120, 360), Vector2(1560, 360)], FREE)
	await _stroke(Action.FOREST_ROAD, [Vector2(120, 640), Vector2(900, 640)], FREE)
	await _stroke(Action.BUS_STOP, [Vector2(420, 410)])
	for spot in [[Action.COTTAGE, 640, 270], [Action.TOWNHOUSE, 780, 270]]: await _stroke(spot[0], [Vector2(spot[1], spot[2])], FREE)
	await _stroke(Action.LAMP, [Vector2(710, 300)], FREE)
	await _stroke(Action.FOREST, [Vector2(560, 230), Vector2(540, 160), Vector2(700, 150), Vector2(880, 170), Vector2(890, 250)])
	# Trees on both sides of the forest road, open towards the camera.
	await _stroke(Action.FOREST, [Vector2(180, 570), Vector2(340, 560), Vector2(500, 570), Vector2(680, 565)])
	await _stroke(Action.FOREST, [Vector2(180, 720), Vector2(330, 730)])
	_world._select_tool(Action.HAND)
	_world._traffic.set_process(false)
	_world._traffic.adopt_network()
	# The bus really drives to its stop, so the door side is the game's own.
	var stop_bus := _spawn(Action.BUS, Vector2(220, 373), BUS_C2)
	stop_bus.stopped = false
	for i in 1500:
		_world._traffic.step(1.0 / 60)
		if stop_bus.dwell_remaining > 0.0: break
	var stop: Node2D
	for feature in _world._features:
		if feature.kind == "bus_stop": stop = feature
	var platform: Vector2 = stop_bus.to_local(stop.to_global(stop.BOUNDS.get_center()))
	summary["terminal"] = {"arrived": stop_bus.dwell_remaining > 0.0, "platform_in_bus_space": [platform.x, platform.y], "door_side_positive": platform.y > 0.0}
	if not summary.terminal.arrived or platform.y <= 0.0:
		push_error("The bus did not stop with its door at the platform.")
		_failed = true
	stop_bus.stopped = true
	var truck := _spawn(Action.TRUCK, Vector2(665, 373), TRUCK_C1)
	var bus := _spawn(Action.BUS, Vector2(745, 373), BUS_C1)
	_spawn(Action.TRUCK, Vector2(1085, 373), TRUCK_C2)
	_spawn(Action.BUS, Vector2(1165, 373), BUS_C1)
	_spawn(Action.TRUCK, Vector2(420, 653), TRUCK_C1)
	_spawn(Action.BUS, Vector2(500, 653), BUS_C2)
	var centre := Vector2(705, 373)
	summary["season_checks"] = {}
	for season in SEASONS:
		_world._set_season(season)
		_world.set_view_mode(0)
		await _frames(5)
		_world._set_view_anchor(centre, Vector2(640, 380), 2.5)
		_world._toolbar.hide()
		await _frames(8)
		_save(root.get_texture().get_image(), "season_2d_" + season)
		_world._toolbar.show()
		await _open_3d()
		await _view_shot("season_3d_" + season, centre, Vector3(2.0, 1.35, 2.9))
		var view = _world.view_mode.view
		var tops := {}
		for car in [truck, bus]:
			var model: Node3D = view.models[car.get_instance_id()]
			tops[car.kind] = {"lod": model.get_meta("lod_level"), "live_top": model.get_child(0).mesh.get_aabb().end.y}
		summary.season_checks[season] = tops
	_world._set_season("summer")
	await _frames(5)
	await _open_3d()
	await _view_shot("ctx_bridge", Vector2(1125, 373), Vector3(1.9, 0.75, 3.1))
	await _view_shot("ctx_forest", Vector2(460, 653), Vector3(2.0, 1.2, 2.9))
	await _view_shot("ctx_terminal", stop_bus.global_position + Vector2(0, 8), Vector3(0.9, 1.0, 2.6))
	_world._set_evening(true)
	# Waiting at a junction is what lights both lamps in the game.
	for car in [truck, bus]:
		car.stopped = false
		car.junction_held = true
		car.signal_side = 1
	for i in 60:
		if bus.blinker_lit() != 0: break
		_world._traffic.step(1.0 / 60)
		for car in [truck, bus]:
			car.junction_held = true
			car.signal_side = 1
	await _view_shot("ctx_evening", centre, Vector3(-2.3, 1.1, 2.7))
	var lit := {}
	for car in [truck, bus]: lit[car.kind] = _world.view_mode.view.models[car.get_instance_id()].get_meta("lamp_state", 0)
	summary["evening_lamp_state"] = lit
	if lit.truck != 5 or lit.bus != 5:
		push_error("The evening picture does not show brake lamps and blinkers: %s" % lit)
		_failed = true


# --- Bus doors ---------------------------------------------------------------

const DOOR_VIEWS := {"": Vector3(1.05, 0.6, 1.6), "_side": Vector3(0.0, 0.25, 1.95)}


func _expect(ok: bool, message: String) -> void:
	if ok: return
	push_error(message)
	_failed = true


## The game's own 3D picture from a fixed camera. The controller stands still,
## so the doors keep the progress set by the caller.
func _door_image(at: Vector2, offset: Vector3, fov := 42.0) -> Image:
	var mode = _world.view_mode
	var aim: Vector3 = mode.View.point(at) + Vector3(0, 0.48, 0)
	mode.view.camera.fov = fov
	mode.view.camera.near = 0.05
	mode.view.camera.global_position = aim + offset
	mode.view.camera.look_at(aim, Vector3.UP)
	await _frames(3)
	return mode.viewport.get_texture().get_image()


## Moves the doors by `seconds` of the view's time.
func _door_step(seconds: float) -> void:
	_world.view_mode.view.sync(seconds)


func _door_state(model: Node3D) -> Dictionary:
	var leaves: Array = model.get_meta("door_leaves", [])
	var rows: Array = []
	for leaf in leaves: rows.append({"position": [leaf.position.x, leaf.position.y, leaf.position.z], "visible": leaf.visible, "cast_shadow_off": leaf.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "triangles": _triangles(leaf.mesh)})
	return {"progress": model.get_meta("door_progress", 0.0), "lod": model.get_meta("lod_level"), "body_triangles": _triangles(model.get_child(0).mesh), "leaves": rows}


func _door_metrics(view) -> Dictionary:
	var result := {}
	var season: String = view.season
	for look in ["summer", "winter"]:
		view.season = look
		var rows := {"closed": [], "open": [], "leaf_rear": [], "leaf_front": []}
		for lod in 3: rows.closed.append(_part(view.model_lod.mesh("bus", BUS_C1, lod).mesh))
		for lod in 2:
			rows.open.append(_part(view.model_lod.bus_open_mesh(BUS_C1, lod).mesh))
			rows.leaf_rear.append(_part(view.model_lod.bus_door_leaf_mesh(BUS_C1, lod, -1.0).mesh))
			rows.leaf_front.append(_part(view.model_lod.bus_door_leaf_mesh(BUS_C1, lod, 1.0).mesh))
			var name := "%s_lod%d" % [look, lod]
			rows["recoloured_open_%d" % lod] = view._recoloured("capture_open_" + name, "bus", BUS_C1, func(c: Color): return view.actors.bus_open(view, c, lod)) != null
			for side in [-1.0, 1.0]:
				rows["recoloured_leaf_%d_%d" % [side, lod]] = view._recoloured("capture_leaf_%d_%s" % [side, name], "bus", BUS_C1, func(c: Color): return view.actors.bus_door_leaf(view, c, lod, side)) != null
		for key in rows:
			if rows[key] is bool: _expect(rows[key], "%s does not recolour in %s" % [key, look])
			else:
				for part in rows[key]: _expect(part.surfaces == 1, "%s has more surfaces in %s" % [key, look])
		result[look] = rows
	view.season = season
	return result


func _part(mesh: Mesh) -> Dictionary:
	return {"triangles": _triangles(mesh), "surfaces": mesh.get_surface_count(), "aabb": _aabb(mesh.get_aabb())}


func _bus_doors() -> void:
	const FREE := {"grid": false, "magnet": false, "sidewalk": 0}
	var summary := {"positions": {}}
	_world = await Support.fresh_world(self, _world, true, true)
	_world.automatic_updates_enabled = false
	_world._soundscape.set_enabled(false)
	_world._set_appearance("light")
	_world._set_season("summer")
	_world._set_weather("clear")
	_world._set_evening(false)
	_world.set_calendar_month(6)
	await _stroke(Action.ROAD, [Vector2(120, 360), Vector2(1560, 360)], FREE)
	await _stroke(Action.BUS_STOP, [Vector2(420, 410)])
	_world._select_tool(Action.HAND)
	_world._traffic.set_process(false)
	_world._traffic.adopt_network()
	var bus := _spawn(Action.BUS, Vector2(220, 373), BUS_C1)
	bus.stopped = false
	for i in 1500:
		_world._traffic.step(1.0 / 60)
		if bus.dwell_remaining > 0.0: break
	var dwell: float = bus.dwell_remaining
	_expect(bus.doors_open(), "The bus did not open at its stop.")
	_world._helpers.cancel_bus_visit(bus)  # Both riders stay on board.
	await _open_3d()
	var mode = _world.view_mode
	var view = mode.view
	await create_timer(0.7).timeout
	mode.set_process(false)
	await _door_image(bus.global_position, Vector3(0.25, 0.75, 2.5))
	view.model_lod.update(720.0, true)
	_save(await _door_image(bus.global_position, Vector3(0.25, 0.75, 2.5)), "door_stop_open")
	mode.set_process(true)
	# Past the shelter nothing stands in front of the doors.
	bus.dwell_remaining = 0.0
	for i in 1500:
		_world._traffic.step(1.0 / 60)
		if bus.position.x > 700.0: break
	bus.stopped = true
	bus.speed = 0.0
	await create_timer(0.7).timeout
	mode.set_process(false)
	# Leaves, body and state as a bus that has never opened.
	view.models[bus.get_instance_id()].free()
	view.models.erase(bus.get_instance_id())
	view._pose_keys.erase(bus.get_instance_id())
	view.sync()
	var model: Node3D = view.models[bus.get_instance_id()]
	var at: Vector2 = bus.global_position
	var builds: int = view.geometry_builds
	await _door_image(at, DOOR_VIEWS[""])
	view.model_lod.update(720.0, true)
	summary["never_opened_children"] = model.get_child_count()
	_expect(model.get_meta("lod_level") == 0 and not model.has_meta("door_leaves"), "The closed bus is not the plain LOD 0 model.")
	# The swap to the open body itself must not show: the leaves cover the doorway.
	summary["swap_changed_share"] = {}
	var began := Time.get_ticks_usec()
	for lod in 2:
		view.model_lod.bus_open_mesh(Color("7a5ab8"), lod)
		for side in [-1.0, 1.0]: view.model_lod.bus_door_leaf_mesh(Color("7a5ab8"), lod, side)
		summary["first_open_build_ms_lod%d" % lod] = (Time.get_ticks_usec() - began) / 1000.0
		began = Time.get_ticks_usec()
	for level in 2:
		model.set_meta("lod_level", level)
		view.model_lod.set_bus_doors(model, bus.color, 0.0)
		var shut := await _door_image(at, DOOR_VIEWS[""])
		view.model_lod.set_bus_doors(model, bus.color, 0.0001)
		var swapped := await _door_image(at, DOOR_VIEWS[""])
		var changed := 0
		for y in SIZE.y:
			for x in SIZE.x:
				var a := shut.get_pixel(x, y)
				var b := swapped.get_pixel(x, y)
				if maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b))) > 0.06: changed += 1
		summary.swap_changed_share["lod%d" % level] = float(changed) / (SIZE.x * SIZE.y)
	model.set_meta("lod_level", 0)
	view.model_lod.set_bus_doors(model, bus.color, 0.0)
	for stage in [["closed", 0.0], ["half", 0.5], ["open", 1.0]]:
		bus.dwell_remaining = dwell if stage[1] > 0.0 else 0.0
		if stage[1] > 0.0: _door_step(view.DOOR_SECONDS * 0.5)
		for name in DOOR_VIEWS: _save(await _door_image(at, DOOR_VIEWS[name]), "door_" + stage[0] + name)
		summary.positions[stage[0]] = _door_state(model)
	# The whole travel close up, from the side and along the wall.
	var sheet := Image.create_empty(320 * 6, 400 * 2, false, Image.FORMAT_RGB8)
	for i in 12:
		view.model_lod.set_bus_doors(model, bus.color, [0.0, 0.05, 0.12, 0.2, 0.25, 0.3, 0.4, 0.5, 0.6, 0.75, 0.9, 1.0][i])
		var image := await _door_image(at, Vector3(0.75, 0.35, 1.2), 42.0)
		image.convert(Image.FORMAT_RGB8)
		image = image.get_region(Rect2i(380, 40, 512, 640))
		image.resize(320, 400, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(image, Rect2i(0, 0, 320, 400), Vector2i(i % 6 * 320, i / 6 * 400))
	_save(sheet, "door_sequence")
	_save(await _door_image(at, Vector3(0.12, 0.12, 0.95)), "door_open_close_up")
	# Reduced levels: the level forced close up, and as the game shows it.
	for level in [1, 2]:
		await _door_image(at, Vector3(1.0, 0.55, 1.0).normalized() * [9.0, 24.0][level - 1])
		view.model_lod.update(720.0, true)
		_expect(model.get_meta("lod_level") == level, "The open bus did not reach LOD %d." % level)
		summary.positions["lod%d" % level] = _door_state(model)
		_save(await _door_image(at, Vector3(1.0, 0.55, 1.0).normalized() * [9.0, 24.0][level - 1]), "door_lod%d_distance" % level)
		_save(await _door_image(at, DOOR_VIEWS[""]), ["door_lod1_open", "door_lod2_closed"][level - 1])
	summary["geometry_builds_delta"] = view.geometry_builds - builds
	_expect(view.geometry_builds == builds, "Doors rebuilt the static scene.")
	view.model_lod.update(720.0, true)
	summary["lod0_again"] = _door_state(model)
	bus.dwell_remaining = 0.0
	_door_step(view.DOOR_SECONDS)
	summary.positions["closed_again"] = _door_state(model)
	_expect(model.get_child(0).mesh == view.model_lod.mesh("bus", bus.color, 0).mesh, "The closed bus did not get its plain mesh back.")
	summary["levels"] = _door_metrics(view)
	mode.set_process(true)
	# Winter comes while the doors stand open.
	bus.dwell_remaining = dwell
	await create_timer(0.7).timeout
	_world._set_season("winter")
	for i in 1800:
		await process_frame
		if view.season == "winter" and not mode.preparing: break
	await create_timer(0.5).timeout
	mode.set_process(false)
	model = view.models[bus.get_instance_id()]
	await _door_image(at, DOOR_VIEWS[""])
	view.model_lod.update(720.0, true)
	summary["winter_live"] = _door_state(model)
	_expect(model.get_meta("door_progress", 0.0) == 1.0 and model.get_child(0).mesh == view.model_lod.bus_open_mesh(bus.color, 0).mesh, "The winter bus is not open.")
	_save(await _door_image(at, DOOR_VIEWS[""]), "door_winter_open")
	_save(await _door_image(at, DOOR_VIEWS["_side"]), "door_winter_open_side")
	mode.set_process(true)
	_world._set_season("summer")
	for i in 1800:
		await process_frame
		if view.season == "summer" and not mode.preparing: break
	# Free Drive, as the child sees it: the chase camera and the door button.
	bus.dwell_remaining = 0.0
	_world.set_chase_camera(true)
	mode.set_mode(mode.CAB, bus.get_instance_id())
	await _frames(5)
	_expect(_world.request_free_drive_start(bus.get_instance_id()), "Free Drive did not start.")
	await create_timer(1.5).timeout
	await _frames(2)
	_save(root.get_texture().get_image(), "door_freedrive_closed")
	_expect(_world.request_bus_doors(), "The door button did not open the bus.")
	await create_timer(0.9).timeout
	await _frames(2)
	model = view.models[bus.get_instance_id()]
	summary["free_drive_open"] = _door_state(model)
	_expect(model.get_meta("door_progress", 0.0) == 1.0, "The Free Drive doors did not open.")
	_save(root.get_texture().get_image(), "door_freedrive_open")
	_world.request_free_drive_stop()
	await create_timer(0.9).timeout
	_expect(not bus.manual_doors_open, "Free Drive left the doors open.")
	_write_summary(summary, "door_summary.json")
