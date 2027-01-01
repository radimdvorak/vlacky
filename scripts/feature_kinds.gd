extends RefCounted
## Shared groups of feature kinds that several systems test with the same
## membership. Only groups proven identical at every call site belong here;
## lists that differ by even one kind (piers, playgrounds, houses) stay local
## to their callers, because their meaning differs. No dependencies: any script
## may preload this without risking a preload cycle.

## Paved road buildings whose rectangular BOUNDS / BLOCK is their footprint.
const ROAD_BUILDINGS := ["parking", "fuel", "depot", "bus_stop", "bus_terminal", "warehouse"]
## Road buildings plus the fenced yards: areas that keep rocks, streams and
## landscape decoration out.
const LANDSCAPE_BUILDINGS := ["parking", "fuel", "depot", "bus_stop", "bus_terminal", "warehouse", "playground", "garden", "observatory"]
## Bus stops of either size (flagged stops on a bus route).
const BUS_STOPS := ["bus_stop", "bus_terminal"]
