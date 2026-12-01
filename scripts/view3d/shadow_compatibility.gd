extends RefCounted
## Avoids the PowerVR BXM opaque depth shader compiler crash (VLACKY-5).
const OPAQUE_MARKER := &"vlacky_opaque_shadow_material"


static func required(platform: String, renderer: String, adapter: String) -> bool:
	var gpu := adapter.to_upper().replace("-", "").replace(" ", "")
	return platform == "Android" and renderer == "gl_compatibility" and gpu.contains("BXM8256")


static func detect() -> bool:
	return required(OS.get_name(), RenderingServer.get_current_rendering_method(), RenderingServer.get_video_adapter_name())


static func configure_opaque(material: StandardMaterial3D) -> void:
	if material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED: return
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	# This is a shader-selection workaround, not a cutout. Even zero alpha
	# remains opaque, as it did before, including colours baked into vertices.
	material.alpha_scissor_threshold = 0.0
	material.set_meta(OPAQUE_MARKER, true)


static func is_opaque(material) -> bool:
	if not material is StandardMaterial3D: return false
	return material.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED or (
		material.get_meta(OPAQUE_MARKER, false) == true
		and material.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		and material.alpha_scissor_threshold == 0.0)
