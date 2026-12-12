extends "res://scripts/main.gd"
## VII-A benchmark-only Main variant for the walk probe "a7wish" mode.
## Times every `_refresh_wishes()` call (the 0.4 s rhythm in Main._process
## stays untouched) and, only while `wish_skip` is set (segment arm B),
## skips the production body. Both arms run this same derived class, so the
## only difference is the skipped body itself. Production code is not
## modified; this file exists only for the walk-probe APK.
var wish_skip := false
var wish_calls := 0
var wish_total_us := 0
var wish_last_us := 0
var wish_max_us := 0
## Time spent in `_refresh_wishes()` since the probe last read and reset it
## (one frame bucket, reset by walk_benchmark.gd after frame_post_draw).
var wish_frame_us := 0


func _refresh_wishes() -> void:
	wish_calls += 1
	var started := Time.get_ticks_usec()
	if not wish_skip:
		super._refresh_wishes()
	var spent := Time.get_ticks_usec() - started
	wish_total_us += spent
	wish_last_us = spent
	wish_max_us = maxi(wish_max_us, spent)
	wish_frame_us += spent
