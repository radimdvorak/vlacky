extends RefCounted
## Road vehicle kinds shared by placement, simulation, persistence and views.
const TRUCK := "truck"
const ALL := ["car", "bus", TRUCK]
## Both use a 58 x 26 body and the same clearance, including a full load.
const LONG := ["bus", TRUCK]
const BED_SLOTS := [-19, -2]
const TRUCK_SPEED := 60.0
