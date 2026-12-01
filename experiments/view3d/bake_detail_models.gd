extends SceneTree
## Reproduce the small runtime meshes from the same source as the art gallery.
const View := preload("res://scripts/view3d/world_view.gd")
const Models := preload("res://scripts/view3d/detail_models.gd")

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	var renderer := View.new()
	root.add_child(renderer)
	var builder := Models.new(renderer)
	builder.separate_glass = true
	DirAccess.make_dir_recursive_absolute("res://assets/models/painted")
	for kind in ["car", "wagon", "tree"]:
		for lod in 3:
			var model := builder.build_live(kind, lod, Color.WHITE)
			var part: MeshInstance3D = model.get_child(0)
			var mesh: ArrayMesh = part.mesh
			mesh.surface_set_material(0, part.material_override)
			var path := "res://assets/models/painted/%s-lod%d.res" % [kind, lod]
			var error := ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS)
			if error != OK:
				push_error("Cannot bake " + path)
				quit(1)
				return
			print("BAKED ", path)
			model.free()
			await process_frame
	renderer.free()
	await process_frame
	quit()
