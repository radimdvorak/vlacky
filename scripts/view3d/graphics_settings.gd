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


static func load_building_aids(path: String) -> Dictionary:
	var config := ConfigFile.new()
	if config.load(path) != OK: return {"grid": false, "magnet": false}
	var grid = config.get_value("building_aids", "grid", false)
	var magnet = config.get_value("building_aids", "magnet", false)
	return {
		"grid": grid if grid is bool else false,
		"magnet": magnet if magnet is bool else false,
	}


static func save_building_aids(path: String, grid: bool, magnet: bool) -> Error:
	var config := ConfigFile.new()
	var load_error := config.load(path)
	# A file that exists but cannot be parsed keeps its content; only a missing file starts empty.
	if load_error != OK and load_error != ERR_FILE_NOT_FOUND: return load_error
	config.set_value("building_aids", "grid", grid)
	config.set_value("building_aids", "magnet", magnet)
	return _save_config(path, config)


static func save_shadows(path: String, enabled: bool) -> Error:
	var config := ConfigFile.new()
	config.load(path)
	config.set_value("graphics", "shadows_3d", enabled)
	return _save_config(path, config)


static func _save_config(path: String, config: ConfigFile) -> Error:
	var temporary := path + ".tmp"
	var error := config.save(temporary)
	if error != OK: return error
	error = DirAccess.rename_absolute(temporary, path)
	if error != OK: DirAccess.remove_absolute(temporary)
	return error
