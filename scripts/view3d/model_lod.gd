extends RefCounted
const RoadKind := preload("res://scripts/road_kind.gd")
## Shared meshes, stable gameplay anchors and three spatial foliage batches.
const NEAR := 160.0
const MEDIUM := 60.0
const HLOD := preload("res://scripts/view3d/forest_hlod.gd")
const CharacterModels := preload("res://scripts/view3d/character_models.gd")
const PersonLooks := preload("res://scripts/person_looks.gd")
const PersonOutfits := preload("res://scripts/person_outfits.gd")
const PersonLookAssign := preload("res://scripts/person_look_assign.gd")
const RenderOptions := preload("res://scripts/view3d/render_options.gd")
const PersonWalk := preload("res://scripts/view3d/person_walk.gd")
const RoadVehicleModels := preload("res://scripts/view3d/road_vehicle_models.gd")
const LONG_WHEEL := Vector3(RoadVehicleModels.AXLE_X, RoadVehicleModels.AXLE_Y, RoadVehicleModels.WHEEL_Z)
const CHARACTER_NEAR := 70.0
const CHARACTER_MEDIUM := 25.0
var view
var _fallback_options: RenderOptions = RenderOptions.gameplay()
var bases := {}
var atlas_material: StandardMaterial3D
var templates := {}
## Person shapes: geometry + colour recipe once per look x LOD x dress.
var shapes := {}
## Per-dress readiness: one PackedByteArray per dress state (a fixed array of
## STATES.size() + 1, preallocated so the per-frame path never resizes it), one
## byte per look with bit `lod` set once that shape exists. A byte per look (not
## one shared int) keeps working when the append-only catalogue grows past 21
## looks. Kept beside `shapes` so the per-frame preparation never allocates.
var _ready_masks: Array = []


## The dresses preparation currently serves: shapes and variants are retained
## for the current and the previous dress only (see `_prune_seasonal_shapes`).
var _current_dress := -1
var _previous_dress := 0
## Normalized dress per look for the dress of the last preparation request,
## recomputed only when that dress changes. The warm per-frame path reads the
## table instead of normalizing the dress for every person on every sync.
var _dress_table: Array = []
var _dress_table_dress := -999
## Dresses still on screen per look (normalized), reported by the view before
## each preparation pass. Retention keeps the current and previous dress plus
## these: pruning a dress a live figure still wears would force a synchronous
## shape build when that figure only changes LOD. Cleared by the view as soon
## as the last wearer has swapped, so the cache stays bounded.
var _displayed_by_look: Dictionary = {}


## Records the normalized dress each look currently displays (see _displayed_by_look).
func set_displayed_dresses(by_look: Dictionary) -> void:
	_displayed_by_look = by_look


func _init() -> void:
	_ready_masks = _fresh_masks()


## Fresh readiness masks for every valid dress state (0..6).
func _fresh_masks() -> Array:
	var masks: Array = []
	for i in PersonOutfits.DRESS_SEASONAL_SUMMER + 1:
		masks.append(PackedByteArray())
	return masks
## Colour variants are lazy and bounded; an arbitrary clothes colour from an old or
## imported world must not grow the cache without a limit.
const PERSON_VARIANT_LIMIT := 540
var person_variant_limit := PERSON_VARIANT_LIMIT
var _variant_uses := {}
var _variant_clock := 0
var cache_evictions := 0
var world_cache_releases := 0
var shapes_built := 0
## The C/D display mode the cached person templates were built for.
var _built_variant_serial := 0
## The walk-pilot switch the cached shapes were built for: the UV2 attribute
## is baked into a shape only while the switch is on, so toggling it drops
## the shapes (rebuilt lazily) together with the colour variants.
var _built_walk := false
## The VI-C animal walk switch the cached animal templates were built
## for (UV2 part attribute on LOD 0/1 while on); a toggle drops the
## animal templates like the person walk toggle drops person shapes.
var _built_animal_walk := false
var variants_built := 0
var shape_ms := 0.0
var variant_ms := 0.0
var groves: Array = []
var next_update := 0
## Completed LOD passes (diagnostics/tests and the balloon
## height gate in SkyExplorer): incremented once per pass that
## ran to completion - grove switches and thin-batch instance
## counts are final only from that moment.
var passes_completed := 0
## Aktualizace hájů po částech: každý snímek nejvýš slice_us mikrosekund, aby se
## práce (na A7 ≈ 48 ms najednou každých 250 ms) nesložila do jednoho dlouhého snímku.
## `force` (skok kamery) jen začne nový průchod hned, části zůstávají.
var sliced := true
var slice_us := 4000
var _cursor := 0
var _acc := [0, 0, 0]
## A forced pass rewrites every grove until it completes, also across its slices.
var _forced := false
## The camera and switches of the last completed grove pass. While they hold, a new tick
## only refreshes characters and vehicles; the groves and thin batches stay untouched.
var _pass_valid := false
var _pass_camera := Vector3.INF
var _pass_basis := Basis()
var _pass_fov := -1.0
var _pass_height := -1.0
var _pass_hlod_distance := 0.0
var _pass_hlod_hysteresis := 0.0
var _pass_far_thin := 0.0
var _pass_groves := -1
## State at the start of the pass currently being sliced. A pass may only be
## remembered when the camera and switches were the same on every slice.
var _start_camera := Vector3.INF
var _start_basis := Basis()
var _start_fov := -1.0
var _start_height := -1.0
var _start_hlod_distance := 0.0
var _start_hlod_hysteresis := 0.0
var _start_far_thin := 0.0
var _start_groves := -1
var _pass_dirty := false
## Groves changed in place since the last update (a growing bed). They are rewritten
## on their own without invalidating the completed pass of all other groves.
var _dirty_groves: Array = []
## Diagnostics: the full per-tree path can be compared with the far-grove shortcut.
var far_grove_shortcut := true
var grove_updates := 0
var far_grove_shortcuts := 0
## Batches of trees that are not level-of-detail groves (trunks, cones) and can show fewer trees far away.
var thin_batches: Array = []
var levels := [0, 0, 0]
var changes := 0
## CPU spent building the merged far canopy and how many groves have switched to it.
var hlod_build_ms := 0.0
## CPU of the whole far-canopy attachment per rebuild; the difference to `hlod_build_ms`
## is the per-tree bookkeeping around the meshes.
var hlod_attach_ms := 0.0
var hlod_switches := 0
## Built canopy meshes by grove chunk. A rebuild with unchanged trees reuses the mesh;
## the scenery clears this together with its region cache for a genuinely cold build.
var hlod_cache: Dictionary = {}
var hlod_cache_hits := 0
var hlod_cache_misses := 0
var hlod_cache_clears := 0
var _hlod_used: Dictionary = {}
## Trees drawn as real models and groves drawn as a far canopy in the last finished pass:
## a density check for the zoom across the switching distance.
var drawn_trees := 0
var drawn_hlod := 0
var _acc_trees := [0, 0, 0]
var _hlod_winter_materials: Dictionary = {}
var _glass: Dictionary = {}

var animal_templates: Dictionary = {}
const AnimalModel := preload("res://scripts/view3d/animal_model.gd")
const ANIMAL_HEIGHTS := {"rabbit": 0.62, "cat": 0.50, "dog": 0.47, "turtle": 0.20, "deer": 0.54}


class Character extends Node3D:
	var nominal_height: float
	var animal_levels: Array[Dictionary] = []

func _options() -> RenderOptions:
	var opts = view.get("options") if view != null else null
	return opts if opts != null else _fallback_options


func configure(renderer) -> void:
	view = renderer
	_cursor = 0
	_acc = [0, 0, 0]
	_forced = false
	_pass_valid = false
	_pass_dirty = false
	hlod_build_ms = 0.0
	hlod_attach_ms = 0.0
	hlod_switches = 0

## Forgets the built canopies. Called when the scenery's region cache is cold, so a
## benchmark of a cold build does not silently reuse old meshes.
func clear_hlod_cache() -> void:
	hlod_cache.clear()
	hlod_cache_clears += 1

func reset_hlod_metrics() -> void:
	hlod_cache_hits = 0
	hlod_cache_misses = 0
	_hlod_used.clear()

## Drops meshes of chunks that the last build did not attach, so deleted groves do not
## stay in memory.
func prune_hlod_cache() -> void:
	for chunk in hlod_cache.keys():
		if not _hlod_used.has(chunk): hlod_cache.erase(chunk)

## Any change to a grove or a batch means the completed pass and its counters no longer
## describe the scene. The next update must run, even with a still camera.
func mark_dirty() -> void:
	_pass_valid = false
	_pass_dirty = true
	next_update = 0

## A caller changed a grove in place (a growing garden bed): queue only that grove for a
## rewrite and recompute its decision-point bounds. The completed camera pass stays valid;
## the next update writes this grove without walking all the others.
func invalidate_grove(grove: Dictionary) -> void:
	for entry in grove.entries: entry.lod = -1
	_refresh_grove(grove)
	if not grove.get("dirty", false):
		grove["dirty"] = true
		_dirty_groves.append(grove)

## Empties the groves of a rebuild; the next scene build fills them again.
func clear() -> void:
	groves.clear()
	_dirty_groves.clear()
	mark_dirty()

## `dress` < 0 reads the view's current clothing state (its season plus Christmas
## flag through `person_outfits.gd`); 0 and 1 are the legacy plain/Christmas-cap
## dresses, so older callers passing a cap bool as 0/1 keep working.
func mesh(kind: String, color: Color, lod: int, look := 0, dress := -1) -> Dictionary:
	if kind in ANIMAL_HEIGHTS: return _animal_mesh(kind, lod)
	return _base_mesh(kind, color, lod, look, dress)


func _animal_mesh(kind: String, lod: int) -> Dictionary:
	_sync_animal_walk()
	var key := [kind, lod]
	if not animal_templates.has(key):
		var part := AnimalModel.new().build(view, kind, lod, _built_animal_walk)
		animal_templates[key] = {"mesh": part.mesh, "material": part.material_override}
		part.free()
	return animal_templates[key]


## Drops the animal templates (and their rigid derived entries) when
## the animal walk switch changed since they were built, so the next
## build matches the switch exactly like the person walk toggle.
func _sync_animal_walk() -> void:
	var walk_now := _animal_walk_on()
	if walk_now != _built_animal_walk:
		_built_animal_walk = walk_now
		for key in animal_templates.keys():
			_release_rigid_for_mesh(animal_templates[key].mesh)
		animal_templates.clear()


## The view's season for the dress derivation; views without the new field (older
## test doubles) read as summer, where the legacy dresses ignore the season anyway.
func _view_season() -> String:
	if view == null:
		return "summer"
	var value = view.get("season")
	return String(value) if value != null else "summer"


func _base_mesh(kind: String, color: Color, lod: int, look: int, dress: int) -> Dictionary:
	if kind == "snowman": color = Color.WHITE  # One fixed coat, independent of the person's colour.
	# A person dresses for the view's season and Christmas state: its own template
	# per look. `_head` passes the dress stored on the node so a model never changes
	# its appearance while the sliced shape preparation is still running. The dress
	# is normalized here, at the cache entrance: out-of-range states and seasonal
	# states of looks without an outfit share the legacy plain/Christmas keys.
	var person_look: int = PersonLooks.normalize(look) if kind == "person" else 0
	var person_dress: int = 0
	if kind == "person":
		var raw_dress: int = dress if dress >= 0 else PersonOutfits.dress_for(_view_season(), view.christmas if view != null else false)
		person_dress = PersonOutfits.normalize_dress(person_look, raw_dress)
	var cap: bool = kind == "person" and PersonOutfits.is_christmas_dress(person_dress)
	var silhouette_key: float = _options().silhouette if kind == "tree" and lod > 0 else 0.0
	# Saved JSON numbers are floats: quantise a person's colour key so tiny noise
	# cannot create a duplicate variant; the rendered variant keeps the given colour.
	var key_color := _person_key_colour(color) if kind == "person" else color
	var key := [kind, key_color, lod, person_dress if kind == "person" else 0, silhouette_key]
	if kind == "person":
		# A C/D display mode change drops the templates of the previous mode.
		_sync_variant()
	# Only people carry a look; the snowman keeps one look.
	if kind == "person": key.append(person_look)
	if kind in RoadKind.LONG: key.append(_view_season() == "winter")  # Snow on the roof.
	if kind in ["person", "snowman"]:
		if kind == "person":
			if not templates.has(key):
				var shape_key := [person_look, lod, person_dress]
				var shape = shapes.get(shape_key)
				if shape == null:
					var shape_started := Time.get_ticks_usec()
					shape = CharacterModels.new().person_shape(view, lod, person_dress, person_look)
					shape_ms += (Time.get_ticks_usec() - shape_started) / 1000.0
					shapes[shape_key] = shape
					shapes_built += 1
				_mark_shape(person_look, lod, person_dress)
				var variant_started := Time.get_ticks_usec()
				# The template always carries the plain vertex material; the
				# walk material (with its per-instance uniform slots) is only
				# put on instances actually walking, by the view's helper, so a
				# standing crowd reserves no instance-uniform slots. The mesh
				# gains the UV2 walk attribute while the pilot switch is on.
				var walk_on := _walk_on() and lod < 2
				var built: ArrayMesh = shape.variant(color, walk_on)
				var entry := {"mesh": built, "material": view.vertex_material()}
				templates[key] = entry
				variant_ms += (Time.get_ticks_usec() - variant_started) / 1000.0
				variants_built += 1
				_touch_variant(key)
				return entry
			var cached: Dictionary = templates[key]
			_touch_variant(key)
			return cached
		if not templates.has(key):
			var model: Node3D = CharacterModels.new().build(view, kind, color, lod, 1 if cap else 0, person_look)
			view.pack_meshes(model)
			var part: MeshInstance3D = model.get_child(0)
			templates[key] = {"mesh": part.mesh, "material": part.material_override}
			view.payload_root.remove_child(model)
			model.queue_free()
		return templates[key]
	if kind in RoadKind.LONG:
		if not templates.has(key):
			templates[key] = _packed_template(view.actors.road_vehicle(view, {"kind": kind, "color": color}, lod))
		return templates[key]
	if not templates.has(key):
		var base_key := [kind, lod]
		if not bases.has(base_key): bases[base_key] = load("res://assets/models/painted/%s-lod%d.res" % [kind, lod])
		var source: ArrayMesh = bases[base_key]
		if atlas_material == null:
			atlas_material = source.surface_get_material(0).duplicate()
			if view.shadow_compatibility: view.ShadowCompatibility.configure_opaque(atlas_material)
		var result: ArrayMesh = source
		if silhouette_key > 0.0:
			result = _widened(source, load("res://assets/models/painted/tree-lod0.res"), silhouette_key)
		if kind != "tree":
			var arrays: Array = source.surface_get_arrays(0)
			var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR].duplicate()
			# Pure white in the baked source marks the player's paint colour only.
			for i in colors.size():
				if colors[i].is_equal_approx(Color.WHITE): colors[i] = color
			arrays[Mesh.ARRAY_COLOR] = colors
			result = ArrayMesh.new()
			result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		templates[key] = {"mesh": result, "material": atlas_material}
	return templates[key]

## Packs a road vehicle model into one shared mesh and drops the model.
func _packed_template(model: Node3D) -> Dictionary:
	view.pack_meshes(model)
	var part: MeshInstance3D = model.get_child(0)
	var template := {"mesh": part.mesh, "material": part.material_override}
	view.vehicle_root.remove_child(model)
	model.queue_free()
	return template


## The bus body with an open doorway. Built when a bus first opens its doors,
## never while a world loads; the far level has no open variant.
func bus_open_mesh(color: Color, lod: int, steerable := false) -> Dictionary:
	lod = clampi(lod, 0, 1)
	var key := ["bus_open_steer" if steerable else "bus_open", color, lod, _view_season() == "winter"]
	if not templates.has(key): templates[key] = _packed_template(view.actors.bus_open(view, color, lod, steerable))
	return templates[key]


## One leaf of the bus door (-1 rear, +1 front), as lazy as the open body.
func bus_door_leaf_mesh(color: Color, lod: int, leaf_side: float) -> Dictionary:
	lod = clampi(lod, 0, 1)
	var key := ["bus_door", leaf_side, color, lod]
	if not templates.has(key): templates[key] = _packed_template(view.actors.bus_door_leaf(view, color, lod, leaf_side))
	return templates[key]


## Plug-sliding leaves: first out of the wall, then apart along it.
const DOOR_OUT := 0.018
const DOOR_SLIDE := 0.105


static func bus_leaf_offset(leaf_side: float, progress: float) -> Vector3:
	return Vector3(leaf_side * DOOR_SLIDE * smoothstep(0.18, 1.0, progress), 0.0, DOOR_OUT * smoothstep(0.0, 0.30, progress))


## Shows the doors of a live bus at `progress` (0 closed, 1 open). A bus that
## never opened them has no leaves, and a closed or far bus is its plain mesh.
func set_bus_doors(model: Node3D, color: Color, progress: float) -> void:
	model.set_meta("door_progress", progress)
	model.set_meta("door_color", color)
	_refresh_live_parts(model)


## The body and the moving parts of a vehicle whose doors or front wheels are live.
## Everything else, the far level included, is the plain mesh in one draw call.
func _refresh_live_parts(model: Node3D) -> void:
	var level: int = model.get_meta("lod_level", 0)  # Without LOD models: always the full one.
	var progress: float = model.get_meta("door_progress", 0.0)
	var open := progress > 0.0 and level < 2
	var steer: bool = model.get_meta("steer_on", false) and level < 2
	_refresh_live_body(model, level, open, steer)
	if open or model.has_meta("door_leaves"): _refresh_door_leaves(model, progress, level if open else -1)
	if steer or model.has_meta("steer_wheels"): _refresh_front_wheels(model, level if steer else -1)


func _refresh_live_body(model: Node3D, level: int, open: bool, steer: bool) -> void:
	var body: MeshInstance3D = model.get_child(0)
	var baked := model.has_meta("lod_color")
	var kind: String = model.get_meta("kind", "bus")
	if not open and not steer:
		if baked: _set_mesh(body, kind, model.get_meta("lod_color"), level)
		elif model.has_meta("plain_mesh"):
			body.mesh = model.get_meta("plain_mesh")
			body.material_override = model.get_meta("plain_material")
		model.set_meta("live_body", -1)
		return
	if not baked and int(model.get_meta("live_body", -1)) < 0:  # The way back without LOD models.
		model.set_meta("plain_mesh", body.mesh)
		model.set_meta("plain_material", body.material_override)
	var snowy := kind in RoadKind.LONG and _view_season() == "winter"
	var look := level * 8 + (1 if open else 0) + (2 if steer else 0) + (4 if snowy else 0)
	if int(model.get_meta("live_body", -1)) == look: return
	model.set_meta("live_body", look)
	var color: Color = model.get_meta("steer_color") if steer else model.get_meta("door_color")
	var template := bus_open_mesh(color, level, steer) if open else steer_body_mesh(kind, color, level, baked)
	body.mesh = template.mesh
	body.material_override = template.material


func _refresh_door_leaves(model: Node3D, progress: float, shown: int) -> void:
	var color: Color = model.get_meta("door_color")
	if not model.has_meta("door_leaves"):
		model.set_meta("door_leaves", [_live_part(model), _live_part(model)])
	var leaves: Array = model.get_meta("door_leaves")
	for i in leaves.size():
		var leaf: MeshInstance3D = leaves[i]
		var side := i * 2.0 - 1.0
		leaf.visible = shown >= 0
		leaf.layers = model.get_child(0).layers
		if shown < 0: continue
		if int(model.get_meta("door_shown", -1)) != shown:
			var template := bus_door_leaf_mesh(color, shown, side)
			leaf.mesh = template.mesh
			leaf.material_override = template.material
		leaf.position = bus_leaf_offset(side, progress)
	model.set_meta("door_shown", shown)


## A moving part beside the packed body: no shadow of its own, and hidden from its
## own cab like the body.
func _live_part(model: Node3D) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.layers = (model.get_child(0) as MeshInstance3D).layers
	model.add_child(part)
	return part


## --- Front wheels of the driven vehicle --------------------------------------

## The front wheels of the baked car in its own units: both lie wholly inside this
## box (mirrored for the left one) and nothing else has a corner in it.
const CAR_WHEEL_BOX := AABB(Vector3(0.39, -0.01, 0.31), Vector3(0.37, 0.36, 0.16))
const CAR_WHEEL := Vector3(0.576, 0.17, 0.38)


## Turns the front wheels of the vehicle the child drives to `angle` (radians,
## positive to the right). The first call swaps in a body without them and adds the
## two wheels: two more draw calls, for this one vehicle and only at LOD 0 and 1.
func set_steering(model: Node3D, color: Color, angle: float) -> void:
	var fresh: bool = not model.get_meta("steer_on", false)
	if not fresh and model.get_meta("steer_angle") == angle: return
	model.set_meta("steer_angle", angle)
	if fresh:
		model.set_meta("steer_on", true)
		model.set_meta("steer_color", color)
		_refresh_live_parts(model)
	elif model.has_meta("steer_wheels"): _turn_front_wheels(model)


## The plain vehicle again, without any wheel nodes.
func release_steering(model: Node3D) -> void:
	if not model.get_meta("steer_on", false): return
	model.set_meta("steer_on", false)
	_refresh_live_parts(model)
	for wheel in model.get_meta("steer_wheels", []):
		model.remove_child(wheel)
		wheel.queue_free()
	for key in ["steer_wheels", "steer_shown"]:
		if model.has_meta(key): model.remove_meta(key)


func _refresh_front_wheels(model: Node3D, shown: int) -> void:
	if not model.has_meta("steer_wheels"): model.set_meta("steer_wheels", [_live_part(model), _live_part(model)])
	for wheel in model.get_meta("steer_wheels"):
		wheel.visible = shown >= 0
		wheel.layers = model.get_child(0).layers
		if shown < 0 or int(model.get_meta("steer_shown", -1)) == shown: continue
		var template := front_wheel_mesh(model.get_meta("kind"), shown, model.has_meta("lod_color"))
		wheel.mesh = template.mesh
		wheel.material_override = template.material
	model.set_meta("steer_shown", shown)
	if shown >= 0: _turn_front_wheels(model)


## The left wheel is the right one turned about, so its hubcap faces outwards too.
func _turn_front_wheels(model: Node3D) -> void:
	var body: MeshInstance3D = model.get_child(0)
	var at: Vector3 = CAR_WHEEL if model.has_meta("lod_color") else view.actors.BOX_CAR_WHEEL
	if model.get_meta("kind") in RoadKind.LONG: at = LONG_WHEEL
	var wheels: Array = model.get_meta("steer_wheels")
	# Scaled with the body first and turned after that, so that no wheel is skewed.
	var turned := Basis(Vector3.UP, -float(model.get_meta("steer_angle"))) * body.transform.basis
	for i in 2:
		var side := i * 2.0 - 1.0
		var about := Basis.IDENTITY if side > 0.0 else Basis(Vector3.UP, PI)
		wheels[i].transform = Transform3D(turned * about, body.transform * Vector3(at.x, at.y, at.z * side))


## The body without its front wheels. Built when a vehicle is first driven.
func steer_body_mesh(kind: String, color: Color, lod: int, baked: bool) -> Dictionary:
	lod = clampi(lod, 0, 1)
	var key := [kind + "_steer", color, lod, kind in RoadKind.LONG and _view_season() == "winter"]
	if kind == "car": key.append(baked)
	if not templates.has(key):
		if kind == "car" and baked:
			var whole := _base_mesh(kind, color, lod, 0, -1)
			templates[key] = {"mesh": _split_front_wheels(whole.mesh, false), "material": whole.material}
		else: templates[key] = _packed_template(view.actors.road_vehicle(view, {"kind": kind, "color": color}, lod, true))
	return templates[key]


## One front wheel, shared by both sides and by every colour.
func front_wheel_mesh(kind: String, lod: int, baked: bool) -> Dictionary:
	lod = clampi(lod, 0, 1)
	var from_car := kind == "car" and baked
	var key := ["front_wheel", "car" if from_car else "long" if kind in RoadKind.LONG else "box", lod]
	if not templates.has(key):
		if from_car:
			var whole := _base_mesh("car", Color.WHITE, lod, 0, -1)
			templates[key] = {"mesh": _split_front_wheels(whole.mesh, true), "material": whole.material}
		else: templates[key] = _packed_template(view.actors.front_wheel(view, kind, lod))
	return templates[key]


## Cuts the baked car by whole triangles: its right front wheel about its own middle,
## or everything but both front wheels. Tyres and hubcaps are closed pieces of their
## own in the model, so the cut leaves no hole and changes no vertex.
func _split_front_wheels(source: ArrayMesh, wheel: bool) -> ArrayMesh:
	var arrays: Array = source.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if vertices.is_empty() or arrays[Mesh.ARRAY_INDEX] == null:
		push_warning("The car model has no indexed triangles; its front wheels stay fixed.")
		return ArrayMesh.new() if wheel else source
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var kept := PackedInt32Array()
	for i in range(0, indices.size(), 3):
		var inside := true
		for corner in 3:
			var at := vertices[indices[i + corner]]
			if not CAR_WHEEL_BOX.has_point(Vector3(at.x, at.y, at.z if wheel else absf(at.z))):
				inside = false
				break
		if inside == wheel: kept.append_array(indices.slice(i, i + 3))
	if kept.is_empty():
		push_warning("The car model has no separate front wheels; they stay fixed.")
		return ArrayMesh.new() if wheel else source
	arrays[Mesh.ARRAY_INDEX] = kept
	if wheel: _compact(arrays, CAR_WHEEL)
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result


## Keeps only the vertices the triangles use, moved so that `middle` is the origin.
static func _compact(arrays: Array, middle: Vector3) -> void:
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var places := {}
	var used := PackedInt32Array()
	for i in indices.size():
		var old := indices[i]
		if not places.has(old):
			places[old] = used.size()
			used.append(old)
		indices[i] = places[old]
	var count: int = arrays[Mesh.ARRAY_VERTEX].size()
	if count == 0 or used.is_empty(): return
	arrays[Mesh.ARRAY_INDEX] = indices
	for channel in arrays.size():
		if channel == Mesh.ARRAY_INDEX or arrays[channel] == null: continue
		@warning_ignore("integer_division")
		var width: int = arrays[channel].size() / count
		var values = arrays[channel].duplicate()
		values.resize(used.size() * width)
		for i in used.size():
			for part in width: values[i * width + part] = arrays[channel][used[i] * width + part]
		if channel == Mesh.ARRAY_VERTEX:
			for i in used.size(): values[i] -= middle
		arrays[channel] = values


func _walk_on() -> bool:
	return _walk_request_on("person_walk_request")


## The animal twin of `_walk_on`: UV2 is baked into animal templates
## (LOD 0/1) while any animal walk technique will run, decided by the
## same single `pick_technique` on the animal request.
func _animal_walk_on() -> bool:
	return _walk_request_on("animal_walk_request")


## The one normalization shared by both families: UV2 is baked into
## templates while any walk technique will run for the given request
## field (shader deform and the rigid split both read the part codes
## from it). The decision is the same single `pick_technique` the view
## uses: a rigid request (or the rigid fallback on a PowerVR device)
## bakes UV2 with no shader involved; only a pure off request skips
## it, and the one shared animated limit applies to both families —
## at a normalized 0 neither family bakes UV2 (same as pure off).
func _walk_request_on(request_field: String) -> bool:
	var opts = _options()
	if opts == null:
		return false
	var raw = opts.get(request_field)
	var requested := String(raw) if raw != null else ""
	if requested == "off" or requested.is_empty():
		return false
	var raw_limit = opts.get("person_walk_max_animated")
	if raw_limit != null and PersonWalk.normalize_animated_limit(int(raw_limit)) == 0:
		# A zero animated limit disables the walk entirely: no UV2
		# baking either (same as a pure off request).
		return false
	var powervr: bool = view != null and view.get("shadow_compatibility") == true
	return PersonWalk.pick_technique(requested, powervr) != PersonWalk.TECHNIQUE_NONE


## A C/D display mode change drops the person templates built for the previous one.
func _sync_variant() -> void:
	if PersonLookAssign.variant_serial != _built_variant_serial: _drop_person_templates()
	var walk_now := _walk_on()
	if walk_now != _built_walk:
		_built_walk = walk_now
		shapes.clear()
		_drop_person_templates()


## The 8-bit quantised colour used in a person key: the same value as
## `Color.html(color.to_html())`, without allocating two strings on every
## `mesh()` call (each LOD switch in `_head` calls it).
static func _person_key_colour(color: Color) -> Color:
	return Color8(clampi(color.r8, 0, 255), clampi(color.g8, 0, 255), clampi(color.b8, 0, 255), clampi(color.a8, 0, 255))


## Releases the rigid derived entry split from one template mesh when the
## variant goes away (LRU eviction, template drop, seasonal prune, animal
## template drop). The one shared helper keeps it pinned while a live
## figure of either family still draws from it.
func _release_rigid_for_mesh(mesh: Mesh) -> void:
	if mesh == null or view == null:
		return
	var helper = view.get("_person_walk")
	if helper != null and helper.has_method("release_rigid_source"):
		helper.call("release_rigid_source", mesh)


## Remembers a variant use for the LRU bound. Removing an evicted mesh is safe:
## a live MeshInstance keeps its own reference, only the cache entry is dropped.
func _touch_variant(key: Array) -> void:
	if person_variant_limit <= 0:
		# No retained cache: the caller already holds the freshly built entry.
		var no_cache_entry = templates.get(key)
		if no_cache_entry != null: _release_rigid_for_mesh(no_cache_entry.mesh)
		templates.erase(key)
		_variant_uses.erase(key)
		return
	_variant_clock += 1
	_variant_uses[key] = _variant_clock
	while _variant_uses.size() > person_variant_limit:
		var oldest_key: Array = []
		var oldest := -1
		for candidate in _variant_uses:
			var used := int(_variant_uses[candidate])
			if oldest < 0 or used < oldest:
				oldest = used
				oldest_key = candidate
		if oldest_key.is_empty(): break
		var evicted_entry = templates.get(oldest_key)
		if evicted_entry != null: _release_rigid_for_mesh(evicted_entry.mesh)
		templates.erase(oldest_key)
		_variant_uses.erase(oldest_key)
		cache_evictions += 1


## Drops the person shapes and colour variants, for a genuinely different world.
## Shapes are cheap to rebuild and never outnumber 18 looks x 3 LODs x 2 legacy
## dresses in production (the seasonal pilot dresses exist only while it is on).
func release_world_cache() -> void:
	world_cache_releases += 1
	shapes.clear()
	_current_dress = -1
	_previous_dress = 0
	_displayed_by_look = {}
	_ready_masks = _fresh_masks()
	shapes_built = 0
	variants_built = 0
	shape_ms = 0.0
	variant_ms = 0.0
	_drop_person_templates()
	for key in animal_templates.keys():
		_release_rigid_for_mesh(animal_templates[key].mesh)
	animal_templates.clear()


## Drops the person colour variants (not the shapes); also on a C/D display change.
## Readiness goes too: its bits describe shapes of the previous mode, and the next
## preparation pass must mark the shapes the new mode needs. Existing shapes stay, so
## the next preparation pass only marks them again.
func _drop_person_templates() -> void:
	_built_variant_serial = PersonLookAssign.variant_serial
	_ready_masks = _fresh_masks()
	_variant_clock = 0
	_variant_uses.clear()
	var dropped_meshes: Array = []
	for key in templates.keys():
		if key is Array and key.size() > 0 and key[0] == "person":
			dropped_meshes.append(templates[key].mesh)
			templates.erase(key)
	for mesh in dropped_meshes:
		_release_rigid_for_mesh(mesh)


## Marks a shape ready. The dress index comes from the normalized cache entrance
## (`_base_mesh`, `prepare_person_shapes`), so the fixed mask array is indexed
## directly; a legacy bool passed by older callers converts to dress 0/1, which
## is exactly its old index.
func _mark_shape(look: int, lod: int, dress: int) -> void:
	if dress < 0 or dress >= _ready_masks.size():
		return
	var ready: PackedByteArray = _ready_masks[dress]
	if ready.size() <= look: ready.resize(maxi(look + 1, PersonLooks.count()))
	ready[look] = ready[look] | (1 << lod)
	# A packed array is a value: store the updated bytes back (rare, only per new shape).
	_ready_masks[dress] = ready


func _shape_ready(look: int, dress: int) -> bool:
	if look < 0 or dress < 0 or dress >= _ready_masks.size():
		return false
	var ready: PackedByteArray = _ready_masks[dress]
	return look < ready.size() and ready[look] == 7


func person_shape_count() -> int:
	return shapes.size()


## Builds the missing shapes of one dress state for the people in `poses`, at most
## `budget_us` of work per call. The view keeps the previous meshes until all three
## LODs of a look are ready, so a dress switch is spread over frames instead of one
## freeze. The readiness bitmask keeps the warmed path allocation-free.
## Drops the shapes and colour variants of dresses older than the previous one:
## the cache holds the current dress plus its predecessor (an instant toggle
## back) plus any dress a live figure still displays (reported through
## set_displayed_dresses), never the whole 18 x 6 x 3 matrix. Runs only when
## the requested dress actually changes, never per frame.
func _prune_seasonal_shapes() -> void:
	for key in shapes.keys():
		var shape_dress: int = key[2]
		var shape_look: int = key[0]
		if shape_dress != PersonOutfits.normalize_dress(shape_look, _current_dress) and shape_dress != PersonOutfits.normalize_dress(shape_look, _previous_dress) and shape_dress != int(_displayed_by_look.get(shape_look, -1)):
			shapes.erase(key)
			# The readiness bit must go with the shape: a retained bit would
			# skip the sliced preparation on return and force a synchronous
			# build in character(). A figure still showing the pruned dress
			# keeps its mesh alive through its own reference; only the cache
			# entry (and its readiness) is dropped here.
			if shape_dress >= 0 and shape_dress < _ready_masks.size():
				var ready: PackedByteArray = _ready_masks[shape_dress]
				if shape_look < ready.size():
					ready[shape_look] = ready[shape_look] & ~(1 << int(key[1]))
	var dropped: Array = []
	for key in templates.keys():
		if key is Array and key.size() == 6 and key[0] == "person":
			var variant_look: int = key[5]
			if key[3] != PersonOutfits.normalize_dress(variant_look, _current_dress) and key[3] != PersonOutfits.normalize_dress(variant_look, _previous_dress) and key[3] != int(_displayed_by_look.get(variant_look, -1)):
				dropped.append(key)
	for key in dropped:
		var pruned_entry = templates.get(key)
		if pruned_entry != null: _release_rigid_for_mesh(pruned_entry.mesh)
		templates.erase(key)
		_variant_uses.erase(key)


## Recomputes the normalized dress of every look for one requested dress.
## Runs only when the requested dress changes, never per frame.
func _refresh_dress_table(dress: int) -> void:
	_dress_table.resize(PersonLooks.count())
	for look in PersonLooks.count():
		_dress_table[look] = PersonOutfits.normalize_dress(look, dress)
	_dress_table_dress = dress


## The normalized dress of one look: the precomputed table when it matches the
## requested dress (the warm path), a direct normalization otherwise.
func _state_dress_for(look: int, dress: int) -> int:
	if dress == _dress_table_dress and look >= 0 and look < _dress_table.size():
		return int(_dress_table[look])
	return PersonOutfits.normalize_dress(look, dress)


## True when the last `prepare_person_shapes` call finished the pose list
## without hitting its time budget.
var last_prepare_complete := true

func prepare_person_shapes(poses: Array, dress: int, budget_us := 2500) -> void:
	last_prepare_complete = false
	_sync_variant()
	if dress != _current_dress:
		_previous_dress = _current_dress if _current_dress >= 0 else 0
		_current_dress = dress
		_prune_seasonal_shapes()
		_refresh_dress_table(dress)
	elif _dress_table_dress != dress:
		_refresh_dress_table(dress)
	var started := Time.get_ticks_usec()
	for pose in poses:
		if pose.kind != "person": continue
		var look: int = PersonLooks.normalize(pose.look)
		# Normalized per look from the precomputed table: looks without a
		# seasonal outfit share the legacy plain/Christmas shapes instead of
		# building seasonal duplicates.
		var state_dress: int = int(_dress_table[look])
		if _shape_ready(look, state_dress): continue
		for lod in 3:
			var ready: PackedByteArray = _ready_masks[state_dress]
			if look < ready.size() and ready[look] & (1 << lod) != 0: continue
			var key := [look, lod, state_dress]
			var shape = shapes.get(key)
			if shape == null:
				var shape_started := Time.get_ticks_usec()
				shape = CharacterModels.new().person_shape(view, lod, state_dress, look)
				shape_ms += (Time.get_ticks_usec() - shape_started) / 1000.0
				shapes[key] = shape
				shapes_built += 1
			_mark_shape(look, lod, state_dress)
			if Time.get_ticks_usec() - started >= budget_us: return
	last_prepare_complete = true


func person_shapes_ready(look: int, dress: int) -> bool:
	_sync_variant()
	var normalized_look: int = PersonLooks.normalize(look)
	return _shape_ready(normalized_look, _state_dress_for(normalized_look, dress))


## How many looks still need a shape for this dress state; the benchmark waits for zero.
func pending_person_shapes(poses: Array, dress: int) -> int:
	var pending := {}
	for pose in poses:
		if pose.kind != "person": continue
		var look: int = PersonLooks.normalize(pose.look)
		if not person_shapes_ready(look, dress): pending[look] = true
	return pending.size()


func person_variant_count() -> int:
	return _variant_uses.size()


## Bytes held by the person templates and their shapes; diagnostics and benchmarks.
func person_cache_bytes() -> int:
	var seen := {}
	var total := 0
	for key in _variant_uses:
		var template = templates.get(key)
		if template == null: continue
		var mesh: Mesh = template.mesh
		if seen.has(mesh): continue
		seen[mesh] = true
		total += mesh_bytes(mesh)
	for shape in shapes.values(): total += shape.bytes()
	# VI-A2: the cached rigid submeshes split from those templates count
	# too, plus any source mesh only the derived cache still retains (its
	# variant already left the template cache, e.g. pinned by a live
	# figure) — those bytes are held nowhere else in this accounting.
	if view != null:
		var helper = view.get("_person_walk")
		if helper != null and helper.has_method("rigid_cache_bytes"):
			total += int(helper.call("rigid_cache_bytes"))
			if helper.has_method("rigid_cached_sources"):
				for source in helper.call("rigid_cached_sources"):
					if source != null and not seen.has(source):
						total += mesh_bytes(source)
	return total


static func mesh_bytes(mesh: Mesh) -> int:
	var total := 0
	for surface in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(surface)
		total += arrays[Mesh.ARRAY_VERTEX].size() * 12
		if arrays[Mesh.ARRAY_NORMAL] != null: total += arrays[Mesh.ARRAY_NORMAL].size() * 12
		if arrays[Mesh.ARRAY_COLOR] != null: total += arrays[Mesh.ARRAY_COLOR].size() * 16
		if arrays[Mesh.ARRAY_INDEX] != null: total += arrays[Mesh.ARRAY_INDEX].size() * 4
		if arrays[Mesh.ARRAY_TEX_UV2] != null: total += arrays[Mesh.ARRAY_TEX_UV2].size() * 8
	return total


func character(kind: String, color: Color, look := 0) -> Node3D:
	# Every level of the combination is built up front, so switching LOD only swaps meshes.
	var person_look: int = PersonLooks.normalize(look) if kind == "person" else 0
	var person_dress: int = PersonOutfits.normalize_dress(person_look, PersonOutfits.dress_for(_view_season(), view.christmas if view != null else false)) if kind == "person" else 0
	var model := Character.new()
	if kind in ANIMAL_HEIGHTS:
		model.nominal_height = ANIMAL_HEIGHTS[kind]
		for lod in 3: model.animal_levels.append(_animal_mesh(kind, lod))
	else:
		# Preserve the measured nominal heights for the original figures.
		model.nominal_height = 0.56 if kind == "person" else 0.64
		for lod in 3: _base_mesh(kind, color, lod, person_look, person_dress)
	view.payload_root.add_child(model)
	var part := MeshInstance3D.new()
	model.add_child(part)
	model.set_meta("character_kind", kind)
	model.set_meta("character_color", color)
	model.set_meta("character_look", person_look)
	model.set_meta("character_dress", person_dress)
	model.set_meta("character_christmas", PersonOutfits.is_christmas_dress(person_dress))
	set_character_lod(model, 2)
	return model


## Applies a known LOD to an already built character without resetting its metadata.
func set_character_lod(model: Node3D, lod: int) -> void:
	if not model is Character: return
	var level := clampi(lod, 0, 2)
	model.set_meta("lod_level", level)
	var part: MeshInstance3D = model.get_child(0)
	if not model.animal_levels.is_empty():
		var template: Dictionary = model.animal_levels[level]
		part.mesh = template.mesh
		part.material_override = template.material
		# Same assignment-time hook as persons: a walk material must
		# follow the level switch at once (re-applied below LOD 2,
		# dropped at LOD 2), batched by the view.
		if view != null and view.has_method("on_character_lod_switched"):
			view.on_character_lod_switched(model)
		return
	_set_mesh(part, model.get_meta("character_kind"), model.get_meta("character_color"), level,
		model.get_meta("character_look"), int(model.get_meta("character_dress", 1 if model.get_meta("character_christmas", false) else 0)))
	# A walk material on this instance must follow the level switch at once
	# (re-applied below LOD 2, dropped at LOD 2), not wait for the next sync.
	if view != null and view.has_method("on_character_lod_switched"):
		view.on_character_lod_switched(model)


## A fixed LOD 0 character using the same template as the camera-driven LODs.
## Carries the same normalized look/dress metadata as `character()` for
## diagnostics and future per-look decisions; rigid eligibility itself is
## decided by the mesh's UV2 part codes, not by metadata (VI-B).
func still_character(kind: String, color: Color, look := 0) -> Node3D:
	var person_look: int = PersonLooks.normalize(look) if kind == "person" else 0
	var person_dress: int = PersonOutfits.normalize_dress(person_look, PersonOutfits.dress_for(_view_season(), view.christmas if view != null else false)) if kind == "person" else 0
	var model := Node3D.new()
	view.payload_root.add_child(model)
	var part := MeshInstance3D.new()
	model.add_child(part)
	var template := mesh(kind, color, 0, person_look, person_dress)
	part.mesh = template.mesh
	part.material_override = template.material
	# Only the look/dress pair: the still path's contract (no character_kind
	# or lod_level metadata) stays as it was for the non-LOD payloads.
	model.set_meta("character_look", person_look)
	model.set_meta("character_dress", person_dress)
	return model


func vehicle(kind: String, color: Color) -> Node3D:
	for lod in 3: mesh(kind, color, lod)
	var model := Node3D.new()
	view.vehicle_root.add_child(model)
	var part := MeshInstance3D.new()
	# The same transform at every level: do not stretch each mesh to its own AABB.
	part.scale = Vector3.ONE if kind in RoadKind.LONG else (Vector3.ONE * 0.4 if kind == "car" else Vector3(0.5, 0.9, 0.55))
	# Wheels meet the existing road/rail plane; the wagon floor meets payload y=.63.
	part.position.y = 0 if kind in RoadKind.LONG else (0.02 if kind == "car" else 0.1)
	model.add_child(part)
	model.set_meta("lod_color", color)
	model.set_meta("lod_level", 2)
	_set_mesh(part, kind, color, 2)
	if kind == "car":
		# Transparent windows (nearer than the far level) show the passengers inside.
		var glass := MeshInstance3D.new()
		glass.mesh = _glass_mesh()
		glass.material_override = _glass_material()
		glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		glass.scale = part.scale
		glass.position = part.position
		glass.visible = false
		model.add_child(glass)
		model.set_meta("glass", glass)
	return model

## Trees use the baked models; bushes pass their own three sphere meshes
## (finest first) and keep their poses unchanged.
func add_grove(source: Dictionary, bush_meshes: Array = [], bush_material: Material = null) -> Dictionary:
	var bushes := not bush_meshes.is_empty()
	var entries: Array = []
	for i in source.poses.size():
		var pose: Transform3D = source.poses[i]
		var size := pose.basis.get_scale()
		if bushes:
			entries.append({"pose": pose, "height": size.y, "color": source.colors[i], "lod": -1})
			continue
		var scale := Vector3(size.x / 1.78, (pose.origin.y + size.y * 0.5) / 2.67, size.z / 1.35)
		entries.append({"pose": Transform3D(Basis.IDENTITY.scaled(scale), Vector3(pose.origin.x, 0, pose.origin.z)), "height": scale.y * 2.67, "crown": size.y, "color": source.colors[i], "lod": -1})
	var batches: Array[MultiMeshInstance3D] = []
	var bounds := AABB()
	var first := true
	var shape_bounds: AABB = source.get("bounds", AABB(Vector3(-1, 0, -0.8), Vector3(2, 2.75, 1.6)))
	if not bushes and not source.has("bounds"):
		# The widened crowns must stay inside the box that culls the whole batch.
		var reach := Vector2(1.0, 0.8)
		for lod in 3:
			var box: AABB = mesh("tree", Color.WHITE, lod).mesh.get_aabb()
			reach = Vector2(maxf(reach.x, maxf(absf(box.position.x), absf(box.end.x))), maxf(reach.y, maxf(absf(box.position.z), absf(box.end.z))))
		shape_bounds = AABB(Vector3(-reach.x, 0, -reach.y), Vector3(2.0 * reach.x, 2.75, 2.0 * reach.y))
	for entry in entries:
		var box: AABB = entry.pose * shape_bounds
		bounds = box if first else bounds.merge(box)
		first = false
	for lod in 3:
		var template := {"mesh": bush_meshes[lod], "material": bush_material} if bushes else mesh("tree", Color.WHITE, lod)
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.use_colors = true
		multi.mesh = template.mesh
		multi.custom_aabb = bounds
		multi.instance_count = entries.size()
		multi.visible_instance_count = 0
		var batch := MultiMeshInstance3D.new()
		batch.multimesh = multi
		batch.material_override = template.material
		if view.painted_shadows or (bushes and view.lite_casters): batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		batch.visible = false
		view.static_root.add_child(batch)
		batches.append(batch)
	var thin_flags: PackedByteArray = source.get("thin", PackedByteArray())
	for i in entries.size():
		var flag: int = thin_flags[i] if i < thin_flags.size() else 0
		entries[i]["thin"] = flag & 1 != 0
		entries[i]["inner"] = flag & 2 != 0
		entries[i]["rep"] = flag & 4 != 0
	var grove := {"entries": entries, "batches": batches, "center": _chunk_center(source.chunk) if source.has("chunk") else Vector2.ZERO,
		"thinned": false, "chunk": source.get("chunk", Vector2i.ZERO), "trees": not bushes and not source.has("bounds"),
		"bounds": bounds, "lod_bounds": AABB(), "max_height": 0.0, "writes": 0,
		"counts": [0, 0, 0], "tree_counts": [0, 0, 0], "dirty": false,
		"hlod": null, "hlod_on": false, "far_nodes": []}
	_refresh_grove(grove)
	groves.append(grove)
	mark_dirty()
	return grove

## The fast path decides from the same points as the per-tree LOD (a tree's centre), not
## from the whole model AABB. `bounds` above stays the larger box that culls the batch.
func _refresh_grove(grove: Dictionary) -> void:
	var box := AABB()
	var first := true
	var max_height := 0.0
	for entry in grove.entries:
		var centre: Vector3 = entry.pose.origin + Vector3.UP * entry.height * 0.5
		var point := AABB(centre, Vector3.ZERO)
		box = point if first else box.merge(point)
		first = false
		max_height = maxf(max_height, entry.height)
	grove.lod_bounds = box
	grove.max_height = max_height

## Builds the merged far canopy of one tree grove from its crowns and the conifer/snow
## parts that live in separate batches of the same chunk. `nodes` are those separate
## batches; they are hidden while the canopy is drawn.
func attach_hlod(chunk: Vector2i, parts: Array, nodes: Array) -> void:
	var opts: RenderOptions = _options()
	if opts.hlod_distance <= 0.0: return
	var attach_started := Time.get_ticks_usec()
	for grove in groves:
		if not grove.trees or grove.chunk != chunk: continue
		var trees: Array = []
		var season: String = view.scenery.geometry.season
		var winter: bool = season == "winter"
		var mesh: ArrayMesh
		# Only the inner trees that stay (the far thinning's rolls) are redrawn; the
		# outer trees keep their own models.
		for entry in grove.entries:
			if not entry.rep: continue
			var scale: Vector3 = entry.pose.basis.get_scale()
			trees.append({"pos": Vector2(entry.pose.origin.x, entry.pose.origin.z), "top": entry.height, "crown": minf(entry.crown, entry.height),
				"radius": maxf(scale.x, scale.z) * 0.89, "color": entry.color, "conifer": false})
		trees.append_array(_conifers(parts))
		var cached: Dictionary = hlod_cache.get(chunk, {})
		if _hlod_cached(cached, season, trees, opts):
			mesh = cached.mesh
			hlod_cache_hits += 1
		else:
			var build_started := Time.get_ticks_usec()
			mesh = HLOD.build_trees(trees, winter)
			hlod_build_ms += (Time.get_ticks_usec() - build_started) / 1000.0
			hlod_cache_misses += 1
			if mesh != null:
				hlod_cache[chunk] = {"season": season, "distance": opts.hlod_distance > 0.0,
					"far_thin": opts.far_thin, "trees": trees, "mesh": mesh}
		if mesh == null:
			hlod_attach_ms += (Time.get_ticks_usec() - attach_started) / 1000.0
			return
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = _hlod_material(winter)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visible = false
		node.set_meta("forest_hlod", true)
		node.set_meta("unmerged", true)  # Toggled per grove; must not join the static merge.
		view.static_root.add_child(node)
		grove.hlod = node
		grove.far_nodes = nodes
		_hlod_used[chunk] = true
		mark_dirty()
		hlod_attach_ms += (Time.get_ticks_usec() - attach_started) / 1000.0
		return


## A cached mesh is valid only for the same canopy inputs; the tree list is compared
## exactly, so a hash collision or a changed crown can never reuse a wrong mesh.
func _hlod_cached(entry: Dictionary, season: String, trees: Array, opts) -> bool:
	return not entry.is_empty() and entry.season == season \
		and entry.distance == (opts.hlod_distance > 0.0) and entry.far_thin == opts.far_thin \
		and entry.trees == trees


## One conifer per spot out of the three cones each stands on: the widest radius and the
## highest point. Only the ones marked as staying are used.
func _conifers(parts: Array) -> Array:
	var found := {}
	for part in parts:
		if part.kind != "cone" or not part.rep: continue
		var key := Vector2i(roundi(part.pos.x * 1000.0), roundi(part.pos.y * 1000.0))
		if not found.has(key):
			found[key] = {"pos": part.pos, "top": part.top, "crown": part.top, "radius": part.radius, "color": part.color, "conifer": true}
			continue
		var tree: Dictionary = found[key]
		tree.top = maxf(tree.top, part.top)
		tree.crown = tree.top
		if part.radius > tree.radius:
			tree.radius = part.radius
			tree.color = part.color
	return found.values()


## Snowy canopies need a brighter base than the ordinary foliage material. Back faces are
## culled: crowns are closed, and the open foot of a conifer tier is not seen from the
## distance at which the far canopy stands.
func _hlod_material(winter: bool) -> StandardMaterial3D:
	var source: StandardMaterial3D = view.material(Color.WHITE, true, true)
	if not winter: return source
	var cached: StandardMaterial3D = _hlod_winter_materials.get(source)
	if cached == null:
		cached = source.duplicate()
		cached.albedo_color = Color(1.15, 1.15, 1.15)
		_hlod_winter_materials[source] = cached
	return cached

## A copy of a coarser crown with its horizontal size moved towards the reference
## level's (the baked resource stays as it is). Scaled about the trunk axis, the
## normals follow the geometry, height and everything else are kept.
func _widened(source: ArrayMesh, reference: ArrayMesh, silhouette_blend: float) -> ArrayMesh:
	var box := source.get_aabb()
	var wanted := reference.get_aabb()
	var sx := lerpf(1.0, wanted.size.x / box.size.x, silhouette_blend)
	var sz := lerpf(1.0, wanted.size.z / box.size.z, silhouette_blend)
	var arrays: Array = source.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in vertices.size(): vertices[i] = Vector3(vertices[i].x * sx, vertices[i].y, vertices[i].z * sz)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i in normals.size(): normals[i] = Vector3(normals[i].x / sx, normals[i].y, normals[i].z / sz).normalized()
	arrays[Mesh.ARRAY_NORMAL] = normals
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result


## Registers a batch whose last `total - kept` instances are the ones a far view can do without.
func add_thin_batch(node: MultiMeshInstance3D, kept: int, total: int, chunk: Vector2i, perimeter := -1) -> void:
	var entry := {"node": node, "kept": kept, "total": total, "perimeter": total if perimeter < 0 else perimeter, "center": _chunk_center(chunk), "thinned": false}
	node.set_meta("thin_entry", entry)
	thin_batches.append(entry)
	mark_dirty()


func _chunk_center(chunk: Vector2i) -> Vector2:
	var width: float = _options().grove_chunk_cells * view.scenery.CELL * view.SCALE
	return (Vector2(chunk) + Vector2(0.5, 0.5)) * width


## Whether a batch standing at `center` is far enough to leave its marked trees out.
func _thinned(center: Vector2, previous: bool) -> bool:
	var camera: Vector3 = view.camera.global_position
	var distance := Vector2(camera.x - center.x, camera.z - center.y).length()
	var jitter := float(posmod(hash(Vector2i(roundi(center.x * 10.0), roundi(center.y * 10.0))), 2001)) / 1000.0 - 1.0
	var limit := _options().far_thin_distance * (1.0 + 0.15 * jitter)
	return distance > (limit * 0.92 if previous else limit)


## The same distance test for the merged canopy, with its own limit and hysteresis.
func _hlod_far(center: Vector2, previous: bool) -> bool:
	var camera: Vector3 = view.camera.global_position
	var distance := Vector2(camera.x - center.x, camera.z - center.y).length()
	var jitter := float(posmod(hash(Vector2i(roundi(center.x * 10.0), roundi(center.y * 10.0))), 2001)) / 1000.0 - 1.0
	var opts: RenderOptions = _options()
	var limit := opts.hlod_distance * (1.0 + 0.12 * jitter)
	return distance > (limit * opts.hlod_hysteresis if previous else limit)


func _glass_mesh() -> ArrayMesh:
	if not _glass.has("mesh"): _glass["mesh"] = preload("res://scripts/view3d/detail_models.gd").glass_mesh()
	return _glass.mesh

func _glass_material() -> StandardMaterial3D:
	if not _glass.has("material"):
		var material := StandardMaterial3D.new()
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_color = Color(0.47, 0.62, 0.67, 0.38)
		material.roughness = 0.2
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_glass["material"] = material
	return _glass.material

func _set_mesh(part: MeshInstance3D, kind: String, color: Color, lod: int, look := 0, dress := -1) -> void:
	var template := _base_mesh(kind, color, lod, look, dress)
	part.mesh = template.mesh
	part.material_override = template.material

static func level(camera: Camera3D, logical_height: float, center: Vector3, extent: float, previous: int, near_limit := NEAR, medium_limit := MEDIUM, pixel_scale := -1.0) -> int:
	if camera.is_position_behind(center): return 2
	var distance := maxf(0.1, camera.global_position.distance_to(center))
	var scale := pixel_scale if pixel_scale >= 0.0 else logical_height / (2.0 * tan(deg_to_rad(camera.fov) * 0.5))
	var pixels := extent * scale / distance
	if previous == 0 and pixels >= near_limit * 0.85: return 0
	if previous == 1 and pixels >= medium_limit * 0.85 and pixels <= near_limit * 1.15: return 1
	if previous == 2 and pixels <= medium_limit * 1.15: return 2
	return 0 if pixels > near_limit else (1 if pixels > medium_limit else 2)

## One LOD pass (possibly one slice of a sliced pass). Afterwards the view
## gets a single finish call so batched reactions to LOD switches (the
## walk-animation slot selection) run once per pass, not per figure.
func update(logical_height: float, force := false) -> void:
	_update_pass(logical_height, force)
	if view != null and view.has_method("on_character_lod_pass_finished"):
		view.on_character_lod_pass_finished()


func _update_pass(logical_height: float, force := false) -> void:
	var now := Time.get_ticks_msec()
	var camera: Camera3D = view.camera
	var pixel_scale := logical_height / (2.0 * tan(deg_to_rad(camera.fov) * 0.5))
	# A camera jump starts a fresh pass even in the middle of one, so the counts never
	# mix two passes; the pass itself is still sliced like any other.
	if force: _cursor = 0
	# A growing bed changed only its own grove: rewrite it immediately, keeping the
	# completed pass and its next tick for all other groves.
	if _cursor == 0 and not _dirty_groves.is_empty():
		_update_dirty_groves(logical_height, pixel_scale)
		if not force and _pass_matches(camera, logical_height): return
	if _cursor == 0:
		if not force and now < next_update: return
		# A still camera and unchanged switches only need the moving characters and
		# vehicles refreshed; groves and thin batches cannot have changed.
		if not force and _pass_matches(camera, logical_height):
			var saved := _acc
			_acc = [0, 0, 0]
			_head(logical_height, pixel_scale)
			_acc = saved
			next_update = Time.get_ticks_msec() + 250
			return
		_pass_valid = false
		_pass_dirty = false
		_remember_start(camera, logical_height)
		_acc = [0, 0, 0]
		_acc_trees = [0, 0, 0]
		_forced = force
		_head(logical_height, pixel_scale)
	elif not _start_matches(camera, logical_height):
		# The remaining slices would use a different camera than the first ones. The pass
		# may finish, but it must not be remembered; the next update repairs every grove.
		_pass_dirty = true
	var started := Time.get_ticks_usec()
	# Once per pass, inside the budget of its first slice; a camera that has barely moved
	# costs one comparison there.
	if _cursor == 0 and view.get("field_crops") != null:
		view.field_crops.update_lod(camera.global_position, _forced)
	while _cursor < groves.size():
		_update_grove(groves[_cursor], logical_height, _forced, pixel_scale)
		_cursor += 1
		if sliced and Time.get_ticks_usec() - started > slice_us and _cursor < groves.size(): return
	_cursor = 0
	_forced = false
	passes_completed += 1
	levels = _acc
	drawn_trees = _acc_trees[0] + _acc_trees[1] + _acc_trees[2]
	var canopy := 0
	for grove in groves:
		if grove.hlod != null and grove.hlod.visible: canopy += 1
	drawn_hlod = canopy
	for entry in thin_batches:
		if not is_instance_valid(entry.node): continue
		var far := _thinned(entry.center, entry.thinned)
		if far == entry.thinned: continue
		entry.thinned = far
		# Under the far canopy only the outer trees are drawn; its switch decides.
		if entry.node.get_meta("hlod_active", false): continue
		entry.node.multimesh.visible_instance_count = entry.kept if far else -1
	if not _pass_dirty and _start_matches(camera, logical_height):
		_remember_pass(camera, logical_height)
	else:
		# A mixed pass is not reused, but the cadence stays the same as before the
		# optimisation: the repair may start only after the normal 250 ms delay.
		_pass_valid = false
	next_update = Time.get_ticks_msec() + 250

## Rewrites only the groves queued by invalidate_grove(). The counters of all other
## groves (and of vehicles) stay as they were; only the queued grove's delta is applied.
func _update_dirty_groves(logical_height: float, pixel_scale: float) -> void:
	var saved_acc := _acc
	var saved_trees := _acc_trees
	var accounting := _pass_valid
	_acc = [0, 0, 0]
	_acc_trees = [0, 0, 0]
	for grove in _dirty_groves:
		if not groves.has(grove): continue
		var old_counts: Array = grove.get("counts", [0, 0, 0])
		var old_trees: Array = grove.get("tree_counts", [0, 0, 0])
		_update_grove(grove, logical_height, true, pixel_scale)
		if accounting:
			var counts: Array = grove.counts
			var trees: Array = grove.tree_counts
			for i in 3:
				levels[i] = int(levels[i]) + int(counts[i]) - int(old_counts[i])
				drawn_trees += int(trees[i]) - int(old_trees[i])
		grove.dirty = false
	_dirty_groves.clear()
	_acc = saved_acc
	_acc_trees = saved_trees
	var canopy := 0
	for grove in groves:
		if grove.hlod != null and grove.hlod.visible: canopy += 1
	drawn_hlod = canopy

## Whether the last completed grove pass already saw this camera and these switches.
func _pass_matches(camera: Camera3D, logical_height: float) -> bool:
	if not _pass_valid: return false
	if absf(logical_height - _pass_height) > 1e-4: return false
	if absf(camera.fov - _pass_fov) > 1e-4: return false
	if camera.global_position.distance_squared_to(_pass_camera) > 1e-8: return false
	if not _basis_near(camera.global_basis, _pass_basis): return false
	var opts: RenderOptions = _options()
	if absf(opts.hlod_distance - _pass_hlod_distance) > 1e-4: return false
	if absf(opts.hlod_hysteresis - _pass_hlod_hysteresis) > 1e-4: return false
	if absf(opts.far_thin_distance - _pass_far_thin) > 1e-4: return false
	return groves.size() == _pass_groves

static func _basis_near(a: Basis, b: Basis) -> bool:
	return (a.x - b.x).length_squared() <= 1e-8 and (a.y - b.y).length_squared() <= 1e-8 and (a.z - b.z).length_squared() <= 1e-8

func _start_matches(camera: Camera3D, logical_height: float) -> bool:
	if absf(logical_height - _start_height) > 1e-4: return false
	if absf(camera.fov - _start_fov) > 1e-4: return false
	if camera.global_position.distance_squared_to(_start_camera) > 1e-8: return false
	if not _basis_near(camera.global_basis, _start_basis): return false
	var opts: RenderOptions = _options()
	if absf(opts.hlod_distance - _start_hlod_distance) > 1e-4: return false
	if absf(opts.hlod_hysteresis - _start_hlod_hysteresis) > 1e-4: return false
	if absf(opts.far_thin_distance - _start_far_thin) > 1e-4: return false
	return groves.size() == _start_groves

func _remember_start(camera: Camera3D, logical_height: float) -> void:
	var opts: RenderOptions = _options()
	_start_camera = camera.global_position
	_start_basis = camera.global_basis
	_start_fov = camera.fov
	_start_height = logical_height
	_start_hlod_distance = opts.hlod_distance
	_start_hlod_hysteresis = opts.hlod_hysteresis
	_start_far_thin = opts.far_thin_distance
	_start_groves = groves.size()

func _remember_pass(camera: Camera3D, logical_height: float) -> void:
	var opts: RenderOptions = _options()
	_pass_valid = true
	_pass_camera = camera.global_position
	_pass_basis = camera.global_basis
	_pass_fov = camera.fov
	_pass_height = logical_height
	_pass_hlod_distance = opts.hlod_distance
	_pass_hlod_hysteresis = opts.hlod_hysteresis
	_pass_far_thin = opts.far_thin_distance
	_pass_groves = groves.size()

func _head(logical_height: float, pixel_scale := -1.0) -> void:
	for model in view.payloads.values():
		if not model is Character: continue
		var height: float = model.nominal_height
		var extent: float = height * absf(model.global_basis.get_scale().y)
		var previous: int = model.get_meta("lod_level")
		var lod := level(view.camera, logical_height, model.global_transform * Vector3(0, height * 0.5, 0), extent, previous, CHARACTER_NEAR, CHARACTER_MEDIUM, pixel_scale)
		if lod == previous: continue
		changes += 1
		set_character_lod(model, lod)
	for model in view.models.values():
		if not model.has_meta("lod_color"): continue
		var kind: String = model.get_meta("kind")
		var bounds := AABB(Vector3(-0.5, 0, -0.3), Vector3(1, 0.95 if kind == "wagon" else 0.35, 0.6))
		if kind in RoadKind.LONG: bounds = AABB(Vector3(-0.6, 0, -0.3), Vector3(1.2, 1.0, 0.6))
		var previous: int = model.get_meta("lod_level")
		var lod := level(view.camera, logical_height, model.global_transform * bounds.get_center(), 1.2 if kind in RoadKind.LONG else (1.1 if kind == "wagon" else 0.8), previous, NEAR, MEDIUM, pixel_scale)
		_acc[lod] += 1
		if lod == previous: continue
		changes += 1
		model.set_meta("lod_level", lod)
		if model.get_meta("door_progress", 0.0) > 0.0 or model.get_meta("steer_on", false): _refresh_live_parts(model)
		else: _set_mesh(model.get_child(0), kind, model.get_meta("lod_color"), lod)
		if model.has_meta("glass"): model.get_meta("glass").visible = lod < 2

## The nearest point of the grove's box is so far that even its tallest tree stays below
## MEDIUM * 0.85 pixels. The box holds every tree centre, so every per-tree distance is at
## least this one; the 15 % margin keeps all three hysteresis cases at level 2.
func _grove_far(grove: Dictionary, pixel_scale: float) -> bool:
	if pixel_scale <= 0.0 or not grove.has("lod_bounds"): return false
	var box: AABB = grove.lod_bounds
	var max_height: float = grove.max_height
	if max_height <= 0.0: return false
	var camera: Vector3 = view.camera.global_position
	var closest := Vector3(
		clampf(camera.x, box.position.x, box.end.x),
		clampf(camera.y, box.position.y, box.end.y),
		clampf(camera.z, box.position.z, box.end.z))
	return closest.distance_to(camera) > max_height * pixel_scale / (MEDIUM * 0.85)

func _update_grove(grove: Dictionary, logical_height: float, force: bool, pixel_scale := -1.0) -> void:
	grove_updates += 1
	if pixel_scale < 0.0:
		pixel_scale = logical_height / (2.0 * tan(deg_to_rad(view.camera.fov) * 0.5))
	var groups := [[], [], []]
	var changed := force
	var thinned: bool = grove.thinned
	if grove.has("center") and grove.center != Vector2.ZERO:
		thinned = _thinned(grove.center, grove.thinned)
		if thinned != grove.thinned:
			grove.thinned = thinned
			changed = true
	var hlod_on: bool = grove.hlod_on
	if grove.hlod != null and grove.center != Vector2.ZERO:
		hlod_on = _hlod_far(grove.center, hlod_on)
		if hlod_on != grove.hlod_on:
			grove.hlod_on = hlod_on
			hlod_switches += 1
			changed = true
	# Far enough for every tree of this grove to fall below the medium level with
	# hysteresis to spare: no per-tree distance or projection is needed.
	var shortcut: bool = far_grove_shortcut and _grove_far(grove, pixel_scale)
	var shortcut_used := false
	for entry in grove.entries:
		if (thinned and entry.thin) or (hlod_on and entry.inner):
			entry.lod = -1
			continue
		var lod: int
		if shortcut:
			if not shortcut_used:
				far_grove_shortcuts += 1
				shortcut_used = true
			lod = 2
		else:
			lod = level(view.camera, logical_height, entry.pose.origin + Vector3.UP * entry.height * 0.5, entry.height, entry.lod, NEAR, MEDIUM, pixel_scale)
		_acc[lod] += 1
		if grove.trees: _acc_trees[lod] += 1
		groups[lod].append(entry)
		if lod != entry.lod:
			changed = true
			if entry.lod >= 0: changes += 1
			entry.lod = lod
	var counts := [groups[0].size(), groups[1].size(), groups[2].size()]
	grove.counts = counts
	grove.tree_counts = counts.duplicate() if grove.trees else [0, 0, 0]
	if not changed: return
	grove.writes += 1
	for lod in 3:
		var batch: MultiMeshInstance3D = grove.batches[lod]
		for i in groups[lod].size():
			batch.multimesh.set_instance_transform(i, groups[lod][i].pose)
			batch.multimesh.set_instance_color(i, groups[lod][i].color)
		batch.multimesh.visible_instance_count = groups[lod].size()
		batch.visible = not groups[lod].is_empty()
	if grove.hlod != null: grove.hlod.visible = hlod_on
	for node in grove.far_nodes:
		if not is_instance_valid(node): continue
		# Cones, snow caps and trunks: the inner ones are sorted last, so showing only the
		# outer trees is one number.
		var entry: Dictionary = node.get_meta("thin_entry", {})
		node.set_meta("hlod_active", hlod_on)
		if entry.is_empty(): continue
		node.multimesh.visible_instance_count = entry.perimeter if hlod_on else (entry.kept if entry.thinned else -1)
