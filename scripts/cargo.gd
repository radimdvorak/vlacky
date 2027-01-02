extends Node2D
const AudioSettings := preload("res://scripts/audio_settings.gd")
## Přenositelná bedýnka, člověk nebo zvíře na zemi, nástupišti či ve vagonu.

const PICK_RADIUS := 28.0
const CharacterArt := preload("res://scripts/character_art.gd")
const Looks := preload("res://scripts/person_looks.gd")
const PersonLookAssign := preload("res://scripts/person_look_assign.gd")
const PersonOutfits := preload("res://scripts/person_outfits.gd")
const BatchCanvas := preload("res://scripts/batch_canvas.gd")
const Probe := preload("res://scripts/cpu_probe.gd")
## Figures whose 2D drawing was skipped while the window culled the 2D world (3D view);
## the view calls `redraw_after_cull` on them when the map is shown again.
const CULLED_FIGURES := "cargo_culled_figures"
## Benchmark A/B only (`perf_fixes` without O1): draw figures even while culled.
static var skip_culled_figures := true
const HouseArt := preload("res://scripts/house_art.gd")
const StationFlags := preload("res://scripts/station_flags.gd")
const WishArt := preload("res://scripts/wish_art.gd")
const ChristmasArt := preload("res://scripts/christmas_art.gd")
const Boat := preload("res://scripts/boat.gd")
## `play_slot` of a character that is indoors: hidden, parented to its house.
const HOME := "home"
## The slot of a figure inside an observatory.
const TOWER := "observatory"
const CHARACTER_KINDS := CharacterArt.KINDS
## The wish bubble is fainter while the figure is already walking to it.
const WISH_WALK_ALPHA := 0.65

var _settle: Tween
## The walk or slide started last. Pause holds it, unless `_travel_by_child`.
## The settle after `place()` is never held.
var _travel: Tween
var _travel_by_child := false
## Pause contract: a walk or a reaction belongs to the world and waits for play,
## unless the call that starts it says `by_child` - then it is the answer to what
## the child has just done and finishes even during pause.
var _hop_by_child := false
var _react_by_child := false
var _reaction_by_child := false
var _lifted := false
var _settle_target := Vector2.ZERO
var reaction := 0.0
var _rabbit_sound: AudioStreamPlayer
var character_kind := "":
	set(value):
		character_kind = value
		set_process(character_kind == "rabbit")
		queue_redraw()
var is_person: bool:
	get: return character_kind == "person"
	set(value): character_kind = "person" if value else ""
var person_color := Color("648fc0")
## Character Art III: catalogue look index, saved with people (see PersonLookAssign).
## The setter normalises any unknown value to 0; the A/B reference switch only
## changes drawing below, never this stored value.
var look := 0:
	set(value):
		look = Looks.normalize(value)
		queue_redraw()
var play_slot := "":
	set(value):
		if play_slot == value: return
		play_slot = value
		play_time = 0.0
var play_progress := 0.0
## Seconds the figure has been playing at a playground or a garden. After a
## while it starts to wish for its home.
var play_time := 0.0
## How many wishes the figure already had; the place alternates between them.
var wish_turn := 0
## How a figure answers a touch: a little movement and a quiet sound. The same
## reaction never follows itself.
const REACT_TIME := 0.55
const REACTIONS := ["hop", "tilt", "shake", "look"]
var react_variant := -1
var react_time := 0.0
var react_kind := ""
var _react_sound: AudioStreamPlayer
## What a crate carries: "" for an ordinary crate, "carrot" for a harvest.
var produce := ""
## The house the figure belongs to; it wishes for this one when it wants to
## go home.
var home: Node2D
## The station visit during which a helper put this figure on the platform; it does not
## board the same train again.
var helper_visit := 0
## The station this figure would like to ride to (only while it waits on a platform or
## rides in a wagon); chosen from the stations a train can reach, never saved.
var trip_to: Node2D
## The final destination wish ("playground", "garden", "house", "boat") while the figure
## is taking one or more transit legs to reach a place on another footpath island.
var journey_wish := "":
	set(value):
		if journey_wish == value: return
		journey_wish = value
		queue_redraw()
## The figure has just got off at its goal: it now wishes for a playground or a garden.
var arrived := false
## Where the figure is walking along a footpath: {"node": feature or station, "slot": the place
## or "platform"}. Saved, so that a walk interrupted by saving goes on after loading; any
## other move of the figure (lifting, placing) ends it.
var walk_goal: Dictionary = {}
## Presentation-only mirror of "the current tween is a route walk" for the
## 3D view's limb animation: set by `walk_to()`, cleared by `place()`/`lift()`.
## Never saved and never read by the simulation; `walk_goal` above stays the
## saved route state.
var _route_walk := false
var _walk_done: Callable
## "playground" or "garden": the thought bubble of a character standing in front of
## its house, shown only while such a place exists. Never saved; main recomputes it.
var wish := ""
## Drawn larger when the world is zoomed out, so the bubble stays readable.
var wish_scale := 1.0
## Compact vertical thought cloud used when another wishing figure stands close by.
var wish_compact := false:
	set(value):
		if wish_compact == value: return
		wish_compact = value
		queue_redraw()

## Presentation only; the underlying wish remains available to simulation.
var wish_hidden := false:
	set(value):
		if wish_hidden == value: return
		wish_hidden = value
		queue_redraw()
## Neighbor that selected the current presentation, used for directional hysteresis.
var wish_neighbor_id := 0
var wish_side := "":
	set(value):
		if wish_side == value: return
		wish_side = value
		queue_redraw()


func _ready() -> void:
	set_process(character_kind == "rabbit")
	rotation = _rest_rotation(get_parent())


## The look used for 2D drawing and 3D payloads; the A/B reference mode maps it to 0.
func display_look() -> int:
	return PersonLookAssign.display_look(look)


## Remaining seconds of the little jump a tap in the 3D view starts.
const HOP_TIME := 0.7
const HOP_HEIGHT := 0.16
var hop_left := 0.0
## Remaining seconds of a friendly wave at a passing train.
const WAVE_TIME := 2.2
var wave_left := 0.0
## A walking step: its bounce is drawn in 2D and lifted in 3D through
## hop_height(), but it never enters the figure's position, so a route stays
## smooth and a cart or a boat does not see the figure jerk sideways.
const WALK_BOB := 3.0
const WALK_HOP_HEIGHT := 0.04
## World units of one walking step; the bounce keeps this rhythm across the short
## route segments, so a bend does not make the figure vibrate.
const WALK_STRIDE := 22.0
## Metres per world unit (`WorldScale.SCALE`), for the read-only travelled
## route distance the 3D limb gait derives its own 0.35 m stride from.
const METRES_PER_UNIT := 0.02
## A tiny change of the visible bob does not need a redraw; the map position is
## moved by the node transform anyway.
const BOB_REDRAW_STEP := 0.05
const WALK_STOP_FADE := 0.12
var _walk_progress := 0.0
var _walk_phase := 0.0
var _walk_phase_start := 0.0
var _walk_phase_step := 0.0
## Travelled route distance in metres (continuous across segments, like
## `_walk_phase` but unbounded): read-only source for the view's 3D limb
## gait, which uses its own 0.35 m stride independent of the 2D bounce.
var _walk_distance := 0.0
var _walk_distance_start := 0.0
var _walk_distance_step := 0.0
var _slide_progress := 0.0
var _slide_height_from := NAN
var _slide_height_to := NAN
var _slide_prev_z := -1
var _walk_generation := 0
var _last_bob := 0.0
## Look and colour of the last drawn figure (tests check that 3D never left it stale).
var _drawn_look := -1
var _drawn_color := Color(0, 0, 0, 0)
var _drawn_christmas := false
var _drawn_dress := 0
var _last_drawn_bob := 0.0
var _walk_stop_bob := 0.0
var _walk_stop_tween: Tween
## Direction of the last walk in map radians; NAN when the figure has no active
## walk. The map keeps the figure upright, the 3D view turns only its model.
var _walk_heading := NAN


## Two quick bounces; the 3D view lifts the figure by this much.
func hop_height() -> float:
	var lift := 0.0
	if wave_left > 0.0: lift = absf(sin(wave_left * TAU * 1.2)) * 0.05
	elif hop_left > 0.0: lift = absf(sin((1.0 - hop_left / HOP_TIME) * TAU)) * HOP_HEIGHT
	return lift + _walk_bob() * (WALK_HOP_HEIGHT / WALK_BOB)


## The vertical part of the walking step in map units; only the drawing uses it.
func _walk_bob() -> float:
	if _walk_stop_bob > 0.0: return _walk_stop_bob
	if is_moving() and _walk_progress < 1.0: return _last_bob
	return 0.0


## Direction of the last walk in world radians, or NAN when the figure has not walked.
## The step is stored in the parent's frame; a rotated platform or pier needs its
## rotation added before the 3D model turns.
func walk_heading() -> float:
	if is_nan(_walk_heading): return NAN
	var parent := get_parent()
	return _walk_heading + parent.global_rotation if parent != null else _walk_heading


## A tap in 3D or a happy arrival: the figure hops (a rabbit also squeaks as in
## the map).
func hop(by_child := false) -> bool:
	if not is_visible_in_tree() or _lifted or inside(): return false
	hop_left = HOP_TIME
	_hop_by_child = by_child
	set_process(true)
	if character_kind == "rabbit": react_to_horn(global_position, by_child)
	return true


## One up-to-date redraw of a figure whose drawing was skipped in 3D.
func redraw_after_cull() -> void:
	remove_from_group(CULLED_FIGURES)
	queue_redraw()


## The figure waves at a train coming by (quietly, a little bounce and sway).
func wave() -> bool:
	if not is_visible_in_tree() or _lifted or inside() or is_moving() or wave_left > 0.0: return false
	wave_left = WAVE_TIME
	set_process(true)
	queue_redraw()
	return true


## A standing figure turns to a point (world coordinates) until its next walk; only 3D shows it.
func face(point: Vector2) -> void:
	if not is_moving() and not _lifted: _walk_heading = (get_parent().to_local(point) - position).angle()


## Called when the pause button is pressed or released, and for every new walk or
## slide. A zero speed keeps the tween "running", so is_moving(), saved_position()
## and the helpers' waiting lists still see the figure on its way; Tween.pause()
## would not.
func sync_pause() -> void:
	var speed := 0.0 if _simulation_paused() and not _travel_by_child else 1.0
	for tween in [_travel, _walk_stop_tween]:
		if tween != null and tween.is_valid(): tween.set_speed_scale(speed)


func _process(delta: float) -> void:
	var held := _simulation_paused()
	if hop_left > 0.0 and (_hop_by_child or not held): hop_left = maxf(0.0, hop_left - delta)
	if wave_left > 0.0 and not held:
		wave_left = maxf(0.0, wave_left - delta)
		queue_redraw()
	if react_time > 0.0 and (_react_by_child or not held):
		react_time = maxf(0.0, react_time - delta)
		if react_time <= 0.0: react_kind = ""
		queue_redraw()
	if reaction > 0.0 and (_reaction_by_child or not held):
		reaction = maxf(0, reaction - delta)
		queue_redraw()
	# Nothing more to animate: the figure sleeps again.
	if hop_left <= 0.0 and wave_left <= 0.0 and react_time <= 0.0 and reaction <= 0.0 and character_kind != "rabbit": set_process(false)


func react_to_horn(point: Vector2, by_child := false) -> void:
	if character_kind != "rabbit" or not is_visible_in_tree() or _lifted: return
	if "load_item" in get_parent() or get_parent() is Boat or global_position.distance_to(point) >= 350: return
	reaction = 1.4
	_reaction_by_child = by_child
	if _rabbit_sound == null:
		_rabbit_sound = AudioSettings.sfx_player()
		_rabbit_sound.stream = preload("res://sounds/pop.wav")
		_rabbit_sound.volume_db = -19
		_rabbit_sound.pitch_scale = 1.7
		add_child(_rabbit_sound)
	_rabbit_sound.play()
	queue_redraw()


## The figure answers the touch with a small movement and a quiet sound. The
## same reaction never follows itself.
func react(by_child := false) -> void:
	if not is_visible_in_tree() or character_kind.is_empty(): return
	var variant := react_variant
	while variant == react_variant: variant = randi() % REACTIONS.size()
	react_variant = variant
	react_kind = REACTIONS[variant]
	react_time = REACT_TIME
	_react_by_child = by_child
	if _react_sound == null:
		_react_sound = AudioSettings.sfx_player()
		_react_sound.stream = preload("res://sounds/pop.wav")
		_react_sound.volume_db = -15.0
		add_child(_react_sound)
	_react_sound.pitch_scale = [0.9, 1.15, 1.35, 0.75][variant]
	_react_sound.play()
	set_process(true)
	queue_redraw()


## How the figure moves while it answers the touch.
func react_transform() -> Transform2D:
	if wave_left > 0.0:
		return Transform2D(0.16 * sin(wave_left * TAU * 1.2), Vector2(0.0, -6.0 * absf(sin(wave_left * TAU * 1.2))))
	if react_time <= 0.0: return Transform2D.IDENTITY
	var t := 1.0 - react_time / REACT_TIME
	var wave := sin(t * PI)
	match react_kind:
		"hop": return Transform2D(0.0, Vector2(0.0, -13.0 * wave))
		"tilt": return Transform2D(0.2 * wave, Vector2.ZERO)
		"shake": return Transform2D(0.0, Vector2(6.0 * sin(t * TAU * 2.0), 0.0))
		_: return Transform2D(0.1 * wave, Vector2(4.0 * wave, -2.0 * wave))


func set_wish(value: String, size := 1.0) -> void:
	if wish == value and is_equal_approx(wish_scale, size): return
	# A new wish begins: the next one names the other place.
	if not value.is_empty() and wish.is_empty() and value != "house": wish_turn += 1
	wish = value
	wish_scale = size
	queue_redraw()


## Changes with every lift, placing, walk and slide: equal values mean nothing has moved it since.
func movement_stamp() -> int:
	return _walk_generation


## Whether the figure is walking somewhere right now.
func is_moving() -> bool:
	return _settle != null and _settle.is_valid() and _settle.is_running()


## Read-only route-walk flag for the 3D view (Character Art VI-A): true only
## while a route walk runs — not while settling after `place()` (which also
## tweens `_settle`), not while lifted by the finger, and not during a tap
## hop carried into the middle of a walk. Never feeds back into the
## simulation.
func is_walking_route() -> bool:
	return is_moving() and _route_walk and not _lifted and hop_left <= 0.0


## The route-walk phase in steps (0..2, from travel along the route), the
## same value the 2D/3D step bounce is drawn from. Read-only for the view.
func walk_phase_now() -> float:
	return _walk_phase


## Travelled route distance in metres, continuous across route segments.
## Read-only for the view (3D limb gait); does not affect the simulation.
func walk_distance_now() -> float:
	return _walk_distance


## The walking-bob part of `hop_height()` in 3D metres (including its fade
## after stopping), separate from the tap hop. Read-only for the view's
## ground-contact compensation (Character Art VI-A D1).
func walk_bob_height() -> float:
	return _walk_bob() * (WALK_HOP_HEIGHT / WALK_BOB)


## Opacity of the wish bubble: full while the figure stands, softer while it walks.
func wish_alpha() -> float:
	return WISH_WALK_ALPHA if is_moving() else 1.0


## Indoors: hidden inside the house or the observatory it is parented to.
func inside() -> bool:
	return play_slot == HOME or play_slot == TOWER


## Interpolated 3D height in metres while sliding between two heights (e.g.
## wagon 0.63 <-> warehouse ramp 0.32); returns NAN when not in a height slide.
func slide_height_now() -> float:
	if is_nan(_slide_height_from) or is_nan(_slide_height_to): return NAN
	return lerpf(_slide_height_from, _slide_height_to, _slide_progress)


## Smoothly slides a crate across a loading ramp, onto a truck bed, or between
## a wagon and a warehouse ramp without walking bob or walk heading.
## Raises z_index above trains (z=5) while sliding and restores it on finish.
## Reuses `_settle` so dragging/placing cancels it.
func slide_to(target: Vector2, duration: float, done := Callable(), height_from := NAN, height_to := NAN) -> void:
	_route_walk = false
	_travel_by_child = false
	if _settle != null: _settle.kill()
	_walk_generation += 1
	var generation := _walk_generation
	var from := position
	_settle_target = target
	_slide_progress = 0.0
	_slide_height_from = height_from
	_slide_height_to = height_to
	if _slide_prev_z < 0: _slide_prev_z = z_index
	z_index = 6
	_settle = create_tween()
	_settle.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_settle.tween_method(func(t: float) -> void:
		_slide_progress = t
		position = from.lerp(target, t), 0.0, 1.0, maxf(0.05, duration))
	_settle.tween_callback(func() -> void:
		if generation != _walk_generation: return
		position = target
		_slide_progress = 1.0
		_slide_height_from = NAN
		_slide_height_to = NAN
		if _slide_prev_z >= 0:
			z_index = _slide_prev_z
			_slide_prev_z = -1
		if done.is_valid(): done.call())
	_travel = _settle
	sync_pause()


## A short, even walk to a point in the parent's frame; saving mid-walk stores
## the goal. The position moves smoothly; the step bounce is only in hop_height()
## and in _draw(). `done` runs on arrival; `by_child` follows the pause contract.
func walk_to(target: Vector2, duration: float, done := Callable(), by_child := false) -> void:
	_travel_by_child = by_child
	# Only a segment with real travel counts as walking for the view: a
	# zero-length wait (e.g. pausing before a crossing) must not read as a
	# stride. Read-only flag; the route itself is unchanged.
	_route_walk = position.distance_squared_to(target) > 0.0001
	var continuing := is_moving()
	if _walk_stop_tween != null:
		_walk_stop_tween.kill()
		_walk_stop_tween = null
	_walk_stop_bob = 0.0
	if _settle != null: _settle.kill()
	_slide_progress = 0.0
	_slide_height_from = NAN
	_slide_height_to = NAN
	if _slide_prev_z >= 0:
		z_index = _slide_prev_z
		_slide_prev_z = -1
	_walk_generation += 1
	var from := position
	_settle_target = target
	_walk_done = done
	var delta := target - from
	if delta.length_squared() > 0.0001: _walk_heading = delta.angle()
	if not continuing:
		_walk_phase = 0.0
		_walk_distance = 0.0
		_last_bob = 0.0
		if _last_drawn_bob != 0.0:
			_last_drawn_bob = 0.0
			queue_redraw()
	_walk_progress = 0.0
	_walk_phase_start = _walk_phase
	_walk_phase_step = from.distance_to(target) / WALK_STRIDE
	_walk_distance_start = _walk_distance
	_walk_distance_step = from.distance_to(target) * METRES_PER_UNIT
	_settle = create_tween()
	_settle.tween_method(_walk_at.bind(from, target), 0.0, 1.0, duration)
	_settle.tween_callback(func() -> void:
		var generation := _walk_generation
		var tween := _settle
		position = target
		_walk_progress = 1.0
		_walk_phase = fposmod(_walk_phase_start + _walk_phase_step, 2.0)
		_walk_distance = _walk_distance_start + _walk_distance_step
		var stopped_bob := _last_bob
		if _walk_done.is_valid(): _walk_done.call()
		# A next route segment or place() started another walk; keep its phase.
		if generation != _walk_generation or _settle != tween: return
		_route_walk = false
		_walk_heading = NAN
		_start_stop_bob(stopped_bob))
	_travel = _settle
	sync_pause()


func _walk_at(t: float, from: Vector2, target: Vector2) -> void:
	position = from.lerp(target, t)
	_walk_progress = t
	_walk_phase = fposmod(_walk_phase_start + t * _walk_phase_step, 2.0)
	_walk_distance = _walk_distance_start + t * _walk_distance_step
	_last_bob = absf(sin((_walk_phase_start + t * _walk_phase_step) * PI)) * WALK_BOB
	if absf(_last_bob - _last_drawn_bob) >= BOB_REDRAW_STEP:
		_last_drawn_bob = _last_bob
		queue_redraw()


## The last step eases down instead of disappearing in one frame.
func _start_stop_bob(value: float) -> void:
	_walk_stop_bob = value
	_last_drawn_bob = value
	_last_bob = value
	if value <= BOB_REDRAW_STEP:
		_walk_stop_bob = 0.0
		_last_drawn_bob = 0.0
		queue_redraw()
		return
	if _walk_stop_tween != null: _walk_stop_tween.kill()
	_walk_stop_tween = create_tween()
	_walk_stop_tween.tween_method(_set_stop_bob, value, 0.0, WALK_STOP_FADE)
	sync_pause()


func _set_stop_bob(value: float) -> void:
	_walk_stop_bob = value
	if absf(value - _last_drawn_bob) >= BOB_REDRAW_STEP or value <= 0.001:
		_last_drawn_bob = value
		queue_redraw()
	if value <= 0.001: _walk_stop_bob = 0.0


func lift() -> void:
	if _settle != null:
		_settle.kill()
	if _walk_stop_tween != null:
		_walk_stop_tween.kill()
		_walk_stop_tween = null
	_walk_generation += 1
	_lifted = true
	walk_goal = {}
	_route_walk = false
	_walk_progress = 0.0
	_walk_phase = 0.0
	_walk_phase_start = 0.0
	_walk_phase_step = 0.0
	_walk_distance = 0.0
	_walk_distance_start = 0.0
	_walk_distance_step = 0.0
	_last_bob = 0.0
	_last_drawn_bob = 0.0
	_walk_stop_bob = 0.0
	_walk_heading = NAN
	_slide_progress = 0.0
	_slide_height_from = NAN
	_slide_height_to = NAN
	_slide_prev_z = -1
	set_wish("")
	z_index = 30
	scale = Vector2.ONE * 1.12
	rotation = 0.0
	queue_redraw()


func place(parent: Node2D, local_pos: Vector2, animate := true) -> void:
	walk_goal = {}
	_route_walk = false
	_walk_generation += 1
	if _walk_stop_tween != null:
		_walk_stop_tween.kill()
		_walk_stop_tween = null
	_walk_progress = 0.0
	_walk_phase = 0.0
	_walk_phase_start = 0.0
	_walk_phase_step = 0.0
	_walk_distance = 0.0
	_walk_distance_start = 0.0
	_walk_distance_step = 0.0
	_last_bob = 0.0
	_last_drawn_bob = 0.0
	_walk_stop_bob = 0.0
	_walk_heading = NAN
	_slide_progress = 0.0
	_slide_height_from = NAN
	_slide_height_to = NAN
	_slide_prev_z = -1
	if not ("kind" in parent and parent.kind in ["playground", "garden"]):
		play_slot = ""
		play_progress = 0.0
	play_time = 0.0
	if _settle != null:
		_settle.kill()
	# Právě vložený vagon začíná při vstupní animaci s nulovým měřítkem.
	# Jeho transformaci nelze obrátit; bednu v tomto okamžiku přichytíme přímo.
	var keep_global := absf(parent.global_transform.determinant()) > 0.001
	if get_parent() != parent:
		reparent(parent, keep_global)
	if not keep_global:
		animate = false
	_lifted = false
	_settle_target = local_pos
	z_index = parent.cargo_z_index(local_pos) if parent.has_method("cargo_z_index") else 1
	var rest_rotation := _rest_rotation(parent)
	var rest_scale := _rest_scale(parent)
	if animate:
		_settle = create_tween().set_parallel(true)
		_settle.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_settle.tween_property(self, "position", local_pos, 0.18)
		_settle.tween_property(self, "rotation", rest_rotation, 0.18)
		_settle.tween_property(self, "scale", rest_scale, 0.18)
	else:
		position = local_pos
		rotation = rest_rotation
		scale = rest_scale
	queue_redraw()


## A figure on a boat sits turned to the bow and smaller, so two fit across the beam.
func _rest_rotation(parent: Node) -> float:
	if parent is Boat: return Boat.SEAT_TURN
	return -parent.global_rotation if not character_kind.is_empty() and "kind" in parent and (parent.kind in ["bus_stop", "bus_terminal", "playground", "garden", "pier"] or parent.kind in HouseArt.KINDS) else 0.0


func _rest_scale(parent: Node) -> Vector2:
	if parent is Boat: return Vector2.ONE * Boat.SEAT_FIGURE_SCALE
	if character_kind.is_empty() and "kind" in parent and parent.kind == "warehouse": return Vector2.ONE * 0.70
	return Vector2.ONE

func saved_position() -> Vector2:
	# Ukládat místo položení, nikoli mezisnímek krátké animace přichycení.
	return _settle_target if _settle != null and _settle.is_running() else position


func _draw() -> void:
	if not character_kind.is_empty():
		# In 3D the 2D world keeps simulating (walking, waving, reacting all queue a
		# redraw) but the window culls its drawing: skip the figure until it is shown.
		if skip_culled_figures and get_viewport().canvas_cull_mask & visibility_layer == 0:
			add_to_group(CULLED_FIGURES)
			return
		Probe.begin("cargo.draw_character")
		var canvas := BatchCanvas.new(self)
		var xf := react_transform()
		var bob := _walk_bob()
		if bob > 0.0: xf.origin += Vector2(0.0, -bob)
		if character_kind == "rabbit" and not _lifted and not "load_item" in get_parent() and not get_parent() is Boat:
			xf.origin += Vector2(0, -absf(sin(reaction * TAU * 2)) * 18)
		if xf != Transform2D.IDENTITY: canvas.draw_set_transform(xf.origin, xf.get_rotation())
		var christmas := _christmas_shown()
		# Seasonal clothing in 2D too: the dress state comes from the world's
		# season (and Christmas), normalized per look inside draw_character.
		var dress := PersonOutfits.dress_for(_season_shown(), christmas)
		CharacterArt.draw_character(canvas, character_kind, person_color, christmas, PersonLookAssign.display_look(look), dress)
		canvas.finish()
		Probe.end()
		_drawn_look = look
		_drawn_color = person_color
		_drawn_christmas = christmas
		_drawn_dress = dress
		if not wish.is_empty() and not _lifted: _draw_wish()
		return
	var shadow := Vector2(3, 7) if _lifted else Vector2(2, 3)
	_box(Rect2(Vector2(-17, -15) + shadow, Vector2(34, 30)), Color(0, 0, 0, 0.16), 5)
	if _christmas_shown():
		# At Christmas a crate is a wrapped gift with a bow.
		_box(Rect2(-17, -15, 34, 30), Color("b9473d"), 4)
		_box(Rect2(-13, -11, 26, 22), Color("cf5d4f"), 2)
		ChristmasArt.gift_bow(self, Rect2(-17, -15, 34, 30), Color("f2c14e"))
	else:
		_box(Rect2(-17, -15, 34, 30), Color("bd8749"), 4)
		_box(Rect2(-13, -11, 26, 22), Color("e2b778"), 2)
		var edge := Color("b37b42")
		draw_line(Vector2(-11, -9), Vector2(11, 9), edge, 3.0, true)
		draw_line(Vector2(-11, 9), Vector2(11, -9), edge, 3.0, true)
		draw_line(Vector2(-13, -13), Vector2(13, -13), Color("f4d49d"), 2.0, true)
	if produce == "carrot": _draw_carrot()
	elif produce == "apple": _draw_apple()


## Christmas is decided by the world; a crate asks its nearest ancestor that knows it,
## so a crate never keeps a stale look after the mode changes or after it is moved.
func _christmas_shown() -> bool:
	var node: Node = get_parent()
	while node != null and not node.has_method("christmas_active"): node = node.get_parent()
	return node != null and node.christmas_active()


## The state of the world this figure lives in (from the nearest ancestor holding
## it), or null outside a world.
func _world_state():
	var node: Node = get_parent()
	while node != null and not ("world_state" in node): node = node.get_parent()
	return null if node == null else node.world_state


func _season_shown() -> String:
	var state = _world_state()
	return "summer" if state == null else String(state.season)


func _simulation_paused() -> bool:
	var state = _world_state()
	return state != null and state.paused


## An apple lying on the crate, so the harvest is readable at a glance.
func _draw_apple() -> void:
	var at := Vector2(0, -15)
	draw_circle(at, 7.0, Color("c8553d"))
	draw_circle(at + Vector2(-2.2, -2.2), 2.2, Color("e08b72"))
	draw_line(at + Vector2(0, -6), at + Vector2(1, -10), Color("6b563f"), 1.6, true)
	draw_colored_polygon(PackedVector2Array([at + Vector2(1, -8), at + Vector2(7, -11), at + Vector2(4, -6)]), Color("6f9a52"))


## A carrot sticking out of the crate, so the harvest is readable at a glance.
func _draw_carrot() -> void:
	var root := Vector2(0, -13)
	draw_colored_polygon(PackedVector2Array([root + Vector2(-5.0, 1.0), root + Vector2(5.0, 1.0), root + Vector2(0.0, -8.0)]), Color("d4762e"))
	draw_line(root + Vector2(0, -8), root + Vector2(-3, -15), Color("6f9a52"), 2.2, true)
	draw_line(root + Vector2(0, -8), root + Vector2(3, -14), Color("6f9a52"), 2.2, true)


## Optional final-destination badge shown on a transit bubble (bus/train/boat).
func wish_badge() -> String:
	if journey_wish.is_empty() or wish in ["trip", "bus"]: return ""
	var is_transit := wish.begins_with("bus") or wish.begins_with("trip") or (wish.begins_with("boat") and wish != "boat")
	if not is_transit: return ""
	if wish.begins_with("boat") and journey_wish == "boat": return ""
	return journey_wish


## Full bubble descriptor shared with the 3D view ("main_wish", "main_wish>badge",
## optionally suffixed with "|c" when compact vertical layout is active in a crowd).
func wish_spec() -> String:
	if wish.is_empty() or wish_hidden: return ""
	var badge := wish_badge()
	var spec := wish if badge.is_empty() else wish + ">" + badge
	if not wish_side.is_empty(): return spec + "|" + wish_side
	return spec + "|c" if wish_compact else spec


## A small thought cloud centred above the head with a picture of where it would like to go.
func _draw_wish() -> void:
	# Grow around the crown of the head, so the thought dots stay attached.
	# The bubble is pure polygons, circles and lines (no text), so it batches
	# into one draw call like the figure itself.
	var fade := wish_alpha()
	var crown := Vector2(0, -22)
	var scale_draw := wish_scale * 0.85
	var canvas := BatchCanvas.new(self)
	canvas.draw_set_transform(crown, 0.0, Vector2.ONE * scale_draw)
	WishArt.draw_bubble(canvas, wish_spec(), fade)
	canvas.finish()


func _box(rect: Rect2, color: Color, radius: int) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.anti_aliasing = true
	draw_style_box(style, rect)
