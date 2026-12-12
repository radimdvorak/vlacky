extends RefCounted
## Rail and road bridge heights in 3D: the surface under the whole deck picks the
## target and safe minimum, a tight ramp lowers the deck instead of steepening it,
## and piers keep roads, footpaths and other rails clear.
const Main := preload("res://scripts/main.gd")
const State := preload("res://scripts/world_state.gd")
const Infrastructure := preload("res://scripts/view3d/infrastructure.gd")
const BridgeProfile := preload("res://scripts/bridge_profile.gd")
const CrossingRules := preload("res://scripts/walkway_crossings.gd")
const Support := preload("res://tests/test_support.gd")
const View3D := preload("res://scripts/view3d/world_view.gd")
const ViewMode := preload("res://scripts/view3d/view_mode.gd")
const StreamNetwork := preload("res://scripts/stream_network.gd")
const BoatModels := preload("res://scripts/view3d/boat_models.gd")
const Boat := preload("res://scripts/boat.gd")
const Cargo := preload("res://scripts/cargo.gd")
const RenderOptions := preload("res://scripts/view3d/render_options.gd")
const Action := Main.Toolbar.Action


static func run_quick(t) -> void:
	_rail_categories(t)
	_combined_surfaces(t)
	_short_open_track(t)
	_road_lake(t)
	_lake_decks(t)
	_stream_rail_ramps(t)
	_stream_road_ramps(t)
	_axles_on_ramp(t)
	await _wheelbases(t)
	_crossing_room(t)
	_level_crossing_deck(t)
	_level_crossing_at_deck_edge(t)
	_reconfigure_road_heights(t)
	_elevated_surfaces(t)
	_road_and_ground_rail(t)
	_closed_road_seam(t)
	_road_end_gap(t)
	_self_crossing_pier(t)
	_pier_clear(t)
	_lake_band(t)
	_surface_budget(t)
	_budget_conservative(t)
	await _walkway_board_ramp(t)
	await _transitive_support(t)
	await _support_without_bridge(t)
	await _zebra_ramp(t)


static func _rail_categories(t) -> void:
	var made := _geometry(2400.0)
	var geometry: State.Geometry = made.geometry
	var track: State.TrackData = made.track
	_bridge(geometry, track.id, 200.0, 60.0)
	geometry.walkways.append(PackedVector2Array([Vector2(600, -120), Vector2(600, 120)]))
	geometry.lakes.append(PackedVector2Array([Vector2(980, -30), Vector2(1020, -30), Vector2(1020, 30), Vector2(980, 30)]))
	geometry.roads.append(PackedVector2Array([Vector2(1400, -120), Vector2(1400, 120)]))
	var crossing := _track(1002, 200.0, Vector2(1800, 0), Vector2(0, -100), Vector2(0, 100))
	geometry.tracks.append(crossing)
	for center in [600.0, 1000.0, 1400.0, 1800.0]:
		_bridge(geometry, track.id, center, 60.0)
	var infrastructure := Infrastructure.new()
	infrastructure.configure(null, geometry, [])
	var spans: Array = infrastructure.rail_spans[track.id]
	t._check(spans.size() == 5, "The fixture builds five rail bridge spans")
	_expect_span(t, spans[0], BridgeProfile.Under.MEADOW, "meadow", "a meadow")
	_expect_span(t, spans[1], BridgeProfile.Under.WALKWAY, "footpath", "a footpath")
	_expect_span(t, spans[2], BridgeProfile.Under.LAKE, "lake", "a lake")
	_expect_span(t, spans[3], BridgeProfile.Under.ROAD, "road", "a road")
	_expect_span(t, spans[4], BridgeProfile.Under.RAIL, "rail", "another rail")
	t._check(is_equal_approx(infrastructure.rail_height(track.id, 1800.0), BridgeProfile.RAIL_TARGET[BridgeProfile.Under.RAIL]), "The deck itself takes the target height of the highest surface")
	t._check(infrastructure.rail_height(track.id, 200.0 + 60.0 + 69.0) < 0.001, "A low bridge over a meadow ends its ramp in about 68 map units")
	t._check(infrastructure.rail_height(track.id, 1800.0 + 60.0 + 90.0) > 0.5, "A rail bridge keeps its long proportional ramp")


static func _combined_surfaces(t) -> void:
	var made := _geometry(2000.0)
	var geometry: State.Geometry = made.geometry
	var track: State.TrackData = made.track
	_bridge(geometry, track.id, 500.0, 60.0)
	geometry.streams.append(PackedVector2Array([Vector2(460, -120), Vector2(460, 120)]))
	geometry.walkways.append(PackedVector2Array([Vector2(500, -120), Vector2(500, 120)]))
	geometry.roads.append(PackedVector2Array([Vector2(500, -120), Vector2(500, 120)]))
	_bridge(geometry, track.id, 1500.0, 60.0)
	geometry.walkways.append(PackedVector2Array([Vector2(1500, -120), Vector2(1500, 120)]))
	var crossing := _track(1003, 200.0, Vector2(1500, 0), Vector2(0, -100), Vector2(0, 100))
	geometry.tracks.append(crossing)
	var infrastructure := Infrastructure.new()
	infrastructure.configure(null, geometry, [])
	var spans: Array = infrastructure.rail_spans[track.id]
	_expect_span(t, spans[0], BridgeProfile.Under.ROAD, "road", "a stream, a footpath and a road together")
	_expect_span(t, spans[1], BridgeProfile.Under.RAIL, "rail", "a footpath and a rail together")


static func _short_open_track(t) -> void:
	# The same short open track as walkway-3d-close.png: 400 units long, an
	# 80-unit deck on each side, a footpath below.
	var made := _geometry(400.0)
	var geometry: State.Geometry = made.geometry
	var track: State.TrackData = made.track
	geometry.walkways.append(PackedVector2Array([Vector2(200, -120), Vector2(200, 120)]))
	_bridge(geometry, track.id, 200.0, 80.0)
	var infrastructure := Infrastructure.new()
	infrastructure.configure(null, geometry, [])
	var span: Dictionary = infrastructure.rail_spans[track.id][0]
	t._check(span.under == BridgeProfile.Under.WALKWAY, "The short open track sees the footpath below")
	t._check(absf(span.height - 120.0 * BridgeProfile.RAIL_HEIGHT / BridgeProfile.RAIL_RAMP) < 0.01,
		"A 120-unit ramp lowers the footpath bridge to its exact proportional height (%.3f)" % span.height)
	t._check(absf(span.height - 0.969) < 0.01 and span.ramp < BridgeProfile.RAIL_RAMP,
		"The footpath deck is lower and its ramp shorter than the old full bridge")
	t._check(span.height > BridgeProfile.RAIL_MINIMUM[BridgeProfile.Under.WALKWAY],
		"A shortened ramp never goes below the footpath safe minimum")
	# A deck this short cannot fit the minimum ramp; the height still stops at
	# the safe minimum instead of growing a vertical wall.
	var tiny := _geometry(240.0)
	var tiny_geometry: State.Geometry = tiny.geometry
	var tiny_track: State.TrackData = tiny.track
	tiny_geometry.walkways.append(PackedVector2Array([Vector2(120, -120), Vector2(120, 120)]))
	_bridge(tiny_geometry, tiny_track.id, 120.0, 80.0)
	var tight := Infrastructure.new()
	tight.configure(null, tiny_geometry, [])
	var tight_span: Dictionary = tight.rail_spans[tiny_track.id][0]
	t._check(is_equal_approx(tight_span.height, BridgeProfile.RAIL_MINIMUM[BridgeProfile.Under.WALKWAY]),
		"An extremely short footpath bridge stops exactly at the safe minimum (%.3f)" % tight_span.height)
	t._check(tight.rail_height(tiny_track.id, 120.0) > 0.87, "The minimum clearance is kept over the tight deck")
	var steepness: float = tight_span.height / 40.0
	t._check(steepness < 2.1 / 40.0 * 0.5, "The tight ramp is far less steep than the old 2.1-high deck")
	# Every category stops at its own safe minimum on the same 70 units of room.
	var tight_cases := [
		{"kind": "meadow", "under": BridgeProfile.Under.MEADOW},
		{"kind": "road", "under": BridgeProfile.Under.ROAD},
		{"kind": "lake", "under": BridgeProfile.Under.LAKE},
		{"kind": "rail", "under": BridgeProfile.Under.RAIL},
	]
	for tight_case in tight_cases:
		var case := _geometry(220.0)
		var case_geometry: State.Geometry = case.geometry
		var case_track: State.TrackData = case.track
		match tight_case.kind:
			"road":
				case_geometry.roads.append(PackedVector2Array([Vector2(110, -120), Vector2(110, 120)]))
			"lake":
				case_geometry.lakes.append(PackedVector2Array([Vector2(80, -30), Vector2(140, -30), Vector2(140, 30), Vector2(80, 30)]))
			"rail":
				case_geometry.tracks.append(_track(1005 + int(tight_case.under), 200.0, Vector2(110, 0), Vector2(0, -100), Vector2(0, 100)))
		_bridge(case_geometry, case_track.id, 110.0, 80.0)
		var case_view := Infrastructure.new()
		case_view.configure(null, case_geometry, [])
		var case_span: Dictionary = case_view.rail_spans[case_track.id][0]
		t._check(is_equal_approx(case_span.height, BridgeProfile.RAIL_MINIMUM[tight_case.under]),
			"A tight %s bridge stops exactly at its safe minimum (%.2f)" % [tight_case.kind, case_span.height])


static func _road_lake(t) -> void:
	var stream := _road_geometry(1000.0, Vector2(440, 560))
	stream.streams.append(PackedVector2Array([Vector2(500, -70), Vector2(500, 70)]))
	var stream_view := Infrastructure.new()
	stream_view.configure(null, stream, [])
	var stream_span: Dictionary = stream_view.road_spans[0][0]
	t._check(is_equal_approx(stream_span.height, BridgeProfile.STREAM_ROAD_HEIGHT) and is_equal_approx(stream_span.ramp, BridgeProfile.STREAM_ROAD_RAMP),
		"A road bridge over a stream raises its deck with smooth approaches")
	stream.streams.clear()
	stream_view.configure(null, stream, [])
	t._check(is_equal_approx(stream_view.road_height(0, 500), BridgeProfile.ROAD_HEIGHT),
		"The same span over dry land keeps its original deck height")
	var lake := _road_geometry(1000.0, Vector2(440, 560))
	lake.lakes.append(PackedVector2Array([Vector2(450, -30), Vector2(550, -30), Vector2(550, 30), Vector2(450, 30)]))
	var lake_view := Infrastructure.new()
	lake_view.configure(null, lake, [])
	var lake_span: Dictionary = lake_view.road_spans[0][0]
	t._check(is_equal_approx(lake_span.height, BridgeProfile.ROAD_LAKE_HEIGHT),
		"A road bridge over a lake rises to the sailboat mast clearance (%.2f)" % lake_span.height)
	t._check(lake_span.height > 0.89 and absf(lake_span.ramp - BridgeProfile.ROAD_LAKE_HEIGHT * BridgeProfile.RAMP_PER_HEIGHT) < 0.5,
		"The lake bridge ramp follows the same gentle slope as a rail bridge")
	t._check(is_equal_approx(lake_view.road_height(0, 500.0), BridgeProfile.ROAD_LAKE_HEIGHT), "The lake deck itself reaches the raised height")
	t._check(lake_view.road_height(0, 500.0 + 60.0 + 74.0) > 0.4 and lake_view.road_height(0, 500.0 + 60.0 + 148.0) < 0.05,
		"The raised road eases down over its full ramp")
	var tight := _road_geometry(300.0, Vector2(90, 210))
	tight.lakes.append(PackedVector2Array([Vector2(110, -30), Vector2(190, -30), Vector2(190, 30), Vector2(110, 30)]))
	var tight_view := Infrastructure.new()
	tight_view.configure(null, tight, [])
	var tight_span: Dictionary = tight_view.road_spans[0][0]
	t._check(is_equal_approx(tight_span.height, BridgeProfile.ROAD_LAKE_MINIMUM),
		"A lake bridge with only 90 units of ramp drops exactly to its safe minimum (%.2f)" % tight_span.height)


## A deck over only a lake keeps the full mast and its passengers: the lake
## height with the ordinary beam and ramp slope. Any land surface below
## keeps its own taller profile.
static func _lake_decks(t) -> void:
	var made := _geometry(1000.0)
	var geometry: State.Geometry = made.geometry
	var track: State.TrackData = made.track
	geometry.lakes.append(PackedVector2Array([Vector2(440, -60), Vector2(560, -60), Vector2(560, 60), Vector2(440, 60)]))
	_bridge(geometry, track.id, 500.0, 60.0)
	var view := Infrastructure.new()
	view.configure(null, geometry, [])
	var span: Dictionary = view.rail_spans[track.id][0]
	t._check(span.under == BridgeProfile.Under.LAKE and not span.stream and is_equal_approx(span.height, BridgeProfile.RAIL_TARGET[BridgeProfile.Under.LAKE]) and absf(span.ramp - span.height * BridgeProfile.RAMP_PER_HEIGHT) < 0.5,
		"A rail deck over only a lake keeps the full lake height and slope (%.2f)" % span.height)
	geometry.walkways.append(PackedVector2Array([Vector2(500, -120), Vector2(500, 120)]))
	view.configure(null, geometry, [])
	var walk_span: Dictionary = view.rail_spans[track.id][0]
	t._check(walk_span.under == BridgeProfile.Under.LAKE and not walk_span.stream and is_equal_approx(walk_span.height, BridgeProfile.RAIL_TARGET[BridgeProfile.Under.LAKE]),
		"The lake is the highest surface under the same deck (%.2f)" % walk_span.height)


## Steepest ramp of a rail or road profile in degrees, sampled every map unit.
static func _steepest(view: Infrastructure, rail: bool, id: int, from: float, to: float) -> float:
	var best := 0.0
	var at := from
	while at < to:
		var a := view.rail_height(id, at) if rail else view.road_height(id, at)
		var b := view.rail_height(id, at + 1.0) if rail else view.road_height(id, at + 1.0)
		best = maxf(best, rad_to_deg(atan(absf(b - a) / View3D.SCALE)))
		at += 1.0
	return best


## A track along x crossing a stream at 1000, with the derived stream bridge.
static func _stream_rail(length: float, crossings: Array = [], depot_end := false) -> Infrastructure:
	var made := _geometry(length)
	var geometry: State.Geometry = made.geometry
	geometry.streams.append(PackedVector2Array([Vector2(1000, -120), Vector2(1000, 120)]))
	_bridge(geometry, made.track.id, 1000.0, 40.0)
	if depot_end:
		var depot := State.FeatureData.new()
		depot.kind = "depot"
		depot.transform = Transform2D(0.0, Vector2(length, 0))
		geometry.features.append(depot)
	var view := Infrastructure.new()
	view.configure(null, geometry, crossings)
	return view


static func _stream_rail_ramps(t) -> void:
	var free := _stream_rail(2400.0)
	var span: Dictionary = free.rail_spans[1001][0]
	t._check(span.stream and is_equal_approx(span.height, BridgeProfile.STREAM_RAIL_TARGET) and is_equal_approx(span.ramp, BridgeProfile.STREAM_RAIL_RAMP),
		"A rail deck over a stream is lower (%.2f) with a long gentle ramp (%.0f)" % [span.height, span.ramp])
	# The real sailboat: its hull mesh rolled as far as it rocks, floating on the
	# water layer and lifted by its highest bob.
	var hull: ArrayMesh = BoatModels.new().boat(0, 0)
	var roll := Basis(Vector3.RIGHT, View3D.BOAT_ROLL)
	var hull_top := -INF
	for surface in hull.get_surface_count():
		for vertex in hull.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
			hull_top = maxf(hull_top, maxf((roll * vertex).y, (roll.inverse() * vertex).y))
	var bow: float = hull_top + float(RenderOptions.DEFAULT_WATER_LAYER_HEIGHTS[2]) + View3D.BOAT_BOB
	var underside: float = BridgeProfile.STREAM_RAIL_MINIMUM - BridgeProfile.DECK_BEAM.rail
	t._check(underside - bow >= StreamNetwork.DECK_CLEARANCE - 0.0001 and StreamNetwork.BOAT_REACH >= bow - 0.003,
		"The lowest stream rail beam stays 0.02 above the rocking bow on the water (gap %.3f, bow %.3f)" % [underside - bow, bow])
	t._check(StreamNetwork.deck_clears("rail", BridgeProfile.STREAM_RAIL_MINIMUM) and not StreamNetwork.deck_clears("rail", BridgeProfile.STREAM_RAIL_MINIMUM - 0.02),
		"The boat graph passes exactly the decks that keep this gap")
	var free_slope := _steepest(free, true, 1001, 800.0, 1200.0)
	t._check(free_slope < 14.0 and free.rail_height(1001, 1000.0 + 40.0 + BridgeProfile.STREAM_RAIL_RAMP + 1.0) < 0.001,
		"The free stream ramp climbs at most 14 degrees (%.1f) and ends after 140 units" % free_slope)
	# A level crossing just beyond the ramp no longer multiplies a second descent.
	var beyond := _stream_rail(2400.0, [_level_crossing(1001, 1000.0 + 40.0 + 175.0)])
	var same := true
	for at in range(1040, 1181, 5): same = same and absf(beyond.rail_height(1001, at) - free.rail_height(1001, at)) < 0.0001
	t._check(same and _steepest(beyond, true, 1001, 1000.0, 1240.0) < 14.0 and beyond.rail_height(1001, 1215.0) < 0.001,
		"A crossing past the ramp leaves the ramp unchanged and stays at road level")
	# Older worlds: a crossing inside the ramp keeps a bounded slope and its level.
	# The asphalt across the rails stays level; only a very near old crossing
	# leaves a short, steeper ramp.
	for legacy in [{"gap": 100.0, "limit": 26.0}, {"gap": 70.0, "limit": 40.0}, {"gap": 40.0, "limit": 72.0}]:
		var at: float = 1040.0 + float(legacy.gap)
		var old := _stream_rail(2400.0, [_level_crossing(1001, at)])
		var slope := _steepest(old, true, 1001, 1000.0, at + 40.0)
		var asphalt := 0.0
		for d in range(-28, 29, 2): asphalt = maxf(asphalt, old.rail_height(1001, at + d))
		t._check(slope < float(legacy.limit) and asphalt < 0.005 and old.rail_height(1001, 1040.0) >= BridgeProfile.STREAM_RAIL_MINIMUM - 0.0001,
			"An old crossing %.0f past the stream deck keeps its asphalt level (%.3f) and the ramp below %.0f degrees (%.1f)" % [legacy.gap, asphalt, legacy.limit, slope])
	# A taller deck over a stream and a road keeps the ordinary crossing easing.
	var mixed := _geometry(2400.0)
	mixed.geometry.streams.append(PackedVector2Array([Vector2(1000, -120), Vector2(1000, 120)]))
	mixed.geometry.roads.append(PackedVector2Array([Vector2(1020, -120), Vector2(1020, 120)]))
	_bridge(mixed.geometry, 1001, 1000.0, 40.0)
	var mixed_view := Infrastructure.new()
	mixed_view.configure(null, mixed.geometry, [_level_crossing(1001, 1090.0)])
	var mixed_span: Dictionary = mixed_view.rail_spans[1001][0]
	var mixed_level := 0.0
	for d in range(-20, 21, 2): mixed_level = maxf(mixed_level, mixed_view.rail_height(1001, 1090.0 + d))
	t._check(not mixed_span.stream and not mixed_span.has("ramp_after") and mixed_level < 0.005,
		"An old crossing beside a deck over a stream and a road stays level (%.3f)" % mixed_level)
	# A branch leaving a switch never keeps a level deck over the main line.
	var junction := _geometry(2400.0)
	var branch := _track(1007, 300.0, Vector2(800, 0), Vector2(0, 0), Vector2(0, 300))
	junction.geometry.tracks.append(branch)
	junction.geometry.streams.append(PackedVector2Array([Vector2(600, 100), Vector2(1000, 100)]))
	_bridge(junction.geometry, 1007, 100.0, 40.0)
	var junction_view := Infrastructure.new()
	junction_view.configure(null, junction.geometry, [])
	var branch_span: Dictionary = junction_view.rail_spans[1007][0]
	t._check(branch_span.stream and junction_view.rail_height(1007, 0.0) < 0.001 and junction_view.rail_height(1001, 800.0) < 0.001 and
		Infrastructure.deck_range(branch_span, 300.0, false).x > 1.0,
		"A branch crossing a stream near its switch ramps down to the switch instead of a deck over the main line")
	t._check(absf(junction_view.switch_rail(1007, 100.0).x - junction_view.rail_height(1007, 100.0)) < 0.001 and
		junction_view.switch_rail(1007, 100.0).x > 0.4 and junction_view.switch_rail(1001, 800.0).x < 0.001,
		"A switch marker takes the height of its own track, on a deck or on the ground")
	# Real instance ids are 64-bit: neighbouring ids must keep their own switch ends.
	var ids := _geometry(2400.0)
	var main_id: int = (1 << 35) + 3
	ids.track.id = main_id
	var joined := _track((1 << 35) + 1, 300.0, Vector2(800, 0), Vector2(0, 0), Vector2(0, 300))
	var free_end := _track((1 << 35) + 2, 300.0, Vector2(1500, 40), Vector2(0, 0), Vector2(0, 300))
	ids.geometry.tracks.append(joined)
	ids.geometry.tracks.append(free_end)
	ids.geometry.streams.append(PackedVector2Array([Vector2(600, 100), Vector2(1700, 100)]))
	_bridge(ids.geometry, joined.id, 100.0, 40.0)
	_bridge(ids.geometry, free_end.id, 60.0, 40.0)
	var ids_view := Infrastructure.new()
	ids_view.configure(null, ids.geometry, [])
	var free_span: Dictionary = ids_view.rail_spans[free_end.id][0]
	t._check(ids_view.rail_height(joined.id, 0.0) < 0.001 and is_equal_approx(ids_view.rail_height(free_end.id, 0.0), free_span.height),
		"With neighbouring 64-bit ids, the switch end ramps down and the free end stays level")
	# An open end too near for a ramp keeps the deck level to the end on a pier.
	var near_end := _stream_rail(1100.0)
	var near_span: Dictionary = near_end.rail_spans[1001][0]
	t._check(is_equal_approx(near_end.rail_height(1001, 1100.0), near_span.height) and
		Infrastructure.deck_range(near_span, 1100.0, false).y == 1100.0 and _steepest(near_end, true, 1001, 800.0, 1099.0) < 14.0,
		"A track ending 60 units past the deck stays level to its end instead of a cliff")
	var short_end := _stream_rail(1150.0)
	var short_slope := _steepest(short_end, true, 1001, 1000.0, 1149.0)
	t._check(short_end.rail_height(1001, 1150.0) < 0.001 and short_slope < 18.0,
		"A track ending 110 units past the deck squeezes the ramp to at most 18 degrees (%.1f)" % short_slope)
	var shed := _stream_rail(1150.0, [], true)
	var inside := 0.0
	for at in range(1150 - int(Infrastructure.DEPOT_LENGTH), 1151, 5): inside = maxf(inside, shed.rail_height(1001, at))
	t._check(inside < 0.001, "A track end with an engine shed reaches the ground at the shed doors (%.3f inside)" % inside)
	# A bridge over dry land keeps its original profile and deck.
	var dry := _geometry(2400.0)
	_bridge(dry.geometry, dry.track.id, 1000.0, 40.0)
	var dry_view := Infrastructure.new()
	dry_view.configure(null, dry.geometry, [])
	var dry_span: Dictionary = dry_view.rail_spans[1001][0]
	t._check(not dry_span.stream and is_equal_approx(dry_span.height, BridgeProfile.RAIL_TARGET[BridgeProfile.Under.MEADOW]) and
		absf(dry_span.ramp - BridgeProfile.RAIL_TARGET[BridgeProfile.Under.MEADOW] * BridgeProfile.RAMP_PER_HEIGHT) < 0.01,
		"A rail bridge over dry land keeps its original height and ramp")
	t._check(Infrastructure.deck_range(span, 2400.0, false) == Vector2(960, 1040), "A deck with room for its ramp renders only over its own span")


static func _stream_road_ramps(t) -> void:
	var road := _road_geometry(1000.0, Vector2(440, 560))
	road.streams.append(PackedVector2Array([Vector2(500, -70), Vector2(500, 70)]))
	var view := Infrastructure.new()
	view.configure(null, road, [])
	var slope := _steepest(view, false, 0, 300.0, 700.0)
	t._check(slope < 18.0 and view.road_height(0, 560.0 + BridgeProfile.STREAM_ROAD_RAMP + 1.0) < 0.001,
		"A road ramp over a stream climbs at most 18 degrees (%.1f)" % slope)
	var near := _road_geometry(600.0, Vector2(440, 560))
	near.streams.append(PackedVector2Array([Vector2(500, -70), Vector2(500, 70)]))
	var near_view := Infrastructure.new()
	near_view.configure(null, near, [])
	t._check(is_equal_approx(near_view.road_height(0, 600.0), BridgeProfile.STREAM_ROAD_HEIGHT),
		"A road ending 40 units past its stream deck stays level to the end")
	# An older world level crossing in the road ramp keeps road level there.
	var old := _road_geometry(1000.0, Vector2(440, 560))
	old.streams.append(PackedVector2Array([Vector2(500, -70), Vector2(500, 70)]))
	var old_view := Infrastructure.new()
	old_view.configure(null, old, [_level_crossing(0, 660.0, PI * 0.5, Vector2(660, 0))])
	var old_slope := _steepest(old_view, false, 0, 500.0, 620.0)
	t._check(old_view.road_height(0, 626.0) < 0.005 and old_slope < 35.0 and is_equal_approx(old_view.road_height(0, 560.0), BridgeProfile.STREAM_ROAD_HEIGHT),
		"An old crossing in the road ramp stays level, the ramp below 35 degrees (%.1f)" % old_slope)
	# A road along the bank, 44 units from the stream axis: its beam reaches the water.
	var bank := _road_geometry(1000.0, Vector2(100, 900))
	bank.streams.append(PackedVector2Array([Vector2(0, 44), Vector2(1000, 44)]))
	var bank_view := Infrastructure.new()
	bank_view.configure(null, bank, [])
	var bank_span: Dictionary = bank_view.road_spans[0][0]
	t._check(bank_span.stream and StreamNetwork.deck_clears("road", bank_view.road_height(0, 500.0)),
		"A road deck along the bank takes the stream height and clears the folded rig (%.2f)" % bank_view.road_height(0, 500.0))
	# A side road joining the stream ramp eases down as gently as the deck itself.
	var tee := _road_geometry(1000.0, Vector2(440, 560))
	tee.streams.append(PackedVector2Array([Vector2(500, -70), Vector2(500, 70)]))
	tee.roads.append(PackedVector2Array([Vector2(600, 0), Vector2(600, 400)]))
	var tee_view := Infrastructure.new()
	tee_view.configure(null, tee, [])
	var side_supports: Array = tee_view.road_supports.get(1, [])
	var side_slope := _steepest(tee_view, false, 1, 0.0, 200.0)
	t._check(side_supports.size() == 1 and is_equal_approx(float(side_supports[0].ramp), BridgeProfile.STREAM_ROAD_RAMP) and side_slope < 18.0,
		"A junction on the stream road ramp eases the side road over the stream ramp (%.1f degrees)" % side_slope)
	# An old crossing touching the deck edge ends the deck: no level road beyond it.
	var edge := _road_geometry(600.0, Vector2(440, 560))
	edge.streams.append(PackedVector2Array([Vector2(500, -70), Vector2(500, 70)]))
	var edge_view := Infrastructure.new()
	edge_view.configure(null, edge, [_level_crossing(0, 590.0, PI * 0.5, Vector2(590, 0))])
	var beyond_edge := 0.0
	for at in range(561, 601, 3): beyond_edge = maxf(beyond_edge, edge_view.road_height(0, at))
	t._check(beyond_edge < 0.005 and is_equal_approx(edge_view.road_height(0, 560.0), BridgeProfile.STREAM_ROAD_HEIGHT),
		"A crossing at the deck edge near a road end leaves no raised step beyond it (%.3f)" % beyond_edge)


## The wheel sets used for the pose are measured on the models the game draws.
static func _wheelbases(t) -> void:
	t._world = await Support.fresh_world(t, t._world)
	var view := View3D.new()
	t._world.add_child(view)
	view.model_lod.configure(view)
	for kind in ["car", "wagon"]:
		var model: Node3D = view.model_lod.vehicle(kind, Color.WHITE)
		var part: MeshInstance3D = model.get_child(0)
		var mesh: Mesh = view.model_lod.mesh(kind, Color.WHITE, 0).mesh
		var measured := _painted_wheel_x(mesh, Color("43514e")) * part.scale.x / View3D.SCALE
		var used: float = Infrastructure.ROAD_AXLE_HALF.car if kind == "car" else Infrastructure.RAIL_AXLE_HALF.wagon
		t._check(absf(measured - used) < 0.75, "The %s pose uses the wheel spacing of its model (%.2f, model %.2f)" % [kind, used, measured])
		model.queue_free()
	var bus: Node3D = view.actors.road_vehicle(view, {"kind": "bus", "color": Color.WHITE}, 0)
	var bus_half := _cylinder_half_spacing(bus, 0.13) / View3D.SCALE
	t._check(absf(bus_half - Infrastructure.ROAD_AXLE_HALF.bus) < 0.75,
		"The bus pose uses the wheel spacing of its model (%.2f, model %.2f)" % [Infrastructure.ROAD_AXLE_HALF.bus, bus_half])
	var bus_top := _model_top(bus, Transform3D.IDENTITY)
	bus.queue_free()
	var look := State.VehiclePose.new()
	look.kind = "locomotive"
	var engine: Node3D = view._vehicle(look)
	var engine_half := _cylinder_half_spacing(engine, 0.28) / View3D.SCALE
	t._check(absf(engine_half - Infrastructure.RAIL_AXLE_HALF.locomotive) < 0.75,
		"The locomotive pose uses the wheel spacing of its model (%.2f, model %.2f)" % [Infrastructure.RAIL_AXLE_HALF.locomotive, engine_half])
	var engine_top := _model_top(engine, Transform3D.IDENTITY)
	engine.queue_free()
	t._check(BridgeProfile.RAIL_MINIMUM[BridgeProfile.Under.ROAD] - BridgeProfile.RAIL_BEAM > bus_top,
		"The lowest rail beam over a road stays above the bus roof (%.2f under %.2f)" % [BridgeProfile.RAIL_MINIMUM[BridgeProfile.Under.ROAD] - BridgeProfile.RAIL_BEAM, bus_top])
	t._check(BridgeProfile.RAIL_MINIMUM[BridgeProfile.Under.RAIL] - BridgeProfile.RAIL_BEAM > engine_top,
		"The lowest rail beam over a rail stays above the locomotive (%.2f under %.2f)" % [BridgeProfile.RAIL_MINIMUM[BridgeProfile.Under.RAIL] - BridgeProfile.RAIL_BEAM, engine_top])
	# The highest occupied boat on a lake: a seated figure (winter dress is
	# the tallest) hopping on the bobbing, rolling hull, or the tallest
	# seated animal. Lake decks also clear the raised mast with its pennant.
	var lift: float = float(RenderOptions.DEFAULT_WATER_LAYER_HEIGHTS[2]) + View3D.BOAT_BOB
	var roll_rise := absf(BoatModels.PASSENGER_SEATS[0].z) * sin(View3D.BOAT_ROLL)
	var person_top := 0.0
	for style in 18:
		for dress in [0, 1]:
			person_top = maxf(person_top, view.model_lod.mesh("person", Color.WHITE, 0, style, dress).mesh.get_aabb().end.y)
	var occupied := lift + roll_rise + BoatModels.PASSENGER_SEATS[0].y + person_top + Cargo.HOP_HEIGHT
	for kind in ["rabbit", "cat", "dog", "turtle", "deer"]:
		var animal_top: float = view.model_lod.mesh(kind, Color.WHITE, 0).mesh.get_aabb().end.y
		occupied = maxf(occupied, lift + roll_rise + BoatModels.BENCH_TOP + animal_top * Boat.SEAT_FIGURE_SCALE + Cargo.HOP_HEIGHT)
	var raised := lift + maxf(BoatModels.new().rig(0, 0).get_aabb().end.y, BoatModels.new().service_flag(0).get_aabb().end.y)
	var rail_under := BridgeProfile.RAIL_MINIMUM[BridgeProfile.Under.LAKE] - BridgeProfile.RAIL_BEAM
	var road_under := BridgeProfile.ROAD_LAKE_MINIMUM - BridgeProfile.DECK_BEAM.road
	t._check(rail_under > occupied + 0.015 and road_under > occupied + 0.015,
		"The lowest lake beams stay above the occupied boat (%.3f)" % occupied)
	t._check(rail_under > raised + 0.015 and road_under > raised + 0.015,
		"The lowest lake beams stay above the raised mast and pennant (%.3f)" % raised)
	view.queue_free()


## The highest point of a model in its own space, over every mesh part.
static func _model_top(node: Node, xf: Transform3D) -> float:
	var top := -INF
	if node is MeshInstance3D and node.mesh != null:
		var box: AABB = node.mesh.get_aabb()
		var corners := [box.position, box.end,
			box.position + Vector3(box.size.x, 0, 0), box.position + Vector3(0, box.size.y, 0),
			box.position + Vector3(0, 0, box.size.z), box.position + Vector3(box.size.x, box.size.y, 0),
			box.position + Vector3(box.size.x, 0, box.size.z), box.position + Vector3(0, box.size.y, box.size.z)]
		for corner in corners:
			top = maxf(top, (xf * corner).y)
	for child in node.get_children():
		top = maxf(top, _model_top(child, xf * child.transform))
	return top


## Distance from the middle to a wheel centre in a baked mesh, from the wheel paint.
static func _painted_wheel_x(mesh: Mesh, paint: Color) -> float:
	var arrays: Array = mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var front := -INF
	var low := INF
	var high := -INF
	for i in vertices.size():
		if absf(colors[i].r - paint.r) + absf(colors[i].g - paint.g) + absf(colors[i].b - paint.b) > 0.03: continue
		front = maxf(front, vertices[i].x)
		low = minf(low, vertices[i].y)
		high = maxf(high, vertices[i].y)
	return front - (high - low) * 0.5


## Half the distance between the outer wheel cylinders at height `axle_y`.
static func _cylinder_half_spacing(model: Node3D, axle_y: float) -> float:
	var low := INF
	var high := -INF
	for child in model.get_children():
		if not (child is MeshInstance3D and child.mesh is CylinderMesh): continue
		if absf(child.position.y - axle_y) > 0.01: continue
		low = minf(low, child.position.x)
		high = maxf(high, child.position.x)
	return (high - low) * 0.5


## A rigid wagon rests on both axles: each wheel set meets the rail on the ramp.
static func _axles_on_ramp(t) -> void:
	var view := _stream_rail(2400.0)
	view.view = View3D
	var worst := 0.0
	for kind in ["wagon", "locomotive"]:
		var axle: float = Infrastructure.RAIL_AXLE_HALF[kind]
		for at in range(1020, 1200, 4):
			var pose := State.VehiclePose.new()
			pose.kind = kind
			pose.track_id = 1001
			pose.track_offset = at
			pose.transform = view.sample(1001, at)
			var frame := view.pose_frame(pose)
			for side in [-1.0, 1.0]:
				var wheel: Vector3 = frame.origin + frame.basis.x * side * axle * View3D.SCALE
				worst = maxf(worst, absf(wheel.y - view.rail_height(1001, at + side * axle)))
	t._check(worst < 0.01, "Both axles of a wagon and a locomotive on the stream ramp touch the rail (worst gap %.3f)" % worst)
	# The same running against the direction of the track.
	var reverse_worst := 0.0
	var climbing := true
	for at in range(1060, 1180, 6):
		var pose := State.VehiclePose.new()
		pose.track_id = 1001
		pose.track_offset = at
		pose.transform = view.sample(1001, at).rotated_local(PI)
		var frame := view.pose_frame(pose)
		climbing = climbing and frame.basis.x.y > 0.0
		for side in [-1.0, 1.0]:
			var wheel: Vector3 = frame.origin + frame.basis.x * side * Infrastructure.RAIL_AXLE_HALF.wagon * View3D.SCALE
			reverse_worst = maxf(reverse_worst, absf(wheel.y - view.rail_height(1001, at - side * Infrastructure.RAIL_AXLE_HALF.wagon)))
	t._check(reverse_worst < 0.01 and climbing, "A wagon running backwards up the ramp keeps both axles on the rail (worst gap %.3f)" % reverse_worst)
	# At an open end both wheel sets stay on the line and the pitch follows them.
	var short_end := _stream_rail(1150.0)
	short_end.view = View3D
	var end_pose := State.VehiclePose.new()
	end_pose.track_id = 1001
	end_pose.track_offset = 1145.0
	end_pose.transform = short_end.sample(1001, 1145.0)
	var end_frame := short_end.pose_frame(end_pose)
	var tail: Vector3 = end_frame.origin - end_frame.basis.x * Infrastructure.RAIL_AXLE_HALF.wagon * View3D.SCALE
	t._check(absf(tail.y - short_end.rail_height(1001, 1145.0 - Infrastructure.RAIL_AXLE_HALF.wagon)) < 0.01,
		"A wagon at the end of a ramp keeps its rear axle on the rail")
	var road := _road_geometry(1000.0, Vector2(440, 560))
	road.streams.append(PackedVector2Array([Vector2(500, -70), Vector2(500, 70)]))
	var road_view := Infrastructure.new()
	road_view.configure(null, road, [])
	road_view.view = View3D
	var road_worst := 0.0
	for kind in ["car", "bus"]:
		var axle: float = Infrastructure.ROAD_AXLE_HALF[kind]
		for at in range(540, 700, 4):
			var pose := State.VehiclePose.new()
			pose.kind = kind
			pose.road = 0
			pose.road_offset = at
			pose.transform = road_view.road_curves[0].sample_baked_with_rotation(at)
			var frame := road_view.pose_frame(pose)
			for side in [-1.0, 1.0]:
				var wheel: Vector3 = frame.origin + frame.basis.x * side * axle * View3D.SCALE
				road_worst = maxf(road_worst, absf(wheel.y - road_view.road_height(0, at + side * axle)))
	t._check(road_worst < 0.01, "Car and bus wheels touch the stream road ramp (worst gap %.3f)" % road_worst)


static func _crossing_room(t) -> void:
	# A level crossing 700 units along a 1000-unit track leaves 120 units of
	# ramp after its deck, its 34-unit footprint and the 20-unit safety margin.
	var room := BridgeProfile.rail_available(1000.0, false, 500.0, 60.0,
		[{"track_id": 1, "offset": 700.0}], 1)
	t._check(absf(room - 120.0) < 0.1, "A level crossing shortens only the ramp on its side (%.1f)" % room)
	t._check(absf(BridgeProfile.rail_profile(BridgeProfile.Under.WALKWAY, room).height - 120.0 / BridgeProfile.RAMP_PER_HEIGHT) < 0.01,
		"The footpath deck eases down to fit the room before a level crossing")
	var road_room := BridgeProfile.road_available(1000.0, false, 500.0, 60.0, [{"offset": 700.0, "half": 34.0}])
	t._check(absf(road_room - 86.0) < 0.1, "A road bridge before a level crossing keeps its own safety margin (%.1f)" % road_room)
	t._check(is_equal_approx(BridgeProfile.road_profile(true, road_room).height, BridgeProfile.ROAD_LAKE_MINIMUM),
		"The lake road bridge stops at its safe minimum before a crossing")
	var both := BridgeProfile.rail_available(1000.0, false, 500.0, 60.0,
		[{"track_id": 1, "offset": 700.0}, {"track_id": 1, "offset": 300.0}], 1)
	t._check(absf(both - 120.0) < 0.1, "Both sides are measured; the tighter one sets the ramp")


static func _level_crossing_deck(t) -> void:
	# A level crossing 22 units from the deck edge leaves only 2 units of ramp
	# after its safety margin. The deck edge must keep its minimum, not halve it.
	var made := _geometry(1000.0)
	var geometry: State.Geometry = made.geometry
	var track: State.TrackData = made.track
	geometry.walkways.append(PackedVector2Array([Vector2(500, -120), Vector2(500, 120)]))
	_bridge(geometry, track.id, 500.0, 60.0)
	var crossing := _level_crossing(track.id, 582.0)
	var view := Infrastructure.new()
	view.configure(null, geometry, [crossing])
	var span: Dictionary = view.rail_spans[track.id][0]
	t._check(is_equal_approx(span.height, BridgeProfile.RAIL_MINIMUM[BridgeProfile.Under.WALKWAY]),
		"A close crossing lowers the deck to the footpath safety minimum (%.2f)" % span.height)
	t._check(view.rail_height(track.id, 560.0) > 0.87,
		"The deck edge keeps the minimum height beside the crossing (%.2f)" % view.rail_height(track.id, 560.0))
	t._check(view.rail_height(track.id, 561.0) < 0.55,
		"The crossing easing starts outside the deck edge (%.2f)" % view.rail_height(track.id, 561.0))
	# A crossing directly under the deck is ignored for the height profile.
	var covered := Infrastructure.new()
	covered.configure(null, geometry, [_level_crossing(track.id, 550.0)])
	t._check(is_equal_approx(covered.rail_height(track.id, 500.0), BridgeProfile.RAIL_MINIMUM[BridgeProfile.Under.WALKWAY]) and
		is_equal_approx(covered.rail_height(track.id, 560.0), BridgeProfile.RAIL_MINIMUM[BridgeProfile.Under.WALKWAY]),
		"A crossing overlapping the deck never cuts the deck height")
	# A road bridge keeps its full raised deck beside its own level crossing.
	var road := _road_geometry(1000.0, Vector2(440, 560))
	road.lakes.append(PackedVector2Array([Vector2(450, -30), Vector2(550, -30), Vector2(550, 30), Vector2(450, 30)]))
	var road_view := Infrastructure.new()
	road_view.configure(null, road, [_level_crossing(0, 690.0, PI * 0.5, Vector2(690, 0))])
	var road_span: Dictionary = road_view.road_spans[0][0]
	t._check(is_equal_approx(road_view.road_height(0, 500.0), road_span.height),
		"The raised road deck keeps its full height at the centre (%.2f)" % road_view.road_height(0, 500.0))
	t._check(is_equal_approx(road_view.road_height(0, 560.0), road_span.height),
		"The raised road deck keeps its full height at the deck edge (%.2f)" % road_view.road_height(0, 560.0))
	t._check(road_view.road_height(0, 660.0) < 0.05,
		"The road only reaches ground at the crossing footprint")
	var overlap := _road_geometry(1000.0, Vector2(440, 560))
	overlap.lakes.append(PackedVector2Array([Vector2(450, -30), Vector2(550, -30), Vector2(550, 30), Vector2(450, 30)]))
	var overlap_view := Infrastructure.new()
	overlap_view.configure(null, overlap, [_level_crossing(0, 550.0, PI * 0.5, Vector2(550, 0))])
	var overlap_span: Dictionary = overlap_view.road_spans[0][0]
	t._check(is_equal_approx(overlap_view.road_height(0, 500.0), overlap_span.height),
		"A crossing overlapping the road deck never cuts the raised deck")


static func _level_crossing_at_deck_edge(t) -> void:
	# The deck ends 50 units from water; the crossing is 60 units from water,
	# so its wide protective footprint overlaps the deck edge by 24 units.
	var road := _road_geometry(1000.0, Vector2(440, 560))
	road.lakes.append(PackedVector2Array([Vector2(450, -30), Vector2(550, -30), Vector2(550, 30), Vector2(450, 30)]))
	var view := Infrastructure.new()
	view.configure(null, road, [_level_crossing(0, 570.0, PI * 0.5, Vector2(570, 0))])
	var span: Dictionary = view.road_spans[0][0]
	t._check(is_equal_approx(view.road_height(0, 560.0), span.height),
		"The road deck keeps its height at the edge touching the crossing zone")
	t._check(view.road_height(0, 570.0) < 0.02,
		"The road reaches the common zero level at the crossing (%.2f)" % view.road_height(0, 570.0))
	t._check(view.road_height(0, 565.0) < 0.02,
		"The road stays at the crossing level in the last free sliver")
	# The rendered strip and the vehicle profile must hit the crossing exactly.
	var tight := _road_geometry(1000.0, Vector2(440, 560))
	tight.lakes.append(PackedVector2Array([Vector2(450, -30), Vector2(550, -30), Vector2(550, 30), Vector2(450, 30)]))
	var tight_view := Infrastructure.new()
	tight_view.configure(null, tight, [_level_crossing(0, 565.0, PI * 0.5, Vector2(565, 0))])
	var tight_span: Dictionary = tight_view.road_spans[0][0]
	var offsets := tight_view.road_offsets(0, 10.0)
	var has_edge := false
	var has_crossing := false
	for at in offsets:
		if absf(float(at) - 560.0) < 0.01: has_edge = true
		if absf(float(at) - 565.0) < 0.01: has_crossing = true
	t._check(has_edge and has_crossing, "The road strip samples the deck edge and the tight crossing exactly")
	t._check(is_equal_approx(tight_view.road_height(0, 560.0), tight_span.height) and
		tight_view.road_height(0, 565.0) < 0.02,
		"The break samples keep the deck height at 560 and zero at 565")
	t._check(tight_view._profiled(false, 0, 565.0) < 0.02 and
		is_equal_approx(tight_view._profiled(false, 0, 560.0), tight_span.height),
		"The cached vehicle profile is exact at the tight crossing")
	# The same offsets feed the real road strip mesh. 565 must be a zero-height
	# vertex, not the middle of a ten-unit interpolation.
	var strip_points := PackedVector2Array()
	var strip_heights := PackedFloat32Array()
	for at in offsets:
		strip_points.append(tight_view.road_curves[0].sample_baked(at))
		strip_heights.append(tight_view.road_height(0, at))
	var strip_surface := SurfaceTool.new()
	strip_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	View3D._road_strip(strip_surface, strip_points, 28 * View3D.SCALE, View3D.ROAD_ASPHALT_HEIGHT, strip_heights)
	var strip_vertices: PackedVector3Array = strip_surface.commit_to_arrays()[Mesh.ARRAY_VERTEX]
	var found_crossing := false
	for vertex in strip_vertices:
		if absf(vertex.x - 565.0 * View3D.SCALE) < 0.001 and absf(vertex.y - View3D.ROAD_ASPHALT_HEIGHT) < 0.0005:
			found_crossing = true
			break
	t._check(found_crossing, "The rendered road strip has a zero-height vertex at 565")


## The precomputed road table must reproduce the per-call computation
## exactly: toggling `_road_calc_ready` switches between the two paths over
## the same offsets, including past both road ends (closed-road wrap).
static func _calc_parity(t, view: Infrastructure) -> void:
	var length: float = view._road_lengths[0]
	t._check(view._road_calc_ready, "The road calculation table is ready after configure")
	var legacy: Array = []
	var at := -25.0
	view._road_calc_ready = false
	while at <= length + 25.0:
		legacy.append(view.road_height(0, at))
		at += 0.37
	view._road_calc_ready = true
	var max_diff := 0.0
	at = -25.0
	var compared := 0
	while at <= length + 25.0:
		max_diff = maxf(max_diff, absf(view.road_height(0, at) - float(legacy[compared])))
		compared += 1
		at += 0.37
	t._check(compared > 1000 and compared == legacy.size() and max_diff == 0.0,
		"Fast and legacy road heights match exactly (%d comparisons, max diff %s)" % [compared, str(max_diff)])


## Changing only the crossing set must miss the configure cache and rebuild
## the derived road heights in both directions: stale derived data would
## keep easing the road to the crossing level after the crossing is gone
## (or keep the ramp height after it appears).
static func _reconfigure_road_heights(t) -> void:
	var road := _road_geometry(1000.0, Vector2(440, 560))
	road.lakes.append(PackedVector2Array([Vector2(450, -30), Vector2(550, -30), Vector2(550, 30), Vector2(450, 30)]))
	var view := Infrastructure.new()
	var crossing := _level_crossing(0, 690.0, PI * 0.5, Vector2(690, 0))
	view.configure(null, road, [crossing])
	var misses: int = view.configure_cache_misses
	t._check(view.road_height(0, 500.0) > 0.5 and view.road_height(0, 660.0) < 0.05,
		"The crossing fixture reaches ground at its footprint (centre %.2f, at crossing %.2f)" % [view.road_height(0, 500.0), view.road_height(0, 660.0)])
	view.configure(null, road, [])
	t._check(view.configure_cache_misses == misses + 1 and view.road_height(0, 660.0) > 0.2,
		"Removing the crossing misses the cache and frees the ramp (%.2f)" % view.road_height(0, 660.0))
	misses = view.configure_cache_misses
	view.configure(null, road, [crossing])
	t._check(view.configure_cache_misses == misses + 1 and view.road_height(0, 660.0) < 0.05,
		"Restoring the crossing misses the cache and grounds the road again (%.2f)" % view.road_height(0, 660.0))
	# Parity over the covered crossing fixture (deck edge at 560, crossing
	# footprint near 690), then over a stream span and a closed loop road.
	_calc_parity(t, view)
	var stream := _road_geometry(1000.0, Vector2(440, 560))
	stream.streams.append(PackedVector2Array([Vector2(500, -70), Vector2(500, 70)]))
	var stream_view := Infrastructure.new()
	stream_view.configure(null, stream, [_level_crossing(0, 640.0, PI * 0.5, Vector2(640, 0))])
	_calc_parity(t, stream_view)
	var loop := State.Geometry.new()
	loop.roads.append(PackedVector2Array([Vector2(0, 0), Vector2(800, 0), Vector2(800, 400), Vector2(0, 400), Vector2(0, 0)]))
	loop.road_bridges.append({"road": 0, "interval": Vector2(300, 500)})
	loop.lakes.append(PackedVector2Array([Vector2(350, -30), Vector2(450, -30), Vector2(450, 30), Vector2(350, 30)]))
	var loop_view := Infrastructure.new()
	loop_view.configure(null, loop, [_level_crossing(0, 700.0, PI * 0.5, Vector2(700, 0))])
	t._check(loop_view._road_closed(0), "The loop road is closed")
	_calc_parity(t, loop_view)


static func _road_and_ground_rail(t) -> void:
	# A ground rail under one part of the deck and a low lake road bridge under
	# another part. The category alone used to pick the rail and lose the road.
	var geometry := State.Geometry.new()
	var main := _track(2100, 1000.0, Vector2(500, 0), Vector2(0, 0), Vector2(0, 1000))
	geometry.tracks.append(main)
	var ground := _track(2101, 1000.0, Vector2.ZERO, Vector2(0, 600), Vector2(1000, 600))
	geometry.tracks.append(ground)
	geometry.roads.append(PackedVector2Array([Vector2(0, 400), Vector2(1000, 400)]))
	geometry.lakes.append(PackedVector2Array([Vector2(450, 370), Vector2(550, 370), Vector2(550, 430), Vector2(450, 430)]))
	geometry.road_bridges.append({"road": 0, "interval": Vector2(440, 560)})
	_bridge(geometry, main.id, 500.0, 100.0)
	var view := Infrastructure.new()
	view.configure(null, geometry, [])
	var road_span: Dictionary = view.road_spans[0][0]
	var main_span: Dictionary = view.rail_spans[main.id][0]
	t._check(is_equal_approx(road_span.height, BridgeProfile.ROAD_LAKE_HEIGHT),
		"The lake road bridge under the deck is raised")
	t._check(main_span.height >= road_span.height + BridgeProfile.RAIL_MINIMUM[BridgeProfile.Under.ROAD] - 0.01 and
		main_span.height <= road_span.height + BridgeProfile.RAIL_TARGET[BridgeProfile.Under.ROAD] + 0.01,
		"The deck clears the raised road even with a ground rail below another part (%.2f)" % main_span.height)
	t._check(main_span.under == BridgeProfile.Under.ROAD,
		"The highest combined need is the raised road, not the ground rail")


static func _elevated_surfaces(t) -> void:
	# A rail bridge over a lake road bridge must clear the road deck plus the
	# 1.40 bus envelope, not the bare meadow height.
	var made := _geometry(1000.0)
	var geometry: State.Geometry = made.geometry
	var rail: State.TrackData = made.track
	rail.curve = Curve2D.new()
	rail.curve.add_point(Vector2(500, 0))
	rail.curve.add_point(Vector2(500, 1000))
	rail.id = 2001
	rail.transform = Transform2D.IDENTITY
	geometry.tracks.clear()
	geometry.tracks.append(rail)
	geometry.roads.append(PackedVector2Array([Vector2(0, 500), Vector2(1000, 500)]))
	geometry.lakes.append(PackedVector2Array([Vector2(450, 470), Vector2(550, 470), Vector2(550, 530), Vector2(450, 530)]))
	geometry.road_bridges.append({"road": 0, "interval": Vector2(440, 560)})
	_bridge(geometry, rail.id, 500.0, 60.0)
	var view := Infrastructure.new()
	view.configure(null, geometry, [])
	var road_span: Dictionary = view.road_spans[0][0]
	var rail_span: Dictionary = view.rail_spans[rail.id][0]
	t._check(is_equal_approx(road_span.height, BridgeProfile.ROAD_LAKE_HEIGHT),
		"The lake road bridge is raised before the rail deck is planned")
	t._check(rail_span.under == BridgeProfile.Under.ROAD and
		is_equal_approx(rail_span.height, road_span.height + BridgeProfile.RAIL_TARGET[BridgeProfile.Under.ROAD]),
		"The rail deck clears the raised road: %.2f + 1.40 = %.2f" % [road_span.height, rail_span.height])
	t._check(rail_span.height - road_span.height >= 1.25,
		"The rail deck keeps the bus minimum above the raised road")
	# Two crossing rail decks get one deterministic hierarchy instead of both
	# climbing forever; the higher one clears the lower one by a train.
	var crossing := _geometry(1000.0)
	var low: State.TrackData = crossing.track
	low.curve = Curve2D.new()
	low.curve.add_point(Vector2(500, 0))
	low.curve.add_point(Vector2(500, 1000))
	low.id = 2002
	crossing.geometry.tracks.clear()
	crossing.geometry.tracks.append(low)
	var high := _track(2003, 1000.0, Vector2.ZERO, Vector2(0, 500), Vector2(1000, 500))
	crossing.geometry.tracks.append(high)
	crossing.geometry.lakes.append(PackedVector2Array([Vector2(450, 470), Vector2(550, 470), Vector2(550, 530), Vector2(450, 530)]))
	_bridge(crossing.geometry, low.id, 500.0, 60.0)
	_bridge(crossing.geometry, high.id, 500.0, 60.0)
	var crossing_view := Infrastructure.new()
	crossing_view.configure(null, crossing.geometry, [])
	var low_span: Dictionary = crossing_view.rail_spans[low.id][0]
	var high_span: Dictionary = crossing_view.rail_spans[high.id][0]
	var top := maxf(low_span.height, high_span.height)
	var bottom := minf(low_span.height, high_span.height)
	t._check(top <= BridgeProfile.RAIL_TARGET[BridgeProfile.Under.RAIL] + BridgeProfile.RAIL_TARGET[BridgeProfile.Under.RAIL] + 0.01,
		"The crossing rail decks stay under their clear base cap (%.2f)" % top)
	t._check(top - bottom >= BridgeProfile.RAIL_MINIMUM[BridgeProfile.Under.RAIL] - 0.01,
		"One crossing rail deck clears the other by a train (%.2f above %.2f)" % [top, bottom])


static func _closed_road_seam(t) -> void:
	var geometry := State.Geometry.new()
	geometry.roads.append(PackedVector2Array([Vector2(0, 0), Vector2(300, 0), Vector2(300, 300), Vector2(0, 300), Vector2(0, 0)]))
	geometry.lakes.append(PackedVector2Array([Vector2(-30, -30), Vector2(30, -30), Vector2(30, 30), Vector2(-30, 30)]))
	geometry.road_bridges.append({"road": 0, "interval": Vector2(1100, 1300)})
	var view := Infrastructure.new()
	view.configure(null, geometry, [])
	var length: float = view.road_curves[0].get_baked_length()
	t._check(absf(length - 1200.0) < 1.0, "The closed road loop has its expected length")
	t._check(is_equal_approx(view.road_height(0, 0.0), BridgeProfile.ROAD_LAKE_HEIGHT) and
		is_equal_approx(view.road_height(0, 100.0), BridgeProfile.ROAD_LAKE_HEIGHT),
		"A bridge crossing the loop seam covers both sides of offset zero")
	t._check(view.road_height(0, 200.0) < 0.7,
		"The seam bridge eases down normally outside the deck")
	var spans: Array = view.road_spans[0]
	t._check(spans.size() == 1 and absf(float(spans[0].center) - 1200.0) < 1.0,
		"The seam interval keeps its cyclic centre")


static func _road_end_gap(t) -> void:
	# A T junction with a 0.05 gap is only visible from the second road's end.
	var geometry := State.Geometry.new()
	geometry.roads.append(PackedVector2Array([Vector2(0, 0), Vector2(100, 0)]))
	geometry.roads.append(PackedVector2Array([Vector2(50, 0.05), Vector2(50, 50)]))
	var view := Infrastructure.new()
	view.configure(null, geometry, [])
	t._check(view.road_junctions.has(0) and view.road_junctions.has(1),
		"A 0.05 T junction is found from either segment order")


static func _self_crossing_pier(t) -> void:
	var geometry := State.Geometry.new()
	var track := State.TrackData.new()
	track.id = 2004
	track.closed = true
	track.curve = Curve2D.new()
	for point in [Vector2(-200, 0), Vector2(0, 0), Vector2(200, 0), Vector2(200, 200), Vector2(0, 0), Vector2(-200, 200), Vector2(-200, 0)]:
		track.curve.add_point(point)
	geometry.tracks.append(track)
	var crossing_offset: float = track.curve.get_closest_offset(Vector2.ZERO)
	_bridge(geometry, track.id, crossing_offset, 60.0)
	var view := Infrastructure.new()
	view.configure(null, geometry, [])
	t._check(not view._pier_clear(Vector2.ZERO, track.id, crossing_offset),
		"A pier on a self-crossing keeps the other arm of the same track clear")
	t._check(view._pier_clear(Vector2(1000, 1000), track.id, crossing_offset),
		"A pier away from every path keeps its footing")
	# The same rule for a road loop crossing under its own bridge.
	var road_geometry := State.Geometry.new()
	var road_points := PackedVector2Array([Vector2(-200, 0), Vector2(0, 0), Vector2(200, 0), Vector2(200, 200), Vector2(0, 0), Vector2(-200, 200), Vector2(-200, 0)])
	road_geometry.roads.append(road_points)
	var road_curve := Curve2D.new()
	for point in road_points: road_curve.add_point(point)
	var road_offset: float = road_curve.get_closest_offset(Vector2.ZERO)
	road_geometry.road_bridges.append({"road": 0, "interval": Vector2(road_offset - 60.0, road_offset + 60.0)})
	var road_view := Infrastructure.new()
	road_view.configure(null, road_geometry, [])
	t._check(not road_view._pier_clear(Vector2.ZERO, -1, -1.0, 0, road_offset),
		"A road pier on a self-crossing keeps its other arm clear")
	t._check(road_view._pier_clear(Vector2(1000, 1000), -1, -1.0, 0, road_offset),
		"A road pier away from every path keeps its footing")
	# A long straight road is split into short indexed pieces, so only the piece
	# at the pier is ignored; the rest of the same chord stays checked.
	var long_road := State.Geometry.new()
	long_road.roads.append(PackedVector2Array([Vector2(0, 0), Vector2(1000, 0)]))
	var long_road_view := Infrastructure.new()
	long_road_view.configure(null, long_road, [])
	var road_chunks: Array = long_road_view._road_segments.filter(func(segment): return int(segment.road) == 0)
	t._check(road_chunks.size() >= 40 and road_chunks.all(func(segment): return float(segment.length) <= Infrastructure.ROAD_INDEX_STEP + 0.1),
		"A long road chord is indexed as short pieces (%d)" % road_chunks.size())
	t._check(long_road_view._pier_clear(Vector2(900, 0), -1, -1.0, 0, 900.0),
		"The far part of a long own road chord does not block its pier")


static func _budget_conservative(t) -> void:
	var surfaces := BridgeProfile.surfaces()
	surfaces["work"] = BridgeProfile.MAX_WORK
	BridgeProfile.add_path(surfaces, "roads", PackedVector2Array([Vector2(-20, -20), Vector2(20, 20)]))
	var points := PackedVector2Array([Vector2(0, 0), Vector2(10, 0)])
	t._check(BridgeProfile.rail_category(surfaces, points, 1, 5.0, 5.0, 100.0, false) == BridgeProfile.Under.RAIL,
		"An exhausted surface budget falls back to the conservative rail height")
	var made := _geometry(100000.0)
	_bridge(made.geometry, made.track.id, 50000.0, 40000.0)
	var view := Infrastructure.new()
	view.configure(null, made.geometry, [])
	var span: Dictionary = view.rail_spans[made.track.id][0]
	t._check(is_equal_approx(span.height, BridgeProfile.RAIL_TARGET[BridgeProfile.Under.RAIL]),
		"A deck too large for the cell budget keeps the conservative rail height (%.2f)" % span.height)
	# Even when the scan stops before the raised road, a known road bridge
	# elsewhere must be part of the conservative base.
	var fallback := _geometry(100000.0)
	_bridge(fallback.geometry, fallback.track.id, 50000.0, 40000.0)
	fallback.geometry.roads.append(PackedVector2Array([Vector2(0, 0), Vector2(1000, 0)]))
	fallback.geometry.lakes.append(PackedVector2Array([Vector2(450, -30), Vector2(550, -30), Vector2(550, 30), Vector2(450, 30)]))
	fallback.geometry.road_bridges.append({"road": 0, "interval": Vector2(440, 560)})
	var fallback_view := Infrastructure.new()
	fallback_view.configure(null, fallback.geometry, [])
	var fallback_span: Dictionary = fallback_view.rail_spans[fallback.track.id][0]
	t._check(fallback_span.height >= BridgeProfile.ROAD_LAKE_HEIGHT + BridgeProfile.RAIL_MINIMUM[BridgeProfile.Under.ROAD] - 0.01,
		"A truncated survey includes the known raised road base (%.2f)" % fallback_span.height)


static func _crossing_data(track_id: int, offset: float, rotation := 0.0, origin := Vector2.ZERO) -> State.FeatureData:
	var crossing := State.FeatureData.new()
	crossing.kind = "crossing"
	crossing.track_id = track_id
	crossing.offset = offset
	crossing.transform = Transform2D(rotation, origin)
	crossing.road_origin = Vector2.ZERO
	return crossing


static func _level_crossing(track_id: int, offset: float, rotation := 0.0, origin := Vector2.ZERO) -> State.FeatureData:
	return _crossing_data(track_id, offset, rotation, origin)


static func _pier_clear(t) -> void:
	var made := _geometry(2000.0)
	var geometry: State.Geometry = made.geometry
	var track: State.TrackData = made.track
	geometry.walkways.append(PackedVector2Array([Vector2(600, -120), Vector2(600, 120)]))
	geometry.roads.append(PackedVector2Array([Vector2(1400, -120), Vector2(1400, 120)]))
	var other := _track(1004, 200.0, Vector2(1800, 0), Vector2(0, -100), Vector2(0, 100))
	geometry.tracks.append(other)
	for center in [200.0, 600.0, 1400.0, 1800.0]:
		_bridge(geometry, track.id, center, 60.0)
	var infrastructure := Infrastructure.new()
	infrastructure.configure(null, geometry, [])
	t._check(infrastructure._pier_clear(Vector2(200, 0), track.id, 200.0), "A bridge pier may stand under its own clear deck")
	t._check(not infrastructure._pier_clear(Vector2(600, 0), track.id, 600.0), "A rail bridge pier avoids the footpath below")
	t._check(not infrastructure._pier_clear(Vector2(1400, 0), track.id, 1400.0), "A rail bridge pier avoids the road below")
	t._check(not infrastructure._pier_clear(Vector2(1800, 0), track.id, 1800.0), "A rail bridge pier avoids another rail below")
	t._check(infrastructure._pier_clear(Vector2(800, 0), track.id, 800.0), "A pier keeps its footing away from every crossing")


static func _lake_band(t) -> void:
	var surfaces := BridgeProfile.surfaces()
	BridgeProfile.add_path(surfaces, "lakes", PackedVector2Array([Vector2(-50, 10), Vector2(50, 10), Vector2(50, 40), Vector2(-50, 40)]))
	var deck := PackedVector2Array([Vector2(-50, 0), Vector2(50, 0)])
	t._check(BridgeProfile.in_lake(surfaces, deck, BridgeProfile.DECK_HALF),
		"A lake edge under the rail deck edge counts as under the bridge")
	t._check(BridgeProfile.in_lake(surfaces, deck, BridgeProfile.ROAD_HALF),
		"A lake edge under the road deck edge counts as under the road bridge")
	surfaces["work"] = 0
	t._check(not BridgeProfile.in_lake(surfaces, deck, 5.0),
		"A lake outside the narrow deck band stays clear")
	# A shore tip between two samples: points are far from it, the deck segment
	# is not. The whole segment must be tested.
	var tip_surfaces := BridgeProfile.surfaces()
	BridgeProfile.add_path(tip_surfaces, "lakes", PackedVector2Array([Vector2(450, 10), Vector2(550, 10), Vector2(550, 30), Vector2(450, 30)]))
	var sparse_deck := PackedVector2Array([Vector2(0, 0), Vector2(1000, 0)])
	tip_surfaces["work"] = 0
	t._check(BridgeProfile.in_lake(tip_surfaces, sparse_deck, BridgeProfile.ROAD_HALF),
		"A shore tip between two deck samples is found by the segment test")
	# Work before an AABB rejection still counts toward the budget.
	var far := BridgeProfile.surfaces()
	BridgeProfile.add_path(far, "roads", PackedVector2Array([Vector2(10000, 10000), Vector2(10100, 10000)]))
	far["work"] = 0
	BridgeProfile.path_under(far, "roads", PackedVector2Array([Vector2(0, 0), Vector2(10, 0)]), BridgeProfile.ROAD_REACH)
	t._check(int(far["work"]) > 0, "Work before a spatial rejection is counted in the budget")
	var far_lake := BridgeProfile.surfaces()
	BridgeProfile.add_path(far_lake, "lakes", PackedVector2Array([Vector2(10000, 10000), Vector2(10100, 10000), Vector2(10100, 10100)]))
	far_lake["work"] = 0
	BridgeProfile.in_lake(far_lake, PackedVector2Array([Vector2(0, 0), Vector2(10, 0)]), BridgeProfile.DECK_HALF)
	t._check(int(far_lake["work"]) > 0, "A rejected lake still spends budget")


static func _surface_budget(t) -> void:
	var surfaces := BridgeProfile.surfaces()
	var points := PackedVector2Array()
	for i in 2000:
		points.append(Vector2(i % 100, (i / 100) * 2.0))
	var span := PackedVector2Array([Vector2(0, 1), Vector2(100, 1)])
	BridgeProfile.add_path(surfaces, "roads", points)
	surfaces["work"] = 0
	BridgeProfile.path_under(surfaces, "roads", span, BridgeProfile.ROAD_REACH)
	t._check(int(surfaces["work"]) <= BridgeProfile.MAX_WORK + 1,
		"An extreme surface never scans past its budget (%d checks)" % int(surfaces["work"]))
	t._check(BridgeProfile.sample_span(func(offset: float) -> Vector2: return Vector2(offset, 0), 100000.0, false, 50000.0, 2000.0).size() <= BridgeProfile.MAX_SAMPLES + 1,
		"A kilometre-long deck is sampled within its budget")
	var long := _geometry(100000.0)
	_bridge(long.geometry, long.track.id, 50000.0, 100.0)
	var long_view := Infrastructure.new()
	long_view.configure(null, long.geometry, [])
	t._check(long_view._rail_segments.size() <= ceili(100000.0 / Infrastructure.RAIL_INDEX_STEP) + 1,
		"An extremely long saved track is indexed in bounded steps (%d segments)" % long_view._rail_segments.size())
	t._check(long_view.rail_spans[long.track.id][0].under == BridgeProfile.Under.MEADOW,
		"The extreme track still gets a plain meadow bridge")
	# One dense zigzag road must stop at the contact budget, not build a
	# quadratic candidate set for every segment.
	var dense := State.Geometry.new()
	var dense_points := PackedVector2Array()
	for i in 4096:
		dense_points.append(Vector2(500 + float(i % 2), 500 + float(i % 3)))
	dense.roads.append(dense_points)
	var dense_view := Infrastructure.new()
	dense_view.configure(null, dense, [])
	t._check(dense_view.road_contact_checks <= Infrastructure.MAX_CONNECT_CHECKS + 1 and
		dense_view.road_contact_checks >= Infrastructure.MAX_CONNECT_CHECKS - 1,
		"A dense single road stops at the bounded contact budget (%d checks)" % dense_view.road_contact_checks)


static func _walkway_board_ramp(t) -> void:
	t._world = await Support.fresh_world(t, t._world)
	var world = t._world
	var curve := Curve2D.new()
	curve.add_point(Vector2(0, 360))
	curve.add_point(Vector2(800, 360))
	var track := Main.Track.new()
	track.use_curve(curve, false)
	world._track_layer.add_child(track)
	world._tracks.append(track)
	var bridge := Main.RailFeature.new()
	bridge.world = world
	bridge.kind = "bridge"
	bridge.attached_track = track
	bridge.dock_offset = 400.0
	bridge.half_length = 60.0
	world.add_child(bridge)
	world._features.append(bridge)
	var limits := CrossingRules.bridge_limits(world, [])
	t._check(limits.size() == 1 and absf(float(limits[0].ramp) - 0.55 * BridgeProfile.RAMP_PER_HEIGHT) < 0.5,
		"A low bridge reports its real short ramp to the walkway crossings (%.1f)" % (float(limits[0].ramp) if limits.size() == 1 else -1.0))
	var far_ok: bool = CrossingRules._rail_crossing_ok(world, track, 580.0, Vector2(580, 360), [], [], limits)
	var near_blocked: bool = CrossingRules._rail_crossing_ok(world, track, 500.0, Vector2(500, 360), [], [], limits)
	t._check(far_ok, "A board crossing 180 units from a low bridge is no longer rejected by the old fixed ramp")
	t._check(not near_blocked, "A board crossing on the real short ramp is still rejected")
	world._toolbar.activate(Action.VIEW_MAP)


## A real 3D row of bridges over a stream, a footpath, a lake with a sailboat,
## a road, another rail and a short open track. Renders all four seasons.
static func run(t, renders := "") -> void:
	await run_quick(t)
	if renders.is_empty(): return
	t._world = await Support.fresh_world(t, t._world)
	var world = t._world
	t.root.canvas_cull_mask = ViewMode.ALL_LAYERS
	world._set_season("summer")
	var sites := [
		{"x": 140.0, "half": 70.0, "kind": "stream"},
		{"x": 380.0, "half": 70.0, "kind": "walkway"},
		{"x": 620.0, "half": 100.0, "kind": "lake"},
		{"x": 860.0, "half": 70.0, "kind": "road"},
		{"x": 1100.0, "half": 70.0, "kind": "rail"},
		{"x": 1260.0, "half": 60.0, "kind": "short"},
	]
	for site in sites:
		var top := 220.0 if site.kind == "short" else 100.0
		var bottom := 500.0 if site.kind == "short" else 620.0
		var track := _add_track(world, [Vector2(site.x, top), Vector2(site.x, bottom)])
		var bridge := Main.RailFeature.new()
		bridge.world = world
		bridge.kind = "bridge"
		bridge.attached_track = track
		bridge.dock_offset = 360.0 - top
		bridge.half_length = site.half
		# The render world supplies its own stream and lake; a manual bridge
		# would otherwise paint a second legacy water ribbon under every deck.
		bridge.creates_water = false
		bridge.draw_legacy_water = false
		bridge.transform = track.global_transform * track.curve.sample_baked_with_rotation(bridge.dock_offset)
		world.add_child(bridge)
		world._features.append(bridge)
	_add_track(world, [Vector2(1020, 360), Vector2(1180, 360)])
	world._refresh_station_stops()
	world._streams.paths = [PackedVector2Array([Vector2(60, 360), Vector2(220, 360)])]
	world._streams.lakes.append(PackedVector2Array([Vector2(520, 290), Vector2(720, 290), Vector2(720, 430), Vector2(520, 430)]))
	world._streams.refresh()
	world._walkways.replace([
		PackedVector2Array([Vector2(330, 360), Vector2(430, 360)]),
		PackedVector2Array([Vector2(1220, 360), Vector2(1300, 360)]),
	])
	world._roads.replace([
		PackedVector2Array([Vector2(760, 360), Vector2(960, 360)]),
		# A second road crosses the lake beside the rail deck: its own bridge
		# shows the raised road deck, full ramps to both banks and the piers.
		PackedVector2Array([Vector2(670, 80), Vector2(670, 640)]),
	])
	world._traffic.adopt_network()
	world._set_view_anchor(Vector2(700, 400), Vector2(640, 360), 1.0)
	world._place_boat(Vector2(565, 360))
	t._check(world._boats.size() == 1, "The lake render carries one sailboat")
	for boat in world._boats:
		boat.set_process(false)
		boat.rotation = 0.0
	for season in ["spring", "summer", "autumn", "winter"]:
		world._set_season(season)
		world._set_view_anchor(Vector2(700, 380), Vector2(640, 360), 1.0)
		await t.process_frame
		await RenderingServer.frame_post_draw
		t.root.get_texture().get_image().save_png(renders.path_join("bridge-heights-2d-%s.png" % season))
	world._set_season("summer")
	await t.process_frame
	world._toolbar.activate(Action.VIEW_3D)
	await t._settle()
	var mode = world.view_mode
	var view = mode.view
	mode.set_mode(1)
	t._check(_bridge_heights(view) >= 6, "The render world carries every bridge height category")
	t._check(view.infrastructure.road_pier_count >= 1,
		"The raised lake road bridge carries at least one pier (%d)" % view.infrastructure.road_pier_count)
	await _render_overview(t, mode, renders, "summer")
	for season in ["spring", "autumn", "winter"]:
		world._set_season(season)
		world.world_state.notify_edited()
		await view.ensure_built(world.world_state, true)
		await t._settle()
		await _render_overview(t, mode, renders, season)
	world._set_season("summer")
	world.world_state.notify_edited()
	await view.ensure_built(world.world_state, true)
	await t._settle()
	for site in sites:
		var focus := Vector2(site.x, 360)
		var yaw := 0.3
		var distance := 5.0
		if site.kind == "lake":
			# From the west: the sailboat stands in front of the rail deck, so
			# the mast clearance is visible rather than hidden by the planks.
			focus = Vector2(610, 368)
			yaw = -1.15
			distance = 4.5
		mode._focus = mode.View.point(focus)
		mode._distance = distance
		mode._yaw = yaw
		mode._update_camera(0)
		await t.process_frame
		await RenderingServer.frame_post_draw
		var name := "bridge-%s-3d-summer.png" % site.kind
		t.root.get_texture().get_image().save_png(renders.path_join(name))
	# The road's own raised deck over the lake, beside the rail bridge.
	mode._focus = mode.View.point(Vector2(670, 360))
	mode._distance = 4.5
	mode._yaw = 1.3
	mode._update_camera(0)
	await t.process_frame
	await RenderingServer.frame_post_draw
	t.root.get_texture().get_image().save_png(renders.path_join("bridge-road-lake-3d-summer.png"))
	# Low and close: the road piers and the clear channel under the deck.
	mode._focus = mode.View.point(Vector2(670, 398), 0.5)
	mode._distance = 4.0
	mode._yaw = 1.55
	mode._update_camera(0)
	await t.process_frame
	await RenderingServer.frame_post_draw
	t.root.get_texture().get_image().save_png(renders.path_join("bridge-road-lake-piers-3d-summer.png"))
	world._toolbar.activate(Action.VIEW_MAP)
	t._check(not world.in_3d(), "Bridge renders return to the 2D map")
	await _render_closed_road_seam(t, renders)


## A closed road loop crossing a lake at its seam: the deck and its banks must
## be visibly continuous on both sides of offset zero.
static func _render_closed_road_seam(t, renders: String) -> void:
	t._world = await Support.fresh_world(t, t._world)
	var world = t._world
	world._streams.lakes.append(PackedVector2Array([Vector2(250, 150), Vector2(350, 150), Vector2(350, 250), Vector2(250, 250)]))
	world._streams.refresh()
	world._roads.replace([PackedVector2Array([Vector2(300, 200), Vector2(900, 200), Vector2(900, 500), Vector2(300, 500), Vector2(300, 200)])])
	t._check(world._roads.bridges.size() >= 1, "The closed road fixture builds a bridge")
	if world._roads.bridges.is_empty(): return
	var interval: Vector2 = world._roads.bridges[0].interval
	var length: float = world._roads.network.curves[0].get_baked_length()
	t._check(interval.x < 0.0 or interval.y > length, "The closed road bridge crosses the loop seam")
	world._set_view_anchor(Vector2(300, 200), Vector2(300, 200), 1.0)
	world._toolbar.activate(Action.VIEW_3D)
	await t._settle()
	var mode = world.view_mode
	mode.set_mode(1)
	mode._focus = mode.View.point(Vector2(300, 200))
	mode._distance = 12.0
	mode._yaw = 0.7
	mode._update_camera(0)
	await t.process_frame
	await RenderingServer.frame_post_draw
	t.root.get_texture().get_image().save_png(renders.path_join("bridge-closed-road-seam-3d-summer.png"))
	world._toolbar.activate(Action.VIEW_MAP)


static func _render_overview(t, mode, renders: String, season: String) -> void:
	mode._focus = mode.View.point(Vector2(720, 370))
	mode._distance = 18.0
	mode._yaw = 0.0
	mode._update_camera(0)
	await t.process_frame
	await RenderingServer.frame_post_draw
	t.root.get_texture().get_image().save_png(renders.path_join("bridge-heights-3d-%s.png" % season))


static func _bridge_heights(view) -> int:
	var heights := {}
	for id in view.infrastructure.rail_spans:
		for span in view.infrastructure.rail_spans[id]: heights[snappedf(float(span.height), 0.01)] = true
	return heights.size()


static func _add_track(world, points: Array) -> Node2D:
	var curve := Curve2D.new()
	for point in points: curve.add_point(point)
	var track := Main.Track.new()
	track.use_curve(curve, false)
	world._track_layer.add_child(track)
	world._tracks.append(track)
	return track


static func _transitive_support(t) -> void:
	t._world = await Support.fresh_world(t, t._world)
	var world = t._world
	var a := _add_track(world, [Vector2(0, 360), Vector2(500, 360)])
	var b := _add_track(world, [Vector2(500, 360), Vector2(500, 800)])
	var c := _add_track(world, [Vector2(500, 800), Vector2(800, 800)])
	var a_bridge := Main.RailFeature.new()
	a_bridge.world = world
	a_bridge.kind = "bridge"
	a_bridge.attached_track = a
	a_bridge.dock_offset = 400.0
	a_bridge.half_length = 60.0
	world.add_child(a_bridge)
	world._features.append(a_bridge)
	var b_bridge := Main.RailFeature.new()
	b_bridge.world = world
	b_bridge.kind = "bridge"
	b_bridge.attached_track = b
	b_bridge.dock_offset = 400.0
	b_bridge.half_length = 60.0
	world.add_child(b_bridge)
	world._features.append(b_bridge)
	var limits := CrossingRules.bridge_limits(world, [])
	var b_support := limits.any(func(limit): return limit.track == b and float(limit.half) == 0.0 and float(limit.ramp) >= BridgeProfile.RAIL_RAMP - 0.1)
	var c_support := limits.any(func(limit): return limit.track == c and float(limit.half) == 0.0 and float(limit.ramp) >= BridgeProfile.RAIL_RAMP - 0.1)
	t._check(b_support, "A bridge near a joined track transfers a support to that track")
	t._check(c_support, "The support transfers transitively to the next joined track")
	var near: Vector2 = c.to_global(c.curve.sample_baked(20))
	t._check(not CrossingRules._rail_crossing_ok(world, c, 20.0, near, [], [], limits),
		"A board crossing near the transitively supported end is rejected")
	world._toolbar.activate(Action.VIEW_MAP)


static func _support_without_bridge(t) -> void:
	t._world = await Support.fresh_world(t, t._world)
	var world = t._world
	var a := _add_track(world, [Vector2(0, 360), Vector2(500, 360)])
	var b := _add_track(world, [Vector2(500, 360), Vector2(500, 800)])
	var c := _add_track(world, [Vector2(500, 360), Vector2(1000, 360)])
	var a_bridge := Main.RailFeature.new()
	a_bridge.world = world
	a_bridge.kind = "bridge"
	a_bridge.attached_track = a
	a_bridge.dock_offset = 400.0
	a_bridge.half_length = 60.0
	world.add_child(a_bridge)
	world._features.append(a_bridge)
	var c_bridge := Main.RailFeature.new()
	c_bridge.world = world
	c_bridge.kind = "bridge"
	c_bridge.attached_track = c
	c_bridge.dock_offset = 0.0
	c_bridge.half_length = 60.0
	world.add_child(c_bridge)
	world._features.append(c_bridge)
	var limits := CrossingRules.bridge_limits(world, [])
	var c_limit: Dictionary = {}
	for limit in limits:
		if limit.track == c and float(limit.half) > 1.0: c_limit = limit
	t._check(not c_limit.is_empty() and float(c_limit.height) > BridgeProfile.RAIL_TARGET[BridgeProfile.Under.RAIL],
		"A bridge over a support-only track clears its transferred height (%.2f)" % float(c_limit.get("height", -1.0)))
	world._toolbar.activate(Action.VIEW_MAP)


static func _zebra_ramp(t) -> void:
	t._world = await Support.fresh_world(t, t._world)
	var world = t._world
	world._streams.lakes.append(PackedVector2Array([Vector2(450, 330), Vector2(550, 330), Vector2(550, 390), Vector2(450, 390)]))
	world._streams.refresh()
	world._roads.replace([PackedVector2Array([Vector2(0, 360), Vector2(1000, 360)])])
	t._check(world._roads.bridges.size() == 1, "The lake road fixture builds one road bridge")
	if world._roads.bridges.is_empty(): return
	var ramps := CrossingRules._road_bridge_profiles(world, [])
	var bridge: Dictionary = ramps[0][0]
	var length: float = world._roads.network.curves[0].get_baked_length()
	var near := float(bridge.center) + float(bridge.half) + 90.0
	var far := float(bridge.center) + float(bridge.half) + float(bridge.ramp) + 10.0
	if near >= length: near = float(bridge.center) - float(bridge.half) - 90.0
	if far >= length: far = float(bridge.center) - float(bridge.half) - float(bridge.ramp) - 10.0
	var near_at: Vector2 = world._roads.network.curves[0].sample_baked(near)
	var far_at: Vector2 = world._roads.network.curves[0].sample_baked(far)
	t._check(not CrossingRules._zebra_ok(world, 0, near, near_at, [], ramps),
		"A zebra 90 units from a lake bridge edge is rejected on its real ramp")
	t._check(CrossingRules._zebra_ok(world, 0, far, far_at, [], ramps),
		"A zebra beyond the real lake bridge ramp is allowed")
	# The 2D bridge limits read the same raised road base as the 3D deck.
	var track := Main.Track.new()
	var curve := Curve2D.new()
	curve.add_point(Vector2(500, 0))
	curve.add_point(Vector2(500, 1000))
	track.use_curve(curve, false)
	world._track_layer.add_child(track)
	world._tracks.append(track)
	var bridge_feature := Main.RailFeature.new()
	bridge_feature.world = world
	bridge_feature.kind = "bridge"
	bridge_feature.attached_track = track
	bridge_feature.dock_offset = 360.0
	bridge_feature.half_length = 60.0
	world.add_child(bridge_feature)
	world._features.append(bridge_feature)
	var limits := CrossingRules.bridge_limits(world, [])
	var raised_limit: Dictionary = {}
	for limit in limits:
		if limit.track == track: raised_limit = limit
	var clear_low: float = float(bridge.height) + BridgeProfile.RAIL_MINIMUM[BridgeProfile.Under.ROAD]
	var clear_high: float = float(bridge.height) + BridgeProfile.RAIL_TARGET[BridgeProfile.Under.ROAD]
	t._check(not raised_limit.is_empty() and float(raised_limit.height) >= clear_low - 0.01 and
		float(raised_limit.height) <= clear_high + 0.01,
		"The 2D bridge ramp clears the raised lake road (%.2f in %.2f..%.2f)" % [float(raised_limit.get("height", -1.0)), clear_low, clear_high])
	t._check(absf(float(raised_limit.get("ramp", 0.0)) - float(raised_limit.get("height", 0.0)) * BridgeProfile.RAMP_PER_HEIGHT) < 0.5,
		"The 2D board-crossing limit uses the same proportional ramp")
	# An oblique level crossing has a wider footprint in the 3D road profile;
	# a zebra that the old fixed 74 would allow must stay off it.
	t._world = await Support.fresh_world(t, t._world)
	world = t._world
	world._roads.replace([PackedVector2Array([Vector2(0, 360), Vector2(1000, 360)])])
	var crossing_track := Main.Track.new()
	var crossing_curve := Curve2D.new()
	crossing_curve.add_point(Vector2(400, 260))
	crossing_curve.add_point(Vector2(700, 460))
	crossing_track.use_curve(crossing_curve, false)
	world._track_layer.add_child(crossing_track)
	world._tracks.append(crossing_track)
	world._roads.refresh()
	t._check(world._roads.crossings.size() == 1, "The oblique fixture builds one level crossing")
	if not world._roads.crossings.is_empty():
		var crossing = world._roads.crossings[0]
		var port_offset := 0.0
		for port in crossing.get("roads", []):
			if int(port.road) == 0: port_offset = float(port.offset)
		var oblique_ramps := CrossingRules._road_bridge_profiles(world, [])
		var near_offset := port_offset + 80.0
		var far_offset := port_offset + 140.0
		var oblique_near_at: Vector2 = world._roads.network.curves[0].sample_baked(near_offset)
		var oblique_far_at: Vector2 = world._roads.network.curves[0].sample_baked(far_offset)
		t._check(not CrossingRules._zebra_ok(world, 0, near_offset, oblique_near_at, [], oblique_ramps),
			"A zebra 80 units from an oblique level crossing is rejected")
		t._check(CrossingRules._zebra_ok(world, 0, far_offset, oblique_far_at, [], oblique_ramps),
			"A zebra beyond the oblique crossing footprint is allowed")
	world._toolbar.activate(Action.VIEW_MAP)


static func _expect_span(t, span: Dictionary, under: int, name: String, description: String) -> void:
	var target: float = BridgeProfile.RAIL_TARGET[under]
	var minimum: float = BridgeProfile.RAIL_MINIMUM[under]
	t._check(span.under == under and is_equal_approx(span.height, target),
		"A rail bridge over %s takes the target height %.2f" % [description, target])
	t._check(span.height >= minimum and absf(span.ramp - target * BridgeProfile.RAMP_PER_HEIGHT) < 0.5,
		"The %s bridge keeps the gentle proportional ramp" % name)


static func _geometry(length: float) -> Dictionary:
	var geometry := State.Geometry.new()
	var track := _track(1001, length)
	geometry.tracks.append(track)
	return {"geometry": geometry, "track": track}


static func _track(id: int, length: float, origin := Vector2.ZERO, from := Vector2.ZERO, to := Vector2.ZERO) -> State.TrackData:
	var track := State.TrackData.new()
	track.id = id
	var curve := Curve2D.new()
	if from == to:
		curve.add_point(Vector2.ZERO)
		curve.add_point(Vector2(length, 0))
	else:
		curve.add_point(from)
		curve.add_point(to)
	track.curve = curve
	track.transform = Transform2D(0.0, origin)
	return track


static func _bridge(geometry: State.Geometry, track_id: int, center: float, half: float) -> void:
	var feature := State.FeatureData.new()
	feature.kind = "bridge"
	feature.track_id = track_id
	feature.offset = center
	feature.half_length = half
	geometry.features.append(feature)


static func _road_geometry(length: float, interval: Vector2) -> State.Geometry:
	var geometry := State.Geometry.new()
	geometry.roads.append(PackedVector2Array([Vector2(0, 0), Vector2(length, 0)]))
	geometry.road_bridges.append({"road": 0, "interval": interval})
	return geometry
