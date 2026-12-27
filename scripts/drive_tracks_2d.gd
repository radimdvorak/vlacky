extends Node2D
## The tracks of the driven vehicle on the 2D map, straight above the terrain and below
## water, footpaths, roads and everything built. Tyre tracks lie under trees and ears;
## the path through a field covers the ears. Each part of PART samples is one canvas
## item, drawn again only when it grows, is cut, or has faded by a visible step.
const Tracks := preload("res://scripts/drive_tracks.gd")
const Art := preload("res://scripts/drive_track_art.gd")
const PART := 64
const FADE_STEP := 1.0

var tracks: Tracks
var season := "summer"
var _parts: Dictionary = {}  # Part number -> [below the ears, above the ears].
var _painted: Dictionary = {}  # Part number -> the clock it was painted at.
var _drawn_to := 0
var _lowest := 0
var _epoch := 0
var _cuts := 0
## Parts painted so far (the checks read it).
var paints := 0


## One frame of the visible map; without a change a few comparisons.
func sync(for_season: String) -> void:
	if tracks.is_empty():
		if not _parts.is_empty(): _forget(tracks.next)
		return
	if tracks.epoch != _epoch or for_season != season:
		season = for_season
		_epoch = tracks.epoch
		_forget(tracks.first)
	var low := tracks.first / PART
	if low != _lowest:
		_lowest = low
		for part in _parts.keys():
			if part < low: _drop(part)
	if tracks.cuts != _cuts:
		_cuts = tracks.cuts
		_drawn_to = tracks.first
	if _drawn_to != tracks.next:
		for part in range(maxi(_drawn_to / PART, low), (tracks.next - 1) / PART + 1): _repaint(part)
		if tracks.next - tracks.first == Tracks.CAPACITY: _repaint(low) # The oldest made room.
		_drawn_to = tracks.next
		return
	for part in _parts:
		if tracks.clock - _painted[part] < FADE_STEP: continue
		if tracks.clock - tracks.born[maxi(part * PART, tracks.first) % Tracks.CAPACITY] <= Tracks.HOLD_SECONDS: continue
		_repaint(part)
		return # One a frame.


func _forget(from: int) -> void:
	for part in _parts.keys(): _drop(part)
	_drawn_to = from


func _drop(part: int) -> void:
	for item in _parts[part]: item.queue_free()
	_parts.erase(part)
	_painted.erase(part)


func _repaint(part: int) -> void:
	paints += 1
	_painted[part] = tracks.clock
	if not _parts.has(part):
		var pair: Array[Node2D] = []
		for above in [false, true]:
			var item := Node2D.new()
			item.z_index = 1 if above else 0
			item.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			if not above or season == "winter":
				item.material = CanvasItemMaterial.new()
				item.material.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
			item.draw.connect(_draw_part.bind(item, part, above))
			add_child(item)
			pair.append(item)
		_parts[part] = pair
	for item in _parts[part]: item.queue_redraw()


func _draw_part(item: Node2D, part: int, above: bool) -> void:
	var shape := _shape(part, above)
	if shape[0].is_empty(): return
	var texture := Art.path(season) if above and season != "winter" else Art.tyres(season)
	RenderingServer.canvas_item_add_triangle_array(item.get_canvas_item(), shape[2], shape[0], PackedColorArray(), shape[1], PackedInt32Array(), PackedFloat32Array(), texture.get_rid())


## Points, places in the texture and indices of one part. In winter the field lies under
## snow and takes tyre tracks too.
func _shape(part: int, above: bool) -> Array:
	var points := PackedVector2Array()
	var places := PackedVector2Array()
	var indices := PackedInt32Array()
	var wanted := Tracks.FIELD if above else Tracks.MEADOW
	var path := above and season != "winter"
	for serial in range(maxi(part * PART, tracks.first + 1), mini((part + 1) * PART, tracks.next)):
		if tracks.ground(serial) != wanted or not tracks.joined(serial): continue
		var size := tracks.size(serial)
		if path: _piece(points, places, indices, serial, 0.0, Tracks.PATH_HALF[size])
		else:
			_piece(points, places, indices, serial, -Tracks.TYRE_REACH[size], Tracks.TYRE_HALF)
			_piece(points, places, indices, serial, Tracks.TYRE_REACH[size], Tracks.TYRE_HALF)
	return [points, places, indices]


func _piece(points: PackedVector2Array, places: PackedVector2Array, indices: PackedInt32Array, serial: int, middle: float, half: float) -> void:
	var from := points.size()
	for end in [serial - 1, serial]:
		var slot: int = end % Tracks.CAPACITY
		var u := tracks.freshness(end)
		points.append(tracks.at[slot] + tracks.across[slot] * (middle - half))
		points.append(tracks.at[slot] + tracks.across[slot] * (middle + half))
		places.append(Vector2(u, 0.0))
		places.append(Vector2(u, 1.0))
	for corner in [0, 1, 3, 0, 3, 2]: indices.append(from + corner)
