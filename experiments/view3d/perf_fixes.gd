extends RefCounted
## Benchmark-only switches of the rendering performance fixes, so one APK
## measures before and after. Production always runs with every fix on.
##   O1  2D figures skip their drawing while the 3D view culls the 2D world
##   O2  catalogue looks draw from a cached recipe (CharacterArt)
##   B1A playground 2D drawing is skipped while culled
##   B1B boat 2D drawing is skipped while culled
##   B1C rail crossing 2D drawing is skipped while culled
##   B1D waiting train indicator drawing is skipped while culled
##   B2B landscape preparation and 2D drawing pause while culled
## `--perf-fixes=` / request `perf_fixes`: "" (production), "0" (none), or a
## combination such as "O1+O2+B1A".

const Cargo := preload("res://scripts/cargo.gd")
const CharacterArt := preload("res://scripts/character_art.gd")
const PlaygroundArt := preload("res://scripts/playground_art.gd")
const BoatArt := preload("res://scripts/boat_art.gd")
const CrossingGeometry := preload("res://scripts/crossing_geometry.gd")
const TrainArt := preload("res://scripts/train_art.gd")
const Railside := preload("res://scripts/railside.gd")


## Applies a fix list; returns false for an unknown name (the run then stops).
## An empty list means production (every fix on), "0" or "NONE" turns them all off.
static func apply(text: String) -> bool:
	if text.strip_edges().is_empty():
		reset()
		return true
	var names := text.strip_edges().to_upper().replace(",", "+").split("+", false)
	var o1 := false
	var o2 := false
	var b1a := false
	var b1b := false
	var b1c := false
	var b1d := false
	var b2b := false
	for name in names:
		match name:
			"0", "NONE": pass
			"O1": o1 = true
			"O2": o2 = true
			"B1A": b1a = true
			"B1B": b1b = true
			"B1C": b1c = true
			"B1D": b1d = true
			"B2B": b2b = true
			_: return false
	Cargo.skip_culled_figures = o1
	CharacterArt.cached_looks = o2
	PlaygroundArt.skip_culled_draws = b1a
	BoatArt.skip_culled_draws = b1b
	CrossingGeometry.skip_culled_draws = b1c
	TrainArt.skip_culled_wait_indicator = b1d
	Railside.skip_culled_preparation = b2b
	return true


static func reset() -> void:
	Cargo.skip_culled_figures = true
	CharacterArt.cached_looks = true
	PlaygroundArt.skip_culled_draws = true
	BoatArt.skip_culled_draws = true
	CrossingGeometry.skip_culled_draws = true
	TrainArt.skip_culled_wait_indicator = true
	Railside.skip_culled_preparation = true


static func label() -> String:
	var parts: PackedStringArray = []
	if Cargo.skip_culled_figures: parts.append("O1")
	if CharacterArt.cached_looks: parts.append("O2")
	if PlaygroundArt.skip_culled_draws: parts.append("B1A")
	if BoatArt.skip_culled_draws: parts.append("B1B")
	if CrossingGeometry.skip_culled_draws: parts.append("B1C")
	if TrainArt.skip_culled_wait_indicator: parts.append("B1D")
	if Railside.skip_culled_preparation: parts.append("B2B")
	return "+".join(parts) if not parts.is_empty() else "0"
