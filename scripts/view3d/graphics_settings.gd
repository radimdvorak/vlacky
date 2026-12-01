extends RefCounted
## Device preference, saved before rendering changes and independently of worlds.


static func load_shadows(path: String) -> bool:
	var config := ConfigFile.new()
	if config.load(path) != OK: return true
	var value = config.get_value("graphics", "shadows_3d", true)
	return value if value is bool else true


static func load_chase(path: String) -> bool:
	var config := ConfigFile.new()
	if config.load(path) != OK: return false
	var value = config.get_value("graphics", "chase_camera", false)
	return value if value is bool else false


static func save_chase(path: String, enabled: bool) -> Error:
	var config := ConfigFile.new()
	config.load(path)
	config.set_value("graphics", "chase_camera", enabled)
	return config.save(path)


static func load_performance_info(path: String) -> bool:
	var config := ConfigFile.new()
	if config.load(path) != OK: return false
	var value = config.get_value("graphics", "performance_info", false)
	return value if value is bool else false


static func save_performance_info(path: String, enabled: bool) -> Error:
	var config := ConfigFile.new()
	config.load(path)
	config.set_value("graphics", "performance_info", enabled)
	return config.save(path)


static func save_shadows(path: String, enabled: bool) -> Error:
	var config := ConfigFile.new()
	config.load(path)
	config.set_value("graphics", "shadows_3d", enabled)
	var temporary := path + ".tmp"
	var error := config.save(temporary)
	if error != OK: return error
	error = DirAccess.rename_absolute(temporary, path)
	if error != OK: DirAccess.remove_absolute(temporary)
	return error
