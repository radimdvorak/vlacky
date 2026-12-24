extends SceneTree
## Deterministic before/after pictures of the long road vehicles (truck, bus)
## for the "smoother 3D bus and flatbed truck" plan, stage 1. Real window only
## (not --headless): a real Main world with persistence off and the simulation
## paused feeds a WorldView with model_lod_enabled = true in a 1280x720
## SubViewport; four display rigs stand on a straight road and identical
## cameras capture them for the before and after phases. Also prints and
## writes summary.json (triangles, AABBs, lamp placements, template sharing).
##   godot --path . --script res://tools/road_vehicle_capture.gd -- --phase=before --kind=both --out=C:/temp/vlacky-road-veh-stage1/before
const Support := preload("res://tests/test_support.gd")
const View := preload("res://scripts/view3d/world_view.gd")
const State := preload("res://scripts/world_state.gd")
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
	if DisplayServer.get_name() == "headless" or _out.is_empty() or _phase not in ["before", "after"] or _kind not in ["both", "truck", "bus"]:
		push_error("A real window, --out=<dir>, --phase=before|after and --kind=both|truck|bus are required.")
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
	_write_summary(summary)
	await _capture_all()
	_viewport.queue_free()
	_world.queue_free()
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


func _wheel_centres(kind: String, color: Color) -> Array:
	var model: Node3D = _view.actors.road_vehicle(_view, {"kind": kind, "color": color}, 0)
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
	_view.season = "winter"
	var winter_mesh: Mesh = _view.model_lod.mesh("truck", TRUCK_C1, 0).mesh
	aabbs["truck_winter"] = _aabb(winter_mesh.get_aabb())
	recoloured["truck_snow_truck"] = _recoloured_ok("snow_truck", "truck", TRUCK_C1)
	_view.season = "summer"
	var summary := {
		"phase": _phase,
		"kind_filter": _kind,
		"model_lod_enabled": _view.model_lod_enabled,
		"triangles_lod0": {"truck": _triangles(truck_mesh), "bus": _triangles(bus_mesh)},
		"surfaces_lod0": {"truck": truck_mesh.get_surface_count(), "bus": bus_mesh.get_surface_count()},
		"aabb_lod0": aabbs,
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


func _write_summary(summary: Dictionary) -> void:
	var file := FileAccess.open(_out.path_join("summary.json"), FileAccess.WRITE)
	if file == null:
		push_error("Could not write summary.json in " + _out)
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

