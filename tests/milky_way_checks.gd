extends RefCounted
## Milky Way layer checks (Astronomical Sky III-A): the galactic basis and
## its known directions (galactic centre, north galactic pole, Deneb,
## Schedar, Kaus Australis against the real HYG catalog), the SVS 4851 UV
## mapping sampled on the shipped data/astronomy/milky_way.png (band
## brightness ordering, dark poles, LMC/Carina asymmetry against the
## mirrored sky), exact co-rotation with the catalog stars across seasons
## and latitudes, the band mesh seam, and the shader + shader-free layer
## behaviour (visibility epsilon, uniform caching, rebuild throttle,
## horizon extinction, variants A < B < C, shader/standard agreement).
## Headless, offline; runs as part of tests/astronomy_test.gd.

const SkyMath := preload("res://scripts/astronomy/sky_math.gd")
const StarCatalog := preload("res://scripts/astronomy/star_catalog.gd")
const MilkyWayLayer := preload("res://scripts/view3d/milky_way_layer.gd")

const MILKY_WAY_IMAGE := "res://data/astronomy/milky_way.png"
const MANIFEST := "res://data/astronomy/MILKY_WAY_MANIFEST.json"


static func run(check: Callable) -> void:
	var catalog = StarCatalog.new()
	check.call(catalog.load_catalog(), "Milky Way checks: HYG catalog loads")
	_basis_checks(check)
	_known_direction_checks(check, catalog)
	_svs_uv_checks(check)
	_asset_checks(check, catalog)
	_corotation_checks(check, catalog)
	_mesh_checks(check)
	_layer_checks(check)


static func _wrap_deg_diff(a: float, b: float) -> float:
	return absf(fposmod(a - b + 180.0, 360.0) - 180.0)


static func _radec_deg(dir_j2000: Vector3) -> Vector2:
	return Vector2(fposmod(rad_to_deg(atan2(dir_j2000.y, dir_j2000.x)), 360.0),
			rad_to_deg(asin(clampf(dir_j2000.normalized().z, -1.0, 1.0))))


static func _basis_checks(check: Callable) -> void:
	var basis := SkyMath.galactic_to_j2000_basis()
	check.call(absf(basis.x.length() - 1.0) < 1e-6 and absf(basis.y.length() - 1.0) < 1e-6
			and absf(basis.z.length() - 1.0) < 1e-6, "Galactic Basis columns are unit vectors")
	check.call(absf(basis.x.dot(basis.y)) < 1e-6 and absf(basis.x.dot(basis.z)) < 1e-6
			and absf(basis.y.dot(basis.z)) < 1e-6, "Galactic Basis columns are orthogonal")
	check.call(absf(basis.determinant() - 1.0) < 1e-6, "Galactic Basis is right-handed (det = +1)")
	check.call((basis.x.cross(basis.y) - basis.z).length() < 1e-6, "Galactic X cross Y equals Z")
	check.call(basis.x.is_equal_approx(Vector3(-0.0548755604, -0.8734370902, -0.4838350155))
			and basis.z.is_equal_approx(Vector3(-0.8676661490, -0.1980763734, 0.4559837762)),
		"Galactic Basis carries the exact Hipparcos/Gaia ICRS->Galactic columns")
	# The axes themselves are the l/b landmarks.
	check.call(SkyMath.galactic_unit_vector(0.0, 0.0).distance_to(basis.x) < 1e-9, "l=0, b=0 is the galactic centre axis")
	check.call(SkyMath.galactic_unit_vector(PI / 2.0, 0.0).distance_to(basis.y) < 1e-9, "l=90 deg is the Cygnus axis")
	check.call(SkyMath.galactic_unit_vector(0.7, PI / 2.0).distance_to(basis.z) < 1e-9, "b=+90 deg is the north galactic pole axis for any l")
	# Round trip (l, b) -> J2000 -> (l, b). The direction must reconstruct
	# everywhere (pole rows included); coordinate-wise tolerances apply
	# away from the poles, where l (and asin near +-90 deg) ill-conditions
	# under float32 vectors.
	var round_trip := true
	for l_deg in [0.0, 10.0, 84.3, 121.4, 180.0, 270.0, 359.0]:
		for b_deg in [-89.0, -45.0, -6.3, 0.0, 2.0, 30.0, 89.0]:
			var original := SkyMath.galactic_unit_vector(deg_to_rad(l_deg), deg_to_rad(b_deg))
			var lb := SkyMath.j2000_to_galactic_lb(original)
			var ok := rad_to_deg(SkyMath.galactic_unit_vector(lb.x, lb.y).angle_to(original)) < 0.001
			if absf(b_deg) < 85.0:
				ok = ok and absf(rad_to_deg(lb.y) - b_deg) < 1e-3 and _wrap_deg_diff(rad_to_deg(lb.x), l_deg) < 1e-3
			ok = ok and lb.x >= 0.0 and lb.x < TAU and lb.y >= -PI / 2.0 and lb.y <= PI / 2.0
			round_trip = round_trip and ok
	check.call(round_trip, "Galactic (l, b) round-trips through J2000 on a 7x7 grid within ranges")


static func _known_direction_checks(check: Callable, catalog) -> void:
	var basis := SkyMath.galactic_to_j2000_basis()
	var centre := _radec_deg(basis.x)
	check.call(_wrap_deg_diff(centre.x, 266.405) < 0.05 and absf(centre.y + 28.936) < 0.05,
		"Galactic centre is at RA 266.405 deg, Dec -28.936 deg (got %.3f/%.3f)" % [centre.x, centre.y])
	var pole := _radec_deg(basis.z)
	check.call(_wrap_deg_diff(pole.x, 192.859) < 0.05 and absf(pole.y - 27.128) < 0.05,
		"North galactic pole is at RA 192.859 deg, Dec +27.128 deg (got %.3f/%.3f)" % [pole.x, pole.y])
	# Known bright stars against the real catalog (published galactic
	# coordinates: Deneb l=84.3 b=+2.0, Schedar l=121.4 b=-6.3).
	var deneb: int = catalog.find_by_hr(7924)
	var deneb_lb := SkyMath.j2000_to_galactic_lb(catalog.vectors[deneb])
	check.call(_wrap_deg_diff(rad_to_deg(deneb_lb.x), 84.3) < 1.5 and absf(rad_to_deg(deneb_lb.y) - 2.0) < 1.5,
		"Deneb sits at l~84.3 deg, b~+2.0 deg (got %.2f/%.2f)" % [rad_to_deg(deneb_lb.x), rad_to_deg(deneb_lb.y)])
	var schedar: int = catalog.find_by_hr(168)
	var schedar_lb := SkyMath.j2000_to_galactic_lb(catalog.vectors[schedar])
	check.call(_wrap_deg_diff(rad_to_deg(schedar_lb.x), 121.4) < 1.5 and absf(rad_to_deg(schedar_lb.y) + 6.3) < 1.5,
		"Schedar sits at l~121.4 deg, b~-6.3 deg (got %.2f/%.2f)" % [rad_to_deg(schedar_lb.x), rad_to_deg(schedar_lb.y)])
	# Kaus Australis (epsilon Sagittarii, RA 276.08 deg, Dec -34.38 deg)
	# is found by direction: the catalog carries several rows for the
	# Sagittarius teapot stars, so the HR row alone is not a stable pick.
	# Its published galactic position is l~359 deg, b~-10 deg (beside the
	# galactic centre direction).
	var kaus_dir := SkyMath.j2000_unit_vector(deg_to_rad(276.08), deg_to_rad(-34.38))
	var kaus_index := -1
	var kaus_cos := -2.0
	for i in catalog.star_count():
		var d: float = catalog.vectors[i].dot(kaus_dir)
		if d > kaus_cos:
			kaus_cos = d
			kaus_index = i
	var kaus_lb := SkyMath.j2000_to_galactic_lb(catalog.vectors[kaus_index])
	check.call(kaus_index >= 0 and rad_to_deg(acos(clampf(kaus_cos, -1.0, 1.0))) < 0.5
			and _wrap_deg_diff(rad_to_deg(kaus_lb.x), 0.0) < 3.0
			and rad_to_deg(kaus_lb.y) > -14.0 and rad_to_deg(kaus_lb.y) < -6.0,
		"Kaus Australis sits beside l=0 deg at b~-10 deg (got l %.2f b %.2f)" % [rad_to_deg(kaus_lb.x), rad_to_deg(kaus_lb.y)])


static func _svs_uv_checks(check: Callable) -> void:
	check.call(SkyMath.galactic_lb_to_svs_uv(0.0, 0.0).is_equal_approx(Vector2(0.5, 0.5)), "SVS UV of the galactic centre is the map centre")
	check.call(SkyMath.galactic_lb_to_svs_uv(PI / 2.0, 0.0).is_equal_approx(Vector2(0.25, 0.5)), "SVS UV of l=+90 deg (Cygnus) is a quarter left of centre")
	check.call(SkyMath.galactic_lb_to_svs_uv(-PI / 2.0, 0.0).is_equal_approx(Vector2(0.75, 0.5)), "SVS UV of l=-90 deg (Vela) is a quarter right of centre")
	check.call(absf(SkyMath.galactic_lb_to_svs_uv(1.0, PI / 2.0).y) < 1e-9
			and absf(SkyMath.galactic_lb_to_svs_uv(1.0, -PI / 2.0).y - 1.0) < 1e-9,
		"SVS UV poles are v=0 (north, top) and v=1 (south, bottom)")
	check.call(absf(SkyMath.galactic_lb_to_svs_uv(TAU, 0.0).x - 0.5) < 1e-9
			and absf(SkyMath.galactic_lb_to_svs_uv(PI, 0.0).x) < 1e-9
			and absf(SkyMath.galactic_lb_to_svs_uv(-PI, 0.0).x) < 1e-9,
		"SVS UV wraps at the seam: l=360 equals l=0, l=+/-180 both land on u=0 (the mesh seam column duplicates it at u=1)")
	var in_range := true
	for l_deg in [0.0, 45.0, 179.0, 181.0, 270.0, 359.0]:
		for b_deg in [-90.0, -33.0, 0.0, 55.0, 90.0]:
			var uv := SkyMath.galactic_lb_to_svs_uv(deg_to_rad(l_deg), deg_to_rad(b_deg))
			in_range = in_range and uv.x >= 0.0 and uv.x <= 1.0 and uv.y >= 0.0 and uv.y <= 1.0
	check.call(in_range, "SVS UV stays inside [0, 1] over the sphere")


## Mean sRGB luminance (0..255) of a 5x5 block of the shipped texture at a
## galactic direction, sampled through the production UV mapping.
static func _sample_luminance(image: Image, l_deg: float, b_deg: float) -> float:
	var uv := SkyMath.galactic_lb_to_svs_uv(deg_to_rad(l_deg), deg_to_rad(b_deg))
	var w := image.get_width()
	var h := image.get_height()
	var cx := int(uv.x * float(w)) % w
	var cy := clampi(int(uv.y * float(h)), 0, h - 1)
	var total := 0.0
	var count := 0
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var px := image.get_pixel((cx + dx + w) % w, clampi(cy + dy, 0, h - 1))
			total += px.r * 0.2126 + px.g * 0.7152 + px.b * 0.0722
			count += 1
	return total / float(count) * 255.0


static func _asset_checks(check: Callable, catalog) -> void:
	var image := Image.load_from_file(MILKY_WAY_IMAGE)
	check.call(image != null and image.get_width() == 2048 and image.get_height() == 1024,
		"Shipped Milky Way texture loads at 2048x1024")
	if image == null:
		return
	# Band brightness ordering at the actual star directions: the
	# galactic centre (Sagittarius) outshines Cygnus (Deneb), which
	# outshines Cassiopeia (Schedar); the poles are black.
	var deneb_lb := SkyMath.j2000_to_galactic_lb(catalog.vectors[catalog.find_by_hr(7924)])
	var schedar_lb := SkyMath.j2000_to_galactic_lb(catalog.vectors[catalog.find_by_hr(168)])
	var at_centre := _sample_luminance(image, 0.0, 0.0)
	var at_deneb := _sample_luminance(image, rad_to_deg(deneb_lb.x), rad_to_deg(deneb_lb.y))
	var at_schedar := _sample_luminance(image, rad_to_deg(schedar_lb.x), rad_to_deg(schedar_lb.y))
	check.call(at_centre > at_deneb and at_deneb > at_schedar,
		"Texture band ordering centre > Deneb > Schedar (got %.1f > %.1f > %.1f)" % [at_centre, at_deneb, at_schedar])
	var at_ngp := _sample_luminance(image, 0.0, 89.0)
	var at_sgp := _sample_luminance(image, 0.0, -89.0)
	check.call(at_ngp < 2.0 and at_sgp < 2.0 and at_centre > 40.0 * maxf(maxf(at_ngp, at_sgp), 0.001),
		"Texture poles are ~0 against a bright centre (%.2f/%.2f vs %.1f)" % [at_ngp, at_sgp, at_centre])
	var row_top_black := true
	var row_bottom_black := true
	for x in range(0, image.get_width(), 37):
		var top := image.get_pixel(x, 0)
		var bottom := image.get_pixel(x, image.get_height() - 1)
		row_top_black = row_top_black and top.r + top.g + top.b < 0.02
		row_bottom_black = row_bottom_black and bottom.r + bottom.g + bottom.b < 0.02
	check.call(row_top_black and row_bottom_black, "Texture pole rows are exactly black (additive-safe)")
	# No mirror flip: l and 360-l sample genuinely different sky. Carina
	# (l=285) is far brighter than its mirror (l=75); the LMC (l=280.5,
	# b=-32.9) is a bright compact source whose mirror (79.5, -32.9) is
	# empty sky and whose latitude neighbours are dimmer.
	var carina := _sample_luminance(image, 285.0, 0.0)
	var carina_mirror := _sample_luminance(image, 75.0, 0.0)
	check.call(carina > carina_mirror + 20.0,
		"Carina (l=285) is not mirrored onto l=75 (got %.1f vs %.1f)" % [carina, carina_mirror])
	var lmc := _sample_luminance(image, 280.5, -32.9)
	var lmc_mirror := _sample_luminance(image, 79.5, -32.9)
	var lmc_offset := _sample_luminance(image, 280.5, -22.9)
	check.call(lmc > lmc_mirror + 50.0 and lmc > lmc_offset + 50.0,
		"LMC sits at l=280.5, b=-32.9, not mirrored (got %.1f vs mirror %.1f, offset %.1f)" % [lmc, lmc_mirror, lmc_offset])
	var at_l90 := _sample_luminance(image, 90.0, 0.0)
	var at_l270 := _sample_luminance(image, 270.0, 0.0)
	check.call(absf(at_l90 - at_l270) > 30.0,
		"l=+90 deg and l=-90 deg differ (no mirror symmetry, got %.1f vs %.1f)" % [at_l90, at_l270])
	# The manifest SHA-256 pins the shipped PNG byte for byte.
	var png_file := FileAccess.open(MILKY_WAY_IMAGE, FileAccess.READ)
	var png_bytes := png_file.get_buffer(png_file.get_length()) if png_file != null else PackedByteArray()
	if png_file != null:
		png_file.close()
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(png_bytes)
	var png_sha := ctx.finish().hex_encode()
	var manifest = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	check.call(manifest is Dictionary and str(manifest.get("output", {}).get("sha256", "")) == png_sha,
		"MILKY_WAY_MANIFEST.json SHA-256 matches the shipped PNG")


static func _corotation_checks(check: Callable, catalog) -> void:
	# Four seasons (the astronomy_checks reference instants) at three
	# latitudes: Deneb placed through the catalog route and through the
	# galactic route must coincide (the band shares the stars' exact
	# precession + sidereal rotation).
	var season_jds := [
		SkyMath.julian_date(2026, 4, 15, 22, 30, 0.0, 120),
		SkyMath.julian_date(2026, 7, 15, 22, 30, 0.0, 120),
		SkyMath.julian_date(2026, 10, 15, 22, 30, 0.0, 120),
		SkyMath.julian_date(2026, 1, 15, 22, 30, 0.0, 60),
	]
	var deneb_vec: Vector3 = catalog.vectors[catalog.find_by_hr(7924)]
	var deneb_lb := SkyMath.j2000_to_galactic_lb(deneb_vec)
	# Galactic-frame components of Deneb (the mesh object-space form the
	# galactic Basis rotates to the world; galactic_unit_vector would
	# already be the J2000 vector and double-apply the rotation).
	var deneb_gal := Vector3(cos(deneb_lb.y) * cos(deneb_lb.x), cos(deneb_lb.y) * sin(deneb_lb.x), sin(deneb_lb.y))
	var worst := 0.0
	for jd in season_jds:
		for lat in [49.0, 0.0, -33.9]:
			var via_stars: Vector3 = SkyMath.j2000_to_world_basis(jd, lat, 16.0, true) * deneb_vec
			var via_galactic: Vector3 = SkyMath.galactic_to_world_basis(jd, lat, 16.0, true) * deneb_gal
			worst = maxf(worst, rad_to_deg(via_stars.angle_to(via_galactic)))
	check.call(worst < 0.01, "Deneb co-rotates with the band across seasons/latitudes (worst %.6f deg)" % worst)
	# The composition itself: galactic_to_world == j2000_to_world * galactic.
	var jd_summer: float = season_jds[1]
	var composed := SkyMath.j2000_to_world_basis(jd_summer, 49.0, 16.0, true) * SkyMath.galactic_to_j2000_basis()
	var direct := SkyMath.galactic_to_world_basis(jd_summer, 49.0, 16.0, true)
	var probe := SkyMath.galactic_unit_vector(deg_to_rad(310.0), deg_to_rad(-20.0))
	check.call(rad_to_deg((direct * probe).angle_to(composed * probe)) < 1e-6,
		"galactic_to_world_basis is j2000_to_world_basis * galactic_to_j2000_basis")
	var no_prec := SkyMath.galactic_to_world_basis(jd_summer, 49.0, 16.0, false)
	var no_prec_ref := SkyMath.j2000_to_world_basis(jd_summer, 49.0, 16.0, false) * SkyMath.galactic_to_j2000_basis()
	check.call(rad_to_deg((no_prec * probe).angle_to(no_prec_ref * probe)) < 1e-6,
		"galactic_to_world_basis honours apply_precession=false like the stars")


static func _mesh_checks(check: Callable) -> void:
	var layer = MilkyWayLayer.new()
	var shader_mesh: ArrayMesh = layer.build_shader_mesh()
	check.call(shader_mesh.get_surface_count() == 1, "Shader band mesh is a single surface (one draw call)")
	var arrays: Array = shader_mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	check.call(verts.size() == 49 * 17 and indices.size() == 48 * 16 * 6,
		"Band mesh is 48x16 segments (%d verts, %d triangles)" % [verts.size(), indices.size() / 3])
	var max_du := 0.0
	var uv_outside := false
	for t in range(0, indices.size(), 3):
		var us := [uvs[indices[t]].x, uvs[indices[t + 1]].x, uvs[indices[t + 2]].x]
		max_du = maxf(max_du, maxf(absf(us[0] - us[1]), maxf(absf(us[1] - us[2]), absf(us[0] - us[2]))))
	for uv in uvs:
		uv_outside = uv_outside or uv.x < 0.0 or uv.x > 1.0 or uv.y < 0.0 or uv.y > 1.0
	check.call(max_du <= 0.25, "No band triangle crosses the UV seam (max |du| %.4f)" % max_du)
	check.call(not uv_outside, "All band UVs stay inside [0, 1]")
	# Band latitude extent and the duplicated seam column (same direction,
	# u = 1 and u = 0).
	var z_min := 1.0
	var z_max := -1.0
	for v in verts:
		z_min = minf(z_min, v.z)
		z_max = maxf(z_max, v.z)
	var sin55 := sin(deg_to_rad(55.0))
	check.call(absf(z_min + sin55) < 1e-6 and absf(z_max - sin55) < 1e-6,
		"Band spans exactly |b| <= 55 deg (LMC/SMC inside, poles skipped)")
	var seam_same_dir := verts[0].distance_to(verts[48]) < 1e-9
	check.call(seam_same_dir and absf(uvs[0].x - 1.0) < 1e-9 and absf(uvs[48].x) < 1e-9,
		"Seam columns duplicate the direction at u=1 and u=0")
	# Standard fallback geometry agrees with the shader mesh orientation
	# for the retained above-guard vertices (see the clipped probes below).
	var jd := SkyMath.julian_date(2026, 7, 15, 22, 30, 0.0, 120)
	var world_basis := SkyMath.galactic_to_world_basis(jd, 49.0, 16.0, true)
	var std_mesh: ArrayMesh = layer.build_standard_mesh(world_basis, 180.0, Vector3.UP, 0.0)
	var std_arrays: Array = std_mesh.surface_get_arrays(0)
	var std_verts: PackedVector3Array = std_arrays[Mesh.ARRAY_VERTEX]
	var std_colors: PackedColorArray = std_arrays[Mesh.ARRAY_COLOR]
	check.call(std_mesh.get_surface_count() == 1 and not std_verts.is_empty(), "Standard band is one clipped surface")
	# The standard mesh is the band geometrically clipped against
	# dir.y >= 0.015 (non-indexed triangle fans): original grid
	# directions above the guard must still appear verbatim.
	var orient_ok := true
	var orient_probes := 0
	for at in range(0, verts.size(), 53):
		var expected: Vector3 = world_basis * verts[at]
		if expected.y <= 0.16:
			continue
		orient_probes += 1
		var best_angle := 999.0
		for sv in std_verts:
			best_angle = minf(best_angle, rad_to_deg(sv.normalized().angle_to(expected.normalized())))
		if best_angle > 0.01:
			orient_ok = false
	check.call(orient_ok and orient_probes >= 3, "Standard band vertices match the shader orientation at the same instant (%d probes)" % orient_probes)
	# Horizon guard: EVERY emitted vertex sits at/above y = 0.015 * radius
	# (clipped-edge vertices exactly on the plane, black), so even the
	# maximal 0.30 deg between-rebuild rotation keeps all of them > 0.
	# The brightest baked vertex (glare 0) sits in the fully-clear zone.
	var guard_y := MilkyWayLayer.HORIZON_GUARD_Y * 180.0
	var min_y := 1e9
	var clipped_black_ok := true
	var best_f := -1.0
	var best_y := -2.0
	for i in std_verts.size():
		min_y = minf(min_y, std_verts[i].y)
		var dir := std_verts[i].normalized()
		if absf(std_verts[i].y - guard_y) < 0.01 and std_colors[i].r > 0.02:
			clipped_black_ok = false
		if std_colors[i].r > best_f:
			best_f = std_colors[i].r
			best_y = dir.y
	check.call(min_y >= guard_y - 0.01, "Standard band clips at the horizon guard (min y %.3f >= %.3f)" % [min_y, guard_y])
	check.call(clipped_black_ok, "Clipped-edge vertices on the guard plane are black")
	check.call(min_y > sin(deg_to_rad(0.30)) * 180.0, "Guarded vertices stay above y=0 even after a 0.30 deg rotation (min y %.2f)" % min_y)
	# Vertex colours are byte-rounded in the mesh arrays, so full clear is
	# 254/255-ish rather than exactly 1.
	check.call(best_f > 0.98 and best_y > 0.16,
		"Standard band reaches full brightness above the extinction zone (f=%.3f at y=%.3f)" % [best_f, best_y])
	# Baked moon attenuation (identity basis: mesh dirs are galactic-frame,
	# so the l=90 deg, b=0 vertex 428 has dir.y = 1): glare 1 toward it dims
	# exactly that vertex; the same build with glare 0 leaves it lit. The
	# clipped mesh is non-indexed, so the probe vertex is found by direction.
	var probe_dir: Vector3 = verts[428].normalized()
	var moon_mesh: ArrayMesh = layer.build_standard_mesh(Basis.IDENTITY, 180.0, Vector3.UP, 1.0)
	var moon_arrays: Array = moon_mesh.surface_get_arrays(0)
	var moon_verts: PackedVector3Array = moon_arrays[Mesh.ARRAY_VERTEX]
	var moon_colors: PackedColorArray = moon_arrays[Mesh.ARRAY_COLOR]
	var moon_best := 999.0
	var moon_probe_at := -1
	for i in moon_verts.size():
		var ang := rad_to_deg(moon_verts[i].normalized().angle_to(probe_dir))
		if ang < moon_best:
			moon_best = ang
			moon_probe_at = i
	var plain_mesh: ArrayMesh = layer.build_standard_mesh(Basis.IDENTITY, 180.0, Vector3.UP, 0.0)
	var plain_colors: PackedColorArray = plain_mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	check.call(moon_probe_at >= 0 and moon_best < 0.01 and moon_colors[moon_probe_at].r < 0.35 and plain_colors[moon_probe_at].r > 0.9,
		"Moon glare dims the band at the Moon (%.3f vs %.3f)" % [moon_colors[moon_probe_at].r if moon_probe_at >= 0 else -1.0, plain_colors[moon_probe_at].r if moon_probe_at >= 0 else -1.0])
	# Variant contrast in the standard renderer: baked as an exponent
	# on the extinction factor (A 0.92 lifts mid-tones above the neutral
	# build, C 1.12 deepens them below it; same emission order).
	var contrast_mesh_a: ArrayMesh = layer.build_standard_mesh(Basis.IDENTITY, 180.0, Vector3.UP, 0.0, 0.92)
	var contrast_mesh_c: ArrayMesh = layer.build_standard_mesh(Basis.IDENTITY, 180.0, Vector3.UP, 0.0, 1.12)
	var colors_a: PackedColorArray = contrast_mesh_a.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var colors_c: PackedColorArray = contrast_mesh_c.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var mid_at := -1
	var mid_dist := 999.0
	for i in plain_colors.size():
		var dist := absf(plain_colors[i].r - 0.5)
		if plain_colors[i].r > 0.2 and plain_colors[i].r < 0.8 and dist < mid_dist:
			mid_dist = dist
			mid_at = i
	check.call(mid_at >= 0 and colors_a[mid_at].r > plain_colors[mid_at].r and plain_colors[mid_at].r > colors_c[mid_at].r,
		"Standard variant contrast A lifts / C deepens mid-tones (A %.3f > neutral %.3f > C %.3f)" % [colors_a[mid_at].r if mid_at >= 0 else -1.0, plain_colors[mid_at].r if mid_at >= 0 else -1.0, colors_c[mid_at].r if mid_at >= 0 else -1.0])
	layer.free()


static func _layer_checks(check: Callable) -> void:
	# Renderer selection matrix (mirrors AstronomicalSky.pick_renderer).
	check.call(MilkyWayLayer.pick_renderer("off", true) == "off", "Layer renderer off always wins")
	check.call(MilkyWayLayer.pick_renderer("standard", false) == "standard", "Layer renderer standard always wins")
	check.call(MilkyWayLayer.pick_renderer("shader", true) == "shader", "Layer explicit shader is honoured when the shader loads")
	check.call(MilkyWayLayer.pick_renderer("shader", true, false) == "standard", "Layer missing shader falls back to standard")
	check.call(MilkyWayLayer.pick_renderer("auto", true) == "standard", "Layer auto on a shader-unsafe device picks standard")
	check.call(MilkyWayLayer.pick_renderer("auto", false) == "shader", "Layer auto on a safe device picks the shader")
	check.call(MilkyWayLayer.pick_renderer("nonsense", false, false) == "standard", "Layer unknown request follows the auto rule")
	# Shared attenuation formulas (mirrored by the shader).
	check.call(MilkyWayLayer.horizon_factor(Vector3(0, -0.05, 0)) == 0.0
			and MilkyWayLayer.horizon_factor(Vector3(0, 0.0, 0)) == 0.0
			and absf(MilkyWayLayer.horizon_factor(Vector3(0, 0.16, 0)) - 1.0) < 1e-6
			and absf(MilkyWayLayer.horizon_factor(Vector3(0, 0.5, 0)) - 1.0) < 1e-6,
		"Horizon factor is 0 at/below the horizon and 1 above the extinction zone")
	check.call(absf(MilkyWayLayer.moon_attenuation(Vector3.UP, Vector3.UP, 1.0) - 0.15) < 1e-9
			and absf(MilkyWayLayer.moon_attenuation(Vector3.RIGHT, Vector3.UP, 1.0) - 1.0) < 1e-9
			and absf(MilkyWayLayer.moon_attenuation(Vector3.UP, Vector3.UP, 0.0) - 1.0) < 1e-9,
		"Moon attenuation peaks at the Moon and vanishes at glare 0")
	check.call(float(MilkyWayLayer.VARIANTS["A"]["intensity"]) < float(MilkyWayLayer.VARIANTS["B"]["intensity"])
			and float(MilkyWayLayer.VARIANTS["B"]["intensity"]) < float(MilkyWayLayer.VARIANTS["C"]["intensity"]),
		"Variant intensities strictly increase A < B < C")
	# Band-width safeguard taper (review 2): full inside |b| <= 46 deg,
	# smoothstep to exactly 0 at 54 deg, so the 55 deg mesh edge can
	# never step; symmetric in latitude. Variants stay calm: A ~0.55x B,
	# C ~1.45x B with no burnt-white default core (B well below 1.0).
	check.call(absf(MilkyWayLayer.latitude_width_taper(0.0) - 1.0) < 1e-9
			and absf(MilkyWayLayer.latitude_width_taper(46.0) - 1.0) < 1e-9
			and absf(MilkyWayLayer.latitude_width_taper(50.0) - 0.5) < 1e-9
			and absf(MilkyWayLayer.latitude_width_taper(-50.0) - 0.5) < 1e-9
			and absf(MilkyWayLayer.latitude_width_taper(54.0)) < 1e-9
			and absf(MilkyWayLayer.latitude_width_taper(55.0)) < 1e-9,
		"Latitude width taper is 1 to 46 deg and exactly 0 at the 54-55 deg mesh edge")
	check.call(absf(float(MilkyWayLayer.VARIANTS["A"]["intensity"]) / float(MilkyWayLayer.VARIANTS["B"]["intensity"]) - 0.55) < 0.03
			and absf(float(MilkyWayLayer.VARIANTS["C"]["intensity"]) / float(MilkyWayLayer.VARIANTS["B"]["intensity"]) - 1.45) < 0.03
			and float(MilkyWayLayer.VARIANTS["B"]["intensity"]) < 0.75,
		"Variant ratios stay A ~0.55x B and C ~1.45x B with a calm default core")
	# Shader path lifecycle (off-tree: update_layer lazily builds nodes).
	var jd := SkyMath.julian_date(2026, 7, 15, 22, 30, 0.0, 120)
	var layer = MilkyWayLayer.new()
	layer.set_renderer_kind("shader")
	layer.update_layer(jd, 49.0, 16.0, 0.0, true)
	check.call(not layer.is_layer_visible(), "Shader layer hidden at visibility 0")
	layer.update_layer(jd, 49.0, 16.0, 0.002, true)
	check.call(not layer.is_layer_visible(), "Shader layer hidden at visibility 0.002 (epsilon)")
	layer.update_layer(jd, 49.0, 16.0, 1.0, true)
	check.call(layer.is_layer_visible() and layer.mesh_instance.mesh != null, "Shader layer visible at full night")
	check.call(layer.material.render_priority == -1, "Shader material renders behind the stars (priority -1)")
	check.call(layer.material.get_shader_parameter("mw_texture") != null, "Shader material carries the Milky Way texture")
	var writes_after_first: int = layer.uniform_writes
	layer.update_layer(jd, 49.0, 16.0, 1.0, true)
	check.call(layer.uniform_writes == writes_after_first, "Steady shader frames write no uniforms")
	layer.update_layer(jd, 50.0, 16.0, 1.0, true)
	check.call(layer.uniform_writes == writes_after_first, "Camera/place-only shader frames write no uniforms")
	# Variants ride on uniforms only, strictly increasing effective light.
	layer.select_variant("A")
	layer.update_layer(jd, 49.0, 16.0, 1.0, true)
	var int_a := float(layer.material.get_shader_parameter("intensity"))
	layer.select_variant("B")
	layer.update_layer(jd, 49.0, 16.0, 1.0, true)
	var int_b := float(layer.material.get_shader_parameter("intensity"))
	layer.select_variant("C")
	layer.update_layer(jd, 49.0, 16.0, 1.0, true)
	var int_c := float(layer.material.get_shader_parameter("intensity"))
	check.call(int_a < int_b and int_b < int_c
			and absf(int_b - float(MilkyWayLayer.VARIANTS["B"]["intensity"])) < 1e-9,
		"Shader variant intensities increase A < B < C (got %.2f/%.2f/%.2f)" % [int_a, int_b, int_c])
	var writes_before_moon: int = layer.uniform_writes
	layer.set_moon_context(Vector3(0.3, 0.8, 0.2).normalized(), 0.8)
	layer.update_layer(jd, 49.0, 16.0, 1.0, true)
	check.call(layer.uniform_writes > writes_before_moon
			and absf(float(layer.material.get_shader_parameter("moon_glare")) - 0.8) < 1e-9,
		"Moon context reaches the shader uniforms")
	layer.free()
	# Lazy texture: an off layer never loads the texture or the shader.
	var lazy = MilkyWayLayer.new()
	lazy.set_renderer_kind("off")
	lazy.update_layer(jd, 49.0, 16.0, 1.0, true)
	check.call(lazy._texture == null and lazy.material == null and lazy._shader == null, "Off Milky Way layer never loads the texture or the shader material")
	lazy.set_renderer_kind("standard")
	lazy.update_layer(jd, 49.0, 16.0, 1.0, true)
	check.call(lazy._texture != null and lazy.material == null and lazy._shader == null, "Standard Milky Way loads the texture lazily without the shader")
	lazy.free()
	# Standard path lifecycle: throttle, live variant via albedo, epsilon.
	var std = MilkyWayLayer.new()
	std.set_renderer_kind("standard")
	std.set_moon_context(Vector3.UP, 0.0)
	std.update_layer(jd, 49.0, 16.0, 0.0, true)
	check.call(not std.is_layer_visible(), "Standard layer hidden at visibility 0")
	std.update_layer(jd, 49.0, 16.0, 1.0, true)
	check.call(std.is_layer_visible() and std.standard_rebuilds >= 1,
		"Standard layer built and shows at full night (rebuilds %d)" % std.standard_rebuilds)
	check.call(std.standard_material.render_priority == -1
			and std.standard_material.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED
			and std.standard_material.blend_mode == BaseMaterial3D.BLEND_MODE_ADD
			and std.standard_material.depth_draw_mode == BaseMaterial3D.DEPTH_DRAW_DISABLED
			and std.standard_material.vertex_color_use_as_albedo
			and std.standard_material.albedo_texture != null
			and str(std.standard_material.albedo_texture.resource_path).ends_with("milky_way.png"),
		"Standard material is unshaded additive vertex-colour over the Milky Way texture at priority -1")
	for step in 60:
		std.update_layer(jd + float(step) * (1.0 / 60.0) / 86400.0, 49.0, 16.0, 1.0, false)
	check.call(std.standard_rebuilds <= 2,
		"Smooth flow rebuilds the standard band at most twice in 60 steps (got %d)" % std.standard_rebuilds)
	var rebuilds_before: int = std.standard_rebuilds
	std._std_last_rebuild_msec = -1000000
	std.update_layer(jd + 0.3 / 360.9856, 49.0, 16.0, 1.0, false)
	check.call(std.standard_rebuilds == rebuilds_before + 1,
		"Standard band rebuilds after a 0.25+ deg drift once the throttle opens")
	var albedo_lum := func() -> float:
		var c: Color = std.standard_material.albedo_color
		return c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
	std.select_variant("A")
	std.update_layer(jd, 49.0, 16.0, 1.0, true)
	var lum_a: float = albedo_lum.call()
	std.select_variant("B")
	std.update_layer(jd, 49.0, 16.0, 1.0, true)
	var lum_b: float = albedo_lum.call()
	std.select_variant("C")
	std.update_layer(jd, 49.0, 16.0, 1.0, true)
	var lum_c: float = albedo_lum.call()
	check.call(lum_a < lum_b and lum_b < lum_c,
		"Standard variant brightness increases A < B < C (got %.2f/%.2f/%.2f)" % [lum_a, lum_b, lum_c])
	std.set_renderer_kind("off")
	std.update_layer(jd, 49.0, 16.0, 1.0, true)
	check.call(not std.is_layer_visible(), "Layer off renderer never shows")
	std.free()
