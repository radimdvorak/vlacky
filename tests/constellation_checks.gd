extends RefCounted
## Etapa IV-A/B checks: the western constellation catalog (88 + Big
## Dipper, HIP resolution, anchor affine placement without mirroring),
## the constellation layer (zero overhead while off, one-draw lines,
## lazy artwork textures, fades, shader/standard agreement, day and
## classic gates) and the SkyState/GraphicsSettings wiring. Headless,
## offline, off-tree like tests/deep_sky_integration_checks.gd;
## preferences use a cache temp folder.

const SkyMath := preload("res://scripts/astronomy/sky_math.gd")
const SkyState := preload("res://scripts/astronomy/sky_state.gd")
const StarCatalog := preload("res://scripts/astronomy/star_catalog.gd")
const ConstellationCatalog := preload("res://scripts/astronomy/constellation_catalog.gd")
const ConstellationLayer := preload("res://scripts/view3d/constellation_layer.gd")
const GraphicsSettings := preload("res://scripts/view3d/graphics_settings.gd")
const AstronomicalSky := preload("res://scripts/view3d/astronomical_sky.gd")
const WorldState := preload("res://scripts/world_state.gd")
const WorldStore := preload("res://scripts/world_store.gd")

const LAT := 49.0
const LON := 16.0
## Independent HIP -> HR/HYG controls: [name, hip, hr, ra_hours, dec_deg]
## (values from hygdata_v41.csv, pinned by build_constellations.py).
const CONTROL_STARS := [
	["Regulus", 49669, 3982, 10.139532, 11.967207],
	["Betelgeuse", 27989, 2061, 5.919529, 7.407063],
	["Rigel", 24436, 1713, 5.242298, -8.20164],
	["Deneb", 102098, 7924, 20.690532, 45.280338],
	["Vega", 91262, 7001, 18.61564, 38.783692],
	["Altair", 97649, 7557, 19.846388, 8.868322],
	["Polaris", 11767, 424, 2.52975, 89.264109],
	["Sirius", 32349, 2491, 6.752481, -16.716116],
	["Aldebaran", 21421, 1457, 4.598677, 16.509301],
	["Dubhe", 54061, 4301, 11.062155, 61.751033],
]
## Leo high in the spring evening (2026-04-15 21:00 CEST).
const JD_LEO := 2461146.375
## Orion high in winter (2026-01-15 22:00 CET).
const JD_ORI := 2461056.375


static func run(check: Callable) -> void:
	var stars = StarCatalog.new()
	check.call(stars.load_catalog(), "Constellations: HYG catalog loads")
	var catalog = ConstellationCatalog.new()
	_catalog_checks(check, catalog, stars)
	_preference_checks(check)
	_layer_checks(check, stars)
	_integration_checks(check, stars)


## In-tree regression: the constellation layer must hang off the sky
## host top_level (never under the scaled star sphere), centred on the
## off-origin camera at single radius, and _exit_tree must clean it up.
static func run_in_tree(tree: SceneTree, check: Callable) -> void:
	var host := Node3D.new()
	tree.root.add_child(host)
	var cam := Camera3D.new()
	cam.far = 250.0
	host.add_child(cam)
	cam.global_position = Vector3(40, 18, -25)
	cam.current = true
	var sky = AstronomicalSky.new()
	sky.state = SkyState.new()
	sky.state.sky_renderer_request = "shader"
	sky.state.constellation_lines_mode = "all"
	sky.state.constellation_scope = "kids"
	sky.state.set_custom_datetime(2026, 4, 15, 21, 0, 0.0, 120)
	host.add_child(sky)
	sky.refresh(_source("night"), 0.0, true)
	check.call(sky.constellation_layer != null, "In-tree: enabled lines create the constellation layer on the night frame")
	if sky.constellation_layer != null:
		check.call(sky.constellation_layer.get_parent() == host and sky.constellation_layer.top_level,
			"In-tree: constellation layer parents to the sky host, top_level")
		check.call(sky.constellation_layer.global_position.distance_to(cam.global_position) < 0.01,
			"In-tree: constellation layer centres on the off-origin camera")
		var scale: float = sky.constellation_layer.global_transform.basis.get_scale().x
		check.call(absf(scale - 225.0 * 0.995) < 1.0,
			"In-tree: constellation layer scale is the radius once (got %.1f)" % scale)
		check.call(sky.constellation_layer.is_layer_visible(), "In-tree: kids lines draw on the spring night")
	host.remove_child(sky)
	sky.free()
	await tree.process_frame
	check.call(host.get_child_count() == 1, "In-tree: _exit_tree removes the constellation layer from the host")
	host.free()


static func _source(phase: String, weather := "clear") -> WorldState:
	var source = WorldState.new()
	source.set_day_phase(phase)
	source.weather = weather
	source.paused = true
	return source


static func _make_layer(kind: String, stars) -> ConstellationLayer:
	var layer = ConstellationLayer.new()
	layer.set_renderer_kind(kind)
	layer.set_sphere(Vector3.ZERO, 225.0)
	return layer


static func _free_layer(layer) -> void:
	layer.free()


static func _catalog_checks(check: Callable, catalog, stars) -> void:
	check.call(catalog.load_catalog(stars), "Constellation catalog loads (JSON + CST1 extras + HYG resolution)")
	check.call(catalog.entries.size() == 89, "Catalog holds 88 constellations + 1 asterism (got %d)" % catalog.entries.size())
	var ids := {}
	var constellations := 0
	var with_art := 0
	for entry in catalog.entries:
		var id := str(entry["id"])
		check.call(not ids.has(id), "Catalog id %s is unique" % id)
		ids[id] = true
		if str(entry["kind"]) == "constellation":
			constellations += 1
		if not (entry.get("art", {}) as Dictionary).is_empty():
			with_art += 1
	check.call(constellations == 88, "Exactly 88 constellations (got %d)" % constellations)
	check.call(with_art == 85, "85 constellations carry artwork (Pup/Ser/Vel have none in the source)")
	for missing_art in ["Pup", "Ser", "Vel"]:
		check.call((catalog.get_entry(missing_art).get("art", {}) as Dictionary).is_empty(),
			"%s has no artwork in the source and none in the catalog" % missing_art)
	check.call(catalog.unresolved.is_empty() and catalog.vectors_by_hip.size() == 711,
		"All 711 referenced HIP stars resolve (unresolved=%s, resolved=%d)" % [str(catalog.unresolved), catalog.vectors_by_hip.size()])
	# Every line/anchor star: hr>0 resolved through the runtime catalog,
	# hr==0 through the CST1 extras (exactly the three known stragglers).
	var extra_hips := {}
	var total_segments := 0
	for entry in catalog.entries:
		check.call(not (entry["vectors"] as PackedVector3Array).is_empty()
			and not (entry["lines"] as PackedInt32Array).is_empty(),
			"%s has stars and lines" % str(entry["id"]))
		total_segments += (entry["lines"] as PackedInt32Array).size() / 2
		for star in entry["stars"]:
			if int(star["hr"]) == 0:
				extra_hips[int(star["hip"])] = true
	check.call(total_segments == 681, "681 line segments in total (got %d)" % total_segments)
	check.call(extra_hips.keys() == [10826, 91589, 102805] or extra_hips.size() == 3 and extra_hips.has(10826) and extra_hips.has(91589) and extra_hips.has(102805),
		"Only HIP 10826/91589/102805 fall back to constellation_stars.bin (got %s)" % str(extra_hips.keys()))
	# Independent HIP -> HR controls against the model vectors.
	for control in CONTROL_STARS:
		var hip := int(control[1])
		var vec: Vector3 = catalog.vectors_by_hip.get(hip, Vector3.ZERO)
		var ra := float(control[3]) * PI / 12.0
		var dec := deg_to_rad(float(control[4]))
		var expected := Vector3(cos(dec) * cos(ra), cos(dec) * sin(ra), sin(dec))
		var found_hr := -1
		for entry in catalog.entries:
			for star in entry["stars"]:
				if int(star["hip"]) == hip:
					found_hr = int(star["hr"])
		check.call(found_hr == int(control[2]) and vec.length() > 0.0
			and rad_to_deg(vec.angle_to(expected)) < 0.02,
			"Control %s: HIP %d -> HR %d and direction matches HYG (hr=%d)" % [str(control[0]), hip, int(control[2]), found_hr])
	# Big Dipper asterism inside UMa.
	var dipper: Dictionary = catalog.get_entry("BDr")
	check.call(not dipper.is_empty() and str(dipper.get("kind", "")) == "asterism"
		and str(dipper.get("parent", "")) == "UMa" and str(dipper.get("name_cs", "")) == "Velký vůz"
		and (dipper["lines"] as PackedInt32Array).size() / 2 == 7,
		"Velký vůz is a 7-segment asterism inside Velká medvědice")
	# Kids subset.
	check.call(catalog.kids_ids.size() == 20, "Kids subset holds 20 constellations (got %d)" % catalog.kids_ids.size())
	var kids_ok := true
	for kid in catalog.kids_ids:
		if not catalog.has_entry(str(kid)):
			kids_ok = false
	check.call(kids_ok and not catalog.is_kid("Sco") and not catalog.is_kid("Vul"),
		"Kids subset ids all exist; Sco and Vul are the documented drops")
	check.call(catalog.filtered("kids").size() == 21, "Kids scope = 20 constellations + Big Dipper (got %d)" % catalog.filtered("kids").size())
	check.call(catalog.filtered("full").size() == 89, "Full scope = 88 + asterism")
	# Artwork placement: every frame usable, determinant positive (never
	# mirrored), anchors land on their stars.
	var dets_ok := true
	var anchors_ok := true
	var worst := 0.0
	for entry in catalog.entries:
		var art: Dictionary = entry.get("art", {})
		if art.is_empty():
			continue
		if not bool(art.get("frame_ok", false)) or float(art.get("det", 0.0)) <= 0.0:
			dets_ok = false
		var err: float = catalog.art_anchor_error_deg(entry)
		worst = maxf(worst, err)
		if err < 0.0 or err > 0.05:
			anchors_ok = false
	check.call(dets_ok, "All 85 artwork frames are usable with positive determinant (no mirroring)")
	check.call(anchors_ok, "Every anchor lands on its star within 0.05 deg (worst %.5f deg)" % worst)
	# Leo's head side: the Regulus anchor (alpha Leo, in the lion's head/
	# chest) sits on the right half of the image -- a mirrored placement
	# would put it on the left.
	var leo: Dictionary = catalog.get_entry("Leo")
	var leo_art: Dictionary = leo.get("art", {})
	var regulus_at := -1
	for i in (leo_art.get("anchors_stars", PackedInt32Array()) as PackedInt32Array).size():
		if int((leo_art["anchors_stars"] as PackedInt32Array)[i]) == 2:
			regulus_at = i
	check.call(regulus_at >= 0 and (leo_art["anchor_uv"] as PackedVector2Array)[regulus_at].x > 0.6,
		"Leo head anchor (Regulus) is on the image right (uv.x=%.2f)" % (
			(leo_art["anchor_uv"] as PackedVector2Array)[regulus_at].x if regulus_at >= 0 else -1.0))
	# Reference direction sanity: UMa's centroid is circumpolar-north.
	var uma: Dictionary = catalog.get_entry("UMa")
	var uma_ref: Vector3 = uma["ref_dir"]
	check.call(rad_to_deg(asin(clampf(uma_ref.z, -1.0, 1.0))) > 50.0,
		"UMa reference direction is far north (dec %.1f)" % rad_to_deg(asin(clampf(uma_ref.z, -1.0, 1.0))))


static func _preference_checks(check: Callable) -> void:
	var state = SkyState.new()
	check.call(state.constellation_lines_mode == "off" and state.constellation_art_mode == "off"
		and state.constellation_style == "B" and state.constellation_scope == "kids"
		and state.constellation_selected == "",
		"Constellation defaults: lines off, art off, style B, kids scope, no selection")
	# Dict round-trip for the persisted keys; selection stays runtime-only.
	state.constellation_lines_mode = "all"
	state.constellation_art_mode = "selected"
	state.constellation_style = "C"
	state.constellation_scope = "full"
	state.constellation_selected = "Leo"
	var copy = SkyState.new()
	copy.from_dict(state.to_dict())
	check.call(copy.constellation_lines_mode == "all" and copy.constellation_art_mode == "selected"
		and copy.constellation_style == "C" and copy.constellation_scope == "full"
		and copy.constellation_selected == "",
		"Constellation preferences round-trip; selection is not persisted")
	check.call(not state.to_dict().has("constellation_selected"), "Selection never enters the preference dict")
	copy.from_dict({"constellation_lines_mode": "bogus", "constellation_art_mode": "bogus",
		"constellation_style": "Z", "constellation_scope": "bogus"})
	check.call(copy.constellation_lines_mode == "all" and copy.constellation_art_mode == "selected"
		and copy.constellation_style == "C" and copy.constellation_scope == "full",
		"Invalid persisted constellation values are ignored")
	# CLI spellings.
	var cli = SkyState.new()
	cli.apply_cli_arguments(PackedStringArray([
		"--sky-constellation-lines=all", "--sky-constellation-art=selected",
		"--sky-constellation-style=a", "--sky-constellation-scope=full",
		"--sky-constellation-select=Leo"]))
	check.call(cli.constellation_lines_mode == "all" and cli.constellation_art_mode == "selected"
		and cli.constellation_style == "A" and cli.constellation_scope == "full"
		and cli.constellation_selected == "Leo", "CLI constellation overrides apply")
	cli.apply_cli_arguments(PackedStringArray(["--sky-constellation-select=none", "--sky-constellation-lines=bogus"]))
	check.call(cli.constellation_selected == "" and cli.constellation_lines_mode == "all",
		"CLI select=none clears; bogus mode values are ignored")
	# GraphicsSettings [sky] defaults + file round-trip.
	var defaults := GraphicsSettings.load_sky("user://__missing_constellation_prefs.cfg")
	check.call(defaults.get("constellation_lines_mode") == "off" and defaults.get("constellation_art_mode") == "off"
		and defaults.get("constellation_style") == "B" and defaults.get("constellation_scope") == "kids",
		"Missing preferences default the constellation modes off")
	var directory := OS.get_cache_dir().path_join("vlacky-constellation-checks")
	DirAccess.make_dir_recursive_absolute(directory)
	var path := directory.path_join("graphics.cfg")
	var prefs = SkyState.new()
	prefs.constellation_lines_mode = "selected"
	prefs.constellation_art_mode = "all"
	prefs.constellation_style = "A"
	prefs.constellation_scope = "full"
	check.call(GraphicsSettings.save_sky(path, prefs.to_dict()) == OK, "Constellation preferences save (temp dir)")
	var stored := GraphicsSettings.load_sky(path)
	check.call(stored.get("constellation_lines_mode") == "selected" and stored.get("constellation_art_mode") == "all"
		and stored.get("constellation_style") == "A" and stored.get("constellation_scope") == "full",
		"GraphicsSettings [sky] holds the constellation keys")
	DirAccess.remove_absolute(path)
	check.call(WorldStore.VERSION == 43, "WorldStore.VERSION stays 43 (device preferences only)")


static func _layer_checks(check: Callable, stars) -> void:
	# Zero overhead before the first enable: no node, no catalog load,
	# no texture -- also while enabled but with zero visibility (day).
	var layer = _make_layer("shader", stars)
	layer.set_lines_mode("all")
	layer.update_constellations(JD_LEO, LAT, LON, 0.0, 1.0, true, 0.0)
	check.call(layer.lines_instance == null and layer.catalog == null and layer._texture_cache.is_empty()
		and layer.get_child_count() == 0,
		"Day-gated update creates no node, loads no catalog and no texture")
	layer.set_lines_mode("off")
	layer.update_constellations(JD_LEO, LAT, LON, 1.0, 1.0, true, 0.0)
	check.call(layer.lines_instance == null and layer.catalog == null and layer.get_child_count() == 0,
		"Modes off: update creates nothing at all")
	_free_layer(layer)
	# Shader lines (full scope): one surface, endpoints on the stars,
	# steady frames rebuild and write nothing.
	layer = _make_layer("shader", stars)
	layer.set_lines_mode("all")
	layer.set_catalog_scope("full")
	layer.update_constellations(JD_LEO, LAT, LON, 1.0, 1.0, true, 0.0)
	check.call(layer.lines_instance != null and layer.is_layer_visible(), "Shader lines draw at night")
	var mesh: ArrayMesh = layer.lines_instance.mesh
	check.call(mesh != null and mesh.get_surface_count() == 1, "Shader lines mesh is a single surface (one draw call)")
	var verts: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var segments := 0
	for entry in layer.catalog.filtered("full"):
		segments += (entry["lines"] as PackedInt32Array).size() / 2
	check.call(verts.size() == segments * 4, "Shader lines carry one quad per segment (%d verts, %d segments)" % [verts.size(), segments])
	var basis := SkyMath.j2000_to_world_basis(JD_LEO, LAT, LON, true)
	var leo: Dictionary = layer.catalog.get_entry("Leo")
	var leo_vec: Vector3 = (leo["vectors"] as PackedVector3Array)[2]
	var expected_world := (basis * leo_vec).normalized()
	var layer_basis: Basis = layer.transform.basis.orthonormalized()
	var best_deg := 180.0
	for vpos in verts:
		best_deg = minf(best_deg, rad_to_deg((layer_basis * vpos.normalized()).angle_to(expected_world)))
	check.call(best_deg < 0.2, "A line endpoint sits on Regulus after the layer transform (closest %.4f deg; ribbon half-width)" % best_deg)
	var rebuilds0: int = layer.lines_rebuilds
	var writes0: int = layer.uniform_writes
	layer.update_constellations(JD_LEO, LAT, LON, 1.0, 1.0, false, 0.0)
	layer.update_constellations(JD_LEO + 60.0 / 86400.0, LAT, LON, 1.0, 1.0, false, 0.0)
	check.call(layer.lines_rebuilds == rebuilds0 and layer.uniform_writes == writes0,
		"Steady shader frames rebuild nothing and write no uniforms (sidereal turn rides the transform)")
	# Endpoints stay glued to the stars at other instants/places.
	for probe in [[JD_LEO + 3.0 / 24.0, 49.0], [JD_LEO, 0.0], [JD_LEO, 60.0]]:
		var p_basis := SkyMath.j2000_to_world_basis(float(probe[0]), float(probe[1]), LON, true)
		layer.update_constellations(float(probe[0]), float(probe[1]), LON, 1.0, 1.0, true, 0.0)
		var p_best := 180.0
		var p_expected := (p_basis * leo_vec).normalized()
		for vpos in verts:
			p_best = minf(p_best, rad_to_deg((layer.transform.basis.orthonormalized() * vpos.normalized()).angle_to(p_expected)))
		check.call(p_best < 0.2, "Endpoints track Regulus at JD%+.3f lat %.0f (closest %.4f deg)" % [float(probe[0]) - JD_LEO, float(probe[1]), p_best])
	# Selected lines only.
	layer.update_constellations(JD_LEO, LAT, LON, 1.0, 1.0, true, 0.0)
	layer.set_lines_mode("selected")
	layer.set_selected("leo")
	layer.update_constellations(JD_LEO, LAT, LON, 1.0, 1.0, true, 0.0)
	var sel_mesh: ArrayMesh = layer.lines_instance.mesh
	var sel_verts: PackedVector3Array = sel_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] if sel_mesh != null and sel_mesh.get_surface_count() > 0 else PackedVector3Array()
	check.call(layer.selected_id == "Leo" and sel_verts.size() == (leo["lines"] as PackedInt32Array).size() * 2,
		"Selected lines draw only Leo (case-insensitive select, %d verts)" % sel_verts.size())
	# Day gate hides without releasing the catalog.
	layer.update_constellations(JD_LEO, LAT, LON, 0.0, 1.0, true, 0.0)
	check.call(not layer.is_layer_visible() and layer.constellation_descriptors().is_empty(),
		"Zero visibility hides the layer and empties descriptors")
	_free_layer(layer)
	# Artwork: selected-only lazy texture, styles A/B/C, fade-in curve.
	layer = _make_layer("shader", stars)
	layer.set_art_mode("selected")
	layer.set_selected("Leo")
	layer.set_style("B")
	layer.update_constellations(JD_LEO, LAT, LON, 1.0, 1.0, false, 0.0)
	check.call(layer.visible_art_count() == 0 and layer._texture_cache.has("Leo"),
		"Selected art loads its texture lazily but starts faded out (fade-in pending)")
	layer.update_constellations(JD_LEO, LAT, LON, 1.0, 1.0, false, 0.4)
	check.call(layer.visible_art_count() == 1, "Selection fade reaches visibility after 0.4 s (fade %.2f)" % float(layer._fades.get("Leo", -1.0)))
	var leo_instance: MeshInstance3D = layer._art_pool[layer._art_active["Leo"]]
	var leo_mat := leo_instance.material_override as ShaderMaterial
	check.call(leo_mat != null and absf(float(leo_mat.get_shader_parameter("intensity")) - 0.62 * layer.SELECTED_BOOST) < 1e-6,
		"Selected artwork is boosted toward C on the B base style")
	layer.set_style("A")
	layer.update_constellations(JD_LEO, LAT, LON, 1.0, 1.0, true, 0.0)
	check.call(absf(float(leo_mat.get_shader_parameter("intensity")) - 0.38 * layer.SELECTED_BOOST) < 1e-6,
		"Style A lowers the selected artwork intensity")
	layer.set_style("C")
	layer.update_constellations(JD_LEO, LAT, LON, 1.0, 1.0, true, 0.0)
	check.call(absf(float(leo_mat.get_shader_parameter("intensity")) - 0.95 * layer.SELECTED_BOOST) < 1e-6,
		"Style C raises the selected artwork intensity")
	check.call(leo_instance.mesh != null and (leo_instance.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() == 81,
		"Artwork patch is an 8x8 subdivided grid (81 verts)")
	# Art "all" (kids) at the winter instant: only above-gate kids load.
	layer.set_art_mode("all")
	layer.set_catalog_scope("kids")
	layer.set_selected("")
	layer.update_constellations(JD_ORI, LAT, LON, 1.0, 1.0, true, 0.0)
	var shown: int = layer.visible_art_count()
	check.call(shown >= 3 and shown <= 20 and layer._texture_cache.size() == shown,
		"Art all (kids) shows only the above-gate kids and caches exactly their textures (%d)" % shown)
	# Switching art off releases instances and textures.
	layer.set_art_mode("off")
	layer.update_constellations(JD_ORI, LAT, LON, 1.0, 1.0, true, 0.0)
	check.call(layer.visible_art_count() == 0 and layer._texture_cache.is_empty(),
		"Art off releases every artwork instance and texture")
	_free_layer(layer)
	# Standard fallback: no shader is ever loaded, geometry is built in
	# world space above the horizon guard, steady frames rebuild nil.
	layer = _make_layer("standard", stars)
	check.call(layer.lines_material == null and layer._lines_shader == null and layer._art_shader == null,
		"Forced standard never creates or loads a shader")
	layer.set_lines_mode("all")
	layer.set_catalog_scope("full")
	layer.set_art_mode("selected")
	layer.set_selected("Leo")
	layer.update_constellations(JD_LEO, LAT, LON, 1.0, 1.0, true, 0.0)
	var std_mesh: ArrayMesh = layer.lines_instance.mesh
	check.call(std_mesh != null and std_mesh.get_surface_count() == 1 and layer.lines_instance.visible,
		"Standard lines draw as one merged mesh")
	var std_verts: PackedVector3Array = std_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var above := true
	var std_best := 180.0
	var std_basis := SkyMath.j2000_to_world_basis(JD_LEO, LAT, LON, true)
	var std_expected := (std_basis * leo_vec).normalized()
	for vpos in std_verts:
		if vpos.y <= 0.0:
			above = false
		std_best = minf(std_best, rad_to_deg(vpos.normalized().angle_to(std_expected)))
	check.call(above and std_best < 0.2,
		"Standard line endpoints sit on Regulus and every vertex stays above the horizon (closest %.4f deg)" % std_best)
	check.call(layer.visible_art_count() == 1, "Standard selected artwork draws")
	var std_rebuilds0: int = layer.lines_rebuilds
	layer.update_constellations(JD_LEO, LAT, LON, 1.0, 1.0, false, 0.0)
	check.call(layer.lines_rebuilds == std_rebuilds0, "Steady standard frames rebuild nothing")
	# Descriptors at the Leo instant (shader layer semantics shared).
	layer.set_renderer_kind("shader")
	layer.update_constellations(JD_LEO, LAT, LON, 1.0, 1.0, true, 0.0)
	var descriptors: Array = layer.constellation_descriptors()
	var leo_desc := {}
	for d in descriptors:
		if str((d as Dictionary).get("body_key", "")) == "Leo":
			leo_desc = d
	var desc_ok := not leo_desc.is_empty() and bool(leo_desc.get("visible", false)) and float(leo_desc.get("alt_deg", -90.0)) > 0.0
	if desc_ok:
		var ref_dir: Vector3 = layer.catalog.get_entry("Leo")["ref_dir"]
		var ref_world := (std_basis * ref_dir).normalized()
		desc_ok = rad_to_deg((leo_desc["dir"] as Vector3).angle_to(ref_world)) < 0.01 \
			and str(leo_desc.get("name_cs", "")) == "Lev" and float(leo_desc.get("radius_deg", 0.0)) > 5.0 \
			and str(leo_desc.get("epoch", "")) == "date"
	check.call(desc_ok, "Leo descriptor is uniform-shaped, above the horizon and on the reference direction")
	_free_layer(layer)


static func _make_sky(kind: String, catalog, state: SkyState) -> AstronomicalSky:
	var sky = AstronomicalSky.new()
	sky.catalog = catalog
	sky.state = state
	sky.mesh_instance = MeshInstance3D.new()
	sky.set_renderer_kind(kind)
	return sky


static func _free_sky(sky) -> void:
	if sky.mesh_instance != null:
		sky.mesh_instance.mesh = null
		sky.mesh_instance.free()
		sky.mesh_instance = null
	sky.free()


static func _integration_checks(check: Callable, stars) -> void:
	# Defaults off: the layer is never created (zero overhead), the
	# descriptors stay empty and classic/day add nothing.
	var state = SkyState.new()
	state.set_custom_datetime(2026, 4, 15, 21, 0, 0.0, 120)
	var sky = _make_sky("shader", stars, state)
	sky.refresh(_source("night"), 0.0, true)
	check.call(sky.constellation_layer == null, "Default night sky creates no constellation layer (zero overhead)")
	var any_constellation := false
	for obj in sky.visible_sky_objects(true):
		if str((obj as Dictionary).get("kind", "")) == "constellation":
			any_constellation = true
	check.call(not any_constellation, "No constellation descriptors while the layer does not exist")
	# Enable lines: layer appears on the night frame and draws.
	sky.set_constellation_lines_mode("all")
	sky.set_constellation_scope("kids")
	sky.refresh(_source("night"), 0.0, true)
	check.call(sky.constellation_layer != null and sky.constellation_layer.is_layer_visible(),
		"Enabled kids lines create and draw the layer at night")
	var integrated := false
	for obj in sky.visible_sky_objects():
		if str((obj as Dictionary).get("kind", "")) == "constellation":
			integrated = true
	check.call(integrated, "visible_sky_objects includes constellation descriptors when enabled")
	# Classic mode hides everything (and reports nothing).
	state.sky_mode = "classic"
	sky.refresh(_source("night"), 0.0, true)
	var classic_ok: bool = sky.constellation_layer != null and not sky.constellation_layer.is_layer_visible()
	for obj in sky.visible_sky_objects():
		if str((obj as Dictionary).get("kind", "")) == "constellation":
			classic_ok = false
	check.call(classic_ok, "Classic sky hides the constellation layer and its descriptors")
	state.sky_mode = "astronomical"
	# Day phase: hidden, textures released.
	sky.set_constellation_art_mode("selected")
	sky.set_constellation_selected("Leo")
	sky.refresh(_source("night"), 0.0, true)
	sky.refresh(_source("day"), 0.0, true)
	check.call(not sky.constellation_layer.is_layer_visible() and sky.constellation_layer._texture_cache.is_empty(),
		"Manual day hides the constellation layer and releases its textures")
	_free_sky(sky)
	# Forced standard in the integrated sky must not create the
	# layer's ShaderMaterials in _ready (deep-sky review pattern).
	var std_state = SkyState.new()
	std_state.sky_renderer_request = "standard"
	std_state.constellation_lines_mode = "all"
	std_state.set_custom_datetime(2026, 4, 15, 21, 0, 0.0, 120)
	var std_sky = _make_sky("standard", stars, std_state)
	std_sky.refresh(_source("night"), 0.0, true)
	check.call(std_sky.constellation_layer != null and std_sky.constellation_layer.lines_material == null
		and std_sky.constellation_layer.is_layer_visible(),
		"Integrated forced standard creates no constellation ShaderMaterial and still draws")
	_free_sky(std_sky)
