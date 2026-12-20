extends RefCounted
## The two Godot user profiles that development tooling must never write into or read worlds from.
## Installed and exported builds use <data dir>/Godot/app_userdata/<config/name>; runs of this
## repository with the editor binary use <data dir>/<custom_user_dir_name.editor> directly under
## the data dir (see the .editor override in project.godot). The current user:// is only one of
## the two depending on how the process was launched, so guards must refuse both roots explicitly.


## One path form for comparing: trimmed, forward slashes, no trailing separator.
static func normalize(path: String) -> String:
	var clean := path.strip_edges().replace("\\", "/")
	while clean.length() > 1 and clean.ends_with("/"):
		clean = clean.left(clean.length() - 1)
	return clean


## Folder of the installed/exported game profile; the release default path.
static func installed_user_root() -> String:
	var project_name := str(ProjectSettings.get_setting("application/config/name", ""))
	if project_name.is_empty(): return ""
	return normalize(OS.get_data_dir().path_join("Godot/app_userdata").path_join(project_name))


## Folder of the development profile (editor-binary runs), from the .editor override in
## project.godot. Falls back to the current user dir when the override cannot be read.
static func development_user_root() -> String:
	var text := FileAccess.get_file_as_string("res://project.godot")
	if text.contains("config/use_custom_user_dir.editor=true"):
		var regex := RegEx.new()
		regex.compile("config/custom_user_dir_name\\.editor=\"([^\"]+)\"")
		var match := regex.search(text)
		if match != null:
			var dev_name := match.get_string(1)
			if not dev_name.is_empty() and not dev_name.contains("/") and not dev_name.contains("\\") and not dev_name.contains(":"):
				return normalize(OS.get_data_dir().path_join(dev_name))
	return normalize(ProjectSettings.globalize_path("user://"))


## Both profiles (installed first), each once, empty roots skipped.
static func profile_roots() -> Array:
	var roots: Array = []
	for root in [installed_user_root(), development_user_root()]:
		var clean := normalize(root)
		if not clean.is_empty() and not roots.has(clean): roots.append(clean)
	return roots


## True when path is one of the profile folders or inside one of them. A user:// path always
## resolves into a profile, so it is protected as well.
static func is_profile_path(path: String) -> bool:
	if path.strip_edges().begins_with("user://"): return true
	var candidate := normalize(path.replace("\\", "/").simplify_path()).to_lower()
	if candidate.is_empty(): return false
	for root in profile_roots():
		var lowered := normalize(root).to_lower()
		if candidate == lowered or candidate.begins_with(lowered + "/"): return true
	return false
