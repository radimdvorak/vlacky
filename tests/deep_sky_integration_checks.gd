extends RefCounted
## Etapa III integration checks: SkyState/GraphicsSettings preference
## round-trips for the Milky Way and planet toggles (WorldStore stays
## at VERSION 43), the planet brightness/size curves against Sirius,
## PlanetLayer sampling/occlusion/fallback behaviour, and the
## end-to-end AstronomicalSky wiring (lazy layers, shared
## SkyVisibility, smooth Milky Way fade, classic/off branch, steady
## counters, shader/standard orientation agreement and the uniform
## visible_sky_objects descriptors). Headless, offline, off-tree skies
## like tests/astronomy_checks.gd; preferences use a cache temp folder.

const SkyMath := preload("res://scripts/astronomy/sky_math.gd")
const SkyState := preload("res://scripts/astronomy/sky_state.gd")
const StarCatalog := preload("res://scripts/astronomy/star_catalog.gd")
const SunMoon := preload("res://scripts/astronomy/sun_moon.gd")
const Planets := preload("res://scripts/astronomy/planets.gd")
const SkyVisibility := preload("res://scripts/astronomy/sky_visibility.gd")
const GraphicsSettings := preload("res://scripts/view3d/graphics_settings.gd")
const AstronomicalSky := preload("res://scripts/view3d/astronomical_sky.gd")
const PlanetLayer := preload("res://scripts/view3d/planet_layer.gd")
const WorldState := preload("res://scripts/world_state.gd")
const WorldStore := preload("res://scripts/world_store.gd")

const LAT := 49.0
const LON := 16.0
const DESCRIPTOR_KEYS := ["id", "kind", "body_key", "name_key", "ra_deg", "dec_deg", "alt_deg", "az_deg", "dir", "vmag", "visible", "color_rgb"]


static func run(check: Callable) -> void:
	var catalog = StarCatalog.new()
	check.call(catalog.load_catalog(), "Deep-sky integration: HYG catalog loads")
	_preference_checks(check)
	_curve_checks(check)
	_layer_checks(check)
	_integration_checks(check, catalog)


static func _make_sky(kind: String, catalog) -> AstronomicalSky:
	var sky = AstronomicalSky.new()
	sky.catalog = catalog
	sky.state = SkyState.new()
	sky.mesh_instance = MeshInstance3D.new()
	sky.set_renderer_kind(kind)
	return sky


static func _free_sky(sky) -> void:
	if sky.mesh_instance != null:
		sky.mesh_instance.mesh = null
		sky.mesh_instance.free()
		sky.mesh_instance = null
	sky.free()


static func _source(phase: String, weather := "clear") -> WorldState:
	var source = WorldState.new()
	source.set_day_phase(phase)
	source.weather = weather
	source.paused = true
	return source


static func _live_by_key(live: Array, key: String) -> Dictionary:
	for entry in live:
		if str((entry as Dictionary).get("body_key", "")) == key:
			return entry
	return {}


static func _preference_checks(check: Callable) -> void:
	var state = SkyState.new()
	check.call(state.milky_way_enabled and state.planets_enabled and state.milky_way_style == "", "Milky Way and planets default on, band style follows the preset")
	check.call(state.effective_milky_way_variant() == "B", "Storybook preset maps to Milky Way variant B")
	state.style_preset = "subtle"
	check.call(state.effective_milky_way_variant() == "A", "Subtle preset maps to Milky Way variant A")
	state.style_preset = "vivid"
	check.call(state.effective_milky_way_variant() == "C", "Vivid preset maps to Milky Way variant C")
	state.milky_way_style = "A"
	check.call(state.effective_milky_way_variant() == "A", "Explicit Milky Way style override wins over the preset")
	state.milky_way_style = "Q"
	check.call(state.effective_milky_way_variant() == "C", "An unknown Milky Way style falls back to the preset mapping")
	# Dict round-trip, including clearing the override again.
	state.milky_way_enabled = false
	state.planets_enabled = false
	state.milky_way_style = "B"
	var copy = SkyState.new()
	copy.from_dict(state.to_dict())
	check.call(not copy.milky_way_enabled and not copy.planets_enabled and copy.milky_way_style == "B" and copy.effective_milky_way_variant() == "B", "Milky Way/planets toggles and style round-trip through to_dict/from_dict")
	copy.from_dict({"milky_way_style": ""})
	check.call(copy.milky_way_style == "" and copy.effective_milky_way_variant() == "C", "An empty Milky Way style clears the override")
	# CLI spellings: on/off/1/0/true/false, invalid values ignored.
	var cli = SkyState.new()
	for spelling in ["on", "1", "true"]:
		cli.apply_cli_arguments(PackedStringArray(["--sky-milky-way=%s" % spelling, "--sky-planets=%s" % spelling]))
		check.call(cli.milky_way_enabled and cli.planets_enabled, "CLI on-spelling %s enables Milky Way and planets" % spelling)
	for spelling in ["off", "0", "false"]:
		cli.apply_cli_arguments(PackedStringArray(["--sky-milky-way=%s" % spelling, "--sky-planets=%s" % spelling]))
		check.call(not cli.milky_way_enabled and not cli.planets_enabled, "CLI off-spelling %s disables Milky Way and planets" % spelling)
	cli.apply_cli_arguments(PackedStringArray(["--sky-milky-way=maybe", "--sky-planets=2"]))
	check.call(not cli.milky_way_enabled and not cli.planets_enabled, "Unknown CLI toggle values are ignored")
	cli.apply_cli_arguments(PackedStringArray(["--milky-way-style=A"]))
	check.call(cli.milky_way_style == "A" and cli.effective_milky_way_variant() == "A", "CLI --milky-way-style=A sets the override")
	cli.apply_cli_arguments(PackedStringArray(["--milky-way-style=auto"]))
	check.call(cli.milky_way_style == "" and cli.effective_milky_way_variant() == "B", "CLI --milky-way-style=auto clears the override to the preset")
	cli.apply_cli_arguments(PackedStringArray(["--milky-way-style=Z"]))
	check.call(cli.milky_way_style == "", "An unknown CLI Milky Way style is ignored")
	# Device-preference file round-trip through GraphicsSettings [sky].
	var directory := OS.get_cache_dir().path_join("vlacky-deep-sky-checks")
	DirAccess.make_dir_recursive_absolute(directory)
	var path := directory.path_join("graphics.cfg")
	var prefs = SkyState.new()
	prefs.milky_way_enabled = false
	prefs.planets_enabled = false
	prefs.milky_way_style = "C"
	check.call(GraphicsSettings.save_sky(path, prefs.to_dict()) == OK, "Deep-sky preferences save through GraphicsSettings (temp dir)")
	var stored := GraphicsSettings.load_sky(path)
	check.call(stored.get("milky_way_enabled") == false and stored.get("planets_enabled") == false and stored.get("milky_way_style") == "C", "GraphicsSettings [sky] holds the deep-sky keys")
	var reloaded = SkyState.new()
	reloaded.from_dict(stored)
	check.call(not reloaded.milky_way_enabled and not reloaded.planets_enabled and reloaded.effective_milky_way_variant() == "C", "Deep-sky preferences reload into a fresh state")
	var defaults := GraphicsSettings.load_sky(directory.path_join("missing.cfg"))
	check.call(defaults.get("milky_way_enabled") == true and defaults.get("planets_enabled") == true and defaults.get("milky_way_style") == "", "A missing preferences file defaults the deep-sky toggles on")
	DirAccess.remove_absolute(path)
	check.call(WorldStore.VERSION == 43, "WorldStore.VERSION stays 43 (device preferences only)")
	var saved_world: Dictionary = {"version": WorldStore.VERSION}
	check.call(not saved_world.has("milky_way_enabled") and not saved_world.has("sky_state"), "No sky preference leaks into the saved-world shape")


static func _curve_checks(check: Callable) -> void:
	# The magnitude-factor mirror matches SkyVisibility at neutral
	# geometry (altitude and separations saturated, no Moon term).
	for vmag in [-4.5, -2.0, -1.46, 0.0, 0.6, 1.2, 2.5]:
		var neutral := SkyVisibility.object_visibility(vmag, 90.0, 90.0, 90.0, 1.0, true)
		check.call(absf(PlanetLayer.planet_mag_factor(vmag) - neutral) < 1e-9, "Planet magnitude factor mirrors SkyVisibility at vmag %.2f" % vmag)
	# Relative peaks: Venus outshines Jupiter, which outshines a
	# Sirius-brightness point, which outshines the fainter planets at
	# their typical magnitudes (tints from Planets.PLANET_COLORS).
	var venus := PlanetLayer.effective_peak(-4.2, Planets.PLANET_COLORS["venus"])
	var jupiter := PlanetLayer.effective_peak(-2.1, Planets.PLANET_COLORS["jupiter"])
	var sirius_eq := PlanetLayer.effective_peak(-1.46, Color.WHITE)
	var mercury := PlanetLayer.effective_peak(-0.1, Planets.PLANET_COLORS["mercury"])
	var saturn := PlanetLayer.effective_peak(0.6, Planets.PLANET_COLORS["saturn"])
	var mars := PlanetLayer.effective_peak(1.2, Planets.PLANET_COLORS["mars"])
	check.call(venus > jupiter and jupiter > sirius_eq and sirius_eq > mercury and mercury > saturn and saturn > mars,
		"Planet peak ordering Venus>Jupiter>Sirius>Mercury>Saturn>Mars (%.2f>%.2f>%.2f>%.2f>%.2f>%.2f)" % [venus, jupiter, sirius_eq, mercury, saturn, mars])
	check.call(venus > 1.8 * sirius_eq and jupiter > sirius_eq, "Venus and Jupiter outshine Sirius's peak")
	check.call(PlanetLayer.effective_peak(-2.9, Planets.PLANET_COLORS["jupiter"]) > 1.2 * sirius_eq, "Bright-end Jupiter (-2.9) clearly outshines Sirius")
	check.call(PlanetLayer.planet_brightness(-4.5) > PlanetLayer.planet_brightness(-1.46) and PlanetLayer.planet_brightness(-1.46) > PlanetLayer.planet_brightness(1.0), "Baked planet brightness decreases with magnitude")
	# Sizes: bright planets glow larger than Sirius's star quad, Mars
	# stays near the bright-star size, everything keeps the floor.
	check.call(PlanetLayer.planet_size_rad(-4.2, 1.0) >= AstronomicalSky.star_size_rad(-1.46, 1.0), "Venus glows at least Sirius-size")
	check.call(PlanetLayer.planet_size_rad(-4.2, 1.0) >= PlanetLayer.planet_size_rad(-2.1, 1.0) and PlanetLayer.planet_size_rad(-2.1, 1.0) > PlanetLayer.planet_size_rad(1.2, 1.0), "Planet sizes shrink with magnitude")
	check.call(is_equal_approx(PlanetLayer.planet_size_rad(6.5, 1.0), 0.0032), "Faintest planets keep the 0.0032 rad floor")
	# The shader contract: additive unshaded points, no time term.
	var file := FileAccess.open("res://scripts/view3d/planets.gdshader", FileAccess.READ)
	check.call(file != null, "Planet shader file is present")
	if file != null:
		var text := file.get_as_text()
		file.close()
		check.call(text.contains("render_mode unshaded, cull_disabled, depth_draw_never, blend_add;"), "Planet shader is unshaded additive depth-never (gl_compatibility)")
		check.call(not text.contains("TIME"), "Planet shader has no time term (planets do not twinkle)")
		check.call(not text.contains("set_variant("), "Planet shader avoids the reserved scanner name")
	check.call(not FileAccess.open("res://scripts/view3d/planet_layer.gd", FileAccess.READ).get_as_text().contains("set_variant("), "Planet layer avoids the reserved scanner name")


static func _layer_checks(check: Callable) -> void:
	# Reference instant: 2026-04-15 18:00 UTC (20:00 CEST) -- Venus at
	# alt ~18 deg vmag -3.86, Jupiter alt ~59 deg vmag -2.12, the Moon
	# below the horizon. Manual-evening environment from SkyVisibility.
	var jd := SkyMath.julian_date(2026, 4, 15, 18, 0, 0.0, 0)
	var sun: Dictionary = SunMoon.sun_state(jd, LAT, LON)
	var moon: Dictionary = SunMoon.moon_state(jd, LAT, LON)
	var vis: Dictionary = SkyVisibility.evaluate(float(sun["alt_apparent_deg"]), float(moon["alt_apparent_deg"]), float(moon["k"]), "clear", "evening", false, "storybook")
	var env_vis := float(vis["planet_visibility"])
	var mag_limit := float(vis["planet_mag_limit"])
	var sun_radius := deg_to_rad(float(sun["angular_diameter_deg"])) * 0.5
	var moon_radius := deg_to_rad(0.27)
	var layer = PlanetLayer.new()
	layer.set_renderer_kind("shader")
	layer.set_sphere(Vector3.ZERO, 225.0)
	layer.update_planets(jd, LAT, LON, env_vis, mag_limit, sun["dir"], moon["dir"], float(moon["alt_apparent_deg"]), float(moon["k"]), sun_radius, moon_radius, true)
	check.call(layer.planet_samples == 1, "Planet layer samples the ephemeris once at the reference instant")
	check.call(layer.visible_planet_count() >= 2, "Venus and Jupiter are visible at evening twilight (got %d)" % layer.visible_planet_count())
	var venus_live := _live_by_key(layer.live_planets(), "venus")
	check.call(not venus_live.is_empty() and float(venus_live["alt_deg"]) > 10.0, "Evening Venus is live above 10 degrees")
	# One merged mesh for the five naked-eye planets (20 verts, 10 tris);
	# Uranus/Neptune join only with include_outer.
	var mesh: ArrayMesh = layer.mesh_instance.mesh
	check.call(mesh != null and mesh.get_surface_count() == 1, "Planet shader mesh is a single surface (one draw call)")
	var arrays: Array = mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	check.call(verts.size() == 20 and indices.size() == 30, "Five planet quads baked (20 verts, 10 triangles, got %d/%d)" % [verts.size(), indices.size()])
	# Steady frames: no resample, no uniform writes.
	var samples0: int = layer.planet_samples
	var writes0: int = layer.uniform_writes
	for repeat in 3:
		layer.update_planets(jd, LAT, LON, env_vis, mag_limit, sun["dir"], moon["dir"], float(moon["alt_apparent_deg"]), float(moon["k"]), sun_radius, moon_radius, false)
	check.call(layer.planet_samples == samples0 and layer.uniform_writes == writes0, "Steady planet frames add no samples and no uniform writes")
	# Between samples the stored directions rotate exactly with the
	# sidereal basis: 30 s later the live direction matches a fresh
	# ephemeris to a twentieth of a degree.
	var jd_later := jd + 30.0 / 86400.0
	layer.update_planets(jd_later, LAT, LON, env_vis, mag_limit, sun["dir"], moon["dir"], float(moon["alt_apparent_deg"]), float(moon["k"]), sun_radius, moon_radius, false)
	var venus_later := _live_by_key(layer.live_planets(), "venus")
	var venus_fresh: Dictionary = Planets.planet_state("venus", jd_later, LAT, LON)
	check.call(not venus_later.is_empty() and rad_to_deg((venus_later["dir"] as Vector3).angle_to(venus_fresh["dir"])) < 0.05, "Live planet direction rotates with the sidereal basis between samples")
	check.call(layer.planet_samples == samples0, "A 30 s step does not resample the ephemeris (60 s spacing)")
	# Explicit occlusion: behind the Sun disc/glare gate, then behind
	# the Moon disc, Venus disappears; restored directions bring it back.
	var venus_dir: Vector3 = venus_later["dir"]
	layer.update_planets(jd, LAT, LON, env_vis, mag_limit, venus_dir, moon["dir"], float(moon["alt_apparent_deg"]), float(moon["k"]), sun_radius, moon_radius, true)
	check.call(_live_by_key(layer.live_planets(), "venus").is_empty(), "Venus behind the Sun is suppressed")
	layer.update_planets(jd, LAT, LON, env_vis, mag_limit, sun["dir"], venus_dir, float(moon["alt_apparent_deg"]), float(moon["k"]), sun_radius, deg_to_rad(2.0), true)
	check.call(_live_by_key(layer.live_planets(), "venus").is_empty(), "Venus behind the Moon disc is suppressed")
	layer.update_planets(jd, LAT, LON, env_vis, mag_limit, sun["dir"], moon["dir"], float(moon["alt_apparent_deg"]), float(moon["k"]), sun_radius, moon_radius, true)
	check.call(not _live_by_key(layer.live_planets(), "venus").is_empty(), "Venus returns with the true Sun/Moon directions")
	# include_outer adds Uranus and Neptune quads on the next sample.
	layer.include_outer = true
	layer.update_planets(jd, LAT, LON, env_vis, mag_limit, sun["dir"], moon["dir"], float(moon["alt_apparent_deg"]), float(moon["k"]), sun_radius, moon_radius, true)
	var outer_verts: PackedVector3Array = layer.mesh_instance.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	check.call(outer_verts.size() == 28, "include_outer bakes all seven planets (28 verts, got %d)" % outer_verts.size())
	layer.include_outer = false
	layer.update_planets(jd, LAT, LON, env_vis, mag_limit, sun["dir"], moon["dir"], float(moon["alt_apparent_deg"]), float(moon["k"]), sun_radius, moon_radius, true)
	# The "off" renderer hides everything and samples nothing.
	layer.set_renderer_kind("off")
	var off_samples: int = layer.planet_samples
	layer.update_planets(jd, LAT, LON, env_vis, mag_limit, sun["dir"], moon["dir"], float(moon["alt_apparent_deg"]), float(moon["k"]), sun_radius, moon_radius, true)
	check.call(not layer.visible and layer.planet_samples == off_samples and layer.live_planets().is_empty(), "Off renderer hides the planet layer without sampling")
	layer.free()
	# Shader-free fallback: one merged tangent-quad mesh whose centres
	# are the live directions, throttled rebuilds, steady no-ops.
	var std_layer = PlanetLayer.new()
	std_layer.set_renderer_kind("standard")
	std_layer.set_sphere(Vector3.ZERO, 225.0)
	std_layer.update_planets(jd, LAT, LON, env_vis, mag_limit, sun["dir"], moon["dir"], float(moon["alt_apparent_deg"]), float(moon["k"]), sun_radius, moon_radius, true)
	std_layer.update_planets(jd, LAT, LON, env_vis, mag_limit, sun["dir"], moon["dir"], float(moon["alt_apparent_deg"]), float(moon["k"]), sun_radius, moon_radius, false)
	check.call(std_layer.standard_rebuilds == 1, "Standard planet fallback builds once at the reference instant (got %d)" % std_layer.standard_rebuilds)
	var std_mesh: ArrayMesh = std_layer.mesh_instance.mesh
	check.call(std_mesh != null and std_mesh.get_surface_count() == 1, "Standard planet mesh is a single surface (one draw call)")
	var std_verts: PackedVector3Array = std_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var std_live := std_layer.live_planets()
	check.call(std_verts.size() == std_live.size() * 4, "Standard fallback carries exactly the visible planet quads (%d verts, %d planets)" % [std_verts.size(), std_live.size()])
	var centroids_ok := true
	for q in std_live.size():
		var centroid: Vector3 = (std_verts[q * 4] + std_verts[q * 4 + 1] + std_verts[q * 4 + 2] + std_verts[q * 4 + 3]) * 0.25
		var live_dir: Vector3 = std_live[q]["dir"]
		if rad_to_deg(centroid.normalized().angle_to(live_dir)) > 0.1:
			centroids_ok = false
	check.call(centroids_ok, "Standard planet quads are centred on the live directions")
	var std_samples0: int = std_layer.planet_samples
	var std_writes0: int = std_layer.uniform_writes
	std_layer.update_planets(jd, LAT, LON, env_vis, mag_limit, sun["dir"], moon["dir"], float(moon["alt_apparent_deg"]), float(moon["k"]), sun_radius, moon_radius, false)
	check.call(std_layer.standard_rebuilds == 1 and std_layer.planet_samples == std_samples0 and std_layer.uniform_writes == std_writes0, "Steady standard frames rebuild nothing, sample nothing, write nothing")
	# Between rebuilds the standard instance rotates by the basis delta.
	std_layer.update_planets(jd + 30.0 / 86400.0, LAT, LON, env_vis, mag_limit, sun["dir"], moon["dir"], float(moon["alt_apparent_deg"]), float(moon["k"]), sun_radius, moon_radius, false)
	check.call(std_layer.mesh_instance.transform.basis != Basis.IDENTITY, "Standard planet instance rotates between rebuilds")
	check.call(std_layer.standard_rebuilds == 1, "A 30 s step inside the throttle does not rebuild the standard mesh")
	std_layer.free()
	# Horizon: at the January conjunction instant Venus is below the
	# horizon and inside 3 degrees of the Sun, so it stays hidden.
	var jd_jan := SkyMath.julian_date(2026, 1, 15, 17, 0, 0.0, 0)
	var sun_jan: Dictionary = SunMoon.sun_state(jd_jan, LAT, LON)
	var moon_jan: Dictionary = SunMoon.moon_state(jd_jan, LAT, LON)
	var vis_jan: Dictionary = SkyVisibility.evaluate(float(sun_jan["alt_apparent_deg"]), float(moon_jan["alt_apparent_deg"]), float(moon_jan["k"]), "clear", "evening", false, "storybook")
	var jan_layer = PlanetLayer.new()
	jan_layer.set_renderer_kind("shader")
	jan_layer.update_planets(jd_jan, LAT, LON, float(vis_jan["planet_visibility"]), float(vis_jan["planet_mag_limit"]), sun_jan["dir"], moon_jan["dir"], float(moon_jan["alt_apparent_deg"]), float(moon_jan["k"]), deg_to_rad(float(sun_jan["angular_diameter_deg"])) * 0.5, moon_radius, true)
	var venus_jan: Dictionary = Planets.planet_state("venus", jd_jan, LAT, LON)
	check.call(float(venus_jan["elongation_deg"]) < 3.0 and _live_by_key(jan_layer.live_planets(), "venus").is_empty(), "Venus at conjunction (elongation %.1f deg, alt %.1f) is hidden" % [float(venus_jan["elongation_deg"]), float(venus_jan["alt_apparent_deg"])])
	jan_layer.free()


static func _integration_checks(check: Callable, catalog) -> void:
	# Manual day: no deep layer is created, sampled or shown.
	var day_sky = _make_sky("shader", catalog)
	day_sky.state.set_custom_datetime(2026, 4, 15, 20, 0, 0.0, 120)
	day_sky.refresh(_source("day"), 0.0, true)
	check.call(day_sky.milky_way_layer == null and day_sky.planet_layer == null, "Manual day creates no deep-sky layers")
	check.call(day_sky.visible_sky_objects(true).is_empty(), "Manual day reports no visible sky objects")
	_free_sky(day_sky)
	# Manual evening (2026-04-15 20:00 CEST): Venus and Jupiter shine
	# through civil twilight, the Milky Way stays absent, and only the
	# planet layer is created.
	var evening_sky = _make_sky("shader", catalog)
	evening_sky.state.set_custom_datetime(2026, 4, 15, 20, 0, 0.0, 120)
	evening_sky.refresh(_source("evening"), 0.0, true)
	check.call(evening_sky.planet_layer != null and evening_sky.milky_way_layer == null, "Evening creates only the planet layer")
	var evening_live: Array = evening_sky.planet_layer.live_planets()
	check.call(not _live_by_key(evening_live, "venus").is_empty() and not _live_by_key(evening_live, "jupiter").is_empty(), "Venus (Večernice) and Jupiter shine at manual evening")
	var objects: Array = evening_sky.visible_sky_objects()
	check.call(objects.size() == evening_live.size(), "visible_sky_objects lists exactly the live planets")
	var keys_ok := true
	var venus_obj: Dictionary = {}
	for entry in objects:
		var obj: Dictionary = entry
		for key in DESCRIPTOR_KEYS:
			if not obj.has(key):
				keys_ok = false
		if str(obj.get("body_key", "")) == "venus":
			venus_obj = obj
	check.call(keys_ok and not venus_obj.is_empty() and str(venus_obj["kind"]) == "planet" and bool(venus_obj["visible"]) and float(venus_obj["alt_deg"]) > 0.0, "Planet descriptors carry the full uniform shape")
	check.call(str(venus_obj.get("id", "")) == "planet:venus" and absf(float(venus_obj.get("vmag", 0.0)) + 3.86) < 0.05, "Venus descriptor identity and magnitude match the ephemeris")
	# The same instant as manual morning: the twilight model is
	# symmetric, so the bright planets show there too (Jitřenka side).
	evening_sky.refresh(_source("morning"), 0.0, true)
	check.call(not _live_by_key(evening_sky.planet_layer.live_planets(), "venus").is_empty(), "Venus also shines at manual morning twilight")
	_free_sky(evening_sky)
	# Conjunction evening (2026-01-15 18:00 CET): Venus is gone.
	var conj_sky = _make_sky("shader", catalog)
	conj_sky.state.set_custom_datetime(2026, 1, 15, 18, 0, 0.0, 60)
	conj_sky.refresh(_source("evening"), 0.0, true)
	check.call(conj_sky.planet_layer != null and _live_by_key(conj_sky.planet_layer.live_planets(), "venus").is_empty(), "Venus at conjunction is hidden in the integrated sky")
	_free_sky(conj_sky)
	# Astronomical night, Moon down (2026-07-15 22:30 CEST): full
	# Milky Way, no lunar penalty on the star limit.
	var night_sky = _make_sky("shader", catalog)
	night_sky.state.set_custom_datetime(2026, 7, 15, 22, 30, 0.0, 120)
	night_sky.refresh(_source("night"), 0.0, true)
	check.call(night_sky.milky_way_layer != null and night_sky.milky_way_layer.is_layer_visible(), "Milky Way layer is visible on a moonless night")
	check.call(absf(night_sky._mw_vis - 1.0) < 0.01, "Moonless night Milky Way visibility is full (got %.3f)" % night_sky._mw_vis)
	check.call(night_sky.milky_way_layer.variant == "B", "Storybook preset drives Milky Way variant B")
	var new_limit := float(night_sky.material.get_shader_parameter("mag_limit"))
	check.call(absf(new_limit - AstronomicalSky.star_mag_limit_with_moon(1.0, -0.3, 0.0)) < 1e-6, "Moon-down star magnitude limit is the Etapa I/II value (got %.3f)" % new_limit)
	var night_objects: Array = night_sky.visible_sky_objects(true, 2.5)
	var star_count := 0
	var kinds := {}
	var shape_ok := true
	for entry in night_objects:
		var obj: Dictionary = entry
		kinds[str(obj["kind"])] = int(kinds.get(str(obj["kind"]), 0)) + 1
		for key in DESCRIPTOR_KEYS:
			if not obj.has(key):
				shape_ok = false
		if str(obj["kind"]) == "star":
			star_count += 1
			if float(obj["vmag"]) > 2.5 or float(obj["alt_deg"]) <= 0.0:
				shape_ok = false
	check.call(shape_ok and star_count > 0, "Star descriptors are capped, above the horizon and complete (%d stars)" % star_count)
	check.call(not kinds.has("sun") and not kinds.has("moon"), "No Sun/Moon descriptors while both are below the horizon")
	# Steady frames at night: nothing sampled, nothing written, in
	# either renderer (shader here; standard below).
	var sky_writes0: int = night_sky.uniform_writes
	var mw_writes0: int = night_sky.milky_way_layer.uniform_writes
	var planet_samples0: int = night_sky.planet_layer.planet_samples
	var planet_writes0: int = night_sky.planet_layer.uniform_writes
	for repeat in 3:
		night_sky.refresh(_source("night"), 0.0, false)
	check.call(night_sky.uniform_writes == sky_writes0 and night_sky.milky_way_layer.uniform_writes == mw_writes0 and night_sky.planet_layer.planet_samples == planet_samples0 and night_sky.planet_layer.uniform_writes == planet_writes0, "Steady integrated night frames write no uniforms and sample no planets")
	# Smooth Milky Way fade without jumps: one 60 fps step toward day
	# moves the band only slightly; snap lands it at zero.
	night_sky.refresh(_source("day"), 1.0 / 60.0, false)
	check.call(night_sky._mw_vis < 1.0 and night_sky._mw_vis > 0.9, "Milky Way fades smoothly (one frame to %.3f)" % night_sky._mw_vis)
	night_sky.refresh(_source("day"), 0.0, true)
	check.call(night_sky._mw_vis == 0.0 and not night_sky.milky_way_layer.is_layer_visible(), "Snap to day hides the Milky Way at once")
	_free_sky(night_sky)
	# Full-Moon night (2026-01-01 19:00 CET, Moon alt ~46 deg, k ~0.96):
	# the band is visibly thinned but present, the star limit drops by
	# ~0.7 mag, and the bright stars remain.
	var full_sky = _make_sky("shader", catalog)
	full_sky.state.set_custom_datetime(2026, 1, 1, 19, 0, 0.0, 60)
	full_sky.refresh(_source("night"), 0.0, true)
	check.call(full_sky._moon_wash > 0.9, "Full-Moon wash is near maximum (got %.3f)" % full_sky._moon_wash)
	check.call(full_sky._mw_vis > 0.2 and full_sky._mw_vis < 0.55, "Full Moon thins but does not erase the Milky Way (got %.3f)" % full_sky._mw_vis)
	check.call(full_sky.milky_way_layer.is_layer_visible() and full_sky._visibility > 0.5, "Stars and band survive the full Moon")
	var full_limit := float(full_sky.material.get_shader_parameter("mag_limit"))
	check.call(full_limit < new_limit - 0.5 and full_limit > new_limit - 0.9, "Full Moon lowers the star limit by ~0.7 mag (%.2f -> %.2f)" % [new_limit, full_limit])
	var full_objects: Array = full_sky.visible_sky_objects(true, 0.5)
	var has_moon := false
	for entry in full_objects:
		if str((entry as Dictionary).get("kind", "")) == "moon":
			has_moon = true
	check.call(has_moon, "Moon descriptor appears above the horizon with include_stars")
	# Style override and the Milky Way toggle through the state.
	full_sky.state.milky_way_style = "C"
	full_sky.refresh(_source("night"), 0.0, true)
	check.call(full_sky.milky_way_layer.variant == "C", "Explicit Milky Way style C override reaches the layer")
	full_sky.state.milky_way_enabled = false
	full_sky.refresh(_source("night"), 0.0, true)
	check.call(not full_sky.milky_way_layer.is_layer_visible(), "Disabling the Milky Way in state hides the band")
	full_sky.state.milky_way_enabled = true
	full_sky.refresh(_source("night"), 0.0, true)
	# Renderer kinds sync to both layers.
	full_sky.set_renderer_kind("standard")
	check.call(full_sky.milky_way_layer.renderer_kind == "standard" and full_sky.planet_layer.renderer_kind == "standard", "Renderer switch syncs to Milky Way and planet layers")
	full_sky.refresh(_source("night"), 0.0, true)
	check.call(full_sky.milky_way_layer.is_layer_visible(), "Standard Milky Way draws after the switch")
	# Classic mode after real use: everything hidden, nothing sampled.
	var classic_samples: int = full_sky.planet_layer.planet_samples
	full_sky.state.sky_mode = "classic"
	full_sky.refresh(_source("night"), 0.0, true)
	check.call(not full_sky.milky_way_layer.is_layer_visible() and not full_sky.planet_layer.visible, "Classic mode hides both deep layers")
	full_sky.refresh(_source("night"), 0.0, true)
	check.call(full_sky.planet_layer.planet_samples == classic_samples and full_sky.visible_sky_objects(true).is_empty(), "Classic mode samples nothing and reports no objects")
	_free_sky(full_sky)
	# Weather: fog erases the band, rain thins it to a trace.
	var fog_sky = _make_sky("shader", catalog)
	fog_sky.state.set_custom_datetime(2026, 7, 15, 22, 30, 0.0, 120)
	fog_sky.refresh(_source("night", "fog"), 0.0, true)
	check.call(fog_sky._mw_vis == 0.0 and (fog_sky.milky_way_layer == null or not fog_sky.milky_way_layer.is_layer_visible()), "Fog hides the Milky Way completely")
	fog_sky.refresh(_source("night", "rain"), 0.0, true)
	check.call(fog_sky._mw_vis > 0.0 and fog_sky._mw_vis < 0.1, "Rain thins the Milky Way to a trace (got %.3f)" % fog_sky._mw_vis)
	fog_sky.refresh(_source("night", "snow"), 0.0, true)
	check.call(fog_sky._mw_vis > 0.05 and fog_sky._mw_vis < 0.25, "Snow leaves a faint band (got %.3f)" % fog_sky._mw_vis)
	_free_sky(fog_sky)
	# Shader/standard orientation agreement for planets and the band:
	# same instant, both renderers, directions agree to 0.1 degrees.
	var shader_evening = _make_sky("shader", catalog)
	shader_evening.state.set_custom_datetime(2026, 4, 15, 20, 0, 0.0, 120)
	shader_evening.refresh(_source("evening"), 0.0, true)
	var std_evening = _make_sky("standard", catalog)
	std_evening.state.set_custom_datetime(2026, 4, 15, 20, 0, 0.0, 120)
	std_evening.refresh(_source("evening"), 0.0, true)
	var agree := true
	for entry in shader_evening.planet_layer.live_planets():
		var shader_entry: Dictionary = entry
		var std_entry := _live_by_key(std_evening.planet_layer.live_planets(), str(shader_entry["body_key"]))
		if std_entry.is_empty() or rad_to_deg((shader_entry["dir"] as Vector3).angle_to(std_entry["dir"])) > 0.1:
			agree = false
	check.call(agree and std_evening.planet_layer.visible_planet_count() == shader_evening.planet_layer.visible_planet_count(), "Shader and standard planet directions agree")
	var std_rebuilds0: int = std_evening.planet_layer.standard_rebuilds
	var std_samples0: int = std_evening.planet_layer.planet_samples
	for repeat in 3:
		std_evening.refresh(_source("evening"), 0.0, false)
	check.call(std_evening.planet_layer.standard_rebuilds == std_rebuilds0 and std_evening.planet_layer.planet_samples == std_samples0, "Steady standard evening frames rebuild and sample nothing")
	_free_sky(shader_evening)
	# Band orientation: a standard-mesh vertex direction equals the
	# galactic basis applied to the shader mesh's object direction.
	var shader_night = _make_sky("shader", catalog)
	shader_night.state.set_custom_datetime(2026, 7, 15, 22, 30, 0.0, 120)
	shader_night.refresh(_source("night"), 0.0, true)
	var std_night = _make_sky("standard", catalog)
	std_night.state.set_custom_datetime(2026, 7, 15, 22, 30, 0.0, 120)
	std_night.refresh(_source("night"), 0.0, true)
	var jd_night: float = std_night.state.resolve_jd_utc()
	var gal_basis := SkyMath.galactic_to_world_basis(jd_night, LAT, LON, true)
	var shader_verts: PackedVector3Array = shader_night.milky_way_layer.mesh_instance.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var std_verts_mw: PackedVector3Array = std_night.milky_way_layer.mesh_instance.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var band_ok := shader_verts.size() == std_verts_mw.size() and shader_verts.size() > 0
	if band_ok:
		for probe_index in [0, 100, 400, 800, shader_verts.size() - 1]:
			var expected: Vector3 = (gal_basis * shader_verts[probe_index]).normalized()
			if rad_to_deg(expected.angle_to(std_verts_mw[probe_index].normalized())) > 0.1:
				band_ok = false
	check.call(band_ok, "Standard Milky Way vertices match the shader galactic orientation")
	# Regression: steady standard frames must keep the built band mesh
	# (the renderer apply step must not null it between rebuilds).
	var mw_rebuilds0: int = std_night.milky_way_layer.standard_rebuilds
	std_night.refresh(_source("night"), 0.0, false)
	check.call(std_night.milky_way_layer.is_layer_visible() and std_night.milky_way_layer.standard_rebuilds == mw_rebuilds0, "Steady standard Milky Way frame keeps the built mesh without rebuilding")
	_free_sky(std_evening)
	_free_sky(shader_night)
	_free_sky(std_night)
