extends RefCounted
## Painted edge of the railway: pebbles that spilled out of the gravel bed, irregular tufts
## of grass and the odd small flower along the track. One generator for both views: the
## 2D map and the 3D scenery call `build_for()` with the same world geometry and get the
## same list of decorations (position, size, colour), so a decoration stands on the same spot
## in both. The track lines are the baked curves in world units, the obstacles come from one
## shared index (`Blockers`).
##
## Placement depends only on where a spot is in the world (not on the order of the tracks
## or on the rest of the world), so moving a track elsewhere never reshuffles a verge.
##
## `style`: 0 = the plain look (nothing is added), 1 = A, calm and sparse, 2 = B, richer,
## 3 = B-lite, B with fewer, smaller flowers and pebbles that never close into a border of
## flowers around a bend. 3 is the default since the B-lite approval.


const BED_HALF := 19.0
const CELL := 48.0

enum { PEBBLE, TUFT, FLOWER }
## Fields of one decoration, as an Array: kind, position, size, angle, colour, dryness (tufts)
## or petal sprite (flowers: 0 white, 1 pink, 2 yellow, 3 fallen leaf), the id of the track it
## belongs to and the arc-length offset along it.
enum { KIND, AT, SIZE, ANGLE, COLOUR, EXTRA, TRACK, OFFSET }

static var style := 3
## Benchmark A/B and test counters for deferred 2D landscape preparation/drawing (B2B).
## Kept in this RefCounted script so Node scripts hold no static graph alive at exit.
static var skip_culled_preparation := true
static var skipped_preparations := 0
static var prepared_passes := 0
static var skipped_draws := 0
static var drawn := 0

const STYLES := {
	1: {"step": 24.0, "pebble": 0.55, "pebble_more": 0.25, "pebble_reach": 4.5, "pebble_size": [1.5, 2.4], "stone": 0.0,
		"tuft": 0.30, "tuft_reach": [23.0, 29.0], "tuft_size": [0.9, 1.15], "pair": 0.0, "dry": 0.0,
		"flower": 0.05, "flower_reach": [24.0, 30.0], "cluster": 1, "spring": 1.6, "flower_gap": 0.0, "bend_limit": 9.0, "blades": 3},
	2: {"step": 15.0, "pebble": 0.80, "pebble_more": 0.55, "pebble_reach": 9.0, "pebble_size": [1.3, 3.0], "stone": 0.08,
		"tuft": 0.70, "tuft_reach": [21.0, 33.0], "tuft_size": [0.8, 1.45], "pair": 0.25, "dry": 0.35,
		"flower": 0.20, "flower_reach": [23.0, 33.0], "cluster": 3, "spring": 1.6, "flower_gap": 0.0, "bend_limit": 9.0, "blades": 3},
	3: {"step": 15.0, "pebble": 0.68, "pebble_more": 0.38, "pebble_reach": 8.0, "pebble_size": [1.1, 2.3], "stone": 0.0, "blades": 2,
		"tuft": 0.70, "tuft_reach": [21.0, 33.0], "tuft_size": [0.8, 1.45], "pair": 0.25, "dry": 0.35,
		"flower": 0.12, "flower_reach": [23.0, 33.0], "cluster": 2, "spring": 1.25, "flower_gap": 40.0, "bend_limit": 0.10},
}

const PEBBLE_COLOURS := {
	"summer": ["d8cdb2", "c3b9a0", "a9a396", "d6cbb0", "b9ad92"],
	"spring": ["d8cdb2", "c3b9a0", "a9a396", "d6cbb0", "b9ad92"],
	"autumn": ["d6c7a6", "bdb092", "a39c8c", "e0d4b8", "b8a684"],
	"winter": ["eef2f4", "dfe6ea", "c9d0d3", "b7bec2", "f6f8f9"],
}
## On snow the calm style uses mid greys: a little darker than the snow, never black specks.
const WINTER_SOFT := ["b9c2c6", "a8b2b7", "c6ced2", "9aa5ab"]
const FLOWER_COLOURS := [Color.WHITE, Color("ffa3c4"), Color("ffd23f")]
const LEAF_COLOURS := [Color("d9792b"), Color("c25a2a"), Color("e0b23c")]


static func enabled() -> bool:
	return style > 0
