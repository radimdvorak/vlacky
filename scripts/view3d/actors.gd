extends RefCounted
const RoadKind := preload("res://scripts/road_kind.gd")
## Toy actors built only from WorldState poses.
var view
const ChristmasModels := preload("res://scripts/view3d/christmas_models.gd")
const RoadVehicleModels := preload("res://scripts/view3d/road_vehicle_models.gd")
## Shared lamp meshes (by model look) and the two bright lamp materials.
var _lamp_meshes: Dictionary = {}
var _lamp_materials: Dictionary = {}

func sphere(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1
	mesh.radial_segments = 10
	mesh.rings = 5
	node.mesh = mesh
	node.scale = size
	node.position = at
	node.material_override = view.material(color)
	parent.add_child(node)
	return node

## `steerable` leaves the front wheels out (see `front_wheel`).
func road_vehicle(renderer, pose, lod := 0, steerable := false) -> Node3D:
	view = renderer
	var model := Node3D.new()
	view.vehicle_root.add_child(model)
	var color: Color = pose.color
	if pose.kind in RoadKind.LONG:
		# The truck and the bus are rounded wooden toys from their own builder.
		var builder := RoadVehicleModels.new(view)
		builder.steerable = steerable
		if pose.kind == RoadKind.TRUCK: builder.build_truck(model, color, lod)
		else: builder.build_bus(model, color, lod)
		return model
	var length := 0.65
	view.box(model, Vector3(length, 0.12, 0.48), Vector3(0, 0.18, 0), color.darkened(0.25))
	for x in [-BOX_CAR_WHEEL.x, BOX_CAR_WHEEL.x]:
		if steerable and x > 0.0: continue
		for z in [-BOX_CAR_WHEEL.z, BOX_CAR_WHEEL.z]: _box_car_wheel(model, Vector3(x, BOX_CAR_WHEEL.y, z))
	view.box(model, Vector3(length, 0.22, 0.49), Vector3(0, 0.35, 0), color)
	view.box(model, Vector3(length * 0.56, 0.28, 0.4), Vector3(-0.035, 0.58, 0), Color("8fb8c4"))
	view.box(model, Vector3(length * 0.61, 0.055, 0.45), Vector3(-0.035, 0.75, 0), color)
	for z in [-0.17, 0.17]:
		if lod == 2: continue
		view.box(model, Vector3(0.025, 0.075, 0.1), Vector3(length * 0.5 + 0.01, 0.37, z), Color("fff1c0"))
		view.box(model, Vector3(0.025, 0.07, 0.09), Vector3(-length * 0.5 - 0.01, 0.36, z), Color("cf6153"))
	return model


## The right front wheel of the box car, up to the simple actor boxes.
const BOX_CAR_WHEEL := Vector3(0.208, 0.13, 0.23)


func _box_car_wheel(model: Node3D, at: Vector3) -> void:
	var wheel = view.cylinder(model, 0.11, 0.07, at, Color("444d4b"))
	wheel.rotation.x = PI * 0.5


## One front wheel about its own middle, its outer face to the right.
func front_wheel(renderer, kind: String, lod: int) -> Node3D:
	if kind in RoadKind.LONG: return _bus_part(renderer, func(builder, model: Node3D) -> void: builder.build_front_wheel(model, lod))
	view = renderer
	var model := Node3D.new()
	view.vehicle_root.add_child(model)
	_box_car_wheel(model, Vector3.ZERO)
	return model


## The bus body with an open doorway, and one of its two door leaves.
func bus_open(renderer, color: Color, lod: int, steerable := false) -> Node3D:
	return _bus_part(renderer, func(builder, model: Node3D) -> void:
		builder.steerable = steerable
		builder.build_bus_open(model, color, lod))


func bus_door_leaf(renderer, color: Color, lod: int, leaf_side: float) -> Node3D:
	return _bus_part(renderer, func(builder, model: Node3D) -> void: builder.build_bus_door_leaf(model, color, lod, leaf_side))


func _bus_part(renderer, build: Callable) -> Node3D:
	view = renderer
	var model := Node3D.new()
	view.vehicle_root.add_child(model)
	build.call(RoadVehicleModels.new(view), model)
	return model


## Deck top of the flatbed truck (road_vehicle_models.gd builds the truck
## itself): a low wooden deck behind the cab leaves both live Cargo models
## readable from the chase camera.
const BED_HEIGHT := 0.48


func payload(renderer, pose) -> Node3D:
	view = renderer
	var model := Node3D.new()
	view.payload_root.add_child(model)
	if pose.kind == "crate":
		if pose.christmas:
			# A wrapped gift: red paper and one shared ribbon-and-bow mesh instead of the wooden braces.
			view.box(model, Vector3(0.43, 0.4, 0.4), Vector3(0, 0.21, 0), Color("b9473d"))
			var gift := MeshInstance3D.new()
			gift.mesh = ChristmasModels.gift()
			model.add_child(gift)
		else:
			view.box(model, Vector3(0.43, 0.4, 0.4), Vector3(0, 0.21, 0), Color("c69d65"))
			for angle in [-0.7, 0.7]:
				var brace = view.box(model, Vector3(0.49, 0.045, 0.025), Vector3(0, 0.21, 0.212), Color("99794e"))
				brace.rotation.z = angle
		if pose.produce == "apple":
			view.box(model, Vector3(0.12, 0.12, 0.12), Vector3(0, 0.46, 0), Color("c8553d"))
			view.box(model, Vector3(0.05, 0.05, 0.05), Vector3(0.04, 0.54, 0), Color("6f9a52"))
		if pose.produce == "carrot":
			# The harvest peeks out of the crate, so it is readable in the 3D view.
			view.box(model, Vector3(0.1, 0.1, 0.1), Vector3(0, 0.45, 0), Color("d4762e"))
			view.box(model, Vector3(0.16, 0.04, 0.16), Vector3(0, 0.5, 0), Color("6f9a52"))
		return model
	if pose.kind == "snowman":
		# The fallback look without LOD models: the same feet, proportions, scarf, cap and face as the character models.
		for z in [-0.075, 0.075]: view.box(model, Vector3(0.13, 0.10, 0.09), Vector3(0.02, 0.05, z), Color("6b4a33"))
		sphere(model, Vector3(0, 0.215, 0), Vector3.ONE * 0.28, Color("f3f8fb"))
		sphere(model, Vector3(0, 0.44, 0), Vector3.ONE * 0.22, Color("f3f8fb"))
		sphere(model, Vector3(0, 0.335, 0), Vector3(0.2, 0.05, 0.2), Color("d8453a"))
		sphere(model, Vector3(0, 0.515, 0), Vector3(0.235, 0.13, 0.235), Color("3f7fc4"))
		sphere(model, Vector3(-0.005, 0.6, 0), Vector3.ONE * 0.08, Color("d8453a"))
		for z in [-0.05, 0.05]: sphere(model, Vector3(0.1, 0.425, z), Vector3.ONE * 0.03, Color("8b4a26"))
		sphere(model, Vector3(0.15, 0.43, 0), Vector3(0.1, 0.03, 0.03), Color("f08a2c"))
	return model


## Brake lights and blinkers of a road vehicle that waits at a junction. Added to
## the model the first time they light up, from meshes and materials shared by
## every vehicle; afterwards only their visibility changes, and only when the
## lamps change (the state is kept on the model).
func road_lamps(renderer, model: Node3D, pose) -> void:
	var state: int = (1 if pose.brake else 0) | (2 if pose.blinker < 0 else 0) | (4 if pose.blinker > 0 else 0)
	if int(model.get_meta("lamp_state", 0)) == state: return
	model.set_meta("lamp_state", state)
	if not model.has_meta("lamps"):
		view = renderer
		var lamps := _build_lamps(model, pose.kind)
		model.set_meta("lamps", lamps)
		# The three groups kept at hand: a change of lamps then allocates nothing.
		model.set_meta("lamp_groups", lamps.get_children())
		# Hidden from its own cab like the rest of the model.
		lamp_layers(model, 2 if pose.id == renderer._cab_subject else 1)
	var groups: Array = model.get_meta("lamp_groups")
	groups[0].visible = state & 1 != 0
	groups[1].visible = state & 2 != 0
	groups[2].visible = state & 4 != 0


## Where the lamps sit on the simple actor boxes (the fallback look): rear and
## front end, brake lamp height, side offset and size, blinker height, half width
## and size. The lamps reach up to the top edge of the body, so they also read from
## above, and stick out a little past it; the brake lamps stay at the rear corners.
## No glow: a bright unshaded lamp reads by itself and stays small up close.
const LAMP_LOOKS := {
	"car:false": {"rear": -0.325, "front": 0.325, "brake_y": 0.4, "brake_z": 0.165, "brake": Vector3(0.06, 0.11, 0.1), "blink_y": 0.44, "side": 0.245, "blink": 0.09},
	"bus:false": {"rear": -0.58, "front": 0.58, "brake_y": 0.38, "brake_z": 0.17, "brake": Vector3(0.06, 0.13, 0.11), "blink_y": 0.45, "side": 0.245, "blink": 0.1},
	# The truck shared the bus:false look until the rounded remodel; this entry
	# freezes those exact effective positions so lamps never follow bumpers.
	"truck:false": {"rear": -0.58, "front": 0.58, "brake_y": 0.38, "brake_z": 0.17, "brake": Vector3(0.06, 0.13, 0.11), "blink_y": 0.45, "side": 0.245, "blink": 0.1},
	# The bus LOD look was derived from its baked outline (_baked_lamps):
	# body box X -0.58..0.595, Y 0.02..1.0, Z +-0.265 at shares 0.3/0.36.
	# Frozen here (measured on the pre-remodel bus), so the rounded bus
	# keeps its lamps where they were.
	"bus:true": {"rear": -0.58, "front": 0.595, "brake_y": 0.314, "brake_z": 0.190800011158, "brake": Vector3(0.0752840936, 0.1279829592, 0.1053977311), "blink_y": 0.3728, "side": 0.265000015497, "blink": 0.0978693217},
}
## On the baked LOD models the lamps follow the model's own outline (its coarsest
## level, whose body every finer level shares): heights as shares of the model
## height, sizes in proportion to its width (a car's width is the reference).
const BAKED_LAMPS := {
	"car": {"brake_y": 0.52, "brake_z": 0.3, "blink_y": 0.6},
	"bus": {"brake_y": 0.3, "brake_z": 0.36, "blink_y": 0.36},
}
const BAKED_CAR_WIDTH := 0.352
## Placements worked out from the baked models, by look.
var _lamp_looks: Dictionary = {}


## Render layers of a model's lamps (2 hides them from the model's own cab).
func lamp_layers(model: Node3D, layers: int) -> void:
	for group in model.get_meta("lamps").get_children():
		for lamp in group.get_children(): lamp.layers = layers


## Lamp groups (brake, left blinker, right blinker), placed on the corners of the
## model look in use. The baked LOD models keep one body outline at every level, so
## the same lamps fit all three; they stay on at the far level too, where a car is
## still tens of pixels long and a lamp a few, and only waiting cars have them lit.
## Left of the driver is -Z, as -Y in 2D.
func _build_lamps(model: Node3D, kind: String) -> Node3D:
	var look_kind := "truck" if kind == RoadKind.TRUCK else "bus" if kind == "bus" else "car"
	var look := "%s:%s" % [look_kind, model.has_meta("lod_level") and kind != RoadKind.TRUCK]
	if not _lamp_looks.has(look): _lamp_looks[look] = LAMP_LOOKS[look] if LAMP_LOOKS.has(look) else _baked_lamps(model, kind)
	var size: Dictionary = _lamp_looks[look]
	if not _lamp_meshes.has(look):
		var meshes: Array = []
		for extent in [size.brake, Vector3.ONE * size.blink]:
			var box := BoxMesh.new()
			box.size = extent
			meshes.append(box)
		_lamp_meshes[look] = meshes
	var meshes: Array = _lamp_meshes[look]
	var lamps := Node3D.new()
	lamps.name = "Lamps"
	model.add_child(lamps)
	var brake_group := Node3D.new()
	lamps.add_child(brake_group)
	for z in [-size.brake_z, size.brake_z]: _lamp(brake_group, meshes[0], Vector3(size.rear, size.brake_y, z), "brake")
	for side in [-1, 1]:
		var group := Node3D.new()
		lamps.add_child(group)
		for x in [size.front - size.blink * 0.3, size.rear + size.blink * 0.3]: _lamp(group, meshes[1], Vector3(x, size.blink_y, side * size.side), "blinker")
	for group in lamps.get_children(): group.visible = false
	return lamps


## Lamp placement on a baked LOD model, from the outline of its coarsest level in
## the model's space (the part carries the model's scale and height).
func _baked_lamps(model: Node3D, kind: String) -> Dictionary:
	var part: MeshInstance3D = model.get_child(0)
	var box: AABB = part.transform * view.model_lod.mesh(kind, model.get_meta("lod_color"), 2).mesh.get_aabb()
	var share: Dictionary = BAKED_LAMPS["bus" if kind == "bus" else "car"]
	var scale := box.size.z / BAKED_CAR_WIDTH
	return {"rear": box.position.x, "front": box.end.x, "brake_y": box.position.y + box.size.y * share.brake_y, "brake_z": box.size.z * share.brake_z,
		"brake": Vector3(0.05, 0.085, 0.07) * scale, "blink_y": box.position.y + box.size.y * share.blink_y, "side": box.end.z, "blink": 0.065 * scale}


## One lamp: a bright unshaded box from shared meshes and materials.
func _lamp(parent: Node3D, mesh: Mesh, at: Vector3, look: String) -> void:
	if not _lamp_materials.has(look):
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color("ff3a26") if look == "brake" else Color("ffb81c")
		_lamp_materials[look] = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _lamp_materials[look]
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = at
	parent.add_child(node)
