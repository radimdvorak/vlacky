extends RefCounted
## What carries a sign or signal post above the ground: a bracket in the side of
## a road bridge deck, or a pole down into the earth bank of a ramp. One batch
## per kind and cell, made only for raised posts.
const SCALE := 0.02
const GROUND := 0
const DECK := 1
const RAMP := 2
## Lower than this the post stands on the ground, as on a flat road.
const RAISED := 0.02
## The bracket hangs no lower than the deck beam (0.13 under the road).
const BRACKET_DEPTH := 0.12
## Where the bracket starts, from the road centre: inside the deck beam.
const BRACKET_FROM := 28.0
## Behind the post, how far the bracket reaches past it.
const BRACKET_PAST := 0.045
const FOOTING := 0.045
const FOOT_Y := -0.02
const COLORS := {"bracket": Color("998567"), "footing": Color("676a68")}


## The height of a mark's road and what holds the post there.
static func anchor(mark: Dictionary, infrastructure) -> Dictionary:
	var road := int(mark.get("road", -1))
	if infrastructure == null or road < 0 or road >= infrastructure.road_curves.size(): return {"y": 0.0, "mount": GROUND}
	var offset := float(mark.offset)
	var height: float = infrastructure.road_height(road, offset)
	if height <= RAISED: return {"y": 0.0, "mount": GROUND}
	var curve: Curve2D = infrastructure.road_curves[road]
	var deck: bool = infrastructure._under_deck(infrastructure.road_spans.get(road, []), offset, curve.get_baked_length(), infrastructure._road_closed(road))
	return {"y": height, "mount": DECK if deck else RAMP}


static func bottom(anchor_value: Dictionary) -> float:
	return anchor_value.y - BRACKET_DEPTH if anchor_value.mount == DECK else FOOT_Y


## Adds the support of one post to `groups`. `post` is its frame at road height
## (+X away from the road), `post_z` where the pole stands behind it and `rise`
## how far a post on a deck sits above the bracket.
static func add(groups: Dictionary, cell: Vector2i, mark: Dictionary, post: Transform3D, mount: int, post_z: float, rise: float) -> void:
	if mount == DECK:
		var inner: float = (float(mark.side) - BRACKET_FROM) * SCALE
		_put(groups, "bracket", cell, post, Vector3((BRACKET_PAST - inner) * 0.5, -BRACKET_DEPTH * 0.5, post_z), Vector3(inner + BRACKET_PAST, BRACKET_DEPTH, 0.09))
		if rise > 0.0: _put(groups, "bracket", cell, post, Vector3(0.0, rise * 0.5, post_z), Vector3(0.06, rise, 0.06))
	else:
		var height := post.origin.y - FOOT_Y
		_put(groups, "footing", cell, post, Vector3(0.0, -height * 0.5, post_z), Vector3(FOOTING, height, FOOTING))


static func _put(groups: Dictionary, kind: String, cell: Vector2i, post: Transform3D, center: Vector3, size: Vector3) -> void:
	var key := [kind, cell]
	if not groups.has(key): groups[key] = []
	groups[key].append(post * Transform3D(Basis.from_scale(size), center))


static func build(parent: Node3D, groups: Dictionary, material: Material, cache: Dictionary, range_end: float) -> Array[MultiMeshInstance3D]:
	var result: Array[MultiMeshInstance3D] = []
	var keys: Array = groups.keys()
	keys.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and (a[1].x < b[1].x or (a[1].x == b[1].x and a[1].y < b[1].y))))
	for key in keys:
		var kind: String = key[0]
		var mesh_key := "support/%s" % kind
		if not cache.has(mesh_key): cache[mesh_key] = _box(COLORS[kind])
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = cache[mesh_key]
		batch.instance_count = groups[key].size()
		for i in batch.instance_count: batch.set_instance_transform(i, groups[key][i])
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = batch
		instance.material_override = material
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.visibility_range_end = range_end
		instance.set_meta("post_support", kind)
		parent.add_child(instance)
		result.append(instance)
	return result


## A unit box in one colour.
static func _box(color: Color) -> ArrayMesh:
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE
	var arrays := cube.get_mesh_arrays()
	var colors := PackedColorArray()
	colors.resize(arrays[Mesh.ARRAY_VERTEX].size())
	colors.fill(color)
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
