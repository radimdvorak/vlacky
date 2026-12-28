extends Node3D
## The piles of Free Drive in 3D: three MultiMeshes of a fixed size, so at most three draw
## calls and no shadow pass: the heaps, a soft shade on the ground below them, and the
## leaves, straws or lumps of snow that lie on them and fly. Only what changes is written:
## a pile standing or lying still costs nothing, and without any pile this is a comparison.
## The Y column of a flat piece stays vertical however it tumbles, and its normal with it
## (as in field_crops.gd), so it is lit like the ground in any light and never turns dark.
const Piles := preload("res://scripts/drive_piles.gd")
const Art := preload("res://scripts/drive_pile_art.gd")
const SCALE := preload("res://scripts/world_scale.gd").SCALE
const STAGES := 32
const RINGS := 6
const SIDES := 18
## Above the tyre tracks (-0.002); lying pieces a hair above that.
const SHADE_HEIGHT := 0.001
const LYING := 0.006
## Pictures under the notice of a new view that already draw the batches, unseen.
const WARM_FRAMES := 3
## How far the pieces of a burst can get from its middle, in metres.
const REACH := 4.0

var heaps: MultiMeshInstance3D
var shades: MultiMeshInstance3D
var bits: MultiMeshInstance3D
## Piles written so far (the checks read it).
var writes := 0
var _season := ""
var _shown := PackedInt32Array()
var _clock := -1.0
var _revision := -1
var _warm := 0
var _specular := -1

static var _meshes: Dictionary = {}


## Builds everything a burst needs and draws it unseen a few times, so that the first pile
## met does not wait for a mesh or a shader. `material` is the shared one of the view.
func warm_up(season: String, material: StandardMaterial3D) -> void:
	if not Art.LOOKS.has(season): return
	if heaps == null:
		_shown.resize(Piles.MOST)
		heaps = _batch(Piles.MOST)
		shades = _batch(Piles.MOST)
		bits = _batch(Piles.MOST * Art.PIECES, true)
		var shade := StandardMaterial3D.new()
		shade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		shade.blend_mode = BaseMaterial3D.BLEND_MODE_MUL
		shade.disable_fog = true
		shade.disable_receive_shadows = true
		shade.render_priority = -1
		shades.material_override = shade
	heaps.material_override = material
	if _specular != material.specular_mode:
		_specular = material.specular_mode
		# Both sides of a piece are in its mesh: a side seen from behind would be lit as if
		# it faced the ground.
		var thin: StandardMaterial3D = material.duplicate()
		thin.cull_mode = BaseMaterial3D.CULL_BACK
		bits.material_override = thin
	if season != _season:
		_season = season
		var look: Dictionary = Art.LOOKS[season]
		heaps.multimesh.mesh = _mesh(season + "_heap", _heap.bind(look))
		shades.multimesh.mesh = _mesh("shade", _disc)
		(shades.material_override as StandardMaterial3D).albedo_texture = _shade(season, look.shade)
		bits.multimesh.mesh = _mesh(season + "_bit", _lump if season == "winter" else _leaf.bind(0.6, 0.45) if season == "autumn" else _leaf.bind(0.13, 0.8))
		var table := Art.pieces(season)
		for i in Piles.MOST * Art.PIECES:
			bits.multimesh.set_instance_color(i, look.colors[table[i % Art.PIECES].color])
		for i in Piles.MOST: _put_away(i)
	_warm = WARM_FRAMES
	_revision = -1
	for node in [heaps, shades, bits]:
		node.custom_aabb = AABB(Vector3.ONE * -1000.0, Vector3.ONE * 2000.0)
		node.visible = true


## One frame.
func sync(piles: Piles, season: String) -> void:
	if heaps == null: return
	if _warm > 0:
		_warm -= 1
		if _warm > 0 and piles.is_empty(): return
	if piles.is_empty() or season != _season or piles.season != _season:
		if heaps.visible and _warm == 0:
			for node in [heaps, shades, bits]: node.visible = false
		return
	if piles.revision != _revision:
		_revision = piles.revision
		_frame(piles)
	elif piles.clock == _clock: return
	_clock = piles.clock
	for i in Piles.MOST:
		var pile := piles.piles[i]
		if pile.state == Piles.NONE:
			if _shown[i] != 0:
				_put_away(i)
			continue
		var share := piles.share(pile)
		var flying := pile.state == Piles.BURST and piles.age(pile) <= Art.flight(season, pile.force) + 0.2
		var now := -1 if flying else pile.serial * (STAGES + 1) + ceili(share * STAGES)
		if now != -1 and now == _shown[i]: continue
		_shown[i] = now
		writes += 1
		if pile.state == Piles.WHOLE: _write_whole(i, pile, smoothstep(0.0, 1.0, share))
		else: _write_burst(i, pile, piles.age(pile), share)


func _frame(piles: Piles) -> void:
	var box := AABB()
	for pile in piles.piles:
		if pile.state == Piles.NONE: continue
		var around := AABB(Vector3(pile.at.x * SCALE - REACH, -0.1, pile.at.y * SCALE - REACH), Vector3(REACH * 2.0, 2.5, REACH * 2.0))
		box = box.merge(around) if box.has_surface() else around
	for node in [heaps, shades, bits]:
		node.custom_aabb = box
		node.visible = true


func _put_away(slot: int) -> void:
	_shown[slot] = 0
	var nothing := Transform3D(Basis.from_scale(Vector3.ONE * 0.00001), Vector3(0, -1, 0))
	heaps.multimesh.set_instance_transform(slot, nothing)
	shades.multimesh.set_instance_transform(slot, nothing)
	for i in Art.PIECES: bits.multimesh.set_instance_transform(slot * Art.PIECES + i, nothing)


## The heap itself `whole` high, with the shade of its foot.
func _write_heap(slot: int, pile: Piles.Pile, whole: float) -> void:
	var size := maxf(pile.radius * SCALE * lerpf(0.5, 1.0, whole), 0.00001) if whole > 0.01 else 0.00001
	var turned := Basis(Vector3.UP, -pile.turn)
	var at := Vector3(pile.at.x * SCALE, 0.0, pile.at.y * SCALE)
	heaps.multimesh.set_instance_transform(slot, Transform3D(turned.scaled_local(Vector3(size, size * maxf(whole, 0.001), size)), at))
	size *= 1.3 * whole
	shades.multimesh.set_instance_transform(slot, Transform3D(turned.scaled_local(Vector3(maxf(size, 0.00001), 1.0, maxf(size, 0.00001))), at + Vector3(0, SHADE_HEIGHT, 0)))


func _write_whole(slot: int, pile: Piles.Pile, share: float) -> void:
	_write_heap(slot, pile, share)
	var table := Art.pieces(_season)
	var size := pile.radius * SCALE * maxf(share, 0.001)
	var middle := Vector3(pile.at.x * SCALE, 0.0, pile.at.y * SCALE)
	var height: float = Art.LOOKS[_season].height
	var round := _season == "winter"
	for i in Art.PIECES:
		var piece := table[i]
		var side := Vector2.from_angle(piece.angle + pile.turn)
		var reach := piece.reach * 0.97 * Art.lobes(piece.angle)
		var at := middle + Vector3(side.x * reach, Art.slope(piece.reach) * height, side.y * reach) * size
		var bit := piece.size * SCALE * share
		if round:
			if not Art.on_top(piece, _season): bit = 0.0
			bits.multimesh.set_instance_transform(slot * Art.PIECES + i, Transform3D(Basis.from_scale(Vector3.ONE * maxf(bit * 1.25, 0.00001)), at - Vector3(0, bit * 0.7, 0)))
			continue
		# Lying along the slope below it.
		var fall := (Art.slope(piece.reach + 0.05) - Art.slope(piece.reach - 0.05)) * 10.0 * height
		var long := Vector2.from_angle(piece.yaw)
		var wide := long.orthogonal()
		bits.multimesh.set_instance_transform(slot * Art.PIECES + i, Transform3D(Basis(
			Vector3(wide.x, wide.dot(side) * fall, wide.y) * bit, Vector3(0, maxf(bit, 0.00001), 0), Vector3(long.x, long.dot(side) * fall, long.y) * bit), at + Vector3(0, 0.008, 0)))


func _write_burst(slot: int, pile: Piles.Pile, age: float, share: float) -> void:
	_write_heap(slot, pile, Art.heap(age, pile.force))
	var table := Art.pieces(_season)
	var round := _season == "winter"
	for i in Art.PIECES:
		var bit := table[i].size * SCALE * (Art.kept(i, share) if share < 1.0 else 1.0)
		bits.multimesh.set_instance_transform(slot * Art.PIECES + i, pose(table[i], _season, round, pile, age, maxf(bit, 0.00001), LYING + i * 0.00004))


## Where and how one piece of a burst pile is, in the air or `lying` above the ground;
## `bit` is its size.
static func pose(piece: Art.Piece, season: String, round: bool, pile: Piles.Pile, age: float, bit: float, lying: float) -> Transform3D:
	var done := Art.progress(piece, season, pile.force, age)
	var place := Art.place(piece, season, pile, done)
	var at := Vector3((pile.at.x + place.x) * SCALE, place.y * SCALE + lying, (pile.at.y + place.z) * SCALE)
	if round: return Transform3D(Basis.from_scale(Vector3.ONE * bit), at)
	var left := 1.0 - done
	var long := Vector2.from_angle(piece.yaw + piece.spin * 0.25 * left)
	var tilt := piece.spin * left
	var flat := cos(tilt) * bit
	return Transform3D(Basis(Vector3(-long.y, 0.0, long.x) * bit, Vector3(0, bit, 0), Vector3(long.x * flat, sin(tilt) * bit, long.y * flat)), at)


# --- Meshes ---------------------------------------------------------------------

func _batch(count: int, colored := false) -> MultiMeshInstance3D:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = colored
	batch.instance_count = count
	var node := MultiMeshInstance3D.new()
	node.multimesh = batch
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


static func _mesh(key: String, make: Callable) -> ArrayMesh:
	if not _meshes.has(key): _meshes[key] = make.call()
	return _meshes[key]


static func _surface(points: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray, indices: PackedInt32Array, places := PackedVector2Array()) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	if not places.is_empty(): arrays[Mesh.ARRAY_TEX_UV] = places
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## A soft heap of radius 1, darker towards its foot.
static func _heap(look: Dictionary) -> ArrayMesh:
	var points := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for ring in RINGS + 1:
		var reach := float(ring) / RINGS
		for side in SIDES:
			var angle := TAU * side / SIDES
			var out := reach * lerpf(1.0, Art.lobes(angle), reach)
			points.append(Vector3(cos(angle) * out, Art.slope(reach) * look.height, sin(angle) * out))
			colors.append(look.body.lerp(look.foot, smoothstep(0.25, 1.0, reach)))
			if ring == RINGS: continue
			var next := (side + 1) % SIDES
			for corner in [side, side + SIDES, next + SIDES, side, next + SIDES, next]: indices.append(ring * SIDES + corner)
	var normals := PackedVector3Array()
	for ring in RINGS + 1:
		var reach := float(ring) / RINGS
		var fall := (Art.slope(reach + 0.05) - Art.slope(reach - 0.05)) * 10.0 * float(look.height)
		# Leaning up, or the far side would be black in a low sun.
		for side in SIDES: normals.append((Vector3(-fall * cos(TAU * side / SIDES), 1.0, -fall * sin(TAU * side / SIDES)) + Vector3.UP * 0.6).normalized())
	return _surface(points, normals, colors, indices)


## A leaf (or a straw when thin) of length 2 along Z with raised edges, in both windings.
static func _leaf(width: float, shoulder: float) -> ArrayMesh:
	var points := PackedVector3Array([Vector3(0, 0, -1), Vector3(width, 0.14, -shoulder + 0.25), Vector3(width * 0.7, 0.12, shoulder), Vector3(0, 0, 1), Vector3(-width * 0.7, 0.12, shoulder), Vector3(-width, 0.14, -shoulder + 0.25)])
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	for i in points.size():
		normals.append(Vector3.UP)
		colors.append(Color.WHITE)
	var indices := PackedInt32Array()
	for corners in [[0, 1, 5], [1, 2, 5], [2, 4, 5], [2, 3, 4]]:
		indices.append_array(PackedInt32Array([corners[0], corners[1], corners[2], corners[2], corners[1], corners[0]]))
	return _surface(points, normals, colors, indices)


## A round lump of snow, bluish below. Its normals lean up like those of the puffs.
static func _lump() -> ArrayMesh:
	const AROUND := 9
	const LEVELS := [[0.72, 0.69], [1.0, 0.0], [0.72, -0.69]]
	var points := PackedVector3Array([Vector3.UP])
	for level in LEVELS:
		for i in AROUND: points.append(Vector3(cos(TAU * i / AROUND) * level[0], level[1], sin(TAU * i / AROUND) * level[0]))
	points.append(Vector3.DOWN)
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	for point in points:
		normals.append(point.normalized().lerp(Vector3.UP, 0.75).normalized() if point.y > -0.9 else Vector3.UP)
		colors.append(Color("b6cce6").lerp(Color.WHITE, smoothstep(-1.0, 0.5, point.y)))
	var indices := PackedInt32Array()
	for i in AROUND:
		var next := (i + 1) % AROUND
		for corner in [0, 1 + i, 1 + next, 1 + AROUND * 2 + i, 1 + AROUND * 3, 1 + AROUND * 2 + next]: indices.append(corner)
		for level in [1, 1 + AROUND]:
			for corner in [level + i, level + AROUND + i, level + AROUND + next, level + i, level + AROUND + next, level + next]: indices.append(corner)
	return _surface(points, normals, colors, indices)


static func _disc() -> ArrayMesh:
	var up := PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	var white := PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE])
	return _surface(PackedVector3Array([Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)]), up, white,
		PackedInt32Array([0, 1, 2, 0, 2, 3]), PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]))


## White where the ground stays as it is: to be multiplied with it.
static var _textures: Dictionary = {}

static func _shade(season: String, color: Color) -> ImageTexture:
	if _textures.has(season): return _textures[season]
	const SIZE := 48
	var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	for y in SIZE:
		for x in SIZE:
			var off := (Vector2(x, y) + Vector2.ONE * 0.5) / SIZE * 2.0 - Vector2.ONE
			image.set_pixel(x, y, Color.WHITE.lerp(color, 1.0 - smoothstep(0.6, 1.0, off.length())))
	image.generate_mipmaps()
	_textures[season] = ImageTexture.create_from_image(image)
	return _textures[season]
