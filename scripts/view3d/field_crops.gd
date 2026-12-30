extends RefCounted
## Crops of the 3D fields: clumps of stalks that can lie down under a driven vehicle.
##
## One MultiMesh instance is a clump of several stalks. All clumps of a season share
## one mesh per detail level, and each block of `BLOCK_CELLS` cells is one draw call.
## Every normal of the mesh points up and every instance basis keeps its Y column
## vertical, so a standing, lying or rising clump is always lit like the ground under
## it: no dark facets and no flicker with the ordinary shared material. The lean of the
## stalks is part of the mesh (towards local +X): a clump lies down by getting lower and
## longer along the drive.
##
## Pressing is live state. It never enters `WorldView.signature()`, the scenery cache or
## a save; after a rebuild all crops stand until the caller applies its tracks again.

const TreeLayout := preload("res://scripts/tree_layout.gd")
const WorldScale := preload("res://scripts/world_scale.gd")
const CELL := TreeLayout.CELL
const SCALE := WorldScale.SCALE
## Field cells along one side of a block (one MultiMesh).
const BLOCK_CELLS := 8
const ROWS := 6
const ROW_WIDTH := CELL / ROWS
## Floats of one instance in `MultiMesh.buffer`: a 3 x 4 transform and a colour.
const STRIDE := 16

## Simulation seconds a pressed clump stays flat, and how long it then rises.
const HOLD_SECONDS := 180.0
const RISE_SECONDS := 40.0
## A lying clump: its height against the standing one, and its length along the drive.
const FLAT_HEIGHT := 0.17
const FLAT_LENGTH := 2.3
const FLAT_SHADE := 0.8
## A flat clump pressed again within this time (the same wheels) is not written again.
const REPRESS_SECONDS := 1.0
## Every rising clump is written at least this often, in simulation seconds.
const RISE_TICK := 0.25

## Range in which the crops draw; winter tips are pale and low, so they end sooner.
const RANGE := 42.0
const WINTER_RANGE := 28.0
## The full clump draws up to this distance from the middle of its block, a clump of
## fewer and wider stalks beyond it. From `THIN_FROM` on, whole clumps drop out evenly
## until `THIN_LEAST` of them remain at the end of the range.
const NEAR := 11.0
const THIN_FROM := 16.0
const THIN_LEAST := 0.5
## Order in which clumps drop out, by row and place in the row (0 stays longest).
const THIN_ORDER := [[0, 4, 2, 6], [3, 7, 1, 5]]
const TIERS := 8

## `per_row` is the number of clumps along a cell. Heights and radii are in metres.
## `near` and `far` count the stalks of the two detail levels.
const LOOKS := {
	"spring": {"per_row": 6, "near": 6, "far": 3, "height": 0.085, "lean": 0.35, "spread": 0.068, "radius": 0.013, "ring": 0.45, "jitter": 2.0, "turn": true,
		"foot": "83ad50", "side": "98c65f", "tip": "b9de80", "ground": "b7d07a", "wave": 0.10},
	"summer": {"per_row": 6, "near": 6, "far": 3, "height": 0.215, "lean": 0.22, "spread": 0.066, "radius": 0.017, "ring": 0.62, "jitter": 2.0, "turn": true,
		"foot": "b5933f", "side": "e2b952", "tip": "f3d67c", "ground": "cfa84f", "wave": 0.10},
	"autumn": {"per_row": 6, "near": 5, "far": 2, "height": 0.060, "lean": 0.18, "spread": 0.072, "radius": 0.012, "ring": 0.70, "jitter": 0.5, "turn": false,
		"foot": "bd9450", "side": "d9b46c", "tip": "e8cc8c", "ground": "c4a15c", "wave": 0.05},
	"winter": {"per_row": 3, "near": 3, "far": 2, "height": 0.042, "lean": 0.20, "spread": 0.050, "radius": 0.008, "ring": 0.60, "jitter": 1.0, "turn": false,
		"foot": "d3c9ae", "side": "d8c69c", "tip": "e6dab8", "ground": "dfe6de", "wave": 0.03}}
## `RenderOptions.field_style` from which these crops replace the earlier boxes.
const STYLE := 3


## One MultiMesh of the current build. `buffer` and `cells` belong to the scenery cache
## and are never changed; the pressed state lives only in the MultiMesh and `_lying`.
class Block:
	var multi: MultiMesh
	var node: MultiMeshInstance3D
	var buffer: PackedFloat32Array
	var tiers: PackedInt32Array
	var center := Vector3.ZERO
	var near := true
	var shown := -1


class Lying:
	var block: Block
	var index := 0
	var key := 0
	var angle := 0.0
	var since := 0.0
	## What was last written: 0 lies flat, 1 stands.
	var up := 0.0


var view
## Number of builds so far; a caller that keeps tracks applies them again when it changes.
var builds := 0
## Instances written by the last press() and by the last step(), for tests and probes.
var press_writes := 0
var step_writes := 0
var _blocks: Array[Block] = []
## Field cell -> [block number, its instances].
var _cells: Dictionary = {}
var _clock := 0.0
## Clump key -> Lying. Each record waits in one bucket (by the second its hold ends)
## or is in `_rising`.
var _lying: Dictionary = {}
var _buckets: Dictionary = {}
var _second := 0
var _rising: Array[Lying] = []
var _cursor := 0
var _meshes: Dictionary = {}
var _lod_at := Vector3.INF


## Starts a new build: forgets the blocks and with them everything pressed.
func begin(renderer) -> void:
	view = renderer
	builds += 1
	_blocks.clear()
	_cells.clear()
	_forget()
	_lod_at = Vector3.INF


func _forget() -> void:
	_lying.clear()
	_buckets.clear()
	_rising.clear()
	_cursor = 0


## Colour of a field tile under the crops: near their own tone, so neither the gaps close
## up nor the end of their range stand out, with half of the difference between cells.
static func ground(season: String, tile: Color, field: Color) -> Color:
	var wanted := Color(LOOKS[season].ground)
	return (wanted + (tile - field) * 0.5).clamp()


static func supports(style: int) -> bool:
	return style >= STYLE


## The instances of one block, ready for the MultiMesh. `cells` holds [cell, open] pairs,
## open meaning that nothing in the cell needs `clear_at`. The result depends only on the
## arguments, so the scenery keeps it in its chunk cache.
static func layout(cells: Array, season: String, clear_at: Callable) -> Dictionary:
	var look: Dictionary = LOOKS[season]
	var per_row: int = look.per_row
	var step := CELL / per_row
	var jitter: float = look.jitter
	var turn: bool = look.turn
	var wave_depth: float = look.wave
	# The tier of every place in a cell, and one buffer with room for a full block: each
	# tier fills its own stretch, and the stretches close up where clumps are missing.
	var places := PackedInt32Array()
	var room := PackedInt32Array()
	room.resize(TIERS)
	for row in ROWS:
		for place in per_row:
			var tier: int = THIN_ORDER[row % 2][place % 4]
			places.append(tier)
			room[tier] += cells.size()
	var starts := PackedInt32Array()
	var total := 0
	for tier in TIERS:
		starts.append(total)
		total += room[tier] * STRIDE
	var ends := starts.duplicate()
	var filled := PackedFloat32Array()
	filled.resize(total)
	var owners: Array = []
	for tier in TIERS: owners.append(PackedInt32Array())
	for number in cells.size():
		var cell: Vector2i = cells[number][0]
		var open: bool = cells[number][1]
		var corner := Vector2(cell) * CELL
		var noise := hash(Vector3i(cell.x, cell.y, 5407)) & 0x7fffffff
		for row in ROWS:
			for place in per_row:
				noise = (noise * 1103515245 + 12345) & 0x7fffffff
				var a := float((noise >> 7) & 1023) / 1023.0
				var b := float((noise >> 17) & 1023) / 1023.0
				noise = (noise * 1103515245 + 12345) & 0x7fffffff
				var c := float((noise >> 7) & 1023) / 1023.0
				var d := float((noise >> 17) & 1023) / 1023.0
				# Every second row is shifted by half a step, so no gaps line up.
				var x := corner.x + (row + 0.5) * ROW_WIDTH + (a - 0.5) * jitter
				var z := corner.y + (place + (0.25 if row % 2 == 0 else 0.75)) * step + (b - 0.5) * jitter
				if not (open or clear_at.call(Vector2(x, z))): continue
				var wave := sin(x * 0.021 + 1.3 * sin(z * 0.013))
				var height := (0.88 + 0.24 * c) * (1.0 + 0.05 * wave)
				var shade := 1.0 + (d - 0.5) * 0.06 + wave * wave_depth * 0.5
				var cosine := 1.0
				var sine := 0.0
				if turn:
					cosine = cos(d * TAU)
					sine = sin(d * TAU)
				elif d > 0.5: cosine = -1.0
				var tier := places[row * per_row + place]
				var at := ends[tier]
				ends[tier] = at + STRIDE
				# A 3 x 4 transform by rows and a colour; what is not written stays zero.
				filled[at] = cosine
				filled[at + 2] = sine
				filled[at + 3] = x * SCALE
				filled[at + 5] = height
				filled[at + 8] = -sine
				filled[at + 10] = cosine
				filled[at + 11] = z * SCALE
				filled[at + 12] = shade
				filled[at + 13] = shade
				filled[at + 14] = shade
				filled[at + 15] = 1.0
				owners[tier].append(number)
	var buffer := PackedFloat32Array()
	var tiers := PackedInt32Array()
	var by_cell: Array = []
	for number in cells.size(): by_cell.append(PackedInt32Array())
	var index := 0
	for tier in TIERS:
		buffer.append_array(filled.slice(starts[tier], ends[tier]))
		for number in owners[tier]:
			by_cell[number].append(index)
			index += 1
		tiers.append(index)
	var instances := {}
	var area := Rect2(Vector2(cells[0][0]) * CELL, Vector2.ZERO)
	for number in cells.size():
		area = area.merge(Rect2(Vector2(cells[number][0]) * CELL, Vector2.ONE * CELL))
		if not by_cell[number].is_empty(): instances[cells[number][0]] = by_cell[number]
	return {"buffer": buffer, "tiers": tiers, "cells": instances, "area": area, "season": season}


## Adds one block of layout() to the current build and returns its node, or null when
## nothing grows there.
func add_block(made: Dictionary) -> MultiMeshInstance3D:
	var count: int = made.buffer.size() / STRIDE
	if count == 0: return null
	var block := Block.new()
	block.buffer = made.buffer
	block.tiers = made.tiers
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = clump_mesh(made.season, true)
	multi.instance_count = count
	multi.buffer = made.buffer
	# A fixed box: the engine must not walk all instances again after each press.
	var area: Rect2 = made.area
	var low := area.position * SCALE - Vector2.ONE * 0.3
	var size := area.size * SCALE + Vector2.ONE * 0.6
	multi.custom_aabb = AABB(Vector3(low.x, 0.0, low.y), Vector3(size.x, 0.4, size.y))
	block.multi = multi
	block.center = multi.custom_aabb.get_center()
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.set_meta("scenery_kind", "crop")
	node.set_meta("crop_season", made.season)
	node.set_meta("ground_aabb", multi.custom_aabb)
	block.node = node
	for cell in made.cells: _cells[cell] = [_blocks.size(), made.cells[cell]]
	_blocks.append(block)
	_lod_at = Vector3.INF
	return node


## Crops within `half_width` of the segment lie down in its direction (map units).
## `age` is how many simulation seconds ago it happened, to apply old tracks again.
func press(from: Vector2, to: Vector2, half_width: float, age := 0.0) -> void:
	press_writes = 0
	if _cells.is_empty() or age >= HOLD_SECONDS + RISE_SECONDS: return
	var since := _clock - maxf(age, 0.0)
	var along := to - from
	var length_squared := along.length_squared()
	var angle := along.angle() if length_squared > 0.0 else 0.0
	var reach := half_width * half_width
	var low := Vector2i(((from.min(to) - Vector2.ONE * half_width) / CELL).floor())
	var high := Vector2i(((from.max(to) + Vector2.ONE * half_width) / CELL).floor())
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var found = _cells.get(Vector2i(x, y))
			if found == null: continue
			var block: Block = _blocks[found[0]]
			var buffer := block.buffer
			for index in found[1]:
				var at := Vector2(buffer[index * STRIDE + 3], buffer[index * STRIDE + 11]) / SCALE - from
				var t := clampf(at.dot(along) / length_squared, 0.0, 1.0) if length_squared > 0.0 else 0.0
				if (at - along * t).length_squared() > reach: continue
				_lay(block, found[0] * 8192 + index, index, angle, since)


func _lay(block: Block, key: int, index: int, angle: float, since: float) -> void:
	var lying: Lying = _lying.get(key)
	if lying == null:
		lying = Lying.new()
		lying.block = block
		lying.index = index
		lying.key = key
		_lying[key] = lying
		_wait(lying, since + HOLD_SECONDS)
	else:
		# A newer track stays on top of an older one that is applied again.
		if lying.since > since: return
		if lying.up <= 0.0 and since - lying.since < REPRESS_SECONDS:
			lying.since = since
			return
	lying.since = since
	lying.angle = angle
	_write(lying)
	press_writes += 1


## Puts a clump in the bucket of the second its hold ends, or among the rising ones.
func _wait(lying: Lying, until: float) -> void:
	if until <= _clock:
		_rising.append(lying)
		return
	var second := ceili(until)
	if not _buckets.has(second): _buckets[second] = []
	_buckets[second].append(lying)


## Moves the time of the pressed crops; 0 while the simulation is paused.
func step(delta: float) -> void:
	step_writes = 0
	if delta <= 0.0: return
	_clock += delta
	if _lying.is_empty():
		_second = floori(_clock)
		return
	var now := floori(_clock)
	while _second < now:
		_second += 1
		var due = _buckets.get(_second)
		if due == null: continue
		_buckets.erase(_second)
		# A clump pressed again meanwhile waits for its new time.
		for lying in due: _wait(lying, lying.since + HOLD_SECONDS)
	if _rising.is_empty(): return
	var visits := mini(ceili(_rising.size() * delta / RISE_TICK), _rising.size())
	for i in visits:
		if _rising.is_empty(): break
		_cursor = (_cursor + 1) % _rising.size()
		var lying := _rising[_cursor]
		var risen := _clock - lying.since - HOLD_SECONDS
		if risen >= 0.0:
			_write(lying)
			step_writes += 1
			if risen < RISE_SECONDS: continue
			_lying.erase(lying.key)
		_rising[_cursor] = _rising[-1]
		_rising.pop_back()
		if risen < 0.0: _wait(lying, lying.since + HOLD_SECONDS)


## All crops stand again.
func clear() -> void:
	for key in _lying:
		var lying: Lying = _lying[key]
		_stand(lying)
	_forget()


func pressed_count() -> int:
	return _lying.size()


func rising_count() -> int:
	return _rising.size()


## The clumps of a cell as [place on the map, height against the standing height,
## direction they lie in]: `FLAT_HEIGHT` when they lie, 1 when they stand.
func clumps_at(cell: Vector2i) -> Array:
	var out: Array = []
	var found = _cells.get(cell)
	if found == null: return out
	var buffer := _blocks[found[0]].buffer
	for index in found[1]:
		var lying: Lying = _lying.get(found[0] * 8192 + index)
		out.append([Vector2(buffer[index * STRIDE + 3], buffer[index * STRIDE + 11]) / SCALE,
			lerpf(FLAT_HEIGHT, 1.0, lying.up) if lying != null else 1.0, lying.angle if lying != null else 0.0])
	return out


func _stand(lying: Lying) -> void:
	var b := lying.block.buffer
	var i := lying.index * STRIDE
	lying.block.multi.set_instance_transform(lying.index, Transform3D(
		Vector3(b[i], b[i + 4], b[i + 8]), Vector3(b[i + 1], b[i + 5], b[i + 9]),
		Vector3(b[i + 2], b[i + 6], b[i + 10]), Vector3(b[i + 3], b[i + 7], b[i + 11])))
	lying.block.multi.set_instance_color(lying.index, Color(b[i + 12], b[i + 13], b[i + 14]))


## Writes the pose of one clump for the current time.
func _write(lying: Lying) -> void:
	var risen := clampf((_clock - lying.since - HOLD_SECONDS) / RISE_SECONDS, 0.0, 1.0)
	var up := smoothstep(0.0, 1.0, risen)
	lying.up = up
	if risen >= 1.0:
		_stand(lying)
		return
	var b := lying.block.buffer
	var i := lying.index * STRIDE
	# Neighbours lie a little differently.
	var angle := lying.angle + (fposmod(b[i + 5] * 97.0, 1.0) - 0.5) * 0.5
	angle = lerp_angle(angle, atan2(b[i + 8], b[i]), up)
	var length := lerpf(FLAT_LENGTH, 1.0, up)
	var x := cos(angle)
	var z := sin(angle)
	lying.block.multi.set_instance_transform(lying.index, Transform3D(
		Vector3(x * length, 0.0, z * length), Vector3(0.0, b[i + 5] * lerpf(FLAT_HEIGHT, 1.0, up), 0.0),
		Vector3(-z, 0.0, x), Vector3(b[i + 3], 0.0, b[i + 11])))
	var shade := b[i + 12] * lerpf(FLAT_SHADE, 1.0, up)
	lying.block.multi.set_instance_color(lying.index, Color(shade, shade, shade))


## Detail of each block for the camera; called with the model LOD. A camera that has
## hardly moved costs one comparison.
func update_lod(camera_at: Vector3, force := false) -> void:
	if _blocks.is_empty() or (not force and camera_at.distance_squared_to(_lod_at) < 0.04): return
	_lod_at = camera_at
	for block in _blocks:
		if not is_instance_valid(block.node): continue
		var distance := camera_at.distance_to(block.center)
		var near := distance < (NEAR + 0.6 if block.near else NEAR)
		if near != block.near:
			block.near = near
			block.multi.mesh = clump_mesh(block.node.get_meta("crop_season"), near)
		var last := WINTER_RANGE if block.node.get_meta("crop_season") == "winter" else RANGE
		var share := lerpf(1.0, THIN_LEAST, clampf((distance - THIN_FROM) / (last - THIN_FROM), 0.0, 1.0))
		var tier := ceili(share * TIERS)
		if tier == block.shown: continue
		block.shown = tier
		block.multi.visible_instance_count = -1 if tier >= TIERS else block.tiers[tier - 1]


## The shared clump of a season and detail level, with the shared tinted material.
func clump_mesh(season: String, near: bool) -> ArrayMesh:
	var key := [season, near]
	if not _meshes.has(key):
		_meshes[key] = build_clump(season, near)
	var made: ArrayMesh = _meshes[key]
	var material = view.material(Color.WHITE, true, true)
	if made.surface_get_material(0) != material: made.surface_set_material(0, material)
	return made


## Stalks around the middle of a clump, leaning towards +X. Near stalks are slim
## three-sided spindles (five vertices, six triangles); far stalks (> NEAR m) are
## three-sided tapered pyramids (four vertices, three triangles), since every normal
## points up and stalks at that distance are only a few pixels wide.
static func build_clump(season: String, near: bool) -> ArrayMesh:
	var look: Dictionary = LOOKS[season]
	var stalks: int = look.near if near else look.far
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var foot_color := Color(look.foot)
	var side_color := Color(look.side)
	var tip_color := Color(look.tip)
	var radius: float = look.radius * (1.0 if near else 1.75)
	for k in stalks:
		var around := TAU * k / stalks + 0.5
		var out := Vector3(cos(around), 0.0, sin(around))
		if not look.turn:
			# Stubble stands in line with its row.
			out = Vector3(0.12 * (1.0 if k % 2 == 0 else -1.0), 0.0, (k + 0.5) * 2.0 / stalks - 1.0)
		var foot: Vector3 = out * look.spread * (0.75 if k % 2 == 0 or not look.turn else 0.45)
		var height: float = look.height * (0.90 + 0.14 * sin(k * 2.3 + 0.6))
		var tip: Vector3 = foot + out * look.spread * (0.35 if look.turn else 0.0) + Vector3(look.lean * look.height, height, 0.0)
		var base := vertices.size()
		if near:
			var middle: Vector3 = foot.lerp(tip, look.ring)
			vertices.append(foot)
			colors.append(foot_color)
			for j in 3:
				var turn := TAU * j / 3.0 + around
				vertices.append(middle + Vector3(cos(turn), 0.0, sin(turn)) * radius)
				colors.append(side_color * [0.95, 1.0, 1.05][j])
			vertices.append(tip)
			colors.append(tip_color)
			for j in 3:
				var a := base + 1 + j
				var b := base + 1 + (j + 1) % 3
				# Godot front faces run clockwise seen from outside.
				indices.append_array([base, b, a, base + 4, a, b])
		else:
			var mid_color := foot_color.lerp(side_color, 0.55)
			for j in 3:
				var turn := TAU * j / 3.0 + around
				vertices.append(foot + Vector3(cos(turn), 0.0, sin(turn)) * radius)
				colors.append(mid_color * [0.95, 1.0, 1.05][j])
			vertices.append(tip)
			colors.append(tip_color)
			for j in 3:
				var a := base + j
				var b := base + (j + 1) % 3
				# Godot front faces run clockwise seen from outside.
				indices.append_array([base + 3, a, b])
	for i in colors.size(): colors[i] = colors[i].clamp()
	var normals := PackedVector3Array()
	normals.resize(vertices.size())
	normals.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
