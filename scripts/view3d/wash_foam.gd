extends Node3D
## Foam, rising soap bubbles and the last glint of the vehicles that are washed, in 3D: for
## each of at most two of them three small MultiMeshes of flat pictures that face the camera
## and move with its model. Made and
## drawn unseen during the preparation, so that the first wash does not wait for them;
## without a wash this is a comparison or two a frame.
const Art := preload("res://scripts/wash_art.gd")
const RoadKind := preload("res://scripts/road_kind.gd")
const SLOTS := 2
const CLUMPS := 96
const BUBBLES := 20
const STARS := 5
const WARM_FRAMES := 3
## Of the clumps that only stir, one part is written in each frame.
const PARTS := 6
const NOTHING := 0.00001
## Where foam lies, in metres on the vehicle: pieces of its top as [from x, to x, height,
## half width], and its sides as [half length, half width, from, to].
const TOPS := {
	"car": [[-0.35, -0.22, 0.23, 0.15], [-0.20, 0.16, 0.345, 0.13], [0.18, 0.35, 0.23, 0.15]],
	"bus": [[-0.55, 0.55, 1.0, 0.20]],
	RoadKind.TRUCK: [[0.20, 0.52, 0.87, 0.18], [0.20, 0.52, 0.87, 0.18], [-0.56, 0.10, 0.57, 0.24]],
}
const SIDES := {"car": [0.35, 0.185, 0.06, 0.24], "bus": [0.55, 0.25, 0.12, 0.95], RoadKind.TRUCK: [0.55, 0.25, 0.12, 0.62]}
const CLUMP_SIZE := {"car": 0.15, "bus": 0.30, RoadKind.TRUCK: 0.25}
## Bubbles end below the roof of the station.
const BUBBLE_TOP := 1.2

class Suds:
	var id := 0
	var kind := ""
	var clumps: MultiMeshInstance3D
	var bubbles: MultiMeshInstance3D
	var stars: MultiMeshInstance3D
	var foam := -1.0
	var part := 0
	func nodes() -> Array[MultiMeshInstance3D]:
		return [clumps, bubbles, stars]

var suds: Array[Suds] = []
var _warm := 0
var _patch: MeshInstance3D
var _busy := false


## `mud` is a material of vehicle_mud.gd: its shader is prepared together with the foam.
func warm_up(view, mud: Material) -> void:
	if suds.is_empty():
		var bright := StandardMaterial3D.new()
		bright.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bright.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bright.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		bright.billboard_keep_scale = true
		bright.vertex_color_use_as_albedo = true
		bright.albedo_texture = Art.SHEET
		bright.disable_receive_shadows = true
		for i in SLOTS:
			var one := Suds.new()
			one.clumps = _batch(_card(Art.CLUMP, 0.45), CLUMPS, bright)
			one.bubbles = _batch(_card(Art.BUBBLE), BUBBLES, bright)
			one.stars = _batch(_card(Art.STAR), STARS, bright)
			suds.append(one)
		_patch = MeshInstance3D.new()
		_patch.mesh = view._puff_mesh()
		_patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_patch.scale = Vector3.ONE * NOTHING
		_patch.custom_aabb = AABB(Vector3.ONE * -10000000.0, Vector3.ONE * 20000000.0)
		add_child(_patch)
	_patch.material_override = view.vertex_material()
	_patch.material_overlay = mud
	_warm = WARM_FRAMES
	_patch.visible = true
	for one in suds:
		if one.id != 0: continue
		_put_away(one)
		for node in one.nodes():
			node.custom_aabb = AABB(Vector3.ONE * -1000.0, Vector3.ONE * 2000.0)
			node.visible = true


## One frame; `washed` are the poses with some foam or glint.
func sync(view, washed: Array) -> void:
	if suds.is_empty(): return
	if _warm > 0:
		_warm -= 1
		if _warm == 0:
			_patch.visible = false
			for one in suds:
				if one.id == 0: _hide(one)
	if washed.is_empty() and not _busy: return
	_busy = not washed.is_empty()
	for one in suds:
		if one.id != 0 and not washed.any(func(pose): return pose.id == one.id): _hide(one)
	for pose in washed:
		var mine: Suds = null
		for one in suds:
			if one.id == pose.id: mine = one
		if mine == null:
			for one in suds:
				if one.id == 0: mine = one
			# The vehicle the child drives always gets foam, another one gives its place up.
			if mine == null and pose.driven: mine = suds[0]
			if mine == null: continue
			mine.id = pose.id
			mine.kind = pose.kind
			_put_away(mine)
			for node in mine.nodes(): node.custom_aabb = AABB(Vector3(-1.0, -0.1, -0.7), Vector3(2.0, 1.7, 1.4))
		_show(view, mine, pose)


func _show(view, one: Suds, pose) -> void:
	var model: Node3D = view.models[pose.id]
	# From its own cab the foam is on the windscreen (wash_windscreen.gd).
	var seen: bool = view._cab_subject != pose.id and int(model.get_meta("lod_level", 0)) < 2
	one.clumps.visible = seen and pose.foam > 0.0
	one.bubbles.visible = one.clumps.visible
	one.stars.visible = seen and pose.shine > 0.0
	if not seen: return
	for node in one.nodes(): node.transform = model.transform
	var light: Color = Art.LIGHT.get(view.source.day_phase, Color.WHITE)
	if one.clumps.visible:
		var all: bool = pose.foam != one.foam
		one.foam = pose.foam
		one.part = (one.part + 1) % PARTS
		for i in range(0 if all else one.part, CLUMPS, 1 if all else PARTS): _clump(one, i, pose, light)
		for i in BUBBLES:
			var age := fposmod(pose.wash_clock / Art.RISE_SECONDS + Art.spread(i, 5), 1.0)
			var side: Array = SIDES[one.kind]
			var at := Vector3((Art.spread(i, 6) - 0.5) * 2.2 * float(side[0]) + sin(pose.wash_clock * 1.6 + i) * 0.03, lerpf(side[3] * 0.8, BUBBLE_TOP, age), (Art.spread(i, 9) - 0.5) * 2.0 * (side[1] + 0.12))
			var size: float = lerpf(0.05, 0.12, Art.spread(i, 7)) * pose.foam * sin(PI * minf(1.0, age * 1.1 + 0.05))
			one.bubbles.multimesh.set_instance_transform(i, _at(at, size))
			one.bubbles.multimesh.set_instance_color(i, Art.TINTS[i % 4] * light)
	if one.stars.visible:
		var tops: Array = TOPS[one.kind]
		for i in STARS:
			var top: Array = tops[i % tops.size()]
			var at := Vector3(lerpf(top[0], top[1], Art.spread(i, 11)), top[2] + 0.03, top[3] * (1.0 if i % 2 == 0 else -1.0))
			one.stars.multimesh.set_instance_transform(i, _at(at, 0.26 * Art.star_size(i, pose.shine)))
			one.stars.multimesh.set_instance_color(i, light)


## Half of the foam lies on top, the rest slides slowly down the sides.
func _clump(one: Suds, i: int, pose, light: Color) -> void:
	var there := smoothstep(Art.spread(i, 1) * 0.6, Art.spread(i, 1) * 0.6 + 0.4, pose.foam)
	var size: float = CLUMP_SIZE[one.kind] * lerpf(0.6, 1.35, Art.spread(i, 4)) * there * (1.0 + 0.1 * sin(pose.wash_clock * 2.4 + i * 1.7))
	var at: Vector3
	if i % 2 == 0:
		var tops: Array = TOPS[one.kind]
		var top: Array = tops[(i / 2) % tops.size()]
		var across := Art.spread(i, 3) * 2.0 - 1.0
		# On the bed of a truck only along its rails, never through its load.
		if one.kind == RoadKind.TRUCK and top[0] < 0.0: across = signf(across)
		at = Vector3(lerpf(top[0], top[1], Art.spread(i, 2)), top[2] - size * 0.15, across * top[3])
	else:
		var side: Array = SIDES[one.kind]
		var down := fposmod(Art.spread(i, 3) + pose.wash_clock * 0.09, 1.0)
		at = Vector3((Art.spread(i, 2) * 2.0 - 1.0) * side[0], lerpf(side[3], side[2], down), side[1] * (1.0 if i % 4 == 1 else -1.0))
		size *= 0.8 * smoothstep(0.0, 0.15, down) * (1.0 - smoothstep(0.85, 1.0, down))
	one.clumps.multimesh.set_instance_transform(i, _at(at, size))
	one.clumps.multimesh.set_instance_color(i, light)


func _put_away(one: Suds) -> void:
	one.foam = -1.0
	for node in one.nodes():
		for i in node.multimesh.instance_count: node.multimesh.set_instance_transform(i, _at(Vector3.ZERO, 0.0))


func _hide(one: Suds) -> void:
	one.id = 0
	for node in one.nodes(): node.visible = false


static func _at(place: Vector3, size: float) -> Transform3D:
	return Transform3D(Basis.from_scale(Vector3.ONE * maxf(size, NOTHING)), place)


func _batch(mesh: Mesh, count: int, material: Material = null) -> MultiMeshInstance3D:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = mesh
	batch.instance_count = count
	var node := MultiMeshInstance3D.new()
	node.multimesh = batch
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = false
	add_child(node)
	return node


## A square of side 1 showing one cell of the picture, `near` in front of its middle: foam
## bulges out of the body instead of being cut by it.
static func _card(cell: Rect2, near := 0.0) -> ArrayMesh:
	var sheet := Art.SHEET.get_size()
	var from := cell.position / sheet
	var to := cell.end / sheet
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.5, 0.5, near), Vector3(0.5, 0.5, near), Vector3(0.5, -0.5, near), Vector3(-0.5, -0.5, near)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([from, Vector2(to.x, from.y), to, Vector2(from.x, to.y)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
