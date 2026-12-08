extends SceneTree
## Measures the old-world look migration (Character Art III) on the real benchmark
## fixtures and on artificial rows of otherwise similar people.
##
##   godot --headless --path . --script res://tools/look_migration_probe.gd -- --fixture=regular
##   godot --headless --path . --script res://tools/look_migration_probe.gd -- --synthetic --json=C:/temp/looks.json
##
## The synthetic scenarios mirror old saves: records without `look` and without
## `look_counter`. A report may be written with `--json=<file>`.

const Main := preload("res://scripts/main.gd")
const Fixtures := preload("res://experiments/view3d/fixtures.gd")
const Gameplay := preload("res://experiments/view3d/gameplay_fixture.gd")
const Store := preload("res://scripts/world_store.gd")
const PersonLookAssign := preload("res://scripts/person_look_assign.gd")
const Looks := preload("res://scripts/view3d/person_looks.gd")

var _report := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var fixture := ""
	var json_path := ""
	var synthetic := false
	var gameplay := false
	_report["reference_only"] = PersonLookAssign.reference_only
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--fixture="): fixture = argument.trim_prefix("--fixture=")
		if argument.begins_with("--json="): json_path = argument.trim_prefix("--json=")
		if argument == "--synthetic": synthetic = true
		if argument == "--gameplay": gameplay = true
	if synthetic or fixture.is_empty():
		_measure_synthetic()
	else:
		var records := await _fixture_records(fixture, gameplay)
		var name := fixture + ("_gameplay" if gameplay else "")
		_report[name] = _measure(name, records)
	if not json_path.is_empty():
		var file := FileAccess.open(json_path, FileAccess.WRITE)
		file.store_string(JSON.stringify(_report, "\t"))
		file.close()
	print("LOOK_MIGRATION " + JSON.stringify(_report))
	quit(0)


func _fixture_records(kind: String, gameplay := false) -> Array:
	var world = load("res://main.tscn").instantiate()
	world.persistence_enabled = false
	world.record_object_history = false
	world.multiple_stations_enabled = true
	root.add_child(world)
	await process_frame
	await process_frame
	Fixtures.populate(world, kind)
	if gameplay: Gameplay.populate(world)
	var data := Store.capture(world)
	for player in world.find_children("*", "AudioStreamPlayer", true, false): player.stop()
	world.queue_free()
	await process_frame
	return data.cargo


func _measure_synthetic() -> void:
	_report["platform"] = _measure("platform", _people_row(256, "station", {"station": 0}, Vector2(120, 320), 13.0))
	_report["wagon"] = _measure("wagon", _people_in_wagons(64))
	_report["pinned"] = _pinned_vectors()


## A row of same-colour people on one platform: different quantised positions.
func _people_row(count: int, parent: String, extra: Dictionary, origin: Vector2, step: float) -> Array:
	var records: Array = []
	for i in count:
		var record := {"character": "person", "person": true, "color": [0.2, 0.7, 0.3, 1.0],
			"position": [origin.x + i * step, origin.y], "parent": parent}
		record.merge(extra, true)
		records.append(record)
	return records


## The same colour and the same saved place in one wagon: the content is identical,
## so only the array index can keep the looks apart. A real wagon holds one load,
## but this is the worst case of otherwise identical records.
func _people_in_wagons(count: int) -> Array:
	var records: Array = []
	for i in count:
		records.append({"character": "person", "person": true, "color": [0.2, 0.7, 0.3, 1.0],
			"position": [0.0, 0.0], "parent": "wagon", "train": 0, "wagon": 1})
	return records


func _pinned_vectors() -> Dictionary:
	var sample := {"character": "person", "person": true, "color": [0.2, 0.7, 0.3, 1.0],
		"position": [100.0, 200.0], "parent": "station", "station": 0}
	var values: Array = []
	for index in [0, 1, 7, 42]: values.append(PersonLookAssign.migrate_look_v1(sample, index))
	return {"sample": sample, "index_0_1_7_42": values}


func _measure(name: String, records: Array) -> Dictionary:
	var looks: Array = []
	var groups: Array = []
	for i in records.size():
		var record: Dictionary = records[i]
		if record.get("person") != true: continue
		looks.append(PersonLookAssign.migrate_look_v1(record, i))
		groups.append(_group_key(record))
	var counts := {}
	for look in looks: counts[str(look)] = int(counts.get(str(look), 0)) + 1
	var adjacent := 0
	var adjacent_equal := 0
	for i in range(1, looks.size()):
		if groups[i] != groups[i - 1]: continue
		adjacent += 1
		if looks[i] == looks[i - 1]: adjacent_equal += 1
	# Cap of the same content without the cargo index: shows why the index is mixed.
	var without_index: Array = []
	for i in records.size():
		var record: Dictionary = records[i]
		if record.get("person") != true: continue
		without_index.append(PersonLookAssign.migrate_look_v1(record, 0))
	var no_index_equal := 0
	for i in range(1, without_index.size()):
		if without_index[i] == without_index[i - 1]: no_index_equal += 1
	var total := 0
	var squares := 0
	for weight in Looks.SEED_V1_WEIGHTS:
		total += weight
		squares += weight * weight
	return {
		"people": looks.size(),
		"groups": counts,
		"distinct": counts.size(),
		"adjacent_pairs": adjacent,
		"adjacent_equal": adjacent_equal,
		"adjacent_equal_ratio": float(adjacent_equal) / adjacent if adjacent > 0 else 0.0,
		"expected_independent_ratio": float(squares) / (total * total),
		"without_index_adjacent_equal": no_index_equal,
		"first_looks": looks.slice(0, 12),
	}


func _group_key(record: Dictionary) -> String:
	return "%s:%d:%d:%d:%d" % [record.get("parent", ""), int(record.get("station", -1)),
		int(record.get("train", -1)), int(record.get("wagon", -1)), int(record.get("seat", -1))]
