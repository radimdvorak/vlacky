extends RefCounted
const Main := preload("res://scripts/main.gd")
const BED_SLOTS := ["bed_a", "bed_b"]
## The sites of the plot comparison, also used by the VI-B1 scenarios.
const SITES := [Vector2(2950, 450), Vector2(3450, 450), Vector2(2950, 850), Vector2(3450, 850), Vector2(2950, 1250), Vector2(3450, 1250)]


static func populate(world, count: int) -> void:
	populate_at(world, SITES.slice(0, count))


## Places gardens at explicit sites. With `water` on, a child stands at every bed
## and waters it, so the garden is visibly alive instead of only growing.
static func populate_at(world, positions: Array, water := false) -> void:
	# All counts have the same terrain extent and camera, away from traffic.
	world._landscape.cells[Vector2i(82,34)] = "meadow"
	for i in positions.size():
		var garden := Main.Garden.new()
		garden.world = world
		garden.position = positions[i]
		world.add_child(garden)
		world._features.append(garden)
		assert(garden.can_place(),"Benchmark garden must have a clear footprint")
		if not water: continue
		for slot in BED_SLOTS:
			var item := Main.Cargo.new()
			item.character_kind = "person"
			item.person_color = Main.TRAIN_COLORS[(i * 2 + BED_SLOTS.find(slot)) % Main.TRAIN_COLORS.size()]
			world._cargo_layer.add_child(item)
			world._cargo.append(item)
			garden.attach(item, slot)
	world._landscape.invalidate_clearance()
	world.world_state.notify_edited()
