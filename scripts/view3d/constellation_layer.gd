extends Node3D
## Constellation lines and artwork of the planetarium sky (Etapa IV-A/B):
## a top_level layer under the sky host, driven by AstronomicalSky
## through update_constellations() with the same JD/place and the shared
## SkyVisibility star visibility the star sphere uses. Lines are one
## batched ribbon mesh (one draw call); artwork is one subdivided
## spherical patch per SHOWN constellation (selected, or the visible
## ones in "all" mode) with its texture loaded lazily and released when
## the constellation leaves the shown set -- an atlas would stay
## resident whole (see work/astronomical-sky-iv-data.md section 4).
##
## Zero overhead while off, in three grades: the layer node itself is
## only created by the sky on the first enabled frame; this layer
## creates no child node, mesh, material or texture and loads no file
## until the first update with a mode switched on (and a non-zero
## environment visibility); hide_layer() releases every texture.
##
## Both renderers mirror the planet/milky-way layers: the shader path
## keeps unit-sphere J2000 geometry under the sidereal Basis (sky turns
## by transform only; horizon extinction in the shaders), the
## shader-free "standard" path bakes world-space geometry at the build
## instant (extinction baked into vertex colours, 250 ms throttled
## rebuilds, smooth basis-delta rotation between them held beyond
## 0.30 deg). Sphere factors place lines just inside the stars
## (priority 1, like the planets) and artwork between the Milky Way
## (-1) and the stars (0), so terrain and the Moon disc occlude both
## by natural depth and the stars shine through the additive art.

const SkyMath := preload("res://scripts/astronomy/sky_math.gd")
const ConstellationCatalog := preload("res://scripts/astronomy/constellation_catalog.gd")
const ShadowCompatibility := preload("res://scripts/view3d/shadow_compatibility.gd")
## Shader paths only (loaded lazily in _load_shader): the "standard" and
## "off" renderers must never touch the .gdshader resources (review P3
## pattern from the Etapa III layers).
const LINES_SHADER_PATH := "res://scripts/view3d/constellation_lines.gdshader"
const ART_SHADER_PATH := "res://scripts/view3d/constellation_art.gdshader"

const SPHERE_RADIUS_FACTOR_LINES := 0.995
const SPHERE_RADIUS_FACTOR_ART := 0.993
const STANDARD_MAX_RADIUS := 180.0
const DEFAULT_RADIUS := 225.0
const VISIBILITY_EPSILON := 0.003
## Ribbon half-widths in object-space radians (the unit sphere scales by
## the node transform, so the angular width is radius-independent).
const LINE_HALF_WIDTH := 0.0011
const LINE_HALF_WIDTH_SELECTED := 0.0020
const LINE_ALPHA := 0.50
const LINE_ALPHA_THIN := 0.28
const LINE_ALPHA_SELECTED := 0.85
const LINE_TINT := Color(0.62, 0.74, 1.00)
const LINE_TINT_SELECTED := Color(0.85, 0.92, 1.15)
## Standard-fallback rebuild policy, shared with the other layers.
const REBUILD_MIN_INTERVAL_MSEC := 250
const MAX_DELTA_RAD := 0.0052359878
## Artwork patch subdivision (cells per image side).
const ART_CELLS := 8
## Selection appearance fade speed (per second; ~0.8 s to full).
const FADE_PER_SECOND := 1.25
## Reference-altitude gates for the artwork shown set (degrees): below
## GATE_LOW the constellation is not shown at all (no texture load).
const ART_ALT_GATE_DEG := -15.0

## Artwork style variants A (nearly transparent) / B (picturesque kids
## default) / C (bold, selection-grade). The SELECTED constellation is
## always boosted toward C (SELECTED_BOOST) on top of the chosen style.
const STYLE_PARAMS := {
	"A": {"intensity": 0.38, "tint": Color(0.82, 0.90, 1.05)},
	"B": {"intensity": 0.62, "tint": Color(1.00, 0.98, 0.94)},
	"C": {"intensity": 0.95, "tint": Color(1.06, 1.00, 0.90)},
}
const SELECTED_BOOST := 1.45

## Resolved by pick_renderer: "shader", "standard" or "off".
var renderer_kind := "shader"
var renderer_resolved := false
var uniform_writes := 0
var lines_rebuilds := 0
var art_rebuilds := 0

## Layer configuration (the sky syncs these from SkyState each frame;
## tests and captures may set them directly).
var lines_mode := "off"
var art_mode := "off"
var style := "B"
var scope := "kids"
var selected_id := ""

var lines_instance: MeshInstance3D
var lines_material: ShaderMaterial
var lines_standard_material: StandardMaterial3D
## Lazily loaded shaders (null until the shader renderer is used).
var _lines_shader: Shader
var _art_shader: Shader

var catalog: ConstellationCatalog
var _catalog_failed := false
## Artwork instance pool (created lazily, reused across selections).
var _art_pool: Array = []
var _art_active := {}
var _texture_cache := {}
## Per-constellation appearance fades (lines and art share the value).
var _fades := {}
var _shown_art_ids: Array = []

var _sphere_center := Vector3.ZERO
var _sphere_radius := DEFAULT_RADIUS
var _env_vis := 0.0
var _weather_att := 1.0
var _last_jd := NAN
var _last_lat := NAN
var _last_lon := NAN
var _last_basis := Basis.IDENTITY
var _has_basis := false
var _uniform_cache := {}
var _mat_valid := false
var _mat_vis := NAN
var _mat_weather := NAN
var _lines_built_key := ""
var _lines_mesh: ArrayMesh
var _std_lines_built := false
var _std_lines_basis := Basis.IDENTITY
var _std_lines_radius := 0.0
var _std_lines_key := ""
var _std_last_rebuild_msec := -1000000
var _std_art_meshes := {}
var _std_art_basis := Basis.IDENTITY
var _std_art_built := false
var _fade_animating := false


## Maps a renderer request plus device capability to the renderer that
## actually draws, mirroring AstronomicalSky.pick_renderer.
static func pick_renderer(requested: String, shader_unsafe: bool, shader_available := true) -> String:
	match requested:
		"off":
			return "off"
		"standard":
			return "standard"
		"shader":
			return "shader" if shader_available else "standard"
		_:
			if shader_unsafe or not shader_available:
				return "standard"
			return "shader"


## Artwork style parameters of a variant ("A"/"B"/"C", default B).
static func style_params(value: String) -> Dictionary:
	return STYLE_PARAMS.get(value.to_upper(), STYLE_PARAMS["B"])


func set_sphere(center: Vector3, radius: float) -> void:
	_sphere_center = center
	_sphere_radius = maxf(radius, 1.0)


## --- Integration API (Etapa IV-C drives these through the sky) ---

func set_lines_mode(mode: String) -> void:
	lines_mode = mode if mode in ["off", "all", "selected"] else "off"


func set_art_mode(mode: String) -> void:
	art_mode = mode if mode in ["off", "selected", "all"] else "off"


func set_style(value: String) -> void:
	var key := value.to_upper()
	style = key if STYLE_PARAMS.has(key) else "B"


func set_catalog_scope(value: String) -> void:
	scope = value if value in ["kids", "full"] else "kids"


## Selects a constellation by IAU id (case-insensitive match against the
## catalog when loaded; "" or "none"/"off" clears). Selecting a new id
## restarts its appearance fade; re-selecting the same id is a no-op.
func set_selected(id: String) -> void:
	var key := id.strip_edges()
	if key == "" or key.to_lower() in ["none", "off"]:
		selected_id = ""
		return
	var resolved := key
	if catalog != null and catalog.loaded:
		resolved = _resolve_id(key)
	elif key.to_lower() != key and catalog == null:
		# Not loaded yet: keep the caller's spelling; the update path
		# resolves case-insensitively before use.
		resolved = key
	if resolved == selected_id:
		return
	selected_id = resolved
	_fades.erase(resolved)


func _resolve_id(key: String) -> String:
	if catalog == null:
		return key
	if catalog.has_entry(key):
		return key
	for entry in catalog.entries:
		if str(entry["id"]).to_lower() == key.to_lower():
			return str(entry["id"])
	return key


func is_any_mode_on() -> bool:
	return lines_mode != "off" or art_mode != "off"


## The constellation catalog, loaded on first active use only (never
## while every mode is off). Returns null after a failed load (cached).
func _ensure_catalog() -> ConstellationCatalog:
	if catalog != null:
		# Resolve the selection spelling once the catalog exists.
		if selected_id != "" and _resolve_id(selected_id) != selected_id:
			var resolved := _resolve_id(selected_id)
			_fades.erase(resolved)
			selected_id = resolved
		return catalog
	if _catalog_failed:
		return null
	catalog = ConstellationCatalog.new()
	if not catalog.load_catalog():
		push_error("ConstellationLayer: catalog failed to load (error %d, unresolved %s)" % [
			catalog.load_error, str(catalog.unresolved[0] if not catalog.unresolved.is_empty() else "")])
		_catalog_failed = true
		catalog = null
		return null
	return catalog


## Artwork texture for one entry, loaded lazily and cached while the
## entry stays shown; null when the entry has no artwork.
func _art_texture(entry: Dictionary) -> Texture2D:
	var art: Dictionary = entry.get("art", {})
	if art.is_empty():
		return null
	var id := str(entry["id"])
	if _texture_cache.has(id):
		return _texture_cache[id]
	var texture := load("res://data/astronomy/" + str(art["file"])) as Texture2D
	if texture != null:
		_texture_cache[id] = texture
	return texture


## Drops cached artwork textures that are no longer shown (their last
## reference goes away with the cache entry, so Godot may unload them).
func _evict_textures(shown: Array) -> void:
	var keep := {}
	for id in shown:
		keep[str(id)] = true
	for id in _texture_cache.keys():
		if not keep.has(id):
			_texture_cache.erase(id)


func _load_shader(path: String) -> Shader:
	if path == LINES_SHADER_PATH:
		if _lines_shader == null:
			_lines_shader = load(path) as Shader
		return _lines_shader
	if _art_shader == null:
		_art_shader = load(path) as Shader
	return _art_shader


## Creates the lines mesh instance on first active use (also off-tree,
## for tests). Artwork instances come from the pool on demand.
func _ensure_nodes() -> void:
	if lines_instance != null:
		return
	lines_instance = MeshInstance3D.new()
	lines_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lines_instance.extra_cull_margin = 16384.0
	lines_instance.ignore_occlusion_culling = true
	add_child(lines_instance)


func _ensure_lines_shader() -> void:
	if lines_material == null:
		lines_material = ShaderMaterial.new()
		lines_material.shader = _load_shader(LINES_SHADER_PATH)
		lines_material.render_priority = 1


func _ensure_lines_standard() -> void:
	if lines_standard_material == null:
		lines_standard_material = _make_lines_standard_material()


## Shader-free lines material: unshaded additive, vertex colours carry
## tint and baked weight (extinction/fade), depth testing on with
## depth writing off, priority 1 (with the planets, above the stars).
func _make_lines_standard_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.render_priority = 1
	mat.albedo_color = Color(1, 1, 1, 1)
	return mat


func _ready() -> void:
	# Respect a kind preset by the owning sky before add_child: a forced
	# "standard"/"off" must never create a ShaderMaterial here (the
	# Etapa III review P3 pattern). No nodes are created in _ready:
	# zero overhead also covers a freshly created layer.
	if not renderer_resolved:
		var shader_unsafe := ShadowCompatibility.detect()
		var shader_available := false
		if not shader_unsafe:
			shader_available = _load_shader(LINES_SHADER_PATH) != null and _load_shader(ART_SHADER_PATH) != null
		renderer_kind = pick_renderer("auto", shader_unsafe, shader_available)
		renderer_resolved = true
	visible = false


## Runtime switch (the owning sky syncs it, tests drive it). Existing
## meshes/materials are rebuilt on the next update; "off" hides all.
func set_renderer_kind(kind: String) -> void:
	renderer_kind = kind if kind in ["shader", "standard", "off"] else "shader"
	renderer_resolved = true
	_mat_valid = false
	_lines_built_key = ""
	_std_lines_built = false
	_std_art_built = false
	_std_art_meshes.clear()
	if renderer_kind == "off":
		hide_layer()


## Hides every line/art instance and releases all cached textures and
## fades (the mode configuration itself is kept). Safe before any node
## exists (then it does nothing at all).
func hide_layer() -> void:
	_fades.clear()
	_shown_art_ids.clear()
	_texture_cache.clear()
	_fade_animating = false
	if lines_instance != null:
		lines_instance.visible = false
		lines_instance.mesh = null
	for instance in _art_pool:
		(instance as MeshInstance3D).visible = false
		(instance as MeshInstance3D).mesh = null
	_active_art().clear()
	visible = false


func _active_art() -> Dictionary:
	return _art_active


## Whether anything is actually drawn right now.
func is_layer_visible() -> bool:
	return visible and _draws_anything()


## Draw evidence WITHOUT the node's own `visible` flag (the update
## path assigns `visible` from it; including self would deadlock the
## hidden-by-default layer off forever).
func _draws_anything() -> bool:
	if renderer_kind == "off" or _env_vis <= VISIBILITY_EPSILON:
		return false
	if lines_mode != "off" and lines_instance != null and lines_instance.visible:
		return true
	for instance in _art_pool:
		if (instance as MeshInstance3D).visible:
			return true
	return false


## Number of artwork instances currently shown (draw-call evidence).
func visible_art_count() -> int:
	var count := 0
	for id in _art_active:
		var instance: MeshInstance3D = _art_pool[_art_active[id]]
		if instance.visible:
			count += 1
	return count


## --- Shown sets and appearance fades ---

## Entries whose lines are drawn now (scope-filtered, or just the
## selection in "selected" mode -- an explicit selection wins over the
## scope filter). Empty when lines are off or the catalog is missing.
func _lines_entries() -> Array:
	if lines_mode == "off" or catalog == null:
		return []
	if lines_mode == "selected":
		if selected_id != "" and catalog.has_entry(selected_id):
			return [catalog.get_entry(selected_id)]
		return []
	return catalog.filtered(scope)


static func _horizon_extinction(dir_y: float) -> float:
	return smoothstep(0.0, 0.14, dir_y)


## Advances every tracked fade toward 1 (snap lands them at once) and
## reports whether any fade is still animating (mesh rebuilds ride on
## that). Fades of entries no longer shown are dropped by the caller.
func _advance_fades(delta: float, snap: bool) -> bool:
	var animating := false
	for id in _fades.keys():
		var value := float(_fades[id])
		if snap:
			value = 1.0
		elif delta > 0.0 and value < 1.0:
			value = minf(1.0, value + delta * FADE_PER_SECOND)
		if value < 1.0:
			animating = true
		_fades[id] = value
	_fade_animating = animating
	return animating


func _fade_of(id: String) -> float:
	if not _fades.has(id):
		_fades[id] = 0.0
	return float(_fades[id])


## --- Lines meshes ---

## Shader-path lines mesh: J2000 unit directions, one ribbon quad per
## segment (4 verts, 2 triangles), tint/weight in COLOR. Rebuilt only
## when the shown set, the selection or a fade changes (the caller
## keys that); one surface, one draw call.
func _build_shader_lines_mesh(entries: Array) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var quad := 0
	for entry in entries:
		var id := str(entry["id"])
		var is_selected := id == selected_id and lines_mode == "selected"
		var fade := _fade_of(id)
		var vectors: PackedVector3Array = entry["vectors"]
		var lines: PackedInt32Array = entry["lines"]
		var thin: PackedByteArray = entry["thin"]
		var tint := LINE_TINT_SELECTED if is_selected else LINE_TINT
		var base_alpha := LINE_ALPHA_SELECTED if is_selected else LINE_ALPHA
		var half_width := LINE_HALF_WIDTH_SELECTED if is_selected else LINE_HALF_WIDTH
		for s in lines.size() / 2:
			var a: Vector3 = vectors[lines[2 * s]]
			var b: Vector3 = vectors[lines[2 * s + 1]]
			var mid := (a + b).normalized()
			var side := (b - a).cross(mid)
			if side.length_squared() < 1e-12:
				continue
			side = side.normalized() * half_width
			var alpha := base_alpha * fade
			if thin[s]:
				alpha *= LINE_ALPHA_THIN / LINE_ALPHA
			var color := Color(tint.r, tint.g, tint.b, alpha)
			for corner in [a - side, a + side, b + side, b - side]:
				vertices.append(corner)
				colors.append(color)
			var base := quad * 4
			indices.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
			quad += 1
	if quad == 0:
		return ArrayMesh.new()
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Standard-path lines mesh for the build instant: world-space ribbons
## at `radius`, segments clipped against the horizon guard plane
## (world y >= HORIZON_GUARD * radius), extinction/fade baked into
## vertex alpha. One surface, one draw call.
func _build_standard_lines_mesh(entries: Array, basis: Basis, radius: float) -> ArrayMesh:
	const GUARD := 0.012
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var quad := 0
	var guard_y := GUARD * radius
	for entry in entries:
		var id := str(entry["id"])
		var is_selected := id == selected_id and lines_mode == "selected"
		var fade := _fade_of(id)
		var vectors: PackedVector3Array = entry["vectors"]
		var lines: PackedInt32Array = entry["lines"]
		var thin: PackedByteArray = entry["thin"]
		var tint := LINE_TINT_SELECTED if is_selected else LINE_TINT
		var base_alpha := LINE_ALPHA_SELECTED if is_selected else LINE_ALPHA
		var half_width := LINE_HALF_WIDTH_SELECTED if is_selected else LINE_HALF_WIDTH
		for s in lines.size() / 2:
			var pa: Vector3 = (basis * vectors[lines[2 * s]]).normalized() * radius
			var pb: Vector3 = (basis * vectors[lines[2 * s + 1]]).normalized() * radius
			# Clip the segment against y >= guard (positions renormalized
			# back onto the sphere after the chord intersection).
			var clipped := _clip_segment_y(pa, pb, guard_y, radius)
			if clipped.is_empty():
				continue
			var ca: Vector3 = clipped[0]
			var cb: Vector3 = clipped[1]
			var mid := (ca + cb).normalized()
			var side := (cb - ca).cross(mid)
			if side.length_squared() < 1e-9:
				continue
			side = side.normalized() * half_width * radius
			var alpha_a := base_alpha * fade * _horizon_extinction(ca.y / radius)
			var alpha_b := base_alpha * fade * _horizon_extinction(cb.y / radius)
			if thin[s]:
				var factor := LINE_ALPHA_THIN / LINE_ALPHA
				alpha_a *= factor
				alpha_b *= factor
			var col_a := Color(tint.r, tint.g, tint.b, alpha_a)
			var col_b := Color(tint.r, tint.g, tint.b, alpha_b)
			for corner_color in [[ca - side, col_a], [ca + side, col_a], [cb + side, col_b], [cb - side, col_b]]:
				vertices.append(corner_color[0])
				colors.append(corner_color[1])
			var base := quad * 4
			indices.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
			quad += 1
	if quad == 0:
		return ArrayMesh.new()
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Intersects segment a-b with the plane y = guard_y (in build space);
## returns [] when both ends are below, else the (possibly clipped)
## endpoints renormalized onto the sphere of `radius`.
static func _clip_segment_y(a: Vector3, b: Vector3, guard_y: float, radius: float) -> Array:
	var a_in := a.y >= guard_y
	var b_in := b.y >= guard_y
	if not a_in and not b_in:
		return []
	var ca := a
	var cb := b
	if a_in != b_in:
		var span := b.y - a.y
		var t := clampf((guard_y - a.y) / span, 0.0, 1.0) if absf(span) > 1e-12 else 0.0
		var hit: Vector3 = a.lerp(b, t)
		hit.y = guard_y
		hit = hit.normalized() * radius
		if a_in:
			cb = hit
		else:
			ca = hit
	return [ca, cb]


## --- Artwork patches ---

## Grid of (ART_CELLS+1)^2 J2000 directions for one entry's image UV
## grid (cached per entry in the catalog entry dict by the caller when
## the shader path keeps it; standard path rebuilds per build instant).
func _art_grid_dirs(entry: Dictionary) -> PackedVector3Array:
	var dirs := PackedVector3Array()
	dirs.resize((ART_CELLS + 1) * (ART_CELLS + 1))
	for j in ART_CELLS + 1:
		for i in ART_CELLS + 1:
			var uv := Vector2(float(i) / float(ART_CELLS), float(j) / float(ART_CELLS))
			dirs[j * (ART_CELLS + 1) + i] = catalog.art_uv_to_j2000_dir(entry, uv)
	return dirs


static func _art_grid_indices() -> PackedInt32Array:
	var indices := PackedInt32Array()
	var cols := ART_CELLS + 1
	for j in ART_CELLS:
		for i in ART_CELLS:
			var a := j * cols + i
			var b := a + 1
			var c := a + cols
			var d := c + 1
			indices.append_array(PackedInt32Array([a, b, d, a, d, c]))
	return indices


## Shader-path artwork patch: object-space J2000 grid directions with
## image UVs (built once per entry, cached by the caller).
func _build_shader_art_mesh(entry: Dictionary) -> ArrayMesh:
	var dirs := _art_grid_dirs(entry)
	var uvs := PackedVector2Array()
	uvs.resize(dirs.size())
	for j in ART_CELLS + 1:
		for i in ART_CELLS + 1:
			uvs[j * (ART_CELLS + 1) + i] = Vector2(float(i) / float(ART_CELLS), float(j) / float(ART_CELLS))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = dirs
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = _art_grid_indices()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Standard-path artwork patch for the build instant: world-space grid
## at `radius` with horizon extinction baked into vertex grey (the
## additive material multiplies texture by it). Cells entirely below
## the horizon are skipped.
func _build_standard_art_mesh(entry: Dictionary, basis: Basis, radius: float) -> ArrayMesh:
	var dirs := _art_grid_dirs(entry)
	var positions := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	positions.resize(dirs.size())
	colors.resize(dirs.size())
	uvs.resize(dirs.size())
	for k in dirs.size():
		var world_dir: Vector3 = (basis * dirs[k]).normalized()
		positions[k] = world_dir * radius
		var ext := _horizon_extinction(world_dir.y)
		colors[k] = Color(ext, ext, ext, 1.0)
		var i := k % (ART_CELLS + 1)
		var j := k / (ART_CELLS + 1)
		uvs[k] = Vector2(float(i) / float(ART_CELLS), float(j) / float(ART_CELLS))
	var indices := PackedInt32Array()
	var cols := ART_CELLS + 1
	for j in ART_CELLS:
		for i in ART_CELLS:
			var corners := [j * cols + i, j * cols + i + 1, (j + 1) * cols + i + 1, (j + 1) * cols + i]
			var all_below := true
			for c in corners:
				if positions[c].y > 0.0:
					all_below = false
			if all_below:
				continue
			indices.append_array(PackedInt32Array([corners[0], corners[1], corners[2], corners[0], corners[2], corners[3]]))
	if indices.is_empty():
		return ArrayMesh.new()
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## One pooled artwork instance (created lazily, never per-frame).
func _pool_instance() -> MeshInstance3D:
	for instance in _art_pool:
		if not _art_active.values().has(_art_pool.find(instance)):
			return instance
	var instance := MeshInstance3D.new()
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.extra_cull_margin = 16384.0
	instance.ignore_occlusion_culling = true
	add_child(instance)
	_art_pool.append(instance)
	return instance


## Per-instance artwork material for the active renderer (shader
## material with per-instance uniforms, or a standard material whose
## albedo texture/tint/fade are driven per assignment). Created once
## per pooled instance per renderer kind.
func _art_material(instance: MeshInstance3D) -> Material:
	var existing = instance.material_override
	if renderer_kind == "shader":
		if existing is ShaderMaterial and (existing as ShaderMaterial).shader == _load_shader(ART_SHADER_PATH):
			return existing
		var mat := ShaderMaterial.new()
		mat.shader = _load_shader(ART_SHADER_PATH)
		mat.render_priority = 0
		instance.material_override = mat
		return mat
	if existing is StandardMaterial3D:
		return existing
	var std := StandardMaterial3D.new()
	std.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	std.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	std.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	std.cull_mode = BaseMaterial3D.CULL_DISABLED
	std.vertex_color_use_as_albedo = true
	std.vertex_color_is_srgb = false
	std.render_priority = 0
	instance.material_override = std
	return std


## Artwork entries to show now: the selection in "selected" mode, or
## every scope entry with artwork whose reference direction clears the
## altitude gate in "all" mode (its texture loads only then).
func _art_entries(basis: Basis) -> Array:
	if art_mode == "off" or catalog == null:
		return []
	if art_mode == "selected":
		if selected_id != "" and catalog.has_entry(selected_id):
			var entry: Dictionary = catalog.get_entry(selected_id)
			if _art_alt_deg(entry, basis) > ART_ALT_GATE_DEG and not (entry.get("art", {}) as Dictionary).is_empty():
				return [entry]
		return []
	var out: Array = []
	for entry in catalog.filtered(scope):
		var art: Dictionary = entry.get("art", {})
		if art.is_empty() or not bool(art.get("frame_ok", false)):
			continue
		if _art_alt_deg(entry, basis) > ART_ALT_GATE_DEG:
			out.append(entry)
	return out


func _art_alt_deg(entry: Dictionary, basis: Basis) -> float:
	var dir: Vector3 = (basis * (entry["ref_dir"] as Vector3)).normalized()
	return rad_to_deg(asin(clampf(dir.y, -1.0, 1.0)))


## Syncs pooled artwork instances to the shown set: assigns textures
## (lazy load), meshes and per-instance style/fade uniforms; releases
## instances and textures of entries that left the set. Returns the
## shown ids in display order.
func _sync_art_instances(shown_entries: Array, basis: Basis, center: Vector3, radius: float, snap: bool) -> Array:
	var wanted := {}
	var order: Array = []
	for entry in shown_entries:
		wanted[str(entry["id"])] = entry
		order.append(str(entry["id"]))
	# Release instances whose entry left the shown set.
	for id in _art_active.keys():
		if not wanted.has(id):
			var instance: MeshInstance3D = _art_pool[_art_active[id]]
			instance.visible = false
			instance.mesh = null
			_art_active.erase(id)
	_evict_textures(order)
	var params := style_params(style)
	var tint_edge: Color = params["tint"]
	var base_intensity := float(params["intensity"])
	for id in order:
		var entry: Dictionary = wanted[id]
		var texture := _art_texture(entry)
		if texture == null:
			continue
		if not _art_active.has(id):
			var instance := _pool_instance()
			_art_active[id] = _art_pool.find(instance)
		var instance2: MeshInstance3D = _art_pool[_art_active[id]]
		var selected_boost := SELECTED_BOOST if id == selected_id else 1.0
		var intensity := base_intensity * selected_boost
		var fade := _fade_of(id)
		if renderer_kind == "shader":
			var mesh: ArrayMesh = entry.get("_shader_art_mesh")
			if mesh == null:
				mesh = _build_shader_art_mesh(entry)
				entry["_shader_art_mesh"] = mesh
			instance2.mesh = mesh
			var mat := _art_material(instance2) as ShaderMaterial
			_write_uniform(mat, "art_texture", texture)
			_write_uniform(mat, "visibility", _env_vis)
			_write_uniform(mat, "cloud_attenuation", _weather_att)
			_write_uniform(mat, "fade", fade)
			_write_uniform(mat, "intensity", intensity)
			_write_uniform(mat, "tint", Vector3(tint_edge.r * selected_boost, tint_edge.g * selected_boost, tint_edge.b * selected_boost))
			instance2.transform = Transform3D.IDENTITY
		else:
			var std_mesh: ArrayMesh = _std_art_meshes.get(id)
			if std_mesh == null:
				std_mesh = _build_standard_art_mesh(entry, basis, minf(STANDARD_MAX_RADIUS, radius) * SPHERE_RADIUS_FACTOR_ART)
				_std_art_meshes[id] = std_mesh
				art_rebuilds += 1
			instance2.mesh = std_mesh if std_mesh.get_surface_count() > 0 else null
			var std_mat := _art_material(instance2) as StandardMaterial3D
			std_mat.albedo_texture = texture
			_write_uniform(std_mat, "albedo_color", Color(
				tint_edge.r * intensity * fade, tint_edge.g * intensity * fade,
				tint_edge.b * intensity * fade, 1.0))
			if _std_art_built and _rotation_angle(basis * _std_art_basis.inverse()) <= MAX_DELTA_RAD:
				instance2.transform = Transform3D(basis * _std_art_basis.inverse(), center)
			else:
				instance2.transform = Transform3D(Basis.IDENTITY, center)
		instance2.visible = instance2.mesh != null and fade > 0.003
	# Pool instances not assigned above stay hidden (released earlier).
	return order


## One layer frame. `env_vis`/`weather_att` are the shared
## SkyVisibility star values (lines/art follow the stars exactly:
## hidden by day and in cloud, full at night). `snap` (tests,
## captures, time jumps) lands fades and standard rebuilds at once.
func update_constellations(jd_utc: float, lat_deg: float, lon_deg: float,
		env_vis: float, weather_att: float, snap := false, delta := 0.0) -> void:
	_env_vis = clampf(env_vis, 0.0, 1.0)
	_weather_att = clampf(weather_att, 0.0, 1.0)
	if renderer_kind == "off" or not is_any_mode_on():
		hide_layer()
		return
	if _env_vis <= VISIBILITY_EPSILON:
		# Daytime/cloud gate BEFORE any catalog load or node creation.
		hide_layer()
		return
	if _ensure_catalog() == null:
		hide_layer()
		return
	_ensure_nodes()
	_last_jd = jd_utc
	_last_lat = lat_deg
	_last_lon = lon_deg
	var basis := SkyMath.j2000_to_world_basis(jd_utc, lat_deg, lon_deg, true)
	_last_basis = basis
	_has_basis = true
	var center := _sphere_center
	var radius := _sphere_radius
	if is_inside_tree():
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			center = cam.global_position
			radius = cam.far * 0.9
	var lines_entries := _lines_entries()
	var art_entries := _art_entries(basis)
	# Track fades only for entries drawn by at least one mode; drop the
	# rest so a re-appearance fades in again.
	var tracked := {}
	for entry in lines_entries + art_entries:
		tracked[str(entry["id"])] = true
	for id in _fades.keys():
		if not tracked.has(id):
			_fades.erase(id)
	if snap:
		# Pre-seed tracked fades at 1: entries first seen during this
		# very update would otherwise be created at 0 by the mesh
		# builders (after _advance_fades ran) and stay animating.
		for id in tracked:
			_fades[id] = 1.0
	var animating := _advance_fades(delta, snap)
	var shown_art := _sync_art_instances(art_entries, basis, center, radius, snap)
	_shown_art_ids = shown_art
	if renderer_kind == "shader":
		_refresh_shader(lines_entries, basis, center, radius, snap, animating)
	else:
		_refresh_standard(lines_entries, basis, center, radius, snap, animating)
	visible = _draws_anything()


## Shader-path frame: object-space lines under the sidereal Basis;
## rebuilds only when the shown set/selection/fades changed (keyed).
func _refresh_shader(lines_entries: Array, basis: Basis, center: Vector3, radius: float, snap: bool, animating: bool) -> void:
	_ensure_lines_shader()
	var key_parts: Array = [lines_mode, scope, selected_id, style]
	var ids: Array = []
	for entry in lines_entries:
		ids.append(str(entry["id"]))
	key_parts.append(",".join(ids))
	var fade_sig := ""
	if animating or not _fades.is_empty():
		var parts: Array = []
		for entry in lines_entries:
			parts.append("%s:%.3f" % [str(entry["id"]), _fade_of(str(entry["id"]))])
		fade_sig = ",".join(parts)
	key_parts.append(fade_sig)
	var key := "|".join(key_parts)
	if key != _lines_built_key:
		_lines_mesh = _build_shader_lines_mesh(lines_entries)
		lines_rebuilds += 1
		_lines_built_key = key
	lines_instance.material_override = lines_material
	lines_instance.mesh = _lines_mesh if _lines_mesh != null and _lines_mesh.get_surface_count() > 0 else null
	transform = Transform3D(basis.scaled(Vector3.ONE * radius * SPHERE_RADIUS_FACTOR_LINES), center)
	# Artwork instances ride the same basis on their own factor: the
	# layer node transform above would double-scale them, so instances
	# keep identity local transforms and follow via this same node --
	# instead the art factor is folded into each instance transform.
	for id in _art_active:
		var instance: MeshInstance3D = _art_pool[_art_active[id]]
		instance.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * (SPHERE_RADIUS_FACTOR_ART / SPHERE_RADIUS_FACTOR_LINES)), Vector3.ZERO)
	var shown := lines_instance.mesh != null and _env_vis > VISIBILITY_EPSILON
	lines_instance.visible = shown
	if not _mat_valid or _mat_vis != _env_vis or _mat_weather != _weather_att:
		_write_uniform(lines_material, "visibility", _env_vis)
		_write_uniform(lines_material, "cloud_attenuation", _weather_att)
		_mat_vis = _env_vis
		_mat_weather = _weather_att
		_mat_valid = true


## Standard-path frame: world-space lines rebuilt throttled (250 ms),
## hard on snap, radius, selection/set changes and hidden crossings;
## between rebuilds the instance rotates by the basis delta (held
## beyond 0.30 deg). Artwork meshes rebuild with the same throttle.
func _refresh_standard(lines_entries: Array, basis: Basis, center: Vector3, radius: float, snap: bool, animating: bool) -> void:
	_ensure_lines_standard()
	transform = Transform3D.IDENTITY
	var std_radius: float = minf(STANDARD_MAX_RADIUS, radius) * SPHERE_RADIUS_FACTOR_LINES
	var now := Time.get_ticks_msec()
	var ids: Array = []
	for entry in lines_entries:
		ids.append(str(entry["id"]))
	var set_key := "%s|%s|%s" % [lines_mode, scope, ",".join(ids)]
	var target_visible := not lines_entries.is_empty()
	var hard := snap or not _std_lines_built or set_key != _std_lines_key \
		or absf(std_radius - _std_lines_radius) > 0.5 or animating
	var movement_due := false
	if _std_lines_built and target_visible:
		var drift := _rotation_angle(basis * _std_lines_basis.inverse())
		movement_due = now - _std_last_rebuild_msec >= REBUILD_MIN_INTERVAL_MSEC and drift >= 0.0043633233
	if target_visible and (hard or movement_due):
		lines_instance.mesh = _build_standard_lines_mesh(lines_entries, basis, std_radius)
		lines_rebuilds += 1
		_std_last_rebuild_msec = now
		_std_lines_built = true
		_std_lines_basis = basis
		_std_lines_radius = std_radius
		_std_lines_key = set_key
		# Artwork world meshes rebuild on the same cadence.
		_std_art_meshes.clear()
		_std_art_basis = basis
		_std_art_built = true
		art_rebuilds += 1
	if _std_lines_built and _rotation_angle(basis * _std_lines_basis.inverse()) <= MAX_DELTA_RAD:
		lines_instance.transform = Transform3D(basis * _std_lines_basis.inverse(), center)
	else:
		lines_instance.transform = Transform3D(Basis.IDENTITY, center)
	lines_instance.material_override = lines_standard_material
	var shown := target_visible and _std_lines_built and lines_instance.mesh != null
	lines_instance.visible = shown


static func _rotation_angle(b: Basis) -> float:
	var q := b.get_rotation_quaternion()
	return 2.0 * acos(clampf(absf(q.w), 0.0, 1.0))


## Writes one shader parameter (or a StandardMaterial albedo_color)
## only when the value changed; `uniform_writes` counts real writes.
func _write_uniform(mat: Material, key: String, value: Variant) -> void:
	var mat_id := mat.get_instance_id()
	var by_mat = _uniform_cache.get(mat_id)
	if by_mat == null:
		by_mat = {}
		_uniform_cache[mat_id] = by_mat
	if by_mat.has(key) and by_mat[key] == value:
		return
	by_mat[key] = value
	uniform_writes += 1
	if mat is ShaderMaterial:
		(mat as ShaderMaterial).set_shader_parameter(key, value)
	elif mat is StandardMaterial3D and key == "albedo_color":
		(mat as StandardMaterial3D).albedo_color = value


## Uniform sky-object descriptors for the explorer stage (IV-C) and
## diagnostics, in the visible_sky_objects() shape plus tap aids:
## {id "constellation:Leo", kind, body_key, name_key (= voice_key),
## name_cs/name_lat/name_en, voice_key, dir (world, of the reference
## point), alt_deg, az_deg, ra_deg/dec_deg (equinox of date), epoch,
## ra_j2000_deg/dec_j2000_deg, visible (alt > 0 while the layer is
## active), radius_deg (angular radius for generous tap tolerance),
## selected, has_art}. Only descriptors above the horizon are returned
## (like the planets); while every mode is off -- or the layer is
## hidden -- the result is empty and the catalog is NOT loaded.
## The selection is included even outside the current catalog scope.
func constellation_descriptors() -> Array:
	var out: Array = []
	if catalog == null or not is_any_mode_on() or not _has_basis or _env_vis <= VISIBILITY_EPSILON:
		return out
	var prec := SkyMath.precession_matrix_j2000_to_date(_last_jd + SkyMath.TT_MINUS_UTC_SECONDS / 86400.0)
	var entries := catalog.filtered(scope)
	if selected_id != "" and catalog.has_entry(selected_id):
		var selected_entry: Dictionary = catalog.get_entry(selected_id)
		var already := false
		for entry in entries:
			if str(entry["id"]) == selected_id:
				already = true
		if not already:
			entries.append(selected_entry)
	for entry in entries:
		var ref_j2000: Vector3 = entry["ref_dir"]
		var dir: Vector3 = (_last_basis * ref_j2000).normalized()
		var altaz := SkyMath.world_dir_to_alt_az(dir)
		var alt_deg := rad_to_deg(altaz.x)
		if alt_deg <= 0.0:
			continue
		var ref_date: Vector3 = (prec * ref_j2000).normalized()
		var art: Dictionary = entry.get("art", {})
		out.append({
			"id": "constellation:%s" % str(entry["id"]),
			"kind": str(entry.get("kind", "constellation")),
			"body_key": str(entry["id"]),
			"name_key": str(entry.get("voice_key", "")),
			"name_cs": str(entry.get("name_cs", "")),
			"name_lat": str(entry.get("name_lat", "")),
			"name_en": str(entry.get("name_en", "")),
			"voice_key": str(entry.get("voice_key", "")),
			"ra_deg": fposmod(rad_to_deg(atan2(ref_date.y, ref_date.x)), 360.0),
			"dec_deg": rad_to_deg(asin(clampf(ref_date.z, -1.0, 1.0))),
			"epoch": "date",
			"ra_j2000_deg": fposmod(rad_to_deg(atan2(ref_j2000.y, ref_j2000.x)), 360.0),
			"dec_j2000_deg": rad_to_deg(asin(clampf(ref_j2000.z, -1.0, 1.0))),
			"alt_deg": alt_deg,
			"az_deg": rad_to_deg(altaz.y),
			"dir": dir,
			"vmag": 0.0,
			"visible": true,
			"radius_deg": rad_to_deg(float(entry.get("radius_rad", 0.0))),
			"selected": str(entry["id"]) == selected_id,
			"has_art": not art.is_empty(),
		})
	return out
