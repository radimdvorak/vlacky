extends "res://tests/view_suite_base.gd"
## Cache, culling a výkonové invarianty bez časových limitů.

const ViewMode := preload("res://scripts/view3d/view_mode.gd")
const WorldView := preload("res://scripts/view3d/world_view.gd")
const State := preload("res://scripts/world_state.gd")
const Infrastructure := preload("res://scripts/view3d/infrastructure.gd")
const TreeLayout := preload("res://scripts/tree_layout.gd")
const RailsideBlockers := preload("res://scripts/railside_blockers.gd")
const StationFlags := preload("res://scripts/station_flags.gd")
const ModelLOD := preload("res://scripts/view3d/model_lod.gd")


class PrepareSpyLOD extends ModelLOD:
	var prepare_calls := 0
	var first_event := ""

	func prepare_person_shapes(poses: Array, dress: int, budget_us := 2500) -> void:
		prepare_calls += 1
		if first_event.is_empty():
			first_event = "prepare"
		super(poses, dress, budget_us)

	func character(kind: String, color: Color, look := 0) -> Node3D:
		if first_event.is_empty():
			first_event = "character"
		return super(kind, color, look)


## A canvas that only remembers what it was filled with.
class FillPen:
	var fills: Array[Color] = []
	func draw_colored_polygon(_points: PackedVector2Array, color: Color) -> void: fills.append(color)
	func draw_polyline(_points: PackedVector2Array, _color: Color, _width := 1.0, _smooth := false) -> void: pass
	func draw_line(_from: Vector2, _to: Vector2, _color: Color, _width := 1.0, _smooth := false) -> void: pass
	func draw_circle(_at: Vector2, _radius: float, _color: Color, _filled := true, _width := -1.0, _smooth := false) -> void: pass
	func draw_style_box(_style: StyleBox, _rect: Rect2) -> void: pass


func _run() -> void:
	_start_suite("View cache")
	var Action = Main.Toolbar.Action
	_world = await TestSupport.fresh_world(self, _world)
	_record_suite_fixture()
	_world._select_tool(Action.HAND)
	_group_begin("_grove_cache_checks")
	_grove_cache_checks()
	_group_end()

	await _prepare_fixture_s3()
	var view: ViewMode = _world.view_mode
	var toolbar = _world._toolbar
	_check(_world.in_3d() and view.view.geometry_builds > 0 and view.viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "Landscape builds and renders the 3D view")
	var prev_cull: bool = view.view.closed_primitive_culling
	view.view.closed_primitive_culling = true
	var winter_culled: StandardMaterial3D = view.view.model_lod._hlod_material(true)
	view.view.closed_primitive_culling = false
	var winter_open: StandardMaterial3D = view.view.model_lod._hlod_material(true)
	view.view.closed_primitive_culling = true
	var winter_culled_again: StandardMaterial3D = view.view.model_lod._hlod_material(true)
	view.view.closed_primitive_culling = prev_cull
	_check(winter_culled.cull_mode == BaseMaterial3D.CULL_BACK and winter_open.cull_mode == BaseMaterial3D.CULL_DISABLED and winter_culled_again == winter_culled and winter_culled != winter_open and winter_culled.albedo_color.is_equal_approx(Color(1.15, 1.15, 1.15)), "Winter HLOD material follows closed_primitive_culling toggles and caches per source material")
	var bed := _ballast_bed(view.view)
	_check(bed != null, "The 3D view draws the ballast bed as its own gravel mesh")
	if bed != null:
		var bed_arrays: Array = bed.mesh.surface_get_arrays(0)
		var segments := 0
		for track in view.view.scenery.geometry.tracks: segments += maxi(1, ceili(track.length() / 10.0))
		var triangles: int = bed_arrays[Mesh.ARRAY_VERTEX].size() / 3
		_check(triangles > segments * 2, "The built ballast bed adds join triangles at its bends (%d triangles for %d segments)" % [triangles, segments])
	_check(not view.view.scenery.clear_at(Vector2(360, 680)), "3D vegetation keeps clear of a drawn footpath")
	_check(is_equal_approx(WorldView.WALKWAY_HEIGHT, 0.002) and is_equal_approx(WorldView.ROAD_SHOULDER_HEIGHT, 0.004) and is_equal_approx(WorldView.ROAD_ASPHALT_HEIGHT, 0.008) and is_equal_approx(WorldView.ROAD_MARK_HEIGHT, 0.012) and is_equal_approx(WorldView.FOREST_ROAD_HEIGHT, 0.014) and is_equal_approx(WorldView.RAIL_BED_HEIGHT, 0.020), "3D ground layers keep their original heights with footpaths just above the terrain")
	_check(WorldView.WALKWAY_HEIGHT < WorldView.ROAD_SHOULDER_HEIGHT, "Footpaths stay below the road shoulder")
	_group_begin("_sync_cache_checks")
	await _sync_cache_checks(view)
	_group_end()
	var fake_geometry := State.Geometry.new()
	fake_geometry.walkways = [
		PackedVector2Array([Vector2(400, 620), Vector2(880, 620)]),
		PackedVector2Array([Vector2(640, 560), Vector2(640, 720)]),
		PackedVector2Array([Vector2(500, 560), Vector2(780, 700)]),
		PackedVector2Array([Vector2(500, 700), Vector2(780, 560)]),
	]
	var pieces: Array = await view.view._walkway_polygons(fake_geometry)
	var triangulated := not pieces.is_empty()
	for polygon in pieces:
		if Geometry2D.triangulate_polygon(polygon).is_empty(): triangulated = false
	_check(triangulated, "Four crossing footpaths become simple triangulable pieces")
	_check(not pieces.any(func(polygon): return Geometry2D.is_point_in_polygon(Vector2(640, 620), polygon)), "A footpath is cut away under the ground road")
	_check(pieces.any(func(polygon): return Geometry2D.is_point_in_polygon(Vector2(640, 680), polygon)), "The footpath remains beside the road")
	var loop_geometry := State.Geometry.new()
	loop_geometry.walkways = [PackedVector2Array([Vector2(200, 300), Vector2(500, 300), Vector2(500, 500), Vector2(200, 500), Vector2(200, 300)])]
	var loop_pieces: Array = await view.view._walkway_polygons(loop_geometry)
	var loop_triangulated := not loop_pieces.is_empty()
	for polygon in loop_pieces:
		if Geometry2D.triangulate_polygon(polygon).is_empty(): loop_triangulated = false
	_check(loop_triangulated and loop_pieces.any(func(polygon): return Geometry2D.is_point_in_polygon(Vector2(210, 400), polygon)) and not loop_pieces.any(func(polygon): return Geometry2D.is_point_in_polygon(Vector2(350, 400), polygon)), "A closed loop keeps its grass hole instead of filling it")
	var two_loops := State.Geometry.new()
	two_loops.walkways = [
		PackedVector2Array([Vector2(300, 300), Vector2(450, 300), Vector2(450, 450), Vector2(300, 450), Vector2(300, 300)]),
		PackedVector2Array([Vector2(450, 300), Vector2(600, 300), Vector2(600, 450), Vector2(450, 450), Vector2(450, 300)]),
	]
	var two_pieces: Array = await view.view._walkway_polygons(two_loops)
	var two_triangulated := not two_pieces.is_empty()
	for polygon in two_pieces:
		if Geometry2D.triangulate_polygon(polygon).is_empty(): two_triangulated = false
	_check(two_triangulated and not two_pieces.any(func(polygon): return Geometry2D.is_point_in_polygon(Vector2(375, 375), polygon)) and not two_pieces.any(func(polygon): return Geometry2D.is_point_in_polygon(Vector2(525, 375), polygon)) and two_pieces.any(func(polygon): return Geometry2D.is_point_in_polygon(Vector2(375, 310), polygon)), "Two adjoining loops keep both grass holes and valid triangles")
	var inside_loop := _world.world_state.read_geometry()
	inside_loop.walkways = [PackedVector2Array([Vector2(500, 350), Vector2(780, 350)])]
	var inside_pieces: Array = await view.view._walkway_polygons(inside_loop)
	_check(inside_pieces.any(func(polygon): return Geometry2D.is_point_in_polygon(Vector2(640, 350), polygon)), "A footpath inside a closed rail loop is not covered by the loop")
	# Funkční části původních kombinovaných časových kontrol (čas měří perf_timing).
	var multi_loop := State.Geometry.new()
	var dense_path := PackedVector2Array()
	for idx in 4:
		var cx := 200.0 + idx * 170.0
		for step in 150:
			var a := PI + (TAU + PI) * float(step) / 149.0
			dense_path.append(Vector2(cx + cos(a) * 80.0, 400.0 + sin(a) * 65.0))
	multi_loop.walkways = [dense_path]
	var multi_pieces: Array = await view.view._walkway_polygons(multi_loop)
	var multi_triangulated := not multi_pieces.is_empty()
	for polygon in multi_pieces:
		if Geometry2D.triangulate_polygon(polygon).is_empty(): multi_triangulated = false
	var holes_open := true
	for idx in 4:
		if multi_pieces.any(func(polygon): return Geometry2D.is_point_in_polygon(Vector2(200.0 + idx * 170.0, 400.0), polygon)):
			holes_open = false
	_check(multi_triangulated and holes_open, "A dense multi-loop footpath splits all holes into triangulable pieces")
	var scenery_probe := TreeLayout.new()
	scenery_probe._index(Vector2(1, 65), Vector2(100000000, 64), 26.0)
	var blockers_probe = RailsideBlockers.new(State.Geometry.new())
	blockers_probe._index(Vector2(1, 65), Vector2(100000000, 64), "walkway")
	_check(scenery_probe._index_cells <= TreeLayout.MAX_INDEX_CELLS and blockers_probe._index_cells <= RailsideBlockers.MAX_INDEX_CELLS,
		"Long footpaths in 3D and railside indexes keep their cell budget")
	_check(root.canvas_cull_mask == ViewMode.OVERLAY_BIT and not toolbar._panel.visible and toolbar._view_3d.visible, "3D hides the 2D map and building tools but keeps the top buttons")
	_check(toolbar._view_3d.selected and not toolbar._view_map.selected, "The 3D button is highlighted while in 3D")
	var warm_builds: int = view.view.geometry_builds
	_world._walkways.paths.append(PackedVector2Array([Vector2(200, 100), Vector2(500, 100)]))
	_world.world_state.notify_edited()
	await view.view.ensure_built(_world.world_state, true)
	_check(view.view.geometry_builds > warm_builds, "A footpath edit rebuilds the static 3D world")
	_group_begin("_infrastructure_cache_checks")
	_infrastructure_cache_checks(view.view)
	_group_end()
	_group_begin("_landscape_bridge_cache_checks")
	await _landscape_bridge_cache_checks(view.view)
	_group_end()
	_group_begin("_cold_rebuild_cache_checks")
	await _cold_rebuild_cache_checks(view.view)
	_group_end()
	_group_begin("_guard_checks")
	_guard_checks(view)
	_group_end()
	_group_begin("field_crop_checks.run")
	await preload("res://tests/field_crop_checks.gd").run(_world, _check)
	_group_end()
	_group_begin("_traffic_light_cache_checks")
	await _traffic_light_cache_checks()
	_group_end()
	_group_begin("_a2_smoothness_checks")
	await _a2_smoothness_checks()
	_group_end()

	await _prepare_fixture_s5()
	var cull_checks = load("res://tests/cull_render_checks.gd")
	var perf_fixes = load("res://experiments/view3d/perf_fixes.gd")
	perf_fixes.reset()
	var production_fixes: String = perf_fixes.label()
	_group_begin("cull_render_checks.run")
	await cull_checks.run(self)
	_group_end()
	_check(root.canvas_cull_mask == ViewMode.ALL_LAYERS and perf_fixes.label() == production_fixes,
		"The cull checks leave the map visible with every production fix on")
	_group_begin("cull_render_checks.cleanup")
	await cull_checks.cleanup(self)
	_group_end()
	_group_begin("_wish_cloud_checks")
	await _wish_cloud_checks()
	_group_end()
	_group_begin("_sliced_build_checks")
	await _sliced_build_checks()
	_group_end()
	await _finish()


## The first thought cloud of a view is drawn in advance under the preparation notice,
## and a new cloud runs the drawing of that one only.
func _wish_cloud_checks() -> void:
	_world = await TestSupport.fresh_world(self, _world)
	root.canvas_cull_mask = ViewMode.ALL_LAYERS
	var warm: Array = []
	_world._toolbar.activate(Main.Toolbar.Action.VIEW_3D)
	for i in 600:
		var controller = _world.view_mode
		if controller != null and controller.view != null:
			var holder = controller.view._wish_warm
			if holder != null and warm.is_empty():
				for sprite: Sprite3D in holder.get_children():
					warm.append({"texture": sprite.texture, "region": sprite.region_enabled, "rect": sprite.region_rect,
						"billboard": sprite.billboard, "filter": sprite.texture_filter, "size": sprite.pixel_size,
						"range": sprite.visibility_range_end, "aabb": sprite.custom_aabb.size.x, "dots": sprite.get_meta("wish_dots", false)})
			elif holder == null and _world.in_3d() and not controller.preparing: break
		await process_frame
	await _settle()
	var view: WorldView = _world.view_mode.view
	var drawn_in_advance: bool = warm.size() == 2 and warm.filter(func(entry): return entry.dots).size() == 1 \
		and warm.all(func(entry): return entry.billboard == BaseMaterial3D.BILLBOARD_ENABLED and entry.filter == BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS \
			and entry.size < 0.00001 and entry.range == 0.0 and entry.aabb >= 1000.0) \
		and view._wish_viewport != null and warm[0].texture == view._wish_viewport.get_texture() and warm[0].region \
		and warm[1].texture == view._wish_dots_viewport.get_texture()
	_check(drawn_in_advance, "Preparing 3D draws one cloud with its dots in advance, too small to be seen")
	var bubbles := func(of: WorldView): return of.find_children("*", "Sprite3D", true, false).filter(func(node): return node.get_meta("wish_bubble", false))
	_check(view._wish_warm == null and bubbles.call(view).is_empty() and view._wish_slots.is_empty()
		and view._wish_sheet != null and view._wish_sheet.items.is_empty() and view._wish_sheet.get_child_count() == 0,
		"The advance cloud leaves no sprite, no picture and no used slot behind")
	_check(not view.needs_build(_world.world_state), "The advance cloud is not part of the 3D rebuild signature")
	view.rebuild(_world.world_state)
	_check(view._wish_warm == null and view._wish_sheet.get_child_count() == 0, "A view draws the advance cloud once, not again on a rebuild")
	var first: int = view._wish_slot("house")
	await process_frame
	var drawn := []
	for i in view._wish_sheet.get_child_count():
		view._wish_sheet.get_child(i).draw.connect(func(): drawn.append(i))
	var second: int = view._wish_slot("garden")
	if view._wish_sheet.get_child_count() > 1: view._wish_sheet.get_child(1).draw.connect(func(): drawn.append(1))
	await process_frame
	_check(first == 0 and second == 1 and view._wish_sheet.get_child_count() == 2 and drawn == [1],
		"Adding a cloud to the sheet draws that cloud only (%s)" % str(drawn))
	# The pennant of a goal that is a stop or a station, in both layouts.
	var flags := []
	for spec in ["car>bus1", "car>trip2|c", "car>bus"]:
		var pen := FillPen.new()
		WorldView.WishArt.draw_bubble(pen, spec)
		flags.append([1, 2].filter(func(flag): return StationFlags.color(flag) in pen.fills))
	_check(flags == [[1], [2], []], "A lift to a stop or a station shows its pennant (%s)" % str(flags))
	# A full sheet: whoever wishes for something new simply has no cloud.
	view._wish_slot("car>bus1|c")
	for i in WorldView.WISH_ATLAS_COLS * WorldView.WISH_ATLAS_ROWS: view._wish_slot("trip%d" % i)
	var full: int = WorldView.WISH_ATLAS_COLS * WorldView.WISH_ATLAS_ROWS
	var figure := Node3D.new()
	view._add_wish_bubble(figure, "car>trip2")
	_check(view._wish_slots.size() == full and view._wish_sheet.get_child_count() == full and figure.get_child_count() == 0, "A full sheet gives no cloud and takes no slot")
	view._add_wish_bubble(figure, "car>bus1|c")
	_check(figure.get_child_count() > 0 and view._wish_slots.size() == full, "Clouds already on it are still shown")
	figure.free()
	await _leave_to_map(_world._toolbar)
	# Back to the map at once: no sync is left to count the advance cloud down.
	_world = await TestSupport.fresh_world(self, _world)
	root.canvas_cull_mask = ViewMode.ALL_LAYERS
	_world._toolbar.activate(Main.Toolbar.Action.VIEW_3D)
	var controller = _world.view_mode
	var cancelled: bool = controller.preparing
	_world._toolbar.activate(Main.Toolbar.Action.VIEW_MAP)
	for i in 600:
		await process_frame
		if not controller.preparing and not controller._notice.visible: break
	view = controller.view
	_check(cancelled and not _world.in_3d() and view._wish_sheet != null and view._wish_warm == null and view._wish_sheet.get_child_count() == 0
		and bubbles.call(view).is_empty(), "A cancelled preparation leaves no advance cloud behind")
	controller.synchronous_preparation = true
	_world.world_state.generation += 1
	_world._toolbar.activate(Main.Toolbar.Action.VIEW_3D)
	var pending: bool = view._wish_warm != null
	_world._toolbar.activate(Main.Toolbar.Action.VIEW_MAP)
	_check(pending and view._wish_warm == null and view._wish_sheet.get_child_count() == 0 and bubbles.call(view).is_empty(),
		"Returning to the map ends the advance cloud at once")
	# A real cloud that arrives before the advance one is gone takes its place.
	var fresh := WorldView.new()
	root.add_child(fresh)
	fresh.rebuild(_world.world_state)
	var replaced = fresh._wish_warm
	var had_one: bool = replaced != null
	_world.world_state.generation += 1
	fresh.rebuild(_world.world_state)
	_check(had_one and not is_instance_valid(replaced) and fresh._wish_warm != null and fresh._wish_sheet.get_child_count() == 1,
		"A replaced world ends the advance cloud of the old one")
	var waiting: bool = fresh._wish_warm != null
	var slot: int = fresh._wish_slot("boat0")
	_check(waiting and slot == 0 and fresh._wish_warm == null and fresh._wish_sheet.items == ["boat0"] and fresh._wish_sheet.get_child_count() == 1,
		"A real cloud replaces the advance one that is still there")
	fresh.queue_free()
	await process_frame


func _sync_cache_checks(view: ViewMode) -> void:
	var world_view = view.view
	var car = _world._cars[0]
	var rider = car.seats[0].load_item
	_check(rider != null, "3D sync fixture seats one passenger in a car")
	if rider == null: return
	world_view.sync()
	var car_model: Node3D = world_view.models.get(car.get_instance_id())
	var rider_model: Node3D = world_view.payloads.get(rider.get_instance_id())
	_check(car_model != null and rider_model != null, "The 3D view projects the car and its seated passenger")
	if car_model == null or rider_model == null: return
	var car_before: Transform3D = car_model.transform
	var rider_before: Transform3D = rider_model.transform
	for i in 3: world_view.sync()
	_check(car_model.transform == car_before and rider_model.transform == rider_before, "Repeated sync at rest keeps vehicle and passenger transforms")
	car.position += Vector2(12, 0)
	car.rotation += 0.05
	world_view.sync()
	_check(car_model.transform != car_before and rider_model.transform != rider_before, "A moved car and its seated passenger reach the 3D view")
	var glass: MeshInstance3D = car_model.get_meta("glass")
	glass.visible = false
	world_view.sync()
	_check(not rider_model.visible, "A hidden car window hides its passenger")
	for i in 2: world_view.sync()
	glass.visible = true
	world_view.sync()
	_check(rider_model.visible, "A restored car window shows its passenger after idle frames")
	# A wish bubble appears, fades while walking and clears again; idle frames
	# in between must not freeze the last state.
	var walker := Main.Cargo.new()
	walker.character_kind = "person"
	walker.person_color = Main.TRAIN_COLORS[0]
	_world._cargo_layer.add_child(walker)
	_world._cargo.append(walker)
	walker.position = Vector2(330, 680)
	walker.set_wish("house")
	walker.walk_to(Vector2(430, 680), 10.0)
	world_view.sync()
	var walker_model: Node3D = world_view.payloads.get(walker.get_instance_id())
	_check(walker_model != null and is_equal_approx(_bubble_transparency(walker_model), WorldView.WISH_WALK_TRANSPARENCY), "A walking figure has a faded wish bubble")
	for i in 2: world_view.sync()
	walker.place(_world._cargo_layer, walker.position, false)
	world_view.sync()
	_check(is_equal_approx(_bubble_transparency(walker_model), 0.0), "A figure that stopped walking gets a full wish bubble after idle frames")
	for i in 2: world_view.sync()
	walker.walk_to(Vector2(330, 680), 10.0)
	world_view.sync()
	_check(is_equal_approx(_bubble_transparency(walker_model), WorldView.WISH_WALK_TRANSPARENCY), "Walking again fades the same bubble after idle frames")
	walker.place(_world._cargo_layer, walker.position, false)
	world_view.sync()
	var bubble_sprite: Sprite3D = null
	for child in walker_model.get_children():
		if child.get_meta("wish_bubble", false) and child is Sprite3D:
			bubble_sprite = child
	_check(bubble_sprite != null and bubble_sprite.billboard == BaseMaterial3D.BILLBOARD_ENABLED and bubble_sprite.region_enabled, "3D wish bubble is a camera-facing billboard sprite from the shared atlas")
	walker.set_wish("bus1")
	walker.journey_wish = "garden"
	world_view.sync()
	var badged_model: Node3D = world_view.payloads.get(walker.get_instance_id())
	_check(walker.wish_spec() == "bus1>garden" and world_view._wish_slots.has("bus1>garden") and badged_model != null, "A transit wish with a final destination gets its own badged billboard slot")
	walker.wish_compact = true
	world_view.sync()
	_check(walker.wish_spec() == "bus1>garden|c" and world_view._wish_slots.has("bus1>garden|c"), "Crowded figures switch to the compact vertical billboard slot")
	var neighbor := Main.Cargo.new()
	neighbor.character_kind = "person"
	_world._cargo_layer.add_child(neighbor)
	_world._cargo.append(neighbor)
	neighbor.position = walker.position + Vector2(0, 20)
	neighbor.set_wish("bus1")
	neighbor.journey_wish = "garden"
	_world._refresh_wish_crowding()
	world_view.sync()
	var neighbor_model: Node3D = world_view.payloads.get(neighbor.get_instance_id())
	_check(not walker.wish_hidden and neighbor.wish_hidden and neighbor.wish == "bus1" and neighbor.wish_spec().is_empty() and _bubble_transparency(neighbor_model) < 0.0, "Equal nearby wishes share one bubble without changing the wish or creating a 3D billboard")
	neighbor.position = walker.position + Vector2(0, 100)
	_world._refresh_wish_crowding()
	_check(neighbor.wish_hidden, "Equal wish grouping remains stable within the exit distance")
	neighbor.position = walker.position + Vector2(0, 109)
	_world._refresh_wish_crowding()
	_check(not neighbor.wish_hidden, "Equal wishes separate beyond the exit distance")
	neighbor.position = walker.position + Vector2(0, 100)
	_world._refresh_wish_crowding()
	_check(not neighbor.wish_hidden, "Equal wishes stay separate outside the entry distance")
	neighbor.set_wish("house")
	neighbor.position = walker.position + Vector2(30, 0)
	_world._refresh_wish_crowding()
	_check(walker.wish_spec().ends_with("|c") and neighbor.wish_spec().ends_with("|c"), "Different wishes side by side use compact clouds")
	neighbor.position = walker.position + Vector2(0, 20)
	_world._refresh_wish_crowding()
	world_view.sync()
	var left_spec := walker.wish_spec()
	var right_spec := neighbor.wish_spec()
	var slot_count: int = world_view._wish_slots.size()
	_check(left_spec.ends_with("|l") and right_spec.ends_with("|r") and world_view._wish_slot(left_spec) == world_view._wish_slot("bus1>garden|r") and world_view._wish_slot(right_spec) == world_view._wish_slot("house|l") and world_view._wish_slots.size() == slot_count, "Both leaning directions reuse one dotless atlas slot per wish")
	var left_model: Node3D = world_view.payloads.get(walker.get_instance_id())
	var right_model: Node3D = world_view.payloads.get(neighbor.get_instance_id())
	var left_offset := 0.0
	var right_offset := 0.0
	for child in left_model.get_children():
		if child.get_meta("wish_bubble", false) and not child.get_meta("wish_dots", false) and child is Sprite3D: left_offset = child.offset.x
	for child in right_model.get_children():
		if child.get_meta("wish_bubble", false) and not child.get_meta("wish_dots", false) and child is Sprite3D: right_offset = child.offset.x
	_check(left_offset < 0.0 and right_offset > 0.0 and WorldView.WISH_ATLAS_W == 216, "Leaning billboards move in opposite directions with the original atlas width")
	var left_dots: Sprite3D = null
	var right_dots: Sprite3D = null
	for child in left_model.get_children():
		if child.get_meta("wish_dots", false): left_dots = child
	for child in right_model.get_children():
		if child.get_meta("wish_dots", false): right_dots = child
	_check(left_dots != null and right_dots != null and left_dots.flip_h and not right_dots.flip_h and left_dots.offset.x == 0.0 and right_dots.offset.x == 0.0 and left_dots.billboard == BaseMaterial3D.BILLBOARD_ENABLED, "Separate thought dots remain anchored over each head and point to the correct side")
	walker.walk_to(walker.position + Vector2(100, 0), 10.0)
	world_view.sync()
	_check(is_equal_approx(left_dots.transparency, WorldView.WISH_WALK_TRANSPARENCY) and is_equal_approx(_bubble_transparency(left_model), left_dots.transparency), "Walking fades the separate thought dots with their cloud")
	walker.place(_world._cargo_layer, walker.position, false)

	neighbor.position = walker.position + Vector2(24, 20)
	_world._refresh_wish_crowding()
	_check(walker.wish_side == "l" and neighbor.wish_side == "r", "Sideways layout stays stable within the directional hysteresis band")
	neighbor.position = walker.position + Vector2(27, 20)
	_world._refresh_wish_crowding()
	_check(walker.wish_compact and neighbor.wish_compact, "A clearly horizontal neighbor selects compact layout")
	neighbor.position = walker.position + Vector2(20, 24)
	_world._refresh_wish_crowding()
	_check(walker.wish_compact and neighbor.wish_compact, "Compact layout stays stable within the directional hysteresis band")
	neighbor.position = walker.position + Vector2(20, 27)
	_world._refresh_wish_crowding()
	_check(walker.wish_side == "l" and neighbor.wish_side == "r", "A clearly vertical neighbor selects sideways layout")
	neighbor.position = walker.position + Vector2(0, -20)
	_world._refresh_wish_crowding()
	_check(walker.wish_side == "l" and neighbor.wish_side == "r", "The same neighbor keeps the chosen sides across a vertical crossing")
	_world._cargo.erase(neighbor)
	neighbor.queue_free()
	walker.wish_side = ""
	walker.wish_compact = false
	walker.journey_wish = ""
	walker.set_wish("")
	world_view.sync()
	_crowding_parity_checks()
	var train = _world._trains[0]
	train.set_stopped(true)
	var locomotive = train.cars[0]
	var locomotive_model: Node3D = world_view.models.get(locomotive.get_instance_id())
	var locomotive_before: Transform3D = locomotive_model.transform
	for i in 2: world_view.sync()
	_check(locomotive_model.transform == locomotive_before, "A standing train keeps its 3D transform on idle syncs")
	train._head += 6.0
	train._place_cars()
	world_view.sync()
	_check(locomotive_model.transform != locomotive_before, "A moved locomotive reaches the 3D view after idle syncs")
	# Leave no seated figure behind: a later scenario frees this car.
	car.seats[0].load_item = null
	rider.get_parent().remove_child(rider)
	_world._cargo.erase(rider)
	rider.queue_free()
	world_view.sync()
	await _payload_pool_parity_checks(world_view)


func _payload_pool_parity_checks(world_view) -> void:
	var state: State = _world.world_state
	var car = _world._cars[0]
	var fig := Main.Cargo.new()
	fig.character_kind = "person"
	fig.person_color = Main.TRAIN_COLORS[0]
	_world._cargo_layer.add_child(fig)
	_world._cargo.append(fig)
	fig.position = Vector2(360, 660)
	var fig_id: int = fig.get_instance_id()
	world_view.sync()
	# 1. Pooled read_payloads_into matches detached read_payloads without aliasing.
	var pooled_buf: Array[State.PayloadPose] = []
	var pooled_map: Dictionary = {}
	state.read_payloads_into(pooled_buf, pooled_map)
	state.read_payloads_into(pooled_buf, pooled_map)
	var detached: Array[State.PayloadPose] = state.read_payloads()
	var parity_ok := pooled_buf.size() == detached.size()
	var aliased := false
	if parity_ok:
		for i in pooled_buf.size():
			var a: State.PayloadPose = pooled_buf[i]
			var b: State.PayloadPose = detached[i]
			if a == b:
				aliased = true
			if a.id != b.id or a.owner_id != b.owner_id or a.kind != b.kind or a.transform != b.transform \
					or a.color != b.color or a.look != b.look or a.christmas != b.christmas \
					or not is_equal_approx(a.height, b.height) or not is_equal_approx(a.hop, b.hop) \
					or a.seat != b.seat or a.support_kind != b.support_kind or a.produce != b.produce \
					or a.wish != b.wish or a.moving != b.moving or a.walking != b.walking \
					or not is_equal_approx(a.walk_phase, b.walk_phase) \
					or not is_equal_approx(a.walk_bob, b.walk_bob) \
					or not is_equal_approx(a.walk_distance, b.walk_distance) \
					or is_nan(a.heading) != is_nan(b.heading) \
					or (not is_nan(a.heading) and not is_equal_approx(a.heading, b.heading)):
				parity_ok = false
				break
	_check(parity_ok and not aliased, "Pooled payload reads match detached read_payloads without aliasing")
	# 2. Detached snapshot keeps captured values even after pooled reuse mutates the pool entry.
	var det_fig: State.PayloadPose = null
	for p in detached:
		if p.id == fig_id:
			det_fig = p
			break
	var det_origin_before: Vector2 = det_fig.transform.origin
	fig.position += Vector2(20, 0)
	state.read_payloads_into(pooled_buf, pooled_map)
	_check(det_fig != null and det_fig.transform.origin == det_origin_before and pooled_map[fig_id].transform.origin != det_origin_before, "Detached read_payloads snapshot stays immutable while read_payloads_into reuses pooled DTOs")
	fig.position = Vector2(360, 660)
	world_view.sync()
	# 3. Reparenting clears previous support/owner fields cleanly.
	var seat_before: int = world_view._live_payload_poses.get(fig_id).owner_id if world_view._live_payload_poses.has(fig_id) else -1
	fig.place(car.seats[0], Vector2.ZERO, false)
	car.seats[0].load_item = fig
	world_view.sync()
	var seated_pose: State.PayloadPose = world_view._live_payload_poses.get(fig_id)
	_check(seat_before == 0 and seated_pose != null and seated_pose.owner_id == car.get_instance_id() and seated_pose.support_kind.is_empty() and seated_pose.height == 0.0, "Reparenting a pooled payload into a car updates owner and clears ground fields")
	car.seats[0].load_item = null
	fig.place(_world._cargo_layer, Vector2(360, 660), false)
	world_view.sync()
	var ground_pose: State.PayloadPose = world_view._live_payload_poses.get(fig_id)
	_check(ground_pose != null and ground_pose.owner_id == 0 and ground_pose.seat == -1, "Reparenting a pooled payload back to the ground clears owner and seat")
	# 4. Stationary hop updates immediately and resets to zero after settling.
	fig.hop(true)
	fig._process(0.15)
	world_view.sync()
	var hopped: float = world_view._live_payload_poses[fig_id].hop
	fig._process(1.0)
	world_view.sync()
	var unhopped: float = world_view._live_payload_poses[fig_id].hop
	_check(hopped > 0.01 and is_zero_approx(unhopped), "A stationary tap hop updates the pooled payload pose and clears back to zero")
	# 5. Ground crate preserves its tap bounce and returns to zero after settling.
	var crate := Main.Cargo.new()
	_world._cargo_layer.add_child(crate)
	_world._cargo.append(crate)
	crate.position = Vector2(390, 660)
	var crate_id: int = crate.get_instance_id()
	world_view.sync()
	var crate_idle_hop: float = world_view.pose_for(crate_id).hop
	crate.hop(true)
	crate._process(0.15)
	world_view.sync()
	var crate_hopped: float = world_view.pose_for(crate_id).hop
	crate._process(1.0)
	world_view.sync()
	var crate_settled_hop: float = world_view.pose_for(crate_id).hop
	_check(is_zero_approx(crate_idle_hop) and crate_hopped > 0.01 and is_zero_approx(crate_settled_hop), "A tapped ground crate preserves its hop bounce in pooled sync and clears back to zero")
	crate.get_parent().remove_child(crate)
	_world._cargo.erase(crate)
	crate.queue_free()
	world_view.sync()
	# 6. A walk finishing between 3D syncs still surfaces its 120 ms stop-bob fade.
	world_view.sync()
	fig._start_stop_bob(Main.Cargo.WALK_BOB)
	world_view.sync()
	var fade_bob: float = world_view.pose_for(fig_id).walk_bob
	var fade_hop: float = world_view.pose_for(fig_id).hop
	fig._set_stop_bob(0.0)
	if fig._walk_stop_tween != null:
		fig._walk_stop_tween.kill()
		fig._walk_stop_tween = null
	world_view.sync()
	var cleared_bob: float = world_view.pose_for(fig_id).walk_bob
	var cleared_hop: float = world_view.pose_for(fig_id).hop
	_check(fade_bob > 0.01 and fade_hop > 0.01 and is_zero_approx(cleared_bob) and is_zero_approx(cleared_hop), "Stop-bob fade missed during walking frames still updates pooled walk_bob and hop then clears to zero")
	# 7. Wish change updates immediately on pooled payload and 3D model.
	fig.set_wish("house")
	world_view.sync()
	var wish_pose: State.PayloadPose = world_view._live_payload_poses[fig_id]
	_check(wish_pose.wish == "house" and _bubble_transparency(world_view.payloads[fig_id]) >= 0.0, "Setting a wish on an idle pooled payload immediately adds its bubble")
	fig.set_wish("")
	world_view.sync()
	_check(world_view._live_payload_poses[fig_id].wish.is_empty() and _bubble_transparency(world_view.payloads[fig_id]) < 0.0, "Clearing a wish on an idle pooled payload immediately removes its bubble")
	# 8. Pause mid-walk preserves moving/walking/phase in the pooled DTO.
	var prev_paused: bool = state.paused
	fig.walk_to(Vector2(480, 660), 4.0)
	await process_frame
	state.paused = true
	fig.sync_pause()
	world_view.sync()
	var p1: State.PayloadPose = world_view._live_payload_poses[fig_id]
	var paused_ok: bool = p1.moving and p1.walking
	var paused_dist: float = p1.walk_distance
	await process_frame
	world_view.sync()
	var p2: State.PayloadPose = world_view._live_payload_poses[fig_id]
	_check(paused_ok and p2.moving and p2.walking and is_equal_approx(p2.walk_distance, paused_dist), "Pausing mid-walk keeps pooled payload motion state frozen and accurate")
	state.paused = prev_paused
	fig.sync_pause()
	fig.place(_world._cargo_layer, Vector2(360, 660), false)
	world_view.sync()
	# 9. A new person look arriving in a settled scene triggers prepare_person_shapes before ModelLOD.character.
	world_view.sync()
	var newcomer := Main.Cargo.new()
	newcomer.character_kind = "person"
	newcomer.look = 7
	newcomer.person_color = Main.TRAIN_COLORS[1]
	_world._cargo_layer.add_child(newcomer)
	_world._cargo.append(newcomer)
	newcomer.position = Vector2(420, 660)
	var saved_lod = world_view.model_lod
	var spy := PrepareSpyLOD.new()
	spy.configure(world_view)
	world_view.model_lod = spy
	world_view._sync_payloads() # warm spy instance id so scene is settled on spy
	world_view._dress_settled = world_view.person_dress
	world_view._shapes_settled_dress = world_view.person_dress
	world_view._person_shapes_dirty = false
	var idle_calls_before: int = spy.prepare_calls
	world_view.sync()
	var idle_skipped: bool = spy.prepare_calls == idle_calls_before
	spy.first_event = ""
	var calls_before: int = spy.prepare_calls
	var spy_look_fig := Main.Cargo.new()
	spy_look_fig.character_kind = "person"
	spy_look_fig.look = 11
	spy_look_fig.person_color = Main.TRAIN_COLORS[2]
	_world._cargo_layer.add_child(spy_look_fig)
	_world._cargo.append(spy_look_fig)
	spy_look_fig.position = Vector2(450, 660)
	world_view.sync()
	var prepared_first: bool = idle_skipped and spy.prepare_calls == calls_before + 1 and spy.first_event == "prepare"
	world_view.model_lod = saved_lod
	for extra in [newcomer, spy_look_fig]:
		extra.get_parent().remove_child(extra)
		_world._cargo.erase(extra)
		extra.queue_free()
	world_view.sync()
	_check(prepared_first, "A new person look in a settled scene runs prepare_person_shapes before ModelLOD.character")
	# 10. Removal sweeps all payload caches (no stale record/pool/pose entries).
	fig.get_parent().remove_child(fig)
	_world._cargo.erase(fig)
	fig.queue_free()
	world_view.sync()
	_check(not world_view.payloads.has(fig_id) and not world_view._payload_records.has(fig_id) and not world_view._payload_pose_pool.has(fig_id) and not world_view._live_payload_poses.has(fig_id), "Removing a payload clears payloads, records, pose pool and live poses")
	# 7. Same-world rebuild preserves records and re-syncs keys cleanly.
	var count_before: int = world_view.payloads.size()
	world_view.rebuild(state)
	while world_view.build_running:
		await process_frame
	_check(world_view.payloads.size() == count_before and world_view._payload_records.size() == count_before, "Same-world rebuild preserves synchronized payload records")
	# 8. Generation bump rebuild clears payload caches and parent category cache.
	var saved_gen: int = state.generation
	state.generation += 1
	world_view.rebuild(state)
	while world_view.build_running:
		await process_frame
	var gen_cleared_ok: bool = state._payload_parent_cats_gen == state.generation and world_view.payloads.size() == count_before
	state.generation = saved_gen
	world_view.rebuild(state)
	while world_view.build_running:
		await process_frame
	_check(gen_cleared_ok and world_view._payload_pose_pool.size() == world_view._payload_records.size(), "World generation rebuild resets parent category and payload pool caches cleanly")

func _bubble_transparency(model: Node3D) -> float:
	for child in model.get_children():
		if child.get_meta("wish_bubble", false) and child is GeometryInstance3D:
			return child.transparency
	return -1.0

func _cache_geometry() -> State.Geometry:
	var geometry := State.Geometry.new()
	var track := State.TrackData.new()
	track.id = 7
	var curve := Curve2D.new()
	curve.bake_interval = 4.0
	for x in [0.0, 400.0, 800.0]: curve.add_point(Vector2(x, 0))
	track.curve = curve
	geometry.tracks.append(track)
	geometry.roads = [PackedVector2Array([Vector2(0, 260), Vector2(800, 260)])]
	geometry.walkways = [PackedVector2Array([Vector2(100, 500), Vector2(500, 500)])]
	geometry.road_bridges = [{"road": 0, "interval": Vector2(320, 380)}]
	var bridge := State.FeatureData.new()
	bridge.kind = "bridge"
	bridge.track_id = 7
	bridge.offset = 400.0
	bridge.half_length = 60.0
	geometry.features.append(bridge)
	return geometry


## A crossing at the fixture's road under the rail bridge.

func _cache_crossing(id: int, direction: Vector2) -> State.FeatureData:
	var crossing := State.FeatureData.new()
	crossing.id = id
	crossing.kind = "crossing"
	crossing.track_id = 7
	crossing.offset = 400.0
	crossing.road_origin = Vector2(400, 260)
	crossing.road_direction = direction
	return crossing


## Warms the shared fixture, then changes exactly one configure input. The changed
## input must miss the cache; the caller checks the recomputed height afterwards.

func _cache_change_miss(infra, renderer, base, base_crossings: Array,
		changed, changed_crossings: Array, label: String) -> void:
	infra.configure(renderer, base, base_crossings)
	var misses: int = infra.configure_cache_misses
	infra.configure(renderer, changed, changed_crossings)
	_check(infra.configure_cache_misses == misses + 1, label)


## A change of only landscape, season or houses must reuse every derived rail,
## road and water height; any real change of those inputs must recompute them.

func _infrastructure_cache_checks(renderer) -> void:
	var infra = Infrastructure.new()
	infra.configure(renderer, _cache_geometry(), [])
	_check(infra.configure_cache_misses == 1 and infra.configure_cache_hits == 0, "The first infrastructure configure is a cache miss")
	var rail_before: float = infra.rail_height(7, 400.0)
	var road_before: float = infra.road_height(0, 350.0)
	_check(rail_before > 0.5 and is_equal_approx(road_before, Infrastructure.ROAD_HEIGHT), "The cache fixture builds a rail bridge and a road bridge")

	infra.configure(renderer, _cache_geometry(), [])
	_check(infra.configure_cache_hits == 1 and infra.configure_cache_misses == 1, "Identical geometry reuses the cached infrastructure")

	var scenery := _cache_geometry()
	scenery.landscape = {Vector2i(3, 3): "forest"}
	scenery.season = "winter"
	var house := State.FeatureData.new()
	house.kind = "house"
	house.transform = Transform2D(0.0, Vector2(200, 200))
	scenery.features.append(house)
	infra.configure(renderer, scenery, [])
	_check(infra.configure_cache_hits == 2 and infra.configure_cache_misses == 1, "A landscape, season or house change reuses the infrastructure")
	_check(is_equal_approx(infra.rail_height(7, 400.0), rail_before), "A clean scenery edit keeps the same bridge height")

	# The gate id and arm direction only belong to build(); the heights must survive.
	var crossing := _cache_crossing(99, Vector2.RIGHT)
	var other_crossing := _cache_crossing(100, Vector2.DOWN)
	infra.configure(renderer, _cache_geometry(), [crossing])
	var tight: float = infra.rail_height(7, 340.0)
	var hits: int = infra.configure_cache_hits
	infra.configure(renderer, _cache_geometry(), [other_crossing])
	_check(infra.configure_cache_hits == hits + 1 and infra.crossings[0] == other_crossing and is_equal_approx(infra.rail_height(7, 340.0), tight), "A crossing id or gate direction change reuses the heights and refreshes crossings")

	var base := _cache_geometry()
	infra.configure(renderer, base, [])
	var road_plain: float = infra.road_height(0, 350.0)
	var without_bridge := _cache_geometry()
	without_bridge.road_bridges.clear()
	_cache_change_miss(infra, renderer, base, [], without_bridge, [], "Removing a road bridge misses the cache")
	_check(is_equal_approx(road_plain, Infrastructure.ROAD_HEIGHT) and is_zero_approx(infra.road_height(0, 350.0)), "Removing a road bridge drops the road deck")

	base = _cache_geometry()
	var with_lake := _cache_geometry()
	with_lake.lakes = [PackedVector2Array([Vector2(300, 230), Vector2(410, 230), Vector2(410, 290), Vector2(300, 290)])]
	infra.configure(renderer, base, [])
	road_plain = infra.road_height(0, 350.0)
	_cache_change_miss(infra, renderer, base, [], with_lake, [], "Adding a lake under the road bridge misses the cache")
	_check(infra.road_height(0, 350.0) > road_plain + 0.5, "A lake under the road bridge raises the deck")

	base = _cache_geometry()
	var with_walkway := _cache_geometry()
	with_walkway.walkways = [PackedVector2Array([Vector2(300, 0), Vector2(500, 0)])]
	infra.configure(renderer, base, [])
	rail_before = infra.rail_height(7, 400.0)
	_cache_change_miss(infra, renderer, base, [], with_walkway, [], "Adding a footpath under the rail bridge misses the cache")
	_check(infra.rail_height(7, 400.0) > rail_before + 0.3, "A footpath under the rail bridge raises the deck")

	base = _cache_geometry()
	var moved_road := _cache_geometry()
	moved_road.roads = [PackedVector2Array([Vector2(0, 0), Vector2(800, 0)])]
	infra.configure(renderer, base, [])
	rail_before = infra.rail_height(7, 400.0)
	_cache_change_miss(infra, renderer, base, [], moved_road, [], "Moving a road under the rail bridge misses the cache")
	_check(infra.rail_height(7, 400.0) > rail_before + 0.5, "Moving a road under the rail bridge raises the deck")

	base = _cache_geometry()
	var moved_track := _cache_geometry()
	var moved_curve := Curve2D.new()
	moved_curve.bake_interval = 4.0
	for x in [0.0, 400.0, 800.0]: moved_curve.add_point(Vector2(x, 260))
	moved_track.tracks[0].curve = moved_curve
	infra.configure(renderer, base, [])
	rail_before = infra.rail_height(7, 400.0)
	_cache_change_miss(infra, renderer, base, [], moved_track, [], "Moving the track onto a road misses the cache")
	_check(infra.rail_height(7, 400.0) > rail_before + 0.5, "Moving the track onto a road raises its bridge")

	base = _cache_geometry()
	var moved_bridge := _cache_geometry()
	moved_bridge.features[0].offset = 700.0
	infra.configure(renderer, base, [])
	rail_before = infra.rail_height(7, 400.0)
	_cache_change_miss(infra, renderer, base, [], moved_bridge, [], "Moving a rail bridge feature misses the cache")
	_check(infra.rail_height(7, 400.0) < rail_before - 0.1 and infra.rail_height(7, 700.0) > 0.3, "Moving the rail bridge moves its deck")

	base = _cache_geometry()
	var longer_bridge := _cache_geometry()
	longer_bridge.features[0].half_length = 120.0
	infra.configure(renderer, base, [])
	var old_edge: float = infra.rail_height(7, 290.0)
	_cache_change_miss(infra, renderer, base, [], longer_bridge, [], "Extending a rail bridge misses the cache")
	_check(infra.rail_height(7, 290.0) > old_edge + 0.3, "Extending the rail bridge raises the deck at its old edge")

	base = _cache_geometry()
	var with_crossing := _cache_geometry()
	var new_crossing := _cache_crossing(99, Vector2.RIGHT)
	infra.configure(renderer, base, [])
	rail_before = infra.rail_height(7, 340.0)
	_cache_change_miss(infra, renderer, base, [], with_crossing, [new_crossing], "Adding a crossing misses the cache")
	_check(not infra.road_levels.is_empty() and infra.rail_height(7, 340.0) < rail_before, "A new crossing tightens the rail bridge")

	infra.configure(renderer, base, [])
	var bridge_height: float = infra.rail_height(7, 400.0)
	infra.clear_cache()
	var cold_misses: int = infra.configure_cache_misses
	infra.configure(renderer, base, [])
	_check(infra.configure_cache_misses == cold_misses + 1 and is_equal_approx(infra.rail_height(7, 400.0), bridge_height), "clear_cache() recomputes unchanged data with the same bridge height")

	var alias := _cache_geometry()
	infra.configure(renderer, alias, [])
	var misses_now: int = infra.configure_cache_misses
	var road_points: PackedVector2Array = alias.roads[0]
	road_points[0] = Vector2(-50, 260)
	alias.roads[0] = road_points
	infra.configure(renderer, alias, [])
	_check(infra.configure_cache_misses == misses_now + 1, "Mutating a road path after configure() cannot fake a cache hit")

	var lake_alias := _cache_geometry()
	lake_alias.lakes = [PackedVector2Array([Vector2(300, 230), Vector2(410, 230), Vector2(410, 290), Vector2(300, 290)])]
	infra.configure(renderer, lake_alias, [])
	misses_now = infra.configure_cache_misses
	var lake_points: PackedVector2Array = lake_alias.lakes[0]
	lake_points[1] = lake_points[1] + Vector2(20, 0)
	lake_alias.lakes[0] = lake_points
	infra.configure(renderer, lake_alias, [])
	_check(infra.configure_cache_misses == misses_now + 1, "Mutating a lake path after configure() cannot fake a cache hit")

	var track_alias := _cache_geometry()
	infra.configure(renderer, track_alias, [])
	misses_now = infra.configure_cache_misses
	track_alias.tracks[0].curve.set_point_position(1, Vector2(400, 40))
	infra.configure(renderer, track_alias, [])
	_check(infra.configure_cache_misses == misses_now + 1, "Mutating a track curve after configure() cannot fake a cache hit")


## A one-cell landscape edit through WorldView must reuse a real bridge deck.

func _landscape_bridge_cache_checks(view) -> void:
	var state = _world.world_state
	var original_bridges: Array = state.road_bridges.duplicate(true)
	var cells: Dictionary = state.landscape_cells
	var cell := Vector2i(14, 11)
	var had_cell: bool = cells.has(cell)
	var original_kind: String = cells.get(cell, "")
	state.road_bridges.append({"road": 0, "interval": Vector2(640, 760)})
	state.notify_edited()
	await view.ensure_built(state, true)
	var infra = view.infrastructure
	var deck: float = infra.road_height(0, 700.0)
	_check(is_equal_approx(deck, Infrastructure.ROAD_HEIGHT), "The landscape fixture builds a road bridge deck")
	var hits: int = infra.configure_cache_hits
	var misses: int = infra.configure_cache_misses
	cells[cell] = "field" if original_kind == "forest" else "forest"
	state.notify_edited()
	await view.ensure_built(state, true)
	_check(infra.configure_cache_hits > hits and infra.configure_cache_misses == misses, "A one-cell landscape edit reuses the infrastructure")
	_check(is_equal_approx(infra.road_height(0, 700.0), deck), "A one-cell landscape edit keeps the bridge deck height")
	state.road_bridges.clear()
	for bridge in original_bridges: state.road_bridges.append(bridge)
	if had_cell: cells[cell] = original_kind
	else: cells.erase(cell)
	state.notify_edited()
	await view.ensure_built(state, true)


## A world with no cached scenery regions (no landscape cells, no meadow) stays
## warm: only an explicit cold rebuild may clear the infrastructure cache.

func _cold_rebuild_cache_checks(view) -> void:
	var infra = view.infrastructure
	var original_meadow: bool = view.meadow_enabled
	var original_cells: Dictionary = _world.world_state.landscape_cells.duplicate()
	var original_season: String = _world.world_state.season
	# The benchmark's cold signal: an externally cleared region cache.
	_check(not view.scenery._chunk_cache.is_empty(), "The warm world has cached scenery regions")
	var external_misses: int = infra.configure_cache_misses
	view.scenery._chunk_cache.clear()
	await view.rebuild(_world.world_state)
	_check(infra.configure_cache_misses == external_misses + 1, "An external region clear recomputes the infrastructure once")
	var warm_hits: int = infra.configure_cache_hits
	await view.rebuild(_world.world_state)
	_check(infra.configure_cache_hits == warm_hits + 1 and infra.configure_cache_misses == external_misses + 1, "A normal rebuild after an external cold start reuses the infrastructure")
	view.meadow_enabled = false
	_world.world_state.landscape_cells.clear()
	_world.world_state.notify_edited()
	var cold_misses: int = infra.configure_cache_misses
	await view.rebuild(_world.world_state, true)
	_check(infra.configure_cache_misses == cold_misses + 1, "An explicit cold rebuild recomputes the infrastructure once")
	_check(view.scenery._chunk_cache.is_empty(), "A world without landscape regions leaves the scenery cache empty")
	warm_hits = infra.configure_cache_hits
	await view.rebuild(_world.world_state)
	_check(infra.configure_cache_hits == warm_hits + 1 and infra.configure_cache_misses == cold_misses + 1, "A normal rebuild after an explicit cold start reuses the infrastructure")
	var cache_hits: int = infra.configure_cache_hits
	var cache_misses: int = infra.configure_cache_misses
	var track = infra.geometry.tracks[0]
	var rail_height: float = infra.rail_height(track.id, track.length() * 0.5)
	_world.world_state.season = "winter" if original_season != "winter" else "summer"
	_world.world_state.notify_edited()
	await view.ensure_built(_world.world_state, true)
	_check(infra.configure_cache_hits > cache_hits and infra.configure_cache_misses == cache_misses, "A season-only rebuild without landscape regions reuses the infrastructure")
	_check(is_equal_approx(infra.rail_height(track.id, track.length() * 0.5), rail_height), "A season-only rebuild keeps the same heights")
	view.meadow_enabled = original_meadow
	_world.world_state.landscape_cells.clear()
	for cell in original_cells: _world.world_state.landscape_cells[cell] = original_cells[cell]
	_world.world_state.season = original_season
	_world.world_state.notify_edited()
	await view.ensure_built(_world.world_state, true)


## The unmerged gravel bed of the built world, or null.

func _run_guard(guard, frame_ms: float, seconds: float, start_msec: int) -> int:
	var now := start_msec
	var end := start_msec + int(seconds * 1000.0)
	while now < end:
		guard.feed(frame_ms, now)
		now += maxi(1, roundi(frame_ms))
	return now

func _guard_checks(view: ViewMode) -> void:
	var Guard = view.FrameGuard
	var guard = Guard.new()
	guard.restart(0)
	var now := _run_guard(guard, 16.0, 20.0, 0)
	_check(guard.level == 0 and guard.changes == 0, "Calm frame times leave the 3D resolution alone")
	var steady = Guard.new()
	steady.restart(0)
	var hitches := 0
	var t := 4000
	for i in 600:
		steady.feed(220.0 if i % 40 == 0 else 16.0, t)
		t += 16
		hitches += 1
	_check(steady.level == 0, "A few hitches never lower the 3D resolution")
	var borderline = Guard.new()
	borderline.restart(0)
	for i in Guard.WINDOW:
		borderline.feed(40.0 if i < 5 else 20.0, 4000 + i * 20)
	_check(borderline.level == 1, "Five over-budget frames out of ninety violate P95 and lower resolution")
	var almost_calm = Guard.new()
	almost_calm.level = 1
	almost_calm.restart(0)
	now = _run_guard(almost_calm, 26.0, 25.0, 0)
	_check(almost_calm.level == 1, "Calm low-resolution frames do not trigger a raise whose projected pixel cost exceeds budget")
	now = _run_guard(almost_calm, 20.0, 25.0, now)
	_check(almost_calm.level == 0, "Enough headroom for the next pixel count restores full resolution")
	var probe = Guard.new()
	probe.level = 1
	probe.restart(0)
	now = _run_guard(probe, 26.0, 40.0, 0)
	_check(probe.level == 0, "Long calm permits a delayed real-cost trial when fixed CPU work makes the pixel estimate too conservative")
	now = _run_guard(probe, 40.0, 8.0, now)
	_check(probe.level >= 1 and probe._wait_msec > Guard.CALM_MSEC, "A failed real-cost trial rolls back and waits longer before retrying")
	var capped = Guard.new()
	capped.level = 2
	capped.budget_ms = 1000.0 / 30 * 1.3
	capped.frame_floor_ms = 1000.0 / 30
	capped.restart(0)
	_run_guard(capped, 1000.0 / 30, 60.0, 0)
	_check(capped.level == 0, "FPS pacing alone does not prevent recovering from both reduced-resolution levels")
	var slow = Guard.new()
	slow.restart(0)
	now = _run_guard(slow, 45.0, 8.0, 0)
	_check(slow.level >= 1 and is_equal_approx(slow.scale(), Guard.SCALES[slow.level]), "Frame times over budget lower the 3D resolution")
	now = _run_guard(slow, 45.0, 30.0, now)
	_check(slow.level == Guard.SCALES.size() - 1 and slow.changes == slow.level, "The guard stops at the lowest step")
	var before: int = slow.changes
	now = _run_guard(slow, 14.0, 70.0, now)
	_check(slow.level == 0 and slow.changes > before, "A long calm stretch gives the resolution back step by step")
	var flapping = Guard.new()
	flapping.restart(0)
	now = _run_guard(flapping, 45.0, 10.0, 0)
	flapping.defer(now)
	now = _run_guard(flapping, 14.0, 24.0, now)
	var raised: int = flapping.level
	flapping.defer(now)
	now = _run_guard(flapping, 45.0, 12.0, now)
	_check(raised == 0 and flapping.level >= 1 and flapping._wait_msec > Guard.CALM_MSEC, "Dropping again soon after a raise makes the next raise wait longer")
	var frame_cap: int = Engine.max_fps
	Engine.max_fps = 30
	var capped_budget: float = view.guard_budget()
	_check(capped_budget > 40.0 and capped_budget < 42.0, "The battery saver's 30 FPS cap is not mistaken for overload and still leaves only a small margin")
	Engine.max_fps = frame_cap
	view.guard_budget_override = 21.0
	_check(is_equal_approx(view.guard_budget(), 21.0), "A diagnostic budget replaces the device budget")
	view.guard_budget_override = 0.0
	var base: float = view._automatic_factor()
	view.frame_guard.level = 1
	_check(is_equal_approx(view.current_render_factor(), maxf(0.5, base * Guard.SCALES[1])), "The guard's step scales the automatic render factor")
	view.frame_guard.level = 0
	view.frame_guard_enabled = false
	view.frame_guard.level = 2
	_check(is_equal_approx(view.current_render_factor(), maxf(0.5, base)), "A disabled guard leaves the render factor alone")
	view.frame_guard.level = 0
	view.frame_guard_enabled = true
	_overview_share_checks(view, Guard)


## Galaxy Tab A7 draws the landscape overview at 80 % and the cabs at 100 %; the
## guard stops at 70 % of the original resolution instead of multiplying both.

func _overview_share_checks(view, guard: GDScript) -> void:
	var Profile := preload("res://scripts/device_profile.gd")
	_check(is_equal_approx(Profile.overview_share("Android", "Adreno (TM) 610"), 0.8) and
		is_equal_approx(Profile.overview_share("Android", "Adreno 610"), 0.8),
		"Galaxy Tab A7 draws the landscape overview at 80 %")
	_check(Profile.overview_share("Android", "PowerVR B-Series BXM-8-256") == 1.0 and
		Profile.overview_share("Android", "Adreno (TM) 619") == 1.0 and
		Profile.overview_share("Windows", "Adreno (TM) 610") == 1.0,
		"Other devices keep the whole overview resolution")
	var mode_before: int = view.mode
	var level_before: int = view.frame_guard.level
	view.overview_share_override = 0.8
	var base: float = view._automatic_factor()
	for case in [[view.LANDSCAPE, [0.8, 0.7, 0.7]], [view.CAB, guard.SCALES]]:
		view.mode = case[0]
		for level in 3:
			view.frame_guard.level = level
			var wanted: float = base * case[1][level]
			_check(is_equal_approx(view.current_render_factor(), maxf(0.5, wanted)),
				"View %d at guard step %d draws %.2f of the original" % [case[0], level, case[1][level]])
			_check(is_equal_approx(view.original_render_factor(), maxf(0.5, base * guard.SCALES[level])),
				"The original resolution ignores the overview share")
	view.overview_share_override = 0.0
	view.mode = mode_before
	view.frame_guard.level = level_before

func _grove_cache_checks() -> void:
	var scenery = load("res://scripts/view3d/scenery.gd").new()
	scenery.geometry = {"landscape": {}, "lakes": []}
	var initial: Array = scenery._cell_signature(Vector2i.ZERO)
	scenery.geometry.landscape[Vector2i(18, 8)] = "forest"
	var neighbour: Array = scenery._cell_signature(Vector2i.ZERO)
	_check(initial != neighbour, "Painting a nearby grove anchor invalidates the neighbouring terrain chunk")
	scenery.geometry.landscape[Vector2i(30, 8)] = "forest"
	_check(neighbour == scenery._cell_signature(Vector2i.ZERO), "A distant forest edit leaves the terrain chunk cached")
	for y in range(-4, 8):
		for x in range(-4, 8): scenery.geometry.landscape[Vector2i(x, y)] = "forest"
	var layout := TreeLayout.new()
	layout.begin(scenery.geometry)
	var at := Vector2(60, 60)
	var candidate: Vector2 = layout.grove_position(at)
	_check(candidate != at and candidate == layout.grove_position(at), "Grove placement is deterministic for an unchanged forest")
	layout._areas.append({"transform": Transform2D.IDENTITY, "rect": Rect2(candidate - Vector2.ONE, Vector2.ONE * 2)})
	_check(layout.grove_position(at) == at, "A blocked grove target preserves the original clear tree position")

func _crowding_parity_checks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261212
	var added: Array = []
	var base := Vector2(1500, 1500)
	var wishes := ["playground", "garden", "house", "trip", "bus1", "boat2", "playground", "garden", "house", "trip", "bus1", "garden"]
	for i in 12:
		var fig := Main.Cargo.new()
		fig.character_kind = "person"
		_world._cargo_layer.add_child(fig)
		_world._cargo.append(fig)
		var pos := base + Vector2(rng.randf_range(-260.0, 260.0), rng.randf_range(-260.0, 260.0))
		fig.place(_world._cargo_layer, _world._cargo_layer.to_local(pos), false)
		fig.set_wish(wishes[i])
		if fig.wish == "bus1": fig.journey_wish = "garden"
		if fig.wish == "boat2": fig.journey_wish = "house"
		added.append(fig)
	# Exact hysteresis boundaries: 86 enters only from above, 108 always exits.
	var spot := base + Vector2(1000, 0)
	added[0].place(_world._cargo_layer, _world._cargo_layer.to_local(spot), false)
	added[1].place(_world._cargo_layer, _world._cargo_layer.to_local(spot + Vector2(86, 0)), false)
	added[2].place(_world._cargo_layer, _world._cargo_layer.to_local(spot + Vector2(186, 0)), false)
	added[3].place(_world._cargo_layer, _world._cargo_layer.to_local(spot + Vector2(294, 0)), false)
	# Equidistant neighbors for the first-nearest tie-break, different wishes
	# so neither is hidden; prior compact/side state feeds the hysteresis.
	var center := base + Vector2(1000, 500)
	added[4].place(_world._cargo_layer, _world._cargo_layer.to_local(center), false)
	added[5].place(_world._cargo_layer, _world._cargo_layer.to_local(center + Vector2(40, 0)), false)
	added[6].place(_world._cargo_layer, _world._cargo_layer.to_local(center + Vector2(-40, 0)), false)
	added[4].set_wish("house")
	added[5].set_wish("garden")
	added[6].set_wish("playground")
	added[5].wish_compact = true
	added[5].wish_neighbor_id = added[4].get_instance_id()
	added[6].wish_side = "r"
	added[6].wish_neighbor_id = added[4].get_instance_id()
	# Inactive figures must reset: no wish, invisible, and indoors.
	added[7].set_wish("")
	added[7].wish_compact = true
	added[7].wish_side = "l"
	added[7].wish_hidden = true
	added[7].wish_neighbor_id = 12345
	added[8].visible = false
	added[8].wish_compact = true
	added[9].play_slot = "home"
	added[9].wish_hidden = true
	# A non-finite position never pairs, exactly as with distance < limit.
	added[10].position = Vector2(NAN, 0)
	# Preseed the retained band pair (100 px) and the exited pair (108 px).
	for pair in [[1, 2], [2, 3]]:
		var ids := [added[pair[0]].get_instance_id(), added[pair[1]].get_instance_id()]
		ids.sort()
		_world._wish_near_pairs["%s:%s" % ids] = true
	# A chain of three with one wish: the middle links the ends (100 px apart,
	# never paired directly), so both ends but the first are hidden together.
	var chain_base := base + Vector2(-1000, 800)
	var chain: Array = []
	for i in 3:
		var link := Main.Cargo.new()
		link.character_kind = "person"
		_world._cargo_layer.add_child(link)
		_world._cargo.append(link)
		link.place(_world._cargo_layer, _world._cargo_layer.to_local(chain_base + Vector2(i * 50, 0)), false)
		link.set_wish("garden")
		chain.append(link)
		added.append(link)
	# Close bus1 figures: different journey badges never hide each other;
	# the third repeats the first badge and is hidden by it.
	var badge_base := base + Vector2(-1000, 1000)
	var badge_journeys := ["garden", "house", "garden"]
	var badge_figs: Array = []
	for i in 3:
		var rider := Main.Cargo.new()
		rider.character_kind = "person"
		_world._cargo_layer.add_child(rider)
		_world._cargo.append(rider)
		rider.place(_world._cargo_layer, _world._cargo_layer.to_local(badge_base + Vector2(i * 40, 0)), false)
		rider.set_wish("bus1")
		rider.journey_wish = badge_journeys[i]
		badge_figs.append(rider)
		added.append(rider)
	# A vertical pair with different wishes: representatives lean sideways.
	var vert_base := base + Vector2(-1000, 1200)
	var vert: Array = []
	for i in 2:
		var stander := Main.Cargo.new()
		stander.character_kind = "person"
		_world._cargo_layer.add_child(stander)
		_world._cargo.append(stander)
		stander.place(_world._cargo_layer, _world._cargo_layer.to_local(vert_base + Vector2(0, i * 40)), false)
		stander.set_wish("house" if i == 0 else "garden")
		vert.append(stander)
		added.append(stander)
	for round_no in 2:
		var items: Array = _world._cargo.duplicate()
		var snap_pos: Array = []
		var snap_wish: Array = []
		var snap_badge: Array = []
		var snap_active: Array = []
		var snap_before: Array = []
		var snap_ids: Array = []
		for it in items:
			var valid := is_instance_valid(it)
			snap_ids.append(it.get_instance_id() if valid else 0)
			snap_pos.append(it.global_position if valid else Vector2.ZERO)
			snap_wish.append(String(it.wish) if valid else "")
			snap_badge.append(it.wish_badge() if valid else "")
			snap_active.append(valid and not it.wish.is_empty() and it.visible and not it.inside())
			snap_before.append([it.wish_compact, it.wish_side, it.wish_neighbor_id] if valid else [false, "", 0])
		var before_pairs: Dictionary = _world._wish_near_pairs.duplicate()
		var exp_hidden: Array = []
		var exp_compact: Array = []
		var exp_side: Array = []
		var exp_neighbor: Array = []
		for k in items.size():
			exp_hidden.append(false)
			exp_compact.append(false)
			exp_side.append("")
			exp_neighbor.append(0)
		var neighbors := {}
		var active_idx: Array = []
		for k in items.size():
			if snap_active[k]:
				active_idx.append(k)
				neighbors[k] = []
		var exp_pairs := {}
		for ii in active_idx.size():
			for jj in range(ii + 1, active_idx.size()):
				var a_idx: int = active_idx[ii]
				var b_idx: int = active_idx[jj]
				var pair_ids := [snap_ids[a_idx], snap_ids[b_idx]]
				pair_ids.sort()
				var key := "%s:%s" % pair_ids
				var limit := 108.0 if before_pairs.has(key) else 86.0
				if snap_pos[a_idx].distance_squared_to(snap_pos[b_idx]) < limit * limit:
					exp_pairs[key] = true
					neighbors[a_idx].append(b_idx)
					neighbors[b_idx].append(a_idx)
		var visited := {}
		for root in active_idx:
			if visited.has(root): continue
			var pending := [root]
			visited[root] = true
			while not pending.is_empty():
				var current: int = pending.pop_back()
				for other in neighbors[current]:
					if visited.has(other) or snap_wish[other] != snap_wish[root] or snap_badge[other] != snap_badge[root]: continue
					visited[other] = true
					exp_hidden[other] = true
					pending.append(other)
		for root in active_idx:
			if exp_hidden[root]: continue
			var nearest := -1
			var nearest_sq := INF
			for other in neighbors[root]:
				if exp_hidden[other]: continue
				var distance: float = snap_pos[root].distance_squared_to(snap_pos[other])
				if distance < nearest_sq:
					nearest = other
					nearest_sq = distance
			if nearest < 0: continue
			var delta: Vector2 = snap_pos[nearest] - snap_pos[root]
			var before: Array = snap_before[root]
			var same_neighbor: bool = int(before[2]) == int(snap_ids[nearest])
			var horizontal := absf(delta.x) >= absf(delta.y)
			if same_neighbor and bool(before[0]):
				horizontal = absf(delta.y) <= 1.3 * absf(delta.x)
			elif same_neighbor and not String(before[1]).is_empty():
				horizontal = absf(delta.x) > 1.3 * absf(delta.y)
			if horizontal:
				exp_side[root] = ""
				exp_compact[root] = true
			else:
				exp_side[root] = String(before[1]) if same_neighbor and not String(before[1]).is_empty() else ("l" if delta.y > 0 else "r")
				exp_compact[root] = false
			exp_neighbor[root] = int(snap_ids[nearest])
		_world._refresh_wish_crowding()
		var fields_ok := _world._wish_near_pairs == exp_pairs
		var mismatch := ""
		for k in items.size():
			var it = items[k]
			if not is_instance_valid(it): continue
			if it.wish_hidden != exp_hidden[k] or it.wish_compact != exp_compact[k] or it.wish_side != exp_side[k] or it.wish_neighbor_id != exp_neighbor[k]:
				fields_ok = false
				mismatch = " item %d id=%s got hidden=%s compact=%s side=%s neighbor=%s want hidden=%s compact=%s side=%s neighbor=%s" % [k, snap_ids[k], it.wish_hidden, it.wish_compact, it.wish_side, it.wish_neighbor_id, exp_hidden[k], exp_compact[k], exp_side[k], exp_neighbor[k]]
				break
		_check(fields_ok, "Crowding matches the reference oracle in pass %d%s" % [round_no + 1, mismatch])
		if round_no == 0:
			# Real moves between passes: 86 entry (1 joins 0), beyond-108 exit
			# (2 leaves 1's band), and a horizontal-to-vertical swing past the
			# 1.3 directional hysteresis (6 under 4). Pass 2 snapshots all of it.
			added[1].place(_world._cargo_layer, _world._cargo_layer.to_local(spot + Vector2(50, 0)), false)
			added[2].place(_world._cargo_layer, _world._cargo_layer.to_local(spot + Vector2(170, 0)), false)
			added[6].place(_world._cargo_layer, _world._cargo_layer.to_local(center + Vector2(0, 40)), false)
	_check(not chain[0].wish_hidden and chain[1].wish_hidden and chain[2].wish_hidden, "A three-chain hides both followers behind the first figure")
	_check(not badge_figs[0].wish_hidden and not badge_figs[1].wish_hidden and badge_figs[2].wish_hidden, "Close bus1 figures hide only behind an equal journey badge")
	_check(vert[0].wish_side == "l" and vert[1].wish_side == "r" and not vert[0].wish_compact and not vert[1].wish_compact, "A vertical pair leans sideways in opposite directions")
	for fig in added:
		_world._cargo.erase(fig)
		fig.queue_free()
	_world._refresh_wish_crowding()


## Stage C, zero-cost side: a world without traffic lights builds no signal
## batches and sync() never touches a rig; live aspects stay out of the
## rebuild signature of an isolated view. The mutated state is restored.
func _traffic_light_cache_checks() -> void:
	var state = _world.world_state
	_check(state.traffic_light_marks.is_empty(), "The cache fixture world has no traffic lights")
	var view := WorldView.new()
	view.model_lod_enabled = true
	_world.add_child(view)
	await view.rebuild(state)
	view.sync()
	var tagged := 0
	for instance in view.static_root.find_children("*", "MultiMeshInstance3D", true, false):
		if instance.has_meta("traffic_lights_lod") or instance.has_meta("traffic_lights_lens"): tagged += 1
	var builds_before: int = view.geometry_builds
	view.sync()
	_check(tagged == 0 and view._traffic_light_rig.is_empty() and view._synced_traffic_light_revision == -1 and view.geometry_builds == builds_before,
		"Without traffic lights the build adds no signal batches and sync leaves the rig untouched")
	var saved_aspects: Dictionary = state.traffic_light_aspects.duplicate(true)
	var saved_revision: int = state.traffic_light_revision
	var signature_before: Array = WorldView.signature(state.read_geometry(), state.read_crossings(), view.options)
	state.traffic_light_aspects[424242] = {"state": 0, "phase": 0, "aspects": PackedInt32Array([0, 1, 2, 3]), "ped_green": {}}
	state.traffic_light_revision += 1
	_check(WorldView.signature(state.read_geometry(), state.read_crossings(), view.options) == signature_before and not view.needs_build(state),
		"Live aspects and their revision stay out of the 3D rebuild signature")
	state.traffic_light_aspects = saved_aspects
	state.traffic_light_revision = saved_revision
	view.queue_free()
	await process_frame


## Regression checks for Track 1 (A2): lean scenery meshes, 2x2 super-chunk merging,
## and prewarming live bus open-door templates during rebuild.
func _a2_smoothness_checks() -> void:
	var tri_count := func(mesh: Mesh) -> int:
		var total := 0
		for si in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(si)
			total += (arrays[Mesh.ARRAY_INDEX].size() if arrays[Mesh.ARRAY_INDEX] != null else arrays[Mesh.ARRAY_VERTEX].size()) / 3
		return total
	var outward := func(mesh: ArrayMesh) -> bool:
		var arrays := mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for t in range(0, idx.size(), 3):
			var a := verts[idx[t]]
			if (verts[idx[t + 1]] - a).cross(verts[idx[t + 2]] - a).dot(norms[idx[t]]) >= 0.0:
				return false
		return true
	var Scenery := preload("res://scripts/view3d/scenery.gd")
	var view := WorldView.new()
	view.model_lod_enabled = true
	_world.add_child(view)
	await view.rebuild(_world.world_state)
	var blade: ArrayMesh = view.scenery._mesh("blade")
	var pebble: ArrayMesh = view.scenery._mesh("pebble")
	var cone: ArrayMesh = view.scenery._mesh("cone")
	var bloom: Mesh = view.scenery._mesh("bloom")
	var trunk: ArrayMesh = Scenery._trunk_mesh(true)
	var fieldtile: ArrayMesh = Scenery._field_tile_mesh()
	var shrub_lod2: Mesh = view.scenery._bush_meshes()[2]
	_check(tri_count.call(blade) == 4 and outward.call(blade), "Grass blade mesh uses 4 outward triangles")
	_check(tri_count.call(pebble) == 15 and outward.call(pebble), "Pebble mesh uses 15 outward triangles")
	_check(tri_count.call(cone) == 16 and outward.call(cone), "Conifer cone mesh uses 16 outward triangles")
	_check(tri_count.call(bloom) == 24 and tri_count.call(shrub_lod2) == 24, "Bloom and far shrub LOD2 use 24 triangles")
	_check(tri_count.call(trunk) == 24 and tri_count.call(fieldtile) == 26, "Trunk omits hidden top cap and fieldtile omits hidden sides")
	var raw_chunks := {
		Vector2i(0, 0): {"poses": [Transform3D(Basis.IDENTITY, Vector3(1, 0, 1))], "colors": PackedColorArray([Color.RED]), "thin": PackedByteArray([0])},
		Vector2i(1, 1): {"poses": [Transform3D(Basis.IDENTITY, Vector3(3, 0, 5))], "colors": PackedColorArray([Color.BLUE]), "thin": PackedByteArray([1])},
	}
	var merged: Dictionary = Scenery._super_chunks(raw_chunks)
	_check(raw_chunks.size() == 2 and merged.size() == 1 and merged[Vector2i(0, 0)].poses.size() == 2 and merged[Vector2i(0, 0)].thin.size() == 2 and merged[Vector2i(0, 0)].center.is_equal_approx(Vector2(2, 3)),
		"Super-chunking merges 2x2 batches without mutating source chunks")
	# Live bus prewarming during rebuild (without altering lazy vehicle() behavior).
	var bus_color := Color("d89b55")
	if not _world._cars.is_empty():
		var vehicle = _world._cars[0]
		var prev_kind: String = vehicle.kind
		var prev_color: Color = vehicle.color
		vehicle.kind = "bus"
		vehicle.color = bus_color
		view.model_lod.templates.clear()
		await view.rebuild(_world.world_state)
		var has_open: bool = view.model_lod.templates.keys().any(func(k): return k is Array and k.size() >= 3 and k[0] == "bus_open" and k[1] == bus_color and k[2] == 0)
		var has_leaf: bool = view.model_lod.templates.keys().any(func(k): return k is Array and k.size() >= 4 and k[0] == "bus_door" and k[2] == bus_color and k[3] == 0)
		_check(has_open and has_leaf, "WorldView rebuild prewarms open-door templates for live buses")
		vehicle.kind = prev_kind
		vehicle.color = prev_color
	else:
		_check(false, "Could not locate vehicle fixture for rebuild prewarm check")
	view.queue_free()
	await process_frame


## The static world of a view as plain values: every node with its place, mesh arrays,
## instance counts and shadows, and every batch with its poses and colours. Batches whose
## instances the LOD chooses later are covered by their grove entries.
func _static_digest(view: WorldView) -> Array:
	var out: Array = [view.bounds, view.scenery.house_count, view.scenery.railside_count, view.scenery.chunk_count]
	for counter in view.scenery.COUNTERS: out.append(view.scenery.get(counter))
	var kinds: Array = view.scenery._batches.keys()
	for kind in kinds:
		for chunk in view.scenery._batches[kind]:
			var batch: Dictionary = view.scenery._batches[kind][chunk]
			out.append([kind, chunk, hash(batch.poses), hash(batch.colors), hash(batch.thin)])
	for block in view.scenery._crop_blocks: out.append([hash(block.buffer), block.tiers, block.area])
	for grove in view.model_lod.groves: out.append([grove.chunk, grove.bounds, hash(grove.entries)])
	var stack: Array = [view.static_root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		var entry: Array = [node.get_class()]
		if node is Node3D: entry.append(node.transform)
		if node is GeometryInstance3D: entry.append([node.cast_shadow, node.layers, node.visibility_range_end])
		if node is MultiMeshInstance3D: entry.append([node.multimesh.instance_count, node.multimesh.custom_aabb])
		elif node is MeshInstance3D and node.mesh != null:
			for i in node.mesh.get_surface_count(): entry.append(hash(node.mesh.surface_get_arrays(i)))
		# Emptied parents wait for their deletion only within one frame.
		if entry.size() > 2 or node.get_child_count() > 0: out.append(entry)
		stack.append_array(node.get_children())
	return out


## A view that counts where its build could hand the thread back, by the phase it was in.
class CountingView extends WorldView:
	var stops: Dictionary = {}
	func yield_if_due(spent := slice_usec) -> void:
		var phase: String = str(build_phases.keys().back()) if not build_phases.is_empty() else ""
		stops[phase] = int(stops.get(phase, 0)) + 1
		await super.yield_if_due(spent)


## A view in which something happens at a chosen stop of its build, and which notes every
## stop where the build no longer held its guard or a second one had begun.
class InterruptedView extends WorldView:
	var after := ""
	var action := Callable()
	var stops := 0
	var unguarded := 0
	func yield_if_due(spent := slice_usec) -> void:
		stops += 1
		if action.is_valid() and (after.is_empty() or build_phases.has(after)):
			var run := action
			action = Callable()
			run.call()
		unguarded += int(not build_running)
		await super.yield_if_due(spent)


## The build in slices: every long phase can be interrupted, the result is the one of a
## build in one go, and a world replaced or left meanwhile ends in a whole 3D view.
func _sliced_build_checks() -> void:
	_world = await TestSupport.fresh_world(self, _world)
	var empty: Dictionary = _world._capture_history_state()
	preload("res://scripts/world_presets/world_presets.gd").build(_world, "village", 1, empty)
	_world.process_mode = Node.PROCESS_MODE_DISABLED
	var state: State = _world.world_state
	# Hundreds of short waits need not follow the refresh of the screen.
	var vsync := DisplayServer.window_get_vsync_mode()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var whole := WorldView.new()
	whole.model_lod_enabled = true
	root.add_child(whole)
	whole.rebuild(state)
	_check(not whole.build_running and whole.last_build_ms > 0.0, "A build that nobody awaits is complete at once")
	await process_frame
	var expected := _static_digest(whole)

	# A budget of nothing stops at every possible place, whatever the speed of the computer.
	var sliced := CountingView.new()
	sliced.model_lod_enabled = true
	root.add_child(sliced)
	sliced.slice_usec = 0
	sliced.incremental_build = true
	var frames := Engine.get_process_frames()
	await sliced.rebuild(state)
	frames = Engine.get_process_frames() - frames
	await process_frame
	_check(not sliced.build_running and frames > 200, "A build in slices spreads over many frames (%d)" % frames)
	# The key is the phase that ended last, so the stops belong to the one after it.
	var short_of: Array = []
	for step in [["read", 5, "configure"], ["rails", 20, "roads"], ["roads", 10, "walkways"], ["scenery_water", 40, "terrain"],
			["scenery_terrain", 40, "meadow"], ["scenery_meadow", 10, "railside and houses"], ["merge", 20, "lamps"], ["character_templates", 3, "last sync"]]:
		if int(sliced.stops.get(step[0], 0)) < step[1]: short_of.append([step[2], sliced.stops.get(step[0], 0)])
	_check(short_of.is_empty(), "Every long phase of the build can hand the thread back (%s)" % str(short_of))
	_check(_static_digest(sliced) == expected, "A build in slices gives the same static world as one in one go")

	# Enough stops were counted; the next builds only need a few of them.
	sliced.slice_usec = 4000

	# One changed cell: the kept regions and the new ones match a view that never had a cache.
	var cells: Dictionary = state.landscape_cells
	var cell: Vector2i = cells.keys()[cells.size() / 2]
	var kind: String = cells[cell]
	cells[cell] = "field" if kind == "forest" else "forest"
	state.notify_edited()
	await sliced.rebuild(state)
	_check(sliced.scenery.cache_hits > 0 and sliced.scenery.cache_misses > 0, "An edit rebuilds only the regions around it (%d kept, %d new)" % [sliced.scenery.cache_hits, sliced.scenery.cache_misses])
	whole.rebuild(state, true)
	await process_frame
	var edited := _static_digest(whole)
	_check(edited != expected and _static_digest(sliced) == edited, "After an edit the kept regions match a cold build")
	cells[cell] = kind
	state.notify_edited()
	whole.rebuild(state)
	await process_frame
	_check(_static_digest(whole) == expected, "Taking the edit back gives the first world again")

	# The world is replaced in the middle of a slice; a second request must not restart it.
	# Neither rebuild is awaited: the checks act while the first one runs.
	sliced.rebuild(state)
	for i in 5: await process_frame
	var running: bool = sliced.build_running
	state.generation += 1
	var builds: int = sliced.geometry_builds
	sliced.rebuild(state)
	_check(running and sliced.geometry_builds == builds, "A build in slices is not started twice")
	for i in 20000:
		if not sliced.build_running: break
		await process_frame
	_check(sliced.needs_build(state), "A world replaced during the build asks for a new one")
	await sliced.ensure_built(state, true)
	await process_frame
	_check(not sliced.needs_build(state) and _static_digest(sliced) == expected, "The next build after a replaced world is whole")
	sliced.queue_free()
	await _edit_during_build_checks(state, whole, expected)
	whole.queue_free()
	await _freed_node_checks()
	_clearance_parity_checks(state.read_geometry())
	_world.process_mode = Node.PROCESS_MODE_INHERIT

	DisplayServer.window_set_vsync_mode(vsync)

	# Back to the map in the middle of the preparation.
	_world._toolbar.activate(Main.Toolbar.Action.VIEW_3D)
	var controller = _world.view_mode
	controller.view.slice_usec = 4000
	for i in 10: await process_frame
	var midway: bool = controller.preparing and controller.view.build_running
	_world._toolbar.activate(Main.Toolbar.Action.VIEW_MAP)
	for i in 20000:
		if not controller.preparing and not controller._notice.visible: break
		await process_frame
	_check(midway and not _world.in_3d() and not controller.preparing and not controller.view.build_running and not controller.view.incremental_build,
		"Leaving for the map during the build ends on the map with nothing left running")

	# A new season in the middle of the preparation: 3D opens once, with that season.
	var opened: Array = []
	var note := func(mode: int, _subject: int) -> void:
		if mode != ViewMode.MAP: opened.append([controller.view.build_running, controller.view.needs_build(_world.world_state), controller.view.season])
	controller.changed.connect(note)
	_world._set_season("autumn")
	var earlier: int = controller.view.geometry_builds
	_world._toolbar.activate(Main.Toolbar.Action.VIEW_3D)
	for i in 10: await process_frame
	midway = controller.preparing and controller.view.build_running
	_world._set_season("winter")
	for i in 20000:
		if not controller.preparing and not controller._notice.visible: break
		await process_frame
	controller.changed.disconnect(note)
	_check(midway and _world.in_3d() and controller.view.geometry_builds == earlier + 2 and opened == [[false, false, "winter"]],
		"A season changed during the preparation is built before 3D is shown (%s)" % str(opened))
	_world._toolbar.activate(Main.Toolbar.Action.VIEW_MAP)
	await process_frame


## The build's clock is the test's own, so its times do not depend on the computer: 3 ms of
## work in every phase, a little at every stop inside one and a whole frame for every wait.
class ClockedView extends InterruptedView:
	var clock := 0
	var closed := 0
	func _init() -> void:
		ready.connect(func(): get_tree().process_frame.connect(func(): clock += 16000 if build_running else 0))
	func _ticks() -> int:
		return clock
	func _phase(name: String) -> void:
		clock += 3000
		await super._phase(name)
	func yield_if_due(spent := slice_usec) -> void:
		# The stop that closes a phase comes after its time was taken: no work there.
		if build_phases.size() == closed: clock += 100
		closed = build_phases.size()
		await super.yield_if_due(spent)


## A real season change or edit in the middle of a build in slices, early and right before
## its last sync: one build holds the guard to its end and is whole, the change follows.
func _edit_during_build_checks(state: State, whole: WorldView, expected: Array) -> void:
	var before: String = state.read_geometry().season
	var after := "winter" if before != "winter" else "summer"
	for moment in ["scenery_water", "character_templates"]:
		var view := ClockedView.new()
		view.model_lod_enabled = true
		view.slice_usec = 4000
		view.incremental_build = true
		root.add_child(view)
		view.after = moment
		# The world of this test stands still, so it does not announce the season itself.
		view.action = func() -> void:
			_world._set_season(after)
			state.notify_edited()
		await view.rebuild(state)
		var told: bool = view._geometry_dirty
		var single: bool = view.geometry_builds == 1 and view.unguarded == 0 and not view.build_running
		await process_frame
		_check(told and single and view.needs_build(state) and _static_digest(view) == expected,
			"A season change after %s leaves the running build alone and whole" % moment)
		await view.ensure_built(state, true)
		await process_frame
		whole.rebuild(state)
		await process_frame
		_check(view.geometry_builds == 2 and view.unguarded == 0 and not view.needs_build(state) and _static_digest(view) == _static_digest(whole),
			"The season changed after %s is built next, whole" % moment)
		_check(view.last_build_ms > 0.0 and view.last_build_ms < view.last_build_wall_ms and absf(view.build_phases.values().reduce(func(sum, ms): return sum + ms, 0.0) - view.last_build_ms) < 5.0,
			"The phases of a build in slices add up to its work without the waiting (%.1f of %.1f ms)" % [view.last_build_ms, view.last_build_wall_ms])
		_world._set_season(before)
		view.queue_free()
		await process_frame


## Nodes put away while a build waits for a frame: neither the merging nor the lamp light
## touches them, and both go on with the rest. Many footpaths apart still give way.
func _freed_node_checks() -> void:
	for lamp_light in [false, true]:
		var view := InterruptedView.new()
		root.add_child(view)
		view.build_running = true
		view.slice_usec = 0
		view.incremental_build = true
		var parts: Array = []
		for i in 4:
			var part := Node3D.new()
			view.static_root.add_child(part)
			parts.append(part)
			view.box(part, Vector3.ONE, Vector3(i, 0, 0), Color.WHITE)
		# One is put away already, one while the walk holds it across a frame.
		var kept: Array = [parts[0].get_child(0), parts[3].get_child(0)]
		parts[1].queue_free()
		view.action = func() -> void:
			view.action = func() -> void: parts[2].queue_free()
		if lamp_light:
			var light = preload("res://scripts/view3d/static_lamp_light.gd").new()
			light._view = view
			await light._visit(view.static_root)
			_check(kept.all(func(node): return node.layers == light.STATIC_LAYER) and not is_instance_valid(parts[2]), "The lamp light passes over nodes freed between its slices")
			light.free()
		else:
			await view._merge_static()
			var merged: Array = view.static_root.get_children().filter(func(node): return node is MeshInstance3D)
			var corners := 0
			for node in merged: corners += node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()
			_check(corners == 48 and not is_instance_valid(parts[2]), "The merging passes over nodes freed between its slices (%d corners)" % corners)
		view.queue_free()

	var apart := InterruptedView.new()
	root.add_child(apart)
	apart.build_running = true
	var squares: Array = []
	for i in 200: squares.append(PackedVector2Array([Vector2(i * 10, 0), Vector2(i * 10 + 5, 0), Vector2(i * 10 + 5, 5), Vector2(i * 10, 5)]))
	var union: Array = await apart._union_polygons(squares)
	var reversed := squares.duplicate()
	reversed.reverse()
	_check(union == reversed and apart.stops >= 200 * 199 / 2 / WorldView.UNION_PAIRS, "Two hundred footpaths apart stay as they are and give way %d times" % apart.stops)
	apart.queue_free()
	await process_frame


## The spatial lookups give exactly the answers of a walk over everything.
func _clearance_parity_checks(geometry: State.Geometry) -> void:
	var layout := TreeLayout.new()
	layout.prepare(geometry)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261230
	var spots := PackedVector2Array()
	for area in layout._area_bounds:
		# Around every building, its edges and corners included.
		for i in 12: spots.append(area.position + area.size * Vector2(rng.randf_range(-0.2, 1.2), rng.randf_range(-0.2, 1.2)))
		spots.append(area.position)
		spots.append(area.end)
	for i in 400: spots.append(Vector2(rng.randf_range(-2000, 3000), rng.randf_range(-2000, 3000)))
	var wrong := 0
	var blocked := 0
	for p in spots:
		var free := true
		for area in layout._areas: free = free and not area.rect.has_point(area.transform * p)
		for segment in layout._segments.get(Vector2i((p / TreeLayout.BUCKET).floor()), []):
			free = free and Geometry2D.get_closest_point_to_segment(p, segment[0], segment[1]).distance_squared_to(p) >= segment[2] * segment[2]
		for i in geometry.lakes.size():
			free = free and not Geometry2D.is_point_in_polygon(p, geometry.lakes[i]) and not Geometry2D.is_point_in_polygon(p, layout.lake_profiles[i].water)
		if layout.clear_at(p) != free: wrong += 1
		if not free: blocked += 1
		var tile := Rect2((p / TreeLayout.CELL).floor() * TreeLayout.CELL, Vector2.ONE * TreeLayout.CELL)
		if layout.is_open(tile) and layout._area_bounds.any(func(box): return box.intersects(tile, true)): wrong += 1
	_check(wrong == 0 and blocked > 50 and blocked < spots.size(), "The lookup of clear ground matches a walk over every obstacle (%d wrong, %d of %d blocked)" % [wrong, blocked, spots.size()])

	var RoadLift := preload("res://scripts/road_lift.gd")
	var found := RoadLift.index(geometry.roads + [PackedVector2Array([Vector2(-900, -900), Vector2(-700, -900)]), PackedVector2Array([Vector2(-800, -899.95), Vector2(-800, -700)])])
	var contacts := RoadLift.contacts(found.segments, found.buckets)
	var scan := RoadLift.ContactScan.new(found.segments, found.buckets)
	var steps := 1
	while not scan.run(0): steps += 1
	_check(steps == found.segments.size() and scan.pairs == contacts.pairs and scan.checks == contacts.checks, "Road contacts found in slices are the ones found in one go")
	var plain := {}
	for i in found.segments.size():
		for j in range(i + 1, found.segments.size()):
			var a: Dictionary = found.segments[i]
			var b: Dictionary = found.segments[j]
			if a.road != b.road and RoadLift.ContactScan._touch(a, b) != null: plain[mini(a.road, b.road) * 100000 + maxi(a.road, b.road)] = true
	var pairs: Array = contacts.pairs.keys()
	var wanted: Array = plain.keys()
	pairs.sort()
	wanted.sort()
	_check(not wanted.is_empty() and pairs == wanted, "Road contacts match a comparison of every two pieces (%d pairs)" % wanted.size())

	# A field with obstacles is the open field without the clumps they cover.
	var Crops := preload("res://scripts/view3d/field_crops.gd")
	var free_at := func(p: Vector2) -> bool: return p.x + p.y < 60.0
	var matches := true
	for season in Crops.LOOKS:
		var open: Dictionary = Crops.layout([[Vector2i.ZERO, true], [Vector2i(1, 0), true]], season, free_at)
		var partial: Dictionary = Crops.layout([[Vector2i.ZERO, false], [Vector2i(1, 0), true]], season, free_at)
		var kept := PackedFloat32Array()
		var tiers := PackedInt32Array()
		var from := 0
		for tier in Crops.TIERS:
			for index in range(from, open.tiers[tier]):
				var clump: PackedFloat32Array = open.buffer.slice(index * Crops.STRIDE, (index + 1) * Crops.STRIDE)
				if index in open.cells[Vector2i.ZERO] and not free_at.call(Vector2(clump[3], clump[11]) / Crops.SCALE): continue
				kept.append_array(clump)
			tiers.append(kept.size() / Crops.STRIDE)
			from = open.tiers[tier]
		matches = matches and partial.buffer.size() < open.buffer.size() and partial.buffer == kept and partial.tiers == tiers
	_check(matches, "Crops beside an obstacle keep the places and tiers of an open field in all four seasons")
