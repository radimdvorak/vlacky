extends CanvasLayer
const RoadKind := preload("res://scripts/road_kind.gd")
const CharacterArt := preload("res://scripts/character_art.gd")
const HouseArt := preload("res://scripts/house_art.gd")
const CarArt := preload("res://scripts/road_car_art.gd")
const BusArt := preload("res://scripts/bus_art.gd")
const BusTerminalArt := preload("res://scripts/bus_terminal_art.gd")
const Lamp := preload("res://scripts/lamp.gd")
const GardenArt := preload("res://scripts/garden_art.gd")
const ObservatoryArt := preload("res://scripts/observatory_art.gd")
const PlaygroundArt := preload("res://scripts/playground_art.gd")
const ParkingLot := preload("res://scripts/parking_lot.gd")
const FuelStation := preload("res://scripts/fuel_station.gd")
const Depot := preload("res://scripts/depot.gd")
const RockArt := preload("res://scripts/rock_art.gd")
const Icons := preload("res://scripts/ui/icons.gd")
const LanguageSettings := preload("res://scripts/language_settings.gd")
const Station := preload("res://scripts/station.gd")
const ChristmasArt := preload("res://scripts/christmas_art.gd")
const SignArt := preload("res://scripts/road_sign_art.gd")
const TrafficLightArt := preload("res://scripts/traffic_light_art.gd")
const RailSignalArt := preload("res://scripts/rail_signal_art.gd")
## Malá nabídka v obrazovce. Vstup myší i dotykem zpracovává společně main.gd,
## protože emulace myši z dotyku je vypnutá kvůli dvouprstému posouvání.

signal tool_selected(tool: int)
signal undo_requested
signal return_requested
signal redo_requested
signal evening_requested
signal day_requested
signal night_requested
## II-F: the simple day controls. A phase tap always means "set this phase
## by hand" (it also leaves automatic mode); the legacy signals above stay
## emitted for compatibility, Main listens to this one.
signal day_phase_requested(phase: String)
signal day_auto_requested(enabled: bool)
signal sky_settings_requested
signal real_now_requested
signal sky_mode_requested(astronomical: bool)
signal season_requested(season: String)
signal season_auto_requested(enabled: bool)
signal season_auto_minutes_requested(minutes: int)
signal weather_requested(weather: String)
signal appearance_requested(mode: String)
## Language choice in the parents' section: "auto", "cs" or "en".
signal language_requested(choice: String)
signal music_requested(enabled: bool)
signal reset_requested
signal generate_requested
signal preset_requested(kind: String)
signal diagnostics_requested
signal update_requested
signal battery_saver_requested(enabled: bool)
signal shadows_3d_requested(enabled: bool)
signal performance_info_requested(enabled: bool)
signal upload_requested(enabled: bool)
## 0 = 2D map, 1 = 3D landscape, 2 = cab of the chosen vehicle.
signal view_requested(mode: int)
signal reset_confirmed
signal zoom_requested(value: float)
signal zoom_reset_requested
signal cinema_requested
signal pause_requested
signal christmas_requested
signal audio_settings_requested

enum Action { NONE = -1, TRACK, TRAIN, STATION, ERASE, UNDO, BLOCKED, HOME, REPAIR, REDO, WAGON, PERSON, SWITCH, CROSSING, TUNNEL, BRIDGE, ANIMAL, EVENING, RESET, CONFIRM_RESET, CANCEL_RESET, PASSENGERS, CAT, DOG, TURTLE, DEER, LANDSCAPE, FOREST, FIELD, MEADOW, ENVIRONMENT, SPRING, SUMMER, AUTUMN, WINTER, DAY, AUTO_APPEARANCE, LIGHT_APPEARANCE, DARK_APPEARANCE, COTTAGE, TOWNHOUSE, FARM, SMALL_STATION, RAIL_TOOLS, STREAM, STREAM_ERASE, ROADS, ROAD, ROAD_ERASE, CAR, MUSIC_ON, MUSIC_OFF, WORLD, GENERATE, UPDATE, HAND, CINEMA, PAUSE, RESUME, BUS, BUS_STOP, WEATHER_CLEAR, RAIN, SNOW, FOG, MUSIC, BATTERY, VIEW, VIEW_MAP, VIEW_LANDSCAPE, VIEW_CAB, DIAGNOSTICS, SHADOWS_3D, PARKING, DEPOT, ROCKS, UPLOAD, VIEW_3D, BUS_TERMINAL, PLAYGROUND, LAMP, GARDEN, FOREST_ROAD, PERFORMANCE_INFO, WALKWAYS, WALKWAY, WALKWAY_ERASE, FUEL, LAKE, BOAT, PIER, POND, SIGNS, SIGN_MAIN, SIGN_STOP, SIGN_ERASE, WATER, PLACES, CHRISTMAS, AUDIO, GRID_AID, MAGNET_AID, SIDEWALK_AID, SNOWMAN, SNOWMAN_CHARACTER, SEASON_AUTO, SEASON_FAST, SEASON_NORMAL, SEASON_SLOW, NIGHT, SKY_MODE, MORNING, DAY_AUTO, SKY_SETTINGS, ENVIRONMENT_NOW, TRAFFIC_LIGHT, TRUCK, WAREHOUSE, VILLAGE, TOWN, WATERSIDE, TRAIN_SIGNAL, LANG_AUTO, LANG_CS, LANG_EN, NEW_WORLD, PARENTS_MENU, MENU_BACK, OBSERVATORY }
## Finished settlements of scripts/world_presets/, with the question that comes before the old world is replaced.
const PRESET_ACTIONS := {Action.VILLAGE: "village", Action.TOWN: "town", Action.WATERSIDE: "waterside"}
const PRESET_QUESTIONS := {"village": "Postavit novou vesničku?", "town": "Postavit nové městečko?", "waterside": "Postavit nový svět u vody?"}
const ROAD_VEHICLES := {Action.CAR: "car", Action.BUS: "bus", Action.TRUCK: RoadKind.TRUCK}
const CHARACTER_ACTIONS := {Action.PERSON: "person", Action.CAT: "cat", Action.DOG: "dog", Action.TURTLE: "turtle", Action.DEER: "deer", Action.ANIMAL: "rabbit", Action.SNOWMAN_CHARACTER: "snowman"}
const LANDSCAPE_ACTIONS := {Action.FOREST: "forest", Action.FIELD: "field", Action.MEADOW: "meadow"}
const WATER_ACTIONS := {Action.STREAM: "stream", Action.LAKE: "lake", Action.STREAM_ERASE: "stream_erase"}
const WEATHER_ACTIONS := {Action.WEATHER_CLEAR: "clear", Action.RAIN: "rain", Action.SNOW: "snow", Action.FOG: "fog"}
const SEASON_ACTIONS := {Action.SPRING: "spring", Action.SUMMER: "summer", Action.AUTUMN: "autumn", Action.WINTER: "winter"}
## One season under automatic cycling, in minutes: quick, normal, slow.
const SEASON_MINUTE_ACTIONS := {Action.SEASON_FAST: 5, Action.SEASON_NORMAL: 10, Action.SEASON_SLOW: 20}
const APPEARANCE_ACTIONS := {Action.AUTO_APPEARANCE: "auto", Action.LIGHT_APPEARANCE: "light", Action.DARK_APPEARANCE: "dark"}
const HOUSE_ACTIONS := {Action.COTTAGE: "cottage", Action.TOWNHOUSE: "townhouse", Action.FARM: "farm"}
## Tools whose placement can use Grid and Magnet besides the houses: gardens, playgrounds, lamps, snowmen and the observatory.
const PLOT_ACTIONS := [Action.GARDEN, Action.PLAYGROUND, Action.LAMP, Action.SNOWMAN, Action.OBSERVATORY]
## Snowmen are built in winter only; the button stays hidden in the other seasons.
const WINTER_ACTIONS := [Action.SNOWMAN]
const FEATURE_ACTIONS := {Action.PIER: "pier", Action.LAMP: "lamp", Action.SNOWMAN: "snowman", Action.GARDEN: "garden", Action.PLAYGROUND: "playground", Action.BUS_TERMINAL: "bus_terminal", Action.ROCKS: "rocks", Action.BUS_STOP: "bus_stop", Action.WAREHOUSE: "warehouse", Action.PARKING: "parking", Action.FUEL: "fuel", Action.DEPOT: "depot", Action.CROSSING: "crossing", Action.TUNNEL: "tunnel", Action.BRIDGE: "bridge", Action.COTTAGE: "cottage", Action.TOWNHOUSE: "townhouse", Action.FARM: "farm", Action.OBSERVATORY: "observatory"}
const ROAD_ACTIONS := {Action.ROAD: "road", Action.FOREST_ROAD: "forest_road", Action.ROAD_ERASE: "road_erase"}
const WALK_ACTIONS := {Action.WALKWAY: "walkway", Action.WALKWAY_ERASE: "walkway_erase"}
## Junction signs: a tap on a junction sets the main road (again: the next pair
## of arms), switches its minor roads to STOP and back, or removes its signs.
const SIGN_ACTIONS := {Action.SIGN_MAIN: "main", Action.SIGN_STOP: "stop", Action.SIGN_ERASE: "erase", Action.TRAFFIC_LIGHT: "traffic_light"}
## Podmenu lišty po řadách, shora dolů. Každá řada se vystředí pod ostatními.
const GROUP_ROWS := {
	Action.RAIL_TOOLS: [[Action.TRACK, Action.REPAIR, Action.ERASE, Action.CROSSING, Action.TUNNEL, Action.BRIDGE], [Action.TRAIN, Action.WAGON, Action.SMALL_STATION, Action.STATION, Action.DEPOT, Action.TRAIN_SIGNAL]],
	Action.ROADS: [[Action.ROAD, Action.FOREST_ROAD, Action.ROAD_ERASE, Action.CAR, Action.TRUCK, Action.WAREHOUSE], [Action.BUS, Action.BUS_STOP, Action.BUS_TERMINAL, Action.PARKING, Action.FUEL]],
	Action.SIGNS: [[Action.SIGN_MAIN, Action.SIGN_STOP, Action.TRAFFIC_LIGHT, Action.SIGN_ERASE]],
	Action.WATER: [[Action.STREAM, Action.LAKE, Action.POND, Action.STREAM_ERASE], [Action.BOAT, Action.PIER]],
	Action.WALKWAYS: [[Action.WALKWAY, Action.WALKWAY_ERASE]],
	# Sněhošlápek has a row of his own: it is offered only in winter (see set_tool).
	Action.PASSENGERS: [[Action.PERSON, Action.CAT, Action.DOG, Action.TURTLE, Action.DEER, Action.ANIMAL], [Action.SNOWMAN_CHARACTER]],
	Action.PLACES: [[Action.COTTAGE, Action.TOWNHOUSE, Action.FARM], [Action.PLAYGROUND, Action.GARDEN, Action.LAMP, Action.SNOWMAN, Action.OBSERVATORY]],
	Action.LANDSCAPE: [[Action.FOREST, Action.FIELD, Action.MEADOW, Action.ROCKS]],
}
## Pevná ikona skupiny na hlavní liště; nemění se podle posledního nástroje.
const GROUP_ICONS := {Action.RAIL_TOOLS: Action.TRAIN, Action.ROADS: Action.ROAD, Action.SIGNS: Action.SIGNS, Action.WATER: Action.BOAT, Action.WALKWAYS: Action.WALKWAY, Action.PASSENGERS: Action.PERSON, Action.PLACES: Action.COTTAGE, Action.LANDSCAPE: Action.FOREST}
## The hamburger menu's settings, shown inline in labelled rows. World
## choices live in their own panel behind the new-world button; the
## parents' actions live on the ☰ panel's subpage behind the padlock row.
const WORLD_SECTIONS := [
	["Vzhled ovládání", [Action.AUTO_APPEARANCE, Action.LIGHT_APPEARANCE, Action.DARK_APPEARANCE]],
	# Fixed bilingual caption (never translated): a parent who cannot
	# read the current language must still find the switch at a glance.
	["Jazyk / Language", [Action.LANG_AUTO, Action.LANG_CS, Action.LANG_EN]],
	["Vzhled a výkon", [Action.SHADOWS_3D, Action.BATTERY, Action.PERFORMANCE_INFO]],
]
## The five finished worlds behind the new-world button, and nothing else.
const NEW_WORLD_ACTIONS := [Action.RESET, Action.GENERATE, Action.VILLAGE, Action.TOWN, Action.WATERSIDE]
## The parents' subpage tiles. Every one persists a device preference or
## leaves the game world, so every one is hold-gated like the others.
const PARENTS_ACTIONS := [Action.AUDIO, Action.UPDATE, Action.DIAGNOSTICS, Action.UPLOAD, Action.SKY_SETTINGS]
## Held for a moment (an adult's gesture) before they react.
const PARENT_ACTIONS := PARENTS_ACTIONS
## Language choices in one table (choice, own name, flag key): a third
## language later turns the row into "Auto + chosen language + list"
## without rewriting the menu.
const LANGUAGES := [
	{"choice": "auto", "name": "Auto", "flag": "globe"},
	{"choice": "cs", "name": "Čeština", "flag": "cz"},
	{"choice": "en", "name": "English", "flag": "gb"},
]
const LANGUAGE_ACTIONS := {Action.LANG_AUTO: "auto", Action.LANG_CS: "cs", Action.LANG_EN: "en"}


## The language row's buttons in table order — the one place the table
## becomes actions, so a new LANGUAGES entry appears in the menu (with
## its flag and name) without touching the builder or dispatch.
static func language_actions() -> Array:
	var actions: Array = []
	for entry in LANGUAGES:
		for action in LANGUAGE_ACTIONS:
			if LANGUAGE_ACTIONS[action] == entry["choice"]: actions.append(action)
	return actions
const HAND_MENU_ACTIONS := {Action.CINEMA: "cinema"}
## Quick buttons in the top row: the 2D map and the last used 3D view.
const VIEW_QUICK := [Action.VIEW_MAP, Action.VIEW_3D]
const AID_ACTIONS := [Action.GRID_AID, Action.MAGNET_AID, Action.SIDEWALK_AID]
## Hlavní lišta ve čtyřech blocích: ovládání | doprava a cesty | svět a život | historie.
const TOOLS := [Action.HAND, Action.RAIL_TOOLS, Action.ROADS, Action.SIGNS, Action.WATER, Action.WALKWAYS, Action.PASSENGERS, Action.PLACES, Action.LANDSCAPE, Action.ENVIRONMENT, Action.UNDO, Action.REDO]
const ICON_ACTIONS := {
	Action.MAGNET_AID: Icons.MAGNET_AID,
	Action.MUSIC: Icons.MUSIC,
	Action.WEATHER_CLEAR: Icons.WEATHER_CLEAR, Action.RAIN: Icons.RAIN, Action.SNOW: Icons.SNOW, Action.FOG: Icons.FOG,
	Action.PAUSE: Icons.PAUSE, Action.RESUME: Icons.PLAY,
	Action.TRAIN: Icons.TRAIN, Action.WAGON: Icons.WAGON, Action.MUSIC_ON: Icons.MUSIC, Action.MUSIC_OFF: Icons.MUSIC_OFF,
	Action.ROAD: Icons.ROAD, Action.FOREST_ROAD: Icons.FOREST_ROAD, Action.HAND: Icons.HAND, Action.CINEMA: Icons.CINEMA,
 Action.TRACK: Icons.TRACK,
 Action.CROSSING: Icons.CROSSING, Action.TUNNEL: Icons.TUNNEL, Action.BRIDGE: Icons.BRIDGE, Action.SWITCH: Icons.SWITCH,
 Action.REPAIR: Icons.REPAIR, Action.UNDO: Icons.UNDO, Action.REDO: Icons.REDO,
 Action.HOME: Icons.HOME, Action.WORLD: Icons.MENU, Action.UPDATE: Icons.DOWNLOAD, Action.AUDIO: Icons.MUSIC,Action.BATTERY: Icons.BATTERY, Action.DIAGNOSTICS: Icons.TABLET, Action.UPLOAD: Icons.UPLOAD, Action.SHADOWS_3D: Icons.VIEW_LANDSCAPE, Action.PERFORMANCE_INFO: Icons.TABLET, Action.VIEW_MAP: Icons.VIEW_MAP, Action.VIEW_3D: Icons.VIEW_LANDSCAPE, Action.VIEW_LANDSCAPE: Icons.VIEW_LANDSCAPE, Action.VIEW_CAB: Icons.VIEW_CAB, Action.CANCEL_RESET: Icons.CLOSE,
 Action.ENVIRONMENT: Icons.SUN, Action.SUMMER: Icons.SUN, Action.DAY: Icons.SUN, Action.LIGHT_APPEARANCE: Icons.SUN, Action.SEASON_AUTO: Icons.SEASON_AUTO,
 Action.EVENING: Icons.ENVIRONMENT, Action.NIGHT: Icons.MOON, Action.SKY_MODE: Icons.STAR, Action.SKY_SETTINGS: Icons.STAR, Action.DARK_APPEARANCE: Icons.MOON, Action.AUTO_APPEARANCE: Icons.AUTO,
	Action.BOAT: Icons.BOAT,
	Action.PIER: Icons.PIER
}
var _evening := false
var _day_phase := "day"
var _day_auto := false
var _sky_astronomical := true
var _season := "summer"
var _season_auto := false
var _season_auto_minutes := 10
## "Teď" mirror from Main: while active the "Teď" button glows golden
## and the real season/phase tiles only soft-glow.
var _real_now_active := false
var _weather := "clear"
var _appearance_mode := "auto"
var _dark := false
var _music_enabled := true
## Pomocníci lišty: skupiny (Action) a jejich volby zpřístupní i testy.
static func group_keys() -> Array:
	var keys: Array = GROUP_ROWS.keys()
	keys.append(Action.WORLD)
	keys.append(Action.NEW_WORLD)
	return keys


static func group_options(group: int) -> Array:
	var options: Array = []
	if group == Action.WORLD:
		for section in WORLD_SECTIONS:
			options.append_array(language_actions() if str(section[0]) == "Jazyk / Language" else section[1])
		options.append(Action.PARENTS_MENU)
		options.append(Action.MENU_BACK)
		options.append_array(PARENTS_ACTIONS)
	elif group == Action.NEW_WORLD:
		options.append_array(NEW_WORLD_ACTIONS)
	elif GROUP_ROWS.has(group):
		for row in GROUP_ROWS[group]: options.append_array(row)
	return options


## The picker group an action belongs to, or Action.NONE for a main tool.
static func group_of(action: int) -> int:
	for group in GROUP_ROWS:
		for row in GROUP_ROWS[group]:
			if row.has(action): return group
	return Action.NONE


## Grid aid: 0 off, 1 right angles, 2 right angles and 45° diagonals.
var grid_mode := 0
var grid_enabled: bool:
	get: return grid_mode > 0
	set(value): grid_mode = 1 if value else 0
var magnet_enabled := false
## Footpaths beside a new road: 0 none, 1 on the right of the stroke, 2 on both sides.
var sidewalk_mode := 0
var hand_magnet_visible := false
signal aids_changed

var _battery_saver := false
var _shadows_3d := true
var _performance_info := false
var _performance_label: Label
var _upload_enabled := false
var reset_pending := false

var _panel: PanelContainer
var _buttons: Dictionary = {}
var _tool := Action.HAND
var _grid: GridContainer
var _aid_panel: Panel
var _surface: StyleBoxFlat
var _ui_scale := 1.0
var _home: ToolButton
var _zoom_was_visible := false
var _view_map: ToolButton
## Empty cells that set the hand, the transport block and undo/redo apart in a single-row toolbar.
var _tool_spacers: Array = []
## Soft plate behind the five transport buttons, drawn only in a single-row toolbar.
var _transport_band := false
var _band_style := StyleBoxFlat.new()
var _view_3d: ToolButton
var _view_mode := 0
var _last_3d := 1
var cab_available := false
var _pause: ToolButton
var _music: ToolButton
var _music_controls: Control
var _sound: Node
var _simulation_paused := false
var _hand_flash: Tween
var _reset: ToolButton
var _new_world: ToolButton
## The ☰ panel's two pages and its scroll viewports; the parents page
## carries its back row outside the scroll so it always stays visible.
var _settings_scroll: ScrollContainer
var _parents_page: VBoxContainer
var _parents_scroll: ScrollContainer
var _new_world_scroll: ScrollContainer
var _parents_page_open := false
## Tile button -> the scroll viewport that clips it (hit-testing guard).
var _scroll_of_action: Dictionary = {}
## Source caption per entry of _world_captions, in the same order.
var _world_caption_keys: Array[String] = []
## Top-row metrics of the current layout, in logical pixels.
var _top_small_gap := 6.0
var _top_wide_gap := 24.0
var _top_button_size := 60.0
var _ui_root: Control
var _save_notice: Label
var _play_notice: Label
var _play_notice_timer: Timer
var _reset_overlay: Control
var _reset_panel: Panel
var _reset_message: Label
## The picture of the settlement that is just being built, in the place of the two buttons.
var _building_picture: ToolButton
var _remove: Control
var _zoom_control: Control
var _environment_overlay: Control
var _environment_panel: PanelContainer
var _environment_rows: Array[GridContainer] = []
## Speed choices under the season row, shown only while automatic cycling runs.
var _season_speed_row: HBoxContainer
## II-F day row grid (Ráno, Den, Večer, Noc, Automaticky in one row).
var _day_phase_grid: GridContainer
var _environment_labels: Array[Label] = []
var _version_label: Label
## Current language choice (auto/cs/en) mirrored from Main; labels are
## re-read through tr() on refresh, so the choice itself is only state.
var _language_choice := "auto"
## Czech source keys of the notices currently on screen (the play notice
## may carry format args); re-read through tr() on a language switch so
## a visible notice changes language with everything else. The legacy
## string setters clear them: a directly set text is never re-translated.
var _play_notice_key := ""
var _play_notice_args: Array = []
var _save_notice_key := ""
var _world_captions: Array[Label] = []
var _environment_label_keys: Array[String] = []
## Czech source lines of the new-world confirmation currently shown.
var _reset_lines: Array[String] = []
var _group_panels: Dictionary = {}
var _hand_panel: PanelContainer
## Vánoční tlačítko v levém horním rohu: vidět jen v zimě v prosinci, připluje po zobrazení.
var _christmas_button: ToolButton
var _christmas_offered := false
var _christmas_active := false
var _christmas_rest := Vector2.ZERO
var _christmas_flight: Tween
## The option each picker shows as selected: the last one chosen in its group.
var _group_last := {Action.RAIL_TOOLS: Action.TRACK, Action.ROADS: Action.ROAD, Action.SIGNS: Action.SIGN_MAIN, Action.WATER: Action.STREAM, Action.WALKWAYS: Action.WALKWAY, Action.PASSENGERS: Action.PERSON, Action.PLACES: Action.COTTAGE, Action.LANDSCAPE: Action.FOREST, Action.WORLD: Action.RESET, Action.NEW_WORLD: Action.NONE}


func _ready() -> void:
	layer = 20
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Every toolbar text goes through tr() by hand (Main's notices too,
	# since step 2 part A); native auto-translation stays off under this
	# root so formatted texts are never translated twice.
	root.auto_translate_mode = Control.AUTO_TRANSLATE_MODE_DISABLED
	_ui_root = root
	add_child(root)
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_surface = StyleBoxFlat.new()
	_surface.bg_color = Color("f2e8ce")
	_surface.set_corner_radius_all(20)
	_surface.set_content_margin_all(8.0)
	_panel.add_theme_stylebox_override("panel", _surface)
	_grid = GridContainer.new()
	_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grid.add_theme_constant_override("h_separation", 6)
	_grid.add_theme_constant_override("v_separation", 6)
	_panel.add_child(_grid)
	# The transport band is drawn by the grid, beneath its buttons; children redraw it when they move.
	_grid.draw.connect(_draw_transport_band)
	_grid.sort_children.connect(_grid.queue_redraw)
	_band_style.bg_color = Color("4d6343", 0.08)
	for action in TOOLS:
		var button := ToolButton.new()
		button.action = action
		button.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(68, 80)
		if action == Action.UNDO: _add_tool_spacer()
		_grid.add_child(button)
		_buttons[action] = button
		if action == Action.HAND or action == Action.WALKWAYS: _add_tool_spacer()
	_home = ToolButton.new()
	_home.action = Action.HOME
	_home.icon_only = true
	_home.tooltip_text = tr("Ke kolejišti")
	_home.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_home.focus_mode = Control.FOCUS_NONE
	root.add_child(_home)
	_home.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_buttons[Action.HOME] = _home
	_reset = ToolButton.new()
	_reset.action = Action.WORLD
	_reset.icon_only = true
	_reset.tooltip_text = tr("Nabídka hry")
	_reset.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reset.focus_mode = Control.FOCUS_NONE
	root.add_child(_reset)
	_reset.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_buttons[Action.WORLD] = _reset
	_new_world = ToolButton.new()
	_new_world.action = Action.NEW_WORLD
	_new_world.icon_only = true
	_new_world.tooltip_text = tr("Nový svět")
	_new_world.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_new_world.focus_mode = Control.FOCUS_NONE
	root.add_child(_new_world)
	_new_world.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_buttons[Action.NEW_WORLD] = _new_world
	for quick in VIEW_QUICK:
		var button := ToolButton.new()
		button.action = quick
		button.icon_only = true
		button.tooltip_text = tr("Mapa 2D") if quick == Action.VIEW_MAP else tr("Krajina 3D")
		button.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.focus_mode = Control.FOCUS_NONE
		root.add_child(button)
		button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		_buttons[quick] = button
	_view_map = _buttons[Action.VIEW_MAP]
	_view_3d = _buttons[Action.VIEW_3D]
	_pause = ToolButton.new()
	_pause.action = Action.PAUSE
	_pause.icon_only = true
	_pause.tooltip_text = tr("Pozastavit provoz")
	_pause.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause.focus_mode = Control.FOCUS_NONE
	root.add_child(_pause)
	_pause.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_buttons[Action.PAUSE] = _pause
	_music = ToolButton.new()
	_music.action = Action.MUSIC
	_music.icon_only = true
	_music.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_music.focus_mode = Control.FOCUS_NONE
	root.add_child(_music)
	_music.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_buttons[Action.MUSIC] = _music
	_aid_panel = Panel.new()
	_aid_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_aid_panel.add_theme_stylebox_override("panel", _surface)
	root.add_child(_aid_panel)
	for aid in AID_ACTIONS:
		var button := ToolButton.new()
		button.action = aid
		button.icon_only = true
		button.tooltip_text = {Action.GRID_AID: _grid_tooltip(), Action.MAGNET_AID: tr("Magnet"), Action.SIDEWALK_AID: tr("Chodník u silnice")}[aid]
		button.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.focus_mode = Control.FOCUS_NONE
		_aid_panel.add_child(button)
		_buttons[aid] = button
	_christmas_button = ToolButton.new()
	_christmas_button.action = Action.CHRISTMAS
	_christmas_button.icon_only = true
	_christmas_button.tooltip_text = tr("Vánoční mód")
	_christmas_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_christmas_button.focus_mode = Control.FOCUS_NONE
	_christmas_button.visible = false
	root.add_child(_christmas_button)
	_christmas_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_buttons[Action.CHRISTMAS] = _christmas_button
	_save_notice = Label.new()
	_save_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_save_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_save_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_save_notice.add_theme_color_override("font_color", Color("6b4937"))
	_save_notice.hide()
	root.add_child(_save_notice)
	_save_notice.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_play_notice = Label.new()
	_play_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_play_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_play_notice.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_play_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_play_notice.add_theme_color_override("font_color", Color("6b4937"))
	_play_notice.add_theme_color_override("font_shadow_color", Color("fff3d4"))
	_play_notice.add_theme_constant_override("shadow_outline_size", 4)
	# An opaque plate with padding: the reminder stays readable over
	# whatever it lies on (a panel's tiles) in both appearances.
	var notice_plate := StyleBoxFlat.new()
	notice_plate.bg_color = Color("f2e8ce")
	notice_plate.set_corner_radius_all(10)
	_play_notice.add_theme_stylebox_override("normal", notice_plate)
	_play_notice.hide()
	root.add_child(_play_notice)
	_play_notice.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_performance_label = Label.new()
	_performance_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_performance_label.add_theme_color_override("font_color", Color("fff3d4"))
	_performance_label.add_theme_stylebox_override("normal", StyleBoxFlat.new())
	_performance_label.add_theme_font_size_override("font_size", 15)
	_performance_label.hide()
	root.add_child(_performance_label)
	_performance_label.position = Vector2(12, 8)
	_play_notice_timer = Timer.new()
	_play_notice_timer.one_shot = true
	_play_notice_timer.wait_time = 3.0
	_play_notice_timer.timeout.connect(_expire_play_notice)
	add_child(_play_notice_timer)
	_remove = preload("res://scripts/remove_target.gd").new()
	root.add_child(_remove)
	_zoom_control = preload("res://scripts/zoom_control.gd").new()
	root.add_child(_zoom_control)
	_zoom_control.zoom_requested.connect(func(value: float): zoom_requested.emit(value))
	_zoom_control.reset_requested.connect(func(): zoom_reset_requested.emit())
	_zoom_control.visibility_changed.connect(_layout_aids)
	for group in group_keys():
		if group == Action.WORLD: _group_panels[group] = _build_world_panel(root)
		elif group == Action.NEW_WORLD: _group_panels[group] = _build_new_world_panel(root)
		else: _group_panels[group] = _build_picker(root, GROUP_ROWS[group])
	_hand_panel = _build_picker(root, [HAND_MENU_ACTIONS.keys()])
	_build_environment_menu(root)
	_build_reset_confirmation(root)
	_music_controls = preload("res://scripts/music_controls.gd").new()
	_music_controls.toolbar = self
	root.add_child(_music_controls)
	set_tool(Action.HAND)
	set_can_undo(false)
	set_can_redo(false)
	get_viewport().size_changed.connect(_layout)
	_grid.minimum_size_changed.connect(_layout)
	_grid.sort_children.connect(_layout_aids)
	_refresh_tooltips()
	_layout()


func _add_tool_spacer() -> void:
	var spacer := ToolSpacer.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grid.add_child(spacer)
	_tool_spacers.append(spacer)


## Soft plate behind the transport block (Railway to Walkways) in a single row.
## Only drawn, never hit-tested, so it cannot change which button takes a touch.
func _draw_transport_band() -> void:
	if not _transport_band: return
	var first: Control = _buttons[Action.RAIL_TOOLS]
	var last: Control = _buttons[Action.WALKWAYS]
	var pad := 5.0 * _ui_scale
	var band := Rect2(first.position - Vector2(pad, pad), Vector2(last.position.x + last.size.x - first.position.x + pad * 2.0, first.size.y + pad * 2.0))
	_grid.draw_style_box(_band_style, band)


func _layout_aids() -> void:
	var first := AID_ACTIONS.size()
	var shown: Array = []
	for slot in AID_ACTIONS.size():
		var candidate: ToolButton = _buttons[AID_ACTIONS[slot]]
		if not candidate.visible: continue
		first = mini(first, slot)
		shown.append(candidate)
	if shown.is_empty():
		_aid_panel.hide()
		return

	var viewport_width := get_viewport().get_visible_rect().size.x
	var history: Rect2 = _buttons[Action.UNDO].get_global_rect().merge(_buttons[Action.REDO].get_global_rect())
	var padding := 6.0 * _ui_scale
	var gap := 4.0 * _ui_scale
	var bottom := _panel.get_global_rect().position.y - gap
	var top_limit := _reset.get_global_rect().end.y + gap
	var slot_count := AID_ACTIONS.size()
	var button_size := minf(48.0 * _ui_scale, bottom - top_limit - 2.0 * padding)
	button_size = minf(button_size, (viewport_width - 4.0 * padding - (slot_count - 1) * gap) / slot_count)
	if button_size <= 0.0:
		_aid_panel.hide()
		return
	var stride := button_size + gap
	var height := button_size + 2.0 * padding
	# The centred row is the Grid and Magnet pair. Shown aids take the next free slot, so a hidden one leaves no gap.
	var row_width := 2.0 * stride - gap + 2.0 * padding
	var left := clampf(history.get_center().x - row_width * 0.5, padding, viewport_width - padding - row_width)
	var plate := Rect2(left + first * stride, bottom - height, (shown.size() - 1) * stride + height, height)
	if _tool == Action.HAND:
		# In short windows the drop target can be at the same height as the panel.
		var drop_area: Rect2 = _remove.get_global_rect().grow(8.0 * _ui_scale)
		if plate.intersects(drop_area):
			plate.position.x = minf(drop_area.end.x + gap, viewport_width - padding - plate.size.x)
	_aid_panel.position = plate.position
	_aid_panel.size = plate.size
	for index in shown.size():
		var button: ToolButton = shown[index]
		button.position = Vector2(padding + index * stride, padding)
		button.size = Vector2.ONE * button_size
		button.queue_redraw()
	# The temporary zoom controls take precedence if there is only room for one.
	_aid_panel.visible = not (_zoom_control.is_visible_in_tree() and plate.intersects(_zoom_control.get_global_rect()))


func _layout() -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	var viewport_width := viewport_size.x
	# Canvas Items zachovává logické rozlišení i v malém okně. Tlačítka mají
	# zůstat velká na obrazovce, nikoli se zmenšit spolu s loukou.
	var scale := maxf(1.0, viewport_width / maxf(1.0, get_window().size.x))
	_ui_scale = scale
	var available := viewport_width / scale
	var compact := available < 600.0 or viewport_size.y / scale < 500.0
	# The speed row makes the environment panel one row taller; on a short
	# (but not compact) window it would climb over the bottom toolbar.
	var env_compact := compact or (_season_auto and viewport_size.y / scale < 570.0)
	var button_size := Vector2(48, 58) if compact else Vector2(68, 80)
	var main_size := Vector2(44, 58) if compact else button_size
	var tool_gap := 3 if compact else 6
	var picker_margin := 6.0 if compact else 8.0
	var picker_gap := 4.0 if compact else 6.0
	# Picker rows stay whole; only on a very narrow window do their buttons narrow to fit.
	var row_count := widest_picker_row()
	var option_width := minf(button_size.x, (available - 24.0 - picker_margin * 2.0 - (row_count - 1) * picker_gap) / row_count)
	# Top row groups (left to right): [2D, 3D, home] wide [pause] wide
	# [music, new world, ☰], with the original small and wide gaps. Only
	# when the row cannot fit at full size do both gaps shrink together
	# (the wide gap stays twice the small one, never equal), and only
	# below that do the buttons themselves shrink, so every button
	# stays on screen with a usable target at the smallest window.
	var top_base := 48.0 if compact else 60.0
	var top_small := 6.0
	var top_wide := 12.0 if compact else 24.0
	# With the Christmas button offered it is sized together with the
	# seven row buttons (eight in all): left margin, the button, its
	# 8 px gap, the row and the right margin must fit the width.
	var button_count := 8.0 if _christmas_offered else 7.0
	var side_margins := 32.0 if _christmas_offered else 12.0
	if button_count * top_base + 4.0 * top_small + 2.0 * top_wide + side_margins > available:
		var gap_total := available - side_margins - button_count * top_base
		if gap_total >= 16.0:
			top_small = floorf(gap_total / 8.0)
			top_wide = top_small * 2.0
		else:
			top_small = 3.0
			top_wide = 6.0
			top_base = floorf((available - side_margins - (4.0 * top_small + 2.0 * top_wide)) / button_count)
			if top_base < 32.0:
				top_base = 32.0
				top_small = 2.0
				top_wide = 4.0
	_top_button_size = top_base
	_top_small_gap = top_small
	_top_wide_gap = top_wide
	_surface.set_corner_radius_all(roundi(20 * scale))
	_surface.set_content_margin_all(8.0 * scale)
	_grid.add_theme_constant_override("h_separation", roundi(tool_gap * scale))
	_grid.add_theme_constant_override("v_separation", roundi(6 * scale))
	for action in _buttons:
		var button: ToolButton = _buttons[action]
		button.ui_scale = scale
		if action in AID_ACTIONS: continue
		var target := button_size
		if action in TOOLS: target = main_size
		if group_of(action) != Action.NONE or HAND_MENU_ACTIONS.has(action): target = Vector2(option_width, 52.0 if compact else button_size.y)
		if compact and CHARACTER_ACTIONS.has(action): target = Vector2(minf(44.0, option_width), 52)
		if _environment_action(action): target = Vector2(48, 44) if env_compact else Vector2(68, 80)
		# "Teď" spans the whole environment panel width (five tiles + gaps).
		if action == Action.ENVIRONMENT_NOW: target = Vector2(264, 44) if env_compact else Vector2(364, 52)
		if APPEARANCE_ACTIONS.has(action) or PRESET_ACTIONS.has(action) or LANGUAGE_ACTIONS.has(action) or action in [Action.RESET, Action.GENERATE, Action.UPDATE, Action.AUDIO, Action.BATTERY, Action.SHADOWS_3D, Action.PERFORMANCE_INFO, Action.DIAGNOSTICS, Action.UPLOAD, Action.SKY_SETTINGS, Action.CONFIRM_RESET, Action.CANCEL_RESET]:
			target.x = 92.0 if compact else 136.0
		if button.icon_only: target = Vector2.ONE * top_base
		if compact and (APPEARANCE_ACTIONS.has(action) or PRESET_ACTIONS.has(action) or action in [Action.RESET, Action.GENERATE, Action.UPDATE, Action.AUDIO, Action.BATTERY, Action.SHADOWS_3D, Action.PERFORMANCE_INFO, Action.DIAGNOSTICS, Action.UPLOAD, Action.SKY_SETTINGS, Action.LANG_AUTO, Action.LANG_CS, Action.LANG_EN]): target.y = 44  # Four rows still fit a phone.
		if button.custom_minimum_size != target * scale:
			button.custom_minimum_size = target * scale
		button.queue_redraw()
	# Groups from the right: [☰, new world, music] wide [pause] wide
	# [home, 3D, 2D (the view)] — the original small and wide gaps; the
	# bottom bar below keeps its own group gap untouched.
	var group_gap := 12.0 if compact else 24.0
	var right := -12.0 * scale
	var gaps_before := {_new_world: top_small, _music: top_small, _pause: top_wide, _home: top_wide, _view_3d: top_small, _view_map: top_small}
	for button in [_reset, _new_world, _music, _pause, _home, _view_3d, _view_map]:
		if gaps_before.has(button): right -= gaps_before[button] * scale
		button.offset_right = right
		button.offset_left = right - button.custom_minimum_size.x
		button.offset_top = 12 * scale
		button.offset_bottom = button.offset_top + button.custom_minimum_size.y
		right = button.offset_left
	# On narrow displays, use a second row instead of covering the home/reset buttons.
	_zoom_control.ui_scale = scale
	# In December the Christmas button takes the top left corner; the zoom plate and the FPS text move beside it.
	var christmas_gap := _christmas_button.custom_minimum_size.x + 8 * scale if _christmas_offered else 0.0
	_christmas_rest = Vector2(12, 12) * scale
	_christmas_button.size = _christmas_button.custom_minimum_size
	if not _christmas_flying(): _christmas_button.position = _christmas_rest
	_zoom_control.size = Vector2(minf(308, available - 24), 56) * scale
	var zoom_top := 12.0 if _view_map.offset_left + viewport_width >= _zoom_control.size.x + 24 * scale + christmas_gap else 24.0 + button_size.y
	_zoom_control.position = Vector2(12 * scale + (christmas_gap if zoom_top == 12.0 else 0.0), zoom_top * scale)
	_zoom_control.queue_redraw()
	_save_notice.add_theme_font_size_override("font_size", roundi(16 * _ui_scale))
	_save_notice.offset_left = 12 * _ui_scale
	_save_notice.offset_right = -12 * _ui_scale
	_save_notice.offset_top = (24 + button_size.y) * scale
	_save_notice.offset_bottom = (96 + button_size.y) * scale
	# Remove target: top centre, left of the top-right buttons in narrow windows.
	var remove_size := 2.0 * 38.0 * 1.4 * scale
	var free_right := _view_map.offset_left + viewport_width - 12 * scale
	var remove_below := free_right < remove_size + 12 * scale
	var remove_x := viewport_width * 0.5 if remove_below else clampf(viewport_width * 0.5, remove_size * 0.5 + 12 * scale, free_right - remove_size * 0.5)
	_remove.ui_scale = scale
	_remove.position = Vector2(remove_x - remove_size * 0.5, (24 + button_size.y if remove_below else 12) * scale)
	_remove.size = Vector2(remove_size, remove_size)
	var count := TOOLS.size()
	var max_columns := clampi(floori((available - 40 + tool_gap) / (main_size.x + tool_gap)), 1, count)
	# A single row has gaps between the blocks; wrapped rows have none.
	var set_apart := max_columns >= count and (count * (main_size.x + tool_gap) + _tool_spacers.size() * (group_gap - tool_gap) + 40 - tool_gap) <= available
	var spacer_width := maxf(0.0, group_gap - 2.0 * tool_gap)
	for spacer in _tool_spacers:
		spacer.visible = set_apart
		spacer.custom_minimum_size = Vector2(spacer_width * scale, 0)
		spacer.ui_scale = scale
		spacer.queue_redraw()
	_transport_band = set_apart
	_band_style.set_corner_radius_all(roundi(14 * scale))
	_grid.queue_redraw()
	# Wrapped rows share the buttons evenly (6 + 6 rather than 11 + 1).
	var columns: int = (count + _tool_spacers.size()) if set_apart else ceili(float(count) / ceili(float(count) / max_columns))
	if _grid.columns != columns:
		_grid.columns = columns
	var rows := ceili(float(count) / mini(columns, count))
	var width := ((count if set_apart else columns) * main_size.x + ((columns - 1) * tool_gap) + (_tool_spacers.size() * spacer_width if set_apart else 0.0) + 16) * _ui_scale
	var height := (rows * button_size.y + (rows - 1) * 6 + 16) * _ui_scale
	_panel.offset_left = 12 * _ui_scale
	_panel.offset_right = 12 * _ui_scale + width
	_panel.offset_top = -height - 20 * _ui_scale
	_panel.offset_bottom = -20 * _ui_scale
	_panel.set_deferred("size", Vector2(width, height))
	_layout_aids()
	for group in _group_panels:
		var panel: PanelContainer = _group_panels[group]
		panel.get_theme_stylebox("panel").set_content_margin_all(picker_margin * scale)
		if group == Action.WORLD or group == Action.NEW_WORLD:
			var tile_w := 92.0 if compact else 136.0
			var menu_width := (3.0 * tile_w + 2.0 * picker_gap + picker_margin * 2.0) * scale
			var anchor_button: ToolButton = _new_world if group == Action.NEW_WORLD else _reset
			var menu_top: float = anchor_button.get_global_rect().end.y + 4 * scale
			var content_height := 0.0
			if group == Action.NEW_WORLD:
				var new_grid: GridContainer = _new_world_scroll.get_child(0)
				new_grid.columns = mini(new_grid.get_child_count(), 3)
				new_grid.add_theme_constant_override("h_separation", roundi(picker_gap * scale))
				new_grid.add_theme_constant_override("v_separation", roundi(picker_gap * scale))
				content_height = new_grid.get_combined_minimum_size().y
			else:
				for caption in _world_captions:
					caption.add_theme_font_size_override("font_size", roundi((13 if compact else 15) * scale))
				if _version_label != null:
					_version_label.add_theme_font_size_override("font_size", roundi((12 if compact else 14) * scale))
				var column: VBoxContainer = _settings_scroll.get_child(0)
				column.add_theme_constant_override("separation", roundi(picker_gap * scale))
				for child in column.get_children():
					if child is GridContainer:
						child.columns = mini(child.get_child_count(), 3)
						child.add_theme_constant_override("h_separation", roundi(picker_gap * scale))
						child.add_theme_constant_override("v_separation", roundi(picker_gap * scale))
				# Whole pixels, as containers round: a page 1 px short would scroll.
				var row_height := ceilf((44.0 if compact else 52.0) * scale)
				var row_width := (3.0 * tile_w + 2.0 * picker_gap) * scale
				_buttons[Action.PARENTS_MENU].custom_minimum_size = Vector2(row_width, row_height)
				_buttons[Action.MENU_BACK].custom_minimum_size = Vector2(row_width, row_height)
				_parents_page.add_theme_constant_override("separation", roundi(picker_gap * scale))
				var parents_grid: GridContainer = _parents_scroll.get_child(0)
				parents_grid.columns = mini(parents_grid.get_child_count(), 3)
				parents_grid.add_theme_constant_override("h_separation", roundi(picker_gap * scale))
				parents_grid.add_theme_constant_override("v_separation", roundi(picker_gap * scale))
				if _parents_page_open:
					content_height = _buttons[Action.MENU_BACK].custom_minimum_size.y + _world_captions.back().get_combined_minimum_size().y + parents_grid.get_combined_minimum_size().y + _parents_page.get_theme_constant("separation") * 2.0
				else:
					content_height = column.get_combined_minimum_size().y
			# Grows to its page, never beyond the window: then the page scrolls.
			var menu_height := maxf(0.0, minf(content_height + picker_margin * 2.0 * scale, viewport_size.y - menu_top - 12 * scale))
			_settle_scrolls(panel, menu_height - picker_margin * 2.0 * scale)
			panel.size = Vector2(menu_width, menu_height)
			# A page that really scrolls is wider by its scrollbar; it grows to the left.
			menu_width = panel.size.x
			var menu_anchor: Vector2 = anchor_button.get_global_rect().get_center()
			panel.position = Vector2(clampf(menu_anchor.x - menu_width * 0.5, 12 * scale, viewport_width - menu_width - 12 * scale), menu_top)
			continue
		var picker_size := _fit_picker(panel, GROUP_ROWS[group], picker_margin * scale, picker_gap * scale)
		var group_anchor: Vector2 = _buttons[group].get_global_rect().get_center()
		panel.position = Vector2(clampf(group_anchor.x - picker_size.x * 0.5, 12 * scale, viewport_width - picker_size.x - 12 * scale), _picker_top(picker_size.y, scale))
	var hand_size := _fit_picker(_hand_panel, [HAND_MENU_ACTIONS.keys()], picker_margin * scale, picker_gap * scale)
	var hand_anchor: Vector2 = _buttons[Action.HAND].get_global_rect().get_center()
	_hand_panel.position = Vector2(clampf(hand_anchor.x - hand_size.x * 0.5, 12 * scale, viewport_width - hand_size.x - 12 * scale), _picker_top(hand_size.y, scale))
	_environment_panel.get_theme_stylebox("panel").set_content_margin_all(8 * scale)
	for row in _environment_rows: row.add_theme_constant_override("h_separation", roundi(6 * scale))
	if _season_speed_row != null: _season_speed_row.add_theme_constant_override("separation", roundi(6 * scale))
	for label in _environment_labels:
		label.add_theme_font_size_override("font_size", roundi((12 if env_compact else 16) * scale))
		# Compact short windows drop the captions (the tiles are
		# picture-first) so the taller menu with "Teď" still fits
		# above the bottom toolbar.
		label.visible = not env_compact
	_environment_panel.get_child(0).add_theme_constant_override("separation", roundi((2 if env_compact else 4) * scale))
	var environment_size := _environment_panel.get_combined_minimum_size()
	_environment_panel.size = environment_size
	var environment_anchor: Vector2 = _buttons[Action.ENVIRONMENT].get_global_rect().get_center()
	_environment_panel.position = Vector2(clampf(environment_anchor.x - environment_size.x * 0.5, 8 * scale, viewport_width - environment_size.x - 8 * scale), clampf(viewport_size.y + _panel.offset_top - environment_size.y - 8 * scale, 8 * scale, maxf(8 * scale, viewport_size.y - environment_size.y - 8 * scale)))
	_play_notice.add_theme_font_size_override("font_size", roundi(18 * _ui_scale))
	var notice_plate_now: StyleBoxFlat = _play_notice.get_theme_stylebox("normal")
	notice_plate_now.content_margin_left = 14 * _ui_scale
	notice_plate_now.content_margin_right = 14 * _ui_scale
	notice_plate_now.content_margin_top = 7 * _ui_scale
	notice_plate_now.content_margin_bottom = 7 * _ui_scale
	notice_plate_now.set_corner_radius_all(roundi(10 * _ui_scale))
	_performance_label.add_theme_font_size_override("font_size", roundi(15 * _ui_scale))
	# A dim plate keeps the numbers readable on grass, snow and sky alike.
	var plate: StyleBoxFlat = _performance_label.get_theme_stylebox("normal")
	plate.bg_color = Color(0.12, 0.14, 0.13, 0.55)
	plate.set_corner_radius_all(roundi(8 * _ui_scale))
	plate.content_margin_left = 8 * _ui_scale
	plate.content_margin_right = 8 * _ui_scale
	plate.content_margin_top = 3 * _ui_scale
	plate.content_margin_bottom = 3 * _ui_scale
	_place_performance_label()
	_play_notice.offset_left = 12 * _ui_scale
	_play_notice.offset_right = -12 * _ui_scale
	_play_notice.offset_top = -height - 92 * _ui_scale
	_play_notice.offset_bottom = -height - 24 * _ui_scale
	# An open top-right panel must not cover the notice (the parents'
	# hold reminder): draw it inside the panel's bottom edge instead
	# (show_play_notice raises it above the panel in draw order), sized
	# to its text. Above the panel there is no room — the panel starts
	# right under the top row.
	for panel_group in [Action.WORLD, Action.NEW_WORLD]:
		var open_panel: PanelContainer = _group_panels.get(panel_group)
		if open_panel == null or not open_panel.visible: continue
		var notice_rect := Rect2(0, viewport_size.y - height - 92 * scale, viewport_size.x, 68 * scale)
		if open_panel.get_global_rect().intersects(notice_rect):
			var panel_bottom := open_panel.position.y + open_panel.size.y
			var inside_bottom := viewport_size.y - panel_bottom + 6 * scale
			_play_notice.offset_bottom = -inside_bottom
			_play_notice.offset_top = -inside_bottom - maxf(_play_notice.get_combined_minimum_size().y, 40 * scale)
	var dialog_size := Vector2(minf(380, available - 24), 230 if compact else 260) * scale
	_reset_panel.position = (viewport_size - dialog_size) * 0.5
	_reset_panel.size = dialog_size
	_reset_message.add_theme_font_size_override("font_size", roundi(18 * scale))
	_reset_message.position = Vector2(16, 16) * scale
	_reset_message.size = Vector2(dialog_size.x - 32 * scale, dialog_size.y - (button_size.y + 46) * scale)
	var choice_size: Vector2 = _buttons[Action.CANCEL_RESET].custom_minimum_size
	for i in 2:
		var button: ToolButton = _buttons[Action.CANCEL_RESET if i == 0 else Action.CONFIRM_RESET]
		button.size = choice_size
		button.position = Vector2((dialog_size.x - 2 * choice_size.x - 8 * scale) * 0.5 + i * (choice_size.x + 8 * scale), dialog_size.y - choice_size.y - 16 * scale)
	_building_picture.ui_scale = _buttons[Action.CANCEL_RESET].ui_scale
	_building_picture.size = choice_size
	_building_picture.position = Vector2((dialog_size.x - choice_size.x) * 0.5, dialog_size.y - choice_size.y - 16 * scale)
	_music_controls.layout()


## A ScrollContainer that was never laid out has no height, so it asks for a scrollbar
## and its width, and the panel would open too wide. Give it its height first.
func _settle_scrolls(panel: PanelContainer, inner_height: float) -> void:
	for scroll: ScrollContainer in panel.find_children("*", "ScrollContainer", true, false):
		if not scroll.visible: continue
		var height := inner_height
		if scroll == _parents_scroll:
			for other: Control in _parents_page.get_children():
				if other != scroll: height -= other.get_combined_minimum_size().y + _parents_page.get_theme_constant("separation")
		scroll.size.y = maxf(0.0, height)
		scroll.update_minimum_size()


## The longest row of any picker, which sets how narrow its buttons may get.
static func widest_picker_row() -> int:
	var widest := 1
	for group in GROUP_ROWS:
		for row in GROUP_ROWS[group]: widest = maxi(widest, row.size())
	return widest


## Sets a picker's margins and row spacing and returns its size from the buttons' minimum sizes.
func _fit_picker(panel: PanelContainer, rows: Array, margin: float, gap: float) -> Vector2:
	var column: VBoxContainer = panel.get_child(0)
	column.add_theme_constant_override("separation", roundi(gap))
	for line in column.get_children(): line.add_theme_constant_override("separation", roundi(gap))
	panel.get_theme_stylebox("panel").set_content_margin_all(margin)
	var picker_size := _picker_size(rows, margin, gap)
	panel.size = picker_size
	return picker_size


## Width of the widest row plus margins, and the rows stacked with gaps.
func _picker_size(rows: Array, margin: float, gap: float) -> Vector2:
	var widest := 0.0
	var height := 0.0
	var lines := 0
	for row: Array in rows:
		var row_width := 0.0
		var row_height := 0.0
		var shown := 0
		for action in row:
			# A hidden button (Sněhošlápek outside winter) takes no room.
			if not _buttons[action].visible: continue
			var minimum: Vector2 = _buttons[action].custom_minimum_size
			row_width += minimum.x + (gap if shown > 0 else 0.0)
			row_height = maxf(row_height, minimum.y)
			shown += 1
		if shown == 0: continue
		widest = maxf(widest, row_width)
		height += row_height
		lines += 1
	height += gap * maxf(0.0, lines - 1)
	return Vector2(widest + margin * 2.0, height + margin * 2.0)


## Top edge of a picker that sits just above the bottom bar, never above the home button.
func _picker_top(height: float, scale: float) -> float:
	var bottom := get_viewport().get_visible_rect().size.y + _panel.offset_top - 8.0 * scale
	return maxf(bottom - height, _home.get_global_rect().end.y + scale)


## Shown while an existing object is carried; returns whether it hovers the target.
func update_remove(carrying: bool, screen_pos: Vector2) -> bool:
	_remove.active = carrying
	_remove.hot = carrying and _remove.contains_point(screen_pos)
	return _remove.hot


func remove_contains(screen_pos: Vector2) -> bool:
	return _remove.contains_point(screen_pos)


func ui_scale() -> float:
	return _ui_scale


func panel_rect() -> Rect2:
	return _panel.get_global_rect()


func home_rect() -> Rect2:
	return _home.get_global_rect()


func action_rect(action: int) -> Rect2:
	return _buttons[action].get_global_rect() if _buttons.has(action) else Rect2()


func is_action_visible(action: int) -> bool:
	return _buttons.has(action) and _buttons[action].is_visible_in_tree()


func connect_action_visibility(action: int, callback: Callable) -> void:
	if _buttons.has(action): _buttons[action].visibility_changed.connect(callback)


func top_button_rects() -> Array[Rect2]:
	return [_pause.get_global_rect(), _home.get_global_rect(), _reset.get_global_rect(), _new_world.get_global_rect()]


func avoid_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = [_panel.get_global_rect(), _home.get_global_rect(), _reset.get_global_rect(), _new_world.get_global_rect(), _pause.get_global_rect(), _music.get_global_rect()]
	if _zoom_control.visible: rects.append(_zoom_control.get_global_rect())
	return rects


func remove_hot() -> bool:
	return _remove != null and _remove.hot


func zoom_control() -> Control:
	return _zoom_control


func music_controls() -> Control:
	return _music_controls


## Part of the screen no toolbar button covers: below the top-right buttons and
## above the bottom panel, so a fitted scene is never hidden behind controls.
func safe_view_rect() -> Rect2:
	var size := get_viewport().get_visible_rect().size
	var margin := 16.0 * _ui_scale
	var top := _home.offset_bottom + margin
	var bottom := size.y + _panel.offset_top - margin
	return Rect2(margin, top, maxf(1.0, size.x - 2.0 * margin), maxf(1.0, bottom - top))


func contains(screen_pos: Vector2) -> bool:
	return _contains(screen_pos, true)


## Whether a map gesture must be cancelled at this point. The building aids panel floats over the map,
## so a stroke begun on the map may pass beneath it; every other toolbar part still cancels.
func blocks_map_gesture(screen_pos: Vector2) -> bool:
	return _contains(screen_pos, false)


func _contains(screen_pos: Vector2, with_aids: bool) -> bool:
	if environment_menu_open(): return _environment_panel.get_global_rect().has_point(screen_pos) or _buttons[Action.ENVIRONMENT].get_global_rect().has_point(screen_pos)
	for panel in _group_panels.values():
		if panel.is_visible_in_tree() and panel.get_global_rect().has_point(screen_pos): return true
	return (with_aids and _aid_panel.is_visible_in_tree() and _aid_panel.get_global_rect().has_point(screen_pos)) or reset_pending or (_panel.visible and _panel.get_global_rect().has_point(screen_pos)) or _reset.get_global_rect().has_point(screen_pos) or _new_world.get_global_rect().has_point(screen_pos) or _view_map.get_global_rect().has_point(screen_pos) or _view_3d.get_global_rect().has_point(screen_pos) or _home.get_global_rect().has_point(screen_pos) or _pause.get_global_rect().has_point(screen_pos) or _music.get_global_rect().has_point(screen_pos) or _music_controls.contains(screen_pos) or _zoom_control.contains(screen_pos) or (_christmas_button.is_visible_in_tree() and _christmas_button.get_global_rect().has_point(screen_pos)) or (hand_menu_open() and _hand_panel.get_global_rect().has_point(screen_pos))


## Only the two top-right menus hold pages that scroll (their
## ScrollContainers take no touch of their own).
func scrolls_at(screen_pos: Vector2) -> bool:
	for group in [Action.WORLD, Action.NEW_WORLD]:
		var panel: PanelContainer = _group_panels.get(group)
		if panel != null and panel.is_visible_in_tree() and panel.get_global_rect().has_point(screen_pos): return true
	return false


## The scroll viewport of the page currently shown, or null when neither
## top-right menu is open.
func active_menu_scroll() -> ScrollContainer:
	if group_menu_open(Action.NEW_WORLD): return _new_world_scroll
	if group_menu_open(Action.WORLD): return _parents_scroll if _parents_page_open else _settings_scroll
	return null


func parents_page_open() -> bool:
	return _parents_page_open and group_menu_open(Action.WORLD)


func scroll_menu_by(delta_y: float) -> void:
	var scroll := active_menu_scroll()
	if scroll == null: return
	scroll.scroll_vertical = clampi(scroll.scroll_vertical + roundi(delta_y), 0, maxi(0, roundi(scroll.get_v_scroll_bar().max_value - scroll.get_v_scroll_bar().page)))


## Mouse wheel over an open menu panel scrolls that page (or does
## nothing when it fits) instead of zooming the map and closing it.
## Returns whether the wheel was over an open panel.
func wheel_scroll_at(screen_pos: Vector2, delta_y: float) -> bool:
	if not scrolls_at(screen_pos): return false
	scroll_menu_by(delta_y)
	return true


## A tile clipped by its scroll viewport cannot be hit outside it, even
## though its full rect extends past the visible edge.
func _point_reaches_action(action: int, screen_pos: Vector2) -> bool:
	var scroll: ScrollContainer = _scroll_of_action.get(action)
	if scroll == null or not scroll.is_visible_in_tree(): return true
	return scroll.get_global_rect().has_point(screen_pos)


func action_at(screen_pos: Vector2) -> int:
	# A taller dropdown owns input before toolbar buttons beneath it.
	if hand_menu_open() and _hand_panel.get_global_rect().has_point(screen_pos):
		for action in HAND_MENU_ACTIONS:
			if _buttons[action].get_global_rect().has_point(screen_pos): return action
		return Action.BLOCKED
	for group in group_keys():
		if group_menu_open(group) and _group_panels[group].get_global_rect().has_point(screen_pos):
			for action in group_options(group):
				if _buttons[action].is_visible_in_tree() and _buttons[action].get_global_rect().has_point(screen_pos) and _point_reaches_action(action, screen_pos): return action
			return Action.BLOCKED
	for action in _buttons:
		if reset_pending and action not in [Action.CONFIRM_RESET, Action.CANCEL_RESET]: continue
		if environment_menu_open() and not _environment_action(action) and action != Action.ENVIRONMENT: continue
		if environment_menu_open() and action == Action.ENVIRONMENT and _environment_panel.get_global_rect().has_point(screen_pos): continue
		if not _point_reaches_action(action, screen_pos): continue
		var button: Button = _buttons[action]
		if button.is_visible_in_tree() and button.get_global_rect().has_point(screen_pos):
			return Action.BLOCKED if button.disabled else action
	return Action.BLOCKED if contains(screen_pos) else Action.NONE


func flash_hand() -> void:
	if is_instance_valid(_hand_flash): _hand_flash.kill()
	_buttons[Action.HAND].arrival = 1
	_hand_flash = create_tween()
	_hand_flash.tween_property(_buttons[Action.HAND], "arrival", 0.0, 0.7).set_trans(Tween.TRANS_SINE)


func set_hand_magnet_visible(value: bool) -> void:
	if hand_magnet_visible == value: return
	hand_magnet_visible = value
	set_tool(_tool)


func set_simulation_paused(value: bool) -> void:
	_simulation_paused = value
	_pause.icon_action = Action.RESUME if value else Action.PAUSE
	_pause.tooltip_text = tr("Pokračovat v jízdě") if value else tr("Pozastavit provoz")
	set_tool(_tool)


func active_tool() -> int:
	return _tool


func set_tool(tool: int) -> void:
	_tool = tool
	var tool_group := group_of(tool)
	if tool_group != Action.NONE: _group_last[tool_group] = tool
	for action in _buttons:
		_buttons[action].selected = action == _tool or (action == Action.EVENING and _day_phase == "evening") or (action == Action.NIGHT and _day_phase == "night") or (action == Action.SKY_MODE and _sky_astronomical)
		_buttons[action].soft_selected = false
		if action == Action.GRID_AID:
			_buttons[action].selected = grid_mode > 0
			_buttons[action].grid_mode = grid_mode
			_buttons[action].tooltip_text = _grid_tooltip()
		if action == Action.MAGNET_AID: _buttons[action].selected = magnet_enabled
		if action == Action.SIDEWALK_AID:
			_buttons[action].selected = sidewalk_mode > 0
			_buttons[action].sidewalk_mode = sidewalk_mode
		if action == Action.PAUSE: _buttons[action].selected = _simulation_paused
		if action == Action.VIEW_MAP: _buttons[action].selected = _view_mode == 0
		if action == Action.VIEW_3D: _buttons[action].selected = _view_mode > 0
		if action == Action.MUSIC: _buttons[action].selected = _music_controls != null and _music_controls.opened
		if SEASON_ACTIONS.has(action):
			_buttons[action].selected = SEASON_ACTIONS[action] == _season and not _real_now_active
			_buttons[action].soft_selected = _real_now_active and SEASON_ACTIONS[action] == _season
		if action == Action.SEASON_AUTO: _buttons[action].selected = _season_auto
		if SEASON_MINUTE_ACTIONS.has(action):
			_buttons[action].selected = _season_auto and SEASON_MINUTE_ACTIONS[action] == _season_auto_minutes
			_buttons[action].visible = _season_auto
		if WEATHER_ACTIONS.has(action): _buttons[action].selected = WEATHER_ACTIONS[action] == _weather
		if APPEARANCE_ACTIONS.has(action): _buttons[action].selected = APPEARANCE_ACTIONS[action] == _appearance_mode
		# II-F day row: a manual phase is fully selected; in automatic mode the
		# Automaticky button is selected and the current phase only glows softly.
		var day_phase_of := {Action.MORNING: "morning", Action.DAY: "day", Action.EVENING: "evening", Action.NIGHT: "night"}
		if day_phase_of.has(action):
			_buttons[action].selected = not _day_auto and _day_phase == day_phase_of[action]
			_buttons[action].soft_selected = _day_auto and _day_phase == day_phase_of[action]
		if action == Action.DAY_AUTO: _buttons[action].selected = _day_auto
		if action == Action.MUSIC_ON: _buttons[action].selected = _music_enabled
		if action == Action.MUSIC_OFF: _buttons[action].selected = not _music_enabled
		if action == Action.ENVIRONMENT: _buttons[action].selected = environment_menu_open()
		if action == Action.CHRISTMAS: _buttons[action].selected = _christmas_active
		if WINTER_ACTIONS.has(action): _buttons[action].visible = _season == "winter"
		_buttons[action].queue_redraw()
	var aids_visible := _view_mode == 0 and not picker_open() and not reset_pending
	_buttons[Action.GRID_AID].visible = aids_visible and (_tool in [Action.ROAD, Action.FOREST_ROAD, Action.WALKWAY] or HOUSE_ACTIONS.has(_tool) or PLOT_ACTIONS.has(_tool))
	_buttons[Action.MAGNET_AID].visible = aids_visible and (HOUSE_ACTIONS.has(_tool) or PLOT_ACTIONS.has(_tool) or (_tool == Action.HAND and hand_magnet_visible))
	_buttons[Action.SIDEWALK_AID].visible = aids_visible and _tool == Action.ROAD
	# Sněhošlápek is a winter passenger: only winter offers him. Ones already placed stay on the map.
	_buttons[Action.SNOWMAN_CHARACTER].visible = _season == "winter"
	_layout_aids()
	for group in group_keys():
		# The group button keeps its fixed category icon and lights up while its picker or one of its tools is in use.
		_buttons[group].selected = group_options(group).has(_tool) or group_menu_open(group)
		_buttons[group].icon_action = GROUP_ICONS.get(group, Action.NONE)
		_buttons[group].queue_redraw()
		for option in group_options(group):
			# Settings show their current state rather than the last menu choice.
			if option == Action.BATTERY: _buttons[option].selected = _battery_saver
			elif option == Action.SHADOWS_3D: _buttons[option].selected = _shadows_3d
			elif option == Action.PERFORMANCE_INFO: _buttons[option].selected = _performance_info
			elif option == Action.UPLOAD: _buttons[option].selected = _upload_enabled
			elif APPEARANCE_ACTIONS.has(option): _buttons[option].selected = APPEARANCE_ACTIONS[option] == _appearance_mode
			elif LANGUAGE_ACTIONS.has(option): _buttons[option].selected = _language_choice == LANGUAGE_ACTIONS[option]
			elif option == Action.PARENTS_MENU: _buttons[option].selected = _parents_page_open
			else: _buttons[option].selected = group not in [Action.WORLD, Action.NEW_WORLD] and option == _group_last.get(group, Action.NONE)
			_buttons[option].queue_redraw()


## The new-world panel: exactly the five world pictures, in their own
## scroll viewport behind the new-world button.
func _build_new_world_panel(root: Control) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _surface.duplicate())
	root.add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	_new_world_scroll = scroll
	var grid := GridContainer.new()
	grid.columns = 3
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll.add_child(grid)
	for action in NEW_WORLD_ACTIONS:
		var button := ToolButton.new()
		button.action = action
		button.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.focus_mode = Control.FOCUS_NONE
		grid.add_child(button)
		_buttons[action] = button
		_scroll_of_action[action] = scroll
	panel.hide()
	return panel


## The ☰ panel: settings inline on its first page, and the parents'
## actions on a subpage behind the padlock row. The subpage's back row
## sits outside its scroll, so it stays visible at every window size.
func _build_world_panel(root: Control) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _surface.duplicate())
	root.add_child(panel)
	var outer := VBoxContainer.new()
	outer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(outer)
	# The menu grows to its sections, but a short window scrolls them.
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(scroll)
	_settings_scroll = scroll
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(column)
	for i in WORLD_SECTIONS.size():
		var section: Array = WORLD_SECTIONS[i]
		var caption := Label.new()
		caption.text = _section_caption_text(section[0])
		_world_captions.append(caption)
		_world_caption_keys.append(section[0])
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		caption.add_theme_color_override("font_color", Color("7f9276"))
		var section_actions: Array = language_actions() if section[0] == "Jazyk / Language" else section[1]
		if i == 0:
			var header := HBoxContainer.new()
			header.mouse_filter = Control.MOUSE_FILTER_IGNORE
			header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			header.add_child(caption)
			_version_label = Label.new()
			_refresh_version_label()
			_version_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			_version_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_version_label.add_theme_color_override("font_color", Color("5a6f51"))
			header.add_child(_version_label)
			column.add_child(header)
		else:
			column.add_child(caption)
		var row := GridContainer.new()
		row.columns = section_actions.size()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(row)
		for action in section_actions:
			var button := ToolButton.new()
			button.action = action
			button.mouse_filter = Control.MOUSE_FILTER_IGNORE
			button.focus_mode = Control.FOCUS_NONE
			row.add_child(button)
			_buttons[action] = button
			_scroll_of_action[action] = scroll
	# The padlock door to the parents' subpage: a full-width row under the
	# settings, opened by a short tap. The actions behind it stay held.
	var parents_row := ToolButton.new()
	parents_row.action = Action.PARENTS_MENU
	parents_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parents_row.focus_mode = Control.FOCUS_NONE
	parents_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(parents_row)
	_buttons[Action.PARENTS_MENU] = parents_row
	_scroll_of_action[Action.PARENTS_MENU] = scroll
	# Parents subpage: back row fixed on top, then the scrolling tiles.
	_parents_page = VBoxContainer.new()
	_parents_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_parents_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(_parents_page)
	var back_row := ToolButton.new()
	back_row.action = Action.MENU_BACK
	back_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back_row.focus_mode = Control.FOCUS_NONE
	back_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_parents_page.add_child(back_row)
	_buttons[Action.MENU_BACK] = back_row
	var parents_caption := Label.new()
	parents_caption.text = tr("Pro rodiče · podržet tlačítko déle")
	_world_captions.append(parents_caption)
	_world_caption_keys.append("Pro rodiče · podržet tlačítko déle")
	parents_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parents_caption.add_theme_color_override("font_color", Color("7f9276"))
	_parents_page.add_child(parents_caption)
	var parents_scroll := ScrollContainer.new()
	parents_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parents_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_parents_page.add_child(parents_scroll)
	_parents_scroll = parents_scroll
	var parents_grid := GridContainer.new()
	parents_grid.columns = 3
	parents_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parents_scroll.add_child(parents_grid)
	for action in PARENTS_ACTIONS:
		var button := ToolButton.new()
		button.action = action
		button.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.focus_mode = Control.FOCUS_NONE
		parents_grid.add_child(button)
		_buttons[action] = button
		_scroll_of_action[action] = parents_scroll
	_parents_page.hide()
	panel.hide()
	return panel


## A picker: one row of buttons per list in `rows`, each row centred under the others.
func _build_picker(root: Control, rows: Array) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _surface.duplicate())
	root.add_child(panel)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(column)
	for row in rows:
		var line := HBoxContainer.new()
		line.alignment = BoxContainer.ALIGNMENT_CENTER
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(line)
		for action in row:
			var button := ToolButton.new()
			button.action = action
			button.mouse_filter = Control.MOUSE_FILTER_IGNORE
			button.focus_mode = Control.FOCUS_NONE
			line.add_child(button)
			_buttons[action] = button
	panel.hide()
	return panel


func hand_menu_open() -> bool:
	return _hand_panel != null and _hand_panel.is_visible_in_tree()


func picker_open() -> bool:
	if _music_controls != null and _music_controls.opened: return true
	if environment_menu_open() or hand_menu_open(): return true
	for group in group_keys():
		if group_menu_open(group): return true
	return false


func group_menu_open(group: int) -> bool:
	return _group_panels.has(group) and _group_panels[group].is_visible_in_tree()


## Switches the ☰ panel between its settings page and the parents
## subpage. Entering the subpage starts it scrolled to the top so the
## visible back row and first tiles are always in reach.
func _set_parents_page(open: bool) -> void:
	if _parents_page == null or _parents_page_open == open: return
	_parents_page_open = open
	_parents_page.visible = open
	_settings_scroll.visible = not open
	if open and _parents_scroll != null: _parents_scroll.scroll_vertical = 0
	set_tool(_tool)
	_layout()


func close_menus() -> void:
	if _buttons.has(Action.ENVIRONMENT_NOW):
		_buttons[Action.ENVIRONMENT_NOW].set_process(false)
	if _music_controls != null: _music_controls.dismiss()
	for panel in _group_panels.values(): panel.hide()
	_set_parents_page(false)
	if _hand_panel != null: _hand_panel.hide()
	if _environment_overlay != null: _environment_overlay.hide()
	set_tool(_tool)
	# Placement depends on what is open (notices, the FPS readout), so
	# closing menus re-lays out even when it only toggles a panel shut.
	_layout()


func environment_menu_open() -> bool:
	return _environment_overlay != null and _environment_overlay.is_visible_in_tree()


func _environment_action(action: int) -> bool:
	return WEATHER_ACTIONS.has(action) or SEASON_ACTIONS.has(action) or SEASON_MINUTE_ACTIONS.has(action) or action in [Action.MORNING, Action.DAY, Action.EVENING, Action.NIGHT, Action.DAY_AUTO, Action.SKY_MODE, Action.SEASON_AUTO, Action.ENVIRONMENT_NOW]


func _build_environment_menu(root: Control) -> void:
	_environment_overlay = Control.new()
	_environment_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_environment_overlay)
	_environment_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.08, 0.12, 0.15, 0.18)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_environment_overlay.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_environment_panel = PanelContainer.new()
	_environment_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_environment_panel.add_theme_stylebox_override("panel", _surface.duplicate())
	_environment_overlay.add_child(_environment_panel)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_environment_panel.add_child(box)
	# "Teď" (Variant A1): full-width live-outside button on top — the
	# little window + analog clock + the word Teď, nothing else.
	var now_button := ToolButton.new()
	now_button.action = Action.ENVIRONMENT_NOW
	now_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	now_button.focus_mode = Control.FOCUS_NONE
	now_button.tooltip_text = tr("Teď")
	now_button.set_process(false)
	box.add_child(now_button)
	_buttons[Action.ENVIRONMENT_NOW] = now_button
	var titles := ["Roční období", "Počasí", "Světlo ve scéně"]
	var groups := [SEASON_ACTIONS.keys(), WEATHER_ACTIONS.keys()]
	for i in groups.size():
		var label := Label.new()
		label.text = tr(titles[i])
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(label)
		_environment_labels.append(label)
		_environment_label_keys.append(titles[i])
		var grid := GridContainer.new()
		# The season row carries the Auto cycle switch as its fifth button.
		grid.columns = groups[i].size() + (1 if i == 0 else 0)
		grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(grid)
		_environment_rows.append(grid)
		var row_actions: Array = groups[i].duplicate()
		if i == 0: row_actions.append(Action.SEASON_AUTO)
		for action in row_actions:
			var button := ToolButton.new()
			button.action = action
			button.mouse_filter = Control.MOUSE_FILTER_IGNORE
			button.focus_mode = Control.FOCUS_NONE
			grid.add_child(button)
			_buttons[action] = button
		if i == 0:
			# Length of one season, shown only while the cycle runs.
			_season_speed_row = HBoxContainer.new()
			_season_speed_row.alignment = BoxContainer.ALIGNMENT_CENTER
			_season_speed_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_season_speed_row.visible = _season_auto
			box.add_child(_season_speed_row)
			for action in SEASON_MINUTE_ACTIONS.keys():
				var speed_button := ToolButton.new()
				speed_button.action = action
				speed_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
				speed_button.focus_mode = Control.FOCUS_NONE
				speed_button.visible = _season_auto
				_season_speed_row.add_child(speed_button)
				_buttons[action] = speed_button
	# II-F day row: Ráno, Den, Večer, Noc, Automaticky in one row of five
	# (like the season row with its Auto). The classic/astronomical Obloha
	# switch moved to the advanced sky panel (☰ → Obloha).
	var day_label := Label.new()
	day_label.text = tr(titles[2])
	day_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(day_label)
	_environment_labels.append(day_label)
	_environment_label_keys.append(titles[2])
	_day_phase_grid = GridContainer.new()
	_day_phase_grid.columns = 5
	_day_phase_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_day_phase_grid)
	_environment_rows.append(_day_phase_grid)
	for action in [Action.MORNING, Action.DAY, Action.EVENING, Action.NIGHT, Action.DAY_AUTO]:
		var day_button := ToolButton.new()
		day_button.action = action
		day_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
		day_button.focus_mode = Control.FOCUS_NONE
		if action == Action.DAY_AUTO: day_button.tooltip_text = tr("Automaticky")
		_day_phase_grid.add_child(day_button)
		_buttons[action] = day_button
	_environment_overlay.hide()


## Toolbar-side mirror of the world's automatic day (Main is the owner).
func set_day_auto(value: bool) -> void:
	_day_auto = value
	set_tool(_tool)


func _build_reset_confirmation(root: Control) -> void:
	_reset_overlay = Control.new()
	_reset_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_reset_overlay)
	_reset_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.1, 0.16, 0.1, 0.35)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reset_overlay.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_reset_panel = Panel.new()
	_reset_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reset_overlay.add_child(_reset_panel)
	_reset_panel.add_theme_stylebox_override("panel", _surface.duplicate())
	_reset_message = Label.new()
	_reset_lines = ["Začít nový svět?", "Koleje, vlaky a náklad zmizí.", "Tlačítko Zpět je může vrátit."]
	_apply_reset_message()
	_reset_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reset_message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_reset_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_reset_message.add_theme_color_override("font_color", Color("4d6343"))
	_reset_message.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reset_panel.add_child(_reset_message)
	for action in [Action.CANCEL_RESET, Action.CONFIRM_RESET]:
		var button := ToolButton.new()
		button.action = action
		button.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.focus_mode = Control.FOCUS_NONE
		_reset_panel.add_child(button)
		_buttons[action] = button
	_building_picture = ToolButton.new()
	_building_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_building_picture.focus_mode = Control.FOCUS_NONE
	_building_picture.icon_only = true
	_reset_panel.add_child(_building_picture)
	_building_picture.hide()
	_reset_overlay.hide()


func show_reset_confirmation(generated := false, preset := "") -> void:
	close_menus()
	var question := "Vytvořit novou krajinu?" if generated else "Začít na prázdné louce?"
	_reset_lines = [PRESET_QUESTIONS.get(preset, question), "Současný svět nahradí nový.", "Tlačítko Zpět ho může vrátit."]
	_apply_reset_message()
	# The button shows the world it will make.
	var chosen = PRESET_ACTIONS.find_key(preset)
	if chosen == null: chosen = Action.GENERATE if generated else Action.RESET
	_buttons[Action.CONFIRM_RESET].icon_action = chosen
	_buttons[Action.CONFIRM_RESET].queue_redraw()
	_show_reset_panel(false)


## Shown while a finished world is being built, which takes a moment on a tablet. The controls wait with it.
func show_building(preset: String) -> void:
	_reset_lines = ["Stavím nový svět…"]
	_apply_reset_message()
	_building_picture.action = PRESET_ACTIONS.find_key(preset)
	_show_reset_panel(true)


func _show_reset_panel(building: bool) -> void:
	_building_picture.visible = building
	for action in [Action.CANCEL_RESET, Action.CONFIRM_RESET]: _buttons[action].visible = not building
	reset_pending = true
	# The confirmation always stays on top: a running notice hides
	# for good (its key is forgotten with it), and the dialog rises
	# above anything else in the toolbar root.
	_play_notice.hide()
	_play_notice_key = ""
	_play_notice_args = []
	_play_notice_timer.stop()
	_ui_root.move_child(_reset_overlay, _ui_root.get_child_count() - 1)
	if _building_picture.get_parent() == _ui_root: _ui_root.move_child(_building_picture, _ui_root.get_child_count() - 1)
	_reset_overlay.show()
	_layout()


func cancel_reset() -> void:
	reset_pending = false
	_reset_overlay.hide()


func set_can_redo(value: bool) -> void:
	_buttons[Action.REDO].disabled = not value
	_buttons[Action.REDO].queue_redraw()


## Offered in winter in December: the button floats in from the left once, quietly, and stays calm
## until pressed. `active` is the Christmas mode itself (a warm glow when on).
func set_christmas(offered: bool, active: bool) -> void:
	_christmas_active = active
	_christmas_button.selected = active
	_christmas_button.queue_redraw()
	if offered == _christmas_offered: return
	_christmas_offered = offered
	if is_instance_valid(_christmas_flight): _christmas_flight.kill()
	_christmas_button.visible = offered
	_christmas_button.modulate.a = 1.0
	_layout()
	if offered: _float_christmas_in()


func _christmas_flying() -> bool:
	return is_instance_valid(_christmas_flight) and _christmas_flight.is_running()


func _float_christmas_in() -> void:
	_christmas_button.position = _christmas_rest - Vector2(_christmas_button.size.x + 24.0 * _ui_scale, 0.0)
	_christmas_button.modulate.a = 0.0
	_christmas_flight = create_tween().set_parallel(true)
	_christmas_flight.tween_property(_christmas_button, "position", _christmas_rest, 1.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_christmas_flight.tween_property(_christmas_button, "modulate:a", 1.0, 1.2)


func set_evening(value: bool) -> void:
	_evening = value
	_day_phase = "evening" if value and _day_phase == "day" else ("day" if not value else _day_phase)
	set_tool(_tool)


func set_day_phase(phase: String) -> void:
	_day_phase = phase if phase in ["morning", "day", "evening", "night"] else ("evening" if _evening else "day")
	_evening = _day_phase != "day"
	set_tool(_tool)


## Light phase refresh for the automatic cycle (Main._apply_light_change):
## updates only the day-row buttons instead of re-styling every control
## through set_tool (the Tab A7 hitch measured ~1 ms PC / far more on
## the tablet just for set_environment at each automatic transition).
func set_day_phase_light(phase: String, auto: bool) -> void:
	if phase in ["morning", "day", "evening", "night"]:
		_day_phase = phase
	_day_auto = auto
	_evening = _day_phase != "day"
	var day_phase_of := {Action.MORNING: "morning", Action.DAY: "day", Action.EVENING: "evening", Action.NIGHT: "night"}
	for action in day_phase_of:
		if not _buttons.has(action): continue
		_buttons[action].selected = not _day_auto and _day_phase == day_phase_of[action]
		_buttons[action].soft_selected = _day_auto and _day_phase == day_phase_of[action]
		_buttons[action].queue_redraw()
	if _buttons.has(Action.DAY_AUTO):
		_buttons[Action.DAY_AUTO].selected = _day_auto
		_buttons[Action.DAY_AUTO].queue_redraw()


## The Obloha switch: selected while the astronomical sky is on.
func set_sky_astronomical(value: bool) -> void:
	_sky_astronomical = value
	set_tool(_tool)


func set_environment(season: String, evening: bool, season_auto := false, season_auto_minutes := 10, day_phase := "", day_auto := false) -> void:
	var was_winter := _season == "winter"
	var was_auto := _season_auto
	_season = season
	_season_auto = season_auto
	_season_auto_minutes = season_auto_minutes
	_day_auto = day_auto
	if _season_speed_row != null: _season_speed_row.visible = season_auto
	# The picker remembers its last tool; a snowman left there would be out of reach until winter.
	if season != "winter" and _group_last[Action.PLACES] in WINTER_ACTIONS: _group_last[Action.PLACES] = Action.COTTAGE
	if day_phase in ["morning", "day", "evening", "night"]:
		set_day_phase(day_phase)
	else:
		set_evening(evening)
	if season != "winter":
		# A tool that is still Sněhošlápek goes back to hand. Forgetting him comes last: changing the tool
		# closes the menus, and that remembers the tool again on the way.
		if _tool == Action.SNOWMAN_CHARACTER:
			tool_selected.emit(Action.HAND)
			if _tool == Action.SNOWMAN_CHARACTER: set_tool(Action.HAND)
		if _group_last[Action.PASSENGERS] == Action.SNOWMAN_CHARACTER: _group_last[Action.PASSENGERS] = Action.PERSON
	if was_winter != (season == "winter") or was_auto != season_auto: _layout()


func set_weather(value: String) -> void:
	_weather = value
	set_tool(_tool)


## Main's "Teď" mirror: the golden active state of the real-now button
## plus the live outside artwork (window + clock hands).
func set_real_now(active: bool, info: Dictionary) -> void:
	_real_now_active = active
	if _buttons.has(Action.ENVIRONMENT_NOW):
		var button: ToolButton = _buttons[Action.ENVIRONMENT_NOW]
		button.now_active = active
		button.now_info = info
		button.queue_redraw()
	set_tool(_tool)


## Cheap active-only mirror for closed-menu environment applies: updates
## the golden state (and the season soft-highlight via set_tool) WITHOUT
## reading the live preview info — that stays with the button's own
## visibility-gated refresh while a menu is actually open.
func set_real_now_active(active: bool) -> void:
	_real_now_active = active
	if _buttons.has(Action.ENVIRONMENT_NOW):
		var button: ToolButton = _buttons[Action.ENVIRONMENT_NOW]
		button.now_active = active
		button.queue_redraw()
	set_tool(_tool)


## Live provider for the "Teď" artwork (Main.real_now_preview_info):
## the button re-reads it when the minute or the active state moves,
## so the window and clock hands stay true without env applies.
func set_real_now_provider(provider: Callable) -> void:
	if _buttons.has(Action.ENVIRONMENT_NOW):
		_buttons[Action.ENVIRONMENT_NOW].now_info_provider = provider


## Shows the current view on the view button; 3D hides the building tools.
func set_view(mode: int) -> void:
	_view_mode = mode
	if mode > 0: _last_3d = mode
	var building := mode == 0
	if _panel.visible and not building:
		# Building hints and zoom belong to the 2D map; bring zoom back as it was.
		_zoom_was_visible = _zoom_control.visible
		_zoom_control.visible = false
		show_play_notice("")
		close_menus()
		cancel_reset()
	elif building and not _panel.visible:
		_zoom_control.visible = _zoom_was_visible
	_panel.visible = building
	set_tool(_tool)


func set_cab_available(available: bool) -> void:
	cab_available = available


func set_battery_saver(enabled: bool) -> void:
	_battery_saver = enabled
	set_tool(_tool)


## The small readout in the top left corner: frames per second and, in 3D, the
## picture size relative to the screen.
func set_performance_info(enabled: bool) -> void:
	_performance_info = enabled
	_buttons[Action.PERFORMANCE_INFO].tooltip_text = tr("Skrýt FPS") if enabled else tr("Ukázat FPS")
	_place_performance_label()
	set_tool(_tool)


func set_performance_text(text: String) -> void:
	if _performance_label == null: return
	_performance_label.text = text
	_place_performance_label()


## On narrow windows the top row reaches the left edge, so the FPS readout
## drops below it instead of covering the map button. An open top-right panel
## would cover it there, so it hides until the panel closes. The one place that
## shows the readout: new text arrives twice a second, also under an open panel.
func _place_performance_label() -> void:
	if _performance_label == null: return
	var spot := Vector2(12 * _ui_scale, 8 * _ui_scale)
	if _christmas_offered: spot.x += _christmas_button.custom_minimum_size.x + 8 * _ui_scale
	var width := maxf(_performance_label.size.x, _performance_label.get_combined_minimum_size().x)
	var drops := _view_map.get_global_rect().position.x < spot.x + width + 8 * _ui_scale
	if drops: spot.y = (12.0 + _top_button_size + 4.0) * _ui_scale
	_performance_label.position = spot
	var covered := drops and (group_menu_open(Action.WORLD) or group_menu_open(Action.NEW_WORLD))
	_performance_label.visible = _performance_info and not _performance_label.text.is_empty() and not covered


func set_shadows_3d(enabled: bool) -> void:
	_shadows_3d = enabled
	_buttons[Action.SHADOWS_3D].tooltip_text = tr("Vypnout 3D stíny") if enabled else tr("Zapnout 3D stíny")
	set_tool(_tool)


func set_upload(enabled: bool) -> void:
	_upload_enabled = enabled
	_buttons[Action.UPLOAD].tooltip_text = tr("Přestat posílat světy") if enabled else tr("Posílat dokončené světy")
	set_tool(_tool)


func set_music(enabled: bool) -> void:
	_music_enabled = enabled
	set_tool(_tool)
	if _sound != null:
		_music.icon_action = Action.MUSIC_ON if _sound.audible() else Action.MUSIC_OFF
		_music.queue_redraw()
		_music_controls.queue_redraw()


func bind_music(sound: Node) -> void:
	_sound = sound
	_music_controls.model = sound
	sound.changed.connect(func(): set_music(sound.enabled))
	set_music(sound.enabled)


func set_appearance(mode: String, dark: bool) -> void:
	_appearance_mode = mode
	_dark = dark
	_surface.bg_color = Color("303d3d") if dark else Color("f2e8ce")
	if _play_notice != null:
		_play_notice.get_theme_stylebox("normal").bg_color = Color(0.19, 0.24, 0.24) if dark else Color("f2e8ce")
	for panel in [_hand_panel, _environment_panel, _reset_panel]:
		panel.get_theme_stylebox("panel").bg_color = _surface.bg_color
	for panel in _group_panels.values(): panel.get_theme_stylebox("panel").bg_color = _surface.bg_color
	for button in _buttons.values() + [_building_picture]: button.dark = dark
	for spacer in _tool_spacers:
		spacer.dark = dark
		spacer.queue_redraw()
	_band_style.bg_color = Color("dce5d2", 0.08) if dark else Color("4d6343", 0.08)
	_grid.queue_redraw()
	_zoom_control.dark = dark
	_music_controls.dark = dark
	_music_controls.queue_redraw()
	_zoom_control.queue_redraw()
	_remove.dark = dark
	var ink := Color("dce5d2") if dark else Color("4d6343")
	for label in _environment_labels + [_reset_message]: label.add_theme_color_override("font_color", ink)
	if _version_label != null:
		_version_label.add_theme_color_override("font_color", Color("b6c9ad") if dark else Color("5a6f51"))
	for label in [_save_notice, _play_notice]:
		label.add_theme_color_override("font_color", Color("f1d3ad") if dark else Color("6b4937"))
	_play_notice.add_theme_color_override("font_shadow_color", Color("253131") if dark else Color("fff3d4"))
	set_tool(_tool)


func set_can_undo(value: bool) -> void:
	_buttons[Action.UNDO].disabled = not value
	_buttons[Action.UNDO].queue_redraw()


func show_play_notice(message: String) -> void:
	_play_notice_key = ""
	_play_notice_args = []
	_apply_play_notice(message)


## A notice by its Czech source key (Main's notices): translated at
## display time, and re-read on a language switch while it is visible.
func show_play_notice_key(key: String, args: Array = []) -> void:
	_play_notice_key = key
	_play_notice_args = args
	_apply_play_notice(_play_notice_text())


func _play_notice_text() -> String:
	if _play_notice_key.is_empty(): return ""
	var text := tr(_play_notice_key)
	return text % _play_notice_args if not _play_notice_args.is_empty() else text


## The notice's three seconds are up: hide it and forget its key, so a
## later language refresh cannot bring it back.
func _expire_play_notice() -> void:
	_play_notice_key = ""
	_play_notice_args = []
	_play_notice.hide()


func _apply_play_notice(message: String) -> void:
	_play_notice.text = message
	_play_notice.visible = not message.is_empty()
	_play_notice_timer.stop()
	if not message.is_empty():
		_play_notice_timer.start()
		# Draw above the panels (but never above the confirmation)
		# and place it at once, not at the next unrelated layout pass.
		if _ui_root != null and not reset_pending: _ui_root.move_child(_play_notice, _ui_root.get_child_count() - 1)
		_layout()


func set_save_notice(message: String) -> void:
	_save_notice_key = ""
	_save_notice.text = message
	_save_notice.visible = not message.is_empty()


## The persistent save notice by its Czech source key (see
## show_play_notice_key); "" clears it.
func set_save_notice_key(key: String) -> void:
	_save_notice_key = key
	_save_notice.text = tr(key) if not key.is_empty() else ""
	_save_notice.visible = not key.is_empty()


func set_update_available(value: bool) -> void:
	_reset.update_available = value
	_buttons[Action.UPDATE].update_available = value
	if _buttons.has(Action.PARENTS_MENU): _buttons[Action.PARENTS_MENU].update_available = value
	_reset.queue_redraw()
	_buttons[Action.UPDATE].queue_redraw()
	if _buttons.has(Action.PARENTS_MENU): _buttons[Action.PARENTS_MENU].queue_redraw()


func set_held(action: int) -> void:
	for key in _buttons:
		_buttons[key].held = key == action
		_buttons[key].queue_redraw()


func _grid_tooltip() -> String:
	return [tr("Mřížka"), tr("Mřížka (90°)"), tr("Mřížka (45°)")][clampi(grid_mode, 0, 2)]


## Mirror of Main's language choice for the parents' section selection.
func set_language_choice(choice: String) -> void:
	_language_choice = LanguageSettings.sanitize_choice(choice)
	set_tool(_tool)


## Section captions: the language section keeps its fixed bilingual
## caption in both languages; the rest go through the catalog.
func _section_caption_text(section_title: String) -> String:
	return section_title if section_title == "Jazyk / Language" else tr(section_title)


func _refresh_version_label() -> void:
	if _version_label == null: return
	var version := str(ProjectSettings.get_setting("application/config/version", "")).strip_edges()
	_version_label.text = tr("Verze %s") % version if not version.is_empty() else ""
	_version_label.visible = not version.is_empty()


func _apply_reset_message() -> void:
	if _reset_message == null: return
	var lines: Array[String] = []
	for line in _reset_lines: lines.append(tr(line))
	_reset_message.text = "\n".join(lines)


## Every tooltip whose text depends only on toolbar state (not on a
## notice coming from Main). Re-applied on a language change.
func _refresh_tooltips() -> void:
	if _buttons.has(Action.HOME): _buttons[Action.HOME].tooltip_text = tr("Ke kolejišti")
	if _buttons.has(Action.WORLD): _buttons[Action.WORLD].tooltip_text = tr("Nabídka hry")
	if _buttons.has(Action.NEW_WORLD): _buttons[Action.NEW_WORLD].tooltip_text = tr("Nový svět")
	if _buttons.has(Action.VIEW_MAP): _buttons[Action.VIEW_MAP].tooltip_text = tr("Mapa 2D")
	if _buttons.has(Action.VIEW_3D): _buttons[Action.VIEW_3D].tooltip_text = tr("Krajina 3D")
	if _buttons.has(Action.PAUSE): _buttons[Action.PAUSE].tooltip_text = tr("Pokračovat v jízdě") if _simulation_paused else tr("Pozastavit provoz")
	if _buttons.has(Action.GRID_AID): _buttons[Action.GRID_AID].tooltip_text = _grid_tooltip()
	if _buttons.has(Action.MAGNET_AID): _buttons[Action.MAGNET_AID].tooltip_text = tr("Magnet")
	if _buttons.has(Action.SIDEWALK_AID): _buttons[Action.SIDEWALK_AID].tooltip_text = tr("Chodník u silnice")
	if _buttons.has(Action.CHRISTMAS): _buttons[Action.CHRISTMAS].tooltip_text = tr("Vánoční mód")
	if _buttons.has(Action.PERFORMANCE_INFO): _buttons[Action.PERFORMANCE_INFO].tooltip_text = tr("Skrýt FPS") if _performance_info else tr("Ukázat FPS")
	if _buttons.has(Action.SHADOWS_3D): _buttons[Action.SHADOWS_3D].tooltip_text = tr("Vypnout 3D stíny") if _shadows_3d else tr("Zapnout 3D stíny")
	if _buttons.has(Action.UPLOAD): _buttons[Action.UPLOAD].tooltip_text = tr("Přestat posílat světy") if _upload_enabled else tr("Posílat dokončené světy")
	if _buttons.has(Action.DAY_AUTO): _buttons[Action.DAY_AUTO].tooltip_text = tr("Automaticky")
	if _buttons.has(Action.ENVIRONMENT_NOW): _buttons[Action.ENVIRONMENT_NOW].tooltip_text = tr("Teď")


## Re-reads every toolbar-owned text in the current locale and redraws.
## Called by Main after TranslationServer.set_locale; keeps the selected
## tool, open menus and the world untouched (only layout is re-fitted).
func refresh_texts() -> void:
	for i in _world_captions.size():
		_world_captions[i].text = _section_caption_text(_world_caption_keys[i])
	_refresh_version_label()
	for i in _environment_labels.size():
		_environment_labels[i].text = tr(_environment_label_keys[i])
	_apply_reset_message()
	_refresh_tooltips()
	# Notices that are on screen only re-read their text: visibility
	# and the play notice's deadline stay exactly as they were (a
	# hidden notice has forgotten its key; see _expire_play_notice).
	if not _play_notice_key.is_empty() and _play_notice.visible: _play_notice.text = _play_notice_text()
	if not _save_notice_key.is_empty() and _save_notice.visible: _save_notice.text = tr(_save_notice_key)
	for button in _buttons.values(): button.queue_redraw()
	if _music_controls != null and _music_controls.has_method("refresh_texts"):
		_music_controls.call("refresh_texts")
	_layout()


func activate(action: int) -> void:
	if WINTER_ACTIONS.has(action) and _season != "winter": return
	if action == Action.SIDEWALK_AID:
		# Cycles 0 → 1 → 2 → 0; a change of the aid is saved but is not an undo step.
		sidewalk_mode = (sidewalk_mode + 1) % 3
		set_tool(_tool)
		aids_changed.emit()
		return
	if action == Action.GRID_AID or action == Action.MAGNET_AID:
		# The grid cycles off → right angles → 45° → off; the magnet only toggles.
		if action == Action.GRID_AID: grid_mode = (grid_mode + 1) % 3
		else: magnet_enabled = not magnet_enabled
		set_tool(_tool)
		aids_changed.emit()
		return
	if action == Action.MUSIC:
		var was_open: bool = _music_controls.opened
		close_menus()
		if not was_open:
			_zoom_control.dismiss()
			_music_controls.present()
		set_tool(_tool)
		return
	if action in [Action.MUSIC_ON, Action.MUSIC_OFF]:
		music_requested.emit(action == Action.MUSIC_ON)
		return
	if reset_pending:
		if action == Action.CONFIRM_RESET:
			cancel_reset()
			reset_confirmed.emit()
		elif action == Action.CANCEL_RESET:
			cancel_reset()
		return
	if action == Action.HAND:
		# A second tap on the selected hand opens its extras.
		var open := _tool == Action.HAND and not hand_menu_open()
		close_menus()
		if open:
			_zoom_control.dismiss()
			_hand_panel.show()
			_layout()
		elif _tool != Action.HAND: tool_selected.emit(action)
		set_tool(_tool)
		return
	if action == Action.CINEMA:
		close_menus()
		set_tool(_tool)
		cinema_requested.emit()
		return
	if action in group_keys():
		var was_open := group_menu_open(action)
		close_menus()
		if not was_open:
			_zoom_control.dismiss()
			_group_panels[action].show()
			# Every opening starts at the top, so the first rows are
			# never left scrolled off screen after a reopen. Opening
			# one of the two top-right panels closes the other (above).
			if action == Action.WORLD: _settings_scroll.scroll_vertical = 0
			elif action == Action.NEW_WORLD: _new_world_scroll.scroll_vertical = 0
			set_tool(_tool)
			_layout()
		return
	if action == Action.PARENTS_MENU:
		# The padlock row opens by a short tap; the actions behind it
		# keep their hold. The menu stays open on the subpage.
		_set_parents_page(true)
		return
	if action == Action.MENU_BACK:
		_set_parents_page(false)
		return
	if action == Action.ENVIRONMENT:
		var was_environment := environment_menu_open()
		close_menus()
		if not was_environment:
			_zoom_control.dismiss()
			_environment_overlay.show()
			if _buttons.has(Action.ENVIRONMENT_NOW):
				_buttons[Action.ENVIRONMENT_NOW].set_process(true)
				_buttons[Action.ENVIRONMENT_NOW].refresh_now_preview()
			set_tool(_tool)
			_layout()
		return
	if APPEARANCE_ACTIONS.has(action):
		# Stays in the menu so the change of the controls is seen straight away.
		appearance_requested.emit(APPEARANCE_ACTIONS[action])
		return
	if LANGUAGE_ACTIONS.has(action):
		# Stays in the menu so the switch is seen straight away, like appearance.
		language_requested.emit(LANGUAGE_ACTIONS[action])
		return
	if _environment_action(action):
		if action == Action.ENVIRONMENT_NOW: real_now_requested.emit()
		elif WEATHER_ACTIONS.has(action): weather_requested.emit(WEATHER_ACTIONS[action])
		elif action == Action.SEASON_AUTO: season_auto_requested.emit(not _season_auto)
		elif SEASON_MINUTE_ACTIONS.has(action): season_auto_minutes_requested.emit(SEASON_MINUTE_ACTIONS[action])
		elif SEASON_ACTIONS.has(action): season_requested.emit(SEASON_ACTIONS[action])
		elif action in [Action.MUSIC_ON, Action.MUSIC_OFF]: music_requested.emit(action == Action.MUSIC_ON)
		elif action == Action.DAY_AUTO: day_auto_requested.emit(not _day_auto)
		elif action == Action.SKY_MODE: sky_mode_requested.emit(not _sky_astronomical)
		elif action in [Action.MORNING, Action.DAY, Action.EVENING, Action.NIGHT]:
			# A phase tap sets that phase by hand (leaving automatic mode);
			# the legacy per-phase signals ride along for compatibility.
			var phase: String = {Action.MORNING: "morning", Action.DAY: "day", Action.EVENING: "evening", Action.NIGHT: "night"}[action]
			if action == Action.DAY: day_requested.emit()
			elif action == Action.NIGHT: night_requested.emit()
			elif action == Action.EVENING: evening_requested.emit()
			day_phase_requested.emit(phase)
		return
	close_menus()
	if action == Action.PAUSE:
		pause_requested.emit()
	elif group_of(action) != Action.NONE or action == Action.SWITCH:
		tool_selected.emit(action)
	elif action == Action.UNDO and not _buttons[Action.UNDO].disabled:
		undo_requested.emit()
	elif action == Action.CHRISTMAS:
		christmas_requested.emit()
	elif action == Action.HOME:
		return_requested.emit()
	elif action == Action.REDO and not _buttons[Action.REDO].disabled:
		redo_requested.emit()
	elif action == Action.RESET:
		reset_requested.emit()
	elif action == Action.GENERATE:
		generate_requested.emit()
	elif PRESET_ACTIONS.has(action):
		preset_requested.emit(PRESET_ACTIONS[action])
	elif action == Action.AUDIO:
		audio_settings_requested.emit()
	elif action == Action.SKY_SETTINGS:
		sky_settings_requested.emit()
	elif action == Action.UPDATE:
		update_requested.emit()
	elif action == Action.DIAGNOSTICS:
		diagnostics_requested.emit()
	elif action == Action.UPLOAD:
		upload_requested.emit(not _upload_enabled)
	elif action == Action.BATTERY:
		battery_saver_requested.emit(not _battery_saver)
	elif action == Action.SHADOWS_3D:
		shadows_3d_requested.emit(not _shadows_3d)
	elif action == Action.PERFORMANCE_INFO:
		performance_info_requested.emit(not _performance_info)
	elif action == Action.VIEW_MAP:
		view_requested.emit(0)
	elif action == Action.VIEW_3D:
		# Back to the 3D view used last (the cab only while a vehicle exists).
		if _view_mode == 0: view_requested.emit(_last_3d if _last_3d != 2 or cab_available else 1)


class ToolButton extends Button:
	var arrival := 0.0:
		set(value):
			arrival = value
			queue_redraw()
	var update_available := false
	var icon_only := false
	var action: int
	var selected := false
	var held := false
	var ui_scale := 1.0
	var dark := false
	var icon_action := Action.NONE
	## Gentle highlight: the current day phase while automatic mode runs
	## (the Automaticky button itself carries the full selection).
	var soft_selected := false
	## "Teď" button only: the live outside picture (see
	## Main.real_now_preview_info) and the golden active glow. The
	## provider (when set) refreshes both on the minute.
	var now_info: Dictionary = {}
	var now_active := false
	var now_info_provider: Callable = Callable()
	var _now_stamp := ""
	var _now_check_msec := 0
	## Footpath state drawn by the sidewalk aid (see Toolbar.sidewalk_mode).
	var sidewalk_mode := 0
	## Grid state drawn by the grid aid (see Toolbar.grid_mode): 0 faint grid, 1 right angles, 2 with diagonals.
	var grid_mode := 0


	func _ready() -> void:
		# Rohy vlastní kresby mají zůstat průhledné nad světlým podkladem lišty.
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			add_theme_stylebox_override(state, StyleBoxEmpty.new())


	func _process(_delta: float) -> void:
		# Closed menus do zero idle work: the provider is never
		# called while the button is not visible in the tree.
		if action != Action.ENVIRONMENT_NOW or not is_visible_in_tree() or not now_info_provider.is_valid():
			return
		var now_msec := Time.get_ticks_msec()
		if now_msec - _now_check_msec < 1000:
			return
		_now_check_msec = now_msec
		var info: Dictionary = now_info_provider.call()
		var stamp := "%s|%s|%s" % [str(info.get("hour", -1)), str(info.get("minute", -1)), str(bool(info.get("active", false)))]
		if stamp != _now_stamp:
			_now_stamp = stamp
			now_info = info
			now_active = bool(info.get("active", false))
			queue_redraw()


	## Single refresh path on menu/popover open: reads the provider once
	## (the only off-timer call) and re-arms the 1 s timer from now.
	func refresh_now_preview() -> void:
		if action != Action.ENVIRONMENT_NOW:
			return
		if now_info_provider.is_valid():
			var info: Dictionary = now_info_provider.call()
			now_info = info
			now_active = bool(info.get("active", false))
			_now_stamp = "%s|%s|%s" % [str(info.get("hour", -1)), str(info.get("minute", -1)), str(bool(info.get("active", false)))]
			_now_check_msec = Time.get_ticks_msec()
		queue_redraw()


	## Sidewalk aid in a 32 px unit box centred on the origin: the road is always the two edges and four centre dashes,
	## footpaths (sand) appear only on the sides the mode asks for: 1 right, 2 both.
	func _draw_sidewalk_aid(ink: Color) -> void:
		var half_road := 11.0
		var edge_x := 8.0
		var edge_width := 2.8
		for x in [-edge_x, edge_x]:
			draw_line(Vector2(x, -half_road), Vector2(x, half_road), ink, edge_width, true)
			draw_circle(Vector2(x, -half_road), edge_width * 0.5, ink)
			draw_circle(Vector2(x, half_road), edge_width * 0.5, ink)
		for y in [-7.2, -2.4, 2.4, 7.2]:
			draw_line(Vector2(0, y - 1.6), Vector2(0, y + 1.6), ink, 2.0, true)
		var walk := StyleBoxFlat.new()
		walk.set_corner_radius_all(2)
		walk.bg_color = Color("e0cda6")
		if not dark:
			# A light bar needs a darker rim to stand out from the cream button.
			walk.set_border_width_all(1)
			walk.border_color = Color("a88b58")
		var sides: Array = []
		if sidewalk_mode >= 1: sides.append(10.5)
		if sidewalk_mode >= 2: sides.append(-15.5)
		for x in sides:
			draw_style_box(walk, Rect2(x, -half_road, 5.0, half_road * 2.0))

	## Grid aid in a 32 px unit box centred on the origin. Off is a faint 3×3 grid; on is bolder, and 45° adds a
	## diagonal cross in the accent colour that stays readable on the small button in both appearances.
	func _draw_grid_aid(ink: Color) -> void:
		var half := 11.0
		if grid_mode == 0:
			var faint := Color(ink, 0.55)
			draw_rect(Rect2(-half, -half, half * 2.0, half * 2.0), faint, false, 1.7, true)
			for t in [-half / 3.0, half / 3.0]:
				draw_line(Vector2(-half, t), Vector2(half, t), faint, 1.7, true)
				draw_line(Vector2(t, -half), Vector2(t, half), faint, 1.7, true)
			return
		var width := 2.6
		draw_rect(Rect2(-half, -half, half * 2.0, half * 2.0), ink, false, width, true)
		if grid_mode == 1:
			for t in [-half / 3.0, half / 3.0]:
				draw_line(Vector2(-half, t), Vector2(half, t), ink, width, true)
				draw_line(Vector2(t, -half), Vector2(t, half), ink, width, true)
			return
		draw_line(Vector2(-half, 0), Vector2(half, 0), Color(ink, 0.55), 1.8, true)
		draw_line(Vector2(0, -half), Vector2(0, half), Color(ink, 0.55), 1.8, true)
		var accent := Color("f0c46a") if dark else Color("b4741c")
		draw_line(Vector2(-half, -half), Vector2(half, half), accent, width, true)
		draw_line(Vector2(-half, half), Vector2(half, -half), accent, width, true)

	## A house front for the finished worlds in the menu; `foot` is the middle of its base, `wall` the wall size.
	func _draw_small_house(foot: Vector2, wall: Vector2, roof: Color) -> void:
		var top := foot - Vector2(0, wall.y)
		draw_rect(Rect2(foot - Vector2(wall.x * 0.5, wall.y), wall), Color("f1e6cf"))
		draw_colored_polygon(PackedVector2Array([top + Vector2(-wall.x * 0.5 - 3, 0), top + Vector2(0, -wall.x * 0.5), top + Vector2(wall.x * 0.5 + 3, 0)]), roof)
		draw_rect(Rect2(foot + Vector2(-2, -7), Vector2(4, 7)), Color("8b704d"))

	## "Teď" (Variant A1): [Okýnko ven] [analog clock] Teď — centered,
	## picture-first, no other text. Drawn in the caller's ui_scale
	## transform space (`bounds` is logical), the word at true pixels.
	func _draw_now_content(bounds: Vector2) -> void:
		var ink := Color("4a3312") if now_active else (Color("dce5d2") if dark else Color("4d6343"))
		var frame := Color("4a3312") if now_active else (Color("dce5d2") if dark else Color("6b5b3e"))
		var season := str(now_info.get("season", "summer"))
		var phase := str(now_info.get("phase", "day"))
		var cy := bounds.y * 0.5
		var font_size := 20
		var now_text := tr("Teď")
		var text_w := ThemeDB.fallback_font.get_string_size(now_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var total := 38.0 + 10.0 + 28.0 + 10.0 + text_w
		var x := (bounds.x - total) * 0.5
		Icons.draw_now_window(self, Rect2(x, cy - 17.0, 38, 34), season, phase, float(now_info.get("moon_phase", 0.0)), bool(now_info.get("moon_waxing", true)), frame)
		Icons.draw_now_clock(self, Vector2(x + 62.0, cy), 14.0, int(now_info.get("hour", 12)), int(now_info.get("minute", 0)), ink, ink)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		draw_string(ThemeDB.fallback_font, Vector2((x + 86.0) * ui_scale, (cy + font_size * 0.36) * ui_scale), now_text, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(font_size * ui_scale), ink)


	## Czech source label per action; also the tr() key (see display_label).
	const LABELS := {Action.GRID_AID: "Grid", Action.MAGNET_AID: "Magnet", Action.SIDEWALK_AID: "Chodník", Action.MUSIC: "Hudba", Action.TRACK: "Koleje", Action.TRAIN: "Vlak", Action.STATION: "Stanice", Action.ERASE: "Guma", Action.UNDO: "Zpět", Action.HOME: "Ke kolejišti", Action.REPAIR: "Oprava", Action.REDO: "Znovu", Action.WAGON: "Vagony", Action.PERSON: "Člověk", Action.SWITCH: "Odbočka", Action.CROSSING: "Přejezd", Action.TUNNEL: "Tunel", Action.BRIDGE: "Most", Action.ANIMAL: "Králík", Action.SNOWMAN_CHARACTER: "Sněhošlápek", Action.EVENING: "Večer", Action.NIGHT: "Noc", Action.SKY_MODE: "Obloha", Action.MORNING: "Ráno", Action.DAY_AUTO: "Auto", Action.SKY_SETTINGS: "Obloha", Action.RESET: "Prázdná louka", Action.WORLD: "Nový svět", Action.GENERATE: "Náhodná krajina", Action.VILLAGE: "Vesnička", Action.TOWN: "Městečko", Action.WATERSIDE: "U vody", Action.UPDATE: "Aktualizace", Action.AUDIO: "Zvuk", Action.BATTERY: "Šetřit baterii", Action.DIAGNOSTICS: "Hlášení chyb", Action.UPLOAD: "Posílání", Action.SHADOWS_3D: "3D stíny", Action.ROCKS: "Skály", Action.BUS_TERMINAL: "Točna", Action.WAREHOUSE: "Sklad", Action.OBSERVATORY: "Hvězdárna", Action.PLAYGROUND: "Hřiště", Action.LAMP: "Lampa", Action.SNOWMAN: "Sněhulák", Action.GARDEN: "Zahrada", Action.PARKING: "Parkoviště", Action.FUEL: "Čerpací stanice", Action.DEPOT: "Depo", Action.VIEW: "Pohled", Action.VIEW_MAP: "Mapa", Action.VIEW_3D: "3D", Action.VIEW_LANDSCAPE: "Krajina", Action.VIEW_CAB: "Kabina", Action.CONFIRM_RESET: "Nový svět", Action.CANCEL_RESET: "Zrušit", Action.PASSENGERS: "Cestující", Action.CAT: "Kočka", Action.DOG: "Pes", Action.TURTLE: "Želva", Action.DEER: "Srnka", Action.LANDSCAPE: "Krajina", Action.FOREST: "Les", Action.FIELD: "Pole", Action.MEADOW: "Louka", Action.ENVIRONMENT: "Prostředí", Action.SPRING: "Jaro", Action.SUMMER: "Léto", Action.AUTUMN: "Podzim", Action.WINTER: "Zima", Action.SEASON_AUTO: "Auto", Action.SEASON_FAST: "Rychle", Action.SEASON_NORMAL: "Normálně", Action.SEASON_SLOW: "Pomalu", Action.DAY: "Den", Action.AUTO_APPEARANCE: "Auto", Action.LIGHT_APPEARANCE: "Světlý", Action.DARK_APPEARANCE: "Tmavý", Action.COTTAGE: "Chalupa", Action.TOWNHOUSE: "Dům", Action.FARM: "Statek", Action.SMALL_STATION: "Zastávka", Action.RAIL_TOOLS: "Železnice", Action.WATER: "Voda", Action.PLACES: "Místa", Action.STREAM: "Potok", Action.LAKE: "Jezírko", Action.STREAM_ERASE: "Guma", Action.ROADS: "Silnice", Action.ROAD: "Silnice", Action.SIGNS: "Doprava", Action.SIGN_MAIN: "Hlavní silnice", Action.SIGN_STOP: "STOP", Action.SIGN_ERASE: "Guma", Action.TRAFFIC_LIGHT: "Semafor", Action.TRAIN_SIGNAL: "Návěstidlo", Action.FOREST_ROAD: "Lesní cesta", Action.WALKWAYS: "Chodníky", Action.WALKWAY: "Chodník", Action.WALKWAY_ERASE: "Guma", Action.PERFORMANCE_INFO: "FPS", Action.ROAD_ERASE: "Guma", Action.CAR: "Auto", Action.MUSIC_ON: "Zapnout", Action.MUSIC_OFF: "Vypnout", Action.HAND: "Ruka", Action.CINEMA: "Kino", Action.PAUSE: "Pauza", Action.RESUME: "Spustit", Action.BUS: "Autobus", Action.TRUCK: "Náklaďák", Action.BUS_STOP: "Zastávka", Action.WEATHER_CLEAR: "Sucho", Action.RAIN: "Déšť", Action.SNOW: "Sníh", Action.FOG: "Mlha", Action.BOAT: "Loďka", Action.PIER: "Molo", Action.POND: "Tůňka", Action.CHRISTMAS: "Vánoce", Action.NEW_WORLD: "Nový svět", Action.PARENTS_MENU: "Pro rodiče", Action.MENU_BACK: "Zpět do nastavení"}


	## The visible label in the current locale. The language names stay
	## native in both locales; the car shares the Czech word "Auto" with
	## the automatic modes but needs its own English word.
	func display_label() -> String:
		if action == Action.ENVIRONMENT_NOW: return tr("Teď")
		if LANGUAGE_ACTIONS.has(action):
			for entry in LANGUAGES:
				if entry["choice"] == LANGUAGE_ACTIONS[action]: return entry["name"]
			return ""
		if action == Action.CAR: return tr("Car")
		if action == Action.SIDEWALK_AID: return tr("Sidewalk")
		if action == Action.SMALL_STATION: return tr("Rail stop")
		if action == Action.BUS_STOP: return tr("Bus stop")
		if action == Action.SHADOWS_3D: return tr("3D stíny: ano" if selected else "3D stíny: ne")
		if action == Action.PERFORMANCE_INFO: return tr("FPS: ano" if selected else "FPS: ne")
		if action == Action.UPLOAD: return tr("Posílání: ano" if selected else "Posílání: ne")
		var key_action := icon_action if icon_action != Action.NONE else action
		return tr(LABELS[key_action if action == Action.PAUSE else action])


	## Label font size after the shrink-to-fit in _draw: starts at 16
	## logical px and only shrinks when the text is wider than the button.
	func fitted_font_size() -> int:
		if ui_scale <= 0.0: return 16
		var icon_scale := minf(1.0, (size.y / ui_scale) / 80.0)
		var font_size := roundi(16 * ui_scale * (maxf(0.75, icon_scale) if CHARACTER_ACTIONS.has(action) else icon_scale))
		var text_width := ThemeDB.fallback_font.get_string_size(display_label(), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		return mini(font_size, floori(font_size * (size.x - 8 * ui_scale) / maxf(1.0, text_width)))


	## Full-width navigation rows of the ☰ panel: the padlock door to the
	## parents' subpage (with the update dot while an update waits) and
	## the subpage's back row. Drawn in logical coordinates under the
	## caller's ui_scale transform, like the "Teď" content.
	func _draw_nav_row_content(bounds: Vector2, ink: Color) -> void:
		var cy := bounds.y * 0.5
		if action == Action.PARENTS_MENU:
			Icons.draw_padlock_icon(self, Vector2(28.0, cy), 12.0, ink)
			var chevron := PackedVector2Array([Vector2(bounds.x - 30.0, cy - 7.0), Vector2(bounds.x - 20.0, cy), Vector2(bounds.x - 30.0, cy + 7.0)])
			draw_polyline(chevron, ink, 2.6, true)
		else:
			var chevron := PackedVector2Array([Vector2(30.0, cy - 7.0), Vector2(20.0, cy), Vector2(30.0, cy + 7.0)])
			draw_polyline(chevron, ink, 2.6, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var font_size := roundi(16.0 * ui_scale)
		draw_string(ThemeDB.fallback_font, Vector2(52.0 * ui_scale, (cy + 5.5) * ui_scale), display_label(), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, ink)
		if update_available: draw_circle(Vector2(size.x - 12.0 * ui_scale, 12.0 * ui_scale), 5.0 * ui_scale, Color("d38646"))


	## Language tile icon, dispatched by the flag key of the one
	## LANGUAGES table entry (globe for Auto, each language its own flag).
	func _draw_language_icon(center: Vector2, ink: Color, lang_action: int) -> void:
		var flag_key := "globe"
		for entry in LANGUAGES:
			if entry["choice"] == LANGUAGE_ACTIONS.get(lang_action, ""):
				flag_key = entry["flag"]
				break
		if flag_key == "cz":
			Icons.draw_czech_flag(self, Rect2(center - Vector2(19, 12.5), Vector2(38, 25)), ink)
		elif flag_key == "gb":
			Icons.draw_british_flag(self, Rect2(center - Vector2(19, 12.5), Vector2(38, 25)), ink)
		else:
			var globe_r := 20.0
			draw_arc(center, globe_r, 0.0, TAU, 36, ink, 2.2, true)
			var meridian := PackedVector2Array()
			for i in 25:
				var ang := TAU * float(i) / 24.0
				meridian.append(center + Vector2(cos(ang) * globe_r * 0.4, sin(ang) * globe_r))
			draw_polyline(meridian, ink, 2.0, true)
			draw_line(center + Vector2(-globe_r, 0), center + Vector2(globe_r, 0), ink, 2.0, true)


	func _draw() -> void:
		# Vlastní ikony a velké cíle; popisky pomáhají i při prvním zkoušení na PC.
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * ui_scale)
		var bounds := size / ui_scale
		var plate := StyleBoxFlat.new()
		plate.set_corner_radius_all(14)
		plate.bg_color = (Color("4c665a") if selected else Color("3b4b49")) if dark else (Color("d5e5ba") if selected else Color("fff6df"))
		if soft_selected and not selected:
			plate.bg_color = plate.bg_color.lerp(Color("4c665a") if dark else Color("d5e5ba"), 0.45)
			plate.set_border_width_all(1)
			plate.border_color = Color("a4c58a") if dark else Color("608450")
		if action == Action.ENVIRONMENT_NOW:
			# Variant A1 plate: warm golden glow while "Teď" is active,
			# the plain soft surface otherwise.
			if now_active:
				plate.bg_color = Color("f2c879")
				plate.set_border_width_all(2)
				plate.border_color = Color("f6dc9c") if dark else Color("c99235")
			else:
				plate.bg_color = Color("3c4d49") if dark else Color("e8dec0")
		if held:
			# Visible pressed feedback while a press (or a parent hold) is down.
			plate.bg_color = plate.bg_color.darkened(0.16)
			plate.set_border_width_all(2)
			plate.border_color = Color("a4c58a") if dark else Color("608450")
		if selected:
			plate.set_border_width_all(2)
			plate.border_color = Color("a4c58a") if dark else Color("608450")
			if action == Action.CHRISTMAS:
				# Switched on, the button glows warm instead of green.
				plate.bg_color = Color("5b4a2b") if dark else Color("f9e3a2")
				plate.border_color = Color("d99a36")
		if arrival > 0:
			plate.bg_color = plate.bg_color.lerp(Color("9cb483") if dark else Color("f5dea0"), arrival * 0.5)
			plate.set_border_width_all(2 + roundi(arrival * 2))
		draw_style_box(plate, Rect2(Vector2.ZERO, bounds))
		if action == Action.ENVIRONMENT_NOW:
			_draw_now_content(bounds)
			return
		var ink := Color("dce5d2") if dark else Color("4d6343")
		if action in [Action.PARENTS_MENU, Action.MENU_BACK]:
			_draw_nav_row_content(bounds, ink)
			return
		if disabled:
			ink.a = 0.35
		var center := Vector2(bounds.x * 0.5, 28)
		var icon_scale := minf(1, bounds.y / 80.0)
		if icon_only: center = bounds * 0.5 / icon_scale
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * ui_scale * icon_scale)
		if not icon_only: center.x /= icon_scale
		var drawn_action := icon_action if icon_action != Action.NONE else action
		if ICON_ACTIONS.has(drawn_action):
			var icon_rect := Rect2(center - Vector2.ONE * 23, Vector2.ONE * 46)
			if APPEARANCE_ACTIONS.has(drawn_action):
				# A screen identifies UI appearance; bare sun/moon mean scene light.
				Icons.draw_icon(self, Icons.TABLET, icon_rect, ink)
				icon_rect = Rect2(center - Vector2(10, 13), Vector2.ONE * 20)
			if drawn_action in [Action.TRAIN, Action.WAGON]:
				var image_size: Vector2 = Icons.TEXTURES[ICON_ACTIONS[drawn_action]].get_size()
				var fit := image_size * minf(52 / image_size.x, 48 / image_size.y)
				icon_rect = Rect2(Vector2(center.x - fit.x * 0.5, 52 - fit.y), fit)
			if drawn_action == Action.VIEW_3D:
				# Variant B: rolling-hills landscape instead of the
				# plain cube texture (the texture key stays intact).
				Icons.draw_landscape_icon(self, center, 16.0, ink, true)
			else:
				Icons.draw_icon(self, ICON_ACTIONS[drawn_action], icon_rect, ink)
		else:
			if LANGUAGE_ACTIONS.has(drawn_action):
				_draw_language_icon(center, ink, drawn_action)
			else:
				match drawn_action:
					Action.GRID_AID:
						draw_set_transform(center * ui_scale * icon_scale, 0, Vector2.ONE * ui_scale * icon_scale * 1.25)
						_draw_grid_aid(ink)
					Action.SIDEWALK_AID:
						draw_set_transform(center * ui_scale * icon_scale, 0, Vector2.ONE * ui_scale * icon_scale * 1.25)
						_draw_sidewalk_aid(ink)
					Action.TRUCK:
						draw_set_transform(center * ui_scale * icon_scale, 0, Vector2.ONE * ui_scale * icon_scale)
						CarArt.draw_truck_icon(self, Color("409aa3"))
					Action.BUS:
						draw_set_transform(center * ui_scale * icon_scale, 0, Vector2.ONE * ui_scale * icon_scale)
						BusArt.draw_bus(self, Color("dfb452"))
					Action.BUS_STOP:
						draw_set_transform(center * ui_scale * icon_scale, 0, Vector2.ONE * ui_scale * icon_scale * 0.7)
						BusArt.draw_stop(self)
					Action.DEPOT:
						draw_set_transform(center * ui_scale * icon_scale, 0, Vector2.ONE * ui_scale * icon_scale * 0.3)
						Depot.draw_icon(self)
					Action.PARKING:
						draw_set_transform(center * ui_scale * icon_scale, 0, Vector2.ONE * ui_scale * icon_scale * 0.38)
						ParkingLot.draw_icon(self)
					Action.FUEL:
						draw_set_transform(center * ui_scale * icon_scale, 0, Vector2.ONE * ui_scale * icon_scale * 0.38)
						FuelStation.draw_icon(self)
					Action.BUS_TERMINAL:
						draw_set_transform(center * ui_scale * icon_scale, 0, Vector2.ONE * ui_scale * icon_scale * 0.38)
						BusTerminalArt.draw_icon(self)
					Action.WAREHOUSE:
						draw_set_transform(center * ui_scale * icon_scale, 0, Vector2.ONE * ui_scale * icon_scale * 0.38)
						Icons.draw_warehouse_icon(self)
					Action.LAMP:
						draw_set_transform((center + Vector2(-4, 20)) * ui_scale * icon_scale, 0, Vector2.ONE * ui_scale * icon_scale * 0.75)
						Lamp.draw_picture(self)
					Action.SNOWMAN:
						# The same snowman as in the winter map, a little larger; its feet sit on the button's lower part.
						draw_set_transform((center + Vector2(0, 22)) * ui_scale * icon_scale, 0, Vector2.ONE * ui_scale * icon_scale * 1.25)
						ChristmasArt.snowman(self, Vector2.ZERO)
					Action.GARDEN:
						draw_set_transform(center * ui_scale * icon_scale, 0, Vector2.ONE * ui_scale * icon_scale * 0.65)
						GardenArt.draw_icon(self)
					Action.PLAYGROUND:
						draw_set_transform(center * ui_scale * icon_scale, 0, Vector2.ONE * ui_scale * icon_scale * 0.65)
						PlaygroundArt.draw_icon(self)
					Action.OBSERVATORY:
						draw_set_transform(center * ui_scale * icon_scale, 0, Vector2.ONE * ui_scale * icon_scale * 0.62)
						ObservatoryArt.draw_icon(self)
					Action.CAR:
						draw_set_transform(center * ui_scale * icon_scale, 0, Vector2.ONE * ui_scale * icon_scale * 1.35)
						CarArt.draw_car(self, Color("2e86ab"))
					Action.SIGNS:
						# A main-road sign high on the left, a give-way sign lower on the right.
						SignArt.draw_sign(self, center + Vector2(-9, 17), "main", false, 0.95)
						SignArt.draw_sign(self, center + Vector2(9, 25), "yield", false, 0.92)
					Action.SIGN_MAIN, Action.SIGN_STOP, Action.SIGN_ERASE:
						SignArt.draw_sign(self, center + Vector2(-5 if drawn_action == Action.SIGN_ERASE else 0, 25), "stop" if drawn_action == Action.SIGN_STOP else "main", false, 1.5)
						if drawn_action == Action.SIGN_ERASE: Icons.draw_icon(self, Icons.ERASE, Rect2(center + Vector2(0, -3), Vector2(26, 26)), ink)
					Action.TRAFFIC_LIGHT:
						TrafficLightArt.draw_icon(self, center + Vector2(0, 4), 1.0)
					Action.TRAIN_SIGNAL:
						RailSignalArt.draw_icon(self, center + Vector2(0, 4), 1.0)
					Action.ERASE:
						# The rail eraser: a track with a small eraser at the lower right, as the road and footpath erasers.
						Icons.draw_icon(self, Icons.TRACK, Rect2(center - Vector2.ONE * 23, Vector2.ONE * 46), ink)
						Icons.draw_icon(self, Icons.ERASE, Rect2(center + Vector2(0, -3), Vector2(26, 26)), ink)
					Action.ROAD_ERASE:
						Icons.draw_icon(self, Icons.ROAD, Rect2(center - Vector2.ONE * 23, Vector2.ONE * 46), ink)
						Icons.draw_icon(self, Icons.ERASE, Rect2(center + Vector2(0, -3), Vector2(26, 26)), ink)
					Action.WALKWAY, Action.WALKWAY_ERASE:
						var path := PackedVector2Array([center + Vector2(-17, 17), center + Vector2(-5, 4), center + Vector2(6, -3), center + Vector2(17, -17)])
						draw_polyline(path, Color("bfae8c"), 15, true)
						draw_polyline(path, Color("e2d4b3"), 11, true)
						if drawn_action == Action.WALKWAY_ERASE: Icons.draw_icon(self, Icons.ERASE, Rect2(center + Vector2(0, -3), Vector2(26, 26)), ink)
					Action.STREAM, Action.STREAM_ERASE:
						var points := PackedVector2Array([center + Vector2(6, -20), center + Vector2(-5, -7), center + Vector2(3, 6), center + Vector2(-6, 19)])
						draw_polyline(points, Color("b5bd96"), 17, true)
						draw_polyline(points, Color("8fbcc5"), 12, true)
						if drawn_action == Action.STREAM_ERASE: Icons.draw_icon(self, Icons.ERASE, Rect2(center + Vector2(0, -3), Vector2(26, 26)), ink)
					Action.POND:
						var pond_bank := PackedVector2Array()
						var pond_water := PackedVector2Array()
						for i in 18:
							var angle := TAU * i / 18.0
							pond_bank.append(center + Vector2(cos(angle) * 15, sin(angle) * 10))
							pond_water.append(center + Vector2(cos(angle) * 11, sin(angle) * 6.5))
						draw_polyline(PackedVector2Array([center + Vector2(-27, 0), center + Vector2(-14, 0)]), Color("b5bd96"), 9, true)
						draw_polyline(PackedVector2Array([center + Vector2(14, 0), center + Vector2(27, 0)]), Color("b5bd96"), 9, true)
						draw_colored_polygon(pond_bank, Color("b5bd96"))
						draw_colored_polygon(pond_water, Color("8fbcc5"))
						draw_line(center + Vector2(-6, 3), center + Vector2(4, 3), Color("7fae6b"), 3, true)
					Action.LAKE:
						var shore := PackedVector2Array([Vector2(-20, 2), Vector2(-17, -8), Vector2(-8, -14), Vector2(3, -12), Vector2(9, -7), Vector2(17, -7), Vector2(21, 1), Vector2(17, 9), Vector2(7, 14), Vector2(-9, 13), Vector2(-17, 9)])
						for i in shore.size(): shore[i] += center
						draw_colored_polygon(shore, Color("8fbcc5"))
						shore.append(shore[0])
						draw_polyline(shore, Color("b5bd96"), 3, true)
						draw_line(center + Vector2(-9, 2), center + Vector2(2, 2), Color("d5e8e9"), 2, true)
					Action.STATION, Action.SMALL_STATION:
						var draw_scale := ui_scale * icon_scale * 0.17
						draw_set_transform(center * ui_scale * icon_scale - Vector2(0, -93) * draw_scale, 0, Vector2.ONE * draw_scale)
						Station.draw_picture(self, drawn_action == Action.SMALL_STATION)
					Action.COTTAGE, Action.TOWNHOUSE, Action.FARM:
						draw_set_transform(center * ui_scale * icon_scale + Vector2(0, 6) * ui_scale, 0, Vector2.ONE * ui_scale * icon_scale * 0.42)
						HouseArt.draw_house(self, HOUSE_ACTIONS[drawn_action], plate.bg_color)
					Action.SPRING:
						for i in 5: draw_circle(center + Vector2.from_angle(i * TAU / 5) * 11, 9, Color("d7a8af"))
						draw_circle(center, 7, Color("cfac5d"))
					Action.AUTUMN:
						draw_colored_polygon(PackedVector2Array([center + Vector2(0, -22), center + Vector2(17, -4), center + Vector2(12, 12), center + Vector2(0, 17), center + Vector2(-12, 9), center + Vector2(-17, -4)]), Color("c49354"))
						draw_line(center + Vector2(0, 24), center + Vector2(0, -12), ink, 2, true)
					Action.WINTER:
						for i in 6:
							var ray := Vector2.from_angle(i * TAU / 6)
							draw_line(center, center + ray * 22, ink, 2.5, true)
							for side in [-1, 1]: draw_line(center + ray * 13, center + ray * 13 + ray.rotated(side * PI / 3) * 7, ink, 2, true)
					Action.MORNING:
						Icons.draw_morning(self, center, ink)
					Action.DAY_AUTO:
						Icons.draw_day_auto(self, center, ink)
					Action.SEASON_FAST, Action.SEASON_NORMAL, Action.SEASON_SLOW:
						# More and taller bars mean a faster season change; no reading needed.
						var bars := 3 if drawn_action == Action.SEASON_FAST else (2 if drawn_action == Action.SEASON_NORMAL else 1)
						for i in bars:
							var bar_height := 12.0 + i * 8.0
							var bar_x := center.x + (float(i) - float(bars - 1) * 0.5) * 13.0
							draw_rect(Rect2(bar_x - 3.5, center.y + 16.0 - bar_height, 7.0, bar_height), ink, true)
							draw_circle(Vector2(bar_x, center.y + 16.0 - bar_height), 3.5, ink)
					Action.CHRISTMAS:
						ChristmasArt.draw_button_icon(self, center, selected, dark)
					Action.NEW_WORLD:
						# A landscape with a house and a green plus badge:
						# a new place to build, not a view switch.
						Icons.draw_new_world_icon(self, center, 24.0, ink, dark)
					Action.RESET, Action.CONFIRM_RESET:
						# An empty meadow: grass, flowers and a small sun.
						Icons.draw_meadow_icon(self, center, 19.0, ink, dark)
					Action.ROCKS:
						draw_set_transform(center * ui_scale * icon_scale, 0, Vector2.ONE * ui_scale * icon_scale * 0.48)
						RockArt.draw_stones(self, RockArt.stones(0), false)
					Action.FOREST, Action.FIELD, Action.MEADOW, Action.GENERATE:
						var kind: String = LANDSCAPE_ACTIONS.get(drawn_action, "forest")
						if kind == "forest":
							draw_line(center + Vector2(0, -3), center + Vector2(0, 20), Color("8b704d"), 6, true)
							for at in [Vector2(-9, -3), Vector2(9, -3), Vector2(0, -17)]: draw_circle(center + at, 14, Color("66975c"))
						elif kind == "field":
							for x in [-13, 0, 13]:
								draw_line(center + Vector2(x, 20), center + Vector2(x, -17), Color("b49348"), 2, true)
								for y in [-10, -2, 6]:
									for side in [-1, 1]: draw_line(center + Vector2(x, y), center + Vector2(x + side * 6, y - 7), Color("c6a54f"), 4, true)
						else:
							for x in [-13, 0, 13]: draw_polyline(PackedVector2Array([center + Vector2(x - 5, 3), center + Vector2(x, 17), center + Vector2(x + 4, -3)]), Color("7aa166"), 3, true)
							draw_circle(center + Vector2(8, -12), 7, Color("f1d7ad"))
							draw_circle(center + Vector2(8, -12), 3, Color("cfaa55"))
					Action.VILLAGE:
						_draw_small_house(center + Vector2(-10, 19), Vector2(22, 15), Color("c9705a"))
						_draw_small_house(center + Vector2(14, 19), Vector2(18, 12), Color("7f8fa8"))
						draw_line(center + Vector2(9, -2), center + Vector2(9, -10), Color("8b704d"), 4, true)
						draw_circle(center + Vector2(9, -15), 9, Color("66975c"))
					Action.TOWN:
						_draw_small_house(center + Vector2(-16, 14), Vector2(15, 20), Color("c9705a"))
						_draw_small_house(center + Vector2(1, 14), Vector2(15, 28), Color("7f8fa8"))
						_draw_small_house(center + Vector2(18, 14), Vector2(15, 17), Color("c08a4f"))
						draw_line(center + Vector2(-25, 19), center + Vector2(27, 19), Color("8f908e"), 7)
						for x in [-19, -5, 9]: draw_line(center + Vector2(x, 19), center + Vector2(x + 7, 19), Color("f4f1e6"), 1.5)
					Action.WATERSIDE:
						_draw_small_house(center + Vector2(-12, 5), Vector2(20, 13), Color("c9705a"))
						draw_colored_polygon(PackedVector2Array([center + Vector2(8, -20), center + Vector2(8, 2), center + Vector2(24, 2)]), Color("f4f1e6"))
						# The pale sail needs an ink outline to survive the light tile.
						draw_polyline(PackedVector2Array([center + Vector2(8, -20), center + Vector2(8, 2), center + Vector2(24, 2), center + Vector2(8, -20)]), ink, 1.8, true)
						draw_colored_polygon(PackedVector2Array([center + Vector2(1, 4), center + Vector2(26, 4), center + Vector2(20, 11), center + Vector2(6, 11)]), Color("b0794f"))
						for y in [13, 19]:
							var wave := PackedVector2Array()
							for x in range(-26, 28, 3): wave.append(center + Vector2(x, y + sin(x * 0.5) * 2.0))
							draw_polyline(wave, Color("6fa8c9"), 3.5, true)
					Action.PERSON, Action.CAT, Action.DOG, Action.TURTLE, Action.DEER, Action.ANIMAL, Action.SNOWMAN_CHARACTER:
						var kind: String = CHARACTER_ACTIONS[drawn_action]
						draw_set_transform(center * ui_scale * icon_scale, 0, Vector2.ONE * ui_scale * icon_scale * 0.85)
						CharacterArt.draw_character(self, kind, Color("648fc0"))
		if not icon_only and (action in [Action.ENVIRONMENT, Action.HAND] or GROUP_ROWS.has(action)):
			draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * ui_scale)
			Icons.draw_icon(self, Icons.CHEVRON, Rect2(bounds.x - 23, 1, 20, 16), ink)
		var label := display_label()
		# Písmo rasterizovat rovnou ve větší logické velikosti, ne zvětšovat malý atlas.
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var font_size := fitted_font_size()
		if not icon_only: draw_string(ThemeDB.fallback_font, Vector2(0, (bounds.y - 13 * icon_scale) * ui_scale), label, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, ink)
		if update_available: draw_circle(Vector2(size.x - 12 * ui_scale, 12 * ui_scale), 5 * ui_scale, Color("d38646"))


## An empty cell between blocks of the toolbar. In a single row it draws a faint divider.
class ToolSpacer extends Control:
	var dark := false
	var ui_scale := 1.0

	func _draw() -> void:
		var ink := Color("dce5d2", 0.3) if dark else Color("4d6343", 0.35)
		var x := size.x * 0.5
		draw_line(Vector2(x, size.y * 0.25), Vector2(x, size.y * 0.75), ink, 2.0 * ui_scale, true)
