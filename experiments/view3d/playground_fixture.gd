extends RefCounted
## The same meadow extent in all variants, outside existing traffic corridors.
const Main := preload("res://scripts/main.gd")
const FOCUS := Vector2(3200, 850)
## The sites of the plot comparison, also used by the VI-B1 scenarios.
const SITES := [Vector2(2950, 450), Vector2(3450, 450), Vector2(2950, 850), Vector2(3450, 850), Vector2(2950, 1250), Vector2(3450, 1250)]


static func populate(world, count: int) -> void:
	populate_at(world, SITES.slice(0, count))


## Places playgrounds at explicit sites. Every one gets a child on the swing, the
## slide and the tower, and the swing is already pushed so it swings on its own.
static func populate_at(world, positions: Array) -> void:
	world._landscape.cells[Vector2i(82, 34)] = "meadow"
	for i in positions.size():
		var park := Main.Playground.new()
		park.world = world
		park.position = positions[i]
		world.add_child(park)
		world._features.append(park)
		assert(park.can_place(), "Benchmark playground must have a clear footprint")
		for slot in ["swing", "slide", "tower"]:
			var item := Main.Cargo.new()
			item.character_kind = "person"
			item.person_color = Main.TRAIN_COLORS[i % Main.TRAIN_COLORS.size()]
			world._cargo_layer.add_child(item)
			world._cargo.append(item)
			park.attach(item, slot)
		park.swing_speed = 1.2
		park.refresh()
	world._landscape.invalidate_clearance()
	world.world_state.notify_edited()
