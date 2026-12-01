extends SceneTree
const Experiment := preload("res://experiments/view3d/experiment.gd")
const Comparison := preload("res://experiments/view3d/comparison.gd")
const BridgeProfile := preload("res://scripts/bridge_profile.gd")
const Main := preload("res://scripts/main.gd")
var checks := 0
var failures := 0
var captures := ""

func _initialize() -> void: run.call_deferred()
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="): captures = arg.trim_prefix("--capture=")
	var experiment := Experiment.new()
	root.add_child(experiment)
	for i in 60:
		await process_frame
		if experiment.ready_for_play: break
	if not experiment.ready_for_play:
		check(false, "Experiment starts")
		quit(1)
		return
	var world = experiment.world
	world._traffic.set_process(false)
	for train in world._trains: train.set_process(false)
	world.set_simulation_paused(true)
	check(not world.persistence_enabled and not world.automatic_updates_enabled, "Experiment never enables persistence or automatic updates")
	check(world._tracks.size() >= 2 and world._switches.size() >= 1 and world._trains.size() >= 1, "Demo has a curved route, working switch and train")
	if world._trains.is_empty() or world._switches.is_empty():
		experiment.queue_free()
		await process_frame
		quit(1)
		return
	var train = world._trains[0]
	var view = experiment.view
	check(experiment.controller is Main.ViewMode and world.view_mode == experiment.controller, "Experiment drives the same view controller as the game")
	check(view.models.size() == world.world_state.read_vehicles().size(), "One 3D model per actual simulation vehicle")
	check(world.is_visible_in_tree() and world._station.is_visible_in_tree(), "Disabled 2D drawing keeps simulation visibility intact")
	check(experiment.get_viewport().canvas_cull_mask == experiment.OVERLAY_BIT and experiment.viewport_3d.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "Only 3D picture and controls render in 3D mode")
	check(view.scenery.tree_count > 0 and view.scenery.house_count == 3 and view.scenery.water_count == 2, "Shared landscape produces forest, fields, water and three house variants")
	check(not view.scenery.clear_at(world._tracks[0].curve.sample_baked(200)), "Trees and crops keep a clear railway corridor")
	check(view.scenery.conifer_count + view.scenery.bush_count > 0 and view.scenery.meadow_count > 0, "Forests mix tree types and the meadow has tufts and flowers")
	var tree_count: int = view.scenery.tree_count
	var variety: Array = [view.scenery.conifer_count, view.scenery.bush_count, view.scenery.meadow_count, view.scenery.border_count]
	view.rebuild(world.world_state)
	check(view.scenery.tree_count == tree_count, "Scenery placement remains deterministic across rebuilds")
	check([view.scenery.conifer_count, view.scenery.bush_count, view.scenery.meadow_count, view.scenery.border_count] == variety, "Tree types, meadow decoration and field borders stay deterministic across rebuilds")
	await detail_checks(experiment)
	if not captures.is_empty():
		await capture("closed-culling", experiment)
		view.closed_primitive_culling = false
		view.matte_lighting = false
		view.rebuild(world.world_state)
		await capture("double-sided", experiment)
		view.closed_primitive_culling = true
		view.matte_lighting = true
		view.rebuild(world.world_state)
	world._set_season("winter")
	view.sync()
	check(view.scenery.geometry.season == "winter", "Season edits refresh the shared 3D scenery")
	world._undo_last_track()
	view.sync()
	check(view.scenery.geometry.season == "summer", "Undo restores scenery season through the shared model")
	await environment_checks(experiment)
	profile_checks(view)
	await meadow_diagnostic_checks(experiment)
	var infrastructure = view.infrastructure
	check(infrastructure.bridge_count >= 2 and infrastructure.tunnel_count == 1, "Real rail bridge, road water bridge and tunnel have 3D geometry")
	var shells: Array = view.static_root.find_children("*", "MeshInstance3D", true, false).filter(func(node): return node.has_meta("tunnel_shell"))
	var casters: Array = view.static_root.find_children("*", "MeshInstance3D", true, false).filter(func(node): return node.has_meta("tunnel_shadow"))
	check(shells.size() == 1 and casters.size() == 1, "The tunnel has one visible outer shell and one shadow caster")
	if shells.size() == 1 and casters.size() == 1:
		var shell_box: AABB = shells[0].mesh.get_aabb()
		var caster_box: AABB = casters[0].mesh.get_aabb()
		check(shells[0].cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and casters[0].cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY, "The visible tunnel shell never shades itself; only the hidden caster draws its shadow")
		check(shell_box.encloses(caster_box) and caster_box.size.y < shell_box.size.y - 0.1 and caster_box.size.y > infrastructure.OPEN_HEIGHT, "The tunnel shadow caster sits just inside the visible shell and still covers the passage")
	for id in infrastructure.rail_spans:
		for span in infrastructure.rail_spans[id]:
			check(infrastructure.rail_height(id, span.center) >= BridgeProfile.RAIL_MINIMUM[int(span.under)], "Bridge deck keeps the required underpass clearance for the surface below it")
	for crossing in world.world_state.read_crossings():
		check(infrastructure.rail_height(crossing.track_id, crossing.offset) < 0.001, "Active level crossing remains at road level")
	var affected := 0
	var ramp_contacts := 0
	for id in infrastructure.road_levels:
		for crossing in infrastructure.road_levels[id]:
			var at: float = crossing.offset
			check(infrastructure.road_height(id, at) == 0, "Level crossing keeps the road at rail level where trains cross")
			check(not infrastructure.road_guard_clear(id, at), "Bridge railing leaves an opening for trains at a real crossing")
			var curve: Curve2D = infrastructure.road_curves[id]
			if infrastructure._envelope(at, infrastructure.road_spans.get(id, []), curve.get_baked_length(), false) > 0.01: ramp_contacts += 1
			affected += 1
	check(ramp_contacts >= 1, "Regression reproduces a bridge ramp that previously intersected the passing train")
	check(affected >= 2, "Regression fixture exercises real road/rail contacts near water")
	var original_focus: Vector3 = experiment._focus
	var original_distance: float = experiment._distance
	experiment._focus = Experiment.View.point(Vector2(650, 580))
	experiment._distance = 9
	experiment._update_camera(0)
	await capture("level-crossing", experiment)
	experiment._focus = original_focus
	experiment._distance = original_distance
	experiment._update_camera(0)
	var original_motion: Dictionary = train.capture_motion()
	for feature in world.world_state.read_geometry().features:
		if feature.kind not in ["bridge", "tunnel"] or feature.automatic: continue
		for track in world._tracks:
			if track.get_instance_id() == feature.track_id: train.track = track
		train.restore_parked(feature.offset, 1, 1, train._car_spacing)
		view.sync()
		experiment.set_mode(2)
		var pose = experiment.current_vehicle()
		var frame: Transform3D = view.pose_frame(pose)
		check(view.models[pose.id].transform.is_equal_approx(frame) and absf(view.camera.position.y - frame.origin.y - 1.25) < 0.001, "Bridge and tunnel use the same height for train model and cab")
		if feature.kind == "tunnel":
			var roof: Vector3 = infrastructure._arch(feature.track_id, feature.offset, PI * 0.5, true)
			check(roof.y > view.camera.position.y + 0.3, "Tunnel interior has headroom above the cab")
		await capture(feature.kind, experiment)
	train.track = world._tracks[0]
	train.restore_motion(original_motion)
	view.sync()
	experiment.set_mode(1)
	var snapshot: Dictionary = Main.WorldStore.capture(world)
	var builds: int = view.geometry_builds
	experiment.set_mode(2)
	check(Main.WorldStore.capture(world) == snapshot, "Entering cab leaves the complete world state unchanged")
	check(view.geometry_builds == builds, "Changing 3D camera does not rebuild static geometry")
	experiment._update_camera(0)
	check(view.camera.position.distance_to((view.pose_frame(experiment.current_vehicle()).origin + Vector3.UP * 1.25)) < 0.001, "Cab stays anchored to the actual locomotive")
	var expected: Vector3 = view.pose_frame(experiment.current_vehicle()).basis.x
	check((-view.camera.basis.z).dot(expected) > 0.999, "Cab looks toward the locomotive's physical front")
	await cab_look_checks(experiment)
	await capture("cab", experiment)
	experiment.set_mode(1)
	await capture("overview", experiment)
	experiment.set_mode(0)
	check(Main.WorldStore.capture(world) == snapshot, "Round trip to 2D preserves world and original camera")
	check(experiment.viewport_3d.render_target_update_mode == SubViewport.UPDATE_DISABLED and experiment.get_viewport().canvas_cull_mask == 0xFFFFF and experiment.world.get_viewport() == experiment.get_viewport(), "3D rendering stops and the 2D game draws straight into the window")
	var camera_pos: Vector2 = world._camera.position + Vector2(30, 20)
	world._camera.position = camera_pos
	world._camera.zoom = Vector2.ONE * 0.8
	world._camera.force_update_scroll()
	experiment.set_mode(1)
	experiment.set_mode(2)
	experiment.set_mode(0)
	check(world._camera.position == camera_pos and world._camera.zoom == Vector2.ONE * 0.8, "Custom 2D pan and zoom survive switching views")
	check(view.geometry_builds == builds, "Unchanged round trips reuse 3D geometry")
	world.world_state.notify_edited()
	experiment.set_mode(1)
	experiment.set_mode(0)
	check(view.geometry_builds == builds, "An edit notification without a world change reuses 3D geometry")
	var old_count: int = world._tracks.size()
	world.set_simulation_paused(false)
	world_stroke(world, PackedVector2Array([Vector2(120, 280), Vector2(120, 500)]))
	check(world._tracks.size() == old_count + 1, "Original 2D editing still builds track")
	experiment.set_mode(1)
	check(view.geometry_builds == builds + 1, "Entering 3D rebuilds edited geometry once")
	experiment.set_mode(0)
	world._undo_last_track()
	check(world._tracks.size() == old_count, "Original undo restores edited geometry")
	experiment.set_mode(1)
	var rails: int = world._tracks.size()
	var input_focus: Vector3 = experiment._focus
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = Vector2(600, 400)
	root.push_input(press, true)
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(650, 450)
	motion.relative = Vector2(50, 50)
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion, true)
	press = press.duplicate()
	press.pressed = false
	root.push_input(press, true)
	check(experiment._focus != input_focus and world._drawing == null and world._tracks.size() == rails and world._active_index == -1, "3D drag never reaches hidden 2D construction")
	var focus_before: Vector3 = experiment._focus
	experiment.controller._gesture(press)
	press.pressed = true
	experiment.controller._gesture(press)
	experiment.controller._gesture(motion)
	press.pressed = false
	experiment.controller._gesture(press)
	check(experiment._focus != focus_before and experiment.controller._drag_mouse == MOUSE_BUTTON_NONE, "Overview pans and releases its mouse gesture")
	var touch := InputEventScreenTouch.new()
	touch.index = 0
	touch.position = Vector2(800, 350)
	touch.pressed = true
	experiment._input(touch)
	var touch2: InputEventScreenTouch = touch.duplicate()
	touch2.index = 1
	touch2.position = Vector2(1000, 350)
	experiment._input(touch2)
	var distance_before: float = experiment._distance
	var touch_drag := InputEventScreenDrag.new()
	touch_drag.index = 1
	touch_drag.position = Vector2(1100, 350)
	experiment._input(touch_drag)
	check(experiment._distance < distance_before and world._drawing == null, "Two-finger 3D pinch zooms without reaching 2D construction")
	touch.pressed = false
	touch2.pressed = false
	experiment._input(touch)
	experiment._input(touch2)
	check(experiment.controller._touches.is_empty(), "3D gesture releases all touch pointers")
	check(world._cars.size() == 2 and view.payloads.size() == world._cargo.size(), "Cars, bus, cargo and people all use the same live world")
	var car_index := -1
	var bus_index := -1
	for i in experiment._catalog.size():
		if experiment._catalog[i].kind == "car": car_index = i
		if experiment._catalog[i].kind == "bus": bus_index = i
	check(car_index >= 0 and bus_index >= 0, "Vehicle picker includes car and bus driver modes")
	if car_index >= 0:
		experiment.select_train(car_index)
		check_cab_pick(experiment, "car")
		experiment.set_mode(2)
		var car_pose = experiment.current_vehicle()
		check(view.camera.position.distance_to((view.pose_frame(car_pose).origin + Vector3.UP * 0.72)) < 0.001 and experiment._reverse.disabled, "Driver camera anchors to the real car with train reversal disabled")
		world.set_simulation_paused(false)
		var before_car: Vector3 = view.models[car_pose.id].position
		for i in 40: world._traffic.step(1.0 / 60)
		experiment._process(1.0 / 60)
		check(view.models[car_pose.id].position != before_car and view.models[car_pose.id].position.distance_to(view.pose_frame(experiment.current_vehicle()).origin) < 0.001, "3D car follows the original traffic simulation")
		experiment.controller._turn(Vector2(90, -30))
		var look_offset: Vector2 = Vector2(experiment.controller._look_yaw, experiment.controller._look_pitch)
		for i in 20: world._traffic.step(1.0 / 60)
		experiment._process(1.0)
		var car_direction := experiment.current_vehicle().transform.get_rotation()
		var camera_direction: Vector3 = -view.camera.basis.z
		check(absf(angle_difference(car_direction + look_offset.x, atan2(camera_direction.z, camera_direction.x))) < 0.001 and Vector2(experiment.controller._look_yaw, experiment.controller._look_pitch) == look_offset, "Driver look stays relative to the moving vehicle")
		experiment.toggle_vehicle_stop()
		check(experiment.current_vehicle().stopped, "Driver stop button controls authoritative car state")
		experiment.toggle_vehicle_stop()
		await capture("driver", experiment)
	if bus_index >= 0:
		experiment.select_train(bus_index)
		check_cab_pick(experiment, "bus")
		check(experiment.controller._look_yaw == 0 and experiment.controller._look_pitch == 0, "Changing vehicle resets the driver look")
		experiment.set_mode(2)
		check(absf(view.camera.position.y - view.pose_frame(experiment.current_vehicle()).origin.y - 1.1) < 0.001, "Bus uses its own driver eye height")
		await capture("bus", experiment)
	experiment.select_train(0)
	experiment.set_mode(1)
	if world._switches.is_empty():
		quit(1)
		return
	var junction = world._switches[0]
	junction.selected = 2
	var port: Dictionary = junction.ports[0]
	var direction: float = -port.direction
	train.track = port.track
	train._route_choices.clear()
	train.restore_parked(port.offset - direction * 80, direction, direction, train._car_spacing)
	world.set_simulation_paused(false)
	train.set_stopped(false)
	var split := false
	for i in 600:
		train._process(1.0 / 60)
		view.sync()
		if train.track == world._tracks[1] and train._head > 20:
			split = true
			break
	check(split, "Actual simulation enters selected branch")
	var aligned := true
	for car in train.cars:
		for pose in world.world_state.read_vehicles():
			if pose.id == car.get_instance_id(): aligned = aligned and view.models[pose.id].transform.is_equal_approx(view.pose_frame(pose))
	check(aligned, "Every 3D wagon follows actual position and orientation across the switch")
	experiment.set_mode(2)
	var forward_before: Vector3 = -view.camera.basis.z
	var old_direction: float = train._dir
	experiment.reverse_train()
	experiment._update_camera(0)
	check(train._dir == -old_direction and (-view.camera.basis.z).dot(forward_before) > 0.999, "Reversing uses simulation direction without spinning the cab")
	world.set_simulation_paused(true)
	var paused: Dictionary = train.capture_motion()
	train._process(1)
	experiment._process(0.5)
	check(train.capture_motion() == paused, "Pause freezes the shared simulation in cab mode")
	var saved := Main.WorldStore.capture(world)
	check(Main.WorldStore.validate(saved) and saved.version == Main.WorldStore.VERSION, "3D adds no world-save schema")
	for item in world._cargo:
		if train.is_ancestor_of(item): item.place(world._cargo_layer, item.global_position, false)
	world._trains.erase(train)
	train.hide()
	experiment._refresh_trains()
	view.sync()
	check(experiment.mode == 1 and train.cars.all(func(car): return not view.models.has(car.get_instance_id())), "Removing the selected train returns safely to overview")
	train.queue_free()
	for player in world.find_children("*", "AudioStreamPlayer", true, false): player.stop()
	await create_timer(0.1).timeout
	experiment.queue_free()
	await process_frame
	await create_timer(0.1).timeout
	await fixture_checks()
	print("3D experiment: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)

func cab_look_checks(experiment) -> void:
	var snapshot: Dictionary = Main.WorldStore.capture(experiment.world)
	var camera: Camera3D = experiment.view.camera
	var anchor := camera.position
	var front := -camera.basis.z
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = Vector2(600, 400)
	root.push_input(press, true)
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(720, 440)
	motion.relative = Vector2(120, 40)
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion, true)
	check(camera.position.is_equal_approx(anchor) and (-camera.basis.z).dot(front) < 0.95, "Held mouse looks around without moving the cab eye")
	press.pressed = false
	press.position = Vector2(10, 10)
	root.push_input(press, true)
	var aside := -camera.basis.z
	root.push_input(motion, true)
	check((-camera.basis.z).is_equal_approx(aside) and experiment.controller._drag_mouse == MOUSE_BUTTON_NONE, "Release outside the scene stops mouse look")
	await capture("cab-look", experiment)
	# Click the real button through the GUI path, not just its callback.
	press.position = experiment.controller._look_reset.get_global_rect().get_center()
	press.pressed = true
	root.push_input(press, true)
	press.pressed = false
	root.push_input(press, true)
	check((-camera.basis.z).dot(front) > 0.999 and experiment.controller._drag_mouse == MOUSE_BUTTON_NONE, "Front button resets the look without starting another drag")
	var touch := InputEventScreenTouch.new()
	touch.index = 0
	touch.position = experiment._ui.get_child(0).get_global_rect().get_center()
	touch.pressed = true
	experiment._input(touch)
	check(experiment.controller._touches.is_empty(), "Cab look ignores touch starts on the toolbar")
	touch.position = Vector2(600, 400)
	experiment._input(touch)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = Vector2(720, 360)
	drag.relative = Vector2(120, -40)
	experiment._input(drag)
	check(experiment.controller._look_yaw > 0 and experiment.controller._look_pitch > 0 and camera.position.is_equal_approx(anchor), "One-finger drag looks sideways and up from the vehicle")
	var yaw: float = experiment.controller._look_yaw
	var second: InputEventScreenTouch = touch.duplicate()
	second.index = 1
	experiment._input(second)
	drag.index = 1
	experiment._input(drag)
	var emulated: InputEventMouseMotion = motion.duplicate()
	emulated.device = InputEvent.DEVICE_ID_EMULATION
	experiment._input(emulated)
	check(experiment.controller._look_yaw == yaw, "Second finger and emulated mouse cannot double the cab rotation")
	touch.pressed = false
	touch.canceled = true
	experiment._input(touch)
	drag.index = 0
	experiment._input(drag)
	check(experiment.controller._touches.is_empty() and experiment.controller._look_yaw == yaw, "Canceled touch ends the look without a stray movement")
	experiment.controller._turn(Vector2(100000, -100000))
	check(absf(experiment.controller._look_yaw) <= deg_to_rad(160) and absf(experiment.controller._look_pitch) <= deg_to_rad(60) and absf(camera.basis.z.y) < 0.99, "Look limits prevent spinning and camera flipping")
	experiment.controller.reset_look()
	press.button_index = MOUSE_BUTTON_RIGHT
	press.position = Vector2(600, 400)
	press.pressed = true
	root.push_input(press, true)
	motion.button_mask = MOUSE_BUTTON_MASK_RIGHT
	root.push_input(motion, true)
	check(experiment.controller._look_yaw != 0, "Right mouse button also supports looking around")
	experiment.controller._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	yaw = experiment.controller._look_yaw
	root.push_input(motion, true)
	check(experiment.controller._drag_mouse == MOUSE_BUTTON_NONE and experiment.controller._look_yaw == yaw, "Window focus loss cancels held mouse look")
	touch.canceled = false
	touch.pressed = true
	experiment._input(touch)
	experiment.set_mode(1)
	experiment.set_mode(2)
	experiment._input(drag)
	check(experiment.controller._touches.is_empty() and experiment.controller._look_yaw == 0 and experiment.controller._look_pitch == 0 and (-camera.basis.z).dot(front) > 0.999, "Changing camera clears the gesture and restores forward look")
	check(Main.WorldStore.capture(experiment.world) == snapshot, "Looking around never modifies the shared world or 2D camera")


func check_cab_pick(experiment, kind: String) -> void:
	var pose = experiment.current_vehicle()
	experiment.set_mode(1)
	var center: Vector3 = experiment.view.models[pose.id].position + Vector3.UP * (0.7 if kind == "bus" else 0.4)
	# Look down into the road corridor: the default oblique view can legitimately
	# hide the little car behind the forest, which must not be pickable through.
	experiment.view.camera.position = center + Vector3(0, 10, 0.01)
	experiment.view.camera.look_at(center)
	var screen: Vector2 = experiment.view.camera.unproject_position(center)
	check(Experiment.ViewMode.VehiclePick.pick(experiment.view, screen) == pose.id, "Mesh picker finds the actual " + kind)
	# Canvas points map to picture pixels by the picture-to-canvas ratio.
	experiment.controller._pick_cab(screen / (experiment.viewport_3d.size.x / experiment.get_viewport().get_visible_rect().size.x))
	check(experiment.mode == 2 and experiment.controller.subject_id == pose.id and experiment.selected_road_id == pose.id, "Picking a " + kind + " synchronizes the experiment controls")
	if kind != "car": return
	# Sharper rendering: the picture has more pixels than the canvas, yet covers
	# all of it, and picking maps canvas points to picture pixels.
	var logical: Vector2 = experiment.get_viewport().get_visible_rect().size
	experiment.controller.render_factor = 1.5
	experiment.controller._resize()
	var picture := Vector2(experiment.viewport_3d.size)
	var container = experiment.controller.container
	check(picture.is_equal_approx((logical * 1.5).round()) and (container.size * container.scale).is_equal_approx(logical), "A render factor sizes the 3D picture and still covers the whole canvas")
	experiment.set_mode(1)
	experiment.view.camera.position = center + Vector3(0, 10, 0.01)
	experiment.view.camera.look_at(center)
	var sharp_screen: Vector2 = experiment.view.camera.unproject_position(center)
	experiment.controller._pick_cab(sharp_screen / 1.5)
	check(experiment.mode == 2 and experiment.controller.subject_id == pose.id, "Picking maps canvas points to picture pixels at a render factor")
	experiment.controller.render_factor = 0.0
	experiment.controller._resize()
	var View = experiment.controller.get_script()
	check(View.android_factor("PowerVR BXM-8-256") == 1.25 and View.android_factor("Adreno (TM) 610") == 1.0 and View.android_factor("") == 1.0, "Only the measured Android GPU draws 3D above the logical size")
	check(View.android_still_factor("Adreno (TM) 610") == 1.25 and View.android_still_factor("PowerVR BXM-8-256") == 1.5 and View.android_still_factor("Adreno (TM) 740") == 1.0 and View.android_still_factor("") == 1.0, "Only the measured Adreno 610 and PowerVR BXM-8-256 devices sharpen the picture while the camera stands still")
	experiment.controller.note_motion()
	check(experiment.controller.is_moving(), "A gesture marks the camera as moving for a short while")
	check(View.android_msaa("PowerVR BXM-8-256") == Viewport.MSAA_DISABLED and View.android_msaa("") == Viewport.MSAA_DISABLED, "Android keeps MSAA off; it blanks the 3D picture on PowerVR BXM-8-256")
	check(experiment.controller.current_msaa() == Viewport.MSAA_2X, "The PC experiment smooths 3D edges with 2x MSAA")


func environment_checks(experiment) -> void:
	var world = experiment.world
	var view = experiment.view
	for season in ["spring", "autumn", "winter"]:
		world._set_season(season)
		view.sync()
		var ground_color: Color = view.Palette.ground(season)
		check(view.scenery.geometry.season == season and view._materials.values().any(func(mat): return mat.albedo_color.is_equal_approx(ground_color)), "Season changes the entire 3D terrain: " + season)
		await capture(season, experiment)
	var builds: int = view.geometry_builds
	var day_ambient: float = view.environment.ambient_light_energy
	var day_colour: Color = view.sun.light_color
	var day_energy: float = view.sun.light_energy
	world._set_evening(true)
	view.sync()
	check(view.environment.ambient_light_energy < day_ambient and view.sun.light_color != day_colour and view.geometry_builds == builds, "Evening softens ambient light and warms the sun without rebuilding geometry")
	world._set_weather("snow")
	world._weather_effects._process(1)
	view.sync()
	experiment.controller._update_camera(0)
	check(world._weather_effects.spatial_view and world._weather_effects._spatial_snow.visible and not world._weather_effects._snow.visible and world._weather_effects._spatial_snow.multimesh.instance_count == Main.Weather.SNOW_COUNT, "Snow uses bounded world-space flakes in 3D instead of the flat overlay")
	await capture("winter-evening-snow", experiment)
	world._set_weather("rain")
	world._weather_effects._process(1)
	view.sync()
	check(world._weather_effects._rain.visible and not view.environment.fog_enabled, "Rain is visible in 3D without enabling fog")
	await capture("rain", experiment)
	world._set_weather("fog")
	world._weather_effects._process(1)
	view.sync()
	check(view.environment.fog_enabled and world._weather_effects._mist.weights.z == 0 and view.geometry_builds == builds, "Depth fog replaces the flat mist without rebuilding the world")
	await capture("fog", experiment)
	world._set_evening(false)
	world._set_weather("clear")
	world._set_season("summer")
	view.sync()
	check(not view.environment.fog_enabled and is_equal_approx(view.sun.light_energy, day_energy), "Clear day restores the 3D light and disables fog")


func capture(name: String, experiment) -> void:
	if captures.is_empty() or DisplayServer.get_name() == "headless": return
	await create_timer(1.1).timeout
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(captures.path_join("3d-" + name + ".png"))
	print("Captured ", name, "; draw_calls=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))

func world_stroke(world, points: PackedVector2Array) -> void:
	world._select_tool(Main.Toolbar.Action.TRACK)
	world._toolbar.close_menus()
	var button := InputEventMouseButton.new()
	button.button_index = MOUSE_BUTTON_LEFT
	button.pressed = true
	button.position = world.get_canvas_transform() * points[0]
	root.push_input(button, true)
	for point in points:
		var motion := InputEventMouseMotion.new()
		motion.position = world.get_canvas_transform() * point
		root.push_input(motion, true)
	button = button.duplicate()
	button.pressed = false
	button.position = world.get_canvas_transform() * points[-1]
	root.push_input(button, true)


## The render-cost diagnostics must find the meadow whichever outline it has: "no wash" hides the
## meadow's washes (its own mesh) and not the contact discs and shadow blobs under trees, and the
## disc material variants change the meadow's mesh and leave the round disc alone.
func meadow_diagnostic_checks(experiment) -> void:
	var view = experiment.view
	var comparison := Comparison.new()
	var scenery_script = view.scenery.get_script()
	var previous: int = scenery_script.meadow_style
	for style in [2, 0]:
		scenery_script.meadow_style = style
		view.scenery._meshes.erase("wash%d" % style)
		view.rebuild(experiment.world.world_state)
		await create_timer(0.5).timeout
		var meadow_mesh: Mesh = view.scenery._mesh(scenery_script._meadow_kind())
		var round_mesh: Mesh = view.scenery._mesh("flatdisc")
		var meadow_nodes: Array = []
		var round_nodes: Array = []
		for node in view.static_root.find_children("*", "MultiMeshInstance3D", true, false):
			if node.multimesh == null: continue
			if node.multimesh.mesh == meadow_mesh: meadow_nodes.append(node)
			elif node.multimesh.mesh == round_mesh: round_nodes.append(node)
		check(not meadow_nodes.is_empty() and (style == 0 or not round_nodes.is_empty()), "Meadow style %d: the meadow mesh and, with an outline of its own, the round discs under trees both exist (%d, %d)" % [style, meadow_nodes.size(), round_nodes.size()])
		var round_visible: Array = round_nodes.map(func(node): return node.visible)
		var hidden: int = comparison._hide_render_cost_group(experiment, "no_wash")
		check(hidden == meadow_nodes.size() + (round_nodes.size() if style == 0 else 0) and meadow_nodes.all(func(node): return not node.visible), "Meadow style %d: no_wash hides the meadow washes (%d nodes)" % [style, hidden])
		if style > 0: check(round_nodes.map(func(node): return node.visible) == round_visible, "Meadow style %d: no_wash leaves the contact discs and shadow blobs as they were" % style)
		comparison._apply_gpu_variant(experiment, "disc_unshaded")
		var meadow_material: StandardMaterial3D = meadow_mesh.surface_get_material(0)
		var round_material: StandardMaterial3D = round_mesh.surface_get_material(0)
		check(meadow_material.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED and (style == 0 or round_material.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED), "Meadow style %d: the disc material variant changes the meadow mesh and, with an outline of its own, only that" % style)
	scenery_script.meadow_style = previous
	for key in ["wash1", "wash2", "wash3", "flatdisc"]: view.scenery._meshes.erase(key)
	view.rebuild(experiment.world.world_state)
	await create_timer(0.3).timeout
	comparison.free()


func profile_checks(view) -> void:
	var data := Main.WorldState.Geometry.new()
	for item in [[1, [Vector2.ZERO, Vector2(1000, 0), Vector2(1000, 1000), Vector2(0, 1000), Vector2.ZERO]], [2, [Vector2.ZERO, Vector2(-500, 0)]], [3, [Vector2(0, -10), Vector2(-500, -10)]]]:
		var track := Main.WorldState.TrackData.new()
		track.id = item[0]
		track.curve = Curve2D.new()
		for p in item[1]: track.curve.add_point(p)
		track.closed = track.id == 1
		data.tracks.append(track)
	var bridge := Main.WorldState.FeatureData.new()
	bridge.kind = "bridge"
	bridge.track_id = 1
	bridge.offset = 5
	bridge.half_length = 60
	data.features.append(bridge)
	data.roads.append(PackedVector2Array([Vector2(0, 1200), Vector2(1000, 1200)]))
	data.road_bridges.append({"road": 0, "interval": Vector2(450, 550)})
	var profile := Experiment.View.Infrastructure.new()
	profile.configure(view, data, [])
	check(is_equal_approx(profile.rail_height(1, 0), profile.rail_height(1, 4000)) and profile.rail_height(1, 3995) > 2, "Closed railway bridge profile wraps across its seam")
	check(is_equal_approx(profile.rail_height(1, 0), profile.rail_height(2, 0)), "A connected branch inherits bridge height at its endpoint")
	check(profile.rail_height(3, 0) == 0, "Nearby unconnected railway does not inherit bridge height")
	check(profile.rail_height(2, 150) > 0 and profile.rail_height(2, 400) == 0, "Branch approach returns smoothly to ground level")
	check(is_equal_approx(profile.road_height(0, 500), profile.ROAD_HEIGHT) and profile.road_height(0, 0) == 0, "Road bridge has a raised deck and ground-level approach")
	var pose := Main.WorldState.VehiclePose.new()
	pose.track_id = 2
	pose.track_offset = 150
	pose.transform = data.tracks[1].sample(150)
	var forward := profile.pose_frame(pose)
	pose.transform = Transform2D(pose.transform.get_rotation() + PI, pose.transform.origin)
	var backward := profile.pose_frame(pose)
	check(forward.origin.is_equal_approx(backward.origin) and forward.basis.x.dot(backward.basis.x) < -0.999, "Reversing orientation flips ramp pitch without changing height")

	var diagonal := Main.WorldState.TrackData.new()
	diagonal.id = 4
	diagonal.curve = Curve2D.new()
	diagonal.curve.add_point(Vector2(200, 1050))
	diagonal.curve.add_point(Vector2(550, 1400))
	data.tracks.append(diagonal)
	# Synthetic oblique crossing directly beside a road bridge approach.
	var crossing := Main.WorldState.FeatureData.new()
	crossing.kind = "crossing"
	crossing.track_id = 4
	crossing.transform = Transform2D(PI / 4, Vector2(350, 1200))
	crossing.offset = Vector2(150, 150).length()
	profile.configure(view, data, [crossing])
	check(profile.road_height(0, 350) == 0 and profile.road_height(0, 370) == 0, "Oblique railway crossing clips the nearby road ramp")
	check(not profile.road_guard_clear(0, 350) and profile.road_guard_clear(0, 500), "Road bridge railings open at a crossing and remain over water")
	var car := Main.WorldState.VehiclePose.new()
	car.road = 0
	car.road_offset = 350
	car.transform = Transform2D(0, Vector2(350, 1200))
	check(profile.pose_frame(car).origin.y == 0 and absf(profile.pose_frame(car).basis.x.y) < 0.001, "Road vehicle shares the level crossing height and flat pitch")
	data.roads.append(PackedVector2Array([Vector2(500, 1200), Vector2(500, 1600)]))
	profile.configure(view, data, [])
	check(is_equal_approx(profile.road_height(0, 500), profile.road_height(1, 0)), "Branch joining a raised road bridge inherits its height")
	check(not profile.road_guard_clear(0, 500), "Bridge railing leaves an opening at a T junction")
	data.roads.append(PackedVector2Array([Vector2(0, 1190), Vector2(1000, 1190)]))
	profile.configure(view, data, [])
	check(profile.road_height(2, 500) == 0, "Nearby unconnected road does not inherit a bridge elevation")


func detail_checks(experiment) -> void:
	var view = experiment.view
	var before: Dictionary = Main.WorldStore.capture(experiment.world)
	var count: int = view.scenery.meadow_count
	view.distance_details = true
	view.textured_details = true
	view.rebuild(experiment.world.world_state)
	var limited := 0
	var textured := 0
	var ranges_ok := true
	var uvs_ok := true
	for node in view.static_root.get_children():
		if node.get_meta("distance_detail", false):
			limited += 1
			ranges_ok = ranges_ok and node.visibility_range_end == view.detail_range and node.visibility_range_end_margin == 3 and node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if node.get_meta("surface_details", false):
			textured += 1
			var arrays: Array = node.mesh.surface_get_arrays(0)
			uvs_ok = uvs_ok and arrays[Mesh.ARRAY_TEX_UV].size() == arrays[Mesh.ARRAY_VERTEX].size() and node.material_override.albedo_texture != null
	var View = view.get_script()
	var crown_arrays: Array = view.scenery._meshes["crown"].surface_get_arrays(0)
	var crown_colors: PackedColorArray = crown_arrays[Mesh.ARRAY_COLOR]
	var crown_shades: Array = Array(crown_colors).map(func(color): return color.r)
	check(crown_colors.size() == crown_arrays[Mesh.ARRAY_VERTEX].size() and crown_shades.min() < crown_shades.max(), "Tree crowns are two-tone: darker underside, lit top")
	var world_state = experiment.world.world_state
	view.rebuild(world_state)
	var whole := [view.static_root.get_child_count(), view.scenery.tree_count, view.scenery.house_count, view.scenery.meadow_count, view.build_phases.keys().size()]
	view.incremental_build = true
	view.slice_usec = 1
	var sliced_frames := [0]
	var finished := [false]
	var runner := func() -> void:
		await view.rebuild(world_state)
		finished[0] = true
	runner.call()
	while not finished[0]:
		await process_frame
		sliced_frames[0] += 1
	view.incremental_build = false
	view.slice_usec = 14000
	var signature_of := func() -> Array:
		var out: Array = []
		for node in view.static_root.get_children():
			if node is MultiMeshInstance3D:
				var multi: MultiMesh = node.multimesh
				var sum := Vector3.ZERO
				for i in multi.instance_count: sum += multi.get_instance_transform(i).origin
				out.append([multi.instance_count, snappedf(sum.x, 0.001), snappedf(sum.z, 0.001)])
		return out
	var counters_of := func() -> Array: return view.scenery._counts()
	view.scenery._chunk_cache.clear()
	view.rebuild(world_state)
	var cold: Array = signature_of.call()
	var cold_counts: Array = counters_of.call()
	var regions: int = view.scenery.cache_misses
	check(regions > 0 and view.scenery.cache_hits == 0, "A first build generates every terrain and meadow region")
	view.rebuild(world_state)
	check(view.scenery.cache_misses == 0 and view.scenery.cache_hits == regions and signature_of.call() == cold and counters_of.call() == cold_counts, "An unchanged rebuild reuses every region and gives the same world")
	var cells: Dictionary = world_state.landscape_cells
	var edited = cells.keys()[0]
	var original_kind: String = cells[edited]
	cells[edited] = "field" if original_kind == "forest" else "forest"
	view.rebuild(world_state)
	var after_edit: Array = signature_of.call()
	var edit_misses: int = view.scenery.cache_misses
	view.scenery._chunk_cache.clear()
	view.rebuild(world_state)
	check(edit_misses >= 1 and after_edit == signature_of.call(), "A rebuild after editing a cell gives the same world as a cold build")
	cells[edited] = original_kind
	view.rebuild(world_state)
	check(sliced_frames[0] >= 8, "A build in slices spreads over several frames")
	check([view.static_root.get_child_count(), view.scenery.tree_count, view.scenery.house_count, view.scenery.meadow_count, view.build_phases.keys().size()] == whole, "A build in slices gives the same world as a build in one go")
	check(limited > 0 and ranges_ok, "Small vegetation uses native range, hysteresis and no shadow")
	check(View.detail_range_for(0.0) == 24.0 and View.detail_range_for(40.0) == 24.0 and View.detail_range_for(18.0) > 24.0 and View.detail_range_for(30.0) > View.detail_range_for(18.0), "The meadow detail range grows with the zoom and ends beyond 30 units")
	var adaptive: bool = view.adaptive_detail_range
	view.adaptive_detail_range = true
	experiment.set_mode(1)
	experiment._distance = 20.0
	experiment.controller._update_camera(0.0)
	var near_range: float = view.detail_range
	if not captures.is_empty(): await capture("close-zoom", experiment)
	experiment._distance = 40.0
	experiment.controller._update_camera(0.0)
	var far_range: float = view.detail_range
	check(near_range > 24.0 and far_range == 24.0 and view.static_root.get_children().filter(func(node): return node.get_meta("distance_detail", false)).all(func(node): return node.visibility_range_end == 24.0), "Zooming in widens the meadow detail range and zooming out hides the details again")
	view.adaptive_detail_range = adaptive
	experiment.controller._update_camera(0.0)
	check(textured > 0 and uvs_ok, "Atlas UVs survive house packing and region merging")
	if not captures.is_empty():
		experiment.set_process(false)
		var feature = view.scenery.geometry.features.filter(func(item): return item.kind == "cottage")[0]
		var center: Vector3 = view.point(feature.transform.origin) + Vector3(0, 0.8, 0.25)
		view.camera.position = center + Vector3(2.6, 2.2, 3.6)
		view.camera.look_at(center)
		await capture("detail-house", experiment)
		view.textured_details = false
		view.rebuild(experiment.world.world_state)
		await capture("detail-house-reference", experiment)
		experiment.set_process(true)
		experiment.controller._update_camera(0)
	view.distance_details = false
	view.textured_details = false
	view.rebuild(experiment.world.world_state)
	check(view.static_root.get_children().all(func(node): return not node.get_meta("distance_detail", false) and not node.get_meta("surface_details", false)), "Reference restores original vegetation batches and plain meshes")
	check(view.scenery.meadow_count == count and Main.WorldStore.capture(experiment.world) == before, "LOD preserves scenery placement and the entire shared simulation")
	view.distance_details = true
	view.textured_details = true
	view.rebuild(experiment.world.world_state)
	check(view.SurfaceDetails.ATLAS.get_image().has_mipmaps(), "Detail atlas imports with mipmaps")
	check(view.SurfaceDetails.supported("Android", "Adreno (TM) 610") and view.SurfaceDetails.supported("Windows", "NVIDIA"), "Distance details and surface textures are used on every device")
	check(view.SurfaceDetails.weak("Android", "Adreno (TM) 610") and view.SurfaceDetails.weak("Android", "") and not view.SurfaceDetails.weak("Android", "PowerVR BXM-8-256") and not view.SurfaceDetails.weak("Windows", "NVIDIA GeForce"), "Only Android GPUs other than the measured PowerVR count as weak")
	var shadow_view = experiment.view
	var was_landscape: bool = shadow_view.shadows_in_landscape
	var was_enabled: bool = shadow_view.shadows_enabled
	shadow_view.shadows_enabled = true
	shadow_view.shadows_in_landscape = false
	experiment.set_mode(1)
	experiment.controller.apply_shadows()
	check(not shadow_view.sun.shadow_enabled, "Weak GPUs draw no sun shadow in the landscape view")
	var blobs: int = view.scenery.shadow_blob_count
	shadow_view.fake_shadows = true
	view.rebuild(experiment.world.world_state)
	check(blobs == 0 and view.scenery.shadow_blob_count > 0 and view.scenery.shadow_blob_count >= view.scenery.house_count, "Without a landscape shadow, trees and houses get a stretched fake shadow")
	experiment.controller.apply_shadows()
	var blob_nodes: Array = view.static_root.get_children().filter(func(node): return node.get_meta("fake_blob", false))
	check(not blob_nodes.is_empty() and blob_nodes.all(func(node): return node.visible), "Fake shadows are drawn while the landscape has no sun shadow")
	experiment.set_mode(2)
	check(blob_nodes.all(func(node): return not node.visible), "Fake shadows are hidden while the real sun shadow is drawn")
	experiment.set_mode(1)
	shadow_view.fake_shadows = false
	view.rebuild(experiment.world.world_state)
	check(is_equal_approx(shadow_view.sun.light_energy, shadow_view._sun_energy * shadow_view.UNSHADOWED_SUN_BOOST), "A sun without its shadow is boosted so the scene keeps its brightness")
	experiment.set_mode(2)
	check(shadow_view.sun.shadow_enabled, "Weak GPUs still draw the sun shadow in the cab view")
	check(is_equal_approx(shadow_view.sun.light_energy, shadow_view._sun_energy), "A sun with its shadow keeps its plain energy")
	shadow_view.shadows_in_landscape = was_landscape
	shadow_view.shadows_enabled = was_enabled
	experiment.controller.apply_shadows()


func fixture_checks() -> void:
	for kind in ["regular", "stress"]:
		var comparison := Comparison.new()
		comparison.profile = "tablet"
		comparison.clock = "fixed"
		comparison.fixture = kind
		root.add_child(comparison)
		var experiment = await comparison.spawn({})
		if experiment == null:
			check(false, "Larger fixture starts")
			comparison.queue_free()
			continue
		var world = experiment.world
		var trains := 5 if kind == "stress" else 3
		var cars := 32 if kind == "stress" else 10
		check(world._trains.size() == trains and world._cars.size() == cars and world._cars.filter(func(car): return car.kind == "bus").size() == 2, "Larger fixture respects the requested train/car/bus counts: " + kind)
		var snapshot := Main.WorldStore.capture(world)
		check(Main.WorldStore.validate(snapshot) and snapshot.landscape.size() > 500, "Larger fixture is a valid shared JSON world with substantial landscape")
		check(world._cars.all(func(car): return not car.stopped), "Benchmark explicitly resumes road vehicles after loading")
		await comparison.dispose(experiment)
		experiment = await comparison.spawn(snapshot)
		world = experiment.world
		var positions: Array = world._cars.map(func(car): return car.global_position)
		for i in 120:
			for train in world._trains: train._process(1.0 / 60)
			for feature in world.world_state.features + world.world_state.road_crossings + world.world_state.rail_bridges:
				if feature.has_meta("benchmark_manual_tick"): feature._process(1.0 / 60)
			world._traffic.step(1.0 / 60)
		check(world._cars.size() == cars and world._cars.any(func(car): return car.position.distance_to(positions[world._cars.find(car)]) > 10), "Restored benchmark exercises real moving traffic: " + kind)
		check(experiment.view.models.size() == world.world_state.read_vehicles().size(), "Larger loaded fixture keeps one 3D model per real vehicle")
		await comparison.dispose(experiment)
		if kind == "regular":
			comparison.clock = "realtime"
			experiment = await comparison.spawn(snapshot)
			world = experiment.world
			check(world._traffic.is_processing() and world._trains.all(func(train): return train.is_processing()), "Real-time benchmark uses normal automatic simulation processing")
			var before: Array = world._cars.map(func(car): return car.global_position)
			# Cars start from rest and a slow first frame catches up only 4/60 s.
			await create_timer(0.5).timeout
			check(world._cars.any(func(car): return car.global_position.distance_to(before[world._cars.find(car)]) > 1), "Real-time benchmark advances traffic without manual steps")
			var gameplay: Dictionary = preload("res://experiments/view3d/gameplay_fixture.gd").populate(world)
			var lots: Array = world._features.filter(func(feature): return feature.kind == "parking")
			check(gameplay.car_passengers == 16 and world._cars.filter(func(car): return car.parked_lot != null).size() == 2, "Gameplay fixture has seated passengers and two parked cars")
			check(lots.all(func(lot): return experiment.view.scenery.clear_at(lot.to_global(Vector2(0, -20)))), "Parking clearance probe starts outside existing road and building corridors")
			snapshot = Main.WorldStore.capture(world)
			check(Main.WorldStore.validate(snapshot), "Gameplay fixture remains a valid saved world")
			experiment.view.rebuild(world.world_state)
			check(lots.all(func(lot): return not experiment.view.scenery.clear_at(lot.to_global(Vector2(0, -20)))), "New parking lots clear forest inside their rotated footprint in 3D")
			var rocks: Dictionary = preload("res://experiments/view3d/rock_fixture.gd").populate(world)
			check(rocks.rock_clusters >= 8 and rocks.boulders >= 20, "Rock fixture exercises multiple real decorative groups")
			var saved_with_rocks := Main.WorldStore.capture(world)
			experiment.view.model_lod_enabled = true
			experiment.view.rebuild(world.world_state)
			var meshes: Array = []
			for lod in 3: meshes.append(Main.RockCluster.Art.mesh(lod, false))
			var rock_batches: Array = experiment.view.static_root.get_children().filter(func(node): return node is MultiMeshInstance3D and meshes.has(node.multimesh.mesh))
			check(rock_batches.size() >= 3 and rock_batches.all(func(node): return node.material_override.vertex_color_use_as_albedo), "Rocks share three coloured instanced LOD meshes")
			var bounds_cover_rocks := true
			for batch in rock_batches:
				for i in maxi(0, batch.multimesh.visible_instance_count):
					var instance_bounds: AABB = batch.multimesh.get_instance_transform(i) * batch.multimesh.mesh.get_aabb()
					bounds_cover_rocks = bounds_cover_rocks and batch.multimesh.custom_aabb.grow(0.001).encloses(instance_bounds)
			check(bounds_cover_rocks, "Rock batches enclose complete boulders at the screen edges")
			check(meshes[0].surface_get_array_len(0) > meshes[1].surface_get_array_len(0) and meshes[1].surface_get_array_len(0) > meshes[2].surface_get_array_len(0), "Distant rock LODs reduce actual geometry")
			check(Main.WorldStore.capture(world) == saved_with_rocks, "Rock rendering preserves the shared editable world")
			var winter_colors: PackedColorArray = Main.RockCluster.Art.mesh(0, true).surface_get_arrays(0)[Mesh.ARRAY_COLOR]
			var summer_colors: PackedColorArray = meshes[0].surface_get_arrays(0)[Mesh.ARRAY_COLOR]
			check(winter_colors != summer_colors and winter_colors.size() == summer_colors.size(), "Snow changes the rock caps while keeping the same shape")
			await comparison.dispose(experiment)
		comparison.queue_free()
		await process_frame
