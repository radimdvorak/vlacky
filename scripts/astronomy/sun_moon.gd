extends RefCounted
## Pure Sun and Moon model for Astronomical Sky II-A: apparent geocentric
## and topocentric positions, lunar phase geometry, rise/set/transit and
## twilight events for one civil day. No Node, no renderer, no UI; preloads
## only from scripts/astronomy/. Inputs are UTC Julian Dates from SkyMath
## plus latitude/longitude in degrees (east positive). World directions
## follow SkyMath convention (North = -Z, East = +X, Up = +Y) and match
## SkyMath.celestial_to_world_basis for the same RA/Dec.
##
## Supported accuracy range: years 1900-2100 (documented contract). Outside
## the range the same formulas still run, but without accuracy guarantees.
##
## Algorithms: the Sun is the low-precision apparent-place series of
## Meeus, "Astronomical Algorithms" ch. 25 (~0.01 deg). The Moon is a
## GDScript port of CalcMoon from Astronomy Engine (cosinekitty/astronomy).
## Delta-T is the Espenak-Meeus polynomial; refraction is Bennett /
## Saemundsson. See scripts/astronomy/THIRD_PARTY.md.
##
## Astronomy Engine port attribution (MIT):
## Copyright (c) 2019-2025 Don Cross <cosinekitty@gmail.com>
## Permission is hereby granted, free of charge... (full text in
## scripts/astronomy/THIRD_PARTY.md).

const SkyMath := preload("res://scripts/astronomy/sky_math.gd")
const SkyTime := preload("res://scripts/astronomy/sky_time.gd")
const DayLight := preload("res://scripts/astronomy/day_light.gd")
const SkyVisibility := preload("res://scripts/astronomy/sky_visibility.gd")

const SUPPORTED_YEAR_MIN := 1900
const SUPPORTED_YEAR_MAX := 2100
const AU_KM := 149597870.7
const EARTH_EQUATORIAL_RADIUS_KM := 6378.1366
const EARTH_FLATTENING := 1.0 / 298.257223563
const MOON_MEAN_RADIUS_KM := 1737.4
const SUN_RADIUS_KM := 695700.0
const ARCSEC_PER_RAD := 206264.80624709636
## Geocentric centre altitude at upper-limb sunrise/sunset (deg).
const SUN_H0_DEG := -0.833
const MOON_H0_COEF := 0.7275
const MOON_H0_CONST_DEG := -0.5667
const EVENT_SAMPLE_SECONDS := 600.0


## Delta-T in seconds: TT - UT1, with UT1 approximated by UTC (the
## UT1-UTC variation is under a second, far below ephemeris needs here).
## Coefficients are the Espenak-Meeus polynomial pieces of the NASA
## Five Millennium Canon table (eclipse.gsfc.nasa.gov/SEcat5/
## deltatpoly.html), piecewise in fractional year. Outside 1600-2150
## the year is clamped to the nearest piece (best-effort only; the
## supported accuracy range is 1900-2100).
static func delta_t_seconds(jd_utc: float) -> float:
	var year := 2000.0 + (jd_utc - 2451545.0) / 365.25
	var y := clampf(year, 1600.0, 2150.0)
	if y < 1700.0:
		var t := y - 1600.0
		return 120.0 - 0.9808 * t - 0.01532 * t * t + t * t * t / 7129.0
	if y < 1800.0:
		var t := y - 1700.0
		return 8.83 + 0.1603 * t - 0.0059285 * t * t + 0.00013336 * t * t * t \
			- pow(t, 4.0) / 1174000.0
	if y < 1860.0:
		var t := y - 1800.0
		return 13.72 - 0.332447 * t + 0.0068612 * t * t + 0.0041116 * t * t * t \
			- 0.00037436 * t * t * t * t + 0.0000121272 * pow(t, 5.0) \
			- 0.0000001699 * pow(t, 6.0) + 0.000000000875 * pow(t, 7.0)
	if y < 1900.0:
		var t := y - 1860.0
		return 7.62 + 0.5737 * t - 0.251754 * t * t + 0.01680668 * t * t * t \
			- 0.0004473624 * pow(t, 4.0) + pow(t, 5.0) / 233174.0
	if y < 1920.0:
		var t := y - 1900.0
		return -2.79 + 1.494119 * t - 0.0598939 * t * t + 0.0061966 * t * t * t \
			- 0.000197 * pow(t, 4.0)
	if y < 1941.0:
		var t := y - 1920.0
		return 21.20 + 0.84493 * t - 0.076100 * t * t + 0.0020936 * t * t * t
	if y < 1961.0:
		var t := y - 1950.0
		return 29.07 + 0.407 * t - t * t / 233.0 + t * t * t / 2547.0
	if y < 1986.0:
		var t := y - 1975.0
		return 45.45 + 1.067 * t - t * t / 260.0 - t * t * t / 718.0
	if y < 2005.0:
		var t := y - 2000.0
		return 63.86 + 0.3345 * t - 0.060374 * t * t + 0.0017275 * t * t * t \
			+ 0.000651814 * pow(t, 4.0) + 0.00002373599 * pow(t, 5.0)
	if y < 2050.0:
		var t := y - 2000.0
		return 62.92 + 0.32217 * t + 0.005589 * t * t
	var u := (y - 1820.0) / 100.0
	return -20.0 + 32.0 * u * u - 0.5628 * (2150.0 - y)


## Terrestrial Time Julian Date for ephemeris evaluation
## (TT = UT1 + Delta-T; UT1 is approximated by UTC, see delta_t_seconds).
static func jd_tt_from_utc(jd_utc: float) -> float:
	return jd_utc + delta_t_seconds(jd_utc) / 86400.0


## Mean obliquity of the ecliptic in degrees (Meeus ch. 22 polynomial).
static func mean_obliquity_deg(jd_tt: float) -> float:
	var t := (jd_tt - 2451545.0) / 36525.0
	var arcsec := 84381.448 - 46.8150 * t - 0.00059 * t * t + 0.001813 * t * t * t
	return arcsec / 3600.0


static func _unit_from_ra_dec(ra_deg: float, dec_deg: float) -> Vector3:
	var ra := deg_to_rad(ra_deg)
	var dec := deg_to_rad(dec_deg)
	var cos_dec := cos(dec)
	return Vector3(cos_dec * cos(ra), cos_dec * sin(ra), sin(dec))


static func _frac(x: float) -> float:
	return x - floor(x)


## Internal Sun values (no Dictionary allocation on the hot path):
## [ra_deg, dec_deg, ecliptic_longitude_deg, distance_au, distance_km,
## jd_tt, direction Vector3, mean_longitude_deg, mean_anomaly_deg,
## eccentricity, obliquity_deg, angular_diameter_deg].
static func _sun_values(jd_utc: float) -> Array:
	var jd_tt := jd_tt_from_utc(jd_utc)
	var t := (jd_tt - 2451545.0) / 36525.0
	var l0 := fposmod(280.46646 + t * (36000.76983 + 0.0003032 * t), 360.0)
	var mean_anomaly := 357.52911 + t * (35999.05029 - 0.0001537 * t)
	var ecc := 0.016708634 - t * (0.000042037 + 0.0000001267 * t)
	var m_rad := deg_to_rad(mean_anomaly)
	var center := (1.914602 - t * (0.004817 + 0.000014 * t)) * sin(m_rad) \
		+ (0.019993 - 0.000101 * t) * sin(2.0 * m_rad) + 0.000289 * sin(3.0 * m_rad)
	var true_longitude := l0 + center
	var omega := 125.04 - 1934.136 * t
	var lambda_app := true_longitude - 0.00569 - 0.00478 * sin(deg_to_rad(omega))
	var eps0 := 23.0 + (26.0 + (21.448 - t * (46.8150 + t * (0.00059 - t * 0.001813))) / 60.0) / 60.0
	var epsilon := eps0 + 0.00256 * cos(deg_to_rad(omega))
	var lam := deg_to_rad(lambda_app)
	var eps := deg_to_rad(epsilon)
	var ra_deg := rad_to_deg(atan2(cos(eps) * sin(lam), cos(lam)))
	ra_deg = fposmod(ra_deg, 360.0)
	var dec_deg := rad_to_deg(asin(clampf(sin(eps) * sin(lam), -1.0, 1.0)))
	var distance_au := 1.000014 - 0.01671 * cos(m_rad) - 0.00014 * cos(2.0 * m_rad)
	var distance_km := distance_au * AU_KM
	return [ra_deg, dec_deg, fposmod(lambda_app, 360.0), distance_au, distance_km,
		jd_tt, _unit_from_ra_dec(ra_deg, dec_deg), l0, fposmod(mean_anomaly, 360.0),
		ecc, epsilon, rad_to_deg(2.0 * asin(clampf(SUN_RADIUS_KM / distance_km, -1.0, 1.0)))]


## Apparent geocentric Sun (Meeus ch. 25, low precision ~0.01 deg):
## {ra_deg, dec_deg (equinox of date), ecliptic_longitude_deg (apparent),
## distance_au, distance_km, angular_diameter_deg, direction (equatorial
## unit Vector3, geocentric), jd_tt}.
static func sun_geocentric(jd_utc: float) -> Dictionary:
	var v := _sun_values(jd_utc)
	return {
		"jd_utc": jd_utc, "jd_tt": v[5],
		"ra_deg": v[0], "dec_deg": v[1],
		"ecliptic_longitude_deg": v[2], "ecliptic_latitude_deg": 0.0,
		"mean_longitude_deg": v[7], "mean_anomaly_deg": v[8],
		"eccentricity": v[9], "obliquity_deg": v[10],
		"distance_au": v[3], "distance_km": v[4],
		"angular_diameter_deg": v[11], "direction": v[6],
	}


# Astronomy Engine CalcMoon periodic terms (Meeus truncated ELP series):
# [dlambda, dlat, gamma, sin_pi, p, q, r, s] in arcseconds, fundamental
# arguments L (Moon mean longitude), L' (Sun mean anomaly), F (argument of
# latitude), D (mean elongation).
const MOON_TERMS := [
	[13.9020, 14.0600, -0.0010, 0.2607, 0, 0, 0, 4], [0.4030, -4.0100, 0.3940, 0.0023, 0, 0, 0, 3],
	[2369.9120, 2373.3600, 0.6010, 28.2333, 0, 0, 0, 2], [-125.1540, -112.7900, -0.7250, -0.9781, 0, 0, 0, 1],
	[1.9790, 6.9800, -0.4450, 0.0433, 1, 0, 0, 4], [191.9530, 192.7200, 0.0290, 3.0861, 1, 0, 0, 2],
	[-8.4660, -13.5100, 0.4550, -0.1093, 1, 0, 0, 1], [22639.5000, 22609.0700, 0.0790, 186.5398, 1, 0, 0, 0],
	[18.6090, 3.5900, -0.0940, 0.0118, 1, 0, 0, -1], [-4586.4650, -4578.1300, -0.0770, 34.3117, 1, 0, 0, -2],
	[3.2150, 5.4400, 0.1920, -0.0386, 1, 0, 0, -3], [-38.4280, -38.6400, 0.0010, 0.6008, 1, 0, 0, -4],
	[-0.3930, -1.4300, -0.0920, 0.0086, 1, 0, 0, -6], [-0.2890, -1.5900, 0.1230, -0.0053, 0, 1, 0, 4],
	[-24.4200, -25.1000, 0.0400, -0.3000, 0, 1, 0, 2], [18.0230, 17.9300, 0.0070, 0.1494, 0, 1, 0, 1],
	[-668.1460, -126.9800, -1.3020, -0.3997, 0, 1, 0, 0], [0.5600, 0.3200, -0.0010, -0.0037, 0, 1, 0, -1],
	[-165.1450, -165.0600, 0.0540, 1.9178, 0, 1, 0, -2], [-1.8770, -6.4600, -0.4160, 0.0339, 0, 1, 0, -4],
	[0.2130, 1.0200, -0.0740, 0.0054, 2, 0, 0, 4], [14.3870, 14.7800, -0.0170, 0.2833, 2, 0, 0, 2],
	[-0.5860, -1.2000, 0.0540, -0.0100, 2, 0, 0, 1], [769.0160, 767.9600, 0.1070, 10.1657, 2, 0, 0, 0],
	[1.7500, 2.0100, -0.0180, 0.0155, 2, 0, 0, -1], [-211.6560, -152.5300, 5.6790, -0.3039, 2, 0, 0, -2],
	[1.2250, 0.9100, -0.0300, -0.0088, 2, 0, 0, -3], [-30.7730, -34.0700, -0.3080, 0.3722, 2, 0, 0, -4],
	[-0.5700, -1.4000, -0.0740, 0.0109, 2, 0, 0, -6], [-2.9210, -11.7500, 0.7870, -0.0484, 1, 1, 0, 2],
	[1.2670, 1.5200, -0.0220, 0.0164, 1, 1, 0, 1], [-109.6730, -115.1800, 0.4610, -0.9490, 1, 1, 0, 0],
	[-205.9620, -182.3600, 2.0560, 1.4437, 1, 1, 0, -2], [0.2330, 0.3600, 0.0120, -0.0025, 1, 1, 0, -3],
	[-4.3910, -9.6600, -0.4710, 0.0673, 1, 1, 0, -4], [0.2830, 1.5300, -0.1110, 0.0060, 1, -1, 0, 4],
	[14.5770, 31.7000, -1.5400, 0.2302, 1, -1, 0, 2], [147.6870, 138.7600, 0.6790, 1.1528, 1, -1, 0, 0],
	[-1.0890, 0.5500, 0.0210, 0.0000, 1, -1, 0, -1], [28.4750, 23.5900, -0.4430, -0.2257, 1, -1, 0, -2],
	[-0.2760, -0.3800, -0.0060, -0.0036, 1, -1, 0, -3], [0.6360, 2.2700, 0.1460, -0.0102, 1, -1, 0, -4],
	[-0.1890, -1.6800, 0.1310, -0.0028, 0, 2, 0, 2], [-7.4860, -0.6600, -0.0370, -0.0086, 0, 2, 0, 0],
	[-8.0960, -16.3500, -0.7400, 0.0918, 0, 2, 0, -2], [-5.7410, -0.0400, 0.0000, -0.0009, 0, 0, 2, 2],
	[0.2550, 0.0000, 0.0000, 0.0000, 0, 0, 2, 1], [-411.6080, -0.2000, 0.0000, -0.0124, 0, 0, 2, 0],
	[0.5840, 0.8400, 0.0000, 0.0071, 0, 0, 2, -1], [-55.1730, -52.1400, 0.0000, -0.1052, 0, 0, 2, -2],
	[0.2540, 0.2500, 0.0000, -0.0017, 0, 0, 2, -3], [0.0250, -1.6700, 0.0000, 0.0031, 0, 0, 2, -4],
	[1.0600, 2.9600, -0.1660, 0.0243, 3, 0, 0, 2], [36.1240, 50.6400, -1.3000, 0.6215, 3, 0, 0, 0],
	[-13.1930, -16.4000, 0.2580, -0.1187, 3, 0, 0, -2], [-1.1870, -0.7400, 0.0420, 0.0074, 3, 0, 0, -4],
	[-0.2930, -0.3100, 0.0040, 0.0046, 3, 0, 0, -6], [-0.2900, -1.4500, 0.1160, -0.0051, 2, 1, 0, 2],
	[-7.6490, -10.5600, 0.2590, -0.1038, 2, 1, 0, 0], [-8.6270, -7.5900, 0.0780, -0.0192, 2, 1, 0, -2],
	[-2.7400, -2.5400, 0.0220, 0.0324, 2, 1, 0, -4], [1.1810, 3.3200, -0.2120, 0.0213, 2, -1, 0, 2],
	[9.7030, 11.6700, -0.1510, 0.1268, 2, -1, 0, 0], [-0.3520, -0.3700, 0.0010, -0.0028, 2, -1, 0, -1],
	[-2.4940, -1.1700, -0.0030, -0.0017, 2, -1, 0, -2], [0.3600, 0.2000, -0.0120, -0.0043, 2, -1, 0, -4],
	[-1.1670, -1.2500, 0.0080, -0.0106, 1, 2, 0, 0], [-7.4120, -6.1200, 0.1170, 0.0484, 1, 2, 0, -2],
	[-0.3110, -0.6500, -0.0320, 0.0044, 1, 2, 0, -4], [0.7570, 1.8200, -0.1050, 0.0112, 1, -2, 0, 2],
	[2.5800, 2.3200, 0.0270, 0.0196, 1, -2, 0, 0], [2.5330, 2.4000, -0.0140, -0.0212, 1, -2, 0, -2],
	[-0.3440, -0.5700, -0.0250, 0.0036, 0, 3, 0, -2],
	[-0.9920, -0.0200, 0.0000, 0.0000, 1, 0, 2, 2], [-45.0990, -0.0200, 0.0000, -0.0010, 1, 0, 2, 0],
	[-0.1790, -9.5200, 0.0000, -0.0833, 1, 0, 2, -2], [-0.3010, -0.3300, 0.0000, 0.0014, 1, 0, 2, -4],
	[-6.3820, -3.3700, 0.0000, -0.0481, 1, 0, -2, 2], [39.5280, 85.1300, 0.0000, -0.7136, 1, 0, -2, 0],
	[9.3660, 0.7100, 0.0000, -0.0112, 1, 0, -2, -2], [0.2020, 0.0200, 0.0000, 0.0000, 1, 0, -2, -4],
	[0.4150, 0.1000, 0.0000, 0.0013, 0, 1, 2, 0], [-2.1520, -2.2600, 0.0000, -0.0066, 0, 1, 2, -2],
	[-1.4400, -1.3000, 0.0000, 0.0014, 0, 1, -2, 2], [0.3840, -0.0400, 0.0000, 0.0000, 0, 1, -2, -2],
	[1.9380, 3.6000, -0.1450, 0.0401, 4, 0, 0, 0], [-0.9520, -1.5800, 0.0520, -0.0130, 4, 0, 0, -2],
	[-0.5510, -0.9400, 0.0320, -0.0097, 3, 1, 0, 0], [-0.4820, -0.5700, 0.0050, -0.0045, 3, 1, 0, -2],
	[0.6810, 0.9600, -0.0260, 0.0115, 3, -1, 0, 0], [-0.2970, -0.2700, 0.0020, -0.0009, 2, 2, 0, -2],
	[0.2540, 0.2100, -0.0030, 0.0000, 2, -2, 0, -2], [-0.2500, -0.2200, 0.0040, 0.0014, 1, 3, 0, -2],
	[-3.9960, 0.0000, 0.0000, 0.0004, 2, 0, 2, 0], [0.5570, -0.7500, 0.0000, -0.0090, 2, 0, 2, -2],
	[-0.4590, -0.3800, 0.0000, -0.0053, 2, 0, -2, 2], [-1.2980, 0.7400, 0.0000, 0.0004, 2, 0, -2, 0],
	[0.5380, 1.1400, 0.0000, -0.0141, 2, 0, -2, -2], [0.2630, 0.0200, 0.0000, 0.0000, 1, 1, 2, 0],
	[0.4260, 0.0700, 0.0000, -0.0006, 1, 1, -2, -2], [-0.3040, 0.0300, 0.0000, 0.0003, 1, -1, 2, 0],
	[-0.3720, -0.1900, 0.0000, -0.0027, 1, -1, -2, 2], [0.4180, 0.0000, 0.0000, 0.0000, 0, 0, 4, 0],
	[-0.3300, -0.0400, 0.0000, 0.0000, 3, 0, 2, 0],
]
# Extra longitude sine terms of CalcMoon: [amplitude, phase turns, rate turns/century].
const MOON_DL_EXTRA := [
	[0.82, 0.7736, -62.5512], [0.31, 0.0466, -125.1025], [0.35, 0.5785, -25.1042],
	[0.66, 0.4591, 1335.8075], [0.64, 0.3130, -91.5680], [1.14, 0.1480, 1331.2898],
	[0.21, 0.5918, 1056.5859], [0.44, 0.5784, 1322.8595], [0.24, 0.2275, -5.7374],
	[0.28, 0.2965, 2.6929], [0.33, 0.3132, 6.3368],
]
# Latitude nutation terms of CalcMoon: [coefficient, p, q, r, s] (r is 1 here).
const MOON_N_TERMS := [
	[-526.069, 0, 0, 1, -2], [-3.352, 0, 0, 1, -4], [44.297, 1, 0, 1, -2],
	[-6.000, 1, 0, 1, -4], [20.599, -1, 0, 1, 0], [-30.598, -1, 0, 1, -2],
	[-24.649, -2, 0, 1, 0], [-2.000, -2, 0, 1, -2], [-22.571, 0, 1, 1, -2],
	[10.985, 0, -1, 1, -2],
]


## Internal Moon values (CalcMoon port, no Dictionary on the hot path):
## [ecliptic_longitude_deg, ecliptic_latitude_deg, ra_deg, dec_deg,
## distance_km, distance_au, horizontal_parallax_deg, jd_tt,
## direction Vector3, angular_diameter_deg, sin_pi_arcsec].
static func _moon_values(jd_utc: float) -> Array:
	var jd_tt := jd_tt_from_utc(jd_utc)
	var t := (jd_tt - 2451545.0) / 36525.0
	var t2 := t * t
	var dl0 := 0.0
	var dl := 0.0
	var dls_term := 0.0
	var df := 0.0
	var s1 := sin(TAU * (0.19833 + 0.05611 * t))
	var s2 := sin(TAU * (0.27869 + 0.04508 * t))
	var s3 := sin(TAU * (0.16827 - 0.36903 * t))
	var s4 := sin(TAU * (0.34734 - 5.37261 * t))
	var s5 := sin(TAU * (0.10498 - 5.37899 * t))
	var s6 := sin(TAU * (0.42681 - 0.41855 * t))
	var s7 := sin(TAU * (0.14943 - 5.37511 * t))
	dl0 = 0.84 * s1 + 0.31 * s2 + 14.27 * s3 + 7.26 * s4 + 0.28 * s5 + 0.24 * s6
	dl = 2.94 * s1 + 0.31 * s2 + 14.27 * s3 + 9.34 * s4 + 1.12 * s5 + 0.83 * s6
	dls_term = -6.40 * s1 - 1.89 * s6
	df = 0.21 * s1 + 0.31 * s2 + 14.27 * s3 - 88.70 * s4 - 15.30 * s5 + 0.24 * s6 - 1.86 * s7
	var dd := dl0 - dls_term
	var dgam := -3332e-9 * sin(TAU * (0.59734 - 5.37261 * t)) \
		- 539e-9 * sin(TAU * (0.35498 - 5.37899 * t)) \
		- 64e-9 * sin(TAU * (0.39943 - 5.37511 * t))
	var l0 := TAU * _frac(0.60643382 + 1336.85522467 * t - 0.00000313 * t2) + dl0 / ARCSEC_PER_RAD
	var arg_l := TAU * _frac(0.37489701 + 1325.55240982 * t + 0.00002565 * t2) + dl / ARCSEC_PER_RAD
	var arg_ls := TAU * _frac(0.99312619 + 99.99735956 * t - 0.00000044 * t2) + dls_term / ARCSEC_PER_RAD
	var arg_f := TAU * _frac(0.25909118 + 1342.22782980 * t - 0.00000892 * t2) + df / ARCSEC_PER_RAD
	var arg_d := TAU * _frac(0.82736186 + 1236.85308708 * t - 0.00000397 * t2) + dd / ARCSEC_PER_RAD
	var args: Array[float] = [arg_l, arg_ls, arg_f, arg_d]
	var maxes := [4, 3, 4, 6]
	var facs: Array[float] = [1.000002208, 0.997504612 - 0.002495388 * t, 1.000002708 + 139.978 * dgam, 1.0]
	# Complex powers of each fundamental in flat packed arrays (block
	# i*13 + 6 + k covers k in -6..6), exactly as in CalcMoon: CO/SI at k
	# is FAC^|k| * (cos, sin)(k * ARG), conjugate for negative k.
	var co := PackedFloat64Array()
	var si := PackedFloat64Array()
	co.resize(52)
	si.resize(52)
	for i in 4:
		var off := i * 13
		co[off + 6] = 1.0
		si[off + 6] = 0.0
		var base_c: float = cos(args[i]) * facs[i]
		var base_s: float = sin(args[i]) * facs[i]
		co[off + 7] = base_c
		si[off + 7] = base_s
		for k in range(2, maxes[i] + 1):
			co[off + 6 + k] = co[off + 6 + k - 1] * base_c - si[off + 6 + k - 1] * base_s
			si[off + 6 + k] = si[off + 6 + k - 1] * base_c + co[off + 6 + k - 1] * base_s
		for k in range(1, maxes[i] + 1):
			co[off + 6 - k] = co[off + 6 + k]
			si[off + 6 - k] = -si[off + 6 + k]
	var dlam := 0.0
	var ds := 0.0
	var gam1c := 0.0
	var sin_pi := 3422.7000
	for term in MOON_TERMS:
		var idx0 := int(term[4])
		var idx1 := int(term[5])
		var idx2 := int(term[6])
		var idx3 := int(term[7])
		var rx := 1.0
		var ry := 0.0
		if idx0 != 0:
			var cx0: float = co[6 + idx0]
			var sx0: float = si[6 + idx0]
			var nx0 := rx * cx0 - ry * sx0
			ry = ry * cx0 + rx * sx0
			rx = nx0
		if idx1 != 0:
			var cx1: float = co[13 + 6 + idx1]
			var sx1: float = si[13 + 6 + idx1]
			var nx1 := rx * cx1 - ry * sx1
			ry = ry * cx1 + rx * sx1
			rx = nx1
		if idx2 != 0:
			var cx2: float = co[26 + 6 + idx2]
			var sx2: float = si[26 + 6 + idx2]
			var nx2 := rx * cx2 - ry * sx2
			ry = ry * cx2 + rx * sx2
			rx = nx2
		if idx3 != 0:
			var cx3: float = co[39 + 6 + idx3]
			var sx3: float = si[39 + 6 + idx3]
			var nx3 := rx * cx3 - ry * sx3
			ry = ry * cx3 + rx * sx3
			rx = nx3
		dlam += float(term[0]) * ry
		ds += float(term[1]) * ry
		gam1c += float(term[2]) * rx
		sin_pi += float(term[3]) * rx
	var n_lat := 0.0
	for term in MOON_N_TERMS:
		var idx0 := int(term[1])
		var idx1 := int(term[2])
		var idx2 := int(term[3])
		var idx3 := int(term[4])
		var rx := 1.0
		var ry := 0.0
		if idx0 != 0:
			var cx0: float = co[6 + idx0]
			var sx0: float = si[6 + idx0]
			var nx0 := rx * cx0 - ry * sx0
			ry = ry * cx0 + rx * sx0
			rx = nx0
		if idx1 != 0:
			var cx1: float = co[13 + 6 + idx1]
			var sx1: float = si[13 + 6 + idx1]
			var nx1 := rx * cx1 - ry * sx1
			ry = ry * cx1 + rx * sx1
			rx = nx1
		if idx2 != 0:
			var cx2: float = co[26 + 6 + idx2]
			var sx2: float = si[26 + 6 + idx2]
			var nx2 := rx * cx2 - ry * sx2
			ry = ry * cx2 + rx * sx2
			rx = nx2
		if idx3 != 0:
			var cx3: float = co[39 + 6 + idx3]
			var sx3: float = si[39 + 6 + idx3]
			var nx3 := rx * cx3 - ry * sx3
			ry = ry * cx3 + rx * sx3
			rx = nx3
		n_lat += float(term[0]) * ry
	for extra in MOON_DL_EXTRA:
		dlam += float(extra[0]) * sin(TAU * (float(extra[1]) + float(extra[2]) * t))
	var s_lat := arg_f + ds / ARCSEC_PER_RAD
	var lat_seconds := (1.000002708 + 139.978 * dgam) * (18518.511 + 1.189 + gam1c) * sin(s_lat) \
		- 6.24 * sin(3.0 * s_lat) + n_lat
	var ecl_lon_rad := fposmod(l0 + dlam / ARCSEC_PER_RAD, TAU)
	var ecl_lat_rad := lat_seconds * SkyMath.ARCSEC_TO_RAD
	var distance_au := (ARCSEC_PER_RAD * (EARTH_EQUATORIAL_RADIUS_KM / AU_KM)) \
		/ (0.999953253 * sin_pi)
	var distance_km := distance_au * AU_KM
	var ecl_lon_deg := rad_to_deg(ecl_lon_rad)
	var ecl_lat_deg := rad_to_deg(ecl_lat_rad)
	var obl := deg_to_rad(mean_obliquity_deg(jd_tt))
	var cos_lat := cos(ecl_lat_rad)
	var ex := cos_lat * cos(ecl_lon_rad)
	var ey := cos_lat * sin(ecl_lon_rad)
	var ez := sin(ecl_lat_rad)
	var eq := Vector3(ex, ey * cos(obl) - ez * sin(obl), ey * sin(obl) + ez * cos(obl))
	var ra_deg := fposmod(rad_to_deg(atan2(eq.y, eq.x)), 360.0)
	var dec_deg := rad_to_deg(asin(clampf(eq.z, -1.0, 1.0)))
	var parallax_deg := rad_to_deg(asin(clampf(EARTH_EQUATORIAL_RADIUS_KM / distance_km, -1.0, 1.0)))
	return [ecl_lon_deg, ecl_lat_deg, ra_deg, dec_deg, distance_km, distance_au,
		parallax_deg, jd_tt, eq.normalized(),
		rad_to_deg(2.0 * asin(clampf(MOON_MEAN_RADIUS_KM / distance_km, -1.0, 1.0))), sin_pi]


## Geocentric Moon (CalcMoon port): {ecliptic_longitude_deg,
## ecliptic_latitude_deg, ra_deg, dec_deg (equinox of date, via mean
## obliquity), distance_km, distance_au, horizontal_parallax_deg,
## angular_diameter_deg (geocentric), direction (equatorial unit Vector3,
## geocentric), jd_tt}.
static func moon_geocentric(jd_utc: float) -> Dictionary:
	var v := _moon_values(jd_utc)
	return {
		"jd_utc": jd_utc, "jd_tt": v[7],
		"ecliptic_longitude_deg": v[0], "ecliptic_latitude_deg": v[1],
		"ra_deg": v[2], "dec_deg": v[3],
		"distance_km": v[4], "distance_au": v[5],
		"horizontal_parallax_deg": v[6],
		"angular_diameter_deg": v[9], "direction": v[8],
		"sin_pi_arcsec": v[10],
	}


## Sea-level observer geocentric position in kilometres, equatorial frame
## of date (X: RA 0, Y: RA 90 deg, Z: north celestial pole). Exact ellipsoid
## conversion from geodetic latitude (Meeus ch. 40 geometry, vector form).
static func observer_geocentric_position_km(lat_deg: float, lon_deg: float, jd_utc: float) -> Vector3:
	var lat := deg_to_rad(lat_deg)
	var ecc2 := EARTH_FLATTENING * (2.0 - EARTH_FLATTENING)
	var sin_lat := sin(lat)
	var prime_vertical := EARTH_EQUATORIAL_RADIUS_KM / sqrt(1.0 - ecc2 * sin_lat * sin_lat)
	var p := prime_vertical * cos(lat)
	var z := prime_vertical * (1.0 - ecc2) * sin_lat
	var lst := SkyMath.lst_rad(jd_utc, lon_deg)
	return Vector3(p * cos(lst), p * sin(lst), z)


## Topocentric unit direction (equatorial, of date) of a geocentric body
## position given in kilometres: exact parallax by vector subtraction.
static func topocentric_direction(geocentric_position_km: Vector3, jd_utc: float, lat_deg: float, lon_deg: float) -> Vector3:
	var topo := geocentric_position_km - observer_geocentric_position_km(lat_deg, lon_deg, jd_utc)
	return topo.normalized()


static func _ra_dec_from_direction(dir: Vector3) -> Vector2:
	var unit := dir.normalized()
	return Vector2(fposmod(rad_to_deg(atan2(unit.y, unit.x)), 360.0),
		rad_to_deg(asin(clampf(unit.z, -1.0, 1.0))))


## Horizontal coordinates of an of-date RA/Dec at an instant and place:
## Vector2(altitude_deg, azimuth_deg) with azimuth from north through east
## in [0, 360). Geometric altitude, without refraction.
static func horizontal(ra_deg: float, dec_deg: float, jd_utc: float, lat_deg: float, lon_deg: float) -> Vector2:
	return _horizontal_with_lst(ra_deg, dec_deg, SkyMath.lst_rad(jd_utc, lon_deg), lat_deg)


static func _horizontal_with_lst(ra_deg: float, dec_deg: float, lst: float, lat_deg: float) -> Vector2:
	var altaz := SkyMath.equatorial_to_horizontal(deg_to_rad(ra_deg), deg_to_rad(dec_deg), lst, deg_to_rad(lat_deg))
	return Vector2(rad_to_deg(altaz.x), rad_to_deg(altaz.y))


## Atmospheric refraction in degrees at a true altitude (Bennett /
## Saemundsson): R = 1.02 / tan(h + 10.3/(h + 5.11)) arcminutes, h in
## degrees. Valid roughly for h in [-1, 90]; input is clamped to that range.
static func refraction_deg(alt_true_deg: float) -> float:
	var h := clampf(alt_true_deg, -1.0, 90.0)
	var arcmin := 1.02 / tan(deg_to_rad(h + 10.3 / (h + 5.11)))
	return maxf(arcmin, 0.0) / 60.0


## Apparent altitude: true geometric altitude plus refraction.
static func apparent_altitude_deg(alt_true_deg: float) -> float:
	return alt_true_deg + refraction_deg(alt_true_deg)


## Topocentric Sun state at an instant and place. Keys: alt_deg (true
## geometric), alt_apparent_deg, az_deg, dir (world unit Vector3,
## N = -Z, E = +X, Up = +Y), ra_deg, dec_deg (topocentric, of date),
## distance_au, distance_km, ecliptic_longitude_deg (apparent geocentric),
## angular_diameter_deg, jd_utc, jd_tt. Short aliases alt, alt_apparent,
## az mirror the long keys.
static func sun_state(jd_utc: float, lat_deg: float, lon_deg: float) -> Dictionary:
	var geo := _sun_values(jd_utc)
	var geo_pos: Vector3 = geo[6] * float(geo[4])
	var observer_pos := observer_geocentric_position_km(lat_deg, lon_deg, jd_utc)
	var topo_vec := geo_pos - observer_pos
	var topo_range_km := topo_vec.length()
	var topo_dir := topo_vec.normalized()
	var topo_ra_dec := _ra_dec_from_direction(topo_dir)
	var lst := SkyMath.lst_rad(jd_utc, lon_deg)
	var altaz := _horizontal_with_lst(topo_ra_dec.x, topo_ra_dec.y, lst, lat_deg)
	var basis := SkyMath.celestial_to_world_basis(lst, deg_to_rad(lat_deg))
	var world_dir: Vector3 = basis * topo_dir
	var alt_apparent := apparent_altitude_deg(altaz.x)
	return {
		"alt_deg": altaz.x, "alt": altaz.x,
		"alt_apparent_deg": alt_apparent, "alt_apparent": alt_apparent,
		"az_deg": altaz.y, "az": altaz.y,
		"dir": world_dir,
		"ra_deg": topo_ra_dec.x, "dec_deg": topo_ra_dec.y,
		"geocentric_ra_deg": geo[0], "geocentric_dec_deg": geo[1],
		"distance_au": geo[3], "distance_km": topo_range_km,
		"geocentric_distance_km": geo[4],
		"ecliptic_longitude_deg": geo[2],
		"angular_diameter_deg": rad_to_deg(2.0 * asin(clampf(SUN_RADIUS_KM / topo_range_km, -1.0, 1.0))),
		"jd_utc": jd_utc, "jd_tt": geo[5],
	}


## Signed smallest angle from a to b in degrees, in (-180, 180].
static func _wrap180_deg(angle_deg: float) -> float:
	var wrapped := fposmod(angle_deg + 180.0, 360.0) - 180.0
	return 180.0 if wrapped == -180.0 else wrapped


## Topocentric Moon state with phase geometry. Keys of sun_state plus:
## geocentric_ra_deg/dec_deg, geocentric_distance_km, distance_km
## (topocentric range), horizontal_parallax_deg, semidiameter_deg,
## illuminated_fraction (alias k), phase_angle_deg (Sun-Moon-observer),
## elongation_deg, phase (0..1: 0 new, 0.25 first quarter, 0.5 full,
## 0.75 last quarter), waxing, position_angle_bright_limb_deg (chi,
## alias chi_deg: eastward from celestial north to the bright limb),
## parallactic_angle_deg (alias q_deg: eastward from celestial north to
## the zenith tangent), bright_limb_rel_vertical_deg (chi - q wrapped to
## (-180, 180]), ecliptic_longitude_deg / ecliptic_latitude_deg
## (geocentric). Degenerate tangent-plane cases (Moon at the zenith or at
## the celestial pole) report chi/q as 0.
static func moon_state(jd_utc: float, lat_deg: float, lon_deg: float) -> Dictionary:
	var geo := _moon_values(jd_utc)
	var sun_geo := _sun_values(jd_utc)
	var geo_pos: Vector3 = geo[8] * float(geo[4])
	var observer_pos := observer_geocentric_position_km(lat_deg, lon_deg, jd_utc)
	var topo_vec := geo_pos - observer_pos
	var topo_range_km := topo_vec.length()
	var topo_dir := topo_vec.normalized()
	var topo_ra_dec := _ra_dec_from_direction(topo_dir)
	var lst := SkyMath.lst_rad(jd_utc, lon_deg)
	var altaz := _horizontal_with_lst(topo_ra_dec.x, topo_ra_dec.y, lst, lat_deg)
	var basis := SkyMath.celestial_to_world_basis(lst, deg_to_rad(lat_deg))
	var world_dir: Vector3 = basis * topo_dir
	var alt_apparent := apparent_altitude_deg(altaz.x)
	var sun_geo_pos: Vector3 = sun_geo[6] * float(sun_geo[4])
	var sun_topo_dir := (sun_geo_pos - observer_pos).normalized()
	var elongation_deg := rad_to_deg(acos(clampf(topo_dir.dot(sun_topo_dir), -1.0, 1.0)))
	var to_sun := (sun_geo_pos - observer_pos - topo_vec).normalized()
	var to_observer := (-topo_vec).normalized()
	var phase_angle_deg := rad_to_deg(acos(clampf(to_sun.dot(to_observer), -1.0, 1.0)))
	var illum := clampf(0.5 * (1.0 + to_sun.dot(to_observer)), 0.0, 1.0)
	var mean_elong := fposmod(float(geo[0]) - float(sun_geo[2]), 360.0)
	var waxing := mean_elong < 180.0
	var phase := mean_elong / 360.0
	var chi_deg := 0.0
	var q_deg := 0.0
	var pole := Vector3(0, 0, 1)
	var t_north_raw := pole - topo_dir * pole.dot(topo_dir)
	if t_north_raw.length() > 1e-9:
		var t_north := t_north_raw.normalized()
		var t_east_raw := pole.cross(topo_dir)
		if t_east_raw.length() > 1e-9:
			var t_east := t_east_raw.normalized()
			var t_sun_raw := sun_topo_dir - topo_dir * sun_topo_dir.dot(topo_dir)
			if t_sun_raw.length() > 1e-9:
				var t_sun := t_sun_raw.normalized()
				chi_deg = fposmod(rad_to_deg(atan2(t_sun.dot(t_east), t_sun.dot(t_north))), 360.0)
			var phi := deg_to_rad(lat_deg)
			var zenith := Vector3(cos(phi) * cos(lst), cos(phi) * sin(lst), sin(phi))
			var t_zen_raw := zenith - topo_dir * zenith.dot(topo_dir)
			if t_zen_raw.length() > 1e-9:
				var t_zen := t_zen_raw.normalized()
				q_deg = fposmod(rad_to_deg(atan2(t_zen.dot(t_east), t_zen.dot(t_north))), 360.0)
	var semidiameter := rad_to_deg(asin(clampf(MOON_MEAN_RADIUS_KM / topo_range_km, -1.0, 1.0)))
	return {
		"alt_deg": altaz.x, "alt": altaz.x,
		"alt_apparent_deg": alt_apparent, "alt_apparent": alt_apparent,
		"az_deg": altaz.y, "az": altaz.y,
		"dir": world_dir,
		"ra_deg": topo_ra_dec.x, "dec_deg": topo_ra_dec.y,
		"geocentric_ra_deg": geo[2], "geocentric_dec_deg": geo[3],
		"distance_km": topo_range_km, "distance_au": geo[5],
		"geocentric_distance_km": geo[4],
		"horizontal_parallax_deg": geo[6],
		"angular_diameter_deg": 2.0 * semidiameter, "semidiameter_deg": semidiameter,
		"illuminated_fraction": illum, "k": illum,
		"phase_angle_deg": phase_angle_deg, "elongation_deg": elongation_deg,
		"phase": phase, "waxing": waxing,
		"position_angle_bright_limb_deg": chi_deg, "chi_deg": chi_deg,
		"parallactic_angle_deg": q_deg, "q_deg": q_deg,
		"bright_limb_rel_vertical_deg": _wrap180_deg(chi_deg - q_deg),
		"ecliptic_longitude_deg": geo[0],
		"ecliptic_latitude_deg": geo[1],
		"jd_utc": jd_utc, "jd_tt": geo[7],
	}


## Geocentric (centre-of-Earth) altitude in degrees, without refraction.
static func sun_geocentric_altitude_deg(jd_utc: float, lat_deg: float, lon_deg: float) -> float:
	var geo := _sun_values(jd_utc)
	return horizontal(float(geo[0]), float(geo[1]), jd_utc, lat_deg, lon_deg).x


## Geocentric Moon altitude and horizontal parallax: Vector2(alt_deg, pi_deg).
static func moon_geocentric_altitude_deg(jd_utc: float, lat_deg: float, lon_deg: float) -> Vector2:
	var geo := _moon_values(jd_utc)
	var alt := horizontal(float(geo[2]), float(geo[3]), jd_utc, lat_deg, lon_deg).x
	return Vector2(alt, float(geo[6]))


static func _moon_event_value_deg(jd_utc: float, lat_deg: float, lon_deg: float) -> float:
	var alt_pi := moon_geocentric_altitude_deg(jd_utc, lat_deg, lon_deg)
	return alt_pi.x - (MOON_H0_COEF * alt_pi.y + MOON_H0_CONST_DEG)


static func _civil_midnight_jd(year: int, month: int, day: int, utc_offset_minutes: int, use_eu_dst: bool) -> float:
	if not use_eu_dst:
		return SkyMath.julian_date(year, month, day, 0, 0, 0.0, utc_offset_minutes)
	var jd_utc_guess := SkyMath.julian_date(year, month, day, 0, 0, 0.0, 0)
	var offset := SkyTime.eu_dst_offset_minutes_at_jd(jd_utc_guess)
	var jd := SkyMath.julian_date(year, month, day, 0, 0, 0.0, offset)
	var refined := SkyTime.eu_dst_offset_minutes_at_jd(jd)
	if refined != offset:
		jd = SkyMath.julian_date(year, month, day, 0, 0, 0.0, refined)
	return jd


## UTC JD window [start, end) of one local civil day as
## {"start_jd_utc", "end_jd_utc"} (a Dictionary, not Vector2: 32-bit
## Vector2 components would round a JD near 2.46M to 6-hour steps).
## With use_eu_dst the two midnights resolve their own EU DST offsets,
## so transition days are 23 or 25 hours long; otherwise the fixed
## utc_offset_minutes applies.
static func civil_day_window_jd(year: int, month: int, day: int, utc_offset_minutes: int, use_eu_dst: bool) -> Dictionary:
	var start_jd := _civil_midnight_jd(year, month, day, utc_offset_minutes, use_eu_dst)
	var next := SkyMath.calendar_from_julian_date(SkyMath.julian_date(year, month, day, 12, 0, 0.0, 0) + 1.0)
	var end_jd := _civil_midnight_jd(int(next["year"]), int(next["month"]), int(next["day"]), utc_offset_minutes, use_eu_dst)
	return {"start_jd_utc": start_jd, "end_jd_utc": end_jd}


## sample_func(t) returns Vector2(event_value, geocentric_altitude_deg);
## one ephemeris evaluation per sample feeds both series.
static func _sample_day(start_jd: float, end_jd: float, sample_func: Callable) -> Dictionary:
	var times: Array = []
	var vals: Array = []
	var alts: Array = []
	var steps := int(ceil((end_jd - start_jd) * 86400.0 / EVENT_SAMPLE_SECONDS))
	for i in steps + 1:
		var t: float = start_jd + float(i) * EVENT_SAMPLE_SECONDS / 86400.0
		if t > end_jd:
			t = end_jd
		var pair: Vector2 = sample_func.call(t)
		times.append(t)
		vals.append(pair.x)
		alts.append(pair.y)
		if t >= end_jd:
			break
	return {"times": times, "vals": vals, "alts": alts}


static func _bisect(func_at: Callable, t0: float, t1: float, v0: float) -> float:
	var lo := t0
	var hi := t1
	var vlo := v0
	for _iteration in 60:
		if (hi - lo) * 86400.0 < 1.0:
			break
		var mid := 0.5 * (lo + hi)
		var vm := float(func_at.call(mid))
		if (vlo < 0.0 and vm < 0.0) or (vlo >= 0.0 and vm >= 0.0):
			lo = mid
			vlo = vm
		else:
			hi = mid
	return 0.5 * (lo + hi)


static func _find_crossings(samples: Dictionary, func_at: Callable) -> Dictionary:
	var times: Array = samples["times"]
	var vals: Array = samples["vals"]
	var rises: Array = []
	var sets: Array = []
	for i in times.size() - 1:
		_collect_crossings(func_at, float(times[i]), float(times[i + 1]),
			float(vals[i]), float(vals[i + 1]), 0, rises, sets)
	return {"rises": rises, "sets": sets}


## One sample interval: bisect a sign change, or -- when both ends share
## a sign but the midpoint overshoots toward zero beyond both ends (a
## local extremum between samples, e.g. the Sun grazing the horizon at a
## polar tangent, where a brief excursion can hide between two 10-minute
## samples) -- recurse into both halves (down to ~600/16 s intervals).
static func _collect_crossings(func_at: Callable, t0: float, t1: float, v0: float, v1: float, depth: int, rises: Array, sets: Array) -> void:
	if v0 < 0.0 and v1 >= 0.0:
		rises.append(_bisect(func_at, t0, t1, v0))
	elif v0 >= 0.0 and v1 < 0.0:
		sets.append(_bisect(func_at, t0, t1, v0))
	elif depth < 4:
		var tm := 0.5 * (t0 + t1)
		var vm := float(func_at.call(tm))
		var toward_zero := (v0 < 0.0 and v1 < 0.0 and vm > maxf(v0, v1)) \
			or (v0 >= 0.0 and v1 >= 0.0 and vm < minf(v0, v1))
		if toward_zero:
			_collect_crossings(func_at, t0, tm, v0, vm, depth + 1, rises, sets)
			_collect_crossings(func_at, tm, t1, vm, v1, depth + 1, rises, sets)


## Civil-day summary selection: the FIRST rise and the FIRST set in the
## day, chosen independently (JD values stay in 64-bit containers, never
## Vector2). A day can start with the body already up and set in the
## morning, then rise again in the evening (common for the Moon, and
## possible for the Sun near a polar transition); pairing them would
## discard that valid morning set. {"rise_jd_utc", "set_jd_utc"} with
## null for "absent". Callers that assume rise < set (SkyTime balanced
## boundaries and manual anchors, the sky panel times in Main) see the
## ordinary ordering on normal days; only grazing/polar days differ.
static func _first_rise_set(crossings: Dictionary) -> Dictionary:
	var rises: Array = crossings["rises"]
	var sets: Array = crossings["sets"]
	var rise: Variant = float(rises[0]) if not rises.is_empty() else null
	var sunset: Variant = float(sets[0]) if not sets.is_empty() else null
	return {"rise_jd_utc": rise, "set_jd_utc": sunset}


## Matched pair for callers that need one daily up-interval: first rise
## and the first set after it (nulls when absent). Kept separate from
## the civil-day summary above; sun_events uses it only for day_length.
static func paired_rise_set(rises: Array, sets: Array) -> Dictionary:
	var rise: Variant = null
	var sunset: Variant = null
	if not rises.is_empty():
		rise = float(rises[0])
		for s in sets:
			if float(s) > float(rise):
				sunset = float(s)
				break
	elif not sets.is_empty():
		sunset = float(sets[0])
	return {"rise_jd_utc": rise, "set_jd_utc": sunset}


static func _refine_extremum(samples: Dictionary, alt_func: Callable, find_max: bool) -> Array:
	var times: Array = samples["times"]
	var alts: Array = samples["alts"]
	var best_i := 0
	for i in alts.size():
		if (find_max and float(alts[i]) > float(alts[best_i])) or \
				(not find_max and float(alts[i]) < float(alts[best_i])):
			best_i = i
	var lo := float(times[maxi(best_i - 1, 0)])
	var hi := float(times[mini(best_i + 1, times.size() - 1)])
	if hi <= lo:
		return [lo, float(alts[best_i])]
	# Golden-section search on the bracket around the extreme sample.
	var inv_phi := (sqrt(5.0) - 1.0) / 2.0
	var c := hi - inv_phi * (hi - lo)
	var d := lo + inv_phi * (hi - lo)
	var fc := float(alt_func.call(c))
	var fd := float(alt_func.call(d))
	for _iteration in 64:
		if (hi - lo) * 86400.0 < 1.0:
			break
		if (fc > fd) == find_max:
			hi = d
			d = c
			fd = fc
			c = hi - inv_phi * (hi - lo)
			fc = float(alt_func.call(c))
		else:
			lo = c
			c = d
			fc = fd
			d = lo + inv_phi * (hi - lo)
			fd = float(alt_func.call(d))
	var t_mid := 0.5 * (lo + hi)
	return [t_mid, float(alt_func.call(t_mid))]


static func _event_flags(vals: Array, rises: Array, sets: Array) -> Vector2:
	# x = always_up, y = always_down (as 1.0/0.0), from sample signs.
	if not rises.is_empty() or not sets.is_empty() or vals.is_empty():
		return Vector2.ZERO
	var any_below := false
	var any_above := false
	for v in vals:
		if float(v) < 0.0:
			any_below = true
		elif float(v) > 0.0:
			any_above = true
	return Vector2(1.0 if not any_below else 0.0, 1.0 if not any_above else 0.0)


## [dawn_jd_or_null, dusk_jd_or_null] for one twilight threshold:
## first rising crossing and first setting crossing in the day.
static func _twilight_pair(samples: Dictionary, alt_func: Callable, threshold_deg: float) -> Array:
	var times: Array = samples["times"]
	var alts: Array = samples["alts"]
	var vals: Array = []
	for a in alts:
		vals.append(float(a) - threshold_deg)
	var sub := {"times": times, "vals": vals}
	var crossings := _find_crossings(sub, func(t: float) -> float: return float(alt_func.call(t)) - threshold_deg)
	var rises: Array = crossings["rises"]
	var sets: Array = crossings["sets"]
	var dawn: Variant = float(rises[0]) if not rises.is_empty() else null
	var dusk: Variant = float(sets[0]) if not sets.is_empty() else null
	return [dawn, dusk]


## Sun events of one local civil day (year/month/day at the place, fixed
## utc_offset_minutes or EU DST when use_eu_dst). Event times are UTC JDs
## or null when absent that day. Keys: sunrise_jd_utc, sunset_jd_utc
## (FIRST rise and FIRST set in [day_start, day_end), chosen
## independently -- on a grazing polar day the first set can precede the
## first rise; see _first_rise_set. SkyTime's balanced boundaries and
## manual anchors and Main's sky panel sunrise/sunset text read these
## fields and assume the ordinary rise < set order of normal days),
## transit_jd_utc, transit_alt_deg (geocentric), solar_noon_jd_utc (same
## as transit), solar_midnight_jd_utc, solar_midnight_alt_deg,
## always_up, always_down, day_length_hours (from the paired
## rise+following set, null when no such pair falls in the day),
## civil_dawn_jd_utc / civil_dusk_jd_utc,
## nautical_*, astronomical_* (thresholds -6/-12/-18 deg; dawn = first
## rising crossing, dusk = first setting crossing, null when absent),
## day_start_jd_utc, day_end_jd_utc. Threshold: geocentric altitude
## -0.833 deg (upper limb with refraction). Search: 10-minute sampling
## plus bisection with local-extremum refinement between samples (see
## _collect_crossings), robust for polar and midnight-crossing days.
## Worker-thread entry for Main's next-date prefetch: computes the
## events and stores them into a plain holder dictionary, so the task
## callable never needs to capture (and keep alive) a scene instance.
static func prefetch_events_into(holder: Dictionary, year: int, month: int, day: int, lat_deg: float, lon_deg: float, utc_offset_minutes := 60, use_eu_dst := false) -> void:
	holder["events"] = sun_events(year, month, day, lat_deg, lon_deg, utc_offset_minutes, use_eu_dst)


static func sun_events(year: int, month: int, day: int, lat_deg: float, lon_deg: float, utc_offset_minutes := 60, use_eu_dst := false) -> Dictionary:
	var window := civil_day_window_jd(year, month, day, utc_offset_minutes, use_eu_dst)
	var alt_func := func(t: float) -> float: return sun_geocentric_altitude_deg(t, lat_deg, lon_deg)
	var sample_func := func(t: float) -> Vector2:
		var alt := sun_geocentric_altitude_deg(t, lat_deg, lon_deg)
		return Vector2(alt - SUN_H0_DEG, alt)
	var samples := _sample_day(float(window["start_jd_utc"]), float(window["end_jd_utc"]), sample_func)
	var rising_func := func(t: float) -> float: return sun_geocentric_altitude_deg(t, lat_deg, lon_deg) - SUN_H0_DEG
	var crossings := _find_crossings(samples, rising_func)
	var pair := _first_rise_set(crossings)
	var flags := _event_flags(samples["vals"], crossings["rises"], crossings["sets"])
	var transit := _refine_extremum(samples, alt_func, true)
	var midnight := _refine_extremum(samples, alt_func, false)
	var civil := _twilight_pair(samples, alt_func, -6.0)
	var nautical := _twilight_pair(samples, alt_func, -12.0)
	var astronomical := _twilight_pair(samples, alt_func, -18.0)
	var matched := paired_rise_set(crossings["rises"], crossings["sets"])
	var day_length: Variant = null
	if matched["rise_jd_utc"] != null and matched["set_jd_utc"] != null:
		day_length = (float(matched["set_jd_utc"]) - float(matched["rise_jd_utc"])) * 24.0
	elif flags.x > 0.5:
		day_length = 24.0
	elif flags.y > 0.5:
		day_length = 0.0
	return {
		"sunrise_jd_utc": pair["rise_jd_utc"], "sunset_jd_utc": pair["set_jd_utc"],
		"transit_jd_utc": transit[0], "transit_alt_deg": transit[1],
		"solar_noon_jd_utc": transit[0],
		"solar_midnight_jd_utc": midnight[0], "solar_midnight_alt_deg": midnight[1],
		"always_up": flags.x > 0.5, "always_down": flags.y > 0.5,
		"day_length_hours": day_length,
		"civil_dawn_jd_utc": civil[0], "civil_dusk_jd_utc": civil[1],
		"nautical_dawn_jd_utc": nautical[0], "nautical_dusk_jd_utc": nautical[1],
		"astronomical_dawn_jd_utc": astronomical[0], "astronomical_dusk_jd_utc": astronomical[1],
		"rises_jd_utc": crossings["rises"], "sets_jd_utc": crossings["sets"],
		"day_start_jd_utc": window["start_jd_utc"], "day_end_jd_utc": window["end_jd_utc"],
	}


## Moon events of one local civil day, same day/offset conventions as
## sun_events. Keys: moonrise_jd_utc, moonset_jd_utc (FIRST rise and
## FIRST set in [day_start, day_end), chosen independently -- a day
## commonly starts with the Moon up, sets in the morning and rises again
## in the evening; either may be null), transit_jd_utc,
## transit_alt_deg (geocentric), always_up, always_down, rises_jd_utc,
## sets_jd_utc (all crossings), day_start_jd_utc, day_end_jd_utc.
## Threshold: geocentric altitude 0.7275*pi - 0.5667 deg with pi the
## horizontal parallax at that instant (upper limb, with refraction and
## parallax combined, Meeus ch. 40).
static func moon_events(year: int, month: int, day: int, lat_deg: float, lon_deg: float, utc_offset_minutes := 60, use_eu_dst := false) -> Dictionary:
	var window := civil_day_window_jd(year, month, day, utc_offset_minutes, use_eu_dst)
	var alt_func := func(t: float) -> float: return moon_geocentric_altitude_deg(t, lat_deg, lon_deg).x
	var sample_func := func(t: float) -> Vector2:
		var alt_pi := moon_geocentric_altitude_deg(t, lat_deg, lon_deg)
		return Vector2(alt_pi.x - (MOON_H0_COEF * alt_pi.y + MOON_H0_CONST_DEG), alt_pi.x)
	var samples := _sample_day(float(window["start_jd_utc"]), float(window["end_jd_utc"]), sample_func)
	var rising_func := func(t: float) -> float: return _moon_event_value_deg(t, lat_deg, lon_deg)
	var crossings := _find_crossings(samples, rising_func)
	var pair := _first_rise_set(crossings)
	var flags := _event_flags(samples["vals"], crossings["rises"], crossings["sets"])
	var transit := _refine_extremum(samples, alt_func, true)
	return {
		"moonrise_jd_utc": pair["rise_jd_utc"], "moonset_jd_utc": pair["set_jd_utc"],
		"transit_jd_utc": transit[0], "transit_alt_deg": transit[1],
		"always_up": flags.x > 0.5, "always_down": flags.y > 0.5,
		"rises_jd_utc": crossings["rises"], "sets_jd_utc": crossings["sets"],
		"day_start_jd_utc": window["start_jd_utc"], "day_end_jd_utc": window["end_jd_utc"],
	}


## Best instant of the total solar eclipse of 2026-08-12 at a place:
## the UTC instant that day with the smallest topocentric Sun-Moon
## centre separation while the Sun's apparent altitude is at least
## `min_alt_deg`. Pure and deterministic, so callers compute it
## once and cache it. `visible` is true when the discs actually
## overlap at the winning instant (separation below the sum of
## the topocentric semidiameters). Keys: jd_utc, separation_deg,
## sun_alt_deg (true geometric), sun_alt_apparent_deg, sun_rising,
## sun_radius_deg, moon_radius_deg, visible.
##
## Search shape (review P3-9): the conjunction peaks near 18:00
## UTC and topocentric parallax shifts any place's closest
## approach by at most ~2 h, so no overlapping discs can occur
## outside a generous 08:00-24:00 UTC window. A coarse Sun-only
## pass (30-min steps) finds the spans with the Sun up enough -
## expanded by one step each side, plus the fixed 16:30-19:30 UTC
## conjunction core so a grazing pass can never be missed - and
## the Moon is only sampled inside those spans (30-min steps,
## capped count, altitude gated exactly per candidate), then the
## winner is refined by golden-section search on the separation
## (unimodal in time) to a few seconds. Measured on PC this is a
## few milliseconds (the former full-day scan was ~50-65 ms).
static func eclipse_2026_08_12_best(lat_deg: float, lon_deg: float, min_alt_deg := 2.0) -> Dictionary:
	var lat := clampf(lat_deg, -90.0, 90.0)
	var win_start := SkyMath.julian_date(2026, 8, 12, 8, 0, 0.0, 0)
	var win_end := SkyMath.julian_date(2026, 8, 13, 0, 0, 0.0, 0)
	var sun_step := 1800.0 / 86400.0
	var spans: Array = [[SkyMath.julian_date(2026, 8, 12, 16, 30, 0.0, 0.0), SkyMath.julian_date(2026, 8, 12, 19, 30, 0.0, 0.0)]]
	var run_start := NAN
	var t := win_start
	while t <= win_end + 0.000001:
		var up := float(sun_state(t, lat, lon_deg)["alt_apparent_deg"]) >= min_alt_deg
		if up and not is_finite(run_start):
			run_start = t
		if not up and is_finite(run_start):
			spans.append([run_start - sun_step, t])
			run_start = NAN
		t += sun_step
	if is_finite(run_start):
		spans.append([run_start - sun_step, win_end])
	spans.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var merged: Array = []
	var total_span_days := 0.0
	for sp in spans:
		var s0 := clampf(float((sp as Array)[0]), win_start, win_end)
		var s1 := clampf(float((sp as Array)[1]), win_start, win_end)
		if s1 < s0:
			continue
		if not merged.is_empty() and s0 <= float((merged.back() as Array)[1]):
			var last: Array = merged.back()
			last[1] = maxf(float(last[1]), s1)
		else:
			merged.append([s0, s1])
	for sp in merged:
		total_span_days += float((sp as Array)[1]) - float((sp as Array)[0])
	var best_jd := NAN
	var best_sep := INF
	var coarse_step := maxf(1800.0 / 86400.0, total_span_days / 8.0)
	for sp in merged:
		var tt := float((sp as Array)[0])
		while tt <= float((sp as Array)[1]) + 0.000001:
			var cand := _eclipse_candidate(tt, lat, lon_deg, min_alt_deg)
			if not cand.is_empty() and float(cand["separation_deg"]) < best_sep:
				best_sep = float(cand["separation_deg"])
				best_jd = tt
			tt += coarse_step
	if not is_finite(best_jd):
		return {"visible": false, "jd_utc": NAN, "separation_deg": INF}
	# Golden-section refine on the RAW (ungated) separation: it is
	# smooth and unimodal in time, unlike the altitude-gated one
	# (a hard wall where the Sun drops below the gate - 49N's
	# winner sits right on it). The gated optimum is then either
	# the raw minimum (when it passes the gate) or the gate
	# boundary nearest it, found by bisection against the coarse
	# winner (valid by construction) - both are compared gated.
	var lo := best_jd - coarse_step
	var hi := best_jd + coarse_step
	var gr := (sqrt(5.0) - 1.0) * 0.5
	var x1 := hi - gr * (hi - lo)
	var x2 := lo + gr * (hi - lo)
	var f1 := _eclipse_sep_raw(x1, lat, lon_deg)
	var f2 := _eclipse_sep_raw(x2, lat, lon_deg)
	for i in 12:
		if f1 > f2:
			lo = x1
			x1 = x2
			f1 = f2
			x2 = lo + gr * (hi - lo)
			f2 = _eclipse_sep_raw(x2, lat, lon_deg)
		else:
			hi = x2
			x2 = x1
			f2 = f1
			x1 = hi - gr * (hi - lo)
			f1 = _eclipse_sep_raw(x1, lat, lon_deg)
	var t_star := (lo + hi) * 0.5
	var candf := _eclipse_candidate(t_star, lat, lon_deg, min_alt_deg)
	if not candf.is_empty() and float(candf["separation_deg"]) < best_sep:
		best_sep = float(candf["separation_deg"])
		best_jd = t_star
	elif float(sun_state(t_star, lat, lon_deg)["alt_apparent_deg"]) < min_alt_deg:
		# Raw minimum sits past the gate wall: the gated optimum
		# is on the boundary between it and the coarse winner.
		var valid_jd := best_jd
		var invalid_jd := t_star
		for i in 10:
			var mid := (valid_jd + invalid_jd) * 0.5
			if float(sun_state(mid, lat, lon_deg)["alt_apparent_deg"]) >= min_alt_deg:
				valid_jd = mid
			else:
				invalid_jd = mid
		var candb := _eclipse_candidate(valid_jd, lat, lon_deg, min_alt_deg)
		if not candb.is_empty() and float(candb["separation_deg"]) < best_sep:
			best_sep = float(candb["separation_deg"])
			best_jd = valid_jd
	# Totality would leave a black eyepiece (the Moon disc
	# swallows the Sun whole): where the gated winner covers
	# the Sun completely or nearly so (visible crescent under
	# 5% of the Sun's diameter), step to just BEFORE totality
	# instead - the instant a thin crescent of about 6.5% of
	# the diameter still shows - so the child actually sees the
	# bitten Sun. When that instant fails the altitude gate,
	# the matching instant just after totality is taken.
	# Partial-eclipse places keep the winner untouched.
	var win_sun := sun_state(best_jd, lat, lon_deg)
	var win_moon := moon_state(best_jd, lat, lon_deg)
	var win_sun_r := float(win_sun["angular_diameter_deg"]) * 0.5
	var win_moon_r := float(win_moon["semidiameter_deg"])
	var crescent_frac := (best_sep - (win_moon_r - win_sun_r)) / maxf(0.0001, 2.0 * win_sun_r)
	if crescent_frac < 0.05:
		var target_sep := (win_moon_r - win_sun_r) + 0.065 * 2.0 * win_sun_r
		var picked := _eclipse_crescent_edge(best_jd, target_sep, lat, lon_deg, min_alt_deg)
		if is_finite(picked):
			best_jd = picked
			best_sep = _eclipse_sep_raw(best_jd, lat, lon_deg)
	var sun := sun_state(best_jd, lat, lon_deg)
	var moon := moon_state(best_jd, lat, lon_deg)
	var sun_r := float(sun["angular_diameter_deg"]) * 0.5
	var moon_r := float(moon["semidiameter_deg"])
	var ahead := sun_state(best_jd + 240.0 / 86400.0, lat, lon_deg)
	return {
		"jd_utc": best_jd,
		"separation_deg": best_sep,
		"sun_alt_deg": float(sun["alt_deg"]),
		"sun_alt_apparent_deg": float(sun["alt_apparent_deg"]),
		"sun_rising": float(ahead["alt_deg"]) >= float(sun["alt_deg"]),
		"sun_radius_deg": sun_r,
		"moon_radius_deg": moon_r,
		"visible": best_sep < sun_r + moon_r,
	}


## Instant near `peak_jd` (closest approach) where the raw
## separation equals `target_sep` - the edge of totality with
## a thin crescent left - on the BEFORE side first, then just
## after. Each side brackets by 5-minute steps outward from
## the peak, then bisects the (monotone) separation between
## the bracketing instants. A side whose crossing instant
## fails the altitude gate is skipped; NAN when neither side
## works (the caller then keeps the closest-approach winner).
static func _eclipse_crescent_edge(peak_jd: float, target_sep: float, lat_deg: float, lon_deg: float, min_alt_deg: float) -> float:
	for side_i in 2:
		var side := -1.0 if side_i == 0 else 1.0
		var step := 600.0 / 86400.0
		var near_jd := peak_jd
		var far_jd := NAN
		for i in 24:
			var cand_jd := peak_jd + side * step * float(i + 1)
			if _eclipse_sep_raw(cand_jd, lat_deg, lon_deg) >= target_sep:
				far_jd = cand_jd
				break
			near_jd = cand_jd
		if not is_finite(far_jd):
			continue
		var under_jd := near_jd
		var over_jd := far_jd
		for i in 8:
			var mid_jd := (under_jd + over_jd) * 0.5
			if _eclipse_sep_raw(mid_jd, lat_deg, lon_deg) >= target_sep:
				over_jd = mid_jd
			else:
				under_jd = mid_jd
		if float(sun_state(over_jd, lat_deg, lon_deg)["alt_apparent_deg"]) >= min_alt_deg:
			return over_jd
	return NAN


## Raw topocentric separation at an instant (no altitude gate):
## smooth and unimodal in time, so the golden-section refine can
## bracket the true closest approach even past the gate wall.
static func _eclipse_sep_raw(jd_utc: float, lat_deg: float, lon_deg: float) -> float:
	var sun := sun_state(jd_utc, lat_deg, lon_deg)
	var moon := moon_state(jd_utc, lat_deg, lon_deg)
	var sun_dir: Vector3 = sun["dir"]
	var moon_dir: Vector3 = moon["dir"]
	return rad_to_deg(sun_dir.normalized().angle_to(moon_dir.normalized()))


## The ONE eligibility rule for the eclipse jump (review P2-2/P2-3):
## the atlas button's active state and the explorer's pre-commit
## check both call this, and Main.go_to_sky_instant re-validates
## the same generic constraints for its part. True only when the
## whole destination works end to end: not paused, finite and
## in-range instant (same year/offset limits Main applies), the
## phase policy satisfied (the eclipse may pass `allow_day_phase`
## for high-Sun totality; the good-time finder never does), and
## the filtered Sun would actually show there (the shared
## SkyVisibility.sun_view_ok rule on the destination weather) -
## so a tap can never move the clock and then fail to open.
## `offset_minutes` is the hybrid UTC offset at the instant and
## `today_ymd` the local today [year, month, day], both from the
## caller's SkyTime (the same values Main reads).
static func eclipse_jump_ok(jd_utc: float, lat_deg: float, lon_deg: float, weather: String, paused: bool, allow_day_phase: bool, offset_minutes: float, today_ymd: Array) -> bool:
	if paused or not is_finite(jd_utc):
		return false
	if today_ymd.size() < 3:
		return false
	var target_fields := SkyMath.calendar_from_julian_date(jd_utc + offset_minutes / 1440.0)
	var target_year := int(target_fields["year"])
	if target_year < SUPPORTED_YEAR_MIN or target_year > SUPPORTED_YEAR_MAX:
		return false
	var target_noon := SkyMath.julian_date(target_year, int(target_fields["month"]), int(target_fields["day"]), 12, 0, 0.0, 0)
	var today_noon := SkyMath.julian_date(int(today_ymd[0]), int(today_ymd[1]), int(today_ymd[2]), 12, 0, 0.0, 0)
	if absi(roundi(target_noon - today_noon)) > 3660:
		return false
	var sun := sun_state(jd_utc, lat_deg, lon_deg)
	# Direction-of-travel samples only matter for the morning/
	# evening phase split, which the daytime-enabled eclipse
	# caller does not need (review P3-7): skip both evaluations
	# there. The ordinary caller keeps the exact sampling.
	var rising := true
	if not allow_day_phase:
		var ahead := sun_state(jd_utc + 240.0 / 86400.0, lat_deg, lon_deg)
		var behind := sun_state(jd_utc - 240.0 / 86400.0, lat_deg, lon_deg)
		rising = float(ahead["alt_deg"]) >= float(behind["alt_deg"])
	var phase := DayLight.derive_phase(float(sun["alt_deg"]), rising)
	if phase == "day" and not allow_day_phase:
		return false
	if phase not in DayLight.PHASES:
		return false
	return SkyVisibility.sun_view_ok(float(sun["alt_deg"]), weather)


static func _eclipse_candidate(jd_utc: float, lat_deg: float, lon_deg: float, min_alt_deg: float) -> Dictionary:
	var sun := sun_state(jd_utc, lat_deg, lon_deg)
	if float(sun["alt_apparent_deg"]) < min_alt_deg:
		return {}
	var moon := moon_state(jd_utc, lat_deg, lon_deg)
	var sun_dir: Vector3 = sun["dir"]
	var moon_dir: Vector3 = moon["dir"]
	var sep := rad_to_deg(sun_dir.normalized().angle_to(moon_dir.normalized()))
	return {"separation_deg": sep}
