extends Node
## Interactive telescope (Etapa IV-E2), a sub-mode of the Sky
## Explorer observation mode. One big eyepiece circle; no optical
## jargon anywhere for the child.
##
## Two clearly separated views:
## - Real view (default): true field 3.0..0.4 degrees across the
##   eyepiece, everything at true positions and sizes -- the Moon
##   (2K texture swapped in lazily), the five bright planets as
##   true-size textured discs with real phase/axis (PlanetDisc),
##   Jupiter's Galilean moons as points at true offsets
##   (JupiterMoons), stars to mag 8 (lazy cone rebuilds). Stars
##   keep constant pixel size at any magnification.
## - Detail (planets only, stylized): pinch past the real-view
##   limit or tap a planet in the eyepiece and the planet fills
##   much of the eyepiece with its texture, phase, bands/rings
##   and (for Jupiter) its moons at the same scale. Deliberately
##   NOT true optics: a warm amber frame plus a magnifier glyph
##   mark it, and the orientation still follows the sky (the
##   projected pole / celestial north on screen).
##
## The Sun is never drawn unfiltered: aim within SUN_BLOCK_DEG of
## it (while it is drawn at all, i.e. above -2 degrees) and the
## eyepiece iris closes on a "closed shutter, no sun" symbol; with
## voice on, the safety sentence plays once. The only way in is
## the solar filter: the closed iris offers one large picture
## button, the dark filter visibly slides over the opening, and
## only then does the eyepiece show the filtered Sun (a textured
## sphere at its true angular size, black surroundings, the
## Moon's silhouette where it overlaps). Every other path keeps
## stripping the Sun as a target, and the iris rule itself never
## changes.
##
## Back steps one level at a time: detail -> real view ->
## observing -> landscape (SkyExplorer.handle_go_back).
##
## Lazy everything: no nodes, textures or catalogs exist before
## the first open; closing releases the big textures. The shader
## path uses telescope_planet/ring shaders (loaded only for that
## path); the standard fallback draws opaque textured spheres
## turned to the real pole and sub-observer meridian (no soft
## terminator -- documented in work/astronomical-sky-iv-telescope.md).
##
## Cadence: ephemerides (planets, discs, Galilean moons) are
## computed once per JD window (EPH_REUSE_JD) and shared; their
## directions of date are re-rotated every frame, so placement is
## per frame while the heavy work runs at most every REFRESH_MSEC.

const AstronomicalSky := preload("res://scripts/view3d/astronomical_sky.gd")
const SkyPicker := preload("res://scripts/astronomy/sky_picker.gd")
const JupiterMoons := preload("res://scripts/astronomy/jupiter_moons.gd")
const PlanetDisc := preload("res://scripts/astronomy/planet_disc.gd")
const Planets := preload("res://scripts/astronomy/planets.gd")
const SunMoon := preload("res://scripts/astronomy/sun_moon.gd")
const SkyMath := preload("res://scripts/astronomy/sky_math.gd")
const StarCatalog := preload("res://scripts/astronomy/star_catalog.gd")
const SkyVisibility := preload("res://scripts/astronomy/sky_visibility.gd")
const SolarRotation := preload("res://scripts/astronomy/solar_rotation.gd")
const Icons := preload("res://scripts/ui/icons.gd")
## Loaded lazily, only when the shader path is built.
const PLANET_SHADER_PATH := "res://scripts/view3d/telescope_planet.gdshader"
const RING_SHADER_PATH := "res://scripts/view3d/telescope_ring.gdshader"

## True field across the eyepiece diameter, degrees.
const FIELD_MIN_DEG := 0.4
const FIELD_MAX_DEG := 3.0
const FIELD_DEFAULT_DEG := 1.5
## Sun block: aim within this many degrees of the Sun closes the
## iris. The Sun counts while the sky still draws it: its disc
## fades in from -2 degrees altitude (sun_fade in astronomical_sky).
const SUN_BLOCK_DEG := 8.0
const SUN_BLOCK_ALT_DEG := -2.0
## Fixed sky radius for the telescope's world-placed discs (inside
## the explorer far plane, ahead of the constellation sphere).
const DISC_RADIUS := 170.0
## Galilean moon points sit a little nearer than the disc so a
## transiting moon draws over Jupiter (and the opaque fallback
## sphere never hides it); same direction, same screen position.
const MOON_DOT_RADIUS := 165.0
## Faint stars sit between the Moon (0.98 of the sky radius) and
## the star sphere (1.0), so the Moon covers them.
const FAINT_RADIUS_FACTOR := 0.99
## Filtered-Sun zoom: pinch narrows the true field until the
## disc fills most of the eyepiece (0.53 deg disc at 0.65 deg field).
const SOLAR_FIELD_MIN_DEG := 0.65
## Seconds the dark filter takes to slide over the opening.
const FILTER_SLIDE_SECONDS := 0.9
## Per-step cap on the slide delta (review P3-10): a long frame
## after focus loss must never skip the visible slide - the
## filter is always seen travelling, in bounded steps.
const FILTER_STEP_MAX_SECONDS := 0.05
const DETAIL_DIST := 3.0
## Detail moons ride slightly in front of the disc (scaled toward
## the camera so their screen position is unchanged).
const DETAIL_MOON_DEPTH := 0.9
const DETAIL_FRAC_DEFAULT := 0.55
## The detail's outer extent (Saturn: the ring) never exceeds this
## fraction of the eyepiece, at any pinch.
const DETAIL_EXTENT_MAX := 0.85
## Saturn detail: detail_frac scales the ring extent, larger than a
## bare disc (0.55 -> rings at 0.825 of the eyepiece).
const SATURN_DETAIL_GAIN := 1.5
## The disc bodies are PlanetDisc.DISC_BODIES (one list, all seven
## planets); this alias only keeps the telescope code readable.
const DISC_BODIES := PlanetDisc.DISC_BODIES
const TEXTURE_PATHS := {
	"mercury": "res://data/astronomy/telescope/mercury.png",
	"venus": "res://data/astronomy/telescope/venus.png",
	"mars": "res://data/astronomy/telescope/mars.png",
	"jupiter": "res://data/astronomy/telescope/jupiter.png",
	"saturn": "res://data/astronomy/telescope/saturn.png",
	"uranus": "res://data/astronomy/telescope/uranus.png",
	"neptune": "res://data/astronomy/telescope/neptune.png",
}
const RING_TEXTURE_PATH := "res://data/astronomy/telescope/saturn_ring.png"
## Real SDO surface maps (Stage C, tools/astronomy/build_sun_maps.py):
## summer-2026 white light + 304 A, Carrington equirectangular.
## Honesty: one real surface from summer 2026 - on other dates the
## spots are illustrative, never "today's".
const SUN_HMI_PATH := "res://data/astronomy/telescope/sun_hmi.jpg"
const SUN_304_PATH := "res://data/astronomy/telescope/sun_304.jpg"
const SUN_GLOW_PATH := "res://data/astronomy/telescope/sun_glow.png"
## Sun rotation pole (J2000 RA/Dec of the solar north pole axis).
const SUN_POLE_RA_DEG := 286.13
const SUN_POLE_DEC_DEG := 63.87
## Uranus/Neptune true discs are ~1 px, so the true view also draws
## each as a soft star-like point in its own tint (only these two; the
## other five keep their exact true-size look). Diameters below are
## the drawn quad size in pixels at a 1200 px viewport height; at any
## other height they scale proportionally with the height (the world
## size is a fixed fraction of the view height), like a star of that
## magnitude reads in the eyepiece.
const OUTER_BODIES = SkyVisibility.OUTER_PLANET_BODIES
const OUTER_DOT_DIAMETER_REF_PX := {"uranus": 6.0, "neptune": 5.0}
const OUTER_DOT_REF_HEIGHT := 1200.0
const OUTER_DOT_TINTS := {"uranus": Color(0.62, 0.86, 0.88), "neptune": Color(0.45, 0.60, 1.0)}
## Saturn ring radii in equatorial radii. Calibration (IV-E1 record
## section 7.1, TELESCOPE_MANIFEST ring_landmarks_source): the strip's
## first opaque texel alpha_first_u = 0.0527 sits on the C-ring inner
## edge 1.239 R_eq and u = 1 on the A-ring outer edge (136775 km,
## 2.2693 R_eq); the mesh's u = 0 is that line extended inwards.
const RING_OUTER_RATIO := 2.2693
const RING_C_INNER_RATIO := 1.239
const RING_ALPHA_FIRST_U := 0.0527
const RING_INNER_RATIO := RING_C_INNER_RATIO - RING_ALPHA_FIRST_U * (RING_OUTER_RATIO - RING_C_INNER_RATIO) / (1.0 - RING_ALPHA_FIRST_U)
## The telescope magnitude reach (limit 8.0, live naked-eye limit +
## gain 2.0) is defined once in SkyVisibility (TELESCOPE_MAG_LIMIT /
## TELESCOPE_MAG_GAIN) and used directly below.
const REFRESH_MSEC := 200
const CONE_REBUILD_AIM_DEG := 0.4
## Ephemerides are reused while the JD stays within this window
## (30 s: Jupiter's moons move < 0.5", planets far less).
const EPH_REUSE_JD := 30.0 / 86400.0

var active := false
## Eyepiece drawing variant: "A" thin light ring + soft vignette
## (default), "B" metal frame, "C" star crosshair axis.
var eyepiece_variant := "A"
var field_deg := FIELD_DEFAULT_DEG
var detail_active := false
var detail_body := ""
## Detail size knob (pinch): disc diameter as a fraction of the
## eyepiece diameter (Saturn: scaled for the rings, see
## detail_extent_frac()).
var detail_frac := DETAIL_FRAC_DEFAULT
## Picked descriptor id followed live ("" = free aim at centre).
var target_id := ""
## Solar filter state: "off" (iris rule applies, button offered),
## "sliding" (the filter disc travels over the opening), "on"
## (filtered Sun shown). Only "on" ever draws the Sun.
var filter_state := "off"
var _filter_slide := 0.0
## Saved WorldView environment background while the filtered view
## forces it black; restored on EVERY way out (close/teardown).
var _solar_bg_saved := false
var _saved_bg_mode := -1
var _saved_bg_color := Color.BLACK
## The exact Environment captured on blacken (review P2-1): the
## restore goes back onto this instance while it is still valid,
## never onto whatever the view happens to hold later.
var _saved_env: Environment = null
## Measured wall time of the first (cold) open, ms; -1 until then.
var first_open_msec := -1
## Diagnostics: full ephemeris evaluations and faint-cone rebuilds.
var eph_computations := 0
var faint_rebuilds := 0

var _explorer: Node
var _pre_detail_target_id := ""
var _prev_fov_deg := 60.0
var _prev_moon_multiplier := 1.0
## True while the suppression applied by open() (flags, Moon
## texture + multiplier, star pixel size) still needs undoing;
## the shared exit cleanup restores exactly what was applied
## and nothing when the telescope never opened (review P2-3).
var _sky_suppression_applied := false
var _built := false
var _built_kind := ""
## Planet/Moon content (discs, rings, dots, faint stars, detail
## rig) builds lazily on the first planet open, not with the
## solar rig - see _ensure_planet_content.
var _planet_content_ready := false
var _planet_shader: Shader
var _ring_shader: Shader
var _ring_tex: Texture2D
var _quad_mesh: ArrayMesh
var _sphere_mesh: SphereMesh
var _discs: Dictionary = {}  # body -> MeshInstance3D (real view)
var _disc_mats: Dictionary = {}
var _ring_far: MeshInstance3D
var _ring_near: MeshInstance3D
var _moon_dots: Array = []  # Galilean moons, real view
var _outer_dots: Dictionary = {}  # Uranus/Neptune star-like points, real view
var _solar_disc: MeshInstance3D
var _solar_limb: MeshInstance3D
var _solar_moon_disc: MeshInstance3D
var _solar_mat: StandardMaterial3D
var _solar_limb_mat: StandardMaterial3D
var _solar_moon_mat: StandardMaterial3D
var _solar_tex: Texture2D
var _solar_304_tex: Texture2D
var _solar_glow_tex: Texture2D
var _solar_moon_tex: Texture2D
var _solar_limb_tex: Texture2D
## Threaded texture loads (round-4 perf): decodes run on worker
## threads kicked by preload_solar_textures/_ensure_built/
## _restore_textures; `_poll_texture_loads` (per frame while the
## telescope runs, and at build/open) assigns them to materials.
## Nothing decodes synchronously on an open frame any more - the
## first solar open used to stall ~0.6 s on the A7 doing exactly
## that (sun_hmi.jpg decode dominates, then the planet set).
var _tex_pending := {}
var _tex_failed := {}
## Worker-generated content (limb overlay, Moon silhouette,
## faint-star catalog): task ids in flight, results in the holder.
var _gen_tasks := {}
var _gen_holder := {}
var _limb_ready := false
var _moon_tex_ready := false
## Big-picture (304 A) solar detail on the camera rig.
var solar_detail_active := false
var _solar_detail_frac := DETAIL_FRAC_DEFAULT
var _solar_detail_root: Node3D
var _solar_detail_disc: MeshInstance3D
var _solar_glow_quad: MeshInstance3D
var _solar_304_mat: StandardMaterial3D
var _solar_glow_mat: StandardMaterial3D
## First-draw warm-up for the solar materials: on the A7 the first
## draw of each solar surface (HMI at filter-on, 304+glow at the
## toggle) stalls about 0.5 s uploading its 2048x1024 map and
## compiling its program variant. One throwaway subpixel draw per
## material during the iris/slide frames moves that cost off the
## child's tap moments. `_solar_warm_stage` counts completed
## stages (0..5); it re-arms on every build.
var _warm_disc: MeshInstance3D
var _warm_quad: MeshInstance3D
var _solar_warm_stage := 0
var _detail_root: Node3D
var _detail_disc: MeshInstance3D
var _detail_ring_far: MeshInstance3D
var _detail_ring_near: MeshInstance3D
var _detail_moons: Array = []
var _faint_instance: MeshInstance3D
var _faint_material: StandardMaterial3D
var _faint_catalog = null
var _faint_descriptors: Array = []
var _faint_built_aim := Vector3.ZERO
var _faint_built_vfov := 0.0
var _faint_built_jd := 0.0
var _faint_built_limit := -99.0
## Bright-catalog stars in the current cone mesh (the starfield is
## hidden in the real view, so these are drawn exactly once).
var faint_main_stars := 0
var _refresh_msec := 0
var _sun_blocked := false
var _sun_blocked_prev := false
## Shared ephemeris cache (see EPH_REUSE_JD).
var _eph_jd := NAN
var _eph_lat := 0.0
var _eph_lon := 0.0
var _eph_planets: Dictionary = {}
var _eph_discs: Dictionary = {}
var _eph_jup: Dictionary = {}
var _eph_sun: Dictionary = {}
var _eph_moon: Dictionary = {}
## Bodies the planet layer currently reports visible (5 Hz).
var _visible_bodies: Dictionary = {}
## Per-frame bases: equator of date -> world and J2000 -> world.
var _date_basis := Basis.IDENTITY
var _j2000_basis := Basis.IDENTITY
## Throttled descriptor lookup for targets that are neither planets,
## the explorer's selection nor faint stars.
var _target_cache: Dictionary = {}
var _target_cache_msec := 0
## Cached eyepiece mask + vignette triangles (rebuilt on geometry change).
var _mask_key := ""
var _mask_points := PackedVector2Array()
var _mask_colors := PackedColorArray()
var _mask_indices := PackedInt32Array()
var _touches: Dictionary = {}
var _press_at_back := false
var _press_at_toggle := false
var _press_at_filter := false
var _press_at_solar_toggle := false
var _press_toggle_body := ""
## True when the detail was opened straight from the atlas (one Back
## then leaves the telescope to the sky/atlas, no stop at the dot);
## false when entered from the true view (Back returns there).
var _detail_from_atlas := false
var _tap_start := Vector2.ZERO
var _tap_possible := false
var _pinch_span := 0.0
var _last_drag_msec := 0
var _dragging := false


func _init(explorer: Node) -> void:
	_explorer = explorer


func snapshot() -> Dictionary:
	var outer_body := detail_body if detail_active else (target_id.trim_prefix("planet:") if target_id.begins_with("planet:") else "")
	var outer_visible := false
	var outer_inside := false
	if outer_body in OUTER_BODIES and _explorer != null and _explorer._vm != null and _explorer._vm.view != null:
		var inst: MeshInstance3D = _detail_disc if detail_active else (_outer_dots.get(outer_body, null) as MeshInstance3D)
		if inst != null and inst.visible:
			outer_visible = true
			var cam: Camera3D = _explorer._vm.view.camera
			if cam != null and cam.is_position_in_frustum(inst.global_position):
				var geo := eyepiece_geometry()
				outer_inside = screen_point(inst.global_position).distance_to(geo["center"]) <= float(geo["radius"])
	return {
		"active": active,
		"built": _built,
		"renderer": _built_kind,
		"field_deg": field_deg,
		"detail": detail_active,
		"detail_body": detail_body,
		"detail_toggle": detail_toggle_body(),
		"outer_point_visible": outer_visible,
		"outer_point_in_eyepiece": outer_inside,
		"outer_point_visible_in_eyepiece": outer_visible and outer_inside,
		"detail_extent_frac": detail_extent_frac() if detail_active else 0.0,
		"target_id": target_id,
		"filter_state": filter_state,
		"solar_on": filter_state == "on",
		"solar_warmup_stage": _solar_warm_stage,
		"solar_detail": solar_detail_active,
		"sun_blocked": _sun_blocked,
		"faint_stars": _faint_descriptors.size(),
		"first_open_msec": first_open_msec,
		"eph_computations": eph_computations,
		"faint_rebuilds": faint_rebuilds,
		"faint_main_stars": faint_main_stars,
	}


## Read-only access to the raw 3D eyepiece picture for capture and
## benchmark tooling: the explorer SubViewport texture BEFORE the
## 2D eyepiece frame/mask/shutter overlay is painted over it, so a
## bright ring or closed-shutter symbol can never pass as scene
## content. Null while the explorer viewport is unavailable.
func eyepiece_texture() -> Texture2D:
	if _explorer == null or _explorer._vm == null or _explorer._vm.viewport == null:
		return null
	return _explorer._vm.viewport.get_texture()


func _sky():
	# Every hop validated (review P2-3): during disposal the
	# explorer, the view mode or the view itself can already be
	# freed while the telescope still asks - a freed hop reads
	# as "no sky", never as an error.
	if _explorer == null or not is_instance_valid(_explorer):
		return null
	var vm = _explorer._vm
	if vm == null or not is_instance_valid(vm):
		return null
	var view = vm.view
	if view == null or not is_instance_valid(view):
		return null
	var sky = view.astronomical_sky
	return sky if sky != null and is_instance_valid(sky) else null


func _state():
	var sky = _sky()
	return sky.state if sky != null else null


## Eyepiece circle in logical overlay pixels: centred, diameter
## 80% of the smaller screen side -- but in the real view never so
## large that the camera FOV for `field` (default: the current
## field) would drop below the engine's 1 degree floor: at the
## deepest zoom the porthole shrinks (a natural telescope feel) so
## 0.4 degrees stays exact. The stylized detail always keeps the
## full circle (its size does not depend on the true field).
func eyepiece_geometry(field := -1.0) -> Dictionary:
	var f := field_deg if field <= 0.0 else field
	var size: Vector2 = _explorer._size
	var diameter := minf(size.x, size.y) * 0.8
	if active and not detail_active:
		var needed := maxf(1.0, size.y) * tan(deg_to_rad(f * 0.5)) / tan(deg_to_rad(0.5))
		diameter = minf(diameter, needed)
	return {"center": size * 0.5, "radius": diameter * 0.5, "diameter": diameter}


## The true-view field at which the eyepiece is still full-size:
## below it the porthole shrinks (the planet gets no bigger on
## screen), so for a tracked detail planet zooming in past this
## field enters the detail instead. Derived from the eyepiece
## geometry (0.8 deg in landscape, less in portrait), never
## hardcoded.
func full_eyepiece_field_deg() -> float:
	var size: Vector2 = _explorer._size
	var full_d := float(eyepiece_geometry(FIELD_MAX_DEG)["diameter"])
	return 2.0 * rad_to_deg(atan(full_d / maxf(1.0, size.y) * tan(deg_to_rad(0.5))))


## Vertical camera FOV that makes the eyepiece diameter span
## exactly `field` degrees on screen.
func vfov_for_field(field: float) -> float:
	var geo := eyepiece_geometry(field)
	var diameter: float = geo.get("diameter", 1.0)
	var ratio := maxf(1.0, _explorer._size.y) / maxf(1.0, diameter)
	return clampf(rad_to_deg(2.0 * atan(tan(deg_to_rad(field * 0.5)) * ratio)), 1.0, 170.0)


## True field (degrees across the eyepiece) for a camera vfov.
func field_for_vfov(vfov: float) -> float:
	var geo := eyepiece_geometry()
	var diameter: float = geo.get("diameter", 1.0)
	var ratio := maxf(1.0, diameter) / maxf(1.0, _explorer._size.y)
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(vfov * 0.5)) * ratio))


## Opens the telescope on the explorer's current aim. With a live
## selection the telescope locks onto it and follows it; without,
## it aims at the view centre. The first open builds everything
## (measured into first_open_msec): catalogs, textures, nodes.
## Every open starts at the default field and detail size.
func open(target_override := "", field_override := -1.0) -> bool:
	if active or _explorer == null or not _explorer.active:
		return false
	var sky = _sky()
	var started := Time.get_ticks_msec()
	if _built and sky != null and str(sky.renderer_kind) != _built_kind:
		_teardown()
	if not _built:
		_ensure_built()
		if first_open_msec < 0:
			first_open_msec = Time.get_ticks_msec() - started
	else:
		_restore_textures()
	_prev_fov_deg = _explorer.fov_deg
	_pre_detail_target_id = ""
	_detail_from_atlas = false
	detail_active = false
	detail_body = ""
	field_deg = clampf(field_override, FIELD_MIN_DEG, FIELD_MAX_DEG) if field_override > 0.0 else FIELD_DEFAULT_DEG
	detail_frac = DETAIL_FRAC_DEFAULT
	var desired := target_override if not target_override.is_empty() else str(_explorer.selected.get("id", ""))
	# The Sun must never be reachable as a telescope target by any
	# unfiltered path; the solar path goes through open_solar().
	target_id = "" if desired == "sun" else desired
	if target_id in DISC_BODIES:
		_ensure_planet_content()
	filter_state = "off"
	_filter_slide = 0.0
	solar_detail_active = false
	_target_cache = {}
	_faint_built_vfov = 0.0
	_sun_blocked_prev = false
	_sun_blocked = false
	active = true
	cancel_pointer()
	if sky != null:
		# Hide the Sun disc NOW (not on the next gated body pass).
		sky.set_sun_suppressed(true)
		sky.planets_suppressed = true
		sky.constellation_art_suppressed = true
		sky.constellation_lines_suppressed = true
		sky.milkyway_suppressed = true
		sky.set_moon_telescope_texture(true)
		# Real view = true angular sizes: cancel the storybook
		# Moon style scale (up to 4.375x) for the duration.
		_prev_moon_multiplier = sky.moon_size_multiplier
		_sky_suppression_applied = true
		var moon_style := str(sky.state.moon_style) if sky.state != null else "C"
		sky.moon_size_multiplier = _prev_moon_multiplier / AstronomicalSky.moon_style_scale(moon_style)
		sky.set_star_pixel_size(true, float(_explorer._vm.viewport.size.y), vfov_for_field(field_deg))
	_explorer.fov_deg = vfov_for_field(field_deg)
	_update_sun_block()
	_refresh(true)
	_explorer._overlay.queue_redraw()
	return true


## Leaves the telescope back into observing, same aim direction;
## the explorer's pre-telescope FOV comes back. Big textures are
## released (nodes stay, hidden and texture-less).
func close() -> void:
	if not active:
		_cleanup_sky_on_exit()
		return
	active = false
	filter_state = "off"
	_filter_slide = 0.0
	solar_detail_active = false
	detail_active = false
	detail_body = ""
	_pre_detail_target_id = ""
	_detail_from_atlas = false
	cancel_pointer()
	_explorer.fov_deg = _prev_fov_deg
	_cleanup_sky_on_exit()
	_release_textures()
	_hide_all()
	if _explorer != null and _explorer.has_method("on_telescope_closed"):
		_explorer.on_telescope_closed()
	_explorer._overlay.queue_redraw()


## Opens (or re-aims) the telescope on the Sun through the solar
## filter path: the only way the Sun is ever drawn. With
## `start_filter` the dark filter visibly slides over the opening
## before the filtered Sun appears; without it the closed iris
## offers the filter button first. Refused when the Sun is not
## visibly above the horizon right now (set, or hidden by weather).
func open_solar(start_filter := true) -> bool:
	if _explorer == null or not _explorer.active:
		return false
	if not _solar_sun_visible():
		return false
	if not active:
		if not open(""):
			return false
	detail_active = false
	detail_body = ""
	target_id = "sun"
	# Opens with the disc filling about two thirds of the eyepiece
	# (0.53 deg disc in a 0.85 deg field).
	field_deg = clampf(0.85, SOLAR_FIELD_MIN_DEG, FIELD_MAX_DEG)
	if start_filter:
		start_filter_slide()
	else:
		filter_state = "off"
		_filter_slide = 0.0
	_track_target(0.0)
	_update_sun_block()
	_refresh(true)
	_explorer._overlay.queue_redraw()
	return true


## Begins the filter slide (the child's "put the filter on" tap,
## or the atlas/eclipse solar entry). The Sun shows only once the
## slide completes and filter_state reaches "on".
func start_filter_slide() -> bool:
	if filter_state != "off":
		return false
	if not _solar_sun_visible():
		return false
	filter_state = "sliding"
	_filter_slide = 0.0
	target_id = "sun"
	_ensure_solar_rig()
	_explorer._overlay.queue_redraw()
	return true


## Big-picture toggle availability (mirrors the planet detail
## toggle): offered on the NE rim while the filtered Sun shows.
func solar_detail_toggle_available() -> bool:
	return active and filter_state == "on" and target_id == "sun" and not detail_active


## Enters/leaves the 304 A big picture (filter already on - the
## toggle only exists inside the filtered view).
## Lazy big-picture rig (304 A detail): camera-fixed sphere with
## the red map plus soft off-limb glow. Built on first toggle,
## not at solar open (round-4 perf).
func _ensure_solar_detail() -> void:
	if _solar_detail_root != null:
		return
	if _sphere_mesh == null:
		_sphere_mesh = SphereMesh.new()
		_sphere_mesh.radius = 1.0
		_sphere_mesh.height = 2.0
		_sphere_mesh.radial_segments = 48
		_sphere_mesh.rings = 24
	_solar_detail_root = Node3D.new()
	_solar_detail_root.visible = false
	_explorer._vm.view.camera.add_child(_solar_detail_root)
	_solar_detail_disc = MeshInstance3D.new()
	_solar_detail_disc.mesh = _sphere_mesh
	_solar_detail_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_solar_304_mat = StandardMaterial3D.new()
	_solar_304_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_solar_304_mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	_solar_304_mat.cull_mode = BaseMaterial3D.CULL_BACK
	_solar_304_mat.albedo_texture = _solar_304_tex
	_solar_304_mat.render_priority = 1
	_solar_detail_disc.material_override = _solar_304_mat
	_solar_detail_root.add_child(_solar_detail_disc)
	_solar_glow_quad = MeshInstance3D.new()
	_solar_glow_quad.mesh = _unit_quad_mesh()
	_solar_glow_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_solar_glow_mat = StandardMaterial3D.new()
	_solar_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_solar_glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_solar_glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_solar_glow_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_solar_glow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_solar_glow_mat.albedo_texture = _solar_glow_tex
	_solar_glow_mat.render_priority = 0
	_solar_glow_quad.material_override = _solar_glow_mat
	_solar_detail_root.add_child(_solar_glow_quad)
	# Warm the two detail materials over the next frames (the
	# slide warm-up already passed their stages with null mats).
	_solar_warm_stage = mini(_solar_warm_stage, 3)


func toggle_solar_detail() -> void:
	if not solar_detail_toggle_available() and not solar_detail_active:
		return
	solar_detail_active = not solar_detail_active
	if solar_detail_active:
		_ensure_solar_detail()
	_refresh(true)
	_explorer._overlay.queue_redraw()


## Draws one solar material on a subpixel warm-up instance (see
## `_solar_warm_stage`). Stages: HMI disc, limb, Moon silhouette,
## 304 disc, glow. Hides both dummies when done.
func _advance_solar_warmup() -> void:
	if _warm_disc == null or _warm_quad == null:
		return
	var mats: Array = [_solar_mat, _solar_limb_mat, _solar_moon_mat, _solar_304_mat, _solar_glow_mat]
	_warm_disc.visible = false
	_warm_quad.visible = false
	if _solar_warm_stage >= mats.size():
		return
	var mat: Material = mats[_solar_warm_stage]
	if mat != null:
		var dummy := _warm_quad if _solar_warm_stage in [2, 4] else _warm_disc
		dummy.material_override = mat
		dummy.visible = true
	_solar_warm_stage += 1


## Whether the filtered Sun may show right now: the ONE shared
## rule with the resolver's `telescope_ok`
## (SkyVisibility.sun_view_ok) - geometric altitude above the
## horizon (from the live Sun direction, the same altitude the
## resolver sees) AND the atlas disc visibility past the shared
## minimum, so snow/rain/fog hide the disc here exactly as they
## disable the atlas button.
func _solar_sun_visible() -> bool:
	var sky = _sky()
	if sky == null:
		return false
	var sdir: Vector3 = sky.sun_dir
	if sdir.length_squared() < 0.000001:
		return false
	var alt_deg := rad_to_deg(asin(clampf(sdir.normalized().y, -1.0, 1.0)))
	return SkyVisibility.sun_view_ok(alt_deg, str(sky._body_weather))


## Saves the environment background once, then forces it black
## for the filtered view. _restore_sky_background() puts the
## exact previous state back (sky shader or a flat colour alike).
func _blacken_sky_background() -> void:
	if _explorer == null or _explorer._vm == null or _explorer._vm.view == null:
		return
	var env: Environment = _explorer._vm.view.environment
	if env == null:
		return
	if not _solar_bg_saved:
		_saved_bg_mode = int(env.background_mode)
		_saved_bg_color = env.background_color
		_saved_env = env
		_solar_bg_saved = true
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.0, 0.0, 0.0)


## Re-snap the surviving sky so every live layer (stars, bodies,
## constellations, planets, Milky Way) re-shows normally after a
## suppressed filtered view (review P2-1). Used on close and in
## direct teardown; a freed sky or view is simply skipped.
func _refresh_sky_live(sky) -> void:
	if sky == null or not is_instance_valid(sky):
		return
	if _explorer != null and is_instance_valid(_explorer) and _explorer._vm != null \
			and _explorer._vm.world != null and is_instance_valid(_explorer._vm.world):
		sky.snap_to(_explorer._vm.world.world_state)


func _restore_sky_background() -> void:
	if not _solar_bg_saved:
		return
	_solar_bg_saved = false
	# Restore on the exact Environment captured at blacken time,
	# only while that instance is still alive (a freed view keeps
	# no dangling writes).
	if _saved_env != null and is_instance_valid(_saved_env):
		_saved_env.background_mode = _saved_bg_mode
		_saved_env.background_color = _saved_bg_color
		# A flat background can come back stale (review P3-4):
		# while the telescope held the environment black, the
		# world view may have applied a newer sample and cached
		# it as done, so it would never rewrite the colour this
		# restore just replaced with the older saved one.
		# Invalidate its cache so the current colour is rewritten
		# on the next sync. A restored sky background needs no
		# rewrite: the sky material drives the colour.
		if _saved_bg_mode != Environment.BG_SKY:
			_invalidate_world_env_cache(_saved_env)
	_saved_env = null


## Drops the world view's environment-apply cache after a flat
## background restore (review P3-4), only while the restored
## Environment is still the view's own.
func _invalidate_world_env_cache(env: Environment) -> void:
	if _explorer == null or not is_instance_valid(_explorer):
		return
	var vm = _explorer._vm
	if vm == null or not is_instance_valid(vm) or vm.view == null or not is_instance_valid(vm.view):
		return
	if vm.view.environment != env:
		return
	if vm.view.has_method("invalidate_environment_cache"):
		vm.view.invalidate_environment_cache()


## The ONE guarded sky cleanup shared by close() and final
## disposal (review P2-3): restores the environment background
## and lifts EVERY suppression open() put on a surviving sky -
## Sun, stars, the solar dome, planets, constellation art and
## lines, Milky Way, the Moon telescope texture and size
## multiplier, and the star pixel size - then re-snaps the live
## layers so they all show again. Safe on a freed sky/view
## (skipped) and when the telescope never opened (only a saved
## background, if any, is restored; the multiplier and pixel
## size stay untouched). The renderer-resource rebuild
## (_teardown via _check_renderer) deliberately does NOT use
## this: it keeps the open view's suppression alive.
func _cleanup_sky_on_exit() -> void:
	_restore_sky_background()
	var sky = _sky()
	if sky == null:
		return
	sky.set_sun_suppressed(false)
	sky.set_stars_suppressed(false)
	sky.set_solar_suppressed(false)
	sky.planets_suppressed = false
	sky.constellation_art_suppressed = false
	sky.constellation_lines_suppressed = false
	sky.milkyway_suppressed = false
	sky.set_moon_telescope_texture(false)
	if _sky_suppression_applied:
		_sky_suppression_applied = false
		sky.moon_size_multiplier = _prev_moon_multiplier
		if _explorer != null and is_instance_valid(_explorer) and _explorer._vm != null \
				and _explorer._vm.viewport != null and is_instance_valid(_explorer._vm.viewport):
			sky.set_star_pixel_size(false, float(_explorer._vm.viewport.size.y), _prev_fov_deg)
	_refresh_sky_live(sky)


## One Back step inside the telescope: a detail opened straight
## from the atlas leaves to the sky/atlas at once; a detail entered
## from the true view returns there; the true view -> observing
## (SkyExplorer.handle_go_back routes here, Escape and Android
## Back included).
func go_back() -> void:
	if not active:
		return
	if solar_detail_active:
		solar_detail_active = false
		_refresh(true)
		_explorer._overlay.queue_redraw()
	elif detail_active and _detail_from_atlas:
		_detail_from_atlas = false
		close()
	elif detail_active:
		exit_detail()
	else:
		close()


## Drops tracked pointers (focus loss, modal takeover): the
## telescope stays, the gesture just ends without an action.
func cancel_pointer() -> void:
	_touches.clear()
	_dragging = false
	_tap_possible = false
	_press_at_back = false
	_press_at_toggle = false
	_press_at_filter = false
	_press_at_solar_toggle = false
	_press_toggle_body = ""
	_pinch_span = 0.0


func _hide_all() -> void:
	for body in _discs:
		(_discs[body] as MeshInstance3D).visible = false
	for inst in [_ring_far, _ring_near, _detail_ring_far, _detail_ring_near, _faint_instance]:
		if inst != null:
			(inst as MeshInstance3D).visible = false
	for dot in _moon_dots:
		(dot as MeshInstance3D).visible = false
	for obody in _outer_dots:
		(_outer_dots[obody] as MeshInstance3D).visible = false
	for dm in _detail_moons:
		(dm as MeshInstance3D).visible = false
	if _detail_root != null:
		_detail_root.visible = false
	if _solar_disc != null:
		_solar_disc.visible = false
	if _solar_limb != null:
		_solar_limb.visible = false
	if _solar_moon_disc != null:
		_solar_moon_disc.visible = false
	if _solar_detail_root != null:
		_solar_detail_root.visible = false
	if _warm_disc != null:
		_warm_disc.visible = false
	if _warm_quad != null:
		_warm_quad.visible = false


func _release_textures() -> void:
	# Drop threaded claims with the refs: the next open re-kicks
	# cleanly (ResourceLoader keeps finished decodes claimable).
	_tex_pending.clear()
	_tex_failed.clear()
	for body in _disc_mats:
		var mat: Material = _disc_mats[body]
		if mat is ShaderMaterial:
			(mat as ShaderMaterial).set_shader_parameter("albedo_texture", null)
			(mat as ShaderMaterial).set_shader_parameter("alpha_scale", 0.0)
		elif mat is StandardMaterial3D:
			(mat as StandardMaterial3D).albedo_texture = null
	_set_ring_texture(null)
	_ring_tex = null
	if _solar_mat != null:
		_solar_mat.albedo_texture = null
	if _solar_moon_mat != null:
		_solar_moon_mat.albedo_texture = null
	if _solar_304_mat != null:
		_solar_304_mat.albedo_texture = null
	if _solar_glow_mat != null:
		_solar_glow_mat.albedo_texture = null
	# Detail disc/moons share the disc materials; their textures go
	# with _disc_mats above. The faint-star mesh holds vertex
	# colours only (no textures to release).


## Reloads the released planet/ring textures (every open after the
## first): materials are reused, only the texture refs come back.
func _restore_textures() -> void:
	# Threaded restore (round-4 perf): re-decode off the main
	# thread; discs stay hidden until their texture arrives.
	for body in _disc_mats:
		if body != "moon":
			_kick_texture_load(TEXTURE_PATHS[body])
	_kick_texture_load(RING_TEXTURE_PATH)
	if _solar_tex == null:
		_kick_texture_load(SUN_HMI_PATH)
	if _solar_304_tex == null:
		_kick_texture_load(SUN_304_PATH)
	if _solar_glow_tex == null:
		_kick_texture_load(SUN_GLOW_PATH)
	_kick_solar_gens()
	if _solar_mat != null:
		_solar_mat.albedo_texture = _solar_tex
	if _solar_moon_mat != null:
		_solar_moon_mat.albedo_texture = _solar_moon_tex
	if _solar_304_mat != null:
		_solar_304_mat.albedo_texture = _solar_304_tex
	if _solar_glow_mat != null:
		_solar_glow_mat.albedo_texture = _solar_glow_tex


func _load_texture(path: String) -> Texture2D:
	return ResourceLoader.load(path, "Texture2D", ResourceLoader.CACHE_MODE_IGNORE) as Texture2D


## Kicks a threaded decode for one telescope texture (deduped;
## a request another owner already started is claimed, not
## duplicated). Completion is collected by _poll_texture_loads.
func _kick_texture_load(path: String) -> void:
	if _tex_pending.has(path) or _tex_failed.has(path):
		return
	if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		if ResourceLoader.load_threaded_request(path, "Texture2D", true, ResourceLoader.CACHE_MODE_IGNORE) != OK:
			_tex_failed[path] = true
			_texture_load_failed(path)
			return
	_tex_pending[path] = true


## Starts the solar maps decoding ahead of the open (Sun
## selected in the atlas, day planetarium entry): by the time
## the child taps through, decode is done off the main thread
## and only GPU upload/compile remain, spread by the warm-up.
## Lazy: nothing runs for players who never steer at the Sun.
func preload_solar_textures() -> void:
	for p in [SUN_HMI_PATH, SUN_304_PATH, SUN_GLOW_PATH]:
		_kick_texture_load(str(p))
	# The sky's own hi-res Moon swap at open adopts the same file;
	# kick it here too so it is ready before the iris opens.
	var moon_path := "res://data/astronomy/telescope/moon.png"
	if ResourceLoader.load_threaded_get_status(moon_path) \
			== ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		ResourceLoader.load_threaded_request(
			moon_path, "Texture2D", false, ResourceLoader.CACHE_MODE_IGNORE)
	_kick_solar_gens()


static func _gen_limb_into(holder: Dictionary) -> void:
	# Image data only: ImageTexture wrapping stays on the main
	# thread (rendering resources must not be born on workers -
	# that crashed the process at exit in the first attempt).
	holder["limb"] = _limb_overlay_image()


static func _gen_moon_into(holder: Dictionary) -> void:
	holder["moon"] = _moon_silhouette_image()


static func _gen_faint_into(holder: Dictionary) -> void:
	var cat = StarCatalog.new()
	if cat.load_catalog(StarCatalog.FAINT_PATH):
		holder["faint"] = cat


func _kick_solar_gens() -> void:
	if not _gen_tasks.has("limb") and not _limb_ready:
		var holder := _gen_holder
		_gen_tasks["limb"] = WorkerThreadPool.add_task(func() -> void: _gen_limb_into(holder))
	if not _gen_tasks.has("moon") and not _moon_tex_ready:
		var holder2 := _gen_holder
		_gen_tasks["moon"] = WorkerThreadPool.add_task(func() -> void: _gen_moon_into(holder2))


func _kick_faint_load() -> void:
	if _faint_catalog != null or _gen_tasks.has("faint"):
		return
	var holder := _gen_holder
	_gen_tasks["faint"] = WorkerThreadPool.add_task(func() -> void: _gen_faint_into(holder))


## Collects finished threaded decodes/generations into their
## materials. Cheap no-op when nothing is outstanding.
func _poll_texture_loads() -> void:
	# Moon disc adopts the sky's own 2K texture once the sky's
	# open-time load lands (see _ensure_built; no separate decode).
	if _disc_mats.has("moon") and not _disc_texture_ready("moon"):
		var sky_moon = _sky()
		if sky_moon != null and sky_moon._moon_hires_texture != null:
			_set_disc_texture("moon", sky_moon._moon_hires_texture)
	if not _tex_pending.is_empty():
		for path in _tex_pending.keys():
			var st := ResourceLoader.load_threaded_get_status(path)
			if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				continue
			_tex_pending.erase(path)
			if st == ResourceLoader.THREAD_LOAD_LOADED:
				var tex := ResourceLoader.load_threaded_get(path) as Texture2D
				if tex != null:
					_assign_texture(path, tex)
					continue
			_tex_failed[path] = true
			_texture_load_failed(path)
	if not _gen_tasks.is_empty():
		_poll_gen_tasks()


func _texture_load_failed(path: String) -> void:
	# The HMI map is the one texture the filtered view cannot
	# show without; its procedural fallback (same contract)
	# covers a missing/corrupt file. Everything else degrades
	# to "absent" (discs stay hidden, detail rig stays dark).
	if path == SUN_HMI_PATH and _solar_tex == null:
		_solar_tex = _solar_texture()
		if _solar_mat != null:
			_solar_mat.albedo_texture = _solar_tex


func _poll_gen_tasks() -> void:
	for key in _gen_tasks.keys():
		var tid := int(_gen_tasks[key])
		if tid == 0 or not WorkerThreadPool.is_task_completed(tid):
			continue
		WorkerThreadPool.wait_for_task_completion(tid)
		_gen_tasks.erase(key)
		if key == "limb":
			var img := _gen_holder.get("limb") as Image
			if img != null:
				var tex := ImageTexture.create_from_image(img)
				_solar_limb_tex = tex
				_limb_ready = true
				if _solar_limb_mat != null:
					_solar_limb_mat.albedo_texture = tex
		elif key == "moon":
			var img2 := _gen_holder.get("moon") as Image
			if img2 != null:
				var tex2 := ImageTexture.create_from_image(img2)
				_solar_moon_tex = tex2
				_moon_tex_ready = true
				if _solar_moon_mat != null:
					_solar_moon_mat.albedo_texture = tex2
		elif key == "faint":
			var cat = _gen_holder.get("faint")
			if cat != null:
				_faint_catalog = cat
				# Invalidate the built cone; the regular rebuild
				# logic picks the catalog up on the next refresh.
				_faint_built_vfov = 0.0


func _assign_texture(path: String, tex: Texture2D) -> void:
	if path == SUN_HMI_PATH:
		_solar_tex = tex
		if _solar_mat != null:
			_solar_mat.albedo_texture = tex
	elif path == SUN_304_PATH:
		_solar_304_tex = tex
		if _solar_304_mat != null:
			_solar_304_mat.albedo_texture = tex
	elif path == SUN_GLOW_PATH:
		_solar_glow_tex = tex
		if _solar_glow_mat != null:
			_solar_glow_mat.albedo_texture = tex
	elif path == RING_TEXTURE_PATH:
		_ring_tex = tex
		_set_ring_texture(tex)
	else:
		for body in TEXTURE_PATHS:
			if TEXTURE_PATHS[body] == path:
				_set_disc_texture(str(body), tex)
				break


func _set_disc_texture(body: String, tex: Texture2D) -> void:
	var mat: Material = _disc_mats.get(body)
	if mat is ShaderMaterial:
		(mat as ShaderMaterial).set_shader_parameter("albedo_texture", tex)
		(mat as ShaderMaterial).set_shader_parameter("alpha_scale", 1.0 if tex != null else 0.0)
	elif mat is StandardMaterial3D:
		(mat as StandardMaterial3D).albedo_texture = tex


## Whether a planet disc's texture has arrived (discs stay
## hidden until then - never an untextured white ball).
func _disc_texture_ready(body: String) -> bool:
	var mat: Material = _disc_mats.get(body)
	if mat is ShaderMaterial:
		return (mat as ShaderMaterial).get_shader_parameter("albedo_texture") != null
	if mat is StandardMaterial3D:
		return (mat as StandardMaterial3D).albedo_texture != null
	return false


## The one shared ring texture on all four ring halves.
func _set_ring_texture(tex: Texture2D) -> void:
	for inst in [_ring_far, _ring_near, _detail_ring_far, _detail_ring_near]:
		if inst == null:
			continue
		var mat: Material = (inst as MeshInstance3D).material_override
		if mat is ShaderMaterial:
			(mat as ShaderMaterial).set_shader_parameter("ring_texture", tex)
			(mat as ShaderMaterial).set_shader_parameter("alpha_scale", 1.0 if tex != null else 0.0)
		elif mat is StandardMaterial3D:
			(mat as StandardMaterial3D).albedo_texture = tex


## Filtered-Sun rig (textured sphere, limb overlay, Moon
## silhouette, warm-up dummies), built at the first filter press
## via start_filter_slide - the closed iris needs none of it, so
## the first solar open stays light (round-4 perf). Sphere
## tessellation is 48x24 (silhouette error ~1 px at max zoom).
func _ensure_solar_rig() -> void:
	if _solar_disc != null:
		return
	if _sphere_mesh == null:
		_sphere_mesh = SphereMesh.new()
		_sphere_mesh.radius = 1.0
		_sphere_mesh.height = 2.0
		_sphere_mesh.radial_segments = 48
		_sphere_mesh.rings = 24
	_solar_disc = MeshInstance3D.new()
	_solar_disc.mesh = _sphere_mesh
	_solar_disc.top_level = true
	_solar_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_solar_mat = StandardMaterial3D.new()
	_solar_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_solar_mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	_solar_mat.cull_mode = BaseMaterial3D.CULL_BACK
	_solar_mat.albedo_texture = _solar_tex
	_solar_mat.render_priority = 1
	_solar_disc.material_override = _solar_mat
	_solar_disc.visible = false
	add_child(_solar_disc)
	_solar_limb = MeshInstance3D.new()
	_solar_limb.mesh = _sphere_mesh
	_solar_limb.top_level = true
	_solar_limb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_solar_limb_mat = StandardMaterial3D.new()
	_solar_limb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_solar_limb_mat.blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	_solar_limb_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_solar_limb_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_solar_limb_mat.cull_mode = BaseMaterial3D.CULL_BACK
	_solar_limb_mat.albedo_texture = _solar_limb_tex
	_solar_limb_mat.render_priority = 2
	_solar_limb.material_override = _solar_limb_mat
	_solar_limb.visible = false
	add_child(_solar_limb)
	_solar_moon_disc = MeshInstance3D.new()
	_solar_moon_disc.mesh = _unit_quad_mesh()
	_solar_moon_disc.top_level = true
	_solar_moon_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_solar_moon_mat = StandardMaterial3D.new()
	_solar_moon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_solar_moon_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_solar_moon_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_solar_moon_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_solar_moon_mat.albedo_texture = _solar_moon_tex
	_solar_moon_mat.albedo_color = Color(0.0, 0.0, 0.0, 1.0)
	_solar_moon_mat.render_priority = 3
	_solar_moon_disc.material_override = _solar_moon_mat
	_solar_moon_disc.visible = false
	add_child(_solar_moon_disc)
	# Warm-up dummies (see _solar_warm_stage): subpixel camera-child
	# instances that draw each solar material once during the
	# slide frames, so its first real draw never stalls.
	_warm_disc = MeshInstance3D.new()
	_warm_disc.mesh = _sphere_mesh
	_warm_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# z=-2.0: safely inside the frustum (the balloon camera's near
	# plane is LANDSCAPE_NEAR 0.5 - a dummy exactly on it would be
	# clipped and never warm anything, review P3-2).
	_warm_disc.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.0001), Vector3(0.0, 0.0, -2.0))
	_warm_disc.visible = false
	_explorer._vm.view.camera.add_child(_warm_disc)
	_warm_quad = MeshInstance3D.new()
	_warm_quad.mesh = _unit_quad_mesh()
	_warm_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_warm_quad.transform = _warm_disc.transform
	_warm_quad.visible = false
	_explorer._vm.view.camera.add_child(_warm_quad)
	_solar_warm_stage = 0


## Lazy one-time build: disc/moon/ring nodes and materials, the
## detail rig on the camera, the faint catalog. Nothing here runs
## before the first open. Rebuilt (after _teardown) when the sky's
## renderer kind changes.
func _ensure_built() -> void:
	var sky = _sky()
	_built_kind = str(sky.renderer_kind) if sky != null else "shader"
	# _quad_mesh builds lazily with its first consumer
	# (_ensure_planet_content) - not on the open path.
	# Planet discs/rings/dots/detail rig build lazily via
	# _ensure_planet_content() on the first planet/Moon open, so
	# a first solar open only builds the solar rig (round-4
	# perf: the whole telescope build used to land in one frame).
	# Threaded decodes (round-4 perf): materials start
	# textureless and _poll_texture_loads assigns on arrival;
	# the filtered disc only shows once its map is ready.
	_kick_texture_load(SUN_HMI_PATH)
	_kick_texture_load(SUN_304_PATH)
	_kick_texture_load(SUN_GLOW_PATH)
	_kick_solar_gens()
	# Filtered-Sun rig (sphere/disc/limb/Moon + warm dummies)
	# builds at the first filter press via _ensure_solar_rig -
	# the closed iris needs none of it (round-4 perf).
	_built = true
	# Anything the preload already decoded lands now; the rest
	# streams in over the following frames (_poll_texture_loads).
	_poll_texture_loads()


## Lazy planet/Moon content: real-view discs, rings, moon dots,
## faint stars and the detail rig, built on the first planet open
## (not with the solar rig, so a first solar open stays light).
## Textures still stream in threaded via _poll_texture_loads.
func _ensure_planet_content() -> void:
	if _planet_content_ready:
		return
	_planet_content_ready = true
	if _built_kind == "shader":
		if _planet_shader == null:
			_planet_shader = load(PLANET_SHADER_PATH) as Shader
		if _ring_shader == null:
			_ring_shader = load(RING_SHADER_PATH) as Shader
	if _quad_mesh == null:
		_quad_mesh = _unit_quad_mesh()
	var disc_mesh := _disc_mesh()
	var dot_tex := _dot_texture()
	_kick_texture_load(RING_TEXTURE_PATH)
	# Real-view planet discs (true angular size, textured).
	for body in DISC_BODIES:
		var inst := MeshInstance3D.new()
		inst.mesh = disc_mesh
		inst.top_level = true
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := _planet_material(body, 1)
		inst.material_override = mat
		_disc_mats[body] = mat
		if body == "moon":
			# The sky sync-loads the same 2K Moon surface for its
			# own disc during open(); _poll_texture_loads adopts
			# it for this disc - never a second concurrent decode
			# of the same file (that raced into null textures).
			pass
		else:
			_kick_texture_load(TEXTURE_PATHS[body])
		inst.visible = false
		add_child(inst)
		_discs[body] = inst
	# Saturn rings: far half (priority 0) and near half (priority 2)
	# around the priority-1 disc, so depth-less layering reads right.
	_ring_far = _make_ring_instance(true, 0)
	_ring_near = _make_ring_instance(false, 2)
	# Galilean moon points (real view), drawn after the disc.
	for i in 4:
		var moon_inst := MeshInstance3D.new()
		moon_inst.mesh = _quad_mesh
		moon_inst.top_level = true
		moon_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var dot_mat := _dot_material(dot_tex, 3)
		dot_mat.albedo_color = Color(1.0, 0.98, 0.92, 0.95)
		moon_inst.material_override = dot_mat
		moon_inst.visible = false
		add_child(moon_inst)
		_moon_dots.append(moon_inst)
	# Outer-planet points (real view), drawn after the true-size disc.
	for obody in OUTER_BODIES:
		var outer_inst := MeshInstance3D.new()
		outer_inst.mesh = _quad_mesh
		outer_inst.top_level = true
		outer_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var outer_mat := _dot_material(dot_tex, 3)
		var tint: Color = OUTER_DOT_TINTS[obody]
		outer_mat.albedo_color = Color(tint.r, tint.g, tint.b, 0.95)
		outer_inst.material_override = outer_mat
		outer_inst.visible = false
		add_child(outer_inst)
		_outer_dots[obody] = outer_inst
	# Faint stars to mag 8 (one merged mesh in J2000 coordinates,
	# turned with the sky every frame; rebuilt on aim moves).
	_faint_instance = MeshInstance3D.new()
	_faint_instance.top_level = true
	_faint_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_faint_material = _faint_star_material(dot_tex)
	_faint_instance.material_override = _faint_material
	_faint_instance.visible = false
	add_child(_faint_instance)
	if _faint_catalog == null:
		_kick_faint_load()
	# Detail rig: camera-fixed nodes placed in camera-local space
	# every frame from the pose the explorer is about to apply.
	_detail_root = Node3D.new()
	_detail_root.visible = false
	var camera: Camera3D = _explorer._vm.view.camera
	camera.add_child(_detail_root)
	_detail_disc = MeshInstance3D.new()
	_detail_disc.mesh = disc_mesh
	_detail_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_detail_disc.position = Vector3(0, 0, -DETAIL_DIST)
	_detail_root.add_child(_detail_disc)
	_detail_ring_far = _make_ring_instance(true, 0)
	_detail_ring_far.top_level = false
	_detail_ring_far.reparent(_detail_root)
	_detail_ring_near = _make_ring_instance(false, 2)
	_detail_ring_near.top_level = false
	_detail_ring_near.reparent(_detail_root)
	for i in 4:
		var dm := MeshInstance3D.new()
		dm.mesh = _quad_mesh
		dm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var dm_mat := _dot_material(dot_tex, 3)
		dm_mat.albedo_color = Color(1.0, 0.98, 0.92, 0.95)
		dm.material_override = dm_mat
		dm.visible = false
		_detail_root.add_child(dm)
		_detail_moons.append(dm)
	_poll_texture_loads()


## Frees every telescope node (the detail rig lives under the
## camera, outside this node) and forgets the materials, so a later
## _ensure_built starts clean (renderer change, leaving the tree).
func _teardown() -> void:
	_restore_sky_background()
	# Same filtered-view cleanup as close() for a surviving sky
	# (review P2-1): lift the solar suppression and re-show the
	# live layers, so a direct teardown (renderer switch, leaving
	# the tree) never strands the starfield hidden.
	var sky = _sky() if _explorer != null and is_instance_valid(_explorer) else null
	if sky != null and is_instance_valid(sky):
		sky.set_solar_suppressed(false)
		_refresh_sky_live(sky)
	var nodes: Array = [_detail_root, _detail_ring_far, _detail_ring_near, _detail_disc,
		_ring_far, _ring_near, _faint_instance, _solar_disc, _solar_limb, _solar_moon_disc,
		_solar_detail_root, _warm_disc, _warm_quad]
	for body in _discs:
		nodes.append(_discs[body])
	nodes.append_array(_moon_dots)
	for obody in _outer_dots:
		nodes.append(_outer_dots[obody])
	nodes.append_array(_detail_moons)
	for node in nodes:
		if node != null and is_instance_valid(node) and not (node as Node).is_queued_for_deletion():
			(node as Node).queue_free()
	_discs = {}
	_disc_mats = {}
	_moon_dots = []
	_outer_dots = {}
	_detail_moons = []
	_ring_far = null
	_ring_near = null
	_detail_root = null
	_detail_disc = null
	_detail_ring_far = null
	_detail_ring_near = null
	_faint_instance = null
	_faint_material = null
	_solar_disc = null
	_solar_limb = null
	_solar_moon_disc = null
	_solar_mat = null
	_solar_limb_mat = null
	_solar_moon_mat = null
	_solar_tex = null
	_solar_304_tex = null
	_solar_glow_tex = null
	_solar_moon_tex = null
	_solar_detail_root = null
	_solar_detail_disc = null
	_solar_glow_quad = null
	_solar_304_mat = null
	_solar_glow_mat = null
	_warm_disc = null
	_warm_quad = null
	_solar_warm_stage = 0
	_faint_descriptors = []
	_faint_built_vfov = 0.0
	_ring_tex = null
	_solar_limb_tex = null
	_limb_ready = false
	_moon_tex_ready = false
	_tex_pending.clear()
	_tex_failed.clear()
	# No generation task may outlive the telescope (a task
	# finishing into a freed tree crashed the process at exit).
	for gkey in _gen_tasks.keys():
		var gtid := int(_gen_tasks[gkey])
		if gtid != 0:
			WorkerThreadPool.wait_for_task_completion(gtid)
	_gen_tasks.clear()
	_gen_holder.clear()
	_built = false
	_built_kind = ""
	_planet_content_ready = false


func _exit_tree() -> void:
	# Final disposal under a surviving sky: the same guarded
	# cleanup as close() first (review P2-3), so no suppression
	# or blackened background outlives the telescope. The detail
	# rig hangs under the camera, not under this node: it must
	# go with the telescope instead of leaking on the camera.
	_cleanup_sky_on_exit()
	_teardown()


## A renderer switch while built (tests, captures, graphics change)
## rebuilds materials/meshes for the new kind.
func _check_renderer() -> void:
	var sky = _sky()
	if sky == null or not _built or str(sky.renderer_kind) == _built_kind:
		return
	_teardown()
	_ensure_built()
	if not active:
		_release_textures()
		return
	if detail_active and _disc_mats.has(detail_body):
		_detail_disc.material_override = _disc_mats[detail_body]
	_faint_built_vfov = 0.0
	_refresh(true)


## Disc mesh per renderer: the shader path draws a quad and rebuilds
## the sphere per pixel; the standard fallback draws a real sphere.
func _disc_mesh() -> Mesh:
	if _built_kind == "shader":
		return _quad_mesh
	if _sphere_mesh == null:
		_sphere_mesh = SphereMesh.new()
		_sphere_mesh.radius = 1.0
		_sphere_mesh.height = 2.0
		_sphere_mesh.radial_segments = 48
		_sphere_mesh.rings = 24
	return _sphere_mesh


## Unit quad in the XY plane, corners (+-1, +-1), UV matching a
## texture seen from +Z (the camera side): the top edge has UV.y = 0.
func _unit_quad_mesh() -> ArrayMesh:
	var verts := PackedVector3Array([
		Vector3(-1, 1, 0), Vector3(1, 1, 0), Vector3(1, -1, 0), Vector3(-1, -1, 0)])
	var uvs := PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	var normals := PackedVector3Array([
		Vector3(0, 0, 1), Vector3(0, 0, 1), Vector3(0, 0, 1), Vector3(0, 0, 1)])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Half annulus (angles 0..PI for the far half in ring-local XY
## where +Y is the in-plane north; PI..2PI for the near half),
## radii RING_INNER_RATIO..RING_OUTER_RATIO, UV.x radial fraction.
func _ring_half_mesh(far_half: bool) -> ArrayMesh:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	var steps := 48
	var a0 := 0.0 if far_half else PI
	for i in steps + 1:
		var a := a0 + PI * float(i) / float(steps)
		var dir := Vector2(cos(a), sin(a))
		verts.append(Vector3(dir.x * RING_INNER_RATIO, dir.y * RING_INNER_RATIO, 0))
		uvs.append(Vector2(0.0, 0.5))
		norms.append(Vector3(0, 0, 1))
		verts.append(Vector3(dir.x * RING_OUTER_RATIO, dir.y * RING_OUTER_RATIO, 0))
		uvs.append(Vector2(1.0, 0.5))
		norms.append(Vector3(0, 0, 1))
		if i < steps:
			var b := i * 2
			idx.append_array(PackedInt32Array([b, b + 1, b + 2, b + 1, b + 3, b + 2]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _make_ring_instance(far_half: bool, priority: int) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	inst.mesh = _ring_half_mesh(far_half)
	inst.top_level = true
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat: Material
	if _built_kind == "shader":
		var sm := ShaderMaterial.new()
		sm.shader = _ring_shader
		sm.render_priority = priority
		sm.set_shader_parameter("ring_texture", _ring_tex)
		mat = sm
	else:
		var std := StandardMaterial3D.new()
		std.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		std.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		std.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		std.cull_mode = BaseMaterial3D.CULL_DISABLED
		std.render_priority = priority
		# No mipmaps: the radial strip blurred its divisions.
		std.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
		std.albedo_texture = _ring_tex
		mat = std
	inst.material_override = mat
	inst.visible = false
	add_child(inst)
	return inst


func _planet_material(body: String, priority: int) -> Material:
	# No texture here: decodes run threaded (round-4 perf) and
	# _poll_texture_loads assigns via _set_disc_texture; until
	# then the disc stays hidden (_disc_texture_ready gates it).
	if _built_kind == "shader":
		var sm := ShaderMaterial.new()
		sm.shader = _planet_shader
		sm.render_priority = priority
		sm.set_shader_parameter("alpha_scale", 0.0)
		return sm
	# Standard fallback: an opaque textured sphere (back faces
	# culled, depth written) -- the rings and moon points layer
	# around it by real depth.
	var std := StandardMaterial3D.new()
	std.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	std.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	std.cull_mode = BaseMaterial3D.CULL_BACK
	std.render_priority = priority
	return std


## Equirectangular filtered-Sun texture (1024x512, generated once):
## warm orange-yellow with fine granulation noise and soft limb
## darkening baked against the texture-centre longitude - the one
## longitude the sphere basis keeps facing the observer, so the
## limb profile stays correct from the eyepiece (Stage C replaces
## the surface content with real SDO maps; the limb profile and
## orientation contract stay). No spots are invented here.
func _solar_texture() -> Texture2D:
	var w := 1024
	var h := 512
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var base := Color(1.0, 0.70, 0.24)
	var limb := Color(0.92, 0.42, 0.10)
	for y in h:
		var lat := (0.5 - float(y) / float(h)) * PI
		var cos_lat := cos(lat)
		for x in w:
			var lon := (float(x) / float(w) - 0.5) * TAU
			var mu := clampf(cos_lat * cos(lon), 0.0, 1.0)
			var prof := 0.42 + 0.58 * pow(mu, 0.62)
			var cell := Vector2i(x / 4, y / 4)
			var hash_v: float = fposmod(sin(float(cell.x) * 12.9898 + float(cell.y) * 78.233) * 43758.5453, 1.0)
			var grain := 0.96 + 0.08 * hash_v
			var col := limb.lerp(base, clampf((prof - 0.42) / 0.58, 0.0, 1.0))
			# Far-side texels (mu clamped at 0) stay at limb colour;
			# they are back-face culled and never seen.
			img.set_pixel(x, y, Color(col.r * prof * grain, col.g * prof * grain, col.b * prof * grain))
	return ImageTexture.create_from_image(img)


## Grayscale limb profile for the multiply overlay sphere:
## white at the texture-centre longitude/latitude (the point
## facing the observer), darkening smoothly to the limb - the
## same profile as the Stage-B generated texture, without colour.
static func _limb_overlay_texture() -> Texture2D:
	return ImageTexture.create_from_image(_limb_overlay_image())


static func _limb_overlay_image() -> Image:
	var w := 512
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	for y in h:
		var lat := (0.5 - float(y) / float(h)) * PI
		var cos_lat := cos(lat)
		for x in w:
			var lon := (float(x) / float(w) - 0.5) * TAU
			var mu: float = clampf(cos_lat * cos(lon), 0.0, 1.0)
			var prof: float = 0.40 + 0.60 * pow(mu, 0.62)
			img.set_pixel(x, y, Color(prof, prof, prof))
	return img


## Crisp Moon silhouette texture: fully black inside r < 0.985
## of the quad half-size, antialiased edge over the last ~1.5%
## (about 1-2 px on screen at any zoom - NOT the soft star dot).
static func _moon_silhouette_texture() -> Texture2D:
	return ImageTexture.create_from_image(_moon_silhouette_image())


static func _moon_silhouette_image() -> Image:
	var size := 512
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var centre := (size - 1) * 0.5
	for y in size:
		for x in size:
			var d := Vector2(float(x) - centre, float(y) - centre).length() / (size * 0.5)
			var a := 0.0
			if d < 1.0:
				var u := clampf((d - 0.985) / 0.015, 0.0, 1.0)
				a = 1.0 - u * u * (3.0 - 2.0 * u)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return img


## Soft radial dot (moon points, both renderer kinds).
func _dot_texture() -> Texture2D:
	var size := 32
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center := Vector2(size * 0.5, size * 0.5)
	for y in size:
		for x in size:
			var d := center.distance_to(Vector2(x + 0.5, y + 0.5)) / (size * 0.5)
			var a := clampf(1.0 - smoothstep(0.55, 1.0, d), 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


func _dot_material(tex: Texture2D, priority: int) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_texture = tex
	mat.vertex_color_use_as_albedo = true
	mat.render_priority = priority
	return mat


func _faint_star_material(dot_tex: Texture2D) -> StandardMaterial3D:
	# Same soft radial dot as the moon points: without the texture
	# the merged quads render as hard squares. albedo_color carries
	# the live star visibility x weather factor (set each refresh).
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_texture = dot_tex
	mat.vertex_color_use_as_albedo = true
	mat.render_priority = 0
	return mat


## --- Per-frame driving (called from SkyExplorer.update_camera) ---

## Tracking + zoom mapping for this frame: a followed target keeps
## the aim on it (live by id), stopping at the horizon; the camera
## FOV follows the eyepiece field; the Sun block is judged on THIS
## frame's aim; everything is placed for the pose the explorer
## applies right after.
func prepare_aim(delta: float) -> void:
	_poll_texture_loads()
	if not active:
		return
	_check_renderer()
	_frame_bases()
	# Filter slide runs on real delta; the filtered view ends by
	# itself (back to observing) when the Sun sets or weather
	# hides it - never a frozen disc.
	if filter_state == "sliding":
		_filter_slide = clampf(_filter_slide + minf(maxf(0.0, delta), FILTER_STEP_MAX_SECONDS) / FILTER_SLIDE_SECONDS, 0.0, 1.0)
		# The iris waits for its data: the slide plate stays
		# covering until the HMI map, limb overlay and Moon
		# silhouette are all ready - never a blank disc.
		if _filter_slide >= 1.0 and _solar_tex != null and _limb_ready and _moon_tex_ready:
			filter_state = "on"
	# Solar first-draw warm-up: one material per frame while the
	# filter is off (iris) or sliding, spread over the slide.
	if target_id == "sun" and filter_state in ["off", "sliding"]:
		_advance_solar_warmup()
	elif target_id == "sun" and solar_detail_active and _solar_warm_stage < 5:
		_advance_solar_warmup()
	if target_id == "sun" and not _solar_sun_visible():
		filter_state = "off"
		_filter_slide = 0.0
		target_id = ""
		close()
		return
	if detail_active:
		target_id = "planet:" + detail_body
	if not target_id.is_empty():
		_track_target(delta)
	_explorer.fov_deg = vfov_for_field(field_deg)
	var sky0 = _sky()
	if sky0 != null:
		sky0.set_star_pixel_size(true, float(_explorer._vm.viewport.size.y), _explorer.fov_deg)
	_update_sun_block()
	if not detail_active and faint_cone_outrun(SkyExplorer_basis_dir(_explorer.az_deg, _explorer.el_deg)):
		# A fast drag outran the cone's margin: rebuild in THIS frame,
		# never leave a starless crescent at the eyepiece's leading edge.
		_maybe_rebuild_faint(SkyExplorer_basis_dir(_explorer.az_deg, _explorer.el_deg), true)
	var now := Time.get_ticks_msec()
	if now - _refresh_msec >= REFRESH_MSEC:
		_refresh(false)
	else:
		_place_frame()


## Whether the aim left the faint cone's safety margin (cone radius
## 0.85 field + 0.75 deg vs the eyepiece's 0.5 field): past
## 0.30 field + 0.60 deg the leading edge would run out of stars.
func faint_cone_outrun(aim: Vector3) -> bool:
	if _faint_built_aim.length_squared() <= 0.0:
		return false
	return rad_to_deg(_faint_built_aim.angle_to(aim)) > field_deg * 0.30 + 0.60


## Sun block for the current aim, every frame (a drag must never
## leave the eyepiece on the Sun for a refresh tick).
func _update_sun_block() -> void:
	var sky = _sky()
	if sky == null:
		_sun_blocked = false
		return
	_sun_blocked = sun_blocks_aim(SkyExplorer_basis_dir(_explorer.az_deg, _explorer.el_deg), sky.sun_dir)
	if _sun_blocked and not _sun_blocked_prev:
		_explorer._play_voice_for({"kind": "sun", "name_key": "sun"})
	_sun_blocked_prev = _sun_blocked


## Whether an aim direction must close the iris: within
## SUN_BLOCK_DEG of a Sun the sky still draws (above -2 degrees,
## the lower edge of its disc fade).
static func sun_blocks_aim(aim: Vector3, sun_dir: Vector3) -> bool:
	if sun_dir.length_squared() < 0.000001 or aim.length_squared() < 0.000001:
		return false
	var s := sun_dir.normalized()
	if s.y <= sin(deg_to_rad(SUN_BLOCK_ALT_DEG)):
		return false
	return rad_to_deg(aim.normalized().angle_to(s)) < SUN_BLOCK_DEG


## This frame's rotations: equator of date -> world (planets, moons)
## and J2000 -> world (poles, stars), from the sky's live JD.
func _frame_bases() -> void:
	var sky = _sky()
	var state = _state()
	if sky == null or state == null:
		return
	var jd: float = sky.telescope_jd()
	if not is_finite(jd):
		return
	var lat := float(state.latitude_deg)
	var lon := float(state.longitude_deg)
	_date_basis = SkyMath.celestial_to_world_basis(SkyMath.lst_rad(jd, lon), deg_to_rad(lat))
	_j2000_basis = sky._last_basis if sky._has_basis else SkyMath.j2000_to_world_basis(jd, lat, lon, true)


## Shared ephemeris for the five disc planets, their disc geometry
## and Jupiter's moons: one Sun, one planet batch, disc states fed
## the same planet/Sun data, moons fed Jupiter's state. Reused while
## the JD stays within EPH_REUSE_JD (directions are re-rotated per
## frame from their equator-of-date vectors).
func _ensure_ephemeris() -> void:
	var sky = _sky()
	var state = _state()
	if sky == null or state == null:
		return
	var jd: float = sky.telescope_jd()
	if not is_finite(jd):
		return
	var lat := float(state.latitude_deg)
	var lon := float(state.longitude_deg)
	if is_finite(_eph_jd) and absf(jd - _eph_jd) <= EPH_REUSE_JD and lat == _eph_lat and lon == _eph_lon:
		return
	var sun := SunMoon.sun_state(jd, lat, lon)
	_eph_sun = sun
	_eph_moon = SunMoon.moon_state(jd, lat, lon)
	_eph_planets = {}
	_eph_discs = {}
	for entry in Planets.all_planets(jd, lat, lon, true):
		var ps: Dictionary = entry
		var body := str(ps.get("body_key", ""))
		if body in DISC_BODIES:
			_eph_planets[body] = ps
			_eph_discs[body] = PlanetDisc.disc_state(body, jd, lat, lon, ps, sun)
	_eph_jup = JupiterMoons.jupiter_moons(jd, lat, lon, _eph_planets.get("jupiter", {}))
	_eph_jd = jd
	_eph_lat = lat
	_eph_lon = lon
	eph_computations += 1


## The shared outer-planet telescope rule fed from the live sky:
## Uranus/Neptune are telescope-only bodies (never in the planet
## layer), shown when SkyVisibility.outer_planet_telescope_shown
## accepts their live direction and magnitude. `size_scale` may be
## passed by the 5 Hz refresh (read once per refresh from the same
## atlas snapshot the resolver uses); a negative value reads the
## live snapshot here (one-off entry checks).
func _outer_shown(body: String, sky, state, size_scale := -1.0) -> bool:
	var dir := _planet_dir(body)
	if dir == Vector3.ZERO:
		return false
	var ps: Dictionary = _eph_planets.get(body, {})
	var moon_sep := 180.0
	if sky.moon_dir != Vector3.ZERO:
		moon_sep = rad_to_deg(dir.angle_to(sky.moon_dir))
	if size_scale < 0.0:
		size_scale = float(sky.atlas_context().get("planet_size_scale", 1.0))
	return SkyVisibility.outer_planet_telescope_shown(
		rad_to_deg(asin(clampf(dir.y, -1.0, 1.0))), float(ps.get("vmag", 99.0)),
		moon_sep,
		float(sky._star_mag_limit), float(sky._sky_vis.get("planet_visibility", 0.0)),
		bool(state.is_astronomical()) and str(sky.renderer_kind) != "off",
		bool(state.planets_enabled), sun_blocks_aim(dir, sky.sun_dir), size_scale)


## World direction of a disc planet this frame ({} state = ZERO).
func _planet_dir(body: String) -> Vector3:
	var ps: Dictionary = _eph_planets.get(body, {})
	if ps.is_empty() or not (ps.get("eq_dir_date") is Vector3):
		return Vector3.ZERO
	return (_date_basis * (ps["eq_dir_date"] as Vector3)).normalized()


## Aims az/el at the followed object's fresh direction (by id,
## faint stars included). Below the horizon the aim stops AT the
## horizon (el = 0, azimuth still tracked) so the landscape shows
## and nothing errors; the target is kept.
func _track_target(delta: float) -> void:
	if target_id == "sun":
		# Solar mode only (filter path): aim follows the live Sun
		# direction; _descriptor_by_id("sun") stays {} for every
		# other path. A setting Sun settles the aim on the horizon
		# (and prepare_aim ends the solar view) - never an error.
		var ssky = _sky()
		var sdir: Vector3 = ssky.sun_dir if ssky != null else Vector3.ZERO
		if sdir.length_squared() < 0.000001 or sdir.y <= 0.0:
			_explorer.el_deg = move_toward(_explorer.el_deg, 0.0, 10.0 * maxf(delta, 0.0))
			return
		_explorer.az_deg = fposmod(rad_to_deg(atan2(sdir.x, -sdir.z)), 360.0)
		_explorer.el_deg = clampf(rad_to_deg(asin(clampf(sdir.y, -1.0, 1.0))), 0.0, 90.0)
		return
	var descriptor := _descriptor_by_id(target_id)
	if descriptor.is_empty():
		# The followed object set (or vanished): the aim settles
		# onto the horizon and stops there -- landscape in view,
		# no error, telescope stays usable.
		_explorer.el_deg = move_toward(_explorer.el_deg, 0.0, 10.0 * maxf(delta, 0.0))
		return
	var dir_value = descriptor.get("dir", Vector3.ZERO)
	if not dir_value is Vector3 or (dir_value as Vector3).length_squared() < 0.000001:
		return
	var dir: Vector3 = (dir_value as Vector3).normalized()
	_explorer.az_deg = fposmod(rad_to_deg(atan2(dir.x, -dir.z)), 360.0)
	_explorer.el_deg = clampf(rad_to_deg(asin(clampf(dir.y, -1.0, 1.0))), 0.0, 90.0)


## Fresh descriptor for an id, cheap enough for every frame:
## planets from the shared ephemeris, the explorer's live selection
## (its own 200 ms refresh), faint stars from their J2000 vector;
## anything else from a sky_objects rescan throttled to
## REFRESH_MSEC (in between the cached direction is reused).
func _descriptor_by_id(id: String) -> Dictionary:
	if id.is_empty() or id == "sun":
		return {}
	if id.begins_with("planet:") and id.trim_prefix("planet:") in DISC_BODIES:
		_ensure_ephemeris()
		var body := id.trim_prefix("planet:")
		var pdir := _planet_dir(body)
		if pdir != Vector3.ZERO:
			return {"id": id, "kind": "planet", "body_key": body, "dir": pdir}
	if str(_explorer.selected.get("id", "")) == id:
		_explorer.refresh_selection_dir()
		if str(_explorer.selected.get("id", "")) == id:
			return _explorer.selected
	if _explorer.has_method("atlas_descriptor_by_id"):
		var atlas_desc: Dictionary = _explorer.atlas_descriptor_by_id(id)
		if not atlas_desc.is_empty():
			return atlas_desc
	if id.begins_with("star:faint:"):
		for entry in _faint_descriptors:
			var found: Dictionary = entry
			if str(found.get("id", "")) == id:
				return _fresh_faint(found)
		return {}
	var now := Time.get_ticks_msec()
	if str(_target_cache.get("id", "")) == id and now - _target_cache_msec < REFRESH_MSEC:
		return _target_cache
	_target_cache_msec = now
	_target_cache = {}
	var sky = _sky()
	if sky == null:
		return {}
	for entry in sky.visible_sky_objects(true, SkyPicker.DEFAULT_STAR_MAG_LIMIT):
		var found2: Dictionary = entry
		if str(found2.get("id", "")) == id:
			_target_cache = found2
			break
	return _target_cache


## A faint-star descriptor re-pointed for the current instant from
## its stored J2000 vector (the cone build's dir goes stale).
func _fresh_faint(found: Dictionary) -> Dictionary:
	if not (found.get("j2000_dir") is Vector3):
		return found
	var fresh := found.duplicate()
	fresh["dir"] = (_j2000_basis * (found["j2000_dir"] as Vector3)).normalized()
	return fresh


## Heavy tick (~5 Hz, or forced): shared ephemeris, the planet
## layer's visibility verdicts, the faint-star cone and its
## brightness; then this frame's placement.
func _refresh(force: bool) -> void:
	_poll_texture_loads()
	if target_id in DISC_BODIES:
		_ensure_planet_content()
	_refresh_msec = Time.get_ticks_msec()
	var sky = _sky()
	var state = _state()
	if sky == null or state == null or not _built:
		return
	if not is_finite(float(sky.telescope_jd())):
		return
	_frame_bases()
	_ensure_ephemeris()
	_visible_bodies = {}
	if sky.planet_layer != null:
		for entry in sky.planet_layer.live_planets():
			_visible_bodies[str((entry as Dictionary).get("body_key", ""))] = true
	# Uranus/Neptune never enter the planet layer (its include_outer
	# stays off in the naked-eye sky); the telescope adds them by the
	# shared rule (SkyVisibility.outer_planet_telescope_shown, the
	# same function the resolver uses for status telescope_only).
	var outer_size_scale := float(sky.atlas_context().get("planet_size_scale", 1.0))
	for body in OUTER_BODIES:
		if _outer_shown(body, sky, state, outer_size_scale):
			_visible_bodies[body] = true
	if not detail_active:
		_maybe_rebuild_faint(SkyExplorer_basis_dir(_explorer.az_deg, _explorer.el_deg), force)
	if _faint_material != null:
		var f := clampf(float(sky._visibility) * float(sky._star_weather_att), 0.0, 1.0)
		_faint_material.albedo_color = Color(f, f, f, 1.0)
	_place_frame()


static func SkyExplorer_basis_dir(az_deg: float, el_deg: float) -> Vector3:
	var az := deg_to_rad(az_deg)
	var el := deg_to_rad(el_deg)
	return Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el))


## Per-frame placement for the pose the explorer applies right after
## prepare_aim (camera basis from az/el, not last frame's camera).
func _place_frame() -> void:
	if not _built:
		return
	# The real view (any target, incl. faint stars on an empty
	# field) needs the planet content; the solar/shutter paths
	# never reach this branch, so they stay light.
	_ensure_planet_content()
	var sky = _sky()
	if sky == null or not active:
		_hide_all()
		return
	var cam_basis: Basis = _explorer.basis_of(_explorer.az_deg, _explorer.el_deg)
	var eye: Vector3 = _explorer._eye
	var sun_dir: Vector3 = sky.sun_dir
	var aim := SkyExplorer_basis_dir(_explorer.az_deg, _explorer.el_deg)
	# The real view draws its own star cone; the stylized detail
	# keeps the sky's (constant-pixel) starfield as its backdrop.
	if bool(sky.stars_suppressed) != (not detail_active):
		sky.set_stars_suppressed(not detail_active)
	if filter_state == "on" and target_id == "sun":
		# Filtered Sun: nothing but the Sun sphere and (where it
		# overlaps) the Moon's black silhouette on black. The whole
		# sky hides through its own solar-suppression flag (review
		# P2-1): refresh keeps the dome/star mesh and both discs
		# hidden for the whole view, and clearing the flag on the
		# way out brings every live layer back - never a direct
		# child poke, which nothing re-shows.
		_blacken_sky_background()
		sky.set_solar_suppressed(true)
		for body in _discs:
			(_discs[body] as MeshInstance3D).visible = false
		_ring_far.visible = false
		_ring_near.visible = false
		for dot in _moon_dots:
			(dot as MeshInstance3D).visible = false
		for obody in _outer_dots:
			(_outer_dots[obody] as MeshInstance3D).visible = false
		_faint_instance.visible = false
		_detail_root.visible = false
		if solar_detail_active:
			if _solar_disc != null:
				_solar_disc.visible = false
			if _solar_limb != null:
				_solar_limb.visible = false
			if _solar_moon_disc != null:
				_solar_moon_disc.visible = false
			_place_solar_detail(cam_basis)
		else:
			if _solar_detail_root != null:
				_solar_detail_root.visible = false
			_place_solar(cam_basis, eye)
		return
	_restore_sky_background()
	sky.set_solar_suppressed(false)
	if _solar_disc != null:
		_solar_disc.visible = false
	if _solar_limb != null:
		_solar_limb.visible = false
	if _solar_moon_disc != null:
		_solar_moon_disc.visible = false
	if _solar_detail_root != null:
		_solar_detail_root.visible = false
	if detail_active:
		for body in _discs:
			(_discs[body] as MeshInstance3D).visible = false
		_ring_far.visible = false
		_ring_near.visible = false
		for dot in _moon_dots:
			(dot as MeshInstance3D).visible = false
		for obody in _outer_dots:
			(_outer_dots[obody] as MeshInstance3D).visible = false
		_faint_instance.visible = false
		_place_detail(cam_basis, sun_dir)
		return
	_detail_root.visible = false
	_detail_ring_far.visible = false
	_detail_ring_near.visible = false
	_place_real_discs(cam_basis, eye, sun_dir, aim)
	_place_moons(cam_basis, eye, aim)
	_place_outer_dots(cam_basis, eye)
	_faint_instance.visible = _faint_instance.mesh != null
	if _faint_instance.visible:
		_faint_instance.global_transform = Transform3D(
			_j2000_basis.scaled(Vector3.ONE * faint_radius()), eye)


## Radius of the faint-star shell: between the Moon disc (0.98 of
## the sky's body radius) and the star sphere.
func faint_radius() -> float:
	var sky = _sky()
	var radius := 225.0
	if sky != null and float(sky._bodies_radius) > 0.0:
		radius = float(sky._bodies_radius)
	return radius * FAINT_RADIUS_FACTOR


## Disc placement basis: camera billboard rolled so the disc's
## local +Y follows the projected pole on screen, scaled to the
## planet's true angular radii.
func _disc_basis(cam_basis: Basis, pole_world: Vector3, toward: Vector3, scale_x: float, scale_y: float) -> Basis:
	var right0 := cam_basis.x.normalized()
	var up0 := cam_basis.y.normalized()
	var north_t := pole_world - toward * pole_world.dot(toward)
	var roll := 0.0
	if north_t.length_squared() > 0.000001:
		north_t = north_t.normalized()
		roll = atan2(north_t.dot(right0), north_t.dot(up0))
	var up := (up0 * cos(roll) + right0 * sin(roll)).normalized()
	var right := (right0 * cos(roll) - up0 * sin(roll)).normalized()
	return Basis(right * scale_x, up * scale_y, toward)


## Standard-fallback sphere basis: local +Y along the planet pole,
## local -Z toward the observer's meridian (SphereMesh UV u = 0.5,
## the texture's centre longitude), +X = east (UV u grows to the
## observer's right, as on a globe seen from outside).
func _sphere_basis(pole_world: Vector3, toward: Vector3, r_eq: float, r_pol: float, cam_basis: Basis) -> Basis:
	var y_axis := pole_world.normalized()
	var meridian := toward - y_axis * toward.dot(y_axis)
	if meridian.length_squared() < 0.000001:
		meridian = cam_basis.z - y_axis * cam_basis.z.dot(y_axis)
	var z_axis := -meridian.normalized()
	var x_axis := y_axis.cross(z_axis).normalized()
	return Basis(x_axis * r_eq, y_axis * r_pol, z_axis * r_eq)


## Screen roll (degrees, clockwise from up when viewed) of the
## projected pole at `dir` for the current camera -- the angle the
## orientation tests compare against.
func north_screen_angle_deg(dir: Vector3, pole_world: Vector3) -> float:
	var cam_basis: Basis = _explorer._vm.view.camera.global_transform.basis
	var toward := -dir.normalized()
	var north_t := pole_world - toward * pole_world.dot(toward)
	if north_t.length_squared() <= 0.000001:
		return 0.0
	north_t = north_t.normalized()
	return rad_to_deg(atan2(north_t.dot(cam_basis.x.normalized()), north_t.dot(cam_basis.y.normalized())))


## Screen angle of the detail disc's local +Y (its texture north /
## pole) in camera space; 0 when detail is off.
func detail_screen_angle_deg() -> float:
	if not detail_active or _detail_disc == null:
		return 0.0
	var cam_basis: Basis = _explorer._vm.view.camera.global_transform.basis
	var up_world := _detail_disc.global_transform.basis.y.normalized()
	return rad_to_deg(atan2(up_world.dot(cam_basis.x.normalized()), up_world.dot(cam_basis.y.normalized())))


## Direction from the planet to the Sun in world space (AU units:
## the geocentric Sun sits ~1 AU along sun_dir, the planet at its
## topocentric range along dir). The phase terminator needs THIS
## vector, not the geocentric Sun direction -- at opposition the
## two differ by the target's own direction, and using the wrong
## one darkens half the disc.
func _sun_from_planet(sun_dir: Vector3, dir: Vector3, range_au: float) -> Vector3:
	var v := sun_dir - dir * range_au
	return v.normalized() if v.length_squared() > 0.000001 else sun_dir


func _write_disc_uniforms(mat: Material, pole_world: Vector3, sun_dir: Vector3, toward: Vector3, right_axis: Vector3, up_axis: Vector3) -> void:
	if mat is ShaderMaterial:
		var sm := mat as ShaderMaterial
		sm.set_shader_parameter("u_right", right_axis)
		sm.set_shader_parameter("u_up", up_axis)
		sm.set_shader_parameter("u_toward", toward)
		sm.set_shader_parameter("u_pole", pole_world)
		sm.set_shader_parameter("u_sun", sun_dir)
		sm.set_shader_parameter("alpha_scale", 1.0)


## World/local basis of one planet body (quad billboard on the
## shader path, oriented sphere on the standard fallback).
func _body_basis(cam_basis: Basis, pole_world: Vector3, toward: Vector3, r_eq: float, r_pol: float) -> Basis:
	if _built_kind == "shader":
		return _disc_basis(cam_basis, pole_world, toward, r_eq, r_pol)
	return _sphere_basis(pole_world, toward, r_eq, r_pol, cam_basis)


## Rotating Sun basis: local +Y along the rotation pole (world),
## local -Z along the Carrington longitude-180 equator direction
## (SphereMesh texture centre u=0.5 faces the observer, and the
## map's u is Carrington longitude / 360), so the disc centre
## shows longitude L0 at its true place - world up/right, never
## mirrored. Longitude increases westward (the rotation sense,
## right-hand positive about the pole); the comparison render
## against the real 2026-08-12 HMI image pins the sign.
static func _sun_rotation_basis(pole_world: Vector3, toward: Vector3, l0_deg: float, radius: float) -> Basis:
	var y_axis := pole_world.normalized()
	var meridian := toward - y_axis * toward.dot(y_axis)
	if meridian.length_squared() < 0.000001:
		meridian = y_axis.cross(toward)
		if meridian.length_squared() < 0.000001:
			meridian = Vector3.RIGHT
	meridian = meridian.normalized()
	var lon180: Vector3 = meridian.rotated(y_axis, deg_to_rad(180.0 - l0_deg))
	var z_axis := -lon180
	var x_axis := y_axis.cross(z_axis).normalized()
	return Basis(x_axis * radius, y_axis * radius, z_axis * radius)


## Big-picture (304 A) placement on the camera rig, mirroring
## _place_detail: the red sphere oriented by the same rotation
## basis, the glow quad camera-fixed behind it. The Moon
## silhouette never appears here (it belongs to the filtered
## white-light view only).
func _place_solar_detail(cam_basis: Basis) -> void:
	_ensure_solar_detail()
	if _solar_detail_root == null or _solar_detail_disc == null:
		return
	var sky = _sky()
	var sun_dir: Vector3 = sky.sun_dir if sky != null else Vector3.ZERO
	if sun_dir.length_squared() < 0.000001 or _solar_304_tex == null:
		_solar_detail_root.visible = false
		return
	var pole_world: Vector3 = (_j2000_basis * SkyMath.j2000_unit_vector(deg_to_rad(SUN_POLE_RA_DEG), deg_to_rad(SUN_POLE_DEC_DEG))).normalized()
	var jd_now: float = float(sky.telescope_jd())
	var l0_deg := 0.0
	if is_finite(jd_now):
		l0_deg = float(SolarRotation.pb0l0(jd_now).get("L0_deg", 0.0))
	var geo := eyepiece_geometry()
	var radius_px: float = float(geo["radius"]) * _solar_detail_frac
	var vfov := deg_to_rad(_explorer.fov_deg)
	var half := DETAIL_DIST * tan(vfov * 0.5) * radius_px / maxf(1.0, _explorer._size.y * 0.5)
	var world_basis := _sun_rotation_basis(pole_world, -sun_dir.normalized(), l0_deg, half)
	var inv := cam_basis.inverse()
	_solar_detail_disc.transform = Transform3D(inv * world_basis, Vector3(0.0, 0.0, -DETAIL_DIST))
	_solar_glow_quad.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * half / 0.62), Vector3(0.0, 0.0, -DETAIL_DIST * 1.02))
	_solar_detail_root.visible = true


## Filtered Sun placement: the textured sphere at the Sun's live
## topocentric direction and true angular radius, oriented with
## the celestial pole (local +Y along the pole, texture centre
## facing the observer - the limb profile's contract) so world up
## and right stay true and nothing is mirrored. The Moon's black
## silhouette sits a touch nearer on its own live direction at
## its true semidiameter, shown only where the discs overlap.
func _place_solar(cam_basis: Basis, eye: Vector3) -> void:
	var sky = _sky()
	if sky == null:
		return
	_ensure_solar_rig()
	if _solar_disc == null:
		return
	var sun_dir: Vector3 = sky.sun_dir
	var moon_dir: Vector3 = sky.moon_dir
	# Until the threaded HMI decode lands (first open, or a
	# renderer-switch rebuild mid-view) the disc stays hidden -
	# never an untextured sphere.
	if sun_dir.length_squared() < 0.000001 or _solar_tex == null:
		_solar_disc.visible = false
		_solar_limb.visible = false
		_solar_moon_disc.visible = false
		return
	_ensure_ephemeris()
	var sun_radius_deg := 0.265
	if not _eph_sun.is_empty():
		sun_radius_deg = float(_eph_sun.get("angular_diameter_deg", 0.53)) * 0.5
	var moon_radius_deg := 0.26
	if not _eph_moon.is_empty():
		moon_radius_deg = float(_eph_moon.get("semidiameter_deg", 0.26))
	var pole_world: Vector3 = (_j2000_basis * SkyMath.j2000_unit_vector(deg_to_rad(SUN_POLE_RA_DEG), deg_to_rad(SUN_POLE_DEC_DEG))).normalized()
	var r_sun := tan(deg_to_rad(sun_radius_deg)) * DISC_RADIUS
	var jd_now: float = float(sky.telescope_jd())
	var l0_deg := 0.0
	if is_finite(jd_now):
		l0_deg = float(SolarRotation.pb0l0(jd_now).get("L0_deg", 0.0))
	var sun_basis := _sun_rotation_basis(pole_world, -sun_dir.normalized(), l0_deg, r_sun)
	_solar_disc.global_transform = Transform3D(sun_basis, eye + sun_dir.normalized() * DISC_RADIUS)
	_solar_disc.visible = true
	_solar_limb.global_transform = Transform3D(_sphere_basis(pole_world, -sun_dir.normalized(), r_sun * 1.003, r_sun * 1.003, cam_basis), eye + sun_dir.normalized() * DISC_RADIUS)
	_solar_limb.visible = true
	var overlap := false
	if moon_dir.length_squared() > 0.000001:
		var sep := rad_to_deg(sun_dir.normalized().angle_to(moon_dir.normalized()))
		overlap = sep < sun_radius_deg + moon_radius_deg
	if overlap:
		# Size from the actual placement distance (0.97x, so the
		# silhouette draws in front of the Sun sphere): sizing for
		# DISC_RADIUS here made the Moon ~3.1% oversized (review P3-1).
		var moon_dist := DISC_RADIUS * 0.97
		var r_moon := tan(deg_to_rad(moon_radius_deg)) * moon_dist
		var moon_basis := _disc_basis(cam_basis, pole_world, -moon_dir.normalized(), r_moon, r_moon)
		_solar_moon_disc.global_transform = Transform3D(moon_basis, eye + moon_dir.normalized() * moon_dist)
	_solar_moon_disc.visible = overlap


## Real view: each bright planet the sky shows, near the aim, as a
## true-size textured disc at its sky direction (plus Saturn's
## true-size rings). The Moon keeps its own disc in the sky.
func _place_real_discs(cam_basis: Basis, eye: Vector3, sun_dir: Vector3, aim: Vector3) -> void:
	var rings_shown := false
	for body in DISC_BODIES:
		var inst: MeshInstance3D = _discs[body]
		var ds: Dictionary = _eph_discs.get(body, {})
		var dir := _planet_dir(body)
		if ds.is_empty() or dir == Vector3.ZERO or not _visible_bodies.has(body) \
				or not _disc_texture_ready(body) \
				or rad_to_deg(dir.angle_to(aim)) > field_deg + 1.0:
			inst.visible = false
			continue
		var pole_world: Vector3 = (_j2000_basis * (ds["pole_dir_j2000"] as Vector3)).normalized()
		var toward := -dir
		var r_eq := tan(deg_to_rad(float(ds["angular_diameter_deg"]) * 0.5)) * DISC_RADIUS
		var r_pol := tan(deg_to_rad(float(ds["angular_diameter_polar_deg"]) * 0.5)) * DISC_RADIUS
		var b := _body_basis(cam_basis, pole_world, toward, r_eq, r_pol)
		inst.global_transform = Transform3D(b, eye + dir * DISC_RADIUS)
		inst.visible = true
		_write_disc_uniforms(_disc_mats[body], pole_world,
			_sun_from_planet(sun_dir, dir, float(ds.get("range_au", 5.0))), toward,
			b.x.normalized(), b.y.normalized())
		if body == "saturn":
			var ring_b := _ring_basis(pole_world, toward, r_eq, cam_basis)
			var tf := Transform3D(ring_b, eye + dir * DISC_RADIUS)
			_ring_far.global_transform = tf
			_ring_near.global_transform = tf
			_set_ring_priorities(_ring_far, _ring_near, ring_b, toward)
			rings_shown = true
	_ring_far.visible = rings_shown
	_ring_near.visible = rings_shown


## Ring basis: local Z along the pole, scaled by the equatorial
## radius (the half meshes carry the ring radii).
func _ring_basis(pole_world: Vector3, toward: Vector3, req: float, cam_basis: Basis) -> Basis:
	var z_axis := pole_world.normalized()
	var x_axis := z_axis.cross(toward)
	if x_axis.length_squared() < 0.000001:
		x_axis = cam_basis.x.normalized()
	else:
		x_axis = x_axis.normalized()
	var y_axis := z_axis.cross(x_axis).normalized()
	return Basis(x_axis * req, y_axis * req, z_axis * req)


## The far mesh spans local y >= 0, the near mesh y <= 0. Whichever
## half faces the camera draws after the disc (priority 2), the
## other before it (0). Swap by material priority, never by
## rotating (the halves stay put).
func _set_ring_priorities(far_inst: MeshInstance3D, near_inst: MeshInstance3D, ring_b: Basis, toward: Vector3) -> void:
	var near_is_plus_y := ring_b.y.normalized().dot(toward) >= 0.0
	(far_inst.material_override as Material).render_priority = 2 if near_is_plus_y else 0
	(near_inst.material_override as Material).render_priority = 0 if near_is_plus_y else 2


## Galilean moons as points at their true offsets (real view), only
## while Jupiter itself is shown; moons hidden behind the disc stay
## hidden.
func _place_moons(cam_basis: Basis, eye: Vector3, aim: Vector3) -> void:
	var moons: Array = _eph_jup.get("moons", [])
	var jupiter_shown := (_discs["jupiter"] as MeshInstance3D).visible
	var vfov_rad := deg_to_rad(_explorer.fov_deg)
	var vp_h := maxf(1.0, float(_explorer._vm.viewport.size.y))
	# Point size: constant ~6 px regardless of zoom (true size is
	# ~1 arcsec and would vanish; the OFFSETS stay true).
	var half_world := MOON_DOT_RADIUS * tan(vfov_rad * 0.5) * 6.0 / vp_h * 0.5
	var b := cam_basis.scaled(Vector3.ONE * half_world)
	for i in _moon_dots.size():
		var inst: MeshInstance3D = _moon_dots[i]
		if not jupiter_shown or i >= moons.size():
			inst.visible = false
			continue
		var moon: Dictionary = moons[i]
		if bool(moon.get("behind_disc", false)) or not (moon.get("eq_dir_date") is Vector3):
			inst.visible = false
			continue
		var dir: Vector3 = (_date_basis * (moon["eq_dir_date"] as Vector3)).normalized()
		inst.global_transform = Transform3D(b, eye + dir * MOON_DOT_RADIUS)
		inst.visible = true


## Uranus/Neptune star-like points in the true view: a soft round
## point per planet sized like a star of its magnitude (their true
## discs are ~1 px), shown exactly when the true-size disc is shown
## (_visible_bodies via the shared rule). The quad's world half-width
## is a fixed fraction of the view height at the dot distance, so the
## drawn diameter scales with the viewport height (the reference
## diameters are OUTER_DOT_DIAMETER_REF_PX at OUTER_DOT_REF_HEIGHT).
func _place_outer_dots(cam_basis: Basis, eye: Vector3) -> void:
	if _outer_dots.is_empty():
		return
	var vfov_rad := deg_to_rad(_explorer.fov_deg)
	for body in OUTER_BODIES:
		var inst: MeshInstance3D = _outer_dots.get(body, null)
		if inst == null:
			continue
		var disc_inst: MeshInstance3D = _discs.get(body, null)
		if disc_inst == null or not disc_inst.visible:
			inst.visible = false
			continue
		var dir := _planet_dir(body)
		if dir == Vector3.ZERO:
			inst.visible = false
			continue
		var half_world := MOON_DOT_RADIUS * tan(vfov_rad * 0.5) * float(OUTER_DOT_DIAMETER_REF_PX[body]) / OUTER_DOT_REF_HEIGHT
		inst.global_transform = Transform3D(cam_basis.scaled(Vector3.ONE * half_world), eye + dir * MOON_DOT_RADIUS)
		inst.visible = true


## Live telescope magnitude limit: the naked-eye SkyVisibility limit
## plus the shared gain, capped at the shared limit (SkyVisibility).
func telescope_mag_limit() -> float:
	var sky = _sky()
	if sky == null:
		return -30.0
	return minf(SkyVisibility.TELESCOPE_MAG_LIMIT, float(sky._star_mag_limit) + SkyVisibility.TELESCOPE_MAG_GAIN)


## Faint-star cone rebuild: only when the aim moved enough, the FOV
## changed a lot, the sky turned 0.25 degrees (horizon cut), the
## live limit moved, or forced. One merged mesh of tangent quads in
## J2000 unit-sphere coordinates (the instance turns it with the sky
## every frame) with constant pixel sizes. It holds BOTH catalogs:
## the sky's starfield is hidden in the real view (stars_suppressed),
## so every star in the eyepiece is drawn exactly once, all with the
## telescope curve; stars below the horizon are skipped and low ones
## fade like the starfield's extinction.
func _maybe_rebuild_faint(aim: Vector3, force := false) -> void:
	var sky = _sky()
	if sky == null or _faint_instance == null:
		return
	var vfov: float = _explorer.fov_deg
	var jd: float = sky.telescope_jd()
	var limit := telescope_mag_limit()
	var moved := rad_to_deg(_faint_built_aim.angle_to(aim)) > CONE_REBUILD_AIM_DEG if _faint_built_aim.length_squared() > 0.0 else true
	var zoomed := _faint_built_vfov <= 0.0 or absf(vfov - _faint_built_vfov) / maxf(_faint_built_vfov, 0.001) > 0.25
	var drifted := absf(jd - _faint_built_jd) * 360.9856 > 0.25
	var limit_changed := absf(limit - _faint_built_limit) >= 0.25
	if not (force or moved or zoomed or drifted or limit_changed):
		return
	_faint_built_aim = aim
	_faint_built_vfov = vfov
	_faint_built_jd = jd
	_faint_built_limit = limit
	faint_rebuilds += 1
	_faint_descriptors = []
	faint_main_stars = 0
	# Only darkness/fade gates the whole cone: a low live limit
	# (twilight, rain, fog: limit + 2 may be <= 3) still keeps the
	# bright stars the naked eye sees (Sirius, Vega).
	if float(sky._visibility) <= 0.002:
		_faint_instance.mesh = null
		return
	var basis := _j2000_basis
	var center_j2000: Vector3 = (basis.transposed() * aim).normalized()
	var radius_deg := field_deg * 0.85 + 0.75
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	var quad := 0
	var catalogs: Array = [sky.catalog, _faint_catalog]
	var focal := 1.0 / maxf(0.001, tan(deg_to_rad(vfov * 0.5)))
	var vp_h := maxf(1.0, float(_explorer._vm.viewport.size.y))
	var min_half := tan(deg_to_rad(vfov * 0.5)) / vp_h * 1.5
	for ci in catalogs.size():
		var cat = catalogs[ci]
		if cat == null:
			continue
		var indices: PackedInt32Array = cat.stars_in_cone(center_j2000, radius_deg, limit)
		for star_idx in indices:
			var vmag := float(cat.magnitudes[star_idx])
			if vmag > limit:
				continue
			var j2000: Vector3 = (cat.vectors[star_idx] as Vector3).normalized()
			var world_dir := (basis * j2000).normalized()
			if world_dir.y <= 0.0:
				continue
			if vmag > SkyPicker.DEFAULT_STAR_MAG_LIMIT:
				_faint_descriptors.append({
					"id": "star:faint:%d:%d" % [ci, star_idx],
					"kind": "star", "name_key": "", "vmag": vmag, "dir": world_dir,
					"j2000_dir": j2000,
				})
			if ci == 0:
				faint_main_stars += 1
			# Unit-sphere half extent for a constant pixel size;
			# telescope points read larger than the wide-field star
			# quads and bright members stand out from the faint
			# background (mag 8 = 1x .. 2.6x), never below ~3 px.
			var half := AstronomicalSky.star_size_rad(vmag, 1.0) * AstronomicalSky.STAR_PX_REF / maxf(1.0, focal * vp_h)
			half *= clampf(pow(10.0, -0.08 * (vmag - 8.0)), 1.0, 2.6)
			half = maxf(half, min_half)
			var ref := Vector3.UP if absf(j2000.y) < 0.99 else Vector3.RIGHT
			var tangent := j2000.cross(ref).normalized()
			var bitangent := j2000.cross(tangent).normalized()
			# Steeper telescope brightness curve (mag 2.9 ~1.7,
			# mag 8 ~0.22) times the starfield's horizon extinction.
			var tel_gain := clampf(pow(10.0, -0.20 * (vmag - 2.9)), 0.13, 1.0) * 1.7
			tel_gain *= smoothstep(0.0, 0.14, world_dir.y)
			var color := SkyMath.bv_to_color(float(cat.bv_values[star_idx])) * tel_gain
			color.a = clampf(1.15 - 0.06 * vmag, 0.55, 1.0)
			for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var c: Vector2 = corner
				verts.append(j2000 + (tangent * c.x + bitangent * c.y) * half)
				colors.append(color)
				uvs.append((c + Vector2.ONE) * 0.5)
				norms.append(j2000)
			var base := quad * 4
			idx.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
			quad += 1
	if quad == 0:
		_faint_instance.mesh = null
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_faint_instance.mesh = mesh


## --- Detail mode (stylized, planets only) ---

## Enters the enlarged stylized detail of one bright planet. The
## disc hangs on the camera, turned so its pole agrees with the sky;
## Galilean moons ride at the same scale. The guard tests the
## DESTINATION aim (the planet's live direction against the Sun,
## the shared sun_blocks_aim rule _update_sun_block uses), never
## the current aim: a safe planet opens even while the camera sits
## in the iris cone, and a planet inside the cone is refused here,
## before any state changes, so the Sun disc stays suppressed at
## every moment. `from_atlas` is recorded only on success.
func enter_detail(body: String, from_atlas := false) -> bool:
	if not active or body not in DISC_BODIES:
		return false
	var sky = _sky()
	if sky == null:
		return false
	_frame_bases()
	_ensure_ephemeris()
	var dir := _planet_dir(body)
	if dir == Vector3.ZERO or dir.y <= 0.0 or sun_blocks_aim(dir, sky.sun_dir):
		return false
	if body in OUTER_BODIES:
		# Outer planets enter only while the shared telescope rule
		# shows them right now (live instant, all entry paths funnel
		# through here: toggle, tap, pinch, atlas hand-over). The
		# five bright planets keep their existing behaviour.
		var state = _state()
		if state == null or not _outer_shown(body, sky, state):
			return false
	if not detail_active:
		_pre_detail_target_id = "" if target_id == "sun" else target_id
	detail_active = true
	detail_body = body
	_detail_from_atlas = from_atlas
	target_id = "planet:" + body
	_frame_bases()
	_track_target(0.0)
	_update_sun_block()
	_detail_disc.material_override = _disc_mats[body]
	_refresh(true)
	_explorer._overlay.queue_redraw()
	return true


func exit_detail() -> void:
	if not detail_active:
		return
	detail_active = false
	detail_body = ""
	_detail_from_atlas = false
	var restored := _pre_detail_target_id
	_pre_detail_target_id = ""
	target_id = "" if restored == "sun" else restored
	_faint_built_vfov = 0.0
	_refresh(true)
	_explorer._overlay.queue_redraw()


## Outer extent (Saturn: the ring) of the detail as a fraction of
## the eyepiece diameter, never above DETAIL_EXTENT_MAX.
func detail_extent_frac() -> float:
	if detail_body == "saturn":
		return minf(detail_frac * SATURN_DETAIL_GAIN, DETAIL_EXTENT_MAX)
	return minf(detail_frac, DETAIL_EXTENT_MAX)


## Planet disc (equatorial) diameter as a fraction of the eyepiece.
func detail_disc_frac() -> float:
	return detail_extent_frac() / (RING_OUTER_RATIO if detail_body == "saturn" else 1.0)


## Equatorial disc radius of the detail in camera-local units at
## DETAIL_DIST, from the real camera FOV and the eyepiece circle.
func _detail_half_world() -> float:
	var geo := eyepiece_geometry()
	var radius_px := float(geo["radius"]) * detail_disc_frac()
	var vfov := deg_to_rad(_explorer.fov_deg)
	return DETAIL_DIST * tan(vfov * 0.5) * radius_px / maxf(1.0, _explorer._size.y * 0.5)


## Detail placement in camera-local space (exact for the pose the
## explorer applies this frame): disc turned to the projected pole,
## Saturn's rings in its equatorial plane, Jupiter's moons where the
## real sky shows them (projection of their true offsets through
## the camera basis, scaled to the enlarged disc).
func _place_detail(cam_basis: Basis, sun_dir: Vector3) -> void:
	_ensure_planet_content()
	var ds: Dictionary = _eph_discs.get(detail_body, {})
	var dir := _planet_dir(detail_body)
	if ds.is_empty() or dir == Vector3.ZERO or not _disc_texture_ready(detail_body):
		_detail_root.visible = false
		return
	if dir.y < 0.0:
		# The planet set while its detail was open: hand back to
		# the real view exactly like the Back step out of detail
		# (telescope and observation stay up). Tracking has already
		# settled the aim on the horizon in this frame's pose.
		exit_detail()
		return
	if detail_body in OUTER_BODIES and not _visible_bodies.has(detail_body):
		# Uranus/Neptune stopped satisfying the shared telescope
		# rule while tracked (dawn, moonlight, clouds): hand back
		# to the real view through the same exit path as a planet
		# that set. The cache refreshes at most every
		# REFRESH_MSEC, so this never flickers; re-entry is only
		# ever by the child's own tap/toggle/pinch.
		exit_detail()
		return
	var pole_world: Vector3 = (_j2000_basis * (ds["pole_dir_j2000"] as Vector3)).normalized()
	var toward := -dir
	var half := _detail_half_world()
	var r_eq_rad := deg_to_rad(float(ds["angular_diameter_deg"]) * 0.5)
	var r_pol_rad := deg_to_rad(float(ds["angular_diameter_polar_deg"]) * 0.5)
	var squash := tan(r_pol_rad) / maxf(tan(r_eq_rad), 0.000001)
	var inv := cam_basis.inverse()
	var world_b := _body_basis(cam_basis, pole_world, toward, half, half * squash)
	_detail_root.transform = Transform3D.IDENTITY
	_detail_root.visible = true
	_detail_disc.transform = Transform3D(inv * world_b, Vector3(0, 0, -DETAIL_DIST))
	_detail_disc.visible = true
	_write_disc_uniforms(_disc_mats[detail_body], pole_world,
		_sun_from_planet(sun_dir, dir, float(ds.get("range_au", 5.0))), toward,
		world_b.x.normalized(), world_b.y.normalized())
	var saturn := detail_body == "saturn"
	_detail_ring_far.visible = saturn
	_detail_ring_near.visible = saturn
	if saturn:
		var ring_world := _ring_basis(pole_world, toward, half, cam_basis)
		var ring_tf := Transform3D(inv * ring_world, Vector3(0, 0, -DETAIL_DIST))
		_detail_ring_far.transform = ring_tf
		_detail_ring_near.transform = ring_tf
		_set_ring_priorities(_detail_ring_far, _detail_ring_near, ring_world, toward)
	var moons: Array = _eph_jup.get("moons", []) if detail_body == "jupiter" else []
	var k := half / maxf(tan(r_eq_rad), 0.0000001)
	var dot_scale := half * 0.045 * DETAIL_MOON_DEPTH
	for i in _detail_moons.size():
		var dm: MeshInstance3D = _detail_moons[i]
		if i >= moons.size():
			dm.visible = false
			continue
		var moon: Dictionary = moons[i]
		if bool(moon.get("behind_disc", false)) or not (moon.get("eq_dir_date") is Vector3):
			dm.visible = false
			continue
		var mdir: Vector3 = (_date_basis * (moon["eq_dir_date"] as Vector3)).normalized()
		# Gnomonic offset from Jupiter on the tangent plane, then
		# onto the screen axes of this frame's camera.
		var tangent := mdir / maxf(mdir.dot(dir), 0.000001) - dir
		var local := Vector3(tangent.dot(cam_basis.x) * k, tangent.dot(cam_basis.y) * k, -DETAIL_DIST)
		dm.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * dot_scale), local * DETAIL_MOON_DEPTH)
		dm.visible = true


## Screen position (logical overlay px) of a world point for the
## current camera; tests compare detail against the real sky.
func screen_point(world: Vector3) -> Vector2:
	var camera: Camera3D = _explorer._vm.view.camera
	return _explorer._to_logical_point(camera.unproject_position(world))


## --- Input (routed by the explorer while active) ---

## Back at the exact same bottom-left spot as the Planetarium's
## own Back button (Variant B thumb zone); the standalone rect is
## only the fallback before the explorer's first layout.
func back_rect() -> Rect2:
	if _explorer != null:
		var rect: Rect2 = _explorer._rects.get("back", Rect2())
		if rect.size.x > 0.0:
			return rect
	var s: float = _explorer._scale if _explorer != null else 1.0
	return Rect2(16.0 * s, _explorer._size.y - 74.0 * s - 16.0 * s, 74.0 * s, 74.0 * s) if _explorer != null else Rect2(16.0, 16.0, 74.0, 74.0)


## The detail planet the rim toggle currently offers, or "" when it
## must stay hidden: inactive telescope, closed iris (Sun block),
## or the planet below the horizon. In the true view that is the
## tracked detail planet, else the nearest detail planet inside
## the visible field; in the detail it is the detail planet itself.
func detail_toggle_body() -> String:
	if not active or _sun_blocked:
		return ""
	if detail_active:
		return detail_body if _planet_dir(detail_body).y > 0.0 else ""
	if target_id.begins_with("planet:"):
		var tracked := target_id.trim_prefix("planet:")
		if tracked in DISC_BODIES and _planet_dir(tracked).y > 0.0:
			# Outer planets are offered only while the shared rule
			# shows them (the 5 Hz visibility cache); past the
			# threshold the toggle stays hidden in the true view.
			if tracked in OUTER_BODIES and not _visible_bodies.has(tracked):
				pass
			else:
				return tracked
	# Untracked: the nearest detail planet inside the field, from
	# the planet layer's live cache (refreshed at 5 Hz in _refresh)
	# and live directions -- no descriptor build per paint.
	var aim := SkyExplorer_basis_dir(_explorer.az_deg, _explorer.el_deg)
	var best := ""
	var best_deg := field_deg * 0.5
	for body in DISC_BODIES:
		if not _visible_bodies.has(body):
			continue
		var dir := _planet_dir(body)
		if dir == Vector3.ZERO or dir.y <= 0.0:
			continue
		var d := rad_to_deg(aim.angle_to(dir))
		if d < best_deg:
			best_deg = d
			best = body
	return best


## Toggle button rect (>= 64 logical px, clamped fully on screen)
## at the NE rim spot where the detail magnifier used to sit.
func detail_toggle_rect() -> Rect2:
	var s: float = _explorer._scale
	var d := maxf(64.0, 64.0 * s)
	var geo := eyepiece_geometry()
	var center: Vector2 = geo["center"]
	var radius: float = geo["radius"]
	var spot := center + Vector2(radius * 0.58, -radius * 0.58)
	var size: Vector2 = _explorer._size
	spot.x = clampf(spot.x, d * 0.5 + 4.0 * s, maxf(d * 0.5 + 4.0 * s, size.x - d * 0.5 - 4.0 * s))
	spot.y = clampf(spot.y, d * 0.5 + 4.0 * s, maxf(d * 0.5 + 4.0 * s, size.y - d * 0.5 - 4.0 * s))
	return Rect2(spot - Vector2(d, d) * 0.5, Vector2(d, d))


## Solar big-picture toggle rect: straddling the NE rim from
## OUTSIDE the eyepiece, so it never covers the Sun disc (which
## can fill the whole eyepiece at full zoom).
func solar_toggle_rect() -> Rect2:
	var s: float = _explorer._scale
	var d := maxf(64.0, 64.0 * s)
	var geo := eyepiece_geometry()
	var center: Vector2 = geo["center"]
	var radius: float = geo["radius"]
	var dirv := Vector2(1.0, -1.0).normalized()
	var spot := center + dirv * (radius + d * 0.28)
	var size: Vector2 = _explorer._size
	spot.x = clampf(spot.x, d * 0.5 + 4.0 * s, maxf(d * 0.5 + 4.0 * s, size.x - d * 0.5 - 4.0 * s))
	spot.y = clampf(spot.y, d * 0.5 + 4.0 * s, maxf(d * 0.5 + 4.0 * s, size.y - d * 0.5 - 4.0 * s))
	return Rect2(spot - Vector2(d, d) * 0.5, Vector2(d, d))


## Activates the rim toggle for the body it currently offers:
## true view -> detail, detail -> true view.
func toggle_detail() -> bool:
	var body := detail_toggle_body()
	if body.is_empty():
		return false
	if detail_active:
		exit_detail()
		return true
	return enter_detail(body)


func handle_input(event: InputEvent) -> bool:
	# Everything is consumed while the telescope is up (the
	# explorer already swallowed emulation duplicates).
	if event is InputEventKey:
		if event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
			_explorer.handle_go_back()
		return true
	if event is InputEventScreenTouch:
		return _touch(event)
	if event is InputEventScreenDrag:
		return _screen_drag(event)
	if event is InputEventMouseButton:
		return _mouse_button(event)
	if event is InputEventMouseMotion and _dragging:
		if event.button_mask == 0:
			_dragging = false
		elif _touches.is_empty():
			# Same invalidation as a touch drag (review P3-7):
			# leaving the tap slop cancels every pending button
			# press, so dragging away and back cannot fire the
			# filter, toggle, solar toggle or Back on release.
			if event.position.distance_to(_tap_start) > 14.0:
				_tap_possible = false
				_press_at_back = false
				_press_at_toggle = false
				_press_at_filter = false
				_press_at_solar_toggle = false
				_press_toggle_body = ""
			_apply_fine_drag(event.relative)
		return true
	return true


func _touch(event: InputEventScreenTouch) -> bool:
	if event.pressed:
		if event.canceled:
			return true
		if _touches.has(event.index):
			_touches.erase(event.index)
		if _touches.size() >= 2:
			return true
		_touches[event.index] = event.position
		if _touches.size() == 1:
			_dragging = true
			_tap_start = event.position
			_tap_possible = true
			_press_at_back = back_rect().has_point(event.position)
			_press_toggle_body = detail_toggle_body()
			_press_at_toggle = not _press_toggle_body.is_empty() and detail_toggle_rect().has_point(event.position)
			_press_at_filter = filter_button_available() and filter_button_rect().has_point(event.position)
			_press_at_solar_toggle = solar_detail_toggle_available() and solar_toggle_rect().has_point(event.position)
			_last_drag_msec = Time.get_ticks_msec()
		else:
			_tap_possible = false
			_press_at_back = false
			_press_at_toggle = false
			_press_at_filter = false
			_press_at_solar_toggle = false
			_press_toggle_body = ""
			_pinch_span = _span()
		return true
	if not _touches.has(event.index):
		return true
	var was_single := _touches.size() == 1
	_touches.erase(event.index)
	if _touches.is_empty():
		_dragging = false
	if event.canceled:
		# A cancelled release (system gesture, palm rejection) ends
		# the gesture without any action.
		_press_at_back = false
		_press_at_toggle = false
		_press_at_filter = false
		_press_at_solar_toggle = false
		_press_toggle_body = ""
		_tap_possible = false
		return true
	if was_single and _press_at_filter and filter_button_rect().has_point(event.position) \
			and filter_button_available():
		start_filter_slide()
	elif was_single and _press_at_solar_toggle and solar_toggle_rect().has_point(event.position) \
			and solar_detail_toggle_available():
		toggle_solar_detail()
	elif was_single and _press_at_toggle and detail_toggle_rect().has_point(event.position) \
			and detail_toggle_body() == _press_toggle_body:
		toggle_detail()
	elif was_single and _tap_possible and not _press_at_back:
		if event.position.distance_to(_tap_start) <= 14.0:
			_tap(event.position)
	elif was_single and _press_at_back and back_rect().has_point(event.position):
		_explorer.handle_go_back()
	_press_at_back = false
	_press_at_toggle = false
	_press_at_filter = false
	_press_at_solar_toggle = false
	_press_toggle_body = ""
	_tap_possible = false
	return true


func _span() -> float:
	var points: Array = _touches.values()
	if points.size() < 2:
		return 0.0
	return (points[0] as Vector2).distance_to(points[1] as Vector2)


func _screen_drag(event: InputEventScreenDrag) -> bool:
	if not _touches.has(event.index):
		return true
	var old_center := _center()
	_touches[event.index] = event.position
	if _touches.size() >= 2:
		var span := _span()
		if span > 12.0 and _pinch_span > 12.0:
			_zoom_by(_pinch_span / span)
		_pinch_span = span
		_tap_possible = false
		_apply_fine_drag(_center() - old_center)
	elif event.index == _touches.keys()[0] and _dragging:
		if event.position.distance_to(_tap_start) > 14.0:
			_tap_possible = false
			_press_at_back = false
			_press_at_toggle = false
			_press_at_filter = false
			_press_at_solar_toggle = false
			_press_toggle_body = ""
		_apply_fine_drag(event.relative)
	return true


func _center() -> Vector2:
	var center := Vector2.ZERO
	for point in _touches.values():
		center += point
	if not _touches.is_empty():
		center /= float(_touches.size())
	return center


func _mouse_button(event: InputEventMouseButton) -> bool:
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if event.pressed:
			_zoom_by(0.88 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 0.88)
		return true
	if event.button_index != MOUSE_BUTTON_LEFT:
		return true
	if event.pressed:
		if event.canceled:
			return true
		_dragging = true
		_tap_start = event.position
		_tap_possible = true
		_press_at_back = back_rect().has_point(event.position)
		_press_toggle_body = detail_toggle_body()
		_press_at_toggle = not _press_toggle_body.is_empty() and detail_toggle_rect().has_point(event.position)
		_press_at_filter = filter_button_available() and filter_button_rect().has_point(event.position)
		_press_at_solar_toggle = solar_detail_toggle_available() and solar_toggle_rect().has_point(event.position)
		_last_drag_msec = Time.get_ticks_msec()
		return true
	if _dragging:
		_dragging = false
		if event.canceled:
			pass
		elif _press_at_filter and filter_button_rect().has_point(event.position) \
				and filter_button_available():
			start_filter_slide()
		elif _press_at_solar_toggle and solar_toggle_rect().has_point(event.position) \
				and solar_detail_toggle_available():
			toggle_solar_detail()
		elif _press_at_toggle and detail_toggle_rect().has_point(event.position) \
				and detail_toggle_body() == _press_toggle_body:
			toggle_detail()
		elif _press_at_back and back_rect().has_point(event.position):
			_explorer.handle_go_back()
		elif _tap_possible and event.position.distance_to(_tap_start) <= 14.0:
			_tap(event.position)
		_press_at_back = false
		_press_at_toggle = false
		_press_at_filter = false
		_press_at_solar_toggle = false
		_press_toggle_body = ""
		_tap_possible = false
	return true


## Pinch/wheel zoom: real-view field inwards past the limit
## flows into the planet detail (nearest bright planet to the
## aim); in detail the disc fraction grows/shrinks instead.
func _zoom_by(factor: float) -> void:
	if solar_detail_active:
		# Big picture: pinch resizes the detail disc (like planet
		# detail), the true-field aim stays put underneath.
		_solar_detail_frac = clampf(_solar_detail_frac / factor, 0.30, 0.80)
		_refresh(true)
		_explorer._overlay.queue_redraw()
		return
	if target_id == "sun":
		# Filtered Sun: pinch only narrows/widens the true field
		# (no stylized detail); dragging stays locked on the Sun.
		field_deg = clampf(field_deg * factor, SOLAR_FIELD_MIN_DEG, FIELD_MAX_DEG)
		_explorer.fov_deg = vfov_for_field(field_deg)
		_refresh(true)
		_explorer._overlay.queue_redraw()
		return
	if detail_active:
		detail_frac = clampf(detail_frac * factor, 0.30, 0.80)
		_refresh(true)
		_explorer._overlay.queue_redraw()
		return
	var new_field := clampf(field_deg * factor, FIELD_MIN_DEG, FIELD_MAX_DEG)
	if factor < 1.0:
		var tracked_body := ""
		if target_id.begins_with("planet:"):
			var tb := target_id.trim_prefix("planet:")
			if tb in DISC_BODIES:
				tracked_body = tb
		if not tracked_body.is_empty():
			# Past the full-eyepiece limit the porthole only shrinks
			# (the planet gets no bigger): enter the detail instead.
			if field_deg * factor < full_eyepiece_field_deg():
				enter_detail(tracked_body)
				return
		elif field_deg <= FIELD_MIN_DEG + 0.001 and new_field >= FIELD_MIN_DEG:
			var body := _nearest_planet_to_aim()
			if not body.is_empty():
				enter_detail(body)
				return
	field_deg = new_field
	_explorer.fov_deg = vfov_for_field(field_deg)
	var sky1 = _sky()
	if sky1 != null:
		sky1.set_star_pixel_size(true, float(_explorer._vm.viewport.size.y), _explorer.fov_deg)
	_refresh(true)
	_explorer._overlay.queue_redraw()


func _nearest_planet_to_aim() -> String:
	var sky = _sky()
	if sky == null:
		return ""
	var aim := SkyExplorer_basis_dir(_explorer.az_deg, _explorer.el_deg)
	var best := ""
	var best_deg := INF
	for entry in sky.visible_sky_objects(false, 3.0):
		var found: Dictionary = entry
		if str(found.get("kind", "")) != "planet":
			continue
		var body := str(found.get("body_key", ""))
		if body not in DISC_BODIES:
			continue
		var d := rad_to_deg(aim.angle_to((found["dir"] as Vector3).normalized()))
		if d < best_deg:
			best_deg = d
			best = body
	# Outer planets are not in the layer: same cache path as the toggle.
	for obody in OUTER_BODIES:
		if _visible_bodies.has(obody):
			var odir := _planet_dir(obody)
			if odir == Vector3.ZERO:
				continue
			var od := rad_to_deg(aim.angle_to(odir))
			if od < best_deg:
				best_deg = od
				best = obody
	return best


## Fine look-around (same direction convention as the explorer
## drag), scaled with the true field: one eyepiece diameter of
## travel turns one field, so the feel is the same at 3 and 0.4
## degrees. Locked while tracking or in detail.
func _apply_fine_drag(relative: Vector2) -> void:
	if detail_active or target_id != "":
		# Tracking holds the aim; a drag while locked does nothing.
		return
	var geo := eyepiece_geometry()
	var sens := field_deg / maxf(1.0, float(geo["diameter"]))
	_explorer.az_deg = wrapf(_explorer.az_deg + relative.x * sens, 0.0, 360.0)
	_explorer.el_deg = clampf(_explorer.el_deg - relative.y * sens, 0.0, 90.0)
	_explorer._vm.note_motion()
	_explorer.update_camera(0.0)


## Tap inside the eyepiece: in detail, a tap off the planet returns
## to the real view; in the real view a planet tap opens its
## detail, any other pick targets it (faint stars included). Taps
## outside the eyepiece circle pick nothing there (the mask hides
## whatever lies behind it).
func _tap(point: Vector2) -> void:
	var geo := eyepiece_geometry()
	var center: Vector2 = geo["center"]
	var radius: float = geo["radius"]
	if _sun_blocked:
		return
	if detail_active:
		if point.distance_to(center) > radius * detail_extent_frac():
			exit_detail()
		return
	if point.distance_to(center) > radius:
		return
	var picked := _pick_in_eyepiece(point)
	if picked.is_empty():
		_explorer.tap_at(point)
		var sel_id := str(_explorer.selected.get("id", ""))
		target_id = "" if sel_id == "sun" else sel_id
		return
	var kind := str(picked.get("kind", ""))
	if kind == "planet" and str(picked.get("body_key", "")) in DISC_BODIES:
		enter_detail(str(picked["body_key"]))
		return
	if kind == "star" and str(picked.get("id", "")).begins_with("star:faint:"):
		var prev_kind := str(_explorer.selected.get("kind", ""))
		_explorer.selected = picked.duplicate()
		_explorer._sync_constellation_selection(prev_kind, _explorer._containing_constellation(picked["dir"], []))
		_explorer._play_voice_for(picked)
		_explorer.sky_object_selected.emit(picked.duplicate())
		target_id = str(picked["id"])
		if _explorer._overlay != null:
			_explorer._overlay.queue_redraw()
		return
	_explorer.tap_at(point)
	var sel_id := str(_explorer.selected.get("id", ""))
	target_id = "" if sel_id == "sun" else sel_id


## Telescope-tolerance pick over sky objects plus the faint cone
## stars (re-pointed to this instant; the explorer's own tap_at
## covers the bright ones).
func _pick_in_eyepiece(point: Vector2) -> Dictionary:
	var camera: Camera3D = _explorer._vm.view.camera
	var sky = _sky()
	if sky == null:
		return {}
	var dir := camera.project_ray_normal(_explorer._to_viewport_point(point))
	var objects: Array = sky.visible_sky_objects(true, SkyPicker.DEFAULT_STAR_MAG_LIMIT)
	for entry in _faint_descriptors:
		objects.append(_fresh_faint(entry))
	# Outer planets never enter the planet layer (telescope-only):
	# offer them to the picker from the telescope's own visibility
	# cache when the shared rule shows them.
	for body in OUTER_BODIES:
		if _visible_bodies.has(body):
			var od := _descriptor_by_id("planet:" + body)
			if not od.is_empty():
				od["vmag"] = float((_eph_planets.get(body, {}) as Dictionary).get("vmag", 5.0))
				objects.append(od)
	var tolerance := SkyPicker.tolerance_deg(_explorer.fov_deg, maxf(1.0, _explorer._size.y))
	var ranked := SkyPicker.ranked_candidates(dir, objects, tolerance, SkyVisibility.TELESCOPE_MAG_LIMIT)
	if ranked.is_empty():
		return {}
	return (ranked[0]["descriptor"] as Dictionary).duplicate()


## --- Eyepiece painting (drawn by the explorer overlay) ---

const _INK := Color("f2e8ce")
const _WARM := Color("e8a04c")
const _MASK := Color(0.02, 0.03, 0.05, 1.0)


## Full eyepiece: dark outside the circle and a soft vignette (one
## cached triangle batch), the variant frame, the back arrow, and
## (when blocked) the closed iris. Detail mode swaps the frame to
## warm amber + magnifier.
func paint(overlay: Control) -> void:
	if not active:
		return
	var geo := eyepiece_geometry()
	var center: Vector2 = geo["center"]
	var radius: float = geo["radius"]
	_ensure_mask(center, radius, _explorer._size, not _sun_blocked or filter_state == "on")
	RenderingServer.canvas_item_add_triangle_array(overlay.get_canvas_item(), _mask_indices, _mask_points, _mask_colors)
	if filter_state == "on" and target_id == "sun":
		if solar_detail_active:
			_paint_frame(overlay, center, radius)
		else:
			_paint_solar_frame(overlay, center, radius)
		_paint_solar_toggle(overlay)
	elif filter_state == "sliding":
		_paint_sun_block(overlay, center, radius)
		_paint_filter_slide(overlay, center, radius)
	elif _sun_blocked:
		_paint_sun_block(overlay, center, radius)
		if filter_button_available():
			_paint_filter_button(overlay)
	else:
		_paint_frame(overlay, center, radius)
		_paint_detail_toggle(overlay)
	_paint_back(overlay)


## Mask + vignette as one triangle list, rebuilt only when the
## circle, the screen or the vignette flag change: rings of vertices
## at 0.70 r (clear), 0.88 r, r (vignette edge), then r -> beyond the
## corners fully dark. Per-vertex alpha interpolates smoothly -- no
## concentric bands.
func _ensure_mask(center: Vector2, radius: float, size: Vector2, vignette: bool) -> void:
	var key := "%.2f,%.2f,%.2f,%.1f,%.1f,%s" % [center.x, center.y, radius, size.x, size.y, str(vignette)]
	if key == _mask_key:
		return
	_mask_key = key
	var steps := 96
	var far := size.length() + radius
	var rings: Array = []  # [radius, color]
	if vignette:
		rings.append([radius * 0.70, Color(_MASK, 0.0)])
		rings.append([radius * 0.88, Color(_MASK, 0.12)])
		rings.append([radius, Color(_MASK, 0.42)])
	rings.append([radius, _MASK])
	rings.append([far, _MASK])
	_mask_points = PackedVector2Array()
	_mask_colors = PackedColorArray()
	_mask_indices = PackedInt32Array()
	for ring in rings:
		for i in steps:
			var a := TAU * float(i) / float(steps)
			_mask_points.append(center + Vector2(cos(a), sin(a)) * float(ring[0]))
			_mask_colors.append(ring[1])
	for r in rings.size() - 1:
		if is_equal_approx(float(rings[r][0]), float(rings[r + 1][0])):
			continue  # colour step at the rim, no area
		var inner := r * steps
		var outer := (r + 1) * steps
		for i in steps:
			var j := (i + 1) % steps
			_mask_indices.append_array(PackedInt32Array([inner + i, outer + i, outer + j, inner + i, outer + j, inner + j]))


func _paint_frame(overlay: Control, center: Vector2, radius: float) -> void:
	var s: float = _explorer._scale
	if detail_active or solar_detail_active:
		# Warm amber ring + small magnifier glyph: unmistakably
		# NOT the real optics (stylized detail).
		overlay.draw_arc(center, radius, 0.0, TAU, 96, Color(_WARM, 0.95), maxf(3.0, 5.0 * s), true)
		overlay.draw_arc(center, radius - 7.0 * s, 0.0, TAU, 96, Color(_WARM, 0.45), maxf(1.5, 2.0 * s), true)
		# The NE rim spot carries the detail toggle button instead
		# (painted by _paint_detail_toggle after the frame).
		return
	match eyepiece_variant:
		"B":
			# Metal frame: bright rim, dark groove, thin highlight.
			overlay.draw_arc(center, radius + 2.0 * s, 0.0, TAU, 96, Color(0.55, 0.57, 0.60, 0.95), maxf(4.0, 7.0 * s), true)
			overlay.draw_arc(center, radius - 3.0 * s, 0.0, TAU, 96, Color(0.16, 0.17, 0.19, 0.95), maxf(3.0, 5.0 * s), true)
			overlay.draw_arc(center, radius - 6.0 * s, 0.0, TAU, 96, Color(0.85, 0.87, 0.90, 0.8), maxf(1.5, 2.0 * s), true)
		"C":
			# Thin ring plus a star crosshair axis.
			overlay.draw_arc(center, radius, 0.0, TAU, 96, Color(_INK, 0.75), maxf(2.0, 3.0 * s), true)
			var arm := radius * 0.16
			for dirv in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				overlay.draw_line(center + dirv * radius * 0.30, center + dirv * arm, Color(_INK, 0.55), maxf(1.5, 2.0 * s), true)
			overlay.draw_circle(center, maxf(2.0, 3.0 * s), Color(_INK, 0.8))
		_:
			# A: thin light ring (default).
			overlay.draw_arc(center, radius, 0.0, TAU, 96, Color(_INK, 0.9), maxf(2.0, 3.0 * s), true)
			overlay.draw_arc(center, radius - 5.0 * s, 0.0, TAU, 96, Color(1, 1, 1, 0.18), maxf(1.5, 2.0 * s), true)


## The rim toggle button at the NE spot: amber rim, and in the
## true view the atlas picture of the offered planet with a
## magnifier-plus at its edge; in the detail a magnifier-minus
## (same size, same place) back to the true view. Only drawn when
## the overlay is drawn anyway and a body is offered.
func _paint_detail_toggle(overlay: Control) -> void:
	var body := detail_toggle_body()
	if body.is_empty():
		return
	var s: float = _explorer._scale
	var rect := detail_toggle_rect()
	var c := rect.get_center()
	var r := rect.size.x * 0.5
	var w := maxf(2.0, 3.0 * s)
	overlay.draw_circle(c, r, Color(0.08, 0.10, 0.12, 0.92))
	overlay.draw_arc(c, r, 0.0, TAU, 48, Color(_WARM, 0.95), w, true)
	if detail_active:
		# Magnifier with a minus, tiny planet dot inside the lens.
		var mc := c + Vector2(-r * 0.10, -r * 0.10)
		var mr := r * 0.40
		overlay.draw_arc(mc, mr, 0.0, TAU, 32, Color(_WARM, 0.95), w, true)
		overlay.draw_line(mc + Vector2(mr * 0.66, mr * 0.66), mc + Vector2(mr * 1.25, mr * 1.25), Color(_WARM, 0.95), w * 1.15, true)
		overlay.draw_circle(mc, mr * 0.22, Color(_INK, 0.95))
		overlay.draw_line(mc + Vector2(-mr * 0.62, 0.0), mc + Vector2(mr * 0.62, 0.0), Color(_WARM, 0.95), w * 1.5, true)
		return
	# True view: the planet's atlas picture (inscribed square) with
	# a magnifier-plus overlapping its SE edge.
	var guide = _explorer.guide()
	if guide != null:
		guide.ensure_pictures()
		var tex: Texture2D = guide.picture_for("planet:" + body)
		if tex != null:
			var side := r * 1.35
			overlay.draw_texture_rect(tex, Rect2(c - Vector2(side, side) * 0.5, Vector2(side, side)), false)
	var mc2 := c + Vector2(r * 0.58, r * 0.58)
	var mr2 := r * 0.30
	overlay.draw_circle(mc2, mr2 + w * 0.5, Color(0.08, 0.10, 0.12, 0.95))
	overlay.draw_arc(mc2, mr2, 0.0, TAU, 32, Color(_WARM, 0.95), w, true)
	overlay.draw_line(mc2 + Vector2(mr2 * 0.66, mr2 * 0.66), mc2 + Vector2(mr2 * 1.30, mr2 * 1.30), Color(_WARM, 0.95), w * 1.15, true)
	overlay.draw_line(mc2 + Vector2(-mr2 * 0.62, 0.0), mc2 + Vector2(mr2 * 0.62, 0.0), Color(_WARM, 0.95), w * 1.4, true)
	overlay.draw_line(mc2 + Vector2(0.0, -mr2 * 0.62), mc2 + Vector2(0.0, mr2 * 0.62), Color(_WARM, 0.95), w * 1.4, true)


## Iris closed: the eyepiece becomes a dark metal shutter whose
## blades meet in the middle (pinwheel seams), and the centre shows
## a small dim sun crossed out inside a red ring -- "closed, no
## Sun", never a bright sun picture. No text.
func _paint_sun_block(overlay: Control, center: Vector2, radius: float) -> void:
	var s: float = _explorer._scale
	overlay.draw_circle(center, radius, Color(0.12, 0.12, 0.14, 1.0))
	# Shutter blades: curved seams spiralling from the rim to the
	# centre, each blade a slightly different grey.
	var blades := 7
	for i in blades:
		var a0 := TAU * float(i) / float(blades)
		var shade := 0.17 + 0.03 * float(i % 2)
		var poly := PackedVector2Array()
		var seam := PackedVector2Array()
		for k in 9:
			var t := float(k) / 8.0
			var rr := radius * (1.0 - t * 0.94)
			seam.append(center + Vector2(cos(a0 + t * 1.25), sin(a0 + t * 1.25)) * rr)
		poly.append_array(seam)
		var a1 := TAU * float(i + 1) / float(blades)
		for k in range(8, -1, -1):
			var t2 := float(k) / 8.0
			var rr2 := radius * (1.0 - t2 * 0.94)
			poly.append(center + Vector2(cos(a1 + t2 * 1.25), sin(a1 + t2 * 1.25)) * rr2)
		# Back along the rim (no chord gap at the blade's outer edge).
		for k in range(1, 8):
			var ar := a1 - (a1 - a0) * float(k) / 8.0
			poly.append(center + Vector2(cos(ar), sin(ar)) * radius)
		overlay.draw_colored_polygon(poly, Color(shade, shade, shade + 0.02, 1.0))
		overlay.draw_polyline(seam, Color(0.36, 0.37, 0.40, 1.0), maxf(2.0, 3.0 * s), true)
	overlay.draw_arc(center, radius - 4.0 * s, 0.0, TAU, 96, Color(0.42, 0.43, 0.46, 1.0), maxf(4.0, 7.0 * s), true)
	# Small dim sun, crossed out.
	var r := radius * 0.17
	var sun_col := Color(0.80, 0.62, 0.30, 0.85)
	overlay.draw_circle(center, r, Color(0.30, 0.24, 0.14, 1.0))
	overlay.draw_arc(center, r, 0.0, TAU, 40, sun_col, maxf(2.0, 3.0 * s), true)
	for i in 8:
		var a := TAU * float(i) / 8.0 + 0.2
		var dirv := Vector2(cos(a), sin(a))
		overlay.draw_line(center + dirv * r * 1.25, center + dirv * r * 1.6, sun_col, maxf(2.0, 3.0 * s), true)
	var ring_r := radius * 0.36
	var red := Color(0.86, 0.22, 0.18, 1.0)
	overlay.draw_arc(center, ring_r, 0.0, TAU, 64, red, maxf(5.0, 9.0 * s), true)
	var slash := Vector2(cos(-PI * 0.75), sin(-PI * 0.75)) * ring_r
	overlay.draw_line(center + slash, center - slash, red, maxf(5.0, 9.0 * s), true)


## The big "put the filter on" picture button on the closed
## iris: offered only while the iris is closed on the Sun and no
## filter is on or sliding. One large target (>= 64 logical px),
## bottom centre of the eyepiece, never under the back arrow.
func filter_button_available() -> bool:
	return active and _sun_blocked and filter_state == "off" and not detail_active


func filter_button_rect() -> Rect2:
	var s: float = _explorer._scale
	var d := maxf(72.0 * s, 64.0)
	var geo := eyepiece_geometry()
	var center: Vector2 = geo["center"]
	var radius: float = geo["radius"]
	var spot := center + Vector2(0.0, radius * 0.68)
	var size: Vector2 = _explorer._size
	spot.x = clampf(spot.x, d * 0.5 + 4.0 * s, maxf(d * 0.5 + 4.0 * s, size.x - d * 0.5 - 4.0 * s))
	spot.y = clampf(spot.y, d * 0.5 + 4.0 * s, maxf(d * 0.5 + 4.0 * s, size.y - d * 0.5 - 4.0 * s))
	return Rect2(spot - Vector2(d, d) * 0.5, Vector2(d, d))


func _paint_filter_button(overlay: Control) -> void:
	var s: float = _explorer._scale
	var rect := filter_button_rect()
	var c := rect.get_center()
	var r := rect.size.x * 0.5
	var w := maxf(2.0, 3.5 * s)
	overlay.draw_circle(c, r, Color(0.08, 0.09, 0.11, 0.96))
	overlay.draw_arc(c, r, 0.0, TAU, 48, Color("e8a33d", 0.98), w, true)
	# A small orange Sun peeking from behind the dark filter disc:
	# the picture says "cover the Sun with the dark glass" with no
	# reading needed.
	var sun_c := c + Vector2(-r * 0.30, -r * 0.26)
	var sun_r := r * 0.34
	overlay.draw_circle(sun_c, sun_r, Color("f0a832", 1.0))
	overlay.draw_arc(sun_c, sun_r, 0.0, TAU, 32, Color("f5cf6b", 1.0), maxf(1.5, 2.0 * s), true)
	var disc_c := c + Vector2(r * 0.16, r * 0.14)
	var disc_r := r * 0.46
	overlay.draw_circle(disc_c, disc_r, Color(0.02, 0.02, 0.03, 1.0))
	overlay.draw_arc(disc_c, disc_r, 0.0, TAU, 40, Color(0.75, 0.78, 0.82, 1.0), w * 0.8, true)


## The filter disc sliding from the NE rim spot over the whole
## opening while the slide runs (eased by _filter_slide).
func _paint_filter_slide(overlay: Control, center: Vector2, radius: float) -> void:
	var s: float = _explorer._scale
	var u := clampf(_filter_slide, 0.0, 1.0)
	var t := u * u * (3.0 - 2.0 * u)
	var start := center + Vector2(radius * 0.58, -radius * 0.58)
	var disc_c := start.lerp(center, t)
	var disc_r := radius * (0.30 + 0.70 * t)
	overlay.draw_circle(disc_c, disc_r, Color(0.02, 0.02, 0.03, 0.97))
	overlay.draw_arc(disc_c, disc_r, 0.0, TAU, 72, Color(0.75, 0.78, 0.82, 0.95), maxf(2.0, 4.0 * s), true)


## Filtered-Sun eyepiece frame: a pale cream double ring with
## orange ticks and a small dark filter badge at the top rim -
## deliberately unlike the amber planet-detail frame.
func _paint_solar_frame(overlay: Control, center: Vector2, radius: float) -> void:
	var s: float = _explorer._scale
	overlay.draw_arc(center, radius, 0.0, TAU, 96, Color("f2e8ce", 0.95), maxf(3.0, 5.0 * s), true)
	overlay.draw_arc(center, radius - 7.0 * s, 0.0, TAU, 96, Color("e8791e", 0.85), maxf(1.5, 2.5 * s), true)
	for i in 4:
		var a := TAU * float(i) / 4.0 + PI * 0.25
		var dirv := Vector2(cos(a), sin(a))
		overlay.draw_line(center + dirv * radius * 0.94, center + dirv * radius * 1.0, Color("f2e8ce", 0.9), maxf(2.0, 3.0 * s), true)
	var badge_c := center + Vector2(0.0, -radius)
	var badge_r := maxf(64.0, 64.0 * s) * 0.5
	overlay.draw_circle(badge_c, badge_r, Color(0.02, 0.02, 0.03, 0.97))
	overlay.draw_arc(badge_c, badge_r, 0.0, TAU, 40, Color(0.75, 0.78, 0.82, 0.95), maxf(2.0, 3.0 * s), true)


## NE-rim big-picture toggle (same spot/shape as the planet
## detail toggle): a red Sun glyph, minus while the 304 A detail
## is up. Only inside the filtered view.
func _paint_solar_toggle(overlay: Control) -> void:
	if not solar_detail_toggle_available() and not solar_detail_active:
		return
	var s: float = _explorer._scale
	var rect := solar_toggle_rect()
	var c := rect.get_center()
	var r := rect.size.x * 0.5
	var w := maxf(2.0, 3.0 * s)
	overlay.draw_circle(c, r, Color(0.08, 0.10, 0.12, 0.92))
	overlay.draw_arc(c, r, 0.0, TAU, 48, Color(_WARM, 0.95), w, true)
	var sun_r := r * 0.38
	overlay.draw_circle(c, sun_r, Color("d83a1e"))
	overlay.draw_arc(c, sun_r * 1.35, 0.0, TAU, 40, Color("ff7a4d", 0.9), maxf(1.5, 2.5 * s), true)
	if solar_detail_active:
		overlay.draw_line(c - Vector2(r * 0.65, 0.0), c + Vector2(r * 0.65, 0.0), Color(0.95, 0.97, 1.0, 0.95), maxf(2.5, 4.0 * s), true)


func _paint_back(overlay: Control) -> void:
	# Exact same night circle + back arrow as the Planetarium's
	# bottom-left Back (Variant B unified thumb zone).
	var rect := back_rect()
	var s: float = _explorer._scale
	Icons.draw_night_circle(overlay, rect, 0, 1, s)
	Icons.draw_back_arrow_icon(overlay, rect.get_center(), rect.size.x * 0.28, Color(_INK, 0.95))
