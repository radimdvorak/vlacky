extends RefCounted
## The Christmas button: offered only in winter in December, floats in once, glows
## when the mode is on, never overlaps the zoom plate or the FPS text, is hidden in
## Kino (the toolbar is hidden there), and a tap only switches the mode.

const Support := preload("res://tests/test_support.gd")
const CharacterArt := preload("res://scripts/character_art.gd")
const ChristmasArt := preload("res://scripts/christmas_art.gd")


static func run(tree: SceneTree, world, check: Callable) -> void:
	var toolbar = world._toolbar
	var button = toolbar._christmas_button
	var actions: Dictionary = world.Toolbar.Action
	var saved_season: String = world._season
	var saved_evening: bool = world._evening
	var saved_christmas: bool = world._christmas
	var saved_month: int = world.world_state.calendar_month
	var saved_performance: bool = world.performance_info
	# Earlier checks leave the update panel open and the simulation paused; a paused world turns a tap into a resume.
	world._updater.panel.hide_panel()
	world.set_simulation_paused(false)

	world.set_calendar_month(12)
	world._set_season("summer")
	await tree.process_frame
	check.call(not world.christmas_offered() and not button.visible, "The Christmas button stays hidden in summer in December")

	world._set_season("winter")
	world.set_calendar_month(4)
	await tree.process_frame
	check.call(not world.christmas_offered() and not button.visible, "The Christmas button stays hidden in winter in April")

	world.set_calendar_month(12)
	await tree.process_frame
	check.call(world.christmas_offered() and button.visible, "Winter in December offers the Christmas button")
	check.call(not button.is_visible_in_tree() or button.modulate.a < 1.0, "The button floats in quietly instead of appearing at once")
	Support.advance_animations(tree, 2.0)
	await tree.process_frame
	check.call(is_equal_approx(button.modulate.a, 1.0) and button.position.is_equal_approx(toolbar._christmas_rest), "After the float-in the button rests in the top left corner")
	check.call(button.position.x < 40 * toolbar._ui_scale and button.position.y < 40 * toolbar._ui_scale, "The Christmas button sits in the top left corner")
	check.call(toolbar.contains(button.get_global_rect().get_center()), "A tap on the Christmas button is not passed through to the map")
	check.call(not button.selected and not world.christmas_active(), "The mode starts calm (off)")

	# The zoom plate and the FPS text move aside instead of covering the button.
	toolbar._zoom_control.present(1.0)
	world.set_performance_info(true, false)
	await tree.process_frame
	Support.settle_animations(tree)
	await tree.process_frame
	var rect: Rect2 = button.get_global_rect()
	if toolbar._zoom_control.is_visible_in_tree():
		check.call(not rect.intersects(toolbar._zoom_control.get_global_rect()), "The zoom plate does not cover the Christmas button")
	check.call(not rect.intersects(toolbar._performance_label.get_global_rect()), "The FPS text does not cover the Christmas button")
	toolbar._zoom_control.dismiss()
	world.set_performance_info(saved_performance, false)
	await tree.process_frame

	# A tap switches the mode and changes nothing else in the railway.
	var tracks: int = world._tracks.size()
	var cargo: int = world._cargo.size()
	var trains: int = world._trains.size()
	var features: int = world._features.size() if "_features" in world else 0
	Support.tap_button(tree, world, actions.CHRISTMAS, true)
	await tree.process_frame
	check.call(world._christmas and world.christmas_active() and button.selected, "Tapping the button switches the Christmas mode on and makes it glow")
	check.call(world._tracks.size() == tracks and world._cargo.size() == cargo and world._trains.size() == trains and ("_features" not in world or world._features.size() == features), "Switching the Christmas mode changes no tracks, cargo, features or trains")
	Support.tap_button(tree, world, actions.CHRISTMAS, true)
	await tree.process_frame
	check.call(not world._christmas and not world.christmas_active() and not button.selected, "A second tap switches the mode calmly off again")

	world._set_christmas(true)
	await tree.process_frame
	toolbar.visible = false
	await tree.process_frame
	check.call(not button.is_visible_in_tree(), "The Christmas button is hidden in Kino, where the toolbar is hidden")
	toolbar.visible = true
	await tree.process_frame
	check.call(button.is_visible_in_tree(), "The Christmas button returns when the toolbar returns")

	# Off in January keeps the choice but shows nothing; the button is not offered.
	world.set_calendar_month(1)
	await tree.process_frame
	check.call(not button.visible and world._christmas and not world.christmas_active(), "In January the button is hidden and the saved choice stays inactive")
	world.set_calendar_month(12)
	await tree.process_frame
	check.call(button.visible and world.christmas_active(), "Back in December the saved choice is shown again")

	await _winter_details(tree, world, check)
	world._set_christmas(saved_christmas)
	world.set_calendar_month(saved_month)
	world._set_season(saved_season)
	world._set_evening(saved_evening)
	await tree.process_frame
	Support.settle_animations(tree)
	await tree.process_frame


## Snowman, sleigh bells, chimney smoke and the cap look in 2D: each shows only while the
## Christmas mode shows now (winter, December, switched on), and a tap on the snowman only
## leans it and rings the bells.
static func _winter_details(tree: SceneTree, world, check: Callable) -> void:
	var actions: Dictionary = world.Toolbar.Action
	world.set_simulation_paused(false)
	world.set_calendar_month(12)
	world._set_season("winter")
	world._set_christmas(true)
	world._set_view_anchor(Vector2(850, 700), Vector2(640, 360), 1.0)
	await tree.process_frame
	var cottage = _place_feature(world, actions.COTTAGE, Vector2(700, 640))
	var playground = _place_feature(world, actions.PLAYGROUND, Vector2(1150, 900))
	check.call(cottage != null and playground != null, "The snowman checks place a cottage and a playground")
	if cottage == null or playground == null: return

	check.call(cottage.has_snowman() and playground.has_snowman(), "Winter in December puts a snowman beside a cottage and a playground")
	world._set_christmas(false)
	check.call(not cottage.has_snowman() and not playground.has_snowman(), "With the Christmas mode off there is no snowman")
	world._set_christmas(true)
	world.set_calendar_month(4)
	check.call(not cottage.has_snowman(), "A winter April shows no snowman")
	world.set_calendar_month(12)
	world._set_season("summer")
	check.call(not cottage.has_snowman(), "Summer shows no snowman even in December")
	world._set_season("winter")
	check.call(cottage.has_snowman(), "Back in winter December the snowman stands again")

	# A tap on the snowman's feet leans it and rings the bells once; a tap beside it does nothing.
	world._select_tool(actions.HAND)
	await tree.process_frame
	var bells: int = world._soundscape.chimes
	_tap(tree, world, world.get_canvas_transform() * cottage.to_global(cottage.snowman_local()))
	await tree.process_frame
	check.call(world._soundscape.chimes == bells + 1, "A tap on the snowman rings the sleigh bells once")
	Support.advance_animations(tree, 0.3)
	check.call(absf(cottage.snow_sway) > 0.01, "The snowman leans while it sways")
	Support.settle_animations(tree)
	await tree.process_frame
	check.call(is_zero_approx(cottage.snow_sway) and is_zero_approx(cottage.snow_hop), "The sway settles back upright")
	_tap(tree, world, world.get_canvas_transform() * cottage.to_global(cottage.snowman_local() + Vector2(0, 120)))
	await tree.process_frame
	check.call(world._soundscape.chimes == bells + 1 and is_zero_approx(cottage.snow_sway), "A tap away from the snowman rings nothing and leans nothing")

	# The bells: switching the mode on rings once, never while paused or when the mode does not show.
	world._set_christmas(false)
	world._toggle_christmas()
	check.call(world._christmas and world.christmas_active() and world._soundscape.chimes == bells + 2, "Switching the Christmas mode on rings the bells once")
	world.set_simulation_paused(true)
	world.ring_sleigh_bells(1.0)
	check.call(world._soundscape.chimes == bells + 2, "The bells stay silent while the simulation is paused")
	world.set_simulation_paused(false)
	world.set_calendar_month(4)
	world.ring_sleigh_bells(1.0)
	check.call(world._soundscape.chimes == bells + 2, "The bells stay silent outside the Christmas month")
	world.set_calendar_month(12)

	# A train that starts from a standstill sends its departure once; driving on sends nothing.
	var train: Node2D = preload("res://scripts/train.gd").new()
	var departures := [0]
	train.departed.connect(func() -> void: departures[0] += 1)
	train.set_stopped(false)
	train.set_stopped(true)
	train.set_stopped(false)
	train.set_stopped(false)
	check.call(departures[0] == 1, "A standing train that starts to move sends the departure exactly once")
	# The train never enters the tree, so _ready does not adopt its parts; free them too.
	train._wait_indicator.free()
	train._horn.free()
	train.free()

	# Occupied cottages puff slow white smoke on their own timer; an empty one stays cold.
	var item = preload("res://scripts/cargo.gd").new()
	item.character_kind = "person"
	world._cargo_layer.add_child(item)
	world._cargo.append(item)
	cottage.enter(item)
	var empty = _place_feature(world, actions.COTTAGE, Vector2(1000, 560))
	check.call(empty != null and cottage.resident() == item and empty.resident() == null, "A cottage with someone inside and an empty one exist for the smoke checks")
	var smoke = world._smoke
	smoke._process(2.0)
	check.call(smoke._chimney_timers.has(cottage.get_instance_id()) and not smoke._chimney_timers.has(empty.get_instance_id()), "Only the occupied cottage starts its chimney timer")
	var chimney_at: Vector2 = cottage.to_global(smoke.HouseArt.chimney_top(cottage.kind))
	var has_puff: bool = (
		smoke._clouds.any(func(cloud): return cloud["live"] and cloud["pos"].distance_to(chimney_at) < 50.0)
		if smoke.SmokeVariants.is_variant()
		else smoke._puffs.any(func(puff): return is_equal_approx(puff["life"], smoke.CHIMNEY_LIFE))
	)
	check.call(has_puff, "The occupied cottage sends a slow chimney puff")
	cottage.release_resident(false)
	smoke._process(0.1)
	check.call(not smoke._chimney_timers.has(cottage.get_instance_id()), "A cottage that empties stops its chimney smoke")

	# Cap look in 2D: a person gets the red cap only at Christmas; animals keep their look.
	var person_off := _colours("person", false)
	var person_on := _colours("person", true)
	check.call(not person_off.has(Color("c8322b")) and person_on.has(Color("c8322b")), "A person wears the red cap only in the Christmas mode")
	check.call(_colours("rabbit", false) == _colours("rabbit", true), "Animals keep the same drawing at Christmas")
	var snow := ColourCanvas.new()
	ChristmasArt.snowman(snow, Vector2.ZERO)
	check.call(snow.colours.has(Color("f4f8fb")), "The 2D snowman is drawn in snow colours")

	world._set_christmas(true)
	world._set_view_anchor(Vector2(440, 400), Vector2(640, 360), 1.0)
	world._select_tool(actions.HAND)
	await tree.process_frame
	Support.settle_animations(tree)


## Places one feature with the toolbar's own path on a free spot; returns it, or null.
static func _place_feature(world, action: int, spot: Vector2):
	var before: int = world._features.size()
	world._select_tool(action)
	world._begin_feature(spot)
	world._finish_feature()
	world._select_tool(world.Toolbar.Action.HAND)
	return world._features.back() if world._features.size() > before else null


## A press and release at one screen point, through the real input path.
static func _tap(tree: SceneTree, world, screen: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = screen
		event.pressed = pressed
		tree.root.push_input(event, true)


## The colours a character portrait is drawn with, at Christmas or not.
static func _colours(kind: String, christmas: bool) -> Array:
	var canvas := ColourCanvas.new()
	CharacterArt.draw_character(canvas, kind, Color("648fc0"), christmas)
	return canvas.colours


## A canvas that only records the colour of every shape it is asked to draw.
class ColourCanvas extends RefCounted:
	var colours: Array = []
	func draw_circle(_a = null, _b = null, colour = null, _c = null, _d = null, _e = null) -> void: colours.append(colour)
	func draw_colored_polygon(_a = null, colour = null, _b = null, _c = null) -> void: colours.append(colour)
	func draw_line(_a = null, _b = null, colour = null, _c = null, _d = null) -> void: colours.append(colour)
	func draw_polyline(_a = null, colour = null, _b = null, _c = null) -> void: colours.append(colour)
	func draw_arc(_a = null, _b = null, _c = null, _d = null, _e = null, colour = null, _f = null, _g = null) -> void: colours.append(colour)
	func draw_rect(_a = null, colour = null, _b = null, _c = null, _d = null) -> void: colours.append(colour)
	func draw_style_box(style = null, _rect = null) -> void: colours.append(style.bg_color)
