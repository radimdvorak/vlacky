extends RefCounted
## Loader for the compact HYG v4.1 runtime catalog (data/astronomy/hyg_stars.bin,
## AST1 format built by tools/astronomy/build_star_catalog.py). Pure data:
## J2000 unit vectors plus magnitudes, B-V colours and HR ids, sorted by
## Vmag ascending so any magnitude limit is a simple prefix. No Node and
## no renderer dependencies.
##
## Telescope faint supplement (IV-E1): instantiate a second StarCatalog
## and load_catalog(FAINT_PATH) lazily when the telescope first opens --
## data/astronomy/hyg_faint_stars.bin holds only 6.0 < mag <= 8.0 stars
## in the same AST1 format, sorted by magnitude, so the two catalogs
## together cover mag <= 8.0 with no overlap. stars_in_cone() answers
## "which stars lie in this sky cone" for telescope fields.

const MAGIC := "AST1"
const HEADER_BYTES := 16
const RECORD_BYTES := 16
const DEFAULT_PATH := "res://data/astronomy/hyg_stars.bin"
## Telescope-only supplement: 6.0 < mag <= 8.0, loaded lazily by the
## telescope renderer (never by the plain star field).
const FAINT_PATH := "res://data/astronomy/hyg_faint_stars.bin"
const FALLBACK_BV := 0.45
## Cone-query grid cell size in degrees (RA cells are uniform 5 deg
## columns; polar cones simply gather more cells and stay exact via
## the final dot-product test).
const CONE_CELL_DEG := 5.0
const CONE_RA_CELLS := 72
const CONE_DEC_CELLS := 36

var vectors := PackedVector3Array()
var magnitudes := PackedFloat32Array()
var bv_values := PackedFloat32Array()
var bv_valid := PackedByteArray()
var hr_ids := PackedInt32Array()
var _index_by_hr := {}
var _cone_cells := {}
var _cone_index_built := false
var loaded := false
var load_error := OK


## Loads `path` (default: the shipped HYG catalog). Returns true on success;
## on failure `load_error` holds the Godot Error and the arrays stay empty.
func load_catalog(path := DEFAULT_PATH) -> bool:
	vectors.clear()
	magnitudes.clear()
	bv_values.clear()
	bv_valid.clear()
	hr_ids.clear()
	_index_by_hr.clear()
	_cone_cells.clear()
	_cone_index_built = false
	loaded = false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		load_error = FileAccess.get_open_error()
		return false
	var bytes := file.get_buffer(file.get_length())
	file.close()
	if bytes.size() < HEADER_BYTES or bytes.slice(0, 4).get_string_from_ascii() != MAGIC:
		load_error = ERR_INVALID_DATA
		return false
	var version := bytes.decode_u32(4)
	var count := int(bytes.decode_u32(8))
	if version != 1 or HEADER_BYTES + count * RECORD_BYTES != bytes.size():
		load_error = ERR_INVALID_DATA
		return false
	vectors.resize(count)
	magnitudes.resize(count)
	bv_values.resize(count)
	bv_valid.resize(count)
	hr_ids.resize(count)
	for i in count:
		var offset := HEADER_BYTES + i * RECORD_BYTES
		var ra_rad := bytes.decode_float(offset)
		var dec_rad := bytes.decode_float(offset + 4)
		var vmag := float(bytes.decode_s16(offset + 8)) / 1000.0
		var flags := bytes.decode_u16(offset + 14)
		vectors[i] = Vector3(
			cos(dec_rad) * cos(ra_rad),
			cos(dec_rad) * sin(ra_rad),
			sin(dec_rad))
		magnitudes[i] = vmag
		if flags & 1:
			bv_values[i] = float(bytes.decode_s16(offset + 10)) / 1000.0
			bv_valid[i] = 1
		else:
			bv_values[i] = FALLBACK_BV
		hr_ids[i] = int(bytes.decode_u16(offset + 12))
		_index_by_hr[hr_ids[i]] = i
	loaded = true
	load_error = OK
	return true


func star_count() -> int:
	return hr_ids.size()


## Number of leading stars brighter than (or equal to) `max_mag`; the
## catalog is sorted by magnitude, so this is a prefix length.
func count_below(max_mag: float) -> int:
	var lo := 0
	var hi := magnitudes.size()
	while lo < hi:
		var mid := (lo + hi) / 2
		if magnitudes[mid] <= max_mag:
			lo = mid + 1
		else:
			hi = mid
	return lo


## Index of an HR id, or -1 when the star is not in the catalog.
func find_by_hr(hr_id: int) -> int:
	return int(_index_by_hr.get(hr_id, -1))


## Builds the RA/Dec cone-query grid on first use (5 deg cells). Star
## i is keyed by (dec_cell * 72 + ra_cell) from its J2000 direction.
func _ensure_cone_index() -> void:
	if _cone_index_built or not loaded:
		return
	for i in vectors.size():
		var dir: Vector3 = vectors[i]
		var dec_deg := rad_to_deg(asin(clampf(dir.z, -1.0, 1.0)))
		var ra_deg := fposmod(rad_to_deg(atan2(dir.y, dir.x)), 360.0)
		var dc := clampi(int(floor((dec_deg + 90.0) / CONE_CELL_DEG)), 0, CONE_DEC_CELLS - 1)
		var rc := clampi(int(floor(ra_deg / CONE_CELL_DEG)), 0, CONE_RA_CELLS - 1)
		var key := dc * CONE_RA_CELLS + rc
		var cell: PackedInt32Array = _cone_cells.get(key, PackedInt32Array())
		cell.append(i)
		_cone_cells[key] = cell
	_cone_index_built = true


## Indices (catalog order = magnitude ascending) of the stars within
## `radius_deg` of the J2000 unit direction `center_dir_j2000` and at
## least as bright as `max_mag`. For the telescope faint supplement,
## call this on both catalogs (bright hyg_stars.bin and FAINT_PATH)
## and merge. Returns an empty array when not loaded or the radius is
## not positive. The grid only prunes candidates; membership itself is
## the exact dot-product test against cos(radius).
func stars_in_cone(center_dir_j2000: Vector3, radius_deg: float, max_mag: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	if not loaded or radius_deg <= 0.0 or center_dir_j2000.length() < 1.0e-12:
		return out
	_ensure_cone_index()
	var limit := count_below(max_mag)
	if limit == 0:
		return out
	var center := center_dir_j2000.normalized()
	var center_dec := rad_to_deg(asin(clampf(center.z, -1.0, 1.0)))
	var center_ra := fposmod(rad_to_deg(atan2(center.y, center.x)), 360.0)
	var rad := deg_to_rad(radius_deg)
	var cos_radius := cos(rad)
	var dec_lo := clampi(int(floor((center_dec - radius_deg + 90.0) / CONE_CELL_DEG)), 0, CONE_DEC_CELLS - 1)
	var dec_hi := clampi(int(floor((center_dec + radius_deg + 90.0) / CONE_CELL_DEG)), 0, CONE_DEC_CELLS - 1)
	# Exact RA half-width of a small circle; all RA when the cone
	# reaches a celestial pole.
	var ra_half_deg := 180.0
	if absf(center_dec) + radius_deg < 90.0:
		ra_half_deg = rad_to_deg(asin(clampf(sin(rad) / cos(deg_to_rad(center_dec)), -1.0, 1.0)))
	var ra_first := int(floor((center_ra - ra_half_deg) / CONE_CELL_DEG))
	var ra_last := int(floor((center_ra + ra_half_deg) / CONE_CELL_DEG))
	for dc in range(dec_lo, dec_hi + 1):
		var seen := {}
		for rc_raw in range(ra_first, ra_last + 1):
			var rc := ((rc_raw % CONE_RA_CELLS) + CONE_RA_CELLS) % CONE_RA_CELLS
			var cell_key := dc * CONE_RA_CELLS + rc
			if seen.has(cell_key):
				continue
			seen[cell_key] = true
			var cell: PackedInt32Array = _cone_cells.get(cell_key, PackedInt32Array())
			for idx in cell:
				if idx < limit and vectors[idx].dot(center) >= cos_radius - 1.0e-9:
					out.append(idx)
	out.sort()
	return out
