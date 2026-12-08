extends RefCounted
## Cheap call counters read only by the simulation probe.
## Ordinary play increments a few integers and never reports them.

static var closest_offset := 0  ## Whole-curve nearest-point searches in traffic.
static var rail_walks := 0  ## Wagon/front positions walked through the rail graph.
static var rail_lookahead := 0  ## Route searches for a target ahead of a train.
static var junction_scans := 0  ## Searches for the next switch on a track.
## Road traffic search work (candidates looked at and exact geometry tests).
static var advance_calls := 0  ## Car updates.
static var car_queries := 0  ## Spacing queries ("is this pose clear of other cars").
static var car_candidates := 0  ## Cars looked at by those queries.
static var car_exact := 0  ## Capsule gaps actually computed for them.
static var turn_queries := 0  ## Reserved-turn checks of a turning car.
static var turn_exact := 0  ## Those that sampled the turn curve.
static var leader_visits := 0  ## Cars looked at while searching for the car in front.
static var crossing_visits := 0  ## Crossings and crossing blocks looked at.
static var crossing_exact := 0  ## Exact lane/rail geometry tests for them.


static func reset() -> void:
	closest_offset = 0
	rail_walks = 0
	rail_lookahead = 0
	junction_scans = 0
	advance_calls = 0
	car_queries = 0
	car_candidates = 0
	car_exact = 0
	turn_queries = 0
	turn_exact = 0
	leader_visits = 0
	crossing_visits = 0
	crossing_exact = 0


static func snapshot() -> Dictionary:
	return {"closest_offset": closest_offset, "rail_walks": rail_walks, "rail_lookahead": rail_lookahead, "junction_scans": junction_scans, "advance_calls": advance_calls, "car_queries": car_queries, "car_candidates": car_candidates, "car_exact": car_exact, "turn_queries": turn_queries, "turn_exact": turn_exact, "leader_visits": leader_visits, "crossing_visits": crossing_visits, "crossing_exact": crossing_exact}


## Puts every counter back to a `snapshot()`, so a query outside the traffic does not count as its work.
static func restore(counters: Dictionary) -> void:
	closest_offset = counters.closest_offset
	rail_walks = counters.rail_walks
	rail_lookahead = counters.rail_lookahead
	junction_scans = counters.junction_scans
	advance_calls = counters.advance_calls
	car_queries = counters.car_queries
	car_candidates = counters.car_candidates
	car_exact = counters.car_exact
	turn_queries = counters.turn_queries
	turn_exact = counters.turn_exact
	leader_visits = counters.leader_visits
	crossing_visits = counters.crossing_visits
	crossing_exact = counters.crossing_exact
