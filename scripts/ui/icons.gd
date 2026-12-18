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


## "Okýnko ven" — the little window of the "Teď" button: the REAL
## outside right now (season + day phase + live Moon phase). Drawn in
## the caller's transform space inside `rect` (38x34 logical px at
## scale 1): seasonal sky fill, a soft hill along the bottom, the sun
## low at the horizon in morning/evening (hidden behind the hill),
## high at day, and a tiny phase disc with stars at night.
static func draw_now_window(canvas: CanvasItem, rect: Rect2, season: String, phase: String, moon_phase: float, moon_waxing: bool, frame_color: Color) -> void:
	var sky_top := Color("9bc7ea")
	var horizon_band := Color(0, 0, 0, 0)
	match phase:
		"morning":
			horizon_band = Color("d8b98e", 0.55)
		"evening":
			sky_top = Color("7e6f92")
			horizon_band = Color("d99268", 0.6)
		"night":
			sky_top = Color("1b2c4a")
	var sky_box := StyleBoxFlat.new()
	sky_box.set_corner_radius_all(6)
	sky_box.bg_color = sky_top
	canvas.draw_style_box(sky_box, rect)
	if horizon_band.a > 0.0:
		var band := PackedVector2Array([
			rect.position + Vector2(2, rect.size.y * 0.55), rect.position + Vector2(rect.size.x - 2, rect.size.y * 0.5),
			rect.position + Vector2(rect.size.x - 2, rect.size.y), rect.position + Vector2(2, rect.size.y)])
		canvas.draw_colored_polygon(band, horizon_band)
	var sun_pos := Vector2.ZERO
	match phase:
		"morning":
			sun_pos = rect.position + Vector2(rect.size.x * 0.5, rect.size.y * 0.72)
		"evening":
			sun_pos = rect.position + Vector2(rect.size.x * 0.5, rect.size.y * 0.72)
		"day":
			sun_pos = rect.position + Vector2(rect.size.x * 0.68, rect.size.y * 0.34)
	if phase != "night":
		canvas.draw_circle(sun_pos, 5.0, Color("f2c053"))
		if phase == "day":
			for i in 8:
				var a := TAU * float(i) / 8.0
				canvas.draw_line(sun_pos + Vector2(cos(a), sin(a)) * 6.5, sun_pos + Vector2(cos(a), sin(a)) * 8.5, Color("f2c053"), 1.6, true)
	else:
		for dot in [Vector2(0.18, 0.22), Vector2(0.34, 0.4), Vector2(0.55, 0.18), Vector2(0.68, 0.48), Vector2(0.22, 0.52)]:
			canvas.draw_circle(rect.position + Vector2(rect.size.x * dot.x, rect.size.y * dot.y), 1.1, Color(1, 1, 1, 0.85))
		draw_moon_disc(canvas, rect.position + Vector2(rect.size.x * 0.72, rect.size.y * 0.32), 5.5, moon_phase, moon_waxing)
	var hill_color := Color("6faf4e")
	match season:
		"winter":
			hill_color = Color("eef6fc")
		"spring":
			hill_color = Color("9ccb6e")
		"autumn":
			hill_color = Color("d98d4a")
	var hill := PackedVector2Array()
	for i in 9:
		var t := float(i) / 8.0
		hill.append(rect.position + Vector2(2.0 + t * (rect.size.x - 4.0), rect.size.y - 7.0 - sin(t * PI) * 3.0))
	hill.append(rect.position + Vector2(rect.size.x - 2, rect.size.y - 1))
	hill.append(rect.position + Vector2(2, rect.size.y - 1))
	canvas.draw_colored_polygon(hill, hill_color)
	if season == "spring":
		for dot in [Vector2(0.3, 0.8), Vector2(0.55, 0.86), Vector2(0.75, 0.78)]:
			canvas.draw_circle(rect.position + Vector2(rect.size.x * dot.x, rect.size.y * dot.y), 1.4, Color("f4a9c0"))
	var frame := StyleBoxFlat.new()
	frame.set_corner_radius_all(6)
	frame.bg_color = Color(0, 0, 0, 0)
	frame.set_border_width_all(2)
	frame.border_color = frame_color
	canvas.draw_style_box(frame, rect)
	var cross := Color(frame_color, 0.45)
	canvas.draw_line(rect.position + Vector2(rect.size.x * 0.5, 2), rect.position + Vector2(rect.size.x * 0.5, rect.size.y - 2), cross, 1.4, true)
	canvas.draw_line(rect.position + Vector2(2, rect.size.y * 0.5), rect.position + Vector2(rect.size.x - 2, rect.size.y * 0.5), cross, 1.4, true)


## A small Moon phase disc (radius `r`): slate earthshine disc with
## the lit part cream — readable at button size in every phase,
## New Moon included. `phase` 0..1 (0 new, 0.5 full).
static func draw_moon_disc(canvas: CanvasItem, center: Vector2, r: float, phase: float, waxing: bool) -> void:
	canvas.draw_circle(center, r, Color("54677f"))
	var p := clampf(phase, 0.0, 1.0)
	if not waxing:
		p = 1.0 - p
	if p <= 0.02:
		# New Moon: no lit sliver — a thin luminous rim says "Moon".
		var rim_start := -PI * 0.5 if waxing else PI * 0.5
		canvas.draw_arc(center, r - 0.8, rim_start, rim_start + PI, 16, Color("f5eedd"), 1.4, true)
		return
	if p >= 0.98:
		canvas.draw_circle(center, r, Color("f5eedd"))
		return
	var side := 1.0 if waxing else -1.0
	var lit := PackedVector2Array()
	lit.append(center + Vector2(0, -r))
	for i in 7:
		var a := -PI * 0.5 + PI * float(i + 1) / 8.0
		lit.append(center + Vector2(side * cos(a) * r, sin(a) * r))
	# Terminator back from the bottom point to the top (the limb
	# above already walked top -> bottom along the lit side).
	var bulge := side * clampf(cos(p * TAU), -0.98, 0.98) * r
	for i in 7:
		var t := 1.0 - float(i + 1) / 8.0
		lit.append(center + Vector2(bulge * sin(t * PI), -r + 2.0 * r * t))
	canvas.draw_colored_polygon(lit, Color("f5eedd"))


## The live analog clock of the "Teď" button: soft dial, crisp ring,
## four cardinal dots and real hour/minute hands.
static func draw_now_clock(canvas: CanvasItem, center: Vector2, radius: float, hour: int, minute: int, ring_color: Color, hand_color: Color) -> void:
	canvas.draw_circle(center, radius, Color(1, 1, 1, 0.35))
	canvas.draw_arc(center, radius, 0.0, TAU, 32, ring_color, 1.8, true)
	for i in 4:
		var a := TAU * float(i) / 4.0 - PI * 0.5
		canvas.draw_circle(center + Vector2(cos(a), sin(a)) * radius * 0.72, 1.5, hand_color)
	var hour_a := TAU * (float(hour % 12) + float(minute) / 60.0) / 12.0 - PI * 0.5
	var minute_a := TAU * float(minute % 60) / 60.0 - PI * 0.5
	canvas.draw_line(center, center + Vector2(cos(hour_a), sin(hour_a)) * radius * 0.55, hand_color, 2.4, true)
	canvas.draw_line(center, center + Vector2(cos(minute_a), sin(minute_a)) * radius * 0.8, hand_color, 1.8, true)
	canvas.draw_circle(center, 1.8, hand_color)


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
