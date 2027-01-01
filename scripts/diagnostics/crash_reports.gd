extends Node
## Optional SDK: ordinary checkout and regression tests work without native binaries.
## Consent is separate from the railway, and is checked before SDK initialization.
const ReportPanel := preload("res://scripts/updates/update_panel.gd")
const CONFIG := "res://diagnostics/sentry.json"
const MAX_ACTIONS := 24
const CLEAN_ENV_VAR := "VLACKY_CLEAN_ENV"
# Environment variables a Linux process may carry before crash reporting
# may initialize. Keep identical to the allowlist in
# tools/linux-launcher.sh (an offline parity test compares both lists),
# plus CLEAN_ENV_VAR, which only the launcher sets. A native minidump
# contains the process environment, so on Linux the SDK initializes
# only when the game was started through ./Vlacky.sh: the marker is
# present and every variable in /proc/self/environ is allowlisted.
# A direct ./Vlacky.x86_64 launch keeps crash reporting inactive.
const CLEAN_ENV_ALLOWLIST := [
	"HOME", "PATH", "TMPDIR",
	"DISPLAY", "XAUTHORITY", "WAYLAND_DISPLAY",
	"XDG_RUNTIME_DIR", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME",
	"XDG_STATE_HOME", "XDG_SESSION_TYPE", "XDG_CURRENT_DESKTOP", "XDG_DATA_DIRS",
	"DBUS_SESSION_BUS_ADDRESS",
	"PULSE_SERVER", "PULSE_RUNTIME_PATH",
	"PIPEWIRE_RUNTIME_DIR", "PIPEWIRE_REMOTE", "ALSA_CONFIG_PATH",
	"LANG", "LANGUAGE", "LC_ALL", "LC_CTYPE", "LC_MESSAGES", "LC_NUMERIC", "LC_TIME", "TZ",
	"LIBGL_ALWAYS_SOFTWARE", "DRI_PRIME",
	"__GLX_VENDOR_LIBRARY_NAME", "__NV_PRIME_RENDER_OFFLOAD",
	"MESA_LOADER_DRIVER_OVERRIDE", "MESA_GL_VERSION_OVERRIDE", "GALLIUM_DRIVER",
	"LD_LIBRARY_PATH",
	CLEAN_ENV_VAR,
]
var world: Node2D
var sdk: Object
var consent_path := "user://crash-report-consent.json"
var enabled := false
var active := false
var dsn := ""
var panel: CanvasLayer
var actions: Array[Dictionary] = []
var generation_seed := -1
var generation_preset := ""
var _timer: Timer
var _last_camera_sample := -1000
# Exported Linux builds must come through the clean-environment launcher;
# the editor (tests, desktop development) defaults to off.
var clean_env_required := OS.get_name() == "Linux" and not OS.has_feature("editor")
# Test hooks: when enabled, _environment_ready() uses these instead of
# the real marker/environment, so checks never depend on the host env.
var env_hook_enabled := false
var env_hook_marker := ""
var env_hook_names: Array = []


func _ready() -> void:
	panel = ReportPanel.new()
	add_child(panel)
	panel.accepted.connect(_toggle)
	panel.dismissed.connect(panel.hide_panel)
	panel.shown.connect(_on_panel_shown)
	if not world.persistence_enabled and not world.diagnostic_experiment: return
	var config = JSON.parse_string(FileAccess.get_file_as_string(CONFIG))
	if config is Dictionary: dsn = str(config.get("dsn", ""))
	if Engine.has_singleton("SentrySDK"): sdk = Engine.get_singleton("SentrySDK")
	load_consent()
	start()
	_timer = Timer.new()
	_timer.wait_time = 2.0
	_timer.timeout.connect(sample)
	add_child(_timer)
	_timer.start()
	world._toolbar.tool_selected.connect(func(tool): record("tool", {"id": tool}))
	world._toolbar.view_requested.connect(func(mode): record("view", {"mode": mode}))
	world._toolbar.undo_requested.connect(func(): record("undo"))
	world._toolbar.redo_requested.connect(func(): record("redo"))


func _on_panel_shown() -> void:
	if world != null and world.is_node_ready() and world.has_method("_reset_pointer_state"): world.call("_reset_pointer_state", true)


static func valid_dsn(value: String) -> bool:
	var pattern := RegEx.new()
	pattern.compile("^https://[A-Za-z0-9]+@[A-Za-z0-9.-]+(?::[0-9]+)?/[0-9]+$")
	return pattern.search(value) != null


func load_consent() -> void:
	enabled = false
	if not FileAccess.file_exists(consent_path): return
	var data = JSON.parse_string(FileAccess.get_file_as_string(consent_path))
	if data is Dictionary: enabled = data.get("enabled") == true


func set_enabled(value: bool) -> bool:
	var file := FileAccess.open(consent_path, FileAccess.WRITE)
	if file == null: return false
	file.store_string(JSON.stringify({"enabled": value}))
	file.flush()
	var saved_ok := file.get_error() == OK
	file.close()
	if not saved_ok: return false
	enabled = value
	if value:
		start()
	else:
		active = false
		if sdk != null and sdk.is_enabled(): sdk.close()
		actions.clear()
	return true


func _clean_env_marker() -> String:
	return env_hook_marker if env_hook_enabled else OS.get_environment(CLEAN_ENV_VAR)


static func _parse_environ_bytes(raw: PackedByteArray):
	# Variable names from a NUL-delimited environ block, or null when
	# malformed or empty (callers fail closed). Records are split on
	# byte 0 and only the name slice before the first "=" (byte 61) of
	# each record is decoded; a non-ASCII name byte refuses the record
	# without touching the UTF-8 decoder, so non-UTF-8 bytes in values
	# can neither break parsing nor raise engine errors.
	var names: Array = []
	var start := 0
	for i in raw.size() + 1:
		if i == raw.size() or raw[i] == 0:
			if i > start:
				var eq := -1
				for j in range(start, i):
					if raw[j] == 61:
						eq = j
						break
				if eq <= start: return null
				for j in range(start, eq):
					if raw[j] >= 128: return null
				var name := raw.slice(start, eq).get_string_from_utf8()
				if name.is_empty(): return null
				names.append(name)
			start = i + 1
	return names if not names.is_empty() else null


func _process_env_names():
	# Variable names in the initial process environment (/proc/self/environ
	# holds the execve block, so later setenv() calls do not change it),
	# or null when unreadable or malformed: callers fail closed.
	if env_hook_enabled: return env_hook_names.duplicate()
	var file := FileAccess.open("/proc/self/environ", FileAccess.READ)
	if file == null: return null
	# procfs files report size 0, so get_length() is useless here: read
	# chunks until EOF (with a sane cap; an environ block is bounded by
	# ARG_MAX) and parse the raw bytes.
	var raw := PackedByteArray()
	while not file.eof_reached():
		var chunk := file.get_buffer(4096)
		if chunk.is_empty(): break
		raw.append_array(chunk)
		if raw.size() > 1048576:
			file.close()
			return null
	file.close()
	return _parse_environ_bytes(raw)


func _environment_ready() -> bool:
	if not clean_env_required: return true
	if _clean_env_marker() != "1": return false
	var names = _process_env_names()
	if names == null: return false
	if not CLEAN_ENV_VAR in names: return false
	for name in names:
		if not name in CLEAN_ENV_ALLOWLIST: return false
	return true


func start() -> void:
	if active or not enabled or not valid_dsn(dsn) or sdk == null: return
	if not _environment_ready(): return
	sdk.init(_configure)
	active = sdk.is_enabled()
	if not active: return
	sdk.remove_user()
	sdk.set_tag("app", "vlacky")
	sdk.set_tag("renderer", "gl_compatibility")
	sdk.set_tag("build", "diagnostic" if OS.has_feature("crash_probe") else "game")
	record("start")


func _configure(options) -> void:
	options.dsn = dsn
	options.release = "vlacky@" + str(ProjectSettings.get_setting("application/config/version", "unknown"))
	options.environment = "diagnostic" if OS.has_feature("crash_probe") else "production"
	options.debug = false
	options.send_default_pii = false
	options.attach_log = false
	options.attach_screenshot = false
	options.attach_scene_tree = false
	options.max_breadcrumbs = 0
	options.traces_sample_rate = 0.0
	# Don't flush queued data as part of revoking consent.
	options.shutdown_timeout_ms = 0
	options.before_send = _before_send
	options.godot_logger.include_variables = false
	options.godot_logger.include_source_context = false
	options.godot_logger.breadcrumb_mask = 0
	options.godot_logger.log_mask = 0
	options.godot_logger.event_mask = 13  # Engine, script and shader errors; no warnings.
	options.godot_logger.limits.throttle_events = 5
	options.godot_logger.limits.throttle_window_ms = 60000
	options.godot_logger.limits.repeated_error_window_ms = 60000


func _before_send(event):
	# Runs on SDK threads: don't inspect scene nodes here.
	return event if enabled else null


func record(action: String, details: Dictionary = {}) -> void:
	if not active: return
	actions.append({"action": action, "seconds": Time.get_ticks_msec() / 1000.0, "details": details})
	if actions.size() > MAX_ACTIONS: actions.pop_front()
	sdk.set_context("recent_actions", {"items": actions.duplicate(true)})
	sample()


func sample() -> void:
	if not active or world == null: return
	var state = world.world_state
	var context := {"view": "map", "preparing_3d": false,
		"tracks": state.tracks.size(), "trains": state.trains.size(), "cars": state.road_cars.size(),
		"features": state.features.size(), "terrain_cells": world._landscape.cells.size(),
		"season": state.season, "weather": state.weather, "evening": state.evening,
		"paused": state.paused, "generation_seed_this_session": generation_seed, "generation_preset": generation_preset,
		"memory_static_bytes": Performance.get_monitor(Performance.MEMORY_STATIC),
		"video_memory_bytes": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED),
		"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"zoom_2d": world._camera.zoom.x, "shadows_3d": world.shadows_3d,
		"shadow_compatibility": false}
	if world.view_mode != null:
		var view = world.view_mode
		context.view = ["map", "landscape", "cab"][view.mode]
		context.preparing_3d = view.preparing
		context.shadows_3d = view.view.sun.shadow_enabled
		context.shadow_compatibility = view.view.shadow_compatibility
		context.camera_distance = view._distance
		context.camera_focus = [view._focus.x, view._focus.y, view._focus.z]
		context.camera_yaw = view._yaw
	sdk.set_context("railway", context)
	sdk.set_tag("shadow_compatibility", str(context.shadow_compatibility))


func camera_changed() -> void:
	if not active or Time.get_ticks_msec() - _last_camera_sample < 250: return
	_last_camera_sample = Time.get_ticks_msec()
	record("zoom")


## The consent panel's texts, translated at display time. The
## meaning follows PRIVACY.md exactly: voluntary, technical error
## data to Sentry, no screenshots and no saved layout attached,
## off by default. What is sent (the Sentry payload) is unchanged.
## True while the panel shows the failed-save error (a language
## switch re-translates it, never replaces it with the settings).
var _save_failed := false


func show_settings(refresh := false) -> void:
	_save_failed = false
	if not refresh:
		world._cancel_interaction()
		world._toolbar.close_menus()
	var message := tr("Dobrovolná diagnostika pro dospělé. Technické údaje o chybách se odesílají službě Sentry. Bez obrázků a přiloženého uloženého kolejiště.")
	var primary := tr("Vypnout") if enabled else tr("Povolit")
	if not valid_dsn(dsn) or sdk == null:
		message += "\n\n" + tr("Odesílání v tomto sestavení není připravené.")
		primary = ""
	elif not _environment_ready():
		message += "\n\n" + tr("V Linuxu se hlášení chyb zapne jen při spuštění přes ./Vlacky.sh; přímé spuštění ./Vlacky.x86_64 hlášení nezapne, aby se neodeslalo celé prostředí vašeho shellu.")
		primary = tr("Vypnout") if enabled else ""
	else:
		message += "\n\n" + tr("Odesílání je zapnuté." if active else "Odesílání je vypnuté.")
	panel.show_status(message, primary, tr("Zavřít"), tr("Hlášení chyb"))


## Re-reads the open settings panel in the current locale (Main
## calls this on a live language switch).
func refresh_texts() -> void:
	if not panel.opened: return
	if _save_failed:
		panel.show_status(tr("Nastavení se nepodařilo uložit. Zkuste to později."), "", tr("Zavřít"), tr("Hlášení chyb"))
	else:
		show_settings(true)


func _toggle() -> void:
	if not set_enabled(not enabled):
		_save_failed = true
		panel.show_status(tr("Nastavení se nepodařilo uložit. Zkuste to později."), "", tr("Zavřít"), tr("Hlášení chyb"))
		return
	show_settings()


func _exit_tree() -> void:
	# Keep SDK callbacks valid until its worker has stopped, without changing consent.
	if active and sdk != null and sdk.is_enabled(): sdk.close()
	active = false
