extends SceneTree
## Small pictures of the finished worlds (Vesnička, Městečko, U vody) with their counts and refused parts.
## Without --out only the text is printed and no window is needed.
##   godot --path . --script res://tools/world_presets_capture.gd -- --kinds=village --seeds=1,2,3 [--out=C:/temp/x] [--shots=map,open,street,over] [--season=winter] [--phase=evening] [--tag=winter]
## --live=300 then lets every world live for so many seconds of game time and reports waits, travel and walks.
const Support := preload("res://tests/test_support.gd")
const Presets := preload("res://scripts/world_presets/world_presets.gd")
const Watch := preload("res://tests/simulation/play_watch.gd")
const Gesture := preload("res://tests/simulation/play_gesture.gd")
const ViewMode := preload("res://scripts/view3d/view_mode.gd")
var _world
var _out := ""
var _live := 0.0
var _season := ""
var _phase := ""
var _tag := ""


func _initialize() -> void:
	_run.call_deferred()


func _shot(name: String) -> void:
	await create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(name + ".png"))


func _run() -> void:
	var kinds: PackedStringArray = Presets.LAYOUTS.keys()
	var seeds: PackedStringArray = ["1", "2", "3"]
	var shots: PackedStringArray = ["map"]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--kinds="): kinds = arg.trim_prefix("--kinds=").split(",")
		if arg.begins_with("--seeds="): seeds = arg.trim_prefix("--seeds=").split(",")
		if arg.begins_with("--shots="): shots = arg.trim_prefix("--shots=").split(",")
		if arg.begins_with("--live="): _live = float(arg.trim_prefix("--live="))
		if arg.begins_with("--season="): _season = arg.trim_prefix("--season=")
		if arg.begins_with("--phase="): _phase = arg.trim_prefix("--phase=")
		if arg.begins_with("--tag="): _tag = arg.trim_prefix("--tag=")
		if arg.begins_with("--out="): _out = arg.trim_prefix("--out=")
	_world = await Support.fresh_world(self, null, false, true)
	if not _out.is_empty(): root.size = Vector2i(1280, 900)
	await create_timer(0.3).timeout
	for kind in kinds:
		for seed_text in seeds: await _show(kind, int(seed_text), shots)
	quit()


func _show(kind: String, seed_value: int, shots: PackedStringArray) -> void:
	_world._reset_world()
	var empty: Dictionary = _world._capture_history_state()
	var started := Time.get_ticks_usec()
	var built = Presets.build(_world, kind, seed_value, empty)
	print("%s %d: %.0f ms, variant %d, failed %s, discarded %s, refused %s" % [kind, seed_value, (Time.get_ticks_usec() - started) / 1000.0, built.plan.variant, built.failed, built.discarded, built.refused])
	var counts := {}
	for feature in _world._features: counts[feature.kind] = counts.get(feature.kind, 0) + 1
	for car in _world._cars: counts["v:" + car.kind] = counts.get("v:" + car.kind, 0) + 1
	for item in _world._cargo: counts["p:" + item.character_kind] = counts.get("p:" + item.character_kind, 0) + 1
	print("  trains %d stations %d tracks %d roads %d walks %d zebras %d lights %d signs %d %s" % [_world._trains.size(), _world._stations.size(), _world._tracks.size(), _world._roads.paths.size(), _world._walkways.paths.size(), _world._walkways.pedestrian_crossings.roads.size(), _world._roads.traffic_lights.size(), _world._roads.signs.size(), counts])
	if _live > 0.0: _simulate(_live)
	if _out.is_empty(): return
	# The requested season and day phase for this picture (the reset world is summer by day).
	if not _season.is_empty(): _world._set_season(_season)
	if _phase == "evening": _world._set_day_phase("evening")
	elif _phase == "night": _world._set_day_phase("night")
	elif _phase == "day": _world._set_day_phase("day")
	_world.world_state.notify_edited()
	var name := "%s-%d" % [kind, seed_value] + ("-" + _tag if not _tag.is_empty() else "")
	_world._frame_view(built.plan.view)
	if "open" in shots: await _shot(name + "-open")
	if "map" in shots:
		var area: Rect2 = _world._scene_bounds(false).merge(built.plan.view)
		for path in _world._roads.paths:
			for point in path: area = area.expand(point)
		area = area.grow(80)
		var zoom := minf(root.size.x / area.size.x, root.size.y / area.size.y)
		_world._camera.zoom = Vector2.ONE * zoom
		_world._camera.position = area.get_center() - Vector2(root.size) * 0.5 / zoom
		_world._toolbar.visible = false
		await _shot(name + "-map")
		_world._toolbar.visible = true
	if "street" not in shots and "over" not in shots: return
	_world._toolbar.activate(_world.Toolbar.Action.VIEW_3D)
	var mode = _world.view_mode
	mode.set_mode(ViewMode.LANDSCAPE)
	mode.view.model_lod_enabled = true
	await _settled(mode)
	mode._focus = mode.view.point(built.plan.view.get_center())
	mode._distance = 24.0
	mode._yaw = 0.0 if built.plan.flip.y > 0.0 else PI
	mode._snap = true
	await _settled(mode)
	if "over" in shots: await _shot(name + "-over")
	if "street" in shots:
		mode.set_mode(ViewMode.CAB, _world._cars[0].get_instance_id())
		await _settled(mode)
		await create_timer(2.0).timeout
		await _shot(name + "-street")
	_world.set_view_mode(ViewMode.MAP)


func _settled(mode) -> void:
	for i in 1500:
		await process_frame
		if i > 20 and not mode.preparing: return


## The step of tests/play_simulation_test.gd: the engine stands, the world advances once per step.
func _simulate(seconds: float) -> void:
	const STEP := 1.0 / 30.0
	var watch := Watch.new()
	var held: Array = Gesture.hold_simulation(_world)
	var issues := {}
	var travel := {}
	var last := {}
	var still := {}
	var longest_walk := 0.0
	var movers: Array = _world._cars + _world._trains + _world._boats
	for i in int(seconds / STEP):
		_world._process(STEP)
		for node in _world._trains + _world._boats: node._process(STEP)
		for feature in _world._features:
			if feature.has_method("_process"): feature._process(STEP)
		_world._traffic.step(STEP, _world._traffic.FINE_STEP)
		for node in [_world._helpers, _world._walks, _world._takers, _world._invitations]: node._process(STEP)
		Support.advance_animations(self, STEP)
		# The watch reports every walk over 35 s; ways through a whole settlement are longer, so their time counts here.
		for walk in watch._walking.values(): longest_walk = maxf(longest_walk, walk.time)
		for issue in watch.tick(_world, STEP): issues["%s %s" % [issue.code, issue.detail]] = snappedf(i * STEP, 0.1)
		for mover in movers:
			var at: Vector2 = mover.cars[0].global_position if mover.get("cars") is Array else mover.global_position
			var moved: float = at.distance_to(last.get(mover, at))
			travel[mover] = travel.get(mover, 0.0) + moved
			var rest: Vector2 = still.get(mover, Vector2.ZERO)
			rest.x = rest.x + STEP if moved < 0.05 else 0.0
			still[mover] = Vector2(rest.x, maxf(rest.y, rest.x))
			last[mover] = at
	Gesture.release_simulation(held)
	for issue in watch.inspect(_world): issues["%s %s" % [issue.code, issue.detail]] = "end"
	print("  live %.0f s: longest wait %.1f, longest walk %.0f, issues %s, walks %s" % [seconds, watch.longest_wait, longest_walk, issues, watch.take_stories()])
	print("  travel ", movers.map(func(mover): return "%s %d/still %d" % [mover.get("kind") if mover.get("kind") is String else mover.get_script().resource_path.get_file().get_basename(), travel[mover], still[mover].y]))
