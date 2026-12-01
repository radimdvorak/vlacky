extends SceneTree
## Explicit adb migration validates its backup without instantiating the real game.
const Store := preload("res://scripts/world_store.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		quit(1)
		return
	var result := Store.load_world(args[0])
	if result.status != "loaded":
		printerr("Záloha kolejiště není platná; odinstalace se neprovede.")
		quit(1)
	else:
		print("Záloha kolejiště je ověřená.")
		quit(0)
