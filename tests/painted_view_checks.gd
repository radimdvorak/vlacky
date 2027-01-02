extends RefCounted
## Integration checks over a separate unsaved world, not the player's save.
const Main := preload("res://scripts/main.gd")
const View := preload("res://scripts/view3d/world_view.gd")
const ModelLOD := preload("res://scripts/view3d/model_lod.gd")
const Support := preload("res://tests/test_support.gd")
const Pick := preload("res://scripts/view3d/vehicle_pick.gd")
const Railside := preload("res://scripts/railside.gd")
const RailsideBuilder := preload("res://scripts/railside_builder.gd")
const DeviceProfile := preload("res://scripts/device_profile.gd")

static func run(tree: SceneTree, original, check: Callable) -> void:
	_lake_shores(check)
	# A road shoulder of changing width must leave no wedge open on the outside of a bend: every
	# point within 0.9 of the half width around a corner, also around the seam of a closed loop,
	# lies inside some triangle of the stroke.
	var bends := {
		"right angle": [[Vector3(0, 0, 0), Vector3(10, 0, 0), Vector3(10, 0, 10)], [1.0, 1.0, 1.0]],
		"left angle": [[Vector3(0, 0, 0), Vector3(10, 0, 0), Vector3(10, 0, -10)], [1.0, 1.0, 1.0]],
		"hairpin": [[Vector3(0, 0, 0), Vector3(10, 0, 0), Vector3(10, 0, 1.5), Vector3(0, 0, 1.5)], [1.0, 1.0, 1.0, 1.0]],
		"S bend": [[Vector3(0, 0, 0), Vector3(8, 0, 0), Vector3(12, 0, 4), Vector3(16, 0, 8), Vector3(24, 0, 8)], [1.0, 0.8, 0.6, 0.8, 1.0]],
		"closed loop": [[Vector3(0, 0, 0), Vector3(10, 0, 0), Vector3(10, 0, 10), Vector3(0, 0, 10), Vector3(0, 0, 0)], [1.0, 1.0, 1.0, 1.0, 1.0]],
		"taper at a bridge": [[Vector3(0, 0, 0), Vector3(10, 0, 0), Vector3(10, 0, 10), Vector3(20, 0, 10)], [1.0, 0.6, 0.3, 0.0]]}
	for name in bends:
		var samples := PackedVector3Array(bends[name][0])
		var widths := PackedFloat32Array(bends[name][1])
		var stroke := SurfaceTool.new()
		stroke.begin(Mesh.PRIMITIVE_TRIANGLES)
		View.RoadSurface.append_tapered(stroke, samples, widths)
		var triangles: PackedVector3Array = stroke.commit_to_arrays()[Mesh.ARRAY_VERTEX]
		var gaps := 0
		var corners := range(1, samples.size() - 1)
		var closed := samples[0].is_equal_approx(samples[-1])
		if closed: corners.append(0)
		for c in corners:
			if widths[c] < 0.05: continue
			var before := samples[c] - samples[c - 1] if c > 0 else samples[c] - samples[samples.size() - 2]
			var after := samples[c + 1] - samples[c] if c < samples.size() - 1 else samples[1] - samples[0]
			var incoming := Vector2(before.x, before.z).normalized()
			var outgoing := Vector2(after.x, after.z).normalized()
			var turn := atan2(incoming.cross(outgoing), incoming.dot(outgoing))
			if absf(turn) < 0.05: continue
			# The outer wedge between the two ends: the part a round join has to fill.
			var outside := Vector2(-incoming.y, incoming.x) * -signf(turn)
			for k in range(1, 10):
				var probe := Vector2(samples[c].x, samples[c].z) + outside.rotated(turn * (k + 0.37) / 10.0) * widths[c] * 0.97
				var inside := false
				for t in range(0, triangles.size(), 3):
					if Geometry2D.point_is_inside_triangle(probe, Vector2(triangles[t].x, triangles[t].z), Vector2(triangles[t + 1].x, triangles[t + 1].z), Vector2(triangles[t + 2].x, triangles[t + 2].z)):
						inside = true
						break
				if not inside: gaps += 1
		check.call(gaps == 0, "Shoulder stroke has no open wedge around its bends: %s (%d uncovered probes)" % [name, gaps])
	check.call(View.SurfaceDetails.painted_ground("Android", "Adreno (TM) 610") and View.SurfaceDetails.painted_ground("Android", "PowerVR B-Series BXM-8-256") and not View.SurfaceDetails.painted_ground("Windows", "Adreno (TM) 610") and not View.SurfaceDetails.painted_ground("Windows", "PowerVR B-Series BXM-8-256") and not View.SurfaceDetails.painted_ground("Android", "Adreno (TM) 620") and not View.SurfaceDetails.painted_ground("Android", "Mali-G57"), "Ground-mask defaults are limited to the measured tablet and phone GPUs")
	check.call(DeviceProfile.default_walk_limit("Android", "Adreno (TM) 610") == 16 and DeviceProfile.default_walk_limit("Android", "Adreno 610") == 16 and DeviceProfile.default_walk_limit("Android", "PowerVR B-Series BXM-8-256") == 32 and DeviceProfile.default_walk_limit("Android", "Adreno (TM) 620") == 32 and DeviceProfile.default_walk_limit("Android", "Mali-G57") == 32 and DeviceProfile.default_walk_limit("Windows", "Adreno (TM) 610") == 32 and DeviceProfile.default_walk_limit("Windows", "NVIDIA GeForce RTX 4060") == 32 and DeviceProfile.default_walk_limit("Linux", "") == 32, "Default walk limit is 16 only on Galaxy Tab A7 (Adreno 610 on Android), 32 on G73, PC and every other GPU")
	var policy := View.new()
	tree.root.add_child(policy)
	policy.use_painted_shadows()
	check.call(policy.painted_shadows and not policy.shadows_in_landscape and policy.fake_shadows, "Painted ground masks replace the overview sun shadow")
	policy.queue_free()
	var ranks := PackedInt32Array([2, 0, 1, 0, 2, 1, 1, 0, 2])
	var expected_order: Array = range(ranks.size())
	expected_order.sort_custom(func(a, b): return ranks[a] < ranks[b] or (ranks[a] == ranks[b] and a < b))
	check.call(View.Scenery.rank_order(ranks) == expected_order, "Three-bucket ordering matches the stable rank sort")
	var world = await Support.fresh_world(tree, null)
	Main.WorldStore.restore(world, Main.WorldStore.capture(original))
	world._soundscape.set_enabled(false)
	world._select_tool(Main.Toolbar.Action.CAR)
	# The restored fleet may already occupy the historical placement pose:
	# the host suite keeps simulating while it runs, so its bus can be
	# driving through (400, 633) when this capture is taken, and
	# _place_car then silently rejects as occupied. Walk the road until
	# a pose is clear, so the car-kind vehicle indexed below is
	# guaranteed by construction instead of by where traffic happens
	# to be under the current frame rate.
	var car_spot := Vector2(400, 633)
	var found_spot := false
	for spot_y in [633.0, 607.0]:
		for spot_x in range(400, 1150, 50):
			var spot := Vector2(spot_x, spot_y)
			if world._car_placement(spot).valid:
				car_spot = spot
				found_spot = true
				break
		if found_spot: break
	if found_spot: world._place_car(car_spot)
	world.world_state.landscape_cells[Vector2i(30, 20)] = "forest"
	for x in range(12, 16):
		for y in range(2, 5): world.world_state.landscape_cells[Vector2i(x, y)] = "forest"
	world._select_tool(Main.Toolbar.Action.COTTAGE)
	world._begin_feature(Vector2(100, 180))
	world._finish_feature()
	# A second house gives the shadow cache a distant contributor whose tile must
	# survive an edit of the first house.
	world._select_tool(Main.Toolbar.Action.COTTAGE)
	world._begin_feature(Vector2(1100, 200))
	world._finish_feature()
	var view := View.new()
	view.painted_shadows = true
	view.model_lod_enabled = true
	world.add_child(view)
	await view.rebuild(world.world_state)
	check.call(not view.ground_shadows.nodes.is_empty() and not view.model_lod.groves.is_empty(), "Painted scenery builds ground masks and spatial LOD groves")
	check.call(view.ground_shadows.batch_hits == 0 and view.ground_shadows.batch_misses > 0, "The first build projects every scenery batch once")
	# Local mesh helpers keep tests independent of `experiments/view3d/landscape_cost.gd`
	# while verifying `scenery._two_tone` and the base `"cone"`/`"slab"` mesh contracts.
	var tree_layer := _lean_cone_mesh(view.scenery)
	var original_cone: Mesh = view.scenery._mesh("cone")
	check.call(tree_layer.get_aabb().is_equal_approx(original_cone.get_aabb()) and original_cone.surface_get_array_index_len(0) <= tree_layer.surface_get_array_index_len(0) and original_cone.surface_get_array_index_len(0) == 16 * 3, "Conifer cone preserves outline bounds at 16 triangles (%d indices)" % original_cone.surface_get_array_index_len(0))
	var crop: Mesh = view.scenery._mesh("slab")
	var top := _crop_top(crop)
	check.call(top.surface_get_array_index_len(0) == 6 and top.surface_get_material(0) == crop.surface_get_material(0), "Distant crops use the original top face and material")
	# Coarser crowns are widened towards level 0 on a copy: the baked resource stays as
	# it is, the widths grow monotonically towards level 0 and the batch box holds them.
	var tree_widths: Array = [0, 1, 2].map(func(lod): return view.model_lod.mesh("tree", Color.WHITE, lod).mesh.get_aabb().size.x)
	var baked_coarse: float = load("res://assets/models/painted/tree-lod2.res").get_aabb().size.x
	check.call(is_equal_approx(baked_coarse, 1.335) or absf(baked_coarse - 1.335) < 0.001, "Widening a coarse tree crown never changes the baked resource")
	check.call(tree_widths[0] > tree_widths[1] and tree_widths[1] > tree_widths[2] and tree_widths[2] > baked_coarse + 0.1, "Coarser tree crowns are widened towards level 0 (%s)" % [tree_widths])
	var first_grove: Dictionary = view.model_lod.groves[0]
	var coarse_box: AABB = view.model_lod.mesh("tree", Color.WHITE, 2).mesh.get_aabb()
	check.call(first_grove.batches[2].multimesh.custom_aabb.encloses(first_grove.entries[0].pose * coarse_box), "The batch bounds hold the widened crowns")
	# The painted trunk meshes: outward normals, the triangle winding the engine treats as
	# the front, a height of exactly one unit centred on the origin, and a width close to the
	# box they replace.
	for style in [1, 2]:
		var trunk_mesh: ArrayMesh = View.Scenery._trunk_mesh(style == 2)
		var arrays := trunk_mesh.surface_get_arrays(0)
		var corners: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var face_normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var triangles: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var wound_right := true
		var unit_normals := true
		for t in range(0, triangles.size(), 3):
			var a := corners[triangles[t]]
			var b := corners[triangles[t + 1]]
			var c := corners[triangles[t + 2]]
			wound_right = wound_right and (b - a).cross(c - a).dot(face_normals[triangles[t]]) < 0.0
			unit_normals = unit_normals and is_equal_approx(face_normals[triangles[t]].length(), 1.0)
		var box := trunk_mesh.get_aabb()
		check.call(wound_right and unit_normals, "Trunk style %d has unit normals and the winding of a front face seen from outside" % style)
		check.call(is_equal_approx(box.position.y, -0.5) and is_equal_approx(box.end.y, 0.5) and box.size.x < 1.4 and box.size.z < 1.4 and box.size.x > 0.9, "Trunk style %d keeps the height and base width of the box it replaces" % style)
	var counts_painted := [view.scenery.tree_count, view.scenery.conifer_count, view.scenery.bush_count]
	view.options.trunk_style = 0
	view.rebuild(world.world_state)
	await tree.create_timer(0.3).timeout
	var counts_box := [view.scenery.tree_count, view.scenery.conifer_count, view.scenery.bush_count]
	view.options.trunk_style = 2
	view.rebuild(world.world_state)
	await tree.create_timer(0.3).timeout
	check.call(counts_painted == counts_box, "The trunk style changes neither the number nor the placement of trees (%s vs. %s)" % [counts_painted, counts_box])
	# The meadow patches have an uneven outline of their own (the contact discs and shadow blobs
	# keep the round one): upward faces, inside the old disc, all patches still placed.
	for outline_style in [1, 2]:
		var outline: ArrayMesh = View.Scenery._wash_mesh(outline_style)
		var outline_arrays := outline.surface_get_arrays(0)
		var rim: PackedVector3Array = outline_arrays[Mesh.ARRAY_VERTEX]
		var rim_triangles: PackedInt32Array = outline_arrays[Mesh.ARRAY_INDEX]
		var facing_up := true
		for t in range(0, rim_triangles.size(), 3):
			facing_up = facing_up and (rim[rim_triangles[t + 1]] - rim[rim_triangles[t]]).cross(rim[rim_triangles[t + 2]] - rim[rim_triangles[t]]).y < 0.0
		var reach := 0.0
		for corner in rim: reach = maxf(reach, Vector2(corner.x, corner.z).length())
		check.call(facing_up and reach <= 0.5001 and reach > 0.49 and rim.size() >= 17, "Meadow outline %d faces up and stays inside the old disc (%d corners, reach %.3f)" % [outline_style, rim.size(), reach])
	var meadow_before: int = view.scenery.meadow_count
	var previous_meadow: int = view.options.meadow_style
	view.options.meadow_style = 0
	view.rebuild(world.world_state)
	await tree.create_timer(0.3).timeout
	var meadow_round: int = view.scenery.meadow_count
	view.options.meadow_style = previous_meadow
	view.rebuild(world.world_state)
	await tree.create_timer(0.3).timeout
	check.call(meadow_before == meadow_round and View.Scenery._meadow_kind(view.options.meadow_style) == "wash", "The meadow outline changes neither the decoration nor the number of patches")
	# The painted field tile: a slab of the box's size whose faces turn the way the engine's front
	# faces do, with six furrow stripes on top; and the field and road styles leave the trees alone.
	var tile_mesh: ArrayMesh = View.Scenery._field_tile_mesh()
	var tile_arrays := tile_mesh.surface_get_arrays(0)
	var tile_corners: PackedVector3Array = tile_arrays[Mesh.ARRAY_VERTEX]
	var tile_normals: PackedVector3Array = tile_arrays[Mesh.ARRAY_NORMAL]
	var tile_triangles: PackedInt32Array = tile_arrays[Mesh.ARRAY_INDEX]
	var tile_front := true
	for t in range(0, tile_triangles.size(), 3):
		var a := tile_corners[tile_triangles[t]]
		tile_front = tile_front and (tile_corners[tile_triangles[t + 1]] - a).cross(tile_corners[tile_triangles[t + 2]] - a).dot(tile_normals[tile_triangles[t]]) < 0.0
	var tile_box := tile_mesh.get_aabb()
	check.call(tile_front and is_equal_approx(tile_box.position.y, 0.5) and is_equal_approx(tile_box.size.x, 1.0) and is_equal_approx(tile_box.size.z, 1.0) and tile_box.size.y < 0.001, "The painted field tile is a unit top face with outward normals (%s)" % [tile_box])
	var trees_painted := [view.scenery.tree_count, view.scenery.conifer_count, view.scenery.bush_count]
	var previous_field: int = view.options.field_style
	var previous_road: int = view.options.road_style
	view.options.field_style = 0
	view.options.road_style = 0
	view.rebuild(world.world_state)
	await tree.create_timer(0.3).timeout
	var trees_plain := [view.scenery.tree_count, view.scenery.conifer_count, view.scenery.bush_count]
	view.options.field_style = previous_field
	view.options.road_style = previous_road
	view.rebuild(world.world_state)
	await tree.create_timer(0.3).timeout
	check.call(trees_painted == trees_plain, "The field and road styles change neither the number nor the placement of trees (%s vs. %s)" % [trees_painted, trees_plain])
	# Crop strips are far-field detail: they batch apart from the field fences
	# (which always draw) and hide beyond a season's range when the far
	# details are on, while the field tile underneath stays.
	for x in range(60, 66):
		for y in range(40, 46): world.world_state.landscape_cells[Vector2i(x, y)] = "field"
	var previous_details: bool = view.distance_details
	view.distance_details = true
	view.options.field_style = 0
	view.rebuild(world.world_state)
	await tree.create_timer(0.3).timeout
	var crop_range := 28.0 if world.world_state.season == "winter" else 42.0
	var scenery_nodes: Array = view.static_root.find_children("*", "MultiMeshInstance3D", true, false)
	var crop_nodes: Array = scenery_nodes.filter(func(node): return node.get_meta("scenery_kind", "") == "crop")
	var slab_nodes: Array = scenery_nodes.filter(func(node): return node.get_meta("scenery_kind", "") == "slab")
	check.call(not crop_nodes.is_empty() and crop_nodes.all(func(node): return node.get_meta("distance_detail", false) and node.get_meta("crop_detail", false) and is_equal_approx(node.visibility_range_end, crop_range)), "Field crop strips batch as distance details with the season range")
	check.call(not slab_nodes.is_empty() and slab_nodes.all(func(node): return not node.get_meta("distance_detail", false)), "Field fences and other slabs always draw")
	view.set_detail_zoom(10.0)
	check.call(crop_nodes.all(func(node): return is_equal_approx(node.visibility_range_end, crop_range)), "Crop strips keep their season range when the detail zoom changes")
	view.set_detail_zoom(0.0)
	view.distance_details = previous_details
	view.options.field_style = previous_field
	view.rebuild(world.world_state)
	await tree.create_timer(0.3).timeout
	# Far forests leave out part of their inner trees and every tree is back when the camera comes near:
	# the number of drawn trunks is the same close up, and smaller far away only with thinning on.
	for x in range(60, 70):
		for y in range(40, 50): world.world_state.landscape_cells[Vector2i(x, y)] = "forest"
	var previous_thin: float = view.options.far_thin
	# The subject is the far thinning alone; the small-tree canopy hides inner trees too.
	var previous_canopy: float = view.options.hlod_distance
	view.options.hlod_distance = 0.0
	# A whole pass per call: a sliced one writes the thinned counts only at its end,
	# which on a busy machine is not reached by this single update.
	var previous_sliced: bool = view.model_lod.sliced
	view.model_lod.sliced = false
	var drawn_trunks := {}
	for thin in [0.0, 0.7]:
		view.options.far_thin = thin
		view.rebuild(world.world_state)
		await tree.create_timer(0.5).timeout
		for place in ["near", "far"]:
			view.camera.position = Vector3(62.9, 3.0, 48.7) if place == "near" else Vector3(150.0, 30.0, 43.7)
			view.camera.look_at(Vector3(62.9, 1.0, 43.7))
			view.model_lod.update(720, true)
			var trunks := 0
			for node in view.static_root.find_children("*", "MultiMeshInstance3D", true, false):
				if node.get_meta("scenery_kind", "") != "trunk": continue
				trunks += node.multimesh.visible_instance_count if node.multimesh.visible_instance_count >= 0 else node.multimesh.instance_count
			drawn_trunks[[thin, place]] = trunks
	view.model_lod.sliced = previous_sliced
	view.options.far_thin = previous_thin
	view.options.hlod_distance = previous_canopy
	for x in range(60, 70):
		for y in range(40, 50): world.world_state.landscape_cells.erase(Vector2i(x, y))
	view.rebuild(world.world_state)
	await tree.create_timer(0.3).timeout
	check.call(drawn_trunks[[0.0, "near"]] == drawn_trunks[[0.7, "near"]] and drawn_trunks[[0.7, "far"]] < drawn_trunks[[0.0, "far"]] and drawn_trunks[[0.0, "far"]] == drawn_trunks[[0.0, "near"]], "Far thinning draws fewer trunks far away and every trunk close up (%s)" % [drawn_trunks])
	var shapes := view.ground_shadows.shapes.size()
	view.camera.position = Vector3(15, 3, 5)
	view.camera.look_at(Vector3(15, 1, 2))
	view.model_lod.update(720, true)
	var population: int = view.model_lod.levels.reduce(func(a, b): return a + b, 0)
	var expected := 0
	var colored := true
	for grove in view.model_lod.groves:
		expected += grove.entries.size()
		var visible := 0
		for batch in grove.batches:
			visible += batch.multimesh.visible_instance_count
			colored = colored and batch.multimesh.use_colors and batch.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		check.call(visible == grove.entries.size(), "Each tree belongs to exactly one active LOD batch")
	for pose in world.world_state.read_vehicles():
		if pose.kind in ["car", "wagon", "bus"]: expected += 1
	check.call(colored and population == expected, "LOD preserves tree count, per-instance seasonal colors and shadow policy")
	# A camera jump (a view switch) starts a new LOD pass at once, but the pass still runs
	# in slices; an interrupted pass must not lose groves or mix the published counters.
	var previous_thin_setting: float = view.options.far_thin
	var previous_slice: int = view.model_lod.slice_us
	# The sliced pass must keep every tree it draws; the canopy removes inner trees, so it
	# stays off here and gets its own checks below.
	view.options.hlod_distance = 0.0
	view.options.far_thin = 0.0
	view.rebuild(world.world_state)
	await tree.create_timer(0.3).timeout
	var tree_lod = view.model_lod
	tree_lod.slice_us = -1
	view.camera.position = Vector3(15, 3, 5)
	view.camera.look_at(Vector3(15, 1, 2))
	tree_lod.next_update = 0
	tree_lod.update(720, true)
	var grove_count: int = tree_lod.groves.size()
	var calls := 1
	while tree_lod._cursor != 0 and calls <= grove_count:
		tree_lod.update(720)
		calls += 1
	check.call(grove_count > 1 and calls == grove_count, "A forced LOD pass visits every grove but only one per slice (%d groves, %d calls)" % [grove_count, calls])
	var tree_total := 0
	var batches_ok := true
	for grove in tree_lod.groves:
		var wanted := 0
		for entry in grove.entries:
			if entry.lod >= 0: wanted += 1
		var drawn := 0
		for batch in grove.batches: drawn += batch.multimesh.visible_instance_count
		batches_ok = batches_ok and drawn == wanted
		tree_total += wanted
	var vehicle_total := 0
	for drawn_model in view.models.values():
		if drawn_model.has_meta("lod_color"): vehicle_total += 1
	check.call(batches_ok and tree_lod.levels.reduce(func(a, b): return a + b, 0) == tree_total + vehicle_total, "Sliced LOD passes keep every tree in one batch and the counters in step (%d trees, %d vehicles)" % [tree_total, vehicle_total])
	# Break the last grove's batch; only a forced pass rewrites it even though its LOD does
	# not change, and the force must survive the restart in the middle of the pass.
	var broken_batch: MultiMeshInstance3D = null
	for i in range(tree_lod.groves.size() - 1, -1, -1):
		for batch in tree_lod.groves[i].batches:
			if batch.multimesh.visible_instance_count > 0:
				broken_batch = batch
				break
		if broken_batch != null: break
	var broken_kept: int = broken_batch.multimesh.visible_instance_count if broken_batch != null else 0
	if broken_batch != null: broken_batch.multimesh.visible_instance_count = 0
	# Move the camera a hair: the unchanged-camera shortcut must not hide the interrupt.
	view.camera.position.x += 0.01
	view.camera.look_at(Vector3(15, 1.0, 2.0))
	tree_lod.next_update = 0
	tree_lod.update(720)
	var interrupted_at: int = tree_lod._cursor
	tree_lod.update(720, true)
	var restarted_at: int = tree_lod._cursor
	while tree_lod._cursor != 0: tree_lod.update(720)
	check.call(broken_batch != null and interrupted_at > 0 and restarted_at == 1 and tree_lod._cursor == 0 and broken_batch.multimesh.visible_instance_count == broken_kept, "A camera jump in the middle of a pass restarts it and the forced rewrite still reaches every grove")
	# A still camera: the next tick must not walk the groves, but a moving vehicle still
	# gets its new LOD. The pass cache is checked by the update counters, not by visuals.
	var vehicle_model: Node3D = null
	for candidate in view.models.values():
		if candidate.has_meta("lod_color"):
			vehicle_model = candidate
			break
	var vehicle_transform: Transform3D = vehicle_model.global_transform
	var updates_before: int = tree_lod.grove_updates
	vehicle_model.set_meta("lod_level", 2)
	vehicle_model.global_position = view.camera.global_position + view.camera.global_basis * Vector3(0, 0, -1)
	tree_lod.next_update = 0
	tree_lod.update(720)
	check.call(vehicle_model.get_meta("lod_level") == 0 and tree_lod.grove_updates == updates_before, "A still camera skips the groves but still refreshes a moving vehicle")
	vehicle_model.global_transform = vehicle_transform
	# Camera movement and a forced pass both rewrite the groves again.
	updates_before = tree_lod.grove_updates
	view.camera.position += Vector3(0.5, 0, 0)
	view.camera.look_at(Vector3(62.9, 1.0, 43.7))
	tree_lod.next_update = 0
	tree_lod.update(720)
	check.call(tree_lod.grove_updates > updates_before, "Moving the camera starts a new grove pass")
	while tree_lod._cursor != 0: tree_lod.update(720)
	updates_before = tree_lod.grove_updates
	tree_lod.update(720, true)
	check.call(tree_lod.grove_updates > updates_before, "A forced update starts a new grove pass")
	while tree_lod._cursor != 0: tree_lod.update(720)
	check.call(tree_lod._pass_matches(view.camera, 720), "The completed pass remembers its camera and switches")
	var saved_far_thin: float = view.options.far_thin_distance
	var saved_hlod: float = view.options.hlod_distance
	var saved_hysteresis: float = view.options.hlod_hysteresis
	view.options.far_thin_distance += 1.0
	check.call(not tree_lod._pass_matches(view.camera, 720), "Changing far_thin_distance invalidates the completed pass")
	view.options.far_thin_distance = saved_far_thin
	view.options.hlod_distance += 1.0
	check.call(not tree_lod._pass_matches(view.camera, 720), "Changing hlod_distance invalidates the completed pass")
	view.options.hlod_distance = saved_hlod
	view.options.hlod_hysteresis = 0.5 if not is_equal_approx(saved_hysteresis, 0.5) else 0.7
	check.call(not tree_lod._pass_matches(view.camera, 720), "Changing hlod_hysteresis invalidates the completed pass")
	view.options.hlod_hysteresis = saved_hysteresis
	check.call(tree_lod._pass_matches(view.camera, 720), "Unchanged switches keep the completed pass valid")
	# The far-grove shortcut must produce exactly the same levels, counters and batches
	# as the full per-tree calculation on the same camera and switches.
	view.camera.global_position = Vector3(400, 80, 400)
	view.camera.look_at(Vector3(62.9, 1.0, 43.7))
	var grove_lod_snapshot := func() -> Array:
		var rows: Array = []
		for grove in tree_lod.groves:
			var row: Array = []
			for entry in grove.entries: row.append(entry.lod)
			rows.append(row)
		return rows
	var batch_snapshot := func() -> Array:
		var rows: Array = []
		for grove in tree_lod.groves:
			var row: Array = []
			for batch in grove.batches:
				row.append([batch.visible, batch.multimesh.visible_instance_count, batch.multimesh.instance_count])
			rows.append(row)
		return rows
	var reset_lods := func() -> void:
		for grove in tree_lod.groves:
			for entry in grove.entries: entry.lod = -1
	var shortcuts_before: int = tree_lod.far_grove_shortcuts
	reset_lods.call()
	tree_lod.far_grove_shortcut = true
	tree_lod.next_update = 0
	tree_lod.update(720, true)
	while tree_lod._cursor != 0: tree_lod.update(720)
	var fast_lods: Array = grove_lod_snapshot.call()
	var fast_batches: Array = batch_snapshot.call()
	var fast_levels: Array = tree_lod.levels.duplicate()
	var fast_trees: int = tree_lod.drawn_trees
	reset_lods.call()
	tree_lod.far_grove_shortcut = false
	tree_lod.next_update = 0
	tree_lod.update(720, true)
	while tree_lod._cursor != 0: tree_lod.update(720)
	var full_lods: Array = grove_lod_snapshot.call()
	var full_batches: Array = batch_snapshot.call()
	check.call(fast_lods == full_lods and fast_batches == full_batches and tree_lod.levels == fast_levels and tree_lod.drawn_trees == fast_trees and tree_lod.far_grove_shortcuts > shortcuts_before, "The far-grove shortcut matches the full per-tree pass from the same starting LOD (%d batches)" % fast_batches.size())
	tree_lod.far_grove_shortcut = true
	# Back to the close camera the following zoom check starts from.
	view.camera.position = Vector3(15, 3, 5)
	view.camera.look_at(Vector3(15, 1.0, 2.0))
	tree_lod.next_update = 0
	tree_lod.update(720, true)
	while tree_lod._cursor != 0: tree_lod.update(720)
	var levels_near: Array = tree_lod.levels.duplicate()
	view.camera.position = Vector3(150.0, 30.0, 43.7)
	view.camera.look_at(Vector3(62.9, 1.0, 43.7))
	tree_lod.next_update = 0
	tree_lod.update(720)
	while tree_lod._cursor != 0: tree_lod.update(720)
	check.call(tree_lod.levels != levels_near and tree_lod.levels.reduce(func(a, b): return a + b, 0) == tree_total + vehicle_total, "Zooming reshapes the LOD levels through a sliced pass without losing a tree (%s -> %s)" % [levels_near, tree_lod.levels])
	view.rebuild(world.world_state)
	await tree.create_timer(0.3).timeout
	check.call(tree_lod._cursor == 0 and not tree_lod._forced and not tree_lod.groves.is_empty(), "A world rebuild starts the next LOD pass from the first grove")
	tree_lod.next_update = 0
	tree_lod.update(720, true)
	while tree_lod._cursor != 0: tree_lod.update(720)
	var rebuilt_ok := true
	for grove in tree_lod.groves:
		var wanted := 0
		for entry in grove.entries:
			if entry.lod >= 0: wanted += 1
		var drawn := 0
		for batch in grove.batches: drawn += batch.multimesh.visible_instance_count
		rebuilt_ok = rebuilt_ok and drawn == wanted
	check.call(rebuilt_ok and tree_lod.levels.reduce(func(a, b): return a + b, 0) == tree_total + vehicle_total, "After a world rebuild the LOD pass fills every batch again")
	# Move the camera between two slices of one pass. The first groves were computed at
	# the old position, so the completed pass must not be remembered as the new camera.
	var target_index := -1
	for i in tree_lod.groves.size():
		if i < tree_lod.groves.size() - 1 and not tree_lod.groves[i].entries.is_empty():
			target_index = i
			break
	check.call(target_index >= 0, "The LOD test has a grove whose pass can be interrupted")
	if target_index >= 0:
		var target: Dictionary = tree_lod.groves[target_index]
		var anchor: Vector3 = target.entries[0].pose.origin
		view.camera.position = Vector3(400, 80, 400)
		view.camera.look_at(anchor)
		tree_lod.next_update = 0
		tree_lod.update(720, true)
		while tree_lod._cursor != 0 and tree_lod._cursor <= target_index: tree_lod.update(720)
		var stale: Array = target.entries.map(func(entry): return entry.lod)
		view.camera.position = anchor + Vector3(0, 3, 0.1)
		view.camera.look_at(anchor)
		while tree_lod._cursor != 0: tree_lod.update(720)
		var mixed_valid: bool = tree_lod._pass_valid
		var mixed_now := Time.get_ticks_msec()
		var delayed: bool = tree_lod.next_update >= mixed_now + 200 and tree_lod.next_update <= mixed_now + 1000
		var repair_updates_before: int = tree_lod.grove_updates
		# The repair must not start in the same millisecond: the normal 250 ms cadence
		# stays in place even after a camera move during the pass.
		tree_lod.update(720)
		var immediate_repair: bool = tree_lod.grove_updates > repair_updates_before
		tree_lod.next_update = Time.get_ticks_msec() - 1
		tree_lod.update(720)
		var corrective_started: bool = tree_lod.grove_updates > repair_updates_before
		while tree_lod._cursor != 0 and tree_lod._cursor <= target_index: tree_lod.update(720)
		var corrected: Array = target.entries.map(func(entry): return entry.lod)
		while tree_lod._cursor != 0: tree_lod.update(720)
		var repaired_valid: bool = tree_lod._pass_valid
		# A clean pass from the same prior LODs must give the same result.
		for i in target.entries.size(): target.entries[i].lod = stale[i]
		tree_lod.next_update = 0
		tree_lod.update(720, true)
		while tree_lod._cursor != 0 and tree_lod._cursor <= target_index: tree_lod.update(720)
		var reference: Array = target.entries.map(func(entry): return entry.lod)
		while tree_lod._cursor != 0: tree_lod.update(720)
		check.call(not mixed_valid and delayed and not immediate_repair and corrective_started and repaired_valid and stale != corrected and corrected == reference, "A camera moved between slices starts one delayed corrective pass, remembers it, and the first grove matches a clean pass")
	view.options.far_thin = previous_thin_setting
	view.options.hlod_distance = previous_canopy
	tree_lod.slice_us = previous_slice
	# Far canopy geometry: every triangle winds the way the engine treats as the front seen
	# from outside, and every normal points away from the tree's own centre, wherever the
	# tree stands.
	var hlod_script := preload("res://scripts/view3d/forest_hlod.gd")
	var far_at := Vector2(180.0, -95.0)
	var broad_mesh: ArrayMesh = hlod_script.build_trees([{"pos": far_at, "top": 1.2, "crown": 0.8, "radius": 0.4, "color": Color("57835c"), "conifer": false}], false)
	var conifer_mesh: ArrayMesh = hlod_script.build_trees([{"pos": far_at, "top": 1.4, "crown": 1.4, "radius": 0.35, "color": Color("3f6d5a"), "conifer": true}], false)
	for entry in [["broadleaf", broad_mesh, Vector3(far_at.x, 0.8, far_at.y)], ["conifer", conifer_mesh, Vector3(far_at.x, 0.7, far_at.y)]]:
		var arrays: Array = entry[1].surface_get_arrays(0)
		var corners: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var face_normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var triangles: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null and not arrays[Mesh.ARRAY_INDEX].is_empty() else PackedInt32Array(range(corners.size()))
		var front_ok := true
		var local_ok := true
		for t in range(0, triangles.size(), 3):
			var a_point := corners[triangles[t]]
			var geometric := -(corners[triangles[t + 1]] - a_point).cross(corners[triangles[t + 2]] - a_point)
			for k in 3:
				var vertex := corners[triangles[t + k]]
				var normal := face_normals[triangles[t + k]]
				front_ok = front_ok and geometric.dot(normal) > -0.0001
				var away := Vector2(vertex.x - entry[2].x, vertex.z - entry[2].z)
				# Seen from the side, a side normal never points back at the crown's axis.
				local_ok = local_ok and normal.length() > 0.9
				if away.length() > 0.2 and absf(normal.y) < 0.9: local_ok = local_ok and Vector2(normal.x, normal.z).dot(away) > 0.0
		check.call(front_ok and local_ok, "Far canopy %s: front-face winding and normals away from its own centre (a crown at 180, -95)" % entry[0])
	var mixed: ArrayMesh = hlod_script.build_trees([
		{"pos": Vector2(1, 1), "top": 1.0, "crown": 0.7, "radius": 0.4, "color": Color.WHITE, "conifer": false},
		{"pos": Vector2(3, 1), "top": 1.4, "crown": 1.4, "radius": 0.3, "color": Color.WHITE, "conifer": true}], false)
	var mixed_top := 0.0
	for corner in mixed.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]: mixed_top = maxf(mixed_top, corner.y)
	check.call(mixed.get_faces().size() / 3 < 70 and is_equal_approx(mixed_top, 1.4), "A broadleaf and a conifer are small low-poly trees (%d triangles, conifer tip at 1.4)" % (mixed.get_faces().size() / 3))
	# Far HLOD (small-tree canopy): the outer trees of a far grove keep their own models,
	# only the inner ones leave and the merged small trees take their place; close up
	# everything is back. Canopy nodes must survive the static mesh merge because they are
	# toggled per grove.
	var previous_hlod: float = view.options.hlod_distance
	view.options.hlod_distance = 55.0
	view.options.far_thin = 0.0
	view.rebuild(world.world_state)
	await tree.create_timer(0.3).timeout
	view.options.far_thin = 0.7
	view.rebuild(world.world_state)
	await tree.create_timer(0.3).timeout
	check.call(tree_lod.hlod_cache_hits == 0 and tree_lod.hlod_cache_misses > 0, "Changing far thinning rebuilds every far canopy mesh")
	view.camera.position = Vector3(150.0, 30.0, 43.7)
	view.camera.look_at(Vector3(62.9, 1.0, 43.7))
	tree_lod.next_update = 0
	tree_lod.update(720, true)
	while tree_lod._cursor != 0: tree_lod.update(720)
	var canopies := 0
	var canopy_triangles := 0
	for node in view.static_root.find_children("*", "MeshInstance3D", true, false):
		if not node.get_meta("forest_hlod", false): continue
		canopies += 1
		if node.visible: canopy_triangles += node.mesh.get_faces().size() / 3
	var small_on := 0
	var outer_shown := true
	var inner_hidden := true
	var any_inner := 0
	for grove in tree_lod.groves:
		if not grove.hlod_on: continue
		small_on += 1
		var shown := 0
		var outer := 0
		for batch in grove.batches: shown += batch.multimesh.visible_instance_count
		for entry in grove.entries:
			if entry.inner: any_inner += 1
			else: outer += 1
			inner_hidden = inner_hidden and (not entry.inner or entry.lod == -1)
		outer_shown = outer_shown and shown == outer
	check.call(canopies > 0 and canopy_triangles > 0 and small_on > 0 and any_inner > 0 and outer_shown and inner_hidden, "Small-tree canopy: %d far groves show only their outer trees (%d inner trees left out, %d canopies, %d triangles)" % [small_on, any_inner, canopies, canopy_triangles])
	var near_grove: Dictionary = {}
	for grove in tree_lod.groves:
		if grove.hlod != null:
			near_grove = grove
			break
	view.camera.position = Vector3(near_grove.center.x, 4.0, near_grove.center.y)
	view.camera.look_at(Vector3(near_grove.center.x, 1.0, near_grove.center.y))
	tree_lod.next_update = 0
	tree_lod.update(720, true)
	while tree_lod._cursor != 0: tree_lod.update(720)
	var near_shown := 0
	for batch in near_grove.batches: near_shown += batch.multimesh.visible_instance_count
	var cone_nodes_full := true
	for node in near_grove.far_nodes:
		if is_instance_valid(node) and node is MultiMeshInstance3D: cone_nodes_full = cone_nodes_full and node.multimesh.visible_instance_count in [-1, node.multimesh.instance_count]
	check.call(not near_grove.hlod_on and not near_grove.hlod.visible and near_shown == near_grove.entries.size() and cone_nodes_full and tree_lod.hlod_switches > 0, "Small-tree canopy: close up, every tree of the grove is back (switches %d)" % tree_lod.hlod_switches)
	view.options.hlod_distance = previous_hlod
	view.options.far_thin = previous_thin_setting
	# A landscape edit that changes no railside input must reuse both derived caches.
	var edited_cell := Vector2i(30, 20)
	var edited_kind: String = world.world_state.landscape_cells.get(edited_cell, "forest")
	world.world_state.landscape_cells[edited_cell] = "field" if edited_kind == "forest" else "forest"
	await view.rebuild(world.world_state)
	check.call(tree_lod.hlod_cache_hits > 0 and view.scenery.railside_cache_hits > 0 and view.scenery.railside_cache_misses == 0, "An unrelated landscape edit reuses the far canopy and railside caches")
	# Clearing the region cache is the benchmark's cold build: both derived caches must go.
	var hlod_clears: int = tree_lod.hlod_cache_clears
	var railside_clears: int = view.scenery.railside_cache_clears
	view.scenery._chunk_cache.clear()
	await view.rebuild(world.world_state)
	check.call(tree_lod.hlod_cache_clears == hlod_clears + 1 and view.scenery.railside_cache_clears == railside_clears + 1 and tree_lod.hlod_cache_hits == 0 and view.scenery.railside_cache_hits == 0 and tree_lod.hlod_cache_misses > 0 and view.scenery.railside_cache_misses > 0, "Clearing the region cache makes the next build genuinely cold")
	world.world_state.landscape_cells[edited_cell] = edited_kind
	await view.rebuild(world.world_state)
	_railside_checks(check)
	var previous_railside: int = Railside.style
	view.model_lod.hlod_cache[Vector2i(9999, 9999)] = {"stale": true}
	Railside.style = 3
	view.rebuild(world.world_state)
	await tree.create_timer(0.5).timeout
	check.call(not view.model_lod.hlod_cache.has(Vector2i(9999, 9999)), "A scene build drops far-canopy meshes of chunks it no longer uses")
	var pebble_mesh: Mesh = view.scenery._mesh("pebble")
	var pebbles := 0
	for node in view.static_root.find_children("*", "MultiMeshInstance3D", true, false):
		if node.multimesh != null and node.multimesh.mesh == pebble_mesh: pebbles += node.multimesh.instance_count
	check.call(view.scenery.railside_count > 0 and pebbles > 0, "Railside B-lite puts pebbles, grass and flowers beside the tracks in 3D (%d items, %d pebbles)" % [view.scenery.railside_count, pebbles])
	world._landscape._railside_dirty = true
	world._landscape._build_railside()
	var map_items := 0
	for cell in world._landscape._railside_items: map_items += world._landscape._railside_items[cell].size()
	var shared: Array = RailsideBuilder.build_for(world.world_state.read_geometry(), world.world_state.season)
	check.call(map_items > 0 and map_items == shared.size(), "The 2D map draws exactly the decorations the shared generator gives (%d)" % map_items)
	check.call(view.scenery.railside_count > 0 and view.scenery.railside_count <= shared.size(), "3D draws the same list, less what stands under a raised rail (%d of %d)" % [view.scenery.railside_count, shared.size()])
	# Building and erasing: a new track gets its verge on the 2D map, and undoing it takes the
	# verge away again. The list is made in 2 ms slices after the edit, so the checks drive the
	# builder as the map does and verify that no partial list ever reaches the screen.
	var landscape = world._landscape
	landscape._build_railside()
	var count_items := func() -> int:
		var total := 0
		for cell in landscape._railside_items: total += landscape._railside_items[cell].size()
		return total
	var items_before: int = count_items.call()
	var tracks_before: int = world._tracks.size()
	var origin: Vector2 = world._scene_bounds(false).end + Vector2(260, 260)
	var canvas: Transform2D = world.get_canvas_transform()
	world._select_tool(Main.Toolbar.Action.TRACK)
	world._begin_interaction(0, canvas * origin)
	for k in range(1, 14): world._move_interaction(0, canvas * (origin + Vector2(k * 36.0, sin(k * 0.5) * 30.0)))
	world._end_interaction(0, canvas * (origin + Vector2(13 * 36.0, sin(6.5) * 30.0)))
	for i in 3: await tree.process_frame
	landscape.invalidate_clearance()
	var old_items: Dictionary = landscape._railside_items.duplicate(true)
	landscape._start_railside()
	check.call(landscape._railside_builder != null and not landscape._railside_builder.run(1), "The railside list is rebuilt in slices")
	check.call(landscape._railside_items == old_items, "The old railside stays on the map until the sliced rebuild finishes")
	while not landscape._railside_builder.run(2000): pass
	landscape._finish_railside()
	var items_after: int = count_items.call()
	var near_new := 0
	for cell in landscape._railside_items:
		for item in landscape._railside_items[cell]:
			if item[Railside.AT].distance_to(origin + Vector2(230, 0)) < 330.0 and item[Railside.AT].x > origin.x - 10.0: near_new += 1
	check.call(world._tracks.size() == tracks_before + 1 and items_after > items_before and near_new > 5, "A new track gets its railside on the 2D map (%d -> %d items, %d beside it)" % [items_before, items_after, near_new])
	# Undo while a second rebuild is only partly done: the partial builder must be thrown away
	# with the removed track, not installed later.
	landscape._start_railside()
	check.call(not landscape._railside_builder.run(1), "A second railside rebuild can be interrupted")
	world._undo_last_track()
	for i in 3: await tree.process_frame
	landscape.invalidate_clearance()
	landscape._start_railside()
	while not landscape._railside_builder.run(2000): pass
	landscape._finish_railside()
	check.call(world._tracks.size() == tracks_before and count_items.call() == items_before, "Undo during a sliced railside rebuild discards the removed track's decorations (%d items)" % count_items.call())
	Railside.style = 0
	view.rebuild(world.world_state)
	await tree.create_timer(0.3).timeout
	pebbles = 0
	for node in view.static_root.find_children("*", "MultiMeshInstance3D", true, false):
		if node.multimesh != null and node.multimesh.mesh == pebble_mesh: pebbles += node.multimesh.instance_count
	check.call(view.scenery.railside_count == 0 and pebbles == 0 and view.scenery.railside_cache_hits == 0, "Railside style 0 leaves the current look untouched and bypasses the cache")
	Railside.style = previous_railside
	view.rebuild(world.world_state)
	await tree.create_timer(0.3).timeout
	check.call(view.scenery.railside_cache_hits > 0 and view.scenery.railside_count > 0, "Returning to the previous railside style reuses its cached batches")
	var car_kind: Array = world._cars.filter(func(car): return car.kind == "car")
	check.call(not car_kind.is_empty(), "The painted fixture carries a car-kind vehicle for the LOD checks (%d road vehicles)" % world._cars.size())
	if car_kind.is_empty():
		# Fail fast instead of indexing an empty array: a script error
		# here would abort run() and leak this second world into the
		# host suite (its disposal at the end of run() would never
		# run). Railside.style is already restored above, so the same
		# teardown as the end of run() applies: free the view, then
		# dispose the world.
		view.queue_free()
		await tree.process_frame
		await Support.dispose_world(tree, world, 0.1)
		return
	var vehicle = car_kind[0]
	var id: int = vehicle.get_instance_id()
	var model: Node3D = view.models[id]
	var part: MeshInstance3D = model.get_child(0)
	var scale := part.scale
	var anchor := part.position
	var mesh_keys := view.model_lod.templates.size()
	for lod in 3:
		view.model_lod._set_mesh(part, "car", vehicle.color, lod)
		check.call(part.scale == scale and part.position == anchor and part.mesh.get_surface_count() == 1, "LOD changes shared mesh without moving or stretching the vehicle or adding materials")
	check.call(mesh_keys == view.model_lod.templates.size(), "All vehicle levels are prepared before the first distance change")
	var paint: PackedColorArray = part.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var has_paint := false
	for tone in paint: has_paint = has_paint or View._same(tone, vehicle.color)
	check.call(has_paint, "Baked meshes retain the actual vehicle paint color")
	view.set_cab_subject(id)
	check.call(part.layers == 2 and view.camera.cull_mask == 1, "The detailed own car stays hidden in its cab")
	view.set_cab_subject(0)
	var center := model.global_transform * Vector3(0, 0.2, 0)
	var ray_origin := center + Vector3(0, 4, 0.001)
	check.call(Pick._hit(model, ray_origin, (center - ray_origin).normalized(), INF) < INF, "Detailed vehicle geometry remains selectable")
	var old_mesh := part.mesh
	var target := model.global_transform * Vector3(0.1, 0.2, 0.1)
	view.camera.position = target + Vector3(0, 4, 0.001)
	view.camera.look_at(target)
	var screen := view.camera.unproject_position(target)
	var snapshot := Pick.capture(view, screen)
	part.mesh = BoxMesh.new()
	part.mesh.size = Vector3.ONE * 0.01
	check.call(Pick.pick(view, screen, snapshot) == id, "A mesh change after press keeps the vehicle silhouette captured under the finger")
	part.mesh = old_mesh
	var capacity := MultiMeshInstance3D.new()
	capacity.multimesh = MultiMesh.new()
	capacity.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	capacity.multimesh.mesh = BoxMesh.new()
	capacity.multimesh.instance_count = 2
	capacity.multimesh.set_instance_transform(0, Transform3D(Basis.IDENTITY, Vector3(100, 0, 0)))
	capacity.multimesh.set_instance_transform(1, Transform3D.IDENTITY)
	capacity.multimesh.visible_instance_count = 0
	world.add_child(capacity)
	check.call(Pick._hit(capacity, Vector3(0, 4, 0), Vector3.DOWN, INF) == INF, "Invisible LOD capacity at the origin cannot block vehicle selection")
	capacity.queue_free()
	check.call(view.payloads.size() == world.world_state.read_payloads().size(), "LOD keeps only the actual simulation payloads")
	view.camera.position = Vector3(0, 0, 10)
	view.camera.look_at(Vector3.ZERO)
	check.call(View.ModelLOD.level(view.camera, 720, Vector3.ZERO, 2.8, 0) == 0 and View.ModelLOD.level(view.camera, 720, Vector3.ZERO, 2.8, 1) == 1, "The LOD hysteresis retains either side near its threshold")
	view.rebuild(world.world_state)
	check.call(view.ground_shadows.misses == 0 and view.ground_shadows.hits == view.ground_shadows.cache.size(), "An unchanged rebuild reuses all masks of the time of day")
	check.call(view.ground_shadows.shapes.size() == shapes, "Repeated builds replace masks and groves rather than accumulating objects")
	check.call(view.ground_shadows.batch_misses == 0 and view.ground_shadows.batch_hits > 0, "An unchanged rebuild reuses every projected batch")
	# The house silhouettes are cached by their world-space shapes; an unchanged rebuild
	# reuses them, while moving a house invalidates that projection.
	check.call(not view.hybrid_shadows and view.ground_shadows._house_cache.has("rev"), "Painted houses keep a cached projection")
	var house_rev: int = view.ground_shadows._house_cache.rev
	await view.rebuild(world.world_state)
	check.call(view.ground_shadows._house_cache.rev == house_rev, "An unchanged rebuild reuses the house projections")
	var houses: Array = world.world_state.features.filter(func(feature): return feature.kind in ["cottage", "townhouse", "farm"])
	check.call(houses.size() > 1, "The fixture contains two houses for the shadow cache check (%d)" % houses.size())
	var painted_masks := {}
	if houses.size() > 1:
		var house = houses[0]
		var house_origin: Vector2 = house.transform.origin
		var before_move := view.ground_shadows.cache.duplicate()
		# The second house is far away: its day tile must keep the same texture even
		# though the shared house projection is rebuilt when the first house moves.
		var second_point: Vector3 = view.point(houses[1].transform.origin)
		var second_shape := PackedVector3Array()
		var closest := INF
		for candidate in view.scenery.house_shadows:
			var centre := Vector3.ZERO
			for vertex in candidate: centre += vertex
			centre /= maxf(1.0, candidate.size())
			var distance := centre.distance_squared_to(second_point)
			if distance < closest:
				closest = distance
				second_shape = candidate
		var far_key: Array = []
		for cell in _shadow_cells(second_shape, false):
			var candidate_key := _cache_key(view, false, cell)
			if not candidate_key.is_empty():
				far_key = candidate_key
				break
		var far_texture = view.ground_shadows.cache.get(far_key) if not far_key.is_empty() else null
		check.call(far_texture != null, "The second house has its own distant day tile")
		# Move the first house clear across the 8-unit tile boundary in world space.
		house.transform.origin = house_origin + Vector2(View.GroundShadows.REGION / View.SCALE + 20.0, 0)
		await view.rebuild(world.world_state)
		check.call(view.ground_shadows._house_cache.rev != house_rev, "Moving a house invalidates its cached projection")
		check.call(view.ground_shadows.misses > 0 and view.ground_shadows.misses < view.ground_shadows.cache.size(), "A moved house rebakes only the tiles whose content changed")
		check.call(view.ground_shadows.cache.get(far_key) == far_texture, "A distant tile hit by the second house keeps its texture when the first house moves")
		var reused := 0
		for key in before_move:
			if view.ground_shadows.cache.get(key) == before_move[key]: reused += 1
		check.call(reused > 0, "A distant ground mask stays a cache hit after moving a house")
		painted_masks = _shadow_masks(view)
		view.ground_shadows.clear_cache()
		await view.rebuild(world.world_state)
		check.call(_same_masks(painted_masks, _shadow_masks(view)), "Warm and cleared builds keep identical masks after moving a house")
		house.transform.origin = house_origin
		await view.rebuild(world.world_state)
		painted_masks = _shadow_masks(view)
	# A hybrid view drops the house source; returning to painted shadows must restore it.
	view.hybrid_shadows = true
	await view.rebuild(world.world_state)
	var hybrid_masks := _shadow_masks(view)
	check.call(view.ground_shadows._house_cache.is_empty(), "Hybrid shadows release the cached house projections")
	check.call(not _same_masks(painted_masks, hybrid_masks), "Hybrid shadows remove the house masks from the output")
	view.hybrid_shadows = false
	await view.rebuild(world.world_state)
	check.call(not view.ground_shadows._house_cache.is_empty() and _same_masks(painted_masks, _shadow_masks(view)) and view.ground_shadows.nodes.all(func(node): return node.material_override.get_shader_parameter("depth_fade") == Vector2.ZERO), "Turning painted shadows back on restores the same house masks and clears depth_fade")
	check.call(view.ground_shadows.nodes.size() >= 2 and view.ground_shadows.nodes.all(func(node): return node.mesh is ArrayMesh and node.has_meta("shadow_tiles") and node.has_meta("shadow_page")), "Ground mask tiles batch into spatial atlas page nodes (%d nodes)" % view.ground_shadows.nodes.size())
	# P2 #1 regression: packing a dark tile beside an empty tile must produce a
	# mipmap-free atlas with zero bleed across every interior texel and border.
	var dark_tile := Image.create_empty(View.GroundShadows.SIDE, View.GroundShadows.SIDE, false, Image.FORMAT_L8)
	dark_tile.fill(Color.WHITE)
	var empty_tile := Image.create_empty(View.GroundShadows.SIDE, View.GroundShadows.SIDE, false, Image.FORMAT_L8)
	empty_tile.fill(Color.BLACK)
	var packed_bleed := View.GroundShadows.pack_page([{"cell": Vector2i(0, 0)}, {"cell": Vector2i(1, 0)}], [dark_tile, empty_tile])
	var bleed_img: Image = packed_bleed.image
	var no_mips := not bleed_img.has_mipmaps() and bleed_img.get_mipmap_count() == 0
	var shader_ok := not View.GroundShadows.SHADER.code.contains("filter_linear_mipmap")
	var empty_clean := true
	var dark_clean := true
	var side_px: int = View.GroundShadows.SIDE
	for entry in packed_bleed.packed_tiles:
		var ox: int = int(entry[1]) * side_px
		var oy: int = int(entry[2]) * side_px
		var want_white: bool = entry[0] == Vector2i(0, 0)
		for y in side_px:
			for x in [0, 1, side_px - 2, side_px - 1]:
				var v := bleed_img.get_pixel(ox + x, oy + y).r
				if want_white: dark_clean = dark_clean and v > 0.99
				else: empty_clean = empty_clean and v < 0.01
	check.call(no_mips and shader_ok and empty_clean and dark_clean, "Ground shadow atlas disables mipmaps and isolates adjacent dark/empty tiles with zero bleed")
	# P2 #2 regression: unchanged warm rebuild uploads 0 pages; a 1-house move re-uploads
	# only affected spatial page(s); removing a distant chunk prunes its page; clearing
	# the cache releases all cached pages.
	var warm_pages_before: int = view.ground_shadows.texture_uploads
	var warm_page_count: int = view.ground_shadows._page_cache.size()
	await view.rebuild(world.world_state)
	check.call(view.ground_shadows.texture_uploads == warm_pages_before and view.ground_shadows.page_misses == 0 and view.ground_shadows.page_hits == warm_page_count and warm_page_count > 0, "An unchanged warm rebuild reuses all cached shadow atlas pages with zero uploads (%d hits)" % view.ground_shadows.page_hits)
	# Add a distant forest cell in a separate 8x8 spatial page (page (1, 0)) so moving
	# a cottage in page (0, 0) proves partial page re-upload and deletion proves pruning.
	var far_forest_cell := Vector2i(80, 10)
	var far_had_cell: bool = world.world_state.landscape_cells.has(far_forest_cell)
	world.world_state.landscape_cells[far_forest_cell] = "forest"
	await view.rebuild(world.world_state)
	var far_page_key := [false, Vector2i(1, 0)]
	var far_dusk_key := [true, Vector2i(1, 0)]
	var pages_with_far: int = view.ground_shadows._page_cache.size()
	var far_page_tex = view.ground_shadows._page_cache[far_page_key].texture if view.ground_shadows._page_cache.has(far_page_key) else null
	check.call(far_page_tex != null and view.ground_shadows._page_cache.has(far_dusk_key) and pages_with_far > warm_page_count, "Distant forest cell populates its own spatial shadow atlas pages (%d -> %d)" % [warm_page_count, pages_with_far])
	var moved_house = null
	for f in world._features:
		if f.kind == "cottage":
			moved_house = f
			break
	if moved_house != null and far_page_tex != null:
		var orig_pos: Vector2 = moved_house.position
		var uploads_pre: int = view.ground_shadows.texture_uploads
		moved_house.position = orig_pos + Vector2(24.0, 0.0)
		await view.rebuild(world.world_state)
		var delta_uploads: int = view.ground_shadows.texture_uploads - uploads_pre
		var same_far_tex: bool = view.ground_shadows._page_cache.has(far_page_key) and view.ground_shadows._page_cache[far_page_key].texture == far_page_tex
		check.call(delta_uploads > 0 and delta_uploads < pages_with_far and view.ground_shadows.page_hits >= 2 and same_far_tex, "Moving one house re-uploads only the affected shadow atlas pages (%d of %d, far page reused=%s)" % [delta_uploads, pages_with_far, same_far_tex])
		moved_house.position = orig_pos
		# Verify a reused cached page clears hybrid depth_fade back to Vector2.ZERO on hybrid -> painted.
		var far_mat: ShaderMaterial = view.ground_shadows._page_cache[far_page_key].material
		view.hybrid_shadows = true
		await view.rebuild(world.world_state)
		var hybrid_far_fade: Vector2 = far_mat.get_shader_parameter("depth_fade")
		view.hybrid_shadows = false
		await view.rebuild(world.world_state)
		var reused_far_mat: bool = view.ground_shadows._page_cache.has(far_page_key) and view.ground_shadows._page_cache[far_page_key].material == far_mat
		var painted_far_fade: Vector2 = far_mat.get_shader_parameter("depth_fade")
		check.call(reused_far_mat and hybrid_far_fade.y > 0.0 and painted_far_fade == Vector2.ZERO, "Reused spatial shadow page resets depth_fade after hybrid -> painted (hybrid=%s, painted=%s)" % [hybrid_far_fade, painted_far_fade])
	if not far_had_cell:
		world.world_state.landscape_cells.erase(far_forest_cell)
	await view.rebuild(world.world_state)
	check.call(not view.ground_shadows._page_cache.has(far_page_key) and not view.ground_shadows._page_cache.has(far_dusk_key), "Removing a distant forest cell prunes its spatial shadow atlas pages")
	# A cache clear during an awaited build must not let that build fill the cache again.
	var clearing := ClearingView.new()
	clearing.scenery = view.scenery
	clearing.target = View.GroundShadows.new()
	clearing.tree = tree
	await clearing.target.build(clearing)
	check.call(clearing.target.cache.is_empty() and clearing.target._batch_cache.is_empty() and clearing.target._house_cache.is_empty(), "Clearing the cache during a build keeps its partial result out")
	clearing.static_root.free()
	clearing.sun.free()
	# Cancel after the first tile was attached: that tile must not stay on the map.
	var late := ClearingView.new()
	late.scenery = view.scenery
	late.target = View.GroundShadows.new()
	late.tree = tree
	late.clear_after_tile = true
	await late.target.build(late)
	check.call(late.saw_tile and late.target.nodes.is_empty() and late.static_root.get_child_count() == 0 and late.target.cache.is_empty(), "A cancelled build removes the tiles it already attached")
	late.static_root.free()
	late.sun.free()
	view.ground_shadows.clear_cache()
	check.call(view.ground_shadows.cache.is_empty() and view.ground_shadows._page_cache.is_empty() and view.ground_shadows._batch_cache.is_empty() and view.ground_shadows._house_cache.is_empty() and view.ground_shadows._vertex_cache.is_empty(), "Clearing the shadow cache releases masks, pages, batches, houses and vertices")
	await view.rebuild(world.world_state)
	check.call(view.ground_shadows.batch_hits == 0 and view.ground_shadows.batch_misses > 0 and view.ground_shadows.misses > 0 and view.ground_shadows.hits == 0, "A cleared cache projects and rasterizes every tile again")
	var sync_masks := _shadow_masks(view)
	view.ground_shadows.clear_cache()
	# Not awaited: the loop below watches the background build.
	view.ground_shadows.build_later(view)
	while view.ground_shadows.pending: await tree.process_frame
	check.call(view.ground_shadows.batch_misses > 0 and view.ground_shadows._house_cache.has("rev") and _same_masks(sync_masks, _shadow_masks(view)), "A background build projects and draws on worker threads the same masks as a build in one go")
	await view.rebuild(world.world_state)
	check.call(view.ground_shadows.batch_misses == 0 and view.ground_shadows.misses == 0, "A later build reuses the projections and masks of the background build")
	# Both mask sets are built once and kept (review P2): the visible
	# set follows the phase, switches only restyle visibility.
	var day_tiles := view.ground_shadows.nodes.size()
	var day_visible := view.ground_shadows.nodes.filter(func(node): return node.visible)
	check.call(not day_visible.is_empty() and day_visible.all(func(node): return not node.get_meta("shadow_dusk")) and view.ground_shadows.cache.keys().any(func(key): return key[0]) and view.ground_shadows.cache.keys().any(func(key): return not key[0]), "A daytime build keeps both mask sets and shows only the daytime masks")
	var tiles_before_switch: int = view.ground_shadows.tiles_created
	world._set_evening(true)
	var switched := Time.get_ticks_usec()
	view.sync()
	check.call(view.ground_shadows.built_dusk and (Time.get_ticks_usec() - switched) / 1000.0 < 50.0, "Switching to the evening restyles the kept masks without blocking the frame")
	while view.ground_shadows.pending: await tree.process_frame
	var evening_visible := view.ground_shadows.nodes.filter(func(node): return node.visible)
	check.call(not evening_visible.is_empty() and evening_visible.all(func(node): return bool(node.get_meta("shadow_dusk"))) and view.ground_shadows.tiles_created == tiles_before_switch, "The evening switch shows the kept evening masks and creates no tiles")
	world._set_evening(false)
	view.sync()
	while view.ground_shadows.pending: await tree.process_frame
	check.call(view.ground_shadows.misses == 0 and view.ground_shadows.nodes.size() == day_tiles and view.ground_shadows.tiles_created == tiles_before_switch and view.ground_shadows.nodes.filter(func(node): return node.visible).all(func(node): return not node.get_meta("shadow_dusk")), "Switching back to the day reuses its kept masks")
	world._set_evening(true)
	view.sync()
	while view.ground_shadows.pending: await tree.process_frame
	world._set_weather("fog")
	view.sync()
	check.call(is_equal_approx(view.ground_shadows.nodes[0].material_override.get_shader_parameter("fog_density"), 0.025), "Fog fades the shadow without tinting the empty region rectangle")
	view.shadows_enabled = false
	view.ground_shadows.refresh(view)
	check.call(view.ground_shadows.nodes.all(func(node): return not node.visible), "The shadows setting hides ground masks too")
	var tiles := view.ground_shadows.cache.size()
	world.world_state.landscape_cells[Vector2i(30, 20)] = "field"
	await view.rebuild(world.world_state)
	check.call(view.ground_shadows.cache.size() < tiles and view.ground_shadows.shapes.size() < shapes and view.ground_shadows.hits > 0, "Removing isolated trees removes their shadow tiles and reuses the others")
	check.call(view.ground_shadows.batch_hits > 0 and view.ground_shadows.hits > 0, "A one-cell forest edit reuses the unchanged chunks and tiles")
	var trunk_style: int = view.options.trunk_style
	view.options.trunk_style = 0 if trunk_style != 0 else 1
	await view.rebuild(world.world_state)
	check.call(view.ground_shadows.batch_misses > 0 and view.ground_shadows.batch_hits > 0, "A trunk mesh change reprojects only the trunk batches")
	view.options.trunk_style = trunk_style
	await view.rebuild(world.world_state)
	var edges: float = View.GroundShadows.REGION
	var polygon := PackedVector2Array([Vector2(edges - 1.0, 1), Vector2(edges + 1.0, 1), Vector2(edges + 1.0, 3), Vector2(edges - 1.0, 3), Vector2(edges - 1.0, 1)])
	var a := View.GroundShadows.rasterize(Vector2i.ZERO, [polygon])
	var b := View.GroundShadows.rasterize(Vector2i(1, 0), [polygon])
	var overlap := View.GroundShadows.rasterize(Vector2i.ZERO, [polygon, polygon])
	check.call(a.get_data() == overlap.get_data(), "Overlapping shadows use maximum coverage rather than darkening twice")
	var seamless := true
	for y in View.GroundShadows.SIDE:
		seamless = seamless and a.get_pixel(View.GroundShadows.PIXELS + 1, y) == b.get_pixel(1, y) and a.get_pixel(View.GroundShadows.PIXELS, y) == b.get_pixel(0, y)
	check.call(seamless, "Adjacent region gutters sample the same shadow at the same world positions")
	# The railside cache key covers the railway and raised-rail inputs; any change to
	# them, the season or the style must invalidate the already generated batches.
	var rail_signature: Array = view.scenery._railside_signature()
	var track = view.scenery.geometry.tracks[0]
	var track_transform: Transform2D = track.transform
	track.transform.origin.x += 1.0
	check.call(view.scenery._railside_signature() != rail_signature, "A moved track invalidates the railside cache")
	track.transform = track_transform
	var WorldState := preload("res://scripts/world_state.gd")
	var bridge := WorldState.FeatureData.new()
	bridge.kind = "bridge"
	bridge.track_id = track.id
	bridge.offset = 10.0
	bridge.half_length = 5.0
	view.scenery.geometry.features.append(bridge)
	check.call(view.scenery._railside_signature() != rail_signature, "A bridge invalidates the railside cache")
	view.scenery.geometry.features.pop_back()
	var saved_season: String = view.scenery.geometry.season
	view.scenery.geometry.season = "winter"
	check.call(view.scenery._railside_signature() != rail_signature, "A season change invalidates the railside cache")
	view.scenery.geometry.season = saved_season
	var saved_railside_style: int = Railside.style
	Railside.style = 0
	check.call(view.scenery._railside_signature() != rail_signature, "A railside style change invalidates the cache")
	Railside.style = saved_railside_style
	var saved_details: bool = view.distance_details
	view.distance_details = not saved_details
	check.call(view.scenery._railside_signature() != rail_signature, "A distance-detail change invalidates the railside cache")
	view.distance_details = saved_details
	if view.scenery.geometry.tracks.size() > 1:
		var tracks = view.scenery.geometry.tracks
		var first_track = tracks[0]
		var second_track = tracks[1]
		tracks[0] = second_track
		tracks[1] = first_track
		check.call(view.scenery._railside_signature() != rail_signature, "The original track order is part of the railside cache key")
		tracks[0] = first_track
		tracks[1] = second_track
	var infrastructure_signature: Array = view.infrastructure.rail_signature()
	view.infrastructure.supports[-777] = [{"offset": 0.0, "height": 1.0}]
	check.call(view.infrastructure.rail_signature() != infrastructure_signature, "The infrastructure signature copies supports instead of aliasing them")
	check.call(view.scenery._railside_signature() != rail_signature, "An in-place support change invalidates the railside cache")
	view.infrastructure.supports.erase(-777)
	view.queue_free()
	await tree.process_frame
	var controller := preload("res://scripts/view3d/view_mode.gd").new(world)
	world.add_child(controller)
	world.view_mode = controller
	check.call(controller.view.model_lod_enabled and controller.frame_guard_enabled, "Ordinary game views enable shared models and their resolution guard on every platform")
	controller.view.painted_shadows = true
	controller.view.model_lod_enabled = true
	controller.set_mode(2, id)
	while controller.preparing: await tree.process_frame
	world.record_object_history = true
	world._set_season("winter")
	controller._process(0)
	check.call(controller.preparing and controller._notice.visible and controller.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED, "A season change keeps the old picture while painted scenery prepares in slices")
	while controller.preparing: await tree.process_frame
	check.call(controller.mode == 2 and controller.subject_id == id and controller.viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "Season preparation restores the selected cab and resumes rendering")
	check.call(not controller.view.build_phases.has("ground_shadows"), "The prepared picture is shown before its ground masks are drawn")
	while controller.view.ground_shadows.pending: await tree.process_frame
	check.call(not controller.view.ground_shadows.nodes.is_empty() and controller.view.ground_shadows.nodes.all(func(node): return is_instance_valid(node) and node.get_parent() == controller.view.static_root), "The ground masks fill in after the prepared picture")
	check.call(controller.view.model_lod.hlod_cache_hits == 0 and controller.view.model_lod.hlod_cache_misses > 0 and controller.view.scenery.railside_cache_hits == 0 and controller.view.scenery.railside_cache_misses > 0, "A season change invalidates the far canopy and railside caches")
	controller.view.painted_shadows = false
	controller.view.hybrid_shadows = true
	controller.view.landscape_shadow_range = 24.0
	controller.view.shadows_in_landscape = true
	await controller.view.rebuild(world.world_state)
	controller.set_mode(1)
	# The overview draws water layers 1 cm apart at up to 150 units. With the old 0.05 near
	# plane a 24-bit buffer resolves only ~27 mm there and the lake flickers while zooming.
	var near_landscape: float = controller.view.camera.near
	var layer_gap := INF
	for i in range(1, controller.view.options.water_layer_heights.size()):
		layer_gap = minf(layer_gap, controller.view.options.water_layer_heights[i] - controller.view.options.water_layer_heights[i - 1])
	var depth_step := 150.0 * 150.0 / (near_landscape * 16777216.0)
	check.call(near_landscape >= 0.25 and layer_gap >= 0.008 and depth_step < layer_gap * 0.5, "Overview depth precision keeps the 1 cm water layers apart at the farthest zoom (%.2f near, %.0f mm layers, %.1f mm depth step at 150)" % [near_landscape, layer_gap * 1000.0, depth_step * 1000.0])
	controller.set_shadows_enabled(true)
	var masks = controller.view.ground_shadows.nodes
	var visible_masks: Array = masks.filter(func(node): return node.visible)
	check.call(controller.view.sun.shadow_enabled and controller.view.sun.directional_shadow_max_distance == 24.0 and not visible_masks.is_empty(), "Hybrid overview combines near sun shadows with distant ground masks")
	if not visible_masks.is_empty():
		var fade: Vector2 = visible_masks[0].material_override.get_shader_parameter("depth_fade")
		check.call(fade.is_equal_approx(Vector2(24.0 * controller.view.sun.directional_shadow_fade_start, 24.0)), "Ground shadows fade in over the near shadow fade-out")
	controller.set_shadows_enabled(false)
	check.call(not controller.view.sun.shadow_enabled and masks.all(func(node): return not node.visible), "The shadow setting switches off both hybrid layers")
	controller.set_shadows_enabled(true)
	controller.set_mode(2, id)
	check.call(controller.view.camera.near <= 0.1, "Cab view keeps the close near plane for the vehicle body")
	check.call(controller.view.sun.shadow_enabled and controller.view.sun.directional_shadow_max_distance > 24.0 and masks.all(func(node): return not node.visible), "Cab view restores the full sun shadow range and hides the ground masks")
	controller.set_mode(0)
	await Support.dispose_world(tree, world, 0.1)


## The lean diagnostic variants of `experiments/view3d/landscape_cost.gd` that this test
## pins: the eight-sided cone and the top-only crop mesh. Kept here so the tests do not
## depend on `experiments/`; the experiment keeps its own copy.
static func _lean_cone_mesh(scenery) -> ArrayMesh:
	# Retain the eight-sided outline, side normals and painted height gradient.
	# A cone's straight sides don't need the original extra horizontal ring.
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.5
	cone.height = 1.0
	cone.radial_segments = 8
	cone.rings = 0
	var mesh: ArrayMesh = scenery._two_tone(cone, 0.84, 1.0)
	mesh.surface_set_material(0, scenery._mesh("cone").surface_get_material(0))
	return mesh


static func _crop_top(box: Mesh) -> ArrayMesh:
	# Keep the original top plane, position, normal, material and instance tint.
	# The sides of these thin crop segments are only meaningful from close up.
	var arrays := box.surface_get_arrays(0)
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var top := PackedInt32Array()
	for index in indices:
		if normals[index].y > 0.99: top.append(index)
	arrays[Mesh.ARRAY_INDEX] = top
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, box.surface_get_material(0))
	return mesh


## The generator behind the painted railside: nothing at style 0, never inside the bed, the
## same result every time and for a track moved elsewhere, nothing where the view says no, no
## flowers under snow and leaves instead of flowers in autumn, B richer than A.
static func _railside_checks(check: Callable) -> void:
	var previous: int = Railside.style
	var line := PackedVector2Array()
	for i in 61: line.append(Vector2(i * 10.0, sin(i * 0.2) * 40.0))
	var other := PackedVector2Array([Vector2(4000, 0), Vector2(5000, 0)])
	var open := func(_point: Vector2, _kind: int) -> bool: return true
	Railside.style = 0
	check.call(RailsideBuilder.build([line], "summer", open).is_empty(), "Railside style 0 adds nothing")
	Railside.style = 1
	var calm: Array = RailsideBuilder.build([line], "summer", open)
	Railside.style = 2
	var rich: Array = RailsideBuilder.build([line], "summer", open)
	var again: Array = RailsideBuilder.build([line], "summer", open)
	check.call(rich.size() == again.size() and rich[0][Railside.AT] == again[0][Railside.AT], "Railside placement is deterministic")
	check.call(rich.size() > calm.size() and calm.size() > 20, "Railside B is richer than A (%d vs %d items)" % [rich.size(), calm.size()])
	var inside := 0
	for item in rich:
		var nearest := INF
		for i in range(1, line.size()):
			nearest = minf(nearest, Geometry2D.get_closest_point_to_segment(item[Railside.AT], line[i - 1], line[i]).distance_to(item[Railside.AT]))
		if nearest < Railside.BED_HALF - 2.5: inside += 1
	check.call(inside == 0, "No railside decoration lies inside the gravel bed")
	var moved: Array = RailsideBuilder.build([line, other], "summer", open)
	var kept := 0
	for item in rich: kept += 1 if moved.any(func(x): return x[Railside.AT] == item[Railside.AT]) else 0
	check.call(kept == rich.size(), "Adding a distant track does not reshuffle an existing verge")
	var blocked: Array = RailsideBuilder.build([line], "summer", func(point: Vector2, _kind: int) -> bool: return point.x > 300.0)
	check.call(not blocked.is_empty() and blocked.all(func(x): return x[Railside.AT].x > 300.0), "Railside decorations stay out of what the view blocks")
	var snow: Array = RailsideBuilder.build([line], "winter", open)
	var autumn: Array = RailsideBuilder.build([line], "autumn", open)
	check.call(snow.all(func(x): return x[Railside.KIND] != Railside.FLOWER), "No flowers under snow")
	check.call(autumn.any(func(x): return x[Railside.KIND] == Railside.FLOWER and x[Railside.EXTRA] == 3.0) and autumn.all(func(x): return x[Railside.KIND] != Railside.FLOWER or x[Railside.EXTRA] == 3.0), "In autumn the flowers are fallen leaves")
	# B-lite: calmer than B in flowers and size, no stones, no flowers around a bend, and
	# flowers kept apart along the track.
	var straight := PackedVector2Array([Vector2(0, 0), Vector2(3000, 0)])
	var circle := PackedVector2Array()
	for i in 95: circle.append(Vector2(cos(i * TAU / 94.0), sin(i * TAU / 94.0)) * 60.0)
	Railside.style = 2
	var b_flowers: Array = RailsideBuilder.build([straight], "spring", open).filter(func(x): return x[Railside.KIND] == Railside.FLOWER)
	var b_bend: Array = RailsideBuilder.build([circle], "spring", open).filter(func(x): return x[Railside.KIND] == Railside.FLOWER)
	Railside.style = 3
	var lite: Array = RailsideBuilder.build([straight], "spring", open)
	var lite_flowers: Array = lite.filter(func(x): return x[Railside.KIND] == Railside.FLOWER)
	var lite_bend: Array = RailsideBuilder.build([circle], "spring", open).filter(func(x): return x[Railside.KIND] == Railside.FLOWER)
	check.call(lite_flowers.size() > 5 and lite_flowers.size() < b_flowers.size() * 0.7, "B-lite has clearly fewer flowers than B in spring (%d vs %d)" % [lite_flowers.size(), b_flowers.size()])
	check.call(b_bend.size() > 0 and lite_bend.is_empty(), "B-lite leaves flowers out of a tight bend (%d in B)" % b_bend.size())
	var gaps_ok := true
	for side in [-1.0, 1.0]:
		var offsets: Array = []
		for item in lite_flowers:
			if signf(item[Railside.AT].y) == side and not offsets.has(item[Railside.OFFSET]): offsets.append(item[Railside.OFFSET])
		offsets.sort()
		for k in range(1, offsets.size()): gaps_ok = gaps_ok and offsets[k] - offsets[k - 1] >= 39.9
	check.call(gaps_ok, "B-lite flowers form clusters of at most two, kept apart along the track")
	var biggest := 0.0
	for item in lite:
		if item[Railside.KIND] == Railside.PEBBLE: biggest = maxf(biggest, item[Railside.SIZE])
	check.call(biggest > 0.0 and biggest <= 2.4, "B-lite pebbles are small, no big stones (largest %.1f)" % biggest)
	# Where a track is raised or enters a tunnel (skipped arc-length ranges) nothing stands.
	var skipped: Array = RailsideBuilder.build([{"points": straight, "id": 7, "closed": false, "skips": [[500.0, 900.0]]}], "summer", open)
	check.call(not skipped.is_empty() and skipped.all(func(x): return x[Railside.OFFSET] < 500.0 or x[Railside.OFFSET] > 900.0), "Nothing stands along a skipped stretch (a bridge ramp or a tunnel)")
	# The shared geometry call: the same result whatever order the tracks come in, and nothing
	# beside a switch or a level crossing.
	var WorldState := preload("res://scripts/world_state.gd")
	var geometry := WorldState.Geometry.new()
	for k in 2:
		var record := WorldState.TrackData.new()
		record.id = 100 + k
		record.curve = Curve2D.new()
		record.curve.bake_interval = 4.0
		for i in 31: record.curve.add_point(Vector2(i * 20.0, k * 300.0 + sin(i * 0.4) * 25.0))
		geometry.tracks.append(record)
	var forward: Array = RailsideBuilder.build_for(geometry, "summer")
	geometry.tracks.reverse()
	var backward: Array = RailsideBuilder.build_for(geometry, "summer")
	check.call(forward.size() > 40 and forward.size() == backward.size() and forward[0][Railside.AT] == backward[0][Railside.AT] and forward[-1][Railside.AT] == backward[-1][Railside.AT], "The decorations do not depend on the order of the tracks (%d)" % forward.size())
	var junction := WorldState.SwitchData.new()
	junction.position = Vector2(300, 0)
	geometry.switches.append(junction)
	var near_switch: Array = RailsideBuilder.build_for(geometry, "summer").filter(func(x): return x[Railside.AT].distance_to(Vector2(300, 0)) < 58.0)
	check.call(near_switch.is_empty(), "Nothing stands beside a switch")
	Railside.style = previous
	# The cheaper railside flower and leaf: shared meshes, few triangles, front faces up and down.
	var scenery_script := preload("res://scripts/view3d/scenery.gd")
	for entry in [["blossom", scenery_script._blossom_mesh(), 20], ["leaf", scenery_script._leaf_mesh(), 4]]:
		var arrays: Array = entry[1].surface_get_arrays(0)
		var corners: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var face_normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var triangles: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var wound := true
		for t in range(0, triangles.size(), 3):
			var from_a := corners[triangles[t]]
			wound = wound and (corners[triangles[t + 1]] - from_a).cross(corners[triangles[t + 2]] - from_a).dot(face_normals[triangles[t]]) < 0.0
		check.call(wound and triangles.size() / 3 == entry[2], "Railside %s: %d triangles, every face wound as a front face along its normal" % [entry[0], triangles.size() / 3])


static func _lake_shores(check: Callable) -> void:
	var pond := PackedVector2Array([Vector2(0, 25), Vector2(76, 0), Vector2(118, 35), Vector2(101, 73), Vector2(8, 83)])
	var inlet := PackedVector2Array([Vector2(0, 0), Vector2(300, 0), Vector2(300, 190), Vector2(165, 190), Vector2(158, 75), Vector2(122, 75), Vector2(115, 190), Vector2(0, 190)])
	var narrow := PackedVector2Array([Vector2.ZERO, Vector2(100, 0), Vector2(100, 10), Vector2(0, 10)])
	for lake in [pond, inlet, narrow]:
		var original: PackedVector2Array = lake.duplicate()
		var baseline := View.Scenery.lake_profile(lake, 0)
		var first := View.Scenery.lake_profile(lake, 1)
		var second := View.Scenery.lake_profile(lake, 2)
		check.call(lake == original and baseline.water == original, "Lake smoothing leaves map and save coordinates intact")
		for profile in [first, second]:
			var water: PackedVector2Array = profile.water
			var area := View.Scenery.lake_area(original)
			check.call(absf(View.Scenery.lake_area(water) - area) <= 0.06 * area and not Geometry2D.triangulate_polygon(water).is_empty(), "Rounded lake is triangulable and keeps its area")
			var contained: Array[PackedVector2Array] = Geometry2D.intersect_polygons(profile.bank[0], water)
			check.call(contained.size() == 1 and absf(View.Scenery.lake_area(contained[0]) - View.Scenery.lake_area(water)) < 0.2, "The sandy bank covers the entire shallow water contour")
			check.call(profile.deep.size() == baseline.deep.size(), "Rounding preserves whether the lake has deep pools")
			for pool in profile.deep:
				contained = Geometry2D.intersect_polygons(water, pool)
				check.call(contained.size() == 1 and absf(View.Scenery.lake_area(contained[0]) - View.Scenery.lake_area(pool)) < 0.2, "Deep water stays inside the shallow water")
		if lake == pond:
			check.call(first.water.size() > lake.size() and second.water.size() > first.water.size(), "Both smoothing variants round ordinary pond corners")


## Cells a world-space silhouette contributes to, with the same rays and gutter
## expansion as GroundShadows, so a test can name a tile of one particular house.
static func _shadow_cells(points: PackedVector3Array, dusk: bool) -> Array:
	var rotation := Basis.from_euler(Vector3(deg_to_rad(-22 if dusk else -55), deg_to_rad(-35), 0))
	var ray := rotation * Vector3.FORWARD
	var projected := PackedVector2Array()
	for vertex in points:
		var at := vertex - ray * (vertex.y / ray.y)
		projected.append(Vector2(at.x, at.z))
	var polygon := Geometry2D.convex_hull(projected)
	var cells: Array = []
	if polygon.size() < 3: return cells
	var bounds := Rect2(polygon[0], Vector2.ZERO)
	for point in polygon: bounds = bounds.expand(point)
	bounds = bounds.grow(View.GroundShadows.REGION / View.GroundShadows.PIXELS)
	var low := Vector2i((bounds.position / View.GroundShadows.REGION).floor())
	var high := Vector2i((bounds.end / View.GroundShadows.REGION).floor())
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1): cells.append(Vector2i(x, y))
	return cells


static func _cache_key(view, dusk: bool, cell: Vector2i) -> Array:
	for key in view.ground_shadows.cache:
		if key[0] == dusk and key[1] == cell: return key
	return []


## Mask bytes of the current build keyed by (dusk, cell), for warm/cold comparisons.
static func _shadow_masks(view) -> Dictionary:
	var result := {}
	var side: int = View.GroundShadows.SIDE
	for node in view.ground_shadows.nodes:
		var dusk := bool(node.get_meta("shadow_dusk"))
		var image: Image = node.material_override.get_shader_parameter("mask").get_image()
		if image.is_compressed(): image.decompress()
		for entry in node.get_meta("shadow_tiles", []):
			var cell: Vector2i = entry[0]
			var col: int = entry[1]
			var row: int = entry[2]
			result[[dusk, cell]] = image.get_region(Rect2i(col * side, row * side, side, side)).get_data()
	return result


static func _same_masks(a: Dictionary, b: Dictionary) -> bool:
	if a.size() != b.size(): return false
	for key in a:
		if not b.has(key) or a[key] != b[key]: return false
	return true


## A view stub whose first yield clears the cache of the build it is feeding.
class ClearingView extends RefCounted:
	var scenery
	var static_root := Node3D.new()
	var source = null
	var shadows_enabled := true
	var hybrid_shadows := false
	var landscape_shadows_active := true
	var sun := DirectionalLight3D.new()
	var target
	var tree
	var armed := true
	var clear_after_tile := false
	var saw_tile := false

	func yield_if_due() -> void:
		if armed and (not clear_after_tile or target.nodes.size() > 0):
			armed = false
			saw_tile = target.nodes.size() > 0
			target.clear_cache()
		await tree.process_frame
