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
##
## Sun and Moon discs (II-B) are two extra top_level quads placed just
## inside the star sphere, so terrain occludes them by natural depth and
## the Moon (depth-writing, drawn over the additive stars) never lets a
## star through its dark limb; the dark limb itself carries the sky
## colour at the Moon's altitude plus a faint earthshine ghost, so it
## never reads as a black dot (polish pass, see moon_dark_color).
## Ephemerides come from SunMoon (II-A) at
## most ~4x per real second (Time.get_ticks_msec throttle, independent
## of clock speed; a time jump resamples at once) with direction
## interpolation between samples;
## the Moon shader shades a sphere by the true Sun direction, and the
## shader-free fallback bakes the same geometry into a small CPU phase
## texture regenerated only on >1 degree / 0.5% changes.

const SkyMath := preload("res://scripts/astronomy/sky_math.gd")
const StarCatalog := preload("res://scripts/astronomy/star_catalog.gd")
const SkyState := preload("res://scripts/astronomy/sky_state.gd")
const State := preload("res://scripts/world_state.gd")
const StarfieldShader := preload("res://scripts/view3d/starfield.gdshader")
const ShadowCompatibility := preload("res://scripts/view3d/shadow_compatibility.gd")
const SunMoon := preload("res://scripts/astronomy/sun_moon.gd")
const SkyVisibility := preload("res://scripts/astronomy/sky_visibility.gd")
const MilkyWayLayer := preload("res://scripts/view3d/milky_way_layer.gd")
const PlanetLayer := preload("res://scripts/view3d/planet_layer.gd")
const ConstellationLayer := preload("res://scripts/view3d/constellation_layer.gd")
const MoonDiscShader := preload("res://scripts/view3d/moon_disc.gdshader")
const SunDiscShader := preload("res://scripts/view3d/sun_disc.gdshader")
## NASA SVS CGI Moon Kit colour map, downscaled to 512x256 (public domain;
## see scripts/astronomy/THIRD_PARTY.md).
const MoonSurfaceTexture := preload("res://data/astronomy/moon_surface_512.png")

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
## True once _ready (or a runtime switch) resolved the kind; consumers
## that must decide before this node is ready (horizon, glint build)
## fall back to pick_renderer with the same inputs.
var renderer_resolved := false
## Shader/standard uniform writes actually issued (cache evidence):
## steady frames and camera-only movement must not move this counter.
var uniform_writes := 0
var _uniform_cache := {}
## Last star-material inputs actually written: refresh separates the
## material handling from camera movement, so a camera-only frame
## re-places the transform and never re-evaluates the uniforms.
var _mat_vis := NAN
var _mat_weather := ""
var _mat_style := ""
var _mat_twinkle := false
var _mat_valid := false
## time_jump_id of the last DayLight jump this sky consumed: a jump
## sample snaps the fade and forces exactly one disc resample, then
## the flag idles in the stored sample without re-delivering.
var _consumed_jump_id := -1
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

## --- Deep-sky layers (Etapa III-A/C/D) ---
## Milky Way band and planet points, created lazily on the first active
## astronomical frame only; in classic mode or with the "off" renderer
## they never exist and nothing is sampled for them.
var milky_way_layer: MilkyWayLayer
var planet_layer: PlanetLayer
## Constellation lines/artwork (Etapa IV-A/B), created lazily on the
## first enabled frame only; with both modes off it never exists.
var constellation_layer: ConstellationLayer
## Explorer-owned line highlight (review P2 #6): a star picked inside
## a constellation highlights its lines only (no artwork). Runtime
## state like the selection, owned by the Sky Explorer and synced
## into the layer each enabled frame (never persisted).
var constellation_highlighted := ""
## Last shared SkyVisibility.evaluate() result ({} while classic/off).
## This single evaluation feeds the stars, the planets and the Milky
## Way every frame (review finding: SkyVisibility is the only
## visibility source of truth; DayLight keeps the landscape light).
var _sky_vis: Dictionary = {}
var _last_weather := "clear"
var _last_day_phase := "day"
var _last_day_auto := false
## Star outputs of that evaluation (visibility is smoothed into
## _visibility by the Etapa I/II fade; limit/attenuation pass through).
var _star_mag_limit := -30.0
var _star_weather_att := 0.0
## Smoothed Milky Way visibility actually fed to the layer (fades with
## the star fade; snap/jump land it at once).
var _mw_vis := 0.0
## Moon wash of the last evaluation (drives the Milky Way glare).
var _moon_wash := 0.0
var _mat_star_limit := NAN
## Last refresh instant/basis for visible_sky_objects() descriptors.
var _last_jd := NAN
## Telescope stage (IV-E2): while on, the Sun disc is never drawn,
## star quads keep a constant pixel size at any zoom (the shader
## converts through the projection), and the Moon disc can swap to
## the lazy 2K telescope texture. All inert while off.
var sun_suppressed := false
## Telescope stage (IV-E2): while on, the stylized planet points
## and constellation illustrations stay hidden (their oversized
## glow quads would fill a 0.4-3 degree field); ephemerides keep
## updating so descriptors stay live for the telescope discs.
var planets_suppressed := false
var constellation_art_suppressed := false
## Telescope stage (IV-E2): constellation lines keep an angular
## width, so inside a 0.4-3 degree field a single segment fills
## the eyepiece as a solid bar. Hidden while the telescope is
## open (descriptors keep flowing for picking/tracking).
var constellation_lines_suppressed := false
## Telescope stage (IV-E2): the Milky Way band quads render as a
## hard-edged bar across a 0.4-3 degree field, so the telescope
## hides the whole layer while open (it returns on close).
var milkyway_suppressed := false
## Telescope real view (IV-E2): the eyepiece's own star cone draws
## every star inside the circle (bright and faint, telescope curve)
## and the mask hides the rest, so the starfield itself is hidden
## instead of drawing the bright catalog a second time.
var stars_suppressed := false
## Filtered-Sun view: the whole sky draw (star/dome mesh child and
## the Sun/Moon discs) stays hidden behind the eyepiece black
## through this flag alone, so refresh keeps it hidden and
## clearing it (plus the next refresh) brings every live layer
## back. Callers never poke the mesh child's visibility directly:
## nothing re-shows that child, so a direct hide strands the
## starfield hidden after the view (review P2-1).
var solar_suppressed := false
var star_pixel_mode := false
var _star_px_viewport_h := 1200.0
var _star_px_vfov_deg := 60.0
var _std_px_mode_built := false
var _std_px_vfov_built := 0.0
var _moon_hires_on := false
var _moon_hires_texture: Texture2D = null
var _moon_hires_requested := false
const _MOON_HIRES_PATH := "res://data/astronomy/telescope/moon.png"
var _last_basis := Basis.IDENTITY
var _has_basis := false
## --- Sun and Moon discs (II-B) ---
## Mean apparent semidiameters in radians (Moon diameter ~0.52 deg).
const MOON_REAL_RADIUS_RAD := 0.00454
const SUN_REAL_RADIUS_RAD := 0.00463
## The Moon style scales (A realistic, B ~2x storybook, C ~4.4x bold).
## C was raised from 3.5x to 4.375x (1.25x) in the polish pass: at
## phone/tablet resolutions its crescent core grows from ~12-14px to
## ~27-35px (full disc ~34-37px), well readable, while 1.5x
## (core ~34-38px, disc 40-45px) added little for a much bolder disc.
const MOON_STYLE_SCALE := {"A": 1.0, "B": 2.0, "C": 4.375}
const MOON_STYLE_CONTRAST := {"A": 1.0, "B": 1.08, "C": 1.22}
## Sun glow quad half-angle as a multiple of the disc radius.
## Kept tight (1.8x): the drawn disc is the Moon's storybook
## size (~1.1 deg radius at style C), and a wider glow quad
## read as a huge lamp around it. The disc edge itself is
## unchanged - it sits at disc_frac = 1/extent of the quad in
## both the shader and the fallback texture.
const SUN_GLOW_EXTENT := 1.8
## Minimum lookahead bracket in JD (0.25 s of game time); under fast
## clock speeds the bracket widens to cover one real throttle interval.
const BODY_SAMPLE_INTERVAL_JD := 0.25 / 86400.0
## Real-time ephemeris throttle: at most ~4 samples per real second,
## whatever the clock speed (auto timelapse, --sky-time-scale).
const BODY_MIN_INTERVAL_MSEC := 250
## A JD discontinuity beyond this many game seconds counts as a time
## jump (manual phase, date change, real-clock jump) and resamples now.
const BODY_JUMP_JD := 3600.0 / 86400.0
## Fallback Moon phase texture edge in pixels (64-128 budget).
const FALLBACK_MOON_SIZE := 96

var moon_instance: MeshInstance3D
var sun_instance: MeshInstance3D
var moon_material: ShaderMaterial
var sun_material: ShaderMaterial
var _body_quad: QuadMesh
var _bodies_built := false
var _bodies_center := Vector3.ZERO
var _bodies_radius := 0.0
var _prev_body: Dictionary = {}
var _next_body: Dictionary = {}
var _body_sky_brightness := 0.0
var _body_weather := "clear"
## Sky colours at the bodies for the Moon dark limb: the DayLight
## sample's sky_top/sky_horizon when fed (refresh passes them), or the
## phase fallback in _moon_sky_color. Alpha 0 = not fed this update.
var _body_sky_top := Color(0, 0, 0, 0)
var _body_sky_horizon := Color(0, 0, 0, 0)
var _body_sky_valid := false
## Sky colour / day factor of the placement in flight, consumed by
## the fallback Moon bake (which is cached against them).
var _fb_sky_current := Color(0.047, 0.094, 0.188)
var _fb_day_mix_current := 0.0
var _fb_last_sky := Color(9, 9, 9, 9)
var _fb_last_day_mix := -1.0
## Day/twilight/weather attenuation of the placement in flight,
## baked into the fallback texture colour (never its alpha).
var _fb_attenuation_current := 1.0
var _fb_last_attenuation := -1.0
var _fb_warm_current := 0.0
var _fb_last_warm := -1.0
## -1 = automatic (from phase + illuminated fraction); set_moon_light sets
## an explicit 0..1 multiplier (the II-C DayLight hook, fed locally until
## then). Read by the moon-disc brightness and the water glint (II-E).
var _moon_light_input := -1.0
## Live interpolated body state (tests and the capture script read these).
var sun_dir := Vector3.UP
var moon_dir := Vector3.UP
var sun_alt_deg := -90.0
var moon_alt_deg := -90.0
var sun_az_deg := 0.0
var moon_az_deg := 0.0
var moon_k := 0.0
var moon_elong_deg := 0.0
var moon_chi_minus_q := 0.0
var moon_q_deg := 0.0
var moon_sun_local := Vector3(0, 0, 1)
var moon_bright_limb_screen_deg := 0.0
## How many SunMoon sample pairs were evaluated (throttle evidence).
var body_samples := 0
## How many body updates ran (placement + uniform writes included);
## steady frames must not move it (idle evidence for tests).
var body_updates := 0
var _body_last_sample_msec := -1000000
var _body_last_sample_jd := NAN
## Capture/test hook: extra multiplier on the Moon style scale (1.0 =
## the configured A/B/C size). Never persisted; the polish captures use
## it to compare style C at 1.0x/1.25x/1.5x on one code revision.
var moon_size_multiplier := 1.0
## How many times the fallback Moon phase texture was regenerated.
var fallback_moon_regens := 0
var _moon_std_material: StandardMaterial3D
var _sun_std_material: StandardMaterial3D
var _sun_std_texture: ImageTexture
var _surface_small: Image
var _fb_last_k := -1.0
var _fb_last_elong := -1.0
var _fb_last_screen := 0.0
var _fb_last_msec := 0
var _fb_last_style := ""
var _fb_last_q := -999.0
## A fallback bake was throttled (geometry moved inside the 250 ms
## window): refresh keeps re-placing the bodies until the window
## opens and the pending bake lands, instead of dropping it (review
## P2: a frozen instant never places again on its own).
var _fb_pending := false
var _last_body_style := ""
## Last DayLight revision / camera centre the bodies were placed at;
## refresh skips the body update entirely while neither moved (and the
## JD stayed inside the sampled bracket), so steady frames allocate
## nothing for the discs.
var _last_body_revision := -999
var _last_body_multiplier := 1.0
var _last_body_sun_suppressed := false
var _last_body_solar_suppressed := false
var _last_body_center := Vector3(1e9, 0, 0)
var _last_body_weather := ""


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
	renderer_resolved = true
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
	renderer_resolved = true
	_mat_valid = false
	_std_built = false
	_std_has_surface = false
	_std_was_visible = false
	_std_last_frame_jd = 0.0
	# Etapa III layers (created lazily, when they exist) follow the same
	# renderer switch; "off" hides them at once.
	if milky_way_layer != null:
		milky_way_layer.set_renderer_kind(renderer_kind)
	if planet_layer != null:
		planet_layer.set_renderer_kind(renderer_kind)
	if constellation_layer != null:
		constellation_layer.set_renderer_kind(renderer_kind)
	if mesh_instance == null:
		if _bodies_built:
			_apply_body_renderer()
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
	if _bodies_built:
		_apply_body_renderer()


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


## Etapa I/II reference star-visibility target for a light phase: none
## by day, the first bright stars (mag <= ~2) through the Evening
## twilight, the full sky at Night. Retained as the documented visual
## contract (and for tests); the live refresh no longer reads it —
## SkyVisibility.evaluate reproduces these values (manual evening
## ~0.28 at a ~2.0 limit, manual night full, manual day 0) and is the
## single source for stars, planets and the Milky Way alike.
func target_visibility(phase: String) -> float:
	if state == null or not state.is_astronomical():
		return 0.0
	if phase == "night":
		return 1.0
	if phase == "evening":
		return 0.28
	return 0.0


## Etapa I/II reference magnitude limit following the twilight fade:
## 2.0 at first stars, opening to the whole catalog (6.5) at full
## night. Retained as the documented contract (and for tests); the
## live star limit now comes straight from SkyVisibility.evaluate
## (star_mag_limit), which is tuned to reproduce this curve at the
## manual phases and stays smooth through automatic twilight.
static func mag_limit_for(visibility: float) -> float:
	return lerpf(2.0, 6.5, smoothstep(0.28, 1.0, visibility))


static func weather_attenuation(weather: String) -> float:
	return SkyVisibility.body_weather_attenuation(weather)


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


## Pixel diameter of a star quad at the reference view (1200 px
## viewport height, 60 degree vertical FOV) -- the telescope's
## constant-pixel-size curve: 2 * size_rad * 1200 / (2 * tan(30 deg)).
const STAR_PX_REF := 2078.461


static func star_px_diameter(vmag: float, size_scale: float) -> float:
	return 2.0 * star_size_rad(vmag, size_scale) * STAR_PX_REF * 0.5


## Last refreshed instant (UTC JD) for the telescope stage's own
## ephemeris calls; NAN before the first refresh.
func telescope_jd() -> float:
	return _last_jd


## Read-only snapshot of live sky state for CelestialResolver.context_live().
## Copies mutable Dictionaries so callers never mutate or read internal members.
func atlas_context() -> Dictionary:
	var style_key := state.style_preset if state != null else "storybook"
	var style: Dictionary = STYLE_PARAMS.get(style_key, STYLE_PARAMS["storybook"])
	var size_scale := planet_layer.style_size if planet_layer != null else float(style["size"])
	var include_outer := planet_layer.include_outer if planet_layer != null else false
	return {
		"jd_utc": _last_jd,
		"lat_deg": state.latitude_deg if state != null else 49.0,
		"lon_deg": state.longitude_deg if state != null else 16.0,
		"weather": _last_weather,
		"day_phase": _last_day_phase,
		"automatic": _last_day_auto,
		"style_preset": style_key,
		"sun_dir": sun_dir,
		"moon_dir": moon_dir,
		"sun_alt_deg": sun_alt_deg,
		"moon_alt_deg": moon_alt_deg,
		"moon_k": moon_k,
		"body_brightness": _body_sky_brightness,
		"sun_radius_rad": sun_angular_radius_rad(),
		"moon_radius_rad": moon_angular_radius_rad(),
		"planet_size_scale": size_scale,
		"planets_enabled": state.planets_enabled if state != null else false,
		"include_outer_layer": include_outer,
		"sky_vis": _sky_vis.duplicate(),
		"star_basis": _last_basis,
		"has_basis": _has_basis,
		"catalog": catalog,
		"moon_style": state.moon_style if state != null else "C",
		"astronomical": state != null and state.is_astronomical() and renderer_kind != "off",
	}


## Telescope star sizing: on = constant pixel size at any FOV (the
## shader path converts through the projection matrix each frame;
## the standard mesh rebuilds with pixel-sized quads), off = the
## classic angular sizes. Called by the explorer's telescope only.
func set_star_pixel_size(on: bool, viewport_h: float, vfov_deg: float) -> void:
	star_pixel_mode = on
	_star_px_viewport_h = maxf(1.0, viewport_h)
	_star_px_vfov_deg = clampf(vfov_deg, 0.5, 170.0)
	if material != null:
		_write_uniform(material, "pixel_mode", 1.0 if on else 0.0)
		_write_uniform(material, "viewport_height_px", _star_px_viewport_h)
		# 1/tan(vfov/2): the shader focal for constant pixel sizes
		# (PROJECTION_MATRIX proved unreliable in the SubViewport).
		_write_uniform(material, "pixel_focal", 1.0 / tan(deg_to_rad(_star_px_vfov_deg) * 0.5))


## Telescope real view: hide the starfield at once (the next refresh
## keeps it hidden); off lets the next refresh show it again.
func set_stars_suppressed(on: bool) -> void:
	stars_suppressed = on
	if on:
		visible = false


## Telescope Sun safety: on hides the Sun disc at once (the gated
## body pass may skip frames with a still camera, e.g. Moon style A
## where the size multiplier does not change); off re-places it from
## the current state. The flag also wakes the next body pass.
func set_sun_suppressed(on: bool) -> void:
	sun_suppressed = on
	if sun_instance == null:
		return
	if on:
		sun_instance.visible = false
	else:
		_place_bodies()


## Filtered-Sun view (review P2-1): on hides the star/dome mesh
## child and both body discs at once and every refresh keeps
## them hidden through the flag; off re-shows the mesh child and
## re-places the bodies from the current state (the caller's
## refresh/snap then brings the live layers back too).
func set_solar_suppressed(on: bool) -> void:
	if solar_suppressed == on:
		return
	solar_suppressed = on
	if mesh_instance != null:
		mesh_instance.visible = not on
	if on:
		if is_instance_valid(moon_instance):
			moon_instance.visible = false
		if is_instance_valid(sun_instance):
			sun_instance.visible = false
	else:
		_place_bodies()


## Telescope Moon texture: on swaps the disc shader to the lazy 2K
## telescope surface (loaded on first use, released on off); off
## restores the everyday texture. The standard fallback keeps its
## baked phase texture either way.
func set_moon_telescope_texture(on: bool) -> void:
	_moon_hires_on = on
	if moon_material == null:
		return
	if on:
		if _moon_hires_texture == null:
			# Threaded decode: this runs at telescope open, where a
			# synchronous 2K load stalled the Galaxy Tab A7 frame.
			# The everyday texture stays until refresh() polls the
			# load in; kicked early by the telescope preload.
			var load_status := ResourceLoader.load_threaded_get_status(_MOON_HIRES_PATH)
			if load_status == ResourceLoader.THREAD_LOAD_LOADED:
				_moon_hires_texture = ResourceLoader.load_threaded_get(
					_MOON_HIRES_PATH) as Texture2D
				_moon_hires_requested = false
			elif load_status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				ResourceLoader.load_threaded_request(
					_MOON_HIRES_PATH, "Texture2D", false,
					ResourceLoader.CACHE_MODE_IGNORE)
				_moon_hires_requested = true
			elif load_status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				_moon_hires_requested = true
		if _moon_hires_texture != null:
			moon_material.set_shader_parameter("surface_texture", _moon_hires_texture)
			# The SSS 2K surface is brighter than the everyday disc
			# texture; pull the gain down so the telescope Moon does
			# not blow out under the same shader pillar.
			moon_material.set_shader_parameter("texture_gain", 0.72)
	else:
		moon_material.set_shader_parameter("surface_texture", MoonSurfaceTexture)
		moon_material.set_shader_parameter("texture_gain", 1.0)
		_moon_hires_texture = null
		_moon_hires_requested = false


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
func build_standard_mesh(basis: Basis, radius: float, visibility: float, mag_limit: float, attenuation: float, size_scale: float, saturation := 0.52, pixel_mode := false, px_viewport_h := 1200.0, px_vfov_deg := 60.0) -> ArrayMesh:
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
		if pixel_mode:
			# Constant pixel size at this FOV (telescope stage):
			# half-extent px = size_rad * STAR_PX_REF; world units at
			# the sphere radius follow from the projection focal.
			var focal := 1.0 / maxf(0.001, tan(deg_to_rad(px_vfov_deg * 0.5)))
			size_world = star_size_rad(vmag, size_scale) * STAR_PX_REF * radius \
				/ maxf(1.0, focal * px_viewport_h)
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


## Writes one shader parameter (or a StandardMaterial albedo_color)
## only when the value actually changed since the last write to this
## material; camera-only movement re-places transforms every frame but
## must not rewrite uniforms. `uniform_writes` counts real writes.
func _write_uniform(mat: Material, key: String, value: Variant) -> void:
	# Nested per-material cache (instance id -> key -> value): the flat
	# "%d:%s" cache key formatted a fresh string on every call, i.e. an
	# allocation per uniform per frame even when nothing was written.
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


## One frame of the sky: advance game time (unless paused), rotate the
## sphere by the precessed sidereal Basis and fade the stars toward the
## phase target. `snap` (tests, captures, deterministic CLI) jumps straight
## to the target instead of fading.
func refresh(source: State, delta: float, snap := false) -> void:
	if state == null or source == null:
		return
	if _moon_hires_on and _moon_hires_texture == null and _moon_hires_requested \
			and moon_material != null:
		var hires_status := ResourceLoader.load_threaded_get_status(_MOON_HIRES_PATH)
		if hires_status == ResourceLoader.THREAD_LOAD_LOADED:
			set_moon_telescope_texture(true)
		elif hires_status == ResourceLoader.THREAD_LOAD_FAILED \
				or hires_status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_moon_hires_requested = false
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
	_last_jd = jd
	_last_basis = basis
	_has_basis = true
	# II-C DayLight sample: only the one-time time-jump delivery is
	# consumed here now (snap semantics for the bodies, the star fade
	# and the deep-sky layers). The sample's star_visibility no longer
	# drives the stars — SkyVisibility.evaluate (below, after the
	# bodies fed the live Sun/Moon altitudes) is the single visibility
	# source for the stars, the planets and the Milky Way alike;
	# DayLight keeps governing landscape light, sky colours, windows,
	# shadows and lamps. The jump snaps exactly once per jump id: the
	# flag idles in the stored sample until the next sample overwrites
	# it, and re-delivering it every frame forced a body pass per
	# frame (review P2).
	var sample_jump := false
	var jump_now := false
	if state.is_astronomical() and "day_light_sample" in source:
		var live_sample = source.get("day_light_sample")
		if live_sample is Dictionary and live_sample.has("time_jump"):
			sample_jump = bool(live_sample.get("time_jump", false))
			if sample_jump and int(live_sample.get("time_jump_id", 0)) != _consumed_jump_id:
				jump_now = true
				_consumed_jump_id = int(live_sample.get("time_jump_id", 0))
	var style: Dictionary = STYLE_PARAMS.get(state.style_preset, STYLE_PARAMS["storybook"])
	# Sun/Moon discs (II-B) ride on the same JD and camera sphere as the
	# stars. Brightness and moonlight come from the II-C DayLight sample
	# when Main has one (continuous twilight inversion + explicit
	# moon_light); bare sources keep the discrete phase fallback. The
	# update itself is gated: a new sample revision, a JD outside the
	# sampled bracket, a weather change or a moved camera — otherwise
	# steady frames skip it entirely. Classic/off build nothing.
	if state.is_astronomical() and renderer_kind != "off":
		var body_brightness := sky_brightness_for_phase(source.day_phase)
		var revision := -999
		# Sky colours behind the Moon (dark-limb tint): the DayLight
		# sample's own top/horizon when present, else the discrete
		# phase pair (bare sources keep their legacy fallback look).
		var body_sky_top := Color(0, 0, 0, 0)
		var body_sky_horizon := Color(0, 0, 0, 0)
		if "day_light_sample" in source:
			var live = source.get("day_light_sample")
			if live is Dictionary and not live.is_empty():
				body_brightness = clampf(1.0 - float(live.get("twilight_factor", 0.0)), 0.0, 1.0)
				if live.has("moon_light"):
					set_moon_light(float(live["moon_light"]))
				if live.has("sky_top") and live.has("sky_horizon"):
					body_sky_top = live["sky_top"]
					body_sky_horizon = live["sky_horizon"]
				if "day_light_revision" in source:
					revision = int(source.get("day_light_revision"))
		if body_sky_top.a <= 0.0:
			var fallback_pair := fallback_sky_for_phase(source.day_phase)
			body_sky_top = fallback_pair[0]
			body_sky_horizon = fallback_pair[1]
		# Real-time throttle: leaving the bracket only wakes the bodies
		# ~4x per real second (fast auto timelapse included); a time jump
		# (backwards JD, >1h from the last sample, or a consumed DayLight
		# jump) or a new DayLight revision (manual phase / date change
		# resamples in Main) wakes them at once. Weather/camera/
		# brightness stay immediate because they only re-place and
		# re-tint from the current bracket. A consumed jump is forwarded
		# as `snap` so `update_bodies` resamples exactly at the instant
		# even for a 3–59 minute leap inside the throttle window (the
		# former code forced the refresh-side pass with the flag but
		# handed the discs the original `snap`, so the resample was
		# throttled away).
		var prev_jd := float(_prev_body.get("jd", jd))
		var jd_jump := _prev_body.is_empty() or jd < prev_jd \
			or not is_finite(_body_last_sample_jd) or absf(jd - _body_last_sample_jd) > BODY_JUMP_JD \
			or jump_now
		var real_due := Time.get_ticks_msec() - _body_last_sample_msec >= BODY_MIN_INTERVAL_MSEC
		var outside_bracket := jd < prev_jd or jd > float(_next_body.get("jd", jd))
		var need_bodies := snap or revision != _last_body_revision or jd_jump \
			or (outside_bracket and real_due) \
			or center.distance_squared_to(_last_body_center) > 0.0001 \
			or source.weather != _last_body_weather \
			or _current_moon_style() != _last_body_style \
			or not is_equal_approx(moon_size_multiplier, _last_body_multiplier) \
			or sun_suppressed != _last_body_sun_suppressed \
			or solar_suppressed != _last_body_solar_suppressed \
			or (_fb_pending and renderer_kind == "standard") \
			or absf(body_brightness - _body_sky_brightness) > 0.001
		if need_bodies:
			_last_body_revision = revision
			_last_body_center = center
			_last_body_weather = source.weather
			_last_body_style = _current_moon_style()
			_last_body_multiplier = moon_size_multiplier
			_last_body_sun_suppressed = sun_suppressed
			_last_body_solar_suppressed = solar_suppressed
			_bodies_center = center
			_bodies_radius = radius
			update_bodies(jd, state.latitude_deg, state.longitude_deg, body_brightness, source.weather, snap or jump_now, body_sky_top, body_sky_horizon)
	else:
		_hide_bodies()
	# The single SkyVisibility evaluation of this frame (after
	# update_bodies fed the live Sun/Moon altitudes): the star target,
	# the star magnitude limit and weather attenuation, and through
	# _update_deep_sky the planet and Milky Way visibilities all read
	# this one result. Classic/off clear it and hide every layer.
	_sky_vis = {}
	_last_weather = source.weather
	_last_day_phase = source.day_phase
	_last_day_auto = bool(source.get("day_auto")) if "day_auto" in source else false
	_star_mag_limit = -30.0
	_star_weather_att = 0.0
	_moon_wash = 0.0
	var star_target := 0.0
	if state.is_astronomical() and renderer_kind != "off":
		_sky_vis = SkyVisibility.evaluate(sun_alt_deg, moon_alt_deg, moon_k, _last_weather,
			_last_day_phase, _last_day_auto, state.style_preset)
		_moon_wash = float(_sky_vis.get("moon_wash", 0.0))
		_star_mag_limit = float(_sky_vis.get("star_mag_limit", -30.0))
		_star_weather_att = float(_sky_vis.get("weather_attenuation", 0.0))
		star_target = float(_sky_vis.get("star_visibility", 0.0))
	if snap or not smooth or jump_now:
		_visibility = star_target
	elif delta > 0.0:
		_visibility = move_toward(_visibility, star_target, delta * FADE_PER_SECOND)
	state.night_factor = _visibility
	# Etapa III deep sky (Milky Way + planets) rides on the same JD,
	# camera sphere and Sun/Moon state and on the evaluation above;
	# the layers are created lazily on the first active astronomical
	# frame, and classic/off/day never sample them at all.
	_update_deep_sky(source, jd, center, radius, snap or jump_now, delta)
	_update_constellations(source, jd, center, radius, snap or jump_now, delta)
	if renderer_kind == "off":
		visible = false
		return
	if renderer_kind == "standard":
		# Same one-time snap as the discs above (review fix3 P2): a
		# consumed DayLight time jump (`jump_now`) rebuilds the
		# fallback mesh at the jumped instant exactly once, instead
		# of leaving it throttled on the pre-jump basis/JD.
		_refresh_standard(source, jd, basis, center, radius, style, snap or jump_now)
		return
	transform = Transform3D(basis.scaled(Vector3.ONE * radius), center)
	visible = _built and _visibility > 0.002 and not stars_suppressed
	if mesh_instance != null:
		mesh_instance.visible = not solar_suppressed
	if not _built:
		return
	# Material handling separated from camera movement: the transform
	# above re-places every frame, but the uniforms are only evaluated
	# when one of their inputs actually changed (the per-material cache
	# in `_write_uniform` then still guards the real writes).
	if not _mat_valid or _mat_vis != _visibility or _mat_weather != source.weather \
			or _mat_style != state.style_preset or _mat_twinkle != state.twinkle_enabled \
			or _mat_star_limit != _star_mag_limit:
		_write_uniform(material, "visibility", _visibility)
		_write_uniform(material, "cloud_attenuation", _star_weather_att)
		_write_uniform(material, "mag_limit", _star_mag_limit)
		_write_uniform(material, "twinkle", state.twinkle_enabled)
		_write_uniform(material, "brightness_scale", float(style["brightness"]))
		_write_uniform(material, "size_scale", float(style["size"]))
		_write_uniform(material, "saturation", float(style["saturation"]))
		_mat_vis = _visibility
		_mat_weather = source.weather
		_mat_style = state.style_preset
		_mat_twinkle = state.twinkle_enabled
		_mat_star_limit = _star_mag_limit
		_mat_valid = true


## Host node for the top_level sky attachments (Sun/Moon discs and the
## Etapa III layers): this node's parent when there is one, else this
## node itself. Parenting under the star sphere would multiply the
## sphere's scaled/rotated transform into the layers' transforms and
## would hide them whenever the star sphere hides (review P1).
func _sky_host() -> Node:
	return get_parent() if get_parent() != null else self


## Creates the Milky Way layer on first active use (never in classic
## mode or with the "off" renderer). Like the Sun/Moon discs it is
## parented to _sky_host() with top_level = true, so its transform is
## the camera-centred sphere placement itself (parent transform never
## multiplied in, star-sphere visibility never hides it). The renderer
## kind is preset and marked resolved BEFORE add_child, so a forced
## "standard"/"off" never even creates the layer's ShaderMaterial in
## _ready (review P3).
func _ensure_milky_way_layer() -> void:
	if milky_way_layer != null:
		return
	milky_way_layer = MilkyWayLayer.new()
	milky_way_layer.renderer_kind = renderer_kind
	milky_way_layer.renderer_resolved = true
	milky_way_layer.top_level = true
	_sky_host().add_child(milky_way_layer)
	milky_way_layer.visible = false


## Creates the planet layer on first active use (see _sky_host()).
func _ensure_planet_layer() -> void:
	if planet_layer != null:
		return
	planet_layer = PlanetLayer.new()
	planet_layer.renderer_kind = renderer_kind
	planet_layer.renderer_resolved = true
	planet_layer.top_level = true
	_sky_host().add_child(planet_layer)
	planet_layer.visible = false


## Creates the constellation layer on first enabled use (see
## _sky_host()); with both constellation modes off it never exists and
## no catalog, mesh or texture is ever touched (Etapa IV zero-overhead
## contract, covered by tests/constellation_checks.gd).
func _ensure_constellation_layer() -> void:
	if constellation_layer != null:
		return
	constellation_layer = ConstellationLayer.new()
	constellation_layer.renderer_kind = renderer_kind
	constellation_layer.renderer_resolved = true
	constellation_layer.top_level = true
	_sky_host().add_child(constellation_layer)
	constellation_layer.visible = false


func _hide_constellation_layer() -> void:
	if constellation_layer != null:
		constellation_layer.hide_layer()


## One Etapa IV constellation frame: syncs the layer configuration
## from SkyState (the single preference source) and drives it with
## the smoothed star visibility and weather attenuation of the shared
## SkyVisibility evaluation. Classic mode, the "off" renderer and
## both-modes-off create nothing and sample nothing.
func _update_constellations(source: State, jd: float, center: Vector3, radius: float, snap_flag: bool, delta: float) -> void:
	if state == null or not state.is_astronomical() or renderer_kind == "off":
		_hide_constellation_layer()
		return
	var lines_on := state.constellation_lines_mode != "off" and not constellation_lines_suppressed
	var art_on := state.constellation_art_mode != "off" and not constellation_art_suppressed
	if not lines_on and not art_on:
		_hide_constellation_layer()
		return
	_ensure_constellation_layer()
	constellation_layer.set_lines_mode("off" if constellation_lines_suppressed else state.constellation_lines_mode)
	constellation_layer.set_art_mode("off" if constellation_art_suppressed else state.constellation_art_mode)
	constellation_layer.set_style(state.constellation_style)
	constellation_layer.set_catalog_scope(state.constellation_scope)
	constellation_layer.set_selected(state.constellation_selected)
	constellation_layer.set_highlighted(constellation_highlighted)
	constellation_layer.set_sphere(center, radius)
	constellation_layer.update_constellations(jd, state.latitude_deg, state.longitude_deg,
		_visibility, _star_weather_att, snap_flag, delta)


## Constellation API for the explorer stage (IV-C) and captures: writes
## go to SkyState (the preference source refresh() syncs from) and to
## the layer immediately when it exists. Selecting does not create the
## layer by itself -- it materializes on the next enabled frame.
func set_constellation_lines_mode(mode: String) -> void:
	if state != null:
		state.constellation_lines_mode = mode if mode in SkyState.CONSTELLATION_LINE_MODES else "off"
	if constellation_layer != null:
		constellation_layer.set_lines_mode(state.constellation_lines_mode if state != null else mode)


func set_constellation_art_mode(mode: String) -> void:
	if state != null:
		state.constellation_art_mode = mode if mode in SkyState.CONSTELLATION_ART_MODES else "off"
	if constellation_layer != null:
		constellation_layer.set_art_mode(state.constellation_art_mode if state != null else mode)


func set_constellation_style(value: String) -> void:
	if state != null:
		var key := value.to_upper()
		state.constellation_style = key if key in SkyState.MOON_STYLES else "B"
	if constellation_layer != null:
		constellation_layer.set_style(state.constellation_style if state != null else value)


func set_constellation_scope(value: String) -> void:
	if state != null:
		state.constellation_scope = value if value in SkyState.CONSTELLATION_SCOPES else "kids"
	if constellation_layer != null:
		constellation_layer.set_catalog_scope(state.constellation_scope if state != null else value)


## Explorer entry (IV-E reselect performance): compiles the artwork
## shader once, cheaply, before the first constellation pick needs it.
## Only in the astronomical shader renderer; never at game start.
func warm_up_constellation_art() -> void:
	if state == null or not state.is_astronomical() or renderer_kind != "shader":
		return
	_ensure_constellation_layer()
	constellation_layer.warm_up_art()


func set_constellation_selected(id: String) -> void:
	if state != null:
		var key := id.strip_edges()
		state.constellation_selected = "" if key.to_lower() in ["none", "off", ""] else key
	if constellation_layer != null:
		constellation_layer.set_selected(state.constellation_selected if state != null else id)


## Line-only highlight for the explorer's star picks (review P2 #6):
## stored here (the explorer owns the tap outcome), forwarded to the
## layer immediately when it exists and synced every enabled frame.
func set_constellation_highlighted(id: String) -> void:
	var key := id.strip_edges()
	constellation_highlighted = "" if key.to_lower() in ["none", "off", ""] else key
	if constellation_layer != null:
		constellation_layer.set_highlighted(constellation_highlighted)


## Queues the top_level attachments this sky added under its host
## (Sun/Moon discs, Milky Way and planet layers) for deletion when
## the star sphere leaves the tree, so siblings never leak into the
## host. queue_free (not remove_child/free) because the host is
## busy removing this node when _exit_tree runs; the deferred free
## also settles cleanly if the host itself is being freed. Attachments
## parented under this node itself (no host parent) are left to the
## normal child-freeing cascade.
func _exit_tree() -> void:
	if get_parent() == null:
		return
	for attachment in [moon_instance, sun_instance, milky_way_layer, planet_layer, constellation_layer]:
		if attachment == null or not is_instance_valid(attachment):
			continue
		var host: Node = attachment.get_parent()
		if host != null and host != self:
			attachment.queue_free()
	moon_instance = null
	sun_instance = null
	milky_way_layer = null
	planet_layer = null
	constellation_layer = null
	_bodies_built = false


## Hides both deep layers without sampling anything (classic, "off",
## or a layer whose environment visibility reached zero).
func _hide_deep_layers() -> void:
	if milky_way_layer != null:
		milky_way_layer.visible = false
		if milky_way_layer.mesh_instance != null:
			milky_way_layer.mesh_instance.visible = false
	if planet_layer != null:
		planet_layer.hide_layer()


## One Etapa III deep-sky frame: smooth the Milky Way visibility
## toward the shared SkyVisibility result refresh() already evaluated
## this frame (snap/jump land at once) and drive whichever layers
## exist or become active. In classic mode or with the "off" renderer
## nothing is created or sampled.
func _update_deep_sky(source: State, jd: float, center: Vector3, radius: float, snap_flag: bool, delta: float) -> void:
	if state == null or not state.is_astronomical() or renderer_kind == "off":
		_sky_vis = {}
		_moon_wash = 0.0
		_mw_vis = 0.0
		_hide_deep_layers()
		return
	# _sky_vis / _moon_wash were evaluated once by refresh() above.
	var mw_target := float(_sky_vis.get("milky_way_visibility", 0.0)) if state.milky_way_enabled else 0.0
	if snap_flag or not smooth:
		_mw_vis = mw_target
	elif delta > 0.0:
		_mw_vis = move_toward(_mw_vis, mw_target, delta * FADE_PER_SECOND)
	if state.milky_way_enabled and (mw_target > 0.003 or _mw_vis > 0.003):
		_ensure_milky_way_layer()
	if milky_way_layer != null:
		if state.milky_way_enabled and _mw_vis > 0.003:
			milky_way_layer.set_sphere(center, radius)
			milky_way_layer.select_variant(state.effective_milky_way_variant())
			var moon_glare := 0.0 if moon_alt_deg <= 0.0 else clampf(_moon_wash, 0.0, 1.0)
			milky_way_layer.set_moon_context(moon_dir, moon_glare)
			milky_way_layer.update_layer(jd, state.latitude_deg, state.longitude_deg, _mw_vis, snap_flag)
			if milkyway_suppressed:
				milky_way_layer.visible = false
				if milky_way_layer.mesh_instance != null:
					milky_way_layer.mesh_instance.visible = false
		else:
			milky_way_layer.visible = false
			if milky_way_layer.mesh_instance != null:
				milky_way_layer.mesh_instance.visible = false
	var planet_env := float(_sky_vis.get("planet_visibility", 0.0)) if state.planets_enabled else 0.0
	if state.planets_enabled and planet_env > 0.003:
		_ensure_planet_layer()
	if planet_layer != null:
		if state.planets_enabled and planet_env > 0.003:
			var style: Dictionary = STYLE_PARAMS.get(state.style_preset, STYLE_PARAMS["storybook"])
			planet_layer.style_brightness = float(style["brightness"])
			planet_layer.style_size = float(style["size"])
			planet_layer.set_sphere(center, radius)
			planet_layer.update_planets(jd, state.latitude_deg, state.longitude_deg, planet_env,
				float(_sky_vis.get("planet_mag_limit", -30.0)), sun_dir, moon_dir,
				moon_alt_deg, moon_k, SUN_REAL_RADIUS_RAD, moon_angular_radius_rad(), snap_flag)
			if planets_suppressed:
				# Ephemeris stays live (descriptors for the
				# telescope discs); only the stylized glow quads
				# hide, every frame so nothing flickers back.
				planet_layer.visible = false
				if planet_layer.mesh_instance != null:
					planet_layer.mesh_instance.visible = false

		else:
			planet_layer.hide_layer()


## Uniform sky-object descriptors for the planetarium stage (IV) and
## diagnostics: {id, kind, body_key, name_key, ra_deg, dec_deg, alt_deg,
## az_deg, dir, vmag, visible, color_rgb, epoch, ra_j2000_deg,
## dec_j2000_deg}. `ra_deg`/`dec_deg` are ALWAYS the equinox of date
## ("epoch": "date") for planets, stars, Sun and Moon alike; the
## J2000 pair rides along where it exists. Planets come from the live
## planet layer (visible ones only, of-date RA/Dec from the
## ephemeris, and only while the layer itself is shown); with
## include_stars the bright catalog stars (of-date RA/Dec via
## SkyMath.precession_matrix_j2000_to_date, capped by max_star_mag
## and the live SkyVisibility star limit) and the Sun/Moon above the
## horizon join them. Read-only: calling this never samples
## ephemerides or writes uniforms. Classic mode and the "off"
## renderer return nothing, and a hidden planet layer never reports
## planets (hide_layer() also clears its live state).
func visible_sky_objects(include_stars := false, max_star_mag := 2.5) -> Array:
	var out: Array = []
	if state == null or not state.is_astronomical() or renderer_kind == "off":
		return out
	# Gated on the layer existing, not its node visibility: the
	# telescope suppresses the glow quads (planets_suppressed)
	# while still consuming the live ephemeris descriptors.
	if planet_layer != null:
		for entry in planet_layer.live_planets():
			var planet: Dictionary = entry
			out.append({
				"id": str(planet.get("id", "")),
				"kind": "planet",
				"body_key": str(planet.get("body_key", "")),
				"name_key": str(planet.get("body_key", "")),
				"ra_deg": float(planet.get("ra_deg", 0.0)),
				"dec_deg": float(planet.get("dec_deg", 0.0)),
				"epoch": "date",
				"ra_j2000_deg": float(planet.get("ra_j2000_deg", planet.get("ra_deg", 0.0))),
				"dec_j2000_deg": float(planet.get("dec_j2000_deg", planet.get("dec_deg", 0.0))),
				"alt_deg": float(planet.get("alt_deg", 0.0)),
				"az_deg": float(planet.get("az_deg", 0.0)),
				"dir": planet.get("dir", Vector3.ZERO),
				"vmag": float(planet.get("vmag", 0.0)),
				"visible": true,
				"color_rgb": planet.get("color_rgb", Color.WHITE),
			})
	# Etapa IV constellations (only while the layer exists, i.e. a mode
	# is enabled): uniform descriptors from the layer, appended after
	# the planets and before the stars (tap priority in IV-C sorts by
	# kind/radius, not by list position).
	if constellation_layer != null:
		for descriptor in constellation_layer.constellation_descriptors():
			out.append(descriptor)
	if include_stars and _has_basis:
		if sun_alt_deg > 0.0:
			out.append(_body_descriptor("sun", sun_dir, -26.74, Color(1.0, 0.95, 0.85)))
		if moon_alt_deg > 0.0:
			var moon_vmag := -12.6 + 2.5 * log(1.0 / maxf(moon_k, 0.015)) / log(10.0)
			var moon_desc := _body_descriptor("moon", moon_dir, moon_vmag, Color(0.92, 0.94, 0.97))
			# The shared cover decision rides along so the picker can
			# skip this Moon while the atlas keeps offering it
			# (review P2-2).
			moon_desc["covered_by_sun"] = moon_covered_by_sun()
			out.append(moon_desc)
		if catalog != null and catalog.star_count() > 0 and _visibility > 0.002:
			var style: Dictionary = STYLE_PARAMS.get(state.style_preset, STYLE_PARAMS["storybook"])
			var threshold := minf(max_star_mag, _star_mag_limit)
			var prec := SkyMath.precession_matrix_j2000_to_date(_last_jd + SkyMath.TT_MINUS_UTC_SECONDS / 86400.0)
			var count: int = catalog.count_below(threshold)
			for i in count:
				var vec: Vector3 = catalog.vectors[i]
				var dir: Vector3 = _last_basis * vec
				var altaz := SkyMath.world_dir_to_alt_az(dir)
				if altaz.x <= 0.0:
					continue
				var vec_date: Vector3 = (prec * vec).normalized()
				var hr_id := int(catalog.hr_ids[i])
				out.append({
					"id": "star:hr%d" % hr_id,
					"kind": "star",
					"body_key": "hr%d" % hr_id,
					"name_key": "hr%d" % hr_id,
					"ra_deg": fposmod(rad_to_deg(atan2(vec_date.y, vec_date.x)), 360.0),
					"dec_deg": rad_to_deg(asin(clampf(vec_date.z, -1.0, 1.0))),
					"epoch": "date",
					"ra_j2000_deg": fposmod(rad_to_deg(atan2(vec.y, vec.x)), 360.0),
					"dec_j2000_deg": rad_to_deg(asin(clampf(vec.z, -1.0, 1.0))),
					"alt_deg": rad_to_deg(altaz.x),
					"az_deg": rad_to_deg(altaz.y),
					"dir": dir.normalized(),
					"vmag": float(catalog.magnitudes[i]),
					"visible": true,
					"color_rgb": SkyMath.bv_to_color(float(catalog.bv_values[i]), float(style["saturation"])),
				})
	return out


## Whether the Sky Explorer entry may show (Etapa IV-C): the
## astronomical sky is on, the renderer can draw it and there is
## something to look at right now - star visibility past the fade
## floor (the same 0.002 the descriptors use), or the Moon or the
## Sun above the horizon, so the Planetarium also opens by day
## (astronomical sky only, Sun or Moon up). Classic mode and the
## "off" renderer always refuse. Cheap reads of already-sampled
## state: no ephemeris work, safe per frame.
func explorer_available() -> bool:
	if state == null or not state.is_astronomical() or renderer_kind == "off":
		return false
	return _visibility > 0.02 or moon_alt_deg > 0.0 or sun_alt_deg > 0.0


## Sun/Moon descriptor in the uniform shape: ra_deg/dec_deg are the
## equinox of date (the celestial Basis without precession inverted),
## the J2000 pair comes from inverting the full refresh Basis
## (which carries precession).
func _body_descriptor(key: String, dir: Vector3, vmag: float, tint: Color) -> Dictionary:
	var altaz := SkyMath.world_dir_to_alt_az(dir)
	var unit := dir.normalized()
	var eq_j2000: Vector3 = _last_basis.inverse() * unit
	var celestial := SkyMath.celestial_to_world_basis(
		SkyMath.lst_rad(_last_jd, state.longitude_deg), deg_to_rad(state.latitude_deg))
	var eq_date: Vector3 = celestial.inverse() * unit
	return {
		"id": key,
		"kind": key,
		"body_key": key,
		"name_key": key,
		"ra_deg": fposmod(rad_to_deg(atan2(eq_date.y, eq_date.x)), 360.0),
		"dec_deg": rad_to_deg(asin(clampf(eq_date.z, -1.0, 1.0))),
		"epoch": "date",
		"ra_j2000_deg": fposmod(rad_to_deg(atan2(eq_j2000.y, eq_j2000.x)), 360.0),
		"dec_j2000_deg": rad_to_deg(asin(clampf(eq_j2000.z, -1.0, 1.0))),
		"alt_deg": rad_to_deg(altaz.x),
		"az_deg": rad_to_deg(altaz.y),
		"dir": unit,
		"vmag": vmag,
		"visible": true,
		"color_rgb": tint,
	}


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
## hidden <-> visible crossing; throttled movement rebuilds also fire
## when the twilight visibility grows past the built level or the
## magnitude limit steps >= 0.35 mag (even at a frozen JD, where the
## drift trigger alone would leave a near-empty first build in place).
## The twilight fade itself rides on the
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
	var mag_limit: float = _star_mag_limit
	var target_visible := _visibility > 0.002
	var now := Time.get_ticks_msec()
	var since_rebuild := now - _std_last_rebuild_msec
	# Entering/leaving the telescope's constant-pixel mode is a hard
	# trigger: the first telescope frame must not wait out the 250 ms
	# throttle with angular-size quads (a white blowout at ~1 deg FOV).
	var hard := snap or not _std_built or state.style_preset != _std_built_style or weather != _std_built_weather or absf(radius - _std_built_radius) > 0.5 or target_visible != _std_was_visible \
		or star_pixel_mode != _std_px_mode_built
	# Pure time throttle for movement rebuilds: no per-frame jump trigger
	# (a 5-minute season_auto moves 2.77 degrees per 25 ms frame and must
	# not rebuild every frame — the basis delta below carries the motion).
	var drift_deg := absf(jd - _std_built_jd) * 360.9856 if _std_built else 0.0
	# Movement rebuilds ride on the sidereal drift, on twilight growth
	# past the built visibility and on magnitude-limit steps — all
	# three still throttled to one rebuild per 250 ms, so at fast
	# clocks the JD leaping degrees per frame (and the SkyVisibility
	# limit swinging with the moving Moon) cannot punch a rebuild
	# every frame. The growth trigger matters at a frozen JD (a
	# paused-clock twilight ramp): the first visible build can bake
	# an almost-empty mesh at visibility ~0.003 (per-star alpha under
	# the 0.004 discard), and only the fade multiplier on the material
	# is capped at the built level — without a rebuild trigger the
	# sky would stay empty while _visibility completes its ramp.
	# Phase/weather/style changes are hard triggers above.
	var vis_grew := _std_built and (_visibility > _std_built_vis + 0.04 \
		or (_std_built_vis < 0.05 and _visibility >= 0.05))
	var limit_changed := _std_built and absf(mag_limit - _std_built_mag_limit) >= 0.35
	# Low twilight targets never satisfy vis_grew (e.g. a ~0.037 target
	# from a first build at ~0.003 stays under both the +0.04 growth and
	# the 0.05 crossing), so an empty first build would stay empty for
	# the whole ramp. Rebuild an empty mesh once visibility reaches a
	# level where bright stars pass the per-star alpha discard — but
	# only when an input actually changed since that empty build: at a
	# fixed JD in rain the target can stay below the discard level for
	# good (max per-star alpha still under 0.004), and re-testing the
	# same empty build every 250 ms would spin forever (review 4 P3).
	var empty_rebuild := not _std_has_surface and _visibility >= 0.005 \
		and (_visibility > _std_built_vis + 0.002 \
		or (_std_built_mag_limit >= 0.0 and mag_limit > _std_built_mag_limit + 0.05))
	var movement_due := _std_built and since_rebuild >= 250 \
		and (drift_deg >= 0.25 or vis_grew or limit_changed or empty_rebuild \
			or (star_pixel_mode and absf(_star_px_vfov_deg - _std_px_vfov_built) > 0.75))
	if hard or movement_due:
		var built_mesh := build_standard_mesh(basis, radius, _visibility, mag_limit, _star_weather_att, float(style["size"]), float(style["saturation"]), star_pixel_mode, _star_px_viewport_h, _star_px_vfov_deg)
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
		_std_px_mode_built = star_pixel_mode
		_std_px_vfov_built = _star_px_vfov_deg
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
	visible = target_visible and _std_has_surface and not stars_suppressed
	if mesh_instance != null:
		mesh_instance.visible = not solar_suppressed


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
	if absf(_star_mag_limit - _std_built_mag_limit) >= 0.35:
		return true
	# Only the sidereal turn of the sphere itself counts (0.25 degrees);
	# camera orientation is irrelevant thanks to the tangent quads.
	return absf(jd - _std_built_jd) * 360.9856 >= 0.25


## Fallback sky brightness for sources without a DayLight sample (bare
## WorldState tests): discrete phase mapping matching the II-C keyframe
## twilight factors inverted (day 1.0, morning 0.75, evening 0.5,
## night 0.0). Live play always feeds the continuous sample instead.
static func sky_brightness_for_phase(phase: String) -> float:
	match phase:
		"day":
			return 1.0
		"morning":
			return 0.75
		"night":
			return 0.0
		_:
			return 0.5


## Sky colour at an altitude: the horizon colour at the horizon
## blending to the top colour by ~18 degrees (measured against the
## rendered procedural-sky gradient in the polish captures: at
## 13 degrees the rendered sky is already ~80 % top colour). Used
## for the Moon's dark limb, which must carry the sky colour behind
## it instead of near-black.
static func sky_color_at_alt(sky_top_value: Color, sky_horizon_value: Color, alt_deg: float) -> Color:
	return sky_horizon_value.lerp(sky_top_value, smoothstep(0.0, 18.0, alt_deg))


## Discrete sky colours per phase for sources without a DayLight
## sample (bare WorldState tests): the DayLight keyframe tops/horizons.
static func fallback_sky_for_phase(phase: String) -> Array:
	match phase:
		"evening":
			return [Color("46598c"), Color("c99f9d")]
		"night":
			return [Color("0c1830"), Color("1e3150")]
		"morning":
			return [Color("7e97c6"), Color("f0b294")]
		_:
			return [Color("86b6e4"), Color("dcebf0")]


## Dark-limb colour of the Moon (polish pass), shared by the fallback
## bake and mirrored constant-for-constant in moon_disc.gdshader: the
## sky colour at the Moon altitude at 0.94x by night rising to 1.0x by
## day, plus a faint earthshine ghost of the surface (strongest on the
## dark side at night, fading toward the terminator and by day), times
## a very weak rim darkening (<= 10 % at the very edge) so the disc
## just separates from the sky. `surf` is the contrast-mapped surface
## colour, `lit` the terminator smoothstep, `rim` 0..1 at the edge.
static func moon_dark_color(sky_color_value: Color, surf: Color, lit: float, day_mix: float, rim: float) -> Color:
	var f := 0.94 + 0.06 * clampf(day_mix, 0.0, 1.0)
	var ghost := 0.07 * (1.0 - clampf(lit, 0.0, 1.0)) * (1.0 - 0.85 * clampf(day_mix, 0.0, 1.0))
	# The CPU surface sample is sRGB-encoded while the shader's is
	# already linear (source_color); linearize here so the ghost
	# strength matches the shader's.
	var sl := surf.srgb_to_linear()
	var rim_f := 1.0 - 0.10 * clampf(rim, 0.0, 1.0) * (1.0 - 0.7 * clampf(day_mix, 0.0, 1.0))
	return Color(
		(sky_color_value.r * f + (sl.r * 0.30 + 0.010) * ghost) * rim_f,
		(sky_color_value.g * f + (sl.g * 0.36 + 0.013) * ghost) * rim_f,
		(sky_color_value.b * f + (sl.b * 0.50 + 0.020) * ghost) * rim_f,
		sky_color_value.a)


## Sky colour behind the Moon right now: the fed DayLight colours at
## the Moon's altitude, or a brightness-blended night/day pair for
## bare sources that only pass sky_brightness.
func _moon_sky_color() -> Color:
	if _body_sky_valid:
		return sky_color_at_alt(_body_sky_top, _body_sky_horizon, moon_alt_deg)
	var b := clampf(_body_sky_brightness, 0.0, 1.0)
	var top := Color("0c1830").lerp(Color("86b6e4"), b)
	var horizon := Color("1e3150").lerp(Color("dcebf0"), b)
	return sky_color_at_alt(top, horizon, moon_alt_deg)


func _current_moon_style() -> String:
	return str(state.moon_style) if state != null else "C"


static func moon_style_scale(style: String) -> float:
	return MOON_STYLE_SCALE.get(style.to_upper(), 1.0)


static func moon_style_contrast(style: String) -> float:
	return MOON_STYLE_CONTRAST.get(style.to_upper(), 1.0)


## Apparent Moon semidiameter in radians for the configured style (the
## mean real semidiameter, scaled by the A/B/C variant).
func moon_angular_radius_rad() -> float:
	var style := state.moon_style if state != null else "C"
	return MOON_REAL_RADIUS_RAD * moon_style_scale(style) * moon_size_multiplier


## Apparent Sun semidiameter in radians: exactly the drawn
## Moon semidiameter at every altitude (user decision: the
## Sun takes the Moon's storybook size in the ordinary sky so
## a pre-reader finds it by day; same style scale, no horizon
## swell - only the colour still warms near the horizon).
## Real visibility and the solar telescope keep the true
## angular sizes.
func sun_angular_radius_rad() -> float:
	return moon_angular_radius_rad()


## Orthonormal tangent-frame Basis for a sky direction: local +X screen
## right, +Y the projected world up, +Z toward the observer (the camera).
## A QuadMesh in this frame faces the camera at any pitch (the zenith
## itself is the only degenerate case, answered with +X as right).
static func body_basis(dir: Vector3) -> Basis:
	var toward := -dir.normalized()
	var right := Vector3.UP.cross(toward)
	if right.length() < 1e-6:
		right = Vector3.RIGHT
	else:
		right = right.normalized()
	var up := toward.cross(right).normalized()
	return Basis(right, up, toward)


## Direction to the Sun in the Moon quad frame (x right, y up, z toward
## the observer). All phase geometry (terminator, crescent orientation)
## follows from this one vector.
static func moon_sun_local_for(moon_dir_value: Vector3, sun_dir_value: Vector3) -> Vector3:
	var frame := body_basis(moon_dir_value)
	return Vector3(frame.x.dot(sun_dir_value), frame.y.dot(sun_dir_value), frame.z.dot(sun_dir_value)).normalized()


static func _wrap180_deg(angle_deg: float) -> float:
	var wrapped := fposmod(angle_deg + 180.0, 360.0) - 180.0
	return 180.0 if wrapped == -180.0 else wrapped


static func _angle_lerp_deg(a: float, b: float, t: float) -> float:
	return a + _wrap180_deg(b - a) * t


## Explicit moonlight multiplier for the II-C DayLight hook (0..1; the
## glint and disc brightness read it through effective_moon_light()).
func set_moon_light(strength: float) -> void:
	_moon_light_input = clampf(strength, 0.0, 1.0)


## Moonlight strength in effect: the explicit DayLight input when set,
## otherwise the local law — illuminated fraction scaled by darkness.
func effective_moon_light() -> float:
	if _moon_light_input >= 0.0:
		return _moon_light_input
	return clampf(moon_k, 0.0, 1.0) * clampf(1.0 - _body_sky_brightness, 0.0, 1.0)


## Water-glint strength law (II-E), pure and testable: zero below the
## horizon and by day (sky_brightness > 0.65), scaled by the Moonlit
## phase factor (0.15..1 from k, or the DayLight input), softening near
## the horizon, killed by fog, damped in rain and snow, and reduced to a
## faint matte sheen on winter ice. `frozen` mirrors the winter water
## colours in scenery.gd.
static func moon_glint_strength(moon_alt_deg_value: float, phase_factor: float, sky_brightness: float, weather: String, frozen: bool) -> float:
	if moon_alt_deg_value < 0.5 or sky_brightness > 0.65:
		return 0.0
	var night_factor := clampf((0.65 - sky_brightness) / 0.65, 0.0, 1.0)
	var alt_factor := smoothstep(0.5, 12.0, moon_alt_deg_value) * (1.0 - 0.45 * smoothstep(55.0, 80.0, moon_alt_deg_value))
	var weather_factor := 1.0
	match weather:
		"rain":
			weather_factor = 0.08
		"fog":
			weather_factor = 0.0
		"snow":
			weather_factor = 0.35
	var strength := night_factor * alt_factor * clampf(phase_factor, 0.0, 1.0) * weather_factor
	if frozen:
		strength *= 0.25
	return clampf(strength, 0.0, 1.0)


## Live glint state for world_view: strength plus the ice factor for the
## shader. The shader-free standard renderer (PowerVR) gets no glint at
## all — a textured strip would cost a rebake per phase change for a
## sheen the analytic pass gives for free where shaders are safe.
func moon_glint_state(frozen: bool) -> Dictionary:
	var phase_factor := _moon_light_input if _moon_light_input >= 0.0 else 0.15 + 0.85 * clampf(moon_k, 0.0, 1.0)
	var strength := 0.0
	if state != null and state.is_astronomical() and renderer_kind == "shader":
		strength = moon_glint_strength(moon_alt_deg, phase_factor, _body_sky_brightness, _body_weather, frozen)
	return {"strength": strength, "ice": 1.0 if frozen else 0.0, "moon_dir": moon_dir}


## One SunMoon evaluation pair for the interpolation bracket.
func _sample_bodies(jd_value: float, lat: float, lon: float) -> Dictionary:
	body_samples += 1
	var sun = SunMoon.sun_state(jd_value, lat, lon)
	var moon = SunMoon.moon_state(jd_value, lat, lon)
	return {
		"jd": jd_value,
		"sun_dir": sun["dir"], "moon_dir": moon["dir"],
		"sun_alt": float(sun["alt_apparent_deg"]), "moon_alt": float(moon["alt_apparent_deg"]),
		"sun_az": float(sun["az_deg"]), "moon_az": float(moon["az_deg"]),
		"k": float(moon["k"]), "elong": float(moon["elongation_deg"]),
		"chiq": float(moon["bright_limb_rel_vertical_deg"]), "q": float(moon["q_deg"]),
	}


## Interpolates one bracket of body samples into the live state. The
## bright-limb screen angle is atan2 of the Sun direction in the quad
## frame; against SunMoon it satisfies screen = -(chi - q) (the probe in
## tests/astronomy_checks.gd pins this relation at several instants).
func _interp_bodies(a: Dictionary, b: Dictionary, t: float) -> void:
	sun_dir = (a["sun_dir"] as Vector3).slerp(b["sun_dir"], t).normalized()
	moon_dir = (a["moon_dir"] as Vector3).slerp(b["moon_dir"], t).normalized()
	sun_alt_deg = lerpf(float(a["sun_alt"]), float(b["sun_alt"]), t)
	moon_alt_deg = lerpf(float(a["moon_alt"]), float(b["moon_alt"]), t)
	sun_az_deg = fposmod(_angle_lerp_deg(float(a["sun_az"]), float(b["sun_az"]), t), 360.0)
	moon_az_deg = fposmod(_angle_lerp_deg(float(a["moon_az"]), float(b["moon_az"]), t), 360.0)
	moon_k = clampf(lerpf(float(a["k"]), float(b["k"]), t), 0.0, 1.0)
	moon_elong_deg = lerpf(float(a["elong"]), float(b["elong"]), t)
	moon_chi_minus_q = _wrap180_deg(_angle_lerp_deg(float(a["chiq"]), float(b["chiq"]), t))
	moon_q_deg = fposmod(_angle_lerp_deg(float(a["q"]), float(b["q"]), t), 360.0)
	moon_sun_local = moon_sun_local_for(moon_dir, sun_dir)
	moon_bright_limb_screen_deg = rad_to_deg(atan2(moon_sun_local.x, moon_sun_local.y))


## Advances the Sun/Moon state to an instant. Ephemerides are sampled
## at most once per BODY_MIN_INTERVAL_MSEC of real time (a lookahead
## pair whose bracket widens to cover one real interval under fast
## clocks); between samples the directions slerp, so no per-frame
## ephemeris runs. `snap` (tests/captures) and time jumps (backwards
## JD, >1h from the last sample) sample exactly at the instant.
## Placement runs when the body nodes exist (refresh supplies
## center/radius first).
func update_bodies(jd_utc: float, lat: float, lon: float, sky_brightness: float, weather: String, snap := false, sky_top := Color(0, 0, 0, 0), sky_horizon := Color(0, 0, 0, 0)) -> void:
	_body_sky_brightness = clampf(sky_brightness, 0.0, 1.0)
	_body_weather = weather
	if sky_top.a > 0.0:
		_body_sky_top = sky_top
		_body_sky_horizon = sky_horizon
		_body_sky_valid = true
	else:
		_body_sky_valid = false
	var prev_jd := float(_prev_body.get("jd", jd_utc))
	var jump := snap or _prev_body.is_empty() or _next_body.is_empty() or jd_utc < prev_jd \
		or not is_finite(_body_last_sample_jd) or absf(jd_utc - _body_last_sample_jd) > BODY_JUMP_JD
	var due := Time.get_ticks_msec() - _body_last_sample_msec >= BODY_MIN_INTERVAL_MSEC
	if jump or due:
		var span_jd := BODY_SAMPLE_INTERVAL_JD
		if not jump and is_finite(_body_last_sample_jd):
			span_jd = maxf(span_jd, absf(jd_utc - _body_last_sample_jd) + BODY_SAMPLE_INTERVAL_JD)
		_prev_body = _sample_bodies(jd_utc, lat, lon)
		_next_body = _prev_body if snap else _sample_bodies(jd_utc + span_jd, lat, lon)
		_body_last_sample_msec = Time.get_ticks_msec()
		_body_last_sample_jd = jd_utc
	var span := float(_next_body["jd"]) - float(_prev_body["jd"])
	var t := clampf((jd_utc - float(_prev_body["jd"])) / span, 0.0, 1.0) if span > 0.0 else 0.0
	_interp_bodies(_prev_body, _next_body, t)
	body_updates += 1
	if state != null and state.is_astronomical() and renderer_kind != "off":
		_ensure_bodies()
		_place_bodies()


## Creates the two body quads on first use (lazy: classic mode and the
## "off" renderer never reach this). They are top_level (placement in
## world space regardless of the star sphere's rotating/scaled parent)
## and parented to this node's parent when there is one: the star
## sphere node hides itself by day, and a hidden parent would hide the
## discs too even though the daytime Moon (and Sun) must stay visible.
func _ensure_bodies() -> void:
	if _bodies_built:
		return
	if _body_quad == null:
		_body_quad = QuadMesh.new()
		_body_quad.size = Vector2(2, 2)
	var host: Node = _sky_host()
	moon_instance = MeshInstance3D.new()
	moon_instance.mesh = _body_quad
	moon_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	moon_instance.top_level = true
	host.add_child(moon_instance)
	sun_instance = MeshInstance3D.new()
	sun_instance.mesh = _body_quad
	sun_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sun_instance.top_level = true
	host.add_child(sun_instance)
	_bodies_built = true
	_apply_body_renderer()


## Applies the material of the active renderer kind to the body quads,
## creating that kind's materials on first use only.
func _apply_body_renderer() -> void:
	if moon_instance == null or sun_instance == null:
		return
	if renderer_kind == "shader":
		if moon_material == null:
			moon_material = ShaderMaterial.new()
			moon_material.shader = MoonDiscShader
			moon_material.set_shader_parameter("surface_texture", MoonSurfaceTexture)
			moon_material.render_priority = 2
			if _moon_hires_on:
				set_moon_telescope_texture(true)
		if sun_material == null:
			sun_material = ShaderMaterial.new()
			sun_material.shader = SunDiscShader
			sun_material.render_priority = 2
			_write_uniform(sun_material, "disc_frac", 1.0 / SUN_GLOW_EXTENT)
		moon_instance.material_override = moon_material
		sun_instance.material_override = sun_material
	elif renderer_kind == "standard":
		if _moon_std_material == null:
			_moon_std_material = _make_moon_std_material()
		if _sun_std_material == null:
			_sun_std_material = _make_sun_std_material()
		moon_instance.material_override = _moon_std_material
		sun_instance.material_override = _sun_std_material
	else:
		moon_instance.material_override = null
		sun_instance.material_override = null


func _hide_bodies() -> void:
	if is_instance_valid(moon_instance):
		moon_instance.visible = false
	if is_instance_valid(sun_instance):
		sun_instance.visible = false


## Visible body quads right now (0, 1 or 2; the +2 draw-call budget).
func visible_body_count() -> int:
	var count := 0
	if is_instance_valid(moon_instance) and moon_instance.visible:
		count += 1
	if is_instance_valid(sun_instance) and sun_instance.visible:
		count += 1
	return count


## Lambert-style sphere shading shared by the fallback texture builder
## (the moon shader carries the same curve). p is a quad point in
## [-1, 1]^2 inside the disc; sun_local is the Sun direction in the quad
## frame. The lit fraction over the disc equals SunMoon's k exactly.
static func moon_illumination_at(p: Vector2, sun_local: Vector3) -> float:
	var r2 := p.dot(p)
	if r2 > 1.0:
		return 0.0
	var n := Vector3(p.x, p.y, sqrt(1.0 - r2))
	return pow(clampf(n.dot(sun_local), 0.0, 1.0), 0.55) * 1.3


## The one near-new-Moon cover decision (review P2-2): a Moon with
## illuminated fraction under ~1% drawn at the enlarged storybook
## size would swallow the whole Sun disc where the two overlap -
## e.g. right after leaving the eclipse filtered view, where the
## child would see no Sun at all. Only in that overlap is the Moon
## hidden: not drawn here, not pickable by a sky tap, no marker.
## The atlas still offers it. Sun strength is the same shared
## SkyVisibility value the draw path uses.
func moon_covered_by_sun() -> bool:
	if moon_k >= 0.01 or sun_suppressed or solar_suppressed:
		return false
	if moon_dir.length_squared() <= 0.000001 or sun_dir.length_squared() <= 0.000001:
		return false
	if SkyVisibility.sun_disc_strength(sun_alt_deg, _body_weather, _body_sky_brightness) <= 0.015:
		return false
	var sep_rad := moon_dir.normalized().angle_to(sun_dir.normalized())
	return sep_rad < moon_angular_radius_rad() + sun_angular_radius_rad()


## Places both discs on the camera-centred sky sphere (just inside the
## star radius, so terrain occludes them and the Moon still covers the
## stars), applies horizon extinction/warmth and the day fade, and feeds
## the fallback texture only when the phase geometry actually moved.
func _place_bodies() -> void:
	if moon_instance == null or sun_instance == null:
		return
	var astronomical := state != null and state.is_astronomical() and renderer_kind != "off"
	var radius := _bodies_radius if _bodies_radius > 0.0 else 180.0
	var center := _bodies_center
	# Moon: faint by day (sky brightness), gone below the horizon, hazed
	# by weather, warming and dimming toward the horizon line.
	var sun_strength := SkyVisibility.sun_disc_strength(sun_alt_deg, _body_weather, _body_sky_brightness)
	var sun_core_strength := SkyVisibility.sun_core_strength(sun_alt_deg, _body_weather)
	var moon_alpha := SkyVisibility.moon_disc_strength(moon_alt_deg, _body_weather, _body_sky_brightness)
	var moon_warm := clampf(1.0 - smoothstep(0.0, 16.0, moon_alt_deg), 0.0, 1.0)
	# Review P3-11 + P2-2: the near-new Moon cover decision is
	# shared (moon_covered_by_sun) by drawing, picking and markers.
	var moon_new_cover := moon_covered_by_sun()
	moon_instance.visible = astronomical and moon_alpha > 0.015 and not solar_suppressed and not moon_new_cover
	if moon_instance.visible:
		var dist := radius * 0.98
		var half := tan(moon_angular_radius_rad()) * dist
		var basis := body_basis(moon_dir).scaled(Vector3.ONE * half)
		moon_instance.global_transform = Transform3D(basis, center + moon_dir * dist)
		var sky_at_moon := _moon_sky_color()
		if renderer_kind == "shader" and moon_material != null:
			_write_uniform(moon_material, "sun_dir_local", moon_sun_local)
			# Raw components on purpose: the Compatibility renderer
			# shades and outputs the sky colour values as-is (the
			# procedural sky bytes equal the sample components), so the
			# dark limb must carry the same raw values to match the
			# sky behind it. Any sRGB/linear conversion here would
			# make the disc read dark against the sky instead.
			_write_uniform(moon_material, "sky_color", Vector3(sky_at_moon.r, sky_at_moon.g, sky_at_moon.b))
			_write_uniform(moon_material, "north_roll", deg_to_rad(moon_q_deg))
			_write_uniform(moon_material, "fade_factor", moon_alpha)
			_write_uniform(moon_material, "day_mix", _body_sky_brightness * 0.85)
			_write_uniform(moon_material, "horizon_warm", moon_warm)
			_write_uniform(moon_material, "contrast", moon_style_contrast(_current_moon_style()))
		elif renderer_kind == "standard" and _moon_std_material != null:
			_fb_sky_current = sky_at_moon
			_fb_day_mix_current = _body_sky_brightness * 0.85
			_fb_attenuation_current = moon_alpha
			_fb_warm_current = moon_warm
			_refresh_fallback_moon()
			# Coverage stays 1 (review P2): the day/weather attenuation
			# is baked into the texture colour by
			# _refresh_fallback_moon, never into this alpha, so no
			# star shows through the dark limb. The material stays
			# WHITE (review P2 round 3): the horizon warmth is baked
			# into the lit part only, before the sky melt — tinting
			# here would also tint the sky-coloured dark limb, which
			# must blend into the sky untouched (blue channel was
			# pulled to ~0.80 at 5 deg altitude).
			_write_uniform(_moon_std_material, "albedo_color", Color(1, 1, 1, 1))
	else:
		# Below the horizon (or by day) nothing bakes: drop the pending
		# flag so refresh does not force a body pass per frame until
		# the Moon rises — the needs-regen check rebakes then anyway.
		_fb_pending = false
	# Sun: a cheap disc with a soft glow, warmer at the horizon,
	# hidden below it and under cloudy weather. It lights nothing.
	# The core takes sun_core_strength (opaque in clear daylight);
	# the glow keeps the softer sun_strength.
	var sun_warm := clampf(1.0 - smoothstep(2.0, 18.0, sun_alt_deg), 0.0, 1.0)
	sun_instance.visible = astronomical and sun_strength > 0.015 and not sun_suppressed and not solar_suppressed
	if sun_instance.visible:
		var sdist := radius * 0.985
		var shalf := tan(sun_angular_radius_rad() * SUN_GLOW_EXTENT) * sdist
		var sbasis := body_basis(sun_dir).scaled(Vector3.ONE * shalf)
		sun_instance.global_transform = Transform3D(sbasis, center + sun_dir * sdist)
		if renderer_kind == "shader" and sun_material != null:
			_write_uniform(sun_material, "strength", sun_strength)
			_write_uniform(sun_material, "core_strength", sun_core_strength)
			_write_uniform(sun_material, "horizon_warm", sun_warm)
		elif renderer_kind == "standard" and _sun_std_material != null:
			var stint := Color(1, 1, 1).lerp(Color(1.2, 0.8, 0.5), sun_warm)
			_write_uniform(_sun_std_material, "albedo_color", Color(stint.r, stint.g, stint.b, sun_core_strength))


## Shader-free Moon material: unshaded, alpha-blended over a CPU phase
## texture, render priority above the stars so the (nearer) disc always
## paints over them; its texture alpha is 1 across the whole disc
## (antialiased rim only) and the material alpha stays 1 — fading is
## baked into the texture colour (see build_fallback_moon_image).
func _make_moon_std_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.render_priority = 2
	mat.albedo_color = Color(1, 1, 1, 1)
	return mat


## Shader-free Sun material over a static radial disc+glow texture; the
## horizon warmth rides on the albedo tint, so nothing regenerates.
func _make_sun_std_material() -> StandardMaterial3D:
	if _sun_std_texture == null:
		_sun_std_texture = ImageTexture.create_from_image(_build_fallback_sun_image())
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.render_priority = 2
	mat.albedo_texture = _sun_std_texture
	return mat


func _build_fallback_sun_image() -> Image:
	var size := 128
	var disc_frac := 1.0 / SUN_GLOW_EXTENT
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var p := Vector2((float(x) + 0.5) / float(size) * 2.0 - 1.0, (float(y) + 0.5) / float(size) * 2.0 - 1.0)
			var d := p.length()
			var core := 1.0 - smoothstep(disc_frac * 0.93, disc_frac * 1.04, d)
			var glow := pow(clampf(1.0 - d, 0.0, 1.0), 2.4) * 0.35
			var a := clampf(core + glow * (1.0 - core), 0.0, 1.0)
			image.set_pixel(x, y, Color(1.0, 0.80, 0.31, a))
	return image


## Whether the baked fallback Moon texture is stale: phase geometry moved
## more than 1 degree (elongation or bright-limb angle), the lit fraction
## moved more than 0.5%, the Moon style (contrast) changed, or the surface
## map rotation (q) moved more than 1 degree since the last bake.
func _fallback_moon_needs_regen() -> bool:
	if _fb_last_k < 0.0:
		return true
	if _current_moon_style() != _fb_last_style:
		return true
	var sky_delta := Vector3(_fb_sky_current.r - _fb_last_sky.r, _fb_sky_current.g - _fb_last_sky.g, _fb_sky_current.b - _fb_last_sky.b).length()
	if _fb_last_day_mix < 0.0 or sky_delta > 0.04 or absf(_fb_day_mix_current - _fb_last_day_mix) > 0.05:
		return true
	if _fb_last_attenuation < 0.0 or absf(_fb_attenuation_current - _fb_last_attenuation) > 0.05:
		return true
	if _fb_last_warm < 0.0 or absf(_fb_warm_current - _fb_last_warm) > 0.05:
		return true
	if absf(_wrap180_deg(moon_q_deg - _fb_last_q)) > 1.0:
		return true
	if absf(moon_k - _fb_last_k) > 0.005:
		return true
	if absf(_wrap180_deg(moon_elong_deg - _fb_last_elong)) > 1.0:
		return true
	return absf(_wrap180_deg(moon_bright_limb_screen_deg - _fb_last_screen)) > 1.0


func _refresh_fallback_moon() -> void:
	if _moon_std_material == null or not _fallback_moon_needs_regen():
		_fb_pending = false
		return
	# Same 250 ms real-time throttle as the star fallback mesh: under a
	# fast season_auto timelapse the phase geometry crosses the 1-degree
	# threshold every frame, and rebaking per frame would hitch. Two
	# exceptions (review P2): a style switch rebakes IMMEDIATELY (it is
	# a deliberate user change at a possibly frozen instant — throttling
	# it left the old contrast texture in place until some unrelated
	# placement), and a throttled geometry bake stays pending so the
	# next placement after the window lands it instead of dropping it.
	var style_changed := _fb_last_k >= 0.0 and _current_moon_style() != _fb_last_style
	var now := Time.get_ticks_msec()
	if fallback_moon_regens > 0 and not style_changed and now - _fb_last_msec < 250:
		_fb_pending = true
		return
	_fb_pending = false
	_fb_last_msec = now
	var image := build_fallback_moon_image(moon_sun_local, moon_q_deg, moon_style_contrast(_current_moon_style()), _fb_sky_current, _fb_day_mix_current, _fb_attenuation_current, _fb_warm_current)
	# Same size/format every bake (FALLBACK_MOON_SIZE RGBA8): reuse the
	# texture via update() instead of allocating a new ImageTexture
	# per attenuation/phase change (review P3); the 250 ms throttle
	# above still bounds how often this runs.
	var existing := _moon_std_material.albedo_texture as ImageTexture
	if existing != null and existing.get_width() == image.get_width() and existing.get_height() == image.get_height() and existing.get_format() == image.get_format():
		existing.update(image)
	else:
		_moon_std_material.albedo_texture = ImageTexture.create_from_image(image)
	fallback_moon_regens += 1
	_fb_last_k = moon_k
	_fb_last_elong = moon_elong_deg
	_fb_last_screen = moon_bright_limb_screen_deg
	_fb_last_style = _current_moon_style()
	_fb_last_q = moon_q_deg
	_fb_last_sky = _fb_sky_current
	_fb_last_day_mix = _fb_day_mix_current
	_fb_last_attenuation = _fb_attenuation_current
	_fb_last_warm = _fb_warm_current


## Half-size copy of the surface map for fast nearest sampling while
## baking the fallback phase texture (built once per sky node).
func _moon_surface_small() -> Image:
	if _surface_small == null:
		_surface_small = MoonSurfaceTexture.get_image()
		# The shipped texture is VRAM-compressed (ETC2): get_pixel on a
		# compressed image decompresses per call, so expand once here.
		if _surface_small.is_compressed():
			_surface_small.decompress()
		_surface_small.convert(Image.FORMAT_RGBA8)
		_surface_small.resize(256, 128)
	return _surface_small


func _sample_surface_small(uv: Vector2) -> Color:
	var image := _moon_surface_small()
	var px := clampi(int(fposmod(uv.x, 1.0) * float(image.get_width())), 0, image.get_width() - 1)
	var py := clampi(int(clampf(uv.y, 0.0, 1.0) * float(image.get_height())), 0, image.get_height() - 1)
	return image.get_pixel(px, py)


## Bakes one fallback Moon phase texture: the same sphere shading as the
## shader (moon_illumination_at for the lit part, moon_dark_color for
## the dark limb — sky colour at the Moon plus earthshine ghost), the
## surface sampled in the celestial-north-aligned frame (north_roll q;
## stylized map axis, see moon_disc.gdshader). Coverage separate from
## fading (review P2): texture alpha is 1 everywhere inside the disc
## (antialiased rim only) and the day/twilight/weather `attenuation`
## melts the COLOUR toward the sky colour, so no star shows through
## the dark limb at any attenuation. The quad node
## orients itself to the zenith-projected frame, so camera moves never
## rebake — only phase geometry, a materially changed sky colour or
## attenuation do (see _fallback_moon_needs_regen).
func build_fallback_moon_image(sun_local: Vector3, q_deg: float, contrast := 1.0, sky_color_value := Color(0.047, 0.094, 0.188), day_mix := 0.0, attenuation := 1.0, warm := 0.0) -> Image:
	var size := FALLBACK_MOON_SIZE
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var q := deg_to_rad(q_deg)
	var cq := cos(q)
	var sq := sin(q)
	for y in size:
		for x in size:
			var p := Vector2((float(x) + 0.5) / float(size) * 2.0 - 1.0, 1.0 - (float(y) + 0.5) / float(size) * 2.0)
			var r2 := p.dot(p)
			if r2 > 1.0:
				# Sky-coloured RGB under alpha 0, NOT black: texture
				# filtering at the disc rim would otherwise bleed
				# transparent black into the edge texels and draw a
				# dark ring around the (near-new, sky-melted) disc
				# in the standard renderer (pre-existing on main).
				image.set_pixel(x, y, Color(sky_color_value.r, sky_color_value.g, sky_color_value.b, 0.0))
				continue
			var n := Vector3(p.x, p.y, sqrt(1.0 - r2))
			var cel := Vector2(n.y * sq - n.x * cq, n.x * sq + n.y * cq)
			var nc := Vector3(-cel.x, cel.y, n.z)
			var uv := Vector2(0.5 + atan2(nc.x, nc.z) / TAU, 0.5 - asin(clampf(nc.y, -1.0, 1.0)) / PI)
			var surf := _sample_surface_small(uv)
			var lum := surf.r * 0.2126 + surf.g * 0.7152 + surf.b * 0.0722
			surf = Color(lum, lum, lum).lerp(surf, 0.72)
			surf = Color(
				clampf((surf.r - 0.42) * contrast + 0.42, 0.0, 1.4),
				clampf((surf.g - 0.42) * contrast + 0.42, 0.0, 1.4),
				clampf((surf.b - 0.42) * contrast + 0.42, 0.0, 1.4))
			var diffuse := moon_illumination_at(p, sun_local)
			var lit := smoothstep(-0.055, 0.055, n.dot(sun_local))
			var limb := 0.82 + 0.18 * n.z
			var lit_col := Color(
				surf.r * diffuse * 1.02 * 1.9 * limb,
				surf.g * diffuse * 1.9 * limb,
				surf.b * diffuse * 0.96 * 1.9 * limb)
			# Horizon warmth on the LIT part only, before the sky melt
			# (review P2 round 3; mirrors moon_disc.gdshader): the
			# material stays white, so the sky-coloured dark limb
			# blends into the sky untouched.
			lit_col = lit_col.lerp(Color(lit_col.r * 1.18, lit_col.g * 0.82, lit_col.b * 0.58), clampf(warm, 0.0, 1.0) * 0.65)
			var rim := smoothstep(0.86, 1.0, sqrt(r2))
			var dark := moon_dark_color(sky_color_value, surf, lit, day_mix, rim)
			var col := dark.lerp(lit_col, lit)
			col = sky_color_value.lerp(col, clampf(attenuation, 0.0, 1.0))
			var coverage := 1.0 - smoothstep(0.97, 1.0, sqrt(r2))
			image.set_pixel(x, y, Color(col.r, col.g, col.b, coverage))
	return image


## Instant deterministic update for tests and captures.
func snap_to(source: State) -> void:
	refresh(source, 0.0, true)
