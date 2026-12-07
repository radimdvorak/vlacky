extends SceneTree
## Isolated OpenGL gallery. No main scene, input, gameplay simulation or world file.
const Art := preload("res://experiments/view3d/boats_models.gd")
const Preview := preload("res://experiments/view3d/boats_preview.gd")
const State := preload("res://scripts/world_state.gd")
const View := preload("res://scripts/view3d/world_view.gd")
const Scenery := preload("res://scripts/view3d/scenery.gd")
const LOD := preload("res://scripts/view3d/model_lod.gd")
const Feature := preload("res://scripts/rail_feature.gd")
const Track := preload("res://scripts/track.gd")
const WIDTH := 1280
const HEIGHT := 800
const POND := Vector2(635, 463)
const SHORE := Vector2(433, 445)
const SEA_LEVEL_MARGIN := 0.014
const PERSON_COLOR := Color("4d8ba8")

var _output := ""
var _viewport: SubViewport
var _view: View
var _state := State.new()
var _art := Art.new()
var _display: Node3D
var _stats: Array[Dictionary] = []
var _transitions: Array[Dictionary] = []
var _captures: Dictionary = {}
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): _output = arg.trim_prefix("--out=")
	if _output.is_empty() or DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "gl_compatibility":
		push_error("Use graphical GL Compatibility with --out=<temp directory>.")
		quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(_output) != OK:
		push_error("Cannot create the gallery output directory.")
		quit(1)
		return
	root.size = Vector2i(WIDTH, HEIGHT)
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(WIDTH, HEIGHT)
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_view = View.new()
	_view.model_lod_enabled = true
	_viewport.add_child(_view)
	_display = Node3D.new()
	_view.add_child(_display)
	_fixture()
	await _view.rebuild(_state)
	_measure_meshes()
	await _studio()
	await _lod_sweep()
	await _landscape()
	var report := FileAccess.open(_output.path_join("geometry.json"), FileAccess.WRITE)
	if report == null:
		push_error("Could not write gallery report.")
		quit(1)
		return
	report.store_string(JSON.stringify({
		"renderer": RenderingServer.get_current_rendering_method(),
		"adapter": RenderingServer.get_video_adapter_name(),
		"resolution": [WIDTH, HEIGHT],
		"water_top": _water_line(),
		"wake_height": _water_line() + SEA_LEVEL_MARGIN,
		"meshes": _stats, "lod_sweep": _transitions, "captures": _captures
	}, "\t"))
	report.close()
	print("BOATS_GALLERY_DONE captures=%d" % _captures.size())
	quit(1 if _failed or _captures.is_empty() else 0)


func _fixture() -> void:
	var outline := PackedVector2Array([
		Vector2(411, 403), Vector2(474, 351), Vector2(562, 326), Vector2(675, 332),
		Vector2(756, 371), Vector2(836, 373), Vector2(871, 428), Vector2(848, 514),
		Vector2(788, 562), Vector2(699, 596), Vector2(562, 591), Vector2(469, 557),
		Vector2(423, 504), Vector2(421, 444)
	])
	_state.lakes.append(outline)
	_state.generated_ground = true
	_state.walkway_paths.append(PackedVector2Array([
		Vector2(362, 270), Vector2(345, 355), Vector2(352, 421), Vector2(378, 446), Vector2(399, 445)
	]))
	for x in range(10, 17):
		for y in range(3, 5):
			_state.landscape_cells[Vector2i(x, y)] = "forest"
	var track := Track.new()
	var curve := Curve2D.new()
	for point in [Vector2(155, 258), Vector2(450, 244), Vector2(775, 233), Vector2(1040, 254)]:
		curve.add_point(point)
	track.use_curve(curve, false)
	root.add_child(track)
	_state.tracks.append(track)
	var cottage := Feature.new()
	cottage.kind = "cottage"
	cottage.crossing_suppressed = true  # Only its 3D geometry is needed in the fixture.
	cottage.position = Vector2(292, 345)
	root.add_child(cottage)
	_state.features.append(cottage)


func _measure_meshes() -> void:
	for variant in 2:
		var envelope := _art.boat(0, variant).get_aabb()
		for level in 3:
			var mesh := _art.boat(level, variant)
			_check(mesh.get_aabb().is_equal_approx(envelope), "Boat bounds changed at LOD %d." % level)
			_check(is_same(mesh, _art.boat(level, variant)), "Boat mesh is not shared.")
			_measure("boat-%s-lod%d" % ["classic" if variant == 0 else "copper", level], mesh)
	for level in 3:
		var person: Dictionary = _view.model_lod.mesh("person", PERSON_COLOR, level)
		_measure("person-lod%d" % level, person.mesh)
	_measure("pier", _art.pier(1))
	_measure("pier-winter", _art.pier(1, true))
	_measure("boat-winter-lod0", _art.boat(0, 0, true))
	_measure("wake", _art.wake(0))


func _measure(label: String, mesh: ArrayMesh) -> void:
	var triangles := 0
	var vertices := 0
	for i in mesh.get_surface_count():
		var count := mesh.surface_get_array_index_len(i)
		var size := mesh.surface_get_array_len(i)
		vertices += size
		triangles += int((count if count > 0 else size) / 3.0)
	_stats.append({"model": label, "triangles": triangles, "vertices": vertices, "surfaces": mesh.get_surface_count()})


func _studio() -> void:
	_view.static_root.hide()
	_view._horizon_ring.hide()
	_view.set_sky(false)
	_view.environment.background_color = Color("e8ede4")
	_viewport.msaa_3d = Viewport.MSAA_2X
	_view.camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_view.camera.size = 2.0
	_view.camera.near = 0.05
	var focus := Vector3(0, 0.40, 0)
	var classic := _add(_art.boat(0, 0), Vector3.ZERO)
	for shot in [
		["boat-bow", Vector3(3.1, 1.55, 2.7)],
		["boat-profile", Vector3(0, 1.15, 4)],
		["boat-stern", Vector3(-3.25, 2.25, 2.5)]
	]:
		_look(focus, shot[1])
		await _shot(shot[0])
	_look(focus, Vector3(0.59, 0.61, 3.2))
	_view.camera.size = 1.1
	classic.material_override = _art.plain_boat_material()
	await _shot("hull-plain")
	classic.material_override = null
	await _shot("hull-painted")
	_look(focus, Vector3(-3.25, 2.25, 2.5))
	_view.camera.size = 2.0
	_add_person(Vector3.ZERO, 0)
	await _shot("boat-passenger")
	_look(focus, Vector3(3.1, 1.45, 2.7))
	await _shot("boat-passenger-bow")
	_look(focus, Vector3(4, 1.05, 0.12))
	await _shot("boat-passenger-head-on")

	_clear()
	_look(focus, Vector3(-1.65, 2.1, 5))
	var right := _view.camera.global_basis.x
	_view.camera.size = 2.9
	for variant in 2:
		_add(_art.boat(0, variant), right * (variant - 0.5) * 2.08)
	await _shot("boat-variants")

	_clear()
	_view.camera.size = 3.6
	for level in 3:
		_add(_art.boat(level, 0), right * (level - 1) * 1.83)
	await _shot("boat-lods")


func _lod_sweep() -> void:
	_clear()
	_viewport.msaa_3d = Viewport.MSAA_DISABLED
	var boat := _add(_art.boat(0, 0), Vector3.ZERO)
	_view.camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	_view.camera.fov = 65.0
	var focus := Vector3(0, 0.37, 0)
	var direction := Vector3(-0.25, 0.42, 1).normalized()
	var previous := 0
	for sample in [[155.0, 0], [139.0, 0], [132.0, 1], [148.0, 1], [187.0, 0],
			[128.0, 1], [53.0, 1], [49.0, 2], [62.0, 2], [71.0, 1], [35.0, 2]]:
		var pixels: float = sample[0]
		var distance := Art.LENGTH * HEIGHT / (2.0 * pixels * tan(deg_to_rad(_view.camera.fov * 0.5)))
		_look(focus, direction * distance)
		var level := LOD.level(_view.camera, HEIGHT, focus, Art.LENGTH, previous)
		_check(level == sample[1], "Unexpected LOD at %s px" % pixels)
		boat.mesh = _art.boat(level, 0)
		_transitions.append({"estimated_pixels": pixels, "previous": previous, "lod": level})
		previous = level
		await _shot("lod-zoom-%d" % int(pixels))


func _landscape() -> void:
	_view.static_root.show()
	_view._horizon_ring.show()
	_view.set_sky(true)
	var shore := View.point(SHORE)
	var docked := shore + Vector3(0.75, _water_line(), 0.94)
	var pond := View.point(POND)
	var water := _state.lakes[0] as PackedVector2Array
	_check(Geometry2D.is_point_in_polygon(SHORE + Vector2(52, 0), water), "Pier end must reach water.")
	_check(not Geometry2D.is_point_in_polygon(SHORE - Vector2(53, 0), water), "Pier entrance must reach land.")
	_check(_art.boat(0, 0).get_aabb().position.y < 0.0, "Hull must extend below the waterline.")
	_check(water.size() >= 3 and Scenery.lake_area(water) > 0.0, "Invalid lake outline.")
	var visible_water: PackedVector2Array = Scenery.lake_profile(water, _view.options.lake_style).water
	var footprint := _art.boat(0, 0).get_aabb()
	for x in [footprint.position.x, footprint.end.x]:
		for z in [footprint.position.z, footprint.end.z]:
			var corner := Vector2(docked.x + x, docked.z + z) / View.SCALE
			_check(Geometry2D.is_point_in_polygon(corner, visible_water), "Docked boat overlaps the visible bank.")

	for season in ["spring", "summer", "autumn", "winter"]:
		_clear()
		_state.season = season
		await _view.rebuild(_state)
		var winter: bool = season == "winter"
		_add(_art.pier(1, winter), shore)
		_add(_art.boat(0, 0, winter), docked + (Vector3.UP * 0.076 if winter else Vector3.ZERO))
		if not winter: _add_person(docked, 0)
		_game_camera(pond - Vector3(0.95, 0, 0), 8.0, -0.26)
		await _shot("lake-" + season)
		if season == "summer":
			_look(shore + Vector3(0.3, 0.28, 0.58), Vector3(1.45, 1.70, 3.45))
			await _shot("boat-pier")
			_state.evening = true
			_view.sync()
			await _shot("boat-evening")
			_game_camera(pond - Vector3(0.95, 0, 0), 8.0, -0.26)
			await _shot("lake-evening")
			_state.evening = false
			_view.sync()

	_clear()
	_state.season = "summer"
	await _view.rebuild(_state)
	_add(_art.pier(1), shore)
	var underway := pond + Vector3(-0.12, _water_line(), 0.7)
	var boat := _add(_art.boat(0, 0), underway)
	var rider := _add_person(underway, 0)
	var wake := _add(_art.wake(0), underway + Vector3.UP * SEA_LEVEL_MARGIN)
	_game_camera(pond, 8.0, -0.26)
	await _shot("lake-sailing")
	var focus := underway + Vector3(-0.45, 0.20, 0)
	_look(focus, Vector3(-1.4, 1.27, 3.12))
	wake.hide()
	await _shot("boat-no-wake")
	wake.show()
	await _shot("boat-wake")
	# Three fixed poses of the same passage, from a shallow angle.
	_look(focus, Vector3(-1.30, 0.50, 3.65))
	for frame in 3:
		var advance := Vector3.RIGHT * frame * 0.22
		boat.position = underway + advance
		rider.position = underway + Art.PASSENGER_SEATS[0] + advance
		wake.position = underway + Vector3.UP * SEA_LEVEL_MARGIN + advance
		wake.mesh = _art.wake(frame)
		await _shot("wake-low-%d" % frame)
	await _onboard(boat.position, rider)
	await _turning(water, pond, underway)


func _onboard(at: Vector3, rider: MeshInstance3D) -> void:
	_view.camera.near = 0.05
	for shot in [
		["onboard-aft-center", Vector3(-0.67, 0.73, 0), Vector3(4, 0.16, 0)],
		["onboard-aft-offset", Vector3(-0.67, 0.73, 0.26), Vector3(4, 0.16, 0.12)],
		["onboard-bow-back", Vector3(0.64, 0.61, 0.02), Vector3(-1.4, 0.28, 0)],
		["onboard-bow-offset", Vector3(0.64, 0.61, 0.15), Vector3(-1.4, 0.28, 0)],
		["onboard-eyes-forward", Art.PASSENGER_SEATS[0] + Vector3(0.16, 0.455, 0), Vector3(4, 0.12, 0)],
		["onboard-eyes-offset", Art.PASSENGER_SEATS[0] + Vector3(0.16, 0.455, -0.18), Vector3(4, 0.12, -0.08)]
	]:
		_look(at + shot[2], shot[1] - shot[2])
		await _shot(shot[0])
	var frame := Transform3D(Basis.IDENTITY, at)
	Preview.aim(_view.camera, frame, "chase")
	await _shot("camera-chase")
	rider.hide()
	Preview.aim(_view.camera, frame, "eyes")
	await _shot("camera-eyes")
	Preview.aim(_view.camera, frame, "eyes", deg_to_rad(-65))
	await _shot("camera-look-right")
	rider.show()
	Preview.aim(_view.camera, frame, "chase", deg_to_rad(48), deg_to_rad(-8))
	await _shot("camera-look-left")


func _turning(water: PackedVector2Array, pond: Vector3, underway: Vector3) -> void:
	_clear()
	var rig := Preview.new()
	_display.add_child(rig)
	rig.setup(_view, _art, water, SHORE)
	var center := Vector3(pond.x, underway.y, pond.z)
	_look(center, Vector3(-0.45, 1.23, 3.9))
	rig.pose(center, 0.9, true)
	rig.update_lod()
	var montage := Image.create(960, 400, false, Image.FORMAT_RGB8)
	for i in 24:
		rig.pose(center, 0.9 + i * 0.09, true)
		_check(rig.wake_visible(), "Turn should fit in the lake.")
		await process_frame
		await RenderingServer.frame_post_draw
		if i % 4 != 0: continue
		var tile := _viewport.get_texture().get_image()
		tile.convert(Image.FORMAT_RGB8)
		tile.resize(320, 200, Image.INTERPOLATE_LANCZOS)
		var slot := int(i / 4.0)
		montage.blit_rect(tile, Rect2i(0, 0, 320, 200), Vector2i(slot % 3, int(slot / 3.0)) * Vector2i(320, 200))
	_check(montage.save_png(_output.path_join("wake-turn-contact.png")) == OK, "Save turning sequence.")
	await _shot("wake-turn-day")
	_state.evening = true
	_view.sync()
	await _shot("wake-turn-evening")
	_state.evening = false
	_view.sync()
	rig.pose(center, 2.97, false)
	_check(not rig.wake_visible(), "A stopped boat has no wake.")
	await _shot("wake-stopped")
	var hidden := false
	for i in 15:
		_game_camera(center, lerpf(5.0, 22.0, i / 14.0), -0.26)
		rig.update_lod()
		rig.pose(center, 2.97, true)
		if i == 0: _check(rig.wake_visible(), "Zoom should start with a visible wake.")
		if hidden: _check(not rig.wake_visible(), "Wake should stay hidden across the rest of the zoom-out.")
		hidden = not rig.wake_visible()
		await process_frame
		await RenderingServer.frame_post_draw
	_check(not rig.wake_visible(), "Far LOD has no wake.")
	await _shot("wake-far")
	var dock := View.point(SHORE, center.y) + Vector3(0.75, 0, 0.94)
	_look(dock, Vector3(0.55, 1.42, 3.35))
	rig.update_lod()
	rig.pose(dock, 0.0, true, false)
	_check(not rig.wake_visible(), "The wake must stop before the bank or pier.")
	await _shot("wake-near-pier")


func _water_line() -> float:
	return _view.options.water_layer_heights[2]


func _game_camera(focus: Vector3, distance: float, yaw: float) -> void:
	# Same camera placement, FOV and near plane as ViewMode's landscape path.
	_view.camera.fov = 65.0
	_view.camera.near = 0.5
	_view.camera.far = maxf(250.0, distance * 3.0)
	_look(focus, Vector3(sin(yaw), 0.85, cos(yaw)) * distance)
	_view.set_detail_zoom(distance)
	_view.model_lod.update(HEIGHT, true)


func _look(focus: Vector3, offset: Vector3) -> void:
	_view.camera.position = focus + offset
	_view.camera.look_at(focus, Vector3.UP)


func _add(mesh: ArrayMesh, at: Vector3) -> MeshInstance3D:
	var model := _art.instance(mesh)
	_display.add_child(model)
	model.position = at
	return model


func _add_person(at: Vector3, lod: int) -> MeshInstance3D:
	var person: Dictionary = _view.model_lod.mesh("person", PERSON_COLOR, lod)
	var model := _add(person.mesh, at + Art.PASSENGER_SEATS[0])
	model.material_override = person.material
	return model


func _clear() -> void:
	for child in _display.get_children():
		_display.remove_child(child)
		child.queue_free()


func _shot(name: String) -> void:
	for frame in 4:
		await process_frame
		await RenderingServer.frame_post_draw
	var picture := _viewport.get_texture().get_image()
	if picture == null or picture.is_empty() or picture.save_png(_output.path_join(name + ".png")) != OK:
		_check(false, "Could not save %s." % name)
		return
	_captures[name] = {
		"visible_draw_calls": _viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		"visible_primitives": _viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
	}


func _check(condition: bool, message: String) -> void:
	if condition: return
	push_error(message)
	_failed = true
