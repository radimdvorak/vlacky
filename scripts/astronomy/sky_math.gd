extends RefCounted
## Pure astronomical mathematics for the night sky: Julian dates, sidereal
## time, IAU 1976 precession, equatorial/horizontal conversions and star
## colours. No Node, no renderer and no preload dependencies, so every
## function is testable in headless Godot and reusable by tools.
##
## World convention (Godot 3D, right-handed, det = +1): East = +X,
## Up = +Y, North = -Z, South = +Z, West = -X. On the 2D map north is -Y,
## which `WorldView.point` maps to -Z, so the sky matches the landscape:
## looking north, east is on the right and stars circle Polaris
## counter-clockwise.

const UNIX_EPOCH_JD := 2440587.5
## TT - UTC in seconds around the present epoch (TAI-UTC 37 s + 32.184 s).
const TT_MINUS_UTC_SECONDS := 69.184
const ARCSEC_TO_RAD := PI / (180.0 * 3600.0)


## Proleptic Gregorian civil time to Julian Date (UTC). The civil fields are
## local time at `utc_offset_minutes` east of UTC, so the returned JD is
## always UT1 (UTC to well under a second for sky purposes). Exact across
## midnight, month/year ends and leap years because the day count is
## integer arithmetic in 64-bit floats.
static func julian_date(year: int, month: int, day: int, hour := 0, minute := 0, second := 0.0, utc_offset_minutes := 0) -> float:
	var y := float(year)
	var m := float(month)
	if m <= 2.0:
		y -= 1.0
		m += 12.0
	var a: float = floor(y / 100.0)
	var b: float = 2.0 - a + floor(a / 4.0)
	var jd_day: float = floor(365.25 * (y + 4716.0)) + floor(30.6001 * (m + 1.0)) + float(day) + b - 1524.5
	var utc_seconds: float = float(hour) * 3600.0 + float(minute) * 60.0 + second - float(utc_offset_minutes) * 60.0
	return jd_day + utc_seconds / 86400.0


static func julian_date_from_unix(unix_utc: float) -> float:
	return unix_utc / 86400.0 + UNIX_EPOCH_JD


static func unix_from_calendar(year: int, month: int, day: int, hour := 0, minute := 0, second := 0.0, utc_offset_minutes := 0) -> float:
	return (julian_date(year, month, day, hour, minute, second, utc_offset_minutes) - UNIX_EPOCH_JD) * 86400.0


## Inverse of `julian_date` at zero offset: UTC civil fields of a JD.
## Returns {year, month, day, hour, minute, second} with float seconds.
## A sub-millisecond epsilon (1e-8 d, a few double ulps at JD
## magnitude) absorbs representation noise so exact civil inputs
## (entered custom times converted to JD and back) decompose on
## the entered minute instead of a hair below it (23:29:59.9999).
static func calendar_from_julian_date(jd_ut1: float) -> Dictionary:
	jd_ut1 += 1.0e-8
	# Richards' generic conversion (valid for the proleptic Gregorian
	# calendar): integer steps on the Julian day number, then the
	# fractional day becomes the UTC time of day.
	var j_day: float = floor(jd_ut1 + 0.5)
	var fraction: float = jd_ut1 + 0.5 - j_day
	var l: float = j_day + 68569.0
	var n: float = floor(4.0 * l / 146097.0)
	l = l - floor((146097.0 * n + 3.0) / 4.0)
	var i: float = floor(4000.0 * (l + 1.0) / 1461001.0)
	l = l - floor(1461.0 * i / 4.0) + 31.0
	var j: float = floor(80.0 * l / 2447.0)
	var day: int = int(l - floor(2447.0 * j / 80.0))
	var day_month: float = floor(j / 11.0)
	var month: int = int(j + 2.0 - 12.0 * day_month)
	var year: int = int(100.0 * (n - 49.0) + i + day_month)
	var day_fraction: float = float(day) + fraction
	var seconds_of_day: float = (day_fraction - floor(day_fraction)) * 86400.0
	return {
		"year": year, "month": month, "day": day,
		"hour": int(seconds_of_day / 3600.0),
		"minute": int(fposmod(seconds_of_day, 3600.0) / 60.0),
		"second": fposmod(seconds_of_day, 60.0),
	}


## Greenwich mean sidereal time in [0, TAU). This is the IAU 1982 GMST
## polynomial (the form tabulated by Meeus, "Astronomical Algorithms"
## ch. 12, and used by ERFA's gmst82), paired here with the IAU 1976
## Lieske precession below; accurate to a small fraction of an arcsecond
## for centuries around J2000. UT1 is approximated by UTC (< 1 s, < 15").
static func gmst_rad(jd_ut1: float) -> float:
	var t := (jd_ut1 - 2451545.0) / 36525.0
	var degrees := 280.46061837 + 360.98564736629 * (jd_ut1 - 2451545.0) + 0.000387933 * t * t - t * t * t / 38710000.0
	return fposmod(deg_to_rad(degrees), TAU)


static func lst_rad(jd_ut1: float, longitude_deg: float) -> float:
	return fposmod(gmst_rad(jd_ut1) + deg_to_rad(longitude_deg), TAU)


## IAU 1976 (Lieske) precession from mean equator/equinox J2000.0 to the
## mean equator/equinox of `jd_tt`: P = Rz(z) Ry(-theta) Rz(zeta) with the
## classic zeta/z/theta polynomials in Julian centuries T from J2000.0.
## Multiply a J2000 equatorial unit vector by this Basis to obtain the
## vector of the same star referred to the equinox of date.
static func precession_matrix_j2000_to_date(jd_tt: float) -> Basis:
	var t := (jd_tt - 2451545.0) / 36525.0
	var zeta := (2306.2181 * t + 0.30188 * t * t + 0.017998 * t * t * t) * ARCSEC_TO_RAD
	var z := (2306.2181 * t + 1.09468 * t * t - 0.018203 * t * t * t) * ARCSEC_TO_RAD
	var theta := (2004.3109 * t - 0.42665 * t * t - 0.041833 * t * t * t) * ARCSEC_TO_RAD
	# Equatorial frame axes: X toward RA 0, Y toward RA 90 deg, Z to the
	# north celestial pole; rotations are about these coordinate axes.
	return Basis(Vector3(0, 0, 1), z) * Basis(Vector3.UP, -theta) * Basis(Vector3(0, 0, 1), zeta)


## Unit vector of a star in the equatorial frame (X: RA 0, Y: RA 90 deg,
## Z: north celestial pole), for the same equinox as RA/Dec are given in.
static func j2000_unit_vector(ra_rad: float, dec_rad: float) -> Vector3:
	var cos_dec := cos(dec_rad)
	return Vector3(cos_dec * cos(ra_rad), cos_dec * sin(ra_rad), sin(dec_rad))


## The single right-handed Basis (det = +1) that carries equatorial unit
## vectors of the date into Godot world directions: North = -Z, East = +X,
## South = +Z, West = -X, Up = +Y. Columns are the world images of the
## equatorial axes: RA 0 (X), RA 90 deg (Y) and the north celestial pole (Z),
## which stands at altitude = latitude due north.
static func celestial_to_world_basis(lst: float, latitude_rad: float) -> Basis:
	var sin_lst := sin(lst)
	var cos_lst := cos(lst)
	var sin_lat := sin(latitude_rad)
	var cos_lat := cos(latitude_rad)
	var ex := Vector3(-sin_lst, cos_lat * cos_lst, sin_lat * cos_lst)
	var ey := Vector3(cos_lst, cos_lat * sin_lst, sin_lat * sin_lst)
	var ez := Vector3(0.0, sin_lat, -cos_lat)
	return Basis(ex, ey, ez)


## Full J2000 catalog vector to world direction for an instant and place:
## precession J2000 -> date (unless disabled), then sidereal rotation into
## the horizon frame. Multiply any catalog unit vector by the result.
static func j2000_to_world_basis(jd_utc: float, latitude_deg: float, longitude_deg: float, apply_precession := true) -> Basis:
	var celestial := celestial_to_world_basis(lst_rad(jd_utc, longitude_deg), deg_to_rad(latitude_deg))
	if not apply_precession:
		return celestial
	var jd_tt := jd_utc + TT_MINUS_UTC_SECONDS / 86400.0
	return celestial * precession_matrix_j2000_to_date(jd_tt)


## --- Galactic coordinates (Astronomical Sky III-A) ---
## The exact Hipparcos/Gaia ICRS -> Galactic rotation (ESA Hipparcos
## Vol. 1, section 1.5.3; the same transformation NASA SVS 4851 adopted
## in its 2021-01-04 update). Columns are the J2000 directions of the
## galactic axes: X toward the galactic centre (l=0 deg, b=0 deg, in
## Sagittarius), Y toward l=90 deg (Cygnus), Z toward the north galactic
## pole. The Basis is orthonormal and right-handed (det = +1).
static func galactic_to_j2000_basis() -> Basis:
	return Basis(
		Vector3(-0.0548755604, -0.8734370902, -0.4838350155),
		Vector3(0.4941094279, -0.4448296300, 0.7469822445),
		Vector3(-0.8676661490, -0.1980763734, 0.4559837762))


## Unit vector of a galactic direction (l, b in radians) in the J2000
## equatorial frame (X: RA 0, Y: RA 90 deg, Z: north celestial pole).
static func galactic_unit_vector(l_rad: float, b_rad: float) -> Vector3:
	var cos_b := cos(b_rad)
	return galactic_to_j2000_basis() * Vector3(cos_b * cos(l_rad), cos_b * sin(l_rad), sin(b_rad))


## Galactic coordinates of a J2000 equatorial direction: returns
## Vector2(l_rad in [0, TAU), b_rad in [-PI/2, PI/2]).
static func j2000_to_galactic_lb(dir_j2000: Vector3) -> Vector2:
	var g := galactic_to_j2000_basis().transposed() * dir_j2000.normalized()
	return Vector2(fposmod(atan2(g.y, g.x), TAU), asin(clampf(g.z, -1.0, 1.0)))


## Full galactic-to-world Basis for an instant and place: the identical
## precession and sidereal rotation as `j2000_to_world_basis`, so the
## Milky Way band co-rotates with the catalog stars exactly. Multiply a
## galactic-frame unit vector by the result.
static func galactic_to_world_basis(jd_utc: float, latitude_deg: float, longitude_deg: float, apply_precession := true) -> Basis:
	return j2000_to_world_basis(jd_utc, latitude_deg, longitude_deg, apply_precession) * galactic_to_j2000_basis()


## Texture UV of a galactic direction on the NASA SVS 4851 map (and on
## the derived data/astronomy/milky_way.png): the equirectangular map is
## centred on l=0 deg with l growing leftward, b=+90 deg at the top.
static func galactic_lb_to_svs_uv(l_rad: float, b_rad: float) -> Vector2:
	return Vector2(fposmod(0.5 - l_rad / TAU, 1.0), 0.5 - b_rad / PI)


## Equatorial direction (equinox of date) to horizontal coordinates:
## returns Vector2(altitude_rad, azimuth_rad) with azimuth in [0, TAU),
## 0 = North, PI/2 = East, PI = South, 3*PI/2 = West.
static func equatorial_to_horizontal(ra_rad: float, dec_rad: float, lst: float, latitude_rad: float) -> Vector2:
	var hour_angle := lst - ra_rad
	var sin_alt := sin(dec_rad) * sin(latitude_rad) + cos(dec_rad) * cos(latitude_rad) * cos(hour_angle)
	var east := -cos(dec_rad) * sin(hour_angle)
	# World +Z points south, so azimuth from north uses minus the z value.
	var minus_south := sin(dec_rad) * cos(latitude_rad) - cos(dec_rad) * sin(latitude_rad) * cos(hour_angle)
	return Vector2(asin(clampf(sin_alt, -1.0, 1.0)), fposmod(atan2(east, minus_south), TAU))


static func horizontal_to_world_dir(alt_rad: float, az_rad: float) -> Vector3:
	var cos_alt := cos(alt_rad)
	return Vector3(cos_alt * sin(az_rad), sin(alt_rad), -cos_alt * cos(az_rad))


static func world_dir_to_alt_az(dir: Vector3) -> Vector2:
	var unit := dir.normalized()
	return Vector2(asin(clampf(unit.y, -1.0, 1.0)), fposmod(atan2(unit.x, -unit.z), TAU))


## Effective temperature (K) for a B-V colour index, by interpolation over
## standard main-sequence values (Ballesteros 1978 gives the same trend:
## hot blue-white stars at negative B-V, cool orange-red stars above +1).
static func bv_to_kelvin(bv: float) -> float:
	const TABLE := [
		[-0.40, 40000.0], [-0.30, 30000.0], [-0.20, 17000.0], [-0.10, 11000.0],
		[0.00, 9600.0], [0.15, 8200.0], [0.30, 7200.0], [0.45, 6500.0],
		[0.60, 5900.0], [0.75, 5400.0], [0.90, 4900.0], [1.05, 4400.0],
		[1.20, 4000.0], [1.40, 3600.0], [1.60, 3300.0], [1.85, 3000.0], [2.00, 2800.0],
	]
	if bv <= TABLE[0][0]: return TABLE[0][1]
	for i in TABLE.size() - 1:
		var low: Array = TABLE[i]
		var high: Array = TABLE[i + 1]
		if bv <= high[0]:
			var t: float = (bv - float(low[0])) / (float(high[0]) - float(low[0]))
			return lerpf(float(low[1]), float(high[1]), t)
	return TABLE[TABLE.size() - 1][1]


## Tanner's kelvin-to-RGB approximation (the standard piecewise fit),
## channels in [0, 1].
static func kelvin_to_color(kelvin: float) -> Color:
	var t: float = clampf(kelvin, 1000.0, 40000.0) / 100.0
	var r := 255.0
	var g := 0.0
	var b := 0.0
	if t <= 66.0:
		g = 99.4708025861 * log(t) - 161.1195681661
		b = 0.0 if t <= 19.0 else 138.5177312231 * log(t - 10.0) - 305.0447927307
	else:
		r = 329.698727446 * pow(t - 60.0, -0.1332047592)
		g = 288.1221695283 * pow(t - 60.0, -0.0755148492)
		b = 255.0
	return Color(clampf(r, 0.0, 255.0) / 255.0, clampf(g, 0.0, 255.0) / 255.0, clampf(b, 0.0, 255.0) / 255.0)


## Star colour from B-V: a physically based blackbody tint, gently
## desaturated toward white (default `saturation` 0.52) so the sky stays a
## calm storybook night instead of hard-saturated points. Blue-white for
## Sirius/Rigel/Vega (B-V < 0.1), warm cream for unknown colours (0.45),
## orange for Betelgeuse/Arcturus/Aldebaran (B-V > 1.2).
static func bv_to_color(bv: float, saturation := 0.52) -> Color:
	var blackbody := kelvin_to_color(bv_to_kelvin(bv))
	var luminance := blackbody.r * 0.2126 + blackbody.g * 0.7152 + blackbody.b * 0.0722
	var grey := Color(luminance, luminance, luminance)
	return grey.lerp(blackbody, clampf(saturation, 0.0, 1.0))
