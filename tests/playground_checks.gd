extends RefCounted
const Main := preload("res://scripts/main.gd")
const Action := Main.Toolbar.Action
const Support := preload("res://tests/test_support.gd")

static func run(t) -> void:
	await t._fresh()
	var world = t._world
	t._tool(Action.PLAYGROUND)
	t._stroke([Vector2(600, 350)])
	t._check(world._features.size() == 1 and world._features[0].kind == "playground", "Structure tool places playground and returns to hand")
	if world._features.size() != 1: return
	var park = world._features[0]
	t._check(park.can_rotate() and not park.is_processing(), "Empty playground supports rotation and sleeps")
	# Keep full-size upright portraits separate as the smaller layout rotates.
	var clear := true
	for degrees in range(0, 360, 15):
		var frame := Transform2D(deg_to_rad(degrees), Vector2.ZERO)
		for swing_angle in [-0.65, 0.0, 0.65]:
			for progress in [0.0, 0.5, 1.0]:
				var positions := [park.Art.SLOTS.tower, park.Art.SLOTS.bridge, park.Art.slide(progress), park.Art.swing(swing_angle)]
				positions.append(park.slot_pose(park.Art.CAROUSEL_SLOT))
				var portraits: Array[Rect2] = []
				for p in positions:
					var bounds := Rect2(frame * park.Art.project(p) + Vector2(-14, -23), Vector2(30, 45))
					for previous in portraits: clear = clear and not previous.intersects(bounds)
					portraits.append(bounds)
	t._check(clear, "Compact playground keeps full-size portraits apart at every heading and during play")
	t._tool(Action.PERSON)
	t._stroke([park.to_global(park.Art.project(park.slot_pose("slide")))])
	t._check(world._cargo.size() == 1 and world._cargo[0].play_slot == "slide", "Person tool starts slide at its top")
	if world._cargo.is_empty(): return
	var person = world._cargo[0]
	park.set_process(false)
	park.step(0.7)
	t._check(is_equal_approx(person.play_progress, 0.25) and park.payload_pose(person).z < 60, "Slide progresses continuously and loses height")
	world.simulation_paused = true
	var paused: Vector2 = person.position
	park.step(0.4)
	t._check(person.position == paused, "Pause freezes slide and swing")
	world.simulation_paused = false
	var saved := Main.WorldStore.capture(world)
	t._check(Main.WorldStore.validate(saved), "Mid-slide save validates with playground owner")
	var bad: Dictionary = saved.duplicate(true)
	bad.cargo[0].progress = 2
	t._check(not Main.WorldStore.validate(bad), "Save rejects invalid slide progress")
	bad = saved.duplicate(true)
	bad.cargo.append(bad.cargo[0].duplicate(true))
	t._check(not Main.WorldStore.validate(bad), "Save rejects two passengers in one play slot")
	await t._fresh()
	world = t._world
	Main.WorldStore.restore(world, saved)
	park = world._features[0]
	t._check(park.is_processing(), "Reload automatically resumes an unfinished slide")
	park.set_process(false)
	person = world._cargo[0]
	t._check(person.get_parent() == park and is_equal_approx(person.play_progress, 0.25) and person.position.is_equal_approx(paused), "Reload restores exact slide progress and projected pose")
	park.step(2.2)
	t._check(person.play_slot.is_empty() and person.position.is_equal_approx(park.Art.project(park.Art.slide(1))), "Slide ends on the ground with passenger ready to pick up")
	t._tool(Action.HAND)
	t._stroke([person.global_position, park.to_global(park.Art.project(park.slot_pose("swing")))])
	Support.settle_animations(t)
	t._check(person.get_parent() == park and person.play_slot == "swing", "Passenger can be carried from slide to swing")
	t._mouse(true, t._screen(person.global_position))
	t._motion_world(person.global_position + Vector2(45, 10))
	world._cancel_interaction()
	Support.settle_animations(t)
	t._check(person.get_parent() == park and person.play_slot == "swing", "Cancelling a playground passenger drag restores the play slot")
	world._set_view_anchor(park.position, Vector2(640, 330), 0.5)
	var handle: Vector2 = park.to_global(park.Art.project(park.Art.SWING_PIVOT))
	t._stroke([handle, handle + Vector2(0, 60)])
	park.set_process(false)
	t._check(park.swing_angle > 0.3 and not park.swing_held and person.play_slot == "swing", "Zoomed-out upper beam wins over passenger pick radius and releases a gentle swing")
	var first: float = park.swing_angle
	for i in 180: park.step(1.0 / 60)
	t._check(absf(park.swing_angle) < first and person.position.is_equal_approx(park.Art.project(park.slot_pose("swing"))), "Swing damps and carries passenger at its actual seat")
	world._undo_last_track()
	t._check(park.swing_angle == 0 and person.play_slot == "swing", "Undo swing restores state and passenger")
	world._redo_last_action()
	t._check(park.swing_angle > 0.3 and person.play_slot == "swing", "Redo swing restores its release state")
	park.set_process(false)
	var before: Transform2D = park.transform
	t._stroke([park.to_global(Vector2(-150, 100)), park.to_global(Vector2(-150, 100)) + Vector2(-80, -15)])
	t._check(park.transform != before and person.get_parent() == park, "Moving occupied playground retains its passenger")
	world._undo_last_track()
	t._check(park.transform == before and person.play_slot == "swing", "Undo occupied move restores shared transform and passenger")
	world._house_rotation.select_house(park)
	var rotation_handle: Vector2 = world._house_rotation.handle_position()
	t._mouse(true, t._screen(rotation_handle))
	var turn: Vector2 = park.position + (rotation_handle - park.position).rotated(PI / 4)
	t._motion_world(turn)
	t._check(absf(person.global_rotation) < 0.001, "Passenger remains upright throughout rotation drag")
	t._mouse(false, t._screen(turn))
	t._check(absf(park.rotation) > 0.1 and absf(person.global_rotation) < 0.001, "Rotating playground keeps passenger upright")
	world._undo_last_track()
	var start: Vector2 = park.to_global(Vector2(-150, 100))
	var trash: Vector2 = world._screen_to_world(world._toolbar._remove.get_global_rect().get_center())
	t._stroke([start, trash])
	Support.settle_animations(t)
	t._check(park not in world._features and person in world._cargo and person.get_parent() == world._cargo_layer and person.play_slot.is_empty(), "Trash leaves playground passengers safely on ground")
	world._undo_last_track()
	t._check(park in world._features and person.get_parent() == park and person.play_slot == "swing", "Undo deletion restores playground and play slots")
	park.set_process(false)
	var through := PackedVector2Array([park.to_global(Vector2(-250, 0)), park.to_global(Vector2(250, 0))])
	t._check(not world._roads.can_add(through) and world._roads.rail_overlaps(through), "Road and railway cannot cross playground")
	world._roads.replace([PackedVector2Array([Vector2(100, 350), Vector2(1100, 350)])])
	t._check(not park.can_place(), "Playground cannot be placed over an existing road")

	# A character put on the swing keeps it going by itself for about eight seconds.
	await t._fresh()
	world = t._world
	t._tool(Action.PLAYGROUND)
	t._stroke([Vector2(600, 350)])
	var yard = world._features[0]
	t._tool(Action.PERSON)
	t._stroke([yard.to_global(yard.Art.project(yard.slot_pose("swing")))])
	var rider = world._cargo[0]
	t._check(rider.play_slot == "swing" and yard.swing_drive > 4.9 and yard.swing_assisted and yard.is_processing(), "A character put on the swing starts it")
	yard.set_process(false)
	var peak := 0.0
	var late := 0.0
	for i in 160:
		yard.step(0.05)
		peak = maxf(peak, absf(yard.swing_angle))
		if i >= 100 and i < 140: late = maxf(late, absf(yard.swing_angle))
	t._check(peak > 0.35, "The swing swings clearly by itself")
	t._check(late < peak and absf(yard.swing_angle) + absf(yard.swing_speed) < 0.2, "After about eight seconds it has nearly come to rest")
	for i in 200: yard.step(0.05)
	t._check(yard.swing_angle == 0.0 and not yard.swing_assisted and rider.play_slot == "swing", "It settles completely and the character stays seated")
	# Taking over by hand ends the automatic push; pause freezes it.
	t._tool(Action.PERSON)
	yard.attach(rider, "swing")
	yard.step(0.2)
	world.simulation_paused = true
	var drive_before: float = yard.swing_drive
	yard.step(1.0)
	t._check(is_equal_approx(yard.swing_drive, drive_before), "Pause freezes the automatic push")
	world.simulation_paused = false
	yard.begin_swing()
	t._check(yard.swing_drive == 0.0 and not yard.swing_assisted, "Grabbing the beam takes over from the automatic push")
	yard.cancel_swing()

	# The bench is a seat, and lamps stand in sockets beside the trees and the bench.
	await t._fresh()
	world = t._world
	t._tool(Action.PLAYGROUND)
	t._stroke([Vector2(600, 350)])
	var field = world._features[0]
	var bench_at: Vector2 = field.to_global(field.Art.project(field.slot_pose("bench")))
	t._tool(Action.PERSON)
	t._stroke([bench_at])
	t._check(world._cargo.size() == 1 and world._cargo[0].play_slot == "bench" and not field.is_processing(), "A character put on the playground bench sits down")
	var sitter = world._cargo[0]
	t._tool(Action.PERSON)
	t._stroke([bench_at])
	t._check(world._cargo.size() == 1, "The bench seats one character")
	field.rotation = PI / 4
	field.refresh()
	t._check(is_equal_approx(sitter.rotation, -field.global_rotation), "A seated character stays upright when the playground turns")
	var seated_high := false
	for pose in world.world_state.read_payloads(): seated_high = seated_high or (pose.id == sitter.get_instance_id() and pose.height > 0.3)
	t._check(seated_high, "The bench lifts the character in the 3D view")
	field.rotation = 0.0
	field.refresh()
	var socket_hint_seen := false
	t._tool(Action.LAMP)
	var press: Vector2 = field.socket_transform(0).origin + Vector2(6, 4)
	t._mouse(true, t._screen(press))
	socket_hint_seen = field.socket_hint
	t._mouse(false, t._screen(press))
	t._check(socket_hint_seen and not field.socket_hint, "Socket rings show while a lamp is placed and vanish afterwards")
	var lamps: Array = world._features.filter(func(feature): return feature.kind == "lamp")
	t._check(lamps.size() == 1 and lamps[0].host == field and lamps[0].socket == 0 and lamps[0].position.distance_to(field.socket_transform(0).origin) < 0.01, "A lamp put near a socket stands in it")
	t._tool(Action.LAMP)
	t._stroke([field.socket_transform(0).origin])
	t._check(world._features.filter(func(feature): return feature.kind == "lamp").size() == 1, "An occupied socket takes no second lamp")
	t._tool(Action.LAMP)
	t._stroke([field.to_global(Vector2(-124, 24))])
	t._check(world._features.filter(func(feature): return feature.kind == "lamp").size() == 1, "Elsewhere on the playground a lamp is still refused")
	for socket in [1, 2]:
		t._tool(Action.LAMP)
		t._stroke([field.socket_transform(socket).origin])
	lamps = world._features.filter(func(feature): return feature.kind == "lamp")
	t._check(lamps.size() == 3 and lamps.all(func(lamp): return lamp.host == field), "All three sockets can hold a lamp")
	var anchored := true
	var before_move: Transform2D = field.transform
	t._stroke([field.to_global(Vector2(-124, 24)), field.to_global(Vector2(-124, 24)) + Vector2(160, 30)])
	for lamp in lamps: anchored = anchored and lamp.transform.is_equal_approx(field.socket_transform(lamp.socket))
	t._check(field.transform != before_move and anchored, "Moving the playground carries its lamps")
	field.rotation += PI / 4
	field.refresh()
	anchored = true
	for lamp in lamps: anchored = anchored and lamp.transform.is_equal_approx(field.socket_transform(lamp.socket))
	t._check(anchored, "Turning the playground turns its lamps around it")
	var snapshot := Main.WorldStore.capture(world)
	var lamp_records: Array = snapshot.features.filter(func(record): return record.kind == "lamp")
	t._check(Main.WorldStore.validate(snapshot) and lamp_records.all(func(record): return record.has("host")), "A save with lamps in sockets validates")
	var twin: Dictionary = snapshot.duplicate(true)
	for record in twin.features:
		if record.kind == "lamp": record.socket = 0
	t._check(not Main.WorldStore.validate(twin), "A save rejects two lamps in one socket")
	twin = snapshot.duplicate(true)
	var lamp_index := -1
	for i in twin.features.size():
		if twin.features[i].kind == "lamp" and lamp_index < 0: lamp_index = i
	for record in twin.features:
		if record.kind == "lamp": record.host = lamp_index
	t._check(not Main.WorldStore.validate(twin), "A save rejects a lamp whose host is not a playground")
	var older: Dictionary = snapshot.duplicate(true)
	older.version = 31
	for record in older.features:
		record.erase("host")
		record.erase("socket")
	t._check(Main.WorldStore.validate(Main.WorldStore._upgrade(older)), "Version 31 worlds migrate with plain lamps")
	await t._fresh()
	world = t._world
	Main.WorldStore.restore(world, snapshot)
	field = world._features.filter(func(feature): return feature.kind == "playground")[0]
	lamps = world._features.filter(func(feature): return feature.kind == "lamp")
	t._check(lamps.size() == 3 and lamps.all(func(lamp): return lamp.host == field and lamp.socket >= 0), "Reloading keeps the lamps in their sockets")
	var bin: Vector2 = world._screen_to_world(world._toolbar._remove.get_global_rect().get_center())
	var lamp_spots: Array = lamps.map(func(lamp): return lamp.position)
	t._stroke([field.to_global(Vector2(-124, 24)), bin])
	Support.settle_animations(t)
	var left := true
	for i in lamps.size(): left = left and lamps[i].host == null and lamps[i].socket == -1 and lamps[i].position.is_equal_approx(lamp_spots[i]) and lamps[i] in world._features
	t._check(field not in world._features and left, "Deleting the playground leaves its lamps standing as ordinary lamps")
	world._undo_last_track()
	Support.settle_animations(t)
	t._check(field in world._features and lamps.all(func(lamp): return lamp.host == field), "Undo restores the playground with its lamps in their sockets")

	# The carousel: a tap sets it turning, it slows down and stops, and a child
	# rides a seat around with it.
	await t._fresh()
	world = t._world
	t._tool(Action.PLAYGROUND)
	t._stroke([Vector2(600, 350)])
	var carousel = world._features[0]
	var hub: Vector2 = carousel.to_global(carousel.Art.CAROUSEL)
	t._check(carousel.Art.SLOTS.has(carousel.Art.CAROUSEL_SLOT), "The yard has a carousel with a seat")
	t._tap_world(hub)
	t._check(carousel.carousel_speed > 0.5 and carousel.held_part.is_empty(), "A tap sets the carousel turning")
	carousel.set_process(false)
	var turned: float = carousel.carousel_angle
	carousel.step(0.5)
	t._check(carousel.carousel_angle > turned and carousel.carousel_speed < 1.6, "The carousel turns and slows down")
	for i in 60: carousel.step(0.1)
	t._check(is_zero_approx(carousel.carousel_speed) and carousel.carousel_angle > turned, "The carousel comes to a slow stop")
	# Undo and redo restore the carousel angle and speed captured in the history snapshot, even
	# after the carousel has turned on from there (the play simulation's geometry comparison no
	# longer sees either, so this is the check that keeps them honest).
	carousel.carousel_angle = 1.25
	carousel.carousel_speed = 0.9
	t._tap_world(hub)
	t._check(is_equal_approx(carousel.carousel_speed, 1.6), "A tap on the turning carousel sets the tap speed")
	carousel.step(0.5)
	t._check(not is_equal_approx(carousel.carousel_angle, 1.25), "The tapped carousel turns on from the tap")
	world._undo_last_track()
	Support.settle_animations(t)
	t._check(is_equal_approx(carousel.carousel_angle, 1.25) and is_equal_approx(carousel.carousel_speed, 0.9), "Undo restores the carousel angle and speed from before the tap")
	world._redo_last_action()
	Support.settle_animations(t)
	t._check(is_equal_approx(carousel.carousel_angle, 1.25) and is_equal_approx(carousel.carousel_speed, 1.6), "Redo restores the carousel angle and speed from the tap")
	carousel.step(0.5)
	# A drag turns it by hand.
	var grabbed: float = carousel.carousel_angle
	t._mouse(true, t._screen(hub))
	t._motion_world(hub + Vector2(20, 14))
	t._check(carousel.carousel_held and carousel.held_part == "carousel", "The child holds the carousel")
	t._check(is_equal_approx(carousel.carousel_angle, grabbed), "The platform does not jump on the first move")
	t._motion_world(hub + Vector2(20, -14))
	carousel.step(0.05)
	t._mouse(false, t._screen(hub + Vector2(20, -14)))
	t._check(not carousel.carousel_held and absf(carousel.carousel_speed) > 0.0, "Letting go leaves the carousel turning")
	t._check(not is_equal_approx(carousel.carousel_angle, grabbed), "The platform follows the hand")
	# A child rides a seat and turns with it.
	var seat: String = carousel.Art.CAROUSEL_SLOT
	var seat_at: Vector2 = carousel.to_global(carousel.Art.project(carousel.slot_pose(seat)))
	t._tool(Action.PERSON)
	t._stroke([seat_at])
	var turner = world._cargo[0]
	t._check(turner.play_slot == seat and absf(carousel.carousel_speed) > 0.0, "A child on a seat rides the carousel")
	var seat_before: Vector2 = turner.position
	carousel.step(0.4)
	t._check(turner.position != seat_before and turner.position.is_equal_approx(carousel.Art.project(carousel.slot_pose(seat))), "The child rides along with the seat")
	# The turn of the carousel is saved and restored.
	var carousel_saved := Main.WorldStore.capture(world)
	t._check(Main.WorldStore.validate(carousel_saved), "A save with a turning carousel validates")
	await t._fresh()
	world = t._world
	Main.WorldStore.restore(world, carousel_saved)
	var restored = world._features[0]
	t._check(is_equal_approx(restored.carousel_angle, carousel_saved.features[0].carousel), "Reloading keeps the carousel where it stood")
	# A turn into the negative half is a valid save and comes back the same way round.
	restored.carousel_angle = -0.5
	var negative := Main.WorldStore.capture(world)
	t._check(Main.WorldStore.validate(negative), "A save with a negative carousel turn validates")
	await t._fresh()
	world = t._world
	Main.WorldStore.restore(world, negative)
	t._check(is_equal_approx(world._features[0].carousel_angle, TAU - 0.5), "Reloading normalizes the turn of the carousel")

	# A figure that walks to the carousel seat by itself (the other places are
	# taken, so the seat is its goal) sets the carousel turning, rides
	# around with the seat, and after the ride it slows down by itself and
	# the figure stays seated.
	await t._fresh()
	world = t._world
	t._tool(Action.PLAYGROUND)
	t._stroke([Vector2(900, 400)])
	t._tool(Action.COTTAGE)
	t._stroke([Vector2(300, 400)])
	var walk_park = world._features.filter(func(feature): return feature.kind == "playground")[0]
	var house = world._features.filter(func(feature): return feature.is_house())[0]
	var walker := Main.Cargo.new()
	walker.character_kind = "person"
	world._cargo_layer.add_child(walker)
	var walker_from: Vector2 = house.door_global() + Vector2(0, 40)
	walker.place(world._cargo_layer, world._cargo_layer.to_local(walker_from), false)
	world._cargo.append(walker)
	world._refresh_wishes()
	t._check(walker.wish == "playground", "A figure at the door wishes for the playground")
	for slot in ["tower", "bridge", "slide", "swing", "bench"]:
		var filler := Main.Cargo.new()
		filler.character_kind = "person"
		world._cargo_layer.add_child(filler)
		world._cargo.append(filler)
		walk_park.attach(filler, slot)
	var seat_point: Vector2 = walk_park.to_global(walk_park.Art.project(walk_park.slot_pose(walk_park.Art.CAROUSEL_SLOT)))
	var walks = world._walks
	walks.set_process(false)
	var entrance_point: Vector2 = walk_park.to_global(Vector2(0, 130))
	world._walkways.paths.append(PackedVector2Array([walker_from + Vector2(-20, 0), Vector2(walker_from.x + 200, walker_from.y), Vector2(walker_from.x + 200, entrance_point.y), entrance_point]))
	world._walkways.refresh()
	for i in 10: walks._process(0.5)
	t._check(walker.walk_goal.get("node") == walk_park and walker.walk_goal.get("slot") == walk_park.Art.CAROUSEL_SLOT, "The walking figure heads for the carousel seat")
	for i in 80:
		Support.advance_animations(t, 0.5)
		if walker.play_slot == walk_park.Art.CAROUSEL_SLOT: break
	t._check(walker.get_parent() == walk_park and walker.play_slot == walk_park.Art.CAROUSEL_SLOT, "The figure walks to the playground and occupies the carousel seat")
	walk_park.set_process(false)
	var walk_seat_before: Vector2 = walker.position
	var travelled := 0.0
	var previous_angle: float = walk_park.carousel_angle
	for i in 120:
		walk_park.step(0.05)
		travelled += absf(angle_difference(walk_park.carousel_angle, previous_angle))
		previous_angle = walk_park.carousel_angle
	t._check(travelled > 1.0, "A figure arriving by itself sets the carousel turning")
	t._check(walker.position != walk_seat_before and walker.position.is_equal_approx(walk_park.Art.project(walk_park.slot_pose(walk_park.Art.CAROUSEL_SLOT))), "The figure rides along with the turning seat")
	t._check(is_zero_approx(walk_park.carousel_speed), "After the ride the carousel slows down by itself and stops")
	t._check(walker.play_slot == walk_park.Art.CAROUSEL_SLOT and walker.get_parent() == walk_park and walker.position.is_equal_approx(walk_park.Art.project(walk_park.slot_pose(walk_park.Art.CAROUSEL_SLOT))), "The figure stays seated after the carousel stops")

	# Seating on a carousel that is already turning keeps its motion: the
	# direction and speed of a running spin survive; only a resting carousel
	# is set turning by the seat.
	await t._fresh()
	world = t._world
	t._tool(Action.PLAYGROUND)
	t._stroke([Vector2(600, 350)])
	var spin_park = world._features[0]
	spin_park.carousel_speed = -1.0
	var spin_seat_at: Vector2 = spin_park.to_global(spin_park.Art.project(spin_park.slot_pose(spin_park.Art.CAROUSEL_SLOT)))
	t._tool(Action.PERSON)
	t._stroke([spin_seat_at])
	spin_park.set_process(false)
	var spinner = world._cargo[0]
	t._check(spinner.play_slot == spin_park.Art.CAROUSEL_SLOT and is_equal_approx(spin_park.carousel_speed, -1.0), "Seating on a counter-turning carousel keeps its speed")
	var spin_angle_before: float = spin_park.carousel_angle
	spin_park.step(0.4)
	t._check(angle_difference(spin_angle_before, spin_park.carousel_angle) < -0.1, "The carousel keeps turning the way it was spinning")
	# While the carousel is held by hand, seating a figure does not kick it:
	# the hand keeps control of the motion until it lets go.
	await t._fresh()
	world = t._world
	t._tool(Action.PLAYGROUND)
	t._stroke([Vector2(600, 350)])
	var held_park = world._features[0]
	held_park.set_process(false)
	held_park.begin_carousel()
	var held_person := Main.Cargo.new()
	held_person.character_kind = "person"
	world._cargo_layer.add_child(held_person)
	world._cargo.append(held_person)
	held_park.attach(held_person, held_park.Art.CAROUSEL_SLOT)
	t._check(held_person.play_slot == held_park.Art.CAROUSEL_SLOT and held_park.carousel_speed == 0.0, "Seating under the holding hand does not start the carousel")
	held_park.cancel_play()
	# The static prefix (ground, trees, fixed toys) is replayed from recorded
	# triangles: every season and Christmas/lit combination must keep the exact
	# triangles direct drawing produces, while swing and carousel stay live.
	var BatchCanvas := preload("res://scripts/batch_canvas.gd")
	var prefix_exact := true
	var dynamic_live := true
	for season in ["winter", "spring", "summer", "autumn"]:
		for christmas in [false, true]:
			for lit in [false, true]:
				var direct_canvas := BatchCanvas.new(null)
				held_park.Art.draw(direct_canvas, season, 0.37, 1.1, christmas, lit)
				var direct: Array = direct_canvas.recorded()
				var prefix_canvas := BatchCanvas.new(null)
				held_park.Art.draw_static_prefix(prefix_canvas, season, christmas, lit)
				var prefix: Array = prefix_canvas.recorded()
				var again_canvas := BatchCanvas.new(null)
				held_park.Art.draw(again_canvas, season, -0.5, 2.9, christmas, lit)
				var again: Array = again_canvas.recorded()
				var count: int = prefix[0].size()
				prefix_exact = prefix_exact and direct[0].slice(0, count) == prefix[0] and again[0].slice(0, count) == prefix[0] \
					and direct[1].slice(0, count) == prefix[1] and again[1].slice(0, count) == prefix[1] \
					and direct[2].slice(0, prefix[2].size()) == prefix[2] and again[2].slice(0, prefix[2].size()) == prefix[2]
				dynamic_live = dynamic_live and direct != again
	t._check(prefix_exact, "Playground static prefix replays exact triangles in every season and Christmas state")
	t._check(dynamic_live, "Playground swing and carousel stay live under the recorded prefix")
	t._check(held_park.Art._static_prefixes.size() <= 16, "Playground static-prefix cache stays bounded by season and Christmas state")
