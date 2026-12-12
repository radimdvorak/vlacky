extends RefCounted
## Measured device rules keyed by the GPU adapter name. Pure functions of the
## platform, renderer and adapter strings: no nodes, no view3d dependencies, so
## view3d and tests can preload this without a preload cycle.
##
## Two spellings of an adapter name are in use and both are kept on purpose:
## - compact_gpu() only upper-cases and drops "-" and " "; it keeps the "(TM)"
##   mark, so "Adreno (TM) 610" becomes "ADRENO(TM)610" (the key of
##   ANDROID_GPU_STILL_FACTORS) while "Adreno 610" does not match it.
## - normalize_gpu() also drops "(TM)", so both Adreno spellings become
##   "ADRENO610" (the exact name for painted_ground).

## Moto G73 GPU (PowerVR BXM-8-256): a substring of compact_gpu().
const BXM8256 := "BXM8256"
## Galaxy Tab A7 GPU (Adreno 610): the whole normalize_gpu() name.
const ADRENO610 := "ADRENO610"
## Android draws at the logical size (factor 1) unless the GPU has been measured:
## key = compact_gpu() name part, value = factor. Moto G73 (PowerVR BXM-8-256)
## holds P95 under 28 ms at 1.25 in the regular scene; its native 1.5 reached 35 ms.
const ANDROID_GPU_FACTORS := {"BXM8256": 1.25}
## Android GPUs that draw sharper only while the camera is still, and stay at
## their base factor while it moves: sharpness costs 3-10 ms there (Galaxy Tab A7,
## Adreno 610: P95 47 ms in the zoom case at 1.25, which needs 40 ms or less).
const ANDROID_GPU_STILL_FACTORS := {"ADRENO(TM)610": 1.25, "BXM8256": 1.5}
## Share of that original resolution the landscape overview keeps on the measured
## Galaxy Tab A7 (exact name): 1280x768 logical draws 1024x614 while the camera
## moves. Cabs keep the whole resolution (work/maintenance-vii-summary.md).
const A7_OVERVIEW_SHARE := 0.8


## Adapter name without case, "(TM)", hyphens and spaces.
static func normalize_gpu(adapter: String) -> String:
	return adapter.to_upper().replace("(TM)", "").replace("-", "").replace(" ", "")


## Adapter name without case, hyphens and spaces; keeps "(TM)" (see the header).
static func compact_gpu(adapter: String) -> String:
	return adapter.to_upper().replace("-", "").replace(" ", "")


static func is_bxm8256(adapter: String) -> bool:
	return compact_gpu(adapter).contains(BXM8256)


## Android GPUs other than the measured PowerVR BXM-8-256 count as weak.
static func weak_android_gpu(platform: String, adapter: String) -> bool:
	return platform == "Android" and not is_bxm8256(adapter)


## Painted ground shadows by default on the two measured devices only: Galaxy
## Tab A7 (Adreno 610) and Moto G73 (PowerVR BXM-8-256).
static func painted_ground(platform: String, adapter: String) -> bool:
	var gpu := normalize_gpu(adapter)
	return platform == "Android" and (gpu == ADRENO610 or gpu.contains(BXM8256))


## Default shared cap of simultaneously animated walking figures: the
## measured Galaxy Tab A7 (Adreno 610 on Android, same exact-name rule
## as painted_ground) walks with 16; every other platform/GPU keeps
## the full 32. Pure function; an explicitly configured limit always
## overrides this default.
static func default_walk_limit(platform: String, adapter: String) -> int:
	if platform == "Android" and normalize_gpu(adapter) == ADRENO610:
		return 16
	return 32


## The PowerVR BXM opaque depth shader compiler crash (VLACKY-5) needs the
## compatible shadow materials on Android OpenGL.
static func shadow_workaround_required(platform: String, renderer: String, adapter: String) -> bool:
	return platform == "Android" and renderer == "gl_compatibility" and is_bxm8256(adapter)


## Render factor for an Android GPU name; 1 for GPUs that were not measured.
static func android_factor(adapter: String) -> float:
	return _factor(ANDROID_GPU_FACTORS, adapter)


## Share of the original 3D resolution for the landscape overview; 1 elsewhere.
static func overview_share(platform: String, adapter: String) -> float:
	return A7_OVERVIEW_SHARE if platform == "Android" and normalize_gpu(adapter) == ADRENO610 else 1.0


## Factor for an Android GPU while the camera stands still.
static func android_still_factor(adapter: String) -> float:
	return _factor(ANDROID_GPU_STILL_FACTORS, adapter)


static func _factor(table: Dictionary, adapter: String) -> float:
	var gpu := compact_gpu(adapter)
	for part in table:
		if gpu.contains(part): return table[part]
	return 1.0
