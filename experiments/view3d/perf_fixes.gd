extends RefCounted
## Benchmark-only switches of the Character Art III performance fixes, so one APK
## measures before and after. Production always runs with every fix on.
##   O1  2D figures skip their drawing while the 3D view culls the 2D world
##   O2  catalogue looks draw from a cached recipe (CharacterArt)
## `--perf-fixes=` / request `perf_fixes`: "" (production), "0" (none), "O1", "O2" or "O1+O2".

const Cargo := preload("res://scripts/cargo.gd")
const CharacterArt := preload("res://scripts/character_art.gd")


## Applies a fix list; returns false for an unknown name (the run then stops).
## An empty list means production (every fix on), "0" or "NONE" turns them all off.
static func apply(text: String) -> bool:
	if text.strip_edges().is_empty():
		reset()
		return true
	var names := text.strip_edges().to_upper().replace(",", "+").split("+", false)
	var o1 := false
	var o2 := false
	for name in names:
		match name:
			"0", "NONE": pass
			"O1": o1 = true
			"O2": o2 = true
			_: return false
	Cargo.skip_culled_figures = o1
	CharacterArt.cached_looks = o2
	return true


static func reset() -> void:
	Cargo.skip_culled_figures = true
	CharacterArt.cached_looks = true


static func label() -> String:
	var parts: PackedStringArray = []
	if Cargo.skip_culled_figures: parts.append("O1")
	if CharacterArt.cached_looks: parts.append("O2")
	return "+".join(parts) if not parts.is_empty() else "0"
