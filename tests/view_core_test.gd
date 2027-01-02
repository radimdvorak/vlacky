extends "res://tests/view_suite_base.gd"
## ZĂˇkladnĂ­ 3D, synchronizace, pĹ™ejezdy a scene pohledy.

const ViewMode := preload("res://scripts/view3d/view_mode.gd")
const WorldView := preload("res://scripts/view3d/world_view.gd")
const Scenery := preload("res://scripts/view3d/scenery.gd")
const Infrastructure := preload("res://scripts/view3d/infrastructure.gd")
const RenderOptions := preload("res://scripts/view3d/render_options.gd")
const Probe := preload("res://scripts/cpu_probe.gd")
const TrafficLights := preload("res://scripts/traffic_lights.gd")
const DetailModels := preload("res://scripts/view3d/detail_models.gd")
const CharacterModels := preload("res://scripts/view3d/character_models.gd")
const SignModels := preload("res://scripts/view3d/sign_models.gd")
const TrafficLightModels := preload("res://scripts/view3d/traffic_light_models.gd")
const RailSignalModels := preload("res://scripts/view3d/rail_signal_models.gd")
const VehiclePick := preload("res://scripts/view3d/vehicle_pick.gd")
const ChristmasModels := preload("res://scripts/view3d/christmas_models.gd")
const SnowmanModels := preload("res://scripts/view3d/snowman_models.gd")


class _StubGeom extends RefCounted:
	var season := "summer"


class _FakeTrack extends RefCounted:
	var id := 7
	var closed := false

	func length() -> float:
		return 240.0


class _FakeTunnelFeature extends RefCounted:
	var track_id := 7
	var offset := 120.0
	var half_length := 50.0


## Straight elevated track for the winding checks: sample along +X at a constant height.
class _StraightInfra extends Infrastructure:
	func sample(id: int, offset: float) -> Transform2D:
		return Transform2D(0.0, Vector2(offset, 0.0))

	func rail_height(id: int, offset: float) -> float:
		return 0.5

	func road_height(id: int, offset: float) -> float:
		return 0.5


## The straight ramp beside a ground road: road `low_road` lies at height 0,
## after keeping the ramp's height for its first `drop_at` units.
class _BesideInfra extends _StraightInfra:
	var low_road := 0
	var drop_at := 0.0

	func road_height(id: int, offset: float) -> float:
		return 0.0 if id == low_road and offset >= drop_at else 0.5


## Roads whose heights come from `profile` of the offset, with no bridges.
class _ProfileInfra extends Infrastructure:
	var profile: Callable

	func road_height(_id: int, offset: float) -> float:
		return profile.call(offset)


## A world with one rail bridge over track 0, deck from 300 to 400.94 units.
class _RailBridgeState extends "res://scripts/world_state.gd":
	func read_geometry() -> Geometry:
		var result := super()
		var bridge := FeatureData.new()
		bridge.kind = "bridge"
		bridge.track_id = tracks[0].get_instance_id()
		bridge.offset = 350.47
		bridge.half_length = 50.47
		bridge.transform = tracks[0].global_transform * tracks[0].curve.sample_baked_with_rotation(350.47)
		result.features.append(bridge)
		return result


## Curved track (arc of radius 600 map units) for the tunnel lining diagonal check.
class _CurvedInfra extends Infrastructure:
	func sample(id: int, offset: float) -> Transform2D:
		var angle := offset / 600.0
		return Transform2D(angle, Vector2(sin(angle) * 600.0, (1.0 - cos(angle)) * 600.0))

	func rail_height(id: int, offset: float) -> float:
		return 0.5

	func road_height(id: int, offset: float) -> float:
		return 0.5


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
	_group_begin("_rail_signal_view_checks")
	await _rail_signal_view_checks()
	_group_end()
	_group_begin("_bridge_post_view_checks")
	await _bridge_post_view_checks()
	_group_end()
	_group_begin("_warehouse_view_checks")
	await _warehouse_view_checks()
	_winding_checks()
	await _road_visibility_checks()
	await _ramp_layer_checks()
	_group_end()
	_group_begin("_service_bay_view_checks")
	await _service_bay_view_checks()
	_group_end()
	_group_begin("_lift_view_checks")
	await _lift_view_checks()
	_group_end()
	_group_begin("_driving_feel_view_checks")
	await _driving_feel_view_checks()
	_group_end()
	_group_begin("_drive_track_view_checks")
	await _drive_track_view_checks()
	_group_end()
	_group_begin("_drive_pile_view_checks")
	await _drive_pile_view_checks()
	_group_end()
	_group_begin("_car_wash_view_checks")
	await _car_wash_view_checks()
	_group_end()
	_group_begin("_drive_crop_view_checks")
	await _drive_crop_view_checks()
	await _season_during_first_build()
	_group_end()
	_group_begin("_crate_wish_view_checks")
	await _crate_wish_view_checks()
	_group_end()
	await _finish()


func _graphics_settings_checks() -> void:
	var settings := Main.GraphicsSettings
	var directory := OS.get_temp_dir().path_join("vlacky-graphics-check-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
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
		and kinds.LANDSCAPE_BUILDINGS == kinds.ROAD_BUILDINGS + ["playground", "garden", "observatory"] and preload("res://scripts/road_sidewalks.gd").BUILDING_KINDS == kinds.ROAD_BUILDINGS,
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


## Railway signals in 3D: LOD mast batches, snow in winter, the live
## arm and lamp following the aspect (never the rebuild signature),
## and the play tap on the arm reaching Main's signal facade.
func _rail_signal_view_checks() -> void:
	var state = _world.world_state
	var saved_season: String = state.season
	var saved_signals: Array = _world._train_signals.duplicate(true)
	var track = _world._tracks[0]
	# Stand the signal on the fixture track where its post is clear.
	for fraction in [0.3, 0.1, 0.5, 0.7, 0.9]:
		var at: float = track.length() * fraction
		_world._train_signals = [{"at": track.curve.sample_baked(at), "heading": track.curve.sample_baked_with_rotation(at).x.normalized()}]
		_world._rail_signals.resolve()
		if not state.rail_signal_marks.is_empty(): break
	var uid: int = int(state.rail_signal_marks[0].uid)
	var view := WorldView.new()
	view.model_lod_enabled = true
	_world.add_child(view)
	await view.rebuild(state)
	view.sync()
	var rig: Dictionary = view._rail_signal_rig
	var lods: Array = []
	for instance in view.static_root.find_children("*", "MultiMeshInstance3D", true, false):
		if instance.has_meta("rail_signal_lod"): lods.append(int(instance.get_meta("rail_signal_lod")))
	var entries: Array = rig.get("entries", [])
	_check(entries.size() == 1 and 0 in lods and 1 in lods, "Railway signal builds LOD 0 and LOD 1 mast batches with one live arm")
	_check(view.find_children("*", "OmniLight3D", true, false).is_empty() and view.find_children("*", "SpotLight3D", true, false).is_empty(), "The signal lamp adds no dynamic light nodes")
	var winter_vertices := -1
	var summer_vertices := -1
	for season in ["spring", "summer", "autumn", "winter"]:
		_world._set_season(season)
		await view.rebuild(state)
		view.sync()
		var key := "rail_signal/mast/0/%s" % (season == "winter")
		if view._rail_signal_meshes.has(key):
			var vertices := _tl_mesh_vertices(view._rail_signal_meshes[key])
			if season == "winter": winter_vertices = vertices
			else: summer_vertices = vertices
	_check(summer_vertices > 0 and winter_vertices > summer_vertices, "All four seasons build; the winter signal carries the extra snow geometry")
	await view.rebuild(state)
	view.sync()
	rig = view._rail_signal_rig
	entries = rig.get("entries", [])
	var entry: Dictionary = entries[0]
	var pivot: Node3D = entry.pivot
	var lamp: MeshInstance3D = entry.lamp
	var mats: Array = rig.get("lamp_mats", [])
	var signature_before: Array = WorldView.signature(state.read_geometry(), state.read_crossings(), view.options)
	var builds_before: int = view.geometry_builds
	state.rail_signal_clock = 10.0
	state.rail_signal_aspects[uid] = {"green": true, "from_green": false, "changed_at": 9.0}
	view.sync()
	_check(absf(pivot.rotation.z + PI * 0.25) < 0.02 and lamp.material_override == mats[1], "Green aspect raises the 3D arm 45 degrees with a green lamp")
	state.rail_signal_aspects[uid] = {"green": true, "from_green": false, "changed_at": 9.8}
	view.sync()
	_check(absf(pivot.rotation.z + PI * 0.125) < 0.06, "The arm eases smoothly over 0.4 s (half-way at 0.2 s)")
	state.rail_signal_aspects[uid] = {"green": false, "from_green": true, "changed_at": 9.0}
	view.sync()
	_check(absf(pivot.rotation.z) < 0.02 and lamp.material_override == mats[0], "Red aspect lowers the arm horizontal with a red lamp")
	_check(WorldView.signature(state.read_geometry(), state.read_crossings(), view.options) == signature_before and view.geometry_builds == builds_before and not view.needs_build(state), "Live aspects never enter the rebuild signature and never rebuild the world")
	# The play tap: the arm under the tap, through the real camera.
	view.camera.global_position = pivot.global_position + Vector3(0.4, 0.5, 1.6)
	view.camera.look_at(pivot.global_position, Vector3.UP)
	view.camera.current = true
	await process_frame
	await process_frame
	var tip: Vector3 = pivot.to_global(Vector3(-RailSignalModels.ARM_LEN * 0.6, 0, 0))
	var screen_point: Vector2 = view.camera.unproject_position(tip)
	var play: Dictionary = VehiclePick.pick_play(view, screen_point)
	_check(play.get("kind") == "signal" and int(play.get("id", -1)) == 0, "A tap on the 3D arm picks the signal")
	_check(_world.request_rail_signal_toggle(0) and _world._rail_signals.mode_of(uid) in [1, 2], "The 3D tap facade flips the shown aspect by hand")
	view.camera.current = false
	view.queue_free()
	_world._train_signals = saved_signals
	_world._rail_signals.resolve()
	_world._set_season(saved_season)
	await process_frame


## Stage D: 3D pedestrian signals at a linked zebra of a signalized
## crossroads â€” static LOD 0/1 batches, the two shared figure lens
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
	await _switch_route_overlay_checks()
	await _switch_band_checks()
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
## The gold route rails of a switch in 3D: built with the world, moved
## by the junction's blade position in sync() without any rebuild, and
## gone with an inactive or erased switch.
func _switch_route_overlay_checks() -> void:
	_world = await TestSupport.fresh_world(self, _world)
	_world._traffic.set_process(false)
	var state = _world.world_state
	var stem := Main.Track.new()
	_world._track_layer.add_child(stem)
	stem.points = PackedVector2Array([Vector2(200, 430), Vector2(1150, 430)])
	stem.finalize(false)
	var branch := Main.Track.new()
	_world._track_layer.add_child(branch)
	branch.points = PackedVector2Array([Vector2(800, 430), Vector2(950, 300), Vector2(1150, 200)])
	branch.finalize(false)
	_world._tracks.assign([stem, branch])
	var junction = preload("res://scripts/rail_junction.gd").new()
	junction.position = Vector2(800, 430)
	junction.ports = [
		{"track": stem, "offset": 600.0, "direction": -1.0, "tangent": Vector2.LEFT, "origin": stem},
		{"track": stem, "offset": 600.0, "direction": 1.0, "tangent": Vector2.RIGHT, "origin": stem},
		{"track": branch, "offset": 0.0, "direction": 1.0, "tangent": Vector2(150, -130).normalized(), "origin": branch}]
	_world.add_child(junction)
	_world._switches.append(junction)
	_world._network.refresh()
	# A stream under the junction lifts the stem onto a bridge deck, so
	# the gold rails must ride the ramp, not the ground.
	_world._streams.replace([PackedVector2Array([Vector2(790, 300), Vector2(810, 560)])])
	_world._streams.refresh()
	var view := WorldView.new()
	_world.add_child(view)

	await view.rebuild(state)
	view.sync(1.0 / 60.0)
	var routes: Dictionary = view._switch_routes.get(junction.get_instance_id(), {})
	_check(not routes.is_empty() and routes.stem.visible and routes.straight.visible and not routes.branch.visible, "Gold rails show the stem and the straight route at start")
	var gold_arrays: Array = routes.stem.mesh.surface_get_arrays(0)
	var gold_vertices: PackedVector3Array = gold_arrays[Mesh.ARRAY_VERTEX]
	var gold_top := -INF
	for vertex in gold_vertices: gold_top = maxf(gold_top, vertex.y)
	var ramp_top := 0.0
	var stem_id: int = stem.get_instance_id()
	for step in int(WorldView.SWITCH_ROUTE_REACH * 0.5 / 6.0) + 1:
		ramp_top = maxf(ramp_top, view.infrastructure.rail_height(stem_id, 600.0 - WorldView.SWITCH_ROUTE_REACH * 0.5 * float(step) / maxf(1.0, WorldView.SWITCH_ROUTE_REACH * 0.5 / 6.0)))
	_check(gold_top > 0.3 and absf(gold_top - (ramp_top + WorldView.RAIL_HEAD_HEIGHT + 0.012)) < 0.02, "Gold rails follow the bridge ramp height (top %.3f vs rail %.3f)" % [gold_top, ramp_top])
	var signature_before: Array = WorldView.signature(state.read_geometry(), state.read_crossings(), view.options)
	var builds: int = view.geometry_builds
	junction.selected = 2
	junction._process(1.0)
	view.sync(1.0 / 60.0)
	var branch_material: StandardMaterial3D = routes.branch.material_override as StandardMaterial3D
	_check(view.geometry_builds == builds and WorldView.signature(state.read_geometry(), state.read_crossings(), view.options) == signature_before and routes.branch.visible and not routes.straight.visible and is_equal_approx(branch_material.albedo_color.a, 1.0), "Flipping the switch moves the gold to the branch without a rebuild")
	junction.selected = 1
	junction._process(0.1)
	view.sync(1.0 / 60.0)
	var straight_material: StandardMaterial3D = routes.straight.material_override as StandardMaterial3D
	_check(routes.straight.visible and routes.branch.visible and absf(straight_material.albedo_color.a - 0.5) < 0.06 and absf(branch_material.albedo_color.a - 0.5) < 0.06, "Mid-flip both routes crossfade (%.2f / %.2f)" % [straight_material.albedo_color.a, branch_material.albedo_color.a])
	junction._process(1.0)
	view.sync(1.0 / 60.0)
	junction.active = false
	view.sync(1.0 / 60.0)
	_check(not routes.root.visible, "An inactive switch hides its gold rails")
	junction.active = true
	view.sync(1.0 / 60.0)
	_check(routes.root.visible and routes.straight.visible and not routes.branch.visible, "A reactivated switch shows its gold rails again")
	_world._switches.erase(junction)
	await view.rebuild(state)
	_check(not view._switch_routes.has(junction.get_instance_id()), "An erased switch loses its gold rails on rebuild")
	view.queue_free()
	await process_frame


## The 2D gold band of a switch: at a normal zoom it is 26 units wide with a
## 3-unit edge; zooming out widens it (once) so it stays readable on screen,
## and at rest the overlay is not redrawn.
func _switch_band_checks() -> void:
	_world = await TestSupport.fresh_world(self, _world)
	_world._traffic.set_process(false)
	var stem := Main.Track.new()
	_world._track_layer.add_child(stem)
	stem.points = PackedVector2Array([Vector2(200, 430), Vector2(1150, 430)])
	stem.finalize(false)
	var branch := Main.Track.new()
	_world._track_layer.add_child(branch)
	branch.points = PackedVector2Array([Vector2(800, 430), Vector2(950, 300), Vector2(1150, 200)])
	branch.finalize(false)
	_world._tracks.assign([stem, branch])
	var junction = preload("res://scripts/rail_junction.gd").new()
	junction.position = Vector2(800, 430)
	junction.ports = [
		{"track": stem, "offset": 600.0, "direction": -1.0, "tangent": Vector2.LEFT, "origin": stem},
		{"track": stem, "offset": 600.0, "direction": 1.0, "tangent": Vector2.RIGHT, "origin": stem},
		{"track": branch, "offset": 0.0, "direction": 1.0, "tangent": Vector2(150, -130).normalized(), "origin": branch}]
	_world.add_child(junction)
	_world._switches.append(junction)
	_world._network.refresh()
	junction._process(1.0)
	var tiny: Vector2 = junction._band_size_for(0.05)
	_check(junction._band_size_for(2.5) == Vector2(26, 3) and tiny.x >= 26.0 and tiny.x + tiny.y * 2.0 <= 57.0, "Gold band size is 26+3 at a normal zoom and never wider than 1.5x the ballast (tiny zoom %.0f+2x%.0f)" % [tiny.x, tiny.y])
	var draws := [0]
	junction._overlay.draw.connect(func(): draws[0] += 1)
	_world._set_view_anchor(junction.position, Vector2(640, 360), 1.4)
	for i in 30:
		await process_frame
		if junction._band_size == Vector2(26, 3) and draws[0] > 0:
			break
	var settled: int = draws[0]
	_world._set_view_anchor(junction.position, Vector2(640, 360), 0.4)
	for i in 60:
		await process_frame
		if junction._band_size.x > 26.0:
			break
	var far_size: Vector2 = junction._band_size
	for i in 3:
		await process_frame
	_check(far_size.x * 0.4 >= 10.5 and far_size.y * 0.4 >= 1.4 and far_size.x + far_size.y * 2.0 <= 57.0, "Zooming out to 0.4 widens the gold band to about 11 screen px with a 1.5 px edge (%.0f+2x%.0f units)" % [far_size.x, far_size.y])
	_check(draws[0] == settled + 1, "A zoom change redraws the gold band exactly once (%d -> %d)" % [settled, draws[0]])
	for i in 10:
		await process_frame
		junction._process(0.016)
		junction.set_band_zoom(_world._camera.zoom.x)
	_check(draws[0] == settled + 1 and junction._band_size == far_size, "The gold band is not redrawn at rest (%d draws)" % draws[0])
	_world._set_view_anchor(junction.position, Vector2(640, 360), 1.4)
	for i in 60:
		await process_frame
		if junction._band_size == Vector2(26, 3):
			break
	for i in 3:
		await process_frame
	_check(junction._band_size == Vector2(26, 3) and draws[0] == settled + 2, "Zooming back in restores the 26+3 band with one more redraw (%d draws)" % draws[0])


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


## The tyre tracks of the driven vehicle: live samples that rebuild nothing and outlive a
## rebuild, a change between the map and 3D, and the drive.
func _drive_track_view_checks() -> void:
	_world = await TestSupport.fresh_world(self, _world)
	_world.set_process(false)
	var state := _world.world_state
	var tracks = _world._drive_tracks
	var map = _world._drive_tracks_2d
	for x in range(20, 30): _world._landscape.cells[Vector2i(x, 12)] = "field"
	var draw := func(from: Vector2, count: int, ground: int):
		tracks.lift()
		for i in count: tracks.drive(from + Vector2(i * 6.0, 0), Vector2.RIGHT, ground, false)
		tracks.lift()
	for season in ["summer", "winter"]:
		_world._set_season(season)
		tracks.step(0.0, season, state.generation)
		var view := WorldView.new()
		view.model_lod_enabled = true
		root.add_child(view)
		await view.rebuild(state)
		var builds := view.geometry_builds
		var before := WorldView.signature(state.read_geometry(), state.read_crossings(), view.options)
		view.sync(1.0 / 60.0)
		view.sync(1.0 / 60.0)
		var ribbon = view.drive_ribbon
		_check(ribbon != null and ribbon.writes == 0 and ribbon.chunks.all(func(chunk): return not chunk.visible), "Without tracks nothing is drawn or written (%s)" % season)
		draw.call(Vector2(200, 200), 60, tracks.MEADOW)
		view.sync(1.0 / 60.0)
		var chunk: MeshInstance3D = ribbon.chunks[0]
		_check(chunk.visible and chunk.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and ribbon.chunks.size() == 1 and ribbon.writes == tracks.next - tracks.first + 1, "Tracks appear in one mesh without a shadow (%s)" % season)
		_check(chunk.custom_aabb.position.y > -0.1 and absf(chunk.custom_aabb.get_center().z - 200.0 * WorldView.SCALE) < 0.1 and ribbon.HEIGHT < WorldView.WALKWAY_HEIGHT and ribbon.HEIGHT < WorldView.ROAD_SHOULDER_HEIGHT and ribbon.HEIGHT < view.options.water_layer_heights[0],
			"They lie below footpaths, roads and water (%s)" % season)
		var writes: int = ribbon.writes
		for i in 30: view.sync(1.0 / 60.0)
		_check(ribbon.writes == writes, "Unchanged tracks write nothing (%s)" % season)
		draw.call(Vector2(980, 600), 40, tracks.FIELD)
		var kept: float = chunk.custom_aabb.size.x
		view.sync(1.0 / 60.0)
		_check(chunk.custom_aabb.size.x > kept + 1.0 and chunk.custom_aabb.end.y < WorldView.WALKWAY_HEIGHT + 0.0101, "In a field the way lies below everything built too (%s)" % season)
		_check(view.geometry_builds == builds and not view.needs_build(state) and WorldView.signature(state.read_geometry(), state.read_crossings(), view.options) == before, "Tracks rebuild nothing (%s)" % season)
		await view.rebuild(state)
		view.sync(1.0 / 60.0)
		_check(view.drive_ribbon == ribbon and chunk.visible, "A rebuild keeps them (%s)" % season)
		# Seen on the map, driven on there, and back in 3D.
		map.sync(season)
		_check(map._parts.size() == (tracks.next - 1) / map.PART + 1 - tracks.first / map.PART and not tracks.is_empty(), "The map shows the same tracks (%s)" % season)
		tracks.step(100.0, season, state.generation)
		draw.call(Vector2(200, 300), 300, tracks.MEADOW)
		for i in 4: view.sync(1.0 / 60.0)
		_check(ribbon._written_to == tracks.next and chunk.visible, "3D catches up with what was driven on the map (%s)" % season)
		var other := WorldView.new()
		root.add_child(other)
		await other.rebuild(state)
		for i in 4: other.sync(1.0 / 60.0)
		_check(other.drive_ribbon._written_to == tracks.next, "A new 3D view takes over living tracks (%s)" % season)
		other.queue_free()
		tracks.step(100.0, season, state.generation)
		view.sync(1.0 / 60.0)
		_check(is_equal_approx(ribbon._material.uv1_offset.x, 1.0 - tracks.clock / tracks.LIFE), "Fading moves only the texture (%s)" % season)
		tracks.clear()
		view.sync(1.0 / 60.0)
		_check(ribbon.chunks.all(func(item): return not item.visible), "Cleared tracks leave the view (%s)" % season)
		if season == "summer":
			_ribbon_geometry(ribbon, tracks.get_script())
			_wrapped_tracks()
		draw.call(Vector2(200, 700), 5, tracks.MEADOW)
		view.sync(1.0 / 60.0)
		_check(ribbon.chunks.filter(func(item): return item.visible).size() == 1, "A new track starts clean (%s)" % season)
		view.queue_free()
		await process_frame


## The piles of Free Drive: three fixed batches that rebuild nothing, are written only
## while something moves, and are ready before the first burst.
func _drive_pile_view_checks() -> void:
	_world = await TestSupport.fresh_world(self, _world)
	_world.set_process(false)
	var state := _world.world_state
	var piles = _world._drive_piles
	var art = preload("res://scripts/drive_pile_art.gd")
	for season in ["autumn", "winter", "summer"]:
		_world._set_season(season)
		piles.step(0.0, season, state.generation)
		var view := WorldView.new()
		view.model_lod_enabled = true
		root.add_child(view)
		await view.rebuild(state)
		var batch = view.drive_piles
		var nodes: Array = [batch.heaps, batch.shades, batch.bits]
		_check(nodes.all(func(node): return node.visible and node.multimesh.mesh != null and node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF) and batch.get_child_count() == 3, "The batches are drawn once under the notice, without a shadow (%s)" % season)
		for i in batch.WARM_FRAMES: view.sync(1.0 / 60.0)
		_check(nodes.all(func(node): return not node.visible) and batch.writes == 0, "Without a pile nothing is drawn or written (%s)" % season)
		var builds := view.geometry_builds
		var before := WorldView.signature(state.read_geometry(), state.read_crossings(), view.options)
		var meshes: Array = nodes.map(func(node): return node.multimesh.mesh)
		var pile = piles.place(Vector2(500, 300), 22.0)
		piles.place(Vector2(900, 300), 20.0)
		for slot in piles.piles: slot.wait = INF
		piles.step(piles.GROW_SECONDS + 0.1, season, state.generation, _world)
		view.sync(1.0 / 60.0)
		_check(nodes.all(func(node): return node.visible and node.custom_aabb.has_point(Vector3(10, 0.1, 6)) and node.custom_aabb.has_point(Vector3(18, 0.1, 6))), "Piles appear where they are (%s)" % season)
		var writes: int = batch.writes
		for i in 20:
			piles.step(0.02, season, state.generation, _world)
			view.sync(1.0 / 60.0)
		_check(batch.writes == writes, "Standing piles write nothing (%s)" % season)
		piles.drive(Vector2(480, 300), 0.0, 80.0, false)
		# The poses the batch writes; the dummy renderer of a headless run keeps none.
		var poses := func() -> Array: return art.pieces(season).map(func(piece): return batch.pose(piece, season, season == "winter", pile, piles.age(pile), 0.05, batch.LYING))
		var start: Array = poses.call()
		var highest: Array = start.map(func(at): return at.origin.y)
		var upright := true
		for i in 60:
			piles.step(1.0 / 60.0, season, state.generation, _world)
			view.sync(1.0 / 60.0)
			var now: Array = poses.call()
			for bit in art.PIECES:
				var at: Transform3D = now[bit]
				upright = upright and absf(at.basis.y.x) + absf(at.basis.y.z) < 0.0001 and at.basis.y.y > 0.0
				highest[bit] = maxf(highest[bit], at.origin.y)
		_check(batch.writes >= writes + 60 and upright, "A burst is written while it flies, lit from above like the ground (%s)" % season)
		_check(range(art.PIECES).all(func(bit): return highest[bit] > start[bit].origin.y + 0.05) and highest.max() > 0.6, "Every piece rises, the highest over the car (%s, %.2f m)" % [season, highest.max()])
		piles.step(art.flight(season, pile.force) + 1.0, season, state.generation, _world)
		var rest: Array = poses.call()
		_check(rest.all(func(at): return at.origin.y > 0.0 and at.origin.y < 0.02) and rest.map(func(at): return at.origin.x).max() > 11.0, "Then they lie on the ground, scattered along the drive (%s)" % season)
		view.sync(1.0 / 60.0)
		view.sync(1.0 / 60.0)
		writes = batch.writes
		for i in 20:
			piles.step(0.02, season, state.generation, _world)
			view.sync(1.0 / 60.0)
		_check(batch.writes == writes and nodes.map(func(node): return node.multimesh.mesh) == meshes and batch.get_child_count() == 3, "The rest lies still, and the burst made no mesh and no node (%s)" % season)
		_check(view.geometry_builds == builds and not view.needs_build(state) and WorldView.signature(state.read_geometry(), state.read_crossings(), view.options) == before, "Piles rebuild nothing (%s)" % season)
		await view.rebuild(state)
		for i in batch.WARM_FRAMES + 1: view.sync(1.0 / 60.0)
		_check(view.drive_piles == batch and batch.heaps.visible, "A rebuild keeps them (%s)" % season)
		var map = _world._drive_piles_2d
		map.sync()
		_check(map._items.filter(func(item): return item.visible).size() == 2 and map.z_index > _world._drive_tracks_2d.z_index and map.z_index < _world._streams.z_index, "The map shows the pile and the rest, below everything built (%s)" % season)
		piles.clear()
		view.sync(1.0 / 60.0)
		map.sync()
		_check(nodes.all(func(node): return not node.visible) and not map._items.any(func(item): return item.visible), "Cleared piles leave both views (%s)" % season)
		view.queue_free()
		await process_frame
	_world._set_season("spring")
	piles.step(0.0, "spring", state.generation)
	var spring := WorldView.new()
	root.add_child(spring)
	await spring.rebuild(state)
	spring.sync(1.0 / 60.0)
	_check(spring.drive_piles.heaps == null, "Spring prepares nothing")
	spring.queue_free()
	await process_frame


## Mud and the foam of a wash in 3D: shared overlays on the live models only, two fixed
## slots of foam ready before the first wash, and nothing rebuilt or left behind.
func _car_wash_view_checks() -> void:
	_world = await TestSupport.fresh_world(self, _world)
	_world.set_process(false)
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(100, 400), Vector2(1900, 400)])])
	for i in 3:
		var car := Main.RoadCar.new()
		car.world = _world
		car.kind = ["car", "bus", "truck"][i]
		car.color = Color("d66b4e")
		car.road = 0
		car.offset = 300.0 + 200.0 * i
		_world.add_child(car)
		_world._cars.append(car)
	_world._traffic.adopt_network()
	var state := _world.world_state
	for baked in [true, false]:
		var view := WorldView.new()
		view.model_lod_enabled = baked
		root.add_child(view)
		await view.rebuild(state)
		var overlays := func() -> Array: return view.vehicle_root.find_children("*", "MeshInstance3D", true, false).filter(func(part): return part.material_overlay != null)
		var foam = view.wash_foam
		var drawn := func() -> Array: return foam.get_children().filter(func(node): return node.visible)
		var children: int = foam.get_child_count()
		_check(drawn.call().size() == children and children == foam.SLOTS * 3 + 1, "Foam and mud are drawn once under the notice (LOD %s)" % baked)
		for i in foam.WARM_FRAMES + 1: view.sync(1.0 / 60.0)
		_check(drawn.call().is_empty() and overlays.call().is_empty(), "Clean vehicles draw nothing more")
		var builds := view.geometry_builds
		var before := WorldView.signature(state.read_geometry(), state.read_crossings(), view.options)
		if baked:
			for car in _world._cars:
				var near: Node3D = view.models[car.get_instance_id()]
				near.set_meta("lod_level", 0)
				view.model_lod._refresh_live_parts(near)
		for car in _world._cars: car.mud = 0.52
		view.sync(1.0 / 60.0)
		var bodies: Array = _world._cars.map(func(car): return view.models[car.get_instance_id()].get_child(0))
		_check(bodies.all(func(body): return body.material_overlay != null) and overlays.call().size() == 3, "Every dirty body wears mud, and only the body (LOD %s)" % baked)
		_check(bodies[1].material_overlay == bodies[2].material_overlay and bodies[0].material_overlay != bodies[1].material_overlay, "The long vehicles share one material, the car has its own")
		if baked:
			var glass = view.models[_world._cars[0].get_instance_id()].get_meta("glass")
			_check(glass.material_overlay == null, "The windows stay clean")
		var worn: Material = bodies[1].material_overlay
		for car in _world._cars: car.mud = 0.54
		view.sync(1.0 / 60.0)
		_check(bodies[1].material_overlay == worn, "A little more mud changes nothing yet")
		var bus = _world._cars[1]
		var model: Node3D = view.models[bus.get_instance_id()]
		view.model_lod.set_bus_doors(model, bus.color, 0.5)
		view.model_lod.set_steering(model, bus.color, 0.4)
		view.sync(1.0 / 60.0)
		var parts: Array = model.get_meta("door_leaves", []) + model.get_meta("steer_wheels", [])
		_check(parts.size() == 4 and parts.all(func(part): return part.material_overlay != null), "Open doors and turned wheels are as dirty as the bus (LOD %s)" % baked)
		if baked:
			for level in [1, 2, 0]:
				model.set_meta("lod_level", level)
				view.model_lod._refresh_live_parts(model)
				view.sync(1.0 / 60.0)
				_check(model.get_child(0).material_overlay != null, "Level %d keeps the mud" % level)
		_world._set_season("winter")
		view.vehicle_mud.sync(model, state.read_vehicles().filter(func(pose): return pose.id == bus.get_instance_id())[0], true)
		_check(model.get_child(0).material_overlay != worn, "Winter turns mud into slush")
		_world._set_season("summer")
		# Three washes, two slots; the third simply has no foam, unless the child drives it.
		for car in _world._cars: car.foam = 0.8
		view.sync(1.0 / 60.0)
		var third = _world._cars[2]
		_check(foam.suds.all(func(one): return one.id != third.get_instance_id()), "The third wash waits outside")
		third.free_drive = true
		view.sync(1.0 / 60.0)
		_check(foam.suds.filter(func(one): return one.id == third.get_instance_id() and one.kind == third.kind and one.clumps.visible).size() == 1, "The driven vehicle always gets its foam")
		third.free_drive = false
		_check(foam.suds.filter(func(one): return one.id != 0 and one.clumps.visible and one.bubbles.visible).size() == 2, "Two vehicles foam at once (LOD %s)" % baked)
		_check(not foam.suds[0].stars.visible, "The glint waits")
		var washed: int = foam.suds[0].id
		view.set_cab_subject(washed)
		view.sync(1.0 / 60.0)
		_check(not foam.suds[0].clumps.visible, "From its own cab a vehicle shows no foam around")
		view.set_cab_subject(0)
		for car in _world._cars:
			car.foam = 0.0
			car.mud = 0.0
			car.shine = 0.7
		view.sync(1.0 / 60.0)
		_check(foam.suds[0].stars.visible and not foam.suds[0].clumps.visible and overlays.call().is_empty(), "The glint comes without foam, and no mud is left")
		for car in _world._cars: car.shine = 0.0
		view.sync(1.0 / 60.0)
		_check(drawn.call().is_empty() and foam.suds.all(func(one): return one.id == 0) and foam.get_child_count() == children, "After the wash nothing is drawn and no node is left")
		_check(view.geometry_builds == builds and WorldView.signature(state.read_geometry(), state.read_crossings(), view.options) == before, "Mud and a wash rebuild nothing (LOD %s)" % baked)
		view.queue_free()
		await process_frame


## The crops of a 3D field lie along the living path, also after a rebuild and a stay on
## the map, and from the nose of the driven vehicle on.
func _drive_crop_view_checks() -> void:
	_world = await TestSupport.fresh_world(self, _world)
	_world.set_process(false)
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(100, 400), Vector2(1900, 400)])])
	_world._roads.prepare_network()
	for x in range(8, 30):
		for y in range(12, 16): _world._landscape.cells[Vector2i(x, y)] = "field"
	var car := Main.RoadCar.new()
	car.world = _world
	car.road = 0
	car.offset = 100.0
	_world.add_child(car)
	_world._cars.append(car)
	_world._traffic.adopt_network()
	var state := _world.world_state
	var tracks = _world._drive_tracks
	var drive = _world._free_drive
	tracks.step(0.0, _world._season, state.generation)
	var view := WorldView.new()
	view.model_lod_enabled = true
	root.add_child(view)
	await view.rebuild(state)
	var crops = view.field_crops
	var flat := func(from: float, to: float) -> Array: # [lying, all] on the middle of the way.
		var count := [0, 0]
		for x in range(8, 30):
			for clump in crops.clumps_at(Vector2i(x, 14)):
				if clump[0].x < from or clump[0].x > to or absf(clump[0].y - 700.0) > 7.0: continue
				count[1] += 1
				count[0] += int(clump[1] < 0.5)
		return count
	_world.request_free_drive_start(car.get_instance_id())
	car.position = Vector2(500, 700)
	car.rotation = 0.0
	drive.gas_held = true
	var tick := func(count: int):
		for i in count:
			drive.step(1.0 / 60.0)
			tracks.step(1.0 / 60.0, _world._season, state.generation)
			view.sync(1.0 / 60.0)
			view.update_live(1.0 / 60.0, false)
	tick.call(240)
	var here := car.position.x
	var under: Array = flat.call(500.0, here + 14.0)
	var ahead: Array = flat.call(here + 40.0, here + 200.0)
	_check(here > 650.0 and under[1] > 20 and under[0] == under[1] and ahead[0] == 0 and ahead[1] > 20, "Crops lie from the nose of the vehicle on, and stand before it (%s, %s)" % [under, ahead])
	var builds := view.geometry_builds
	_check(not view.needs_build(state), "Pressing rebuilds nothing")
	# A rebuild stands them up; the living tracks lay them down again.
	await view.rebuild(state)
	for i in 30: view.sync(1.0 / 60.0)
	var again: Array = flat.call(505.0, here - 8.0)
	_check(view.geometry_builds == builds + 1 and again[1] > 20 and again[0] >= again[1] - 1, "After a rebuild the path is laid again (%s)" % [again])
	# So they do up to the nose of a vehicle that stands there after its drive.
	_world.request_free_drive_stop()
	await view.rebuild(state)
	for i in 30: view.sync(1.0 / 60.0)
	var nose: Array = flat.call(here - 8.0, here + 14.0)
	_check(car.position.x == here and nose[1] > 2 and nose[0] == nose[1], "Crops below a vehicle left in the field stay down after a rebuild (%s)" % [nose])
	# One clock: the crops grow older with the tracks, and by nothing else.
	var time: float = crops._clock
	view.update_live(50.0, false)
	view.sync(50.0)
	_check(crops._clock == time, "Frames alone do not age the crops")
	tracks.step(0.1, _world._season, state.generation)
	view.sync(5.0)
	_check(is_equal_approx(crops._clock, time + 0.1), "The clock of the tracks does")
	# On the map for a while: in 3D the path is as old as there.
	tracks.step(tracks.HOLD_SECONDS + tracks.RISE_SECONDS * 0.5, _world._season, state.generation)
	for i in 40:
		view.sync(1.0 / 60.0)
		view.update_live(1.0 / 60.0, false)
	var rising: Array = []
	for x in range(11, 13):
		for clump in crops.clumps_at(Vector2i(x, 14)):
			if clump[0].x > 530.0 and absf(clump[0].y - 700.0) < 7.0: rising.append(clump[1])
	_check(not tracks.is_empty() and rising.size() > 4 and rising.all(func(height): return height > 0.3 and height < 0.98), "The path rises in 3D after as long as it fades on the map")
	tracks.clear()
	view.sync(1.0 / 60.0)
	_check(crops.pressed_count() == 0, "Without tracks the field stands")
	view.queue_free()
	await process_frame


## The tracks as they are drawn, on the map and in 3D, when the ring of samples has come round.
class MapProbe extends "res://scripts/drive_tracks_2d.gd":
	var drawn := {}
	func _repaint(part: int) -> void:
		super(part)
		drawn[part] = _shape(part, false)
	func _drop(part: int) -> void:
		super(part)
		drawn.erase(part)


class RibbonProbe extends "res://scripts/view3d/drive_track_ribbon.gd":
	var corners := PackedVector3Array()
	func _upload(chunk: int, at: int, points: PackedVector3Array, places: PackedVector2Array) -> void:
		super(chunk, at, points, places)
		if corners.is_empty(): corners.resize(CHUNK * CHUNKS * CORNERS)
		for i in points.size(): corners[chunk * CHUNK * CORNERS + at + i] = points[i]


func _wrapped_tracks() -> void:
	var tracks = preload("res://scripts/drive_tracks.gd").new()
	var map := MapProbe.new()
	map.tracks = tracks
	var ribbon := RibbonProbe.new()
	root.add_child(map)
	root.add_child(ribbon)
	var wrong := [0, 0]
	var looks := 0
	for i in 15000:
		tracks.drive(Vector2(i % 5000 * 6.0, 100.0 + i / 5000 * 100.0), Vector2.RIGHT, tracks.MEADOW, false)
		# For a while nothing is looked at, longer than one chunk; the first look must be right.
		var back := i % 5000 == 4200
		if i % 5000 >= 3000 and i % 5000 < 4200 or i % 7 != 0 and not back: continue
		map.sync("summer")
		ribbon.sync(tracks, "summer")
		if tracks.next < tracks.CAPACITY - 40 or i % 91 != 0 and not back: continue
		looks += 1
		var joined := 0
		for serial in range(tracks.first, tracks.next):
			joined += int(tracks.joined(serial))
			var at: int = serial % tracks.CAPACITY * ribbon.CORNERS
			var shown: bool = ribbon.corners[at] != ribbon.corners[at + 2]
			var right: bool = shown == tracks.joined(serial)
			if shown: right = right and is_equal_approx(ribbon.corners[at + 2].x, tracks.at[serial % tracks.CAPACITY].x * WorldView.SCALE)
			wrong[1] += int(not right)
		var quads := 0
		for part in map.drawn: quads += map.drawn[part][0].size() / 4
		wrong[0] += int(quads != joined * 2)
	_check(tracks.first > tracks.CAPACITY and looks > 60 and wrong == [0, 0], "Past the cap map and 3D draw the living samples and no others (%d looks: %s)" % [looks, wrong])
	map.queue_free()
	ribbon.queue_free()
	# Two drives in one part of the map; the older one goes while nobody looks.
	tracks = preload("res://scripts/drive_tracks.gd").new()
	map = MapProbe.new()
	map.tracks = tracks
	root.add_child(map)
	var counts: Array = []
	for y in [100.0, 200.0]:
		for i in 40: tracks.drive(Vector2(i * 6.0, y), Vector2.RIGHT, tracks.MEADOW, false)
		tracks.lift()
		map.sync("summer")
		counts.append(map.drawn[0][0].size() / 8)
		tracks.step(110.0, "", -1)
	tracks.step(20.0, "", -1)
	map.sync("summer")
	var alive := range(tracks.first, tracks.next).filter(func(serial): return tracks.joined(serial)).size()
	_check(tracks.next < map.PART and alive > 10 and counts[1] == counts[0] + alive and map.drawn[0][0].size() / 8 == alive, "A trail that expired unseen is gone from the map beside a living one (%s, %d)" % [counts, alive])
	map.queue_free()


## A season changed during the first build in slices: the 3D view still ends up whole.
func _season_during_first_build() -> void:
	_world = await TestSupport.fresh_world(self, _world)
	_world.set_process(false)
	_world._set_season("summer")
	var view := WorldView.new()
	view.model_lod_enabled = true
	view.incremental_build = true
	root.add_child(view)
	view.rebuild(_world.world_state)
	_world._set_season("winter")
	for i in 2000:
		await process_frame
		if not view.build_running: break
	_check(view.geometry_builds == 1 and view.needs_build(_world.world_state), "A season change during a build waits for its end")
	await view.ensure_built(_world.world_state, true)
	view.sync()
	_check(not view.build_running and not view.needs_build(_world.world_state) and view.drive_ribbon != null and view.drive_ribbon.is_inside_tree(), "A season change during the first build leaves the tracks their ribbon")
	view.queue_free()
	await process_frame


## Every piece of a ribbon faces up and is as wide as a tyre, forwards and backwards alike;
## in a field its two halves make one bed on the ground, below footpaths, roads and water.
func _ribbon_geometry(ribbon, script: Script) -> void:
	for case in [[1.0, 0], [-1.0, 0], [1.0, 1], [-1.0, 1]]:
		var way: float = case[0]
		var tracks = script.new()
		var field: bool = case[1] == 1
		var width: float = tracks.PATH_HALF[0] if field else tracks.TYRE_HALF * 2.0
		for i in 60: tracks.drive(Vector2(600 + i * 5.0 * way, 200), Vector2.RIGHT.rotated(i * 0.01), tracks.FIELD if field else tracks.MEADOW, false)
		tracks.lift()
		var count: int = tracks.next - tracks.first
		var points := PackedVector3Array()
		points.resize(count * ribbon.CORNERS)
		var places := PackedVector2Array()
		places.resize(points.size())
		ribbon._fill(tracks, tracks.first, tracks.next, points, places, AABB())
		var upward := 0
		var others := 0
		for i in range(ribbon.CORNERS, points.size(), 4):
			for corner in [0, 3]:
				var a := points[i + ribbon.QUAD[corner]]
				# Godot's front faces are clockwise.
				if (points[i + ribbon.QUAD[corner + 2]] - a).cross(points[i + ribbon.QUAD[corner + 1]] - a).y > 0.0: upward += 1
				else: others += 1
			others += int(absf(points[i].distance_to(points[i + 1]) - width * WorldView.SCALE) > 0.001)
			others += int(not is_equal_approx(points[i].y, ribbon.HEIGHT))
			if field and i % ribbon.CORNERS == 0: others += int(not points[i + 1].is_equal_approx(points[i + 4]))
		_check(upward > 40 and others == 0, "Every ribbon faces up and has its width and height (%s: %d, %d)" % [case, upward, others])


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


## A lift in Free Drive: the circle and the arrow are live, prepared ahead, and never a
## reason to build the scene again.
func _lift_view_checks() -> void:
	_world = await TestSupport.fresh_world(self, _world)
	_world.set_process(false)
	_world._traffic.set_process(false)
	_world._helpers.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(100, 400), Vector2(2100, 400)])])
	_world._roads.prepare_network()
	var car := Main.RoadCar.new()
	car.world = _world
	car.road = 0
	car.offset = 200.0
	_world.add_child(car)
	_world._cars.append(car)
	_world._traffic.adopt_network()
	var state := _world.world_state
	var view := WorldView.new()
	view.model_lod_enabled = true
	root.add_child(view)
	await view.rebuild(state)
	var guide = view.lift_guide
	_check(guide.circle.mesh != null and guide.arrow.mesh != null and guide.circle.visible and guide.arrow.visible and guide.arrow.scale.x < 0.001, "The arrow and the circle are drawn unseen during the preparation")
	for i in 5: view.sync(0.02)
	_check(not guide.circle.visible and not guide.arrow.visible, "And nothing is shown without a lift")
	var builds := view.geometry_builds
	var before := WorldView.signature(state.read_geometry(), state.read_crossings(), view.options)
	_world.request_free_drive_start(car.get_instance_id())
	for at_goal in [false, true]:
		var circle := Main.WorldState.LiftCircle.new()
		circle.position = Vector2(900, 400)
		circle.road = 0
		circle.road_offset = 800.0
		circle.goal = at_goal
		state.publish_lift_circle(circle)
		view.sync(0.02)
		_check(guide.circle.visible and guide.circle.mesh == Main.LiftArt.mesh(at_goal, WorldView.SCALE) and guide.circle.position.is_equal_approx(WorldView.point(Vector2(900, 400), guide.CIRCLE_HEIGHT)), "The circle lies on its road (goal %s)" % at_goal)
	_check(not guide.arrow.visible, "A circle alone has no arrow")
	var way := Main.WorldState.LiftWay.new()
	way.distance = 600.0
	state.lift_way = way
	for i in 100: view.sync(0.02)
	var nose := func() -> Vector3: return guide.arrow.transform.basis.x.normalized()
	var place: Vector3 = guide.arrow.position - view.pose_frame(view.pose_for(car.get_instance_id())).origin
	_check(guide.arrow.visible and nose.call().x > 0.85 and absf(nose.call().z) < 0.01 and place.x > 0.4 and place.y > 0.9, "The arrow floats ahead of the car and points along the road (%s at %s)" % [nose.call(), place])
	way.heading = PI * 0.5
	view.sync(0.02)
	var little: Vector3 = nose.call()
	for i in 100: view.sync(0.02)
	_check(little.z > 0.0 and little.z < 0.3 and nose.call().z > 0.85, "It turns smoothly to a new way (%.2f, %.2f)" % [little.z, nose.call().z])
	way.distance = 20.0
	for i in 100: view.sync(0.02)
	_check(nose.call().y < -0.8, "Near the goal it tips towards the circle (%.2f)" % nose.call().y)
	way.distance = 600.0
	view.set_cab_subject(car.get_instance_id())
	for i in 100: view.sync(0.02)
	var cab: Vector3 = guide.arrow.position - view.pose_frame(view.pose_for(car.get_instance_id())).origin
	_check(cab.x > place.x + 1.0 and cab.y < place.y - 0.3 and guide.arrow.layers & view.camera.cull_mask != 0, "In the cab it floats lower and farther ahead (%s)" % cab)
	view.set_cab_subject(0)
	_world.simulation_paused = true
	view.sync(0.02)
	var held: Transform3D = guide.arrow.transform
	for i in 10: view.sync(0.02)
	_check(guide.arrow.transform == held, "The pause holds it")
	_world.simulation_paused = false
	for node in [guide.circle, guide.arrow]:
		_check(node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and node.mesh.get_surface_count() == 1 and node.mesh.surface_get_material(0).shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED, "One unlit surface without a shadow")
	_check(WorldView.signature(state.read_geometry(), state.read_crossings(), view.options) == before and not view.needs_build(state) and view.geometry_builds == builds, "A lift stays out of the rebuild signature")
	await view.rebuild(state)
	for i in 30: view.sync(0.02)
	_check(guide.circle.visible and guide.arrow.visible, "A rebuild for another reason keeps both")
	state.lift_way = null
	state.publish_lift_circle(null)
	for i in 30: view.sync(0.02)
	_check(not guide.circle.visible and not guide.arrow.visible, "Both go away after the ride")
	state.lift_way = way
	view.sync(0.02)
	_world.request_free_drive_stop()
	state.lift_way = null
	view.sync(0.02)
	_check(not guide.arrow.visible, "And at once with the end of the drive")
	view.queue_free()
	await process_frame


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


## Geometric front-face normal for Godot clockwise winding.
func _wind_geo(a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	return (c - a).cross(b - a)


## All surfaces of a mesh as [vertices, normals]; missing normals become zeros.
func _wind_concat(mesh: Mesh) -> Array:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	for s in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		verts.append_array(v)
		if arrays[Mesh.ARRAY_NORMAL] != null and (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array).size() == v.size():
			norms.append_array(arrays[Mesh.ARRAY_NORMAL])
		else:
			var z := PackedVector3Array()
			z.resize(v.size())
			norms.append_array(z)
	return [verts, norms]


func _wind_st(st: SurfaceTool) -> Array:
	st.generate_normals()
	var arrays: Array = st.commit_to_arrays()
	return [arrays[Mesh.ARRAY_VERTEX], arrays[Mesh.ARRAY_NORMAL]]


func _wind_centre_of(verts: PackedVector3Array) -> Vector3:
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for v in verts:
		lo = lo.min(v)
		hi = hi.max(v)
	return (lo + hi) * 0.5


func _wind_dot_ok(verts: PackedVector3Array, norms: PackedVector3Array) -> bool:
	if verts.is_empty() or norms.size() != verts.size():
		return false
	for i in verts.size() / 3:
		var g := _wind_geo(verts[i * 3], verts[i * 3 + 1], verts[i * 3 + 2])
		if g.length_squared() <= 1e-18:
			continue
		var avg: Vector3 = (norms[i * 3] + norms[i * 3 + 1] + norms[i * 3 + 2]) / 3.0
		if g.dot(avg) <= 0.0:
			return false
	return true


func _wind_outward_ok(verts: PackedVector3Array, centre: Vector3) -> bool:
	var checked := 0
	for i in verts.size() / 3:
		var a: Vector3 = verts[i * 3]
		var b: Vector3 = verts[i * 3 + 1]
		var c: Vector3 = verts[i * 3 + 2]
		var g := _wind_geo(a, b, c)
		if g.length_squared() <= 1e-18:
			continue
		checked += 1
		if g.dot((a + b + c) / 3.0 - centre) <= 0.0:
			return false
	return checked > 0


func _wind_axis_ok(verts: PackedVector3Array, axis: Vector3) -> bool:
	var checked := 0
	for i in verts.size() / 3:
		var g := _wind_geo(verts[i * 3], verts[i * 3 + 1], verts[i * 3 + 2])
		if g.length_squared() <= 1e-18:
			continue
		checked += 1
		if g.dot(axis) <= 0.0:
			return false
	return checked > 0


func _wind_norm_axis_ok(verts: PackedVector3Array, norms: PackedVector3Array, axis: Vector3) -> bool:
	if verts.is_empty() or norms.size() != verts.size():
		return false
	for i in verts.size() / 3:
		var g := _wind_geo(verts[i * 3], verts[i * 3 + 1], verts[i * 3 + 2])
		if g.length_squared() <= 1e-18:
			continue
		var avg: Vector3 = (norms[i * 3] + norms[i * 3 + 1] + norms[i * 3 + 2]) / 3.0
		if avg.dot(axis) <= 0.0:
			return false
	return true


## Signed volume with the clockwise convention: outward faces give a positive value.
func _wind_volume(verts: PackedVector3Array) -> float:
	var volume := 0.0
	for i in verts.size() / 3:
		var a: Vector3 = verts[i * 3]
		var b: Vector3 = verts[i * 3 + 1]
		var c: Vector3 = verts[i * 3 + 2]
		volume += a.dot(c.cross(b)) / 6.0
	return volume


## Tunnel arch check on the straight test track: radial is measured from the axis y=0.5.
func _wind_radial_ok(verts: PackedVector3Array, sign: float) -> bool:
	var checked := 0
	for i in verts.size() / 3:
		var a: Vector3 = verts[i * 3]
		var b: Vector3 = verts[i * 3 + 1]
		var c: Vector3 = verts[i * 3 + 2]
		var g := _wind_geo(a, b, c)
		if g.length_squared() <= 1e-18:
			continue
		checked += 1
		var cen := (a + b + c) / 3.0
		if g.dot(cen - Vector3(cen.x, 0.5, 0.0)) * sign <= 0.0:
			return false
	return checked > 0


## Curved-track version of _wind_radial_ok for the radius-600 test arc.
func _wind_radial_curved_ok(verts: PackedVector3Array, sign: float) -> bool:
	var checked := 0
	var radius := 600.0
	for i in verts.size() / 3:
		var a: Vector3 = verts[i * 3]
		var b: Vector3 = verts[i * 3 + 1]
		var c: Vector3 = verts[i * 3 + 2]
		var g := _wind_geo(a, b, c)
		if g.length_squared() <= 1e-18:
			continue
		checked += 1
		var cen := (a + b + c) / 3.0
		var map_x := cen.x / WorldView.SCALE
		var map_y := cen.z / WorldView.SCALE
		var angle := atan2(map_x, radius - map_y)
		var axis_point := Vector3(sin(angle) * radius * WorldView.SCALE, 0.5, (1.0 - cos(angle)) * radius * WorldView.SCALE)
		if g.dot(cen - axis_point) * sign <= 0.0:
			return false
	return checked > 0


func _wind_vkey(v: Vector3) -> Vector3i:
	return Vector3i(int(round(v.x * 10000.0)), int(round(v.y * 10000.0)), int(round(v.z * 10000.0)))


func _wind_dsu_find(parent: Dictionary, x: int) -> int:
	if parent[x] == x:
		return x
	parent[x] = _wind_dsu_find(parent, parent[x])
	return parent[x]


## Connected triangle components (shared quantized vertices) with signed volume and
## whether every edge is shared by two triangles (a closed manifold part).
func _wind_components(verts: PackedVector3Array) -> Array:
	var tris: Array = []
	var parent := {}
	var by_key := {}
	for i in verts.size() / 3:
		var a: Vector3 = verts[i * 3]
		var b: Vector3 = verts[i * 3 + 1]
		var c: Vector3 = verts[i * 3 + 2]
		if _wind_geo(a, b, c).length_squared() <= 1e-18:
			continue
		var ord := tris.size()
		tris.append(i)
		parent[ord] = ord
		for v in [a, b, c]:
			var k := _wind_vkey(v)
			if not by_key.has(k):
				by_key[k] = []
			by_key[k].append(ord)
	for k in by_key.keys():
		var list: Array = by_key[k]
		for j in range(1, list.size()):
			var ra: int = _wind_dsu_find(parent, list[0])
			var rb: int = _wind_dsu_find(parent, list[j])
			if ra != rb:
				parent[rb] = ra
	var groups := {}
	for ord in tris.size():
		var r: int = _wind_dsu_find(parent, ord)
		if not groups.has(r):
			groups[r] = []
		groups[r].append(tris[ord])
	var comps: Array = []
	for r in groups.keys():
		var list: Array = groups[r]
		var vol := 0.0
		var edges := {}
		for ti in list:
			var a: Vector3 = verts[ti * 3]
			var b: Vector3 = verts[ti * 3 + 1]
			var c: Vector3 = verts[ti * 3 + 2]
			vol += a.dot(c.cross(b)) / 6.0
			for pair in [[a, b], [b, c], [c, a]]:
				var k1 := _wind_vkey(pair[0])
				var k2 := _wind_vkey(pair[1])
				if k1 == k2:
					continue
				var ek := (str(k1) + ":" + str(k2)) if str(k1) < str(k2) else (str(k2) + ":" + str(k1))
				edges[ek] = int(edges.get(ek, 0)) + 1
		var closed := true
		for ek in edges.keys():
			if int(edges[ek]) != 2:
				closed = false
				break
		comps.append({"tris": list, "vol": vol, "closed": closed})
	return comps


func _wind_closed_ok(verts: PackedVector3Array) -> bool:
	var any := false
	for comp in _wind_components(verts):
		if comp.closed:
			any = true
			if comp.vol <= 0.0:
				return false
	return any


func _wind_open_hint_ok(verts: PackedVector3Array, hint: Vector3) -> bool:
	var any := false
	for comp in _wind_components(verts):
		if comp.closed:
			continue
		for ti in comp.tris:
			var a: Vector3 = verts[ti * 3]
			var b: Vector3 = verts[ti * 3 + 1]
			var c: Vector3 = verts[ti * 3 + 2]
			var g := _wind_geo(a, b, c)
			if g.length_squared() <= 1e-18:
				continue
			any = true
			if g.dot((a + b + c) / 3.0 - hint) <= 0.0:
				return false
	return any


## Embankment triangles beside the straight ramp along +X: the rail on track 7,
## or road 0, with `lower` ground roads indexed around it.
func _embankment_beside(root: Node3D, rail: bool, lower: Array, drop_at := 0.0) -> Array:
	var view = WorldView.new()
	root.add_child(view)
	var infra = _BesideInfra.new()
	infra.view = view
	infra.geometry = _StubGeom.new()
	infra.drop_at = drop_at
	var paths: Array = []
	if rail: infra.tracks = {7: _FakeTrack.new()}
	else: paths.append(PackedVector2Array([Vector2(0, 0), Vector2(240, 0)]))
	infra.low_road = paths.size()
	paths.append_array(lower)
	for path in paths:
		var curve := Curve2D.new()
		for p in path: curve.add_point(p)
		infra.road_curves.append(curve)
	var found := Infrastructure.RoadLift.index(paths)
	infra._road_segments.assign(found.segments)
	infra._road_buckets = found.buckets
	infra._embankments()
	return [view._surface_vertices.duplicate(), view._surface_normals.duplicate()]


## Extents across the ramp, in map units, of the slope feet (the lowest vertices)
## whose x lies in [from, to].
func _foot_range(verts: PackedVector3Array, from: float, to: float) -> Vector2:
	var result := Vector2(INF, -INF)
	for v in verts:
		if v.y > -0.015 or v.x / WorldView.SCALE < from - 0.01 or v.x / WorldView.SCALE > to + 0.01: continue
		result.x = minf(result.x, v.z / WorldView.SCALE)
		result.y = maxf(result.y, v.z / WorldView.SCALE)
	return result


## A lower road in the diagonal of a right-angle bend, clear of both
## cross-sections at the corner: the slope of the wedge stops before it.
func _wedge_sector_checks(root: Node3D) -> void:
	for turn in [-1.0, 1.0]:
		var bend := PackedVector2Array([Vector2(0, 0), Vector2(40, 0), Vector2(40, turn * 40)])
		var diagonal := Vector2(1, -turn).normalized()
		var middle := Vector2(40, 0) + diagonal * 60.0
		var lower := PackedVector2Array([middle - diagonal.orthogonal() * 2.0, middle + diagonal.orthogonal() * 2.0])
		var nearest := []
		for paths in [[bend], [bend, lower]]:
			var view = WorldView.new()
			root.add_child(view)
			var infra = _BesideInfra.new()
			infra.view = view
			infra.geometry = _StubGeom.new()
			infra.low_road = 1
			for path in paths:
				var curve := Curve2D.new()
				for p in path: curve.add_point(p)
				infra.road_curves.append(curve)
			var found := Infrastructure.RoadLift.index(paths)
			infra._road_segments.assign(found.segments)
			infra._road_buckets = found.buckets
			infra._embankments()
			var earth: PackedVector3Array = view._surface_vertices
			var closest := INF
			for t in range(0, earth.size(), 3):
				for i in 7:
					for j in 7 - i:
						var p := earth[t] + (earth[t + 1] - earth[t]) * (i / 6.0) + (earth[t + 2] - earth[t]) * (j / 6.0)
						var at := Vector2(p.x, p.z) / WorldView.SCALE
						closest = minf(closest, at.distance_to(Geometry2D.get_closest_point_to_segment(at, lower[0], lower[1])))
			nearest.append([closest, _down_faces(earth)])
		_check(nearest[0][0] < 20.0 and nearest[1][0] >= 28.0 and nearest[1][1] == 0,
			"The wedge of a bend stops before a lower road in its diagonal (%.1f open, %.1f beside)" % [nearest[0][0], nearest[1][0]])


## Earth slopes stop before a lower road, and bridge decks hide no shoulder.
func _road_visibility_checks() -> void:
	var root := Node3D.new()
	get_root().add_child(root)
	for rail in [true, false]:
		var label := "Rail" if rail else "Road"
		var top := 22.0 if rail else 28.0
		var foot := 55.0 if rail else 45.0
		var open: Array = _embankment_beside(root, rail, [])
		var open_feet := _foot_range(open[0], 0, 240)
		_check(absf(open_feet.x + foot) < 0.01 and absf(open_feet.y - foot) < 0.01, "%s embankment keeps its full foot in open terrain" % label)
		var road_at := top + 38.0
		var beside: Array = _embankment_beside(root, rail, [PackedVector2Array([Vector2(-150, road_at), Vector2(390, road_at)])])
		var reach := -INF
		for v in beside[0]: reach = maxf(reach, v.z / WorldView.SCALE)
		var feet := _foot_range(beside[0], 0, 240)
		_check(absf(feet.x + foot) < 0.01 and absf(feet.y - (road_at - 29.0)) < 0.01 and reach <= road_at - 28.0,
			"%s embankment tucks beside a parallel lower road on that side only (%s)" % [label, feet])
		var across: Array = _embankment_beside(root, rail, [PackedVector2Array([Vector2(120, -200), Vector2(120, 200)])])
		var under := _foot_range(across[0], 92, 148)
		var away := _foot_range(across[0], 0, 48)
		_check(absf(under.x + top + 2.0) < 0.01 and absf(under.y - top - 2.0) < 0.01 and absf(away.y - foot) < 0.01,
			"%s embankment turns into a wall over a road passing underneath (%s)" % [label, under])
		# The piece starts as high as the crown and drops 12 units further on: the
		# slope tucks before the low part, not before the high one.
		var falling: Array = _embankment_beside(root, rail, [PackedVector2Array([Vector2(120, 50), Vector2(120, 74)])], 12.0)
		var tucked := _foot_range(falling[0], 120, 120)
		_check(absf(tucked.x + foot) < 0.01 and absf(tucked.y - 33.0) < 0.4,
			"%s embankment tucks before the low part of a descending road (%s)" % [label, tucked])
		for built in [beside, across, falling]:
			_check(_wind_axis_ok(built[0], Vector3.UP) and _wind_norm_axis_ok(built[0], built[1], Vector3.UP) and _wind_dot_ok(built[0], built[1]), "%s embankment narrowed beside a road still faces up and out" % label)
	_descending_road_checks()
	_far_road_check()
	_wedge_sector_checks(root)
	var view = WorldView.new()
	root.add_child(view)
	view.options.road_style = 1
	var path := PackedVector2Array()
	for i in 11: path.append(Vector2(i * 10, 0))
	var shoulder := _shoulder_vertices(view, path, PackedFloat32Array([0, 0, 0, 0.2, 0.35, 0.35, 0.35, 0.2, 0, 0, 0]))
	var hidden := 0
	var grounded := {}
	for v in shoulder:
		var x: float = v.x / WorldView.SCALE
		if x > 30.01 and x < 69.99: hidden += 1
		if v.y < 0.01: grounded[roundi(x)] = true
	_check(hidden == 0 and grounded.has_all([0, 10, 20, 80, 90, 100]), "A raised bridge span has no shoulder under its deck while the ground keeps it")
	var loop := PackedVector2Array([Vector2(0, 0), Vector2(200, 0), Vector2(200, 200), Vector2(100, 200), Vector2(0, 200), Vector2(0, 0)])
	var corner := Vector2(-20, -25) * WorldView.SCALE
	for style in [1, 2]:
		view.options.road_style = style
		for heights in [[0, 0, 0, 0, 0, 0], [0, 0, 0.35, 0.35, 0, 0]]:
			var built := _shoulder_vertices(view, loop, PackedFloat32Array(heights))
			var covered := false
			for t in range(0, built.size(), 3):
				covered = covered or Geometry2D.point_is_inside_triangle(corner, Vector2(built[t].x, built[t].z), Vector2(built[t + 1].x, built[t + 1].z), Vector2(built[t + 2].x, built[t + 2].z))
			# Both roads meeting at the closing point are the same width there.
			var widths := Vector2(INF, -INF)
			for v in built:
				var at := Vector2(v.x, v.z) / WorldView.SCALE
				for pair in [[at.x, at.y], [at.y, at.x]]:
					if absf(pair[1]) > 0.01 or absf(pair[0]) < 1.0 or absf(pair[0]) > 60.0: continue
					widths = Vector2(minf(widths.x, absf(pair[0])), maxf(widths.y, absf(pair[0])))
			_check(covered and absf(widths.x - 37.0) < 0.01 and absf(widths.y - 37.0) < 0.01,
				"A closed road keeps one shoulder width and the join at its closing point, style %d (%s)" % [style, widths])
	# A road wholly on a bridge leaves the shoulder surface empty.
	view.options.road_style = 1
	var state = WorldView.State.new()
	state.road_paths = [PackedVector2Array([Vector2(0, 0), Vector2(100, 0)])]
	state.road_bridges = [{"road": 0, "interval": Vector2(0, 100)}]
	await view.rebuild(state)
	var deck_path := PackedVector2Array()
	var deck_heights := PackedFloat32Array()
	for at in view.infrastructure.road_offsets(0, 10.0):
		deck_path.append(view.infrastructure.road_curves[0].sample_baked(at))
		deck_heights.append(view.infrastructure.road_height(0, at))
	var lowest := INF
	for h in deck_heights: lowest = minf(lowest, h)
	_check(not view.build_running and lowest >= 0.04 and _shoulder_vertices(view, deck_path, deck_heights).is_empty(),
		"A world whose only road is wholly raised rebuilds with no shoulder (lowest %.2f)" % lowest)
	# The join of a nearly straight way is a needle: cutting by it must leave the
	# earth beside it alone.
	var kit = preload("res://scripts/view3d/road_surface.gd")
	var bend := Vector2(704.9581, 390)
	var needle: PackedVector2Array = kit.join_plan(bend, Vector2(10, 0), Vector2(714.9581, 390.00003) - bend, 28.0)
	var beside := PackedVector2Array([bend + Vector2(10, -40), bend + Vector2(20, -40), bend + Vector2(20, -23)])
	var parts: Array = kit.split(beside, needle)
	_check(needle.size() > 2 and parts[0].is_empty() and parts[1] == [beside],
		"The needle join of a nearly straight way claims nothing beside it")
	root.free()


## Far from the origin 32-bit floats lie 8 units apart; a lower road 24 units
## beside a ramp must still narrow it.
func _far_road_check() -> void:
	var infra = Infrastructure.new()
	infra.road_curves.append(Curve2D.new())
	infra._road_segments.assign([{"road": 0, "offset": 0.0, "length": 400.0,
		"a": Vector2(80000032, -200), "b": Vector2(80000032, 200)}])
	var origin := Vector2(80000008, 0)
	infra._road_buckets = {Vector2i(((origin + Vector2(0, 38.5)) / Infrastructure.Network.CELL).floor()): [0]}
	infra._road_lengths = PackedFloat32Array([400.0])
	infra._road_closed_flags.assign([false])
	infra._road_calc_ready = true
	var foot: float = infra._embankment_foot(origin, Vector2(0, 1), 22.0, 55.0, 0.5)
	_check(is_equal_approx(foot, 24.0), "An embankment tucks beside a lower road far from the origin (%.2f)" % foot)


## A real road_height() profile that dips below the crown only between the
## ends and middle of one indexed piece.
func _descending_road_checks() -> void:
	var infra = Infrastructure.new()
	var curve := Curve2D.new()
	curve.add_point(Vector2(0, 50))
	curve.add_point(Vector2(0, 74))
	infra.road_curves.append(curve)
	var found := Infrastructure.RoadLift.index([PackedVector2Array([Vector2(0, 50), Vector2(0, 74)])])
	infra._road_segments.assign(found.segments)
	infra._road_buckets = found.buckets
	infra.road_supports[0] = [{"offset": 0.0, "height": 0.5, "ramp": 70.0}, {"offset": 18.0, "height": 0.5, "ramp": 70.0}]
	var limit := 0.48
	_check(found.segments.size() == 1 and infra.road_height(0, 0.0) >= limit and infra.road_height(0, 12.0) >= limit
		and infra.road_height(0, 24.0) >= limit and infra.road_height(0, 9.0) < limit,
		"The two-support road dips only between the ends and middle of its piece")
	# The low part starts 8.4 units along, at 58.4 across the ramp.
	var dipped: float = infra._embankment_foot(Vector2.ZERO, Vector2(0, 1), 22.0, 55.0, 0.5)
	_check(dipped <= 29.5 and dipped > 27.5, "An embankment tucks before a dip between two road supports (%.2f)" % dipped)
	infra.road_supports[0].append({"offset": 12.0, "height": 0.5, "ramp": 70.0})
	infra.road_supports[0].append({"offset": 24.0, "height": 0.5, "ramp": 70.0})
	infra.road_supports[0].append({"offset": 6.0, "height": 0.5, "ramp": 70.0})
	var held: float = infra._embankment_foot(Vector2.ZERO, Vector2(0, 1), 22.0, 55.0, 0.5)
	_check(is_equal_approx(held, 55.0), "A road held at the crown height leaves the foot full (%.2f)" % held)
	_two_crossing_dip_checks()
	var no_steps: Array[bool] = []
	var single: PackedFloat32Array = infra._embankment_feet(Callable(), PackedFloat32Array([0.5]), no_steps, false, 1, 28.0, 45.0)
	_check(single.size() == 1 and is_equal_approx(single[0], 45.0), "A road with a single height sample has no slope to narrow")


## Crossings on opposite sides of a piece: one eases the junction lift, falling
## along it, the other the deck, rising. The road is high at both ends and dips
## where the two meet. Also pieces too short to read at both ends.
func _two_crossing_dip_checks() -> void:
	var infra = Infrastructure.new()
	var curve := Curve2D.new()
	curve.add_point(Vector2(0, 0))
	curve.add_point(Vector2(400, 0))
	infra.road_curves.append(curve)
	# The indexed piece runs across the ramp, road offsets 100..124 at 50..74.
	infra._road_segments.assign([{"road": 0, "offset": 100.0, "length": 24.0, "a": Vector2(0, 50), "b": Vector2(0, 74)}])
	infra._road_buckets = {Vector2i(0, 0): [0]}
	infra.road_spans[0] = [{"center": 112.0, "half": 40.0, "height": 0.5, "ramp": 70.0}]
	infra.road_supports[0] = [{"offset": 112.0, "height": 0.5, "ramp": 100000.0}]
	infra.road_levels[0] = [{"offset": 50.0, "half": 34.0}, {"offset": 170.0, "half": 34.0}]
	infra._road_lengths = PackedFloat32Array([400.0])
	infra._road_closed_flags.assign([false])
	infra._road_calc[0] = [
		{"offset": 50.0, "half": 34.0, "nearest": 0.0, "deck_edge": 104.0, "covered": false, "support_radius": 0.0},
		{"offset": 170.0, "half": 34.0, "nearest": INF, "deck_edge": INF, "covered": false, "support_radius": 70.0}]
	infra._road_calc_ready = true
	var lowest := INF
	for i in 241: lowest = minf(lowest, infra.road_height(0, 100.0 + i * 0.1))
	_check(infra.road_height(0, 100.0) > 0.25 and infra.road_height(0, 124.0) > 0.25 and lowest < 0.17,
		"The two crossings leave a dip between the ends of the piece (lowest %.3f)" % lowest)
	# Below 0.2 from 5.7 units along, at 55.7 across the ramp.
	var dipped: float = infra._embankment_foot(Vector2.ZERO, Vector2(0, 1), 22.0, 55.0, 0.22)
	_check(dipped <= 26.75 and dipped > 26.2, "An embankment tucks before a dip between two level crossings (%.2f)" % dipped)
	# A short indexed piece of a raised road is high in its middle too.
	infra.road_levels.clear()
	infra._road_calc.clear()
	infra.road_supports.clear()
	infra._road_segments.assign([{"road": 0, "offset": 100.0, "length": 0.04, "a": Vector2(0, 60), "b": Vector2(0, 60.04)}])
	var short: float = infra._embankment_foot(Vector2.ZERO, Vector2(0, 1), 22.0, 55.0, 0.5)
	_check(is_equal_approx(short, 55.0), "A short raised road piece leaves the foot full (%.2f)" % short)
	# A crossing with no room drops the deck on 0.001 units, 10 units along.
	infra._road_segments.assign([{"road": 0, "offset": 100.0, "length": 24.0, "a": Vector2(0, 50), "b": Vector2(0, 74)}])
	infra.road_levels[0] = [{"offset": 110.0, "half": 34.0}]
	infra._road_calc[0] = [{"offset": 110.0, "half": 34.0, "nearest": INF, "deck_edge": 0.0005, "covered": false, "support_radius": 70.0}]
	var cuts: Array[float] = infra._profile_cuts(0, 100.0, 124.0)
	_check(cuts.size() == 4 and cuts[2] - cuts[1] <= 0.001 + 0.000001 and infra.road_height(0, 110.0) < 0.48
		and infra.road_height(0, cuts[1] - 0.001) > 0.48 and infra.road_height(0, cuts[2] + 0.001) > 0.48,
		"A level crossing leaves a low sliver between two high sides")
	var sliver: float = infra._embankment_foot(Vector2.ZERO, Vector2(0, 1), 22.0, 55.0, 0.5)
	_check(absf(sliver - 31.0) < 0.01, "An embankment tucks before a low sliver between two cuts (%.2f)" % sliver)


## The triangles of one colour in the built scene's shared surface mesh (scenery
## of a like colour is left out).
func _built_triangles(node: Node, color: Color, result := PackedVector3Array()) -> PackedVector3Array:
	if node is MeshInstance3D and node.mesh != null and node.has_meta("merged"):
		for s in node.mesh.get_surface_count():
			var arrays: Array = node.mesh.surface_get_arrays(s)
			if arrays[Mesh.ARRAY_COLOR] == null: continue
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			var order = arrays[Mesh.ARRAY_INDEX]
			var count: int = vertices.size() if order == null else order.size()
			for t in range(0, count, 3):
				var first: int = t if order == null else order[t]
				var found := colors[first]
				if absf(found.r - color.r) > 0.006 or absf(found.g - color.g) > 0.006 or absf(found.b - color.b) > 0.006: continue
				for k in 3: result.append(node.transform * vertices[t + k if order == null else order[t + k]])
	for child in node.get_children(): result = _built_triangles(child, color, result)
	return result


## The top of the triangles above a map point, -INF where there are none. A point
## up to `slack` of a triangle's size outside it still counts.
func _top_at(triangles: PackedVector3Array, at: Vector2, slack := 0.0001) -> float:
	var p := at * WorldView.SCALE
	var best := -INF
	for t in range(0, triangles.size(), 3):
		var a := triangles[t]
		var ab := Vector2(triangles[t + 1].x - a.x, triangles[t + 1].z - a.z)
		var ac := Vector2(triangles[t + 2].x - a.x, triangles[t + 2].z - a.z)
		var d := ab.cross(ac)
		if absf(d) < 1e-12: continue
		var ap := p - Vector2(a.x, a.z)
		var u := ap.cross(ac) / d
		var v := ab.cross(ap) / d
		if u < -slack or v < -slack or u + v > 1.0 + slack: continue
		best = maxf(best, a.y + u * (triangles[t + 1].y - a.y) + v * (triangles[t + 2].y - a.y))
	return best


## The smallest and largest height of a layer above the surface under it, read
## densely inside each of its triangles wherever that surface is above `floor`.
## `slack` 0 keeps a step of that surface from reaching past its own edge, and
## leaves out slivers thinner than 1 mm, which lie wholly on such an edge.
func _layer_gap(layer: PackedVector3Array, under: PackedVector3Array, floor: float, slack := 0.0001) -> Vector2:
	var gap := Vector2(INF, -INF)
	for t in range(0, layer.size(), 3):
		var one := Vector2(layer[t + 1].x - layer[t].x, layer[t + 1].z - layer[t].z)
		var two := Vector2(layer[t + 2].x - layer[t].x, layer[t + 2].z - layer[t].z)
		if slack == 0.0 and absf(one.cross(two)) < 0.05 * WorldView.SCALE * maxf(one.length(), maxf(two.length(), (two - one).length())): continue
		var centre := (layer[t] + layer[t + 1] + layer[t + 2]) / 3.0
		for i in 7:
			for j in 7 - i:
				var p := layer[t] + (layer[t + 1] - layer[t]) * (i / 6.0) + (layer[t + 2] - layer[t]) * (j / 6.0)
				p = centre.lerp(p, 0.998)
				var below := _top_at(under, Vector2(p.x, p.z) / WorldView.SCALE, slack)
				if below <= floor: continue
				gap = Vector2(minf(gap.x, p.y - below), maxf(gap.y, p.y - below))
	return gap


## A 430-unit way from (0, `y`), straight or bent on an 80-unit radius from 360.
func _ramp_path(y: float, bent: bool) -> PackedVector2Array:
	if not bent: return PackedVector2Array([Vector2(0, y), Vector2(430, y)])
	var path := PackedVector2Array([Vector2(0, y)])
	for i in 36:
		var angle := i * 2.0 / 80.0
		path.append(Vector2(360.0 + 80.0 * sin(angle), y + 80.0 - 80.0 * cos(angle)))
	return path


## A road and a rail dropping from a lake deck within 29 units, rebuilt into a
## view, with forest dirt along `forest`. Returns the built layers.
func _ramp_scene(root: Node3D, bent: bool, forest: PackedVector2Array) -> Dictionary:
	var track = preload("res://scripts/track.gd").new()
	var curve := Curve2D.new()
	for p in _ramp_path(300, bent): curve.add_point(p)
	track.use_curve(curve, false)
	root.add_child(track)
	var state := _RailBridgeState.new()
	state.tracks.append(track)
	state.road_paths = [_ramp_path(0, bent)]
	state.road_bridges = [{"road": 0, "interval": Vector2(300, 400.94)}]
	state.road_forest_active = [forest]
	for y in [0.0, 300.0]:
		state.lakes.append(PackedVector2Array([Vector2(320, y - 40), Vector2(380, y - 40), Vector2(380, y + 40), Vector2(320, y + 40)]))
	var view = WorldView.new()
	root.add_child(view)
	view.textured_details = false
	await view.rebuild(state)
	var result := {"view": view, "track": track.get_instance_id()}
	for layer in [["asphalt", Color("858c88")], ["marks", Color("e5e3ce")], ["forest", Color("9b8461")], ["bed", Color("c5bba0")],
			["earth", WorldView.Palette.ground("summer").lerp(WorldView.Palette.forest("summer"), 0.4)]]:
		result[layer[0]] = _built_triangles(view.static_root, layer[1])
	return result


## Embankment faces never look down, and none looks across its way towards the
## middle (a steep ramp also tilts them along it).
func _faces_out(earth: PackedVector3Array, paths: Array) -> bool:
	var curves: Array[Curve2D] = []
	for path in paths:
		var curve := Curve2D.new()
		for p in path: curve.add_point(p)
		curves.append(curve)
	for t in range(0, earth.size(), 3):
		var normal := _wind_geo(earth[t], earth[t + 1], earth[t + 2])
		if normal.length() < 1e-7: continue
		normal = normal.normalized()
		if normal.y < -0.001: return false
		if normal.y > 0.9: continue
		var centre := (earth[t] + earth[t + 1] + earth[t + 2]) / 3.0
		var at := Vector2(centre.x, centre.z) / WorldView.SCALE
		var away := Vector2(INF, INF)
		for curve in curves:
			var offset := at - curve.sample_baked(curve.get_closest_offset(at))
			if offset.length() < away.length(): away = offset
		if Vector2(normal.x, normal.z).dot(away.normalized()) < -0.25: return false
	return true


## Layers on a 29-unit ramp follow the planes of the surface under them, on a
## straight way and on a bend.
func _ramp_layer_checks() -> void:
	for bent in [false, true]:
		var label := "curved" if bent else "straight"
		var root := Node3D.new()
		get_root().add_child(root)
		var forest := PackedVector2Array()
		for p in _ramp_path(0, bent):
			if p.x >= 352.0: forest.append(p)
		if not bent: forest = PackedVector2Array([Vector2(352, 0), Vector2(430, 0)])
		else: forest.insert(0, Vector2(352, 0))
		var scene := await _ramp_scene(root, bent, forest)
		var infra = scene.view.infrastructure
		_check(infra.road_height(0, 400.94) > 1.1 and infra.rail_height(scene.track, 400.94) > 1.1
			and infra.road_height(0, 430.0) < 0.01, "The %s test road and rail drop from a lake deck within 29 units" % label)
		for layer in [["road", scene.asphalt, -0.009], ["rail", scene.bed, -0.015]]:
			var buried := _layer_gap(scene.earth, layer[1], -INF, 0.0)
			_check(buried.x < INF and buried.y < layer[2], "The %s embankment stays under its surface on a %s ramp (%.4f)" % [layer[0], label, buried.y])
		_check(not scene.earth.is_empty() and _faces_out(scene.earth, [_ramp_path(0, bent), _ramp_path(300, bent)]), "Embankment faces on a %s ramp look up and out" % label)
		# Lower down the bumps of the dirt road fade in.
		var dirt := _layer_gap(scene.forest, scene.asphalt, 0.06, 0.0)
		_check(dirt.x > 0.005 and dirt.x < 0.007 and dirt.y > 0.005 and dirt.y < 0.007, "A forest road lies on the asphalt along a %s ramp (%.4f..%.4f)" % [label, dirt.x, dirt.y])
		if not bent:
			var dashes := _layer_gap(scene.marks, scene.asphalt, -INF)
			var ramp_dash := false
			for v in scene.marks: ramp_dash = ramp_dash or v.x / WorldView.SCALE > 405.0
			_check(ramp_dash and dashes.x > 0.003 and dashes.x < 0.005 and dashes.y > 0.003 and dashes.y < 0.005, "The centre line lies on the asphalt along the ramp (%.4f..%.4f)" % [dashes.x, dashes.y])
		root.free()
	var root := Node3D.new()
	get_root().add_child(root)
	var oblique := await _ramp_scene(root, false, PackedVector2Array([Vector2(360, -18), Vector2(430, 18)]))
	var crossing := _layer_gap(oblique.forest, oblique.asphalt, 0.06, 0.0)
	_check(crossing.x > 0.005 and crossing.x < 0.007 and crossing.y > 0.005 and crossing.y < 0.009, "An oblique forest road lies on the asphalt across its whole width (%.4f..%.4f)" % [crossing.x, crossing.y])
	root.free()
	_long_road_checks()
	_ramp_start_checks()
	_tight_bend_checks()
	_loop_seam_checks()
	_round_join_checks()


## A view whose one road runs along `path` with heights from `profile`.
func _profile_view(root: Node3D, path: PackedVector2Array, profile: Callable):
	var view = WorldView.new()
	root.add_child(view)
	var infra := _ProfileInfra.new()
	infra.profile = profile
	infra.view = view
	infra.geometry = _StubGeom.new()
	var curve := Curve2D.new()
	for p in path: curve.add_point(p)
	infra.road_curves.append(curve)
	view.infrastructure = infra
	return view


## The asphalt of that road.
func _profile_asphalt(view) -> PackedVector3Array:
	var line: Dictionary = view.infrastructure.road_polyline(0)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	view._road_strip(surface, line.points, 28 * WorldView.SCALE, WorldView.ROAD_ASPHALT_HEIGHT, line.heights)
	return surface.commit_to_arrays()[Mesh.ARRAY_VERTEX]


## Where a bent road leaves the flat and climbs, and where it comes down to it,
## the shoulders stay under the asphalt on either way of the bend.
func _ramp_start_checks() -> void:
	var root := Node3D.new()
	get_root().add_child(root)
	for turn in [-1.0, 1.0]:
		var path := PackedVector2Array()
		for i in 81: path.append(Vector2(50.0 * sin(i / 50.0), turn * 50.0 * (1.0 - cos(i / 50.0))))
		for rising in [true, false]:
			var view = _profile_view(root, path, func(at: float) -> float: return clampf((at - 30.0 if rising else 50.0 - at) * 0.05, 0.0, 1.0))
			view.infrastructure._embankments()
			var earth: PackedVector3Array = view._surface_vertices
			var gap := _layer_gap(earth, _profile_asphalt(view), -INF, 0.0)
			_check(gap.x < INF and gap.y < -0.009 and _down_faces(earth) == 0, "A bent ramp %s the flat keeps its shoulders under the asphalt (%.4f)" % ["climbing from" if rising else "coming down to", gap.y])
	root.free()


## How many faces turn downward.
func _down_faces(triangles: PackedVector3Array) -> int:
	var down := 0
	for t in range(0, triangles.size(), 3):
		var normal := _wind_geo(triangles[t], triangles[t + 1], triangles[t + 2])
		if normal.length() >= 1e-7 and normal.normalized().y < -0.001: down += 1
	return down


## A road turning a right angle between two steps, sharper than it is wide: no
## earth face turns downward and none rises through the asphalt.
func _tight_bend_checks() -> void:
	var root := Node3D.new()
	get_root().add_child(root)
	for turn in [-1.0, 1.0]:
		var path := PackedVector2Array([Vector2(0, 0), Vector2(40, 0), Vector2(40, turn * 40)])
		for rising in [true, false]:
			var view = _profile_view(root, path, func(at: float) -> float: return clampf((at - 20.0 if rising else 60.0 - at) * 0.05, 0.0, 1.0))
			view.infrastructure._embankments()
			var earth: PackedVector3Array = view._surface_vertices
			var down := _down_faces(earth)
			var gap := _layer_gap(earth, _profile_asphalt(view), -INF, 0.0)
			_check(down == 0 and gap.x < INF and gap.y < -0.009, "A right-angle bend %s keeps its earth face up and under the asphalt (%d down, %.4f)" % ["climbing" if rising else "falling", down, gap.y])
	root.free()


## Dirt crossing the round join of a raised bend, with a lower stretch of the same
## road running underneath, stays on the join.
func _round_join_checks() -> void:
	var root := Node3D.new()
	get_root().add_child(root)
	var path := PackedVector2Array([Vector2(-10, 0), Vector2(0, 0), Vector2(0, 10), Vector2(10, 10), Vector2(10, -30)])
	var view = _profile_view(root, path, func(at: float) -> float: return clampf(1.0 - (at - 20.0) * 0.03, 0.2, 1.0))
	var geometry := WorldView.State.Geometry.new()
	geometry.road_forest = [PackedVector2Array([Vector2(-6, -14), Vector2(14, 6)])]
	view._forest_roads(geometry)
	var dirt := _layer_gap(view._surface_vertices, _profile_asphalt(view), 0.06, 0.0)
	_check(dirt.x > 0.005 and dirt.x < 0.007 and dirt.y > 0.005 and dirt.y < 0.007, "A forest road lies on the round join above a lower stretch (%.4f..%.4f)" % [dirt.x, dirt.y])
	root.free()


## Forest dirt finds the decks on both sides of a raised loop's closing point.
func _loop_seam_checks() -> void:
	var root := Node3D.new()
	get_root().add_child(root)
	var small := PackedVector2Array([Vector2(0, 0), Vector2(80, 0), Vector2(80, 20), Vector2(0, 20), Vector2(0, 0)])
	var loop = _profile_view(root, small, func(_at: float) -> float: return 0.5)
	var found: Array[int] = loop._raised_steps(0, Vector2(2, 0))
	found.sort()
	_check(loop.infrastructure.road_polyline(0).offsets.size() == 21 and found == [0, 1, 2, 3, 4, 15, 16, 17, 18, 19],
		"A lookup beside a loop's closing point takes the steps from both its ends (%s)" % [found])
	var path := PackedVector2Array()
	for i in 201: path.append(Vector2(200.0 * sin(i * TAU / 200.0), 200.0 - 200.0 * cos(i * TAU / 200.0)))
	path[200] = path[0]
	var length := TAU * 200.0
	var view = _profile_view(root, path, func(at: float) -> float: return clampf(0.6 + wrapf(at, -length * 0.5, length * 0.5) * 0.012, 0.0, 1.14))
	var geometry := WorldView.State.Geometry.new()
	geometry.road_forest = [PackedVector2Array([Vector2(-30, -14), Vector2(30, 20)])]
	view._forest_roads(geometry)
	var dirt := _layer_gap(view._surface_vertices, _profile_asphalt(view), 0.06, 0.0)
	_check(dirt.x > 0.005 and dirt.x < 0.007 and dirt.y > 0.005 and dirt.y < 0.007, "A forest road lies on the asphalt across a raised loop's closing point (%.4f..%.4f)" % [dirt.x, dirt.y])
	root.free()


## Far along a long road, offsets one 32-bit float apart neither repeat nor
## divide by zero.
func _long_road_checks() -> void:
	var infra := Infrastructure.new()
	var curve := Curve2D.new()
	curve.add_point(Vector2.ZERO)
	curve.add_point(Vector2(40000, 0))
	infra.road_curves.append(curve)
	infra.road_spans = {0: [{"center": 39989.9985, "half": 0.0}]}
	var offsets := infra.road_offsets(0, 10.0)
	var rising := offsets.size() > 4000
	for i in offsets.size() - 1: rising = rising and offsets[i + 1] > offsets[i]
	_check(rising, "Offsets along a long road strictly rise")
	var line := {"offsets": PackedFloat32Array([0, 10, 10, 20, 20]), "points": PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(10, 0), Vector2(20, 0), Vector2(20, 0)]),
		"heights": PackedFloat32Array([0, 1, 1, 2, 2])}
	var finite := true
	for at in [-1.0, 0.0, 10.0, 20.0, 21.0]: finite = finite and WorldView._on_polyline(line, at).is_finite()
	_check(finite, "A repeated offset is read without dividing by zero")


func _shoulder_vertices(view, path: PackedVector2Array, heights: PackedFloat32Array) -> PackedVector3Array:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	view._shoulder_strip(surface, path, heights, 0)
	var vertices = surface.commit_to_arrays()[Mesh.ARRAY_VERTEX]
	return PackedVector3Array() if vertices == null else vertices


## Regression checks for the Stage 1 winding audit: every generator must emit
## clockwise front faces whose geometric normal (v2-v0).cross(v1-v0) points
## outward and aligns with the vertex normals.
func _winding_checks() -> void:
	# One root in the tree owns every helper node below: entering the tree runs
	# WorldView._ready, which parents the view's own nodes, so freeing the root
	# at the end releases all rendering resources instead of leaking orphans.
	var root := Node3D.new()
	get_root().add_child(root)
	# Rail and road embankments on a straight elevated track (both slopes).
	var rail_view = WorldView.new()
	root.add_child(rail_view)
	var rail_infra = _StraightInfra.new()
	rail_infra.view = rail_view
	rail_infra.geometry = _StubGeom.new()
	rail_infra.tracks = {7: _FakeTrack.new()}
	var rail_before: int = rail_view._surface_vertices.size()
	rail_infra._embankments()
	var rail_verts := PackedVector3Array()
	rail_verts.append_array(rail_view._surface_vertices.slice(rail_before))
	var rail_norms := PackedVector3Array()
	rail_norms.append_array(rail_view._surface_normals.slice(rail_before))
	_check(_wind_axis_ok(rail_verts, Vector3.UP) and _wind_norm_axis_ok(rail_verts, rail_norms, Vector3.UP) and _wind_dot_ok(rail_verts, rail_norms), "Rail embankment faces up on both sides with aligned normals")
	var road_view = WorldView.new()
	root.add_child(road_view)
	var road_infra = _StraightInfra.new()
	road_infra.view = road_view
	road_infra.geometry = _StubGeom.new()
	var curve := Curve2D.new()
	curve.add_point(Vector2(-120, 0))
	curve.add_point(Vector2(120, 0))
	road_infra.road_curves.assign([curve])
	var road_before: int = road_view._surface_vertices.size()
	road_infra._embankments()
	var road_verts := PackedVector3Array()
	road_verts.append_array(road_view._surface_vertices.slice(road_before))
	var road_norms := PackedVector3Array()
	road_norms.append_array(road_view._surface_normals.slice(road_before))
	_check(_wind_axis_ok(road_verts, Vector3.UP) and _wind_norm_axis_ok(road_verts, road_norms, Vector3.UP) and _wind_dot_ok(road_verts, road_norms), "Road embankment faces up on both sides with aligned normals")
	# Tunnel outer shell, shadow caster, inner lining and both portals.
	var tunnel_view = WorldView.new()
	root.add_child(tunnel_view)
	var tunnel_infra = _StraightInfra.new()
	tunnel_infra.view = tunnel_view
	tunnel_infra.geometry = _StubGeom.new()
	tunnel_infra.tracks = {7: _FakeTrack.new()}
	tunnel_infra._tunnel(_FakeTunnelFeature.new())
	var shell_verts := PackedVector3Array()
	var caster_verts := PackedVector3Array()
	for kid in tunnel_view.static_root.get_children():
		if kid is MeshInstance3D and kid.has_meta("tunnel_shell"):
			var shell_cat: Array = _wind_concat(kid.mesh)
			shell_verts = shell_cat[0]
		elif kid is MeshInstance3D and kid.has_meta("tunnel_shadow"):
			var caster_cat: Array = _wind_concat(kid.mesh)
			caster_verts = caster_cat[0]
	_check(_wind_radial_ok(shell_verts, 1.0), "Tunnel outer shell faces outward")
	_check(_wind_radial_ok(caster_verts, 1.0), "Tunnel shadow caster faces outward")
	var merged_verts: PackedVector3Array = tunnel_view._surface_vertices
	var portal_start_at: int = merged_verts.size() - 144
	var inner_verts := PackedVector3Array()
	inner_verts.append_array(merged_verts.slice(0, portal_start_at))
	var portal_first := PackedVector3Array()
	portal_first.append_array(merged_verts.slice(portal_start_at, portal_start_at + 72))
	var portal_second := PackedVector3Array()
	portal_second.append_array(merged_verts.slice(portal_start_at + 72, merged_verts.size()))
	_check(_wind_radial_ok(inner_verts, -1.0), "Tunnel lining faces into the cavity")
	_check(_wind_axis_ok(portal_first, Vector3(-1, 0, 0)), "Tunnel start portal faces along -tangent")
	_check(_wind_axis_ok(portal_second, Vector3(1, 0, 0)), "Tunnel end portal faces along +tangent")
	# Curved-track tunnel lining: inward winding with the original diagonal kept.
	var curved_view = WorldView.new()
	root.add_child(curved_view)
	var curved_infra = _CurvedInfra.new()
	curved_infra.view = curved_view
	curved_infra.geometry = _StubGeom.new()
	curved_infra.tracks = {7: _FakeTrack.new()}
	var curved_feature = _FakeTunnelFeature.new()
	curved_infra._tunnel(curved_feature)
	var curved_merged: PackedVector3Array = curved_view._surface_vertices
	var curved_inner := PackedVector3Array()
	curved_inner.append_array(curved_merged.slice(0, maxi(0, curved_merged.size() - 144)))
	_check(_wind_radial_curved_ok(curved_inner, -1.0), "Curved tunnel lining faces into the cavity")
	var curved_lo: float = maxf(0.0, curved_feature.offset - curved_feature.half_length)
	var curved_hi: float = minf(240.0, curved_feature.offset + curved_feature.half_length)
	var curved_steps: int = maxi(2, ceili((curved_hi - curved_lo) / 10.0))
	var curved_profiles: Array = []
	for ci in curved_steps + 1:
		curved_profiles.append(curved_infra._arch_profile(7, lerpf(curved_lo, curved_hi, float(ci) / curved_steps)))
	var diagonal_ok: bool = curved_inner.size() == curved_steps * 72
	if diagonal_ok:
		for step_i in curved_steps:
			for ring_i in 12:
				var quad_base := (step_i * 12 + ring_i) * 6
				if curved_inner[quad_base] != curved_profiles[step_i][1][ring_i + 1] or curved_inner[quad_base + 2] != curved_profiles[step_i + 1][1][ring_i]:
					diagonal_ok = false
	_check(diagonal_ok, "Curved tunnel lining retains the original a[ring+1] to b[ring] diagonal")
	# House roof and booth gable shells.
	var scenery = Scenery.new()
	scenery.view = WorldView.new()
	root.add_child(scenery.view)
	scenery.geometry = _StubGeom.new()
	var roof_parent := Node3D.new()
	root.add_child(roof_parent)
	scenery._roof(roof_parent, 2.0, 3.0, 1.0, Color.RED)
	var roof_cat: Array = _wind_concat(roof_parent.get_child(0).mesh)
	var roof_verts: PackedVector3Array = roof_cat[0]
	var roof_norms: PackedVector3Array = roof_cat[1]
	_check(_wind_outward_ok(roof_verts, _wind_centre_of(roof_verts)) and _wind_dot_ok(roof_verts, roof_norms), "House roof faces outward on both slopes and gables")
	var gable_parent := Node3D.new()
	root.add_child(gable_parent)
	scenery._gable(gable_parent, Vector3(1.0, 0.5, 2.0), Vector3(2.0, 0.5, 3.0), Color.RED)
	var gable_cat: Array = _wind_concat(gable_parent.get_child(0).mesh)
	var gable_verts: PackedVector3Array = gable_cat[0]
	var gable_norms: PackedVector3Array = gable_cat[1]
	_check(_wind_outward_ok(gable_verts, _wind_centre_of(gable_verts)) and _wind_dot_ok(gable_verts, gable_norms), "Booth gable roof faces outward on both slopes and ends")
	# (roof and gable parents are owned by root and freed with it below)
	# Car cabin glass prism from a clockwise and a counter-clockwise profile.
	var glass_cat: Array = _wind_concat(DetailModels.glass_mesh())
	var glass_verts: PackedVector3Array = glass_cat[0]
	var glass_norms: PackedVector3Array = glass_cat[1]
	_check(_wind_outward_ok(glass_verts, _wind_centre_of(glass_verts)) and _wind_volume(glass_verts) > 0.0 and _wind_dot_ok(glass_verts, glass_norms), "Car cabin glass faces outward with positive volume")
	var detail = DetailModels.new(root)
	var ccw_profile := PackedVector2Array(DetailModels.CABIN)
	ccw_profile.reverse()
	for profile_case in [PackedVector2Array(DetailModels.CABIN), ccw_profile]:
		var prism_parent := Node3D.new()
		root.add_child(prism_parent)
		detail._prism(prism_parent, profile_case, 0.65, "799eaa")
		var prism_cat: Array = _wind_concat(prism_parent.get_child(0).mesh)
		var prism_verts: PackedVector3Array = prism_cat[0]
		var prism_norms: PackedVector3Array = prism_cat[1]
		_check(_wind_outward_ok(prism_verts, _wind_centre_of(prism_verts)) and _wind_volume(prism_verts) > 0.0 and _wind_dot_ok(prism_verts, prism_norms), "Detail prism faces outward for either profile orientation")
	# Christmas cap (dress 1): frustum segments and the assembled cap.
	var characters = CharacterModels.new()
	characters._segments = 12
	var band_st := SurfaceTool.new()
	band_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	characters._frustum(band_st, Vector3.ZERO, Vector2(0.122, 0.118), Vector3(0, 0.045, 0), Vector2(0.122, 0.118))
	var band_cat: Array = _wind_st(band_st)
	var band_verts: PackedVector3Array = band_cat[0]
	var band_norms: PackedVector3Array = band_cat[1]
	_check(_wind_outward_ok(band_verts, Vector3(0, 0.0225, 0)) and _wind_dot_ok(band_verts, band_norms), "Christmas cap band frustum faces outward")
	var cone_st := SurfaceTool.new()
	cone_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	characters._frustum(cone_st, Vector3(0, 0.04, 0), Vector2(0.122, 0.118), Vector3(-0.018, 0.085, 0), Vector2(0.1, 0.097))
	var cone_cat: Array = _wind_st(cone_st)
	var cone_verts: PackedVector3Array = cone_cat[0]
	var cone_norms: PackedVector3Array = cone_cat[1]
	_check(_wind_outward_ok(cone_verts, Vector3(-0.009, 0.0625, 0)) and _wind_dot_ok(cone_verts, cone_norms), "Christmas cap cone frustum faces outward")
	characters.view = WorldView.new()
	root.add_child(characters.view)
	var cap_model := Node3D.new()
	root.add_child(cap_model)
	characters._cap(cap_model, Vector3(0, 0.5, 0), Vector2(0.127, 0.123))
	for ci in mini(2, cap_model.get_child_count()):
		var cap_cat: Array = _wind_concat(cap_model.get_child(ci).mesh)
		var cap_verts: PackedVector3Array = cap_cat[0]
		var cap_norms: PackedVector3Array = cap_cat[1]
		_check(_wind_outward_ok(cap_verts, Vector3(0, 0.5, 0)) and _wind_dot_ok(cap_verts, cap_norms), "Assembled Christmas-dress cap part %d faces outward" % ci)
	# (cap model and its view are owned by root below)
	# Junction sign post box, front stroke and plate, then every full sign mesh.
	var sign_box_st := SurfaceTool.new()
	sign_box_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	SignModels._box(sign_box_st, Vector3(0.3, 0.4, 0.1), Vector3(0.014, 0.4, 0.014), Color.WHITE)
	var sign_box_cat: Array = _wind_st(sign_box_st)
	var sign_box_verts: PackedVector3Array = sign_box_cat[0]
	var sign_box_norms: PackedVector3Array = sign_box_cat[1]
	_check(_wind_outward_ok(sign_box_verts, Vector3(0.3, 0.4, 0.1)) and _wind_dot_ok(sign_box_verts, sign_box_norms), "Sign post box faces outward on all five faces")
	var stroke_st := SurfaceTool.new()
	stroke_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	SignModels._stroke(stroke_st, Vector3.ZERO, Vector2(0, 0), Vector2(1, 0.3), 0.05, Color.WHITE)
	var stroke_cat: Array = _wind_st(stroke_st)
	var stroke_verts: PackedVector3Array = stroke_cat[0]
	var stroke_norms: PackedVector3Array = stroke_cat[1]
	_check(_wind_axis_ok(stroke_verts, Vector3(0, 0, 1)) and _wind_dot_ok(stroke_verts, stroke_norms), "Sign front stroke faces +Z with the plate")
	var plate_st := SurfaceTool.new()
	plate_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var plate_outline := SignModels._shape(0.085, 8, PI / 8.0)
	SignModels._plate(plate_st, Vector3.ZERO, plate_outline, [[plate_outline, Color.WHITE]])
	var plate_cat: Array = _wind_st(plate_st)
	var plate_verts: PackedVector3Array = plate_cat[0]
	var plate_norms: PackedVector3Array = plate_cat[1]
	_check(_wind_outward_ok(plate_verts, Vector3.ZERO) and _wind_volume(plate_verts) > 0.0 and _wind_dot_ok(plate_verts, plate_norms), "Sign plate front, back and rim face outward")
	for kind in ["main", "yield", "stop"]:
		for winter in [false, true]:
			var sign_cat: Array = _wind_concat(SignModels.mesh(kind, winter))
			var sign_verts: PackedVector3Array = sign_cat[0]
			var sign_norms: PackedVector3Array = sign_cat[1]
			_check(_wind_dot_ok(sign_verts, sign_norms) and _wind_closed_ok(sign_verts), "Sign mesh %s in %s has aligned normals and an outward plate" % [kind, "winter" if winter else "summer"])
	# Traffic-light housings (rotated boxes), discs and limbs, then full meshes.
	var rbox_st := SurfaceTool.new()
	rbox_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	TrafficLightModels._rbox(rbox_st, Vector3(0.1, 0.55, 0.05), Vector3(0.115, 0.34, 0.095), Basis.IDENTITY, Color.WHITE)
	var rbox_cat: Array = _wind_st(rbox_st)
	var rbox_verts: PackedVector3Array = rbox_cat[0]
	var rbox_norms: PackedVector3Array = rbox_cat[1]
	_check(_wind_outward_ok(rbox_verts, Vector3(0.1, 0.55, 0.05)) and _wind_dot_ok(rbox_verts, rbox_norms), "Traffic-light housing box faces outward on all faces")
	var visor_st := SurfaceTool.new()
	visor_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	TrafficLightModels._rbox(visor_st, Vector3(0, 0.55, 0.05), Vector3(0.092, 0.007, 0.08), Basis(Vector3.RIGHT, 0.35), Color.WHITE)
	var visor_cat: Array = _wind_st(visor_st)
	var visor_verts: PackedVector3Array = visor_cat[0]
	var visor_norms: PackedVector3Array = visor_cat[1]
	_check(_wind_outward_ok(visor_verts, Vector3(0, 0.55, 0.05)) and _wind_dot_ok(visor_verts, visor_norms), "Tilted visor box faces outward on all faces")
	var disc_st := SurfaceTool.new()
	disc_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	TrafficLightModels._disc(disc_st, Vector3(0, 0, 0.002), 0.036, Color.WHITE)
	var disc_cat: Array = _wind_st(disc_st)
	var disc_verts: PackedVector3Array = disc_cat[0]
	var disc_norms: PackedVector3Array = disc_cat[1]
	_check(_wind_axis_ok(disc_verts, Vector3(0, 0, 1)) and _wind_dot_ok(disc_verts, disc_norms), "Traffic-light disc faces +Z")
	var limb_st := SurfaceTool.new()
	limb_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	TrafficLightModels._limb(limb_st, Vector2(0, 0.007), Vector2(0.012, -0.008), 0.006)
	var limb_cat: Array = _wind_st(limb_st)
	var limb_verts: PackedVector3Array = limb_cat[0]
	var limb_norms: PackedVector3Array = limb_cat[1]
	_check(_wind_axis_ok(limb_verts, Vector3(0, 0, 1)) and _wind_dot_ok(limb_verts, limb_norms), "Pedestrian limb quad faces +Z")
	var lens_cat: Array = _wind_concat(TrafficLightModels.lens_mesh())
	var lens_verts: PackedVector3Array = lens_cat[0]
	var lens_norms: PackedVector3Array = lens_cat[1]
	_check(_wind_outward_ok(lens_verts, _wind_centre_of(lens_verts)) and _wind_dot_ok(lens_verts, lens_norms), "Lit lens dome faces outward")
	for walking in [false, true]:
		var ped_cat: Array = _wind_concat(TrafficLightModels.ped_lens_mesh(walking, Color.RED))
		var ped_verts: PackedVector3Array = ped_cat[0]
		var ped_norms: PackedVector3Array = ped_cat[1]
		_check(_wind_axis_ok(ped_verts, Vector3(0, 0, 1)) and _wind_dot_ok(ped_verts, ped_norms), "Pedestrian lens (%s figure) faces +Z with aligned normals" % ("walking" if walking else "standing"))
	for lod_case in [[0, false], [1, true]]:
		var vehicle_cat: Array = _wind_concat(TrafficLightModels.mesh(lod_case[0], lod_case[1]))
		var vehicle_verts: PackedVector3Array = vehicle_cat[0]
		var vehicle_norms: PackedVector3Array = vehicle_cat[1]
		_check(_wind_dot_ok(vehicle_verts, vehicle_norms), "Vehicle traffic-light mesh LOD %d has aligned normals" % lod_case[0])
		var ped_mesh_cat: Array = _wind_concat(TrafficLightModels.pedestrian_mesh(lod_case[0], lod_case[1]))
		var ped_mesh_verts: PackedVector3Array = ped_mesh_cat[0]
		var ped_mesh_norms: PackedVector3Array = ped_mesh_cat[1]
		_check(_wind_dot_ok(ped_mesh_verts, ped_mesh_norms), "Pedestrian traffic-light mesh LOD %d has aligned normals" % lod_case[0])
	# Christmas decorations: standalone helpers, then the assembled meshes.
	var octa_st := SurfaceTool.new()
	octa_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	ChristmasModels._octa(octa_st, Vector3(0.3, -0.2, 0.1), 0.05)
	var octa_cat: Array = _wind_st(octa_st)
	var octa_verts: PackedVector3Array = octa_cat[0]
	var octa_norms: PackedVector3Array = octa_cat[1]
	_check(_wind_outward_ok(octa_verts, Vector3(0.3, -0.2, 0.1)) and _wind_volume(octa_verts) > 0.0 and _wind_dot_ok(octa_verts, octa_norms), "Christmas octahedron faces outward")
	var xcone_st := SurfaceTool.new()
	xcone_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	ChristmasModels._cone(xcone_st, Vector3.ZERO, 0.36, 0.3)
	var xcone_cat: Array = _wind_st(xcone_st)
	var xcone_verts: PackedVector3Array = xcone_cat[0]
	var xcone_norms: PackedVector3Array = xcone_cat[1]
	_check(_wind_outward_ok(xcone_verts, Vector3(0, 0.075, 0)) and _wind_dot_ok(xcone_verts, xcone_norms), "Christmas tree cone faces outward")
	var tube_st := SurfaceTool.new()
	tube_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	ChristmasModels._tube(tube_st, Vector3.ZERO, Vector3(0, 0.14, 0), 0.035)
	var tube_cat: Array = _wind_st(tube_st)
	var tube_verts: PackedVector3Array = tube_cat[0]
	var tube_norms: PackedVector3Array = tube_cat[1]
	_check(_wind_outward_ok(tube_verts, Vector3(0, 0.07, 0)) and _wind_dot_ok(tube_verts, tube_norms), "Christmas tube faces outward")
	var tube_down_st := SurfaceTool.new()
	tube_down_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	ChristmasModels._tube(tube_down_st, Vector3(0, 0.14, 0), Vector3.ZERO, 0.035)
	var tube_down_cat: Array = _wind_st(tube_down_st)
	var tube_down_verts: PackedVector3Array = tube_down_cat[0]
	var tube_down_norms: PackedVector3Array = tube_down_cat[1]
	_check(_wind_outward_ok(tube_down_verts, Vector3(0, 0.07, 0)) and _wind_dot_ok(tube_down_verts, tube_down_norms), "Downward Christmas tube faces outward")
	var ball_st := SurfaceTool.new()
	ball_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	ChristmasModels._ball(ball_st, Vector3(0.1, 0.2, 0.3), 0.2, Color.WHITE)
	var ball_cat: Array = _wind_st(ball_st)
	var ball_verts: PackedVector3Array = ball_cat[0]
	var ball_norms: PackedVector3Array = ball_cat[1]
	_check(_wind_outward_ok(ball_verts, Vector3(0.1, 0.2, 0.3)) and _wind_dot_ok(ball_verts, ball_norms), "Christmas ball faces outward")
	var prism_up_st := SurfaceTool.new()
	prism_up_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	ChristmasModels._prism(prism_up_st, Vector3.ZERO, Vector3(0, 0.1, 0), 0.15, Color.WHITE)
	var prism_up_cat: Array = _wind_st(prism_up_st)
	var prism_up_verts: PackedVector3Array = prism_up_cat[0]
	var prism_up_norms: PackedVector3Array = prism_up_cat[1]
	_check(_wind_outward_ok(prism_up_verts, Vector3(0, 0.05, 0)) and _wind_volume(prism_up_verts) > 0.0 and _wind_dot_ok(prism_up_verts, prism_up_norms), "Upward Christmas prism faces outward")
	var prism_down_st := SurfaceTool.new()
	prism_down_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	ChristmasModels._prism(prism_down_st, Vector3(0.082, 0.459, 0.049), Vector3(0.082, 0.41, 0.082), 0.023, Color.WHITE)
	var prism_down_cat: Array = _wind_st(prism_down_st)
	var prism_down_verts: PackedVector3Array = prism_down_cat[0]
	var prism_down_norms: PackedVector3Array = prism_down_cat[1]
	_check(_wind_outward_ok(prism_down_verts, Vector3(0.082, 0.4345, 0.0655)) and _wind_volume(prism_down_verts) > 0.0 and _wind_dot_ok(prism_down_verts, prism_down_norms), "Slanted downward Christmas prism (snowman bell) faces outward")
	var spike_st := SurfaceTool.new()
	spike_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	ChristmasModels._spike(spike_st, Vector3(0, 0.73, 0.105), Vector3(0, 0.725, 0.19), 0.02, Color.ORANGE)
	var spike_cat: Array = _wind_st(spike_st)
	var spike_verts: PackedVector3Array = spike_cat[0]
	var spike_norms: PackedVector3Array = spike_cat[1]
	_check(_wind_volume(spike_verts) > 0.0 and _wind_dot_ok(spike_verts, spike_norms), "Christmas spike keeps the outward cone winding")
	var star_st := SurfaceTool.new()
	star_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	ChristmasModels._star(star_st, Vector3(0, 1, 0), 0.06, 0.026)
	var star_cat: Array = _wind_st(star_st)
	var star_verts: PackedVector3Array = star_cat[0]
	var star_norms: PackedVector3Array = star_cat[1]
	_check(_wind_axis_ok(star_verts, Vector3(0, 0, 1)) and _wind_dot_ok(star_verts, star_norms), "Christmas star faces +Z")
	var spruce_cat: Array = _wind_concat(ChristmasModels.spruce(1.5, 31, false))
	var spruce_verts: PackedVector3Array = spruce_cat[0]
	var spruce_norms: PackedVector3Array = spruce_cat[1]
	_check(_wind_dot_ok(spruce_verts, spruce_norms) and _wind_closed_ok(spruce_verts), "Spruce baubles face outward with aligned normals")
	var wreath_cat: Array = _wind_concat(ChristmasModels.wreath(Vector3.ZERO, 0.3))
	var wreath_verts: PackedVector3Array = wreath_cat[0]
	var wreath_norms: PackedVector3Array = wreath_cat[1]
	_check(_wind_dot_ok(wreath_verts, wreath_norms) and _wind_closed_ok(wreath_verts), "Wreath ring and berries face outward")
	var garland_cat: Array = _wind_concat(ChristmasModels.garland(Vector3(-1, 1, 0), Vector3(1, 1, 0), 0.05, 12, null, false))
	var garland_verts: PackedVector3Array = garland_cat[0]
	var garland_norms: PackedVector3Array = garland_cat[1]
	_check(_wind_dot_ok(garland_verts, garland_norms) and _wind_closed_ok(garland_verts), "Garland bulbs face outward")
	var gift_cat: Array = _wind_concat(ChristmasModels.gift())
	var gift_verts: PackedVector3Array = gift_cat[0]
	var gift_norms: PackedVector3Array = gift_cat[1]
	_check(_wind_dot_ok(gift_verts, gift_norms) and _wind_closed_ok(gift_verts) and _wind_open_hint_ok(gift_verts, Vector3(0, 0.21, 0)), "Gift top and side ribbon bands and bow face outward")
	var xmas_snowman_cat: Array = _wind_concat(ChristmasModels.snowman())
	var xmas_snowman_verts: PackedVector3Array = xmas_snowman_cat[0]
	var xmas_snowman_norms: PackedVector3Array = xmas_snowman_cat[1]
	_check(_wind_dot_ok(xmas_snowman_verts, xmas_snowman_norms) and _wind_closed_ok(xmas_snowman_verts), "Christmas snowman parts face outward with aligned normals")
	# Buildable snowman: carrot cone, hat tube and fans, then melt and remains.
	var carrot_base := Vector3(-0.08, 0.018, 0.14)
	var carrot_tip := carrot_base + Vector3(-0.16, 0.0, 0.03)
	var carrot_st := SurfaceTool.new()
	carrot_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	SnowmanModels._cone(carrot_st, carrot_base, carrot_tip, 0.032, Color.ORANGE)
	var carrot_cat: Array = _wind_st(carrot_st)
	var carrot_verts: PackedVector3Array = carrot_cat[0]
	var carrot_norms: PackedVector3Array = carrot_cat[1]
	_check(_wind_outward_ok(carrot_verts, (carrot_base + carrot_tip) * 0.5) and _wind_volume(carrot_verts) > 0.0 and _wind_dot_ok(carrot_verts, carrot_norms), "Snowman carrot cone faces outward")
	var hat_st := SurfaceTool.new()
	hat_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	SnowmanModels._tube(hat_st, Vector3(0.02, 0.07, 0.04), Vector3(0.11, 0.07, 0.04), 0.035, Color.BLACK)
	var hat_cat: Array = _wind_st(hat_st)
	var hat_verts: PackedVector3Array = hat_cat[0]
	var hat_norms: PackedVector3Array = hat_cat[1]
	_check(_wind_outward_ok(hat_verts, Vector3(0.065, 0.07, 0.04)) and _wind_volume(hat_verts) > 0.0 and _wind_dot_ok(hat_verts, hat_norms), "Snowman hat tube faces outward")
	var fan_st := SurfaceTool.new()
	fan_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	SnowmanModels._fan(fan_st, Vector3(0, 0.002, 0), Vector3.RIGHT, Vector3.BACK, Vector2(0.26, 0.2), SnowmanModels.WATER)
	var fan_cat: Array = _wind_st(fan_st)
	var fan_verts: PackedVector3Array = fan_cat[0]
	var fan_norms: PackedVector3Array = fan_cat[1]
	_check(_wind_axis_ok(fan_verts, Vector3.UP) and _wind_dot_ok(fan_verts, fan_norms), "Snowman puddle fan faces up")
	var melt_cat: Array = _wind_concat(SnowmanModels.melt())
	var melt_verts: PackedVector3Array = melt_cat[0]
	var melt_norms: PackedVector3Array = melt_cat[1]
	_check(_wind_dot_ok(melt_verts, melt_norms) and _wind_closed_ok(melt_verts), "Melted snowman cones face outward with aligned normals")
	var remains_cat: Array = _wind_concat(SnowmanModels.remains())
	var remains_verts: PackedVector3Array = remains_cat[0]
	var remains_norms: PackedVector3Array = remains_cat[1]
	_check(_wind_dot_ok(remains_verts, remains_norms) and _wind_closed_ok(remains_verts), "Snowman remains cones face outward with aligned normals")
	root.free()
