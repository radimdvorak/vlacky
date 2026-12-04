extends RefCounted
## Extra objects for the Christmas comparison on top of the gameplay fixture: one
## playground with children and one bus terminal (točna). Both are placed with the
## toolbar's own feature path on the first free spot, so the rules of the real game
## decide the place; the counts report what was really placed.
const Main := preload("res://scripts/main.gd")

const PLAYGROUND_SPOTS := [Vector2(1000, 1330), Vector2(1150, 1330), Vector2(1300, 1330), Vector2(1450, 1330), Vector2(1600, 1330),
	Vector2(1750, 1330), Vector2(1900, 1330), Vector2(2050, 1330), Vector2(2200, 1330), Vector2(1000, 1450), Vector2(1200, 1450),
	Vector2(1400, 1450), Vector2(1600, 1450), Vector2(1800, 1450), Vector2(2000, 1450), Vector2(2200, 1450), Vector2(1100, 1580),
	Vector2(1400, 1580), Vector2(1700, 1580), Vector2(2000, 1580)]
const TERMINAL_SPOTS := [Vector2(2440, 390), Vector2(2440, 1254), Vector2(130, 1254), Vector2(130, 390)]

static func populate(world) -> Dictionary:
	var history: bool = world.record_object_history
	world.record_object_history = false
	var playgrounds := _place_first(world, Main.Toolbar.Action.PLAYGROUND, PLAYGROUND_SPOTS)
	var terminals := _place_first(world, Main.Toolbar.Action.BUS_TERMINAL, TERMINAL_SPOTS)
	var playground_children := 0
	for park in world._features.filter(func(feature): return feature.kind == "playground"):
		for slot in ["swing", "slide", "tower"]:
			var item := Main.Cargo.new()
			item.character_kind = "person"
			item.person_color = Main.TRAIN_COLORS[playground_children % Main.TRAIN_COLORS.size()]
			world._cargo_layer.add_child(item)
			world._cargo.append(item)
			park.attach(item, slot)
			playground_children += 1
		park.swing_speed = 1.2
		park.refresh()
	# Three houses with someone inside, so the smoke of their chimneys and the caps are really measured.
	var occupied := 0
	for house in world._features.filter(func(feature): return feature.kind in ["cottage", "townhouse", "farm"]):
		if occupied >= 3: break
		var item := Main.Cargo.new()
		item.character_kind = "person"
		item.person_color = Main.TRAIN_COLORS[occupied % Main.TRAIN_COLORS.size()]
		world._cargo_layer.add_child(item)
		world._cargo.append(item)
		house.enter(item)
		occupied += 1
	world.record_object_history = history
	world._landscape.invalidate_clearance()
	world.world_state.notify_edited()
	world._select_tool(Main.Toolbar.Action.HAND)
	return {"playgrounds": playgrounds, "bus_terminals": terminals, "playground_children": playground_children,
		"stations": world._stations.size(), "houses": world._features.filter(func(feature): return feature.kind in ["cottage", "townhouse", "farm"]).size(), "occupied_houses": occupied}


## Tries the spots in order and keeps the first one the game accepts; returns 1 or 0.
static func _place_first(world, action: int, spots: Array) -> int:
	for spot in spots:
		var before: int = world._features.size()
		world._select_tool(action)
		world._begin_feature(spot)
		world._finish_feature()
		if world._features.size() > before:
			world._select_tool(Main.Toolbar.Action.HAND)
			return 1
		# A rejected drop leaves its preview behind; remove it before the next try.
		if is_instance_valid(world._feature_preview):
			world._feature_preview.queue_free()
		world._feature_preview = null
	world._select_tool(Main.Toolbar.Action.HAND)
	return 0
