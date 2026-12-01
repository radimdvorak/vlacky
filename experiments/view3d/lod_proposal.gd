extends SceneTree
## Offline art proposal only. Nothing here is loaded by the game or changes a save.
## godot --path . --script res://experiments/view3d/lod_proposal.gd
const View := preload("res://scripts/view3d/world_view.gd")
const NAMES := ["Auto", "Autobus", "Lokomotiva", "Nákladní vagon", "Listnáč", "Cestující"]
const KEYS := ["car", "bus", "locomotive", "wagon", "tree", "person"]
const Prototypes := preload("res://experiments/view3d/model_prototypes.gd")
var _builder: Prototypes
var _packer: Node3D
var _output := ""
var _stats: Array = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	AudioServer.set_bus_mute(0, true)
	_output = OS.get_environment("TEMP").path_join("vlacky-lod-proposal")
	DirAccess.make_dir_recursive_absolute(_output)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1440, 1030)
	root.title = "Vláčky · návrh modelů a LOD"
	_packer = View.new()
	root.add_child(_packer)
	_builder = Prototypes.new(_packer)
	for lod in 3:
		var page := Control.new()
		root.add_child(page)
		var bg := ColorRect.new()
		bg.color = Color("eff2e8")
		bg.size = Vector2(root.size)
		page.add_child(bg)
		_label(page, "LOD %d · %s" % [lod, ["Zblízka", "Střední vzdálenost", "V dálce"][lod]], Vector2(32, 22), 32)
		_label(page, "Návrhové modely · stejné měřítko mezi úrovněmi · skutečný Godot render · zatím mimo hru", Vector2(34, 68), 18)
		var viewports: Array[SubViewport] = []
		for i in KEYS.size():
			var x := 32 + (i % 3) * 464
			var y := 110 + (i / 3) * 445
			var panel := Panel.new()
			panel.position = Vector2(x, y)
			panel.size = Vector2(440, 420)
			var plate := StyleBoxFlat.new()
			plate.bg_color = Color("e4eadb")
			plate.set_corner_radius_all(18)
			panel.add_theme_stylebox_override("panel", plate)
			page.add_child(panel)
			var container := SubViewportContainer.new()
			container.position = Vector2(0, 0)
			container.size = Vector2(440, 340)
			container.stretch = true
			panel.add_child(container)
			var viewport := SubViewport.new()
			viewport.size = Vector2i(440, 340)
			viewport.own_world_3d = true
			viewport.msaa_3d = Viewport.MSAA_2X
			container.add_child(viewport)
			var stage := Node3D.new()
			viewport.add_child(stage)
			_stage(stage, KEYS[i])
			var model := _builder.build(KEYS[i], lod)
			stage.add_child(model)
			var triangles := _triangles(model)
			_stats.append({"kind": KEYS[i], "lod": lod, "triangles": triangles, "mesh_instances": model.get_child_count()})
			_label(panel, NAMES[i], Vector2(18, 350), 25)
			_label(panel, "%d trojúhelníků · %d sdružený mesh" % [triangles, model.get_child_count()], Vector2(18, 388), 17)
			viewports.append(viewport)
		for frame in 10: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(_output.path_join("models-lod%d.png" % lod))
		for i in viewports.size():
			viewports[i].get_texture().get_image().save_png(_output.path_join("%s-lod%d.png" % [KEYS[i], lod]))
		page.queue_free()
		for frame in 3: await process_frame
	var report := FileAccess.open(_output.path_join("geometry.json"), FileAccess.WRITE)
	report.store_string(JSON.stringify(_stats, "\t"))
	print("LOD_PROPOSAL ", JSON.stringify({"output": _output, "models": _stats}))
	_packer.queue_free()
	await process_frame
	quit()

func _label(parent: Node, text: String, at: Vector2, font_size: int) -> void:
	var label := Label.new()
	label.text = text
	label.position = at
	label.add_theme_color_override("font_color", Color("425a42"))
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)

func _stage(parent: Node3D, kind: String) -> void:
	var world_environment := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("e4eadb")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("d6dfeb")
	environment.ambient_light_energy = 0.35
	world_environment.environment = environment
	parent.add_child(world_environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -32, 0)
	sun.light_energy = 0.32
	sun.light_color = Color("fff2da")
	sun.shadow_enabled = true
	parent.add_child(sun)
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(20, 20)
	_mesh(parent, floor_mesh, Vector3(0, -0.035, 0), "e4eadb")
	var camera := Camera3D.new()
	parent.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 3.4 if kind == "tree" else (2.2 if kind == "person" else 3.1)
	var target := Vector3(0, 1.25 if kind == "tree" else (0.65 if kind == "person" else 0.92), 0)
	camera.position = target + Vector3(3.5, 1.73, 4.2)
	camera.look_at(target)
	camera.make_current()

func _mesh(parent: Node3D, mesh: Mesh, at: Vector3, color: String) -> MeshInstance3D:
	return _builder._mesh(parent, mesh, at, color)

func _triangles(parent: Node3D) -> int:
	return _builder._triangles(parent)