extends RefCounted
## Astronomical-sky model checks: Julian dates, sidereal time, precession,
## star positions against the independent Python references in
## tools/astronomy/references.json (Meeus formulas, JPL Horizons-checked),
## catalog loading and preference round-trips. Headless, offline, no
## user:// storage: preferences use a cache temp folder only.

const SkyMath := preload("res://scripts/astronomy/sky_math.gd")
const StarCatalog := preload("res://scripts/astronomy/star_catalog.gd")
const SkyTime := preload("res://scripts/astronomy/sky_time.gd")
const SkyState := preload("res://scripts/astronomy/sky_state.gd")
const GraphicsSettings := preload("res://scripts/view3d/graphics_settings.gd")
const AstronomicalSky := preload("res://scripts/view3d/astronomical_sky.gd")
const SunMoon := preload("res://scripts/astronomy/sun_moon.gd")
const Scenery := preload("res://scripts/view3d/scenery.gd")
const LampLighting := preload("res://scripts/view3d/lamp_lighting.gd")
const StaticLampLight := preload("res://scripts/view3d/static_lamp_light.gd")
const ChristmasModels := preload("res://scripts/view3d/christmas_models.gd")
const WorldState := preload("res://scripts/world_state.gd")
const DayPalette2D := preload("res://scripts/day_palette_2d.gd")
const DayLight := preload("res://scripts/astronomy/day_light.gd")
const SkyDateBar := preload("res://scripts/view3d/sky_date_bar.gd")
const MainScript := preload("res://scripts/main.gd")

const TOL_DEG := 0.1
# Independent references (tools/astronomy/verify_references.py output):
# [label, year, month, day, hour, minute, utc_offset, expected JD,
#  {star name: [hr, alt_deg, az_deg]}]
const REFERENCES := [
	["spring", 2026, 4, 15, 22, 30, 120, 2461146.3541666665, {
		"Polaris": [424, 48.6746, 359.1853], "Sirius": [2491, 2.2232, 241.0432],
		"Vega": [7001, 16.3748, 48.8815], "Betelgeuse": [2061, 13.2132, 266.0904],
		"Deneb": [7924, 9.7146, 25.3525], "Altair": [7557, -17.679, 52.0346],
		"Arcturus": [5340, 42.1931, 111.7745], "Dubhe": [4301, 77.374, 357.441]}],
	["summer", 2026, 7, 15, 22, 30, 120, 2461237.3541666665, {
		"Polaris": [424, 48.4596, 0.4799], "Sirius": [2491, -52.1543, 319.89],
		"Vega": [7001, 71.1099, 114.2846], "Betelgeuse": [2061, -32.6263, 345.8913],
		"Deneb": [7924, 54.2966, 75.0342], "Altair": [7557, 37.4282, 125.6074],
		"Arcturus": [5340, 44.4376, 244.477], "Dubhe": [4301, 41.2396, 320.7807]}],
	["autumn", 2026, 10, 15, 22, 30, 120, 2461329.3541666665, {
		"Polaris": [424, 49.3203, 0.8213], "Sirius": [2491, -28.0341, 83.3971],
		"Vega": [7001, 41.3749, 285.0532], "Betelgeuse": [2061, -1.7098, 76.6441],
		"Deneb": [7924, 64.657, 276.0645], "Altair": [7557, 32.3445, 243.3732],
		"Arcturus": [5340, -10.4635, 315.9388], "Dubhe": [4301, 20.613, 0.7833]}],
	["winter", 2026, 1, 15, 22, 30, 60, 2461056.3958333335, {
		"Polaris": [424, 49.4233, 359.2895], "Sirius": [2491, 23.8964, 171.896],
		"Vega": [7001, -2.0524, 355.628], "Betelgeuse": [2061, 48.2213, 187.0012],
		"Deneb": [7924, 9.6603, 334.7719], "Altair": [7557, -28.2985, 332.6572],
		"Arcturus": [5340, -3.8469, 54.8096], "Dubhe": [4301, 49.2714, 44.0224],
		"Mintaka": [1852, 39.8915, 193.7507]}],
]


static func run(check: Callable) -> void:
	_jd_checks(check)
	var catalog = StarCatalog.new()
	check.call(catalog.load_catalog(), "HYG catalog loads from res:// (offline)")
	_catalog_checks(check, catalog)
	_faint_catalog_checks(check, catalog)
	_reference_checks(check, catalog)
	_orientation_checks(check, catalog)
	_time_checks(check)
	_renderer_checks(check, catalog)
	_body_checks(check)
	_moon_dark_checks(check)
	_glint_checks(check)
	_night_lights_checks(check)
	_preference_checks(check)
	_palette_checks(check)
	_daylight_checks(check)
	_night_floor_checks(check)
	_review_checks(check)
	_dst_offset_checks(check)
	_jump_delivery_checks(check)
	_sky_date_checks(check)
	_cli_override_checks(check)


## An accepted `--sky-time-mode=` / `--sky-datetime=` CLI override must be
## detected exactly like `SkyState.apply_cli_arguments` accepts it, so a
## fresh install never overrides an explicit CLI sky choice with "Teď".
static func _cli_override_checks(check: Callable) -> void:
	check.call(MainScript._has_sky_time_cli_override(PackedStringArray(["--sky-time-mode=game"])), "--sky-time-mode=game counts as a CLI sky override")
	check.call(MainScript._has_sky_time_cli_override(PackedStringArray(["--sky-time-mode=real_date_game_time"])), "--sky-time-mode=real_date_game_time counts as a CLI sky override")
	check.call(not MainScript._has_sky_time_cli_override(PackedStringArray(["--sky-time-mode=bogus"])), "An unknown --sky-time-mode value is not an accepted override")
	check.call(MainScript._has_sky_time_cli_override(PackedStringArray(["--sky-datetime=2026-01-02T03:04:05"])), "A parseable --sky-datetime counts as a CLI sky override")
	check.call(not MainScript._has_sky_time_cli_override(PackedStringArray(["--sky-datetime=garbage"])), "An invalid --sky-datetime is not an accepted override")
	check.call(not MainScript._has_sky_time_cli_override(PackedStringArray()), "No CLI args means no sky override")
	check.call(not MainScript._has_sky_time_cli_override(PackedStringArray(["--season=summer"])), "Unrelated CLI args are not a sky override")


static func _altaz_deg(jd_utc: float, ref: Array, catalog, lat := 49.0, lon := 16.0) -> Vector2:
	var basis := SkyMath.j2000_to_world_basis(jd_utc, lat, lon, true)
	return _altaz_of_basis(basis, catalog, int(ref[0]))


static func _altaz_of_basis(basis: Basis, catalog, hr_id: int) -> Vector2:
	var index: int = catalog.find_by_hr(hr_id)
	var altaz := SkyMath.world_dir_to_alt_az(basis * catalog.vectors[index])
	return Vector2(rad_to_deg(altaz.x), rad_to_deg(altaz.y))


static func _az_diff(a: float, b: float) -> float:
	return absf(fposmod(a - b + 180.0, 360.0) - 180.0)


static func _jd_checks(check: Callable) -> void:
	check.call(absf(SkyMath.julian_date(2000, 1, 1, 12, 0, 0.0, 0) - 2451545.0) < 1e-9, "JD of 2000-01-01 12:00 UTC is 2451545.0")
	check.call(absf(SkyMath.julian_date(1970, 1, 1, 0, 0, 0.0, 0) - 2440587.5) < 1e-9, "JD of the Unix epoch is 2440587.5")
	check.call(absf(SkyMath.unix_from_calendar(2000, 1, 1, 12, 0, 0.0, 0) - 946728000.0) < 0.001, "Unix time of J2000 noon")
	check.call(absf(rad_to_deg(SkyMath.gmst_rad(2451545.0)) - 280.46061837) < 1e-6, "GMST at J2000.0 matches the tabulated value")
	# Fixed IAU 1982 GMST (ERFA gmst82 form) values away from J2000, from
	# the independent Meeus ch. 12 evaluation in verify_references.py
	# (whose whole JD/GMST/horizontal chain the JPL Horizons Sun check
	# confirms to 0.007 deg): JD 2460000.5 -> 154.60194482 deg.
	check.call(absf(rad_to_deg(SkyMath.gmst_rad(2460000.5)) - 154.60194482) < 1e-6, "GMST82 at JD 2460000.5 matches the independent value")
	check.call(absf(rad_to_deg(SkyMath.gmst_rad(2461237.3541666665)) - 241.20400316) < 1e-6, "GMST82 at the summer capture instant matches the independent value")
	# The same instant in CET, CEST, UTC and a negative zone is one JD.
	var cest := SkyMath.julian_date(2026, 7, 15, 22, 30, 0.0, 120)
	check.call(absf(cest - SkyMath.julian_date(2026, 7, 15, 20, 30, 0.0, 0)) < 1e-9, "CEST and UTC spellings give the same JD")
	check.call(absf(cest - SkyMath.julian_date(2026, 7, 15, 15, 30, 0.0, -300)) < 1e-9, "Negative UTC offset gives the same JD")
	# Midnight, year-end and leap-year crossings stay continuous.
	var before_midnight := SkyMath.julian_date(2026, 12, 31, 23, 59, 0.0, 60)
	var after_midnight := SkyMath.julian_date(2027, 1, 1, 0, 1, 0.0, 60)
	check.call(absf(after_midnight - before_midnight - 2.0 / 1440.0) < 1e-9, "JD crosses 31.12. -> 1.1. without a jump")
	check.call(absf(SkyMath.julian_date(2028, 3, 1, 0, 0, 0.0, 0) - SkyMath.julian_date(2028, 2, 28, 0, 0, 0.0, 0) - 2.0) < 1e-9, "Leap year 2028 has 29 February")
	check.call(absf(SkyMath.julian_date(2026, 3, 1, 0, 0, 0.0, 0) - SkyMath.julian_date(2026, 2, 28, 0, 0, 0.0, 0) - 1.0) < 1e-9, "Common year 2026 February has 28 days")
	var fields := SkyMath.calendar_from_julian_date(SkyMath.julian_date(2026, 12, 31, 23, 30, 15.0, 60) + 120.0 / 1440.0)
	check.call(int(fields["year"]) == 2027 and int(fields["month"]) == 1 and int(fields["day"]) == 1 and int(fields["hour"]) == 0, "Calendar inverse crosses into the new year: %s" % fields)
	# EU daylight-saving boundaries (last Sundays of March and October).
	check.call(SkyTime.eu_dst_offset_minutes(2026, 1, 15) == 60, "EU winter offset is CET (+60)")
	check.call(SkyTime.eu_dst_offset_minutes(2026, 7, 15) == 120, "EU summer offset is CEST (+120)")
	check.call(SkyTime.eu_dst_offset_minutes(2026, 3, 28) == 60 and SkyTime.eu_dst_offset_minutes(2026, 3, 29) == 120, "EU DST starts on the last Sunday of March 2026")
	check.call(SkyTime.eu_dst_offset_minutes(2026, 10, 24) == 120 and SkyTime.eu_dst_offset_minutes(2026, 10, 25) == 60, "EU DST ends on the last Sunday of October 2026")


static func _catalog_checks(check: Callable, catalog) -> void:
	check.call(catalog.star_count() == 5070, "Catalog holds 5070 stars with Vmag <= 6.0 (got %d)" % catalog.star_count())
	check.call(catalog.count_below(5.505) == 2865, "Stars with Vmag <= 5.5 form a 2865-star prefix")
	check.call(catalog.count_below(4.805) == 1295, "Stars with Vmag <= 4.8 form a 1295-star prefix")
	var sorted := true
	for i in range(0, catalog.star_count() - 1, 137):
		sorted = sorted and catalog.magnitudes[i] <= catalog.magnitudes[i + 1]
	check.call(sorted and absf(catalog.magnitudes[0] + 1.44) < 0.001, "Catalog is sorted by Vmag ascending, brightest first")
	var sirius: int = catalog.find_by_hr(2491)
	check.call(sirius == 0 and absf(catalog.magnitudes[sirius] + 1.44) < 0.001 and absf(catalog.bv_values[sirius] - 0.009) < 0.002, "HR 2491 is Sirius, the brightest star")
	for hr_id in [424, 7001, 2061, 1713, 7924, 7557, 5340, 4301, 5191, 1708, 3982, 1457, 1852]:
		check.call(catalog.find_by_hr(hr_id) >= 0, "Control star HR %d is in the catalog" % hr_id)
	# Mintaka (HR 1852, delta Ori) sits just south of the equator: dec -0.299 deg.
	var mintaka_vec: Vector3 = catalog.vectors[catalog.find_by_hr(1852)]
	check.call(absf(rad_to_deg(asin(clampf(mintaka_vec.z, -1.0, 1.0))) + 0.2991) < 0.001, "Mintaka J2000 declination is -00 17 57")
	check.call(catalog.find_by_hr(99999) == -1, "Unknown HR id is not found")
	var polaris_vec: Vector3 = catalog.vectors[catalog.find_by_hr(424)]
	check.call(absf(rad_to_deg(asin(clampf(polaris_vec.z, -1.0, 1.0))) - 89.2642) < 0.01, "Polaris J2000 declination is +89.26 deg")
	var broken = StarCatalog.new()
	check.call(not broken.load_catalog("res://data/astronomy/does-not-exist.bin"), "A missing catalog file fails cleanly")
	# B-V colours run blue-white to orange-red.
	check.call(SkyMath.bv_to_color(-0.2).b > SkyMath.bv_to_color(-0.2).r, "Blue stars (B-V < 0) are blue-white")
	var betelgeuse_color := SkyMath.bv_to_color(1.85)
	check.call(betelgeuse_color.r > betelgeuse_color.g and betelgeuse_color.g > betelgeuse_color.b, "Red stars (B-V > 1.2) are orange-red")
	var neutral := SkyMath.bv_to_color(0.45)
	check.call(maxf(neutral.r, maxf(neutral.g, neutral.b)) - minf(neutral.r, minf(neutral.g, neutral.b)) < 0.3, "The 0.45 fallback colour stays near-neutral warm")


## Telescope faint supplement (IV-E1): hyg_faint_stars.bin holds only
## 6.0 < mag <= 8.0 in the same AST1 format (36415 stars, 582656 bytes;
## build_star_catalog.py --min-mag 6.0 --max-mag 8.0). The cone query is
## cross-checked against a brute-force linear scan, and the Pleiades
## counts must match HYG: within 1 deg of M45 (RA 56.85 deg,
## Dec +24.117 deg J2000) there are 11 stars with mag <= 6.0 and 24 with
## mag <= 8.0 (13 from the faint supplement).
static func _cone_brute_count(catalog, center: Vector3, radius_deg: float, max_mag: float) -> int:
	var limit: int = catalog.count_below(max_mag)
	var cos_radius := cos(deg_to_rad(radius_deg))
	var unit := center.normalized()
	var found := 0
	for i in limit:
		if catalog.vectors[i].dot(unit) >= cos_radius - 1.0e-9:
			found += 1
	return found


static func _faint_catalog_checks(check: Callable, catalog) -> void:
	var faint = StarCatalog.new()
	check.call(faint.load_catalog(StarCatalog.FAINT_PATH), "Faint HYG supplement loads from res:// (offline)")
	check.call(faint.star_count() == 36415, "Faint supplement holds 36415 stars with 6.0 < mag <= 8.0 (got %d)" % faint.star_count())
	if faint.star_count() == 0:
		return
	check.call(float(faint.magnitudes[0]) > 6.0 and float(faint.magnitudes[0]) < 6.05,
		"Faint supplement starts just above mag 6.0 (first %.2f)" % float(faint.magnitudes[0]))
	check.call(absf(float(faint.magnitudes[faint.star_count() - 1]) - 8.0) < 0.001,
		"Faint supplement ends at mag 8.0 (last %.2f)" % float(faint.magnitudes[faint.star_count() - 1]))
	var sorted_ok := true
	for i in range(0, faint.star_count() - 1, 149):
		sorted_ok = sorted_ok and faint.magnitudes[i] <= faint.magnitudes[i + 1]
	check.call(sorted_ok, "Faint supplement is sorted by Vmag ascending")
	check.call(faint.count_below(6.0) == 0, "Faint supplement has no star at mag <= 6.0 (no overlap with the bright catalog)")
	# Pleiades: bright 11 + faint 13 = 24 within 1 deg of M45 at mag <= 8.
	var m45 := SkyMath.j2000_unit_vector(deg_to_rad(56.85), deg_to_rad(24.117))
	var bright_in: PackedInt32Array = catalog.stars_in_cone(m45, 1.0, 8.0)
	var faint_in: PackedInt32Array = faint.stars_in_cone(m45, 1.0, 8.0)
	check.call(bright_in.size() == 11, "Pleiades: 11 bright-catalog stars within 1 deg of M45 (got %d)" % bright_in.size())
	check.call(faint_in.size() == 13, "Pleiades: 13 faint-supplement stars within 1 deg of M45 (got %d)" % faint_in.size())
	check.call(bright_in.size() + faint_in.size() == 24,
		"Pleiades: 24 stars with mag <= 8.0 within 1 deg of M45, matching HYG (got %d)" % (bright_in.size() + faint_in.size()))
	print("Pleiades cone: bright %d + faint %d = %d stars mag<=8 within 1 deg of M45" % [bright_in.size(), faint_in.size(), bright_in.size() + faint_in.size()])
	# Grid cone must equal the brute-force scan (pruning loses nothing):
	# Pleiades cone, a polar cone and an RA-wrapping cone.
	check.call(faint_in.size() == _cone_brute_count(faint, m45, 1.0, 8.0),
		"Faint cone at M45 matches the brute-force scan")
	check.call(bright_in.size() == _cone_brute_count(catalog, m45, 1.0, 8.0),
		"Bright cone at M45 matches the brute-force scan")
	var north_pole := Vector3(0, 0, 1)
	var polar: PackedInt32Array = catalog.stars_in_cone(north_pole, 2.0, 6.0)
	check.call(polar.size() == _cone_brute_count(catalog, north_pole, 2.0, 6.0) and polar.size() >= 1,
		"Polar cone matches the brute-force scan and contains Polaris (got %d)" % polar.size())
	var wrap_center := SkyMath.j2000_unit_vector(deg_to_rad(359.9), deg_to_rad(0.0))
	var wrapped: PackedInt32Array = faint.stars_in_cone(wrap_center, 2.0, 8.0)
	check.call(wrapped.size() == _cone_brute_count(faint, wrap_center, 2.0, 8.0),
		"RA-wrapping cone matches the brute-force scan (got %d)" % wrapped.size())
	# Magnitude limit inside the cone and degenerate inputs.
	check.call(faint.stars_in_cone(m45, 1.0, 6.5).size() == _cone_brute_count(faint, m45, 1.0, 6.5),
		"Cone with mag limit 6.5 matches the brute-force scan")
	check.call(faint.stars_in_cone(m45, 1.0, 6.5).size() < faint_in.size(),
		"Cone mag limit 6.5 keeps fewer Pleiades stars than 8.0")
	check.call(faint.stars_in_cone(m45, 0.0, 8.0).size() == 0, "Zero-radius cone is empty")
	var unloaded = StarCatalog.new()
	check.call(unloaded.stars_in_cone(m45, 1.0, 8.0).size() == 0, "Cone on an unloaded catalog is empty")


static func _reference_checks(check: Callable, catalog) -> void:
	for ref in REFERENCES:
		var jd := SkyMath.julian_date(ref[1], ref[2], ref[3], ref[4], ref[5], 0.0, ref[6])
		check.call(absf(jd - ref[7]) < 1e-6, "%s JD matches the independent reference" % ref[0])
		for star_name in ref[8]:
			var expected: Array = ref[8][star_name]
			var actual := _altaz_deg(jd, expected, catalog)
			check.call(absf(actual.x - expected[1]) < TOL_DEG and _az_diff(actual.y, expected[2]) < TOL_DEG,
				"%s %s alt/az matches independent Meeus reference (got %.2f/%.2f, want %.2f/%.2f)" % [ref[0], star_name, actual.x, actual.y, expected[1], expected[2]])
	# Seasons really differ: Vega culminates high in summer, is gone in winter.
	var winter_vega := _altaz_deg(SkyMath.julian_date(2026, 1, 15, 22, 30, 0.0, 60), [7001], catalog)
	var summer_vega := _altaz_deg(SkyMath.julian_date(2026, 7, 15, 22, 30, 0.0, 120), [7001], catalog)
	check.call(winter_vega.x < 0.0 and summer_vega.x > 60.0, "Vega is below the horizon on a winter night and high on a summer night")
	# Constellation geometry: Dubhe-Merak keep their catalog separation.
	var dubhe: int = catalog.find_by_hr(4301)
	var merak: int = catalog.find_by_hr(4295)
	var catalog_sep := rad_to_deg(catalog.vectors[dubhe].angle_to(catalog.vectors[merak]))
	check.call(catalog_sep > 5.2 and catalog_sep < 5.7, "Dubhe-Merak separation is about 5.4 deg (got %.2f)" % catalog_sep)
	var basis := SkyMath.j2000_to_world_basis(SkyMath.julian_date(2026, 1, 15, 22, 30, 0.0, 60), 49.0, 16.0, true)
	var world_sep := rad_to_deg((basis * catalog.vectors[dubhe]).angle_to(basis * catalog.vectors[merak]))
	check.call(absf(world_sep - catalog_sep) < 0.001, "The sky Basis preserves constellation separations")
	# Precession matters: Polaris stands closer to the pole in 2026 than J2000.
	var precessed: Vector3 = SkyMath.precession_matrix_j2000_to_date(SkyMath.julian_date(2026, 7, 15, 12, 0, 0.0, 0)) * polaris_vector(catalog)
	check.call(rad_to_deg(asin(clampf(precessed.z, -1.0, 1.0))) > 89.30 and rad_to_deg(asin(clampf(precessed.z, -1.0, 1.0))) < 89.44, "Precession moves Polaris to dec about +89.37 deg in 2026")


static func polaris_vector(catalog) -> Vector3:
	return catalog.vectors[catalog.find_by_hr(424)]


static func _orientation_checks(check: Callable, catalog) -> void:
	var jd := SkyMath.julian_date(2026, 7, 15, 22, 30, 0.0, 120)
	var basis := SkyMath.j2000_to_world_basis(jd, 49.0, 16.0, true)
	check.call(absf(basis.determinant() - 1.0) < 1e-6, "Celestial-to-world Basis is right-handed (det = +1)")
	check.call(absf(basis.x.dot(basis.y)) < 1e-9 and absf(basis.x.dot(basis.z)) < 1e-9 and absf(basis.y.dot(basis.z)) < 1e-9, "Celestial-to-world Basis is orthonormal")
	# The north celestial pole stands due north at altitude = latitude.
	var pole := SkyMath.celestial_to_world_basis(1.234, deg_to_rad(49.0)) * Vector3(0, 0, 1)
	var pole_altaz := SkyMath.world_dir_to_alt_az(pole)
	check.call(absf(rad_to_deg(pole_altaz.x) - 49.0) < 1e-3 and _az_diff(rad_to_deg(pole_altaz.y), 0.0) < 1e-3, "North celestial pole is at alt = latitude, az = 0 (north, -Z)")
	# Polaris stays near the pole position all night and year.
	for ref in REFERENCES:
		var ref_jd := SkyMath.julian_date(ref[1], ref[2], ref[3], ref[4], ref[5], 0.0, ref[6])
		var altaz := _altaz_deg(ref_jd, [424], catalog)
		check.call(absf(altaz.x - 49.0) < 1.5 and _az_diff(altaz.y, 0.0) < 2.0, "Polaris stands at about 49 deg in the north (%s: %.2f/%.2f)" % [ref[0], altaz.x, altaz.y])
	# Equatorial <-> horizontal conversions agree with the Basis route.
	var ra := deg_to_rad(101.287083)
	var dec := deg_to_rad(-16.716111)
	var lst := SkyMath.lst_rad(jd, 16.0)
	var via_formulas := SkyMath.equatorial_to_horizontal(ra, dec, lst, deg_to_rad(49.0))
	var via_basis := SkyMath.world_dir_to_alt_az(SkyMath.celestial_to_world_basis(lst, deg_to_rad(49.0)) * SkyMath.j2000_unit_vector(ra, dec))
	check.call(absf(via_formulas.x - via_basis.x) < 1e-5 and _az_diff(rad_to_deg(via_formulas.y), rad_to_deg(via_basis.y)) < 1e-3, "Equatorial-to-horizontal formulas match the Basis route")
	var round_trip := SkyMath.world_dir_to_alt_az(SkyMath.horizontal_to_world_dir(via_formulas.x, via_formulas.y))
	check.call(absf(round_trip.x - via_formulas.x) < 1e-5 and absf(round_trip.y - via_formulas.y) < 1e-5, "Horizontal conversions round-trip")
	# Other latitudes: equator, north pole, southern hemisphere.
	var equator_polaris := _altaz_deg(jd, [424], catalog, 0.0, 16.0)
	check.call(absf(equator_polaris.x) < 1.5, "At the equator Polaris stands on the northern horizon (alt %.2f)" % equator_polaris.x)
	var pole_polaris := _altaz_deg(jd, [424], catalog, 90.0, 16.0)
	check.call(pole_polaris.x > 88.0, "At the north pole Polaris stands near the zenith (alt %.2f)" % pole_polaris.x)
	var south_polaris := _altaz_deg(jd, [424], catalog, -33.9, 16.0)
	check.call(absf(south_polaris.x + 33.3) < 1.5 and south_polaris.x < 0.0, "At 33.9S Polaris is below the horizon (alt %.2f)" % south_polaris.x)
	# Stars circle Polaris counter-clockwise while facing north: the
	# position angle of Dubhe around the pole grows steadily.
	var start_jd := SkyMath.julian_date(2026, 1, 15, 20, 30, 0.0, 60)
	var previous_angle := 0.0
	var net_turn := 0.0
	var monotonic := true
	for step in 25:
		var sample_jd := start_jd + float(step) * 600.0 / 86400.0
		var sample_basis := SkyMath.j2000_to_world_basis(sample_jd, 49.0, 16.0, true)
		var pole_dir: Vector3 = sample_basis * polaris_vector(catalog)
		var dubhe_dir: Vector3 = sample_basis * catalog.vectors[catalog.find_by_hr(4301)]
		var fwd := pole_dir.normalized()
		var right := fwd.cross(Vector3.UP).normalized()
		var up := right.cross(fwd).normalized()
		var rel := dubhe_dir - pole_dir
		var angle := rad_to_deg(atan2(rel.dot(up), rel.dot(right)))
		if step > 0:
			var delta := fposmod(angle - previous_angle + 180.0, 360.0) - 180.0
			monotonic = monotonic and delta > -0.5
			net_turn += delta
		previous_angle = angle
	check.call(monotonic and net_turn > 20.0, "Dubhe circles Polaris counter-clockwise facing north (net %.1f deg in 4 h)" % net_turn)
	# Smooth motion: one minute of sidereal time moves a star about 0.25 deg.
	var vega_index: int = catalog.find_by_hr(7001)
	var step_a: Vector3 = basis * catalog.vectors[vega_index]
	var step_b: Vector3 = SkyMath.j2000_to_world_basis(jd + 60.0 / 86400.0, 49.0, 16.0, true) * catalog.vectors[vega_index]
	var minute_move := rad_to_deg(step_a.angle_to(step_b))
	check.call(minute_move > 0.1 and minute_move < 0.5, "One minute moves Vega smoothly by %.3f deg" % minute_move)
	# Deterministic: identical inputs reproduce the identical Basis.
	check.call(SkyMath.j2000_to_world_basis(jd, 49.0, 16.0, true) == basis, "Same instant and place reproduce the same sky Basis")
	# Precession on/off differs for real stars by 2026.
	var no_prec := SkyMath.j2000_to_world_basis(jd, 49.0, 16.0, false)
	var with_prec_altaz := _altaz_of_basis(basis, catalog, 2491)
	var no_prec_altaz := _altaz_of_basis(no_prec, catalog, 2491)
	check.call(Vector2(absf(with_prec_altaz.x - no_prec_altaz.x), _az_diff(with_prec_altaz.y, no_prec_altaz.y)).length() > 0.02, "Precession measurably moves Sirius by 2026")


static func _time_checks(check: Callable) -> void:
	var state = SkyState.new()
	check.call(state.sky_mode == "astronomical" and state.style_preset == "storybook", "Default sky mode is astronomical with the storybook style")
	check.call(state.latitude_deg == 49.0 and state.longitude_deg == 16.0 and state.utc_offset_minutes == 60, "Default virtual place is 49N 16E at CET (+60)")
	state.sky_mode = "classic"
	check.call(not state.is_astronomical(), "Classic mode disables the astronomical sky")
	# Custom mode is deterministic and crosses the year end cleanly.
	state.sky_mode = "astronomical"
	state.set_custom_datetime(2026, 12, 31, 23, 30, 0.0, 60)
	var jd_custom := state.resolve_jd_utc()
	var crossed := SkyMath.calendar_from_julian_date(jd_custom + 3600.0 / 86400.0 + 60.0 / 1440.0)
	check.call(int(crossed["year"]) == 2027 and int(crossed["month"]) == 1 and int(crossed["day"]) == 1 and int(crossed["hour"]) == 0, "Custom time flows across 31.12. -> 1.1. (got %s)" % crossed)
	check.call(state.resolve_jd_utc() == jd_custom, "Custom mode repeats the same JD deterministically")
	# Game mode: mid-season dates differ, season_auto flows through the window.
	var game_time = SkyTime.new()
	game_time.time_mode = "game"
	var spring_start := game_time.resolve_jd_utc("spring", true, 0.0)
	var spring_mid := game_time.resolve_jd_utc("spring", true, 0.5)
	var spring_end := game_time.resolve_jd_utc("spring", true, 1.0)
	check.call(spring_mid > spring_start + 40.0 and spring_end > spring_mid + 40.0, "season_auto progress flows through the 91-day season window")
	var winter_fields := SkyMath.calendar_from_julian_date(game_time.resolve_jd_utc("winter", false, 0.0) + 60.0 / 1440.0)
	check.call(int(winter_fields["month"]) == 1, "Game winter night falls in January (got %s)" % winter_fields)
	# Paused simulation (or paused sky time) does not advance game time.
	game_time.advance(120.0, true)
	check.call(game_time.game_elapsed_seconds == 0.0, "Paused simulation does not advance the night hour")
	game_time.advance(120.0, false)
	check.call(absf(game_time.game_elapsed_seconds - 120.0) < 1e-9, "Running simulation advances the night hour")
	game_time.time_paused = true
	game_time.advance(120.0, false)
	check.call(absf(game_time.game_elapsed_seconds - 120.0) < 1e-9, "Paused sky time does not advance either")
	# Exact UTC instants in game mode: the season window must survive in
	# 64-bit JD (a 32-bit Vector2 rounded it to 6-hour steps, eating the
	# zone offset). Summer mid-window is 17 Jul 22:00 CEST = 20:00 UTC;
	# winter mid-window is 15 Jan 22:00 CET = 21:00 UTC.
	var exact_time = SkyTime.new()
	exact_time.time_mode = "game"
	var summer_jd: float = exact_time.resolve_jd_utc("summer", false, 0.0)
	check.call(absf(summer_jd - SkyMath.julian_date(2026, 7, 17, 20, 0, 0.0, 0)) < 1e-6, "Game summer 22:00 CEST is exactly 20:00 UTC (got %.6f)" % summer_jd)
	var winter_jd: float = exact_time.resolve_jd_utc("winter", false, 0.0)
	check.call(absf(winter_jd - SkyMath.julian_date(2027, 1, 15, 21, 0, 0.0, 0)) < 1e-6, "Game winter 22:00 CET is exactly 21:00 UTC (got %.6f)" % winter_jd)
	# EU DST evaluated at the UTC instant: last Sunday of March 2026 is the
	# 29th, last Sunday of October the 25th; switch at 01:00 UTC sharp.
	check.call(SkyTime.eu_dst_offset_minutes_at_jd(SkyMath.julian_date(2026, 3, 29, 0, 59, 59.0, 0)) == 60, "CET holds until 01:00 UTC on the last Sunday of March")
	check.call(SkyTime.eu_dst_offset_minutes_at_jd(SkyMath.julian_date(2026, 3, 29, 1, 0, 0.0, 0)) == 120, "CEST starts at 01:00 UTC on the last Sunday of March")
	check.call(SkyTime.eu_dst_offset_minutes_at_jd(SkyMath.julian_date(2026, 10, 25, 0, 59, 59.0, 0)) == 120, "CEST holds until 01:00 UTC on the last Sunday of October")
	check.call(SkyTime.eu_dst_offset_minutes_at_jd(SkyMath.julian_date(2026, 10, 25, 1, 0, 0.0, 0)) == 60, "CET resumes at 01:00 UTC on the last Sunday of October")
	# Winter -> spring under season_auto flows forward with no year jump.
	var cycle_time = SkyTime.new()
	cycle_time.time_mode = "game"
	var late_winter: float = cycle_time.resolve_jd_utc("winter", true, 0.999)
	var early_spring: float = cycle_time.resolve_jd_utc("spring", true, 0.001)
	check.call(early_spring > late_winter and early_spring - late_winter < 1.0, "season_auto winter->spring is continuous (no backward year jump)")
	# The same wrap while PAUSED still advances the cycle tracking, so
	# unpausing lands just after the frozen winter end, not a year back.
	var paused_cycle = SkyTime.new()
	paused_cycle.time_mode = "game"
	paused_cycle.time_paused = true
	var frozen_winter_end: float = paused_cycle.resolve_jd_utc("winter", true, 0.999)
	paused_cycle.resolve_jd_utc("spring", true, 0.0)
	paused_cycle.time_paused = false
	var unfrozen_spring: float = paused_cycle.resolve_jd_utc("spring", true, 0.001)
	check.call(unfrozen_spring > frozen_winter_end and unfrozen_spring - frozen_winter_end < 1.0, "Unpausing after a paused winter->spring wrap never jumps back a year")
	# Midnight crossing by elapsed simulated seconds stays continuous.
	var flow_time = SkyTime.new()
	flow_time.time_mode = "game"
	flow_time.night_hour = 23.9
	var flow_before: float = flow_time.resolve_jd_utc("summer", false, 0.0)
	flow_time.advance(720.0, false)
	var flow_after: float = flow_time.resolve_jd_utc("summer", false, 0.0)
	check.call(absf((flow_after - flow_before) - 720.0 / 86400.0) < 1e-9, "Game time flows across midnight without a jump")
	# Pause freezes the resolved JD in every mode, even when the inputs
	# (season progress, real clock) keep changing underneath.
	for mode in ["game", "real", "real_date_game_time"]:
		var frozen_time = SkyTime.new()
		frozen_time.time_mode = mode
		frozen_time.time_paused = true
		var frozen_a: float = frozen_time.resolve_jd_utc("summer", true, 0.1)
		var frozen_b: float = frozen_time.resolve_jd_utc("winter", true, 0.9)
		check.call(frozen_a == frozen_b, "Paused sky time freezes the JD in mode %s" % mode)
	# DST edges through the real game conversion: the spring gap hour maps
	# monotonically onto the 01:00 UTC transition; the autumn fold hour
	# deterministically picks CET. Civil cases are reached via season_auto
	# progress 0 plus elapsed seconds from the season window start.
	var dst_cases := [
		["spring", 2026, 3, 29, 1, 30, 2026, 3, 29, 0, 30],
		["spring", 2026, 3, 29, 2, 30, 2026, 3, 29, 1, 0],
		["spring", 2026, 3, 29, 3, 0, 2026, 3, 29, 1, 0],
		["spring", 2026, 3, 29, 3, 30, 2026, 3, 29, 1, 30],
		["autumn", 2026, 10, 25, 1, 30, 2026, 10, 24, 23, 30],
		["autumn", 2026, 10, 25, 2, 30, 2026, 10, 25, 1, 30],
		["autumn", 2026, 10, 25, 3, 30, 2026, 10, 25, 2, 30],
	]
	var season_starts := {"spring": [2026, 3, 1], "autumn": [2026, 9, 1]}
	var previous_by_season := {}
	for case in dst_cases:
		var start_fields: Array = season_starts[case[0]]
		var window_start := SkyMath.julian_date(int(start_fields[0]), int(start_fields[1]), int(start_fields[2]), 0, 0, 0.0, 0)
		var civil_target := SkyMath.julian_date(int(case[1]), int(case[2]), int(case[3]), int(case[4]), int(case[5]), 0.0, 0)
		var dst_time = SkyTime.new()
		dst_time.time_mode = "game"
		dst_time.night_hour = 0.0
		dst_time.game_elapsed_seconds = (civil_target - window_start) * 86400.0
		var resolved: float = dst_time.resolve_jd_utc(case[0], true, 0.0)
		var expected := SkyMath.julian_date(int(case[6]), int(case[7]), int(case[8]), int(case[9]), int(case[10]), 0.0, 0)
		check.call(absf(resolved - expected) < 1e-9, "DST edge %s %02d:%02d civil resolves to the expected UTC instant" % [case[0], int(case[4]), int(case[5])])
		if previous_by_season.has(case[0]):
			check.call(resolved >= float(previous_by_season[case[0]]), "DST edge sequence for %s never jumps back" % case[0])
		previous_by_season[case[0]] = resolved
	# While paused, the panel text and its zone offset come from the same
	# frozen JD even as season_auto progress keeps changing underneath.
	var paused_panel = SkyState.new()
	paused_panel.time_paused = true
	var panel_text_a: String = paused_panel.status_text("summer", true, 0.10)
	var panel_jd: float = paused_panel.resolve_jd_utc("summer", true, 0.10)
	var panel_text_b: String = paused_panel.status_text("winter", true, 0.90)
	check.call(panel_text_a == panel_text_b, "Paused panel text stays frozen under season_auto")
	check.call(paused_panel.time.effective_offset_minutes("winter", true, 0.90) == SkyTime.eu_dst_offset_minutes_at_jd(panel_jd), "Paused panel offset comes from the frozen JD")
	# CLI overrides: applied when valid, ignored when not, never fatal.
	var cli = SkyState.new()
	check.call(cli.apply_cli_arguments(PackedStringArray(["--sky-datetime=2026-07-15T22:30:00", "--sky-tz=120", "--sky-style=vivid", "--sky-lat=49.5", "--sky-lon=16.5", "--sky-twinkle=0", "--sky-time-scale=60"])), "Valid --sky-* CLI overrides apply")
	check.call(cli.time_mode == "custom" and cli.custom_month == 7 and cli.utc_offset_minutes == 120 and cli.style_preset == "vivid" and not cli.twinkle_enabled and absf(cli.time_scale - 60.0) < 1e-9, "CLI datetime, zone, style, twinkle and scale land in the state")
	check.call(cli.time.custom_offset_explicit, "CLI --sky-tz marks the custom offset explicit (common setter)")
	var tz_only = SkyState.new()
	tz_only.apply_cli_arguments(PackedStringArray(["--sky-tz=60"]))
	check.call(tz_only.utc_offset_minutes == 60 and tz_only.time.custom_offset_explicit, "CLI --sky-tz=60 alone marks the offset explicit")
	check.call(absf(cli.resolve_jd_utc() - SkyMath.julian_date(2026, 7, 15, 22, 30, 0.0, 120)) < 1e-9, "CLI custom instant resolves to the requested JD")
	cli.apply_cli_arguments(PackedStringArray(["--sky-renderer=standard"]))
	check.call(cli.sky_renderer_request == "standard", "CLI --sky-renderer forces the standard fallback")
	cli.apply_cli_arguments(PackedStringArray(["--sky-renderer=warp"]))
	check.call(cli.sky_renderer_request == "standard", "An unknown --sky-renderer value is ignored")
	var untouched: String = cli.style_preset
	cli.apply_cli_arguments(PackedStringArray(["--sky-datetime=2026-13-40T99:99:99", "--sky-style=neon", "--sky-lat=abc"]))
	check.call(cli.style_preset == untouched and cli.custom_month == 7, "Invalid CLI overrides are ignored")
	check.call(SkyState.parse_sky_datetime("2028-02-29T23:59:58").get("day", 0) == 29, "CLI datetime accepts a leap day")
	check.call(SkyState.parse_sky_datetime("2026-02-29T00:00:00").is_empty(), "CLI datetime rejects 29 February in a common year")


static func _renderer_checks(check: Callable, catalog) -> void:
	# pick_renderer matrix, including the PowerVR shader-unsafe device.
	check.call(AstronomicalSky.pick_renderer("off", true) == "off", "Renderer request off always wins")
	check.call(AstronomicalSky.pick_renderer("standard", false) == "standard", "Renderer request standard always wins")
	check.call(AstronomicalSky.pick_renderer("shader", true) == "shader", "An explicit shader request is honoured when the shader loads")
	check.call(AstronomicalSky.pick_renderer("shader", true, false) == "standard", "A missing shader falls back to standard")
	check.call(AstronomicalSky.pick_renderer("auto", true) == "standard", "Auto on a shader-unsafe (PowerVR) device picks standard")
	check.call(AstronomicalSky.pick_renderer("auto", false) == "shader", "Auto on a safe device picks the shader")
	check.call(AstronomicalSky.pick_renderer("auto", false, false) == "standard", "Auto with a missing shader picks standard")
	check.call(AstronomicalSky.pick_renderer("nonsense", true) == "standard", "An unknown request follows the auto rule")
	# The shader-free fallback mesh: one merged mesh, nothing below horizon.
	var sky = AstronomicalSky.new()
	sky.catalog = catalog
	sky.state = SkyState.new()
	sky.state.set_custom_datetime(2026, 7, 15, 22, 30, 0.0, 120)
	var jd: float = sky.state.resolve_jd_utc()
	var basis := SkyMath.j2000_to_world_basis(jd, 49.0, 16.0, true)
	var radius := 180.0
	var mesh: ArrayMesh = sky.build_standard_mesh(basis, radius, 1.0, 6.5, 1.0, 1.0)
	check.call(mesh.get_surface_count() == 1, "Standard fallback is a single merged mesh (one draw call)")
	var arrays: Array = mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	check.call(vertices.size() > 0 and vertices.size() % 4 == 0 and indices.size() == vertices.size() / 4 * 6, "Standard fallback carries only star quads")
	var expected_quads := 0
	var count: int = catalog.count_below(AstronomicalSky.MESH_MAX_MAG)
	for i in count:
		var dir: Vector3 = basis * catalog.vectors[i]
		var mag_fade: float = 1.0 - smoothstep(6.25, 6.95, float(catalog.magnitudes[i]))
		var extinction: float = smoothstep(0.025, 0.14, dir.y)
		if dir.y > 0.025 and extinction * mag_fade > 0.004:
			expected_quads += 1
	check.call(vertices.size() / 4 == expected_quads, "Standard fallback includes exactly the above-horizon stars (%d vs %d)" % [vertices.size() / 4, expected_quads])
	var below := false
	for q in vertices.size() / 4:
		var centroid: Vector3 = (vertices[q * 4] + vertices[q * 4 + 1] + vertices[q * 4 + 2] + vertices[q * 4 + 3]) * 0.25
		if centroid.normalized().y <= 0.025:
			below = true
	check.call(not below, "No standard-fallback star sits at or below the horizon")
	var evening_mesh: ArrayMesh = sky.build_standard_mesh(basis, radius, 0.28, 2.0, 1.0, 1.0)
	var evening_arrays: Array = evening_mesh.surface_get_arrays(0)
	var evening_vertices: PackedVector3Array = evening_arrays[Mesh.ARRAY_VERTEX]
	check.call(evening_vertices.size() > 0 and evening_vertices.size() < vertices.size(), "Evening twilight fallback shows only the bright stars")
	var material: StandardMaterial3D = sky._make_standard_material()
	check.call(material.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED and material.blend_mode == BaseMaterial3D.BLEND_MODE_ADD and material.depth_draw_mode == BaseMaterial3D.DEPTH_DRAW_DISABLED and material.cull_mode == BaseMaterial3D.CULL_DISABLED and material.vertex_color_use_as_albedo and material.albedo_texture != null, "Standard fallback material is unshaded additive with vertex colours and a soft-dot texture")
	# Tangent quads: every corner offset from its quad centre is perpendicular
	# to the star direction, so the quad faces the camera (sphere centre) at
	# any camera orientation and a rebuild on camera turn is never needed.
	var tangent_ok := true
	for q in vertices.size() / 4:
		var center: Vector3 = (vertices[q * 4] + vertices[q * 4 + 1] + vertices[q * 4 + 2] + vertices[q * 4 + 3]) * 0.25
		var dir := center.normalized()
		if absf((vertices[q * 4] - center).dot(dir)) > 0.01 * radius * 0.01:
			tangent_ok = false
	check.call(tangent_ok, "Standard fallback quads are tangent to the sky sphere")
	# Worst-case delta rotation (0.30 degrees either way): with the 0.025
	# build horizon band no quad vertex may drop to or below y = 0.
	var worst_y := 1.0
	for tilt_axis in [Vector3.RIGHT, Vector3.BACK]:
		var tilt := Basis(tilt_axis, deg_to_rad(0.30))
		for vpos in vertices:
			worst_y = minf(worst_y, (tilt * vpos).normalized().y)
	check.call(worst_y > 0.0, "No fallback vertex drops below the horizon under a maximal 0.30 degree delta rotation (worst y %.5f)" % worst_y)
	# Zero rebuilds on camera turn: with the sphere, visibility, style,
	# weather and radius unchanged, the rebuild predicate stays false; only
	# a sidereal turn of the sphere itself (>= 0.25 deg) forces a rebuild.
	sky._std_built = true
	sky._std_built_jd = jd
	sky._std_built_vis = 1.0
	sky._std_built_style = sky.state.style_preset
	sky._std_built_weather = "clear"
	sky._std_built_radius = radius
	sky._std_built_mag_limit = 6.5
	sky._star_mag_limit = 6.5
	sky._visibility = 1.0
	check.call(not sky._standard_needs_rebuild(jd, "clear", radius), "Standard fallback needs no rebuild at the built instant (camera turn changes nothing)")
	check.call(not sky._standard_needs_rebuild(jd + 0.1 / 360.9856, "clear", radius), "Standard fallback tolerates a small sidereal turn without rebuild")
	check.call(sky._standard_needs_rebuild(jd + 0.3 / 360.9856, "clear", radius), "Standard fallback rebuilds after a 0.25+ degree sidereal turn")
	check.call(sky._standard_needs_rebuild(jd, "fog", radius), "Standard fallback rebuilds when the weather changes")
	# Shared perceptual curves (shader and fallback agree by construction).
	check.call(AstronomicalSky.star_size_rad(-1.46, 1.0) >= 0.0094, "Sirius-size stars cap at the bright glow radius")
	check.call(AstronomicalSky.star_size_rad(2.0, 1.0) >= 0.0044 and AstronomicalSky.star_size_rad(2.0, 1.0) <= 0.0062, "Constellation stars keep a readable angular radius")
	check.call(is_equal_approx(AstronomicalSky.star_size_rad(5.5, 1.0), 0.0028), "Faintest stars keep the 0.0028 rad floor")
	# Zero visibility builds no surface at all (never an empty
	# add_surface_from_arrays call).
	var empty_mesh: ArrayMesh = sky.build_standard_mesh(basis, radius, 0.0, 6.5, 1.0, 1.0)
	check.call(empty_mesh.get_surface_count() == 0, "Standard fallback at zero visibility is an empty mesh")
	sky.free()
	# Rebuild throttle under season_auto flow: 60 smooth steps (1 s of game
	# time at a 10-minute season) must rebuild at most twice, not per frame
	# — the sphere turns via the mesh instance basis in between.
	var source = WorldState.new()
	source.set_day_phase("night")
	source.season = "summer"
	source.season_auto = true
	source.season_auto_minutes = 10
	source.weather = "clear"
	var throttle_sky = AstronomicalSky.new()
	throttle_sky.catalog = catalog
	throttle_sky.state = SkyState.new()
	throttle_sky.mesh_instance = MeshInstance3D.new()
	throttle_sky.set_renderer_kind("standard")
	for step in 60:
		source.season_auto_remaining = 600.0 - float(step) / 60.0
		throttle_sky.refresh(source, 1.0 / 60.0, false)
	check.call(throttle_sky.standard_rebuilds <= 2, "season_auto flow rebuilds the standard fallback at most twice in 60 steps (got %d)" % throttle_sky.standard_rebuilds)
	check.call(throttle_sky.mesh_instance.mesh != null and throttle_sky.mesh_instance.mesh.get_surface_count() == 1, "Throttled standard fallback still draws its merged mesh")
	throttle_sky.mesh_instance.mesh = null
	throttle_sky.mesh_instance.free()
	throttle_sky.free()
	# One-time snap on a consumed DayLight time jump (review fix3 P2):
	# the discs already receive `snap or jump_now`; the standard
	# fallback mesh must rebuild exactly once for a new jump id even
	# inside the 250 ms movement throttle at an unchanged JD, and
	# not again when the same jump id is presented once more.
	var snap_source = WorldState.new()
	snap_source.set_day_phase("night")
	snap_source.season = "summer"
	snap_source.season_auto = false
	snap_source.weather = "clear"
	snap_source.day_light_sample = {"star_visibility": 1.0, "time_jump": true, "time_jump_id": 41}
	var snap_sky = AstronomicalSky.new()
	snap_sky.catalog = catalog
	snap_sky.state = SkyState.new()
	snap_sky.mesh_instance = MeshInstance3D.new()
	snap_sky.set_renderer_kind("standard")
	snap_sky.refresh(snap_source, 0.0, false)
	snap_sky.refresh(snap_source, 0.0, false)
	var snap_rebuilds: int = snap_sky.standard_rebuilds
	snap_source.day_light_sample = {"star_visibility": 1.0, "time_jump": true, "time_jump_id": 42}
	snap_sky.refresh(snap_source, 0.0, false)
	check.call(snap_sky.standard_rebuilds == snap_rebuilds + 1, "Consumed DayLight jump rebuilds the standard fallback once (got %d -> %d)" % [snap_rebuilds, snap_sky.standard_rebuilds])
	snap_sky.refresh(snap_source, 0.0, false)
	check.call(snap_sky.standard_rebuilds == snap_rebuilds + 1, "Same jump id does not rebuild the standard fallback again (got %d)" % snap_sky.standard_rebuilds)
	snap_sky.mesh_instance.mesh = null
	snap_sky.mesh_instance.free()
	snap_sky.free()
	# Fast 5-minute season_auto at 25 ms and 40 ms frames: the sphere moves
	# ~2.8-4.3 degrees per frame, yet rebuilds stay throttled to ~4/s (never
	# per frame), and once the drift passes 1.5 degrees the mesh instance
	# holds Basis.IDENTITY so no baked star rotates below the horizon.
	# The rebuild stamp is aged by the frame duration to simulate wall time.
	for frame_ms in [25, 40]:
		var fast_source = WorldState.new()
		fast_source.set_day_phase("night")
		fast_source.season = "summer"
		fast_source.season_auto = true
		fast_source.season_auto_minutes = 5
		fast_source.weather = "clear"
		var fast_sky = AstronomicalSky.new()
		fast_sky.catalog = catalog
		fast_sky.state = SkyState.new()
		fast_sky.state.time_mode = "game"
		fast_sky.mesh_instance = MeshInstance3D.new()
		fast_sky.set_renderer_kind("standard")
		var held_identity := false
		var wall_start := Time.get_ticks_msec()
		for step in 40:
			fast_sky._std_last_rebuild_msec -= frame_ms
			fast_source.season_auto_remaining = 300.0 - float(step * frame_ms) / 1000.0
			fast_sky.refresh(fast_source, float(frame_ms) / 1000.0, false)
			if step == 1:
				held_identity = fast_sky.mesh_instance.transform.basis == Basis.IDENTITY
		# Real loop wall time adds to the 39 simulated frame_ms steps against
		# the 250 ms throttle, so derive the exact ceiling from both (avoids
		# false failures on slower CI runners while still catching broken
		# throttling).
		var wall_ms := maxi(0, Time.get_ticks_msec() - wall_start)
		var max_rebuilds := 1 + int(floor(float(39 * frame_ms + wall_ms) / 250.0))
		check.call(fast_sky.standard_rebuilds <= max_rebuilds and fast_sky.standard_rebuilds < 40, "5-minute season_auto at %d ms frames rebuilds %d times in 40 steps (limit %d, wall %d ms; never per frame)" % [frame_ms, fast_sky.standard_rebuilds, max_rebuilds, wall_ms])
		check.call(held_identity, "Standard fallback holds identity basis beyond 0.30 degrees of drift (%d ms frames)" % frame_ms)
		fast_sky.mesh_instance.mesh = null
		fast_sky.mesh_instance.free()
		fast_sky.free()


## II-B Sun/Moon discs: directions and phase geometry follow SunMoon at
## six phase instants (lit fraction sampled from the production
## illumination function, bright-limb screen angle pinned against chi-q),
## the fallback texture bakes once per geometry change, below-horizon and
## classic skies build nothing, and the A/B/C style scales are exact.
static func _body_checks(check: Callable) -> void:
	const LAT := 49.0
	const LON := 16.0
	# Phase feed mapping (until II-C DayLight): day 1.0, evening 0.5, night 0.
	check.call(AstronomicalSky.sky_brightness_for_phase("day") == 1.0 and AstronomicalSky.sky_brightness_for_phase("evening") == 0.5 and AstronomicalSky.sky_brightness_for_phase("night") == 0.0 and AstronomicalSky.sky_brightness_for_phase("morning") == 0.75, "Fallback body sky brightness maps the phases to 1.0/0.75/0.5/0.0")
	# Moon style preference: default B (~2x), CLI and dict round-trip.
	var style_state = SkyState.new()
	check.call(style_state.moon_style == "C" and AstronomicalSky.moon_style_scale("A") == 1.0 and AstronomicalSky.moon_style_scale("B") == 2.0 and AstronomicalSky.moon_style_scale("C") == 4.375, "Bare SkyState defaults to C with A/B/C scales 1/2/4.375 (C raised 1.25x in the polish pass)")
	style_state.apply_cli_arguments(PackedStringArray(["--moon-style=C"]))
	check.call(style_state.moon_style == "C", "CLI --moon-style=C applies")
	style_state.apply_cli_arguments(PackedStringArray(["--moon-style=x"]))
	check.call(style_state.moon_style == "C", "An unknown --moon-style value is ignored")
	var style_copy = SkyState.new()
	style_copy.from_dict(style_state.to_dict())
	check.call(style_copy.moon_style == "C" and GraphicsSettings.sky_defaults().get("moon_style") == "C", "Moon style round-trips through the preference dict; the fresh-install file default is C (polish pass)")
	# Exact style scales keep position/phase and change only size.
	var style_sky = AstronomicalSky.new()
	style_sky.state = SkyState.new()
	var diameters := {}
	for style in ["A", "B", "C"]:
		style_sky.state.moon_style = style
		diameters[style] = rad_to_deg(style_sky.moon_angular_radius_rad() * 2.0)
	check.call(absf(diameters["A"] - 0.52) < 0.02 and absf(diameters["B"] - 1.04) < 0.04 and absf(diameters["C"] - 2.27) < 0.09, "Moon styles give apparent diameters about 0.52/1.04/2.27 degrees (got %s)" % diameters)
	style_sky.free()
	# Six phase instants (JD UTC, from the SunMoon probe scan): the live
	# state must equal a direct SunMoon evaluation, the lit fraction
	# sampled from the production illumination function must equal k, and
	# the bright-limb screen angle must satisfy screen = -(chi - q).
	var instants := [
		["new", 2461088.88542], ["waxing crescent", 2461062.90625], ["first quarter", 2461095.92708],
		["full", 2461073.32292], ["last quarter", 2461140.66667], ["waning crescent", 2461114.94792],
	]
	var sky = AstronomicalSky.new()
	sky.state = SkyState.new()
	for item in instants:
		var jd: float = item[1]
		sky.update_bodies(jd, LAT, LON, 0.0, "clear", true)
		var moon_ref = SunMoon.moon_state(jd, LAT, LON)
		var sun_ref = SunMoon.sun_state(jd, LAT, LON)
		check.call(rad_to_deg(sky.moon_dir.angle_to(moon_ref["dir"])) < 0.01 and rad_to_deg(sky.sun_dir.angle_to(sun_ref["dir"])) < 0.01, "%s disc directions match SunMoon (moon %.4f deg, sun %.4f deg)" % [item[0], rad_to_deg(sky.moon_dir.angle_to(moon_ref["dir"])), rad_to_deg(sky.sun_dir.angle_to(sun_ref["dir"]))])
		check.call(absf(sky.moon_k - float(moon_ref["k"])) < 0.002 and absf(_wrap180(sky.moon_bright_limb_screen_deg + float(moon_ref["bright_limb_rel_vertical_deg"]))) < 0.5, "%s k and bright-limb screen angle match SunMoon k and chi-q (screen %.1f, chi-q %.1f)" % [item[0], sky.moon_bright_limb_screen_deg, float(moon_ref["bright_limb_rel_vertical_deg"])])
		var lit := 0
		var total := 0
		var grid := 64
		for gy in grid:
			for gx in grid:
				var p := Vector2((float(gx) + 0.5) / float(grid) * 2.0 - 1.0, (float(gy) + 0.5) / float(grid) * 2.0 - 1.0)
				if p.length() > 1.0:
					continue
				total += 1
				# Above the production curve's terminator glow (nd > ~0).
				if AstronomicalSky.moon_illumination_at(p, sky.moon_sun_local) > 0.07:
					lit += 1
		var frac := float(lit) / float(maxi(total, 1))
		check.call(absf(frac - sky.moon_k) < 0.02, "%s lit fraction sampled from moon_illumination_at equals k (%.3f vs %.3f)" % [item[0], frac, sky.moon_k])
	sky.free()
	# Ephemeris throttle (real time): one lookahead pair, then silence
	# inside the bracket; leaving the bracket inside the 250 ms real
	# window still samples nothing, a >1h JD jump resamples at once and
	# ageing the stamp past 250 ms real lets the next pair through.
	var throttle = AstronomicalSky.new()
	throttle.state = SkyState.new()
	var jd0 := 2461062.90625
	throttle.update_bodies(jd0, LAT, LON, 0.0, "clear", false)
	var after_first: int = throttle.body_samples
	check.call(after_first == 2, "First body update samples one lookahead pair (got %d)" % after_first)
	for i in 30:
		throttle.update_bodies(jd0 + float(i) * 0.005 / 86400.0, LAT, LON, 0.0, "clear", false)
	check.call(throttle.body_samples == after_first, "Thirty updates inside the sample bracket evaluate no new ephemeris (got %d)" % throttle.body_samples)
	throttle.update_bodies(jd0 + 2.0 / 86400.0, LAT, LON, 0.0, "clear", false)
	check.call(throttle.body_samples == after_first, "Leaving the bracket inside the 250 ms real window still evaluates no ephemeris (got %d)" % throttle.body_samples)
	throttle.update_bodies(jd0 + 7202.0 / 86400.0, LAT, LON, 0.0, "clear", false)
	check.call(throttle.body_samples == after_first + 2, "A >1h JD jump resamples at once inside the real window (got %d)" % throttle.body_samples)
	var after_jump: int = throttle.body_samples
	throttle.update_bodies(jd0 + 7204.0 / 86400.0, LAT, LON, 0.0, "clear", false)
	check.call(throttle.body_samples == after_jump, "Bracket exit right after a jump stays throttled (got %d)" % throttle.body_samples)
	throttle._body_last_sample_msec -= 300
	throttle.update_bodies(jd0 + 7204.0 / 86400.0, LAT, LON, 0.0, "clear", false)
	check.call(throttle.body_samples == after_jump + 2, "Ageing the sample stamp past 250 ms real samples the next pair (got %d)" % throttle.body_samples)
	throttle.free()
	# Below the horizon both discs hide; by day both show (2 draw calls max).
	var day_sky = AstronomicalSky.new()
	day_sky.state = SkyState.new()
	day_sky.update_bodies(2461095.97917, LAT, LON, 1.0, "clear", true)
	check.call(day_sky.visible_body_count() == 2, "Daytime first-quarter instant shows Sun and Moon (got %d)" % day_sky.visible_body_count())
	day_sky.update_bodies(SkyMath.julian_date(2026, 1, 15, 22, 30, 0.0, 60), LAT, LON, 0.0, "clear", true)
	check.call(day_sky.moon_alt_deg < -10.0 and day_sky.visible_body_count() == 0, "Below-horizon Moon and Sun stay hidden (got %d)" % day_sky.visible_body_count())
	day_sky.state.sky_mode = "classic"
	day_sky.update_bodies(2461095.97917, LAT, LON, 1.0, "clear", true)
	check.call(day_sky.visible_body_count() == 0, "Classic sky keeps the body discs hidden")
	day_sky.free()
	# Classic mode through refresh builds nothing at all.
	var classic_sky = AstronomicalSky.new()
	classic_sky.state = SkyState.new()
	classic_sky.state.sky_mode = "classic"
	var classic_source = WorldState.new()
	classic_source.set_day_phase("night")
	classic_sky.refresh(classic_source, 0.0, true)
	check.call(not classic_sky._bodies_built and classic_sky.moon_instance == null and classic_sky.body_samples == 0, "Classic refresh is lazy: no body nodes, no ephemeris")
	classic_sky.free()
	# Drawn Sun = drawn Moon (user decision): one shared radius
	# for every Moon style, at noon and at the horizon alike -
	# no separate Sun factor, no horizon swell.
	var drawn_sky = AstronomicalSky.new()
	drawn_sky.state = SkyState.new()
	var drawn_ok := true
	for style in ["A", "B", "C"]:
		drawn_sky.state.moon_style = style
		for alt in [55.0, 0.0]:
			drawn_sky.sun_alt_deg = alt
			var want_radius: float = AstronomicalSky.MOON_REAL_RADIUS_RAD * float(AstronomicalSky.MOON_STYLE_SCALE[style])
			if not is_equal_approx(drawn_sky.sun_angular_radius_rad(), drawn_sky.moon_angular_radius_rad()) \
					or not is_equal_approx(drawn_sky.sun_angular_radius_rad(), want_radius):
				drawn_ok = false
	check.call(drawn_ok, "Drawn Sun radius equals drawn Moon radius for styles A/B/C at noon and horizon")
	drawn_sky.free()
	# Moonlight hook: automatic law (k scaled by darkness), explicit set wins and clamps.
	var light_sky = AstronomicalSky.new()
	light_sky.state = SkyState.new()
	light_sky.update_bodies(2461073.32292, LAT, LON, 0.0, "clear", true)
	check.call(light_sky.effective_moon_light() > 0.95, "Full moon at night gives near-full automatic moonlight (got %.2f)" % light_sky.effective_moon_light())
	light_sky.set_moon_light(0.3)
	check.call(is_equal_approx(light_sky.effective_moon_light(), 0.3), "set_moon_light overrides the automatic law")
	light_sky.set_moon_light(2.0)
	check.call(is_equal_approx(light_sky.effective_moon_light(), 1.0), "set_moon_light clamps to 1")
	light_sky.free()
	# II-C integration: refresh feeds brightness + moonlight from the
	# DayLight sample (no phase mapping), and a steady second refresh at
	# the same revision/JD/camera samples nothing new.
	var feed_sky = AstronomicalSky.new()
	feed_sky.state = SkyState.new()
	var feed_source = WorldState.new()
	feed_source.set_day_phase("night")
	feed_source.day_light_sample = {"phase": "night", "twilight_factor": 1.0, "moon_light": 0.8}
	feed_source.day_light_revision = 7
	feed_sky.refresh(feed_source, 0.0, true)
	check.call(feed_sky._body_sky_brightness == 0.0 and is_equal_approx(feed_sky.effective_moon_light(), 0.8) and feed_sky._last_body_revision == 7, "Refresh feeds bodies the DayLight sample twilight and moonlight (brightness %.2f, moonlight %.2f)" % [feed_sky._body_sky_brightness, feed_sky.effective_moon_light()])
	var feed_samples: int = feed_sky.body_samples
	var feed_updates: int = feed_sky.body_updates
	feed_sky.refresh(feed_source, 0.0, false)
	check.call(feed_sky.body_samples == feed_samples, "A steady refresh at the same revision samples no new ephemeris (got %d)" % feed_sky.body_samples)
	check.call(feed_sky.body_updates == feed_updates, "A steady refresh runs no body update at all, so nothing is placed or written (got %d)" % feed_sky.body_updates)
	feed_source.day_light_sample = {"phase": "evening", "twilight_factor": 0.5, "moon_light": 0.4}
	feed_source.day_light_revision = 8
	feed_sky.refresh(feed_source, 0.0, false)
	check.call(is_equal_approx(feed_sky._body_sky_brightness, 0.5), "A new DayLight revision feeds the new twilight brightness to the bodies")
	feed_sky.free()
	# Real-time throttle at a fast clock (--sky-time-scale=100, the pace
	# of a 10-minute auto day): 60 refresh frames advance game time by
	# ~100 s, yet ephemeris evaluations stay within ~4 pairs per real
	# second instead of running per frame.
	var fast_clock_sky = AstronomicalSky.new()
	fast_clock_sky.state = SkyState.new()
	fast_clock_sky.state.time_scale = 100.0
	var fast_clock_source = WorldState.new()
	fast_clock_source.set_day_phase("night")
	fast_clock_source.season = "summer"
	fast_clock_source.weather = "clear"
	var jd_before: float = fast_clock_sky.state.resolve_jd_utc("summer", false, 0.0)
	var clock_start := Time.get_ticks_msec()
	for step in 60:
		fast_clock_sky.refresh(fast_clock_source, 1.0 / 60.0, false)
	var clock_elapsed_sec := float(Time.get_ticks_msec() - clock_start) / 1000.0
	var jd_after: float = fast_clock_sky.state.resolve_jd_utc("summer", false, 0.0)
	var allowed_samples := 2 + 2 * (int(clock_elapsed_sec * 4.0) + 1)
	check.call(jd_after - jd_before > 90.0 / 86400.0, "Fast-clock harness really advanced game time (%.1f s)" % ((jd_after - jd_before) * 86400.0))
	check.call(fast_clock_sky.body_samples >= 2 and fast_clock_sky.body_samples <= allowed_samples, "x100 clock over 60 frames evaluates %d ephemeris samples in %.2f s real (bound %d, about 4 pairs/s)" % [fast_clock_sky.body_samples, clock_elapsed_sec, allowed_samples])
	check.call(fast_clock_sky.body_updates <= allowed_samples, "x100 clock runs %d body updates in 60 frames (never per frame)" % fast_clock_sky.body_updates)
	fast_clock_sky.free()
	# Uniform writes separate from transforms (review P3): camera-only
	# movement re-places the discs every update but writes no uniform
	# twice, and steady star refreshes stop writing once values settle.
	var write_sky = AstronomicalSky.new()
	write_sky.state = SkyState.new()
	write_sky.update_bodies(2461073.26042, LAT, LON, 0.0, "clear", true)
	check.call(write_sky.uniform_writes > 0, "First body placement writes disc uniforms (got %d)" % write_sky.uniform_writes)
	var writes_after_place: int = write_sky.uniform_writes
	var updates_after_place: int = write_sky.body_updates
	write_sky._bodies_center = Vector3(5.0, 0, 0)
	for i in 30:
		write_sky._bodies_center = Vector3(5.0 + float(i), 0, 0)
		write_sky.update_bodies(2461073.26042, LAT, LON, 0.0, "clear", false)
	check.call(write_sky.body_updates == updates_after_place + 30, "Camera-only movement still re-places bodies every update (got %d)" % write_sky.body_updates)
	check.call(write_sky.uniform_writes == writes_after_place, "Camera-only movement writes no uniform twice (%d extra)" % (write_sky.uniform_writes - writes_after_place))
	var write_source = WorldState.new()
	write_source.set_day_phase("night")
	write_source.season = "summer"
	write_source.weather = "clear"
	write_sky.material = ShaderMaterial.new()
	write_sky.material.shader = preload("res://scripts/view3d/starfield.gdshader")
	write_sky._built = true
	write_sky.refresh(write_source, 0.0, true)
	for step in 30:
		write_sky.refresh(write_source, 1.0 / 60.0, false)
	var star_writes: int = write_sky.uniform_writes
	for step in 60:
		write_sky.refresh(write_source, 1.0 / 60.0, false)
	check.call(write_sky.uniform_writes == star_writes, "Settled star refreshes write no uniform (%d extra in 60 frames)" % (write_sky.uniform_writes - star_writes))
	write_sky.free()
	# Fallback phase texture: opaque disc (no star show-through), bright
	# side toward the production bright-limb angle, regenerated only when
	# the geometry moves beyond 1 degree / 0.5%.
	var fb_sky = AstronomicalSky.new()
	fb_sky.state = SkyState.new()
	# Start from B explicitly: the bare default is C since 0.39.0 and the
	# style-switch checks below need a real B -> C change.
	fb_sky.state.moon_style = "B"
	fb_sky.set_renderer_kind("standard")
	var fb_jd := 2461062.90625
	fb_sky.update_bodies(fb_jd, LAT, LON, 0.0, "clear", true)
	check.call(fb_sky.fallback_moon_regens == 1, "Fallback Moon texture bakes on first placement (got %d)" % fb_sky.fallback_moon_regens)
	var fb_image: Image = fb_sky.build_fallback_moon_image(fb_sky.moon_sun_local, fb_sky.moon_q_deg, 1.0)
	var fb_size := fb_image.get_width()
	check.call(fb_image.get_pixel(fb_size / 2, fb_size / 2).a > 0.99 and fb_image.get_pixel(0, 0).a == 0.0, "Fallback Moon texture alpha is 1 inside the disc and 0 outside it")
	var weighted := Vector2.ZERO
	var weight_sum := 0.0
	for yy in fb_size:
		for xx in fb_size:
			var pp := Vector2((float(xx) + 0.5) / float(fb_size) * 2.0 - 1.0, 1.0 - (float(yy) + 0.5) / float(fb_size) * 2.0)
			if pp.length() > 1.0:
				continue
			var pixel := fb_image.get_pixel(xx, yy)
			var w := maxf(0.0, (pixel.r + pixel.g + pixel.b) / 3.0 - 0.10)
			weighted += pp * w
			weight_sum += w
	var centroid_deg := rad_to_deg(atan2(weighted.x, weighted.y)) if weight_sum > 0.0 else 0.0
	check.call(absf(_wrap180(centroid_deg - fb_sky.moon_bright_limb_screen_deg)) < 15.0, "Fallback texture bright side points along the bright limb (centroid %.1f deg vs screen %.1f deg)" % [centroid_deg, fb_sky.moon_bright_limb_screen_deg])
	fb_sky.update_bodies(fb_jd, LAT, LON, 0.0, "clear", true)
	fb_sky.update_bodies(fb_jd + 20.0 / 86400.0, LAT, LON, 0.0, "clear", true)
	check.call(fb_sky.fallback_moon_regens == 1, "Fallback Moon texture does not rebake for a 20-minute step (got %d)" % fb_sky.fallback_moon_regens)
	fb_sky._fb_last_msec -= 300
	fb_sky.update_bodies(fb_jd + 3.0 / 24.0, LAT, LON, 0.0, "clear", true)
	check.call(fb_sky.fallback_moon_regens == 2, "Fallback Moon texture rebakes after a 3-hour phase step once the 250 ms throttle opens (got %d)" % fb_sky.fallback_moon_regens)
	# Style switch at a frozen instant: B -> C changes the baked contrast,
	# so the texture assigned to the material must be regenerated even
	# though the phase geometry did not move (review P2).
	var fb_tex_before = fb_sky._moon_std_material.albedo_texture
	fb_sky.state.moon_style = "C"
	fb_sky._fb_last_msec -= 300
	fb_sky.update_bodies(fb_jd + 3.0 / 24.0, LAT, LON, 0.0, "clear", true)
	# Rebake proof is the regen count (review P3 round 3): rebakes now
	# reuse the ImageTexture via update(), so the instance stays the
	# same — and headless get_image() does not read updated content
	# back, so pixels cannot be compared here.
	check.call(fb_sky.fallback_moon_regens == 3 and fb_sky._moon_std_material.albedo_texture == fb_tex_before, "Fallback Moon texture rebakes on style switch at frozen time, reusing the texture via update() (regens %d)" % fb_sky.fallback_moon_regens)
	# Review P2: a style switch INSIDE the 250 ms throttle window (no
	# _fb_last_msec rewind) must still rebake at once — the old code
	# returned early and the previous style's texture stayed.
	var fb_tex_c = fb_sky._moon_std_material.albedo_texture
	fb_sky.state.moon_style = "A"
	fb_sky.update_bodies(fb_jd + 3.0 / 24.0, LAT, LON, 0.0, "clear", true)
	check.call(fb_sky.fallback_moon_regens == 4 and fb_sky._moon_std_material.albedo_texture == fb_tex_c, "Fallback Moon texture rebakes immediately on style switch inside the throttle, reusing the texture via update() (regens %d)" % fb_sky.fallback_moon_regens)
	fb_sky.state.moon_style = "B"
	var fb_material: StandardMaterial3D = fb_sky._make_moon_std_material()
	check.call(fb_material.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED and fb_material.depth_draw_mode == BaseMaterial3D.DEPTH_DRAW_ALWAYS and fb_material.cull_mode == BaseMaterial3D.CULL_DISABLED, "Fallback Moon material is unshaded, depth-writing and double-sided")
	fb_sky.free()


static func _wrap180(angle_deg: float) -> float:
	var wrapped := fposmod(angle_deg + 180.0, 360.0) - 180.0
	return 180.0 if wrapped == -180.0 else wrapped


## II-E Moon glint law: off below the horizon and by day, strongest for a
## high full Moon on clear night water, damped by weather, and only a
## faint matte sheen on winter ice. The instance path reads the live
## interpolated Moon state and stays off for the shader-free renderer.
static func _glint_checks(check: Callable) -> void:
	var strength = func(alt: float, phase: float, brightness: float, weather: String, frozen: bool) -> float:
		return AstronomicalSky.moon_glint_strength(alt, phase, brightness, weather, frozen)
	check.call(strength.call(-2.0, 1.0, 0.0, "clear", false) == 0.0, "Moon glint is off below the horizon")
	check.call(strength.call(25.0, 1.0, 1.0, "clear", false) == 0.0, "Moon glint is off by day")
	check.call(strength.call(25.0, 1.0, 0.5, "clear", false) > 0.0 and strength.call(25.0, 1.0, 0.5, "clear", false) < strength.call(25.0, 1.0, 0.0, "clear", false), "Moon glint at evening brightness sits between day-off and full night")
	var full: float = strength.call(25.0, 1.0, 0.0, "clear", false)
	check.call(full > 0.85, "Full Moon high at night gives a strong glint (got %.2f)" % full)
	check.call(strength.call(25.0, 0.2, 0.0, "clear", false) < full * 0.45, "A crescent phase factor dims the glint below half of full")
	check.call(strength.call(25.0, 1.0, 0.0, "fog", false) == 0.0, "Moon glint is off in fog")
	check.call(strength.call(25.0, 1.0, 0.0, "rain", false) < full * 0.15, "Moon glint is damped to a trace in rain")
	check.call(strength.call(25.0, 1.0, 0.0, "snow", false) < full * 0.5, "Moon glint is damped in snowfall")
	var frozen: float = strength.call(25.0, 1.0, 0.0, "clear", true)
	check.call(frozen > 0.0 and frozen <= full * 0.3, "Frozen water keeps only a faint matte glint (got %.2f of %.2f)" % [frozen, full])
	check.call(strength.call(1.0, 1.0, 0.0, "clear", false) < full * 0.3, "A Moon grazing the horizon gives only a weak glint")
	var sky = AstronomicalSky.new()
	sky.state = SkyState.new()
	sky.update_bodies(2461073.26042, 49.0, 16.0, 0.0, "clear", true)
	var live: Dictionary = sky.moon_glint_state(false)
	check.call(float(live["strength"]) > 0.7 and (live["moon_dir"] as Vector3).angle_to(sky.moon_dir) < 0.001, "Live glint state follows the interpolated Moon at the full-Moon instant (got %.2f)" % float(live["strength"]))
	check.call(float(sky.moon_glint_state(true)["strength"]) <= float(live["strength"]) * 0.3, "Live glint on ice drops to the matte level")
	sky.set_renderer_kind("standard")
	check.call(float(sky.moon_glint_state(false)["strength"]) == 0.0, "The shader-free fallback renderer has no water glint")
	sky.set_moon_light(0.0)
	sky.set_renderer_kind("shader")
	check.call(float(sky.moon_glint_state(false)["strength"]) == 0.0, "An explicit zero moonlight input switches the glint off")
	sky.free()


## II-D3D warm night lights: night-only boosts through existing
## materials/lights. Day and evening must keep the exact legacy values
## (lamp head ffe6a9, pool 0.16, spot 0.65, static field 1.0, window
## glass 86b8c1, christmas emission 1.6); night is warmer and brighter.
static func _night_lights_checks(check: Callable) -> void:
	var day_head := LampLighting.head_color(false)
	var night_head := LampLighting.head_color(true)
	check.call(day_head == Color("ffe6a9"), "Lamp head keeps the legacy evening colour by day/evening")
	check.call(night_head.r > day_head.r and night_head.r > night_head.g and night_head.g > night_head.b, "Lamp head at night is brighter and warmer")
	check.call(LampLighting.pool_strength(false) == 0.16 and LampLighting.pool_strength(true) > LampLighting.pool_strength(false) and LampLighting.pool_strength(true) <= 0.30, "Lamp ground pool deepens at night only (0.16 legacy)")
	check.call(LampLighting.slot_energy(false) == 0.65 and LampLighting.slot_energy(true) == 0.85, "Existing lamp spots run hotter at night (0.65 legacy)")
	check.call(StaticLampLight.lit_energy(false) == 1.0 and StaticLampLight.lit_energy(true) == 1.3, "Baked lamp field keeps 1.0 by day/evening and 1.3 at night")
	var day_window := Scenery.window_day_color()
	var night_window := Scenery.window_night_color()
	check.call(day_window == Color("86b8c1"), "House window glass keeps the legacy colour by day/evening")
	check.call(night_window.r > 1.0 and night_window.r > night_window.g and night_window.g > night_window.b, "House windows turn warm amber at night only")
	var christmas_day := ChristmasModels.light(Color("ff8040"), true, false)
	var christmas_night := ChristmasModels.light(Color("ff8040"), true, true)
	check.call(is_equal_approx(christmas_day.emission_energy_multiplier, 1.6) and is_equal_approx(christmas_night.emission_energy_multiplier, 2.0), "Christmas lights keep evening 1.6 and deepen to 2.0 at night")
	check.call(ChristmasModels.light(Color("ff8040"), false, true).emission_energy_multiplier == 0.0, "Christmas night boost stays off outside evening/night")


## Compose one ground pixel through the production layers (multiply tint,
## then mix veil, then additive lift) exactly as Atmosphere draws them.
static func _composite_pixel(ground: Color, sample: Dictionary) -> Color:
	var mul: Color = sample["veil_mul"]
	var tinted := Color(ground.r * mul.r, ground.g * mul.g, ground.b * mul.b)
	var mix: Color = sample["veil_mix"]
	var mixed := tinted.lerp(mix, mix.a)
	var lift: Color = sample["lift"]
	return Color(minf(mixed.r + lift.r * lift.a, 1.0), minf(mixed.g + lift.g * lift.a, 1.0), minf(mixed.b + lift.b * lift.a, 1.0))


## II-D2D 2D palette: Day stays veil-free and Evening is pixel-identical to
## the 0.38.0 legacy values in every variant/season/weather; Night stays
## readable (veil alpha and blended luminance floors) at both moon extremes
## while full moon is brighter than new moon; Morning is a pale rose wash
## with lamps at 55 %; blends and CLI preview parsing behave.
static func _palette_checks(check: Callable) -> void:
	for variant in DayPalette2D.VARIANTS:
		for season in ["summer", "winter"]:
			for weather in ["clear", "fog"]:
				var day: Dictionary = DayPalette2D.sample(DayPalette2D.blend_for("day"), 0.5, 1.0, season, weather, variant)
				check.call(day["veil"].a == 0.0 and day["lights"] == 0.0, "Palette Day has no veil and no lamp light (%s/%s/%s)" % [variant, season, weather])
				var evening: Dictionary = DayPalette2D.sample(DayPalette2D.blend_for("evening"), 1.0, 1.0, season, weather, variant)
				check.call(evening["veil"] == DayPalette2D.LEGACY_EVENING_VEIL and evening["veil_mode"] == "mix" and evening["lift"].a == 0.0 and evening["lamp_pool"] == DayPalette2D.LEGACY_LAMP_POOL and evening["lamp_core"] == DayPalette2D.LEGACY_LAMP_CORE and evening["train_glow"] == DayPalette2D.LEGACY_TRAIN_GLOW and evening["train_core"] == DayPalette2D.LEGACY_TRAIN_CORE and evening["station_glow"] == DayPalette2D.LEGACY_STATION_GLOW and is_equal_approx(evening["car_glow"].a, DayPalette2D.LEGACY_CAR_GLOW_ALPHA) and evening["car_core"] == DayPalette2D.LEGACY_CAR_CORE and evening["window_glow"] == 0.0 and evening["lamp_radius"] == 1.0 and evening["lights"] == 1.0, "Palette Evening keeps the exact 0.38.0 legacy look (%s/%s/%s)" % [variant, season, weather])
	var night_lums := {}
	for variant in DayPalette2D.VARIANTS:
		for moon in [0.0, 0.5, 1.0]:
			for season in ["summer", "winter"]:
				for weather in ["clear", "rain", "fog"]:
					var night: Dictionary = DayPalette2D.sample(DayPalette2D.blend_for("night"), moon, 1.0, season, weather, variant)
					var veil: Color = night["veil"]
					if night["veil_mode"] == "mul":
						# Multiplicative tint: white ground shows the tint
						# itself, so its luminance is the readability floor.
						check.call(variant == "moonlit" and veil.get_luminance() >= 0.30 and float(night["lift"].a) >= 0.05 and float(night["lift"].a) <= 0.2, "Palette moonlit Night stays readable at moon %s (%s/%s, lum %.2f)" % [moon, season, weather, veil.get_luminance()])
					else:
						var blended_white := (1.0 - veil.a) + veil.a * veil.get_luminance()
						check.call(veil.a >= 0.34 and veil.a <= DayPalette2D.MAX_NIGHT_ALPHA + 0.001 and blended_white >= 0.28, "Palette Night stays readable at moon %s (%s/%s/%s, alpha %.2f)" % [moon, variant, season, weather, veil.a])
					check.call(night["lights"] == 1.0 and night["lamp_pool"].a > DayPalette2D.LEGACY_LAMP_POOL.a - 0.001, "Palette Night lamps burn at full strength (%s moon %s)" % [variant, moon])
					if season == "summer" and weather == "clear":
						night_lums[[variant, moon]] = veil.get_luminance()
		check.call(night_lums[[variant, 1.0]] > night_lums[[variant, 0.0]], "Palette full moon veil is brighter than new moon (%s)" % variant)
	var pools := {}
	for variant in DayPalette2D.VARIANTS:
		pools[variant] = DayPalette2D.sample(DayPalette2D.blend_for("night"), 0.5, 1.0, "summer", "clear", variant)["lamp_pool"].a
	check.call(pools["vivid"] > pools["moonlit"] and pools["moonlit"] > pools["storybook"] and pools["storybook"] > pools["subtle"], "Palette night variants order lamp pools subtle < storybook < moonlit < vivid")
	var morning: Dictionary = DayPalette2D.sample(DayPalette2D.blend_for("morning"), 0.5, 1.0, "summer", "clear", "storybook")
	check.call(morning["veil"].a > 0.1 and morning["veil"].a < DayPalette2D.LEGACY_EVENING_VEIL.a and morning["veil"].r > morning["veil"].b and is_equal_approx(morning["lights"], 0.55), "Palette Morning is a pale rose wash with lamps fading at 55 %")
	var blend: Dictionary = DayPalette2D.sample(DayPalette2D.blend_between("morning", "day", 0.5), 0.5, 1.0, "summer", "clear", "storybook")
	var dawn_mul: Dictionary = DayPalette2D.sample(DayPalette2D.blend_for("morning"), 0.5, 1.0, "summer", "clear", "moonlit")
	check.call(dawn_mul["veil_mode"] == "mul" and dawn_mul["veil"].r > dawn_mul["veil"].g and dawn_mul["veil"].g > dawn_mul["veil"].b and float(dawn_mul["lift"].a) > 0.0 and is_equal_approx(dawn_mul["lights"], 0.55), "Palette moonlit Morning multiplies warm gold with an additive lift")
	# Review P1: cross-mode blends must compose continuously — neighbouring
	# samples either side of the old 50 % switch (Evening mix -> Night mul,
	# Morning mul -> Day mix) may only move the composed pixel a little.
	for pair in [["evening", "night"], ["morning", "day"]]:
		var grounds := [Color(0.45, 0.55, 0.35), Color(0.75, 0.72, 0.68)]
		var per_t: Array = []
		for t in [0.47, 0.5, 0.53]:
			var blended: Dictionary = DayPalette2D.sample(DayPalette2D.blend_between(pair[0], pair[1], t), 0.3, 1.0, "summer", "clear", "moonlit")
			per_t.append([_composite_pixel(grounds[0], blended), _composite_pixel(grounds[1], blended)])
		for ground_index in 2:
			for step in 2:
				var a_color: Color = per_t[step][ground_index]
				var b_color: Color = per_t[step + 1][ground_index]
				var delta := Vector3(a_color.r, a_color.g, a_color.b).distance_to(Vector3(b_color.r, b_color.g, b_color.b))
				check.call(delta <= 0.06, "Palette %s->%s blend is continuous at the 50%% boundary (step %d delta %.3f)" % [pair[0], pair[1], step, delta])
	var halfway: Dictionary = DayPalette2D.sample(DayPalette2D.blend_between("evening", "night", 0.5), 0.3, 1.0, "summer", "clear", "moonlit")
	check.call(is_equal_approx(halfway["mix_weight"], 0.5) and is_equal_approx(halfway["mul_weight"], 0.5) and halfway["veil_mix"].a > 0.1 and halfway["veil_mul"].r < 1.0 and halfway["veil_mul"].r > 0.6, "Palette halfway Evening->Night carries both weighted layers at once")
	check.call(is_equal_approx(blend["veil"].a, morning["veil"].a * 0.5) and is_equal_approx(blend["lights"], 0.275), "Palette blend interpolates continuously between neighbouring phases")
	check.call(DayPalette2D.normalize_blend({"bogus": 2.0}) == {"day": 1.0}, "Palette blend falls back to day on garbage weights")
	check.call(DayPalette2D.preview_phase_from_args(PackedStringArray(["--day-phase-preview=morning"])) == "morning" and DayPalette2D.preview_phase_from_args(PackedStringArray(["--day-phase-preview=bogus"])) == "" and DayPalette2D.preview_phase_from_args(PackedStringArray([])) == "", "Palette CLI phase preview parses and rejects unknown phases")
	check.call(DayPalette2D.preview_moon_light_from_args(PackedStringArray([])) == -1.0 and is_equal_approx(DayPalette2D.preview_moon_light_from_args(PackedStringArray(["--moon-light=0.25"])), 0.25) and DayPalette2D.preview_moon_light_from_args(PackedStringArray(["--moon-light=2"])) == 1.0 and DayPalette2D.preview_moon_light_from_args(PackedStringArray(["--moon-light=abc"])) == -1.0, "Palette CLI moon light parses, clamps and reports absence")
	check.call(DayPalette2D.preview_variant_from_args(PackedStringArray(["--day-palette-variant=vivid"])) == "vivid" and DayPalette2D.preview_variant_from_args(PackedStringArray(["--day-palette-variant=bogus"])) == DayPalette2D.DEFAULT_VARIANT, "Palette CLI variant preview parses and falls back to the default")


static func _preference_checks(check: Callable) -> void:
	var directory := OS.get_cache_dir().path_join("vlacky-astronomy-checks-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(directory)
	var path := directory.path_join("graphics.cfg")
	var state = SkyState.new()
	state.sky_mode = "classic"
	state.style_preset = "vivid"
	state.twinkle_enabled = false
	state.time_mode = "custom"
	state.latitude_deg = 48.5
	state.longitude_deg = 17.25
	state.utc_offset_minutes = 120
	state.night_hour = 21.5
	state.set_custom_datetime(2028, 2, 29, 23, 59, 58.5, -300)
	check.call(GraphicsSettings.save_sky(path, state.to_dict()) == OK, "Sky preferences save through GraphicsSettings (temp dir)")
	var stored := GraphicsSettings.load_sky(path)
	check.call(stored.get("sky_mode") == "classic" and stored.get("style_preset") == "vivid" and stored.get("twinkle_enabled") == false, "GraphicsSettings [sky] section holds the saved keys")
	var reloaded = SkyState.new()
	reloaded.from_dict(GraphicsSettings.load_sky(path))
	check.call(reloaded.sky_mode == "classic" and reloaded.style_preset == "vivid" and reloaded.time_mode == "custom" and absf(reloaded.latitude_deg - 48.5) < 1e-9 and reloaded.utc_offset_minutes == -300 and absf(reloaded.night_hour - 21.5) < 1e-9, "Sky preferences reload into a fresh state")
	check.call(reloaded.custom_year == 2028 and reloaded.custom_month == 2 and reloaded.custom_day == 29 and reloaded.custom_hour == 23 and reloaded.custom_minute == 59 and absf(reloaded.custom_second - 58.5) < 1e-9, "Custom datetime and its zone persist through the preference dict")
	check.call(reloaded.time.custom_offset_explicit and stored.get("custom_offset_explicit") == true, "Explicit custom offset flag persists through preferences")
	var defaults := GraphicsSettings.load_sky(directory.path_join("missing.cfg"))
	check.call(defaults.get("sky_mode") == "astronomical" and defaults.get("style_preset") == "storybook", "A missing preferences file yields the astronomical defaults")
	check.call(defaults.get("custom_offset_explicit") == false, "Defaulted offset in a missing file is not explicit")
	# Presence in an older file without the flag key still counts
	# as explicit; an explicit false in the file wins over presence.
	var legacy_path := directory.path_join("legacy-graphics.cfg")
	check.call(GraphicsSettings.save_sky(legacy_path, {"utc_offset_minutes": -300}) == OK, "Legacy sky preferences save (temp dir)")
	check.call(GraphicsSettings.load_sky(legacy_path).get("custom_offset_explicit") == true, "Offset present in an older preferences file counts as explicit")
	check.call(GraphicsSettings.save_sky(legacy_path, {"utc_offset_minutes": 60, "custom_offset_explicit": false}) == OK, "Sky preferences with explicit false save (temp dir)")
	check.call(GraphicsSettings.load_sky(legacy_path).get("custom_offset_explicit") == false, "Persisted explicit false survives load despite the offset key")
	DirAccess.remove_absolute(legacy_path)
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(directory)


## II-C DayLight + SkyTime day clock: manual Day/Evening are exactly the
## 0.38.0 keyframes, Night is moon-modulated with a playable floor and
## no direct light below the horizon, phase/shadow derivations do not
## flicker, manual anchors follow the Sun events of the clock date, the
## balanced/seasonal progress mappings land on the events, polar dates
## stay finite and progress accumulation is deterministic over 10 days.
static func _daylight_checks(check: Callable) -> void:
	for alt in [-20.0, -4.0, 0.0, 6.0, 30.0]:
		var auto_sample: Dictionary = DayLight.sample(alt, true, 20.0, 0.5, true, "", "clear" if alt > -10.0 else "fog", true)
		var opaque := true
		for key in ["ambient_color", "sun_color", "sky_top", "sky_horizon", "ground_lit", "ground_far_lit"]:
			opaque = opaque and is_equal_approx(Color(auto_sample[key]).a, 1.0)
		check.call(opaque, "Automatic DayLight colors stay opaque (alpha 1) at Sun altitude %.0f" % alt)
	for moon_k in [0.0, 1.0]:
		var manual_night: Dictionary = DayLight.sample(-30.0, false, 40.0, moon_k, false, "night", "clear", true)
		var night_opaque := true
		for key in ["ambient_color", "sun_color", "sky_top", "sky_horizon", "ground_lit", "ground_far_lit"]:
			night_opaque = night_opaque and is_equal_approx(Color(manual_night[key]).a, 1.0)
		check.call(night_opaque, "Manual Night colors stay opaque (alpha 1) at moon illumination %.0f" % moon_k)
	var day: Dictionary = DayLight.sample(40.0, true, 30.0, 0.5, false, "day", "clear", false)
	check.call(day["ambient_color"] == Color("b9c9e6") and is_equal_approx(day["ambient_energy"], 0.41)
		and day["sun_color"] == Color("ffeccc") and is_equal_approx(day["sun_energy"], 0.36)
		and day["sky_top"] == Color("86b6e4") and day["sky_horizon"] == Color("dcebf0")
		and day["ground_lit"] == Color(1.15, 1.18, 1.08) and day["ground_far_lit"] == Color(1.77, 1.92, 1.41)
		and not day["shadow_low"] and is_equal_approx(day["shadow_strength"], 0.3)
		and is_equal_approx(day["star_visibility"], 0.0) and not day["lights_on"], "Manual Day is exactly the 0.38.0 hard-daylight keyframe")
	var soft_day: Dictionary = DayLight.sample(40.0, true, 30.0, 0.5, false, "day", "clear", true)
	check.call(soft_day["ambient_color"] == Color("c5d0df") and is_equal_approx(soft_day["ambient_energy"], 0.49)
		and soft_day["sun_color"] == Color("fff0db") and is_equal_approx(soft_day["sun_energy"], 0.27)
		and soft_day["ground_lit"] == Color(1.10, 1.14, 1.09) and soft_day["ground_far_lit"] == Color(1.69, 1.85, 1.43), "Manual soft Day is exactly the 0.38.0 soft-daylight keyframe")
	var cloudy_day: Dictionary = DayLight.sample(40.0, true, 30.0, 0.5, false, "day", "rain", true)
	check.call(cloudy_day["ambient_color"] == Color("d3d9de") and is_equal_approx(cloudy_day["ambient_energy"], 0.58)
		and cloudy_day["sun_color"] == Color("e8eef4") and is_equal_approx(cloudy_day["sun_energy"], 0.12)
		and cloudy_day["sky_top"] == Color("9eaab6") and cloudy_day["sky_horizon"] == Color("cdd6dc")
		and cloudy_day["ground_lit"] == Color(0.88, 0.93, 0.95) and is_equal_approx(cloudy_day["shadow_strength"], 0.13), "Manual cloudy Day is exactly the 0.38.0 cloudy keyframe")
	for weather in ["clear", "fog"]:
		var evening: Dictionary = DayLight.sample(-4.0, false, 30.0, 0.5, false, "evening", weather, true)
		check.call(evening["ambient_color"] == Color("b6bfd7") and is_equal_approx(evening["ambient_energy"], 0.32)
			and evening["sun_color"] == Color("efbb94") and is_equal_approx(evening["sun_energy"], 0.28)
			and evening["sky_top"] == Color("46598c") and evening["sky_horizon"] == Color("c99f9d")
			and evening["ground_lit"] == Color(0.59, 0.48, 0.47) and evening["ground_far_lit"] == Color(0.80, 0.70, 0.59)
			and evening["shadow_low"] and evening["lights_on"] and is_equal_approx(evening["star_visibility"], 0.28), "Manual Evening is exactly the 0.38.0 keyframe in %s" % weather)
	var morning: Dictionary = DayLight.sample(-4.0, true, -8.0, 0.2, false, "morning", "clear", true)
	var morning_horizon: Color = morning["sky_horizon"]
	check.call(morning_horizon.r > morning_horizon.g and morning_horizon.g > morning_horizon.b and morning_horizon.r > 0.8
		and morning["lights_on"] and morning["shadow_low"] and is_equal_approx(morning["star_visibility"], 0.28), "Manual Morning is a rose-gold dawn with lamps on")
	check.call(morning["sky_horizon"] != Color("c99f9d"), "Morning keyframe differs from Evening")
	var full_night: Dictionary = DayLight.sample(-30.0, false, 40.0, 1.0, false, "night", "clear", true)
	var new_night: Dictionary = DayLight.sample(-30.0, false, 40.0, 0.0, false, "night", "clear", true)
	check.call(float(full_night["ambient_energy"]) > float(new_night["ambient_energy"]) + 0.03
		and float(full_night["sun_energy"]) > float(new_night["sun_energy"]) + 0.03
		and (full_night["sky_top"] as Color).get_luminance() > (new_night["sky_top"] as Color).get_luminance(), "Full-moon night is silvery brighter than new-moon night")
	check.call(float(new_night["ambient_energy"]) > 0.05 and float(new_night["sun_energy"]) > 0.02, "New-moon night keeps a playable light minimum")
	var moon_down: Dictionary = DayLight.sample(-30.0, false, -10.0, 1.0, false, "night", "clear", true)
	check.call(is_equal_approx(moon_down["sun_energy"], 0.0) and is_equal_approx(moon_down["shadow_strength"], 0.0)
		and is_equal_approx(moon_down["moon_light"], 0.0), "Moon below the horizon gives no direct light, no shadow and no moonlight")
	# Phase derivation over one rise+set sweep: exact order, no flicker.
	var rising_expect := {"-25": "night", "-13": "night", "-12": "night", "-7": "night", "-6": "morning", "0": "morning", "9": "morning", "10": "day", "40": "day"}
	for alt_text in rising_expect:
		check.call(DayLight.derive_phase(float(alt_text), true) == rising_expect[alt_text], "Rising phase at alt %s is %s" % [alt_text, rising_expect[alt_text]])
	var setting_expect := {"40": "day", "10": "day", "9": "evening", "0": "evening", "-6": "evening", "-12": "night", "-25": "night"}
	for alt_text in setting_expect:
		check.call(DayLight.derive_phase(float(alt_text), false) == setting_expect[alt_text], "Setting phase at alt %s is %s" % [alt_text, setting_expect[alt_text]])
	var visits: Array = []
	var phase_now := ""
	var shadow_prev := false
	var shadow_switches := 0
	for step in 241:
		var alt := -25.0 + float(step) * (85.0 / 120.0) if step <= 120 else 60.0 - float(step - 120) * (85.0 / 120.0)
		var rising := step <= 120
		var derived := DayLight.derive_phase(alt, rising, phase_now)
		if derived != phase_now:
			phase_now = derived
			visits.append(derived)
		var sampled: Dictionary = DayLight.sample(alt, rising, 30.0, 0.5, true, phase_now, "clear", true, shadow_prev)
		if bool(sampled["shadow_low"]) != shadow_prev and step > 0:
			shadow_switches += 1
		shadow_prev = bool(sampled["shadow_low"])
	check.call(visits == ["night", "morning", "day", "evening", "night"], "Automatic phase order over a full Sun sweep is night-morning-day-evening-night (got %s)" % str(visits))
	check.call(shadow_switches <= 2, "Shadow mask set switches at most twice per automatic day (got %d)" % shadow_switches)
	var dawn_blend: Dictionary = DayLight.sample(-4.0, true, -8.0, 0.2, true, "night", "clear", true)
	var blend: Dictionary = dawn_blend["phase_blend"]
	check.call(is_equal_approx(float(blend.get("morning", 0.0)) + float(blend.get("day", 0.0)), 1.0) and float(blend.get("morning", 0.0)) > 0.2
		and bool(dawn_blend["lights_on"]), "Automatic dawn blends Morning into Day with lamps on")
	var noon_auto: Dictionary = DayLight.sample(35.0, true, 30.0, 0.5, true, "night", "clear", true)
	check.call(noon_auto["phase_blend"] == {"day": 1.0} and not noon_auto["lights_on"] and not noon_auto["shadow_low"], "Automatic noon is the pure Day keyframe with lamps off and the high shadow set")
	# SkyTime day clock on the summer clock date (neighbours included:
	# the balanced boundaries are built around today's noon from them).
	var time = SkyTime.new()
	var date: Array = time.clock_civil_date("summer", false, 0.0)
	var date_offset := time.clock_offset_minutes("summer", false, 0.0)
	var events: Dictionary = SunMoon.sun_events(int(date[0]), int(date[1]), int(date[2]), 49.0, 16.0, date_offset, time.clock_use_eu_dst())
	var prev_fields := SkyMath.calendar_from_julian_date(SkyMath.julian_date(int(date[0]), int(date[1]), int(date[2]), 12, 0, 0.0, 0) - 1.0)
	var next_fields := SkyMath.calendar_from_julian_date(SkyMath.julian_date(int(date[0]), int(date[1]), int(date[2]), 12, 0, 0.0, 0) + 1.0)
	var events_prev: Dictionary = SunMoon.sun_events(int(prev_fields["year"]), int(prev_fields["month"]), int(prev_fields["day"]), 49.0, 16.0, date_offset, time.clock_use_eu_dst())
	var events_next: Dictionary = SunMoon.sun_events(int(next_fields["year"]), int(next_fields["month"]), int(next_fields["day"]), 49.0, 16.0, date_offset, time.clock_use_eu_dst())
	var bounds: Array = SkyTime.cycle_boundaries(events_prev, events, events_next)
	check.call(not bounds.is_empty(), "Cycle boundaries build around the summer noon")
	time.set_clock_events(time.clock_date_key("summer", false, 0.0), events, events_prev, events_next)
	time.clock_mode = "manual"
	time.set_manual_phase("morning")
	check.call(absf((time.resolve_jd_utc("summer", false, 0.0) - float(bounds[2])) * 86400.0 + 600.0) < 2.0, "Manual Morning anchors at sunrise minus ten minutes")
	time.set_manual_phase("evening")
	check.call(absf((time.resolve_jd_utc("summer", false, 0.0) - float(bounds[4])) * 86400.0 - 900.0) < 2.0, "Manual Evening anchors at sunset plus fifteen minutes")
	time.set_manual_phase("night")
	check.call(absf((time.resolve_jd_utc("summer", false, 0.0) - float(bounds[0])) * 86400.0 + 5400.0) < 2.0, "Manual Night anchors at solar midnight minus ninety minutes")
	time.set_manual_phase("day")
	check.call(absf((time.resolve_jd_utc("summer", false, 0.0) - float(bounds[3])) * 86400.0 + 7200.0) < 2.0, "Manual Day anchors two hours before solar noon")
	time.set_manual_phase("morning")
	var window: float = time.manual_window_seconds()
	time.advance_manual_clock(1000000.0, false)
	check.call(is_equal_approx(time.manual_elapsed_seconds, window) and window > 0.0 and absf((time.resolve_jd_utc("summer", false, 0.0) - time.manual_anchor_jd()) * 86400.0 - window) < 0.01, "Manual time flows 1x and stops at the phase window edge")
	# Automatic -> manual landing beyond the phase window (review
	# P1): the instant is preserved verbatim — recomputes with the
	# same anchor must not clamp it back, and advancing must hold
	# it frozen instead of snapping to the window edge. Before the
	# anchor the elapsed is negative and flows normally again.
	var preserved_anchor: float = time.manual_anchor_jd()
	var beyond_jd := preserved_anchor + (window + 5400.0) / 86400.0
	time.set_manual_elapsed_for_jd(beyond_jd)
	check.call(absf((time.resolve_jd_utc("summer", false, 0.0) - beyond_jd) * 86400.0) < 0.01, "Manual landing past the window end preserves the instant")
	time.set_manual_phase("morning", true)
	check.call(absf((time.resolve_jd_utc("summer", false, 0.0) - beyond_jd) * 86400.0) < 0.01, "Same-anchor recompute keeps the preserved instant past the window")
	time.advance_manual_clock(60.0, false)
	check.call(absf((time.resolve_jd_utc("summer", false, 0.0) - beyond_jd) * 86400.0) < 0.01, "Manual advance beyond the window holds the instant (no snap to the edge)")
	var before_jd := preserved_anchor - 1800.0 / 86400.0
	time.set_manual_elapsed_for_jd(before_jd)
	time.advance_manual_clock(60.0, false)
	check.call(absf((time.resolve_jd_utc("summer", false, 0.0) - before_jd) * 86400.0 - 60.0) < 0.01, "Manual landing before the anchor flows from the preserved instant")
	time.clock_mode = "auto"
	time.set_clock_progress(SkyTime.BALANCED_BOUNDARIES[2])
	check.call(absf((time.resolve_jd_utc("summer", false, 0.0) - float(events["sunrise_jd_utc"])) * 86400.0) < 2.0, "Balanced progress at the sunrise boundary lands on sunrise")
	time.set_clock_progress(SkyTime.BALANCED_BOUNDARIES[4])
	check.call(absf((time.resolve_jd_utc("summer", false, 0.0) - float(events["sunset_jd_utc"])) * 86400.0) < 2.0, "Balanced progress at the sunset boundary lands on sunset")
	time.seasonal_day_length = true
	time.set_clock_progress(0.25)
	check.call(absf((time.resolve_jd_utc("summer", false, 0.0) - float(bounds[0])) * 86400.0 - 21600.0) < 2.0, "Seasonal mapping runs uniformly from solar midnight")
	time.seasonal_day_length = false
	check.call(absf(time.progress_for_jd(float(events["sunrise_jd_utc"])) - SkyTime.BALANCED_BOUNDARIES[2]) < 0.001, "Progress inverse lands sunrise on its boundary")
	time.set_manual_phase("night")
	var night_anchor_progress := time.progress_for_jd(time.manual_anchor_jd())
	check.call(night_anchor_progress > 0.85 and night_anchor_progress < 1.0, "Manual Night anchor inverts into the previous cycle (progress %f), not clipped to 0" % night_anchor_progress)
	# Polar dates: anchors and automatic resolution stay finite.
	for polar_date in [[2026, 6, 21], [2026, 12, 21]]:
		var polar_time = SkyTime.new()
		polar_time.set_clock_events("polar", SunMoon.sun_events(polar_date[0], polar_date[1], polar_date[2], 78.0, 16.0, 120, true))
		polar_time.clock_mode = "manual"
		var polar_ok := true
		for phase in ["morning", "day", "evening", "night"]:
			polar_time.set_manual_phase(phase)
			polar_ok = polar_ok and is_finite(polar_time.manual_anchor_jd()) and polar_time.manual_anchor_jd() > 0.0 and polar_time.manual_window_seconds() > 0.0 and is_finite(polar_time.resolve_jd_utc("summer", false, 0.0))
		polar_time.clock_mode = "auto"
		polar_time.set_clock_progress(0.4)
		polar_ok = polar_ok and is_finite(polar_time.resolve_jd_utc("summer", false, 0.0))
		check.call(polar_ok, "Polar date %s-%02d-%02d keeps manual anchors and automatic time finite" % [polar_date[0], polar_date[1], polar_date[2]])
	# Deterministic progress accumulation: variable deltas over ten
	# 20-minute days agree with the analytic sum far below one second.
	var clock = SkyTime.new()
	clock.time_mode = "game"
	clock.set_clock_progress(0.37)
	var total_seconds := 0.0
	var seed := 12345
	var weights: Array = []
	var weight_sum := 0.0
	for i in 97:
		seed = (1103515245 * seed + 12345) % 2147483648
		var w := 0.25 + float(seed % 1000) / 250.0
		weights.append(w)
		weight_sum += w
	for w in weights:
		var step_seconds: float = float(w) / weight_sum * 12000.0
		total_seconds += step_seconds
		clock.add_clock_progress(step_seconds / 1200.0)
	var analytic := fposmod(0.37 + total_seconds / 1200.0, 1.0)
	var error_seconds := absf(clock.clock_progress - analytic) * 1200.0
	if absf(clock.clock_progress - analytic) > 0.5:
		error_seconds = (1.0 - absf(clock.clock_progress - analytic)) * 1200.0
	check.call(error_seconds < 1.0 and clock.clock_civil_date("summer", false, 0.0) == [2026, 7, 27], "Ten variable-delta days stay deterministic (error %.4f s, date %s)" % [error_seconds, str(clock.clock_civil_date("summer", false, 0.0))])
	# Review P1/P2: a day wrap inside ONE fixed seasonal date (the
	# season_auto fraction held) always rolls the civil date by a day,
	# so the JD crosses 0.999 -> 0.001 monotonically once the next
	# date's events replace the cache (Main refreshes on rollover;
	# mirrored here). The former unoffset wrap under season_auto
	# returned to the same cycle's start, ~a day backwards.
	for season_auto_now in [true, false]:
		var wrap_time = SkyTime.new()
		wrap_time.time_mode = "game"
		wrap_time.clock_mode = "auto"
		wrap_time.set_clock_progress(0.999)
		var wdate: Array = wrap_time.clock_civil_date("summer", season_auto_now, 0.5)
		var woff: int = wrap_time.clock_offset_minutes("summer", season_auto_now, 0.5)
		var w_triple := func(at_date: Array) -> Array:
			var noon := SkyMath.julian_date(int(at_date[0]), int(at_date[1]), int(at_date[2]), 12, 0, 0.0, 0)
			var pf2 := SkyMath.calendar_from_julian_date(noon - 1.0)
			var nf2 := SkyMath.calendar_from_julian_date(noon + 1.0)
			return [
				SunMoon.sun_events(int(pf2["year"]), int(pf2["month"]), int(pf2["day"]), 49.0, 16.0, woff, true),
				SunMoon.sun_events(int(at_date[0]), int(at_date[1]), int(at_date[2]), 49.0, 16.0, woff, true),
				SunMoon.sun_events(int(nf2["year"]), int(nf2["month"]), int(nf2["day"]), 49.0, 16.0, woff, true),
			]
		var w_events: Array = w_triple.call(wdate)
		wrap_time.set_clock_events("wrap", w_events[1], w_events[0], w_events[2])
		var wrap_before: float = wrap_time.resolve_jd_utc("summer", season_auto_now, 0.5)
		var wraps_now: int = wrap_time.add_clock_progress(0.002)
		var ndate: Array = wrap_time.clock_civil_date("summer", season_auto_now, 0.5)
		var n_events: Array = w_triple.call(ndate)
		wrap_time.set_clock_events("wrap-next", n_events[1], n_events[0], n_events[2])
		var wrap_after: float = wrap_time.resolve_jd_utc("summer", season_auto_now, 0.5)
		var shifted := SkyMath.calendar_from_julian_date(SkyMath.julian_date(int(wdate[0]), int(wdate[1]), int(wdate[2]), 12, 0, 0.0, 0) + 1.0)
		var expect_next := [int(shifted["year"]), int(shifted["month"]), int(shifted["day"])]
		check.call(wraps_now == 1 and ndate == expect_next and wrap_after > wrap_before and (wrap_after - wrap_before) * 86400.0 < 7200.0,
			"Day wrap 0.999 -> 0.001 rolls the civil date and stays monotonic (season_auto=%s, step %.1f s)" % [str(season_auto_now), (wrap_after - wrap_before) * 86400.0])
	# Review fix3 corrected rule: used = max(seasonal date now,
	# cycle_floor) everywhere, and a wrap sets the floor to
	# used-at-the-end-of-the-ending-cycle + 1. Summer window
	# 2026-06-01..09-01 (92 days): fraction 0.10 sits on Jun 10,
	# fraction 0.50 on Jul 17.
	var rule_time = SkyTime.new()
	rule_time.time_mode = "game"
	rule_time.clock_mode = "auto"
	rule_time.set_clock_progress(0.99)
	var rule_wraps1: int = rule_time.add_clock_progress(0.02, "summer", true, 0.10)
	var rule_date1: Array = rule_time.clock_civil_date("summer", true, 0.10)
	check.call(rule_wraps1 == 1 and rule_date1 == [2026, 6, 11] and rule_time.day_date_offset == 0, "First wrap at fraction 0.10 floors the next cycle at Jun 11 (got %s, offset %d)" % [str(rule_date1), rule_time.day_date_offset])
	# Mid-cycle the used date follows the seasonal date past the
	# floor (the former wrap-assigned pin rewound this at wrap 2).
	var rule_mid: Array = rule_time.clock_civil_date("summer", true, 0.50)
	check.call(rule_mid == [2026, 7, 17], "Mid-cycle used date follows the seasonal date past the floor (got %s)" % str(rule_mid))
	rule_time.set_clock_progress(0.99)
	var rule_wraps2: int = rule_time.add_clock_progress(0.02, "summer", true, 0.50)
	var rule_date2: Array = rule_time.clock_civil_date("summer", true, 0.50)
	check.call(rule_wraps2 == 1 and rule_date2 == [2026, 7, 18] and rule_time.day_date_offset == 0, "Second wrap floors at used-at-end + 1 (Jul 18), never rewinding to the first wrap's date (got %s, offset %d)" % [str(rule_date2), rule_time.day_date_offset])
	rule_time.set_clock_progress(0.99)
	rule_time.add_clock_progress(0.02, "summer", true, 0.50)
	var rule_date3: Array = rule_time.clock_civil_date("summer", true, 0.50)
	check.call(rule_date3 == [2026, 7, 19] and rule_time.day_date_offset == 0, "Held seasonal fraction walks the date by one day per wrap (got %s, offset %d)" % [str(rule_date3), rule_time.day_date_offset])
	# An outside write to the signed shift drops the floor: the next
	# wrap re-derives used-at-end from the live date (Jul 17), not
	# the stale floor (Jul 19 would land on Jul 20 here).
	rule_time.day_date_offset = 0
	rule_time.set_clock_progress(0.99)
	rule_time.add_clock_progress(0.02, "summer", true, 0.50)
	var rule_date4: Array = rule_time.clock_civil_date("summer", true, 0.50)
	check.call(rule_date4 == [2026, 7, 18] and rule_time.day_date_offset == 0, "Outside shift write drops the cycle floor (got %s, offset %d)" % [str(rule_date4), rule_time.day_date_offset])
	# Explicit source-change reset: floor := seasonal date now, the
	# used date returns to it, and the next wrap adds exactly one day.
	rule_time.reset_cycle_floor("summer", true, 0.50)
	var rule_date5: Array = rule_time.clock_civil_date("summer", true, 0.50)
	check.call(rule_date5 == [2026, 7, 17], "reset_cycle_floor returns the used date to the seasonal date (got %s)" % str(rule_date5))
	rule_time.set_clock_progress(0.99)
	rule_time.add_clock_progress(0.02, "summer", true, 0.50)
	var rule_date6: Array = rule_time.clock_civil_date("summer", true, 0.50)
	check.call(rule_date6 == [2026, 7, 18], "Wrap after reset adds exactly one day (got %s)" % str(rule_date6))
	# Hybrid real date + game clock: the real date stands still, so a
	# wrap must still roll the used date forward (review round 5).
	var hybrid_time = SkyTime.new()
	hybrid_time.time_mode = "real_date_game_time"
	hybrid_time.clock_mode = "auto"
	hybrid_time.real_now_provider = func() -> float: return 1781870400.0
	var hybrid_before: Array = hybrid_time.clock_civil_date("summer", false, 0.5)
	hybrid_time.set_clock_progress(0.99)
	hybrid_time.add_clock_progress(0.02, "summer", false, 0.5)
	var hybrid_after: Array = hybrid_time.clock_civil_date("summer", false, 0.5)
	var hybrid_next := Time.get_datetime_dict_from_unix_time(int(1781870400.0 + 86400.0))
	check.call(hybrid_after == [int(hybrid_next["year"]), int(hybrid_next["month"]), int(hybrid_next["day"])],
		"Hybrid real date + game clock rolls the date at a day wrap (before %s, after %s)" % [str(hybrid_before), str(hybrid_after)])


## Independent-review regressions (Codex Sol, aae78df): balanced-day
## monotonicity across DST/polar/equator dates from neighbour event
## lists, DayLight continuity through a below-horizon culmination,
## the warm-window threshold and the time-jump passthrough.
static func _review_checks(check: Callable) -> void:
	var cases: Array = [
		[[2026, 10, 24], [2026, 10, 25], [2026, 10, 26], 49.0, 16.0, 120, true, false, "DST fall-back day 2026-10-25"],
		[[2026, 3, 28], [2026, 3, 29], [2026, 3, 30], 49.0, 16.0, 120, true, false, "DST spring-forward day 2026-03-29"],
		[[2026, 6, 20], [2026, 6, 21], [2026, 6, 22], 0.0, 0.0, 0, false, false, "equator summer day in UTC"],
		[[2026, 6, 20], [2026, 6, 21], [2026, 6, 22], 78.0, 16.0, 120, true, true, "polar day"],
		[[2026, 12, 20], [2026, 12, 21], [2026, 12, 22], 78.0, 16.0, 120, true, true, "polar night"],
		[[2026, 12, 20], [2026, 12, 21], [2026, 12, 22], 49.0, 16.0, 120, true, false, "midwinter day"],
	]
	for case in cases:
		var ev_prev: Dictionary = SunMoon.sun_events(case[0][0], case[0][1], case[0][2], case[3], case[4], case[5], case[6])
		var ev_cur: Dictionary = SunMoon.sun_events(case[1][0], case[1][1], case[1][2], case[3], case[4], case[5], case[6])
		var ev_next: Dictionary = SunMoon.sun_events(case[2][0], case[2][1], case[2][2], case[3], case[4], case[5], case[6])
		var bounds: Array = SkyTime.cycle_boundaries(ev_prev, ev_cur, ev_next)
		if not case[7]:
			var ascending := not bounds.is_empty()
			for i in bounds.size() - 1:
				ascending = ascending and float(bounds[i]) < float(bounds[i + 1])
			check.call(ascending, "Cycle boundaries ascend for %s" % case[8])
		var sweep_time = SkyTime.new()
		sweep_time.set_clock_events("case", ev_cur, ev_prev, ev_next)
		sweep_time.clock_mode = "auto"
		var monotonic := true
		var prev_jd := -INF
		for step in 720:
			sweep_time.set_clock_progress(float(step) / 720.0)
			var jd_now: float = sweep_time.resolve_jd_utc("summer", false, 0.0)
			if jd_now < prev_jd - 1e-9 or not is_finite(jd_now):
				monotonic = false
				break
			prev_jd = jd_now
		check.call(monotonic, "Balanced JD never runs backwards over a full cycle (%s)" % case[8])
	# Culmination below the horizon (polar night, max ~-3.04 deg): the
	# rising and setting branches cross-fade at the culmination, so
	# consecutive samples through the flip differ by a small step only.
	var culmination := -3.04
	var rise_at_top: Dictionary = DayLight.sample(culmination, true, -20.0, 0.0, true, "night", "clear", true, false, 0.0, culmination)
	var set_at_top: Dictionary = DayLight.sample(culmination, false, -20.0, 0.0, true, "night", "clear", true, false, 0.0, culmination)
	var top_gap := absf((rise_at_top["sky_top"] as Color).r - (set_at_top["sky_top"] as Color).r) \
		+ absf(rise_at_top["ambient_energy"] - set_at_top["ambient_energy"])
	check.call(top_gap < 0.02, "DayLight is continuous at a below-horizon culmination (gap %f)" % top_gap)
	var raw_rise: Dictionary = DayLight.sample(culmination, true, -20.0, 0.0, true, "night", "clear", true)
	var raw_set: Dictionary = DayLight.sample(culmination, false, -20.0, 0.0, true, "night", "clear", true)
	var raw_gap := absf((raw_rise["sky_top"] as Color).r - (raw_set["sky_top"] as Color).r)
	check.call(raw_gap > 0.02, "Without culmination data the branches still differ at the top (gap %f, documents the fixed jump)" % raw_gap)
	var worst_step := 0.0
	var prev_sample: Dictionary = {}
	for step in 161:
		var alt := -14.0 + float(step) * 0.14 if step <= 80 else -2.8 - float(step - 80) * 0.14
		var sampled: Dictionary = DayLight.sample(alt, step <= 80, -20.0, 0.0, true, "night", "clear", true, false, 0.0, culmination)
		if not prev_sample.is_empty():
			var c: Color = sampled["sky_top"]
			var p: Color = prev_sample["sky_top"]
			worst_step = maxf(worst_step, absf(c.r - p.r) + absf(c.g - p.g) + absf(c.b - p.b))
		prev_sample = sampled
	check.call(worst_step < 0.05, "DayLight steps through the low culmination stay small (worst %f)" % worst_step)
	# Warm windows follow the lamp threshold continuously (auto Morning
	# at +1.5 deg: lamps off and windows fully cold; below, warming).
	check.call(is_equal_approx(DayLight.sample(5.0, true, 30.0, 0.5, true, "morning", "clear", true)["window_warmth"], 0.0)
		and is_equal_approx(DayLight.sample(1.5, true, 30.0, 0.5, true, "morning", "clear", true)["window_warmth"], 0.0)
		and float(DayLight.sample(0.0, true, 30.0, 0.5, true, "morning", "clear", true)["window_warmth"]) > 0.2
		and is_equal_approx(DayLight.sample(-3.0, true, 30.0, 0.5, true, "morning", "clear", true)["window_warmth"], 1.0), "Automatic window warmth fades out at the +1.5 deg lamp threshold")
	check.call(is_equal_approx(DayLight.sample(40.0, true, 30.0, 0.5, false, "day", "clear", true)["window_warmth"], 0.0)
		and is_equal_approx(DayLight.sample(-4.0, false, 30.0, 0.5, false, "evening", "clear", true)["window_warmth"], 1.0), "Manual window warmth follows the keyframe lamp state")
	# The time-jump flag rides on the sample for light, stars and discs.
	var jumped: Dictionary = DayLight.sample(0.0, false, 10.0, 0.5, true, "evening", "clear", true, false, 0.0, NAN, true)
	check.call(bool(jumped.get("time_jump", false)), "DayLight sample carries the time-jump flag")


## Review P1 (DST offsets): every displayed event carries the offset
## of its own instant (spring sunrise is already CEST while the
## displayed hour is still CET; autumn sunset is CET while the early
## morning is still CEST), and a frozen "real" sky keeps the offset
## of the frozen instant across a DST change instead of following
## the live system bias.
static func _dst_offset_checks(check: Callable) -> void:
	var eu_time = SkyTime.new()
	# The game source follows the EU rule on any system zone (CI runs in UTC).
	eu_time.time_mode = "game"
	var spring_early := SkyMath.julian_date(2026, 3, 29, 0, 30, 0.0, 0)
	var spring_late := SkyMath.julian_date(2026, 3, 29, 1, 30, 0.0, 0)
	check.call(eu_time.offset_at_jd(spring_early) == 60 and eu_time.offset_at_jd(spring_late) == 120,
		"EU offset flips at the spring transition instant (2026-03-29 01:00 UTC)")
	var spring_events: Dictionary = SunMoon.sun_events(2026, 3, 29, 49.0, 16.0, 60, true)
	var spring_rise := float(spring_events["sunrise_jd_utc"])
	check.call(eu_time.offset_at_jd(spring_rise) == 120,
		"Spring sunrise on the DST day formats with its own CEST offset")
	var rise_cet := SkyMath.calendar_from_julian_date(spring_rise + 60.0 / 1440.0)
	var rise_cest := SkyMath.calendar_from_julian_date(spring_rise + 120.0 / 1440.0)
	check.call(int(rise_cest["hour"]) == int(rise_cet["hour"]) + 1,
		"Per-event offset moves the spring sunrise by exactly the DST hour")
	var autumn_early := SkyMath.julian_date(2026, 10, 25, 0, 30, 0.0, 0)
	var autumn_late := SkyMath.julian_date(2026, 10, 25, 1, 30, 0.0, 0)
	check.call(eu_time.offset_at_jd(autumn_early) == 120 and eu_time.offset_at_jd(autumn_late) == 60,
		"EU offset flips at the autumn transition instant (2026-10-25 01:00 UTC)")
	var autumn_events: Dictionary = SunMoon.sun_events(2026, 10, 25, 49.0, 16.0, 120, true)
	var autumn_set := float(autumn_events["sunset_jd_utc"])
	check.call(eu_time.offset_at_jd(autumn_set) == 60,
		"Autumn sunset on the DST day formats with its own CET offset")
	# Frozen "real" source across the spring transition: the injected
	# providers place the live clock before/after 01:00 UTC while the
	# pause holds the frozen JD (and its CET offset) in between.
	var holder := {"unix": SkyMath.unix_from_calendar(2026, 3, 29, 0, 30, 0.0, 0)}
	var real_time = SkyTime.new()
	real_time.time_mode = "real"
	real_time.real_now_provider = func() -> float: return float(holder["unix"])
	real_time.real_offset_provider = func(unix_sec: float) -> int:
		return SkyTime.eu_dst_offset_minutes_at_jd(SkyMath.julian_date_from_unix(unix_sec))
	var real_jd0: float = real_time.resolve_jd_utc()
	check.call(real_time.offset_at_jd(real_jd0) == 60, "Real source before the spring transition reads CET")
	real_time.time_paused = true
	var frozen_jd: float = real_time.resolve_jd_utc()
	holder["unix"] = float(holder["unix"]) + 7200.0
	check.call(is_equal_approx(frozen_jd, real_jd0) and real_time.offset_at_jd(frozen_jd) == 60,
		"Frozen real JD keeps its CET offset after the DST change")
	check.call(real_time.offset_at_jd(SkyMath.julian_date_from_unix(float(holder["unix"]))) == 120,
		"Per-instant real offset answers CEST after the transition")
	real_time.time_paused = false
	var live_jd: float = real_time.resolve_jd_utc()
	check.call(absf((live_jd - real_jd0) * 86400.0 - 7200.0) < 1.0 and real_time.offset_at_jd(live_jd) == 120,
		"Unfrozen real source follows the injected clock into CEST")
	# Production zone detection (no per-instant offset provider): a
	# central-European system zone answers the EU rule at the EVENT
	# instant in the real, hybrid and custom (CET/CEST offset) sources,
	# whichever side of the transition "now" sits on. Godot 4.7 exposes
	# only the current bias/name, so tests inject the zone description.
	var eu_zone := func() -> Dictionary: return {"bias": 60, "name": "Central Europe Standard Time"}
	for mode in ["real", "real_date_game_time", "custom"]:
		var zoned = SkyTime.new()
		zoned.time_mode = mode
		zoned.utc_offset_minutes = 60
		zoned.system_zone_provider = eu_zone
		check.call(zoned.offset_at_jd(spring_early) == 60 and zoned.offset_at_jd(spring_rise) == 120
			and zoned.offset_at_jd(autumn_early) == 120 and zoned.offset_at_jd(autumn_set) == 60,
			"EU system zone answers per-instant offsets in the %s source (spring rise %d, autumn set %d)" % [mode, zoned.offset_at_jd(spring_rise), zoned.offset_at_jd(autumn_set)])
	# "Now" after the spring transition must not rewrite the CET moment
	# before it (and vice versa in autumn): the EU rule follows the
	# asked instant, never the live bias.
	var eu_real = SkyTime.new()
	eu_real.time_mode = "real"
	eu_real.system_zone_provider = eu_zone
	eu_real.real_now_provider = func() -> float: return SkyMath.unix_from_calendar(2026, 3, 29, 0, 30, 0.0, 0)
	check.call(eu_real.offset_at_jd(spring_rise) == 120, "Real source displayed before the spring transition formats its sunrise as CEST")
	eu_real.real_now_provider = func() -> float: return SkyMath.unix_from_calendar(2026, 7, 15, 12, 0, 0.0, 0)
	check.call(eu_real.offset_at_jd(spring_early) == 60 and eu_real.offset_at_jd(autumn_set) == 60,
		"Real source displayed in summer formats the spring morning and autumn sunset as CET")
	eu_real.real_now_provider = func() -> float: return SkyMath.unix_from_calendar(2026, 10, 25, 0, 30, 0.0, 0)
	check.call(eu_real.offset_at_jd(autumn_early) == 120, "Real source displayed before the autumn transition formats the early morning as CEST")
	# Frozen on an EU zone: the displayed instant keeps CET while an
	# event after the transition still answers with its own CEST.
	eu_real.real_now_provider = func() -> float: return SkyMath.unix_from_calendar(2026, 3, 29, 0, 30, 0.0, 0)
	var eu_frozen_jd: float = eu_real.resolve_jd_utc()
	eu_real.time_paused = true
	eu_real.resolve_jd_utc()
	eu_real.real_now_provider = func() -> float: return SkyMath.unix_from_calendar(2026, 7, 15, 12, 0, 0.0, 0)
	check.call(eu_real.offset_at_jd(eu_frozen_jd) == 60 and eu_real.offset_at_jd(spring_rise) == 120,
		"Frozen EU real sky keeps CET at the frozen instant and CEST at the later event")
	# Custom keeps an explicit non-CET offset even on an EU host zone.
	var custom_other = SkyTime.new()
	custom_other.time_mode = "custom"
	custom_other.utc_offset_minutes = -300
	custom_other.system_zone_provider = eu_zone
	check.call(custom_other.offset_at_jd(spring_rise) == -300 and custom_other.offset_at_jd(autumn_set) == -300,
		"Custom source keeps its explicit -300 offset on an EU host zone")
	# A named non-EU zone at the same +60 bias is not EU-central: the
	# current bias answers (documented limitation, Godot has no
	# per-instant zone API).
	var west_real = SkyTime.new()
	west_real.time_mode = "real"
	west_real.utc_offset_minutes = 60
	west_real.system_zone_provider = func() -> Dictionary: return {"bias": 60, "name": "West Africa Standard Time"}
	west_real.real_now_provider = func() -> float: return SkyMath.unix_from_calendar(2026, 3, 29, 0, 30, 0.0, 0)
	check.call(west_real.offset_at_jd(spring_rise) == 60, "Named non-EU zone keeps the current bias (no DST rule applied)")
	# Review P2: a custom source with an EXPLICIT offset formats and
	# builds windows with it verbatim, even on a central-European
	# host zone — entered 22:30 at +01:00 stays 22:30 (21:30 UTC),
	# never rewritten to the EU-rule 23:30. Without the explicit
	# flag the configured offset keeps the EU behaviour above.
	var explicit_state := SkyState.new()
	explicit_state.set_custom_datetime(2026, 7, 15, 22, 30, 0.0, 60)
	explicit_state.time.system_zone_provider = eu_zone
	var explicit_jd: float = explicit_state.resolve_jd_utc()
	var explicit_fields := SkyMath.calendar_from_julian_date(explicit_jd + float(explicit_state.time.offset_at_jd(explicit_jd)) / 1440.0)
	check.call(explicit_state.time.offset_at_jd(explicit_jd) == 60 and int(explicit_fields["hour"]) == 22 and int(explicit_fields["minute"]) == 30,
		"Explicit custom +01:00 in summer keeps the entered 22:30 (offset %d, shown %02d:%02d)" % [explicit_state.time.offset_at_jd(explicit_jd), int(explicit_fields["hour"]), int(explicit_fields["minute"])])
	check.call(not explicit_state.time.clock_use_eu_dst() and explicit_state.time.clock_offset_minutes() == 60,
		"Explicit custom keeps fixed-offset civil windows (no EU rule)")
	var implicit_custom = SkyTime.new()
	implicit_custom.time_mode = "custom"
	implicit_custom.utc_offset_minutes = 60
	implicit_custom.system_zone_provider = eu_zone
	check.call(implicit_custom.clock_use_eu_dst() and implicit_custom.offset_at_jd(spring_rise) == 120,
		"Custom without an explicit offset keeps the EU rule and EU windows")
	# Real and hybrid share the EU window decision with formatting.
	for zone_mode in ["real", "real_date_game_time"]:
		var zoned_window = SkyTime.new()
		zoned_window.time_mode = zone_mode
		zoned_window.system_zone_provider = eu_zone
		check.call(zoned_window.clock_use_eu_dst(), "EU zone uses EU civil windows in the %s source" % zone_mode)
	# The hybrid source runs on the game clock, so it follows the EU rule
	# on ANY device zone, exactly like "game" (CI itself runs in UTC).
	for far_zone in [{"bias": 0, "name": "Coordinated Universal Time"}, {"bias": -480, "name": "Pacific Standard Time"}]:
		var far_time = SkyTime.new()
		far_time.time_mode = "real_date_game_time"
		far_time.system_zone_provider = func() -> Dictionary: return far_zone
		check.call(far_time.offset_at_jd(spring_early) == 60 and far_time.offset_at_jd(spring_late) == 120
			and far_time.offset_at_jd(autumn_early) == 120 and far_time.offset_at_jd(autumn_late) == 60,
			"Hybrid source follows the EU rule on a %s device" % far_zone["name"])
		check.call(far_time.clock_use_eu_dst() and far_time.window_rule_tag() == "eu", "Hybrid source uses EU civil windows on a %s device" % far_zone["name"])
		far_time.real_now_provider = func() -> float: return SkyMath.unix_from_calendar(2026, 7, 15, 18, 0, 0.0, 0)
		check.call(absf(far_time.resolve_jd_utc() - SkyMath.julian_date(2026, 7, 15, 22, 0, 0.0, 120)) < 1e-9, "Hybrid summer night hour resolves as 22:00 CEST on a %s device" % far_zone["name"])
		far_time.utc_offset_minutes = -300
		check.call(not far_time.clock_use_eu_dst() and far_time.offset_at_jd(spring_late) == -300, "Hybrid source keeps a configured non-CET offset on a %s device" % far_zone["name"])
	var west_window = SkyTime.new()
	west_window.time_mode = "real"
	west_window.system_zone_provider = func() -> Dictionary: return {"bias": 60, "name": "West Africa Standard Time"}
	check.call(not west_window.clock_use_eu_dst(), "Non-EU zone keeps configured-offset windows in the real source")
	# Review P2 (round 2): implicit custom (entered fields only, no
	# explicit offset) converts the entered civil time with the
	# same EU rule the panel formats with — summer entered 22:30
	# at the CET/CEST pair resolves as CEST and reads back 22:30,
	# never fixed +01:00 in and +02:00 out. Explicit stays verbatim.
	var implicit_state := SkyState.new()
	implicit_state.time_mode = "custom"
	implicit_state.custom_year = 2026
	implicit_state.custom_month = 7
	implicit_state.custom_day = 15
	implicit_state.custom_hour = 22
	implicit_state.custom_minute = 30
	implicit_state.utc_offset_minutes = 60
	implicit_state.time.system_zone_provider = eu_zone
	var implicit_jd: float = implicit_state.resolve_jd_utc()
	var implicit_fields := SkyMath.calendar_from_julian_date(implicit_jd + float(implicit_state.time.offset_at_jd(implicit_jd)) / 1440.0)
	check.call(absf(implicit_jd - SkyMath.julian_date(2026, 7, 15, 22, 30, 0.0, 120)) < 1e-9 and int(implicit_fields["hour"]) == 22 and int(implicit_fields["minute"]) == 30,
		"Implicit custom summer entered 22:30 resolves CEST and reads back 22:30")
	implicit_state.custom_month = 1
	var implicit_winter_jd: float = implicit_state.resolve_jd_utc()
	check.call(absf(implicit_winter_jd - SkyMath.julian_date(2026, 1, 15, 22, 30, 0.0, 60)) < 1e-9,
		"Implicit custom winter entered 22:30 resolves CET")
	implicit_state.set_custom_datetime(2026, 7, 15, 22, 30, 0.0, 60)
	check.call(absf(implicit_state.resolve_jd_utc() - SkyMath.julian_date(2026, 7, 15, 22, 30, 0.0, 60)) < 1e-9,
		"Explicit custom summer resolves at the entered fixed +01:00")


## Review P2 (jump delivery): a DayLight time jump is consumed by the
## sky exactly once per jump id — the fade snaps and the discs
## resample on that frame (even a 30-minute leap, below the 1-hour
## BODY_JUMP and inside the 250 ms throttle), and the flag idling in
## the stored sample does not force a body pass every frame.
static func _jump_delivery_checks(check: Callable) -> void:
	var sky = AstronomicalSky.new()
	sky.state = SkyState.new()
	sky.state.set_custom_datetime(2026, 7, 15, 22, 0, 0.0, 120)
	var source = WorldState.new()
	source.day_phase = "night"
	source.day_light_sample = {"star_visibility": 1.0, "twilight_factor": 0.0, "moon_light": 0.0, "time_jump": true, "time_jump_id": 7}
	source.day_light_revision = 3
	sky.refresh(source, 0.0, false)
	var samples_first: int = sky.body_samples
	check.call(samples_first >= 1 and sky.body_updates == 1 and is_equal_approx(sky._visibility, 1.0),
		"First jump sample snaps the fade and samples the discs (samples %d, updates %d)" % [samples_first, sky.body_updates])
	for i in 5:
		sky.refresh(source, 0.0, false)
	check.call(sky.body_updates == 1 and sky.body_samples == samples_first,
		"Stored jump flag does not re-deliver per frame (updates %d, samples %d)" % [sky.body_updates, sky.body_samples])
	# A 30-minute leap (under BODY_JUMP_JD, inside the real throttle)
	# with a fresh jump id must resample exactly at the new instant.
	sky.state.set_custom_datetime(2026, 7, 15, 22, 30, 0.0, 120)
	source.day_light_sample = {"star_visibility": 1.0, "twilight_factor": 0.0, "moon_light": 0.0, "time_jump": true, "time_jump_id": 8}
	sky.refresh(source, 0.0, false)
	check.call(sky.body_samples == samples_first + 1 and sky.body_updates == 2,
		"30-minute jump resamples the discs once despite the throttle (samples %d, updates %d)" % [sky.body_samples, sky.body_updates])
	for i in 3:
		sky.refresh(source, 0.0, false)
	check.call(sky.body_updates == 2, "Second jump also delivers exactly once (updates %d)" % sky.body_updates)
	sky.free()


## Polish pass, Moon dark limb: the unlit part must not read as a black
## dot. The CPU fallback bake takes the sky colour at the Moon's
## altitude (plus a day factor): lit pixels must be identical for two
## very different skies, dark pixels must track the sky luminance
## within a small tolerance in both, alpha stays 1 inside the disc
## (star occlusion), and the shader keeps its opaque depth contract
## with the same sky uniform. A new-Moon bake (no lit part at all)
## must never drop near black against a night sky.
static func _moon_dark_checks(check: Callable) -> void:
	# Reverse-verification guard: on the pre-polish code the sky-colour
	# dark-limb API does not exist; fail this check cleanly there
	# instead of aborting the whole run on a missing-method error.
	var probe = AstronomicalSky.new()
	var api_ok: bool = probe.has_method("sky_color_at_alt") and probe.has_method("moon_dark_color")
	probe.free()
	if not api_ok:
		check.call(false, "Moon dark limb follows the sky colour (sky_color_at_alt/moon_dark_color exist)")
		return
	var top := Color("0c1830")
	var horizon := Color("1e3150")
	# Dynamic calls below: static-typed calls to the new API would
	# fail compilation of the whole test file on pre-polish code.
	var sky_probe = AstronomicalSky.new()
	var at_horizon: Color = sky_probe.call("sky_color_at_alt", top, horizon, -5.0)
	check.call(absf(at_horizon.r - horizon.r) < 0.001 and absf(at_horizon.g - horizon.g) < 0.001 and absf(at_horizon.b - horizon.b) < 0.001, "Sky colour at/below the horizon is the horizon colour")
	var at_top: Color = sky_probe.call("sky_color_at_alt", top, horizon, 40.0)
	check.call(absf(at_top.r - top.r) < 0.001 and absf(at_top.g - top.g) < 0.001 and absf(at_top.b - top.b) < 0.001, "Sky colour high up is the top colour")
	var mid: Color = sky_probe.call("sky_color_at_alt", top, horizon, 9.0)
	sky_probe.free()
	check.call(mid.get_luminance() < horizon.get_luminance() - 0.02 and mid.get_luminance() > top.get_luminance() + 0.02, "Sky colour at mid altitude blends horizon toward top (lum %.3f)" % mid.get_luminance())
	var sky = AstronomicalSky.new()
	sky.state = SkyState.new()
	sky.update_bodies(2461062.90625, 49.0, 16.0, 0.0, "clear", true)
	var sun_local: Vector3 = sky.moon_sun_local
	var night_sky := Color("1e3150")
	var day_sky := Color("86b6e4")
	var img_night: Image = sky.call("build_fallback_moon_image", sun_local, sky.moon_q_deg, 1.0, night_sky, 0.0)
	var img_day: Image = sky.call("build_fallback_moon_image", sun_local, sky.moon_q_deg, 1.0, day_sky, 0.85)
	var size := img_night.get_width()
	var lit_same := true
	var lit_seen := 0
	var dark_seen := 0
	var night_close := true
	var day_close := true
	var alpha_ok := true
	for yy in size:
		for xx in size:
			var p := Vector2((float(xx) + 0.5) / float(size) * 2.0 - 1.0, 1.0 - (float(yy) + 0.5) / float(size) * 2.0)
			var r2 := p.dot(p)
			if r2 > 1.0:
				continue
			var n := Vector3(p.x, p.y, sqrt(1.0 - r2))
			var nd := n.dot(sun_local)
			var pn := img_night.get_pixel(xx, yy)
			var pd := img_day.get_pixel(xx, yy)
			if sqrt(r2) < 0.95:
				alpha_ok = alpha_ok and pn.a > 0.99 and pd.a > 0.99
			if nd > 0.25:
				lit_seen += 1
				lit_same = lit_same and pn == pd
			elif nd < -0.25:
				dark_seen += 1
				night_close = night_close and absf(pn.get_luminance() - night_sky.get_luminance()) <= 0.045
				day_close = day_close and absf(pd.get_luminance() - day_sky.get_luminance()) <= 0.040
	check.call(lit_seen > 50 and dark_seen > 50, "Crescent bake has both lit and dark areas (%d/%d px)" % [lit_seen, dark_seen])
	check.call(lit_same, "Fallback lit part is identical under a night sky and a day sky (sky colour only feeds the dark part)")
	check.call(night_close, "Fallback dark part luminance tracks the night sky at the Moon within 0.045")
	check.call(day_close, "Fallback dark part luminance tracks the day sky at the Moon within 0.040 (no black dot by day)")
	check.call(alpha_ok, "Fallback Moon stays fully opaque inside the disc for both skies (stars occluded)")
	# New Moon: sun_local behind the disc, the whole face is the dark
	# part; against the night horizon sky it must stay sky-close.
	var img_new: Image = sky.call("build_fallback_moon_image", Vector3(0, 0, -1), 0.0, 1.0, night_sky, 0.0)
	var new_min := 1.0
	var new_max := 0.0
	var new_alpha := true
	for yy in size:
		for xx in size:
			var p := Vector2((float(xx) + 0.5) / float(size) * 2.0 - 1.0, 1.0 - (float(yy) + 0.5) / float(size) * 2.0)
			if p.dot(p) > 1.0:
				continue
			var px := img_new.get_pixel(xx, yy)
			new_min = minf(new_min, px.get_luminance())
			new_max = maxf(new_max, px.get_luminance())
			if sqrt(p.dot(p)) < 0.95:
				new_alpha = new_alpha and px.a > 0.99
	var sky_lum := night_sky.get_luminance()
	check.call(new_alpha and new_min >= sky_lum * 0.72 and new_max <= sky_lum + 0.05, "New-Moon dark face stays within [0.72, 1.0+]x the sky luminance (min %.3f max %.3f sky %.3f), never a black dot" % [new_min, new_max, sky_lum])
	# Coverage vs fading (review P2): at fog attenuation the RESULTING
	# alpha (texture x material) must still be 1 inside the disc while
	# the colour melts to the fog sky, so a star behind the dark limb
	# cannot show through; the material alpha itself stays 1.
	var fog_sky := Color(0.35, 0.38, 0.42)
	var img_fog: Image = sky.call("build_fallback_moon_image", sun_local, sky.moon_q_deg, 1.0, fog_sky, 0.0, 0.12)
	var fog_alpha_ok := true
	var fog_dark_ok := true
	var fog_seen := 0
	for yy in size:
		for xx in size:
			var p := Vector2((float(xx) + 0.5) / float(size) * 2.0 - 1.0, 1.0 - (float(yy) + 0.5) / float(size) * 2.0)
			var r2 := p.dot(p)
			if r2 > 1.0:
				continue
			var pf := img_fog.get_pixel(xx, yy)
			if sqrt(r2) < 0.95:
				fog_alpha_ok = fog_alpha_ok and pf.a > 0.99
			var nf := Vector3(p.x, p.y, sqrt(1.0 - r2))
			if nf.dot(sun_local) < -0.25 and sqrt(r2) < 0.95:
				fog_seen += 1
				fog_dark_ok = fog_dark_ok and absf(pf.get_luminance() - fog_sky.get_luminance()) <= 0.05
	sky.set_renderer_kind("standard")
	sky.update_bodies(2461062.90625, 49.0, 16.0, 0.0, "fog", true)
	# Sentinel -1 (review P3): a missing material must FAIL here, not
	# pass vacuously against a default of 1.
	var fog_material_alpha := -1.0
	if sky._moon_std_material != null:
		fog_material_alpha = sky._moon_std_material.albedo_color.a
	check.call(fog_seen > 50 and fog_alpha_ok, "Fallback Moon texture alpha stays 1 inside the disc at fog attenuation (stars occluded, %d dark px)" % fog_seen)
	check.call(fog_dark_ok, "Fallback Moon colour melts to the fog sky at attenuation 0.12 instead of fading alpha (dark part tracks fog sky)")
	check.call(sky._moon_std_material != null, "Fallback Moon material exists for the standard renderer (alpha check below is meaningless without it)")
	check.call(is_equal_approx(fog_material_alpha, 1.0), "Fallback Moon material alpha stays 1 under fog attenuation (resulting alpha = texture x material = 1 inside the disc, got %.3f)" % fog_material_alpha)
	# Day low-crescent sky blend (review P2 round 3): by day at ~5 deg
	# altitude the dark limb AFTER the material must match the sky
	# colour at the Moon within 3/255 per channel — the horizon warmth
	# is baked into the lit part only and the material stays white
	# (tinting the material pulled the blue channel to ~0.80 where the
	# disc should melt into the sky). Fresh node: first bake is not
	# throttled. Instant: 2026-06-10 14:40 CEST (Moon 5.2 deg, Sun
	# 56.9 deg, k=0.287 by SunMoon probe; the high Sun puts the day
	# sky near full brightness, so day_mix and the attenuation melt
	# bring the limb within the tolerance).
	var day_sky_node = AstronomicalSky.new()
	day_sky_node.state = SkyState.new()
	day_sky_node.set_renderer_kind("standard")
	var day_unix := Time.get_unix_time_from_datetime_dict({"year": 2026, "month": 6, "day": 10, "hour": 12, "minute": 40, "second": 0})
	# Brightness 0.85 + fed day sky colours, as refresh() feeds them
	# from the DayLight sample in production.
	day_sky_node.update_bodies(day_unix / 86400.0 + 2440587.5, 49.0, 16.0, 0.85, "clear", true, Color(0.36, 0.56, 0.85), Color(0.74, 0.83, 0.92))
	var day_alt: float = day_sky_node.moon_alt_deg
	var day_mat = day_sky_node._moon_std_material
	var day_tex = day_mat.albedo_texture if day_mat != null else null
	var day_sky_col: Color = day_sky_node._fb_sky_current
	var day_seen := 0
	var day_max_diff := 0.0
	if day_tex != null:
		var dimg: Image = day_tex.get_image()
		var dsize := dimg.get_width()
		for yy in dsize:
			for xx in dsize:
				var p := Vector2((float(xx) + 0.5) / float(dsize) * 2.0 - 1.0, 1.0 - (float(yy) + 0.5) / float(dsize) * 2.0)
				var r2 := p.dot(p)
				if r2 > 0.72:
					continue
				var n := Vector3(p.x, p.y, sqrt(1.0 - r2))
				if n.dot(day_sky_node.moon_sun_local) >= -0.25:
					continue
				var px := dimg.get_pixel(xx, yy)
				var after := Color(px.r * day_mat.albedo_color.r, px.g * day_mat.albedo_color.g, px.b * day_mat.albedo_color.b)
				day_max_diff = maxf(day_max_diff, maxf(absf(after.r - day_sky_col.r), maxf(absf(after.g - day_sky_col.g), absf(after.b - day_sky_col.b))))
				day_seen += 1
	check.call(day_alt > 3.0 and day_alt < 8.0, "Day-low probe instant pins the Moon near 5 deg by day (alt %.1f)" % day_alt)
	check.call(day_mat != null and day_mat.albedo_color == Color(1, 1, 1), "Fallback Moon material is white by day (warmth baked into the lit part only, got %s)" % (str(day_mat.albedo_color) if day_mat != null else "null"))
	check.call(day_seen > 50 and day_max_diff <= 3.0 / 255.0, "Fallback dark limb after the material matches the day sky at the Moon within 3/255 per channel (max diff %.4f over %d px, alt %.1f)" % [day_max_diff, day_seen, day_alt])
	day_sky_node.free()
	# Shader contract (the headless checks cannot rasterize it): opaque
	# depth, the sky uniform, coverage alpha separate from fade.
	var shader_file := FileAccess.open("res://scripts/view3d/moon_disc.gdshader", FileAccess.READ)
	var shader_text := shader_file.get_as_text() if shader_file != null else ""
	check.call(shader_text.contains("depth_draw_opaque") and shader_text.contains("sky_color") and shader_text.contains("coverage") and shader_text.contains("fade_factor") and not shader_text.contains("ALPHA = alpha_factor"), "Moon shader stays depth-writing opaque with coverage alpha 1 inside the disc and attenuation into colour toward the sky")
	sky.free()


## Polish pass, night floor: a new Moon (clear, up: eff 0.25) lifts the
## landscape ambient by ~15-25 % over the pre-polish law
## k = 0.45 + 0.88*eff, the full Moon keyframe is unchanged, a
## Moon-down night stays within +25 % of the old floor, and the
## new-vs-full difference remains clearly visible.
static func _night_floor_checks(check: Callable) -> void:
	var old_k := func(eff: float) -> float:
		return 0.45 + 0.88 * eff
	var new_night: Dictionary = DayLight.sample(-30.0, false, 40.0, 0.0, false, "night", "clear", true)
	var full_night: Dictionary = DayLight.sample(-30.0, false, 40.0, 1.0, false, "night", "clear", true)
	var moon_down: Dictionary = DayLight.sample(-30.0, false, -10.0, 1.0, false, "night", "clear", true)
	var new_ratio: float = float(new_night["ambient_energy"]) / (0.21 * float(old_k.call(0.25)))
	check.call(new_ratio >= 1.15 and new_ratio <= 1.25, "New-Moon night ambient is +15..25%% over the old law (ratio %.3f, energy %.4f)" % [new_ratio, float(new_night["ambient_energy"])])
	check.call(is_equal_approx(float(full_night["ambient_energy"]), 0.21 * float(old_k.call(1.0))), "Full-Moon night ambient is unchanged (%.4f)" % float(full_night["ambient_energy"]))
	var down_ratio: float = float(moon_down["ambient_energy"]) / (0.21 * float(old_k.call(0.0)))
	check.call(down_ratio >= 1.10 and down_ratio <= 1.25, "Moon-down night floor rises by at most 25%% (ratio %.3f)" % down_ratio)
	check.call(float(full_night["ambient_energy"]) > float(new_night["ambient_energy"]) + 0.05, "Full Moon still clearly brighter than new Moon (%.3f vs %.3f)" % [float(full_night["ambient_energy"]), float(new_night["ambient_energy"])])
	check.call(new_night["ambient_color"] == Color("7b95c4") and (new_night["sky_top"] as Color).b > (new_night["sky_top"] as Color).r, "New-Moon night keeps the cold blue ambient and sky")


## Sky Date (fresh-install default + local date + session offset):
## a bare SkyTime/SkyState (tests, no persistence) stay on the
## deterministic "real_date_game_time"; the preferences fallback is
## the safe "game" (Main detects a GENUINE fresh install — no saved
## world and no stored key — and only there starts in "Teď"); an
## existing file that stores "game" is preserved verbatim, the
## civil date near
## local midnight follows
## the LOCAL day (23:30 UTC = 00:30 CET next day, 01:30 CEST next
## day in summer), the session offset shifts the hybrid base date
## (clamped, never persisted) while manual phases and the automatic
## cycle keep working on the shifted date, and the legacy
## no-clock branch resolves on the same shifted local date.
static func _sky_date_checks(check: Callable) -> void:
	var bare_time = SkyTime.new()
	check.call(bare_time.time_mode == "real_date_game_time" and bare_time.date_offset_days == 0, "Fresh SkyTime defaults to real_date_game_time at offset 0 (got %s, %d)" % [bare_time.time_mode, bare_time.date_offset_days])
	var bare_state = SkyState.new()
	check.call(bare_state.time_mode == "real_date_game_time" and bare_state.date_offset_days == 0, "Fresh SkyState defaults to real_date_game_time at offset 0")
	check.call(str(GraphicsSettings.sky_defaults().get("sky_time_mode", "")) == "game", "GraphicsSettings fallback sky_time_mode is game (an upgraded install with a saved world and no stored key stays on game)")
	for month_case in [[1, "winter"], [2, "winter"], [3, "spring"], [5, "spring"], [6, "summer"], [8, "summer"], [9, "autumn"], [11, "autumn"], [12, "winter"]]:
		check.call(SkyTime.season_for_month(int(month_case[0])) == str(month_case[1]), "season_for_month(%d) is %s" % [int(month_case[0]), str(month_case[1])])
	var season_time = SkyTime.new()
	season_time.real_now_provider = func() -> float: return SkyMath.unix_from_calendar(2026, 7, 15, 10, 0, 0.0, 0)
	season_time.real_offset_provider = func(_unix_sec: float) -> int: return 120
	check.call(season_time.real_local_season() == "summer" and season_time.local_now_hms() == [12, 0], "real_local_season + local_now_hms follow the injected local instant (got %s, %s)" % [season_time.real_local_season(), str(season_time.local_now_hms())])
	var main_script = preload("res://scripts/main.gd")
	check.call(main_script._has_day_season_cli_override(PackedStringArray(["--day-phase=night"])), "CLI day override is detected for the fresh-install gate")
	check.call(not main_script._has_day_season_cli_override(PackedStringArray(["--profile=Full"])), "No CLI day/season override without the flags")
	var directory := OS.get_cache_dir().path_join("vlacky-sky-date-checks-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(directory)
	var legacy_path := directory.path_join("legacy.cfg")
	check.call(GraphicsSettings.save_sky(legacy_path, {"sky_time_mode": "game"}) == OK, "Legacy preferences with sky_time_mode=game save (temp dir)")
	check.call(str(GraphicsSettings.load_sky(legacy_path).get("sky_time_mode", "")) == "game", "Existing saved sky_time_mode=game is preserved, never migrated")
	var no_key_path := directory.path_join("no-key.cfg")
	check.call(GraphicsSettings.save_sky(no_key_path, {"sky_mode": "classic"}) == OK, "Preferences without the time-mode key save (temp dir)")
	check.call(str(GraphicsSettings.load_sky(no_key_path).get("sky_time_mode", "")) == "game", "A missing sky_time_mode key yields the safe game fallback")
	check.call(str(GraphicsSettings.load_sky(directory.path_join("missing.cfg")).get("sky_time_mode", "")) == "game", "A missing preferences file yields the safe game fallback")
	check.call(not GraphicsSettings.has_sky_time_mode(no_key_path) and not GraphicsSettings.has_sky_time_mode(directory.path_join("missing.cfg")) and GraphicsSettings.has_sky_time_mode(legacy_path), "has_sky_time_mode separates stored choices from the fresh-install fallback")
	DirAccess.remove_absolute(legacy_path)
	DirAccess.remove_absolute(no_key_path)
	DirAccess.remove_absolute(directory)
	# Local date near midnight: 23:30 UTC is already the NEXT local
	# day at +01:00 (and at CEST +02:00 in summer) — never the UTC day.
	var holder := {"unix": SkyMath.unix_from_calendar(2026, 1, 15, 23, 30, 0.0, 0)}
	for mode in ["real", "real_date_game_time"]:
		var local_time = SkyTime.new()
		local_time.time_mode = mode
		local_time.real_now_provider = func() -> float: return float(holder["unix"])
		local_time.real_offset_provider = func(_unix_sec: float) -> int: return 60
		check.call(local_time.local_today_date() == [2026, 1, 16], "23:30 UTC at +01:00 resolves to the local next day in the %s source (got %s)" % [mode, str(local_time.local_today_date())])
		check.call(local_time._base_civil_date("summer", false, 0.5) == [2026, 1, 16], "Base civil date near midnight is the local day in the %s source" % mode)
	holder["unix"] = SkyMath.unix_from_calendar(2026, 7, 15, 23, 30, 0.0, 0)
	var cest_time = SkyTime.new()
	cest_time.time_mode = "real_date_game_time"
	cest_time.real_now_provider = func() -> float: return float(holder["unix"])
	cest_time.real_offset_provider = func(unix_sec: float) -> int: return SkyTime.eu_dst_offset_minutes_at_jd(SkyMath.julian_date_from_unix(unix_sec))
	check.call(cest_time.local_today_date() == [2026, 7, 16], "23:30 UTC at CEST resolves to the local next day (got %s)" % str(cest_time.local_today_date()))
	# The session offset shifts the hybrid base date and nothing else.
	holder["unix"] = SkyMath.unix_from_calendar(2026, 1, 15, 23, 30, 0.0, 0)
	var shifted = SkyTime.new()
	shifted.real_now_provider = func() -> float: return float(holder["unix"])
	shifted.real_offset_provider = func(_unix_sec: float) -> int: return 60
	shifted.date_offset_days = 5
	check.call(shifted._base_civil_date("summer", false, 0.5) == [2026, 1, 21], "date_offset_days +5 shifts the hybrid base date (got %s)" % str(shifted._base_civil_date("summer", false, 0.5)))
	shifted.date_offset_days = -3
	check.call(shifted._base_civil_date("summer", false, 0.5) == [2026, 1, 13], "date_offset_days -3 shifts back across the month edge (got %s)" % str(shifted._base_civil_date("summer", false, 0.5)))
	shifted.date_offset_days = 99999
	check.call(shifted.date_offset_days == 3660, "date_offset_days clamps to +3660 (got %d)" % shifted.date_offset_days)
	shifted.date_offset_days = -99999
	check.call(shifted.date_offset_days == -3660, "date_offset_days clamps to -3660 (got %d)" % shifted.date_offset_days)
	var proxy_state = SkyState.new()
	proxy_state.date_offset_days = 7
	check.call(proxy_state.time.date_offset_days == 7 and proxy_state.date_offset_days == 7, "SkyState proxies date_offset_days to SkyTime")
	check.call(not proxy_state.to_dict().has("date_offset_days"), "date_offset_days is not persisted in SkyState.to_dict")
	proxy_state.from_dict({"date_offset_days": 9})
	check.call(proxy_state.date_offset_days == 7, "from_dict ignores a stored date_offset_days (session-only)")
	# Legacy branch (no day clock): local date + offset at night hour.
	var legacy = SkyTime.new()
	legacy.real_now_provider = func() -> float: return float(holder["unix"])
	legacy.real_offset_provider = func(_unix_sec: float) -> int: return 60
	legacy.night_hour = 22.0
	legacy.date_offset_days = 2
	var legacy_jd: float = legacy.resolve_jd_utc("summer", false, 0.0)
	var legacy_expected := SkyMath.julian_date(2026, 1, 18, 22, 0, 0.0, 60)
	check.call(absf(legacy_jd - legacy_expected) < 1e-9, "Legacy hybrid resolves on the shifted LOCAL date at the night hour (got %.6f, want %.6f)" % [legacy_jd, legacy_expected])
	# Manual phases and the automatic cycle work on the shifted date.
	var ev_prev: Dictionary = SunMoon.sun_events(2026, 1, 20, 49.0, 16.0, 60, true)
	var ev_cur: Dictionary = SunMoon.sun_events(2026, 1, 21, 49.0, 16.0, 60, true)
	var ev_next: Dictionary = SunMoon.sun_events(2026, 1, 22, 49.0, 16.0, 60, true)
	var bounds: Array = SkyTime.cycle_boundaries(ev_prev, ev_cur, ev_next)
	var day_time = SkyTime.new()
	day_time.real_now_provider = func() -> float: return float(holder["unix"])
	day_time.real_offset_provider = func(_unix_sec: float) -> int: return 60
	day_time.date_offset_days = 5
	check.call(day_time.clock_civil_date("summer", false, 0.5) == [2026, 1, 21], "Day clock sits on the shifted date (got %s)" % str(day_time.clock_civil_date("summer", false, 0.5)))
	day_time.set_clock_events("shifted", ev_cur, ev_prev, ev_next)
	day_time.clock_mode = "manual"
	day_time.set_manual_phase("night")
	check.call(not bounds.is_empty() and absf((day_time.manual_anchor_jd() - (float(bounds[0]) - 90.0 / 1440.0)) * 86400.0) < 2.0, "Manual Night anchors on the shifted date's events")
	day_time.clock_mode = "auto"
	day_time.set_clock_progress(0.5)
	var auto_jd: float = day_time.resolve_jd_utc("summer", false, 0.5)
	check.call(is_finite(auto_jd) and auto_jd >= float(bounds[0]) and auto_jd <= float(bounds[bounds.size() - 1]), "Automatic cycle resolves inside the shifted date's cycle")
	day_time.set_clock_progress(0.999)
	var wraps: int = day_time.add_clock_progress(0.002, "summer", false, 0.5)
	check.call(wraps == 1 and day_time.clock_civil_date("summer", false, 0.5) == [2026, 1, 22], "Automatic wrap rolls forward from the shifted date (got %s)" % str(day_time.clock_civil_date("summer", false, 0.5)))
	# Live preview shift moves the resolved JD by whole days.
	day_time.set_clock_progress(0.5)
	var plain_jd: float = day_time.resolve_jd_utc("summer", false, 0.5)
	day_time.live_preview_shift_days = 2.0
	var preview_jd: float = day_time.resolve_jd_utc("summer", false, 0.5)
	check.call(absf((preview_jd - plain_jd) - 2.0) < 1e-9, "Live preview shift moves the JD smoothly by whole days")
	day_time.live_preview_shift_days = 0.0
	# Storybook Moon paint: maria stay well inside the disc and the
	# lit-side test follows the terminator (New Moon: nothing lit).
	var maria_inside := true
	for spot in SkyDateBar._maria_spots():
		if (spot[0] as Vector2).length() + float(spot[1]) > 0.65:
			maria_inside = false
	check.call(maria_inside and SkyDateBar._maria_spots().size() >= 3, "Painted maria sit well inside radius*0.65")
	check.call(not SkyDateBar._moon_lit(Vector2.ZERO, 0.0, true) and SkyDateBar._moon_lit(Vector2.ZERO, 0.5, true), "Moon lit test: centre dark at New, lit at Full")
	check.call(SkyDateBar._moon_lit(Vector2(0.5, 0), 0.25, true) and not SkyDateBar._moon_lit(Vector2(-0.5, 0), 0.25, true), "Moon lit test: waxing quarter lights the right half")
	check.call(SkyDateBar._moon_lit(Vector2(-0.5, 0), 0.75, false) and not SkyDateBar._moon_lit(Vector2(0.5, 0), 0.75, false), "Moon lit test: waning quarter lights the left half")
	# Regression: Moon phase polygon must skip New Moon / sub-pixel
	# slivers and triangulate cleanly across all phases and radii.
	var moon_poly_ok := true
	var moon_new_empty := SkyDateBar._moon_lit_polygon(Vector2.ZERO, 22.0, 0.0, true).is_empty() and SkyDateBar._moon_lit_polygon(Vector2.ZERO, 22.0, 1.0, false).is_empty()
	var moon_visible_drawn := true
	for r in [0.0, 8.0, 22.0, 39.0]:
		for ph in [0.0, 0.0001, 0.001, 0.01, 0.05, 0.25, 0.5, 0.75, 0.95, 0.999, 1.0]:
			for wx in [true, false]:
				var poly: PackedVector2Array = SkyDateBar._moon_lit_polygon(Vector2(100.0, 50.0), r, ph, wx)
				if poly.is_empty():
					if r >= 8.0 and ph >= 0.05 and ph <= 0.95:
						moon_visible_drawn = false
					continue
				if poly.size() < 3 or Geometry2D.triangulate_polygon(poly).size() < 3:
					moon_poly_ok = false
				for idx in poly.size():
					var nxt := (idx + 1) % poly.size()
					if poly[idx].is_equal_approx(poly[nxt]):
						moon_poly_ok = false
	check.call(moon_new_empty and moon_visible_drawn and moon_poly_ok, "Moon phase polygon skips New Moon and triangulates cleanly across all phases and radii")
	# Device-local date strictly from the DEVICE zone: a Los Angeles
	# device (UTC-8) with the default +60 sky offset resolves its
	# real local date, never the configured offset's date.
	var la_time = SkyTime.new()
	la_time.utc_offset_minutes = 60
	la_time.system_zone_provider = func() -> Dictionary: return {"name": "America/Los_Angeles", "bias": -480}
	holder["unix"] = SkyMath.unix_from_calendar(2026, 1, 16, 0, 30, 0.0, 0)
	la_time.real_now_provider = func() -> float: return float(holder["unix"])
	check.call(la_time.local_today_date() == [2026, 1, 15], "Non-EU device (UTC-8, sky +60) gets its real local date at 00:30 UTC (got %s)" % str(la_time.local_today_date()))
	check.call(la_time._base_civil_date("summer", false, 0.5) == [2026, 1, 15], "Hybrid base date follows the device zone, not the sky offset")
	# Legacy branch on the spring DST morning: civil 00:30 on the
	# transition day is still CET, so UTC is 23:30 the day before.
	var spring_time = SkyTime.new()
	spring_time.system_zone_provider = func() -> Dictionary: return {"name": "Central European Standard Time", "bias": 60}
	holder["unix"] = SkyMath.unix_from_calendar(2026, 3, 29, 0, 30, 0.0, 0)
	spring_time.real_now_provider = func() -> float: return float(holder["unix"])
	spring_time.night_hour = 0.5
	var spring_jd: float = spring_time.resolve_jd_utc("summer", false, 0.0)
	var spring_expected := SkyMath.julian_date(2026, 3, 28, 23, 30, 0.0, 0)
	check.call(absf(spring_jd - spring_expected) < 1e-9, "Legacy hybrid at spring transition night_hour=0.5 lands 23:30 UTC previous day (got %.6f, want %.6f)" % [spring_jd, spring_expected])
	# Authoritative vs presentation JD: pausing mid-drag freezes
	# only the unshifted instant; cancelling while paused returns
	# the exact pre-drag JD (no double shift, ever).
	holder["unix"] = SkyMath.unix_from_calendar(2026, 1, 15, 23, 30, 0.0, 0)
	var pause_time = SkyTime.new()
	pause_time.real_now_provider = func() -> float: return float(holder["unix"])
	pause_time.real_offset_provider = func(_unix_sec: float) -> int: return 60
	pause_time.date_offset_days = 5
	pause_time.set_clock_events("pause-drag", ev_cur, ev_prev, ev_next)
	pause_time.clock_mode = "manual"
	pause_time.set_manual_phase("night")
	var pre_drag_jd: float = pause_time.resolve_jd_utc("summer", false, 0.0)
	pause_time.live_preview_shift_days = 3.0
	check.call(absf(pause_time.resolve_jd_utc("summer", false, 0.0) - (pre_drag_jd + 3.0)) < 1e-9 and absf(pause_time.resolve_authoritative_jd_utc("summer", false, 0.0) - pre_drag_jd) < 1e-9, "Preview shift applies only to the presentation JD")
	pause_time.clock_paused = true
	var paused_authoritative: float = pause_time.resolve_authoritative_jd_utc("summer", false, 0.0)
	pause_time.live_preview_shift_days = 0.0
	var after_cancel_jd: float = pause_time.resolve_jd_utc("summer", false, 0.0)
	check.call(absf(paused_authoritative - pre_drag_jd) < 1.0 / 86400.0 and absf(after_cancel_jd - pre_drag_jd) < 1.0 / 86400.0, "Drag -> pause -> cancel returns the exact pre-drag JD (got %.6f s off)" % (absf(after_cancel_jd - pre_drag_jd) * 86400.0))
	pause_time.clock_paused = false
	# Moon lit polygon dense sweep (port of the branch's stricter
	# checks onto main's _moon_lit_polygon): over the whole phase
	# range 0..1 (both waxing and waning) the lit polygon is
	# either skipped (negligible crescent near new moon) or a
	# valid, non-degenerate ring - no duplicated poles, positive
	# area, no zero-length segments (the engine triangulation
	# error).
	for sweep_radius in [14.0, 40.0]:
		var sweep_bad := ""
		var sweep_empty_at_new := false
		var sweep_full_ok := false
		for step_i in 501:
			var ph := float(step_i) / 500.0
			for wax in [true, false]:
				var pts: PackedVector2Array = SkyDateBar._moon_lit_polygon(Vector2(100.0, 100.0), sweep_radius, ph, wax)
				if pts.is_empty():
					if ph < 0.01 or ph > 0.99:
						sweep_empty_at_new = true
					continue
				if pts.size() < 3:
					sweep_bad = "too few points at phase %.3f" % ph
					break
				var area2 := 0.0
				var dup := false
				for pi in pts.size():
					var pa: Vector2 = pts[pi]
					var pb2: Vector2 = pts[(pi + 1) % pts.size()]
					if pa.distance_squared_to(pb2) < 0.000001:
						dup = true
					area2 += pa.x * pb2.y - pb2.x * pa.y
				if dup:
					sweep_bad = "duplicated/zero-length segment at phase %.3f waxing=%s" % [ph, str(wax)]
					break
				if absf(area2) < 1.0:
					sweep_bad = "degenerate area at phase %.3f" % ph
					break
				if absf(ph - 0.5) < 0.002:
					sweep_full_ok = true
			if not sweep_bad.is_empty():
				break
		check.call(sweep_bad.is_empty() and sweep_empty_at_new and sweep_full_ok,
			"Moon lit polygon valid over phase 0..1 at radius %.0f (bad='%s' empty_at_new=%s full_ok=%s)" % [sweep_radius, sweep_bad, str(sweep_empty_at_new), str(sweep_full_ok)])
