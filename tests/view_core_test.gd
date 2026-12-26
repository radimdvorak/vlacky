extends "res://tests/view_suite_base.gd"
## Základní 3D, synchronizace, přejezdy a scene pohledy.

const ViewMode := preload("res://scripts/view3d/view_mode.gd")
const WorldView := preload("res://scripts/view3d/world_view.gd")
const Scenery := preload("res://scripts/view3d/scenery.gd")
const Infrastructure := preload("res://scripts/view3d/infrastructure.gd")
const RenderOptions := preload("res://scripts/view3d/render_options.gd")
const Probe := preload("res://scripts/cpu_probe.gd")
const TrafficLights := preload("res://scripts/traffic_lights.gd")


func _run() -> void:
	_start_suite("View core")
	_group_begin("bridge_height_view_checks.run_quick")
	await preload("res://tests/bridge_height_view_checks.gd").run_quick(self)
	_group_end()
	_world = await TestSupport.fresh_world(self, _world)
	_record_suite_fixture()
	var Action = Main.Toolbar.Action
	var toolbar = _world._toolbar
	_check(toolbar._view_map.is_visible_in_tree() and toolbar._view_3d.is_visible_in_tree() and not toolbar._view_3d.selected and toolbar._view_map.selected and _world.view_mode == null, "2D and 3D buttons are ready; no 3D view exists before first use")
	_group_begin("_graphics_settings_checks")
	_graphics_settings_checks()
	_group_end()
	_group_begin("_shared_constant_checks")
	_shared_constant_checks()
	_group_end()
	_group_begin("road_surface_checks.run")
	preload("res://tests/road_surface_checks.gd").run(_check)
	_group_end()
	_group_begin("ballast_bed_checks.run")
	preload("res://tests/ballast_bed_checks.gd").run(self, _check)
	_group_end()
	_group_begin("rail_strip_checks.run")
	preload("res://tests/rail_strip_checks.gd").run(_check)
	_group_end()
	await _prepare_fixture_s2()
	toolbar = _world._toolbar
	_check(_world._trains.size() == 1, "Fixture places a train on the loop")
	_check(toolbar.cab_available, "Cab view becomes available with a vehicle")
	_group_begin("shadow_compatibility_checks.run")
	await preload("res://tests/shadow_compatibility_checks.gd").run(self, _world.world_state, _check)
	_group_end()
	await _extend_fixture_s2_to_s3()
	var view: ViewMode = _world.view_mode
	toolbar = _world._toolbar
	_check(_world._cars.size() == 2, "Cab fixture has a car and bus on a separate road")
	await _extend_fixture_s3_to_s4()
	_group_begin("_house_variant_checks")
	_house_variant_checks()
	_group_end()
	# Move the shared fixture to the state in front of the culled figure checks:
	# the seated rider is taken off the car (the car is freed afterwards), the
	# car and train are removed, the camera and tool match the 2D map view.
	var seated_car = null
	for candidate in _world._cars:
		if candidate.kind == "car": seated_car = candidate
	if seated_car != null:
		for seat in seated_car.seats:
			if seat.load_item != null:
				var rider = seat.load_item
				seat.load_item = null
				if rider.get_parent() != _world._cargo_layer:
					rider.get_parent().remove_child(rider)
					_world._cargo_layer.add_child(rider)
				rider.position = Vector2(400, 633)
		_world._cars.erase(seated_car)
		seated_car.queue_free()
	var train_to_remove = _world._trains[0]
	_world._trains.erase(train_to_remove)
	train_to_remove.queue_free()
	for i in 4: await process_frame
	toolbar.activate(Action.VIEW_MAP)
	for i in 600:
		await process_frame
		if not _world.in_3d(): break
	await process_frame
	_world._select_tool(Action.HAND)
	_world._camera.position = Vector2(-60, 25)
	_world._camera.zoom = Vector2.ONE * 1.2
	_world._camera.force_update_scroll()
	await process_frame
	toolbar = _world._toolbar
	_group_begin("_culled_figure_checks")
	await _culled_figure_checks(toolbar)
	_group_end()
	_group_begin("_season_auto_view_checks")
	await _season_auto_view_checks(toolbar)
	_group_end()
	_group_begin("_crossing_gate_checks")
	await _crossing_gate_checks()
	_group_end()
	await _prepare_fixture_s6()
	_group_begin("bus_terminal_view_checks.run")
	await preload("res://tests/bus_terminal_view_checks.gd").run(self)
	_group_end()
	_group_begin("garden_view_checks.run")
	await preload("res://tests/garden_view_checks.gd").run(self)
	_group_end()
	_group_begin("playground_view_checks.run")
	await preload("res://tests/playground_view_checks.gd").run(self)
	_group_end()
	_group_begin("boat_view_checks.run")
	await preload("res://tests/boat_view_checks.gd").run(self)
	_group_end()
	_group_begin("lamp_checks.view")
	await preload("res://tests/lamp_checks.gd").view(self, _check)
	_group_end()
	_group_begin("snowman_checks.view")
	await preload("res://tests/snowman_checks.gd").view(self, _check)
	_group_end()
	_group_begin("walkway_crossing_view_checks.run")
	await preload("res://tests/walkway_crossing_view_checks.gd").run(self)
	_group_end()
	_group_begin("christmas_view_checks.run")
	await preload("res://tests/christmas_view_checks.gd").run(self)
	_group_end()
	_group_begin("smoke_variants_checks.run")
	await preload("res://tests/smoke_variants_checks.gd").run(self)
	_group_end()
	_group_begin("_render_options_checks")
	await _render_options_checks()
	_group_end()
	_group_begin("_traffic_light_view_checks")
	await _traffic_light_view_checks()
	_group_end()
	_group_begin("_traffic_light_pedestrian_view_checks")
	await _traffic_light_pedestrian_view_checks()
	_group_end()
	_group_begin("_traffic_light_lod_checks")
	await _traffic_light_lod_checks()
	_group_end()
	_group_begin("_bridge_post_view_checks")
	await _bridge_post_view_checks()
	_group_end()
	_group_begin("_warehouse_view_checks")
	await _warehouse_view_checks()
	_group_end()
	_group_begin("_service_bay_view_checks")
	await _service_bay_view_checks()
	_group_end()
	_group_begin("_driving_feel_view_checks")
	await _driving_feel_view_checks()
	_group_end()
	_group_begin("_crate_wish_view_checks")
	await _crate_wish_view_checks()
	_group_end()
	await _finish()


func _graphics_settings_checks() -> void:
	var settings := Main.GraphicsSettings
	var directory := OS.get_environment("TEMP").path_join("vlacky-graphics-check-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(directory)
	var path := directory.path_join("graphics.cfg")
	_check(settings.load_shadows(path), "A missing graphics preference keeps shadows enabled")
	_check(settings.save_shadows(path, false) == OK and not settings.load_shadows(path), "Disabled shadows survive a settings reload independently of the world")
	_check(settings.save_shadows(path, true) == OK and settings.load_shadows(path), "Re-enabling shadows replaces the existing saved preference")
	var invalid := ConfigFile.new()
	invalid.set_value("graphics", "shadows_3d", "false")
	invalid.save(path)
	_check(settings.load_shadows(path), "Invalid graphics preference types keep the default")
	_check(settings.save_shadows(directory.path_join("missing/graphics.cfg"), false) != OK, "Settings report an unwritable destination")
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(directory)


## DeviceProfile keeps the decisions of the former per-file GPU rules; shared kind
## lists, icon keys and cloudy weather stay in sync with their users.

func _shared_constant_checks() -> void:
	var profile := preload("res://scripts/device_profile.gd")
	var details := WorldView.SurfaceDetails
	var shadows := preload("res://scripts/view3d/shadow_compatibility.gd")
	var adapters := ["PowerVR B-Series BXM-8-256", "PowerVR BXM-8-256", "IMG bxm 8 256", "Adreno (TM) 610", "Adreno 610", "adreno (tm) 610",
		"Adreno (TM) 620", "PowerVR Rogue GE8320", "Mali-G57", "", "NVIDIA GeForce RTX 3060", "AMD Radeon(TM) Graphics", "Intel(R) UHD Graphics 620"]
	var same := true
	for adapter in adapters:
		var compact: String = adapter.to_upper().replace("-", "").replace(" ", "")
		var plain: String = adapter.to_upper().replace("(TM)", "").replace("-", "").replace(" ", "")
		var factor := 1.25 if compact.contains("BXM8256") else 1.0
		var still := 1.25 if compact.contains("ADRENO(TM)610") else (1.5 if compact.contains("BXM8256") else 1.0)
		same = same and profile.normalize_gpu(adapter) == plain and ViewMode.android_factor(adapter) == factor and ViewMode.android_still_factor(adapter) == still
		for platform in ["Android", "Windows"]:
			same = same and details.weak(platform, adapter) == (platform == "Android" and not compact.contains("BXM8256"))
			same = same and details.painted_ground(platform, adapter) == (platform == "Android" and (plain == "ADRENO610" or plain.contains("BXM8256")))
			for renderer in ["gl_compatibility", "mobile"]:
				same = same and shadows.required(platform, renderer, adapter) == (platform == "Android" and renderer == "gl_compatibility" and compact.contains("BXM8256"))
	_check(same, "DeviceProfile keeps every former GPU decision for known, unknown and empty adapter names")
	_check(ViewMode.android_still_factor("Adreno (TM) 610") == 1.25 and ViewMode.android_still_factor("Adreno 610") == 1.0 and details.painted_ground("Android", "Adreno 610")
		and ViewMode.ANDROID_GPU_FACTORS == {"BXM8256": 1.25} and ViewMode.ANDROID_STILL_FACTORS == {"ADRENO(TM)610": 1.25, "BXM8256": 1.5},
		"The Adreno (TM) spelling keeps its still factor and the view keeps its public factor tables")
	var kinds := preload("res://scripts/feature_kinds.gd")
	_check(kinds.ROAD_BUILDINGS == ["parking", "fuel", "depot", "bus_stop", "bus_terminal", "warehouse"] and kinds.BUS_STOPS == ["bus_stop", "bus_terminal"]
		and kinds.LANDSCAPE_BUILDINGS == kinds.ROAD_BUILDINGS + ["playground", "garden"] and preload("res://scripts/road_sidewalks.gd").BUILDING_KINDS == kinds.ROAD_BUILDINGS,
		"Shared feature kind groups keep their members")
	var icons := preload("res://scripts/ui/icons.gd")
	var named := {}
	var icon_script: Script = load("res://scripts/ui/icons.gd")
	var constants: Dictionary = icon_script.get_script_constant_map()
	for key in constants:
		if constants[key] is String: named[constants[key]] = key
	var icons_match: bool = named.size() == icons.TEXTURES.size()
	for key in icons.TEXTURES: icons_match = icons_match and named.get(key, "") == key.to_upper()
	for key in Main.Toolbar.ICON_ACTIONS.values(): icons_match = icons_match and icons.TEXTURES.has(key)
	_check(icons_match, "Every icon constant names a texture, every texture has its constant and toolbar icons exist")
	var weather := preload("res://scripts/weather.gd")
	_check(weather.CLOUDY_KINDS == ["rain", "snow", "fog"] and not weather.is_cloudy("clear") and weather.is_cloudy("rain") and weather.is_cloudy("snow") and weather.is_cloudy("fog") and not weather.is_cloudy(""),
		"Rain, snow and fog count as cloudy weather, clear sky does not")

func _house_variant_checks() -> void:
	var HouseArt = load("res://scripts/house_art.gd")
	var seen := {}
	var stable := true
	for i in 40:
		var at := Vector2(i * 37.0, 400.0 - i * 11.0)
		var value: int = HouseArt.variant(at)
		seen[value] = true
		stable = stable and value == HouseArt.variant(at) and value >= 0 and value < HouseArt.PALETTES["cottage"].size()
	_check(stable and seen.size() >= 3, "House colour variants follow the position and spread over the palette")
	var identity := true
	for kind in HouseArt.KINDS:
		var shift: Dictionary = HouseArt.shift(kind, 0)
		identity = identity and is_equal_approx(shift.wall.r, 1.0) and is_equal_approx(shift.roof.b, 1.0)
		identity = identity and HouseArt.PALETTES[kind].size() == HouseArt.PALETTES["cottage"].size()
	_check(identity and HouseArt.colors("cottage", 0).roof == Color("bd7053"), "Variant 0 keeps the original house colours")
	_check(HouseArt.colors("cottage", 2).roof != HouseArt.colors("cottage", 0).roof and HouseArt.colors("farm", 5) == HouseArt.colors("farm", 1), "Other variants change the colours and indices wrap around")


## A small world with a rail bridge over a road bridge: enough for every input of
## Infrastructure.configure() to be changed and its heights checked.

func _culled_figure_checks(toolbar) -> void:
	var figure := Main.Cargo.new()
	figure.character_kind = "person"
	figure.person_color = Color("cf825b")
	figure.look = 2
	_world._cargo_layer.add_child(figure)
	figure.position = Vector2(-60, 25)
	_world._cargo.append(figure)
	for i in 2: await process_frame
	_check(figure._drawn_look == 2 and figure._drawn_color == Color("cf825b"), "A figure is drawn in the 2D map")
	toolbar.activate(Main.Toolbar.Action.VIEW_3D)
	await _settle()
	Probe.reset()
	Probe.enabled = true
	figure.look = 6
	figure.person_color = Color("3f6f8a")
	figure.wave()
	for i in 4: await process_frame
	var calls: int = Probe.snapshot().probes.get("cargo.draw_character", {}).get("calls", 0)
	_check(_world.in_3d() and calls == 0 and figure._drawn_look == 2 and figure.is_in_group(Main.Cargo.CULLED_FIGURES), "In 3D no 2D figure is drawn, even after a look change or a wave")
	toolbar.activate(Main.Toolbar.Action.VIEW_MAP)
	await process_frame
	calls = Probe.snapshot().probes.get("cargo.draw_character", {}).get("calls", 0)
	Probe.enabled = false
	_check(calls >= 1 and figure._drawn_look == 6 and figure._drawn_color == Color("3f6f8a") and not figure.is_in_group(Main.Cargo.CULLED_FIGURES), "Back in 2D the figure draws its current look and colour at once")
	# Christmas, undo and a new figure while in 3D: each must reach the figure (it is
	# skipped and remembered) and the map must show the current state afterwards.
	var season: String = _world._season
	var month: int = _world.world_state.calendar_month
	var recording: bool = _world.record_object_history
	_world.record_object_history = true
	_world._set_season("winter")
	_world.set_calendar_month(12)
	_world._set_christmas(false)
	for i in 2: await process_frame
	_check(not figure._drawn_christmas, "The figure is drawn without the Christmas cap before 3D")
	await _enter_prepared_3d(toolbar)
	figure.remove_from_group(Main.Cargo.CULLED_FIGURES)
	_world._set_christmas(true)
	for i in 2: await process_frame
	var reached := figure.is_in_group(Main.Cargo.CULLED_FIGURES)
	await _leave_to_map(toolbar)
	_check(_world.christmas_active() and reached and figure._drawn_christmas, "Christmas switched on in 3D reaches the figure and the map shows its cap (reached %s, active %s, drawn %s, 3d %s, preparing %s)" % [reached, _world.christmas_active(), figure._drawn_christmas, _world.in_3d(), _world.view_mode.preparing])
	await _enter_prepared_3d(toolbar)
	figure.remove_from_group(Main.Cargo.CULLED_FIGURES)
	_world._undo_last_track()
	for i in 2: await process_frame
	reached = figure.is_in_group(Main.Cargo.CULLED_FIGURES)
	var late := Main.Cargo.new()
	late.character_kind = "person"
	late.person_color = Color("7aa35c")
	late.look = 9
	_world._cargo_layer.add_child(late)
	late.position = Vector2(-20, 25)
	_world._cargo.append(late)
	for i in 2: await process_frame
	var late_skipped: bool = late._drawn_look == -1 and late.is_in_group(Main.Cargo.CULLED_FIGURES)
	await _leave_to_map(toolbar)
	_check(not _world.christmas_active() and reached and not figure._drawn_christmas, "Undo in 3D reaches the figure and the map shows it without the cap (reached %s, active %s, drawn %s, valid %s)" % [reached, _world.christmas_active(), figure._drawn_christmas, is_instance_valid(figure)])
	_check(late_skipped and late._drawn_look == 9 and late._drawn_color == Color("7aa35c"), "A figure added in 3D is drawn on the map once it returns (skipped %s, look %d, colour %s)" % [late_skipped, late._drawn_look, late._drawn_color])
	# Redo the undo while in 3D: the restored state must reach the map once it returns.
	await _enter_prepared_3d(toolbar)
	figure.remove_from_group(Main.Cargo.CULLED_FIGURES)
	_world._redo_last_action()
	for i in 2: await process_frame
	var redone := figure.is_in_group(Main.Cargo.CULLED_FIGURES)
	await _leave_to_map(toolbar)
	await process_frame
	_check(redone and _world.christmas_active() and figure._drawn_christmas, "Redo in 3D reaches the figure and the map shows its cap again (reached %s, active %s, drawn %s)" % [redone, _world.christmas_active(), figure._drawn_christmas])
	# Undo and redo on the map are drawn immediately, without a 3D round trip.
	_world._undo_last_track()
	for i in 2: await process_frame
	var undone_map := not figure._drawn_christmas
	_world._redo_last_action()
	for i in 2: await process_frame
	_check(undone_map and figure._drawn_christmas, "Undo and redo on the map redraw the figure at once (undone %s, redone %s)" % [undone_map, figure._drawn_christmas])
	# Five 2D/3D cycles: every look, colour and cap changed during 3D is drawn once
	# the map returns, and the culled figure keeps its previous drawing meanwhile.
	_world._set_christmas(false)
	for i in 2: await process_frame
	_check(not figure._drawn_christmas, "Christmas switched off on the map removes the cap at once")
	var colours := [Color("3f6f8a"), Color("a45c3c"), Color("6b8e4e"), Color("8e5ea2"), Color("2f7f8f")]
	var wanted_looks := [1, 4, 7, 10, 13]
	for cycle in 5:
		await _enter_prepared_3d(toolbar)
		figure.remove_from_group(Main.Cargo.CULLED_FIGURES)
		figure.look = wanted_looks[cycle]
		figure.person_color = colours[cycle]
		if cycle % 2 == 1: _world._set_christmas(not _world.christmas_active())
		figure.queue_redraw()
		for i in 2: await process_frame
		var skipped: bool = figure.is_in_group(Main.Cargo.CULLED_FIGURES) and figure._drawn_look != wanted_looks[cycle]
		await _leave_to_map(toolbar)
		await process_frame
		_check(skipped and figure._drawn_look == wanted_looks[cycle] and figure._drawn_color == colours[cycle] and figure._drawn_christmas == _world.christmas_active(),
			"2D/3D cycle %d draws the look, colour and cap changed during 3D (skipped %s, look %d/%d, colour %s, cap %s/%s)" % [cycle + 1, skipped, figure._drawn_look, wanted_looks[cycle], figure._drawn_color, figure._drawn_christmas, _world.christmas_active()])
	_world.record_object_history = recording
	_world._set_christmas(false)
	_world.set_calendar_month(month)
	_world._set_season(season)
	for node in [figure, late]:
		_world._cargo.erase(node)
		node.queue_free()
	await process_frame


## II-C day clock in the live Main: manual anchors follow the Sun
## events, automatic mode traverses a whole day in order without
## flicker or shadow-set thrash, auto<->manual switches do not jump,
## pause/speed/season_auto compose, the clock flows in 2D and 3D, polar
## latitudes stay finite and CLI overrides parse session-only.

func _season_auto_view_checks(toolbar) -> void:
	var saved_season: String = _world._season
	_world._set_season("spring")
	_world._set_season_auto(true)
	await _enter_prepared_3d(toolbar)
	var view = _world.view_mode.view
	_check(_world.in_3d() and view.season == "spring" and not view.needs_build(_world.world_state), "3D starts built in the running season")
	_world._season_auto_remaining = 30.0
	_world.advance_season_cycle(29.5)
	_check(_world._season == "spring" and not view.needs_build(_world.world_state), "Counting down alone does not rebuild the 3D world")
	await _leave_to_map(toolbar)
	_check(_world._season == "spring" and _world._season_auto and _world._season_auto_remaining > 0.0 and _world._season_auto_remaining < 1.0, "Returning to the map keeps the countdown where it was")
	await _enter_prepared_3d(toolbar)
	_check(_world._season == "spring" and _world._season_auto_remaining > 0.0 and _world._season_auto_remaining < 1.0 and view.season == "spring", "Re-entering 3D neither resets nor hurries the countdown")
	_world._season_auto_remaining = 0.5
	_world.advance_season_cycle(0.5)
	for i in 600:
		if view.season == "summer" and not view.needs_build(_world.world_state): break
		await process_frame
	_check(_world._season == "summer" and view.season == "summer" and not view.needs_build(_world.world_state), "Crossing into summer rebuilds the showing 3D world in summer")
	await _leave_to_map(toolbar)
	_world._set_season(saved_season)


## Switches to 3D and waits until a rebuild (e.g. after a season change) has finished,
## so a later map request is not left pending behind the preparation.

func _crossing_gate_checks() -> void:
	_world = await TestSupport.fresh_world(self, _world)
	var center := Vector2(640, 360)
	var rail := Vector2.from_angle(0.63)
	var track := Main.Track.new()
	track.add_point(center - rail * 500)
	track.add_point(center + rail * 500)
	track.finalize()
	_world._track_layer.add_child(track)
	_world._tracks.append(track)
	_world._network.refresh()
	var roads: Array[PackedVector2Array] = []
	for i in 2:
		var at := center + rail * (i * 400 - 200)
		var axis := rail.rotated(0.5 if i == 0 else -0.8)
		roads.append(PackedVector2Array([at - axis * 200, at + axis * 200]))
	_world._roads.replace(roads)
	for crossing in _world._roads.crossings:
		crossing.feature.set_process(false)
		crossing.feature.barrier = 1
	_world._toolbar.activate(Main.Toolbar.Action.VIEW_3D)
	await _settle()
	var view = _world.view_mode.view
	_check(view.infrastructure.gates.size() == 2, "3D fixture builds both oblique crossings")
	for crossing in _world._roads.crossings:
		var feature = crossing.feature
		var pivots: Array = view.infrastructure.gates[feature.get_instance_id()]
		for i in 2:
			var pivot: Node3D = pivots[i]
			var side := -1 if i == 0 else 1
			var post: Vector2 = feature.to_global(feature.crossing_post(side))
			var tip: Vector2 = feature.to_global(feature.crossing_post(side) + feature.barrier_arm(side))
			var rendered_tip := pivot.to_global(Vector3(1.24, 0, 0))
			_check(pivot.global_position.distance_to(view.point(post) + Vector3.UP * 0.54) < 0.001
				and rendered_tip.distance_to(view.point(tip) + Vector3.UP * 0.54) < 0.001,
				"3D gate posts and full-length closed arms match the rail-parallel 2D geometry")
		feature.barrier = 0
		view.infrastructure.sync_gates()
		_check(pivots.all(func(pivot): return pivot.global_basis.x.normalized().y > 0.99), "Both oblique 3D gates rise vertically")
		for i in 3: view.infrastructure.sync_gates()
		# An unchanged input must not rewrite the arm. Nudge both arms off the
		# vertical and sync idle: a gate that wrote every frame would snap them
		# back to PI/2, a cached gate leaves the nudged transform alone.
		for pivot in pivots: pivot.rotation.z = 0.3
		view.infrastructure.sync_gates()
		_check(pivots.all(func(p): return is_equal_approx(p.rotation.z, 0.3)), "Idle syncs leave an unchanged open gate unwritten")
		feature.barrier = 1
		view.infrastructure.sync_gates()
		_check(pivots.all(func(pivot): return absf(pivot.global_basis.x.normalized().y) < 0.01), "A closed gate after idle syncs still lowers its arm")
		feature.barrier = 1
	view.infrastructure.sync_gates()
	# A rebuild while a barrier is open bakes that non-zero arm angle into the
	# freshly created pivots, before any live sync runs.
	for crossing in _world._roads.crossings:
		crossing.feature.barrier = 0
	var gate_builds: int = view.geometry_builds
	await view.rebuild(_world.world_state)
	_check(view.geometry_builds > gate_builds, "An open barrier rebuilds the 3D world")
	for crossing in _world._roads.crossings:
		var feature = crossing.feature
		var rebuilt: Array = view.infrastructure.gates[feature.get_instance_id()]
		_check(rebuilt.size() == 2 and rebuilt.all(func(p): return p.global_basis.x.normalized().y > 0.99),
			"A rebuild with an open gate creates arms already raised")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--gate-screenshot="):
			_world._return_to_railway()
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(arg.trim_prefix("--gate-screenshot="))


## Parity oracle for _refresh_wish_crowding(): the original O(N^2) algorithm
## (86/108 hysteresis, first-cargo component owners, first-nearest wins)
## recomputed from a snapshot here in the test. Production must match it
## field for field over the whole _cargo list, for two consecutive passes.

func _render_options_checks() -> void:
	# Profile parity: real gameplay vs. legacy diagnostic "tablet" and other diagnostic profiles.
	var gp := RenderOptions.gameplay()
	var empty_gp := RenderOptions.from_profile("")
	var named_gp := RenderOptions.from_profile(RenderOptions.PROFILE_GAMEPLAY)
	_check(gp.is_gameplay() and empty_gp.is_gameplay() and named_gp.is_gameplay()
		and gp.profile == RenderOptions.PROFILE_GAMEPLAY
		and gp.uses_model_lod() and empty_gp.uses_model_lod() and named_gp.uses_model_lod()
		and gp.allows_shadows() and is_zero_approx(gp.scale_cap()) and gp.msaa_override() == -1
		and gp.uses_compact_shadows("Android") and not gp.uses_compact_shadows("Windows")
		and gp.uses_painted_ground("Android", "Adreno (TM) 610")
		and gp.uses_painted_ground("Android", "PowerVR B-Series BXM-8-256")
		and not gp.uses_painted_ground("Windows", "Adreno (TM) 610"),
		"RenderOptions.gameplay() and from_profile('')/('gameplay') enable real gameplay LOD, Android compact shadows and measured painted ground masks")

	var tablet := RenderOptions.diagnostic(RenderOptions.PROFILE_LEGACY_TABLET)
	var tablet_from := RenderOptions.from_profile("tablet")
	_check(not tablet.is_gameplay() and not tablet_from.is_gameplay()
		and tablet.profile == RenderOptions.PROFILE_LEGACY_TABLET
		and not tablet.uses_model_lod() and not tablet_from.uses_model_lod()
		and not tablet.uses_painted_ground("Android", "Adreno (TM) 610")
		and tablet.uses_compact_shadows("Windows") and tablet.uses_compact_shadows("Android")
		and tablet.allows_shadows() and is_zero_approx(tablet.scale_cap()) and tablet.msaa_override() == -1,
		"Historical diagnostic 'tablet' profile preserves no-LOD, no-painted-ground and forced compact shadows distinct from gameplay")

	var orig := RenderOptions.diagnostic("original")
	_check(not orig.is_gameplay() and not orig.uses_model_lod()
		and not orig.uses_painted_ground("Android", "Adreno (TM) 610")
		and not orig.uses_compact_shadows("Android")
		and orig.allows_shadows() and is_zero_approx(orig.scale_cap()) and orig.msaa_override() == Viewport.MSAA_2X,
		"Diagnostic 'original' profile keeps 2x MSAA, shadows and no ModelLOD")

	var no_msaa := RenderOptions.diagnostic("no_msaa")
	var no_shadows := RenderOptions.diagnostic("no_shadows")
	var balanced := RenderOptions.diagnostic("balanced")
	_check(not no_msaa.is_gameplay() and no_msaa.allows_shadows() and is_zero_approx(no_msaa.scale_cap()) and no_msaa.msaa_override() == Viewport.MSAA_DISABLED
		and not no_shadows.is_gameplay() and not no_shadows.allows_shadows() and is_zero_approx(no_shadows.scale_cap()) and no_shadows.msaa_override() == Viewport.MSAA_DISABLED
		and not balanced.is_gameplay() and not balanced.allows_shadows() and is_equal_approx(balanced.scale_cap(), 0.5) and balanced.msaa_override() == Viewport.MSAA_DISABLED,
		"Diagnostic profiles no_msaa, no_shadows and balanced preserve their shadow, MSAA and scale-cap policies")

	# Two WorldView instances (created before and after mutating view_a) stay isolated.
	_world = await TestSupport.fresh_world(self, _world, false, true)
	var track := Main.Track.new()
	track.add_point(Vector2(200, 360))
	track.add_point(Vector2(900, 360))
	track.finalize()
	_world._track_layer.add_child(track)
	_world._tracks.append(track)
	_world._network.refresh()
	_world._roads.replace([PackedVector2Array([Vector2(200, 520), Vector2(900, 520)])])
	for x in range(10, 14):
		for y in range(4, 8):
			_world.world_state.landscape_cells[Vector2i(x, y)] = "forest"
	_world.set_calendar_month(12)
	_world._set_season("winter")
	_world._set_christmas(true)
	_world._select_tool(Main.Toolbar.Action.STATION)
	_world._begin_station_placement(Vector2(500, 360))
	_world._finish_station_placement()

	var view_b_before := WorldView.new()
	var view_a := WorldView.new()
	view_a.options.trunk_style = 0
	view_a.options.far_thin = 0.0
	view_a.options.road_style = 2
	view_a.options.gravel_style = 0
	view_a.options.meadow_style = 0
	view_a.options.silhouette = 0.0
	view_a.options.water_layer_heights[2] = 0.05
	var view_b_after := WorldView.new()

	for candidate in [view_b_before, view_b_after]:
		_check(candidate.options.trunk_style == RenderOptions.DEFAULT_TRUNK_STYLE
			and is_equal_approx(candidate.options.far_thin, RenderOptions.DEFAULT_FAR_THIN)
			and candidate.options.road_style == RenderOptions.DEFAULT_ROAD_STYLE
			and candidate.options.gravel_style == RenderOptions.DEFAULT_GRAVEL_STYLE
			and candidate.options.meadow_style == RenderOptions.DEFAULT_MEADOW_STYLE
			and is_equal_approx(candidate.options.silhouette, RenderOptions.DEFAULT_SILHOUETTE)
			and candidate.options.water_layer_heights == RenderOptions.DEFAULT_WATER_LAYER_HEIGHTS,
			"Mutating view_a.options leaves WorldView instances created before and after untouched")

	view_a.model_lod_enabled = true
	view_b_after.model_lod_enabled = true
	_world.add_child(view_a)
	_world.add_child(view_b_after)
	_world._set_evening(false)
	await view_b_after.rebuild(_world.world_state)
	view_b_after.sync()
	_world._set_evening(true)
	await view_a.rebuild(_world.world_state)
	view_a.sync()

	var width_a: float = view_a.model_lod.mesh("tree", Color.WHITE, 2).mesh.get_aabb().size.x
	var width_b: float = view_b_after.model_lod.mesh("tree", Color.WHITE, 2).mesh.get_aabb().size.x
	_check(view_a._ballast_style == 0 and view_b_after._ballast_style == 1
		and view_a.scenery._meshes.has("flatdisc") and not view_a.scenery._meshes.has("wash2")
		and view_b_after.scenery._meshes.has("wash2")
		and width_b > width_a + 0.1,
		"Two WorldView instances build isolated ballast materials, meadow meshes and LOD tree silhouettes")
	_check(not view_a.needs_build(_world.world_state) and not view_b_after.needs_build(_world.world_state),
		"Both isolated views match their built signatures")
	view_a.options.road_style = 0
	_check(view_a.needs_build(_world.world_state) and not view_b_after.needs_build(_world.world_state),
		"Changing view_a.options invalidates only view_a's rebuild signature")

	# A replaced options object is picked up at the next build; Scenery's typed
	# `_opts` cache must never keep the previous view.options.
	view_a.options = RenderOptions.gameplay()
	view_a.options.meadow_style = 1
	await view_a.rebuild(_world.world_state)
	view_a.sync()
	_check(view_a.scenery._meshes.has("wash1") and not view_a.scenery._meshes.has("wash2")
		and view_b_after.scenery._meshes.has("wash2") and not view_b_after.scenery._meshes.has("wash1"),
		"A replaced view.options is refreshed by the next build and stays isolated")

	var christmas_checks := preload("res://tests/christmas_view_checks.gd")
	var emit_a: Array = christmas_checks._emission(christmas_checks._decor(view_a))
	var emit_b: Array = christmas_checks._emission(christmas_checks._decor(view_b_after))
	_check(not emit_a.is_empty() and emit_a.any(func(v): return v > 0.0)
		and not emit_b.is_empty() and emit_b.all(func(v): return is_zero_approx(v)),
		"Evening Christmas lights stay isolated per WorldView without static _evening leakage")

	# ViewMode isolation: gameplay vs. diagnostic "tablet" controller instances.
	var mode_a := ViewMode.new(_world)
	mode_a.render_profile = "tablet"
	var mode_b := ViewMode.new(_world)
	mode_b.render_profile = ""
	_world.add_child(mode_a)
	_world.add_child(mode_b)
	_check(mode_a.render_profile == "tablet" and mode_b.render_profile == ""
		and not mode_a.view.model_lod_enabled and mode_b.view.model_lod_enabled
		and mode_a.view.compact_shadows
		and mode_a.view.options != mode_b.view.options,
		"Two ViewMode controllers maintain isolated RenderOptions and profile policies")
	mode_a.view.options.trunk_style = 0
	mode_a.view.options.water_layer_heights[2] = 0.09
	_check(mode_b.view.options.trunk_style == RenderOptions.DEFAULT_TRUNK_STYLE and is_equal_approx(mode_b.view.options.water_layer_heights[2], 0.019),
		"Mutating one ViewMode's view.options does not affect another ViewMode")

	_world._set_evening(false)
	_world._set_christmas(false)
	_world.set_calendar_month(0)
	_world.add_child(view_b_before)
	mode_a.queue_free()
	mode_b.queue_free()
	view_a.queue_free()
	view_b_after.queue_free()
	view_b_before.queue_free()
	await process_frame


## Stage C: 3D traffic lights on an isolated view over a signalized
## crossroads. Static LOD batches, four seasons, live lens counts per aspect
## (manual publishes and a stepped controller cycle) and signature stability.
## The shared fixture roads and season are restored afterwards.
func _traffic_light_view_checks() -> void:
	var state = _world.world_state
	var saved_paths: Array = _world._roads.paths.duplicate(true)
	var saved_season: String = state.season
	var center := Vector2(640, 360)
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([center + Vector2(-500, 0), center + Vector2(500, 0)]), PackedVector2Array([center + Vector2(0, -250), center + Vector2(0, 250)])])
	var node := TrafficLights.junction_at(_world._roads.network, center, 24.0)
	var placed: Dictionary = _world._roads.apply_traffic_light(node)
	_world._traffic.adopt_network()
	_check(placed.changed and _world._roads.signal_nodes.has(node) and state.traffic_light_marks.size() == 4, "Signalized crossroads derives four 3D signal marks")
	var view := WorldView.new()
	view.model_lod_enabled = true
	_world.add_child(view)
	await view.rebuild(state)
	view.sync()
	var lods: Array = []
	var lens_nodes: Array = []
	for instance in view.static_root.find_children("*", "MultiMeshInstance3D", true, false):
		if instance.has_meta("traffic_lights_lod"): lods.append(int(instance.get_meta("traffic_lights_lod")))
		if instance.has_meta("traffic_lights_lens"): lens_nodes.append(instance)
	var lens_meshes: Array = view._traffic_light_rig.get("meshes", [])
	_check(0 in lods and 1 in lods and lens_nodes.size() == 3 and lens_meshes.size() == 3 and lens_meshes.all(func(m): return m.instance_count == 4 and m.visible_instance_count >= 0),
		"Signalized junction builds LOD 0 and LOD 1 static batches plus three shared lens batches")
	_check(view.find_children("*", "OmniLight3D", true, false).is_empty() and view.find_children("*", "SpotLight3D", true, false).is_empty(),
		"Traffic light lenses add no dynamic light nodes")
	var winter_vertices := -1
	var summer_vertices := -1
	for season in ["spring", "summer", "autumn", "winter"]:
		_world._set_season(season)
		await view.rebuild(state)
		view.sync()
		var mesh_key := "vehicle/0/%s" % (season == "winter")
		if view._traffic_light_meshes.has(mesh_key):
			var vertices := _tl_mesh_vertices(view._traffic_light_meshes[mesh_key])
			if season == "winter": winter_vertices = vertices
			else: summer_vertices = vertices
	_check(summer_vertices > 0 and winter_vertices > summer_vertices, "All four seasons build; the winter post carries the extra snow-cap geometry")
	var summer_mesh = view._traffic_light_meshes.get("vehicle/0/false")
	await view.rebuild(state)
	view.sync()
	_check(view._traffic_light_meshes.get("vehicle/0/false") == summer_mesh, "A repeated build reuses the cached shared traffic light meshes")
	var signature_before: Array = WorldView.signature(state.read_geometry(), state.read_crossings(), view.options)
	var builds_before: int = view.geometry_builds
	for aspects in [[0, 0, 0, 0], [1, 1, 1, 1], [2, 0, 3, 2], [0, 3, 0, 1]]:
		state.traffic_light_aspects[node] = {"state": 0, "phase": 0, "aspects": PackedInt32Array(aspects), "ped_green": {}}
		state.traffic_light_revision += 1
		view.sync()
		_check(_tl_counts(view) == _tl_expected(PackedInt32Array(aspects)), "Lens batches show exactly the published aspects %s" % [aspects])
	_check(WorldView.signature(state.read_geometry(), state.read_crossings(), view.options) == signature_before and not view.needs_build(state) and view.geometry_builds == builds_before,
		"Aspect changes never enter the rebuild signature and never rebuild the world")
	# The real controller, forced through every state and then stepped: the
	# 3D lenses must mirror the published aspects at every step.
	var mismatches := 0
	var seen_states: Dictionary = {}
	for forced in [[TrafficLights.STATE_GREEN, 0, 0], [TrafficLights.STATE_YELLOW, 0, 1], [TrafficLights.STATE_ALL_RED, 0, 1], [TrafficLights.STATE_RED_YELLOW, 0, 1]]:
		var st: Dictionary = _world._traffic._signal_states[node]
		st.state = forced[0]
		st.phase = forced[1]
		st.next_phase = forced[2]
		st.elapsed = 0.0
		st.conflict_wait = 0.0
		if _world._traffic._publish_signal(node): state.traffic_light_revision += 1
		view.sync()
		var published: Dictionary = state.traffic_light_aspects.get(node, {})
		if published.is_empty() or _tl_counts(view) != _tl_expected(published.aspects): mismatches += 1
	# Restart the Czech cycle from yellow and step it through.
	var st2: Dictionary = _world._traffic._signal_states[node]
	st2.state = TrafficLights.STATE_YELLOW
	st2.phase = 0
	st2.next_phase = 1
	st2.elapsed = 0.0
	st2.conflict_wait = 0.0
	if _world._traffic._publish_signal(node): state.traffic_light_revision += 1
	for i in 1200:
		_world._traffic.step(0.05, 0.05)
		view.sync()
		var current: Dictionary = state.traffic_light_aspects.get(node, {})
		if current.is_empty():
			mismatches += 1
			continue
		seen_states[int(current.state)] = true
		if _tl_counts(view) != _tl_expected(current.aspects): mismatches += 1
	_check(mismatches == 0 and seen_states.size() == 4, "Stepping the controller keeps the 3D lenses identical to the published aspects through every state")
	view.queue_free()
	_world._roads.apply_traffic_light(node, true)
	_world._roads.replace(saved_paths)
	_world._traffic.adopt_network()
	_world._set_season(saved_season)
	_world._traffic.set_process(true)
	await process_frame


## Stage D: 3D pedestrian signals at a linked zebra of a signalized
## crossroads — static LOD 0/1 batches, the two shared figure lens
## batches (allocated only while pedestrian marks exist), the winter
## snow cap, and 2D/3D consistency: the published ped_green drives the
## lit figures in lockstep with the vehicle aspects through the cycle.
func _traffic_light_pedestrian_view_checks() -> void:
	var state = _world.world_state
	var saved_paths: Array = _world._roads.paths.duplicate(true)
	var saved_walkways: Array = _world._walkways.paths.duplicate(true)
	var saved_streams: Array = _world._streams.paths.duplicate(true)
	var saved_season: String = state.season
	# Centre north of the fixture's horizontal track (y=360), which the
	# zebra check would otherwise keep the crossing away from.
	var center := Vector2(640, 250)
	_world._traffic.set_process(false)
	# The generated fixture may carry a stream or lake under the footpath
	# (which would make a footbridge instead of a zebra); clear the water
	# for this scene and restore it afterwards.
	_world._streams.replace([])
	_world._roads.replace([PackedVector2Array([center + Vector2(-500, 0), center + Vector2(500, 0)]), PackedVector2Array([center + Vector2(0, -250), center + Vector2(0, 250)])])
	var node := TrafficLights.junction_at(_world._roads.network, center, 24.0)
	_world._roads.apply_traffic_light(node)
	_world._traffic.adopt_network()
	_check(state.traffic_light_marks.size() == 4 and _world._roads.ped_signal_by_crossing.is_empty(), "Pedestrian view scene starts with vehicle marks only")
	_world._walkways.replace([PackedVector2Array([Vector2(540, 150), Vector2(540, 350)])])
	_check(state.traffic_light_marks.size() == 6 and _world._roads.ped_signal_by_crossing.size() == 1, "The linked zebra derives two pedestrian marks in 3D")
	var view := WorldView.new()
	view.model_lod_enabled = true
	_world.add_child(view)
	await view.rebuild(state)
	view.sync()
	var ped_lods: Array = []
	var ped_lens_nodes := 0
	var vehicle_lens_nodes := 0
	for instance in view.static_root.find_children("*", "MultiMeshInstance3D", true, false):
		if instance.has_meta("traffic_lights_kind") and String(instance.get_meta("traffic_lights_kind")) == "pedestrian": ped_lods.append(int(instance.get_meta("traffic_lights_lod")))
		if instance.has_meta("traffic_lights_ped_lens"): ped_lens_nodes += 1
		if instance.has_meta("traffic_lights_lens"): vehicle_lens_nodes += 1
	var ped_meshes: Array = view._traffic_light_rig.get("ped_meshes", [])
	_check(0 in ped_lods and 1 in ped_lods, "Pedestrian posts build LOD 0 and LOD 1 static batches")
	_check(ped_lens_nodes == 2 and ped_meshes.size() == 2 and ped_meshes.all(func(m): return m.instance_count == 2), "Two shared pedestrian figure lens batches serve both posts")
	_check(vehicle_lens_nodes == 3 and view._traffic_light_rig.get("meshes", []).all(func(m): return m.instance_count == 4), "The three vehicle lens batches are unchanged beside the pedestrian ones")
	_check(view.find_children("*", "OmniLight3D", true, false).is_empty() and view.find_children("*", "SpotLight3D", true, false).is_empty(), "Pedestrian lenses add no dynamic light nodes")
	var winter_vertices := -1
	var summer_vertices := -1
	for season in ["spring", "summer", "autumn", "winter"]:
		_world._set_season(season)
		await view.rebuild(state)
		view.sync()
		var mesh_key := "pedestrian/0/%s" % (season == "winter")
		if view._traffic_light_meshes.has(mesh_key):
			var vertices := _tl_mesh_vertices(view._traffic_light_meshes[mesh_key])
			if season == "winter": winter_vertices = vertices
			else: summer_vertices = vertices
	_check(summer_vertices > 0 and winter_vertices > summer_vertices, "The winter pedestrian post carries the extra snow-cap geometry")
	_world._set_season(saved_season)
	await view.rebuild(state)
	view.sync()
	_tl_ped_publish_checks(view, node)
	# Without the footpath the pedestrian batches disappear entirely:
	# no pedestrian MultiMeshes, no extra draw calls.
	_world._walkways.replace([])
	_check(state.traffic_light_marks.size() == 4, "Removing the footpath drops the pedestrian marks")
	await view.rebuild(state)
	view.sync()
	var ped_after := 0
	for instance in view.static_root.find_children("*", "MultiMeshInstance3D", true, false):
		if instance.has_meta("traffic_lights_ped_lens"): ped_after += 1
	_check(ped_after == 0 and view._traffic_light_rig.get("ped_meshes", []).is_empty(), "Without pedestrian marks no pedestrian lens batches are allocated")
	view.queue_free()
	_world._roads.apply_traffic_light(node, true)
	_world._roads.replace(saved_paths)
	_world._walkways.replace(saved_walkways)
	_world._streams.replace(saved_streams)
	_world._traffic.adopt_network()
	_world._set_season(saved_season)
	_world._traffic.set_process(true)
	await process_frame


## LOD ranges and lens chunking (P2-6): with LOD on, the static levels are
## strictly complementary ([0,22) and [22,56)); with LOD off the single
## level spans [0,56). The live lens batches are chunked by the same CELL
## as the static posts, with the cell AABB and the same range end, so two
## distant junctions cull their lenses exactly with their posts.
func _traffic_light_lod_checks() -> void:
	var state = _world.world_state
	var saved_paths: Array = _world._roads.paths.duplicate(true)
	var saved_season: String = state.season
	_world._traffic.set_process(false)
	_world._roads.replace([
		PackedVector2Array([Vector2(140, 360), Vector2(1140, 360)]),
		PackedVector2Array([Vector2(640, 110), Vector2(640, 610)]),
		PackedVector2Array([Vector2(3140, 360), Vector2(4140, 360)]),
		PackedVector2Array([Vector2(3640, 110), Vector2(3640, 610)]),
	])
	var first := TrafficLights.junction_at(_world._roads.network, Vector2(640, 360), 24.0)
	var second := TrafficLights.junction_at(_world._roads.network, Vector2(3640, 360), 24.0)
	_world._roads.apply_traffic_light(first)
	_world._roads.apply_traffic_light(second)
	_world._traffic.adopt_network()
	_check(state.traffic_light_marks.size() == 8, "LOD scene derives eight vehicle marks at two distant junctions")
	var view := WorldView.new()
	view.model_lod_enabled = true
	_world.add_child(view)
	await view.rebuild(state)
	view.sync()
	var statics_ok := true
	var static_origins: Dictionary = {}
	var lens_origins: Dictionary = {}
	var lens_nodes := 0
	var lens_range_ok := true
	for instance in view.static_root.find_children("*", "MultiMeshInstance3D", true, false):
		if instance.has_meta("traffic_lights_lod"):
			var lod := int(instance.get_meta("traffic_lights_lod"))
			if lod == 0:
				statics_ok = statics_ok and instance.visibility_range_begin == 0.0 and instance.visibility_range_end == 22.0
			else:
				statics_ok = statics_ok and instance.visibility_range_begin == 22.0 and instance.visibility_range_end == 56.0
			static_origins[instance.custom_aabb.position] = true
		if instance.has_meta("traffic_lights_lens"):
			lens_nodes += 1
			lens_range_ok = lens_range_ok and instance.visibility_range_begin == 0.0 and instance.visibility_range_end == 56.0
			lens_origins[instance.custom_aabb.position] = true
	_check(statics_ok, "With LOD on, LOD 0 is [0,22) and LOD 1 is [22,56), strictly complementary")
	var cells: Array = view._traffic_light_rig.get("cells", [])
	var entries_total := 0
	var batches_ok := true
	for cell_rig in cells:
		entries_total += cell_rig.get("entries", []).size()
		for mesh in cell_rig.get("meshes", []):
			batches_ok = batches_ok and mesh.instance_count == cell_rig.get("entries", []).size()
	_check(cells.size() >= 2 and entries_total == 8 and batches_ok, "Lens batches are chunked per CELL across the two junctions (%d cells)" % cells.size())
	_check(lens_nodes == 3 * cells.size() and lens_range_ok, "Every lens cell has three colour batches ending at SIGNAL_RANGE")
	var origins_match: bool = lens_origins.size() == static_origins.size()
	for cell_origin in static_origins.keys():
		origins_match = origins_match and lens_origins.has(cell_origin)
	_check(origins_match, "Lens cells use the exact AABBs of the static post cells")
	view.model_lod_enabled = false
	await view.rebuild(state)
	view.sync()
	var single_ok := true
	var saw_lod := false
	for instance in view.static_root.find_children("*", "MultiMeshInstance3D", true, false):
		if instance.has_meta("traffic_lights_lod"):
			saw_lod = true
			single_ok = single_ok and int(instance.get_meta("traffic_lights_lod")) == 0 and instance.visibility_range_begin == 0.0 and instance.visibility_range_end == 56.0
	_check(saw_lod and single_ok, "With LOD off, the single level spans [0,56)")
	view.queue_free()
	_traffic_light_bounds_checks()
	_world._roads.apply_traffic_light(first, true)
	_world._roads.apply_traffic_light(second, true)
	_world._roads.replace(saved_paths)
	_world._traffic.adopt_network()
	_world._set_season(saved_season)
	_world._traffic.set_process(true)
	await process_frame


## 3D posts on bridges and ramps: road height, deck brackets, footings into
## the banks, boxes that hold them, four seasons, and no zebra on a lifted road.
## Uses its own world.
func _bridge_post_view_checks() -> void:
	_world = await TestSupport.fresh_world(self, _world)
	_world._traffic.set_process(false)
	var state = _world.world_state
	var mounts := preload("res://scripts/view3d/post_mounts.gd")
	var view := WorldView.new()
	view.model_lod_enabled = true
	_world.add_child(view)
	var cross := func(at: Vector2) -> int: return TrafficLights.junction_at(_world._roads.network, at, 12.0)
	var supports := func(shown: Node, meta: String, kind: String) -> int:
		var total := 0
		for instance in shown.static_root.find_children("*", "MultiMeshInstance3D", true, false):
			if instance.has_meta(meta) and instance.get_meta(meta) == kind: total += instance.multimesh.instance_count
		return total
	# A flat crossroads pays nothing extra.
	_world._roads.replace([PackedVector2Array([Vector2(140, 360), Vector2(1140, 360)]), PackedVector2Array([Vector2(640, 100), Vector2(640, 660)])])
	_world._roads.apply_traffic_light(cross.call(Vector2(640, 360)))
	await view.rebuild(state)
	var flat_boxes: bool = view._traffic_light_rig.cells.all(func(cell): return cell.nodes.all(func(node): return node.custom_aabb.position.y == 0.0 and node.custom_aabb.size.y == 1.0))
	_check(supports.call(view, "traffic_lights_supports", "bracket") == 0 and supports.call(view, "traffic_lights_supports", "footing") == 0 and flat_boxes, "Signals on flat ground stand as before, with no supports")
	# A stream bridge with a junction on its ramp, and a junction on a lake deck.
	for layout in ["stream", "lake"]:
		_world = await TestSupport.fresh_world(self, _world)
		_world._traffic.set_process(false)
		state = _world.world_state
		view = WorldView.new()
		view.model_lod_enabled = true
		_world.add_child(view)
		var center := Vector2(700, 360)
		if layout == "stream":
			_world._streams.replace([PackedVector2Array([Vector2(760, 0), Vector2(760, 720)])])
			_world._roads.replace([PackedVector2Array([Vector2(140, 360), Vector2(1240, 360)]), PackedVector2Array([center, center + Vector2(0, 300)])])
		else:
			center = Vector2(690, 360)
			_world._streams.lakes = [PackedVector2Array([Vector2(520, 270), Vector2(640, 270), Vector2(640, 450), Vector2(520, 450)])]
			_world._streams.refresh()
			_world._roads.replace([PackedVector2Array([Vector2(140, 360), Vector2(1240, 360)]), PackedVector2Array([Vector2(690, 160), Vector2(690, 660)])])
		_world._roads.apply_traffic_light(cross.call(center))
		await view.rebuild(state)
		view.sync()
		var heights: Array = []
		var decks := 0
		var ramps := 0
		for mark in state.traffic_light_marks:
			var anchor: Dictionary = mounts.anchor(mark, view.infrastructure)
			heights.append(anchor.y)
			if anchor.mount == mounts.DECK: decks += 1
			elif anchor.mount == mounts.RAMP: ramps += 1
		_check(decks > 0 and ramps > 0 and heights.all(func(y): return y > 0.02), "%s junction: posts stand at road height on the deck (%d) and the ramps (%d)" % [layout, decks, ramps])
		var entries: Array = view._traffic_light_rig.entries
		var seated: bool = entries.size() == state.traffic_light_marks.size()
		for entry in entries:
			var base: float = entry.xforms[0].origin.y - 0.69
			seated = seated and heights.any(func(y): return absf(y - base) < 0.001)
		_check(seated, "%s junction: the live lenses rise with their posts" % layout)
		_check(supports.call(view, "traffic_lights_supports", "bracket") == decks and supports.call(view, "traffic_lights_supports", "footing") == ramps, "%s junction: one bracket per deck post and one footing per ramp post" % layout)
		var held := true
		for mark in state.traffic_light_marks:
			var anchor: Dictionary = mounts.anchor(mark, view.infrastructure)
			var groups: Dictionary = {}
			mounts.add(groups, Vector2i.ZERO, anchor, preload("res://scripts/view3d/traffic_light_models.gd").frame(mark, anchor.y), -0.018, 0.0)
			for key in groups:
				var box: AABB = groups[key][0] * AABB(Vector3(-0.5, -0.5, -0.5), Vector3.ONE)
				if anchor.mount == mounts.DECK: held = held and box.position.y >= anchor.y - 0.13 and box.end.y <= anchor.y + 0.001
				else: held = held and absf(box.position.y + 0.02) < 0.001 and absf(box.end.y - anchor.y) < 0.001
		_check(held, "%s junction: brackets stay within the deck beam and footings reach into the ground" % layout)
		var boxes := true
		for cell_rig in view._traffic_light_rig.cells:
			for node in cell_rig.nodes:
				var bounds: AABB = node.custom_aabb
				for entry in cell_rig.entries:
					for xform in entry.xforms: boxes = boxes and bounds.has_point(xform.origin)
		_check(boxes and view._traffic_light_rig.cells.any(func(cell): return cell.nodes.any(func(node): return node.custom_aabb.end.y >= heights.min() + 0.8)), "%s junction: the culling boxes grow with the raised posts" % layout)
		_world._roads.apply_traffic_light(cross.call(center), true)
		_world._roads.apply_sign(cross.call(center), "stop")
		var sign_vertices: Array = []
		for season in ["spring", "summer", "autumn", "winter"]:
			_world._set_season(season)
			await view.rebuild(state)
			var on_deck := 0
			var on_ramp := 0
			for mark in state.road_sign_marks:
				var mount: int = mounts.anchor(mark, view.infrastructure).mount
				if mount == mounts.DECK: on_deck += 1
				elif mount == mounts.RAMP: on_ramp += 1
			# A deck sign has a bracket and a short riser that lifts its plate over the rail.
			_check(on_deck > 0 and on_ramp > 0 and supports.call(view, "road_sign_supports", "bracket") == on_deck * 2 and supports.call(view, "road_sign_supports", "footing") == on_ramp, "%s junction in %s: raised signs keep their supports" % [layout, season])
			sign_vertices.append(_tl_mesh_vertices(view._sign_meshes["stop/%s" % (season == "winter")]))
		_check(sign_vertices[3] > sign_vertices[1], "%s junction: the winter sign keeps its snow cap" % layout)
		_world._set_season("summer")
		view.queue_free()
	await _bridge_zebra_checks()
	await _bridge_near_contact_zebra_checks()
	await _bridge_deck_extent_checks()
	await _bridge_curved_switch_checks()
	await _bridge_level_branch_checks()
	await _bridge_curve_mount_checks()
	_world = await TestSupport.fresh_world(self, _world)


## A chain of junctions raised from a stream deck lifts the road beyond the
## junction clearance: no zebra there, so no pedestrian signal on stripes the
## 3D view would not paint. Each pedestrian post has its own road point.
func _bridge_zebra_checks() -> void:
	_world = await TestSupport.fresh_world(self, _world)
	_world._traffic.set_process(false)
	var state = _world.world_state
	var x := 500.0
	_world._streams.replace([PackedVector2Array([Vector2(x, 0), Vector2(x, 330)]), PackedVector2Array([Vector2(x, 330), Vector2(x, 720)])])
	var roads: Array = [PackedVector2Array([Vector2(140, 360), Vector2(1240, 360)])]
	for i in 3: roads.append(PackedVector2Array([Vector2(x + 60 * i, 360), Vector2(x + 60 * i, 660)]))
	_world._roads.replace(roads)
	var node := TrafficLights.junction_at(_world._roads.network, Vector2(x + 120, 360), 12.0)
	_world._roads.apply_traffic_light(node)
	var lifted_x := x + 120.0 + 76.0
	var walks: Array = []
	for at in [lifted_x, lifted_x + 90.0]: walks.append(PackedVector2Array([Vector2(at, 280), Vector2(at, 440)]))
	_world._walkways.replace([walks[0]])
	var view := WorldView.new()
	_world.add_child(view)
	await view.rebuild(state)
	var lift: float = view.infrastructure.road_height(0, lifted_x - 140.0)
	_check(lift > 0.02 and state.walkway_road_crossings.is_empty() and state.traffic_light_marks.all(func(mark): return mark.kind == "vehicle"),
		"A road lifted by the junction chain (%.3f) gets no zebra and no pedestrian signal" % lift)
	_world._walkways.replace(walks)
	await view.rebuild(state)
	_check(not state.walkway_road_crossings.is_empty() and state.walkway_road_crossings.all(func(crossing): return view.infrastructure.road_height(crossing.road, crossing.offset) <= 0.02),
		"Every zebra lies on road the 3D view paints it on")
	view.queue_free()
	_world = await TestSupport.fresh_world(self, _world)
	_world._traffic.set_process(false)
	state = _world.world_state
	_world._roads.replace([PackedVector2Array([Vector2(140, 360), Vector2(1240, 360)]), PackedVector2Array([Vector2(620, 100), Vector2(620, 660)])])
	_world._roads.apply_traffic_light(TrafficLights.junction_at(_world._roads.network, Vector2(620, 360), 12.0))
	_world._walkways.replace([PackedVector2Array([Vector2(700, 280), Vector2(700, 440)])])
	var posts: Array = state.traffic_light_marks.filter(func(mark): return mark.kind == "pedestrian")
	var own := posts.size() == 2
	for mark in posts:
		var crossing: Dictionary = state.walkway_road_crossings[mark.crossing_index]
		var curve: Curve2D = _world._roads.network.curves[mark.road]
		own = own and mark.offset > crossing.offset + 5.0 and absf(curve.sample_baked(mark.offset).distance_to(mark.position) - 33.0) < 0.5
	_check(own, "Each pedestrian post stands at its own road offset beside the zebra")


## A shallow branch starting 0.05 px off a stream ramp stays unconnected in the
## network but touches the road in 3D, which lifts it: no zebra there either.
## The same branch 5 px off is flat and takes one.
func _bridge_near_contact_zebra_checks() -> void:
	for gap in [0.05, 5.0]:
		_world = await TestSupport.fresh_world(self, _world)
		_world._traffic.set_process(false)
		var state = _world.world_state
		_world._streams.replace([PackedVector2Array([Vector2(500, 0), Vector2(500, 720)])])
		_world._roads.replace([PackedVector2Array([Vector2(140, 360), Vector2(1240, 360)]), PackedVector2Array([Vector2(600, 360.0 + gap), Vector2(900, 440)])])
		var at := Vector2(670, 360.0 + gap + (80.0 - gap) * 70.0 / 300.0)
		_world._walkways.replace([PackedVector2Array([at + Vector2(0, -9), at + Vector2(0, 50)])])
		var view := WorldView.new()
		_world.add_child(view)
		await view.rebuild(state)
		var lift: float = view.infrastructure.road_height(1, _world._roads.network.curves[1].get_closest_offset(at))
		if gap < 0.1:
			_check(_world._roads.network.junctions.is_empty() and lift > 0.02 and state.walkway_road_crossings.is_empty(),
				"A branch touching a stream ramp without a junction is lifted (%.3f) and gets no zebra" % lift)
		else:
			_check(lift == 0.0 and state.walkway_road_crossings.size() == 1, "The same branch a little off stays flat and takes a zebra")
		view.queue_free()


## Deck ends used for posts match the 3D build: an engine shed and an older
## level crossing keep a stream deck from reaching a near open end.
func _bridge_deck_extent_checks() -> void:
	const Posts := preload("res://scripts/control_posts.gd")
	for grounded in [false, true]:
		_world = await TestSupport.fresh_world(self, _world)
		_world._traffic.set_process(false)
		var state = _world.world_state
		_world._streams.replace([PackedVector2Array([Vector2(250, 0), Vector2(250, 720)])])
		_world._roads.replace([PackedVector2Array([Vector2(140, 360), Vector2(900, 360)])])
		var rail_ends: Array = [[Vector2(140, 200), Vector2(900, 200)]]
		if grounded: rail_ends.append([Vector2(165, 280), Vector2(165, 480)])
		var tracks: Array = []
		for ends in rail_ends:
			var track := Main.Track.new()
			var curve := Curve2D.new()
			curve.add_point(ends[0])
			curve.add_point(ends[1])
			track.use_curve(curve, false)
			_world._track_layer.add_child(track)
			_world._tracks.append(track)
			tracks.append(track)
		if grounded:
			var shed := Main.Depot.new()
			shed.world = _world
			shed.kind = "depot"
			shed.attached_track = tracks[0]
			shed.position = Vector2(140, 200)
			_world.add_child(shed)
			_world._features.append(shed)
		_world._streams.refresh()
		var view := WorldView.new()
		_world.add_child(view)
		await view.rebuild(state)
		var infrastructure = view.infrastructure
		var context = Posts.context(_world)
		var label := "grounded" if grounded else "level"
		var roads_match: bool = context.spans.has(0) and context.spans[0].size() == infrastructure.road_spans.get(0, []).size()
		var road_low := INF
		if roads_match:
			var road_curve: Curve2D = infrastructure.road_curves[0]
			for i in context.spans[0].size():
				var deck: Vector2 = Infrastructure.deck_range(infrastructure.road_spans[0][i], road_curve.get_baked_length(), false)
				roads_match = roads_match and absf(context.spans[0][i].low - deck.x) < 1.0 and absf(context.spans[0][i].high - deck.y) < 1.0
				road_low = minf(road_low, deck.x)
		_check(roads_match and (road_low > 1.0) == grounded, "A %s road deck ends where the 3D deck ends (from %.1f)" % [label, road_low])
		var rails_match: bool = not context.rail_decks.is_empty()
		var rail_low := INF
		for record in context.rail_decks:
			var id: int = record.track.get_instance_id()
			var found := false
			for span in infrastructure.rail_spans.get(id, []):
				if absf(span.center - record.center) > 0.1: continue
				var deck: Vector2 = Infrastructure.deck_range(span, record.track.length(), false)
				found = absf(record.low - (deck.x - 8.0)) < 1.0 and absf(record.high - (deck.y + 8.0)) < 1.0
				if record.track == tracks[0]: rail_low = deck.x
			rails_match = rails_match and found
		_check(rails_match and (rail_low > 1.0) == grounded, "A %s rail deck ends where the 3D deck ends (from %.1f)" % [label, rail_low])
		view.queue_free()


## A branch starting 1.5 px off a tight curve, between the corners of the 24 px
## pieces the 3D build cuts it into, is a switch for the 3D deck and for the
## posts alike.
func _bridge_curved_switch_checks() -> void:
	const Posts := preload("res://scripts/control_posts.gd")
	_world = await TestSupport.fresh_world(self, _world)
	_world._traffic.set_process(false)
	var state = _world.world_state
	var centre := Vector2(400, 200)
	var main := Curve2D.new()
	for angle in range(0, 181, 5): main.add_point(centre + Vector2.from_angle(deg_to_rad(angle)) * 40.0)
	var pieces := ceili(main.get_baked_length() / 24.0)
	var outward: Vector2 = (main.sample_baked(main.get_baked_length() * 2.5 / pieces) - centre).normalized()
	var start := centre + outward * 41.5
	var branch := Curve2D.new()
	branch.add_point(start)
	branch.add_point(start + outward * 220.0)
	var tracks: Array = []
	for curve in [main, branch]:
		var track := Main.Track.new()
		track.use_curve(curve, false)
		_world._track_layer.add_child(track)
		_world._tracks.append(track)
		tracks.append(track)
	_world._streams.replace([PackedVector2Array([Vector2(200, 310), Vector2(700, 310)])])
	_world._streams.refresh()
	var view := WorldView.new()
	_world.add_child(view)
	await view.rebuild(state)
	var id: int = tracks[1].get_instance_id()
	var decks: Array = Posts.context(_world).rail_decks.filter(func(record): return record.track == tracks[1])
	var spans: Array = view.infrastructure.rail_spans.get(id, [])
	var deck := Vector2(-1, -1)
	if spans.size() == 1: deck = Infrastructure.deck_range(spans[0], tracks[1].length(), false)
	_check(view.infrastructure._mid_joined(id, true) and deck.x > 1.0 and decks.size() == 1 and absf(decks[0].low - (deck.x - 8.0)) < 1.0 and absf(decks[0].high - (deck.y + 8.0)) < 1.0,
		"A branch off a curved switch grounds its deck alike for 3D and the posts (from %.1f)" % deck.x)
	view.queue_free()


## A branch ending 1.5 px short of the rails at a level crossing is no crossing
## road of its own, but 3D keeps it level there, and so do the zebra rules.
func _bridge_level_branch_checks() -> void:
	const Rules := preload("res://scripts/walkway_crossings.gd")
	_world = await TestSupport.fresh_world(self, _world)
	_world._traffic.set_process(false)
	var state = _world.world_state
	var track := Main.Track.new()
	var curve := Curve2D.new()
	curve.add_point(Vector2(700, 100))
	curve.add_point(Vector2(700, 640))
	track.use_curve(curve, false)
	_world._track_layer.add_child(track)
	_world._tracks.append(track)
	_world._streams.replace([PackedVector2Array([Vector2(520, 440), Vector2(660, 440)])])
	_world._roads.replace([PackedVector2Array([Vector2(140, 360), Vector2(900, 360)]), PackedVector2Array([Vector2(560, 560), Vector2(698.5, 360)])])
	_world._streams.refresh()
	var view := WorldView.new()
	_world.add_child(view)
	await view.rebuild(state)
	var roads = _world._roads
	var levels: Dictionary = Rules._road_levels(_world)
	var ported: bool = roads.rail_crossings.any(func(crossing): return crossing.roads.any(func(port): return port.road == 1))
	_check(not ported and not levels.get(1, []).is_empty() and levels.get(1, []).size() == view.infrastructure.road_levels.get(1, []).size(),
		"The branch beside the rails is levelled by the 2D rules as by 3D")
	var ramps := Rules._road_bridge_profiles(_world, [])
	var supports := Rules._road_supports(_world, ramps, levels)
	var worst := 0.0
	var highest := 0.0
	for road in roads.network.curves.size():
		var length: float = roads.network.curves[road].get_baked_length()
		var at := 0.0
		while at <= length:
			var height: float = view.infrastructure.road_height(road, at)
			if road == 1: highest = maxf(highest, height)
			worst = maxf(worst, absf(Rules._road_lift(_world, road, at, ramps, supports, levels) - height))
			at += 2.0
	_check(highest > 0.02 and worst < 0.005, "Zebra rules read the 3D road height beside the level crossing (%.3f off, deck %.2f)" % [worst, highest])
	view.queue_free()


## Footprint of a unit box instance on the ground plane, in map units.
func _bridge_footprint(xform: Transform3D) -> PackedVector2Array:
	var x := Vector2(xform.basis.x.x, xform.basis.x.z) * 25.0
	var z := Vector2(xform.basis.z.x, xform.basis.z.z) * 25.0
	var c := Vector2(xform.origin.x, xform.origin.z) * 50.0
	return PackedVector2Array([c - x - z, c + x - z, c + x + z, c - x + z])


func _bridge_area(points: PackedVector2Array) -> float:
	var area := 0.0
	for i in points.size(): area += points[i].cross(points[(i + 1) % points.size()])
	return absf(area) * 0.5


## On a curved deck every bracket stays in the deck beam and runs straight
## across the road, and the signal culling boxes hold every winter model. A
## headless MultiMesh keeps no transforms, so they come from the same functions
## the build uses.
func _bridge_curve_mount_checks() -> void:
	const TrafficModels := preload("res://scripts/view3d/traffic_light_models.gd")
	const Mounts := preload("res://scripts/view3d/post_mounts.gd")
	_world = await TestSupport.fresh_world(self, _world)
	_world._traffic.set_process(false)
	var state = _world.world_state
	_world._streams.lakes = [PackedVector2Array([Vector2(520, 370), Vector2(780, 370), Vector2(780, 580), Vector2(520, 580)])]
	_world._streams.refresh()
	var arc := PackedVector2Array()
	for angle in range(200, 341, 5): arc.append(Vector2(650, 650) + Vector2.from_angle(deg_to_rad(angle)) * 170.0)
	_world._roads.replace([arc, PackedVector2Array([Vector2(650, 480), Vector2(650, 220)])])
	var node := TrafficLights.junction_at(_world._roads.network, Vector2(650, 480), 14.0)
	_world._roads.apply_traffic_light(node)
	_world._set_season("winter")
	var view := WorldView.new()
	view.model_lod_enabled = true
	_world.add_child(view)
	await view.rebuild(state)
	# A winter pedestrian post beside the deck, facing across the road: no zebra
	# can lie on a bridge, so its mark is made by hand.
	var frame: Transform2D = (_world._roads.network.curves[1] as Curve2D).sample_baked_with_rotation(80.0)
	var normal := frame.x.normalized().orthogonal()
	var walker := {"kind": "pedestrian", "position": frame.origin + normal * 33.0, "facing": -normal, "road": 1, "offset": 80.0,
		"node": node, "arm": 0, "group": 0, "crossing_index": 0, "side": 33.0, "junction": frame.origin}
	var climber: Dictionary = walker.duplicate()
	var ramp: Transform2D = (_world._roads.network.curves[1] as Curve2D).sample_baked_with_rotation(200.0)
	climber.merge({"position": ramp.origin + normal * 33.0, "offset": 200.0, "junction": ramp.origin}, true)
	var marks: Array = state.traffic_light_marks + [walker, climber]
	var beams: Array = view.infrastructure._boxes.get("a98957", []).filter(func(xform): return absf(xform.basis.y.length() - 0.12) < 0.001 and absf(xform.basis.z.length() - 1.2) < 0.001)
	var held := not beams.is_empty()
	var square := true
	var least := INF
	var decks := 0
	var groups_of: Array = []
	for mark in marks:
		var anchor: Dictionary = Mounts.anchor(mark, view.infrastructure)
		var groups: Dictionary = {}
		if anchor.mount != Mounts.GROUND: Mounts.add(groups, Vector2i((mark.position * 0.02 / TrafficModels.CELL).floor()), anchor, TrafficModels.frame(mark, anchor.y), TrafficModels.PED_POST_Z if mark.kind == "pedestrian" else TrafficModels.POST_Z, 0.0)
		groups_of.append(groups)
		if anchor.mount != Mounts.DECK: continue
		decks += 1
		var road: Curve2D = _world._roads.network.curves[mark.road]
		var tangent: Vector2 = road.sample_baked_with_rotation(mark.offset).x.normalized()
		for key in groups:
			for bracket in groups[key]:
				square = square and absf(Vector2(bracket.basis.x.x, bracket.basis.x.z).normalized().dot(tangent)) < 0.01
				var footprint := _bridge_footprint(bracket)
				var low: float = bracket.origin.y - bracket.basis.y.length() * 0.5
				var high: float = bracket.origin.y + bracket.basis.y.length() * 0.5
				var shared := 0.0
				for beam in beams:
					if high < beam.origin.y - 0.06 or low > beam.origin.y + 0.06: continue
					for part in Geometry2D.intersect_polygons(footprint, _bridge_footprint(beam)): shared += _bridge_area(part)
				least = minf(least, shared)
				held = held and low >= anchor.y - 0.13
	_check(held and decks >= 3 and least > 30.0, "Every bracket on the bent deck sits well inside the deck beam (%d posts, %.0f square px at least)" % [decks, least])
	_check(square, "Every bracket runs straight across its road, also beside a pedestrian post")
	var host := Node3D.new()
	view.add_child(host)
	var cache: Dictionary = {}
	var rig := TrafficModels.build(host, marks, true, StandardMaterial3D.new(), cache, true, view.infrastructure)
	var boxes := {}
	var batches: Array = host.get_children().filter(func(child): return child.has_meta("traffic_lights_supports"))
	for child in host.get_children():
		if child.has_meta("traffic_lights_supports"): continue
		var box: AABB = child.custom_aabb
		boxes[Vector2i(((Vector2(box.position.x, box.position.z) + Vector2.ONE * TrafficModels.MODEL_PAD) / TrafficModels.CELL).round())] = box.grow(0.001)
	var contained := true
	var supported := true
	var parts := {"bracket": 0, "footing": 0}
	for i in marks.size():
		var mark: Dictionary = marks[i]
		var box: AABB = boxes[Vector2i((mark.position * 0.02 / TrafficModels.CELL).floor())]
		var xform := TrafficModels.frame(mark, Mounts.anchor(mark, view.infrastructure).y)
		for lod in 2:
			var model: AABB = cache["%s/%d/true" % [mark.kind, lod]].get_aabb()
			contained = contained and model.size.y > 0.3 and box.encloses(xform * model)
		for key in groups_of[i]:
			for support in groups_of[i][key]:
				var part: AABB = support * AABB(Vector3(-0.5, -0.5, -0.5), Vector3.ONE)
				parts[key[0]] += 1
				supported = supported and part.position.y >= box.position.y and part.end.y <= box.end.y
				supported = supported and batches.any(func(batch): return batch.get_meta("traffic_lights_supports") == key[0] \
					and batch.get_meta("post_cell") == key[1] and batch.custom_aabb.grow(0.001).encloses(part))
	for cell_rig in rig.cells:
		for lenses in [[cell_rig.entries, cell_rig.meshes, cell_rig.nodes], [cell_rig.ped_entries, cell_rig.ped_meshes, cell_rig.ped_nodes]]:
			for entry in lenses[0]:
				for xform in entry.xforms:
					for k in lenses[2].size(): contained = contained and lenses[2][k].custom_aabb.grow(0.001).encloses(xform * lenses[1][k].mesh.get_aabb())
	_check(contained and not rig.cells.is_empty(), "The culling boxes hold every winter vehicle and pedestrian signal in both detail levels, lenses included")
	_check(supported and parts.bracket >= 4 and parts.footing >= 1,
		"Every bracket and footing lies wholly within the box of its own batch and within the cell's height (%d and %d)" % [parts.bracket, parts.footing])
	_world._set_season("summer")
	view.queue_free()


## A post standing right on a cell edge reaches into the next cell: the
## culling box of every static and lens batch must hold the whole model.
func _traffic_light_bounds_checks() -> void:
	var models := preload("res://scripts/view3d/traffic_light_models.gd")
	var marks: Array = []
	for facing in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN, Vector2.ONE.normalized()]:
		for kind in ["vehicle", "pedestrian"]:
			marks.append({"kind": kind, "position": Vector2(200, 200), "facing": facing, "node": 0, "arm": 0, "crossing_index": 0})
	var parent := Node3D.new()
	var rig: Dictionary = models.build(parent, marks, true, StandardMaterial3D.new(), {}, true)
	var overhangs := false
	var enclosed := true
	for instance in parent.get_children():
		# Posts start exactly at the ground, so allow for rounding there.
		var bounds: AABB = instance.custom_aabb.grow(0.0001)
		if instance.has_meta("traffic_lights_lod"):
			# The headless renderer does not keep instance transforms.
			for mark in marks:
				if mark.kind != instance.get_meta("traffic_lights_kind"): continue
				var model: AABB = models.frame(mark) * instance.multimesh.mesh.get_aabb()
				overhangs = overhangs or (model.position.x < 4.0 and model.position.z < 4.0)
				enclosed = enclosed and bounds.encloses(model)
		else:
			var color := int(instance.get_meta("traffic_lights_lens", instance.get_meta("traffic_lights_ped_lens", 0)))
			for entry in rig.entries if instance.has_meta("traffic_lights_lens") else rig.ped_entries:
				enclosed = enclosed and bounds.encloses(entry.xforms[color] * instance.multimesh.mesh.get_aabb())
		# Rounding decides which cell owns the edge, so ask for room on both sides.
		enclosed = enclosed and bounds.encloses(AABB(Vector3(3.8, 0.0, 3.8), Vector3(0.4, 1.0, 0.4)))
	_check(parent.get_child_count() == 9 and overhangs, "Posts on a cell edge overhang it in four static and five lens batches")
	_check(enclosed, "Every traffic light batch box holds its whole models past the cell edge")
	parent.free()


## The published ped_green must drive the 3D figures exactly: red
## standing figures while red (own phase and every transition), green
## walking figures while green, through forced publishes and a stepped
## controller cycle alike.
func _tl_ped_publish_checks(view, node: int) -> void:
	var state = _world.world_state
	var link: Dictionary = _world._roads.ped_signal_by_crossing.get(0, {})
	if link.is_empty():
		_check(false, "3D pedestrian figures mirror the published ped_green (no linked zebra to check)")
		return
	var own: int = link.group
	var other: int = _world._roads.signal_nodes[node].groups.size() - 1 - own
	var mismatches := 0
	for forced in [[TrafficLights.STATE_GREEN, own, own], [TrafficLights.STATE_GREEN, other, other], [TrafficLights.STATE_YELLOW, other, own], [TrafficLights.STATE_ALL_RED, other, own], [TrafficLights.STATE_RED_YELLOW, other, own]]:
		var st: Dictionary = _world._traffic._signal_states[node]
		st.state = forced[0]
		st.phase = forced[1]
		st.next_phase = forced[2]
		st.elapsed = 0.0
		st.conflict_wait = 0.0
		if _world._traffic._publish_signal(node): state.traffic_light_revision += 1
		view.sync()
		var published: Dictionary = state.traffic_light_aspects.get(node, {})
		var green: bool = bool(published.get("ped_green", {}).get(0, false)) if not published.is_empty() else false
		var expect := [0, 2] if green else [2, 0]
		if _tl_ped_counts(view) != expect: mismatches += 1
	# Manual publishes of ped_green alone (the 2D overlay reads the same
	# dictionary) must move the 3D figures and nothing else.
	state.traffic_light_aspects[node] = {"state": TrafficLights.STATE_GREEN, "phase": other, "aspects": PackedInt32Array([TrafficLights.ASPECT_RED, TrafficLights.ASPECT_RED, TrafficLights.ASPECT_RED, TrafficLights.ASPECT_RED]), "ped_green": {0: true}}
	state.traffic_light_revision += 1
	view.sync()
	if _tl_ped_counts(view) != [0, 2]: mismatches += 1
	state.traffic_light_aspects[node].ped_green = {0: false}
	state.traffic_light_revision += 1
	view.sync()
	if _tl_ped_counts(view) != [2, 0]: mismatches += 1
	# Back to the real controller and step it: figures follow every publish.
	var st2: Dictionary = _world._traffic._signal_states[node]
	st2.state = TrafficLights.STATE_YELLOW
	st2.phase = other
	st2.next_phase = own
	st2.elapsed = 0.0
	st2.conflict_wait = 0.0
	if _world._traffic._publish_signal(node): state.traffic_light_revision += 1
	for i in 900:
		_world._traffic.step(0.05, 0.05)
		view.sync()
		var current: Dictionary = state.traffic_light_aspects.get(node, {})
		if current.is_empty():
			mismatches += 1
			continue
		var green_now: bool = bool(current.get("ped_green", {}).get(0, false))
		var expect_now := [0, 2] if green_now else [2, 0]
		if _tl_ped_counts(view) != expect_now: mismatches += 1
	_check(mismatches == 0, "3D pedestrian figures mirror the published ped_green through every state and a stepped cycle")


func _tl_ped_counts(view) -> Array:
	var counts := [0, 0]
	var meshes: Array = view._traffic_light_rig.get("ped_meshes", [])
	if meshes.size() == 2:
		counts[0] = meshes[0].visible_instance_count
		counts[1] = meshes[1].visible_instance_count
	return counts


func _tl_counts(view) -> Array:
	var counts := [0, 0, 0]
	if view._traffic_light_rig.is_empty(): return counts
	for cell_rig in view._traffic_light_rig.get("cells", []):
		var meshes: Array = cell_rig.get("meshes", [])
		for i in 3:
			if i < meshes.size(): counts[i] += meshes[i].visible_instance_count
	return counts


func _tl_expected(aspects: PackedInt32Array) -> Array:
	var counts := [0, 0, 0]
	for aspect in aspects:
		match aspect:
			TrafficLights.ASPECT_RED_YELLOW:
				counts[0] += 1
				counts[1] += 1
			TrafficLights.ASPECT_GREEN:
				counts[2] += 1
			TrafficLights.ASPECT_YELLOW:
				counts[1] += 1
			_:
				counts[0] += 1
	return counts


func _tl_mesh_vertices(mesh) -> int:
	var total := 0
	for s in mesh.get_surface_count(): total += mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX].size()
	return total


func _warehouse_view_checks() -> void:
	_world = await TestSupport.fresh_world(self, _world)
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(100, 400), Vector2(1100, 400)])])
	_world._roads.prepare_network()
	_world._traffic.adopt_network()
	var wh := Main.Warehouse.new()
	wh.world = _world
	_check(wh.place_near(Vector2(550, 450)), "Warehouse snaps beside road for 3D check")
	_world.add_child(wh)
	_world._features.append(wh)
	var crate := Main.Cargo.new()
	wh.add_child(crate)
	crate.place(wh, wh.SLOTS[0], false)
	_world._cargo.append(crate)
	# Verify Free Drive obstacles block driving through the warehouse shed and ramp,
	# while the lane right beside the ramp remains completely clear for trucks.
	_world._free_drive.ensure_obstacles(true)
	var obstacles = _world._free_drive.obstacles
	_check(not obstacles.pose_clear(wh.to_global(wh.SHED_RECT.get_center()), wh.rotation, null, [], true), "Free Drive obstacle blocks driving through warehouse shed")
	_check(not obstacles.pose_clear(wh.to_global(wh.RAMP_RECT.get_center()), wh.rotation, null, [], true), "Free Drive obstacle blocks driving through warehouse ramp")
	_check(obstacles.pose_clear(wh.to_global(Vector2(0, -wh.SIDE)), wh.rotation, null, [], true), "Road lane beside warehouse ramp stays clear for trucks")
	# Build 3D view across all four seasons and verify crate ramp seating height.
	var view := WorldView.new()
	view.model_lod_enabled = true
	root.add_child(view)
	for season in ["winter", "spring", "summer", "autumn"]:
		_world._set_season(season)
		await view.rebuild(_world.world_state)
		view.sync()
		var poses := _world.world_state.read_payloads()
		var found := false
		for p in poses:
			if p.id == crate.get_instance_id():
				found = p.support_kind == "warehouse" and is_equal_approx(p.height, Main.Warehouse.RAMP_HEIGHT_3D)
		_check(found, "Warehouse crate pose uses exact ramp deck height in %s" % season)
		var model: Node3D = view.payloads.get(crate.get_instance_id())
		_check(model != null and is_equal_approx(model.position.y, Main.Warehouse.RAMP_HEIGHT_3D), "3D warehouse crate rests at ramp deck height in %s" % season)
	# Verify smooth 3D height interpolation driven through a REAL StationHelpers
	# train transshipment slide (both wagon -> ramp and ramp -> wagon), with zero
	# static rebuilds.
	_world._helpers.set_process(false)
	var curve := Curve2D.new()
	curve.add_point(Vector2(100, 240))
	curve.add_point(Vector2(1100, 240))
	var track := preload("res://scripts/track.gd").new()
	track.use_curve(curve, false)
	_world.add_child(track)
	_world._tracks.append(track)
	var station := Main.Station.new()
	station.small = true
	station.snap_to(track, track.length() * 0.45, false)
	station.automatic_departure = true
	station.helpers = true
	_world.add_child(station)
	_world._stations.append(station)
	_world._station = station
	var train := Main.Train.new()
	train.network = _world._network
	train.track = track
	train.add_to_group("trains")
	_world.add_child(train)
	train.setup(track, Color("528b80"), 1)
	var stop_off: float = station.stop_offset_for(train)
	train.restore_parked(stop_off, 1.0, 1.0, train._car_spacing)
	train.stopped = true
	train._waiting_station = station
	train.set_process(false)
	_world._trains.append(train)
	_world._refresh_station_stops()
	await view.rebuild(_world.world_state)
	view.sync()
	var builds_before: int = view.geometry_builds
	# Unload direction: wagon (0.63 m) -> warehouse ramp (0.32 m) via StationHelpers.arrive().
	crate.place(train.cars[1], Vector2.ZERO, false)
	train.cars[1].load_item = crate
	_world._helpers.arrive(train, station)
	for _i in 120:
		_world._helpers._process(1.0 / 60.0)
		if crate.is_moving(): break
	_check(crate.is_moving() and crate.get_parent() == wh, "Real StationHelpers unload starts sliding crate from wagon to ramp")
	crate._settle.custom_step(0.0)
	view.sync()
	var h_start: float = _pose_height_for(crate)
	_check(is_equal_approx(h_start, Main.StationHelpers.WAGON_HEIGHT_3D), "Transship unload starts at wagon height 0.63 m (got %.3f)" % h_start)
	crate._settle.custom_step(0.5)
	view.sync()
	var h_mid: float = _pose_height_for(crate)
	var mid_model: Node3D = view.payloads.get(crate.get_instance_id())
	_check(h_mid > Main.Warehouse.RAMP_HEIGHT_3D + 0.05 and h_mid < Main.StationHelpers.WAGON_HEIGHT_3D - 0.05, "Transship unload interpolates PayloadPose.height smoothly mid-slide (got %.3f)" % h_mid)
	_check(mid_model != null and is_equal_approx(mid_model.position.y, h_mid), "3D crate model glides at interpolated height mid-unload")
	for _i in 120:
		_world._helpers._process(1.0 / 60.0)
		if crate.is_moving(): crate._settle.custom_step(1.0)
	view.sync()
	var h_end: float = _pose_height_for(crate)
	_check(crate.get_parent() == wh and is_equal_approx(h_end, Main.Warehouse.RAMP_HEIGHT_3D), "Transship unload lands at warehouse ramp height 0.32 m (got %.3f)" % h_end)
	_check(not view.needs_build(_world.world_state) and view.geometry_builds == builds_before, "Transship height slide triggers zero static 3D rebuilds")
	# Load direction: warehouse ramp (0.32 m) -> wagon (0.63 m) via StationHelpers.arrive().
	_world._helpers.arrive(train, station)
	for _i in 120:
		_world._helpers._process(1.0 / 60.0)
		if crate.is_moving(): break
	_check(crate.is_moving() and crate.get_parent() == wh, "Real StationHelpers load starts sliding crate from ramp to wagon")
	crate._settle.custom_step(0.0)
	view.sync()
	var h_rev_start: float = _pose_height_for(crate)
	_check(is_equal_approx(h_rev_start, Main.Warehouse.RAMP_HEIGHT_3D), "Transship load starts at ramp height 0.32 m (got %.3f)" % h_rev_start)
	crate._settle.custom_step(0.65)
	view.sync()
	var h_rev_mid: float = _pose_height_for(crate)
	_check(h_rev_mid > Main.Warehouse.RAMP_HEIGHT_3D + 0.05 and h_rev_mid < Main.StationHelpers.WAGON_HEIGHT_3D - 0.05, "Transship load interpolates height smoothly mid-slide (got %.3f)" % h_rev_mid)
	for _i in 120:
		_world._helpers._process(1.0 / 60.0)
		if crate.is_moving(): crate._settle.custom_step(1.0)
	_check(crate.get_parent() == train.cars[1], "Real StationHelpers load seats crate in train wagon")
	_check(not view.needs_build(_world.world_state) and view.geometry_builds == builds_before, "Reverse transship height slide triggers zero static 3D rebuilds")
	view.queue_free()
	await process_frame


## The glowing Free Drive bay: one live mesh, never a reason to rebuild.
## The driven vehicle alone turns its front wheels, leans and raises puffs; every
## other vehicle, and the driven one after the drive, is one plain mesh.
func _driving_feel_view_checks() -> void:
	_world = await TestSupport.fresh_world(self, _world)
	_world._traffic.set_process(false)
	_world._helpers.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(100, 400), Vector2(1300, 400)])])
	_world._roads.prepare_network()
	_world._traffic.adopt_network()
	var vehicles := {}
	for kind in ["car", "bus", Main.RoadKind.TRUCK, "other"]:
		var vehicle := Main.RoadCar.new()
		vehicle.kind = "car" if kind == "other" else kind
		vehicle.world = _world
		vehicle.road = 0
		vehicle.offset = 100.0 + 150.0 * vehicles.size()
		_world.add_child(vehicle)
		_world._cars.append(vehicle)
		vehicles[kind] = vehicle
	_world._traffic.adopt_network()
	var state := _world.world_state
	var drive = _world._free_drive
	for season in ["summer", "winter"]:
		_world._set_season(season)
		for baked in [true, false]:
			var view := WorldView.new()
			view.model_lod_enabled = baked
			root.add_child(view)
			await view.rebuild(state)
			view.sync(1.0 / 60.0)
			var builds := view.geometry_builds
			var before := WorldView.signature(state.read_geometry(), state.read_crossings(), view.options)
			for kind in ["car", "bus", Main.RoadKind.TRUCK]:
				await _driving_feel_vehicle(view, drive, vehicles, kind, "%s, %s, %s" % [kind, season, "LOD" if baked else "no LOD"], season, baked)
			_check(view.geometry_builds == builds and not view.needs_build(state) and WorldView.signature(state.read_geometry(), state.read_crossings(), view.options) == before,
				"Driving with live wheels, springs and puffs rebuilds nothing (%s, %s)" % [season, baked])
			if season == "summer": await _driving_feel_rebuild(view, drive, vehicles, baked)
			view.queue_free()
			await process_frame


## Live wheels and puffs across a rebuild of the view, and the looks of the live body.
func _driving_feel_rebuild(view: WorldView, drive, vehicles: Dictionary, baked: bool) -> void:
	var label := "LOD" if baked else "no LOD"
	var truck: Node2D = vehicles[Main.RoadKind.TRUCK]
	var id := truck.get_instance_id()
	var state := _world.world_state
	await view.rebuild(state)
	view.sync(1.0 / 60.0)
	_check(view.puffs == null, "A rebuild drops the puffs with their material (%s)" % label)
	var model: Node3D = view.models[id]
	var body: MeshInstance3D = model.get_child(0)
	var paint := StandardMaterial3D.new()
	if baked: model.set_meta("lod_level", 0)
	else: body.material_override = paint
	_world.request_free_drive_start(id)
	truck.position = Vector2(400, 620)
	truck.rotation = 0.0
	drive.gas_held = true
	var honest := true
	var waited := false
	for i in 120:
		drive.step(1.0 / 60.0)
		view.sync(1.0 / 60.0)
		if view.puffs == null: continue
		var alive := Array(view._puff_age).any(func(age): return age < 1.0)
		honest = honest and view.puffs.visible == alive
		waited = waited or not alive
	_check(honest and waited and view.puffs.visible, "The puffs are drawn only from the first one on (%s)" % label)
	for level in ([0, 1] if baked else [0]):
		model.set_meta("lod_level", level)
		view.model_lod._refresh_live_parts(model)
		var template: Dictionary = view.model_lod.steer_body_mesh(truck.kind, truck.color, level, baked)
		_check(body.mesh == template.mesh and body.material_override == template.material, "The live body wears its own material at LOD %d (%s)" % [level, label])
	model.set_meta("lod_level", 0)
	view.season = "winter"
	view.model_lod._refresh_live_parts(model)
	_check(body.mesh == view.model_lod.steer_body_mesh(truck.kind, truck.color, 0, baked).mesh, "Winter reaches a body that is live already (%s)" % label)
	view.season = "summer"
	view.model_lod._refresh_live_parts(model)
	# A turned and unevenly scaled body must not skew its wheels.
	var straight := body.transform
	body.transform = Transform3D(Basis(Vector3.UP, 0.5) * Basis.from_scale(Vector3(1.0, 1.0, 1.6)), Vector3.ZERO)
	view.model_lod.set_steering(model, truck.color, 0.4)
	var square := true
	for wheel in model.get_meta("steer_wheels"):
		var axes: Basis = wheel.transform.basis
		square = square and absf(axes.x.normalized().dot(axes.z.normalized())) < 0.001 and absf(axes.x.normalized().dot(Basis(Vector3.UP, 0.1).x)) > 0.999
	_check(square, "The wheels turn with the body and keep their shape (%s)" % label)
	body.transform = straight
	var old := view.puffs
	await view.rebuild(state)
	view.sync(1.0 / 60.0)
	await process_frame
	model = view.models[id]
	_check(not is_instance_valid(old) and view.puffs != old and view._driven_id == id and model.has_meta("steer_wheels"), "A rebuild on the way renews the puffs and keeps the wheels live (%s)" % label)
	# The drive ends while the view cannot sync.
	_world.request_free_drive_stop()
	await view.rebuild(state)
	view.sync(1.0 / 60.0)
	model = view.models[id]
	body = model.get_child(0)
	_check(not model.has_meta("steer_wheels") and not model.get_meta("steer_on", false) and view._driven_id == 0 and view.puffs == null, "A drive ended during a rebuild leaves no live wheels behind (%s)" % label)
	if not baked: _check(body.material_override == paint, "The plain body gets its own material back (%s)" % label)


func _driving_feel_vehicle(view: WorldView, drive, vehicles: Dictionary, kind: String, label: String, season: String, baked: bool) -> void:
	var car: Node2D = vehicles[kind]
	var id := car.get_instance_id()
	var model: Node3D = view.models[id]
	var body: MeshInstance3D = model.get_child(0)
	var other: Node3D = view.models[vehicles.other.get_instance_id()]
	if baked: view.model_lod._set_mesh(body, kind, car.color, 0)
	var plain: Mesh = body.mesh
	var plain_transform := body.transform
	# The lamps are a node of their own, made when first lit.
	var meshes := func() -> int: return model.get_children().filter(func(child): return child is MeshInstance3D).size()
	var children: int = meshes.call()
	var other_children := other.get_child_count()
	var levels: Array = [0, 1, 2] if baked else [0]
	var parts := func() -> Array: return model.get_children().filter(func(child): return child is MeshInstance3D and child.visible)
	var triangles := func(mesh: Mesh) -> int: return mesh.surface_get_array_index_len(0) / 3 if mesh.surface_get_array_index_len(0) > 0 else mesh.surface_get_array_len(0) / 3
	_check(parts.call().size() == 1, "A vehicle nobody drives is one mesh (%s)" % label)
	# Near the camera, where the wheels and the puffs are shown.
	if baked: model.set_meta("lod_level", 0)
	_world.request_free_drive_start(id)
	car.position = Vector2(500, 620)
	car.rotation = 0.0
	drive.gas_held = true
	for i in 100:
		drive.steer_input = 1.0 if i > 75 else 0.0
		drive.step(1.0 / 60.0)
		view.sync(1.0 / 60.0)
	_check(car.steer_visual > 0.4 and car.susp_roll > deg_to_rad(1.5), "Fixture: the vehicle turns right (%s, %.2f, %.3f at %.0f)" % [label, car.steer_visual, car.susp_roll, drive.drive_speed])
	for level in levels:
		if baked:
			model.set_meta("lod_level", level)
			view.model_lod._refresh_live_parts(model)
		var shown: Array = parts.call()
		if level == 2:
			_check(shown.size() == 1, "Far away the driven vehicle is one mesh too (%s)" % label)
			continue
		_check(shown.size() == 3 and shown[1].mesh == shown[2].mesh and shown[1].cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "The driven vehicle has a body and two wheels at LOD %d (%s)" % [level, label])
		var ahead: Array = []
		for wheel in shown.slice(1):
			# The tyre rolls along the wheel's own X axis; the left one is turned about.
			var along: Vector3 = wheel.transform.basis.x.normalized() * signf(wheel.transform.basis.x.x)
			ahead.append(along)
			_check(wheel.position.x > 0.1 and absf(wheel.position.y - 0.13) < 0.07, "A front wheel sits on the front axle (%s, %v)" % [label, wheel.position])
		_check(ahead[0].z > 0.3 and ahead[0].is_equal_approx(ahead[1]) and shown[1].position.z < -0.1 and shown[2].position.z > 0.1, "Steering right turns the front of both tyres right at LOD %d (%s, %v)" % [level, label, ahead[0]])
		var wheel_box: AABB = shown[2].mesh.get_aabb()
		_check(wheel_box.get_center().length() < 0.05 and wheel_box.size.x > wheel_box.size.z * 1.5, "The wheel turns about its own middle at LOD %d (%s, %s)" % [level, label, wheel_box])
		if kind == "car" and baked:
			var whole: Mesh = view.model_lod._base_mesh(kind, car.color, level, 0, -1).mesh
			_check(triangles.call(whole) == triangles.call(shown[0].mesh) + 2 * triangles.call(shown[1].mesh), "Cutting the wheels off the car loses no triangle at LOD %d" % level)
	model.set_meta("lod_level", 0)
	view.model_lod._refresh_live_parts(model)
	if season == "winter" and kind != "car":
		var arrays: Array = body.mesh.surface_get_arrays(0)
		var top := -INF
		var brightest := 0.0
		for i in arrays[Mesh.ARRAY_VERTEX].size(): top = maxf(top, arrays[Mesh.ARRAY_VERTEX][i].y)
		for i in arrays[Mesh.ARRAY_VERTEX].size():
			if arrays[Mesh.ARRAY_VERTEX][i].y > top - 0.03: brightest = maxf(brightest, arrays[Mesh.ARRAY_COLOR][i].b)
		_check(brightest > 0.85, "The roof keeps its snow while driven (%s, %.2f)" % [label, brightest])
	if kind == "bus":
		view.model_lod.set_bus_doors(model, car.color, 0.5)
		var open_parts: Array = parts.call()
		_check(open_parts.size() == 5 and body.mesh == view.model_lod.bus_open_mesh(car.color, 0, true).mesh, "A driven bus opens its doors with the wheels still turned (%s)" % label)
		view.model_lod.set_bus_doors(model, car.color, 0.0)
		_check(parts.call().size() == 3, "Shut doors leave the body and the wheels (%s)" % label)
	# The body leans, the camera's frame does not.
	var pose = view.pose_for(id)
	var steady: Transform3D = view.pose_frame(pose)
	_check(steady.basis.y.is_equal_approx(Vector3.UP) and model.transform.basis.y.angle_to(Vector3.UP) > deg_to_rad(1.4)
		and model.transform.basis.y.dot(steady.basis.z) < 0.0, "In a right turn the body leans left while the pose stays upright (%s)" % label)
	_check((model.transform * Vector3(0, WorldView.AXLE_HEIGHT, 0)).distance_to(steady * Vector3(0, WorldView.AXLE_HEIGHT, 0)) < 0.025, "The body leans about the height of its axles (%s)" % label)
	_check(view.puffs != null and view.puffs.visible and view.puffs.multimesh.instance_count <= 8 and view.puffs.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "Soft ground raises at most eight puffs without a shadow (%s)" % label)
	_check(other.get_child_count() == other_children and other.transform.basis.y.is_equal_approx(Vector3.UP), "The other cars stay plain and level (%s, %d)" % [label, other.get_child_count()])
	drive.steer_input = 0.0
	car.position = Vector2(900, 413)
	car.rotation = 0.0
	for i in 40:
		drive.step(1.0 / 60.0)
		view.sync(1.0 / 60.0)
	_check(car.surface_kind == &"asphalt" and not view.puffs.visible, "Asphalt raises none (%s, %s, %v)" % [label, car.surface_kind, car.position])
	car.position = Vector2(500, 620)
	for i in 40:
		drive.step(1.0 / 60.0)
		view.sync(1.0 / 60.0)
	_check(view.puffs.visible, "Back on soft ground they fly again (%s)" % label)
	_world.request_free_drive_stop()
	view.sync(1.0 / 60.0)
	await process_frame
	if baked: view.model_lod._set_mesh(body, kind, car.color, 0)
	_check(not view.puffs.visible and meshes.call() == children + (2 if kind == "bus" else 0) and parts.call().size() == 1 and body.mesh == plain and body.transform == plain_transform,
		"After the drive the plain vehicle is back and the puffs are gone (%s, %d of %d)" % [label, meshes.call(), children])
	_check(model.transform.basis.y.is_equal_approx(Vector3.UP), "And it stands level (%s)" % label)


func _service_bay_view_checks() -> void:
	_world = await TestSupport.fresh_world(self, _world)
	_world._traffic.set_process(false)
	_world._helpers.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(100, 400), Vector2(1300, 400)])])
	_world._roads.prepare_network()
	_world._traffic.adopt_network()
	var stop := Main.BusStop.new()
	var ramp := Main.Warehouse.new()
	for feature in [stop, ramp]:
		feature.world = _world
		_world.add_child(feature)
		_check(feature.place_near(Vector2(400 if feature == stop else 1000, 440)), "Bay fixture places a %s" % feature.kind)
		_world._features.append(feature)
	var vehicles := {}
	for kind in ["bus", Main.RoadKind.TRUCK, "car"]:
		var vehicle := Main.RoadCar.new()
		vehicle.kind = kind
		vehicle.world = _world
		vehicle.road = 0
		vehicle.offset = 100.0 + 150.0 * vehicles.size()
		_world.add_child(vehicle)
		_world._cars.append(vehicle)
		vehicles[kind] = vehicle
	_world._traffic.adopt_network()
	var state := _world.world_state
	var view := WorldView.new()
	view.model_lod_enabled = true
	root.add_child(view)
	await view.rebuild(state)
	view.sync()
	var builds := view.geometry_builds
	var before := WorldView.signature(state.read_geometry(), state.read_crossings(), view.options)
	_check(view.service_bay_pad == null, "Without Free Drive there is no bay mesh at all")
	var near_box := WorldView.ServiceBayArt.mesh(false, WorldView.SCALE).get_aabb()
	var ready_box := WorldView.ServiceBayArt.mesh(true, WorldView.SCALE).get_aabb()
	# The driven bus hides the lane ahead, so its approach needs a mark over the roof.
	_check(near_box.end.y > Main.FreeDrive.Obstacles.BUS_HEIGHT and is_zero_approx(ready_box.size.y), "Only an approached bay has an arrow above the bus roof: %s, %s" % [near_box, ready_box])
	var drive = _world._free_drive
	for kind in ["bus", Main.RoadKind.TRUCK]:
		var place: Node2D = stop if kind == "bus" else ramp
		var wrong: Node2D = ramp if kind == "bus" else stop
		var bay := place.to_global(Vector2(0, -place.SIDE))
		_world.request_free_drive_start(vehicles[kind].get_instance_id())
		var looks: Array = []
		for ahead in [220.0, 110.0, 30.0]:
			vehicles[kind].position = bay - Vector2(ahead, 0)
			vehicles[kind].rotation = 0.0
			drive.drive_speed = 0.0
			drive.step(1.0 / 60.0)
			view.sync()
			var pad: MeshInstance3D = view.service_bay_pad
			if pad == null or not pad.visible: looks.append("")
			else:
				looks.append("ready" if pad.mesh == WorldView.ServiceBayArt.mesh(true, WorldView.SCALE) else "near")
				_check(pad.position.is_equal_approx(WorldView.point(bay, WorldView.SERVICE_BAY_HEIGHT)) and pad.mesh.get_surface_count() == 1
					and pad.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and pad.mesh.surface_get_material(0).shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED,
					"The %s bay is one flat unshaded surface on the lane" % kind)
		_check(looks == ["", "near", "ready"], "The %s bay appears, then turns ready: %s" % [kind, looks])
		vehicles[kind].position = wrong.to_global(Vector2(0, -wrong.SIDE))
		drive.step(1.0 / 60.0)
		view.sync()
		_check(not view.service_bay_pad.visible, "A %s sees no bay at a %s" % [kind, wrong.kind])
		vehicles[kind].position = bay
		drive.step(1.0 / 60.0)
		view.sync()
		_check(view.service_bay_pad.visible, "The %s bay shows again" % kind)
		_check(WorldView.signature(state.read_geometry(), state.read_crossings(), view.options) == before and not view.needs_build(state), "The %s bay stays out of the rebuild signature" % kind)
		_world.request_free_drive_stop()
		view.sync()
		_check(not view.service_bay_pad.visible, "The bay goes out with the end of Free Drive (%s)" % kind)
	_world.request_free_drive_start(vehicles.car.get_instance_id())
	for place in [stop, ramp]:
		vehicles.car.position = place.to_global(Vector2(0, -place.SIDE))
		drive.step(1.0 / 60.0)
		view.sync()
		_check(not view.service_bay_pad.visible, "A car sees no bay at a %s" % place.kind)
	_world.request_free_drive_stop()
	view.sync()
	_check(view.geometry_builds == builds, "The live bay causes no static rebuild")
	# A rebuild from another reason, with the bay shown and with it gone since.
	var old_bay := stop.to_global(Vector2(0, -stop.SIDE))
	_world.request_free_drive_start(vehicles.bus.get_instance_id())
	vehicles.bus.position = old_bay
	vehicles.bus.rotation = 0.0
	drive.step(1.0 / 60.0)
	view.sync()
	await view.rebuild(state)
	view.sync()
	await process_frame
	var pads := func() -> Array: return view.get_children().filter(func(child): return child is MeshInstance3D and child.mesh in [WorldView.ServiceBayArt.mesh(true, WorldView.SCALE), WorldView.ServiceBayArt.mesh(false, WorldView.SCALE)])
	_check(is_instance_valid(view.service_bay_pad) and view.service_bay_pad.visible and pads.call() == [view.service_bay_pad], "A rebuild keeps exactly one shown bay")
	await view.rebuild(state)
	_world.request_free_drive_stop()
	view.sync()
	await process_frame
	_check(pads.call().all(func(pad): return not pad.visible), "No bay stays behind when the drive ended during a rebuild")
	_world.request_free_drive_start(vehicles.bus.get_instance_id())
	vehicles.bus.position = old_bay
	drive.step(1.0 / 60.0)
	view.sync()
	_check(is_instance_valid(view.service_bay_pad) and view.service_bay_pad.visible, "The next drive shows the bay again")
	_world.request_free_drive_stop()
	# The shared shape is cached: neither the arrow nor another scale may leak into it.
	var art := WorldView.ServiceBayArt
	var points: int = art.shape(false).points.size()
	_check(points == art.shape(false).colors.size() and is_equal_approx(art.mesh(false, 1.0).get_aabb().size.x * WorldView.SCALE, art.mesh(false, WorldView.SCALE).get_aabb().size.x) and art.shape(false).points.size() == points,
		"Bay meshes of two scales differ and leave the flat shape alone")
	view.queue_free()
	await process_frame


func _pose_height_for(item: Node2D) -> float:
	for p in _world.world_state.read_payloads():
		if p.id == item.get_instance_id(): return p.height
	return -1.0


func _crate_wish_view_checks() -> void:
	_world = await TestSupport.fresh_world(self, _world)
	var view := WorldView.new()
	view.model_lod_enabled = true
	root.add_child(view)
	var state := _world.world_state
	await view.rebuild(state, true)
	var builds_before: int = view.geometry_builds
	var sig_before: Array = WorldView.signature(state.read_geometry(), state.read_crossings(), view.options)
	# Appear with "crate".
	state.crate_wishes = [{"id": 101, "position": Vector2(200, 120), "height": 2.25, "spec": "crate", "celebration": -1.0}]
	state.crate_wish_revision += 1
	view.sync()
	_check(view._crate_wish_nodes.size() == 1 and view._wish_slots.has("crate"), "3D crate wish bubble uses shared wish atlas slot for crate")
	_check(view.geometry_builds == builds_before and not view.needs_build(state) and WorldView.signature(state.read_geometry(), state.read_crossings(), view.options) == sig_before,
		"Showing 3D crate wish triggers zero static rebuilds")
	# Switch to Christmas "crate_gift".
	state.crate_wishes = [{"id": 101, "position": Vector2(200, 120), "height": 2.25, "spec": "crate_gift", "celebration": -1.0}]
	state.crate_wish_revision += 1
	view.sync()
	_check(view._crate_wish_nodes.size() == 1 and view._wish_slots.has("crate_gift"), "3D Christmas crate wish bubble uses shared wish atlas slot for crate_gift")
	_check(view.geometry_builds == builds_before, "Switching crate wish to crate_gift triggers zero static rebuilds")
	# Switch to celebration.
	state.crate_wishes = [{"id": 101, "position": Vector2(200, 120), "height": 2.25, "spec": "", "celebration": 0.4}]
	state.crate_wish_revision += 1
	view.sync()
	var cel_node: Node3D = view._crate_wish_nodes.get("c:101")
	_check(cel_node != null and cel_node.get_child_count() > 0, "3D crate wish celebration spawns rising golden sparkles")
	_check(view.geometry_builds == builds_before, "3D crate wish celebration triggers zero static rebuilds")
	# Clear.
	state.crate_wishes = []
	state.crate_wish_revision += 1
	view.sync()
	_check(view._crate_wish_nodes.is_empty() and view.geometry_builds == builds_before, "Clearing 3D crate wish cleans up nodes with zero static rebuilds")
	# Rebuild while a live crate wish is STILL active replaces the old node cleanly without duplicates.
	state.crate_wishes = [{"id": 102, "position": Vector2(100, 80), "height": 1.75, "spec": "crate", "celebration": -1.0}]
	state.crate_wish_revision += 1
	view.sync()
	var node_before: Node3D = view._crate_wish_nodes.get("w:102")
	_check(view._crate_wish_nodes.size() == 1 and view._crate_wish_root.get_child_count() == 1 and node_before != null, "Live crate wish created before rebuild")
	await view.rebuild(state, false)
	var node_after: Node3D = view._crate_wish_nodes.get("w:102")
	_check(view._crate_wish_nodes.size() == 1 and view._crate_wish_root.get_child_count() == 1 and node_after != null and node_after != node_before,
		"WorldView rebuild replaces live crate wish node cleanly without leaks or duplicates")
	state.crate_wishes = []
	state.crate_wish_revision += 1
	view.sync()
	_check(view._crate_wish_nodes.is_empty() and view._crate_wish_root.get_child_count() == 0, "Clearing crate wish after rebuild removes all nodes")
	view.queue_free()
	await process_frame
