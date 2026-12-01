extends MultiMeshInstance3D
## Bounded world-space flakes. Camera motion only recycles flakes at the edge
## of the box; it never translates or rotates the flakes already inside it.
const EXTENT := Vector3(6, 4, 6)
var _seeds := PackedVector3Array()
var _points := PackedVector3Array()
var _clock := 0.0
var _material := StandardMaterial3D.new()


func configure(texture: Texture2D, seeds: PackedVector3Array, count: int) -> void:
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_material.vertex_color_use_as_albedo = true
	_material.albedo_texture = texture
	var flake := QuadMesh.new()
	flake.size = Vector2.ONE * 0.05
	flake.material = _material
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = flake
	multimesh.instance_count = count
	for i in count:
		_seeds.append(seeds[i])
		multimesh.set_instance_color(i, Color(0.97, 0.99, 1, 0.55 + seeds[i].z * 0.25))


func set_weight(weight: float) -> void:
	_material.albedo_color.a = weight
	visible = weight > 0


func advance(center: Vector3, delta: float) -> void:
	var step := clampf(delta, 0, 0.1)
	_clock += step
	var fresh := _points.is_empty()
	if fresh: _points.resize(_seeds.size())
	# Explicit bounds avoid scanning the instance transforms after each upload.
	multimesh.custom_aabb = AABB(center - EXTENT - Vector3.ONE * 0.1, EXTENT * 2 + Vector3.ONE * 0.2)
	for i in _seeds.size():
		var seed := _seeds[i]
		var point: Vector3 = center + (seed * 2 - Vector3.ONE) * EXTENT if fresh else _points[i]
		point += Vector3(0.12 + sin(_clock * 0.7 + seed.y * TAU) * 0.08, -0.7 - seed.z * 0.5, 0) * step
		for axis in 3: point[axis] = wrapf(point[axis], center[axis] - EXTENT[axis], center[axis] + EXTENT[axis])
		_points[i] = point
		var size := Vector3.ONE * (0.7 + seed.z * 0.6)
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(size), point))
