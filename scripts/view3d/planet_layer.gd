extends Node3D
## The planet points of the astronomical sky (Etapa III-C): one merged
## ArrayMesh of camera-facing billboard quads for the five naked-eye
## planets (Mercury..Saturn; Uranus and Neptune stay off unless
## `include_outer` is set), driven by AstronomicalSky through
## update_planets(). One draw call in both renderers, no node per planet
## and no per-frame allocation in the steady state.
##
## Ephemerides: Planets.all_planets() is sampled at most once per ~60 s
## of game time and at most ~4x per real second under fast clocks
## (immediately on snap, a time jump or a place change). Between samples
## the five stored equatorial directions of date rotate every frame by
## SkyMath.celestial_to_world_basis(lst, lat) -- the exact sidereal
## rotation the stars use, for ~0.001 ms of work.
##
## Occlusion, in order: one geometric altitude convention everywhere
## (the direction the geometry is built from; the refracted apparent
## altitude is only reported) — a planet whose centre does not clear
## the horizon by its whole quad corner radius plus the maximal
## 0.30 deg between-rebuild rotation is hidden, with the smooth
## extinction of SkyVisibility.object_visibility above the gate;
## behind the Moon disc (separation under the styled
## moon_angular_radius) or inside the Sun glare gate (separation under
## max(1.5 sun radii, 3 deg)) it is suppressed explicitly — in BOTH
## renderers the suppressed planet gets no quad at all, so it cannot
## even halo across the occluding disc while a sibling planet stays
## drawn (the shader mesh rebuilds on the visible-planet bitmask,
## the standard mesh on the quantized visibility key); terrain,
## buildings and the cab occlude it by
## natural depth -- the sphere sits at radius * 0.992 with render
## priority 1, behind the Sun/Moon discs (2) and ahead of the stars (0)
## and the Milky Way (-1). At zero visible planets the layer hides
## itself completely: 0 draw calls, 0 uniform writes.
##
## The shader-free fallback (renderer_kind == "standard") mirrors the
## star fallback: tangent quads in world directions of the build instant
## over a 16x16 core+halo dot texture, throttled rebuilds (250 ms real
## time), smooth `basis * built_basis.inverse()` rotation between them
## held unrotated beyond a 0.30 deg drift, and the twilight fade riding
## on the material albedo alpha. Planets never shimmer in either
## renderer (there is no time term anywhere).
##
## Brightness/size curves are shared with planets.gdshader constant for
## constant: the baked curve planet_brightness() compresses the true
## visual magnitude perceptually (Venus -4.5..-3.8 outshines Jupiter
## -2.9..-1.6, which outshines Sirius at -1.46, which outshines
## Mars/Saturn/Mercury at their current vmag), divided by the
## SkyVisibility planet magnitude factor so the shader/fallback alpha
## (which re-applies that factor) does not double-count it; the layer
## writes brightness_scale = style brightness * BRIGHTNESS_GAIN, which
## puts a hypothetical mag -1.46 planet at Sirius's peak.

const SkyMath := preload("res://scripts/astronomy/sky_math.gd")
const Planets := preload("res://scripts/astronomy/planets.gd")
const SkyVisibility := preload("res://scripts/astronomy/sky_visibility.gd")
const SunMoon := preload("res://scripts/astronomy/sun_moon.gd")
## Shader path only (loaded lazily in _load_shader): the "standard" and
## "off" renderers must never touch the .gdshader resource (review P3).
const PLANETS_SHADER_PATH := "res://scripts/view3d/planets.gdshader"
const ShadowCompatibility := preload("res://scripts/view3d/shadow_compatibility.gd")

## Ephemeris sample spacing in game time (JD) and the real-time throttle
## under fast clocks, mirroring the Sun/Moon bracket policy.
const SAMPLE_INTERVAL_JD := 60.0 / 86400.0
const SAMPLE_MIN_INTERVAL_MSEC := 250
## A JD discontinuity beyond this many game seconds counts as a time
## jump and resamples at once even inside the throttle window.
const SAMPLE_JUMP_JD := 3600.0 / 86400.0
## The planet sphere sits just inside the star sphere and outside the
## Sun/Moon discs (0.98/0.985), so depth puts it between them.
const SPHERE_RADIUS_FACTOR := 0.992
const STANDARD_MAX_RADIUS := 180.0
## Per-object alpha at or below this counts as hidden (0 draw calls when
## every planet is under it).
const ALPHA_EPSILON := 0.01
## Style-brightness multiplier written to the shader/material (see the
## header: it lands a mag -1.46 planet on Sirius's peak).
const BRIGHTNESS_GAIN := 2.9
## Bake scale keeping byte-normalized vertex colours inside 0..1 (the
## same trick as the star mesh builder).
const BAKE_FACTOR := 0.45
## Standard-fallback rebuild policy, shared with AstronomicalSky.
const REBUILD_MIN_INTERVAL_MSEC := 250
const MAX_DELTA_RAD := 0.0052359878
const DEFAULT_RADIUS := 225.0

## Resolved by pick_renderer at _ready: "shader", "standard" or "off".
## Tests and the owning sky may switch it via set_renderer_kind().
var renderer_kind := "shader"
var renderer_resolved := false
## Shader/standard uniform writes actually issued (cache evidence):
## steady frames must not move this counter.
var uniform_writes := 0
## How many times the standard fallback mesh was actually rebuilt.
var standard_rebuilds := 0
## How many Planets.all_planets() batches were evaluated (throttle
## evidence: steady frames must not move this counter).
var planet_samples := 0
var mesh_instance: MeshInstance3D
var material: ShaderMaterial
var standard_material: StandardMaterial3D
## Lazily loaded planet shader (null until the shader renderer is
## used: the "standard"/"off" paths never load the .gdshader).
var _shader: Shader
## Star style inputs written by the owning sky before each update
## (STYLE_PARAMS brightness/size of the active preset).
var style_brightness := 2.7
var style_size := 1.0
## Uranus and Neptune stay off by default (include_outer = false).
var include_outer := false

var _uniform_cache := {}
var _mat_valid := false
var _mat_env := NAN
var _mat_limit := NAN
var _mat_brightness := NAN
var _mat_size := NAN
var _mat_sun_dir := Vector3.ZERO
var _mat_moon_dir := Vector3.ZERO
var _mat_moon_alt := NAN
var _mat_moon_k := NAN
var _sphere_center := Vector3.ZERO
var _sphere_radius := DEFAULT_RADIUS
var _shader_mesh: ArrayMesh
var _sampled: Array = []
var _sample_jd := NAN
var _sample_lat := NAN
var _sample_lon := NAN
var _sample_generation := 0
var _built_generation := -1
## Sample generation the preallocated _live entries were built for;
## steady frames update those dictionaries in place (0 allocations).
var _live_generation := -1
## Visible-planet bitmasks/quantized keys of the built meshes: an
## individual planet appearing/disappearing (Moon/Sun occlusion)
## rebuilds even while another planet stays visible (review P2/P3).
var _shader_built_mask := -1
var _std_built_mask := -1
var _std_built_vis_key := 0
var _last_sample_msec := -1000000
## Live evaluated planets of the last update (duplicated state dicts with
## current dir/alt/az, `visibility` alpha and `visible` flag).
var _live: Array = []
var _visible_count := 0
var _std_built := false
var _std_built_basis := Basis.IDENTITY
var _std_built_radius := 0.0
var _std_built_env := -1.0
var _std_built_limit := NAN
var _std_built_brightness := NAN
var _std_built_size := NAN
var _std_built_generation := -1
var _std_was_visible := false
var _std_last_rebuild_msec := -1000000


## Maps a renderer request plus device capability to the renderer that
## actually draws, mirroring AstronomicalSky.pick_renderer.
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


## SkyVisibility's planet magnitude factor, mirrored so the baked
## brightness curve can divide it back out (the tests pin the mirror
## against object_visibility at neutral geometry).
static func planet_mag_factor(vmag: float) -> float:
	var t := clampf((vmag + 5.0) / 12.0, 0.0, 1.0)
	t = t * t * (3.0 - 2.0 * t)
	return 1.0 - 0.95 * t


## Perceptual brightness baked into vertex colours: the star curve
## extended past Sirius without saturating (Venus at -4.2 lands near
## 2.15 before the bake scale), compensated by planet_mag_factor.
static func planet_brightness(vmag: float) -> float:
	return clampf(pow(10.0, -0.12 * (vmag + 1.46)), 0.22, 2.2) / planet_mag_factor(vmag)


## Angular radius of a planet quad in radians (shared with
## planets.gdshader): Venus/Jupiter cap at 0.014, the fainter planets
## stay near bright-star sizes, floored at 0.0032.
static func planet_size_rad(vmag: float, size_scale: float) -> float:
	return clampf(0.0078 * pow(10.0, -0.09 * (vmag - 1.0)), 0.0032, 0.014) * size_scale


## Relative peak contribution of one planet point before the shared
## style/gain uniforms: tint luminance * baked brightness * the
## magnitude factor the alpha re-applies. Monotonic in vmag for a fixed
## tint, so Venus > Jupiter > a Sirius-brightness planet > the rest.
static func effective_peak(vmag: float, tint: Color) -> float:
	var lum := tint.r * 0.2126 + tint.g * 0.7152 + tint.b * 0.0722
	return lum * planet_brightness(vmag) * planet_mag_factor(vmag)


## Smooth magnitude-limit fade (the star shader's curve): 1 well inside
## the limit, 0 past it.
static func mag_limit_fade(vmag: float, mag_limit: float) -> float:
	return 1.0 - smoothstep(mag_limit - 0.25, mag_limit + 0.45, vmag)


## Per-object alpha used by the fallback baker: the shared
## SkyVisibility.object_visibility (environment twilight/weather,
## magnitude factor, horizon extinction, solar glare, lunar proximity)
## times the smooth planet magnitude-limit fade. The shader mirrors
## this term for term.
static func object_alpha(vmag: float, alt_deg_value: float, sun_sep_deg: float,
		moon_sep_deg: float, env_vis: float, mag_limit: float,
		moon_alt_deg_value: float, moon_k_value: float) -> float:
	var base := SkyVisibility.object_visibility(vmag, alt_deg_value, sun_sep_deg,
		moon_sep_deg, env_vis, true, moon_alt_deg_value, moon_k_value)
	return clampf(base * mag_limit_fade(vmag, mag_limit), 0.0, 1.0)


## The core+halo dot profile shared by the fallback texture and
## planets.gdshader's fragment glow (d is the quad-corner distance).
static func dot_profile(d: float) -> float:
	var core := 1.0 - smoothstep(0.0, 0.30, d)
	var halo := pow(clampf(1.0 - d, 0.0, 1.0), 2.2)
	return clampf(core * 0.62 + halo * 0.38, 0.0, 1.0)


## Sphere placement used off-tree or before the first camera is found
## (in-tree updates follow the camera like the star sphere).
func set_sphere(center: Vector3, radius: float) -> void:
	_sphere_center = center
	_sphere_radius = maxf(radius, 1.0)


func _ready() -> void:
	# Respect a kind preset (and marked resolved) by the owning sky
	# before add_child: a forced "standard"/"off" must never create
	# the ShaderMaterial on the way into the tree (review P3).
	if not renderer_resolved:
		# Auto resolution without a preload: on a shader-unsafe device
		# this resolves to "standard" without ever loading the
		# .gdshader resource (review P3); only the safe-auto path that
		# can actually pick the shader loads it (cached in _shader).
		# A kind preset by the owning sky (resolved standard/off) never
		# reaches this probe at all.
		var shader_unsafe := ShadowCompatibility.detect()
		var shader_available := false
		if not shader_unsafe:
			shader_available = _load_shader() != null
		renderer_kind = pick_renderer("auto", shader_unsafe, shader_available)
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


## Creates the mesh instance on first use (also off-tree, for tests).
func _ensure_nodes() -> void:
	if mesh_instance != null:
		return
	mesh_instance = MeshInstance3D.new()
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh_instance.extra_cull_margin = 16384.0
	mesh_instance.ignore_occlusion_culling = true
	add_child(mesh_instance)


## The planet shader, loaded lazily on first shader use (never for
## the "standard"/"off" renderers — review P3).
func _load_shader() -> Shader:
	if _shader == null:
		_shader = load(PLANETS_SHADER_PATH) as Shader
	return _shader


## Creates the shader material on first use (the mesh itself is built
## per ephemeris sample, see _build_shader_mesh).
func _ensure_shader() -> void:
	if material == null:
		material = ShaderMaterial.new()
		material.shader = _load_shader()
		material.render_priority = 1


## Creates the shader-free fallback material on first use.
func _ensure_standard() -> void:
	if standard_material == null:
		standard_material = _make_standard_material()


## Shader-free fallback material: unshaded additive vertex colours over
## the 16x16 core+halo dot, depth testing on with depth writing off,
## render priority 1 (behind the Sun/Moon discs, ahead of the stars).
func _make_standard_material() -> StandardMaterial3D:
	var image := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			var uv := Vector2((float(x) + 0.5) / 16.0 * 2.0 - 1.0, (float(y) + 0.5) / 16.0 * 2.0 - 1.0)
			image.set_pixel(x, y, Color(1, 1, 1, dot_profile(uv.length())))
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_texture = ImageTexture.create_from_image(image)
	mat.render_priority = 1
	mat.albedo_color = Color(style_brightness * BRIGHTNESS_GAIN, style_brightness * BRIGHTNESS_GAIN, style_brightness * BRIGHTNESS_GAIN, 1.0)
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
		# layer would vanish on every steady frame after the build.


## Runtime switch (the owning sky syncs it, tests drive it): swaps
## material and mesh between the shader points and the standard
## fallback. The standard mesh rebuilds on the next update_planets().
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
	if renderer_kind == "off":
		visible = false
		if mesh_instance != null:
			mesh_instance.visible = false


## Hides the layer completely (0 draw calls) without sampling and
## clears the live state, so live_planets()/visible_sky_objects()
## can never report stale planets after a hide (review P2). The clear
## is guarded: assigning a fresh [] every hidden frame would allocate
## a new array per frame for zero benefit (review 2 P3) — clear()
## mutates the existing array in place, and an already-empty one
## needs not even that.
func hide_layer() -> void:
	if not _live.is_empty():
		_live.clear()
	_visible_count = 0
	visible = false
	if mesh_instance != null:
		mesh_instance.visible = false


## Number of planets visible at the last update_planets() evaluation.
func visible_planet_count() -> int:
	return _visible_count


## Currently visible planets as full state dictionaries (the sampled
## planet_state augmented with the live rotated dir/alt/az, the
## per-object `visibility` alpha and `visible = true`). For the
## planetarium stage (IV), diagnostics and captures.
func live_planets() -> Array:
	var out: Array = []
	for entry in _live:
		if bool(entry.get("visible", false)):
			out.append((entry as Dictionary).duplicate())
	return out


## Bitmask of the currently visible planets over _live order.
static func _visible_mask(live: Array) -> int:
	var mask := 0
	for i in live.size():
		if bool((live[i] as Dictionary).get("visible", false)):
			mask |= 1 << i
	return mask


## Quantized visibility key over every live planet: the visible
## bitmask plus each per-planet alpha quantized to 1/16 steps. Any
## individual planet appearing, disappearing (occlusion) or crossing
## an alpha step changes the key, so mesh rebuilds never miss a
## single-planet change while another planet stays visible.
static func _visibility_key(live: Array) -> int:
	var key := _visible_mask(live)
	for i in live.size():
		var alpha := clampf(float((live[i] as Dictionary).get("visibility", 0.0)), 0.0, 1.0)
		var q := clampi(int(round(alpha * 16.0)), 0, 16)
		key |= q << (8 + i * 5)
	return key


## Shader-path mesh for the current sample: equatorial directions of
## date on the unit sphere, quad corners in UV, tint * baked brightness
## in COLOR.rgb and the encoded vmag in COLOR.a. Only planets the CPU
## evaluation marked visible get a quad — the per-planet occlusion
## mask is enforced by geometry, so a planet behind the Moon disc or
## in the Sun glare contributes strictly nothing (not even halo) even
## though another planet keeps the layer drawn (review P2). One
## surface, one draw.
func _build_shader_mesh() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	const CORNERS := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	var quad := 0
	for i in _sampled.size():
		if i < _live.size() and not bool((_live[i] as Dictionary).get("visible", false)):
			continue
		var planet: Dictionary = _sampled[i]
		var tint: Color = planet["color_rgb"]
		var vmag := float(planet["vmag"])
		var color := tint * planet_brightness(vmag) * BAKE_FACTOR
		color.a = clampf((vmag + 5.0) / 8.0, 0.0, 1.0)
		var dir: Vector3 = planet["eq_dir_date"]
		for corner_index in 4:
			vertices.append(dir)
			colors.append(color)
			uvs.append(CORNERS[corner_index])
		var base := quad * 4
		indices.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
		quad += 1
	if quad == 0:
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


## Standard-fallback mesh for the build instant: tangent quads at the
## live world directions (visible planets only), object alpha baked
## into vertex alpha. One surface, one draw call.
func _build_standard_mesh(radius: float) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	const CORNERS := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	var quad := 0
	for entry in _live:
		if not bool(entry.get("visible", false)):
			continue
		var planet: Dictionary = entry
		var dir: Vector3 = planet["dir"]
		var tint: Color = planet["color_rgb"]
		var vmag := float(planet["vmag"])
		var color := tint * planet_brightness(vmag) * BAKE_FACTOR
		color.a = float(planet["visibility"])
		var size_world: float = planet_size_rad(vmag, style_size) * radius
		var center: Vector3 = dir * radius
		var ref := Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT
		var tangent := dir.cross(ref).normalized()
		var bitangent := dir.cross(tangent).normalized()
		# Horizon belt check (the update_planets gate already clears
		# the whole quad + the 0.30 deg rotation): never emit a quad
		# with a corner at/below y = 0 in build space.
		var corners_ok := true
		for corner_index in 4:
			var corner: Vector2 = CORNERS[corner_index]
			var corner_pos: Vector3 = center + (tangent * corner.x + bitangent * corner.y) * size_world
			if corner_pos.y <= 0.0:
				corners_ok = false
				break
		if not corners_ok:
			continue
		for corner_index in 4:
			var corner: Vector2 = CORNERS[corner_index]
			vertices.append(center + (tangent * corner.x + bitangent * corner.y) * size_world)
			colors.append(color)
			uvs.append((corner + Vector2.ONE) * 0.5)
		var base := quad * 4
		indices.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
		quad += 1
	if quad == 0:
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


## Evaluates one ephemeris sample (throttled, see the header) and places
## the planet points for this instant. `env_vis`/`mag_limit` are the
## SkyVisibility planet values; `sun_radius_rad`/`moon_radius_rad` are
## the styled apparent semidiameters of the discs. `snap` (tests,
## captures, time jumps) resamples at once.
func update_planets(jd_utc: float, lat_deg: float, lon_deg: float, env_vis: float, mag_limit: float,
		sun_dir: Vector3, moon_dir: Vector3, moon_alt_deg_value: float, moon_k_value: float,
		sun_radius_rad: float, moon_radius_rad: float, snap := false) -> void:
	_ensure_nodes()
	if renderer_kind == "off" or env_vis <= 0.0 or mag_limit <= -20.0:
		# hide_layer clears the live state in place (guarded clear, no
		# fresh array per hidden frame — review 2 P3).
		hide_layer()
		return
	var lat := clampf(lat_deg, -90.0, 90.0)
	var now := Time.get_ticks_msec()
	var jump := snap or _sampled.is_empty() or not is_finite(_sample_jd) \
		or jd_utc < _sample_jd or absf(jd_utc - _sample_jd) > SAMPLE_JUMP_JD \
		or absf(lat - _sample_lat) > 1e-9 or absf(lon_deg - _sample_lon) > 1e-9
	var stale := _sampled.is_empty() or absf(jd_utc - _sample_jd) >= SAMPLE_INTERVAL_JD
	var due := now - _last_sample_msec >= SAMPLE_MIN_INTERVAL_MSEC
	if jump or (stale and due):
		_sampled = Planets.all_planets(jd_utc, lat, lon_deg, include_outer)
		planet_samples += 1
		_sample_jd = jd_utc
		_sample_lat = lat
		_sample_lon = lon_deg
		_last_sample_msec = now
		_sample_generation += 1
	# Rotate the stored directions of date by the exact sidereal basis
	# of this instant and evaluate occlusion/visibility per planet.
	# The preallocated _live dictionaries are updated in place (they
	# are rebuilt once per ephemeris sample only), so steady frames
	# allocate nothing; copies are made only by live_planets().
	var cur_basis := SkyMath.celestial_to_world_basis(SkyMath.lst_rad(jd_utc, lon_deg), deg_to_rad(lat))
	var sun_unit := sun_dir.normalized() if sun_dir.length_squared() > 0.0 else Vector3.ZERO
	var moon_unit := moon_dir.normalized() if moon_dir.length_squared() > 0.0 else Vector3.ZERO
	var moon_gate_deg := rad_to_deg(moon_radius_rad)
	var sun_gate_deg := maxf(rad_to_deg(sun_radius_rad * 1.5), 3.0)
	if _live.size() != _sampled.size() or _live_generation != _sample_generation:
		_live = []
		for sampled_state in _sampled:
			_live.append((sampled_state as Dictionary).duplicate())
		_live_generation = _sample_generation
	_visible_count = 0
	for i in _sampled.size():
		var state: Dictionary = _sampled[i]
		var entry: Dictionary = _live[i]
		var dir_now: Vector3 = (cur_basis * (state["eq_dir_date"] as Vector3)).normalized()
		var altaz := SkyMath.world_dir_to_alt_az(dir_now)
		var alt_geometric := rad_to_deg(altaz.x)
		var alt_apparent := SunMoon.apparent_altitude_deg(alt_geometric)
		var sun_sep := rad_to_deg(dir_now.angle_to(sun_unit)) if sun_unit != Vector3.ZERO else 180.0
		var moon_sep := rad_to_deg(dir_now.angle_to(moon_unit)) if moon_unit != Vector3.ZERO else 180.0
		# One altitude convention everywhere (geometric, the direction
		# the geometry is built from — the shader's horizon term uses
		# the same): the planet centre must clear the horizon by its
		# whole quad corner radius (sqrt(2) * size_rad worst corner)
		# plus the maximal 0.30 deg between-rebuild rotation, so no
		# drawn corner can dip to/below y = 0 (review P2). The
		# refracted apparent altitude is still reported on the entry.
		var gate_rad := asin(clampf(sqrt(2.0) * planet_size_rad(float(state["vmag"]), style_size), 0.0, 1.0)) + MAX_DELTA_RAD
		var alpha := 0.0
		if alt_geometric > rad_to_deg(gate_rad) and moon_sep >= moon_gate_deg and sun_sep >= sun_gate_deg:
			alpha = object_alpha(float(state["vmag"]), alt_geometric, sun_sep, moon_sep,
				env_vis, mag_limit, moon_alt_deg_value, moon_k_value)
		entry["dir"] = dir_now
		entry["alt_deg"] = alt_geometric
		entry["alt_apparent_deg"] = alt_apparent
		entry["az_deg"] = rad_to_deg(altaz.y)
		entry["visibility"] = alpha
		entry["visible"] = alpha > ALPHA_EPSILON
		if bool(entry["visible"]):
			_visible_count += 1
	var center := _sphere_center
	var radius := _sphere_radius
	if is_inside_tree():
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			center = cam.global_position
			radius = cam.far * 0.9
	if renderer_kind == "standard":
		_refresh_standard(cur_basis, center, radius, snap or jump, env_vis, mag_limit)
		return
	_ensure_shader()
	var current_mask := _visible_mask(_live)
	if _built_generation != _sample_generation or _shader_built_mask != current_mask:
		_shader_mesh = _build_shader_mesh()
		_built_generation = _sample_generation
		_shader_built_mask = current_mask
	_apply_renderer_to_instance()
	transform = Transform3D(cur_basis.scaled(Vector3.ONE * radius * SPHERE_RADIUS_FACTOR), center)
	var shown := _visible_count > 0 and _shader_mesh != null and _shader_mesh.get_surface_count() > 0
	visible = shown
	mesh_instance.visible = shown
	if not shown:
		return
	if not _mat_valid or _mat_env != env_vis or _mat_limit != mag_limit \
			or _mat_brightness != style_brightness or _mat_size != style_size \
			or _mat_sun_dir != sun_dir or _mat_moon_dir != moon_dir \
			or _mat_moon_alt != moon_alt_deg_value or _mat_moon_k != moon_k_value:
		_write_uniform(material, "visibility", env_vis)
		_write_uniform(material, "mag_limit", mag_limit)
		_write_uniform(material, "brightness_scale", style_brightness * BRIGHTNESS_GAIN)
		_write_uniform(material, "size_scale", style_size)
		_write_uniform(material, "sun_dir_world", sun_dir)
		_write_uniform(material, "moon_dir_world", moon_dir)
		_write_uniform(material, "moon_alt_deg", moon_alt_deg_value)
		_write_uniform(material, "moon_k", moon_k_value)
		_mat_env = env_vis
		_mat_limit = mag_limit
		_mat_brightness = style_brightness
		_mat_size = style_size
		_mat_sun_dir = sun_dir
		_mat_moon_dir = moon_dir
		_mat_moon_alt = moon_alt_deg_value
		_mat_moon_k = moon_k_value
		_mat_valid = true


## The standard-fallback frame, following AstronomicalSky's: the merged
## mesh carries world directions of the build instant; between rebuilds
## the instance rotates by `basis * _std_built_basis.inverse()` (held
## unrotated beyond a 0.30 deg drift). Movement rebuilds are throttled
## to one per 250 ms of real time and need a new sample or a material
## environment change; snap, style/radius change and the hidden <->
## visible crossing rebuild at once. The environment fade rides on the
## material albedo alpha (cached writes).
func _refresh_standard(basis: Basis, center: Vector3, far_radius: float, hard: bool, env_vis: float, mag_limit: float) -> void:
	_ensure_standard()
	_apply_renderer_to_instance()
	transform = Transform3D.IDENTITY
	var radius: float = minf(STANDARD_MAX_RADIUS, far_radius) * SPHERE_RADIUS_FACTOR
	var target_visible := _visible_count > 0
	var now := Time.get_ticks_msec()
	var env_changed := _std_built and (absf(env_vis - _std_built_env) >= 0.05 or absf(mag_limit - _std_built_limit) >= 0.5)
	# Individual visibility/occlusion changes (quantized key over all
	# planets) always rebuild: a planet appearing behind the Moon
	# while another stays visible must not leave its quad drawn. The
	# bitmask change is hard (immediate, the mesh is 5 quads); pure
	# alpha-step changes ride the throttled movement rebuild.
	var current_mask := _visible_mask(_live)
	var current_key := _visibility_key(_live)
	var mask_changed := _std_built and current_mask != _std_built_mask
	var key_changed := _std_built and current_key != _std_built_vis_key
	var hard_now := hard or not _std_built or absf(radius - _std_built_radius) > 0.5 \
		or not is_equal_approx(style_brightness, _std_built_brightness) \
		or not is_equal_approx(style_size, _std_built_size) \
		or target_visible != _std_was_visible or mask_changed
	var movement_due := _std_built and target_visible and now - _std_last_rebuild_msec >= REBUILD_MIN_INTERVAL_MSEC \
		and (env_changed or _sample_generation != _std_built_generation or key_changed)
	if target_visible and (hard_now or movement_due):
		var built_mesh := _build_standard_mesh(radius)
		standard_rebuilds += 1
		_std_last_rebuild_msec = now
		_std_built = true
		_std_built_basis = basis
		_std_built_radius = radius
		_std_built_env = env_vis
		_std_built_limit = mag_limit
		_std_built_brightness = style_brightness
		_std_built_size = style_size
		_std_built_generation = _sample_generation
		_std_built_mask = current_mask
		_std_built_vis_key = current_key
		mesh_instance.mesh = built_mesh if built_mesh.get_surface_count() > 0 else null
	_std_was_visible = target_visible
	if _std_built and _rotation_angle(basis * _std_built_basis.inverse()) <= MAX_DELTA_RAD:
		mesh_instance.transform = Transform3D(basis * _std_built_basis.inverse(), center)
	else:
		mesh_instance.transform = Transform3D(Basis.IDENTITY, center)
	var gain := style_brightness * BRIGHTNESS_GAIN
	var fade := clampf(env_vis / maxf(_std_built_env, 0.001), 0.0, 1.0) if _std_built else 1.0
	_write_uniform(standard_material, "albedo_color", Color(gain, gain, gain, fade))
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
