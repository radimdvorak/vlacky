extends "res://experiments/view3d/lod_proposal.gd"
## Offline texture study. Same LOD 0 geometry, cameras and lights in each pair.
## Uses the same generated model/texture source as the Android A/B diagnostic.
const STUDY_KEYS := ["car", "wagon", "tree"]
const STUDY_NAMES := ["Auto · lak a skla", "Vagon · dřevo a bedna", "Strom · kůra a koruna"]

func _run() -> void:
	AudioServer.set_bus_mute(0, true)
	_output = OS.get_environment("TEMP").path_join("vlacky-texture-proposal")
	DirAccess.make_dir_recursive_absolute(_output)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1760, 1650)
	root.title = "Vláčky · návrh textur"
	_packer = View.new()
	root.add_child(_packer)
	_builder = Prototypes.new(_packer)
	_builder._make_atlas()
	var page := Control.new()
	root.add_child(page)
	var bg := ColorRect.new()
	bg.color = Color("eff2e8")
	bg.size = Vector2(root.size)
	page.add_child(bg)
	_label(page, "Jemné textury · skutečný Godot render", Vector2(32, 20), 32)
	_label(page, "Stejné modely LOD 0, kamera a osvětlení · výtvarný prototyp mimo hru · výkon na mobilu zatím neměřen", Vector2(34, 65), 20)
	_label(page, "BEZ TEXTUR", Vector2(34, 110), 22)
	_label(page, "S TEXTURAMI", Vector2(898, 110), 22)
	var viewports: Array[SubViewport] = []
	for row in 3:
		for column in 2:
			var kind: String = STUDY_KEYS[row]
			var panel := Panel.new()
			panel.position = Vector2(32 + column * 864, 156 + row * 490)
			panel.size = Vector2(832, 466)
			var plate := StyleBoxFlat.new()
			plate.bg_color = Color("e4eadb")
			plate.set_corner_radius_all(16)
			panel.add_theme_stylebox_override("panel", plate)
			page.add_child(panel)
			var container := SubViewportContainer.new()
			container.size = Vector2(832, 410)
			container.stretch = true
			panel.add_child(container)
			var viewport := SubViewport.new()
			viewport.size = Vector2i(832, 410)
			viewport.own_world_3d = true
			viewport.msaa_3d = Viewport.MSAA_2X
			container.add_child(viewport)
			var stage := Node3D.new()
			viewport.add_child(stage)
			_stage(stage, kind)
			if kind != "tree":
				var camera: Camera3D
				for child in stage.get_children():
					if child is Camera3D: camera = child
				camera.size = 1.8 if kind == "car" else 2.1
				var target := Vector3(0, 0.46 if kind == "car" else 0.62, 0)
				camera.position = target + Vector3(3.5, 1.73, 4.2)
				camera.look_at(target)
			var model := _builder.build(kind, 0, column == 1)
			stage.add_child(model)
			_stats.append({"kind":kind,"textured":column == 1,"triangles":_triangles(model),"mesh_instances":model.get_child_count()})
			_label(panel, STUDY_NAMES[row], Vector2(18, 423), 24)
			viewports.append(viewport)
	for frame in 14: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_output.path_join("comparison.png"))
	for row in 3:
		for column in 2:
			viewports[row * 2 + column].get_texture().get_image().save_png(_output.path_join("%s-%s.png" % [STUDY_KEYS[row], "textured" if column else "plain"]))
	_builder._atlas_image.save_png(_output.path_join("surface-atlas.png"))
	var report := FileAccess.open(_output.path_join("geometry.json"), FileAccess.WRITE)
	report.store_string(JSON.stringify(_stats, "\t"))
	print("TEXTURE_PROPOSAL ", JSON.stringify({"output":_output,"models":_stats,"atlas_size":_builder._atlas_image.get_size()}))
	page.queue_free()
	_packer.queue_free()
	await process_frame
	quit()
