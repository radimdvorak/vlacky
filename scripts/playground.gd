extends "res://scripts/plot_feature.gd"
const Art := preload("res://scripts/playground_art.gd")
const BOUNDS := Art.BOUNDS
const BLOCK := Art.FOOTPRINT
## Yards whose 2D drawing was skipped while the window culled the 2D world (3D);
## the view calls `redraw_after_cull` on them when the map is shown again.
const CULLED_DRAWS := "playground_culled_draws"
var swing_angle := 0.0
var swing_speed := 0.0
var swing_held := false
## A character put on the swing keeps it going for a while on its own: a gentle push
## for DRIVE_TIME seconds, then a slightly firmer fade, about eight seconds in all.
const DRIVE_TIME := 5.0
const DRIVE_FADE := 1.5
const DRIVE_PUSH := 1.0
const DRIVE_LIMIT := 0.45
const FADE_DAMPING := 1.0
## How fast the carousel loses its speed; it stops slowly.
const CAROUSEL_BRAKE := 0.35
## A rider seated on the carousel keeps it turning gently for a while, like
## the swing drive above, then lets it brake to a stop.
const CAROUSEL_DRIVE_TIME := 5.0
const CAROUSEL_DRIVE_FADE := 1.5
const CAROUSEL_CRUISE := 0.9
var swing_drive := 0.0
var swing_assisted := false
## A small carousel that turns when the child drags it and slows down on its own.
var carousel_angle := 0.0
var carousel_speed := 0.0
var carousel_drive := 0.0
var carousel_held := false
## Which part of the yard the child holds at the moment.
var held_part := ""
## Rings at the free lamp sockets while a lamp is being placed.
var socket_hint := false
var _lamps_at := Transform2D()
var _swing_before := Vector2.ZERO
var _carousel_before := Vector2.ZERO
var _carousel_drag_angle := 0.0
## The place the platform was grabbed at, so it does not jump on the first move.
var _carousel_offset := 0.0
var _carousel_offset_set := false

func _init() -> void: kind = "playground"
func _ready() -> void:
	super._ready()
	z_index = 3
	set_process(false)

## One up-to-date redraw of a yard whose drawing was skipped in 3D.
func redraw_after_cull() -> void:
	remove_from_group(CULLED_DRAWS)
	queue_redraw()

func can_rotate() -> bool: return true
func art_bounds() -> Rect2: return BOUNDS
func placement_footprint() -> Rect2: return BLOCK
func house_hit(point: Vector2) -> bool: return BOUNDS.has_point(to_local(point))

func slot_pose(slot: String, progress := 0.0) -> Vector3:
	if slot == "slide": return Art.slide(progress)
	if slot == "swing": return Art.swing(swing_angle)
	if slot == Art.CAROUSEL_SLOT: return Art.carousel_seat(carousel_angle)
	return Art.SLOTS.get(slot, Vector3.ZERO)

func slot_at(point: Vector2, exclude: Node = null) -> Dictionary:
	var best := minf(38, world._screen_radius(30))
	var result := {}
	for slot in Art.SLOTS:
		var at := to_global(Art.project(slot_pose(slot)))
		var distance := point.distance_to(at)
		if distance > best: continue
		best = distance
		var free := true
		for item in get_children():
			if item != exclude and "play_slot" in item and item.visible and item.play_slot == slot: free = false
		result = {"slot": slot, "position": at, "valid": free}
	return result

func attach(item, slot: String) -> void:
	item.place(self, Art.project(slot_pose(slot)), false)
	item.play_slot = slot
	item.play_progress = 0.0
	if slot == "swing":
		swing_drive = DRIVE_TIME
		swing_assisted = true
		if absf(swing_speed) < 0.5: swing_speed = 0.5
	elif slot == Art.CAROUSEL_SLOT:
		# A child on a seat gives the carousel a gentle turn and keeps it
		# turning gently for a while.
		carousel_drive = CAROUSEL_DRIVE_TIME
		if absf(carousel_speed) < 0.4: carousel_speed = 0.4
	refresh()

func payload_pose(item) -> Vector3:
	if item.play_slot.is_empty(): return Vector3(item.position.x, item.position.y, 0)
	return slot_pose(item.play_slot, item.play_progress)

func pose_children() -> void:
	for item in get_children():
		if not "play_slot" in item or not item.visible: continue
		if not item.play_slot.is_empty(): item.position = Art.project(payload_pose(item))
		item.rotation = -global_rotation
		item.z_index = 4

## Pose of a lamp socket in world space; the lamp's arm points to the middle of the yard.
func socket_transform(index: int) -> Transform2D:
	var ground: Vector2 = Art.LAMP_SOCKETS[index]
	var local := Transform2D((Vector2(10, 10) - ground).angle(), ground)
	return transform * local

## Lamps standing in the sockets follow the yard when it moves or turns.
func sync_lamps(force := false) -> void:
	if world == null or preview or (not force and transform == _lamps_at): return
	_lamps_at = transform
	for lamp in world._features:
		if lamp.kind == "lamp" and lamp.host == self and lamp.socket >= 0: lamp.transform = socket_transform(lamp.socket)

## Deleting the yard leaves its lamps standing where they are, as ordinary lamps.
func release_lamps() -> void:
	for lamp in world._features:
		if lamp.kind == "lamp" and lamp.host == self:
			lamp.host = null
			lamp.socket = -1

func set_socket_hint(value: bool) -> void:
	if socket_hint == value: return
	socket_hint = value
	queue_redraw()

func refresh() -> void:
	sync_lamps()
	pose_children()
	var active := absf(swing_angle) + absf(swing_speed) > 0.001 or swing_held
	var turning := absf(carousel_speed) > 0.001 or carousel_held or carousel_drive > 0.0
	for item in get_children():
		if "play_slot" in item and item.visible and item.play_slot == "slide": active = true
	set_process((active or turning) and not preview)
	queue_redraw()

func rebind(_tracks: Array) -> void: refresh()
func _process(delta: float) -> void: step(delta)

func step(delta: float) -> void:
	if world == null or world.simulation_paused or preview or not is_visible_in_tree(): return
	if world._feature_original == self and world._feature_preview != null: return
	if not swing_held:
		var seated := false
		for item in get_children():
			if "play_slot" in item and item.visible and item.play_slot == "swing": seated = true
		if not seated:
			swing_drive = 0.0
			swing_assisted = false
		var steps := maxi(1, ceili(delta * 60))
		var dt := minf(delta, 0.25) / steps
		for i in steps:
			var damping := 0.65 + (FADE_DAMPING if swing_assisted and swing_drive <= 0.0 else 0.0)
			var push := 0.0
			if swing_drive > 0.0 and absf(swing_angle) < DRIVE_LIMIT:
				push = DRIVE_PUSH * minf(1.0, swing_drive / DRIVE_FADE) * (1.0 if swing_speed >= 0.0 else -1.0)
			swing_speed += (-5.0 * swing_angle - damping * swing_speed + push) * dt
			swing_angle = clampf(swing_angle + swing_speed * dt, -0.65, 0.65)
			swing_drive = maxf(0.0, swing_drive - dt)
		if absf(swing_angle) + absf(swing_speed) < 0.003:
			swing_angle = 0
			swing_speed = 0
			swing_assisted = false
	for item in get_children():
		if not "play_slot" in item or not item.visible or item.play_slot != "slide": continue
		item.play_progress = minf(1, item.play_progress + delta / 2.8)
		if item.play_progress >= 1:
			item.position = Art.project(Art.slide(1))
			item.play_slot = ""
			item.play_progress = 0
			# Others may come down after it: step aside instead of standing in the exit.
			world._walks._step_aside(item)
			world._request_save()
	# The carousel turns on and slows down on its own. A seated rider keeps
	# it at a gentle cruise for a while, then the brake takes over.
	var carousel_seated := false
	for item in get_children():
		if "play_slot" in item and item.visible and item.play_slot == Art.CAROUSEL_SLOT: carousel_seated = true
	if not carousel_seated: carousel_drive = 0.0
	if carousel_held:
		# The speed follows the hand: how far it turned in the last moment.
		carousel_speed = clampf(angle_difference(_carousel_drag_angle, carousel_angle) / maxf(delta, 0.001), -2.5, 2.5)
		_carousel_drag_angle = carousel_angle
	else:
		if carousel_seated and carousel_drive > 0.0:
			carousel_drive = maxf(0.0, carousel_drive - delta)
			var cruise := CAROUSEL_CRUISE * clampf(carousel_drive / CAROUSEL_DRIVE_FADE, 0.0, 1.0)
			var dir := 1.0 if carousel_speed >= 0.0 else -1.0
			carousel_speed = move_toward(carousel_speed, dir * cruise, DRIVE_PUSH * delta)
		else:
			carousel_speed = move_toward(carousel_speed, 0.0, delta * CAROUSEL_BRAKE)
			if absf(carousel_speed) < 0.01: carousel_speed = 0.0
		if carousel_speed != 0.0:
			carousel_angle = fposmod(carousel_angle + carousel_speed * delta, TAU)
	refresh()

func swing_hit(point: Vector2) -> bool:
	return point.distance_to(to_global(Art.project(Art.SWING_PIVOT))) < world._screen_radius(30)


## The carousel is touched on its platform, not on a single seat.
func carousel_hit(point: Vector2) -> bool:
	var local := to_local(point)
	return local.distance_to(Art.CAROUSEL) < Art.CAROUSEL_RADIUS + world._screen_radius(14.0)


func begin_swing() -> void:
	_swing_before = Vector2(swing_angle, swing_speed)
	held_part = "swing"
	# The child takes over from the automatic push.
	swing_drive = 0.0
	swing_assisted = false
	swing_held = true
	refresh()


## After loading, a rider already seated starts the carousel again: the
## saved world keeps only its angle, not its speed.
func kick_carousel() -> void:
	if carousel_held or absf(carousel_speed) > 0.001: return
	for item in get_children():
		if "play_slot" in item and item.visible and item.play_slot == Art.CAROUSEL_SLOT:
			carousel_drive = CAROUSEL_DRIVE_TIME
			carousel_speed = 0.4
			refresh()
			return


## The child takes hold of the carousel and turns it by hand.
func begin_carousel() -> void:
	# The child takes over from the rider's gentle drive.
	carousel_drive = 0.0
	_carousel_before = Vector2(carousel_angle, carousel_speed)
	_carousel_drag_angle = carousel_angle
	_carousel_offset_set = false
	held_part = "carousel"
	carousel_held = true
	refresh()


## The part of the yard under the finger, turned by the child.
func drag_play(point: Vector2) -> void:
	if held_part == "carousel": drag_carousel(point)
	else: drag_swing(point)


## The child lets go: the carousel keeps turning and slows down.
func finish_play(tap := false) -> void:
	if held_part == "carousel": finish_carousel(tap)
	else: finish_swing(tap)
	held_part = ""


func cancel_play() -> void:
	if held_part == "carousel":
		carousel_held = false
		carousel_angle = _carousel_before.x
		carousel_speed = _carousel_before.y
		_carousel_offset_set = false
	else:
		cancel_swing()
	held_part = ""
	refresh()


func drag_swing(point: Vector2) -> void:
	var local := to_local(point)
	swing_angle = clampf((local.y - Art.project(Art.SWING_PIVOT).y) / 125.0, -0.65, 0.65)
	swing_speed = 0
	refresh()


## The carousel follows the finger around its pole, keeping the place it was
## grabbed at.
func drag_carousel(point: Vector2) -> void:
	var local := to_local(point)
	var delta := local - Art.CAROUSEL
	if delta.length() < 10.0: return
	var angle := delta.angle()
	if not _carousel_offset_set:
		# The first touch keeps the place the platform stood in.
		_carousel_offset = angle_difference(carousel_angle, angle)
		_carousel_offset_set = true
	carousel_angle = fposmod(angle - _carousel_offset, TAU)
	refresh()


func finish_swing(tap := false) -> void:
	swing_held = false
	if tap: swing_speed = 1.0
	refresh()


## A tap sets the carousel turning; a drag leaves it with the speed of the hand.
func finish_carousel(tap := false) -> void:
	carousel_held = false
	if tap: carousel_speed = 1.6
	refresh()


func cancel_swing() -> void:
	swing_held = false
	swing_angle = _swing_before.x
	swing_speed = _swing_before.y
	refresh()

func release_passengers() -> void:
	release_lamps()
	for item in get_children():
		if not "play_slot" in item: continue
		var p := payload_pose(item)
		var ground := to_global(Vector2(p.x, p.y))
		item.place(world._cargo_layer, world._cargo_layer.to_local(ground), false)

func _draw() -> void:
	# In 3D the yard keeps simulating (the swing, carousel and children are read
	# by the 3D view) but the window culls its 2D drawing: skip the BatchCanvas
	# tessellation until the map is shown again.
	if Art.skip_culled_draws and get_viewport().canvas_cull_mask & visibility_layer == 0:
		Art.skipped_draws += 1
		add_to_group(CULLED_DRAWS)
		return
	Art.drawn += 1
	var canvas := BatchCanvas.new(self)
	Art.draw(canvas, world._season if world != null else "summer", swing_angle, carousel_angle, world != null and world.christmas_active(), world != null and world._evening)
	draw_snowman(canvas)
	canvas.finish()
	if socket_hint and world != null:
		var preview_lamp = world._feature_preview
		for i in Art.LAMP_SOCKETS.size():
			var at: Vector2 = Art.project(Vector3(Art.LAMP_SOCKETS[i].x, Art.LAMP_SOCKETS[i].y, 0))
			var taken := false
			for lamp in world._features:
				if lamp.kind == "lamp" and lamp.host == self and lamp.socket == i and lamp != world._feature_original: taken = true
			if taken: continue
			var snapped: bool = preview_lamp != null and preview_lamp.host == self and preview_lamp.socket == i
			draw_circle(at, 17.0 if snapped else 13.0, Color(1, 0.94, 0.7, 0.4 if snapped else 0.2))
			draw_arc(at, 17.0 if snapped else 13.0, 0.0, TAU, 28, Color("c48a32", 1.0 if snapped else 0.6), 3.0 if snapped else 2.0, true)
