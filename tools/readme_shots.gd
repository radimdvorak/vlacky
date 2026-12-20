extends SceneTree
## Screenshots for the README from a COPY of a saved world, rendered by the real game.
## Needs a real renderer (not --headless):
##   godot --path <project> --resolution 1600x900 --script res://tools/readme_shots.gd -- --world=<copy>/world.json --output=<folder>
## The game runs with persistence off (as in tests/test_support.gd fresh_world), so nothing is
## autosaved; the world is only read from the given file. Refuses a path inside either user profile.
## Shots (PNG, 1600x900): map-2d, map-2d-evening, 3d-overview[-b/-c], 3d-overview-winter[-b/-c],
## then from vehicles cab, cab-chase, car-N, boat, boat-chase: each as the game shows it and as
## "-clean" (no controls), "-tN" are later moments. Day, summer and clear weather are forced.
## `--no-vehicles` stops after the overviews (about a minute instead of three).
const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const ProfileGuard := preload("res://tools/profile_guard.gd")
var world_path := ""
var destination := ""
var size := Vector2i(1600, 900)
var vehicles := true
var world

func _initialize() -> void: run.call_deferred()

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--world="): world_path = arg.trim_prefix("--world=")
		elif arg.begins_with("--output="): destination = arg.trim_prefix("--output=")
		elif arg == "--no-vehicles": vehicles = false
	if world_path.is_empty() or destination.is_empty():
		push_error("Usage: -- --world=<world.json copy> --output=<folder>")
		quit(2)
		return
	# Never read from or beside the game's own save folder. The current user:// is only the
	# development profile in an editor run, so both profiles are refused explicitly.
	if ProfileGuard.is_profile_path(world_path) or ProfileGuard.is_profile_path(destination):
		push_error("Refusing to use a path inside a user profile (installed or development): use a copy of the world in a temp folder")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(destination)
	AudioServer.set_bus_mute(0, true)
	var loaded: Dictionary = Main.WorldStore.load_world(world_path)
	if loaded.status != "loaded":
		push_error("World could not be loaded: %s" % loaded.status)
		quit(1)
		return
	world = await Support.fresh_world(self, null)
	root.size = size  # fresh_world resizes the window to 1280x720
	await frames(3)
	Main.WorldStore.restore(world, loaded.data)
	assert(not world.persistence_enabled)
	world._select_tool(Main.Toolbar.Action.HAND)
	world._set_season("summer")
	world._set_weather("clear")
	world._set_evening(false)
	_start_vehicles()
	await frames(10)
	await run_for(3.0)  # let the vehicles leave their saved parking spots
	print("World: %d tracks, %d trains, %d cars, %d boats, %d features" % [world._tracks.size(), world._trains.size(), world._cars.size(), world._boats.size(), world._features.size()])

	# 2D map: whole world in view, with the toolbar.
	world.set_simulation_paused(true)
	fit_map()
	await frames(8)
	await shot("map-2d")
	world._set_evening(true)
	await frames(8)
	await shot("map-2d-evening")
	world._set_evening(false)

	# 3D from above: the whole world, summer and winter (the season is changed on the map,
	# so that the 3D scene is rebuilt with it).
	for season in ["summer", "winter"]:
		world.set_view_mode(0)
		world._set_season(season)
		await frames(5)
		world.set_view_mode(1)
		await ready_3d()
		var name := "3d-overview" if season == "summer" else "3d-overview-winter"
		for variant in [["", -0.35], ["-b", 0.6], ["-c", 2.4]]:
			fit_3d(variant[1])
			await frames(30)
			await shot(name + variant[0])
	world.set_view_mode(0)
	world._set_season("summer")
	await frames(5)

	if not vehicles:
		quit()
		return
	# Views from vehicles: the simulation runs between the shots (each with and without controls).
	world.set_simulation_paused(false)
	_start_vehicles()
	for index in world._trains.size():
		# Starts moving right away; after about ten seconds it halts at a station.
		var train = world._trains[index]
		var id: int = train.cars[0].get_instance_id()
		await vehicle_view(id, "cab", [1.0, 1.0, 1.0, 1.0, 1.5, 2.0], false, func(): train.set_stopped(false))
		await vehicle_view(id, "cab-chase", [1.0, 1.5, 1.5, 2.0], true, func(): train.set_stopped(false))
	for index in world._cars.size():
		var car = world._cars[index]
		await vehicle_view(car.get_instance_id(), "car-%d" % (index + 1), [3.0, 6.0, 6.0], false, func(): car.stopped = false)
	for index in world._boats.size():
		await vehicle_view(world._boats[index].get_instance_id(), "boat", [4.0, 10.0, 10.0], false)
		await vehicle_view(world._boats[index].get_instance_id(), "boat-chase", [4.0], true)
	world.set_chase_camera(false)

	for player in world.find_children("*", "AudioStreamPlayer", true, false): player.stop()
	await create_timer(0.1).timeout
	world.queue_free()
	await process_frame
	await create_timer(0.1).timeout
	print("README shots written to ", destination)
	quit()

func _start_vehicles() -> void:
	for train in world._trains: train.set_stopped(false)
	for car in world._cars: car.stopped = false
	for boat in world._boats:
		if boat.mode == boat.MODE_WAIT: boat.toggle_mode()

## The built-up part of the world (rails, roads, houses, water) without the far painted ground.
func world_bounds() -> Rect2:
	var bounds: Rect2 = world._scene_bounds(false)
	for points in world._streams.paths + world._streams.lakes:
		for point in points: bounds = bounds.expand(point)
	return bounds.grow(110.0)  # room for the trees around it

## Sample points of everything built (rails, roads, water, buildings), each padded for trees.
## A tilted 3D camera fits these far tighter than the rectangle around them.
func world_points() -> PackedVector2Array:
	var found := PackedVector2Array()
	for points in world._streams.paths + world._streams.lakes + world._roads.paths + world._walkways.paths:
		found.append_array(points)
	for track in world._tracks:
		for point in track.curve.get_baked_points(): found.append(track.to_global(point))
	for feature in world._features: found.append(feature.position)
	var padded := PackedVector2Array()
	for point in found:
		for offset in [Vector2(-90, -90), Vector2(90, -90), Vector2(-90, 90), Vector2(90, 90)]: padded.append(point + offset)
	return padded

## Sets the 2D camera (anchored top left, like in the game) so that the whole world fits
## into the part of the screen that no control covers.
func fit_map() -> void:
	var bounds := world_bounds()
	var view: Rect2 = world._toolbar.safe_view_rect()
	var zoom := minf(view.size.x / bounds.size.x, view.size.y / bounds.size.y)
	print("World bounds %s, safe view %s, zoom %.3f" % [bounds, view, zoom])
	world._camera.zoom = Vector2.ONE * zoom
	world._camera.force_update_scroll()
	world._camera.position = bounds.get_center() - (view.position + view.size * 0.5) / zoom
	world._camera.force_update_scroll()

## Like ViewMode.focus_railway(), but for the built-up part only (that one also covers painted ground).
func fit_3d(yaw: float) -> void:
	var mode = world.view_mode
	var cloud := world_points()
	var bounds := Rect2(cloud[0], Vector2.ZERO)
	for point in cloud: bounds = bounds.expand(point)
	mode._yaw = yaw
	mode.reset_look()
	mode._focus = mode.View.point(bounds.get_center(), 2.25)
	mode._distance = 6.0
	mode._update_camera(0)
	var view_size := root.get_visible_rect().size
	var top: float = world._toolbar._home.get_global_rect().end.y + 16.0
	var bottom: float = mode._cab_picker._selector.get_global_rect().position.y - 16.0 if mode._cab_picker.visible else view_size.y - 16.0
	var half_width := maxf(1.0, view_size.x * 0.5 - 16.0)
	var half_height := maxf(1.0, minf(view_size.y * 0.5 - top, bottom - view_size.y * 0.5))
	var projection: Projection = mode.view.camera.get_camera_projection()
	var slope_x := half_width / (view_size.x * 0.5 * projection.x.x)
	var slope_y := half_height / (view_size.y * 0.5 * projection.y.y)
	var inverse: Basis = mode.view.camera.basis.inverse()
	var length := 6.0 * Vector3(0, 0.85, 1).length()
	for point in cloud:
		for height in [0.0, 4.5]:
			var local: Vector3 = inverse * (mode.View.point(point, height) - mode._focus)
			length = maxf(length, local.z + maxf(absf(local.x) / slope_x, absf(local.y) / slope_y))
	mode._distance = length / Vector3(0, 0.85, 1).length() * 1.04
	mode._update_camera(0)
	print("3D fit: distance %.1f, yaw %.2f" % [mode._distance, yaw])

## Switches to the view from a vehicle; after each pause (simulation running) it saves a PNG,
## first as the game shows it, then the same frame without controls ("-clean").
func vehicle_view(id: int, name: String, pauses: Array, chase: bool, restart := Callable()) -> void:
	world.set_chase_camera(chase)
	world.view_mode.set_mode(1)
	await ready_3d()
	if restart.is_valid(): restart.call()
	world.view_mode.set_mode(2, id)
	await ready_3d()
	await frames(30)
	for i in pauses.size():
		await run_for(pauses[i])
		var suffix := "" if i == 0 else "-t%d" % (i + 1)
		await shot(name + suffix)
		world._toolbar.visible = false
		world.view_mode._controls.visible = false
		await shot(name + suffix + "-clean")
		world._toolbar.visible = true
		world.view_mode._controls.visible = true

func ready_3d() -> void:
	for i in 200:
		await process_frame
		if world.view_mode.active() and not world.view_mode.preparing: return
	push_error("3D view did not finish preparing")

func run_for(seconds: float) -> void:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until: await frames(1)

func shot(name: String) -> void:
	await frames(2)
	var image := root.get_texture().get_image()
	var path := destination.path_join(name + ".png")
	var error := image.save_png(path)
	print("%s %s %s" % [name, image.get_size(), "OK" if error == OK else "ERROR %d" % error])

func frames(count: int) -> void:
	for i in count:
		await process_frame
		await RenderingServer.frame_post_draw
