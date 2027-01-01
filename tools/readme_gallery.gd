extends SceneTree
## The README gallery (docs/images): real screenshots of a demo village that is built here with the
## game's own tools, through real toolbar taps and strokes. No saved world is read and nothing is
## saved (persistence is off), so the gallery can be repeated on any computer.
## Needs a real renderer (not --headless):
##   godot --path . --resolution 1600x900 --script res://tools/readme_gallery.gd -- --output=<folder> [--language=cs|en] [--only=map,menu,worlds,landscape,traffic,winter,constellations,telescope,atlas]
## The shots become docs/images/{map-2d,menu,new-world,landscape-3d,traffic,winter,constellations,telescope,planet-atlas}.png
## (Czech; the shots without any text serve both) and docs/images/en/ (English), scaled to 1280x720. Writes <shot>.png (1600x900) with the controls exactly as the game shows them. An output folder
## inside either user profile (installed or development) is refused.
const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const Gesture := preload("res://tests/simulation/play_gesture.gd")
const ProfileGuard := preload("res://tools/profile_guard.gd")
const Action := Main.Toolbar.Action
const SIZE := Vector2i(1600, 900)
const NO_AIDS := {"grid": false, "magnet": false, "sidewalk": 0}

var destination := ""
var only: Array = []
var language := "cs"
var world


func _initialize() -> void: run.call_deferred()


func wanted(shot_name: String) -> bool: return only.is_empty() or only.has(shot_name)


func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): destination = arg.trim_prefix("--output=")
		elif arg.begins_with("--language="): language = arg.trim_prefix("--language=")
		elif arg.begins_with("--only="): only = arg.trim_prefix("--only=").split(",", false)
	if destination.is_empty() or language not in ["cs", "en"] or ProfileGuard.is_profile_path(destination):
		push_error("Usage: -- --output=<folder outside the user profiles>")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(destination)
	AudioServer.set_bus_mute(0, true)
	# The menu names the newest version in the changelog; project.godot keeps a development number.
	var heading := RegEx.create_from_string("(?m)^## \\[(\\d+\\.\\d+\\.\\d+)\\]").search(FileAccess.get_file_as_string("res://CHANGELOG.md"))
	if heading != null: ProjectSettings.set_setting("application/config/version", heading.get_string(1))
	world = await Support.fresh_world(self, null, false, true)
	assert(not world.persistence_enabled)
	world._set_language(language, false)  # never saved
	world._set_season("summer")
	world._set_weather("clear")
	world._set_evening(false)
	await build()
	root.size = SIZE
	await frames(5)
	world._select_tool(Action.HAND)
	await run_for(6.0)
	if wanted("map"):
		fit_map()
		await frames(10)
		await shot("map")
	for menu in [["menu", Action.WORLD], ["worlds", Action.NEW_WORLD]]:
		if not wanted(menu[0]): continue
		fit_map()
		world._toolbar.activate(menu[1])
		await run_for(1.0)
		await shot(menu[0])
		world._toolbar.activate(menu[1])
		await run_for(0.5)
	if wanted("landscape") or wanted("traffic"):
		world.set_view_mode(1)
		await ready_3d()
		if wanted("landscape"):
			look(Vector2(860, 430), 14.0, -0.3)
			await run_for(4.0)
			await shot("landscape")
		if wanted("traffic"):
			look(Vector2(960, 420), 6.2, 0.2)
			for i in 8:  # pick the best moment by eye: a train on the level crossing, cars waiting
				await until_crossing_closed()
				await run_for(1.0)
				await shot("traffic" if i == 0 else "traffic-%d" % (i + 1))
		world.set_view_mode(0)
		await frames(5)
	if wanted("winter"): await winter()
	if wanted("constellations") or wanted("telescope") or wanted("atlas"): await sky()
	for player in world.find_children("*", "AudioStreamPlayer", true, false): player.stop()
	await create_timer(0.1).timeout
	world.queue_free()
	await create_timer(0.1).timeout
	print("README gallery written to ", destination)
	quit()


## The demo village: a rail loop with two stations, a town with traffic lights and a level crossing,
## a lake with a sailing boat, a stream, houses, a playground, a garden, forests and fields.
func build() -> void:
	await stroke(Action.STREAM, [Vector2(1510, 20), Vector2(1490, 140), Vector2(1520, 250), Vector2(1495, 370), Vector2(1510, 500)])
	await stroke(Action.LAKE, ring(Vector2(1500, 610), Vector2(190, 125), 1.0, 24))
	await stroke(Action.TRACK, ring(Vector2(620, 400), Vector2(600, 320), 0.38, 48))
	# The grid step is 120: the streets lie on its lines.
	await stroke(Action.ROAD, [Vector2(240, 360), Vector2(1680, 360)], {"grid": true, "sidewalk": 2})
	await stroke(Action.ROAD, [Vector2(720, 240), Vector2(720, 600)], {"grid": true, "sidewalk": 2})
	await stroke(Action.ROAD, [Vector2(1320, 120), Vector2(1320, 360)], {"grid": true, "sidewalk": 2})
	await stroke(Action.TRAFFIC_LIGHT, [Vector2(720, 360)])
	await stroke(Action.STATION, [Vector2(420, 30)])
	await stroke(Action.STATION, [Vector2(470, 770)])
	await stroke(Action.TRAIN, [Vector2(700, 80)])
	await stroke(Action.TRAIN, [Vector2(700, 720)])
	await stroke(Action.PLAYGROUND, [Vector2(945, 513)], NO_AIDS)
	await stroke(Action.GARDEN, [Vector2(500, 562)], NO_AIDS)
	await stroke(Action.BUS_STOP, [Vector2(270, 410)])
	await stroke(Action.BUS_STOP, [Vector2(900, 310)])
	for at in [Vector2(300, 360), Vector2(560, 360), Vector2(1060, 360), Vector2(720, 280), Vector2(720, 500), Vector2(1420, 360), Vector2(1320, 200)]:
		await stroke(Action.CAR, [at])
	await stroke(Action.BUS, [Vector2(820, 360)])
	for spot in [[Action.COTTAGE, 300, 270], [Action.TOWNHOUSE, 420, 270], [Action.FARM, 570, 270], [Action.COTTAGE, 1010, 270],
			[Action.TOWNHOUSE, 1110, 270], [Action.COTTAGE, 1410, 270], [Action.TOWNHOUSE, 1410, 170], [Action.COTTAGE, 1290, 440], [Action.FARM, 1400, 440]]:
		await stroke(spot[0], [Vector2(spot[1], spot[2])], {"grid": false, "magnet": true})
	for at in [Vector2(500, 300), Vector2(800, 300), Vector2(640, 420), Vector2(800, 420), Vector2(1260, 300), Vector2(360, 420), Vector2(1170, 420)]:
		await stroke(Action.LAMP, [at])
	await stroke(Action.PIER, [Vector2(1315, 620)], NO_AIDS)
	await stroke(Action.PIER, [Vector2(1685, 600)])
	await stroke(Action.BOAT, [Vector2(1500, 610)])
	await stroke(Action.FOREST, [Vector2(1240, 30), Vector2(1250, 130), Vector2(1260, 40), Vector2(1430, 30)])
	await stroke(Action.FOREST, [Vector2(1590, 40), Vector2(1690, 100), Vector2(1600, 160), Vector2(1700, 230), Vector2(1610, 270)])
	await stroke(Action.FOREST, [Vector2(120, 190), Vector2(300, 150), Vector2(480, 160)])
	await stroke(Action.FOREST, [Vector2(820, 150), Vector2(1080, 160)])
	await stroke(Action.FOREST, [Vector2(960, 810), Vector2(1140, 800), Vector2(1280, 830)])
	await stroke(Action.FOREST, [Vector2(40, 740), Vector2(180, 780), Vector2(60, 800)])
	await stroke(Action.FIELD, [Vector2(120, 510), Vector2(290, 510), Vector2(120, 570), Vector2(290, 570), Vector2(130, 630), Vector2(290, 630)])
	await stroke(Action.ROCKS, [Vector2(1250, 540)])
	for item in [[Action.PERSON, 265, 455], [Action.PERSON, 420, 45], [Action.PERSON, 880, 305], [Action.CAT, 670, 480], [Action.DOG, 770, 470],
			[Action.PERSON, 930, 660], [Action.PERSON, 1300, 620], [Action.DEER, 900, 220], [Action.ANIMAL, 560, 425], [Action.PERSON, 490, 755]]:
		await stroke(item[0], [Vector2(item[1], item[2])])
	for train in world._trains:
		train.set_auto_drive(true)  # goes on by itself from the stations
		train.set_stopped(false)
	for car in world._cars: car.stopped = false
	for boat in world._boats:
		if boat.mode == boat.MODE_WAIT: boat.toggle_mode()
	var kinds := {}
	for feature in world._features: kinds[feature.kind] = int(kinds.get(feature.kind, 0)) + 1
	print("Built: %d tracks, %d trains, %d stations, %d cars, %d boats, %d cargo, %s" % [world._tracks.size(), world._trains.size(), world._all_stations().size(), world._cars.size(), world._boats.size(), world._cargo.size(), kinds])


## A closed stroke around `center`; `power` below 1 makes the oval squarer.
func ring(center: Vector2, half: Vector2, power: float, steps: int) -> Array:
	var points: Array = []
	for i in steps + 1:
		var c := Vector2.from_angle(TAU * i / steps - PI * 0.5)
		points.append(center + Vector2(signf(c.x) * pow(absf(c.x), power), signf(c.y) * pow(absf(c.y), power)) * half)
	return points


func stroke(action: int, points: Array, aids := {}) -> void:
	if not aids.is_empty(): await Gesture.aids(self, world, action, aids)
	await Gesture.select(self, world, action)
	var op := {"points": Gesture.encode(points), "input": "mouse", "zoom": 1.0}
	op["view"] = Gesture.view_for(op.points, 1.0)
	Gesture.frame(world, op)
	Gesture.gesture(self, world, op)
	Support.settle_animations(self)
	await Gesture.idle(self)


func fit_map() -> void:
	world._camera.zoom = Vector2.ONE * 0.68
	world._camera.position = Vector2(-85, -92)
	world._camera.force_update_scroll()


func look(at: Vector2, distance: float, yaw: float) -> void:
	var mode = world.view_mode
	mode.view.model_lod_enabled = true
	mode._yaw = yaw
	mode.reset_look()
	mode._focus = mode.View.point(at, 1.0)
	mode._distance = distance
	mode._update_camera(0)


func winter() -> void:
	world.set_calendar_month(1)  # no Christmas button
	world._set_season("winter")
	world._set_weather("snow")
	await frames(5)
	world.set_view_mode(1)
	await ready_3d()
	look(Vector2(660, 370), 7.5, -0.25)
	await run_for(5.0)
	await shot("winter")
	world.set_view_mode(0)
	world._set_weather("clear")
	await frames(5)


## The real sky over the village (49 N, 16 E): fixed dates, so that the same objects are up every time.
func sky() -> void:
	world.set_calendar_month(1)
	world._set_season("winter")
	world._set_weather("clear")
	var state = world.sky_state
	state.sky_mode = "astronomical"
	state.latitude_deg = 49.0
	state.longitude_deg = 16.0
	state.time_mode = "custom"
	state.time.custom_offset_explicit = true
	await frames(5)
	world.set_view_mode(1)
	await ready_3d()
	look(Vector2(720, 470), 9.0, 0.0)
	var mode = world.view_mode
	var explorer = mode._explorer
	var real_sky = mode.view.astronomical_sky
	set_time(2025, 2, 28, 19, 15)
	explorer.enter()
	await frames(5)
	if wanted("constellations"):
		set_time(2025, 1, 29, 21, 0)  # new moon, Orion in the south
		mode._atlas_panel.close()
		explorer.set_markers_mode("off")
		real_sky.set_constellation_lines_mode("all")
		real_sky.set_constellation_art_mode("all")
		# As after a tap on Orion: its picture is highlighted.
		real_sky.set_constellation_style("C")
		real_sky.set_constellation_selected("Ori")
		explorer.az_deg = 180.0
		explorer.el_deg = 37.0
		explorer.fov_deg = 72.0
		explorer.update_camera(0.0)
		await run_for(12.0)  # the day light finishes its fade and the pictures load
		await shot("constellations")
		real_sky.set_constellation_lines_mode("off")
		real_sky.set_constellation_art_mode("selected")
		real_sky.set_constellation_style("B")
		real_sky.set_constellation_selected("")
	if wanted("atlas"):
		set_time(2025, 2, 28, 19, 15)
		explorer.set_markers_mode("names")
		mode._atlas_panel.open()
		explorer.guide().refresh(real_sky, true, true)
		explorer.select_target("planet:jupiter", false)
		explorer.az_deg = 226.0
		explorer.el_deg = 34.0
		explorer.fov_deg = 75.0
		explorer.update_camera(0.0)
		await run_for(6.0)
		await shot("atlas")
	if wanted("telescope"):
		for target in [["telescope", "planet:saturn", 2031, 11, 15, 20, 0], ["telescope-moon", "moon", 2025, 3, 6, 20, 0]]:
			set_time(target[2], target[3], target[4], target[5], target[6])
			mode._atlas_panel.open()
			explorer.guide().refresh(real_sky, true, true)
			explorer.select_target(target[1], false)
			explorer.open_telescope_for_atlas(target[1])
			await run_for(6.0)
			await shot(target[0])
			explorer.handle_go_back()
			await frames(5)
	explorer.exit(true)


## Local civil time in Central Europe (winter time).
func set_time(year: int, month: int, day: int, hour: int, minute: int) -> void:
	world.sky_state.set_custom_datetime(year, month, day, hour, minute, 0.0, 60)
	world._day_auto = true
	world._day_events_key = ""
	world._apply_environment()
	world.view_mode.view.astronomical_sky.snap_to(world.world_state)


func until_crossing_closed() -> void:
	await run_for(3.0)
	for i in 4000:
		await frames(1)
		for train in world._trains:
			for car in train.cars:
				if car.global_position.distance_to(Vector2(1220, 360)) < 60.0: return


func ready_3d() -> void:
	for i in 1800:
		await process_frame
		if world.view_mode.active() and not world.view_mode.preparing: return
	push_error("3D view did not finish preparing")


func run_for(seconds: float) -> void:
	# Fades and lazy loading also advance per frame, so a slow software renderer needs a frame count too.
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	var left := int(seconds * 30.0)
	while Time.get_ticks_msec() < until or left > 0:
		await frames(1)
		left -= 1


func shot(shot_name: String) -> void:
	# Light controls whatever the hour (the automatic look turns dark in the evening).
	world._appearance.dark = false
	world._apply_appearance()
	await frames(2)
	var image := root.get_texture().get_image()
	var error := image.save_png(destination.path_join(shot_name + ".png"))
	print("%s %s %s" % [shot_name, image.get_size(), "OK" if error == OK else "ERROR %d" % error])


func frames(count: int) -> void:
	for i in count:
		await process_frame
		await RenderingServer.frame_post_draw
