extends RefCounted
## Device language preference in `user://language.cfg`, separate from the
## world (like `audio.cfg` and `graphics.cfg`). The choice is "auto", "cs"
## or "en"; "auto" follows the device locale (cs and sk read Czech, every
## other locale English). Writes are atomic (tmp file, then rename) like
## the other device preferences in `graphics_settings.gd`.

const SECTION := "ui"
const KEY := "language"
const CHOICES := ["auto", "cs", "en"]
const DEFAULT_CHOICE := "auto"


static func sanitize_choice(value) -> String:
	return value if value is String and value in CHOICES else DEFAULT_CHOICE


## The locale to run with: an explicit choice wins; "auto" maps the
## device locale's language part (cs/sk -> Czech, anything else -> English).
static func resolve_choice(choice: String, os_locale: String) -> String:
	var clean := sanitize_choice(choice)
	if clean != "auto": return clean
	var language := os_locale.to_lower()
	for separator in ["_", "-", "@", "."]:
		language = language.split(separator)[0]
	return "cs" if language in ["cs", "sk"] else "en"


static func load_choice(path: String) -> String:
	var config := ConfigFile.new()
	if config.load(path) != OK: return DEFAULT_CHOICE
	return sanitize_choice(config.get_value(SECTION, KEY, DEFAULT_CHOICE))


static func has_choice(path: String) -> bool:
	var config := ConfigFile.new()
	if config.load(path) != OK: return false
	return config.has_section_key(SECTION, KEY)


static func save_choice(path: String, choice: String) -> Error:
	var config := ConfigFile.new()
	var load_error := config.load(path)
	# A file that exists but cannot be parsed keeps its content; only a missing file starts empty.
	if load_error != OK and load_error != ERR_FILE_NOT_FOUND: return load_error
	config.set_value(SECTION, KEY, sanitize_choice(choice))
	return _save_config(path, config)


static func _save_config(path: String, config: ConfigFile) -> Error:
	var temporary := path + ".tmp"
	var error := config.save(temporary)
	if error != OK: return error
	error = DirAccess.rename_absolute(temporary, path)
	if error != OK: DirAccess.remove_absolute(temporary)
	return error
