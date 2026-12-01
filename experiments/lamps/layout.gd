extends RefCounted
## Read-only lamp rows; distances are measured along the existing route.
const SPACING := 120.0

static func row(curve: Curve2D, from: float, to: float, side: float, margin := 36.0) -> Array:
	var result: Array = []
	var offset := clampf(from, 0, curve.get_baked_length())
	var end := clampf(to, 0, curve.get_baked_length())
	var direction := 1.0 if end >= offset else -1.0
	while (offset - end) * direction <= 0.01:
		var at := curve.sample_baked_with_rotation(offset)
		var outward := Vector2(-at.x.y, at.x.x) * side
		result.append({"position": at.origin + outward * margin, "outward": outward, "offset": offset})
		offset += SPACING * direction
	return result

static func clear(world, p: Vector2) -> bool:
	for object in world._features + world._stations:
		if object.has_method("bounds_rect") and object.bounds_rect().grow(12).has_point(object.to_local(p)): return false
	for crossing in world.world_state.road_crossings:
		if crossing.global_position.distance_to(p) < 70: return false
	return true

static func candidates(world, view) -> Array:
	var out: Array = []
	for id in view.infrastructure.road_curves.size():
		var curve: Curve2D = view.infrastructure.road_curves[id]
		for side in [-1.0, 1.0]:
			for entry in row(curve, 30, curve.get_baked_length() - 30, side):
				if view.infrastructure.road_height(id, entry.offset) > 0.01 or not clear(world, entry.position): continue
				entry.height = 0.0
				out.append(entry)
	for track in world._tracks:
		for entry in row(track.curve, 30, track.length() - 30, 1.0, 40):
			entry.position = track.to_global(entry.position)
			entry.outward = track.global_transform.basis_xform(entry.outward).normalized()
			if view.infrastructure.rail_height(track.get_instance_id(), entry.offset) > 0.01 or not clear(world, entry.position): continue
			entry.height = 0.0
			out.append(entry)
	# A repeatable spatial spread, independent of a variant's model creation.
	out.sort_custom(func(a, b): return a.position.x < b.position.x if not is_equal_approx(a.position.x, b.position.x) else a.position.y < b.position.y)
	var distinct: Array = []
	for entry in out:
		if distinct.any(func(other): return other.position.distance_to(entry.position) < 42): continue
		distinct.append(entry)
	return distinct

static func choose(entries: Array, count: int) -> Array:
	assert(entries.size() >= count, "Fixture needs enough supported lamp positions")
	var out: Array = []
	for i in count: out.append(entries[floori(float(i) * entries.size() / count)].duplicate())
	return out
