extends RefCounted
const Main := preload("res://scripts/main.gd")

static func populate(world) -> Dictionary:
	var history: bool = world.record_object_history
	world.record_object_history = false
	for y in 3:
		for x in 4:
			world._select_tool(Main.Toolbar.Action.ROCKS)
			world._begin_feature(Vector2(1320 + x * 130, 900 + y * 110))
			world._finish_feature()
			world._clear_press()
	world.record_object_history = history
	var rocks: Array = world._features.filter(func(feature): return feature.kind == "rocks")
	var boulders := 0
	for rock in rocks: boulders += rock.visible_stones().size()
	return {"rock_clusters": rocks.size(), "boulders": boulders}
