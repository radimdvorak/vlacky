extends RefCounted
## Shared monochrome SVG catalog. Import once, tint when drawing.
## Add artwork under assets/icons/custom or its licensed vendor directory.
## Icon keys: pass these to draw_icon or TEXTURES instead of bare strings.
## Unified night-glass palette of the Planetarium thumb zones (and
## the cards that live strictly inside it): dark translucent plates,
## warm golden rim when active, cream ink.
const NIGHT_PLATE := Color(0.08, 0.12, 0.19, 0.84)
const NIGHT_PLATE_ON := Color(0.14, 0.21, 0.30, 0.90)
const NIGHT_INK := Color("f2e8ce")
const NIGHT_GOLD := Color("f0be5b")
const NIGHT_RIM := Color(0.95, 0.91, 0.80, 0.42)
const NIGHT_CARD := Color(0.07, 0.11, 0.18, 0.88)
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
const STEERING_WHEEL := "steering_wheel"
const STEER_ARROWS := "steer_arrows"
const STEER_TILT := "steer_tilt"
const DRIVE_ASSIST := "drive_assist"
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
	# Story-drawn (V1'); the texture only satisfies the catalog invariant and
	# is the fallback artwork if ever drawn generically.
	STEERING_WHEEL: preload("res://assets/icons/tabler/steering-wheel.svg"),
	STEER_ARROWS: preload("res://assets/icons/custom/steer-arrows.svg"),
	STEER_TILT: preload("res://assets/icons/custom/steer-tilt.svg"),
	DRIVE_ASSIST: preload("res://assets/icons/custom/drive-assist.svg"),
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


## --- Storybook HUD icons (Variant B, "thumb zones for tablet") ---
## Procedural drawers matching the approved prototype geometry:
## `center` + nominal radius `r` (the icon spans roughly 2r), `ink`
## is the plate's line colour and `dark` picks the dark-theme fills.
## The plain SVG textures stay in TEXTURES for every other caller.


static func _alpha(col: Color, fade: float) -> Color:
	var out := col
	out.a *= clampf(fade, 0.0, 1.0)
	return out


static func draw_four_star(canvas: CanvasItem, center: Vector2, outer: float, inner: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 8:
		var a := -PI * 0.5 + TAU * float(i) / 8.0
		pts.append(center + Vector2(cos(a), sin(a)) * (outer if i % 2 == 0 else inner))
	canvas.draw_colored_polygon(pts, col)


## Night plate of a Planetarium thumb button: translucent dark
## circle, cream rim when idle, golden rim when active, and (for the
## 3-state toggles) two small state dots near the bottom rim.
## `state` 0 = off, 1 = partial, 2 = full; `total_states` 1 = plain.
static func draw_night_circle(canvas: CanvasItem, rect: Rect2, state := 0, total_states := 1, ui_scale := 1.0) -> void:
	var s := ui_scale
	var c := rect.get_center()
	var r := minf(rect.size.x, rect.size.y) * 0.5
	canvas.draw_circle(c + Vector2(0, 2.5 * s), r, Color(0.02, 0.04, 0.08, 0.45))
	canvas.draw_circle(c, r, NIGHT_PLATE_ON if state > 0 else NIGHT_PLATE)
	var rim_col := NIGHT_RIM
	var rim_w := maxf(1.5, 2.0 * s)
	if state >= 2 or (total_states == 1 and state == 1):
		rim_col = Color(NIGHT_GOLD, 0.95)
		rim_w = maxf(2.2, 2.8 * s)
	elif state == 1 and total_states >= 2:
		rim_col = Color(NIGHT_GOLD, 0.68)
		rim_w = maxf(2.0, 2.4 * s)
	canvas.draw_arc(c, r - rim_w * 0.4, 0.0, TAU, 48, rim_col, rim_w, true)
	if total_states >= 2:
		var dy := r * 0.72
		var dx := r * 0.16
		for idx in 2:
			var dot_c := c + Vector2(-dx if idx == 0 else dx, dy)
			canvas.draw_circle(dot_c, maxf(2.2, 2.6 * s), NIGHT_GOLD if state >= idx + 1 else Color(NIGHT_INK, 0.25))


## Bird's-eye 3D landscape: rolling green hills, a little round
## tree and a gliding bird above. `vivid` is the chosen state.
static func draw_landscape_icon(canvas: CanvasItem, c: Vector2, r: float, ink: Color, vivid := true) -> void:
	var w := maxf(1.8, r * 0.12)
	var hill_back := Color("8ab86b") if vivid else Color("8ab86b", 0.72)
	var hill_front := Color("63994a") if vivid else Color("63994a", 0.72)
	var h1 := PackedVector2Array()
	for i in 13:
		var t := float(i) / 12.0
		h1.append(c + Vector2(lerpf(-r * 0.30, r * 0.96, t), r * 0.62 - sin(t * PI) * r * 0.66))
	h1.append(c + Vector2(r * 0.96, r * 0.68))
	h1.append(c + Vector2(-r * 0.30, r * 0.68))
	canvas.draw_colored_polygon(h1, hill_back)
	var h2 := PackedVector2Array()
	for i in 13:
		var t := float(i) / 12.0
		h2.append(c + Vector2(lerpf(-r * 0.96, r * 0.42, t), r * 0.68 - sin(t * PI) * r * 0.50))
	h2.append(c + Vector2(r * 0.42, r * 0.68))
	h2.append(c + Vector2(-r * 0.96, r * 0.68))
	canvas.draw_colored_polygon(h2, hill_front)
	canvas.draw_line(c + Vector2(-r * 0.94, r * 0.68), c + Vector2(r * 0.94, r * 0.68), ink, w, true)
	var tx := c.x - r * 0.34
	var ty := c.y + r * 0.18
	canvas.draw_line(Vector2(tx, ty + r * 0.08), Vector2(tx, ty - r * 0.24), Color("7d5336"), w * 1.1, true)
	canvas.draw_circle(Vector2(tx, ty - r * 0.34), r * 0.22, Color("4d843c"))
	canvas.draw_arc(Vector2(tx, ty - r * 0.34), r * 0.22, 0.0, TAU, 24, ink, w * 0.65, true)
	var bc := c + Vector2(r * 0.26, -r * 0.56)
	canvas.draw_polyline(PackedVector2Array([
		bc + Vector2(-r * 0.34, r * 0.04), bc + Vector2(-r * 0.14, -r * 0.14),
		bc + Vector2(0.0, r * 0.02), bc + Vector2(r * 0.16, -r * 0.14),
		bc + Vector2(r * 0.36, r * 0.04)]), ink, w * 0.95, true)


## New world: a small landscape with a house, a sun and a green plus
## badge in the corner — a new place to build in, clearly different
## from the map, the 3D-view hills and the Krajina tree tool.
static func draw_new_world_icon(canvas: CanvasItem, c: Vector2, r: float, ink: Color, dark := false) -> void:
	var w := maxf(1.8, r * 0.12)
	var sun_c := c + Vector2(-r * 0.58, -r * 0.52)
	canvas.draw_circle(sun_c, r * 0.26, Color("f0b95a"))
	for i in 6:
		var a := TAU * float(i) / 6.0 + 0.3
		canvas.draw_line(sun_c + Vector2.from_angle(a) * r * 0.34, sun_c + Vector2.from_angle(a) * r * 0.46, Color("f0b95a"), w * 0.8, true)
	var hill_back := PackedVector2Array()
	for i in 9:
		var t := float(i) / 8.0
		hill_back.append(c + Vector2(lerpf(-r * 1.0, r * 0.35, t), r * 0.55 - sin(t * PI) * r * 0.55))
	hill_back.append(c + Vector2(r * 0.35, r * 0.72))
	hill_back.append(c + Vector2(-r * 1.0, r * 0.72))
	canvas.draw_colored_polygon(hill_back, Color("8ab86b"))
	var hill_front := PackedVector2Array()
	for i in 9:
		var t := float(i) / 8.0
		hill_front.append(c + Vector2(lerpf(-r * 0.75, r * 1.05, t), r * 0.72 - sin(t * PI) * r * 0.42))
	hill_front.append(c + Vector2(r * 1.05, r * 0.82))
	hill_front.append(c + Vector2(-r * 0.75, r * 0.82))
	canvas.draw_colored_polygon(hill_front, Color("63994a"))
	canvas.draw_line(c + Vector2(-r * 1.02, r * 0.74), c + Vector2(r * 1.06, r * 0.84), ink, w, true)
	# A little house on the front hill.
	var hx := c.x + r * 0.28
	var hy := c.y + r * 0.52
	canvas.draw_rect(Rect2(hx - r * 0.26, hy - r * 0.30, r * 0.52, r * 0.34), Color("f1e6cf"))
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(hx - r * 0.34, hy - r * 0.28), Vector2(hx, hy - r * 0.52), Vector2(hx + r * 0.34, hy - r * 0.28)]), Color("c9705a"))
	canvas.draw_rect(Rect2(hx - r * 0.07, hy - r * 0.14, r * 0.14, r * 0.18), Color("8b704d"))
	# The green plus badge: new.
	var badge := c + Vector2(r * 0.66, -r * 0.62)
	canvas.draw_circle(badge, r * 0.38, Color("2f9e44") if not dark else Color("51cf66"))
	canvas.draw_arc(badge, r * 0.36, 0.0, TAU, 24, ink, w * 0.7, true)
	canvas.draw_line(badge + Vector2(-r * 0.21, 0), badge + Vector2(r * 0.21, 0), Color.WHITE, r * 0.17, true)
	canvas.draw_line(badge + Vector2(0, -r * 0.21), badge + Vector2(0, r * 0.21), Color.WHITE, r * 0.17, true)


## Empty meadow: a rolling grass hill with tufts, two flowers and a
## small sun. No refresh arrows — it reads as a meadow, not a reload.
static func draw_meadow_icon(canvas: CanvasItem, c: Vector2, r: float, ink: Color, dark := false) -> void:
	var sun_c := c + Vector2(r * 0.62, -r * 0.58)
	canvas.draw_circle(sun_c, r * 0.24, Color("f0b95a"))
	canvas.draw_arc(sun_c, r * 0.24, 0.0, TAU, 24, ink, maxf(1.2, r * 0.07), true)
	var hill := PackedVector2Array()
	for i in 11:
		var t := float(i) / 10.0
		hill.append(c + Vector2(lerpf(-r * 1.05, r * 1.05, t), r * 0.30 + sin(t * PI) * r * 0.18))
	hill.append(c + Vector2(r * 1.05, r * 0.85))
	hill.append(c + Vector2(-r * 1.05, r * 0.85))
	canvas.draw_colored_polygon(hill, Color("63994a") if not dark else Color("7db56e"))
	var crest := PackedVector2Array()
	for i in 11:
		var t := float(i) / 10.0
		crest.append(c + Vector2(lerpf(-r * 1.05, r * 1.05, t), r * 0.30 + sin(t * PI) * r * 0.18))
	canvas.draw_polyline(crest, ink, maxf(1.6, r * 0.10), true)
	var grass := Color("3e7040") if not dark else Color("a8cc7e")
	for fx in [-0.65, -0.15, 0.45]:
		var base := c + Vector2(r * fx, r * (0.52 + 0.10 * sin((fx + 1.05) / 2.1 * PI)))
		for side in [-1.0, 0.0, 1.0]:
			canvas.draw_line(base, base + Vector2(side * r * 0.13, -r * 0.30), grass, maxf(1.4, r * 0.09), true)
	for flower in [Vector2(-0.38, 0.30), Vector2(0.18, 0.16)]:
		var head := c + Vector2(r * flower.x, r * flower.y)
		canvas.draw_line(head + Vector2(0, r * 0.30), head, grass, maxf(1.4, r * 0.09), true)
		for i in 5:
			var a := TAU * float(i) / 5.0
			canvas.draw_circle(head + Vector2.from_angle(a) * r * 0.13, r * 0.10, Color("f4a9c0"))
		canvas.draw_circle(head, r * 0.09, Color("f2c053"))


## Padlock: a shackle arc over a rounded body with a keyhole. Stroke
## only, so it reads on both plates at tile size.
static func draw_padlock_icon(canvas: CanvasItem, c: Vector2, r: float, ink: Color) -> void:
	var w := maxf(1.8, r * 0.20)
	canvas.draw_arc(c + Vector2(0, -r * 0.28), r * 0.58, PI, TAU, 20, ink, w, true)
	var body := StyleBoxFlat.new()
	body.bg_color = Color(0, 0, 0, 0)
	body.border_color = ink
	body.set_border_width_all(maxi(2, roundi(w)))
	body.set_corner_radius_all(maxi(2, roundi(r * 0.22)))
	body.content_margin_left = -1.0
	var body_rect := Rect2(c + Vector2(-r * 0.72, -r * 0.34), Vector2(r * 1.44, r * 1.20))
	canvas.draw_style_box(body, body_rect)
	canvas.draw_circle(c + Vector2(0, r * 0.12), r * 0.16, ink)
	canvas.draw_line(c + Vector2(0, r * 0.16), c + Vector2(0, r * 0.48), ink, w * 0.85, true)


## Czech flag (3:2, as drawn at tile size): white over red with the
## blue hoist triangle, real colours in both appearances and a thin
## outline so the white band stays visible on light and dark plates.
static func draw_czech_flag(canvas: CanvasItem, rect: Rect2, outline: Color) -> void:
	canvas.draw_rect(Rect2(rect.position, Vector2(rect.size.x, rect.size.y * 0.5)), Color("f5f5f5"))
	canvas.draw_rect(Rect2(rect.position + Vector2(0, rect.size.y * 0.5), Vector2(rect.size.x, rect.size.y * 0.5)), Color("d7141a"))
	canvas.draw_colored_polygon(PackedVector2Array([rect.position, rect.position + Vector2(0, rect.size.y), rect.position + Vector2(rect.size.x * 0.5, rect.size.y * 0.5)]), Color("11457e"))
	canvas.draw_rect(rect, outline, false, 1.6, true)


## Both diagonals of a flag as stripes cut off at its edge.
static func flag_diagonals(rect: Rect2, width: float) -> Array[PackedVector2Array]:
	var frame := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
	var stripes: Array[PackedVector2Array] = []
	for i in 2:
		var side := (frame[i + 2] - frame[i]).normalized().orthogonal() * width * 0.5
		var stripe := PackedVector2Array([frame[i] + side, frame[i + 2] + side, frame[i + 2] - side, frame[i] - side])
		stripes.append_array(Geometry2D.intersect_polygons(stripe, frame))
	return stripes


## British flag (Union Jack, simplified for tile size): blue field,
## white and red saltires, then the white and red cross of St George.
## Real colours in both appearances, thin outline like the Czech flag.
static func draw_british_flag(canvas: CanvasItem, rect: Rect2, outline: Color) -> void:
	canvas.draw_rect(rect, Color("012169"))
	for stripe in [[Color("ffffff"), 0.34], [Color("c8102e"), 0.16]]:
		for diagonal in flag_diagonals(rect, rect.size.y * stripe[1]): canvas.draw_colored_polygon(diagonal, stripe[0])
	canvas.draw_rect(Rect2(rect.position.x + rect.size.x * 0.38, rect.position.y, rect.size.x * 0.24, rect.size.y), Color("ffffff"))
	canvas.draw_rect(Rect2(rect.position.x, rect.position.y + rect.size.y * 0.32, rect.size.x, rect.size.y * 0.36), Color("ffffff"))
	canvas.draw_rect(Rect2(rect.position.x + rect.size.x * 0.435, rect.position.y, rect.size.x * 0.13, rect.size.y), Color("c8102e"))
	canvas.draw_rect(Rect2(rect.position.x, rect.position.y + rect.size.y * 0.40, rect.size.x, rect.size.y * 0.20), Color("c8102e"))
	canvas.draw_rect(rect, outline, false, 1.6, true)


## Cab inside view: rounded windshield looking out at the horizon,
## converging track/road and a small sun.
static func draw_cab_inside_icon(canvas: CanvasItem, c: Vector2, r: float, ink: Color, dark := false) -> void:
	var w := maxf(1.8, r * 0.12)
	var frame := Rect2(c - Vector2(r * 0.88, r * 0.68), Vector2(r * 1.76, r * 1.36))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("3a5b72", 0.55) if dark else Color("b6d8ee", 0.45)
	sb.border_color = ink
	sb.set_border_width_all(maxi(2, roundi(w)))
	sb.set_corner_radius_all(roundi(r * 0.30))
	canvas.draw_style_box(sb, frame)
	var hy := c.y + r * 0.04
	canvas.draw_rect(Rect2(frame.position.x + w, hy, frame.size.x - w * 2.0, frame.end.y - hy - w), Color("84b464", 0.55))
	canvas.draw_line(Vector2(frame.position.x + w, hy), Vector2(frame.end.x - w, hy), ink, w * 0.75, true)
	canvas.draw_line(c + Vector2(-r * 0.46, r * 0.62), c + Vector2(-r * 0.14, r * 0.06), ink, w, true)
	canvas.draw_line(c + Vector2(r * 0.46, r * 0.62), c + Vector2(r * 0.14, r * 0.06), ink, w, true)
	canvas.draw_circle(c + Vector2(r * 0.36, -r * 0.28), r * 0.16, Color("f0bc52"))


## Chase view: camera with a soft sight cone behind a small toy
## silhouette ahead.
static func draw_cab_chase_icon(canvas: CanvasItem, c: Vector2, r: float, ink: Color) -> void:
	var w := maxf(1.8, r * 0.12)
	var cam := c + Vector2(-r * 0.54, -r * 0.38)
	canvas.draw_colored_polygon(PackedVector2Array([
		cam + Vector2(r * 0.20, r * 0.10), c + Vector2(r * 0.20, -r * 0.10),
		c + Vector2(-r * 0.02, r * 0.44)]), Color("f0be5b", 0.32))
	var cam_box := Rect2(cam - Vector2(r * 0.34, r * 0.24), Vector2(r * 0.54, r * 0.44))
	var csb := StyleBoxFlat.new()
	csb.bg_color = ink
	csb.set_corner_radius_all(roundi(r * 0.12))
	canvas.draw_style_box(csb, cam_box)
	canvas.draw_colored_polygon(PackedVector2Array([
		cam + Vector2(r * 0.20, -r * 0.10), cam + Vector2(r * 0.36, -r * 0.22),
		cam + Vector2(r * 0.36, r * 0.22), cam + Vector2(r * 0.20, r * 0.10)]), ink)
	var toy_c := c + Vector2(r * 0.38, r * 0.28)
	var body := Rect2(toy_c - Vector2(r * 0.44, r * 0.28), Vector2(r * 0.88, r * 0.56))
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color("d86852")
	tsb.border_color = ink
	tsb.set_border_width_all(maxi(1, roundi(w * 0.85)))
	tsb.set_corner_radius_all(roundi(r * 0.18))
	canvas.draw_style_box(tsb, body)
	canvas.draw_rect(Rect2(toy_c + Vector2(-r * 0.26, -r * 0.16), Vector2(r * 0.52, r * 0.20)), Color("fff6df", 0.85))
	canvas.draw_circle(toy_c + Vector2(-r * 0.26, r * 0.34), r * 0.11, ink)
	canvas.draw_circle(toy_c + Vector2(r * 0.26, r * 0.34), r * 0.11, ink)


## Reset look: centred eye/focus dot with a curved return arrow.
static func draw_reset_look_icon(canvas: CanvasItem, c: Vector2, r: float, ink: Color, dark := false) -> void:
	var w := maxf(2.0, r * 0.14)
	canvas.draw_arc(c, r * 0.66, deg_to_rad(-40.0), deg_to_rad(235.0), 32, ink, w, true)
	var a := deg_to_rad(-40.0)
	var tip := c + Vector2(cos(a), sin(a)) * r * 0.66
	canvas.draw_colored_polygon(PackedVector2Array([
		tip + Vector2(r * 0.24, r * 0.04), tip + Vector2(-r * 0.06, -r * 0.26),
		tip + Vector2(-r * 0.18, r * 0.16)]), ink)
	canvas.draw_arc(c, r * 0.26, 0.0, TAU, 24, Color("a4c58a") if dark else Color("5f854e"), w * 0.9, true)
	canvas.draw_circle(c, r * 0.11, ink)


## Slower: storybook turtle facing right. `fade` folds the caller's
## at-the-limit dimming (the 3D buttons fade through modulate).
static func draw_turtle_icon(canvas: CanvasItem, c: Vector2, r: float, ink: Color, dark := false, fade := 1.0) -> void:
	var w := maxf(1.6, r * 0.11)
	var shell_col := _alpha(Color("7db56e") if dark else Color("639456"), fade)
	var skin_col := _alpha(Color("a8cc7e") if dark else Color("94b86a"), fade)
	var line := _alpha(Color(ink, 0.45), fade)
	canvas.draw_circle(c + Vector2(-r * 0.42, r * 0.42), r * 0.16, skin_col)
	canvas.draw_circle(c + Vector2(r * 0.20, r * 0.42), r * 0.16, skin_col)
	canvas.draw_line(c + Vector2(-r * 0.68, r * 0.28), c + Vector2(-r * 0.88, r * 0.34), skin_col, w * 1.1, true)
	canvas.draw_line(c + Vector2(r * 0.44, r * 0.22), c + Vector2(r * 0.72, r * 0.04), skin_col, r * 0.24, true)
	canvas.draw_circle(c + Vector2(r * 0.76, -r * 0.02), r * 0.22, skin_col)
	canvas.draw_circle(c + Vector2(r * 0.82, -r * 0.06), r * 0.055, _alpha(ink, fade))
	var shell := PackedVector2Array()
	for i in 17:
		var a := PI + PI * float(i) / 16.0
		shell.append(c + Vector2(-r * 0.10 + cos(a) * r * 0.62, r * 0.32 + sin(a) * r * 0.66))
	canvas.draw_colored_polygon(shell, shell_col)
	canvas.draw_polyline(shell, _alpha(ink, fade), w, true)
	canvas.draw_line(c + Vector2(-r * 0.72, r * 0.32), c + Vector2(r * 0.52, r * 0.32), _alpha(ink, fade), w * 1.05, true)
	canvas.draw_arc(c + Vector2(-r * 0.10, r * 0.06), r * 0.22, 0.0, TAU, 16, line, w * 0.75, true)
	canvas.draw_line(c + Vector2(-r * 0.32, r * 0.06), c + Vector2(-r * 0.56, r * 0.22), line, w * 0.75, true)
	canvas.draw_line(c + Vector2(r * 0.12, r * 0.06), c + Vector2(r * 0.36, r * 0.22), line, w * 0.75, true)


## Faster: plump storybook hare hopping right, bunny ears, fluffy
## tail and gentle speed wisps behind.
static func draw_hare_icon(canvas: CanvasItem, c: Vector2, r: float, ink: Color, dark := false, fade := 1.0) -> void:
	var w := maxf(1.6, r * 0.11)
	var fur := _alpha(Color("e0b27e") if dark else Color("c98b52"), fade)
	var fur_dark := _alpha(Color("c99a68") if dark else Color("a8743f"), fade)
	canvas.draw_line(c + Vector2(-r * 0.98, -r * 0.24), c + Vector2(-r * 0.56, -r * 0.24), _alpha(Color(ink, 0.45), fade), w * 0.9, true)
	canvas.draw_line(c + Vector2(-r * 0.92, 0.04), c + Vector2(-r * 0.62, 0.04), _alpha(Color(ink, 0.45), fade), w * 0.9, true)
	var ear_back := PackedVector2Array()
	for i in 15:
		var a := TAU * float(i) / 14.0
		ear_back.append(c + Vector2(r * 0.36, -r * 0.50) + Vector2(cos(a) * r * 0.12, sin(a) * r * 0.36).rotated(deg_to_rad(-28.0)))
	canvas.draw_colored_polygon(ear_back, fur_dark)
	var ear_front := PackedVector2Array()
	for i in 15:
		var a := TAU * float(i) / 14.0
		ear_front.append(c + Vector2(r * 0.18, -r * 0.48) + Vector2(cos(a) * r * 0.13, sin(a) * r * 0.38).rotated(deg_to_rad(-44.0)))
	canvas.draw_colored_polygon(ear_front, fur)
	var ear_in := PackedVector2Array()
	for i in 13:
		var a := TAU * float(i) / 12.0
		ear_in.append(c + Vector2(r * 0.18, -r * 0.48) + Vector2(cos(a) * r * 0.06, sin(a) * r * 0.22).rotated(deg_to_rad(-44.0)))
	canvas.draw_colored_polygon(ear_in, _alpha(Color("eeb0b0"), fade))
	var body := PackedVector2Array()
	for i in 24:
		var a := TAU * float(i) / 24.0
		body.append(c + Vector2(-r * 0.06, r * 0.14) + Vector2(cos(a) * r * 0.52, sin(a) * r * 0.34).rotated(deg_to_rad(-10.0)))
	canvas.draw_colored_polygon(body, fur)
	canvas.draw_circle(c + Vector2(-r * 0.30, r * 0.22), r * 0.26, fur)
	canvas.draw_line(c + Vector2(-r * 0.32, r * 0.40), c + Vector2(-r * 0.72, r * 0.56), fur_dark, r * 0.18, true)
	canvas.draw_line(c + Vector2(r * 0.28, r * 0.24), c + Vector2(r * 0.72, r * 0.46), fur, r * 0.16, true)
	canvas.draw_circle(c + Vector2(-r * 0.58, r * 0.18), r * 0.17, _alpha(Color("fff8ec"), fade))
	canvas.draw_arc(c + Vector2(-r * 0.58, r * 0.18), r * 0.17, 0.0, TAU, 18, _alpha(Color(ink, 0.45), fade), w * 0.65, true)
	var hc := c + Vector2(r * 0.48, -r * 0.10)
	canvas.draw_circle(hc, r * 0.28, fur)
	canvas.draw_circle(hc + Vector2(r * 0.26, r * 0.04), r * 0.065, _alpha(Color("d88488"), fade))
	canvas.draw_circle(hc + Vector2(r * 0.10, -r * 0.06), r * 0.065, _alpha(ink, fade))
	canvas.draw_circle(hc + Vector2(r * 0.12, -r * 0.08), r * 0.024, _alpha(Color("ffffff"), fade))
	canvas.draw_arc(hc, r * 0.28, -PI * 0.4, PI * 0.55, 16, _alpha(Color(ink, 0.6), fade), w * 0.7, true)


## Auto drive: continuous rounded oval track, top directional
## arrow and a small locomotive bead riding the bottom (sage-green
## loop with a red bead while active).
static func draw_auto_loop_icon(canvas: CanvasItem, c: Vector2, r: float, ink: Color, active := false, dark := false, fade := 1.0) -> void:
	var w := maxf(2.2, r * 0.15)
	var col := _alpha((Color("9cd984") if dark else Color("488a3c")) if active else ink, fade)
	var rx := r * 0.76
	var ry := r * 0.48
	var pts := PackedVector2Array()
	for i in 41:
		var a := TAU * float(i) / 40.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	canvas.draw_polyline(pts, col, w, true)
	var tip := c + Vector2(r * 0.20, -ry)
	canvas.draw_colored_polygon(PackedVector2Array([
		tip + Vector2(r * 0.16, 0.0), tip + Vector2(-r * 0.22, -r * 0.24),
		tip + Vector2(-r * 0.22, r * 0.24)]), col)
	var bc := c + Vector2(-r * 0.14, ry)
	var bead := Rect2(bc - Vector2(r * 0.24, r * 0.15), Vector2(r * 0.48, r * 0.30))
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = _alpha(Color("d85a44") if active else col, fade if active else 1.0)
	bsb.set_corner_radius_all(roundi(r * 0.12))
	canvas.draw_style_box(bsb, bead)


## Free Drive entry (V1'): a clean three-spoke steering wheel in the theme
## ink, with a terracotta-red horn hub on an opaque pale-cream collar so the
## contrast stays sharp in the dark theme too. While `active` the wheel sits
## on the chosen sage plate with a heavier border and a gentle -14 degree
## tilt. Thick rim and spokes keep it readable down to 35 px.
static func draw_steering_wheel_icon(canvas: CanvasItem, center: Vector2, r: float, ink: Color, active := false, dark := false) -> void:
	if active:
		var plate := StyleBoxFlat.new()
		plate.bg_color = Color("4c665a") if dark else Color("d5e5ba")
		plate.border_color = Color("a4c58a") if dark else Color("608450")
		plate.set_border_width_all(maxi(2, roundi(r * 0.16)))
		plate.set_corner_radius_all(roundi(r * 0.42))
		canvas.draw_style_box(plate, Rect2(center - Vector2.ONE * r * 1.12, Vector2.ONE * r * 2.24))
	var tilt := deg_to_rad(-14.0) if active else 0.0
	var w := maxf(2.2, r * 0.20)
	canvas.draw_arc(center, r * 0.88, 0.0, TAU, 40, ink, w, true)
	canvas.draw_arc(center, r * 0.88, 0.0, TAU, 40, Color(1, 1, 1, 0.18), maxf(1.2, w * 0.32), true)
	for spoke_deg in [0.0, 180.0, 90.0]:
		var dir := Vector2.from_angle(deg_to_rad(spoke_deg) + tilt)
		canvas.draw_line(center + dir * r * 0.30, center + dir * r * 0.82, ink, w * 0.82, true)
	canvas.draw_circle(center, r * 0.36, Color("fff6df"))
	canvas.draw_circle(center, r * 0.27, Color("d85a44"))
	canvas.draw_circle(center, r * 0.09, Color("fff6df"))


## Arrows steering mode: a bold rounded left/right chevron pair.
static func draw_steer_arrows_icon(canvas: CanvasItem, center: Vector2, r: float, ink: Color, _dark := false) -> void:
	var w := maxf(2.4, r * 0.24)
	for side in [-1.0, 1.0]:
		var tip := center + Vector2(side * r * 0.82, 0.0)
		var top := center + Vector2(side * r * 0.34, -r * 0.66)
		var bottom := center + Vector2(side * r * 0.34, r * 0.66)
		canvas.draw_polyline(PackedVector2Array([top, tip, bottom]), ink, w, true)


## Tilt steering mode: a small tablet tilted sideways with a gentle
## curved arrow underneath, hinting the rocking motion. Corners are
## rotated by hand so the caller's transform is left untouched.
static func draw_steer_tilt_icon(canvas: CanvasItem, center: Vector2, r: float, ink: Color, _dark := false) -> void:
	var w := maxf(2.0, r * 0.16)
	var tilt := deg_to_rad(-14.0)
	var corners := PackedVector2Array()
	for corner in [Vector2(-0.55, -0.72), Vector2(0.55, -0.72), Vector2(0.55, 0.72), Vector2(-0.55, 0.72)]:
		corners.append(center + Vector2(corner.x * r, corner.y * r).rotated(tilt))
	corners.append(corners[0])
	canvas.draw_polyline(corners, ink, w, true)
	var home := center + Vector2(0.0, r * 0.52).rotated(tilt)
	canvas.draw_circle(home, maxf(1.4, r * 0.07), ink)
	var arc_center := center + Vector2(0.0, r * 0.18)
	var arc := PackedVector2Array()
	for i in 13:
		var a := lerpf(PI, 0.0, float(i) / 12.0)
		arc.append(arc_center + Vector2(cos(a) * r * 0.92, sin(a) * r * 0.52))
	canvas.draw_polyline(arc, ink, w, true)
	var tip := arc[arc.size() - 1]
	canvas.draw_colored_polygon(PackedVector2Array([
		tip + Vector2(r * 0.30, -r * 0.16), tip + Vector2(-r * 0.06, -r * 0.30),
		tip + Vector2(-r * 0.02, r * 0.18)]), ink)


## `draw_now_window` scaled into an arbitrary rect (the 3D
## Environment button's live preview inside its 62 px plate).
static func draw_now_window_scaled(canvas: CanvasItem, rect: Rect2, season: String, phase: String, moon_phase: float, moon_waxing: bool, frame_color: Color) -> void:
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var base := Vector2(38.0, 34.0)
	canvas.draw_set_transform(rect.position, 0.0, Vector2(rect.size.x / base.x, rect.size.y / base.y))
	draw_now_window(canvas, Rect2(Vector2.ZERO, base), season, phase, moon_phase, moon_waxing, frame_color)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Planetarium entry medallion: deep-navy disc, golden border,
## twinkling stars, golden crescent and the angled telescope.
static func draw_planetarium_entry(canvas: CanvasItem, rect: Rect2) -> void:
	var c := rect.get_center()
	var r := minf(rect.size.x, rect.size.y) * 0.5
	var w := maxf(2.2, r * 0.09)
	canvas.draw_circle(c + Vector2(0, w), r, Color(0.03, 0.05, 0.10, 0.45))
	canvas.draw_circle(c, r, Color("162440"))
	canvas.draw_arc(c, r - 1.8, 0.0, TAU, 48, Color("f0c45e", 0.95), maxf(2.2, w), true)
	canvas.draw_arc(c, r - maxf(4.8, r * 0.16), 0.0, TAU, 48, Color("f0c45e", 0.28), maxf(1.0, w * 0.45), true)
	draw_four_star(canvas, c + Vector2(-r * 0.40, -r * 0.34), r * 0.18, r * 0.07, Color("f8dc82"))
	draw_four_star(canvas, c + Vector2(r * 0.38, -r * 0.42), r * 0.13, r * 0.05, Color("f8dc82", 0.92))
	canvas.draw_circle(c + Vector2(r * 0.06, -r * 0.54), r * 0.055, Color("fff3cc", 0.85))
	var mc := c + Vector2(r * 0.36, -r * 0.10)
	canvas.draw_circle(mc, r * 0.15, Color("f6d475"))
	canvas.draw_circle(mc + Vector2(-r * 0.07, -r * 0.04), r * 0.13, Color("162440"))
	draw_telescope_icon(canvas, c + Vector2(0.0, r * 0.14), r * 0.50, NIGHT_INK, true)


## Day twin of draw_planetarium_entry: same navy plate and gold
## rings, but a golden Sun with short rays in the middle - the
## planetarium entry by day (balloon branch).
static func draw_planetarium_entry_day(canvas: CanvasItem, rect: Rect2) -> void:
	var c := rect.get_center()
	var r := minf(rect.size.x, rect.size.y) * 0.5
	var w := maxf(2.2, r * 0.09)
	canvas.draw_circle(c + Vector2(0, w), r, Color(0.03, 0.05, 0.10, 0.45))
	canvas.draw_circle(c, r, Color("162440"))
	canvas.draw_arc(c, r - 1.8, 0.0, TAU, 48, Color("f0c45e", 0.95), maxf(2.2, w), true)
	canvas.draw_arc(c, r - maxf(4.8, r * 0.16), 0.0, TAU, 48, Color("f0c45e", 0.28), maxf(1.0, w * 0.45), true)
	var sun_r := r * 0.30
	var ray_col := Color("f5a83d")
	for i in 8:
		var a := TAU * float(i) / 8.0
		var dirv := Vector2(cos(a), sin(a))
		canvas.draw_line(c + dirv * sun_r * 1.3, c + dirv * sun_r * 1.9, ray_col, maxf(2.0, r * 0.07), true)
	canvas.draw_circle(c, sun_r, Color("f5cf6b"))
	canvas.draw_arc(c, sun_r, 0.0, TAU, 40, Color("f5a83d"), maxf(1.5, r * 0.05), true)


## 3-state Constellations button: 0 = dimmed Big Dipper,
## 1 = bright Big Dipper lines, 2 = Big Dipper over a warm
## luminous storybook bear silhouette with a glowing outline.
static func draw_constellations_3state_icon(canvas: CanvasItem, c: Vector2, r: float, state: int) -> void:
	var alpha := 0.36 if state == 0 else 1.0
	var w := maxf(1.5, r * 0.095)
	if state >= 2:
		var bear := PackedVector2Array([
			c + Vector2(-r * 0.80, r * 0.08), c + Vector2(-r * 0.62, -r * 0.26),
			c + Vector2(-r * 0.18, -r * 0.46), c + Vector2(r * 0.20, -r * 0.36),
			c + Vector2(r * 0.34, -r * 0.56), c + Vector2(r * 0.50, -r * 0.44),
			c + Vector2(r * 0.84, -r * 0.28), c + Vector2(r * 0.82, -r * 0.08),
			c + Vector2(r * 0.52, 0.02), c + Vector2(r * 0.50, r * 0.48),
			c + Vector2(r * 0.26, r * 0.48), c + Vector2(r * 0.20, r * 0.22),
			c + Vector2(-r * 0.28, r * 0.24), c + Vector2(-r * 0.34, r * 0.50),
			c + Vector2(-r * 0.60, r * 0.50), c + Vector2(-r * 0.68, r * 0.16)])
		canvas.draw_colored_polygon(bear, Color("f0be5b", 0.36))
		var bear_closed := PackedVector2Array(bear)
		bear_closed.append(bear[0])
		canvas.draw_polyline(bear_closed, Color("ffe18c", 0.88), maxf(1.2, w * 0.82), true)
	var stars := [
		c + Vector2(-r * 0.78, -r * 0.30), c + Vector2(-r * 0.44, -r * 0.24),
		c + Vector2(-r * 0.14, -r * 0.06), c + Vector2(r * 0.14, r * 0.06),
		c + Vector2(r * 0.24, r * 0.40), c + Vector2(r * 0.64, r * 0.34),
		c + Vector2(r * 0.62, -r * 0.04)]
	var line_col := Color(NIGHT_INK, 0.35 if state == 0 else (0.95 if state == 1 else 0.92))
	for i in stars.size() - 1:
		canvas.draw_line(stars[i], stars[i + 1], line_col, w, true)
	canvas.draw_line(stars[6], stars[3], line_col, w, true)
	var star_col := Color(NIGHT_GOLD if state >= 1 else NIGHT_INK, alpha)
	for pt in stars:
		canvas.draw_circle(pt, r * (0.105 if state >= 1 else 0.085), star_col)


static var _markers_pill_style: StyleBoxFlat = null


## 3-state Markers button: 0 = dimmed target ring, 1 = bright
## golden ring + star, 2 = shifted ring over a crisp golden
## `Abc` pill (names on).
static func draw_markers_3state_icon(canvas: CanvasItem, c: Vector2, r: float, state: int) -> void:
	var w := maxf(1.6, r * 0.11)
	var mc := c + Vector2(0, -r * 0.22 if state >= 2 else 0.0)
	var ring_r := r * (0.50 if state >= 2 else 0.60)
	var ring_col := Color(NIGHT_GOLD if state >= 1 else NIGHT_INK, 0.36 if state == 0 else 0.95)
	canvas.draw_arc(mc, ring_r, 0.0, TAU, 36, ring_col, w * 1.05, true)
	for k in 4:
		var a := TAU * float(k) / 4.0
		var d := Vector2(cos(a), sin(a))
		canvas.draw_line(mc + d * (ring_r + r * 0.06), mc + d * (ring_r + r * 0.22), Color(ring_col, ring_col.a * 0.8), w * 0.85, true)
	draw_four_star(canvas, mc, ring_r * 0.54, ring_r * 0.20, Color(NIGHT_INK, 0.36 if state == 0 else 0.98))
	if state >= 2:
		var pill := Rect2(c.x - r * 0.68, c.y + r * 0.32, r * 1.36, r * 0.50)
		# Cached stylebox: this icon redraws every Planetarium frame.
		if _markers_pill_style == null:
			_markers_pill_style = StyleBoxFlat.new()
			_markers_pill_style.bg_color = Color(NIGHT_GOLD, 0.92)
		_markers_pill_style.set_corner_radius_all(roundi(pill.size.y * 0.45))
		canvas.draw_style_box(_markers_pill_style, pill)
		var font := ThemeDB.fallback_font
		var fsize := maxi(9, roundi(r * 0.42))
		canvas.draw_string(font, Vector2(pill.position.x, pill.get_center().y + font.get_ascent(fsize) * 0.36),
			"Abc", HORIZONTAL_ALIGNMENT_CENTER, pill.size.x, fsize, Color("162234"))


## Atlas button: open storybook with a glowing ringed planet and
## stars rising above the pages.
static func draw_atlas_book_icon(canvas: CanvasItem, c: Vector2, r: float, active := false) -> void:
	var w := maxf(1.5, r * 0.10)
	var page_col := Color("f5ecd2") if active else Color("e6dec4", 0.92)
	var cover_col := Color("d99b43") if active else Color("8aa8c4")
	var by := c.y + r * 0.14
	canvas.draw_colored_polygon(PackedVector2Array([
		Vector2(c.x - r * 0.84, by + r * 0.44), Vector2(c.x, by + r * 0.56),
		Vector2(c.x + r * 0.84, by + r * 0.44), Vector2(c.x + r * 0.80, by - r * 0.14),
		Vector2(c.x - r * 0.80, by - r * 0.14)]), cover_col)
	canvas.draw_colored_polygon(PackedVector2Array([
		Vector2(c.x, by + r * 0.46), Vector2(c.x - r * 0.76, by + r * 0.34),
		Vector2(c.x - r * 0.70, by - r * 0.24), Vector2(c.x, by - r * 0.10)]), page_col)
	canvas.draw_colored_polygon(PackedVector2Array([
		Vector2(c.x, by + r * 0.46), Vector2(c.x + r * 0.76, by + r * 0.34),
		Vector2(c.x + r * 0.70, by - r * 0.24), Vector2(c.x, by - r * 0.10)]), page_col.darkened(0.06))
	canvas.draw_line(Vector2(c.x, by - r * 0.10), Vector2(c.x, by + r * 0.46), Color("6b5c42"), w * 0.85, true)
	var pc := c + Vector2(0, -r * 0.38)
	var pr := r * 0.24
	var tilt := deg_to_rad(-18.0)
	var back_ring := PackedVector2Array()
	var front_ring := PackedVector2Array()
	for i in 15:
		var t1 := PI + PI * float(i) / 14.0
		var t2 := PI * float(i) / 14.0
		back_ring.append(pc + Vector2(cos(t1) * pr * 2.0, sin(t1) * pr * 0.58).rotated(tilt))
		front_ring.append(pc + Vector2(cos(t2) * pr * 2.0, sin(t2) * pr * 0.58).rotated(tilt))
	canvas.draw_polyline(back_ring, NIGHT_GOLD, w * 0.9, true)
	canvas.draw_circle(pc, pr, Color("e6a955"))
	canvas.draw_polyline(front_ring, NIGHT_GOLD, w * 0.9, true)
	draw_four_star(canvas, c + Vector2(-r * 0.54, -r * 0.54), r * 0.14, r * 0.05, Color("f8dc82"))
	canvas.draw_circle(c + Vector2(r * 0.56, -r * 0.52), r * 0.06, Color("9ec5e6"))


## Refined angled refractor telescope on a tripod, lens rim accent.
static func draw_telescope_icon(canvas: CanvasItem, c: Vector2, r: float, ink: Color, brass := true) -> void:
	var w := maxf(1.6, r * 0.11)
	var tube_col := Color("f0e2c0") if brass else ink
	var accent := Color("88c5e0") if brass else ink
	var pivot := c + Vector2(-r * 0.06, r * 0.04)
	canvas.draw_line(pivot, c + Vector2(-r * 0.42, r * 0.78), Color(ink, 0.85), w, true)
	canvas.draw_line(pivot, c + Vector2(r * 0.34, r * 0.78), Color(ink, 0.85), w, true)
	canvas.draw_line(pivot, c + Vector2(-r * 0.04, r * 0.68), Color(ink, 0.55), w * 0.8, true)
	canvas.draw_colored_polygon(PackedVector2Array([
		c + Vector2(-r * 0.66, r * 0.08), c + Vector2(r * 0.46, -r * 0.62),
		c + Vector2(r * 0.68, -r * 0.24), c + Vector2(-r * 0.52, r * 0.28)]), tube_col)
	canvas.draw_line(c + Vector2(-r * 0.60, r * 0.18), c + Vector2(-r * 0.82, r * 0.32), ink, w * 1.15, true)
	canvas.draw_line(c + Vector2(r * 0.46, -r * 0.62), c + Vector2(r * 0.68, -r * 0.24), accent, w * 1.35, true)
	canvas.draw_circle(pivot, r * 0.11, Color("e8a33d") if brass else ink)


## Good Time (Atlas idle): clock dial with a glowing 4-point
## golden star badge at the top-right rim.
static func draw_good_time_icon(canvas: CanvasItem, c: Vector2, r: float, ink: Color) -> void:
	var w := maxf(1.6, r * 0.11)
	var cc := c + Vector2(-r * 0.10, r * 0.10)
	var cr := r * 0.66
	canvas.draw_arc(cc, cr, 0.0, TAU, 32, ink, w, true)
	canvas.draw_line(cc, cc + Vector2(0, -cr * 0.56), ink, w, true)
	canvas.draw_line(cc, cc + Vector2(cr * 0.44, cr * 0.20), ink, w, true)
	canvas.draw_circle(cc, w * 0.65, ink)
	var sc := c + Vector2(r * 0.54, -r * 0.48)
	canvas.draw_circle(sc, r * 0.28, NIGHT_PLATE)
	draw_four_star(canvas, sc, r * 0.30, r * 0.11, NIGHT_GOLD)


## Unified crisp left arrow (Planetarium and Telescope back).
static func draw_back_arrow_icon(canvas: CanvasItem, c: Vector2, r: float, ink: Color) -> void:
	var w := maxf(2.4, r * 0.22)
	canvas.draw_polyline(PackedVector2Array([
		c + Vector2(r * 0.18, -r * 0.68), c + Vector2(-r * 0.62, 0.0),
		c + Vector2(r * 0.18, r * 0.68)]), ink, w, true)
	canvas.draw_line(c + Vector2(-r * 0.56, 0.0), c + Vector2(r * 0.74, 0.0), ink, w, true)


## Crosshair (Atlas "find" action).
static func draw_crosshair_icon(canvas: CanvasItem, c: Vector2, r: float, ink: Color) -> void:
	var w := maxf(1.6, r * 0.12)
	canvas.draw_arc(c, r * 0.72, 0.0, TAU, 28, ink, w, true)
	canvas.draw_line(c + Vector2(-r * 1.12, 0), c + Vector2(r * 1.12, 0), ink, w * 0.9, true)
	canvas.draw_line(c + Vector2(0, -r * 1.12), c + Vector2(0, r * 1.12), ink, w * 0.9, true)


## Discoverable menu miniature for the roadside warehouse: warm shed, pitched
## roof, raised loading ramp and two wooden crates.
static func draw_warehouse_icon(canvas: CanvasItem) -> void:
	var draw_box := func(rect: Rect2, color: Color, radius: int) -> void:
		var style := StyleBoxFlat.new()
		style.bg_color = color
		style.set_corner_radius_all(radius)
		canvas.draw_style_box(style, rect)
	draw_box.call(Rect2(-60, -40, 120, 84), Color("cfc5ab"), 10)
	draw_box.call(Rect2(-48, -16, 96, 48), Color("e2d3b5"), 5)
	draw_box.call(Rect2(-54, -42, 108, 32), Color("a95b45"), 6)
	canvas.draw_line(Vector2(-50, -26), Vector2(50, -26), Color("7d5939"), 4.0, true)
	draw_box.call(Rect2(-18, -4, 36, 26), Color("9b6f47"), 3)
	canvas.draw_line(Vector2(0, -4), Vector2(0, 22), Color("6b492c"), 3.0, true)
	draw_box.call(Rect2(-56, 18, 112, 24), Color("7d5939"), 4)
	draw_box.call(Rect2(-54, 14, 108, 18), Color("c89d6b"), 3)
	for x in [-32, 10]:
		draw_box.call(Rect2(x, -2, 24, 22), Color("f2ce86"), 3)
		canvas.draw_line(Vector2(x + 3, 1), Vector2(x + 21, 19), Color("af773e"), 2.5, true)
		canvas.draw_line(Vector2(x + 21, 1), Vector2(x + 3, 19), Color("af773e"), 2.5, true)
