extends RefCounted
## Pure model of Jupiter's four Galilean moons (Io, Europa, Ganymede,
## Callisto) for the telescope stage (Astronomical Sky IV-E1). No Node,
## no scene, no UI; preloads only from scripts/astronomy/. Inputs are UTC
## Julian Dates from SkyMath plus latitude/longitude in degrees (east
## positive). World directions follow SkyMath convention (North = -Z,
## East = +X, Up = +Y), like planets.gd and sun_moon.gd.
##
## Supported accuracy range: years 1900-2100 (same documented contract as
## planets.gd); the analytic theory is verified here against JPL Horizons
## for 2025-2027 and runs without accuracy guarantees outside that window.
##
## Algorithms: a GDScript port of Astronomy Engine's `JupiterMoons`
## (cosinekitty/astronomy, MIT, Don Cross -- see THIRD_PARTY.md), which
## translates the IMCCE L1 analytic theory of Duriez, Lainey and Vienne
## (the E5-family Galilean-moon theory): VSOP-style harmonic series for
## the Keplerian elements a, l, z, zeta per moon, the ELEM2PV conversion
## to jovicentric position vectors in Jupiter's equatorial frame, and
## the fixed Rotation_JUP_EQJ rotation into the Earth-equatorial J2000
## frame (EQJ). Positions are jovicentric at the light-time-corrected
## instant (the Jupiter-system range to the observer), as the upstream
## documentation requires for a picture seen from Earth.
##
## Dictionary contract of jupiter_moons (stable API for the telescope
## renderer): jd_utc, jd_tt (receive TT), jd_tt_emitted (TT at light
## emission from the Jupiter system), light_time_days,
## jupiter_ra_deg / jupiter_dec_deg / jupiter_dir_date (topocentric,
## equinox of date), jupiter_distance_au (topocentric range),
## jupiter_angular_radius_deg (equatorial), and moons: an array of four
## Dictionaries in Io..Callisto order with id ("jupiter_moon:io"),
## body_key, kind ("jupiter_moon"), horizons_id ("501".."504"),
## ra_deg / dec_deg (topocentric, equinox of date), alt_deg, az_deg,
## dir (world unit Vector3), eq_dir_date (equatorial unit Vector3 of
## date), offset_east_arcsec (dRA * cos(dec_jupiter) from Jupiter, sky
## tangent plane), offset_north_arcsec (dDec from Jupiter),
## separation_arcsec / separation_deg, distance_au (topocentric range),
## jovicentric_distance_au, in_front_of_disc (transit: nearer than
## Jupiter and within its equatorial angular radius), behind_disc
## (occultation: farther and within the radius), jd_tt_emitted.

const SkyMath := preload("res://scripts/astronomy/sky_math.gd")
const SunMoon := preload("res://scripts/astronomy/sun_moon.gd")
const Planets := preload("res://scripts/astronomy/planets.gd")

const SUPPORTED_YEAR_MIN := 1900
const SUPPORTED_YEAR_MAX := 2100
const AU_KM := 149597870.7
const C_AU_PER_DAY := 173.14463267424034
## Jupiter equatorial radius (IAU/WGCCRE, km) for the disc-crossing flag.
const JUPITER_EQUATORIAL_RADIUS_KM := 71492.0
## Down-leg light-time iterations (converges far below an arcsecond).
const LIGHT_TIME_PASSES := 3
## JD_TT of 1950-01-01T00:00; the L1 series argument t counts TT days
## from there (upstream `time.tt + 18262.5` with tt days since J2000.0).
const JD_TT_1950 := 2433282.5
const ARCSEC_PER_DEG := 3600.0

const MOON_KEYS: Array[String] = ["io", "europa", "ganymede", "callisto"]
const HORIZONS_IDS := {
	"io": "501",
	"europa": "502",
	"ganymede": "503",
	"callisto": "504",
}
## Fixed rotation Jupiter-equatorial (JUP) -> Earth-equatorial J2000
## (EQJ), rows as in Astronomy Engine `Rotation_JUP_EQJ` (MIT).
const ROTATION_JUP_EQJ := [
	[9.99432765338654e-01, -3.36771074697641e-02, 0.0],
	[3.03959428906285e-02, 9.02057912352809e-01, 4.30543388542295e-01],
	[-1.44994559663353e-02, -4.30299169409101e-01, 9.02569881273754e-01],
]

## L1 harmonic series per moon, ported term by term from Astronomy
## Engine (source/c/astronomy.c, commit 865d3da, MIT -- see
## THIRD_PARTY.md). Each term is [amplitude, phase, frequency] with
## argument = phase + t * frequency for t in TT days since 1950-01-01.
## `a` sums cosines (semi-major axis, AU), `l` sums sines (mean anomaly
## correction on top of al0 + al1 * t, radians), `z` pairs cosines into
## (k, h) and `zeta` pairs cosines into (q, p). `mu` is in AU^3/day^2.
const MOON_MODEL := {
	"io": {"mu": 2.82489428433814e-07, "al0": 1.446213296021224, "al1": 3.5515522861824, "a": [[0.0028210960212903, 0.0, 0.0]], "l": [[-0.0001925258348666, 4.9369589722645, 0.01358483658305], [-9.70803596076e-05, 4.3188796477322, 0.01303413843243], [-8.988174165e-05, 1.9080016428617, 0.00305064867158], [-5.53101050262e-05, 1.4936156681569, 0.01293892891155]], "z": [[0.0041510849668155, 4.089939635545, -0.01290686414666], [0.0006260521444113, 1.446188898627, 3.5515522949802], [3.52747346169e-05, 2.1256287034578, 0.00012727416567]], "zeta": [[0.0003142172466014, 2.7964219722923, -0.002315096098], [9.04169207946e-05, 1.0477061879627, -0.00056920638196]]},
	"europa": {"mu": 2.82483274392893e-07, "al0": -0.3735263437471362, "al1": 1.76932271112347, "a": [[0.0044871037804314, 0.0, 0.0], [4.324367498e-07, 1.819645606291, 1.7822295777568]], "l": [[0.0008576433172936, 4.3188693178264, 0.01303413830805], [0.0004549582875086, 1.4936531751079, 0.01293892881962], [0.0003248939825174, 1.8196494533458, 1.7822295777568], [-0.0003074250079334, 4.9377037005911, 0.01358483286724], [0.0001982386144784, 1.907986905476, 0.00305101212869], [0.0001834063551804, 2.1402853388529, 0.00145009789338], [-0.0001434383188452, 5.622214036663, 0.89111478887838], [-7.71939140944e-05, 4.300272437235, 2.6733443704266]], "z": [[-0.0093589104136341, 4.0899396509039, -0.01290686414666], [0.0002988994545555, 5.9097265185595, 1.7693227079462], [0.000213903639035, 2.1256289300016, 0.00012727418407], [0.0001980963564781, 2.743516829265, 0.00067797343009], [0.0001210388158965, 5.5839943711203, 3.20566149e-05], [8.37042048393e-05, 1.6094538368039, -0.90402165808846], [8.23525166369e-05, 1.4461887708689, 3.5515522949802]], "zeta": [[0.0040404917832303, 1.0477063169425, -0.0005692064054], [0.0002200421034564, 3.3368857864364, -0.00012491307307], [0.0001662544744719, 2.4134862374711, 0.0], [5.90282470983e-05, 5.9719930968366, -3.056160225e-05]]},
	"ganymede": {"mu": 2.82498184184723e-07, "al0": 0.2874089391143348, "al1": 0.878207923589328, "a": [[0.0071566594572575, 0.0, 0.0], [1.393029911e-06, 1.1586745884981, 2.6733443704266]], "l": [[0.0002310797886226, 2.1402987195942, 0.00145009784384], [-0.0001828635964118, 4.3188672736968, 0.01303413828263], [0.0001512378778204, 4.9373102372298, 0.01358483481252], [-0.0001163720969778, 4.300265986149, 2.6733443704266], [-9.55478069846e-05, 1.4936612842567, 0.01293892879857], [8.15246854464e-05, 5.6222137132535, 0.89111478887838], [-8.01219679602e-05, 1.2995922951532, 1.0034433456729], [-6.07017260182e-05, 0.64978769669238, 0.50172167043264]], "z": [[0.0014289811307319, 2.1256295942739, 0.00012727413029], [0.000771093122676, 5.5836330003496, 3.20643411e-05], [0.0005925911780766, 4.0899396636448, -0.01290686414666], [0.0002045597496146, 5.2713683670372, -0.12523544076106], [0.0001785118648258, 0.28743156721063, 0.8782079244252], [0.0001131999784893, 1.4462127277818, 3.5515522949802], [-6.5877816921e-05, 2.2702423990985, -1.7951364394537], [4.97058888328e-05, 5.9096792204858, 1.7693227129285]], "zeta": [[0.0015932721570848, 3.3368862796665, -0.00012491307058], [0.0008533093128905, 2.4133881688166, 0.0], [0.0003513347911037, 5.9720789850127, -3.056101771e-05], [-0.0001441929255483, 1.0477061764435, -0.00056920632124]]},
	"callisto": {"mu": 2.82492144889909e-07, "al0": -0.3620341291375704, "al1": 0.376486233433828, "a": [[0.0125879701715314, 0.0, 0.0], [3.595204947e-06, 0.64965776007116, 0.50172168165034], [2.7580210652e-06, 1.808423578151, 3.1750660413359]], "l": [[0.0005586040123824, 2.1404207189815, 0.00145009793231], [-0.0003805813868176, 2.7358844897853, 2.972965062e-05], [0.0002205152863262, 0.649796525964, 0.5017216724358], [0.0001877895151158, 1.8084787604005, 3.1750660413359], [7.66916975242e-05, 6.2720114319755, 1.3928364636651], [7.47056855106e-05, 1.2995916202344, 1.0034433456729]], "z": [[0.0073755808467977, 5.5836071576084, 3.206509914e-05], [0.0002065924169942, 5.9209831565786, 0.37648624194703], [0.0001589869764021, 0.28744006242623, 0.8782079244252], [-0.0001561131605348, 2.1257397865089, 0.00012727441285], [0.0001486043380971, 1.4462134301023, 3.5515522949802], [6.35073108731e-05, 5.9096803285954, 1.7693227129285], [5.99351698525e-05, 4.1125517584798, -2.7985797954589], [5.40660842731e-05, 5.5390350845569, 0.00286834082283], [-4.89596900866e-05, 4.6218149483338, -0.62695712529519]], "zeta": [[0.0038422977898495, 2.4133922085557, 0.0], [0.0022453891791894, 5.9721736773277, -3.056125525e-05], [-0.0002604479450559, 3.3368746306409, -0.00012491309972], [3.3211214323e-05, 5.5604137742337, 0.00290037688507]]},
}


## Signed smallest angle in degrees, in (-180, 180].
static func _wrap180_deg(angle_deg: float) -> float:
	var wrapped := fposmod(angle_deg + 180.0, 360.0) - 180.0
	return 180.0 if wrapped == -180.0 else wrapped


## ELEM2PV port (upstream JupiterMoon_elem2pv, FORTRAN original at
## IMCCE): Keplerian elements [a, AL, k, h, q, p] -> position in the
## Jupiter-equatorial frame (AU). Velocity is not needed by the game.
static func _elem2pv(mu: float, elem: Array) -> Vector3:
	var a := float(elem[0])
	var al := float(elem[1])
	var k := float(elem[2])
	var h := float(elem[3])
	var q := float(elem[4])
	var p := float(elem[5])
	var ee := al
	var de := 1.0
	for _iteration in 40:
		var ce := cos(ee)
		var se := sin(ee)
		de = (al - ee + k * se - h * ce) / (1.0 - k * ce - h * se)
		ee += de
		if absf(de) < 1.0e-12:
			break
	var ce := cos(ee)
	var se := sin(ee)
	var dle := h * ce - k * se
	var rsam1 := -k * ce - h * se
	var phi := sqrt(maxf(1.0 - k * k - h * h, 0.0))
	var psi := 1.0 / (1.0 + phi)
	var x1 := a * (ce - k - psi * h * dle)
	var y1 := a * (se - h + psi * k * dle)
	# mu (mean motion) only enters the velocity, which the port omits.
	var _an := sqrt(mu / (a * a * a))
	var f2 := 2.0 * sqrt(maxf(1.0 - q * q - p * p, 0.0))
	var p2 := 1.0 - 2.0 * p * p
	var q2 := 1.0 - 2.0 * q * q
	var pq := 2.0 * p * q
	return Vector3(x1 * p2 + y1 * pq, x1 * pq + y1 * q2, (q * y1 - x1 * p) * f2)


## Jovicentric position (AU) in the Earth-equatorial J2000 frame (EQJ)
## at TT Julian Date `jd_tt`: CalcJupiterMoon port -- elements from the
## harmonic series at t days since 1950-01-01 TT, ELEM2PV, then the
## fixed JUP -> EQJ rotation.
static func _jovicentric_j2000(moon_key: String, jd_tt: float) -> Vector3:
	var model: Dictionary = MOON_MODEL[moon_key]
	var t := jd_tt - JD_TT_1950
	var a := 0.0
	for term in model["a"]:
		a += float(term[0]) * cos(float(term[1]) + t * float(term[2]))
	var al := float(model["al0"]) + t * float(model["al1"])
	for term in model["l"]:
		al += float(term[0]) * sin(float(term[1]) + t * float(term[2]))
	al = fposmod(al, TAU)
	var k := 0.0
	var h := 0.0
	for term in model["z"]:
		var arg := float(term[1]) + t * float(term[2])
		k += float(term[0]) * cos(arg)
		h += float(term[0]) * sin(arg)
	var q := 0.0
	var p := 0.0
	for term in model["zeta"]:
		var arg := float(term[1]) + t * float(term[2])
		q += float(term[0]) * cos(arg)
		p += float(term[0]) * sin(arg)
	var local := _elem2pv(float(model["mu"]), [a, al, k, h, q, p])
	# Upstream RotateState contracts columns (target_i sums
	# rot[j][i] * state_j), i.e. the stored matrix is applied transposed.
	var r := ROTATION_JUP_EQJ
	return Vector3(
		float(r[0][0]) * local.x + float(r[1][0]) * local.y + float(r[2][0]) * local.z,
		float(r[0][1]) * local.x + float(r[1][1]) * local.y + float(r[2][1]) * local.z,
		float(r[0][2]) * local.x + float(r[1][2]) * local.y + float(r[2][2]) * local.z)


## Jovicentric position (AU, EQJ) of one moon at an emission TT JD.
## Unknown moon keys return Vector3.ZERO.
static func jovicentric_position_au(moon_key: String, jd_tt: float) -> Vector3:
	if moon_key not in MOON_MODEL:
		return Vector3.ZERO
	return _jovicentric_j2000(moon_key, jd_tt)


## Topocentric Galilean-moon picture at one UTC instant and place (see
## the file header for the Dictionary contract). `jupiter_data` may be a
## Planets.planet_state("jupiter", ...) Dictionary for the same
## instant/place to reuse the Jupiter centre; empty computes it. The
## moons are evaluated at the emission instant jd_tt - light_time so
## the picture matches what arrives at the observer now.
static func jupiter_moons(jd_utc: float, lat_deg: float, lon_deg: float, jupiter_data: Dictionary = {}) -> Dictionary:
	var lat := clampf(lat_deg, -90.0, 90.0)
	var jd_tt := SunMoon.jd_tt_from_utc(jd_utc)
	var prec := SkyMath.precession_matrix_j2000_to_date(jd_tt)
	var observer_date_km := SunMoon.observer_geocentric_position_km(lat, lon_deg, jd_utc)
	var observer_j2000_au: Vector3 = prec.transposed() * observer_date_km / AU_KM
	var earth_pos: Vector3 = Planets._helio_j2000("earth", jd_tt)
	var centre: Dictionary = jupiter_data
	if centre.is_empty() or not centre.has("eq_dir_date"):
		centre = Planets.planet_state("jupiter", jd_utc, lat, lon_deg)
	var centre_ra := float(centre["ra_deg"])
	var centre_dec := float(centre["dec_deg"])
	var centre_dir_date: Vector3 = centre["eq_dir_date"]
	var centre_basis := SkyMath.celestial_to_world_basis(SkyMath.lst_rad(jd_utc, lon_deg), deg_to_rad(lat))
	# Light-time loop on the Jupiter-system range (observer fixed at the
	# receive instant; Jupiter heliocentric at the emission instant).
	var tau_days := float(centre["distance_au"]) / C_AU_PER_DAY
	var jupiter_range_au := float(centre["distance_au"])
	var jupiter_helio := Vector3.ZERO
	for _pass in LIGHT_TIME_PASSES:
		jupiter_helio = Planets._helio_j2000("jupiter", jd_tt - tau_days)
		jupiter_range_au = (jupiter_helio - earth_pos - observer_j2000_au).length()
		tau_days = jupiter_range_au / C_AU_PER_DAY
	var jd_emit := jd_tt - tau_days
	var jupiter_radius_deg := rad_to_deg(asin(clampf(
		JUPITER_EQUATORIAL_RADIUS_KM / (jupiter_range_au * AU_KM), -1.0, 1.0)))
	var los_j2000 := SkyMath.j2000_unit_vector(
		deg_to_rad(float(centre["ra_j2000_deg"])), deg_to_rad(float(centre["dec_j2000_deg"])))
	var moons: Array = []
	for key in MOON_KEYS:
		var jovi := _jovicentric_j2000(key, jd_emit)
		var topo_vec: Vector3 = jupiter_helio + jovi - earth_pos - observer_j2000_au
		var topo_range_au := topo_vec.length()
		var topo_dir_j2000 := topo_vec.normalized()
		var eq_dir_date: Vector3 = (prec * topo_dir_j2000).normalized()
		var ra_deg := fposmod(rad_to_deg(atan2(eq_dir_date.y, eq_dir_date.x)), 360.0)
		var dec_deg := rad_to_deg(asin(clampf(eq_dir_date.z, -1.0, 1.0)))
		var world_dir: Vector3 = centre_basis * eq_dir_date
		var altaz := SkyMath.world_dir_to_alt_az(world_dir)
		var off_east := _wrap180_deg(ra_deg - centre_ra) * cos(deg_to_rad(centre_dec)) * ARCSEC_PER_DEG
		var off_north := (dec_deg - centre_dec) * ARCSEC_PER_DEG
		var sep_arcsec := sqrt(off_east * off_east + off_north * off_north)
		var depth := jovi.dot(los_j2000)
		var within_disc := sep_arcsec / ARCSEC_PER_DEG < jupiter_radius_deg
		moons.append({
			"id": "jupiter_moon:" + key,
			"body_key": key,
			"kind": "jupiter_moon",
			"horizons_id": HORIZONS_IDS[key],
			"ra_deg": ra_deg, "dec_deg": dec_deg,
			"ra_j2000_deg": fposmod(rad_to_deg(atan2(topo_dir_j2000.y, topo_dir_j2000.x)), 360.0),
			"dec_j2000_deg": rad_to_deg(asin(clampf(topo_dir_j2000.z, -1.0, 1.0))),
			"alt_deg": rad_to_deg(altaz.x),
			"az_deg": rad_to_deg(altaz.y),
			"dir": world_dir, "eq_dir_date": eq_dir_date,
			"offset_east_arcsec": off_east,
			"offset_north_arcsec": off_north,
			"separation_arcsec": sep_arcsec,
			"separation_deg": sep_arcsec / ARCSEC_PER_DEG,
			"distance_au": topo_range_au,
			"jovicentric_distance_au": jovi.length(),
			"in_front_of_disc": depth < 0.0 and within_disc,
			"behind_disc": depth > 0.0 and within_disc,
			"jd_tt_emitted": jd_emit,
		})
	return {
		"jd_utc": jd_utc, "jd_tt": jd_tt, "jd_tt_emitted": jd_emit,
		"light_time_days": tau_days,
		"jupiter_ra_deg": centre_ra, "jupiter_dec_deg": centre_dec,
		"jupiter_dir_date": centre_dir_date,
		"jupiter_distance_au": jupiter_range_au,
		"jupiter_angular_radius_deg": jupiter_radius_deg,
		"moons": moons,
	}

