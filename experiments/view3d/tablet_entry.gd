extends Node
const Experiment := preload("res://experiments/view3d/experiment.gd")
const Comparison := preload("res://experiments/view3d/comparison.gd")
const RenderOptions := preload("res://scripts/view3d/render_options.gd")
const PersonLookAssign := preload("res://scripts/person_look_assign.gd")
const PerfFixes := preload("res://experiments/view3d/perf_fixes.gd")
const SmokeVariants := preload("res://scripts/smoke_variants.gd")
var panel := PanelContainer.new()
var status := Label.new()
var buttons: Dictionary = {}
var fixture := "demo"
var busy := false
## A reduced gameplay view set for the Character Art III A/B: only views where
## people are visible plus the full-platform crowd view. Comes from the request JSON.
var request_people_only := false
var request_people_views: PackedStringArray = []
var request_animal_crowd := false
var request_render_scale := 1.0
## Diagnostic frame-guard switch from the request (`frame_guard`, default on).
var request_frame_guard := "on"
var request_include_crowd := false
var request_script_diag := false
var request_switch_diag := false
## Optional steady window (request `steady_from`), off when 0.
var request_steady_from := 0.0
## V-C season overrides for the S5 scenario (request `vc_season`, `vc_christmas`).
var request_vc_season := ""
var request_vc_christmas := ""
## E5: hitch recorder window, thresholds and views from the request JSON.
var request_hitch_threshold := 0.0
var request_hitch_minor_threshold := 0.0
var request_hitch_seconds := 0.0
var request_hitch_views: PackedStringArray = []
var request_hitch_no_probes := false
## VII-A one-factor hitch switches from the request JSON (defaults: production).
var request_hitch_shadows := -1
var request_hitch_walk_limit := -1
var request_hitch_walk_shader := false
var request_hitch_traffic_off := false
var request_hitch_viewport_scale := 1.0
## Astronomical-sky A/B switches from the request JSON (hitch_gameplay only;
## empty keeps the fixture world and the player's sky preferences).
var request_sky_phase := ""
var request_sky_mode := ""
var request_sky_renderer := ""
## Astronomical Sky II-C automatic-cycle switches from the request JSON
## (hitch_gameplay only; -1/0 unset keeps the fixture world defaults).
var request_day_auto := -1
var request_day_auto_minutes := 0
var request_day_progress := -1.0
## Benchmark-only automatic seasons with a shortened interval (0 = unset).
var request_season_auto_seconds := 0
## Fixed sky datetime from the request JSON (hitch_gameplay only; empty
## keeps the fixture date). Format-checked here, parsed by the game.
var request_sky_datetime := ""
## Fixed sky weather from the request JSON (hitch_gameplay only; empty
## keeps the fixture weather). Applied through Main._set_weather.
var request_sky_weather := ""
## Astronomical Sky III deep-sky toggles from the request JSON (''|on|off;
## III+ APKs only, empty keeps production).
var request_sky_milky_way := ""
var request_sky_planets := ""
var request_sky_voice := ""
## Etapa IV Sky Explorer scenario from the request JSON (hitch_gameplay
## only, near view; empty keeps production behaviour).
var request_sky_explorer_scenario := ""
const REQUEST_PATH := "/sdcard/Android/data/cz.vlacky.hra.benchmark/files/vlacky-benchmark-request.json"

func _ready() -> void:
	AudioServer.set_bus_mute(0, true)
	Input.emulate_mouse_from_touch = true
	var ui := CanvasLayer.new()
	add_child(ui)
	ui.add_child(panel)
	panel.position = Vector2(24, 24)
	panel.anchor_right = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_right = -24.0
	panel.offset_bottom = -24.0
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	panel.add_child(column)
	status.text = "3D experiment / bez ukládání"
	column.add_child(status)
	var worlds := HBoxContainer.new()
	column.add_child(worlds)
	for entry in [["demo", "Malý"], ["regular", "Větší"], ["stress", "Zátěžový"], ["village", "Vesnička"], ["town", "Městečko"], ["waterside", "U vody"]]:
		var button := Button.new()
		button.text = entry[1]
		button.toggle_mode = true
		button.custom_minimum_size = Vector2(128, 48)
		worlds.add_child(button)
		buttons["fixture_" + entry[0]] = button
		button.pressed.connect(choose_fixture.bind(entry[0]))
	for entry in [["tablet_fixed", "Diagnostika – pevný krok"], ["tablet", "Změřit – tabletové stíny"], ["tablet_long", "Delší měření – tabletové stíny"], ["breakdown", "Rozpis snímku – tabletové stíny"], ["original", "Změřit – původní kvalita"], ["no_msaa", "Změřit – pouze bez MSAA"], ["no_shadows", "Změřit – bez stínů"], ["balanced", "Změřit – poloviční rozlišení"], ["play", "Prohlížet 3D – tablet"], ["play_original", "Prohlížet 3D – původní kvalita"]]:
		var button := Button.new()
		button.text = entry[1]
		button.custom_minimum_size = Vector2(390, 44)
		column.add_child(button)
		buttons[entry[0]] = button
		button.pressed.connect(start.bind(entry[0]))
	choose_fixture("demo")
	var weather := Button.new()
	weather.text = "Změřit počasí a večer – tablet"
	weather.custom_minimum_size = Vector2(390, 44)
	column.add_child(weather)
	buttons["environment"] = weather
	weather.pressed.connect(start.bind("environment"))
	var camera_button := Button.new()
	camera_button.text = "Změřit pohyb kamery – tablet"
	camera_button.custom_minimum_size = Vector2(390, 44)
	# Keep the camera diagnostic near the top.
	column.add_child(camera_button)
	column.move_child(camera_button, 2)
	buttons["camera"] = camera_button
	camera_button.pressed.connect(start.bind("camera"))
	var render_cost_button := Button.new()
	render_cost_button.text = "Změřit cenu vykreslování (A/B)"
	render_cost_button.custom_minimum_size = Vector2(390, 44)
	column.add_child(render_cost_button)
	column.move_child(render_cost_button, 2)
	buttons["render_cost"] = render_cost_button
	render_cost_button.pressed.connect(start.bind("render_cost"))
	for entry in [["grove_diag", "Vzdálené lesy: diagnostika GPU"], ["large_world_plain", "Velký svět bez ředění lesů"], ["hitch_world", "Záseky: velký svět, kamera (4 × 60 s)"], ["hitch_world_b", "Záseky: kabina, hraní, režie (3 × 60 s)"], ["hitch_world_short", "Záseky: krátký zkušební běh"], ["play_world_thin", "Prohlížet vlastní svět: ředění lesů"], ["play_world_plain", "Prohlížet vlastní svět: všechny stromy"], ["forest_hlod", "Vzdálené lesy: HLOD (A/B)"], ["forest_hlod_play", "Vzdálené lesy: hraní 60 s (A/B)"], ["forest_hlod_play_b", "Vzdálené lesy: hraní 60 s (B/A)"], ["forest_hlod_zoom", "Vzdálené lesy: zoom přes 55 (A/B)"], ["forest_hlod_prepare", "Vzdálené lesy: sestavení světa (A/B)"], ["painted_prepare", "Malované stíny: sestavení světa (A/B)"], ["large_world", "Velký uložený svět"], ["large_world_hlod", "Velký svět s HLOD"], ["close_tune", "Blízko: ladění LOD (A/B)"]]:
		var button := Button.new()
		button.text = entry[1]
		button.custom_minimum_size = Vector2(390, 44)
		column.add_child(button)
		column.move_child(button, 2)
		buttons[entry[0]] = button
		button.pressed.connect(start.bind(entry[0]))
	var cpu_cost_button := Button.new()
	cpu_cost_button.text = "Změřit CPU podle systémů"
	cpu_cost_button.custom_minimum_size = Vector2(390, 44)
	column.add_child(cpu_cost_button)
	column.move_child(cpu_cost_button, 2)
	buttons["cpu_cost"] = cpu_cost_button
	cpu_cost_button.pressed.connect(start.bind("cpu_cost"))
	var gpu_cost_button := Button.new()
	gpu_cost_button.text = "Rozdělit cenu GPU (A/B)"
	gpu_cost_button.custom_minimum_size = Vector2(390, 44)
	column.add_child(gpu_cost_button)
	column.move_child(gpu_cost_button, 5)
	buttons["gpu_cost"] = gpu_cost_button
	gpu_cost_button.pressed.connect(start.bind("gpu_cost"))
	var fog_cost_button := Button.new()
	fog_cost_button.text = "Změřit cenu mlhy (A/B)"
	fog_cost_button.custom_minimum_size = Vector2(390, 44)
	column.add_child(fog_cost_button)
	column.move_child(fog_cost_button, 6)
	buttons["fog_cost"] = fog_cost_button
	fog_cost_button.pressed.connect(start.bind("fog_cost"))
	var compat_cost_button := Button.new()
	compat_cost_button.text = "PowerVR: bez stínů s/bez kompatibilních materiálů (A/B)"
	compat_cost_button.custom_minimum_size = Vector2(390, 44)
	column.add_child(compat_cost_button)
	buttons["compat_cost"] = compat_cost_button
	compat_cost_button.pressed.connect(start.bind("compat_cost"))
	var lod_cost_button := Button.new()
	lod_cost_button.text = "Porovnat siluety korun (A/B)"
	lod_cost_button.custom_minimum_size = Vector2(390, 44)
	column.add_child(lod_cost_button)
	column.move_child(lod_cost_button, 7)
	buttons["lod_cost"] = lod_cost_button
	lod_cost_button.pressed.connect(start.bind("lod_cost"))
	var trunk_cost_button := Button.new()
	trunk_cost_button.text = "Porovnat kmeny stromů (A/B)"
	trunk_cost_button.custom_minimum_size = Vector2(390, 44)
	column.add_child(trunk_cost_button)
	column.move_child(trunk_cost_button, 8)
	buttons["trunk_cost"] = trunk_cost_button
	trunk_cost_button.pressed.connect(start.bind("trunk_cost"))
	var meadow_cost_button := Button.new()
	meadow_cost_button.text = "Porovnat louku (A/B)"
	meadow_cost_button.custom_minimum_size = Vector2(390, 44)
	column.add_child(meadow_cost_button)
	column.move_child(meadow_cost_button, 9)
	buttons["meadow_cost"] = meadow_cost_button
	meadow_cost_button.pressed.connect(start.bind("meadow_cost"))
	var fieldroad_cost_button := Button.new()
	fieldroad_cost_button.text = "Porovnat pole a krajnice (A/B)"
	fieldroad_cost_button.custom_minimum_size = Vector2(390, 44)
	column.add_child(fieldroad_cost_button)
	column.move_child(fieldroad_cost_button, 10)
	buttons["fieldroad_cost"] = fieldroad_cost_button
	fieldroad_cost_button.pressed.connect(start.bind("fieldroad_cost"))
	for entry in [["field_cost", "Plodiny polí (A/B)"], ["field_heavy_cost", "Plodiny: samá pole (A/B)"], ["field_winter_cost", "Plodiny v zimě (A/B)"], ["field_press_cost", "Pokládání plodin (A/B)"], ["drive_tracks", "Stopy při volné jízdě (A/B)"], ["drive_tracks_return", "Stopy: návrat z mapy"], ["drive_piles", "Hromady při volné jízdě (A/B)"], ["drive_lift", "Svezení postavičky (A/B)"], ["drive_wash", "Bláto a mytí auta (A/B)"], ["drive_hitches", "Záseky při volné jízdě"], ["drive_sheets", "Záseky: obrázky aut"], ["drive_preset", "Volná jízda v sídle"], ["preset_build", "Nové světy: čas sestavení"], ["train_signals", "Návěstidla (A/B)"]]:
		var field_button := Button.new()
		field_button.text = entry[1]
		field_button.custom_minimum_size = Vector2(390, 44)
		column.add_child(field_button)
		column.move_child(field_button, 11)
		buttons[entry[0]] = field_button
		field_button.pressed.connect(start.bind(entry[0]))
	var shore_button := Button.new()
	shore_button.text = "Porovnat břehy jezer (A/B)"
	shore_button.custom_minimum_size = Vector2(390, 44)
	column.add_child(shore_button)
	column.move_child(shore_button, 2)
	buttons["shore_cost"] = shore_button
	shore_button.pressed.connect(start.bind("shore_cost"))
	var surface_button := Button.new()
	surface_button.text = "Voda a pole: zoom, most, dálka"
	surface_button.custom_minimum_size = Vector2(390, 44)
	column.add_child(surface_button)
	column.move_child(surface_button, 2)
	buttons["surface_flicker"] = surface_button
	surface_button.pressed.connect(start.bind("surface_flicker"))
	var detail_button := Button.new()
	detail_button.text = "Změřit vzdálené drobnosti a textury"
	detail_button.custom_minimum_size = Vector2(390, 44)
	column.add_child(detail_button)
	column.move_child(detail_button, 3)
	buttons["details"] = detail_button
	detail_button.pressed.connect(start.bind("details"))
	var cost_button := Button.new()
	cost_button.text = "Změřit cenu oblohy, louky a stínů"
	cost_button.custom_minimum_size = Vector2(390, 44)
	column.add_child(cost_button)
	column.move_child(cost_button, 4)
	buttons["cost"] = cost_button
	cost_button.pressed.connect(start.bind("cost"))
	var near_button := Button.new()
	near_button.text = "Změřit cenu blízkého nadhledu"
	near_button.custom_minimum_size = Vector2(390, 44)
	column.add_child(near_button)
	buttons["near"] = near_button
	near_button.pressed.connect(start.bind("near"))
	var guard_button := Button.new()
	guard_button.text = "Změřit pojistku podle času snímku"
	guard_button.custom_minimum_size = Vector2(390, 44)
	column.add_child(guard_button)
	column.move_child(guard_button, 5)
	buttons["guard"] = guard_button
	guard_button.pressed.connect(start.bind("guard"))
	var prepare_button := Button.new()
	prepare_button.text = "Změřit přípravu 3D – tablet"
	prepare_button.custom_minimum_size = Vector2(390, 44)
	column.add_child(prepare_button)
	column.move_child(prepare_button, 3)
	buttons["prepare"] = prepare_button
	prepare_button.pressed.connect(start.bind("prepare"))
	# Keep the weather diagnostic alongside camera and preparation.
	column.move_child(weather, 2)
	var fog_guard := Button.new()
	fog_guard.text = "Změřit pojistku v mlze a návrat za jasna"
	fog_guard.custom_minimum_size = Vector2(390, 44)
	column.add_child(fog_guard)
	column.move_child(fog_guard, 2)
	buttons["fog_guard"] = fog_guard
	fog_guard.pressed.connect(start.bind("fog_guard"))
	var fog_recovery := Button.new()
	fog_recovery.text = "Ověřit pouze návraty pojistky v mlze"
	fog_recovery.custom_minimum_size = Vector2(390, 44)
	column.add_child(fog_recovery)
	column.move_child(fog_recovery, 3)
	buttons["fog_recovery"] = fog_recovery
	fog_recovery.pressed.connect(start.bind("fog_recovery"))
	var models := Button.new()
	models.text = "Změřit návrhové modely a textury"
	models.custom_minimum_size = Vector2(390, 44)
	column.add_child(models)
	column.move_child(models, 2)
	buttons["models"] = models
	models.pressed.connect(start.bind("models"))
	var model_lod := Button.new()
	model_lod.text = "Změřit modely s přepínáním LOD"
	model_lod.custom_minimum_size = Vector2(390, 44)
	column.add_child(model_lod)
	column.move_child(model_lod, 2)
	buttons["model_lod"] = model_lod
	model_lod.pressed.connect(start.bind("model_lod"))
	var model_lod_tune := Button.new()
	model_lod_tune.text = "Ověřit laděné LOD proti současným modelům"
	model_lod_tune.custom_minimum_size = Vector2(390, 44)
	column.add_child(model_lod_tune)
	column.move_child(model_lod_tune, 2)
	buttons["model_lod_tune"] = model_lod_tune
	model_lod_tune.pressed.connect(start.bind("model_lod_tune"))
	var painted := Button.new()
	painted.text = "Stínové masky a herní LOD"
	painted.custom_minimum_size = Vector2(390, 44)
	column.add_child(painted)
	column.move_child(painted, 2)
	buttons["painted"] = painted
	painted.pressed.connect(start.bind("painted"))
	var painted_tune := Button.new()
	painted_tune.text = "Ověřit úspornější herní LOD"
	painted_tune.custom_minimum_size = Vector2(390, 44)
	column.add_child(painted_tune)
	column.move_child(painted_tune, 2)
	buttons["painted_tune"] = painted_tune
	painted_tune.pressed.connect(start.bind("painted_tune"))
	var painted_final := Button.new()
	painted_final.text = "Ověřit herní LOD s počasím a pojistkou"
	painted_final.custom_minimum_size = Vector2(390, 44)
	column.add_child(painted_final)
	column.move_child(painted_final, 3)
	buttons["painted_final"] = painted_final
	painted_final.pressed.connect(start.bind("painted_final"))
	for action in ["models_guard", "models_fog"]:
		var button := Button.new()
		button.text = "Nové modely a pojistka" if action == "models_guard" else "Nové modely a pojistka v mlze"
		button.custom_minimum_size = Vector2(390, 44)
		column.add_child(button)
		column.move_child(button, 2)
		buttons[action] = button
		button.pressed.connect(start.bind(action))
	var gameplay := Button.new()
	gameplay.text = "Parkoviště, depo a cestující v autech"
	gameplay.custom_minimum_size = Vector2(390, 44)
	column.add_child(gameplay)
	column.move_child(gameplay, 2)
	buttons["gameplay"] = gameplay
	gameplay.pressed.connect(start.bind("gameplay"))
	var hitch := Button.new()
	hitch.text = "Diagnostika záseků u depa"
	hitch.custom_minimum_size = Vector2(390, 44)
	column.add_child(hitch)
	column.move_child(hitch, 2)
	buttons["gameplay_hitch"] = hitch
	hitch.pressed.connect(start.bind("gameplay_hitch"))
	var e5_hitch := Button.new()
	e5_hitch.text = "E5: záseky stress, blízko a kabina"
	e5_hitch.custom_minimum_size = Vector2(390, 44)
	column.add_child(e5_hitch)
	column.move_child(e5_hitch, 2)
	buttons["hitch_gameplay"] = e5_hitch
	e5_hitch.pressed.connect(start.bind("hitch_gameplay"))
	var rocks := Button.new()
	rocks.text = "Skály proti stejnému světu bez skal"
	rocks.custom_minimum_size = Vector2(390, 44)
	column.add_child(rocks)
	column.move_child(rocks, 2)
	buttons["gameplay_rocks"] = rocks
	rocks.pressed.connect(start.bind("gameplay_rocks"))
	var playground := Button.new()
	playground.text = "Hřiště: žádné, jedno a šest"
	playground.custom_minimum_size = Vector2(390, 44)
	column.add_child(playground)
	column.move_child(playground, 2)
	buttons["gameplay_playground"] = playground
	playground.pressed.connect(start.bind("gameplay_playground"))
	var garden := Button.new()
	garden.text = "Zahrady: žádná, jedna a šest"
	garden.custom_minimum_size = Vector2(390,44)
	column.add_child(garden)
	column.move_child(garden,2)
	buttons["gameplay_garden"] = garden
	garden.pressed.connect(start.bind("gameplay_garden"))
	var forest := Button.new()
	forest.text = "Lesní cesty: žádná, jedna a šest"
	forest.custom_minimum_size = Vector2(390,44)
	column.add_child(forest)
	column.move_child(forest,2)
	buttons["gameplay_forest"] = forest
	forest.pressed.connect(start.bind("gameplay_forest"))
	var boats := Button.new()
	boats.text = "Lodicky: trup, brazda a palubni kamera"
	boats.custom_minimum_size = Vector2(390, 44)
	column.add_child(boats)
	column.move_child(boats, 2)
	buttons["gameplay_boats"] = boats
	boats.pressed.connect(start.bind("gameplay_boats"))
	var live_boats := Button.new()
	live_boats.text = "Loďky: skutečná plavba A/B"
	live_boats.custom_minimum_size = Vector2(390, 44)
	column.add_child(live_boats)
	column.move_child(live_boats, 2)
	buttons["gameplay_boat_live"] = live_boats
	live_boats.pressed.connect(start.bind("gameplay_boat_live"))
	var boat_views := Button.new()
	boat_views.text = "Loďky: 2D, zima, večer, břeh"
	boat_views.custom_minimum_size = Vector2(390, 44)
	column.add_child(boat_views)
	column.move_child(boat_views, 2)
	buttons["gameplay_boat_view"] = boat_views
	boat_views.pressed.connect(start.bind("gameplay_boat_view"))
	var stream_boats := Button.new()
	stream_boats.text = "Loďky: potoky, tůňky a mosty"
	stream_boats.custom_minimum_size = Vector2(390, 44)
	column.add_child(stream_boats)
	column.move_child(stream_boats, 2)
	buttons["gameplay_boat_streams"] = stream_boats
	stream_boats.pressed.connect(start.bind("gameplay_boat_streams"))
	var piers := Button.new()
	piers.text = "Mola: přistání A/B"
	piers.custom_minimum_size = Vector2(390, 44)
	column.add_child(piers)
	column.move_child(piers, 2)
	buttons["gameplay_piers"] = piers
	piers.pressed.connect(start.bind("gameplay_piers"))
	var christmas := Button.new()
	christmas.text = "Vánoční mód: zima bez módu a s módem, den i večer"
	christmas.custom_minimum_size = Vector2(390, 44)
	column.add_child(christmas)
	column.move_child(christmas, 2)
	buttons["gameplay_christmas"] = christmas
	christmas.pressed.connect(start.bind("gameplay_christmas"))
	var smoke := Button.new()
	smoke.text = "Kouř z komínků: baseline vs A/B/C"
	smoke.custom_minimum_size = Vector2(390, 44)
	column.add_child(smoke)
	column.move_child(smoke, 2)
	buttons["gameplay_smoke"] = smoke
	smoke.pressed.connect(start.bind("gameplay_smoke"))
	var lamp_button := Button.new()
	lamp_button.text = "Lampy: cache a svetelny LOD"
	lamp_button.custom_minimum_size = Vector2(390, 44)
	column.add_child(lamp_button)
	column.move_child(lamp_button, 2)
	buttons["lamps"] = lamp_button
	lamp_button.pressed.connect(start.bind("lamps"))
	# VI-B1 live scenarios: the full gameplay view set over one deterministically
	# prepared world (playgrounds, sailing boats, or the combined live world).
	for entry in [["gameplay_s1", "Scénář S1: jedno hřiště"], ["gameplay_s2", "Scénář S2: šest hřišť"], ["gameplay_s3", "Scénář S3: čtyři loďky"], ["gameplay_s4", "Scénář S4: živý svět"], ["gameplay_s5", "Scénář S5: vánoční kouř"]]:
		var scenario_button := Button.new()
		scenario_button.text = entry[1]
		scenario_button.custom_minimum_size = Vector2(390, 40)
		column.add_child(scenario_button)
		column.move_child(scenario_button, 2)
		buttons[entry[0]] = scenario_button
		scenario_button.pressed.connect(start.bind(entry[0]))
	# Keep the far-forest profiles near the top so the manual menu starts with the
	# diagnostics most often used; the benchmark itself no longer taps buttons.
	for name in ["close_tune", "large_world_hlod", "large_world", "forest_hlod", "forest_hlod_play", "forest_hlod_play_b", "forest_hlod_zoom", "forest_hlod_prepare", "cpu_cost"]:
		column.move_child(buttons[name], 2)
	# A compact three-column grid keeps the menu readable; profiles below the fold
	# are reachable by scrolling (the benchmark launches them without tapping).
	for key in buttons:
		var button_size: Vector2 = buttons[key].custom_minimum_size
		if is_equal_approx(button_size.y, 44.0):
			buttons[key].custom_minimum_size = Vector2(button_size.x, 40.0)
	# The full menu is taller than a landscape phone screen, so the three columns
	# live in a vertical scroll instead of relying on every button being visible.
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	for node in column.get_children():
		if node is Button:
			column.remove_child(node)
			grid.add_child(node)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)
	column.add_child(scroll)
	await get_tree().process_frame
	await get_tree().process_frame
	announce()
	_maybe_run_request()

func choose_fixture(value: String) -> void:
	fixture = value
	for kind in ["demo", "regular", "stress", "village", "town", "waterside"]: buttons["fixture_" + kind].set_pressed_no_signal(kind == fixture)

func announce() -> void:
	var positions: Dictionary = {}
	for key in buttons:
		var at: Vector2 = get_viewport().get_screen_transform() * buttons[key].get_global_rect().get_center()
		positions[key] = [roundi(at.x), roundi(at.y)]
	# logcat cuts long lines, so the positions travel in several short ones.
	var keys: Array = positions.keys()
	for first in range(0, keys.size(), 12):
		var part: Dictionary = {}
		for key in keys.slice(first, first + 12): part[key] = positions[key]
		print("VIEW3D_READY ", JSON.stringify(part))

## Reads and immediately removes the one-shot launch request written by the
## Android benchmark launcher, then starts the requested action without tapping.
## The file is deleted before the action runs, so a later manual launch of the
## menu stays idle instead of repeating the measurement on its own. A confirmation
## (VIEW3D_REQUEST) lets the launcher reject an older APK that cannot read requests.
func _maybe_run_request() -> void:
	if OS.get_name() != "Android": return
	if not FileAccess.file_exists(REQUEST_PATH): return
	var file := FileAccess.open(REQUEST_PATH, FileAccess.READ)
	if file == null:
		# A stale or unreadable request must never auto-start a later manual launch.
		print("VIEW3D_FAILED ", fixture, " (nelze otevřít požadavek benchmarku)")
		DirAccess.remove_absolute(REQUEST_PATH)
		return
	var text := file.get_as_text()
	file.close()
	DirAccess.remove_absolute(REQUEST_PATH)
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		print("VIEW3D_FAILED ", fixture, " (požadavek benchmarku není JSON objekt)")
		return
	var requested_id: String = str(parsed.get("id", ""))
	var requested_fixture: String = str(parsed.get("fixture", ""))
	var action: String = str(parsed.get("action", ""))
	# Diagnostic frame-guard switch: on keeps production, off fixes the 3D
	# resolution for an A/B run. Validate before any other request state is applied.
	var requested_guard: String = str(parsed.get("frame_guard", "on")).to_lower()
	if requested_guard not in ["on", "off"]:
		print("VIEW3D_FAILED ", fixture, " (neznámý frame guard: ", parsed.get("frame_guard"), ")")
		return
	request_frame_guard = requested_guard
	# A/B of the character catalogue in the same APK: C draws every person as look 0.
	# `reference` stays an alias for C; `character_variant` accepts C or D only
	# (the removed diagnostics are reproducible from f460d25). Default is production D.
	PersonLookAssign.reset_variant()
	PerfFixes.reset()
	# Production smoke variant B; a previous smoke-profile request may have left A or C.
	SmokeVariants.set_current("B")
	SmokeVariants.all_seasons = false
	if parsed.has("perf_fixes") and not PerfFixes.apply(str(parsed.perf_fixes)):
		print("VIEW3D_FAILED ", fixture, " (neznámé opravy: ", parsed.perf_fixes, ")")
		return
	if bool(parsed.get("reference", false)): PersonLookAssign.set_variant("C")
	var requested_variant: String = str(parsed.get("character_variant", ""))
	if requested_variant != "" and not PersonLookAssign.set_variant(requested_variant):
		print("VIEW3D_FAILED ", fixture, " (neznámá varianta postaviček: ", requested_variant, ")")
		# The reference switch above may already have applied C; a failed request must not keep it.
		PersonLookAssign.reset_variant()
		return
	request_people_only = bool(parsed.get("people_only", false))
	request_include_crowd = bool(parsed.get("include_crowd", false))
	request_animal_crowd = bool(parsed.get("animal_crowd", false))
	request_script_diag = bool(parsed.get("script_diag", false))
	request_switch_diag = bool(parsed.get("switch_diag", false))
	request_people_views = PackedStringArray()
	request_render_scale = clampf(float(parsed.get("render_scale", 1.0)), 0.25, 1.0)
	request_hitch_threshold = float(parsed.get("hitch_threshold", 0.0))
	request_hitch_minor_threshold = float(parsed.get("hitch_minor_threshold", 0.0))
	request_hitch_seconds = float(parsed.get("seconds", 0.0))
	request_hitch_views = PackedStringArray()
	var hitch_views = parsed.get("hitch_views", [])
	if hitch_views is Array:
		for view_name in hitch_views: request_hitch_views.append(str(view_name))
	elif hitch_views is String and hitch_views != "": request_hitch_views.append(hitch_views)
	request_hitch_no_probes = bool(parsed.get("hitch_no_probes", false))
	request_hitch_shadows = int(parsed.get("hitch_shadows", -1))
	request_hitch_walk_limit = int(parsed.get("hitch_walk_limit", -1))
	request_hitch_walk_shader = bool(parsed.get("hitch_walk_shader", false))
	request_hitch_traffic_off = bool(parsed.get("hitch_traffic_off", false))
	request_hitch_viewport_scale = clampf(float(parsed.get("hitch_viewport_scale", 1.0)), 0.25, 1.0)
	request_sky_phase = str(parsed.get("sky_phase", "")).to_lower()
	if request_sky_phase != "" and request_sky_phase not in ["day", "evening", "night"]:
		print("VIEW3D_FAILED ", fixture, " (neznámá fáze oblohy: ", parsed.get("sky_phase"), ")")
		return
	request_sky_mode = str(parsed.get("sky_mode", "")).to_lower()
	if request_sky_mode != "" and request_sky_mode not in ["classic", "astronomical"]:
		print("VIEW3D_FAILED ", fixture, " (neznámý režim oblohy: ", parsed.get("sky_mode"), ")")
		return
	request_sky_renderer = str(parsed.get("sky_renderer", "")).to_lower()
	if request_sky_renderer != "" and request_sky_renderer not in ["auto", "shader", "standard"]:
		print("VIEW3D_FAILED ", fixture, " (neznámý renderer oblohy: ", parsed.get("sky_renderer"), ")")
		return
	var day_auto_value = parsed.get("day_auto")
	if day_auto_value is bool:
		request_day_auto = 1 if day_auto_value else 0
	elif day_auto_value != null:
		print("VIEW3D_FAILED ", fixture, " (neznámý automatický denní cyklus: ", day_auto_value, ")")
		return
	request_day_auto_minutes = int(parsed.get("day_auto_minutes", 0))
	if request_day_auto_minutes != 0 and request_day_auto_minutes not in [10, 20, 40, 60]:
		print("VIEW3D_FAILED ", fixture, " (neznámá délka dne v minutách: ", parsed.get("day_auto_minutes"), ")")
		return
	request_day_progress = float(parsed.get("day_progress", -1.0))
	if request_day_progress != -1.0 and not (request_day_progress >= 0.0 and request_day_progress < 1.0):
		print("VIEW3D_FAILED ", fixture, " (neznámá pozice v denním cyklu: ", parsed.get("day_progress"), ")")
		return
	request_season_auto_seconds = int(parsed.get("season_auto_seconds", 0))
	if request_season_auto_seconds < 0 or request_season_auto_seconds > 3600:
		print("VIEW3D_FAILED ", fixture, " (neznámý interval období: ", parsed.get("season_auto_seconds"), ")")
		return
	request_sky_datetime = str(parsed.get("sky_datetime", ""))
	if request_sky_datetime != "":
		var datetime_re := RegEx.new()
		datetime_re.compile("^\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}$")
		if datetime_re.search(request_sky_datetime) == null:
			print("VIEW3D_FAILED ", fixture, " (neznámé datum oblohy: ", parsed.get("sky_datetime"), ")")
			return
	request_sky_weather = str(parsed.get("sky_weather", "")).to_lower()
	if request_sky_weather != "" and request_sky_weather not in ["clear", "rain", "snow", "fog"]:
		print("VIEW3D_FAILED ", fixture, " (neznámé počasí oblohy: ", parsed.get("sky_weather"), ")")
		return
	request_sky_milky_way = str(parsed.get("sky_milky_way", "")).to_lower()
	if request_sky_milky_way != "" and request_sky_milky_way not in ["on", "off"]:
		print("VIEW3D_FAILED ", fixture, " (neznámá Mléčná dráha: ", parsed.get("sky_milky_way"), ")")
		return
	request_sky_planets = str(parsed.get("sky_planets", "")).to_lower()
	if request_sky_planets != "" and request_sky_planets not in ["on", "off"]:
		print("VIEW3D_FAILED ", fixture, " (neznámé planety: ", parsed.get("sky_planets"), ")")
		return
	request_sky_voice = str(parsed.get("sky_voice", "")).to_lower()
	if request_sky_voice != "" and request_sky_voice not in ["on", "off"]:
		print("VIEW3D_FAILED ", fixture, " (neznámý hlas oblohy: ", parsed.get("sky_voice"), ")")
		return
	request_sky_explorer_scenario = str(parsed.get("sky_explorer_scenario", "")).to_lower()
	if request_sky_explorer_scenario != "" and request_sky_explorer_scenario not in ["lines", "leo", "all_art", "lookaround", "reselect", "telescope_moon", "telescope_jupiter", "telescope_saturn_detail", "atlas_markers_off", "atlas_markers_symbols", "atlas_markers_names", "atlas_open", "atlas_glide", "atlas_telescope", "atlas_telescope_true", "atlas_telescope_uranus", "atlas_telescope_neptune_true", "telescope_free", "balloon_night", "balloon_flight", "sun_day", "solar_filter", "solar_eclipse", "balloon_return"]:
		print("VIEW3D_FAILED ", fixture, " (neznámý scénář planetária: ", parsed.get("sky_explorer_scenario"), ")")
		return
	request_steady_from = float(parsed.get("steady_from", 0.0))
	request_vc_season = str(parsed.get("vc_season", ""))
	request_vc_christmas = str(parsed.get("vc_christmas", ""))
	var views = parsed.get("people_views", [])
	if views is Array:
		for view_name in views: request_people_views.append(str(view_name))
	elif views is String and views != "": request_people_views.append(views)
	if not requested_fixture in ["demo", "regular", "stress", "village", "town", "waterside"]:
		print("VIEW3D_FAILED ", fixture, " (neznámá fixture: ", requested_fixture, ")")
		return
	choose_fixture(requested_fixture)
	if action == "":
		print("VIEW3D_FAILED ", fixture, " (prázdná akce v požadavku)")
		return
	print("VIEW3D_REQUEST ", JSON.stringify({"id": requested_id, "action": action, "fixture": requested_fixture}))
	start(action)

func start(action: String) -> void:
	if busy: return
	if action == "vc_seasons":
		# V-C diagnostic: season-change preparation measured in the real game
		# view (see vc_seasons_probe.gd); prints VCSEASON lines and quits.
		busy = true
		panel.hide()
		var probe = preload("res://experiments/view3d/vc_seasons_probe.gd").new()
		probe.fixture_name = fixture
		add_child(probe)
		return
	if action.begins_with("fixture_") or not buttons.has(action):
		print("VIEW3D_FAILED ", fixture, " ", action, " — neznámá akce benchmarku")
		return
	if action.begins_with("gameplay") or action == "hitch_gameplay":
		if fixture == "demo": choose_fixture("regular" if action != "hitch_gameplay" else "stress")
	busy = true
	panel.hide()
	if action.begins_with("play_world"):
		# Looks at the supplied world (see -WorldFile) in the game's own rendering, with the far-forest
		# thinning on or off, to compare the two by eye.
		var world_path := "/sdcard/Android/data/cz.vlacky.hra.benchmark/files/vlacky-benchmark-world.json"
		var loaded := preload("res://scripts/world_store.gd").load_world(world_path)
		if loaded.status != "loaded":
			push_error("Unable to load the supplied world: " + loaded.status)
			busy = false
			panel.show()
			return
		var viewing := Experiment.new()
		viewing.diagnostic_experiment = true
		viewing.render_profile = ""
		viewing.render_options = RenderOptions.gameplay()
		viewing.render_options.far_thin = 0.7 if action == "play_world_thin" else 0.0
		viewing.initial_snapshot = loaded.data
		get_tree().root.add_child(viewing)
		print("VIEW3D_PLAY world ", action)
		return
	if action.begins_with("play"):
		var experiment := Experiment.new()
		experiment.diagnostic_experiment = true
		experiment.render_profile = "tablet" if action == "play" else "original"
		experiment.fixture_name = fixture
		get_tree().root.add_child(experiment)
		print("VIEW3D_PLAY ", fixture, " ", action)
		return
	if action == "surface_flicker":
		var runner = preload("res://experiments/view3d/surface_flicker.gd").new()
		add_child(runner)
		var report: Dictionary = await runner.run()
		runner.queue_free()
		if report.is_empty():
			status.text = "Měření selhalo – viz log."
			print("VIEW3D_FAILED ", fixture, " ", action)
		else:
			var file := FileAccess.open("user://view3d-" + fixture + "-" + action + ".json", FileAccess.WRITE)
			if file != null: file.store_string(JSON.stringify(report, "\t"))
			var metadata: Dictionary = report.duplicate()
			metadata.erase("results")
			metadata.erase("factors")
			metadata["factor_changes"] = report.get("factors", []).size()
			metadata["cases"] = 0
			metadata["fixture"] = fixture
			metadata["fixture_stats"] = {"supplied_world": report.supplied_world}
			_print_meta(metadata)
			print("VIEW3D_DONE ", fixture, " ", action)
			status.text = "Dokončeno: " + fixture + " / " + action
		panel.show()
		busy = false
		announce()
		return
	var comparison = preload("res://experiments/lamps/study.gd").new() if action == "lamps" else Comparison.new()
	if action == "lamps":
		comparison.destination = "user://lamps"
		comparison.hybrid_cases = true
		comparison.mobile_log = true
		comparison.profile_label = "lamps"
		comparison.measure_seconds = 6.0
		comparison.warmup_seconds = 1.5
	if action != "lamps": comparison.frame_guard_disabled = request_frame_guard == "off"
	comparison.steady_from = request_steady_from
	comparison.vc_season_override = request_vc_season
	comparison.vc_christmas_override = request_vc_christmas
	comparison.profile = action.trim_suffix("_long").trim_suffix("_fixed")
	# A build may pin the picture size, so two renderers draw the same pixels.
	# The gameplay profile keeps the device's own size and the resolution guard.
	var picture_factor := float(ProjectSettings.get_setting("experiment/picture_factor", 0.0))
	if picture_factor > 0.0 and not action.begins_with("gameplay") and action != "hitch_gameplay":
		comparison.fixed_render_factor = picture_factor
	if action in ["hybrid_shadows", "landscape_cost", "grove_diag", "forest_hlod", "forest_hlod_play", "forest_hlod_play_b", "forest_hlod_zoom", "forest_hlod_prepare", "painted_prepare", "railside_cost", "railside_zoom", "large_world", "large_world_hlod", "large_world_plain", "close_tune", "hitch_world", "hitch_world_b", "hitch_world_short"]:
		comparison.profile = ""
		comparison.profile_label = action
		comparison.hybrid_shadow_cases = action == "hybrid_shadows"
		comparison.landscape_cost_cases = action in ["landscape_cost", "grove_diag"]
		comparison.forest_hlod_cases = action == "forest_hlod"
		comparison.forest_hlod_play_cases = action in ["forest_hlod_play", "forest_hlod_play_b"]
		comparison.forest_hlod_play_order = ["thin70", "trees"] if action == "forest_hlod_play" else ["trees", "thin70"]
		comparison.forest_hlod_zoom_cases = action == "forest_hlod_zoom"
		comparison.forest_hlod_prepare_cases = action in ["forest_hlod_prepare", "painted_prepare"]
		if action == "painted_prepare":
			comparison.prepare_variants = ["base", "painted"]
		comparison.railside_cases = action == "railside_cost"
		comparison.railside_zoom_cases = action == "railside_zoom"
		if action == "grove_diag": comparison.landscape_variants = ["base", "thin_25", "thin_40", "thin_70", "density_75", "density_50"]
		comparison.large_world_cases = action in ["large_world", "large_world_hlod", "large_world_plain"]
		comparison.close_tune_cases = action == "close_tune"
		comparison.hlod_groves = action in ["large_world_hlod", "close_tune", "painted_prepare"]
		comparison.plain_groves = action == "large_world_plain"
		comparison.hitch_world_cases = action in ["hitch_world", "hitch_world_b", "hitch_world_short"]
		comparison.hitch_seconds = 12.0 if action == "hitch_world_short" else 60.0
		if action == "hitch_world_b": comparison.hitch_scenarios = ["cab", "play", "zoom_fast_off"]
		if action == "hitch_world_short": comparison.hitch_scenarios = ["wide_static", "zoom_fast", "cab", "zoom_fast_off"]
		comparison.camera_cases = true
		comparison.measure_seconds = 20.0 if action in ["large_world", "large_world_hlod", "large_world_plain"] else 7.0
		if action == "forest_hlod": comparison.measure_seconds = 12.0
		if action in ["forest_hlod_play", "forest_hlod_play_b"]: comparison.measure_seconds = 60.0
		if action == "forest_hlod_zoom": comparison.measure_seconds = 30.0
		if action == "railside_cost": comparison.measure_seconds = 12.0
		if action == "railside_zoom": comparison.measure_seconds = 30.0
		comparison.game_ui = true
		# The standalone benchmark APK has no updater plugin. ADB stages a
		# disposable input in this package's own external files directory.
		var path := "/sdcard/Android/data/cz.vlacky.hra.benchmark/files/vlacky-benchmark-world.json"
		if OS.get_name() == "Android" and FileAccess.file_exists(path):
			var loaded := preload("res://scripts/world_store.gd").load_world(path)
			if loaded.status != "loaded":
				push_error("Unable to load the supplied benchmark world: " + loaded.status)
				return
			comparison.supplied_world = loaded.data
		if action in ["landscape_cost", "grove_diag", "forest_hlod", "forest_hlod_play", "forest_hlod_play_b", "forest_hlod_zoom", "forest_hlod_prepare", "painted_prepare", "railside_cost", "railside_zoom", "large_world", "large_world_hlod", "large_world_plain", "close_tune", "hitch_world", "hitch_world_b", "hitch_world_short"] and comparison.supplied_world.is_empty():
			push_error("This benchmark needs a supplied world")
			return
	if action == "hitch_gameplay":
		# E5: the ordinary live gameplay measurement of the generated stress world,
		# with the recorder; no supplied world and no player input.
		comparison.profile = ""
		comparison.profile_label = "hitch_gameplay"
		comparison.hitch_gameplay_cases = true
		comparison.game_ui = true
		comparison.hitch_no_probes = request_hitch_no_probes
		comparison.measure_seconds = request_hitch_seconds if request_hitch_seconds > 0.0 else 60.0
		comparison.hitch_seconds = comparison.measure_seconds
		if request_hitch_threshold > 0.0: comparison.hitch_threshold = request_hitch_threshold
		if request_hitch_minor_threshold > 0.0: comparison.hitch_minor_threshold = request_hitch_minor_threshold
		else: comparison.hitch_minor_threshold = comparison.hitch_threshold
		if not request_hitch_views.is_empty(): comparison.hitch_gameplay_views = Array(request_hitch_views)
		comparison.hitch_shadows = request_hitch_shadows
		comparison.hitch_walk_limit = request_hitch_walk_limit
		comparison.hitch_walk_shader = request_hitch_walk_shader
		comparison.hitch_traffic_paused = request_hitch_traffic_off
		comparison.hitch_viewport_scale = request_hitch_viewport_scale
		comparison.sky_bench_phase = request_sky_phase
		comparison.sky_bench_mode = request_sky_mode
		comparison.sky_bench_renderer = request_sky_renderer
		comparison.sky_bench_day_auto = request_day_auto
		comparison.sky_bench_day_auto_minutes = request_day_auto_minutes
		comparison.sky_bench_day_progress = request_day_progress
		comparison.sky_bench_season_auto_seconds = request_season_auto_seconds
		comparison.sky_bench_datetime = request_sky_datetime
		comparison.sky_bench_weather = request_sky_weather
		comparison.sky_bench_milky_way = request_sky_milky_way
		comparison.sky_bench_planets = request_sky_planets
		comparison.sky_bench_voice = request_sky_voice
		comparison.sky_explorer_scenario = request_sky_explorer_scenario
	if action in ["drive_tracks", "drive_tracks_return", "drive_piles", "drive_lift", "drive_wash", "drive_hitches", "drive_sheets", "drive_preset"]:
		comparison.queue_free()
		comparison = load("res://experiments/view3d/drive_tracks_bench.gd").new()
		comparison.profile_label = action
		comparison.measure_seconds = 20.0
	if action == "train_signals":
		comparison.queue_free()
		comparison = preload("res://experiments/view3d/train_signals_bench.gd").new()
		comparison.profile_label = action
		comparison.measure_seconds = 20.0
	if action == "breakdown":
		comparison.profile = "tablet"
		comparison.profile_label = "breakdown"
		comparison.breakdown = true
	comparison.clock = "fixed" if action.ends_with("_fixed") else "realtime"
	comparison.fixture = fixture
	# Apply HLOD policy after any benchmark class replacement (e.g. drive_preset).
	if action in ["gameplay", "gameplay_forest", "hitch_gameplay", "drive_preset"]:
		comparison.hlod_groves = true
	if action.begins_with("gameplay"):
		comparison.profile = ""  # The actual shared game rendering, including LOD.
		comparison.profile_label = action
		comparison.game_ui = true
		comparison.people_only = request_people_only
		comparison.include_crowd = request_include_crowd
		comparison.character_art_animals = request_animal_crowd
		comparison.script_diag = request_script_diag
		comparison.switch_diag = request_switch_diag
		comparison.people_views = request_people_views
		comparison.render_scale = request_render_scale
		comparison.measure_seconds = 30.0 if action == "gameplay_hitch" else 18.0
		var scenario_actions := {"gameplay_s1": "S1", "gameplay_s2": "S2", "gameplay_s3": "S3", "gameplay_s4": "S4", "gameplay_s5": "S5"}
		if scenario_actions.has(action):
			comparison.scenario = scenario_actions[action]
			comparison.measure_seconds = 8.0
		if action in ["gameplay_playground","gameplay_garden","gameplay_forest","gameplay_boats"]: comparison.measure_seconds = 12.0
		if action == "gameplay_smoke": comparison.measure_seconds = 10.0
		if action.begins_with("gameplay_boat") or action == "gameplay_piers":
			if action == "gameplay_boat_streams":
				comparison.stream_boat_cases = true
				comparison.measure_seconds = 8.0
			else:
				comparison.live_boat_cases = true
				comparison.live_boat_views = action in ["gameplay_boat_view", "gameplay_piers"]
				comparison.measure_seconds = 4.0 if action == "gameplay_boat_view" else 12.0
		# VI-E: an explicit `seconds` request (E5 switch -MeasureSeconds) may
		# override the profile's per-view window so the report can also carry the
		# steady window. Off when the request does not set it.
		if request_hitch_seconds > 0.0: comparison.measure_seconds = request_hitch_seconds
	if action in ["models", "model_lod", "model_lod_tune"]:
		comparison.profile = "tablet"
		comparison.profile_label = action
		comparison.model_cases = true
		comparison.model_lod_cases = action != "models"
		comparison.model_lod_focus = action == "model_lod_tune"
		comparison.measure_seconds = 12.0
		comparison.game_ui = true
	if action in ["fog_guard", "fog_recovery"]:
		comparison.profile = "tablet"
		comparison.profile_label = action
		comparison.environment_cases = true
		comparison.fog_guard_cases = true
		comparison.fog_recovery_only = action == "fog_recovery"
		comparison.game_ui = true
	if action == "environment":
		comparison.profile = "tablet"
		comparison.profile_label = "environment"
		comparison.environment_cases = true
		comparison.game_ui = true
	if action == "prepare":
		comparison.profile = "tablet"
		comparison.profile_label = "prepare"
		comparison.prepare_cases = true
	if action == "preset_build":
		comparison.profile = ""
		comparison.profile_label = "preset_build"
		comparison.game_ui = true
	if action == "camera":
		comparison.profile = "tablet"
		comparison.profile_label = "camera"
		comparison.camera_cases = true
		comparison.game_ui = true
	if action in ["cpu_cost", "cpu_step", "cpu_index"]:
		comparison.profile = "tablet"
		comparison.profile_label = action
		comparison.camera_cases = true
		comparison.cpu_cost_cases = true
		comparison.cpu_ab_kind = {"cpu_step": "step", "cpu_index": "index"}.get(action, "")
		comparison.game_ui = true
	if action in ["render_cost", "render_cost_trees", "compat_cost", "gpu_cost", "fog_cost", "lod_cost", "trunk_cost", "meadow_cost", "fieldroad_cost", "field_cost", "field_heavy_cost", "field_winter_cost", "field_press_cost", "shore_cost"]:
		comparison.profile = "tablet"
		comparison.profile_label = action
		comparison.camera_cases = true
		comparison.render_cost_cases = true
		comparison.tree_kinds_only = action == "render_cost_trees"
		comparison.compat_cost_cases = action == "compat_cost"
		comparison.gpu_cost_cases = action in ["gpu_cost", "fog_cost"]
		comparison.fog_cost_cases = action == "fog_cost"
		comparison.lod_cost_cases = action == "lod_cost"
		comparison.trunk_cost_cases = action in ["trunk_cost", "meadow_cost", "fieldroad_cost", "field_cost", "field_heavy_cost", "field_winter_cost", "field_press_cost", "shore_cost"]
		comparison.scenery_cost_kind = action.trim_suffix("_cost")
		comparison.scenery_cost_styles = [0, 1, 2, 3] if action == "meadow_cost" else [0, 1, 2]
		# The earlier boxes against the crops, or without and with pressing.
		if action in ["field_cost", "field_heavy_cost"]: comparison.scenery_cost_styles = [2, 3]
		if action == "field_winter_cost": comparison.scenery_cost_styles = [2, 3]
		if action == "field_press_cost": comparison.scenery_cost_styles = [0, 1]
		if action in ["lod_cost", "trunk_cost", "meadow_cost", "fieldroad_cost", "field_cost", "field_heavy_cost", "field_winter_cost", "field_press_cost", "shore_cost"]: comparison.profile = ""  # The shared game rendering, with the model LOD.
		comparison.game_ui = true
	if action.ends_with("_long"): comparison.measure_seconds = 30
	if action in ["painted", "painted_final", "painted_tune", "models_guard", "models_fog"]:
		comparison.profile = "tablet"
		comparison.profile_label = action
		comparison.painted_cases = true
		comparison.painted_final = action == "painted_final"
		comparison.painted_tune = action == "painted_tune"
		comparison.universal_models = action in ["models_guard", "models_fog"]
		comparison.universal_fog = action == "models_fog"
		comparison.detail_cases = true
		comparison.measure_seconds = 18.0 if comparison.painted_final else 10.0
		if comparison.universal_models: comparison.measure_seconds = 60.0 if comparison.universal_fog else 18.0
		comparison.game_ui = true
	if action == "near":
		comparison.profile = "tablet"
		comparison.profile_label = "near"
		comparison.detail_cases = true
		comparison.cost_variants = true
		comparison.near_cases = true
		comparison.measure_seconds = 12.0
		comparison.game_ui = true
	if action == "guard":
		comparison.profile = "tablet"
		comparison.profile_label = "guard"
		comparison.detail_cases = true
		comparison.cost_variants = true
		comparison.guard_cases = true
		comparison.measure_seconds = 24.0
		comparison.game_ui = true
	if action == "cost":
		comparison.profile = "tablet"
		comparison.profile_label = "cost"
		comparison.detail_cases = true
		comparison.cost_variants = true
		comparison.game_ui = true
	if action == "details":
		comparison.profile = "tablet"
		comparison.profile_label = "details"
		comparison.detail_cases = true
		comparison.game_ui = true
	add_child(comparison)
	print("VIEW3D_START ", fixture, " ", action)
	var report: Dictionary = await comparison.run()
	comparison.queue_free()
	if report.is_empty():
		status.text = "Měření selhalo – viz log."
		print("VIEW3D_FAILED ", fixture, " ", action)
	else:
		var file := FileAccess.open("user://view3d-" + fixture + "-" + action + ".json", FileAccess.WRITE)
		file.store_string(JSON.stringify(report, "\t"))
		var metadata: Dictionary = report.duplicate()
		metadata.erase("results")
		_print_meta(metadata)
		print("VIEW3D_DONE ", fixture, " ", comparison.profile_label if comparison.profile_label != "" else comparison.profile)
		status.text = "Dokončeno: " + fixture + " / " + action
	panel.show()
	busy = false
	announce()

## The metadata with the scenario and switch diagnostics can exceed one
## 1024-byte logcat entry on Android; the long text fields travel apart.
func _print_meta(metadata: Dictionary) -> void:
	var main := metadata.duplicate()
	var text := {"method": metadata.get("method", ""), "method_revision": metadata.get("method_revision", "")}
	if metadata.has("switch_diag"):
		# The VI-C detail (map, process costs, memory, census, masks) travels on
		# its own BENCH_2D_VS_3D lines; logcat cuts one entry around 1 KB.
		var switch_text: Dictionary = metadata["switch_diag"].duplicate(true)
		switch_text.erase("two_d_after_3d")
		text["switch_diag"] = switch_text
	main.erase("method")
	main.erase("method_revision")
	main.erase("switch_diag")
	if metadata.has("hitch"):
		# The hitch switches (incl. the sky A/B fields) ride the text line:
		# logcat cuts one entry around 1 KB and the main line is already long.
		text["hitch"] = metadata["hitch"]
		main.erase("hitch")
	if metadata.has("sky_explorer"):
		# Etapa IV scenario evidence (telescope snapshots etc.) would push
		# the text line past the ~1 KB logcat entry; own line.
		main.erase("sky_explorer")
		var explorer_line := JSON.stringify(metadata["sky_explorer"])
		if explorer_line.to_utf8_buffer().size() > 900:
			push_error("VIEW3D_META_EXPLORER line is %d bytes (limit 900): sky_explorer metadata must shrink before it truncates in logcat" % explorer_line.to_utf8_buffer().size())
		print("VIEW3D_META_EXPLORER ", explorer_line)
	print("VIEW3D_META ", JSON.stringify(main))
	print("VIEW3D_META_TEXT ", JSON.stringify(text))
