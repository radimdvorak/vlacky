extends RefCounted
## Benchmark-only switches of the rendering performance fixes, so one APK
## measures before and after. `reset()` is the production default: the accepted
## fixes are on; the VI-B2 smoke candidates stay off until A7 decides them.
##   O1  2D figures skip their drawing while the 3D view culls the 2D world
##   O2  catalogue looks draw from a cached recipe (CharacterArt)
##   B1A playground 2D drawing is skipped while culled
##   B1B boat 2D drawing is skipped while culled
##   B1C rail crossing 2D drawing is skipped while culled
##   B1D waiting train indicator drawing is skipped while culled
##   B2B landscape preparation and 2D drawing pause while culled
##   K1DRAW 2D smoke drawing is skipped while culled (VI-B2 candidate B)
##   K1UPD  also the smoke spawning/covered/ageing is skipped (candidate C)
##   K1REBUILD also the active smoke sources are preheated on return (candidate D)
## `--perf-fixes=` / request `perf_fixes`: "" (production), "0" (none), or a
## combination such as "O1+O2+B1A+K1DRAW+K1UPD".

const Cargo := preload("res://scripts/cargo.gd")
const CharacterArt := preload("res://scripts/character_art.gd")
const PlaygroundArt := preload("res://scripts/playground_art.gd")
const BoatArt := preload("res://scripts/boat_art.gd")
const CrossingGeometry := preload("res://scripts/crossing_geometry.gd")
const TrainArt := preload("res://scripts/train_art.gd")
const Railside := preload("res://scripts/railside.gd")
const Smoke := preload("res://scripts/smoke.gd")


## Applies a fix list; returns false for an unknown name (the run then stops).
## An empty list means the production defaults, "0" or "NONE" turns them all off.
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
	var k1draw := false
	var k1upd := false
	var k1rebuild := false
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
			"K1DRAW": k1draw = true
			"K1UPD": k1upd = true
			"K1REBUILD": k1rebuild = true
			_: return false
	Cargo.skip_culled_figures = o1
	CharacterArt.cached_looks = o2
	PlaygroundArt.skip_culled_draws = b1a
	BoatArt.skip_culled_draws = b1b
	CrossingGeometry.skip_culled_draws = b1c
	TrainArt.skip_culled_wait_indicator = b1d
	Railside.skip_culled_preparation = b2b
	Smoke.skip_culled_draws = k1draw
	Smoke.skip_culled_updates = k1upd
	Smoke.rebuild_after_cull = k1rebuild
	return true


static func reset() -> void:
	Cargo.skip_culled_figures = true
	CharacterArt.cached_looks = true
	PlaygroundArt.skip_culled_draws = true
	BoatArt.skip_culled_draws = true
	CrossingGeometry.skip_culled_draws = true
	TrainArt.skip_culled_wait_indicator = true
	Railside.skip_culled_preparation = true
	Smoke.skip_culled_draws = false
	Smoke.skip_culled_updates = false
	Smoke.rebuild_after_cull = false


static func label() -> String:
	var parts: PackedStringArray = []
	if Cargo.skip_culled_figures: parts.append("O1")
	if CharacterArt.cached_looks: parts.append("O2")
	if PlaygroundArt.skip_culled_draws: parts.append("B1A")
	if BoatArt.skip_culled_draws: parts.append("B1B")
	if CrossingGeometry.skip_culled_draws: parts.append("B1C")
	if TrainArt.skip_culled_wait_indicator: parts.append("B1D")
	if Railside.skip_culled_preparation: parts.append("B2B")
	if Smoke.skip_culled_draws: parts.append("K1DRAW")
	if Smoke.skip_culled_updates: parts.append("K1UPD")
	if Smoke.rebuild_after_cull: parts.append("K1REBUILD")
	return "+".join(parts) if not parts.is_empty() else "0"
