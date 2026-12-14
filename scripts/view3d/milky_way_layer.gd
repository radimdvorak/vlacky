extends Node3D
## The Milky Way band of the astronomical sky (Astronomical Sky III-A):
## one low-poly galactic band mesh textured with the derived NASA SVS 4851
## map (data/astronomy/milky_way.png), prepared to be owned and driven by
## AstronomicalSky (integration is a separate step; this layer is driven
## through update_layer() with the same JD/place/visibility the star sphere
## already resolves, plus the Moon direction for glare attenuation).
##
## Geometry: a galactic band |b| <= 55 deg (48 longitude segments x 16
## latitude bands, 1 536 triangles) in galactic-frame object directions,
## UVs from SkyMath.galactic_lb_to_svs_uv with an explicitly duplicated
## seam column at l = +/-180 deg, so no triangle interpolates UV across
## the u=0/u=1 wrap. The band covers the whole Milky Way and both
## Magellanic Clouds (LMC b = -33 deg, SMC b = -45 deg) while skipping the
## empty polar caps (fill-rate saving on the Galaxy Tab A7). The shipped
## texture is already exactly black past |b| = 48 deg; as a second
## safeguard both renderers fade the band width with a smooth
## 1 - smoothstep(46 deg, 54 deg, |b|) taper (latitude_width_taper),
## so the mesh edge at |b| = 55 deg can never draw a step.
##
## Renderer choice mirrors AstronomicalSky.pick_renderer (the requested
## "auto"/"shader"/"standard"/"off" mapped through device capability):
## the custom shader where it is safe, and everywhere else a shader-free
## StandardMaterial3D fallback over the same compressed texture with the
## horizon extinction and moon attenuation baked into vertex colours
## (throttled rebuilds, smooth delta rotation between them, live
## visibility/intensity through albedo_color). Either way it is a single
## draw call behind the stars (render_priority -1) and disappears
## completely (0 draw calls) at visibility <= 0.003.

const SkyMath := preload("res://scripts/astronomy/sky_math.gd")
## Shader path only (loaded lazily in _load_shader): the "standard" and
## "off" renderers must never touch the .gdshader resource (review P3).
const MILKY_WAY_SHADER_PATH := "res://scripts/view3d/milky_way.gdshader"
const ShadowCompatibility := preload("res://scripts/view3d/shadow_compatibility.gd")
## Derived SVS 4851 map, 2048x1024 (see tools/astronomy/build_milky_way.py
## and data/astronomy/MILKY_WAY_MANIFEST.json). VRAM-compressed import.
## Loaded lazily on first active use (_mw_texture): in classic mode or
## with the "off" renderer the texture is never loaded at all (review
## P3 — no preload at class load).
const MILKY_WAY_TEXTURE_PATH := "res://data/astronomy/milky_way.png"
## Horizon guard of the standard fallback: band triangles are clipped
## geometrically against dir_world.y >= 0.015 (~0.86 deg), so no
## emitted vertex (and no interpolated pixel) can sit below the guard
## band — even after the maximal 0.30 deg between-rebuild rotation
## every vertex stays strictly above y = 0 (review P2). Clipped-edge
## vertices carry exactly black baked colour.
const HORIZON_GUARD_Y := 0.015

## Stylization variants, applied purely through shader uniforms /
## StandardMaterial albedo tint (no texture regeneration). A is the very
## gentle band (~0.55x B), B the calm picturesque default (1.0x: a
## silver-cream glow that adds only a few dozen /255 over the dark sky,
## never a burnt-white core), C the stronger sky-watching band
## (~1.45x B, still without a hard highlight; its contrast stays below
## the old 1.12). Intensities strictly increase A < B < C.
const VARIANTS := {
	"A": {"intensity": 0.33, "contrast": 0.92, "tint": Color(0.90, 0.95, 1.06)},
	"B": {"intensity": 0.60, "contrast": 1.00, "tint": Color(1.00, 0.98, 0.94)},
	"C": {"intensity": 0.87, "contrast": 1.08, "tint": Color(1.06, 1.00, 0.90)},
}
const DEFAULT_VARIANT := "B"
## At or below this visibility the layer hides itself (0 draw calls).
const VISIBILITY_EPSILON := 0.003
## Band half-width 55 deg in radians (the Magellanic Clouds stay inside).
const BAND_MAX_LAT_RAD := 0.9599310885964652
const SEGMENTS_L := 48
const SEGMENTS_B := 16
## Standard-fallback rebuild policy, shared with AstronomicalSky: movement
## rebuilds at most once per 250 ms of real time and only after a 0.25 deg
## sidereal drift (or a 2 deg Moon move / 0.05 glare step); between rebuilds
## the mesh rotates smoothly by the Basis delta, held unrotated beyond a
## 0.30 deg drift so baked horizon colours never swing with the mesh.
const REBUILD_MIN_INTERVAL_MSEC := 250
const REBUILD_DRIFT_RAD := 0.0043633233
const MAX_DELTA_RAD := 0.0052359878
const MOON_REBUILD_RAD := 0.0349065850
const MOON_GLARE_STEP := 0.05
## Sphere radius fallbacks when no camera is available (tests, captures):
## the same cab-far scale the star sphere uses.
const DEFAULT_RADIUS := 225.0
const STANDARD_MAX_RADIUS := 180.0

var variant := DEFAULT_VARIANT
## Resolved by pick_renderer at _ready: "shader", "standard" or "off".
## Tests and capture tooling may switch it via set_renderer_kind().
var renderer_kind := "shader"
var renderer_resolved := false
## Shader/standard uniform writes actually issued (cache evidence):
## steady frames must not move this counter.
var uniform_writes := 0
## How many times the standard fallback mesh was actually rebuilt.
var standard_rebuilds := 0
var mesh_instance: MeshInstance3D
var material: ShaderMaterial
var standard_material: StandardMaterial3D
## Moon glare context, set by the owner (AstronomicalSky integration):
## world direction to the Moon and the 0..1 bright-Moon strength.
var moon_dir_world := Vector3.UP
var moon_glare := 0.0

var _visibility := 0.0
var _uniform_cache := {}
var _mat_valid := false
var _mat_vis := NAN
var _mat_variant := ""
var _mat_moon_dir := Vector3.ZERO
var _mat_moon_glare := NAN
var _sphere_center := Vector3.ZERO
var _sphere_radius := DEFAULT_RADIUS
var _shader_mesh: ArrayMesh
var _std_built := false
var _std_built_basis := Basis.IDENTITY
var _std_built_radius := 0.0
var _std_built_moon_dir := Vector3.UP
var _std_built_moon_glare := -1.0
var _std_built_variant := ""
var _std_was_visible := false
var _std_last_rebuild_msec := -1000000
## Lazily loaded Milky Way texture (null until first active use).
var _texture: Texture2D
## Lazily loaded band shader (null until the shader renderer is used:
## the "standard"/"off" paths never load the .gdshader resource).
var _shader: Shader


## Maps a renderer request plus device capability to the renderer that
## actually draws, mirroring AstronomicalSky.pick_renderer: "off" and an
## explicit "standard" always win; "auto" chooses the shader-free standard
## material where custom shaders are unsafe (PowerVR BXM-8-256) and the
## custom shader elsewhere; an explicit "shader" falls back to "standard"
## when the shader itself is unavailable.
static func pick_renderer(requested: String, shader_unsafe: bool, shader_available := true) -> String:
	match requested:
		"off":
			return "off"
		"standard":
			return "standard"
		"shader":
			return "shader" if shader_available else "standard"
		_:
			if shader_unsafe or not shader_available:
				return "standard"
			return "shader"


## Stylization parameters of the active variant (A/B/C).
func variant_params() -> Dictionary:
	return VARIANTS.get(variant, VARIANTS[DEFAULT_VARIANT])


## Selects a stylization variant ("A"/"B"/"C"; anything else falls back
## to the default B). Takes effect on the next update_layer(): in the
## shader renderer through the uniform cache (no rebuild); in the
## standard fallback through the cached albedo (intensity/tint) plus
## one mesh rebuild baking the variant contrast exponent.
func select_variant(value: String) -> void:
	var key := value.to_upper()
	variant = key if VARIANTS.has(key) else DEFAULT_VARIANT


## Moon glare context for the next updates: world direction to the Moon
## and its 0..1 bright-Moon strength (cheap per-vertex attenuation).
func set_moon_context(direction: Vector3, glare: float) -> void:
	if direction.length_squared() > 0.0:
		moon_dir_world = direction.normalized()
	moon_glare = clampf(glare, 0.0, 1.0)


## Sphere placement used off-tree or before the first camera is found
## (in-tree updates follow the camera like the star sphere).
func set_sphere(center: Vector3, radius: float) -> void:
	_sphere_center = center
	_sphere_radius = maxf(radius, 1.0)


## Horizon extinction of a world direction: strictly 0 at and below the
## horizon, smoothstep up to 1 at dir.y = 0.16 (~9 degrees). Mirrored by
## the fragment shader's smoothstep(0.0, 0.16, v_dir_world.y).
static func horizon_factor(dir_world: Vector3) -> float:
	return smoothstep(0.0, 0.16, dir_world.y)


## Moon glare attenuation of a world direction: 1 far from the Moon, down
## to 1 - 0.85 * glare at the Moon direction (pow^3 falloff). Mirrored by
## the vertex shader and baked into the standard fallback vertex colours.
static func moon_attenuation(dir_world: Vector3, moon_dir_value: Vector3, glare: float) -> float:
	var m := clampf(dir_world.normalized().dot(moon_dir_value.normalized()), 0.0, 1.0)
	return 1.0 - clampf(glare, 0.0, 1.0) * pow(m, 3.0) * 0.85


## Galactic latitude (degrees) of an object-space band direction: the
## band grid stores sin(b) in the direction z component.
static func galactic_latitude_deg(dir_object: Vector3) -> float:
	return rad_to_deg(asin(clampf(dir_object.normalized().z, -1.0, 1.0)))


## Band-width safeguard taper: 1 up to |b| = 46 deg, smoothstep down to
## exactly 0 at |b| = 54 deg (the mesh edge sits at 55 deg). Mirrored by
## milky_way.gdshader and baked into the standard fallback vertex
## colours, so neither renderer can draw a step at the band edge even
## if a future texture revision were brighter off-plane. The shipped
## texture is already strict black past 48 deg (build_milky_way.py).
static func latitude_width_taper(b_deg: float) -> float:
	return 1.0 - smoothstep(46.0, 54.0, absf(b_deg))


## The galactic band grid in object space: (SEGMENTS_L + 1) x
## (SEGMENTS_B + 1) vertices. Longitude runs l = -PI..+PI with a duplicated
## seam column (both ends are the same direction, u = 1 and u = 0), so UVs
## never interpolate across the wrap; latitude runs b = -55..+55 deg.
## Directions are galactic-frame unit vectors (the node Basis carries them
## to the world); UVs come from SkyMath.galactic_lb_to_svs_uv.
static func _band_arrays() -> Dictionary:
	var columns := SEGMENTS_L + 1
	var rows := SEGMENTS_B + 1
	var dirs := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	dirs.resize(columns * rows)
	uvs.resize(columns * rows)
	for j in rows:
		var b := -BAND_MAX_LAT_RAD + 2.0 * BAND_MAX_LAT_RAD * float(j) / float(SEGMENTS_B)
		var cos_b := cos(b)
		var sin_b := sin(b)
		for i in columns:
			var l := -PI + TAU * float(i) / float(SEGMENTS_L)
			var at := j * columns + i
			dirs[at] = Vector3(cos_b * cos(l), cos_b * sin(l), sin_b)
			var uv := SkyMath.galactic_lb_to_svs_uv(l, b)
			if i == 0:
				# fposmod wraps l=-PI to u=0; the duplicated seam column
				# must sit at u=1 so the first segment interpolates
				# 1 -> 0.979... instead of across the whole texture.
				uv.x = 1.0
			uvs[at] = uv
	for j in SEGMENTS_B:
		for i in SEGMENTS_L:
			var a := j * columns + i
			var b2 := a + 1
			var c := a + columns
			var d := c + 1
			indices.append_array(PackedInt32Array([a, b2, d, a, d, c]))
	return {"dirs": dirs, "uvs": uvs, "indices": indices}


## Shader-path mesh: galactic object directions on the unit sphere; the
## node transform (galactic Basis scaled by the sphere radius) places it.
func build_shader_mesh() -> ArrayMesh:
	var band := _band_arrays()
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = band["dirs"]
	arrays[Mesh.ARRAY_TEX_UV] = band["uvs"]
	arrays[Mesh.ARRAY_INDEX] = band["indices"]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Shader-free fallback mesh for one instant: band triangles in world
## directions on a sphere of `radius`, geometrically clipped against
## the horizon guard plane dir_world.y >= HORIZON_GUARD_Y, with the
## horizon extinction and moon attenuation baked into vertex colours
## (shared formulas: horizon_factor / moon_attenuation; clipped-edge
## vertices are exactly black, so no lit colour interpolates across
## the guard). Triangles are emitted non-indexed (triangle fans of the
## clipped polygons). The variant contrast is baked as an exponent on
## the extinction/moon factor (A 0.92 lifts mid-tones, C 1.12 deepens
## them; f = 0 and f = 1 are fixed points), so in the standard
## renderer a variant switch rebuilds this mesh once; live visibility
## and the intensity/tint still ride on the material albedo_color, so
## a twilight fade never rebuilds it. One surface, one draw.
func build_standard_mesh(world_basis: Basis, radius: float, moon_dir_value: Vector3, moon_glare_value: float, contrast := 1.0) -> ArrayMesh:
	var band := _band_arrays()
	var dirs: PackedVector3Array = band["dirs"]
	var band_uvs: PackedVector2Array = band["uvs"]
	var band_indices: PackedInt32Array = band["indices"]
	var guard_y := HORIZON_GUARD_Y * radius
	var exponent := clampf(contrast, 0.05, 4.0)
	# Per-band-vertex baked data (recomputed per build; builds are
	# throttled, the grid is only 833 vertices).
	var positions := PackedVector3Array()
	var baked := PackedColorArray()
	positions.resize(dirs.size())
	baked.resize(dirs.size())
	for i in dirs.size():
		var dir_world: Vector3 = world_basis * dirs[i]
		var f: float = horizon_factor(dir_world.normalized()) * moon_attenuation(dir_world, moon_dir_value, moon_glare_value) * latitude_width_taper(galactic_latitude_deg(dirs[i]))
		positions[i] = dir_world * radius
		var fc := pow(clampf(f, 0.0, 1.0), exponent)
		baked[i] = Color(fc, fc, fc, 1.0)
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var emitted := 0
	for t in range(0, band_indices.size(), 3):
		# Sutherland-Hodgman clip of this triangle against y >= guard.
		var poly_pos: Array[Vector3] = []
		var poly_col: Array[Color] = []
		var poly_uv: Array[Vector2] = []
		for corner in 3:
			var at: int = band_indices[t + corner]
			poly_pos.append(positions[at])
			poly_col.append(baked[at])
			poly_uv.append(band_uvs[at])
		var clipped_pos: Array[Vector3] = []
		var clipped_col: Array[Color] = []
		var clipped_uv: Array[Vector2] = []
		for corner in poly_pos.size():
			var cur_pos: Vector3 = poly_pos[corner]
			var cur_col: Color = poly_col[corner]
			var cur_uv: Vector2 = poly_uv[corner]
			var prev_pos: Vector3 = poly_pos[(corner + poly_pos.size() - 1) % poly_pos.size()]
			var prev_col: Color = poly_col[(corner + poly_pos.size() - 1) % poly_col.size()]
			var prev_uv: Vector2 = poly_uv[(corner + poly_pos.size() - 1) % poly_uv.size()]
			var cur_in := cur_pos.y >= guard_y
			var prev_in := prev_pos.y >= guard_y
			if cur_in != prev_in:
				var span := cur_pos.y - prev_pos.y
				var s := clampf((guard_y - prev_pos.y) / span, 0.0, 1.0) if absf(span) > 1e-12 else 0.0
				var hit_pos: Vector3 = prev_pos.lerp(cur_pos, s)
				hit_pos.y = guard_y
				var hit_uv: Vector2 = prev_uv.lerp(cur_uv, s)
				clipped_pos.append(hit_pos)
				clipped_col.append(Color(0, 0, 0, 1))
				clipped_uv.append(hit_uv)
			if cur_in:
				clipped_pos.append(cur_pos)
				clipped_col.append(cur_col)
				clipped_uv.append(cur_uv)
		if clipped_pos.size() < 3:
			continue
		for corner in range(1, clipped_pos.size() - 1):
			for at in [0, corner, corner + 1]:
				vertices.append(clipped_pos[at])
				colors.append(clipped_col[at])
				uvs.append(clipped_uv[at])
				indices.append(emitted)
				emitted += 1
	if emitted == 0:
		return ArrayMesh.new()
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _ready() -> void:
	# Respect a kind preset (and marked resolved) by the owning sky
	# before add_child: a forced "standard"/"off" must never create
	# the ShaderMaterial on the way into the tree (review P3).
	if not renderer_resolved:
		# Availability probe without a preload: an explicit "standard"/
		# "off" request (and auto on a shader-unsafe device) resolves
		# without ever loading the .gdshader resource (review P3);
		# only a path that can actually pick the shader loads it here
		# (cached in _shader for _ensure_shader).
		var requested := _requested_renderer()
		var shader_unsafe := ShadowCompatibility.detect()
		var shader_available := true
		if requested == "auto" and shader_unsafe:
			shader_available = false
		elif requested != "standard" and requested != "off":
			shader_available = _load_shader() != null
		renderer_kind = pick_renderer(requested, shader_unsafe, shader_available)
		renderer_resolved = true
	_ensure_nodes()
	if renderer_kind == "shader":
		_ensure_shader()
	elif renderer_kind == "standard":
		_ensure_standard()
	_apply_renderer_to_instance()
	visible = false
	if mesh_instance != null:
		mesh_instance.visible = false


## The requested renderer: the owning view's RenderOptions request,
## defaulting to "auto" (mirrors AstronomicalSky._requested_renderer).
func _requested_renderer() -> String:
	var parent_node := get_parent()
	if parent_node != null:
		var opts = parent_node.get("options")
		if opts != null:
			var requested = opts.get("sky_renderer_request")
			if requested is String and not requested.is_empty():
				return requested
	return "auto"


## Creates the mesh instance on first use (also off-tree, for tests).
func _ensure_nodes() -> void:
	if mesh_instance != null:
		return
	mesh_instance = MeshInstance3D.new()
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh_instance.extra_cull_margin = 16384.0
	mesh_instance.ignore_occlusion_culling = true
	add_child(mesh_instance)


## The Milky Way texture, loaded lazily on first active use (never
## in classic mode or with the "off" renderer — review P3).
func _mw_texture() -> Texture2D:
	if _texture == null:
		_texture = load(MILKY_WAY_TEXTURE_PATH) as Texture2D
	return _texture


## The band shader, loaded lazily on first shader use (never for the
## "standard"/"off" renderers — review P3).
func _load_shader() -> Shader:
	if _shader == null:
		_shader = load(MILKY_WAY_SHADER_PATH) as Shader
	return _shader


## Creates the shader material and mesh on first use.
func _ensure_shader() -> void:
	if material == null:
		material = ShaderMaterial.new()
		material.shader = _load_shader()
		material.render_priority = -1
		material.set_shader_parameter("mw_texture", _mw_texture())
	if _shader_mesh == null:
		_shader_mesh = build_shader_mesh()


## Creates the shader-free fallback material on first use.
func _ensure_standard() -> void:
	if standard_material == null:
		standard_material = _make_standard_material()


## Shader-free fallback material: unshaded additive over the same
## compressed Milky Way texture, vertex colours carrying the baked
## extinction/moon factor, drawn behind the stars.
func _make_standard_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = false
	mat.albedo_texture = _mw_texture()
	mat.texture_repeat = true
	mat.render_priority = -1
	mat.albedo_color = Color(1, 1, 1, 1)
	return mat


## Points the mesh instance at the active renderer's material/mesh.
func _apply_renderer_to_instance() -> void:
	if mesh_instance == null:
		return
	if renderer_kind == "shader":
		_ensure_shader()
		mesh_instance.material_override = material
		mesh_instance.mesh = _shader_mesh
	elif renderer_kind == "standard":
		_ensure_standard()
		mesh_instance.material_override = standard_material
		# The standard mesh is owned by _refresh_standard (built once,
		# kept between throttled rebuilds): never null it here, or the
		# band would vanish on every steady frame after the build.
		# set_renderer_kind clears it on an explicit switch instead.


## Runtime switch (capture comparisons, tests): swaps material and mesh
## between the shader band and the standard fallback. The standard mesh
## rebuilds on the next update_layer().
func set_renderer_kind(kind: String) -> void:
	renderer_kind = kind if kind in ["shader", "standard", "off"] else "shader"
	renderer_resolved = true
	_mat_valid = false
	_std_built = false
	_std_was_visible = false
	_apply_renderer_to_instance()
	if renderer_kind == "standard" and mesh_instance != null:
		# Clean slate for the fallback rebuild on the next update (the
		# old shader mesh must not show through with the new material).
		mesh_instance.mesh = null


## Whether the band is actually drawn right now: active renderer, built
## mesh and a visibility above the epsilon (at or below it the layer is
## hidden and issues 0 draw calls).
func is_layer_visible() -> bool:
	return visible and mesh_instance != null and mesh_instance.visible \
		and renderer_kind != "off" and _visibility > VISIBILITY_EPSILON


## One frame of the band: place it for the instant/place (the same JD and
## latitude/longitude the star sphere uses) and fade it to `visibility`
## (0..1, already weather-attenuated by the caller). `snap` (tests,
## captures, time jumps) forces a standard-fallback rebuild at the new
## instant instead of waiting out the throttle. The Moon glare context
## comes from set_moon_context(); the stylization variant from `variant`.
func update_layer(jd_utc: float, latitude_deg: float, longitude_deg: float, visibility: float, snap := false) -> void:
	_visibility = clampf(visibility, 0.0, 1.0)
	_ensure_nodes()
	if renderer_kind == "off":
		visible = false
		if mesh_instance != null:
			mesh_instance.visible = false
		return
	var basis := SkyMath.galactic_to_world_basis(jd_utc, latitude_deg, longitude_deg, true)
	var center := _sphere_center
	var radius := _sphere_radius
	if is_inside_tree():
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			center = cam.global_position
			radius = cam.far * 0.9
	if renderer_kind == "standard":
		_refresh_standard(basis, center, radius, snap)
		return
	_ensure_shader()
	_apply_renderer_to_instance()
	transform = Transform3D(basis.scaled(Vector3.ONE * radius), center)
	var target_visible := _visibility > VISIBILITY_EPSILON and _shader_mesh != null
	visible = target_visible
	mesh_instance.visible = target_visible
	if _shader_mesh == null:
		return
	# Uniforms only when an input changed (the per-material cache in
	# _write_uniform then still guards the real writes): camera-only
	# movement re-places the transform above but writes nothing.
	if not _mat_valid or _mat_vis != _visibility or _mat_variant != variant \
			or _mat_moon_dir != moon_dir_world or _mat_moon_glare != moon_glare:
		var params := variant_params()
		var tint: Color = params["tint"]
		_write_uniform(material, "visibility", _visibility)
		_write_uniform(material, "intensity", float(params["intensity"]))
		_write_uniform(material, "contrast", float(params["contrast"]))
		_write_uniform(material, "tint", Vector3(tint.r, tint.g, tint.b))
		_write_uniform(material, "moon_dir_world", moon_dir_world)
		_write_uniform(material, "moon_glare", moon_glare)
		_mat_vis = _visibility
		_mat_variant = variant
		_mat_moon_dir = moon_dir_world
		_mat_moon_glare = moon_glare
		_mat_valid = true


## The standard-fallback frame, following AstronomicalSky._refresh_standard:
## the merged band mesh carries world directions of the build instant with
## baked extinction/moon colours; between rebuilds the instance rotates by
## `basis * _std_built_basis.inverse()` (held unrotated beyond a 0.30 deg
## drift until the next throttled rebuild). Movement rebuilds are throttled
## to one per 250 ms of real time and need a 0.25 deg sidereal drift (or a
## 2 deg Moon move / 0.05 glare step); snap, radius change, a variant
## switch (its contrast is baked into the vertex colours) and the
## hidden <-> visible crossing rebuild at once. The twilight fade and
## the variant intensity/tint ride on the material albedo_color every
## frame (cached writes).
func _refresh_standard(basis: Basis, center: Vector3, far_radius: float, snap := false) -> void:
	_ensure_standard()
	_apply_renderer_to_instance()
	transform = Transform3D.IDENTITY
	var radius: float = minf(STANDARD_MAX_RADIUS, far_radius)
	var target_visible := _visibility > VISIBILITY_EPSILON
	var now := Time.get_ticks_msec()
	var hard := snap or not _std_built or absf(radius - _std_built_radius) > 0.5 \
		or target_visible != _std_was_visible or variant != _std_built_variant
	var movement_due := false
	if _std_built:
		var drift := _rotation_angle(basis * _std_built_basis.inverse())
		var moon_move := moon_dir_world.normalized().angle_to(_std_built_moon_dir.normalized())
		movement_due = now - _std_last_rebuild_msec >= REBUILD_MIN_INTERVAL_MSEC \
			and (drift >= REBUILD_DRIFT_RAD or moon_move >= MOON_REBUILD_RAD
				or absf(moon_glare - _std_built_moon_glare) >= MOON_GLARE_STEP)
	if hard or movement_due:
		var built_params := variant_params()
		mesh_instance.mesh = build_standard_mesh(basis, radius, moon_dir_world, moon_glare, float(built_params["contrast"]))
		standard_rebuilds += 1
		_std_last_rebuild_msec = now
		_std_built = true
		_std_built_basis = basis
		_std_built_radius = radius
		_std_built_moon_dir = moon_dir_world
		_std_built_moon_glare = moon_glare
		_std_built_variant = variant
	_std_was_visible = target_visible
	if _std_built and _rotation_angle(basis * _std_built_basis.inverse()) <= MAX_DELTA_RAD:
		mesh_instance.transform = Transform3D(basis * _std_built_basis.inverse(), center)
	else:
		mesh_instance.transform = Transform3D(Basis.IDENTITY, center)
	var params := variant_params()
	var tint: Color = params["tint"]
	var k := float(params["intensity"]) * _visibility
	_write_uniform(standard_material, "albedo_color", Color(tint.r * k, tint.g * k, tint.b * k, 1.0))
	var shown := target_visible and _std_built and mesh_instance.mesh != null
	visible = shown
	mesh_instance.visible = shown


## Rotation angle (radians, 0..PI) of an orthonormal Basis, via its
## quaternion (Godot 4.7 Basis has no get_rotation_angle()).
static func _rotation_angle(b: Basis) -> float:
	var q := b.get_rotation_quaternion()
	return 2.0 * acos(clampf(absf(q.w), 0.0, 1.0))


## Writes one shader parameter (or the StandardMaterial albedo_color)
## only when the value changed since the last write to this material;
## `uniform_writes` counts real writes.
func _write_uniform(mat: Material, key: String, value: Variant) -> void:
	var mat_id := mat.get_instance_id()
	var by_mat = _uniform_cache.get(mat_id)
	if by_mat == null:
		by_mat = {}
		_uniform_cache[mat_id] = by_mat
	if by_mat.has(key) and by_mat[key] == value:
		return
	by_mat[key] = value
	uniform_writes += 1
	if mat is ShaderMaterial:
		(mat as ShaderMaterial).set_shader_parameter(key, value)
	elif mat is StandardMaterial3D and key == "albedo_color":
		(mat as StandardMaterial3D).albedo_color = value
