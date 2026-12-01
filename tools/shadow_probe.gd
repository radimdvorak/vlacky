extends Node
## Staged only in the isolated shadow-probe APK, with the release engine.
const Main := preload("res://scripts/main.gd")
const View := preload("res://scripts/view3d/world_view.gd")
const CASES := {
	"cube_mesh": "1 — Jedna kostka",
	"cube_multimesh": "2 — Stejná kostka hromadně",
	"forest_meshes": "3 — Stromy jednotlivě",
	"forest_multimesh": "4 — Stejné stromy hromadně",
	"cube_scissor": "5 — Kostka: jiný stínový shader",
	"forest_scissor": "6 — Stejné stromy: jiný shader",
}
const LAST_RUN := "user://shadow-probe-last.json"
const RUN_SECONDS := 20.0
var desktop_check := false
var world
var view: Node3D
var container: SubViewportContainer
var viewport: SubViewport
var status := Label.new()
var shadows := CheckButton.new()
var buttons: Array[Button] = []
var case_id := ""
var elapsed := 0.0
var phase := "menu"
var _sample_at := 0.0


func _ready() -> void:
	if not OS.has_feature("shadow_probe") and not desktop_check:
		get_tree().quit(1)
		return
	AudioServer.set_bus_mute(0, true)
	Input.emulate_mouse_from_touch = true
	world = Main.new()
	world.persistence_enabled = false
	world.automatic_updates_enabled = false
	world.diagnostic_experiment = not desktop_check
	add_child(world)
	world.hide()
	# The hidden map never initializes its off-screen atlas through _draw().
	world._landscape._art.hide()
	world._toolbar.hide()
	world._weather_effects.hide()
	world.set_process_input(false)
	world.set_process_unhandled_input(false)
	var layer := CanvasLayer.new()
	layer.layer = 25
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(16, 16)
	layer.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	var title := Label.new()
	title.text = "Zkouška 3D stínů — oddělená aplikace"
	column.add_child(title)
	status.text = "Vyberte zkoušku. Každá 20 s přibližuje a otáčí pohled."
	if not desktop_check and FileAccess.file_exists(LAST_RUN):
		var previous = JSON.parse_string(FileAccess.get_file_as_string(LAST_RUN))
		if previous is Dictionary:
			status.text += "\nPoslední zkouška: %s / %s" % [previous.get("case", "?"), previous.get("phase", "?")]
	column.add_child(status)
	_button(column, "Nastavení hlášení chyb", _show_reports)
	world._crash_reports.panel.dismissed.connect(func(): Input.emulate_mouse_from_touch = true)
	shadows.text = "Stíny zapnuté"
	shadows.button_pressed = true
	shadows.custom_minimum_size = Vector2(400, 48)
	column.add_child(shadows)
	for key in CASES:
		_button(column, CASES[key], start_case.bind(key))
	_button(column, "Zpět do nabídky", stop_case)
	get_viewport().size_changed.connect(_resize)
	print("SHADOW_PROBE_READY")


func _show_reports() -> void:
	# The consent panel handles touch itself; emulated mouse presses would
	# otherwise look like a second finger and cancel its pending tap.
	Input.emulate_mouse_from_touch = false
	world._crash_reports.show_settings()


func _button(parent: Node, text: String, action: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(400, 48)
	button.pressed.connect(action)
	parent.add_child(button)
	buttons.append(button)


func start_case(value: String) -> void:
	if not CASES.has(value): return
	_clear_view()
	case_id = value
	elapsed = 0.0
	_sample_at = 0.0
	phase = "prepare"
	# Commit the test identity before creating any 3D resource or shader.
	_record()
	container = SubViewportContainer.new()
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(container)
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	container.add_child(viewport)
	view = View.new()
	# Keep the original reproductions available despite automatic GPU detection.
	view.shadow_compatibility = value.ends_with("scissor")
	view.shadows_enabled = shadows.button_pressed
	view.compact_shadows = true
	viewport.add_child(view)
	_resize()
	var floor_mesh = view.box(view.static_root, Vector3(30, 0.12, 30), Vector3(0, -0.08, 0), Color("a5b67c"))
	floor_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if value.begins_with("cube"):
		var mesh := BoxMesh.new()
		mesh.size = Vector3(1.5, 1.5, 1.5)
		mesh.material = view.material(Color("57835c"), true)
		var pose := Transform3D(Basis.IDENTITY, Vector3(0, 0.75, 0))
		if value != "cube_multimesh":
			var node := MeshInstance3D.new()
			node.mesh = mesh
			node.transform = pose
			view.static_root.add_child(node)
		else:
			var multi := MultiMesh.new()
			multi.transform_format = MultiMesh.TRANSFORM_3D
			multi.mesh = mesh
			multi.instance_count = 1
			multi.set_instance_transform(0, pose)
			var node := MultiMeshInstance3D.new()
			node.multimesh = multi
			view.static_root.add_child(node)
	else:
		# The production scenery builds identical deterministic poses/materials
		# for both cases. Only the drawing method changes, not the trees.
		var geometry := Main.WorldState.Geometry.new()
		for y in range(-4, 5):
			for x in range(-4, 5): geometry.landscape[Vector2i(x, y)] = "forest"
		view.scenery.build(view, geometry)
		if value == "forest_meshes": _expand_instances()
	shadows.disabled = true
	phase = "render"
	_position_camera()
	_record()
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	status.text = "%s / stíny %s\nZkouška běží 20 s…" % [CASES[case_id], "ano" if shadows.button_pressed else "ne"]


func _expand_instances() -> void:
	for child in view.static_root.get_children():
		if not child is MultiMeshInstance3D: continue
		var multi: MultiMesh = child.multimesh
		for i in multi.instance_count:
			var node := MeshInstance3D.new()
			node.mesh = multi.mesh
			node.transform = multi.get_instance_transform(i)
			node.cast_shadow = child.cast_shadow
			view.static_root.add_child(node)
		view.static_root.remove_child(child)
		child.queue_free()


func _process(delta: float) -> void:
	if phase != "render": return
	elapsed += delta
	_position_camera()
	if elapsed >= _sample_at:
		_sample_at = elapsed + 1.0
		_record()
	if elapsed >= RUN_SECONDS:
		phase = "completed"
		_record()
		status.text = "%s / stíny %s\nDokončeno bez pádu. Vyberte další zkoušku." % [CASES[case_id], "ano" if shadows.button_pressed else "ne"]


func _position_camera() -> void:
	var distance := 14.0 + 8.0 * sin(elapsed * TAU / 10.0)
	var yaw := elapsed * 0.2
	view.camera.position = Vector3(sin(yaw) * distance, distance * 0.7, cos(yaw) * distance)
	view.camera.look_at(Vector3(0, 0.6, 0))


func _resize() -> void:
	if container != null: container.size = get_viewport().get_visible_rect().size


func _record() -> void:
	var context := {"case": case_id, "phase": phase, "shadows": shadows.button_pressed,
		"shadow_material": "alpha_scissor" if case_id.ends_with("scissor") else "opaque",
		"seconds": elapsed, "fixture": "cube_1_v1" if case_id.begins_with("cube") else "forest_9x9_v1", "clock": "realtime"}
	if view != null: context["camera_position"] = [view.camera.position.x, view.camera.position.y, view.camera.position.z]
	print("SHADOW_PROBE ", JSON.stringify(context))
	if desktop_check: return
	var file := FileAccess.open(LAST_RUN, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(context))
		file.flush()
		file.close()
	var reports = world._crash_reports
	if reports.active:
		reports.sdk.set_tag("shadow_case", case_id)
		reports.sdk.set_context("shadow_probe", context)
		reports.record("shadow_probe", {"case": case_id, "phase": phase})


func stop_case() -> void:
	phase = "stopped"
	if not case_id.is_empty(): _record()
	_clear_view()
	status.text = "Vyberte zkoušku. Každá 20 s přibližuje a otáčí pohled."


func _clear_view() -> void:
	if container != null:
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		remove_child(container)
		container.queue_free()
	container = null
	viewport = null
	view = null
	shadows.disabled = false
