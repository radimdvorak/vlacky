extends Node
## Character Art VI-A reduced Android walk benchmark (probe APK main scene
## via tools/android.ps1 -WalkProbe; wrapper tools/character-walk-android.ps1).
## Same regular fixture, overhead camera and 90 walking figures as the PC
## `--measure-frame` tool mode, A/B/B/A over the walk switch, plus a
## start/stop churn segment, a camera orbit segment and a close-up segment.
## Every segment starts from the identical reset scene (same homes, routes
## and camera), so position, LOD and animated counts cannot drift between
## segments. The 3D view lives in a SubViewport inside a
## SubViewportContainer (like the game), so a window screenshot shows the
## 3D picture; the wrapper screenshots the window on the WALKPROBE_CLOSEUP
## marker, which is emitted only once a steady close-up of a striding
## walker has actually been drawn.
## Prints one `WALKBENCH {...}` JSON per segment and `WALKPROBE_DONE` at the
## end; also runnable on PC: godot --path . res://experiments/view3d/walk_benchmark.tscn
## VII-C mode "a7res" (single APK): the a7wish_live scene (5+3 figures
## in frame, full spawned world, traffic restored per segment, wishes
## live) with walking OFF, measuring only the physical SubViewport
## render size at 100/85/70 % (view_mode.gd container-scale path, never
## the root window or scaling_3d_scale), then a short 24+12 limit-16
## confirmation (static vs joint_shader16). A WINDOW marker with a
## held identical pose follows every resolution arm for the wrapper's
## window screenshot.
## Per segment: frame P50/P95/P99, `view.sync`, `model_lod.update` and the
## real whole-frame `main_update` (previous post-draw to frame-pre-draw,
## the same definition as experiments/view3d/comparison.gd), draw calls,
## primitives, memories, slot holders (max and end), new holders / material
## restores / destroyed instances with per-second rates, travelled distance
## and rendered/animated walker counts.
const Main := preload("res://scripts/main.gd")
const View := preload("res://scripts/view3d/world_view.gd")
const Fixtures := preload("res://experiments/view3d/fixtures.gd")
const ShadowCompatibility := preload("res://scripts/view3d/shadow_compatibility.gd")
const ViewMode := preload("res://scripts/view3d/view_mode.gd")
const PersonWalk := preload("res://scripts/view3d/person_walk.gd")
const Probe := preload("res://scripts/cpu_probe.gd")
const FrameGuard := preload("res://scripts/view3d/frame_guard.gd")
const WishProbeMain := preload("res://experiments/view3d/wish_probe_main.gd")
const WALKERS := 90
const SEGMENT_SECONDS := 4.0
const WALK_SPEED := 70.0
const METRES_PER_UNIT := 0.02

var _world
var _view
var _container: SubViewportContainer
var _viewport: SubViewport
var _people: Array = []
## Joint modes (VI integration): the animal half of the crowd and the
## fixture vehicles whose travelled distance is reported per segment.
var _animals: Array = []
var _vehicles: Array = []
var _chase_counts := {}
var _center := Vector3.ZERO
var _pre_draw_usec := 0
var _dist_prev := PackedVector2Array()
var _dist_animal_prev := PackedVector2Array()
var _dist_vehicle_prev := PackedVector2Array()
var _dist_total := 0.0
var _dist_animals := 0.0
var _dist_vehicles := 0.0
## Walk variant baked into the probe build via ProjectSettings
## `experiment/walk_mode` (tools/android.ps1 -WalkMode): "shader" is the
## VI-A probe, "rigid" the VI-A2 static-vs-rigid-parts A/B (no shader
## segment runs at all, so it is safe on PowerVR devices).
var _walk_mode := "shader"
## Spawned walker count (WALKERS normally; 24 in the a7l realistic mode).
var _walkers := WALKERS
## Baked animated limit (experiment/walk_limit, wrapper -WalkLimit);
## segment modes shader32/shader16 override it per segment.
var _walk_limit := 32
## VII-C a7res: physical SubViewport factor of the current arm
## (1.0 / 0.85 / 0.70); applied by _resize_probe like view_mode.gd.
var _render_factor := 1.0
## Scaling mode ("scale"): figures beyond these counts are parked out
## of frame for the segment (smaller crowds are a subset of the 36
## positions); defaults keep every other mode at the full crowd.
var _scale_persons := 24
var _scale_animals := 12
## Fixture traffic transforms at probe start, restored per segment in
## scale mode so every segment starts from the same traffic state.
var _traffic_snapshot := {}
var _first_shader_done := false
## VII-A a7wish mode: _segment records per-frame wish/traffic rows and the
## conditional wish-frame statistics while this is set.
var _wish_active := false
var _wish_live := false


func _ready() -> void:
	AudioServer.set_bus_mute(0, true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	get_tree().root.size = Vector2i(1280, 720)
	RenderingServer.frame_pre_draw.connect(func() -> void: _pre_draw_usec = Time.get_ticks_usec())
	_run.call_deferred()


func _percentile(sorted_values: Array, q: float) -> float:
	if sorted_values.is_empty():
		return 0.0
	var idx := clampi(int(ceil(q * sorted_values.size())) - 1, 0, sorted_values.size() - 1)
	return float(sorted_values[idx])


func _mean(values: Array) -> float:
	var total := 0.0
	for value in values:
		total += float(value)
	return total / maxf(1.0, float(values.size()))


func _home(i: int) -> Vector2:
	return Vector2(700 + (i % 14) * 24, 545 + (i / 14) * 26)


## Joint-mode segment length: the baked Android builds measure long
## (25 s); a PC run may override with --walk-seconds=<n> user arg.
## Game-style sizing (view_mode.gd _resize at render factor 1): the
## SubViewport renders at the visible-rect size and the container fills
## the window with it.
func _resize_probe() -> void:
	var size := get_viewport().get_visible_rect().size
	if size.x < 2.0 or size.y < 2.0:
		size = Vector2(_viewport.size)
	# Physical render size (VII-C a7res arms): the SubViewport itself
	# renders at factor * window size and the container upscales it to
	# the window, exactly like view_mode.gd _resize. The root window,
	# UI canvas and scaling_3d_scale stay untouched; at factor 1.0
	# this is the previous full-size behaviour.
	_viewport.size = Vector2i(maxi(2, roundi(size.x * _render_factor)), maxi(2, roundi(size.y * _render_factor)))
	_container.position = Vector2.ZERO
	_container.size = Vector2(_viewport.size)
	_container.scale = Vector2(size.x / float(_viewport.size.x), size.y / float(_viewport.size.y))


func _joint_seconds() -> float:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--walk-seconds="):
			return maxf(2.0, float(arg.trim_prefix("--walk-seconds=")))
	return 25.0 if OS.get_name() == "Android" else 8.0


## VII-C a7res arm length (measured window, warm-up excluded by the
## segment call): 18 s on Android, 8 s on PC; --walk-seconds overrides.
func _res_seconds() -> float:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--walk-seconds="):
			return maxf(2.0, float(arg.trim_prefix("--walk-seconds=")))
	return 18.0 if OS.get_name() == "Android" else 8.0


func _run() -> void:
	_walk_mode = String(ProjectSettings.get_setting("experiment/walk_mode", "shader"))
	var intermediate := _walk_mode == "a7res80"
	var sync_comparison := _walk_mode == "a7sync"
	var closure := _walk_mode == "a7final"
	if intermediate or sync_comparison or closure: _walk_mode = "a7res"
	if _walk_mode not in ["rigid", "a7", "a7r", "a7s", "a7x", "a7l", "joint", "jointr", "scale", "closeup", "a7wish", "a7wish_live", "a7res"]:
		_walk_mode = "shader"
	# PC runs override the baked mode from the command line (the APK
	# path never passes user args, so this cannot affect device runs).
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--walk-mode="):
			var requested := arg.trim_prefix("--walk-mode=")
			if requested in ["shader", "rigid", "joint", "jointr", "scale", "closeup", "a7wish", "a7wish_live", "a7res"]:
				_walk_mode = requested
	# a7res reuses the live-wishes recording path (counters without
	# per-frame prints or jsonl rows), so its scene matches a7wish_live.
	_wish_live = _walk_mode == "a7wish_live" or _walk_mode == "a7res"
	if _walk_mode == "a7wish_live": _walk_mode = "a7wish"
	_walk_limit = PersonWalk.normalize_animated_limit(
		int(ProjectSettings.get_setting("experiment/walk_limit", 32)))
	if _walk_mode == "a7l" or _walk_mode == "joint" or _walk_mode == "jointr" or _walk_mode == "scale" or _walk_mode == "closeup" or _walk_mode == "a7wish" or _walk_mode == "a7res":
		# Realistic crowd size for the limit measurement (the other
		# A7 modes spawn the 90-walker stress crowd).
		_walkers = 24
	var powervr: bool = ShadowCompatibility.required(OS.get_name(), RenderingServer.get_current_rendering_method(), RenderingServer.get_video_adapter_name())
	print("WALKBENCH ", JSON.stringify({
		"start": true, "os": OS.get_name(), "adapter": RenderingServer.get_video_adapter_name(),
		"powervr_required": powervr, "walkers": _walkers, "walk_limit": _walk_limit, "walk_mode": ProjectSettings.get_setting("experiment/walk_mode") if closure or sync_comparison or intermediate else _walk_mode,
		"wish_live": _wish_live,
		"walk_powervr_blocked": powervr and not PersonWalk.POWERVR_VARIANT_VERIFIED and not _walk_mode in ["rigid", "joint", "jointr", "a7wish"],
	}))
	_world = load("res://main.tscn").instantiate()
	if _walk_mode == "a7wish" or _walk_mode == "a7res":
		# Derived Main (WishProbeMain) before add_child, only in this mode:
		# setup calls already run the timing override, and both A/B arms
		# share the class (arm B only sets wish_skip).
		_world.set_script(WishProbeMain)
	_world.persistence_enabled = false
	add_child(_world)
	_world._soundscape.set_enabled(false)
	_world._set_appearance("light")
	_world._set_evening(false)
	_world._set_weather("clear")
	_world._set_season("summer")
	Fixtures.populate(_world, "regular")
	# The container is what makes the sub-viewport visible in the window
	# (and therefore in the wrapper's screencap); a bare SubViewport would
	# render into the void.
	# High canvas layer: the instantiated game scene keeps its 2D map and
	# UI in canvas layers above the default layer, so a plain container
	# here was covered by the 2D map in window screenshots (the 3D
	# close-up existed only in the viewport texture). Layer 100 puts the
	# probe viewport on top of the whole window for screencaps.
	var canvas_layer := CanvasLayer.new()
	canvas_layer.layer = 100
	add_child(canvas_layer)
	_container = SubViewportContainer.new()
	# Mirror the game's display path (view_mode.gd _ready/_resize): no
	# stretch, the container is sized in viewport pixels and scaled to
	# the visible rect by _resize_probe(). The stretch=true variant
	# rendered into its SubViewport fine but never reached the Android
	# window (screencaps showed only the clear colour).
	_container.stretch = false
	_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas_layer.add_child(_container)
	_viewport = SubViewport.new()
	var win_size := get_window().size
	if win_size.x <= 0 or win_size.y <= 0:
		win_size = DisplayServer.window_get_size()
	if win_size.x <= 0 or win_size.y <= 0:
		win_size = Vector2i(1280, 720)
	_viewport.size = win_size
	_viewport.msaa_3d = ViewMode.android_msaa(RenderingServer.get_video_adapter_name()) if closure else Viewport.MSAA_2X
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.own_world_3d = true
	_container.add_child(_viewport)
	# Mirror the game's 3D switch (`view_mode.gd` set_mode): cull the whole
	# 2D map and toolbar from the window canvas and keep only this
	# container visible through the overlay bit. Without this the probe
	# window draws the 2D world over the 3D scene and every measured
	# frame includes 2D rasterization the real game never pays in 3D
	# (the first A7 run was invalid for exactly this reason).
	_container.visibility_layer |= ViewMode.OVERLAY_BIT
	get_viewport().canvas_cull_mask = ViewMode.OVERLAY_BIT
	_view = View.new()
	_view.model_lod_enabled = true
	if closure:
		if _view.options.uses_painted_ground(OS.get_name(), RenderingServer.get_video_adapter_name()):
			_view.use_painted_shadows()
		_view.shadows_enabled = _world.shadows_3d and _view.options.allows_shadows()
		_view.compact_shadows = _view.options.uses_compact_shadows(OS.get_name())
	_viewport.add_child(_view)
	if closure:
		# Same landscape branch as ViewMode.apply_shadows(), without starting
		# the production controller or its second viewport in this probe.
		_view.landscape_shadows_active = true
		_view.sun.shadow_enabled = _view.shadows_enabled and _view.shadows_in_landscape
		_view.refresh_sun()
		_view.set_fake_shadows_visible(_view.fake_shadows and not _view.painted_shadows and not _view.sun.shadow_enabled)
		print("WALKPROBE_CLOSURE_SHADOWS ", JSON.stringify({"sun": _view.sun.shadow_enabled,
			"painted": _view.painted_shadows, "fake": _view.fake_shadows_visible,
			"compact": _view.compact_shadows, "msaa": _viewport.msaa_3d}))
	await get_tree().process_frame
	# The window size can settle only after the first frame (notably on
	# Android); adopt the real size once it is known.
	get_viewport().size_changed.connect(_resize_probe)
	_resize_probe()
	await _view.rebuild(_world.world_state)
	_view.sync()
	var focus: Vector3 = _view.point(Vector2(820, 520), 0.2)
	_center = focus
	for i in _walkers:
		_people.append(_spawn(i))
	if _walk_mode == "joint" or _walk_mode == "jointr" or _walk_mode == "scale" or _walk_mode == "closeup" or _walk_mode == "a7wish" or _walk_mode == "a7res":
		for i in 12:
			_animals.append(_spawn_animal(i))
	_vehicles.append_array(_world._trains)
	_vehicles.append_array(_world._cars)
	_snapshot_traffic()
	_reset_scene()
	await _settle(4)
	print("WALKPROBE_DIAG ", JSON.stringify({
		"viewport": [_viewport.size.x, _viewport.size.y],
		"window": [get_window().size.x, get_window().size.y],
		"payloads": _view.payloads.size(), "counts": _counts(false),
		"animals": _animals.size(), "vehicles": _vehicles.size(),
		"world_cargo": _world._cargo.size(),
		"world_characters": _world._cargo.filter(func(item): return not item.character_kind.is_empty()).size(),
		"canvas_cull_mask": get_viewport().canvas_cull_mask,
		"overlay_bit": ViewMode.OVERLAY_BIT,
		"map_and_toolbar_culled": get_viewport().canvas_cull_mask == ViewMode.OVERLAY_BIT,
	}))
	# The VLACKY-5 shader isolation that used to run here is concluded
	# (results in work/character-art-vi.md); this probe never creates a
	# walk shader/material itself, on any device.
	if _walk_mode == "a7l":
		# Realistic limit measurement: 24 walkers, overhead + chase,
		# envelope A / B32 / B16 / A per scene (B16 in the same run so
		# the comparison is against the same thermal window; the
		# evaluation decides whether B16 was needed at all).
		for scene in ["overhead", "chase"]:
			for seg_mode in ["static", "shader32", "shader16", "static"]:
				await _segment(scene + "-walk24", seg_mode, 25.0, scene)
			print("WALKPROBE_SCENE_DONE ", scene)
		print("WALKPROBE_MEASURED")
	elif _walk_mode == "a7x":
		# Combined single run: confirmatory reverse-order chase
		# (C/B/A/A/B/C) followed by the leg-shadow ABBA (overhead,
		# rigid parts), so the tablet heats up only once.
		for seg_mode in ["rigid", "shader", "static", "static", "shader", "rigid"]:
			await _segment("chase-walk90", seg_mode, 25.0, "chase")
		await _segment("shadow90", "rigid", 25.0, "overhead", true)
		await _segment("shadow90", "rigid", 25.0, "overhead", false)
		await _segment("shadow90", "rigid", 25.0, "overhead", false)
		await _segment("shadow90", "rigid", 25.0, "overhead", true)
		print("WALKPROBE_MEASURED")
	elif _walk_mode == "a7r":
		# Confirmatory reverse-order run (chase scene only, the scene
		# with the largest steady P95 increment in the main run):
		# C/B/A/A/B/A mirrored to C/B/A/A/B/C order.
		for seg_mode in ["rigid", "shader", "static", "static", "shader", "rigid"]:
			await _segment("chase-walk90", seg_mode, 25.0, "chase")
		print("WALKPROBE_MEASURED")
	elif _walk_mode == "a7s":
		# Phase 3 leg-shadow A/B/B/A (overhead, rigid parts, shadow on
		# = A, shadow off = B), 25 s per segment.
		await _segment("shadow90", "rigid", 25.0, "overhead", true)
		await _segment("shadow90", "rigid", 25.0, "overhead", false)
		await _segment("shadow90", "rigid", 25.0, "overhead", false)
		await _segment("shadow90", "rigid", 25.0, "overhead", true)
		print("WALKPROBE_MEASURED")
	elif _walk_mode == "a7":
		# VI-A3 A7 joint verification (single APK for every run): short
		# functional block first (auto request must resolve to the
		# shader on Adreno; close-ups prove both techniques pose the
		# figure), then the measured scenes overhead/chase/orbit, each
		# A/B/C/C/B/A (static/shader/rigid) at 25 s per segment. The
		# visual segment (game view, root-texture saves) runs last,
		# after WALKPROBE_MEASURED, so it cannot disturb the numbers.
		await _segment("func-auto", "auto", 6.0, "overhead")
		await _closeup_segment_mode("shader")
		await _closeup_segment_mode("rigid")
		print("WALKPROBE_PHASE1DONE")
		for scene in ["overhead", "chase", "orbit"]:
			for seg_mode in ["static", "shader", "rigid", "rigid", "shader", "static"]:
				await _segment(scene + "-walk90", seg_mode, 25.0, scene)
			print("WALKPROBE_SCENE_DONE ", scene)
		print("WALKPROBE_MEASURED")
		await _visual_segment(true)
	elif _walk_mode == "scale":
		# A7 scaling/limits comparison in one run: crowd sizes
		# 8 / 16 / 24 / 36 (persons+animals), static then shader
		# back-to-back per size, same joint camera and traffic start
		# for every segment; size 36 also runs the shared limits 8
		# and 16. One proof frame per size before its pair.
		var scale_s := _joint_seconds()
		for entry in [[5, 3], [11, 5], [16, 8], [24, 12]]:
			_scale_persons = int(entry[0])
			_scale_animals = int(entry[1])
			var total := _scale_persons + _scale_animals
			await _scale_shot(total)
			await _segment("scale-%d-static" % total, "joint_static", scale_s, "joint", true, false, 5.0)
			await _segment("scale-%d-shader" % total, "joint_shader", scale_s, "joint", true, false, 5.0)
			if total == 36:
				await _segment("scale-36-shader8", "joint_shader8", scale_s, "joint", true, false, 5.0)
				await _segment("scale-36-shader16", "joint_shader16", scale_s, "joint", true, false, 5.0)
		print("WALKPROBE_MEASURED")
	elif closure:
		_wish_active = true
		_scale_persons = 24
		_scale_animals = 12
		_render_factor = 0.8
		_resize_probe()
		await _segment("a7res-final-on16", "joint_shader16", 25.0, "joint", true, false, 5.0)
		_wish_active = false
		print("WALKPROBE_MEASURED")
	elif sync_comparison:
		# VII-D uses the VII-C scenes at their unchanged default buffer size.
		_wish_active = true
		_scale_persons = 5
		_scale_animals = 3
		await _segment("a7res-100", "joint_static", _res_seconds(), "joint", true, false, 5.0)
		_scale_persons = 24
		_scale_animals = 12
		await _segment("a7res-confirm-on16", "joint_shader16", _res_seconds(), "joint", true, false, 5.0)
		_wish_active = false
		print("WALKPROBE_MEASURED")
	elif intermediate:
		# Only the intermediate scale, plus a matching full-size proof shot.
		_scale_persons = 5
		_scale_animals = 3
		await _window_shot("100")
		_render_factor = 0.8
		_resize_probe()
		await _settle(4)
		_wish_active = true
		await _segment("a7res-80", "joint_static", _res_seconds(), "joint", true, false, 5.0)
		_wish_active = false
		await _window_shot("80")
		_scale_persons = 24
		_scale_animals = 12
		_wish_active = true
		await _segment("a7res-80-on16", "joint_shader16", _res_seconds() * 0.55, "joint", true, false, 3.0)
		_wish_active = false
		print("WALKPROBE_MEASURED")
	elif _walk_mode == "a7res":
		# VII-C render-resolution isolation in one APK: the a7wish_live
		# scene exactly (5 persons + 3 animals visible of the full
		# spawned world, joint camera, traffic restored per segment,
		# wishes live), walking OFF in every resolution arm so the
		# SubViewport size is the only variable (same view, shadows
		# and MSAA). Arms run 100 -> 85 -> 70 % at 18 s measured after
		# a 5 s warm-up; a WINDOW hold follows each arm. The run ends
		# with 24+12 visible so both groups can exercise a shared limit 16.
		# Compare animated 100% against the highest fixed scale that
		# meets the 40 ms P95 target in the resolution arms, or 70%
		# if all three miss it.
		var res_s := _res_seconds()
		_scale_persons = 5
		_scale_animals = 3
		var candidate := 0.7
		var candidate_found := false
		for entry in [[1.0, "100"], [0.85, "85"], [0.7, "70"]]:
			_render_factor = float(entry[0])
			_resize_probe()
			print("WALKPROBE_RESOLUTION ", JSON.stringify({
				"label": "a7res-" + String(entry[1]), "factor": _render_factor,
				"viewport": [_viewport.size.x, _viewport.size.y],
				"window": [get_window().size.x, get_window().size.y]}))
			await _settle(4)
			_wish_active = true
			var p95 := await _segment("a7res-" + String(entry[1]), "joint_static", res_s, "joint", true, false, 5.0)
			if not candidate_found and p95 > 0.0 and p95 <= 40.0:
				candidate = _render_factor
				candidate_found = true
			_wish_active = false
			await _window_shot(String(entry[1]))
		_render_factor = 1.0
		_resize_probe()
		_scale_persons = 24
		_scale_animals = 12
		var confirm_s := res_s * 0.55
		_wish_active = true
		await _segment("a7res-confirm-static", "joint_static", confirm_s, "joint", true, false, 3.0)
		await _segment("a7res-confirm-on16", "joint_shader16", confirm_s, "joint", true, false, 3.0)
		if candidate < 1.0:
			_render_factor = candidate
			_resize_probe()
			await _segment("a7res-confirm-candidate16", "joint_shader16", confirm_s, "joint", true, false, 3.0)
		# Optional single guard-auto run in the heavier 24+12 scene
		# (walking on, limit 16): the production FrameGuard is fed the
		# measured frame times and its scale is applied as the physical
		# SubViewport factor; switch times land in the segment report
		# (guard_switches) and per-frame ms in vlacky-a7res-guard.jsonl.
		# In the static arms above the guard would stay calm; here the
		# heavier animated scene is what may push it over budget.
		_render_factor = 1.0
		_resize_probe()
		await _segment("a7res-guard-auto", "joint_shader16", _joint_seconds(), "joint", true, false, 5.0, true)
		_render_factor = 1.0
		_resize_probe()
		_wish_active = false
		print("WALKPROBE_MEASURED")
	elif _walk_mode == "a7wish":
		# VII-A _refresh_wishes isolator on the exact scale-8 scene (5
		# persons + 3 animals visible, joint_static, joint camera, probe
		# VSync/size unchanged): A/B/B/A at the joint segment length, 5 s
		# warm-up excluded. Arm A runs the production wishes body through
		# the timing override; arm B skips it (wishes then freeze for the
		# segment — that frozen state is the isolation, so read B as
		# "wishes cost removed", not as a playable variant). No proof
		# shots in this mode.
		var wish_s := _joint_seconds()
		_scale_persons = 5
		_scale_animals = 3
		var arm_no := 0
		# Compare two revisions with wishes running and without detailed probes.
		var arms := ["A", "A"] if _wish_live else ["A", "B", "B", "A"]
		for arm in arms:
			arm_no += 1
			_world.wish_skip = arm == "B"
			_wish_active = true
			await _segment("a7wish-%s%d" % [arm, arm_no], "joint_static", wish_s, "joint", true, false, 5.0)
			_wish_active = false
		print("WALKPROBE_MEASURED")
	elif _walk_mode == "closeup":
		# Appearance-only shortcut (G73 rigid animal look): skip the
		# measured segments and go straight to the animal close-up.
		await _animal_closeup_segment("rigid")
		print("WALKPROBE_MEASURED")
	elif _walk_mode == "joint" or _walk_mode == "jointr":
		# VI integration joint scene: 24 persons + 12 animals (all five
		# species) over the moving fixture traffic. A/B/B/A static vs
		# the joint technique (shader in "joint" for A7, rigid parts in
		# "jointr" for G73), then the shared-limit cycle segment
		# (32/16/8/0/32) and an animal close-up proof frame.
		var joint_tech := "shader" if _walk_mode == "joint" else "rigid"
		var joint_s := _joint_seconds()
		for seg_mode in ["joint_static", "joint_" + joint_tech, "joint_" + joint_tech, "joint_static"]:
			await _segment("joint-overhead", seg_mode, joint_s, "joint")
		await _segment("joint-limits", "joint_" + joint_tech, joint_s * 1.2, "joint", true, true)
		await _animal_closeup_segment(joint_tech)
		print("WALKPROBE_MEASURED")
	elif _walk_mode == "rigid":
		# VI-A2 targeted A/B (original sequence, leg shadows on
		# throughout, close-up in the same configuration), then the
		# leg-shadow comparison in its own segments after the
		# close-up; the helper switch is restored to shadows-on
		# after them so nothing downstream measures a different
		# configuration. WALKPROBE_MEASURED marks the end of all
		# measured segments: the wrapper writes results.json there,
		# before the (unmeasured) visual segment.
		await _segment("walk90", "static")
		await _segment("walk90", "rigid")
		await _segment("walk90", "rigid")
		await _segment("walk90", "static")
		await _closeup_segment()
		await _segment("shadow90", "rigid", SEGMENT_SECONDS, "overhead", true)
		await _segment("shadow90", "rigid", SEGMENT_SECONDS, "overhead", false)
		var h2 = _helper()
		if h2 != null and not h2.rigid_leg_shadow:
			_apply_walk_mode("static")
			_view.sync()
			h2 = _helper()
			if h2 != null:
				h2.rigid_leg_shadow = true
			_apply_walk_mode("rigid")
			_view.sync()
		print("WALKPROBE_MEASURED")
		await _visual_segment()
	else:
		for round_no in 2:
			for walk_on in ([false, true, true, false] if round_no == 0 else [true, false, false, true]):
				await _segment("walk90", "shader" if walk_on else "static")
		await _churn_segment()
		await _segment("orbit90", "shader", 5.0, "orbit")
		await _closeup_segment()
		print("WALKPROBE_MEASURED")
	print("WALKPROBE_DONE")
	get_tree().quit(0)


## Set the walk variant for a segment ("static" / "shader" / "rigid" /
## "auto", optionally shader32/shader16 for a per-segment animated
## limit override; plain modes use the baked -WalkLimit).
func _apply_walk_mode(mode: String) -> void:
	var base_mode := mode
	var limit_req := _walk_limit
	if mode == "shader32":
		base_mode = "shader"
		limit_req = 32
	elif mode == "shader16":
		base_mode = "shader"
		limit_req = 16
	elif mode.begins_with("joint_"):
		var joint_base := mode.trim_prefix("joint_")
		if joint_base == "shader8":
			base_mode = "shader"
			limit_req = 8
		elif joint_base == "shader16":
			base_mode = "shader"
			limit_req = 16
		else:
			base_mode = joint_base
	_view.options.person_walk_request = "off" if base_mode == "static" else base_mode
	_view.options.person_walk_max_animated = PersonWalk.normalize_animated_limit(limit_req)
	if mode.begins_with("joint_"):
		# Joint scene: the animal request follows the person request
		# (joint_static / joint_shader / joint_rigid, plus the scale
		# mode's per-segment limits joint_shader8/joint_shader16).
		_view.options.animal_walk_request = "off" if base_mode == "static" else base_mode


func _animal_home(i: int) -> Vector2:
	return Vector2(712 + (i % 6) * 52, 565 + (i / 6) * 52)


## Joint-scene homes (VI integration): a compact crowd around the joint
## camera centre (868, 623) so every figure stays inside the overhead
## frustum for the whole segment — on the first joint runs the crowd
## simply walked east out of frame (walkers_rendered_min fell to 0).
func _joint_person_home(i: int) -> Vector2:
	return Vector2(868.0 + (float(i % 8) - 3.5) * 30.0, 623.0 + float(i / 8 - 1) * 46.0)


func _joint_animal_home(i: int) -> Vector2:
	return Vector2(868.0 + (float(i % 6) - 2.5) * 34.0, 660.0 + float(i / 6) * 36.0)


## Pacing for the joint crowd: each walker strolls back and forth along
## its own east-west lane inside the framed area and turns around at the
## lane ends (the Cargo arrival callback starts the return leg — real
## walking there and back, no teleports). Lane ends are clamped to the
## framed span around the camera centre, so nobody leaves the frustum
## or drops to LOD 2 mid-segment; travelled distance keeps accumulating
## across the turns.
func _pace_start(item: Main.Cargo, home: Vector2) -> void:
	var lo := maxf(730.0, home.x - 60.0)
	var hi := minf(1006.0, home.x + 60.0)
	_pace_leg(item, lo, hi, item.get_instance_id() % 2 == 0)


func _pace_leg(item: Main.Cargo, lo: float, hi: float, to_hi: bool) -> void:
	if not is_instance_valid(item):
		return
	var dst := Vector2(hi if to_hi else lo, item.position.y)
	var dur := item.position.distance_to(dst) / WALK_SPEED
	item.walk_to(dst, dur, Callable(self, "_pace_turn").bind(item, lo, hi, not to_hi))


func _pace_turn(item: Main.Cargo, lo: float, hi: float, to_hi: bool) -> void:
	_pace_leg(item, lo, hi, to_hi)


## Park a surplus figure far north of the framed area (scale mode):
## place() also stops any pacing walk, so parked figures neither
## render in frame nor animate; the segment validity checks in the
## report (rendered == declared) catch any leak back into frame.
func _park(item: Main.Cargo, home: Vector2) -> void:
	item.place(_world._cargo_layer, home + Vector2(0, -3000), false)


func _snapshot_traffic() -> void:
	_traffic_snapshot.clear()
	for vehicle in _vehicles:
		var node := vehicle as Node2D
		if node != null:
			_traffic_snapshot[node.get_instance_id()] = [node.global_position, node.rotation]


func _restore_traffic() -> void:
	for vehicle in _vehicles:
		var node := vehicle as Node2D
		if node == null:
			continue
		var rec: Array = _traffic_snapshot.get(node.get_instance_id(), [])
		if rec.size() == 2:
			node.global_position = rec[0]
			node.rotation = float(rec[1])


func _spawn_animal(i: int) -> Main.Cargo:
	var kinds := ["dog", "cat", "rabbit", "turtle", "deer"]
	var item := Main.Cargo.new()
	item.character_kind = kinds[i % kinds.size()]
	_world._cargo_layer.add_child(item)
	_world._cargo.append(item)
	item.place(_world._cargo_layer, _animal_home(i), false)
	return item


func _spawn(i: int) -> Main.Cargo:
	var item := Main.Cargo.new()
	item.character_kind = "person"
	item.person_color = Color("cf825b") if i < 20 else Color("648fc0")
	# Rigid mode crowds pilot looks only (C plain + the skirt look), so
	# every walker is eligible for the parts; the cap still bounds the
	# animated count the same way as the shader probe.
	item.look = (0 if i % 2 == 0 else 2) if (_walk_mode == "rigid" or _walk_mode.begins_with("a7")) else i % 18
	_world._cargo_layer.add_child(item)
	_world._cargo.append(item)
	item.place(_world._cargo_layer, _home(i), false)
	return item


## Restore the identical start of every segment: canonical overhead camera
## and every walker back home on the same long eastward route. (Benchmark
## only: teleporting home keeps all 90 inside the animated range for the
## whole segment instead of drifting into LOD 2.)
func _reset_scene() -> void:
	_view.camera.global_position = _center + Vector3(0.0, 7.5, 5.0)
	_view.camera.look_at(_center, Vector3.UP)
	_view.camera.fov = 50.0
	var joint_scene := _walk_mode == "joint" or _walk_mode == "jointr" or _walk_mode == "scale" or _walk_mode == "closeup" or _walk_mode == "a7wish" or _walk_mode == "a7res"
	for i in _people.size():
		var item: Main.Cargo = _people[i]
		if joint_scene:
			var jhome := _joint_person_home(i)
			if i < _scale_persons:
				item.place(_world._cargo_layer, jhome, false)
				_pace_start(item, jhome)
			else:
				_park(item, jhome)
		else:
			var home := _home(i)
			item.place(_world._cargo_layer, home, false)
			item.walk_to(home + Vector2(3000, 0), 3000.0 / WALK_SPEED)
	for i in _animals.size():
		var animal: Main.Cargo = _animals[i]
		if joint_scene:
			var jahome := _joint_animal_home(i)
			if i < _scale_animals:
				animal.place(_world._cargo_layer, jahome, false)
				_pace_start(animal, jahome)
			else:
				_park(animal, jahome)
		else:
			var ahome := _animal_home(i)
			animal.place(_world._cargo_layer, ahome, false)
			animal.walk_to(ahome + Vector2(3000, 0), 3000.0 / WALK_SPEED)
	if _walk_mode == "scale" or _walk_mode == "a7wish" or _walk_mode == "a7res":
		_restore_traffic()
	_view.sync()
	_view.model_lod.update(720.0, true)
	_dist_begin()


func _settle(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw


func _helper():
	return _view.get("_person_walk")


func _snapshot() -> Array:
	var helper = _helper()
	if helper == null:
		return [0, 0, 0, 0, 0, 0]
	return [int(helper.material_applies), int(helper.slot_releases), int(helper.new_holders), int(helper.material_restores), int(helper.destroyed_instances), int(_view.walk_refreshes)]


func _dist_begin() -> void:
	_dist_prev.resize(_people.size())
	for i in _people.size():
		_dist_prev[i] = (_people[i] as Main.Cargo).global_position
	_dist_total = 0.0
	_dist_animal_prev.resize(_animals.size())
	for i in _animals.size():
		_dist_animal_prev[i] = (_animals[i] as Main.Cargo).global_position
	_dist_animals = 0.0
	_dist_vehicle_prev.resize(_vehicles.size())
	for i in _vehicles.size():
		_dist_vehicle_prev[i] = (_vehicles[i] as Node2D).global_position
	_dist_vehicles = 0.0


func _dist_step() -> void:
	for i in _people.size():
		var now: Vector2 = (_people[i] as Main.Cargo).global_position
		_dist_total += now.distance_to(_dist_prev[i])
		_dist_prev[i] = now
	for i in _animals.size():
		var anow: Vector2 = (_animals[i] as Main.Cargo).global_position
		_dist_animals += anow.distance_to(_dist_animal_prev[i])
		_dist_animal_prev[i] = anow
	for i in _vehicles.size():
		var vnow: Vector2 = (_vehicles[i] as Node2D).global_position
		_dist_vehicles += vnow.distance_to(_dist_vehicle_prev[i])
		_dist_vehicle_prev[i] = vnow


## [rendered, animated] walkers this frame: payload present, visible and
## inside the camera frustum; animated additionally carries the walk
## material. The frustum test is manual (camera transform + fov + viewport
## aspect): the engine's `is_position_in_frustum` returned false for the
## whole crowd on Android (first G73 run reported rendered = 0 while the
## scene drew the same ~842k primitives as on PC), which would have made
## the A/B counts meaningless there.
func _counts(walk_on: bool) -> Array:
	var people_counts := _counts_of(_people)
	var animal_counts := _counts_of(_animals)
	return [people_counts[0] + animal_counts[0], people_counts[1] + animal_counts[1], animal_counts[0], animal_counts[1]]


func _counts_of(items: Array) -> Array:
	# Animated carriers are counted by material type only: this probe must
	# never create the walk shader/material itself (on shadow-workaround
	# devices it must not exist at all, VI-A closing audit). Templates use
	# plain StandardMaterial3D; only walk carriers hold a ShaderMaterial.
	var rendered := 0
	var animated := 0
	var cam: Camera3D = _view.camera
	var cam_inv := cam.global_transform.affine_inverse()
	var aspect := float(_viewport.size.x) / maxf(1.0, float(_viewport.size.y))
	var tan_half := tan(deg_to_rad(cam.fov * 0.5))
	for item in items:
		var node: Node3D = _view.payloads.get(item.get_instance_id())
		if node == null or not node.visible:
			continue
		var local := cam_inv * node.global_position
		var depth := -local.z
		if depth < cam.near or depth > cam.far:
			continue
		var half_h := depth * tan_half
		if absf(local.y) > half_h or absf(local.x) > half_h * aspect:
			continue
		rendered += 1
		var helper = _helper()
		if helper != null and helper.is_holder(item.get_instance_id()):
			# Either mode's holder (shader material or rigid parts) counts
			# as animated, without ever creating a walk shader here.
			animated += 1
		elif node.get_child_count() > 0:
			var part = node.get_child(0)
			if part is MeshInstance3D and (part as MeshInstance3D).material_override is ShaderMaterial:
				animated += 1
	return [rendered, animated]


## End-of-step state for one shared-limit cycle step, sampled after the
## step's decay window: the invariant is physical <= holders <= limit.
func _limit_step_record(limit: int, slots_max: int) -> Dictionary:
	var helper = _helper()
	var holders := int(helper.slot_count()) if helper != null else 0
	var physical := int(helper.physical_shader_instances()) if helper != null else 0
	var ok := physical <= holders and holders <= limit
	var rec := {
		"limit": limit, "slots_max": slots_max, "slots_final": holders,
		"physical_shader_instances": physical,
		"ledger_entries": (helper.get("_physical_shader_ids") as Dictionary).size() if helper != null else 0,
		"rigid_cache_entries": int(helper.rigid_cache_count()) if helper != null else 0,
		"rigid_cache_bytes": int(helper.rigid_cache_bytes()) if helper != null else 0,
		"invariant_ok": ok,
	}
	print("WALKPROBE_LIMIT_STEP ", JSON.stringify(rec))
	return rec


func _report(label: String, walk_on: bool, times: Array, sync_times: Array, lod_times: Array, main_times: Array, draws: Array, prims: Array, snap0: Array, elapsed_s: float, slots_max: int, rendered: int, rendered_min: int, animated: int, animated_max: int, animated_min: int, frames: int, mode := "", steady := {}) -> float:
	# Minima stay at the sentinel when a segment never sampled; report 0.
	if rendered_min >= 1073741824:
		rendered_min = 0
	if animated_min >= 1073741824:
		animated_min = 0
	times.sort()
	sync_times.sort()
	lod_times.sort()
	main_times.sort()
	draws.sort()
	prims.sort()
	var st_times: Array = (steady.get("times", []) as Array).duplicate()
	var st_syncs: Array = (steady.get("syncs", []) as Array).duplicate()
	var st_mains: Array = (steady.get("mains", []) as Array).duplicate()
	var st_draws: Array = (steady.get("draws", []) as Array).duplicate()
	st_times.sort()
	st_syncs.sort()
	st_mains.sort()
	st_draws.sort()
	var over_count := func(values: Array, limit: float) -> int:
		var n := 0
		for v in values:
			if float(v) > limit:
				n += 1
		return n
	var snap1 := _snapshot()
	var helper = _helper()
	# Scale-mode validity (lead's gate): every declared figure rendered
	# in frame for the whole segment, and the animated count pinned at
	# 0 (static) or min(declared, limit) (enabled).
	var is_scale := label.begins_with("scale-") or label.begins_with("a7wish-") or label.begins_with("a7res-")
	var declared_figures := (_scale_persons + _scale_animals) if is_scale else 0
	var expected_animated := 0
	if is_scale and walk_on:
		expected_animated = mini(declared_figures, _view._walk_animated_limit())
	var frame_count_ok := (rendered_min == declared_figures and rendered == declared_figures) if is_scale else true
	var animated_count_ok := true
	if is_scale:
		animated_count_ok = animated_max == 0 if expected_animated == 0 else animated_min == expected_animated
	var scale_valid := frame_count_ok and animated_count_ok
	var applies_delta: int = snap1[0] - int(snap0[0])
	var releases_delta: int = snap1[1] - int(snap0[1])
	var holders_delta: int = snap1[2] - int(snap0[2])
	var restores_delta: int = snap1[3] - int(snap0[3])
	var destroyed_delta: int = snap1[4] - int(snap0[4])
	var per_sec := func(delta: int) -> float: return float(delta) / elapsed_s if elapsed_s > 0.0 else 0.0
	var p95 := _percentile(times, 0.95)
	var bench_json: String = JSON.stringify({
		"label": label, "walk_on": walk_on, "mode": mode if mode != "" else ("shader" if walk_on else "static"),
		"ms_p50": _percentile(times, 0.5), "ms_p95": p95, "ms_p99": _percentile(times, 0.99),
		"view_sync_ms_p50": _percentile(sync_times, 0.5),
		"model_lod_update_ms_p50": _percentile(lod_times, 0.5),
		"main_update_ms_p50": _percentile(main_times, 0.5), "main_update_ms_mean": _mean(main_times),
		"leg_shadow": (helper.rigid_leg_shadow if helper != null else true),
		"draws_med": int(draws[draws.size() / 2]) if not draws.is_empty() else 0,
		"prims_med": int(prims[prims.size() / 2]) if not prims.is_empty() else 0,
		"video_kb": int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / 1024,
		"static_mem_kb": int(Performance.get_monitor(Performance.MEMORY_STATIC)) / 1024,
		"slots_max": slots_max,
		"slots_now": int(helper.slot_count()) if helper != null else 0,
		"applies_delta": applies_delta, "releases_delta": releases_delta,
		"holders_delta": holders_delta, "restores_delta": restores_delta, "destroyed_delta": destroyed_delta,
		"applies_per_sec": per_sec.call(applies_delta), "releases_per_sec": per_sec.call(releases_delta),
		"holders_per_sec": per_sec.call(holders_delta), "restores_per_sec": per_sec.call(restores_delta),
		"destroyed_per_sec": per_sec.call(destroyed_delta),
		"refreshes_delta": snap1[5] - int(snap0[5]),
		"travelled_m": _dist_total * METRES_PER_UNIT,
		"travelled_persons_m": _dist_total * METRES_PER_UNIT,
		"travelled_animals_m": _dist_animals * METRES_PER_UNIT,
		"travelled_vehicles_m": _dist_vehicles * METRES_PER_UNIT,
		"vehicles_tracked": _vehicles.size(),
		"animals_rendered_now": _counts(false)[2], "animals_animated_now": _counts(false)[3],
		"physical_shader_instances": int(helper.physical_shader_instances()) if helper != null else 0,
		"ledger_entries": (helper.get("_physical_shader_ids") as Dictionary).size() if helper != null else 0,
		"rigid_cache_entries": int(helper.rigid_cache_count()) if helper != null else 0,
		"rigid_cache_bytes": int(helper.rigid_cache_bytes()) if helper != null else 0,
		"person_rigid_builds": int(helper.rigid_mesh_builds) if helper != null else 0,
		"animal_rigid_builds": int(helper.animal_rigid_builds) if helper != null else 0,
		"person_walk_materials": (_view.get("_person_walk_materials") as Dictionary).size(),
		"animal_walk_materials": (_view.get("_animal_walk_materials") as Dictionary).size(),
		"canvas_cull_mask": get_viewport().canvas_cull_mask,
		"overlay_bit": ViewMode.OVERLAY_BIT,
		"map_and_toolbar_culled": get_viewport().canvas_cull_mask == ViewMode.OVERLAY_BIT,
		"walkers_rendered": rendered, "walkers_rendered_min": rendered_min, "walkers_rendered_max": rendered,
		"walkers_animated": animated, "walkers_animated_max": animated_max, "walkers_animated_min": animated_min,
		"declared_figures": declared_figures, "expected_animated": expected_animated,
		"frame_count_ok": frame_count_ok, "animated_count_ok": animated_count_ok, "scale_valid": scale_valid,
		"joint_frame_ok": (rendered_min >= 30) if ((label.begins_with("joint") or mode.begins_with("joint_")) and label != "joint-closeup-animal" and not label.begins_with("a7wish-") and not label.begins_with("a7res-")) else true,
		"wish_skip": bool((steady.get("wish_stats", {}) as Dictionary).get("wish_skip", false)),
		"wish_calls": int((steady.get("wish_stats", {}) as Dictionary).get("wish_calls", 0)),
		"wish_total_ms": float((steady.get("wish_stats", {}) as Dictionary).get("wish_total_ms", 0.0)),
		"wish_max_ms": float((steady.get("wish_stats", {}) as Dictionary).get("wish_max_ms", 0.0)),
		"wish_ms_mean": float((steady.get("wish_stats", {}) as Dictionary).get("wish_ms_mean", 0.0)),
		"wish_frames": int((steady.get("wish_stats", {}) as Dictionary).get("wish_frames", 0)),
		"other_frames": int((steady.get("wish_stats", {}) as Dictionary).get("other_frames", 0)),
		"wish_frame_ms_p50": float((steady.get("wish_stats", {}) as Dictionary).get("wish_frame_ms_p50", 0.0)),
		"wish_frame_ms_p95": float((steady.get("wish_stats", {}) as Dictionary).get("wish_frame_ms_p95", 0.0)),
		"other_frame_ms_p50": float((steady.get("wish_stats", {}) as Dictionary).get("other_frame_ms_p50", 0.0)),
		"other_frame_ms_p95": float((steady.get("wish_stats", {}) as Dictionary).get("other_frame_ms_p95", 0.0)),
		"wish_main_ms_p95": float((steady.get("wish_stats", {}) as Dictionary).get("wish_main_ms_p95", 0.0)),
		"other_main_ms_p95": float((steady.get("wish_stats", {}) as Dictionary).get("other_main_ms_p95", 0.0)),
		"wish_sync_ms_p95": float((steady.get("wish_stats", {}) as Dictionary).get("wish_sync_ms_p95", 0.0)),
		"other_sync_ms_p95": float((steady.get("wish_stats", {}) as Dictionary).get("other_sync_ms_p95", 0.0)),
		"wish_traf_advance_ms_p95": float((steady.get("wish_stats", {}) as Dictionary).get("wish_traf_advance_ms_p95", 0.0)),
		"other_traf_advance_ms_p95": float((steady.get("wish_stats", {}) as Dictionary).get("other_traf_advance_ms_p95", 0.0)),
		"guard_auto": not (steady.get("guard_stats", {}) as Dictionary).is_empty(),
		"guard_switches": (steady.get("guard_stats", {}) as Dictionary).get("guard_switches", []),
		"guard_frames_fed": int((steady.get("guard_stats", {}) as Dictionary).get("guard_frames_fed", 0)),
		"guard_over_budget_frames": int((steady.get("guard_stats", {}) as Dictionary).get("guard_over_budget_frames", 0)),
		"guard_final_level": int((steady.get("guard_stats", {}) as Dictionary).get("guard_final_level", 0)),
		"guard_final_factor": float((steady.get("guard_stats", {}) as Dictionary).get("guard_final_factor", 0.0)),
		"guard_budget_ms": float((steady.get("guard_stats", {}) as Dictionary).get("guard_budget_ms", 0.0)),
		"guard_factor_matches": bool((steady.get("guard_stats", {}) as Dictionary).get("guard_factor_matches", false)),
		"limit_steps": steady.get("limit_steps", []),
		"limit_invariant_ok": _limit_steps_ok(steady.get("limit_steps", [])),
		"frames": frames, "seconds": elapsed_s,
		"requested": String(_view.options.person_walk_request),
		"animated_limit": _view._walk_animated_limit(),
		"effective_mode": str(_view._walk_mode_effective()),
		"ms_p50_steady": _percentile(st_times, 0.5), "ms_p95_steady": _percentile(st_times, 0.95),
		"ms_p99_steady": _percentile(st_times, 0.99),
		"view_sync_ms_p50_steady": _percentile(st_syncs, 0.5),
		"main_update_ms_p50_steady": _percentile(st_mains, 0.5),
		"draws_med_steady": int(st_draws[st_draws.size() / 2]) if not st_draws.is_empty() else 0,
		"over33_ms": over_count.call(times, 33.3), "over40_ms": over_count.call(times, 40.0),
		"over50_ms": over_count.call(times, 50.0), "over100_ms": over_count.call(times, 100.0),
		"over33_steady_ms": over_count.call(st_times, 33.3), "over40_steady_ms": over_count.call(st_times, 40.0),
		"over50_steady_ms": over_count.call(st_times, 50.0), "over100_steady_ms": over_count.call(st_times, 100.0),
		"over33_pct": 100.0 * float(over_count.call(times, 33.3)) / maxf(1.0, float(times.size())),
		"over40_pct": 100.0 * float(over_count.call(times, 40.0)) / maxf(1.0, float(times.size())),
		"over50_pct": 100.0 * float(over_count.call(times, 50.0)) / maxf(1.0, float(times.size())),
		"over33_steady_pct": 100.0 * float(over_count.call(st_times, 33.3)) / maxf(1.0, float(st_times.size())),
		"over40_steady_pct": 100.0 * float(over_count.call(st_times, 40.0)) / maxf(1.0, float(st_times.size())),
		"over50_steady_pct": 100.0 * float(over_count.call(st_times, 50.0)) / maxf(1.0, float(st_times.size())),
		"render_factor": _render_factor,
		"viewport_w": _viewport.size.x, "viewport_h": _viewport.size.y,
		"window_w": get_window().size.x, "window_h": get_window().size.y,
		"steady_frames": st_times.size(),
	})
	# Loud failures for the joint scene: a crowd that left the frame, or a
	# limit step that settled outside physical <= holders <= limit, must
	# surface in the log (the wrapper also fails the run from the JSON).
	if (label.begins_with("joint") or mode.begins_with("joint_")) and label != "joint-closeup-animal" and not label.begins_with("a7wish-") and not label.begins_with("a7res-") and rendered_min < 30:
		print("WALKPROBE_JOINT_FRAME_FAIL ", JSON.stringify({
			"label": label, "mode": mode, "walkers_rendered_min": rendered_min,
			"walkers_rendered_max": rendered, "walkers_animated_min": animated_min,
			"walkers_animated_max": animated_max}))
	for step in (steady.get("limit_steps", []) as Array):
		if not bool((step as Dictionary).get("invariant_ok", true)):
			print("WALKPROBE_LIMIT_VIOLATION ", JSON.stringify(step))
	if is_scale and not scale_valid:
		print("WALKPROBE_SCALE_INVALID ", JSON.stringify({
			"label": label, "mode": mode, "declared": declared_figures,
			"expected_animated": expected_animated,
			"rendered_min": rendered_min, "rendered_max": rendered,
			"animated_min": animated_min, "animated_max": animated_max}))
	_print_bench(bench_json)
	return p95


func _limit_steps_ok(steps: Array) -> bool:
	for step in steps:
		if not bool((step as Dictionary).get("invariant_ok", true)):
			return false
	return true


## Android logcat truncates long lines (~1024 chars): print the segment
## JSON in chunks (first line `WALKBENCH {...`, continuations
## `WALKBENCH~...`) and let the wrapper reassemble them.
func _print_bench(json_str: String) -> void:
	var rest := json_str
	var first := true
	while not rest.is_empty():
		var chunk := rest.substr(0, 900)
		rest = rest.substr(chunk.length())
		print(("WALKBENCH " if first else "WALKBENCH~") + chunk)
		first = false


## Joint-scene framing: closer than the wide overhead so both families
## reach LOD 0/1 in numbers (the wide overhead leaves most figures at
## LOD 2, where neither technique runs). The same framing serves every
## scale-mode segment size.
func _frame_joint_camera() -> void:
	var joint_center: Vector3 = _view.point(Vector2(868, 623), 0.2)
	# Pull the camera back on narrow viewports so the framed crowd
	# span (about ±2.8 m around the centre) stays inside the
	# horizontal frustum; landscape viewports keep the base offset.
	var joint_aspect := float(_viewport.size.x) / maxf(1.0, float(_viewport.size.y))
	var joint_off := Vector3(0.0, 3.5, 2.8)
	var need_dist := 3.6 / (tan(deg_to_rad(27.5)) * joint_aspect)
	joint_off *= clampf(need_dist / joint_off.length(), 1.0, 2.2)
	_view.camera.global_position = joint_center + joint_off
	_view.camera.look_at(joint_center, Vector3.UP)
	_view.camera.fov = 55.0
	_view.model_lod.update(720.0, true)


## VII-C WINDOW hold (a7res, after each resolution arm): reset to the
## identical static pose (same joint camera, traffic restored, walking
## off) at the arm's physical SubViewport size, print the WINDOW
## marker and hold the drawn frame ~5 s so the wrapper (or the lead's
## ADB screencap) photographs the benchmark window in the foreground.
## The wrapper verifies mCurrentFocus and captures as-is: no rescale,
## no sharpening on either side.
func _window_shot(pct: String) -> void:
	_reset_scene()
	_frame_joint_camera()
	_apply_walk_mode("joint_static")
	_view.sync()
	await _settle(3)
	print("WINDOW ", JSON.stringify({
		"label": "a7res-" + pct, "factor": _render_factor,
		"viewport": [_viewport.size.x, _viewport.size.y],
		"window": [get_window().size.x, get_window().size.y]}))
	var msec0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - msec0 < 5000:
		await RenderingServer.frame_post_draw
		_view.sync()
		_view.model_lod.update(720.0)


## One proof frame per crowd size (scale mode), taken outside the
## measured segments: the reset scene at this size, static, framed by
## the joint camera. Saved into user:// and, on Android, Download
## (pullable over ADB; release packages are not debuggable).
func _scale_shot(total: int) -> void:
	_reset_scene()
	_frame_joint_camera()
	_apply_walk_mode("joint_static")
	_view.sync()
	await _settle(3)
	await RenderingServer.frame_post_draw
	var image: Image = _viewport.get_texture().get_image()
	if image == null:
		print("WALKPROBE_SCALE_SHOT_FAILED total=", total)
		return
	var file_name := "scale-%d.png" % total
	var save_result := image.save_png("user://" + file_name)
	if OS.get_name() == "Android":
		image.save_png("/storage/emulated/0/Download/vlacky-" + file_name)
	_save_pc_closeup("vlacky-" + file_name)
	print("WALKPROBE_SCALE_SHOT ", JSON.stringify({"total": total, "saved": save_result == OK}))


## One A/B segment from the identical reset scene. `main_update` samples
## the whole main-thread frame update (previous post-draw to this frame's
## pre-draw, as in comparison.gd); `model_lod_update` times only the
## `model_lod.update` call inside it.
func _segment(label: String, mode: String, seconds := SEGMENT_SECONDS, scene := "overhead", leg_shadow := true, limit_cycle := false, warmup_s := 0.0, guard_auto := false) -> float:
	var walk_on: bool = mode != "static" and mode != "joint_static"
	_reset_scene()
	if scene == "joint":
		_frame_joint_camera()
	if mode == "rigid":
		# Leg-shadow A/B (rigid only): switching the helper flag alone
		# would leave already-attached pivots untouched, so release the
		# parts through a static sync first; the next rigid sync then
		# rebuilds them under the new flag.
		var h0 = _helper()
		if h0 != null and h0.rigid_leg_shadow != leg_shadow:
			_apply_walk_mode("static")
			_view.sync()
			h0 = _helper()
			if h0 != null:
				h0.rigid_leg_shadow = leg_shadow
	var switch_msec0 := Time.get_ticks_msec()
	# First-enable decomposition (only on the first shader segment of
	# the run): mode preparation, the first sync (material creation and
	# shader compile land here), and the first frames after the switch.
	var is_first_shader := mode.find("shader") >= 0 and not _first_shader_done
	var apply_ms := 0
	var first_sync_ms := 0
	var switch_ms := 0
	var first_frames: Array = []
	var apply0 := Time.get_ticks_usec()
	_apply_walk_mode(mode)
	apply_ms = int((Time.get_ticks_usec() - apply0) / 1000)
	var sync0_us := Time.get_ticks_usec()
	_view.sync()
	first_sync_ms = int((Time.get_ticks_usec() - sync0_us) / 1000)
	await _settle(3)
	_dist_begin()
	var snap0 := _snapshot()
	var times: Array = []
	var sync_times: Array = []
	var lod_times: Array = []
	var main_times: Array = []
	var draws: Array = []
	var prims: Array = []
	var slots_max := 0
	var rendered_last := 0
	var rendered_min := 1073741824
	var animated_last := 0
	var animated_max := 0
	var animated_min := 1073741824
	var times_st: Array = []
	var syncs_st: Array = []
	var mains_st: Array = []
	var draws_st: Array = []
	var last := Time.get_ticks_usec()
	var seg_start := 0
	var seg_msec0 := Time.get_ticks_msec()
	var cycle_limit := -1
	var limit_steps: Array = []
	var step_slots_max := 0
	var diag_done := false
	var i := 0
	# VII-A a7wish per-frame wish recording (inactive in every other mode).
	var wish_rows_file: FileAccess = null
	var wish_calls0 := 0
	var wish_total0 := 0
	var wish_skip_arm := false
	var frame_wish_ms := 0.0
	var frame_traf_process_ms := 0.0
	var frame_traf_advance_ms := 0.0
	var frame_probe_sync_ms := 0.0
	var last_probe := {}
	var wf_frame: Array = []
	var wf_main: Array = []
	var wf_sync: Array = []
	var wf_traf: Array = []
	var of_frame: Array = []
	var of_main: Array = []
	var of_sync: Array = []
	var of_traf: Array = []
	var wish_stats := {}
	# VII-C guard-auto (a7res only): the production FrameGuard fed with
	# this segment's measured frame times; a level change applies the
	# guard's scale as the physical SubViewport factor mid-segment.
	var guard = null
	var guard_budget_ms := 40.0 if _view.weak_gpu else 33.3
	var guard_switches: Array = []
	var guard_fed := 0
	var guard_over := 0
	var guard_rows_file: FileAccess = null
	# Segments measure equal simulated time on every device, not an equal
	# frame count: rendered/animated counts are tracked as min AND max
	# over the whole segment, so a crowd drifting out of the frustum or a
	# slot set collapsing mid-segment shows up instead of hiding behind a
	# single end/max sample.
	while Time.get_ticks_msec() - seg_msec0 < int((seconds + warmup_s) * 1000.0):
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		_dist_step()
		if is_first_shader and first_frames.size() < 20:
			first_frames.append((now - last) / 1000.0)
		if i >= 10 and Time.get_ticks_msec() - seg_msec0 >= int(warmup_s * 1000.0):
			if seg_start == 0:
				seg_start = now
				if warmup_s > 0.0:
					_dist_begin()
				# Mode switch cost up to the first measured frame (model
				# rebuild, first shader compile), which the frame
				# statistics leave out as warm-up.
				switch_ms = Time.get_ticks_msec() - switch_msec0
				print("WALKPROBE_SWITCH ", JSON.stringify({"label": label, "mode": mode,
					"ms": switch_ms}))
				if _wish_active:
					# Probe totals restart with the measured window, so the first
					# row holds only this frame (same pattern as hitch_recorder).
					if not _wish_live:
						Probe.reset()
						Probe.enabled = true
						for probe_name in ["traffic.process", "traffic.advance", "view.sync"]:
							last_probe[probe_name] = Probe.total_us(probe_name)
					wish_calls0 = int(_world.wish_calls)
					wish_total0 = int(_world.wish_total_us)
					wish_skip_arm = bool(_world.wish_skip)
					_world.wish_frame_us = 0
					_world.wish_max_us = 0
					if not _wish_live:
						var wish_path := ("/sdcard/Android/data/cz.vlacky.hra.benchmark/files/vlacky-a7wish-%s.jsonl" % label) if OS.get_name() == "Android" else ("user://vlacky-a7wish-%s.jsonl" % label)
						wish_rows_file = FileAccess.open(wish_path, FileAccess.WRITE)
				if guard_auto:
					guard = FrameGuard.new()
					guard.budget_ms = guard_budget_ms
					guard.restart(Time.get_ticks_msec())
					var guard_path := ("/sdcard/Android/data/cz.vlacky.hra.benchmark/files/vlacky-a7res-guard.jsonl") if OS.get_name() == "Android" else ("user://vlacky-a7res-guard.jsonl")
					guard_rows_file = FileAccess.open(guard_path, FileAccess.WRITE)
			times.append((now - last) / 1000.0)
			main_times.append((clampi(_pre_draw_usec, last, now) - last) / 1000.0)
			draws.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
			prims.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
			if guard_auto and guard != null:
				var frame_ms_now: float = times[times.size() - 1]
				guard_fed += 1
				if frame_ms_now > guard_budget_ms:
					guard_over += 1
				if guard.feed(frame_ms_now, Time.get_ticks_msec()):
					_render_factor = guard.scale()
					_resize_probe()
					var switch_rec := {"t": (now - seg_start) / 1000000.0, "level": guard.level, "factor": _render_factor, "frame_ms": frame_ms_now}
					guard_switches.append(switch_rec)
					print("WALKPROBE_GUARD_SWITCH ", JSON.stringify(switch_rec))
				if guard_rows_file != null:
					guard_rows_file.store_line(JSON.stringify({"t": (now - seg_start) / 1000000.0, "frame_ms": frame_ms_now, "level": guard.level, "factor": _render_factor}))
			frame_wish_ms = 0.0
			frame_traf_process_ms = 0.0
			frame_traf_advance_ms = 0.0
			frame_probe_sync_ms = 0.0
			if _wish_active:
				# This frame's _refresh_wishes() ran in _process before the
				# pre-draw stamp; reading after frame_post_draw attributes it
				# to the frame that just finished (no offset).
				frame_wish_ms = float(_world.wish_frame_us) / 1000.0
				_world.wish_frame_us = 0
				if not _wish_live:
					for probe_name in ["traffic.process", "traffic.advance", "view.sync"]:
						var probe_now := Probe.total_us(probe_name)
						var probe_delta := float(probe_now - int(last_probe[probe_name])) / 1000.0
						last_probe[probe_name] = probe_now
						if probe_name == "traffic.advance":
							frame_traf_advance_ms = probe_delta
						elif probe_name == "traffic.process":
							frame_traf_process_ms = probe_delta
						else:
							frame_probe_sync_ms = probe_delta
			if Time.get_ticks_msec() - seg_msec0 >= 10000:
				times_st.append(times[times.size() - 1])
				mains_st.append(main_times[main_times.size() - 1])
				draws_st.append(draws[draws.size() - 1])
			var h = _helper()
			if h != null:
				slots_max = maxi(slots_max, h.slot_count())
				if limit_cycle:
					step_slots_max = maxi(step_slots_max, h.slot_count())
			var counts := _counts(walk_on)
			rendered_last = maxi(rendered_last, int(counts[0]))
			rendered_min = mini(rendered_min, int(counts[0]))
			animated_last = int(counts[1])
			animated_max = maxi(animated_max, animated_last)
			animated_min = mini(animated_min, animated_last)
			if not diag_done:
				diag_done = true
				var first_node: Node3D = _view.payloads.get((_people[0] as Main.Cargo).get_instance_id())
				var first_local := ""
				if first_node != null:
					var fl: Vector3 = _view.camera.global_transform.affine_inverse() * first_node.global_position
					first_local = "(%f,%f,%f) vis=%s" % [fl.x, fl.y, fl.z, first_node.visible]
				print("WALKPROBE_SEGDIAG ", JSON.stringify({
					"label": label, "walk_on": walk_on, "counts": counts,
					"payloads": _view.payloads.size(),
					"viewport": [_viewport.size.x, _viewport.size.y],
					"cam_near": _view.camera.near, "cam_far": _view.camera.far, "cam_fov": _view.camera.fov,
					"first_local": first_local,
				}))
		last = now
		i += 1
		if scene == "orbit":
			var frac := clampf(float(Time.get_ticks_msec() - seg_msec0) / (seconds * 1000.0), 0.0, 1.0)
			var orbit_angle := frac * TAU
			var target := _center + Vector3(sin(orbit_angle) * 9.0, 4.0, cos(orbit_angle) * 9.0)
			_view.camera.global_position = target
			_view.camera.look_at(_center, Vector3.UP)
		elif scene == "chase":
			var chase_item: Main.Cargo = _people[0]
			var chase_node: Node3D = _view.payloads.get(chase_item.get_instance_id())
			if chase_node != null:
				_view.camera.global_position = chase_node.global_position \
					+ chase_node.global_basis * Vector3(-1.35, 0.85, 1.75)
				_view.camera.look_at(chase_node.global_position + Vector3(0.0, 0.22, 0.0), Vector3.UP)
				_view.camera.fov = 48.0
		if limit_cycle:
			# Joint limit segment: cycle the one shared limit through
			# 32/16/8/0/32 in equal fifths of the segment, so holder
			# decay, slot release and re-acquisition all land in the
			# measured window (end-of-segment ledger/cache fields in
			# the report show the long-term release state).
			var step_idx := mini(4, int(float(Time.get_ticks_msec() - seg_msec0) / (maxf(seconds, 0.1) * 1000.0) * 5.0))
			var want_limit: int = [32, 16, 8, 0, 32][step_idx]
			if want_limit != cycle_limit:
				if cycle_limit >= 0:
					# End of the previous step, after its decay window:
					# record the state the step settled into before the
					# next limit is applied.
					limit_steps.append(_limit_step_record(cycle_limit, step_slots_max))
					step_slots_max = 0
				cycle_limit = want_limit
				_view.options.person_walk_max_animated = want_limit
		var sync0 := Time.get_ticks_usec()
		_view.sync()
		sync_times.append((Time.get_ticks_usec() - sync0) / 1000.0)
		if _wish_active and seg_start > 0:
			var frame_now_ms: float = times[times.size() - 1]
			var main_now_ms: float = main_times[main_times.size() - 1]
			var sync_now_ms: float = sync_times[sync_times.size() - 1]
			if frame_wish_ms > 0.0:
				wf_frame.append(frame_now_ms)
				wf_main.append(main_now_ms)
				wf_sync.append(sync_now_ms)
				wf_traf.append(frame_traf_advance_ms)
			else:
				of_frame.append(frame_now_ms)
				of_main.append(main_now_ms)
				of_sync.append(sync_now_ms)
				of_traf.append(frame_traf_advance_ms)
			if wish_rows_file != null:
				wish_rows_file.store_line(JSON.stringify({"label": label, "t": (now - seg_start) / 1000000.0, "frame_ms": frame_now_ms, "main_ms": main_now_ms, "wish_ms": frame_wish_ms, "sync_ms": sync_now_ms, "probe_sync_ms": frame_probe_sync_ms, "traffic_process_ms": frame_traf_process_ms, "traffic_advance_ms": frame_traf_advance_ms}))
			if not _wish_live and frame_wish_ms > 0.0:
				print("WALKPROBE_WISH ", JSON.stringify({"label": label, "t": (now - seg_start) / 1000000.0, "frame_ms": frame_now_ms, "main_ms": main_now_ms, "wish_ms": frame_wish_ms, "sync_ms": sync_now_ms, "traffic_advance_ms": frame_traf_advance_ms}))
		if Time.get_ticks_msec() - seg_msec0 >= 10000:
			syncs_st.append(sync_times[sync_times.size() - 1])
		var lod0 := Time.get_ticks_usec()
		_view.model_lod.update(720.0)
		lod_times.append((Time.get_ticks_usec() - lod0) / 1000.0)
	if limit_cycle and cycle_limit >= 0:
		limit_steps.append(_limit_step_record(cycle_limit, step_slots_max))
	if is_first_shader:
		_first_shader_done = true
		print("WALKPROBE_FIRST_ENABLE ", JSON.stringify({
			"label": label, "mode": mode, "apply_ms": apply_ms,
			"first_sync_ms": first_sync_ms, "switch_ms": switch_ms,
			"first_frames_ms": first_frames}))
	var elapsed_s := float(Time.get_ticks_usec() - seg_start) / 1000000.0 if seg_start > 0 else 0.0
	if _wish_active:
		Probe.enabled = false
		if wish_rows_file != null:
			wish_rows_file.close()
			wish_rows_file = null
		var calls_window := int(_world.wish_calls) - wish_calls0
		var total_window_ms := float(int(_world.wish_total_us) - wish_total0) / 1000.0
		var wf_frame_sorted := wf_frame.duplicate()
		wf_frame_sorted.sort()
		var wf_main_sorted := wf_main.duplicate()
		wf_main_sorted.sort()
		var wf_sync_sorted := wf_sync.duplicate()
		wf_sync_sorted.sort()
		var wf_traf_sorted := wf_traf.duplicate()
		wf_traf_sorted.sort()
		var of_frame_sorted := of_frame.duplicate()
		of_frame_sorted.sort()
		var of_main_sorted := of_main.duplicate()
		of_main_sorted.sort()
		var of_sync_sorted := of_sync.duplicate()
		of_sync_sorted.sort()
		var of_traf_sorted := of_traf.duplicate()
		of_traf_sorted.sort()
		wish_stats = {
			"wish_skip": wish_skip_arm, "wish_calls": calls_window,
			"wish_max_ms": float(_world.wish_max_us) / 1000.0,
			"wish_total_ms": total_window_ms,
			"wish_ms_mean": total_window_ms / maxf(1.0, float(calls_window)),
			"wish_frames": wf_frame.size(), "other_frames": of_frame.size(),
			"wish_frame_ms_p50": _percentile(wf_frame_sorted, 0.5), "wish_frame_ms_p95": _percentile(wf_frame_sorted, 0.95),
			"other_frame_ms_p50": _percentile(of_frame_sorted, 0.5), "other_frame_ms_p95": _percentile(of_frame_sorted, 0.95),
			"wish_main_ms_p95": _percentile(wf_main_sorted, 0.95), "other_main_ms_p95": _percentile(of_main_sorted, 0.95),
			"wish_sync_ms_p95": _percentile(wf_sync_sorted, 0.95), "other_sync_ms_p95": _percentile(of_sync_sorted, 0.95),
			"wish_traf_advance_ms_p95": _percentile(wf_traf_sorted, 0.95), "other_traf_advance_ms_p95": _percentile(of_traf_sorted, 0.95),
		}
	var guard_stats := {}
	if guard_auto:
		if guard_rows_file != null:
			guard_rows_file.close()
			guard_rows_file = null
		guard_stats = {
			"guard_switches": guard_switches, "guard_frames_fed": guard_fed,
			"guard_over_budget_frames": guard_over, "guard_budget_ms": guard_budget_ms,
			"guard_final_level": int(guard.level) if guard != null else 0,
			"guard_final_factor": guard.scale() if guard != null else _render_factor,
			"guard_factor_matches": guard != null and absf(_render_factor - guard.scale()) < 0.001,
		}
	if label == "a7res-final-on16":
		var path := "/sdcard/Android/data/cz.vlacky.hra.benchmark/files/vlacky-a7final-frames.json" if OS.get_name() == "Android" else "user://vlacky-a7final-frames.json"
		var out := FileAccess.open(path, FileAccess.WRITE)
		if out != null:
			out.store_string(JSON.stringify({"frame_ms": times, "sync_ms": sync_times, "main_update_ms": main_times}))
			out.close()
	return _report(label, walk_on, times, sync_times, lod_times, main_times, draws, prims, snap0, elapsed_s, slots_max, rendered_last, rendered_min, animated_last, animated_max, animated_min, i, mode, {
		"times": times_st, "syncs": syncs_st, "mains": mains_st, "draws": draws_st, "limit_steps": limit_steps, "wish_stats": wish_stats, "guard_stats": guard_stats})


## Repeatedly starts and stops subsets of the crowd (walk on), syncing
## every frame and toggling a subset every 0.5 s: slot assignment/release
## churn rate and the cap under turnover. (The old probe paused between
## toggles and did not sync during the pause.)
func _churn_segment() -> void:
	_reset_scene()
	_apply_walk_mode("shader")
	_view.sync()
	await _settle(3)
	_dist_begin()
	var snap0 := _snapshot()
	var times: Array = []
	var sync_times: Array = []
	var lod_times: Array = []
	var main_times: Array = []
	var draws: Array = []
	var prims: Array = []
	var slots_max := 0
	var rendered_last := 0
	var rendered_min := 1073741824
	var animated_last := 0
	var animated_max := 0
	var animated_min := 1073741824
	var toggles := 0
	var frame_no := 0
	var last := Time.get_ticks_usec()
	var started := Time.get_ticks_msec()
	var seg_start := 0
	var next_toggle := started + 2000
	var step := 0
	while Time.get_ticks_msec() - started < 12000:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		_dist_step()
		if seg_start == 0 and Time.get_ticks_msec() - started >= 2000:
			seg_start = now
		if seg_start > 0:
			times.append((now - last) / 1000.0)
			main_times.append((clampi(_pre_draw_usec, last, now) - last) / 1000.0)
			draws.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
			prims.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
			var h = _helper()
			if h != null:
				slots_max = maxi(slots_max, h.slot_count())
			var counts := _counts(true)
			rendered_last = maxi(rendered_last, int(counts[0]))
			rendered_min = mini(rendered_min, int(counts[0]))
			animated_last = int(counts[1])
			animated_max = maxi(animated_max, animated_last)
			animated_min = mini(animated_min, animated_last)
		last = now
		var sync0 := Time.get_ticks_usec()
		_view.sync()
		sync_times.append((Time.get_ticks_usec() - sync0) / 1000.0)
		var lod0 := Time.get_ticks_usec()
		_view.model_lod.update(720.0)
		lod_times.append((Time.get_ticks_usec() - lod0) / 1000.0)
		frame_no += 1
		if Time.get_ticks_msec() >= next_toggle:
			next_toggle += 500
			# Keep the crowd in the frustum for the whole segment: walkers
			# that drifted far from home (the reset routes run east for
			# 3000 units) are teleported home, like `_reset_scene` does.
			# Teleporting moves the node only; it creates no slot churn of
			# its own beyond the LOD the new spot implies.
			for i in _people.size():
				var home_p: Main.Cargo = _people[i]
				var home := _home(i)
				if home_p.global_position.distance_to(home) > 220.0:
					home_p.place(_world._cargo_layer, home, false)
					home_p.walk_to(home + Vector2(3000, 0), 3000.0 / WALK_SPEED)
			if toggles % 2 == 0:
				for j in 10:
					var idx := (step + j) % _people.size()
					(_people[idx] as Main.Cargo).place(_world._cargo_layer, _home(idx), true)
			else:
				for j in 10:
					var idx2 := (step + 30 + j) % _people.size()
					var item2: Main.Cargo = _people[idx2]
					var from2 := _home(idx2)
					item2.place(_world._cargo_layer, from2, false)
					item2.walk_to(from2 + Vector2(400, 0), 400.0 / WALK_SPEED)
			step += 10
			toggles += 1
	var elapsed_s := float(Time.get_ticks_usec() - seg_start) / 1000000.0 if seg_start > 0 else 0.0
	_report("churn", true, times, sync_times, lod_times, main_times, draws, prims, snap0, elapsed_s, slots_max, rendered_last, rendered_min, animated_last, animated_max, animated_min, frame_no, "shader")


## Close tracking shot of the nearest walker. Once the camera has tracked
## a walker into a clear stride (|swing| > 0.55), the next drawn frame is
## saved straight from the rendered viewport to `user://walk-closeup.png`
## exactly once (the wrapper pulls it via run-as; no delayed screencap).
## On PC the same frame is also saved to %TEMP%\vlacky-walk-closeup.png.
func _closeup_segment() -> void:
	await _closeup_segment_mode(_walk_mode)


func _closeup_segment_mode(mode_param: String) -> void:
	var closeup_mode: String = mode_param
	_reset_scene()
	_apply_walk_mode(closeup_mode)
	_view.sync()
	# Proof shot, not a crowd measurement: park the crowd far north so a
	# single walker strides across an empty frame in profile â€” in the
	# 90-person crowd every neighbour occludes the legs it must show.
	for i in _people.size():
		if i == 0:
			continue
		var parked: Main.Cargo = _people[i]
		parked.place(_world._cargo_layer, _home(i) + Vector2(0, -3000), false)
	_view.sync()
	await _settle(3)
	_dist_begin()
	var snap0 := _snapshot()
	var times: Array = []
	var sync_times: Array = []
	var lod_times: Array = []
	var main_times: Array = []
	var draws: Array = []
	var prims: Array = []
	var slots_max := 0
	var rendered_last := 0
	var rendered_min := 1073741824
	var animated_last := 0
	var animated_max := 0
	var animated_min := 1073741824
	var capture_armed := false
	var captured := false
	var last := Time.get_ticks_usec()
	var seg_start := 0
	var seg_msec0 := Time.get_ticks_msec()
	var i := 0
	# After the proof frame is saved, hold the shot a few seconds longer
	# so the wrapper's screencap fallback (run-as unavailable on the
	# non-debuggable release benchmark package) still catches the walker.
	while Time.get_ticks_msec() - seg_msec0 < (9000 if captured else 6000):
		await RenderingServer.frame_post_draw
		if capture_armed and not captured:
			# The frame with the verified stride was just drawn: grab the
			# rendered viewport straight into user:// exactly once. The
			# wrapper pulls the file with run-as (no delayed screencap).
			captured = true
			capture_armed = false
			var img := get_viewport().get_texture().get_image()
			if img != null and img.save_png("user://walk-closeup.png") == OK:
				print("WALKPROBE_CLOSEUP_SAVED " + JSON.stringify({"pid": OS.get_process_id()}))
			print("WALKPROBE_CLOSEUP ", closeup_mode)
			_save_pc_closeup()
		var now := Time.get_ticks_usec()
		_dist_step()
		if i >= 10:
			if seg_start == 0:
				seg_start = now
			times.append((now - last) / 1000.0)
			main_times.append((clampi(_pre_draw_usec, last, now) - last) / 1000.0)
			draws.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
			prims.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
			var h = _helper()
			if h != null:
				slots_max = maxi(slots_max, h.slot_count())
			var counts := _counts(true)
			rendered_last = maxi(rendered_last, int(counts[0]))
			rendered_min = mini(rendered_min, int(counts[0]))
			animated_last = int(counts[1])
			animated_max = maxi(animated_max, animated_last)
			animated_min = mini(animated_min, animated_last)
		last = now
		var sync0 := Time.get_ticks_usec()
		_view.sync()
		sync_times.append((Time.get_ticks_usec() - sync0) / 1000.0)
		var lod0 := Time.get_ticks_usec()
		_view.model_lod.update(720.0)
		lod_times.append((Time.get_ticks_usec() - lod0) / 1000.0)
		var focus_item: Main.Cargo = null
		var focus_d := INF
		for item in _people:
			var node: Node3D = _view.payloads.get(item.get_instance_id())
			if node == null:
				continue
			var d := node.global_position.distance_squared_to(_view.camera.global_position)
			if d < focus_d:
				focus_d = d
				focus_item = item
		var swing_now := 0.0
		if focus_item != null:
			var node2: Node3D = _view.payloads[focus_item.get_instance_id()]
			var feet := node2.global_position
			# Elevated side view from behind-left (the walker heads east,
			# +X): the stride split between the legs is fully visible in
			# profile with feet and ground line in frame, and the tracks
			# south of the route stay behind the walker, never between
			# camera and feet.
			_view.camera.global_position = feet + Vector3(-0.95, 0.85, -1.65)
			_view.camera.look_at(feet + Vector3(0.0, 0.18, 0.0), Vector3.UP)
			_view.camera.fov = 42.0
			if closeup_mode == "rigid":
				# Same swing the pivots render, from the DTO distance and
				# the helper's ramped strength (no shader parameter here).
				var rhelper = _helper()
				if rhelper != null:
					swing_now = PersonWalk.swing_for_distance(focus_item.walk_distance_now(), rhelper.strength_of(focus_item.get_instance_id()))
			elif node2.get_child_count() > 0 and node2.get_child(0) is MeshInstance3D:
				var swing_v = (node2.get_child(0) as MeshInstance3D).get_instance_shader_parameter("walk_swing")
				swing_now = float(swing_v) if swing_v != null else 0.0
		if not captured and i >= 15 and absf(swing_now) > 0.55:
			capture_armed = true
		i += 1
	var elapsed_s := float(Time.get_ticks_usec() - seg_start) / 1000000.0 if seg_start > 0 else 0.0
	_report("closeup", true, times, sync_times, lod_times, main_times, draws, prims, snap0, elapsed_s, slots_max, rendered_last, rendered_min, animated_last, animated_max, animated_min, i, closeup_mode)


## Joint close-up proof frame of a real animal (VI integration): the
## first animal (a dog) walks alone past a chase camera while every
## other figure is parked; the frame is saved once the animal holds a
## slot at (near-)full strength, in the joint technique of the run
## (shader, or rigid parts on jointr/PowerVR fallback).
func _animal_closeup_segment(technique: String) -> void:
	_apply_walk_mode("joint_" + technique)
	_reset_scene()
	var driver: Main.Cargo = _animals[0]
	var driver_id: int = driver.get_instance_id()
	driver.place(_world._cargo_layer, Vector2(700, 545), false)
	driver.walk_to(Vector2(1500, 545), 800.0 / WALK_SPEED)
	for i in _people.size():
		(_people[i] as Main.Cargo).place(_world._cargo_layer, _home(i) + Vector2(0, -3000), false)
	for i in range(1, _animals.size()):
		(_animals[i] as Main.Cargo).place(_world._cargo_layer, _animal_home(i) + Vector2(0, -3000), false)
	await _settle(3)
	_dist_begin()
	var snap0 := _snapshot()
	var times: Array = []
	var sync_times: Array = []
	var lod_times: Array = []
	var main_times: Array = []
	var draws: Array = []
	var prims: Array = []
	var slots_max := 0
	var rendered_last := 0
	var rendered_min := 1073741824
	var animated_last := 0
	var animated_max := 0
	var animated_min := 1073741824
	var last := Time.get_ticks_usec()
	var seg_start := 0
	var captured := false
	var armed := false
	var i := 0
	# Track furniture stands between the chase camera and the animal;
	# a raised camera with a close near plane cuts it out of the shot.
	var near_before: float = _view.camera.near
	_view.camera.near = 1.1
	while i < 900 and not captured:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		_dist_step()
		if i >= 10:
			if seg_start == 0:
				seg_start = now
			times.append((now - last) / 1000.0)
			main_times.append((clampi(_pre_draw_usec, last, now) - last) / 1000.0)
			draws.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
			prims.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
			var helper = _helper()
			if helper != null:
				slots_max = maxi(slots_max, helper.slot_count())
				if helper.is_holder(driver_id) and helper.strength_of(driver_id) > 0.8:
					armed = true
			var counts := _counts(true)
			rendered_last = maxi(rendered_last, int(counts[0]))
			rendered_min = mini(rendered_min, int(counts[0]))
			animated_last = int(counts[1])
			animated_max = maxi(animated_max, animated_last)
			animated_min = mini(animated_min, animated_last)
		last = now
		i += 1
		var driver_node: Node3D = _view.payloads.get(driver_id)
		if driver_node != null:
			_view.camera.global_position = driver_node.global_position \
				+ driver_node.global_basis * Vector3(-0.8, 1.05, 1.0)
			_view.camera.look_at(driver_node.global_position + Vector3(0.0, 0.22, 0.0), Vector3.UP)
			_view.camera.fov = 48.0
		var sync0 := Time.get_ticks_usec()
		_view.sync()
		sync_times.append((Time.get_ticks_usec() - sync0) / 1000.0)
		var lod0 := Time.get_ticks_usec()
		_view.model_lod.update(720.0)
		lod_times.append((Time.get_ticks_usec() - lod0) / 1000.0)
		if armed and not captured:
			await RenderingServer.frame_post_draw
			var image: Image = _viewport.get_texture().get_image()
			var save_result := image.save_png("user://walk-closeup-animal.png")
			if save_result == OK:
				captured = true
				# A release package is not debuggable, so the wrapper
				# cannot read user://; Download is pullable over ADB.
				if OS.get_name() == "Android":
					image.save_png("/storage/emulated/0/Download/vlacky-joint-closeup-animal.png")
				print("WALKPROBE_CLOSEUP_ANIMAL_SAVED ", JSON.stringify({"pid": OS.get_process_id()}))
				_save_pc_closeup("walk-closeup-animal.png")
				await _settle(3)
			else:
				print("WALKPROBE_CLOSEUP_ANIMAL_SAVE_FAILED error=", save_result)
	_view.camera.near = near_before
	var elapsed_s := float(Time.get_ticks_usec() - seg_start) / 1000000.0 if seg_start > 0 else 0.0
	_report("joint-closeup-animal", true, times, sync_times, lod_times, main_times, draws, prims, snap0, elapsed_s, slots_max, rendered_last, rendered_min, animated_last, animated_max, animated_min, i, "joint_" + technique)
	_reset_scene()
	_apply_walk_mode("static")


## Visual proof on the real window (VI-A2 closing, rigid builds only).
## The probe's own SubViewportContainer presents on PC but not on
## Android in this setup (window screencaps and the root texture kept
## showing the 2D map; the sub-viewport texture reads back black),
## so this segment drives the GAME's own 3D view instead: CAB mode
## with chase camera on the pilot walker, orbited to the side
## (_look_yaw) so the stride shows in profile through the production
## presentation path. Runs after all measured segments, so nothing
## measured is disturbed. One pilot look at a time; VISUAL_<name>
## markers plus texture saves (see _save_visual_marker).
func _visual_segment(a7 := false) -> void:
	_reset_scene()
	var walker: Main.Cargo = _people[0]
	_world.chase_camera = true
	_world.set_view_mode(2)
	var vm = _world.view_mode
	print("WALKPROBE_VISUALDIAG ", JSON.stringify({
		"container": [_container.size.x, _container.size.y],
		"viewport": [_viewport.size.x, _viewport.size.y],
		"window": [get_window().size.x, get_window().size.y],
		"game_view": vm != null,
	}))
	vm.set_mode(2, walker.get_instance_id())
	vm.view.options.person_walk_request = "rigid"
	vm._look_yaw = PI * 0.5
	vm._look_pitch = 0.0
	vm._snap = true
	for i in _people.size():
		if i == 0:
			continue
		_people[i].place(_world._cargo_layer, _home(i) + Vector2(0, -3000), false)
	vm.view.sync()
	await _visual_wait_ready(walker, vm)
	var specs := [
		["VISUAL_C", 0, "summer", true],
		["VISUAL_SKIRT_FRONT", 2, "summer", true, PI],
		["VISUAL_SKIRT_BACK", 2, "summer", true, 0.0],
		["VISUAL_SKIRT_34", 2, "summer", true, PI * 0.25],
		["VISUAL_COAT", 0, "winter", true],
		["VISUAL_NOSHADOW", 0, "summer", false],
	]
	if a7:
		# A7 phase 1 visuals: both techniques on the pilot looks
		# (spec index 5 = walk request for the shot).
		specs = [
			["VISUAL_A7_SHADER_C", 0, "summer", true, PI * 0.5, "shader"],
			["VISUAL_A7_RIGID_C", 0, "summer", true, PI * 0.5, "rigid"],
			["VISUAL_A7_RIGID_SKIRT_FRONT", 2, "summer", true, PI, "rigid"],
			["VISUAL_A7_RIGID_SKIRT_BACK", 2, "summer", true, 0.0, "rigid"],
			["VISUAL_A7_RIGID_SKIRT_34", 2, "summer", true, PI * 0.25, "rigid"],
			["VISUAL_A7_RIGID_COAT", 0, "winter", true, PI * 0.5, "rigid"],
			["VISUAL_A7_SHADER_COAT", 0, "winter", true, PI * 0.5, "shader"],
		]
	for spec in specs:
		_world._set_season(String(spec[2]))
		walker.look = int(spec[1])
		var request_val: String = String(spec[5]) if spec.size() > 5 else "rigid"
		var gh = vm.view._walk_helper()
		if request_val == "rigid" and gh != null and gh.rigid_leg_shadow != bool(spec[3]):
			vm.view.options.person_walk_request = "off"
			vm.view.sync()
			gh = vm.view._walk_helper()
			if gh != null:
				gh.rigid_leg_shadow = bool(spec[3])
		vm.view.options.person_walk_request = request_val
		# Open ground south of the village homes: the home route runs
		# tight past buildings/wagons that the side chase camera
		# (1.4 m from the walker) clips into.
		walker.place(_world._cargo_layer, Vector2(600, 950), false)
		walker.walk_to(Vector2(3600, 950), 3000.0 / WALK_SPEED)
		vm.view.sync()
		var yaw := PI * 0.5
		if spec.size() > 4:
			yaw = float(spec[4])
		await _visual_track(walker, vm, String(spec[0]), 6.0, yaw)
	print("WALKPROBE_VISUALDONE")
	if not a7:
		await _chase_segments(walker, vm)


## Wait until the game view has prepared, carries the walker and the
## walk strength has ramped (bounded; the marker logic in the track
## loop still decides the actual capture moment).
func _visual_wait_ready(walker: Main.Cargo, vm) -> void:
	var msec0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - msec0 < 25000:
		await get_tree().process_frame
		if vm.preparing:
			continue
		var gh = vm.view._walk_helper()
		if gh != null and vm.view.payloads.get(walker.get_instance_id()) != null \
				and gh.strength_of(walker.get_instance_id()) > 0.8:
			return


func _visual_track(walker: Main.Cargo, vm, marker: String, seconds: float, yaw := PI * 0.5) -> void:
	# The game view's own _process drives sync and the chase camera;
	# this loop only watches strength, prints the marker and saves
	# texture grabs a couple of drawn frames later.
	var msec0 := Time.get_ticks_msec()
	var marked := false
	var capture_in := -1
	while Time.get_ticks_msec() - msec0 < int(seconds * 1000.0):
		await RenderingServer.frame_post_draw
		# Re-assert the side orbit every frame: set_mode/_prepare can
		# reset the look offsets, and the chase swing needs a moment
		# to settle to the side (hence the delayed marker below,
		# which also walks the figure past the buildings at route
		# start that the side camera would otherwise clip into).
		vm._look_yaw = yaw
		if not marked and Time.get_ticks_msec() - msec0 > 2200:
			var gh = vm.view._walk_helper()
			if gh != null and gh.strength_of(walker.get_instance_id()) > 0.8 \
					and vm.view.payloads.get(walker.get_instance_id()) != null:
				print(marker)
				marked = true
				capture_in = 2
		elif capture_in == 0:
			_save_visual_marker(marker)
			capture_in = -1
		elif capture_in > 0:
			capture_in -= 1


## Chase-camera diagnosis (unmeasured, after the visual segment):
## ABBA off/rigid/off following the same walker on the same open
## route with the full crowd walking (reset scene), same CAB chase
## camera (side orbit) in both modes. Per frame: frame time, camera
## position/forward, figure frame, pose height, model height.
## Summary line CHASESEG per segment; raw rows to CSV (PC: %TEMP%,
## Android: public Download + user://) for offline HF analysis.
func _chase_segments(walker: Main.Cargo, vm) -> void:
	_reset_scene()
	await _visual_wait_ready(walker, vm)
	for mode in ["off", "rigid", "rigid", "off"]:
		vm.view.options.person_walk_request = mode
		vm._look_yaw = PI * 0.5
		vm._look_pitch = 0.0
		vm._snap = true
		walker.place(_world._cargo_layer, Vector2(600, 950), false)
		walker.walk_to(Vector2(3600, 950), 3000.0 / WALK_SPEED)
		vm.view.sync()
		await _chase_record(walker, vm, mode)
	vm.view.options.person_walk_request = "rigid"
	vm.view.sync()
	print("WALKPROBE_CHASEDONE")


func _chase_record(walker: Main.Cargo, vm, mode: String) -> void:
	var idx: int = int(_chase_counts.get(mode, 0))
	_chase_counts[mode] = idx + 1
	var rows: Array = []
	var dts: Array = []
	var cam_pos: Array = []
	var fwds: Array = []
	var msec0 := Time.get_ticks_msec()
	var last := Time.get_ticks_usec()
	while Time.get_ticks_msec() - msec0 < 8000:
		await RenderingServer.frame_post_draw
		vm._look_yaw = PI * 0.5
		var now := Time.get_ticks_usec()
		var pose = vm.view.get("_live_payload_poses").get(walker.get_instance_id())
		var model: Node3D = vm.view.payloads.get(walker.get_instance_id())
		if pose == null or model == null:
			last = now
			continue
		var cam: Camera3D = vm.view.camera
		var frame: Transform3D = vm.view.figure_frame(pose)
		var fwd := -cam.global_transform.basis.z
		var dt := (now - last) / 1000.0
		last = now
		dts.append(dt)
		cam_pos.append(cam.global_position)
		fwds.append(fwd)
		var vals: Array = [
			dt,
			cam.global_position.x, cam.global_position.y, cam.global_position.z,
			fwd.x, fwd.y, fwd.z,
			frame.origin.x, frame.origin.y, frame.origin.z,
			frame.basis.x.x, frame.basis.x.y, frame.basis.x.z,
			pose.height, model.global_position.y,
		]
		var parts := PackedStringArray()
		for v in vals:
			parts.append(str(v))
		rows.append(",".join(parts))
	var sorted_dts := dts.duplicate()
	sorted_dts.sort()
	var sd2 := 0.0
	var ang_sq := 0.0
	var ang_n := 0
	for i in range(2, cam_pos.size()):
		var d: Vector3 = cam_pos[i] - 2.0 * cam_pos[i - 1] + cam_pos[i - 2]
		sd2 += d.length_squared()
	for i in range(1, fwds.size()):
		var c: float = clampf(fwds[i].dot(fwds[i - 1]), -1.0, 1.0)
		var a := rad_to_deg(acos(c))
		ang_sq += a * a
		ang_n += 1
	if cam_pos.size() > 2:
		sd2 = sqrt(sd2 / float(cam_pos.size() - 2))
	var over := func(limit: float) -> int:
		var n := 0
		for v in dts:
			if float(v) > limit:
				n += 1
		return n
	print("CHASESEG ", mode, " ", idx,
		" n=", dts.size(),
		" p50=", sorted_dts[int(0.5 * sorted_dts.size())] if not sorted_dts.is_empty() else 0,
		" p95=", sorted_dts[mini(sorted_dts.size() - 1, int(0.95 * sorted_dts.size()))] if not sorted_dts.is_empty() else 0,
		" p99=", sorted_dts[mini(sorted_dts.size() - 1, int(0.99 * sorted_dts.size()))] if not sorted_dts.is_empty() else 0,
		" max=", sorted_dts[sorted_dts.size() - 1] if not sorted_dts.is_empty() else 0,
		" over33=", over.call(33.3), " over50=", over.call(50.0), " over100=", over.call(100.0),
		" sd2cam=", snappedf(sd2, 0.00001),
		" angrms=", snappedf(sqrt(ang_sq / float(maxi(ang_n, 1))), 0.0001))
	_write_chase_csv(mode, idx, rows)


func _write_chase_csv(mode: String, idx: int, rows: Array) -> void:
	var header := "dt_ms,cam_x,cam_y,cam_z,fwd_x,fwd_y,fwd_z,fig_x,fig_y,fig_z,figfx,figfy,figfz,height,model_y"
	var name := "vlacky-chase-" + mode + "-" + str(idx) + ".csv"
	if OS.get_name() == "Android":
		var ext_err := -1
		var f := FileAccess.open("/storage/emulated/0/Download/" + name, FileAccess.WRITE)
		if f != null:
			f.store_line(header)
			for row in rows:
				f.store_line(row)
			f.close()
			ext_err = OK
		var uf := FileAccess.open("user://" + name, FileAccess.WRITE)
		if uf != null:
			uf.store_line(header)
			for row in rows:
				uf.store_line(row)
			uf.close()
		print("CHASESEGFILE ", name, " ext=", ext_err, " rows=", rows.size())
		return
	var tmp := OS.get_environment("TEMP")
	if tmp.is_empty():
		return
	var f2 := FileAccess.open(tmp.path_join(name), FileAccess.WRITE)
	if f2 != null:
		f2.store_line(header)
		for row in rows:
			f2.store_line(row)
		f2.close()
		print("CHASESEGFILE ", name, " rows=", rows.size())


static func _hide_canvas_layers(node: Node) -> void:
	for child in node.get_children():
		if child is CanvasLayer:
			(child as CanvasLayer).visible = false
		_hide_canvas_layers(child)


## Grab the framed stride at a visual marker. On PC: root-window
## texture to %TEMP% (same idea as _save_pc_closeup). On Android
## (visual segment now drives the game's own view, which presents
## through the production path): root-window texture to public
## Download (pullable over ADB) plus the probe viewport texture and
## user:// copies as fallbacks; VISUAL_SAVED carries all results.
func _save_visual_marker(marker: String) -> void:
	var key := marker.trim_prefix("VISUAL_").to_lower()
	if OS.get_name() == "Android":
		var img := _viewport.get_texture().get_image()
		if img == null:
			print("VISUAL_SAVEFAIL " + marker)
			return
		var ext_err := img.save_png("/storage/emulated/0/Download/vlacky-visual-" + key + ".png")
		var user_err := img.save_png("user://vlacky-visual-" + key + ".png")
		var root_img := get_tree().root.get_texture().get_image()
		var root_err := -1
		if root_img != null:
			root_err = root_img.save_png("/storage/emulated/0/Download/vlacky-visualroot-" + key + ".png")
		print("VISUAL_SAVED " + marker + " ext=" + str(ext_err) + " user=" + str(user_err) + " root=" + str(root_err) + " size=" + str(img.get_size()))
		return
	var tmp := OS.get_environment("TEMP")
	if tmp.is_empty():
		return
	var path := tmp.path_join("vlacky-visual-" + key + ".png")
	var image := get_tree().root.get_texture().get_image()
	if image != null:
		image.save_png(path)


func _save_pc_closeup(file_name := "vlacky-walk-closeup.png") -> void:
	if OS.get_name() == "Android":
		return
	var tmp := OS.get_environment("TEMP")
	if tmp.is_empty():
		return
	var path := tmp.path_join(file_name)
	var image := get_tree().root.get_texture().get_image()
	if image != null and image.save_png(path) == OK:
		print("WALKPROBE_CLOSEUP_PC ", path)
