extends "res://scripts/rail_feature.gd"
## Pure decoration: building through it hides affected boulders, never traffic.
const Art := preload("res://scripts/rock_art.gd")
const FeatureKinds := preload("res://scripts/feature_kinds.gd")
var variant := 0

func _init() -> void: kind = "rocks"

func _ready() -> void:
	super._ready()
	z_index = 3
	set_process(false)
	if world != null: world.world_state.edited.connect(_world_edited)

func _world_edited(_revision: int) -> void: queue_redraw()
func can_rotate() -> bool: return true
func art_bounds() -> Rect2: return Art.BOUNDS
func placement_footprint() -> Rect2: return Art.FOOTPRINT
func house_hit(point: Vector2) -> bool: return Art.BOUNDS.has_point(to_local(point)) and not visible_stones().is_empty()
func can_place() -> bool: return not visible_stones().is_empty()

func visible_stones() -> Array:
	var result: Array = []
	for stone in Art.stones(variant):
		var point: Vector2 = to_global(stone.center)
		var radius: float = maxf(stone.radius.x, stone.radius.y)
		if world == null or _clear(point, radius): result.append(stone)
	return result

func _clear(point: Vector2, radius: float) -> bool:
	if world._roads.near_road(point, radius) or world._streams.near_water(point, radius): return false
	for track in world._tracks:
		var offset: float = track.curve.get_closest_offset(track.to_local(point))
		if track.to_global(track.curve.sample_baked(offset)).distance_to(point) < Track.BED_HALF + radius: return false
	for station in world._all_stations():
		if station.bounds_rect().grow(radius).has_point(station.to_local(point)): return false
	for feature in world._features:
		if feature == self or feature == world._feature_original or feature.kind in ["rocks", "animal", "bridge", "crossing"]: continue
		if feature.is_house() and feature.placement_footprint().grow(radius).has_point(feature.to_local(point)): return false
		if feature.kind in FeatureKinds.LANDSCAPE_BUILDINGS and feature.BOUNDS.grow(radius).has_point(feature.to_local(point)): return false
		if feature.kind == "tunnel" and feature.covers(point): return false
	return true

func _draw() -> void:
	Probe.d_begin("draw:rock_cluster.gd")
	Art.draw_stones(self, visible_stones(), world != null and world._season == "winter")
	Probe.d_end()
