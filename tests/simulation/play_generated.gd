extends RefCounted
## Seeded activity near a shore in the actual generated world. The generator creates no
## railway, roads or people, so add only a line of each and a few live toys by input.
const Main := preload("res://scripts/main.gd")
const Build := preload("res://tests/simulation/play_build.gd")
const Action := Main.Toolbar.Action


static func build(tree: SceneTree, world, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var lake: PackedVector2Array = world._streams.lakes[rng.randi_range(0, world._streams.lakes.size() - 1)]
	var center := Vector2.ZERO
	for point in lake: center += point
	center /= lake.size()
	var bank: Vector2 = lake[rng.randi_range(0, lake.size() - 1)]
	var away := (bank - center).normalized()
	var along := away.orthogonal()
	var rail_center := bank + away * 650.0
	var road_center := rail_center + away * 240.0
	await Build._stroke(tree, world, rng, Action.TRACK, [rail_center - along * 600, rail_center + along * 600])
	await Build._stroke(tree, world, rng, Action.ROAD, [road_center - along * 600, road_center + along * 600])
	await Build._stroke(tree, world, rng, Action.TRAIN, [rail_center - along * 220])
	await Build._stroke(tree, world, rng, Action.CAR, [road_center - along * 180])
	await Build._stroke(tree, world, rng, Action.CAR, [road_center + along * 230])
	await Build._stroke(tree, world, rng, Action.BOAT, [center])
	await Build._stroke(tree, world, rng, Action.COTTAGE, [road_center + away * 260])
	for side in [-1, 1]:
		await Build._stroke(tree, world, rng, Action.PERSON, [road_center + away * 180 + along * side * 180])
	if not world._trains.is_empty(): world._trains[0].honk()
	var result := Build._counts(world)
	result["shore"] = [bank.x, bank.y]
	return result
