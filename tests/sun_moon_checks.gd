extends RefCounted
## Sun/Moon model checks (Etapa II-A): positions, lunar phase geometry and
## civil-day events against independent NASA JPL Horizons references in
## tools/astronomy/sun_moon_references.json (fetched by
## tools/astronomy/fetch_sun_moon_references.py; DE441 observer tables at
## virtual places, never used at runtime). Angular tolerances are true
## separations on the sphere, not raw azimuth differences: Sun <= 0.05 deg,
## Moon topocentric <= 0.1 deg, illuminated fraction <= 0.005, chi <= 2 deg;
## event times Sun <= 2 min, Moon <= 3 min.

const SunMoon := preload("res://scripts/astronomy/sun_moon.gd")
const SkyMath := preload("res://scripts/astronomy/sky_math.gd")

const SUN_TOL_DEG := 0.05
const MOON_TOL_DEG := 0.1
const K_TOL := 0.005
const CHI_TOL_DEG := 2.0
const SUN_EVENT_TOL_MIN := 2.0
const MOON_EVENT_TOL_MIN := 3.0


static func run(check: Callable) -> void:
	_delta_t_checks(check)
	_refraction_checks(check)
	var references := _load_references(check)
	if not references.is_empty():
		_position_checks(check, references["positions"])
		_event_checks(check, references["events"])
		_season_shape_checks(check, references["positions"])
	_geometry_checks(check, references)
	_civil_day_checks(check)
	_summary_and_tangent_checks(check)


static func _load_references(check: Callable) -> Dictionary:
	var file := FileAccess.open("res://tools/astronomy/sun_moon_references.json", FileAccess.READ)
	check.call(file != null, "Sun/Moon Horizons references file is present")
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	check.call(parsed is Dictionary and not (parsed as Dictionary).is_empty(), "Sun/Moon references JSON parses")
	return parsed if parsed is Dictionary else {}


static func _angle_diff_deg(a: float, b: float) -> float:
	return absf(fposmod(a - b + 180.0, 360.0) - 180.0)


static func _phase_diff(a: float, b: float) -> float:
	var direct := absf(a - b)
	return minf(direct, 1.0 - direct)


static func _unit_from_ra_dec_deg(ra_deg: float, dec_deg: float) -> Vector3:
	return SkyMath.j2000_unit_vector(deg_to_rad(ra_deg), deg_to_rad(dec_deg))


static func _reference_world_dir(body: Dictionary, jd_utc: float, lat_deg: float, lon_deg: float) -> Vector3:
	if body["az_deg"] != null and body["el_deg"] != null:
		return SkyMath.horizontal_to_world_dir(deg_to_rad(float(body["el_deg"])), deg_to_rad(float(body["az_deg"])))
	var lst := SkyMath.lst_rad(jd_utc, lon_deg)
	var basis := SkyMath.celestial_to_world_basis(lst, deg_to_rad(lat_deg))
	return basis * _unit_from_ra_dec_deg(float(body["ra_app_deg"]), float(body["dec_app_deg"]))


static func _position_checks(check: Callable, positions: Array) -> void:
	check.call(positions.size() >= 20, "Horizons references cover at least 20 instants (got %d)" % positions.size())
	var max_sun := 0.0
	var max_moon := 0.0
	for pos in positions:
		var entry: Dictionary = pos
		var jd := float(entry["jd_utc"])
		var lat := float(entry["lat_deg"])
		var lon := float(entry["lon_deg"])
		var label := String(entry["label"])
		var sun_ref: Dictionary = entry["sun"]
		var moon_ref: Dictionary = entry["moon"]
		var sun: Dictionary = SunMoon.sun_state(jd, lat, lon)
		var moon: Dictionary = SunMoon.moon_state(jd, lat, lon)
		var sun_err := rad_to_deg((sun["dir"] as Vector3).angle_to(_reference_world_dir(sun_ref, jd, lat, lon)))
		var moon_err := rad_to_deg((moon["dir"] as Vector3).angle_to(_reference_world_dir(moon_ref, jd, lat, lon)))
		max_sun = maxf(max_sun, sun_err)
		max_moon = maxf(max_moon, moon_err)
		check.call(sun_err <= SUN_TOL_DEG, "%s Sun direction within %.3f deg of Horizons (err %.4f)" % [label, SUN_TOL_DEG, sun_err])
		check.call(moon_err <= MOON_TOL_DEG, "%s Moon topocentric direction within %.3f deg of Horizons (err %.4f)" % [label, MOON_TOL_DEG, moon_err])
		# RA/Dec (apparent, topocentric) against Horizons as a second route.
		var sun_radec_err := rad_to_deg(_unit_from_ra_dec_deg(float(sun["ra_deg"]), float(sun["dec_deg"])).angle_to(
			_unit_from_ra_dec_deg(float(sun_ref["ra_app_deg"]), float(sun_ref["dec_app_deg"]))))
		var moon_radec_err := rad_to_deg(_unit_from_ra_dec_deg(float(moon["ra_deg"]), float(moon["dec_deg"])).angle_to(
			_unit_from_ra_dec_deg(float(moon_ref["ra_app_deg"]), float(moon_ref["dec_app_deg"]))))
		check.call(sun_radec_err <= SUN_TOL_DEG, "%s Sun RA/Dec within %.3f deg of Horizons apparent (err %.4f)" % [label, SUN_TOL_DEG, sun_radec_err])
		check.call(moon_radec_err <= MOON_TOL_DEG, "%s Moon RA/Dec within %.3f deg of Horizons apparent (err %.4f)" % [label, MOON_TOL_DEG, moon_radec_err])
		if entry.has("derived"):
			var derived: Dictionary = entry["derived"]
			check.call(absf(float(moon["illuminated_fraction"]) - float(derived["illuminated_fraction"])) <= K_TOL,
				"%s illuminated fraction within %.3f (got %.4f, want %.4f)" % [label, K_TOL, float(moon["illuminated_fraction"]), float(derived["illuminated_fraction"])])
			check.call(absf(float(moon["phase_angle_deg"]) - float(derived["phase_angle_deg"])) <= 0.5,
				"%s phase angle within 0.5 deg (got %.3f, want %.3f)" % [label, float(moon["phase_angle_deg"]), float(derived["phase_angle_deg"])])
			check.call(absf(float(moon["elongation_deg"]) - float(derived["elongation_deg"])) <= 0.1,
				"%s elongation within 0.1 deg (got %.3f, want %.3f)" % [label, float(moon["elongation_deg"]), float(derived["elongation_deg"])])
			check.call(_phase_diff(float(moon["phase"]), float(derived["phase"])) <= 0.01,
				"%s phase within 0.01 (got %.4f, want %.4f)" % [label, float(moon["phase"]), float(derived["phase"])])
			check.call(_angle_diff_deg(float(moon["chi_deg"]), float(derived["position_angle_bright_limb_deg"])) <= CHI_TOL_DEG,
				"%s bright-limb position angle chi within %.1f deg (got %.2f, want %.2f)" % [label, CHI_TOL_DEG, float(moon["chi_deg"]), float(derived["position_angle_bright_limb_deg"])])
			check.call(_angle_diff_deg(float(moon["q_deg"]), float(derived["parallactic_angle_deg"])) <= CHI_TOL_DEG,
				"%s parallactic angle q within %.1f deg (got %.2f, want %.2f)" % [label, CHI_TOL_DEG, float(moon["q_deg"]), float(derived["parallactic_angle_deg"])])
			# Waxing flips exactly at new/full; within 0.003 of the boundary
			# phase the two ephemerides may legitimately disagree on the side.
			var ref_phase := float(derived["phase"])
			var near_boundary := ref_phase < 0.003 or ref_phase > 0.997 or absf(ref_phase - 0.5) < 0.003
			check.call(near_boundary or bool(moon["waxing"]) == bool(derived["waxing"]),
				"%s waxing flag matches (got %s, want %s)" % [label, str(moon["waxing"]), str(derived["waxing"])])
		if label == "below_horizon":
			check.call(float(sun["alt_deg"]) < 0.0 and float(moon["alt_deg"]) < 0.0,
				"below_horizon instant has both bodies under the horizon (Sun %.1f, Moon %.1f)" % [float(sun["alt_deg"]), float(moon["alt_deg"])])
	print("SunMoon positions: max Sun err %.4f deg, max Moon err %.4f deg over %d instants" % [max_sun, max_moon, positions.size()])


static func _delta_t_checks(check: Callable) -> void:
	var jd_2026 := SkyMath.julian_date(2026, 7, 15, 12, 0, 0.0, 0)
	var dt_2026 := SunMoon.delta_t_seconds(jd_2026)
	check.call(dt_2026 > 65.0 and dt_2026 < 80.0, "Delta-T in 2026 is about 69 s (got %.2f)" % dt_2026)
	check.call(absf((SunMoon.jd_tt_from_utc(jd_2026) - jd_2026) * 86400.0 - dt_2026) < 0.001, "TT = UTC + Delta-T")
	# Fixed control values of the NASA Espenak-Meeus polynomial pieces
	# (eclipse.gsfc.nasa.gov/SEcat5/deltatpoly.html) at 15 July 12:00 UTC,
	# evaluated with the same fractional-year definition as the model:
	# [year, expected seconds]. Tolerance 0.02 s pins the coefficients
	# (including the 1941-1961 and 1961-1986 pieces) exactly.
	var controls := [
		[1905, 4.5121], [1930, 24.1032], [1950, 29.2867], [1960, 33.3412],
		[1975, 46.0191], [1990, 57.2488], [2000, 64.0224], [2020, 71.8935],
		[2040, 85.1636], [2100, 203.9981],
	]
	for control in controls:
		var expected := float(control[1])
		var got := SunMoon.delta_t_seconds(SkyMath.julian_date(int(control[0]), 7, 15, 12, 0, 0.0, 0))
		check.call(absf(got - expected) <= 0.02,
			"Delta-T polynomial control %d is %.4f s (got %.4f)" % [int(control[0]), expected, got])
	check.call(SunMoon.delta_t_seconds(jd_2026 + 30.0) > SunMoon.delta_t_seconds(jd_2026), "Delta-T grows slowly with the years")


static func _refraction_checks(check: Callable) -> void:
	var r0 := SunMoon.refraction_deg(0.0)
	check.call(r0 > 0.44 and r0 < 0.52, "Refraction at the horizon is about 29 arcmin (got %.3f deg)" % r0)
	var r10 := SunMoon.refraction_deg(10.0)
	check.call(r10 > 0.07 and r10 < 0.11, "Refraction at 10 deg is about 5.4 arcmin (got %.3f deg)" % r10)
	check.call(SunMoon.refraction_deg(45.0) < 0.02, "Refraction at 45 deg is below 0.02 deg")
	check.call(SunMoon.refraction_deg(90.0) >= 0.0, "Refraction at the zenith is ~0")
	check.call(r0 > r10 and r10 > SunMoon.refraction_deg(45.0), "Refraction decreases with altitude")
	check.call(absf(SunMoon.apparent_altitude_deg(0.0) - r0) < 1e-12, "Apparent altitude = true + refraction")
	# Upper limb at the apparent horizon: Sun centre true alt about -0.58 deg
	# raises to apparent ~0; model refraction agrees within 0.05 deg there.
	check.call(absf(SunMoon.apparent_altitude_deg(-0.583) - 0.0) < 0.05,
		"True alt -0.583 deg appears on the horizon (got %.3f)" % SunMoon.apparent_altitude_deg(-0.583))


static func _jd_minutes_diff(a: Variant, b: Variant) -> float:
	if a == null or b == null:
		return INF
	return absf(float(a) - float(b)) * 1440.0


static func _event_time_check(check: Callable, label: String, key: String, actual: Dictionary, expected: Dictionary, tol_min: float) -> void:
	var got: Variant = actual.get(key)
	var want: Variant = expected.get(key)
	check.call((got == null) == (want == null),
		"%s %s presence matches Horizons (got %s, want %s)" % [label, key, str(got), str(want)])
	if got != null and want != null:
		var minutes := _jd_minutes_diff(got, want)
		check.call(minutes <= tol_min, "%s %s within %.1f min (err %.2f min)" % [label, key, tol_min, minutes])


static func _event_checks(check: Callable, events: Array) -> void:
	check.call(events.size() >= 12, "Horizons references cover at least 12 event days (got %d)" % events.size())
	var max_sun_min := 0.0
	for case in events:
		var entry: Dictionary = case
		var label := String(entry["label"])
		var year := int(entry["year"])
		var month := int(entry["month"])
		var day := int(entry["day"])
		var lat := float(entry["lat_deg"])
		var lon := float(entry["lon_deg"])
		var use_dst := bool(entry["use_eu_dst"])
		var offset := 60 if entry["utc_offset_minutes"] == null else int(entry["utc_offset_minutes"])
		var sun: Dictionary = SunMoon.sun_events(year, month, day, lat, lon, offset, use_dst)
		var moon: Dictionary = SunMoon.moon_events(year, month, day, lat, lon, offset, use_dst)
		# Map the JSON reference keys (rise/set, nested twilight) onto the
		# model's flat event keys before comparing.
		var ref_sun_raw: Dictionary = entry["sun"]
		var ref_sun: Dictionary = {
			"sunrise_jd_utc": ref_sun_raw.get("rise_jd_utc"),
			"sunset_jd_utc": ref_sun_raw.get("set_jd_utc"),
			"transit_jd_utc": ref_sun_raw.get("transit_jd_utc"),
			"solar_midnight_jd_utc": ref_sun_raw.get("solar_midnight_jd_utc"),
			"transit_alt_deg": ref_sun_raw.get("transit_alt_deg"),
			"always_up": ref_sun_raw.get("always_up"),
			"always_down": ref_sun_raw.get("always_down"),
			"day_length_hours": ref_sun_raw.get("day_length_hours"),
			"civil_dawn_jd_utc": (ref_sun_raw.get("civil", {}) as Dictionary).get("dawn_jd_utc"),
			"civil_dusk_jd_utc": (ref_sun_raw.get("civil", {}) as Dictionary).get("dusk_jd_utc"),
			"nautical_dawn_jd_utc": (ref_sun_raw.get("nautical", {}) as Dictionary).get("dawn_jd_utc"),
			"nautical_dusk_jd_utc": (ref_sun_raw.get("nautical", {}) as Dictionary).get("dusk_jd_utc"),
			"astronomical_dawn_jd_utc": (ref_sun_raw.get("astronomical", {}) as Dictionary).get("dawn_jd_utc"),
			"astronomical_dusk_jd_utc": (ref_sun_raw.get("astronomical", {}) as Dictionary).get("dusk_jd_utc"),
		}
		var ref_moon_raw: Dictionary = entry["moon"]
		var ref_moon: Dictionary = {
			"moonrise_jd_utc": ref_moon_raw.get("rise_jd_utc"),
			"moonset_jd_utc": ref_moon_raw.get("set_jd_utc"),
			"transit_jd_utc": ref_moon_raw.get("transit_jd_utc"),
			"transit_alt_deg": ref_moon_raw.get("transit_alt_deg"),
			"always_up": ref_moon_raw.get("always_up"),
			"always_down": ref_moon_raw.get("always_down"),
		}
		for key in ["sunrise_jd_utc", "sunset_jd_utc", "transit_jd_utc", "solar_midnight_jd_utc",
				"civil_dawn_jd_utc", "civil_dusk_jd_utc", "nautical_dawn_jd_utc", "nautical_dusk_jd_utc",
				"astronomical_dawn_jd_utc", "astronomical_dusk_jd_utc"]:
			_event_time_check(check, label + " Sun", key, sun, ref_sun, SUN_EVENT_TOL_MIN)
			if sun.get(key) != null and ref_sun.get(key) != null:
				max_sun_min = maxf(max_sun_min, _jd_minutes_diff(sun[key], ref_sun[key]))
		check.call(bool(sun["always_up"]) == bool(ref_sun["always_up"]) and bool(sun["always_down"]) == bool(ref_sun["always_down"]),
			"%s Sun polar flags match (up %s/%s, down %s/%s)" % [label, str(sun["always_up"]), str(ref_sun["always_up"]), str(sun["always_down"]), str(ref_sun["always_down"])])
		check.call(absf(float(sun["transit_alt_deg"]) - float(ref_sun["transit_alt_deg"])) <= 0.1,
			"%s Sun transit altitude within 0.1 deg (got %.3f, want %.3f)" % [label, float(sun["transit_alt_deg"]), float(ref_sun["transit_alt_deg"])])
		if ref_sun["day_length_hours"] != null and sun["day_length_hours"] != null:
			check.call(absf(float(sun["day_length_hours"]) - float(ref_sun["day_length_hours"])) <= 0.05,
				"%s day length within 0.05 h (got %.3f, want %.3f)" % [label, float(sun["day_length_hours"]), float(ref_sun["day_length_hours"])])
		else:
			check.call((sun["day_length_hours"] == null) == (ref_sun["day_length_hours"] == null),
				"%s day length presence matches" % label)
		for key in ["moonrise_jd_utc", "moonset_jd_utc", "transit_jd_utc"]:
			_event_time_check(check, label + " Moon", key, moon, ref_moon, MOON_EVENT_TOL_MIN)
		check.call(bool(moon["always_up"]) == bool(ref_moon["always_up"]) and bool(moon["always_down"]) == bool(ref_moon["always_down"]),
			"%s Moon polar flags match (up %s/%s, down %s/%s)" % [label, str(moon["always_up"]), str(ref_moon["always_up"]), str(moon["always_down"]), str(ref_moon["always_down"])])
		check.call(absf(float(moon["transit_alt_deg"]) - float(ref_moon["transit_alt_deg"])) <= 0.15,
			"%s Moon transit altitude within 0.15 deg (got %.3f, want %.3f)" % [label, float(moon["transit_alt_deg"]), float(ref_moon["transit_alt_deg"])])
		check.call(_jd_minutes_diff(sun["day_start_jd_utc"], entry["day_start_jd_utc"]) <= 1.5
			and _jd_minutes_diff(sun["day_end_jd_utc"], entry["day_end_jd_utc"]) <= 1.5,
			"%s civil day window matches the reference window" % label)
	print("SunMoon events: max Sun event err %.2f min over %d days" % [max_sun_min, events.size()])


static func _season_shape_checks(check: Callable, positions: Array) -> void:
	var by_label := {}
	for pos in positions:
		by_label[String(pos["label"])] = pos
	var june: Dictionary = by_label.get("season_june_solstice", {})
	var dec: Dictionary = by_label.get("season_december_solstice", {})
	var march: Dictionary = by_label.get("season_march_equinox", {})
	var sept: Dictionary = by_label.get("season_september_equinox", {})
	check.call(not june.is_empty() and float(SunMoon.sun_geocentric(float(june["jd_utc"]))["dec_deg"]) > 23.3,
		"June solstice Sun declination is about +23.44 deg")
	check.call(not dec.is_empty() and float(SunMoon.sun_geocentric(float(dec["jd_utc"]))["dec_deg"]) < -23.3,
		"December solstice Sun declination is about -23.44 deg")
	check.call(not march.is_empty() and absf(float(SunMoon.sun_geocentric(float(march["jd_utc"]))["dec_deg"])) < 0.15,
		"March equinox Sun declination is about 0")
	check.call(not sept.is_empty() and absf(float(SunMoon.sun_geocentric(float(sept["jd_utc"]))["dec_deg"])) < 0.15,
		"September equinox Sun declination is about 0")
	var phase_new: Dictionary = by_label.get("phase_new", {})
	var phase_full: Dictionary = by_label.get("phase_full", {})
	check.call(not phase_new.is_empty() and float(SunMoon.moon_state(float(phase_new["jd_utc"]), 49.0, 16.0)["illuminated_fraction"]) < 0.01,
		"At the 2026 new moon the illuminated fraction is near zero")
	check.call(not phase_full.is_empty() and float(SunMoon.moon_state(float(phase_full["jd_utc"]), 49.0, 16.0)["illuminated_fraction"]) > 0.99,
		"At the 2026 full moon the illuminated fraction is near one")


static func _geometry_checks(check: Callable, references: Dictionary) -> void:
	var jd := SkyMath.julian_date(2026, 7, 15, 17, 0, 0.0, 0)
	for lat in [49.0, 0.0, -35.0, 69.6]:
		var sun: Dictionary = SunMoon.sun_state(jd, lat, 16.0)
		var moon: Dictionary = SunMoon.moon_state(jd, lat, 16.0)
		var lst := SkyMath.lst_rad(jd, 16.0)
		var basis := SkyMath.celestial_to_world_basis(lst, deg_to_rad(lat))
		var sun_via_basis: Vector3 = basis * _unit_from_ra_dec_deg(float(sun["ra_deg"]), float(sun["dec_deg"]))
		var moon_via_basis: Vector3 = basis * _unit_from_ra_dec_deg(float(moon["ra_deg"]), float(moon["dec_deg"]))
		check.call(rad_to_deg((sun["dir"] as Vector3).angle_to(sun_via_basis)) < 1e-4,
			"Sun world dir matches SkyMath basis route at lat %.1f" % lat)
		check.call(rad_to_deg((moon["dir"] as Vector3).angle_to(moon_via_basis)) < 1e-4,
			"Moon world dir matches SkyMath basis route at lat %.1f" % lat)
		var sun_altaz := SkyMath.world_dir_to_alt_az(sun["dir"])
		check.call(absf(rad_to_deg(sun_altaz.x) - float(sun["alt_deg"])) < 1e-4
			and _angle_diff_deg(rad_to_deg(sun_altaz.y), float(sun["az_deg"])) < 1e-3,
			"Sun alt/az round-trips through the world dir at lat %.1f" % lat)
	# Topocentric parallax is real and large for the Moon: removing it
	# (geocentric direction instead) must differ measurably, ~1 deg low.
	var moon_state: Dictionary = SunMoon.moon_state(jd, 49.0, 16.0)
	var geo_alt := SunMoon.moon_geocentric_altitude_deg(jd, 49.0, 16.0).x
	var topo_alt := float(moon_state["alt_deg"])
	check.call(absf(topo_alt - geo_alt) > 0.1,
		"Moon topocentric altitude differs from geocentric by parallax (topo %.3f vs geo %.3f)" % [topo_alt, geo_alt])
	check.call(float(moon_state["horizontal_parallax_deg"]) > 0.85 and float(moon_state["horizontal_parallax_deg"]) < 1.05,
		"Moon horizontal parallax is about 0.95 deg (got %.3f)" % float(moon_state["horizontal_parallax_deg"]))
	check.call(float(moon_state["distance_km"]) > 340000.0 and float(moon_state["distance_km"]) < 420000.0,
		"Moon distance is in the normal perigee-apogee range (got %.0f km)" % float(moon_state["distance_km"]))
	# Phase advances monotonically through a lunation starting at the
	# referenced 2026 new moon; waxing holds until just past full.
	var positions: Array = references.get("positions", [])
	var new_jd := 0.0
	for pos in positions:
		if String(pos["label"]) == "phase_new":
			new_jd = float(pos["jd_utc"])
	if new_jd > 0.0:
		var previous := -1.0
		var monotonic := true
		var saw_waxing := false
		var saw_waning := false
		for step in 41:
			var m: Dictionary = SunMoon.moon_state(new_jd + float(step) * 18.0 / 24.0, 49.0, 16.0)
			var phase := float(m["phase"])
			if previous >= 0.0:
				var step_up := fposmod(phase - previous, 1.0)
				monotonic = monotonic and step_up > 0.0 and step_up < 0.1
			previous = phase
			saw_waxing = saw_waxing or bool(m["waxing"])
			saw_waning = saw_waning or not bool(m["waxing"])
		check.call(monotonic, "Lunar phase advances monotonically over a lunation")
		check.call(saw_waxing and saw_waning, "Lunation contains both waxing and waning halves")
	# Both bodies below the horizon still return valid unit world dirs.
	var night_jd := SkyMath.julian_date(2026, 1, 15, 20, 0, 0.0, 0)
	var night_moon: Dictionary = SunMoon.moon_state(night_jd, 49.0, 16.0)
	var night_sun: Dictionary = SunMoon.sun_state(night_jd, 49.0, 16.0)
	check.call(absf((night_moon["dir"] as Vector3).length() - 1.0) < 1e-6
		and absf((night_sun["dir"] as Vector3).length() - 1.0) < 1e-6,
		"World dirs stay unit length below the horizon")


static func _civil_day_checks(check: Callable) -> void:
	var spring: Dictionary = SunMoon.civil_day_window_jd(2026, 3, 29, 0, true)
	check.call(absf((float(spring["end_jd_utc"]) - float(spring["start_jd_utc"])) * 24.0 - 23.0) < 1e-6,
		"EU DST spring day 2026-03-29 is 23 hours long")
	var autumn: Dictionary = SunMoon.civil_day_window_jd(2026, 10, 25, 0, true)
	check.call(absf((float(autumn["end_jd_utc"]) - float(autumn["start_jd_utc"])) * 24.0 - 25.0) < 1e-6,
		"EU DST autumn day 2026-10-25 is 25 hours long")
	var fixed: Dictionary = SunMoon.civil_day_window_jd(2026, 3, 29, 60, false)
	check.call(absf((float(fixed["end_jd_utc"]) - float(fixed["start_jd_utc"])) * 24.0 - 24.0) < 1e-9,
		"Fixed-offset day is 24 hours long")
	var year_end: Dictionary = SunMoon.civil_day_window_jd(2026, 12, 31, 60, false)
	var new_year: Dictionary = SunMoon.civil_day_window_jd(2027, 1, 1, 60, false)
	check.call(absf(float(year_end["end_jd_utc"]) - float(new_year["start_jd_utc"])) < 1e-9,
		"Civil days join seamlessly across 31.12.2026 -> 1.1.2027")
	# Events stay inside their civil window on a normal day.
	var sun: Dictionary = SunMoon.sun_events(2026, 7, 15, 49.0, 16.0, 120, false)
	check.call(float(sun["sunrise_jd_utc"]) > float(sun["day_start_jd_utc"])
		and float(sun["sunset_jd_utc"]) < float(sun["day_end_jd_utc"])
		and float(sun["sunrise_jd_utc"]) < float(sun["transit_jd_utc"])
		and float(sun["transit_jd_utc"]) < float(sun["sunset_jd_utc"]),
		"Summer sunrise < transit < sunset inside the civil day")
	check.call(float(sun["civil_dawn_jd_utc"]) < float(sun["sunrise_jd_utc"])
		and float(sun["sunset_jd_utc"]) < float(sun["civil_dusk_jd_utc"]),
		"Civil twilight brackets sunrise/sunset")
	check.call(float(sun["astronomical_dawn_jd_utc"]) < float(sun["civil_dawn_jd_utc"])
		and float(sun["civil_dusk_jd_utc"]) < float(sun["astronomical_dusk_jd_utc"]),
		"Twilight stages nest in the right order")
	# Midnight sun at 69.6N on the solstice: minimum solar altitude is
	# about +3 deg, so there is no rise/set and no twilight crossing.
	var polar: Dictionary = SunMoon.sun_events(2026, 6, 21, 69.6, 16.0, 120, false)
	check.call(bool(polar["always_up"]) and polar["sunrise_jd_utc"] == null
		and float(polar["day_length_hours"]) == 24.0
		and polar["civil_dawn_jd_utc"] == null and polar["astronomical_dawn_jd_utc"] == null,
		"Midnight sun day: always up, 24 h, no twilight crossings")


## Review regression: the civil-day summary must return the first rise
## and the first set independently. On 2026-03-01 at 49N/16E the Moon
## sets at about 05:55 CET and rises again the same afternoon; the old
## paired selection discarded that morning set (returned null).
static func _summary_and_tangent_checks(check: Callable) -> void:
	var moon: Dictionary = SunMoon.moon_events(2026, 3, 1, 49.0, 16.0, 60, false)
	check.call(moon["moonset_jd_utc"] != null and moon["moonrise_jd_utc"] != null,
		"2026-03-01 summary keeps both the morning moonset and the afternoon moonrise")
	check.call(float(moon["moonset_jd_utc"]) < float(moon["moonrise_jd_utc"]),
		"2026-03-01 morning moonset precedes the same-day moonrise in the summary")
	var set_local_min := (float(moon["moonset_jd_utc"]) - float(moon["day_start_jd_utc"])) * 1440.0
	check.call(absf(set_local_min - 355.0) <= 4.0,
		"2026-03-01 moonset is at about 05:55 CET (got %.1f min after midnight)" % set_local_min)
	check.call(_jd_minutes_diff(moon["moonset_jd_utc"], (moon["sets_jd_utc"] as Array)[0]) <= 0.01
		and _jd_minutes_diff(moon["moonrise_jd_utc"], (moon["rises_jd_utc"] as Array)[0]) <= 0.01,
		"Summary fields are the first crossings of their kind that day")
	var paired: Dictionary = SunMoon.paired_rise_set(moon["rises_jd_utc"], moon["sets_jd_utc"])
	check.call(paired["rise_jd_utc"] != null and paired["set_jd_utc"] == null,
		"paired_rise_set stays a separate matched-pair helper (no set follows the rise that day)")
	# Synthetic polar-tangent: a 100 s excursion below zero between the
	# 600 s and 1200 s samples (all sample values positive) must still
	# yield both crossings through midpoint refinement.
	var jd0 := SkyMath.julian_date(2026, 5, 18, 0, 0, 0.0, 0)
	var quad := func(t: float) -> float:
		var s := (t - jd0) * 86400.0
		return (s - 850.0) * (s - 950.0) / 1000000.0
	var samples := {
		"times": [jd0, jd0 + 600.0 / 86400.0, jd0 + 1200.0 / 86400.0],
		"vals": [quad.call(jd0), quad.call(jd0 + 600.0 / 86400.0), quad.call(jd0 + 1200.0 / 86400.0)],
	}
	var crossings: Dictionary = SunMoon._find_crossings(samples, quad)
	var cross_sets: Array = crossings["sets"]
	var cross_rises: Array = crossings["rises"]
	check.call(cross_sets.size() == 1 and cross_rises.size() == 1,
		"Brief excursion between samples yields one set and one rise (got %d/%d)" % [cross_sets.size(), cross_rises.size()])
	if cross_sets.size() == 1 and cross_rises.size() == 1:
		check.call(absf((float(cross_sets[0]) - jd0) * 86400.0 - 850.0) <= 2.0,
			"Refined set lands at the excursion start (got %.1f s)" % ((float(cross_sets[0]) - jd0) * 86400.0))
		check.call(absf((float(cross_rises[0]) - jd0) * 86400.0 - 950.0) <= 2.0,
			"Refined rise lands at the excursion end (got %.1f s)" % ((float(cross_rises[0]) - jd0) * 86400.0))
	# Ephemeris tangent at 69.6N: on 2026-05-18 the Sun briefly dips
	# below -0.833 deg around solar midnight (39 min below threshold);
	# the day must contain that set+rise pair and the summary takes the
	# first set (before the first rise) independently.
	var polar: Dictionary = SunMoon.sun_events(2026, 5, 18, 69.6, 16.0, 0, true)
	var p_sets: Array = polar["sets_jd_utc"]
	var p_rises: Array = polar["rises_jd_utc"]
	var gap_min := INF
	var pair_mid := 0.0
	for s in p_sets:
		for r in p_rises:
			var gap := (float(r) - float(s)) * 1440.0
			if gap > 0.0 and gap < gap_min:
				gap_min = gap
				pair_mid = 0.5 * (float(s) + float(r))
	check.call(gap_min < 45.0, "69.6N polar tangent day has a brief below-horizon pair (gap %.1f min)" % gap_min)
	check.call(SunMoon.sun_geocentric_altitude_deg(pair_mid, 69.6, 16.0) < SunMoon.SUN_H0_DEG,
		"Sun is below the -0.833 deg threshold between the tangent pair")
	check.call(polar["sunset_jd_utc"] != null and polar["sunrise_jd_utc"] != null
	 and float(polar["sunset_jd_utc"]) < float(polar["sunrise_jd_utc"]),
		"Polar tangent summary: first set precedes first rise, both present")
	# Eclipse of 2026-08-12 at the default place (49N 16E): the
	# topocentric Sun-Moon separation follows the reference table
	# (UTC instants) within 0.02 deg, and the best instant (largest
	# coverage at apparent Sun altitude >= 2 deg) lands near 18:00.
	var eclipse_table := [
		[17, 30, 0.447, 6.6], [17, 45, 0.298, 4.3], [17, 55, 0.199, 2.8],
		[18, 0, 0.152, 2.1], [18, 5, 0.108, 1.4], [18, 10, 0.075, 0.7],
	]
	for row in eclipse_table:
		var jd_e := SkyMath.julian_date(2026, 8, 12, int(row[0]), int(row[1]), 0.0, 0)
		var sun_e := SunMoon.sun_state(jd_e, 49.0, 16.0)
		var moon_e := SunMoon.moon_state(jd_e, 49.0, 16.0)
		var sep_e := rad_to_deg((sun_e["dir"] as Vector3).normalized().angle_to((moon_e["dir"] as Vector3).normalized()))
		check.call(absf(sep_e - float(row[2])) <= 0.02,
			"Eclipse separation at %02d:%02d UTC matches the table within 0.02 deg (got %.3f)" % [int(row[0]), int(row[1]), sep_e])
		check.call(absf(float(sun_e["alt_apparent_deg"]) - float(row[3])) <= 0.3,
			"Eclipse Sun apparent altitude at %02d:%02d UTC matches the table (got %.2f)" % [int(row[0]), int(row[1]), float(sun_e["alt_apparent_deg"])])
	var best_eclipse: Dictionary = SunMoon.eclipse_2026_08_12_best(49.0, 16.0)
	var fields_e := SkyMath.calendar_from_julian_date(float(best_eclipse.get("jd_utc", NAN)))
	check.call(bool(best_eclipse.get("visible", false)), "Eclipse overlaps the Sun at its best instant at 49N 16E")
	check.call(float(best_eclipse.get("sun_alt_apparent_deg", -90.0)) >= 2.0,
		"Eclipse best instant keeps the Sun at apparent altitude >= 2 deg")
	check.call(int(fields_e["hour"]) == 17 and int(fields_e["minute"]) >= 50 or int(fields_e["hour"]) == 18,
		"Eclipse best instant lands near 18:00 UTC (got %02d:%02d)" % [int(fields_e["hour"]), int(fields_e["minute"])])
	var aus_eclipse: Dictionary = SunMoon.eclipse_2026_08_12_best(-25.0, 133.0)
	check.call(not bool(aus_eclipse.get("visible", false)), "Eclipse is not visible from central Australia (button hidden)")
	# Narrowed search (review P3-9): same optimum as the former
	# full-day scan (the 49N winner sits on the 2 deg gate
	# boundary), both sides of the gate, Reykjavik's high-Sun
	# totality, and the shared jump eligibility (P2-2/P2-3).
	check.call(absf(float(best_eclipse["jd_utc"]) - 2461265.25034718) <= 30.0 / 86400.0,
		"Narrowed eclipse search finds the same 49N best instant (got jd %.5f)" % float(best_eclipse["jd_utc"]))
	check.call(absf(float(best_eclipse["sun_alt_apparent_deg"]) - 2.0) <= 0.05,
		"49N best instant sits on the 2 deg apparent-altitude gate (alt %.3f)" % float(best_eclipse["sun_alt_apparent_deg"]))
	var gated_eclipse: Dictionary = SunMoon.eclipse_2026_08_12_best(49.0, 16.0, 6.0)
	check.call(bool(gated_eclipse.get("visible", false)) and float(gated_eclipse["sun_alt_apparent_deg"]) >= 6.0,
		"A stricter altitude gate moves the 49N best instant up (alt %.2f)" % float(gated_eclipse.get("sun_alt_apparent_deg", -90.0)))
	var barred_eclipse: Dictionary = SunMoon.eclipse_2026_08_12_best(49.0, 16.0, 80.0)
	check.call(not bool(barred_eclipse.get("visible", false)) and not is_finite(float(barred_eclipse.get("jd_utc", NAN))),
		"An unreachable altitude gate yields no eclipse candidate")
	var equator_eclipse: Dictionary = SunMoon.eclipse_2026_08_12_best(0.0, 0.0)
	check.call(is_finite(float(equator_eclipse.get("jd_utc", NAN))) and float(equator_eclipse["sun_alt_apparent_deg"]) >= 2.0 and float(equator_eclipse["sun_alt_apparent_deg"]) < 2.05,
		"Grazing place (0N 0E) best instant sits just over the 2 deg gate (alt %.3f)" % float(equator_eclipse.get("sun_alt_apparent_deg", -90.0)))
	# Totality edge: where the Moon would swallow the Sun
	# whole, the best instant steps to just before totality so
	# a thin crescent (5-8% of the Sun's diameter) still shows
	# instead of a black eyepiece. Partial places are untouched.
	var crescent_of := func(e: Dictionary) -> float:
		var sr := float(e["sun_radius_deg"])
		return (float(e["separation_deg"]) - (float(e["moon_radius_deg"]) - sr)) / maxf(0.0001, 2.0 * sr)
	var reyk_eclipse: Dictionary = SunMoon.eclipse_2026_08_12_best(64.15, -21.94)
	var reyk_frac: float = crescent_of.call(reyk_eclipse)
	check.call(bool(reyk_eclipse.get("visible", false)) and float(reyk_eclipse["sun_alt_apparent_deg"]) > 20.0 and reyk_frac >= 0.05 and reyk_frac <= 0.08,
		"Reykjavik best leaves a 5-8%% crescent before totality (frac %.3f, alt %.1f, sep %.3f)" % [reyk_frac, float(reyk_eclipse.get("sun_alt_apparent_deg", -90.0)), float(reyk_eclipse.get("separation_deg", 9.0))])
	var coruna_eclipse: Dictionary = SunMoon.eclipse_2026_08_12_best(43.37, -8.40)
	var coruna_frac: float = crescent_of.call(coruna_eclipse)
	check.call(bool(coruna_eclipse.get("visible", false)) and coruna_frac >= 0.05 and coruna_frac <= 0.08 and float(coruna_eclipse["sun_alt_apparent_deg"]) >= 2.0,
		"A Coruna best leaves a 5-8%% crescent before totality (frac %.3f, alt %.1f)" % [coruna_frac, float(coruna_eclipse.get("sun_alt_apparent_deg", -90.0))])
	check.call(crescent_of.call(best_eclipse) > 0.08,
		"Default place keeps its partial-eclipse best instant untouched (crescent %.1f%%)" % (100.0 * crescent_of.call(best_eclipse)))
	var reyk_best_ms := INF
	for i in 5:
		var t0 := Time.get_ticks_usec()
		SunMoon.eclipse_2026_08_12_best(64.15, -21.94)
		reyk_best_ms = minf(reyk_best_ms, float(Time.get_ticks_usec() - t0) / 1000.0)
	check.call(reyk_best_ms < 5.0, "Eclipse search with the totality edge stays under 5 ms (best %.2f ms)" % reyk_best_ms)
	var reyk_jd := float(reyk_eclipse["jd_utc"])
	check.call(SunMoon.eclipse_jump_ok(reyk_jd, 64.15, -21.94, "clear", false, true, 0.0, [2026, 8, 1]),
		"Eclipse jump eligible at Reykjavik by day with the daytime option")
	check.call(not SunMoon.eclipse_jump_ok(reyk_jd, 64.15, -21.94, "clear", false, false, 0.0, [2026, 8, 1]),
		"Eclipse jump refused by day without the daytime option")
	check.call(not SunMoon.eclipse_jump_ok(reyk_jd, 64.15, -21.94, "fog", false, true, 0.0, [2026, 8, 1]),
		"Eclipse jump refused under fog (clouds hide the Sun)")
	check.call(not SunMoon.eclipse_jump_ok(reyk_jd, 64.15, -21.94, "clear", true, true, 0.0, [2026, 8, 1]),
		"Eclipse jump refused while paused")
	check.call(not SunMoon.eclipse_jump_ok(reyk_jd, 64.15, -21.94, "clear", false, true, 0.0, [2100, 1, 1]),
		"Eclipse jump refused beyond the 3660-day offset range")
	# Solar rotation orientation (Meeus Example 28.a / 29.a):
	# 1992 Oct 13, 0h UT gives P = +26.27, B0 = +5.99, L0 = 238.63.
	var SolarRotation = preload("res://scripts/astronomy/solar_rotation.gd")
	var jd_meeus := SkyMath.julian_date(1992, 10, 13, 0, 0, 0.0, 0) + 59.0 / 86400.0
	var pb0l0: Dictionary = SolarRotation.pb0l0(jd_meeus)
	check.call(absf(float(pb0l0["P_deg"]) - 26.27) <= 0.05,
		"Meeus 28.a position angle P matches (got %.2f)" % float(pb0l0["P_deg"]))
	check.call(absf(float(pb0l0["B0_deg"]) - 5.99) <= 0.05,
		"Meeus 28.a B0 matches (got %.2f)" % float(pb0l0["B0_deg"]))
	check.call(absf(float(pb0l0["L0_deg"]) - 238.63) <= 0.05,
		"Meeus 28.a L0 matches (got %.2f)" % float(pb0l0["L0_deg"]))
	# Sphere texture orientation (review): with the real pole, Sun
	# direction and L0 of 2026-08-12 18:00 UTC, a map texel at a
	# known Carrington lon/lat must land on the expected side of
	# the disc (centre meridian facing the observer, lon > L0 to
	# the right, north latitude up) - in both hemispheres, never
	# mirrored. Local texel dir: SphereMesh UV centre (lon 180)
	# at local -Z, u growing toward +X (the telescope's contract).
	var SkyTelescope = preload("res://scripts/view3d/sky_telescope.gd")
	var jd_ori := SkyMath.julian_date(2026, 8, 12, 18, 0, 0.0, 0)
	var sun_ori: Dictionary = SunMoon.sun_state(jd_ori, 49.0, 16.0)
	var toward_ori: Vector3 = -(sun_ori["dir"] as Vector3).normalized()
	var j2000_basis_ori: Basis = SkyMath.j2000_to_world_basis(jd_ori, 49.0, 16.0, true)
	var pole_ori: Vector3 = (j2000_basis_ori * SkyMath.j2000_unit_vector(deg_to_rad(float(SkyTelescope.SUN_POLE_RA_DEG)), deg_to_rad(float(SkyTelescope.SUN_POLE_DEC_DEG)))).normalized()
	var l0_ori := float(SolarRotation.pb0l0(jd_ori).get("L0_deg", 0.0))
	var basis_ori: Basis = SkyTelescope._sun_rotation_basis(pole_ori, toward_ori, l0_ori, 1.5)
	var up_ori := (pole_ori - toward_ori * pole_ori.dot(toward_ori)).normalized()
	var right_ori := up_ori.cross(toward_ori).normalized()
	var texel_dir := func(basis_rr: Basis, lon_rr: float, lat_rr: float) -> Vector3:
		var local_dir := Basis(Vector3(0, 1, 0), deg_to_rad(lon_rr - 180.0)) * Vector3(0.0, sin(deg_to_rad(lat_rr)), -cos(deg_to_rad(lat_rr)))
		return (basis_rr * local_dir).normalized()
	# Exact centre pinning in a controlled frame: the texel at
	# (L0, asin(toward.pole)) is the sub-observer point by
	# construction and must face the observer exactly.
	var pole_s := Vector3(0.2, 1.0, 0.1).normalized()
	var toward_s := Vector3(0.3, 0.4, 1.0).normalized()
	var basis_s: Basis = SkyTelescope._sun_rotation_basis(pole_s, toward_s, l0_ori, 1.5)
	var sub_lat_s := rad_to_deg(asin(clampf(toward_s.dot(pole_s), -1.0, 1.0)))
	var centre_dir: Vector3 = texel_dir.call(basis_s, l0_ori, sub_lat_s)
	check.call(centre_dir.dot(toward_s) > 0.999,
		"Sub-observer texel (lon=L0, lat=asin(toward.pole)) faces the observer at disc centre")
	var west_dir: Vector3 = texel_dir.call(basis_ori, l0_ori + 30.0, 0.0)
	var east_dir: Vector3 = texel_dir.call(basis_ori, l0_ori - 30.0, 0.0)
	check.call(west_dir.dot(right_ori) > 0.2 and east_dir.dot(right_ori) < -0.2,
		"Map longitudes are not mirrored (lon>L0 lands right, lon<L0 lands left)")
	var north_dir: Vector3 = texel_dir.call(basis_ori, l0_ori, 25.0)
	var south_dir: Vector3 = texel_dir.call(basis_ori, l0_ori, -25.0)
	check.call(north_dir.dot(up_ori) > 0.2 and south_dir.dot(up_ori) < -0.2,
		"Map latitudes keep their hemisphere (north up, south down)")
	# Committed Sun map sanity (Stage C acceptance): no black or
	# caption rows, no false latitude gradient (row medians,
	# spots excluded, within 4%), hue stable across latitudes.
	var hmi_img: Image = (load("res://data/astronomy/telescope/sun_hmi.jpg") as Texture2D).get_image()
	var hmi_med_min := INF
	var hmi_med_max := 0.0
	var hue_min := INF
	var hue_max := 0.0
	for yy in range(0, hmi_img.get_height(), 8):
		var lums: Array = []
		var reds: Array = []
		var blues: Array = []
		for xx in range(0, hmi_img.get_width(), 4):
			var px := hmi_img.get_pixel(xx, yy)
			lums.append((px.r + px.g + px.b) / 3.0)
			reds.append(px.r)
			blues.append(px.b)
		lums.sort()
		reds.sort()
		blues.sort()
		var med: float = lums[lums.size() / 2]
		hmi_med_min = minf(hmi_med_min, med)
		hmi_med_max = maxf(hmi_med_max, med)
		var hue: float = reds[reds.size() / 2] / maxf(blues[blues.size() / 2], 0.01)
		hue_min = minf(hue_min, hue)
		hue_max = maxf(hue_max, hue)
	check.call(hmi_med_min > 0.05 and hmi_med_max / maxf(hmi_med_min, 0.001) <= 1.08,
		"HMI map has no black rows or latitude gradient (median ratio %.3f)" % (hmi_med_max / maxf(hmi_med_min, 0.001)))
	check.call(hue_max / maxf(hue_min, 0.001) <= 1.10,
		"HMI map hue is stable across latitudes (ratio %.3f)" % (hue_max / maxf(hue_min, 0.001)))
	var img304: Image = (load("res://data/astronomy/telescope/sun_304.jpg") as Texture2D).get_image()
	var row304_ok := true
	for yy in range(0, img304.get_height(), 4):
		var black := 0
		var total := 0
		var red_sum := 0.0
		for xx in range(0, img304.get_width(), 4):
			var px2 := img304.get_pixel(xx, yy)
			total += 1
			red_sum += px2.r
			if px2.r < 0.04 and px2.g < 0.04 and px2.b < 0.04:
				black += 1
		if red_sum / float(total) < 0.05 or float(black) / float(total) > 0.5:
			row304_ok = false
			break
	check.call(row304_ok, "304 map has no black third and no caption rows")



