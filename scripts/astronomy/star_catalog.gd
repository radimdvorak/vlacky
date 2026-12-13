extends RefCounted
## Loader for the compact HYG v4.1 runtime catalog (data/astronomy/hyg_stars.bin,
## AST1 format built by tools/astronomy/build_star_catalog.py). Pure data:
## J2000 unit vectors plus magnitudes, B-V colours and HR ids, sorted by
## Vmag ascending so any magnitude limit is a simple prefix. No Node and
## no renderer dependencies.

const MAGIC := "AST1"
const HEADER_BYTES := 16
const RECORD_BYTES := 16
const DEFAULT_PATH := "res://data/astronomy/hyg_stars.bin"
const FALLBACK_BV := 0.45

var vectors := PackedVector3Array()
var magnitudes := PackedFloat32Array()
var bv_values := PackedFloat32Array()
var bv_valid := PackedByteArray()
var hr_ids := PackedInt32Array()
var _index_by_hr := {}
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
