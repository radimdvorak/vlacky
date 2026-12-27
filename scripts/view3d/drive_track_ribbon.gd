extends Node3D
## The tyre tracks of the driven vehicle in 3D: flat ribbons just above the meadow and
## just below footpaths, roads and water, so that whatever is built over them covers
## them. Fixed meshes of CHUNK samples each, made when first needed; a new sample
## rewrites only its own corners. The material multiplies the ground, therefore light,
## shadows and the evening are the ground's own, and it fades by moving its texture:
## while nothing new is driven, nothing is written but that one number.
## In a field without snow the crops lie down (drive_crops.gd) and the ribbon is one soft
## bed on the ground as wide as their path: low spring crops and stubble would hardly show
## the way by themselves.
const Tracks := preload("res://scripts/drive_tracks.gd")
const Art := preload("res://scripts/drive_track_art.gd")
const Scale := preload("res://scripts/world_scale.gd")
const CHUNK := 256
const CHUNKS := Tracks.CAPACITY / CHUNK
const CORNERS := 8
## Clockwise from above; the corners are left and right behind, then left and right ahead.
const QUAD := [0, 2, 1, 1, 2, 3]
## Above the highest wash of the meadow (-0.003), below the lowest bank (-0.001).
const HEIGHT := -0.002
const FADE_STEP := 0.5
## While nothing fades the number still follows, for what faded away unseen on the map.
const IDLE_STEP := 30.0

var chunks: Array[MeshInstance3D] = []
## Samples written so far (the checks read it).
var writes := 0
var _material: StandardMaterial3D
var _tracks: Tracks
var _shown := false
var _season := ""
var _epoch := 0
var _cuts := 0
var _written_to := 0
var _boxes: Array[AABB] = []
var _ends := PackedInt32Array()  # The last serial written to each chunk.
var _faded_at := -INF
var _blank := PackedByteArray()
var _warm := false


## One frame. Without tracks this is a comparison or two.
func sync(tracks: Tracks, season: String) -> void:
	if _warm:
		_warm = false
		chunks[0].visible = false
	if tracks.is_empty():
		if _shown:
			_shown = false
			for i in chunks.size(): _hide(i)
		return
	if tracks != _tracks or tracks.epoch != _epoch or tracks.cuts != _cuts or season != _season:
		_tracks = tracks
		_epoch = tracks.epoch
		_cuts = tracks.cuts
		_dress(season)
		_written_to = tracks.first
		for i in chunks.size():
			chunks[i].mesh.surface_update_vertex_region(0, 0, _blank)
			_hide(i)
		_faded_at = -INF
	_shown = true
	_written_to = maxi(_written_to, tracks.first)
	if _written_to < tracks.next:
		# All at once, also after a long drive on the map, so that no old piece is left between.
		while _written_to < tracks.next: _written_to = _write(tracks, _written_to, mini(tracks.next, (_written_to / CHUNK + 1) * CHUNK))
		# The next place in the ring is not driven yet: this wipes the oldest piece there,
		# whose beginning has just been written over.
		_write(tracks, tracks.next, tracks.next + 1)
	var aged := tracks.clock - tracks.born[tracks.first % Tracks.CAPACITY] > Tracks.HOLD_SECONDS
	if tracks.clock - _faded_at >= (FADE_STEP if aged else IDLE_STEP):
		_faded_at = tracks.clock
		_material.uv1_offset.x = 1.0 - tracks.clock / Tracks.LIFE
		for i in chunks.size():
			if chunks[i].visible and _ends[i] < tracks.first: _hide(i)


## Lets the first pictures under the notice of a new 3D view compile the material, instead
## of the first metre driven on the grass.
func warm_up(season: String) -> void:
	if not chunks.is_empty(): return
	_dress(season)
	_make_chunk()
	chunks[0].custom_aabb = AABB(Vector3.ONE * -1000.0, Vector3.ONE * 2000.0)
	chunks[0].visible = true
	_warm = true


func _dress(season: String) -> void:
	_season = season
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_material.blend_mode = BaseMaterial3D.BLEND_MODE_MUL
		_material.disable_fog = true
		_material.disable_receive_shadows = true
		_material.texture_repeat = false
		_material.render_priority = -1  # Below the painted shadows and the glowing bay.
	_material.albedo_texture = Art.ribbon(season)


func _hide(chunk: int) -> void:
	chunks[chunk].visible = false
	_ends[chunk] = -1


func _make_chunk() -> void:
	var points := PackedVector3Array()
	points.resize(CHUNK * CORNERS)
	if _blank.is_empty(): _blank = points.to_byte_array()
	var places := PackedVector2Array()
	places.resize(CHUNK * CORNERS)
	var indices := PackedInt32Array()
	for quad in CHUNK * 2:
		for corner in QUAD: indices.append(quad * 4 + corner)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = places
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = false
	add_child(node)
	chunks.append(node)
	_boxes.append(AABB())
	_ends.append(-1)


## Writes the samples `from` to `to`, all of one chunk, and returns `to`.
func _write(tracks: Tracks, from: int, to: int) -> int:
	var index := (from / CHUNK) % CHUNKS
	while chunks.size() <= index: _make_chunk()
	var points := PackedVector3Array()
	points.resize((to - from) * CORNERS)
	var places := PackedVector2Array()
	places.resize(points.size())
	# A chunk coming round again holds the oldest tracks behind the new ones.
	var box := _fill(tracks, from, to, points, places, _boxes[index] if _ends[index] >= 0 else AABB())
	var at := (from % CHUNK) * CORNERS
	_upload(index, at, points, places)
	if not box.has_surface(): return to # Nothing to see in it yet.
	_boxes[index] = box
	_ends[index] = to - 1
	chunks[index].custom_aabb = box.grow(0.01)
	chunks[index].visible = true
	return to


func _upload(chunk: int, at: int, points: PackedVector3Array, places: PackedVector2Array) -> void:
	var mesh: ArrayMesh = chunks[chunk].mesh
	mesh.surface_update_vertex_region(0, at * 12, points.to_byte_array())
	mesh.surface_update_attribute_region(0, at * 8, places.to_byte_array())
	writes += points.size() / CORNERS


## The corners of these samples and where they are in the texture; returns `box` grown by
## them. A piece that is not joined stays without a surface.
func _fill(tracks: Tracks, from: int, to: int, points: PackedVector3Array, places: PackedVector2Array, box: AABB) -> AABB:
	var corner := 0
	for serial in range(from, to):
		if not tracks.joined(serial):
			corner += CORNERS
			continue
		# Two tyres, or the two halves of one bed.
		var bed := tracks.ground(serial) == Tracks.FIELD and _season != "winter"
		var half: float = Tracks.PATH_HALF[tracks.size(serial)] * 0.5 if bed else Tracks.TYRE_HALF
		var reach: float = half if bed else Tracks.TYRE_REACH[tracks.size(serial)]
		for side in 2:
			for end in [serial - 1, serial]:
				var slot: int = end % Tracks.CAPACITY
				var u := tracks.born[slot] / Tracks.LIFE
				for edge in 2:
					var place: Vector2 = tracks.at[slot] + tracks.across[slot] * (reach * (side * 2 - 1) + half * (edge * 2 - 1))
					var point := Vector3(place.x * Scale.SCALE, HEIGHT, place.y * Scale.SCALE)
					points[corner] = point
					places[corner] = Vector2(u, 0.5 + (side + edge) * 0.25 if bed else edge * 0.5)
					box = box.expand(point) if box.has_surface() else AABB(point, Vector3.ONE * 0.001)
					corner += 1
	return box
