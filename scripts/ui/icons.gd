extends RefCounted
## Shared monochrome SVG catalog. Import once, tint when drawing.
## Add artwork under assets/icons/custom or its licensed vendor directory.
## Icon keys: pass these to draw_icon or TEXTURES instead of bare strings.
const GRID_AID := "grid_aid"
const MAGNET_AID := "magnet_aid"
const WEATHER_CLEAR := "weather_clear"
const RAIN := "rain"
const SNOW := "snow"
const FOG := "fog"
const FOLLOW := "follow"
const MENU := "menu"
const PAUSE := "pause"
const PLAY := "play"
const STOP := "stop"
const DOWNLOAD := "download"
const BATTERY := "battery"
const VIEW_MAP := "view_map"
const VIEW_LANDSCAPE := "view_landscape"
const VIEW_CAB := "view_cab"
const VIEW_FORWARD := "view_forward"
const VIEW_CHASE := "view_chase"
const TURN_AROUND := "turn_around"
const FASTER := "faster"
const SLOWER := "slower"
const AUTO_DRIVE := "auto_drive"
const UPLOAD := "upload"
const MUSIC := "music"
const MUSIC_OFF := "music_off"
const ROAD := "road"
const FOREST_ROAD := "forest_road"
const HAND := "hand"
const CINEMA := "cinema"
const TRAIN := "train"
const PIER := "pier"
const BOAT := "boat"
const POND := "pond"
const WAGON := "wagon"
const TRACK := "track"
const STATION := "station"
const CROSSING := "crossing"
const TUNNEL := "tunnel"
const BRIDGE := "bridge"
const REPAIR := "repair"
const ERASE := "erase"
const UNDO := "undo"
const REDO := "redo"
const HOME := "home"
const RESET := "reset"
const CLOSE := "close"
const TRASH := "trash"
const TRASH_BODY := "trash_body"
const TRASH_LID := "trash_lid"
const SUN := "sun"
const MOON := "moon"
const STAR := "star"
const TABLET := "tablet"
const AUTO := "auto"
const SEASON_AUTO := "season_auto"
const ENVIRONMENT := "environment"
const SWITCH := "switch"
const CHEVRON := "chevron"
const TEXTURES := {
	GRID_AID: preload("res://assets/icons/custom/grid-aid.svg"),
	MAGNET_AID: preload("res://assets/icons/custom/magnet-aid.svg"),
	WEATHER_CLEAR: preload("res://assets/icons/tabler/cloud.svg"),
	RAIN: preload("res://assets/icons/tabler/cloud-rain.svg"),
	SNOW: preload("res://assets/icons/tabler/cloud-snow.svg"),
	FOG: preload("res://assets/icons/tabler/mist.svg"),
	FOLLOW: preload("res://assets/icons/tabler/eye.svg"),
	MENU: preload("res://assets/icons/tabler/menu-2.svg"),
	PAUSE: preload("res://assets/icons/tabler/player-pause.svg"),
	PLAY: preload("res://assets/icons/tabler/player-play.svg"),
	STOP: preload("res://assets/icons/tabler/player-stop.svg"),
	DOWNLOAD: preload("res://assets/icons/tabler/download.svg"),
	BATTERY: preload("res://assets/icons/tabler/battery-2.svg"),
	VIEW_MAP: preload("res://assets/icons/tabler/map.svg"),
	VIEW_LANDSCAPE: preload("res://assets/icons/tabler/box.svg"),
	VIEW_CAB: preload("res://assets/icons/tabler/steering-wheel.svg"),
	VIEW_FORWARD: preload("res://assets/icons/custom/view-forward.svg"),
	VIEW_CHASE: preload("res://assets/icons/custom/view-chase.svg"),
	TURN_AROUND: preload("res://assets/icons/custom/turn-around.svg"),
	FASTER: preload("res://assets/icons/custom/faster.svg"),
	SLOWER: preload("res://assets/icons/custom/slower.svg"),
	AUTO_DRIVE: preload("res://assets/icons/custom/auto-drive.svg"),
	UPLOAD: preload("res://assets/icons/custom/upload.svg"),
	MUSIC: preload("res://assets/icons/tabler/music.svg"),
	MUSIC_OFF: preload("res://assets/icons/tabler/music-off.svg"),
	ROAD: preload("res://assets/icons/tabler/road.svg"),
	FOREST_ROAD: preload("res://assets/icons/custom/forest-road.svg"),
	HAND: preload("res://assets/icons/tabler/hand-stop.svg"),
	CINEMA: preload("res://assets/icons/tabler/movie.svg"),
	TRAIN: preload("res://assets/icons/custom/train.svg"),
	PIER: preload("res://assets/icons/custom/pier.svg"),
	BOAT: preload("res://assets/icons/custom/boat.svg"),
	POND: preload("res://assets/icons/custom/pond.svg"),
	WAGON: preload("res://assets/icons/custom/wagon.svg"),
	TRACK: preload("res://assets/icons/tabler/track.svg"),
	STATION: preload("res://assets/icons/tabler/building-cottage.svg"),
	CROSSING: preload("res://assets/icons/tabler/barrier-block.svg"),
	TUNNEL: preload("res://assets/icons/tabler/building-tunnel.svg"),
	BRIDGE: preload("res://assets/icons/tabler/building-bridge.svg"),
	REPAIR: preload("res://assets/icons/tabler/tool.svg"),
	ERASE: preload("res://assets/icons/tabler/eraser.svg"),
	UNDO: preload("res://assets/icons/tabler/arrow-back-up.svg"),
	REDO: preload("res://assets/icons/tabler/arrow-forward-up.svg"),
	HOME: preload("res://assets/icons/tabler/focus-2.svg"),
	RESET: preload("res://assets/icons/tabler/refresh.svg"),
	CLOSE: preload("res://assets/icons/tabler/x.svg"),
	TRASH: preload("res://assets/icons/tabler/trash.svg"),
	TRASH_BODY: preload("res://assets/icons/tabler/trash-body.svg"),
	TRASH_LID: preload("res://assets/icons/tabler/trash-lid.svg"),
	SUN: preload("res://assets/icons/tabler/sun.svg"),
	MOON: preload("res://assets/icons/tabler/moon.svg"),
	STAR: preload("res://assets/icons/custom/star.svg"),
	TABLET: preload("res://assets/icons/tabler/device-tablet.svg"),
	AUTO: preload("res://assets/icons/tabler/contrast.svg"),
	SEASON_AUTO: preload("res://assets/icons/tabler/refresh.svg"),
	ENVIRONMENT: preload("res://assets/icons/tabler/sun-moon.svg"),
	SWITCH: preload("res://assets/icons/tabler/git-branch.svg"),
	CHEVRON: preload("res://assets/icons/tabler/chevron-up.svg")
}


static func draw_icon(canvas: CanvasItem, name: String, rect: Rect2, color: Color) -> void:
	canvas.draw_texture_rect(TEXTURES[name], rect, false, color)


## Morning: a golden semicircle rising over a horizon line, rays above and a
## small up-chevron (the sun climbs). Coordinates are canvas-local; the caller
## owns the transform, as with the other code-drawn toolbar icons.
static func draw_morning(canvas: CanvasItem, center: Vector2, ink: Color) -> void:
	var horizon := center.y + 9.0
	var sun := PackedVector2Array()
	for i in 13:
		var angle := PI + PI * float(i) / 12.0
		sun.append(Vector2(center.x + cos(angle) * 11.0, horizon + sin(angle) * 11.0))
	canvas.draw_colored_polygon(sun, Color("f0b95a"))
	for step in [-1.0, 0.0, 1.0]:
		var dir := Vector2(step * 0.55, -1.0).normalized()
		var base := Vector2(center.x, horizon - 11.0).lerp(center + Vector2(step * 14.0, -4.0), 0.55)
		canvas.draw_line(base + dir * 3.0, base + dir * 8.0, ink, 2.4, true)
	canvas.draw_line(Vector2(center.x - 20.0, horizon), Vector2(center.x + 20.0, horizon), ink, 3.0, true)
	var tip := center + Vector2(15.0, -19.0)
	canvas.draw_polyline(PackedVector2Array([tip + Vector2(-5.0, 4.0), tip, tip + Vector2(5.0, 4.0)]), ink, 2.6, true)


## Automatic day: a small golden sun (with a slate right half, hinting at
## night) wrapped by a circular arrow that keeps turning.
static func draw_day_auto(canvas: CanvasItem, center: Vector2, ink: Color) -> void:
	var night_half := PackedVector2Array()
	for i in 9:
		var angle := -PI * 0.5 + PI * float(i) / 8.0
		night_half.append(center + Vector2(cos(angle), sin(angle)) * 8.0)
	night_half.append(center)
	canvas.draw_circle(center, 8.0, Color("f0b95a"))
	canvas.draw_colored_polygon(night_half, Color("7d8aa5"))
	canvas.draw_arc(center, 15.0, -0.35 * PI, 1.45 * PI, 24, ink, 2.6, true)
	var head := center + Vector2(cos(1.45 * PI), sin(1.45 * PI)) * 15.0
	var tangent := Vector2(-sin(1.45 * PI), cos(1.45 * PI))
	canvas.draw_colored_polygon(PackedVector2Array([
		head + tangent * 6.0,
		head - tangent * 3.0 + Vector2(cos(1.45 * PI), sin(1.45 * PI)) * 5.0,
		head - tangent * 3.0 - Vector2(cos(1.45 * PI), sin(1.45 * PI)) * 5.0]), ink)
