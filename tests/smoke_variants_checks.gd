extends RefCounted
## Kontroly experimentálních variant kouře z komínků (`SmokeVariants`): procedurální atlas,
## parametry variant A/B/C, recyklace pevného poolu ve 2D i 3D (včetně `model_lod_enabled = true`),
## orientace UV, večerní ztlumení, líná alokace, culling bounds a celoroční lokomotivní pára.

const Support := preload("res://tests/test_support.gd")
const Main := preload("res://scripts/main.gd")
const WorldView := preload("res://scripts/view3d/world_view.gd")
const ViewMode := preload("res://scripts/view3d/view_mode.gd")
const Smoke := preload("res://scripts/smoke.gd")
const SmokeVariants := preload("res://scripts/smoke_variants.gd")
const ChimneySmoke := preload("res://scripts/view3d/chimney_smoke.gd")
const PerfFixes := preload("res://experiments/view3d/perf_fixes.gd")


static func run(t) -> void:
	seed(42)
	t._check(SmokeVariants.current == "B" and not SmokeVariants.all_seasons, "SmokeVariants defaults to B with all_seasons off")
	_check_atlas(t)
	_check_params(t)

	t._world = await Support.fresh_world(t, t._world, false, false)
	var world = t._world
	world.set_calendar_month(12)
	world._set_season("winter")
	world._set_christmas(true)
	var cottage = preload("res://tests/christmas_checks.gd")._place_feature(world, Main.Toolbar.Action.COTTAGE, Vector2(640, 420))
	t._check(cottage != null, "Smoke variant test places a cottage")
	if cottage == null:
		SmokeVariants.set_current("B")
		return
	var person := Main.Cargo.new()
	person.character_kind = "person"
	world._cargo_layer.add_child(person)
	world._cargo.append(person)
	cottage.enter(person)

	await _check_2d_pool(t, world)
	await _check_3d_variants(t, world, cottage, person)
	await _check_locomotive_smoke(t)
	await _check_culled_gate(t)

	SmokeVariants.set_current("B")
	SmokeVariants.all_seasons = false
	PerfFixes.reset()
	t.root.canvas_cull_mask = ViewMode.ALL_LAYERS


static func _check_atlas(t) -> void:
	var atlas := SmokeVariants.atlas()
	t._check(atlas != null, "SmokeVariants creates a shared procedural atlas texture")
	var img := atlas.get_image()
	t._check(img.get_width() == SmokeVariants.COLUMNS * SmokeVariants.CELL and img.get_height() == SmokeVariants.ROWS * SmokeVariants.CELL, "Atlas dimensions match 3x2 grid of cells")
	for cell in SmokeVariants.SILHOUETTES:
		var rect := SmokeVariants.cell_rect(cell)
		var filled := 0
		var border_alpha := 0.0
		var top_lum := 0.0
		var top_count := 0
		var bottom_lum := 0.0
		var bottom_count := 0
		var min_x := 999
		var max_x := -1
		var min_y := 999
		var max_y := -1
		var cell_px := int(rect.size.x)
		for y in cell_px:
			for x in cell_px:
				var px := img.get_pixel(int(rect.position.x) + x, int(rect.position.y) + y)
				if x < 2 or x >= cell_px - 2 or y < 2 or y >= cell_px - 2:
					border_alpha = maxf(border_alpha, px.a)
				if px.a > 0.10:
					filled += 1
					min_x = mini(min_x, x)
					max_x = maxi(max_x, x)
					min_y = mini(min_y, y)
					max_y = maxi(max_y, y)
					var lum := (px.r + px.g + px.b) / 3.0
					if y < cell_px / 2:
						top_lum += lum
						top_count += 1
					else:
						bottom_lum += lum
						bottom_count += 1
		var span_w := float(max_x - min_x + 1) / float(cell_px)
		var span_h := float(max_y - min_y + 1) / float(cell_px)
		var coverage := float(filled) / float(cell_px * cell_px)
		t._check(span_w >= 0.65 and span_w <= 0.92 and span_h >= 0.58 and span_h <= 0.92 and coverage >= 0.25, "Atlas cell %d spans 65-92%% of cell (%.2fx%.2f, area %.2f)" % [cell, span_w, span_h, coverage])
		t._check(border_alpha <= 0.005, "Atlas cell %d keeps a clean transparent border (%.4f)" % [cell, border_alpha])
		t._check(top_count > 0 and bottom_count > 0 and (top_lum / top_count) > (bottom_lum / bottom_count), "Atlas cell %d is lit from above and warmer grey below" % cell)


static func _check_params(t) -> void:
	var b: Dictionary = SmokeVariants.PARAMS["B"]
	var c: Dictionary = SmokeVariants.PARAMS["C"]
	var a: Dictionary = SmokeVariants.PARAMS["A"]
	t._check(is_equal_approx(b.wind, 0.25) and is_equal_approx(b.irregular, 0.65) and is_equal_approx(b.count, 4.0) and is_equal_approx(b.growth, 2.5), "Variant B keeps 25% wind, 65% irregularity, ~4 clouds and 2.5x growth")
	t._check(b.birth_2d.x >= 13.0 and b.birth_2d.y <= 17.0 and b.birth_3d.x >= 0.20 and b.birth_3d.y <= 0.26, "Variant B uses toy-scale 2D/3D birth sizes")
	t._check(c.wind > b.wind and c.stretch >= 0.55 and c.stretch <= 0.70 and a.wind < b.wind, "Variants A and C are distinctly parameterised from B")
	t._check(is_equal_approx(SmokeVariants.growth_at(2.5, 0.0), 1.0) and is_equal_approx(SmokeVariants.growth_at(2.5, 1.0), 2.5), "growth_at ramps from 1x to growth")
	t._check(is_zero_approx(SmokeVariants.fade_at(0.0)) and SmokeVariants.fade_at(0.25) > 0.9 and is_zero_approx(SmokeVariants.fade_at(1.0)), "fade_at ramps smoothly in and out")
	SmokeVariants.set_current("B")
	var spawned := SmokeVariants.spawn()
	t._check(spawned.has("cell") and spawned.cell >= 0 and spawned.cell < SmokeVariants.SILHOUETTES, "spawn returns valid silhouette index")
	t._check(absf(spawned.angle) <= 0.5, "spawn keeps top-lit silhouette orientation upright-ish")
	t._check(SmokeVariants.locomotive_interval(0.0) >= 2.5 and SmokeVariants.locomotive_interval(150.0) < 0.5 and SmokeVariants.locomotive_interval(300.0) < SmokeVariants.locomotive_interval(150.0), "Locomotive puff interval shrinks smoothly from standing to 2x speed")
	var loco_idle := SmokeVariants.spawn_locomotive(0.0)
	var loco_fast := SmokeVariants.spawn_locomotive(225.0)
	t._check(loco_idle.birth_2d < loco_fast.birth_2d and loco_idle.alpha < loco_fast.alpha and loco_idle.loco and loco_fast.loco, "Standing locomotive emits smaller gentler puff than moving locomotive")
	SmokeVariants.set_current("B")


static func _check_2d_pool(t, world) -> void:
	var smoke = world._smoke
	SmokeVariants.set_current("B")
	smoke.clear()
	for _i in 80:
		smoke._process(0.1)
	t._check(smoke._clouds.size() == SmokeVariants.POOL, "2D smoke keeps a fixed pool of %d slots" % SmokeVariants.POOL)
	t._check(smoke._live_clouds >= 2 and smoke._live_clouds <= 7, "2D variant B sustains ~4 live clouds per chimney (%d)" % smoke._live_clouds)
	# Force-fill the whole pool, advance past max lifetime, and confirm slots recycle cleanly.
	smoke._clear_clouds()
	for _i in SmokeVariants.POOL + 12:
		smoke._add_cloud(Vector2(640, 420), SmokeVariants.spawn())
	t._check(smoke._live_clouds == SmokeVariants.POOL and smoke._clouds.size() == SmokeVariants.POOL, "2D pool saturates at POOL without growing")
	for _i in 60:
		smoke._advance_clouds(0.1)
	t._check(smoke._live_clouds == 0, "Expired 2D clouds release all pool slots")
	smoke._add_cloud(Vector2(640, 420), SmokeVariants.spawn())
	t._check(smoke._live_clouds == 1, "Released 2D pool slots are reused for new clouds")
	SmokeVariants.set_current("C")
	smoke._process(0.0)
	t._check(smoke._shown == "C" and smoke._live_clouds == 0, "2D smoke clears live pool immediately on variant switch")
	smoke.clear()


static func _check_3d_variants(t, world, cottage, person) -> void:
	t._check(not ChimneySmoke.CLOUD_SHADER.contains("1.0 - UV.y") and ChimneySmoke.CLOUD_SHADER.contains("UV = (cell_xy + UV) / grid"), "3D billboard shader keeps top-down UV orientation")
	t._check(ChimneySmoke.CLOUD_SHADER.contains("uniform vec3 tint"), "3D billboard shader supports evening tint")

	# Lazy billboard creation: starting in baseline never allocates cloud_node until a variant runs.
	SmokeVariants.set_current("baseline")
	var view := WorldView.new()
	view.model_lod_enabled = true
	world.add_child(view)
	await view.rebuild(world.world_state)
	view.sync()
	t._check(view.model_lod_enabled, "3D smoke variant check runs with model_lod_enabled = true")
	var smoke = view.chimney_smoke
	t._check(smoke.cloud_node == null, "3D billboard resources are not built while only baseline is active")
	for _i in 45: view.update_live(0.1, false)
	t._check(smoke.node != null and smoke.node.visible and smoke.cloud_node == null and smoke.alive() > 0, "3D baseline uses low-poly MultiMesh only")

	for variant in ["A", "B", "C"]:
		SmokeVariants.set_current(variant)
		view.update_live(0.0, false)
		t._check(smoke.alive() == 0 and smoke.in_range() == 0, "3D variant switch to %s clears previous pool at delta = 0" % variant)
		for _i in 60: view.update_live(0.1, false)
		t._check(not smoke.node.visible and smoke.cloud_node != null and smoke.cloud_node.visible, "3D variant %s shows billboard MultiMesh and hides low-poly mesh" % variant)
		t._check(smoke.cloud_node.multimesh.instance_count == SmokeVariants.POOL, "3D billboard MultiMesh has fixed POOL instance count")
		t._check(smoke.cloud_node.extra_cull_margin >= 2.0 and smoke.cloud_node.custom_aabb.has_volume(), "3D billboard MultiMesh defines culling AABB and margin")
		t._check(smoke.alive() >= 2 and smoke.alive() <= 7 and smoke.in_range() <= smoke.alive(), "3D variant %s maintains live puffs (%d, in_range=%d)" % [variant, smoke.alive(), smoke.in_range()])
		t._check(is_equal_approx(float(smoke._cloud_material.get_shader_parameter("stretch")), float(SmokeVariants.params().stretch)), "3D variant %s updates shader stretch uniform" % variant)

	# Pool saturation & recycling in 3D, plus pause and empty-house behaviour.
	smoke._clear_clouds()
	for _i in SmokeVariants.POOL + 8:
		smoke._spawn_cloud(Vector3(10, 2, 10))
	t._check(smoke.alive() == SmokeVariants.POOL and smoke._clouds.size() == SmokeVariants.POOL, "3D pool saturates at POOL without growing")
	for _i in 60: smoke._advance_clouds(0.1)
	t._check(smoke.alive() == 0, "Expired 3D clouds release all pool slots")
	smoke._spawn_cloud(Vector3(10, 2, 10))
	t._check(smoke.alive() == 1, "Released 3D pool slots are reused")

	# Evening tint dimming in 3D.
	world._set_evening(false)
	view.sync()
	var day_tint: Vector3 = smoke._cloud_material.get_shader_parameter("tint")
	world._set_evening(true)
	view.sync()
	var dusk_tint: Vector3 = smoke._cloud_material.get_shader_parameter("tint")
	t._check(day_tint.is_equal_approx(Vector3.ONE) and dusk_tint.x < 0.8 and dusk_tint.z < 0.9, "3D billboard shader dims softly in the evening")
	world._set_evening(false)
	view.sync()

	# Pause and emptying house.
	for _i in 30: view.update_live(0.1, false)
	var before_pause: int = smoke.alive()
	view.update_live(5.0, true)
	t._check(smoke.alive() == before_pause, "3D variant smoke freezes when simulation is paused")
	cottage.release_resident(false)
	view.update_live(0.05, false)
	t._check(smoke.alive() == 0 and not smoke.cloud_node.visible, "3D variant smoke stops at once when cottage empties")
	cottage.enter(person)
	view.queue_free()
	await t.process_frame


static func _check_locomotive_smoke(t) -> void:
	# Year-round locomotive steam in summer without Christmas mode: standing vs moving, tunnel & depot.
	t._world = await Support.fresh_world(t, t._world, false, false)
	var world = t._world
	world._set_season("summer")
	world._set_christmas(false)
	SmokeVariants.set_current("B")
	SmokeVariants.all_seasons = false

	var track := Main.Track.new()
	var curve := Curve2D.new()
	curve.add_point(Vector2(150, 380))
	curve.add_point(Vector2(1150, 380))
	track.use_curve(curve, false)
	world._track_layer.add_child(track)
	world._tracks.append(track)
	world._network.refresh()

	world._select_tool(world.Toolbar.Action.TRAIN)
	t._tap(Vector2(300, 380))
	var train = world._trains[0] if not world._trains.is_empty() else null
	t._check(train != null, "Locomotive smoke test places a train")
	if train == null: return
	train.set_process(false)

	var view := WorldView.new()
	view.model_lod_enabled = true
	world.add_child(view)
	await view.rebuild(world.world_state)
	view.sync()

	# 1. Standing locomotive emits gentle sparse puffs year-round in both 2D and 3D.
	train.set_stopped(true)
	world._smoke.clear()
	for _i in 65:
		world._smoke._process(0.1)
		view.update_live(0.1, false)
	var idle_2d: int = world._smoke._live_clouds
	var idle_3d: int = view.chimney_smoke.alive()
	t._check(idle_2d >= 1 and idle_2d <= 3, "Standing locomotive puffs gently in 2D summer (%d)" % idle_2d)
	t._check(idle_3d >= 1 and idle_3d <= 3 and view.chimney_smoke.cloud_node.visible, "Standing locomotive puffs gently in 3D summer (%d)" % idle_3d)

	# 2. Moving locomotive at 1x and 2x produces proportionally denser steam than standing.
	train.set_stopped(false)
	train.speed_scale = 2.0
	train._speed = 300.0
	world._smoke.clear()
	view.chimney_smoke._clear_clouds()
	for _i in 24:
		world._smoke._process(0.1)
		view.update_live(0.1, false)
	var fast_2d: int = world._smoke._live_clouds
	var fast_3d: int = view.chimney_smoke.alive()
	t._check(fast_2d > idle_2d and fast_2d >= 4, "Fast 2x locomotive emits denser steam in 2D (%d vs idle %d)" % [fast_2d, idle_2d])
	t._check(fast_3d > idle_3d and fast_3d >= 4, "Fast 2x locomotive emits denser steam in 3D (%d vs idle %d)" % [fast_3d, idle_3d])

	# 3. 3D cab proximity hides puffs directly in front of the cab eye.
	var loco_pos: Vector3 = view.models[train.cars[0].get_instance_id()].transform * Vector3(0.4, 1.31, 0.0)
	var cab_cam: Vector3 = view.models[train.cars[0].get_instance_id()].transform.origin + Vector3(0, 1.25, 0)
	view.chimney_smoke._clear_clouds()
	view.chimney_smoke._spawn_cloud(loco_pos, SmokeVariants.spawn_locomotive(150.0))
	view.chimney_smoke._advance_clouds(0.4)
	view.chimney_smoke._write_clouds(cab_cam)
	t._check(view.chimney_smoke.in_range() == 0, "Puffs right over own cab eye are suppressed so sightline stays clear")
	view.chimney_smoke._write_clouds(cab_cam + Vector3(0, 4.0, 4.0))
	t._check(view.chimney_smoke.in_range() == 1, "Same puff is visible from outside/overview camera")

	# 4. Depot suppresses locomotive steam in 2D and 3D.
	var depot = preload("res://tests/christmas_checks.gd")._place_feature(world, Main.Toolbar.Action.DEPOT, Vector2(1140, 380))
	t._check(depot != null, "Locomotive smoke test places a depot")
	if depot != null:
		train.enter_garage(depot)
		world._smoke.clear()
		view.chimney_smoke._clear_clouds()
		for _i in 40:
			world._smoke._process(0.1)
			view.update_live(0.1, false)
		t._check(world._smoke._live_clouds == 0 and view.chimney_smoke.alive() == 0, "Locomotive inside depot emits no steam in 2D or 3D")

	# 5. Tunnel suppresses locomotive steam in 2D and 3D.
	train.garage = null
	train.cars[0].visible = true
	train._head = 400.0
	train._place_cars()
	var tunnel = preload("res://tests/christmas_checks.gd")._place_feature(world, Main.Toolbar.Action.TUNNEL, Vector2(550, 380))
	t._check(tunnel != null and tunnel.covers(train.cars[0].to_global(Vector2(14, 0))), "Locomotive smoke test places a covering tunnel")
	world._smoke.clear()
	view.chimney_smoke._clear_clouds()
	for _i in 40:
		world._smoke._process(0.1)
		view.update_live(0.1, false)
	t._check(world._smoke._live_clouds == 0 and view.chimney_smoke.alive() == 0, "Locomotive inside tunnel emits no steam in 2D or 3D")

	view.queue_free()
	await t.process_frame


## VI-B2: the 2D smoke is skipped only while the 3D view culls its canvas. The
## gate must not fire without 3D, must stop spawning while culled and must rebuild
## the clouds of the currently active sources when the map returns.
static func _check_culled_gate(t) -> void:
	t._world = await Support.fresh_world(t, t._world, false, false)
	var world = t._world
	t.root.canvas_cull_mask = ViewMode.ALL_LAYERS
	world.set_calendar_month(12)
	world._set_season("winter")
	world._set_christmas(true)
	SmokeVariants.set_current("B")
	SmokeVariants.all_seasons = false
	PerfFixes.apply("O1+O2+B1A+B1B+B1C+B1D+K1DRAW+K1UPD+K1REBUILD")
	var cottage = preload("res://tests/christmas_checks.gd")._place_feature(world, Main.Toolbar.Action.COTTAGE, Vector2(640, 420))
	t._check(cottage != null, "Smoke gate test places a cottage")
	if cottage == null: return
	var first_person := Main.Cargo.new()
	first_person.character_kind = "person"
	cottage.add_child(first_person)
	first_person.position = cottage.door_local()
	first_person.play_slot = Main.Cargo.HOME
	first_person.home = cottage
	first_person.hide()
	world._cargo.append(first_person)
	var smoke = world._smoke
	smoke.clear()
	for _i in 40:
		smoke._process(0.1)
	t._check(smoke._live_clouds >= 1 and smoke.born_total >= 1, "2D smoke spawns without a 3D view (gate inactive)")

	# Culled (as in 3D): no spawning, no ageing and the node waits in the group.
	smoke.clear()
	var born_before: int = smoke.born_total
	t.root.canvas_cull_mask = ViewMode.OVERLAY_BIT
	for _i in 40:
		smoke._process(0.1)
	t._check(smoke._live_clouds == 0 and smoke.born_total == born_before, "Culled 2D smoke spawns nothing and keeps its pool clear")
	t._check(smoke.is_in_group(Smoke.CULLED_DRAWS), "Culled 2D smoke registers for the redraw after cull")

	# Return to 2D: the active Christmas chimneys are preheated at a random age.
	t.root.canvas_cull_mask = ViewMode.ALL_LAYERS
	smoke.redraw_after_cull()
	t._check(not smoke.is_in_group(Smoke.CULLED_DRAWS) and smoke._live_clouds >= 2, "Returning to 2D preheats the clouds of the smoking chimney")

	# A house added while culled is included; a house removed while culled is not.
	var second = preload("res://tests/christmas_checks.gd")._place_feature(world, Main.Toolbar.Action.COTTAGE, Vector2(860, 420))
	var second_person := Main.Cargo.new()
	second_person.character_kind = "person"
	world._cargo_layer.add_child(second_person)
	world._cargo.append(second_person)
	if second != null: second.enter(second_person)
	t.root.canvas_cull_mask = ViewMode.OVERLAY_BIT
	for _i in 10:
		smoke._process(0.1)
	t.root.canvas_cull_mask = ViewMode.ALL_LAYERS
	smoke.redraw_after_cull()
	t._check(smoke._live_clouds == 4, "Rebuild after cull preheats both inhabited houses (%d)" % smoke._live_clouds)
	t.root.canvas_cull_mask = ViewMode.OVERLAY_BIT
	cottage.release_resident(false)
	for _i in 5:
		smoke._process(0.1)
	t.root.canvas_cull_mask = ViewMode.ALL_LAYERS
	smoke.redraw_after_cull()
	t._check(smoke._live_clouds == 2, "Rebuild after cull drops the emptied house and keeps the other (%d)" % smoke._live_clouds)

	# Christmas off while culled: the return has no chimney source to preheat.
	world._set_christmas(false)
	t.root.canvas_cull_mask = ViewMode.OVERLAY_BIT
	for _i in 5:
		smoke._process(0.1)
	t.root.canvas_cull_mask = ViewMode.ALL_LAYERS
	smoke.redraw_after_cull()
	t._check(smoke._live_clouds == 0, "Return without Christmas preheats no chimney clouds")
	t._check(first_person != null and is_instance_valid(first_person), "The first resident still exists after the rebuild checks")

	# A new world starts with an empty smoke node and no culled registration.
	t._world = await Support.fresh_world(t, t._world, false, false)
	t._check(t._world._smoke._live_clouds == 0 and not t._world._smoke.is_in_group(Smoke.CULLED_DRAWS), "A replaced world starts with a clean smoke state")
