extends RefCounted
## Ground colours of the 3D landscape. The pastel 2D palette is tuned for a
## flat map; lit in 3D it reads as one bright plate. These are a step richer and
## darker (winter snow stays as it is) so meadow, forest floor and field differ.
const COLORS := {
	"spring": {"ground": "a8d08a", "forest": "8bbd70", "field": "c6d78f"},
	"summer": {"ground": "a3cc7c", "forest": "7fb363", "field": "cfbe78"},
	"autumn": {"ground": "c4b872", "forest": "ae9960", "field": "c4a15c"},
	"winter": {"ground": "e0e8e4", "forest": "d1dfd7", "field": "d8e0d7"}
}


static func ground(season: String) -> Color:
	return Color(COLORS[season].ground)


static func forest(season: String) -> Color:
	return Color(COLORS[season].forest)


static func field(season: String) -> Color:
	return Color(COLORS[season].field)
