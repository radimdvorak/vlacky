extends SceneTree
## Desktop entry point; Android runs the same probe node as its main scene.

func _initialize() -> void:
	_start.call_deferred()

func _start() -> void:
	root.add_child(load("res://tools/performance_scene.gd").new())