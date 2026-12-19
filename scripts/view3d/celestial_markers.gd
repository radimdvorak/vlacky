extends RefCounted
## Pure marker geometry, collision-free label layout with hysteresis,
## symbol overlap handling, tap hit-testing and drawing for the Celestial
## Atlas overlay (work/celestial-atlas.md §4.3).

const CelestialCatalog := preload("res://scripts/astronomy/celestial_catalog.gd")
const CelestialResolver := preload("res://scripts/astronomy/celestial_resolver.gd")

const COLOR_GOLD := Color("f0c45e")
const COLOR_SILVER := Color("dce5ef")
const COLOR_DASHED := Color("9ed0ff")
const COLOR_NORTH := Color("f5e9c6")
const COLOR_SUN := Color("ffb84d")
const LABEL_INK := Color("f2e8ce")
const LABEL_SHADOW := Color(0.05, 0.08, 0.10, 0.88)

const MIN_RING_PX := 20.0
const MIN_HIT_PX := 22.0
const MAX_RING_PX := 112.0
const LABEL_PAD_PX := 6.0
const LABEL_GAP_PX := 6.0
const OVERLAP_STEP_PX := 7.0

## Fixed candidate side order for hysteresis: right, left, below, above,
## then diagonals.
const CANDIDATE_SIDES := [0, 1, 2, 3, 4, 5, 6, 7]


static func marker_color(marker_kind: String) -> Color:
	match marker_kind:
		"gold":
			return COLOR_GOLD
		"silver":
			return COLOR_SILVER
		"dashed":
			return COLOR_DASHED
		"north":
			return COLOR_NORTH
		"sun":
			return COLOR_SUN
		_:
			return LABEL_INK


static func ring_radius_for(projected_radius_px: float, scale: float) -> float:
	var margin := 6.0 * scale
	return clampf(projected_radius_px + margin, MIN_RING_PX * scale, MAX_RING_PX * scale)


## Returns true if an entry should get a sky marker at all.
## When markers are "off" and the atlas shelf is open, only the selected
## target gets a bare ring (no others, no label) so the child sees which
## dot matches the tapped shelf tile.
static func should_show_marker(state: Dictionary, marker_mode: String, target_id: String, atlas_open := false) -> bool:
	if state.is_empty():
		return false
	var id := str(state.get("id", ""))
	var status := str(state.get("status", ""))
	if status == CelestialResolver.STATUS_BELOW or status == CelestialResolver.STATUS_HOME:
		return false
	var is_target := not target_id.is_empty() and id == target_id
	if marker_mode == "off":
		return atlas_open and is_target
	if status == CelestialResolver.STATUS_VISIBLE:
		return true
	return is_target and (status == CelestialResolver.STATUS_FAINT or status == CelestialResolver.STATUS_TELESCOPE_ONLY)


## Adjusts overlapping marker radii deterministically (nested rings) so
## two objects near conjunction both stay legible without jitter.
static func resolve_symbol_radii(items: Array, scale: float) -> Array:
	var out: Array = []
	for raw in items:
		var item: Dictionary = (raw as Dictionary).duplicate()
		out.append(item)
	var step := OVERLAP_STEP_PX * scale
	for i in out.size():
		var ci: Vector2 = out[i]["center"]
		var ri := float(out[i]["radius"])
		for j in i:
			var cj: Vector2 = out[j]["center"]
			var rj := float(out[j]["radius"])
			if ci.distance_to(cj) < (ri + rj) * 0.55 and absf(ri - rj) < step * 0.85:
				ri = rj + step
				out[i]["radius"] = ri
	return out


## Pure static collision-free label layout with side hysteresis.
## `items`: [{id, center: Vector2, radius: float, text_size: Vector2}]
## `hud_rects`: Array[Rect2] to avoid (buttons, compass, atlas card).
## `prev_sides`: Dictionary {id -> side_int} from the previous frame.
## Returns Dictionary {id -> {side: int, rect: Rect2, pos: Vector2}}.
static func layout_labels(items: Array, screen_rect: Rect2, hud_rects: Array,
		prev_sides: Dictionary, scale: float) -> Dictionary:
	var result := {}
	var placed: Array[Rect2] = []
	var gap := LABEL_GAP_PX * scale
	var pad := LABEL_PAD_PX * scale
	var safe := screen_rect.grow(-4.0 * scale)

	for raw in items:
		var item: Dictionary = raw
		var id := str(item["id"])
		var center: Vector2 = item["center"]
		var radius := float(item["radius"])
		var text_size: Vector2 = item["text_size"]
		var box_size := text_size + Vector2(pad * 2.0, pad * 0.8)

		var order: Array[int] = []
		if prev_sides.has(id):
			var prev := int(prev_sides[id])
			if prev in CANDIDATE_SIDES:
				order.append(prev)
		for s in CANDIDATE_SIDES:
			if s not in order:
				order.append(s)

		var chosen_side := order[0]
		var chosen_rect := _candidate_rect(center, radius, box_size, chosen_side, gap)
		var best_penalty := INF

		for side in order:
			var cand := _candidate_rect(center, radius, box_size, side, gap)
			var penalty := _rect_penalty(cand, safe, hud_rects, placed, items, id)
			if penalty <= 0.0:
				chosen_side = side
				chosen_rect = cand
				best_penalty = 0.0
				break
			if penalty < best_penalty:
				best_penalty = penalty
				chosen_side = side
				chosen_rect = cand

		chosen_rect = _clamp_to_rect(chosen_rect, safe)
		placed.append(chosen_rect)
		result[id] = {
			"side": chosen_side,
			"rect": chosen_rect,
			"pos": chosen_rect.position + Vector2(pad, pad * 0.4),
		}
	return result


static func _candidate_rect(center: Vector2, radius: float, size: Vector2, side: int, gap: float) -> Rect2:
	var r := radius + gap
	var pos := Vector2.ZERO
	match side:
		0: # right
			pos = Vector2(center.x + r, center.y - size.y * 0.5)
		1: # left
			pos = Vector2(center.x - r - size.x, center.y - size.y * 0.5)
		2: # below
			pos = Vector2(center.x - size.x * 0.5, center.y + r)
		3: # above
			pos = Vector2(center.x - size.x * 0.5, center.y - r - size.y)
		4: # right-up
			pos = Vector2(center.x + r * 0.72, center.y - r * 0.72 - size.y)
		5: # right-down
			pos = Vector2(center.x + r * 0.72, center.y + r * 0.72)
		6: # left-up
			pos = Vector2(center.x - r * 0.72 - size.x, center.y - r * 0.72 - size.y)
		_: # left-down
			pos = Vector2(center.x - r * 0.72 - size.x, center.y + r * 0.72)
	return Rect2(pos, size)


static func _rect_penalty(cand: Rect2, safe: Rect2, hud_rects: Array,
		placed: Array[Rect2], all_items: Array, own_id: String) -> float:
	var penalty := 0.0
	if not safe.encloses(cand):
		var inside := cand.intersection(safe)
		penalty += (cand.get_area() - inside.get_area()) * 4.0 + 1000.0
	for h in hud_rects:
		var hr: Rect2 = h
		if hr.size.x > 0.0 and hr.size.y > 0.0 and cand.intersects(hr):
			penalty += cand.intersection(hr).get_area() * 3.0 + 500.0
	for p in placed:
		if cand.intersects(p):
			penalty += cand.intersection(p).get_area() * 2.5 + 300.0
	for raw in all_items:
		var other: Dictionary = raw
		if str(other["id"]) == own_id:
			continue
		var oc: Vector2 = other["center"]
		var orad := float(other["radius"])
		var orect := Rect2(oc - Vector2(orad, orad), Vector2(orad * 2.0, orad * 2.0))
		if cand.intersects(orect):
			penalty += cand.intersection(orect).get_area() + 80.0
	return penalty


static func _clamp_to_rect(r: Rect2, bounds: Rect2) -> Rect2:
	var x := clampf(r.position.x, bounds.position.x, maxf(bounds.position.x, bounds.end.x - r.size.x))
	var y := clampf(r.position.y, bounds.position.y, maxf(bounds.position.y, bounds.end.y - r.size.y))
	return Rect2(Vector2(x, y), r.size)


## Tap hit-test against drawn markers: radius max(ring, 22 logical px), nearest wins.
static func hit_test(point: Vector2, drawn_items: Array, scale: float) -> String:
	var best_id := ""
	var best_dist := INF
	var min_r := MIN_HIT_PX * scale
	for raw in drawn_items:
		var item: Dictionary = raw
		var center: Vector2 = item["center"]
		var hit_r := maxf(float(item["radius"]), min_r)
		var d := point.distance_to(center)
		if d <= hit_r and d < best_dist:
			best_dist = d
			best_id = str(item["id"])
	return best_id


## Draws markers and (when mode == "names") collision-free Czech labels.
static func draw_markers(canvas: Control, items: Array, label_layout: Dictionary,
		scale: float, fade: float, target_id: String, settle_t: float,
		show_names: bool) -> void:
	if fade <= 0.01 or items.is_empty():
		return
	var font := canvas.get_theme_default_font()
	var font_size := maxi(10, roundi(14.0 * scale))
	var base_w := maxf(1.5, 2.6 * scale)
	var thin_w := maxf(1.2, 1.7 * scale)

	for raw in items:
		var item: Dictionary = raw
		var id := str(item["id"])
		var center: Vector2 = item["center"]
		var radius := float(item["radius"])
		var kind := str(item["marker"])
		var status := str(item["status"])
		var is_target := id == target_id
		var is_visible := status == CelestialResolver.STATUS_VISIBLE
		var col := marker_color(kind)
		var alpha := (0.95 if is_visible else 0.72) * fade
		var w := base_w if is_visible else thin_w
		if is_target:
			var s := clampf(settle_t, 0.0, 1.0)
			var ease := 1.0 - s * s * (3.0 - 2.0 * s)
			radius *= 1.0 + 0.18 * ease
			w = maxf(w, base_w * 1.15) if is_visible else thin_w * 1.15
		var draw_col := Color(col, alpha)

		match kind:
			"dashed":
				_draw_dashed_circle(canvas, center, radius, 12, draw_col, w)
			"sun":
				canvas.draw_arc(center, radius, 0.0, TAU, 48, draw_col, w, true)
				for k in 8:
					var a := TAU * float(k) / 8.0
					var dir := Vector2(cos(a), sin(a))
					canvas.draw_line(center + dir * (radius + 2.0 * scale),
						center + dir * (radius + 8.0 * scale), draw_col, w * 0.8, true)
			"north":
				canvas.draw_arc(center, radius, 0.0, TAU, 40, Color(col, alpha * 0.65), thin_w, true)
				_draw_compass_star(canvas, center, radius * 0.62, radius * 0.18, draw_col)
			_:
				canvas.draw_arc(center, radius, 0.0, TAU, 48, draw_col, w, true)

		if show_names and label_layout.has(id):
			var info: Dictionary = label_layout[id]
			var rect: Rect2 = info["rect"]
			var text := str(item["name"])
			if not text.is_empty():
				var sb := StyleBoxFlat.new()
				sb.bg_color = Color(0.06, 0.10, 0.14, 0.62 * fade)
				sb.set_corner_radius_all(roundi(6.0 * scale))
				canvas.draw_style_box(sb, rect)
				var pos := Vector2(rect.position.x, rect.get_center().y + font.get_ascent(font_size) * 0.36)
				var tc := Color(LABEL_INK, 0.96 * fade)
				var sc := Color(LABEL_SHADOW, 0.85 * fade)
				canvas.draw_string(font, pos + Vector2(1.0, 1.0), text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, sc)
				canvas.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, tc)


static func _draw_dashed_circle(canvas: Control, center: Vector2, radius: float,
		dashes: int, color: Color, width: float) -> void:
	var step := TAU / float(dashes)
	var arc := step * 0.56
	for i in dashes:
		var a0 := float(i) * step
		canvas.draw_arc(center, radius, a0, a0 + arc, 6, color, width, true)


static func _draw_compass_star(canvas: Control, center: Vector2, outer: float,
		inner: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 8:
		var a := -PI * 0.5 + TAU * float(i) / 8.0
		var r := outer if i % 2 == 0 else inner
		pts.append(center + Vector2(cos(a), sin(a)) * r)
	canvas.draw_colored_polygon(pts, color)
