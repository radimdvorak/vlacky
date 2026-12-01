extends RefCounted

static func run(study) -> void:
	study.profile = "original"
	var experiment = await study.prepare({}, "overview", 80, 4, "summer", "clear", true, "hybrid")
	var lamps = experiment.get_meta("lamps")
	var cache = lamps.static_light
	var saved := JSON.stringify(study.Store.capture(experiment.world))
	var field_id: int = cache.field.get_instance_id()
	var builds: int = experiment.view.geometry_builds
	assert(cache.vertices > 0 and cache.materials.size() > 0)
	assert(cache.sample_at(lamps.entries[0].head - Vector3.UP, Vector3.UP) > 0)
	assert(is_zero_approx(cache.sample_at(lamps.entries[0].head + Vector3.UP, Vector3.UP)), "Downward lamps must not light a roof above them")
	experiment.controller._distance = 8.0
	experiment.controller._update_camera(0)
	await study.get_tree().create_timer(0.9).timeout
	assert(lamps.active_lights() == 2, "Close overview keeps two live lights")
	for slot in lamps.slots: assert(slot.node.light_cull_mask == 3, "Live lights exclude baked static layer")
	for item in cache.originals: assert(item.node.layers == cache.STATIC_LAYER)
	assert(experiment.view.camera.cull_mask & cache.STATIC_LAYER)
	experiment.controller._distance = 32.0
	experiment.controller._update_camera(0)
	await study.get_tree().create_timer(0.9).timeout
	assert(lamps.active_lights() == 0, "Wide overview needs no live lights")
	experiment.world._set_evening(false)
	await study.get_tree().create_timer(0.6).timeout
	for material in cache.materials: assert(material.emission_energy_multiplier == 0)
	assert(not lamps._halos.visible)
	experiment.world._set_evening(true)
	experiment.set_mode(2)
	await study.get_tree().create_timer(0.9).timeout
	assert(lamps.active_lights() == 4, "Vehicle view keeps four live lights")
	experiment.view.set_cab_subject(experiment.selected_train_id)
	await study.get_tree().process_frame
	await RenderingServer.frame_post_draw
	assert(experiment.view.camera.cull_mask & cache.STATIC_LAYER, "Camera refresh must preserve the scenery layer")
	assert(not (experiment.view.camera.cull_mask & 2), "The selected vehicle must remain hidden in its own cab")
	for material in cache.materials: assert(material.emission_energy_multiplier == 1)
	assert(cache.field.get_instance_id() == field_id and experiment.view.geometry_builds == builds, "Camera and day/night must reuse prepared lighting")
	assert(saved == JSON.stringify(study.Store.capture(experiment.world)), "Lighting must not edit the saved world")
	var originals: Array = cache.originals.duplicate()
	var layers: Array = cache.layer_originals.duplicate()
	cache.free()
	for item in originals: assert(item.node.mesh == item.mesh and item.node.material_override == item.material)
	for item in layers: assert(item.node.layers == item.layers)
	await study.dispose(experiment)
	print("Hybrid lighting checks passed: LOD, day/night, masks, cache reuse, save isolation, restoration")
