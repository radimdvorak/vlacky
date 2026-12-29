extends RefCounted
## Finished worlds of the menu Nový svět: a layout draws a plan from the seed, the builder realises it by the rules
## of the game and the checklist decides whether the result may stand. Everything stays ordinary editable world
## content; nothing remembers that it came from here.
const Builder := preload("res://scripts/world_presets/builder.gd")
const Checklist := preload("res://scripts/world_presets/checklist.gd")
const HistoryState := preload("res://scripts/history_state.gd")
const LAYOUTS := {
	"village": preload("res://scripts/world_presets/village.gd"),
	"town": preload("res://scripts/world_presets/town.gd"),
	"waterside": preload("res://scripts/world_presets/waterside.gd"),
}
## Variants of one seed that may be tried.
const ATTEMPTS := 5
## The world that stands when every variant misses something. The tests prove that it is complete.
const FALLBACK_SEEDS := {"village": 1, "town": 1, "waterside": 1}


## Builds a settlement into `world`. `empty` is the history record of an empty world; it is applied before every
## attempt, so a refused variant leaves nothing behind. Returns the builder for its plan and its notes.
static func build(world, kind: String, seed_value: int, empty: Dictionary, attempts := ATTEMPTS) -> Builder:
	var discarded: Array[String] = []
	for variant in attempts:
		var before := _nodes(world)
		var builder := _attempt(world, kind, seed_value, variant, empty)
		builder.discarded = discarded
		if builder.failed.is_empty(): return builder
		discarded.append_array(builder.failed)
		# Drop the refused variant completely; nothing in the history refers to it.
		var after := _nodes(world)
		HistoryState.apply(world, empty)
		for node in after:
			if node not in before: node.queue_free()
	var before_fallback := _nodes(world)
	var fallback := _attempt(world, kind, FALLBACK_SEEDS[kind], 0, empty)
	fallback.discarded = discarded
	if not fallback.failed.is_empty():
		# Even the fallback is not complete: leave no half-built world behind for the caller to refuse.
		var after := _nodes(world)
		HistoryState.apply(world, empty)
		for node in after:
			if node not in before_fallback: node.queue_free()
	return fallback


static func _attempt(world, kind: String, seed_value: int, variant: int, empty: Dictionary) -> Builder:
	var plan = LAYOUTS[kind].plan(seed_value, variant)
	HistoryState.apply(world, empty.merged(plan.ground, true))
	var builder := Builder.new(world, plan)
	builder.build()
	builder.failed.append_array(Checklist.missing(world, kind))
	return builder


static func _nodes(world) -> Array:
	return world._cargo + world._tracks + world._trains + world._stations + world._switches + world._features + world._cars + world._boats
