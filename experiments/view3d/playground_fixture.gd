extends RefCounted
## The same meadow extent in all variants, outside existing traffic corridors.
const Main := preload("res://scripts/main.gd")
const FOCUS := Vector2(3200, 850)

static func populate(world, count: int) -> void:
	world._landscape.cells[Vector2i(82, 34)] = "meadow"
	for i in count:
		var park := Main.Playground.new()
		park.world = world
		park.position = Vector2(2950 + (i % 2) * 500, 450 + floori(i / 2.0) * 400)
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
