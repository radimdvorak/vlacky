extends Node3D
## The astronomical star sphere of the 3D view: one MeshInstance3D holding a
## single ArrayMesh built once from the HYG catalog (no node per star, no
## per-frame allocation). Each frame only the node Basis (sidereal rotation
## with precession) and a few shader parameters change: star visibility by
## light phase (first bright stars in the Evening twilight, full sky at
## Night), the magnitude limit that follows it, weather attenuation and the
## storybook style presets. The warm Evening palette of the classic sky is
## untouched; in "classic" mode this node simply stays hidden.
##
## The star state is owned by Main (`sky_state`, shared with the toolbar
## switch and the experiment panel); WorldView passes it in before _ready.
## Renderer choice follows PersonWalk.pick_technique: pick_renderer maps
## the requested mode plus device capability to "shader", "standard" (the
## built-in-material fallback for shader-unsafe PowerVR devices, one
## merged above-horizon mesh whose tangent quads need no rebuild when the
## camera turns) or "off".

const SkyMath := preload("res://scripts/astronomy/sky_math.gd")
const StarCatalog := preload("res://scripts/astronomy/star_catalog.gd")
const SkyState := preload("res://scripts/astronomy/sky_state.gd")
const State := preload("res://scripts/world_state.gd")
const StarfieldShader := preload("res://scripts/view3d/starfield.gdshader")
const ShadowCompatibility := preload("res://scripts/view3d/shadow_compatibility.gd")

## Catalog prefix drawn by the mesh (Vmag <= 5.5, about 2 900 stars).
const MESH_MAX_MAG := 5.5
## Seconds for a full Evening <-> Night star fade at time_scale 1.
const FADE_PER_SECOND := 0.55
## Brightness here includes the compensation for the 0.45x range baked
## into vertex colours (byte-normalized mesh colours clamp at 1.0). The
## presets are deliberately distinct: subtle is calm with a tighter
## magnitude limit, storybook (the default) makes the constellations read
## at a glance, vivid is richer and more saturated. "mag_bias" shifts the
## twilight magnitude limit of the phase.
const STYLE_PARAMS := {
	"subtle": {"brightness": 1.70, "size": 0.78, "saturation": 0.30, "mag_bias": -1.0},
	"storybook": {"brightness": 2.70, "size": 1.0, "saturation": 0.52, "mag_bias": -0.3},
	"vivid": {"brightness": 3.60, "size": 1.18, "saturation": 0.85, "mag_bias": 0.0},
}

var state: SkyState
var catalog: StarCatalog
var mesh_instance: MeshInstance3D
var material: ShaderMaterial
var smooth := true
## Resolved by pick_renderer at _ready: "shader" (custom starfield shader),
## "standard" (built-in material fallback for shader-unsafe devices) or
## "off". Tests and the capture script may switch it via set_renderer_kind.
var renderer_kind := "shader"
var standard_material: StandardMaterial3D
var _visibility := 0.0
var _built := false
var _shader_mesh: ArrayMesh
var _std_built := false
var _std_built_jd := 0.0
var _std_built_vis := -1.0
var _std_built_style := ""
var _std_built_weather := ""
var _std_built_radius := 0.0
var _std_built_basis := Basis.IDENTITY
var _std_built_mag_limit := -1.0
var _std_has_surface := false
var _std_was_visible := false
var _std_last_frame_jd := 0.0
var _std_last_rebuild_msec := 0
## How many times the standard fallback mesh was actually rebuilt (tests
## and the benchmark report read this; smooth flow must keep it near 1/s).
var standard_rebuilds := 0


## Maps a renderer request plus device capability to the renderer that
## actually draws, mirroring PersonWalk.pick_technique: "off" and an
## explicit "standard" always win; "auto" (the RenderOptions default)
## chooses the shader-free standard material where custom shaders are
## unsafe (PowerVR BXM-8-256: DeviceProfile.shadow_workaround_required)
## and the custom shader elsewhere; an explicit "shader" falls back to
## "standard" when the shader itself is unavailable. The fallback's quads
## are tangent to the sky sphere, so turning the camera never rebuilds it.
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


func _ready() -> void:
	if state == null:
		state = SkyState.new()
	renderer_kind = pick_renderer(_requested_renderer(), ShadowCompatibility.detect(), StarfieldShader != null)
	catalog = StarCatalog.new()
	catalog.load_catalog()
	mesh_instance = MeshInstance3D.new()
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh_instance.extra_cull_margin = 16384.0
	mesh_instance.ignore_occlusion_culling = true
	add_child(mesh_instance)
	# Lazy creation: only the active renderer's material/mesh is built now;
	# "off" builds nothing and a later switch creates on demand.
	if renderer_kind == "shader":
		_ensure_shader()
	elif renderer_kind == "standard":
		_ensure_standard()
	set_renderer_kind(renderer_kind)
	visible = false


## Creates the shader material and mesh on first use (never for the
## standard fallback or "off").
func _ensure_shader() -> void:
	if material == null:
		material = ShaderMaterial.new()
		material.shader = StarfieldShader
	if _shader_mesh == null and catalog != null and catalog.star_count() > 0:
		_shader_mesh = _build_mesh(MESH_MAX_MAG)
		_built = _shader_mesh != null


## Creates the shader-free fallback material on first use.
func _ensure_standard() -> void:
	if standard_material == null:
		standard_material = _make_standard_material()


## The requested renderer: a CLI-forced value in SkyState wins over the
## RenderOptions request of the owning view; both default to "auto".
func _requested_renderer() -> String:
	if state != null and state.sky_renderer_request != "auto":
		return state.sky_renderer_request
	var parent_node := get_parent()
	if parent_node != null:
		var opts = parent_node.get("options")
		if opts != null:
			var requested = opts.get("sky_renderer_request")
			if requested is String and not requested.is_empty():
				return requested
	return "auto"


## Runtime switch (capture comparisons, tests): swaps material and mesh
## between the shader sphere and the standard-material fallback. The
## standard mesh rebuilds on the next refresh.
func set_renderer_kind(kind: String) -> void:
	renderer_kind = kind if kind in ["shader", "standard", "off"] else "shader"
	_std_built = false
	_std_has_surface = false
	_std_was_visible = false
	_std_last_frame_jd = 0.0
	if mesh_instance == null:
		return
	mesh_instance.transform = Transform3D.IDENTITY
	if renderer_kind == "shader":
		_ensure_shader()
		mesh_instance.material_override = material
		mesh_instance.mesh = _shader_mesh
	elif renderer_kind == "standard":
		_ensure_standard()
		mesh_instance.material_override = standard_material
		mesh_instance.mesh = null


## Shader-free fallback material: unshaded additive vertex colours over a
## small soft-dot texture generated here (no .gdshader involved), depth
## testing on with depth writing off, so it draws identically occluded.
func _make_standard_material() -> StandardMaterial3D:
	var image := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			var uv := Vector2((float(x) + 0.5) / 16.0 * 2.0 - 1.0, (float(y) + 0.5) / 16.0 * 2.0 - 1.0)
			var alpha: float = pow(clampf(1.0 - uv.length(), 0.0, 1.0), 1.5)
			image.set_pixel(x, y, Color(1, 1, 1, alpha))
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_texture = ImageTexture.create_from_image(image)
	mat.albedo_color = Color(2.70, 2.70, 2.70, 1.0)
	return mat


## Star visibility target for a light phase: none by day, the first bright
## stars (mag <= ~2) through the Evening twilight, the full sky at Night.
func target_visibility(phase: String) -> float:
	if state == null or not state.is_astronomical():
		return 0.0
	if phase == "night":
		return 1.0
	if phase == "evening":
		return 0.28
	return 0.0


## Magnitude limit that follows the twilight: 2.0 at first stars, opening
## to the whole catalog (6.5) at full night.
static func mag_limit_for(visibility: float) -> float:
	return lerpf(2.0, 6.5, smoothstep(0.28, 1.0, visibility))


static func weather_attenuation(weather: String) -> float:
	match weather:
		"rain":
			return 0.12
		"snow":
			return 0.25
		"fog":
			return 0.05
		_:
			return 1.0


## Perceptual brightness baked into vertex colours (shared by the shader
## mesh and the standard fallback): physical flux compressed so that
## constellation stars (mag 1.5-3.2) land near 0.75-1.35 after the preset
## brightness scale, first-magnitude stars glow brighter and the faintest
## catalog stars keep a readable floor. The 0.45 factor keeps the fastest
## star inside the byte-normalized vertex colour range.
static func _baked_brightness(vmag: float) -> float:
	return clampf(pow(10.0, -0.12 * (vmag - 1.5)), 0.45, 2.2) * 0.45


## Angular radius of a star quad in radians (shared curve with
## starfield.gdshader): 0.0028 floor for the faintest stars, readable
## constellation sizes in between, capped glow for the brightest.
static func star_size_rad(vmag: float, size_scale: float) -> float:
	return clampf(0.0078 * pow(10.0, -0.135 * (vmag - 1.0)), 0.0028, 0.0095) * size_scale


func _build_mesh(max_mag: float) -> ArrayMesh:
	var count: int = catalog.count_below(max_mag)
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	vertices.resize(count * 4)
	colors.resize(count * 4)
	uvs.resize(count * 4)
	indices.resize(count * 6)
	const CORNERS := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for i in count:
		var dir: Vector3 = catalog.vectors[i]
		var vmag: float = catalog.magnitudes[i]
		var brightness: float = _baked_brightness(vmag)
		var color := SkyMath.bv_to_color(float(catalog.bv_values[i])) * brightness
		color.a = (vmag + 2.0) / 9.0
		for corner_index in 4:
			var at := i * 4 + corner_index
			vertices[at] = dir
			colors[at] = color
			uvs[at] = CORNERS[corner_index]
		var base := i * 4
		indices[i * 6 + 0] = base
		indices[i * 6 + 1] = base + 1
		indices[i * 6 + 2] = base + 2
		indices[i * 6 + 3] = base
		indices[i * 6 + 4] = base + 2
		indices[i * 6 + 5] = base + 3
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Builds the shader-free fallback mesh for one instant: only stars above
## the horizon guard band (world_dir.y > 0.025, ~1.43 degrees where the
## extinction starts from zero) with twilight extinction, the evening
## magnitude limit and weather attenuation baked into vertex alpha, on a
## sphere of `radius` around the camera. Every quad is tangent to the sky
## sphere at its star direction, so it stays face-on to the view ray from
## the sphere centre (the camera) for ANY camera orientation: turning the
## camera needs no rebuild, only a sidereal turn of >= 0.25 degrees or a
## visibility/style/weather change does (see _standard_needs_rebuild).
## Brightness reaches the baked colour through the shared perceptual
## curve; the preset brightness scale goes to the material albedo and the
## preset saturation into bv_to_color, exactly like the shader path.
## One merged ArrayMesh: one draw call, no node per star.
func build_standard_mesh(basis: Basis, radius: float, visibility: float, mag_limit: float, attenuation: float, size_scale: float, saturation := 0.52) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	if catalog == null:
		return ArrayMesh.new()
	# quad == 0 (nothing above the horizon / daytime fade): return a mesh
	# with no surfaces instead of calling add_surface_from_arrays with
	# empty arrays; callers treat that as "nothing to draw".
	const CORNERS := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	var quad := 0
	var count: int = catalog.count_below(MESH_MAX_MAG)
	for i in count:
		var dir: Vector3 = basis * catalog.vectors[i]
		if dir.y <= 0.025:
			continue
		var vmag: float = catalog.magnitudes[i]
		var mag_fade: float = 1.0 - smoothstep(mag_limit - 0.25, mag_limit + 0.45, vmag)
		var extinction: float = smoothstep(0.025, 0.14, dir.y)
		var alpha: float = visibility * attenuation * extinction * mag_fade
		if alpha < 0.004:
			continue
		var color := SkyMath.bv_to_color(float(catalog.bv_values[i]), saturation) * _baked_brightness(vmag)
		color.a = alpha
		var size_world: float = star_size_rad(vmag, size_scale) * radius
		var center: Vector3 = dir * radius
		var ref := Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT
		var tangent := dir.cross(ref).normalized()
		var bitangent := dir.cross(tangent).normalized()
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


## One frame of the sky: advance game time (unless paused), rotate the
## sphere by the precessed sidereal Basis and fade the stars toward the
## phase target. `snap` (tests, captures, deterministic CLI) jumps straight
## to the target instead of fading.
func refresh(source: State, delta: float, snap := false) -> void:
	if state == null or source == null:
		return
	if not snap and delta > 0.0:
		state.advance(delta, source.paused)
	var progress := 0.0
	if source.season_auto:
		var interval: float = float(source.season_auto_minutes) * 60.0 if source.season_auto_minutes in [5, 10, 20] else 600.0
		progress = clampf(1.0 - source.season_auto_remaining / interval, 0.0, 1.0) if interval > 0.0 else 0.0
	var jd: float = state.resolve_jd_utc(source.season, source.season_auto, progress)
	# Centre the (unit) star sphere on the camera and scale it just inside
	# the far plane (cab far = 250; overview far = max(250, distance * 3)),
	# with natural depth so geometry occludes stars exactly.
	var center := Vector3.ZERO
	var radius := 225.0
	if is_inside_tree():
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			center = cam.global_position
			radius = cam.far * 0.9
	var basis := SkyMath.j2000_to_world_basis(jd, state.latitude_deg, state.longitude_deg, true)
	var target := target_visibility(source.day_phase)
	# II-C: the DayLight sample (continuous twilight / moon dimming) wins
	# over the discrete phase target when Main has sampled it.
	if state.is_astronomical() and "day_light_sample" in source:
		var live_sample = source.get("day_light_sample")
		if live_sample is Dictionary and live_sample.has("star_visibility"):
			target = clampf(float(live_sample["star_visibility"]), 0.0, 1.0)
	if snap or not smooth:
		_visibility = target
	elif delta > 0.0:
		_visibility = move_toward(_visibility, target, delta * FADE_PER_SECOND)
	state.night_factor = _visibility
	var style: Dictionary = STYLE_PARAMS.get(state.style_preset, STYLE_PARAMS["storybook"])
	if renderer_kind == "off":
		visible = false
		return
	if renderer_kind == "standard":
		_refresh_standard(source, jd, basis, center, radius, style, snap)
		return
	transform = Transform3D(basis.scaled(Vector3.ONE * radius), center)
	visible = _built and _visibility > 0.002
	if not _built:
		return
	material.set_shader_parameter("visibility", _visibility)
	material.set_shader_parameter("cloud_attenuation", weather_attenuation(source.weather))
	material.set_shader_parameter("mag_limit", mag_limit_for(_visibility) + float(style.get("mag_bias", 0.0)))
	material.set_shader_parameter("twinkle", state.twinkle_enabled)
	material.set_shader_parameter("brightness_scale", float(style["brightness"]))
	material.set_shader_parameter("size_scale", float(style["size"]))
	material.set_shader_parameter("saturation", float(style["saturation"]))


## The standard-material fallback frame: the merged mesh sits on the
## camera; its vertices are tangent quads in world directions of the
## build instant, and between rebuilds the mesh instance rotates by
## `basis * _std_built_basis.inverse()` so the sphere turns smoothly at
## frame rate with NO mesh rebuild (camera turns never rebuild either —
## tangent quads stay face-on from the sphere centre). Rebuilds are
## throttled: movement rebuilds at most once per 250 ms of real time (so
## even a 5-minute season_auto at 25-40 ms frames rebuilds ~4x/s, never
## per frame; at normal speed that is at most once a minute), and
## immediately on snap, style/weather change, radius change or the
## hidden <-> visible crossing. The twilight fade itself rides on the
## material albedo alpha every frame. The between-rebuild basis delta is
## applied only while the drift from the build basis stays <= 0.30
## degrees; combined with the 0.025 build horizon band (and the largest
## star quad ~0.54 degrees), every quad vertex then stays mathematically
## above the horizon (>= ~0.59 degrees) even at the equator. Beyond the
## limit the last horizon-clean mesh is held unrotated until the next
## throttled rebuild. The preset
## brightness rides on the material albedo; saturation is baked per star.
## Twinkle is shader-only; the fallback bakes steady brightness.
func _refresh_standard(source: State, jd: float, basis: Basis, center: Vector3, far_radius: float, style: Dictionary, snap := false) -> void:
	if mesh_instance == null:
		return
	_ensure_standard()
	transform = Transform3D.IDENTITY
	var radius: float = minf(180.0, far_radius)
	var weather := source.weather
	var mag_limit: float = mag_limit_for(_visibility) + float(style.get("mag_bias", 0.0))
	var target_visible := _visibility > 0.002
	var now := Time.get_ticks_msec()
	var since_rebuild := now - _std_last_rebuild_msec
	var hard := snap or not _std_built or state.style_preset != _std_built_style or weather != _std_built_weather or absf(radius - _std_built_radius) > 0.5 or target_visible != _std_was_visible
	# Pure time throttle for movement rebuilds: no per-frame jump trigger
	# (a 5-minute season_auto moves 2.77 degrees per 25 ms frame and must
	# not rebuild every frame — the basis delta below carries the motion).
	var drift_deg := absf(jd - _std_built_jd) * 360.9856 if _std_built else 0.0
	var movement_due := _std_built and since_rebuild >= 250 and (drift_deg >= 0.25 or (_std_built_mag_limit >= 0.0 and absf(mag_limit - _std_built_mag_limit) >= 0.5))
	if hard or movement_due:
		var built_mesh := build_standard_mesh(basis, radius, _visibility, mag_limit, weather_attenuation(weather), float(style["size"]), float(style["saturation"]))
		standard_rebuilds += 1
		_std_last_rebuild_msec = now
		_std_built = true
		_std_built_jd = jd
		_std_built_vis = _visibility
		_std_built_style = state.style_preset
		_std_built_weather = weather
		_std_built_radius = radius
		_std_built_basis = basis
		_std_built_mag_limit = mag_limit
		_std_has_surface = built_mesh != null and built_mesh.get_surface_count() > 0
		mesh_instance.mesh = built_mesh if _std_has_surface else null
	_std_last_frame_jd = jd
	_std_was_visible = target_visible
	# Horizon guard: rotate between rebuilds only for small drifts; beyond
	# 0.30 degrees hold the horizon-clean built mesh unrotated so baked
	# stars never swing below the horizon during fast season_auto flow.
	if _std_built and absf(jd - _std_built_jd) * 360.9856 <= 0.30:
		mesh_instance.transform = Transform3D(basis * _std_built_basis.inverse(), center)
	else:
		mesh_instance.transform = Transform3D(Basis.IDENTITY, center)
	# Smooth twilight fade without rebuilds: the material alpha scales the
	# baked visibility toward the live one (capped at the built level).
	var style_brightness := float(style["brightness"])
	if standard_material != null:
		var fade := clampf(_visibility / maxf(_std_built_vis, 0.001), 0.0, 1.0) if _std_built else 1.0
		standard_material.albedo_color = Color(style_brightness, style_brightness, style_brightness, fade)
	visible = target_visible and _std_has_surface


## Whether the built fallback mesh is stale enough to want a rebuild,
## ignoring the time throttle (tests read this; _refresh_standard applies
## the throttle on top).
func _standard_needs_rebuild(jd: float, weather: String, radius: float) -> bool:
	if not _std_built:
		return true
	if state.style_preset != _std_built_style or weather != _std_built_weather:
		return true
	if absf(radius - _std_built_radius) > 0.5:
		return true
	if absf(_visibility - _std_built_vis) > 0.02:
		return true
	# Only the sidereal turn of the sphere itself counts (0.25 degrees);
	# camera orientation is irrelevant thanks to the tangent quads.
	return absf(jd - _std_built_jd) * 360.9856 >= 0.25


## Instant deterministic update for tests and captures.
func snap_to(source: State) -> void:
	refresh(source, 0.0, true)
