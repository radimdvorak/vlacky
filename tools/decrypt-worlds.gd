extends SceneTree
## Decrypts uploaded worlds: godot --headless --script res://tools/decrypt-worlds.gd -- <klíč.pem> <soubor-nebo-složka> <výstupní-složka>
const WorldCrypto := preload("res://scripts/world_crypto.gd")


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 3:
		push_error("Použití: -- <soukromý klíč.pem> <zašifrovaný soubor nebo složka> <výstupní složka>")
		quit(2)
		return
	var key := CryptoKey.new()
	if key.load(args[0]) != OK:
		push_error("Soukromý klíč nelze načíst.")
		quit(2)
		return
	var files: Array = []
	if DirAccess.dir_exists_absolute(args[1]):
		for path in _json_files(args[1]): files.append(path)
	else: files.append(args[1])
	DirAccess.make_dir_recursive_absolute(args[2])
	var failed := 0
	for path in files:
		var envelope = JSON.parse_string(FileAccess.get_file_as_string(path))
		var text := WorldCrypto.open(envelope, key) if envelope is Dictionary else ""
		if text.is_empty():
			failed += 1
			printerr("Nelze rozšifrovat: ", path)
			continue
		var output := "%s/%s" % [args[2], path.get_file().trim_suffix(".json") + ".world.json"]
		var file := FileAccess.open(output, FileAccess.WRITE)
		file.store_string(text)
		file.close()
		print("OK ", output)
	quit(1 if failed > 0 else 0)


func _json_files(directory: String) -> Array:
	var result: Array = []
	for name in DirAccess.get_files_at(directory):
		if name.ends_with(".json"): result.append(directory.path_join(name))
	for name in DirAccess.get_directories_at(directory): result.append_array(_json_files(directory.path_join(name)))
	return result
