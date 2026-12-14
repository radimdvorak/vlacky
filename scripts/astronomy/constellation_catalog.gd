extends RefCounted
## Pure constellation model (Etapa IV-A): loads the runtime catalog built
## by tools/astronomy/build_constellations.py (88 western constellations
## plus the Big Dipper asterism), resolves every line/anchor star to a
## J2000 unit vector (HYG runtime catalog by HR id, or the tiny CST1
## extras bin for the handful of stars fainter than the runtime mag limit)
## and computes the artwork placement: the affine map from image pixels
## (normalized UV, y down) through the gnomonic tangent plane at the
## anchor centroid onto the celestial sphere. No Node, no renderer, no
## preloads outside scripts/astronomy/ (StarCatalog only, created lazily
## when the caller does not inject one). Nothing is read from disk until
## load_catalog() is called (the layer calls it on first activation).

const StarCatalog := preload("res://scripts/astronomy/star_catalog.gd")

const CATALOG_PATH := "res://data/astronomy/constellations.json"
const KIDS_PATH := "res://data/astronomy/constellations_kids.json"
const EXTRA_STARS_PATH := "res://data/astronomy/constellation_stars.bin"
const CST_MAGIC := "CST1"
const CST_HEADER_BYTES := 16
const CST_RECORD_BYTES := 12
## J2000 equatorial north-pole axis (the frame StarCatalog vectors use:
## X toward RA 0, Y toward RA 90 deg, Z to the NCP).
const POLE_J2000 := Vector3(0, 0, 1)

var loaded := false
var load_error := OK
## All records in catalog order (constellations first, then asterisms).
## Each entry: {id, kind, name_lat, name_en, name_cs, voice_key, fact_cs,
## parent (asterisms only), stars [{hip, hr}], vectors PackedVector3Array,
## lines PackedInt32Array (flat star-index pairs; segment s is entries
## 2s/2s+1), thin PackedByteArray,
## ref_dir Vector3, radius_rad float, art Dictionary or {}}.
## `art` when present: {file, size Vector2i, anchors_stars PackedInt32Array,
## anchor_uv PackedVector2Array} plus the placement frame below it.
var entries: Array = []
var by_id := {}
var kids_ids: Array = []
## hip -> J2000 unit vector for every referenced star (diagnostics/tests).
var vectors_by_hip := {}
## "hip:hr" strings that failed to resolve (empty after a healthy load).
var unresolved: Array = []

var _extra_by_hip := {}
var _filtered_cache := {}


## Loads catalog + kids subset + CST1 extras and resolves all star
## vectors against `star_catalog` (a StarCatalog; a fresh one is loaded
## from the default path when null). Returns false with `load_error` set
## on any structural failure; unresolved stars are listed in `unresolved`
## and also fail the load.
func load_catalog(star_catalog = null, catalog_path := CATALOG_PATH,
		kids_path := KIDS_PATH, extra_path := EXTRA_STARS_PATH) -> bool:
	entries.clear()
	by_id.clear()
	kids_ids.clear()
	vectors_by_hip.clear()
	unresolved.clear()
	_extra_by_hip.clear()
	_filtered_cache.clear()
	loaded = false
	var catalog = star_catalog
	if catalog == null:
		catalog = StarCatalog.new()
		if not catalog.load_catalog():
			load_error = catalog.load_error
			return false
	if not _load_extras(extra_path):
		return false
	var raw_records: Array = _read_json_array(catalog_path, "constellations") as Array
	if raw_records == null:
		return false
	var raw_asterisms: Array = _read_json_array(catalog_path, "asterisms") as Array
	if raw_asterisms == null:
		return false
	var kids_doc: Dictionary = _read_json_object(kids_path) as Dictionary
	if kids_doc == null:
		return false
	for kid in kids_doc.get("kids", []):
		kids_ids.append(str(kid))
	for raw in raw_records:
		if not _add_entry(raw, catalog):
			return false
	for raw in raw_asterisms:
		if not _add_entry(raw, catalog):
			return false
	if not unresolved.is_empty():
		load_error = ERR_INVALID_DATA
		return false
	loaded = true
	load_error = OK
	return true


func _read_json_object(path: String) -> Variant:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		load_error = FileAccess.get_open_error()
		return null
	var text := file.get_as_text()
	file.close()
	var parsed = JSON.parse_string(text)
	if not parsed is Dictionary:
		load_error = ERR_INVALID_DATA
		return null
	return parsed


func _read_json_array(path: String, key: String) -> Variant:
	var doc: Dictionary = _read_json_object(path) as Dictionary
	if doc == null:
		return null
	var value = doc.get(key)
	if not value is Array:
		load_error = ERR_INVALID_DATA
		return null
	return value


## CST1 extras: header (magic, version, count, reserved) + records
## (u32 hip, f32 ra_rad, f32 dec_rad), same conventions as AST1.
func _load_extras(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		load_error = FileAccess.get_open_error()
		return false
	var bytes := file.get_buffer(file.get_length())
	file.close()
	if bytes.size() < CST_HEADER_BYTES or bytes.slice(0, 4).get_string_from_ascii() != CST_MAGIC:
		load_error = ERR_INVALID_DATA
		return false
	var version := bytes.decode_u32(4)
	var count := int(bytes.decode_u32(8))
	if version != 1 or CST_HEADER_BYTES + count * CST_RECORD_BYTES != bytes.size():
		load_error = ERR_INVALID_DATA
		return false
	for i in count:
		var offset := CST_HEADER_BYTES + i * CST_RECORD_BYTES
		var hip := int(bytes.decode_u32(offset))
		var ra_rad := bytes.decode_float(offset + 4)
		var dec_rad := bytes.decode_float(offset + 8)
		var cos_dec := cos(dec_rad)
		_extra_by_hip[hip] = Vector3(cos_dec * cos(ra_rad), cos_dec * sin(ra_rad), sin(dec_rad))
	return true


func _resolve_star(star: Dictionary, catalog) -> Vector3:
	var hip := int(star.get("hip", 0))
	var hr := int(star.get("hr", 0))
	if hr > 0:
		var index: int = catalog.find_by_hr(hr)
		if index >= 0:
			var vec: Vector3 = catalog.vectors[index]
			vectors_by_hip[hip] = vec
			return vec
	if _extra_by_hip.has(hip):
		var extra_vec: Vector3 = _extra_by_hip[hip]
		vectors_by_hip[hip] = extra_vec
		return extra_vec
	unresolved.append("%d:%d" % [hip, hr])
	return Vector3.ZERO


func _add_entry(raw: Dictionary, catalog) -> bool:
	var vectors := PackedVector3Array()
	var raw_stars: Array = raw.get("stars", [])
	vectors.resize(raw_stars.size())
	for i in raw_stars.size():
		vectors[i] = _resolve_star(raw_stars[i], catalog)
	var lines := PackedInt32Array()
	var thin := PackedByteArray()
	for seg in raw.get("lines", []):
		lines.append(int(seg.get("a", 0)))
		lines.append(int(seg.get("b", 0)))
		thin.append(1 if bool(seg.get("thin", false)) else 0)
	var entry := {
		"id": str(raw.get("id", "")),
		"kind": str(raw.get("kind", "constellation")),
		"name_lat": str(raw.get("name_lat", "")),
		"name_en": str(raw.get("name_en", "")),
		"name_cs": str(raw.get("name_cs", "")),
		"voice_key": str(raw.get("voice_key", "")),
		"fact_cs": str(raw.get("fact_cs", "")),
		"stars": raw_stars,
		"vectors": vectors,
		"lines": lines,
		"thin": thin,
		"art": {},
	}
	if raw.has("parent"):
		entry["parent"] = str(raw["parent"])
	var art_raw = raw.get("art")
	if art_raw is Dictionary:
		var anchor_stars := PackedInt32Array()
		var anchor_uv := PackedVector2Array()
		for i in (art_raw.get("anchors_stars", []) as Array).size():
			anchor_stars.append(int(art_raw["anchors_stars"][i]))
		for uv in art_raw.get("anchor_uv", []):
			anchor_uv.append(Vector2(float(uv[0]), float(uv[1])))
		var size_raw: Array = art_raw.get("size", [0, 0])
		entry["art"] = {
			"file": str(art_raw.get("file", "")),
			"size": Vector2i(int(size_raw[0]), int(size_raw[1])),
			"anchors_stars": anchor_stars,
			"anchor_uv": anchor_uv,
		}
	# Reference direction: normalized mean of the star vectors (the
	# spherical centroid the explorer selection aims at); radius spans the
	# farthest star from it (tap tolerance / descriptor size).
	var sum := Vector3.ZERO
	for vec in vectors:
		sum += vec
	entry["ref_dir"] = sum.normalized() if sum.length_squared() > 1e-12 else (vectors[0] if not vectors.is_empty() else Vector3.UP)
	var ref_dir: Vector3 = entry["ref_dir"]
	var radius := 0.0
	for vec in vectors:
		radius = maxf(radius, ref_dir.angle_to(vec))
	entry["radius_rad"] = radius
	_compute_art_frame(entry)
	entries.append(entry)
	by_id[entry["id"]] = entry
	return true


## Artwork placement frame for one entry (cached into its `art` dict):
## center = normalized mean of the anchor star directions; east/north the
## tangent axes there (east = increasing RA); affine maps normalized image
## UV (x right, y DOWN) to gnomonic tangent coordinates
## q = (d.east / d.center, d.north / d.center), solved exactly from the
## three anchors. det(affine) is POSITIVE for every shipped entry
## (verified over all 85 artworks): viewed from inside the sphere,
## screen-right is -east and screen-down is -north in the tangent frame,
## so both image axes flip -- a 180-degree turn, never a mirror.
func _compute_art_frame(entry: Dictionary) -> void:
	var art: Dictionary = entry.get("art", {})
	if art.is_empty():
		return
	var anchor_stars: PackedInt32Array = art["anchors_stars"]
	var anchor_uv: PackedVector2Array = art["anchor_uv"]
	var vectors: PackedVector3Array = entry["vectors"]
	if anchor_stars.size() != 3 or anchor_uv.size() != 3:
		art["frame_ok"] = false
		return
	var dirs: Array = []
	var center := Vector3.ZERO
	for star_index in anchor_stars:
		var dir: Vector3 = vectors[star_index]
		dirs.append(dir)
		center += dir
	if center.length_squared() < 1e-12:
		art["frame_ok"] = false
		return
	center = center.normalized()
	var east := POLE_J2000.cross(center)
	if east.length() < 1e-6:
		# Anchors essentially at the pole (Polaris): any tangent east will
		# do; take RA-0-ward projected direction.
		east = Vector3.RIGHT - center * Vector3.RIGHT.dot(center)
	if east.length() < 1e-6:
		east = Vector3.RIGHT
	east = east.normalized()
	var north := center.cross(east).normalized()
	var q: Array = []
	for dir in dirs:
		var denom: float = (dir as Vector3).dot(center)
		q.append(Vector2((dir as Vector3).dot(east) / denom, (dir as Vector3).dot(north) / denom))
	var p0: Vector2 = anchor_uv[0]
	var p1: Vector2 = anchor_uv[1]
	var p2: Vector2 = anchor_uv[2]
	var q0: Vector2 = q[0]
	var q1: Vector2 = q[1]
	var q2: Vector2 = q[2]
	# Solve A * [p1-p0 | p2-p0] = [q1-q0 | q2-q0] for the columns of A
	# (A = Q * P^-1 with the explicit 2x2 inverse; det guards degeneracy).
	var d := (p1.x - p0.x) * (p2.y - p0.y) - (p1.y - p0.y) * (p2.x - p0.x)
	if absf(d) < 1e-12:
		art["frame_ok"] = false
		return
	var dq1: Vector2 = q1 - q0
	var dq2: Vector2 = q2 - q0
	var acol0 := ((p2.y - p0.y) * dq1 - (p1.y - p0.y) * dq2) / d
	var acol1 := (-(p2.x - p0.x) * dq1 + (p1.x - p0.x) * dq2) / d
	var affine := Transform2D(acol0, acol1, q0 - acol0 * p0.x - acol1 * p0.y)
	art["center"] = center
	art["east"] = east
	art["north"] = north
	art["affine"] = affine
	art["det"] = affine.x.x * affine.y.y - affine.x.y * affine.y.x
	art["frame_ok"] = true


## J2000 unit direction of an image point (normalized UV, y down) of one
## entry's artwork; Vector3.ZERO when the entry has no usable frame.
func art_uv_to_j2000_dir(entry: Dictionary, uv: Vector2) -> Vector3:
	var art: Dictionary = entry.get("art", {})
	if art.is_empty() or not bool(art.get("frame_ok", false)):
		return Vector3.ZERO
	var affine: Transform2D = art["affine"]
	var q := affine * uv
	var dir: Vector3 = (art["center"] as Vector3) + (art["east"] as Vector3) * q.x + (art["north"] as Vector3) * q.y
	return dir.normalized()


## Worst anchor mismatch of one entry in degrees: each anchor's image
## point must land on its star's direction (0 by construction up to float
## noise; the test tolerance is 0.05 deg).
func art_anchor_error_deg(entry: Dictionary) -> float:
	var art: Dictionary = entry.get("art", {})
	if art.is_empty() or not bool(art.get("frame_ok", false)):
		return -1.0
	var worst := 0.0
	var vectors: PackedVector3Array = entry["vectors"]
	var anchor_uv: PackedVector2Array = art["anchor_uv"]
	for i in (art["anchors_stars"] as PackedInt32Array).size():
		var placed := art_uv_to_j2000_dir(entry, anchor_uv[i])
		var star_dir: Vector3 = vectors[(art["anchors_stars"] as PackedInt32Array)[i]]
		worst = maxf(worst, rad_to_deg(placed.angle_to(star_dir)))
	return worst


func get_entry(id: String) -> Dictionary:
	return by_id.get(id, {})


func has_entry(id: String) -> bool:
	return by_id.has(id)


## Entries in scope: "kids" = kids subset plus the Big Dipper asterism
## (it belongs to UMa, a kids constellation); anything else = full
## catalog (88 + asterism). Order follows the catalog. Results are
## cached per scope after load (review P3 #14) -- callers must not
## mutate the returned array (duplicate it first when appending).
func filtered(scope: String) -> Array:
	var key := "kids" if scope == "kids" else "full"
	if _filtered_cache.has(key):
		return _filtered_cache[key]
	var out: Array = []
	if key == "kids":
		var kids_set := {}
		for kid in kids_ids:
			kids_set[str(kid)] = true
		for entry in entries:
			var id := str(entry["id"])
			if kids_set.has(id) or str(entry.get("kind", "")) == "asterism":
				out.append(entry)
	else:
		out.assign(entries)
	_filtered_cache[key] = out
	return out


func is_kid(id: String) -> bool:
	return kids_ids.has(id)
