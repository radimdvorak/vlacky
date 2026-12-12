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

	# A figure that walks to the carousel by itself sets it turning and rides
	# along, like on the swing, instead of sitting on a carousel that barely
	# creeps and stops at once.
	await t._fresh()
	world = t._world
	t._tool(Action.PLAYGROUND)
	t._stroke([Vector2(900, 400)])
	t._tool(Action.COTTAGE)
	t._stroke([Vector2(300, 400)])
	var walk_park = world._features.filter(func(feature): return feature.kind == "playground")[0]
	var walk_house = world._features.filter(func(feature): return feature.is_house())[0]
	# Every other place taken, so the walking figure's goal is the carousel seat.
	for slot in ["tower", "bridge", "slide", "swing", "bench"]:
		var dummy := Main.Cargo.new()
		dummy.character_kind = "person"
		world._cargo_layer.add_child(dummy)
		world._cargo.append(dummy)
		walk_park.attach(dummy, slot)
	walk_park.set_process(false)
	var walker := Main.Cargo.new()
	walker.character_kind = "person"
	world._cargo_layer.add_child(walker)
	world._cargo.append(walker)
	var stand: Vector2 = walk_house.door_global() + Vector2(0, 40)
	walker.place(world._cargo_layer, world._cargo_layer.to_local(stand), false)
	walker.set_wish("playground")
	world._walks.set_process(false)
	var seat_point: Vector2 = walk_park.to_global(walk_park.Art.project(walk_park.slot_pose(walk_park.Art.CAROUSEL_SLOT)))
	world._walkways.paths.append(PackedVector2Array([stand + Vector2(-20, 0), Vector2(stand.x + 250, stand.y), Vector2(seat_point.x - 180, seat_point.y), seat_point]))
	world._walkways.refresh()
	t._check(world._walks.start(walker) and walker.walk_goal.get("node") == walk_park, "A figure with a wish sets off along the footpath to the playground")
	for i in 80:
		Support.advance_animations(t, 0.5)
		if walker.play_slot == walk_park.Art.CAROUSEL_SLOT: break
	t._check(walker.get_parent() == walk_park and walker.play_slot == walk_park.Art.CAROUSEL_SLOT, "The walking figure reaches the carousel seat")
	walk_park.set_process(false)
	var walk_start_angle: float = walk_park.carousel_angle
	for i in 24: walk_park.step(0.1)
	t._check(absf(angle_difference(walk_start_angle, walk_park.carousel_angle)) > 0.8, "The carousel turns clearly after the figure walked to it")
	t._check(walker.position.is_equal_approx(walk_park.Art.project(walk_park.slot_pose(walk_park.Art.CAROUSEL_SLOT))), "The walking rider rides along with the seat")
	walk_park.rotation = PI / 2
	walk_park.refresh()
	t._check(absf(walker.global_rotation) < 0.001 and walker.position.is_equal_approx(walk_park.Art.project(walk_park.slot_pose(walk_park.Art.CAROUSEL_SLOT))), "Turning the yard keeps the carousel rider upright at its seat")
	walk_park.rotation = 0.0
	walk_park.refresh()
	# Sitting down on a fast carousel does not brake it harder than the brake.
	walk_park.carousel_speed = 1.6
	walk_park.attach(walker, walk_park.Art.CAROUSEL_SLOT)
	t._check(walk_park.carousel_drive > 4.9, "Sitting down starts the gentle drive")
	for i in 10: walk_park.step(0.1)
	t._check(absf(walk_park.carousel_speed - (1.6 - walk_park.CAROUSEL_BRAKE)) < 0.002, "The drive never brakes: a fast carousel keeps slowing at the brake rate")
	# Once the drive runs out, the carousel brakes at the usual rate and
	# stops even though the rider stays seated.
	for i in 300:
		if walk_park.carousel_drive <= 0.0: break
		walk_park.step(0.05)
	t._check(walk_park.carousel_drive == 0.0, "The gentle drive runs out after a while")
	var brake_from: float = walk_park.carousel_speed
	for i in 20: walk_park.step(0.05)
	t._check(absf(walk_park.carousel_speed - maxf(0.0, brake_from - walk_park.CAROUSEL_BRAKE)) < 0.002, "After the drive the carousel slows at the brake rate")
	for i in 200:
		if is_zero_approx(walk_park.carousel_speed): break
		walk_park.step(0.1)
	t._check(is_zero_approx(walk_park.carousel_speed) and walker.play_slot == walk_park.Art.CAROUSEL_SLOT, "The carousel stops on its own while the rider stays seated")
	# Grabbing, dragging or tapping the carousel cancels the rider's drive.
	walk_park.attach(walker, walk_park.Art.CAROUSEL_SLOT)
	walk_park.begin_carousel()
	t._check(walk_park.carousel_drive == 0.0, "Grabbing the carousel takes over from the rider's drive")
	walk_park.drag_carousel(walk_park.to_global(walk_park.Art.CAROUSEL) + Vector2(20, -14))
	walk_park.step(0.05)
	walk_park.finish_carousel(false)
	t._check(walk_park.carousel_drive == 0.0, "Dragging the carousel with a rider leaves the drive off")
	walk_park.attach(walker, walk_park.Art.CAROUSEL_SLOT)
	walk_park.begin_carousel()
	walk_park.finish_carousel(true)
	for i in 30: walk_park.step(0.1)
	t._check(walk_park.carousel_speed > 0.0 and walk_park.carousel_speed < 0.7, "A tap with a rider just brakes, without the drive topping it up")
	# Taking the rider off the seat ends the drive at once; the carousel
	# then just brakes. (place() on the ground layer is how lifting and
	# walking off remove a rider.)
	walk_park.attach(walker, walk_park.Art.CAROUSEL_SLOT)
	for i in 5: walk_park.step(0.1)
	t._check(walk_park.carousel_drive > 0.0, "The drive is running with the rider aboard")
	var seat_global: Vector2 = walker.global_position
	walker.place(world._cargo_layer, world._cargo_layer.to_local(seat_global), false)
	t._check(walker.get_parent() == world._cargo_layer and walker.play_slot.is_empty() and walker.global_position.is_equal_approx(seat_global), "Taking the rider off puts it on the ground at the seat")
	walk_park.step(0.1)
	t._check(walk_park.carousel_drive == 0.0, "Leaving the seat ends the drive at once")
	for i in 200:
		if is_zero_approx(walk_park.carousel_speed): break
		walk_park.step(0.1)
	t._check(is_zero_approx(walk_park.carousel_speed), "Without a rider the carousel slows to a stop on its own")
