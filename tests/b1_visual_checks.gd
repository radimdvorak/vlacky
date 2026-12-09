extends RefCounted
## Maintenance VI-B1 manual visual board (`tools/b1-contact-sheet.ps1`, needs a
## real window): real Godot renders of the same paused world in three variants.
##   REF  the 2D map that never switched to 3D
##   A    the 2D map after a 3D round trip with the B1 fixes off (O1+O2)
##   B    the 2D map after a 3D round trip in production (O1+O2+B1A+B1B+B1C+B1D)
## Scenes: a live playground, a sailing boat with its wake, a closed and an open
## level crossing and a waiting train with its countdown. The playground and the
## boat also get a 3D A/B pair from the same state. The world is built once per
## scene, stepped deterministically once and paused, so REF, A and B show the
## same state; the state values are compared and printed into the board.
##
## The images are composed in a SubViewport (no Python/Pillow needed) and written
## to the given directory, which must stay outside the repository (temp).

const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const ViewMode := preload("res://scripts/view3d/view_mode.gd")
const WorldView := preload("res://scripts/view3d/world_view.gd")
const PlaygroundArt := preload("res://scripts/playground_art.gd")
const BoatArt := preload("res://scripts/boat_art.gd")
const CrossingGeometry := preload("res://scripts/crossing_geometry.gd")
const TrainArt := preload("res://scripts/train_art.gd")
const PerfFixes := preload("res://experiments/view3d/perf_fixes.gd")
const Action := Main.Toolbar.Action

## Screen rectangle of the 2D map crop, centred on the object at (640, 300).
const CROP_2D := Rect2i(320, 60, 640, 480)
## Screen rectangle of the 3D crop, below the top toolbar and above the picker.
const CROP_3D := Rect2i(320, 72, 640, 468)
## The 2D world above the animated bottom toolbar, for the wider pixel check.
const WORLD_RECT := Rect2i(0, 0, 1280, 540)
const SCENES := ["playground", "boat", "crossing_closed", "crossing_open", "waiting_train"]
const SCENES_3D := ["playground", "boat"]
const DIFF_GAIN := 8

const SHEET_MARGIN := 28
const SHEET_LEFT := 360
const SHEET_GAP := 14
const SHEET_CELL := Vector2(480, 360)
const SHEET_HEADER := 128
const SHEET_CAPTION := 46
const SHEET_ROW_GAP := 14
const SHEET_BG := Color("1d232a")
const SHEET_INK := Color("e8eef4")
const SHEET_MUTED := Color("9fb0c0")
const SHEET_ACCENT := Color("7fd0b4")


static func run(t, output: String) -> void:
	DirAccess.make_dir_recursive_absolute(output)
	PerfFixes.reset()
	t.root.canvas_cull_mask = ViewMode.ALL_LAYERS
	var rows: Array = []
	for scene in SCENES:
		rows.append(await _scene(t, output, scene))
	await _sheet(t, output, rows, false)
	await _sheet(t, output, rows, true)
	_report(t, output, rows)
	var world = t._world
	if world != null and world.in_3d():
		await t._leave_to_map(world._toolbar)
	PerfFixes.reset()
	if t.root != null: t.root.canvas_cull_mask = ViewMode.ALL_LAYERS


## Builds one scene, captures REF, A and B and returns the paths, the state and
## the pixel statistics. The world is stepped once before the first snapshot and
## then paused; the round trips must not change any live value.
static func _scene(t, output: String, scene: String) -> Dictionary:
	t._world = await Support.fresh_world(t, t._world)
	var world = t._world
	t.root.canvas_cull_mask = ViewMode.ALL_LAYERS
	world._set_season("summer")
	world._set_evening(false)
	var focus := Vector2(640, 360)
	var zoom := 1.4
	var fixture := {}
	var title := ""
	match scene:
		"playground":
			title = "Hřiště — houpačka, kolotoč, skluzavka"
			world._select_tool(Action.PLAYGROUND)
			world._begin_feature(Vector2(620, 370))
			world._finish_feature()
			world._clear_press()
			var park = world._features.filter(func(feature): return feature.kind == "playground")[0]
			var slots := ["swing", "slide", PlaygroundArt.CAROUSEL_SLOT]
			var colours := [Color("cf825b"), Color("7aa35c"), Color("648fc0")]
			var riders: Array = []
			for i in slots.size():
				var rider := Main.Cargo.new()
				rider.character_kind = "person"
				rider.person_color = colours[i]
				world._cargo_layer.add_child(rider)
				world._cargo.append(rider)
				park.attach(rider, slots[i])
				riders.append(rider)
			park.set_process(false)
			for i in 60: park.step(1.0 / 60.0)
			park.set_process(false)
			park.refresh()
			fixture = {"park": park, "riders": riders, "steps": 60}
			focus = park.position + Vector2(0, -12)
			zoom = 1.7
		"boat":
			title = "Loďka — plavba a vlnky"
			var shore := PackedVector2Array()
			for i in 40: shore.append(Vector2(640, 380) + Vector2.from_angle(TAU * i / 40) * Vector2(210, 140))
			world._streams.lakes = [shore]
			world._streams.refresh()
			world._select_tool(Action.BOAT)
			world._place_boat(Vector2(640, 380))
			var boat = world._boats[0]
			boat.set_process(false)
			boat.toggle_mode()
			for i in 30: boat._process(0.1)
			boat.set_process(false)
			fixture = {"boat": boat, "steps": 30}
			focus = boat.position
			zoom = 2.2
		"crossing_closed", "crossing_open":
			var closed := scene == "crossing_closed"
			title = "Přejezd — zavřeno (závory dole)" if closed else "Přejezd — otevřeno (závory nahoře)"
			var center := Vector2(640, 360)
			var rail := Vector2.from_angle(0.63)
			var track := Main.Track.new()
			track.add_point(center - rail * 500)
			track.add_point(center + rail * 500)
			track.finalize()
			world._track_layer.add_child(track)
			world._tracks.append(track)
			world._network.refresh()
			var roads: Array[PackedVector2Array] = []
			for i in 2:
				var at := center + rail * (i * 400 - 200)
				var axis := rail.rotated(0.5 if i == 0 else -0.8)
				roads.append(PackedVector2Array([at - axis * 200, at + axis * 200]))
			world._roads.replace(roads)
			var crossings: Array = world._roads.crossings
			for crossing in crossings:
				var feature = crossing.feature
				feature.set_process(false)
				feature.approaching = closed
				feature.barrier = 1.0 if closed else 0.0
				feature._clock = 0.25 if closed else 0.0
				feature.queue_redraw()
			var focus_feature = crossings[0].feature
			fixture = {"feature": focus_feature, "count": crossings.size(), "steps": 0}
			focus = focus_feature.global_position
			zoom = 1.8
		"waiting_train":
			title = "Čekající vlak — odpočet"
			var track := Main.Track.new()
			track.add_point(Vector2(200, 430))
			track.add_point(Vector2(1150, 430))
			track.finalize()
			world._track_layer.add_child(track)
			world._tracks.append(track)
			world._network.refresh()
			world._select_tool(Action.STATION)
			world._begin_station_placement(Vector2(550, 320))
			world._finish_station_placement()
			world._clear_press()
			world._select_tool(Action.TRAIN)
			world._place_train(Vector2(400, 430))
			var train = world._trains[0]
			train.set_process(false)
			world.request_train_auto(train.cars[0].get_instance_id())
			var steps := 0
			for i in 2000:
				train._process(0.1)
				steps += 1
				if train.stopped and train._waiting_station != null and train._departure_remaining > 9.9: break
			train.set_process(false)
			train._departure_remaining = 6.5
			train._wait_indicator.queue_redraw()
			fixture = {"train": train, "steps": steps}
			focus = train.cars[0].global_position + Vector2(0, -40)
			zoom = 1.5
	world._select_tool(Action.HAND)
	world._helpers.set_process(false)
	world._walks.set_process(false)
	world._traffic.set_process(false)
	world._smoke.clear()
	world._smoke.set_process(false)
	Support.settle_animations(t)
	world._set_view_anchor(focus, Vector2(640, 300), zoom)
	world.simulation_paused = true
	for i in 4: await t.process_frame

	var state_ref: Dictionary = _state(scene, fixture)
	var ref_image := await _capture(t)
	_save(ref_image, output.path_join("b1-2d-%s-ref.png" % scene))

	# A: the round trip with B1 off. Only O1 and O2 stay on.
	PerfFixes.apply("O1+O2")
	var counters_a_before := _counters(scene)
	await t._enter_prepared_3d(world._toolbar)
	await _force_redraw_3d(t, scene, fixture)
	var counters_a_3d := _counters(scene)
	var image_a3d: Image = null
	if scene in SCENES_3D:
		await _frame_3d(t, world, scene, fixture)
		await _freeze_3d(t, world, scene, fixture)
		image_a3d = await _capture(t)
		_save(image_a3d, output.path_join("b1-3d-%s-a.png" % scene))
		world.view_mode.set_process(true)
	await t._leave_to_map(world._toolbar)
	world.simulation_paused = true
	for i in 3: await t.process_frame
	var counters_a_after := _counters(scene)
	var delta_a_3d := _counter_delta(counters_a_before, counters_a_3d)
	var delta_a_return := _counter_delta(counters_a_3d, counters_a_after)
	var state_a: Dictionary = _state(scene, fixture)
	var image_a := await _capture(t)
	_save(image_a, output.path_join("b1-2d-%s-a.png" % scene))

	# B: the same round trip in production.
	PerfFixes.reset()
	var counters_b_before := _counters(scene)
	await t._enter_prepared_3d(world._toolbar)
	await _force_redraw_3d(t, scene, fixture)
	var counters_b_3d := _counters(scene)
	var image_b3d: Image = null
	if scene in SCENES_3D:
		await _frame_3d(t, world, scene, fixture)
		await _freeze_3d(t, world, scene, fixture)
		image_b3d = await _capture(t)
		_save(image_b3d, output.path_join("b1-3d-%s-b.png" % scene))
		world.view_mode.set_process(true)
	await t._leave_to_map(world._toolbar)
	world.simulation_paused = true
	for i in 3: await t.process_frame
	var counters_b_after := _counters(scene)
	var delta_b_3d := _counter_delta(counters_b_before, counters_b_3d)
	var delta_b_return := _counter_delta(counters_b_3d, counters_b_after)
	var state_b: Dictionary = _state(scene, fixture)
	var image_b := await _capture(t)
	_save(image_b, output.path_join("b1-2d-%s-b.png" % scene))

	var ref_crop: Image = ref_image.get_region(CROP_2D)
	var a_crop: Image = image_a.get_region(CROP_2D)
	var b_crop: Image = image_b.get_region(CROP_2D)
	var stats_ref_a: Dictionary = _diff_stats(ref_crop, a_crop)
	var stats_ref_b: Dictionary = _diff_stats(ref_crop, b_crop)
	var stats_a_b: Dictionary = _diff_stats(a_crop, b_crop)
	var world_ref_a: Dictionary = _diff_stats(ref_image.get_region(WORLD_RECT), image_a.get_region(WORLD_RECT))
	var world_ref_b: Dictionary = _diff_stats(ref_image.get_region(WORLD_RECT), image_b.get_region(WORLD_RECT))
	var full_ref_b: Dictionary = _diff_stats(ref_image, image_b)
	var diff_b: Image = _diff_image(ref_crop, b_crop, DIFF_GAIN)
	_save(diff_b, output.path_join("b1-2d-%s-diff.png" % scene))

	var same_ref_a: bool = _same_state(state_ref, state_a)
	var same_ref_b: bool = _same_state(state_ref, state_b)
	t._check(same_ref_a and same_ref_b,
		"The %s scene keeps the same simulation state in REF, A and B (REF=A %s, REF=B %s)" % [scene, same_ref_a, same_ref_b])
	t._check(stats_ref_a.changed == 0, "The %s 2D crop after the A round trip matches REF" % scene)
	t._check(stats_ref_b.changed == 0, "The %s 2D crop after the production round trip matches REF" % scene)
	t._check(stats_a_b.changed == 0, "The %s 2D crop is identical with B1 off and production" % scene)
	t._check(delta_a_3d.skipped == 0 and delta_a_3d.drawn > 0,
		"With B1 off the %s node draws in the 3D phase (%s)" % [scene, _delta_text(delta_a_3d)])
	t._check(delta_b_3d.skipped > 0 and delta_b_3d.drawn == 0,
		"In production the %s node skips its 3D-phase drawing (%s)" % [scene, _delta_text(delta_b_3d)])
	t._check(delta_b_return.drawn == 1,
		"The %s node redraws exactly once when the map returns (%s)" % [scene, _delta_text(delta_b_return)])

	var row := {
		"scene": scene, "title": title, "state": state_ref, "steps": fixture.steps,
		"state_text": _state_text(scene, state_ref),
		"same": same_ref_a and same_ref_b,
		"ref": output.path_join("b1-2d-%s-ref.png" % scene),
		"a": output.path_join("b1-2d-%s-a.png" % scene),
		"b": output.path_join("b1-2d-%s-b.png" % scene),
		"diff": output.path_join("b1-2d-%s-diff.png" % scene),
		"ref_a": stats_ref_a, "ref_b": stats_ref_b, "a_b": stats_a_b,
		"world_ref_a": world_ref_a, "world_ref_b": world_ref_b, "full_ref_b": full_ref_b,
		"counter_name": _counter_name(scene),
		"a_3d": delta_a_3d, "a_return": delta_a_return,
		"b_3d": delta_b_3d, "b_return": delta_b_return,
	}
	if scene in SCENES_3D:
		var a3d_crop: Image = image_a3d.get_region(CROP_3D)
		var b3d_crop: Image = image_b3d.get_region(CROP_3D)
		var stats_3d: Dictionary = _diff_stats(a3d_crop, b3d_crop)
		var diff_3d: Image = _diff_image(a3d_crop, b3d_crop, DIFF_GAIN)
		_save(diff_3d, output.path_join("b1-3d-%s-diff.png" % scene))
		t._check(stats_3d.changed == 0, "The %s 3D render is identical with B1 off and production" % scene)
		row["a3d"] = output.path_join("b1-3d-%s-a.png" % scene)
		row["b3d"] = output.path_join("b1-3d-%s-b.png" % scene)
		row["diff3d"] = output.path_join("b1-3d-%s-diff.png" % scene)
		row["a_b_3d"] = stats_3d
	return row


## Puts the 3D camera close to the scene's object, the same pose for A and B.
static func _frame_3d(t, world, scene: String, fixture: Dictionary) -> void:
	var view = world.view_mode
	view.view.model_lod_enabled = true
	var at := Vector2.ZERO
	var distance := 10.0
	if scene == "playground":
		at = fixture.park.position + Vector2(0, -10)
		distance = 7.5
	elif scene == "boat":
		at = fixture.boat.position
		distance = 5.0
	view._focus = WorldView.point(at, 0.0)
	view._distance = distance
	view._yaw = -0.75
	view._snap = true
	view._update_camera(0.0)
	for i in 8: await t.process_frame


## The live boat rocks with Time.get_ticks_msec() in WorldView._sync_boats, so two
## captures of the same paused world still differ by that real-time bob. Stop the
## controller's per-frame sync and level the bob, so A and B show the same 3D pose;
## the B1 switches only change the 2D drawing anyway.
static func _freeze_3d(t, world, scene: String, fixture: Dictionary) -> void:
	var view = world.view_mode
	view.set_process(false)
	if scene == "boat":
		var model: Node3D = view.view._boats.get(fixture.boat.get_instance_id())
		if model != null:
			var pivot: Node3D = model.get_meta("pivot")
			if pivot != null:
				pivot.position.y = 0.0
				pivot.rotation.x = 0.0
	for i in 2: await t.process_frame


## Forces one real draw attempt of the scene's live 2D node while the 3D view
## culls it. Without it a paused scene never queues a draw in 3D and the B1
## counters would stay at zero whatever the switch does.
static func _force_redraw_3d(t, scene: String, fixture: Dictionary) -> void:
	match scene:
		"playground":
			fixture.park.refresh()
			fixture.park.set_process(false)
		"boat":
			fixture.boat.queue_redraw()
		"crossing_closed", "crossing_open":
			fixture.feature.queue_redraw()
		"waiting_train":
			fixture.train._wait_indicator.queue_redraw()
	for i in 3: await t.process_frame


## The live drawing counters of the one node watched in this scene.
static func _counters(scene: String) -> Dictionary:
	if scene == "playground":
		return {"drawn": PlaygroundArt.drawn, "skipped": PlaygroundArt.skipped_draws}
	if scene == "boat":
		return {"drawn": BoatArt.drawn, "skipped": BoatArt.skipped_draws}
	if scene == "crossing_closed" or scene == "crossing_open":
		return {"drawn": CrossingGeometry.drawn, "skipped": CrossingGeometry.skipped_draws}
	return {"drawn": TrainArt.drawn, "skipped": TrainArt.skipped_draws}


static func _counter_delta(before: Dictionary, after: Dictionary) -> Dictionary:
	return {"drawn": int(after.drawn) - int(before.drawn), "skipped": int(after.skipped) - int(before.skipped)}


static func _counter_name(scene: String) -> String:
	if scene == "playground": return "PlaygroundArt"
	if scene == "boat": return "BoatArt"
	if scene == "crossing_closed" or scene == "crossing_open": return "CrossingGeometry (kind=crossing)"
	return "TrainArt (_wait_indicator)"


static func _signed(value: int) -> String:
	return ("+%d" % value) if value >= 0 else str(value)


static func _delta_text(delta: Dictionary) -> String:
	return "drawn %s, skipped %s" % [_signed(int(delta.drawn)), _signed(int(delta.skipped))]


static func _counter_short(label: String, in_3d: Dictionary, on_return: Dictionary) -> String:
	return "%s 3D: drawn %s, skip %s; return drawn %s" % [label, _signed(int(in_3d.drawn)), _signed(int(in_3d.skipped)), _signed(int(on_return.drawn))]


static func _capture(t) -> Image:
	for i in 3: await t.process_frame
	await RenderingServer.frame_post_draw
	return t.root.get_texture().get_image()


static func _save(image: Image, path: String) -> void:
	if image == null or image.is_empty():
		push_error("Empty visual render: %s" % path)
		return
	var err := image.save_png(path)
	if err != OK: push_error("Could not save %s (%d)" % [path, err])


static func _state(scene: String, fixture: Dictionary) -> Dictionary:
	if scene == "playground":
		var park = fixture.park
		var slide: float = -1.0
		for rider in fixture.riders:
			if rider.play_slot == "slide": slide = rider.play_progress
		return {
			"swing_angle": park.swing_angle, "swing_speed": park.swing_speed,
			"carousel_angle": park.carousel_angle, "carousel_speed": park.carousel_speed,
			"slide_progress": slide,
		}
	if scene == "boat":
		var boat = fixture.boat
		return {
			"position": boat.position, "rotation": boat.rotation, "speed": boat.speed,
			"wake": boat.wake_visible, "wake_phase": boat.wake_phase, "wake_bend": boat.wake_bend,
			"sailing": boat.sailing(),
		}
	if scene == "crossing_closed" or scene == "crossing_open":
		var feature = fixture.feature
		return {
			"barrier": feature.barrier, "approaching": feature.approaching,
			"clock": feature._clock, "count": fixture.count,
		}
	var train = fixture.train
	return {
		"head": train._head, "remaining": train._departure_remaining,
		"stopped": train.stopped, "station": train._waiting_station != null,
		"count": fixture.steps,
	}


static func _same_state(first: Dictionary, second: Dictionary) -> bool:
	if first.size() != second.size(): return false
	for key in first:
		if not second.has(key): return false
		var a = first[key]
		var b = second[key]
		if a is float:
			if not is_equal_approx(a, b): return false
		elif a is Vector2:
			if not a.is_equal_approx(b): return false
		elif a != b: return false
	return true


static func _state_text(scene: String, state: Dictionary) -> String:
	var lines := PackedStringArray()
	if scene == "playground":
		lines.append("kroky: 60 × 1/60 s, pauza")
		lines.append("swing_angle     %.4f rad" % state.swing_angle)
		lines.append("swing_speed     %.4f" % state.swing_speed)
		lines.append("carousel_angle  %.4f rad" % state.carousel_angle)
		lines.append("carousel_speed  %.4f" % state.carousel_speed)
		lines.append("slide_progress  %.3f" % state.slide_progress)
	elif scene == "boat":
		lines.append("kroky: 30 × 0.1 s, pauza")
		lines.append("position        (%.2f, %.2f)" % [state.position.x, state.position.y])
		lines.append("rotation        %.4f rad" % state.rotation)
		lines.append("speed           %.3f" % state.speed)
		lines.append("wake_visible    %s" % state.wake)
		lines.append("wake_phase      %d" % state.wake_phase)
		lines.append("wake_bend       %.3f" % state.wake_bend)
		lines.append("sailing         %s" % state.sailing)
	elif scene == "crossing_closed" or scene == "crossing_open":
		lines.append("kroky: 0, ručně nastaveno")
		lines.append("barrier         %.3f" % state.barrier)
		lines.append("approaching     %s" % state.approaching)
		lines.append("_clock          %.3f s" % state.clock)
		lines.append("přejezdy        %d" % state.count)
	else:
		lines.append("kroky do zastavení: %d" % state.count)
		lines.append("head            %.3f" % state.head)
		lines.append("_departure_remaining %.3f s" % state.remaining)
		lines.append("stopped         %s" % state.stopped)
		lines.append("wait_station    %s" % state.station)
	return "\n".join(lines)


static func _diff_stats(a: Image, b: Image) -> Dictionary:
	var ia := a.duplicate()
	var ib := b.duplicate()
	ia.convert(Image.FORMAT_RGBA8)
	ib.convert(Image.FORMAT_RGBA8)
	var da: PackedByteArray = ia.get_data()
	var db: PackedByteArray = ib.get_data()
	var size: int = mini(da.size(), db.size())
	var changed := 0
	var max_delta := 0
	var min_x: int = ia.get_width()
	var min_y: int = ia.get_height()
	var max_x := -1
	var max_y := -1
	var width: int = ia.get_width()
	for i in range(0, size, 4):
		var delta := maxi(maxi(absi(int(da[i]) - int(db[i])), absi(int(da[i + 1]) - int(db[i + 1]))), absi(int(da[i + 2]) - int(db[i + 2])))
		if delta > 0:
			changed += 1
			var at: int = i / 4
			var x: int = at % width
			var y: int = at / width
			min_x = mini(min_x, x)
			min_y = mini(min_y, y)
			max_x = maxi(max_x, x)
			max_y = maxi(max_y, y)
		max_delta = maxi(max_delta, delta)
	var pixels: int = maxi(1, size / 4)
	var bbox := Rect2i(0, 0, 0, 0) if max_x < 0 else Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1)
	return {"changed": changed, "pixels": pixels, "max": max_delta, "percent": 100.0 * changed / pixels, "bbox": bbox}


static func _diff_image(a: Image, b: Image, gain: int) -> Image:
	var ia := a.duplicate()
	var ib := b.duplicate()
	ia.convert(Image.FORMAT_RGBA8)
	ib.convert(Image.FORMAT_RGBA8)
	var da: PackedByteArray = ia.get_data()
	var db: PackedByteArray = ib.get_data()
	var out := PackedByteArray()
	out.resize(da.size())
	for i in range(0, da.size(), 4):
		var delta := maxi(maxi(absi(int(da[i]) - int(db[i])), absi(int(da[i + 1]) - int(db[i + 1]))), absi(int(da[i + 2]) - int(db[i + 2])))
		var value := mini(255, delta * gain)
		out[i] = value
		out[i + 1] = value
		out[i + 2] = value
		out[i + 3] = 255
	var image := Image.create(ia.get_width(), ia.get_height(), false, Image.FORMAT_RGBA8)
	image.set_data(ia.get_width(), ia.get_height(), false, Image.FORMAT_RGBA8, out)
	return image


static func _stats_line(label: String, stats: Dictionary) -> String:
	var suffix := "" if stats.changed == 0 else ", bbox %s" % str(stats.bbox)
	return "%s: %d px (%.3f %%), max %d%s" % [label, stats.changed, stats.percent, stats.max, suffix]


static func _report(t, output: String, rows: Array) -> void:
	var lines := PackedStringArray()
	lines.append("VI-B1 visual board")
	lines.append("======================================================================")
	for row in rows:
		lines.append("")
		lines.append("%s  [%s]" % [row.title, row.scene])
		lines.append(row.state_text)
		lines.append("state REF=A=B: %s" % ("ANO" if row.same else "NE"))
		lines.append("čítače %s:" % row.counter_name)
		lines.append("  A: 3D %s; návrat %s" % [_delta_text(row.a_3d), _delta_text(row.a_return)])
		lines.append("  B: 3D %s; návrat %s" % [_delta_text(row.b_3d), _delta_text(row.b_return)])
		lines.append(_stats_line("A - REF", row.ref_a))
		lines.append(_stats_line("B - REF", row.ref_b))
		lines.append(_stats_line("A - B  ", row.a_b))
		lines.append(_stats_line("REF→A svět", row.world_ref_a))
		lines.append(_stats_line("REF→B svět", row.world_ref_b))
		lines.append(_stats_line("REF→B celý", row.full_ref_b))
		if row.has("a_b_3d"):
			lines.append(_stats_line("3D A - B", row.a_b_3d))
	lines.append("")
	lines.append("Čítače jsou rozdíly před/po fázi. Ve 3D fázi se u každé pauznuté scény vynutí")
	lines.append("jeden queue_redraw (refresh/queue_redraw), aby se cesta kresby opravdu spustila.")
	lines.append("A kreslí ve 3D (drawn +1), B kresbu přeskočí (skipped +1) a po návratu kreslí")
	lines.append("právě jednou; A se po návratu nekreslí, protože jeho kresba je už aktuální.")
	lines.append("")
	lines.append("Pixelové rozdíly: výřez 640×480 kolem objektu; „svět“ = 1280×540 nad animovanou spodní lištou.")
	lines.append("Jednotlivé snímky: b1-2d-<scéna>-{ref,a,b,diff}.png a b1-3d-<scéna>-{a,b,diff}.png.")
	lines.append("2D board: %s" % output.path_join("b1-contact-sheet-2d.png"))
	lines.append("3D board: %s" % output.path_join("b1-contact-sheet-3d.png"))
	var text := "\n".join(lines) + "\n"
	FileAccess.open(output.path_join("b1-visual-report.txt"), FileAccess.WRITE).store_string(text)
	print(text)


static func _sheet(t, output: String, rows: Array, three_d: bool) -> void:
	var sheet_rows: Array = rows.filter(func(row): return row.has("a3d")) if three_d else rows
	var columns: int = 3 if three_d else 4
	var cell_w: float = 560.0 if three_d else SHEET_CELL.x
	var cell_h: float = 409.0 if three_d else SHEET_CELL.y
	var width: int = int(SHEET_MARGIN * 2 + SHEET_LEFT + columns * cell_w + (columns - 1) * SHEET_GAP)
	var height: int = int(SHEET_HEADER + sheet_rows.size() * (cell_h + SHEET_CAPTION + SHEET_ROW_GAP) + SHEET_MARGIN)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(width, height)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.disable_3d = true
	viewport.transparent_bg = false
	t.root.add_child(viewport)
	var background := ColorRect.new()
	background.color = SHEET_BG
	background.position = Vector2.ZERO
	background.size = Vector2(width, height)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	viewport.add_child(background)
	var title := "VI-B1 — 3D scéna ze stejného stavu: A (B1 vypnuto) vs B (produkce)" if three_d else "VI-B1 — 2D mapa po návratu z 3D: REF vs A (před) vs B (po)"
	_label(viewport, title, Vector2(SHEET_MARGIN, 16), Vector2(width - 2 * SHEET_MARGIN, 42), 32, SHEET_INK)
	var subtitle := "Stejný svět, stejné deterministické kroky a pauza; REF = 2D bez přepnutí, A = O1+O2 (B1 vypnuto), B = produkce (vše)." if not three_d else "Stejný svět a pauza jako REF; 3D má zastavenou kolébavku lodi (Time), aby rozdíl |A − B| ×%d izoloval B1." % DIFF_GAIN
	_label(viewport, subtitle, Vector2(SHEET_MARGIN, 62), Vector2(width - 2 * SHEET_MARGIN, 26), 18, SHEET_MUTED)
	var headers := ["A: B1 vypnuto", "B: produkce", "|A − B| ×%d" % DIFF_GAIN] if three_d else ["REF: 2D bez 3D", "A: B1 vypnuto", "B: produkce", "|B − REF| ×%d" % DIFF_GAIN]
	for column in columns:
		var x := SHEET_MARGIN + SHEET_LEFT + column * (cell_w + SHEET_GAP)
		_label(viewport, headers[column], Vector2(x, SHEET_HEADER - 42), Vector2(cell_w, 30), 22, SHEET_ACCENT)
	var row_y := SHEET_HEADER
	for row in sheet_rows:
		_label(viewport, row.title, Vector2(SHEET_MARGIN, row_y), Vector2(SHEET_LEFT - 10, 58), 22, SHEET_INK)
		var state_text: String = row.state_text
		state_text += "\nshoda REF=A=B: %s" % ("ANO" if row.same else "NE")
		state_text += "\n" + _stats_line("B−REF", row.ref_b)
		if row.has("a_b_3d"): state_text += "\n" + _stats_line("3D A−B", row.a_b_3d)
		state_text += "\nčítače 3D fáze:"
		state_text += "\n" + _counter_short("A", row.a_3d, row.a_return)
		state_text += "\n" + _counter_short("B", row.b_3d, row.b_return)
		_label(viewport, state_text, Vector2(SHEET_MARGIN, row_y + 60), Vector2(SHEET_LEFT - 10, cell_h - 62), 15, SHEET_MUTED)
		var images: Array = [row.a3d, row.b3d, row.diff3d] if three_d else [row.ref, row.a, row.b, row.diff]
		var crops: Array = [CROP_3D, CROP_3D, CROP_3D] if three_d else [CROP_2D, CROP_2D, CROP_2D, CROP_2D]
		for column in images.size():
			var source := Image.load_from_file(images[column])
			if source == null or source.is_empty(): continue
			var crop: Image = source.get_region(crops[column])
			_thumb(viewport, crop, Vector2(SHEET_MARGIN + SHEET_LEFT + column * (cell_w + SHEET_GAP), row_y), Vector2(cell_w, cell_h))
			var caption := ""
			if three_d:
				caption = ["3D A: B1 vypnuto", "3D B: produkce", "|A − B| ×%d: %d px, max %d" % [DIFF_GAIN, row.a_b_3d.changed, row.a_b_3d.max]][column]
			else:
				caption = ["REF: bez přepnutí do 3D", "A po 3D→2D (B1 vypnuto)", "B po 3D→2D (produkce)", "|B − REF| ×%d: %d px, max %d" % [DIFF_GAIN, row.ref_b.changed, row.ref_b.max]][column]
			_label(viewport, caption, Vector2(SHEET_MARGIN + SHEET_LEFT + column * (cell_w + SHEET_GAP), row_y + cell_h + 6), Vector2(cell_w, SHEET_CAPTION - 8), 17, SHEET_ACCENT if column == images.size() - 1 else SHEET_INK)
		row_y += int(cell_h + SHEET_CAPTION + SHEET_ROW_GAP)
	for i in 3: await t.process_frame
	await RenderingServer.frame_post_draw
	var image: Image = viewport.get_texture().get_image()
	_save(image, output.path_join("b1-contact-sheet-3d.png" if three_d else "b1-contact-sheet-2d.png"))
	viewport.queue_free()
	await t.process_frame


static func _label(parent: Node, text: String, at: Vector2, size: Vector2, font_size: int, colour: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.position = at
	label.size = size
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


static func _thumb(parent: Node, image: Image, at: Vector2, size: Vector2) -> void:
	var texture := ImageTexture.create_from_image(image)
	var rect := TextureRect.new()
	rect.texture = texture
	rect.position = at
	rect.size = size
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rect)
