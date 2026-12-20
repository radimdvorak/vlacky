extends RefCounted
## Celestial Atlas Package 1 checks: static catalog, pure resolver,
## incremental observation finder, live PlanetLayer agreement and
## Main.go_to_sky_instant (including DST, after-midnight and undo).

const AstronomicalSky := preload("res://scripts/view3d/astronomical_sky.gd")
const CelestialCatalog := preload("res://scripts/astronomy/celestial_catalog.gd")
const CelestialResolver := preload("res://scripts/astronomy/celestial_resolver.gd")
const DayLight := preload("res://scripts/astronomy/day_light.gd")
const ObservationFinder := preload("res://scripts/astronomy/observation_finder.gd")
const PlanetLayer := preload("res://scripts/view3d/planet_layer.gd")
const Planets := preload("res://scripts/astronomy/planets.gd")
const SkyMath := preload("res://scripts/astronomy/sky_math.gd")
const SkyPicker := preload("res://scripts/astronomy/sky_picker.gd")
const SkyState := preload("res://scripts/astronomy/sky_state.gd")
const SkyTelescope := preload("res://scripts/view3d/sky_telescope.gd")
const SkyTime := preload("res://scripts/astronomy/sky_time.gd")
const SkyVisibility := preload("res://scripts/astronomy/sky_visibility.gd")
const StarCatalog := preload("res://scripts/astronomy/star_catalog.gd")
const SunMoon := preload("res://scripts/astronomy/sun_moon.gd")

const LAT := 49.0
const LON := 16.0
const EXPECTED_ORDER := [
	"sun",
	"planet:mercury", "planet:venus", "earth", "planet:mars",
	"planet:jupiter", "planet:saturn", "planet:uranus", "planet:neptune",
	"moon", "star:hr424", "cluster:m45",
]


static func run(check: Callable) -> void:
	var catalog := StarCatalog.new()
	check.call(catalog.load_catalog(), "StarCatalog loads for Celestial Atlas checks")
	_catalog_checks(check)
	_parity_checks(check)
	_resolver_checks(check, catalog)
	_finder_checks(check, catalog)
	_horizon_disc_checks(check, catalog)
	_disc_strength_grid_checks(check)
	_sun_core_checks(check)
	_live_brightness_cutoff_checks(check)
	_outer_planet_checks(check, catalog)
	_outer_gate_agreement_checks(check)
	_moon_occultation_parity_checks(check, catalog)


static func run_in_tree(runner, check: Callable) -> void:
	await _live_layer_agreement_checks(runner, check)
	_go_to_sky_instant_checks(runner, check)


static func _sentence_count(text: String) -> int:
	var trimmed := text.strip_edges()
	if trimmed.is_empty():
		return 0
	var count := 0
	for i in trimmed.length():
		var ch := trimmed[i]
		if ch == "." or ch == "!" or ch == "?":
			count += 1
	return count


static func _catalog_checks(check: Callable) -> void:
	var ids := CelestialCatalog.ids()
	check.call(ids == EXPECTED_ORDER, "Catalog ids match exact display order (got %s)" % str(ids))
	check.call(CelestialCatalog.ids_in("sun_moon") == ["sun", "moon"], "Catalog sun_moon category matches")
	check.call(CelestialCatalog.ids_in("planets").size() == 8, "Catalog planets category holds all 8 planets including Earth")
	check.call(CelestialCatalog.ids_in("stars") == ["star:hr424", "cluster:m45"], "Catalog stars category matches")
	check.call(SkyPicker.display_name("earth") == "Země", "SkyPicker has Czech name for Earth")
	check.call(SkyPicker.display_name("m45") == "Plejády", "SkyPicker has Czech name for Pleiades")
	var solar_orders: Array[int] = []
	for item in CelestialCatalog.entries():
		var entry: Dictionary = item
		var id := str(entry.get("id", ""))
		var name_text := CelestialCatalog.display_name(id)
		var fact := str(entry.get("fact_cs", ""))
		check.call(not name_text.is_empty(), "Catalog entry %s has non-empty Czech name" % id)
		check.call(not fact.is_empty() and _sentence_count(fact) <= 2,
			"Catalog entry %s fact_cs non-empty and <= 2 sentences (%s)" % [id, fact])
		var order := int(entry.get("solar_order", 0))
		if order > 0:
			solar_orders.append(order)
		if id == "sun":
			check.call(not str(entry.get("warning_cs", "")).is_empty(), "Sun has safety warning_cs")
			check.call(str(entry.get("telescope", "")) == "solar", "Sun telescope is the filtered solar path")
		else:
			check.call(str(entry.get("warning_cs", "")).is_empty(), "Non-Sun entry %s has empty warning_cs" % id)
		check.call(bool(entry.get("find", false)) == (id != "earth"), "Entry %s find flag matches spec" % id)
		match id:
			"moon":
				check.call(str(entry["telescope"]) == "field" and is_equal_approx(float(entry["telescope_field_deg"]), 1.5),
					"Moon telescope is field 1.5 deg")
			"star:hr424":
				check.call(str(entry["telescope"]) == "field" and is_equal_approx(float(entry["telescope_field_deg"]), 1.5),
					"Polaris telescope is field 1.5 deg")
			"cluster:m45":
				check.call(str(entry["telescope"]) == "field" and is_equal_approx(float(entry["telescope_field_deg"]), 3.0),
					"Pleiades telescope is field 3.0 deg")
			"planet:uranus", "planet:neptune":
				check.call(str(entry["telescope"]) == "detail" and is_equal_approx(float(entry["telescope_field_deg"]), 0.8),
					"%s telescope is detail at the 0.8 deg planet field (outer planets observable)" % id)
			"earth":
				check.call(str(entry["telescope"]) == "none" and str(entry["marker"]) == "none",
					"Earth has no telescope and no marker")
			"sun":
				check.call(is_equal_approx(float(entry["telescope_field_deg"]), 1.5),
					"Sun telescope_field_deg is the filtered-view field 1.5")
			_:
				check.call(str(entry["telescope"]) == "detail", "Bright planet %s telescope is detail" % id)
				check.call(is_equal_approx(float(entry["telescope_field_deg"]), 0.8),
					"Bright planet %s telescope_field_deg is the 0.8 deg planet field (got %.2f)" % [id, float(entry["telescope_field_deg"])])
	check.call(solar_orders == [1, 2, 3, 4, 5, 6, 7, 8], "Solar orders are exactly 1..8 (got %s)" % str(solar_orders))
	check.call(CelestialCatalog.entry("unknown:id").is_empty(), "Unknown catalog id returns empty dict")
	check.call(CelestialCatalog.display_name("unknown:id") == "", "Unknown catalog id display_name returns empty string")
	# Immutability check.
	var copy_entries := CelestialCatalog.entries()
	copy_entries[0]["fact_cs"] = "MUTATED"
	copy_entries.clear()
	check.call(CelestialCatalog.entries().size() == EXPECTED_ORDER.size(), "Mutating entries() array does not affect catalog")
	check.call(str(CelestialCatalog.entry("sun")["fact_cs"]) == "Naše nejbližší hvězda.",
		"Mutating returned entry dict does not affect catalog")
	var copy_ids := CelestialCatalog.ids()
	copy_ids.clear()
	check.call(CelestialCatalog.ids().size() == EXPECTED_ORDER.size(), "Mutating ids() does not affect catalog")
	var copy_cat := CelestialCatalog.ids_in("planets")
	copy_cat.clear()
	check.call(CelestialCatalog.ids_in("planets").size() == 8, "Mutating ids_in() does not affect catalog")
	# M45 single source of truth constants.
	check.call(is_equal_approx(CelestialCatalog.M45_RA_J2000_DEG, 56.85)
		and is_equal_approx(CelestialCatalog.M45_DEC_J2000_DEG, 24.117),
		"M45 J2000 centre constants live in CelestialCatalog")


static func _parity_checks(check: Callable) -> void:
	check.call(CelestialResolver.TELESCOPE_SUN_BLOCK_DEG == SkyTelescope.SUN_BLOCK_DEG,
		"Resolver SUN_BLOCK_DEG matches SkyTelescope")
	check.call(CelestialResolver.TELESCOPE_SUN_BLOCK_ALT_DEG == SkyTelescope.SUN_BLOCK_ALT_DEG,
		"Resolver SUN_BLOCK_ALT_DEG matches SkyTelescope")
	# One definition only: SkyVisibility holds the telescope reach;
	# resolver and telescope read it from there (no mirrored copies).
	check.call(is_equal_approx(SkyVisibility.TELESCOPE_MAG_LIMIT, 8.0)
		and is_equal_approx(SkyVisibility.TELESCOPE_MAG_GAIN, 2.0),
		"Telescope magnitude reach defined once in SkyVisibility")
	check.call(SkyTelescope.OUTER_BODIES == SkyVisibility.OUTER_PLANET_BODIES,
		"Telescope outer-body list is the shared SkyVisibility list")
	check.call(CelestialResolver.SUN_REAL_RADIUS_RAD == AstronomicalSky.SUN_REAL_RADIUS_RAD
		and CelestialResolver.MOON_REAL_RADIUS_RAD == AstronomicalSky.MOON_REAL_RADIUS_RAD,
		"Resolver disc semidiameters match AstronomicalSky")
	for k in ["A", "B", "C"]:
		check.call(is_equal_approx(float(CelestialResolver.MOON_STYLE_SCALE[k]), float(AstronomicalSky.MOON_STYLE_SCALE[k])),
			"Resolver Moon scale %s matches AstronomicalSky" % k)
	# Drawn Sun = drawn Moon (user decision): the resolver
	# context carries one shared drawn radius for both bodies,
	# every style, at noon and near the horizon - while real
	# planet visibility keeps the true Sun size (glare gate).
	for k in ["A", "B", "C"]:
		for jd_ctx in [SkyMath.julian_date(2026, 8, 12, 10, 0, 0.0, 0), SkyMath.julian_date(2026, 8, 12, 17, 45, 0.0, 0)]:
			var styled_ctx := CelestialResolver.context_at(jd_ctx, LAT, LON, "clear", "day", true, "storybook", null, [], k, 1.0)
			check.call(is_equal_approx(float(styled_ctx["sun_radius_rad"]), float(styled_ctx["moon_radius_rad"]))
				and is_equal_approx(float(styled_ctx["sun_radius_rad"]), CelestialResolver.drawn_body_radius_rad(k, 1.0)),
				"Resolver drawn Sun radius equals drawn Moon radius (style %s, jd %.2f)" % [k, jd_ctx])
	var gate_p := {"astronomical": true, "planets_enabled": true, "planet_size_scale": 1.0,
		"sun_radius_rad": CelestialResolver.drawn_body_radius_rad("C", 1.0),
		"moon_radius_rad": 0.001, "moon_alt_vis": -20.0, "moon_k": 0.0}
	var gate_vis := {"planet_visibility": 1.0, "planet_mag_limit": 6.0}
	var near_gate: Dictionary = CelestialResolver._eval_planet_layer(-1.0, 20.0, 2.0, 90.0, gate_vis, gate_p)
	var far_gate: Dictionary = CelestialResolver._eval_planet_layer(-1.0, 20.0, 4.0, 90.0, gate_vis, gate_p)
	check.call(not bool(near_gate.get("drawn", true)) and bool(far_gate.get("drawn", false)),
		"Planet glare gate uses the true Sun size, not the drawn disc (2 deg hidden, 4 deg shown)")
	for preset in ["subtle", "storybook", "vivid"]:
		check.call(is_equal_approx(float(CelestialResolver.STYLE_PLANET_SIZE[preset]), float(AstronomicalSky.STYLE_PARAMS[preset]["size"])),
			"Resolver planet size scale %s matches AstronomicalSky" % preset)
	check.call(PlanetLayer.ALPHA_EPSILON == SkyVisibility.PLANET_ALPHA_EPSILON
		and PlanetLayer.MAX_DELTA_RAD == SkyVisibility.PLANET_MAX_DRIFT_RAD,
		"PlanetLayer gate constants alias SkyVisibility")
	# Delegating functions match SkyVisibility bit-for-bit.
	check.call(is_equal_approx(PlanetLayer.mag_limit_fade(2.0, 2.2), SkyVisibility.mag_limit_fade(2.0, 2.2)),
		"PlanetLayer.mag_limit_fade delegates to SkyVisibility")
	check.call(is_equal_approx(
		PlanetLayer.object_alpha(-2.0, 30.0, 60.0, 90.0, 0.8, 5.0, -10.0, 0.5),
		SkyVisibility.object_alpha(-2.0, 30.0, 60.0, 90.0, 0.8, 5.0, -10.0, 0.5)),
		"PlanetLayer.object_alpha delegates to SkyVisibility")


static func _by_id(states: Array) -> Dictionary:
	var out := {}
	for entry in states:
		var d: Dictionary = entry
		out[str(d["id"])] = d
	return out


static func _resolver_checks(check: Callable, catalog: StarCatalog) -> void:
	# Directions match SunMoon, Planets, StarCatalog within 0.01 deg across 4 seasons.
	var season_jds := [
		SkyMath.julian_date(2026, 1, 15, 22, 0, 0.0, 60),
		SkyMath.julian_date(2026, 4, 15, 23, 0, 0.0, 120),
		SkyMath.julian_date(2026, 7, 15, 23, 30, 0.0, 120),
		SkyMath.julian_date(2026, 10, 15, 21, 0, 0.0, 120),
	]
	var polaris_idx := catalog.find_by_hr(CelestialCatalog.POLARIS_HR_ID)
	var m45_j2000 := SkyMath.j2000_unit_vector(
		deg_to_rad(CelestialCatalog.M45_RA_J2000_DEG),
		deg_to_rad(CelestialCatalog.M45_DEC_J2000_DEG))
	var max_dir_err_deg := 0.0
	for jd in season_jds:
		var ctx := CelestialResolver.context_at(jd, LAT, LON, "clear", "night", true, "storybook", catalog)
		var states := CelestialResolver.resolve_all(ctx)
		check.call(states.size() == EXPECTED_ORDER.size(), "resolve_all keeps all 12 entries including below-horizon")
		var map := _by_id(states)
		var sun := SunMoon.sun_state(jd, LAT, LON)
		var moon := SunMoon.moon_state(jd, LAT, LON)
		var basis := SkyMath.j2000_to_world_basis(jd, LAT, LON, true)
		var expected_polaris: Vector3 = (basis * catalog.vectors[polaris_idx]).normalized()
		var expected_m45: Vector3 = (basis * m45_j2000).normalized()
		max_dir_err_deg = maxf(max_dir_err_deg, rad_to_deg((map["sun"]["dir"] as Vector3).angle_to((sun["dir"] as Vector3).normalized())))
		max_dir_err_deg = maxf(max_dir_err_deg, rad_to_deg((map["moon"]["dir"] as Vector3).angle_to((moon["dir"] as Vector3).normalized())))
		max_dir_err_deg = maxf(max_dir_err_deg, rad_to_deg((map["star:hr424"]["dir"] as Vector3).angle_to(expected_polaris)))
		max_dir_err_deg = maxf(max_dir_err_deg, rad_to_deg((map["cluster:m45"]["dir"] as Vector3).angle_to(expected_m45)))
		for p in Planets.all_planets(jd, LAT, LON, true):
			var pid := "planet:" + str(p["body_key"])
			var err := rad_to_deg((map[pid]["dir"] as Vector3).angle_to((p["dir"] as Vector3).normalized()))
			max_dir_err_deg = maxf(max_dir_err_deg, err)
			if float(p["alt_deg"]) <= 0.0:
				check.call(str(map[pid]["status"]) == "below", "Below-horizon %s stays in output as below" % pid)
			if str(p["body_key"]) in ["uranus", "neptune"]:
				check.call(str(map[pid]["status"]) != "visible", "%s is never visible to the naked eye" % pid)
				if bool(map[pid]["telescope_ok"]):
					check.call(str(map[pid]["status"]) == "telescope_only", "%s telescope_ok only as telescope_only" % pid)
				if float(p["alt_deg"]) > 0.0:
					check.call(str(map[pid]["status"]) in ["telescope_only", "faint"],
						"Above-horizon %s is telescope_only or faint (got %s)" % [pid, str(map[pid]["status"])])
		check.call(str(map["earth"]["status"]) == "home" and not bool(map["earth"]["telescope_ok"]), "Earth is home and not telescope_ok")
		check.call(bool(map["sun"]["telescope_ok"]) == (float(map["sun"]["alt_deg"]) > 0.0), "Sun telescope_ok only above the horizon (filtered path)")
	check.call(max_dir_err_deg <= 0.01, "Resolver directions match sources within 0.01 deg (max %.5f deg)" % max_dir_err_deg)

	# Sun visible on clear day, faint with weather_faint under rain/snow/fog; telescope_ok offers only the filtered path.
	var jd_day := SkyMath.julian_date(2026, 7, 15, 13, 0, 0.0, 120)
	var day_clear := _by_id(CelestialResolver.resolve_all(
		CelestialResolver.context_at(jd_day, LAT, LON, "clear", "day", true, "storybook", catalog)))
	check.call(str(day_clear["sun"]["status"]) == "visible" and not bool(day_clear["sun"]["weather_faint"]),
		"Clear daytime Sun is visible without weather_faint")
	check.call(bool(day_clear["sun"]["telescope_ok"]), "Clear daytime Sun offers the filtered telescope path")
	for w in ["snow", "rain", "fog"]:
		var day_w := _by_id(CelestialResolver.resolve_all(
			CelestialResolver.context_at(jd_day, LAT, LON, w, "day", true, "storybook", catalog)))
		check.call(str(day_w["sun"]["status"]) == "faint" and bool(day_w["sun"]["weather_faint"]),
			"Daytime Sun under %s is faint with weather_faint = true" % w)
		check.call(not bool(day_w["sun"]["telescope_ok"]),
			"Sun under %s does not offer the filtered path (shared weather rule)" % w)
	# The shared rule itself (SkyVisibility.sun_view_ok): the one
	# gate behind both the atlas button above and the telescope's
	# enter/end check, at the resolver's SUN_VISIBLE_MIN.
	check.call(is_equal_approx(float(CelestialResolver.SUN_VISIBLE_MIN), float(SkyVisibility.SUN_VIEW_MIN)),
		"Resolver SUN_VISIBLE_MIN is the shared SUN_VIEW_MIN")
	check.call(SkyVisibility.sun_view_ok(30.0, "clear") and SkyVisibility.sun_view_ok(0.5, "clear"),
		"Shared solar rule allows a clear Sun above the horizon (high and low)")
	for w2 in ["snow", "rain", "fog"]:
		check.call(not SkyVisibility.sun_view_ok(30.0, w2),
			"Shared solar rule hides the Sun under %s" % w2)
	check.call(not SkyVisibility.sun_view_ok(-1.0, "clear") and not SkyVisibility.sun_view_ok(0.0, "clear"),
		"Shared solar rule hides the Sun at/below the horizon")

	# Daylight Moon allowed: pick 2026-07-07 09:00 CEST (near last quarter, high in morning sky).
	var jd_day_moon := SkyMath.julian_date(2026, 7, 7, 9, 0, 0.0, 120)
	var day_moon_state := SunMoon.moon_state(jd_day_moon, LAT, LON)
	if float(day_moon_state["alt_deg"]) > 10.0 and float(day_moon_state["k"]) > 0.2:
		var dm_clear := _by_id(CelestialResolver.resolve_all(
			CelestialResolver.context_at(jd_day_moon, LAT, LON, "clear", "day", true, "storybook", catalog)))
		check.call(str(dm_clear["moon"]["status"]) == "visible", "Clear daylight Moon is visible (alt %.1f, k %.2f)" % [float(day_moon_state["alt_deg"]), float(day_moon_state["k"])])
		var dm_fog := _by_id(CelestialResolver.resolve_all(
			CelestialResolver.context_at(jd_day_moon, LAT, LON, "fog", "day", true, "storybook", catalog)))
		check.call(str(dm_fog["moon"]["status"]) == "faint" and bool(dm_fog["moon"]["weather_faint"]),
			"Foggy daylight Moon is faint with weather_faint = true")
	else:
		check.call(false, "Daylight Moon fixture sanity failed (alt %.1f, k %.2f)" % [float(day_moon_state["alt_deg"]), float(day_moon_state["k"])])

	# Winter night: Pleiades visible in dark sky, faint in manual evening; Polaris visible in both.
	var jd_win := SkyMath.julian_date(2026, 1, 15, 22, 0, 0.0, 60)
	var win_night := _by_id(CelestialResolver.resolve_all(
		CelestialResolver.context_at(jd_win, LAT, LON, "clear", "night", false, "storybook", catalog)))
	var win_even := _by_id(CelestialResolver.resolve_all(
		CelestialResolver.context_at(jd_win, LAT, LON, "clear", "evening", false, "storybook", catalog)))
	var win_fog := _by_id(CelestialResolver.resolve_all(
		CelestialResolver.context_at(jd_win, LAT, LON, "fog", "night", false, "storybook", catalog)))
	check.call(str(win_night["cluster:m45"]["status"]) == "visible",
		"Pleiades visible on clear winter night (alt %.1f, vis %.2f)" % [float(win_night["cluster:m45"]["alt_deg"]), float(win_night["cluster:m45"]["visibility"])])
	check.call(str(win_even["cluster:m45"]["status"]) == "faint" and not bool(win_even["cluster:m45"]["weather_faint"]),
		"Pleiades faint in clear manual evening (not weather)")
	check.call(str(win_fog["cluster:m45"]["status"]) == "faint" and bool(win_fog["cluster:m45"]["weather_faint"]),
		"Pleiades faint with weather_faint in fog at night")
	check.call(str(win_night["star:hr424"]["status"]) == "visible" and str(win_even["star:hr424"]["status"]) == "visible",
		"Polaris visible on clear night and clear manual evening (even vis %.2f)" % float(win_even["star:hr424"]["visibility"]))
	check.call(str(win_fog["star:hr424"]["status"]) == "faint" and bool(win_fog["star:hr424"]["weather_faint"]),
		"Polaris faint with weather_faint in fog at night")

	# Cached planet batch rotation matches fresh evaluation within 0.01 deg.
	var batch := Planets.all_planets(jd_win, LAT, LON, true)
	var jd_win_plus := jd_win + 30.0 / 86400.0
	var fresh := _by_id(CelestialResolver.resolve_all(
		CelestialResolver.context_at(jd_win_plus, LAT, LON, "clear", "night", false, "storybook", catalog)))
	var cached := _by_id(CelestialResolver.resolve_all(
		CelestialResolver.context_at(jd_win_plus, LAT, LON, "clear", "night", false, "storybook", catalog, batch)))
	var max_batch_err := 0.0
	for k in Planets.ALL_PLANETS:
		var id := "planet:" + k
		max_batch_err = maxf(max_batch_err, rad_to_deg((fresh[id]["dir"] as Vector3).angle_to(cached[id]["dir"] as Vector3)))
	check.call(max_batch_err <= 0.01, "Cached planet batch matches fresh within 0.01 deg (max %.5f deg)" % max_batch_err)

	# Telescope Sun block: Moon within 8 deg of Sun has telescope_ok = false.
	var near_sun_dir := (SkyMath.horizontal_to_world_dir(deg_to_rad(30.0), deg_to_rad(180.0))).normalized()
	var near_moon_dir := (SkyMath.horizontal_to_world_dir(deg_to_rad(34.0), deg_to_rad(180.0))).normalized()
	var blocked_ctx := CelestialResolver.context_live({
		"jd_utc": jd_day, "lat_deg": LAT, "lon_deg": LON, "weather": "clear",
		"day_phase": "day", "automatic": true, "style_preset": "storybook",
		"sun_dir": near_sun_dir, "moon_dir": near_moon_dir,
		"sun_alt_deg": 30.0, "moon_alt_deg": 34.0, "moon_k": 0.5,
		"has_basis": true, "star_basis": SkyMath.j2000_to_world_basis(jd_day, LAT, LON, true),
		"catalog": catalog, "astronomical": true,
	}, batch)
	var blocked_moon := CelestialResolver.resolve_one("moon", blocked_ctx)
	check.call(not bool(blocked_moon["telescope_ok"]), "Moon within 8 deg of Sun has telescope_ok = false")

	# Planets disabled: a planet visible in the same context reads faint
	# (never visible, never telescope_ok) because the layer draws nothing.
	var visible_planet := ""
	for pid in ["planet:jupiter", "planet:venus", "planet:mars", "planet:saturn", "planet:mercury"]:
		if str(win_night[pid]["status"]) == "visible":
			visible_planet = pid
			break
	check.call(not visible_planet.is_empty(), "Planets-off fixture: a planet is visible on the winter night")
	if not visible_planet.is_empty():
		var off_ctx := CelestialResolver.context_at(jd_win, LAT, LON, "clear", "night", false, "storybook", catalog, batch, "C", 1.0, false)
		var off_state := CelestialResolver.resolve_one(visible_planet, off_ctx)
		check.call(str(off_state.get("status", "")) == "faint" and not bool(off_state.get("telescope_ok", true)),
			"%s reads faint (not visible/telescope) with planets_enabled = false (got %s)" % [visible_planet, str(off_state.get("status", ""))])


static func _finder_checks(check: Callable, catalog: StarCatalog) -> void:
	var finder := ObservationFinder.new()
	var jd_ref := SkyMath.julian_date(2026, 1, 15, 12, 0, 0.0, 60)
	var win_ref := SunMoon.civil_day_window_jd(2026, 1, 15, 60, true)
	# Unsearchable IDs return done immediately with {}.
	for bad_id in ["earth", "sun", "unknown:x"]:
		finder.start(bad_id, jd_ref, float(win_ref["end_jd_utc"]), LAT, LON, "storybook", {"catalog": catalog})
		check.call(finder.step(2000) and finder.result().is_empty(), "Finder returns empty immediately for %s" % bad_id)

	# Polaris: always same evening/night (date_offset_days == 0).
	finder.start("star:hr424", jd_ref, float(win_ref["end_jd_utc"]), LAT, LON, "storybook", {"catalog": catalog})
	var polaris_res := _run_finder_all(finder)
	check.call(not polaris_res.is_empty() and int(polaris_res["date_offset_days"]) == 0
		and str(polaris_res["phase"]) in ["evening", "night"],
		"Finder finds Polaris on day 0 (got %s)" % str(polaris_res))

	# Planet visible tonight: Jupiter in Jan 2026 (near opposition Jan 10, 2026).
	finder.start("planet:jupiter", jd_ref, float(win_ref["end_jd_utc"]), LAT, LON, "storybook", {"catalog": catalog})
	var jup_res := _run_finder_all(finder)
	check.call(not jup_res.is_empty() and int(jup_res["date_offset_days"]) == 0
		and str(jup_res["phase"]) != "day",
		"Finder finds Jupiter tonight (got %s)" % str(jup_res))
	_verify_finder_candidate(check, "planet:jupiter", jup_res, catalog)

	# Hidden by real sky settings: no good time may be offered for an
	# object the game would not draw at the candidate instant.
	finder.start("planet:jupiter", jd_ref, float(win_ref["end_jd_utc"]), LAT, LON, "storybook",
		{"catalog": catalog, "planets_enabled": false})
	var jup_off_res := _run_finder_all(finder)
	check.call(jup_off_res.is_empty(),
		"Finder offers no Jupiter time with planets_enabled = false (got %s)" % str(jup_off_res))
	finder.start("planet:jupiter", jd_ref, float(win_ref["end_jd_utc"]), LAT, LON, "storybook",
		{"catalog": catalog, "astronomical": false})
	var jup_classic_res := _run_finder_all(finder)
	check.call(jup_classic_res.is_empty(),
		"Finder offers no Jupiter time in the classic sky (astronomical = false) (got %s)" % str(jup_classic_res))
	finder.start("star:hr424", jd_ref, float(win_ref["end_jd_utc"]), LAT, LON, "storybook",
		{"catalog": catalog, "astronomical": false})
	var polaris_classic_res := _run_finder_all(finder)
	check.call(polaris_classic_res.is_empty(),
		"Finder offers no Polaris time in the classic sky (astronomical = false) (got %s)" % str(polaris_classic_res))
	finder.start("planet:jupiter", jd_ref, float(win_ref["end_jd_utc"]), LAT, LON, "storybook",
		{"catalog": catalog, "planets_enabled": true, "astronomical": true})
	check.call(not _run_finder_all(finder).is_empty(),
		"Finder still finds Jupiter with planets enabled in the astronomical sky")

	# Outer planets: searchable now; a good instant is one where the
	# telescope shows them (telescope_only). Jan 2026: Uranus (Taurus)
	# and Neptune (Pisces) are both up in the evening.
	for outer_id in ["planet:uranus", "planet:neptune"]:
		finder.start(outer_id, jd_ref, float(win_ref["end_jd_utc"]), LAT, LON, "storybook", {"catalog": catalog})
		var outer_res := _run_finder_all(finder)
		check.call(not outer_res.is_empty() and int(outer_res["date_offset_days"]) == 0,
			"Finder finds %s tonight (got %s)" % [outer_id, str(outer_res)])
		_verify_finder_candidate(check, outer_id, outer_res, catalog)
	# Current night does not work: start at Uranus conjunction
	# (2026-06-14) at noon -- known answer: the finder searches
	# forward to 2026-06-18 (date_offset_days == 4), never day 0.
	var jd_uconj := SkyMath.julian_date(2026, 6, 14, 12, 0, 0.0, 120)
	var win_uconj := SunMoon.civil_day_window_jd(2026, 6, 14, 120, true)
	finder.start("planet:uranus", jd_uconj, float(win_uconj["end_jd_utc"]), LAT, LON, "storybook", {"catalog": catalog})
	var uconj_res := _run_finder_all(finder)
	check.call(not uconj_res.is_empty() and int(uconj_res["date_offset_days"]) == 4,
		"Uranus at conjunction is found exactly 4 days later (2026-06-18) (got %s)" % str(uconj_res))
	if not uconj_res.is_empty():
		var uconj_f := SkyMath.calendar_from_julian_date(float(uconj_res["jd"]) + 120.0 / 1440.0)
		check.call(int(uconj_f["year"]) == 2026 and int(uconj_f["month"]) == 6 and int(uconj_f["day"]) == 18,
			"Uranus conjunction result lands on 2026-06-18 (got %s)" % str(uconj_res))
		_verify_finder_candidate(check, "planet:uranus", uconj_res, catalog)
	# Neptune just before its post-conjunction window opens: known
	# answer 2027-06-02 (offset 2 from 2027-05-31 noon).
	var jd_nopen := SkyMath.julian_date(2027, 5, 31, 12, 0, 0.0, 120)
	var win_nopen := SunMoon.civil_day_window_jd(2027, 5, 31, 120, true)
	finder.start("planet:neptune", jd_nopen, float(win_nopen["end_jd_utc"]), LAT, LON, "storybook", {"catalog": catalog})
	var nopen_res := _run_finder_all(finder)
	check.call(not nopen_res.is_empty() and int(nopen_res["date_offset_days"]) == 2,
		"Neptune on 2027-05-31 is found exactly 2 days later (2027-06-02) (got %s)" % str(nopen_res))
	if not nopen_res.is_empty():
		var nopen_f := SkyMath.calendar_from_julian_date(float(nopen_res["jd"]) + 120.0 / 1440.0)
		check.call(int(nopen_f["year"]) == 2027 and int(nopen_f["month"]) == 6 and int(nopen_f["day"]) == 2,
			"Neptune result lands on 2027-06-02 (got %s)" % str(nopen_res))
		_verify_finder_candidate(check, "planet:neptune", nopen_res, catalog)
	# Neptune inside its long conjunction gap (2027-03-07 .. 2027-06-01,
	# 87 days): known answer -- nothing within the 60-day window.
	var jd_ngap := SkyMath.julian_date(2027, 3, 7, 12, 0, 0.0, 60)
	var win_ngap := SunMoon.civil_day_window_jd(2027, 3, 7, 60, true)
	finder.start("planet:neptune", jd_ngap, float(win_ngap["end_jd_utc"]), LAT, LON, "storybook", {"catalog": catalog})
	var ngap_res := _run_finder_all(finder)
	check.call(ngap_res.is_empty(),
		"Neptune in the 2027 conjunction gap finds nothing within 60 days (got %s)" % str(ngap_res))
	finder.start("planet:neptune", jd_ref, float(win_ref["end_jd_utc"]), LAT, LON, "storybook",
		{"catalog": catalog, "planets_enabled": false})
	check.call(_run_finder_all(finder).is_empty(),
		"Finder offers no Neptune time with planets_enabled = false")

	# Planet only before dawn: find a date when Venus is a morning star (west of Sun by >20 deg).
	# In early 2025 Venus is evening; in May 2025 Venus is a bright morning star.
	var jd_morning_test := SkyMath.julian_date(2025, 5, 15, 12, 0, 0.0, 120)
	var win_morning := SunMoon.civil_day_window_jd(2025, 5, 15, 120, true)
	finder.start("planet:venus", jd_morning_test, float(win_morning["end_jd_utc"]), LAT, LON, "storybook", {"catalog": catalog})
	var venus_dawn := _run_finder_all(finder)
	check.call(not venus_dawn.is_empty() and str(venus_dawn["phase"]) == "morning",
		"Finder finds morning-star Venus before dawn (got %s)" % str(venus_dawn))
	_verify_finder_candidate(check, "planet:venus", venus_dawn, catalog)

	# Planet unobservable near conjunction: Saturn on 2026-03-25 (conjunction Mar 25, 2026).
	var jd_conj := SkyMath.julian_date(2026, 3, 25, 12, 0, 0.0, 60)
	var win_conj := SunMoon.civil_day_window_jd(2026, 3, 25, 60, true)
	finder.start("planet:saturn", jd_conj, float(win_conj["end_jd_utc"]), LAT, LON, "storybook", {"catalog": catalog})
	var sat_res := _run_finder_all(finder)
	check.call(finder.evaluations() <= ObservationFinder.MAX_EVALUATIONS,
		"Finder stays within MAX_EVALUATIONS for Saturn conjunction (%d)" % finder.evaluations())
	check.call(not sat_res.is_empty() and int(sat_res["date_offset_days"]) == 35,
		"Saturn near conjunction is found exactly 35 days later (2026-04-29) (got %s)" % str(sat_res))
	if not sat_res.is_empty():
		_verify_finder_candidate(check, "planet:saturn", sat_res, catalog)

	# Pleiades in May: not in the first days (Sun is near Taurus).
	var jd_may := SkyMath.julian_date(2026, 5, 1, 12, 0, 0.0, 120)
	var win_may := SunMoon.civil_day_window_jd(2026, 5, 1, 120, true)
	finder.start("cluster:m45", jd_may, float(win_may["end_jd_utc"]), LAT, LON, "storybook", {"catalog": catalog})
	var m45_res := _run_finder_all(finder)
	check.call(m45_res.is_empty() or int(m45_res["date_offset_days"]) > 14,
		"Pleiades in May not found in first two weeks (got %s)" % str(m45_res))

	# Budgeted stepping (2000 usec) gives identical result to unbounded run; measure longest step.
	finder.start("planet:saturn", jd_conj, float(win_conj["end_jd_utc"]), LAT, LON, "storybook", {"catalog": catalog})
	var longest_step_usec := 0
	var steps := 0
	while true:
		var t0 := Time.get_ticks_usec()
		var done := finder.step(2000)
		var dt := Time.get_ticks_usec() - t0
		if dt > longest_step_usec:
			longest_step_usec = dt
		steps += 1
		if done:
			break
		if steps > 10000:
			break
	check.call(finder.is_done(), "Budgeted finder completes cleanly (%d steps)" % steps)
	check.call(finder.result() == sat_res,
		"Budgeted finder matches unbounded run exactly (budgeted=%s unbounded=%s)" % [str(finder.result()), str(sat_res)])
	print("[CelestialAtlas Perf] Finder (Saturn conjunction, 2000 usec budget): steps=%d evals=%d longest_step=%d usec" % [
		steps, finder.evaluations(), longest_step_usec])


static func _horizon_disc_checks(check: Callable, catalog: StarCatalog) -> void:
	# One fade rule for renderer and atlas: the shared SkyVisibility
	# disc fades are the exact curves AstronomicalSky draws with, and
	# the resolver calls a disc "below" only once its fade has sunk to
	# the shared hidden threshold (the renderer's visibility gate).
	check.call(is_equal_approx(SkyVisibility.sun_disc_fade(-2.0), 0.0)
		and is_equal_approx(SkyVisibility.sun_disc_fade(-0.2), 1.0),
		"Shared Sun disc fade spans -2.0..-0.2 deg exactly as the renderer draws it")
	check.call(is_equal_approx(SkyVisibility.moon_disc_fade(-1.5), 0.0)
		and is_equal_approx(SkyVisibility.moon_disc_fade(6.0), 1.0),
		"Shared Moon disc fade spans -1.5..6.0 deg exactly as the renderer draws it")
	var jd := SkyMath.julian_date(2026, 1, 15, 22, 0, 0.0, 60)
	var basis := SkyMath.j2000_to_world_basis(jd, LAT, LON, true)
	var sun_cases := [
		[-0.1, "visible"], [-1.0, "faint"], [-1.9, "below"], [-2.5, "below"], [2.0, "visible"],
	]
	for scase in sun_cases:
		var salt := float(scase[0])
		var sdir := SkyMath.horizontal_to_world_dir(deg_to_rad(salt), deg_to_rad(180.0))
		var sctx := CelestialResolver.context_live({
			"jd_utc": jd, "lat_deg": LAT, "lon_deg": LON, "weather": "clear",
			"day_phase": "night", "automatic": false, "style_preset": "storybook",
			"sun_dir": sdir, "moon_dir": SkyMath.horizontal_to_world_dir(deg_to_rad(30.0), deg_to_rad(90.0)),
			"sun_alt_deg": salt, "moon_alt_deg": 30.0, "moon_k": 0.5,
			"has_basis": true, "star_basis": basis, "catalog": catalog, "astronomical": true,
		})
		var sst := CelestialResolver.resolve_one("sun", sctx)
		check.call(str(sst.get("status", "")) == str(scase[1]),
			"Sun at alt %.1f deg (fade %.3f) reads %s in the atlas (got %s)" % [
				salt, SkyVisibility.sun_disc_fade(salt), str(scase[1]), str(sst.get("status", ""))])
	var moon_cases := [
		[-0.5, "faint"], [-1.4, "below"], [10.0, "visible"],
	]
	for mcase in moon_cases:
		var malt := float(mcase[0])
		var mdir := SkyMath.horizontal_to_world_dir(deg_to_rad(malt), deg_to_rad(90.0))
		var mctx := CelestialResolver.context_live({
			"jd_utc": jd, "lat_deg": LAT, "lon_deg": LON, "weather": "clear",
			"day_phase": "night", "automatic": false, "style_preset": "storybook",
			"sun_dir": SkyMath.horizontal_to_world_dir(deg_to_rad(-30.0), deg_to_rad(180.0)), "moon_dir": mdir,
			"sun_alt_deg": -30.0, "moon_alt_deg": malt, "moon_k": 0.5,
			"has_basis": true, "star_basis": basis, "catalog": catalog, "astronomical": true,
		})
		var mst := CelestialResolver.resolve_one("moon", mctx)
		check.call(str(mst.get("status", "")) == str(mcase[1]),
			"Moon at alt %.1f deg (fade %.3f) reads %s in the atlas (got %s)" % [
				malt, SkyVisibility.moon_disc_fade(malt), str(mcase[1]), str(mst.get("status", ""))])
		if malt <= 0.0:
			check.call(not bool(mst.get("telescope_ok", true)),
				"Moon at alt %.1f deg has telescope_ok = false (only above the horizon)" % malt)


## The shared disc-strength functions must reproduce the renderer's
## old inline formulas exactly over a full grid (no rendered pixel
## may change), and the resolver must call a fog-hidden disc below
## the horizon `below` while an above-horizon hidden disc stays
## `faint` with the cloud.
static func _disc_strength_grid_checks(check: Callable) -> void:
	var body_att := {"clear": 1.0, "rain": 0.12, "snow": 0.25, "fog": 0.05}
	var mismatch := 0.0
	for alt_i in 25:
		var alt := -3.0 + float(alt_i) * 0.5
		for weather in ["clear", "rain", "snow", "fog"]:
			var wf := clampf(0.10 + 0.90 * float(body_att[weather]), 0.0, 1.0)
			for b_i in 5:
				var bright := float(b_i) * 0.25
				var old_moon := smoothstep(-1.5, 6.0, alt) * wf * clampf(1.25 - bright * 0.9, 0.35, 1.0)
				mismatch = maxf(mismatch, absf(old_moon - SkyVisibility.moon_disc_strength(alt, weather, bright)))
				var old_sun := smoothstep(-2.0, -0.2, alt) * wf * clampf(1.05 - bright * 0.35, 0.6, 1.0)
				mismatch = maxf(mismatch, absf(old_sun - SkyVisibility.sun_disc_strength(alt, weather, bright)))
	check.call(mismatch < 1e-9,
		"Shared disc strengths match the old renderer formulas over the grid (max mismatch %.6f)" % mismatch)
	var jd := SkyMath.julian_date(2026, 1, 15, 22, 0, 0.0, 60)
	var basis := SkyMath.j2000_to_world_basis(jd, LAT, LON, true)
	var fog_cases := [
		["moon", -0.5, "below"], ["moon", 3.0, "faint"], ["sun", -0.1, "faint"], ["sun", -1.9, "below"],
	]
	for fcase in fog_cases:
		var fid := str(fcase[0])
		var falt := float(fcase[1])
		var fdir := SkyMath.horizontal_to_world_dir(deg_to_rad(falt), deg_to_rad(120.0))
		var far_dir := SkyMath.horizontal_to_world_dir(deg_to_rad(35.0), deg_to_rad(250.0))
		var fctx := CelestialResolver.context_live({
			"jd_utc": jd, "lat_deg": LAT, "lon_deg": LON, "weather": "fog",
			"day_phase": "night", "automatic": false, "style_preset": "storybook",
			"sun_dir": fdir if fid == "sun" else far_dir, "moon_dir": fdir if fid == "moon" else far_dir,
			"sun_alt_deg": falt if fid == "sun" else 35.0, "moon_alt_deg": falt if fid == "moon" else 35.0,
			"moon_k": 0.5, "has_basis": true, "star_basis": basis, "catalog": null, "astronomical": true,
		})
		var fst := CelestialResolver.resolve_one(fid, fctx)
		check.call(str(fst.get("status", "")) == str(fcase[2]),
			"Fog %s at alt %.1f deg reads %s (got %s)" % [fid, falt, str(fcase[2]), str(fst.get("status", ""))])


## Sun core (lemon-green fix): the drawn core is opaque in
## clear daylight (no sky showing through) and golden
## (red > green > blue after clamping) in BOTH the shader
## constants and the fallback texture; fog/rain still
## attenuate and the horizon fade still applies. The glow
## and the resolver keep the softer sun_disc_strength.
static func _sun_core_checks(check: Callable) -> void:
	check.call(is_equal_approx(SkyVisibility.sun_core_strength(45.0, "clear"), 1.0),
		"Clear-day Sun core strength is 1 (opaque)")
	check.call(SkyVisibility.sun_core_strength(45.0, "fog") < 0.3
		and SkyVisibility.sun_core_strength(45.0, "rain") < 0.3
		and SkyVisibility.sun_core_strength(-1.0, "clear") < SkyVisibility.sun_core_strength(10.0, "clear"),
		"Fog/rain attenuate the Sun core and the horizon fade applies")
	check.call(is_equal_approx(SkyVisibility.sun_disc_strength(45.0, "clear", 1.0),
		SkyVisibility.sun_core_strength(45.0, "clear") * clampf(1.05 - 0.35, 0.6, 1.0)),
		"Glow strength keeps the daylight dimming on top of the core strength")
	# Shader constants: both mix ends clamp to red > green > blue
	# with no channel above 1 (a clipped green read lemon-green).
	var shader_text := FileAccess.get_file_as_string("res://scripts/view3d/sun_disc.gdshader")
	var core_line := ""
	for line in shader_text.split("\n"):
		if "core_color" in line and "vec3" in line:
			core_line = line
			break
	var nums: Array = []
	var token := ""
	for ch in core_line.replace("vec3", "") + " ":
		if (ch >= "0" and ch <= "9") or ch == ".":
			token += ch
		elif token != "":
			nums.append(float(token))
			token = ""
	var shader_ok := nums.size() >= 6
	if shader_ok:
		for base in [0, 3]:
			var r := clampf(float(nums[base]), 0.0, 1.0)
			var g := clampf(float(nums[base + 1]), 0.0, 1.0)
			var b := clampf(float(nums[base + 2]), 0.0, 1.0)
			if not (float(nums[base]) <= 1.0 and float(nums[base + 1]) <= 1.0 and float(nums[base + 2]) <= 1.0 and r > g and g > b):
				shader_ok = false
	check.call(shader_ok, "Shader Sun core colours are golden (red>green>blue, no clipped channel): %s" % core_line.strip_edges())
	# Fallback texture centre pixel: same golden family.
	var fb_sky = AstronomicalSky.new()
	var fb_img: Image = fb_sky._build_fallback_sun_image()
	var fb_px: Color = fb_img.get_pixel(fb_img.get_width() / 2, fb_img.get_height() / 2)
	fb_sky.free()
	check.call(fb_px.r > fb_px.g and fb_px.g > fb_px.b and fb_px.a > 0.99,
		"Fallback Sun texture centre is opaque golden (r %.2f g %.2f b %.2f a %.2f)" % [fb_px.r, fb_px.g, fb_px.b, fb_px.a])


## Live cutoff (review item 3): near the 0.015 threshold the resolver's
## own automatic-brightness estimate and the renderer's live value can
## land on opposite sides. The live atlas snapshot carries the
## renderer's brightness, and the status must follow the disc the
## renderer actually draws. Cases are built so the estimate alone
## would flip every one of them.
static func _live_brightness_cutoff_checks(check: Callable) -> void:
	var jd := SkyMath.julian_date(2026, 1, 15, 22, 0, 0.0, 60)
	var basis := SkyMath.j2000_to_world_basis(jd, LAT, LON, true)
	# [id, alt_deg, live brightness, automatic, day_phase, sun_alt_deg]
	var cases := [
		["moon", -0.05, 1.0, true, "night", -30.0],
		["moon", -0.05, 0.0, false, "day", -30.0],
		["sun", -1.68, 1.0, true, "night", -1.68],
		["sun", -1.68, 0.0, true, "night", -1.68],
	]
	for ccase in cases:
		var cid := str(ccase[0])
		var calt := float(ccase[1])
		var cbright := float(ccase[2])
		var cdir := SkyMath.horizontal_to_world_dir(deg_to_rad(calt), deg_to_rad(120.0))
		var far_dir := SkyMath.horizontal_to_world_dir(deg_to_rad(35.0), deg_to_rad(250.0))
		var csun_alt := float(ccase[5])
		var sun_dir_c := cdir if cid == "sun" else SkyMath.horizontal_to_world_dir(deg_to_rad(csun_alt), deg_to_rad(250.0))
		var moon_dir_c := cdir if cid == "moon" else far_dir
		var cctx := CelestialResolver.context_live({
			"jd_utc": jd, "lat_deg": LAT, "lon_deg": LON, "weather": "rain",
			"day_phase": str(ccase[4]), "automatic": bool(ccase[3]), "style_preset": "storybook",
			"sun_dir": sun_dir_c, "moon_dir": moon_dir_c,
			"sun_alt_deg": csun_alt, "moon_alt_deg": calt if cid == "moon" else 35.0,
			"moon_k": 0.5, "body_brightness": cbright,
			"has_basis": true, "star_basis": basis, "catalog": null, "astronomical": true,
		})
		var drawn := (SkyVisibility.moon_disc_strength(calt, "rain", cbright) if cid == "moon" \
			else SkyVisibility.sun_disc_strength(calt, "rain", cbright)) > SkyVisibility.DISC_HIDDEN_FADE
		var expected := "faint" if drawn else "below"
		var cst := CelestialResolver.resolve_one(cid, cctx)
		check.call(str(cst.get("status", "")) == expected,
			"Live cutoff: %s at alt %.2f rain with renderer brightness %.1f reads %s like the drawn disc (got %s)" % [cid, calt, cbright, expected, str(cst.get("status", ""))])


## Outer-planet resolver states under the shared telescope rule:
## dark night shows both as telescope_only (telescope_ok), while
## twilight, clouds, a full Moon on top, the Sun cone, planets off,
## classic sky and below-horizon each read faint/below as specified.
static func _outer_planet_checks(check: Callable, catalog: StarCatalog) -> void:
	var jd0 := SkyMath.julian_date(2026, 1, 1, 0, 0, 0.0, 0)
	var dark_jd := {}
	var twilight_jd := NAN
	var below_jd := {}
	var jd_scan := jd0
	while jd_scan < jd0 + 365.0:
		var sctx := CelestialResolver.context_at(jd_scan, LAT, LON, "clear", "night", false, "storybook", catalog)
		var sun_alt_scan := float(sctx.get("sun_alt_deg", -90.0))
		for obody in ["uranus", "neptune"]:
			var ost: Dictionary = CelestialResolver.resolve_one("planet:" + obody, sctx)
			if ost.is_empty():
				continue
			if not dark_jd.has(obody) and float(ost.get("alt_deg", -90.0)) > 20.0 \
					and str(ost.get("status", "")) == "telescope_only":
				dark_jd[obody] = jd_scan
			if not below_jd.has(obody) and float(ost.get("alt_deg", 0.0)) < -5.0:
				below_jd[obody] = jd_scan
		if not is_finite(twilight_jd) and sun_alt_scan > -1.0 and sun_alt_scan < 3.0:
			var ust: Dictionary = CelestialResolver.resolve_one("planet:uranus", sctx)
			if float(ust.get("alt_deg", -90.0)) > 15.0:
				twilight_jd = jd_scan
		if dark_jd.size() == 2 and is_finite(twilight_jd) and below_jd.size() == 2:
			break
		jd_scan += 0.05
	check.call(dark_jd.size() == 2 and is_finite(twilight_jd) and below_jd.size() == 2,
		"Outer fixture scan found dark/twilight/below instants")
	if dark_jd.size() < 2:
		return
	for obody in ["uranus", "neptune"]:
		var oid: String = "planet:" + obody
		var odark_jd := float(dark_jd[obody])
		var ctx_dark := CelestialResolver.context_at(odark_jd, LAT, LON, "clear", "night", false, "storybook", catalog)
		var st_dark: Dictionary = CelestialResolver.resolve_one(oid, ctx_dark)
		check.call(str(st_dark.get("status", "")) == "telescope_only" and bool(st_dark.get("telescope_ok", false))
			and not bool(st_dark.get("weather_faint", true)),
			"%s dark clear night: telescope_only + telescope_ok (got %s)" % [oid, str(st_dark.get("status", ""))])
		# Clouds: same instant in rain reads faint with the cloud badge.
		var ctx_rain := ctx_dark.duplicate()
		ctx_rain["weather"] = "rain"
		ctx_rain["sky_vis"] = SkyVisibility.evaluate(float(ctx_dark["sun_alt_deg"]),
			float(ctx_dark["moon_alt_deg"]), float(ctx_dark["moon_k"]), "rain", "night", false, "storybook")
		var st_rain: Dictionary = CelestialResolver.resolve_one(oid, ctx_rain)
		check.call(str(st_rain.get("status", "")) == "faint" and bool(st_rain.get("weather_faint", false))
			and not bool(st_rain.get("telescope_ok", true)),
			"%s rain: faint with weather badge (got %s wf=%s)" % [oid, str(st_rain.get("status", "")), str(st_rain.get("weather_faint", "?"))])
		# Planets off / classic sky: faint, never telescope_ok.
		var ctx_off := ctx_dark.duplicate()
		ctx_off["planets_enabled"] = false
		var st_off: Dictionary = CelestialResolver.resolve_one(oid, ctx_off)
		check.call(str(st_off.get("status", "")) == "faint" and not bool(st_off.get("telescope_ok", true))
			and not bool(st_off.get("weather_faint", true)),
			"%s planets off: faint without weather badge" % oid)
		var ctx_classic := ctx_dark.duplicate()
		ctx_classic["astronomical"] = false
		var st_classic: Dictionary = CelestialResolver.resolve_one(oid, ctx_classic)
		check.call(str(st_classic.get("status", "")) == "faint" and not bool(st_classic.get("telescope_ok", true)),
			"%s classic sky: faint, no telescope" % oid)
		# Sun cone and Moon on top: faint without the weather badge.
		var pdir: Vector3 = st_dark["dir"]
		var ctx_sun := ctx_dark.duplicate()
		ctx_sun["sun_dir"] = pdir
		ctx_sun["sun_alt_deg"] = float(st_dark["alt_deg"])
		var st_sun: Dictionary = CelestialResolver.resolve_one(oid, ctx_sun)
		check.call(str(st_sun.get("status", "")) == "faint" and not bool(st_sun.get("weather_faint", true)),
			"%s inside the Sun cone: faint (got %s)" % [oid, str(st_sun.get("status", ""))])
		var ctx_moon := ctx_dark.duplicate()
		ctx_moon["moon_dir"] = pdir
		ctx_moon["moon_alt_deg"] = float(st_dark["alt_deg"])
		var st_moon: Dictionary = CelestialResolver.resolve_one(oid, ctx_moon)
		check.call(str(st_moon.get("status", "")) == "faint" and not bool(st_moon.get("weather_faint", true)),
			"%s behind the Moon disc: faint (got %s)" % [oid, str(st_moon.get("status", ""))])
	# Twilight: the telescope limit no longer reaches Uranus.
	if is_finite(twilight_jd):
		var ctx_twi := CelestialResolver.context_at(twilight_jd, LAT, LON, "clear", "evening", true, "storybook", catalog)
		var st_twi := CelestialResolver.resolve_one("planet:uranus", ctx_twi)
		check.call(str(st_twi.get("status", "")) == "faint" and not bool(st_twi.get("telescope_ok", true)),
			"Uranus in twilight: faint (telescope limit too low, got %s)" % str(st_twi.get("status", "")))
	# Below the horizon (per body: the scan instants differ).
	for obody in ["uranus", "neptune"]:
		if not below_jd.has(obody):
			continue
		var ctx_below := CelestialResolver.context_at(float(below_jd[obody]), LAT, LON, "clear", "night", false, "storybook", catalog)
		var st_below := CelestialResolver.resolve_one("planet:" + obody, ctx_below)
		check.call(str(st_below.get("status", "")) == "below",
			"%s below horizon reads below (got %s)" % [obody, str(st_below.get("status", ""))])


class _FakeOuterSky:
	extends RefCounted
	var moon_dir := Vector3(0, 0, 1)
	var sun_dir := Vector3(0, 0, 1)
	var _star_mag_limit := 6.0
	var _sky_vis := {"planet_visibility": 0.5}
	var renderer_kind := "shader"
	var _size_scale := 1.0

	func moon_angular_radius_rad() -> float:
		# Decorative Storybook radius (real x 4.375 ≈ 1.14 deg): the
		# shared outer rule must ignore it (physical occultation
		# radius lives inside SkyVisibility).
		return 0.00454 * 4.375

	func atlas_context() -> Dictionary:
		return {"planet_size_scale": _size_scale}


class _FakeOuterState:
	extends RefCounted
	var planets_enabled := true

	func is_astronomical() -> bool:
		return true


## Resolver and telescope must judge the shared outer-planet rule
## identically over a grid near the horizon gate: every style preset
## (its live planet size scale), altitudes just below/above the
## gate for that scale, and star limits straddling the magnitude
## reach. The telescope formerly passed size_scale 1.0 here, so the
## subtle/vivid rows disagreed with the resolver near the horizon.
static func _outer_gate_agreement_checks(check: Callable) -> void:
	var fake_explorer := Node.new()
	var tel = SkyTelescope.new(fake_explorer)
	var fake_sky := _FakeOuterSky.new()
	var fake_state := _FakeOuterState.new()
	var vmag := 7.9
	for preset in ["subtle", "storybook", "vivid"]:
		var scale := float(CelestialResolver.STYLE_PLANET_SIZE[preset])
		var gate_deg := rad_to_deg(asin(clampf(sqrt(2.0) * SkyVisibility.planet_size_rad(vmag, scale), 0.0, 1.0)) + SkyVisibility.PLANET_MAX_DRIFT_RAD)
		for alt_deg in [gate_deg - 0.04, gate_deg + 0.04]:
			var alt_rad := deg_to_rad(alt_deg)
			var dir := Vector3(0.0, sin(alt_rad), -cos(alt_rad))
			for star_limit in [5.85, 5.95, 6.5]:
				var sky_vis := {"star_mag_limit": star_limit, "planet_visibility": 0.5}
				var p := {
					"moon_unit": Vector3(0, 0, 1), "moon_radius_rad": 0.00454,
					"astronomical": true, "planets_enabled": true,
					"sun_unit": Vector3(0, 0, 1), "planet_size_scale": scale,
				}
				var resolver_result := CelestialResolver._outer_shown(p, dir, alt_deg, vmag, sky_vis)
				tel._date_basis = Basis.IDENTITY
				tel._eph_planets = {"neptune": {"vmag": vmag, "eq_dir_date": dir}}
				fake_sky._star_mag_limit = star_limit
				fake_sky._size_scale = scale
				var telescope_result: bool = tel._outer_shown("neptune", fake_sky, fake_state)
				var tag := "%s alt=%.3f (gate %.3f) star_limit=%.2f" % [preset, alt_deg, gate_deg, star_limit]
				check.call(telescope_result == resolver_result,
					"Outer gate agreement resolver vs telescope: %s (resolver %s, telescope %s)" % [tag, resolver_result, telescope_result])
				var expected: bool = alt_deg > gate_deg and vmag <= minf(SkyVisibility.TELESCOPE_MAG_LIMIT, star_limit + SkyVisibility.TELESCOPE_MAG_GAIN)
				check.call(resolver_result == expected,
					"Outer gate outcome as expected: %s (got %s)" % [tag, resolver_result])
	tel.free()
	fake_explorer.free()


## Moon proximity parity at the Storybook (decorative, ~1.14 deg)
## Moon: resolver, finder and telescope must all judge outer-planet
## eligibility by the one physical occultation radius inside the
## shared rule (~0.26 deg), never by their caller's Moon radius.
## Separations are synthetic (the Moon unit rotated from Neptune's
## real direction at a real telescope-shown fixture instant): real
## night Moon-Neptune encounters this close do not occur in
## 2026-2028 (min ~3.2 deg), and where they occur later the full
## Moon's wash blocks the magnitude limit regardless of separation.
## Shown iff separation > physical radius.
static func _moon_occultation_parity_checks(check: Callable, catalog: StarCatalog) -> void:
	check.call(is_equal_approx(SkyVisibility.MOON_OCCULTATION_RADIUS_RAD, CelestialResolver.MOON_REAL_RADIUS_RAD),
		"Occultation radius is the real Moon semidiameter")
	var jd := SkyMath.julian_date(2026, 10, 15, 23, 0, 0.0, 120)
	var sun := SunMoon.sun_state(jd, LAT, LON)
	var nep: Dictionary = Planets.planet_state("neptune", jd, LAT, LON, sun)
	var dir: Vector3 = nep["dir"]
	var axis := dir.cross(Vector3.UP).normalized()
	var batch := Planets.all_planets(jd, LAT, LON, true)
	var sun_ahead := SunMoon.sun_state(jd + 240.0 / 86400.0, LAT, LON)
	var phase := DayLight.derive_phase(float(sun["alt_deg"]), float(sun_ahead["alt_deg"]) >= float(sun["alt_deg"]))
	var base_ctx := CelestialResolver.context_at(jd, LAT, LON, "clear", phase, true, "storybook", catalog, batch, "C")
	check.call(not nep.is_empty() and ObservationFinder.acceptable_state(CelestialResolver.resolve_one("planet:neptune", base_ctx)),
		"Neptune parity fixture instant is telescope-shown with the real Moon far away")
	var fake_explorer := Node.new()
	var tel = SkyTelescope.new(fake_explorer)
	var fake_state := _FakeOuterState.new()
	for case_v in [[0.2, false], [0.4, true], [0.6, true], [1.0, true], [1.3, true]]:
		var sep_target := float(case_v[0])
		var expected := bool(case_v[1])
		var moon_unit := dir.rotated(axis, deg_to_rad(sep_target))
		# Resolver caller (its prepared snapshot carries the
		# decorative Storybook radius; _outer_shown must ignore it).
		var p := {
			"moon_unit": moon_unit, "moon_radius_rad": CelestialResolver.MOON_REAL_RADIUS_RAD * 4.375,
			"astronomical": true, "planets_enabled": true,
			"sun_unit": sun["dir"], "planet_size_scale": 1.0,
		}
		var shown_r := CelestialResolver._outer_shown(p, dir, float(nep["alt_deg"]), float(nep["vmag"]), base_ctx["sky_vis"])
		# Finder caller: a context_at context built the finder way
		# (moon style C, decorative radius inside), Moon moved to the
		# synthetic separation, resolved through resolve_one.
		var ctx_f: Dictionary = base_ctx.duplicate()
		ctx_f["moon_dir"] = moon_unit
		ctx_f["moon_unit"] = moon_unit
		var shown_f := ObservationFinder.acceptable_state(CelestialResolver.resolve_one("planet:neptune", ctx_f))
		# Telescope caller (fake sky reports the decorative radius).
		var fake_sky := _FakeOuterSky.new()
		fake_sky.moon_dir = moon_unit
		fake_sky.sun_dir = sun["dir"]
		fake_sky._star_mag_limit = float((base_ctx["sky_vis"] as Dictionary)["star_mag_limit"])
		fake_sky._sky_vis = base_ctx["sky_vis"]
		fake_sky._size_scale = 1.0
		tel._date_basis = SkyMath.celestial_to_world_basis(SkyMath.lst_rad(jd, LON), deg_to_rad(LAT))
		tel._eph_planets = {"neptune": nep}
		var shown_t: bool = tel._outer_shown("neptune", fake_sky, fake_state)
		check.call(shown_r == expected and shown_f == expected and shown_t == expected,
			"Moon occultation parity at sep %.1f deg: resolver %s finder-context %s telescope %s (want %s)" % [sep_target, shown_r, shown_f, shown_t, expected])
	tel.free()
	fake_explorer.free()


static func _run_finder_all(finder: ObservationFinder) -> Dictionary:
	finder.step(0)
	return finder.result()


static func _finder_acceptable(state: Dictionary) -> bool:
	return ObservationFinder.acceptable_state(state)


static func _verify_finder_candidate(check: Callable, id: String, res: Dictionary, catalog: StarCatalog) -> void:
	if res.is_empty():
		return
	var jd := float(res["jd"])
	var phase := str(res["phase"])
	var auto_s := CelestialResolver.resolve_one(id, CelestialResolver.context_at(jd, LAT, LON, "clear", phase, true, "storybook", catalog))
	var man_s := CelestialResolver.resolve_one(id, CelestialResolver.context_at(jd, LAT, LON, "clear", phase, false, "storybook", catalog))
	check.call(_finder_acceptable(auto_s) and _finder_acceptable(man_s),
		"Finder candidate %s is acceptable under both auto and manual %s (auto=%s man=%s)" % [id, phase, str(auto_s["status"]), str(man_s["status"])])


static func _live_layer_agreement_checks(runner, check: Callable) -> void:
	var sky := AstronomicalSky.new()
	sky.state = SkyState.new()
	sky.state.sky_mode = "astronomical"
	sky.state.latitude_deg = LAT
	sky.state.longitude_deg = LON
	sky.state.time_mode = "custom"
	sky.state.time.custom_offset_explicit = true
	sky.state.planets_enabled = true
	sky.set_renderer_kind("standard")
	runner.root.add_child(sky)
	var src = preload("res://scripts/world_state.gd").new()
	var test_cases := [
		[2026, 1, 15, 22, 0, 60, "night", false],
		[2026, 1, 15, 17, 0, 60, "evening", false],
		[2026, 4, 15, 23, 0, 120, "night", true],
		[2026, 7, 15, 13, 0, 120, "day", false],
		[2026, 7, 15, 21, 30, 120, "evening", true],
		[2026, 10, 15, 5, 30, 120, "morning", true],
	]
	var mismatches := 0
	var checks_run := 0
	for tc in test_cases:
		sky.state.set_custom_datetime(tc[0], tc[1], tc[2], tc[3], tc[4], 0.0, tc[5])
		src.day_phase = tc[6]
		src.day_auto = tc[7]
		for w in ["clear", "rain", "snow", "fog"]:
			src.weather = w
			sky.snap_to(src)
			var snap: Dictionary = sky.atlas_context()
			# Verify accessor returns a non-mutating copy of sky_vis.
			var sv: Dictionary = snap["sky_vis"]
			if not sv.is_empty():
				sv["planet_visibility"] = -99.0
			var drawn_ids := {}
			if sky.planet_layer != null:
				for p in sky.planet_layer.live_planets():
					drawn_ids[str(p["id"])] = true
			var snap_clean: Dictionary = sky.atlas_context()
			var ctx := CelestialResolver.context_live(snap_clean)
			for s in CelestialResolver.resolve_all(ctx):
				var sid := str(s["id"])
				if not sid.begins_with("planet:"):
					continue
				if str(s["status"]) == "visible" and not drawn_ids.has(sid):
					mismatches += 1
				# Uranus/Neptune are telescope_ok without ever being drawn
				# in the naked-eye layer (by design, shared rule).
				if bool(s["telescope_ok"]) and not drawn_ids.has(sid) and sid not in ["planet:uranus", "planet:neptune"]:
					mismatches += 1
			checks_run += 1
	check.call(mismatches == 0 and checks_run == test_cases.size() * 4,
		"Live PlanetLayer agrees with CelestialResolver across %d cases (mismatches=%d)" % [checks_run, mismatches])

	# PC timing: live resolve of all 12 objects with cached batch vs fresh batch.
	sky.state.set_custom_datetime(2026, 1, 15, 22, 0, 0.0, 60)
	src.day_phase = "night"
	src.day_auto = false
	src.weather = "clear"
	sky.snap_to(src)
	var live_snap := sky.atlas_context()
	var cached_batch := Planets.all_planets(float(live_snap["jd_utc"]), LAT, LON, true)
	var iters := 200
	var t0 := Time.get_ticks_usec()
	for _i in iters:
		var c := CelestialResolver.context_live(live_snap, cached_batch)
		CelestialResolver.resolve_all(c)
	var cached_us := float(Time.get_ticks_usec() - t0) / float(iters)
	t0 = Time.get_ticks_usec()
	for _i in iters:
		var c := CelestialResolver.context_live(live_snap)
		CelestialResolver.resolve_all(c)
	var fresh_us := float(Time.get_ticks_usec() - t0) / float(iters)
	print("[CelestialAtlas Perf] Live resolve_all (12 objs, avg of %d): cached_batch=%.1f usec, fresh_batch=%.1f usec" % [
		iters, cached_us, fresh_us])

	sky.queue_free()
	await runner.process_frame


static func _go_to_sky_instant_checks(runner, check: Callable) -> void:
	var w = runner._world
	var state = w.sky_state
	var time = state.time
	# Save original test harness state to restore at end.
	var prev_persist: bool = w.persistence_enabled
	var prev_history: bool = w.record_object_history
	var prev_paused: bool = w.simulation_paused
	var prev_mode: String = state.time_mode
	var prev_offset: int = time.date_offset_days
	var prev_season: String = w._season
	var prev_season_auto: bool = w._season_auto
	var prev_day_auto: bool = w._day_auto
	var prev_day_phase: String = w._day_phase
	var prev_day_progress: float = w._day_progress
	var prev_now: Callable = time.real_now_provider
	var prev_off: Callable = time.real_offset_provider
	var prev_zone: Callable = time.system_zone_provider
	var prev_custom := [state.custom_year, state.custom_month, state.custom_day,
		state.custom_hour, state.custom_minute, state.custom_second,
		state.utc_offset_minutes, time.custom_offset_explicit]

	w.persistence_enabled = false
	w.record_object_history = true
	w.simulation_paused = false
	# Inject deterministic EU central zone and "today" = 2026-03-20 12:00 CET.
	time.system_zone_provider = func() -> Dictionary: return {"bias": 60, "name": "Europe/Prague"}
	time.real_offset_provider = func(unix_sec: float) -> int:
		return SkyTime.eu_dst_offset_minutes_at_jd(SkyMath.julian_date_from_unix(unix_sec))
	time.real_now_provider = func() -> float: return SkyMath.unix_from_calendar(2026, 3, 20, 11, 0, 0.0, 0)
	state.latitude_deg = LAT
	state.longitude_deg = LON
	state.utc_offset_minutes = 60

	# Validation refusals.
	var jd_night := SkyMath.julian_date(2026, 3, 20, 22, 0, 0.0, 60)
	var jd_day := SkyMath.julian_date(2026, 3, 20, 12, 0, 0.0, 60)
	check.call(not w.go_to_sky_instant(NAN), "go_to_sky_instant refuses NAN")
	check.call(not w.go_to_sky_instant(INF), "go_to_sky_instant refuses INF")
	check.call(not w.go_to_sky_instant(SkyMath.julian_date(1850, 1, 1, 0, 0, 0.0, 0)),
		"go_to_sky_instant refuses year < 1900")
	check.call(not w.go_to_sky_instant(SkyMath.julian_date(2150, 1, 1, 0, 0, 0.0, 0)),
		"go_to_sky_instant refuses year > 2100")
	check.call(not w.go_to_sky_instant(SkyMath.julian_date(2040, 1, 1, 0, 0, 0.0, 60)),
		"go_to_sky_instant refuses offset > 3660 days")
	check.call(not w.go_to_sky_instant(jd_day), "go_to_sky_instant refuses phase day")
	w.simulation_paused = true
	check.call(not w.go_to_sky_instant(jd_night), "go_to_sky_instant refuses paused simulation")
	w.simulation_paused = false

	# Helper cases: (label, setup_mode, setup_auto, target_jd, expected_phase)
	var targets := [
		["evening today", "real", true, SkyMath.julian_date(2026, 3, 20, 19, 0, 0.0, 60), "evening"],
		["night after midnight", "game", true, SkyMath.julian_date(2026, 3, 21, 0, 30, 0.0, 60), "night"],
		["morning next day", "game", false, SkyMath.julian_date(2026, 3, 21, 5, 30, 0.0, 60), "morning"],
		["spring DST before jump (01:30 CET)", "custom", true, SkyMath.julian_date(2026, 3, 29, 0, 30, 0.0, 0), "night"],
		["spring DST after jump (03:30 CEST)", "custom", false, SkyMath.julian_date(2026, 3, 29, 1, 30, 0.0, 0), "night"],
		["autumn DST before jump (02:30 CEST)", "real", true, SkyMath.julian_date(2026, 10, 25, 0, 30, 0.0, 0), "night"],
		["autumn DST after jump (02:30 CET)", "game", false, SkyMath.julian_date(2026, 10, 25, 1, 30, 0.0, 0), "night"],
	]
	for tc in targets:
		var label: String = tc[0]
		var setup_mode: String = tc[1]
		var setup_auto: bool = tc[2]
		var target_jd: float = tc[3]
		var expected_phase: String = tc[4]
		# Set up source state cleanly.
		if setup_mode == "real":
			w.activate_real_now(false)
		elif setup_mode == "custom":
			state.set_custom_datetime(2026, 7, 15, 22, 30, 0.0, 120)
			w._day_auto = setup_auto
			w.world_state.set_day_phase("night")
			time.reset_cycle_floor(w._season, w._season_auto, w._season_progress_for_sky())
			w._day_events_key = ""
			w._apply_environment()
		else:
			w._set_season("spring")
			w._day_auto = setup_auto
			w.world_state.set_day_phase("evening")
			time.reset_cycle_floor(w._season, w._season_auto, w._season_progress_for_sky())
			w._day_events_key = ""
			w._apply_environment()
		var mode_before: String = state.time_mode
		var offset_before: int = time.date_offset_days
		var date_before: Array = w.sky_displayed_date()
		var phase_before: String = w._day_phase
		var auto_before: bool = w._day_auto
		var jd_before: float = state.resolve_jd_utc(w._season, w._season_auto, w._season_progress_for_sky())
		var hist_before: int = w._history.size()
		# Start a scrub preview to verify go_to_sky_instant ends it.
		w.set_sky_date_offset(7, true)

		var ok: bool = w.go_to_sky_instant(target_jd)
		check.call(ok, "go_to_sky_instant succeeds for %s" % label)
		check.call(not w.is_sky_date_preview_active(), "go_to_sky_instant ends preview for %s" % label)
		check.call(state.time_mode == "real_date_game_time" and not w._day_auto,
			"go_to_sky_instant sets hybrid manual mode for %s" % label)
		check.call(w._day_phase == expected_phase,
			"go_to_sky_instant derives phase %s for %s (got %s)" % [expected_phase, label, w._day_phase])
		var jd_after: float = state.resolve_jd_utc(w._season, w._season_auto, w._season_progress_for_sky())
		var err_sec := absf(jd_after - target_jd) * 86400.0
		check.call(err_sec <= 2.0,
			"go_to_sky_instant lands within 2 s for %s (err=%.3f s)" % [label, err_sec])
		check.call(w._history.size() == hist_before + 1,
			"go_to_sky_instant pushes exactly one undo step for %s" % label)

		w._undo_last_track()
		var jd_undone: float = state.resolve_jd_utc(w._season, w._season_auto, w._season_progress_for_sky())
		var undo_err_sec := absf(jd_undone - jd_before) * 86400.0
		check.call(state.time_mode == mode_before and time.date_offset_days == offset_before
			and w.sky_displayed_date() == date_before and w._day_phase == phase_before
			and w._day_auto == auto_before and undo_err_sec <= 2.0,
			"Undo after %s restores mode/offset/date/phase/auto/instant (err=%.3f s)" % [label, undo_err_sec])

	# Restore original world state.
	time.real_now_provider = prev_now
	time.real_offset_provider = prev_off
	time.system_zone_provider = prev_zone
	state.time_mode = prev_mode
	time.date_offset_days = prev_offset
	state.custom_year = prev_custom[0]
	state.custom_month = prev_custom[1]
	state.custom_day = prev_custom[2]
	state.custom_hour = prev_custom[3]
	state.custom_minute = prev_custom[4]
	state.custom_second = prev_custom[5]
	state.utc_offset_minutes = prev_custom[6]
	time.custom_offset_explicit = prev_custom[7]
	w._season = prev_season
	w._season_auto = prev_season_auto
	w._day_auto = prev_day_auto
	w.world_state.set_day_phase(prev_day_phase)
	w._day_progress = prev_day_progress
	time.reset_cycle_floor(w._season, w._season_auto, w._season_progress_for_sky())
	w._day_events_key = ""
	w._apply_environment()
	w.simulation_paused = prev_paused
	w.record_object_history = prev_history
	w.persistence_enabled = prev_persist
