extends RefCounted
const View := preload("res://scripts/view3d/world_view.gd")
const Compatibility := preload("res://scripts/view3d/shadow_compatibility.gd")


static func run(tree: SceneTree, state, check: Callable) -> void:
	check.call(Compatibility.required("Android", "gl_compatibility", "PowerVR B-Series BXM-8-256"), "PowerVR BXM-8-256 enables compatible shadows on Android OpenGL")
	check.call(Compatibility.required("Android", "gl_compatibility", "IMG bxm 8 256"), "GPU detection accepts vendor spelling and separator differences")
	for example in [["Windows", "gl_compatibility", "PowerVR B-Series BXM-8-256"], ["Android", "mobile", "PowerVR B-Series BXM-8-256"], ["Android", "gl_compatibility", "PowerVR Rogue GE8320"], ["Android", "gl_compatibility", "Adreno 618"], ["Android", "gl_compatibility", ""]]:
		check.call(not Compatibility.required(example[0], example[1], example[2]), "Unrelated platform, renderer or GPU keeps the standard shadow path")
	var views: Array = []
	var packed: Array = []
	for enabled in [false, true]:
		var view := View.new()
		view.shadow_compatibility = enabled
		tree.root.add_child(view)
		view.rebuild(state)
		views.append(view)
		var holder := Node3D.new()
		view.add_child(holder)
		for alpha in [0.0, 0.25]:
			view.box(holder, Vector3.ONE, Vector3(alpha * 4, 0, 0), Color(0.2, 0.4, 0.6, alpha))
		view.pack_meshes(holder)
		check.call(holder.get_child_count() == 1, "Opaque parts still merge with either shadow path")
		packed.append(holder.get_child(0).mesh.surface_get_arrays(0))
		var material := view.material(Color.WHITE, true)
		check.call(Compatibility.is_opaque(material) and Compatibility.is_opaque(view.vertex_material()), "Solid and vertex-colour materials retain opaque merge semantics")
		if enabled:
			check.call(material.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR and material.alpha_scissor_threshold == 0.0, "Compatible material selects the alternate shader without cutting any alpha")
		else:
			check.call(material.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED, "Other GPUs keep their original opaque material")
	check.call(packed[0] == packed[1], "Compatible merging preserves vertices, normals, indices and even zero-alpha colours")
	check.call(views[0].static_root.get_child_count() == views[1].static_root.get_child_count(), "Static region merging retains the same node count")
	check.call(views[0]._model_meshes.size() > 0 and views[0]._model_meshes.keys() == views[1]._model_meshes.keys(), "Vehicle look meshes remain shared with compatible shadows")
	for key in views[0]._model_meshes:
		check.call(views[0]._model_meshes[key].surface_get_arrays(0) == views[1]._model_meshes[key].surface_get_arrays(0), "Compatible vehicle templates retain their geometry and colours")
	var cutout := StandardMaterial3D.new()
	cutout.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	cutout.alpha_scissor_threshold = 0.5
	Compatibility.configure_opaque(cutout)
	check.call(not Compatibility.is_opaque(cutout) and cutout.alpha_scissor_threshold == 0.5, "Real cutout materials are not reclassified or modified")
	var blended := StandardMaterial3D.new()
	blended.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	Compatibility.configure_opaque(blended)
	check.call(not Compatibility.is_opaque(blended) and blended.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA, "Real alpha blending keeps its original semantics")
	for view in views: view.queue_free()
	await tree.process_frame
