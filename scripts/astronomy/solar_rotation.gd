extends RefCounted
## Solar rotation orientation (Meeus, "Astronomical Algorithms",
## ch. 28 in the 1st edition / ch. 29 in the 2nd): P (position
## angle of the rotation axis), B0 (heliographic latitude of the
## disc centre) and L0 (Carrington longitude of the disc centre)
## for a UTC Julian Date. Pure RefCounted: no Node, no renderer.
##
## Used only to orient the textured Sun sphere (the summer-2026
## SDO surface maps): spots therefore drift and turn with the
## date, but the map itself is one real surface from summer 2026 -
## for other dates its spots are illustrative, never "today's".
##
## Formulas (Meeus 28): with JD the Julian Ephemeris Day,
##   W  = (JD - 2398220) * 360 / 25.38   (prime-meridian rotation)
##   K  = 73.6667 + 1.3958333 * T, T = (JD - 2396758) / 36525
##   I  = 7.25 deg (equator inclination on the ecliptic)
##   x  = atan(-cos(lambda) * tan(epsilon)), lambda = apparent
##        geocentric ecliptic longitude of the Sun
##   y  = atan(-cos(lambda - K) * tan(I))
##   P  = x + y
##   sin B0 = sin(lambda - K) * sin(I)
##   Psi = atan2(-cos(I) * sin(lambda - K), -cos(lambda - K))
##        (Earth direction in the equator plane from the node)
##   L0 = Psi - W, reduced to [0, 360)
## Example 28.a (1992 Oct 13, 0h UT): P = +26.27, B0 = +5.99,
## L0 = 238.63 - pinned by tests/sun_moon_checks.gd.

const SunMoon := preload("res://scripts/astronomy/sun_moon.gd")

const INCLINATION_DEG := 7.25
## Carrington sidereal rotation period (days, exact by definition).
const SIDEREAL_PERIOD_DAYS := 25.38


## {P_deg, B0_deg, L0_deg} at a UTC Julian Date. P keeps Meeus'
## sign convention (|P| <= ~26.3, positive when the northern axis
## extremity tilts toward the East limb as seen on the sky).
static func pb0l0(jd_utc: float) -> Dictionary:
	var jd_tt := SunMoon.jd_tt_from_utc(jd_utc)
	var sun := SunMoon.sun_geocentric(jd_utc)
	var lambda_deg := float(sun["ecliptic_longitude_deg"])
	var eps := SunMoon.mean_obliquity_deg(jd_tt)
	var t_cent := (jd_tt - 2396758.0) / 36525.0
	var node_k := 73.6667 + 1.3958333 * t_cent
	var delta := deg_to_rad(lambda_deg - node_k)
	var incl := deg_to_rad(INCLINATION_DEG)
	var x_deg := rad_to_deg(atan(-cos(deg_to_rad(lambda_deg)) * tan(deg_to_rad(eps))))
	var y_deg := rad_to_deg(atan(-cos(delta) * tan(incl)))
	var p_deg := x_deg + y_deg
	var b0_deg := rad_to_deg(asin(clampf(sin(delta) * sin(incl), -1.0, 1.0)))
	var psi := atan2(-cos(incl) * sin(delta), -cos(delta))
	var w_deg := (jd_tt - 2398220.0) * 360.0 / SIDEREAL_PERIOD_DAYS
	var l0_deg := fposmod(rad_to_deg(psi) - w_deg, 360.0)
	return {"P_deg": p_deg, "B0_deg": b0_deg, "L0_deg": l0_deg, "K_deg": node_k}
