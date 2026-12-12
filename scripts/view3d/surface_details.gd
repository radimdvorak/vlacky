extends RefCounted
## Opaque detail textures: vertex colours keep the existing seasonal palette.
const ATLAS := preload("res://assets/textures/surface-details.svg")
const GRAVEL := preload("res://assets/textures/ballast.svg")
## A coarser, higher-contrast gravel with big soft blotches (irregular stones of several tones),
## tiled over about 0.55 world units instead of 0.33. 1 is the default since the coarse texture
## approval; 0 keeps the fine texture of before for comparison.
const GRAVEL_COARSE := preload("res://assets/textures/ballast-coarse.svg")
const TILES := {"roof": Vector2.ZERO, "wood": Vector2(1, 0), "plain": Vector2.ONE}
const DeviceProfile := preload("res://scripts/device_profile.gd")
const RenderOptions := preload("res://scripts/view3d/render_options.gd")

## Distance details and surface textures cost nothing measurable on the
## Galaxy Tab A7 (Adreno 610) and trim the draw count, so every device uses them.
static func supported(_platform: String, _adapter: String) -> bool:
	return true

## Android GPUs other than the measured PowerVR BXM-8-256 count as weak: the
## Galaxy Tab A7 (Adreno 610) reached P95 42-57 ms with full vegetation and a
## shadow pass over the whole landscape.
static func weak(platform: String, adapter: String) -> bool:
	return DeviceProfile.weak_android_gpu(platform, adapter)

## Ground-shadow masks instead of the sun shadow in the overview, on the measured
## devices only: Galaxy Tab A7 (Adreno 610) and Moto G73 (PowerVR BXM-8-256, close
## view 42.5 -> 33.3 ms mean at twice the pixels, see work/3d-phone-large-world.md).
static func painted_ground(platform: String, adapter: String) -> bool:
	return DeviceProfile.painted_ground(platform, adapter)


## Default shared walking-animation limit for the device (A7: 16, else 32).
static func default_walk_limit(platform: String, adapter: String) -> int:
	return DeviceProfile.default_walk_limit(platform, adapter)

static func uv(style: String, at: Vector2) -> Vector2:
	# Inset each quadrant to keep neighbouring atlas tiles out of the filter.
	return Vector2(TILES[style]) * 0.5 + Vector2.ONE * 0.03125 + at.clamp(Vector2.ZERO, Vector2.ONE) * 0.4375

static func apply(node: MeshInstance3D, material: StandardMaterial3D, style := "plain", gravel_style: int = RenderOptions.DEFAULT_GRAVEL_STYLE) -> void:
	var arrays: Array = node.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var coordinates := PackedVector2Array()
	var box := node.mesh.get_aabb()
	for i in vertices.size():
		var at := Vector2.ONE * 0.5
		if style == "gravel":
			# World-space tiling keeps stones round and continuous across curves.
			coordinates.append(Vector2(vertices[i].x, vertices[i].z) * (3.0 if gravel_style == 0 else 1.8))
			continue
		elif arrays[Mesh.ARRAY_TEX_UV] != null: at = arrays[Mesh.ARRAY_TEX_UV][i]
		elif style == "roof":
			at = Vector2((vertices[i].x - box.position.x) / maxf(box.size.x, 0.001), (vertices[i].z - box.position.z) / maxf(box.size.z, 0.001))
		coordinates.append(uv(style, at))
	arrays[Mesh.ARRAY_TEX_UV] = coordinates
	var colors := PackedColorArray()
	colors.resize(vertices.size())
	colors.fill(node.material_override.albedo_color)
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	node.mesh = mesh
	node.material_override = material
	node.set_meta("surface_details", true)
