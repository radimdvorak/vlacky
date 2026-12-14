extends Node
## Interactive telescope (Etapa IV-E2), a sub-mode of the Sky
## Explorer observation mode. One big eyepiece circle; no optical
## jargon anywhere for the child.
##
## Two clearly separated views:
## - Real view (default): true field 3.0..0.4 degrees across the
##   eyepiece, everything at true positions and sizes -- the Moon
##   (2K texture swapped in lazily), the five bright planets as
##   true-size textured discs with real phase/axis (PlanetDisc),
##   Jupiter's Galilean moons as points at true offsets
##   (JupiterMoons), stars to mag 8 (lazy cone rebuilds). Stars
##   keep constant pixel size at any magnification.
## - Detail (planets only, stylized): pinch past the real-view
##   limit or tap a planet in the eyepiece and the planet fills
##   much of the eyepiece with its texture, phase, bands/rings
##   and (for Jupiter) its moons at the same scale. Deliberately
##   NOT true optics: a warm amber frame plus a magnifier glyph
##   mark it, and the orientation still follows the sky (the
##   projected celestial north / parallactic angle).
##
## The Sun is never drawn here: aim within SUN_BLOCK_DEG of it
## (above the horizon) and the eyepiece iris closes on a big simple
## sun symbol; with voice on, the safety sentence plays once.
##
## Lazy everything: no nodes, textures or catalogs exist before
## the first open; closing releases the big textures. The shader
## path uses telescope_planet/ring shaders; the standard fallback
## draws textured spheres (no soft terminator -- documented in
## work/astronomical-sky-iv-telescope.md).

const AstronomicalSky := preload("res://scripts/view3d/astronomical_sky.gd")
const SkyPicker := preload("res://scripts/astronomy/sky_picker.gd")
const JupiterMoons := preload("res://scripts/astronomy/jupiter_moons.gd")
const PlanetDisc := preload("res://scripts/astronomy/planet_disc.gd")
const Planets := preload("res://scripts/astronomy/planets.gd")
const SunMoon := preload("res://scripts/astronomy/sun_moon.gd")
const SkyMath := preload("res://scripts/astronomy/sky_math.gd")
const StarCatalog := preload("res://scripts/astronomy/star_catalog.gd")
const PlanetShader := preload("res://scripts/view3d/telescope_planet.gdshader")
const RingShader := preload("res://scripts/view3d/telescope_ring.gdshader")

## True field across the eyepiece diameter, degrees.
const FIELD_MIN_DEG := 0.4
const FIELD_MAX_DEG := 3.0
const FIELD_DEFAULT_DEG := 1.5
## Sun block: aim within this many degrees of the Sun (above the
## horizon) closes the iris instead of showing the disc.
const SUN_BLOCK_DEG := 8.0
## Fixed sky radius for the telescope's world-placed discs (inside
## the explorer far plane, ahead of the constellation sphere).
const DISC_RADIUS := 170.0
const DETAIL_DIST := 3.0
const DISC_BODIES := ["mercury", "venus", "mars", "jupiter", "saturn"]
const TEXTURE_PATHS := {
	"mercury": "res://data/astronomy/telescope/mercury.png",
	"venus": "res://data/astronomy/telescope/venus.png",
	"mars": "res://data/astronomy/telescope/mars.png",
	"jupiter": "res://data/astronomy/telescope/jupiter.png",
	"saturn": "res://data/astronomy/telescope/saturn.png",
}
const RING_TEXTURE_PATH := "res://data/astronomy/telescope/saturn_ring.png"
## Saturn ring radii in equatorial radii (IV-E1 record section 7.1:
## strip u=0 at the C-ring inner edge 1.239, u=1 at 136775 km).
const RING_INNER_RATIO := 1.239
const RING_OUTER_RATIO := 2.2693
const FAINT_MAG_LIMIT := 8.0
const REFRESH_MSEC := 200
const CONE_REBUILD_AIM_DEG := 0.4

var active := false
## Eyepiece drawing variant: "A" thin light ring + soft vignette
## (default), "B" metal frame, "C" star crosshair axis.
var eyepiece_variant := "A"
var field_deg := FIELD_DEFAULT_DEG
var detail_active := false
var detail_body := ""
## Detail disc diameter as a fraction of the eyepiece diameter.
var detail_frac := 0.55
## Picked descriptor id followed live ("" = free aim at centre).
var target_id := ""
## Measured wall time of the first (cold) open, ms; -1 until then.
var first_open_msec := -1

var _explorer: Node
var _prev_fov_deg := 60.0
var _prev_moon_multiplier := 1.0
var _built := false
var _built_kind := ""
var _discs: Dictionary = {}  # body -> MeshInstance3D (real view)
var _disc_mats: Dictionary = {}
var _ring_far: MeshInstance3D
var _ring_near: MeshInstance3D
var _moon_dots: Array = []  # Galilean moons, real view
var _detail_root: Node3D
var _detail_disc: MeshInstance3D
var _detail_ring_far: MeshInstance3D
var _detail_ring_near: MeshInstance3D
var _detail_moons: Array = []
var _faint_instance: MeshInstance3D
var _faint_catalog = null
var _faint_descriptors: Array = []
var _faint_built_aim := Vector3.ZERO
var _faint_built_vfov := 0.0
var _faint_built_eye := Vector3.ZERO
var _refresh_msec := 0
var _sun_blocked := false
var _sun_blocked_prev := false
## Ring placement flags for the current refresh: rings are only
## shown when actually placed this tick (an unplaced instance at
## the origin would fill the eyepiece).
var _rings_placed := false
var _detail_rings_placed := false
var _touches: Dictionary = {}
var _press_at_back := false
var _tap_start := Vector2.ZERO
var _tap_possible := false
var _pinch_span := 0.0
var _last_drag_msec := 0
var _dragging := false


func _init(explorer: Node) -> void:
	_explorer = explorer


func snapshot() -> Dictionary:
	return {
		"active": active,
		"built": _built,
		"field_deg": field_deg,
		"detail": detail_active,
		"detail_body": detail_body,
		"target_id": target_id,
		"sun_blocked": _sun_blocked,
		"faint_stars": _faint_descriptors.size(),
		"first_open_msec": first_open_msec,
	}


func _sky():
	return _explorer._vm.view.astronomical_sky if _explorer != null and _explorer._vm != null and _explorer._vm.view != null else null


func _state():
	var sky = _sky()
	return sky.state if sky != null else null


## Eyepiece circle in logical overlay pixels: centred, diameter
## 80% of the smaller screen side -- but never so large that the
## camera FOV for the current true field would drop below the
## engine's 1 degree floor: at the deepest zoom the porthole
## shrinks (a natural telescope feel) so 0.4 degrees stays exact.
func eyepiece_geometry() -> Dictionary:
	var size: Vector2 = _explorer._size
	var diameter := minf(size.x, size.y) * 0.8
	if active:
		var needed := maxf(1.0, size.y) * tan(deg_to_rad(field_deg * 0.5)) / tan(deg_to_rad(0.5))
		diameter = minf(diameter, needed)
	return {"center": size * 0.5, "radius": diameter * 0.5, "diameter": diameter}


## Vertical camera FOV that makes the eyepiece diameter span
## exactly field_deg on screen.
func vfov_for_field(field: float) -> float:
	var geo := eyepiece_geometry()
	var diameter: float = geo.get("diameter", 1.0)
	var ratio := maxf(1.0, _explorer._size.y) / maxf(1.0, diameter)
	return clampf(rad_to_deg(2.0 * atan(tan(deg_to_rad(field * 0.5)) * ratio)), 1.0, 170.0)


## True field (degrees across the eyepiece) for a camera vfov.
func field_for_vfov(vfov: float) -> float:
	var geo := eyepiece_geometry()
	var diameter: float = geo.get("diameter", 1.0)
	var ratio := maxf(1.0, diameter) / maxf(1.0, _explorer._size.y)
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(vfov * 0.5)) * ratio))


## Opens the telescope on the explorer's current aim. With a live
## selection the telescope locks onto it and follows it; without,
## it aims at the view centre. The first open builds everything
## (measured into first_open_msec): catalogs, textures, nodes.
func open() -> bool:
	if active or _explorer == null or not _explorer.active:
		return false
	var started := Time.get_ticks_msec()
	if not _built:
		_ensure_built()
		first_open_msec = Time.get_ticks_msec() - started
	else:
		_restore_textures()
	_prev_fov_deg = _explorer.fov_deg
	detail_active = false
	detail_body = ""
	field_deg = clampf(field_deg, FIELD_MIN_DEG, FIELD_MAX_DEG)
	target_id = str(_explorer.selected.get("id", ""))
	_sun_blocked_prev = false
	_sun_blocked = false
	active = true
	_touches.clear()
	_dragging = false
	var sky = _sky()
	if sky != null:
		sky.sun_suppressed = true
		sky.planets_suppressed = true
		sky.constellation_art_suppressed = true
		sky.constellation_lines_suppressed = true
		sky.milkyway_suppressed = true
		sky.set_moon_telescope_texture(true)
		# Real view = true angular sizes: cancel the storybook
		# Moon style scale (up to 4.375x) for the duration.
		_prev_moon_multiplier = sky.moon_size_multiplier
		var moon_style := str(sky.state.moon_style) if sky.state != null else "C"
		sky.moon_size_multiplier = _prev_moon_multiplier / AstronomicalSky.moon_style_scale(moon_style)
		sky.set_star_pixel_size(true, float(_explorer._vm.viewport.size.y), vfov_for_field(field_deg))
	_refresh(true)
	_explorer._overlay.queue_redraw()
	return true


## Leaves the telescope back into observing, same aim direction;
## the explorer's pre-telescope FOV comes back. Big textures are
## released (nodes stay, hidden and material-less).
func close() -> void:
	if not active:
		return
	active = false
	detail_active = false
	detail_body = ""
	_touches.clear()
	_dragging = false
	_explorer.fov_deg = _prev_fov_deg
	var sky = _sky()
	if sky != null:
		sky.sun_suppressed = false
		sky.planets_suppressed = false
		sky.constellation_art_suppressed = false
		sky.constellation_lines_suppressed = false
		sky.milkyway_suppressed = false
		sky.set_moon_telescope_texture(false)
		sky.moon_size_multiplier = _prev_moon_multiplier
		sky.set_star_pixel_size(false, float(_explorer._vm.viewport.size.y), _prev_fov_deg)
	_release_textures()
	_set_shown(false)
	_explorer._overlay.queue_redraw()


func _set_shown(shown: bool) -> void:
	# Placement (_place_real_discs/_place_detail/_place_moons) owns
	# the per-instance visible flags; this only ANDs the mode gates
	# on top, so an unplaced instance (identity transform at the
	# origin) can never be re-shown by a later refresh tick.
	var real_on := shown and not detail_active
	var detail_on := shown and detail_active
	for body in _discs:
		var disc := _discs[body] as MeshInstance3D
		disc.visible = disc.visible and real_on
	if _ring_far != null:
		_ring_far.visible = _ring_far.visible and real_on and _rings_placed
		_ring_near.visible = _ring_near.visible and real_on and _rings_placed
	for dot in _moon_dots:
		var moon_dot := dot as MeshInstance3D
		moon_dot.visible = moon_dot.visible and real_on
	if _faint_instance != null:
		_faint_instance.visible = _faint_instance.visible and real_on
	if _detail_root != null:
		_detail_root.visible = detail_on and _detail_root.visible
	if _detail_ring_far != null:
		_detail_ring_far.visible = _detail_ring_far.visible and detail_on and detail_body == "saturn" and _detail_rings_placed
		_detail_ring_near.visible = _detail_ring_near.visible and detail_on and detail_body == "saturn" and _detail_rings_placed


func _release_textures() -> void:
	for body in _disc_mats:
		var mat: Material = _disc_mats[body]
		if mat is ShaderMaterial:
			(mat as ShaderMaterial).set_shader_parameter("albedo_texture", null)
			(mat as ShaderMaterial).set_shader_parameter("alpha_scale", 0.0)
		elif mat is StandardMaterial3D:
			(mat as StandardMaterial3D).albedo_texture = null
	for inst in [_ring_far, _ring_near, _detail_ring_far, _detail_ring_near]:
		if inst != null and inst.material_override is ShaderMaterial:
			(inst.material_override as ShaderMaterial).set_shader_parameter("ring_texture", null)
			(inst.material_override as ShaderMaterial).set_shader_parameter("alpha_scale", 0.0)
		elif inst != null and inst.material_override is StandardMaterial3D:
			(inst.material_override as StandardMaterial3D).albedo_texture = null
	# Detail disc/moons share the disc materials; their textures go
	# with _disc_mats above. The faint-star mesh holds vertex
	# colours only (no textures to release).


## Reloads the released planet/ring textures (every open after the
## first): materials are reused, only the texture refs come back.
func _restore_textures() -> void:
	for body in _disc_mats:
		var mat: Material = _disc_mats[body]
		var tex := ResourceLoader.load(TEXTURE_PATHS[body], "Texture2D", ResourceLoader.CACHE_MODE_IGNORE) as Texture2D
		if mat is ShaderMaterial:
			(mat as ShaderMaterial).set_shader_parameter("albedo_texture", tex)
			(mat as ShaderMaterial).set_shader_parameter("alpha_scale", 1.0)
		elif mat is StandardMaterial3D:
			(mat as StandardMaterial3D).albedo_texture = tex
	for inst in [_ring_far, _ring_near, _detail_ring_far, _detail_ring_near]:
		if inst == null:
			continue
		var tex2 := ResourceLoader.load(RING_TEXTURE_PATH, "Texture2D", ResourceLoader.CACHE_MODE_IGNORE) as Texture2D
		if inst.material_override is ShaderMaterial:
			(inst.material_override as ShaderMaterial).set_shader_parameter("ring_texture", tex2)
			(inst.material_override as ShaderMaterial).set_shader_parameter("alpha_scale", 1.0)
		elif inst.material_override is StandardMaterial3D:
			(inst.material_override as StandardMaterial3D).albedo_texture = tex2


## Lazy one-time build: disc/moon/ring nodes and materials, the
## detail rig on the camera, the faint catalog. Nothing here runs
## before the first open.
func _ensure_built() -> void:
	var sky = _sky()
	_built_kind = str(sky.renderer_kind) if sky != null else "shader"
	var quad := _unit_quad_mesh()
	var dot_tex := _dot_texture()
	# Real-view planet discs (true angular size, textured).
	for body in DISC_BODIES:
		var inst := MeshInstance3D.new()
		inst.mesh = quad
		inst.top_level = true
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := _planet_material(body, 1, true)
		inst.material_override = mat
		_disc_mats[body] = mat
		inst.visible = false
		add_child(inst)
		_discs[body] = inst
	# Saturn rings: far half (priority 0) and near half (priority 2)
	# around the priority-1 disc, so depth-less layering reads right.
	_ring_far = _make_ring_instance(true, 0)
	_ring_near = _make_ring_instance(false, 2)
	# Galilean moon points (real view).
	for i in 4:
		var moon_inst := MeshInstance3D.new()
		moon_inst.mesh = quad
		moon_inst.top_level = true
		moon_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		moon_inst.material_override = _dot_material(dot_tex, 1)
		moon_inst.visible = false
		add_child(moon_inst)
		_moon_dots.append(moon_inst)
	# Faint stars to mag 8 (one merged mesh, rebuilt on aim moves).
	_faint_instance = MeshInstance3D.new()
	_faint_instance.top_level = true
	_faint_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_faint_instance.material_override = _faint_star_material(dot_tex)
	_faint_instance.visible = false
	add_child(_faint_instance)
	if _faint_catalog == null:
		_faint_catalog = StarCatalog.new()
		_faint_catalog.load_catalog(StarCatalog.FAINT_PATH)
	# Detail rig: a camera-fixed disc at DETAIL_DIST, rolled each
	# frame so its north agrees with the sky (parallactic angle).
	_detail_root = Node3D.new()
	_detail_root.visible = false
	var camera: Camera3D = _explorer._vm.view.camera
	camera.add_child(_detail_root)
	_detail_disc = MeshInstance3D.new()
	_detail_disc.mesh = quad
	_detail_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_detail_disc.position = Vector3(0, 0, -DETAIL_DIST)
	_detail_root.add_child(_detail_disc)
	# Detail rings hang directly on the camera (not under the
	# rolled/squashed disc root, which would distort their plane).
	_detail_ring_far = _make_ring_instance(true, 0)
	_detail_ring_far.top_level = false
	_detail_ring_far.reparent(camera)
	_detail_ring_near = _make_ring_instance(false, 2)
	_detail_ring_near.top_level = false
	_detail_ring_near.reparent(camera)
	for i in 4:
		var dm := MeshInstance3D.new()
		dm.mesh = quad
		dm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dm.material_override = _dot_material(dot_tex, 3)
		dm.visible = false
		_detail_root.add_child(dm)
		_detail_moons.append(dm)
	_built = true


## Unit quad in the XY plane, corners (+-1, +-1), UV matching a
## texture seen from +Z (the camera side).
func _unit_quad_mesh() -> ArrayMesh:
	var verts := PackedVector3Array([
		Vector3(-1, 1, 0), Vector3(1, 1, 0), Vector3(1, -1, 0), Vector3(-1, -1, 0)])
	var uvs := PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	var normals := PackedVector3Array([
		Vector3(0, 0, 1), Vector3(0, 0, 1), Vector3(0, 0, 1), Vector3(0, 0, 1)])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Half annulus (angles 0..PI for the far half in ring-local XY
## where +Y is the in-plane north; PI..2PI for the near half),
## radii RING_INNER_RATIO..RING_OUTER_RATIO, UV.x radial fraction.
func _ring_half_mesh(far_half: bool) -> ArrayMesh:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	var steps := 48
	var a0 := 0.0 if far_half else PI
	for i in steps + 1:
		var a := a0 + PI * float(i) / float(steps)
		var dir := Vector2(cos(a), sin(a))
		verts.append(Vector3(dir.x * RING_INNER_RATIO, dir.y * RING_INNER_RATIO, 0))
		uvs.append(Vector2(0.0, 0.5))
		norms.append(Vector3(0, 0, 1))
		verts.append(Vector3(dir.x * RING_OUTER_RATIO, dir.y * RING_OUTER_RATIO, 0))
		uvs.append(Vector2(1.0, 0.5))
		norms.append(Vector3(0, 0, 1))
		if i < steps:
			var b := i * 2
			idx.append_array(PackedInt32Array([b, b + 1, b + 2, b + 1, b + 3, b + 2]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _make_ring_instance(far_half: bool, priority: int) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	inst.mesh = _ring_half_mesh(far_half)
	inst.top_level = true
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat: Material
	if _built_kind == "shader":
		var sm := ShaderMaterial.new()
		sm.shader = RingShader
		sm.render_priority = priority
		sm.set_shader_parameter("ring_texture", ResourceLoader.load(RING_TEXTURE_PATH, "Texture2D", ResourceLoader.CACHE_MODE_IGNORE))
		mat = sm
	else:
		var std := StandardMaterial3D.new()
		std.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		std.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		std.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		std.cull_mode = BaseMaterial3D.CULL_DISABLED
		std.render_priority = priority
		std.albedo_texture = ResourceLoader.load(RING_TEXTURE_PATH, "Texture2D", ResourceLoader.CACHE_MODE_IGNORE)
		mat = std
	inst.material_override = mat
	inst.visible = false
	add_child(inst)
	return inst


func _planet_material(body: String, priority: int, load_texture: bool) -> Material:
	var tex: Texture2D = null
	if load_texture:
		tex = ResourceLoader.load(TEXTURE_PATHS[body], "Texture2D", ResourceLoader.CACHE_MODE_IGNORE) as Texture2D
	if _built_kind == "shader":
		var sm := ShaderMaterial.new()
		sm.shader = PlanetShader
		sm.render_priority = priority
		if tex != null:
			sm.set_shader_parameter("albedo_texture", tex)
		return sm
	var std := StandardMaterial3D.new()
	std.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	std.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	std.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	std.cull_mode = BaseMaterial3D.CULL_DISABLED
	std.render_priority = priority
	if tex != null:
		std.albedo_texture = tex
	return std


## Soft radial dot (moon points, both renderer kinds).
func _dot_texture() -> Texture2D:
	var size := 32
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center := Vector2(size * 0.5, size * 0.5)
	for y in size:
		for x in size:
			var d := center.distance_to(Vector2(x + 0.5, y + 0.5)) / (size * 0.5)
			var a := clampf(1.0 - smoothstep(0.55, 1.0, d), 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


func _dot_material(tex: Texture2D, priority: int) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_texture = tex
	mat.vertex_color_use_as_albedo = true
	mat.render_priority = priority
	return mat


func _faint_star_material(dot_tex: Texture2D) -> StandardMaterial3D:
	# Same soft radial dot as the moon points: without the texture
	# the merged quads render as hard squares.
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_texture = dot_tex
	mat.vertex_color_use_as_albedo = true
	mat.render_priority = 0
	return mat


## (snapshot() lives above open().)


## --- Per-frame driving (called from SkyExplorer.update_camera) ---

## Tracking + zoom mapping for this frame: a followed target keeps
## the aim on it (live by id), stopping at the horizon; the camera
## FOV follows the eyepiece field. Returns void; the explorer then
## applies its usual camera pose from az/el/fov.
func prepare_aim(delta: float) -> void:
	if not active:
		return
	if detail_active:
		target_id = "planet:" + detail_body
		_track_target(delta)
	elif not target_id.is_empty():
		_track_target(delta)
	_explorer.fov_deg = vfov_for_field(field_deg)
	var sky0 = _sky()
	if sky0 != null:
		sky0.set_star_pixel_size(true, float(_explorer._vm.viewport.size.y), _explorer.fov_deg)
	var now := Time.get_ticks_msec()
	if now - _refresh_msec >= REFRESH_MSEC:
		_refresh(false)


## Aims az/el at the followed object's fresh direction (by id,
## faint stars included). Below the horizon the aim stops AT the
## horizon (el = 0, azimuth still tracked) so the landscape shows
## and nothing errors; the target is kept.
func _track_target(delta: float) -> void:
	var descriptor := _descriptor_by_id(target_id)
	if descriptor.is_empty():
		# The followed object set (or vanished): the aim settles
		# onto the horizon and stops there -- landscape in view,
		# no error, telescope stays usable.
		_explorer.el_deg = move_toward(_explorer.el_deg, 0.0, 10.0 * maxf(delta, 0.0))
		return
	var dir_value = descriptor.get("dir", Vector3.ZERO)
	if not dir_value is Vector3:
		return
	var dir: Vector3 = (dir_value as Vector3).normalized()
	_explorer.az_deg = fposmod(rad_to_deg(atan2(dir.x, -dir.z)), 360.0)
	_explorer.el_deg = clampf(rad_to_deg(asin(clampf(dir.y, -1.0, 1.0))), 0.0, 90.0)


## Fresh descriptor for an id: the explorer's live selection when
## it matches, else a faint-star descriptor, else a sky_objects
## rescan (throttled by the caller's refresh cadence in practice).
func _descriptor_by_id(id: String) -> Dictionary:
	if str(_explorer.selected.get("id", "")) == id and not id.is_empty():
		_explorer.refresh_selection_dir()
		return _explorer.selected
	for entry in _faint_descriptors:
		var found: Dictionary = entry
		if str(found.get("id", "")) == id:
			# Recompute the world direction at the current instant
			# from the stored J2000 vector (the cone rebuild's dir
			# would go stale as time flows).
			var sky2 = _sky()
			var state2 = _state()
			if sky2 != null and state2 != null and found.get("j2000_dir") is Vector3:
				var b := SkyMath.j2000_to_world_basis(sky2.telescope_jd(), float(state2.latitude_deg), float(state2.longitude_deg), true)
				var fresh := found.duplicate()
				fresh["dir"] = (b * (found["j2000_dir"] as Vector3)).normalized()
				return fresh
			return found
	var sky = _sky()
	if sky == null:
		return {}
	for entry in sky.visible_sky_objects(true, SkyPicker.DEFAULT_STAR_MAG_LIMIT):
		var found2: Dictionary = entry
		if str(found2.get("id", "")) == id:
			return found2
	return {}


## Ephemeris refresh tick (~5 Hz): planet discs at true angular
## size, Galilean moons, faint-star cone, detail rig, sun block.
func _refresh(force: bool) -> void:
	_refresh_msec = Time.get_ticks_msec()
	_rings_placed = false
	_detail_rings_placed = false
	var sky = _sky()
	var state = _state()
	if sky == null or state == null:
		return
	var jd: float = sky.telescope_jd()
	if not is_finite(jd):
		return
	var lat := float(state.latitude_deg)
	var lon := float(state.longitude_deg)
	var basis := SkyMath.j2000_to_world_basis(jd, lat, lon, true)
	# Placement uses the basis the explorer is about to apply this
	# frame (az/el), not last frame's camera pose -- detail rings
	# and rolls stay exact while tracking.
	var cam_basis: Basis = _explorer.basis_of(_explorer.az_deg, _explorer.el_deg)
	var eye: Vector3 = _explorer._eye
	var sun_dir: Vector3 = sky.sun_dir
	# Sun block: aim centre within SUN_BLOCK_DEG of a risen Sun.
	var aim := SkyExplorer_basis_dir(_explorer.az_deg, _explorer.el_deg)
	_sun_blocked = sun_dir.y > 0.0 and rad_to_deg(aim.angle_to(sun_dir)) < SUN_BLOCK_DEG
	if _sun_blocked and not _sun_blocked_prev:
		_explorer._play_voice_for({"kind": "sun", "name_key": "sun"})
	_sun_blocked_prev = _sun_blocked
	# Planet disc states + world descriptors in one pass.
	var objects: Array = sky.visible_sky_objects(true, SkyPicker.DEFAULT_STAR_MAG_LIMIT)
	var by_body: Dictionary = {}
	for entry in objects:
		var found: Dictionary = entry
		if str(found.get("kind", "")) == "planet":
			by_body[str(found.get("body_key", ""))] = found
	var disc_states: Dictionary = {}
	for body in DISC_BODIES:
		disc_states[body] = PlanetDisc.disc_state(body, jd, lat, lon)
	if detail_active:
		_place_detail(disc_states.get(detail_body, {}), basis, cam_basis, sun_dir, jd, lat, lon)
	else:
		_place_real_discs(disc_states, by_body, basis, cam_basis, eye, sun_dir)
		_place_moons(jd, lat, lon, by_body.get("jupiter", {}))
		_maybe_rebuild_faint(basis, aim)
	_set_shown(true)


static func SkyExplorer_basis_dir(az_deg: float, el_deg: float) -> Vector3:
	var az := deg_to_rad(az_deg)
	var el := deg_to_rad(el_deg)
	return Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el))


## Disc placement basis: camera billboard rolled so the disc's
## local +Y follows celestial north on screen (the parallactic
## roll), scaled to the planet's true angular radii.
func _disc_basis(cam_basis: Basis, pole_world: Vector3, toward: Vector3, scale_x: float, scale_y: float) -> Basis:
	var right0 := cam_basis.x.normalized()
	var up0 := cam_basis.y.normalized()
	var north_t := pole_world - toward * pole_world.dot(toward)
	var roll := 0.0
	if north_t.length_squared() > 0.000001:
		north_t = north_t.normalized()
		roll = atan2(north_t.dot(right0), north_t.dot(up0))
	var up := (up0 * cos(roll) + right0 * sin(roll)).normalized()
	var right := (right0 * cos(roll) - up0 * sin(roll)).normalized()
	return Basis(right * scale_x, up * scale_y, toward)


## Screen roll (degrees, clockwise from up when viewed) of
## celestial north at `dir` for the current camera -- the
## parallactic angle the tests compare against.
func north_screen_angle_deg(dir: Vector3, pole_world: Vector3) -> float:
	var cam_basis: Basis = _explorer._vm.view.camera.global_transform.basis
	var toward := -dir.normalized()
	var north_t := pole_world - toward * pole_world.dot(toward)
	if north_t.length_squared() <= 0.000001:
		return 0.0
	north_t = north_t.normalized()
	return rad_to_deg(atan2(north_t.dot(cam_basis.x.normalized()), north_t.dot(cam_basis.y.normalized())))


## Screen angle of the detail disc's local +Y (its texture north)
## in camera space; {} when detail is off.
func detail_screen_angle_deg() -> float:
	if not detail_active or _detail_root == null:
		return 0.0
	var cam_basis: Basis = _explorer._vm.view.camera.global_transform.basis
	var up_world := _detail_root.global_transform.basis.y.normalized()
	return rad_to_deg(atan2(up_world.dot(cam_basis.x.normalized()), up_world.dot(cam_basis.y.normalized())))


## Direction from the planet to the Sun in world space (AU units:
## the geocentric Sun sits ~1 AU along sun_dir, the planet at its
## topocentric range along dir). The phase terminator needs THIS
## vector, not the geocentric Sun direction -- at opposition the
## two differ by the target's own direction, and using the wrong
## one darkens half the disc.
func _sun_from_planet(sun_dir: Vector3, dir: Vector3, range_au: float) -> Vector3:
	var v := sun_dir - dir * range_au
	return v.normalized() if v.length_squared() > 0.000001 else sun_dir


func _write_disc_uniforms(mat: Material, cam_basis: Basis, pole_world: Vector3, sun_dir: Vector3, toward: Vector3, right_axis: Vector3, up_axis: Vector3) -> void:
	if mat is ShaderMaterial:
		var sm := mat as ShaderMaterial
		sm.set_shader_parameter("u_right", right_axis)
		sm.set_shader_parameter("u_up", up_axis)
		sm.set_shader_parameter("u_toward", toward)
		sm.set_shader_parameter("u_pole", pole_world)
		sm.set_shader_parameter("u_sun", sun_dir)
		sm.set_shader_parameter("alpha_scale", 1.0)


## Real view: each bright planet as a true-size textured disc at
## its sky direction (plus Saturn's true-size rings). The main
## sky's styled planet points stay underneath (hidden by the disc
## at these magnifications); the Moon keeps its own disc.
func _place_real_discs(disc_states: Dictionary, by_body: Dictionary, basis: Basis, cam_basis: Basis, eye: Vector3, sun_dir: Vector3) -> void:
	for body in DISC_BODIES:
		var inst: MeshInstance3D = _discs[body]
		var ds: Dictionary = disc_states.get(body, {})
		var desc: Dictionary = by_body.get(body, {})
		if ds.is_empty() or desc.is_empty() or not (desc.get("dir") is Vector3):
			inst.visible = false
			continue
		var dir: Vector3 = (desc["dir"] as Vector3).normalized()
		var pole_world: Vector3 = (basis * (ds["pole_dir_j2000"] as Vector3)).normalized()
		var toward := -dir
		var r_eq := deg_to_rad(float(ds["angular_diameter_deg"]) * 0.5)
		var r_pol := deg_to_rad(float(ds["angular_diameter_polar_deg"]) * 0.5)
		var disc_basis := _disc_basis(cam_basis, pole_world, toward, tan(r_eq) * DISC_RADIUS, tan(r_pol) * DISC_RADIUS)
		inst.global_transform = Transform3D(disc_basis, eye + dir * DISC_RADIUS)
		inst.visible = true
		_write_disc_uniforms(_disc_mats[body], cam_basis, pole_world,
			_sun_from_planet(sun_dir, dir, float(ds.get("range_au", 5.0))), toward,
			disc_basis.x.normalized(), disc_basis.y.normalized())
		if body == "saturn":
			_place_rings(_ring_far, _ring_near, eye + dir * DISC_RADIUS, pole_world, toward, tan(r_eq) * DISC_RADIUS, cam_basis)


## Ring orientation: local Z along the pole; the two half meshes
## keep their priorities (near rings draw after the disc).
func _place_rings(far_inst: MeshInstance3D, near_inst: MeshInstance3D, center: Vector3, pole_world: Vector3, toward: Vector3, req_world: float, cam_basis: Basis) -> void:
	_rings_placed = true
	var z_axis := pole_world
	var x_axis := z_axis.cross(toward)
	if x_axis.length_squared() < 0.000001:
		x_axis = cam_basis.x.normalized()
	else:
		x_axis = x_axis.normalized()
	var y_axis := z_axis.cross(x_axis).normalized()
	var ring_basis := Basis(x_axis * req_world, y_axis * req_world, z_axis * req_world)
	var tf := Transform3D(ring_basis, center)
	far_inst.global_transform = tf
	near_inst.global_transform = tf
	far_inst.visible = true
	near_inst.visible = true
	# Half meshes: the far mesh spans local y>=0, the near mesh
	# y<=0. Whichever half faces the camera draws after the disc
	# (priority 2); the other before it (0). Swap by material
	# priority, never by rotating (the halves stay put).
	var near_is_plus_y := y_axis.dot(toward) >= 0.0
	(far_inst.material_override as Material).render_priority = 2 if near_is_plus_y else 0
	(near_inst.material_override as Material).render_priority = 0 if near_is_plus_y else 2


## Galilean moons as points at their true offsets (real view).
func _place_moons(jd: float, lat: float, lon: float, jupiter_desc: Dictionary) -> void:
	var data := JupiterMoons.jupiter_moons(jd, lat, lon)
	var moons: Array = data.get("moons", [])
	var eye: Vector3 = _explorer._eye
	var cam_basis: Basis = _explorer._vm.view.camera.global_transform.basis
	var vfov_rad := deg_to_rad(_explorer.fov_deg)
	var vp_h := maxf(1.0, float(_explorer._vm.viewport.size.y))
	# Point size: constant ~6 px regardless of zoom (true size is
	# ~1 arcsec and would vanish; the OFFSETS stay true).
	var half_world := DISC_RADIUS * tan(vfov_rad * 0.5) * 6.0 / vp_h * 0.5
	for i in _moon_dots.size():
		var inst: MeshInstance3D = _moon_dots[i]
		if i >= moons.size():
			inst.visible = false
			continue
		var moon: Dictionary = moons[i]
		if not (moon.get("dir") is Vector3):
			inst.visible = false
			continue
		var dir: Vector3 = (moon["dir"] as Vector3).normalized()
		var b := cam_basis.scaled(Vector3.ONE * half_world)
		inst.global_transform = Transform3D(b, eye + dir * DISC_RADIUS)
		inst.visible = true
		var col := Color(1.0, 0.98, 0.92, 0.95)
		(inst.material_override as StandardMaterial3D).albedo_color = col


## Faint-star cone rebuild: only when the aim moved enough, the
## FOV changed a lot, or forced. One merged tangent-quad mesh at
## the disc radius with constant pixel sizes (mag <= 8).
func _maybe_rebuild_faint(basis: Basis, aim: Vector3, force := false) -> void:
	var vfov: float = _explorer.fov_deg
	var moved := rad_to_deg(_faint_built_aim.angle_to(aim)) > CONE_REBUILD_AIM_DEG if _faint_built_aim.length_squared() > 0.0 else true
	var zoomed := _faint_built_vfov <= 0.0 or absf(vfov - _faint_built_vfov) / maxf(_faint_built_vfov, 0.001) > 0.25
	var eye_moved := _faint_built_eye.distance_squared_to(_explorer._eye) > 1.0
	if not (force or moved or zoomed or eye_moved):
		return
	_faint_built_aim = aim
	_faint_built_vfov = vfov
	_faint_built_eye = _explorer._eye
	var center_j2000: Vector3 = (basis.inverse() * aim).normalized()
	var radius_deg := field_deg * 0.85 + 0.75
	var sky = _sky()
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	_faint_descriptors = []
	var quad := 0
	var catalogs: Array = [sky.catalog, _faint_catalog]
	var focal := 1.0 / maxf(0.001, tan(deg_to_rad(vfov * 0.5)))
	var vp_h := maxf(1.0, float(_explorer._vm.viewport.size.y))
	for ci in catalogs.size():
		var cat = catalogs[ci]
		if cat == null:
			continue
		var indices: PackedInt32Array = cat.stars_in_cone(center_j2000, radius_deg, FAINT_MAG_LIMIT)
		for star_idx in indices:
			var vmag := float(cat.magnitudes[star_idx])
			var dir: Vector3 = (basis * (cat.vectors[star_idx] as Vector3)).normalized()
			# Vertices live around the observer eye (the instance
			# itself sits at the origin identity), matching the
			# planet discs exactly.
			var center: Vector3 = _explorer._eye + dir * DISC_RADIUS
			var half_world := AstronomicalSky.star_size_rad(vmag, 1.0) * AstronomicalSky.STAR_PX_REF * DISC_RADIUS \
				/ maxf(1.0, focal * vp_h)
			# Telescope points read larger than the wide-field
			# star quads (soft dot texture core is ~40% of the
			# quad), and bright members must stand out from the
			# faint background: a magnitude-steepened size factor
			# (mag 8 = 1x, mag 2.9 ~ 2.6x) on top of the shared
			# curve, never below a ~3 px quad (1.5 px half-extent).
			half_world *= clampf(pow(10.0, -0.08 * (vmag - 8.0)), 1.0, 2.6)
			half_world = maxf(half_world, DISC_RADIUS * tan(deg_to_rad(vfov * 0.5)) / vp_h * 1.5)
			var ref := Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT
			var tangent := dir.cross(ref).normalized()
			var bitangent := dir.cross(tangent).normalized()
			# Telescope-only brightness with a steeper magnitude
			# curve than the shared baked one (whose floor makes
			# mag 3 and mag 8 nearly equal): mag 2.9 ~1.7, mag 8
			# ~0.22, so bright cluster members clearly outshine
			# the faint background. Alpha follows the same idea.
			var tel_gain := clampf(pow(10.0, -0.20 * (vmag - 2.9)), 0.13, 1.0) * 1.7
			var color := SkyMath.bv_to_color(float(cat.bv_values[star_idx])) * tel_gain
			color.a = clampf(1.15 - 0.06 * vmag, 0.55, 1.0)
			var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
			for corner in corners:
				var c: Vector2 = corner
				verts.append(center + (tangent * c.x + bitangent * c.y) * half_world)
				colors.append(color)
				uvs.append((c + Vector2.ONE) * 0.5)
				norms.append(dir)
			var base := quad * 4
			idx.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
			quad += 1
			if vmag > SkyPicker.DEFAULT_STAR_MAG_LIMIT:
				_faint_descriptors.append({
					"id": "star:faint:%d:%d" % [ci, star_idx],
					"kind": "star", "name_key": "", "vmag": vmag, "dir": dir,
					"j2000_dir": cat.vectors[star_idx],
				})
	if quad == 0:
		_faint_instance.mesh = null
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_faint_instance.mesh = mesh
	_faint_instance.visible = active and not detail_active


## --- Detail mode (stylized, planets only) ---

## Enters the enlarged stylized detail of one bright planet. The
## disc rig hangs on the camera, rolled by the parallactic angle
## so texture north agrees with the sky; Galilean moons ride at
## the same scale when they fit.
func enter_detail(body: String) -> bool:
	if not active or body not in DISC_BODIES:
		return false
	detail_active = true
	detail_body = body
	target_id = "planet:" + body
	_track_target(0.0)
	_detail_disc.material_override = _disc_mats[body]
	_discs[body].visible = false
	_set_shown(true)
	_refresh(true)
	_explorer._overlay.queue_redraw()
	return true


func exit_detail() -> void:
	if not detail_active:
		return
	detail_active = false
	detail_body = ""
	target_id = str(_explorer.selected.get("id", ""))
	_set_shown(true)
	_refresh(true)
	_explorer._overlay.queue_redraw()


## Detail placement: disc diameter = detail_frac of the eyepiece
## field, rolled to the celestial-north screen angle; Jupiter's
## moons at the same scale (true offsets in Jupiter radii).
func _place_detail(ds: Dictionary, basis: Basis, cam_basis: Basis, sun_dir: Vector3, jd: float, lat: float, lon: float) -> void:
	if ds.is_empty():
		_detail_root.visible = false
		return
	var pole_world: Vector3 = (basis * (ds["pole_dir_j2000"] as Vector3)).normalized()
	var desc := _descriptor_by_id("planet:" + detail_body)
	var dir: Vector3 = (desc.get("dir", Vector3(0, 0, -1)) as Vector3).normalized()
	var toward := -dir
	var field_rad := deg_to_rad(field_deg)
	var disc_half_world := DETAIL_DIST * tan(field_rad * detail_frac * 0.5)
	var r_eq := deg_to_rad(float(ds["angular_diameter_deg"]) * 0.5)
	var r_pol := deg_to_rad(float(ds["angular_diameter_polar_deg"]) * 0.5)
	var squash := tan(r_pol) / maxf(tan(r_eq), 0.000001)
	# Roll so local +Y points at celestial north on screen. In
	# camera-local space the root's Z is the view axis; rotating
	# about it by -roll keeps the disc facing the camera.
	var north_t := pole_world - toward * pole_world.dot(toward)
	var roll := 0.0
	if north_t.length_squared() > 0.000001:
		north_t = north_t.normalized()
		roll = atan2(north_t.dot(cam_basis.x.normalized()), north_t.dot(cam_basis.y.normalized()))
	var roll_basis := Basis(Vector3(0, 0, 1), -roll)
	_detail_root.transform = Transform3D(roll_basis.scaled(Vector3(disc_half_world, disc_half_world * squash, 1.0)), Vector3.ZERO)
	_detail_root.visible = true
	_detail_disc.visible = true
	# Shader axes from the disc's world basis (one-frame lag at
	# worst; the camera pose settles right after prepare_aim).
	var disc_global := _detail_disc.global_transform.basis
	_write_disc_uniforms(_disc_mats[detail_body], cam_basis, pole_world,
		_sun_from_planet(sun_dir, dir, float(ds.get("range_au", 5.0))), toward,
		disc_global.x.normalized(), disc_global.y.normalized())
	# Saturn rings at the same stylized scale, in the equatorial
	# plane (mesh Z along the pole, in root-local coordinates).
	var saturn := detail_body == "saturn"
	_detail_ring_far.visible = saturn
	_detail_ring_near.visible = saturn
	if saturn:
		_detail_rings_placed = true
		# World ring basis (Z along the pole), converted into
		# camera-local space: exact orientation, no squash leak.
		var lx_w := pole_world.cross(toward)
		if lx_w.length_squared() < 0.000001:
			lx_w = cam_basis.x.normalized()
		else:
			lx_w = lx_w.normalized()
		var ly_w := pole_world.cross(lx_w).normalized()
		var ring_world := Basis(lx_w * disc_half_world, ly_w * disc_half_world, pole_world * disc_half_world)
		var ring_local := cam_basis.inverse() * ring_world
		for ring_inst in [_detail_ring_far, _detail_ring_near]:
			(ring_inst as MeshInstance3D).transform = Transform3D(ring_local, Vector3(0, 0, -DETAIL_DIST))
		var near_is_plus_y := ly_w.dot(toward) >= 0.0
		(_detail_ring_far.material_override as Material).render_priority = 2 if near_is_plus_y else 0
		(_detail_ring_near.material_override as Material).render_priority = 0 if near_is_plus_y else 2
	# Galilean moons at the same scale (offsets in Jupiter radii).
	var show_moons := detail_body == "jupiter"
	for i in _detail_moons.size():
		var dm: MeshInstance3D = _detail_moons[i]
		dm.visible = false
	if show_moons:
		var data := JupiterMoons.jupiter_moons(jd, lat, lon)
		var moons: Array = data.get("moons", [])
		var tapp := float((data.get("jupiter_angular_radius_deg", 0.0)))
		for i in mini(_detail_moons.size(), moons.size()):
			var moon: Dictionary = moons[i]
			var dm2: MeshInstance3D = _detail_moons[i]
			# Offset direction in disc space: east = toward cross
			# pole-ish frame of the root; use RA/Dec offsets mapped
			# through the root roll implicitly (x local = east
			# after roll by construction of the disc basis).
			var east_arcsec := float(moon.get("offset_east_arcsec", 0.0))
			var north_arcsec := float(moon.get("offset_north_arcsec", 0.0))
			var jup_diam_arcsec := maxf(1.0, tapp * 3600.0 * 2.0)
			var fx := east_arcsec / jup_diam_arcsec
			var fy := north_arcsec / jup_diam_arcsec
			# Disc quad spans +-1 = one equatorial radius, so a
			# moon at fx of the diameter sits at 2*fx local units.
			dm2.position = Vector3(fx * 2.0, fy * 2.0, -DETAIL_DIST)
			var dot_world := disc_half_world * 0.045
			dm2.scale = Vector3.ONE * (dot_world / maxf(disc_half_world, 0.000001))
			dm2.visible = true


## (Detail ring orientation lives in _place_detail: pole_local
## there already accounts for the root roll and the camera.)


## --- Input (routed by the explorer while active) ---

func back_rect() -> Rect2:
	var s: float = _explorer._scale
	var d := 64.0 * s
	return Rect2(16.0 * s, 16.0 * s, d, d)


func handle_input(event: InputEvent) -> bool:
	# Everything is consumed while the telescope is up (the
	# explorer already swallowed emulation duplicates).
	if event is InputEventKey:
		if event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
			close()
		return true
	if event is InputEventScreenTouch:
		return _touch(event)
	if event is InputEventScreenDrag:
		return _screen_drag(event)
	if event is InputEventMouseButton:
		return _mouse_button(event)
	if event is InputEventMouseMotion and _dragging:
		if event.button_mask == 0:
			_dragging = false
		elif _touches.is_empty():
			_apply_fine_drag(event.relative)
		return true
	return true


func _touch(event: InputEventScreenTouch) -> bool:
	if event.pressed:
		if event.canceled:
			return true
		if _touches.has(event.index):
			_touches.erase(event.index)
		if _touches.size() >= 2:
			return true
		_touches[event.index] = event.position
		if _touches.size() == 1:
			_dragging = true
			_tap_start = event.position
			_tap_possible = true
			_press_at_back = back_rect().has_point(event.position)
			_last_drag_msec = Time.get_ticks_msec()
		else:
			_tap_possible = false
			_press_at_back = false
			_pinch_span = _span()
		return true
	if not _touches.has(event.index):
		return true
	var was_single := _touches.size() == 1
	_touches.erase(event.index)
	if _touches.is_empty():
		_dragging = false
	if was_single and _tap_possible and not _press_at_back:
		if event.position.distance_to(_tap_start) <= 14.0:
			_tap(event.position)
	elif was_single and _press_at_back and back_rect().has_point(event.position):
		close()
	_press_at_back = false
	_tap_possible = false
	return true


func _span() -> float:
	var points: Array = _touches.values()
	if points.size() < 2:
		return 0.0
	return (points[0] as Vector2).distance_to(points[1] as Vector2)


func _screen_drag(event: InputEventScreenDrag) -> bool:
	if not _touches.has(event.index):
		return true
	var old_center := _center()
	_touches[event.index] = event.position
	if _touches.size() >= 2:
		var span := _span()
		if span > 12.0 and _pinch_span > 12.0:
			_zoom_by(_pinch_span / span)
		_pinch_span = span
		_tap_possible = false
		_apply_fine_drag(_center() - old_center)
	elif event.index == _touches.keys()[0] and _dragging:
		if event.position.distance_to(_tap_start) > 14.0:
			_tap_possible = false
			_press_at_back = false
		_apply_fine_drag(event.relative)
	return true


func _center() -> Vector2:
	var center := Vector2.ZERO
	for point in _touches.values():
		center += point
	if not _touches.is_empty():
		center /= float(_touches.size())
	return center


func _mouse_button(event: InputEventMouseButton) -> bool:
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if event.pressed:
			_zoom_by(0.88 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 0.88)
		return true
	if event.button_index != MOUSE_BUTTON_LEFT:
		return true
	if event.pressed:
		_dragging = true
		_tap_start = event.position
		_tap_possible = true
		_press_at_back = back_rect().has_point(event.position)
		_last_drag_msec = Time.get_ticks_msec()
		return true
	if _dragging:
		_dragging = false
		if _press_at_back and back_rect().has_point(event.position):
			close()
		elif _tap_possible and event.position.distance_to(_tap_start) <= 14.0:
			_tap(event.position)
		_press_at_back = false
		_tap_possible = false
	return true


## Pinch/wheel zoom: real-view field inwards past the limit
## flows into the planet detail (nearest bright planet to the
## aim); in detail the disc fraction grows/shrinks instead.
func _zoom_by(factor: float) -> void:
	if detail_active:
		detail_frac = clampf(detail_frac * factor, 0.30, 0.80)
		_refresh(true)
		_explorer._overlay.queue_redraw()
		return
	var new_field := clampf(field_deg * factor, FIELD_MIN_DEG, FIELD_MAX_DEG)
	if factor < 1.0 and field_deg <= FIELD_MIN_DEG + 0.001 and new_field >= FIELD_MIN_DEG:
		var body := _nearest_planet_to_aim()
		if not body.is_empty():
			enter_detail(body)
			return
	field_deg = new_field
	_explorer.fov_deg = vfov_for_field(field_deg)
	var sky1 = _sky()
	if sky1 != null:
		sky1.set_star_pixel_size(true, float(_explorer._vm.viewport.size.y), _explorer.fov_deg)
	_refresh(true)
	_explorer._overlay.queue_redraw()


func _nearest_planet_to_aim() -> String:
	var sky = _sky()
	if sky == null:
		return ""
	var aim := SkyExplorer_basis_dir(_explorer.az_deg, _explorer.el_deg)
	var best := ""
	var best_deg := INF
	for entry in sky.visible_sky_objects(false, 3.0):
		var found: Dictionary = entry
		if str(found.get("kind", "")) != "planet":
			continue
		var body := str(found.get("body_key", ""))
		if body not in DISC_BODIES:
			continue
		var d := rad_to_deg(aim.angle_to((found["dir"] as Vector3).normalized()))
		if d < best_deg:
			best_deg = d
			best = body
	return best


## Fine look-around: slower than the explorer's drag (the whole
## eyepiece is ~1 degree, so a fingertip travels far). Locked in
## detail (the planet stays centred).
func _apply_fine_drag(relative: Vector2) -> void:
	if detail_active or target_id != "":
		# Tracking holds the aim; a drag while locked does nothing.
		return
	var sens := rad_to_deg(3.0 / maxf(1.0, minf(_explorer._size.x, _explorer._size.y))) * 0.12
	_explorer.az_deg = wrapf(_explorer.az_deg + relative.x * sens, 0.0, 360.0)
	_explorer.el_deg = clampf(_explorer.el_deg - relative.y * sens, 0.0, 90.0)
	_explorer._vm.note_motion()
	_explorer.update_camera(0.0)


## Tap inside the eyepiece: in detail, a tap off the disc returns
## to the real view; in the real view a planet tap opens its
## detail, any other pick targets it (faint stars included).
func _tap(point: Vector2) -> void:
	var geo := eyepiece_geometry()
	var center: Vector2 = geo["center"]
	var radius: float = geo["radius"]
	if _sun_blocked:
		return
	if detail_active:
		if point.distance_to(center) > radius * detail_frac:
			exit_detail()
		return
	var picked := _pick_in_eyepiece(point)
	if picked.is_empty():
		_explorer.tap_at(point)
		target_id = str(_explorer.selected.get("id", ""))
		return
	var kind := str(picked.get("kind", ""))
	if kind == "planet" and str(picked.get("body_key", "")) in DISC_BODIES:
		enter_detail(str(picked["body_key"]))
		return
	if kind == "star" and str(picked.get("id", "")).begins_with("star:faint:"):
		var prev_kind := str(_explorer.selected.get("kind", ""))
		_explorer.selected = picked.duplicate()
		_explorer._sync_constellation_selection(prev_kind, _explorer._containing_constellation(picked["dir"], []))
		_explorer._play_voice_for(picked)
		_explorer.sky_object_selected.emit(picked.duplicate())
		target_id = str(picked["id"])
		if _explorer._overlay != null:
			_explorer._overlay.queue_redraw()
		return
	_explorer.tap_at(point)
	target_id = str(_explorer.selected.get("id", ""))


## Telescope-tolerance pick over sky objects plus the faint cone
## stars (the explorer's own tap_at covers the bright ones).
func _pick_in_eyepiece(point: Vector2) -> Dictionary:
	var camera: Camera3D = _explorer._vm.view.camera
	var sky = _sky()
	if sky == null:
		return {}
	var dir := camera.project_ray_normal(_explorer._to_viewport_point(point))
	var objects: Array = sky.visible_sky_objects(true, SkyPicker.DEFAULT_STAR_MAG_LIMIT)
	for entry in _faint_descriptors:
		objects.append(entry)
	var tolerance := SkyPicker.tolerance_deg(_explorer.fov_deg, maxf(1.0, _explorer._size.y))
	var ranked := SkyPicker.ranked_candidates(dir, objects, tolerance, FAINT_MAG_LIMIT)
	if ranked.is_empty():
		return {}
	return (ranked[0]["descriptor"] as Dictionary).duplicate()


## --- Eyepiece painting (drawn by the explorer overlay) ---

const _INK := Color("f2e8ce")
const _WARM := Color("e8a04c")


## Full eyepiece: dark outside the circle, the variant frame, the
## back arrow, and (when blocked) the closed iris with the sun
## symbol. Detail mode swaps the frame to warm amber + magnifier.
func paint(overlay: Control) -> void:
	if not active:
		return
	var geo := eyepiece_geometry()
	var center: Vector2 = geo["center"]
	var radius: float = geo["radius"]
	var size: Vector2 = _explorer._size
	var s: float = _explorer._scale
	# Outside mask: triangle-fan quads from the circle to beyond
	# the corners (one draw_primitives batch, no shader needed).
	var far := size.length()
	var steps := 64
	var dark := Color(0.02, 0.03, 0.05, 1.0)
	for i in steps:
		var a0 := TAU * float(i) / float(steps)
		var a1 := TAU * float(i + 1) / float(steps)
		var u0 := Vector2(cos(a0), sin(a0))
		var u1 := Vector2(cos(a1), sin(a1))
		overlay.draw_colored_polygon(PackedVector2Array([
			center + u0 * radius, center + u1 * radius,
			center + u1 * far, center + u0 * far,
		]), dark)
	if _sun_blocked:
		_paint_sun_block(overlay, center, radius)
	else:
		_paint_frame(overlay, center, radius)
		_paint_vignette(overlay, center, radius)
	_paint_back(overlay)


func _paint_vignette(overlay: Control, center: Vector2, radius: float) -> void:
	# Soft inner darkening: concentric arcs of growing alpha
	# toward the rim (no texture, works in every fallback).
	var steps := 10
	for i in steps:
		var t := float(i) / float(steps)
		var r := radius * (0.72 + 0.28 * t)
		overlay.draw_arc(center, r, 0.0, TAU, 64, Color(0.02, 0.03, 0.05, 0.05 + 0.10 * t), maxf(2.0, 6.0 * _explorer._scale), true)


func _paint_frame(overlay: Control, center: Vector2, radius: float) -> void:
	var s: float = _explorer._scale
	if detail_active:
		# Warm amber ring + small magnifier glyph: unmistakably
		# NOT the real optics (stylized detail).
		overlay.draw_arc(center, radius, 0.0, TAU, 96, Color(_WARM, 0.95), maxf(3.0, 5.0 * s), true)
		overlay.draw_arc(center, radius - 7.0 * s, 0.0, TAU, 96, Color(_WARM, 0.45), maxf(1.5, 2.0 * s), true)
		# Magnifier glyph fully inside the rim (NE): a deliberate
		# "enlarged picture, not real optics" marker for detail
		# mode, never a stray artefact on the ring itself.
		_paint_magnifier(overlay, center + Vector2(radius * 0.58, -radius * 0.58), 12.0 * s)
		return
	match eyepiece_variant:
		"B":
			# Metal frame: bright rim, dark groove, thin highlight.
			overlay.draw_arc(center, radius + 2.0 * s, 0.0, TAU, 96, Color(0.55, 0.57, 0.60, 0.95), maxf(4.0, 7.0 * s), true)
			overlay.draw_arc(center, radius - 3.0 * s, 0.0, TAU, 96, Color(0.16, 0.17, 0.19, 0.95), maxf(3.0, 5.0 * s), true)
			overlay.draw_arc(center, radius - 6.0 * s, 0.0, TAU, 96, Color(0.85, 0.87, 0.90, 0.8), maxf(1.5, 2.0 * s), true)
		"C":
			# Thin ring plus a star crosshair axis.
			overlay.draw_arc(center, radius, 0.0, TAU, 96, Color(_INK, 0.75), maxf(2.0, 3.0 * s), true)
			var arm := radius * 0.16
			for dirv in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				overlay.draw_line(center + dirv * radius * 0.30, center + dirv * arm, Color(_INK, 0.55), maxf(1.5, 2.0 * s), true)
			overlay.draw_circle(center, maxf(2.0, 3.0 * s), Color(_INK, 0.8))
		_:
			# A: thin light ring (default).
			overlay.draw_arc(center, radius, 0.0, TAU, 96, Color(_INK, 0.9), maxf(2.0, 3.0 * s), true)
			overlay.draw_arc(center, radius - 5.0 * s, 0.0, TAU, 96, Color(1, 1, 1, 0.18), maxf(1.5, 2.0 * s), true)


func _paint_magnifier(overlay: Control, at: Vector2, r: float) -> void:
	overlay.draw_arc(at, r, 0.0, TAU, 32, Color(_WARM, 0.95), maxf(2.0, 2.5 * _explorer._scale), true)
	var handle_end := at + Vector2(r * 0.85, r * 0.85)
	overlay.draw_line(at + Vector2(r * 0.62, r * 0.62), handle_end, Color(_WARM, 0.95), maxf(2.0, 2.5 * _explorer._scale), true)


## Iris closed: the eyepiece goes warm-dark from the rim inward
## and one big simple sun symbol (no text) takes the centre. The
## Sun disc itself is never drawn (suppressed in the sky).
func _paint_sun_block(overlay: Control, center: Vector2, radius: float) -> void:
	var s: float = _explorer._scale
	overlay.draw_circle(center, radius, Color(0.10, 0.06, 0.03, 0.97))
	overlay.draw_arc(center, radius - 6.0 * s, 0.0, TAU, 96, Color(_WARM, 0.9), maxf(3.0, 5.0 * s), true)
	var r := radius * 0.30
	var sun_col := Color("f5b84c")
	overlay.draw_circle(center, r, sun_col)
	for i in 8:
		var a := TAU * float(i) / 8.0 + 0.2
		var dirv := Vector2(cos(a), sin(a))
		overlay.draw_line(center + dirv * r * 1.25, center + dirv * r * 1.75, sun_col, maxf(3.0, 5.0 * s), true)


func _paint_back(overlay: Control) -> void:
	var rect := back_rect()
	var s: float = _explorer._scale
	var col := Color(0.10, 0.16, 0.19, 0.78)
	overlay.draw_circle(rect.get_center(), minf(rect.size.x, rect.size.y) * 0.5, col)
	overlay.draw_arc(rect.get_center(), minf(rect.size.x, rect.size.y) * 0.5, 0.0, TAU, 40, Color(_INK, 0.7), maxf(1.5, 2.5 * s), true)
	var c := rect.get_center()
	var r := rect.size.x * 0.30
	var head := PackedVector2Array([
		c + Vector2(r * 0.45, -r * 0.7),
		c + Vector2(-r * 0.55, 0.0),
		c + Vector2(r * 0.45, r * 0.7),
	])
	overlay.draw_colored_polygon(head, Color(_INK, 0.95))
	overlay.draw_line(head[1], c + Vector2(r * 0.7, 0.0), Color(_INK, 0.95), maxf(2.0, 4.0 * s), true)
