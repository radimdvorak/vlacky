extends "res://tests/view_suite_base.gd"
## Modely, animace a LOD postaviček a vozidel.


func _run() -> void:
	_start_suite("View models")
	await _prepare_fixture_s6()
	_record_suite_fixture()
	_group_begin("character_lod_checks.run")
	await preload("res://tests/character_lod_checks.gd").run(self, _check)
	_group_end()
	await _finish()
