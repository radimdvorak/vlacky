extends "res://scripts/rail_feature.gd"
## Local +X points from land into the lake, as in BoatModels.pier().
const Flags := preload("res://scripts/station_flags.gd")
const BoatArt := preload("res://scripts/boat_art.gd")
const BOUNDS := Rect2(-57, -26, 120, 52)
const ENTRY := Vector2(-49, 0)
const WAITING := [Vector2(-25, -12), Vector2(-5, 12)]
const BERTH_X := 54.0
const APPROACH_X := 112.0
const BERTH_SIDE := 51.0

var _water_revision := -1
var _water_pose := Transform2D.IDENTITY
var _water_side := 0.0
var _access: Dictionary = {}
var _lake_index := -1


func _init() -> void:
	kind = "pier"


func _ready() -> void:
	super._ready()
	set_process(false)


func place_near(point: Vector2) -> bool:
	var nearest: float = world._screen_radius(64)
	var bank := Vector2.INF
	var tangent := Vector2.ZERO
	for lake in world._streams.lakes:
		for i in lake.size():
			var a: Vector2 = lake[i]
			var b: Vector2 = lake[(i + 1) % lake.size()]
			if a.distance_squared_to(b) < 1.0: continue
			var candidate := Geometry2D.get_closest_point_to_segment(point, a, b)
			var distance := point.distance_to(candidate)
			if distance >= nearest: continue
			var inward := (b - a).normalized().orthogonal()
			if not Geometry2D.is_point_in_polygon(candidate + inward * 3.0, lake): inward = -inward
			nearest = distance
			bank = candidate
			tangent = inward
	if bank == Vector2.INF:
		position = point
		return false
	position = bank + tangent * 9.0
	var original = world._feature_original
	for angle in [0.0, 0.22, -0.22, 0.42, -0.42]:
		rotation = tangent.angle() + angle
		for side in [1.0, -1.0]:
			dock_offset = side
			var data := access()
			if data.is_empty(): continue
			var piers: Array = world.piers_at(data.index, original)
			if piers.size() >= Flags.COLORS.size(): return false
			var used: Array = piers.map(func(pier): return posmod(pier.flag, Flags.COLORS.size()))
			if not _site_clear(piers, original, data): continue
			flag = 0
			while flag in used: flag += 1
			if is_instance_valid(original) and original.flag >= 0 and original.flag not in used: flag = original.flag
			return true
	return false


func _site_clear(piers: Array, original, data: Dictionary) -> bool:
	var deck := polygon(BOUNDS.grow(3))
	for pier in piers:
		if not Geometry2D.intersect_polygons(deck, pier.polygon(BOUNDS.grow(3))).is_empty(): return false
		var other: Dictionary = pier.access()
		if pier.blocks_lane(data.berth, data.approach, rotation) or pier.blocks_turn(data.approach): return false
		if not other.is_empty() and (blocks_lane(other.berth, other.approach, pier.rotation) or blocks_turn(other.approach)): return false
	for boat in world._boats:
		if boat.visible and blocks_turn(boat.position): return false
	var land := Rect2(-60, -26, 48, 52)
	if world._roads.footprint_blocked(self, land): return false
	for track in world._tracks:
		var offset: float = track.curve.get_closest_offset(track.to_local(entry_point()))
		if land.grow(14).has_point(to_local(track.to_global(track.curve.sample_baked(offset)))): return false
	for feature in world._features:
		if feature == original or feature.kind == "pier": continue
		if feature.is_house() and feature.placement_footprint().grow(12).has_point(feature.to_local(entry_point())): return false
		if "BOUNDS" in feature and feature.BOUNDS.grow(12).has_point(feature.to_local(entry_point())): return false
	return true


## Geometry is derived from the pose and live lake. No lake index is saved.
func access() -> Dictionary:
	if world == null: return {}
	var revision: int = world._streams.revision
	if revision != _water_revision or transform != _water_pose or dock_offset != _water_side:
		_water_revision = revision
		_water_pose = transform
		_water_side = dock_offset
		_access = _read_access()
	return _access


func _read_access() -> Dictionary:
	var side := -1.0 if dock_offset < 0 else 1.0
	var berth := to_global(Vector2(BERTH_X, side * BERTH_SIDE))
	var approach := to_global(Vector2(APPROACH_X, side * BERTH_SIDE))
	var info: Dictionary = world.boat_water(to_global(Vector2(44, 0)))
	_lake_index = info.get("index", -1)
	var water: Dictionary = world.boat_water(berth)
	if water.is_empty() or water.index != _lake_index: return {}
	var part: int = water.nav.part_at(berth)
	if not water.nav.can_see(approach, berth, part): return {}
	for y in [-22.0, 0.0, 22.0]:
		if world._streams.near_water(to_global(Vector2(ENTRY.x, y))): return {}
		var tip := to_global(Vector2(BOUNDS.end.x - 5.0, y))
		if not Geometry2D.is_point_in_polygon(tip, water.nav.shore): return {}
		if not Geometry2D.is_point_in_polygon(tip, water.outline): return {}
	return {"index": water.index, "approach": approach, "berth": berth, "heading": wrapf(rotation + PI, -PI, PI)}


func lake_index() -> int:
	access()
	return _lake_index


func entry_point() -> Vector2:
	return to_global(ENTRY)


func waiting_points() -> PackedVector2Array:
	var result := PackedVector2Array()
	for local in WAITING: result.append(to_global(local))
	return result


## A free place on the planks for a new waiting figure, or Vector2.INF when both
## are taken. The dry entry is no waiting place, so that two figures coming along
## the planks do not choose the same spot.
func free_waiting_spot(ignore: Node2D = null) -> Vector2:
	var taken := _occupied_spots(ignore)
	for spot in waiting_points():
		if taken.all(func(other: Vector2) -> bool: return other.distance_to(spot) >= 18.0): return spot
	return Vector2.INF


## Where a passenger may step off the boat: a free waiting place, the dry entry as
## a fallback, or Vector2.INF when even the entry is occupied.
func free_disembark_spot(ignore: Node2D = null) -> Vector2:
	var taken := _occupied_spots(ignore)
	for spot in waiting_points():
		if taken.all(func(other: Vector2) -> bool: return other.distance_to(spot) >= 18.0): return spot
	var entry := entry_point()
	if taken.all(func(other: Vector2) -> bool: return other.distance_to(entry) >= 18.0): return entry
	return Vector2.INF


## Live positions of the figures standing on the planks.
func _occupied_spots(ignore: Node2D) -> Array[Vector2]:
	var taken: Array[Vector2] = []
	for child in get_children():
		if child == ignore or not "character_kind" in child or child.character_kind.is_empty() or not child.visible: continue
		taken.append(to_global(child.saved_position()))
	return taken


func transfer_point() -> Vector2:
	return to_global(Vector2(BERTH_X - 8.0, signf(dock_offset) * (BOUNDS.end.y - 4.0)))


func platform_hit_test(point: Vector2) -> bool:
	return BOUNDS.has_point(to_local(point))


func polygon(bounds: Rect2) -> PackedVector2Array:
	return PackedVector2Array([to_global(bounds.position), to_global(Vector2(bounds.end.x, bounds.position.y)), to_global(bounds.end), to_global(Vector2(bounds.position.x, bounds.end.y))])


## Free manoeuvres keep clearance for every heading. Only the straight final
## corridor uses the slimmer, aligned hull.
func manoeuvre_bounds() -> Rect2:
	return BOUNDS.grow(BoatArt.HULL_RADIUS + 2.0)


func in_lane(point: Vector2) -> bool:
	if access().is_empty(): return false
	var local := to_local(point)
	return absf(local.y - (-1.0 if dock_offset < 0 else 1.0) * BERTH_SIDE) < 0.25 and local.x >= BERTH_X - 0.25 and local.x <= APPROACH_X + 0.25


func blocks_turn(point: Vector2) -> bool:
	return manoeuvre_bounds().has_point(to_local(point))


func blocks_lane(from: Vector2, to: Vector2, heading: float) -> bool:
	var hull := Rect2(-BoatArt.LENGTH * 0.5, -BoatArt.HALF_WIDTH, BoatArt.LENGTH, BoatArt.HALF_WIDTH * 2.0).grow(2)
	var corners := [hull.position, Vector2(hull.end.x, hull.position.y), hull.end, Vector2(hull.position.x, hull.end.y)]
	var points := PackedVector2Array()
	for end in [from, to]:
		for corner in corners: points.append(to_local(end + corner.rotated(heading)))
	return not Geometry2D.intersect_polygons(Geometry2D.convex_hull(points), polygon_local()).is_empty()


func polygon_local() -> PackedVector2Array:
	return PackedVector2Array([BOUNDS.position, Vector2(BOUNDS.end.x, BOUNDS.position.y), BOUNDS.end, Vector2(BOUNDS.position.x, BOUNDS.end.y)])


func release_passengers() -> void:
	for item in get_children():
		if "character_kind" in item: item.place(world._cargo_layer, world._cargo_layer.to_local(entry_point()), false)


func rebind(_tracks: Array) -> void:
	for item in get_children():
		if "character_kind" in item: item.rotation = -rotation
	queue_redraw()


func _draw() -> void:
	Probe.d_begin("draw:pier.gd")
	var winter: bool = world != null and world._season == "winter"
	var canvas := BatchCanvas.new(self)
	canvas.draw_rect(BOUNDS, Color("78513a"))
	for i in 9:
		var x := -56.0 + i * 13.0
		var shade := Color("c68e5c").lightened([0.03, 0.10, 0.06][i % 3])
		canvas.draw_rect(Rect2(x, -25, 12, 50), Color("e4eef4").lerp(shade, 0.16) if winter else shade)
	for x in [-37.0, 43.0]:
		for y in [-22.0, 22.0]:
			canvas.draw_circle(Vector2(x, y), 4.0, Color("eaf3f8") if winter else Color("83563c"))
	# Keep the pennant upright on the map even on a rotated bank.
	var base := Vector2(43, 22)
	canvas.draw_set_transform(base, -rotation)
	Flags.draw_pennant(canvas, Vector2.ZERO, maxi(0, flag), 29)
	canvas.finish()
	Probe.d_end()
