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


func _init() -> void: kind = "observatory"


func _ready() -> void:
	super._ready()
	z_index = 3
	# Processing stays on for the preview node too: placement promotes the
	# same node, and `step` already ignores previews, paused worlds and
	# hidden towers, so the dome animates from the first night onward.


## The plot rules (water, roads, rails, other buildings) plus no footpath
## through the solid tower. The tower's own entrance footpath never blocks
## it, whichever node carries the pose: the preview, a Hand move or the
## rotation handle (where `_feature_original` is the tower itself).
func can_place() -> bool:
	if not super.can_place(): return false
	# While this tower itself turns, footpaths do not block it (houses turn
	# over footpaths too): at the magnet margin even 5 degrees would swing
	# a footprint corner into the path the tower faces. Rails, roads,
	# water and buildings above still block the turn.
	if world._house_rotation != null and world._house_rotation.house == self and world._house_rotation.rotating:
		return true
	var skip: Dictionary = BuildingAids.own_entrance_paths(world, self)
	for path in BuildingAids.own_entrance_paths(world, world._feature_original):
		skip[path] = true
	# While this tower itself turns, the handle captured its entrance paths
	# at turn start; the door has already rotated, so only that capture works.
	if world._house_rotation != null and world._house_rotation.house == self:
		for path in world._house_rotation.entrance_skip_paths():
			skip[path] = true
	return not world._walkways.footprint_blocked(self, placement_footprint(), skip)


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
	if preview or not is_visible_in_tree(): return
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
	Art.draw(canvas, season, evening, christmas, dome_open, dome_turn)
	canvas.finish()
