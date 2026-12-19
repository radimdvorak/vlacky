extends RefCounted
## Pure disc geometry for the telescope stage (Astronomical Sky IV-E1):
## angular size, bright-limb position angle, rotation-axis position
## angle and Saturn's ring opening for Mercury..Saturn at one UTC
## instant and place. No Node, no scene, no UI; preloads only from
## scripts/astronomy/. Inputs are UTC Julian Dates from SkyMath plus
## latitude/longitude in degrees (east positive).
##
## Why a separate file instead of extending planets.gd: planets.gd is
## the tested Etapa III contract for positions and visual magnitudes
## of all seven planets. Disc geometry is telescope-only add-on data
## for the seven planets, so it lives here and consumes the
## public planet_state Dictionary as its single ephemeris source --
## planets.gd behaviour is unchanged.
##
## Pole directions and radii are the IAU WGCCRE values as distributed
## in the NAIF generic PCK (pck00010.tpc, IAU 2009 rotation models --
## the same models JPL Horizons uses for quantities 14/17/32): pole
## RA/Dec at J2000.0 with linear rates per Julian century of TT, and
## equatorial/polar radii in km. Neptune's pole carries the WGCCRE
## periodic terms (RA +0.70 sin N, Dec -0.51 cos N with
## N = 357.85 + 52.316 T deg, T in Julian centuries TT) on top of its
## PCK constants. Saturn's ring outer radius is the outer edge of
## the A ring, 136775 km from Saturn's centre.
##
## Dictionary contract of disc_state (stable API for the telescope
## renderer): body_key, jd_utc, jd_tt, range_au / range_km
## (topocentric), equatorial_radius_km, polar_radius_km,
## angular_diameter_deg (equatorial full width, the quantity JPL
## Horizons reports as Ang-diam), angular_diameter_polar_deg,
## angular_diameter_arcsec, illuminated_fraction, phase_angle_deg,
## bright_limb_pa_deg (chi: eastward from celestial north to the
## bright limb, [0, 360); same tangent construction as the Moon in
## sun_moon.gd), axis_pa_deg (eastward from celestial north to the
## projected north-pole direction, [0, 360); Degenerate tangent cases
## report 0), pole_pa_deg (alias of axis_pa_deg), pole_ra_deg /
## pole_dec_deg (J2000 pole at the epoch), pole_dir_j2000,
## eq_dir_date (topocentric equatorial unit Vector3 of date, from
## planet_state). Saturn additionally returns ring_opening_deg (B:
## signed planetocentric latitude of the observer above the ring
## plane; positive = northern face toward Earth), sub_observer_
## planetocentric_lat_deg (same value), ring_axis_pa_deg (same as
## axis_pa_deg), ring_outer_radius_km, ring_outer_ratio (outer radius
## over equatorial radius) and ring_outer_angular_diameter_deg.
## Unknown or unsupported body keys return an empty Dictionary.

const SkyMath := preload("res://scripts/astronomy/sky_math.gd")
const SunMoon := preload("res://scripts/astronomy/sun_moon.gd")
const Planets := preload("res://scripts/astronomy/planets.gd")

const SUPPORTED_YEAR_MIN := 1900
const SUPPORTED_YEAR_MAX := 2100
const AU_KM := 149597870.7
const ARCSEC_PER_DEG := 3600.0
## Outer edge of Saturn's A ring in km from Saturn's centre.
const SATURN_RING_OUTER_RADIUS_KM := 136775.0

## IAU WGCCRE rotation poles (J2000): [RA0_deg, RA_rate_deg/century,
## Dec0_deg, Dec_rate_deg/century] at TT Julian centuries from J2000.0.
const POLES := {
	"mercury": [281.0097, -0.0328, 61.4143, -0.0049],
	"venus": [272.76, 0.0, 67.16, 0.0],
	"mars": [317.68143, -0.1061, 52.88650, -0.0609],
	"jupiter": [268.056595, -0.006499, 64.495303, 0.002413],
	"saturn": [40.589, -0.036, 83.537, -0.004],
	"uranus": [257.311, 0.0, -15.175, 0.0],
	"neptune": [299.36, 0.0, 43.46, 0.0],
}
## IAU equatorial and polar radii in km: [equatorial, polar].
const RADII_KM := {
	"mercury": [2439.7, 2439.7],
	"venus": [6051.8, 6051.8],
	"mars": [3396.19, 3376.20],
	"jupiter": [71492.0, 66854.0],
	"saturn": [60268.0, 54364.0],
	"uranus": [25559.0, 24973.0],
	"neptune": [24764.0, 24341.0],
}
const DISC_BODIES: Array[String] = ["mercury", "venus", "mars", "jupiter", "saturn", "uranus", "neptune"]
## Neptune WGCCRE periodic pole terms: RA += amp*sin(N), Dec -= amp*cos(N),
## N = phase + rate*T (deg, T Julian centuries TT).
const NEPTUNE_POLE_PERIODIC := {"ra_amp_deg": 0.70, "dec_amp_deg": 0.51, "phase_deg": 357.85, "rate_deg": 52.316}


## J2000 pole direction (unit Vector3) of a body at TT Julian Date
## `jd_tt` (linear WGCCRE drift). Returns Vector3.ZERO for unsupported
## keys.
static func pole_direction_j2000(body_key: String, jd_tt: float) -> Vector3:
	if body_key not in POLES:
		return Vector3.ZERO
	var pole: Array = POLES[body_key]
	var t := (jd_tt - 2451545.0) / 36525.0
	var ra_deg := float(pole[0]) + float(pole[1]) * t
	var dec_deg := float(pole[2]) + float(pole[3]) * t
	if body_key == "neptune":
		var n := deg_to_rad(float(NEPTUNE_POLE_PERIODIC["phase_deg"]) + float(NEPTUNE_POLE_PERIODIC["rate_deg"]) * t)
		ra_deg += float(NEPTUNE_POLE_PERIODIC["ra_amp_deg"]) * sin(n)
		dec_deg -= float(NEPTUNE_POLE_PERIODIC["dec_amp_deg"]) * cos(n)
	return SkyMath.j2000_unit_vector(deg_to_rad(ra_deg), deg_to_rad(dec_deg))


## Topocentric range (AU) recovered from the topocentric J2000 unit
## direction and the geocentric distance of planet_state, with the
## observer offset in the J2000 frame: |range * u + o| = geo_dist is a
## quadratic in range with one positive root. Exact given the state
## values; the geocentric shortcut would differ by under 0.02 % for
## planets, far inside the Venus 2 % acceptance bound, but the solved
## range keeps every disc output topocentric like Horizons.
static func _topocentric_range_au(topo_dir_j2000: Vector3, geo_dist_au: float, observer_j2000_au: Vector3) -> float:
	var b := topo_dir_j2000.dot(observer_j2000_au)
	var c := observer_j2000_au.dot(observer_j2000_au) - geo_dist_au * geo_dist_au
	return -b + sqrt(maxf(b * b - c, 0.0))


## Tangent-plane basis at an of-date equatorial direction (same
## construction as sun_moon.gd moon_state): returns [north, east]
## unit tangents, either ZERO in degenerate cases (direction at the
## celestial pole).
static func _tangent_basis(dir_date: Vector3) -> Array:
	var pole := Vector3(0, 0, 1)
	var north_raw := pole - dir_date * pole.dot(dir_date)
	if north_raw.length() <= 1.0e-9:
		return [Vector3.ZERO, Vector3.ZERO]
	var east_raw := pole.cross(dir_date)
	if east_raw.length() <= 1.0e-9:
		return [north_raw.normalized(), Vector3.ZERO]
	return [north_raw.normalized(), east_raw.normalized()]


## Position angle (deg, [0, 360), eastward from celestial north) of a
## direction of date `target_date` projected on the tangent plane at
## `dir_date`. Returns 0 when the projection is degenerate.
static func _position_angle_deg(dir_date: Vector3, target_date: Vector3) -> float:
	var basis := _tangent_basis(dir_date)
	var north: Vector3 = basis[0]
	var east: Vector3 = basis[1]
	if north.length() < 0.5 or east.length() < 0.5:
		return 0.0
	var proj := target_date - dir_date * target_date.dot(dir_date)
	if proj.length() <= 1.0e-9:
		return 0.0
	var p := proj.normalized()
	return fposmod(rad_to_deg(atan2(p.dot(east), p.dot(north))), 360.0)


## Full disc state of one bright planet at an instant and place (see
## the file header for the Dictionary contract). `planet_data` may be
## a Planets.planet_state Dictionary for the same instant/place to
## reuse the ephemeris; empty computes it. `sun_data` may be a
## SunMoon.sun_state Dictionary for the bright-limb angle; empty
## computes it. Unsupported body keys return {}.
static func disc_state(body_key: String, jd_utc: float, lat_deg: float, lon_deg: float, planet_data: Dictionary = {}, sun_data: Dictionary = {}) -> Dictionary:
	if body_key not in RADII_KM:
		return {}
	var lat := clampf(lat_deg, -90.0, 90.0)
	var state: Dictionary = planet_data
	if state.is_empty() or not state.has("eq_dir_date"):
		state = Planets.planet_state(body_key, jd_utc, lat, lon_deg)
	var jd_tt := float(state["jd_tt"])
	var prec := SkyMath.precession_matrix_j2000_to_date(jd_tt)
	var observer_date_km := SunMoon.observer_geocentric_position_km(lat, lon_deg, jd_utc)
	var observer_j2000_au: Vector3 = prec.transposed() * observer_date_km / AU_KM
	var topo_dir_j2000 := SkyMath.j2000_unit_vector(
		deg_to_rad(float(state["ra_j2000_deg"])), deg_to_rad(float(state["dec_j2000_deg"])))
	var range_au := _topocentric_range_au(topo_dir_j2000, float(state["distance_au"]), observer_j2000_au)
	var range_km := range_au * AU_KM
	var radii: Array = RADII_KM[body_key]
	var r_eq := float(radii[0])
	var r_pol := float(radii[1])
	var diameter_deg := rad_to_deg(2.0 * asin(clampf(r_eq / range_km, -1.0, 1.0)))
	var diameter_polar_deg := rad_to_deg(2.0 * asin(clampf(r_pol / range_km, -1.0, 1.0)))
	var eq_dir_date: Vector3 = state["eq_dir_date"]
	var pole_j2000 := pole_direction_j2000(body_key, jd_tt)
	var pole_date: Vector3 = (prec * pole_j2000).normalized()
	var pole_ra_deg := fposmod(rad_to_deg(atan2(pole_j2000.y, pole_j2000.x)), 360.0)
	var pole_dec_deg := rad_to_deg(asin(clampf(pole_j2000.z, -1.0, 1.0)))
	var axis_pa := _position_angle_deg(eq_dir_date, pole_date)
	# Bright limb: tangent-plane position angle of the topocentric Sun
	# direction (sun_state RA/Dec are topocentric, equinox of date).
	var sun: Dictionary = sun_data
	if sun.is_empty() or not sun.has("ra_deg"):
		sun = SunMoon.sun_state(jd_utc, lat, lon_deg)
	var sun_dir_date := SkyMath.j2000_unit_vector(
		deg_to_rad(float(sun["ra_deg"])), deg_to_rad(float(sun["dec_deg"])))
	var chi := _position_angle_deg(eq_dir_date, sun_dir_date)
	var out := {
		"body_key": body_key,
		"jd_utc": jd_utc, "jd_tt": jd_tt,
		"range_au": range_au, "range_km": range_km,
		"geocentric_distance_au": float(state["distance_au"]),
		"equatorial_radius_km": r_eq, "polar_radius_km": r_pol,
		"angular_diameter_deg": diameter_deg,
		"angular_diameter_polar_deg": diameter_polar_deg,
		"angular_diameter_arcsec": diameter_deg * ARCSEC_PER_DEG,
		"illuminated_fraction": float(state["illuminated_fraction"]),
		"phase_angle_deg": float(state["phase_angle_deg"]),
		"bright_limb_pa_deg": chi, "chi_deg": chi,
		"axis_pa_deg": axis_pa, "pole_pa_deg": axis_pa,
		"pole_ra_deg": pole_ra_deg, "pole_dec_deg": pole_dec_deg,
		"pole_dir_j2000": pole_j2000,
		"pole_dir_date": pole_date,
		"eq_dir_date": eq_dir_date,
	}
	if body_key == "saturn":
		# Planetocentric sub-observer latitude: the observer direction
		# from Saturn is -topo_dir; B > 0 when Earth is north of the
		# ring (equatorial) plane and the northern face shows.
		var b_deg := rad_to_deg(asin(clampf(pole_j2000.dot(-topo_dir_j2000), -1.0, 1.0)))
		out["ring_opening_deg"] = b_deg
		out["sub_observer_planetocentric_lat_deg"] = b_deg
		out["ring_axis_pa_deg"] = axis_pa
		out["ring_outer_radius_km"] = SATURN_RING_OUTER_RADIUS_KM
		out["ring_outer_ratio"] = SATURN_RING_OUTER_RADIUS_KM / r_eq
		out["ring_outer_angular_diameter_deg"] = rad_to_deg(2.0 * asin(clampf(
			SATURN_RING_OUTER_RADIUS_KM / range_km, -1.0, 1.0)))
	return out
