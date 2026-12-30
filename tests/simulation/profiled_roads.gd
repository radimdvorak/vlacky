extends "res://scripts/roads.gd"
## Optional instrumentation, kept outside normal gameplay and benchmark exports.
var profile: Dictionary = {}


func _record_time(key: String, started: int) -> void:
	if not profile.has(key): profile[key] = {"us": 0, "calls": 0}
	profile[key].us += Time.get_ticks_usec() - started
	profile[key].calls += 1


func plan_stroke(raw: PackedVector2Array, start_end: Dictionary, end_end: Dictionary, closed: bool, riding_allowed := true, grid_aligned := false) -> Dictionary:
	var started := Time.get_ticks_usec()
	var result := super.plan_stroke(raw, start_end, end_end, closed, riding_allowed, grid_aligned)
	_record_time("plan", started)
	return result


func can_plan(pieces: Array) -> bool:
	var started := Time.get_ticks_usec()
	var result := super.can_plan(pieces)
	_record_time("can_plan", started)
	return result


func can_add(points: PackedVector2Array) -> bool:
	var started := Time.get_ticks_usec()
	var result := super.can_add(points)
	_record_time("can_add", started)
	return result


func prepare_network() -> void:
	var started := Time.get_ticks_usec()
	super.prepare_network()
	_record_time("network", started)


func refresh(rebuild_network := true, refresh_walkways := true, road_preview := false) -> void:
	var started := Time.get_ticks_usec()
	super.refresh(rebuild_network, refresh_walkways, road_preview)
	_record_time("refresh", started)


func _rebuild_crossings() -> void:
	var started := Time.get_ticks_usec()
	super._rebuild_crossings()
	_record_time("crossings", started)
