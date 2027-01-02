extends "res://tests/view_suite_base.gd"
## UI, dotykový vstup, kamery a ovládání kabiny.

const BackChecks := preload("res://tests/back_checks.gd")
const ViewMode := preload("res://scripts/view3d/view_mode.gd")
const WorldView := preload("res://scripts/view3d/world_view.gd")
const AnimalModel := preload("res://scripts/view3d/animal_model.gd")
const Train := preload("res://scripts/train.gd")
const TiltSteering := preload("res://scripts/view3d/tilt_steering.gd")
const LanguageSettings := preload("res://scripts/language_settings.gd")

## Injectable Choose-the-Way provider state (reads, last subject,
## accepted requests and the current fake offer) for `_way_arrows_checks`.
var _way_state: Dictionary = {"reads": 0, "last_id": 0, "requests": [], "offer": {}}


func _run() -> void:
	_start_suite("View UI")
	var Action = Main.Toolbar.Action
	_world = await TestSupport.fresh_world(self, _world)
	_record_suite_fixture()
	var toolbar = _world._toolbar
	_group_begin("_locale_checks")
	await _locale_checks()
	_group_end()
	_group_begin("_menu_new_world_checks")
	await _menu_new_world_checks()
	_group_end()
	toolbar = _world._toolbar
	_group_begin("_palette_layer_checks")
	_palette_layer_checks()
	_group_end()
	_group_begin("_finished_feature_veil_checks")
	await _finished_feature_veil_checks()
	_group_end()
	toolbar.activate(Action.WORLD)
	await process_frame
	var expected_version := str(ProjectSettings.get_setting("application/config/version", "")).strip_edges()
	var version_label: Label = toolbar._version_label
	var world_panel: PanelContainer = toolbar._group_panels[Action.WORLD]
	var world_scroll: ScrollContainer = toolbar._settings_scroll
	var world_header: HBoxContainer = world_scroll.get_child(0).get_child(0)
	var world_caption: Label = world_header.get_child(0)
	_check(version_label != null and version_label.is_visible_in_tree() and version_label.text == "Verze %s" % expected_version, "World menu displays current application version directly in the header")
	_check(version_label.size.x > 10.0 and version_label.size.y > 6.0, "Version label has non-trivial rendered size")
	_check(world_scroll.get_global_rect().encloses(version_label.get_global_rect()), "Version label fits inside the world menu scroll viewport")
	_check(not version_label.get_global_rect().intersects(world_caption.get_global_rect()), "Version label does not overlap the appearance caption")
	var shadows_button: Control = toolbar._buttons[Action.SHADOWS_3D]
	_check(shadows_button.is_visible_in_tree() and shadows_button.selected, "Game menu exposes enabled 3D shadows before the first 3D view")
	_tap(shadows_button.get_global_rect().get_center())
	_check(not _world.shadows_3d and not shadows_button.selected and _world.view_mode == null, "Menu tap disables shadows without constructing a 3D view")
	toolbar.activate(Action.WORLD)
	await process_frame
	var readout_button: Control = toolbar._buttons[Action.PERFORMANCE_INFO]
	_check(readout_button.is_visible_in_tree() and not readout_button.selected and not toolbar._performance_label.visible, "The FPS readout is off by default and has a menu switch")
	_tap(readout_button.get_global_rect().get_center())
	_check(_world.performance_info and readout_button.selected and toolbar._performance_label.visible and toolbar._performance_label.text.ends_with("FPS"), "Switching the readout on shows the frames per second in the map")
	toolbar.activate(Action.WORLD)
	await process_frame
	_tap(readout_button.get_global_rect().get_center())
	_check(not _world.performance_info and not toolbar._performance_label.visible, "The readout can be switched off again")
	await process_frame
	_check(not toolbar.cab_available, "Cab view is unavailable without vehicles")
	toolbar.activate(Action.VIEW_3D)
	_check(_world.view_mode != null and _world.view_mode.preparing and _world.view_mode._notice.visible and _world.view_mode._notice_progress.visible and not _world.in_3d(), "First 3D entry shows a preparation notice with a progress bar over the map")
	await _settle()
	_check(_world.view_mode.mode == ViewMode.LANDSCAPE and not _world.view_mode._notice.visible and _world.view_mode._notice_progress.value >= 0.99, "The first 3D entry fills the progress bar and opens the landscape once prepared")
	await _locale_part_a_3d_checks()
	_world.set_performance_info(true, false)
	_world._refresh_performance_text()
	var readout: String = toolbar._performance_label.text
	_check(readout.contains(" FPS · 3D ") and readout.ends_with(" %") and int(readout.split("3D ")[1]) in range(1, 101), "In 3D the readout adds the picture size as a share of the screen")
	_world.set_performance_info(false, false)
	_check(not _world.view_mode._cab_button.modulate.a > 0.9 and _world.view_mode._bird_button.chosen and _world.view_mode._bird_button.visible, "Bottom switch shows the bird's-eye view chosen and the cab faded without vehicles")
	_check(not _world.view_mode._cab_picker.has_drive(), "An empty 3D landscape has no drive button")
	toolbar.activate(Action.HOME)
	_check(_world.in_3d() and _world.view_mode._focus.is_finite() and is_finite(_world.view_mode._distance), "Focusing an empty landscape stays in 3D with a usable camera")
	_check(not _world.view_mode.view.sun.shadow_enabled, "First 3D entry respects disabled shadows before its warm-up frames")

	await _prepare_fixture_s4_from_s1()
	_detach_rider_from_car()
	var view: ViewMode = _world.view_mode
	toolbar = _world._toolbar
	var before := Main.WorldStore.capture(_world)
	var tracks := _world._tracks.size()
	var builds: int = view.view.geometry_builds
	toolbar.activate(Action.WORLD)
	await process_frame
	_tap(shadows_button.get_global_rect().get_center())
	_check(_world.shadows_3d and view.view.sun.shadow_enabled and shadows_button.selected and view.view.geometry_builds == builds, "Shadows can be enabled in 3D without rebuilding the world")
	toolbar.activate(Action.WORLD)
	await process_frame
	_tap(shadows_button.get_global_rect().get_center())
	_check(not _world.shadows_3d and not view.view.sun.shadow_enabled, "Shadows can be disabled again in the existing 3D view")
	var focus: Vector3 = view._focus
	_touch(0, true, Vector2(640, 380))
	_drag(0, Vector2(720, 420), Vector2(80, 40))
	_touch(0, false, Vector2(720, 420))
	_check(view._focus != focus and _world._tracks.size() == tracks and _world._drawing == null and _world._active_index == -1, "A drag in 3D moves the camera and never builds in the hidden map")
	var distance: float = view._distance
	_mouse(MOUSE_BUTTON_WHEEL_UP, true, Vector2(640, 380))
	_check(view._distance < distance and _world._camera.zoom == Vector2.ONE * 0.8, "Wheel zooms the 3D camera, not the hidden map")
	_group_begin("_overview_focus_checks")
	await _overview_focus_checks(view)
	_group_end()
	_tap(toolbar._pause.get_global_rect().get_center())
	_check(_world.simulation_paused, "Top toolbar still works in 3D")
	_tap(Vector2(640, 380))
	_check(not _world.simulation_paused and _world.in_3d(), "A tap in 3D resumes a paused game like on the map")
	_group_begin("_picking_checks")
	_picking_checks(view)
	_group_end()
	_group_begin("_moving_car_checks")
	_moving_car_checks(view)
	_group_end()
	_group_begin("_cab_heading_checks")
	_cab_heading_checks(view)
	_group_end()

	view._cab_button.pressed.emit()
	var locomotive: int = _world._trains[0].cars[0].get_instance_id()
	# A followed wagon, not a whole train: the cab must pick its locomotive without
	# the engine logging "Attempted to find an object into a TypedArray" (VLACKY-6/7).
	var wagon = _world._trains[0].cars[-1]
	_world._follow = wagon
	_check(_world.cab_subject_id() == locomotive, "The cab of a followed wagon belongs to its locomotive")
	_world._follow = null
	_check(view.mode == ViewMode.CAB and view.subject_id == locomotive and view._look_reset.visible, "Cab follows the locomotive with a forward button")
	view._bird_button.pressed.emit()
	_check(view.mode == ViewMode.LANDSCAPE and view._bird_button.chosen and not view._cab_button.chosen, "The bottom bird's-eye button leaves the cab")
	view._cab_button.pressed.emit()
	_check(view.mode == ViewMode.CAB and view._cab_button.chosen, "The bottom cab button returns to the cab")
	_group_begin("_free_drive_checks")
	await _free_drive_checks(view)
	_group_end()
	_group_begin("_env_panel_3d_checks")
	await _env_panel_3d_checks()
	_group_end()
	_group_begin("_modal_input_lock_checks")
	await _modal_input_lock_checks(view)
	_group_end()
	_group_begin("_hud_touch_checks")
	await _hud_touch_checks(view)
	_group_end()
	_group_begin("_pointer_stick_checks")
	await _pointer_stick_checks(view)
	_group_end()
	toolbar.activate(Action.VIEW_MAP)
	toolbar.activate(Action.VIEW_3D)
	_check(view.mode == ViewMode.CAB and toolbar._view_3d.selected, "The 3D button reopens the last used 3D view")
	var frame: Transform3D = view.view.pose_frame(view.current_vehicle())
	_check(view.view.camera.position.distance_to(frame.origin + Vector3.UP * 1.25) < 0.01, "Cab camera sits in the actual locomotive")
	_touch(0, true, Vector2(640, 380))
	_drag(0, Vector2(760, 380), Vector2(120, 0))
	_touch(0, false, Vector2(760, 380))
	_check(view._look_yaw > 0.1, "Dragging in the cab looks around")
	view.reset_look()
	_check(view._look_yaw == 0.0, "Forward button looks ahead again")
	_group_begin("_vehicle_drive_checks")
	await _vehicle_drive_checks(view)
	_group_end()
	_group_begin("_lamp_lod_checks")
	await _lamp_lod_checks()
	_group_end()
	_group_begin("_cab_picker_checks")
	await _cab_picker_checks(view)
	_group_end()
	_group_begin("_celestial_cab_round_trip")
	await _celestial_cab_round_trip(view)
	_group_end()
	_group_begin("_chase_and_turn_checks")
	await _chase_and_turn_checks(view)
	_group_end()
	_group_begin("_figure_camera_checks")
	_figure_camera_checks(view)
	_group_end()
	_world._return_to_railway()
	_check(not _world.in_3d(), "The target in a cab still returns to the map")
	view.set_mode(ViewMode.CAB, locomotive)
	_world._set_weather("rain")
	_world._weather_effects._process(1)
	view.view.sync()
	_check(_world._weather_effects.spatial_view and _world._weather_effects._rain.visibility_layer == ViewMode.OVERLAY_BIT and _world._weather_effects.layer > view._layer.layer, "Game weather renders above 3D and below the toolbar")
	_group_begin("_snow_motion_checks")
	_snow_motion_checks(view)
	_group_end()
	_group_begin("painted_view_checks.run")
	await preload("res://tests/painted_view_checks.gd").run(self, _world, _check)
	_group_end()
	var geometry_builds: int = view.view.geometry_builds
	_world._set_evening(true)
	view.view.sync()
	var atmosphere = _world.get_children().filter(func(node): return node.get_script() == Main.Atmosphere)[0]
	atmosphere._process(0)
	_check(not atmosphere.visible, "3D evening skips hidden 2D lamp and occlusion work")
	_check(view.view.geometry_builds == geometry_builds and view.view._sun_energy < 0.4, "Evening updates the in-game light without geometry work")
	_world._set_weather("clear")
	_world._set_evening(false)
	view.view.sync()
	_check(is_equal_approx(view.view._sun_energy, 0.27) and is_equal_approx(view.view.environment.ambient_light_energy, 0.49) and not view.view.environment.fog_enabled, "Clear daylight is softer without enabling the experimental haze")

	# Like dropping the train on the remove target.
	var train = _world._trains[0]
	_world._trains.erase(train)
	train.queue_free()
	for i in 4: await process_frame
	_check(view.mode != ViewMode.CAB, "Losing the followed vehicle leaves the cab")

	toolbar.activate(Action.VIEW_MAP)
	_check(not _world.in_3d() and toolbar._panel.visible, "The map view restores building after leaving the overview")
	_check(not _world._weather_effects.spatial_view and _world._weather_effects.layer == 14 and _world._weather_effects._rain.visibility_layer == 1, "Returning to the map restores the original weather layer")
	_world._set_evening(true)
	atmosphere._process(0)
	_check(atmosphere.visible, "Map evening restores its original light decoration")
	_check(Main.Atmosphere.rear_light_offsets("bus") == [Vector2(-28.5, -8), Vector2(-28.5, 8)] and Main.Atmosphere.rear_light_offsets("car") == [Vector2(-15, -5), Vector2(-15, 3)], "Evening rear-light glow matches bus and car taillight positions")
	_world._set_evening(false)
	_world._camera.position = Vector2(-60, 25)
	_world._camera.zoom = Vector2.ONE * 1.2
	toolbar.activate(Action.VIEW_3D)
	_check(not view.preparing and _world.in_3d(), "Unchanged world re-enters 3D at once")
	toolbar.activate(Action.VIEW_MAP)
	_check(_world._camera.position == Vector2(-60, 25) and _world._camera.zoom == Vector2.ONE * 1.2, "Map view returns to the same 2D camera")
	var after := Main.WorldStore.capture(_world)
	_check(after.tracks == before.tracks and after.roads == before.roads, "Switching views never edits the railway")
	await _prepare_fixture_s7("summer", "night")
	_group_begin("_input_stress_checks")
	await _input_stress_checks(_world.view_mode)
	_group_end()
	_group_begin("_way_arrows_checks")
	await _way_arrows_checks()
	_group_end()
	_group_begin("_way_arrows_e2e_checks")
	await _way_arrows_e2e_checks()
	_group_end()
	_group_begin("_train_way_arrows_e2e_checks")
	await _train_way_arrows_e2e_checks()
	_group_end()
	_group_begin("_truck_cab")
	await _truck_cab()
	_group_end()
	_group_begin("_lift_portrait_checks")
	await _lift_portrait_checks()
	_group_end()
	_group_begin("_free_drive_bus_controls")
	await _free_drive_bus_controls()
	_group_end()
	_group_begin("_free_drive_bridge_camera_checks")
	await _free_drive_bridge_camera_checks()
	_group_end()
	_group_begin("_top_right_panel_checks")
	await _top_right_panel_checks()
	_group_end()
	_group_begin("_back_map_checks")
	await _back_map_checks()
	_group_end()
	_group_begin("_back_3d_checks")
	await _back_3d_checks()
	_group_end()
	await TestSupport.dispose_world(self, _world)
	_check(quit_on_go_back, "The world gives the engine's Back setting back when it leaves")
	await _finish()


## Localization (step 1 + review fixes): automatic choice by device
## locale, completeness of the English catalog against sources derived
## from the running UI code (button labels in every state, tooltips,
## captions, environment titles, reset-dialog lines), live cs<->en
## switching without losing the world/tool/open picker, the Czech
## boundary of the out-of-scope panels, and label fit at tablet, phone
## and narrow sizes. Runs first and restores Czech before other checks.
func _locale_checks() -> void:
	var Action = Main.Toolbar.Action
	var toolbar = _world._toolbar
	_check(LanguageSettings.resolve_choice("auto", "cs_CZ") == "cs", "Automatic language maps cs to Czech")
	_check(LanguageSettings.resolve_choice("auto", "sk_SK") == "cs", "Automatic language maps sk to Czech")
	_check(LanguageSettings.resolve_choice("auto", "en_US") == "en", "Automatic language maps en to English")
	_check(LanguageSettings.resolve_choice("auto", "de_DE") == "en", "Automatic language maps de to English")
	_check(LanguageSettings.resolve_choice("auto", "C") == "en", "Automatic language maps the C locale to English")
	_check(LanguageSettings.resolve_choice("cs", "en_US") == "cs" and LanguageSettings.resolve_choice("en", "cs_CZ") == "en", "An explicit language choice wins over the device locale")
	_check(LanguageSettings.sanitize_choice("de") == "auto" and LanguageSettings.sanitize_choice("") == "auto", "An unknown language choice sanitizes to automatic")
	var persistence_path := "%s/vlacky-language-check-%d.cfg" % [OS.get_temp_dir(), OS.get_process_id()]
	_check(LanguageSettings.save_choice(persistence_path, "en") == OK and LanguageSettings.load_choice(persistence_path) == "en", "The language choice round-trips through its device file")
	var broken := FileAccess.open(persistence_path, FileAccess.WRITE)
	broken.store_string("not a config [[[\nbroken===")
	broken.close()
	Engine.print_error_messages = false  # Godot logs the parse error of the deliberately broken file.
	_check(LanguageSettings.save_choice(persistence_path, "en") == OK and LanguageSettings.load_choice(persistence_path) == "en", "An explicit choice replaces a malformed language file instead of staying unsaveable")
	Engine.print_error_messages = true
	_check(LanguageSettings.save_choice(persistence_path, "de") == OK and LanguageSettings.load_choice(persistence_path) == "auto", "An invalid saved choice reads back as automatic")
	DirAccess.remove_absolute(persistence_path)
	# An unwritable destination tells the parent on screen (and keeps the
	# choice for this run), not only in the log.
	var saved_language_path: String = _world.language_settings_path
	_world.language_settings_path = OS.get_temp_dir().path_join("vlacky-language-missing-%d/language.cfg" % OS.get_process_id())
	_world.persistence_enabled = true
	root.size = Vector2i(320, 360)
	await create_timer(0.25).timeout
	toolbar.activate(Action.WORLD)
	await process_frame
	_check(await TestSupport.reveal_world_button(self, _world, Action.LANG_EN), "The English language button is revealed inside the menu scroll viewport at 320x360")
	TestSupport.tap_button(self, _world, Action.LANG_EN, true)
	await process_frame
	_check(not toolbar.group_menu_open(Action.WORLD), "A failed language save closes the open menu so its notice is not hidden behind it on a short window")
	_check(toolbar._play_notice.visible and toolbar._play_notice.text == "Language could not be saved; it applies only until the game is closed.", "A failed language save shows the parent the until-closing notice in the current language (real tap on English)")
	_check(_world._language == "en", "The unsaved choice still applies for this run")
	_world.persistence_enabled = false
	_world.language_settings_path = saved_language_path
	root.size = Vector2i(1280, 720)
	await create_timer(0.25).timeout
	_world.set_language("cs")
	await process_frame
	var cs_translation: Translation = load("res://translations/ui.cs.translation")
	var en_translation: Translation = load("res://translations/ui.en.translation")
	_check(cs_translation != null and en_translation != null, "Both the Czech source and the English UI translation load")
	var missing_en := 0
	for key in cs_translation.get_message_list():
		if en_translation.get_message(key).is_empty(): missing_en += 1
	_check(missing_en == 0, "Every Czech UI source has a non-empty English entry (%d missing)" % missing_en)
	# Sources derived from the code paths themselves, so deleting a whole
	# CSV row fails here: every button label (all state variants), every
	# tooltip (all state variants), section captions, environment
	# titles, the version pattern and every reset-dialog line variant.
	var sources := {}
	var special_key_actions := [Action.CAR, Action.SIDEWALK_AID, Action.SMALL_STATION, Action.BUS_STOP]
	for action in toolbar._buttons:
		if action in [Action.LANG_AUTO, Action.LANG_CS, Action.LANG_EN]: continue
		if not special_key_actions.has(action): sources[toolbar._buttons[action].display_label()] = true
	for key in ["Car", "Sidewalk", "Rail stop", "Bus stop"]: sources[key] = true
	for action in [Action.SHADOWS_3D, Action.PERFORMANCE_INFO, Action.UPLOAD]:
		var stateful_button = toolbar._buttons[action]
		var was_selected: bool = stateful_button.selected
		for sel in [true, false]:
			stateful_button.selected = sel
			sources[stateful_button.display_label()] = true
		stateful_button.selected = was_selected
	for action in toolbar._buttons:
		var tip: String = toolbar._buttons[action].tooltip_text
		if not tip.is_empty(): sources[tip] = true
	var grid_before: int = toolbar.grid_mode
	for mode in 3:
		toolbar.grid_mode = mode
		sources[toolbar._grid_tooltip()] = true
	toolbar.grid_mode = grid_before
	toolbar.set_tool(toolbar.active_tool())
	toolbar.set_simulation_paused(true)
	sources[toolbar._buttons[Action.PAUSE].tooltip_text] = true
	toolbar.set_simulation_paused(false)
	toolbar.set_performance_info(true)
	sources[toolbar._buttons[Action.PERFORMANCE_INFO].tooltip_text] = true
	toolbar.set_performance_info(false)
	toolbar.set_shadows_3d(false)
	sources[toolbar._buttons[Action.SHADOWS_3D].tooltip_text] = true
	toolbar.set_shadows_3d(true)
	toolbar.set_upload(true)
	sources[toolbar._buttons[Action.UPLOAD].tooltip_text] = true
	toolbar.set_upload(false)
	toolbar.set_tool(toolbar.active_tool())
	for caption in toolbar._world_captions:
		if caption.text != "Jazyk / Language": sources[caption.text] = true
	sources["Verze %s"] = true
	for env_label in toolbar._environment_labels: sources[env_label.text] = true
	for line in toolbar._reset_lines: sources[line] = true
	for preset in ["village", "town", "waterside"]:
		toolbar.show_reset_confirmation(false, preset)
		for line in toolbar._reset_lines: sources[line] = true
		toolbar.cancel_reset()
	toolbar.show_reset_confirmation(true)
	for line in toolbar._reset_lines: sources[line] = true
	toolbar.cancel_reset()
	toolbar.show_reset_confirmation(false)
	for line in toolbar._reset_lines: sources[line] = true
	toolbar.cancel_reset()
	toolbar.show_building("village")
	for line in toolbar._reset_lines: sources[line] = true
	toolbar.cancel_reset()
	sources["Pro rodiče: podrž tlačítko déle."] = true
	sources["Jazyk se nepodařilo uložit; platí jen do zavření hry."] = true
	var code_missing := 0
	for source in sources:
		if en_translation.get_message(str(source)).is_empty(): code_missing += 1
	_check(code_missing == 0, "Every text the toolbar code can show has an English catalog entry (%d missing)" % code_missing)
	var cs_labels := {}
	for action in toolbar._buttons:
		cs_labels[action] = toolbar._buttons[action].display_label()
	var tracks_before := _world._tracks.size()
	var trains_before := _world._trains.size()
	toolbar.activate(Action.RAIL_TOOLS)
	await process_frame
	_check(toolbar.group_menu_open(Action.RAIL_TOOLS) and toolbar.active_tool() == Action.TRACK, "The railway picker is open with the track tool before the language switch")
	_world.set_language("en")
	await process_frame
	_check(_world._language == "en" and TranslationServer.get_locale() == "en", "Switching to English applies without a restart")
	_check(toolbar.group_menu_open(Action.RAIL_TOOLS) and toolbar.active_tool() == Action.TRACK, "The open picker and selected tool survive switching to English (never reopened)")
	_check(toolbar._buttons[Action.HAND].display_label() == "Hand" and toolbar._buttons[Action.RAIL_TOOLS].display_label() == "Railway", "Bottom bar labels read English after the switch")
	_check(toolbar._buttons[Action.CAR].display_label() == "Car" and toolbar._buttons[Action.DAY_AUTO].display_label() == "Auto", "The car and the automatic modes keep their own English words")
	_check(toolbar._buttons[Action.SMALL_STATION].display_label() == "Rail stop" and toolbar._buttons[Action.BUS_STOP].display_label() == "Bus stop" and toolbar._buttons[Action.SIDEWALK_AID].display_label() == "Sidewalk", "Rail stop, bus stop and the roadside sidewalk keep their own English words")
	_check(toolbar._buttons[Action.LANG_EN].selected and not toolbar._buttons[Action.LANG_CS].selected and not toolbar._buttons[Action.LANG_AUTO].selected, "The English choice shows selected in the language section")
	_check(toolbar._buttons[Action.WORLD].tooltip_text == "Game menu", "Top-row tooltips read English after the switch")
	_check(toolbar._world_captions[1].text == "Jazyk / Language", "The language section caption stays bilingual in English")
	_check(toolbar._world_captions[0].text == "Appearance" and toolbar._world_captions[3].text == "For parents · hold the button longer", "Menu section titles read English after the switch")
	_check(str(toolbar.WORLD_SECTIONS[1][0]) == "Jazyk / Language" and (toolbar.WORLD_SECTIONS[1][1] as Array).has(Action.LANG_EN) and not (toolbar.WORLD_SECTIONS[0][1] as Array).has(Action.LANG_EN) and toolbar.PARENT_ACTIONS.has(Action.SKY_SETTINGS), "Language is its own section in the settings page and Obloha is hold-gated with the other parents actions")
	var expected_version := str(ProjectSettings.get_setting("application/config/version", "")).strip_edges()
	_check(toolbar._version_label.text == "Version %s" % expected_version, "The version label reads English after the switch")
	_check(toolbar._environment_labels[0].text == "Season" and toolbar._environment_labels[1].text == "Weather" and toolbar._environment_labels[2].text == "Time of day", "Environment panel titles read English after the switch")
	_check(toolbar._buttons[Action.ENVIRONMENT].display_label() == "Weather" and toolbar._buttons[Action.ENVIRONMENT_NOW].display_label() == "Now", "Environment button labels read English after the switch")
	var identical := ["Auto", "Grid", "Magnet", "FPS", "STOP", "3D"]
	var untranslated := 0
	for action in cs_labels:
		if action in [Action.LANG_AUTO, Action.LANG_CS, Action.LANG_EN]: continue
		var en_label: String = toolbar._buttons[action].display_label()
		if en_label == cs_labels[action] and not cs_labels[action] in identical: untranslated += 1
	_check(untranslated == 0, "Every in-scope button label differs in English unless the word is the same (%d stale)" % untranslated)
	await _locale_boundary_checks(en_translation)
	_world.set_language("cs")
	await process_frame
	_check(toolbar.group_menu_open(Action.RAIL_TOOLS) and toolbar.active_tool() == Action.TRACK, "The still-open picker and tool survive switching back to Czech (never reopened)")
	_check(_world._language == "cs" and toolbar._buttons[Action.HAND].display_label() == "Ruka", "Switching back restores the Czech source labels")
	_check(toolbar._buttons[Action.LANG_CS].selected and not toolbar._buttons[Action.LANG_EN].selected, "The Czech choice shows selected after switching back")
	_check(_world._tracks.size() == tracks_before and _world._trains.size() == trains_before and not _world._save_dirty, "The world is untouched by the language switches")
	toolbar.close_menus()
	await process_frame
	# Step 2 part A: Main's notices, the cab picker and the 3D HUD texts.
	# Every catalog entry keeps the same format placeholders in both
	# languages (the template is translated, then formatted).
	var placeholder_mismatch := 0
	for key in cs_translation.get_message_list():
		if _placeholders(cs_translation.get_message(key)) != _placeholders(en_translation.get_message(key)):
			placeholder_mismatch += 1
	_check(placeholder_mismatch == 0, "Every UI catalog entry keeps the same format placeholders in Czech and English (%d mismatched)" % placeholder_mismatch)
	var part_a_keys := _part_a_source_keys()
	_check(part_a_keys.size() >= 100, "The derived part A source keys were actually read from the scripts (%d found)" % part_a_keys.size())
	var part_a_missing := 0
	for source in part_a_keys:
		if en_translation.get_message(source).is_empty(): part_a_missing += 1
	_check(part_a_missing == 0, "Every step-2 part A notice and HUD text has an English catalog entry (%d missing)" % part_a_missing)
	var part_b_keys := _part_b_source_keys()
	_check(part_b_keys.size() >= 105, "The derived part B source keys were actually read from the scripts (%d found)" % part_b_keys.size())
	var part_b_missing := 0
	for source in part_b_keys:
		if en_translation.get_message(source).is_empty(): part_b_missing += 1
	_check(part_b_missing == 0, "Every step-2 part B sky text has an English catalog entry (%d missing)" % part_b_missing)
	var part_c_keys := _part_c_source_keys()
	_check(part_c_keys.size() >= 110, "The derived part C source keys were actually read from the scripts (%d found)" % part_c_keys.size())
	var part_c_missing := 0
	for source in part_c_keys:
		if en_translation.get_message(source).is_empty(): part_c_missing += 1
	_check(part_c_missing == 0, "Every step-2 part C parents' text has an English catalog entry (%d missing)" % part_c_missing)
	_unused_key_checks()
	# A visible play notice follows a live switch (Czech key + format
	# args), in both directions, and a cleared one stays cleared.
	toolbar.show_play_notice_key("Na tomto jezeře už pluje jiná loďka.")
	_check(toolbar._play_notice.visible and toolbar._play_notice.text == "Na tomto jezeře už pluje jiná loďka.", "A boat notice shows the Czech source in Czech")
	_world.set_language("en")
	await process_frame
	_check(toolbar._play_notice.text == "Another boat is already sailing on this lake.", "The visible boat notice switches to English with the language")
	toolbar.show_play_notice_key("Ve světě může být nejvýše %d tůněk.", [16])
	_check(toolbar._play_notice.text == "There can be at most 16 ponds in this world.", "A formatted pond-limit notice translates its template, then formats")
	_world.set_language("cs")
	await process_frame
	_check(toolbar._play_notice.text == "Ve světě může být nejvýše 16 tůněk.", "The formatted notice switches back to Czech with its number")
	toolbar.show_play_notice_key("")
	_world.set_language("en")
	await process_frame
	_check(not toolbar._play_notice.visible, "A cleared notice stays cleared across a language switch")
	_world.set_language("cs")
	await process_frame
	# The persistent save notice follows a live switch too.
	toolbar.set_save_notice_key("Kolejiště se teď nepodařilo uložit.\nNové změny zatím nejsou uložené.")
	_world.set_language("en")
	await process_frame
	_check(toolbar._save_notice.visible and toolbar._save_notice.text == "The layout could not be saved just now.\nNew changes are not saved yet.", "The visible save notice switches to English with the language")
	toolbar.set_save_notice_key("")
	_world.set_language("cs")
	await process_frame
	# Step 2 part B builders: sky panel coordinates/labels and the
	# catalog's names, months and dates, in both languages.
	var sky_panel = _world._sky_panel
	var sky_state_b = _world.sky_state
	var catalog_script = preload("res://scripts/astronomy/celestial_catalog.gd")
	_check(sky_panel._lat_text(-35.0) == "35,0° j. š." and sky_panel._lon_text(16.0) == "16,0° v. d." and catalog_script.date_text(5, 3, 2027) == "5. 3. 2027", "Sky panel coordinates and catalog dates read Czech")
	_world.set_language("en")
	await process_frame
	_check(sky_panel._lat_text(-35.0) == "35.0° S" and sky_panel._lon_text(16.0) == "16.0° E", "Sky panel coordinates read English with a dot decimal")
	_check(sky_panel._moon_style_label(sky_state_b).begins_with("Moon style") and not _has_czech(sky_panel._moon_style_label(sky_state_b)) and not _has_czech(sky_panel._custom_text(sky_state_b)), "Sky panel Moon style and custom date read English")
	_check(catalog_script.display_name("planet:venus") == "Venus" and catalog_script.month_name(3) == "March" and catalog_script.date_text(5, 3, 2027) == "5 March 2027", "Catalog names, months and dates read English")
	_world.set_language("cs")
	await process_frame
	_check(catalog_script.display_name("planet:venus") == "Venuše" and catalog_script.month_name(3) == "Březen", "Catalog names and months read Czech again")
	# A refresh may only re-read the label text: a visible notice keeps
	# its deadline, and a hidden one (expired, or behind the new-world
	# confirmation) stays hidden across a switch.
	toolbar.show_play_notice_key("Na tomto jezeře už pluje jiná loďka.")
	await create_timer(1.0).timeout
	var deadline_left: float = toolbar._play_notice_timer.time_left
	_world.set_language("en")
	await process_frame
	_check(toolbar._play_notice.visible and toolbar._play_notice.text == "Another boat is already sailing on this lake." and toolbar._play_notice_timer.time_left < 2.5 and toolbar._play_notice_timer.time_left > deadline_left - 0.5, "Switching language re-reads a visible notice without restarting its deadline")
	toolbar._play_notice_timer.timeout.emit()
	await process_frame
	_check(not toolbar._play_notice.visible, "The notice hides when its timer expires (precondition)")
	_world.set_language("cs")
	await process_frame
	_check(not toolbar._play_notice.visible, "An expired notice stays hidden across a language switch")
	toolbar.show_play_notice_key("Na tomto jezeře už pluje jiná loďka.")
	toolbar.show_reset_confirmation(false, "village")
	await process_frame
	_check(not toolbar._play_notice.visible, "The new-world confirmation hides the notice (precondition)")
	_world.set_language("en")
	await process_frame
	_check(not toolbar._play_notice.visible, "A confirmation-hidden notice stays hidden across a language switch")
	toolbar.cancel_reset()
	_world.set_language("cs")
	await process_frame
	_check(not toolbar._play_notice.visible, "The hidden notice does not return after the confirmation closes")
	# The cab picker re-reads its texts on a switch, open panel included:
	# a standalone picker gets the same refresh_texts() ViewMode calls.
	var cab_picker = preload("res://scripts/view3d/cab_picker.gd").new()
	root.add_child(cab_picker)
	await process_frame
	var cab_kinds := [["car", 101], ["bus", 102], ["truck", 103], ["locomotive", 104], ["boat", 105], ["person", 106], ["cat", 107], ["dog", 108], ["turtle", 109], ["deer", 110], ["rabbit", 111], ["snowman", 112]]
	cab_picker.sync(cab_kinds.map(func(entry): return _fake_pose(entry[0], entry[1])), 101, false)
	await process_frame
	_check(cab_picker._title.text == "Vybrat, koho sledovat" and cab_picker._buttons[101].tooltip_text == "Auto" and cab_picker._buttons[107].tooltip_text == "Kočka", "Cab picker title and entry names read Czech")
	var cab_missing := 0
	for entry in cab_kinds:
		var cs_tip: String = cab_picker._buttons[entry[1]].tooltip_text
		if en_translation.get_message(cs_tip).is_empty(): cab_missing += 1
	_check(cab_missing == 0, "Every cab picker entry name (figures and vehicles, derived from the picker itself) has an English catalog entry (%d missing)" % cab_missing)
	_world.set_language("en")
	await process_frame
	cab_picker.refresh_texts()
	_check(cab_picker._title.text == "Choose who to follow" and cab_picker._buttons[101].tooltip_text == "Car" and cab_picker._buttons[107].tooltip_text == "Cat" and cab_picker._buttons[110].tooltip_text == "Deer" and cab_picker._buttons[104].tooltip_text == "Locomotive" and cab_picker._buttons[105].tooltip_text == "Sailboat" and cab_picker._buttons[106].tooltip_text == "Little figure", "Cab picker title and entry names switch to English (the car keeps its own word)")
	_check(not _has_czech(cab_picker._title.text) and not _has_czech(cab_picker._selector.tooltip_text) and not _has_czech(cab_picker._close.tooltip_text), "No Czech text remains in the cab picker chrome in English")
	cab_picker.queue_free()
	await process_frame
	_world.set_language("cs")
	await process_frame
	# Step 2 part C: the parents' panels. Music titles translate at
	# display (authors, licences and URLs never do); the audio
	# credits, the update panel and the crash consent panel follow a
	# live switch while open. Together with the part A/B behavioral
	# checks this is the overall scan for Czech left in English;
	# the deliberate exceptions are author names, licence names and
	# URLs, the project name Vláčky and the language names.
	var music_catalog_c = preload("res://scripts/music_catalog.gd")
	_check(music_catalog_c.title_of("little-journey") == "Malá cesta" and music_catalog_c.playlist_title("auto") == "Automaticky", "Music catalog titles read Czech")
	_world.set_language("en")
	await process_frame
	_check(music_catalog_c.title_of("little-journey") == "Little Journey" and music_catalog_c.playlist_title("auto") == "Automatic" and music_catalog_c.playlist_title("winter") == "Winter" and music_catalog_c.playlist_title("advent") == "Christmas", "Music catalog titles read English (adapted tracks keep their known English titles)")
	var titles_empty := 0
	for entry in music_catalog_c.TRACKS:
		if music_catalog_c.title_of(str(entry["id"])).is_empty(): titles_empty += 1
	for entry in music_catalog_c.PLAYLISTS:
		if music_catalog_c.playlist_title(str(entry["id"])).is_empty(): titles_empty += 1
	_check(titles_empty == 0, "Every catalog track and playlist title reads in English (%d empty)" % titles_empty)
	var audio_panel_c = _world._audio_panel
	audio_panel_c._credit_width = -1.0
	audio_panel_c._build_credits(400.0)
	var author_exceptions := {}
	for entry in music_catalog_c.TRACKS:
		if entry.has("author"): author_exceptions[str(entry["author"])] = true
	var credits_czech := 0
	for line in audio_panel_c._credit_lines:
		var stripped: String = line["text"]
		for author in author_exceptions: stripped = stripped.replace(str(author), "")
		stripped = stripped.replace("Vláčky", "")
		if _has_czech(stripped): credits_czech += 1
	_check(credits_czech == 0, "Audio credits hold no Czech in English beyond author names and the project name (%d lines)" % credits_czech)
	audio_panel_c._credit_width = -1.0
	audio_panel_c._relayout()
	_world.set_language("cs")
	await process_frame
	audio_panel_c._credit_width = -1.0
	audio_panel_c._build_credits(400.0)
	_check(audio_panel_c._credit_lines.size() > 0 and _has_czech(str(audio_panel_c._credit_lines[0]["text"])), "Audio credits rebuild in Czech after switching back")
	audio_panel_c._credit_width = -1.0
	audio_panel_c._relayout()
	if _world._updater != null:
		var update_panel_c = _world._updater.panel
		update_panel_c.show_status_key("Máte aktuální verzi Vláčků (%s).", ["0.58.3"])
		_check(update_panel_c._message.text == "Máte aktuální verzi Vláčků (0.58.3)." and update_panel_c._title.text == "Aktualizace Vláčků", "Update panel shows the Czech source")
		_world.set_language("en")
		await process_frame
		_check(update_panel_c._message.text == "You have the latest version of Vláčky (0.58.3)." and update_panel_c._title.text == "Vláčky update" and not _has_czech(update_panel_c._message.text.replace("Vláčky", "")), "The open update panel switches to English without reopening")
		update_panel_c.hide_panel()
		_world.set_language("cs")
		await process_frame
	var crash_c = _world._crash_reports
	crash_c.show_settings()
	_check(crash_c.panel._title.text == "Hlášení chyb" and crash_c.panel._message.text.contains("Sentry"), "Crash consent panel shows the Czech source")
	_world.set_language("en")
	await process_frame
	_check(crash_c.panel._title.text == "Error reports" and crash_c.panel._message.text.contains("Sentry") and not _has_czech(crash_c.panel._message.text), "The open crash panel switches to English with the privacy meaning intact")
	crash_c.panel.hide_panel()
	_world.set_language("cs")
	await process_frame
	# On a short window the settings page scrolls; reopening resets it.
	root.size = Vector2i(320, 300)
	await create_timer(0.25).timeout
	await process_frame
	toolbar.activate(Action.WORLD)
	await process_frame
	toolbar.scroll_menu_by(300.0)
	await process_frame
	var world_scroll: ScrollContainer = toolbar._settings_scroll
	_check(world_scroll.scroll_vertical > 0, "The world menu can be scrolled away from the top (precondition)")
	toolbar.close_menus()
	await process_frame
	toolbar.activate(Action.WORLD)
	await process_frame
	_check(world_scroll.scroll_vertical == 0, "Reopening the menu resets its scroll to the top")
	_check(world_scroll.get_global_rect().has_point(toolbar._buttons[Action.LANG_EN].get_global_rect().get_center()), "The language row is on screen after reopening the menu")
	toolbar.close_menus()
	root.size = Vector2i(1280, 720)
	await create_timer(0.25).timeout
	await process_frame
	await process_frame
	_world.set_language("en")
	await process_frame
	toolbar.show_reset_confirmation(false, "village")
	_check(toolbar._reset_message.text == "Build a new village?\nThe current world will be replaced.\nUndo can bring it back.", "The new-world confirmation reads English")
	toolbar.cancel_reset()
	toolbar.show_reset_confirmation(true)
	_check(toolbar._reset_message.text == "Create a new landscape?\nThe current world will be replaced.\nUndo can bring it back.", "The random-landscape confirmation reads English")
	toolbar.cancel_reset()
	toolbar.show_building("village")
	_check(toolbar._reset_message.text == "Building a new world…", "The building notice reads English")
	toolbar.cancel_reset()
	await _locale_overflow_checks("en")
	_world.set_language("cs")
	await process_frame
	await _locale_overflow_checks("cs")


## The split top-right menus: the new-world button opens only its own
## panel with the five world pictures; ☰ shows the settings inline
## (appearance, language, look) plus the padlock row into the parents
## subpage. Opening one closes the other, both buttons show their open
## state, Obloha is hold-gated like the other parents actions, the
## wheel scrolls the panel, clipped tiles cannot be tapped outside
## the viewport, Escape/Back leave the subpage predictably, and a real
## tap still goes tile -> confirmation -> replace -> Undo.
func _menu_new_world_checks() -> void:
	var Action = Main.Toolbar.Action
	var tb = _world._toolbar
	toolbar_close_all(tb)
	_tap(tb._buttons[Action.NEW_WORLD].get_global_rect().get_center())
	await process_frame
	_check(tb.group_menu_open(Action.NEW_WORLD) and not tb.group_menu_open(Action.WORLD), "New-world button opens only its own panel")
	_check(tb._buttons[Action.NEW_WORLD].selected and not tb._buttons[Action.WORLD].selected, "Both top buttons show their open state")
	_check(Main.Toolbar.NEW_WORLD_ACTIONS.all(func(world_action): return tb._buttons[world_action].is_visible_in_tree()) and not Main.Toolbar.group_options(Action.WORLD).any(func(world_action): return world_action in Main.Toolbar.NEW_WORLD_ACTIONS), "New-world panel shows exactly the five world pictures and ☰ holds none of them")
	_tap(tb._buttons[Action.RESET].get_global_rect().get_center())
	await process_frame
	_check(tb.reset_pending and _world._tracks.is_empty() and not tb.group_menu_open(Action.NEW_WORLD), "A world tile only asks, it never replaces without the confirmation")
	tb.cancel_reset()
	# Switch panels: opening ☰ closes the new-world panel and vice versa.
	_tap(tb._buttons[Action.NEW_WORLD].get_global_rect().get_center())
	await process_frame
	_tap(tb._buttons[Action.WORLD].get_global_rect().get_center())
	await process_frame
	_check(tb.group_menu_open(Action.WORLD) and not tb.group_menu_open(Action.NEW_WORLD) and tb._buttons[Action.WORLD].selected, "Opening ☰ closes the new-world panel")
	_check(tb._buttons[Action.DARK_APPEARANCE].is_visible_in_tree() and tb._buttons[Action.LANG_EN].is_visible_in_tree() and tb._buttons[Action.SHADOWS_3D].is_visible_in_tree() and tb._buttons[Action.PARENTS_MENU].is_visible_in_tree() and not tb._buttons[Action.RESET].is_visible_in_tree(), "☰ shows appearance, language, look and the padlock row, without world tiles")
	# Held feedback: a press held down shows on the tile.
	var shadows_c: Vector2 = tb._buttons[Action.SHADOWS_3D].get_global_rect().get_center()
	_mouse(MOUSE_BUTTON_LEFT, true, shadows_c)
	_check(tb._buttons[Action.SHADOWS_3D].held, "A held tile shows pressed feedback while the press is down")
	_mouse(MOUSE_BUTTON_LEFT, false, shadows_c)
	await process_frame
	_check(not tb._buttons[Action.SHADOWS_3D].held, "Pressed feedback clears on release")
	# The release acted (and closed the menu): turn shadows back on for
	# the checks that follow, then reopen the settings page.
	tb.activate(Action.WORLD)
	await process_frame
	_tap(tb._buttons[Action.SHADOWS_3D].get_global_rect().get_center())
	await process_frame
	tb.activate(Action.WORLD)
	await process_frame
	# The padlock row opens the subpage by a short tap; back returns.
	_tap(tb._buttons[Action.PARENTS_MENU].get_global_rect().get_center())
	await process_frame
	_check(tb.parents_page_open() and tb.group_menu_open(Action.WORLD) and tb._buttons[Action.MENU_BACK].is_visible_in_tree() and tb._buttons[Action.AUDIO].is_visible_in_tree() and tb._buttons[Action.SKY_SETTINGS].is_visible_in_tree() and not tb._buttons[Action.DARK_APPEARANCE].is_visible_in_tree(), "Padlock row opens the parents subpage with its back row")
	_tap(tb._buttons[Action.MENU_BACK].get_global_rect().get_center())
	await process_frame
	_check(not tb.parents_page_open() and tb._buttons[Action.DARK_APPEARANCE].is_visible_in_tree(), "Back row returns to the settings page")
	# Obloha persists a device preference, so it is hold-gated too.
	_tap(tb._buttons[Action.PARENTS_MENU].get_global_rect().get_center())
	await process_frame
	_world.parent_gate_msec = 1500
	var sky_c: Vector2 = tb._buttons[Action.SKY_SETTINGS].get_global_rect().get_center()
	# Drive the press timestamp instead of waiting in real time, so a
	# slow frame cannot flip the just-below case over the gate.
	_mouse(MOUSE_BUTTON_LEFT, true, sky_c)
	_check(tb._buttons[Action.SKY_SETTINGS].held, "Obloha shows held feedback while pressed")
	_world._ui_press_msec = Time.get_ticks_msec() - 1400
	_mouse(MOUSE_BUTTON_LEFT, false, sky_c)
	await process_frame
	_check(not _world._sky_panel.opened, "Obloha held just below the 1.5 s gate does not act")
	_mouse(MOUSE_BUTTON_LEFT, true, sky_c)
	_world._ui_press_msec = Time.get_ticks_msec() - 1600
	_mouse(MOUSE_BUTTON_LEFT, false, sky_c)
	await process_frame
	_check(_world._sky_panel.opened, "Obloha held just above the 1.5 s gate opens the sky panel")
	_world.parent_gate_msec = 0
	_world._sky_panel.close()
	tb.activate(Action.WORLD)
	await process_frame
	tb.activate(Action.PARENTS_MENU)
	await process_frame
	_check(tb.parents_page_open(), "Parents subpage reopened for the Escape walk (precondition)")
	# Escape and Android Back from the subpage return to settings first.
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape, true)
	await process_frame
	_check(not tb.parents_page_open() and tb.group_menu_open(Action.WORLD), "Escape leaves the parents subpage for the settings page")
	root.push_input(escape, true)
	await process_frame
	_check(not tb.group_menu_open(Action.WORLD), "A second Escape closes the menu")
	tb.activate(Action.WORLD)
	await process_frame
	tb.activate(Action.PARENTS_MENU)
	await process_frame
	_world.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	await process_frame
	_check(not tb.parents_page_open() and tb.group_menu_open(Action.WORLD) and not quit_on_go_back, "Android Back leaves the subpage for settings, whose open panel keeps Back claimed")
	_world.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	await process_frame
	_check(not tb.group_menu_open(Action.WORLD) and not TestSupport.press_back(_world) and BackChecks.state_of(_world) == "", "Android Back with the settings panel open closes it instead of quitting")
	tb.activate(Action.NEW_WORLD)
	await process_frame
	await process_frame
	_world.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	await process_frame
	_check(not tb.group_menu_open(Action.NEW_WORLD) and not TestSupport.press_back(_world) and BackChecks.state_of(_world) == "", "Android Back with the new-world panel open closes it instead of quitting")
	# Escape while a toolbar button is held cancels the tap: the
	# release after it must not open the panel.
	var new_c: Vector2 = tb._buttons[Action.NEW_WORLD].get_global_rect().get_center()
	_mouse(MOUSE_BUTTON_LEFT, true, new_c)
	_check(_world._ui_action == Action.NEW_WORLD, "Press on the new-world button is held (precondition)")
	var escape_held := InputEventKey.new()
	escape_held.keycode = KEY_ESCAPE
	escape_held.pressed = true
	root.push_input(escape_held, true)
	_check(_world._ui_action == Action.NONE, "Escape itself cancels the held toolbar press")
	_mouse(MOUSE_BUTTON_LEFT, false, new_c)
	await process_frame
	_check(not tb.group_menu_open(Action.NEW_WORLD), "Releasing after Escape does not open the new-world panel")
	tb.close_menus()
	await process_frame
	# Android Back in cinema leaves cinema instead of quitting.
	_world._start_cinema()
	await process_frame
	await process_frame
	_check(_world._cinema and not quit_on_go_back, "Cinema claims Back (precondition)")
	_world.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	await process_frame
	_check(not _world._cinema and not TestSupport.press_back(_world) and BackChecks.state_of(_world) == "", "Back leaves cinema instead of quitting")
	# Wheel over the open panel scrolls it instead of zooming and closing.
	var old_size := root.size
	root.size = Vector2i(320, 300)
	await create_timer(0.25).timeout
	await process_frame
	tb.activate(Action.WORLD)
	await process_frame
	await process_frame
	var panel_c: Vector2 = tb._group_panels[Action.WORLD].get_global_rect().get_center()
	var zoom_before: Vector2 = _world._camera.zoom
	var scroll_before: int = tb._settings_scroll.scroll_vertical
	_mouse(MOUSE_BUTTON_WHEEL_DOWN, true, panel_c)
	await process_frame
	_check(tb._settings_scroll.scroll_vertical > scroll_before and _world._camera.zoom == zoom_before and tb.group_menu_open(Action.WORLD), "Mouse wheel over the open panel scrolls it without zooming or closing")
	# A tile clipped below the viewport cannot be tapped from outside
	# it. At 320x240 the performance tile's centre is below the fold at
	# scroll 0 — checked unconditionally, so a layout change that
	# unclips it fails here instead of silently skipping the tap.
	root.size = Vector2i(320, 240)
	await create_timer(0.25).timeout
	await process_frame
	tb.scroll_menu_by(-100000.0)
	await process_frame
	var perf_button: Control = tb._buttons[Action.PERFORMANCE_INFO]
	var perf_rect: Rect2 = perf_button.get_global_rect()
	var outside_point := Vector2(perf_rect.get_center().x, minf(perf_rect.end.y - 4.0, tb._settings_scroll.get_global_rect().end.y + 8.0))
	var perf_before: bool = _world.performance_info
	_check(not tb._settings_scroll.get_global_rect().has_point(perf_rect.get_center()) and perf_rect.has_point(outside_point) and not tb._settings_scroll.get_global_rect().has_point(outside_point), "Precondition: the performance tile is clipped below the viewport at 320x240")
	_check(tb.action_at(outside_point) != Action.PERFORMANCE_INFO, "A clipped tile is not tappable outside its scroll viewport")
	_tap(outside_point)
	await process_frame
	_check(_world.performance_info == perf_before, "Tapping the clipped part does not act")
	# The parents' hold reminder must stay visible over the open
	# subpage at this size, not hidden behind its panel.
	_world.parent_gate_msec = 1500
	# The clipped-tile tap above landed outside the panel, which closed
	# it (as a tap outside should); reopen ☰ on the parents subpage.
	tb.activate(Action.WORLD)
	await process_frame
	tb.activate(Action.PARENTS_MENU)
	await process_frame
	await process_frame
	_tap(tb._buttons[Action.AUDIO].get_global_rect().get_center())
	await process_frame
	await process_frame
	_check(tb._world_captions[3].is_visible_in_tree() and (not tb._play_notice.visible or not tb._play_notice.get_global_rect().intersects(tb._buttons[Action.UPLOAD].get_global_rect())), "The hold reminder stays in the parents page caption line at 320x240 and covers no tile")
	var notice_plate: StyleBoxFlat = tb._play_notice.get_theme_stylebox("normal")
	_check(notice_plate != null and notice_plate.bg_color.a > 0.9 and notice_plate.content_margin_left > 0.0 and notice_plate.content_margin_top > 0.0, "The hold reminder sits on an opaque padded plate")
	_world._set_appearance("dark")
	await process_frame
	_check(notice_plate.bg_color.get_luminance() < 0.4, "The reminder plate recolours for the dark appearance")
	_world._set_appearance("light")
	await process_frame
	_world.parent_gate_msec = 0
	tb.close_menus()
	root.size = old_size
	await create_timer(0.25).timeout
	await process_frame
	# Real tap -> confirmation -> replace -> Undo, through the new button.
	_world._select_tool(Action.TRACK)
	_stroke(PackedVector2Array([Vector2(200, 350), Vector2(900, 350)]))
	_check(_world._tracks.size() == 1, "Fixture track stands before the replacement (precondition)")
	# Escape while Undo is held: the release must not undo.
	var undo_c: Vector2 = tb._buttons[Action.UNDO].get_global_rect().get_center()
	_mouse(MOUSE_BUTTON_LEFT, true, undo_c)
	_check(_world._ui_action == Action.UNDO, "Press on Undo is held (precondition)")
	var escape_undo := InputEventKey.new()
	escape_undo.keycode = KEY_ESCAPE
	escape_undo.pressed = true
	root.push_input(escape_undo, true)
	_mouse(MOUSE_BUTTON_LEFT, false, undo_c)
	await process_frame
	_check(_world._tracks.size() == 1 and not tb._buttons[Action.UNDO].held, "Escape-held Undo release does nothing")
	tb.show_play_notice("Testovací hláška.")
	_tap(tb._buttons[Action.NEW_WORLD].get_global_rect().get_center())
	await process_frame
	_touch_tap(71, tb._buttons[Action.RESET].get_global_rect().get_center())
	await process_frame
	_check(tb.reset_pending and _world._tracks.size() == 1, "Touch tap on Prázdná louka asks before replacing")
	_check(not tb._play_notice.visible or tb._reset_overlay.get_index() > tb._play_notice.get_index(), "The confirmation stays above a notice that was running when it opened")
	tb.show_play_notice("Druhá hláška.")
	_check(tb._reset_overlay.get_index() > tb._play_notice.get_index(), "A notice shown during the confirmation never covers it")
	# Escape while the confirmation button itself is held must cancel
	# the press AND close the dialog (not leave it open).
	var confirm_c: Vector2 = tb._buttons[Action.CONFIRM_RESET].get_global_rect().get_center()
	_mouse(MOUSE_BUTTON_LEFT, true, confirm_c)
	_check(_world._ui_action == Action.CONFIRM_RESET, "Press on the confirmation button is held (precondition)")
	var escape_confirm := InputEventKey.new()
	escape_confirm.keycode = KEY_ESCAPE
	escape_confirm.physical_keycode = KEY_ESCAPE
	escape_confirm.pressed = true
	root.push_input(escape_confirm, true)
	_check(not tb.reset_pending and _world._tracks.size() == 1, "Escape with the confirmation held closes the dialog and keeps the world")
	_mouse(MOUSE_BUTTON_LEFT, false, confirm_c)
	await process_frame
	_check(not tb.reset_pending and _world._tracks.size() == 1, "Releasing after that Escape neither confirms nor reopens")
	_tap(tb._buttons[Action.NEW_WORLD].get_global_rect().get_center())
	await process_frame
	_touch_tap(71, tb._buttons[Action.RESET].get_global_rect().get_center())
	await process_frame
	_check(tb.reset_pending and _world._tracks.size() == 1, "Confirmation reopened for the real replacement (precondition)")
	_tap(tb._buttons[Action.CONFIRM_RESET].get_global_rect().get_center())
	await process_frame
	await process_frame
	_check(not tb.reset_pending and _world._tracks.is_empty(), "Confirmed tap replaces the world")
	_tap(tb._buttons[Action.UNDO].get_global_rect().get_center())
	await process_frame
	_check(_world._tracks.size() == 1, "One Undo after the replacement brings the track back")
	_world._undo_last_track()
	_world._select_tool(Action.HAND)


## Android Back and Escape over the 2D map: one owner, one step per request.
## The top-right panels end under the ☰ button from their first frame, also when
## a short window makes them scroll; the question shows the world it asks about.
func _top_right_panel_checks() -> void:
	var Action = Main.Toolbar.Action
	var window: Vector2i = root.size
	for size in [Vector2i(1280, 800), Vector2i(1200, 540), Vector2i(640, 320), Vector2i(800, 1280)]:
		for group in [Action.WORLD, Action.NEW_WORLD]:
			# A new world every time: only the very first opening was wrong.
			_world = await TestSupport.fresh_world(self, _world)
			root.size = size
			var tb = _world._toolbar
			for i in 2: await process_frame
			tb.activate(group)
			var panel: PanelContainer = tb._group_panels[group]
			var edge: float = tb._buttons[Action.WORLD].get_global_rect().end.x
			var first := panel.get_global_rect()
			for i in 3: await process_frame
			tb._layout()
			var settled := panel.get_global_rect()
			_check(absf(root.get_visible_rect().size.aspect() - Vector2(size).aspect()) < 0.01, "Panel fixture: the window has the shape of %s" % size)
			_check(absf(first.end.x - edge) < 0.6, "%s: panel %d opens in line with ☰ (%.1f, ☰ %.1f)" % [size, group, first.end.x, edge])
			_check(first.is_equal_approx(settled), "%s: panel %d keeps its first place and size (%s, %s)" % [size, group, first, settled])
			if group == Action.WORLD:
				tb.activate(Action.PARENTS_MENU)
				await process_frame
				_check(absf(panel.get_global_rect().end.x - edge) < 0.6, "%s: the parents' page ends in line with ☰ (%.1f)" % [size, panel.get_global_rect().end.x])
	root.size = window
	_world = await TestSupport.fresh_world(self, _world)
	var tb = _world._toolbar
	var confirm = tb._buttons[Action.CONFIRM_RESET]
	var label: String = confirm.display_label()
	for action in [Action.VILLAGE, Action.TOWN, Action.WATERSIDE, Action.GENERATE, Action.RESET]:
		tb.activate(action)
		_check(tb.reset_pending and confirm.icon_action == action and confirm.display_label() == label and label == "Nový svět", "The confirmation shows the picture of world %d under its own label (%s)" % [action, confirm.display_label()])
		tb.cancel_reset()
	var flag := Rect2(3, 5, 38, 25)
	var stripes: Array = Main.Toolbar.Icons.flag_diagonals(flag, 8.5)
	_check(stripes.size() == 2 and stripes.all(func(stripe): return Array(stripe).all(func(point): return flag.grow(0.01).has_point(point))), "The diagonals of the British flag end at its edge")


func _back_map_checks() -> void:
	_world = await TestSupport.fresh_world(self, _world)
	_world._select_tool(Main.Toolbar.Action.HAND)
	var tb = _world._toolbar
	var Action = Main.Toolbar.Action
	_check(not quit_on_go_back, "The engine never leaves the game on Back by itself")
	var on_map := func(): _world.set_view_mode(0)
	var rows := BackChecks.common_rows(_world, on_map, "", "")
	rows.append(["map", on_map, "", ""])
	rows.append(["question", func(): _world._request_world_reset(), "", ""])
	rows.append(["tool menu", func(): tb.activate(Action.ROADS), "", ""])
	rows.append(["cinema", func(): _world._start_cinema(), "", ""])
	await BackChecks.run_table(self, _world, rows, _check, {"download": ["", ""]})
	await BackChecks.held_press(self, _world, "map", on_map, "", _check)
	await BackChecks.held_press(self, _world, "settings", func(): tb.activate(Action.WORLD), "", _check)
	await BackChecks.held_press(self, _world, "parents", func(): tb.activate(Action.WORLD); tb.activate(Action.PARENTS_MENU), "settings", _check)
	# A key held down repeats; only its first press is a step.
	tb.activate(Action.WORLD)
	tb.activate(Action.PARENTS_MENU)
	var repeated := BackChecks.escape_key()
	repeated.echo = true
	root.push_input(repeated, true)
	_check(tb.parents_page_open(), "A repeated Escape of a held key takes no step")
	# Escape alone also drops unfinished work; Back leaves it alone.
	BackChecks.clear(_world)
	_world._select_tool(Action.TRACK)
	_mouse(MOUSE_BUTTON_LEFT, true, Vector2(300, 350))
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(600, 350)
	motion.relative = Vector2(300, 0)
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion, true)
	_check(_world._drawing != null, "A track is being drawn (precondition)")
	_check(not TestSupport.press_back(_world) and _world._drawing != null, "Back on the map leaves a track being drawn alone")
	_escape_key()
	_mouse(MOUSE_BUTTON_LEFT, false, Vector2(600, 350))
	_check(_world._drawing == null and not _world._toolbar.reset_pending, "Escape still drops an unfinished track")
	_world._select_tool(Action.HAND)
	await process_frame


## Cab or overview -> map -> nothing, however often; paused, Back does what a
## tap on the map button does: it only resumes the game.
func _back_never_quits(view: ViewMode, landscape: Callable, cab: Callable) -> void:
	for stage in [landscape, cab]:
		BackChecks.clear(_world)
		await stage.call()
		_check(BackChecks.state_of(_world) == "3d" and not TestSupport.press_back(_world) and view.mode == ViewMode.MAP, "Back leaves the 3D view for the map")
		for i in 5:
			_check(not TestSupport.press_back(_world) and BackChecks.state_of(_world) == "" and not _world.simulation_paused, "Back %d on the map does nothing" % (i + 1))
			await process_frame
		var results := []
		for by_back in [false, true]:
			await stage.call()
			_world.set_simulation_paused(true)
			if by_back: _check(not TestSupport.press_back(_world), "Back in paused 3D does not quit")
			else: _tap(_world._toolbar._view_map.get_global_rect().get_center())
			results.append([BackChecks.state_of(_world), _world.simulation_paused])
			_world.set_simulation_paused(false)
		_check(results[0] == results[1] and results[1] == ["3d", false], "Back in paused 3D does what the map button does: %s" % [results])
		_check(not TestSupport.press_back(_world) and BackChecks.state_of(_world) == "", "The next Back goes to the map")
	_world.set_simulation_paused(true)
	_check(not TestSupport.press_back(_world) and _world.simulation_paused, "Back on a paused map does nothing")
	_world.set_simulation_paused(false)


## The same order over the cab, the landscape and Free Drive.
func _back_3d_checks() -> void:
	_world = await TestSupport.fresh_world(self, _world)
	_world._roads.replace([PackedVector2Array([Vector2(100, 400), Vector2(900, 400)])])
	_world._traffic.adopt_network()
	_world._traffic.set_process(false)
	var car := Main.RoadCar.new()
	car.world = _world
	car.road = 0
	car.offset = 400.0
	car.direction = 1
	_world.add_child(car)
	_world._cars.append(car)
	_world._traffic.adopt_network()
	_world._toolbar.activate(Main.Toolbar.Action.VIEW_3D)
	var view: ViewMode = _world.view_mode
	_check(view.preparing, "3D is being prepared (precondition)")
	for i in 3: _check(not TestSupport.press_back(_world) and view.preparing, "Back while 3D is being prepared does nothing")
	await _settle()
	_check(BackChecks.state_of(_world) == "3d", "3D opens after a Back during its preparation")
	var car_id: int = car.get_instance_id()
	var cab := func():
		if view.mode != ViewMode.CAB or view.subject_id != car_id:
			view.set_mode(ViewMode.CAB, car_id)
			await _settle()
	var landscape := func():
		if view.mode != ViewMode.LANDSCAPE:
			view.set_mode(ViewMode.LANDSCAPE)
			await _settle()
	var drive := func():
		await cab.call()
		_world.request_free_drive_start(car_id)
	var person := Main.Cargo.new()
	person.character_kind = "person"
	_world._cargo_layer.add_child(person)
	person.place(_world._cargo_layer, Vector2(500, 600), false)
	_world._cargo.append(person)
	var figure := func():
		view.set_mode(ViewMode.CAB, person.get_instance_id())
		await _settle()
		_check(view.mode == ViewMode.CAB and view._subject_is_figure(), "The view follows a figure (precondition)")
	var rows := BackChecks.common_rows(_world, drive, "drive 3d", "3d")
	rows.append(["landscape", landscape, "", ""])
	rows.append(["cab", cab, "", ""])
	rows.append(["settings in landscape", func(): await landscape.call(); _world._toolbar.activate(Main.Toolbar.Action.WORLD), "3d", ""])
	rows.append(["fleet", func(): await cab.call(); view._toggle_cab_picker(), "3d", ""])
	rows.append(["environment", func(): await cab.call(); view._toggle_env_panel(), "3d", ""])
	rows.append(["drive", drive, "3d", ""])
	# Paused, the first request after the drive only resumes the game.
	rows.append(["paused drive", func(): await drive.call(); _world.set_simulation_paused(true), "3d", "3d"])
	rows.append(["figure", figure, "", ""])
	rows.append(["fleet over drive", func(): await drive.call(); view._toggle_cab_picker(), "drive 3d", "3d"])
	rows.append(["steering over drive", func(): await drive.call(); view._toggle_steering_popover(), "drive 3d", "3d"])
	rows.append(["environment over drive", func(): await drive.call(); view._toggle_env_panel(), "drive 3d", "3d"])
	await BackChecks.run_table(self, _world, rows, _check, {"download over drive 3d": ["drive 3d", "3d"]})
	await _back_never_quits(view, landscape, cab)
	await BackChecks.held_press(self, _world, "landscape", landscape, "3d", _check)
	await BackChecks.held_press(self, _world, "drive", drive, "3d", _check)
	await BackChecks.held_press(self, _world, "parents over drive", func(): await drive.call(); _world._toolbar.activate(Main.Toolbar.Action.WORLD); _world._toolbar.activate(Main.Toolbar.Action.PARENTS_MENU), "settings drive 3d", _check)


func toolbar_close_all(tb) -> void:
	tb.close_menus()
	tb.cancel_reset()


## Whether native auto-translation is off for this control: walk up to
## the nearest ancestor (or self) that pins a mode.
## All quoted literals of one line as [value, start, end], unescaped.
func _quoted_literals(line: String) -> Array:
	var found: Array = []
	var re := RegEx.new()
	re.compile("\"((?:[^\"\\\\]|\\\\.)*)\"")
	for m in re.search_all(line):
		var raw := m.get_string(1)
		var value := raw.replace("\\n", "\n").replace("\\\"", "\"").replace("\\\\", "\\")
		found.append([value, m.get_start(), m.get_end()])
	return found


## A literal glued to a `+` on either side is a fragment (a speed
## suffix), not a catalog key of its own.
func _is_fragment(line: String, start: int, end: int) -> bool:
	var before := line.substr(0, start).rstrip(" \t")
	if before.ends_with("+") or before.ends_with("(+"): return true
	return line.substr(end).lstrip(" \t").begins_with("+")


## True for a bare snake_case identifier word ("missing", "reason"):
## on a call line those are dictionary ids, never display texts.
## Display words of that shape are still caught when they are the
## direct argument of tr()/show_play_notice_key()/set_save_notice_key()
## or any literal on a _toy_button( line (its tips); the one
## residual gap is an id-shaped display word nested as a .get()
## default or a non-first argument — none exists in the part A
## files (the derived set still covers every notice and HUD key,
## and the behavioral checks do not go through this filter).
func _is_id_word(text: String) -> bool:
	if text.is_empty() or text[0] < "a" or text[0] > "z": return false
	for ch in text:
		if not ((ch >= "a" and ch <= "z") or ch == "_"): return false
	return true


## Step-2 source keys derived from the real scripts (never a second
## hand-written list): the *_NOTICE constants, the message dictionaries
## (their values, single-line ones included), the notice assignments
## and the literal arguments of tr() / show_play_notice_key() /
## set_save_notice_key() / _toy_button() in main.gd and view_mode.gd,
## plus Train.SPEED_NAMES with the two composed end keys.
## The cab picker's names are derived behaviorally in _locale_checks
## (its sync tooltips for every kind), not here.
func _part_a_source_keys() -> Array:
	var keys := {}
	var suffixes: Array = []
	for path in ["res://scripts/main.gd", "res://scripts/view3d/view_mode.gd"]:
		var in_dict := false
		for line in FileAccess.get_file_as_string(path).split("\n"):
			var stripped := line.strip_edges()
			if stripped.begins_with("#"): continue
			if in_dict:
				for lit in _quoted_literals(line):
					if line.substr(0, int(lit[1])).rstrip(" \t").ends_with(":") and not str(lit[0]).is_empty():
						keys[lit[0]] = true
				if stripped == "}": in_dict = false
				continue
			if line.contains("var notices := {") or line.contains("var messages := {"):
				if line.find("}", line.find("{")) >= 0:
					for lit in _quoted_literals(line):
						if line.substr(0, int(lit[1])).rstrip(" \t").ends_with(":") and not str(lit[0]).is_empty():
							keys[lit[0]] = true
				else:
					in_dict = true
				continue
			if line.contains("tile_keys") and line.contains(":= {"):
				for lit in _quoted_literals(line):
					if line.substr(0, int(lit[1])).rstrip(" \t").ends_with(":") and not str(lit[0]).is_empty():
						keys[lit[0]] = true
			var is_call := line.contains("show_play_notice_key(") or line.contains("set_save_notice_key(") or line.contains("tr(\"") or line.contains("notice = \"") or line.contains("_env_row(") or line.contains("_toy_button(") or (line.contains("_NOTICE") and line.contains(":="))
			if not is_call: continue
			for lit in _quoted_literals(line):
				if str(lit[0]).is_empty(): continue
				if line.contains("SPEED_NAMES"):
					suffixes.append(lit[0])
				elif not _is_fragment(line, int(lit[1]), int(lit[2])) and (not _is_id_word(str(lit[0])) or line.contains("_toy_button(") or line.substr(0, int(lit[1])).rstrip(" \t").ends_with("tr(") or line.substr(0, int(lit[1])).rstrip(" \t").ends_with("show_play_notice_key(") or line.substr(0, int(lit[1])).rstrip(" \t").ends_with("set_save_notice_key(")):
					keys[lit[0]] = true
	# Steering tiles: the [icon, "Volant"] entries in view_mode.gd.
	for line in FileAccess.get_file_as_string("res://scripts/view3d/view_mode.gd").split("\n"):
		if line.contains("Icons.") and line.contains(":= {"):
			for lit in _quoted_literals(line):
				if line.substr(0, int(lit[1])).rstrip(" \t").ends_with(","):
					keys[lit[0]] = true
	for speed_name in Train.SPEED_NAMES: keys[speed_name] = true
	if suffixes.size() >= 2:
		keys[str(Train.SPEED_NAMES[0]) + str(suffixes[0])] = true
		keys[str(Train.SPEED_NAMES[Train.SPEED_NAMES.size() - 1]) + str(suffixes[suffixes.size() - 1])] = true
	return keys.keys()


## The literals inside every tr(...) / TranslationServer.translate(...)
## call span of one line (ternary branches included, code format
## strings outside the calls excluded).
func _tr_span_literals(line: String) -> Array:
	var literals := _quoted_literals(line)
	var found: Array = []
	var from := 0
	while from < line.length():
		var open := -1
		var scan := from
		while scan < line.length():
			var cand := line.find("tr(", scan)
			var tcand := line.find(".translate(", scan)
			if tcand >= 0 and (cand < 0 or tcand < cand):
				open = tcand + 10
				break
			if cand < 0: break
			if cand > 0:
				var prev := line.substr(cand - 1, 1)
				if prev == "_" or (prev >= "a" and prev <= "z") or (prev >= "A" and prev <= "Z") or (prev >= "0" and prev <= "9"):
					scan = cand + 3
					continue
			open = cand
			break
		if open < 0: break
		var paren := line.find("(", open)
		var depth := 0
		var in_string := false
		var escaped := false
		var close := line.length()
		for i in range(paren, line.length()):
			var ch := line[i]
			if in_string:
				if escaped: escaped = false
				elif ch == "\\": escaped = true
				elif ch == "\"": in_string = false
				continue
			if ch == "\"": in_string = true
			elif ch == "(":
				depth += 1
			elif ch == ")":
				depth -= 1
				if depth == 0:
					close = i
					break
		for lit in literals:
			if int(lit[1]) > paren and int(lit[2]) <= close and not str(lit[0]).is_empty():
				# A dictionary field id inside the call (get("fact_cs"))
				# is not a display text.
				var before := line.substr(0, int(lit[1])).rstrip(" \t")
				if before.ends_with("get(") or before.ends_with("["): continue
				found.append(lit[0])
		from = close + 1
	return found


## Step-2 part B source keys, derived like part A's: the literal
## tr() arguments in the sky files (span-precise, so code format
## strings on the same line never count), the sky panel's label
## dictionaries and _notice assignment, the atlas facts/warnings
## and month keys from CelestialCatalog, and the SkyPicker.NAMES
## values. Constellation names are not here (they come from the
## catalog JSON's name_en, never the CSV).
func _part_b_source_keys() -> Array:
	var keys := {}
	for path in ["res://scripts/sky_settings_panel.gd", "res://scripts/view3d/sky_date_bar.gd", "res://scripts/view3d/celestial_atlas_panel.gd", "res://scripts/view3d/sky_explorer.gd"]:
		for line in FileAccess.get_file_as_string(path).split("\n"):
			if line.strip_edges().begins_with("#"): continue
			for value in _tr_span_literals(line):
				keys[value] = true
			if line.contains("_notice = \""):
				for lit in _quoted_literals(line):
					if not str(lit[0]).is_empty(): keys[lit[0]] = true
	var panel_script = preload("res://scripts/sky_settings_panel.gd")
	for value in panel_script.PRESET_LABELS.values(): keys[value] = true
	for value in panel_script.MOON_STYLE_LABELS.values(): keys[value] = true
	var catalog_script = preload("res://scripts/astronomy/celestial_catalog.gd")
	for entry in catalog_script.entries():
		for field in ["fact_cs", "warning_cs"]:
			var value := str(entry.get(field, ""))
			if not value.is_empty(): keys[value] = true
	for value in catalog_script.MONTH_KEYS: keys[value] = true
	for value in catalog_script.SHORT_MONTH_KEYS: keys[value] = true
	var picker_script = preload("res://scripts/astronomy/sky_picker.gd")
	for value in picker_script.NAMES.values(): keys[value] = true
	return keys.keys()


## Step-2 part C source keys, derived like A/B: the tr() spans in
## the audio panel, music controls and crash panel; every literal
## on a show_status_key( line in the updater and the update panel
## (message templates and button keys); the sentence literals the
## Windows installer emits; the sentence literals in the Android
## plugin sources; and every catalog track and playlist title.
## Native messages double as their own Czech keys, so the plugin
## and installer sentences must all be catalog entries.
func _part_c_source_keys() -> Array:
	var keys := {}
	for path in ["res://scripts/audio_settings_panel.gd", "res://scripts/music_controls.gd", "res://scripts/diagnostics/crash_reports.gd"]:
		for line in FileAccess.get_file_as_string(path).split("\n"):
			if line.strip_edges().begins_with("#"): continue
			for value in _tr_span_literals(line):
				keys[value] = true
	for path in ["res://scripts/updates/updater.gd", "res://scripts/updates/update_panel.gd"]:
		for line in FileAccess.get_file_as_string(path).split("\n"):
			if line.strip_edges().begins_with("#"): continue
			if line.contains("func show_status"):
				for lit in _quoted_literals(line):
					if not str(lit[0]).is_empty(): keys[lit[0]] = true
			# Only the literals inside the call itself count (state
			# ids compared on the same line must not), and an
			# id-shaped word is a state value, never a button key.
			# The updater calls through _panel_status (its offer
			# flag wrapper); the panel itself is called directly.
			var call_at := line.find("show_status_key(")
			var helper_at := line.find("_panel_status(")
			if helper_at >= 0 and (call_at < 0 or helper_at < call_at):
				call_at = helper_at
			if call_at >= 0:
				var paren_at := line.find("(", call_at)
				var depth := 0
				var in_string := false
				var escaped := false
				var span_end := line.length()
				for i in range(paren_at, line.length()):
					var ch := line[i]
					if in_string:
						if escaped: escaped = false
						elif ch == "\\": escaped = true
						elif ch == "\"": in_string = false
						continue
					if ch == "\"": in_string = true
					elif ch == "(":
						depth += 1
					elif ch == ")":
						depth -= 1
						if depth == 0:
							span_end = i
							break
				for lit in _quoted_literals(line):
					if int(lit[1]) > call_at and int(lit[2]) <= span_end and not str(lit[0]).is_empty() and not _is_id_word(str(lit[0])):
						keys[lit[0]] = true
	for path in ["res://scripts/updates/windows_installer.gd", "res://tools/android-plugin/UpdatePlugin.java"]:
		for line in FileAccess.get_file_as_string(path).split("\n"):
			if line.strip_edges().begins_with("//"): continue
			for lit in _quoted_literals(line):
				var value := str(lit[0])
				if value.contains(" "): keys[value] = true
	var catalog_script = preload("res://scripts/music_catalog.gd")
	for entry in catalog_script.TRACKS: keys[str(entry["title"])] = true
	for entry in catalog_script.PLAYLISTS: keys[str(entry["title"])] = true
	return keys.keys()


func _source_files_under(dir_path: String, extensions: Array) -> Array:
	var found: Array = []
	var stack := [dir_path]
	while not stack.is_empty():
		var current: String = stack.pop_back()
		var d := DirAccess.open(current)
		if d == null: continue
		d.list_dir_begin()
		var entry := d.get_next()
		while entry != "":
			if entry.begins_with("."):
				entry = d.get_next()
				continue
			var full := current.path_join(entry)
			if d.current_is_dir():
				stack.append(full)
			else:
				for ext in extensions:
					if entry.ends_with(str(ext)): found.append(full)
			entry = d.get_next()
		d.list_dir_end()
	return found


func _json_strings(value, into: Dictionary) -> void:
	if value is String:
		into[value] = true
	elif value is Array:
		for item in value: _json_strings(item, into)
	elif value is Dictionary:
		for item in value.values(): _json_strings(item, into)


## Every catalog key must be used somewhere in the shipped sources
## (scripts, data JSON values, scenes, the Android plugin): as an
## exact string literal, or as a composed key derived here (the two
## speed-end notices built from Train.SPEED_NAMES at the speed
## bounds). An unused key fails, so invented sentences cannot
## survive a table edit.
func _unused_key_checks() -> void:
	var used := {}
	var text_files: Array = _source_files_under("res://scripts", [".gd"])
	text_files.append_array(_source_files_under("res://tools/android-plugin", [".java"]))
	for path in _source_files_under("res://", [".tscn", ".tres"]):
		if str(path).begins_with("res://tests/"): continue
		text_files.append(path)
	for path in text_files:
		for line in FileAccess.get_file_as_string(str(path)).split("\n"):
			var stripped := line.strip_edges()
			if stripped.begins_with("#") or stripped.begins_with("//"): continue
			for lit in _quoted_literals(line):
				if not str(lit[0]).is_empty(): used[str(lit[0])] = true
	for path in _source_files_under("res://data", [".json"]):
		_json_strings(JSON.parse_string(FileAccess.get_file_as_string(str(path))), used)
	var train_script = preload("res://scripts/train.gd")
	used[str(train_script.SPEED_NAMES[0]) + " \u2013 nejpomaleji"] = true
	used[str(train_script.SPEED_NAMES[train_script.SPEED_NAMES.size() - 1]) + " \u2013 nejrychleji"] = true
	var cs_translation: Translation = load("res://translations/ui.cs.translation")
	_check(used.size() >= 1000, "The unused-key scan actually read the shipped sources (%d literals)" % used.size())
	var unused := 0
	for key in cs_translation.get_message_list():
		if not used.has(key) and not used.has(cs_translation.get_message(key)):
			unused += 1
	_check(unused == 0, "Every UI catalog key is used in the shipped sources (%d unused)" % unused)


## Format placeholders of a catalog text ("%s"/"%d", "%%" skipped), in
## order, for the Czech/English parity check in _locale_checks.
func _placeholders(text: String) -> Array:
	var found: Array = []
	var i := 0
	while i < text.length():
		if text[i] == "%" and i + 1 < text.length():
			var next := text[i + 1]
			if next in ["s", "d"]: found.append(next)
			i += 2
		else:
			i += 1
	return found


## True when the text carries a Czech diacritic letter (the leftover
## scan for English mode; deliberate exceptions stay out of scope).
func _has_czech(text: String) -> bool:
	for ch in "áčďéěíňóřšťúůýžÁČĎÉĚÍŇÓŘŠŤÚŮÝŽ":
		if text.contains(ch): return true
	return false


func _translate_disabled_effective(node: Node) -> bool:
	var cur: Node = node
	while cur != null:
		if cur is Control:
			var mode: int = (cur as Control).auto_translate_mode
			if mode == Control.AUTO_TRANSLATE_MODE_DISABLED: return true
			if mode == Control.AUTO_TRANSLATE_MODE_ALWAYS: return false
		cur = cur.get_parent()
	return false


## Out-of-scope panels keep a Czech boundary in English mode: their
## root Control disables native auto-translation (children inherit),
## and no native Label/Button text inside is an English catalog value.
## Step 2 part A in 3D: the HUD texts follow a live language switch
## while the landscape view is open (run after the first 3D entry).
func _locale_part_a_3d_checks() -> void:
	# The 3D HUD texts (tooltips, environment captions, steering tiles,
	# loading notice) follow a live switch while the view is open.
	var view_mode = _world.view_mode
	_check(view_mode != null and view_mode._look_reset.tooltip_text == "Vrátit pohled dopředu" and view_mode._notice_label.text == "Připravuji 3D krajinu…", "3D HUD reset tooltip and loading notice read Czech")
	_check(view_mode._env_captions[0].text == "Světlo ve scéně" and view_mode._env_captions[1].text == "Roční období", "3D environment captions read Czech")
	_world.set_language("en")
	await process_frame
	_check(view_mode._look_reset.tooltip_text == "Look forward again" and view_mode._notice_label.text == "Preparing the 3D landscape…", "3D HUD reset tooltip and loading notice switch to English")
	_check(view_mode._chase_button.tooltip_text == "View from behind the vehicle" and view_mode._turn_button.tooltip_text == "Turn the vehicle around" and view_mode._bird_button.tooltip_text == "Bird's-eye view", "3D HUD button tooltips switch to English")
	_check(view_mode._env_button.tooltip_text == "Weather" and view_mode._env_captions[0].text == "Time of day" and view_mode._env_captions[1].text == "Season", "3D environment button and captions switch to English")
	_check(view_mode._steer_button.tooltip_text == "Steering mode" and view_mode._steer_buttons["wheel"].tooltip_text == "Wheel" and view_mode._steer_buttons["arrows"].tooltip_text == "Arrows" and view_mode._steer_buttons["tilt"].tooltip_text == "Tilt", "Steering popover texts switch to English")
	var hud_texts: Array = [view_mode._look_reset.tooltip_text, view_mode._chase_button.tooltip_text, view_mode._env_button.tooltip_text, view_mode._steer_button.tooltip_text, view_mode._notice_label.text]
	for caption in view_mode._env_captions: hud_texts.append(caption.text)
	for mode in view_mode._steer_buttons: hud_texts.append(view_mode._steer_buttons[mode].tooltip_text)
	var czech_left := 0
	for text in hud_texts:
		if _has_czech(str(text)): czech_left += 1
	_check(czech_left == 0, "No Czech text remains in the 3D HUD controls in English (%d left)" % czech_left)
	_check(view_mode._explorer._compass_letters() == {"N": 0.0, "E": 90.0, "S": 180.0, "W": 270.0}, "Compass letters read English by azimuth (N/E/S/W)")
	_check(view_mode._sky_date_bar._caption().ends_with("· Today") and not _has_czech(view_mode._sky_date_bar._caption()), "Date bar caption reads English")
	_world.set_language("cs")
	await process_frame


func _locale_boundary_checks(en_translation: Translation) -> void:
	var en_values := {}
	for key in en_translation.get_message_list():
		var value: String = en_translation.get_message(key)
		if value != key: en_values[value] = true
	var toolbar = _world._toolbar
	var panels := {}
	panels["Audio panel"] = _world._audio_panel.get_child(0)
	panels["Sky panel"] = _world._sky_panel.get_child(0)
	panels["Crash panel"] = _world._crash_reports.panel.get_child(0)
	if _world._updater != null: panels["Update panel"] = _world._updater.panel.get_child(0)
	panels["Music controls"] = toolbar._music_controls
	for label in panels:
		var root_control: Node = panels[label]
		_check(_translate_disabled_effective(root_control), "%s root disables native auto-translation" % label)
		var stray_mode := 0
		var english_texts := 0
		for node in root_control.find_children("*", "Control", true, false):
			if not _translate_disabled_effective(node): stray_mode += 1
			var text_value := ""
			if node is Label: text_value = (node as Label).text
			elif node is Button: text_value = (node as Button).text
			if en_values.has(text_value): english_texts += 1
		_check(stray_mode == 0, "%s children all inherit the Czech boundary (%d stray)" % [label, stray_mode])
		_check(english_texts == 0, "%s holds no English catalog text in English mode (%d)" % [label, english_texts])
	_check(_translate_disabled_effective(toolbar._play_notice) and _translate_disabled_effective(toolbar._save_notice), "Toolbar notices inherit the boundary (every text goes through tr() by hand; Main notices translate at their source since step 2)")
	var atlas = preload("res://scripts/view3d/celestial_atlas_panel.gd").new(null)
	root.add_child(atlas)
	await process_frame
	_check(_translate_disabled_effective(atlas), "Atlas panel root disables native auto-translation")
	atlas.queue_free()
	await process_frame
	var cab_picker = preload("res://scripts/view3d/cab_picker.gd").new()
	root.add_child(cab_picker)
	await process_frame
	_check(_translate_disabled_effective(cab_picker), "Cab picker root disables native auto-translation")
	cab_picker.queue_free()
	await process_frame
	var driving_hud = preload("res://scripts/view3d/driving_hud.gd").new()
	root.add_child(driving_hud)
	await process_frame
	_check(_translate_disabled_effective(driving_hud), "Driving HUD root disables native auto-translation")
	driving_hud.queue_free()
	await process_frame
	var explorer_parent := Control.new()
	root.add_child(explorer_parent)
	var explorer = preload("res://scripts/view3d/sky_explorer.gd").new(null)
	explorer.build(explorer_parent)
	await process_frame
	_check(_translate_disabled_effective(explorer._overlay), "Planetarium overlay disables native auto-translation")
	explorer_parent.queue_free()
	await process_frame
	explorer.free()


## Fitted label width and readable size at tablet (1280x768), phone
## (1200x540) and narrow (430x900) sizes, with every group picker, the
## world menu, the hand menu, the environment panel, the reset dialog
## and the bottom bar itself open in turn. English must stay at or
## above 6 logical px, Czech (the source, already tight on narrow
## screens) at or above 5.
func _locale_overflow_checks(locale: String) -> void:
	var Action = Main.Toolbar.Action
	var toolbar = _world._toolbar
	var old_size := root.size
	var floor_logical := 6.0 if locale == "en" else 5.0
	for size in [Vector2i(1280, 768), Vector2i(1200, 540), Vector2i(430, 900)]:
		root.size = size
		await create_timer(0.25).timeout
		await process_frame
		var panels: Array = []
		for group in toolbar.group_keys(): panels.append(group)
		panels.append(Action.ENVIRONMENT)
		var worst := 99.0
		var worst_label := ""
		var overflow := 0
		var caption_overflow := 0
		for panel_action in panels:
			toolbar.close_menus()
			await process_frame
			toolbar.activate(panel_action)
			await process_frame
			await process_frame
			for action in toolbar._buttons:
				var button = toolbar._buttons[action]
				if button.icon_only or not button.is_visible_in_tree() or button.size.x <= 0.0: continue
				var fitted: int = button.fitted_font_size()
				var logical := float(fitted) / toolbar.ui_scale()
				if logical < worst:
					worst = logical
					worst_label = button.display_label()
				var text_width := ThemeDB.fallback_font.get_string_size(button.display_label(), HORIZONTAL_ALIGNMENT_LEFT, -1, fitted).x
				if text_width > button.size.x - 8.0 * toolbar.ui_scale() + 1.0: overflow += 1
			if panel_action == Action.WORLD:
				var scroll: ScrollContainer = toolbar._settings_scroll
				for caption in toolbar._world_captions:
					if caption.is_visible_in_tree() and caption.get_combined_minimum_size().x > scroll.get_global_rect().size.x + 1.0: caption_overflow += 1
				# The parents subpage tiles fit the same way (the new-world
				# panel is covered by the main loop through group_keys).
				toolbar.activate(Action.PARENTS_MENU)
				await process_frame
				await process_frame
				for action in toolbar._buttons:
					var parents_button = toolbar._buttons[action]
					if parents_button.icon_only or not parents_button.is_visible_in_tree() or parents_button.size.x <= 0.0: continue
					var parents_fitted: int = parents_button.fitted_font_size()
					var parents_logical := float(parents_fitted) / toolbar.ui_scale()
					if parents_logical < worst:
						worst = parents_logical
						worst_label = parents_button.display_label()
					var parents_width := ThemeDB.fallback_font.get_string_size(parents_button.display_label(), HORIZONTAL_ALIGNMENT_LEFT, -1, parents_fitted).x
					if parents_width > parents_button.size.x - 8.0 * toolbar.ui_scale() + 1.0: overflow += 1
				toolbar.activate(Action.MENU_BACK)
				await process_frame
			if panel_action == Action.ENVIRONMENT:
				for env_label in toolbar._environment_labels:
					if env_label.visible and env_label.get_combined_minimum_size().x > toolbar._environment_panel.size.x + 1.0: caption_overflow += 1
		# Hand menu: selecting Hand first, the second tap opens its extras.
		toolbar.close_menus()
		await process_frame
		toolbar.activate(Action.HAND)
		await process_frame
		toolbar.activate(Action.HAND)
		await process_frame
		await process_frame
		for action in toolbar._buttons:
			var hand_button = toolbar._buttons[action]
			if hand_button.icon_only or not hand_button.is_visible_in_tree() or hand_button.size.x <= 0.0: continue
			var hand_fitted: int = hand_button.fitted_font_size()
			var hand_width := ThemeDB.fallback_font.get_string_size(hand_button.display_label(), HORIZONTAL_ALIGNMENT_LEFT, -1, hand_fitted).x
			if hand_width > hand_button.size.x - 8.0 * toolbar.ui_scale() + 1.0: overflow += 1
		_world._select_tool(Action.TRACK)
		# Reset confirmation: message enclosed by its panel, lines fit.
		toolbar.show_reset_confirmation(false, "village")
		await process_frame
		await process_frame
		var reset_fits: bool = toolbar._reset_panel.get_global_rect().encloses(toolbar._reset_message.get_global_rect())
		var reset_font := roundi(18 * toolbar.ui_scale())
		for line in toolbar._reset_message.text.split("\n"):
			if ThemeDB.fallback_font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, reset_font).x > toolbar._reset_message.size.x + 1.0: reset_fits = false
		_check(reset_fits, "The reset confirmation fits its panel at %dx%d (%s)" % [size.x, size.y, locale])
		toolbar.cancel_reset()
		_check(overflow == 0, "No %s label overflows its button at %dx%d (%d overflowing)" % [locale, size.x, size.y, overflow])
		_check(caption_overflow == 0, "No %s section or environment title overflows its panel at %dx%d (%d overflowing)" % [locale, size.x, size.y, caption_overflow])
		_check(worst >= floor_logical, "Smallest %s fitted label at %dx%d stays readable (%.1f logical px, %s)" % [locale, size.x, size.y, worst, worst_label])
	toolbar.close_menus()
	root.size = old_size
	await create_timer(0.25).timeout
	await process_frame


## Minimal pose double for CabPicker.sync (kind/id/color/look only).
class FakePose:
	var kind := ""
	var id := 0
	var color := Color.WHITE
	var look := 0


func _fake_pose(kind: String, id: int) -> FakePose:
	var pose := FakePose.new()
	pose.kind = kind
	pose.id = id
	return pose


func _way_offer(chosen: int, locked: bool, angles: Array) -> Dictionary:
	var exits: Array = []
	for i in angles.size():
		exits.append({"exit": 11 * (i + 1), "angle": float(angles[i])})
	return {"node": 7, "from": 3, "distance": 150.0, "locked": locked, "chosen": chosen, "exits": exits}


func _way_read(vehicle_id: int) -> Dictionary:
	_way_state["reads"] = int(_way_state["reads"]) + 1
	_way_state["last_id"] = vehicle_id
	return (_way_state["offer"] as Dictionary).duplicate(true)


## Fake traffic side of the contract: refuses a locked or off-offer
## exit (wrong node or wrong incoming lane included), otherwise
## records the wish and reports it back as chosen.
func _way_request(vehicle_id: int, node: int, from_key: int, exit_key: int) -> bool:
	(_way_state["requests"] as Array).append([vehicle_id, node, from_key, exit_key])
	var current: Dictionary = _way_state["offer"]
	if current.is_empty() or bool(current.get("locked", false)) or int(current.get("node", -1)) != node or int(current.get("from", -1)) != from_key:
		return false
	for entry in current.get("exits", []):
		if int(entry["exit"]) == exit_key:
			current["chosen"] = exit_key
			return true
	return false


## Choose the Way arrows: visibility matrix, pointer claims (touch and
## mouse, second finger, cancel, locked, stale reuse), choice changes,
## redraw only on change, and no overlap with the other HUD rects for
## 2-5 exits in every layout variant on tablet, phone and narrow
## screens. The offer comes from the injectable provider, so the real
## Stage 1 facade is not needed yet.
func _way_arrows_checks() -> void:
	_way_state = {"reads": 0, "last_id": 0, "requests": [], "offer": {}}
	var old_size := root.size
	_world = await TestSupport.fresh_world(self, _world)
	_world._traffic.set_process(false)
	# The checks below compare light and dark offers: not the device's theme or the clock's.
	_world._set_appearance("light")
	_world._roads.replace([PackedVector2Array([Vector2(100, 400), Vector2(1300, 400)]), PackedVector2Array([Vector2(700, 100), Vector2(700, 700)])])
	_world._roads.prepare_network()
	_world._select_tool(Main.Toolbar.Action.CAR)
	_world._place_car(Vector2(550, 413))
	var car = _world._cars[0]
	car.stopped = true
	var car_id: int = car.get_instance_id()
	_world._select_tool(Main.Toolbar.Action.BUS)
	_world._place_car(Vector2(450, 387))
	var bus = _world._cars[1]
	bus.stopped = true
	var bus_id: int = bus.get_instance_id()
	_world._toolbar.activate(Main.Toolbar.Action.VIEW_3D)
	await _settle()
	var view: ViewMode = _world.view_mode
	var arrows = view._way_arrows
	# The providers must be in before the cab frame: the real facade
	# offers this very crossroads, so one frame through it would show
	# the real arrows and the fade-out would still be visible here.
	view.way_offer_provider = Callable(self, "_way_read")
	view.way_request_provider = Callable(self, "_way_request")
	view.set_mode(ViewMode.CAB, car_id)
	await process_frame
	_check(not arrows.visible, "Way arrows stay hidden with no offer on a road vehicle")
	view.refresh_way_arrows()
	_check(not arrows.visible and int(_way_state["last_id"]) == car_id, "Way arrows poll only the followed vehicle")
	var angles3 := [-1.5708, 0.0, 1.5708]
	_way_state["offer"] = _way_offer(-1, false, angles3)
	view.refresh_way_arrows()
	_check(arrows.visible and arrows.plate_rects().size() == 3, "Way arrows show one plate per exit")
	var rects0: Array = arrows.plate_rects()
	_check(rects0[0].get_center().x < rects0[1].get_center().x and rects0[1].get_center().x < rects0[2].get_center().x, "Way arrows run left to right")
	_check(rects0[0].size.x >= 111.9 and rects0[0].size.y >= 111.9, "Way arrow targets reach 112 logical units on the tablet screen")
	arrows._animate(0.35)
	_check(is_equal_approx(arrows.appear, 1.0), "Way arrows fade and scale fully in within 0.3 s")
	# Poll throttle: the offer is read at most 10x/s, not every frame.
	var reads0 := int(_way_state["reads"])
	view._way_clock = 0.1
	view._sync_way_arrows(0.02)
	_check(int(_way_state["reads"]) == reads0, "Way arrow poll waits out its 0.1 s throttle")
	view._sync_way_arrows(0.09)
	_check(int(_way_state["reads"]) == reads0 + 1, "Way arrow poll reads again after 0.1 s")
	# Redraw only on change: same offer + theme repaints nothing, a
	# theme or choice change repaints once.
	var redraws0: int = arrows.redraw_requests
	for i in 3:
		arrows.set_offer(_way_state["offer"], false)
		view.refresh_way_arrows()
	_check(int(arrows.redraw_requests) == redraws0, "An unchanged way offer and theme repaint no arrow")
	arrows.set_offer(_way_state["offer"], true)
	var redraws_theme: int = arrows.redraw_requests
	arrows.set_offer(_way_state["offer"], true)
	_check(redraws_theme > redraws0 and int(arrows.redraw_requests) == redraws_theme, "A theme change repaints way arrows exactly once")
	arrows.set_offer(_way_state["offer"], false)
	_check(int(arrows.redraw_requests) > redraws_theme, "Returning to the light theme repaints way arrows")
	# Nearly equal angles are spread apart just enough to tell apart.
	_way_state["offer"] = _way_offer(-1, false, [-0.02, 0.0, 0.03])
	view.refresh_way_arrows()
	var shown: Array = arrows.display_angles()
	_check(shown.size() == 3 and float(shown[1]) - float(shown[0]) >= 0.23 and float(shown[2]) - float(shown[1]) >= 0.23, "Nearly equal way angles are spread to a readable separation")
	_way_state["offer"] = _way_offer(-1, false, angles3)
	view.refresh_way_arrows()
	arrows._animate(0.35)
	var left_c: Vector2 = arrows.plate_rect(0).get_center()
	var right_c: Vector2 = arrows.plate_rect(2).get_center()
	# A press on an arrow claims its pointer: the camera never turns
	# under it, and a release outside the arrow chooses nothing.
	view.reset_look()
	_touch(3, true, left_c)
	_check(int(arrows.pointer) == 3 and view._touches.is_empty(), "Touch on a way arrow claims the pointer away from the camera")
	_drag(3, left_c + Vector2(70, 0), Vector2(70, 0))
	_check(is_equal_approx(view._look_yaw, 0.0), "Dragging a claimed way-arrow finger never turns the camera")
	_touch(3, false, left_c + Vector2(0, 160))
	_check(int(arrows.pointer) == -2 and (_way_state["requests"] as Array).is_empty(), "Releasing a way arrow outside it chooses nothing and frees the pointer")
	# A second finger still looks around while the first holds an arrow.
	_touch(3, true, left_c)
	_touch(4, true, Vector2(640, 400))
	_check(view._touches.has(4), "Second finger reaches the camera while the first holds a way arrow")
	_drag(4, Vector2(700, 400), Vector2(60, 0))
	_check(view._look_yaw > 0.05, "Second finger still turns the camera beside a held way arrow")
	_touch(4, false, Vector2(700, 400))
	_touch(3, false, Vector2(640, 400))
	view.reset_look()
	_touch_tap(3, left_c)
	await process_frame
	_check((_way_state["requests"] as Array).size() == 1 and (_way_state["requests"][0] as Array) == [car_id, 7, 3, 11], "Touch tap on the left way arrow requests its exit with node and incoming lane")
	_check(bool(arrows._plates[0].chosen), "The tapped way arrow is marked chosen")
	arrows._animate(0.35)
	_check(bool(arrows._plates[1].dimmed) and not bool(arrows._plates[0].dimmed) and is_equal_approx(float(arrows._plates[1].alpha_now), 1.0) and is_equal_approx(float(arrows._plates[1].modulate.a), 1.0), "Unchosen way arrows step back with muted colours, not permanent alpha")
	_tap(left_c)
	await process_frame
	_check(int(_way_state["offer"]["chosen"]) == 11, "Tapping the chosen way arrow keeps the choice")
	_touch_tap(3, right_c)
	await process_frame
	_check(int(_way_state["offer"]["chosen"]) == 33 and (_way_state["requests"] as Array).size() == 3, "A later tap changes the way choice to the right exit")
	# Mouse: press claims, release outside does nothing.
	var mouse_reqs := (_way_state["requests"] as Array).size()
	_mouse(MOUSE_BUTTON_LEFT, true, left_c)
	_check(int(arrows.pointer) == -1, "Mouse press on a way arrow claims the mouse pointer")
	_mouse(MOUSE_BUTTON_LEFT, false, left_c + Vector2(0, 160))
	_check((_way_state["requests"] as Array).size() == mouse_reqs and int(arrows.pointer) == -2, "Mouse release outside a way arrow chooses nothing")
	# Canceled touch and a fresh press reusing the lost index leave
	# no stuck claim behind.
	_touch(5, true, left_c)
	_touch(5, false, left_c, true)
	_check(int(arrows.pointer) == -2 and (_way_state["requests"] as Array).size() == mouse_reqs, "Canceled touch releases a way arrow without choosing")
	_touch(5, true, left_c)
	_touch(5, true, Vector2(640, 400))
	_check(int(arrows.pointer) == -2 and view._touches.has(5), "A fresh press reusing a lost way-arrow index clears the stale claim")
	_touch(5, false, Vector2(640, 400))
	# Locked: taps are still claimed but choose nothing, calmly.
	_way_state["offer"] = _way_offer(33, true, angles3)
	view.refresh_way_arrows()
	_touch_tap(6, left_c)
	await process_frame
	_check((_way_state["requests"] as Array).size() == mouse_reqs and int(arrows.pointer) == -2, "A locked way offer claims taps but chooses nothing")
	_way_state["offer"] = _way_offer(-1, false, angles3)
	view.refresh_way_arrows()
	arrows._animate(0.35)
	# Stale press across junctions: a finger held while the offer
	# moves to the next junction is dropped (but still swallows its
	# pointer until it lifts); distance/chosen changes at the same
	# junction keep the press.
	view.reset_look()
	var stale_reqs := (_way_state["requests"] as Array).size()
	_touch(7, true, left_c)
	var next_offer := _way_offer(-1, false, angles3)
	next_offer["node"] = 8
	_way_state["offer"] = next_offer
	view.refresh_way_arrows()
	_check(int(arrows.pointer) == 7 and arrows.pressed_index == -1, "A junction change drops the held way press but keeps its pointer claimed")
	_drag(7, left_c + Vector2(60, 0), Vector2(60, 0))
	_check(is_equal_approx(view._look_yaw, 0.0), "A dropped way press still swallows its drag from the camera")
	_touch(7, false, left_c)
	_check((_way_state["requests"] as Array).size() == stale_reqs and int(arrows.pointer) == -2, "Releasing a press dropped by the junction change chooses nothing")
	_way_state["offer"] = _way_offer(22, false, angles3)
	_way_state["offer"]["distance"] = 90.0
	view.refresh_way_arrows()
	arrows._animate(0.35)
	_touch(7, true, left_c)
	_way_state["offer"] = _way_offer(33, false, angles3)
	_way_state["offer"]["distance"] = 60.0
	view.refresh_way_arrows()
	_touch(7, false, left_c)
	await process_frame
	_check((_way_state["requests"] as Array).size() == stale_reqs + 1 and (_way_state["requests"][-1] as Array) == [car_id, 7, 3, 11], "A press survives distance and chosen changes at the same junction")
	# The same node reached by another incoming lane (a short loop
	# back to the junction) is a different junction identity: the
	# held press drops, and the new offer restarts its fade-in.
	_way_state["offer"] = _way_offer(-1, false, angles3)
	view.refresh_way_arrows()
	arrows._animate(0.35)
	_touch(7, true, left_c)
	var other_from := _way_offer(-1, false, angles3)
	other_from["from"] = 4
	_way_state["offer"] = other_from
	view.refresh_way_arrows()
	_check(int(arrows.pointer) == 7 and arrows.pressed_index == -1 and arrows.appear < 0.05, "Same node by another incoming lane drops the held way press")
	_touch(7, false, left_c)
	_check((_way_state["requests"] as Array).size() == stale_reqs + 1 and int(arrows.pointer) == -2, "Releasing a press dropped by the incoming-lane change chooses nothing")
	_way_state["offer"] = _way_offer(-1, false, angles3)
	view.refresh_way_arrows()
	arrows._animate(0.35)
	# Visibility matrix: landscape hides, chase (still CAB mode) shows,
	# pause and preparing hide and clear any held pointer, a popover
	# opening and Free Drive hide at once, and non-road subjects never
	# reach the provider.
	view.set_mode(ViewMode.LANDSCAPE)
	view._sync_way_arrows(0.2)
	_check(not arrows.visible, "Way arrows hide in the landscape view")
	view.set_mode(ViewMode.CAB, car_id)
	view.refresh_way_arrows()
	_check(arrows.visible, "Way arrows return in the cab")
	var chase_before: bool = _world.chase_camera
	view.toggle_chase()
	await process_frame
	view.refresh_way_arrows()
	_check(arrows.visible and _world.chase_camera != chase_before, "Way arrows stay visible in the chase camera")
	view.toggle_chase()
	await process_frame
	view.refresh_way_arrows()
	_touch(3, true, left_c)
	_world.set_simulation_paused(true)
	view._sync_way_arrows(0.2)
	_check(not arrows.visible and int(arrows.pointer) == -2, "Pausing hides way arrows and drops the held pointer")
	_touch(3, false, left_c)
	_world.set_simulation_paused(false)
	view.refresh_way_arrows()
	_check(arrows.visible, "Way arrows return after the pause")
	view.preparing = true
	view._sync_way_arrows(0.2)
	var preparing_hidden: bool = not arrows.visible
	view.preparing = false
	view.refresh_way_arrows()
	_check(preparing_hidden and arrows.visible, "Way arrows hide while preparing and return after")
	_touch(3, true, left_c)
	view._toggle_env_panel()
	var env_hidden: bool = not arrows.visible and int(arrows.pointer) == -2
	view._toggle_env_panel()
	_touch(3, false, left_c)
	view.refresh_way_arrows()
	_check(env_hidden and arrows.visible, "Opening the Environment popover hides way arrows and drops the pointer")
	view._toggle_cab_picker()
	await process_frame
	var picker_hidden: bool = not arrows.visible
	if is_instance_valid(view._cab_picker):
		view._cab_picker.close()
	await process_frame
	view.refresh_way_arrows()
	_check(picker_hidden and arrows.visible, "Opening the cab picker hides way arrows")
	var loco_reads_before := int(_way_state["reads"])
	view._subject_kind = "locomotive"
	view._sync_way_arrows(0.2)
	_check(arrows.visible and int(_way_state["reads"]) == loco_reads_before + 1, "Way arrows poll a locomotive subject like a road vehicle")
	for kind in ["boat", "person", ""]:
		var reads_before := int(_way_state["reads"])
		view._subject_kind = kind
		view._sync_way_arrows(0.2)
		_check(not arrows.visible and int(_way_state["reads"]) == reads_before, "Way arrows never poll a %s subject" % (kind if kind != "" else "kindless"))
	view._subject_kind = "car"
	view.refresh_way_arrows()
	_touch(3, true, left_c)
	view._wheel_button.pressed.emit()
	await process_frame
	var free_hidden: bool = not arrows.visible and int(arrows.pointer) == -2 and view._free_drive_active()
	_touch(3, false, left_c)
	_world.request_free_drive_stop(false)
	await process_frame
	await process_frame
	_world.set_chase_camera(chase_before)
	view.refresh_way_arrows()
	_check(free_hidden and arrows.visible, "Free Drive hides way arrows and drops the pointer; handback shows them again")
	# Switching the followed vehicle mid-press drops the claim and the
	# next poll asks for the new subject only.
	_touch(3, true, left_c)
	view.set_mode(ViewMode.CAB, bus_id)
	_check(int(arrows.pointer) == -2 and not arrows.visible, "Switching the followed vehicle drops the way-arrow pointer")
	_touch(3, false, left_c)
	view.refresh_way_arrows()
	_check(arrows.visible and int(_way_state["last_id"]) == bus_id, "Way arrows poll the newly followed bus")
	view.set_mode(ViewMode.CAB, car_id)
	view.refresh_way_arrows()
	arrows._animate(0.35)
	# Fade-out when the offer ends: the last plates stay drawn (but
	# are not hittable) until the fade completes about 0.3 s later,
	# and the next offer fades back in from zero.
	_way_state["offer"] = {}
	view.refresh_way_arrows()
	_check(arrows.visible and arrows._plates[0].visible and arrows.plate_rects().size() == 3 and arrows.hit_index(left_c) == -1, "Fading-out way arrows stay drawn but are not hittable")
	arrows._animate(0.15)
	var fading: bool = arrows.visible and arrows.appear > 0.05 and arrows.appear < 0.95
	arrows._animate(0.2)
	_check(fading and not arrows.visible, "Way arrows fade out over about 0.3 s when the offer ends")
	_way_state["offer"] = _way_offer(-1, false, angles3)
	view.refresh_way_arrows()
	_check(arrows.visible and arrows.appear < 0.05, "Way arrows fade back in from zero on the next offer")
	arrows._animate(0.35)
	_check(not arrows._anim_pending, "Settled way arrows no longer touch their plates in _animate")
	# A new junction never morphs the old plates: arriving during a
	# fade-out or replacing the offer directly both restart at zero,
	# while the same junction re-offered mid-fade resumes.
	_way_state["offer"] = {}
	view.refresh_way_arrows()
	arrows._animate(0.1)
	var mid_appear: float = arrows.appear
	var node9 := _way_offer(-1, false, angles3)
	node9["node"] = 9
	_way_state["offer"] = node9
	view.refresh_way_arrows()
	_check(mid_appear > 0.3 and arrows.appear < 0.05, "A new junction during fade-out starts a fresh fade-in")
	arrows._animate(0.35)
	var node10 := _way_offer(-1, false, angles3)
	node10["node"] = 10
	_way_state["offer"] = node10
	view.refresh_way_arrows()
	_check(arrows.appear < 0.05, "Direct junction replacement restarts the fade-in instead of morphing")
	arrows._animate(0.35)
	_way_state["offer"] = {}
	view.refresh_way_arrows()
	arrows._animate(0.1)
	_way_state["offer"] = node10.duplicate(true)
	view.refresh_way_arrows()
	_check(arrows.appear > 0.3, "The same junction re-offered mid fade-out resumes its fade")
	arrows._animate(0.35)
	# Overlap matrix: the fan, 2-7 exits (never dropped: the layout
	# shrinks or wraps), tablet/phone/narrow. Targets stay at least
	# 88 logical units where the screen allows and never below 64,
	# inside the screen, clear of each other, of the toolbar band,
	# the Environment button, the sky entry star and the bottom HUD row.
	var angle_sets := [
		[-1.5708, 1.5708],
		[-1.5708, 0.0, 1.5708],
		[-2.0, -0.7, 0.2, 1.4],
		[-2.2, -1.2, -0.2, 0.5, 1.8],
		[-2.2, -1.2, -0.2, 0.5, 1.2, 1.9],
		[-2.2, -1.5, -0.8, -0.1, 0.6, 1.3, 2.0],
	]
	for screen in [Vector2i(1280, 768), Vector2i(1200, 540), Vector2i(430, 900)]:
		for angles in angle_sets:
			root.size = screen
			await process_frame
			await process_frame
			view._resize()
			_way_state["offer"] = _way_offer(-1, false, angles)
			view.refresh_way_arrows()
			arrows._animate(0.35)
			var prects: Array = arrows.plate_rects()
			# The game stretches canvas items with aspect expand, so
			# rects live in logical units: the visible rect is the
			# logical size and sizes scale by logical/window width.
			var logical: Vector2 = root.get_visible_rect().size
			var ui_scale: float = logical.x / float(screen.x)
			var min_target: float = (88.0 if screen.x >= 1200 else 64.0) * ui_scale - 0.5
			var viewport_rect := Rect2(Vector2.ZERO, logical)
			var ok: bool = prects.size() == angles.size()
			var blocked: Array = []
			if show_toolbar_blocked(view):
				blocked.append(Rect2(0, 0, logical.x, _world._toolbar.home_rect().end.y))
			if view._env_button.visible:
				blocked.append(view._env_button.get_global_rect())
			if view._explorer != null and view._explorer._entry_visible and view._explorer.entry_rect().size.x > 0.0:
				blocked.append(view._explorer.entry_rect())
			if view._hud_bottom_top > 0.0 and view._hud_bottom_top < logical.y:
				blocked.append(Rect2(0, view._hud_bottom_top, logical.x, logical.y - view._hud_bottom_top))
			for r in prects:
				ok = ok and r.size.x >= min_target and r.size.y >= min_target
				if screen.y == 540:
					# Short phone: the fan is capped to a share of
					# the height so it cannot eat the road view.
					ok = ok and r.size.y <= 0.17 * logical.y + 0.5
				elif screen.x >= 1200:
					ok = ok and r.size.x >= 111.5 * ui_scale and r.size.y >= 111.5 * ui_scale
				ok = ok and viewport_rect.encloses(r)
				for b in blocked:
					ok = ok and not r.intersects(b)
			for a in prects.size():
				for b in range(a + 1, prects.size()):
					ok = ok and not prects[a].intersects(prects[b])
			_check(ok, "Way arrows with %d exits clear tablet/phone/narrow HUD at %s (rects %s, blocked %s)" % [angles.size(), str(screen), str(prects), str(blocked)])
	# The sky entry star can appear after the last layout (its
	# refresh runs per frame, with no resize): the arrows must move
	# clear of it on the narrow screen without any resize.
	root.size = Vector2i(430, 900)
	await process_frame
	await process_frame
	view._resize()
	_way_state["offer"] = _way_offer(-1, false, angles3)
	view.refresh_way_arrows()
	arrows._animate(0.35)
	var before_star: Array = arrows.plate_rects()
	# Put the star rect over the rightmost plate (where it lands on
	# a real narrow screen) and let it appear: the blocked-rect sync
	# must re-lay the fan clear of it with no resize. The explorer's
	# own rect is restored right after.
	var saved_entry: Rect2 = view._explorer.entry_rect()
	var star_rect := Rect2(before_star[before_star.size() - 1].position + Vector2(20, 20), Vector2(60, 60))
	view._explorer._rects["entry"] = star_rect
	view._explorer._entry_visible = true
	view._sync_way_blocked()
	var after_star: Array = arrows.plate_rects()
	var hits_star := false
	for r in after_star:
		hits_star = hits_star or r.intersects(star_rect)
	_check(not hits_star and before_star != after_star, "Sky entry star appearing after layout re-lays way arrows clear of it (before %s, after %s, star %s)" % [str(before_star), str(after_star), str(star_rect)])
	view._explorer._rects["entry"] = saved_entry
	view._explorer._entry_visible = false
	view._sync_way_blocked()
	root.size = old_size
	await process_frame
	view._resize()
	await _way_breathing_checks(view, car_id)
	await _way_gap_checks(view, car_id, bus_id)
	view.way_offer_provider = Callable()
	view.way_request_provider = Callable()
	_way_state["offer"] = {}
	view.refresh_way_arrows()
	_check_input_clean(view, "way arrows")


## An offer of junction `node` with the intended exit and the seconds left to it.
func _way_next(node: int, intended: int, seconds: float, angles := [-1.5708, 0.0, 1.5708], locked := false, chosen := -1) -> Dictionary:
	var offer := _way_offer(chosen, locked, angles)
	offer["node"] = node
	offer["intended"] = intended
	offer["seconds"] = seconds
	return offer


func _way_show(view: ViewMode, offer: Dictionary) -> void:
	_way_state["offer"] = offer
	view.refresh_way_arrows()


## Runs the arrows' own frames by hand, `seconds` of them in small steps.
func _way_run(view: ViewMode, seconds: float) -> void:
	var left := seconds
	while left > 0.0001:
		view._way_arrows._process(minf(0.05, left))
		left -= 0.05


func _way_glows(view: ViewMode) -> Array:
	return view._way_arrows._plates.slice(0, view._way_arrows._exits.size()).map(func(plate): return plate.halo.modulate.a)


## The arrow of the vehicle's own intention breathes while the choice is open, and only it.
func _way_breathing_checks(view: ViewMode, car_id: int) -> void:
	var arrows = view._way_arrows
	arrows.set_process(false)
	view.set_mode(ViewMode.CAB, car_id)
	arrows.hide_now()
	_way_show(view, _way_next(20, 22, 4.0))
	var rects: Array = arrows.plate_rects()
	_way_run(view, 0.35)
	var lows := [9.0, 9.0, 9.0]
	var highs := [-9.0, -9.0, -9.0]
	var samples: Array = []
	for step in 32:
		arrows._process(0.1)
		var glows := _way_glows(view)
		samples.append(glows[1])
		for i in 3:
			lows[i] = minf(lows[i], glows[i])
			highs[i] = maxf(highs[i], glows[i])
	_check(lows[0] == 0.0 and highs[0] == 0.0 and lows[2] == 0.0 and highs[2] == 0.0 and absf(lows[1] - arrows.GLOW_LOW) < 0.05 and absf(highs[1] - arrows.GLOW_HIGH) < 0.05, "Only the intended way arrow breathes, between a faint and a full warm glow (lows %s, highs %s)" % [str(lows), str(highs)])
	var periodic := true
	var steps_small := true
	for i in 16: periodic = periodic and absf(samples[i] - samples[i + 16]) < 0.02
	for i in 31: steps_small = steps_small and absf(samples[i + 1] - samples[i]) < 0.2
	_check(periodic and steps_small, "A breath of the way arrow takes 1.6 s and never flashes (%s)" % str(samples.slice(0, 17)))
	var opaque: bool = arrows._plates.slice(0, 3).all(func(plate): return plate.modulate.a == 1.0 and not plate.dimmed and not plate.chosen)
	_check(opaque and arrows.plate_rects() == rects and arrows._plates[1].scale == Vector2.ONE, "Breathing leaves the plates opaque and their touch targets as they were")
	# Transform and modulate only: no plate and no glow is drawn again while it breathes.
	await process_frame
	await process_frame
	var draws := [0]
	var count := func(): draws[0] += 1
	for plate in arrows._plates:
		plate.draw.connect(count)
		plate.halo.draw.connect(count)
	for step in 40: arrows._process(0.05)
	await process_frame
	await process_frame
	var quiet: int = draws[0]
	arrows.set_offer(_way_state["offer"], true)
	await process_frame
	await process_frame
	var themed: int = draws[0]
	arrows.set_offer(_way_state["offer"], false)
	for plate in arrows._plates:
		plate.draw.disconnect(count)
		plate.halo.draw.disconnect(count)
	_check(quiet == 0 and themed >= 6, "A breathing way arrow is never redrawn, while a theme change redraws (%d, then %d)" % [quiet, themed])
	# A changed intention moves the glow softly to the other arrow, with no repaint.
	var requests: int = arrows.redraw_requests
	_way_show(view, _way_next(20, 33, 3.6))
	arrows._process(0.05)
	var between := _way_glows(view)
	_way_run(view, 0.5)
	var after := _way_glows(view)
	_check(between[1] > 0.0 and between[2] > 0.0 and between[2] < 0.3 and after[1] == 0.0 and after[2] > 0.1 and arrows.redraw_requests == requests, "A changed intention moves the glow softly to the other way arrow (%s, then %s)" % [str(between), str(after)])
	# A tap on the breathing arrow ends the breathing and turns it gold.
	var requests_before := (_way_state["requests"] as Array).size()
	_touch_tap(3, arrows.plate_rect(2).get_center())
	_way_run(view, 0.5)
	_check((_way_state["requests"] as Array).size() == requests_before + 1 and arrows._plates[2].chosen and _way_glows(view) == [0.0, 0.0, 0.0] and not arrows._glow_pending, "Tapping the breathing way arrow turns it gold and ends the breathing (%s)" % str(_way_glows(view)))
	# Another arrow chosen: the intended one does not glow either.
	_way_show(view, _way_next(21, 22, 4.0, [-1.5708, 0.0, 1.5708], false, 11))
	_way_run(view, 1.0)
	_check(_way_glows(view) == [0.0, 0.0, 0.0] and arrows._plates[1].dimmed, "With another way arrow chosen nothing breathes")
	# Locked with nothing chosen: the intended arrow keeps a steady glow, the others step back.
	_way_show(view, _way_next(22, 22, 4.0))
	_way_run(view, 0.4)
	_way_show(view, _way_next(22, 22, 1.0, [-1.5708, 0.0, 1.5708], true))
	_way_run(view, 0.6)
	var steady := _way_glows(view)
	_way_run(view, 0.7)
	_check(steady == _way_glows(view) and is_equal_approx(steady[1], arrows.GLOW_STEADY) and steady[0] == 0.0 and steady[2] == 0.0 and not arrows._glow_pending, "A locked way offer with nothing chosen keeps a steady glow on the intended arrow (%s)" % str(steady))
	_check(not arrows._plates[1].dimmed and arrows._plates[0].dimmed and arrows._plates[2].dimmed, "Only the other way arrows step back from a locked intention")
	_way_show(view, _way_next(23, -1, 1.0, [-1.5708, 0.0, 1.5708], true))
	_way_run(view, 0.6)
	_check(_way_glows(view) == [0.0, 0.0, 0.0] and arrows._plates.slice(0, 3).all(func(plate): return plate.dimmed), "A locked way offer with an unknown intention glows nowhere")
	arrows.hide_now()
	arrows.set_process(true)


## The quiet gap between the arrows of a passed junction and those of the next one.
func _way_gap_checks(view: ViewMode, car_id: int, bus_id: int) -> void:
	var arrows = view._way_arrows
	arrows.set_process(false)
	view.set_mode(ViewMode.CAB, car_id)
	arrows.hide_now()
	var wide := [-1.5708, 0.0, 1.5708]
	var two := [-0.8, 0.8]
	_way_show(view, _way_next(30, 22, 4.0))
	_check(arrows.visible and int(arrows.offer.get("node", -1)) == 30, "Following starts with no gap before the first way arrows")
	_way_run(view, 0.4)
	var point: Vector2 = arrows.plate_rect(0).get_center()
	var next := _way_next(31, 11, 4.0, two)
	var requests := (_way_state["requests"] as Array).size()
	_touch(7, true, point)
	_way_show(view, next)
	_check(arrows.offer.is_empty() and arrows.hit_index(point) == -1 and int(arrows.pointer) == -2 and arrows.plate_rects().size() == 3 and arrows._plates[0].angle == -1.5708, "The passed junction's arrows fade out as they were, not turned into the next one")
	_touch(7, false, point)
	_way_run(view, 0.35)
	var gone: bool = not arrows.visible
	_way_show(view, next)
	_touch(8, true, point)
	var unclaimed: bool = int(arrows.pointer) == -2 and view._touches.has(8)
	_touch(8, false, point)
	view.reset_look()
	_check(gone and unclaimed and (_way_state["requests"] as Array).size() == requests, "Nothing is hittable or claims a finger in the gap")
	_way_run(view, 0.65)
	_way_show(view, next)
	var still: bool = not arrows.visible
	_way_run(view, 0.2)
	_way_show(view, next)
	_check(still and arrows.visible and int(arrows.offer.get("node", -1)) == 31 and arrows.appear < 0.05 and arrows.plate_rects().size() == 2, "The next junction's arrows appear after a gap of about 0.8 s")
	# Short of time, the gap ends.
	_way_run(view, 0.4)
	_way_show(view, _way_next(32, 22, 2.8))
	_way_run(view, 0.4)
	_way_show(view, _way_next(32, 22, 2.6))
	var held: bool = not arrows.visible
	_way_show(view, _way_next(32, 22, 2.5))
	_check(held and arrows.visible and int(arrows.offer.get("node", -1)) == 32, "The gap is cut short when the next junction is 2.5 s away")
	_way_run(view, 0.4)
	_way_show(view, _way_next(33, 22, 1.5, two))
	_check(arrows.visible and int(arrows.offer.get("node", -1)) == 33 and arrows.appear < 0.05, "A junction close behind replaces the arrows at once, fading in afresh")
	# Nothing on offer in between counts into the gap.
	_way_run(view, 0.4)
	_way_show(view, {})
	_way_run(view, 1.2)
	_way_show(view, _way_next(34, 22, 4.0))
	_check(arrows.visible and int(arrows.offer.get("node", -1)) == 34, "Arrows gone for a while already need no more gap")
	# The same junction and approach returning waits for nothing.
	_way_run(view, 0.4)
	_way_show(view, _way_next(35, 22, 4.0))
	_way_run(view, 0.5)
	_way_show(view, _way_next(34, 22, 3.5))
	_check(arrows.visible and int(arrows.offer.get("node", -1)) == 34, "The same junction coming back during the gap shows at once")
	_way_run(view, 0.4)
	_way_show(view, {})
	_way_run(view, 0.1)
	_way_show(view, _way_next(34, 22, 3.5))
	_check(arrows.visible and arrows.appear > 0.3, "The same junction coming back mid fade-out resumes with no gap")
	# hide_now, a pause, the picker, another vehicle and another view all forget the junction.
	var forgot: Array = []
	for how in ["hide_now", "pause", "picker", "vehicle", "view"]:
		view.set_mode(ViewMode.CAB, car_id)
		arrows.hide_now()
		_way_show(view, _way_next(40, 22, 4.0))
		_way_run(view, 0.4)
		# Faded out already, so that only the memory of the junction is left to drop.
		_way_show(view, {})
		_way_run(view, 0.4)
		var remembered: bool = arrows.remembers_junction() and not arrows.visible
		match how:
			"hide_now":
				arrows.hide_now()
			"pause":
				_world.set_simulation_paused(true)
				view._sync_way_arrows(0.2)
				_world.set_simulation_paused(false)
			"picker":
				view._toggle_cab_picker()
				await process_frame
				view._sync_way_arrows(0.2)
				if is_instance_valid(view._cab_picker): view._cab_picker.close()
				await process_frame
			"vehicle":
				view.set_mode(ViewMode.CAB, bus_id)
			"view":
				view.set_mode(ViewMode.LANDSCAPE)
				view.set_mode(ViewMode.CAB, car_id)
		_way_show(view, _way_next(41, 22, 4.0))
		if not (remembered and arrows.visible and int(arrows.offer.get("node", -1)) == 41): forgot.append(how)
	_check(forgot.is_empty(), "No gap follows hide_now, a pause, the picker, another vehicle or another view (failed: %s)" % str(forgot))
	view.set_mode(ViewMode.CAB, car_id)
	var chase: bool = _world.chase_camera
	# A cab/chase switch keeps the arrows on offer as they are...
	arrows.hide_now()
	_way_show(view, _way_next(50, 22, 4.0))
	_way_run(view, 0.4)
	view.toggle_chase()
	_check(_world.chase_camera != chase and arrows.visible and arrows.appear == 1.0 and int(arrows.offer.get("node", -1)) == 50, "A cab/chase switch keeps the way arrows on offer")
	# ...but neither a pending gap nor a passed junction survives it.
	var next_after_switch := _way_next(51, 22, 4.0)
	_way_show(view, next_after_switch)
	var pending: bool = arrows.offer.is_empty() and arrows.visible
	view.toggle_chase()
	_way_show(view, next_after_switch)
	_check(pending and arrows.visible and int(arrows.offer.get("node", -1)) == 51, "A cab/chase switch ends a pending gap between way arrows")
	_way_run(view, 0.4)
	_way_show(view, {})
	_way_run(view, 0.4)
	view.toggle_chase()
	_way_show(view, _way_next(52, 22, 4.0))
	_check(arrows.visible and int(arrows.offer.get("node", -1)) == 52, "A cab/chase switch forgets the junction passed")
	if _world.chase_camera != chase: view.toggle_chase()
	# A U-turn made by hand forgets the junction and reads the new offer at once; a refused
	# one changes nothing.
	_way_run(view, 0.4)
	var car = _world._cars.filter(func(other): return other.get_instance_id() == car_id)[0]
	var heading: int = car.direction
	_way_state["offer"] = _way_next(53, 22, 4.0)
	view._turn_button.pressed.emit()
	_check(car.direction == -heading and arrows.visible and int(arrows.offer.get("node", -1)) == 53, "A U-turn by hand shows the way arrows of the road ahead with no gap")
	_way_run(view, 0.4)
	_way_state["offer"] = _way_next(54, 22, 4.0)
	view.refresh_way_arrows()
	car.turn = {"distance": 0.0}
	view._turn_button.pressed.emit()
	car.turn = {}
	view.refresh_way_arrows()
	_check(car.direction == -heading and arrows.offer.is_empty(), "A refused U-turn leaves the gap between way arrows running")
	# A theme change while nothing is applied (an empty or a held poll) still repaints the
	# plates and their glow when the same offer returns.
	for between in ["empty", "gap"]:
		arrows.hide_now()
		var same := _way_next(60, 22, 4.0)
		arrows.set_offer(same, false)
		_way_run(view, 0.4)
		arrows.set_offer({} if between == "empty" else _way_next(61, 22, 4.0), true)
		var held_back: bool = arrows.offer.is_empty()
		arrows.set_offer(same, true)
		var painted: bool = arrows._plates.slice(0, 3).all(func(plate): return plate.dark and plate.halo.dark)
		_check(held_back and painted, "Way arrows returning after a theme change in an %s poll take the new colours" % between)
	arrows.hide_now()
	arrows.set_process(true)


## End to end through the real facade (no injected provider): a
## real AI car in the cab, the real offer of the crossroads ahead,
## a press and release on the right-hand arrow through `_input`
## sets `car.way`; switching to Free Drive in between hides the
## arrows and clears the wish, handback brings both back; the car
## then steps through the junction, leaves by the wished road and
## the arrows fade out behind it.
func _way_arrows_e2e_checks() -> void:
	var old_size := root.size
	_world = await TestSupport.fresh_world(self, _world)
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(100, 400), Vector2(1300, 400)]), PackedVector2Array([Vector2(700, 100), Vector2(700, 700)])])
	_world._roads.prepare_network()
	_world._select_tool(Main.Toolbar.Action.CAR)
	_world._place_car(Vector2(350, 413))
	var car = _world._cars[0]
	car.stopped = true
	var car_id: int = car.get_instance_id()
	_world._toolbar.activate(Main.Toolbar.Action.VIEW_3D)
	await _settle()
	var view: ViewMode = _world.view_mode
	var arrows = view._way_arrows
	view.set_mode(ViewMode.CAB, car_id)
	await process_frame
	for i in 60:
		view._sync_way_arrows(0.11)
		if arrows.visible:
			break
		await process_frame
	var offer: Dictionary = _world.vehicle_way(car_id)
	_check(arrows.visible and not offer.is_empty() and int(arrows.offer.get("node", -1)) == int(offer.get("node", -1)) and (arrows.offer.get("exits", []) as Array).size() == 3, "Real facade offer shows way arrows in the cab (offer %s)" % str(offer))
	arrows._animate(0.35)
	# The wished exit is the right-hand arm (south, angle about
	# +PI/2 heading east); its plate is the one sorted last.
	var right_exit := -1
	for entry in offer.get("exits", []):
		if absf(float(entry["angle"]) - PI * 0.5) < 0.2:
			right_exit = int(entry["exit"])
	var right_index := -1
	for i in (arrows.offer.get("exits", []) as Array).size():
		if int(arrows.offer["exits"][i]["exit"]) == right_exit:
			right_index = i
	_check(right_exit >= 0 and right_index >= 0, "Real offer lists the right-hand exit (offer %s)" % str(offer))
	var right_centre: Vector2 = arrows.plate_rect(right_index).get_center()
	_touch_tap(3, right_centre)
	await process_frame
	_check(not car.way.is_empty() and int(car.way.get("exit", -1)) == right_exit and int(car.way.get("node", -1)) == int(offer.get("node", -1)), "Press and release on the real way arrow sets car.way (way %s)" % str(car.way))
	_check(int(_world.vehicle_way(car_id).get("chosen", -1)) == right_exit, "Real facade reports the wished exit as chosen")
	# Free Drive in the middle: arrows gone at once, wish cleared.
	_tap(view._wheel_button.get_global_rect().get_center())
	await process_frame
	await process_frame
	view._sync_way_arrows(0.2)
	_check(not arrows.visible and bool(car.free_drive) and car.way.is_empty(), "Switching to Free Drive hides way arrows and clears the wish (free_drive %s, way %s)" % [str(car.free_drive), str(car.way)])
	_world.request_free_drive_stop(false)
	await process_frame
	await process_frame
	for i in 60:
		view._sync_way_arrows(0.11)
		if arrows.visible:
			break
		await process_frame
	_check(not car.free_drive and car.way.is_empty() and arrows.visible, "Handback ends Free Drive and the way arrows return (way %s)" % str(car.way))
	arrows._animate(0.35)
	right_centre = arrows.plate_rect(right_index).get_center()
	_touch_tap(3, right_centre)
	await process_frame
	_check(int(car.way.get("exit", -1)) == right_exit, "After handback a tap on the way arrow sets the wish again (way %s)" % str(car.way))
	# Step the real AI car through the junction by the wished road.
	car.stopped = false
	var wish_kept := false
	var left_by := false
	for step_i in 30 * 60:
		_world._traffic.step(1.0 / 60)
		if step_i % 6 == 5:
			view._sync_way_arrows(1.0 / 60)
			arrows._animate(1.0 / 60)
		if int(car.way.get("exit", -1)) == right_exit:
			wish_kept = true
		if car.turn.is_empty() and car.position.y > 580.0 and absf(car.position.x - 700.0) < 80.0:
			left_by = true
			break
	_check(left_by and wish_kept, "Vehicle steps through the junction and leaves by the wished road (at %s, way %s)" % [str(car.position), str(car.way)])
	_check(car.way.is_empty(), "The wish ends once the vehicle has taken its exit (way %s)" % str(car.way))
	for i in 30:
		view._sync_way_arrows(0.11)
		arrows._animate(0.05)
		await process_frame
		if not arrows.visible:
			break
	_check(not arrows.visible, "Way arrows fade out after the vehicle leaves by the wished road")
	root.size = old_size
	await process_frame
	_check_input_clean(view, "way arrows e2e")


## The same arrows for a followed train: a real switch on a built
## railway, the real facade offer in the cab (also without auto_drive),
## a tap on the branch arrow sets the switch by hand, and turning the
## train round by the cab button refreshes the offer away.
func _train_way_arrows_e2e_checks() -> void:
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
	var train := Main.Train.new()
	train.network = _world._network
	train.setup(stem, Color.RED, 2)
	_world._train_layer.add_child(train)
	_world._trains.append(train)
	train.set_process(false)
	train.park_at(192.0)
	var loco_id: int = train.cars[0].get_instance_id()
	_world._toolbar.activate(Main.Toolbar.Action.VIEW_3D)
	await _settle()
	var view = _world.view_mode
	var arrows = view._way_arrows
	view.set_mode(ViewMode.CAB, loco_id)
	await process_frame
	for i in 60:
		view._sync_way_arrows(0.11)
		if arrows.visible:
			break
		await process_frame
	var offer: Dictionary = _world.vehicle_way(loco_id)
	_check(arrows.visible and not offer.is_empty() and int(offer.get("node", -1)) == junction.get_instance_id() and (offer.get("exits", []) as Array).size() == 2, "Train in the cab is offered the switch arrows without auto_drive (offer %s)" % str(offer))
	_check(view._way_arrows_eligible(), "Train cab is eligible for the way arrows")
	arrows._animate(0.35)
	var branch_index := -1
	for i in (arrows.offer.get("exits", []) as Array).size():
		if int(arrows.offer["exits"][i]["exit"]) == 2:
			branch_index = i
	_check(branch_index >= 0, "Branch arrow plate exists for the train (offer %s)" % str(arrows.offer))
	var branch_centre: Vector2 = arrows.plate_rect(branch_index).get_center()
	_touch_tap(3, branch_centre)
	await process_frame
	_check(junction.selected == 2 and junction.by_hand, "Tap on the branch arrow sets the switch by hand (selected %d)" % junction.selected)
	_check(int(_world.vehicle_way(loco_id).get("chosen", -1)) == 2, "Real facade reports the branch as chosen for the train")
	view._turn_vehicle()
	await process_frame
	await process_frame
	view._sync_way_arrows(0.2)
	_check(_world.vehicle_way(loco_id).is_empty(), "Turning the train round refreshes the offer away")
	_check_input_clean(view, "train way arrows e2e")


func show_toolbar_blocked(view) -> bool:
	return view.show_game_toolbar and _world._toolbar != null and _world._toolbar.visible


func _truck_cab() -> void:
	# Use game history so a manual season change notifies the live view.
	_world = await TestSupport.fresh_world(self, _world, true)
	_world._set_season("summer")
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(100, 400), Vector2(1200, 400)])])
	_world._select_tool(Main.Toolbar.Action.TRUCK)
	_world._place_car(Vector2(500, 413))
	var truck := _world._cars[0]
	var id := truck.get_instance_id()
	truck.stopped = true
	for slot in truck.seats:
		var crate := Main.Cargo.new()
		slot.add_child(crate)
		slot.load_item = crate
		_world._cargo.append(crate)
	_world._toolbar.activate(Main.Toolbar.Action.VIEW_3D)
	await _settle()
	var mode: ViewMode = _world.view_mode
	var view := mode.view
	var model: Node3D = view.models[id]
	_check(view.model_lod_enabled and model.has_meta("lod_level") and mode._cab_picker._buttons.has(id), "The truck appears in the cab picker with LOD on")
	var levels := []
	for lod in 3:
		var mesh: Mesh = view.model_lod.mesh(truck.kind, truck.color, lod).mesh
		levels.append(mesh.surface_get_array_len(0))
	_check(levels[0] > levels[1] and levels[1] > levels[2], "Each truck LOD simplifies the shared road model")
	var summer: Mesh = view.model_lod.mesh(truck.kind, truck.color, 0).mesh
	_world._set_season("winter")
	await process_frame # Let ViewMode start the sliced rebuild.
	await _settle()
	model = view.models[id]
	var snowy: Mesh = view.model_lod.mesh(truck.kind, truck.color, 0).mesh
	_check(view.season == "winter" and snowy.get_aabb().end.y > summer.get_aabb().end.y and model.get_child(0).mesh == view.model_lod.mesh(truck.kind, truck.color, model.get_meta("lod_level")).mesh, "Winter replaces the live truck with its snow-capped LOD")
	var cab := model.to_global(Vector3(0.33, 0.8, 0))
	var screen := view.camera.unproject_position(cab) * (mode.container.size * mode.container.scale) / Vector2(mode.viewport.size)
	_tap(mode.container.position + screen)
	_check(mode.mode == ViewMode.CAB and mode.subject_id == id, "A landscape tap on the rendered cab selects the loaded truck")
	mode.set_mode(ViewMode.LANDSCAPE)
	await _settle()
	var builds := view.geometry_builds
	for i in 2:
		var load_model: Node3D = view.payloads[_world._cargo[i].get_instance_id()]
		var local := model.to_local(load_model.global_position)
		_check(load_model.visible and absf(local.y - WorldView.Actors.BED_HEIGHT) < 0.001 and absf(local.x - truck.seats[i].position.x * WorldView.SCALE) < 0.001, "Live crate %d sits on the bed" % i)
	var item := _world._cargo[0]
	truck.seats[0].load_item = null
	item.place(_world._cargo_layer, Vector2(400, 500), false)
	view.sync()
	_check(view.geometry_builds == builds and view.models[id] == model and view.payloads[item.get_instance_id()].position.y < 0.1, "Unloading updates the crate without rebuilding the scene or truck")
	mode._cab_picker._choose(id)
	await _settle()
	_check(mode.subject_id == id and mode._wheel_button.visible, "Selecting a truck offers the Free Drive wheel")
	_tap(mode._wheel_button.get_global_rect().get_center())
	await _settle()
	_check(truck.free_drive and not mode._driving_hud._door_button.visible and mode._driving_hud._cargo_button.visible, "The truck HUD has Cargo instead of bus doors")
	_world.request_free_drive_stop()


func _free_drive_bus_controls() -> void:
	_world = await TestSupport.fresh_world(self, _world)
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(100, 400), Vector2(1300, 400)])])
	_world._traffic.adopt_network()
	for x in [480, 900]:
		var stop := Main.BusStop.new()
		stop.world = _world
		_world.add_child(stop)
		_check(stop.place_near(Vector2(x, 430)), "Bus control fixture places a platform")
		stop.flag = _world._features.size()
		_world._features.append(stop)
		_world._place_person(stop.to_global(Vector2(11, 21)))
	var bus := Main.RoadCar.new()
	bus.kind = "bus"
	bus.world = _world
	bus.road = 0
	bus.offset = 380.0
	bus.direction = 1
	bus.color = Color("e6a543")
	_world.add_child(bus)
	_world._cars.append(bus)
	_world._traffic.adopt_network()
	_world._toolbar.activate(Main.Toolbar.Action.VIEW_3D)
	await _settle()
	var view: ViewMode = _world.view_mode
	view.view.model_lod_enabled = true
	view.set_mode(ViewMode.CAB, bus.get_instance_id())
	await _settle()
	_check(view._wheel_button.visible, "A bus cab offers a steering wheel")
	_tap(view._wheel_button.get_global_rect().get_center())
	await _settle()
	var hud = view._driving_hud
	_check(bus.free_drive and hud._door_button.visible and hud._door_button.at_stop, "The doors light up beside a platform")
	var button: Vector2 = hud.door_rect.get_center()
	_touch(1, true, button)
	_touch(1, false, button, true)
	_check(not _world._free_drive.doors_open and hud._door_pointer == -2, "A cancelled door tap releases the finger")
	_touch_tap(1, button)
	await process_frame
	await process_frame
	_check(_world._free_drive.doors_open and hud._door_button.opened and bus.waiting_stop != null, "A door tap starts the platform visit")
	view.view.sync(1.0)
	var door_model: Node3D = view.view.models[bus.get_instance_id()]
	var leaves: Array = door_model.get_meta("door_leaves", [])
	_check(bus.manual_doors_open and door_model.get_meta("door_progress", 0.0) == 1.0 and leaves.size() == 2, "The door button opens the 3D doors")
	for width in [360, 640, 1280]:
		hud.layout(Vector2(width, 420), 1.0, 12.0)
		var fits := Rect2(0, 0, width, 408).encloses(hud.door_rect)
		for zone in [hud.gas_rect, hud.brake_rect, hud.exit_rect, hud.wheel_rect, hud.pips_rect]:
			if hud.door_rect.intersects(zone): fits = false
		_check(fits, "Door control clears the other buttons at width %d" % width)
	view._resize()
	_check(hud._door_button.visible, "Speedometer bus fixture shows the Door button")
	await _speedometer_layout_checks(view, hud, "bus with doors")
	view.set_mode(ViewMode.LANDSCAPE)
	await _settle()
	_check(not bus.free_drive and bus.waiting_stop == null and not _world._free_drive.doors_open, "Changing view closes bus doors and ends the visit")
	view.view.sync(1.0)
	_check(not bus.manual_doors_open and door_model.get_meta("door_progress") == 0.0 and leaves.all(func(leaf): return not leaf.visible), "Ending Free Drive shuts the 3D doors")
	# The button alone, away from any platform: open, then shut.
	_check(_world.request_free_drive_start(bus.get_instance_id()), "The bus can be driven again")
	bus.position = Vector2(690, 520)
	_check(_world.request_bus_doors() and bus.manual_doors_open, "The doors open away from a platform")
	view.view.sync(1.0)
	var opened: bool = door_model.get_meta("door_progress") == 1.0
	_check(_world.request_bus_doors() and not bus.manual_doors_open, "The second press shuts them")
	view.view.sync(1.0)
	_check(opened and door_model.get_meta("door_progress") == 0.0, "The 3D doors follow both presses")
	_check(not hud._cargo_button.visible, "A bus never shows the Cargo button")
	# Rolling into the bay: the gold rim comes before the bus stands.
	var bay: Vector2 = _world._features[0].to_global(Vector2(0, -Main.BusStop.SIDE))
	bus.position = bay - Vector2(100, 0)
	bus.rotation = 0.0
	_world._free_drive.drive_speed = 0.0
	_world._free_drive.step(1.0 / 60.0)
	hud.step(1.0 / 60.0)
	var far_rim: bool = hud._door_button.at_stop
	bus.position = bay - Vector2(40, 0)
	_world._free_drive.drive_speed = 60.0
	_world._free_drive.step(1.0 / 60.0)
	hud.step(1.0 / 60.0)
	_check(not far_rim and hud._door_button.at_stop and not hud._door_button.stopped, "The Doors rim turns gold while the bus still rolls into the bay")
	_world._free_drive.drive_speed = 0.0
	_world.request_free_drive_stop()
	await _settle()
	await _free_drive_cargo_button(view, hud)
	bus.stopped = true
	for seat in bus.seats:
		if seat.load_item != null: continue
		var rider := Main.Cargo.new()
		rider.character_kind = "person"
		seat.add_child(rider)
		seat.load_item = rider
		_world._cargo.append(rider)
	view.view.sync()
	await _settle()
	var id := bus.get_instance_id()
	var model: Node3D = view.view.models[id]
	for i in bus.seats.size():
		var seat = bus.seats[i]
		var figure: Node3D = view.view.payloads[seat.load_item.get_instance_id()]
		var local := model.to_local(figure.global_position)
		_check(figure.visible and absf(local.y - 0.38) < 0.001 and absf(local.x - seat.position.x * WorldView.SCALE) < 0.001 and absf(local.z) < 0.001, "Bus passenger %d stays on its seat %s" % [i, local])
	# From across the road: the platform shelter covers the bus on its own side.
	view._yaw = PI
	view._update_camera(0)
	var screen := view.view.camera.unproject_position(model.to_global(Vector3(0, 0.9, 0))) * (view.container.size * view.container.scale) / Vector2(view.viewport.size)
	_tap(view.container.position + screen)
	_check(view.mode == ViewMode.CAB and view.subject_id == id, "A landscape tap on the rendered bus selects its cab")


## The Cargo button of a truck takes the place of the bus doors; a car has neither.
func _free_drive_cargo_button(view: ViewMode, hud) -> void:
	var drive = _world._free_drive
	var ramp := Main.Warehouse.new()
	ramp.world = _world
	_world.add_child(ramp)
	_check(ramp.place_near(Vector2(1120, 430)), "Cargo fixture places a warehouse")
	_world._features.append(ramp)
	for i in 2:
		var crate := Main.Cargo.new()
		ramp.add_child(crate)
		crate.place(ramp, ramp.SLOTS[i], false)
		_world._cargo.append(crate)
	var made: Array = []
	for kind in [Main.RoadKind.TRUCK, "car"]:
		var vehicle := Main.RoadCar.new()
		vehicle.kind = kind
		vehicle.world = _world
		vehicle.road = 0
		vehicle.offset = 640.0 if kind == "car" else 560.0
		_world.add_child(vehicle)
		_world._cars.append(vehicle)
		made.append(vehicle)
	_world._traffic.adopt_network()
	view.view.sync()
	view.set_mode(ViewMode.CAB, made[0].get_instance_id())
	await _settle()
	_check(_world.request_free_drive_start(made[0].get_instance_id()), "The truck can be driven")
	view._sync_free_drive_hud()
	_check(hud._cargo_button.visible and not hud._door_button.visible, "A truck shows Cargo and never the bus doors")
	_check(hud._cargo_button.get_rect() == hud._door_button.get_rect() and hud._cargo_button.get_rect().is_equal_approx(hud.door_rect), "Cargo sits exactly in the Doors slot")
	for width in [360, 640, 1280]:
		hud.layout(Vector2(width, 420), 1.0, 12.0)
		var fits := Rect2(0, 0, width, 408).encloses(hud._cargo_button.get_rect())
		for zone in [hud.gas_rect, hud.brake_rect, hud.exit_rect, hud.wheel_rect, hud.arrows_rect, hud.tilt_rect, hud.speedometer_rect]:
			if hud._cargo_button.get_rect().intersects(zone): fits = false
		_check(fits, "Cargo control clears the other buttons at width %d" % width)
	view._resize()
	var bay := ramp.to_global(Vector2(0, -ramp.SIDE))
	var truck: Node2D = made[0]
	truck.rotation = 0.0
	truck.position = bay - Vector2(120, 0)
	drive.drive_speed = 0.0
	drive.step(1.0 / 60.0)
	hud.step(1.0 / 60.0)
	_check(drive.active_bay_feature == ramp and not hud._cargo_button.at_ramp, "Approaching a warehouse keeps the plain rim")
	truck.position = bay - Vector2(50, 0)
	drive.drive_speed = 60.0
	drive.step(1.0 / 60.0)
	hud.step(1.0 / 60.0)
	_check(hud._cargo_button.at_ramp and not hud._cargo_button.enabled, "The Cargo rim turns gold while the truck still rolls in")
	# Painted on a change only: a quiet stretch of driving repaints nothing.
	await process_frame
	await process_frame
	var paints := [0]
	var count := func() -> void: paints[0] += 1
	hud._cargo_button.draw.connect(count)
	truck.position = bay
	for i in 8:
		drive.drive_speed = 60.0
		hud._sync_doors()
		await process_frame
		truck.position = bay
	_check(paints[0] == 0, "The Cargo button does not repaint per frame (%d)" % paints[0])
	hud._cargo_button.draw.disconnect(count)
	drive.drive_speed = 0.0
	truck.speed = 0.0
	drive.step(1.0 / 60.0)
	hud.step(1.0 / 60.0)
	_touch_tap(1, hud.door_rect.get_center())
	_check(_world._helpers.vehicle_visit_active(truck) and not drive.doors_open, "A tap on Cargo starts the exchange")
	hud.set_active(false)
	_check(not hud._cargo_button.visible and not hud._door_button.visible and not hud._vehicle_button_shown(), "A switched off HUD hides its vehicle button")
	hud.set_active(true, drive)
	_check(hud._cargo_button.visible and not hud._door_button.visible, "The HUD brings back Cargo for the truck")
	_world.request_free_drive_stop()
	view.set_mode(ViewMode.CAB, made[1].get_instance_id())
	await _settle()
	_check(_world.request_free_drive_start(made[1].get_instance_id()), "The car can be driven")
	view._sync_free_drive_hud()
	_check(not hud._cargo_button.visible and not hud._door_button.visible and not hud.hit_test(hud.door_rect.get_center()), "A car keeps the slot empty")
	_world.request_free_drive_stop()
	view.set_mode(ViewMode.LANDSCAPE)
	await _settle()
	for vehicle in made:
		_world._cars.erase(vehicle)
		vehicle.queue_free()
	view.view.sync()


## Its own world: the car under the Chase camera drives a bridge over a stream.
func _free_drive_bridge_camera_checks() -> void:
	_world = await TestSupport.fresh_world(self, _world)
	_world._streams.replace([PackedVector2Array([Vector2(500, 150), Vector2(500, 650)])])
	_world._roads.replace([PackedVector2Array([Vector2(100, 400), Vector2(900, 400)])])
	_world._traffic.adopt_network()
	_world._traffic.set_process(false)
	var car := Main.RoadCar.new()
	car.world = _world
	car.road = 0
	car.offset = 400.0
	car.direction = 1
	car.color = Color.RED
	_world.add_child(car)
	_world._cars.append(car)
	_world._traffic.adopt_network()
	_world._toolbar.activate(Main.Toolbar.Action.VIEW_3D)
	await _settle()
	var view: ViewMode = _world.view_mode
	view.view.model_lod_enabled = true
	view.set_mode(ViewMode.CAB, car.get_instance_id())
	await _settle()
	_check(_world.request_free_drive_start(car.get_instance_id()) and car.live_support(), "Bridge camera fixture: Free Drive starts on the deck")
	for i in 40: await process_frame
	var deck: float = view.view.pose_frame(view.current_vehicle()).origin.y
	var camera: Vector3 = view.view.camera.position
	var model: Node3D = view.view.models[car.get_instance_id()]
	_check(_world.chase_camera and deck > 0.4 and is_equal_approx(model.position.y, deck),
		"The driven car's model rides the deck height (%.2f, %.2f)" % [deck, model.position.y])
	_check(camera.y > deck + 0.2 and Vector2(camera.x, camera.z).distance_to(Vector2(model.position.x, model.position.z)) > 0.5,
		"Chase follows the car at its elevation instead of from the ground (%s)" % camera)
	# Orbiting downwards, behind the car and over the side rails, stays above the deck.
	for yaw in [0.0, PI * 0.5, -PI * 0.5]:
		view._look_yaw = yaw
		view._look_pitch = deg_to_rad(-60)
		view._free_chase_arm = INF
		for i in 20: await process_frame
		camera = view.view.camera.position
		var across: float = absf(camera.z / view.view.SCALE - 400.0)
		_check(camera.y > deck + view.CAB_NEAR and across < 30.0,
			"A downward orbit cannot sink the Chase eye through the deck (yaw %.1f, height %.2f over %.2f, %.0f across)" % [yaw, camera.y, deck, across])
	view._look_yaw = 0.0
	view._look_pitch = 0.0
	# From below, a ray over a deck stays as it was: the camera looks down past it.
	var grid = _world._free_drive.obstacles
	var scale: float = view.view.SCALE
	_check(grid.camera_fraction(Vector3(480, 0, 425) * Vector3(scale, 1, scale) + Vector3.UP * 0.2,
		Vector3(480, 0, 425) * Vector3(scale, 1, scale) + Vector3.UP * 1.4, view.CAB_NEAR) == 1.0,
		"Passing under a deck does not pull the Chase camera in")
	# The springs move the body only: the camera and its horizon stay where they were.
	_world.set_process(false)
	for chase in [true, false]:
		_world.chase_camera = chase
		# Snap to the resting pose: one frame that barely changed does not mean the
		# easing has ended, as its step shrinks with the length of the frame.
		view._snap = true
		view._free_chase_arm = INF
		for i in 2: await process_frame
		var still: Transform3D = view.view.camera.global_transform
		car.susp_pitch = deg_to_rad(2.2)
		car.susp_roll = deg_to_rad(2.5)
		car.susp_bounce = 0.02
		for i in 3: await process_frame
		_check(model.transform.basis.y.angle_to(Vector3.UP) > deg_to_rad(2.0) and view.view.camera.global_position.distance_to(still.origin) < 0.001 and view.view.camera.global_basis.is_equal_approx(still.basis),
			"A leaning body leaves the %s camera still (%.4f, %.4f)" % ["Chase" if chase else "Cab", view.view.camera.global_position.distance_to(still.origin), model.transform.basis.y.angle_to(Vector3.UP)])
		car.clear_feel()
	_world.request_free_drive_stop()
	# A detached car can be loaded beyond even the old outer horizon.
	var ring := view.view._horizon_ring
	var mesh := ring.mesh
	var plate := view.view._ground_plate
	car.road = -1
	car.stopped = true
	car.position = Vector2(22000, -23000)
	_world.chase_camera = false
	await _settle()
	var far := view.view.camera.position
	var flat := view.view._flat_ground
	_check(far.x > 400 and far.z < -400 and flat.has_point(Vector2(far.x, far.z))
		and ring.custom_aabb.has_point(Vector3(far.x + 250, -0.02, far.z - 250)),
		"The horizon covers both axes beyond a far parked car in Cab")
	view.view.follow_ground(Vector3(NAN, 0, 0))
	_check(view.view._flat_ground == flat, "A non-finite target leaves the horizon intact")
	# Headless dummy storage returns the original array even after a live upload.
	if DisplayServer.get_name() != "headless":
		var arrays := mesh.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var expected := view.view._rect_corners(Rect2(plate.position * scale, plate.size * scale))
		expected.append_array(view.view._rect_corners(flat))
		expected.append_array(view.view._rect_corners(flat.grow(view.view.HORIZON_OFFSETS[-1])))
		var intact := points.size() == 12 and normals.size() == 12
		for i in mini(points.size(), 12):
			intact = intact and points[i].is_equal_approx(expected[i]) and normals[i].distance_to(Vector3.UP) < 0.0001
		_check(intact, "Streaming the horizon preserves the plate corners and all twelve normals")
	view.set_mode(ViewMode.LANDSCAPE)
	view._focus = view.view.point(car.position)
	view._distance = 150
	view._yaw = 0.6
	view._update_camera(0)
	_check(view.view._flat_ground.encloses(Rect2(Vector2(far.x, far.z), Vector2.ZERO).grow(149))
		and ring.custom_aabb.has_point(Vector3(far.x + 450, -0.02, far.z - 450)),
		"Zoomed-out landscape keeps ground and horizon around the distant focus")
	_world._return_to_railway()
	_check(view._focus.distance_to(Vector3(10, 2.25, 8)) < 0.1 and view._distance < 150
		and view.view._flat_ground.is_equal_approx(Rect2(plate.position * scale, plate.size * scale)),
		"3D Home frames the built road and stream without stretching ordinary terrain")
	view.set_mode(ViewMode.CAB, car.get_instance_id())
	_check(_world.request_free_drive_start(car.get_instance_id()), "Resume Free Drive far from the layout")
	await _settle()
	_check(_world.chase_camera and view.view.camera.position.distance_to(far) < 10 and view.view._flat_ground == flat,
		"Chase retains the ground around the detached car")
	# The piles to drive through appear out here too, never before the eyes of the child.
	# Snow needs no wood out here, so this visibility check runs in winter; leaves beside
	# a wood are checked in play_roads.
	var piles = _world._drive_piles
	var eye := view.view.camera
	var hidden := true
	var ahead := 0
	piles.rng.seed = 3
	for i in 3000:
		var count: int = piles.count
		piles.step(0.05, "winter", _world.world_state.generation, car)
		if piles.count == count: continue
		for pile in piles.piles:
			if pile.state == piles.NONE or pile.born != piles.clock: continue
			var at := Vector3(pile.at.x, 0, pile.at.y) * scale
			if not eye.is_position_in_frustum(at): continue
			ahead += 1
			hidden = hidden and at.distance_to(eye.global_position) > piles.UNSEEN * scale and piles.share(pile) == 0.0
		if piles.count == piles.MOST: piles.clear()
	_check(hidden and ahead > 5, "In 3D a pile appears outside the picture, or far away and growing (%d ahead)" % ahead)
	# Foam runs down the windscreen only as seen from the cab, below every control.
	var screen = view._windscreen
	car.foam = 1.0
	await process_frame
	_check(not screen.visible, "From behind there is no foam on the screen")
	_world.set_chase_camera(false)
	await process_frame
	_check(screen.visible and screen.size.is_equal_approx(root.get_visible_rect().size) and screen.mouse_filter == Control.MOUSE_FILTER_IGNORE, "In the cab foam covers the windscreen and no touch")
	_check(screen.get_parent() == view._layer and view._layer.layer < view._controls.layer, "Below the driving controls")
	car.foam = 0.0
	await process_frame
	_check(not screen.visible, "And it goes with the foam")
	_world.set_chase_camera(true)
	_check(not _world.out_of_sight(car.position + Vector2.from_angle(car.rotation) * 400.0, 20.0, piles.UNSEEN) and _world.out_of_sight(car.position - Vector2.from_angle(car.rotation) * 400.0, 20.0, piles.UNSEEN), "Close ahead is in sight, behind the vehicle is not")
	piles.clear()
	car.position = Vector2(150, 413)
	_world.request_free_drive_stop()
	await _settle()
	_check(car.road == 0 and view.view._ground_plate == plate and ring.mesh == mesh and ring.custom_aabb.end.x < far.x,
		"The horizon contracts at home without rebuilding the mesh or extending the scenery plate")
	await _wash_glint_checks(view, car)
	# Last, because leaving 3D ends the drive and builds the view anew.
	_check(_world.request_free_drive_start(car.get_instance_id()), "Windscreen fixture: driving again")
	_world.set_chase_camera(false)
	car.foam = 1.0
	await process_frame
	_check(screen.visible, "Foam on the windscreen before the map")
	view.set_mode(ViewMode.MAP)
	await process_frame
	_check(not screen.visible, "The map has no windscreen")
	car.foam = 0.0
	_world.set_process(true)


## The glint is small on the windscreen at the end of a wash and comes once more, over the
## vehicle, when the view returns behind it.
func _wash_glint_checks(view, car) -> void:
	var station := Main.FuelStation.new()
	station.world = _world
	_world.add_child(station)
	_check(station.place_near(Vector2(700, 440)), "Glint fixture: a station by the road")
	_world._features.append(station)
	await _settle()
	var wash = _world._car_wash
	var screen = view._windscreen
	var step := func(count: int):
		for i in count: wash.step(0.05, _world.free_drive_car())
	var stars := func() -> int: return view.view.wash_foam.suds.filter(func(one): return one.id == car.get_instance_id() and one.stars.visible).size()
	var begin := func(chosen_behind := false):
		if not _world.is_free_drive_active(): _world.request_free_drive_start(car.get_instance_id())
		_world.set_chase_camera(true)
		car.mud = 0.3
		car.position = station.to_global(Vector2(22, 0))
		car.rotation = station.rotation
		_world._sync_wash_camera()
		if chosen_behind: _world.set_chase_camera(true)
		var steps := 0
		while car.shine == 0.0 and steps < 300:
			step.call(1)
			steps += 1
	var leave := func():
		car.position = station.to_global(Vector2(160, -35))
		_world._sync_wash_camera()
		step.call(1)
	begin.call()
	for i in 2: await process_frame
	_check(car.shine > 0.0 and car.foam == 0.0 and not _world.chase_camera and screen.visible and stars.call() == 0, "Standing in the cab, the glint is on the windscreen")
	step.call(40)
	for i in 2: await process_frame
	_check(car.shine == 0.0 and not screen.visible, "And ends there")
	leave.call()
	for i in 2: await process_frame
	_check(_world.chase_camera and car.shine > 0.8 and stars.call() == 1 and not screen.visible, "Behind the vehicle again, it glints over it")
	step.call(80)
	_check(car.shine == 0.0 and wash._unseen == null, "Once")
	begin.call(true)
	for i in 2: await process_frame
	_check(_world.chase_camera and stars.call() == 1, "Watched from behind, it glints at once")
	step.call(40)
	leave.call()
	_check(car.shine == 0.0, "And not again after leaving")
	begin.call()
	step.call(40)
	car.mud = 0.3
	leave.call()
	_check(car.shine == 0.0 and wash._unseen == null, "A vehicle dirty again has nothing to glint with")
	begin.call()
	step.call(40)
	_check(wash._unseen == car, "The glint waits for the view from behind")
	_world.request_free_drive_stop(false)
	_check(wash._unseen == null, "The end of the drive forgets the glint at once")
	# Away while the foam still fades: one glint, behind the vehicle.
	begin.call()
	step.call(40)
	leave.call()
	step.call(40)
	car.mud = 0.3
	car.position = station.to_global(Vector2(22, 0))
	_world._sync_wash_camera()
	for i in 400:
		if car.mud <= 0.0: break
		step.call(1)
	_check(car.mud == 0.0, "The short wash finishes")
	leave.call()
	_check(car.foam > 0.0 and car.shine == 0.0, "Leaving under the last foam does not glint yet")
	step.call(37)
	_check(car.shine > 0.0 and wash._unseen == null, "It glints once the foam is gone, seen from behind")
	step.call(40)
	car.mud = 0.0
	_world.request_free_drive_stop(false)
	_world._features.erase(station)
	station.queue_free()
	await _settle()


func _palette_layer_checks() -> void:
	var atmosphere: CanvasLayer = null
	for node in _world.find_children("*", "CanvasLayer", true, false):
		var script: Script = node.get_script()
		if script != null and script.resource_path == "res://scripts/atmosphere.gd":
			atmosphere = node
	_check(atmosphere != null and atmosphere.layer == 15, "Evening veil stays on CanvasLayer 15")
	_check(_world._preview_layer.layer > atmosphere.layer and _world._preview_layer.follow_viewport_enabled, "Building previews live on a follow-viewport layer above the veil")
	_check(_world._placement_preview.get_parent() == _world._preview_layer and _world._snap_hints.get_parent() == _world._preview_layer and _world._erase_overlay.get_parent() == _world._preview_layer, "Placement preview, snap hints and erase overlay sit above the veil")
	_check(_world._selection_hint.get_parent() is CanvasLayer and (_world._selection_hint.get_parent() as CanvasLayer).layer > atmosphere.layer, "Selection brackets stay above the veil with the house controls")
	_check(_world._toolbar.layer > atmosphere.layer, "Toolbar (UI) is never darkened by the veil")
	_check(_world._weather_effects.layer < atmosphere.layer, "Weather stays below the veil as in 0.38.0")
	_world._select_tool(Main.Toolbar.Action.LAMP)
	_world._begin_feature(Vector2(300, 300))
	_check(_world._feature_preview != null and _world._feature_preview.get_parent() == _world._preview_layer, "Feature building preview sits above the veil")
	_world._cancel_feature()
	_world._select_tool(Main.Toolbar.Action.HAND)


## Polish fix, 2D Evening regression (review P2): a finished
## placement keeps its placement-preview node, which lives on the
## preview CanvasLayer above the Atmosphere veil — placed houses
## then drew at day colours through Evening/Night while the ground
## stayed veiled. Adoption now happens in `_finish_feature_placement`
## / `_finish_station_placement` (main.gd `_adopt_finished`, before
## the history commit), not per frame in Atmosphere. Exercise the
## real placement paths: cottage and station must stand in the world
## canvas right after confirmation, and again after Undo/Redo.

func _finished_feature_veil_checks() -> void:
	# Isolated throwaway world: placements write history frames that
	# reference the test track, so they must not pollute the shared
	# fixture world the later checks rely on.
	var world = await TestSupport.fresh_world(self, null)
	world.set_simulation_paused(true)
	world.record_object_history = true
	var base_features: int = world._features.size()
	var cottage = null
	var cottage_spot := Vector2.ZERO
	for spot in [Vector2(300, 300), Vector2(420, 300), Vector2(300, 430), Vector2(460, 430), Vector2(560, 300)]:
		world._select_tool(Main.Toolbar.Action.COTTAGE)
		world._begin_feature(spot)
		world._finish_feature()
		if world._features.size() == base_features + 1:
			cottage = world._features.back()
			cottage_spot = spot
			break
		if world._feature_preview != null:
			world._cancel_feature()
	_check(cottage != null and cottage.get_parent() == world, "Finished house stands in the world canvas below the veil right after confirmation (got parent %s)" % (str(cottage.get_parent()) if cottage != null else "none"))
	# Station on a fresh straight track, through the real finish path.
	var track = Main.Track.new()
	var curve := Curve2D.new()
	curve.add_point(Vector2(250, 640))
	curve.add_point(Vector2(1750, 640))
	track.use_curve(curve, false)
	world._track_layer.add_child(track)
	world._tracks.append(track)
	world._network.refresh()
	world._select_tool(Main.Toolbar.Action.STATION)
	world._begin_station_placement(Vector2(1120, 640))
	world._update_station_preview(Vector2(1120, 640))
	world._finish_station_placement()
	var station = world._station
	_check(station != null and station.get_parent() == world, "Finished station stands in the world canvas below the veil right after confirmation (got parent %s)" % (str(station.get_parent()) if station != null else "none"))
	# Undo both placements, then Redo: restored objects are rebuilt by
	# HistoryState.apply and must also land in the world canvas.
	world._undo_last_track()
	world._undo_last_track()
	world._redo_last_action()
	world._redo_last_action()
	var cottage_back = null
	for feature in world._features:
		if feature.kind == "cottage" and feature.position.distance_to(cottage_spot) < 2.0:
			cottage_back = feature
	var station_back = world._stations.back() if not world._stations.is_empty() else null
	_check(cottage_back != null and cottage_back.get_parent() == world, "House restored by Redo stands in the world canvas below the veil (got parent %s)" % (str(cottage_back.get_parent()) if cottage_back != null else "none"))
	_check(station_back != null and station_back.get_parent() == world, "Station restored by Redo stands in the world canvas below the veil (got parent %s)" % (str(station_back.get_parent()) if station_back != null else "none"))
	world.queue_free()
	await process_frame

func _overview_focus_checks(view: ViewMode) -> void:
	var map_position: Vector2 = _world._camera.position
	var map_zoom: Vector2 = _world._camera.zoom
	var original_generated: bool = _world._landscape.generated
	var original_cells: Dictionary = _world._landscape.cells.duplicate()
	_world._landscape.generated = true
	_world._landscape.cells[Vector2i(5000, -4000)] = "forest"
	var bounds: Rect2 = _world._scene_bounds(false)
	var snapshot := Main.WorldStore.capture(_world)
	view._focus = Vector3(500, 0, -300)
	view._distance = 7
	view._yaw = 0.73
	var home: Vector2 = _world._toolbar._home.get_global_rect().get_center()
	_touch(9, true, home)
	_touch(9, false, home)
	_check(view.mode == ViewMode.LANDSCAPE and is_equal_approx(view._yaw, 0.73) and Vector2(view._focus.x, view._focus.z).distance_to(bounds.get_center() * ViewMode.View.SCALE) < 0.01, "Native touch on the target centres construction in 3D, retaining yaw and excluding generated distant forest")
	_check(_overview_fits(view, bounds), "Perspective fit includes the ground and roofs outside the toolbar and vehicle selector")
	var fitted: float = view._distance
	_tap(home)
	_check(is_equal_approx(view._distance, fitted), "Repeated target clicks keep a stable overview")
	_check(_world._camera.position == map_position and _world._camera.zoom == map_zoom and Main.WorldStore.capture(_world) == snapshot, "3D focus changes neither the map camera nor the saved construction")
	var original_size := root.size
	root.size = Vector2i(480, 800)
	await process_frame
	await process_frame
	view._yaw = -1.2
	_world._return_to_railway()
	_check(_overview_fits(view, bounds), "A rotated construction also fits a portrait viewport")
	root.size = original_size
	await process_frame
	await process_frame
	_world._landscape.generated = original_generated
	_world._landscape.cells = original_cells
	# The fit may exceed the ordinary gesture limit in a genuinely large world.
	var original_roads: Array = _world._roads.paths.duplicate()
	_world._roads.paths.append(PackedVector2Array([Vector2(-12000, -4000), Vector2(14000, 5000)]))
	_world._return_to_railway()
	_check(view._distance > 150 and _overview_fits(view, _world._scene_bounds(not original_generated)), "A large built world fits beyond the ordinary zoom range and far plane")
	var large_distance: float = view._distance
	_mouse(MOUSE_BUTTON_WHEEL_DOWN, true, Vector2(640, 380))
	_check(is_equal_approx(view._distance, large_distance / 0.9), "Zooming out after a large fit continues smoothly without snapping to the old limit")
	_world._roads.paths.assign(original_roads)
	_world._return_to_railway()

func _overview_fits(view: ViewMode, bounds: Rect2) -> bool:
	var size := root.get_visible_rect().size
	var top: float = _world._toolbar._home.get_global_rect().end.y
	var bottom: float = view._cab_picker._selector.get_global_rect().position.y
	var free := Rect2(0, top, size.x, bottom - top)
	for x in [bounds.position.x, bounds.end.x]:
		for z in [bounds.position.y, bounds.end.y]:
			for height in [0.0, 4.5]:
				var point := ViewMode.View.point(Vector2(x, z), height)
				if not view.view.camera.is_position_in_frustum(point): return false
				var screen: Vector2 = view.view.camera.unproject_position(point) * size / Vector2(view.viewport.size)
				if not free.has_point(screen): return false
	return true


## Brake lights and blinkers on the shared LOD models the game draws (the boxes
## above are the fallback look): on every level they sit at the rear corners and
## the body's sides, stay lit while the level changes and hide with the model from
## its own cab.

func _picking_checks(view: ViewMode) -> void:
	var train = _world._trains[0]
	var head: int = train.cars[0].get_instance_id()
	var center: Vector3 = view.view.models[head].position + Vector3.UP * 0.7
	var screen: Vector2 = view.view.camera.unproject_position(center)
	_check(ViewMode.VehiclePick.pick(view.view, screen) == head, "Ray picking finds the displayed locomotive")
	_touch(0, true, screen)
	_touch(0, false, screen)
	_check(view.mode == ViewMode.CAB and view.subject_id == head, "A touch tap on the train enters its cab")
	view.set_mode(ViewMode.LANDSCAPE)
	var wagon: int = train.cars[1].get_instance_id()
	var wagon_screen: Vector2 = view.view.camera.unproject_position(view.view.models[wagon].position + Vector3.UP * 0.75)
	_tap(wagon_screen)
	_check(view.mode == ViewMode.CAB and view.subject_id == head, "A mouse tap on a coupled wagon chooses its locomotive")
	view.set_mode(ViewMode.LANDSCAPE)
	var barrier: MeshInstance3D = view.view.box(view.view.static_root, Vector3(3, 3, 3), view.view.camera.position.lerp(center, 0.5), Color.WHITE)
	_check(ViewMode.VehiclePick.pick(view.view, screen) == 0, "A building or tunnel in front of the train blocks selection through its mesh")
	barrier.get_parent().remove_child(barrier)
	barrier.queue_free()
	_touch(0, true, screen)
	_drag(0, screen + Vector2(60, 0), Vector2(60, 0))
	_touch(0, false, screen + Vector2(60, 0))
	_check(view.mode == ViewMode.LANDSCAPE, "Dragging from a vehicle pans instead of entering its cab")
	_touch(0, true, screen)
	_touch(1, true, screen + Vector2(20, 0))
	_touch(1, false, screen + Vector2(20, 0))
	_touch(0, false, screen)
	_check(view.mode == ViewMode.LANDSCAPE, "A two-finger gesture never selects a cab")
	_tap(Vector2(10, 220))
	_check(view.mode == ViewMode.LANDSCAPE, "Tapping empty sky leaves the landscape view unchanged")


## II-D2D layering: the evening veil (Atmosphere, layer 15) tints only the
## world canvas (0). Building previews/hints live on the preview layer
## above it, selection brackets and house controls above those, and the
## toolbar above everything, so none of them ever darken at night.

func _moving_car_checks(view: ViewMode) -> void:
	view.set_mode(ViewMode.LANDSCAPE)
	var car = _world._cars[0]
	var id: int = car.get_instance_id()
	var center: Vector3 = view.view.models[id].position + Vector3.UP * 0.5
	view.view.camera.position = center + Vector3(0, 7, 0.01)
	view.view.camera.look_at(center)
	var screen: Vector2 = view.view.camera.unproject_position(center)
	screen = screen * (view.container.size * view.container.scale) / Vector2(view.viewport.size)
	_touch(7, true, screen)
	var old: Vector2 = car.position
	for i in 4: _world._traffic.step(0.25)
	view.view.sync()
	_check(car.position.distance_to(old) > 35, "Moving selection fixture really drives away while the finger is down")
	_touch(7, false, screen)
	_check(view.mode == ViewMode.CAB and view.subject_id == id, "A short touch enters the car originally under the finger even after it moved away")
	view.set_mode(ViewMode.LANDSCAPE)
	center = view.view.models[id].position + Vector3.UP * 0.5
	view.view.camera.position = center + Vector3(0, 7, 0.01)
	view.view.camera.look_at(center)
	screen = view.view.camera.unproject_position(center) * (view.container.size * view.container.scale) / Vector2(view.viewport.size)
	_mouse(MOUSE_BUTTON_LEFT, true, screen)
	for i in 3: _world._traffic.step(0.25)
	view.view.sync()
	_mouse(MOUSE_BUTTON_LEFT, false, screen)
	_check(view.mode == ViewMode.CAB and view.subject_id == id, "Mouse clicks also retain the intended moving vehicle")


## Cab heading: a road vehicle reports where it will point shortly, and the
## camera spring eases toward it instead of snapping.

func _cab_heading_checks(view: ViewMode) -> void:
	var state = _world.world_state
	var car = _world._cars[0]
	var id: int = car.get_instance_id()
	_check(is_nan(state.read_heading_ahead(_world._trains[0].cars[0].get_instance_id(), 0.4)) and is_nan(state.read_heading_ahead(-1, 0.4)), "Rail vehicles and unknown ids report no look-ahead heading")
	var old_turn: Dictionary = car.turn
	var old_curve = car.turn_curve
	var old_speed: float = car.speed
	# A quarter turn of radius 40 turning right (screen clockwise), 1 unit apart.
	var curve := Curve2D.new()
	curve.bake_interval = 1
	var center: Vector2 = car.position + Vector2(0, 40)
	for i in 13: curve.add_point(center + Vector2.from_angle(-PI * 0.5 + PI * 0.5 * i / 12.0) * 40.0)
	car.turn_curve = curve
	car.turn = {"distance": 0.0, "road": car.road}
	var parent_turn: float = car.global_rotation - car.rotation
	var start: float = curve.sample_baked_with_rotation(0.0).get_rotation() + parent_turn
	var finish: float = curve.sample_baked_with_rotation(curve.get_baked_length()).get_rotation() + parent_turn
	_check(is_equal_approx(car.heading_ahead(0.0), car.global_rotation), "No distance ahead is the car's own heading")
	var short: float = car.heading_ahead(10.0)
	var long: float = car.heading_ahead(30.0)
	_check(absf(angle_difference(start, short)) > 0.05 and absf(angle_difference(start, long)) > absf(angle_difference(start, short)), "Inside a turn the heading ahead swings progressively toward the exit")
	_check(absf(angle_difference(finish, car.heading_ahead(500.0))) < 0.02, "Far ahead the heading is the one the turn leaves with")
	car.turn = {"distance": curve.get_baked_length() - 3.0, "road": car.road}
	_check(absf(angle_difference(finish, car.heading_ahead(20.0))) < 0.02, "Past the end of the turn the heading stays at the exit heading")
	car.speed = 40.0
	car.turn = {"distance": 5.0, "road": car.road}
	_check(is_finite(state.read_heading_ahead(id, 0.4)) and absf(angle_difference(car.heading_ahead(16.0), state.read_heading_ahead(id, 0.4))) < 1e-6, "The world state reads the heading a given driving time ahead")
	car.turn = old_turn
	car.turn_curve = old_curve
	car.speed = old_speed
	# The spring: smooth start, no overshoot, short way round, any step length.
	var response: float = view.cab_look_ahead_response
	var rest: Vector2 = view._spring(0.0, 1.0, 0.0, 1.0 / 60.0, true, response)
	_check(rest.x > 0.0 and rest.y < 0.5, "A jump in the target starts a gentle swing instead of snapping")
	var spring := Vector2(0.0, 0.0)
	var overshoot := false
	for i in 240:
		spring = view._spring(spring.x, 1.2, spring.y, 1.0 / 60.0, true, response)
		overshoot = overshoot or spring.x > 1.2 + 1e-6
	_check(absf(spring.x - 1.2) < 0.01 and not overshoot, "The spring settles on the target without overshooting")
	var across: Vector2 = view._spring(3.0, -3.0, 0.0, 1.0 / 60.0, true, response)
	_check(absf(angle_difference(3.0, across.x)) < 0.3 and across.x > 2.99, "The spring turns the short way across the half-turn")
	var coarse: Vector2 = view._spring(0.0, 1.0, 0.0, 0.1, true, response)
	var fine := Vector2(0.0, 0.0)
	for i in 10: fine = view._spring(fine.x, 1.0, fine.y, 0.01, true, response)
	_check(absf(coarse.x - fine.x) < 0.01 and absf(coarse.y - fine.y) < 0.05, "The spring gives the same result for one long and many short steps")
	var still: Vector2 = view._spring(0.4, 1.0, 0.2, 0.0, true, response)
	_check(still == Vector2(0.4, 0.2), "A zero-length step changes nothing")


func _free_key_event(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	root.push_input(event, true)


func _rects_overlap(a: Rect2, b: Rect2) -> bool:
	var both := a.intersection(b)
	return both.size.x > 0.0 and both.size.y > 0.0


## Separation of two rects: positive along the separating axis when
## disjoint, negative (closest approach) when overlapping.
func _rect_gap_px(a: Rect2, b: Rect2) -> float:
	var dx := maxf(b.position.x - a.end.x, a.position.x - b.end.x)
	var dy := maxf(b.position.y - a.end.y, a.position.y - b.end.y)
	return maxf(dx, dy)


## Free Drive Stage 1 in the 3D cab: the V1' wheel button for ordinary cars
## only, the top-left pill row and driving HUD, simultaneous wheel + gas +
## look pointers, hub-vs-rim horn rules, scoped keyboard, focus-loss cancel,
## and clean handback on Esc / subject switch / leaving the cab.
func _free_drive_checks(view: ViewMode) -> void:
	var old_size := root.size
	var old_chase := _world.chase_camera
	var car = null
	for candidate in _world._cars:
		if candidate.kind == "car":
			car = candidate
			break
	_check(car != null, "Free Drive fixture has an ordinary car")
	if car == null: return
	var car_id: int = car.get_instance_id()
	var loco_id: int = _world._trains[0].cars[0].get_instance_id() if not _world._trains.is_empty() and not _world._trains[0].cars.is_empty() else 0
	root.size = Vector2i(1280, 800)
	view.set_mode(ViewMode.CAB, car_id)
	await _settle()
	_check(view._wheel_button.visible and view._wheel_button.icon_name == "steering_wheel", "The steering-wheel button shows for an ordinary car in the cab")
	var wheel := view._wheel_button.get_global_rect()
	var faster := view._faster_button.get_global_rect()
	var chase := view._chase_button.get_global_rect()
	var gap := faster.position.x - view._slower_button.get_global_rect().end.x
	var ratio := wheel.size.x / faster.size.x
	_check(ratio >= 1.14 and ratio <= 1.18 and is_equal_approx(wheel.size.x, wheel.size.y), "The Free Drive wheel is a slightly larger square")
	_check(wheel.position.x - faster.end.x > gap * 1.5 and chase.position.x - wheel.end.x > gap * 1.5, "Group gaps separate both sides of the wheel")
	_check(is_equal_approx(wheel.end.y, faster.end.y) and is_equal_approx(wheel.end.y, chase.end.y), "The wheel rises above the row with its bottom aligned")
	var old_theme: String = _world._appearance.mode
	for theme in ["light", "dark"]:
		_world._appearance.set_mode(theme)
		await _settle()
		_check(view._wheel_button.accent and view._wheel_button.dark == (theme == "dark"), "The wheel keeps its accent in the %s theme" % theme)
	_world._appearance.set_mode(old_theme)
	if loco_id != 0:
		view.set_mode(ViewMode.CAB, loco_id)
		await _settle()
		_check(not view._wheel_button.visible, "The wheel button hides for a locomotive")
	if not _world._boats.is_empty():
		for boat in _world._boats:
			if is_instance_valid(boat) and not boat.held:
				view.set_mode(ViewMode.CAB, boat.get_instance_id())
				await _settle()
				_check(not view._wheel_button.visible, "The wheel button hides for a boat")
				break
	view.set_mode(ViewMode.CAB, car_id)
	await _settle()
	# Android Back has one owner and one step per press:
	# parents -> settings -> closed -> leave Free Drive -> default.
	_check(_world.request_free_drive_start(car_id) and view._free_drive_active(), "Free Drive starts for the Back sequence (precondition)")
	await _settle()
	await process_frame
	await process_frame
	_check(not quit_on_go_back, "Free Drive claims Back (precondition)")
	var back_tb = _world._toolbar
	back_tb.activate(Main.Toolbar.Action.WORLD)
	await process_frame
	await process_frame
	back_tb.activate(Main.Toolbar.Action.PARENTS_MENU)
	await process_frame
	await process_frame
	_world.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	await process_frame
	_check(not back_tb.parents_page_open() and back_tb.group_menu_open(Main.Toolbar.Action.WORLD) and view._free_drive_active() and not quit_on_go_back, "Back step 1: parents subpage -> settings, Free Drive still claimed")
	_world.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	await process_frame
	_check(not back_tb.group_menu_open(Main.Toolbar.Action.WORLD) and view._free_drive_active() and not quit_on_go_back, "Back step 2: settings -> closed, Free Drive still claimed")
	_world.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	await process_frame
	_check(not view._free_drive_active() and await BackChecks.bare_view_leaves(_world, _settle), "Back step 3: leaves Free Drive and gives Back back")
	_world.request_free_drive_stop(false)
	# Narrow phones in the ordinary cab: the wheel fits the row, no overlap.
	for w in [360, 412, 430, 448]:
		root.size = Vector2i(w, 640)
		await process_frame
		await process_frame
		view._resize()
		var wheel_rect := view._wheel_button.get_global_rect()
		var clash := _rects_overlap(wheel_rect, view._pill_rect)
		for button in view._hud_buttons() + [view._cab_picker._drive, view._cab_picker._selector]:
			if button.visible and button != view._wheel_button:
				clash = clash or _rects_overlap(wheel_rect, button.get_global_rect())
		_check(view._wheel_button.visible and Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(wheel_rect) and not clash, "Narrow %dpx cab: wheel button inside the screen with no overlap (rect %s)" % [w, str(wheel_rect)])
		if w == 360:
			view._toggle_cab_picker()
			await _settle()
			var picker := view._cab_picker
			_check(picker.opened and picker._panel.get_global_rect().end.y <= wheel_rect.position.y and is_equal_approx(picker._panel_top_limit, wheel_rect.position.y), "The open fleet shelf clears the raised wheel on the wrapped row")
			view._toggle_cab_picker()
	root.size = old_size
	await process_frame
	await process_frame
	view._resize()
	await _settle()
	# Entering Free Drive from an already-rotated chase view resets the
	# look and snaps straight behind the car, even though Chase was
	# already on (set_chase_camera early-returns in that case).
	_world.set_chase_camera(true)
	view._turn(Vector2(140, -60))
	_check(_world.chase_camera and view._look_yaw != 0.0 and view._look_pitch != 0.0, "Locked-chase fixture starts from a rotated chase view (yaw %.2f, pitch %.2f)" % [view._look_yaw, view._look_pitch])
	view._wheel_button.pressed.emit()
	_check(view._look_yaw == 0.0 and view._look_pitch == 0.0 and view._snap, "Entering Free Drive resets the rotated look and snaps behind the car")
	_world.request_free_drive_stop(false)
	await process_frame
	await process_frame
	_world.set_chase_camera(old_chase)
	view._resize()
	await process_frame
	# Enter Free Drive through the wheel button.
	var horns: Array = [0]
	var hud = view._driving_hud
	hud.horn_requested.connect(func(): horns[0] += 1)
	view._wheel_button.pressed.emit()
	await process_frame
	await process_frame
	await process_frame
	_check(_world.is_free_drive_active() and car.free_drive and _world.chase_camera, "Wheel tap starts Free Drive in the chase view")
	_check(hud.visible and hud.driving_active and hud.drive == _world._free_drive, "The driving HUD shows and binds to the session")
	_check(view._free_drive_chase_locked() and not view._look_reset.visible, "The forward-look button hides while the Free Drive chase camera is locked")
	await _free_drive_protection_checks(view, hud)
	await _free_drive_gas_slider_checks(hud)
	await _free_drive_speedometer_checks(view, hud)
	await _free_drive_steering_checks(view, hud)
	await _free_drive_assist_button_checks(view, hud)
	_check(not view._turn_button.visible and not view._slower_button.visible and not view._faster_button.visible and not view._auto_button.visible and not view._wheel_button.visible and not view._cab_picker.has_drive(), "Normal cab drive controls hide while Free Drive runs")
	_check(view._pill_rect.position.y < 160.0 and view._chase_button.visible and absf(view._chase_button.get_global_rect().position.y - view._pill_rect.position.y) < 2.0, "The pill row moves to the top-left with the chase toggle beside it (y %.0f)" % view._pill_rect.position.y)
	_check(is_nan(_world.world_state.read_heading_ahead(car_id, 0.4)), "The 3D camera gets no stale look-ahead heading from the toy car")
	# Simultaneous pointers: sky finger (2), gas (1), wheel rim drag (0).
	# The chase camera is locked, so the sky finger never looks around
	# and never leaks through to the 2D map underneath.
	var center: Vector2 = hud.wheel_center()
	var radius: float = hud.wheel_radius()
	var map_camera_before: Vector2 = _world._camera.position
	_touch(2, true, Vector2(640, 180))
	await process_frame
	_check(not view._touches.has(2) and view._look_yaw == 0.0 and view._look_pitch == 0.0, "An empty-sky finger is swallowed by the locked chase camera without looking around")
	_drag(2, Vector2(760, 220), Vector2(120, 40))
	await process_frame
	_check(not view._touches.has(2) and view._look_yaw == 0.0 and view._look_pitch == 0.0 and _world._drawing == null and _world._active_index == -1 and _world._camera.position == map_camera_before, "Dragging on empty sky neither rotates the locked camera nor leaks to the 2D map")
	_touch(1, true, hud.gas_rect.get_center())
	await process_frame
	await process_frame
	_check(hud._gas_pointer == 1 and hud.gas_held and _world._free_drive.gas_held, "A second finger holds Gas through the HUD")
	_touch(0, true, center + Vector2(0, -radius * 0.9))
	await process_frame
	_check(hud._wheel_pointer == 0 and hud._gas_pointer == 1 and not view._touches.has(2), "Wheel and gas pointers coexist while the sky finger stays out of the camera")
	var rot_before: float = car.rotation
	var prev_point: Vector2 = center + Vector2(0, -radius * 0.9)
	for i in range(1, 7):
		var ang := deg_to_rad(-90.0 + 10.0 * float(i))
		var point: Vector2 = center + Vector2.from_angle(ang) * radius * 0.9
		_drag(0, point, point - prev_point)
		prev_point = point
	await process_frame
	await process_frame
	_check(hud.steer_value > 0.25 and hud._wheel_pointer == 0 and hud._gas_pointer == 1 and not view._touches.has(2) and view._look_yaw == 0.0 and view._look_pitch == 0.0, "Dragging the rim clockwise steers right while gas stays held and the sky finger never looks around (steer %.2f)" % hud.steer_value)
	for i in 30: _world._free_drive.step(1.0 / 60.0)
	_check(angle_difference(rot_before, car.rotation) > 0.03, "The toy car turns clockwise (RIGHT) under the dragged wheel (%0.2f -> %0.2f)" % [rot_before, car.rotation])
	_touch(1, false, hud.gas_rect.get_center())
	_touch(0, false, prev_point)
	_touch(2, false, Vector2(640, 180))
	await process_frame
	_check(hud._gas_pointer == -2 and hud._wheel_pointer == -2 and horns[0] == 0, "Releasing gas and rim frees both pointers without a horn")
	# Mouse and wheel on empty sky are swallowed the same way: the
	# locked camera never rotates and the 2D map never sees the drag.
	_mouse(MOUSE_BUTTON_LEFT, true, Vector2(640, 180))
	_motion(Vector2(760, 220), Vector2(120, 40))
	_mouse(MOUSE_BUTTON_LEFT, false, Vector2(760, 220))
	await process_frame
	_check(view._look_yaw == 0.0 and view._look_pitch == 0.0 and view._drag_mouse == MOUSE_BUTTON_NONE and view._touches.is_empty() and _world._drawing == null and _world._active_index == -1, "A left mouse drag on empty sky neither rotates the locked camera nor leaks to the 2D map")
	_mouse(MOUSE_BUTTON_RIGHT, true, Vector2(640, 180))
	var right_motion := InputEventMouseMotion.new()
	right_motion.position = Vector2(760, 220)
	right_motion.relative = Vector2(120, 40)
	right_motion.button_mask = MOUSE_BUTTON_MASK_RIGHT
	root.push_input(right_motion, true)
	_mouse(MOUSE_BUTTON_RIGHT, false, Vector2(760, 220))
	await process_frame
	_check(view._look_yaw == 0.0 and view._look_pitch == 0.0 and view._drag_mouse == MOUSE_BUTTON_NONE and view._swallowed_mouse == MOUSE_BUTTON_NONE, "A right mouse drag on empty sky neither rotates nor leaks from the locked camera")
	var distance_before_wheel: float = view._distance
	var zoom_before_wheel: Vector2 = _world._camera.zoom
	_mouse(MOUSE_BUTTON_WHEEL_UP, true, Vector2(640, 180))
	await process_frame
	_check(view._look_yaw == 0.0 and view._look_pitch == 0.0 and is_equal_approx(view._distance, distance_before_wheel) and _world._camera.zoom == zoom_before_wheel, "The mouse wheel on empty sky is swallowed without rotating the locked camera or zooming the 2D map")
	# A touch that starts on the game toolbar and ends over empty sky
	# must give its drag and release back to Main (which clears its
	# active touch), not be swallowed by the locked camera.
	var paused_before: bool = _world.simulation_paused
	var pause_point: Vector2 = _world._toolbar._pause.get_global_rect().get_center()
	_touch(12, true, pause_point)
	await process_frame
	_check(_world._touches.has(12) and _world._active_index == 12 and not view._swallowed_touches.has(12) and not view._touches.has(12), "Toolbar touch fixture: Main tracks the press while the locked camera does not claim it")
	_drag(12, Vector2(640, 180), Vector2(640, 180) - pause_point)
	await process_frame
	_touch(12, false, Vector2(640, 180))
	await process_frame
	await process_frame
	_check(_world._active_index == -1 and not _world._touches.has(12) and _world.simulation_paused == paused_before and view._look_yaw == 0.0 and view._look_pitch == 0.0 and not view._touches.has(12) and not view._swallowed_touches.has(12), "A toolbar touch released over empty sky returns its release to Main and never rotates the locked camera")
	# The same for a left mouse press that starts on the toolbar.
	_mouse(MOUSE_BUTTON_LEFT, true, pause_point)
	await process_frame
	_check(_world._active_index == _world.MOUSE_POINTER and view._swallowed_mouse == MOUSE_BUTTON_NONE, "Toolbar mouse fixture: Main owns the press as its mouse pointer while the locked camera does not claim it")
	_motion(Vector2(640, 180), Vector2(640, 180) - pause_point)
	await process_frame
	_mouse(MOUSE_BUTTON_LEFT, false, Vector2(640, 180))
	await process_frame
	await process_frame
	_check(_world._active_index == -1 and _world._touches.is_empty() and _world._mouse_pan_buttons == 0 and _world.simulation_paused == paused_before and view._look_yaw == 0.0 and view._look_pitch == 0.0 and view._swallowed_mouse == MOUSE_BUTTON_NONE, "A toolbar mouse press released over empty sky returns its release to Main and never rotates the locked camera")
	# Hub tap honks; drag through the hub from the rim does not.
	_touch(3, true, center)
	_touch(3, false, center)
	await process_frame
	_check(horns[0] == 1, "A short hub tap honks")
	_touch(4, true, center + Vector2(-radius * 0.9, 0))
	_drag(4, center, Vector2(radius * 0.9, 0))
	_drag(4, center + Vector2(radius * 0.9, 0), Vector2(radius * 0.9, 0))
	_touch(4, false, center + Vector2(radius * 0.9, 0))
	await process_frame
	_check(horns[0] == 1, "A rim drag through the hub never honks")
	# A long hub press is not a tap, and a cancelled release never honks.
	_touch(10, true, center)
	await create_timer(0.45).timeout
	_touch(10, false, center)
	await process_frame
	_check(horns[0] == 1, "Holding the hub past the tap window does not honk on release")
	_touch(7, true, center)
	await process_frame
	var cancel_touch := InputEventScreenTouch.new()
	cancel_touch.index = 7
	cancel_touch.pressed = false
	cancel_touch.canceled = true
	cancel_touch.position = center
	root.push_input(cancel_touch, true)
	await process_frame
	_check(hud._wheel_pointer == -2 and horns[0] == 1, "A cancelled hub touch clears the wheel claim without honking")
	# Stage A: a rolling preschool finger still honks within the widened
	# tolerance, but rolling clearly away cancels the tap.
	var horns_before_wobble: int = horns[0]
	var wobble: Vector2 = Vector2(13.0, 0.0) * hud._scale
	_touch(52, true, center)
	_drag(52, center + wobble, wobble)
	_touch(52, false, center + wobble)
	await process_frame
	_check(horns[0] == horns_before_wobble + 1, "A hub tap with a 13x-scale finger wobble still honks")
	var too_far: Vector2 = Vector2(20.0, 0.0) * hud._scale
	_touch(53, true, center)
	_drag(53, center + too_far, too_far)
	_touch(53, false, center + too_far)
	await process_frame
	_check(horns[0] == horns_before_wobble + 1, "Rolling past the horn tolerance does not honk")
	# Stage A: a horizontal sweep steers the same way on the upper, middle
	# and lower arcs of the wheel; the lower arc must never invert.
	var sweep_cases := [
		[Vector2(0.0, -0.85), 1.0, "upper"],
		[Vector2(0.0, -0.85), -1.0, "upper"],
		[Vector2(-0.85, 0.0), 1.0, "middle"],
		[Vector2(0.85, 0.0), -1.0, "middle"],
		[Vector2(-0.65, 0.65), 1.0, "lower"],
		[Vector2(0.65, 0.65), -1.0, "lower"],
	]
	var sweep_index := 20
	for sweep_case in sweep_cases:
		var start_offset: Vector2 = sweep_case[0]
		var direction: float = sweep_case[1]
		var zone_name: String = sweep_case[2]
		hud.steer_value = 0.0
		hud._regrip_grace = 0.0
		var start_point := center + start_offset * radius
		_touch(sweep_index, true, start_point)
		await process_frame
		var point := start_point
		for step_i in 4:
			var next_point := point + Vector2(direction * radius * 0.3, 0.0)
			_drag(sweep_index, next_point, Vector2(direction * radius * 0.3, 0.0))
			point = next_point
		await process_frame
		_check(direction * hud.steer_value > 0.05, "Horizontal %s sweep steers %s (steer %.2f)" % [zone_name, "right" if direction > 0.0 else "left", hud.steer_value])
		_touch(sweep_index, false, point)
		await process_frame
		hud.steer_value = 0.0
		hud._regrip_grace = 0.0
		sweep_index += 1
	# Stage A review: a lower-center diagonal and a fast hub-crossing step
	# must never invert the steering sign on any drag step.
	hud.steer_value = 0.0
	hud._regrip_grace = 0.0
	_touch(62, true, center + Vector2(0, radius * 0.8))
	await process_frame
	var diag_point := center + Vector2(0, radius * 0.8)
	var diag_ok := true
	for diag_next in [Vector2(0.1, 0.6), Vector2(0.2, 0.45), Vector2(0.3, 0.35)]:
		var steer_step_before: float = hud.steer_value
		var diag_target: Vector2 = center + diag_next * radius
		_drag(62, diag_target, diag_target - diag_point)
		await process_frame
		diag_ok = diag_ok and hud.steer_value > steer_step_before
		diag_point = diag_target
	_check(diag_ok and hud.steer_value > 0.05, "Lower-center diagonal drag right steers right on every step (steer %.2f)" % hud.steer_value)
	_touch(62, false, diag_point)
	await process_frame
	hud.steer_value = 0.0
	hud._regrip_grace = 0.0
	_touch(63, true, center + Vector2(-radius * 0.5, radius * 0.05))
	await process_frame
	_drag(63, center + Vector2(radius * 0.5, radius * 0.05), Vector2(radius, 0))
	await process_frame
	_check(hud.steer_value > 0.05, "Fast step across the hub steers right, never wraps left (steer %.2f)" % hud.steer_value)
	_touch(63, false, center + Vector2(radius * 0.5, radius * 0.05))
	await process_frame
	hud.steer_value = 0.0
	hud._regrip_grace = 0.0
	# Stage A review round 2: upper-inner and side-boundary drags must not
	# invert either, while a deliberate outer side-rim trace still turns
	# the wheel the circular way.
	hud.steer_value = 0.0
	hud._regrip_grace = 0.0
	_touch(64, true, center + Vector2(radius * 0.42, -radius * 0.22))
	await process_frame
	_drag(64, center + Vector2(radius * 0.47, -radius * 0.42), Vector2(radius * 0.05, -radius * 0.2))
	await process_frame
	_check(hud.steer_value > 0.0, "Upper-inner drag right steers right even against the rim angle (steer %.2f)" % hud.steer_value)
	_touch(64, false, center + Vector2(radius * 0.47, -radius * 0.42))
	await process_frame
	hud.steer_value = 0.0
	hud._regrip_grace = 0.0
	_touch(65, true, center + Vector2(radius * 0.54, radius * 0.70))
	await process_frame
	_drag(65, center + Vector2(radius * 0.56, radius * 0.60), Vector2(radius * 0.02, -radius * 0.1))
	await process_frame
	_check(hud.steer_value > 0.0, "Side-boundary drag right steers right (steer %.2f)" % hud.steer_value)
	_touch(65, false, center + Vector2(radius * 0.56, radius * 0.60))
	await process_frame
	hud.steer_value = 0.0
	hud._regrip_grace = 0.0
	_touch(66, true, center + Vector2(radius * 0.88, -radius * 0.10))
	await process_frame
	_drag(66, center + Vector2(radius * 0.86, radius * 0.20), Vector2(-radius * 0.02, radius * 0.3))
	await process_frame
	_check(hud.steer_value > 0.05, "Deliberate outer side-rim trace turns clockwise (steer %.2f)" % hud.steer_value)
	_touch(66, false, center + Vector2(radius * 0.86, radius * 0.20))
	await process_frame
	hud.steer_value = 0.0
	hud._regrip_grace = 0.0
	# Stage A: releasing a turned wheel holds the lock briefly for a
	# re-grip, then springs back; cancel paths bypass the grace. Freeze
	# automatic HUD _process around the synthetic step loops so stray
	# frame ticks cannot distort the exact 10 ms / 50 ms timing checks.
	hud.set_process(false)
	_touch(40, true, center + Vector2(0, -radius * 0.9))
	await process_frame
	hud.steer_value = 0.8
	_touch(40, false, center + Vector2(0, -radius * 0.9))
	await process_frame
	_check(hud._regrip_grace > 0.0, "Releasing a turned wheel arms the re-grip grace")
	for i in 12: hud.step(0.01)
	_check(hud.steer_value >= 0.8 * 0.65, "120 ms after release at 0.8 the lock is still mostly held for a re-grip (steer %.2f)" % hud.steer_value)
	for i in 48: hud.step(0.01)
	_check(hud.steer_value == 0.0 and hud._regrip_grace <= 0.0, "Left released, the wheel settles to exact zero within 0.6 s (steer %.4f)" % hud.steer_value)
	# The same settle in coarse 50 ms steps splits at grace expiry.
	hud.steer_value = 0.8
	_touch(70, true, center + Vector2(0, -radius * 0.9))
	await process_frame
	hud.steer_value = 0.8
	_touch(70, false, center + Vector2(0, -radius * 0.9))
	await process_frame
	for i in 2: hud.step(0.05)
	_check(hud.steer_value >= 0.8 * 0.65, "50 ms steps: at 0.10 s the lock is still mostly held (steer %.2f)" % hud.steer_value)
	hud.step(0.05)
	_check(hud.steer_value >= 0.8 * 0.65, "50 ms steps: at 0.15 s the lock is still mostly held (steer %.2f)" % hud.steer_value)
	for i in 9: hud.step(0.05)
	_check(hud.steer_value == 0.0, "50 ms steps: exact zero at 0.60 s across grace expiry (steer %.4f)" % hud.steer_value)
	hud.steer_value = 0.0
	hud._regrip_grace = 0.0
	# A Gas press with the other hand must not cancel the re-grip grace:
	# ViewMode clears only the pressed pointer's stale claim.
	hud.steer_value = 0.8
	_touch(60, true, center + Vector2(0, -radius * 0.9))
	await process_frame
	hud.steer_value = 0.8
	_touch(60, false, center + Vector2(0, -radius * 0.9))
	await process_frame
	_touch(61, true, hud.gas_rect.get_center())
	await process_frame
	_check(hud._gas_pointer == 61 and hud._regrip_grace > 0.0, "Pressing Gas with another finger keeps the wheel re-grip grace")
	for i in 12: hud.step(0.01)
	_check(hud.steer_value >= 0.8 * 0.65, "120 ms after wheel release, with Gas held, the lock is still mostly held (steer %.2f)" % hud.steer_value)
	_touch(61, false, hud.gas_rect.get_center())
	await process_frame
	hud.steer_value = 0.0
	hud._regrip_grace = 0.0
	hud.set_process(true)
	_touch(41, true, center + Vector2(0, -radius * 0.9))
	await process_frame
	hud.steer_value = 0.8
	_touch(41, false, center + Vector2(0, -radius * 0.9))
	await process_frame
	hud.cancel_all()
	for i in 12: hud.step(0.01)
	_check(hud._regrip_grace == 0.0 and hud.steer_value < 0.8 * 0.65, "cancel_all clears the grace so the wheel springs back at once (steer %.2f)" % hud.steer_value)
	hud.steer_value = 0.8
	_touch(42, true, center + Vector2(0, -radius * 0.9))
	await process_frame
	hud.steer_value = 0.8
	hud.clear_pointer(42)
	for i in 12: hud.step(0.01)
	_check(hud._wheel_pointer == -2 and hud._regrip_grace == 0.0 and hud.steer_value < 0.8 * 0.65, "clear_pointer drops the wheel without arming a grace (steer %.2f)" % hud.steer_value)
	_touch(42, false, center + Vector2(0, -radius * 0.9))
	await process_frame
	hud.steer_value = 0.8
	hud._regrip_grace = 0.0
	hud.set_key_steer(false, true)
	hud.set_key_steer(false, false)
	for i in 12: hud.step(0.01)
	_check(hud._regrip_grace == 0.0 and hud.steer_value < 0.8 * 0.65, "A keyboard release arms no grace (steer %.2f)" % hud.steer_value)
	# Releasing the wheel while D is held must not defer a grace to the
	# moment the key is released.
	_free_key_event(KEY_D, true)
	await process_frame
	_touch(43, true, center + Vector2(0, -radius * 0.9))
	await process_frame
	hud.steer_value = 0.8
	_touch(43, false, center + Vector2(0, -radius * 0.9))
	await process_frame
	_check(hud._regrip_grace == 0.0, "Releasing the wheel while D is held arms no grace")
	_free_key_event(KEY_D, false)
	await process_frame
	_check(hud._regrip_grace == 0.0, "Releasing D afterwards still arms no deferred grace")
	for i in 12: hud.step(0.01)
	_check(hud.steer_value < 0.8 * 0.65, "After D release the wheel springs back at once (steer %.2f)" % hud.steer_value)
	hud.steer_value = 0.0
	hud.steer_value = 0.1
	_touch(44, true, center + Vector2(0, -radius * 0.9))
	await process_frame
	hud.steer_value = 0.1
	_touch(44, false, center + Vector2(0, -radius * 0.9))
	await process_frame
	_check(hud._regrip_grace == 0.0, "Releasing near straight arms no grace")
	hud.steer_value = 0.0
	# Stage A: the bottom-left apron grabs the wheel without stealing
	# Exit, pedal hit-slop stops at the shared midpoint, and a second
	# finger never hijacks an active wheel drag.
	var corner_point := Vector2(maxf(2.0, hud.wheel_rect.position.x - 6.0 * hud._scale), hud.wheel_rect.end.y - 2.0)
	_touch(45, true, corner_point)
	await process_frame
	_check(hud._wheel_pointer == 45 and hud._exit_pointer == -2 and _world.is_free_drive_active(), "Bottom-left corner touch grabs the wheel apron without stealing Exit")
	_touch(45, false, corner_point)
	await process_frame
	_touch(46, true, hud.exit_rect.get_center())
	await process_frame
	_check(hud._exit_pointer == 46 and hud._wheel_pointer == -2, "Exit press claims Exit ahead of the wheel zone")
	_touch(46, false, center)
	await process_frame
	_check(_world.is_free_drive_active(), "Releasing an Exit press outside its rect does not exit")
	var pedal_mid_x: float = (hud.brake_rect.end.x + hud.gas_rect.position.x) * 0.5
	var pedal_mid_y := maxf(hud.brake_rect.position.y, hud.gas_rect.position.y) + 10.0
	_check(hud._brake_hit_rect().has_point(Vector2(pedal_mid_x - 2.5 * hud._scale, pedal_mid_y)) and not hud._gas_hit_rect().has_point(Vector2(pedal_mid_x - 2.5 * hud._scale, pedal_mid_y)), "Just left of the pedal dead gap belongs to Brake alone")
	_check(hud._gas_hit_rect().has_point(Vector2(pedal_mid_x + 2.5 * hud._scale, pedal_mid_y)) and not hud._brake_hit_rect().has_point(Vector2(pedal_mid_x + 2.5 * hud._scale, pedal_mid_y)), "Just right of the pedal dead gap belongs to Gas alone")
	_check(not hud._brake_hit_rect().has_point(Vector2(pedal_mid_x, pedal_mid_y)) and not hud._gas_hit_rect().has_point(Vector2(pedal_mid_x, pedal_mid_y)), "The midpoint between Brake and Gas stays neutral")
	_touch(47, true, Vector2(hud.gas_rect.position.x - 4.0 * hud._scale, hud.gas_rect.get_center().y))
	await process_frame
	_check(hud._gas_pointer == 47 and hud._brake_pointer == -2, "A near-miss touch left of Gas still grabs Gas, not Brake")
	_touch(47, false, Vector2(hud.gas_rect.position.x - 4.0 * hud._scale, hud.gas_rect.get_center().y))
	await process_frame
	_touch(48, true, Vector2(hud.brake_rect.position.x + 4.0 * hud._scale, hud.brake_rect.position.y - 4.0 * hud._scale))
	await process_frame
	_check(hud._brake_pointer == 48 and hud._door_pointer == -2, "A near-miss touch above Brake grabs Brake, not Door")
	_touch(48, false, Vector2(hud.brake_rect.position.x + 4.0 * hud._scale, hud.brake_rect.position.y - 4.0 * hud._scale))
	await process_frame
	_touch(50, true, center + Vector2(0, -radius * 0.9))
	await process_frame
	_check(hud._wheel_pointer == 50, "Second-finger fixture: pointer 50 holds the wheel")
	_touch(51, true, center + Vector2(radius * 0.9, 0))
	await process_frame
	_check(hud._wheel_pointer == 50 and hud._swallowed_pointers.has(51), "A second finger on the wheel halo does not steal the drag")
	var steer_before_hijack: float = hud.steer_value
	_drag(51, center + Vector2(radius * 0.9, 10.0), Vector2(0, 10.0))
	await process_frame
	_check(hud._wheel_pointer == 50 and hud._swallowed_pointers.has(51) and not view._touches.has(51) and is_equal_approx(hud.steer_value, steer_before_hijack), "Dragging with the second finger does not steer or leak to the camera")
	_touch(51, false, center + Vector2(radius * 0.9, 10.0))
	await process_frame
	_check(not hud._swallowed_pointers.has(51) and not view._touches.has(51), "Releasing the rejected finger leaks nothing to the camera or Main")
	_drag(50, center + Vector2(radius * 0.3, -radius * 0.9), Vector2(radius * 0.3, 0.0))
	await process_frame
	_check(hud._wheel_pointer == 50 and hud.steer_value > 0.05, "The owning finger still steers after the second finger lifts")
	_touch(50, false, center + Vector2(radius * 0.3, -radius * 0.9))
	await process_frame
	hud.steer_value = 0.0
	hud._regrip_grace = 0.0
	# The rejected finger is also swallowed whole in the unlocked cab view:
	# its press, drag and release reach neither the camera nor Main.
	_free_key_event(KEY_C, true)
	_free_key_event(KEY_C, false)
	await process_frame
	await process_frame
	_check(not _world.chase_camera, "Cab fixture for the second-finger leak check")
	_touch(54, true, center + Vector2(0, -radius * 0.9))
	await process_frame
	var cab_yaw: float = view._look_yaw
	var cab_pitch: float = view._look_pitch
	_touch(55, true, center + Vector2(radius * 0.9, 0))
	await process_frame
	_drag(55, center + Vector2(radius * 0.9, 40.0), Vector2(0, 40.0))
	await process_frame
	_check(hud._wheel_pointer == 54 and hud._swallowed_pointers.has(55) and not view._touches.has(55) and is_equal_approx(view._look_yaw, cab_yaw) and is_equal_approx(view._look_pitch, cab_pitch), "In cab, a second finger on the wheel neither steals nor rotates the camera")
	_touch(55, false, center + Vector2(radius * 0.9, 40.0))
	await process_frame
	_check(not hud._swallowed_pointers.has(55) and not view._touches.has(55) and is_equal_approx(view._look_yaw, cab_yaw) and is_equal_approx(view._look_pitch, cab_pitch), "In cab, releasing the rejected finger leaks nothing")
	# A mid-drive cancel keeps a still-held rejected finger swallowed
	# until it lifts, instead of leaking its drag and release.
	_touch(68, true, center + Vector2(radius * 0.9, 0))
	await process_frame
	view.cancel_input(true)
	await process_frame
	_check(hud._swallowed_pointers.has(68) and hud._wheel_pointer == -2, "cancel_input during the drive keeps the rejected finger tracked")
	var yaw_after_cancel: float = view._look_yaw
	var pitch_after_cancel: float = view._look_pitch
	_drag(68, center + Vector2(radius * 0.9, 40.0), Vector2(0, 40.0))
	await process_frame
	_check(hud._swallowed_pointers.has(68) and not view._touches.has(68) and is_equal_approx(view._look_yaw, yaw_after_cancel) and is_equal_approx(view._look_pitch, pitch_after_cancel), "Dragging the still-held rejected finger after cancel leaks nothing")
	_touch(68, false, center + Vector2(radius * 0.9, 40.0))
	await process_frame
	_check(not hud._swallowed_pointers.has(68) and _world._active_index == -1, "Releasing the still-held rejected finger after cancel leaks nothing")
	_touch(54, false, center + Vector2(radius * 0.9, 40.0))
	await process_frame
	_check(_world._active_index == -1 and not view._touches.has(54) and not view._touches.has(55), "No leaked touch remains in Main or the 3D view after the cab cycle")
	_free_key_event(KEY_C, true)
	_free_key_event(KEY_C, false)
	await process_frame
	await process_frame
	_check(_world.chase_camera, "Chase view restored after the cab leak check")
	hud.steer_value = 0.0
	hud._regrip_grace = 0.0
	# Reused pointer indices: a fresh press drops the stale claim for that
	# index (gas, then wheel) while other fingers keep theirs.
	_touch(8, true, hud.gas_rect.get_center())
	await process_frame
	await process_frame
	_check(hud._gas_pointer == 8 and hud.gas_held, "Reused-index fixture: pointer 8 holds gas")
	_touch(8, true, Vector2(640, 180))
	await process_frame
	await process_frame
	_check(hud._gas_pointer == -2 and not hud.gas_held and not view._touches.has(8) and view._look_yaw == 0.0 and view._look_pitch == 0.0, "Fresh press reusing index 8 drops the stale gas claim and is swallowed by the locked chase camera")
	_touch(8, false, Vector2(640, 180))
	_touch(9, true, center + Vector2(0, -radius * 0.9))
	await process_frame
	_check(hud._wheel_pointer == 9, "Reused-index fixture: pointer 9 holds the wheel")
	_touch(9, true, hud.gas_rect.get_center())
	await process_frame
	_check(hud._wheel_pointer == -2 and hud._gas_pointer == 9 and hud.gas_held, "Fresh press reusing index 9 moves the claim from wheel to gas")
	_touch(9, false, hud.gas_rect.get_center())
	await process_frame
	# Scoped keyboard.
	_free_key_event(KEY_W, true)
	await process_frame
	_check(hud.gas_held and hud._gas_hint.visible, "W holds gas and reveals the keycap hints")
	_free_key_event(KEY_W, false)
	_free_key_event(KEY_A, true)
	await create_timer(0.45).timeout
	_check(hud.steer_value < -0.5, "A ramps the wheel smoothly left (steer %.2f)" % hud.steer_value)
	_free_key_event(KEY_A, false)
	await create_timer(0.5).timeout
	_check(absf(hud.steer_value) < 0.2, "Releasing A springs the wheel back (steer %.2f)" % hud.steer_value)
	# Physical keys are tracked independently: releasing W while Up is held
	# (or A while Left is held) must not drop the action.
	_free_key_event(KEY_W, true)
	_free_key_event(KEY_UP, true)
	_free_key_event(KEY_W, false)
	await process_frame
	_check(hud.gas_held, "Releasing W keeps gas while Up is still held")
	_free_key_event(KEY_UP, false)
	await process_frame
	_check(not hud.gas_held, "Releasing both gas aliases releases gas")
	_free_key_event(KEY_A, true)
	_free_key_event(KEY_LEFT, true)
	_free_key_event(KEY_A, false)
	await create_timer(0.45).timeout
	_check(hud.steer_value < -0.5, "Releasing A keeps left steer while Left is still held (steer %.2f)" % hud.steer_value)
	_free_key_event(KEY_LEFT, false)
	await create_timer(0.5).timeout
	_free_key_event(KEY_S, true)
	await process_frame
	_check(hud.brake_held and hud.reverse_held, "S is brake with the deliberate reverse")
	_free_key_event(KEY_S, false)
	_free_key_event(KEY_SPACE, true)
	await process_frame
	_check(hud.brake_held and not hud.reverse_held, "Space brakes only and can never reverse")
	_free_key_event(KEY_SPACE, false)
	var chase_now := _world.chase_camera
	_free_key_event(KEY_C, true)
	_free_key_event(KEY_C, false)
	await process_frame
	_check(_world.chase_camera != chase_now and _world.is_free_drive_active(), "C toggles chase/cab without leaving Free Drive")
	_check(not _world.chase_camera and view._look_reset.visible, "The forward-look button returns when C toggles Free Drive to the cab view")
	_free_key_event(KEY_H, true)
	_free_key_event(KEY_H, false)
	await process_frame
	_check(car._horn.playing, "H honks the toy car")
	_free_key_event(KEY_ESCAPE, true)
	await process_frame
	await process_frame
	_check(not _world.is_free_drive_active() and not car.free_drive and _world.chase_camera == old_chase and view._wheel_button.visible, "Esc exits Free Drive, restores the chase choice and brings the wheel button back")
	view._wheel_button.pressed.emit()
	await process_frame
	await process_frame
	_check(_world.is_free_drive_active() and car.free_drive, "Free Drive re-enters from the wheel button after Esc")
	_touch(6, true, hud.exit_rect.get_center())
	_touch(6, false, hud.exit_rect.get_center())
	await process_frame
	await process_frame
	_check(not _world.is_free_drive_active() and not car.free_drive, "The [wheel x] exit button ends Free Drive cleanly")
	view._wheel_button.pressed.emit()
	await process_frame
	await process_frame
	_check(_world.is_free_drive_active() and car.free_drive, "Free Drive re-enters once more for the remaining checks")
	# 3D steering sign: holding W+D turns the actual chase camera forward
	# vector to the RIGHT of where it started.
	await process_frame
	await process_frame
	await _settle()
	var cam_right0: Vector3 = view.view.camera.global_transform.basis.x
	var cam_fwd0: Vector3 = -view.view.camera.global_transform.basis.z
	_free_key_event(KEY_W, true)
	_free_key_event(KEY_D, true)
	await create_timer(0.6).timeout
	_free_key_event(KEY_W, false)
	_free_key_event(KEY_D, false)
	var cam_fwd1: Vector3 = -view.view.camera.global_transform.basis.z
	_check(cam_right0.dot(cam_fwd1) > 0.02 and cam_fwd0.dot(cam_fwd1) < 0.999, "W+D rotates the 3D chase camera forward to the RIGHT (right-forward dot %.3f)" % cam_right0.dot(cam_fwd1))
	var pose_frame: Transform3D = view.view.pose_frame(view.current_vehicle())
	var car_fwd_h := Vector3(pose_frame.basis.x.x, 0.0, pose_frame.basis.x.z).normalized()
	var cam_fwd_h := Vector3(cam_fwd1.x, 0.0, cam_fwd1.z).normalized()
	var behind_angle: float = car_fwd_h.angle_to(cam_fwd_h)
	_check(behind_angle < 0.02, "Steering tightly keeps the chase camera locked directly behind the car heading (%.4f rad behind car rotation %.3f)" % [behind_angle, car.rotation])
	await create_timer(0.4).timeout
	# Focus loss clears every held input but keeps the session calm.
	_touch(5, true, hud.gas_rect.get_center())
	await process_frame
	await process_frame
	_check(hud.gas_held, "Gas is held again before the focus-loss check")
	view.cancel_input(true)
	await process_frame
	_check(hud._gas_pointer == -2 and hud._wheel_pointer == -2 and not hud.gas_held and not _world._free_drive.gas_held and _world.is_free_drive_active(), "Cancel/focus loss clears all held driving inputs, session parked calm")
	_touch(5, false, hud.gas_rect.get_center())
	await process_frame
	# Narrow phones while driving: touch zones fit and stay disjoint, the
	# top-left row never reaches the Environment button, and both buttons
	# stay hit-testable with the fleet shelf closed and open.
	for viewport in [Vector2i(1280, 800), Vector2i(360, 640), Vector2i(412, 640), Vector2i(430, 640), Vector2i(448, 640), Vector2i(2000, 1200), Vector2i(2400, 1080)]:
		var w: int = viewport.x
		root.size = viewport
		await process_frame
		await process_frame
		view._resize()
		await process_frame
		var narrow_bounds := Rect2(Vector2.ZERO, root.get_visible_rect().size)
		var zones: Array[Rect2] = [hud.wheel_rect, hud.exit_rect, hud.brake_rect, hud.gas_rect]
		var zones_ok := true
		for i in zones.size():
			zones_ok = zones_ok and zones[i].has_area() and narrow_bounds.encloses(zones[i])
			for j in range(i + 1, zones.size()):
				zones_ok = zones_ok and not _rects_overlap(zones[i], zones[j])
		zones_ok = zones_ok and hud._rotator.size.is_equal_approx(hud.wheel_rect.size) and hud._exit_button.size.is_equal_approx(hud.exit_rect.size)
		zones_ok = zones_ok and hud._gas_pedal.size.is_equal_approx(hud.gas_rect.size) and hud._brake_pedal.size.is_equal_approx(hud.brake_rect.size)
		_check(zones_ok, "Free Drive at %dx%d: all four controls fit, draw at their hit sizes, and stay pairwise disjoint" % [w, viewport.y])
		# Effective hit zones (pedal slop and the wheel halo/apron predicate
		# included, Door shown) stay pairwise disjoint, not just drawn rects.
		hud._door_button.visible = true
		var brake_hit: Rect2 = hud._brake_hit_rect()
		var gas_hit: Rect2 = hud._gas_hit_rect()
		var eff_ok: bool = not _rects_overlap(brake_hit, gas_hit) \
			and not _rects_overlap(brake_hit, hud.door_rect) \
			and not _rects_overlap(gas_hit, hud.door_rect) \
			and not _rects_overlap(brake_hit, hud.exit_rect) \
			and not _rects_overlap(gas_hit, hud.exit_rect) \
			and not _rects_overlap(hud.door_rect, hud.exit_rect) \
			and not hud._wheel_hit(hud.exit_rect.get_center()) \
			and not hud._wheel_hit(hud.door_rect.get_center()) \
			and not hud._wheel_hit(hud.brake_rect.get_center()) \
			and not hud._wheel_hit(hud.gas_rect.get_center())
		var wheel_pad: float = 4.0 * hud._scale
		var probe_step: float = maxf(2.0, hud._scale * 2.0)
		var halo_r: float = hud.wheel_radius() * 1.35
		var probe_max_x: float = hud.wheel_center().x + halo_r + 4.0
		var probe_x := 0.0
		while eff_ok and probe_x <= probe_max_x:
			var probe_y: float = maxf(0.0, hud.wheel_center().y - halo_r - 4.0)
			while eff_ok and probe_y < narrow_bounds.size.y:
				var probe := Vector2(probe_x, probe_y)
				if hud._wheel_hit(probe) and (hud.exit_rect.grow(wheel_pad).has_point(probe) or brake_hit.grow(wheel_pad).has_point(probe) or gas_hit.grow(wheel_pad).has_point(probe) or hud.door_rect.grow(wheel_pad).has_point(probe)):
					eff_ok = false
				probe_y += probe_step
			probe_x += probe_step
		_check(eff_ok, "Free Drive at %dx%d: effective hit zones (wheel halo/apron, pedal slop, Exit, Door) stay pairwise disjoint" % [w, viewport.y])
		var brake_edge := Vector2(brake_hit.position.x - 1.0, hud.brake_rect.get_center().y)
		var door_edge := Vector2(hud.door_rect.position.x - 1.0, hud.door_rect.get_center().y)
		var exit_edge := Vector2(hud.exit_rect.position.x - 1.0, hud.exit_rect.get_center().y)
		var neutral_ok: bool = not hud._wheel_hit(brake_edge) and not brake_hit.has_point(brake_edge) \
			and not hud._wheel_hit(door_edge) and not hud.door_rect.has_point(door_edge) \
			and not hud._wheel_hit(exit_edge) and not hud.exit_rect.has_point(exit_edge)
		_check(neutral_ok, "Free Drive at %dx%d: a neutral strip separates the wheel zone from Brake, Door and Exit" % [w, viewport.y])
		hud._door_button.visible = false
		if w in [360, 1280]:
			var scale: float = hud._scale
			var usable: float = narrow_bounds.size.y - hud._safe_bottom
			var previous_diameter := minf(clampf(usable * 0.28, 112.0 * scale, 164.0 * scale), narrow_bounds.size.x * 0.32)
			_check(hud.wheel_rect.size.x >= 1.24 * previous_diameter and is_equal_approx(hud._hub.size.x, hud.wheel_rect.size.x * 0.39),
				"The larger rim and smaller horn ratio fit at %dx%d" % [w, viewport.y])
		if w >= 1280: continue
		for shelf_open in [false, true]:
			if shelf_open: view._toggle_cab_picker()
			else: view._cab_picker.close()
			view._resize()
			await process_frame
			var env_rect := view._env_button.get_global_rect()
			var chase_rect := view._chase_button.get_global_rect()
			var row_ok: bool = view._env_button.visible and view._chase_button.visible and not view._look_reset.visible and narrow_bounds.encloses(env_rect) and narrow_bounds.encloses(chase_rect)
			row_ok = row_ok and not _rects_overlap(env_rect, view._pill_rect) and not _rects_overlap(env_rect, chase_rect)
			row_ok = row_ok and view._hud_button_at(env_rect.get_center()) == view._env_button and view._hud_button_at(chase_rect.get_center()) == view._chase_button
			_check(row_ok, "Narrow %dpx Free Drive (shelf %s): env and chase buttons neither overlap nor lose hit-testing while look-reset stays hidden in the locked chase" % [w, "open" if shelf_open else "closed"])
		view._cab_picker.close()
	root.size = old_size
	await process_frame
	await process_frame
	view._resize()
	await process_frame
	# Switching the cab subject hands the car back.
	view._select_cab(loco_id if loco_id != 0 else car_id)
	await process_frame
	await process_frame
	_check(not _world.is_free_drive_active() and not car.free_drive, "Switching the cab subject ends Free Drive cleanly")
	# Re-enter, then leave 3D: also a clean handback, no idle timeout between.
	view.set_mode(ViewMode.CAB, car_id)
	await _settle()
	view._wheel_button.pressed.emit()
	await process_frame
	await process_frame
	_check(_world.is_free_drive_active(), "Free Drive re-enters from the wheel button")
	for i in 30: _world._free_drive.step(1.0 / 60.0)
	_check(_world.is_free_drive_active(), "Free Drive has no idle timeout while standing")
	view.set_mode(ViewMode.LANDSCAPE)
	await process_frame
	await process_frame
	_check(not _world.is_free_drive_active() and not car.free_drive, "Leaving the cab to the landscape ends Free Drive cleanly")
	# Android Back: popovers first, then a clean Free Drive exit; the app
	# never quits mid-drive (quit_on_go_back stays claimed throughout).
	view.set_mode(ViewMode.CAB, car_id)
	await _settle()
	view._wheel_button.pressed.emit()
	await process_frame
	await process_frame
	_check(_world.is_free_drive_active() and not quit_on_go_back, "Back fixture: Free Drive claims Android Back")
	view._toggle_cab_picker()
	await process_frame
	_world.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	_check(not view._cab_picker.opened and _world.is_free_drive_active(), "Back closes the fleet shelf first and keeps driving")
	_world.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	await process_frame
	_check(not _world.is_free_drive_active() and view.mode == ViewMode.CAB, "The next Back exits Free Drive cleanly instead of quitting")
	view._wheel_button.pressed.emit()
	await process_frame
	await process_frame
	_check(_world.is_free_drive_active(), "Back fixture re-enters for the Environment case")
	view._toggle_env_panel()
	await process_frame
	_world.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	_check(not view._env_open and _world.is_free_drive_active(), "Back closes the Environment popover first and keeps driving")
	_world.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	await process_frame
	_check(not _world.is_free_drive_active(), "The next Back exits Free Drive after Environment")
	view._wheel_button.pressed.emit()
	await process_frame
	await process_frame
	_world.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	await process_frame
	_check(not _world.is_free_drive_active() and car.free_drive == false, "Back with no popovers open exits Free Drive directly")
	await _settle()
	_check(await BackChecks.bare_view_leaves(_world, _settle), "Android Back ownership releases after the drive ends")
	# Dismissing popovers outside Free Drive also releases Back ownership:
	# the fleet shelf via its x, Escape and an outside tap, and the
	# Environment popover via an outside tap and via opening the shelf.
	view._toggle_cab_picker()
	await process_frame
	_check(view._cab_picker.opened and not quit_on_go_back, "The fleet shelf alone claims Back while open")
	_tap(view._cab_picker._close.get_global_rect().get_center())
	await process_frame
	await process_frame
	_check(not view._cab_picker.opened and await BackChecks.bare_view_leaves(_world, _settle), "Dismissing the fleet shelf with x releases Back ownership")
	view._toggle_cab_picker()
	await process_frame
	_free_key_event(KEY_ESCAPE, true)
	_free_key_event(KEY_ESCAPE, false)
	await process_frame
	await process_frame
	_check(not view._cab_picker.opened and await BackChecks.bare_view_leaves(_world, _settle), "Dismissing the fleet shelf with Escape releases Back ownership")
	view._toggle_cab_picker()
	await process_frame
	_tap(Vector2(1200, 650))
	await process_frame
	await process_frame
	_check(not view._cab_picker.opened and await BackChecks.bare_view_leaves(_world, _settle), "Dismissing the fleet shelf with an outside tap releases Back ownership")
	_tap(view._env_button.get_global_rect().get_center())
	await process_frame
	await process_frame
	_check(view._env_open and not quit_on_go_back, "The Environment popover alone claims Back while open")
	_tap(Vector2(640, 180))
	await process_frame
	await process_frame
	_check(not view._env_open and await BackChecks.bare_view_leaves(_world, _settle), "Dismissing Environment with an outside tap releases Back ownership")
	_tap(view._env_button.get_global_rect().get_center())
	await process_frame
	await process_frame
	view._toggle_cab_picker()
	await process_frame
	_check(not view._env_open and view._cab_picker.opened and not quit_on_go_back, "Opening the shelf closes Environment; Back stays claimed by the shelf")
	_tap(view._cab_picker._close.get_global_rect().get_center())
	await process_frame
	await process_frame
	_check(not view._cab_picker.opened and await BackChecks.bare_view_leaves(_world, _settle), "Closing the shelf after Environment releases Back ownership")
	# Restore the state the following checks expect (cab on the locomotive).
	if loco_id != 0: view.set_mode(ViewMode.CAB, loco_id)
	await _settle()
	root.size = old_size
	await process_frame
	await process_frame
	view._resize()
	_check(_world.chase_camera == old_chase, "The chase preference is restored after the final handback")

## Stage B: three live-switchable steering modes. Layout budget on
## four device sizes, the top-bar popover (routing, mutual exclusion,
## dimmed unsupported tilt), arrows ramp/slide/horn, the pure
## TiltSteering math through injected sensors, and tilt HUD
## integration (calibration tap, keyboard override, zero fallback).
func _tilt_gravity(deg: float, flat := false) -> Vector3:
	var a := deg_to_rad(deg)
	if flat:
		return Vector3(sin(a), 0.0, -cos(a)) * 9.81
	return Vector3(sin(a), -cos(a), 0.0) * 9.81


## The Driving Assistant button (Free Drive II, Stage D): place, one tap, the
## amber rim while it eases off, and no repaints in between.
func _free_drive_assist_button_checks(view: ViewMode, hud) -> void:
	var drive = _world._free_drive
	var button = view._assist_button
	var old_size := root.size
	_check(not drive.assist_enabled and button.visible and not button.chosen and not button.easing and button.tooltip_text == "Asistent řízení", "The assistant button is there in Free Drive and starts off")
	for dims in [Vector2i(360, 640), Vector2i(430, 900), Vector2i(1280, 720), Vector2i(2000, 1200), Vector2i(2400, 1080)]:
		root.size = dims
		await process_frame
		await process_frame
		view._resize()
		hud.step(1.0 / 60.0)
		var rect: Rect2 = button.get_global_rect()
		var problems: Array[String] = []
		if not Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(rect): problems.append("off screen")
		for other in [view._bird_button, view._cab_button, view._chase_button, view._steer_button, view._env_button]:
			if other.visible and _rects_overlap(rect, other.get_global_rect()): problems.append(other.tooltip_text)
		for zone in [hud.wheel_rect, hud.arrows_rect, hud.tilt_rect, hud.horn_rect, hud.exit_rect, hud.brake_rect, hud.gas_rect, hud.speedometer_rect]:
			if _rects_overlap(rect, zone): problems.append("driving control %s" % zone)
		view._toggle_steering_popover()
		await process_frame
		await process_frame
		if not view._steer_panel.visible or _rects_overlap(rect, view._steer_panel.get_global_rect()): problems.append("steering popover")
		view._toggle_steering_popover()
		_check(problems.is_empty() and is_equal_approx(rect.size.x, view._steer_button.get_global_rect().size.x) and rect.size.x >= 40.0 * hud._scale, "Assistant button %dx%d: inside the screen and clear of everything (%s, %s)" % [dims.x, dims.y, rect, problems])
	root.size = old_size
	await process_frame
	await process_frame
	view._resize()
	await _settle()
	# One tap beside held Gas: the drive, the pedal and the speed stay.
	var spot: Vector2 = button.get_global_rect().get_center()
	_check(view._blocked(spot), "The assistant button keeps its touches from the camera")
	_touch(51, true, hud.gas_rect.get_center())
	for i in 10: await process_frame
	var before: Array = [view._look_yaw, view._look_pitch, hud.steer_value]
	for expected in [true, false, true]:
		var speed: float = drive.drive_speed
		_touch_tap(52, spot)
		await process_frame
		await process_frame
		_check(drive.assist_enabled == expected and button.chosen == expected and not view._steer_open, "One tap switches the assistant %s" % ("on" if expected else "off"))
		_check(_world.is_free_drive_active() and hud._gas_pointer == 51 and hud.gas_held and drive.gas_held and drive.drive_speed >= speed - 12.0 and before == [view._look_yaw, view._look_pitch, hud.steer_value], "The switch mid-drive keeps the session, the pedal, the wheel and the camera (%.1f -> %.1f)" % [speed, drive.drive_speed])
	_touch(51, false, hud.gas_rect.get_center())
	await process_frame
	# The rim follows the discrete cue alone.
	var was_paused: bool = _world.simulation_paused
	_world.simulation_paused = true
	drive.assist.cue_state = drive.Assist.Cue.LANE
	for i in 3: await process_frame
	var draws := [0]
	var probe := func(): draws[0] += 1
	button.draw.connect(probe)
	for i in 20:
		drive.assist.cue_state = drive.Assist.Cue.LANE if i % 2 else drive.Assist.Cue.IDLE
		drive.assist.steer_nudge = 0.02 * i
		await process_frame
	_check(draws[0] == 0 and button.chosen and not button.easing, "Following a road repaints nothing (%d draws)" % draws[0])
	drive.assist.cue_state = drive.Assist.Cue.YIELD
	for i in 20:
		drive.assist.speed_cap = 60.0 - i
		await process_frame
	_check(draws[0] == 1 and button.easing, "Easing off lights the amber rim with a single repaint (%d draws)" % draws[0])
	drive.assist.cue_state = drive.Assist.Cue.LANE
	for i in 5: await process_frame
	_check(draws[0] == 2 and not button.easing, "The rim goes out with one more repaint (%d draws)" % draws[0])
	button.draw.disconnect(probe)
	# The wheel shows what the assistant steers, without feeding it back as the child's input.
	hud.set_process(false)
	hud.set_suspended(false)
	hud.steer_value = 0.0
	var rolling: float = drive.drive_speed
	drive.drive_speed = 40.0
	for side in [1.0, -1.0]:
		drive.assist.steer_nudge = 0.0
		for i in 60: hud.step(1.0 / 60.0)
		drive.assist.steer_nudge = 0.5 * side
		hud.step(1.0 / 60.0)
		var first: float = hud._rotator.rotation * side
		for i in 60: hud.step(1.0 / 60.0)
		_check(first > 0.0 and first < deg_to_rad(20.0) and is_equal_approx(hud._rotator.rotation, deg_to_rad(42.5 * side)), "The wheel turns smoothly with the assistant to the %s" % ("right" if side > 0.0 else "left"))
		_check(hud.steer_value == 0.0 and drive.steer_input == 0.0, "The assistant's turn is never read back as the child's steering")
	drive.drive_speed = 0.0
	for i in 60: hud.step(1.0 / 60.0)
	_check(hud._rotator.rotation == 0.0, "The wheel comes back once the vehicle stands")
	drive.drive_speed = 40.0
	for i in 60: hud.step(1.0 / 60.0)
	drive.assist_enabled = false
	for i in 60: hud.step(1.0 / 60.0)
	_check(hud._rotator.rotation == 0.0, "Without the assistant the wheel shows the child's steering alone")
	drive.assist_enabled = true
	drive.drive_speed = rolling
	hud.set_process(true)
	_world.simulation_paused = was_paused
	_world.request_free_drive_assist(false)
	_check(not button.chosen and not button.easing, "Switched off from elsewhere, the button follows at once")


func _free_drive_steering_checks(view: ViewMode, hud) -> void:
	var drive = _world._free_drive
	# The caller's horn counter asserts absolute counts later, so park
	# every existing horn connection while these checks honk legally.
	var parked_horn_connections: Array = []
	for conn in hud.horn_requested.get_connections():
		parked_horn_connections.append(conn.callable)
		hud.horn_requested.disconnect(conn.callable)
	# Synthetic step loops below must not race real frame deltas.
	hud.set_process(false)
	_check(hud.steering_mode == "wheel" and _world.free_drive_steering_mode == "wheel", "Steering fixture starts in the default wheel mode")
	_check(view._steer_button.visible and view._steer_button.icon_name == "steering_wheel", "The steering-mode button shows the wheel pictogram in Free Drive")
	# --- Layout budget on device sizes -------------------------------------
	for dims in [Vector2i(430, 640), Vector2i(1280, 720), Vector2i(2000, 1200), Vector2i(2400, 1080)]:
		root.size = dims
		await process_frame
		await process_frame
		view._resize()
		hud.set_steering_mode("arrows")
		var s: float = hud._scale
		var zones: Array = [hud.arrows_rect, hud.horn_rect, hud.exit_rect, hud.brake_rect, hud.gas_rect]
		var clash := false
		for i in zones.size():
			for j in range(i + 1, zones.size()):
				clash = clash or _rects_overlap(zones[i], zones[j])
		_check(not clash and hud.arrow_left_rect.size.x >= 40.0 * s and hud.arrow_left_rect.size.y >= 40.0 * s and hud.arrow_right_rect.size.x >= 40.0 * s, "Arrows layout %dx%d: pads are toddler-sized with no overlap (pad %s, scale %.2f)" % [dims.x, dims.y, str(hud.arrow_left_rect.size), s])
		_check(_rect_gap_px(hud.arrows_rect, hud.exit_rect) >= 18.0 * s - 0.5 and _rect_gap_px(hud.arrows_rect, hud.brake_rect) >= 18.0 * s - 0.5 and _rect_gap_px(hud.horn_rect, hud.exit_rect) > 0.0, "Arrows layout %dx%d: neutral gaps to Exit and Brake (exit %.1f, brake %.1f at scale %.2f)" % [dims.x, dims.y, _rect_gap_px(hud.arrows_rect, hud.exit_rect), _rect_gap_px(hud.arrows_rect, hud.brake_rect), s])
		hud.set_steering_mode("tilt")
		_check(hud.tilt_rect.size.x >= 100.0 * s and not _rects_overlap(hud.tilt_rect, hud.exit_rect) and not _rects_overlap(hud.tilt_rect, hud.brake_rect) and not _rects_overlap(hud.horn_rect, hud.exit_rect), "Tilt layout %dx%d: level bar and horn sit clear of Exit and Brake" % [dims.x, dims.y])
		hud.set_steering_mode("wheel")
		var steer_rect := view._steer_button.get_global_rect()
		var env_rect := view._env_button.get_global_rect()
		_check(view._steer_button.visible and Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(steer_rect) and not _rects_overlap(steer_rect, env_rect) and steer_rect.end.x <= env_rect.position.x + 0.5, "Top row %dx%d: steering button inside the screen, clear of Environment (steer %s)" % [dims.x, dims.y, str(steer_rect)])
	root.size = Vector2i(1280, 800)
	await process_frame
	await process_frame
	view._resize()
	await _settle()
	# --- Popover routing ------------------------------------------------------
	_tap(view._steer_button.get_global_rect().get_center())
	await process_frame
	await process_frame
	_check(view._steer_open and view._steer_panel.visible and Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(view._steer_panel.get_global_rect()), "Steering button opens its popover inside the viewport")
	_tap(view._steer_buttons["arrows"].get_global_rect().get_center())
	await process_frame
	await process_frame
	_check(hud.steering_mode == "arrows" and _world.free_drive_steering_mode == "arrows" and not view._steer_open, "Tapping the Arrows tile switches live, persists the choice and closes")
	_check(view._steer_button.icon_name == "steer_arrows", "The steering button shows the Arrows pictogram while Arrows is active")
	_tap(view._steer_button.get_global_rect().get_center())
	await process_frame
	await process_frame
	_tap(view._steer_buttons["wheel"].get_global_rect().get_center())
	await process_frame
	await process_frame
	_check(hud.steering_mode == "wheel" and _world.free_drive_steering_mode == "wheel" and view._steer_button.icon_name == "steering_wheel", "Tapping the Wheel tile returns to the default wheel")
	_tap(view._steer_button.get_global_rect().get_center())
	await process_frame
	await process_frame
	_tap(Vector2(640, 180))
	await process_frame
	await process_frame
	_check(not view._steer_open and hud.steering_mode == "wheel" and view._look_yaw == 0.0, "A tap outside the popover closes it without touching the camera")
	_tap(view._steer_button.get_global_rect().get_center())
	await process_frame
	await process_frame
	_free_key_event(KEY_ESCAPE, true)
	await process_frame
	_free_key_event(KEY_ESCAPE, false)
	await process_frame
	_check(not view._steer_open and _world.is_free_drive_active(), "Escape closes the steering popover before it would exit driving")
	view._toggle_steering_popover()
	_check(view._steer_open, "The popover reopens for the mutual-exclusion checks")
	view._toggle_env_panel()
	_check(view._env_open and not view._steer_open, "Opening Environment closes the steering popover")
	view._toggle_steering_popover()
	_check(view._steer_open and not view._env_open, "Opening the steering popover closes Environment")
	view._toggle_cab_picker()
	_check(not view._steer_open and view._cab_picker.opened, "Opening the fleet shelf closes the steering popover")
	view._cab_picker.close()
	# --- Arrows mode: live switch under Gas, ramp, slide, horn ---------------
	var horn_count := [0]
	var horn_probe := func(): horn_count[0] += 1
	hud.horn_requested.connect(horn_probe)
	_touch(21, true, hud.gas_rect.get_center())
	await process_frame
	await process_frame
	_check(hud._gas_pointer == 21 and hud.gas_held and drive.gas_held, "Gas finger held before the live mode switches")
	_world.request_free_drive_steering_mode("arrows")
	_check(hud._gas_pointer == 21 and hud.gas_held and drive.gas_held and hud._arrow_pointer == -2 and hud._wheel_pointer == -2, "Switching to Arrows under held Gas keeps the pedal and clears steering pointers")
	_touch(22, true, hud.arrow_left_rect.get_center())
	await process_frame
	_check(hud._arrow_pointer == 22 and hud._arrow_side == -1 and hud._gas_pointer == 21, "Left pad claims its finger beside held Gas")
	for i in 30: hud.step(1.0 / 60.0)
	_check(hud.steer_value < -0.8 and hud._gas_pointer == 21, "Holding Left ramps smoothly to full lock (steer %.2f)" % hud.steer_value)
	_drag(22, hud.arrow_right_rect.get_center(), hud.arrow_right_rect.get_center() - hud.arrow_left_rect.get_center())
	await process_frame
	_check(hud._arrow_pointer == 22 and hud._arrow_side == 1, "Sliding across the groove switches direction without lifting")
	for i in 60: hud.step(1.0 / 60.0)
	_check(hud.steer_value > 0.8, "The slid finger ramps to right full lock (steer %.2f)" % hud.steer_value)
	_touch(22, false, hud.arrow_right_rect.get_center())
	await process_frame
	for i in 60: hud.step(1.0 / 60.0)
	_check(hud._arrow_pointer == -2 and absf(hud.steer_value) < 0.02, "Releasing the pads re-centres steering to zero")
	_touch(23, true, hud.arrow_left_rect.get_center())
	await process_frame
	for i in 3: hud.step(1.0 / 60.0)
	var tap_steer: float = hud.steer_value
	_touch(23, false, hud.arrow_left_rect.get_center())
	await process_frame
	for i in 60: hud.step(1.0 / 60.0)
	_check(tap_steer < -0.02 and tap_steer > -0.25 and absf(hud.steer_value) < 0.02, "A short Left tap only nudges (%.2f) then re-centres" % tap_steer)
	var pad_draws := [0]
	var pad_probe := func(): pad_draws[0] += 1
	hud._arrow_left_pad.draw.connect(pad_probe)
	hud._arrow_right_pad.draw.connect(pad_probe)
	_touch(24, true, hud.arrow_left_rect.get_center())
	await process_frame
	await process_frame
	var pad_draws_settled: int = pad_draws[0]
	for i in 20: hud.step(1.0 / 60.0)
	await process_frame
	_check(pad_draws[0] == pad_draws_settled and hud.steer_value < -0.3, "Ramping Arrows steering paints no per-frame redraws")
	hud._arrow_left_pad.draw.disconnect(pad_probe)
	hud._arrow_right_pad.draw.disconnect(pad_probe)
	_touch(24, false, hud.arrow_left_rect.get_center())
	await process_frame
	for i in 60: hud.step(1.0 / 60.0)
	var horns_before: int = horn_count[0]
	_touch_tap(25, hud.horn_rect.get_center())
	await process_frame
	await process_frame
	_check(horn_count[0] == horns_before + 1 and hud._horn_pointer == -2, "Tapping the round Horn button honks in Arrows mode")
	_touch(25, true, hud.horn_rect.get_center())
	_touch(25, false, hud.horn_rect.get_center() + Vector2(0, 120))
	await process_frame
	_check(horn_count[0] == horns_before + 1, "Releasing the Horn button outside does not honk")
	_touch(26, true, hud.arrow_left_rect.get_center())
	_free_key_event(KEY_D, true)
	for i in 30: hud.step(1.0 / 60.0)
	var key_steer: float = hud.steer_value
	_free_key_event(KEY_D, false)
	_touch(26, false, hud.arrow_left_rect.get_center())
	await process_frame
	for i in 60: hud.step(1.0 / 60.0)
	_check(key_steer > 0.3 and absf(hud.steer_value) < 0.05, "Keyboard Right overrides a held Left pad, then releases cleanly (key steer %.2f)" % key_steer)
	_touch(21, false, hud.gas_rect.get_center())
	await process_frame
	_check(hud._gas_pointer == -2 and not hud.gas_held and not drive.gas_held, "Releasing Gas ends the live-switch sequence with no stuck pedal")
	# Routed two fingers: Gas/Brake held while the popover opens, a
	# mode is picked in it and it is dismissed from outside; nothing
	# leaks to the camera or Main, and pedals never drop.
	_touch(31, true, hud.gas_rect.get_center())
	await process_frame
	await process_frame
	_touch_tap(32, view._steer_button.get_global_rect().get_center())
	await process_frame
	await process_frame
	_check(view._steer_open and hud._gas_pointer == 31 and hud.gas_held, "Opening the popover with a second finger keeps Gas held")
	_touch_tap(33, view._steer_buttons["wheel"].get_global_rect().get_center())
	await process_frame
	await process_frame
	_check(hud.steering_mode == "wheel" and not view._steer_open and hud._gas_pointer == 31 and drive.gas_held, "Picking a mode in the popover under held Gas keeps the pedal")
	_world.request_free_drive_steering_mode("arrows")
	_touch(39, true, hud.arrow_left_rect.get_center())
	await process_frame
	_check(hud._arrow_pointer == 39, "Pad finger held for the switch-swallow check")
	_world.request_free_drive_steering_mode("wheel")
	_check(hud._arrow_pointer == -2 and hud._swallowed_pointers.has(39) and hud._gas_pointer == 31, "Switching modes swallows the still-down pad finger")
	_drag(39, hud.arrow_right_rect.get_center(), Vector2(120, 0))
	await process_frame
	_check(hud._arrow_side == 0 and hud._gas_pointer == 31, "The swallowed finger's drag steers nothing and keeps Gas held")
	_touch(39, false, hud.arrow_right_rect.get_center())
	await process_frame
	_check(not hud._swallowed_pointers.has(39), "The swallowed finger's release ends its cycle cleanly")
	_touch(40, true, hud.brake_rect.get_center())
	await process_frame
	await process_frame
	_check(hud._brake_pointer == 40 and hud.brake_held and drive.brake_held, "Brake finger held beside Gas for the dismiss check")
	_touch_tap(32, view._steer_button.get_global_rect().get_center())
	await process_frame
	await process_frame
	_touch(41, true, Vector2(640, 180))
	await process_frame
	_check(not view._steer_open and view._steer_dismiss_pointers.has(41) and hud._gas_pointer == 31 and hud._brake_pointer == 40, "Outside dismissal closes the popover and swallows only that finger")
	_touch_tap(32, view._steer_button.get_global_rect().get_center())
	await process_frame
	await process_frame
	_check(view._steer_open and view._steer_dismiss_pointers.has(41) and hud._gas_pointer == 31, "The popover reopens while the dismissing finger is still down")
	_touch(42, true, Vector2(820, 180))
	await process_frame
	_check(not view._steer_open and view._steer_dismiss_pointers.has(41) and view._steer_dismiss_pointers.has(42), "A second dismissal while the first finger is down keeps both swallowed")
	_drag(41, Vector2(760, 220), Vector2(120, 40))
	await process_frame
	_check(not view._touches.has(41) and view._look_yaw == 0.0 and view._look_pitch == 0.0 and hud._gas_pointer == 31 and hud._brake_pointer == 40, "The first dismissing finger's drag still reaches neither camera nor pedals")
	_touch(41, false, Vector2(760, 220))
	await process_frame
	_check(not view._steer_dismiss_pointers.has(41) and view._steer_dismiss_pointers.has(42) and hud._gas_pointer == 31, "Lifting the first finger clears only its own dismissal")
	_drag(42, Vector2(900, 220), Vector2(80, 40))
	await process_frame
	_check(not view._touches.has(42) and view._look_yaw == 0.0, "The second dismissing finger's drag stays swallowed")
	_touch_tap(32, view._steer_button.get_global_rect().get_center())
	await process_frame
	await process_frame
	_touch(43, true, Vector2(640, 180))
	await process_frame
	_touch(43, false, Vector2(640, 180), true)
	await process_frame
	_check(not view._steer_open and not view._steer_dismiss_pointers.has(43) and view._steer_dismiss_pointers.has(42), "A canceled dismissal release clears only its own entry")
	_touch(42, false, Vector2(900, 220))
	await process_frame
	_touch(41, true, hud.gas_rect.get_center())
	await process_frame
	_check(hud._gas_pointer == 31 and view._steer_dismiss_pointers.is_empty(), "Reusing a lifted index routes fresh and Gas stays with its first finger")
	_touch(41, false, hud.gas_rect.get_center())
	await process_frame
	_check(view._steer_dismiss_pointers.is_empty() and hud._gas_pointer == 31 and hud._brake_pointer == 40, "All dismissals end clean with pedals still held")
	_touch(31, false, hud.gas_rect.get_center())
	_touch(40, false, hud.brake_rect.get_center())
	await process_frame
	_check(hud._gas_pointer == -2 and hud._brake_pointer == -2 and not drive.gas_held and not drive.brake_held, "Both pedals release clean after the routed popover sequence")
	# --- TiltSteering pure math (injected sensors) ----------------------------
	var sample := [{"gravity": Vector3(0, -9.81, 0), "accel": Vector3.ZERO, "orientation": 1}]
	var tilt = TiltSteering.new()
	tilt.sensor_source = func(): return sample[0]
	tilt.activate()
	for i in 10: tilt.step(1.0 / 60.0)
	_check(tilt.is_supported() and tilt.is_available() and tilt.output() == 0.0, "Tilt: an injected upright sensor activates and stays centred")
	sample[0] = {"gravity": _tilt_gravity(3.0), "accel": Vector3.ZERO, "orientation": 1}
	for i in 30: tilt.step(1.0 / 60.0)
	_check(tilt.output() == 0.0, "Tilt: inside the 3-degree dead zone the output is exactly zero")
	sample[0] = {"gravity": _tilt_gravity(10.0), "accel": Vector3.ZERO, "orientation": 1}
	for i in 40: tilt.step(1.0 / 60.0)
	var tilt_curved := func(deg: float) -> float: return _world._free_drive.curved_steer(tilt._output_for(deg_to_rad(deg)))
	_check(tilt.output() > 0.45 and tilt.output() < 0.60 and absf(_world._free_drive.curved_steer(tilt.output()) - tilt_curved.call(10.0)) < 0.01, "Tilt: 10 degrees right already steers clearly right (%.3f)" % tilt.output())
	_check(tilt_curved.call(3.0) == 0.0 and tilt_curved.call(-3.0) == 0.0 and tilt_curved.call(10.0) >= 0.40 and tilt_curved.call(10.0) <= 0.48 and tilt_curved.call(15.0) >= 0.70 and tilt_curved.call(15.0) <= 0.80 and tilt_curved.call(19.0) < 1.0 and is_equal_approx(tilt_curved.call(19.6), 1.0) and is_equal_approx(tilt_curved.call(-19.6), -1.0), "Tilt: what steers the car grows evenly from 3 degrees to full lock at 19.5 (10: %.2f, 15: %.2f)" % [tilt_curved.call(10.0), tilt_curved.call(15.0)])
	# Right at the edge of the dead zone, and just outside it, steering sets in from nothing.
	var tilt_edge: float = TiltSteering.DEAD_ZONE_RAD + 0.0001
	for sens in [0.6, 1.0, 1.6]:
		tilt.sensitivity = sens
		var tilt_before := 0.0
		var tilt_hop := 0.0
		for i in 101:
			var now: float = tilt_curved.call(3.0 + i * 0.02)
			tilt_hop = maxf(tilt_hop, absf(now - tilt_before) if now >= tilt_before else 1.0)
			tilt_before = now
		_check(tilt_hop < 0.012 and tilt_curved.call(3.02) < 0.005 and tilt_curved.call(3.2) > 0.0 and tilt_curved.call(3.2) < 0.05 and tilt_curved.call(3.5) > tilt_curved.call(3.2) and tilt_curved.call(3.5) < 0.09 and is_equal_approx(tilt_curved.call(-3.5), -tilt_curved.call(3.5)), "Tilt: no hop at the edge of the dead zone, sensitivity %.1f (3.2: %.3f, 3.5: %.3f, largest step %.4f)" % [sens, tilt_curved.call(3.2), tilt_curved.call(3.5), tilt_hop])
		var edge_out: float = _world._free_drive.curved_steer(tilt._output_for(tilt_edge + 0.0000001))
		_check(tilt._output_for(tilt_edge - 0.0000001) == 0.0 and edge_out >= 0.0 and edge_out < 0.0001 and tilt._output_for(tilt_edge + 0.0000001) - TiltSteering.STEER_FLOOR < 0.0002, "Tilt: steering is continuous right at the edge of the dead zone, sensitivity %.1f (%.6f)" % [sens, edge_out])
	tilt.sensitivity = 0.6
	var tilt_dull: float = tilt_curved.call(10.0)
	tilt.sensitivity = 1.6
	_check(tilt_dull > 0.2 and tilt_dull < 0.35 and tilt_curved.call(10.0) > 0.6 and tilt_curved.call(10.0) < 0.8 and tilt_curved.call(3.0) == 0.0, "Tilt: sensitivity scales the same angle, the dead zone stays (%.2f, %.2f)" % [tilt_dull, tilt_curved.call(10.0)])
	tilt.sensitivity = 1.0
	sample[0] = {"gravity": _tilt_gravity(-20.0), "accel": Vector3.ZERO, "orientation": 1}
	for i in 40: tilt.step(1.0 / 60.0)
	_check(tilt.output() < -0.5, "Tilt: 20 degrees left steers left (%.3f)" % tilt.output())
	sample[0] = {"gravity": Vector3(0, -9.81, 0), "accel": Vector3.ZERO, "orientation": 1}
	for i in 40: tilt.step(1.0 / 60.0)
	sample[0] = {"gravity": _tilt_gravity(30.0), "accel": Vector3.ZERO, "orientation": 1}
	tilt.step(1.0 / 60.0)
	_check(tilt.filtered_rad() < deg_to_rad(10.0) and absf(tilt.output()) < 0.5, "Tilt: the EMA filter softens a sudden jump instead of snapping (filtered %.1f deg)" % rad_to_deg(tilt.filtered_rad()))
	for i in 60: tilt.step(1.0 / 60.0)
	_check(tilt.output() > 0.9, "Tilt: sustained 30 degrees reaches near full lock after filtering (%.3f)" % tilt.output())
	var low_out: float = tilt.output()
	tilt.sensitivity = 0.6
	for i in 40: tilt.step(1.0 / 60.0)
	var dull_out: float = tilt.output()
	tilt.sensitivity = 1.6
	for i in 40: tilt.step(1.0 / 60.0)
	_check(dull_out < low_out and tilt.output() > dull_out, "Tilt: lower sensitivity dulls the same angle, higher sharpens it (%.2f / %.2f / %.2f)" % [low_out, dull_out, tilt.output()])
	tilt.sensitivity = 5.0
	_check(is_equal_approx(tilt.sensitivity, 1.6), "Tilt: sensitivity clamps to 1.6")
	sample[0] = {"gravity": _tilt_gravity(12.0, true), "accel": Vector3.ZERO, "orientation": 1}
	tilt.activate()
	for i in 10: tilt.step(1.0 / 60.0)
	_check(tilt.output() == 0.0, "Tilt: calibrated flat on a lap it stays centred")
	sample[0] = {"gravity": _tilt_gravity(26.0, true), "accel": Vector3.ZERO, "orientation": 1}
	for i in 40: tilt.step(1.0 / 60.0)
	_check(tilt.output() > 0.25, "Tilt: rocking a lap-flat tablet right still steers right (%.3f)" % tilt.output())
	sample[0] = {"gravity": _tilt_gravity(60.0), "accel": Vector3.ZERO, "orientation": 1}
	tilt.activate()
	_check(is_equal_approx(tilt.neutral_rad(), deg_to_rad(25.0)), "Tilt: calibration neutral clamps to 25 degrees")
	sample[0] = {"gravity": _tilt_gravity(15.0), "accel": Vector3.ZERO, "orientation": 1}
	tilt.calibrate_now()
	for i in 10: tilt.step(1.0 / 60.0)
	_check(tilt.output() == 0.0, "Tilt: tap recalibration centres the current holding angle")
	sample[0] = {"gravity": Vector3(NAN, 0, 0), "accel": Vector3(0, -9.81, 0), "orientation": 1}
	tilt.activate()
	sample[0] = {"gravity": Vector3(NAN, 0, 0), "accel": _tilt_gravity(-18.0), "orientation": 1}
	for i in 40: tilt.step(1.0 / 60.0)
	_check(tilt.output() < -0.3, "Tilt: a NaN gravity vector falls back to the accelerometer (%.3f)" % tilt.output())
	sample[0] = {"gravity": Vector3(NAN, INF, 0), "accel": Vector3(0, NAN, 0), "orientation": 1}
	for i in 11: tilt.step(0.05)
	_check(not tilt.is_unavailable(), "Tilt: all-NaN samples are rejected but not yet fatal at 0.55 s")
	for i in 3: tilt.step(0.05)
	_check(tilt.is_unavailable() and tilt.output() == 0.0, "Tilt: persistent invalid samples mark it unavailable after 0.6 s")
	var zero_tilt = TiltSteering.new()
	zero_tilt.sensor_source = func(): return {"gravity": Vector3.ZERO, "accel": Vector3.ZERO, "orientation": 1}
	zero_tilt.activate()
	for i in 11: zero_tilt.step(0.05)
	_check(not zero_tilt.is_unavailable() and zero_tilt.valid_sample_count() == 0, "Tilt: zero sensors wait out the grace window without samples")
	for i in 3: zero_tilt.step(0.05)
	_check(zero_tilt.is_unavailable(), "Tilt: zero sensors become unavailable after 0.6 s")
	sample[0] = {"gravity": Vector3(0, -9.81, 0), "accel": Vector3.ZERO, "orientation": 1}
	tilt.activate()
	sample[0] = {"gravity": _tilt_gravity(15.0), "accel": Vector3.ZERO, "orientation": 1}
	for i in 40: tilt.step(1.0 / 60.0)
	var pre_flip: float = tilt.output()
	sample[0] = {"gravity": _tilt_gravity(15.0), "accel": Vector3.ZERO, "orientation": 2}
	tilt.step(1.0 / 60.0)
	_check(pre_flip > 0.25 and tilt.output() > 0.2 and tilt.output() < pre_flip, "Tilt: a 180-degree orientation flip damps steering smoothly instead of snapping (%.3f -> %.3f)" % [pre_flip, tilt.output()])
	for i in 14: tilt.step(1.0 / 60.0)
	_check(tilt.output() > 0.0, "Tilt: the last guard frame still damps instead of computing early (%.3f)" % tilt.output())
	tilt.step(1.0 / 60.0)
	_check(tilt.output() == 0.0, "Tilt: the expiry frame itself settles to the recalibrated zero")
	sample[0] = {"gravity": _tilt_gravity(28.0), "accel": Vector3.ZERO, "orientation": 2}
	for i in 60: tilt.step(1.0 / 60.0)
	_check(tilt.output() > 0.2, "Tilt: steering works again right after the flip guard (%.3f)" % tilt.output())
	_check(TiltSteering.screen_right_component(Vector3(3, -9, 0), 1) == 3.0 and TiltSteering.screen_right_component(Vector3(3, -9, 0), 2) == 3.0, "Tilt: screen-right is vec.x in both landscape orientations (Godot already rotates)")
	# Findings 1+2: vector flip with constant orientation, zero-gap flip,
	# coarse-delta decay, delta<=0 and finite sensitivity.
	var flip_sample := [{"gravity": Vector3(0, -9.81, 0), "accel": Vector3.ZERO, "orientation": 1}]
	var flip_tilt = TiltSteering.new()
	flip_tilt.sensor_source = func(): return flip_sample[0]
	flip_tilt.activate()
	flip_sample[0] = {"gravity": _tilt_gravity(15.0), "accel": Vector3.ZERO, "orientation": 1}
	for i in 40: flip_tilt.step(1.0 / 60.0)
	var flip_before: float = flip_tilt.output()
	var flipped_vec: Vector3 = _tilt_gravity(15.0)
	flipped_vec = Vector3(-flipped_vec.x, -flipped_vec.y, flipped_vec.z)
	flip_sample[0] = {"gravity": flipped_vec, "accel": Vector3.ZERO, "orientation": 1}
	flip_tilt.step(1.0 / 60.0)
	_check(flip_before > 0.25 and flip_tilt.output() > 0.2 and flip_tilt.output() < flip_before, "Tilt: a sudden 180-degree vector flip fires the guard even with constant orientation (%.3f -> %.3f)" % [flip_before, flip_tilt.output()])
	for i in 60: flip_tilt.step(1.0 / 60.0)
	_check(is_equal_approx(flip_tilt.neutral_rad(), deg_to_rad(-15.0)) and flip_tilt.output() == 0.0, "Tilt: after a vector flip the neutral re-baselines to the flipped angle")
	flip_sample[0] = {"gravity": Vector3(0, -9.81, 0), "accel": Vector3.ZERO, "orientation": 1}
	flip_tilt.activate()
	flip_sample[0] = {"gravity": Vector3(2.5, -1.0, -9.4), "accel": Vector3.ZERO, "orientation": 1}
	for i in 40: flip_tilt.step(1.0 / 60.0)
	var flat_before: float = flip_tilt.output()
	flip_sample[0] = {"gravity": Vector3(-2.5, 1.0, -9.4), "accel": Vector3.ZERO, "orientation": 1}
	flip_tilt.step(1.0 / 60.0)
	_check(flat_before > 0.25 and flip_tilt.output() > 0.2 and flip_tilt.output() < flat_before, "Tilt: a near-flat screen-plane reversal fires the guard at constant orientation (%.3f -> %.3f)" % [flat_before, flip_tilt.output()])
	for i in 60: flip_tilt.step(1.0 / 60.0)
	_check(flip_tilt.neutral_rad() < deg_to_rad(-14.0) and flip_tilt.output() == 0.0, "Tilt: after a near-flat flip the neutral re-baselines to the flipped side")
	# A reversal arriving after a >250 ms invalid gap is new motion,
	# not a flip; an orientation change across a gap still counts.
	flip_sample[0] = {"gravity": Vector3(0, -9.81, 0), "accel": Vector3.ZERO, "orientation": 1}
	flip_tilt.activate()
	flip_sample[0] = {"gravity": _tilt_gravity(15.0), "accel": Vector3.ZERO, "orientation": 1}
	for i in 40: flip_tilt.step(1.0 / 60.0)
	flip_sample[0] = {"gravity": Vector3.ZERO, "accel": Vector3.ZERO, "orientation": 1}
	for i in 6: flip_tilt.step(0.05)
	var gap_reversed: Vector3 = _tilt_gravity(15.0)
	gap_reversed = Vector3(-gap_reversed.x, -gap_reversed.y, gap_reversed.z)
	flip_sample[0] = {"gravity": gap_reversed, "accel": Vector3.ZERO, "orientation": 1}
	flip_tilt.step(1.0 / 60.0)
	_check(flip_tilt.neutral_rad() == 0.0, "Tilt: a reversal after a 300 ms gap does not re-baseline neutral")
	for i in 60: flip_tilt.step(1.0 / 60.0)
	_check(flip_tilt.output() < -0.3, "Tilt: after the gap the reversed hold steers through the filter, no flip capture (%.3f)" % flip_tilt.output())
	# A 240 ms invalid gap plus a 20 ms returning frame crosses 250 ms (260 ms total).
	flip_sample[0] = {"gravity": Vector3(0, -9.81, 0), "accel": Vector3.ZERO, "orientation": 1}
	flip_tilt.activate()
	flip_sample[0] = {"gravity": _tilt_gravity(15.0), "accel": Vector3.ZERO, "orientation": 1}
	for i in 40: flip_tilt.step(1.0 / 60.0)
	flip_sample[0] = {"gravity": Vector3.ZERO, "accel": Vector3.ZERO, "orientation": 1}
	for i in 6: flip_tilt.step(0.04)
	flip_sample[0] = {"gravity": gap_reversed, "accel": Vector3.ZERO, "orientation": 1}
	flip_tilt.step(0.02)
	_check(flip_tilt.neutral_rad() == 0.0, "Tilt: a 240 ms gap plus 20 ms valid step crosses 250 ms and skips flip capture")
	flip_sample[0] = {"gravity": Vector3.ZERO, "accel": Vector3.ZERO, "orientation": 2}
	for i in 6: flip_tilt.step(0.05)
	flip_sample[0] = {"gravity": _tilt_gravity(15.0), "accel": Vector3.ZERO, "orientation": 2}
	for i in 40: flip_tilt.step(1.0 / 60.0)
	_check(is_equal_approx(flip_tilt.neutral_rad(), deg_to_rad(15.0)) and flip_tilt.output() == 0.0, "Tilt: an explicit orientation change across a gap still recalibrates")
	# The expiry frame EMA-weights only the remainder past the guard.
	var ema_sample := [{"gravity": Vector3(0, -9.81, 0), "accel": Vector3.ZERO, "orientation": 1}]
	var ema_tilt = TiltSteering.new()
	ema_tilt.sensor_source = func(): return ema_sample[0]
	ema_tilt.activate()
	ema_sample[0] = {"gravity": _tilt_gravity(15.0), "accel": Vector3.ZERO, "orientation": 1}
	for i in 40: ema_tilt.step(1.0 / 60.0)
	ema_sample[0] = {"gravity": _tilt_gravity(15.0), "accel": Vector3.ZERO, "orientation": 2}
	ema_tilt.step(0.10)
	ema_sample[0] = {"gravity": _tilt_gravity(30.0), "accel": Vector3.ZERO, "orientation": 2}
	ema_tilt.step(0.10)
	ema_tilt.step(0.10)
	var ema_deg := rad_to_deg(ema_tilt.filtered_rad())
	_check(ema_deg > 22.0 and ema_deg < 25.5 and ema_tilt.output() > 0.03 and ema_tilt.output() < 0.55, "Tilt: the expiry frame EMA-weights only its remainder (filtered %.1f deg, output %.3f)" % [ema_deg, ema_tilt.output()])
	flip_sample[0] = {"gravity": Vector3(0, -9.81, 0), "accel": Vector3.ZERO, "orientation": 1}
	flip_tilt.activate()
	flip_sample[0] = {"gravity": _tilt_gravity(15.0), "accel": Vector3.ZERO, "orientation": 1}
	for i in 40: flip_tilt.step(1.0 / 60.0)
	var coarse_before: float = flip_tilt.output()
	flip_sample[0] = {"gravity": _tilt_gravity(15.0), "accel": Vector3.ZERO, "orientation": 2}
	flip_tilt.step(0.10)
	_check(coarse_before > 0.25 and flip_tilt.output() > 0.05 and flip_tilt.output() < coarse_before * 0.6, "Tilt: a coarse 0.10 s flip step damps smoothly, never snaps (%.3f -> %.3f)" % [coarse_before, flip_tilt.output()])
	flip_tilt.step(0.10)
	var coarse_mid: float = flip_tilt.output()
	flip_tilt.step(0.10)
	_check(coarse_mid < coarse_before and absf(flip_tilt.output()) < coarse_mid, "Tilt: the flip guard keeps decaying across coarse steps (%0.3f -> %0.3f)" % [coarse_mid, flip_tilt.output()])
	_check(flip_tilt.output() == 0.0, "Tilt: the coarse expiry frame settles to the recalibrated zero in the same step")
	flip_sample[0] = {"gravity": Vector3(0, -9.81, 0), "accel": Vector3.ZERO, "orientation": 1}
	flip_tilt.activate()
	flip_sample[0] = {"gravity": _tilt_gravity(15.0), "accel": Vector3.ZERO, "orientation": 1}
	for i in 40: flip_tilt.step(1.0 / 60.0)
	flip_sample[0] = {"gravity": Vector3.ZERO, "accel": Vector3.ZERO, "orientation": 2}
	for i in 3: flip_tilt.step(0.05)
	_check(is_equal_approx(flip_tilt.neutral_rad(), 0.0), "Tilt: zero samples after a flip do not clear the pending recalibration")
	flip_sample[0] = {"gravity": _tilt_gravity(15.0), "accel": Vector3.ZERO, "orientation": 2}
	for i in 16: flip_tilt.step(1.0 / 60.0)
	_check(is_equal_approx(flip_tilt.neutral_rad(), deg_to_rad(15.0)) and flip_tilt.output() == 0.0, "Tilt: after a zero gap the expiry frame settles to the new neutral zero")
	for i in 24: flip_tilt.step(1.0 / 60.0)
	_check(flip_tilt.output() == 0.0, "Tilt: old-valid -> zero -> new-valid keeps the new neutral afterwards")
	flip_sample[0] = {"gravity": Vector3(0, -9.81, 0), "accel": Vector3.ZERO, "orientation": 1}
	flip_tilt.activate()
	flip_sample[0] = {"gravity": _tilt_gravity(20.0), "accel": Vector3.ZERO, "orientation": 1}
	for i in 40: flip_tilt.step(1.0 / 60.0)
	var settled_out: float = flip_tilt.output()
	var settled_filtered: float = flip_tilt.filtered_rad()
	flip_sample[0] = {"gravity": _tilt_gravity(-20.0), "accel": Vector3.ZERO, "orientation": 1}
	flip_tilt.step(0.0)
	_check(flip_tilt.output() == settled_out and is_equal_approx(flip_tilt.filtered_rad(), settled_filtered), "Tilt: delta 0 returns the existing output and leaves the filter untouched")
	flip_tilt.step(-0.05)
	_check(flip_tilt.output() == settled_out and is_equal_approx(flip_tilt.filtered_rad(), settled_filtered), "Tilt: a negative delta also leaves output and filter untouched")
	flip_tilt.step(1.0 / 60.0)
	_check(flip_tilt.filtered_rad() < settled_filtered, "Tilt: positive steps resume filtering after zero deltas")
	flip_tilt.sensitivity = NAN
	_check(is_equal_approx(flip_tilt.sensitivity, 1.0), "Tilt: NaN sensitivity falls back to 1.0")
	flip_tilt.sensitivity = INF
	_check(is_equal_approx(flip_tilt.sensitivity, 1.0), "Tilt: infinite sensitivity falls back to 1.0")
	for i in 20: flip_tilt.step(1.0 / 60.0)
	_check(is_finite(flip_tilt.output()), "Tilt: output stays finite after NaN/inf sensitivity attempts")
	# --- Tilt HUD integration --------------------------------------------------
	var hud_sample := [{"gravity": Vector3(0, -9.81, 0), "accel": Vector3.ZERO, "orientation": 1}]
	hud.set_tilt_sensor_source(func(): return hud_sample[0])
	_world.request_free_drive_steering_mode("tilt")
	_check(hud.steering_mode == "tilt" and hud.is_tilt_supported() and view._steer_button.icon_name == "steer_tilt", "Switching to Tilt with an injected sensor shows the tilt pictogram")
	for i in 10: hud.step(1.0 / 60.0)
	_check(hud.steer_value == 0.0, "Tilt HUD starts centred at the calibrated upright")
	_world.set_simulation_paused(true)
	await process_frame
	hud_sample[0] = {"gravity": _tilt_gravity(20.0), "accel": Vector3.ZERO, "orientation": 1}
	for i in 30: hud.step(1.0 / 60.0)
	_check(hud.steer_value == 0.0 and hud.tilt.is_suspended(), "Paused: tilt sampling suspends and steering stays zero while the device moves")
	_world.set_simulation_paused(false)
	for i in 10: hud.step(1.0 / 60.0)
	_check(hud.steer_value == 0.0 and is_equal_approx(hud.tilt.neutral_rad(), deg_to_rad(20.0)), "Resuming re-calibrates neutral to the new holding angle instead of steering on stale zero")
	hud_sample[0] = {"gravity": Vector3(0, -9.81, 0), "accel": Vector3.ZERO, "orientation": 1}
	hud.tilt.calibrate_now()
	for i in 10: hud.step(1.0 / 60.0)
	# Modal suspension goes through the same unified condition.
	hud_sample[0] = {"gravity": _tilt_gravity(18.0), "accel": Vector3.ZERO, "orientation": 1}
	for i in 40: hud.step(1.0 / 60.0)
	_world._free_drive.gas_held = true
	_world._free_drive.brake_held = true
	_world._free_drive.drive_speed = 42.0
	_world._free_drive._reverse_armed = true
	_check(hud.steer_value > 0.3, "Modal fixture: tilt steering is live before the modal opens")
	_world._sky_panel.open(_world)
	await process_frame
	_check(hud.tilt.is_suspended() and hud.steer_value == 0.0 and _world._free_drive.steer_input == 0.0 and not _world._free_drive.gas_held and not _world._free_drive.brake_held, "Opening a modal suspends tilt and clears steering and pedal flags")
	_check(_world._free_drive.drive_speed > 0.0 and _world._free_drive._reverse_armed, "Opening a modal preserves drive speed and reverse arming")
	for i in 10: hud.step(1.0 / 60.0)
	_check(hud.steer_value == 0.0, "Steering stays cleared while the modal owns input")
	_world._sky_panel.close()
	await process_frame
	for i in 10: hud.step(1.0 / 60.0)
	_check(hud.steer_value == 0.0 and is_equal_approx(hud.tilt.neutral_rad(), deg_to_rad(18.0)), "Closing the modal resumes tilt recalibrated at the holding angle")
	hud_sample[0] = {"gravity": Vector3(0, -9.81, 0), "accel": Vector3.ZERO, "orientation": 1}
	hud.tilt.calibrate_now()
	for i in 10: hud.step(1.0 / 60.0)
	# Focus loss and return use the same unified suspension.
	hud_sample[0] = {"gravity": _tilt_gravity(18.0), "accel": Vector3.ZERO, "orientation": 1}
	for i in 40: hud.step(1.0 / 60.0)
	_world._free_drive.gas_held = true
	_world._free_drive.brake_held = true
	_world._free_drive.drive_speed = 36.0
	_world._free_drive._reverse_armed = true
	_check(hud.steer_value > 0.3, "Focus fixture: tilt steering is live before focus is lost")
	_world._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	await process_frame
	_check(hud.tilt.is_suspended() and hud.steer_value == 0.0 and _world._free_drive.steer_input == 0.0 and not _world._free_drive.gas_held and not _world._free_drive.brake_held, "Losing focus suspends tilt and clears steering and pedal flags")
	_check(_world._free_drive.drive_speed > 0.0 and _world._free_drive._reverse_armed, "Losing focus preserves drive speed and reverse arming")
	_world._notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	_world.set_simulation_paused(false)
	await process_frame
	for i in 10: hud.step(1.0 / 60.0)
	_check(hud.steer_value == 0.0 and is_equal_approx(hud.tilt.neutral_rad(), deg_to_rad(18.0)), "Regaining focus resumes tilt recalibrated at the holding angle")
	hud_sample[0] = {"gravity": Vector3(0, -9.81, 0), "accel": Vector3.ZERO, "orientation": 1}
	hud.tilt.calibrate_now()
	for i in 10: hud.step(1.0 / 60.0)
	hud_sample[0] = {"gravity": _tilt_gravity(18.0), "accel": Vector3.ZERO, "orientation": 1}
	for i in 40: hud.step(1.0 / 60.0)
	var puck_center_x: float = hud._tilt_puck.position.x
	_check(hud.steer_value > 0.3 and puck_center_x > hud._tilt_bar.size.x * 0.5, "Tilting right steers right and the puck rides right (steer %.2f)" % hud.steer_value)
	var puck_steer: float = hud.steer_value
	var puck_width: float = hud._tilt_bar.size.x
	hud.steer_value = hud.tilt._output_for(deg_to_rad(3.02))
	hud._update_tilt_puck()
	var puck_edge: float = hud._tilt_puck.position.x - puck_width * 0.5
	hud.steer_value = 1.0
	hud._update_tilt_puck()
	var puck_full: float = hud._tilt_puck.position.x - puck_width * 0.5
	_check(puck_edge > 0.0 and puck_edge < puck_full * 0.01, "The puck leaves the middle without a hop and still reaches the end (%.2f of %.1f)" % [puck_edge, puck_full])
	hud.steer_value = puck_steer
	hud._update_tilt_puck()
	_free_key_event(KEY_A, true)
	for i in 30: hud.step(1.0 / 60.0)
	var tilt_key_steer: float = hud.steer_value
	_free_key_event(KEY_A, false)
	_check(tilt_key_steer < -0.3, "Keyboard Left overrides tilt steering (%.2f)" % tilt_key_steer)
	for i in 40: hud.step(1.0 / 60.0)
	_touch_tap(27, hud.tilt_rect.get_center())
	await process_frame
	_check(hud._puck_pop > 0.5 and hud._tilt_puck.scale.x > 15.0 * hud._scale, "Tapping the level bar pops the puck for the recalibration")
	for i in 10: hud.step(1.0 / 60.0)
	_check(absf(hud.steer_value) < 0.05, "The calibration tap re-centres steering at the holding angle (%.2f)" % hud.steer_value)
	var tilt_draws := [0, 0]
	var bar_probe := func(): tilt_draws[0] += 1
	var puck_probe := func(): tilt_draws[1] += 1
	hud._tilt_bar.draw.connect(bar_probe)
	hud._tilt_puck.draw.connect(puck_probe)
	await process_frame
	await process_frame
	var tilt_draws_settled: Array = tilt_draws.duplicate()
	hud_sample[0] = {"gravity": _tilt_gravity(-16.0), "accel": Vector3.ZERO, "orientation": 1}
	for i in 30: hud.step(1.0 / 60.0)
	await process_frame
	_check(tilt_draws[0] == tilt_draws_settled[0] and tilt_draws[1] == tilt_draws_settled[1], "Tilting moves the puck by transform with zero per-frame redraws (bar %d -> %d, puck %d -> %d)" % [tilt_draws_settled[0], tilt_draws[0], tilt_draws_settled[1], tilt_draws[1]])
	_check(hud.steer_value < -0.2, "Tilting the other way steers left in tilt HUD (steer %.2f)" % hud.steer_value)
	hud._tilt_bar.draw.disconnect(bar_probe)
	hud._tilt_puck.draw.disconnect(puck_probe)
	hud_sample[0] = {"gravity": Vector3.ZERO, "accel": Vector3.ZERO, "orientation": 1}
	for i in 13: hud.step(0.05)
	_check(hud.steering_mode == "wheel" and _world.free_drive_steering_mode == "tilt", "Dead sensors fall back to the wheel without overwriting the saved tilt preference")
	for i in 60: hud.step(1.0 / 60.0)
	_check(absf(hud.steer_value) < 0.05, "After the tilt fallback steering decays calmly to zero")
	_check(not hud.is_tilt_selectable(), "After the runtime sensor failure tilt is no longer selectable this session")
	view._toggle_steering_popover()
	await process_frame
	_check(view._steer_open and view._steer_buttons["tilt"].modulate.a < 0.5, "After the runtime failure the Tilt tile dims in the popover")
	_tap(view._steer_buttons["tilt"].get_global_rect().get_center())
	await process_frame
	await process_frame
	_check(hud.steering_mode == "wheel", "The runtime-failed Tilt tile cannot be picked again this session")
	view._toggle_steering_popover()
	_world.request_free_drive_stop(false)
	await process_frame
	await process_frame
	view._wheel_button.pressed.emit()
	await process_frame
	await process_frame
	_check(_world.is_free_drive_active() and hud.tilt.is_tilt_selectable() and _world.free_drive_steering_mode == "tilt", "Free Drive re-entry retries tilt sensors while the saved preference stays untouched")
	hud.tilt.sensor_source = Callable()
	_world.request_free_drive_steering_mode("wheel")
	view._toggle_steering_popover()
	await process_frame
	_check(view._steer_open and view._steer_buttons["tilt"].modulate.a < 0.5, "Without sensors the Tilt tile is dimmed in the popover")
	_tap(view._steer_buttons["tilt"].get_global_rect().get_center())
	await process_frame
	await process_frame
	_check(hud.steering_mode == "wheel" and _world.free_drive_steering_mode == "wheel", "The dimmed Tilt tile cannot be picked on this platform")
	view._toggle_steering_popover()
	hud.horn_requested.disconnect(horn_probe)
	for horn_callable in parked_horn_connections:
		hud.horn_requested.connect(horn_callable)
	hud.set_process(true)
	_check_input_clean(view, "steering modes")


func _free_drive_gas_slider_checks(hud) -> void:
	var drive := _world._free_drive
	var pedal: Control = hud._gas_pedal
	var fill: Polygon2D = hud._gas_fill
	var upper: Line2D = hud._upper_chevron
	var lower: Line2D = hud._lower_chevron
	var draws := [0, 0, 0, 0]
	var shapes: Array = [pedal, fill, upper, lower]
	var counters: Array = []
	for i in shapes.size():
		var counter := func(): draws[i] += 1
		counters.append(counter)
		shapes[i].draw.connect(counter)
	var rect: Rect2 = hud.gas_rect
	var bottom := Vector2(rect.get_center().x, rect.end.y - 2.0)
	var top := Vector2(rect.end.x + 5.0, rect.position.y - 5.0)
	var middle := rect.get_center()
	var outside_bottom := bottom + Vector2(0, 7.0)
	_touch(11, true, bottom)
	await process_frame
	await process_frame
	_check(hud._gas_pointer == 11 and hud.gas_held and drive.gas_held and hud.snapshot().gas_throttle == 0.0
		and drive.gas_throttle == 0.0 and fill.visible, "Touching the bottom holds Gas at its minimum throttle")
	var low_height := fill.scale.y
	var low_color := fill.modulate
	_check(is_equal_approx(hud.GAS_FILL_MIN, 0.20) and is_equal_approx(low_height, hud.GAS_FILL_MIN) and upper.modulate.a < 0.5 and upper.scale == Vector2.ONE
		and lower.modulate.a == 1.0, "At minimum throttle the fill is low and only the lower chevron is lit")
	var initial_draws := draws.duplicate()
	_drag(11, top, top - bottom)
	await process_frame
	_check(hud._gas_pointer == 11 and drive.gas_throttle == 1.0 and fill.scale.y == 1.0,
		"The held finger reaches full throttle just above and beside the pedal")
	_check(fill.modulate.r > low_color.r + 0.2 and upper.modulate.a == 1.0 and is_equal_approx(upper.scale.x, 1.18),
		"Full throttle fills the pedal, warms its colour and grows the upper chevron")
	_drag(11, middle, middle - top)
	await process_frame
	_check(is_equal_approx(drive.gas_throttle, 0.5) and is_equal_approx(fill.scale.y, 0.60) and is_equal_approx(upper.scale.x, 1.09),
		"Dragging through the middle selects a continuous intermediate throttle and fill")
	var writes: int = hud.indicator_updates
	for i in 5: hud.step(1.0 / 60.0)
	await process_frame
	_check(hud.indicator_updates == writes, "A steadily held pedal writes no new indicator state (%d -> %d)" % [writes, hud.indicator_updates])
	_drag(11, outside_bottom, outside_bottom - middle)
	await process_frame
	await process_frame
	_check(hud._gas_pointer == 11 and drive.gas_throttle == 0.0 and is_equal_approx(fill.scale.y, low_height),
		"Dragging below the pedal returns to minimum without releasing Gas")
	_check(initial_draws[0] > 0 and draws == initial_draws,
		"Gas drag keeps the pedal, fill and chevron draw commands cached (%s -> %s)" % [str(initial_draws), str(draws)])
	for i in shapes.size(): shapes[i].draw.disconnect(counters[i])
	var light := fill.modulate
	hud.set_dark(not hud.dark)
	_check(fill.modulate != light and fill.visible, "The other theme tints the held fill for itself")
	hud.set_dark(not hud.dark)
	_free_key_event(KEY_W, true)
	await process_frame
	_check(drive.gas_throttle == 1.0, "W applies full throttle even while the finger holds the bottom")
	_free_key_event(KEY_W, false)
	await process_frame
	_check(drive.gas_throttle == 0.0 and drive.gas_held, "Releasing W returns to the held touch throttle")
	_touch(11, false, outside_bottom)
	await process_frame
	_check(hud._gas_pointer == -2 and not drive.gas_held and not hud.gas_held and hud.snapshot().gas_throttle == 1.0
		and drive.gas_throttle == 1.0 and not fill.visible and upper.modulate.a == 1.0 and upper.scale == Vector2.ONE,
		"Releasing outside clears the pointer, throttle, fill and chevron emphasis")

	var old_speed := drive.drive_speed
	drive.drive_speed = 55.0
	hud.step(1.0 / 60.0)
	var halfway: bool = hud.displayed_kmh() == 25 and is_equal_approx(hud.speedometer_ratio(), 0.5)
	drive.drive_speed = 110.0
	hud.step(1.0 / 60.0)
	_check(halfway and hud.displayed_kmh() == 50 and hud.speedometer_ratio() == 1.0,
		"The speedometer reads 25 km/h at 55 and 50 km/h with a full bar at 110")
	drive.drive_speed = old_speed
	hud.step(1.0 / 60.0)


## The digital speedometer. A probe session feeds it exact speeds, so the
## real car (stepped by Main every frame) cannot drift under the checks.
func _free_drive_speedometer_checks(view: ViewMode, hud) -> void:
	var session = hud.drive
	var FreeDriveScript := preload("res://scripts/free_drive.gd")
	var probe = FreeDriveScript.new()
	var vehicle := Main.RoadCar.new()
	probe.car = vehicle
	hud.set_process(false)
	hud.drive = probe
	var tick := 1.0 / 60.0
	var meter = hud._speedometer
	var track: float = meter._track.size.x
	var show := func(speed: float) -> void:
		probe.drive_speed = speed
		hud.step(tick)

	_check(meter.mouse_filter == Control.MOUSE_FILTER_IGNORE and not hud.hit_test(hud.speedometer_rect.get_center())
		and hud.pips_rect == hud.speedometer_rect and hud.speedometer_rect.size.is_equal_approx(Vector2(158, 49) * hud._scale),
		"The speedometer is a compact non-touch plate in the former pips slot")
	var readings := []
	for speed in [0.0, 0.5, 0.6, 1.2, 55.0, 110.0]:
		show.call(speed)
		readings.append(hud.displayed_kmh())
	_check(readings == [0, 0, 0, 1, 25, 50] and meter._kmh_label.text == "50" and meter._unit_label.text == "km/h",
		"Car speeds read as whole km/h (%s)" % str(readings))
	show.call(109.9999)
	_check(hud.displayed_kmh() == 50, "A full speed only asymptotically reached still reads 50")
	hud.set_key_gas(true)
	show.call(0.0)
	_check(probe.gas_held and probe.gas_throttle == 1.0 and hud.displayed_kmh() == 0 and hud.speedometer_ratio() == 0.0
		and meter._bar_clip.size.x == 0.0, "Full Gas at a standstill still shows 0: the actual speed, not the pedal")
	hud.set_key_gas(false)

	for row in [["car", 110.0, 50, 1.0], ["bus", 110.0, 50, 1.0], ["truck", 82.5, 37, 1.0], ["car", 82.5, 37, 0.75]]:
		vehicle.kind = row[0]
		show.call(row[1])
		var snap: Dictionary = hud.snapshot()
		_check(snap.speed_kmh == row[2] and is_equal_approx(snap.speed_ratio, row[3]) and not snap.speed_reversing
			and absf(meter._bar_clip.size.x - track * row[3]) < 0.25,
			"A %s at %.1f reads %d km/h with the bar at %.2f of its own top speed (%s)" % [row[0], row[1], row[2], row[3], str(snap.speed_ratio)])
	vehicle.kind = "car"

	probe._speed_factor = probe.MEADOW_SPEED_FACTOR
	show.call(88.0)
	_check(hud.displayed_kmh() == 40 and is_equal_approx(hud.speedometer_ratio(), 0.8) and absf(meter._bar_clip.size.x - track * 0.8) < 0.25,
		"Flat out on the meadow shows 40 km/h at 0.80 of the same scale")
	probe._speed_factor = 1.0

	var full_bar: float = meter._bar.size.x
	var gradient: Gradient = meter._bar.gradient
	var widths_match := true
	for ratio in [0.2, 0.5, 0.72, 0.92]:
		show.call(110.0 * ratio)
		widths_match = widths_match and absf(meter._bar_clip.size.x - track * ratio) < 0.25 and meter._bar.size.x == full_bar
	_check(widths_match and meter._bar_clip.clip_contents and is_equal_approx(full_bar, track) and meter._bar.gradient == gradient,
		"The clip reveals a share of one static full-width bar")
	var low: Color = meter.gradient_color_at(0.2)
	var mid: Color = meter.gradient_color_at(0.5)
	var brisk: Color = meter.gradient_color_at(0.72)
	var meadow_end: Color = meter.gradient_color_at(0.8)
	var high: Color = meter.gradient_color_at(0.92)
	_check(low.g > low.r and low.g > low.b and mid.r > 0.8 and mid.g > 0.65 and mid.b < 0.4
		and brisk.is_equal_approx(Color("e0853a")) and meadow_end.is_equal_approx(Color("e0853a"))
		and high.r > 0.65 and high.g < 0.36 and meter.gradient_color_at(0.86).is_equal_approx(Color("c45448")),
		"The fixed gradient runs green, yellow, orange, and muted red only near top speed")
	var red_from := 1.0
	for i in gradient.offsets.size():
		if gradient.colors[i].g < 0.36: red_from = minf(red_from, gradient.offsets[i])
	show.call(55.0)
	_check(red_from >= 0.85 and meter._bar_clip.size.x < track * 0.72, "At half speed the clip hides the orange and red part")

	show.call(-26.0)
	_check(hud.speedometer_reversing() and meter._reverse_arrow.visible and hud.displayed_kmh() == 12
		and meter._kmh_label.text == "12" and is_equal_approx(hud.speedometer_ratio(), 26.0 / 110.0),
		"Reversing shows the arrow beside a non-negative 12 km/h")
	_check(meter._reverse_arrow.get_rect().end.x <= meter._kmh_label.position.x + meter._kmh_label.size.x - meter._kmh_label.get_theme_font("font").get_string_size("12", HORIZONTAL_ALIGNMENT_LEFT, -1, meter._kmh_label.get_theme_font_size("font_size")).x,
		"The reverse arrow sits left of the digits")
	show.call(0.0)
	_check(not hud.speedometer_reversing() and not meter._reverse_arrow.visible and hud.displayed_kmh() == 0,
		"Stopping hides the reverse arrow")

	meter.show_speed(30, 0.6, false)
	meter.show_speed(-5, NAN, false)
	_check(meter.displayed_kmh() == 0 and meter._kmh_label.text == "0" and meter.speedometer_ratio() == 0.0 and meter._bar_clip.size.x == 0.0,
		"A negative number and a NaN share show as a plain zero")
	meter.show_speed(20, 2.5, false)
	_check(meter.displayed_kmh() == 20 and meter.speedometer_ratio() == 1.0 and is_equal_approx(meter._bar_clip.size.x, track),
		"An overshooting share stops at the full bar")
	show.call(0.0)

	# A theme change before the first layout, then a viewport too short for any free spot.
	var bare = preload("res://scripts/view3d/driving_hud.gd").new()
	bare._ensure_controls()
	bare.set_dark(true)
	var unplaced = bare._speedometer
	_check(unplaced._track.size.x == 0.0 and unplaced._bar.size.x >= 0.0 and unplaced._bar_clip.size.x >= 0.0,
		"A theme change before layout leaves no negative track or bar width (%.1f)" % unplaced._track.size.x)
	bare.layout(Vector2(360, 200), 1.0, 0.0)
	_check(is_equal_approx(bare.speedometer_rect.position.y, 16.0) and unplaced._track.size.x > 0.0,
		"On a very short screen the raised speedometer stops at the top margin (y %.1f)" % bare.speedometer_rect.position.y)
	bare.free()

	# Suspended (pause or modal) and after a mode switch: still the true speed.
	hud.set_suspended(true)
	show.call(55.0)
	_check(hud.displayed_kmh() == 25 and not probe.gas_held, "A suspended HUD still shows the actual speed without inputs")
	hud.set_suspended(false)
	for mode in ["arrows", "tilt", "wheel"]:
		probe.drive_speed = 44.0 if mode == "tilt" else 66.0
		hud.set_steering_mode(mode)
		_check(hud.displayed_kmh() == (20 if mode == "tilt" else 30) and meter.visible, "Switching to %s keeps the speedometer current" % mode)
	hud.drive = null
	hud.step(tick)
	_check(hud.displayed_kmh() == 0 and hud.speedometer_ratio() == 0.0, "An unbound HUD reads zero")
	hud.drive = probe

	# Zero redraws of anything static while the speed sweeps with Gas held.
	hud.set_key_gas(true)
	show.call(0.0)
	await process_frame
	await process_frame
	var statics: Array = [hud, meter, meter._bar, meter._reverse_arrow, meter._unit_label, hud._halo, hud._rim, hud._hub,
		hud._gas_pedal, hud._brake_pedal, hud._arrow_left_pad, hud._arrow_right_pad, hud._tilt_bar]
	var draws := [0]
	var text_draws := [0]
	var counter := func(): draws[0] += 1
	var text_counter := func(): text_draws[0] += 1
	for item in statics: item.draw.connect(counter)
	meter._kmh_label.draw.connect(text_counter)
	for i in 60:
		show.call(110.0 * float(i + 1) / 60.0)
		await process_frame
	_check(draws[0] == 0 and text_draws[0] > 0 and text_draws[0] <= 50 and hud.displayed_kmh() == 50,
		"A 0-110 sweep repaints only the changing number (%d static draws, %d text draws)" % [draws[0], text_draws[0]])
	var settled: int = text_draws[0]
	for i in 10:
		hud.step(tick)
		await process_frame
	_check(draws[0] == 0 and text_draws[0] == settled, "A steady speed repaints nothing at all")
	for item in statics: item.draw.disconnect(counter)
	meter._kmh_label.draw.disconnect(text_counter)
	hud.set_key_gas(false)

	hud.drive = session
	vehicle.free()
	await _speedometer_layout_checks(view, hud, "car")
	hud.set_process(true)


## Every steering mode and theme on every screen: inside the safe screen and
## apart from all touch zones and the top-bar buttons.
func _speedometer_layout_checks(view: ViewMode, hud, label: String) -> void:
	var old_size := root.size
	var old_mode: String = hud.steering_mode
	var old_dark: bool = hud.dark
	for dims in [Vector2i(360, 640), Vector2i(430, 640), Vector2i(1280, 720), Vector2i(2000, 1200), Vector2i(2400, 1080)]:
		root.size = dims
		await process_frame
		await process_frame
		view._resize()
		var problems: Array[String] = []
		var placed: Rect2 = hud.speedometer_rect
		for dark in [false, true]:
			hud.set_dark(dark)
			for mode in ["wheel", "arrows", "tilt"]:
				hud.set_steering_mode(mode)
				_speedometer_clashes(hud, "%s %s" % [mode, dark], problems)
				if hud.speedometer_rect != placed or not hud._speedometer.visible: problems.append("moved or hidden in %s" % mode)
				if label == "car": _portrait_clashes(hud, "%s %s" % [mode, dark], problems)
				for button in [view._bird_button, view._cab_button, view._chase_button, view._steer_button, view._assist_button, view._env_button]:
					if button.visible and _rects_overlap(hud.speedometer_rect, button.get_global_rect()): problems.append("covers a top button")
		_check(problems.is_empty(), "Speedometer %s %dx%d: clear of every control (%s at %s)" % [label, dims.x, dims.y, str(problems), str(placed)])
	# Real device densities, short landscape and the bus-door fixture height.
	for row in [[Vector2(360, 640), 1.0], [Vector2(640, 360), 1.0], [Vector2(360, 420), 1.0], [Vector2(1280, 420), 1.0],
			[Vector2(1080, 2400), 3.0], [Vector2(2400, 1080), 2.625], [Vector2(2000, 1200), 2.0]]:
		hud.layout(row[0], row[1], 12.0)
		var problems: Array[String] = []
		_speedometer_clashes(hud, str(row), problems)
		if label == "car": _portrait_clashes(hud, str(row), problems)
		_check(problems.is_empty(), "Speedometer %s %s at scale %.3f: clear of every control (%s at %s)" % [label, str(row[0]), row[1], str(problems), str(hud.speedometer_rect)])
	root.size = old_size
	await process_frame
	await process_frame
	hud._layout_valid = false
	view._resize()
	hud.set_dark(old_dark)
	hud.set_steering_mode(old_mode)
	# Let the view's top-row pictogram follow the restored mode.
	await process_frame
	await process_frame


func _speedometer_clashes(hud, label: String, problems: Array[String]) -> void:
	var meter: Rect2 = hud.speedometer_rect
	var s: float = hud._scale
	if not Rect2(Vector2.ZERO, Vector2(hud.size.x, hud.size.y - hud._safe_bottom)).encloses(meter):
		problems.append("%s: off screen" % label)
	var zones := {"wheel": hud.wheel_rect, "arrows": hud.arrows_rect, "tilt": hud.tilt_rect, "horn": hud.horn_rect,
		"exit": hud.exit_rect, "brake": hud.brake_rect, "gas": hud.gas_rect, "door": hud.door_rect}
	for zone_name in zones:
		if _rect_gap_px(meter, zones[zone_name]) < 8.0 * s - 0.5: problems.append("%s: %s" % [label, zone_name])


## The passenger's picture: on the screen and apart from every control of a car.
func _portrait_clashes(hud, label: String, problems: Array[String]) -> void:
	var picture: Rect2 = hud.passenger_rect
	if not Rect2(Vector2.ZERO, Vector2(hud.size.x, hud.size.y - hud._safe_bottom)).encloses(picture): problems.append("%s: portrait off screen" % label)
	if picture.size.x < 44.0 * hud._scale: problems.append("%s: portrait too small" % label)
	for zone in [hud.wheel_rect, hud.arrows_rect, hud.tilt_rect, hud.horn_rect, hud.exit_rect, hud.brake_rect, hud.gas_rect, hud.speedometer_rect]:
		if _rect_gap_px(picture, zone) < 4.0 * hud._scale: problems.append("%s: portrait at %s covers %s" % [label, str(picture), str(zone)])


## The portrait of a passenger in the driving HUD: shown only with one, and a tap on it
## lets the passenger out, or shakes its head where that is not safe.
func _lift_portrait_checks() -> void:
	_world = await TestSupport.fresh_world(self, _world)
	_world._traffic.set_process(false)
	_world._roads.replace([PackedVector2Array([Vector2(100, 400), Vector2(1300, 400)]), PackedVector2Array([Vector2(700, 400), Vector2(700, 900)])])
	_world._roads.prepare_network()
	var car := Main.RoadCar.new()
	car.world = _world
	car.road = 0
	car.offset = 200.0
	_world.add_child(car)
	_world._cars.append(car)
	_world._traffic.adopt_network()
	_world._toolbar.activate(Main.Toolbar.Action.VIEW_3D)
	await _settle()
	var view: ViewMode = _world.view_mode
	view.set_mode(ViewMode.CAB, car.get_instance_id())
	await _settle()
	_tap(view._wheel_button.get_global_rect().get_center())
	await _settle()
	var hud = view._driving_hud
	var middle: Vector2 = hud.passenger_rect.get_center()
	_check(_world.is_free_drive_active() and not hud._portrait.visible and not hud.hit_test(middle), "Without a passenger there is no portrait and its place is free")
	var rider := Main.Cargo.new()
	rider.character_kind = "rabbit"
	car.seats[1].add_child(rider)
	rider.place(car.seats[1], Vector2.ZERO, false)
	car.seats[1].load_item = rider
	_world._cargo.append(rider)
	for i in 4: await process_frame
	_check(hud._portrait.visible and hud._portrait.shown.kind == "rabbit" and hud.hit_test(middle), "Whoever rides along is in the portrait")
	var paints: int = hud._portrait.paints
	for i in 6: await process_frame
	_check(hud._portrait.paints == paints, "The portrait is painted once, not every frame (%d, %d)" % [paints, hud._portrait.paints])
	car.position = Vector2(700, 413)
	_touch_tap(3, middle)
	_check(rider.get_parent() == car.seats[1] and hud._portrait._tween != null and hud._portrait._tween.is_running(), "On a junction a tap only makes it shake its head")
	_touch(4, true, middle)
	_touch(4, false, Vector2(640, 200))
	_check(rider.get_parent() == car.seats[1] and hud._passenger_pointer == -2, "A finger that slides away does nothing")
	car.position = Vector2(400, 413)
	_world._free_drive.drive_speed = 0.0
	# A touch the system takes away is no tap.
	_touch(4, true, middle)
	_check(hud._passenger_pointer == 4, "The portrait holds the finger")
	_touch(4, false, middle, true)
	_check(rider.get_parent() == car.seats[1] and hud._passenger_pointer == -2, "A cancelled touch lets nobody out")
	# Together with a pedal: each finger keeps its own control.
	_touch(5, true, hud.brake_rect.get_center())
	_touch(4, true, middle)
	_check(hud._brake_pointer == 5 and hud._passenger_pointer == 4 and rider.get_parent() == car.seats[1], "A finger on the portrait does not take the pedal away")
	_touch(4, false, middle, true)
	_check(hud._brake_pointer == 5 and hud._passenger_pointer == -2 and rider.get_parent() == car.seats[1], "Nor does a cancelled one, and the pedal is held on")
	_touch(5, false, hud.brake_rect.get_center())
	_touch(5, true, hud.gas_rect.get_center())
	_world._free_drive.drive_speed = 60.0
	_touch_tap(4, middle)
	_check(hud._gas_pointer == 5 and _world._free_drive.gas_held and rider.get_parent() == car.seats[1], "A tap with the other pedal held in a driving car lets nobody out")
	_touch(5, false, hud.gas_rect.get_center())
	_check(hud._gas_pointer == -2 and not _world._free_drive.gas_held, "Then the pedal is free again")
	car.position = Vector2(400, 413)
	_world._free_drive.drive_speed = 0.0
	_touch_tap(3, middle)
	_check(rider.get_parent() == _world._cargo_layer and car.seats[1].load_item == null, "By the road a tap lets it out")
	for i in 3: await process_frame
	_check(not hud._portrait.visible and _world.is_free_drive_active(), "The portrait goes away and the drive goes on")
	_world.request_free_drive_stop()


func _free_drive_protection_checks(view: ViewMode, hud) -> void:
	await _settle()
	var rim: Control = hud._rim
	var stripe: Rect2 = hud._rim.alignment_stripe()
	var local_center := rim.size * 0.5
	var marker := stripe.get_center()
	_check(is_equal_approx(marker.x, local_center.x) and marker.y < local_center.y - rim.size.x * 0.4
		and hud._rim.ALIGNMENT_GOLD == Color("efbd60"), "The wooden rim has a gold alignment stripe at twelve o'clock")
	var draws := [0]
	var draw_probe := func(): draws[0] += 1
	rim.draw.connect(draw_probe)
	rim.queue_redraw()
	await process_frame
	await process_frame
	var initial_draws: int = draws[0]
	var original_marker := rim.get_global_transform() * marker
	var original_angle: float = hud._rotator.rotation
	hud.steer_value = 0.65
	hud._apply_wheel_rotation()
	var turned_marker := rim.get_global_transform() * marker
	for i in 12:
		hud.step(1.0 / 60.0)
		await process_frame
	_check(turned_marker.distance_to(original_marker) > 8 and initial_draws > 0 and draws[0] == initial_draws,
		"The alignment stripe travels with the rim transform without queueing redraws while steering (%.1f px, draws %d → %d)" % [turned_marker.distance_to(original_marker), initial_draws, draws[0]])
	rim.draw.disconnect(draw_probe)
	hud.steer_value = 0.0
	hud._rotator.rotation = original_angle

	var drive := _world._free_drive
	var data := Main.WorldState.Geometry.new()
	var house := Main.WorldState.FeatureData.new()
	house.kind = "cottage"
	house.transform = Transform2D(0.0, Vector2(-85, -13))
	data.features.append(house)
	var grid = drive.obstacles
	grid.build(data, [], 1, 2)
	view._free_chase_arm = INF
	var pivot := Vector3(0, 0.24, 0)
	var desired := Vector3(-2.2, 0.68, 0)
	var wall := view._protect_free_chase(pivot, desired, 1.0 / 60.0)
	_check(wall.x > -1.02 and wall.x < -0.91, "Free Drive Chase pulls in before the house wall on the first frame (%s)" % wall)
	var over: float = grid.camera_fraction(pivot + Vector3.UP * 3, desired + Vector3.UP * 3, view.CAB_NEAR)
	_check(over == 1.0, "A Chase ray above the house clears its height interval")

	# Use an actual forest trunk and direct the ray across its low section.
	data.features.clear()
	for y in range(-1, 2):
		for x in range(-2, 1): data.landscape[Vector2i(x, y)] = "forest"
	grid.build(data, [], 1, 2)
	var trunk = grid._shapes[0]
	var tree_at := WorldView.point(trunk.a, trunk.height.y * 0.5)
	var tree_start := tree_at + Vector3(0.65, 0, 0)
	var tree_end := tree_at - Vector3(0.75, 0, 0)
	view._free_chase_arm = INF
	var tree := view._protect_free_chase(tree_start, tree_end, 1.0 / 60.0)
	_check(tree.x > tree_at.x + 0.07 and tree.x < tree_start.x - 0.3, "The Chase arm also pulls in before a rendered forest trunk")
	grid.build(Main.WorldState.Geometry.new(), [], 1, 2)
	var released := view._protect_free_chase(tree_start, tree_end, 1.0 / 60.0)
	_check(released.x < tree.x and released.x > tree_end.x + 0.5, "Losing the trunk starts a gradual Chase release")
	var previous := released
	var monotonic := true
	for i in 90:
		var step := view._protect_free_chase(tree_start, tree_end, 1.0 / 60.0)
		monotonic = monotonic and step.x <= previous.x
		previous = step
	_check(monotonic and previous.distance_to(tree_end) < 0.005, "Chase release converges smoothly without overshoot")

	data.landscape.clear()
	house.transform = Transform2D(0.0, Vector2(-52, -13))
	data.features.append(house)
	grid.build(data, [], 1, 2)
	view._free_chase_arm = INF
	var close := view._protect_free_chase(pivot, desired, 1.0 / 60.0)
	_check(close.y > pivot.y + 0.07 and grid.camera_fraction(pivot, close, view.CAB_NEAR * 0.98) == 1.0,
		"At a tight wall Chase lifts inside the available camera clearance")
	drive.invalidate_obstacles()
	view._free_chase_arm = INF


func _env_panel_3d_checks() -> void:
	var view = _world.view_mode
	var toolbar = _world._toolbar
	var recording: bool = _world.record_object_history
	_world.record_object_history = true
	await _settle()
	_check(view.mode == ViewMode.CAB and view._env_button.visible and view._env_phase_buttons.size() == 5 and view._env_season_buttons.size() == 5, "3D Environment button is visible in the cab with both rows ready")
	_check(view.get_property_list().filter(func(prop): return prop.get("name") == "_sky_toggle").is_empty(), "The Etapa I star panel is gone")
	var yaw_before: float = view._look_yaw
	_tap(view._env_button.get_global_rect().get_center())
	await process_frame
	await process_frame
	_check(view._env_open and view._env_panel.visible and Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(view._env_panel.get_global_rect()), "Environment button opens a popover inside the viewport")
	var day_button = view._env_phase_buttons[Main.Toolbar.Action.DAY]
	var summer_button = view._env_season_buttons[Main.Toolbar.Action.SUMMER]
	_check(day_button.selected and summer_button.selected, "Popover highlights match the current day phase and season")
	_tap(view._env_phase_buttons[Main.Toolbar.Action.NIGHT].get_global_rect().get_center())
	await process_frame
	_check(_world._day_phase == "night" and view.mode == ViewMode.CAB and is_equal_approx(view._look_yaw, yaw_before), "Night tap in 3D sets the phase without moving the camera")
	_check(view._env_phase_buttons[Main.Toolbar.Action.NIGHT].selected and view._env_open, "Night stays highlighted and the popover stays open")
	var distance_before: float = view._distance
	_mouse(MOUSE_BUTTON_WHEEL_UP, true, view._env_panel.get_global_rect().get_center())
	_check(is_equal_approx(view._distance, distance_before), "Wheel over the popover does not zoom the camera")
	_tap(Vector2(80, 120))
	await process_frame
	_check(not view._env_open and not view._env_panel.visible and view.mode == ViewMode.CAB and is_equal_approx(view._look_yaw, yaw_before), "Tap outside closes the popover and never reaches the camera")
	_tap(view._env_button.get_global_rect().get_center())
	await process_frame
	_tap(view._env_phase_buttons[Main.Toolbar.Action.MORNING].get_global_rect().get_center())
	await process_frame
	_check(_world._day_phase == "morning" and not _world._day_auto, "Morning tap in 3D sets the phase by hand")
	_tap(view._env_phase_buttons[Main.Toolbar.Action.EVENING].get_global_rect().get_center())
	await process_frame
	_check(_world._day_phase == "evening" and not _world._day_auto, "Evening tap in 3D sets the phase by hand")
	_tap(view._env_phase_buttons[Main.Toolbar.Action.DAY_AUTO].get_global_rect().get_center())
	await process_frame
	_check(_world._day_auto and view._env_phase_buttons[Main.Toolbar.Action.DAY_AUTO].selected, "Automaticky tap in 3D enables the day cycle")
	_world.advance_day_clock(600.0)
	await process_frame
	var soft_button = view._env_phase_buttons[{Main.Toolbar.Action.MORNING: Main.Toolbar.Action.MORNING, "morning": Main.Toolbar.Action.MORNING, "day": Main.Toolbar.Action.DAY, "evening": Main.Toolbar.Action.EVENING, "night": Main.Toolbar.Action.NIGHT}[_world._day_phase]]
	_check(soft_button.soft_selected and not soft_button.selected, "In automatic mode the current 3D phase (%s) glows softly" % _world._day_phase)
	_tap(view._env_season_buttons[Main.Toolbar.Action.WINTER].get_global_rect().get_center())
	for i in 600:
		await process_frame
		if _world._season == "winter" and not view.preparing and not view.view.needs_build(_world.world_state): break
	_check(_world._season == "winter", "Winter tap in 3D changes the season")
	# The rebuild after the season change keeps the popover (same mode).
	_check(view._env_open, "Environment popover stays open across the season rebuild")
	_tap(view._env_season_buttons[Main.Toolbar.Action.SEASON_AUTO].get_global_rect().get_center())
	await process_frame
	_check(_world._season_auto and view._env_season_buttons[Main.Toolbar.Action.SEASON_AUTO].selected, "Season Auto tap in 3D enables the season cycle")
	if _world._season_auto:
		_world._undo_last_track()
		_check(not _world._season_auto, "Undo reverses the 3D season-auto tap")
		_world._redo_last_action()
		_check(_world._season_auto, "Redo restores the 3D season-auto tap")
	else:
		_check(false, "Undo reverses the 3D season-auto tap")
		_check(false, "Redo restores the 3D season-auto tap")
	view._bird_button.pressed.emit()
	await _settle()
	_check(view.mode == ViewMode.LANDSCAPE and view._env_button.visible, "Environment button stays visible in the bird's-eye view")
	_tap(view._env_button.get_global_rect().get_center())
	await process_frame
	_tap(view._env_phase_buttons[Main.Toolbar.Action.DAY].get_global_rect().get_center())
	await process_frame
	_check(_world._day_phase == "day" and not _world._day_auto and view._env_phase_buttons[Main.Toolbar.Action.DAY].selected, "Day tap in the bird's-eye view sets the phase by hand")
	_tap(view._env_button.get_global_rect().get_center())
	await process_frame
	_check(not view._env_open, "Re-tapping the Environment button closes the popover")
	_tap(view._env_button.get_global_rect().get_center())
	await process_frame
	_tap(view._env_season_buttons[Main.Toolbar.Action.SPRING].get_global_rect().get_center())
	for i in 600:
		await process_frame
		if _world._season == "spring" and not view.preparing and not view.view.needs_build(_world.world_state): break
	_check(_world._season == "spring", "Spring tap in 3D changes the season")
	_check(view._env_now_button != null and view._env_now_button.visible and view._env_now_button.action == Main.Toolbar.Action.ENVIRONMENT_NOW, "3D popover carries the Teď button")
	var now_rect: Rect2 = view._env_now_button.get_global_rect()
	var morning_rect: Rect2 = view._env_phase_buttons[Main.Toolbar.Action.MORNING].get_global_rect()
	_check(now_rect.end.y <= morning_rect.position.y and now_rect.size.y >= 48.0, "Teď spans the popover top above the phase row (now %s, morning %s)" % [str(now_rect), str(morning_rect)])
	for shot_size in [Vector2i(2400, 1080), Vector2i(2000, 1200), Vector2i(1280, 720)]:
		root.size = shot_size
		await process_frame
		await process_frame
		_check(view._env_button.visible and view._env_panel.get_global_rect().end.x <= float(shot_size.x) and view._env_panel.get_global_rect().position.x >= 0.0, "3D Environment popover fits %s" % str(shot_size))
		_check(view._env_now_button.get_global_rect().end.y <= view._env_panel.get_global_rect().end.y and view._env_now_button.get_global_rect().end.x <= view._env_panel.get_global_rect().end.x + 1.0 and view._env_now_button.get_global_rect().position.x >= view._env_panel.get_global_rect().position.x - 1.0, "Teď fits inside the popover at %s" % str(shot_size))
	toolbar.activate(Main.Toolbar.Action.VIEW_MAP)
	for i in 600:
		await process_frame
		if not _world.in_3d(): break
	await process_frame
	_check(not view._env_button.visible and _world._day_phase == "day" and _world._season == "spring", "Back in 2D the button hides and the phase/season choices remain")
	_tap(toolbar._buttons[Main.Toolbar.Action.ENVIRONMENT].get_global_rect().get_center())
	await process_frame
	_check(toolbar._buttons[Main.Toolbar.Action.DAY].selected and toolbar._buttons[Main.Toolbar.Action.SPRING].selected, "2D Environment menu highlights the phase and season chosen in 3D")
	_check(toolbar._buttons.has(Main.Toolbar.Action.ENVIRONMENT_NOW), "2D Environment menu carries the Teď button")
	var now_2d: Rect2 = toolbar._buttons[Main.Toolbar.Action.ENVIRONMENT_NOW].get_global_rect()
	var spring_2d: Rect2 = toolbar._buttons[Main.Toolbar.Action.SPRING].get_global_rect()
	_check(now_2d.end.y <= spring_2d.position.y and now_2d.size.x > spring_2d.size.x, "2D Teď spans the menu top above the season row (now %s, spring %s)" % [str(now_2d), str(spring_2d)])
	toolbar.close_menus()
	# Restore the state the following checks expect: summer, no season
	# cycle, and the cab as the last used 3D view.
	_world._set_season_auto(false)
	_world._set_season("summer")
	toolbar.activate(Main.Toolbar.Action.VIEW_3D)
	await _settle()
	view._cab_button.pressed.emit()
	await _settle()
	_check(view.mode == ViewMode.CAB, "Back in the cab for the following checks")
	_world.record_object_history = recording


## Regression: the 3D HUD buttons are STOP Controls; with touch-to-mouse
## emulation off they never fired on a real touch and the touch leaked into
## the hidden 2D map. The Environment button also sat under the open world
## menu and swallowed its taps.

func _modal_input_lock_checks(view: ViewMode) -> void:
	var Action = Main.Toolbar.Action
	var tb = _world._toolbar
	var real_fetcher = _world._updater.fetcher
	_world._updater.fetcher = func(_url): return OK
	_check(view.get_index() == tb.get_index() + 1, "ViewMode sits right behind the toolbar in tree order, ahead of the modals")
	# Every modal panel (Zvuk, Obloha, Aktualizace, Hlášení chyb) must carry
	# OVERLAY_BIT on all its CanvasItem descendants; otherwise it is culled
	# invisible in 3D while still swallowing every tap and click.
	_check(root.canvas_cull_mask == ViewMode.OVERLAY_BIT, "3D view culls the 2D canvas to OVERLAY_BIT")
	var modal_specs := [
		[_world._audio_panel, "Audio"],
		[_world._sky_panel, "Sky"],
		[_world._updater.panel, "Update"],
		[_world._crash_reports.panel, "Crash reports"],
	]
	_check(_world.modal_panels().size() == modal_specs.size(), "Main.modal_panels() exposes every modal panel")
	for mspec in modal_specs:
		_check(_all_canvas_items_have_overlay(mspec[0]), "%s panel CanvasItems carry OVERLAY_BIT in 3D (visible, not culled)" % mspec[1])
	var yaw0: float = view._look_yaw
	var focus0: Vector3 = view._focus
	# Zvuk: mouse inside, drag over the dimmed background, Escape, reopen, Zavřít.
	await _open_world_action(Action.AUDIO)
	_check(_world._audio_panel.opened and view.mode == ViewMode.CAB, "Audio panel opens over 3D from the world menu")
	var music_on: bool = _world._audio_panel._music_on()
	_tap(_world._audio_panel.target_rect("music_toggle").get_center())
	await process_frame
	_check(_world._audio_panel.opened and _world._audio_panel._music_on() != music_on and not view._cab_picker.opened, "Mouse click inside the Audio panel works in 3D and changes its switch")
	_check_input_clean(view, "Audio panel mouse click")
	_tap(tb._view_3d.get_global_rect().get_center())
	await process_frame
	_check(_world._audio_panel.opened and _world.in_3d() and view.mode == ViewMode.CAB, "Toolbar tap behind the open Audio panel does not leak anywhere")
	_drag_dimmed_bg(view, "Audio")
	_escape_key()
	await process_frame
	_check(not _world._audio_panel.opened and _world.in_3d() and view.mode == ViewMode.CAB, "Escape closes the Audio panel and stays in 3D")
	await _open_world_action(Action.AUDIO)
	_tap(_world._audio_panel.target_rect("close").get_center())
	await process_frame
	_check(not _world._audio_panel.opened, "Audio Zavřít button closes the panel in 3D")
	_check_toolbar_pulse(view, "after Audio panel")
	# Obloha: mouse and touch inside, overlap with the 3D bottom row
	# (Variant B single row: the centred panel covers its middle
	# buttons, where the old centred selector used to sit).
	await _open_world_action(Action.SKY_SETTINGS)
	var sky = _world._sky_panel
	var state = _world.sky_state
	_check(sky.opened and view.mode == ViewMode.CAB, "Sky panel opens over 3D from the world menu")
	var hud_rect: Rect2 = view._faster_button.get_global_rect()
	var overlap: Rect2 = sky._panel.intersection(hud_rect)
	_check(overlap.has_area(), "Sky panel overlaps the 3D bottom HUD row at 1280x720")
	var twinkle_before: bool = state.twinkle_enabled
	_tap(sky.target_rect("twinkle").get_center())
	await process_frame
	_check(sky.opened and state.twinkle_enabled != twinkle_before and not view._cab_picker.opened, "Mouse click inside the Sky panel works in 3D")
	# Namluvené názvy row (IV-D): toggles the voice preference.
	sky.scroll_body(10000.0)
	await process_frame
	var voice_panel_before: bool = state.voice_enabled
	_tap(sky.target_rect("voice").get_center())
	await process_frame
	_check(state.voice_enabled != voice_panel_before, "Namluvené názvy row toggles the voice preference")
	_tap(sky.target_rect("voice").get_center())
	await process_frame
	_check(state.voice_enabled == voice_panel_before, "Namluvené názvy row toggles back")
	var speed_before_sky_tap: int = _world.vehicle_speed_level(view.subject_id)
	_touch_tap(31, overlap.get_center())
	await process_frame
	_check(sky.opened and not view._cab_picker.opened, "Mouse/touch over the HUD-row overlap stays with the Sky panel, picker stays closed")
	_check(_world.vehicle_speed_level(view.subject_id) == speed_before_sky_tap, "Tap over the HUD-row overlap does not change vehicle speed")
	_check_input_clean(view, "Sky panel overlap tap")
	var yaw_sky: float = view._look_yaw
	_mouse(MOUSE_BUTTON_LEFT, true, Vector2(20, 300))
	_motion(Vector2(140, 300), Vector2(120, 0))
	_mouse(MOUSE_BUTTON_LEFT, false, Vector2(140, 300))
	_check(is_equal_approx(view._look_yaw, yaw_sky) and sky.opened, "Mouse drag over the Sky backdrop does not turn the cab")
	_drag_dimmed_bg(view, "Sky")
	_escape_key()
	await process_frame
	_check(not sky.opened and _world.in_3d() and view.mode == ViewMode.CAB, "Escape closes the Sky panel and stays in the cab")
	await _open_world_action(Action.SKY_SETTINGS)
	_touch_tap(32, sky.target_rect("close").get_center())
	await process_frame
	_check(not sky.opened, "Touch on Sky Zavřít closes the panel in 3D")
	_check_toolbar_pulse(view, "after Sky panel")
	# Aktualizace and Hlášení chyb share the update panel.
	for spec in [[Action.UPDATE, _world._updater.panel, "Update"], [Action.DIAGNOSTICS, _world._crash_reports.panel, "Crash reports"]]:
		var panel = spec[1]
		await _open_world_action(spec[0])
		await process_frame
		_check(panel.opened and view.mode == ViewMode.CAB, "%s panel opens over 3D from the world menu" % spec[2])
		_tap(panel._panel.get_global_rect().get_center())
		await process_frame
		_check(panel.opened and not view._cab_picker.opened, "Click inside the %s panel keeps it open in 3D" % spec[2])
		_check_input_clean(view, spec[2] + " panel click")
		_drag_dimmed_bg(view, spec[2])
		_escape_key()
		await process_frame
		_check(not panel.opened and _world.in_3d() and view.mode == ViewMode.CAB, "Escape closes the %s panel and stays in 3D" % spec[2])
		await _open_world_action(spec[0])
		await process_frame
		_tap(panel._close.get_global_rect().get_center())
		await process_frame
		_check(not panel.opened, "%s Zavřít closes the panel in 3D" % spec[2])
		_check_toolbar_pulse(view, "after " + spec[2] + " panel")
	# At a small window the Sky close button sits over the cab controls;
	# the panel must still own that tap.
	root.size = Vector2i(900, 560)
	await process_frame
	await process_frame
	await _open_world_action(Action.SKY_SETTINGS)
	var small_sky = _world._sky_panel
	_check(small_sky.opened, "Sky panel opens at 900x560")
	_tap(small_sky.target_rect("close").get_center())
	await process_frame
	_check(not small_sky.opened and not view._cab_picker.opened and view.mode == ViewMode.CAB, "Sky Zavřít at 900x560 closes the panel, not the cab controls")
	root.size = Vector2i(1280, 720)
	await process_frame
	await process_frame
	_world._updater.fetcher = real_fetcher
	_check(is_equal_approx(view._look_yaw, yaw0) and view._focus == focus0, "Modal checks never move the 3D camera")

func _all_canvas_items_have_overlay(node: Node) -> bool:
	var found := 0
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var current: Node = stack.pop_back()
		if current is CanvasItem:
			found += 1
			if (current.visibility_layer & ViewMode.OVERLAY_BIT) == 0:
				return false
		for child in current.get_children(true):
			stack.append(child)
	return found > 0

func _open_world_action(action: int) -> void:
	var tb = _world._toolbar
	if not tb.group_menu_open(Main.Toolbar.Action.WORLD):
		_tap(tb._buttons[Main.Toolbar.Action.WORLD].get_global_rect().get_center())
		await process_frame
		await process_frame
	if action in Main.Toolbar.PARENTS_ACTIONS and not tb.parents_page_open():
		_tap(tb._buttons[Main.Toolbar.Action.PARENTS_MENU].get_global_rect().get_center())
		await process_frame
		await process_frame
	_check(await TestSupport.reveal_world_button(self, _world, action), "Menu action %d is revealed before the tap" % action)
	var button: Control = tb._buttons[action]
	_tap(button.get_global_rect().get_center())
	await process_frame
	await process_frame

func _drag_dimmed_bg(view: ViewMode, label: String) -> void:
	var yaw: float = view._look_yaw
	var focus: Vector3 = view._focus
	_touch(33, true, Vector2(60, 360))
	_drag(33, Vector2(220, 440), Vector2(160, 80))
	_touch(33, false, Vector2(220, 440))
	_check(is_equal_approx(view._look_yaw, yaw) and view._focus == focus, "Drag over the dimmed background does not move the camera (%s open)" % label)

func _check_toolbar_pulse(view: ViewMode, label: String) -> void:
	var pause_c: Vector2 = _world._toolbar._pause.get_global_rect().get_center()
	_tap(pause_c)
	_check(_world.simulation_paused, "Toolbar pause reacts at once %s" % label)
	_tap(pause_c)
	_check(not _world.simulation_paused, "Toolbar resume reacts at once %s" % label)
	_check_input_clean(view, "toolbar pulse " + label)

func _hud_touch_checks(view: ViewMode) -> void:
	var Action = Main.Toolbar.Action
	var tb = _world._toolbar
	var tracks_before: int = _world._tracks.size()
	_check(view.mode == ViewMode.CAB, "HUD touch checks start in the cab")
	for hud_button in [view._look_reset, view._chase_button, view._turn_button, view._slower_button, view._faster_button, view._auto_button, view._bird_button, view._cab_button, view._env_button]:
		_check(hud_button.mouse_filter == Control.MOUSE_FILTER_IGNORE, "No STOP HUD button can eat a chord release (%s)" % hud_button.name)
	for env_button in view._env_phase_buttons.values():
		_check(env_button.mouse_filter == Control.MOUSE_FILTER_IGNORE, "No STOP popover button can eat a chord release (%s)" % env_button.name)
	_touch_tap(41, view._env_button.get_global_rect().get_center())
	await process_frame
	_check(view._env_open and view.mode == ViewMode.CAB, "Touch on the 3D Environment button opens its popover")
	_check(view._hud_buttons()[0] == view._env_now_button and view._hud_buttons()[1] == view._env_phase_buttons[Action.MORNING], "Teď routes first, then the popover buttons before the HUD row they cover")
	var panel_corner: Vector2 = view._env_panel.get_global_rect().position + Vector2(6, 6)
	_check(view._hud_button_at(panel_corner) == null and view._hud_button_at(view._env_button.get_global_rect().get_center()) == view._env_button, "Empty popover area routes nowhere, the toggle button still hits")
	_check_input_clean(view, "env touch open")
	_touch_tap(42, view._env_phase_buttons[Action.NIGHT].get_global_rect().get_center())
	await process_frame
	_check(_world._day_phase == "night" and view._env_open, "Touch on a popover phase button sets the phase")
	_touch_tap(43, view._env_phase_buttons[Action.DAY].get_global_rect().get_center())
	await process_frame
	_touch_tap(44, view._env_button.get_global_rect().get_center())
	await process_frame
	_check(_world._day_phase == "day" and not view._env_open, "Touch toggles the Environment popover closed again")
	_touch_tap(45, view._bird_button.get_global_rect().get_center())
	await process_frame
	_check(view.mode == ViewMode.LANDSCAPE, "Touch on the bird's-eye button leaves the cab")
	_touch_tap(46, view._cab_button.get_global_rect().get_center())
	await process_frame
	_check(view.mode == ViewMode.CAB, "Touch on the cab button returns to the cab")
	var chase_before: bool = _world.chase_camera
	_touch_tap(47, view._chase_button.get_global_rect().get_center())
	await process_frame
	view._process(0.0)
	_check(_world.chase_camera != chase_before, "Touch on the chase button toggles the camera")
	_touch_tap(48, view._chase_button.get_global_rect().get_center())
	await process_frame
	view._process(0.0)
	_check(_world.chase_camera == chase_before, "Touch on the chase button toggles back")
	view._look_yaw = 0.5
	_touch_tap(49, view._look_reset.get_global_rect().get_center())
	await process_frame
	_check(is_equal_approx(view._look_yaw, 0.0), "Touch on the look-reset button looks ahead again")
	_check(_world._tracks.size() == tracks_before and _world._drawing == null, "HUD touches never leak into the hidden 2D map")
	_check_input_clean(view, "HUD touch taps")
	# Opening the world menu while the Environment popover is up closes the
	# popover; the music controls popover toggles by mouse and by touch.
	_tap(view._env_button.get_global_rect().get_center())
	await process_frame
	_tap(tb._buttons[Action.WORLD].get_global_rect().get_center())
	await process_frame
	_check(tb.group_menu_open(Action.WORLD) and not view._env_open, "World menu tap closes the Environment popover")
	tb.close_menus()
	var music_c: Vector2 = tb._music.get_global_rect().get_center()
	_tap(music_c)
	await process_frame
	_check(tb.music_controls().opened, "Mouse tap opens the music controls in 3D")
	_tap(music_c)
	await process_frame
	_check(not tb.music_controls().opened, "Mouse tap closes the music controls in 3D")
	_touch_tap(54, music_c)
	await process_frame
	_check(tb.music_controls().opened, "Touch tap opens the music controls in 3D")
	_touch_tap(55, music_c)
	await process_frame
	_check(not tb.music_controls().opened, "Touch tap closes the music controls in 3D")
	# The top-right corner of the open world menu owns its taps, not the
	# Environment button underneath it.
	tb.activate(Action.WORLD)
	await process_frame
	_check(tb.group_menu_open(Action.WORLD) and view._env_button.is_visible_in_tree(), "World menu opens over the Environment button")
	var shadows_button: Control = tb._buttons[Action.SHADOWS_3D]
	if not Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(shadows_button.get_global_rect()):
		tb.scroll_menu_by(400.0)
		await process_frame
	var shadows_before: bool = _world.shadows_3d
	_tap(shadows_button.get_global_rect().get_center())
	await process_frame
	_check(_world.shadows_3d != shadows_before, "World menu button inside the open menu works in 3D")
	tb.activate(Action.SHADOWS_3D)
	await process_frame
	if not tb.group_menu_open(Action.WORLD):
		tb.activate(Action.WORLD)
		await process_frame
	# A menu button may lie there too: the tap goes to the menu's own surface between its buttons.
	var corner := _menu_surface_over(tb, view._env_button.get_global_rect())
	_check(corner.is_finite(), "The open menu covers the Environment button")
	_tap(corner)
	await process_frame
	_check(not view._env_open and view.mode == ViewMode.CAB, "Mouse on the open menu corner hits the menu, not the Environment popover")
	if not tb.group_menu_open(Action.WORLD):
		tb.activate(Action.WORLD)
		await process_frame
	if tb.group_menu_open(Action.WORLD):
		_touch_tap(50, corner)
		await process_frame
		_check(not view._env_open and view.mode == ViewMode.CAB, "Touch on the open menu corner hits the menu, not the Environment popover")
	tb.close_menus()
	_check_input_clean(view, "menu corner taps")


func _menu_surface_over(tb, area: Rect2) -> Vector2:
	var panel: Rect2 = tb._group_panels[Main.Toolbar.Action.WORLD].get_global_rect()
	var buttons: Array = tb.group_options(Main.Toolbar.Action.WORLD).filter(func(action): return tb._buttons[action].is_visible_in_tree()).map(func(action): return tb._buttons[action].get_global_rect())
	for y in range(ceili(area.position.y) + 1, floori(area.end.y), 2):
		for x in range(ceili(area.position.x) + 1, floori(area.end.x), 2):
			var point := Vector2(x, y)
			if panel.has_point(point) and not buttons.any(func(button): return button.has_point(point)): return point
	return Vector2.INF


## Regression: interrupted gestures must not stick. A foreign touch release
## used to be consumed by the cab picker while a toolbar finger was down, a
## mouse chord over a STOP HUD button ate the toolbar release, and focus
## loss / a season rebuild mid-press left pointers behind.

func _pointer_stick_checks(view: ViewMode) -> void:
	var tb = _world._toolbar
	var pause_c: Vector2 = tb._pause.get_global_rect().get_center()
	var selector_c: Vector2 = view._cab_picker._selector.get_global_rect().get_center()
	_touch_tap(0, selector_c)
	await process_frame
	_check(view._cab_picker.opened, "Picker opens for the multitouch stick check")
	_touch(1, true, pause_c)
	_touch(0, true, selector_c)
	_touch(0, false, selector_c)
	var paused_before: bool = _world.simulation_paused
	_touch(1, false, pause_c)
	await process_frame
	_check(_world._touches.is_empty() and _world._active_index == -1, "Foreign picker release does not stick the toolbar finger in Main")
	_check(_world.simulation_paused != paused_before, "Toolbar finger still toggles pause after its release reaches Main")
	if _world.simulation_paused:
		_tap(pause_c)
		await process_frame
	if view._cab_picker.opened:
		view._cab_picker.close()
	_check_input_clean(view, "multitouch picker stick")
	# Review 1: finger 0 turns, finger 1 presses look-reset, finger 0 opens
	# the cab picker; opening clears the HUD claim (opened_changed), so
	# finger 1's release under the picker and later taps stay harmless.
	var look_c: Vector2 = view._look_reset.get_global_rect().get_center()
	_touch(0, true, Vector2(640, 380))
	_drag(0, Vector2(700, 380), Vector2(60, 0))
	view._look_yaw = 0.5
	_touch(1, true, look_c)
	_check(view._hud_pointer == 1, "Second finger claims the look-reset button")
	_touch(0, false, Vector2(700, 380))
	_touch(0, true, selector_c)
	_touch(0, false, selector_c)
	await process_frame
	_check(view._cab_picker.opened, "First finger opens the picker over the held HUD finger")
	_touch(1, false, look_c)
	_check(view._hud_pointer == -2, "HUD release completes even while the picker is open")
	_touch_tap(0, Vector2(8, 220))
	await process_frame
	_check(not view._cab_picker.opened, "Outside tap closes the picker after the HUD claim")
	_touch_tap(0, look_c)
	await process_frame
	_check(is_equal_approx(view._look_yaw, 0.0), "Recycled finger 0 activates the HUD button after the picker opened under finger 1")
	# Review 2: a stale toolbar touch in 3D (release lost) must be cleaned
	# when the same finger presses again on the canvas (ViewMode path here;
	# the Main guard path is covered during _prepare just below).
	_touch(1, true, pause_c)
	_check(_world._touches.has(1) and _world._active_index == 1, "Toolbar finger tracked in 3D")
	_touch(1, true, Vector2(640, 360))
	_check(_world._touches.is_empty() and _world._active_index == -1, "Canvas re-press cleans the stale 3D toolbar touch")
	_touch(1, false, Vector2(640, 360))
	_check_toolbar_pulse(view, "after stale touch cleanup")
	# Same stale touch, but the re-press lands while _prepare bypasses
	# ViewMode._input, so only Main's 3D guard can clean it.
	_touch(1, true, pause_c)
	_check(_world._touches.has(1), "Toolbar finger tracked again for the guard path")
	# Not awaited: what follows happens while the rebuild runs.
	view._prepare(ViewMode.CAB, view.subject_id)
	_touch(1, true, Vector2(200, 300))
	_check(_world._touches.is_empty() and _world._active_index == -1, "Guard path cleans the stale touch during prepare")
	_touch(1, false, Vector2(200, 300))
	for i in 900:
		await process_frame
		if not view.preparing: break
	_check_toolbar_pulse(view, "after guard-path cleanup")
	# Review 4: while finger 0 holds the selector, finger 1 must still pan
	# in landscape, and a picker hidden mid-hold must drop its pointer.
	_tap(view._bird_button.get_global_rect().get_center())
	await process_frame
	_check(view.mode == ViewMode.LANDSCAPE, "Landscape for the picker foreign-press check")
	selector_c = view._cab_picker._selector.get_global_rect().get_center()
	var focus_before: Vector3 = view._focus
	_touch(0, true, selector_c)
	_touch(1, true, Vector2(640, 360))
	_drag(1, Vector2(760, 420), Vector2(120, 60))
	_touch(1, false, Vector2(760, 420))
	_check(view._focus != focus_before, "Second finger pans while the first holds the selector")
	_touch(0, false, selector_c)
	await process_frame
	_check(view._cab_picker.opened, "Held selector finger opens the picker on release")
	_touch_tap(0, Vector2(8, 220))
	await process_frame
	_touch(0, true, selector_c)
	view._cab_picker.visible = false
	_touch(0, false, selector_c)
	_check(view._cab_picker._pointer == -2, "Picker hidden mid-hold drops its pointer")
	view._cab_picker.visible = true
	_touch_tap(1, selector_c)
	await process_frame
	_check(view._cab_picker.opened, "Picker tap works after the hidden hold")
	_touch_tap(1, Vector2(8, 220))
	await process_frame
	_touch_tap(0, view._cab_button.get_global_rect().get_center())
	await process_frame
	_check(view.mode == ViewMode.CAB, "Back in the cab after the picker checks")
	# Mouse chord: left on the toolbar pause, right and releases over the
	# Environment button. No pointer may be left behind.
	var env_c: Vector2 = view._env_button.get_global_rect().get_center()
	_mouse(MOUSE_BUTTON_LEFT, true, pause_c)
	_mouse(MOUSE_BUTTON_RIGHT, true, env_c)
	_mouse(MOUSE_BUTTON_LEFT, false, env_c)
	_mouse(MOUSE_BUTTON_RIGHT, false, env_c)
	await process_frame
	_check(_world._active_index == -1 and _world._mouse_pan_buttons == 0, "Mouse chord over a HUD button leaves no stuck pointer")
	_check_input_clean(view, "mouse chord")
	_check_toolbar_pulse(view, "after mouse chord")
	# Focus loss in the middle of a cab gesture and a picker press.
	_touch(53, true, Vector2(640, 380))
	_drag(53, Vector2(700, 380), Vector2(60, 0))
	view.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(view._touches.is_empty() and view._drag_mouse == MOUSE_BUTTON_NONE and view._cab_picker._pointer == -2, "Focus loss clears the 3D gesture and picker pointer")
	_touch(53, false, Vector2(700, 380))
	_touch(53, true, view._cab_picker._selector.get_global_rect().get_center())
	view.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_touch(53, false, view._cab_picker._selector.get_global_rect().get_center())
	_check_input_clean(view, "focus loss mid-press")
	_touch_tap(53, view._cab_picker._selector.get_global_rect().get_center())
	await process_frame
	_check(view._cab_picker.opened, "Picker accepts a fresh touch after focus loss")
	if view._cab_picker.opened:
		view._cab_picker.close()
	# A season rebuild (`_prepare`) in the middle of a touch: the release
	# after it is foreign everywhere and must stick nowhere.
	_touch(54, true, Vector2(640, 380))
	_world._set_season("winter")
	for i in 600:
		await process_frame
		if not view.preparing and view.view.season == "winter": break
	_touch(54, false, Vector2(640, 380))
	await process_frame
	_check_input_clean(view, "season rebuild mid-press")
	var yaw_before: float = view._look_yaw
	_touch(54, true, Vector2(640, 380))
	_drag(54, Vector2(740, 380), Vector2(100, 0))
	_touch(54, false, Vector2(740, 380))
	_check(not is_equal_approx(view._look_yaw, yaw_before), "Fresh drag works right after the mid-press rebuild")
	_world._set_season("summer")
	for i in 600:
		await process_frame
		if not view.preparing and not view.view.needs_build(_world.world_state): break
	# Review 7: a rebuild landing in the same mode/subject must keep the
	# Environment popover; only a real mode/subject change closes it.
	_tap(view._env_button.get_global_rect().get_center())
	await process_frame
	_check(view._env_open, "Environment popover open for the rebuild check")
	# Not awaited: what follows happens while the rebuild runs.
	view._prepare(ViewMode.CAB, view.subject_id)
	_check(view.preparing and view._env_open, "Rebuild drops pointers but keeps the popover during the rebuild")
	await process_frame
	_check(view.preparing and view._env_open, "Popover flag survives the rebuild frames")
	for i in 900:
		await process_frame
		if not view.preparing: break
	_check(view._env_open and view.mode == ViewMode.CAB, "Popover stays open when the rebuild lands in the same cab")
	_tap(view._bird_button.get_global_rect().get_center())
	await process_frame
	_check(view.mode == ViewMode.CAB and not view._env_open, "Tap outside the popover closes it instead of switching")
	_tap(view._bird_button.get_global_rect().get_center())
	await process_frame
	_check(view.mode == ViewMode.LANDSCAPE and not view._env_open, "Mode change to landscape closes the popover")
	_tap(view._env_button.get_global_rect().get_center())
	await process_frame
	_check(view._env_open, "Environment popover open in landscape")
	# Not awaited: what follows happens while the rebuild runs.
	view._prepare(ViewMode.LANDSCAPE, 0)
	for i in 900:
		await process_frame
		if not view.preparing: break
	_check(view._env_open and view.mode == ViewMode.LANDSCAPE, "Popover stays open when the rebuild lands in the same landscape")
	_tap(view._env_button.get_global_rect().get_center())
	await process_frame
	_touch_tap(0, view._cab_button.get_global_rect().get_center())
	await process_frame
	_check(view.mode == ViewMode.CAB and not view._env_open, "Back in the cab with the popover closed")
	# Press on a toolbar button, release over a 3D control: the press is
	# cancelled there and nothing may stick anywhere.
	var world_c: Vector2 = tb._buttons[Main.Toolbar.Action.WORLD].get_global_rect().get_center()
	_mouse(MOUSE_BUTTON_LEFT, true, world_c)
	_mouse(MOUSE_BUTTON_LEFT, false, view._env_button.get_global_rect().get_center())
	_check_input_clean(view, "press WORLD release on env button")
	_mouse(MOUSE_BUTTON_LEFT, true, world_c)
	_mouse(MOUSE_BUTTON_LEFT, false, view._cab_picker._selector.get_global_rect().get_center())
	_check_input_clean(view, "press WORLD release on cab selector")
	_mouse(MOUSE_BUTTON_LEFT, true, pause_c)
	_mouse(MOUSE_BUTTON_LEFT, false, view._bird_button.get_global_rect().get_center())
	_check_input_clean(view, "press pause release on bird button")
	_mouse(MOUSE_BUTTON_RIGHT, true, world_c)
	_mouse(MOUSE_BUTTON_RIGHT, false, Vector2(300, 300))
	_check_input_clean(view, "right press on WORLD release on canvas")
	_mouse(MOUSE_BUTTON_MIDDLE, true, Vector2(640, 380))
	_motion(Vector2(720, 380), Vector2(80, 0))
	_mouse(MOUSE_BUTTON_MIDDLE, false, Vector2(720, 380))
	_check_input_clean(view, "middle-button drag in the cab")
	# Multitouch: one finger held on WORLD, a second taps the cab selector
	# open; the held finger's own release must still reach Main.
	_touch(56, true, world_c)
	_touch_tap(57, view._cab_picker._selector.get_global_rect().get_center())
	await process_frame
	_check(view._cab_picker.opened, "Second finger opens the cab picker while WORLD is held")
	_touch(56, false, world_c)
	await process_frame
	_check(_world._touches.is_empty() and _world._active_index == -1 and tb.group_menu_open(Main.Toolbar.Action.WORLD), "Held WORLD finger releases cleanly under the open picker")
	_tap(Vector2(100, 100))
	await process_frame
	_check(not view._cab_picker.opened, "Mouse tap outside closes the picker after multitouch")
	_tap(tb._view_map.get_global_rect().get_center())
	await process_frame
	_check(not _world.in_3d(), "Mouse tap on VIEW_MAP leaves 3D after multitouch")
	_tap(tb._view_3d.get_global_rect().get_center())
	for i in 600:
		await process_frame
		if _world.in_3d() and not view.preparing: break
	if view.mode != ViewMode.CAB:
		_touch_tap(58, view._cab_button.get_global_rect().get_center())
		await process_frame
	_check(view.mode == ViewMode.CAB, "Back in the cab after the multitouch round trip")
	# Resume: paused, press on the canvas resumes, release over the
	# Environment button must not toggle it or stick the resume pointer.
	_tap(pause_c)
	await process_frame
	_check(_world.simulation_paused, "Paused for the resume-to-env check")
	_mouse(MOUSE_BUTTON_LEFT, true, Vector2(322, 300))
	_check(not _world.simulation_paused and _world._resume_pointers.has(Main.MOUSE_POINTER), "Canvas press resumes from pause in 3D")
	_mouse(MOUSE_BUTTON_LEFT, false, view._env_button.get_global_rect().get_center())
	await process_frame
	_check(_world._resume_pointers.is_empty() and not view._env_open, "Resume release over the Environment button drains cleanly")
	_check_input_clean(view, "resume to env button")
	# Touch drag that starts on the bird button: press+drag+release over it
	# activates it and never leaks into the hidden 2D map.
	var cam2d_before: Vector2 = _world._camera.position
	var bird_c: Vector2 = view._bird_button.get_global_rect().get_center()
	_touch(59, true, bird_c)
	_drag(59, bird_c + Vector2(30, 0), Vector2(30, 0))
	_touch(59, false, bird_c + Vector2(30, 0))
	await process_frame
	_check(view.mode == ViewMode.LANDSCAPE and _world._camera.position == cam2d_before, "Touch drag from the bird button switches view without moving the 2D camera")
	_touch_tap(60, view._cab_button.get_global_rect().get_center())
	await process_frame
	_check(view.mode == ViewMode.CAB, "Touch cab button returns after the bird drag")
	# Sky panel: focus loss while a press is down discards it; the panel and
	# a season change from inside it keep working through the rebuild.
	_world._open_sky_settings()
	await process_frame
	var twinkle_before: bool = _world.sky_state.twinkle_enabled
	_touch(61, true, _world._sky_panel.target_rect("twinkle").get_center())
	_world.propagate_notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_touch(61, false, _world._sky_panel.target_rect("twinkle").get_center())
	_check(_world.sky_state.twinkle_enabled == twinkle_before and _world._sky_panel._pointer == -2, "Sky press discarded by propagated focus-out")
	_world.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	_world.set_simulation_paused(false)
	_world._sky_panel.scroll_body(1200.0)
	await process_frame
	_tap(_world._sky_panel.target_rect("season_winter").get_center())
	await process_frame
	_check(_world._season == "winter", "Season tap inside the Sky panel applies in 3D")
	for i in 900:
		await process_frame
		if not view.preparing: break
	_check(_world._sky_panel.opened, "Sky panel stays open across the season rebuild")
	_tap(_world._sky_panel.target_rect("close").get_center())
	await process_frame
	_check(not _world._sky_panel.opened, "Sky Zavřít works right after the rebuild")
	_world._set_season("summer")
	for i in 900:
		await process_frame
		if not view.preparing: break
	# Wheel: zooms the landscape camera, but never over the open world menu.
	_tap(view._bird_button.get_global_rect().get_center())
	await process_frame
	var dist_before: float = view._distance
	_mouse(MOUSE_BUTTON_WHEEL_UP, true, Vector2(640, 360))
	await process_frame
	_check(view._distance != dist_before, "Wheel over the 3D canvas zooms the camera")
	dist_before = view._distance
	tb.activate(Main.Toolbar.Action.WORLD)
	await process_frame
	_mouse(MOUSE_BUTTON_WHEEL_UP, true, tb._group_panels[Main.Toolbar.Action.WORLD].get_global_rect().get_center())
	await process_frame
	_check(view._distance == dist_before and tb.group_menu_open(Main.Toolbar.Action.WORLD), "Wheel over the open world menu does not zoom the camera and keeps the menu open")
	tb.close_menus()
	_touch_tap(62, view._cab_button.get_global_rect().get_center())
	await process_frame
	# Short window: press WORLD, release on the menu scrollbar; the next
	# tap must work at once (self-heal) and the menu must scroll by touch.
	root.size = Vector2i(320, 320)
	await process_frame
	await process_frame
	tb.activate(Main.Toolbar.Action.WORLD)
	await process_frame
	var world_scroll: ScrollContainer = tb._settings_scroll
	var vbar: VScrollBar = world_scroll.get_v_scroll_bar()
	var world_c500: Vector2 = tb._buttons[Main.Toolbar.Action.WORLD].get_global_rect().get_center()
	var pause_c500: Vector2 = tb._pause.get_global_rect().get_center()
	if vbar.is_visible_in_tree():
		_mouse(MOUSE_BUTTON_LEFT, true, world_c500)
		_mouse(MOUSE_BUTTON_LEFT, false, vbar.get_global_rect().get_center())
		await process_frame
		var paused_now: bool = _world.simulation_paused
		_tap(pause_c500)
		await process_frame
		_check(_world.simulation_paused != paused_now, "Tap works at once after a release on the menu scrollbar")
		if _world.simulation_paused: _world.set_simulation_paused(false)
	if not tb.group_menu_open(Main.Toolbar.Action.WORLD):
		tb.activate(Main.Toolbar.Action.WORLD)
		await process_frame
	# The wheel over the overflowing panel scrolls it in 3D too (the
	# view consumes wheel input before Main's handler ever sees it).
	var wheel_dist_before: float = view._distance
	var wheel_scroll_before: int = world_scroll.scroll_vertical
	var wheel_panel_c: Vector2 = tb._group_panels[Main.Toolbar.Action.WORLD].get_global_rect().get_center()
	_mouse(MOUSE_BUTTON_WHEEL_DOWN, true, wheel_panel_c)
	await process_frame
	_check(world_scroll.scroll_vertical > wheel_scroll_before and view._distance == wheel_dist_before and tb.group_menu_open(Main.Toolbar.Action.WORLD), "Wheel over the overflowing panel scrolls it in 3D without zooming the camera")
	tb.scroll_menu_by(-100000.0)
	await process_frame
	# Escape with a toolbar button held in 3D cancels the press and
	# stays in 3D (the view must not switch to the map before Main
	# sees the key). The bottom bar is hidden in 3D, so the held
	# button is the new-world button; Undo is covered in 2D above.
	tb.close_menus()
	await process_frame
	var new_world_c3: Vector2 = tb._buttons[Main.Toolbar.Action.NEW_WORLD].get_global_rect().get_center()
	_mouse(MOUSE_BUTTON_LEFT, true, new_world_c3)
	_check(_world._ui_action == Main.Toolbar.Action.NEW_WORLD, "New-world button is held in 3D (precondition)")
	var escape_3d := InputEventKey.new()
	escape_3d.keycode = KEY_ESCAPE
	escape_3d.physical_keycode = KEY_ESCAPE
	escape_3d.pressed = true
	root.push_input(escape_3d, true)
	await process_frame
	_check(_world.in_3d() and _world._ui_action == Main.Toolbar.Action.NONE, "Escape with a held button in 3D cancels the press and stays in 3D")
	_mouse(MOUSE_BUTTON_LEFT, false, new_world_c3)
	await process_frame
	_check(not tb.group_menu_open(Main.Toolbar.Action.NEW_WORLD) and _world.in_3d(), "Releasing after Escape in 3D does not open the panel")
	tb.activate(Main.Toolbar.Action.WORLD)
	await process_frame
	await process_frame
	var scroll_before: int = world_scroll.scroll_vertical
	var panel_c: Vector2 = tb._group_panels[Main.Toolbar.Action.WORLD].get_global_rect().get_center()
	_touch(63, true, panel_c + Vector2(0, 80))
	for step in 6:
		_drag(63, panel_c + Vector2(0, 80 - 20.0 * (step + 1)), Vector2(0, -20))
	_touch(63, false, panel_c + Vector2(0, -40))
	await process_frame
	_check(world_scroll.scroll_vertical != scroll_before, "Touch drag scrolls the world menu at a short window in 3D (before=%d after=%d open=%s ui_action=%d panel=%s mode=%s)" % [scroll_before, world_scroll.scroll_vertical, tb.group_menu_open(Main.Toolbar.Action.WORLD), _world._ui_action, tb._group_panels[Main.Toolbar.Action.WORLD].get_global_rect(), view.mode])
	tb.close_menus()
	root.size = Vector2i(1280, 720)
	await process_frame
	await process_frame
	if view.mode != ViewMode.CAB:
		view.set_mode(ViewMode.CAB)
	_check_input_clean(view, "pointer stick checks")


## Deterministic stress: 260 mixed real-input actions (seed 314159) across
## 2D and 3D, menus, modals, picker, pause and interrupted gestures. Every
## tenth action the whole input state must be clean, and at the end real
## mouse and touch taps on the view switch, world menu, Environment button
## and cab picker must still change the UI.

func _vehicle_drive_checks(view: ViewMode) -> void:
	var picker = view._cab_picker
	var train = _world._trains[0]
	var head: int = train.cars[0].get_instance_id()
	var car = _world._cars[0]
	var bus = _world._cars[1]
	train.set_stopped(true)
	view.set_mode(ViewMode.CAB, head)
	var direction: float = train._dir
	var target: Vector2 = picker._drive.get_global_rect().get_center()
	_check(picker.has_drive() and picker._drive.icon_name == "play", "A parked train exposes the triangle action in its cab")
	_check(not picker._selector.get_global_rect().intersects(picker._drive.get_global_rect()) and not picker._drive.get_global_rect().intersects(view._look_reset.get_global_rect()), "Vehicle picture, drive button and forward view occupy separate targets")
	# Variant B single bottom row: pill halves and every driving /
	# camera button share one row; in the cab the selector owns the
	# pill's right half (the cab button keeps its chosen place
	# underneath and the selector routes first).
	var bird_r: Rect2 = view._bird_button.get_global_rect()
	var cab_r: Rect2 = view._cab_button.get_global_rect()
	var row_list: Array = [view._cab_picker._selector, picker._drive, view._turn_button, view._slower_button, view._faster_button, view._auto_button, view._chase_button, view._look_reset]
	var row_ok := is_equal_approx(bird_r.position.y, cab_r.position.y) and is_equal_approx(cab_r.position.y, picker._selector.get_global_rect().position.y)
	for b in row_list:
		if b.visible:
			row_ok = row_ok and is_equal_approx(b.get_global_rect().get_center().y, bird_r.get_center().y) and b.get_global_rect().position.x >= 0.0 and b.get_global_rect().end.x <= root.get_visible_rect().size.x
	for i in row_list.size():
		for j in range(i + 1, row_list.size()):
			if row_list[i].visible and row_list[j].visible and row_list[i].get_global_rect().intersects(row_list[j].get_global_rect()):
				row_ok = false
	_check(row_ok and not bird_r.intersects(cab_r) and cab_r.intersects(picker._selector.get_global_rect()), "Single bottom row: pill, drive and controls share one row without overlap (bird %s, cab %s)" % [str(bird_r), str(cab_r)])
	var pill_gap := Vector2((bird_r.end.x + picker._selector.get_global_rect().position.x) * 0.5, bird_r.get_center().y)
	_check(view._blocked(pill_gap), "A tap in the gap inside the pill capsule is blocked from the 3D camera")
	_check(is_equal_approx(view._look_reset.modulate.a, 0.55), "Reset-look button is dimmed while looking straight ahead")
	view._turn(Vector2(120, 0))
	_check(is_equal_approx(view._look_reset.modulate.a, 1.0), "Reset-look button lights up after looking sideways")
	view.reset_look()
	_check(is_equal_approx(view._look_reset.modulate.a, 0.55), "Reset-look button dims again after resetting the look")
	# Narrow phone width: the whole row scales down together.
	var wide_size := root.size
	root.size = Vector2i(480, 800)
	await process_frame
	await process_frame
	view._resize()
	var narrow_ok := true
	var narrow_list: Array = [view._bird_button, view._cab_picker._selector, picker._drive, view._turn_button, view._slower_button, view._faster_button, view._auto_button, view._chase_button, view._look_reset]
	var logical_bounds := root.get_visible_rect().size
	for b in narrow_list:
		if b.visible and (b.get_global_rect().position.x < 0.0 or b.get_global_rect().end.x > logical_bounds.x or b.get_global_rect().end.y > logical_bounds.y):
			narrow_ok = false
	for i in narrow_list.size():
		for j in range(i + 1, narrow_list.size()):
			if narrow_list[i].visible and narrow_list[j].visible and narrow_list[i].get_global_rect().intersects(narrow_list[j].get_global_rect()):
				narrow_ok = false
	_check(narrow_ok, "Single bottom row fits a 480x800 phone width without overlap or clipping")
	root.size = wide_size
	await process_frame
	await process_frame
	view._resize()
	# Very narrow 360 logical px phone, full train controls: the
	# bar wraps into two compact rows; every visible control must
	# fit on screen with zero overlaps.
	root.size = Vector2i(360, 640)
	await process_frame
	await process_frame
	view._resize()
	var tiny_bounds := root.get_visible_rect().size
	var tiny_ok := true
	var tiny_list: Array = [view._bird_button, view._cab_picker._selector, picker._drive, view._turn_button, view._slower_button, view._faster_button, view._auto_button, view._chase_button, view._look_reset]
	for b in tiny_list:
		if b.visible and (b.get_global_rect().position.x < 0.0 or b.get_global_rect().end.x > tiny_bounds.x or b.get_global_rect().position.y < 0.0 or b.get_global_rect().end.y > tiny_bounds.y):
			tiny_ok = false
	for i in tiny_list.size():
		for j in range(i + 1, tiny_list.size()):
			if tiny_list[i].visible and tiny_list[j].visible and tiny_list[i].size.x > 0.0 and tiny_list[i].get_global_rect().intersects(tiny_list[j].get_global_rect()):
				tiny_ok = false
	_check(tiny_ok, "Wrapped bottom bar fits a 360x640 phone width with full train controls, no clipping or overlap (bounds %s)" % str(tiny_bounds))
	_check(picker._drive.visible and view._turn_button.visible and view._slower_button.visible and view._faster_button.visible and view._auto_button.visible and view._chase_button.visible and view._look_reset.visible, "All full train controls are visible on the wrapped 360 bar")
	var upper_y: float = picker._drive.get_global_rect().get_center().y
	var lower_y: float = view._bird_button.get_global_rect().get_center().y
	_check(upper_y + 10.0 < lower_y and view._turn_button.get_global_rect().get_center().y + 10.0 < view._chase_button.get_global_rect().get_center().y, "360 bar wraps driving controls cleanly above pill and camera row (upper %.1f, lower %.1f)" % [upper_y, lower_y])
	picker.open()
	await process_frame
	_check(picker.opened and not picker._panel.get_global_rect().intersects(picker._drive.get_global_rect()), "Picker shelf sits above the wrapped upper row, clear of _drive (panel %s, drive %s)" % [str(picker._panel.get_global_rect()), str(picker._drive.get_global_rect())])
	var stopped_before_picker_tap: bool = train.stopped
	_tap(picker._panel.get_global_rect().position + Vector2(40, 24))
	_check(train.stopped == stopped_before_picker_tap, "Tap inside the open picker does not start/stop the train via a stray drive hit")
	# Also verify open-panel hit priority directly even if _drive overlaps _panel.
	var saved_drive_pos: Vector2 = picker._drive.position
	picker._drive.position = picker._close.get_global_rect().position
	_check(picker._button_at(picker._close.get_global_rect().get_center()) == picker._close, "Open picker panel wins hit-test priority over _drive even on overlap")
	picker._drive.position = saved_drive_pos
	picker.close()
	root.size = wide_size
	await process_frame
	await process_frame
	view._resize()
	_touch(12, true, target)
	_touch(12, false, target)
	_check(not train.stopped and train._dir == direction and picker._drive.icon_name == "stop", "Touch starts the selected train in its existing direction and exposes the square")
	var before_head: float = train._head
	train._process(0.2)
	_check(not is_equal_approx(train._head, before_head), "The started train really moves in the shared simulation")
	_tap(target)
	before_head = train._head
	train._process(0.2)
	_check(train.stopped and is_equal_approx(train._head, before_head) and _world.world_state.read_train(train.get_instance_id()).stopped, "The square stops the train in the shared state without stopping the world")
	view.set_mode(ViewMode.LANDSCAPE)
	_tap(picker._drive.get_global_rect().get_center())
	_check(not train.stopped and view.mode == ViewMode.LANDSCAPE, "The same drive control works in the overview without entering a cab")
	for vehicle in [car, bus]:
		var id: int = vehicle.get_instance_id()
		vehicle.stopped = true
		view.set_mode(ViewMode.CAB, id)
		_touch(13, true, picker._drive.get_global_rect().get_center())
		_touch(13, false, picker._drive.get_global_rect().get_center())
		_check(not vehicle.stopped and picker._drive.icon_name == "stop" and view.subject_id == id, "The triangle starts the selected %s" % vehicle.kind)
		_tap(picker._drive.get_global_rect().get_center())
		_check(vehicle.stopped and not train.stopped and not _world.simulation_paused, "The square parks only the selected %s" % vehicle.kind)
	bus.stopped = false
	bus.dwell_remaining = 3.0
	view._process(0)
	_check(picker._drive.icon_name == "play", "A bus waiting at its stop offers departure")
	_tap(picker._drive.get_global_rect().get_center())
	_check(not bus.stopped and bus.dwell_remaining == 0 and bus.waiting_stop == null, "Bus departure uses the shared command and clears its station wait")
	# A car held at a junction lights its brake lamps and the blinker of its turn;
	# lamps of every vehicle share the same two materials and only change visibility.
	for vehicle in [car, bus]:
		vehicle.stopped = false
		vehicle.junction_held = true
		vehicle.signal_side = -1 if vehicle == car else 1
	_world._traffic._sim_time = 0.0
	view.view.sync()
	var car_lamps: Node3D = view.view.models[car.get_instance_id()].get_meta("lamps")
	var bus_lamps: Node3D = view.view.models[bus.get_instance_id()].get_meta("lamps")
	var lit := func(lamps: Node3D): return lamps.get_children().map(func(group): return group.visible)
	var shared: bool = car_lamps.get_child(0).get_child(0).material_override == bus_lamps.get_child(0).get_child(0).material_override and car_lamps.get_child(1).get_child(0).material_override == bus_lamps.get_child(2).get_child(0).material_override
	_check(lit.call(car_lamps) == [true, true, false] and lit.call(bus_lamps) == [true, false, true] and shared, "Waiting at a junction lights the brake lamps and the blinker of the turn, from shared materials")
	_world._traffic._sim_time = car.BLINK_PERIOD * 0.8
	view.view.sync()
	_check(lit.call(car_lamps) == [true, false, false], "The blinker blinks while the brake lamps stay lit")
	for vehicle in [car, bus]:
		vehicle.junction_held = false
		vehicle.signal_side = 0
	view.view.sync()
	_check(lit.call(car_lamps) == [car.braking(), false, false] and lit.call(bus_lamps) == [bus.braking(), false, false], "Lamps go out when the car no longer waits at the junction")
	car.stopped = false
	car.waiting = true
	car.speed = 0
	view.set_mode(ViewMode.CAB, car.get_instance_id())
	_check(picker._drive.icon_name == "stop", "A car blocked by traffic still offers a manual stop, not forced departure")
	_tap(picker._drive.get_global_rect().get_center())
	_check(car.stopped and car.waiting, "Manual stop does not clear traffic's waiting decision")
	car.waiting = false
	# Snapshot the requested action, not a toggle of the state at release time.
	target = picker._drive.get_global_rect().get_center()
	_touch(14, true, target)
	car.stopped = false
	view._process(0)
	_touch(14, false, target)
	_check(not car.stopped, "A captured departure never becomes a stop when state changes under the finger")
	car.stopped = true
	view._process(0)
	var look: float = view._look_yaw
	_touch(14, true, target)
	_drag(14, target + Vector2(30, 0), Vector2(30, 0))
	_touch(14, false, target + Vector2(30, 0))
	_check(car.stopped and view._look_yaw == look, "Dragging away cancels the drive action without steering behind the button")
	_touch(14, true, target)
	_touch(15, true, Vector2(10, 220))
	_touch(15, false, Vector2(10, 220))
	_touch(14, false, target)
	_check(car.stopped, "A second finger anywhere cancels a held drive action")
	_world.set_simulation_paused(true)
	_touch(14, true, target)
	_touch(14, false, target)
	_check(not _world.simulation_paused and car.stopped, "The first paused touch only resumes the game, never the vehicle")
	bus.stopped = true
	_touch(14, true, target)
	view.set_mode(ViewMode.CAB, bus.get_instance_id())
	_touch(14, false, picker._drive.get_global_rect().get_center())
	_check(car.stopped and bus.stopped, "Changing the selected cab cancels the old vehicle's held action")
	view.set_mode(ViewMode.CAB, car.get_instance_id())
	target = picker._drive.get_global_rect().get_center()
	_touch(14, true, target)
	_world._cars.erase(car)
	_touch(14, false, target)
	_check(car.stopped and not picker.has_drive(), "A removed vehicle cannot receive a stale drive request")
	_world._cars.insert(0, car)
	train.set_stopped(false)
	view.set_mode(ViewMode.CAB, head)
	await process_frame

func _lamp_lod_checks() -> void:
	var car = _world._cars[0]
	var bus = _world._cars[1]
	var lod_view := WorldView.new()
	lod_view.model_lod_enabled = true
	_world.add_child(lod_view)
	await lod_view.rebuild(_world.world_state)
	var kept := [car.stopped, bus.stopped]
	for vehicle in [car, bus]:
		vehicle.stopped = false
		vehicle.junction_held = true
		vehicle.signal_side = -1 if vehicle == car else 1
	_world._traffic._sim_time = 0.0
	lod_view.sync()
	var placed := true
	var lit := true
	var levels := true
	for vehicle in [car, bus]:
		var model: Node3D = lod_view.models[vehicle.get_instance_id()]
		var lamps: Node3D = model.get_meta("lamps")
		var part: MeshInstance3D = model.get_child(0)
		for lod in 3:
			lod_view.camera.position = model.position + Vector3(0, 0.6, ([2.5, 7.0, 60.0] if vehicle == bus else [2.0, 4.5, 40.0])[lod])
			lod_view.camera.look_at(model.position + Vector3(0, 0.2, 0))
			lod_view.model_lod.update(720, true)
			levels = levels and model.get_meta("lod_level") == lod
			var body: AABB = part.transform * part.mesh.get_aabb()
			for lamp in lamps.get_child(0).get_children():
				var size: Vector3 = lamp.mesh.size
				placed = placed and absf(lamp.position.x - body.position.x) < 0.04 and absf(lamp.position.z) + size.z * 0.5 <= body.end.z + 0.01 and absf(lamp.position.z) > size.z * 0.5 and lamp.position.y > body.position.y and lamp.position.y < body.end.y
			var side: Node3D = lamps.get_child(1 if vehicle == car else 2)
			for lamp in side.get_children():
				placed = placed and absf(absf(lamp.position.x) - body.end.x) < 0.06 and absf(absf(lamp.position.z) - body.end.z) < 0.08 and signf(lamp.position.z) == (-1.0 if vehicle == car else 1.0)
			lit = lit and lamps.get_children().map(func(group): return group.visible) == ([true, true, false] if vehicle == car else [true, false, true])
	_check(model_lod_ok(lod_view, [car, bus]) and levels, "Cars and buses use the shared LOD models, checked at levels 0, 1 and 2")
	_check(placed, "On the LOD models the brake lamps sit at the rear corners and the blinkers on the turning side, at every level")
	_check(lit, "The lamps of the LOD models stay lit while the level changes")
	lod_view.set_cab_subject(car.get_instance_id())
	var hidden: bool = (lod_view.models[car.get_instance_id()].get_meta("lamps").get_child(0).get_children() + lod_view.models[car.get_instance_id()].get_meta("lamps").get_child(1).get_children()).all(func(lamp): return lamp.layers == 2)
	var others: bool = lod_view.models[bus.get_instance_id()].get_meta("lamps").get_child(0).get_children().all(func(lamp): return lamp.layers == 1)
	lod_view.set_cab_subject(0)
	_check(hidden and others, "The lamps hide with the model from its own cab, other vehicles keep theirs")
	for i in 2:
		[car, bus][i].junction_held = false
		[car, bus][i].signal_side = 0
		[car, bus][i].stopped = kept[i]
	lod_view.queue_free()
	await process_frame

## Cab -> Planetarium -> atlas telescope -> cab: one Back from the atlas
## detail returns to the sky/atlas, and leaving the Planetarium restores
## the cab camera, FOV and HUD (Celestial Atlas package E).
func _celestial_cab_round_trip(view: ViewMode) -> void:
	var ex = view._explorer
	_check(ex != null, "SkyExplorer exists for the cab round trip")
	if ex == null:
		return
	_check(view.mode == ViewMode.CAB, "Cab round trip starts in the cab")
	# Deterministic winter night with Saturn up (the hand-over needs it);
	# the sky state is restored at the end.
	var saved_sky: Dictionary = _world.sky_state.to_dict()
	var saved_auto: bool = _world._day_auto
	var saved_weather: String = _world._weather
	var saved_phase: String = _world.world_state.day_phase
	var saved_clock_mode: String = _world.sky_state.time.clock_mode
	var state = _world.sky_state
	state.sky_mode = "astronomical"
	state.planets_enabled = true
	state.latitude_deg = 49.0
	state.longitude_deg = 16.0
	state.set_custom_datetime(2026, 1, 15, 20, 0, 0.0, 60)
	# The fixture clock is manual-anchored (its JD wins over custom mode);
	# switch to auto and drop the freeze so the guide resolves at the
	# custom moment above.
	state.time.clock_mode = "auto"
	state.time.drop_frozen()
	# Auto day clock: with manual day the fixture clock anchors the JD to
	# the game phase and the custom moment above would be ignored.
	_world._day_auto = true
	_world.world_state.set_day_phase("night")
	_world._weather = "clear"
	_world._day_events_key = ""
	_world._apply_environment()
	if view.view != null and view.view.astronomical_sky != null:
		view.view.astronomical_sky.snap_to(_world.world_state)
	var cab_fov: float = view.view.camera.fov
	var cab_origin: Vector3 = view.view.camera.global_transform.origin
	_check(ex.enter(), "Planetarium enters from the cab")
	for _i in 3:
		await process_frame
	if view.view != null and view.view.astronomical_sky != null:
		view.view.astronomical_sky.snap_to(_world.world_state)
		ex.guide().refresh(view.view.astronomical_sky, true, true)
	if not view._atlas_open():
		view._atlas_panel.open()
	ex.select_target("planet:saturn", false)
	_check(ex.open_telescope_for_atlas("planet:saturn") and ex.telescope().detail_active,
		"Atlas Saturn detail opens from the cab round trip")
	ex.handle_go_back()
	_check(view._atlas_open() and not ex._telescope_on(),
		"One Back from the atlas detail returns to the sky/atlas (cab trip)")
	ex.exit(true)
	_world.sky_state.from_dict(saved_sky)
	_world.sky_state.time.clock_mode = saved_clock_mode
	_world.sky_state.time.drop_frozen()
	_world._day_auto = saved_auto
	_world._weather = saved_weather
	_world._day_events_key = ""
	_world.world_state.set_day_phase(saved_phase)
	_world._apply_environment()
	_check(not ex.active and view.mode == ViewMode.CAB and not view._atlas_open()
		and absf(view.view.camera.fov - cab_fov) < 0.05
		and view.view.camera.global_transform.origin.distance_to(cab_origin) < 0.25
		and _world._toolbar.visible,
		"Cab round trip restores camera, FOV and HUD")


func _cab_picker_checks(view: ViewMode) -> void:
	var picker = view._cab_picker
	var head: int = _world._trains[0].cars[0].get_instance_id()
	# Fresh-entry landscape (no subject chosen yet): the pill's cab
	# portrait must already show the default follow target a tap
	# on the cab button would enter.
	view.set_mode(ViewMode.LANDSCAPE)
	view.subject_id = 0
	view.figure_move.clear()
	view._refresh_cab_picker()
	var fresh_expected: int = _world.cab_subject_id()
	_check(fresh_expected != 0 and view._landscape_cab_target_id() == fresh_expected
		and view._cab_button.icon_name.is_empty()
		and picker._buttons.has(fresh_expected)
		and view._cab_button.vehicle_kind == picker._buttons[fresh_expected].vehicle_kind
		and view._cab_button.vehicle_color == picker._buttons[fresh_expected].vehicle_color,
		"Fresh 3D entry: pill cab portrait shows the default train/vehicle target (subject_id == 0)")
	view.set_mode(ViewMode.CAB, head)
	var car = _world._cars[0]
	var bus = _world._cars[1]
	var car_id: int = car.get_instance_id()
	var bus_id: int = bus.get_instance_id()
	_touch(4, true, picker._selector.get_global_rect().get_center())
	_touch(4, false, picker._selector.get_global_rect().get_center())
	await process_frame
	await process_frame
	_check(picker.opened and view.subject_id == head and not _world.simulation_paused, "A touch opens vehicle pictures directly in the cab without pausing traffic")
	var figures: Array = _world.world_state.read_payloads().filter(func(pose): return pose.kind != "crate" and not pose.kind in ["car", "bus", "locomotive", "wagon", "boat"])
	var figure_ok := false
	if not figures.is_empty():
		var figure = figures[0]
		figure_ok = picker._buttons.has(figure.id) and picker._buttons[figure.id].vehicle_kind == figure.kind and picker._buttons[figure.id].is_figure and picker._buttons[figure.id].tooltip_text == "Postavička"
	_check(figure_ok and picker._buttons.size() == 3 + figures.size() and picker._buttons[car_id].vehicle_color == car.color and picker._buttons[bus_id].vehicle_kind == "bus" and picker._buttons[head].chosen, "Picker shows real colours, vehicle types, the current cab and figures, excluding wagons")
	var buttons: Array = picker._buttons.values().map(func(button): return button.get_instance_id())
	_world._traffic.step(0.25)
	view._process(0.3)
	_check(picker._buttons.values().map(func(button): return button.get_instance_id()) == buttons, "Driving refreshes neither the picture buttons nor their stable order")
	var snapshot := Main.WorldStore.capture(_world)
	var point: Vector2 = picker._buttons[car_id].get_global_rect().get_center()
	_touch(4, true, point)
	_touch(4, false, point)
	_check(view.mode == ViewMode.CAB and view.subject_id == car_id and not picker.opened and picker._selector.vehicle_color == car.color, "A picture switches directly from the locomotive to that car")
	_check(Main.WorldStore.capture(_world) == snapshot, "Choosing a cab changes neither traffic nor the saved world")
	_tap(picker._selector.get_global_rect().get_center())
	await process_frame
	await process_frame
	_tap(picker._buttons[bus_id].get_global_rect().get_center())
	_check(view.subject_id == bus_id and not picker.opened and view._subject_kind == "bus", "Mouse selection switches directly from a car to the bus")
	_tap(picker._selector.get_global_rect().get_center())
	var look: float = view._look_yaw
	_touch(5, true, Vector2(8, 220))
	_touch(5, false, Vector2(8, 220))
	_check(not picker.opened and view.subject_id == bus_id and view._look_yaw == look, "Outside dismissal never turns the camera or changes vehicles")
	_tap(picker._selector.get_global_rect().get_center())
	var escape := InputEventKey.new()
	escape.pressed = true
	escape.keycode = KEY_ESCAPE
	escape.physical_keycode = KEY_ESCAPE
	root.push_input(escape, true)
	_check(not picker.opened and view.mode == ViewMode.CAB, "Escape closes the picker before leaving 3D")
	_tap(picker._selector.get_global_rect().get_center())
	_tap(_world._toolbar._pause.get_global_rect().get_center())
	_check(_world.simulation_paused and not picker.opened, "The game pause button still acts on the first click while the picker is open")
	_touch(5, true, picker._selector.get_global_rect().get_center())
	_touch(5, false, picker._selector.get_global_rect().get_center())
	_check(not _world.simulation_paused and not picker.opened, "The first touch on a paused picker button only resumes play")
	_touch(8, true, picker._selector.get_global_rect().get_center())
	view._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_check(picker._pointer == -2 and view._touches.is_empty(), "Losing focus cancels a held selector even before the popover opens")
	_touch(8, true, picker._selector.get_global_rect().get_center())
	_touch(8, false, picker._selector.get_global_rect().get_center())
	_check(picker.opened, "The selector accepts a fresh touch after focus loss")
	picker.close()
	# The stale button may emit before the next membership refresh.
	_tap(picker._selector.get_global_rect().get_center())
	_world._cars.erase(car)
	car.queue_free()
	picker._choose(car_id)
	_check(view.subject_id == bus_id and picker.opened and not picker._buttons.has(car_id), "A removed vehicle cannot be entered through a stale choice")
	picker.close()
	# Exercise a full road fleet without constructing extra simulation vehicles.
	var fleet: Array = []
	for i in 31:
		var pose := Main.WorldState.VehiclePose.new()
		pose.id = 1000 + i
		pose.kind = "car"
		pose.color = Color.from_hsv(float(i) / 31, 0.5, 0.8)
		fleet.append(pose)
	for pose in _world.world_state.read_vehicles():
		if pose.kind in ["bus", "locomotive"]: fleet.append(pose)
	view.set_process(false)
	picker.sync(fleet, bus_id, false)
	picker.open()
	await process_frame
	await process_frame
	picker._scroll.scroll_vertical = 0
	await process_frame
	var first: Vector2 = picker._buttons[1000].get_global_rect().get_center()
	_touch(6, true, first)
	_drag(6, first - Vector2(0, 100), Vector2(0, -100))
	_touch(6, false, first - Vector2(0, 100))
	_check(picker.opened and picker._scroll.scroll_vertical > 0 and view.subject_id == bus_id and view._touches.is_empty(), "Dragging the fleet scrolls its pictures without choosing a cab or steering behind it")
	picker.layout(Vector2(320, 360), Rect2(46, 292, 96, 48), 1)
	await process_frame
	await process_frame
	_check(Rect2(0, 0, 320, 360).encloses(picker._panel.get_global_rect()) and picker._grid.columns == 2, "A full fleet remains inside a narrow screen with scrolling rows")
	picker.close()
	view.set_process(true)
	view.set_mode(ViewMode.CAB, head)
	view.view.sync()

func _chase_and_turn_checks(view: ViewMode) -> void:
	var train = _world._trains[0]
	var id: int = train.cars[0].get_instance_id()
	view.set_mode(ViewMode.CAB, id)
	await process_frame
	await process_frame
	_check(view._chase_button.is_visible_in_tree() and view._turn_button.is_visible_in_tree() and not view._turn_button.get_global_rect().intersects(view._chase_button.get_global_rect()) and not view._chase_button.get_global_rect().intersects(view._look_reset.get_global_rect()), "Cab bar shows separate turn, camera and look-reset buttons")
	_check(not _world.chase_camera and view._chase_button.icon_name == "view_chase", "The camera button first leads behind the vehicle")
	_tap(view._chase_button.get_global_rect().get_center())
	view._process(0.3)
	var frame: Transform3D = view.view.pose_frame(view.current_vehicle())
	_check(_world.chase_camera and view._chase_button.icon_name == "view_cab" and view.view.camera.position.distance_to(frame.origin) > 2.0, "Third person puts the camera behind the vehicle")
	_check(view.view.models.has(id) and view.view.models[id].get_children().all(func(part): return not part is VisualInstance3D or part.layers == 1), "The own vehicle is visible from behind")
	_chase_bridge_checks(view)
	var direction: float = train._dir
	_tap(view._turn_button.get_global_rect().get_center())
	_check(train._dir == -direction and train._speed == 0.0, "The turn button reverses the train")
	_tap(view._chase_button.get_global_rect().get_center())
	view._process(0.3)
	_check(not _world.chase_camera and view.view.camera.position.distance_to(view.view.pose_frame(view.current_vehicle()).origin) < 2.0, "The camera button returns to the cab")

func _chase_bridge_checks(view: ViewMode) -> void:
	var train = _world._trains[0]
	var motion: Dictionary = train.capture_motion()
	var infrastructure = view.view.infrastructure
	var saved_spans: Dictionary = infrastructure.rail_spans
	var saved_profiles: Dictionary = infrastructure._profiles
	var track_id: int = train.track.get_instance_id()
	var length: float = train.track.length()
	# Use the real rail envelope and moving-vehicle poses, without changing the
	# saved world or rebuilding the presentation just to exercise the camera.
	infrastructure.rail_spans = saved_spans.duplicate()
	infrastructure.rail_spans[track_id] = [{"center": length * 0.5, "half": length * 0.08, "height": infrastructure.RAIL_HEIGHT, "ramp": infrastructure.RAIL_RAMP}]
	infrastructure._profiles = saved_profiles.duplicate()
	infrastructure._profiles.erase([true, track_id])
	view.chase_turn_rate = 0.0  # Geometry is checked rigidly; smoothing has its own check below.
	var expected_position := Vector3.ZERO
	var expected_direction := Vector3.ZERO
	var slopes := Vector2i.ZERO
	for facing in [1.0, -1.0]:
		var stable := true
		for fraction in [0.05, 0.2, 0.35, 0.45, 0.5, 0.55, 0.65, 0.8, 0.95]:
			train.restore_parked(length * fraction, facing, facing, train._car_spacing)
			view._snap = fraction == 0.05
			view._update_camera(1.0 / 60)
			var frame: Transform3D = view.view.pose_frame(view.current_vehicle())
			var position: Vector3 = frame.affine_inverse() * view.view.camera.position
			var direction: Vector3 = frame.basis.inverse() * -view.view.camera.basis.z
			if fraction == 0.05 and facing == 1.0:
				expected_position = position
				expected_direction = direction
			stable = stable and position.distance_to(expected_position) < 0.005 and direction.dot(expected_direction) > 0.999
			if frame.basis.x.y > 0.01: slopes.x += 1
			if frame.basis.x.y < -0.01: slopes.y += 1
		_check(stable, "Chase camera keeps its locomotive-relative position and viewing direction across both bridge ramps, facing " + str(facing))
	_check(slopes.x > 0 and slopes.y > 0 and expected_position.x < -2.0 and expected_position.y > 2.5 and expected_direction.x > 0.9, "Bridge camera fixture covers climbing and descending, looking ahead with clearance above following wagons")
	view._look_yaw = 0.6
	view._look_pitch = 0.25
	var orbit_stable := true
	for fraction in [0.05, 0.35, 0.65]:
		train.restore_parked(length * fraction, 1, 1, train._car_spacing)
		view._update_camera(1.0 / 60)
		var frame: Transform3D = view.view.pose_frame(view.current_vehicle())
		var position: Vector3 = frame.affine_inverse() * view.view.camera.position
		var direction: Vector3 = frame.basis.inverse() * -view.view.camera.basis.z
		if fraction == 0.05:
			expected_position = position
			expected_direction = direction
		orbit_stable = orbit_stable and position.distance_to(expected_position) < 0.005 and direction.dot(expected_direction) > 0.999
	_check(orbit_stable and view._look_yaw == 0.6 and view._look_pitch == 0.25, "Looking around remains relative to the locomotive while crossing bridge ramps")
	view._look_yaw = 0.0
	view._look_pitch = 0.0
	# Smoothing: after the vehicle's heading jumps, the view swings round over several frames.
	view.chase_turn_rate = 3.0
	train.restore_parked(length * 0.05, 1, 1, train._car_spacing)
	view._snap = true
	view._update_camera(1.0 / 60)
	var before: Vector3 = -view.view.camera.basis.z
	train.restore_parked(length * 0.05, -1, -1, train._car_spacing)
	view._update_camera(1.0 / 60)
	var first: Vector3 = -view.view.camera.basis.z
	for i in 120: view._update_camera(1.0 / 60)
	var settled: Vector3 = -view.view.camera.basis.z
	var turned: Vector3 = view.view.pose_frame(view.current_vehicle()).basis.x
	_check(first.dot(before) > 0.9 and settled.dot(before) < 0.0 and settled.dot(turned) > 0.9, "The chase camera swings round gradually after the vehicle turns, then settles behind it")
	infrastructure.rail_spans = saved_spans
	infrastructure._profiles = saved_profiles
	train.restore_motion(motion)
	view._snap = true
	view.reset_look()


## Render-only path for the figure camera: three real pictures into a temp folder.
## Windowed captures of the 3D Environment popover: bird's-eye and cab,
## open in Night and in Day, at the `--sky-shot-size=WxH` size. Files land
## next to the base name as `<base>-landscape-night.png` and siblings.

func _figure_camera_checks(view: ViewMode) -> void:
	var world = _world
	world.set_simulation_paused(false)
	view.set_mode(ViewMode.LANDSCAPE)
	world.set_chase_camera(false)

	# Three figures: a standing person, a cat and a passenger riding the bus.
	var walker := Main.Cargo.new()
	walker.character_kind = "person"
	walker.person_color = Color("648fc0")
	world._cargo_layer.add_child(walker)
	world._cargo.append(walker)
	walker.position = Vector2(760, 700)
	walker.set_wish("house")
	var cat := Main.Cargo.new()
	cat.character_kind = "cat"
	world._cargo_layer.add_child(cat)
	world._cargo.append(cat)
	cat.position = Vector2(700, 700)
	var bus = world._cars.filter(func(car): return car.kind == "bus")[0]
	bus.stopped = true
	var seat = bus.seats.filter(func(candidate): return candidate.load_item == null)[0]
	var rider := Main.Cargo.new()
	rider.character_kind = "person"
	rider.person_color = Color("c06464")
	world._cargo_layer.add_child(rider)
	rider.place(seat, Vector2.ZERO, false)
	seat.load_item = rider
	world._cargo.append(rider)
	var wagon = null
	for car in world._trains[0].cars:
		if car.load_item == null: wagon = car
	_check(wagon != null, "The fixture has an empty wagon for a riding figure")
	if wagon == null:
		wagon = world._trains[0].cars[-1]
	var train_rider := Main.Cargo.new()
	train_rider.character_kind = "rabbit"
	world._cargo_layer.add_child(train_rider)
	train_rider.place(wagon, Vector2.ZERO, false)
	wagon.load_item = train_rider
	world._cargo.append(train_rider)
	view.view.sync()
	view._refresh_cab_picker()
	var walker_id := walker.get_instance_id()
	var cat_id := cat.get_instance_id()
	var rider_id := rider.get_instance_id()
	var train_rider_id := train_rider.get_instance_id()

	# The picker lists figures after vehicles and boats, with a portrait and the current preview.
	var order: Array = view._cab_picker._buttons.keys()
	var last_vehicle := -1
	var first_figure := order.size()
	for i in order.size():
		var kind: String = view._cab_picker._buttons[order[i]].vehicle_kind
		if kind in ViewMode.VEHICLE_KINDS: last_vehicle = i
		elif first_figure == order.size(): first_figure = i
	var picker_ok: bool = view._cab_picker._buttons.has(walker_id) and view._cab_picker._buttons.has(cat_id) and view._cab_picker._buttons.has(rider_id)
	picker_ok = picker_ok and view._cab_picker._buttons[walker_id].is_figure and view._cab_picker._buttons[walker_id].tooltip_text == "Postavička"
	picker_ok = picker_ok and view._cab_picker._buttons[cat_id].is_figure and view._cab_picker._buttons[cat_id].tooltip_text == "Kočka"
	picker_ok = picker_ok and view._cab_picker._buttons[rider_id].is_figure
	_check(picker_ok and first_figure > last_vehicle and view._cab_picker._buttons[walker_id].vehicle_color == walker.person_color, "Picker offers standing and riding figures after the vehicles, with portraits and names")
	view._select_cab(walker_id)
	_check(view.mode == ViewMode.CAB and view.subject_id == walker_id and view._cab_picker._selector.vehicle_kind == "person" and view._cab_picker._selector.is_figure, "The chosen figure is previewed as its portrait")
	view.set_mode(ViewMode.CAB, _world._trains[0].cars[0].get_instance_id())
	view.set_mode(ViewMode.LANDSCAPE)
	# With the train as the current subject, picking a figure in
	# the landscape makes it the exact cab target (the tap-path
	# portrait asserts below cover the refresh-on-pick behaviour).
	view.figure_move.select(walker_id)
	_check(view._landscape_cab_target_id() == walker_id, "The picked figure is the resolved landscape cab target over the train subject")
	view._cab_button.pressed.emit()
	_check(view.mode == ViewMode.CAB and view.subject_id == walker_id and view.figure_move.selected == 0, "The bottom button follows the figure picked in the landscape")
	view.set_mode(ViewMode.CAB, _world._trains[0].cars[0].get_instance_id())
	view.set_mode(ViewMode.LANDSCAPE)

	# A tap on the figure still picks it for moving; the same selection opens its camera.
	view._focus = ViewMode.View.point(walker.position)
	view._distance = 8.0
	view._yaw = 0.0
	view._snap = true
	view._update_camera(0)
	view.view.sync()
	var model: Node3D = view.view.payloads.get(walker_id)
	var at: Vector2 = view.view.camera.unproject_position(model.global_position + Vector3(0, 0.3, 0))
	view._pick_cab(view.container.position + at * view.container.scale)
	_check(view.mode == ViewMode.LANDSCAPE and view.figure_move.selected == walker_id, "A tap in the landscape still picks the figure for moving")
	_check(view._cab_button.vehicle_kind == "person" and view._cab_button.is_figure, "Pill portrait switches to the tapped figure on the pick path (no manual refresh)")
	view._cab_button.pressed.emit()
	_check(view.mode == ViewMode.CAB and view.subject_id == walker_id, "The picked figure can then be followed from the bottom button")
	# Clearing the pick through a real empty-sky tap switches the
	# pill portrait back to the world cab target (the train).
	view.set_mode(ViewMode.LANDSCAPE)
	view._focus = ViewMode.View.point(walker.position)
	view._distance = 8.0
	view._yaw = 0.0
	view._snap = true
	view._update_camera(0)
	view.view.sync()
	var at2: Vector2 = view.view.camera.unproject_position(model.global_position + Vector3(0, 0.3, 0))
	view._pick_cab(view.container.position + at2 * view.container.scale)
	_check(view.figure_move.selected == walker_id and view._cab_button.vehicle_kind == "person", "Re-picking the figure on the tap path shows its portrait again")
	view._pick_cab(Vector2(10, 220))
	_check(view.figure_move.selected == 0 and view._cab_button.vehicle_kind == "locomotive" and not view._cab_button.is_figure, "Clearing the picked figure restores the train portrait in the pill")

	# Third person: close and low behind the figure, looking at it, with smooth look-around.
	world.set_chase_camera(true)
	view.set_mode(ViewMode.CAB, walker_id)
	view._snap = true
	view._update_camera(0, view.view.pose_for(walker_id))
	var pose = view.view.pose_for(walker_id)
	var frame: Transform3D = view.view.figure_frame(pose)
	var camera_position: Vector3 = view.view.camera.position
	var behind: Vector3 = camera_position - frame.origin
	_check(_finite_transform(view.view.camera.transform) and behind.y > 0.5 and behind.y < 1.0 and Vector3(behind.x, 0, behind.z).length() > 1.2 and Vector3(behind.x, 0, behind.z).length() < 1.7 and behind.dot(frame.basis.x) < -1.0, "Third person stands close, low and behind the figure")
	_check(view.view.camera.is_position_in_frustum(frame.origin + Vector3.UP * ViewMode.FIGURE_CHASE_AIM_HEIGHT), "The figure stays in the third-person picture")
	var look_yaw: float = view._look_yaw
	view._turn(Vector2(60, 0))
	_check(view._look_yaw != look_yaw and view.view.camera.position != camera_position, "Dragging behind a figure looks around it")
	view.reset_look()
	view._snap = true
	view._update_camera(0, view.view.pose_for(walker_id))
	_check(is_zero_approx(view._look_yaw) and is_zero_approx(view._look_pitch), "The look reset returns behind the figure")
	view._refresh_cab_picker()
	_check(view._chase_button.visible and view._look_reset.visible and not view._turn_button.visible and not view._slower_button.visible and not view._faster_button.visible and not view._auto_button.visible and not view._cab_picker.has_drive(), "A figure keeps the camera and look-reset buttons and hides the driving controls")
	_check(view._chase_button.tooltip_text == "Pohled postavičky", "The camera button leads from behind the figure to its eyes")

	# First person: eyes at the kind's height, own visuals and thought bubble hidden.
	world.set_chase_camera(false)
	view.set_mode(ViewMode.CAB, walker_id)
	view._snap = true
	view._update_camera(0, view.view.pose_for(walker_id))
	pose = view.view.pose_for(walker_id)
	frame = view.view.figure_frame(pose)
	var eye: Vector3 = frame.origin + Vector3.UP * 0.46
	_check(_finite_transform(view.view.camera.transform) and view.view.camera.position.distance_to(eye) < 0.001, "First person sits at a person's eye height")
	_check((-view.view.camera.basis.z).dot(frame.basis.x) > 0.99, "First person looks where the figure faces")
	var visuals: Array = view.view.payloads[walker_id].find_children("*", "VisualInstance3D", true, false)
	_check(not visuals.is_empty() and visuals.all(func(mesh): return mesh.layers == 2), "First person hides every part of the figure")
	var bubble: Sprite3D = null
	for mesh in visuals:
		if mesh.get_meta("wish_bubble", false): bubble = mesh
	_check(bubble != null and bubble.layers == 2 and view.view.payloads[cat_id].find_children("*", "VisualInstance3D", true, false).all(func(mesh): return mesh.layers == 1), "The thought bubble hides with the figure; other figures stay drawn")
	world.set_chase_camera(true)
	view._snap = true
	view._update_camera(0, view.view.pose_for(walker_id))
	_check(view.view.payloads[walker_id].find_children("*", "VisualInstance3D", true, false).all(func(mesh): return mesh.layers == 1) and bubble.layers == 1, "Third person shows the figure and its bubble again")

	# Kind-specific eyes and a standing figure with NAN heading never leak NAN.
	world.set_chase_camera(false)
	view.set_mode(ViewMode.CAB, cat_id)
	view._snap = true
	view._update_camera(0, view.view.pose_for(cat_id))
	# Every animal species uses the eye centre of its C model and hides its own body,
	# even after the camera LOD swaps the mesh.
	var eye_friends: Array = [cat]
	for kind in ["rabbit", "dog", "turtle", "deer"]:
		var friend := Main.Cargo.new()
		friend.character_kind = kind
		world._cargo_layer.add_child(friend)
		world._cargo.append(friend)
		friend.position = Vector2(640 + eye_friends.size() * 38, 760)
		eye_friends.append(friend)
	view.view.sync()
	for friend in eye_friends:
		var kind: String = friend.character_kind
		var friend_id: int = friend.get_instance_id()
		var friend_pose = view.view.pose_for(friend_id)
		view.set_mode(ViewMode.CAB, friend_id)
		view._snap = true
		view._update_camera(0, friend_pose)
		var friend_frame: Transform3D = view.view.figure_frame(friend_pose)
		var own: Node3D = view.view.payloads[friend_id]
		_check(view.view.camera.position.distance_to(_model_eye(own, kind)) < 0.001 and (-view.view.camera.basis.z).dot(friend_frame.basis.x) > 0.99,
			"%s camera looks forward from the painted eyes of its C model" % kind)
		if own.has_meta("character_kind"):
			view.view.model_lod.set_character_lod(own, 2)
			_check(own.find_children("*", "VisualInstance3D", true, false).all(func(mesh): return mesh.layers == 2),
				"%s hides its own LOD model from the eye camera" % kind)
			view.view.model_lod.set_character_lod(own, 0)
	view.set_mode(ViewMode.CAB, walker_id)
	world.set_chase_camera(false)
	pose = view.view.pose_for(walker_id)
	var nan_heading: bool = is_nan(pose.heading)
	view._snap = true
	view._update_camera(0, pose)
	_check(nan_heading and _finite_transform(view.view.camera.transform) and _finite_transform(view.view.figure_frame(pose)), "A standing figure without a walk heading keeps a finite camera")

	# The step hop animates only the model, never the camera.
	var still_frame: Transform3D = view.view.figure_frame(pose)
	view._snap = true
	view._update_camera(0, pose)
	var still_camera: Transform3D = view.view.camera.transform
	pose.hop = 0.16
	view._snap = true
	view._update_camera(0, pose)
	_check(view.view.figure_frame(pose).is_equal_approx(still_frame) and view.view.camera.transform.is_equal_approx(still_camera), "The tap hop never moves the first-person camera")
	world.set_chase_camera(true)
	view._snap = true
	view._update_camera(0, pose)
	var chase_camera: Transform3D = view.view.camera.transform
	pose.hop = 0.0
	view._snap = true
	view._update_camera(0, pose)
	_check(view.view.camera.transform.is_equal_approx(chase_camera), "The tap hop never shakes the third-person camera")

	# Walking keeps a finite heading and a steady camera; a turn swings smoothly.
	walker.walk_to(walker.position + Vector2(80, 0), 10.0)
	walker._walk_progress = 0.25
	walker._last_bob = Main.Cargo.WALK_BOB
	walker._walk_heading = 0.0
	view.view.sync()
	pose = view.view.pose_for(walker_id)
	view._snap = true
	view._update_camera(0, pose)
	_check(pose.moving and not is_nan(pose.heading) and pose.hop > 0.0 and _finite_transform(view.view.camera.transform), "A walking figure reports its heading and a finite camera")
	var walking_frame: Transform3D = view.view.figure_frame(pose)
	_check(walking_frame.origin.y == still_frame.origin.y, "The walking step does not lift the camera frame")
	view.chase_turn_rate = 3.0
	view._snap = true
	view._update_camera(1.0 / 60.0)
	var before: Vector3 = -view.view.camera.basis.z
	walker._walk_heading = PI * 0.8
	view.view.sync()
	view._update_camera(1.0 / 60.0)
	var first: Vector3 = -view.view.camera.basis.z
	for i in 120: view._update_camera(1.0 / 60.0)
	var settled: Vector3 = -view.view.camera.basis.z
	var turned: Vector3 = view.view.figure_frame(view.view.pose_for(walker_id)).basis.x
	_check(first.dot(before) > 0.9 and settled.dot(before) < 0.0 and settled.dot(turned) > 0.9, "The figure's chase camera swings round gradually, then settles behind it")
	walker.place(world._cargo_layer, walker.position, false)

	# Riding: the frame sits on the real seat and follows the vehicle.
	world.set_chase_camera(true)
	view.set_mode(ViewMode.CAB, rider_id)
	view._snap = true
	view._update_camera(0, view.view.pose_for(rider_id))
	var bus_frame: Transform3D = view.view.figure_frame(view.view.pose_for(rider_id))
	var bus_model: Node3D = view.view.models.get(bus.get_instance_id())
	var on_bus: Vector3 = bus_model.transform.affine_inverse() * bus_frame.origin
	_check(on_bus.y > 0.3 and on_bus.y < 0.5 and absf(on_bus.z) < 0.2, "A riding figure's camera frame sits on its bus seat")
	var bus_camera: Vector3 = view.view.camera.position
	var bus_origin: Vector3 = bus_frame.origin
	var bus_position: Vector2 = bus.position
	bus.position += Vector2(10, 0)
	view.view.sync()
	view._snap = true
	view._update_camera(0, view.view.pose_for(rider_id))
	_check(view.view.figure_frame(view.view.pose_for(rider_id)).origin.distance_to(bus_origin + Vector3(10 * ViewMode.View.SCALE, 0, 0)) < 0.01 and view.view.camera.position.distance_to(bus_camera + Vector3(10 * ViewMode.View.SCALE, 0, 0)) < 0.01, "The camera follows a figure riding a moving bus")
	bus.position = bus_position
	view.view.sync()
	world.set_chase_camera(false)
	view.set_mode(ViewMode.CAB, rider_id)
	var bus_visuals: Array = bus_model.find_children("*", "VisualInstance3D", true, false)
	_check(bus_visuals.all(func(mesh): return mesh.layers == 2) and view.view.payloads[rider_id].find_children("*", "VisualInstance3D", true, false).all(func(mesh): return mesh.layers == 2), "First person inside a bus hides the rider and the bus body")

	# A car seat uses the same frame with tighter cabin offsets and a lower seat.
	world.set_chase_camera(true)
	world._select_tool(Main.Toolbar.Action.CAR)
	# The bus drove here in real time, so it can still stand on the first place.
	var cars_before: int = world._cars.size()
	for x in [300, 500, 700]:
		if world._cars.size() == cars_before: world._place_car(Vector2(x, 633))
	_check(world._cars.size() == cars_before + 1, "Fixture: a car joins the bus on the road")
	var car = world._cars[-1]
	car.stopped = true
	var car_seat = car.seats[0]
	var car_rider := Main.Cargo.new()
	car_rider.character_kind = "person"
	world._cargo_layer.add_child(car_rider)
	car_rider.place(car_seat, Vector2.ZERO, false)
	car_seat.load_item = car_rider
	world._cargo.append(car_rider)
	var car_rider_id := car_rider.get_instance_id()
	view.view.sync()
	view.set_mode(ViewMode.CAB, car_rider_id)
	view._snap = true
	view._update_camera(0, view.view.pose_for(car_rider_id))
	var car_model: Node3D = view.view.models.get(car.get_instance_id())
	var on_car: Vector3 = car_model.transform.affine_inverse() * view.view.figure_frame(view.view.pose_for(car_rider_id)).origin
	_check(on_car.y > 0.09 and on_car.y < 0.12 and absf(on_car.z) < 0.2 and absf(on_car.x) > 0.02, "A passenger in a car follows its real seat height and cabin offset")
	world.set_chase_camera(false)
	view.set_mode(ViewMode.CAB, car_rider_id)
	_check(car_model.find_children("*", "VisualInstance3D", true, false).all(func(mesh): return mesh.layers == 2) and view.view.payloads[car_rider_id].find_children("*", "VisualInstance3D", true, false).all(func(mesh): return mesh.layers == 2), "First person inside a car hides the rider and the car body")
	_animal_road_camera_checks(view, cat, car, car.seats[1])
	_animal_road_camera_checks(view, cat, bus, bus.seats[1 - bus.seats.find(seat)])

	world.set_chase_camera(true)
	view.set_mode(ViewMode.CAB, train_rider_id)
	view._snap = true
	view._update_camera(0, view.view.pose_for(train_rider_id))
	var wagon_model: Node3D = view.view.models.get(wagon.get_instance_id())
	var on_wagon: Vector3 = wagon_model.transform.affine_inverse() * view.view.figure_frame(view.view.pose_for(train_rider_id)).origin
	_check(on_wagon.y > 0.55 and on_wagon.y < 0.7, "A passenger in a wagon follows its real seat height")

	# The rabbit rides the wagon in the first person; its eye camera follows the moving train.
	world.set_chase_camera(false)
	view.set_mode(ViewMode.CAB, train_rider_id)
	view._snap = true
	view._update_camera(0, view.view.pose_for(train_rider_id))
	var rabbit_model: Node3D = view.view.payloads[train_rider_id]
	var rabbit_eye := _model_eye(rabbit_model, "rabbit")
	_check(view.view.camera.position.distance_to(rabbit_eye) < 0.001, "A rabbit riding the wagon looks from its own eyes")
	var train: Train = world._trains[0]
	var motion: Dictionary = train.capture_motion()
	var before_ride: Vector3 = view.view.camera.position
	world.request_train_action(train.get_instance_id(), "depart")
	train._process(0.2)
	view.view.sync()
	view._snap = true
	view._update_camera(0, view.view.pose_for(train_rider_id))
	rabbit_eye = _model_eye(rabbit_model, "rabbit")
	_check(view.view.camera.position.distance_to(rabbit_eye) < 0.001 and view.view.camera.position.distance_to(before_ride) > 0.001,
		"The eye camera follows a rabbit riding a moving wagon")
	world.request_train_action(train.get_instance_id(), "stop")
	train.restore_motion(motion, true)
	view.view.sync()

	# The figure goes home: its pose and picker choice disappear, the view returns to the landscape.
	view.set_mode(ViewMode.CAB, walker_id)
	walker.play_slot = Main.Cargo.HOME
	view.view.sync()
	view._refresh_cab_picker()
	_check(view.view.pose_for(walker_id) == null and not view._cab_picker._buttons.has(walker_id), "A figure inside its home leaves the pose list and the picker")
	view._update_camera(0)
	_check(view.mode == ViewMode.LANDSCAPE and _finite_transform(view.view.camera.transform), "A followed figure entering its home returns the camera smoothly to the landscape")

	# Clean up the fixtures, keeping the earlier walker from the cache checks.
	if seat.load_item == rider: seat.load_item = null
	if wagon.load_item == train_rider: wagon.load_item = null
	if car_seat.load_item == car_rider: car_seat.load_item = null
	for item in [walker, cat, rider, train_rider, car_rider] + eye_friends.slice(1):
		world._cargo.erase(item)
		if is_instance_valid(item):
			if item.get_parent() != null: item.get_parent().remove_child(item)
			item.queue_free()
	world._cars.erase(car)
	car.queue_free()
	view.set_mode(ViewMode.LANDSCAPE)
	view.view.sync()
	# Leave the cab as the rest of the suite expects before it opens the map.
	view.set_mode(ViewMode.CAB, world._trains[0].cars[0].get_instance_id())

func _animal_road_camera_checks(mode: ViewMode, cat: Main.Cargo, vehicle, seat) -> void:
	var view := mode.view
	var id := cat.get_instance_id()
	var previous_parent := cat.get_parent()
	var previous_position := cat.position
	var previous_seat_item = seat.load_item
	cat.place(seat, Vector2.ZERO, false)
	seat.load_item = cat
	view.sync()
	mode.set_mode(ViewMode.CAB, id)
	mode._snap = true
	mode._update_camera(0, view.pose_for(id))
	var seated: Node3D = view.payloads[id]
	var before := view.camera.position
	_check(seated.scale.y < 0.8 and before.distance_to(_model_eye(seated, "cat")) < 0.001,
		"A cat in a %s looks from the scaled model eyes" % vehicle.kind)
	var old_position: Vector2 = vehicle.position
	vehicle.position += Vector2(18, 0)
	view.sync()
	var owner: Node3D = view.models[vehicle.get_instance_id()]
	var flat := owner.transform
	owner.rotate_object_local(Vector3.FORWARD, 0.18)
	view._sync_payloads()
	mode._snap = true
	mode._update_camera(0, view.pose_for(id))
	var all_hidden := [seated, owner].all(func(model): return model.find_children("*", "VisualInstance3D", true, false).all(func(mesh): return mesh.layers == 2))
	_check(not owner.basis.is_equal_approx(flat.basis) and view.camera.position.distance_to(before) > 0.1
		and view.camera.position.distance_to(_model_eye(seated, "cat")) < 0.001 and all_hidden,
		"The eye camera follows the cat in a moving, pitched %s with both the rider and vehicle hidden" % vehicle.kind)
	vehicle.position = old_position
	cat.place(previous_parent, previous_position, false)
	seat.load_item = previous_seat_item
	view.sync()

func _model_eye(model: Node3D, kind: String) -> Vector3:
	var eye := AnimalModel.eye_positions(kind)
	return model.transform * Vector3(eye.x, eye.y, 0)

func _snow_motion_checks(view: ViewMode) -> void:
	var fx = _world._weather_effects
	_world._set_weather("snow")
	fx._process(1)
	view._update_camera(0)
	var snow = fx._spatial_snow
	_check(is_instance_valid(snow) and snow.visible and not fx._snow.visible and snow.multimesh.instance_count == Main.Weather.SNOW_COUNT, "3D snow replaces the flat overlay with the same fixed flake budget")
	var camera: Camera3D = view.view.camera
	var original: Transform3D = camera.global_transform
	var points: PackedVector3Array = snow._points.duplicate()
	camera.global_position += Vector3(0.1, 0, 0)
	fx.sync_spatial_snow(camera, 0)
	var checked := 0
	var anchored := true
	for i in points.size():
		if (points[i] - camera.global_position).abs().x < snow.EXTENT.x - 0.1:
			checked += 1
			anchored = anchored and snow._points[i].is_equal_approx(points[i])
	_check(checked > 0 and anchored, "Driving past flakes does not drag world positions along with the vehicle")
	points = snow._points.duplicate()
	var screen_before := camera.unproject_position(points[0])
	camera.rotate_y(0.3)
	fx.sync_spatial_snow(camera, 0)
	_check(snow._points == points and not camera.unproject_position(points[0]).is_equal_approx(screen_before), "Looking sideways changes flake projection while their world positions stay fixed")
	fx.sync_spatial_snow(camera, 0.05)
	_check(snow._points[0] != points[0], "Unpaused snow falls independently of camera movement")
	_world.set_simulation_paused(true)
	points = snow._points.duplicate()
	fx._process(0.1)
	fx.sync_spatial_snow(camera, 0.1)
	_check(snow._points == points, "Pause freezes world-space flakes")
	_world.set_simulation_paused(false)
	camera.global_position += Vector3(12000, -500, 3000)
	fx.sync_spatial_snow(camera, 0)
	var bounded := true
	for point in snow._points: bounded = bounded and snow.multimesh.custom_aabb.has_point(point)
	_check(bounded and snow.multimesh.instance_count == Main.Weather.SNOW_COUNT, "A distant cab jump recycles the same bounded flakes without growing the effect")
	camera.global_transform = original
	var subject := view.subject_id
	view.set_mode(ViewMode.MAP)
	_check(fx._snow.visible and not snow.visible, "Returning to the map restores 2D snow and hides spatial flakes")
	view.set_mode(ViewMode.CAB, subject)
	_world._set_weather("clear")
	fx._process(1)
	_check(not snow.visible and not fx.visible, "Clear weather stops drawing both kinds of snow")

func _input_stress_checks(view: ViewMode) -> void:
	var Action = Main.Toolbar.Action
	var tb = _world._toolbar
	if _world._cars.is_empty() and _world._trains.is_empty():
		_stress_place_car()
		for i in 900:
			await process_frame
			if _world.view_mode == null or not _world.view_mode.preparing: break
	if view == null or not _world.in_3d():
		_tap(tb._view_3d.get_global_rect().get_center())
		for i in 900:
			await process_frame
			if _world.in_3d() and not _world.view_mode.preparing: break
		view = _world.view_mode
	var rng := RandomNumberGenerator.new()
	rng.seed = 314159
	for step in 260:
		var roll: int = rng.randi_range(0, 12)
		match roll:
			0:
				var a := Vector2(rng.randi_range(180, 950), rng.randi_range(180, 520))
				var was_3d: bool = _world.in_3d() and not _world.simulation_paused
				var cam_before: Array = [view._look_yaw, view._focus, view._distance]
				if rng.randi_range(0, 1) == 0:
					_mouse(MOUSE_BUTTON_LEFT, true, a)
					_motion(a + Vector2(60, 30), Vector2(60, 30))
					_mouse(MOUSE_BUTTON_LEFT, false, a + Vector2(60, 30))
				else:
					var idx: int = rng.randi_range(0, 1)
					_touch(idx, true, a)
					_drag(idx, a + Vector2(50, 20), Vector2(50, 20))
					_touch(idx, false, a + Vector2(50, 20))
				if was_3d and _world.in_3d():
					_check([view._look_yaw, view._focus, view._distance] != cam_before, "stress step %d: canvas drag moves the 3D camera" % step)
			1:
				var cam_before_pair: Array = [view._look_yaw, view._focus, view._distance]
				var was_paused_pair: bool = _world.simulation_paused
				_touch(0, true, Vector2(400, 350))
				_touch(1, true, Vector2(620, 350))
				_drag(0, Vector2(450, 390), Vector2(50, 40))
				_touch(1, false, Vector2(620, 350))
				_touch(0, false, Vector2(450, 390))
				if _world.in_3d() and not was_paused_pair:
					_check([view._look_yaw, view._focus, view._distance] != cam_before_pair, "stress step %d: two-finger drag moves the 3D camera" % step)
			2:
				var spots: Array = [tb._pause.get_global_rect().get_center(), tb._view_map.get_global_rect().get_center(), tb._view_3d.get_global_rect().get_center(), tb._home.get_global_rect().get_center(), tb._music.get_global_rect().get_center()]
				var spot: Vector2 = spots[rng.randi_range(0, spots.size() - 1)]
				if rng.randi_range(0, 1) == 0:
					_tap(spot)
				else:
					_touch_tap(rng.randi_range(0, 1), spot)
				await process_frame
			3:
				_tap(tb._buttons[Action.WORLD].get_global_rect().get_center())
				await process_frame
				if _world.in_3d() and rng.randi_range(0, 1) == 0:
					_tap(view._env_button.get_global_rect().get_center())
					await process_frame
				elif tb.group_menu_open(Action.WORLD):
					_tap(tb._buttons[Action.WORLD].get_global_rect().get_center())
					await process_frame
				if tb.picker_open():
					_tap(tb._buttons[Action.WORLD].get_global_rect().get_center())
					await process_frame
					_check(not tb.picker_open(), "stress step %d: world menu closes by a real tap" % step)
			4:
				await _ensure_3d(view)
				if view._env_button.is_visible_in_tree():
					_tap(view._env_button.get_global_rect().get_center())
					await process_frame
					if view._env_open:
						var phase_button: Control = view._env_phase_buttons[[Action.DAY, Action.NIGHT, Action.MORNING][rng.randi_range(0, 2)]]
						_tap(phase_button.get_global_rect().get_center())
						await process_frame
						var season_button: Control = view._env_season_buttons[[Action.SPRING, Action.SUMMER][rng.randi_range(0, 1)]]
						if season_button.is_visible_in_tree():
							_tap(season_button.get_global_rect().get_center())
							await process_frame
							for i in 900:
								await process_frame
								if not view.preparing: break
						if view._env_open:
							_tap(view._env_button.get_global_rect().get_center())
							await process_frame
			5:
				if rng.randi_range(0, 1) == 0:
					_world._open_sky_settings()
				else:
					_world._open_audio_settings()
				await process_frame
				var panel = _world._sky_panel if _world._sky_panel.opened else _world._audio_panel
				_touch(0, true, Vector2(60, 360))
				_drag(0, Vector2(180, 420), Vector2(120, 60))
				_touch(0, false, Vector2(180, 420))
				_escape_key()
				await process_frame
				if panel.opened:
					_check(false, "stress step %d: Escape did not close the modal" % step)
					_tap(panel.target_rect("close").get_center())
					await process_frame
					_check(not panel.opened, "stress step %d: modal closes by its real close tap" % step)
			6:
				await _ensure_3d(view)
				if view.mode != ViewMode.CAB:
					_tap(view._cab_button.get_global_rect().get_center())
					await process_frame
				_touch_tap(0, view._cab_picker._selector.get_global_rect().get_center())
				await process_frame
				if view._cab_picker.opened:
					if rng.randi_range(0, 1) == 0:
						_touch_tap(0, Vector2(8, 220))
					else:
						_escape_key()
					await process_frame
			7:
				var a := Vector2(rng.randi_range(200, 800), rng.randi_range(250, 450))
				if rng.randi_range(0, 1) == 0:
					_mouse(MOUSE_BUTTON_LEFT, true, a)
					_mouse(MOUSE_BUTTON_LEFT, true, a + Vector2(80, 40))
					_motion(a + Vector2(160, 60), Vector2(80, 20))
					_mouse(MOUSE_BUTTON_LEFT, false, a + Vector2(160, 60))
				else:
					_touch(1, true, a)
					_touch(1, true, a + Vector2(80, 40))
					_drag(1, a + Vector2(160, 60), Vector2(80, 20))
					_touch(1, false, a + Vector2(160, 60))
			8:
				var a := Vector2(rng.randi_range(200, 800), rng.randi_range(250, 450))
				_touch(0, true, a)
				_drag(0, a + Vector2(90, 30), Vector2(90, 30))
				_touch(0, false, a + Vector2(90, 30), true)
			9:
				var a := Vector2(rng.randi_range(250, 750), rng.randi_range(250, 450))
				_touch(1, true, a)
				_drag(1, a + Vector2(70, 20), Vector2(70, 20))
				view.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
				_world.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
				_touch(1, false, a + Vector2(70, 20))
				_world.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
				_world.set_simulation_paused(false)
			10:
				_world.set_simulation_paused(true)
				_touch_tap(0, Vector2(640, 380))
				await process_frame
				_mouse(MOUSE_BUTTON_LEFT, true, Vector2(640, 380))
				_motion(Vector2(700, 400), Vector2(60, 20))
				_mouse(MOUSE_BUTTON_LEFT, false, Vector2(700, 400))
			11:
				_world._undo_last_track()
				_world._redo_last_action()
				_world._set_day_phase(["day", "evening", "morning"][rng.randi_range(0, 2)])
			12:
				_mouse(MOUSE_BUTTON_WHEEL_UP if rng.randi_range(0, 1) == 0 else MOUSE_BUTTON_WHEEL_DOWN, true, Vector2(rng.randi_range(200, 1100), rng.randi_range(150, 550)))
		if tb.reset_pending:
			_tap(tb._buttons[Action.CANCEL_RESET].get_global_rect().get_center())
			await process_frame
		if view.preparing:
			for i in 900:
				await process_frame
				if not view.preparing: break
		_check_input_clean(view, "stress step %d" % step)
	_check_input_clean(view, "after stress loop")
	# Final proof with real taps: view switch by mouse and by touch.
	_tap(tb._view_map.get_global_rect().get_center())
	await process_frame
	_check(not _world.in_3d(), "Stress final: mouse tap returns to the map")
	_touch_tap(0, tb._view_3d.get_global_rect().get_center())
	for i in 600:
		await process_frame
		if _world.in_3d() and not view.preparing: break
	_check(_world.in_3d(), "Stress final: touch tap enters 3D")
	_touch_tap(1, tb._view_map.get_global_rect().get_center())
	await process_frame
	_check(not _world.in_3d(), "Stress final: touch tap returns to the map")
	_tap(tb._view_3d.get_global_rect().get_center())
	for i in 600:
		await process_frame
		if _world.in_3d() and not view.preparing: break
	_check(_world.in_3d(), "Stress final: mouse tap re-enters 3D")
	if _world.simulation_paused:
		_touch_tap(0, Vector2(640, 380))
		await process_frame
		_check(not _world.simulation_paused, "Stress final setup: canvas tap resumes")
	if view._cab_picker.opened:
		_touch_tap(0, Vector2(8, 220))
		await process_frame
		_check(not view._cab_picker.opened, "Stress final setup: picker closes by a real outside tap")
	if view._env_open:
		_tap(view._env_button.get_global_rect().get_center())
		await process_frame
		_check(not view._env_open, "Stress final setup: popover closes by a real tap")
	if _world._cars.is_empty() and _world._trains.is_empty():
		_stress_place_car()
		for i in 900:
			await process_frame
			if not view.preparing: break
	if view.mode != ViewMode.CAB:
		_touch_tap(0, view._cab_button.get_global_rect().get_center())
		await process_frame
	_check(view.mode == ViewMode.CAB, "Stress final: touch tap on the cab button follows in the cab (mode %d, choices %s)" % [view.mode, view._cab_picker.has_choices()])
	view.reset_look()
	if view._env_open:
		_tap(view._env_button.get_global_rect().get_center())
		await process_frame
		_check(not view._env_open, "Stress final setup: popover closes by a real tap before the env taps")
	_touch_tap(1, view._env_button.get_global_rect().get_center())
	await process_frame
	_check(view._env_open, "Stress final: touch tap opens the Environment popover")
	_tap(view._env_button.get_global_rect().get_center())
	await process_frame
	_check(not view._env_open, "Stress final: mouse tap closes the Environment popover")
	_tap(tb._buttons[Action.WORLD].get_global_rect().get_center())
	await process_frame
	_check(tb.group_menu_open(Action.WORLD), "Stress final: mouse tap opens the world menu")
	_tap(tb._buttons[Action.WORLD].get_global_rect().get_center())
	await process_frame
	_check(not tb.group_menu_open(Action.WORLD), "Stress final: mouse tap closes the world menu")
	_touch_tap(0, view._cab_picker._selector.get_global_rect().get_center())
	await process_frame
	_check(view._cab_picker.opened, "Stress final: touch tap opens the cab picker")
	_touch_tap(0, Vector2(8, 220))
	await process_frame
	_check(not view._cab_picker.opened, "Stress final: outside touch closes the cab picker")
	if _world.simulation_paused:
		_touch_tap(0, Vector2(640, 380))
		await process_frame
		_check(not _world.simulation_paused, "Stress final: canvas tap resumes")
	_world._set_day_phase("day")
	_world._set_season("summer")
	for i in 600:
		await process_frame
		if not view.preparing and not view.view.needs_build(_world.world_state): break
	_check_input_clean(view, "stress final")

func _stress_place_car() -> void:
	_world._roads.replace([PackedVector2Array([Vector2(70, 620), Vector2(1210, 620)])])
	_world._select_tool(Main.Toolbar.Action.CAR)
	_world._place_car(Vector2(400, 633))
	_world._vehicle_controls.clear()

func _ensure_3d(view: ViewMode) -> void:
	if _world.in_3d() and not view.preparing: return
	_tap(_world._toolbar._view_3d.get_global_rect().get_center())
	for i in 600:
		await process_frame
		if _world.in_3d() and not view.preparing: break


## II-C: the automatic clock keeps flowing while the 3D view shows (it
## lives in Main, not in a view), and the horizon ring is not rebuilt
## for every sampled light change.

func model_lod_ok(lod_view, vehicles: Array) -> bool:
	return vehicles.all(func(vehicle): return lod_view.models[vehicle.get_instance_id()].has_meta("lod_level"))
