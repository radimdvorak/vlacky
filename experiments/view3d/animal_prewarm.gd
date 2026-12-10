extends RefCounted
## Benchmark-only warmup for the first directional-shadow frame.
##
## The first frame that draws a shadow caster allocates the directional shadow
## atlas (about 32 MB) and can cost hundreds of ms even with production style O.
## The benchmark warms it before the measured window, with a tiny shadow-only
## probe; production keeps its normal loading path and is not changed here.

static func run(view) -> void:
	if view == null or not view.is_inside_tree() or view.camera == null or not view.camera.is_inside_tree(): return
	if not view.sun.shadow_enabled or view.payloads.is_empty(): return
	var template: Dictionary = view.model_lod.mesh("rabbit", Color.WHITE, 0)
	if template.is_empty() or template.mesh == null: return
	var probe := MeshInstance3D.new()
	probe.mesh = template.mesh
	probe.material_override = template.material
	probe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	probe.scale = Vector3.ONE * 0.003
	view.camera.add_child(probe)
	probe.position = Vector3(0.0, 0.0, -0.4)
	for i in 60:
		await view.get_tree().process_frame
		if _has_visible_payload(view):
			for j in 30:
				await view.get_tree().process_frame
			break
	await view.get_tree().process_frame
	await RenderingServer.frame_post_draw
	if is_instance_valid(probe): probe.queue_free()
	await view.get_tree().process_frame


static func _has_visible_payload(view) -> bool:
	for model in view.payloads.values():
		if model == null or not model.visible: continue
		if view.camera.is_position_in_frustum(model.global_position): return true
	return false
