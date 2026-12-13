extends SceneTree
## Visual renders of the astronomical sky (Etapa I) from the real game.
## Needs a real renderer (not --headless):
##   godot --path <project> --resolution 1600x900 --script res://tools/astronomical_sky_capture.gd -- --output=<folder>
## Default output: %TEMP%\vlacky-astronomical-sky-renders. The world runs
## with persistence off (as in tests), the simulation is paused, every 3D
## shot uses model_lod_enabled = true, and the sky state is deterministic
## (custom date/time per season at 22:30 local). Shots: four seasons at
## Night, classic vs astronomical Night, cab view, low horizon view, the
## three style presets, the north/Polaris view, and Day/Evening/Night in
## both 3D and 2D from the same world and camera.

const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")

var destination := ""
var world
var sky_state

# season -> [month, day, utc_offset_minutes] at 22:30 local, year 2026.
const SEASON_DATES := {
	"spring": [4, 15, 120],
	"summer": [7, 15, 120],
	"autumn": [10, 15, 120],
	"winter": [1, 15, 60],
}


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			destination = arg.trim_prefix("--output=")
	if destination.is_empty():
		destination = OS.get_environment("TEMP").path_join("vlacky-astronomical-sky-renders")
	DirAccess.make_dir_recursive_absolute(destination)
	AudioServer.set_bus_mute(0, true)
	world = await Support.fresh_world(self, null)
	root.size = Vector2i(1600, 900)
	sky_state = world.sky_state
	_populate_capture_world()
	await _frames(8)
	world.set_simulation_paused(true)
	world._set_weather("clear")
	print("World: %d tracks, %d trains, %d features" % [world._tracks.size(), world._trains.size(), world._features.size()])

	# Four seasons at Night, same camera (3D overview looking south-east:
	# winter shows Orion+Sirius, spring Leo/Arcturus, summer the Summer
	# Triangle, autumn Pegasus — sky fills the upper ~60 % of the frame).
	world._set_day_phase("night")
	for season in ["spring", "summer", "autumn", "winter"]:
		await _season_night(season)
		await _shot(season)

	# Classic vs astronomical at the same summer night.
	world._set_season("summer")
	world.world_state.notify_edited()
	_setup_sky("summer", "classic")
	await _frames(6)
	await _shot("classic")
	_setup_sky("summer", "astronomical")
	await _frames(6)
	await _shot("astronomical")
	# Shader-free standard-material fallback at the same instant/camera.
	var sky_node = world.view_mode.view.astronomical_sky
	sky_node.set_renderer_kind("standard")
	_snap_sky()
	await _frames(6)
	await _shot("fallback_standard")
	sky_node.set_renderer_kind("shader")
	_snap_sky()

	# Cab view looking up at the sky (fixture train).
	if world._trains.size() > 0:
		world._select_tool(Main.Toolbar.Action.HAND)
		world.set_view_mode(1)
		await _ready_3d()
		_enter_3d()
		var train_id: int = world._trains[0].cars[0].get_instance_id()
		world.view_mode.set_mode(2, train_id)
		await _frames(10)
		world.view_mode._look_pitch = deg_to_rad(34.0)
		world.view_mode._update_camera(0.0)
		await _frames(6)
		await _shot("cab_view")
		# Due north from the cab, pitched up: Polaris and the Big Dipper.
		world.view_mode._look_pitch = deg_to_rad(38.0)
		world.view_mode._look_yaw = -PI / 2.0 - world.view_mode._cab_angle
		world.view_mode._update_camera(0.0)
		await _frames(6)
		await _shot("north_polaris")
	else:
		print("SKIP cab_view/north_polaris: the world has no train")

	# Low horizon view: landscape, lit houses/lamps and the sky above.
	world.set_view_mode(1)
	await _ready_3d()
	_enter_3d()
	_frame_landscape(0.8, 20.0, 0.30)
	await _frames(6)
	await _shot("horizon_view")

	# Three style presets at the same summer night.
	_frame_landscape(-2.97, 22.0, 0.02)
	for preset in ["subtle", "storybook", "vivid"]:
		sky_state.style_preset = preset
		_snap_sky()
		await _frames(5)
		await _shot("style_" + preset)
	sky_state.style_preset = "storybook"

	# Day vs Evening vs Night, same world and camera, 3D then 2D.
	_frame_landscape(-2.97, 22.0, 0.02)
	for phase in ["day", "evening", "night"]:
		world._set_day_phase(phase)
		_snap_sky()
		await _frames(6)
		await _shot("mode_" + phase + "_3d")
	world._toolbar.visible = true
	world.view_mode.set_mode(0)
	for phase in ["day", "evening", "night"]:
		world._set_day_phase(phase)
		await _frames(6)
		await _shot("mode_" + phase + "_2d")

	for player in world.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
	world.queue_free()
	await process_frame
	print("Astronomical sky renders written to ", destination)
	quit()


## A small lit settlement on the empty fresh world: one straight track with
## a train, houses and a lamp, built through the game's own placement APIs
## (the benchmark fixture assumes a populated saved world instead).
func _populate_capture_world() -> void:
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
	for spec in [[Main.Toolbar.Action.COTTAGE, Vector2(520, 505)], [Main.Toolbar.Action.TOWNHOUSE, Vector2(900, 500)], [Main.Toolbar.Action.COTTAGE, Vector2(1250, 510)], [Main.Toolbar.Action.LAMP, Vector2(700, 590)], [Main.Toolbar.Action.LAMP, Vector2(1100, 590)]]:
		world._select_tool(spec[0])
		world._begin_feature(spec[1])
		world._finish_feature()
	world._select_tool(Main.Toolbar.Action.HAND)
	world.world_state.notify_edited()
	print("Capture world: %d tracks, %d trains, %d features" % [world._tracks.size(), world._trains.size(), world._features.size()])


## Deterministic custom sky time for a season (22:30 local) and sky mode.
func _setup_sky(season: String, mode: String) -> void:
	var date: Array = SEASON_DATES[season]
	sky_state.sky_mode = mode
	sky_state.set_custom_datetime(2026, int(date[0]), int(date[1]), 22, 30, 0.0, int(date[2]))
	_snap_sky()


func _season_night(season: String) -> void:
	world._set_season(season)
	world.world_state.notify_edited()
	await _frames(4)
	world.set_view_mode(1)
	await _ready_3d()
	_enter_3d()
	_setup_sky(season, "astronomical")
	_frame_landscape(-2.97, 22.0, 0.02)
	await _frames(6)


## Frames the fixture settlement (tracks/trains near 2D (1050, 620)) with
## the overview camera at a chosen yaw, distance and lift.
func _frame_landscape(yaw: float, distance: float, lift: float) -> void:
	var mode = world.view_mode
	mode._yaw = yaw
	mode.landscape_lift = lift
	mode._focus = mode.View.point(Vector2(1050, 620), 1.2)
	mode._distance = distance
	mode._update_camera(0.0)


## First 3D entry of the session: force model LOD on (rule for every 3D
## render in this project) and hide the controls for clean sky shots.
func _enter_3d() -> void:
	world.view_mode.view.model_lod_enabled = true
	world._toolbar.visible = false
	world.view_mode._controls.visible = false


func _snap_sky() -> void:
	if world.view_mode == null or world.view_mode.view == null:
		return
	var sky = world.view_mode.view.astronomical_sky
	if sky != null:
		sky.snap_to(world.world_state)


func _ready_3d() -> void:
	for i in 300:
		await process_frame
		if world.view_mode.active() and not world.view_mode.preparing:
			return
	push_error("3D view did not finish preparing")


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
