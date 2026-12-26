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


## `grid` is the grid aid: 0 off, 1 right angles, 2 right angles and 45° diagonals. Older files stored a bool (true reads as 1).
## `sidewalk` is the footpath aid beside a new road: 0 off, 1 right of the stroke, 2 both sides. Older files lack it and read as 0.
static func load_building_aids(path: String) -> Dictionary:
	var config := ConfigFile.new()
	if config.load(path) != OK: return {"grid": 0, "magnet": false, "sidewalk": 0}
	var grid = config.get_value("building_aids", "grid", 0)
	var magnet = config.get_value("building_aids", "magnet", false)
	var sidewalk = config.get_value("building_aids", "sidewalk", 0)
	return {
		"grid": _grid_mode(grid),
		"magnet": magnet if magnet is bool else false,
		"sidewalk": clampi(sidewalk, 0, 2) if sidewalk is int else 0,
	}


static func _grid_mode(value) -> int:
	if value is bool: return 1 if value else 0
	if value is int: return clampi(value, 0, 2)
	return 0


static func save_building_aids(path: String, grid, magnet: bool, sidewalk := 0) -> Error:
	var config := ConfigFile.new()
	var load_error := config.load(path)
	# A file that exists but cannot be parsed keeps its content; only a missing file starts empty.
	if load_error != OK and load_error != ERR_FILE_NOT_FOUND: return load_error
	config.set_value("building_aids", "grid", _grid_mode(grid))
	config.set_value("building_aids", "magnet", magnet)
	config.set_value("building_aids", "sidewalk", clampi(sidewalk, 0, 2))
	return _save_config(path, config)


static func save_shadows(path: String, enabled: bool) -> Error:
	var config := ConfigFile.new()
	config.load(path)
	config.set_value("graphics", "shadows_3d", enabled)
	return _save_config(path, config)


## Astronomical-sky preferences (section [sky]): a device preference like
## the graphics keys above, never part of a saved world. Missing or invalid
## keys fall back to the defaults in `sky_defaults`.
static func sky_defaults() -> Dictionary:
	return {
		"sky_mode": "astronomical",
		# Safe fallback when NO explicit sky_time_mode is stored: an
		# upgraded install with a saved world but no [sky] key must
		# stay on "game" exactly as before. A genuine fresh install
		# (no saved world AND no stored key) is detected by Main via
		# has_sky_time_mode() and initialized into "Teď" there.
		"sky_time_mode": "game",
		"style_preset": "storybook",
		# Polish pass: C is the fresh-install default — B's crescent is
		# a 3-4px core on phone/tablet (invisible), C at 4.375x reads
		# clearly; A/B stay one tap away in the sky panel and existing
		# saved preferences keep their chosen style.
		"moon_style": "C",
		# Etapa III: Milky Way band and planet points default on;
		# milky_way_style "" follows the star style preset.
		"milky_way_enabled": true,
		"planets_enabled": true,
		# Etapa IV-C: the observation-mode compass HUD and the optional
		# object names after a tap (default off: picture-only play).
		"compass": true,
		"names_enabled": false,
		"celestial_markers_mode": "off",
		# Etapa IV-D: spoken Czech names, default off (the player
		# loads nothing until a parent switches it on).
		"voice_enabled": false,
		"milky_way_style": "",
		# Etapa IV: constellation lines/artwork default off (the
		# planetarium layer and catalog load only once enabled).
		"constellation_lines_mode": "off",
		"constellation_art_mode": "off",
		"constellation_style": "B",
		"constellation_scope": "kids",
		"twinkle_enabled": true,
		"latitude_deg": 49.0,
		"longitude_deg": 16.0,
		"utc_offset_minutes": 60,
		"custom_offset_explicit": false,
		"night_hour": 22.0,
		"custom_year": 2026,
		"custom_month": 7,
		"custom_day": 15,
		"custom_hour": 22,
		"custom_minute": 30,
		"custom_second": 0.0,
		"seasonal_day_length": false,
	}


static func load_sky(path: String) -> Dictionary:
	var values := sky_defaults()
	var config := ConfigFile.new()
	if config.load(path) != OK: return values
	for key in values:
		var value = config.get_value("sky", key, values[key])
		if typeof(value) == typeof(values[key]):
			values[key] = value
	# Whether the offset really was in the file must survive the
	# merged default: without an explicit flag key, a present
	# utc_offset_minutes counts as explicit, a merely defaulted
	# one does not (fresh installs stay non-explicit).
	if not config.has_section_key("sky", "custom_offset_explicit"):
		values["custom_offset_explicit"] = config.has_section_key("sky", "utc_offset_minutes")
	return values


## Whether the file explicitly stores a sky_time_mode key — the
## fresh-install detector's second half (Main additionally requires
## that no saved world was loaded): a missing file or a file without
## the key both count as "no explicit choice made yet".
static func has_sky_time_mode(path: String) -> bool:
	var config := ConfigFile.new()
	if config.load(path) != OK: return false
	return config.has_section_key("sky", "sky_time_mode")


## Stores only the known [sky] keys, through the same atomic tmp+rename
## write as every other device preference in this file.
static func save_sky(path: String, values: Dictionary) -> Error:
	var config := ConfigFile.new()
	var load_error := config.load(path)
	# A file that exists but cannot be parsed keeps its content; only a missing file starts empty.
	if load_error != OK and load_error != ERR_FILE_NOT_FOUND: return load_error
	for key in sky_defaults():
		if values.has(key):
			config.set_value("sky", key, values[key])
	return _save_config(path, config)


## Free Drive preferences (section [free_drive]): a device
## preference like [sky], never part of a saved world. The steering
## mode is one of "wheel" / "arrows" / "tilt"; anything else sanitizes
## to "wheel". Tilt sensitivity is clamped to 0.6..1.6. The Driving
## Assistant is off until the player switches it on.
static func free_drive_defaults() -> Dictionary:
	return {"steering_mode": "wheel", "tilt_sensitivity": 1.0, "assist_enabled": false}


static func sanitize_free_drive(values: Dictionary) -> Dictionary:
	var out := free_drive_defaults()
	var mode = values.get("steering_mode", "wheel")
	if mode is String and mode in ["wheel", "arrows", "tilt"]:
		out.steering_mode = mode
	var sensitivity = values.get("tilt_sensitivity", 1.0)
	# ConfigFile parses `nan`/`inf` as floats too, and clampf passes
	# them through, so finiteness must be checked explicitly.
	if (sensitivity is float or sensitivity is int) and is_finite(float(sensitivity)):
		out.tilt_sensitivity = clampf(float(sensitivity), 0.6, 1.6)
	var assist = values.get("assist_enabled", false)
	if assist is bool: out.assist_enabled = assist
	return out


static func load_free_drive(path: String) -> Dictionary:
	var config := ConfigFile.new()
	if config.load(path) != OK: return free_drive_defaults()
	var raw := {}
	for key in free_drive_defaults():
		if config.has_section_key("free_drive", key):
			raw[key] = config.get_value("free_drive", key, null)
	return sanitize_free_drive(raw)


## Stores only the known [free_drive] keys, through the same atomic
## tmp+rename write as every other device preference in this file.
static func save_free_drive(path: String, values: Dictionary) -> Error:
	var config := ConfigFile.new()
	var load_error := config.load(path)
	# A file that exists but cannot be parsed keeps its content; only a missing file starts empty.
	if load_error != OK and load_error != ERR_FILE_NOT_FOUND: return load_error
	var clean := sanitize_free_drive(values)
	for key in clean:
		config.set_value("free_drive", key, clean[key])
	return _save_config(path, config)


static func _save_config(path: String, config: ConfigFile) -> Error:
	var temporary := path + ".tmp"
	var error := config.save(temporary)
	if error != OK: return error
	error = DirAccess.rename_absolute(temporary, path)
	if error != OK: DirAccess.remove_absolute(temporary)
	return error
