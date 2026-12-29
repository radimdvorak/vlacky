extends RefCounted
## Finished worlds of the menu Nový svět: a layout draws a plan from the seed, the builder realises it by the rules
## of the game. Everything stays ordinary editable world content; nothing remembers that it came from here.
const Builder := preload("res://scripts/world_presets/builder.gd")
const HistoryState := preload("res://scripts/history_state.gd")
const LAYOUTS := {
	"village": preload("res://scripts/world_presets/village.gd"),
	"town": preload("res://scripts/world_presets/town.gd"),
	"waterside": preload("res://scripts/world_presets/waterside.gd"),
}
## Variants of one seed that may be tried before the last one is accepted as it is.
const ATTEMPTS := 6


## Builds a settlement into `world`. `empty` is the history record of an empty world; it is applied before every
## attempt, so a refused variant leaves nothing behind. Returns the builder for its plan and its notes.
static func build(world, kind: String, seed_value: int, empty: Dictionary) -> Builder:
	var builder: Builder
	var discarded: Array[String] = []
	for attempt in ATTEMPTS:
		var before := _nodes(world)
		var plan = LAYOUTS[kind].plan(seed_value, attempt)
		HistoryState.apply(world, empty.merged(plan.ground, true))
		builder = Builder.new(world, plan)
		builder.build()
		builder.discarded = discarded
		if builder.failed.is_empty() or attempt == ATTEMPTS - 1: break
		discarded.append_array(builder.failed)
		# Drop the refused variant completely; nothing in the history refers to it.
		var after := _nodes(world)
		HistoryState.apply(world, empty)
		for node in after:
			if node not in before: node.queue_free()
	return builder


static func _nodes(world) -> Array:
	return world._cargo + world._tracks + world._trains + world._stations + world._switches + world._features + world._cars + world._boats
