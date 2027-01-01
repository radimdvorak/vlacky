extends Control
## Celestial Atlas bottom shelf (work/celestial-atlas.md §4.1 A).
## Mouse-ignore Control with manual single-pointer routing from ViewMode,
## matching SkyDateBar's palette (light & dark), input hygiene and Back flow.

const CelestialCatalog := preload("res://scripts/astronomy/celestial_catalog.gd")
const CelestialResolver := preload("res://scripts/astronomy/celestial_resolver.gd")
const ObservationFinder := preload("res://scripts/astronomy/observation_finder.gd")
const SkyMath := preload("res://scripts/astronomy/sky_math.gd")
const SkyTime := preload("res://scripts/astronomy/sky_time.gd")
const SunMoon := preload("res://scripts/astronomy/sun_moon.gd")
const DayLight := preload("res://scripts/astronomy/day_light.gd")
const Icons := preload("res://scripts/ui/icons.gd")

signal opened_changed(value: bool)
signal object_tapped(id: String)
signal find_requested(id: String)
signal telescope_requested(id: String)
signal good_time_requested(id: String)
signal good_time_accepted(id: String, jd_utc: float)
signal eclipse_requested(jd_utc: float)

const MIN_TILE_PX := 48.0
const TILE_NAVY := Color("1b2f4d")
const ACCENT_GOLD := Color("e8a33d")
const BADGE_VISIBLE := Color("6ec27c")
const BADGE_FAINT := Color("e0b354")
const BADGE_CLOUD := Color("9bb4cf")
const BADGE_BELOW := Color("8092a3")
const BADGE_TELESCOPE := Color("8092a3")
const BADGE_HOME := Color("7ab8a8")
const WARN_INK_LIGHT := Color("9e4228")
const WARN_INK_DARK := Color("f0a084")

var opened := false
var dark := false

var _vm: Node
var _guide
var _explorer
var _size := Vector2(1280, 720)
var _scale := 1.0
var _left_limit := 0.0
var _right_limit := 1280.0
var _card_rect := Rect2()
var _strip_rect := Rect2()
var _row_rect := Rect2()
var _tile_rects: Dictionary = {}
var _two_rows := false
var _find_rect := Rect2()
var _telescope_rect := Rect2()
var _good_time_rect := Rect2()
var _eclipse_rect := Rect2()
## Warning own-row height inside the strip (0 when the selected
## entry has no warning): the warning gets a full-width row under
## the title/fact part instead of squeezing into the text column
## the action buttons crowd out (review P2-1).
var _warn_row_h := 0.0
var _warning_rect := Rect2()
## Eclipse best-instant cache (computed once per place, purely).
var _eclipse_cache_key := ""
var _eclipse_cache: Dictionary = {}
var _pointer := -2
var _press_target := ""
## Good-time press snapshot: what the button showed when the finger
## went down ("request" = clock button, "accept" = a specific found
## result, "inert" = searching/nothing found). A release may only
## act on the state the press started in, never on a result that
## appeared (or changed) while the finger was held.
var _press_good_time_mode := ""
var _press_good_time_id := ""
var _press_good_time_jd := NAN
## A shelf press that began while a sky finger was already down is
## inert: it activates nothing on release (split multi-touch rule).
var _press_inert := false
var _anim_time := 0.0
var _last_sig := ""


func _init(owner_vm: Node, explorer = null, guide = null) -> void:
	_vm = owner_vm
	_explorer = explorer
	_guide = guide


func _ready() -> void:
	# Out-of-scope panel (localization step 2): stays Czech in English mode.
	auto_translate_mode = Control.AUTO_TRANSLATE_MODE_DISABLED
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	hide()


func bind(explorer, guide) -> void:
	_explorer = explorer
	_guide = guide


func snapshot() -> Dictionary:
	return {
		"opened": opened,
		"pointer": _pointer,
		"press_target": _press_target,
		"press_good_time_mode": _press_good_time_mode,
		"press_good_time_id": _press_good_time_id,
		"press_good_time_jd": _press_good_time_jd,
		"press_inert": _press_inert,
		"two_rows": _two_rows,
		"card_rect": _card_rect,
		"tile_rects": _tile_rects.duplicate(),
		"find_rect": _find_rect,
		"telescope_rect": _telescope_rect,
		"good_time_rect": _good_time_rect,
		"eclipse_rect": _eclipse_rect,
	}


func card_rect() -> Rect2:
	return _card_rect if opened else Rect2()


func tile_rects() -> Dictionary:
	return _tile_rects.duplicate()


func find_rect() -> Rect2:
	return _find_rect


func telescope_rect() -> Rect2:
	return _telescope_rect


func good_time_rect() -> Rect2:
	return _good_time_rect


func eclipse_rect() -> Rect2:
	return _eclipse_rect


func hit_test(point: Vector2) -> bool:
	return opened and _card_rect.has_point(point)


func open() -> void:
	if opened:
		return
	opened = true
	visible = true
	if _guide != null:
		_guide.ensure_pictures()
	_sync_layout()
	opened_changed.emit(true)
	queue_redraw()


func close() -> void:
	cancel_pointer()
	if not opened:
		return
	opened = false
	visible = false
	opened_changed.emit(false)
	queue_redraw()


func cancel_pointer() -> void:
	_pointer = -2
	_press_target = ""
	_press_good_time_mode = ""
	_press_good_time_id = ""
	_press_good_time_jd = NAN
	_press_inert = false


## True while a finger is physically held on the shelf (the sky
## explorer asks before counting a sky touch as a tap).
func pointer_held() -> bool:
	return _pointer != -2


## The held shelf pointer index (-2 when none): split-touch
## coordination must only block *other* fingers.
func held_pointer() -> int:
	return _pointer


## Drops the shelf record of `pointer` when a fresh press of the
## same index arrives on the sky, proving the earlier shelf press
## ended without its release reaching us.
func drop_stale_pointer(pointer: int) -> void:
	if _pointer == pointer:
		cancel_pointer()


## Pure static layout computation so tests can verify all screen sizes
## without needing a live window.
static func compute_layout(viewport_size: Vector2, ui_scale: float,
		left_limit: float, right_limit: float, has_selection: bool) -> Dictionary:
	var s := maxf(0.5, ui_scale)
	var pad := 10.0 * s
	var gap := 4.0 * s
	var group_gap := 10.0 * s
	var margin_bottom := 12.0 * s
	var avail_w := maxf(240.0 * s, right_limit - left_limit)
	# The card must also fit the viewport width itself.
	avail_w = minf(avail_w, maxf(viewport_size.x - 16.0 * s, 240.0 * s))
	var inner_w := avail_w - pad * 2.0

	var all_ids := CelestialCatalog.ids()
	var n_one := all_ids.size() # 12
	var tile_rects := {}

	var strip_h := 0.0
	if has_selection:
		# Compact object strip: keeps the whole shelf <= ~30 % of 2000x1200,
		# with room for a ~26 px title, ~17 px sentence and unclipped warning.
		strip_h = clampf(viewport_size.y * 0.14, 90.0 * s, 118.0 * s)
		if avail_w < 420.0 * s:
			# Narrow phones: the fact gets its own full-width row
			# under picture/title/actions instead of squeezing
			# into the text column the buttons crowd out.
			strip_h += 26.0 * s

	# Row plan, in catalog order (Sun first): one row if the tiles fit
	# at the minimum touch size, else the Sun+planets row of nine over
	# the rest, else balanced rows of fewer tiles — tiles only ever
	# shrink below the minimum when the card height forces it below.
	var max_tile := clampf(viewport_size.y * 0.095, 50.0 * s, 72.0 * s)
	var min_tile := MIN_TILE_PX * s
	var rows: Array = []
	var tile_size := 0.0
	var one_row_tile := floorf((inner_w - gap * float(n_one - 2) - group_gap) / float(n_one))
	if one_row_tile >= min_tile:
		tile_size = minf(one_row_tile, max_tile)
		rows = [all_ids]
	else:
		var t9 := floorf((inner_w - gap * 8.0) / 9.0)
		if t9 >= min_tile:
			tile_size = minf(t9, max_tile)
			rows = [all_ids.slice(0, 9), all_ids.slice(9, n_one)]
		else:
			var cols := clampi(int(floorf((inner_w + gap) / (min_tile + gap))), 3, 8)
			tile_size = minf(max_tile, floorf((inner_w - gap * float(cols - 1)) / float(cols)))
			var idx := 0
			while idx < n_one:
				rows.append(all_ids.slice(idx, mini(idx + cols, n_one)))
				idx += cols
	var row_h := float(rows.size()) * tile_size + gap * float(rows.size() - 1)
	# Height fit: shrink the tiles (same rows) so the whole card
	# stays inside the viewport height.
	var fixed_h := pad * 2.0 + ((strip_h + 8.0 * s) if has_selection else 0.0)
	var max_card_h := viewport_size.y - margin_bottom - 8.0 * s
	if fixed_h + row_h > max_card_h and not rows.is_empty():
		var avail_row_h := max_card_h - fixed_h
		var t_h := floorf((avail_row_h - gap * float(rows.size() - 1)) / float(rows.size()))
		if t_h < tile_size:
			tile_size = maxf(t_h, 1.0)
			row_h = float(rows.size()) * tile_size + gap * float(rows.size() - 1)

	var card_w := pad * 2.0
	if rows.size() == 1:
		card_w += float(n_one) * tile_size + float(n_one - 2) * gap + group_gap
	else:
		var widest := 0
		for r in rows:
			widest = maxi(widest, (r as Array).size())
		card_w += float(widest) * tile_size + float(widest - 1) * gap

	var card_h := fixed_h + row_h
	var x := (left_limit + right_limit - card_w) * 0.5
	x = clampf(x, left_limit, maxf(left_limit, right_limit - card_w))
	var y := maxf(8.0 * s, viewport_size.y - card_h - margin_bottom)
	var card := Rect2(x, y, card_w, card_h)
	var strip := Rect2(x + pad, y + pad, card_w - pad * 2.0, strip_h) if has_selection else Rect2()
	var row_y := (strip.end.y + 8.0 * s) if has_selection else (y + pad)
	var row := Rect2(x + pad, row_y, card_w - pad * 2.0, row_h)

	for r_i in rows.size():
		var row_ids: Array = rows[r_i]
		var one_row_grouped := rows.size() == 1
		var row_w := float(row_ids.size()) * tile_size + float(row_ids.size() - 1) * gap
		if one_row_grouped:
			# The group gap replaces one ordinary gap (n-2 of them left).
			row_w += group_gap - gap
		var tx := row.position.x + (row.size.x - row_w) * 0.5
		var ty := row_y + float(r_i) * (tile_size + gap)
		for c_i in row_ids.size():
			var oid: String = row_ids[c_i]
			tile_rects[oid] = Rect2(tx, ty, tile_size, tile_size)
			tx += tile_size + (group_gap if one_row_grouped and c_i == 8 else gap)

	return {
		"card_rect": card,
		"strip_rect": strip,
		"row_rect": row,
		"tile_rects": tile_rects,
		"two_rows": rows.size() > 1,
		"row_count": rows.size(),
		"rows": rows,
		"tile_size": tile_size,
	}


func layout(viewport_size: Vector2, ui_scale: float, left_limit := -1.0, right_limit := -1.0) -> void:
	_size = viewport_size
	_scale = ui_scale
	var s := ui_scale
	var margin := 12.0 * s
	var ll := left_limit if left_limit >= 0.0 else margin
	var rl := right_limit if right_limit >= 0.0 else viewport_size.x - margin
	if left_limit < 0.0 and _explorer != null:
		var back: Rect2 = _explorer._rects.get("back", Rect2())
		if back.size.x > 0.0:
			ll = maxf(ll, back.end.x + margin)
	if right_limit < 0.0 and _explorer != null:
		var tel: Rect2 = _explorer._rects.get("telescope", Rect2())
		if tel.size.x > 0.0:
			rl = minf(rl, tel.position.x - margin)
	_left_limit = ll
	_right_limit = rl
	_sync_layout()


func _sync_layout() -> void:
	var target_id: String = _guide.target_id if _guide != null else ""
	var has_sel := not target_id.is_empty()
	var avail_w := _right_limit - _left_limit
	var ll := _left_limit
	var rl := _right_limit
	if avail_w < 300.0 * _scale:
		# Very narrow portrait: use full width above the left/right columns if needed.
		ll = 10.0 * _scale
		rl = _size.x - 10.0 * _scale
	var geo := compute_layout(_size, _scale, ll, rl, has_sel)
	_card_rect = geo["card_rect"]
	_strip_rect = geo["strip_rect"]
	_row_rect = geo["row_rect"]
	_tile_rects = geo["tile_rects"]
	_warn_row_h = 0.0
	_warning_rect = Rect2()
	if has_sel:
		var w_entry := CelestialCatalog.entry(target_id)
		var has_warning := not str(w_entry.get("warning_cs", "")).is_empty()
		if has_warning or _show_good_time_control(target_id):
			# The strip first widens to the available width: at tiny
			# heights the tile grid shrinks the card, and neither the
			# warning text nor the good-time pill may follow it down.
			var want_w := minf(_size.x - 20.0 * _scale, maxf(_strip_rect.size.x, 260.0 * _scale))
			if want_w > _strip_rect.size.x:
				var dw := want_w - _strip_rect.size.x
				_strip_rect.position.x -= dw * 0.5
				_strip_rect.size.x += dw
				_card_rect.position.x -= dw * 0.5
				_card_rect.size.x += dw
				_row_rect.position.x -= dw * 0.5
				_row_rect.size.x += dw
				for wkey in _tile_rects:
					var wtr0: Rect2 = _tile_rects[wkey]
					wtr0.position.x -= dw * 0.5
					_tile_rects[wkey] = wtr0
		if has_warning:
			# The warning row grows to the full wrapped text (never a
			# fixed two lines): measure it at the strip's own width
			# and font, then lift the whole card clear of the bottom
			# edge if the growth needs the room.
			var wfont := get_theme_default_font()
			var wsize := maxi(9, roundi(13.0 * _scale))
			var warn_w := _strip_rect.size.x - 20.0 * _scale
			var need_h := wfont.get_multiline_string_size(tr(str(w_entry.get("warning_cs", ""))), HORIZONTAL_ALIGNMENT_LEFT, warn_w, wsize, -1).y
			_warn_row_h = need_h + 6.0 * _scale
			_strip_rect.size.y += _warn_row_h
			_card_rect.size.y += _warn_row_h
			_row_rect.position.y += _warn_row_h
			for wkey in _tile_rects:
				var wtr: Rect2 = _tile_rects[wkey]
				wtr.position.y += _warn_row_h
				_tile_rects[wkey] = wtr
			if _size.y > 0.0:
				var overflow := _card_rect.end.y - (_size.y - 12.0 * _scale)
				if overflow > 0.0:
					var lift := Vector2(0.0, -minf(overflow, maxf(0.0, _card_rect.position.y - 8.0 * _scale)))
					_card_rect.position += lift
					_strip_rect.position += lift
					_row_rect.position += lift
					for wkey in _tile_rects:
						var wtr2: Rect2 = _tile_rects[wkey]
						wtr2.position += lift
						_tile_rects[wkey] = wtr2
	# Narrow portrait phones: the full-width fallback above would
	# park the bottom-anchored card right over the bottom-left
	# thumb zone (and the shelf would eat Back's press). Lift the
	# whole shelf clear above the Back + Atlas column whenever
	# they would meet.
	if avail_w < 300.0 * _scale and _explorer != null:
		var back: Rect2 = _explorer._rects.get("back", Rect2())
		var atlas_btn: Rect2 = _explorer._rects.get("atlas", Rect2())
		var zone_top := back.position.y if atlas_btn.size.x <= 0.0 else minf(back.position.y, atlas_btn.position.y)
		var zone := Rect2(back.position.x, zone_top, back.size.x, back.end.y - zone_top)
		if back.size.x > 0.0 and _card_rect.intersects(zone.grow(6.0 * _scale)):
			var dy := minf(_card_rect.end.y - (zone_top - 6.0 * _scale), maxf(0.0, _card_rect.position.y - 8.0 * _scale))
			if dy > 0.0:
				var lift := Vector2(0, -dy)
				_card_rect.position += lift
				if _strip_rect.size.x > 0.0:
					_strip_rect.position += lift
				_row_rect.position += lift
				for key in _tile_rects:
					var tr: Rect2 = _tile_rects[key]
					tr.position += lift
					_tile_rects[key] = tr
	# Review regression: the capped lift above can still leave the
	# shelf over the Atlas/Back centres at tiny heights (nothing
	# selected, or a planet without a warning). Park the card in
	# the free band between the thumb columns then, tiles refit to
	# the band, so both centres stay free and tappable.
	if _warn_row_h == 0.0 and _explorer != null:
		var back_c: Rect2 = _explorer._rects.get("back", Rect2())
		var atlas_c: Rect2 = _explorer._rects.get("atlas", Rect2())
		var centre_covered := (back_c.size.x > 0.0 and _card_rect.has_point(back_c.get_center())) or (atlas_c.size.x > 0.0 and _card_rect.has_point(atlas_c.get_center()))
		if centre_covered:
			var left_end_c := 0.0
			var right_start_c := _size.x
			for lkey_c in ["back", "atlas"]:
				var lrect_c: Rect2 = _explorer._rects.get(lkey_c, Rect2())
				if lrect_c.size.x > 0.0: left_end_c = maxf(left_end_c, lrect_c.end.x)
			for rkey_c in ["compass", "constellations", "markers", "telescope"]:
				var rrect_c: Rect2 = _explorer._rects.get(rkey_c, Rect2())
				if rrect_c.size.x > 0.0: right_start_c = minf(right_start_c, rrect_c.position.x)
			var band_w_c := right_start_c - left_end_c
			if band_w_c > 80.0 * _scale:
				var strip_w_c := band_w_c - 20.0 * _scale
				var rows_c: Array = geo.get("rows", [])
				var max_cnt_c := 1
				for row_ids_c in rows_c: max_cnt_c = maxi(max_cnt_c, (row_ids_c as Array).size())
				var tsize_c := float(geo.get("tile_size", 0.0))
				if not rows_c.is_empty():
					var by_h_c := (_size.y - 36.0 * _scale - (_strip_rect.size.y + 8.0 * _scale if has_sel else 0.0) - 4.0 * _scale * float(rows_c.size() - 1)) / float(rows_c.size())
					var by_w_c := (strip_w_c - 4.0 * _scale * float(maxi(max_cnt_c - 1, 0))) / float(max_cnt_c)
					tsize_c = minf(tsize_c, minf(by_h_c, by_w_c))
				tsize_c = maxf(tsize_c, 0.0)
				var row_h_c := float(rows_c.size()) * tsize_c + 4.0 * _scale * float(maxi(rows_c.size() - 1, 0))
				var strip_h_c := _strip_rect.size.y if has_sel else 0.0
				_card_rect = Rect2(left_end_c, 8.0 * _scale, band_w_c, 20.0 * _scale + (strip_h_c + 8.0 * _scale if has_sel else 0.0) + row_h_c)
				if has_sel:
					_strip_rect = Rect2(left_end_c + 10.0 * _scale, 18.0 * _scale, strip_w_c, strip_h_c)
					_row_rect = Rect2(left_end_c + 10.0 * _scale, _strip_rect.end.y + 8.0 * _scale, strip_w_c, row_h_c)
				else:
					_strip_rect = Rect2()
					_row_rect = Rect2(left_end_c + 10.0 * _scale, 18.0 * _scale, strip_w_c, row_h_c)
				_tile_rects = {}
				var ty_c := _row_rect.position.y
				for row_ids_c2 in rows_c:
					var cnt_c := (row_ids_c2 as Array).size()
					var rw_c := float(cnt_c) * tsize_c + 4.0 * _scale * float(maxi(cnt_c - 1, 0))
					var tx_c := _row_rect.position.x + (_row_rect.size.x - rw_c) * 0.5
					for oid_c in row_ids_c2:
						_tile_rects[str(oid_c)] = Rect2(tx_c, ty_c, tsize_c, tsize_c)
						tx_c += tsize_c + 4.0 * _scale
					ty_c += tsize_c + 4.0 * _scale
	if _warn_row_h > 0.0:
		# Emergency fit (review P2-1): if the grown card still
		# cannot sit whole inside the viewport clear of the
		# explorer's thumb columns, the warning wins: tiles
		# shrink first, then the strip top, and the card parks
		# in the free band between the left and right columns.
		# The narrow-portrait lift below must never push the
		# warning off the top of the viewport.
		var warn_rect_now := Rect2(_strip_rect.position.x + 10.0 * _scale,
			_strip_rect.end.y - _warn_row_h + 3.0 * _scale,
			_strip_rect.size.x - 20.0 * _scale, _warn_row_h - 6.0 * _scale)
		# Only Back/Atlas covering the warning counts: the
		# right-hand column buttons may sit under the shelf
		# (the explorer hides covered controls while it is open).
		var obscured_e := false
		if _explorer != null:
			for okey in ["back", "atlas"]:
				var orect: Rect2 = _explorer._rects.get(okey, Rect2())
				if orect.size.x > 0.0 and warn_rect_now.intersects(orect):
					obscured_e = true
		var fits_e := _card_rect.position.y >= 8.0 * _scale - 0.5 and _card_rect.end.y <= _size.y - 8.0 * _scale + 0.5
		if not fits_e or obscured_e:
			var left_end_e := 0.0
			var right_start_e := _size.x
			if _explorer != null:
				for lkey in ["back", "atlas"]:
					var lrect: Rect2 = _explorer._rects.get(lkey, Rect2())
					if lrect.size.x > 0.0: left_end_e = maxf(left_end_e, lrect.end.x)
				for rkey in ["compass", "constellations", "markers", "telescope"]:
					var rrect: Rect2 = _explorer._rects.get(rkey, Rect2())
					if rrect.size.x > 0.0: right_start_e = minf(right_start_e, rrect.position.x)
			var band_w_e := right_start_e - left_end_e
			var strip_w_e := band_w_e - 20.0 * _scale
			if band_w_e > 80.0 * _scale and strip_w_e > 60.0 * _scale:
				var wsize_e := maxi(10, roundi(11.0 * _scale))
				var need_h_e := get_theme_default_font().get_multiline_string_size(tr(str(CelestialCatalog.entry(target_id).get("warning_cs", ""))), HORIZONTAL_ALIGNMENT_LEFT, strip_w_e - 20.0 * _scale, wsize_e, -1).y
				var warn_row_e := need_h_e + 6.0 * _scale
				var budget_e := _size.y - 16.0 * _scale
				var strip_top_e := _strip_rect.size.y - _warn_row_h
				var fixed_e := 28.0 * _scale + strip_top_e + warn_row_e
				var row_h_e := minf(_row_rect.size.y, maxf(0.0, budget_e - fixed_e))
				if fixed_e + row_h_e > budget_e:
					strip_top_e = clampf(budget_e - (28.0 * _scale + warn_row_e) - 24.0 * _scale, 56.0 * _scale, strip_top_e)
					row_h_e = maxf(0.0, budget_e - (28.0 * _scale + strip_top_e + warn_row_e))
				_card_rect = Rect2(left_end_e, 8.0 * _scale, band_w_e, 20.0 * _scale + strip_top_e + 8.0 * _scale + warn_row_e + row_h_e)
				_strip_rect = Rect2(left_end_e + 10.0 * _scale, 18.0 * _scale, strip_w_e, strip_top_e + warn_row_e)
				_row_rect = Rect2(left_end_e + 10.0 * _scale, _strip_rect.end.y + 8.0 * _scale, strip_w_e, row_h_e)
				_warn_row_h = warn_row_e
				_tile_rects = {}
				var rows_e: Array = geo.get("rows", [])
				if not rows_e.is_empty() and row_h_e > 0.0:
					var tsize_e := maxf(0.0, (row_h_e - 4.0 * _scale * float(rows_e.size() - 1)) / float(rows_e.size()))
					var ty_e := _row_rect.position.y
					for row_ids_e in rows_e:
						var cnt_e := (row_ids_e as Array).size()
						var rw_e := float(cnt_e) * tsize_e + 4.0 * _scale * float(maxi(cnt_e - 1, 0))
						var tx_e := _row_rect.position.x + (_row_rect.size.x - rw_e) * 0.5
						for oid_e in row_ids_e:
							_tile_rects[str(oid_e)] = Rect2(tx_e, ty_e, tsize_e, tsize_e)
							tx_e += tsize_e + 4.0 * _scale
						ty_e += tsize_e + 4.0 * _scale
	_two_rows = bool(geo["two_rows"])
	if _warn_row_h > 0.0:
		_warning_rect = Rect2(_strip_rect.position.x + 10.0 * _scale,
			_strip_rect.end.y - _warn_row_h + 3.0 * _scale,
			_strip_rect.size.x - 20.0 * _scale, _warn_row_h - 6.0 * _scale)
	_compute_strip_buttons(target_id)
	queue_redraw()


## The warning row rect (empty when the selected entry has no
## warning); kept inside the strip and clear of the actions.
func warning_rect() -> Rect2:
	return _warning_rect


## Best 2026-08-12 eclipse instant at the player's place (cached
## once per place, keyed at full precision): visible wherever the
## discs overlap at Sun altitude >= 2 deg - day phase included
## (high-Sun totality, e.g. Reykjavik, jumps by day). Whether a
## tap may commit anything is the separate live eligibility of
## eclipse_active() below (review P2-2/P2-3).
func eclipse_best() -> Dictionary:
	var world = _vm.world if _vm != null else null
	var st = world.sky_state if world != null else null
	if st == null:
		return {"visible": false}
	var lat := float(st.latitude_deg)
	var lon := float(st.longitude_deg)
	var key := "%.6f,%.6f" % [lat, lon]
	if key != _eclipse_cache_key:
		_eclipse_cache_key = key
		var best: Dictionary = SunMoon.eclipse_2026_08_12_best(lat, lon)
		var shown := bool(best.get("visible", false)) and is_finite(float(best.get("jd_utc", NAN)))
		best["visible"] = shown
		_eclipse_cache = best
	return _eclipse_cache


## Live destination weather from the sky readout ("clear" when
## the sky is unavailable).
func _sky_weather() -> String:
	var sky = _vm.view.astronomical_sky if _vm != null and _vm.view != null else null
	if sky != null and is_instance_valid(sky):
		var w = sky.get("_body_weather")
		if w != null:
			return str(w)
	return "clear"


## Full destination eligibility for the eclipse tap (review
## P2-3): the one shared SunMoon.eclipse_jump_ok rule - paused,
## out-of-range and destination solar visibility (weather)
## included - so an inactive button changes no clock. The
## button stays visible where the eclipse is visible and is
## drawn crossed/dimmed while this is false.
func eclipse_active() -> bool:
	var best := eclipse_best()
	if not bool(best.get("visible", false)) or not is_finite(float(best.get("jd_utc", NAN))):
		return false
	var world = _vm.world if _vm != null else null
	var st = world.sky_state if world != null else null
	if st == null:
		return false
	var jd := float(best["jd_utc"])
	return SunMoon.eclipse_jump_ok(jd, float(st.latitude_deg), float(st.longitude_deg),
		_sky_weather(), bool(world.get("simulation_paused")), true,
		float(st.time.hybrid_offset_minutes_at_jd(jd)), st.time.local_today_date())


func _compute_strip_buttons(target_id: String) -> void:
	_find_rect = Rect2()
	_telescope_rect = Rect2()
	_good_time_rect = Rect2()
	_eclipse_rect = Rect2()
	if target_id.is_empty() or _strip_rect.size.x <= 0.0 or target_id == "earth":
		return
	var entry := CelestialCatalog.entry(target_id)
	if entry.is_empty():
		return
	var s := _scale
	var narrow := _strip_rect.size.x > 0.0 and _strip_rect.size.x < 400.0 * s
	var top_h := _strip_rect.size.y - _warn_row_h - (26.0 * s if narrow else 0.0)
	var btn := minf((MIN_TILE_PX if narrow else 58.0) * s, top_h - 8.0 * s)
	var gap := 8.0 * s
	var by := _strip_rect.position.y + (top_h - btn) * 0.5
	var bx := _strip_rect.end.x - btn
	var tel_kind := str(entry.get("telescope", "none"))
	if tel_kind != "none" and tel_kind != "blocked" and bx >= _strip_rect.position.x:
		_telescope_rect = Rect2(bx, by, btn, btn)
		bx -= btn + gap
	if bool(entry.get("find", false)) and bx >= _strip_rect.position.x:
		_find_rect = Rect2(bx, by, btn, btn)
		bx -= gap
	if _show_good_time_control(target_id):
		# The found pill grows leftwards: never past the strip edge.
		var avail_gt := bx - _strip_rect.position.x
		if avail_gt > 0.0:
			var gt_w := minf(_good_time_width(target_id, btn), avail_gt)
			_good_time_rect = Rect2(bx - gt_w, by, gt_w, btn)
			bx = _good_time_rect.position.x - gap
	if target_id == "sun" and bool(eclipse_best().get("visible", false)):
		# Eclipse picture button, left of the other strip actions;
		# hidden entirely where the eclipse is not visible here.
		if bx - btn >= _strip_rect.position.x:
			_eclipse_rect = Rect2(bx - btn, by, btn, btn)


func _show_good_time_control(target_id: String) -> bool:
	if _guide == null or target_id.is_empty():
		return false
	if target_id in ObservationFinder.UNSEARCHABLE_IDS:
		return false
	if _guide.has_method("hidden_by_settings") and bool(_guide.hidden_by_settings(target_id)):
		return false
	var st: Dictionary = _guide.state_of(target_id)
	if st.is_empty():
		return false
	# Already good right now (naked eye, or the telescope for
	# Uranus/Neptune): no clock to offer -- one shared predicate.
	if ObservationFinder.acceptable_state(st):
		return false
	# Weather-only faint: show cloud badge, do NOT offer a clear-sky time.
	if bool(st.get("weather_faint", false)):
		return false
	return true


func _good_time_width(target_id: String, btn_h: float) -> float:
	if _guide != null and _guide.finder_target_id() == target_id and _guide.finder_state() == "found":
		# As wide as the found label needs (icon + text + padding, in
		# the draw's own font), so the time is never cut off.
		var label := _format_good_time(_guide.finder_result())
		var font := get_theme_default_font()
		var fsize := maxi(10, roundi(14.0 * _scale))
		var text_w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fsize).x
		return maxf(btn_h * 2.1, 38.0 * _scale + text_w + 16.0 * _scale)
	return btn_h


func _process(delta: float) -> void:
	if not opened:
		return
	_anim_time += delta
	var world = _vm.world if _vm != null else null
	var dark_now: bool = world._appearance.dark if world != null and world.get("_appearance") != null else dark
	if dark_now != dark:
		dark = dark_now
		queue_redraw()
	var target_id: String = _guide.target_id if _guide != null else ""
	var fstate: String = _guide.finder_state() if _guide != null else "idle"
	if fstate == "searching":
		queue_redraw()
	var hidden_now := 0
	if _guide != null and not target_id.is_empty() and _guide.has_method("hidden_by_settings") \
			and bool(_guide.hidden_by_settings(target_id)):
		hidden_now = 1
	var sig := "%s|%s|%d|%d|%d" % [target_id, fstate, int(_guide.status_revision) if _guide != null else 0, int(dark), hidden_now]
	if sig != _last_sig:
		_last_sig = sig
		_sync_layout()


func handle(event: InputEvent) -> bool:
	if not opened:
		return false
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return false
	var pointer := -2
	var point := Vector2.ZERO
	var pressed := false
	var released := false
	var canceled := false
	if event is InputEventScreenTouch:
		pointer = event.index
		point = event.position
		pressed = event.pressed
		released = not event.pressed
		canceled = event.canceled
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		pointer = -1
		point = event.position
		pressed = event.pressed
		released = not event.pressed
	elif event is InputEventMouseButton:
		# Right click, wheel and friends never activate the shelf,
		# but presses/releases over the card are consumed so the
		# sky behind does not zoom or drag from hovering the shelf.
		# Only the left button (above) ever arms a press. A release
		# that ends a drag begun on the sky belongs to the explorer.
		if not event.pressed and _explorer != null and _explorer.has_active_touch():
			return false
		return _card_rect.has_point(event.position)
	elif event is InputEventScreenDrag:
		return _pointer == event.index
	elif event is InputEventMouseMotion:
		return _pointer == -1
	else:
		return false

	if pressed:
		if canceled:
			if pointer == _pointer:
				cancel_pointer()
			return false
		if not _card_rect.has_point(point):
			return false
		if _pointer != -2 and _pointer != pointer:
			return true
		_pointer = pointer
		# Split multi-touch: a shelf finger that goes down while a sky
		# finger is already held makes that sky touch not a tap (the
		# explorer drops its tap state) and activates nothing itself.
		# Only *another* pointer blocks: this press proves any stale
		# sky record of the same index (lost release) is gone.
		_press_inert = _explorer != null and _explorer.has_method("has_active_touch_other") \
			and bool(_explorer.has_active_touch_other(pointer))
		if _explorer != null and _explorer.has_method("drop_stale_touch"):
			_explorer.drop_stale_touch(pointer)
		if _press_inert:
			_press_target = ""
			if _explorer.has_method("invalidate_tap"):
				_explorer.invalidate_tap()
		else:
			_press_target = _target_at(point)
			_remember_good_time_press()
		# Any press on the shelf stops a running camera glide.
		if _explorer != null and _explorer.has_method("cancel_glide"):
			_explorer.cancel_glide()
		queue_redraw()
		return true
	if released and pointer == _pointer:
		var target := _press_target
		var gt_mode := _press_good_time_mode
		var gt_id := _press_good_time_id
		var gt_jd := _press_good_time_jd
		var inert := _press_inert
		cancel_pointer()
		if not canceled and not inert and not target.is_empty() and _target_at(point) == target:
			_activate(target, gt_mode, gt_id, gt_jd)
		queue_redraw()
		return true
	return false


func _target_at(point: Vector2) -> String:
	for id in _tile_rects:
		if (_tile_rects[id] as Rect2).has_point(point):
			return "tile:" + str(id)
	if _find_rect.size.x > 0.0 and _find_rect.has_point(point):
		return "find"
	if _telescope_rect.size.x > 0.0 and _telescope_rect.has_point(point):
		return "telescope"
	if _good_time_rect.size.x > 0.0 and _good_time_rect.has_point(point):
		return "good_time"
	if _eclipse_rect.size.x > 0.0 and _eclipse_rect.has_point(point):
		return "eclipse"
	return ""


## Captures what the good-time button shows at press time. A search
## finishing while the finger is held must not turn this press into
## an accept: searching/nothing-found presses stay inert, and an
## accept press remembers the exact result JD it saw.
func _remember_good_time_press() -> void:
	_press_good_time_mode = ""
	_press_good_time_id = ""
	_press_good_time_jd = NAN
	if _press_target != "good_time" or _guide == null:
		return
	var target_id: String = _guide.target_id
	if target_id.is_empty():
		return
	_press_good_time_id = target_id
	if _guide.finder_target_id() != target_id:
		_press_good_time_mode = "request"
		return
	match _guide.finder_state():
		"found":
			var res: Dictionary = _guide.finder_result()
			if res.has("jd"):
				_press_good_time_mode = "accept"
				_press_good_time_jd = float(res["jd"])
			else:
				_press_good_time_mode = "inert"
		"searching", "none":
			_press_good_time_mode = "inert"
		_:
			_press_good_time_mode = "request"


func _activate(target: String, gt_mode := "", gt_id := "", gt_jd := NAN) -> void:
	if target.begins_with("tile:"):
		object_tapped.emit(target.trim_prefix("tile:"))
		return
	var target_id: String = _guide.target_id if _guide != null else ""
	if target_id.is_empty():
		return
	match target:
		"eclipse":
			var best := eclipse_best()
			if bool(best.get("visible", false)) and is_finite(float(best.get("jd_utc", NAN))) and eclipse_active():
				eclipse_requested.emit(float(best["jd_utc"]))
		"find":
			find_requested.emit(target_id)
		"telescope":
			var entry := CelestialCatalog.entry(target_id)
			var tel_kind := str(entry.get("telescope", "none"))
			if tel_kind == "blocked" or tel_kind == "none":
				return
			var st: Dictionary = _guide.state_of(target_id) if _guide != null else {}
			if bool(st.get("telescope_ok", false)):
				telescope_requested.emit(target_id)
		"good_time":
			if _guide == null or target_id.is_empty() or target_id != gt_id:
				return
			if gt_mode == "accept":
				# Only the very result visible at press time accepts.
				if _guide.finder_target_id() == target_id and _guide.finder_state() == "found":
					var res: Dictionary = _guide.finder_result()
					if res.has("jd") and float(res["jd"]) == gt_jd:
						good_time_accepted.emit(target_id, gt_jd)
			elif gt_mode == "request":
				var fstate := str(_guide.finder_state())
				var found_for_target: bool = fstate == "found" and _guide.finder_target_id() == target_id
				if fstate != "searching" and fstate != "none" and not found_for_target \
						and _show_good_time_control(target_id):
					good_time_requested.emit(target_id)


func _plate_colors() -> Array:
	# The shelf lives strictly inside the Planetarium: always the
	# translucent night-glass card (golden border, cream ink) that
	# harmonizes with the starry sky in either UI theme, with the
	# salmon warning ink readable on it.
	return [Color(0.07, 0.11, 0.18, 0.88), Color("f0be5b", 0.45), Color("f2e8ce")]


func _rounded(rect: Rect2, radius: float, fill: Color, border: Color, border_w := 1.5) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(maxi(1, roundi(border_w * _scale)))
	sb.set_corner_radius_all(roundi(radius))
	draw_style_box(sb, rect)


func _draw() -> void:
	if not opened or _card_rect.size.x <= 0.0:
		return
	var s := _scale
	var colors := _plate_colors()
	var fill: Color = colors[0]
	var border: Color = colors[1]
	var ink: Color = colors[2]

	var shadow := StyleBoxFlat.new()
	shadow.bg_color = Color(0.05, 0.08, 0.07, 0.30)
	shadow.set_corner_radius_all(roundi(18.0 * s))
	var sr := _card_rect.grow(3.0 * s)
	sr.position += Vector2(0.0, 4.0 * s)
	draw_style_box(shadow, sr)
	_rounded(_card_rect, 18.0 * s, fill, border, 1.8)

	var target_id: String = _guide.target_id if _guide != null else ""
	if not target_id.is_empty() and _strip_rect.size.y > 0.0:
		_draw_strip(target_id, fill, border, ink)
	_draw_tiles(target_id)


func _draw_strip(target_id: String, fill: Color, border: Color, ink: Color) -> void:
	var s := _scale
	var entry := CelestialCatalog.entry(target_id)
	if entry.is_empty():
		return
	var st: Dictionary = _guide.state_of(target_id) if _guide != null else {}
	var narrow := _strip_rect.size.x > 0.0 and _strip_rect.size.x < 400.0 * s
	var pic_side := minf(_strip_rect.size.y - _warn_row_h - (26.0 * s if narrow else 0.0), (72.0 if narrow else 92.0) * s)
	var pic_rect := Rect2(_strip_rect.position, Vector2(pic_side, pic_side))
	_rounded(pic_rect, 14.0 * s, TILE_NAVY, Color(border, 0.7), 1.5)
	var tex: Texture2D = _guide.picture_for(target_id) if _guide != null else null
	if tex != null:
		draw_texture_rect(tex, pic_rect.grow(-4.0 * s), false)

	var left_x := pic_rect.end.x + 12.0 * s
	var right_x := _strip_rect.end.x
	for r in [_find_rect, _telescope_rect, _good_time_rect, _eclipse_rect]:
		if (r as Rect2).size.x > 0.0:
			right_x = minf(right_x, (r as Rect2).position.x - 10.0 * s)
	var text_w := maxf(0.0, right_x - left_x)
	var font := get_theme_default_font()
	var sh := _strip_rect.size.y
	var title_size := maxi(16, roundi(clampf(sh * 0.23, 19.0 * s, 26.0 * s)))
	var fact_size := maxi(11, roundi(clampf(sh * 0.155, 13.0 * s, 17.0 * s)))
	var title := CelestialCatalog.display_name(target_id)
	var fact := tr(str(entry.get("fact_cs", "")))
	var warning := tr(str(entry.get("warning_cs", "")))
	var has_warning := not warning.is_empty()
	if has_warning and sh < 108.0 * s:
		title_size = maxi(15, roundi(20.0 * s))
		fact_size = maxi(11, roundi(14.0 * s))
	while title_size > 11 and font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1.0, title_size).x > text_w:
		title_size -= 1
	var y_top := _strip_rect.position.y + 3.0 * s
	draw_string(font, Vector2(left_x, y_top + font.get_ascent(title_size)), title,
		HORIZONTAL_ALIGNMENT_LEFT, text_w, title_size, ink)
	var y_fact := y_top + font.get_height(title_size) + 2.0 * s
	if narrow:
		# Fact on its own full-width row under picture/title/
		# actions (reserved in compute_layout), one line shrunk
		# to the strip width - never under the buttons.
		var fact_w := _strip_rect.size.x - 16.0 * s
		while fact_size > 11 and font.get_string_size(fact, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fact_size).x > fact_w:
			fact_size -= 1
		var y_row := _strip_rect.position.y + pic_side + 5.0 * s
		draw_string(font, Vector2(_strip_rect.position.x + 8.0 * s, y_row + font.get_ascent(fact_size)), fact,
			HORIZONTAL_ALIGNMENT_LEFT, fact_w, fact_size, Color(ink, 0.90))
	else:
		# Two lines fit now that the warning has its own row;
		# shrink the fact font until both lines fit the height.
		var fact_avail_h := (_strip_rect.size.y - _warn_row_h) - (y_fact - _strip_rect.position.y) - 2.0 * s
		while fact_size > 11 and font.get_multiline_string_size(fact, HORIZONTAL_ALIGNMENT_LEFT, text_w, fact_size, 2).y > fact_avail_h:
			fact_size -= 1
		draw_multiline_string(font, Vector2(left_x, y_fact + font.get_ascent(fact_size)), fact,
			HORIZONTAL_ALIGNMENT_LEFT, text_w, fact_size, 2, Color(ink, 0.90))
	if has_warning and _warning_rect.size.x > 0.0:
		# Own full-width row (review P2-1): wraps across the strip at
		# as many lines as the sentence needs (the row height was
		# measured for exactly this), font shrinks only as a last
		# resort - the full text is always shown.
		var w_size := maxi(9, roundi(13.0 * s))
		while w_size > 9 and font.get_multiline_string_size(warning, HORIZONTAL_ALIGNMENT_LEFT, _warning_rect.size.x, w_size, -1).y > _warning_rect.size.y:
			w_size -= 1
		draw_multiline_string(font, Vector2(_warning_rect.position.x, _warning_rect.position.y + font.get_ascent(w_size)), warning,
			HORIZONTAL_ALIGNMENT_LEFT, _warning_rect.size.x, w_size, -1, WARN_INK_DARK)

	var btn_fill := Color(0.08, 0.12, 0.19, 0.84)
	if _find_rect.size.x > 0.0:
		var pressed := _press_target == "find"
		_draw_circle_btn(_find_rect, btn_fill.darkened(0.10) if pressed else btn_fill, border)
		Icons.draw_crosshair_icon(self, _find_rect.get_center(), _find_rect.size.x * 0.24, ink)
	if _telescope_rect.size.x > 0.0:
		var ok := bool(st.get("telescope_ok", false))
		var draw_rect := _telescope_rect
		var alpha := 0.92 if ok else 0.42
		var pressed := _press_target == "telescope"
		_draw_circle_btn(draw_rect, btn_fill.darkened(0.10) if pressed else btn_fill, border)
		Icons.draw_telescope_icon(self, draw_rect.get_center(), draw_rect.size.x * 0.34, Color(ink, alpha), true)
		if not ok:
			var cross_r := draw_rect.size.x * 0.30
			var cc := draw_rect.get_center()
			draw_line(cc + Vector2(-cross_r, -cross_r), cc + Vector2(cross_r, cross_r), Color(BADGE_TELESCOPE, 0.95), maxf(1.4, 2.2 * _scale), true)
	if _good_time_rect.size.x > 0.0:
		_draw_good_time_btn(target_id, btn_fill, border, ink)
	if _eclipse_rect.size.x > 0.0:
		# Visible wherever the eclipse is (day phase and bad
		# weather included); crossed/dimmed while the destination
		# is not eligible right now (review P2-3).
		var active_e := eclipse_active()
		var pressed_e := _press_target == "eclipse" and active_e
		_draw_circle_btn(_eclipse_rect, btn_fill.darkened(0.10) if pressed_e else btn_fill, border)
		_draw_bitten_sun(_eclipse_rect.get_center(), _eclipse_rect.size.x * 0.26, not active_e)


## Bitten Sun picture: a golden disc with the black Moon bite
## taken out of its upper right - the eclipse at a glance.
## Dimmed + crossed while the destination is ineligible (the
## same visual language as the disabled telescope pictogram).
func _draw_bitten_sun(c: Vector2, r: float, dimmed := false) -> void:
	var a := 0.42 if dimmed else 1.0
	draw_circle(c, r, Color("f0a832", a))
	draw_arc(c, r, 0.0, TAU, 40, Color("f5cf6b", a), maxf(1.2, 2.0 * _scale), true)
	draw_circle(c + Vector2(r * 0.55, -r * 0.45), r * 0.82, Color("2b3444", a))
	if dimmed:
		var g := r * 1.3
		draw_line(c + Vector2(-g, g), c + Vector2(g, -g), Color(0.85, 0.38, 0.32, 0.85), maxf(1.5, 2.5 * _scale), true)


func _draw_circle_btn(rect: Rect2, fill: Color, border: Color) -> void:
	var c := rect.get_center()
	var r := minf(rect.size.x, rect.size.y) * 0.5
	draw_circle(c, r, fill)
	draw_arc(c, r, 0.0, TAU, 36, border, maxf(1.2, 1.8 * _scale), true)


func _draw_tiles(target_id: String) -> void:
	var s := _scale
	for id in _tile_rects:
		var rect: Rect2 = _tile_rects[id]
		var st: Dictionary = _guide.state_of(id) if _guide != null else {}
		var status := str(st.get("status", CelestialResolver.STATUS_HOME if id == "earth" else CelestialResolver.STATUS_BELOW))
		var weather_faint := bool(st.get("weather_faint", false))
		var is_sel := str(id) == target_id
		var tile_border := ACCENT_GOLD if is_sel else Color(0.28, 0.38, 0.52, 0.55)
		var bw := 2.8 if is_sel else 1.2
		_rounded(rect, 11.0 * s, TILE_NAVY, tile_border, bw)
		var tex: Texture2D = _guide.picture_for(id) if _guide != null else null
		if tex != null:
			var mod := Color(1, 1, 1, 0.8 if status == CelestialResolver.STATUS_BELOW else 1.0)
			draw_texture_rect(tex, rect.grow(-4.0 * s), false, mod)
		_draw_state_badge(rect, status, weather_faint)


func _draw_state_badge(tile: Rect2, status: String, weather_faint: bool) -> void:
	var s := _scale
	var r := clampf(tile.size.x * 0.19, 9.0 * s, 13.5 * s)
	var c := Vector2(tile.end.x - r - 2.0 * s, tile.end.y - r - 2.0 * s)
	var bg := Color(0.07, 0.11, 0.16, 0.90)
	draw_circle(c, r, bg)
	var w := maxf(1.2, 1.6 * s)
	match status:
		CelestialResolver.STATUS_VISIBLE:
			# Open eye: almond contour + pupil.
			var top := PackedVector2Array()
			var bot := PackedVector2Array()
			for i in 9:
				var u := -1.0 + 2.0 * float(i) / 8.0
				var x := c.x + u * r * 0.68
				var arch := (1.0 - u * u) * r * 0.44
				top.append(Vector2(x, c.y - arch))
				bot.append(Vector2(x, c.y + arch))
			draw_polyline(top, BADGE_VISIBLE, w, true)
			draw_polyline(bot, BADGE_VISIBLE, w, true)
			draw_circle(c, r * 0.24, BADGE_VISIBLE)
		CelestialResolver.STATUS_FAINT:
			if weather_faint:
				draw_circle(c + Vector2(-r * 0.24, r * 0.08), r * 0.28, BADGE_CLOUD)
				draw_circle(c + Vector2(r * 0.20, r * 0.08), r * 0.26, BADGE_CLOUD)
				draw_circle(c + Vector2(-r * 0.02, -r * 0.14), r * 0.30, BADGE_CLOUD)
				draw_rect(Rect2(c + Vector2(-r * 0.26, r * 0.06), Vector2(r * 0.50, r * 0.30)), BADGE_CLOUD)
			else:
				# Half-closed eye: straight upper lid, curved lower lid, half-pupil.
				draw_line(c + Vector2(-r * 0.66, -r * 0.05), c + Vector2(r * 0.66, -r * 0.05), BADGE_FAINT, w * 1.1, true)
				var bot := PackedVector2Array()
				for i in 9:
					var u := -1.0 + 2.0 * float(i) / 8.0
					bot.append(Vector2(c.x + u * r * 0.64, c.y - r * 0.05 + (1.0 - u * u) * r * 0.42))
				draw_polyline(bot, BADGE_FAINT, w, true)
				draw_circle(c + Vector2(0.0, r * 0.09), r * 0.18, BADGE_FAINT)
		CelestialResolver.STATUS_BELOW:
			# Small disc sinking under a crisp horizon line.
			draw_circle(c + Vector2(0.0, r * 0.02), r * 0.36, BADGE_BELOW)
			draw_rect(Rect2(c + Vector2(-r * 0.58, r * 0.06), Vector2(r * 1.16, r * 0.52)), bg)
			draw_line(c + Vector2(-r * 0.66, r * 0.06), c + Vector2(r * 0.66, r * 0.06), BADGE_BELOW, w * 1.05, true)
		CelestialResolver.STATUS_TELESCOPE_ONLY:
			_draw_mini_telescope(c, r * 0.66, BADGE_TELESCOPE, w)
		CelestialResolver.STATUS_HOME:
			var roof := PackedVector2Array([
				c + Vector2(-r * 0.54, r * 0.05),
				c + Vector2(0.0, -r * 0.50),
				c + Vector2(r * 0.54, r * 0.05),
			])
			draw_colored_polygon(roof, BADGE_HOME)
			draw_rect(Rect2(c + Vector2(-r * 0.38, r * 0.04), Vector2(r * 0.76, r * 0.44)), BADGE_HOME)


## The telescope_only badge: a plain (never crossed) mini telescope,
## same size and style as the other badges.
func _draw_mini_telescope(c: Vector2, r: float, col: Color, w: float) -> void:
	var tube := PackedVector2Array([
		c + Vector2(-r * 0.78, -r * 0.16),
		c + Vector2(r * 0.48, -r * 0.56),
		c + Vector2(r * 0.68, -r * 0.16),
		c + Vector2(-r * 0.56, r * 0.24),
	])
	draw_colored_polygon(tube, col)
	draw_line(c + Vector2(-r * 0.10, r * 0.08), c + Vector2(-r * 0.24, r * 0.74), col, w * 0.9, true)
	draw_line(c + Vector2(-r * 0.10, r * 0.08), c + Vector2(r * 0.34, r * 0.70), col, w * 0.9, true)


func _draw_good_time_btn(target_id: String, fill: Color, border: Color, ink: Color) -> void:
	var s := _scale
	var fstate: String = _guide.finder_state() if (_guide != null and _guide.finder_target_id() == target_id) else "idle"
	if fstate == "found":
		var res: Dictionary = _guide.finder_result()
		_rounded(_good_time_rect, _good_time_rect.size.y * 0.5, fill, ACCENT_GOLD, 2.0)
		var label := _format_good_time(res)
		var phase := str(res.get("phase", "night"))
		var icon_c := Vector2(_good_time_rect.position.x + 22.0 * s, _good_time_rect.get_center().y)
		_draw_phase_icon(icon_c, 11.0 * s, phase, ink)
		var font := get_theme_default_font()
		var fsize := maxi(10, roundi(14.0 * s))
		var tx := icon_c.x + 16.0 * s
		var tw := maxf(20.0 * s, _good_time_rect.end.x - tx - 8.0 * s)
		# The pill is measured for this label; the font only shrinks
		# if the strip itself is too narrow to hold it whole.
		while fsize > 9 and font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fsize).x > tw:
			fsize -= 1
		draw_string(font, Vector2(tx, _good_time_rect.get_center().y + font.get_ascent(fsize) * 0.36),
			label, HORIZONTAL_ALIGNMENT_CENTER, tw, fsize, ink)
		return
	var pressed := _press_target == "good_time"
	_draw_circle_btn(_good_time_rect, fill.darkened(0.10) if pressed else fill, border)
	var c := _good_time_rect.get_center()
	var r := _good_time_rect.size.x * 0.28
	var w := maxf(1.4, 2.0 * s)
	if fstate == "searching":
		for i in 3:
			var a := 0.35 + 0.65 * maxf(0.0, sin(_anim_time * 6.0 - float(i) * 1.1))
			draw_circle(c + Vector2(float(i - 1) * r * 0.68, 0.0), r * 0.22, Color(ink, a))
	elif fstate == "none":
		draw_arc(c, r, 0.0, TAU, 24, Color(ink, 0.45), w, true)
		draw_line(c, c + Vector2(0.0, -r * 0.55), Color(ink, 0.45), w, true)
		draw_line(c, c + Vector2(r * 0.42, r * 0.20), Color(ink, 0.45), w, true)
		draw_line(c + Vector2(-r * 0.9, -r * 0.9), c + Vector2(r * 0.9, r * 0.9), Color("d65a4f", 0.9), w, true)
	else:
		# Idle: clock dial with the glowing golden star badge.
		Icons.draw_good_time_icon(self, c, _good_time_rect.size.x * 0.42, ink)


func _draw_phase_icon(c: Vector2, r: float, phase: String, ink: Color) -> void:
	match phase:
		"evening":
			draw_line(c + Vector2(-r, r * 0.25), c + Vector2(r, r * 0.25), ink, maxf(1.2, 1.5 * _scale), true)
			draw_arc(c + Vector2(0.0, r * 0.25), r * 0.62, PI, TAU, 16, Color("f0a054"), maxf(1.5, 2.2 * _scale), true)
		"morning":
			draw_line(c + Vector2(-r, r * 0.25), c + Vector2(r, r * 0.25), ink, maxf(1.2, 1.5 * _scale), true)
			draw_arc(c + Vector2(0.0, r * 0.25), r * 0.62, PI, TAU, 16, Color("f5cf6b"), maxf(1.5, 2.2 * _scale), true)
		_:
			draw_arc(c, r * 0.68, deg_to_rad(30.0), deg_to_rad(330.0), 16, Color("e8d9a8"), maxf(1.5, 2.4 * _scale), true)


func _format_good_time(res: Dictionary) -> String:
	var jd := float(res.get("jd", NAN))
	if not is_finite(jd):
		return ""
	var world = _vm.world if _vm != null else null
	var off_min := 60
	if world != null and world.get("sky_state") != null:
		var time = world.sky_state.time
		off_min = time.hybrid_offset_minutes_at_jd(jd)
	var fields := SkyMath.calendar_from_julian_date(jd + float(off_min) / 1440.0)
	# The stored offset counts from the search start; recompute it
	# against the current sky date so normal flow past midnight
	# keeps the label honest (stale results are dropped by the guide).
	var day_off := int(res.get("date_offset_days", 0))
	if _guide != null and _guide.has_method("now_jd"):
		var now_jd := float(_guide.now_jd())
		if is_finite(now_jd):
			var now_off := off_min
			if world != null and world.get("sky_state") != null:
				now_off = world.sky_state.time.hybrid_offset_minutes_at_jd(now_jd)
			var res_day := int(floorf(jd + float(off_min) / 1440.0 + 0.5))
			var now_day := int(floorf(now_jd + float(now_off) / 1440.0 + 0.5))
			day_off = res_day - now_day
	var date_lbl := tr("dnes") if day_off == 0 else (tr("zítra") if day_off == 1 else ("%d. %d." % [int(fields["day"]), int(fields["month"])] if TranslationServer.get_locale().begins_with("cs") else "%d %s" % [int(fields["day"]), CelestialCatalog.month_short_name(int(fields["month"]))]))
	return "%s %02d:%02d" % [date_lbl, int(fields["hour"]), int(fields["minute"])]


## Re-reads every drawn text in the current locale (the explorer
## calls this on a live language switch, open panel included).
## Re-runs the layout in the current locale (Main calls this on
## a live language switch): the warning row and the good-time
## pill are measured again, so e.g. the Czech pill label and its
## English one each get their own width.
func refresh_texts() -> void:
	if _size.x > 0.0 and _size.y > 0.0:
		_sync_layout()
	else:
		queue_redraw()
