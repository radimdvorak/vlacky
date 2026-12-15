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

## Sphere factors mirror AstronomicalSky._place_bodies (Moon 0.98, Sun
## 0.985 of the same base radius): constellations sit just behind both
## discs and in front of the star sphere (factor 1.0), in BOTH
## renderers, so the Moon always covers lines/artwork.
const MOON_FACTOR := 0.98
const SUN_FACTOR := 0.985
const SPHERE_RADIUS_FACTOR_LINES := 0.995
const SPHERE_RADIUS_FACTOR_ART := 0.993
const STANDARD_MAX_RADIUS := 180.0
## Long segments are subdivided along the sphere (steps of at most this
## central angle) so a chord never sags in front of the Moon disc:
## review P2 #11.
const SEGMENT_MAX_RAD := 0.1745329252
## Gentle emphasis of the Big Dipper outline inside a boosted Velká
## medvědice (review P2 #9; multiplier on alpha and ribbon width).
const DIPPER_ALPHA_BOOST := 1.3
const DIPPER_WIDTH_BOOST := 1.3
const DEFAULT_RADIUS := 225.0
const VISIBILITY_EPSILON := 0.003
## Ribbon half-widths in object-space radians (the unit sphere scales by
## the node transform, so the angular width is radius-independent).
const LINE_HALF_WIDTH := 0.0011
const LINE_HALF_WIDTH_SELECTED := 0.0020
const LINE_ALPHA := 0.50
const LINE_ALPHA_THIN := 0.28
const LINE_ALPHA_SELECTED := 0.85
const LINE_ALPHA_HIGHLIGHTED := 0.68
const LINE_HALF_WIDTH_HIGHLIGHTED := 0.0016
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
## Full selection (lines + artwork boost; the explorer's constellation
## pick) and the gentler line highlight for a STAR picked inside a
## constellation (lines only, no artwork) -- review P2 #6.
var selected_id := ""
var highlighted_id := ""
## Steady-frame evidence (review P3 #14): incremented only when the
## shader lines key string is actually built (config changes and
## active fades), never in a steady frame.
var key_builds := 0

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
## Basis each standard art mesh was baked at: a mesh built between
## rebuild stamps rotates by its OWN basis delta, never the stamp's.
var _std_art_mesh_basis := {}
var _std_art_basis := Basis.IDENTITY
var _std_art_built := false
## Ids of the artwork set at the last standard rebuild, compared
## elementwise per frame (no key string is built in steady state).
var _std_art_ids: Array = []
var _fade_animating := false
## Shader-lines rebuild dirty flag (review P3 #14): set by every config
## setter that actually changes a value; consumed by _refresh_shader.
var _lines_dirty := true
## Cached shown sets (review P3 #14): the artwork set depends on basis
## altitude only at gate crossings, so it is recomputed at most once
## per JD minute bucket or on any config change -- steady frames reuse
## the very same arrays/dicts without allocating new ones.
var _art_set_key := ""
## Observer position the cached artwork set was computed for:
## panel lat/lon changes move the altitude gates, so they must
## invalidate the cache too (compared as floats, never formatted).
var _art_set_lat := INF
var _art_set_lon := INF
var _cached_art_entries: Array = []
var _tracked_cache := {}
var _tracked_lines_ref: Array = []
var _tracked_art_ref: Array = []
## Fading lines live in their own small mesh (IV-E reselect
## performance): the steady mesh holds every entry at full fade and is
## rebuilt only when the shown set, the selection or the set of fading
## entries changes; while a fade runs only the fading entries' ribbons
## are rebuilt per frame. Created on the first fade, never otherwise.
var lines_anim_instance: MeshInstance3D
var _lines_anim_active := false
var _line_plan_cache: Array = []
var _line_plan_key := ""
## Asynchronous artwork loading (IV-E reselect performance): at most
## one threaded request in flight, keyed by catalog id. A finished
## request whose entry is no longer shown is dropped (a cancelled
## selection never reveals its old picture). `snap` updates (tests,
## captures, time jumps) still load synchronously.
var _art_pending_id := ""
var _art_pending_path := ""
var _art_failed := {}
## Per-entry artwork reveal (0..1), started when the texture is ready,
## so a late texture fades in instead of popping at the lines' fade.
var _art_reveal := {}
var art_async_requests := 0
## One-shot art shader warm-up (explorer entry): a transparent
## one-triangle draw that compiles the artwork program before the
## first pick needs it; freed after it was drawn.
var _art_warm_instance: MeshInstance3D
var _art_warm_frames := 0
## Set once the warm-up was drawn; cleared only by a renderer switch.
var _art_warmed := false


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
	var next := mode if mode in ["off", "all", "selected"] else "off"
	if next != lines_mode:
		lines_mode = next
		_lines_dirty = true
		_art_set_key = ""


func set_art_mode(mode: String) -> void:
	var next := mode if mode in ["off", "selected", "all"] else "off"
	if next != art_mode:
		art_mode = next
		_art_set_key = ""


func set_style(value: String) -> void:
	var key := value.to_upper()
	var next := key if STYLE_PARAMS.has(key) else "B"
	if next != style:
		style = next


func set_catalog_scope(value: String) -> void:
	var next := value if value in ["kids", "full"] else "kids"
	if next != scope:
		scope = next
		_lines_dirty = true
		_art_set_key = ""


## Selects a constellation by IAU id (case-insensitive match against the
## catalog when loaded; "" or "none"/"off" clears). Selecting a new id
## restarts its appearance fade; re-selecting the same id is a no-op.
func set_selected(id: String) -> void:
	var key := id.strip_edges()
	if key == "" or key.to_lower() in ["none", "off"]:
		if selected_id != "":
			selected_id = ""
			_lines_dirty = true
			_art_set_key = ""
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
	_lines_dirty = true
	_art_set_key = ""
	_fades.erase(resolved)


## Highlights a constellation's LINES only (review P2 #6): the gentle
## boost for a star picked inside the constellation -- no artwork is
## shown or boosted for the highlighted entry. The boost applies in
## every lines mode (in "all" the highlighted figure stands out of
## the set; in "selected" it is drawn next to the selection). ""
## or "none"/"off" clears. Id resolution matches set_selected.
func set_highlighted(id: String) -> void:
	var key := id.strip_edges()
	if key == "" or key.to_lower() in ["none", "off"]:
		if highlighted_id != "":
			highlighted_id = ""
			_lines_dirty = true
		return
	var resolved := key
	if catalog != null and catalog.loaded:
		resolved = _resolve_id(key)
	if resolved == highlighted_id:
		return
	highlighted_id = resolved
	_lines_dirty = true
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
		# Resolve selection/highlight spellings once the catalog exists.
		if selected_id != "" and _resolve_id(selected_id) != selected_id:
			var resolved := _resolve_id(selected_id)
			_fades.erase(resolved)
			selected_id = resolved
			_lines_dirty = true
		if highlighted_id != "" and _resolve_id(highlighted_id) != highlighted_id:
			var resolved_hl := _resolve_id(highlighted_id)
			_fades.erase(resolved_hl)
			highlighted_id = resolved_hl
			_lines_dirty = true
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


## Artwork texture for one entry, cached while the entry stays shown;
## null when the entry has no artwork or its texture is not ready yet.
## `sync` (snap updates) loads at once; otherwise a threaded request is
## started when none is in flight and the texture arrives through
## _poll_art_load() on a later frame.
func _art_texture(entry: Dictionary, sync := true) -> Texture2D:
	var art: Dictionary = entry.get("art", {})
	if art.is_empty():
		return null
	var id := str(entry["id"])
	if _texture_cache.has(id):
		return _texture_cache[id]
	var path := "res://data/astronomy/" + str(art["file"])
	if sync:
		var texture: Texture2D
		if _art_pending_id == id:
			texture = _finish_art_load()
		else:
			texture = load(path) as Texture2D
		if texture != null:
			_texture_cache[id] = texture
			_art_failed.erase(id)
		return texture
	if _art_failed.has(id) or not _art_pending_id.is_empty():
		return null
	if ResourceLoader.load_threaded_request(path, "Texture2D") != OK:
		_art_failed[id] = true
		return null
	_art_pending_id = id
	_art_pending_path = path
	art_async_requests += 1
	return null


## Collects a finished threaded artwork load: cached when its entry is
## still shown (`wanted`), dropped otherwise. A request still in flight
## is left alone (never a second one, never a blocking wait).
func _poll_art_load(wanted: Dictionary) -> void:
	if _art_pending_id.is_empty():
		return
	if ResourceLoader.load_threaded_get_status(_art_pending_path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	var id := _art_pending_id
	var texture := _finish_art_load()
	if texture == null:
		_art_failed[id] = true
	elif wanted.has(id):
		_texture_cache[id] = texture


## Ends the pending request (blocking only while it is still loading:
## snap updates and teardown) and returns its texture or null.
func _finish_art_load() -> Texture2D:
	if _art_pending_id.is_empty():
		return null
	var path := _art_pending_path
	_art_pending_id = ""
	_art_pending_path = ""
	if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		return null
	return ResourceLoader.load_threaded_get(path) as Texture2D


## Id of the artwork whose threaded load is in flight ("" when none).
func pending_art_id() -> String:
	return _art_pending_id


## Blocks until the pending artwork request is done and caches it when
## its entry is still shown (tests and capture tooling only).
func finish_pending_art() -> void:
	if _art_pending_id.is_empty():
		return
	var wanted := {}
	for id in _shown_art_ids:
		wanted[str(id)] = true
	var id := _art_pending_id
	var texture := _finish_art_load()
	if texture == null:
		_art_failed[id] = true
	elif wanted.has(id) or _art_entry_wanted(id):
		_texture_cache[id] = texture


func _art_entry_wanted(id: String) -> bool:
	for entry in _cached_art_entries:
		if str((entry as Dictionary).get("id", "")) == id:
			return true
	return false


## Hidden layer: the pending artwork request is collected and dropped
## (the loader must not keep the texture). Collected at once when
## done; a request still loading is drained by a one-shot _process
## that switches itself off. Showing the layer again before that
## simply lets the regular update collect it.
func _drain_art_load() -> void:
	if _art_pending_id.is_empty():
		return
	if ResourceLoader.load_threaded_get_status(_art_pending_path) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		_finish_art_load()
		return
	set_process(true)


func _process(_delta: float) -> void:
	if not _art_pending_id.is_empty():
		var wanted := {}
		for id in _shown_art_ids:
			wanted[str(id)] = true
		_poll_art_load(wanted)
	if _art_pending_id.is_empty():
		set_process(false)


## Whether a hidden layer is still draining an artwork request.
func is_draining_art() -> bool:
	return is_processing() and not _art_pending_id.is_empty()


func _exit_tree() -> void:
	# A threaded request must be collected, or the loader keeps it.
	if not _art_pending_id.is_empty():
		_finish_art_load()


## Compiles the artwork program before the first pick needs it (the
## explorer calls this on entry): one transparent triangle drawn with
## the artwork shader for a couple of frames, then freed. Shader
## renderer only; the standard fallback has nothing to warm.
func warm_up_art() -> void:
	if renderer_kind != "shader" or _art_warm_instance != null or _art_warmed:
		return
	var shader := _load_shader(ART_SHADER_PATH)
	if shader == null:
		return
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("fade", 0.0)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0, 1, 0), Vector3(0.001, 1, 0), Vector3(0, 1, 0.001)])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_art_warm_instance = MeshInstance3D.new()
	_art_warm_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_art_warm_instance.extra_cull_margin = 16384.0
	_art_warm_instance.ignore_occlusion_culling = true
	_art_warm_instance.mesh = mesh
	_art_warm_instance.material_override = mat
	add_child(_art_warm_instance)
	_art_warm_frames = 3


## Counts the warm-up draw down and frees it (per layer frame).
func _tick_art_warm_up() -> void:
	if _art_warm_instance == null:
		return
	_art_warm_frames -= 1
	if _art_warm_frames <= 0:
		_art_warmed = true
		_free_art_warm_up()


func _free_art_warm_up() -> void:
	if _art_warm_instance != null:
		_art_warm_instance.queue_free()
		_art_warm_instance = null
	_art_warm_frames = 0


## Whether the artwork warm-up draw is in the tree (tests).
func art_warm_up_active() -> bool:
	return _art_warm_instance != null


## Whether the artwork shader was already warmed up (tests).
func art_warmed() -> bool:
	return _art_warmed


## Releases one pooled artwork instance completely (review P2 #10):
## hides it, drops its mesh and nulls the texture its material still
## references (shader `art_texture` / standard `albedo_texture`), and
## forgets the material's cached uniform values so the next texture
## assignment cannot be skipped as "already written".
func _release_instance(instance: MeshInstance3D) -> void:
	instance.visible = false
	instance.mesh = null
	var mat: Material = instance.material_override
	if mat is ShaderMaterial:
		_write_uniform(mat, "art_texture", null)
	elif mat is StandardMaterial3D:
		(mat as StandardMaterial3D).albedo_texture = null
	_uniform_cache.erase(instance.get_instance_id())
	# The material object itself may be shared with the cache key space
	# of other instances only through its own instance id (erased
	# above); also drop entries keyed by the material's id.
	if mat != null:
		_uniform_cache.erase(mat.get_instance_id())


## Drops cached artwork textures that are no longer shown. Instance
## materials that referenced them are nulled by _release_instance
## before this runs (sync release loop / hide_layer), so no material
## keeps an evicted texture alive.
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


## Shader-free lines material, mirroring the planet layer's standard
## material: unshaded additive vertex colours with TRANSPARENCY_ALPHA
## (so albedo alpha genuinely multiplies), depth testing on with depth
## writing off, priority 1 (with the planets, above the stars). The
## environment visibility x weather attenuation rides in
## albedo_color.a (review P1 #2), vertex alpha carries the baked
## extinction/fade/weight.
func _make_lines_standard_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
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
	# Processing only drains an artwork request left behind by
	# hide_layer() (one-shot, self-disabling; never a steady poll).
	set_process(false)


## Runtime switch (the owning sky syncs it, tests drive it). Existing
## meshes/materials are rebuilt on the next update; "off" hides all.
func set_renderer_kind(kind: String) -> void:
	renderer_kind = kind if kind in ["shader", "standard", "off"] else "shader"
	renderer_resolved = true
	_mat_valid = false
	_lines_built_key = ""
	_lines_dirty = true
	_std_lines_built = false
	_std_art_built = false
	_std_art_ids = []
	_std_art_meshes.clear()
	_std_art_mesh_basis.clear()
	_line_plan_key = ""
	_clear_lines_anim()
	_art_warmed = false
	if renderer_kind != "shader":
		_free_art_warm_up()
	if renderer_kind == "off":
		hide_layer()


## Hides every line/art instance and releases all cached textures and
## fades (the mode configuration itself is kept). Safe before any node
## exists (then it does nothing at all).
func hide_layer() -> void:
	_fades.clear()
	_shown_art_ids.clear()
	_texture_cache.clear()
	_art_reveal.clear()
	_art_failed.clear()
	_fade_animating = false
	_drain_art_load()
	if lines_instance != null:
		lines_instance.visible = false
		lines_instance.mesh = null
	_clear_lines_anim()
	_free_art_warm_up()
	for instance in _art_pool:
		_release_instance(instance as MeshInstance3D)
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
	if lines_mode != "off" and lines_anim_instance != null and lines_anim_instance.visible:
		return true
	if _art_warm_instance != null:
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
## scope filter). The highlighted entry (review P2 #6) is always drawn
## next to the selection in "selected" mode; in "all" mode it is part
## of the scope set already. Empty when lines are off.
func _lines_entries() -> Array:
	if lines_mode == "off" or catalog == null:
		return []
	if lines_mode == "selected":
		var out: Array = []
		if selected_id != "" and catalog.has_entry(selected_id):
			out.append(catalog.get_entry(selected_id))
		if highlighted_id != "" and highlighted_id != selected_id and catalog.has_entry(highlighted_id):
			out.append(catalog.get_entry(highlighted_id))
		return out
	return catalog.filtered(scope)


## Shared segment plan for both lines builders (review P2 #6/#9/#11):
## deduplicates segments by unordered HIP pair across entries (the Big
## Dipper's 7 segments are a subset of Velká medvědice's -- drawn once,
## never twice additively), tags each segment with its boost kind
## (0 normal, 1 highlighted, 2 selected -- independent of lines_mode)
## and flags the Dipper outline for its gentle extra emphasis when
## Velká medvědice itself is selected or highlighted. Each item:
## {a, b (J2000 dirs), thin, kind, fade, dipper}.
func _line_plan(entries: Array) -> Array:
	var plan: Array = []
	if entries.is_empty() or catalog == null:
		return plan
	var dipper_pairs := {}
	if catalog.has_entry("BDr"):
		var bdr: Dictionary = catalog.get_entry("BDr")
		for pair in _entry_hip_pairs(bdr):
			dipper_pairs[pair] = true
	var uma_boosted := selected_id == "UMa" or highlighted_id == "UMa"
	var emitted := {}
	for entry in entries:
		var id := str(entry["id"])
		var kind := 0
		if id == selected_id:
			kind = 2
		elif id == highlighted_id:
			kind = 1
		var fade := _fade_of(id)
		var vectors: PackedVector3Array = entry["vectors"]
		var lines: PackedInt32Array = entry["lines"]
		var thin: PackedByteArray = entry["thin"]
		var stars: Array = entry["stars"]
		for s in lines.size() / 2:
			var hip_a := int((stars[lines[2 * s]] as Dictionary)["hip"])
			var hip_b := int((stars[lines[2 * s + 1]] as Dictionary)["hip"])
			var pair_key := "%d:%d" % [mini(hip_a, hip_b), maxi(hip_a, hip_b)]
			if emitted.has(pair_key):
				continue
			emitted[pair_key] = true
			plan.append({
				"id": id,
				"a": vectors[lines[2 * s]],
				"b": vectors[lines[2 * s + 1]],
				"thin": thin[s] != 0,
				"kind": kind,
				"fade": fade,
				"dipper": id == "UMa" and uma_boosted and dipper_pairs.has(pair_key),
			})
	return plan


## Unordered HIP pair keys ("lo:hi") of one entry's segments.
static func _entry_hip_pairs(entry: Dictionary) -> Array:
	var out: Array = []
	var stars: Array = entry["stars"]
	var lines: PackedInt32Array = entry["lines"]
	for s in lines.size() / 2:
		var hip_a := int((stars[lines[2 * s]] as Dictionary)["hip"])
		var hip_b := int((stars[lines[2 * s + 1]] as Dictionary)["hip"])
		out.append("%d:%d" % [mini(hip_a, hip_b), maxi(hip_a, hip_b)])
	return out


## Points along the great-circle arc a->b in steps of at most
## SEGMENT_MAX_RAD (review P2 #11): endpoints plus interior slerp
## points, all on the unit sphere.
static func _subdivide_dirs(a: Vector3, b: Vector3) -> Array:
	var angle := a.angle_to(b)
	var steps := maxi(1, int(ceil(angle / SEGMENT_MAX_RAD)))
	if steps == 1:
		return [a, b]
	var points: Array = [a]
	for i in range(1, steps):
		points.append(a.slerp(b, float(i) / float(steps)))
	points.append(b)
	return points


## Per-kind ribbon appearance from a plan item (review P2 #6/#9).
static func _plan_appearance(item: Dictionary) -> Array:
	var kind := int(item["kind"])
	var tint := LINE_TINT
	var alpha := LINE_ALPHA
	var half_width := LINE_HALF_WIDTH
	if kind == 2:
		tint = LINE_TINT_SELECTED
		alpha = LINE_ALPHA_SELECTED
		half_width = LINE_HALF_WIDTH_SELECTED
	elif kind == 1:
		tint = LINE_TINT_SELECTED
		alpha = LINE_ALPHA_HIGHLIGHTED
		half_width = LINE_HALF_WIDTH_HIGHLIGHTED
	if bool(item["thin"]):
		alpha *= LINE_ALPHA_THIN / LINE_ALPHA
	if bool(item["dipper"]):
		alpha *= DIPPER_ALPHA_BOOST
		half_width *= DIPPER_WIDTH_BOOST
	return [tint, alpha * float(item["fade"]), half_width]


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

## Splits the cached segment plan into the steady part (entries at
## full fade) and the fading part, refreshing each item's fade. The
## plan itself (ownership, dedup, boost kinds) is rebuilt only when the
## shown set or the selection/highlight changes. `steady_key` changes
## exactly when the steady mesh content changes.
func _lines_split(lines_entries: Array) -> Dictionary:
	key_builds += 1
	var ids: Array = []
	for entry in lines_entries:
		ids.append(str(entry["id"]))
	var plan_key := "%s|%s|%s|%s|%s" % [lines_mode, scope, selected_id, highlighted_id, ",".join(ids)]
	if plan_key != _line_plan_key:
		_line_plan_cache = _line_plan(lines_entries)
		_line_plan_key = plan_key
	var fading: Array = []
	for id in ids:
		if _fade_of(id) < 1.0:
			fading.append(id)
	var fading_set := {}
	for id in fading:
		fading_set[id] = true
	var steady: Array = []
	var anim: Array = []
	for item in _line_plan_cache:
		var plan_item: Dictionary = item
		var id := str(plan_item["id"])
		plan_item["fade"] = _fade_of(id)
		if fading_set.has(id):
			anim.append(plan_item)
		else:
			steady.append(plan_item)
	return {"steady_key": plan_key + "#" + ",".join(fading), "steady": steady, "anim": anim}


## Drops the fading-lines mesh (fades done, layer hidden, renderer
## switch). The instance itself is kept for the next fade.
func _clear_lines_anim() -> void:
	_lines_anim_active = false
	if lines_anim_instance != null:
		lines_anim_instance.mesh = null
		lines_anim_instance.visible = false


## Installs this frame's fading-lines mesh (null clears it).
func _set_lines_anim_mesh(mesh: ArrayMesh, material: Material) -> void:
	if mesh == null or mesh.get_surface_count() == 0:
		_clear_lines_anim()
		return
	if lines_anim_instance == null:
		lines_anim_instance = MeshInstance3D.new()
		lines_anim_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lines_anim_instance.extra_cull_margin = 16384.0
		lines_anim_instance.ignore_occlusion_culling = true
		add_child(lines_anim_instance)
	lines_anim_instance.material_override = material
	lines_anim_instance.mesh = mesh
	_lines_anim_active = true


## Shader-path lines mesh: J2000 unit directions, one ribbon quad per
## segment (4 verts, 2 triangles), tint/weight in COLOR, from segment
## plan items (see _line_plan / _lines_split). One surface, one draw
## call per mesh.
func _build_shader_lines_mesh(items: Array) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var quad := 0
	for item in items:
		var plan_item: Dictionary = item
		var appearance := _plan_appearance(plan_item)
		var tint: Color = appearance[0]
		var alpha := float(appearance[1])
		var half_width := float(appearance[2])
		var color := Color(tint.r, tint.g, tint.b, alpha)
		var points := _subdivide_dirs(plan_item["a"], plan_item["b"])
		for i in points.size() - 1:
			var a: Vector3 = points[i]
			var b: Vector3 = points[i + 1]
			var mid := (a + b).normalized()
			var side := (b - a).cross(mid)
			if side.length_squared() < 1e-12:
				continue
			side = side.normalized() * half_width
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
## vertex alpha. One surface, one draw call. Takes segment plan items.
func _build_standard_lines_mesh(items: Array, basis: Basis, radius: float) -> ArrayMesh:
	const GUARD := 0.012
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var quad := 0
	var guard_y := GUARD * radius
	for item in items:
		var plan_item: Dictionary = item
		var appearance := _plan_appearance(plan_item)
		var tint: Color = appearance[0]
		var base_alpha := float(appearance[1])
		var half_width := float(appearance[2])
		var points := _subdivide_dirs(plan_item["a"], plan_item["b"])
		for i in points.size() - 1:
			var pa: Vector3 = (basis * (points[i] as Vector3)).normalized() * radius
			var pb: Vector3 = (basis * (points[i + 1] as Vector3)).normalized() * radius
			# Clip the sub-segment against y >= guard (positions
			# renormalized back onto the sphere after the intersection).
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
			var alpha_a := base_alpha * _horizon_extinction(ca.y / radius)
			var alpha_b := base_alpha * _horizon_extinction(cb.y / radius)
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
		if existing != null:
			_uniform_cache.erase(existing.get_instance_id())
		var mat := ShaderMaterial.new()
		mat.shader = _load_shader(ART_SHADER_PATH)
		mat.render_priority = 0
		instance.material_override = mat
		return mat
	if existing is StandardMaterial3D:
		return existing
	if existing != null:
		_uniform_cache.erase(existing.get_instance_id())
	var std := StandardMaterial3D.new()
	std.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	std.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	std.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	std.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	std.cull_mode = BaseMaterial3D.CULL_DISABLED
	std.vertex_color_use_as_albedo = true
	std.vertex_color_is_srgb = false
	# render_priority 0 on purpose (review P3 round 2): in the
	# standard path the Moon (priority 2, AstronomicalSky) always
	# draws OVER constellation artwork, whatever the distances --
	# the baked meshes sit at one fixed radius, so distance cannot
	# order them; priority alone decides. Lines sit at 1.
	std.render_priority = 0
	instance.material_override = std
	return std


## Cached artwork shown set (review P3 #14): recomputed only when the
## config key changes, the JD minute bucket rolls over (altitude-gate
## crossings are minute-scale events) or the observer position moved
## (review P2 #2 -- lat/lon compared as floats, nothing formatted per
## frame); steady frames reuse the array.
func _art_entries(basis: Basis, jd_utc: float, lat_deg: float, lon_deg: float) -> Array:
	var bucket := int(floor(jd_utc * 1440.0))
	var key := "%s|%s|%s|%d" % [art_mode, scope, selected_id, bucket]
	if key == _art_set_key and lat_deg == _art_set_lat and lon_deg == _art_set_lon:
		return _cached_art_entries
	var computed := _compute_art_entries(basis)
	_cached_art_entries = computed
	_art_set_key = key
	_art_set_lat = lat_deg
	_art_set_lon = lon_deg
	return computed


## Artwork entries to show now: the selection in "selected" mode, or
## every scope entry with artwork whose reference direction clears the
## altitude gate in "all" mode (its texture loads only then).
func _compute_art_entries(basis: Basis) -> Array:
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
## (lazy, asynchronous outside snap), meshes and per-instance
## style/fade uniforms; releases instances and textures of entries that
## left the set. An entry waiting for its texture gets no instance yet
## (its lines react at once; only the picture lights up later, via the
## reveal fade). Returns the shown ids in display order.
func _sync_art_instances(shown_entries: Array, basis: Basis, center: Vector3, radius: float, snap: bool, delta := 0.0) -> Array:
	var wanted := {}
	var order: Array = []
	for entry in shown_entries:
		wanted[str(entry["id"])] = entry
		order.append(str(entry["id"]))
	# The regular update takes over from a hide_layer() drain.
	if is_processing():
		set_process(false)
	_poll_art_load(wanted)
	# Fast path (review P3 #14): unchanged shown set -- no instance
	# releases, no texture evictions, only the uniform refresh below
	# (environment style/fade values still ride the cached writes).
	var set_unchanged := order == _shown_art_ids and _art_active.size() == order.size()
	if not set_unchanged:
		# Release instances whose entry left the shown set (textures
		# nulled on their materials before eviction, review P2 #10).
		for id in _art_active.keys():
			if not wanted.has(id):
				_release_instance(_art_pool[_art_active[id]] as MeshInstance3D)
				_art_active.erase(id)
		for id in _art_reveal.keys():
			if not wanted.has(id):
				_art_reveal.erase(id)
		_evict_textures(order)
	var params := style_params(style)
	var tint_edge: Color = params["tint"]
	var base_intensity := float(params["intensity"])
	# Environment factor shared with the shader uniforms (visibility x
	# cloud attenuation), review P1 #2: identical dimming both paths.
	var env_factor := _env_vis * _weather_att
	for id in order:
		var entry: Dictionary = wanted[id]
		# The selection fade starts with the pick, not with the texture
		# (registered at 0 here like the lines builders do).
		var line_fade := _fade_of(id)
		var texture := _art_texture(entry, snap)
		if texture == null:
			continue
		if not _art_active.has(id):
			var instance := _pool_instance()
			_art_active[id] = _art_pool.find(instance)
		var instance2: MeshInstance3D = _art_pool[_art_active[id]]
		# Exactly ONE boost: intensity carries SELECTED_BOOST, tint
		# stays the plain style tint (review P2 #7 -- shader and
		# standard then produce the identical brightness).
		var intensity := base_intensity * (SELECTED_BOOST if id == selected_id else 1.0)
		# The picture never runs ahead of its lines' fade, and a texture
		# that arrived late fades in from its own start (no pop).
		var reveal := 1.0
		if not snap:
			reveal = minf(1.0, float(_art_reveal.get(id, 0.0)) + maxf(delta, 0.0) * FADE_PER_SECOND)
		_art_reveal[id] = reveal
		var fade := minf(line_fade, reveal)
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
			_write_uniform(mat, "tint", Vector3(tint_edge.r, tint_edge.g, tint_edge.b))
			instance2.transform = Transform3D.IDENTITY
		else:
			var std_mesh: ArrayMesh = _std_art_meshes.get(id)
			if std_mesh == null:
				std_mesh = _build_standard_art_mesh(entry, basis, minf(STANDARD_MAX_RADIUS, radius) * SPHERE_RADIUS_FACTOR_ART)
				_std_art_meshes[id] = std_mesh
				_std_art_mesh_basis[id] = basis
				art_rebuilds += 1
			instance2.mesh = std_mesh if std_mesh.get_surface_count() > 0 else null
			var std_mat := _art_material(instance2) as StandardMaterial3D
			std_mat.albedo_texture = texture
			_write_uniform(std_mat, "albedo_color", Color(
				tint_edge.r * intensity * fade * env_factor,
				tint_edge.g * intensity * fade * env_factor,
				tint_edge.b * intensity * fade * env_factor, 1.0))
			# Rotate by THIS mesh's own bake basis (review P3): a mesh
			# built between rebuild stamps must not inherit the
			# stamp basis delta on top of its baked positions.
			var mesh_basis: Basis = _std_art_mesh_basis.get(id, _std_art_basis)
			if _std_art_built and _rotation_angle(basis * mesh_basis.inverse()) <= MAX_DELTA_RAD:
				instance2.transform = Transform3D(basis * mesh_basis.inverse(), center)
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
	var art_entries := _art_entries(basis, jd_utc, lat_deg, lon_deg)
	# Track fades only for entries drawn by at least one mode; drop the
	# rest so a re-appearance fades in again. The tracked dict is
	# reused while both entry sets are unchanged (review P3 #14).
	var tracked: Dictionary
	if lines_entries == _tracked_lines_ref and art_entries == _tracked_art_ref:
		tracked = _tracked_cache
	else:
		tracked = {}
		for entry in lines_entries:
			tracked[str(entry["id"])] = true
		for entry in art_entries:
			tracked[str(entry["id"])] = true
		_tracked_cache = tracked
		_tracked_lines_ref = lines_entries
		_tracked_art_ref = art_entries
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
	if renderer_kind == "standard":
		# Rebuild decisions BEFORE the artwork sync (review P1 #2):
		# lines and artwork stamps are independent, so artwork rotates
		# and rebuilds even with the lines switched off, and this
		# frame's sync already sees the fresh basis-stamped meshes.
		_std_maybe_rebuild(lines_entries, art_entries, basis, radius, snap, animating)
	var shown_art := _sync_art_instances(art_entries, basis, center, radius, snap, delta)
	_shown_art_ids = shown_art
	_tick_art_warm_up()
	if renderer_kind == "shader":
		_refresh_shader(lines_entries, basis, center, radius, snap, animating)
	else:
		_refresh_standard(lines_entries, basis, center, snap, animating)
	visible = _draws_anything()


## Shader-path frame: object-space lines under the sidereal Basis.
## The rebuild key string is built ONLY on config changes (dirty
## flag) or while a fade animates (review P3 #14); a steady frame
## reuses the mesh and spends zero string/dictionary allocations.
func _refresh_shader(lines_entries: Array, basis: Basis, center: Vector3, radius: float, snap: bool, animating: bool) -> void:
	_ensure_lines_shader()
	if animating or _lines_dirty or _lines_anim_active:
		# Steady mesh only when its content changes; the fading entries
		# (usually just the new pick) rebuild per frame in their own
		# small mesh -- no full rebuild per fade frame.
		var split := _lines_split(lines_entries)
		var key := str(split["steady_key"])
		if key != _lines_built_key:
			_lines_mesh = _build_shader_lines_mesh(split["steady"])
			lines_rebuilds += 1
			_lines_built_key = key
		var anim_items: Array = split["anim"]
		_set_lines_anim_mesh(_build_shader_lines_mesh(anim_items) if not anim_items.is_empty() else null, lines_material)
		_lines_dirty = false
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
	if lines_anim_instance != null:
		lines_anim_instance.transform = Transform3D.IDENTITY
		lines_anim_instance.visible = _lines_anim_active and _env_vis > VISIBILITY_EPSILON
	if not _mat_valid or _mat_vis != _env_vis or _mat_weather != _weather_att:
		_write_uniform(lines_material, "visibility", _env_vis)
		_write_uniform(lines_material, "cloud_attenuation", _weather_att)
		_mat_vis = _env_vis
		_mat_weather = _weather_att
		_mat_valid = true


## Standard-path rebuild decisions (review P1 #2), taken BEFORE the
## artwork sync and independent for lines and artwork: the lines stamp
## follows lines visibility/fades, the artwork stamp follows the
## artwork shown set -- with the lines switched off the artwork still
## stamps, rotates by basis delta and rebuilds on the throttle.
## Config changes arrive via the setters' dirty flag; movement rebuilds
## are throttled to 250 ms and need >= 0.25 deg drift. Key strings are
## built only when a precondition already fired (steady frames inside
## the throttle window build none).
func _std_maybe_rebuild(lines_entries: Array, art_entries: Array, basis: Basis, radius: float, snap_flag: bool, animating: bool) -> void:
	_ensure_lines_standard()
	var now := Time.get_ticks_msec()
	var throttle_ok := now - _std_last_rebuild_msec >= REBUILD_MIN_INTERVAL_MSEC
	var std_radius: float = minf(STANDARD_MAX_RADIUS, radius) * SPHERE_RADIUS_FACTOR_LINES
	# --- lines stamp ---
	if not lines_entries.is_empty():
		var lines_due := snap_flag or _lines_dirty or not _std_lines_built \
			or absf(std_radius - _std_lines_radius) > 0.5
		if not lines_due and throttle_ok and _std_lines_built:
			lines_due = _rotation_angle(basis * _std_lines_basis.inverse()) >= 0.0043633233
		if lines_due or animating or _lines_anim_active:
			# Same split as the shader path: the steady world-space
			# mesh rebuilds on config/rotation stamps and when the set
			# of fading entries changes; the fading entries alone are
			# baked per frame at the current basis.
			var split := _lines_split(lines_entries)
			var key := str(split["steady_key"])
			if lines_due or key != _std_lines_key:
				_std_lines_key = key
				lines_instance.mesh = _build_standard_lines_mesh(split["steady"], basis, std_radius)
				lines_rebuilds += 1
				_std_last_rebuild_msec = now
				_std_lines_built = true
				_std_lines_basis = basis
				_std_lines_radius = std_radius
				_lines_dirty = false
			var anim_items: Array = split["anim"]
			_set_lines_anim_mesh(_build_standard_lines_mesh(anim_items, basis, std_radius) if not anim_items.is_empty() else null, lines_standard_material)
	elif _lines_anim_active:
		_clear_lines_anim()
	# --- artwork stamp (independent of the lines) ---
	if not art_entries.is_empty():
		var art_due := snap_flag or not _std_art_built
		if not art_due and throttle_ok:
			# Elementwise id comparison against the last rebuild:
			# no key string is formatted in steady state (review
			# P3 round 2 -- the throttle window stays open forever
			# at a frozen instant, and the old code joined a key
			# every frame there).
			if art_entries.size() != _std_art_ids.size():
				art_due = true
			else:
				for i in art_entries.size():
					if str((art_entries[i] as Dictionary).get("id", "")) != str(_std_art_ids[i]):
						art_due = true
						break
			if not art_due:
				art_due = _rotation_angle(basis * _std_art_basis.inverse()) >= 0.0043633233
		if art_due:
			key_builds += 1
			var art_ids_now: Array = []
			for entry in art_entries:
				art_ids_now.append(str(entry["id"]))
			_std_art_ids = art_ids_now
			_std_art_meshes.clear()
			_std_art_mesh_basis.clear()
			_std_art_basis = basis
			_std_art_built = true
			_std_last_rebuild_msec = now


## Standard-path frame (post-rebuild-decision): places the lines
## instance, applies the environment dimming to the lines material
## (review P1 #2 -- the same _env_vis x weather factor the shader
## uniforms carry) and rotates by the basis delta between rebuilds.
func _refresh_standard(lines_entries: Array, basis: Basis, center: Vector3, snap_flag: bool, animating: bool) -> void:
	transform = Transform3D.IDENTITY
	_write_uniform(lines_standard_material, "albedo_color",
		Color(1, 1, 1, _env_vis * _weather_att))
	lines_instance.material_override = lines_standard_material
	if _std_lines_built and _rotation_angle(basis * _std_lines_basis.inverse()) <= MAX_DELTA_RAD:
		lines_instance.transform = Transform3D(basis * _std_lines_basis.inverse(), center)
	else:
		lines_instance.transform = Transform3D(Basis.IDENTITY, center)
	var shown := not lines_entries.is_empty() and _std_lines_built and lines_instance.mesh != null
	lines_instance.visible = shown
	if lines_anim_instance != null:
		# Baked per frame at the current basis: no rotation delta.
		lines_anim_instance.transform = Transform3D(Basis.IDENTITY, center)
		lines_anim_instance.visible = _lines_anim_active and not lines_entries.is_empty()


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
			# filtered() returns the cached array -- duplicate before
			# appending so the cache is never mutated (review P3 #14).
			entries = entries.duplicate()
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
			"highlighted": str(entry["id"]) == highlighted_id,
			"has_art": not art.is_empty(),
		})
	return out
