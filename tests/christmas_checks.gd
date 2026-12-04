extends RefCounted
## The Christmas button: offered only in winter in December, floats in once, glows
## when the mode is on, never overlaps the zoom plate or the FPS text, is hidden in
## Kino (the toolbar is hidden there), and a tap only switches the mode.

const Support := preload("res://tests/test_support.gd")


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

	world._set_christmas(saved_christmas)
	world.set_calendar_month(saved_month)
	world._set_season(saved_season)
	world._set_evening(saved_evening)
	await tree.process_frame
	Support.settle_animations(tree)
	await tree.process_frame
