extends RefCounted
const RoadKind := preload("res://scripts/road_kind.gd")
## Derived static scene for the toy-car capsule and Chase arm. Grid coordinates
## are map units. Height intervals are in the 3D view's units.
const TreeLayout := preload("res://scripts/tree_layout.gd")
const LampModel := preload("res://scripts/view3d/lamp_lighting.gd")
const ChristmasModels := preload("res://scripts/view3d/christmas_models.gd")
const WorldScale := preload("res://scripts/world_scale.gd")
const HouseArt := preload("res://scripts/house_art.gd")
const Depot := preload("res://scripts/depot.gd")
const Fuel := preload("res://scripts/fuel_station.gd")
const WarehouseArt := preload("res://scripts/warehouse_art.gd")
const Terminal := preload("res://scripts/bus_terminal_art.gd")
const Playground := preload("res://scripts/playground_art.gd")
const Garden := preload("res://scripts/garden_art.gd")
const ObservatoryArt := preload("res://scripts/observatory_art.gd")
const RoadCarArt := preload("res://scripts/road_car_art.gd")
const Infrastructure := preload("res://scripts/view3d/infrastructure.gd")
const BridgeProfile := preload("res://scripts/bridge_profile.gd")
const Bridges := preload("res://scripts/free_drive_bridges.gd")
const Track := preload("res://scripts/track.gd")
const RoadArt := preload("res://scripts/road_art.gd")
const SCALE := WorldScale.SCALE
const CELL := 128.0
const BODY_RADIUS := RoadCarArt.BODY_BOUNDS.size.y * 0.5
const BODY_HALF_SPINE := RoadCarArt.BODY_BOUNDS.size.x * 0.5 - BODY_RADIUS
const BODY_SIDE_OFFSET := RoadCarArt.BODY_BOUNDS.position.y + BODY_RADIUS
const CAR_HEIGHT := 0.29
## 58 x 26 in BusArt, roof at 1.0 in Actors. Both bodies share the grid.
const BUS_RADIUS := 13.0
const BUS_HALF_SPINE := 16.0
const BUS_HEIGHT := 1.0
## The least room under a rail beam the car drives through.
const HEADROOM := CAR_HEIGHT + 0.01
const SKIN := 0.15
## Float32 rounding after a grazing contact leaves a hair of overlap; it must
## not stall a car sliding along the obstacle.
const OVERLAP_NOISE := 0.001
const WATER_HEIGHT := Vector2(-0.15, 0.02)
## The rail corridor is sampled this finely; wider on an earth bank.
const RAIL_STEP := 16.0
const RAIL_BANK_HALF := 22.0
## Across and along the pier boxes of the renderer, in map units.
const PIER_ACROSS := 0.6 / SCALE
const RAIL_PIER_ALONG := 0.25 / SCALE
const ROAD_PIER_ALONG := 0.3 / SCALE

class Shape extends RefCounted:
	# A polygon, or a segment dilated by radius (a disk when a == b).
	var polygon: PackedVector2Array
	var a := Vector2.ZERO
	var b := Vector2.ZERO
	var radius := 0.0
	var bounds: Rect2
	var height: Vector2
	var solid := true
	var bus_only := false
	var pier_road := -1
	var pier_offset := 0.0
	var water := false
	## Chase ignores what is low and flat enough to look over.
	var camera := true
	var seen := 0
	var crossing_track: Node2D
	var crossing_offset := 0.0


## The missing pieces of the rail corridor still count for parking and
## for an approaching train. Only these short pieces need route lookups.
var crossing_rails: Array[Shape] = []
var _shapes: Array[Shape] = []
var _cells: Dictionary = {}
var _stamp := 0
var ready := false
## Raised road decks and ramps of this world.
var bridges := Bridges.new()
## Only for heights: never renders.
var infrastructure := Infrastructure.new()
var _raised := false


func invalidate() -> void:
	ready = false


## Rebuilt once from the same detached data used by the renderer. The caller
## provides confirmed pool banks from Streams' existing derived cache.
## `crossings` are the live records for the gate geometry of the renderer and
## `openings` where a road crosses the rail corridor, each for its own track
## (`FreeDriveCrossings.Opening`).
func build(data, pond_banks: Array, lake_style: int, trunk_style: int,
		crossings: Array = [], openings: Array = []) -> void:
	_shapes.clear()
	crossing_rails.clear()
	_cells.clear()
	bridges.clear()
	_raised = not data.road_bridges.is_empty()
	for feature in data.features:
		if feature.kind == "bridge": _raised = true
	if _raised:
		infrastructure.configure(null, data, crossings)
		bridges.build(infrastructure)
		_piers()
	_rail_corridor(data, openings)
	var layout := TreeLayout.new()
	layout.prepare(data, lake_style)
	for profile in layout.lake_profiles:
		if profile.bank.is_empty():
			_polygon(profile.water, WATER_HEIGHT, true)
		else:
			for bank in profile.bank: _polygon(bank, WATER_HEIGHT, true)
	for bank in pond_banks: _polygon(bank.bank, WATER_HEIGHT, true)
	for path in data.streams: _stream(path)
	for path in layout.bridge_streams: _stream(path)
	for station in data.stations:
		var width := 1.7 if station.small else 2.5
		_model_box(station.transform, Vector2(0, -2.1), Vector2(width, 1.15), Vector2(0, 1.325))
		_model_box(station.transform, Vector2(0, -2.1), Vector2(width + 0.18, 1.35), Vector2(1.31, 1.49), false)
	for feature in data.features: _feature(feature, layout, trunk_style)
	for cell: Vector2i in data.landscape:
		if data.landscape[cell] != "forest": continue
		var size := Vector2.ONE * TreeLayout.CELL
		var corner := Vector2(cell) * TreeLayout.CELL
		var look := TreeLayout.cell_look(cell)
		# The forest tile consumes these values before its first type roll.
		TreeLayout.vary(Color.WHITE, look, 0.012, 0.04, 0.05)
		# Chase uses trunks only: with crowns it pulled in 521 times instead of 156.
		for tree in layout.forest_cell(cell, corner + size * 0.5, layout.is_open(Rect2(corner, size)), look):
			if tree.kind == TreeLayout.BUSH: continue
			var width := TreeLayout.CONIFER_TRUNK if tree.kind == TreeLayout.CONIFER else TreeLayout.BROADLEAF_TRUNK
			_trunk(tree.at, width, tree.trunk, trunk_style)
	ready = true


func _feature(feature, layout: TreeLayout, trunk_style: int) -> void:
	var frame: Transform2D = feature.transform
	match feature.kind:
		"cottage", "townhouse", "farm":
			var wall := HouseArt.wall_footprint_3d(feature.kind)
			var height := HouseArt.wall_height_3d(feature.kind)
			_box(frame, wall, Vector2(0, height))
			_box(frame, wall.grow_individual(4.5, 5, 4.5, 5), Vector2(height, height + 0.5), false)
		"depot":
			_depot(frame)
		"fuel":
			_fuel(frame)
			_landmark(layout, frame * Vector2(-96, 40), 0.9, trunk_style)
		"bus_terminal":
			_polygon(frame * Terminal.island(), Vector2(0, 0.04))
			_shelter(frame * Terminal.STOP)
			_landmark(layout, frame * Terminal.CENTER, 1.35, trunk_style, layout.geometry.christmas)
		"bus_stop":
			_shelter(frame)
		"warehouse":
			_warehouse(frame)
		"playground":
			_equipment(frame, Playground.parts(layout.geometry.season))
			for point in Playground.TREE_SITES:
				_landmark(layout, frame * point, Playground.TREE_HEIGHT, trunk_style, layout.geometry.christmas)
		"garden":
			_fence(frame, Garden.FENCE, 0.6)
			_equipment(frame, Garden.parts("winter"))
			for point in Garden.TREE_SITES:
				_landmark(layout, frame * point, Garden.TREE_HEIGHT, trunk_style)
		"parking":
			_landmark(layout, frame * Vector2(-77, -10), 0.9, trunk_style)
		"observatory":
			_box(frame, ObservatoryArt.FOOTPRINT, Vector2(0, 1.75))
		"lamp":
			_lamp(frame, layout.geometry.season == "winter")
		"snowman":
			# Outside winter the puddle, side-lying hat and carrot are low decorations.
			if layout.geometry.season == "winter":
				_round(frame.origin, frame.origin, ChristmasModels.SNOWMAN_BASE_RADIUS / SCALE, Vector2(0, ChristmasModels.SNOWMAN_HEIGHT))
		"rocks":
			for stone in feature.stones:
				var p: Vector2 = frame * stone.center
				_round(p, p, maxf(stone.radius.x, stone.radius.y), Vector2(0, 0.01 + stone.height * SCALE))


func _lamp(frame: Transform2D, winter: bool) -> void:
	var position := frame.origin
	_round(position, position, LampModel.FOOT_RADIUS / SCALE, Vector2(0, LampModel.FOOT_HEIGHT))
	_round(position, position, LampModel.POST_RADIUS / SCALE, Vector2(LampModel.FOOT_HEIGHT, LampModel.POST_HEIGHT))
	# LampLighting turns the model so its bracket points along the lamp's plus X.
	var arm_end := frame * Vector2(0.33 / SCALE, 0)
	_round(position, arm_end, 0.035 / SCALE, Vector2(1.425, 1.495), false)
	_lamp_head(frame, LampModel.HEAD_CENTER, LampModel.HEAD_SIZE)
	if winter: _lamp_head(frame, LampModel.WINTER_HEAD_CENTER, LampModel.WINTER_HEAD_SIZE)


func _lamp_head(frame: Transform2D, center: Vector3, size: Vector3) -> void:
	_model_box(frame, Vector2(center.x, center.z), Vector2(size.x, size.z),
		Vector2(center.y - size.y * 0.5, center.y + size.y * 0.5), false)


func _depot(frame: Transform2D) -> void:
	var span := Depot.LENGTH + Depot.END_PAD
	for side in [-1, 1]:
		var y := -Depot.HALF_WIDTH if side < 0 else Depot.HALF_WIDTH - 3.0
		_box(frame, Rect2(-Depot.LENGTH, y, span, 3), Vector2(0, 1.05))
		var front := -Depot.HALF_WIDTH if side < 0 else Depot.DOOR_HALF
		_box(frame, Rect2(-Depot.LENGTH - 4, front, 14, Depot.HALF_WIDTH - Depot.DOOR_HALF), Vector2(0, 1.05))
	_box(frame, Rect2(Depot.END_PAD - 3, -Depot.HALF_WIDTH, 3, Depot.HALF_WIDTH * 2), Vector2(0, 1.05))
	_box(frame, Rect2(-Depot.LENGTH - 4, -Depot.DOOR_HALF, 14, Depot.DOOR_HALF * 2), Vector2(0.87, 1.05), false)
	_box(frame, Rect2(-Depot.LENGTH + 16, -Depot.HALF_WIDTH - 4, span - 16, (Depot.HALF_WIDTH + 4) * 2), Vector2(1.10, 1.28), false)


func _fuel(frame: Transform2D) -> void:
	var height: float = Fuel.BOOTH_HEIGHT * SCALE * 1.25
	_box(frame, Fuel.BOOTH, Vector2(0, height))
	_box(frame, Fuel.BOOTH.grow(5), Vector2(height, height + 0.2), false)
	var canopy: Rect2 = Fuel.CANOPY
	_box(frame, canopy, Vector2(Fuel.ROOF_3D, Fuel.ROOF_3D + 0.11), false)
	for post in Fuel.POSTS:
		_model_box(frame, post * SCALE, Vector2.ONE * Fuel.POST_3D, Vector2(0, Fuel.ROOF_3D))
	for x in Fuel.STALL_X:
		_model_box(frame, Vector2(x, 15) * SCALE, Vector2(0.17, 0.13), Vector2(0, 0.34))


func _shelter(frame: Transform2D) -> void:
	_model_box(frame, Vector2.ZERO, Vector2(1.4, 0.8), Vector2(1.26, 1.34), false)
	for x in [-0.55, 0.55]:
		_model_box(frame, Vector2(x, -0.22), Vector2(0.06, 0.06), Vector2(0.025, 1.275))
	_model_box(frame, Vector2(-0.08, 0.25), Vector2(0.86, 0.16), Vector2(0.19, 0.44))
	_model_box(frame, Vector2(0.74, 0), Vector2(0.045, 0.045), Vector2(0.025, 1.075))


func _warehouse(frame: Transform2D) -> void:
	var shed: Rect2 = WarehouseArt.SHED_RECT
	var ramp: Rect2 = WarehouseArt.RAMP_RECT
	_box(frame, shed, Vector2(0, 1.10))
	_box(frame, shed.grow_individual(4, 3, 4, 4), Vector2(1.10, 1.52), false)
	_box(frame, ramp, Vector2(0, WarehouseArt.RAMP_HEIGHT_3D))
	for x in [-51.0, -27.3, 27.3, 51.0]:
		_model_box(frame, Vector2(x, -5.5) * SCALE, Vector2(0.05, 0.05), Vector2(WarehouseArt.RAMP_HEIGHT_3D, 1.06))


func _fence(frame: Transform2D, points: Array, height: float) -> void:
	# The path is deliberately open between its first and last posts.
	for i in range(1, points.size()):
		_round(frame * points[i - 1], frame * points[i], 2.5, Vector2(0, height))


func _equipment(frame: Transform2D, parts: Array) -> void:
	for part in parts:
		if part.get("produce", false) or part.get("unripe", false): continue
		if part.has("a"):
			var a: Vector3 = part.a
			var b: Vector3 = part.b
			var half: float = part.get("width", 4.0) * 0.5
			var start := Vector2(a.x, a.y)
			var end := Vector2(b.x, b.y)
			var high := Vector2(minf(a.z, b.z) - 2, maxf(a.z, b.z) + 2) * SCALE
			var across := (end - start).orthogonal().normalized() * half
			if across != Vector2.ZERO:
				_polygon(frame * PackedVector2Array([start - across, end - across, end + across, start + across]), high, false, high.x <= CAR_HEIGHT)
			continue
		var at: Vector3 = part.at
		var size: Vector3 = part.size
		var y_min := at.z if part.get("roof", false) else at.z - size.z * 0.5
		var y_max := y_min + size.z
		if y_max <= 4.0: continue  # Painted ground and stepping stones.
		var height := Vector2(y_min, y_max) * SCALE
		if part.get("disc", false) or part.get("shape", "") == "disc":
			var point := frame * Vector2(at.x, at.y)
			_round(point, point, size.x * 0.5, height, height.x <= CAR_HEIGHT)
		else:
			_box(frame, Rect2(Vector2(at.x, at.y) - Vector2(size.x, size.y) * 0.5, Vector2(size.x, size.y)), height, height.x <= CAR_HEIGHT)


func _landmark(layout: TreeLayout, point: Vector2, height: float, style: int, christmas := false) -> void:
	var at := point if christmas else layout.grove_position(point)
	_trunk(at, TreeLayout.BROADLEAF_TRUNK, height * 0.6, style)


func _trunk(at: Vector2, width: float, height: float, style: int) -> void:
	_round(at, at, TreeLayout.trunk_radius(at, width, style), Vector2(0, height))


func _stream(path: PackedVector2Array) -> void:
	for i in range(1, path.size()):
		var a := path[i - 1]
		var b := path[i]
		var across := (b - a).orthogonal().normalized() * 26.0
		if across == Vector2.ZERO: continue
		_polygon(PackedVector2Array([a - across, b - across, b + across, a + across]), WATER_HEIGHT, true)
		# Close the outside of the joint between adjacent rendered strips.
		if i + 1 < path.size(): _round(b, b, 26.0, WATER_HEIGHT, true, true)


func _model_box(frame: Transform2D, center: Vector2, size: Vector2, height: Vector2, solid := true) -> void:
	_box(frame, Rect2((center - size * 0.5) / SCALE, size / SCALE), height, solid)


func _box(frame: Transform2D, rect: Rect2, height: Vector2, solid := true) -> void:
	var a := rect.position
	var b := rect.end
	_polygon(frame * PackedVector2Array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)]), height, false, solid)


func _polygon(points: PackedVector2Array, height: Vector2, water := false, solid := true) -> void:
	if points.size() < 3: return
	var shape := Shape.new()
	shape.polygon = points
	shape.bounds = Rect2(points[0], Vector2.ZERO)
	for point in points: shape.bounds = shape.bounds.expand(point)
	shape.height = height
	shape.water = water
	shape.solid = solid
	_add(shape)


func _round(a: Vector2, b: Vector2, radius: float, height: Vector2, solid := true, water := false) -> Shape:
	var shape := Shape.new()
	shape.a = a
	shape.b = b
	shape.radius = radius
	shape.bounds = Rect2(a, b - a).abs().grow(radius)
	shape.height = height
	shape.solid = solid
	shape.water = water
	_add(shape)
	return shape


func _add(shape: Shape) -> void:
	_shapes.append(shape)
	var low := Vector2i((shape.bounds.position / CELL).floor())
	var high := Vector2i((shape.bounds.end / CELL).floor())
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var key := Vector2i(x, y)
			if not _cells.has(key): _cells[key] = []
			_cells[key].append(shape)


## Heights under a raised deck and its piers. Rebuilding is cheap: unchanged
## structures are reused by Infrastructure's own signature.
func _piers() -> void:
	for id: int in infrastructure.road_spans:
		var curve: Curve2D = infrastructure.road_curves[id]
		for span: Dictionary in infrastructure.road_spans[id]:
			for offset in infrastructure.road_pier_offsets(id, span):
				var at := curve.sample_baked_with_rotation(offset)
				_pier(at, ROAD_PIER_ALONG, infrastructure.road_height(id, offset) - 0.12)
				_shapes.back().pier_road = id
				_shapes.back().pier_offset = offset
	for id: int in infrastructure.rail_spans:
		if not infrastructure.tracks.has(id): continue
		for span: Dictionary in infrastructure.rail_spans[id]:
			var depth := Infrastructure.rail_beam_depth(span)
			for offset in infrastructure.rail_pier_offsets(id, span):
				_pier(infrastructure.sample(id, offset), RAIL_PIER_ALONG, infrastructure.rail_height(id, offset) - depth)


func _pier(at: Transform2D, along: float, top: float) -> void:
	_box(Transform2D(at.get_rotation(), at.origin), Rect2(-along * 0.5, -PIER_ACROSS * 0.5, along, PIER_ACROSS), Vector2(0, top))


## The rails stop a car like a low soft edge, except inside level crossings,
## over a tunnel and under a deck whose beam clears the car's roof.
func _rail_corridor(data, openings: Array) -> void:
	for track in data.tracks:
		var length: float = track.length()
		if length < 1.0: continue
		var tunnels: Array = []
		for feature in data.features:
			if feature.kind == "tunnel" and feature.track_id == track.id:
				tunnels.append(Vector2(feature.offset, feature.half_length))
		var own := openings.filter(func(opening): return opening.track.get_instance_id() == track.id)
		var steps := maxi(1, ceili(length / RAIL_STEP))
		var from: Vector2 = track.sample(0.0).origin
		for i in steps:
			var middle := length * (i + 0.5) / steps
			var to: Vector2 = track.sample(length * (i + 1) / steps).origin
			var start := from
			from = to
			var covered := false
			for tunnel: Vector2 in tunnels:
				var distance := absf(middle - tunnel.x)
				if track.closed: distance = minf(distance, length - distance)
				if distance < tunnel.y: covered = true
			if covered: continue
			var height := 0.0
			var radius := Track.BED_HALF
			if _raised and infrastructure.rail_spans.has(track.id) or _raised and infrastructure.supports.has(track.id):
				height = infrastructure.rail_height(track.id, middle)
				var underside := _beam_bottom(infrastructure.rail_spans.get(track.id, []), height, middle, length, track.closed)
				if underside >= HEADROOM:
					if underside < BUS_HEIGHT + 0.01:
						var beam := _round(start, to, radius, Vector2(underside, height))
						beam.bus_only = true
						beam.camera = false
					continue
				if height > 0.1: radius = RAIL_BANK_HALF
			_rail_piece(start, to, Vector2(length * i / steps, length * (i + 1) / steps),
				length if track.closed else 0.0, radius, Vector2(height - 0.12, height + 0.06), own, 0)


## Lowest beam over this piece of track, or no underpass.
func _beam_bottom(spans: Array, height: float, offset: float, length: float, closed: bool) -> float:
	var depth := -1.0
	for span: Dictionary in spans:
		if infrastructure._under_deck([span], offset, length, closed):
			depth = maxf(depth, Infrastructure.rail_beam_depth(span))
	return height - depth if depth >= 0.0 else -INF


## One stretch of corridor with the road crossings of its track cut out of it.
## `along` holds the track offsets of `a` and `b`, `loop` the length of a closed
## track (0 for an open one).
func _rail_piece(a: Vector2, b: Vector2, along: Vector2, loop: float, radius: float, height: Vector2,
		openings: Array, first: int) -> void:
	for i in range(first, openings.size()):
		var opening = openings[i]
		# The rounded ends reach `radius` past a cut, so cut that much wider.
		var cut := RoadArt.WIDTH * 0.5 + radius + SKIN
		# A straight track leaves the road after `cut / sine`; a curved one may stay
		# on it a little longer. Further along is another pass of the same track.
		var reach: float = cut / opening.sine * 1.5
		var middle: float = opening.offset
		if loop > 0.0: middle += roundf(((along.x + along.y) * 0.5 - middle) / loop) * loop
		var across := Bridges.clip_axis((a - opening.center).dot(opening.side), (b - a).dot(opening.side), -cut, cut)
		var near := Bridges.clip_axis(along.x - middle, along.y - along.x, -reach, reach)
		var low := maxf(0.0, maxf(across.x, near.x))
		var high := minf(1.0, minf(across.y, near.y))
		if low >= high: continue
		var cut_piece := _round(a.lerp(b, low), a.lerp(b, high), radius, height, false)
		cut_piece.camera = false
		crossing_rails.append(cut_piece)
		cut_piece.crossing_track = opening.track
		cut_piece.crossing_offset = lerpf(along.x, along.y, (low + high) * 0.5)
		if low > 0.001:
			_rail_piece(a, a.lerp(b, low), Vector2(along.x, lerpf(along.x, along.y, low)), loop, radius, height, openings, i + 1)
		if high < 0.999:
			_rail_piece(a.lerp(b, high), b, Vector2(lerpf(along.x, along.y, high), along.y), loop, radius, height, openings, i + 1)
		return
	var shape := _round(a, b, radius, height)
	shape.camera = false


## Include hand-placed crossings and the selected leg of a switch, even
## when the driven car has no road id for RoadTraffic's indexed lookup.
func train_limit(train: Node2D, car: Node2D, support: Bridges.Support, margin: float) -> float:
	var limit := INF
	if crossing_rails.is_empty(): return limit
	var reach: Vector2 = Vector2.ONE * (car.body_half_length() + 2.0)
	var low := Vector2i(((car.position - reach) / CELL).floor())
	var high := Vector2i(((car.position + reach) / CELL).floor())
	_stamp += 1
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var bucket = _cells.get(Vector2i(x, y))
			if bucket == null: continue
			for piece: Shape in bucket:
				if piece.seen == _stamp or not is_instance_valid(piece.crossing_track): continue
				piece.seen = _stamp
				if support != null and support.height > piece.height.y + 0.02: continue
				if depth_in(piece, car.position, car.rotation, car.kind in RoadKind.LONG) <= 0.0: continue
				var distance: float = train.distance_ahead_to(train.network, piece.crossing_track, piece.crossing_offset, 250.0)
				if distance >= 0.0: limit = minf(limit, maxf(0.0, distance - margin))
	return limit


func pose_clear(position: Vector2, angle: float, support: Bridges.Support = null, gates: Array = [], bus := false) -> bool:
	return contact(position, angle, support, gates, bus) == Vector2.ZERO


## Outward normal of the first overlapping obstacle with the small stable
## clearance included. The caller projects inward movement away from it.
## `support` is the deck carrying the car, `gates` the closed crossing zones.
func contact(position: Vector2, angle: float, support: Bridges.Support = null, gates: Array = [], bus := false) -> Vector2:
	var hit := _query_contact(position, angle, support, gates, false, bus)
	return Vector2(hit.x, hit.y)


## Aggregate depth gives an overlapping pose a way out even when no single
## bounded substep can clear all obstacles. Ordinary steering takes the first hit.
func penetration(position: Vector2, angle: float, support: Bridges.Support = null, gates: Array = [], bus := false) -> float:
	return _query_contact(position, angle, support, gates, true, bus).z


## How deep a car at this pose reaches into one gate zone.
static func depth_in(shape: Shape, position: Vector2, angle: float, bus := false) -> float:
	var heading := Vector2.from_angle(angle)
	var center := position if bus else position + Vector2(-heading.y, heading.x) * BODY_SIDE_OFFSET
	var spine := heading * (BUS_HALF_SPINE if bus else BODY_HALF_SPINE)
	var radius := (BUS_RADIUS if bus else BODY_RADIUS) + SKIN
	var bounds := Rect2(center - spine, spine * 2.0).abs().grow(radius)
	if not shape.bounds.intersects(bounds, true): return 0.0
	return _contact_shape(shape, center - spine, center + spine, radius, false).z


static func polygon_shape(points: PackedVector2Array, height: Vector2) -> Shape:
	var shape := Shape.new()
	shape.polygon = points
	shape.bounds = Rect2(points[0], Vector2.ZERO)
	for point in points: shape.bounds = shape.bounds.expand(point)
	shape.height = height
	return shape


func _query_contact(position: Vector2, angle: float, support: Bridges.Support, gates: Array, total_depth: bool, bus: bool) -> Vector3:
	var heading := Vector2.from_angle(angle)
	var center := position if bus else position + Vector2(-heading.y, heading.x) * BODY_SIDE_OFFSET
	var spine := heading * (BUS_HALF_SPINE if bus else BODY_HALF_SPINE)
	var radius := (BUS_RADIUS if bus else BODY_RADIUS) + SKIN
	var a := center - spine
	var b := center + spine
	var bounds := Rect2(a, b - a).abs().grow(radius)
	var low := Vector2i((bounds.position / CELL).floor())
	var high := Vector2i((bounds.end / CELL).floor())
	# A carried car passes over everything below its deck and under what hangs
	# above its roof; on the ground every solid footprint counts as before.
	var floor_height := -INF
	var roof_height := INF
	if support != null and support.height > 0.04:
		floor_height = support.height - 0.02
		roof_height = support.height + (BUS_HEIGHT if bus else CAR_HEIGHT)
	var depth := 0.0
	var least := 0.0 if total_depth else OVERLAP_NOISE
	_stamp += 1
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var bucket = _cells.get(Vector2i(x, y))
			if bucket == null: continue
			for shape: Shape in bucket:
				if shape.seen == _stamp or (shape.bus_only and not bus): continue
				if not shape.solid and not (bus and shape.height.x > CAR_HEIGHT and shape.height.x <= BUS_HEIGHT): continue
				shape.seen = _stamp
				if not shape.bounds.intersects(bounds, true): continue
				if shape.height.y < floor_height or shape.height.x > roof_height: continue
				# At the ramp crest a long nose is higher than the body centre.
				if support != null and shape.pier_road == support.road and absf(shape.pier_offset - support.offset) < 40.0: continue
				var hit := _contact_shape(shape, a, b, radius, total_depth)
				if hit.z <= least: continue
				if not total_depth: return hit
				depth += hit.z
	for shape: Shape in gates:
		if not shape.bounds.intersects(bounds, true): continue
		if shape.height.y < floor_height or shape.height.x > roof_height: continue
		var hit := _contact_shape(shape, a, b, radius, total_depth)
		if hit.z <= least: continue
		if not total_depth: return hit
		depth += hit.z
	if not bridges.is_empty():
		var over := 0.0
		if support != null: over = bridges.guard(a, center, b, support, radius - SKIN)
		else: over = bridges.bank(a, center, b, radius, BUS_HEIGHT + Bridges.BEAM_DEPTH if bus else Bridges.UNDERPASS)
		if over > least:
			if not total_depth: return Vector3(bridges.normal.x, bridges.normal.y, over)
			depth += over
	return Vector3(0, 0, depth)


static func _contact_shape(shape: Shape, a: Vector2, b: Vector2, radius: float, need_depth: bool) -> Vector3:
	var polygon := shape.polygon
	if polygon.is_empty():
		var delta := _closest_delta(a, b, shape.a, shape.b)
		var reach := radius + shape.radius
		if delta.length_squared() >= reach * reach: return Vector3.ZERO
		var distance := delta.length()
		var center := (a + b) * 0.5
		var depth := reach - distance
		if need_depth and shape.a == shape.b:
			# Track progress towards either rounded end even while the obstacle
			# sits beside the straight part of the spine at a constant distance.
			var along := absf((center - shape.a).dot((b - a).normalized()))
			depth += maxf(0.0, a.distance_to(b) * 0.5 - along)
		if distance > 0.0:
			var normal := delta / distance
			return Vector3(normal.x, normal.y, depth)
		var nearest := shape.a if shape.a == shape.b else Geometry2D.get_closest_point_to_segment(center, shape.a, shape.b)
		var outward := (center - nearest).normalized()
		if outward == Vector2.ZERO:
			var axis := shape.b - shape.a if shape.a != shape.b else b - a
			outward = axis.normalized()
			if shape.a != shape.b: outward = outward.orthogonal()
			if outward == Vector2.ZERO: outward = Vector2.RIGHT
		# When the spine crosses the obstacle, the closest pair alone would
		# report a constant depth as the car reverses past the same point.
		if need_depth and shape.a != shape.b:
			depth += absf((b - a).dot(outward)) * 0.5 - (center - nearest).dot(outward)
		return Vector3(outward.x, outward.y, depth)
	var best := INF
	var normal := Vector2.ZERO
	var face := Vector2.ZERO
	var edge_point := Vector2.ZERO
	var clockwise := Geometry2D.is_polygon_clockwise(polygon)
	for i in polygon.size():
		var p := polygon[i]
		var q := polygon[(i + 1) % polygon.size()]
		var edge := q - p
		if edge.length_squared() <= 0.00000001: continue
		var offset := _closest_delta(a, b, p, q)
		var dist := offset.length_squared()
		if dist >= best: continue
		best = dist
		normal = offset
		face = Vector2(edge.y, -edge.x).normalized() * (-1 if clockwise else 1)
		edge_point = p
	if best == INF: return Vector3.ZERO
	var center := (a + b) * 0.5
	var inside := Geometry2D.is_point_in_polygon(center, polygon)
	if inside or best == 0.0:
		var escape := radius
		if need_depth:
			escape += absf((b - a).dot(face)) * 0.5 - (center - edge_point).dot(face)
		return Vector3(face.x, face.y, maxf(0.000001, escape))
	if best >= radius * radius: return Vector3.ZERO
	var distance := sqrt(best)
	normal /= distance
	return Vector3(normal.x, normal.y, radius - distance)


## Displacement from the closest point of cd to the closest point of ab.
## Endpoint tests cover disjoint 2D segments and avoid constructing a pair array.
static func _closest_delta(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> Vector2:
	if c == d: return Geometry2D.get_closest_point_to_segment(c, a, b) - c
	if Geometry2D.segment_intersects_segment(a, b, c, d) != null: return Vector2.ZERO
	var best := a - Geometry2D.get_closest_point_to_segment(a, c, d)
	var second := b - Geometry2D.get_closest_point_to_segment(b, c, d)
	if second.length_squared() < best.length_squared(): best = second
	second = Geometry2D.get_closest_point_to_segment(c, a, b) - c
	if second.length_squared() < best.length_squared(): best = second
	second = Geometry2D.get_closest_point_to_segment(d, a, b) - d
	return second if second.length_squared() < best.length_squared() else best


## First intersection along a 3D segment, as a length fraction. Clip against
## the height interval first, then test the resulting span against the map
## footprint expanded by the camera's near-plane margin.
func camera_fraction(from: Vector3, to: Vector3, margin: float) -> float:
	var a := Vector2(from.x, from.z) / SCALE
	var b := Vector2(to.x, to.z) / SCALE
	var reach := margin / SCALE
	var bounds := Rect2(a, b - a).abs().grow(reach)
	var low := Vector2i((bounds.position / CELL).floor())
	var high := Vector2i((bounds.end / CELL).floor())
	var hit := 1.0
	_stamp += 1
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var bucket = _cells.get(Vector2i(x, y))
			if bucket == null: continue
			for shape: Shape in bucket:
				if shape.seen == _stamp or not shape.camera: continue
				shape.seen = _stamp
				if not shape.bounds.intersects(bounds, true): continue
				var slab := Bridges.clip_axis(from.y, to.y - from.y, shape.height.x - margin, shape.height.y + margin)
				var first := maxf(slab.x, 0.0)
				var last := minf(slab.y, hit)
				if first > last: continue
				var local := _ray_shape(shape, a.lerp(b, first), a.lerp(b, last), reach)
				if local < INF: hit = minf(hit, lerpf(first, last, local))
	if not bridges.is_empty(): hit = bridges.camera_fraction(from, to, margin, hit)
	return hit


static func _ray_shape(shape: Shape, a: Vector2, b: Vector2, margin: float) -> float:
	var polygon := shape.polygon
	if polygon.is_empty(): return _ray_round(a, b, shape.a, shape.b, shape.radius + margin)
	if Geometry2D.is_point_in_polygon(a, polygon): return 0.0
	var hit := INF
	for i in polygon.size():
		hit = minf(hit, _ray_round(a, b, polygon[i], polygon[(i + 1) % polygon.size()], margin))
	return hit


static func _ray_round(a: Vector2, b: Vector2, p: Vector2, q: Vector2, radius: float) -> float:
	var dir := b - a
	var hit := _ray_circle(a - p, dir, radius)
	if p == q: return hit
	hit = minf(hit, _ray_circle(a - q, dir, radius))
	var axis := (q - p).normalized()
	var side := axis.orthogonal()
	var x := Bridges.clip_axis((a - p).dot(axis), dir.dot(axis), 0.0, p.distance_to(q))
	var y := Bridges.clip_axis((a - p).dot(side), dir.dot(side), -radius, radius)
	var enter := maxf(0.0, maxf(x.x, y.x))
	if enter <= minf(1.0, minf(x.y, y.y)): return minf(hit, enter)
	return hit


static func _ray_circle(p: Vector2, dir: Vector2, radius: float) -> float:
	var c := p.length_squared() - radius * radius
	if c <= 0.0: return 0.0
	var along := p.dot(dir)
	var length := dir.length_squared()
	var determinant := along * along - length * c
	if along >= 0.0 or length <= 0.000001 or determinant < 0.0: return INF
	var hit := (-along - sqrt(determinant)) / length
	return hit if hit <= 1.0 else INF
