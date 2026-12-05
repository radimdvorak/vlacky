extends RefCounted
## Kontroly experimentálních variant kouře z komínků (`SmokeVariants`): procedurální atlas,
## parametry variant A/B/C, recyklace pevného poolu ve 2D i 3D (včetně `model_lod_enabled = true`),
## orientace UV a večerní ztlumení ve 3D shaderu.

const Support := preload("res://tests/test_support.gd")
const Main := preload("res://scripts/main.gd")
const WorldView := preload("res://scripts/view3d/world_view.gd")
const SmokeVariants := preload("res://scripts/smoke_variants.gd")
const ChimneySmoke := preload("res://scripts/view3d/chimney_smoke.gd")


static func run(t) -> void:
	t._check(SmokeVariants.current == "baseline" and not SmokeVariants.all_seasons, "SmokeVariants defaults to baseline with all_seasons off")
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
		SmokeVariants.set_current("baseline")
		return
	var person := Main.Cargo.new()
	person.character_kind = "person"
	world._cargo_layer.add_child(person)
	world._cargo.append(person)
	cottage.enter(person)

	await _check_2d_pool(t, world)
	await _check_3d_variants(t, world, cottage, person)

	SmokeVariants.set_current("baseline")
	SmokeVariants.all_seasons = false
	world._set_evening(false)
	world._set_christmas(false)
	world.set_calendar_month(0)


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
	SmokeVariants.set_current("baseline")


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
		smoke._add_cloud(Vector2(640, 420))
	t._check(smoke._live_clouds == SmokeVariants.POOL and smoke._clouds.size() == SmokeVariants.POOL, "2D pool saturates at POOL without growing")
	for _i in 60:
		smoke._advance_clouds(0.1)
	t._check(smoke._live_clouds == 0, "Expired 2D clouds release all pool slots")
	smoke._add_cloud(Vector2(640, 420))
	t._check(smoke._live_clouds == 1, "Released 2D pool slots are reused for new clouds")
	SmokeVariants.set_current("C")
	smoke._process(0.05)
	t._check(smoke._shown == "C", "2D smoke reacts to runtime variant switch")
	smoke.clear()


static func _check_3d_variants(t, world, cottage, person) -> void:
	t._check(not ChimneySmoke.CLOUD_SHADER.contains("1.0 - UV.y") and ChimneySmoke.CLOUD_SHADER.contains("UV = (cell_xy + UV) / grid"), "3D billboard shader keeps top-down UV orientation")
	t._check(ChimneySmoke.CLOUD_SHADER.contains("uniform vec3 tint"), "3D billboard shader supports evening tint")
	var view := WorldView.new()
	view.model_lod_enabled = true
	world.add_child(view)
	await view.rebuild(world.world_state)
	view.sync()
	t._check(view.model_lod_enabled, "3D smoke variant check runs with model_lod_enabled = true")
	var smoke = view.chimney_smoke
	SmokeVariants.set_current("baseline")
	for _i in 45: view.update_live(0.1, false)
	t._check(smoke.node.visible and not smoke.cloud_node.visible and smoke.alive() > 0, "3D baseline uses low-poly MultiMesh only")

	for variant in ["A", "B", "C"]:
		SmokeVariants.set_current(variant)
		view.update_live(0.05, false)
		t._check(smoke.alive() == 0, "3D variant switch to %s clears previous pools before refilling" % variant)
		for _i in 60: view.update_live(0.1, false)
		t._check(not smoke.node.visible and smoke.cloud_node.visible, "3D variant %s shows billboard MultiMesh and hides low-poly mesh" % variant)
		t._check(smoke.cloud_node.multimesh.instance_count == SmokeVariants.POOL, "3D billboard MultiMesh has fixed POOL instance count")
		t._check(smoke.alive() >= 2 and smoke.alive() <= 7, "3D variant %s maintains live puffs (%d)" % [variant, smoke.alive()])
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
