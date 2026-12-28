extends Node3D
## A lift in Free Drive in 3D: the circle on the road and the toy arrow floating ahead of
## the driven car. Two small meshes kept over rebuilds, drawn unseen a few times during the
## preparation, so that the first invitation does not wait for them. Without a lift this is
## two comparisons a frame.
const State := preload("res://scripts/world_state.gd")
const Art := preload("res://scripts/lift_art.gd")
const SCALE := preload("res://scripts/world_scale.gd").SCALE
const WARM_FRAMES := 3
const CIRCLE_HEIGHT := 0.03
## Where the arrow floats from the car, ahead and up in metres: from behind, and lower and
## farther ahead in the cab, so that it stays in the picture.
const CHASE_PLACE := Vector2(0.55, 1.08)
const CAB_PLACE := Vector2(2.3, 0.58)
## It leans towards the child who looks at it from behind.
const LEAN := deg_to_rad(24.0)
const TIP := deg_to_rad(62.0)
## From this far to this near (map units) the arrow tips down to the circle.
const TIP_FROM := 130.0
const TIP_TO := 50.0
const TURN_RATE := 5.0
const PLACE_RATE := 6.0
const SHOW_RATE := 4.0
const BOB := 0.035
const BOB_SECONDS := 2.4

var circle := MeshInstance3D.new()
var arrow := MeshInstance3D.new()
var _revision := -1
var _warm := 0
var _angle := 0.0
var _tip := 0.0
var _place := CHASE_PLACE
var _size := 0.0
var _clock := 0.0


func _init() -> void:
	for node in [circle, arrow]:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visible = false
		add_child(node)


func warm_up() -> void:
	circle.mesh = Art.mesh(false, SCALE)
	Art.mesh(true, SCALE)
	arrow.mesh = Art.arrow()
	_revision = -1
	_warm = WARM_FRAMES
	for node in [circle, arrow]:
		if node.visible: continue
		node.transform = Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3.ZERO)
		node.custom_aabb = AABB(Vector3.ONE * -10000000.0, Vector3.ONE * 20000000.0)
		node.visible = true


## One frame of `view` (WorldView); `driven` is the pose of the driven car, or null.
func sync(view, driven: State.VehiclePose, delta: float) -> void:
	var source: State = view.source
	if _warm > 0:
		_warm -= 1
		if _warm > 0 and source.lift_circle == null: return
		_warm = 0
		for node in [circle, arrow]:
			if not node.custom_aabb.has_volume(): continue  # Really shown, not only prepared.
			node.custom_aabb = AABB()
			node.visible = false
	if source.lift_circle_revision != _revision:
		_revision = source.lift_circle_revision
		_show_circle(source.lift_circle, view)
	var way := source.lift_way if driven != null else null
	if way == null and not arrow.visible: return
	var cab: bool = view._cab_subject != 0
	if source.paused: delta = 0.0
	if way == null:
		_size = move_toward(_size, 0.0, delta * SHOW_RATE) if driven != null else 0.0
		if _size <= 0.0: arrow.visible = false
	elif not arrow.visible:
		arrow.visible = true
		_size = 0.01
		_clock = 0.0
		_tip = 0.0
		_angle = way.heading
		_place = CAB_PLACE if cab else CHASE_PLACE
	if not arrow.visible: return
	if way != null:
		_size = minf(1.0, _size + delta * SHOW_RATE)
		_angle = lerp_angle(_angle, way.heading, 1.0 - exp(-TURN_RATE * delta))
		_tip = lerpf(_tip, 1.0 - smoothstep(TIP_TO, TIP_FROM, way.distance), 1.0 - exp(-TURN_RATE * delta))
	_clock = fposmod(_clock + delta, BOB_SECONDS)
	_place = _place.lerp(CAB_PLACE if cab else CHASE_PLACE, 1.0 - exp(-PLACE_RATE * delta))
	# Level with the horizon whatever the car's slope: only its place follows the car,
	# without the rocking of its springs.
	var frame: Transform3D = view.pose_frame(driven)
	var ahead := frame.basis.x.normalized()
	var at := frame.origin + ahead * _place.x + Vector3.UP * (_place.y + sin(_clock * TAU / BOB_SECONDS) * BOB)
	var across := ahead.cross(Vector3.UP).normalized()
	var turned := Basis(across, LEAN * (1.0 - _tip)) * Basis(Vector3.UP, -_angle) * Basis(Vector3.BACK, -TIP * _tip)
	arrow.transform = Transform3D(turned.scaled_local(Vector3.ONE * smoothstep(0.0, 1.0, _size)), at)


func _show_circle(shown: State.LiftCircle, view) -> void:
	circle.visible = shown != null
	if shown == null: return
	circle.mesh = Art.mesh(shown.goal, SCALE)
	# At the height of its road, like a vehicle standing there.
	var pose := State.VehiclePose.new()
	pose.kind = "car"
	pose.transform = Transform2D(0.0, shown.position)
	pose.road = shown.road
	pose.road_offset = shown.road_offset
	circle.transform = view.infrastructure.pose_frame(pose).translated_local(Vector3(0, CIRCLE_HEIGHT, 0))
