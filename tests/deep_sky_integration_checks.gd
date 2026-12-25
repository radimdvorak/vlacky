extends RefCounted
## Etapa III integration checks: SkyState/GraphicsSettings preference
## round-trips for the Milky Way and planet toggles (WorldStore stays
## at VERSION 44), the planet brightness/size curves against Sirius,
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
const SkyPicker := preload("res://scripts/astronomy/sky_picker.gd")
const CelestialResolver := preload("res://scripts/astronomy/celestial_resolver.gd")
const WorldStore := preload("res://scripts/world_store.gd")

const LAT := 49.0
const LON := 16.0
const DESCRIPTOR_KEYS := ["id", "kind", "body_key", "name_key", "ra_deg", "dec_deg", "alt_deg", "az_deg", "dir", "vmag", "visible", "color_rgb", "epoch", "ra_j2000_deg", "dec_j2000_deg"]


static func run(check: Callable) -> void:
	var catalog = StarCatalog.new()
	check.call(catalog.load_catalog(), "Deep-sky integration: HYG catalog loads")
	_preference_checks(check)
	_picker_checks(check)
	_curve_checks(check)
	_layer_checks(check)
	_integration_checks(check, catalog)
	_twilight_ramp_checks(check, catalog)


## In-tree regression (review P1): the Milky Way and planet layers
## must hang off the sky host with top_level = true — never under the
## scaled/rotated star sphere — or Godot multiplies the sphere
## transform into theirs (radius^2, broken orientation) and hiding
## the star sphere hides twilight planets. Runs inside the real
## SceneTree with the camera away from the origin (called from
## astronomy_test.gd, which owns the tree).
static func run_in_tree(tree: SceneTree, check: Callable) -> void:
	var host := Node3D.new()
	tree.root.add_child(host)
	var cam := Camera3D.new()
	cam.far = 250.0
	host.add_child(cam)
	cam.global_position = Vector3(40, 18, -25)
	cam.current = true
	var sky = AstronomicalSky.new()
	sky.state = SkyState.new()
	sky.state.sky_renderer_request = "shader"
	sky.state.set_custom_datetime(2026, 7, 15, 22, 30, 0.0, 120)
	host.add_child(sky)
	sky.refresh(_source("night"), 0.0, true)
	check.call(sky.milky_way_layer != null and sky.planet_layer != null, "In-tree night sky creates both deep layers")
	if sky.milky_way_layer != null and sky.planet_layer != null:
		check.call(sky.milky_way_layer.get_parent() == host and sky.planet_layer.get_parent() == host, "Deep layers parent to the sky host, not the star sphere")
		check.call(sky.milky_way_layer.top_level and sky.planet_layer.top_level, "Deep layers are top_level (parent transform never multiplied in)")
		check.call(sky.milky_way_layer.global_position.distance_to(cam.global_position) < 0.01
			and sky.planet_layer.global_position.distance_to(cam.global_position) < 0.01,
			"Deep layers centre on the off-origin camera (40, 18, -25)")
		var mw_scale: float = sky.milky_way_layer.global_transform.basis.get_scale().x
		var pl_scale: float = sky.planet_layer.global_transform.basis.get_scale().x
		check.call(absf(mw_scale - 225.0) < 1.0 and absf(pl_scale - 225.0 * 0.992) < 1.0 and mw_scale < 1000.0,
			"Layer scale is the radius once, not radius squared (MW %.1f, planets %.1f)" % [mw_scale, pl_scale])
		var jd: float = sky.state.resolve_jd_utc()
		var gal_basis := SkyMath.galactic_to_world_basis(jd, LAT, LON, true)
		var mw_on: Basis = sky.milky_way_layer.global_transform.basis.orthonormalized()
		check.call(rad_to_deg((mw_on * Vector3.RIGHT).angle_to(gal_basis * Vector3.RIGHT)) < 0.05,
			"Galactic centre orientation matches SkyMath in the real tree")
		var live_now: Array = sky.planet_layer.live_planets()
		var planet_orient_ok := not live_now.is_empty()
		if planet_orient_ok:
			var pl_on: Basis = sky.planet_layer.global_transform.basis.orthonormalized()
			var first_live: Dictionary = live_now[0]
			planet_orient_ok = rad_to_deg((pl_on * (first_live["eq_dir_date"] as Vector3)).angle_to(first_live["dir"])) < 0.05
		check.call(planet_orient_ok, "Live planet orientation matches SkyMath/Planets in the real tree")
	# Twilight independence: Venus is up while the star sphere can be
	# hidden — hiding the sphere must never hide the planet layer.
	sky.state.set_custom_datetime(2026, 4, 15, 20, 0, 0.0, 120)
	sky.refresh(_source("evening"), 0.0, true)
	var venus_up := sky.planet_layer != null and not _live_by_key(sky.planet_layer.live_planets(), "venus").is_empty()
	sky.visible = false
	check.call(venus_up and sky.planet_layer != null and sky.planet_layer.is_visible_in_tree(),
		"Hidden star sphere does not hide twilight Venus (top_level host)")
	# Leaving the tree cleans the host attachments up (review P1):
	# _exit_tree queue-frees them, so they are gone a frame later.
	host.remove_child(sky)
	sky.free()
	await tree.process_frame
	check.call(host.get_child_count() == 1, "_exit_tree removes the top_level attachments from the host (only the camera remains)")
	# Forced standard in the real tree: _ready must not create the
	# layers' ShaderMaterials on the way in (review P3).
	var sky_std = AstronomicalSky.new()
	sky_std.state = SkyState.new()
	sky_std.state.sky_renderer_request = "standard"
	sky_std.state.set_custom_datetime(2026, 7, 15, 22, 30, 0.0, 120)
	host.add_child(sky_std)
	sky_std.refresh(_source("night"), 0.0, true)
	check.call(sky_std.milky_way_layer != null and sky_std.planet_layer != null
		and sky_std.milky_way_layer.material == null and sky_std.planet_layer.material == null
		and sky_std.milky_way_layer.is_layer_visible(),
		"In-tree forced standard creates no layer ShaderMaterial and still draws")
	host.remove_child(sky_std)
	sky_std.free()
	await tree.process_frame
	host.free()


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
	var directory := OS.get_cache_dir().path_join("vlacky-deep-sky-checks-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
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
	check.call(WorldStore.VERSION == 45, "WorldStore.VERSION stays 45 (device preferences only)")
	var saved_world: Dictionary = {"version": WorldStore.VERSION}
	check.call(not saved_world.has("milky_way_enabled") and not saved_world.has("sky_state"), "No sky preference leaks into the saved-world shape")


## Etapa IV-C picker: pure ranking over synthetic descriptors on a
## fixed tap ray - tolerance math, the Czech name table, group order
## (Moon/planet > bright star/Sun > constellation), the brightness
## bonus, the magnitude and horizon cutoffs, disc radii, tap cycling
## and the compass/names preferences (GraphicsSettings [sky] only).
static func _picker_checks(check: Callable) -> void:
	check.call(is_equal_approx(SkyPicker.tolerance_deg(60.0, 1200.0), 2.4), "Picker tolerance: 48px finger at FOV 60 over 1200px is 2.4 degrees")
	check.call(is_equal_approx(SkyPicker.tolerance_deg(75.0, 1200.0), 3.0), "Picker tolerance scales with the field of view")
	check.call(is_equal_approx(SkyPicker.tolerance_deg(60.0, 600.0), 4.8), "Picker tolerance scales with the screen height")
	# The named sixteen stars plus Sun, Moon and the planets.
	var named := {
		"hr424": "Polárka", "hr2491": "Sirius", "hr7001": "Vega", "hr5340": "Arktur",
		"hr1708": "Kapela", "hr1713": "Rigel", "hr2061": "Betelgeuze", "hr2943": "Prokyon",
		"hr1457": "Aldebaran", "hr7557": "Altair", "hr7924": "Deneb", "hr3982": "Regulus",
		"hr5056": "Spika", "hr6134": "Antares", "hr2891": "Kastor", "hr2990": "Pollux",
		"sun": "Slunce", "moon": "Měsíc", "mercury": "Merkur", "venus": "Venuše",
		"mars": "Mars", "jupiter": "Jupiter", "saturn": "Saturn",
	}
	for key in named:
		check.call(SkyPicker.display_name(key) == named[key], "Czech name table holds %s" % key)
	check.call(SkyPicker.display_name("hr9999") == "", "An unnamed star has no display name")
	var tap := _picker_dir(100.0, 40.0)
	var tol := SkyPicker.tolerance_deg(60.0, 1200.0)
	# Group order: the Moon at the tap point beats a planet 1 degree
	# away and a star exactly under the finger.
	var crowd := [
		_picker_desc("star", "star:hr1", 100.0, 40.0, 0.0),
		_picker_desc("planet", "jupiter", 101.0, 40.0, -2.0),
		_picker_desc("moon", "moon", 100.0, 40.0, -11.0),
	]
	check.call(str(SkyPicker.pick(tap, crowd, 60.0, 1200.0).get("id", "")) == "moon", "Moon beats planet and star under the same tap")
	# A planet 2 degrees away still beats a bright star at the point.
	var duel := [
		_picker_desc("star", "star:hr2", 100.0, 40.0, -1.5),
		_picker_desc("planet", "mars", 102.0, 40.0, -1.0),
	]
	check.call(str(SkyPicker.pick(tap, duel, 60.0, 1200.0).get("id", "")) == "mars", "Planet group outranks a nearer bright star")
	# Inside a group the brightness bonus decides near-equal distances:
	# the mag -1.5 star 0.8 degrees away beats the mag 2.5 star 0.5 away.
	var stars := [
		_picker_desc("star", "star:faint", 100.5, 40.0, 2.5),
		_picker_desc("star", "star:bright", 99.2, 40.0, -1.5),
	]
	check.call(str(SkyPicker.pick(tap, stars, 60.0, 1200.0).get("id", "")) == "star:bright", "Brighter star wins a near-tie by the magnitude bonus")
	# Magnitude limit and horizon: neither is ever a candidate.
	check.call(SkyPicker.pick(tap, [_picker_desc("star", "star:dim", 100.0, 40.0, 3.5)], 60.0, 1200.0).is_empty(), "A star fainter than mag 3.0 cannot be picked")
	var below := _picker_desc("moon", "moon", 100.0, 40.0, -11.0)
	below["alt_deg"] = -2.0
	check.call(SkyPicker.pick(tap, [below], 60.0, 1200.0).is_empty(), "An object below the horizon cannot be picked")
	var sun := _picker_desc("sun", "sun", 100.0, 40.0, -26.7)
	check.call(str(SkyPicker.pick(tap, [sun], 60.0, 1200.0).get("kind", "")) == "sun", "The Sun above the horizon is pickable (future telescope target)")
	# Cycling walks the ranking and wraps.
	var pair := [
		_picker_desc("star", "star:a", 100.0, 40.0, 0.5),
		_picker_desc("star", "star:b", 101.0, 40.0, 0.5),
	]
	check.call(str(SkyPicker.pick(tap, pair, 60.0, 1200.0, 0).get("id", "")) == "star:a", "First tap picks the best candidate")
	check.call(str(SkyPicker.pick(tap, pair, 60.0, 1200.0, 1).get("id", "")) == "star:b", "Repeated tap cycles to the next candidate")
	check.call(str(SkyPicker.pick(tap, pair, 60.0, 1200.0, 2).get("id", "")) == "star:a", "Cycling wraps around the ranking")
	check.call(SkyPicker.ranked_candidates(tap, pair, tol).size() == 2, "Ranking reports both candidates")
	# A wide Moon disc reaches past its centre distance.
	var fat_moon := _picker_desc("moon", "moon", 103.0, 40.0, -11.0)
	fat_moon["angular_radius_deg"] = 1.2
	check.call(str(SkyPicker.pick(tap, [fat_moon], 60.0, 1200.0).get("id", "")) == "moon", "The Moon's disc radius counts toward the tap")
	check.call(not fat_moon.has("score"), "Picking never mutates the input descriptors")
	# Dusk neighbour (drawn Sun = drawn Moon): with the large
	# drawn Sun disc at a dusk altitude, a tap on a neighbouring
	# planet still picks the planet (body group ranks first),
	# and a tap on the Sun disc away from any body picks the Sun.
	var dusk_sun := _picker_desc("sun", "sun", 180.0, 5.0, -26.7)
	dusk_sun["angular_radius_deg"] = rad_to_deg(CelestialResolver.drawn_body_radius_rad("C", 1.0))
	var dusk_planet := _picker_desc("planet", "venus", 183.0, 5.0, -4.0)
	check.call(str(SkyPicker.pick(_picker_dir(183.0, 5.0), [dusk_sun, dusk_planet], 60.0, 1200.0).get("id", "")) == "venus",
		"Dusk tap on the planet beside the drawn Sun picks the planet")
	check.call(str(SkyPicker.pick(_picker_dir(179.2, 5.0), [dusk_sun, dusk_planet], 60.0, 1200.0).get("id", "")) == "sun",
		"Dusk tap on the drawn Sun disc away from the planet picks the Sun")
	# Constellations rank below points and need a radius to be reachable.
	var area := _picker_desc("constellation", "ori", 104.0, 40.0, 0.0)
	area["angular_radius_deg"] = 6.0
	var mixed := [_picker_desc("star", "star:c", 100.2, 40.0, 1.0), area]
	var ranked := SkyPicker.ranked_candidates(tap, mixed, tol)
	check.call(ranked.size() == 2 and str((ranked[0]["descriptor"] as Dictionary).get("id", "")) == "star:c" and str((ranked[1]["descriptor"] as Dictionary).get("id", "")) == "ori", "Constellation ranks below the point under the tap")
	check.call(str(SkyPicker.pick(tap, mixed, 60.0, 1200.0, 1).get("id", "")) == "ori", "Cycling reaches the constellation after the star")
	check.call(SkyPicker.pick(tap, [_picker_desc("constellation", "lyr", 100.0, 40.0, 0.0)], 60.0, 1200.0).is_empty(), "A constellation without a radius is never picked")
	check.call(SkyPicker.pick(tap, [], 60.0, 1200.0).is_empty(), "Empty sky picks nothing")
	check.call(SkyPicker.group_of("asterism") == -1, "Asterisms never pick (Velký vůz belongs to UMa)")
	var dpr := _picker_desc("asterism", "bdr", 100.0, 40.0, 0.0)
	dpr["angular_radius_deg"] = 8.0
	check.call(SkyPicker.pick(tap, [dpr], 60.0, 1200.0).is_empty(), "An asterism alone never picks even with a radius")
	# Compass/names preferences: defaults, dict round-trip, CLI, file.
	var fresh = SkyState.new()
	check.call(fresh.compass and not fresh.names_enabled and not fresh.voice_enabled, "Compass defaults on, names and voice default off")
	fresh.compass = false
	fresh.names_enabled = true
	fresh.voice_enabled = true
	var copy = SkyState.new()
	copy.from_dict(fresh.to_dict())
	check.call(not copy.compass and copy.names_enabled and copy.voice_enabled, "Compass/names/voice round-trip through to_dict/from_dict")
	var cli = SkyState.new()
	cli.apply_cli_arguments(PackedStringArray(["--sky-compass=off", "--sky-names=on", "--sky-voice=on"]))
	check.call(not cli.compass and cli.names_enabled and cli.voice_enabled, "CLI spells the compass, names and voice toggles")
	var cli_off = SkyState.new()
	cli_off.voice_enabled = true
	cli_off.apply_cli_arguments(PackedStringArray(["--sky-voice=off"]))
	check.call(not cli_off.voice_enabled, "CLI --sky-voice=off clears spoken names")
	var directory := OS.get_cache_dir().path_join("vlacky-deep-sky-checks-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(directory)
	var prefs = SkyState.new()
	prefs.compass = false
	prefs.names_enabled = true
	prefs.voice_enabled = true
	check.call(GraphicsSettings.save_sky(directory.path_join("graphics.cfg"), prefs.to_dict()) == OK, "Compass/names/voice save through GraphicsSettings (temp dir)")
	var stored := GraphicsSettings.load_sky(directory.path_join("graphics.cfg"))
	check.call(stored.get("compass") == false and stored.get("names_enabled") == true and stored.get("voice_enabled") == true, "GraphicsSettings [sky] holds compass, names and voice")
	var defaults := GraphicsSettings.load_sky(directory.path_join("missing.cfg"))
	check.call(defaults.get("compass") == true and defaults.get("names_enabled") == false and defaults.get("voice_enabled") == false, "A missing preferences file defaults compass on, names and voice off")


static func _picker_dir(az_deg: float, el_deg: float) -> Vector3:
	var az := deg_to_rad(az_deg)
	var el := deg_to_rad(el_deg)
	return Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el))


static func _picker_desc(kind: String, id: String, az_deg: float, el_deg: float, vmag: float) -> Dictionary:
	return {
		"id": id,
		"kind": kind,
		"body_key": id,
		"name_key": id,
		"alt_deg": el_deg,
		"az_deg": az_deg,
		"dir": _picker_dir(az_deg, el_deg),
		"vmag": vmag,
		"visible": true,
	}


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
	# One merged mesh carrying exactly the CPU-visible planets (the
	# per-planet occlusion mask is enforced by geometry: a suppressed
	# planet gets no quad and cannot halo across the occluder);
	# Uranus/Neptune join only with include_outer.
	var mesh: ArrayMesh = layer.mesh_instance.mesh
	check.call(mesh != null and mesh.get_surface_count() == 1, "Planet shader mesh is a single surface (one draw call)")
	var arrays: Array = mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	check.call(verts.size() == layer.visible_planet_count() * 4 and indices.size() == verts.size() / 4 * 6,
		"Shader mesh carries exactly the visible planet quads (%d verts, %d triangles, %d planets)" % [verts.size(), indices.size() / 3, layer.visible_planet_count()])
	# Steady frames: no resample, no uniform writes, and the
	# preallocated live-state dictionaries are updated in place
	# (same instances — copies happen only in live_planets()).
	var samples0: int = layer.planet_samples
	var writes0: int = layer.uniform_writes
	var live_entry_before: Dictionary = layer._live[0]
	live_entry_before["__inplace_probe__"] = 1
	for repeat in 3:
		layer.update_planets(jd, LAT, LON, env_vis, mag_limit, sun["dir"], moon["dir"], float(moon["alt_apparent_deg"]), float(moon["k"]), sun_radius, moon_radius, false)
	check.call(layer.planet_samples == samples0 and layer.uniform_writes == writes0, "Steady planet frames add no samples and no uniform writes")
	check.call((layer._live[0] as Dictionary).has("__inplace_probe__"), "Steady planet frames reuse the preallocated live entries (0 allocations)")
	(layer._live[0] as Dictionary).erase("__inplace_probe__")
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
	# Regression (review P2): with Venus behind the Moon disc while
	# Jupiter stays visible, neither renderer may draw Venus — the
	# shader mesh carries no Venus quad (mask enforced by geometry,
	# no halo across the disc) and the standard mesh likewise, while
	# Jupiter keeps a lit quad with alpha > 0 in both.
	var venus_state: Dictionary = Planets.planet_state("venus", jd, LAT, LON)
	var jupiter_state: Dictionary = Planets.planet_state("jupiter", jd, LAT, LON)
	var venus_eq: Vector3 = venus_state["eq_dir_date"]
	var jupiter_eq: Vector3 = jupiter_state["eq_dir_date"]
	layer.update_planets(jd, LAT, LON, env_vis, mag_limit, sun["dir"], venus_state["dir"], float(moon["alt_apparent_deg"]), float(moon["k"]), sun_radius, deg_to_rad(2.0), true)
	var shader_occl_mesh: ArrayMesh = layer.mesh_instance.mesh
	var shader_occl_verts: PackedVector3Array = shader_occl_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] if shader_occl_mesh != null and shader_occl_mesh.get_surface_count() > 0 else PackedVector3Array()
	var venus_quad_found := false
	var jupiter_quad_found := false
	for q in shader_occl_verts.size() / 4:
		var quad_dir: Vector3 = shader_occl_verts[q * 4]
		if rad_to_deg(quad_dir.angle_to(venus_eq)) < 0.05:
			venus_quad_found = true
		if rad_to_deg(quad_dir.angle_to(jupiter_eq)) < 0.05:
			jupiter_quad_found = true
	check.call(_live_by_key(layer.live_planets(), "venus").is_empty() and not _live_by_key(layer.live_planets(), "jupiter").is_empty()
		and not venus_quad_found and jupiter_quad_found,
		"Shader path: Moon-occluded Venus has no quad while Jupiter draws")
	var std_occl = PlanetLayer.new()
	std_occl.set_renderer_kind("standard")
	std_occl.set_sphere(Vector3.ZERO, 225.0)
	std_occl.update_planets(jd, LAT, LON, env_vis, mag_limit, sun["dir"], venus_state["dir"], float(moon["alt_apparent_deg"]), float(moon["k"]), sun_radius, deg_to_rad(2.0), true)
	var std_occl_mesh: ArrayMesh = std_occl.mesh_instance.mesh
	var std_occl_ok := std_occl_mesh != null and std_occl_mesh.get_surface_count() > 0
	var std_venus_found := false
	var std_jupiter_lit := false
	if std_occl_ok:
		var occl_arrays: Array = std_occl_mesh.surface_get_arrays(0)
		var occl_verts: PackedVector3Array = occl_arrays[Mesh.ARRAY_VERTEX]
		var occl_colors: PackedColorArray = occl_arrays[Mesh.ARRAY_COLOR]
		for q in occl_verts.size() / 4:
			var centroid: Vector3 = (occl_verts[q * 4] + occl_verts[q * 4 + 1] + occl_verts[q * 4 + 2] + occl_verts[q * 4 + 3]) * 0.25
			if rad_to_deg(centroid.normalized().angle_to(venus_state["dir"])) < 0.5:
				std_venus_found = true
			if rad_to_deg(centroid.normalized().angle_to(jupiter_state["dir"])) < 0.1 and occl_colors[q * 4].a > 0.0:
				std_jupiter_lit = true
	check.call(std_occl_ok and not std_venus_found and std_jupiter_lit,
		"Standard path: Moon-occluded Venus has no quad (alpha 0) while Jupiter draws lit")
	# The same occlusion change WITHOUT a snap (no resample) must
	# still rebuild the standard mesh via the quantized visibility
	# key — Jupiter staying visible must not mask Venus's exit.
	var key_rebuilds0: int = std_occl.standard_rebuilds
	std_occl.update_planets(jd, LAT, LON, env_vis, mag_limit, sun["dir"], moon["dir"], float(moon["alt_apparent_deg"]), float(moon["k"]), sun_radius, moon_radius, false)
	check.call(std_occl.standard_rebuilds > key_rebuilds0 and not _live_by_key(std_occl.live_planets(), "venus").is_empty(),
		"Visibility-key change rebuilds the standard mesh without a snap")
	std_occl.free()
	# Geometric horizon gate: Jupiter at alt ~1.1 deg (2026-02-19
	# evening rise, opposition) sits inside its quad-corner + 0.30 deg
	# gate, so it stays hidden and no drawn standard vertex touches
	# the horizon band.
	var jd_low := 2461042.16667
	var sun_low: Dictionary = SunMoon.sun_state(jd_low, LAT, LON)
	var moon_low: Dictionary = SunMoon.moon_state(jd_low, LAT, LON)
	var vis_low: Dictionary = SkyVisibility.evaluate(float(sun_low["alt_apparent_deg"]), float(moon_low["alt_apparent_deg"]), float(moon_low["k"]), "clear", "night", false, "storybook")
	var low_state: Dictionary = Planets.planet_state("jupiter", jd_low, LAT, LON)
	check.call(float(low_state["alt_deg"]) > 0.5 and float(low_state["alt_deg"]) < 2.0,
		"Low-Jupiter probe instant has Jupiter just above the horizon (alt %.2f)" % float(low_state["alt_deg"]))
	var low_layer = PlanetLayer.new()
	low_layer.set_renderer_kind("standard")
	low_layer.set_sphere(Vector3.ZERO, 225.0)
	low_layer.update_planets(jd_low, LAT, LON, float(vis_low["planet_visibility"]), float(vis_low["planet_mag_limit"]), sun_low["dir"], moon_low["dir"], float(moon_low["alt_apparent_deg"]), float(moon_low["k"]), deg_to_rad(float(sun_low["angular_diameter_deg"])) * 0.5, deg_to_rad(0.27), true)
	var low_ok := _live_by_key(low_layer.live_planets(), "jupiter").is_empty()
	if low_layer.mesh_instance.mesh != null and low_layer.mesh_instance.mesh.get_surface_count() > 0:
		var low_verts: PackedVector3Array = low_layer.mesh_instance.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for vpos in low_verts:
			if vpos.normalized().y <= sin(deg_to_rad(0.30)):
				low_ok = false
	check.call(low_ok, "Geometric horizon gate hides the low Jupiter and keeps every standard vertex above the 0.30 deg band")
	low_layer.free()
	# hide_layer clears the live state completely.
	layer.hide_layer()
	check.call(layer.live_planets().is_empty() and layer.visible_planet_count() == 0 and not layer.visible, "hide_layer clears the live planet state")
	layer.update_planets(jd, LAT, LON, env_vis, mag_limit, sun["dir"], moon["dir"], float(moon["alt_apparent_deg"]), float(moon["k"]), sun_radius, moon_radius, true)
	# include_outer adds Uranus and Neptune quads on the next sample.
	layer.include_outer = true
	layer.update_planets(jd, LAT, LON, env_vis, mag_limit, sun["dir"], moon["dir"], float(moon["alt_apparent_deg"]), float(moon["k"]), sun_radius, moon_radius, true)
	var outer_verts: PackedVector3Array = layer.mesh_instance.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	check.call(outer_verts.size() == layer.visible_planet_count() * 4, "include_outer samples all seven planets and bakes the visible quads (%d verts, %d planets)" % [outer_verts.size(), layer.visible_planet_count()])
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
	# Hidden layers never report planets: disabled planets (and the
	# hide_layer() clearing behind it) empty the planet descriptors
	# even though the ephemeris was live a moment ago (review P2).
	evening_sky.state.planets_enabled = false
	evening_sky.refresh(_source("morning"), 0.0, true)
	var disabled_planets_ok := true
	for entry in evening_sky.visible_sky_objects(true):
		if str((entry as Dictionary).get("kind", "")) == "planet":
			disabled_planets_ok = false
	check.call(disabled_planets_ok and evening_sky.planet_layer.live_planets().is_empty(), "Disabled planets report no descriptors (hidden layer stays hidden)")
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
	check.call(absf(new_limit - night_sky._star_mag_limit) < 1e-6 and new_limit > 6.0, "Moon-down star magnitude limit is the SkyVisibility night value written verbatim (got %.3f)" % new_limit)
	check.call(absf(float(night_sky.material.get_shader_parameter("cloud_attenuation")) - float(night_sky._sky_vis["weather_attenuation"])) < 1e-6, "Star weather attenuation is the SkyVisibility value (single source)")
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
	# Epoch unification (review P2): every descriptor's ra_deg/dec_deg
	# is the equinox of date — reconstructing the world direction
	# through the celestial (no-precession) basis must reproduce the
	# descriptor dir, and the J2000 pair must precess onto the same
	# of-date direction, for stars and planets alike.
	var epoch_ok := true
	var epoch_checked := 0
	var jd_night_epoch: float = night_sky._last_jd
	var celestial_epoch := SkyMath.celestial_to_world_basis(SkyMath.lst_rad(jd_night_epoch, LON), deg_to_rad(LAT))
	var prec_epoch := SkyMath.precession_matrix_j2000_to_date(jd_night_epoch + SkyMath.TT_MINUS_UTC_SECONDS / 86400.0)
	for entry in night_objects:
		var obj: Dictionary = entry
		if str(obj.get("epoch", "")) != "date":
			epoch_ok = false
		var date_vec := SkyMath.j2000_unit_vector(deg_to_rad(float(obj["ra_deg"])), deg_to_rad(float(obj["dec_deg"])))
		if rad_to_deg((celestial_epoch * date_vec).normalized().angle_to((obj["dir"] as Vector3).normalized())) > 0.05:
			epoch_ok = false
		var j2000_vec := SkyMath.j2000_unit_vector(deg_to_rad(float(obj["ra_j2000_deg"])), deg_to_rad(float(obj["dec_j2000_deg"])))
		if rad_to_deg((prec_epoch * j2000_vec).normalized().angle_to(date_vec)) > 0.05:
			epoch_ok = false
		epoch_checked += 1
	check.call(epoch_ok and epoch_checked > 0, "All descriptors use equinox-of-date RA/Dec with a consistent J2000 pair (%d checked)" % epoch_checked)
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
	check.call(full_limit < new_limit - 1.5 and full_limit > new_limit - 2.7, "Full Moon lowers the star limit by the SkyVisibility wash (~2.2 mag at full wash, %.2f -> %.2f)" % [new_limit, full_limit])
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
	check.call(std_evening.milky_way_layer == null or std_evening.milky_way_layer.material == null, "Forced standard never creates the Milky Way ShaderMaterial")
	check.call(std_evening.planet_layer.material == null, "Forced standard never creates the planet ShaderMaterial")
	var std_rebuilds0: int = std_evening.planet_layer.standard_rebuilds
	var std_samples0: int = std_evening.planet_layer.planet_samples
	for repeat in 3:
		std_evening.refresh(_source("evening"), 0.0, false)
	check.call(std_evening.planet_layer.standard_rebuilds == std_rebuilds0 and std_evening.planet_layer.planet_samples == std_samples0, "Steady standard evening frames rebuild and sample nothing")
	_free_sky(shader_evening)
	# Band orientation: the standard mesh is the clipped band, so for
	# every probed shader object direction above the horizon guard a
	# standard vertex with the galactic-basis image direction exists.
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
	var band_ok := not std_verts_mw.is_empty()
	var band_probes := 0
	if band_ok:
		for probe_index in range(0, shader_verts.size(), 97):
			var expected: Vector3 = (gal_basis * shader_verts[probe_index]).normalized()
			if expected.y <= 0.16:
				continue
			band_probes += 1
			var best_angle := 999.0
			for sv in std_verts_mw:
				best_angle = minf(best_angle, rad_to_deg(sv.normalized().angle_to(expected)))
			if best_angle > 0.1:
				band_ok = false
	check.call(band_ok and band_probes >= 2, "Standard Milky Way vertices match the shader galactic orientation (%d probes)" % band_probes)
	# Regression: steady standard frames must keep the built band mesh
	# (the renderer apply step must not null it between rebuilds).
	var mw_rebuilds0: int = std_night.milky_way_layer.standard_rebuilds
	std_night.refresh(_source("night"), 0.0, false)
	check.call(std_night.milky_way_layer.is_layer_visible() and std_night.milky_way_layer.standard_rebuilds == mw_rebuilds0, "Steady standard Milky Way frame keeps the built mesh without rebuilding")
	_free_sky(std_evening)
	_free_sky(shader_night)
	_free_sky(std_night)
	# Automatic twilight through the single SkyVisibility source
	# (review P2): stepping a real evening (2026-04-15, CEST) with
	# day_auto on must deepen stars, planets and the Milky Way
	# together and smoothly — the star uniforms are the evaluated
	# SkyVisibility outputs verbatim, and Venus emerges while the
	# stars are still faint.
	var auto_sky = _make_sky("shader", catalog)
	var auto_source = _source("evening")
	auto_source.day_auto = true
	var prev_star := -1.0
	var prev_planet := -1.0
	var prev_mw := -1.0
	var monotonic := true
	var first_star := -1.0
	var last_star := -1.0
	var last_mw := -1.0
	var venus_early := false
	for step in 13:
		var minute_of_day := 19 * 60 + 30 + step * 15
		auto_sky.state.set_custom_datetime(2026, 4, 15, minute_of_day / 60, minute_of_day % 60, 0.0, 120)
		auto_sky.refresh(auto_source, 0.0, true)
		var star_now: float = auto_sky._visibility
		var planet_now := float(auto_sky._sky_vis.get("planet_visibility", 0.0))
		var mw_now: float = auto_sky._mw_vis
		if first_star < 0.0:
			first_star = star_now
		last_star = star_now
		last_mw = mw_now
		if star_now < prev_star - 1e-9 or planet_now < prev_planet - 1e-9 or mw_now < prev_mw - 1e-9:
			monotonic = false
		prev_star = star_now
		prev_planet = planet_now
		prev_mw = mw_now
		if auto_sky.planet_layer != null and not _live_by_key(auto_sky.planet_layer.live_planets(), "venus").is_empty() and star_now < 0.35:
			venus_early = true
	check.call(monotonic and last_star > first_star + 0.2 and last_mw > 0.0,
		"Automatic twilight deepens stars and Milky Way together (stars %.2f -> %.2f, MW %.3f)" % [first_star, last_star, last_mw])
	check.call(venus_early, "Venus emerges in automatic twilight while stars are still faint (<0.35)")
	check.call(absf(float(auto_sky.material.get_shader_parameter("mag_limit")) - auto_sky._star_mag_limit) < 1e-6
		and absf(float(auto_sky.material.get_shader_parameter("cloud_attenuation")) - auto_sky._star_weather_att) < 1e-6,
		"Star uniforms come verbatim from the single SkyVisibility evaluation")
	check.call(auto_sky._sky_vis.has("star_visibility") and auto_sky._sky_vis.has("planet_visibility") and auto_sky._sky_vis.has("milky_way_visibility"),
		"One evaluation carries stars, planets and Milky Way")
	_free_sky(auto_sky)


## Review 2 P2 regression: an unsnapped twilight ramp at a FIXED JD in
## the standard renderer must not leave the first near-empty build in
## place. The ramp starts from _visibility 0 in automatic mode at the
## civil-twilight-end instant (Sun -6 deg on 2026-04-15): the first
## visible frame builds the fallback mesh at a tiny baked visibility
## (per-star alpha under the 0.004 discard), and as _visibility then
## grows toward the SkyVisibility target the standard mesh must
## rebuild past the built level (throttled movement rebuild on
## visibility growth / magnitude-limit step, drift being exactly 0)
## so the finished ramp shows a real star mesh, not an empty one.
## The 250 ms throttle window is simulated by rewinding the rebuild
## clock, exactly as the real-time throttle would expire between
## frames of a live ramp.
static func _twilight_ramp_checks(check: Callable, catalog) -> void:
	# First 5-minute step on 2026-04-15 (CEST) where the Sun reaches
	# -6 deg at the test locality.
	var ramp_hour := 20
	var ramp_minute := 0
	var found := false
	for minute_of_day in range(18 * 60, 23 * 60, 5):
		var jd_probe := SkyMath.julian_date(2026, 4, 15, minute_of_day / 60, minute_of_day % 60, 0.0, 120)
		if float(SunMoon.sun_state(jd_probe, LAT, LON)["alt_deg"]) <= -6.0:
			ramp_hour = minute_of_day / 60
			ramp_minute = minute_of_day % 60
			found = true
			break
	check.call(found, "Twilight ramp instant found (Sun -6 deg, 2026-04-15 %02d:%02d)" % [ramp_hour, ramp_minute])
	if not found:
		return
	var sky = _make_sky("standard", catalog)
	sky.state.set_custom_datetime(2026, 4, 15, ramp_hour, ramp_minute, 0.0, 120)
	var source := _source("evening")
	source.day_auto = true
	# Unsnapped ramp: small real-time deltas walk _visibility from 0
	# toward the automatic target at the frozen JD (no snap, no jump).
	# The first visible build lands at visibility ~0.006, as in the
	# reported bug (stars baked near/below the 0.004 alpha discard).
	for step in 90:
		sky.refresh(source, 0.01, false)
	var target_vis: float = float(sky._sky_vis.get("star_visibility", 0.0))
	check.call(target_vis > 0.25 and target_vis < 0.65 and absf(sky._visibility - target_vis) < 0.01,
		"Twilight ramp completes at the frozen JD (target %.2f, visibility %.2f)" % [target_vis, sky._visibility])
	var built_vis_first: float = sky._std_built_vis
	var rebuilds_before: int = sky.standard_rebuilds
	# Let the 250 ms throttle expire, then one more unsnapped frame at
	# the same JD (drift exactly 0): growth past the built level must
	# rebuild the mesh.
	sky._std_last_rebuild_msec = Time.get_ticks_msec() - 1000
	sky.refresh(source, 0.0, false)
	check.call(sky.standard_rebuilds > rebuilds_before or absf(sky._std_built_vis - sky._visibility) <= 0.04,
		"Twilight growth past the built visibility rebuilds the standard mesh at fixed JD (built %.3f -> %.3f, rebuilds %d)" % [built_vis_first, sky._std_built_vis, sky.standard_rebuilds])
	check.call(sky._std_has_surface and sky.mesh_instance.mesh != null and sky.mesh_instance.mesh.get_surface_count() == 1,
		"Finished twilight ramp leaves a non-empty standard star mesh")
	check.call(sky.visible and absf(sky._std_built_vis - sky._visibility) <= 0.04,
		"Standard twilight sky is visible at the ramped visibility (built %.3f vs live %.3f)" % [sky._std_built_vis, sky._visibility])
	# A magnitude-limit step alone (visibility and JD unchanged) must
	# also rebuild through the throttled movement path.
	var limit_rebuilds0: int = sky.standard_rebuilds
	var jd_now: float = sky.state.resolve_jd_utc()
	var basis_now := SkyMath.j2000_to_world_basis(jd_now, LAT, LON, true)
	var style_now: Dictionary = AstronomicalSky.STYLE_PARAMS["storybook"]
	sky._star_mag_limit = sky._std_built_mag_limit + 0.5
	sky._std_last_rebuild_msec = Time.get_ticks_msec() - 1000
	sky._refresh_standard(source, jd_now, basis_now, Vector3.ZERO, 225.0, style_now, false)
	check.call(sky.standard_rebuilds > limit_rebuilds0 and absf(sky._std_built_mag_limit - (sky._star_mag_limit)) < 1e-9,
		"Magnitude-limit step >= 0.35 rebuilds the standard mesh at fixed JD (limit %.2f)" % sky._std_built_mag_limit)
	_free_sky(sky)
	# Review 3 P2 regression: a LOW twilight target (Sun -1.1 deg,
	# star visibility ~0.037) never grows +0.04 past the first empty
	# build and never crosses 0.05, so vis_grew alone would leave the
	# standard mesh empty after the ramp completes. The empty-mesh
	# rebuild trigger (no surface and visibility >= 0.005, still
	# throttled) must rebuild it at the frozen JD instead. The scan
	# keys on the APPARENT altitude: that is the value the sky feeds
	# SkyVisibility (geometric -1.1 deg is still apparent ~-0.5 deg,
	# where the target is exactly 0 and there is nothing to rebuild).
	var low_hour := 20
	var low_minute := 0
	var low_found := false
	for minute_of_day in range(18 * 60, 23 * 60):
		var jd_probe := SkyMath.julian_date(2026, 4, 15, minute_of_day / 60, minute_of_day % 60, 0.0, 120)
		if float(SunMoon.sun_state(jd_probe, LAT, LON)["alt_apparent_deg"]) <= -1.1:
			low_hour = minute_of_day / 60
			low_minute = minute_of_day % 60
			low_found = true
			break
	check.call(low_found, "Low twilight instant found (Sun apparent -1.1 deg, 2026-04-15 %02d:%02d)" % [low_hour, low_minute])
	if not low_found:
		return
	var low_sky = _make_sky("standard", catalog)
	low_sky.state.set_custom_datetime(2026, 4, 15, low_hour, low_minute, 0.0, 120)
	var low_source := _source("evening")
	low_source.day_auto = true
	var low_rebuilds_start: int = low_sky.standard_rebuilds
	# Delta 0.005 s reproduces the reported first step (~0.00275
	# visibility, under the 0.004 per-star alpha discard).
	for step in 90:
		low_sky.refresh(low_source, 0.005, false)
	var low_target: float = float(low_sky._sky_vis.get("star_visibility", 0.0))
	check.call(low_target > 0.02 and low_target < 0.05 and absf(low_sky._visibility - low_target) < 0.01,
		"Low twilight ramp completes at the frozen JD (target %.3f, visibility %.3f)" % [low_target, low_sky._visibility])
	low_sky._std_last_rebuild_msec = Time.get_ticks_msec() - 1000
	low_sky.refresh(low_source, 0.0, false)
	check.call(low_sky._std_has_surface and low_sky.mesh_instance.mesh != null and low_sky.mesh_instance.mesh.get_surface_count() == 1,
		"Low twilight target rebuilds a non-empty standard star mesh (built %.3f vs live %.3f)" % [low_sky._std_built_vis, low_sky._visibility])
	check.call(low_sky.visible and low_sky.standard_rebuilds > low_rebuilds_start + 1,
		"Empty first build is rebuilt past the discard level at fixed JD (rebuilds %d)" % low_sky.standard_rebuilds)
	_free_sky(low_sky)
	# Review 4 P3 regression: rain at a FIXED JD with the Sun at
	# apparent -4 deg settles at star visibility ~0.013, where rain
	# attenuation keeps even the brightest star under the 0.004
	# per-star alpha discard, so the standard mesh legitimately stays
	# empty. The empty-mesh trigger must fire at most once for the
	# settled inputs (the catch-up build at the settled visibility),
	# never every 250 ms forever; the low clear-twilight checks above
	# prove the same trigger still rebuilds when the sky can show.
	var rain_hour := 20
	var rain_minute := 0
	var rain_found := false
	for minute_of_day in range(18 * 60, 23 * 60):
		var jd_probe := SkyMath.julian_date(2026, 4, 15, minute_of_day / 60, minute_of_day % 60, 0.0, 120)
		if float(SunMoon.sun_state(jd_probe, LAT, LON)["alt_apparent_deg"]) <= -4.0:
			rain_hour = minute_of_day / 60
			rain_minute = minute_of_day % 60
			rain_found = true
			break
	check.call(rain_found, "Rain twilight instant found (Sun apparent -4 deg, 2026-04-15 %02d:%02d)" % [rain_hour, rain_minute])
	if rain_found:
		var rain_sky = _make_sky("standard", catalog)
		rain_sky.state.set_custom_datetime(2026, 4, 15, rain_hour, rain_minute, 0.0, 120)
		var rain_source := _source("evening", "rain")
		rain_source.day_auto = true
		for step in 90:
			rain_sky.refresh(rain_source, 0.01, false)
		var rain_target: float = float(rain_sky._sky_vis.get("star_visibility", 0.0))
		check.call(rain_target > 0.005 and rain_target < 0.02 and absf(rain_sky._visibility - rain_target) < 0.001,
			"Rain ramp settles at the frozen JD (target %.4f, visibility %.4f)" % [rain_target, rain_sky._visibility])
		check.call(not rain_sky._std_has_surface,
			"Rain-attenuated mesh at Sun -4 deg stays legitimately empty (max star alpha under the 0.004 discard)")
		# One catch-up rebuild at the settled visibility is expected;
		# after that, identical settled inputs must rebuild nothing.
		rain_sky._std_last_rebuild_msec = Time.get_ticks_msec() - 1000
		rain_sky.refresh(rain_source, 0.0, false)
		var rain_rebuilds_settled: int = rain_sky.standard_rebuilds
		for step in 6:
			rain_sky._std_last_rebuild_msec = Time.get_ticks_msec() - 1000
			rain_sky.refresh(rain_source, 0.0, false)
		check.call(rain_sky.standard_rebuilds == rain_rebuilds_settled and absf(rain_sky._std_built_vis - rain_sky._visibility) < 0.001,
			"Settled rain inputs rebuild nothing at fixed JD (rebuilds %d, built %.4f vs live %.4f)" % [rain_sky.standard_rebuilds, rain_sky._std_built_vis, rain_sky._visibility])
		_free_sky(rain_sky)
