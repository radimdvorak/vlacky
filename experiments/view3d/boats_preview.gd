extends Node3D
## Presentation-only boat rig shared by the gallery and the Android comparison.
const Art := preload("res://experiments/view3d/boats_models.gd")
const View := preload("res://scripts/view3d/world_view.gd")
const Scenery := preload("res://scripts/view3d/scenery.gd")
const ModelLOD := preload("res://scripts/view3d/model_lod.gd")
const RADIUS := 0.90
const TURN_SPEED := 0.72
const WAKE_LIFT := 0.014
const RIDER_COLOR := Color("4d8ba8")
const BENCH_CENTER := Vector2(914, 736)
const BENCH_DOCK := Vector2(779, 736)

var _art: Art
var _view: View
var _boat: MeshInstance3D
var _person: MeshInstance3D
var _wake: MeshInstance3D
var _deep: PackedVector2Array
var _pier: Rect2
var pier: MeshInstance3D
var _boat_meshes: Array[ArrayMesh] = []
var _wake_mesh: ArrayMesh
var _lod := -1
var _use_wake := false
var _camera_mode := ""
var _center := Vector3.ZERO
var _elapsed := 0.0
var _world


static func benchmark_lake() -> PackedVector2Array:
	var lake := PackedVector2Array()
	for i in 20:
		lake.append(BENCH_CENTER + Vector2.from_angle(TAU * i / 20.0) * Vector2(146, 110))
	return lake


func setup(view: View, art: Art, lake: PackedVector2Array, dock: Vector2) -> void:
	_view = view
	_art = art
	var profile := Scenery.lake_profile(lake, _view.options.lake_style)
	for point in profile.deep[0]: _deep.append(point * View.SCALE)
	var dock_at := View.point(dock)
	_pier = Rect2(Vector2(dock_at.x - 1.15, dock_at.z - 0.53), Vector2(2.4, 1.06))
	pier = art.instance(art.pier(1))
	view.add_child(pier)
	pier.position = dock_at
	for lod in 3: _boat_meshes.append(art.boat(lod, 0))
	_boat = art.instance(_boat_meshes[0])
	add_child(_boat)
	var rider: Dictionary = view.model_lod.mesh("person", RIDER_COLOR, 0)
	_person = art.instance(rider.mesh)
	_person.material_override = rider.material
	_person.position = Art.PASSENGER_SEATS[0]
	add_child(_person)
	_wake_mesh = art.wake(0, RADIUS)
	_wake = art.instance(_wake_mesh)
	_wake.position.y = WAKE_LIFT
	add_child(_wake)


func play(world, variant: String) -> void:
	_world = world
	_center = View.point(BENCH_CENTER, _view.options.water_layer_heights[2])
	_use_wake = variant != "no_wake"
	_camera_mode = "chase" if variant == "low" else ""
	process_priority = 110
	pose(_center, 2.2, _use_wake)
	set_process(true)


func _process(delta: float) -> void:
	if _world == null: return
	if not _world.simulation_paused:
		_elapsed += delta
		pose(_center, 2.2 + _elapsed * TURN_SPEED, _use_wake)
	if not _camera_mode.is_empty():
		aim(_view.camera, transform, _camera_mode)
	update_lod()


func pose(center: Vector3, angle: float, moving: bool, curved := true) -> void:
	position = center + (Vector3(sin(angle), 0, cos(angle)) * RADIUS if curved else Vector3.ZERO)
	rotation.y = angle
	_wake.mesh = _wake_mesh if curved else _art.wake(0)
	_wake.visible = moving and _lod != 2 and _wake_fits()


func update_lod() -> void:
	var level := ModelLOD.level(_view.camera, _view.get_viewport().get_visible_rect().size.y,
		global_position, Art.LENGTH, _lod)
	if level != _lod:
		_lod = level
		_boat.mesh = _boat_meshes[level]
		var person: Dictionary = _view.model_lod.mesh("person", RIDER_COLOR, level)
		_person.mesh = person.mesh
		_person.material_override = person.material
	if level == 2: _wake.hide()


func wake_visible() -> bool:
	return _wake.visible


func _wake_fits() -> bool:
	var box := _wake.mesh.get_aabb()
	var bounds := Rect2(Vector2(position.x, position.z), Vector2.ZERO)
	for corner in [Vector2(box.position.x, box.position.z), Vector2(box.end.x, box.position.z),
			Vector2(box.end.x, box.end.z), Vector2(box.position.x, box.end.z)]:
		var point := transform * Vector3(corner.x, 0.0, corner.y)
		var flat := Vector2(point.x, point.z)
		if not Geometry2D.is_point_in_polygon(flat, _deep): return false
		bounds = bounds.expand(flat)
	return not bounds.intersects(_pier)


static func aim(camera: Camera3D, frame: Transform3D, mode: String, yaw := 0.0, pitch := 0.0) -> void:
	var chase := mode == "chase"
	var eye := Vector3(-1.55, 0.95, 0.36) if chase else Vector3(-0.11, 0.562, -0.26)
	var direction := Vector3(1.0, -0.23, -0.15) if chase else Vector3(1.0, -0.11, -0.025)
	direction = direction.rotated(Vector3.BACK, pitch).rotated(Vector3.UP, yaw)
	camera.near = 0.05
	camera.position = frame * eye
	camera.look_at(camera.position + frame.basis * direction, Vector3.UP)
