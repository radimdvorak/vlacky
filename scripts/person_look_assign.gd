extends RefCounted
## Production look assignment, old-world migration and the A/B reference switch
## (Character Art III). The look index points into the append-only catalogue in
## `PersonLooks`; only the index is saved, never a seed.
##
## New people draw a look from the world counter `look_counter`, so the result
## does not depend on the global RNG, the order of drawing or the 3D cache.
## Old records without `look` get a stable index from `migrate_look_v1`, a pure
## function of the saved record and its index in the saved cargo array.
## `reference_only` is presentation-only for A/B captures: every person is shown
## as look 0 in 2D and 3D while the stored look stays untouched. It is the only
## remaining Character Art III display switch; production draws the catalogue (D).
## The benchmark and the 3D experiment select C with `--character-reference` or
## `--character-variant=C`, the Android benchmark reads its request JSON; the game
## itself never reads the command line. The removed diagnostic variants (E<n>, EP,
## F, G, GA, L<k>, D0) are reproducible from revision f460d25.

const Looks := preload("res://scripts/person_looks.gd")

## Set by `apply_cli` (`--character-reference`) or by a capture tool; never saved.
static var reference_only := false
## Increases when the C/D display mode changes so caches can drop person meshes.
static var variant_serial := 0


## The look used for drawing: the real saved index, or 0 in reference mode.
static func display_look(index: int) -> int:
	return 0 if reference_only else Looks.normalize(index)


## The effective presentation mode: C (reference, every person look 0) or D (catalogue).
static func variant() -> String:
	return "C" if reference_only else "D"


## Applies a presentation mode; only C and D remain, "reference" is an alias for C.
## Returns false for a removed or unknown name and keeps the current mode.
static func set_variant(text: String) -> bool:
	var name := text.strip_edges().to_upper()
	if name == "REFERENCE": name = "C"
	if name not in ["C", "D"]: return false
	var reference := name == "C"
	# Applying the same mode twice (benchmark and experiment) keeps the caches.
	if reference == reference_only: return true
	reference_only = reference
	variant_serial += 1
	return true


## Back to production D (tests and tools restore it after a capture).
static func reset_variant() -> void:
	if not reference_only: return
	reference_only = false
	variant_serial += 1


## Benchmark and 3D experiment arguments only; the game itself never calls this.
## Returns false when `--character-variant=` names a removed or unknown variant.
static func apply_cli(arguments: PackedStringArray) -> bool:
	# Validate every argument first: a bad value leaves the current mode untouched.
	var requested: Array = []
	for argument in arguments:
		if argument.begins_with("--character-variant="):
			var value := argument.trim_prefix("--character-variant=")
			if not _known_variant(value): return false
			requested.append(value)
	if "--character-reference" in arguments: set_variant("C")
	for value in requested: set_variant(value)
	return true


static func _known_variant(text: String) -> bool:
	var name := text.strip_edges().to_upper()
	return name in ["C", "D", "REFERENCE"]


## The next catalogue look for a newly created figure; advances the world counter.
static func next_look(world) -> int:
	var look := Looks.look_for_seed_v1(world.look_counter)
	world.look_counter += 1
	return look


## Assigns a fresh look only to people; animals and crates do not consume the counter.
static func assign_new(world, item) -> void:
	if item.character_kind == "person":
		item.look = next_look(world)


## A saved value is trusted only as a whole integer inside the catalogue; any other
## value becomes look 0, so a damaged save never rejects the whole world. The range
## is checked in float before the int conversion: JSON numbers are floats and a huge
## 1e20 would otherwise overflow differently on x86 and ARM.
static func saved_look(value) -> int:
	match typeof(value):
		TYPE_INT:
			var whole: int = value
			return whole if whole >= 0 and whole < Looks.count() else 0
		TYPE_FLOAT:
			var number: float = value
			if is_finite(number) and number == floorf(number) and number >= 0.0 and number < float(Looks.count()):
				return int(number)
	return 0


## A person's saved look, or the stable migration when an older record has no key.
static func restored_look(record: Dictionary, cargo_index: int) -> int:
	if record.has("look"):
		return saved_look(record.get("look"))
	return migrate_look_v1(record, cargo_index)


## The saved world counter, or a safe start for an older world without one: the
## number of cargo records, so new figures do not repeat the first seed run.
static func restored_counter(data: Dictionary) -> int:
	var value = data.get("look_counter")
	var number: float
	match typeof(value):
		TYPE_INT: number = float(value)
		TYPE_FLOAT: number = value
		_: return _cargo_count(data)
	if not is_finite(number) or number != floorf(number) or number < 0.0 or number > 2147483647.0:
		return _cargo_count(data)
	return int(number)


static func _cargo_count(data: Dictionary) -> int:
	var cargo = data.get("cargo")
	return cargo.size() if cargo is Array else 0


## Version 1 of the old-world migration. The seed is built from the saved record
## only: character kind, quantised clothing colour (8 bits per channel), position
## quantised to 1/16 world unit, the parent kind and its index/seat fields. The
## index in the saved cargo array is mixed in last: it is a fixed property of the
## file, never changed by loading, and it keeps otherwise identical records (the
## same colour, position and parent) from receiving the same look. The mapping is
## frozen; a future change needs `migrate_look_v2` and a new save meaning.
static func migrate_look_v1(record: Dictionary, cargo_index: int) -> int:
	var seed_value := 0x1a2b3c4d
	seed_value = _mix_text(seed_value, "vlacky-look-v1")
	seed_value = _mix_text(seed_value, str(record.get("character", "")))
	var tint = record.get("color")
	if tint is Array and tint.size() == 4:
		for component in tint:
			seed_value = _mix(seed_value, _scaled_number(component, 255.0))
	else:
		seed_value = _mix(seed_value, -1)
	var position = record.get("position")
	if position is Array and position.size() == 2:
		seed_value = _mix(seed_value, _scaled_number(position[0], 16.0))
		seed_value = _mix(seed_value, _scaled_number(position[1], 16.0))
	else:
		seed_value = _mix(seed_value, -1)
		seed_value = _mix(seed_value, -1)
	seed_value = _mix_text(seed_value, str(record.get("parent", "ground")))
	for key in ["station", "train", "wagon", "car", "seat", "boat", "feature"]:
		seed_value = _mix(seed_value, _whole_number(record.get(key), -1))
	seed_value = _mix(seed_value, cargo_index)
	return Looks.look_for_seed_v1(seed_value)


static func _mix_text(seed_value: int, text: String) -> int:
	var result := _mix(seed_value, text.length())
	for i in text.length():
		result = _mix(result, text.unicode_at(i))
	return result


## A small custom avalanche (no engine hash and no global RNG); kept below 31 bits.
static func _mix(seed_value: int, value: int) -> int:
	var h := (seed_value ^ (value & 0x7fffffff)) & 0x7fffffff
	h = (h ^ (h >> 15)) & 0x7fffffff
	h = (h * 2246822519) & 0x7fffffff
	h = (h ^ (h >> 13)) & 0x7fffffff
	return h


## A saved numeric component scaled to an integer seed part. Non-numeric, non-finite
## and absurd values fall back to -1 instead of overflowing `int()`.
static func _scaled_number(value, scale: float) -> int:
	match typeof(value):
		TYPE_INT, TYPE_FLOAT:
			var number := float(value) * scale
			if is_finite(number):
				return clampi(roundi(clampf(number, -2000000000.0, 2000000000.0)), -0x7fffffff, 0x7fffffff)
	return -1


static func _whole_number(value, fallback: int) -> int:
	match typeof(value):
		TYPE_INT:
			return clampi(value, -0x7fffffff, 0x7fffffff)
		TYPE_FLOAT:
			var number: float = value
			if is_finite(number) and number >= -2147483647.0 and number <= 2147483647.0:
				return int(number)
	return fallback
