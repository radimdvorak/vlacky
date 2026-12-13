extends SceneTree
## Renders of the 2D day palette (II-D2D) from the real game: one dense
## village (track + train, road + cars, stream + pond, houses, lamps) under
## Morning/Day/Evening/Night, moon extremes, the three night variants,
## winter snow, night weather and a building preview with selection.
## Needs a real renderer (not --headless):
##   godot --path <project> --resolution 1600x900 --script res://tools/day_palette_2d_capture.gd -- --output=<folder> [--only=<shot>]
## Default output: %TEMP%\vlacky-asky2-d2d. The world runs with persistence
## off (as in tests) with the simulation paused. Preview overrides are set
## on the Atmosphere node through Object.set so the same script also renders
## the pre-palette baseline (unknown properties are ignored there).

const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")

var destination := ""
var only := ""
var world
var atmosphere


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			destination = arg.trim_prefix("--output=")
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
	if destination.is_empty():
		destination = OS.get_environment("TEMP").path_join("vlacky-asky2-d2d")
	DirAccess.make_dir_recursive_absolute(destination)
	AudioServer.set_bus_mute(0, true)
	world = await Support.fresh_world(self, null)
	root.size = Vector2i(1600, 900)
	_populate_village()
	await _frames(8)
	world.set_simulation_paused(true)
	# Camera2D position is offset by half the viewport/zoom (see the fit
	# formula in Main._frame_scene): place the village centre (1000, 495)
	# at the middle of the 1600x900 frame.
	world._camera.zoom = Vector2(0.85, 0.85)
	world._camera.position = Vector2(1000, 495) - Vector2(800, 450) / 0.85
	world._camera.force_update_scroll()
	atmosphere = _find_atmosphere()
	print("Village: %d tracks, %d trains, %d features, %d cars, atmosphere=%s" % [world._tracks.size(), world._trains.size(), world._features.size(), world._cars.size(), atmosphere != null])

	if _wanted("baseline_night"):
		# Pre-palette legacy night (0.38.0 / a514c18): the override fields do
		# not exist yet, so Object.set ignores them and the old veil renders.
		_set_preview("", -1.0, "storybook")
		world._set_season("summer")
		world._set_weather("clear")
		world._set_day_phase("night")
		await _frames(6)
		await _shot("baseline_night")
		if only == "baseline_night":
			await _finish()
			return

	_set_preview("", -1.0, "storybook")
	world._set_season("summer")
	world._set_weather("clear")
	for phase in ["morning", "day", "evening", "night"]:
		if not _wanted("phase_" + phase):
			continue
		_set_preview(phase, 0.5, "storybook")
		if phase != "morning":
			world._set_day_phase(phase)
		else:
			world._set_day_phase("evening")
		await _frames(6)
		await _shot("phase_" + phase)

	for spec in [["night_newmoon", 0.0], ["night_fullmoon", 1.0]]:
		if not _wanted(spec[0]):
			continue
		_set_preview("night", float(spec[1]), "storybook")
		world._set_day_phase("night")
		await _frames(6)
		await _shot(spec[0])

	for variant in ["subtle", "storybook", "vivid"]:
		if not _wanted("night_" + variant):
			continue
		_set_preview("night", 0.5, variant)
		world._set_day_phase("night")
		await _frames(6)
		await _shot("night_" + variant)

	for spec in [["night_moonlit", 0.5], ["night_moonlit_newmoon", 0.0], ["night_moonlit_fullmoon", 1.0]]:
		if not _wanted(spec[0]):
			continue
		_set_preview("night", float(spec[1]), "moonlit")
		world._set_day_phase("night")
		await _frames(6)
		await _shot(spec[0])

	if _wanted("phase_morning_moonlit"):
		_set_preview("morning", 0.5, "moonlit")
		world._set_day_phase("evening")
		await _frames(6)
		await _shot("phase_morning_moonlit")

	if _wanted("winter_night"):
		_set_preview("night", 0.5, "storybook")
		world._set_season("winter")
		world._set_weather("clear")
		world._set_day_phase("night")
		await _frames(6)
		await _shot("winter_night")
		world._set_season("summer")

	if _wanted("winter_night_moonlit"):
		_set_preview("night", 0.5, "moonlit")
		world._set_season("winter")
		world._set_weather("clear")
		world._set_day_phase("night")
		await _frames(6)
		await _shot("winter_night_moonlit")
		world._set_season("summer")

	for spec in [["night_fog", "fog", "summer"], ["night_rain", "rain", "summer"], ["night_snowfall", "snow", "winter"]]:
		if not _wanted(spec[0]):
			continue
		_set_preview("night", 0.5, "storybook")
		world._set_season(spec[2])
		world._set_weather(spec[1])
		world._set_day_phase("night")
		await _frames(55)
		await _shot(spec[0])
		world._set_weather("clear")
		world._set_season("summer")
		await _frames(55)

	for spec in [["transition_45", 0.45], ["transition_50", 0.5], ["transition_55", 0.55]]:
		if not _wanted(spec[0]):
			continue
		_set_preview("evening", 0.3, "moonlit")
		atmosphere.set("preview_blend", {"evening": 1.0 - float(spec[1]), "night": float(spec[1])})
		world._set_season("summer")
		world._set_weather("clear")
		world._set_day_phase("evening")
		await _frames(6)
		await _shot(spec[0])

	if _wanted("night_building_preview"):
		_set_preview("night", 0.5, "storybook")
		world._set_season("summer")
		world._set_weather("clear")
		world._set_day_phase("night")
		world._select_tool(Main.Toolbar.Action.COTTAGE)
		world._begin_feature(Vector2(1080, 560))
		await _frames(8)
		world._selection_hint.refresh()
		await _frames(4)
		await _shot("night_building_preview")
		world._cancel_feature()
		world._select_tool(Main.Toolbar.Action.HAND)

	await _finish()


func _finish() -> void:
	for player in world.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
	world.queue_free()
	await process_frame
	print("Day palette 2D renders written to ", destination)
	quit()


func _wanted(shot: String) -> bool:
	return only.is_empty() or only == shot


func _set_preview(phase: String, moon_light: float, variant: String) -> void:
	if atmosphere == null:
		return
	atmosphere.set("preview_phase", phase)
	atmosphere.set("preview_blend", {})
	atmosphere.set("preview_moon_light", moon_light)
	atmosphere.set("preview_variant", variant)


func _find_atmosphere():
	for node in world.find_children("*", "CanvasLayer", true, false):
		var script: Script = node.get_script()
		if script != null and script.resource_path == "res://scripts/atmosphere.gd":
			return node
	return null


## Dense village through the game's own placement APIs, so every render
## shows the same world: straight track with a train, a road with two cars,
## a stream with a pond, four houses and four lamps.
func _populate_village() -> void:
	world.record_object_history = false
	var track = Main.Track.new()
	var curve := Curve2D.new()
	curve.add_point(Vector2(250, 640))
	curve.add_point(Vector2(1750, 640))
	track.use_curve(curve, false)
	world._track_layer.add_child(track)
	world._tracks.append(track)
	world._network.refresh()
	world._place_train(Vector2(850, 640))
	world._roads.replace([PackedVector2Array([Vector2(220, 430), Vector2(1780, 430)])])
	world._streams.replace([PackedVector2Array([Vector2(1420, 60), Vector2(1420, 760)])])
	world._place_pond(Vector2(1420, 240))
	world._select_tool(Main.Toolbar.Action.CAR)
	world._place_car(Vector2(660, 430))
	world._place_car(Vector2(1180, 430))
	for spec in [[Main.Toolbar.Action.COTTAGE, Vector2(520, 505)], [Main.Toolbar.Action.TOWNHOUSE, Vector2(900, 500)], [Main.Toolbar.Action.COTTAGE, Vector2(1240, 510)], [Main.Toolbar.Action.FARM, Vector2(340, 515)], [Main.Toolbar.Action.LAMP, Vector2(700, 590)], [Main.Toolbar.Action.LAMP, Vector2(1100, 590)], [Main.Toolbar.Action.LAMP, Vector2(480, 465)], [Main.Toolbar.Action.LAMP, Vector2(1330, 465)]]:
		world._select_tool(spec[0])
		world._begin_feature(spec[1])
		world._finish_feature()
	world._select_tool(Main.Toolbar.Action.HAND)
	world.world_state.notify_edited()
	print("Capture village: %d tracks, %d trains, %d features, %d cars, %d pools" % [world._tracks.size(), world._trains.size(), world._features.size(), world._cars.size(), world._streams.pools.size()])


func _shot(name: String) -> void:
	await _frames(2)
	var image := root.get_texture().get_image()
	var path := destination.path_join(name + ".png")
	var error := image.save_png(path)
	print("%s %s %s" % [name, image.get_size(), "OK" if error == OK else "ERROR %d" % error])


func _frames(count: int) -> void:
	for i in count:
		await process_frame
		await RenderingServer.frame_post_draw
