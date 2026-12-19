extends RefCounted
## Planet model checks (Etapa III-B): positions, magnitudes and distances
## of all seven planets against independent NASA JPL Horizons references
## in tools/astronomy/planet_references.json (DE441 topocentric observer
## tables at virtual places, fetched by
## tools/astronomy/fetch_planet_references.py; never used at runtime).
## Tolerances: astrometric/apparent direction <= 0.10 deg, ecliptic
## longitude <= 0.15 deg, distance <= 0.01 AU, magnitude <= 0.20 mag
## (Saturn <= 0.30 mag with rings); the task requirement is 0.25 deg.

const Planets := preload("res://scripts/astronomy/planets.gd")
const SunMoon := preload("res://scripts/astronomy/sun_moon.gd")
const SkyMath := preload("res://scripts/astronomy/sky_math.gd")
const JupiterMoons := preload("res://scripts/astronomy/jupiter_moons.gd")
const PlanetDisc := preload("res://scripts/astronomy/planet_disc.gd")
const SkyVoice := preload("res://scripts/sky_voice.gd")

const POS_TOL_DEG := 0.10
const ECL_TOL_DEG := 0.15
const DIST_TOL_AU := 0.01
const MAG_TOL := 0.20
const SATURN_MAG_TOL := 0.30


static func run(check: Callable) -> void:
	var references := _load_references(check)
	if not references.is_empty():
		_reference_checks(check, references["positions"])
		_label_checks(check, references["positions"])
		_retrograde_checks(check, references["positions"])
	_api_checks(check)
	_extra_checks(check)
	_telescope_checks(check)


static func _load_references(check: Callable) -> Dictionary:
	var file := FileAccess.open("res://tools/astronomy/planet_references.json", FileAccess.READ)
	check.call(file != null, "Planet Horizons references file is present")
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	check.call(parsed is Dictionary and not (parsed as Dictionary).is_empty(), "Planet references JSON parses")
	return parsed if parsed is Dictionary else {}


static func _angle_diff_deg(a: float, b: float) -> float:
	return absf(fposmod(a - b + 180.0, 360.0) - 180.0)


static func _unit(ra_deg: float, dec_deg: float) -> Vector3:
	return SkyMath.j2000_unit_vector(deg_to_rad(ra_deg), deg_to_rad(dec_deg))


static func _reference_checks(check: Callable, positions: Array) -> void:
	check.call(positions.size() >= 16, "Horizons references cover at least 16 instants (got %d)" % positions.size())
	var max_ast := 0.0
	var max_app := 0.0
	var max_ecl := 0.0
	var max_mag := 0.0
	var max_sat_mag := 0.0
	var mag_checked := 0
	for pos in positions:
		var entry: Dictionary = pos
		var jd := float(entry["jd_utc"])
		var lat := float(entry["lat_deg"])
		var lon := float(entry["lon_deg"])
		var label := String(entry["label"])
		var planets_ref: Dictionary = entry["planets"]
		check.call(planets_ref.size() == 7, "%s reference carries all 7 planets" % label)
		for key in Planets.ALL_PLANETS:
			var ref: Dictionary = planets_ref[key]
			var state: Dictionary = Planets.planet_state(key, jd, lat, lon)
			var tag := "%s %s" % [label, key]
			# Astrometric (ICRF) route: model J2000 vs Horizons quantity 1.
			var err_ast := rad_to_deg(_unit(float(state["ra_j2000_deg"]), float(state["dec_j2000_deg"])).angle_to(
				_unit(float(ref["ra_ast_deg"]), float(ref["dec_ast_deg"]))))
			max_ast = maxf(max_ast, err_ast)
			check.call(err_ast <= POS_TOL_DEG, "%s astrometric direction within %.2f deg (err %.4f)" % [tag, POS_TOL_DEG, err_ast])
			# Apparent route (second independent route): model world dir
			# against the Horizons apparent azimuth/elevation dir. The
			# apparent place adds aberration/nutation (~0.01 deg), still
			# far inside the tolerance.
			var ref_dir := SkyMath.horizontal_to_world_dir(deg_to_rad(float(ref["el_deg"])), deg_to_rad(float(ref["az_deg"])))
			var err_app := rad_to_deg((state["dir"] as Vector3).angle_to(ref_dir))
			max_app = maxf(max_app, err_app)
			check.call(err_app <= POS_TOL_DEG, "%s apparent direction within %.2f deg (err %.4f)" % [tag, POS_TOL_DEG, err_app])
			# Of-date RA/Dec route against Horizons apparent RA/Dec.
			var err_radec := rad_to_deg(_unit(float(state["ra_deg"]), float(state["dec_deg"])).angle_to(
				_unit(float(ref["ra_app_deg"]), float(ref["dec_app_deg"]))))
			check.call(err_radec <= POS_TOL_DEG, "%s apparent RA/Dec within %.2f deg (err %.4f)" % [tag, POS_TOL_DEG, err_radec])
			var err_ecl := _angle_diff_deg(float(state["ecliptic_lon_deg"]), float(ref["ecl_lon_deg"]))
			max_ecl = maxf(max_ecl, err_ecl)
			check.call(err_ecl <= ECL_TOL_DEG, "%s ecliptic longitude within %.2f deg (err %.4f)" % [tag, ECL_TOL_DEG, err_ecl])
			var err_dist := absf(float(state["distance_au"]) - float(ref["delta_au"]))
			check.call(err_dist <= DIST_TOL_AU, "%s distance within %.3f AU (err %.5f)" % [tag, DIST_TOL_AU, err_dist])
			if ref["apmag"] != null:
				mag_checked += 1
				var err_mag := absf(float(state["vmag"]) - float(ref["apmag"]))
				var tol := SATURN_MAG_TOL if key == "saturn" else MAG_TOL
				if key == "saturn":
					max_sat_mag = maxf(max_sat_mag, err_mag)
				else:
					max_mag = maxf(max_mag, err_mag)
				check.call(err_mag <= tol, "%s magnitude within %.2f (err %.3f, got %.2f want %.2f)" % [tag, tol, err_mag, float(state["vmag"]), float(ref["apmag"])])
			if absf(float(ref["el_deg"])) > 0.5:
				check.call((float(state["alt_deg"]) > 0.0) == (float(ref["el_deg"]) > 0.0),
					"%s above/below horizon matches (model %.2f, Horizons %.2f)" % [tag, float(state["alt_deg"]), float(ref["el_deg"])])
			if entry.has("derived"):
				var derived: Dictionary = (entry["derived"] as Dictionary)[key]
				check.call(absf(float(state["elongation_deg"]) - float(derived["elongation_deg"])) <= 0.5,
					"%s elongation within 0.5 deg (got %.2f want %.2f)" % [tag, float(state["elongation_deg"]), float(derived["elongation_deg"])])
				check.call(absf(float(state["phase_angle_deg"]) - float(derived["phase_angle_deg"])) <= 0.5,
					"%s phase angle within 0.5 deg (got %.2f want %.2f)" % [tag, float(state["phase_angle_deg"]), float(derived["phase_angle_deg"])])
	print("Planets vs Horizons: max astrometric err %.4f deg, max apparent err %.4f deg, max ecliptic err %.4f deg over %d instants x 7 planets" % [max_ast, max_app, max_ecl, positions.size()])
	print("Planets magnitudes: max err %.3f mag (Saturn %.3f) over %d checked values" % [max_mag, max_sat_mag, mag_checked])


static func _by_label(positions: Array) -> Dictionary:
	var out := {}
	for pos in positions:
		out[String(pos["label"])] = pos
	return out


static func _state_at(entry: Dictionary, key: String) -> Dictionary:
	return Planets.planet_state(key, float(entry["jd_utc"]), float(entry["lat_deg"]), float(entry["lon_deg"]))


## Named geometry situations from the discovery labels: Venus morning vs
## evening star vs unobservable conjunction, Mercury at a good elongation
## vs conjunction, Mars at opposition.
static func _label_checks(check: Callable, positions: Array) -> void:
	var by_label := _by_label(positions)
	var evening: Dictionary = by_label.get("venus_evening_star", {})
	if not evening.is_empty():
		var ref: Dictionary = (evening["derived"] as Dictionary)["venus"]
		var state := _state_at(evening, "venus")
		check.call(bool(ref["elongation_east"]) and float(ref["elongation_deg"]) > 40.0,
			"Reference Venus evening star is east at %.1f deg" % float(ref["elongation_deg"]))
		check.call(bool(state["elongation_east"]), "Model Venus evening star is east of the Sun (Večernice)")
		check.call(float(state["alt_deg"]) > 0.0, "Model Venus evening star is above the horizon (alt %.1f)" % float(state["alt_deg"]))
	var morning: Dictionary = by_label.get("venus_morning_star", {})
	if not morning.is_empty():
		var ref_m: Dictionary = (morning["derived"] as Dictionary)["venus"]
		var state_m := _state_at(morning, "venus")
		check.call(not bool(ref_m["elongation_east"]) and float(ref_m["elongation_deg"]) > 40.0,
			"Reference Venus morning star is west at %.1f deg" % float(ref_m["elongation_deg"]))
		check.call(not bool(state_m["elongation_east"]), "Model Venus morning star is west of the Sun (Jitřenka)")
		check.call(float(state_m["alt_deg"]) > 0.0, "Model Venus morning star is above the horizon (alt %.1f)" % float(state_m["alt_deg"]))
	var conj: Dictionary = by_label.get("venus_conjunction", {})
	if not conj.is_empty():
		var ref_c: Dictionary = (conj["derived"] as Dictionary)["venus"]
		var state_c := _state_at(conj, "venus")
		check.call(float(ref_c["elongation_deg"]) < 3.0, "Reference Venus conjunction elongation under 3 deg (%.2f)" % float(ref_c["elongation_deg"]))
		check.call(float(state_c["elongation_deg"]) < 3.5, "Model Venus at conjunction stays under 3.5 deg elongation (%.2f)" % float(state_c["elongation_deg"]))
		check.call(not bool(state_c["visible_estimate"]), "Model Venus at conjunction is not visible (solar glare)")
	var m_east: Dictionary = by_label.get("mercury_evening", {})
	if not m_east.is_empty():
		var ref_me: Dictionary = (m_east["derived"] as Dictionary)["mercury"]
		var state_me := _state_at(m_east, "mercury")
		check.call(float(ref_me["elongation_deg"]) > 18.0 and bool(ref_me["elongation_east"]),
			"Reference Mercury evening elongation %.1f deg east" % float(ref_me["elongation_deg"]))
		check.call(bool(state_me["elongation_east"]) and float(state_me["elongation_deg"]) > 15.0,
			"Model Mercury evening elongation is east and wide (%.1f deg)" % float(state_me["elongation_deg"]))
	var m_morn: Dictionary = by_label.get("mercury_morning", {})
	if not m_morn.is_empty():
		var state_mm := _state_at(m_morn, "mercury")
		check.call(not bool(state_mm["elongation_east"]) and float(state_mm["elongation_deg"]) > 15.0,
			"Model Mercury morning elongation is west and wide (%.1f deg)" % float(state_mm["elongation_deg"]))
		check.call(bool(state_mm["visible_estimate"]), "Model Mercury at western elongation is visible (alt %.1f)" % float(state_mm["alt_deg"]))
	var m_conj: Dictionary = by_label.get("mercury_conjunction", {})
	if not m_conj.is_empty():
		var ref_mc: Dictionary = (m_conj["derived"] as Dictionary)["mercury"]
		var state_mc := _state_at(m_conj, "mercury")
		check.call(float(ref_mc["elongation_deg"]) < 3.0, "Reference Mercury conjunction elongation under 3 deg (%.2f)" % float(ref_mc["elongation_deg"]))
		check.call(float(state_mc["elongation_deg"]) < 3.5 and not bool(state_mc["visible_estimate"]),
			"Model Mercury at conjunction is unobservable (elong %.2f)" % float(state_mc["elongation_deg"]))
	var opp: Dictionary = by_label.get("mars_opposition", {})
	if not opp.is_empty():
		var ref_o: Dictionary = (opp["derived"] as Dictionary)["mars"]
		var state_o := _state_at(opp, "mars")
		check.call(float(ref_o["elongation_deg"]) > 170.0, "Reference Mars opposition elongation %.1f deg" % float(ref_o["elongation_deg"]))
		check.call(float(state_o["elongation_deg"]) > 165.0, "Model Mars near opposition (elong %.1f)" % float(state_o["elongation_deg"]))
		check.call(float(state_o["phase_angle_deg"]) < 5.0, "Model Mars at opposition is nearly full (phase %.1f deg)" % float(state_o["phase_angle_deg"]))
	# Outer planets stay dim controls: never naked-eye bright.
	var control: Dictionary = by_label.get("outer_planets_control", {})
	if not control.is_empty():
		check.call(not bool(_state_at(control, "uranus")["naked_eye"]), "Uranus is flagged not naked-eye")
		check.call(not bool(_state_at(control, "neptune")["naked_eye"]), "Neptune is flagged not naked-eye")
		check.call(float(_state_at(control, "uranus")["vmag"]) > 5.0, "Uranus magnitude is telescope-faint (%.1f)" % float(_state_at(control, "uranus")["vmag"]))
		check.call(float(_state_at(control, "neptune")["vmag"]) > 6.5, "Neptune magnitude is telescope-faint (%.1f)" % float(_state_at(control, "neptune")["vmag"]))


## Mars retrograde: ecliptic longitude decreases across the four
## 10-day reference samples (both in the Horizons values and the model).
static func _retrograde_checks(check: Callable, positions: Array) -> void:
	var samples: Array = []
	for pos in positions:
		if String(pos["label"]).begins_with("mars_retrograde_"):
			samples.append(pos)
	samples.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["jd_utc"]) < float(b["jd_utc"]))
	check.call(samples.size() == 4, "Four Mars retrograde reference samples (got %d)" % samples.size())
	if samples.size() == 4:
		var ref_decreasing := true
		var model_decreasing := true
		var model_drop := 0.0
		for i in samples.size() - 1:
			var ref_a := float((samples[i]["planets"] as Dictionary)["mars"]["ecl_lon_deg"])
			var ref_b := float((samples[i + 1]["planets"] as Dictionary)["mars"]["ecl_lon_deg"])
			ref_decreasing = ref_decreasing and _angle_diff_deg(ref_b, ref_a) > 0.0 and fposmod(ref_b - ref_a + 180.0, 360.0) - 180.0 < 0.0
			var lon_a := float(_state_at(samples[i], "mars")["ecliptic_lon_deg"])
			var lon_b := float(_state_at(samples[i + 1], "mars")["ecliptic_lon_deg"])
			var step := fposmod(lon_b - lon_a + 180.0, 360.0) - 180.0
			model_decreasing = model_decreasing and step < 0.0
			model_drop += step
		check.call(ref_decreasing, "Horizons Mars longitude decreases over the retrograde samples")
		check.call(model_decreasing, "Model Mars longitude decreases over the retrograde samples")
		check.call(model_drop < -3.0, "Model Mars retrograde drop exceeds 3 deg over 30 days (%.1f deg)" % model_drop)
		print("Mars retrograde: model longitude drop %.1f deg over the 4 samples" % model_drop)


static func _api_checks(check: Callable) -> void:
	var jd := SkyMath.julian_date(2026, 7, 15, 20, 0, 0.0, 0)
	check.call(Planets.planet_state("pluto", jd, 49.0, 16.0).is_empty(), "Unknown body key returns an empty state")
	check.call(Planets.planet_state("earth", jd, 49.0, 16.0).is_empty(), "Earth is the origin, not a planet state")
	var five: Array = Planets.all_planets(jd, 49.0, 16.0)
	check.call(five.size() == 5, "all_planets defaults to the 5 naked-eye planets (got %d)" % five.size())
	var order_ok := five.size() == 5
	for i in mini(five.size(), 5):
		order_ok = order_ok and String(five[i]["body_key"]) == Planets.NAKED_EYE_PLANETS[i]
	check.call(order_ok, "all_planets order is Mercury..Saturn")
	var seven: Array = Planets.all_planets(jd, 49.0, 16.0, true)
	check.call(seven.size() == 7 and String(seven[5]["body_key"]) == "uranus" and String(seven[6]["body_key"]) == "neptune",
		"all_planets(include_outer) appends Uranus and Neptune")
	var venus: Dictionary = five[1]
	check.call(String(venus["id"]) == "planet:venus" and String(venus["kind"]) == "planet" and bool(venus["naked_eye"]),
		"Venus identity fields (id/kind/naked_eye)")
	check.call(absf((venus["dir"] as Vector3).length() - 1.0) < 1e-6, "Venus world dir is a unit vector")
	check.call(absf((venus["eq_dir_date"] as Vector3).length() - 1.0) < 1e-6, "Venus eq_dir_date is a unit vector")
	# World dir must equal the SkyMath basis route from eq_dir_date.
	var lst := SkyMath.lst_rad(jd, 16.0)
	var basis := SkyMath.celestial_to_world_basis(lst, deg_to_rad(49.0))
	var via_basis: Vector3 = basis * (venus["eq_dir_date"] as Vector3)
	check.call(rad_to_deg((venus["dir"] as Vector3).angle_to(via_basis)) < 1e-4, "Venus dir matches the celestial basis route")
	var altaz := SkyMath.world_dir_to_alt_az(venus["dir"])
	check.call(absf(rad_to_deg(altaz.x) - float(venus["alt_deg"])) < 1e-4
		and _angle_diff_deg(rad_to_deg(altaz.y), float(venus["az_deg"])) < 1e-3,
		"Venus alt/az round-trips through the world dir")
	# Heliocentric distance sanity per planet (near the known semi-major axes).
	var semi_major := {"mercury": 0.387, "venus": 0.723, "mars": 1.524, "jupiter": 5.203, "saturn": 9.537, "uranus": 19.19, "neptune": 30.07}
	for st in seven:
		var key := String(st["body_key"])
		check.call(absf(float(st["heliocentric_distance_au"]) - float(semi_major[key])) < 0.12 * float(semi_major[key]) + 0.05,
			"%s heliocentric distance near its orbit (%.3f AU)" % [key, float(st["heliocentric_distance_au"])])
	# Sun-data reuse: identical result through the precomputed Sun state.
	var sun_data: Dictionary = SunMoon.sun_state(jd, 49.0, 16.0)
	var via_sun: Dictionary = Planets.planet_state("venus", jd, 49.0, 16.0, sun_data)
	check.call(absf(float(via_sun["alt_deg"]) - float(venus["alt_deg"])) < 1e-9
		and absf(float(via_sun["vmag"]) - float(venus["vmag"])) < 1e-9,
		"Precomputed sun_data gives the identical Venus state")
	# Descriptor contract.
	var desc: Dictionary = Planets.sky_object_descriptor(venus)
	for key in ["id", "body_key", "kind", "naked_eye", "eq_dir_date", "dir", "alt_deg", "az_deg", "vmag", "color_rgb", "visible_estimate"]:
		check.call(desc.has(key), "Descriptor carries '%s'" % key)
	check.call(String(desc["id"]) == "planet:venus" and desc["eq_dir_date"] == venus["eq_dir_date"], "Descriptor mirrors the Venus state")
	check.call(Planets.sky_object_descriptor({}).is_empty(), "Descriptor of an empty state is empty")
	# Angular separation helper.
	var jupiter: Dictionary = five[3]
	var sep := Planets.angular_separation_deg(venus["dir"], jupiter["dir"])
	var sep_ref := rad_to_deg((venus["dir"] as Vector3).angle_to(jupiter["dir"]))
	check.call(absf(sep - sep_ref) < 1e-4, "Angular separation matches Vector3.angle_to (%.3f deg)" % sep)
	check.call(Planets.angular_separation_deg(Vector3.ZERO, Vector3.FORWARD) == 0.0, "Angular separation of a zero vector is 0")
	# Gentle natural tints: Venus cream (bright, warm-neutral), Mars
	# terracotta (red dominant), Uranus pale blue (blue dominant).
	var venus_color: Color = venus["color_rgb"]
	check.call(venus_color.r > 0.9 and venus_color.g > 0.85, "Venus tint is cream-white")
	var mars_color: Color = five[2]["color_rgb"]
	check.call(mars_color.r > mars_color.b and mars_color.g > mars_color.b, "Mars tint is warm terracotta")
	var uranus_color: Color = seven[5]["color_rgb"]
	check.call(uranus_color.b > uranus_color.r, "Uranus tint is pale blue")
	# Relative brightness on 2026-07-15 evening: Venus brightest, then
	# Jupiter, then Saturn/Mars world; Neptune faintest of all.
	var by_key := {}
	for st in seven:
		by_key[String(st["body_key"])] = st
	check.call(float(by_key["venus"]["vmag"]) < float(by_key["jupiter"]["vmag"]), "Venus outshines Jupiter")
	check.call(float(by_key["jupiter"]["vmag"]) < float(by_key["saturn"]["vmag"]), "Jupiter outshines Saturn")
	check.call(float(by_key["venus"]["vmag"]) == minf(minf(float(by_key["venus"]["vmag"]), float(by_key["jupiter"]["vmag"])), float(by_key["mars"]["vmag"])),
		"Venus is the brightest planet that evening")
	check.call(float(by_key["neptune"]["vmag"]) > float(by_key["uranus"]["vmag"]), "Neptune is fainter than Uranus")


## Review-round additions: refraction lifts low planets, Saturn's ring
## tilt moves its magnitude by tenths, and a western-longitude observer
## (-74 deg) gets the same basis-consistent alt/az as the home meridian.
static func _extra_checks(check: Callable) -> void:
	# Refraction near the horizon: scan 2026 for the lowest geometric
	# altitude at/above the horizon; the apparent altitude must sit
	# clearly above it (Bennett refraction grows toward the horizon).
	var jd0 := SkyMath.julian_date(2026, 1, 1, 0, 0, 0.0, 0)
	var best_alt := 999.0
	var best_app := 0.0
	var best_key := ""
	var lift_sum_ok := true
	for step in 1200:
		var jd := jd0 + float(step) * 0.1
		for st in Planets.all_planets(jd, 49.0, 16.0):
			var state: Dictionary = st
			var alt := float(state["alt_deg"])
			var app := float(state["alt_apparent_deg"])
			if alt > -0.5 and alt < 5.0 and app <= alt:
				lift_sum_ok = false
			if alt >= 0.05 and alt < best_alt:
				best_alt = alt
				best_app = app
				best_key = String(state["body_key"])
	check.call(not best_key.is_empty(), "Refraction scan found a planet grazing the horizon")
	check.call(best_app > best_alt + 0.15, "Refraction lifts %s at geometric alt %.2f to apparent %.2f (> +0.15 deg)" % [best_key, best_alt, best_app])
	check.call(lift_sum_ok, "Apparent altitude exceeds geometric altitude for every low planet in the scan")
	# Saturn's rings: edge-on in 2025 (faint) vs open in 2017/2032
	# (bright) at comparable geometry — the Schlyter ring term in the
	# VisualMagnitude port moves the magnitude by several tenths.
	var sat_2017: Dictionary = Planets.planet_state("saturn", SkyMath.julian_date(2017, 7, 15, 20, 0, 0.0, 0), 49.0, 16.0)
	var sat_2025: Dictionary = Planets.planet_state("saturn", SkyMath.julian_date(2025, 7, 15, 20, 0, 0.0, 0), 49.0, 16.0)
	var sat_2032: Dictionary = Planets.planet_state("saturn", SkyMath.julian_date(2032, 7, 15, 20, 0, 0.0, 0), 49.0, 16.0)
	check.call(float(sat_2025["vmag"]) > float(sat_2017["vmag"]) + 0.4,
		"Saturn edge-on 2025 (%.2f) is >0.4 mag fainter than open rings 2017 (%.2f)" % [float(sat_2025["vmag"]), float(sat_2017["vmag"])])
	check.call(float(sat_2025["vmag"]) > float(sat_2032["vmag"]) + 0.4,
		"Saturn edge-on 2025 (%.2f) is >0.4 mag fainter than open rings 2032 (%.2f)" % [float(sat_2025["vmag"]), float(sat_2032["vmag"])])
	# Western longitude (-74 deg, US East Coast): the world direction
	# must equal the SkyMath celestial-basis route from eq_dir_date
	# and alt/az must round-trip, exactly as at the home meridian.
	var jd_west := SkyMath.julian_date(2026, 7, 15, 20, 0, 0.0, 0)
	var west_basis := SkyMath.celestial_to_world_basis(SkyMath.lst_rad(jd_west, -74.0), deg_to_rad(40.7))
	var west_ok := true
	for st in Planets.all_planets(jd_west, 40.7, -74.0):
		var state_w: Dictionary = st
		var via_basis: Vector3 = west_basis * (state_w["eq_dir_date"] as Vector3)
		if rad_to_deg((state_w["dir"] as Vector3).angle_to(via_basis)) > 0.001:
			west_ok = false
		var altaz := SkyMath.world_dir_to_alt_az(state_w["dir"])
		if absf(rad_to_deg(altaz.x) - float(state_w["alt_deg"])) > 0.001 \
				or _angle_diff_deg(rad_to_deg(altaz.y), float(state_w["az_deg"])) > 0.001:
			west_ok = false
	check.call(west_ok, "Western observer (-74 deg) planet dirs match the celestial basis route with alt/az round-trip")





## Telescope model (IV-E1) against tools/astronomy/telescope_references.json
## (JPL Horizons DE441, fetched by fetch_planet_references.py --telescope).
## Task tolerances: Galilean-moon tangent-plane offset from Jupiter
## <= 0.01 deg (the IMCCE L1 theory behind Astronomy Engine's
## JupiterMoons is arcsecond-class, so this is a wide guard), Saturn
## ring latitude B and axis PA <= 0.2 deg, |B| <= 0.1 deg at the
## 2025-03-23 crossing, Jupiter axis PA <= 0.5 deg, Venus illuminated
## fraction <= 0.01 and angular diameter <= 2 %.
const MOON_OFFSET_TOL_DEG := 0.01
const RING_B_TOL_DEG := 0.2
const RING_PA_TOL_DEG := 0.2
const JUPITER_PA_TOL_DEG := 0.5
const DISC_ILLUM_TOL := 0.01
const DISC_DIAM_REL_TOL := 0.02


static func _telescope_checks(check: Callable) -> void:
	var file := FileAccess.open("res://tools/astronomy/telescope_references.json", FileAccess.READ)
	check.call(file != null, "Telescope Horizons references file is present")
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	check.call(parsed is Dictionary and (parsed as Dictionary).has("instants"), "Telescope references JSON parses with instants")
	if not (parsed is Dictionary):
		return
	var instants: Array = (parsed as Dictionary)["instants"]
	check.call(instants.size() >= 6, "Telescope references cover at least 6 instants (got %d)" % instants.size())
	var max_moon_err := 0.0
	var max_b_err := 0.0
	var max_sat_pa_err := 0.0
	var max_jup_pa_err := 0.0
	var max_venus_illum_err := 0.0
	var max_venus_diam_rel := 0.0
	var max_disc_diam_rel := 0.0
	var moon_values := 0
	for entry_v in instants:
		var entry: Dictionary = entry_v
		var jd := float(entry["jd_utc"])
		var lat := float(entry["lat_deg"])
		var lon := float(entry["lon_deg"])
		var label := String(entry["label"])
		var jupiter_data: Dictionary = Planets.planet_state("jupiter", jd, lat, lon)
		var jm: Dictionary = JupiterMoons.jupiter_moons(jd, lat, lon, jupiter_data)
		check.call((jm["moons"] as Array).size() == 4, "%s telescope model returns 4 Galilean moons" % label)
		var moons_ref: Dictionary = entry["moons"]
		for moon in jm["moons"]:
			var m: Dictionary = moon
			var key := String(m["body_key"])
			var ref: Dictionary = moons_ref[key]
			moon_values += 1
			var err_arcsec := sqrt(pow(float(m["offset_east_arcsec"]) - float(ref["offset_east_arcsec"]), 2.0)
				+ pow(float(m["offset_north_arcsec"]) - float(ref["offset_north_arcsec"]), 2.0))
			max_moon_err = maxf(max_moon_err, err_arcsec)
			check.call(err_arcsec / 3600.0 <= MOON_OFFSET_TOL_DEG,
				"%s %s offset from Jupiter within %.3f deg (err %.2f arcsec)" % [label, key, MOON_OFFSET_TOL_DEG, err_arcsec])
			check.call(String(m["horizons_id"]) == JupiterMoons.HORIZONS_IDS[key],
				"%s %s carries Horizons id %s" % [label, key, String(JupiterMoons.HORIZONS_IDS[key])])
			check.call(absf(float(m["separation_arcsec"]) - float(ref["separation_arcsec"])) / 3600.0 <= MOON_OFFSET_TOL_DEG,
				"%s %s separation matches Horizons (got %.1f want %.1f arcsec)" % [label, key, float(m["separation_arcsec"]), float(ref["separation_arcsec"])])
		# Disc geometry from the same instant/place.
		var saturn_data: Dictionary = Planets.planet_state("saturn", jd, lat, lon)
		var sat_disc: Dictionary = PlanetDisc.disc_state("saturn", jd, lat, lon, saturn_data)
		var sat_ref: Dictionary = entry["saturn"]
		var err_b := absf(float(sat_disc["ring_opening_deg"]) - float(sat_ref["ring_lat_centric_deg"]))
		max_b_err = maxf(max_b_err, err_b)
		check.call(err_b <= RING_B_TOL_DEG,
			"%s Saturn ring latitude B within %.2f deg of Horizons-derived centric B (err %.4f, got %.3f want %.3f)" % [label, RING_B_TOL_DEG, err_b, float(sat_disc["ring_opening_deg"]), float(sat_ref["ring_lat_centric_deg"])])
		var err_sat_pa := _angle_diff_deg(float(sat_disc["axis_pa_deg"]), float(sat_ref["np_ang_deg"]))
		max_sat_pa_err = maxf(max_sat_pa_err, err_sat_pa)
		check.call(err_sat_pa <= RING_PA_TOL_DEG,
			"%s Saturn axis PA within %.2f deg of Horizons NP.ang (err %.4f)" % [label, RING_PA_TOL_DEG, err_sat_pa])
		if label == "saturn_ring_crossing_2025_03_23":
			check.call(absf(float(sat_disc["ring_opening_deg"])) <= 0.1,
				"Saturn ring-plane crossing 2025-03-23: model |B| <= 0.1 deg (got %.4f)" % float(sat_disc["ring_opening_deg"]))
			check.call(absf(float(sat_ref["sub_lat_deg"])) <= 0.1,
				"Horizons planetodetic sub-latitude at the crossing is ~0 (got %.4f)" % float(sat_ref["sub_lat_deg"]))
		var jup_disc: Dictionary = PlanetDisc.disc_state("jupiter", jd, lat, lon, jupiter_data)
		var jup_ref: Dictionary = entry["jupiter"]
		var err_jup_pa := _angle_diff_deg(float(jup_disc["axis_pa_deg"]), float(jup_ref["np_ang_deg"]))
		max_jup_pa_err = maxf(max_jup_pa_err, err_jup_pa)
		check.call(err_jup_pa <= JUPITER_PA_TOL_DEG,
			"%s Jupiter axis PA within %.2f deg of Horizons NP.ang (err %.4f)" % [label, JUPITER_PA_TOL_DEG, err_jup_pa])
		for key in ["venus", "mercury", "mars", "uranus", "neptune"]:
			var disc: Dictionary = PlanetDisc.disc_state(key, jd, lat, lon)
			var ref_d: Dictionary = entry[key]
			var tag := "%s %s" % [label, key]
			check.call(not disc.is_empty(), "%s disc state computed" % tag)
			if key in ["uranus", "neptune"]:
				if ref_d["np_ang_deg"] != null:
					var err_pa_o := _angle_diff_deg(float(disc["axis_pa_deg"]), float(ref_d["np_ang_deg"]))
					check.call(err_pa_o <= JUPITER_PA_TOL_DEG,
						"%s axis PA within %.2f deg of Horizons NP.ang (err %.4f)" % [tag, JUPITER_PA_TOL_DEG, err_pa_o])
				if ref_d["pole_ra_deg"] != null:
					var err_pole := absf(float(disc["pole_ra_deg"]) - float(ref_d["pole_ra_deg"])) \
						+ absf(float(disc["pole_dec_deg"]) - float(ref_d["pole_dec_deg"]))
					check.call(err_pole <= 0.02,
						"%s pole RA/Dec within 0.02 deg (sum err %.5f, got %.4f/%.4f want %.4f/%.4f)" % [tag, err_pole, float(disc["pole_ra_deg"]), float(disc["pole_dec_deg"]), float(ref_d["pole_ra_deg"]), float(ref_d["pole_dec_deg"])])
			if key in ["uranus", "neptune"] and ref_d.get("apmag", null) != null:
				# Outer-planet magnitudes are held tighter than the
				# global 0.20 mag contract: Neptune uses the
				# time-dependent Mallama & Hilton Eq. 16 constant
				# (max fixture err ~0.015 mag after the fix, was 0.13).
				var vmag_o := float(Planets.planet_state(key, jd, lat, lon).get("vmag", 99.0))
				var err_mag_o := absf(vmag_o - float(ref_d["apmag"]))
				check.call(err_mag_o <= 0.05,
					"%s magnitude within 0.05 of Horizons APmag (err %.3f, got %.3f want %.3f)" % [tag, err_mag_o, vmag_o, float(ref_d["apmag"])])
			if ref_d["illu_pct"] != null:
				var err_illum := absf(float(disc["illuminated_fraction"]) - float(ref_d["illu_pct"]) / 100.0)
				if key == "venus":
					max_venus_illum_err = maxf(max_venus_illum_err, err_illum)
				check.call(err_illum <= DISC_ILLUM_TOL,
					"%s illuminated fraction within %.2f of Horizons Illu%% (err %.5f)" % [tag, DISC_ILLUM_TOL, err_illum])
			if ref_d["ang_diam_arcsec"] != null:
				var rel := absf(float(disc["angular_diameter_arcsec"]) - float(ref_d["ang_diam_arcsec"])) / float(ref_d["ang_diam_arcsec"])
				max_disc_diam_rel = maxf(max_disc_diam_rel, rel)
				if key == "venus":
					max_venus_diam_rel = maxf(max_venus_diam_rel, rel)
				check.call(rel <= DISC_DIAM_REL_TOL,
					"%s angular diameter within %.0f%% of Horizons Ang-diam (rel err %.4f%%)" % [tag, DISC_DIAM_REL_TOL * 100.0, rel * 100.0])
	print("Telescope vs Horizons: max moon offset err %.2f arcsec over %d values" % [max_moon_err, moon_values])
	print("Telescope discs: max Saturn B err %.4f deg, Saturn PA err %.4f deg, Jupiter PA err %.4f deg" % [max_b_err, max_sat_pa_err, max_jup_pa_err])
	print("Telescope Venus: max illuminated err %.5f, max diameter rel err %.4f%% (all discs %.4f%%)" % [max_venus_illum_err, max_venus_diam_rel * 100.0, max_disc_diam_rel * 100.0])
	_telescope_api_checks(check)


static func _telescope_api_checks(check: Callable) -> void:
	var jd := SkyMath.julian_date(2026, 7, 15, 20, 0, 0.0, 0)
	var jd_tt := SunMoon.jd_tt_from_utc(jd)
	check.call(JupiterMoons.jovicentric_position_au("titan", jd_tt) == Vector3.ZERO,
		"Unknown Jupiter moon returns a zero jovicentric vector")
	check.call(not PlanetDisc.disc_state("uranus", jd, 49.0, 16.0).is_empty()
		and not PlanetDisc.disc_state("neptune", jd, 49.0, 16.0).is_empty(),
		"Disc state computed for Uranus and Neptune (telescope covers all seven planets)")
	# Telescope asset manifest: outer-planet textures are listed with
	# source URL, CC BY 4.0 licence text and SHA-256, and load at the
	# derived size (512x256 downscale).
	var man_file := FileAccess.open("res://data/astronomy/telescope/TELESCOPE_MANIFEST.json", FileAccess.READ)
	check.call(man_file != null, "Telescope asset manifest is present")
	if man_file != null:
		var man: Variant = JSON.parse_string(man_file.get_as_text())
		var man_ok := man is Dictionary and str((man as Dictionary).get("planet_license", "")).contains("CC BY 4.0")
		check.call(man_ok, "Telescope manifest planet licence is CC BY 4.0")
		var man_files: Array = (man as Dictionary).get("files", []) if man is Dictionary else []
		for obody in ["uranus", "neptune"]:
			var oent: Dictionary = {}
			for fent in man_files:
				if str((fent as Dictionary).get("file", "")) == obody + ".png":
					oent = fent
			var osha := str(oent.get("png_sha256", ""))
			check.call(str(oent.get("source_url", "")).contains("2k_" + obody + ".jpg")
				and osha.length() == 64,
				"Manifest lists %s.png source and SHA-256" % obody)
			var img := Image.load_from_file("res://data/astronomy/telescope/" + obody + ".png")
			check.call(img != null and img.get_width() == 512 and img.get_height() == 256,
				"%s.png loads at 512x256" % obody)
	# No recordings exist for the outer planets yet: play() must stay
	# silent and must not even start a load.
	var voice := SkyVoice.new()
	voice.voice_enabled = true
	check.call(not voice.play("planet.uranus") and not voice.play("planet.neptune")
		and voice.load_requests == 0,
		"Missing outer-planet recordings stay silent with no load request")
	voice.free()
	check.call(PlanetDisc.disc_state("pluto", jd, 49.0, 16.0).is_empty(),
		"Disc state is empty for unknown bodies")
	# Jovicentric distances stay near the known semi-major axes.
	var jm: Dictionary = JupiterMoons.jupiter_moons(jd, 49.0, 16.0)
	var expected_au := {"io": 0.00282, "europa": 0.00449, "ganymede": 0.00716, "callisto": 0.01259}
	for moon in jm["moons"]:
		var m: Dictionary = moon
		var key := String(m["body_key"])
		check.call(absf(float(m["jovicentric_distance_au"]) - float(expected_au[key])) < 0.08 * float(expected_au[key]),
			"%s jovicentric distance near its orbit (%.5f AU)" % [key, float(m["jovicentric_distance_au"])])
		check.call(absf((m["dir"] as Vector3).length() - 1.0) < 1e-6,
			"%s world dir is a unit vector" % key)
	# Precomputed Jupiter centre gives the identical moon picture.
	var jm2: Dictionary = JupiterMoons.jupiter_moons(jd, 49.0, 16.0, Planets.planet_state("jupiter", jd, 49.0, 16.0))
	var identical := true
	for i in 4:
		var a: Dictionary = (jm["moons"] as Array)[i]
		var b: Dictionary = (jm2["moons"] as Array)[i]
		identical = identical and absf(float(a["offset_east_arcsec"]) - float(b["offset_east_arcsec"])) < 1e-9 \
			and absf(float(a["offset_north_arcsec"]) - float(b["offset_north_arcsec"])) < 1e-9
	check.call(identical, "Precomputed Jupiter centre gives identical moon offsets")
	# Transit and occultation both occur for Io over a few months.
	var jd0 := SkyMath.julian_date(2026, 1, 1, 0, 0, 0.0, 0)
	var io_front := 0
	var io_behind := 0
	for step in 365:
		var scan: Dictionary = JupiterMoons.jupiter_moons(jd0 + float(step) * 0.25, 49.0, 16.0)
		var io: Dictionary = (scan["moons"] as Array)[0]
		io_front += 1 if bool(io["in_front_of_disc"]) else 0
		io_behind += 1 if bool(io["behind_disc"]) else 0
	check.call(io_front >= 1, "Io transits Jupiter's disc during the scan (samples %d)" % io_front)
	check.call(io_behind >= 1, "Io is occulted by Jupiter during the scan (samples %d)" % io_behind)
	# Disc API: axis/bright-limb angles stay in [0, 360) for all five.
	for key in PlanetDisc.DISC_BODIES:
		var disc: Dictionary = PlanetDisc.disc_state(key, jd, 49.0, 16.0)
		check.call(float(disc["axis_pa_deg"]) >= 0.0 and float(disc["axis_pa_deg"]) < 360.0,
			"%s axis PA in [0, 360) (%.2f)" % [key, float(disc["axis_pa_deg"])])
		check.call(float(disc["bright_limb_pa_deg"]) >= 0.0 and float(disc["bright_limb_pa_deg"]) < 360.0,
			"%s bright-limb PA in [0, 360) (%.2f)" % [key, float(disc["bright_limb_pa_deg"])])
		check.call(float(disc["pole_pa_deg"]) == float(disc["axis_pa_deg"]),
			"%s pole PA aliases the axis PA" % key)
	# Saturn ring keys and the sign flip of B across the 2025 crossing.
	var sat: Dictionary = PlanetDisc.disc_state("saturn", jd, 49.0, 16.0)
	for rkey in ["ring_opening_deg", "ring_axis_pa_deg", "ring_outer_radius_km", "ring_outer_ratio", "ring_outer_angular_diameter_deg"]:
		check.call(sat.has(rkey), "Saturn disc carries '%s'" % rkey)
	check.call(absf(float(sat["ring_outer_ratio"]) - 136775.0 / 60268.0) < 1.0e-9,
		"Saturn ring outer ratio is 136775 km / equatorial radius (%.4f)" % float(sat["ring_outer_ratio"]))
	var sat_2017: Dictionary = PlanetDisc.disc_state("saturn", SkyMath.julian_date(2017, 7, 15, 20, 0, 0.0, 0), 49.0, 16.0)
	check.call(float(sat_2017["ring_opening_deg"]) > 15.0,
		"Saturn B positive and wide open in 2017 (%.2f deg)" % float(sat_2017["ring_opening_deg"]))
	check.call(float(sat["ring_opening_deg"]) < -5.0,
		"Saturn B negative after the 2025 crossing (%.2f deg)" % float(sat["ring_opening_deg"]))

