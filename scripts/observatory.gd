extends "res://scripts/plot_feature.gd"
## A small round observatory tower the child places like a house. The dome
## slit and door face local +Y. The dome state (`dome_open`, `dome_turn`) is
## live only: it is never saved, never enters Undo snapshots and never
## triggers a 3D rebuild; part 2 will drive it by tapping the tower.
const Art := preload("res://scripts/observatory_art.gd")
const BOUNDS := Art.BOUNDS
const BLOCK := Art.BLOCK
## Seconds for the shutter to slide fully open (or shut).
const OPEN_SECONDS := 1.75
## Radians per second of the dome's slow night turn.
const TURN_SPEED := 0.02
## Current shutter position: 0 closed, 1 slid fully aside. Live state.
var dome_open := 0.0
## Where the shutter is heading; set through `set_dome_open`.
var dome_wanted := 0.0
## Dome azimuth in radians; turns very slowly at night. Live state.
var dome_turn := 0.0
## Transient reference to the original tower while dragged as a preview.
var preview_of: Node2D = null
var _was_occupied := false


func _init() -> void: kind = "observatory"


func _ready() -> void:
	super._ready()
	z_index = 3
	# Processing stays on for the preview node too: placement promotes the
	# same node, and `step` already ignores previews, paused worlds and
	# hidden towers, so the dome animates from the first night onward.


## The plot rules (water, roads, rails, other buildings) plus no footpath
## through the solid tower. Only the tower's own entrance footpath is exempt:
## during a turn the one the handle captured when the turn started, during a
## Hand move the one of the tower being moved.
func can_place() -> bool:
	if not super.can_place(): return false
	var turn = world._house_rotation
	var skip: Dictionary
	if turn != null and turn.rotating and turn.house == self: skip = turn.entrance_skip_paths()
	else: skip = BuildingAids.unblocking_entrance_paths(world, world._feature_original if preview else self)
	return not _body_on_walkway(skip)


## Whether a footpath ribbon touches the round wall or the step. The corners
## of the square placement footprint are empty ground: counting them would
## refuse every turn past about 5 degrees beside the footpath that the Magnet
## placed the tower at, while the body itself clears it at any angle.
func _body_on_walkway(skip_paths: Dictionary) -> bool:
	var walkways = world._walkways
	var clearance: float = BuildingAids.Walkways.WIDTH * 0.5 + 2.0
	var wall := to_global(Art.GROUND_CENTER)
	var wall_reach: float = BLOCK.size.x * 0.5 + clearance
	var step_a := to_global(Vector2(-Art.STEP_HALF_PX, BLOCK.end.y))
	var step_b := to_global(Vector2(Art.STEP_HALF_PX, BLOCK.end.y))
	var box := Rect2(wall, Vector2.ZERO).grow(wall_reach).merge(Rect2(step_a, Vector2.ZERO).expand(step_b).grow(clearance))
	for id in walkways.candidates(box.position, box.end):
		if skip_paths.has(walkways._segment_paths[id]): continue
		var a: Vector2 = walkways._segment_points[id * 2]
		var b: Vector2 = walkways._segment_points[id * 2 + 1]
		if Geometry2D.get_closest_point_to_segment(wall, a, b).distance_to(wall) <= wall_reach: return true
		var near := Geometry2D.get_closest_points_between_segments(a, b, step_a, step_b)
		if near[0].distance_to(near[1]) <= clearance: return true
	return false


func can_rotate() -> bool: return true
func art_bounds() -> Rect2: return BOUNDS
func placement_footprint() -> Rect2: return BLOCK
func house_hit(point: Vector2) -> bool: return BOUNDS.has_point(to_local(point))


## The front door in the tower's frame, at the drawn step's front edge
## where the entrance footpath starts on screen (the world-space step
## front is further out; houses anchor at their drawn door the same way);
## residents of part 3 will use it too.
func door_local() -> Vector2: return Vector2(0, Art.STEP_FRONT_PX)


func door_global() -> Vector2: return to_global(door_local())


## Number of figures currently inside (matches `Cargo.TOWER` / `TowerGazing.inside_count`).
func inside_count() -> int:
	var count := 0
	for child in get_children():
		if "play_slot" in child and child.play_slot == "observatory": count += 1
	return count


## Whether at least one figure is inside (live state, never saved).
func is_occupied() -> bool:
	if preview and is_instance_valid(preview_of): return preview_of.is_occupied()
	for child in get_children():
		if "play_slot" in child and child.play_slot == "observatory": return true
	return false


func refresh() -> void:
	queue_redraw()


func rebind(_tracks: Array) -> void: refresh()


## Asks the shutter to slide to `amount` (0..1); it eases there in `step`.
func set_dome_open(amount: float) -> void:
	dome_wanted = clampf(amount, 0.0, 1.0)


func open_dome() -> void: set_dome_open(1.0)


func close_dome() -> void: set_dome_open(0.0)


func _process(delta: float) -> void: step(delta)


## Advances the live dome: the shutter slides, and at night the dome turns
## very slowly. A paused world, a preview and a hidden tower stay still, so
## tests can drive this directly with fixed deltas.
func step(delta: float) -> void:
	if not is_visible_in_tree(): return
	var occupied := is_occupied()
	if occupied != _was_occupied:
		_was_occupied = occupied
		queue_redraw()
	if preview: return
	if world != null and world.simulation_paused: return
	var changed := false
	if not is_equal_approx(dome_open, dome_wanted):
		dome_open = move_toward(dome_open, dome_wanted, delta / OPEN_SECONDS)
		changed = true
	if world != null and world._day_phase == "night":
		dome_turn = fposmod(dome_turn + TURN_SPEED * delta, TAU)
		changed = true
	if changed: queue_redraw()


func _draw() -> void:
	var canvas := BatchCanvas.new(self)
	var season: String = world._season if world != null else "summer"
	var evening: bool = world != null and world._evening
	var christmas: bool = world != null and world.christmas_active()
	Art.draw(canvas, season, evening, christmas, dome_open, dome_turn, 1 if is_occupied() else 0)
	canvas.finish()
	# The same ring a free door shows while a figure is carried.
	if door_hint > 0:
		var strong := door_hint > 1
		var at := door_local()
		draw_circle(at, 25.0 if strong else 21.0, Color(1, 0.94, 0.7, 0.34 if strong else 0.18))
		draw_arc(at, 25.0 if strong else 21.0, 0.0, TAU, 32, Color("c48a32", 1.0 if strong else 0.6), 3.0 if strong else 2.0, true)
