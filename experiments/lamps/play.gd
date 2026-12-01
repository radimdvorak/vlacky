extends Node
const Layout := preload("res://experiments/lamps/layout.gd")
var experiment
var lamps
var poses: Array = []
var history: Array = []
var candidates: Array = []
var light_limit := 4
var drawing := true
var road := -1
var start_offset := 0.0
var side := 1.0
var status: Label

func start(study) -> void:
	experiment = await study.prepare({}, "overview", 20, light_limit)
	lamps = experiment.get_meta("lamps")
	poses = lamps.entries.duplicate(true)
	candidates = Layout.candidates(experiment.world, experiment.view)
	study.resume(experiment)
	Engine.max_fps = 60
	var layer := CanvasLayer.new()
	layer.layer = 120
	add_child(layer)
	var column := VBoxContainer.new()
	column.position = Vector2(16, 100)
	layer.add_child(column)
	var row := HBoxContainer.new()
	column.add_child(row)
	for preset in [0, 20, 80]:
		var button := Button.new()
		button.text = str(preset) + " lamp"
		button.pressed.connect(func(): _replace(Layout.choose(candidates, preset)))
		row.add_child(button)
	for limit in [0, 2, 4]:
		var button := Button.new()
		button.text = "Záře" if limit == 0 else "+ %d světla" % limit
		button.pressed.connect(func(): light_limit = limit; _show(poses))
		row.add_child(button)
	var tool := Button.new()
	tool.text = "Tažení lamp / kamera"
	tool.pressed.connect(func(): drawing = not drawing)
	row.add_child(tool)
	var undo := Button.new()
	undo.text = "Zpět"
	undo.pressed.connect(_undo)
	row.add_child(undo)
	status = Label.new()
	column.add_child(status)
	experiment.controller.input_blocker = func(p): return column.get_global_rect().has_point(p) or (drawing and experiment.mode == 1)

func _process(_delta: float) -> void:
	if status != null: status.text = "%d FPS · %d lamp · %d aktivních světel · %s" % [Engine.get_frames_per_second(), poses.size(), lamps.active_lights(), "táhni po silnici v nadhledu" if drawing else "kamera"]

func _point(screen: Vector2) -> Variant:
	var camera: Camera3D = experiment.view.camera
	var p = Plane(Vector3.UP, 0).intersects_ray(camera.project_ray_origin(screen), camera.project_ray_normal(screen))
	return null if p == null else Vector2(p.x, p.z) / experiment.View.SCALE

func _input(event: InputEvent) -> void:
	if experiment == null or not drawing or experiment.mode != 1: return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.position.y < 170 or event.position.y > get_viewport().get_visible_rect().size.y - 100: return
		var p = _point(event.position)
		if p == null: return
		if event.pressed:
			var closest := 65.0
			for i in experiment.view.infrastructure.road_curves.size():
				var curve: Curve2D = experiment.view.infrastructure.road_curves[i]
				var offset := curve.get_closest_offset(p)
				var at := curve.sample_baked_with_rotation(offset)
				if at.origin.distance_to(p) >= closest: continue
				closest = at.origin.distance_to(p)
				road = i
				start_offset = offset
				side = 1.0 if Vector2(-at.x.y, at.x.x).dot(p - at.origin) >= 0 else -1.0
		elif road >= 0:
			_replace(_preview(p))
			road = -1
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and road >= 0:
		var p = _point(event.position)
		if p != null: _show(_preview(p))
		get_viewport().set_input_as_handled()

func _preview(p: Vector2) -> Array:
	var curve: Curve2D = experiment.view.infrastructure.road_curves[road]
	var result := poses.duplicate(true)
	for entry in Layout.row(curve, start_offset, curve.get_closest_offset(p), side):
		entry.height = experiment.view.infrastructure.road_height(road, entry.offset)
		if entry.height > 0.01 or not Layout.clear(experiment.world, entry.position): continue
		if result.any(func(other): return other.position.distance_to(entry.position) < 50): continue
		result.append(entry)
	return result

func _replace(value: Array) -> void:
	history.append(poses.duplicate(true))
	poses = value
	_show(poses)

func _undo() -> void:
	if not history.is_empty(): poses = history.pop_back(); _show(poses)

func _show(value: Array) -> void:
	lamps.configure(experiment.view, value, light_limit)
