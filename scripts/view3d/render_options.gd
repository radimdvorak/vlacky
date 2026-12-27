extends RefCounted
## Typed per-view 3D rendering configuration (`RenderOptions`).
## Replaces global mutable `static var` switches across `view3d/` so multiple
## `WorldView` / `ViewMode` instances remain isolated and explicitly separate the
## real gameplay renderer from historical diagnostic profiles.

const DeviceProfile := preload("res://scripts/device_profile.gd")

## Real in-game renderer profile: enables ModelLOD, painted ground shadows on
## measured Android GPUs (Galaxy Tab A7 / Moto G73) and compact shadows on Android.
const PROFILE_GAMEPLAY := "gameplay"
## Historical diagnostic profile from experiments BEFORE ModelLOD and painted
## ground-shadow masks existed: keeps `model_lod_enabled = false` and no painted
## ground-shadow masks while turning `compact_shadows = true`. Kept strictly for
## reproducible historical benchmarks; NOT the real tablet gameplay renderer!
const PROFILE_LEGACY_TABLET := "tablet"
const PROFILE_ORIGINAL := "original"
const PROFILE_NO_MSAA := "no_msaa"
const PROFILE_NO_SHADOWS := "no_shadows"
const PROFILE_BALANCED := "balanced"
const DIAGNOSTIC_PROFILES := [
	PROFILE_LEGACY_TABLET,
	PROFILE_ORIGINAL,
	PROFILE_NO_MSAA,
	PROFILE_NO_SHADOWS,
	PROFILE_BALANCED,
]

## Default values shared with pure static geometry helpers (e.g. `Scenery.lake_profile`).
const DEFAULT_SILHOUETTE := 0.5
const DEFAULT_FAR_THIN_DISTANCE := 36.0
const DEFAULT_HLOD_DISTANCE := 55.0
const DEFAULT_HLOD_HYSTERESIS := 0.9
const DEFAULT_TRUNK_STYLE := 2
const DEFAULT_GROVE_CHUNK_CELLS := 16
const DEFAULT_FAR_THIN := 0.7
const DEFAULT_INNER_NEIGHBORS := 6
const DEFAULT_HLOD_DROP := 0.7
const DEFAULT_HLOD_NEIGHBORS := 4
const DEFAULT_WATER_LAYER_HEIGHTS := [-0.001, 0.009, 0.019]
const DEFAULT_MEADOW_STYLE := 2
## 0 to 2 are the earlier loose boxes; 3 and up are the clumps of `field_crops.gd`.
const DEFAULT_FIELD_STYLE := 4
const DEFAULT_LAKE_STYLE := preload("res://scripts/tree_layout.gd").DEFAULT_LAKE_STYLE
const DEFAULT_GRAVEL_STYLE := 1
const DEFAULT_ROAD_STYLE := 1
var profile: String = PROFILE_GAMEPLAY
var model_lod_enabled: bool = true
## Character walk request (VI-A/VI-A2 pilot; bare defaults off, the
## gameplay profile turns it auto, diagnostic profiles keep it off):
## person templates gain the UV2 limb attribute while a request is on, and
## `PersonWalk.pick_technique` maps the request plus device capability to
## the technique that actually draws the walk: "off" (default, exactly the
## legacy path: same material, no UV2, no extra work), "auto" (shader,
## falling back to rigid parts where the shader is unsafe), "shader", or
## "rigid" (rigid body/leg parts by node transforms, no shader at all).
## The option holds only the request; simulation and DTOs never see it.
var person_walk_request: String = "off"
## VI-C animal walk request, same shape as `person_walk_request` but
## for the five toy animals: "off" (default, legacy static animals),
## "auto" / "shader" / "rigid" mapped by the same
## `PersonWalk.pick_technique`. Animal templates gain the UV2 part
## attribute only while a request is on; persons and animals share the
## one animated cap (device default 16 or 32) in the view.
var animal_walk_request: String = "off"
## VI-A3 gait switches: swing-shape profile fed through
## `PersonWalk.swing_for` (shared by shader and rigid parts; default
## "cubic", user-approved, applies only while the walk request is on)
## and a rigid-only whole-body pitch sway in degrees at full swing
## (default 0 = off; sway stays a documented art experiment).
var person_gait_profile: String = "cubic"
var person_torso_sway_deg: float = 0.0
## Configurable cap on simultaneously animated figures (supported
## 0/8/16/32, normalized by `PersonWalk.normalize_animated_limit`;
## bare default 32, the gameplay profile takes the device default via
## `DeviceProfile.default_walk_limit`, 0 = walk disabled).
## Despite the historical name this one limit is shared by persons and
## animals alike (single joint nearest-walker selection in the view);
## at 0 neither family bakes UV2 or animates. Applies only while a
## walk request is on.
var person_walk_max_animated: int = 32
## Astronomical-sky renderer request: "auto" (default; the custom
## starfield shader where it is safe, the shader-free StandardMaterial
## fallback on PowerVR BXM devices whose shader compiler is unsafe),
## "shader", "standard" or "off". `AstronomicalSky.pick_renderer` maps the
## request plus device capability to the renderer that actually draws.
## The --sky-renderer CLI flag (SkyState) overrides this per launch.
var sky_renderer_request: String = "auto"
var painted_ground_auto: bool = true
var compact_shadows_on_android: bool = true
var force_compact_shadows: bool = false
var shadows_allowed: bool = true
var balanced_scale_cap: float = 0.0
var msaa_mode_override: int = -1

## ModelLOD instance parameters (previously global mutable static vars).
var silhouette: float = DEFAULT_SILHOUETTE
var far_thin_distance: float = DEFAULT_FAR_THIN_DISTANCE
var hlod_distance: float = DEFAULT_HLOD_DISTANCE
var hlod_hysteresis: float = DEFAULT_HLOD_HYSTERESIS

## Scenery instance parameters (previously global mutable static vars).
var trunk_style: int = DEFAULT_TRUNK_STYLE
var grove_chunk_cells: int = DEFAULT_GROVE_CHUNK_CELLS
var far_thin: float = DEFAULT_FAR_THIN
var inner_neighbors: int = DEFAULT_INNER_NEIGHBORS
var hlod_drop: float = DEFAULT_HLOD_DROP
var hlod_neighbors: int = DEFAULT_HLOD_NEIGHBORS
var water_layer_heights: Array = DEFAULT_WATER_LAYER_HEIGHTS.duplicate()
var meadow_style: int = DEFAULT_MEADOW_STYLE
var field_style: int = DEFAULT_FIELD_STYLE
var lake_style: int = DEFAULT_LAKE_STYLE

## SurfaceDetails & WorldView instance parameters (previously global mutable static vars).
var gravel_style: int = DEFAULT_GRAVEL_STYLE
var road_style: int = DEFAULT_ROAD_STYLE

## Returns the real in-game renderer configuration: character walk
## animations on with the automatic technique for both families
## (PersonWalk.pick_technique resolves "auto" to the shader, falling
## back to rigid parts where the shader is unsafe, e.g. PowerVR), and
## the device default shared animation limit (Galaxy Tab A7: 16,
## everything else: 32; DeviceProfile.default_walk_limit). Explicit
## assignments after creation (tests, probes) always win over these
## defaults. Platform/adapter default to the running device; tests
## pass them explicitly.
static func gameplay(platform := "", adapter := "") -> RefCounted:
	var opts := new()
	opts.person_walk_request = "auto"
	opts.animal_walk_request = "auto"
	if platform.is_empty():
		platform = OS.get_name()
	if adapter.is_empty():
		adapter = RenderingServer.get_video_adapter_name()
	opts.person_walk_max_animated = DeviceProfile.default_walk_limit(platform, adapter)
	return opts


## Returns a historical/diagnostic profile configuration (never enables gameplay LOD
## or automatic painted ground shadows; preserves exact legacy benchmark semantics).
static func diagnostic(name: String) -> RefCounted:
	var opts := new()
	opts.profile = name
	# Diagnostic profiles keep the historical no-animation behaviour.
	opts.person_walk_request = "off"
	opts.animal_walk_request = "off"
	opts.model_lod_enabled = false
	opts.painted_ground_auto = false
	opts.compact_shadows_on_android = false
	opts.force_compact_shadows = name == PROFILE_LEGACY_TABLET
	opts.shadows_allowed = name not in [PROFILE_NO_SHADOWS, PROFILE_BALANCED]
	opts.balanced_scale_cap = 0.5 if name == PROFILE_BALANCED else 0.0
	if name == PROFILE_ORIGINAL:
		opts.msaa_mode_override = Viewport.MSAA_2X
	elif name in [PROFILE_NO_MSAA, PROFILE_BALANCED, PROFILE_NO_SHADOWS]:
		opts.msaa_mode_override = Viewport.MSAA_DISABLED
	else:
		opts.msaa_mode_override = -1
	return opts


## Maps legacy string profiles (`""` / `"gameplay"` -> gameplay, others -> diagnostic).
static func from_profile(name: String) -> RefCounted:
	if name.is_empty() or name == PROFILE_GAMEPLAY:
		return gameplay()
	return diagnostic(name)


func is_gameplay() -> bool:
	return profile == PROFILE_GAMEPLAY


func uses_model_lod() -> bool:
	return model_lod_enabled


func uses_painted_ground(platform: String, adapter: String) -> bool:
	return painted_ground_auto and DeviceProfile.painted_ground(platform, adapter)


func uses_compact_shadows(platform: String) -> bool:
	return force_compact_shadows or (compact_shadows_on_android and platform == "Android")


func allows_shadows() -> bool:
	return shadows_allowed


func scale_cap() -> float:
	return balanced_scale_cap


func msaa_override() -> int:
	return msaa_mode_override


## Deep copy so two views never share mutable state (including `water_layer_heights`).
func copy() -> RefCounted:
	var cloned := new()
	cloned.profile = profile
	cloned.model_lod_enabled = model_lod_enabled
	cloned.person_walk_request = person_walk_request
	cloned.animal_walk_request = animal_walk_request
	cloned.person_gait_profile = person_gait_profile
	cloned.person_torso_sway_deg = person_torso_sway_deg
	cloned.person_walk_max_animated = person_walk_max_animated
	cloned.sky_renderer_request = sky_renderer_request
	cloned.painted_ground_auto = painted_ground_auto
	cloned.compact_shadows_on_android = compact_shadows_on_android
	cloned.force_compact_shadows = force_compact_shadows
	cloned.shadows_allowed = shadows_allowed
	cloned.balanced_scale_cap = balanced_scale_cap
	cloned.msaa_mode_override = msaa_mode_override
	cloned.silhouette = silhouette
	cloned.far_thin_distance = far_thin_distance
	cloned.hlod_distance = hlod_distance
	cloned.hlod_hysteresis = hlod_hysteresis
	cloned.trunk_style = trunk_style
	cloned.grove_chunk_cells = grove_chunk_cells
	cloned.far_thin = far_thin
	cloned.inner_neighbors = inner_neighbors
	cloned.hlod_drop = hlod_drop
	cloned.hlod_neighbors = hlod_neighbors
	cloned.water_layer_heights = water_layer_heights.duplicate()
	cloned.meadow_style = meadow_style
	cloned.field_style = field_style
	cloned.lake_style = lake_style
	cloned.gravel_style = gravel_style
	cloned.road_style = road_style
	return cloned
