extends SceneTree
## Character Art VI-A pilot captures (repair round 1): the vertex-shader walk
## cycle in the real game light (`model_lod_enabled = true`, walk switch on),
## as frame sequences the caller encodes to MP4/GIF with ffmpeg. Raw PNGs stay
## in `--out`.
##
##   godot --path . --rendering-driver opengl3 --script res://tools/character_walk_capture.gd -- \
##     --out=%TEMP%\vlacky-cha6-media\frames            (detail clips, empty ground)
##   ... --fixture                                       (overhead/group/AB + step
##                                                      variant in the regular village)
##   ... --variant-side                                  (short-step side detail)
##   ... --contact / --ab-only [--ab-noshadow] / --lod-ladder
##   godot --headless ... --measure                      (cache + sync CPU)
##   godot --path . --rendering-driver opengl3 ... --measure-frame
##                                                       (full frames in the village)
##
## The walk material now lands on an instance only while it walks or settles;
## the phase comes from the pose DTO. The shorter-step variant (0.28 m) is a
## tool-only override of the swing from tool-tracked distance.
const PersonWalk := preload("res://scripts/view3d/person_walk.gd")
const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const View := preload("res://scripts/view3d/world_view.gd")
const Fixtures := preload("res://experiments/view3d/fixtures.gd")
const Outfits := preload("res://scripts/person_outfits.gd")
const ViewportSize := Vector2i(640, 400)
const WALK_SPEED := 70.0
const VARIANT_STEP := 0.28

var _out := ""
var _world
var _view
var _viewport: SubViewport
var _failed := false
## VI-B village videos: walk request forced at view build time ("" = the
## setup's own default). Runtime switches between clips use `_set_walk_mode`.
var _vi_b_request := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): _out = arg.trim_prefix("--out=")
	if _out.is_empty():
		push_error("Missing --out=<directory>")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	var args := OS.get_cmdline_user_args()
	if "--measure" in args:
		await _measure()
		quit(1 if _failed else 0)
		return
	if DisplayServer.get_name() == "headless":
		push_error("Walk captures require a real renderer.")
		quit(1)
		return
	AudioServer.set_bus_mute(0, true)
	if "--measure-frame" in args:
		await _measure_frame()
		_teardown()
		quit(1 if _failed else 0)
		return
	if "--measure-rigid" in args:
		await _measure_rigid()
		_teardown()
		quit(1 if _failed else 0)
		return
	if "--measure-vi-b" in args:
		await _measure_vi_b()
		_teardown()
		quit(1 if _failed else 0)
		return
	if "--vi-b-videos" in args:
		await _setup_plain()
		await _vi_b_videos()
		print("CAPTURE vi-b-videos done failed=", _failed)
		_teardown()
		quit(1 if _failed else 0)
		return
	if "--vi-b-village-rigid" in args:
		_vi_b_request = "rigid"
		await _setup_fixture()
		await _clip_village_long()
		print("CAPTURE vi-b-village-rigid done failed=", _failed)
		_teardown()
		quit(1 if _failed else 0)
		return
	if "--vi-b-village" in args:
		await _setup_fixture()
		await _clip_village_long()
		print("CAPTURE vi-b-village done failed=", _failed)
		_teardown()
		quit(1 if _failed else 0)
		return
	if "--measure-rigid-shadow" in args:
		await _measure_rigid_shadow()
		_teardown()
		quit(1 if _failed else 0)
		return
	if "--measure-gait" in args:
		await _measure_gait()
		_teardown()
		quit(1 if _failed else 0)
		return
	if "--a2-shadow-side" in args:
		await _setup_plain()
		await _a2_shadow_side()
		print("CAPTURE a2-shadow-side done failed=", _failed)
		_teardown()
		quit(1 if _failed else 0)
		return
	if "--a2-shadow-overhead" in args:
		await _setup_fixture()
		await _a2_shadow_overhead()
		print("CAPTURE a2-shadow-overhead done failed=", _failed)
		_teardown()
		quit(1 if _failed else 0)
		return
	if "--a2-video" in args:
		await _setup_plain()
		await _a2_video()
		print("CAPTURE a2-video done failed=", _failed)
		_teardown()
		quit(1 if _failed else 0)
		return
	if "--a2-overhead" in args:
		await _setup_fixture()
		await _a2_overhead()
		print("CAPTURE a2-overhead done failed=", _failed)
		_teardown()
		quit(1 if _failed else 0)
		return
	if "--a3-video" in args:
		await _setup_plain()
		await _a3_video()
		print("CAPTURE a3-video done failed=", _failed)
		_teardown()
		quit(1 if _failed else 0)
		return
	if "--a3-sheets" in args:
		await _setup_plain()
		await _a3_sheets()
		print("CAPTURE a3-sheets done failed=", _failed)
		_teardown()
		quit(1 if _failed else 0)
		return
	if "--a3-overhead" in args:
		await _setup_fixture()
		await _a3_overhead()
		print("CAPTURE a3-overhead done failed=", _failed)
		_teardown()
		quit(1 if _failed else 0)
		return
	if "--v2-village" in args:
		await _setup_fixture()
		await _clip_village_long()
		print("CAPTURE v2-village done failed=", _failed)
		_teardown()
		quit(1 if _failed else 0)
		return
	if "--fixture" in args:
		await _setup_fixture()
		await _clip_overhead()
		await _clip_group_fixture()
		await _capture_ab(Vector2(700, 565))
		await _clip_overhead_variant()
		await _clip_group_variant()
		print("CAPTURE fixture done failed=", _failed)
		_teardown()
		quit(1 if _failed else 0)
		return
	await _setup_plain()
	if "--variant-side" in args:
		await _clip_walk("walk-variant-side", 0, Color("cf825b"), "side", 300.0, Vector2(600, 700), VARIANT_STEP)
		print("CAPTURE variant-side done failed=", _failed)
		_teardown()
		quit(1 if _failed else 0)
		return
	if "--contact" in args:
		await _capture_contact()
		print("CAPTURE contact done failed=", _failed)
		_teardown()
		quit(1 if _failed else 0)
		return
	if "--vi-b-pierce" in args:
		# Repair round: explicit narrow-hem / skirt / coat pairs (incl.
		# look 17 and autumn dress 3), both stride extremes (phase 0 and
		# 1.0) plus quarters 0.25/0.75 and passing 0.5, both techniques.
		await _vi_b_boards("vi-b-pierce", [], [], [0], ["shader", "rigid"], [0.0, 0.25, 0.5, 0.75, 1.0],
			[[0, 0], [0, 4], [1, 0], [1, 3], [7, 0], [8, 0], [9, 0], [9, 3], [17, 0], [17, 3], [2, 0], [2, 4], [6, 0]])
		print("CAPTURE vi-b-pierce done failed=", _failed)
		_teardown()
		quit(1 if _failed else 0)
		return
	if "--vi-b-boards" in args:
		await _vi_b_boards("vi-b-boards", range(18), [-1], [0, 1], ["shader", "rigid"], [0.0, 0.5])
		print("CAPTURE vi-b-boards done failed=", _failed)
		_teardown()
		quit(1 if _failed else 0)
		return
	if "--ab-only" in args:
		await _capture_ab()
		print("CAPTURE ab-only done failed=", _failed)
		_teardown()
		quit(1 if _failed else 0)
		return
	if "--lod-ladder" in args:
		await _capture_lod_ladder()
		print("CAPTURE lod-ladder done failed=", _failed)
		_teardown()
		quit(1 if _failed else 0)
		return
	if "--v2" in args:
		# Tuning round clips: long side walk at the recommended 0.35 m step,
		# the three step variants for the joint comparison video, a real
		# turning route (standing -> walk -> turn -> stop), dress and winter.
		await _clip_walk("v2-side-035", 0, Color("cf825b"), "side", 1200.0, Vector2(600, 700), 0.35)
		await _clip_walk("v2-variant-028", 0, Color("cf825b"), "side", 1200.0, Vector2(600, 700), 0.28)
		await _clip_walk("v2-variant-044", 0, Color("cf825b"), "side", 1200.0, Vector2(600, 700), 0.0)
		await _clip_walk("v2-dress", 2, Color("648fc0"), "side", 300.0, Vector2(600, 700))
		await _clip_turn()
		_world._set_season("winter")
		await _view.rebuild(_world.world_state)
		_view.sync()
		await _settle()
		await _clip_walk("v2-winter", 0, Color("cf825b"), "side", 300.0, Vector2(600, 700))
		print("CAPTURE v2 done failed=", _failed)
		_teardown()
		quit(1 if _failed else 0)
		return
	await _clip_walk("walk-front", 0, Color("cf825b"), "front", 300.0)
	await _clip_walk("walk-side", 0, Color("cf825b"), "side", 300.0)
	await _clip_walk("walk-threequarter", 0, Color("cf825b"), "threequarter", 300.0)
	await _clip_start_stop()
	await _clip_walk("walk-dress", 2, Color("648fc0"), "side", 300.0, Vector2(600, 700))
	_world._set_season("winter")
	await _view.rebuild(_world.world_state)
	_view.sync()
	await _settle()
	await _clip_walk("walk-winter", 0, Color("cf825b"), "side", 300.0, Vector2(600, 700))
	print("CAPTURE done failed=", _failed)
	_teardown()
	quit(1 if _failed else 0)


func _teardown() -> void:
	if is_instance_valid(_view): _view.queue_free()
	if is_instance_valid(_world): _world.queue_free()
	if is_instance_valid(_viewport): _viewport.queue_free()


func _setup_plain() -> void:
	_world = await Support.fresh_world(self, null)
	_world.automatic_updates_enabled = false
	_world.set_simulation_paused(true)
	_world._soundscape.set_enabled(false)
	_world._set_appearance("light")
	_world._set_evening(false)
	_world._set_weather("clear")
	_world._set_season("summer")
	await _make_view(true)
	_add_ground_line()


## Thin dark strip on the surface along the walk lane (top at y≈0), so side
## shots show the exact ground level and foot contact at a glance.
func _add_ground_line() -> void:
	var line := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(27.0, 0.008, 0.05)
	line.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.42, 0.15, 0.11)
	mat.roughness = 1.0
	line.material_override = mat
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	line.position = Vector3(24.0, 0.004, 14.25)
	_view.add_child(line)


func _setup_fixture() -> void:
	_world = await Support.fresh_world(self, null)
	_world.automatic_updates_enabled = false
	_world.set_simulation_paused(true)
	_world._soundscape.set_enabled(false)
	_world._set_appearance("light")
	_world._set_evening(false)
	_world._set_weather("clear")
	_world._set_season("summer")
	Fixtures.populate(_world, "regular")
	await _make_view(true)


func _make_view(walk_on: bool) -> void:
	_viewport = SubViewport.new()
	_viewport.size = ViewportSize
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.own_world_3d = true
	root.add_child(_viewport)
	_view = View.new()
	_view.options.person_walk_request = _vi_b_request if _vi_b_request != "" else ("shader" if walk_on else "off")
	if "--ab-matte-off" in OS.get_cmdline_user_args():
		_view.matte_lighting = false
	_view.model_lod_enabled = true
	_viewport.add_child(_view)
	await process_frame
	await _view.rebuild(_world.world_state)
	_view.sync()
	await _settle()


func _settle(frames := 4) -> void:
	for i in frames:
		await process_frame
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw


## One person on the cargo layer, optionally walking east at the game speed.
func _person(look: int, color: Color, at: Vector2, walk_to := Vector2.INF) -> Main.Cargo:
	var item := Main.Cargo.new()
	item.character_kind = "person"
	item.person_color = color
	item.look = look
	_world._cargo_layer.add_child(item)
	_world._cargo.append(item)
	item.place(_world._cargo_layer, at, false)
	if walk_to.is_finite():
		item.walk_to(walk_to, at.distance_to(walk_to) / WALK_SPEED)
	return item


func _drop(items: Array) -> void:
	for item in items:
		if is_instance_valid(item):
			_world._cargo.erase(item)
			item.queue_free()
	_view.sync()
	await _settle(2)


## Tracking camera offset per shot kind, in the walker's own frame (x =
## facing, z = side), plus the aim height above the feet.
func _shot_offset(kind: String) -> Array:
	match kind:
		"front":
			return [Vector3(1.7, 0.38, 0.0), 0.26]
		"threequarter":
			return [Vector3(1.25, 0.75, 1.25), 0.24]
		"village":
			return [Vector3(0.0, 2.6, 3.4), 0.1]
		"overhead":
			return [Vector3.ZERO, 0.0]
		_:
			return [Vector3(0.15, 0.38, 1.9), 0.26]


## Captures every second process frame while the figures walk; returns the
## frame count. With `variant_step` > 0 the swing is overridden tool-side
## from tool-tracked ground distance at that step length (the DTO phase
## keeps its 0.44 m stride). The camera tracks the focus figure (overhead
## keeps a fixed game-like offset in world space).
func _capture_frames(name: String, items: Array, focus: Main.Cargo, kind: String, delay := 0.0, seconds := 0.0, variant_step := 0.0) -> int:
	var dir := _out.path_join(name)
	DirAccess.make_dir_recursive_absolute(dir)
	var offset: Array = _shot_offset(kind)
	var total := seconds
	if total <= 0.0:
		total = 0.2
	var elapsed := 0.0
	var frame := 0
	var saved := 0
	var lod0 := 0
	var lod1 := 0
	var lod2 := 0
	var last_now := Time.get_ticks_msec()
	var variant_dist := {}
	var variant_last := {}
	var variant_strength := {}
	while elapsed < total:
		await process_frame
		var now := Time.get_ticks_msec()
		var frame_dt := clampf((now - last_now) / 1000.0, 0.0, 0.1)
		elapsed += frame_dt
		last_now = now
		_view.sync()
		if elapsed < delay:
			continue
		_view.model_lod.update(720.0)
		if not _view.payloads.has(focus.get_instance_id()):
			push_error("Capture %s lost its model" % name)
			_failed = true
			break
		var model: Node3D = _view.payloads[focus.get_instance_id()]
		if variant_step > 0.0:
			_apply_variant(items, variant_step, frame_dt, variant_dist, variant_last, variant_strength)
		var feet := model.global_position
		var basis := model.global_basis
		if kind == "overhead":
			_view.camera.global_position = feet + Vector3(0.0, 5.2, 3.4)
			_view.camera.look_at(feet + Vector3(0.0, 0.1, 0.0), Vector3.UP)
		else:
			var off: Vector3 = offset[0]
			_view.camera.global_position = feet + basis * off
			_view.camera.look_at(feet + Vector3(0.0, float(offset[1]), 0.0), Vector3.UP)
		_view.camera.fov = 45.0
		await RenderingServer.frame_post_draw
		frame += 1
		if frame % 2 != 0:
			continue
		var lod: int = int(model.get_meta("lod_level", 0))
		if lod == 0: lod0 += 1
		elif lod == 1: lod1 += 1
		else: lod2 += 1
		var image: Image = _viewport.get_texture().get_image()
		image.save_png(dir.path_join("frame_%04d.png" % saved))
		saved += 1
	print("CLIP %s frames=%d lod0=%d lod1=%d lod2=%d" % [name, saved, lod0, lod1, lod2])
	return saved


## Tool-only shorter-step swing: distance is tracked from the payload models
## between frames and the phase re-derived at `step` metres per step, with
## the same ramp rates as the helper. Overrides whatever the helper sent.
func _apply_variant(items: Array, step: float, dt: float, dists: Dictionary, lasts: Dictionary, strengths: Dictionary) -> void:
	for item in items:
		if not is_instance_valid(item) or not _view.payloads.has(item.get_instance_id()):
			continue
		var model: Node3D = _view.payloads[item.get_instance_id()]
		var key: int = item.get_instance_id()
		var pos := model.global_position
		if lasts.has(key):
			dists[key] = float(dists.get(key, 0.0)) + pos.distance_to(lasts[key])
		lasts[key] = pos
		var strength: float = strengths.get(key, 0.0)
		var target := 1.0 if item.is_walking_route() else 0.0
		var rate := 3.0 if target > strength else 4.5
		strength = move_toward(strength, target, rate * dt)
		strengths[key] = strength
		var instance: MeshInstance3D = model.get_child(0)
		instance.material_override = _view.person_walk_material(true)
		instance.set_instance_shader_parameter("walk_swing", strength * cos(float(dists.get(key, 0.0)) / step * PI))


## One tracking walk of `length` world units east from `start`.
func _clip_walk(name: String, look: int, color: Color, kind: String, length: float, start := Vector2(600, 700), variant_step := 0.0) -> void:
	var target := start + Vector2(length, 0)
	var item := _person(look, color, start, target)
	_view.sync()
	await _settle(2)
	await _capture_frames(name, [item], item, kind, 0.15, length / WALK_SPEED + 0.3, variant_step)
	_drop([item])


## Standing beat, walk, standing beat: shows the strength ramp up and the
## limbs settling back to neutral when the figure stops.
func _clip_start_stop() -> void:
	var start := Vector2(600, 700)
	var target := start + Vector2(210, 0)
	var item := _person(0, Color("cf825b"), start)
	_view.sync()
	await _settle(2)
	await _capture_frames("walk-start-stop", [item], item, "side", 0.0, 0.6)
	item.walk_to(target, start.distance_to(target) / WALK_SPEED)
	await _capture_frames("walk-start-stop-cont", [item], item, "side", 0.0, 3.0 + 1.2)
	_drop([item])


## Standing beat, then a real turning route (east leg, turn, diagonal leg,
## stop) in three-quarter tracking; encoded concatenated at the end.
func _clip_turn() -> void:
	var start := Vector2(600, 700)
	var corner := start + Vector2(490, 0)
	var end := corner + Vector2(300, -430)
	var item := _person(0, Color("cf825b"), start)
	_view.sync()
	await _settle(2)
	await _capture_frames("v2-turn-stand", [item], item, "side", 0.0, 1.2)
	var leg1 := start.distance_to(corner) / WALK_SPEED
	var leg2 := corner.distance_to(end) / WALK_SPEED
	item.walk_to(corner, leg1, func() -> void:
		item.walk_to(end, leg2))
	await _capture_frames("v2-turn", [item], item, "threequarter", 0.0, leg1 + leg2 + 1.2)
	_drop([item])


## Long overhead movement of several figures through the regular village.
func _clip_village_long() -> void:
	# East-bank meadow only (the river band around x=1000-1100 stays clear).
	var specs := [
		[1250, 565, 2450, 640], [1350, 610, 2350, 500], [1450, 660, 2500, 700],
		[1550, 540, 2400, 760], [1300, 700, 2400, 560], [1650, 600, 2600, 480],
	]
	var people: Array = []
	for i in specs.size():
		var s: Array = specs[i]
		people.append(_person(i % 18, Color("cf825b") if i % 2 == 0 else Color("648fc0"),
			Vector2(s[0], s[1]), Vector2(s[2], s[3])))
	_view.sync()
	await _settle(2)
	await _capture_frames("v2-village", people, people[0], "overhead", 0.15, 17.4)
	_drop(people)


## Overhead game view in the regular village (fixture world, real light).
func _clip_overhead() -> void:
	var start := Vector2(700, 565)
	var item := _person(0, Color("cf825b"), start, start + Vector2(200, 0))
	_view.sync()
	await _settle(2)
	await _capture_frames("walk-overhead", [item], item, "overhead", 0.15, 200.0 / WALK_SPEED + 0.3)
	_drop([item])


func _clip_overhead_variant() -> void:
	var start := Vector2(700, 565)
	var item := _person(0, Color("cf825b"), start, start + Vector2(200, 0))
	_view.sync()
	await _settle(2)
	await _capture_frames("walk-variant-overhead", [item], item, "overhead", 0.15, 200.0 / WALK_SPEED + 0.3, VARIANT_STEP)
	_drop([item])


func _group_items() -> Array:
	var looks := [0, 2, 4, 6, 10]
	var colors := [Color("cf825b"), Color("648fc0"), Color("7a5c8f"), Color("d8a441"), Color("3f6f8a")]
	var items: Array = []
	for i in looks.size():
		var start := Vector2(700 + i * 34, 552 + (i % 2) * 24)
		items.append(_person(looks[i], colors[i], start, start + Vector2(200, 0)))
	return items


## Five figures in a loose group in the village, tracked on the middle one.
func _clip_group_fixture() -> void:
	var items := _group_items()
	_view.sync()
	await _settle(2)
	await _capture_frames("walk-group", items, items[2], "village", 0.15, 200.0 / WALK_SPEED + 0.3)
	_drop(items)


func _clip_group_variant() -> void:
	var items := _group_items()
	_view.sync()
	await _settle(2)
	await _capture_frames("walk-variant-group", items, items[2], "village", 0.15, 200.0 / WALK_SPEED + 0.3, VARIANT_STEP)
	_drop(items)


## Same mid-stride pose three ways: animated (helper-driven), walk material at
## swing exactly 0, and the plain vertex material. The last two are diffed
## whole-frame and inside the model+shadow mask (against an empty-background
## capture). `--ab-noshadow` also renders the pair with sun and fake shadows
## off. Works in the plain and the fixture world (camera follows the figure).
func _capture_ab(start := Vector2(600, 700)) -> void:
	var no_shadow := "--ab-noshadow" in OS.get_cmdline_user_args()
	if no_shadow:
		_view.sun.shadow_enabled = false
		_view.fake_shadows = false
		_view.fake_shadows_visible = false
	var item := _person(0, Color("cf825b"), start, start + Vector2(300, 0))
	_view.sync()
	await _settle(2)
	for i in 90:
		await process_frame
		_view.sync()
	var model: Node3D = _view.payloads[item.get_instance_id()]
	var instance: MeshInstance3D = model.get_child(0)
	var feet := model.global_position
	_view.camera.global_position = feet + Vector3(0.2, 0.42, 2.0)
	_view.camera.look_at(feet + Vector3(0.0, 0.26, 0.0), Vector3.UP)
	_view.camera.fov = 45.0
	_view.model_lod.update(720.0, true)
	_view.sync()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var animated: Image = _viewport.get_texture().get_image()
	animated.save_png(_out.path_join("ab-animated.png"))
	print("ABPIX animated swing_param=%s walk_material=%s" % [
		instance.get_instance_shader_parameter("walk_swing"),
		instance.material_override == _view.person_walk_material(true)])
	item.walk_to(item.position, 10.0)
	instance.material_override = _view.person_walk_material(true)
	instance.set_instance_shader_parameter("walk_swing", 0.0)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var static_walk: Image = _viewport.get_texture().get_image()
	static_walk.save_png(_out.path_join("ab-static-walkmat.png"))
	instance.material_override = _view.vertex_material()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var plain: Image = _viewport.get_texture().get_image()
	plain.save_png(_out.path_join("ab-static-plain.png"))
	var changed := 0
	var max_delta := 0
	var da: PackedByteArray = static_walk.get_data()
	var db: PackedByteArray = plain.get_data()
	for i in mini(da.size(), db.size()):
		var d: int = absi(int(da[i]) - int(db[i]))
		if d > 0:
			changed += 1
			max_delta = maxi(max_delta, d)
	print("ABPIX diff swing0-vs-plain changed_bytes=%d max_delta=%d total=%d noshadow=%s" % [changed, max_delta, da.size(), no_shadow])
	instance.visible = false
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var bg: Image = _viewport.get_texture().get_image()
	instance.visible = true
	if no_shadow:
		_view.sun.shadow_enabled = true
		_view.fake_shadows = true
		_view.fake_shadows_visible = true
	var dbg: PackedByteArray = bg.get_data()
	var mask_changed := 0
	var mask_max := 0
	var mask_px := 0
	for px in range(0, mini(da.size(), db.size()), 4):
		var in_mask := false
		for c in 3:
			if da[px + c] != dbg[px + c] or db[px + c] != dbg[px + c]:
				in_mask = true
				break
		if not in_mask:
			continue
		mask_px += 1
		for c in 3:
			var d2: int = absi(int(da[px + c]) - int(db[px + c]))
			if d2 > 0:
				mask_changed += 1
				mask_max = maxi(mask_max, d2)
	print("ABMASK changed_in_mask=%d max_delta=%d mask_pixels=%d noshadow=%s" % [mask_changed, mask_max, mask_px, no_shadow])
	var both := Image.create(animated.get_width() * 2 + 8, animated.get_height(), false, Image.FORMAT_RGBA8)
	both.fill(Color(0.2, 0.2, 0.2))
	both.blit_rect(animated, Rect2i(0, 0, animated.get_width(), animated.get_height()), Vector2i.ZERO)
	both.blit_rect(static_walk, Rect2i(0, 0, static_walk.get_width(), static_walk.get_height()), Vector2i(animated.get_width() + 8, 0))
	both.save_png(_out.path_join("ab-compare.png"))
	_drop([item])


## Still frames at the three real LOD levels of a mid-swing pose: search the
## camera distance that lands each level, so the ladder is measured, not assumed.
func _capture_lod_ladder() -> void:
	var item := _person(0, Color("cf825b"), Vector2(600, 700), Vector2(900, 700))
	_view.sync()
	await _settle(2)
	# Walk to mid-stride at full strength; the route keeps running (a
	# zero-length walk no longer reads as walking) and each still stamps
	# the walk swing for the current DTO phase right before capture.
	for i in 90:
		await process_frame
		_view.sync()
	var model: Node3D = _view.payloads[item.get_instance_id()]
	var feet := model.global_position
	for want in [0, 1, 2]:
		var got := -1
		var dist_used := 0.0
		for dist in [1.9, 2.6, 3.6, 5.0, 7.0, 10.0, 14.0, 20.0, 28.0]:
			_view.camera.global_position = feet + Vector3(0.35, 0.42, dist)
			_view.camera.look_at(feet + Vector3(0.0, 0.26, 0.0), Vector3.UP)
			_view.camera.fov = 45.0
			_view.model_lod.update(720.0, true)
			_view.sync()
			got = int(model.get_meta("lod_level", -1))
			dist_used = dist
			if got == want:
				break
		# Re-fetch: LOD assignments and settle swaps replace the instance.
		var instance: MeshInstance3D = model.get_child(0)
		if want < 2:
			instance.material_override = _view.person_walk_material(true)
			instance.set_instance_shader_parameter("walk_swing", PersonWalk.swing_for_distance(item.walk_distance_now(), 1.0))
		await RenderingServer.frame_post_draw
		var image: Image = _viewport.get_texture().get_image()
		image.save_png(_out.path_join("lod%d.png" % want))
		print("LOD still want=%d got=%d dist=%.1f walk_material=%s swing_param=%s" % [
			want, got, dist_used, instance.material_override == _view.person_walk_material(true),
			instance.get_instance_shader_parameter("walk_swing")])
		if got != want:
			_failed = true
	_drop([item])


## Every catalogue look in summer and winter dress at maximum stride
## (swing 1.0 = DTO phase 0 at full strength): one still per look x dress.
func _capture_contact() -> void:
	var dir := _out.path_join("contact")
	DirAccess.make_dir_recursive_absolute(dir)
	var instance := MeshInstance3D.new()
	_viewport.add_child(instance)
	_view.camera.global_position = Vector3(0.12, 0.34, 1.35)
	_view.camera.look_at(Vector3(0.0, 0.27, 0.0), Vector3.UP)
	_view.camera.fov = 40.0
	for look in 18:
		for dress in [0, 4]:
			var entry: Dictionary = _view.model_lod.mesh("person", Color("cf825b"), 0, look, dress)
			instance.mesh = entry.mesh
			instance.material_override = _view.person_walk_material(true)
			instance.set_instance_shader_parameter("walk_swing", 1.0)
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var image: Image = _viewport.get_texture().get_image()
			image.save_png(dir.path_join("look%02d-dress%d.png" % [look, dress]))
	print("CONTACT captured 36 stills")
	instance.queue_free()


## Pose stub for driving the production `PersonWalk` helper on a board
## figure (rigid technique): the helper reads only kind/id/walking/walk_distance.
class ViBPose extends RefCounted:
	var kind := "person"
	var id := 99001
	var walking := true
	var walk_distance := 0.0


## VI-B boards: stills of every requested look x normalized dress x LOD x
## technique (shader / rigid) x view (front/back/side/threequarter) x gait
## phase (0 = stride extreme, 0.5 = passing), posed through the production
## paths (shader uniform; rigid via the production helper). Dress -1 means
## every normalized dress of the look. Figures stand at the viewport origin
## on a plain ground disc; capture only, never in the game.
func _vi_b_boards(dir_name: String, looks: Array, dresses: Array, lods: Array, techs: Array, phases: Array, combos: Array = []) -> void:
	var dir := _out.path_join(dir_name)
	DirAccess.make_dir_recursive_absolute(dir)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(6.0, 6.0)
	ground.mesh = plane
	var ground_mat := StandardMaterial3D.new()
	ground_mat.albedo_color = Color(0.55, 0.62, 0.5)
	ground_mat.roughness = 1.0
	ground.material_override = ground_mat
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ground.position = Vector3(0.0, -0.001, 0.0)
	_viewport.add_child(ground)
	var views := {
		"front": Vector3(1.45, 0.36, 0.0),
		"back": Vector3(-1.45, 0.36, 0.0),
		"side": Vector3(0.12, 0.34, 1.45),
		"threequarter": Vector3(1.1, 0.58, 1.1),
	}
	_view.camera.fov = 40.0
	var saved := 0
	var look_dress_pairs: Array = combos
	if look_dress_pairs.is_empty():
		for look in looks:
			var dress_list: Array = dresses
			if dresses.size() == 1 and int(dresses[0]) == -1:
				var seen := {}
				for d in [0, 1, 2, 3, 4, 5, 6]:
					seen[_normalized_dress(int(look), d)] = true
				dress_list = seen.keys()
			for dress in dress_list:
				look_dress_pairs.append([int(look), int(dress)])
	for pair in look_dress_pairs:
		var look: int = int(pair[0])
		var dress: int = int(pair[1])
		if true:
			for lod in lods:
				for tech in techs:
					var built := _vi_b_build(int(look), int(dress), int(lod), String(tech))
					if built.is_empty():
						_failed = true
						continue
					for phase in phases:
						_vi_b_pose(built, String(tech), float(phase))
						for view_name in views.keys():
							_view.camera.global_position = views[view_name]
							_view.camera.look_at(Vector3(0.0, 0.27, 0.0), Vector3.UP)
							await RenderingServer.frame_post_draw
							await RenderingServer.frame_post_draw
							var image: Image = _viewport.get_texture().get_image()
							image.save_png(dir.path_join("look%02d-dress%d-lod%d-%s-%s-phase%.2f.png" % [
								int(look), int(dress), int(lod), String(tech), String(view_name), float(phase)]))
							saved += 1
					built["model"].queue_free()
					await process_frame
	print("VI_B_BOARDS %s saved=%d failed=%s" % [dir_name, saved, str(_failed)])


func _normalized_dress(look: int, dress: int) -> int:
	return Outfits.normalize_dress(look, dress)


## One board figure: shader = plain instance with the walk material forced
## (desktop capture opt-in); rigid = model driven by a fresh production
## `PersonWalk` helper at full strength. Returns {model, helper, pose, instance}.
func _vi_b_build(look: int, dress: int, lod: int, tech: String) -> Dictionary:
	var entry: Dictionary = _view.model_lod.mesh("person", Color("cf825b"), lod, look, dress)
	var model := Node3D.new()
	model.set_meta("lod_level", lod)
	_viewport.add_child(model)
	var instance := MeshInstance3D.new()
	instance.mesh = entry.mesh
	model.add_child(instance)
	var helper = null
	var pose = null
	if tech == "rigid":
		helper = PersonWalk.new()
		pose = ViBPose.new()
		instance.material_override = _view.vertex_material()
		helper.update(pose, model, 1.0, true, null, _view.vertex_material(), false, PersonWalk.TECHNIQUE_RIGID)
		if not helper.is_holder(pose.id):
			push_error("VI-B board rigid attach failed look=%d dress=%d lod=%d" % [look, dress, lod])
			model.queue_free()
			return {}
	else:
		instance.material_override = _view.person_walk_material(true)
	return {"model": model, "instance": instance, "helper": helper, "pose": pose}


## Pose a board figure at a gait phase (in steps): distance = phase * stride,
## so the shared `swing_for_distance` gives the production swing value.
func _vi_b_pose(built: Dictionary, tech: String, phase: float) -> void:
	var dist := phase * PersonWalk.STRIDE_3D
	if tech == "rigid":
		var pose = built["pose"]
		pose.walk_distance = dist
		built["helper"].update(pose, built["model"], 0.0, true, null, _view.vertex_material(), false, PersonWalk.TECHNIQUE_RIGID)
	else:
		var instance: MeshInstance3D = built["instance"]
		instance.material_override = _view.person_walk_material(true)
		instance.set_instance_shader_parameter("walk_swing", PersonWalk.swing_for_distance(dist, 1.0))


## `--measure`: cache bytes and sync cost with the switch off vs on, standing
## and walking, at 20 and 90 figures. Alternates off/on/on/off.
func _measure() -> void:
	_world = await Support.fresh_world(self, null)
	_world.automatic_updates_enabled = false
	_world.set_simulation_paused(true)
	_view = View.new()
	_view.model_lod_enabled = true
	root.add_child(_view)
	await _view.rebuild(_world.world_state)
	_view.sync()
	for walk_on in [false, true]:
		_measure_cache(walk_on)
	var people: Array = []
	for i in 20:
		people.append(_person(i % 18, Color("cf825b"), Vector2(200 + (i % 10) * 30, 300 + (i / 10) * 40)))
	_view.sync()
	await _settle(2)
	_measure_syncs("stand20")
	for i in range(20, 90):
		people.append(_person(i % 18, Color("648fc0"), Vector2(200 + (i % 14) * 26, 380 + (i / 14) * 34)))
	_view.sync()
	await _settle(2)
	_measure_syncs("stand90")
	for item in people:
		item.walk_to(item.position + Vector2(4000, 0), 4000.0 / WALK_SPEED)
	var focus: Vector3 = _view.point(Vector2(340, 360), 0.3)
	_view.camera.global_position = focus + Vector3(0.0, 0.6, 2.2)
	_view.camera.look_at(focus, Vector3.UP)
	_view.model_lod.update(720.0, true)
	await _measure_walk_syncs("walk90", 120)
	print("MEASURE done")
	_view.queue_free()
	_world.queue_free()
	await process_frame


func _measure_cache(walk_on: bool) -> void:
	_view.options.person_walk_request = "shader" if walk_on else "off"
	_view.model_lod.release_world_cache()
	_view.sync()
	_view.sync()
	var verts := 0
	var tris := 0
	var uv2_bytes := 0
	var templates := 0
	var walk_mats := 0
	for look in [0, 2, 6]:
		for lod in 3:
			var entry: Dictionary = _view.model_lod.mesh("person", Color("cf825b"), lod, look)
			var mesh: ArrayMesh = entry.mesh
			var arrays: Array = mesh.surface_get_arrays(0)
			verts += arrays[Mesh.ARRAY_VERTEX].size()
			tris += arrays[Mesh.ARRAY_INDEX].size() / 3
			var uv2 = arrays[Mesh.ARRAY_TEX_UV2]
			if uv2 != null:
				uv2_bytes += uv2.size() * 8
			templates += 1
			if entry.material is ShaderMaterial:
				walk_mats += 1
	var shape_bytes := 0
	for key in _view.model_lod.shapes.keys():
		shape_bytes += _view.model_lod.shapes[key].bytes()
	print("MEASURE cache walk_on=%s templates=%d walk_mats=%d verts=%d tris=%d uv2_bytes=%d shape_bytes=%d person_cache_bytes=%d shape_ms=%.2f variant_ms=%.2f" % [
		walk_on, templates, walk_mats, verts, tris, uv2_bytes, shape_bytes,
		_view.model_lod.person_cache_bytes(), _view.model_lod.shape_ms, _view.model_lod.variant_ms])


func _percentile(sorted_ms: Array, q: float) -> float:
	if sorted_ms.is_empty():
		return 0.0
	var idx := clampi(int(ceil(q * sorted_ms.size())) - 1, 0, sorted_ms.size() - 1)
	return sorted_ms[idx]


func _helper_writes() -> int:
	if _view == null:
		return 0
	var helper = _view.get("_person_walk")
	return int(helper.param_writes) if helper != null else 0


## Alternating off/on/on/off sync timings over the standing scene.
func _measure_syncs(label: String) -> void:
	for round_no in 2:
		for walk_on in ([false, true, true, false] if round_no == 0 else [true, false, false, true]):
			_view.options.person_walk_request = "shader" if walk_on else "off"
			_view.sync()
			var writes0: int = _helper_writes()
			var times: Array = []
			for i in 120:
				var t0 := Time.get_ticks_usec()
				_view.sync()
				times.append((Time.get_ticks_usec() - t0) / 1000.0)
			times.sort()
			print("MEASURE sync %s walk_on=%s writes=%d ms_p50=%.3f ms_p95=%.3f ms_p99=%.3f ms_max=%.3f" % [
				label, walk_on, _helper_writes() - writes0,
				_percentile(times, 0.5), _percentile(times, 0.95), _percentile(times, 0.99), times[times.size() - 1]])


## Walking figures: syncs interleaved with real process frames so the sim
## tweens actually move the figures between syncs.
func _measure_walk_syncs(label: String, count: int) -> void:
	for walk_on in [false, true, true, false]:
		_view.options.person_walk_request = "shader" if walk_on else "off"
		_view.sync()
		var writes0: int = _helper_writes()
		var times: Array = []
		for i in count:
			await process_frame
			var t0 := Time.get_ticks_usec()
			_view.sync()
			times.append((Time.get_ticks_usec() - t0) / 1000.0)
			_view.model_lod.update(720.0)
		times.sort()
		var helper = _view.get("_person_walk")
		print("MEASURE sync %s walk_on=%s writes=%d slots=%d ms_p50=%.3f ms_p95=%.3f ms_p99=%.3f ms_max=%.3f" % [
			label, walk_on, _helper_writes() - writes0,
			int(helper.slot_count()) if helper != null else 0,
			_percentile(times, 0.5), _percentile(times, 0.95), _percentile(times, 0.99), times[times.size() - 1]])


## `--measure-frame`: whole-frame times with rendering in the regular
## village fixture, static x animated, 20 and 90 walkers, A/B/B/A from one
## overhead game camera; then the inactive-3D (2D) no-work check.
func _measure_frame() -> void:
	await _setup_fixture()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var focus: Vector3 = _view.point(Vector2(820, 520), 0.2)
	_view.camera.global_position = focus + Vector3(0.0, 7.5, 5.0)
	_view.camera.look_at(focus, Vector3.UP)
	_view.camera.fov = 50.0
	var people: Array = []
	for i in 20:
		var at := Vector2(700 + (i % 10) * 26, 500 + (i / 10) * 30)
		people.append(_person(i % 18, Color("cf825b"), at, at + Vector2(3000, 0)))
	_view.sync()
	_view.model_lod.update(720.0, true)
	await _settle(4)
	await _frame_segments("walk20", 180)
	for i in range(20, 90):
		var at := Vector2(700 + (i % 14) * 24, 545 + (i / 14) * 26)
		people.append(_person(i % 18, Color("648fc0"), at, at + Vector2(3000, 0)))
	_view.sync()
	_view.model_lod.update(720.0, true)
	await _settle(4)
	await _frame_segments("walk90", 180)
	# Same crowd standing still: whole-frame cost of the switch at rest.
	for item in people:
		item.place(_world._cargo_layer, item.position, false)
	_view.sync()
	_view.model_lod.update(720.0, true)
	await _settle(4)
	await _frame_segments("stand90", 180)
	# Inactive 3D (2D map): no sync at all, toggling the switch must not work.
	for walk_on in [false, true, true, false]:
		_view.options.person_walk_request = "shader" if walk_on else "off"
		var times: Array = []
		var last := Time.get_ticks_usec()
		for i in 120:
			await process_frame
			var now := Time.get_ticks_usec()
			times.append((now - last) / 1000.0)
			last = now
		times.sort()
		print("MEASURE_FRAME inactive2d walk_on=%s ms_p50=%.3f ms_p95=%.3f ms_p99=%.3f" % [
			walk_on, _percentile(times, 0.5), _percentile(times, 0.95), _percentile(times, 0.99)])
	print("MEASURE_FRAME done")


func _frame_segments(label: String, count: int) -> void:
	for walk_on in [false, true, true, false]:
		_view.options.person_walk_request = "shader" if walk_on else "off"
		_view.sync()
		await _settle(3)
		var times: Array = []
		var draws: Array = []
		var prims: Array = []
		var last := Time.get_ticks_usec()
		for i in count:
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			if i >= 10:
				times.append((now - last) / 1000.0)
				draws.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
				prims.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
			last = now
			_view.sync()
			_view.model_lod.update(720.0)
		times.sort()
		draws.sort()
		prims.sort()
		var helper = _view.get("_person_walk")
		print("MEASURE_FRAME %s walk_on=%s slots=%d draws_med=%d prims_med=%d video_kb=%d ms_p50=%.3f ms_p95=%.3f ms_p99=%.3f ms_max=%.3f" % [
			label, walk_on, int(helper.slot_count()) if helper != null else 0,
			int(draws[draws.size() / 2]), int(prims[prims.size() / 2]),
			int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / 1024,
			_percentile(times, 0.5), _percentile(times, 0.95), _percentile(times, 0.99), times[times.size() - 1]])


## VI-A2: select the walk mode ("static" / "shader" / "rigid") for the
## measurement and video tools. Rigid and shader are exclusive here.
func _set_walk_mode(mode: String) -> void:
	_view.options.person_walk_request = "off" if mode == "static" else mode


## `--measure-rigid`: whole-frame A/B/C/C/B/A (static / shader / rigid) in
## the regular village from the same overhead game camera as
## `--measure-frame`, at 8, 16 and 32 walking pilot figures in frame
## (`model_lod_enabled = true`). Every segment restarts the identical
## crowd (homes, routes, camera), so counts and LOD cannot drift between
## modes; figures past the segment count are parked far north.
func _measure_rigid() -> void:
	await _setup_fixture()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var focus: Vector3 = _view.point(Vector2(820, 520), 0.2)
	_view.camera.global_position = focus + Vector3(0.0, 7.5, 5.0)
	_view.camera.look_at(focus, Vector3.UP)
	_view.camera.fov = 50.0
	var people: Array = []
	for i in 32:
		var look := 0 if i % 2 == 0 else 2
		var at := _rigid_home(i)
		people.append(_person(look, Color("cf825b") if look == 0 else Color("648fc0"), at, at + Vector2(3000, 0)))
	_view.sync()
	_view.model_lod.update(720.0, true)
	await _settle(4)
	for count in [8, 16, 32]:
		await _rigid_frame_segments("rigidwalk%d" % count, people, count, 180)
	print("MEASURE_RIGID done")


func _rigid_home(i: int) -> Vector2:
	return Vector2(700 + (i % 14) * 24, 545 + (i / 14) * 26)


## Identical crowd restart for one rigid measurement segment; figures
## beyond `count` are parked off-camera so the animated count is exact.
func _reset_rigid_people(people: Array, count: int) -> void:
	for i in people.size():
		var item: Main.Cargo = people[i]
		var home := _rigid_home(i)
		if i < count:
			item.place(_world._cargo_layer, home, false)
			item.walk_to(home + Vector2(3000, 0), 3000.0 / WALK_SPEED)
		else:
			item.place(_world._cargo_layer, home + Vector2(0, -3000), false)
	_view.sync()
	_view.model_lod.update(720.0, true)


func _rigid_frame_segments(label: String, people: Array, count: int, frames: int) -> void:
	for mode in ["static", "shader", "rigid", "rigid", "shader", "static"]:
		_set_walk_mode(mode)
		_reset_rigid_people(people, count)
		_view.sync()
		await _settle(3)
		var times: Array = []
		var draws: Array = []
		var prims: Array = []
		var last := Time.get_ticks_usec()
		for i in frames:
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			if i >= 10:
				times.append((now - last) / 1000.0)
				draws.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
				prims.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
			last = now
			_view.sync()
			_view.model_lod.update(720.0)
		times.sort()
		draws.sort()
		prims.sort()
		var helper = _view.get("_person_walk")
		print("MEASURE_RIGID %s count=%d mode=%s slots=%d rigid_cache=%d rigid_bytes=%d draws_med=%d prims_med=%d video_kb=%d ms_p50=%.3f ms_p95=%.3f ms_p99=%.3f ms_max=%.3f" % [
			label, count, mode,
			int(helper.slot_count()) if helper != null else 0,
			int(helper.rigid_cache_count()) if helper != null and helper.has_method("rigid_cache_count") else 0,
			int(helper.rigid_cache_bytes()) if helper != null and helper.has_method("rigid_cache_bytes") else 0,
			int(draws[draws.size() / 2]), int(prims[prims.size() / 2]),
			int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / 1024,
			_percentile(times, 0.5), _percentile(times, 0.95), _percentile(times, 0.99), times[times.size() - 1]])


## VI-A2 comparison clips on the plain ground line: the same C figure as
## static / shader / rigid from the side, then the skirt look and the
## winter coat on rigid parts (the runtime mode switches recreate the
## models, exactly as in the game).
func _a2_video() -> void:
	var start := Vector2(600, 700)
	for seg in [["a2-side-static", "static"], ["a2-side-shader", "shader"], ["a2-side-rigid", "rigid"]]:
		_set_walk_mode(seg[1])
		_view.sync()
		await _settle(2)
		await _clip_walk(seg[0], 0, Color("cf825b"), "side", 210.0, start)
	_set_walk_mode("rigid")
	_view.sync()
	await _settle(2)
	await _clip_walk("a2-side-dress", 2, Color("648fc0"), "side", 210.0, start)
	_world._set_season("winter")
	await _view.rebuild(_world.world_state)
	_view.sync()
	await _settle()
	await _clip_walk("a2-side-winter", 0, Color("cf825b"), "side", 210.0, start)


## VI-B detail videos on the plain ground line (game light, LOD on): the
## same long side walk in summer (shader / rigid), the skirt look both
## ways, the winter coat both ways and the Christmas coat on rigid parts.
## Each clip walks 1200 world units at game speed (~17 s of frames); the
## caller encodes MP4/GIF and stacks shader-vs-rigid pairs side by side.
func _vi_b_videos() -> void:
	var start := Vector2(600, 700)
	var clips := [
		["vi-summer-shader", "shader", 0, Color("cf825b")],
		["vi-summer-rigid", "rigid", 0, Color("cf825b")],
		["vi-skirt-rigid", "rigid", 2, Color("648fc0")],
		["vi-skirt-shader", "shader", 2, Color("648fc0")],
	]
	for seg in clips:
		_set_walk_mode(seg[1])
		_view.sync()
		await _settle(2)
		await _clip_walk(seg[0], int(seg[2]), seg[3], "side", 1200.0, start)
	_world._set_season("winter")
	await _view.rebuild(_world.world_state)
	_view.sync()
	await _settle()
	for seg in [["vi-winter-rigid", "rigid"], ["vi-winter-shader", "shader"]]:
		_set_walk_mode(seg[1])
		_view.sync()
		await _settle(2)
		await _clip_walk(seg[0], 0, Color("cf825b"), "side", 1200.0, start)
	_world._set_christmas(true)
	await _view.rebuild(_world.world_state)
	_view.sync()
	await _settle()
	_set_walk_mode("rigid")
	_view.sync()
	await _settle(2)
	await _clip_walk("vi-christmas-rigid", 0, Color("cf825b"), "side", 1200.0, start)
	_set_walk_mode("shader")
	_view.sync()
	await _settle(2)
	await _clip_walk("vi-christmas-shader", 0, Color("cf825b"), "side", 1200.0, start)


## `--measure-vi-b`: short representative A/B/C/C/B/A (static / shader /
## rigid) in the regular village overhead, 32 walking figures cycling all
## 18 looks and the train colours (VI-B extension of `--measure-rigid`,
## whose crowd was pilot looks only). Same crowd restart per segment;
## adds per-frame `view.sync` timing and cache byte accounting.
## Repair round (Codex review): every timed sample also records the slot
## holders, the effective walk technique and the LOD 0/1 counts, so the
## per-figure draw-call delta is a scene-level recomputation over a
## measured animated count, never a direct per-figure measurement.
## Draw calls and primitives stay whole-frame counters; the frame time
## includes `model_lod.update`, the sync timer wraps `view.sync` only.
func _measure_vi_b() -> void:
	await _setup_fixture()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var focus: Vector3 = _view.point(Vector2(820, 520), 0.2)
	_view.camera.global_position = focus + Vector3(0.0, 7.5, 5.0)
	_view.camera.look_at(focus, Vector3.UP)
	_view.camera.fov = 50.0
	var people: Array = []
	for i in 32:
		var at := _rigid_home(i)
		people.append(_person(i % 18, Main.TRAIN_COLORS[i % Main.TRAIN_COLORS.size()], at, at + Vector2(3000, 0)))
	_view.sync()
	_view.model_lod.update(720.0, true)
	await _settle(4)
	var seg_index := 0
	for mode in ["static", "shader", "rigid", "rigid", "shader", "static"]:
		_set_walk_mode(mode)
		_reset_rigid_people(people, 32)
		_view.sync()
		await _settle(3)
		var helper = _view.get("_person_walk")
		var times: Array = []
		var sync_times: Array = []
		var draws: Array = []
		var prims: Array = []
		var slots_s: Array = []
		var lod01_s: Array = []
		var anim_s: Array = []
		var eff_seen := {}
		var expected_eff: String = mode if mode != "static" else ""
		var last := Time.get_ticks_usec()
		for i in 180:
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			if i >= 10:
				times.append((now - last) / 1000.0)
				draws.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
				prims.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
				slots_s.append(int(helper.slot_count()) if helper != null else 0)
				eff_seen[String(_view._walk_mode_effective())] = true
				var lod01 := 0
				var anim := 0
				for pid in _view.payloads.keys():
					var pmodel: Node3D = _view.payloads[pid]
					if pmodel == null or int(pmodel.get_meta("lod_level", 2)) > 1:
						continue
					lod01 += 1
					var ppose = _view.get("_live_payload_poses").get(pid)
					if ppose != null and ppose.walking:
						anim += 1
				lod01_s.append(lod01)
				anim_s.append(anim)
			last = now
			var sync_start := Time.get_ticks_usec()
			_view.sync()
			if i >= 10:
				sync_times.append((Time.get_ticks_usec() - sync_start) / 1000.0)
			_view.model_lod.update(720.0)
		times.sort()
		draws.sort()
		prims.sort()
		sync_times.sort()
		var slots_sorted: Array = slots_s.duplicate()
		slots_sorted.sort()
		var anim_sorted: Array = anim_s.duplicate()
		anim_sorted.sort()
		var eff_list: Array = eff_seen.keys()
		print("MEASURE_VI_B seg=%d mode=%s eff=%s eff_ok=%s slots_first=%d slots_last=%d slots_med=%d lod01_first=%d lod01_last=%d anim_first=%d anim_last=%d anim_med=%d rigid_cache=%d rigid_bytes=%d person_cache_bytes=%d draws_med=%d prims_med=%d video_kb=%d ms_p50=%.3f ms_p95=%.3f ms_p99=%.3f sync_p50=%.3f sync_p95=%.3f" % [
			seg_index, mode, ",".join(eff_list), str(eff_list.size() == 1 and eff_list[0] == expected_eff),
			int(slots_s[0]) if not slots_s.is_empty() else -1,
			int(slots_s[slots_s.size() - 1]) if not slots_s.is_empty() else -1,
			int(slots_sorted[slots_sorted.size() / 2]) if not slots_sorted.is_empty() else -1,
			int(lod01_s[0]) if not lod01_s.is_empty() else -1,
			int(lod01_s[lod01_s.size() - 1]) if not lod01_s.is_empty() else -1,
			int(anim_s[0]) if not anim_s.is_empty() else -1,
			int(anim_s[anim_s.size() - 1]) if not anim_s.is_empty() else -1,
			int(anim_sorted[anim_sorted.size() / 2]) if not anim_sorted.is_empty() else -1,
			int(helper.rigid_cache_count()) if helper != null and helper.has_method("rigid_cache_count") else 0,
			int(helper.rigid_cache_bytes()) if helper != null and helper.has_method("rigid_cache_bytes") else 0,
			int(_view.model_lod.person_cache_bytes()),
			int(draws[draws.size() / 2]), int(prims[prims.size() / 2]),
			int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / 1024,
			_percentile(times, 0.5), _percentile(times, 0.95), _percentile(times, 0.99),
			_percentile(sync_times, 0.5), _percentile(sync_times, 0.95)])
		seg_index += 1
	print("MEASURE_VI_B done")


## Repair round 1 (measurement only): 32 rigid walkers with leg shadows
## on/off (A/B/B/A), same overhead fixture/camera/crowd restart as
## `--measure-rigid`, plus per-frame `view.sync` timing. Each segment
## settles the crowd first so the pivots rebuild with the new shadow
## switch (the switch itself defaults to on; appearance is the user's call).
func _measure_rigid_shadow() -> void:
	await _setup_fixture()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var focus: Vector3 = _view.point(Vector2(820, 520), 0.2)
	_view.camera.global_position = focus + Vector3(0.0, 7.5, 5.0)
	_view.camera.look_at(focus, Vector3.UP)
	_view.camera.fov = 50.0
	var people: Array = []
	for i in 32:
		var look := 0 if i % 2 == 0 else 2
		var at := _rigid_home(i)
		people.append(_person(look, Color("cf825b") if look == 0 else Color("648fc0"), at, at + Vector2(3000, 0)))
	_view.sync()
	_view.model_lod.update(720.0, true)
	await _settle(4)
	for shadow_on in [true, false, false, true]:
		_set_walk_mode("rigid")
		var helper = _view._walk_helper()
		helper.rigid_leg_shadow = shadow_on
		# Let the crowd actually settle first (place stops the walk; the
		# ramp-down releases the pivots over ~0.3 s of syncs), so the next
		# attach builds fresh pivots reading the new shadow switch.
		for item in people:
			item.place(_world._cargo_layer, _rigid_home(people.find(item)), false)
		for i in 90:
			await RenderingServer.frame_post_draw
			_view.sync()
			var pivots_left := 0
			for model in _view.payloads.values():
				for child in model.get_children():
					if child.has_meta("rigid_leg"):
						pivots_left += 1
			if pivots_left == 0:
				break
		_reset_rigid_people(people, 32)
		_view.sync()
		await _settle(3)
		# Verify the rebuilt legs really carry the shadow mode this segment
		# asks for (body enum copied when on, OFF when off) before sampling.
		var legs_ok := 0
		var legs_total := 0
		for model in _view.payloads.values():
			if model.get_child_count() == 0 or not (model.get_child(0) is MeshInstance3D):
				continue
			var body_cs: int = (model.get_child(0) as MeshInstance3D).cast_shadow
			for child in model.get_children():
				if child.has_meta("rigid_leg"):
					legs_total += 1
					var expected_cs: int = body_cs if shadow_on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					if (child.get_child(0) as MeshInstance3D).cast_shadow == expected_cs:
						legs_ok += 1
		var legs_verified: bool = legs_total == 64 and legs_ok == legs_total
		var times: Array = []
		var sync_times: Array = []
		var draws: Array = []
		var prims: Array = []
		var last := Time.get_ticks_usec()
		for i in 180:
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			if i >= 10:
				times.append((now - last) / 1000.0)
				draws.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
				prims.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
			last = now
			var sync_start := Time.get_ticks_usec()
			_view.sync()
			if i >= 10:
				sync_times.append((Time.get_ticks_usec() - sync_start) / 1000.0)
			_view.model_lod.update(720.0)
		times.sort()
		draws.sort()
		prims.sort()
		sync_times.sort()
		print("MEASURE_RIGID_SHADOW leg_shadow=%s legs_verified=%s legs=%d/%d slots=%d draws_med=%d prims_med=%d video_kb=%d ms_p50=%.3f ms_p95=%.3f ms_p99=%.3f sync_p50=%.3f sync_p95=%.3f" % [
			shadow_on, legs_verified, legs_ok, legs_total, int(helper.slot_count()),
			int(draws[draws.size() / 2]), int(prims[prims.size() / 2]),
			int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / 1024,
			_percentile(times, 0.5), _percentile(times, 0.95), _percentile(times, 0.99),
			_percentile(sync_times, 0.5), _percentile(sync_times, 0.95)])
	print("MEASURE_RIGID_SHADOW done")


## Side clip with rigid leg shadows off (appearance still for review).
func _a2_shadow_side() -> void:
	_view._walk_helper().rigid_leg_shadow = false
	_set_walk_mode("rigid")
	_view.sync()
	await _settle(2)
	await _clip_walk("a2-side-nolegshadow", 0, Color("cf825b"), "side", 210.0, Vector2(600, 700))


## Overhead village clip with rigid leg shadows off (appearance still).
func _a2_shadow_overhead() -> void:
	_view._walk_helper().rigid_leg_shadow = false
	_set_walk_mode("rigid")
	_view.sync()
	await _settle(2)
	var specs := [
		[700, 545, 1100, 545, 0], [724, 571, 1124, 571, 2], [748, 597, 1148, 597, 0],
		[772, 545, 1172, 545, 2], [796, 571, 1196, 571, 0], [820, 597, 1220, 597, 2],
	]
	var people: Array = []
	for s in specs:
		people.append(_person(int(s[4]), Color("cf825b") if int(s[4]) % 2 == 0 else Color("648fc0"),
			Vector2(s[0], s[1]), Vector2(s[2], s[3])))
	_view.sync()
	await _settle(2)
	await _capture_frames("a2-overhead-nolegshadow", people, people[0], "overhead", 0.15, 6.0)
	_drop(people)


## VI-A2 overhead clip in the regular village: pilot figures plus a few
## ordinary ones walking east under rigid mode, tracked from the game
## overhead camera (see `_capture_frames`).
func _a2_overhead() -> void:
	_set_walk_mode("rigid")
	_view.sync()
	await _settle(2)
	# Open ground east of the measurement focus (the village_long specs
	# put the tracked figure under the tree canopy from this camera).
	var specs := [
		[700, 545, 1100, 545, 0], [724, 571, 1124, 571, 2], [748, 597, 1148, 597, 0],
		[772, 545, 1172, 545, 2], [796, 571, 1196, 571, 0], [820, 597, 1220, 597, 2],
	]
	var people: Array = []
	for s in specs:
		people.append(_person(int(s[4]), Color("cf825b") if int(s[4]) % 2 == 0 else Color("648fc0"),
			Vector2(s[0], s[1]), Vector2(s[2], s[3])))
	_view.sync()
	await _settle(2)
	await _capture_frames("a2-overhead", people, people[0], "overhead", 0.15, 6.0)
	_drop(people)


## VI-A3 gait switches for the measurement/video tools.
func _set_gait(profile: String, sway_deg: float) -> void:
	_view.options.person_gait_profile = profile
	_view.options.person_torso_sway_deg = sway_deg


## VI-A3 comparison clips (rigid parts, plain ground line): A baseline,
## B flat profile, C torso sway 2 deg, D torso sway 3 deg, E best combo
## candidate (cubic profile + sway 2 deg), then E on the dress/winter
## pilot looks and in three-quarter view.
func _a3_video() -> void:
	var start := Vector2(600, 700)
	for seg in [
			["a3-a-baseline", "baseline", 0.0],
			["a3-b-flat", "flat", 0.0],
			["a3-c-sway2", "baseline", 2.0],
			["a3-d-sway3", "baseline", 3.0],
			["a3-e-cubic-sway2", "cubic", 2.0]]:
		_set_walk_mode("rigid")
		_set_gait(seg[1], float(seg[2]))
		_view.sync()
		await _settle(2)
		await _clip_walk(seg[0], 0, Color("cf825b"), "side", 210.0, start)
	_set_walk_mode("rigid")
	_set_gait("cubic", 2.0)
	_view.sync()
	await _settle(2)
	await _clip_walk("a3-e-dress-side", 2, Color("648fc0"), "side", 210.0, start)
	await _clip_walk("a3-e-c-threequarter", 0, Color("cf825b"), "threequarter", 210.0, start)
	_world._set_season("winter")
	await _view.rebuild(_world.world_state)
	_view.sync()
	await _settle(2)
	await _clip_walk("a3-e-winter-side", 0, Color("cf825b"), "side", 210.0, start)


## VI-A3 contact sheets: 1.7 s of steady side-tracking frames (≈51
## saved) at 3x walk speed for baseline and the best combo, so every
## 4th frame tiles one full step 7x2 externally at full walk strength.
func _a3_sheets() -> void:
	for cfg in [["baseline", 0.0], ["cubic", 2.0]]:
		_set_walk_mode("rigid")
		_set_gait(cfg[0], float(cfg[1]))
		var item := _person(0, Color("cf825b"), Vector2(600, 700), Vector2(2600, 700))
		item.walk_to(Vector2(2600, 700), 2000.0 / 210.0)
		_view.sync()
		await _settle(2)
		# Warm-up pass (discarded): brings the figure to full walk
		# strength and LOD 0 under the tracking camera, so every saved
		# sheet frame is an animated rigid frame.
		await _capture_frames("sheet-warmup", [item], item, "side", 1.2, 1.45)
		await _capture_frames("sheet-%s" % cfg[0], [item], item, "side", 0.0, 1.7)
		_drop([item])


## VI-A3 overhead (fixture village, best combo, rigid parts).
func _a3_overhead() -> void:
	_set_walk_mode("rigid")
	_set_gait("cubic", 2.0)
	_view.sync()
	await _settle(2)
	var specs := [
		[700, 545, 1100, 545, 0], [724, 571, 1124, 571, 2], [748, 597, 1148, 597, 0],
		[772, 545, 1172, 545, 2], [796, 571, 1196, 571, 0], [820, 597, 1220, 597, 2],
	]
	var people: Array = []
	for s in specs:
		people.append(_person(int(s[4]), Color("cf825b") if int(s[4]) % 2 == 0 else Color("648fc0"),
			Vector2(s[0], s[1]), Vector2(s[2], s[3])))
	_view.sync()
	await _settle(2)
	await _capture_frames("a3-overhead", people, people[0], "overhead", 0.15, 6.0)
	_drop(people)


## `--measure-gait`: 32 rigid walkers, baseline vs best combo (cubic +
## sway 2 deg) A/B/B/A whole-frame times, draws and `view.sync` time.
func _measure_gait() -> void:
	await _setup_fixture()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var focus: Vector3 = _view.point(Vector2(820, 520), 0.2)
	_view.camera.global_position = focus + Vector3(0.0, 7.5, 5.0)
	_view.camera.look_at(focus, Vector3.UP)
	_view.camera.fov = 50.0
	var people: Array = []
	for i in 32:
		var look := 0 if i % 2 == 0 else 2
		var at := _rigid_home(i)
		people.append(_person(look, Color("cf825b") if look == 0 else Color("648fc0"), at, at + Vector2(3000, 0)))
	_view.sync()
	_view.model_lod.update(720.0, true)
	await _settle(4)
	for cfg in [["baseline", 0.0], ["cubic", 2.0], ["cubic", 2.0], ["baseline", 0.0]]:
		_set_walk_mode("rigid")
		_set_gait(cfg[0], float(cfg[1]))
		_reset_rigid_people(people, 32)
		_view.sync()
		await _settle(3)
		var times: Array = []
		var draws: Array = []
		var syncs: Array = []
		var last := Time.get_ticks_usec()
		for i in 180:
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			if i >= 10:
				times.append((now - last) / 1000.0)
				draws.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
			last = now
			var sync_start := Time.get_ticks_usec()
			_view.sync()
			if i >= 10:
				syncs.append((Time.get_ticks_usec() - sync_start) / 1000.0)
			_view.model_lod.update(720.0)
		times.sort()
		draws.sort()
		syncs.sort()
		var helper = _view.get("_person_walk")
		print("MEASURE_GAIT profile=%s sway=%.1f slots=%d rigid_cache=%d rigid_bytes=%d draws_med=%d video_kb=%d ms_p50=%.3f ms_p95=%.3f sync_p50=%.3f sync_p95=%.3f" % [
			cfg[0], float(cfg[1]),
			int(helper.slot_count()) if helper != null else 0,
			int(helper.rigid_cache_count()) if helper != null and helper.has_method("rigid_cache_count") else 0,
			int(helper.rigid_cache_bytes()) if helper != null and helper.has_method("rigid_cache_bytes") else 0,
			int(draws[draws.size() / 2]),
			int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / 1024,
			_percentile(times, 0.5), _percentile(times, 0.95),
			_percentile(syncs, 0.5), _percentile(syncs, 0.95)])
	print("MEASURE_GAIT done")
