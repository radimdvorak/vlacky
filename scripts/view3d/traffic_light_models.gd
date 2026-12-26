extends RefCounted
## Traffic lights in 3D: a chunky toy signal post facing the approaching
## driver, built like the junction signs (sign_models.gd) with two LOD levels
## in cell-chunked MultiMeshes. The lit lenses are unshaded MultiMesh batches
## chunked by the same cells (no dynamic light sources); their instances
## are rewritten only when the live aspects change.
const SCALE := 0.02
const TrafficLights := preload("res://scripts/traffic_lights.gd")
const PostMounts := preload("res://scripts/view3d/post_mounts.gd")
## Where the posts stand behind the housing centre (local Z).
const POST_Z := -0.018
const PED_POST_Z := -0.015
## Batches are split by square cells of this size (3D units), like the signs.
const CELL := 4.0
## How far a post standing on a cell edge may reach past its cell: more than
## the housing, visor and snow cap at any rotation.
const MODEL_PAD := 0.25
## LOD 0 is shown up to here, LOD 1 beyond it, nothing past SIGNAL_RANGE.
const LOD1_BEGIN := 22.0
const SIGNAL_RANGE := 56.0
## Housing: bottom, top, width and depth (3D units). The front face (+Z) sits
## at HOUSING_DEPTH * 0.5 and looks out along the arm at the driver.
const HOUSING_BOTTOM := 0.42
const HOUSING_TOP := 0.76
const HOUSING_WIDTH := 0.115
const HOUSING_DEPTH := 0.095
const FRONT_Z := HOUSING_DEPTH * 0.5
## Lens centres (red, yellow, green) and their radius.
const LENS_Y := [0.69, 0.59, 0.49]
const LENS_R := 0.036
## How far a visor sticks out past the housing front (LOD 0 only). Kept
## shallow so the proud glowing lens stays readable from a steep overview.
const VISOR_OUT := 0.025
const POST_COLOR := Color("676a68")
const COLLAR_COLOR := Color("565a57")
const HOUSING := Color("383b3e")
const BACK := Color("56595b")
const PANEL := Color("2e3033")
const SNOW := Color("f7f9f6")
## Unlit lens tints, the same family as the 2D signal drawing.
const UNLIT := [Color("63322d"), Color("6b5a26"), Color("2c4a34")]
## Lit lens colours (red, yellow, green), unshaded so they read at any time.
const LIT := [Color("ff3828"), Color("ffc620"), Color("2be860")]
## Pedestrian signal: a shorter slim post (0..0.34) and a compact two-lens
## housing (0.34..0.58), red standing figure over green walking figure.
const PED_HOUSING_BOTTOM := 0.34
const PED_HOUSING_TOP := 0.58
const PED_HOUSING_WIDTH := 0.10
const PED_HOUSING_DEPTH := 0.080
const PED_FRONT_Z := PED_HOUSING_DEPTH * 0.5
const PED_LENS_Y := [0.52, 0.40]
const PED_LENS_R := 0.032
const PED_UNLIT := [Color("63322d"), Color("2c4a34")]


## Builds the static posts of `marks` (traffic_lights.gd) under `parent` and
## the live lens rig. Returns the rig dictionary for `sync_lights`: "cells"
## holds one rig per spatial CELL (the same chunking as the static posts),
## each with per-colour lens MultiMeshes and its marks' junction nodes and
## precomputed lens transforms; the flattened "entries"/"meshes" (and
## "ped_*") keys aggregate every cell for tools. The pedestrian live
## batches (two figure MultiMeshes per cell) are allocated only in cells
## with pedestrian marks, so a world without them pays no extra draw
## calls at all. With `infrastructure` the posts follow the road height onto
## bridges and ramps, and only then are deck brackets or footings added.
static func build(parent: Node3D, marks: Array, winter: bool, material: Material, cache: Dictionary, lod_enabled: bool, infrastructure = null) -> Dictionary:
	var vehicle_marks: Array = []
	var pedestrian_marks: Array = []
	for mark in marks:
		if String(mark.get("kind", "vehicle")) == "pedestrian": pedestrian_marks.append(mark)
		else: vehicle_marks.append(mark)
	# Each post's transform is made once and shared by its static models and
	# its live lenses; the cells' heights bound their AABBs.
	var frames: Dictionary = {}
	var heights: Dictionary = {}
	var supports: Dictionary = {}
	for mark in marks:
		var anchor := PostMounts.anchor(mark, infrastructure)
		var cell := Vector2i((mark.position * SCALE / CELL).floor())
		frames[mark] = frame(mark, anchor.y)
		var range_y: Vector2 = heights.get(cell, Vector2(0.0, 1.0))
		range_y.y = maxf(range_y.y, anchor.y + 1.0)
		if anchor.mount != PostMounts.GROUND:
			range_y.x = minf(range_y.x, PostMounts.bottom(anchor))
			var z := PED_POST_Z if String(mark.get("kind", "vehicle")) == "pedestrian" else POST_Z
			PostMounts.add(supports, cell, mark, frames[mark], anchor.mount, z, 0.0)
		heights[cell] = range_y
	for kind in ["vehicle", "pedestrian"]:
		var kind_marks: Array = pedestrian_marks if kind == "pedestrian" else vehicle_marks
		if kind_marks.is_empty(): continue
		var groups: Dictionary = {}
		for mark in kind_marks:
			var key := Vector2i((mark.position * SCALE / CELL).floor())
			if not groups.has(key): groups[key] = []
			groups[key].append(mark)
		var cells: Array = groups.keys()
		cells.sort_custom(func(a, b): return a.x < b.x or (a.x == b.x and a.y < b.y))
		for cell in cells:
			var group: Array = groups[cell]
			for lod in ([0, 1] if lod_enabled else [0]):
				var mesh_key := "%s/%d/%s" % [kind, lod, winter]
				if not cache.has(mesh_key): cache[mesh_key] = pedestrian_mesh(lod, winter) if kind == "pedestrian" else mesh(lod, winter)
				var batch := MultiMesh.new()
				batch.transform_format = MultiMesh.TRANSFORM_3D
				batch.mesh = cache[mesh_key]
				batch.instance_count = group.size()
				for i in group.size(): batch.set_instance_transform(i, frames[group[i]])
				var instance := MultiMeshInstance3D.new()
				instance.multimesh = batch
				instance.material_override = material
				instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				# Strictly complementary ranges: with LOD on, LOD 0 covers
				# [0, LOD1_BEGIN) and LOD 1 [LOD1_BEGIN, SIGNAL_RANGE); with
				# LOD off the single level covers the whole range.
				instance.visibility_range_begin = LOD1_BEGIN if lod == 1 else 0.0
				instance.visibility_range_end = LOD1_BEGIN if lod == 0 and lod_enabled else SIGNAL_RANGE
				instance.custom_aabb = _cell_aabb(cell, heights[cell])
				instance.set_meta("traffic_lights_lod", lod)
				instance.set_meta("traffic_lights_kind", kind)
				parent.add_child(instance)
	if not cache.has("vehicle/lens"): cache["vehicle/lens"] = lens_mesh()
	var lens_mesh_shared: ArrayMesh = cache["vehicle/lens"]
	# The lit lenses are chunked by the same CELL as the static posts: one
	# set of per-colour batches per cell, each with the cell's AABB and the
	# same visibility_range_end, so a junction's lenses cull at exactly the
	# distance boundary of its posts.
	var vehicle_by_cell: Dictionary = {}
	for mark in vehicle_marks:
		var key := Vector2i((mark.position * SCALE / CELL).floor())
		if not vehicle_by_cell.has(key): vehicle_by_cell[key] = []
		vehicle_by_cell[key].append(mark)
	var ped_by_cell: Dictionary = {}
	for mark in pedestrian_marks:
		var key := Vector2i((mark.position * SCALE / CELL).floor())
		if not ped_by_cell.has(key): ped_by_cell[key] = []
		ped_by_cell[key].append(mark)
	var cell_keys: Array = []
	for key in vehicle_by_cell.keys():
		if key not in cell_keys: cell_keys.append(key)
	for key in ped_by_cell.keys():
		if key not in cell_keys: cell_keys.append(key)
	cell_keys.sort_custom(func(a, b): return a.x < b.x or (a.x == b.x and a.y < b.y))
	var cells: Array = []
	var meshes: Array = []
	var nodes: Array = []
	var ped_meshes: Array = []
	var ped_nodes: Array = []
	var entries: Array = []
	var ped_entries: Array = []
	for cell in cell_keys:
		var cell_rig := {"cell": cell, "meshes": [], "nodes": [], "ped_meshes": [], "ped_nodes": [], "entries": [], "ped_entries": []}
		var cell_vehicle: Array = vehicle_by_cell.get(cell, [])
		if not cell_vehicle.is_empty():
			for color in 3:
				var mat_key := "lens/%d" % color
				if not cache.has(mat_key): cache[mat_key] = _lens_material(LIT[color])
				var batch := MultiMesh.new()
				batch.transform_format = MultiMesh.TRANSFORM_3D
				batch.mesh = lens_mesh_shared
				batch.instance_count = cell_vehicle.size()
				batch.visible_instance_count = 0
				var instance := MultiMeshInstance3D.new()
				instance.multimesh = batch
				instance.material_override = cache[mat_key]
				instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				instance.visibility_range_begin = 0.0
				instance.visibility_range_end = SIGNAL_RANGE
				instance.custom_aabb = _cell_aabb(cell, heights[cell])
				instance.set_meta("traffic_lights_lens", color)
				parent.add_child(instance)
				cell_rig.meshes.append(batch)
				cell_rig.nodes.append(instance)
				meshes.append(batch)
				nodes.append(instance)
			for mark in cell_vehicle:
				var base: Transform3D = frames[mark]
				var xforms: Array = []
				for color in 3:
					# The lit dome stands a little proud of its unlit disc (scaled up
					# past it) so the active aspect still reads from a steep overview.
					xforms.append(base * Transform3D(Basis.IDENTITY.scaled(Vector3(1.18, 1.18, 1.3)), Vector3(0.0, LENS_Y[color], FRONT_Z)))
				var entry := {"node": int(mark.node), "arm": int(mark.arm), "xforms": xforms}
				cell_rig.entries.append(entry)
				entries.append(entry)
		var cell_ped: Array = ped_by_cell.get(cell, [])
		if not cell_ped.is_empty():
			for color in 2:
				var mesh_key := "pedestrian/lens/%d" % color
				if not cache.has(mesh_key): cache[mesh_key] = ped_lens_mesh(color == 1, LIT[0] if color == 0 else LIT[2])
				var mat_key := "ped_lens/%d" % color
				if not cache.has(mat_key): cache[mat_key] = _ped_lens_material(LIT[0] if color == 0 else LIT[2])
				var batch := MultiMesh.new()
				batch.transform_format = MultiMesh.TRANSFORM_3D
				batch.mesh = cache[mesh_key]
				batch.instance_count = cell_ped.size()
				batch.visible_instance_count = 0
				var instance := MultiMeshInstance3D.new()
				instance.multimesh = batch
				instance.material_override = cache[mat_key]
				instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				instance.visibility_range_begin = 0.0
				instance.visibility_range_end = SIGNAL_RANGE
				instance.custom_aabb = _cell_aabb(cell, heights[cell])
				instance.set_meta("traffic_lights_ped_lens", color)
				parent.add_child(instance)
				cell_rig.ped_meshes.append(batch)
				cell_rig.ped_nodes.append(instance)
				ped_meshes.append(batch)
				ped_nodes.append(instance)
			for mark in cell_ped:
				var base: Transform3D = frames[mark]
				var xforms: Array = []
				for color in 2:
					xforms.append(base * Transform3D(Basis.IDENTITY.scaled(Vector3(1.45, 1.45, 1.0)), Vector3(0.0, PED_LENS_Y[color], PED_FRONT_Z + 0.004)))
				var entry := {"node": int(mark.node), "crossing_index": int(mark.get("crossing_index", -1)), "xforms": xforms}
				cell_rig.ped_entries.append(entry)
				ped_entries.append(entry)
		cells.append(cell_rig)
	for instance in PostMounts.build(parent, supports, material, cache, SIGNAL_RANGE):
		instance.set_meta("traffic_lights_supports", instance.get_meta("post_support"))
	return {"cells": cells, "entries": entries, "meshes": meshes, "nodes": nodes, "ped_entries": ped_entries, "ped_meshes": ped_meshes, "ped_nodes": ped_nodes}


## The AABB of one spatial cell batch: the CELL square holding the post
## bases, widened by the part of a post that overhangs it, from the lowest
## footing to the highest post head of the cell (`range_y`).
static func _cell_aabb(cell: Vector2i, range_y := Vector2(0.0, 1.0)) -> AABB:
	return AABB(Vector3(cell.x * CELL - MODEL_PAD, range_y.x, cell.y * CELL - MODEL_PAD), Vector3(CELL + MODEL_PAD * 2.0, range_y.y - range_y.x, CELL + MODEL_PAD * 2.0))


## Rewrites the lit lens instances from the live aspects. `aspects_by_node`
## maps a junction node to its published state (a Dictionary whose "aspects"
## array holds one aspect per arm, see RoadTraffic) or a bare aspect int for
## that junction's posts; a missing entry falls back to red. Runs only when
## the aspect revision moved, and allocates no containers.
static func sync_lights(rig: Dictionary, aspects_by_node: Dictionary) -> void:
	if rig.is_empty(): return
	for cell_rig in rig.get("cells", []):
		var entries: Array = cell_rig.get("entries", [])
		var meshes: Array = cell_rig.get("meshes", [])
		if meshes.size() == 3:
			var reds := 0
			var yellows := 0
			var greens := 0
			for i in entries.size():
				var entry: Dictionary = entries[i]
				var aspect := TrafficLights.ASPECT_RED
				var published = aspects_by_node.get(entry.node)
				if published is Dictionary:
					var arms = published.get("aspects")
					if arms is PackedInt32Array and entry.arm >= 0 and entry.arm < arms.size(): aspect = arms[entry.arm]
				elif published is int:
					aspect = published
				var xforms: Array = entry.xforms
				match aspect:
					TrafficLights.ASPECT_RED_YELLOW:
						meshes[0].set_instance_transform(reds, xforms[0])
						reds += 1
						meshes[1].set_instance_transform(yellows, xforms[1])
						yellows += 1
					TrafficLights.ASPECT_GREEN:
						meshes[2].set_instance_transform(greens, xforms[2])
						greens += 1
					TrafficLights.ASPECT_YELLOW:
						meshes[1].set_instance_transform(yellows, xforms[1])
						yellows += 1
					_:
						meshes[0].set_instance_transform(reds, xforms[0])
						reds += 1
			meshes[0].visible_instance_count = reds
			meshes[1].visible_instance_count = yellows
			meshes[2].visible_instance_count = greens
		# Pedestrian figures in the same pass: the red standing figure while
		# the crossing is red, the green walking figure while it is green; a
		# missing entry falls back to red, like the vehicle aspects.
		var ped_entries: Array = cell_rig.get("ped_entries", [])
		var ped_meshes: Array = cell_rig.get("ped_meshes", [])
		if ped_meshes.size() == 2:
			var ped_reds := 0
			var ped_greens := 0
			for i in ped_entries.size():
				var entry: Dictionary = ped_entries[i]
				var green := false
				var published = aspects_by_node.get(entry.node)
				if published is Dictionary and published.has("ped_green"):
					green = bool(published.ped_green.get(entry.crossing_index, false))
				var xforms: Array = entry.xforms
				if green:
					ped_meshes[1].set_instance_transform(ped_greens, xforms[1])
					ped_greens += 1
				else:
					ped_meshes[0].set_instance_transform(ped_reds, xforms[0])
					ped_reds += 1
			ped_meshes[0].visible_instance_count = ped_reds
			ped_meshes[1].visible_instance_count = ped_greens


## Stands at the mark; the housing front (+Z) looks out along the arm.
static func frame(mark: Dictionary, height := 0.0) -> Transform3D:
	var facing := Vector3(mark.facing.x, 0.0, mark.facing.y).normalized()
	var side := Vector3.UP.cross(facing).normalized()
	return Transform3D(Basis(side, Vector3.UP, facing), Vector3(mark.position.x * SCALE, height, mark.position.y * SCALE))


## The static post of one LOD level. LOD 0 adds the stepped base collar, the
## recessed unlit discs and the hooded visors; winter adds the snow cap (and
## a dusting on the visors) in both levels.
static func mesh(lod: int, winter: bool) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Post: a slim square column from the ground to the housing bottom.
	_box(surface, Vector3(0, HOUSING_BOTTOM * 0.5, -0.018), Vector3(0.030, HOUSING_BOTTOM, 0.030), POST_COLOR)
	if lod == 0:
		_box(surface, Vector3(0, 0.022, -0.018), Vector3(0.085, 0.044, 0.085), COLLAR_COLOR)
		_box(surface, Vector3(0, 0.062, -0.018), Vector3(0.058, 0.040, 0.058), COLLAR_COLOR)
	var housing_h := HOUSING_TOP - HOUSING_BOTTOM
	var housing_y := HOUSING_BOTTOM + housing_h * 0.5
	_box(surface, Vector3(0, housing_y, 0), Vector3(HOUSING_WIDTH, housing_h, HOUSING_DEPTH), HOUSING)
	_box(surface, Vector3(0, housing_y, -FRONT_Z - 0.0045), Vector3(HOUSING_WIDTH - 0.015, housing_h - 0.02, 0.009), BACK)
	if lod == 0:
		# A darker front panel the unlit discs sit recessed in.
		_box(surface, Vector3(0, housing_y, FRONT_Z + 0.001), Vector3(0.095, 0.30, 0.004), PANEL)
		for color in 3:
			_disc(surface, Vector3(0, LENS_Y[color], FRONT_Z + 0.0035), LENS_R, UNLIT[color])
			_visor(surface, LENS_Y[color], SNOW if winter else Color(0, 0, 0, 0), winter)
	if winter:
		_box(surface, Vector3(0, HOUSING_TOP + 0.016, 0), Vector3(HOUSING_WIDTH + 0.023, 0.032, HOUSING_DEPTH + 0.023), SNOW)
	surface.generate_normals()
	return surface.commit()


## The static pedestrian post of one LOD level: a slim shorter post to the
## compact two-lens housing (0.34..0.58). LOD 0 adds the base collar, the
## recessed unlit discs and shallow visors; winter adds the snow cap (and a
## dusting on the visors) in both levels.
static func pedestrian_mesh(lod: int, winter: bool) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(surface, Vector3(0, PED_HOUSING_BOTTOM * 0.5, -0.015), Vector3(0.026, PED_HOUSING_BOTTOM, 0.026), POST_COLOR)
	if lod == 0:
		_box(surface, Vector3(0, 0.020, -0.015), Vector3(0.072, 0.040, 0.072), COLLAR_COLOR)
		_box(surface, Vector3(0, 0.056, -0.015), Vector3(0.050, 0.036, 0.050), COLLAR_COLOR)
	var housing_h := PED_HOUSING_TOP - PED_HOUSING_BOTTOM
	var housing_y := PED_HOUSING_BOTTOM + housing_h * 0.5
	_box(surface, Vector3(0, housing_y, 0), Vector3(PED_HOUSING_WIDTH, housing_h, PED_HOUSING_DEPTH), HOUSING)
	_box(surface, Vector3(0, housing_y, -PED_FRONT_Z - 0.0045), Vector3(PED_HOUSING_WIDTH - 0.015, housing_h - 0.02, 0.009), BACK)
	if lod == 0:
		_box(surface, Vector3(0, housing_y, PED_FRONT_Z + 0.001), Vector3(0.082, 0.20, 0.004), PANEL)
		for color in 2:
			_disc(surface, Vector3(0, PED_LENS_Y[color], PED_FRONT_Z + 0.0035), PED_LENS_R, PED_UNLIT[color])
			_ped_visor(surface, PED_LENS_Y[color], SNOW if winter else Color(0, 0, 0, 0), winter)
	if winter:
		_box(surface, Vector3(0, PED_HOUSING_TOP + 0.015, 0), Vector3(PED_HOUSING_WIDTH + 0.021, 0.030, PED_HOUSING_DEPTH + 0.021), SNOW)
	surface.generate_normals()
	return surface.commit()


## A shallow hood over one pedestrian lens, sized to the compact housing.
static func _ped_visor(surface: SurfaceTool, lens_y: float, snow: Color, winter: bool) -> void:
	var tilt := Basis(Vector3.RIGHT, 0.35)
	var depth := VISOR_OUT + PED_FRONT_Z + 0.010
	var center := Vector3(0, lens_y + 0.041, PED_FRONT_Z - 0.010 + depth * 0.5)
	_rbox(surface, center, Vector3(0.078, 0.006, depth), tilt, HOUSING)
	for side in [-1.0, 1.0]:
		_rbox(surface, center + tilt * Vector3(side * 0.036, -0.018, 0), Vector3(0.005, 0.036, depth - 0.005), tilt, HOUSING)
	if winter:
		var up := tilt * Vector3.UP
		_rbox(surface, center + up * 0.005, Vector3(0.075, 0.005, depth - 0.010), tilt, snow)


## The shared lit pedestrian lens: a glowing disc in the lit colour with
## a dark figure silhouette on it (standing for red, striding for green),
## built of thick limb quads and a round head proud of the housing front.
## Vertex colours carry the two tones (the batch material is white and
## unshaded), so the lens reads as a bright signal from the cab and from
## the overview, and the figure resolves as the player comes closer.
## Geometry is centred on the lens with a radius a little under PED_LENS_R.
static func ped_lens_mesh(walking: bool, disc_color: Color) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_disc(surface, Vector3(0.0, 0.0, 0.002), PED_LENS_R * 0.95, disc_color)
	var z := 0.004
	var ink := Color(0.13, 0.11, 0.10)
	_disc(surface, Vector3(0.0, 0.0155, z), 0.0075, ink)
	var shoulder := Vector2(0.0, 0.007)
	var hip := Vector2(0.002, -0.003) if walking else Vector2(0.0, -0.003)
	_limb(surface, shoulder, hip, 0.0062)
	if walking:
		_limb(surface, shoulder, Vector2(-0.012, 0.001), 0.0054)
		_limb(surface, shoulder, Vector2(0.013, 0.002), 0.0054)
		_limb(surface, hip, Vector2(0.012, -0.008), 0.0058)
		_limb(surface, Vector2(0.012, -0.008), Vector2(0.015, -0.019), 0.0058)
		_limb(surface, hip, Vector2(-0.010, -0.009), 0.0058)
		_limb(surface, Vector2(-0.010, -0.009), Vector2(-0.015, -0.018), 0.0058)
	else:
		_limb(surface, shoulder, Vector2(-0.0115, -0.001), 0.0054)
		_limb(surface, shoulder, Vector2(0.0115, -0.001), 0.0054)
		_limb(surface, hip, Vector2(-0.009, -0.019), 0.0058)
		_limb(surface, hip, Vector2(0.009, -0.019), 0.0058)
	surface.generate_normals()
	return surface.commit()


## One thick limb segment of a pedestrian figure, in the lens plane.
static func _limb(surface: SurfaceTool, a: Vector2, b: Vector2, width: float) -> void:
	var z := 0.004
	var dir := b - a
	if dir.length_squared() < 0.0000001: return
	var perp := dir.orthogonal().normalized() * width * 0.5
	var va := Vector3(a.x, a.y, z)
	var vb := Vector3(b.x, b.y, z)
	var off := Vector3(perp.x, perp.y, 0.0)
	_quad(surface, [va - off, vb - off, vb + off, va + off], Color(0.13, 0.11, 0.10))


## The pedestrian lens material: unshaded white, double-sided so the flat
## lens quads read from the front at any pitch; the lit colour and the
## dark figure ride on the mesh's vertex colours.
static func _ped_lens_material(_color: Color) -> StandardMaterial3D:
	var material := _lens_material(Color.WHITE)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.vertex_color_use_as_albedo = true
	return material


## A shallow hood over one lens: a tilted top slab and two cheeks, sticking
## VISOR_OUT past the housing front. In winter it carries a snow dusting.
static func _visor(surface: SurfaceTool, lens_y: float, snow: Color, winter: bool) -> void:
	var tilt := Basis(Vector3.RIGHT, 0.35)
	var depth := VISOR_OUT + FRONT_Z + 0.012
	var center := Vector3(0, lens_y + 0.047, FRONT_Z - 0.012 + depth * 0.5)
	_rbox(surface, center, Vector3(0.092, 0.007, depth), tilt, HOUSING)
	for side in [-1.0, 1.0]:
		_rbox(surface, center + tilt * Vector3(side * 0.043, -0.021, 0), Vector3(0.006, 0.042, depth - 0.006), tilt, HOUSING)
	if winter:
		var up := tilt * Vector3.UP
		_rbox(surface, center + up * 0.006, Vector3(0.088, 0.005, depth - 0.012), tilt, snow)


## A flat 8-sided disc in the housing front plane, facing +Z.
static func _disc(surface: SurfaceTool, center: Vector3, radius: float, color: Color) -> void:
	for i in 8:
		var a := TAU * float(i) / 8.0
		var b := TAU * float(i + 1) / 8.0
		_quad(surface, [center, center + Vector3(cos(a) * radius, sin(a) * radius, 0), center + Vector3(cos(b) * radius, sin(b) * radius, 0)], color)


## The shared lit lens: a slightly convex 8-sided dome proud of the housing
## front, so the active light glows from eye level and from above alike.
static func lens_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base_r := LENS_R + 0.0015
	var mid_r := LENS_R * 0.9
	for i in 8:
		var a := TAU * float(i) / 8.0
		var b := TAU * float(i + 1) / 8.0
		var base_a := Vector3(cos(a) * base_r, sin(a) * base_r, 0.002)
		var base_b := Vector3(cos(b) * base_r, sin(b) * base_r, 0.002)
		var mid_a := Vector3(cos(a) * mid_r, sin(a) * mid_r, 0.015)
		var mid_b := Vector3(cos(b) * mid_r, sin(b) * mid_r, 0.015)
		_quad(surface, [base_a, mid_a, mid_b, base_b], Color.WHITE)
		_quad(surface, [mid_a, Vector3(0, 0, 0.027), mid_b], Color.WHITE)
	surface.generate_normals()
	return surface.commit()


static func _lens_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	return material


static func _quad(surface: SurfaceTool, corners: Array, color: Color) -> void:
	var order := [0, 1, 2] if corners.size() == 3 else [0, 1, 2, 0, 2, 3]
	for index in order:
		surface.set_color(color)
		surface.add_vertex(corners[index])


static func _box(surface: SurfaceTool, center: Vector3, size: Vector3, color: Color) -> void:
	_rbox(surface, center, size, Basis.IDENTITY, color)


static func _rbox(surface: SurfaceTool, center: Vector3, size: Vector3, basis: Basis, color: Color) -> void:
	var h := size * 0.5
	var c := func(x: int, y: int, z: int) -> Vector3: return center + basis * Vector3(h.x * x, h.y * y, h.z * z)
	var faces := [
		[c.call(-1, -1, 1), c.call(1, -1, 1), c.call(1, 1, 1), c.call(-1, 1, 1)],
		[c.call(1, -1, -1), c.call(-1, -1, -1), c.call(-1, 1, -1), c.call(1, 1, -1)],
		[c.call(1, -1, 1), c.call(1, 1, 1), c.call(1, 1, -1), c.call(1, -1, -1)],
		[c.call(-1, -1, -1), c.call(-1, 1, -1), c.call(-1, 1, 1), c.call(-1, -1, 1)],
		[c.call(-1, 1, 1), c.call(1, 1, 1), c.call(1, 1, -1), c.call(-1, 1, -1)],
	]
	for face in faces: _quad(surface, face, color)
