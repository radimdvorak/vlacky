extends Node
## Follow the device theme, falling back to local time only without OS support.
signal changed
const MODES := ["auto", "light", "dark"]
## The automatic season cycle runs in this order and wraps back to spring.
const SEASON_CYCLE_ORDER := ["spring", "summer", "autumn", "winter"]
const SEASONS := SEASON_CYCLE_ORDER
## Lengths of one season under automatic cycling, in minutes.
const SEASON_AUTO_INTERVALS := [5, 10, 20]
const SEASON_AUTO_DEFAULT_MINUTES := 10
const PALETTES := {
	"spring": ["c4dda7", "8eb66e", "acc98f", "b9cd91", "74a75f", "98bc78", "8caa68", "bbd77f"],
	"summer": ["bddb99", "8cbf73", "a8c58a", "d9c887", "5d925b", "7da364", "b18c48", "f4dfa0"],
	"autumn": ["d4cc97", "a8a16b", "c2b27e", "bfa270", "b57b49", "d5a65b", "947949", "d8bb7d"],
	"winter": ["e0e8e4", "b7c9bd", "d1dfd7", "d8e0d7", "c9dbd0", "eff2e9", "9da99e", "edf1e6"]
}
var mode := "auto"
var dark := false
var _watch_system := false


static func resolve(mode_value: String, supported: bool, system_dark: bool, hour: int) -> bool:
	if mode_value != "auto": return mode_value == "dark"
	return system_dark if supported else hour >= 19 or hour < 7


static func palette(season: String) -> Array[Color]:
	var colors: Array[Color] = []
	for value in PALETTES[season]: colors.append(Color(value))
	return colors


func _ready() -> void:
	_watch_system = DisplayServer.is_dark_mode_supported()
	if _watch_system: DisplayServer.set_system_theme_change_callback(refresh)
	var timer := Timer.new()
	timer.wait_time = 60
	timer.timeout.connect(refresh)
	add_child(timer)
	timer.start()
	refresh()


func _exit_tree() -> void:
	if _watch_system: DisplayServer.set_system_theme_change_callback(Callable())


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_WM_WINDOW_FOCUS_IN] and is_node_ready(): refresh()


func set_mode(value: String) -> void:
	if value not in MODES: return
	mode = value
	refresh()


func refresh() -> void:
	var supported := DisplayServer.is_dark_mode_supported()
	var next := resolve(mode, supported, DisplayServer.is_dark_mode() if supported else false, Time.get_time_dict_from_system().hour)
	if dark == next: return
	dark = next
	changed.emit()
