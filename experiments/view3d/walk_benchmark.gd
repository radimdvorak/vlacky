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
const PersonWalk := preload("res://scripts/view3d/person_walk.gd")
const WALKERS := 90
const SEGMENT_FRAMES := 240
const WALK_SPEED := 70.0
const METRES_PER_UNIT := 0.02

var _world
var _view
var _container: SubViewportContainer
var _viewport: SubViewport
var _people: Array = []
var _center := Vector3.ZERO
var _pre_draw_usec := 0
var _dist_prev := PackedVector2Array()
var _dist_total := 0.0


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


func _run() -> void:
	var powervr: bool = ShadowCompatibility.required(OS.get_name(), RenderingServer.get_current_rendering_method(), RenderingServer.get_video_adapter_name())
	print("WALKBENCH ", JSON.stringify({
		"start": true, "os": OS.get_name(), "adapter": RenderingServer.get_video_adapter_name(),
		"powervr_required": powervr, "walkers": WALKERS,
		"walk_powervr_blocked": powervr and not PersonWalk.POWERVR_VARIANT_VERIFIED,
	}))
	_world = load("res://main.tscn").instantiate()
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
	_container = SubViewportContainer.new()
	_container.stretch = true
	add_child(_container)
	_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_viewport = SubViewport.new()
	var win_size := get_window().size
	if win_size.x <= 0 or win_size.y <= 0:
		win_size = DisplayServer.window_get_size()
	if win_size.x <= 0 or win_size.y <= 0:
		win_size = Vector2i(1280, 720)
	_viewport.size = win_size
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.own_world_3d = true
	_container.add_child(_viewport)
	_view = View.new()
	_view.model_lod_enabled = true
	_viewport.add_child(_view)
	await get_tree().process_frame
	# The window size can settle only after the first frame (notably on
	# Android); adopt the real size once it is known.
	if get_window().size.x > 0 and get_window().size.y > 0 and get_window().size != _viewport.size:
		_viewport.size = get_window().size
	await _view.rebuild(_world.world_state)
	_view.sync()
	var focus: Vector3 = _view.point(Vector2(820, 520), 0.2)
	_center = focus
	for i in WALKERS:
		_people.append(_spawn(i))
	_reset_scene()
	await _settle(4)
	print("WALKPROBE_DIAG ", JSON.stringify({
		"viewport": [_viewport.size.x, _viewport.size.y],
		"window": [get_window().size.x, get_window().size.y],
		"payloads": _view.payloads.size(), "counts": _counts(false),
	}))
	await _shader_isolation()
	for round_no in 2:
		for walk_on in ([false, true, true, false] if round_no == 0 else [true, false, false, true]):
			await _segment("walk90", walk_on)
	await _churn_segment()
	await _segment("orbit90", true, 300, true)
	await _closeup_segment()
	print("WALKPROBE_DONE")
	get_tree().quit(0)


func _spawn(i: int) -> Main.Cargo:
	var item := Main.Cargo.new()
	item.character_kind = "person"
	item.person_color = Color("cf825b") if i < 20 else Color("648fc0")
	item.look = i % 18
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
	for i in _people.size():
		var item: Main.Cargo = _people[i]
		var home := _home(i)
		item.place(_world._cargo_layer, home, false)
		item.walk_to(home + Vector2(3000, 0), 3000.0 / WALK_SPEED)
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


func _dist_step() -> void:
	for i in _people.size():
		var now: Vector2 = (_people[i] as Main.Cargo).global_position
		_dist_total += now.distance_to(_dist_prev[i])
		_dist_prev[i] = now


## [rendered, animated] walkers this frame: payload present, visible and
## inside the camera frustum; animated additionally carries the walk
## material. The frustum test is manual (camera transform + fov + viewport
## aspect): the engine's `is_position_in_frustum` returned false for the
## whole crowd on Android (first G73 run reported rendered = 0 while the
## scene drew the same ~842k primitives as on PC), which would have made
## the A/B counts meaningless there.
func _counts(walk_on: bool) -> Array:
	var walk_mat = _view.person_walk_material() if walk_on else null
	var rendered := 0
	var animated := 0
	var cam: Camera3D = _view.camera
	var cam_inv := cam.global_transform.affine_inverse()
	var aspect := float(_viewport.size.x) / maxf(1.0, float(_viewport.size.y))
	var tan_half := tan(deg_to_rad(cam.fov * 0.5))
	for item in _people:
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
		if walk_mat != null and node.get_child_count() > 0:
			var part = node.get_child(0)
			if part is MeshInstance3D and (part as MeshInstance3D).material_override == walk_mat:
				animated += 1
	return [rendered, animated]


## Walk-shader code for one isolation variant, with the same substitutions
## `WorldView._make_person_walk_material` applies on this device.
func _variant_code(kind: String) -> String:
	var matte: bool = _view.matte_lighting
	var alpha_line := "" if kind == "d_noalpha" else "ALPHA = 1.0;\n\tALPHA_SCISSOR_THRESHOLD = 0.0;\n\t"
	var specular_mode := "" if not matte else ", specular_disabled"
	var code: String = PersonWalk.SHADER_CODE
	code = code.replace("%SPECULAR%", "0.0" if matte else "0.15").replace("%SPECULAR_MODE%", specular_mode).replace("%ALPHA_LINE%", alpha_line).replace("%LEG_AMP%", str(PersonWalk.LEG_AMPLITUDE)).replace("%HIP_H%", str(PersonWalk.HIP_HEIGHT)).replace("%TOE_X%", str(PersonWalk.FOOT_TOE_LEVER)).replace("%DEFORM%", PersonWalk.DEFORM_MIX if kind.begins_with("mixrot") or kind.begins_with("prodtext") else PersonWalk.DEFORM_BRANCH)
	match kind:
		"b_noinstance":
			code = code.replace("instance uniform float walk_swing = 0.0;", "const float WALK_SWING_CONST = 0.7;")
			code = code.replace("walk_swing", "WALK_SWING_CONST")
		"c_nodeform":
			code = code.replace("* walk_swing", "* 0.0")
			code = code.replace("void vertex() {", "void vertex() {\n\tVERTEX.x += walk_swing * 0.0;")
		"f_depthopaque":
			code = code.replace("cull_disabled", "cull_disabled, depth_draw_opaque")
		"minimal":
			var vstart := code.find("void vertex() {")
			code = code.substr(0, vstart) + "void vertex() {\n\tVERTEX.x += walk_swing * 0.0;\n}"
		"uv2only":
			var vstart2 := code.find("void vertex() {")
			code = code.substr(0, vstart2) + "void vertex() {\n\tVERTEX.x += (UV2.x + UV2.y) * walk_swing * 0.0;\n}"
		"deform_nonormal":
			code = code.replace("\t\tNORMAL = rotate_z(NORMAL, a);\n", "")
		"prodtext":
			pass
		"prodtext_nocomment":
			var kept: Array = []
			var in_vertex := false
			for ln in code.split("\n"):
				if ln.contains("void vertex() {"):
					in_vertex = true
				if in_vertex and ln.strip_edges().begins_with("//"):
					continue
				kept.append(ln)
				if in_vertex and ln.strip_edges() == "}":
					in_vertex = false
			code = "\n".join(kept)
		"mixrot_fragplain", "mixrot_fragalpha", "mixrot_fragempty":
			var vstart9 := code.find("void vertex() {")
			var vertex_text := "void vertex() {\n\tfloat leg_angle = LEG_AMPLITUDE * walk_swing;\n\tfloat part = UV2.x;\n\tfloat w = clamp(UV2.y, 0.0, 1.0);\n\tfloat leg = leg_angle * w;\n\tfloat arm = ARM_AMPLITUDE * walk_swing * w;\n\tvec3 r1 = HIP_ZPOS + rotate_z(VERTEX - HIP_ZPOS, leg);\n\tvec3 r2 = HIP_ZNEG + rotate_z(VERTEX - HIP_ZNEG, -leg);\n\tvec3 r3 = SHOULDER_ZPOS + rotate_z(VERTEX - SHOULDER_ZPOS, -arm);\n\tvec3 r4 = SHOULDER_ZNEG + rotate_z(VERTEX - SHOULDER_ZNEG, arm);\n\tvec3 n1 = rotate_z(NORMAL, leg);\n\tvec3 n2 = rotate_z(NORMAL, -leg);\n\tvec3 n3 = rotate_z(NORMAL, -arm);\n\tvec3 n4 = rotate_z(NORMAL, arm);\n\tfloat is1 = step(0.5, part) * (1.0 - step(1.5, part)) + step(4.5, part) * (1.0 - step(5.5, part));\n\tfloat is2 = step(1.5, part) * (1.0 - step(2.5, part)) + step(5.5, part);\n\tfloat is3 = step(2.5, part) * (1.0 - step(3.5, part));\n\tfloat is4 = step(3.5, part) * (1.0 - step(4.5, part));\n\tVERTEX = mix(VERTEX, r1 * is1 + r2 * is2 + r3 * is3 + r4 * is4, w);\n\tNORMAL = normalize(mix(NORMAL, n1 * is1 + n2 * is2 + n3 * is3 + n4 * is4, w));\n\tVERTEX.y -= (1.0 - cos(leg_angle)) * HIP_HEIGHT - FOOT_TOE_LEVER * abs(sin(leg_angle));\n}"
			var frag_text := ""
			if kind == "mixrot_fragplain":
				frag_text = "\n\nvoid fragment() {\n\tALBEDO = COLOR.rgb;\n\tROUGHNESS = 0.95;\n\tSPECULAR = %s;\n\tMETALLIC = 0.0;\n}" % ("0.0" if matte else "0.15")
			elif kind == "mixrot_fragalpha":
				frag_text = "\n\nvoid fragment() {\n\tALPHA = 1.0;\n\tALPHA_SCISSOR_THRESHOLD = 0.0;\n\tALBEDO = COLOR.rgb;\n\tROUGHNESS = 0.95;\n\tSPECULAR = %s;\n\tMETALLIC = 0.0;\n}" % ("0.0" if matte else "0.15")
			else:
				frag_text = "\n\nvoid fragment() {\n}"
			code = code.substr(0, vstart9) + vertex_text + frag_text
		"rotateonly":
			var vstart3 := code.find("void vertex() {")
			code = code.substr(0, vstart3) + "void vertex() {\n\tVERTEX = HIP_ZPOS + rotate_z(VERTEX - HIP_ZPOS, walk_swing * 0.3);\n}"
		"droponly":
			var vstart4 := code.find("void vertex() {")
			code = code.substr(0, vstart4) + "void vertex() {\n\tfloat leg_angle = LEG_AMPLITUDE * walk_swing;\n\tVERTEX.y -= (1.0 - cos(leg_angle)) * HIP_HEIGHT - FOOT_TOE_LEVER * abs(sin(leg_angle));\n}"
		"condonly":
			var vstart5 := code.find("void vertex() {")
			code = code.substr(0, vstart5) + "void vertex() {\n\tfloat part = UV2.x;\n\tfloat w = clamp(UV2.y, 0.0, 1.0);\n\tif (w >= 0.0015 && part >= 0.5 && walk_swing != 0.0) {\n\t\tVERTEX.x += walk_swing * 0.0;\n\t}\n}"
		"rotate_varpivot":
			var vstart6 := code.find("void vertex() {")
			code = code.substr(0, vstart6) + "void vertex() {\n\tfloat part = UV2.x;\n\tvec3 pivot = HIP_ZPOS * step(0.5, part) * (1.0 - step(1.5, part)) + HIP_ZNEG * step(1.5, part);\n\tVERTEX = pivot + rotate_z(VERTEX - pivot, walk_swing * 0.3);\n}"
		"full_nodrop":
			code = code.replace("\n\tVERTEX.y -= (1.0 - cos(leg_angle)) * HIP_HEIGHT - FOOT_TOE_LEVER * abs(sin(leg_angle));", "")
		"full_noexpand":
			code = code.replace("\t\tVERTEX = pivot + rotate_z(VERTEX - pivot, a);\n\t\tNORMAL = rotate_z(NORMAL, a);", "\t\tfloat ca = cos(a);\n\t\tfloat sa = sin(a);\n\t\tvec3 rel = VERTEX - pivot;\n\t\tVERTEX = pivot + vec3(rel.x * ca - rel.y * sa, rel.x * sa + rel.y * ca, rel.z);\n\t\tNORMAL = vec3(NORMAL.x * ca - NORMAL.y * sa, NORMAL.x * sa + NORMAL.y * ca, NORMAL.z);")
		"mixrot":
			var vstart7 := code.find("void vertex() {")
			code = code.substr(0, vstart7) + "void vertex() {\n\tfloat leg_angle = LEG_AMPLITUDE * walk_swing;\n\tfloat part = UV2.x;\n\tfloat w = clamp(UV2.y, 0.0, 1.0);\n\tfloat leg = leg_angle * w;\n\tfloat arm = ARM_AMPLITUDE * walk_swing * w;\n\tvec3 r1 = HIP_ZPOS + rotate_z(VERTEX - HIP_ZPOS, leg);\n\tvec3 r2 = HIP_ZNEG + rotate_z(VERTEX - HIP_ZNEG, -leg);\n\tvec3 r3 = SHOULDER_ZPOS + rotate_z(VERTEX - SHOULDER_ZPOS, -arm);\n\tvec3 r4 = SHOULDER_ZNEG + rotate_z(VERTEX - SHOULDER_ZNEG, arm);\n\tvec3 n1 = rotate_z(NORMAL, leg);\n\tvec3 n2 = rotate_z(NORMAL, -leg);\n\tvec3 n3 = rotate_z(NORMAL, -arm);\n\tvec3 n4 = rotate_z(NORMAL, arm);\n\tfloat is1 = step(0.5, part) * (1.0 - step(1.5, part)) + step(4.5, part) * (1.0 - step(5.5, part));\n\tfloat is2 = step(1.5, part) * (1.0 - step(2.5, part)) + step(5.5, part);\n\tfloat is3 = step(2.5, part) * (1.0 - step(3.5, part));\n\tfloat is4 = step(3.5, part) * (1.0 - step(4.5, part));\n\tVERTEX = mix(VERTEX, r1 * is1 + r2 * is2 + r3 * is3 + r4 * is4, w);\n\tNORMAL = normalize(mix(NORMAL, n1 * is1 + n2 * is2 + n3 * is3 + n4 * is4, w));\n\tVERTEX.y -= (1.0 - cos(leg_angle)) * HIP_HEIGHT - FOOT_TOE_LEVER * abs(sin(leg_angle));\n}"
		"angleonly":
			var vstart8 := code.find("void vertex() {")
			code = code.substr(0, vstart8) + "void vertex() {\n\tfloat part = UV2.x;\n\tfloat w = clamp(UV2.y, 0.0, 1.0);\n\tfloat angle = 0.0;\n\tif (part < 1.5) {\n\t\tangle = LEG_AMPLITUDE * walk_swing;\n\t} else if (part < 2.5) {\n\t\tangle = -LEG_AMPLITUDE * walk_swing;\n\t} else if (part < 3.5) {\n\t\tangle = -ARM_AMPLITUDE * walk_swing;\n\t} else if (part < 4.5) {\n\t\tangle = ARM_AMPLITUDE * walk_swing;\n\t} else if (part < 5.5) {\n\t\tangle = LEG_AMPLITUDE * walk_swing;\n\t} else {\n\t\tangle = -LEG_AMPLITUDE * walk_swing;\n\t}\n\tVERTEX = HIP_ZPOS + rotate_z(VERTEX - HIP_ZPOS, angle * w);\n}"
		"arith":
			var old_block := "\t\tfloat angle = 0.0;\n\t\tvec3 pivot = vec3(0.0);\n\t\tif (part < 1.5) {\n\t\t\tangle = LEG_AMPLITUDE * walk_swing;\n\t\t\tpivot = HIP_ZPOS;\n\t\t} else if (part < 2.5) {\n\t\t\tangle = -LEG_AMPLITUDE * walk_swing;\n\t\t\tpivot = HIP_ZNEG;\n\t\t} else if (part < 3.5) {\n\t\t\tangle = -ARM_AMPLITUDE * walk_swing;\n\t\t\tpivot = SHOULDER_ZPOS;\n\t\t} else if (part < 4.5) {\n\t\t\tangle = ARM_AMPLITUDE * walk_swing;\n\t\t\tpivot = SHOULDER_ZNEG;\n\t\t} else if (part < 5.5) {\n\t\t\tangle = LEG_AMPLITUDE * walk_swing;\n\t\t\tpivot = HIP_ZPOS;\n\t\t} else {\n\t\t\tangle = -LEG_AMPLITUDE * walk_swing;\n\t\t\tpivot = HIP_ZNEG;\n\t\t}"
			var new_block := "\t\tfloat angle = LEG_AMPLITUDE * walk_swing * (step(0.5, part) * (1.0 - step(1.5, part)) - step(1.5, part) * (1.0 - step(2.5, part)) + step(4.5, part) * (1.0 - step(5.5, part)) - step(5.5, part)) - ARM_AMPLITUDE * walk_swing * (step(2.5, part) * (1.0 - step(3.5, part)) - step(3.5, part) * (1.0 - step(4.5, part)));\n\t\tvec3 pivot = HIP_ZPOS * (step(0.5, part) * (1.0 - step(1.5, part)) + step(4.5, part) * (1.0 - step(5.5, part))) + HIP_ZNEG * (step(1.5, part) * (1.0 - step(2.5, part)) + step(5.5, part)) + SHOULDER_ZPOS * step(2.5, part) * (1.0 - step(3.5, part)) + SHOULDER_ZNEG * step(3.5, part) * (1.0 - step(4.5, part));"
			code = code.replace(old_block, new_block)
	return code


## VLACKY-5 isolation (Android only): compile and draw walk-shader variants
## one by one under the real sun/shadows, logging a marker before each, so
## the last marker before a native crash names the culprit feature. Order
## runs feature-poor variants first; the full shader comes last.
func _shader_isolation() -> void:
	if OS.get_name() != "Android":
		return
	var person_mesh: Mesh = _view.model_lod.mesh("person", Color("cf825b"), 0, 0).mesh
	var variants := [["mixrot_fragplain", true], ["mixrot_fragalpha", true], ["mixrot_fragempty", true]]
	for entry in variants:
		var kind: String = entry[0]
		var cast: bool = entry[1]
		print("WALKSHADER_ISOLATION BEGIN ", kind, " cast_shadow=", cast)
		var mat: Material
		if kind.begins_with("prod_"):
			mat = _view.person_walk_material()
		else:
			var shader := Shader.new()
			shader.code = _variant_code("full" if kind.begins_with("e_") else kind)
			var smat := ShaderMaterial.new()
			smat.shader = shader
			mat = smat
		var inst := MeshInstance3D.new()
		inst.mesh = person_mesh
		inst.material_override = mat
		if kind.ends_with("_param"):
			inst.set_instance_shader_parameter("walk_swing", 0.7)
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		inst.position = _center + Vector3(0.0, -0.05, 0.0)
		inst.scale = Vector3.ONE * 2.0
		_viewport.add_child(inst)
		_view.camera.global_position = _center + Vector3(0.6, 0.55, 2.3)
		_view.camera.look_at(_center + Vector3(0.0, 0.25, 0.0), Vector3.UP)
		_view.camera.fov = 45.0
		await _settle(6)
		print("WALKSHADER_ISOLATION END ", kind, " cast_shadow=", cast)
		inst.queue_free()
		await _settle(2)


func _report(label: String, walk_on: bool, times: Array, sync_times: Array, lod_times: Array, main_times: Array, draws: Array, prims: Array, snap0: Array, elapsed_s: float, slots_max: int, rendered: int, animated: int, animated_max: int, frames: int) -> void:
	times.sort()
	sync_times.sort()
	lod_times.sort()
	main_times.sort()
	draws.sort()
	prims.sort()
	var snap1 := _snapshot()
	var helper = _helper()
	var applies_delta: int = snap1[0] - int(snap0[0])
	var releases_delta: int = snap1[1] - int(snap0[1])
	var holders_delta: int = snap1[2] - int(snap0[2])
	var restores_delta: int = snap1[3] - int(snap0[3])
	var destroyed_delta: int = snap1[4] - int(snap0[4])
	var per_sec := func(delta: int) -> float: return float(delta) / elapsed_s if elapsed_s > 0.0 else 0.0
	print("WALKBENCH ", JSON.stringify({
		"label": label, "walk_on": walk_on,
		"ms_p50": _percentile(times, 0.5), "ms_p95": _percentile(times, 0.95), "ms_p99": _percentile(times, 0.99),
		"view_sync_ms_p50": _percentile(sync_times, 0.5),
		"model_lod_update_ms_p50": _percentile(lod_times, 0.5),
		"main_update_ms_p50": _percentile(main_times, 0.5), "main_update_ms_mean": _mean(main_times),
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
		"walkers_rendered": rendered, "walkers_animated": animated, "walkers_animated_max": animated_max,
		"frames": frames, "seconds": elapsed_s,
	}))


## One A/B segment from the identical reset scene. `main_update` samples
## the whole main-thread frame update (previous post-draw to this frame's
## pre-draw, as in comparison.gd); `model_lod_update` times only the
## `model_lod.update` call inside it.
func _segment(label: String, walk_on: bool, frames := SEGMENT_FRAMES, orbit := false) -> void:
	_reset_scene()
	_view.options.person_walk_animation = walk_on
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
	var animated_last := 0
	var animated_max := 0
	var last := Time.get_ticks_usec()
	var seg_start := 0
	var orbit_angle := 0.0
	for i in frames:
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
			var h = _helper()
			if h != null:
				slots_max = maxi(slots_max, h.slot_count())
			var counts := _counts(walk_on)
			# Maximum over the segment, not the last sample: on slow
			# devices a 240-frame segment runs ~9 s of sim time and the
			# crowd walks out of the static frustum before it ends.
			rendered_last = maxi(rendered_last, int(counts[0]))
			animated_last = int(counts[1])
			animated_max = maxi(animated_max, animated_last)
			if i == 10:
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
		if orbit:
			orbit_angle += TAU / float(frames)
			var target := _center + Vector3(sin(orbit_angle) * 9.0, 4.0, cos(orbit_angle) * 9.0)
			_view.camera.global_position = target
			_view.camera.look_at(_center, Vector3.UP)
		var sync0 := Time.get_ticks_usec()
		_view.sync()
		sync_times.append((Time.get_ticks_usec() - sync0) / 1000.0)
		var lod0 := Time.get_ticks_usec()
		_view.model_lod.update(720.0)
		lod_times.append((Time.get_ticks_usec() - lod0) / 1000.0)
	var elapsed_s := float(Time.get_ticks_usec() - seg_start) / 1000000.0 if seg_start > 0 else 0.0
	_report(label, walk_on, times, sync_times, lod_times, main_times, draws, prims, snap0, elapsed_s, slots_max, rendered_last, animated_last, animated_max, frames)


## Repeatedly starts and stops subsets of the crowd (walk on), syncing
## every frame and toggling a subset every 0.5 s: slot assignment/release
## churn rate and the cap under turnover. (The old probe paused between
## toggles and did not sync during the pause.)
func _churn_segment() -> void:
	_reset_scene()
	_view.options.person_walk_animation = true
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
	var animated_last := 0
	var animated_max := 0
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
			animated_last = int(counts[1])
			animated_max = maxi(animated_max, animated_last)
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
	_report("churn", true, times, sync_times, lod_times, main_times, draws, prims, snap0, elapsed_s, slots_max, rendered_last, animated_last, animated_max, frame_no)


## Close tracking shot of the nearest walker. The WALKPROBE_CLOSEUP marker
## is printed only after the camera has tracked a walker into a clear
## stride (|swing| > 0.55) and that shot has been drawn for a few frames,
## so the wrapper's window screenshot really shows deformed limbs. On PC
## the same window image is saved to %TEMP%\vlacky-walk-closeup.png.
func _closeup_segment() -> void:
	_reset_scene()
	_view.options.person_walk_animation = true
	_view.sync()
	# Proof shot, not a crowd measurement: park the crowd far north so a
	# single walker strides across an empty frame in profile — in the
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
	var animated_last := 0
	var animated_max := 0
	var marker_pending := 0
	var marker_done := false
	var last := Time.get_ticks_usec()
	var seg_start := 0
	for i in 360:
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
			var h = _helper()
			if h != null:
				slots_max = maxi(slots_max, h.slot_count())
			var counts := _counts(true)
			rendered_last = maxi(rendered_last, int(counts[0]))
			animated_last = int(counts[1])
			animated_max = maxi(animated_max, animated_last)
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
			if node2.get_child_count() > 0 and node2.get_child(0) is MeshInstance3D:
				var swing_v = (node2.get_child(0) as MeshInstance3D).get_instance_shader_parameter("walk_swing")
				swing_now = float(swing_v) if swing_v != null else 0.0
		if not marker_done and i >= 15 and absf(swing_now) > 0.55:
			marker_pending = 2
		if marker_pending > 0:
			marker_pending -= 1
			if marker_pending == 0:
				marker_done = true
				print("WALKPROBE_CLOSEUP")
				_save_pc_closeup()
	var elapsed_s := float(Time.get_ticks_usec() - seg_start) / 1000000.0 if seg_start > 0 else 0.0
	_report("closeup", true, times, sync_times, lod_times, main_times, draws, prims, snap0, elapsed_s, slots_max, rendered_last, animated_last, animated_max, 360)


func _save_pc_closeup() -> void:
	if OS.get_name() == "Android":
		return
	var tmp := OS.get_environment("TEMP")
	if tmp.is_empty():
		return
	var path := tmp.path_join("vlacky-walk-closeup.png")
	var image := get_tree().root.get_texture().get_image()
	if image != null and image.save_png(path) == OK:
		print("WALKPROBE_CLOSEUP_PC ", path)
