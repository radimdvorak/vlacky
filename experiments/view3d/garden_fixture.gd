extends RefCounted
const Main := preload("res://scripts/main.gd")

static func populate(world, count: int) -> void:
	# All counts have the same terrain extent and camera, away from traffic.
	world._landscape.cells[Vector2i(82,34)] = "meadow"
	for i in count:
		var garden := Main.Garden.new()
		garden.world = world
		garden.position = Vector2(2950+(i%2)*500,450+floori(i/2.0)*400)
		world.add_child(garden)
		world._features.append(garden)
		assert(garden.can_place(),"Benchmark garden must have a clear footprint")
	world._landscape.invalidate_clearance()
	world.world_state.notify_edited()
