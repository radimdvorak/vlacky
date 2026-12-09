extends "res://scripts/plot_feature.gd"
const Art := preload("res://scripts/garden_art.gd")
const BOUNDS := Art.BOUNDS
const BLOCK := Art.FOOTPRINT

var _fx: Node2D
## Growth of both beds: 0 is a sown bed, 1 a ripe carrot.
var growth := [0.0, 0.0, 0.5, 0.5]
## Seconds of wet soil left in each bed; a wet bed grows faster.
var wet := [0.0, 0.0, 0.0, 0.0]
## The stage each bed is drawn at, so the plot is redrawn only when it changes.
var _stage := [0, 0, 2, 2]

func _init() -> void: kind = "garden"
func _ready() -> void:
	super._ready()
	z_index = 3
	set_process(not preview)
	# Can and water drops sit above the characters that carry them.
	_fx = Node2D.new()
	_fx.z_index = 5
	_fx.draw.connect(_draw_fx)
	add_child(_fx)

## A character dropped on a bed starts watering it; on the bench it sits.
func slot_at(point: Vector2, exclude: Node = null) -> Dictionary:
	var local := to_local(point)
	var best := INF
	var result := {}
	for slot in Art.SLOTS:
		var distance: float
		if slot == "bench": distance = local.distance_to(Art.project(Art.slot_pose("bench"))) - 6.0
		else:
			var site: Vector2 = Art.site_of(slot)
			var size: Vector2 = Art.BED_SIZE if Art.SLOTS[slot] < Art.BEDS.size() else Vector2(60, 36)
			var bed := Rect2(site - size * 0.5, size).grow(24.0)
			distance = 0.0 if bed.has_point(local) else INF
		if distance > (30.0 if slot == "bench" else 1.0) or distance >= best: continue
		best = distance
		var free := true
		for item in get_children():
			if item != exclude and "play_slot" in item and item.visible and item.play_slot == slot: free = false
		result = {"slot": slot, "position": to_global(Art.project(Art.slot_pose(slot))), "valid": free}
	return result

func attach(item, slot: String) -> void:
	item.place(self, Art.project(Art.slot_pose(slot)), false)
	item.play_slot = slot
	item.play_progress = 0.0
	refresh()

func payload_pose(item) -> Vector3:
	if item.play_slot.is_empty(): return Vector3(item.position.x, item.position.y, 0)
	return Art.slot_pose(item.play_slot, item.play_progress)

func pose_children() -> void:
	for item in get_children():
		if not "play_slot" in item or not item.visible: continue
		if not item.play_slot.is_empty(): item.position = Art.project(payload_pose(item))
		item.rotation = -global_rotation
		item.z_index = 4

func refresh() -> void:
	pose_children()
	set_process(not preview)
	Probe.q_count("garden.gd")
	queue_redraw()
	if _fx != null:
		Probe.q_count("garden.gd#Node2D")
		_fx.queue_redraw()

func rebind(_tracks: Array) -> void: refresh()
func _process(delta: float) -> void:
	Probe.d_begin("proc:garden.gd")
	step(delta)
	Probe.d_end()

## The beds grow on their own; water only makes them faster.
func _grow(delta: float) -> void:
	if world == null or world._season == "winter": return
	var changed := false
	for bed in growth.size():
		if wet[bed] > 0.0:
			wet[bed] = maxf(0.0, wet[bed] - delta)
			if growth[bed] < 1.0: growth[bed] = minf(1.0, growth[bed] + delta * Art.WET_BOOST / Art.grow_time(bed))
		elif growth[bed] < 1.0:
			growth[bed] = minf(1.0, growth[bed] + delta / Art.grow_time(bed))
		# The last stage is the ripe carrot itself, so the bed repaints when it ripens.
		var stage := Art.stage_of(growth[bed])
		if stage == _stage[bed]: continue
		_stage[bed] = stage
		changed = true
	if not changed: return
	refresh()
	world._request_save()

## The bed with a ripe carrot under the finger, or "" when there is none.
func ripe_at(point: Vector2) -> String:
	var local := to_local(point)
	for bed in growth.size():
		if not Art.ripe(growth[bed]): continue
		if bed >= Art.BEDS.size():
			if local.distance_to(Art.fruit_point(bed - Art.BEDS.size())) < 34.0: return Art.HARVEST_SLOTS[bed]
			continue
		var site: Vector2 = Art.BEDS[bed]
		if Rect2(site - Art.BED_SIZE * 0.5, Art.BED_SIZE).has_point(local): return Art.HARVEST_SLOTS[bed]
	return ""

## Picks the carrot of a bed; the bed starts again from the seed.
func harvest(slot: String) -> bool:
	var bed: int = Art.SLOTS.get(slot, -1)
	if bed < 0 or bed >= growth.size() or not Art.ripe(growth[bed]): return false
	growth[bed] = 0.0
	wet[bed] = 0.0
	_stage[bed] = 0
	refresh()
	return true

## Sets the growth of both beds, e.g. after loading a saved world.
func set_growth(values: Array) -> void:
	for bed in growth.size():
		# A garden saved before the trees grew keeps its trees ripe, as they looked.
		var value: float = clampf(float(values[bed]) if bed < values.size() else (1.0 if bed >= Art.BEDS.size() else 0.0), 0.0, 1.0)
		growth[bed] = value
		_stage[bed] = Art.stage_of(value)
	wet = [0.0, 0.0, 0.0, 0.0]
	refresh()

## The spot where the carrot of a bed lies, in the map.
func harvest_point(slot: String) -> Vector2:
	var site: Vector2 = Art.site_of(slot)
	return to_global(Art.project(Vector3(site.x, site.y + (12.0 if Art.SLOTS.get(slot, 0) >= Art.BEDS.size() else 0.0), 0)))

func step(delta: float) -> void:
	if world == null or world.simulation_paused or preview or not is_visible_in_tree(): return
	if world._feature_original == self and world._feature_preview != null: return
	_grow(delta)
	var walking := false
	for item in get_children():
		if not "play_slot" in item or not item.visible or not Art.is_plot(item.play_slot): continue
		walking = true
		item.play_progress = minf(1.0, item.play_progress + delta / Art.WATER_TIME)
		if item.play_progress >= 1.0:
			# The walk is over; the character stays at the end of the bed.
			item.position = Art.project(Art.slot_pose(item.play_slot, 1.0))
			var bed: int = Art.SLOTS.get(item.play_slot, 0)
			item.play_slot = ""
			item.play_progress = 0.0
			# Watered soil stays wet for a while and the bed grows faster.
			# Under snow there is no water, so the walk changes nothing.
			if shows_water():
				wet[bed] = Art.WET_TIME
				growth[bed] = minf(1.0, growth[bed] + Art.WATER_BOOST)
			world._request_save()
	if not walking: return
	refresh()

## Deleting the garden leaves its characters standing on the meadow.
func release_passengers() -> void:
	for item in get_children():
		if not "play_slot" in item: continue
		var p := payload_pose(item)
		item.place(world._cargo_layer, world._cargo_layer.to_local(to_global(Vector2(p.x, p.y))), false)

## Under snow nothing grows, so the character only walks past: no can, no water.
func shows_water() -> bool:
	return world == null or world._season != "winter"

func _draw_fx() -> void:
	if Probe.detail_enabled:
		Probe.d_begin("draw:garden.gd#Node2D")
		_draw_fx_body()
		Probe.d_end()
		return
	_draw_fx_body()


func _draw_fx_body() -> void:
	if not shows_water(): return
	for item in get_children():
		if not "play_slot" in item or not item.visible or not Art.is_plot(item.play_slot): continue
		var pose := payload_pose(item)
		var target := Art.watering_target(item.play_slot, pose)
		var spout := Art.project(pose + Vector3(14, -4, 17))
		var body := Art.project(pose + Vector3(10, 0, 12))
		_fx.draw_rect(Rect2(body + Vector2(-5, -4), Vector2(10, 8)), Art.BLUE)
		_fx.draw_line(body + Vector2(2, -2), spout, Art.BLUE, 2.4, true)
		var ground := Art.project(target)
		for k in 6:
			var f := fposmod(item.play_progress * 9.0 + k / 6.0, 1.0)
			var at := spout.lerp(ground + Vector2(k * 2.0 - 5.0, 0), f) + Vector2(0, -7.0 * sin(f * PI))
			_fx.draw_circle(at, 1.7, Color("a8d0dc", 1.0 - f * 0.5))
		var ring := fposmod(item.play_progress * 4.5, 1.0)
		_fx.draw_arc(ground, 3.0 + ring * 9.0, 0.0, TAU, 20, Color("a8d0dc", 0.55 * (1.0 - ring)), 1.5, true)

func can_rotate() -> bool: return true
func art_bounds() -> Rect2: return BOUNDS
func placement_footprint() -> Rect2: return BLOCK
func house_hit(point: Vector2) -> bool: return BOUNDS.has_point(to_local(point))
func _draw() -> void:
	Probe.d_begin("draw:garden.gd")
	var canvas := BatchCanvas.new(self)
	Art.draw(canvas,world._season if world != null else "summer",growth,wet)
	canvas.finish()
	Probe.d_end()
