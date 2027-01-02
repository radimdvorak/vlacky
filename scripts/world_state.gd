extends RefCounted
## Shared simulation state and presentation-neutral reads. No renderer or JSON IO.
const Track := preload("res://scripts/track.gd")
const DriveTracks := preload("res://scripts/drive_tracks.gd")
const DrivePiles := preload("res://scripts/drive_piles.gd")
const Probe := preload("res://scripts/cpu_probe.gd")
const Train := preload("res://scripts/train.gd")
const Station := preload("res://scripts/station.gd")
const Cargo := preload("res://scripts/cargo.gd")
const Boat := preload("res://scripts/boat.gd")
const WalkwayCrossings := preload("res://scripts/walkway_crossings.gd")
const Christmas := preload("res://scripts/christmas.gd")
const PersonLookAssign := preload("res://scripts/person_look_assign.gd")

const _ANIMAL_KIND_SET := {
	"rabbit": true,
	"cat": true,
	"dog": true,
	"turtle": true,
	"deer": true,
}
const _PARENT_PLAIN := 0
const _PARENT_STATION := 1
const _PARENT_BOAT := 2
const _PARENT_TRAIN_CAR := 3
const _PARENT_SEAT := 4
const _PARENT_RAISED := 5
const _PARENT_PIER := 6
const _PARENT_WAREHOUSE := 7
const _PARENT_FEATURE_OTHER := 8
var _payload_parent_cats: Dictionary = {}
var _payload_parent_cats_gen := -1
var _road_car_ids_buf: Dictionary = {}

signal edited(revision: int)
var revision := 0
## Incremented when the whole world is replaced (reset/generate). Views use it to
## drop per-world model caches; never saved.
var generation := 0
# Existing simulation entities still use Node2D internally. Only simulation and
# persistence adapters access these collections; views use detached data below.
var tracks: Array[Track] = []
var trains: Array[Train] = []
var stations: Array[Station] = []
var cargo: Array[Cargo] = []
var features: Array[Node2D] = []
var switches: Array[Node2D] = []
var road_cars: Array[Node2D] = []
var boats: Array[Node2D] = []
var loose_wagons: Array[Node2D] = []
var rail_bridges: Array[Node2D] = []  # Derived, never serialized.
var road_bridges: Array = []
## Level crossing nodes (rail `Feature`, kind "crossing") that the roads add
## where a road meets a track without a hand-placed crossing. Derived, never
## serialized. The road side of each crossing is in `Roads.rail_crossings`; the
## footpath zebras and board decks are `walkway_road_crossings` and
## `walkway_rail_crossings` below.
var road_crossings: Array[Node2D] = []
var road_paths: Array = []
var road_forest: Array = []  # Rough forest strokes laid over roads, as drawn (saved).
var road_forest_active: Array = []  # The same without bridge decks and asphalt junctions (derived).
## Junction priority signs (saved, see road_signs.gd) and where each sign stands (derived).
var road_signs: Array = []
var road_sign_marks: Array = []
## Automatic traffic lights at junctions (saved records, see traffic_lights.gd),
## where each signal post stands (derived static layout, copied into
## Geometry.traffic_light_marks) and the live aspects per junction node
## (derived, never saved and never in the 3D rebuild signature).
var traffic_lights: Array = []
var traffic_light_marks: Array = []
var traffic_light_aspects: Dictionary = {}
## Bumped only when the live traffic light aspects actually change.
var traffic_light_revision := 0
## Railway signals ('Návěstidlo', see rail_signals.gd): saved records
## (track centre + valid heading, like the traffic lights above),
## where each signal stands (derived marks in Geometry), and the live
## aspects per signal uid with the simulation clock that animates
## their arms (derived, never saved and never in the 3D signature).
var train_signals: Array = []
var rail_signal_marks: Array = []
var rail_signal_aspects: Dictionary = {}
var rail_signal_revision := 0
var rail_signal_clock := 0.0
## Live crate wishes at houses, garden, and playground (derived ephemeral
## state, never saved and never in the 3D rebuild signature).
var crate_wishes: Array[Dictionary] = []
var crate_wish_revision := 0
## The glowing bay in front of a bus or truck in Free Drive, or null. Written by
## FreeDrive on a change only; never saved and never in the 3D rebuild signature.
var service_bay: ServiceBay
var service_bay_revision := 0
## A lift in Free Drive (see lift_wishes.gd): the circle on the road to stop in, the way to
## the goal for the arrow, and who rides along. Live, outside the 3D rebuild signature.
var lift_circle: LiftCircle
var lift_circle_revision := 0
var lift_way: LiftWay
var lift_passenger: LiftPassenger
## What the driven vehicle leaves on the ground (drive_tracks.gd), owned by Main.
## Live like the bay: never saved and never in the 3D rebuild signature.
var drive_tracks: DriveTracks
## The piles it runs through (drive_piles.gd), just as live.
var drive_piles: DrivePiles
var stream_paths: Array = []
var walkway_paths: Array = []  # Footpaths drawn by the child (saved).
## Derived from the footpaths and never serialized: zebra strips, board crossings
## and wooden footbridges. Rebuilt after every edit of paths, roads, rails or water.
var walkway_road_crossings: Array = []
var walkway_rail_crossings: Array = []
var walkway_footbridges: Array = []
var lakes: Array = []
## Passing pools (tůňky) on the streams: centre points, kept only while they fit a stream.
var pools: Array = []
var landscape_cells: Dictionary = {}
var generated_ground := false
var paused := false
var season := "summer"
## Automatic season cycling: off by default, one season every ten minutes.
## `season_auto_remaining` is saved with the world but kept out of undo
## snapshots, so undoing a build never hands back elapsed cycle time.
var season_auto := false
var season_auto_minutes := 10
var season_auto_remaining := 600.0
var weather := "clear"
## Canonical light phase of the world: "morning", "day", "evening" or
## "night" (Astronomical Sky II-C). In automatic mode (`day_auto`) Main
## derives the phase continuously from the Sun; the saved choice fields
## are `day_phase`, `day_auto` and `day_auto_minutes`, while the game-day
## clock position `day_progress` is saved by WorldStore only (like
## `season_auto_remaining`, never in an undo snapshot).
const DAY_PHASES := ["morning", "day", "evening", "night"]
const DAY_AUTO_INTERVALS := [10, 20, 40, 60]
const DAY_AUTO_DEFAULT_MINUTES := 20
var day_phase := "day"
var day_auto := false
var day_auto_minutes := DAY_AUTO_DEFAULT_MINUTES
## Game-day clock position in [0, 1): 0 is solar midnight. Saved with the
## world only; undo snapshots never carry it (see EntityState).
var day_progress := 0.0:
	set(value):
		day_progress = fposmod(value, 1.0) if is_finite(value) else 0.0
## Live lamp/window state (never saved): true in Evening and Night, and in
## Morning while the Sun is near or below the horizon (in manual Morning
## the lamps always burn). Main refreshes it from DayLight on every
## sample; `set_day_phase` alone applies the manual-phase default.
var lights_on := false
## Latest DayLight sample (continuous light parameters for the views,
## never saved): filled by Main, empty in bare WorldState tests, where
## views keep their legacy phase keyframes.
var day_light_sample: Dictionary = {}
## Integer revision of `day_light_sample`, bumped by Main only when the
## sample actually changes (DayLight.sample_changed quantization). Lets
## WorldView skip its per-frame environment sync with a bare integer
## compare and zero allocations. Live only, never saved.
var day_light_revision := 0
## Live 0..1 derivations of the phase, maintained by Main on every phase
## change (never saved): twilight 0 day / 0.5 evening / 1 night; star
## visibility 0 / 0.28 (first evening stars) / 1 (full night).
var twilight_factor := 0.0
var star_visibility := 0.0
## Backwards-compatible view of the light state: true while lamps and
## windows burn, so every existing lamp/window/light check keeps working
## in Morning, Evening and Night without new dynamic lights. Setting true
## from "day" enters "evening" (from "night"/"morning" it stays in that
## phase); setting false enters "day".
var evening: bool:
	get: return lights_on
	set(value):
		if value:
			if day_phase == "day": set_day_phase("evening")
			else: lights_on = true
		else:
			set_day_phase("day")


func is_morning() -> bool:
	return day_phase == "morning"


func is_evening() -> bool:
	return day_phase == "evening"


func is_night() -> bool:
	return day_phase == "night"


## Sets the phase and its live derivations. Returns false (no change) for a
## phase outside DAY_PHASES.
func set_day_phase(phase: String) -> bool:
	if phase not in DAY_PHASES: return false
	day_phase = phase
	match phase:
		"morning":
			twilight_factor = 0.25
			star_visibility = 0.28
			lights_on = true
		"evening":
			twilight_factor = 0.5
			star_visibility = 0.28
			lights_on = true
		"night":
			twilight_factor = 1.0
			star_visibility = 1.0
			lights_on = true
		_:
			twilight_factor = 0.0
			star_visibility = 0.0
			lights_on = false
	return true
## Vánoční mód: the child's choice, saved and undoable. It shows only in winter in December,
## see `christmas_active`.
var christmas := false
## Month used instead of the system clock by tests and render scripts (0 = system clock, not saved).
var calendar_month := 0
var color_index := 0
## The next seed handed to a newly created person; saved and undone with the world.
var look_counter := 0


## The button that switches the Christmas mode is offered only in winter, in December.
func christmas_offered() -> bool:
	return season == "winter" and Christmas.is_december(calendar_month)


## The decorations show only when the mode is switched on and it is still offered,
## so a mode saved in December never leaves a Christmas world behind in January.
func christmas_active() -> bool:
	return christmas and christmas_offered()


class TrackData extends RefCounted:
	var id: int
	var curve: Curve2D
	var transform := Transform2D.IDENTITY
	var closed := false
	func length() -> float: return curve.get_baked_length()
	func sample(offset: float) -> Transform2D:
		return transform * curve.sample_baked_with_rotation(offset)


class VehiclePose extends RefCounted:
	var track_id := 0
	var track_offset := 0.0
	var road := -1
	var road_offset := 0.0
	## A Free Drive car riding a raised road it is not bound to (`road` is -1).
	var support_road := -1
	var support_offset := 0.0
	var id: int
	var owner_id: int
	var kind := "wagon"
	var transform := Transform2D.IDENTITY
	var color := Color.WHITE
	var stopped := true
	var hidden := false  # Inside an engine shed: not drawn.
	## Road vehicles: brake lights on and the blinker lit now (-1 left, 1 right).
	var brake := false
	var blinker := 0
	## Bus: the platform doors stand open (live, never in the 3D rebuild signature).
	var doors_open := false
	## The one vehicle the child drives in Free Drive, and how it feels (see
	## RoadCar.steer_visual). Every other vehicle keeps these defaults.
	var driven := false
	var steer_visual := 0.0
	var susp_pitch := 0.0
	var susp_roll := 0.0
	var susp_bounce := 0.0
	var surface_kind: StringName = &"asphalt"
	var speed := 0.0
	## Mud in whole steps, and a wash at the filling station (see RoadCar.mud and .foam).
	## Live, never in the 3D rebuild signature.
	var mud_step := 0
	var foam := 0.0
	var shine := 0.0
	var wash_clock := 0.0


class ServiceBay extends RefCounted:
	## Centre and heading of the place to stop at, on the map.
	var transform := Transform2D.IDENTITY
	## The host road, for the height in 3D (-1: level ground).
	var road := -1
	var road_offset := 0.0
	## The vehicle already is inside the stopping box.
	var ready := false


class LiftCircle extends RefCounted:
	var position := Vector2.ZERO
	## The host road, for the height in 3D.
	var road := -1
	var road_offset := 0.0
	## The green one where the passenger gets out, not the amber one where it gets in.
	var goal := false


class LiftWay extends RefCounted:
	## Where to drive now, in map radians, and how far the goal's circle is.
	var heading := 0.0
	var distance := INF


class LiftPassenger extends RefCounted:
	var id := 0
	var kind := ""
	var color := Color.WHITE
	var look := 0
	## The goal as a wish picture ("garden", "trip2"), or "" while there is none.
	var goal := ""


class BoatPose extends RefCounted:
	var id: int
	var kind := "boat"  # Lets the cab picker and the camera treat it like a vehicle.
	var color := Color.WHITE
	var transform := Transform2D.IDENTITY
	var mode := "wait"
	var sailing := false
	var wake := false
	var wake_bend := 0.0
	var wake_phase := 0
	var held := false
	var service_flag := -1  # Flag of the pier on a passenger run, or -1 for no run.
	var mast_fold := 0.0  # 1 while the mast is folded down under a deck, 0 when raised.
	var deck_distance := INF


class PayloadPose extends RefCounted:
	var id: int
	var owner_id := 0
	var kind := "crate"
	var transform := Transform2D.IDENTITY
	var color := Color.WHITE
	var look := 0  # Catalogue look; the A/B reference switch maps it to 0 for drawing.
	var christmas := false  # A crate wrapped as a gift (the Christmas mode).
	var height := 0.0  # Surface height on a support, local lift elsewhere (metres).
	var hop := 0.0  # Extra lift of a figure jumping after a 3D tap.
	var seat := -1  # Seat of a passenger in a boat: 0 or 1; -1 elsewhere.
	var support_kind := ""  # Rendering support; not an additional saved object.
	var produce := ""  # What a crate carries: "" or "carrot".
	var wish := ""  # What the figure thinks about: "" , "house", "playground", "garden" or "trip<flag>".
	var moving := false  # Walking to the wish right now (the 3D bubble is fainter).
	var walking := false  # On a route walk on the ground right now (not settling, carried or hopping); read-only for the view's limb animation.
	var walk_phase := 0.0  # Route-walk phase in steps (0..2) from travelled distance; read-only for the view.
	var walk_bob := 0.0  # Walking-bob component of `hop` in metres (incl. stop fade); read-only for the view.
	var walk_distance := 0.0  # Travelled route distance in metres (continuous); read-only for the view's 3D limb gait.
	var heading := NAN  # Direction of the last walk in world radians; NAN uses the resting rotation.


class TrainData extends RefCounted:
	var id: int
	var color := Color.WHITE
	var direction := 1.0
	var facing := 1.0
	var stopped := true
	var vehicles: Array[VehiclePose] = []
	var locomotive: VehiclePose


class FeatureData extends RefCounted:
	var variant := 0
	var stones: Array = []
	var id: int
	var kind := ""
	var transform := Transform2D.IDENTITY
	var track_id := 0
	var offset := 0.0
	var half_length := 0.0
	var small := false
	var automatic_departure := false
	var flag := -1
	var creates_water := false
	var automatic := false
	var barrier := 0.0
	var road_direction := Vector2.DOWN
	var road_origin := Vector2.ZERO


class SwitchData extends RefCounted:
	var id: int
	## Where the switch stands: railside scenery keeps clear of it and
	## the rebuild signature watches it move.
	var position := Vector2.ZERO
	var selected := 1
	var active := true
	## Static port geometry for the 3D route highlight, one
	## {"track_id", "offset", "direction"} per junction port. The live
	## blade position (0 = straight shown, 1 = branch) rides along for
	## the sync but stays out of the rebuild signature, like `selected`.
	var ports: Array = []
	var shown := -1.0


class Geometry extends RefCounted:
	var tracks: Array[TrackData] = []
	var roads: Array = []
	var stations: Array[FeatureData] = []
	var features: Array[FeatureData] = []
	var switches: Array[SwitchData] = []
	var streams: Array = []
	var walkways: Array = []
	## Derived crossing pictures, read by the 3D build but kept out of the
	## rebuild signature: a walking figure never rebuilds the world.
	var walkway_road_crossings: Array = []
	var walkway_rail_crossings: Array = []
	var walkway_footbridges: Array = []
	var lakes: Array = []
	var pools: Array = []
	var landscape: Dictionary = {}
	var generated_ground := false
	var season := "summer"
	var evening := false
	var christmas := false
	var road_bridges: Array = []
	var road_forest: Array = []
	var road_sign_marks: Array = []
	var traffic_light_marks: Array = []
	var rail_signal_marks: Array = []
	## Growth of the gardens, read for the build but kept out of the signature:
	## a growing bed must not rebuild the whole 3D world.
	var gardens: Dictionary = {}


## Live scenery grouped in one pass over `features`; the 3D sync reads the
## crossings, depots, playgrounds and gardens together, not four times.
class FeatureScan extends RefCounted:
	## Rail level crossings, hand-placed ones and those in `road_crossings`;
	## not the footpath crossings.
	var crossings: Array[FeatureData] = []
	var depots: Array[FeatureData] = []
	var playgrounds: Array = []
	var gardens: Array = []
	var observatories: Array = []


func notify_edited() -> void:
	# Discrete edits/load/undo only. Vehicle motion is read live, without signals
	# or JSON snapshots on every frame. Consumers may coalesce notifications.
	revision += 1
	edited.emit(revision)


func read_geometry() -> Geometry:
	var result := Geometry.new()
	for track in tracks:
		var record := TrackData.new()
		record.id = track.get_instance_id()
		record.curve = track.curve.duplicate(true)
		record.transform = track.global_transform
		record.closed = track.closed
		result.tracks.append(record)
	result.roads = road_paths.duplicate(true)
	result.streams = stream_paths.duplicate(true)
	result.walkways = walkway_paths.duplicate(true)
	result.walkway_road_crossings = walkway_road_crossings
	result.walkway_rail_crossings = walkway_rail_crossings
	result.walkway_footbridges = walkway_footbridges
	result.lakes = lakes.duplicate(true)
	result.pools = pools.duplicate(true)
	result.landscape = landscape_cells.duplicate(true)
	result.generated_ground = generated_ground
	result.season = season
	result.evening = evening
	result.christmas = christmas_active()
	result.road_bridges = road_bridges.duplicate(true)
	result.road_forest = road_forest_active.duplicate(true)
	result.road_sign_marks = road_sign_marks.duplicate(true)
	result.traffic_light_marks = traffic_light_marks.duplicate(true)
	result.rail_signal_marks = rail_signal_marks.duplicate(true)
	for station in stations:
		var record := FeatureData.new()
		record.id = station.get_instance_id()
		record.kind = "station"
		record.transform = station.global_transform
		record.small = station.small
		record.automatic_departure = station.automatic_departure
		record.flag = station.flag
		record.track_id = station.attached_track.get_instance_id() if is_instance_valid(station.attached_track) else 0
		record.offset = station.dock_offset
		result.stations.append(record)
	for feature in features + rail_bridges + road_crossings:
		if not is_instance_valid(feature) or not feature.is_visible_in_tree(): continue
		result.features.append(_feature(feature))
		if feature.kind == "garden": result.gardens[feature.get_instance_id()] = feature.growth.duplicate()
	result.switches = read_switches(true)
	return result


func _pose(node: Node2D, owner_id: int, kind: String, stopped: bool) -> VehiclePose:
	var result := VehiclePose.new()
	result.id = node.get_instance_id()
	result.owner_id = owner_id
	result.kind = kind
	result.transform = node.global_transform
	result.color = node.color
	result.stopped = stopped
	return result


func read_trains() -> Array[TrainData]:
	Probe.begin("state.read_trains")
	var result: Array[TrainData] = read_trains_run()
	Probe.end()
	return result


func read_trains_run() -> Array[TrainData]:
	var result: Array[TrainData] = []
	result.resize(trains.size())
	for index in trains.size():
		var train: Train = trains[index]
		var record := TrainData.new()
		record.id = train.get_instance_id()
		record.color = train.color
		record.direction = train._dir
		record.facing = train.facing
		record.stopped = train.is_stopped()
		var locations: Array = train.car_locations()
		record.vehicles.resize(train.cars.size())
		for i in train.cars.size():
			var pose := _pose(train.cars[i], record.id, "locomotive" if i == 0 else "wagon", record.stopped)
			var at: Dictionary = locations[i]
			pose.track_id = at.track.get_instance_id()
			pose.track_offset = at.offset
			pose.hidden = not train.cars[i].visible
			record.vehicles[i] = pose
		if not record.vehicles.is_empty(): record.locomotive = record.vehicles[0]
		result[index] = record
	return result


func read_train(id: int) -> TrainData:
	for record in read_trains():
		if record.id == id: return record
	return null


func read_vehicles() -> Array[VehiclePose]:
	Probe.begin("state.read_vehicles")
	var result: Array[VehiclePose] = read_vehicles_run()
	Probe.end()
	return result


func read_vehicles_run() -> Array[VehiclePose]:
	var result: Array[VehiclePose] = []
	# Read the shared train poses directly: a full TrainData copy per frame would
	# allocate records that the view never uses.
	for train in trains:
		var train_id := train.get_instance_id()
		var stopped: bool = train.is_stopped()
		var locations: Array = train.car_locations()
		for i in train.cars.size():
			var car: Node2D = train.cars[i]
			if not car.visible: continue
			var pose := _pose(car, train_id, "locomotive" if i == 0 else "wagon", stopped)
			var at: Dictionary = locations[i]
			pose.track_id = at.track.get_instance_id()
			pose.track_offset = at.offset
			result.append(pose)
	for wagon in loose_wagons:
		var pose := _pose(wagon, 0, "wagon", true)
		if is_instance_valid(wagon.loose_track):
			pose.track_id = wagon.loose_track.get_instance_id()
			pose.track_offset = wagon.loose_offset
		result.append(pose)
	for car in road_cars:
		var pose := _pose(car, car.get_instance_id(), car.kind, car.stopped)
		pose.road = car.road
		pose.road_offset = car.offset
		if car.live_support():
			pose.support_road = car.support_road
			pose.support_offset = car.support_offset
		pose.brake = car.braking()
		pose.blinker = car.blinker_lit()
		pose.doors_open = car.doors_open()
		pose.mud_step = car.mud_step()
		pose.foam = car.foam
		pose.shine = car.shine
		pose.wash_clock = car.wash_clock
		if car.free_drive:
			pose.driven = true
			pose.steer_visual = car.steer_visual
			pose.susp_pitch = car.susp_pitch
			pose.susp_roll = car.susp_roll
			pose.susp_bounce = car.susp_bounce
			pose.surface_kind = car.surface_kind
			pose.speed = car.speed
		result.append(pose)
	return result


## Boats, read live: a sailing toy must never rebuild the static 3D world.
func read_boats() -> Array[BoatPose]:
	var result: Array[BoatPose] = []
	for boat in boats:
		if not is_instance_valid(boat) or not boat.is_visible_in_tree(): continue
		var pose := BoatPose.new()
		pose.id = boat.get_instance_id()
		pose.transform = boat.global_transform
		pose.mode = boat.mode
		pose.sailing = boat.sailing() or (boat.in_service_run() and boat.speed > 0.0)
		pose.wake = boat.wake_visible
		pose.wake_bend = boat.wake_bend
		pose.wake_phase = boat.wake_phase
		pose.held = boat.held
		pose.service_flag = boat.service_flag()
		pose.deck_distance = boat._mast_deck_distance()
		pose.mast_fold = boat.mast_fold(pose.deck_distance)
		result.append(pose)
	return result


## Heading (radians) a road vehicle will have `seconds` of driving further
## along its path, or NAN when unknown (rail vehicles, other ids). Lets
## presentations ease into bends; the simulation is not changed.
func read_heading_ahead(id: int, seconds: float) -> float:
	for car in road_cars:
		if is_instance_valid(car) and car.get_instance_id() == id:
			# Free Drive follows the live toy heading, never a stale road curve.
			if car.free_drive: return NAN
			return car.heading_ahead(car.speed * seconds)
	return NAN


## Live switch records for the view sync. The static port geometry is
## built only for a geometry read (rebuild/signature), never per frame.
func read_switches(with_ports := false) -> Array[SwitchData]:
	Probe.begin("state.read_switches")
	var result: Array[SwitchData] = read_switches_run(with_ports)
	Probe.end()
	return result


func read_switches_run(with_ports := false) -> Array[SwitchData]:
	var result: Array[SwitchData] = []
	result.resize(switches.size())
	for index in switches.size():
		var junction: Node2D = switches[index]
		var record := SwitchData.new()
		record.id = junction.get_instance_id()
		record.position = junction.global_position
		record.active = junction.active
		record.selected = junction.selected
		record.shown = junction.shown
		if with_ports:
			for port in junction.ports:
				var port_track = port.get("track")
				record.ports.append({"track_id": port_track.get_instance_id() if is_instance_valid(port_track) else 0, "offset": float(port.get("offset", 0.0)), "direction": float(port.get("direction", 1.0))})
		result[index] = record
	return result


func _feature(feature: Node2D) -> FeatureData:
	var record := FeatureData.new()
	record.id = feature.get_instance_id()
	record.kind = feature.kind
	if feature.kind == "rocks":
		record.variant = feature.variant
		record.stones = feature.visible_stones()
	record.transform = feature.global_transform
	record.track_id = feature.attached_track.get_instance_id() if is_instance_valid(feature.attached_track) else 0
	record.offset = feature.dock_offset
	record.flag = feature.flag
	record.half_length = feature.half_length
	record.creates_water = feature.creates_water and feature.draw_legacy_water
	record.automatic = feature.automatic_bridge or feature.automatic_crossing
	record.barrier = feature.barrier
	record.road_direction = feature.road_direction
	record.road_origin = feature.road_origin
	return record


func scan_live_features() -> FeatureScan:
	var scan := FeatureScan.new()
	for feature in features:
		if not is_instance_valid(feature): continue
		match feature.kind:
			"crossing":
				if not feature.crossing_suppressed: scan.crossings.append(_feature(feature))
			"depot":
				scan.depots.append(_feature(feature))
			"playground":
				scan.playgrounds.append({"id": feature.get_instance_id(), "angle": feature.swing_angle, "carousel": feature.carousel_angle})
			"garden":
				scan.gardens.append({"id": feature.get_instance_id(), "growth": feature.growth})
			"observatory":
				scan.observatories.append({"id": feature.get_instance_id(), "dome_open": feature.dome_open, "dome_turn": feature.dome_turn, "occupied": feature.is_occupied()})
	for feature in road_crossings:
		if is_instance_valid(feature) and feature.kind == "crossing" and not feature.crossing_suppressed:
			scan.crossings.append(_feature(feature))
	return scan


func read_crossings() -> Array[FeatureData]:
	var result: Array[FeatureData] = []
	for feature in features:
		if is_instance_valid(feature) and feature.kind == "crossing" and not feature.crossing_suppressed:
			result.append(_feature(feature))
	for feature in road_crossings:
		if is_instance_valid(feature) and feature.kind == "crossing" and not feature.crossing_suppressed:
			result.append(_feature(feature))
	return result


func read_depots() -> Array[FeatureData]:
	var result: Array[FeatureData] = []
	for feature in features:
		if is_instance_valid(feature) and feature.kind == "depot": result.append(_feature(feature))
	return result


## Keys of the occupied houses (someone is home). Read live: a resident walks in and out
## without a rebuild of the 3D world; the 3D view finds each chimney from its own key.
func read_chimneys() -> Array:
	var result: Array = []
	for feature in features:
		if is_instance_valid(feature) and feature.is_house() and feature.resident() != null:
			result.append({"key": feature.get_instance_id()})
	return result


## Keys and speed of locomotives currently above ground (not in a depot or under a tunnel).
func read_locomotives() -> Array:
	var result: Array = []
	for train in trains:
		if not is_instance_valid(train) or train.cars.is_empty() or train.garage != null or not train.cars[0].visible:
			continue
		var loco: Node2D = train.cars[0]
		var pos_2d: Vector2 = loco.to_global(Vector2(14, 0))
		var covered := false
		for feature in features:
			if is_instance_valid(feature) and feature.covers(pos_2d):
				covered = true
				break
		if covered: continue
		result.append({"key": loco.get_instance_id(), "speed": train._speed})
	return result


func read_playgrounds() -> Array:
	var result: Array = []
	for feature in features:
		if is_instance_valid(feature) and feature.kind == "playground":
			result.append({"id": feature.get_instance_id(), "angle": feature.swing_angle, "carousel": feature.carousel_angle})
	return result


## The observatories and their live dome state; read live, because an
## opening dome must not rebuild the 3D world.
func read_observatories() -> Array:
	var result: Array = []
	for feature in features:
		if is_instance_valid(feature) and feature.kind == "observatory":
			result.append({"id": feature.get_instance_id(), "dome_open": feature.dome_open, "dome_turn": feature.dome_turn, "occupied": feature.is_occupied()})
	return result


## The gardens and how far their carrot bed has grown; read live, because a
## growing bed must not rebuild the 3D world.
func read_gardens() -> Array:
	var result: Array = []
	for feature in features:
		if is_instance_valid(feature) and feature.kind == "garden":
			result.append({"id": feature.get_instance_id(), "growth": feature.growth.duplicate()})
	return result


func read_crate_wishes() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in crate_wishes:
		result.append({
			"id": int(entry.get("id", 0)),
			"position": Vector2(entry.get("position", Vector2.ZERO)),
			"height": float(entry.get("height", 2.25)),
			"spec": str(entry.get("spec", "")),
			"celebration": float(entry.get("celebration", -1.0)),
		})
	return result


func read_service_bay() -> ServiceBay:
	return service_bay


func publish_service_bay(bay: ServiceBay) -> void:
	if bay == null and service_bay == null: return
	service_bay = bay
	service_bay_revision += 1


func publish_lift_circle(circle: LiftCircle) -> void:
	lift_circle = circle
	lift_circle_revision += 1


func read_payloads() -> Array[PayloadPose]:
	Probe.begin("state.read_payloads")
	var result: Array[PayloadPose] = read_payloads_run()
	Probe.end()
	return result


## Reads payloads into a caller-owned array, reusing PayloadPose instances from
## `pool` (keyed by item instance id) when provided. Callers must treat entries
## as valid only until the next `read_payloads_into` call with the same pool.
func read_payloads_into(target: Array[PayloadPose], pool: Dictionary) -> void:
	Probe.begin("state.read_payloads")
	_fill_payloads(target, pool, true)
	Probe.end()


func read_payloads_run() -> Array[PayloadPose]:
	var result: Array[PayloadPose] = []
	_fill_payloads(result, {}, false)
	return result


func _fill_payloads(result: Array[PayloadPose], pool: Dictionary, use_pool: bool) -> void:
	if cargo.is_empty():
		result.clear()
		return
	if _payload_parent_cats_gen != generation or _payload_parent_cats.size() > 512:
		_payload_parent_cats.clear()
		_payload_parent_cats_gen = generation
	var ref_only: bool = PersonLookAssign.reference_only
	var has_decks: bool = not walkway_footbridges.is_empty() or not walkway_rail_crossings.is_empty()
	var road_car_ids_ready := false
	var last_parent: Node = null
	var last_parent_cat := _PARENT_PLAIN
	var last_parent_id := 0
	var out_idx := 0
	var out_size := result.size()
	for item in cargo:
		# Through an observatory's door a figure is seen walking, as on the map.
		if item.inside() and not (item.play_slot == Cargo.TOWER and item.visible): continue
		var parent: Node = item.get_parent()
		var parent_cat := _PARENT_PLAIN
		var parent_id := 0
		if parent != null:
			if parent == last_parent:
				parent_cat = last_parent_cat
				parent_id = last_parent_id
			else:
				var p_inst_id: int = parent.get_instance_id()
				var cached_cat: int = _payload_parent_cats.get(p_inst_id, -1)
				if cached_cat >= 0:
					parent_cat = cached_cat
					if parent_cat == _PARENT_BOAT or parent_cat == _PARENT_TRAIN_CAR:
						parent_id = p_inst_id
					elif parent_cat == _PARENT_SEAT:
						var seat_parent: Node = parent.get_parent()
						if seat_parent != null:
							if not road_car_ids_ready:
								road_car_ids_ready = true
								_road_car_ids_buf.clear()
								for rc in road_cars:
									_road_car_ids_buf[rc.get_instance_id()] = true
							var sp_id: int = seat_parent.get_instance_id()
							if _road_car_ids_buf.has(sp_id):
								parent_id = sp_id
				else:
					if parent is Station:
						parent_cat = _PARENT_STATION
					elif parent is Boat:
						parent_cat = _PARENT_BOAT
						parent_id = p_inst_id
					elif parent is Train.Car:
						parent_cat = _PARENT_TRAIN_CAR
						parent_id = p_inst_id
					elif "load_item" in parent:
						parent_cat = _PARENT_SEAT
						var seat_parent: Node = parent.get_parent()
						if seat_parent != null:
							if not road_car_ids_ready:
								road_car_ids_ready = true
								_road_car_ids_buf.clear()
								for rc in road_cars:
									_road_car_ids_buf[rc.get_instance_id()] = true
							var sp_id: int = seat_parent.get_instance_id()
							if _road_car_ids_buf.has(sp_id):
								parent_id = sp_id
					elif "kind" in parent:
						var pk: String = parent.kind
						if pk == "playground" or pk == "garden":
							parent_cat = _PARENT_RAISED
						elif pk == "pier":
							parent_cat = _PARENT_PIER
						elif pk == "warehouse":
							parent_cat = _PARENT_WAREHOUSE
						else:
							parent_cat = _PARENT_FEATURE_OTHER
					else:
						parent_cat = _PARENT_PLAIN
					_payload_parent_cats[p_inst_id] = parent_cat
				last_parent = parent
				last_parent_cat = parent_cat
				last_parent_id = parent_id
		if parent_cat == _PARENT_BOAT and parent.held:
			continue
		var id: int = item.get_instance_id()
		var pose: PayloadPose = null
		var is_fresh := true
		var prev_moving := false
		var prev_walk_bob := 0.0
		var prev_hop := 0.0
		var prev_owner_id := 0
		var prev_transform := Transform2D.IDENTITY
		if use_pool:
			pose = pool.get(id)
			if pose != null:
				is_fresh = false
				prev_moving = pose.moving
				prev_walk_bob = pose.walk_bob
				prev_hop = pose.hop
				prev_owner_id = pose.owner_id
				prev_transform = pose.transform
		if pose == null:
			pose = PayloadPose.new()
			pose.id = id
			if use_pool:
				pool[id] = pose
		var ckind: String = item.character_kind
		var is_char := not ckind.is_empty()
		var is_person := ckind == "person"
		var kind: String = ckind if is_char else "crate"
		var moving: bool = item.is_moving()
		var cur_transform: Transform2D = item.global_transform
		var owner_id := 0
		var seat := -1
		var support_kind := ""
		var height := 0.0
		match parent_cat:
			_PARENT_PLAIN:
				if is_char and has_decks:
					var origin: Vector2 = cur_transform.origin
					var deck := WalkwayCrossings.footbridge_height(walkway_footbridges, origin)
					if deck < 0.0: deck = WalkwayCrossings.rail_deck_height(walkway_rail_crossings, origin)
					if deck >= 0.0:
						support_kind = "deck"
						height = deck
			_PARENT_RAISED:
				var p: Vector3 = parent.payload_pose(item)
				cur_transform.origin = parent.to_global(Vector2(p.x, p.y))
				height = p.z * 0.02
			_PARENT_STATION:
				support_kind = "station"
				height = 0.14
			_PARENT_PIER:
				support_kind = "pier"
				height = 0.198
			_PARENT_WAREHOUSE:
				support_kind = "warehouse"
				var slide_h: float = item.slide_height_now()
				height = parent.RAMP_HEIGHT_3D if is_nan(slide_h) else slide_h
			_PARENT_BOAT:
				owner_id = parent_id
				seat = maxi(0, parent.seat_index_of(item))
				support_kind = "boat"
			_PARENT_TRAIN_CAR, _PARENT_SEAT:
				owner_id = parent_id
		pose.owner_id = owner_id
		pose.kind = kind
		pose.transform = cur_transform
		pose.color = item.person_color
		pose.look = 0 if ref_only else item.look
		pose.christmas = false
		pose.height = height
		pose.seat = seat
		pose.support_kind = support_kind
		pose.produce = item.produce
		pose.wish = "" if (item.wish.is_empty() or item.wish_hidden) else item.wish_spec()
		pose.moving = moving
		pose.heading = item.walk_heading() if is_char else NAN
		if is_char:
			var stop_bob_active: bool = item._walk_stop_bob > 0.0
			var needs_motion := is_fresh or moving or prev_moving or prev_walk_bob > 0.0 or stop_bob_active
			var walk_bob := 0.0
			if needs_motion and (is_person or _ANIMAL_KIND_SET.has(kind)):
				walk_bob = item.walk_bob_height()
			var hop := 0.0
			if needs_motion or prev_hop > 0.0 or item.hop_left > 0.0 or item.wave_left > 0.0:
				hop = item.hop_height()
			pose.walk_bob = walk_bob
			pose.hop = hop
			pose.walking = moving and owner_id == 0 and support_kind.is_empty() and item.is_walking_route()
			if needs_motion or prev_owner_id != owner_id or prev_transform != cur_transform:
				pose.walk_phase = item.walk_phase_now()
				pose.walk_distance = item.walk_distance_now()
		else:
			pose.walk_bob = 0.0
			pose.hop = item.hop_height() if (prev_hop > 0.0 or item.hop_left > 0.0 or item.wave_left > 0.0) else 0.0
			pose.walking = false
			pose.walk_phase = 0.0
			pose.walk_distance = 0.0
		if out_idx < out_size:
			result[out_idx] = pose
		else:
			result.append(pose)
			out_size += 1
		out_idx += 1
	if out_idx != out_size:
		result.resize(out_idx)
