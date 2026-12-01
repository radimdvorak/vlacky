extends RefCounted
## Plans a whole existing consist without changing its route or payload nodes.
const Train := preload("res://scripts/train.gd")


static func plan(world, source, point: Vector2, before: Dictionary, poses: Array) -> Dictionary:
	var result := {"valid": false, "reason": "missing", "poses": [], "blockers": [], "draw_art": false, "markers": false}
	for pose in poses:
		result.poses.append({"position": point + pose.origin - poses[0].origin, "rotation": pose.get_rotation(), "loco": result.poses.is_empty()})
	var nearest
	var offset := 0.0
	var best: float = world._screen_radius(world.TRAIN_SNAP_RADIUS)
	for track in world._tracks:
		var at: float = track.curve.get_closest_offset(track.to_local(point))
		var distance: float = track.to_global(track.curve.sample_baked(at)).distance_to(point)
		if distance <= best:
			best = distance
			nearest = track
			offset = at
	if nearest == null: return result
	result.reason = "short"
	var probe := Train.new()
	probe.network = world._network
	probe.setup(nearest, source.color, source.cars.size() - 1)
	var tangent: Vector2 = nearest.curve.sample_baked_with_rotation(offset).x
	var preferred: float = before.facing if nearest == before.track else (1.0 if tangent.dot(poses[0].x) >= 0 else -1.0)
	var others: Array = world._trains.filter(func(train): return train != source)
	var occupied: Array[Dictionary] = []
	for train in others: occupied.append(world._train_occupancy(train))
	for orientation in [preferred, -preferred]:
		probe._route_choices = {}
		probe.facing = orientation
		probe._car_spacing = source._car_spacing
		probe._min_head = probe.car_span() if not nearest.closed and orientation > 0 else 0.0
		probe._max_head = nearest.length() - probe.car_span() if not nearest.closed and orientation < 0 else nearest.length()
		probe._update_network_bounds()
		if probe._max_head < probe._min_head: continue
		if nearest.closed and nearest.length() < probe.car_span() + Train.CAR_SPACING: continue
		var direction: float = orientation
		if nearest == before.track:
			var shift: float = offset - before.head
			if nearest.closed: shift = wrapf(shift, -nearest.length() * 0.5, nearest.length() * 0.5)
			direction = signf(shift) if absf(shift) > 0.1 else before.direction
		probe.restore_parked(offset, orientation, direction, source._car_spacing)
		var station: Node2D
		for candidate in world._all_stations():
			var stop: float = candidate.stop_offset_for(probe)
			if stop < 0: continue
			var gap: float = absf(stop - probe._head)
			if nearest.closed: gap = minf(gap, nearest.length() - gap)
			if gap <= world._screen_radius(18):
				probe.park_at(stop)
				probe._dir = direction
				station = candidate
				break
		var tail: Dictionary = world._network.walk(nearest, probe._head, -probe.car_span() * orientation, probe._route_choices, true)
		if tail.overflow > 0.01 or probe.cars[0].global_position.distance_to(point) > world._screen_radius(world.TRAIN_SNAP_RADIUS): continue
		probe._place_cars()
		var footprint: Dictionary = world._train_occupancy(probe)
		var reason := ""
		for i in probe.cars.size():
			for j in range(i + 1, probe.cars.size()):
				if world._traffic._capsule_gap(probe.cars[i].global_position, probe.cars[i].global_rotation, probe.cars[j].global_position, probe.cars[j].global_rotation, 10, 10) < 34: reason = "short"
		for track in footprint:
			if occupied.filter(func(area): return area.has(track)).size() >= world.MAX_TRAINS_PER_TRACK: reason = "limit_track"
		if reason.is_empty() and not world._train_space_available(probe, occupied): reason = "occupied"
		# Different graph edges can still lie on top of each other in the scene.
		for car in probe.cars:
			for other in others:
				for vehicle in other.cars:
					if world._traffic._capsule_gap(car.global_position, car.global_rotation, vehicle.global_position, vehicle.global_rotation, 10, 10) < 34:
						if reason.is_empty(): reason = "occupied"
						if vehicle.global_position not in result.blockers: result.blockers.append(vehicle.global_position)
			for wagon in world._loose_wagons:
				if world._traffic._capsule_gap(car.global_position, car.global_rotation, wagon.global_position, wagon.global_rotation, 10, 10) < 34:
					if reason.is_empty(): reason = "occupied"
					if wagon.global_position not in result.blockers: result.blockers.append(wagon.global_position)
		if not reason.is_empty():
			result.reason = reason
			continue
		result.valid = true
		result.reason = ""
		result["motion"] = probe.capture_motion()
		result["station"] = station
		result.poses = probe.cars.map(func(car): return {"position": car.global_position, "rotation": car.global_rotation, "loco": car.is_loco})
		result.blockers.clear()
		break
	probe._wait_indicator.free()
	probe._horn.free()
	probe.free()
	return result
