extends Node3D
const RoadKind := preload("res://scripts/road_kind.gd")
## Read-only projection of the existing 2D simulation. No independent movement.
const StationFlags := preload("res://scripts/station_flags.gd")
const WishArt := preload("res://scripts/wish_art.gd")
const Probe := preload("res://scripts/cpu_probe.gd")
const Infrastructure := preload("res://scripts/view3d/infrastructure.gd")
const BridgeProfile := preload("res://scripts/bridge_profile.gd")
const RoadSurface := preload("res://scripts/view3d/road_surface.gd")
const ForestRoad := preload("res://scripts/forest_road.gd")
const ChristmasModels := preload("res://scripts/view3d/christmas_models.gd")
const PersonOutfits := preload("res://scripts/person_outfits.gd")
const PersonLookAssign := preload("res://scripts/person_look_assign.gd")
const ChimneySmoke := preload("res://scripts/view3d/chimney_smoke.gd")
const SmokeVariants := preload("res://scripts/smoke_variants.gd")
const MoonGlintShader := preload("res://scripts/view3d/moon_glint.gdshader")
var chimney_smoke := ChimneySmoke.new()
var chimney_tops := {}  # House instance id -> 3D point of its chimney top. Set by the scenery; cached chunks keep it, so it is not cleared on rebuild (ids are unique).
var _smoke_chimneys: Array = []
## Moon-glint mesh on the glossy water surfaces (II-E): every glossy
## surface's arrays are merged into ONE mesh (one draw call when on,
## hidden otherwise), built after the scenery pass.
var _moon_glint_material: ShaderMaterial
var _glint_arrays: Array = []
var _glint_instance: MeshInstance3D
var _glint_last_strength := -1.0
var _glint_last_moon_dir := Vector3.ZERO
var _glint_last_ice := -1.0
## Idle cache: the glint state can only move when the bodies update
## (or season/renderer flip), so steady frames skip even the
## moon_glint_state dictionary allocation.
var _glint_last_body_updates := -1
var _glint_last_frozen := false
var _glint_last_renderer := ""
## Batched house windows (II-D3D): one MultiMesh for the whole built
## world; its material swaps to warm amber at night only.
var _night_windows: MultiMeshInstance3D
var _windows_night_cached := false
var _window_day_mat: StandardMaterial3D
## Polish pass: ONE warm window material for every warmth above the
## day threshold (full Night included) — shaded glass whose albedo
## crossfades from the day colour to the dark night tint over
## warmth 0..0.5, plus a warm emission scaled by the intensity,
## with a mullion/gradient texture. No unshaded swap at full Night,
## so the auto transition stays continuous end to end and never
## dips through near-black at low warmth.
var _window_warm_mat: StandardMaterial3D
var _window_warm_tex: ImageTexture
## Pane images for every 1/20 warmth step (review P2 rounds 4-5):
## pixels + mipmaps are computed on WorkerThreadPool tasks started
## at the 3D build (pure per-step Images, no shared mutable state),
## adopted on the main thread as tasks complete; step changes only
## upload (once per step) or swap ImageTexture references, never
## bake or block. `_window_worker_bakes` counts adopted worker
## images and `_window_main_bakes` counts main-thread ImageTexture
## uploads, so tests can prove the automatic transition does no
## pixel work on the main thread.
var _window_images: Array = []
var _window_task_ids: Array = []
var _window_holders: Array = []
var _window_adopted: Array = []
var _window_tex_cache: Array = []
var _window_bake_started := false
var _window_worker_bakes := 0
var _window_main_bakes := 0
var _window_build_bakes := 0
var _window_step_tex_applied := true
var _window_tex_exact := true
## Test hook (review P3 round 6): steps whose worker images `_poll`
## must not adopt yet, so tests can drive the pre-delivery fallback
## deterministically. Empty in production.
var _window_hold_steps: Array = []
var _windows_intensity_cached := -1.0
var _smoke_locomotives: Array = []
## Vánoční mód z posledního přestavění (dekorace stanic, hřiště, točny, bedýnky).
var christmas := false
## Roční období z posledního přestavění; spolu s `christmas` určuje oděv postaviček
## (`person_outfits.gd`), v produkci při vypnutém pilotu jen vánoční čepici.
var season := "summer"
## Clothing state derived from (season, christmas, pilot switch). It is recomputed
## only when one of those inputs changes (`_refresh_person_dress`), so a steady
## scene pays just three field compares per sync, exactly like the old cap flag.
var person_dress := 0
var _dress_season := ""
var _dress_christmas := false
var _dress_enabled := false
var _dress_snapshot_valid := false
## Normalized dress per look still on screen (figures whose swap is pending),
## last reported to the shape cache so retention keeps their complete set.
var _displayed_dresses: Dictionary = {}
## The dress every person payload has caught up with. While the current dress
## equals it (and nothing is reported displayed), syncs skip the lagging scan
## entirely: no iteration over payloads and no allocation in steady state.
## Invalidated together with `_dress_snapshot_valid` on rebuild.
var _dress_settled := -999
var _shapes_settled_dress := -999
var _shapes_settled_variant := -1
var _shapes_model_lod_id := 0
var _person_shapes_dirty := true
## Time budget (microseconds) for dress swaps within one sync, applied only
## after the first swap of that sync has landed (see _sync_payloads), so the
## swap always makes progress. Tests set it to 0 to force one swap per sync.
var dress_swap_budget_usec := 2500
var infrastructure := Infrastructure.new()
const Actors := preload("res://scripts/view3d/actors.gd")
var actors := Actors.new()
var payload_root := Node3D.new()
var payloads: Dictionary = {}
var _payload_styles: Dictionary = {}
var _payload_owners: Dictionary = {}
var _cab_subject := 0
const Scenery := preload("res://scripts/view3d/scenery.gd")
var scenery := Scenery.new()
const FieldCrops := preload("res://scripts/view3d/field_crops.gd")
## Crops of the fields; a driven vehicle presses them down. Live state outside `signature()`.
var field_crops := FieldCrops.new()
const GroundShadows := preload("res://scripts/view3d/ground_shadows.gd")
var ground_shadows := GroundShadows.new()
var painted_shadows := false
## Set by a build in slices: the ground masks are drawn after it, in the background.
var ground_shadows_deferred := false
var hybrid_shadows := false
var landscape_shadow_range := 0.0
var landscape_shadows_active := false
const RenderOptions := preload("res://scripts/view3d/render_options.gd")
## Per-view rendering configuration (LOD, foliage, road/gravel/water styles).
var options: RenderOptions = RenderOptions.gameplay()
const ModelLOD := preload("res://scripts/view3d/model_lod.gd")
const PersonWalk := preload("res://scripts/view3d/person_walk.gd")
const AnimalRig := preload("res://scripts/view3d/animal_rig.gd")
const BoatModels := preload("res://scripts/view3d/boat_models.gd")
const Boat := preload("res://scripts/boat.gd")
const AnimalModel := preload("res://scripts/view3d/animal_model.gd")
var model_lod := ModelLOD.new()
var model_lod_enabled := false
var _models_lod := false
var _animal_eyes: Dictionary = {}
const State := preload("res://scripts/world_state.gd")
const WorldScale := preload("res://scripts/world_scale.gd")
const ServiceBayArt := preload("res://scripts/service_bay_art.gd")
const DriveTrackRibbon := preload("res://scripts/view3d/drive_track_ribbon.gd")
const DriveCrops := preload("res://scripts/view3d/drive_crops.gd")
const DrivePileBatch := preload("res://scripts/view3d/drive_pile_batch.gd")
const LiftGuide := preload("res://scripts/view3d/lift_guide.gd")
const VehicleMud := preload("res://scripts/view3d/vehicle_mud.gd")
const WashFoam := preload("res://scripts/view3d/wash_foam.gd")
const Walkways := preload("res://scripts/walkways.gd")
const Streams := preload("res://scripts/streams.gd")
const Weather := preload("res://scripts/weather.gd")
const SCALE := WorldScale.SCALE
## Species drawn by the shared animal model; they stand on the ground plane itself,
## unlike people and the snowman, who keep the historical 4 cm lift.
const ANIMAL_KINDS := ModelLOD.ANIMAL_HEIGHTS
const CAR_PASSENGER_SCALE := 0.85
## Extra room under the roof for a wooden rabbit's ears.
const CAR_WOODEN_RABBIT_SCALE := 0.78
## Longer wooden animals sit closer together in the narrow car cabin.
const CAR_WOODEN_ANIMAL_SCALE := 0.70
## The highest bob of a sailing boat above the water layer.
const BOAT_BOB := 0.005
## The largest roll of a sailing boat in radians.
const BOAT_ROLL := 0.022
## Ground layers, in the order the 2D map stacks them: terrain, footpaths, roads,
## rail bed. Footpaths are one flat clipped surface just above the terrain, so
## lamps, painted shadows, wheels, the terminal and the depot keep their heights.
const WALKWAY_HEIGHT := 0.002
const ROAD_SHOULDER_HEIGHT := 0.004
const ROAD_ASPHALT_HEIGHT := 0.008
const ROAD_MARK_HEIGHT := 0.012
const FOREST_ROAD_HEIGHT := 0.014
const SERVICE_BAY_HEIGHT := 0.03
const RAIL_BED_HEIGHT := 0.020
## Top of the rail a board crossing has to stay just under.
const RAIL_HEAD_HEIGHT := 0.145
## Footpaths are cut away under the ground road shoulder and the rail bed, which
## lie above them; a raised road on a bridge leaves the path below visible.
const WALKWAY_ROAD_COVER := 38.0
const WALKWAY_RAIL_COVER := 21.0
const WALKWAY_SURFACE_EPSILON := 0.01
const Palette := preload("res://scripts/view3d/palette.gd")
const HouseArt := preload("res://scripts/house_art.gd")
const ShadowCompatibility := preload("res://scripts/view3d/shadow_compatibility.gd")
const SurfaceDetails := preload("res://scripts/view3d/surface_details.gd")
const SignModels := preload("res://scripts/view3d/sign_models.gd")
const TrafficLightModels := preload("res://scripts/view3d/traffic_light_models.gd")
const RailSignalModels := preload("res://scripts/view3d/rail_signal_models.gd")
const AstronomicalSky := preload("res://scripts/view3d/astronomical_sky.gd")
var distance_details := SurfaceDetails.supported(OS.get_name(), RenderingServer.get_video_adapter_name())
var textured_details := distance_details
var _detail_material: StandardMaterial3D
var _ballast_material: StandardMaterial3D
var _ballast_style := 0
# Set before building to force either path in an isolated diagnostic scene.
var shadow_compatibility := ShadowCompatibility.detect()
var environment := Environment.new()
var _environment_phase := "day"
var _environment_weather := ""
var _environment_soft := false
var _environment_set := false
## II-C DayLight sample application: the per-frame fast path compares
## only `WorldState.day_light_revision` (plus phase/weather/soft) and
## returns with zero allocations; the quantized key below is built at
## most once per new revision (automatic updates at most ~4x/s; manual
## phase changes apply at once). `horizon_builds` counts actual ring
## geometry builds (plate changes only; colors ride on shader uniforms).
var _env_last_key: Array = []
var _env_last_revision := -1
var _env_pending_key: Array = []
var _env_last_apply_msec := 0
var env_applies := 0
var env_shadow_refreshes := 0
var _applied_shadow_low := false
var _applied_shadow_strength_q := -1
var _applied_shadow_weather := ""
var _env_shadow_valid := false
var horizon_builds := 0
var _horizon_built_rect := Rect2()
# Gradient sky; its colours follow time of day and weather (see _sync_environment).
var _sky_material := ProceduralSkyMaterial.new()
## Shared sky state (owned by Main, passed by ViewMode before _ready) and
## the star sphere node built from it; null state gets a default in the sky.
var sky_state = null
var astronomical_sky = null
# The gradient lives in a texture: screen-space fog cost several ms on the phone GPU.
const HORIZON_OFFSETS := [0.0, 8.0, 20.0, 45.0, 90.0, 160.0, 280.0]
const HORIZON_FADE := [0.0, 0.03, 0.1, 0.25, 0.5, 0.78, 1.0]
const GROUND_MARGIN := 8.0 # Room for the Chase arm, inside the plate's 10 m border.
var _flat_ground := Rect2() # In metres. Only the horizon mesh follows the subject.
var _ground_target := Rect2() # Last requested footprint, independent of the plate.
var _horizon_ring := MeshInstance3D.new()
## The 0.38.0 lit StandardMaterial ring on both renderer paths, with
## the gradient in a material texture (review P1): no custom horizon
## shader is created anywhere. A custom-shader ring was measured to
## light ~4% darker than the built-in material in the compatibility
## renderer; the texture (no mipmaps, so grazing angles cannot blur
## stations together) reproduces the 0.38.0 vertex-colour gradient.
var _horizon_std_material: StandardMaterial3D
var _horizon_baked_plate := Color(-1.0, -1.0, -1.0)
var _horizon_baked_horizon := Color(-1.0, -1.0, -1.0)
var _horizon_baked_lit := Color(-1.0, -1.0, -1.0)
var _horizon_baked_far_lit := Color(-1.0, -1.0, -1.0)
## One gradient image/texture pair for the ring's whole life: a light
## change rewrites the pixels and calls ImageTexture.update(), so it
## allocates no new Image or texture (tests read both counters).
var _horizon_image: Image
var _horizon_texture: ImageTexture
var horizon_texture_creates := 0
var horizon_texture_updates := 0
var _horizon_color := Color("dcebf0")
# Estimate of how much the light brightens the ground, in linear space:
# the plate's shown color (and the ring's inner end) is its palette
# color times this.
var _ground_lit := Color(1.15, 1.18, 1.08)
# The same light estimate at the far edge of the ring, kept from the
# DayLight sample; both ring variants divide the wanted gradient by
# the lerp of the two estimates, as the 0.38.0 lit ring did.
var _ground_far_lit := Color(1.77, 1.92, 1.41)
var _ground_plate := Rect2()
var _ground_color := Color.WHITE
var shadows_enabled := true
## Diagnostics and weak-GPU tiers: draw the gradient sky and the meadow decoration.
var meadow_enabled := true
## Trunks and bushes cast no shadow (fewer shadow-pass instances).
var weak_gpu := SurfaceDetails.weak(OS.get_name(), RenderingServer.get_video_adapter_name())
var lite_casters := weak_gpu
## Day/dusk/weather energy of the sun before the shadow compensation.
var _sun_energy := 0.36
## Diagnostic reference for paired lighting studies; the game uses softer daylight.
var soft_daylight := true
## Weak GPUs draw the sun shadow only close up (cab and driver views).
var shadows_in_landscape := not weak_gpu
## Stretched contact patches stand in for the sun shadow where it is not drawn.
var fake_shadows := weak_gpu

## The overview shows painted ground masks instead of the sun shadow; the cab and
## driver views keep the sun shadow.
func use_painted_shadows() -> void:
	painted_shadows = true
	shadows_in_landscape = false
	fake_shadows = true
var fake_shadows_visible := false
## Small meadow details end this far from the camera. In the landscape view the
## range follows the zoom (see set_detail_zoom), on every device.
const DETAIL_RANGE := 24.0
var detail_range := DETAIL_RANGE
var adaptive_detail_range := true
var compact_shadows := false
var closed_primitive_culling := true
var matte_lighting := true
var sun := DirectionalLight3D.new()
var source: State
var _geometry_dirty := false
var camera := Camera3D.new()
var static_root := Node3D.new()
var vehicle_root := Node3D.new()
## Boats live outside the static build: a sailing toy must never rebuild the world.
var boat_root := Node3D.new()
## Live crate wishes at houses, garden, and playground (outside static_root).
var _crate_wish_root := Node3D.new()
var _crate_wish_nodes: Dictionary = {}
var _crate_wish_spark_tex: ImageTexture
var _crate_wish_celebrating := false
var _synced_crate_wish_revision := -1
var _boat_art: BoatModels
var _boat_meshes: Dictionary = {}
var _boat_rigs: Dictionary = {}
var _boat_wakes: Dictionary = {}
var _boats: Dictionary = {}
var models: Dictionary = {}
# One merged mesh per vehicle or payload look ([kind, colour]); every vehicle
# of that look reuses it instead of assembling and merging its parts again.
var _model_meshes: Dictionary = {}
var _templates: Dictionary = {}
const PROBE_A := Color(1.0, 0.0, 1.0)
const PROBE_B := Color(0.0, 1.0, 0.5)
var _surface_vertices := PackedVector3Array()
var _surface_normals := PackedVector3Array()
var _surface_colors := PackedColorArray()
# Last pose per model; a vehicle standing still keeps its 3D transform.
var _pose_keys: Dictionary = {}
## Reused sets of live ids; a fresh dictionary per frame only feeds the collector.
var _live_vehicle_ids: Dictionary = {}
var _live_payload_ids: Dictionary = {}
## Poses read by the last sync; cab camera and picking reuse them.
var _live_poses: Dictionary = {}
var _live_payload_poses: Dictionary = {}
## Payload appearance and layout keys; static cargo keeps its node and transform.
var _payload_looks: Dictionary = {}
var _payload_keys: Dictionary = {}
## Pooled PayloadPose DTOs and reusable array buffer for `_sync_payloads`.
var _payload_pose_pool: Dictionary = {}
var _payload_pose_buf: Array[State.PayloadPose] = []
## Consolidated per-payload sync record (one dict lookup per frame instead of 4).
var _payload_records: Dictionary = {}
var _payload_sync_stamp := 0


## The fields that decide a vehicle's 3D transform, compared field by field.
class PoseKey extends RefCounted:
	var transform := Transform2D.IDENTITY
	var track_id := 0
	var track_offset := 0.0
	var road := -1
	var road_offset := 0.0
	var support_road := -1
	var support_offset := 0.0
	# Only the vehicle the child drives leans and hops; all others stay at zero.
	var susp_pitch := 0.0
	var susp_roll := 0.0
	var susp_bounce := 0.0


## The appearance fields that decide which payload model is built.
class PayloadLook extends RefCounted:
	var kind := ""
	var color := Color.WHITE
	var look := 0
	var produce := ""
	var wish := ""
	var lod := false
	var christmas := false
	var dress := 0
	var animal := false
	var bob_compensated := false
	var ground_lift := 0.04
	var car_scale := CAR_PASSENGER_SCALE


## Everything a payload transform and its wish bubble depend on. Owner and boat
## transforms are included, because seated figures follow their moving vehicle.
class PayloadKey extends RefCounted:
	var transform := Transform2D.IDENTITY
	var heading := NAN
	var heading_nan := true
	var height := 0.0
	var hop := 0.0
	## Walking-bob component of `hop` (metres) and the walk ground-contact
	## correction last applied to the frame: both must match for the
	## unchanged-pose skip, so a settling strength that reaches zero with a
	## static pose still restores the exact standing height (D1).
	var walk_bob := 0.0
	var walk_corr := 0.0
	var support_kind := ""
	var owner_id := 0
	var moving := false
	var owner_transform := Transform3D.IDENTITY
	var owner_glass := false
	var boat_transform := Transform3D.IDENTITY
	var boat_visible := false
	var seat := -1


## Consolidated per-payload sync entry keeping model, look, key, owner id and
## liveness stamp together so steady syncs perform one dictionary lookup per item.
class PayloadRecord extends RefCounted:
	var model: Node3D
	var look: PayloadLook
	var key: PayloadKey
	var owner_id := 0
	var style := ""
	var stamp := 0
## Rough forest strokes of the built world; vehicles on them bounce.
var forest_index := ForestRoad.Index.new()
var lamp_lighting: Node3D
var geometry_builds := 0
## Work of the last rebuild in ms. The frames a build in slices waited for are only in
## the wall time.
var last_build_ms := 0.0
var last_build_wall_ms := 0.0
## Milliseconds per preparation phase of the last rebuild, for benchmarks.
var build_phases: Dictionary = {}
var build_progress := 0.0
signal build_progress_changed(progress: float)
const _PHASE_PROGRESS := {
	"read": 0.05,
	"configure": 0.18,
	"rail_profiles": 0.22,
	"rail_strips": 0.25,
	"rail_ties": 0.27,
	"rails": 0.30,
	"roads": 0.35,
	"walkways": 0.39,
	"stations": 0.40,
	"scenery_index": 0.48,
	"scenery_water": 0.52,
	"scenery_terrain": 0.58,
	"scenery_meadow": 0.66,
	"scenery_houses": 0.74,
	"scenery": 0.78,
	"infra_bridges": 0.81,
	"infra_embankments": 0.85,
	"infra_tunnels": 0.87,
	"infra_gates": 0.88,
	"infrastructure": 0.89,
	"markings": 0.91,
	"merge": 0.93,
	"lamps": 0.94,
	"lod_templates": 0.96,
	"character_templates": 0.97,
	"sync": 0.98,
}
var _phase_started := 0
# Static content of the last build; equal content needs no new geometry.
var _built_signature: Array = []
## WorldState generation the model cache was built for; a reset/generate drops it.
var _built_generation := -1
## Whether the last build left any scenery region cached. A later empty cache
## means a deliberate cold start, not a world that simply has no cached regions.
var _scenery_cache_warm := false
## Shared 2D atlas of thought clouds rendered once per wish descriptor for 3D billboards.
const WISH_ATLAS_W := 216
const WISH_ATLAS_H := 200
const WISH_ATLAS_COLS := 8
const WISH_ATLAS_ROWS := 6
const WISH_ATLAS_SCALE := 2.0
## Pictures under the notice of a new view that already draw a cloud, unseen.
const WISH_WARM_FRAMES := 3
var _wish_viewport: SubViewport
var _wish_dots_viewport: SubViewport
var _wish_sheet: WishSheet
var _wish_slots: Dictionary = {}
var _wish_warm: Node3D
var _wish_warm_left := 0
## Set once the advance cloud has been part of a shown picture.
var _wish_warmed := false
## The bubble fades to this transparency while its figure walks (0.65 opacity).
const WISH_WALK_TRANSPARENCY := 0.35
var bounds := Rect2(Vector2.ZERO, Vector2(1280, 720))
var _materials: Dictionary = {}
var _vertex_material: StandardMaterial3D
var _person_walk_materials: Dictionary = {}
## VI-C per-species animal walk materials (key: kind | variant bits).
var _animal_walk_materials: Dictionary = {}
## The effective animal walk mode the live animal models were built
## for ("", "shader" or "rigid"); a runtime change recreates only the
## animal models (see `_sync_payloads`).
var _animal_walk_mode_on := ""
var _animal_fallback_logged := false
## Walk-pilot helper (phase/strength per walking person), created lazily on
## the first animated figure so the off state allocates nothing at all.
var _person_walk = null
## The effective walk mode the live person models were built for ("",
## "shader" or "rigid"); a runtime change recreates only the person
## models (see `_sync_payloads`).
var _walk_mode_on := ""
## Set once the PowerVR fallback (below) has logged its one line.
var _walk_fallback_logged := false
var _walk_last_msec := 0
## Walking-or-settling persons counted by the previous sync's payload loop;
## zero means the slot selection scan is skipped entirely (standing crowd
## stays free), and the loop recounts for the next sync.
var _walk_active_count := 0
## Reused candidate buffers for the slot selection (no per-sync allocation
## while walking): squared camera distances, pose ids, winner flags.
var _wc_dist := PackedFloat32Array()
## Instance ids exceed int32, hence int64 buffers.
var _wc_id := PackedInt64Array()
var _wc_win := PackedByteArray()
## Walking/settling non-candidates (LOD 2 or hidden) from the same pass.
var _wc_nc := PackedInt64Array()
## Evicted holders fading to neutral (they still occupy their slots).
var _wc_dec := PackedInt64Array()
## Per-pass walk-material cache by pose kind, emptied at the start of
## every slot-selection pass and filled lazily: at most one factory
## lookup per kind per pass (persons + the animal kinds), and only
## for figures that may need the material (winning shader attaches
## and existing/decaying holders whose fade keeps sending params).
var _wc_materials := {}
## Set by the LOD hook; the slot selection then runs once when the LOD
## pass finishes (`on_character_lod_pass_finished`), not once per figure.
var _walk_refresh_needed := false
## Diagnostic: slot selections run (tests count LOD-pass batching with it).
var walk_refreshes := 0
## Static meshes merge per square region of this many 3D units (~600 world units).
const MERGE_REGION := 12.0
## Live gold route highlight per switch id (stem/straight/branch meshes
## outside the static merge), driven by the junction's blade position.
## Built on a rebuild; a changed route only reweights these meshes in
## sync(), never the rebuild signature.
var _switch_routes: Dictionary = {}
## Gold of the selected route in 3D light (the 2D gold band of
## rail_junction.gd, a touch warmer for the lit material), how far it
## reaches along each port (the 2D reach, the stem half of it), and
## how far the small live meshes stay visible.
const SWITCH_ROUTE_GOLD := Color("e8b73c")
const SWITCH_ROUTE_REACH := 110.0
const SWITCH_ROUTE_RANGE := 48.0
## Shared junction sign meshes by kind and season (sign_models.gd).
var _sign_meshes: Dictionary = {}
## Shared traffic light meshes and materials (traffic_light_models.gd), the
## live lens rig of the current build, and the aspect revision it shows.
## Live aspect state stays out of the rebuild signature; sync() rewrites the
## lens instances only when the revision moved.
var _traffic_light_meshes: Dictionary = {}
var _traffic_light_rig: Dictionary = {}
var _synced_traffic_light_revision := -1
## Shared railway signal meshes (rail_signal_models.gd) and the live
## arm/lamp rig of the current build. Live aspects stay out of the
## rebuild signature; sync() eases the arms every frame.
var _rail_signal_meshes: Dictionary = {}
var _rail_signal_rig: Dictionary = {}
var service_bay_pad: MeshInstance3D
## The vehicle the child drove in the last sync (0: none), and the pooled puffs
## behind it, made for the first soft ground (see _sync_puffs).
var _driven_id := 0
var puffs: MultiMeshInstance3D
var _puff_at := PackedVector3Array()
var _puff_age := PackedFloat32Array()  # From 0 to 1; 1 is gone.
var _puff_next := 0
var _puff_side := 1.0
var _puff_gap := 0.0
var _puff_from := Vector3.ZERO
var _synced_service_bay_revision := -1
## Tyre tracks of the driven vehicle; kept over rebuilds, like their samples.
var drive_ribbon := DriveTrackRibbon.new()
var _drive_crops := DriveCrops.new()
## The piles it runs through; kept over rebuilds as well.
var drive_piles := DrivePileBatch.new()
var lift_guide := LiftGuide.new()
var vehicle_mud := VehicleMud.new()
var wash_foam := WashFoam.new()
var _washed: Array[State.VehiclePose] = []


static func point(p: Vector2, height := 0.0) -> Vector3:
	return Vector3(p.x * SCALE, height, p.y * SCALE)


func _ready() -> void:
	add_child(static_root)
	add_child(vehicle_root)
	add_child(payload_root)
	add_child(boat_root)
	add_child(_crate_wish_root)
	add_child(drive_ribbon)
	add_child(drive_piles)
	add_child(lift_guide)
	add_child(wash_foam)
	_horizon_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_horizon_ring)
	astronomical_sky = AstronomicalSky.new()
	astronomical_sky.state = sky_state
	add_child(astronomical_sky)
	sky_state = astronomical_sky.state
	var env := WorldEnvironment.new()
	var settings := environment
	settings.background_mode = Environment.BG_SKY
	settings.sky = Sky.new()
	settings.sky.sky_material = _sky_material
	# Lighting uses the flat ambient colour; skip the sky reflection pass.
	settings.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	settings.background_color = Color("dcebf0")
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color("b9c9e6")
	settings.ambient_light_energy = 0.41
	env.environment = settings
	add_child(env)
	sun.rotation_degrees = Vector3(-55, -35, 0)
	sun.light_color = Color("ffeccc")
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	sun.shadow_enabled = shadows_enabled
	refresh_sun()
	sun.directional_shadow_max_distance = 45 if compact_shadows else 100
	if compact_shadows: sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(sun)
	camera.near = 0.05
	camera.far = 250
	camera.fov = 65
	add_child(camera)
	camera.make_current()
	chimney_smoke.build(self, DETAIL_RANGE)


## `tinted` materials multiply their colour with the per-instance colour of a
## MultiMesh (sRGB), so one material and one draw call serve every colour.
func material(color: Color, closed := false, tinted := false) -> StandardMaterial3D:
	var culled := closed and closed_primitive_culling
	var key := color.to_html() + (":closed" if culled else "") + (":matte" if matte_lighting else "") + (":tinted" if tinted else "")
	if not _materials.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.vertex_color_use_as_albedo = tinted
		mat.vertex_color_is_srgb = tinted
		mat.roughness = 0.95
		mat.metallic_specular = 0.15
		if matte_lighting: mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		mat.cull_mode = BaseMaterial3D.CULL_BACK if culled else BaseMaterial3D.CULL_DISABLED
		if shadow_compatibility: ShadowCompatibility.configure_opaque(mat)
		_materials[key] = mat
	return _materials[key]


func detail_material(gravel := false) -> StandardMaterial3D:
	if gravel:
		if _ballast_material == null or _ballast_style != options.gravel_style:
			_ballast_style = options.gravel_style
			_ballast_material = detail_material().duplicate()
			_ballast_material.albedo_texture = SurfaceDetails.GRAVEL if _ballast_style == 0 else SurfaceDetails.GRAVEL_COARSE
			# Its texture coordinates run far outside 0..1: the texture must tile (also on the copy the lamp light makes).
			_ballast_material.set_meta("tiled", true)
		return _ballast_material
	if _detail_material == null:
		_detail_material = material(Color.WHITE, false, true).duplicate()
		_detail_material.albedo_texture = SurfaceDetails.ATLAS
		_detail_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return _detail_material


## Marks a wall box for painted-in shading and gives it vertices to carry it.
func paint_walls(node: MeshInstance3D, foot := 0.2, eaves := 0.1) -> MeshInstance3D:
	node.mesh.subdivide_height = 5
	node.set_meta("bake_ao", Vector2(foot, eaves))
	return node


## A Christmas decoration is its own node in the static world: merging would lose its
## distance detail, and it is hidden far away with the other small details.
func add_christmas_decor(mesh: Mesh, at: Transform3D) -> MeshInstance3D:
	var node := _add_detail_node(mesh, at)
	node.set_meta("christmas", true)
	return node


## A small shared model that is not merged into the static chunks and hides beyond `detail_range`.
func _add_detail_node(mesh: Mesh, at: Transform3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.transform = at
	node.set_meta("unmerged", true)
	node.set_meta("distance_detail", true)
	node.visibility_range_end = detail_range
	static_root.add_child(node)
	return node


## A Christmas snowman stands on its own node, so a tap can lean it (see `wobble_snowman`).
func add_snowman(at: Transform3D) -> void:
	add_christmas_decor(ChristmasModels.snowman(), at).set_meta("snowman", true)


## A snowman the child built, in the season's shape (standing, melted or only the hat and carrot). Only the
## standing one leans when tapped; it does not depend on the Christmas mode.
func add_built_snowman(mesh: Mesh, at: Transform3D, standing: bool) -> void:
	var node := _add_detail_node(mesh, at)
	if standing: node.set_meta("snowman", true)


## The snowman a ray from the camera passes near its body, or null. Its body is a column
## about 0.9 units tall above its feet. A built snowman wins over the Christmas
## one when the ray passes both, as in 2D, whatever the node order.
func snowman_at(origin: Vector3, direction: Vector3) -> Node3D:
	var christmas: Node3D = null
	for node in static_root.get_children():
		if not node.has_meta("snowman") or not node.visible: continue
		var offset: Vector3 = node.global_position + Vector3(0, 0.45, 0) - origin
		var along := offset.dot(direction)
		if along <= 0.0 or (offset - direction * along).length() > 0.3: continue
		if node.has_meta("christmas"): christmas = christmas if christmas != null else node
		else: return node
	return christmas


## Leans a snowman round its feet once. The tilt is live state, not part of a rebuild.
func wobble_snowman(node: Node3D) -> void:
	var tween := node.create_tween()
	tween.tween_method(func(t: float) -> void: node.rotation.z = sin(t * TAU * 2.0) * (1.0 - t) * 0.1, 0.0, 1.0, 1.1)


## The live part of the chimney and locomotive smoke: called every frame by the 3D controller.
## Occupied house chimneys come from Christmas mode (`all_seasons` for benchmarks);
## locomotives puff year-round when a styled smoke variant is active.
func update_live(delta: float, paused: bool) -> void:
	_smoke_chimneys.clear()
	_smoke_locomotives.clear()
	if source != null:
		# The experiment's `all_seasons` shows the smoke of occupied houses in every season (renders and benchmarks only).
		if christmas or SmokeVariants.all_seasons:
			for chimney in source.read_chimneys():
				if chimney_tops.has(chimney.key): _smoke_chimneys.append({"key": chimney.key, "at": chimney_tops[chimney.key]})
		if SmokeVariants.is_variant():
			for loco in source.read_locomotives():
				if models.has(loco.key):
					_smoke_locomotives.append({"key": loco.key, "at": models[loco.key].transform * Vector3(0.4, 1.31, 0.0), "speed": loco.speed})
	chimney_smoke.update(delta, _smoke_chimneys, paused, camera.global_position, _smoke_locomotives)


func box(parent: Node3D, size: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.material_override = material(color)
	node.position = at
	parent.add_child(node)
	return node


func cylinder(parent: Node3D, radius: float, height: float, at: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	node.mesh = mesh
	node.material_override = material(color)
	node.position = at
	parent.add_child(node)
	return node


## `cold` forces a build with no cached scenery regions (benchmarks). An external
## clear of the region cache is treated the same way once, so the existing
## benchmark stays honest without knowing about the infrastructure cache.
func rebuild(state: State, cold := false) -> void:
	# A build in slices must not be restarted or synced while half done.
	if build_running: return
	build_running = true
	var started := _ticks()
	var world_changed: bool = source != state or state.generation != _built_generation
	if source != state:
		if source != null and source.edited.is_connected(_on_edited): source.edited.disconnect(_on_edited)
		source = state
		source.edited.connect(_on_edited)
	_built_generation = state.generation
	if world_changed:
		end_wish_warm()
		_ground_target = Rect2()
		model_lod.release_world_cache()
		if _person_walk != null:
			_release_held_walk_instances()
			_person_walk.clear()
		_walk_active_count = 0
		for model in payloads.values():
			if is_instance_valid(model): model.queue_free()
		payloads.clear()
		_payload_looks.clear()
		_payload_styles.clear()
		_payload_owners.clear()
		_payload_keys.clear()
		_payload_pose_pool.clear()
		_payload_pose_buf.clear()
		_payload_records.clear()
		_live_payload_ids.clear()
		_live_payload_poses.clear()
	_geometry_dirty = false
	model_lod.configure(self)
	model_lod.clear()
	model_lod.next_update = 0
	if _models_lod != model_lod_enabled:
		for model in models.values(): model.queue_free()
		models.clear()
		_models_lod = model_lod_enabled
	_pose_keys.clear()
	_payload_keys.clear()
	for rec in _payload_records.values():
		(rec as PayloadRecord).key = null
	build_phases = {}
	build_progress = 0.02
	build_progress_changed.emit(build_progress)
	ground_shadows_deferred = false
	_phase_started = started
	_slice_started = started
	_build_waited = 0
	_phase_waited = 0
	longest_slice_ms = 0.0
	var geometry := source.read_geometry()
	var crossings := source.read_crossings()
	christmas = geometry.christmas
	if (season == "winter") != (geometry.season == "winter"):
		for id in models.keys():
			if models[id].get_meta("kind") in RoadKind.LONG:
				models[id].queue_free()
				models.erase(id)
	season = geometry.season
	_dress_snapshot_valid = false
	_dress_settled = -999
	_shapes_settled_dress = -999
	_shapes_settled_variant = -1
	_shapes_model_lod_id = 0
	_person_shapes_dirty = true
	_refresh_person_dress()
	_built_signature = signature(geometry, crossings, options)
	forest_index = ForestRoad.Index.new(geometry.road_forest)
	# The worker pool then has the window panes ready long before their batch is made.
	if incremental_build: _start_window_bake()
	await _phase("read")
	# A cold build (explicitly or by an external region-cache clear) must recompute
	# the shared heights too. A world that never caches a region stays warm.
	if cold or (_scenery_cache_warm and scenery._chunk_cache.is_empty()):
		scenery._chunk_cache.clear()
		infrastructure.clear_cache()
	await infrastructure.configure(self, geometry, crossings)
	await _phase("configure")
	geometry_builds += 1
	if is_instance_valid(lamp_lighting): lamp_lighting.free()
	lamp_lighting = null
	for child in static_root.get_children():
		static_root.remove_child(child)
		child.queue_free()
	field_crops.begin(self)
	_switch_routes.clear()
	_traffic_light_rig = {}
	_synced_traffic_light_revision = -1
	_rail_signal_rig = {}
	if is_instance_valid(service_bay_pad): service_bay_pad.queue_free()
	service_bay_pad = null
	_synced_service_bay_revision = -1
	# Made anew for the next soft ground, with the material of this build.
	if is_instance_valid(puffs): puffs.queue_free()
	puffs = null
	_puff_age.fill(1.0)
	_puff_gap = 0.0
	_puff_from = Vector3.ZERO
	# A kept model may still have its live wheels: its id stays, so that the next sync
	# puts the wheels away when the drive ended during this build.
	if not models.has(_driven_id): _driven_id = 0
	_clear_crate_wishes()
	_glint_arrays.clear()
	_glint_instance = null
	var paths: Array = []
	var elevations: Array = []
	var first := true
	for track in geometry.tracks:
		var points := PackedVector2Array()
		var heights := PackedFloat32Array()
		var steps := Infrastructure.rail_steps(track.length())
		for i in steps + 1:
			var p: Vector2 = track.sample(track.length() * i / steps).origin
			points.append(p)
			heights.append(infrastructure.rail_height(track.id, track.length() * i / steps))
			if first:
				bounds = Rect2(p, Vector2.ONE)
				first = false
			else: bounds = bounds.expand(p)
		paths.append(points)
		elevations.append(heights)
		# Vehicles and ties read these heights instead of resampling the rail.
		infrastructure.seed_profile(true, track.id, heights, track.length(), track.closed)
	if first: bounds = Rect2(0, 0, 1280, 720)
	await _phase("rail_profiles")
	for path in geometry.roads:
		for p in path: bounds = bounds.expand(p)
	bounds = scenery.extend_bounds(bounds, geometry)
	var ground := bounds.grow(500)
	# A thin plate: its edge must not read as the rim of a table. It casts no
	# shadow, or it would shade the lit ring around it.
	var ground_plate := box(static_root, Vector3(ground.size.x * SCALE, 0.03, ground.size.y * SCALE), point(ground.get_center(), -0.035), Palette.ground(geometry.season))
	ground_plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ground_plate = ground
	_ground_color = Palette.ground(geometry.season)
	_build_horizon()
	var ties: Array[Transform3D] = []
	var beds := SurfaceTool.new()
	var rails := SurfaceTool.new()
	beds.begin(Mesh.PRIMITIVE_TRIANGLES)
	rails.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in paths.size():
		bed_strip(beds, paths[i], 19 * SCALE, RAIL_BED_HEIGHT, elevations[i])
		for side in [-1, 1]: rail_strip(rails, paths[i], 1.7 * SCALE, RAIL_HEAD_HEIGHT, side * 9 * SCALE, elevations[i])
	await _phase("rail_strips")
	for t in geometry.tracks.size():
		# Same frame as pose_frame(), from the profile sampled above.
		var track = geometry.tracks[t]
		var length: float = track.length()
		var heights: PackedFloat32Array = elevations[t]
		var offset := 0.0
		while offset < length:
			var at: Transform2D = track.sample(offset)
			var direction := Vector2.from_angle(at.get_rotation())
			var slope := (_profile_height(heights, length, track.closed, offset + 8) - _profile_height(heights, length, track.closed, offset - 8)) / (16 * SCALE)
			var forward := Vector3(direction.x, slope, direction.y).normalized()
			var across := forward.cross(Vector3.UP).normalized()
			ties.append(Transform3D(Basis(forward, across.cross(forward).normalized(), across), point(at.origin, _profile_height(heights, length, track.closed, offset) + 0.07)))
			offset += 20
	await _phase("rail_ties")
	if not paths.is_empty():
		if textured_details:
			var bed := MeshInstance3D.new()
			bed.mesh = beds.commit()
			bed.material_override = material(Color("c5bba0"))
			SurfaceDetails.apply(bed, detail_material(true), "gravel", options.gravel_style)
			bed.set_meta("unmerged", true)
			bed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			static_root.add_child(bed)
		else: _surface(beds, Color("c5bba0"))
		_surface(rails, Color("656965"))
	_batch_boxes(ties, Vector3(0.09, 0.09, 0.64), Color("947455"))
	await _phase("rails")
	if not geometry.roads.is_empty():
		var roads := SurfaceTool.new()
		roads.begin(Mesh.PRIMITIVE_TRIANGLES)
		var shoulders := SurfaceTool.new()
		shoulders.begin(Mesh.PRIMITIVE_TRIANGLES)
		for id in infrastructure.road_curves.size():
			await yield_if_due()
			var curve: Curve2D = infrastructure.road_curves[id]
			var length := curve.get_baked_length()
			var closed := curve.get_point_position(0).is_equal_approx(curve.get_point_position(curve.point_count - 1))
			# The cached vehicle profile stays uniform; tight crossings use
			# road_height() exactly. The rendered strip gets explicit breaks.
			var steps := maxi(1, ceili(length / 10))
			var seed_heights := PackedFloat32Array()
			for i in steps + 1: seed_heights.append(infrastructure.road_height(id, length * i / steps))
			infrastructure.seed_profile(false, id, seed_heights, length, closed)
			var line := infrastructure.road_polyline(id)
			_road_strip(roads, line.points, 28 * SCALE, ROAD_ASPHALT_HEIGHT, line.heights)
			if options.road_style > 0: _shoulder_strip(shoulders, line.points, line.heights, id)
		_surface(roads, Color("858c88"))
		if options.road_style > 0:
			var winter := geometry.season == "winter"
			_surface(shoulders, _ground_color.lerp(Color("c9d0cf") if winter else Color("bfae82"), 0.5).darkened(0.03))
		await _forest_roads(geometry)
	await _phase("roads")
	if not geometry.walkways.is_empty(): await _walkway_surface(geometry)
	if not geometry.walkway_road_crossings.is_empty() or not geometry.walkway_rail_crossings.is_empty() or not geometry.walkway_footbridges.is_empty():
		_walkway_crossing_surfaces(geometry)
	await _phase("walkways")
	for station in geometry.stations:
		await yield_if_due()
		var building := Node3D.new()
		static_root.add_child(building)
		building.position = point(station.transform.origin)
		building.rotation.y = -station.transform.get_rotation()
		var width := 1.7 if station.small else 2.5
		var platform: Rect2 = State.Station.SMALL_PLATFORM if station.small else State.Station.PLATFORM
		box(building, Vector3(platform.size.x * SCALE, 0.12, platform.size.y * SCALE), Vector3(platform.get_center().x * SCALE, 0.08, platform.get_center().y * SCALE), Color("d8c9a7"))
		paint_walls(box(building, Vector3(width, 1.25, 1.15), Vector3(0, 0.7, -2.1), Color("f0dab2")))
		box(building, Vector3(width + 0.18, 0.18, 1.35), Vector3(0, 1.4, -2.1), Color("edf0e8") if geometry.season == "winter" else Color("c96948"))
		for x in [-0.5, 0.5]: box(building, Vector3(0.35, 0.4, 0.025), Vector3(x, 0.8, -1.51), Color("78aebc"))
		if station.flag >= 0:
			var corner := -width * 0.5 + 0.1
			box(building, Vector3(0.04, 0.7, 0.04), Vector3(corner, 1.85, -2.1), Color("66594b"))
			box(building, Vector3(0.34, 0.2, 0.03), Vector3(corner + 0.19, 2.1, -2.1), StationFlags.color(station.flag))
		pack_meshes(building)
		if christmas:
			# A warm string along the front of the roof and a decorated spruce beside the building.
			add_christmas_decor(ChristmasModels.garland(Vector3(-width * 0.5 + 0.1, 1.45, -1.4), Vector3(width * 0.5 - 0.1, 1.45, -1.4), 0.05, int(width * 6.0), null, geometry.evening), building.transform)
			var spruce_at := Vector3(-width * 0.5 - 0.7, 0, -1.9) if not station.small else Vector3(width * 0.5 + 0.6, 0, -1.6)
			var spruce_height := 1.16 if not station.small else 0.9
			add_christmas_decor(ChristmasModels.spruce(spruce_height, 21 + station.flag, geometry.evening), building.transform * Transform3D(Basis.IDENTITY, spruce_at))
	await _phase("stations")
	await scenery.build(self, geometry)
	_scenery_cache_warm = not scenery._chunk_cache.is_empty()
	await _phase("scenery")
	await infrastructure.build()
	await _phase("infrastructure")
	await _road_markings(geometry)
	await yield_if_due()
	if not geometry.road_sign_marks.is_empty(): SignModels.build(static_root, geometry.road_sign_marks, geometry.season == "winter", vertex_material(), _sign_meshes, infrastructure)
	await yield_if_due()
	if not geometry.traffic_light_marks.is_empty():
		_traffic_light_rig = TrafficLightModels.build(static_root, geometry.traffic_light_marks, geometry.season == "winter", vertex_material(), _traffic_light_meshes, model_lod_enabled, infrastructure)
		_sync_traffic_lights(true)
	if not geometry.rail_signal_marks.is_empty():
		_rail_signal_rig = RailSignalModels.build(static_root, geometry.rail_signal_marks, geometry.season == "winter", vertex_material(), _rail_signal_meshes, model_lod_enabled, infrastructure)
		_sync_rail_signals(true)
	_sync_crate_wishes(true)
	await _phase("markings")
	for junction in geometry.switches:
		_build_switch_route(junction)
	_flush_surfaces()
	await yield_if_due()
	await _merge_static()
	await _phase("merge")
	if incremental_build: _poll_window_bake()
	_build_window_batch()
	await yield_if_due()
	_build_glint_mesh()
	await yield_if_due()
	var lamps: Array = []
	for feature in geometry.features:
		if feature.kind == "lamp": lamps.append({"position": feature.transform.origin, "outward": -feature.transform.x.normalized(), "height": 0.0})
	if not lamps.is_empty():
		lamp_lighting = preload("res://scripts/view3d/lamp_lighting.gd").new()
		add_child(lamp_lighting)
		lamp_lighting.hybrid = true
		await lamp_lighting.configure(self, lamps, 4)
		await _phase("lamps")
	if model_lod_enabled:
		for pose in source.read_vehicles():
			if pose.kind not in ["car", "wagon", "bus", RoadKind.TRUCK]: continue
			for lod in 3:
				model_lod.mesh(pose.kind, pose.color, lod)
				await yield_if_due()
			if pose.kind == "bus":
				# Prewarm open-door templates for live buses so the first LOD 2->1
				# switch while doors are open never stalls inside ModelLOD._head.
				for lod in 2:
					model_lod.bus_open_mesh(pose.color, lod)
					await yield_if_due()
					for side in [-1.0, 1.0]:
						model_lod.bus_door_leaf_mesh(pose.color, lod, side)
						await yield_if_due()
		await _phase("lod_templates")
		for pose in source.read_payloads():
			if pose.kind not in ["person", "snowman"] and pose.kind not in ANIMAL_KINDS: continue
			# A person with a live node keeps showing it until the sliced
			# preparation of the (possibly new) dress finishes in
			# _sync_payloads. Prewarming its templates here would build every
			# LOD synchronously inside this rebuild and bypass that slicing.
			# Without a live node (cold start, new figure) prewarm as before.
			if pose.kind == "person" and payloads.has(pose.id): continue
			for lod in 3:
				model_lod.mesh(pose.kind, pose.color, lod, pose.look if pose.kind == "person" else 0)
				await yield_if_due()
		await _phase("character_templates")
	await yield_if_due(LONG_STEP_USEC)
	if ground_shadows_deferred:
		ground_shadows_deferred = false
		ground_shadows.build_later(self)
	# This build stays the only owner up to its end: an edit made meanwhile waits in
	# _geometry_dirty, and a sync() from outside would put away what is being warmed up.
	_sync_live(0.0)
	await yield_if_due()
	if source.drive_tracks != null: drive_ribbon.warm_up(season)
	if source.drive_piles != null: drive_piles.warm_up(season, vertex_material())
	await yield_if_due()
	lift_guide.warm_up()
	wash_foam.warm_up(self, vehicle_mud.material(1, false, season == "winter", 0.4, false, source.day_phase if source != null else "day"))
	_warm_wish_cloud()
	await _phase("sync")
	last_build_wall_ms = (_ticks() - started) / 1000.0
	last_build_ms = last_build_wall_ms - _build_waited / 1000.0
	build_running = false


## The clock of a build and its slices, in us; a test can put its own in.
func _ticks() -> int:
	return Time.get_ticks_usec()


## Closes a phase with its own work in ms; frames it waited for are left out.
func _phase(name: String) -> void:
	build_phases[name] = (_ticks() - _phase_started - (_build_waited - _phase_waited)) / 1000.0
	if _PHASE_PROGRESS.has(name):
		var target := float(_PHASE_PROGRESS[name])
		if target > build_progress:
			build_progress = target
			build_progress_changed.emit(build_progress)
	await yield_if_due()
	_phase_started = _ticks()
	_phase_waited = _build_waited


## Set while the first build runs under the "preparing" notice: the build then
## hands the thread back to the next frame whenever its slice has used up
## slice_usec, instead of blocking the picture for the whole build. A caller that
## does not await still gets a complete, synchronous build. Every helper that awaits
## yield_if_due() keeps that promise, also when a test calls it on its own.
var incremental_build := false
## True from the start of a rebuild until its last warm-up; only that rebuild clears it.
var build_running := false
## Longest stretch of build work between two frames, in ms.
var longest_slice_ms := 0.0
var _slice_started := 0
## Time a build in slices spent waiting for the next frame, in us: all of it, and what
## of it had passed when the current phase began.
var _build_waited := 0
var _phase_waited := 0
var slice_usec := 14000
## A slice this far gone does not take on a long indivisible step any more.
const LONG_STEP_USEC := 3000


## `spent` is how much of the slice must be used up; a smaller one than the whole slice
## gives a longer step that cannot be divided (nearly) a frame of its own.
func yield_if_due(spent := slice_usec) -> void:
	if not incremental_build: return
	var now := _ticks()
	if now - _slice_started < spent: return
	longest_slice_ms = maxf(longest_slice_ms, (now - _slice_started) / 1000.0)
	await get_tree().process_frame
	_slice_started = _ticks()
	_build_waited += _slice_started - now


## One flat triangulated footpath surface. Each stroke becomes a round-capped
## ribbon, all ribbons are unioned, and the union is clipped by the ground road
## shoulder and the rail bed that lie above it. The result is one mesh at one
## height, so crossing strokes, a stroke over itself and the road edge cannot
## z-fight; lamps, shadows, wheels, the terminal, the depot and the ties keep
## their original heights.
func _walkway_surface(geometry: State.Geometry) -> void:
	var polygons: Array = await _walkway_polygons(geometry)
	if polygons.is_empty(): return
	var footpaths := SurfaceTool.new()
	footpaths.begin(Mesh.PRIMITIVE_TRIANGLES)
	for polygon in polygons:
		await yield_if_due()
		var indices := Geometry2D.triangulate_polygon(polygon)
		for index in indices:
			footpaths.set_normal(Vector3.UP)
			footpaths.add_vertex(point(polygon[index], WALKWAY_HEIGHT))
	_surface(footpaths, Color("f0f3ee") if geometry.season == "winter" else Color("dccfae"))


## Derived crossing pictures: white zebra bars, timber boards over the rails and
## a low plank bridge over a stream. Each family is one merged static surface;
## posts and handrails share small MultiMesh batches.
func _walkway_crossing_surfaces(geometry: State.Geometry) -> void:
	var winter := geometry.season == "winter"
	var zebra := SurfaceTool.new()
	zebra.begin(Mesh.PRIMITIVE_TRIANGLES)
	for crossing in geometry.walkway_road_crossings:
		var road: int = crossing.road
		if road < 0 or road >= infrastructure.road_curves.size(): continue
		var curve: Curve2D = infrastructure.road_curves[road]
		var at: float = clampf(crossing.offset, 0.0, curve.get_baked_length())
		var lift: float = infrastructure.road_height(road, at)
		# Only flat asphalt carries a zebra; a raised bridge deck does not.
		if lift > Walkways.Crossings.ZEBRA_MAX_LIFT: continue
		var frame := curve.sample_baked_with_rotation(at)
		var axis := frame.x.normalized()
		var normal := axis.orthogonal()
		var shift: float = crossing.get("shift", 0.0)
		var half_along: float = crossing.half
		var stripe := Walkways.Crossings.ZEBRA_STRIPE
		var gap := Walkways.Crossings.ZEBRA_GAP
		var span := Walkways.Crossings.ZEBRA_SPAN
		for i in Walkways.Crossings.ZEBRA_COUNT:
			var across: float = i * (stripe + gap) - span * 0.5
			var center: Vector2 = crossing.point + normal * across + axis * (across * shift)
			var a: Vector2 = center - axis * half_along
			var b: Vector2 = center + axis * half_along
			_flat_quad(zebra, a + normal * stripe * 0.5, b + normal * stripe * 0.5, b - normal * stripe * 0.5, a - normal * stripe * 0.5, Walkways.ZEBRA_HEIGHT + lift)
	if not geometry.walkway_road_crossings.is_empty():
		_crossing_surface(zebra, Color("e7edee") if winter else Color("f4f1e4"), "zebra")
	var boards := SurfaceTool.new()
	boards.begin(Mesh.PRIMITIVE_TRIANGLES)
	for crossing in geometry.walkway_rail_crossings:
		# A raised rail is on a bridge ramp; there are no boards there.
		if crossing.track == null or not is_instance_valid(crossing.track): continue
		var track_id: int = crossing.track.get_instance_id()
		if not infrastructure.tracks.has(track_id): continue
		if infrastructure.rail_height(track_id, crossing.track_offset) >= 0.04: continue
		var axis: Vector2 = crossing.axis
		var across := axis.orthogonal()
		var half: float = crossing.half
		var shift: float = crossing.shift
		var at: float = -crossing.deck_half
		while at < crossing.deck_half - 0.5:
			var width := minf(2.0, crossing.deck_half - at)
			var s0 := at
			var s1 := at + width * 2.0
			var near: Vector2 = crossing.point + across * s0 + axis * (s0 * shift)
			var far: Vector2 = crossing.point + across * s1 + axis * (s1 * shift)
			_flat_quad(boards, near + axis * half, far + axis * half,
				far - axis * half, near - axis * half, Walkways.RAIL_PLANK_HEIGHT)
			at += 5.2
	if not geometry.walkway_rail_crossings.is_empty():
		_crossing_surface(boards, Color("cfd9d8") if winter else Color("a9815a"), "boards")
	_footbridge_surfaces(geometry.walkway_footbridges, winter)


## One merged mesh of a crossing family, kept as its own static node so the 3D
## build can be checked and the layer stays one draw call.
func _crossing_surface(surface: SurfaceTool, color: Color, kind: String) -> void:
	var arrays := surface.commit_to_arrays()
	if arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX] == null: return
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if vertices.is_empty(): return
	if arrays[Mesh.ARRAY_NORMAL] == null:
		var up := PackedVector3Array()
		up.resize(vertices.size())
		up.fill(Vector3.UP)
		arrays[Mesh.ARRAY_NORMAL] = up
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material(color)
	node.set_meta("walkway_crossing", kind)
	node.set_meta("unmerged", true)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	static_root.add_child(node)


## One horizontal quad with its normal up. The winding matches the rest of the
## flat ground meshes, where a cross product pointing down is the front face.
static func _flat_quad(surface: SurfaceTool, a: Vector2, b: Vector2, c: Vector2, d: Vector2, height: float) -> void:
	var corners := [point(a, height), point(b, height), point(c, height), point(d, height)]
	var normal: Vector3 = (corners[1] - corners[0]).cross(corners[2] - corners[0])
	var order := [0, 1, 2, 0, 2, 3]
	if normal.y > 0.0: order = [0, 2, 1, 0, 3, 2]
	for index in order:
		surface.set_normal(Vector3.UP)
		surface.add_vertex(corners[index])


## A raised plank walkway: deck planks follow the path and rise over the water,
## slim posts and a handrail stand on both sides. In winter the deck is pale and
## the posts wear snow caps.
func _footbridge_surfaces(bridges: Array, winter: bool) -> void:
	if bridges.is_empty(): return
	var deck := SurfaceTool.new()
	deck.begin(Mesh.PRIMITIVE_TRIANGLES)
	var handrails: Array[Transform3D] = []
	var stringers: Array[Transform3D] = []
	var posts: Array[Transform3D] = []
	var caps: Array[Transform3D] = []
	for bridge in bridges:
		var points: PackedVector2Array = bridge.points
		var heights: PackedFloat32Array = bridge.heights
		if points.size() < 2 or heights.size() != points.size(): continue
		var half: float = bridge.width * 0.5
		var plank := 4.2
		var walked_to := 0.0
		var next_post := 0.0
		for i in points.size() - 1:
			var a: Vector2 = points[i]
			var b: Vector2 = points[i + 1]
			var span := a.distance_to(b)
			if span < 0.01: continue
			var direction := (b - a) / span
			var side := direction.orthogonal()
			var walked := 0.0
			while walked < span - 0.05:
				var length := minf(plank, span - walked)
				var from := a + direction * walked
				var to := a + direction * minf(span, walked + length)
				var ha: float = lerpf(heights[i], heights[i + 1], walked / span)
				var hb: float = lerpf(heights[i], heights[i + 1], minf(1.0, (walked + length) / span))
				var first := point(from, ha)
				var second := point(to, hb)
				var across := Vector3(side.x, 0, side.y) * half * SCALE
				var corners := [first - across, second - across, second + across, first + across]
				var normal: Vector3 = (corners[1] - corners[0]).cross(corners[2] - corners[0])
				var order := [0, 1, 2, 0, 2, 3]
				if normal.y > 0.0: order = [0, 2, 1, 0, 3, 2]
				for index in order:
					deck.set_normal(Vector3.UP)
					deck.add_vertex(corners[index])
				walked += plank + 0.8
			# Posts follow the whole bridge, not every short sample segment.
			while next_post < walked_to + span:
				var t := (next_post - walked_to) / span
				var center: Vector2 = a.lerp(b, t)
				var h: float = lerpf(heights[i], heights[i + 1], t)
				for side_sign in [-1.0, 1.0]:
					posts.append(Transform3D(Basis.IDENTITY, point(center + side * side_sign * (half - 1.2), h + 0.09)))
					if winter: caps.append(Transform3D(Basis.IDENTITY, point(center + side * side_sign * (half - 1.2), h + 0.185)))
				next_post += 22.0
			walked_to += span
			if span > 0.1:
				var underside: float = BridgeProfile.DECK_BEAM.walk
				for edge in [-1.0, 1.0]:
					var bank_side: Vector2 = side * edge * (half - 2.5)
					var sa := point(a + bank_side, heights[i] - underside * 0.5)
					var sb := point(b + bank_side, heights[i + 1] - underside * 0.5)
					var timber := _beam_between(sa, sb)
					timber.basis.y = timber.basis.y.normalized() * underside
					timber.basis.z = timber.basis.z.normalized() * 0.045
					stringers.append(timber)
				var from3 := point(a + side * (half - 1.2), heights[i] + 0.17)
				var to3 := point(b + side * (half - 1.2), heights[i + 1] + 0.17)
				handrails.append(_beam_between(from3, to3))
				from3 = point(a - side * (half - 1.2), heights[i] + 0.17)
				to3 = point(b - side * (half - 1.2), heights[i + 1] + 0.17)
				handrails.append(_beam_between(from3, to3))
	_crossing_surface(deck, Color("e3e9e6") if winter else Color("c09662"), "footbridge")
	_batch_boxes(stringers, Vector3.ONE, Color("9c7750"))
	var post_mesh := _batch_boxes(posts, Vector3(0.045, 0.18, 0.045), Color("9c7750"))
	if post_mesh != null: post_mesh.set_meta("walkway_crossing_posts", true)
	var rail_mesh := _batch_boxes(handrails, Vector3.ONE, Color("b08a5d"))
	if rail_mesh != null: rail_mesh.set_meta("walkway_crossing_handrails", true)
	if winter:
		var cap_mesh := _batch_boxes(caps, Vector3(0.075, 0.025, 0.075), Color("f1f5f3"))
		if cap_mesh != null: cap_mesh.set_meta("walkway_crossing_snow", true)


## A unit box scaled between two 3D points, so a handrail follows the ramp.
static func _beam_between(a: Vector3, b: Vector3) -> Transform3D:
	var x := b - a
	var length := x.length()
	if length < 0.0001: return Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.0001), a)
	x /= length
	var z := x.cross(Vector3.UP)
	if z.length_squared() < 0.000001: z = Vector3.FORWARD
	z = z.normalized()
	var y := z.cross(x).normalized()
	return Transform3D(Basis(x * length, y * 0.04, z * 0.04), (a + b) * 0.5)


func _walkway_polygons(geometry: State.Geometry) -> Array:
	var ribbons: Array = []
	for path in geometry.walkways:
		if path.size() < 2: continue
		for part in Geometry2D.offset_polyline(path, Walkways.WIDTH * 0.5, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND):
			if part is PackedVector2Array and part.size() >= 3: ribbons.append(part)
	if ribbons.is_empty(): return []
	await yield_if_due()
	var polygons: Array = await _union_polygons(_filled_polygons(ribbons))
	await yield_if_due()
	var covers: Array = await _walkway_covers(geometry)
	var cut: Array = []
	for polygon in polygons:
		var pieces: Array = [polygon]
		for cover in covers:
			await yield_if_due()
			var next: Array = []
			for piece in pieces:
				if not _bounds_overlap(piece, cover):
					next.append(piece)
					continue
				next.append_array(_filled_polygons(Geometry2D.clip_polygons(piece, cover)))
			pieces = next
			if pieces.is_empty(): break
		cut.append_array(pieces)
	return cut


## The ground road shoulder and the rail bed as polygons. A road on a bridge is
## left out: the path below it is visible under the raised deck.
func _walkway_covers(geometry: State.Geometry) -> Array:
	var covers: Array = []
	var cover_width := WALKWAY_ROAD_COVER if options.road_style > 0 else 28.0
	for id in infrastructure.road_curves.size():
		await yield_if_due()
		var curve: Curve2D = infrastructure.road_curves[id]
		var length := curve.get_baked_length()
		if length < 0.01: continue
		var run := PackedVector2Array()
		var at := 0.0
		while at < length:
			var point := curve.sample_baked(at)
			if infrastructure.road_height(id, at) < 0.04:
				if run.is_empty() or run[-1].distance_to(point) > 0.01: run.append(point)
			elif not run.is_empty():
				_add_walkway_cover(covers, run, cover_width, false)
				run = PackedVector2Array()
			at = minf(at + 8.0, length)
		if infrastructure.road_height(id, length) < 0.04:
			var end := curve.sample_baked(length)
			if run.is_empty() or run[-1].distance_to(end) > 0.01: run.append(end)
		_add_walkway_cover(covers, run, cover_width, false)
	for track in geometry.tracks:
		await yield_if_due()
		var curve: Curve2D = track.curve
		var length := curve.get_baked_length()
		if length < 0.01: continue
		var run := PackedVector2Array()
		var at := 0.0
		while at < length:
			var point: Vector2 = track.transform * curve.sample_baked(at)
			if infrastructure.rail_height(track.id, at) < 0.04:
				if run.is_empty() or run[-1].distance_to(point) > 0.01: run.append(point)
			elif not run.is_empty():
				_add_walkway_cover(covers, run, WALKWAY_RAIL_COVER, false)
				run = PackedVector2Array()
			at = minf(at + 8.0, length)
		if infrastructure.rail_height(track.id, length) < 0.04:
			var end: Vector2 = track.transform * curve.sample_baked(length)
			if run.is_empty() or run[-1].distance_to(end) > 0.01: run.append(end)
		_add_walkway_cover(covers, run, WALKWAY_RAIL_COVER, false)
	# The footpath soil stops at the water; a footbridge deck carries anybody
	# crossing a stream, so no brown strip shows through the water surface.
	for path in geometry.streams:
		if path.size() >= 2: _add_open_walkway_cover(covers, path, Streams.WATER_WIDTH * 0.5 + 2.0)
	for lake in geometry.lakes:
		if lake.size() >= 3: covers.append(lake)
	return covers


func _add_walkway_cover(covers: Array, points: PackedVector2Array, half_width: float, closed: bool) -> void:
	if points.size() < 2: return
	var ring := closed or points[0].distance_to(points[-1]) <= 0.01
	if ring:
		# A closed ring offset as one polygon is a filled disc plus a hole. Split
		# it into open halves so covers stay narrow strips of the actual bed.
		var loop := points.duplicate()
		if loop[0].distance_to(loop[-1]) <= 0.01: loop.remove_at(loop.size() - 1)
		if loop.size() < 3: return
		var middle := maxi(1, floori(loop.size() * 0.5))
		var first := PackedVector2Array()
		for i in range(0, mini(middle + 1, loop.size())): first.append(loop[i])
		var second := PackedVector2Array()
		for i in range(middle, loop.size()): second.append(loop[i])
		second.append(loop[0])
		_add_open_walkway_cover(covers, first, half_width, true)
		_add_open_walkway_cover(covers, second, half_width, true)
		return
	_add_open_walkway_cover(covers, points, half_width)


func _add_open_walkway_cover(covers: Array, points: PackedVector2Array, half_width: float, rounded := false) -> void:
	if points.size() < 2: return
	var end := Geometry2D.END_ROUND if rounded else Geometry2D.END_BUTT
	for part in Geometry2D.offset_polyline(points, half_width, Geometry2D.JOIN_ROUND, end):
		if part is PackedVector2Array and part.size() >= 3 and absf(_polygon_area(part)) > WALKWAY_SURFACE_EPSILON: covers.append(part)


## Pairs of footpath pieces compared between two looks at the slice.
const UNION_PAIRS := 32

## Union of simple polygons. A hole produced by a closed loop is split away with
## exclude_polygons, so every piece stays a simple polygon for triangulation.
func _union_polygons(polygons: Array) -> Array:
	var pending: Array = []
	# Beside each pending polygon its box, so that a pair far apart costs one comparison.
	var boxes: Array[Rect2] = []
	for polygon in polygons:
		if polygon is PackedVector2Array and polygon.size() >= 3:
			pending.append(polygon)
			boxes.append(_polygon_bounds(polygon))
	var result: Array = []
	var pairs := 0
	var guard := 0
	while not pending.is_empty() and guard < 16384:
		guard += 1
		var base: PackedVector2Array = pending.pop_back()
		var box: Rect2 = boxes.pop_back()
		var joined := true
		while joined and guard < 16384:
			guard += 1
			joined = false
			for i in range(pending.size() - 1, -1, -1):
				pairs += 1
				if pairs % UNION_PAIRS == 0: await yield_if_due()
				if not box.intersects(boxes[i], true): continue
				await yield_if_due()
				var other: PackedVector2Array = pending[i]
				if not _polygons_overlap(base, other): continue
				var pieces := _filled_polygons(Geometry2D.merge_polygons(base, other))
				pending.remove_at(i)
				boxes.remove_at(i)
				if pieces.is_empty(): continue
				base = pieces[0]
				box = _polygon_bounds(base)
				for k in range(1, pieces.size()):
					pending.append(pieces[k])
					boxes.append(_polygon_bounds(pieces[k]))
				joined = true
				break
		if base.size() >= 3 and absf(_polygon_area(base)) > WALKWAY_SURFACE_EPSILON: result.append(base)
	if guard >= 16384: result.append_array(pending)
	return result


func _polygons_overlap(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	for part in Geometry2D.intersect_polygons(a, b):
		if part is PackedVector2Array and part.size() >= 3 and absf(_polygon_area(part)) > WALKWAY_SURFACE_EPSILON: return true
	return false


## Filled simple polygons from a Geometry2D result: clockwise rings are outers,
## counter-clockwise rings are holes, and holes are split open before triangulation.
func _filled_polygons(rings: Array) -> Array:
	var separated := _separate_rings(rings)
	if separated.outers.is_empty(): return []
	if separated.holes.is_empty(): return separated.outers
	var result: Array = []
	for outer in separated.outers:
		var inside: Array = []
		for hole in separated.holes:
			if _bounds_overlap(outer, hole) and Geometry2D.is_point_in_polygon(hole[0], outer):
				inside.append(hole)
		if inside.is_empty(): result.append(outer)
		else: result.append_array(_split_holes(outer, inside))
	return result


func _separate_rings(rings: Array) -> Dictionary:
	var sign := 1.0
	var largest := 0.0
	for polygon in rings:
		if not polygon is PackedVector2Array or polygon.size() < 3: continue
		var area := _polygon_area(polygon)
		if absf(area) > largest:
			largest = absf(area)
			sign = signf(area)
	if largest <= WALKWAY_SURFACE_EPSILON: return {"outers": [], "holes": []}
	var outers: Array = []
	var holes: Array = []
	for polygon in rings:
		if not polygon is PackedVector2Array or polygon.size() < 3: continue
		var area := _polygon_area(polygon)
		if absf(area) <= WALKWAY_SURFACE_EPSILON: continue
		var oriented: PackedVector2Array = polygon.duplicate()
		if sign < 0.0: oriented.reverse()
		if (area > 0.0) == (sign > 0.0): outers.append(oriented)
		else: holes.append(oriented)
	return {"outers": outers, "holes": holes}


## Removes holes from `outer` by slicing across each hole with Clipper2 in C++.
## Every resulting piece is a simple polygon without holes or zero-width bridges,
## so triangulation and subsequent union/clip passes stay fast and robust.
func _split_holes(outer: PackedVector2Array, holes: Array) -> Array:
	var work: Array = [[outer, holes, false]]
	var done: Array = []
	var guard := 0
	while not work.is_empty() and guard < 256:
		guard += 1
		var item: Array = work.pop_back()
		var poly: PackedVector2Array = item[0]
		var pending_holes: Array = item[1]
		var horizontal: bool = item[2]
		if pending_holes.is_empty():
			if poly.size() >= 3 and absf(_polygon_area(poly)) > WALKWAY_SURFACE_EPSILON:
				done.append(poly)
			continue
		var hole: PackedVector2Array = pending_holes[0]
		var rest: Array = pending_holes.slice(1)
		var bounds := _polygon_bounds(poly)
		var hbounds := _polygon_bounds(hole)
		var pad := 16.0
		var boxes: Array = []
		if not horizontal and hbounds.size.x > 1e-3:
			var cut_x := hbounds.position.x + hbounds.size.x * 0.5
			var top := bounds.position.y - pad
			var bottom := bounds.end.y + pad
			boxes = [
				PackedVector2Array([Vector2(bounds.position.x - pad, top), Vector2(cut_x, top), Vector2(cut_x, bottom), Vector2(bounds.position.x - pad, bottom)]),
				PackedVector2Array([Vector2(cut_x, top), Vector2(bounds.end.x + pad, top), Vector2(bounds.end.x + pad, bottom), Vector2(cut_x, bottom)]),
			]
		else:
			var cut_y := hbounds.position.y + hbounds.size.y * 0.5
			var left := bounds.position.x - pad
			var right := bounds.end.x + pad
			boxes = [
				PackedVector2Array([Vector2(left, bounds.position.y - pad), Vector2(right, bounds.position.y - pad), Vector2(right, cut_y), Vector2(left, cut_y)]),
				PackedVector2Array([Vector2(left, cut_y), Vector2(right, cut_y), Vector2(right, bounds.end.y + pad), Vector2(left, bounds.end.y + pad)]),
			]
		for half_box in boxes:
			for half in Geometry2D.intersect_polygons(poly, half_box):
				if not half is PackedVector2Array or half.size() < 3 or absf(_polygon_area(half)) <= WALKWAY_SURFACE_EPSILON: continue
				var pieces: Array = [half]
				var next_holes: Array = []
				# Subtract the split hole (and any other hole crossing this cut) directly.
				var to_clip: Array = [hole]
				for rh in rest:
					if not _bounds_overlap(half, rh): continue
					var rh_bounds := _polygon_bounds(rh)
					var crosses_cut := (not horizontal and rh_bounds.position.x < hbounds.position.x + hbounds.size.x * 0.5 and rh_bounds.end.x > hbounds.position.x + hbounds.size.x * 0.5) or (horizontal and rh_bounds.position.y < hbounds.position.y + hbounds.size.y * 0.5 and rh_bounds.end.y > hbounds.position.y + hbounds.size.y * 0.5)
					if crosses_cut: to_clip.append(rh)
					else: next_holes.append(rh)
				var sub_outers: Array = pieces
				var sub_extra_holes: Array = []
				for cutter in to_clip:
					var clipped_outers: Array = []
					for p in sub_outers:
						if not _bounds_overlap(p, cutter):
							clipped_outers.append(p)
							continue
						var parts := _separate_rings(Geometry2D.clip_polygons(p, cutter))
						clipped_outers.append_array(parts.outers)
						sub_extra_holes.append_array(parts.holes)
					sub_outers = clipped_outers
				for sub_outer in sub_outers:
					var remaining: Array = []
					for sh in sub_extra_holes:
						if _bounds_overlap(sub_outer, sh) and Geometry2D.is_point_in_polygon(sh[0], sub_outer):
							remaining.append(sh)
					for rh in next_holes:
						if _bounds_overlap(sub_outer, rh) and Geometry2D.is_point_in_polygon(rh[0], sub_outer):
							remaining.append(rh)
					work.append([sub_outer, remaining, not horizontal if remaining.size() >= pending_holes.size() else false])
	return done


static func _polygon_bounds(polygon: PackedVector2Array) -> Rect2:
	var box := Rect2(polygon[0], Vector2.ZERO)
	for i in range(1, polygon.size()): box = box.expand(polygon[i])
	return box


static func _polygon_area(polygon: PackedVector2Array) -> float:
	var total := 0.0
	for i in polygon.size(): total += polygon[i].cross(polygon[(i + 1) % polygon.size()])
	return total * 0.5


static func _bounds_overlap(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	if a.size() < 3 or b.size() < 3: return false
	return _polygon_bounds(a).intersects(_polygon_bounds(b), true)


## Dirt laid over the road along each forest stroke, lifted into bumps by the same
## height function the vehicles ride on; three columns let it ripple across too.
func _forest_roads(geometry: State.Geometry) -> void:
	if geometry.road_forest.is_empty(): return
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var half := 29.0
	# The dirt rides the road: its height there (ramps up to a bridge) is the base.
	var bounds_of: Array[Rect2] = []
	for curve in infrastructure.road_curves:
		var box := Rect2(curve.get_point_position(0), Vector2.ZERO)
		for point in curve.get_baked_points(): box = box.expand(point)
		bounds_of.append(box.grow(64.0))
	# Roads flat along their whole length have no step to follow anywhere.
	var flat_roads: Array[bool] = []
	for id in infrastructure.road_curves.size():
		var raised := false
		for height in infrastructure.road_polyline(id).heights:
			if height > 0.0001:
				raised = true
				break
		flat_roads.append(not raised)
	for stroke in geometry.road_forest:
		var points: PackedVector2Array = stroke
		if points.size() < 2: continue
		var rows: Array = []
		var carried := 0.0
		for i in points.size() - 1:
			var a: Vector2 = points[i]
			var b: Vector2 = points[i + 1]
			var length := a.distance_to(b)
			if length < 0.01: continue
			var direction := (b - a) / length
			var side := direction.orthogonal()
			var at := carried
			while at < length:
				if rows.size() % 16 == 0: await yield_if_due()
				var center := a + direction * at
				rows.append([center, side, _road_under(center, side * half, bounds_of)])
				at += 8.0
			carried = at - length
		var last: Vector2 = points[-1]
		var tail: Vector2 = (last - points[-2]).normalized().orthogonal()
		rows.append([last, tail, _road_under(last, tail * half, bounds_of)])
		for i in range(1, rows.size()):
			if i % 16 == 0: await yield_if_due()
			# The whole step rides one road; on flat ones there is nothing to follow.
			var road: int = rows[i][2] if rows[i][2] >= 0 else rows[i - 1][2]
			var steps: Array[int] = []
			if road >= 0 and not flat_roads[road]: steps = _raised_steps(road, (rows[i - 1][0] + rows[i][0]) * 0.5)
			var facets: Array = [] if steps.is_empty() else _facets(road, steps)
			if steps.is_empty():
				_flat_dirt(vertices, normals, rows[i - 1], rows[i], half)
				continue
			for column in 2:
				var offsets := [-half, 0.0, half]
				var corners: Array[Vector2] = []
				for row in [rows[i - 1], rows[i]]:
					for offset in [offsets[column], offsets[column + 1]]: corners.append(row[0] + row[1] * offset)
				for triangle in [[0, 1, 2], [1, 3, 2]]:
					var flat := PackedVector2Array([corners[triangle[0]], corners[triangle[1]], corners[triangle[2]]])
					for entry in _on_decks(flat, road, steps, facets):
						var corner := PackedVector3Array()
						for p: Vector2 in entry[0]:
							var lift := 0.0
							if not entry[1].is_empty(): lift = _plane_height(entry[1], p)
							elif entry[2] >= 0: lift = _deck_height(road, entry[2], p)
							# Bumps fade out where the road is raised on a bridge.
							corner.append(point(p, FOREST_ROAD_HEIGHT + lift + forest_index.bump(p) * (1.0 - smoothstep(0.0, 0.05, lift))))
						for k in range(1, corner.size() - 1): _dirt_face(vertices, normals, corner[0], corner[k], corner[k + 1])
	_surface_arrays(vertices, normals, Color("e3dfd3") if geometry.season == "winter" else Color("9b8461"))


## One step of dirt on flat ground: the six corners it shares with its four triangles
## are lifted only once. A row is [middle, side, road] and gains its lifted corners here.
func _flat_dirt(vertices: PackedVector3Array, normals: PackedVector3Array, before: Array, after: Array, half: float) -> void:
	var corners := PackedVector3Array()
	for row in [before, after]:
		# The next step starts where this one ends, so a row keeps its lifted corners.
		if row.size() == 3:
			var lifted := PackedVector3Array()
			for offset in [-half, 0.0, half]:
				var p: Vector2 = row[0] + row[1] * offset
				lifted.append(point(p, FOREST_ROAD_HEIGHT + forest_index.bump(p)))
			row.append(lifted)
		corners.append_array(row[3])
	for column in 2:
		_dirt_face(vertices, normals, corners[column], corners[column + 1], corners[column + 3])
		_dirt_face(vertices, normals, corners[column + 1], corners[column + 4], corners[column + 3])


static func _dirt_face(vertices: PackedVector3Array, normals: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3) -> void:
	# Godot's front faces run clockwise seen from above, where this cross product points down.
	var normal := (b - a).cross(c - a)
	if normal.length_squared() < 1e-14: return
	normal = normal.normalized()
	vertices.append(a)
	if normal.y > 0.0:
		vertices.append(c)
		vertices.append(b)
	else:
		vertices.append(b)
		vertices.append(c)
		normal = -normal
	for i in 3: normals.append(normal)


## Map position (x, y) and height (z) at a road offset, on the asphalt's chord there.
static func _on_polyline(line: Dictionary, offset: float) -> Vector3:
	var offsets: PackedFloat32Array = line.offsets
	var points: PackedVector2Array = line.points
	var heights: PackedFloat32Array = line.heights
	var end := offsets.size() - 1
	if offset <= offsets[0]: return Vector3(points[0].x, points[0].y, heights[0])
	if offset >= offsets[end]: return Vector3(points[end].x, points[end].y, heights[end])
	var i := clampi(offsets.bsearch(offset, false) - 1, 0, end - 1)
	var t := 0.0
	if offsets[i + 1] > offsets[i]: t = clampf(inverse_lerp(offsets[i], offsets[i + 1], offset), 0.0, 1.0)
	var at := points[i].lerp(points[i + 1], t)
	return Vector3(at.x, at.y, lerpf(heights[i], heights[i + 1], t))


## The road a row of forest dirt lies on, -1 on open ground: among those its
## middle or an edge `aside` of it is on, the one nearest to the middle.
func _road_under(center: Vector2, aside: Vector2, bounds_of: Array[Rect2]) -> int:
	var found := -1
	var best := INF
	for id in infrastructure.road_curves.size():
		if not bounds_of[id].has_point(center): continue
		var curve: Curve2D = infrastructure.road_curves[id]
		var distance := curve.sample_baked(curve.get_closest_offset(center)).distance_to(center)
		if distance >= best: continue
		var on := distance < 34.0
		for p in [center - aside, center + aside]:
			if not on: on = curve.sample_baked(curve.get_closest_offset(p)).distance_to(p) < 34.0
		if not on: continue
		best = distance
		found = id
	return found


## The steps of a road's polyline that may lie under a forest step around a map
## point; none when the road is flat there, so nothing needs following.
func _raised_steps(road: int, at: Vector2) -> Array[int]:
	var line := infrastructure.road_polyline(road)
	var offsets: PackedFloat32Array = line.offsets
	var points: PackedVector2Array = line.points
	var count := offsets.size() - 1
	if count < 1: return []
	var closed := points[0].is_equal_approx(points[count])
	var near: float = infrastructure.road_curves[road].get_closest_offset(at)
	var heights: PackedFloat32Array = line.heights
	var length := offsets[count]
	var windows: Array[Vector2] = [Vector2(near - 45.0, near + 45.0)]
	# A loop's window goes on at the other end of its offsets.
	if closed:
		if length <= 90.0: windows = [Vector2(0.0, length)]
		elif near < 45.0: windows.append(Vector2(length + near - 45.0, length))
		elif near > length - 45.0: windows.append(Vector2(0.0, near + 45.0 - length))
	var result: Array[int] = []
	var raised := false
	for window in windows:
		for step in range(maxi(offsets.bsearch(window.x) - 1, 0), mini(offsets.bsearch(window.y), count)):
			if result.has(step): continue
			result.append(step)
			raised = raised or maxf(heights[step], heights[step + 1]) > 0.0001
	if not raised: result.clear()
	return result


## Height of one deck of a road's asphalt at a map point, held beyond its ends.
func _deck_height(road: int, step: int, at: Vector2) -> float:
	var line := infrastructure.road_polyline(road)
	var a: Vector2 = line.points[step]
	var along: Vector2 = line.points[step + 1] - a
	var t := clampf((at - a).dot(along) / maxf(along.length_squared(), 0.000001), 0.0, 1.0)
	return lerpf(line.heights[step], line.heights[step + 1], t)


## The asphalt of the steps of a road as `RoadSurface` builds it: their decks and
## the round joins between them, each [plan, point, grade, height at that point,
## box of the plan].
func _facets(road: int, steps: Array[int]) -> Array:
	var line := infrastructure.road_polyline(road)
	var points: PackedVector2Array = line.points
	var heights: PackedFloat32Array = line.heights
	var count := points.size() - 1
	var closed := points[0].is_equal_approx(points[count])
	var result: Array = []
	var joints: Dictionary = {}
	for k in steps:
		var along := points[k + 1] - points[k]
		if along.length_squared() <= 0.000001: continue
		result.append([RoadSurface.deck_plan(points[k], points[k + 1], 28.0), points[k],
			along * (heights[k + 1] - heights[k]) / along.length_squared(), heights[k]])
		for joint in [k, k + 1]:
			if closed: joints[joint % count] = true
			elif joint > 0 and joint < count: joints[joint] = true
	for joint: int in joints:
		var before := joint - 1 if joint > 0 else count - 1
		var plan := RoadSurface.join_plan(points[joint], points[joint] - points[before], points[joint + 1] - points[joint], 28.0)
		if not plan.is_empty(): result.append([plan, points[joint], Vector2.ZERO, heights[joint]])
	for facet in result:
		var box := Rect2(facet[0][0], Vector2.ZERO)
		for p in facet[0]: box = box.expand(p)
		facet.append(box)
	return result


static func _plane_height(facet: Array, at: Vector2) -> float:
	return facet[3] + facet[2].dot(at - facet[1])


## A map triangle in convex pieces, each [polygon, the facet it lies on, or else
## [] and the nearest step], so that what is laid on it follows the asphalt
## however obliquely it crosses: cut along the edges of the decks and joins, and
## where two of them overlap on a bend, along the line where their planes change
## places.
func _on_decks(triangle: PackedVector2Array, road: int, steps: Array[int], facets: Array) -> Array:
	var line := infrastructure.road_polyline(road)
	var points: PackedVector2Array = line.points
	var pieces: Array = [triangle]
	var box := Rect2(triangle[0], Vector2.ZERO).expand(triangle[1]).expand(triangle[2])
	var near := facets.filter(func(facet: Array) -> bool: return box.intersects(facet[4]))
	for facet in near:
		var next: Array = []
		for piece: PackedVector2Array in pieces:
			var parts := RoadSurface.split(piece, facet[0])
			if parts[0].is_empty(): next.append(piece)
			else:
				next.append(parts[0])
				next.append_array(parts[1])
		pieces = next
	var result: Array = []
	for piece: PackedVector2Array in pieces:
		var centre := _middle(piece)
		var covering := near.filter(func(facet: Array) -> bool: return Geometry2D.is_point_in_polygon(centre, facet[0]))
		var parts: Array = [piece]
		for i in covering.size():
			for j in range(i + 1, covering.size()):
				parts = _cut_by_crossover(parts, covering[i], covering[j])
		for part: PackedVector2Array in parts:
			var middle := _middle(part)
			var best: Array = []
			var top := -INF
			for facet in covering:
				var height := _plane_height(facet, middle)
				if height > top:
					top = height
					best = facet
			var step := -1
			if best.is_empty():
				# Off the asphalt: beside the nearest step.
				var nearest := INF
				for k in steps:
					var distance := middle.distance_to(Geometry2D.get_closest_point_to_segment(middle, points[k], points[k + 1]))
					if distance < nearest:
						nearest = distance
						step = k
			result.append([part, best, step])
	return result


static func _middle(piece: PackedVector2Array) -> Vector2:
	var sum := Vector2.ZERO
	for p in piece: sum += p
	return sum / piece.size()


## The pieces cut along the line where the planes of two facets are level.
static func _cut_by_crossover(pieces: Array, first: Array, second: Array) -> Array:
	var slope: Vector2 = first[2] - second[2]
	if slope.length() < 0.000001: return pieces
	var above: float = first[3] - _plane_height(second, first[1])
	var on: Vector2 = first[1] - slope * (above / slope.length_squared())
	var normal := slope.normalized()
	var result: Array = []
	for piece: PackedVector2Array in pieces:
		var high := RoadSurface.clip(piece, on, normal)
		var low := RoadSurface.clip(piece, on, -normal)
		if high.is_empty() or low.is_empty():
			result.append(piece)
		else:
			result.append(high)
			result.append(low)
	return result


## A shoulder under the asphalt, nine map units wider on each side. It lies below the road
## (so crossings and junctions hide it where roads meet), shrinks to nothing where the road
## is lifted onto a bridge or a ramp, and in style 2 breathes in width along the road. The
## width follows the position on the road, so it is the same after every rebuild.
## A stretch raised along its whole length gets no shoulder: it would only lie
## hidden just under the deck and flicker through it at a distance.
func _shoulder_strip(surface: SurfaceTool, path: PackedVector2Array, heights: PackedFloat32Array, id: int) -> void:
	var points := PackedVector3Array()
	var widths := PackedFloat32Array()
	for i in path.size():
		var h := heights[i]
		var taper := 1.0 - clampf(h / 0.04, 0.0, 1.0)
		var width := (28.0 + 9.0 * taper) * SCALE
		if options.road_style == 2 and h < 0.04:
			var at := 10.0 * i
			width += (sin(at * 0.045 + id * 1.7) * 3.0 + sin(at * 0.11 + id * 0.9) * 1.8) * SCALE * taper
		points.append(point(path[i], ROAD_SHOULDER_HEIGHT + h))
		widths.append(width)
	var closed := path.size() > 2 and path[0].is_equal_approx(path[-1])
	# The breathing width has another phase at the far end of a loop: no step there.
	if closed: widths[-1] = widths[0]
	var runs: Array[Vector2i] = []
	for i in range(1, path.size()):
		if heights[i - 1] >= 0.04 and heights[i] >= 0.04: continue
		if not runs.is_empty() and runs[-1].y == i - 1: runs[-1].y = i
		else: runs.append(Vector2i(i - 1, i))
	# A closed road cut elsewhere keeps its seam: the last run continues into the
	# first, so the join at the closing point is still made.
	var wrap := closed and runs.size() > 1 and runs[0].x == 0 and runs[-1].y == path.size() - 1
	for k in runs.size():
		if wrap and k == 0: continue
		var run := points.slice(runs[k].x, runs[k].y + 1)
		var run_widths := widths.slice(runs[k].x, runs[k].y + 1)
		if wrap and k == runs.size() - 1:
			run.append_array(points.slice(1, runs[0].y + 1))
			run_widths.append_array(widths.slice(1, runs[0].y + 1))
		# The same joins as the asphalt, so no wedge is left open on the outside of a bend.
		RoadSurface.append_tapered(surface, run, run_widths)


static func _road_strip(surface: SurfaceTool, path: PackedVector2Array, width: float, height: float, heights := PackedFloat32Array()) -> void:
	var points := PackedVector3Array()
	for i in path.size(): points.append(point(path[i], height + (heights[i] if not heights.is_empty() else 0)))
	RoadSurface.append(surface, points, width)


## The ballast bed: segment decks with the same round outer joins as the asphalt, so a
## bend leaves no green wedge. The height follows the rail profile over bridges and
## ramps; the width and the world-space gravel UVs stay as before.
static func bed_strip(surface: SurfaceTool, path: PackedVector2Array, width: float, height: float, heights := PackedFloat32Array()) -> void:
	var points := PackedVector3Array()
	for i in path.size(): points.append(point(path[i], height + (heights[i] if not heights.is_empty() else 0)))
	RoadSurface.append(surface, points, width)


## Centre line of one rail: the track samples shifted sideways, with a mitre at every
## bend so neighbouring sections meet instead of leaving a gap. Closed tracks repeat the
## first point at the end, so `RoadSurface.append` also joins the loop.
static func rail_points(path: PackedVector2Array, height: float, shift: float, heights := PackedFloat32Array()) -> PackedVector3Array:
	var points := PackedVector3Array()
	for i in path.size():
		points.append(point(path[i], height + (heights[i] if not heights.is_empty() else 0)))
	var clean := PackedVector3Array()
	for p in points:
		if not clean.is_empty() and Vector2(p.x - clean[-1].x, p.z - clean[-1].z).length_squared() < 0.00000001:
			clean[-1] = p
		else: clean.append(p)
	if clean.size() < 2: return PackedVector3Array()
	var closed := Vector2(clean[0].x - clean[-1].x, clean[0].z - clean[-1].z).length_squared() < 0.00000001
	var directions: Array[Vector3] = []
	for i in range(1, clean.size()):
		var step := Vector3(clean[i].x - clean[i - 1].x, 0, clean[i].z - clean[i - 1].z)
		if step.length_squared() < 0.00000001: continue
		directions.append(step.normalized())
	if directions.is_empty(): return PackedVector3Array()
	var result := PackedVector3Array()
	for i in clean.size():
		var incoming: Vector3
		var outgoing: Vector3
		if i == 0:
			incoming = directions[-1] if closed else directions[0]
			outgoing = directions[0]
		elif i == clean.size() - 1:
			incoming = directions[-1]
			outgoing = directions[0] if closed else directions[-1]
		else:
			incoming = directions[i - 1]
			outgoing = directions[i]
		var tangent := incoming + outgoing
		if tangent.length_squared() < 0.00000001: tangent = outgoing
		tangent = tangent.normalized()
		var across := Vector3(-tangent.z, 0, tangent.x).normalized()
		# The mitre keeps the rail parallel to the track; a clamp only guards a hairpin.
		var miter := minf(1.0 / sqrt(maxf(0.5 * (1.0 + clampf(incoming.dot(outgoing), -1.0, 1.0)), 0.04)), 2.5)
		result.append(clean[i] + across * shift * miter)
	if closed: result[-1] = result[0]
	return result


## One rail: the offset centre line with the shared round joins, so the outer side of a
## bend is continuous. The other objects that use `_strip` keep their previous geometry.
static func rail_strip(surface: SurfaceTool, path: PackedVector2Array, width: float, height: float, shift: float, heights := PackedFloat32Array()) -> void:
	var points := rail_points(path, height, shift, heights)
	if points.size() >= 2: RoadSurface.append(surface, points, width)


func _strip(surface: SurfaceTool, path: PackedVector2Array, width: float, height: float, shift := 0.0, heights := PackedFloat32Array()) -> void:
	if path.size() < 2: return
	for i in range(1, path.size()):
		var a := point(path[i - 1], height + (heights[i - 1] if not heights.is_empty() else 0))
		var b := point(path[i], height + (heights[i] if not heights.is_empty() else 0))
		var delta := b - a
		if delta.length_squared() < 0.000001: continue
		var across := Vector3(-delta.z, 0, delta.x).normalized()
		a += across * shift
		b += across * shift
		for v in [a - across * width, b - across * width, b + across * width, a - across * width, b + across * width, a + across * width]:
			surface.set_normal(across.cross(delta).normalized())
			surface.add_vertex(v)


## Large one-colour surfaces (ballast, rails, roads, banks, water, tunnels)
## join one shared mesh with whole-array copies instead of a mesh each that
## the static merge would walk vertex by vertex again.
func _surface(surface: SurfaceTool, color: Color) -> void:
	var arrays := surface.commit_to_arrays()
	if arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX] == null: return
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if vertices.is_empty(): return
	if arrays[Mesh.ARRAY_INDEX] != null:
		var mesh := MeshInstance3D.new()
		mesh.mesh = surface.commit()
		mesh.material_override = material(color)
		static_root.add_child(mesh)
		return
	var normals := PackedVector3Array()
	if arrays[Mesh.ARRAY_NORMAL] != null: normals = arrays[Mesh.ARRAY_NORMAL]
	else:
		normals.resize(vertices.size())
		normals.fill(Vector3.UP)
	_surface_arrays(vertices, normals, color)


## The same for triangles that were packed without a SurfaceTool.
func _surface_arrays(vertices: PackedVector3Array, normals: PackedVector3Array, color: Color) -> void:
	_surface_vertices.append_array(vertices)
	_surface_normals.append_array(normals)
	var colors := PackedColorArray()
	colors.resize(vertices.size())
	colors.fill(color)
	_surface_colors.append_array(colors)


## Water surface material: a little glossy, so the sun glints on it from some
## angles. Unlike the matte land it must not be merged into the flat colours.
func water_material(color: Color) -> StandardMaterial3D:
	var key := "water:" + color.to_html()
	if not _materials.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.32
		mat.metallic_specular = 0.6
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		if shadow_compatibility: ShadowCompatibility.configure_opaque(mat)
		_materials[key] = mat
	return _materials[key]


## Flat water triangles with the glossy material; never merged, no shadow.
func _surface_water(surface: SurfaceTool, color: Color) -> void:
	var arrays := surface.commit_to_arrays()
	if arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX] == null: return
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if vertices.is_empty(): return
	var up := PackedVector3Array()
	up.resize(vertices.size())
	up.fill(Vector3.UP)
	arrays[Mesh.ARRAY_NORMAL] = up
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = water_material(color)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.set_meta("unmerged", true)
	static_root.add_child(node)
	# II-E: this surface's arrays join the single merged glint mesh
	# (_build_glint_mesh after the scenery pass); boats and piers still
	# occlude it by depth. Hidden (zero draw calls) until night. On the
	# standard (shader-unsafe) renderer the glint never exists, so the
	# arrays are not even collected (review P1).
	if _sky_shader_renderer():
		_glint_arrays.append(arrays)


func _flush_surfaces() -> void:
	if not _surface_vertices.is_empty():
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _surface_vertices
		arrays[Mesh.ARRAY_NORMAL] = _surface_normals
		arrays[Mesh.ARRAY_COLOR] = _surface_colors
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = vertex_material()
		# Already one draw call; the static merge leaves it alone.
		node.set_meta("merged", true)
		static_root.add_child(node)
	_surface_vertices = PackedVector3Array()
	_surface_normals = PackedVector3Array()
	_surface_colors = PackedColorArray()


static func _profile_height(heights: PackedFloat32Array, length: float, closed: bool, offset: float) -> float:
	if heights.size() < 2 or length <= 0: return heights[0] if not heights.is_empty() else 0.0
	var at := fposmod(offset, length) if closed else clampf(offset, 0, length)
	var position := at / length * (heights.size() - 1)
	var index := mini(floori(position), heights.size() - 2)
	return lerpf(heights[index], heights[index + 1], position - index)


func _batch_boxes(transforms: Array[Transform3D], size: Vector3, color: Color) -> MultiMeshInstance3D:
	if transforms.is_empty(): return null
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material(color, true)  # BoxMesh is closed and outward-facing.
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = transforms.size()
	var low := INF
	var high := -INF
	for i in transforms.size():
		batch.set_instance_transform(i, transforms[i])
		low = minf(low, transforms[i].origin.z)
		high = maxf(high, transforms[i].origin.z)
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = batch
	# The rendering server owns the transforms once the node enters the tree;
	# keep the authored z span for focused layout checks.
	instance.set_meta("batch_z_span", Vector2(low, high) if is_finite(low) else Vector2.ZERO)
	static_root.add_child(instance)
	return instance


func _vehicle(car: State.VehiclePose) -> Node3D:
	if car.kind in RoadKind.ALL: return actors.road_vehicle(self, car)
	var model := Node3D.new()
	vehicle_root.add_child(model)
	var loco: bool = car.kind == "locomotive"
	var color: Color = car.color
	box(model, Vector3(1.12, 0.17, 0.55), Vector3(0, 0.43, 0), color.darkened(0.25))
	for x in [-0.34, 0.32]:
		for z in [-0.25, 0.25]:
			var wheel := cylinder(model, 0.16, 0.08, Vector3(x, 0.28, z), Color("444d4b"))
			wheel.rotation.x = PI * 0.5
	if loco:
		var boiler := cylinder(model, 0.25, 0.66, Vector3(0.19, 0.78, 0), color)
		boiler.rotation.z = PI * 0.5
		box(model, Vector3(0.4, 0.7, 0.6), Vector3(-0.38, 0.88, 0), color)
		box(model, Vector3(0.5, 0.09, 0.7), Vector3(-0.38, 1.28, 0), Color("505f5b"))
		for z in [-0.307, 0.307]: box(model, Vector3(0.23, 0.28, 0.02), Vector3(-0.38, 1.01, z), Color("a8cbd4"))
		cylinder(model, 0.085, 0.42, Vector3(0.4, 1.1, 0), Color("505f5b"))
		box(model, Vector3(0.06, 0.16, 0.2), Vector3(0.59, 0.65, 0), Color("fff0b3"))
	else:
		box(model, Vector3(1.0, 0.14, 0.53), Vector3(0, 0.58, 0), color)
		for z in [-0.25, 0.25]: box(model, Vector3(1.0, 0.35, 0.06), Vector3(0, 0.8, z), color)
		for x in [-0.48, 0.48]: box(model, Vector3(0.06, 0.35, 0.5), Vector3(x, 0.8, 0), color)
	box(model, Vector3(0.28, 0.06, 0.08), Vector3(-0.66, 0.4, 0), Color("505f5b"))
	return model


## Height of the wake above the water, in world units.
const WAKE_LIFT := 0.014


## A boat model: a hull that swaps LOD on shared meshes, a pivot for the gentle
## rocking, and the wake lying on the water behind it.
func add_pier(feature, winter: bool) -> void:
	if _boat_art == null: _boat_art = BoatModels.new()
	var model := MeshInstance3D.new()
	model.mesh = _boat_art.pier(feature.flag, winter)
	model.material_override = vertex_material()
	model.position = point(feature.transform.origin)
	model.rotation.y = -feature.transform.get_rotation()
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	static_root.add_child(model)


func _boat_model() -> Node3D:
	if _boat_art == null: _boat_art = BoatModels.new()
	var model := Node3D.new()
	boat_root.add_child(model)
	var pivot := Node3D.new()
	model.add_child(pivot)
	var hull := MeshInstance3D.new()
	hull.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(hull)
	# The mast and sail fold about the mast foot under low decks (see BoatPose.mast_fold).
	var rig := MeshInstance3D.new()
	rig.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(rig)
	model.set_meta("rig", rig)
	# The service pennant rides on the pivot, so it rocks with the hull.
	var service := MeshInstance3D.new()
	service.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	service.visible = false
	pivot.add_child(service)
	var wake := MeshInstance3D.new()
	wake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wake.position.y = WAKE_LIFT
	model.add_child(wake)
	model.set_meta("pivot", pivot)
	model.set_meta("hull", hull)
	model.set_meta("wake", wake)
	model.set_meta("lod", -1)
	model.set_meta("service", service)
	model.set_meta("service_flag", -1)
	return model


func _boat_mesh(lod: int, winter: bool) -> ArrayMesh:
	var key := [lod, winter]
	if not _boat_meshes.has(key): _boat_meshes[key] = _boat_art.boat(lod, 0, winter)
	return _boat_meshes[key]


func _boat_rig_mesh(lod: int) -> ArrayMesh:
	if not _boat_rigs.has(lod): _boat_rigs[lod] = _boat_art.rig(lod, 0)
	return _boat_rigs[lod]


func _wake_mesh(phase: int, bend: float) -> ArrayMesh:
	var key := [phase, bend]
	if not _boat_wakes.has(key): _boat_wakes[key] = _boat_art.wake(phase, bend)
	return _boat_wakes[key]


## Live boats: pose, gentle rocking, level of detail and the wake. None of this
## joins the static signature, so sailing never rebuilds the landscape.
func _sync_boats() -> void:
	if source == null: return
	if _boat_art == null: _boat_art = BoatModels.new()
	var winter: bool = source.season == "winter"
	var clock := float(Time.get_ticks_msec()) / 1000.0
	var live := {}
	for pose in source.read_boats():
		live[pose.id] = true
		# A followed boat finds its pose here, as a vehicle does; a carried boat is not followed.
		if not pose.held: _live_poses[pose.id] = pose
		var model: Node3D = _boats.get(pose.id)
		if model == null:
			model = _boat_model()
			_boats[pose.id] = model
			_apply_boat_subject(pose.id, model, pose.id == _cab_subject or pose.id == _cab_owner())
		model.transform = boat_frame(pose.transform)
		model.visible = not pose.held
		var pivot: Node3D = model.get_meta("pivot")
		var phase := clock * 1.6 + float(pose.id % 7)
		pivot.position.y = sin(phase) * (BOAT_BOB if pose.sailing else 0.002)
		pivot.rotation.x = sin(phase * 0.7) * (BOAT_ROLL if pose.sailing else 0.008)
		# The folded rig keeps its foot on the deck: the mast shortens about that point.
		var rig_node: MeshInstance3D = model.get_meta("rig")
		var fold_scale := lerpf(1.0, BoatModels.LOW_SCALE, pose.mast_fold)
		rig_node.transform = Transform3D(Basis.from_scale(Vector3(1.0, fold_scale, 1.0)), Vector3(0, BoatModels.MAST_FOOT_Y * (1.0 - fold_scale), 0))
		var previous: int = model.get_meta("lod")
		var lod := ModelLOD.level(camera, get_viewport().get_visible_rect().size.y,
			model.global_position + Vector3(0, 0.2, 0), BoatModels.LENGTH, previous)
		# The season changes the mesh without a rebuild, so it is part of the key.
		if lod != previous or model.get_meta("winter", false) != winter:
			model.set_meta("lod", lod)
			model.set_meta("winter", winter)
			var hull: MeshInstance3D = model.get_meta("hull")
			hull.mesh = _boat_mesh(lod, winter)
			var rig: MeshInstance3D = model.get_meta("rig")
			rig.mesh = _boat_rig_mesh(lod)
		# The pennant is a live state, not part of the static world: it switches with the
		# pier the boat sails for, and vanishes at the coarsest level of detail.
		var service: MeshInstance3D = model.get_meta("service")
		if pose.service_flag != model.get_meta("service_flag"):
			model.set_meta("service_flag", pose.service_flag)
			if pose.service_flag >= 0: service.mesh = _boat_art.service_flag(pose.service_flag)
		service.visible = pose.service_flag >= 0 and lod < 2
		var wake: MeshInstance3D = model.get_meta("wake")
		wake.visible = pose.wake and lod < 2 and not winter
		if wake.visible: wake.mesh = _wake_mesh(pose.wake_phase, pose.wake_bend)
	for id in _boats.keys():
		if live.has(id): continue
		_boats[id].queue_free()
		_boats.erase(id)


func _on_edited(_revision: int) -> void:
	_geometry_dirty = true

## Rebuild only when the static world differs from the built one. Edit
## notifications also follow horns, history and loads that change nothing here.
## `verify` compares content even without a notification (entering 3D).
func ensure_built(state: State, verify := false) -> void:
	if state == source and state.generation == _built_generation and not _geometry_dirty and not verify and not _built_signature.is_empty(): return
	if state == source and state.generation == _built_generation and not _built_signature.is_empty() and signature(state.read_geometry(), state.read_crossings(), options) == _built_signature:
		_geometry_dirty = false
		return
	await rebuild(state)


## Whether ensure_built(state, true) would rebuild the static world.
func needs_build(state: State) -> bool:
	if state != source or state.generation != _built_generation or _built_signature.is_empty(): return true
	return signature(state.read_geometry(), state.read_crossings(), options) != _built_signature


## Everything a rebuild reads, without live values (barriers, switch blades,
## vehicles) that sync() animates separately.
static func signature(geometry: State.Geometry, crossings: Array, render_options = null) -> Array:
	var out: Array = [geometry.roads, geometry.road_forest, geometry.streams, geometry.walkways, geometry.lakes, geometry.pools, geometry.landscape, geometry.generated_ground, geometry.season, geometry.christmas, geometry.road_bridges, geometry.road_sign_marks, geometry.traffic_light_marks, geometry.rail_signal_marks]
	for track in geometry.tracks: out.append([track.id, track.transform, track.closed, track.curve.get_baked_points()])
	for feature in geometry.stations + geometry.features + crossings:
		out.append([feature.id, feature.kind, feature.transform, feature.track_id, feature.offset, feature.half_length, feature.small, feature.creates_water, feature.automatic, feature.road_direction, feature.road_origin])
		if feature.kind == "rocks": out.append([feature.variant, feature.stones])
		if feature.kind == "pier": out.append(feature.flag)
	# The position and the port geometry are static; the selected
	# route and the blade position are live and stay out, so flipping
	# a switch never rebuilds the world.
	for junction in geometry.switches: out.append([junction.id, junction.position, junction.active, junction.ports])
	if render_options != null:
		out.append([
			render_options.road_style, render_options.gravel_style, render_options.lake_style,
			render_options.water_layer_heights.duplicate(), render_options.trunk_style,
			render_options.meadow_style, render_options.field_style, render_options.grove_chunk_cells,
			render_options.far_thin, render_options.inner_neighbors, render_options.hlod_drop,
			render_options.hlod_neighbors, render_options.hlod_distance > 0.0,
			render_options.silhouette,
		])
	return out


## The pose a vehicle or figure had in the last sync, without reading the state again.
## For payload figures/crates, the returned PayloadPose is borrowed from the view's
## pool and is valid only until the next sync; copy fields if keeping them across syncs.
func pose_for(id: int):
	var pose = _live_poses.get(id)
	return pose if pose != null else _live_payload_poses.get(id)


func sync(delta := 0.0) -> void:
	if source == null or build_running: return
	_sync_live(delta)


## sync() without its guard, for the end of a build.
func _sync_live(delta: float) -> void:
	Probe.begin("view.sync")
	Probe.begin("view.environment")
	_sync_environment()
	Probe.end()
	if astronomical_sky != null:
		astronomical_sky.refresh(source, delta, delta <= 0.0)
	_sync_moon_glint()
	_sync_night_windows()
	if _geometry_dirty and not build_running:
		var builds := geometry_builds
		ensure_built(source)
		# A rebuild ends by syncing vehicles itself.
		if geometry_builds != builds:
			Probe.end()
			return
	var live: Dictionary = _live_vehicle_ids
	live.clear()
	_live_poses.clear()
	var driven: State.VehiclePose = null
	_washed.clear()
	for pose in source.read_vehicles():
		live[pose.id] = true
		_live_poses[pose.id] = pose
		if not models.has(pose.id):
			models[pose.id] = model_lod.vehicle(pose.kind, pose.color) if model_lod_enabled and pose.kind in ["car", "wagon", "bus", RoadKind.TRUCK] else _shared_model(vehicle_root, "snow_vehicle" if pose.kind in RoadKind.LONG and season == "winter" else "vehicle", pose.kind, pose.color, func(color: Color):
				var look := State.VehiclePose.new()
				look.kind = pose.kind
				look.color = color
				return _vehicle(look))
			models[pose.id].set_meta("kind", pose.kind)
			# A bus first shown at its stop already stands open.
			if pose.doors_open: model_lod.set_bus_doors(models[pose.id], pose.color, 1.0)
			_apply_subject()
		if pose.kind in RoadKind.ALL: actors.road_lamps(self, models[pose.id], pose)
		if pose.kind == "bus": _sync_bus_doors(models[pose.id], pose, delta)
		if pose.driven:
			driven = pose
			model_lod.set_steering(models[pose.id], pose.color, pose.steer_visual)
		elif pose.id == _driven_id: model_lod.release_steering(models[pose.id])
		if pose.kind in RoadKind.ALL:
			vehicle_mud.sync(models[pose.id], pose, season == "winter", source.day_phase if source != null else "day")
			if pose.foam > 0.0 or pose.shine > 0.0: _washed.append(pose)
		var key: PoseKey = _pose_keys.get(pose.id)
		if key != null and key.transform == pose.transform and key.track_id == pose.track_id and key.track_offset == pose.track_offset and key.road == pose.road and key.road_offset == pose.road_offset \
				and key.support_road == pose.support_road and key.support_offset == pose.support_offset \
				and key.susp_pitch == pose.susp_pitch and key.susp_roll == pose.susp_roll and key.susp_bounce == pose.susp_bounce:
			continue
		if key == null:
			key = PoseKey.new()
			_pose_keys[pose.id] = key
		key.transform = pose.transform
		key.track_id = pose.track_id
		key.track_offset = pose.track_offset
		key.road = pose.road
		key.road_offset = pose.road_offset
		key.support_road = pose.support_road
		key.support_offset = pose.support_offset
		key.susp_pitch = pose.susp_pitch
		key.susp_roll = pose.susp_roll
		key.susp_bounce = pose.susp_bounce
		models[pose.id].transform = pose_frame(pose)
		if not forest_index.is_empty() and pose.kind in RoadKind.ALL:
			models[pose.id].transform = ForestRoad.shake(forest_index, models[pose.id].transform, SCALE)
		if pose.driven: models[pose.id].transform = sprung(models[pose.id].transform, pose)
	_driven_id = driven.id if driven != null else 0
	_sync_puffs(driven, delta)
	_sync_drive_tracks(driven)
	if source.drive_piles != null: drive_piles.sync(source.drive_piles, season)
	lift_guide.sync(self, driven, delta)
	wash_foam.sync(self, _washed)
	_step_wish_warm()
	for id in models.keys():
		if not live.has(id):
			models[id].queue_free()
			models.erase(id)
			_pose_keys.erase(id)
	# One pass over the scenery feeds every live group below.
	var scan: State.FeatureScan = source.scan_live_features()
	Probe.begin("view.boats")
	_sync_boats()
	Probe.end()
	Probe.begin("view.payloads")
	_sync_payloads()
	Probe.end()
	Probe.begin("view.gates")
	infrastructure.sync_gates(scan.crossings)
	Probe.end()
	Probe.begin("view.depots")
	scenery.sync_depots(scan.depots)
	Probe.end()
	Probe.begin("view.playgrounds")
	scenery.sync_playgrounds(scan.playgrounds)
	Probe.end()
	Probe.begin("view.gardens")
	scenery.sync_gardens(scan.gardens)
	Probe.end()
	Probe.begin("view.observatories")
	scenery.sync_observatories(scan.observatories)
	Probe.end()
	Probe.begin("view.switches")
	for junction in source.read_switches():
		_sync_switch_route(junction)
	Probe.end()
	if not _traffic_light_rig.is_empty():
		Probe.begin("view.traffic_lights")
		_sync_traffic_lights()
		Probe.end()
	if not _rail_signal_rig.is_empty():
		Probe.begin("view.rail_signals")
		_sync_rail_signals()
		Probe.end()
	_sync_crate_wishes()
	_sync_service_bay()
	Probe.end()


## The driven vehicle's frame with its body squatting, leaning and hopping about the
## middle of its axles, so that the tyres stay on the ground. Only the model (and
## who rides in it) moves: cameras follow `pose_frame`, which knows none of this,
## and the horizon stays still.
static func sprung(frame: Transform3D, pose: State.VehiclePose) -> Transform3D:
	if pose.susp_pitch == 0.0 and pose.susp_roll == 0.0 and pose.susp_bounce == 0.0: return frame
	var lean := Basis(Vector3.BACK, pose.susp_pitch) * Basis(Vector3.RIGHT, -pose.susp_roll)
	var axle := Vector3(0, AXLE_HEIGHT, 0)
	return frame * Transform3D(lean, axle - lean * axle + Vector3(0, pose.susp_bounce, 0))


const AXLE_HEIGHT := 0.13
## Puffs of dust, grass or snow behind the driven vehicle: how many there are at
## most, how long one lasts, how far apart they leave the tyres (3D units), and the
## speed (map units per second) they need.
const PUFFS := 8
const PUFF_SECONDS := 0.7
const PUFF_SPACING := 0.2
const PUFF_SIZE := 0.065
const PUFF_SPEED := 22.0
const PUFF_HURRY := 5.0
const PUFF_GROUNDS := [&"forest", &"meadow", &"field", &"snow"]
## Rear tyres of the car and of the long vehicles: behind, and to the side.
const PUFF_TYRES := {"car": Vector2(0.25, 0.15), "bus": Vector2(0.40, 0.21), RoadKind.TRUCK: Vector2(0.40, 0.21)}
const PUFF_COLORS := {
	"forest": {"spring": [Color("d9c4a0"), Color("cfb893")], "summer": [Color("e0cba6"), Color("d6be98")], "autumn": [Color("d3a878"), Color("dfb074")]},
	"meadow": {"spring": [Color("dbe5bd"), Color("e6e6c6")], "summer": [Color("e2e2b8"), Color("eae0ba")], "autumn": [Color("e6bd84"), Color("dcab74")]},
	"field": {"spring": [Color("e0d0a8"), Color("d6c69c")], "summer": [Color("ecdaa6"), Color("e2cc98")], "autumn": [Color("dab486"), Color("cda274")]},
}
const PUFF_SNOW := [Color("fbfdff"), Color("dbe8f4")]


## Lets go of small puffs behind the rear tyres on soft ground, and lets the ones in
## the air grow, rise and shrink away. One pooled batch of at most `PUFFS` opaque
## shapes, without a shadow; hidden, and free, whenever none is in the air. Off the
## soft ground, or when slow, the last ones shrink away in a moment.
func _sync_puffs(pose: State.VehiclePose, delta: float) -> void:
	if not is_instance_valid(puffs): puffs = null
	if pose == null:
		if puffs != null and puffs.visible: _clear_puffs()
		return
	if delta <= 0.0 or source.paused: return
	var model: Node3D = models[pose.id]
	var dusty: bool = pose.speed > PUFF_SPEED and pose.surface_kind in PUFF_GROUNDS and int(model.get_meta("lod_level", 0)) < 2
	if not dusty and (puffs == null or not puffs.visible):
		_puff_from = model.position
		return
	if puffs == null:
		_make_puffs()
		_puff_from = model.position
	_puff_gap += minf(model.position.distance_to(_puff_from), PUFF_SPACING * 2.0)
	_puff_from = model.position
	if dusty and _puff_gap >= PUFF_SPACING:
		_puff_gap = fmod(_puff_gap, PUFF_SPACING)
		_puff_side = -_puff_side
		var tyre: Vector2 = PUFF_TYRES.get(pose.kind, PUFF_TYRES.car)
		_puff_next = (_puff_next + 1) % PUFFS
		_puff_at[_puff_next] = model.transform * Vector3(-tyre.x, 0.03, tyre.y * _puff_side)
		_puff_age[_puff_next] = 0.0
		var colors: Array = PUFF_SNOW if pose.surface_kind == &"snow" else PUFF_COLORS[String(pose.surface_kind)].get(season, PUFF_COLORS.meadow.summer)
		puffs.multimesh.set_instance_color(_puff_next, colors[(_puff_next >> 1) & 1])
	var alive := false
	for i in PUFFS:
		var age := minf(_puff_age[i] + delta / PUFF_SECONDS * (1.0 if dusty else PUFF_HURRY), 1.0)
		_puff_age[i] = age
		alive = alive or age < 1.0
		var size := PUFF_SIZE * smoothstep(0.0, 0.25, age) * (1.0 - smoothstep(0.35, 1.0, age))
		puffs.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * maxf(size, 0.00001)), _puff_at[i] + Vector3(0, 0.11 * age, 0)))
	puffs.custom_aabb = AABB(model.position - Vector3.ONE * 2.0, Vector3.ONE * 4.0)
	puffs.visible = alive
	if not alive and not dusty: _clear_puffs()


func _clear_puffs() -> void:
	puffs.visible = false
	_puff_age.fill(1.0)
	_puff_gap = 0.0


func _make_puffs() -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = _puff_mesh()
	batch.instance_count = PUFFS
	puffs = MultiMeshInstance3D.new()
	puffs.multimesh = batch
	puffs.material_override = vertex_material()
	puffs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(puffs)
	_puff_at.resize(PUFFS)
	_puff_age.resize(PUFFS)
	_clear_puffs()


## A soft round puff, radius 1, coloured by its instance. Its normals lean up, so
## the light washes over it evenly by day and night: a shaded lower half would make
## a stone of it.
static func _puff_mesh() -> ArrayMesh:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 1.7
	mesh.radial_segments = 10
	mesh.rings = 4
	var arrays := mesh.get_mesh_arrays()
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i in normals.size():
		normals[i] = normals[i].lerp(Vector3.UP, 0.85).normalized()
	arrays[Mesh.ARRAY_NORMAL] = normals
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result


## Seconds the bus doors take from shut to open.
const DOOR_SECONDS := 0.45


## Moves the doors of one bus towards its live state. A bus with shut (or fully
## open) doors costs one comparison; a pause holds the leaves where they are.
func _sync_bus_doors(model: Node3D, pose: State.VehiclePose, delta: float) -> void:
	var progress: float = model.get_meta("door_progress", 0.0)
	var wanted := 1.0 if pose.doors_open else 0.0
	if progress == wanted or delta <= 0.0 or source.paused: return
	model_lod.set_bus_doors(model, pose.color, move_toward(progress, wanted, delta / DOOR_SECONDS))


## Shows the live traffic light aspects (traffic_light_models.gd). Without
## traffic lights this is one emptiness check; with them, one integer compare
## per frame until the aspects actually change.
func _sync_traffic_lights(force := false) -> void:
	if _traffic_light_rig.is_empty() or source == null: return
	if not force and source.traffic_light_revision == _synced_traffic_light_revision: return
	TrafficLightModels.sync_lights(_traffic_light_rig, source.traffic_light_aspects)
	_synced_traffic_light_revision = source.traffic_light_revision


## Eases the railway signal arms to their live aspects (at most
## MAX_SIGNALS arms; without signals this is one emptiness check).
func _sync_rail_signals(_force := false) -> void:
	if _rail_signal_rig.is_empty() or source == null: return
	RailSignalModels.sync_signals(_rail_signal_rig, source.rail_signal_aspects, source.rail_signal_clock)


## The gold rails of one switch: stem and both exits as their own
## meshes on the rails (never merged into the static world, so a
## changed route reweights them in sync() instead of rebuilding).
## Built on a rebuild from the port geometry; a switch without three
## valid ports (a plain joint, a broken graph) gets none.
func _build_switch_route(junction) -> void:
	if junction.ports.size() < 3: return
	for port in junction.ports:
		if int(port.track_id) == 0 or not infrastructure.tracks.has(int(port.track_id)): return
	var root := Node3D.new()
	root.set_meta("animated", true)
	root.set_meta("switch_route", true)
	static_root.add_child(root)
	var stem := _switch_route_mesh(junction.ports[0], SWITCH_ROUTE_REACH * 0.5, _switch_route_material(true))
	var straight := _switch_route_mesh(junction.ports[1], SWITCH_ROUTE_REACH, _switch_route_material())
	var branch := _switch_route_mesh(junction.ports[2], SWITCH_ROUTE_REACH, _switch_route_material())
	if stem == null or straight == null or branch == null:
		static_root.remove_child(root)
		root.free()
		return
	for mesh in [stem, straight, branch]: root.add_child(mesh)
	_switch_routes[junction.id] = {"root": root, "stem": stem, "straight": straight, "branch": branch, "applied": -999.0}
	_sync_switch_route(junction)


## One gold rail pair along a port: sampled like the 2D route, sitting
## a hair above the steel rail head so it never z-fights, following
## the rail height and its ramps point by point.
func _switch_route_mesh(port: Dictionary, reach: float, mat: Material) -> MeshInstance3D:
	var track_id := int(port.track_id)
	var track = infrastructure.tracks[track_id]
	var length: float = track.length()
	var path := PackedVector2Array()
	var heights := PackedFloat32Array()
	var steps := maxi(2, int(reach / 6.0))
	for i in steps + 1:
		var offset: float = float(port.offset) + float(port.direction) * reach * float(i) / float(steps)
		if track.closed: offset = fposmod(offset, length)
		elif offset < 0.0 or offset > length: break
		path.append(track.sample(offset).origin)
		heights.append(infrastructure.rail_height(track_id, offset))
	if path.size() < 2: return null
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.0, 1.0]:
		rail_strip(surface, path, 2.1 * SCALE, RAIL_HEAD_HEIGHT + 0.012, side * 9.0 * SCALE, heights)
	var node := MeshInstance3D.new()
	node.mesh = surface.commit()
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = SWITCH_ROUTE_RANGE
	node.set_meta("unmerged", true)
	return node


## A gold route material (one per mesh, so the two routes can
## crossfade). At rest it is opaque — the stem always, an exit whenever
## it carries the full route — and only the short blade blend runs on
## the transparent path. A soft emission keeps the gold readable at
## night and in snow without turning it neon by day.
func _switch_route_material(opaque := false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(SWITCH_ROUTE_GOLD, 1.0)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED if opaque else BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.55
	mat.metallic_specular = 0.35
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.emission_enabled = true
	mat.emission = Color(SWITCH_ROUTE_GOLD.r * 0.55, SWITCH_ROUTE_GOLD.g * 0.55, SWITCH_ROUTE_GOLD.b * 0.55)
	mat.emission_energy_multiplier = 0.5
	return mat


## Shows the lead route the junction's blades currently show: stem
## always, the exits by the blade position crossfading into each
## other. At rest this is one float compare per switch; the meshes
## and materials are touched only while the blades actually move.
## An inactive switch hides its routes.
func _sync_switch_route(record) -> void:
	var routes = _switch_routes.get(record.id)
	if routes == null: return
	var root: Node3D = routes.root
	if root.visible != record.active: root.visible = record.active
	if not record.active: return
	var wanted := clampf(record.shown, 0.0, 1.0) if record.shown >= 0.0 else (1.0 if record.selected > 1 else 0.0)
	if is_equal_approx(float(routes.applied), wanted): return
	routes.applied = wanted
	_apply_switch_weight(routes.straight, 1.0 - wanted)
	_apply_switch_weight(routes.branch, wanted)


func _apply_switch_weight(mesh, weight: float) -> void:
	if mesh == null: return
	mesh.visible = weight > 0.02
	if not mesh.visible: return
	var mat: StandardMaterial3D = mesh.material_override as StandardMaterial3D
	if mat == null: return
	if weight >= 0.999:
		if mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		if not is_equal_approx(mat.albedo_color.a, 1.0):
			var color: Color = mat.albedo_color
			color.a = 1.0
			mat.albedo_color = color
		return
	if mat.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if not is_equal_approx(mat.albedo_color.a, weight):
		var color: Color = mat.albedo_color
		color.a = weight
		mat.albedo_color = color


## The glowing bay in front of a bus or truck in Free Drive: one flat live mesh,
## created for the first bay and then only moved, swapped or hidden. Without a
## change this is one integer compare.
func _sync_service_bay() -> void:
	if source.service_bay_revision == _synced_service_bay_revision: return
	_synced_service_bay_revision = source.service_bay_revision
	var bay := source.read_service_bay()
	if bay == null:
		if is_instance_valid(service_bay_pad): service_bay_pad.hide()
		return
	if not is_instance_valid(service_bay_pad):
		service_bay_pad = MeshInstance3D.new()
		service_bay_pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(service_bay_pad)
	service_bay_pad.mesh = ServiceBayArt.mesh(bay.ready, SCALE)
	# On the slope and height of its road, like a vehicle standing there.
	var pose := State.VehiclePose.new()
	pose.kind = "bus"
	pose.transform = bay.transform
	pose.road = bay.road
	pose.road_offset = bay.road_offset
	service_bay_pad.transform = infrastructure.pose_frame(pose).translated_local(Vector3(0, SERVICE_BAY_HEIGHT, 0))
	service_bay_pad.show()


## The tracks of the driven vehicle: live samples, never a reason to rebuild.
func _sync_drive_tracks(driven: State.VehiclePose) -> void:
	var tracks := source.drive_tracks
	if tracks == null: return
	drive_ribbon.sync(tracks, season)
	_drive_crops.sync(field_crops, tracks, driven)


func _clear_crate_wishes() -> void:
	for child in _crate_wish_root.get_children():
		_crate_wish_root.remove_child(child)
		child.queue_free()
	_crate_wish_nodes.clear()
	_crate_wish_celebrating = false
	_synced_crate_wish_revision = -1


func _sparkle_texture() -> ImageTexture:
	if _crate_wish_spark_tex != null: return _crate_wish_spark_tex
	var size := 24
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center := (size - 1) * 0.5
	for y in size:
		for x in size:
			var dx := absf(x - center) / center
			var dy := absf(y - center) / center
			var dist := sqrt(dx * dx + dy * dy)
			var star := maxf(0.0, 1.0 - (dx * 0.9 + dy * 3.2)) + maxf(0.0, 1.0 - (dy * 0.9 + dx * 3.2))
			var core := maxf(0.0, 1.0 - dist * 2.1)
			var alpha := clampf(maxf(star * 0.95, core), 0.0, 1.0)
			if alpha <= 0.01:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
			else:
				var col := Color(1.0, 0.92, 0.56).lerp(Color(1.0, 0.99, 0.88), core)
				col.a = alpha
				img.set_pixel(x, y, col)
	_crate_wish_spark_tex = ImageTexture.create_from_image(img)
	return _crate_wish_spark_tex


func _sync_crate_wishes(force := false) -> void:
	if source == null: return
	if not force and source.crate_wish_revision == _synced_crate_wish_revision and not _crate_wish_celebrating:
		return
	_synced_crate_wish_revision = source.crate_wish_revision
	var items: Array[Dictionary] = source.read_crate_wishes()
	var seen: Dictionary = {}
	var celebrating := false
	for item in items:
		var id := int(item.get("id", 0))
		var spec := str(item.get("spec", ""))
		var cel := float(item.get("celebration", -1.0))
		var key := ("c:" if cel >= 0.0 else "w:") + str(id)
		seen[key] = true
		var base := point(Vector2(item.get("position", Vector2.ZERO)), float(item.get("height", 2.25)))
		if cel >= 0.0:
			celebrating = true
			var node: Node3D = _crate_wish_nodes.get(key)
			if node == null or not is_instance_valid(node):
				node = Node3D.new()
				node.set_meta("crate_wish_celebration", true)
				var tex := _sparkle_texture()
				for i in 7:
					var star := Sprite3D.new()
					star.texture = tex
					star.pixel_size = 0.026
					star.billboard = BaseMaterial3D.BILLBOARD_ENABLED
					star.shaded = false
					star.transparent = true
					star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					star.visibility_range_end = 28.0
					star.visibility_range_end_margin = 4.0
					star.render_priority = 2
					node.add_child(star)
				_crate_wish_root.add_child(node)
				_crate_wish_nodes[key] = node
			node.position = base
			var alpha := sin(cel * PI) if cel > 0.2 else clampf(cel / 0.2, 0.0, 1.0)
			for i in node.get_child_count():
				var star := node.get_child(i) as Sprite3D
				var angle := i * TAU / 7.0 + cel * 1.1
				var spread := 0.24 + (i % 3) * 0.14 + cel * 0.42
				var lift := 0.15 + cel * 1.05 + (i % 3) * 0.18
				star.position = Vector3(cos(angle) * spread, lift, sin(angle) * spread)
				star.scale = Vector3.ONE * ((0.85 + (i % 2) * 0.3) * (1.0 - cel * 0.3))
				star.modulate = Color(1.0, 0.80, 0.28, alpha)
		elif not spec.is_empty():
			var node: Node3D = _crate_wish_nodes.get(key)
			if node != null and is_instance_valid(node) and str(node.get_meta("crate_wish_spec", "")) != spec:
				_crate_wish_root.remove_child(node)
				node.queue_free()
				node = null
				_crate_wish_nodes.erase(key)
			if node == null or not is_instance_valid(node):
				var slot := _wish_slot(spec)
				if slot < 0: continue
				var sprite := Sprite3D.new()
				sprite.texture = _wish_viewport.get_texture()
				sprite.region_enabled = true
				var col := slot % WISH_ATLAS_COLS
				var row := slot / WISH_ATLAS_COLS
				sprite.region_rect = Rect2(col * WISH_ATLAS_W, row * WISH_ATLAS_H, WISH_ATLAS_W, WISH_ATLAS_H)
				sprite.pixel_size = 0.0068
				sprite.offset = Vector2(0.0, WISH_ATLAS_H * 0.5 - 12.0)
				sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
				sprite.shaded = false
				sprite.transparent = true
				sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
				sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
				sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				sprite.visibility_range_end = 28.0
				sprite.visibility_range_end_margin = 4.0
				sprite.render_priority = 1
				sprite.set_meta("crate_wish_bubble", true)
				sprite.set_meta("crate_wish_spec", spec)
				_crate_wish_root.add_child(sprite)
				_crate_wish_nodes[key] = sprite
				node = sprite
			node.position = base
	var stale: Array = []
	for key in _crate_wish_nodes:
		if not seen.has(key):
			stale.append(key)
	for key in stale:
		var node: Node3D = _crate_wish_nodes[key]
		if is_instance_valid(node):
			_crate_wish_root.remove_child(node)
			node.queue_free()
		_crate_wish_nodes.erase(key)
	_crate_wish_celebrating = celebrating


## Compatibility lights a directional light with a shadow about 3.5 times
## stronger than the same light without one (measured: ground brightness is
## 0.145 + 1.49 x energy with the shadow, 0.145 + 0.425 x without). Without the
## compensation, switching shadows off made the whole 3D scene dark.
const UNSHADOWED_SUN_BOOST := 3.5


## The stretched fake shadows only make sense, and only pay off, while the real
## sun shadow is off; with it on they would just add overdraw.
func set_fake_shadows_visible(shown: bool) -> void:
	fake_shadows_visible = shown
	for child in static_root.get_children():
		if child.get_meta("fake_blob", false): child.visible = shown


## Range of the meadow details for a landscape camera `distance` from its focus
## (the camera sits about 0.85 x distance above the ground). Close up, the range
## reaches the ground around the focus plus a margin; from far away, or in the
## cab (distance <= 0), it is the base range, which hides the details.
static func detail_range_for(distance: float) -> float:
	if distance <= 0.0 or distance > 30.0: return DETAIL_RANGE
	var radius := clampf(distance + 6.0, DETAIL_RANGE, 34.0)
	return snappedf(sqrt(radius * radius + pow(0.85 * distance, 2.0)), 1.0)


## Height of a passenger above the ground for each vehicle kind.
static func _seat_height(kind: String) -> float:
	if kind == RoadKind.TRUCK: return Actors.BED_HEIGHT
	return 0.38 if kind == "bus" else (0.105 if kind == "car" else 0.63)


func set_detail_zoom(distance: float) -> void:
	var wanted := detail_range_for(distance) if adaptive_detail_range else DETAIL_RANGE
	if is_equal_approx(wanted, detail_range): return
	detail_range = wanted
	for child in static_root.get_children():
		# Crop strips keep their own fixed season range; only the zoomed
		# detail range follows the camera distance.
		if child.get_meta("distance_detail", false) and not child.get_meta("crop_detail", false): child.visibility_range_end = wanted


func refresh_sun() -> void:
	sun.light_energy = _sun_energy * (1.0 if sun.shadow_enabled else UNSHADOWED_SUN_BOOST)


## Gradient sky or a flat background colour (cheaper on weak GPUs).
func set_sky(enabled: bool) -> void:
	environment.background_mode = Environment.BG_SKY if enabled else Environment.BG_COLOR


## Quantized identity of a DayLight sample (1/64 color steps, 0.01
## energy steps): unchanged key = no work at all.
func _env_sample_key(sample: Dictionary) -> Array:
	var quantize := func(c: Color) -> Array: return [roundi(c.r * 64.0), roundi(c.g * 64.0), roundi(c.b * 64.0)]
	return [source.day_phase, source.weather, bool(sample.get("shadow_low", false)),
		quantize.call(sample.get("sky_top", Color(0, 0, 0))), quantize.call(sample.get("sky_horizon", Color(0, 0, 0))),
		quantize.call(sample.get("ground_lit", Color(0, 0, 0))), quantize.call(sample.get("ground_far_lit", Color(0, 0, 0))),
		quantize.call(sample.get("ambient_color", Color(0, 0, 0))), quantize.call(sample.get("sun_color", Color(0, 0, 0))),
		roundi(float(sample.get("ambient_energy", 0.0)) * 100.0), roundi(float(sample.get("sun_energy", 0.0)) * 100.0),
		roundi(float(sample.get("shadow_strength", 0.0)) * 100.0)]


## Drops the environment-apply cache so the next sync rewrites
## every environment value from the current sample. Used after
## the solar telescope blackened and restored the background
## (review P3-4): a newer sample may have been applied and
## cached while the telescope held the environment, and the
## restore overwrote its colour with the older saved one - the
## cache would otherwise skip the rewrite forever and the flat
## background would stay stale.
func invalidate_environment_cache() -> void:
	_environment_set = false
	_env_last_key = []
	_env_pending_key = []
	_env_last_revision = -1


func _sync_environment() -> void:
	# II-C sample path: Main's DayLight sample drives every parameter.
	# The legacy phase branches below remain the fallback for sources
	# without a sample (bare WorldState tests) and for the hard-daylight
	# diagnostic (`soft_daylight` off), whose reference must stay exact.
	var sample: Dictionary = {}
	if source != null and "day_light_sample" in source:
		var value = source.get("day_light_sample")
		if value is Dictionary:
			sample = value
	if not sample.is_empty() and soft_daylight:
		var automatic := "day_auto" in source and bool(source.get("day_auto"))
		var revision := int(source.get("day_light_revision")) if "day_light_revision" in source else -1
		var now := Time.get_ticks_msec()
		var same_context := _environment_set and _environment_phase == source.day_phase and _environment_weather == source.weather and _environment_soft == soft_daylight
		var key: Array
		if same_context and revision >= 0 and revision == _env_last_revision:
			# Hot path: nothing changed since the last consideration.
			# Zero allocations beyond this integer compare.
			if _env_pending_key.is_empty():
				return
			if automatic and now - _env_last_apply_msec < 250:
				return
			key = _env_pending_key
		else:
			key = _env_sample_key(sample)
			if _environment_set and key == _env_last_key:
				_env_last_revision = revision
				_env_pending_key = []
				return
			if automatic and _environment_set and source.day_phase == _environment_phase and now - _env_last_apply_msec < 250:
				_env_pending_key = key
				_env_last_revision = revision
				return
		_environment_set = true
		_environment_phase = source.day_phase
		_sync_christmas_lights(source.evening)
		chimney_smoke.set_day_phase(source.day_phase)
		_environment_weather = source.weather
		_environment_soft = soft_daylight
		_env_last_key = key
		_env_last_revision = revision
		_env_pending_key = []
		_env_last_apply_msec = now
		env_applies += 1
		environment.ambient_light_color = sample.get("ambient_color", Color(0, 0, 0))
		environment.ambient_light_energy = float(sample.get("ambient_energy", 0.0))
		sun.light_color = sample.get("sun_color", Color(1, 1, 1))
		_sun_energy = float(sample.get("sun_energy", 0.0))
		var shadow_low_now := bool(sample.get("shadow_low", false))
		sun.rotation_degrees.x = -22 if shadow_low_now else -55
		refresh_sun()
		# Shadow masks restyle only when the set or the quantized
		# strength (0.02 steps) actually changed, not on color flow.
		var strength_q := roundi(float(sample.get("shadow_strength", 0.0)) * 50.0)
		if (painted_shadows or hybrid_shadows) and (not _env_shadow_valid or shadow_low_now != _applied_shadow_low or strength_q != _applied_shadow_strength_q or source.weather != _applied_shadow_weather):
			ground_shadows.refresh(self)
			env_shadow_refreshes += 1
		_applied_shadow_low = shadow_low_now
		_applied_shadow_strength_q = strength_q
		_applied_shadow_weather = source.weather
		_env_shadow_valid = true
		var horizon: Color = sample.get("sky_horizon", Color(0, 0, 0))
		_sky_material.sky_top_color = sample.get("sky_top", Color(0, 0, 0))
		_sky_material.sky_horizon_color = horizon
		_sky_material.ground_horizon_color = horizon
		_sky_material.ground_bottom_color = horizon
		environment.background_color = horizon
		_horizon_color = horizon
		_ground_lit = sample.get("ground_lit", _ground_lit)
		_ground_far_lit = sample.get("ground_far_lit", _ground_far_lit)
		# Colors ride on the ring shader uniforms; the mesh itself is
		# rebuilt only when the ground plate changes.
		_build_horizon()
		environment.fog_enabled = source.weather == "fog"
		environment.fog_mode = Environment.FOG_MODE_EXPONENTIAL
		environment.fog_light_color = horizon
		environment.fog_light_energy = 0.65 if source.day_phase == "night" else 0.85
		environment.fog_density = 0.025
		environment.fog_sky_affect = 1.0
		return
	if _environment_set and _environment_phase == source.day_phase and _environment_weather == source.weather and _environment_soft == soft_daylight: return
	_environment_set = true
	_environment_phase = source.day_phase
	_sync_christmas_lights(source.evening)
	chimney_smoke.set_day_phase(source.day_phase)
	_environment_weather = source.weather
	_environment_soft = soft_daylight
	# Legacy application invalidates the sample fast path (e.g. after a
	# hard-daylight diagnostic toggle back to soft).
	_env_last_revision = -1
	_env_last_key = []
	_env_pending_key = []
	_env_shadow_valid = false
	var night := source.day_phase == "night"
	var dusk := source.is_evening()
	var cloudy := Weather.is_cloudy(source.weather)
	var sky_top: Color
	var horizon: Color
	# Compatibility amplifies ambient ~1.7x and the sun ~2.3x (measured), so a
	# flat top face gets about 1.7 * ambient + 1.9 * sun. Levels are chosen so a lit
	# top stays near 1.0 (palette colours are not clipped, which used to turn the
	# grass into flat lime): a warm sun against a cool ambient shade.
	if night:
		# A readable storybook midnight blue, never black: cool ambient plus
		# the existing sun as a faint moonlight key (no new dynamic lights).
		environment.ambient_light_color = Color("7b95c4")
		environment.ambient_light_energy = 0.21
		sun.light_color = Color("9bb4dc")
		_sun_energy = 0.11
		sky_top = Color("182438") if cloudy else Color("0c1830")
		horizon = Color("28364c") if cloudy else Color("1e3150")
		_ground_lit = Color(0.13, 0.18, 0.30)
		_ground_far_lit = Color(0.16, 0.22, 0.36)
	elif dusk:
		environment.ambient_light_color = Color("b6bfd7")
		environment.ambient_light_energy = 0.32
		sun.light_color = Color("efbb94")
		_sun_energy = 0.28
		sky_top = Color("46598c")
		horizon = Color("c99f9d")
		_ground_lit = Color(0.59, 0.48, 0.47)
		_ground_far_lit = Color(0.80, 0.70, 0.59)
	elif cloudy:
		environment.ambient_light_color = Color("d3d9de")
		environment.ambient_light_energy = 0.58
		sun.light_color = Color("e8eef4")
		_sun_energy = 0.12
		sky_top = Color("9eaab6")
		horizon = Color("cdd6dc")
		_ground_lit = Color(0.88, 0.93, 0.95)
		_ground_far_lit = Color(0.97, 1.02, 1.05)
	elif soft_daylight:
		environment.ambient_light_color = Color("c5d0df")
		environment.ambient_light_energy = 0.49
		sun.light_color = Color("fff0db")
		_sun_energy = 0.27
		sky_top = Color("86b6e4")
		horizon = Color("dcebf0")
		_ground_lit = Color(1.10, 1.14, 1.09)
		_ground_far_lit = Color(1.69, 1.85, 1.43)
	else:
		environment.ambient_light_color = Color("b9c9e6")
		environment.ambient_light_energy = 0.41
		sun.light_color = Color("ffeccc")
		_sun_energy = 0.36
		sky_top = Color("86b6e4")
		horizon = Color("dcebf0")
		_ground_lit = Color(1.15, 1.18, 1.08)
		_ground_far_lit = Color(1.77, 1.92, 1.41)
	# Night shares the evening sun pitch (-22): painted shadow masks and
	# live hybrid/cab shadows then have identical length, and the
	# Evening <-> Night switch needs no second mask set baked.
	sun.rotation_degrees.x = -22 if (night or dusk) else -55
	refresh_sun()
	if painted_shadows or hybrid_shadows: ground_shadows.refresh(self)
	_sky_material.sky_top_color = sky_top
	_sky_material.sky_horizon_color = horizon
	_sky_material.ground_horizon_color = horizon
	_sky_material.ground_bottom_color = horizon
	environment.background_color = horizon
	_horizon_color = horizon
	_build_horizon()
	# Screen-space fog only for the thick weather fog (it also covers the sky).
	# Compatibility renders fog ~15-20 % brighter than its colour, hence 0.85.
	environment.fog_enabled = source.weather == "fog"
	environment.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	environment.fog_light_color = horizon
	environment.fog_light_energy = 0.65 if night else 0.85
	environment.fog_density = 0.025
	environment.fog_sky_affect = 1.0


## Whether the effective sky renderer is the custom-shader one. The
## resolved kind on the sky node wins; before its _ready resolves it
## (geometry builds can race node readiness), recompute with the same
## pick_renderer inputs the sky node itself uses.
func _sky_shader_renderer() -> bool:
	if astronomical_sky != null and is_instance_valid(astronomical_sky):
		if bool(astronomical_sky.get("renderer_resolved")):
			return str(astronomical_sky.renderer_kind) == "shader"
	var requested := "auto"
	if sky_state != null and "sky_renderer_request" in sky_state:
		requested = str(sky_state.sky_renderer_request)
	return AstronomicalSky.pick_renderer(requested, shadow_compatibility) == "shader"


## Ring around the ground plate: the lit material fades from the lit
## ground colour to the horizon colour, so the plate has no visible
## edge. The mesh is built only when the plate rectangle changes
## (`horizon_builds` counts those builds); light changes only rewrite
## the gradient texture through the material, never the mesh. The
## texture stores the 0.38.0 lit ring's albedo (wanted colour divided
## by the estimated ring light, clamped, interpolated between the
## fade stations exactly as the old vertex colours were): the engine
## lights it with the same up-facing sun and ambient as the plate, so
## the displayed gradient matches 0.38.0 pixel-wise and the seam
## stays closed in every phase, fog included. Earlier variants
## (unshaded shader showing the wanted gradient, then a lit custom
## shader) exposed the light estimate's error / a ~4% darker lighting
## scale as a seam and a 41% Day diff vs 0.38.0 (bisected to
## 84c649c); the textured lit ring is the 0.38.0 construction.
func _build_horizon() -> void:
	if not _ground_plate.has_area(): return
	_build_horizon_standard()


## The unified lit ring (both renderer paths): the 0.38.0 construction.
## A gradient texture on the material carries the colours; a light
## change rewrites only that texture (no geometry rebuild, no new
## mesh) — the mesh itself rebuilds solely when the plate rect moves.
func _build_horizon_standard() -> void:
	if _horizon_std_material == null:
		_horizon_std_material = StandardMaterial3D.new()
		_horizon_std_material.albedo_color = Color.WHITE
		_horizon_std_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
		# No wrap: near V 0/1 the default repeat would blend the far-edge
		# row into the plate edge (and vice versa) under linear filtering.
		_horizon_std_material.texture_repeat = false
		_horizon_std_material.roughness = 0.95
		_horizon_std_material.metallic_specular = 0.15
		if matte_lighting: _horizon_std_material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		_horizon_std_material.disable_receive_shadows = true
		_horizon_std_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		if shadow_compatibility: ShadowCompatibility.configure_opaque(_horizon_std_material)
	var ground_linear := _ground_color.srgb_to_linear()
	var plate := Color(ground_linear.r * _ground_lit.r, ground_linear.g * _ground_lit.g, ground_linear.b * _ground_lit.b)
	_update_horizon_standard_texture(plate)
	if _horizon_built_rect == _ground_plate:
		_horizon_ring.material_override = _horizon_std_material
		return
	horizon_builds += 1
	_horizon_built_rect = _ground_plate
	# Three nested rectangles. The first strip fills any gap from the
	# scenery to the subject with the gradient's ground colour (v = 0).
	# The second spans the whole gradient, whose stops are in the texture.
	var plate_rect := ground_plate_metres()
	_flat_ground = plate_rect.merge(_ground_target) if _ground_target.has_area() else plate_rect
	var points := _rect_corners(plate_rect)
	points.append_array(_horizon_vertices())
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in points.size():
		normals.append(Vector3.UP)
		uvs.append(Vector2(0.5, 0.0 if i < 8 else 1.0))
	for base in [0, 4]:
		for k in 4:
			var a: int = base + k
			var b: int = base + (k + 1) % 4
			indices.append_array(PackedInt32Array([a, b + 4, b, a, a + 4, b + 4]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE)
	_horizon_ring.mesh = mesh
	_horizon_ring.material_override = _horizon_std_material


func ground_plate_metres() -> Rect2:
	return Rect2(_ground_plate.position * SCALE, _ground_plate.size * SCALE)


## Keep the static plate, its meadow cells and lamp atlas independent of travel.
## Only the last eight positions move, even for a far detached car after loading.
func follow_ground(subject: Vector3, margin := GROUND_MARGIN) -> void:
	if not subject.is_finite() or not is_finite(margin) or not _ground_plate.has_area(): return
	var mesh := _horizon_ring.mesh as ArrayMesh
	if mesh == null: return
	_ground_target = Rect2(Vector2(subject.x, subject.z), Vector2.ZERO).grow(maxf(GROUND_MARGIN, margin))
	var flat := ground_plate_metres().merge(_ground_target)
	if flat == _flat_ground: return
	_flat_ground = flat
	mesh.surface_update_vertex_region(0, 4 * 12, _horizon_vertices().to_byte_array())


func _horizon_vertices() -> PackedVector3Array:
	var outer := _flat_ground.grow(HORIZON_OFFSETS[-1])
	_horizon_ring.custom_aabb = AABB(Vector3(outer.position.x, -0.03, outer.position.y), Vector3(outer.size.x, 0.02, outer.size.y))
	var points := _rect_corners(_flat_ground)
	points.append_array(_rect_corners(outer))
	return points


## Rewrites the ring's gradient texture through the material when the
## end colours moved; the mesh is untouched (it rebuilds solely when
## the plate rect moves). Each texture row is the 0.38.0 station albedo
## (wanted colour divided by the estimated ring light) at that row's
## offset, interpolated between stations exactly as the old vertex
## colours were. No mipmaps: at grazing angles a mip level would blur
## the gradient across stations and reopen the seam band.
func _update_horizon_standard_texture(plate: Color) -> void:
	# The cache key covers every input of the gradient: the plate end,
	# the horizon colour and both light estimates the ring divides by
	# (a far-light-only change must rewrite the texture too).
	if _color_close(plate, _horizon_baked_plate) and _color_close(_horizon_color, _horizon_baked_horizon) \
			and _color_close(_ground_lit, _horizon_baked_lit) and _color_close(_ground_far_lit, _horizon_baked_far_lit):
		return
	_horizon_baked_plate = plate
	_horizon_baked_horizon = _horizon_color
	_horizon_baked_lit = _ground_lit
	_horizon_baked_far_lit = _ground_far_lit
	var horizon_linear := _horizon_color.srgb_to_linear()
	var ring_width: float = HORIZON_OFFSETS[HORIZON_OFFSETS.size() - 1]
	var rows := 512
	if _horizon_image == null:
		_horizon_image = Image.create(1, rows, false, Image.FORMAT_RGBA8)
	for j in rows:
		var offset := ring_width * float(j) / float(rows - 1)
		var seg := 0
		while seg < HORIZON_OFFSETS.size() - 2 and offset > float(HORIZON_OFFSETS[seg + 1]):
			seg += 1
		var inner_offset: float = HORIZON_OFFSETS[seg]
		var outer_offset: float = HORIZON_OFFSETS[seg + 1]
		var t := clampf((offset - inner_offset) / maxf(outer_offset - inner_offset, 0.001), 0.0, 1.0)
		var fade := lerpf(float(HORIZON_FADE[seg]), float(HORIZON_FADE[seg + 1]), t)
		_horizon_image.set_pixel(0, j, _ring_albedo(plate.lerp(horizon_linear, fade), _ring_light(fade)))
	if _horizon_texture == null:
		_horizon_texture = ImageTexture.create_from_image(_horizon_image)
		_horizon_std_material.albedo_texture = _horizon_texture
		horizon_texture_creates += 1
	else:
		_horizon_texture.update(_horizon_image)
		horizon_texture_updates += 1


static func _color_close(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) <= 0.004 and absf(a.g - b.g) <= 0.004 and absf(a.b - b.b) <= 0.004 and absf(a.a - b.a) <= 0.004


## The light on the standard ring: plate light near, far-edge light far
## (the 0.38.0 estimates, now fed by the DayLight sample).
func _ring_light(fade: float) -> Color:
	return Color(
		lerpf(_ground_lit.r, _ground_far_lit.r, fade),
		lerpf(_ground_lit.g, _ground_far_lit.g, fade),
		lerpf(_ground_lit.b, _ground_far_lit.b, fade))


## Wanted ring color as linear albedo: divided by the ring light so
## the lit material shows the wanted gradient, clamped (0.38.0).
func _ring_albedo_linear(wanted: Color, light: Color) -> Color:
	return Color(
		minf(wanted.r / maxf(light.r, 0.01), 1.0),
		minf(wanted.g / maxf(light.g, 0.01), 1.0),
		minf(wanted.b / maxf(light.b, 0.01), 1.0))


## The same albedo encoded to sRGB, as the 0.38.0 vertex colors were
## stored for the vertex-color-is-srgb material.
func _ring_albedo(wanted: Color, light: Color) -> Color:
	return _ring_albedo_linear(wanted, light).linear_to_srgb()


static func _rect_corners(rect: Rect2) -> PackedVector3Array:
	var low := rect.position
	var high := rect.end
	return PackedVector3Array([Vector3(low.x, -0.02, low.y), Vector3(high.x, -0.02, low.y),
		Vector3(high.x, -0.02, high.y), Vector3(low.x, -0.02, high.y)])


## The thought cloud above a figure: the same 2D cloud as on the map, rendered
## once into a shared atlas and anchored directly over the head crown in screen space.
func _add_wish_bubble(model: Node3D, wish: String) -> void:
	var slot := _wish_slot(wish)
	if slot >= 0: _add_wish_sprites(model, wish, slot)


func _add_wish_sprites(model: Node3D, wish: String, slot: int) -> void:
	var sprite := Sprite3D.new()
	sprite.texture = _wish_viewport.get_texture()
	sprite.region_enabled = true
	var col := slot % WISH_ATLAS_COLS
	var row := slot / WISH_ATLAS_COLS
	sprite.region_rect = Rect2(col * WISH_ATLAS_W, row * WISH_ATLAS_H, WISH_ATLAS_W, WISH_ATLAS_H)
	sprite.pixel_size = 0.0038
	var side := -1.0 if wish.ends_with("|l") else (1.0 if wish.ends_with("|r") else 0.0)
	sprite.offset = Vector2(side * 50.0 * WISH_ATLAS_SCALE, WISH_ATLAS_H * 0.5 - 10.0)
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.shaded = false
	sprite.transparent = true
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sprite.position = Vector3(0, 0.52, 0)
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sprite.visibility_range_end = 28.0
	sprite.visibility_range_end_margin = 4.0
	sprite.render_priority = 1
	sprite.set_meta("wish_bubble", true)
	model.add_child(sprite)
	if side != 0.0:
		# The cloud moves sideways; the dots stay anchored above the head.
		if _wish_dots_viewport == null:
			_wish_dots_viewport = SubViewport.new()
			_wish_dots_viewport.size = Vector2i(WISH_ATLAS_W, WISH_ATLAS_H)
			_wish_dots_viewport.world_2d = World2D.new()
			_wish_dots_viewport.transparent_bg = true
			_wish_dots_viewport.disable_3d = true
			_wish_dots_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
			add_child(_wish_dots_viewport)
			_wish_dots_viewport.add_child(WishDots.new())
		var dots := Sprite3D.new()
		dots.texture = _wish_dots_viewport.get_texture()
		dots.flip_h = side < 0.0
		dots.pixel_size = sprite.pixel_size
		dots.offset = Vector2(0, sprite.offset.y)
		dots.billboard = sprite.billboard
		dots.shaded = false
		dots.transparent = true
		dots.alpha_cut = sprite.alpha_cut
		dots.texture_filter = sprite.texture_filter
		dots.position = sprite.position
		dots.cast_shadow = sprite.cast_shadow
		dots.visibility_range_end = sprite.visibility_range_end
		dots.visibility_range_end_margin = sprite.visibility_range_end_margin
		dots.render_priority = sprite.render_priority
		dots.set_meta("wish_bubble", true)
		dots.set_meta("wish_dots", true)
		model.add_child(dots)


## Fades just the bubble sprite while its figure walks.
func _set_wish_bubble_transparency(model: Node3D, amount: float) -> void:
	for child in model.get_children():
		if not child.get_meta("wish_bubble", false): continue
		if child is GeometryInstance3D:
			child.transparency = amount
		else:
			for mesh in child.find_children("*", "GeometryInstance3D", true, false):
				mesh.transparency = amount


## Allocates (or reuses) a slot in the shared 2D wish bubble atlas.
func _wish_slot(wish: String) -> int:
	if wish.ends_with("|l") or wish.ends_with("|r"):
		wish = wish.left(wish.length() - 2) + "|n"
	if _wish_slots.has(wish): return _wish_slots[wish]
	if _wish_slots.size() >= WISH_ATLAS_COLS * WISH_ATLAS_ROWS: return -1
	end_wish_warm()  # Its picture lies where the next cloud goes.
	var slot := _wish_slots.size()
	_wish_slots[wish] = slot
	_draw_wish_picture(wish)
	return slot


func _draw_wish_picture(wish: String) -> void:
	if _wish_viewport == null:
		_wish_viewport = SubViewport.new()
		_wish_viewport.size = Vector2i(WISH_ATLAS_COLS * WISH_ATLAS_W, WISH_ATLAS_ROWS * WISH_ATLAS_H)
		_wish_viewport.world_2d = World2D.new()
		_wish_viewport.transparent_bg = true
		_wish_viewport.disable_3d = true
		_wish_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(_wish_viewport)
		_wish_sheet = WishSheet.new()
		_wish_viewport.add_child(_wish_sheet)
	_wish_sheet.add(wish)
	_wish_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


## The first cloud of a view used to wait for storage in the middle of the drive. One is
## drawn under the preparation notice instead, too small to be seen and never culled, and
## thrown away a few frames later. It takes no slot: a real cloud draws over its picture.
func _warm_wish_cloud() -> void:
	if _wish_warmed or _wish_warm != null or not _wish_slots.is_empty(): return
	_draw_wish_picture("house|n")
	_wish_warm = Node3D.new()
	add_child(_wish_warm)
	_add_wish_sprites(_wish_warm, "house|l", 0)  # Leaning: with the separate dots.
	for sprite: Sprite3D in _wish_warm.get_children():
		sprite.pixel_size = 0.000001
		sprite.visibility_range_end = 0.0
		sprite.custom_aabb = AABB(Vector3.ONE * -1000.0, Vector3.ONE * 2000.0)
	_wish_warm_left = WISH_WARM_FRAMES


func _step_wish_warm() -> void:
	if _wish_warm == null: return
	_wish_warmed = true
	if _wish_warm_left > 0: _wish_warm_left -= 1
	else: end_wish_warm()


## Also when the preparation is over or the map returns: no syncs count down there.
func end_wish_warm() -> void:
	if _wish_warm == null: return
	_wish_warm.free()
	_wish_warm = null
	_wish_sheet.remove_last()


## One canvas item for each cloud, as on the vehicle sheet (see vehicle_atlas.gd).
class WishSheet extends Node2D:
	var items: Array[String] = []

	func add(wish: String) -> void:
		items.append(wish)
		add_child(WishPicture.new())

	func remove_last() -> void:
		items.pop_back()
		get_child(-1).free()


class WishPicture extends Node2D:
	func _draw() -> void:
		var i := get_index()
		var wish: String = (get_parent() as WishSheet).items[i]
		var col := i % WISH_ATLAS_COLS
		var row := i / WISH_ATLAS_COLS
		# Anchor the bottom thought dot near the lower centre of the tile.
		var origin := Vector2(col * WISH_ATLAS_W + WISH_ATLAS_W * 0.5, row * WISH_ATLAS_H + WISH_ATLAS_H - 12.0)
		draw_set_transform(origin, 0.0, Vector2.ONE * WISH_ATLAS_SCALE)
		var no_dots := wish.ends_with("|n")
		var spec: String = wish.trim_suffix("|n") if no_dots else wish
		WishArt.draw_bubble(self, spec, 1.0, not no_dots)


class WishDots extends Node2D:
	func _draw() -> void:
		var origin := Vector2(WISH_ATLAS_W * 0.5, WISH_ATLAS_H - 12.0)
		draw_set_transform(origin, 0.0, Vector2.ONE * WISH_ATLAS_SCALE)
		WishArt.draw_dots(self, 1.0)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## The cached clothing state: recomputed only when the season, the Christmas
## flag or the pilot switch changed since the last derivation.
func _refresh_person_dress() -> int:
	if _dress_snapshot_valid and _dress_season == season and _dress_christmas == christmas and _dress_enabled == PersonOutfits.enabled:
		return person_dress
	_dress_season = season
	_dress_christmas = christmas
	_dress_enabled = PersonOutfits.enabled
	_dress_snapshot_valid = true
	person_dress = PersonOutfits.dress_for(season, christmas)
	return person_dress


func _sync_payloads() -> void:
	_payload_sync_stamp += 1
	var stamp: int = _payload_sync_stamp
	var poses: Array[State.PayloadPose] = _payload_pose_buf
	source.read_payloads_into(poses, _payload_pose_pool)
	# The clothing state of every person now (cached derivation: recomputed only
	# when season, Christmas or the pilot switch changed since the last sync).
	var current_dress: int = _refresh_person_dress()
	var lod_on: bool = model_lod_enabled
	if lod_on and (current_dress != _dress_settled or not _displayed_dresses.is_empty()):
		# Figures still wearing a different dress keep their complete shape set
		# in the cache (see ModelLOD.set_displayed_dresses); report only on
		# change. This scan runs only while a dress change is settling: once
		# nobody lags, _dress_settled catches up and steady syncs skip it
		# entirely (new figures are always created in the current dress).
		var displayed: Dictionary = {}
		for payload_look in _payload_looks.values():
			if payload_look.kind == "person" and payload_look.dress != current_dress:
				displayed[payload_look.look] = PersonOutfits.normalize_dress(payload_look.look, payload_look.dress)
		if displayed != _displayed_dresses:
			_displayed_dresses = displayed
			model_lod.set_displayed_dresses(displayed)
		if displayed.is_empty():
			_dress_settled = current_dress
	# Missing shapes of this dress are built in small slices; a person keeps the
	# previous mesh until all three LODs of its look are ready. Once settled and
	# complete for this dress/variant/ModelLOD instance, skip the full scan on
	# steady syncs until a dress/variant/LOD change or a new/changed person pose.
	if lod_on:
		var lod_id: int = model_lod.get_instance_id()
		var variant_serial: int = PersonLookAssign.variant_serial
		var needs_prepare: bool = _person_shapes_dirty or current_dress != _shapes_settled_dress or current_dress != _dress_settled or variant_serial != _shapes_settled_variant or lod_id != _shapes_model_lod_id
		if not needs_prepare:
			# Detect a newly added or look-changed person before the loop calls
			# ModelLOD.character(), so its shapes are prepared first.
			for pose in poses:
				if pose.kind != "person":
					continue
				var prec: PayloadRecord = _payload_records.get(pose.id)
				var plook: PayloadLook = prec.look if prec != null else null
				if plook == null or plook.kind != "person" or plook.look != pose.look:
					needs_prepare = true
					break
		if needs_prepare:
			model_lod.prepare_person_shapes(poses, current_dress)
			_shapes_model_lod_id = lod_id
			_shapes_settled_variant = variant_serial
			if model_lod.last_prepare_complete and current_dress == _dress_settled:
				_person_shapes_dirty = false
				_shapes_settled_dress = current_dress
			else:
				_person_shapes_dirty = true
	# Walk pilots: a runtime switch change recreates only the models of
	# the family whose effective mode changed (like a style change) and
	# releases only that family's helper state, so no frozen limbs or
	# stray walk materials survive a toggle of either switch. The other
	# family keeps its models, holders and gait state untouched (the
	# cap stays the one shared effective limit); a toggle must never
	# restart a walk it does not concern. The sync delta is taken once
	# per sync here, never per figure.
	var walk_mode: String = _walk_mode_effective()
	var animal_walk_mode: String = _animal_walk_mode_effective()
	var person_walk_on: bool = walk_mode != ""
	var animal_walk_on: bool = animal_walk_mode != ""
	var walk_on: bool = person_walk_on or animal_walk_on
	var person_mode_changed := walk_mode != _walk_mode_on
	var animal_mode_changed := animal_walk_mode != _animal_walk_mode_on
	# One shared LOD-preservation map for both families (VI integration):
	# captured for whichever family is being recreated below and
	# consumed or discarded within this same sync pass.
	var walk_mode_levels := {}
	if person_mode_changed or animal_mode_changed:
		_walk_mode_on = walk_mode
		_animal_walk_mode_on = animal_walk_mode
		var affected_ids: Array = []
		for pid in payloads.keys():
			var known: PayloadLook = _payload_looks.get(pid)
			if known == null:
				continue
			if person_mode_changed and known.kind == "person":
				affected_ids.append(pid)
			elif animal_mode_changed and known.kind in ANIMAL_KINDS:
				affected_ids.append(pid)
		for pid in affected_ids:
			# Remember each figure's LOD before the recreate: fresh
			# models start at LOD 2, and without this a near figure
			# visibly pops to the coarse model for a frame (the
			# style-change path below restores it the same way).
			var dying_level := int(payloads[pid].get_meta("lod_level", -1))
			if dying_level >= 0:
				walk_mode_levels[pid] = dying_level
			if _person_walk != null:
				_person_walk.destroy_held_instance(pid, payloads[pid])
				_person_walk.forget(pid)
			payloads[pid].queue_free()
			payloads.erase(pid)
			_payload_styles.erase(pid)
			_payload_keys.erase(pid)
			_payload_looks.erase(pid)
			_payload_owners.erase(pid)
			_payload_records.erase(pid)
			_live_payload_poses.erase(pid)
		if person_mode_changed and _person_walk != null:
			_person_walk.clear_person_rigid_cache()
	var walk_dt := 0.0
	if walk_on:
		var now_msec := Time.get_ticks_msec()
		if _walk_last_msec > 0:
			walk_dt = clampf((now_msec - _walk_last_msec) / 1000.0, 0.0, 0.1)
		_walk_last_msec = now_msec
	var walk_helper = _person_walk if walk_on else null
	var walk_has_any_state: bool = walk_helper != null and walk_helper.state_count() > 0
	var swap_started := Time.get_ticks_usec()
	var swaps_this_sync := 0
	var walked_this_sync := 0
	var seen_count := 0
	var records: Dictionary = _payload_records
	for pose in poses:
		var pid: int = pose.id
		seen_count += 1
		var rec: PayloadRecord = records.get(pid)
		var look: PayloadLook = null
		var model: Node3D = null
		if rec != null:
			rec.stamp = stamp
			look = rec.look
			model = rec.model
		else:
			rec = PayloadRecord.new()
			rec.stamp = stamp
			records[pid] = rec
			_live_payload_poses[pid] = pose
			look = _payload_looks.get(pid)
			model = payloads.get(pid)
			if look != null:
				rec.look = look
			if model != null:
				rec.model = model
				rec.style = str(_payload_styles.get(pid, ""))
				rec.owner_id = int(_payload_owners.get(pid, 0))
				rec.key = _payload_keys.get(pid)
		var pose_kind: String = pose.kind
		var is_person: bool = pose_kind == "person"
		var shape_ready := true
		if lod_on and is_person and model != null and look != null and look.dress != current_dress:
			shape_ready = model_lod.person_shapes_ready(pose.look, current_dress)
			if not shape_ready:
				_person_shapes_dirty = true
		# One appearance state per payload: people compare only their dress (which
		# already carries the Christmas cap), everything else the Christmas flag.
		var appearance_changed := look == null
		if look != null:
			appearance_changed = look.dress != current_dress if is_person else look.christmas != christmas
		# Once this sync has spent its swap budget, further dress swaps wait for
		# the next one; the figure keeps showing its current dress meanwhile.
		# The budget applies only after the first swap of this sync, so at
		# least one pending figure always swaps per sync (progress guarantee).
		if shape_ready and appearance_changed and is_person and look != null and look.dress != current_dress and swaps_this_sync > 0 and Time.get_ticks_usec() - swap_started > dress_swap_budget_usec:
			shape_ready = false
		if shape_ready and (look == null or look.kind != pose_kind or look.color != pose.color or look.look != pose.look or look.produce != pose.produce or look.wish != pose.wish or look.lod != lod_on or appearance_changed):
			var dress_swap_pending := is_person and look != null and look.dress != current_dress
			if is_person and (look == null or look.look != pose.look or look.kind != pose_kind):
				_person_shapes_dirty = true
			# The style string and its colour text are built only when the look
			# changes; static cargo and figures skip them on every other frame.
			var animal: bool = pose_kind in ANIMAL_KINDS
			var lod_character: bool = animal or is_person or pose_kind == "snowman"
			var style := pose_kind + pose.color.to_html()
			if is_person and pose.look != 0: style += ":look%d" % pose.look
			if lod_character: style += ":lod" if lod_on else ":legacy"
			if is_person and current_dress != 0: style += ":dress%d" % current_dress
			if not pose.produce.is_empty(): style += ":" + pose.produce
			if not pose.wish.is_empty(): style += ":wish" + pose.wish
			if christmas and pose_kind == "crate": style += ":xmas"
			var previous_level := -1
			if lod_on and lod_character and model != null:
				previous_level = int(model.get_meta("lod_level", -1))
			elif walk_mode_levels.has(pid):
				# A walk-mode switch just recreated this family: the
				# dying model's level was captured before the erase.
				previous_level = int(walk_mode_levels[pid])
			if model != null and rec.style != style:
				if _person_walk != null:
					_person_walk.destroy_held_instance(pid, model)
					_person_walk.forget(pid)
				model.queue_free()
				payloads.erase(pid)
				_payload_keys.erase(pid)
				rec.model = null
				rec.key = null
				model = null
			if model == null:
				var crate_look := "payload" if pose.produce.is_empty() else "payload_" + pose.produce
				if not pose.wish.is_empty(): crate_look += "_wish_" + pose.wish
				if christmas and pose_kind == "crate": crate_look += "_xmas"
				if not lod_on and (animal or is_person):
					model = model_lod.still_character(pose_kind, pose.color, pose.look)
				else:
					model = model_lod.character(pose_kind, pose.color, pose.look) if lod_on and lod_character else _shared_model(payload_root, crate_look, pose_kind, pose.color, func(color: Color):
						var node_look := State.PayloadPose.new()
						node_look.kind = pose_kind
						node_look.color = color
						node_look.look = pose.look
						node_look.produce = pose.produce
						node_look.wish = pose.wish
						node_look.christmas = christmas and pose_kind == "crate"
						return actors.payload(self, node_look))
					if previous_level >= 0 and lod_on and lod_character:
						# Replacing a figure must not drop it to LOD 2 for 250 ms.
						model_lod.set_character_lod(model, previous_level)
						walk_mode_levels.erase(pid)
				payloads[pid] = model
				rec.model = model
				if not pose.wish.is_empty(): _add_wish_bubble(model, pose.wish)
				_payload_styles[pid] = style
				rec.style = style
				_payload_owners[pid] = pose.owner_id
				rec.owner_id = pose.owner_id
				_payload_keys.erase(pid)
				rec.key = null
				_apply_subject()
			if look == null:
				look = PayloadLook.new()
				_payload_looks[pid] = look
				rec.look = look
			look.kind = pose_kind
			look.color = pose.color
			look.look = pose.look
			look.produce = pose.produce
			look.wish = pose.wish
			look.lod = lod_on
			look.christmas = christmas
			look.dress = current_dress if is_person else 0
			if dress_swap_pending:
				swaps_this_sync += 1
			look.animal = animal
			look.bob_compensated = animal and AnimalRig.bob_compensated(pose_kind)
			look.ground_lift = 0.0 if animal else 0.04
			look.car_scale = CAR_WOODEN_RABBIT_SCALE if animal and pose_kind == "rabbit" else (CAR_WOODEN_ANIMAL_SCALE if animal else CAR_PASSENGER_SCALE)
		var owner_id: int = pose.owner_id
		if rec.owner_id != owner_id:
			rec.owner_id = owner_id
			_payload_owners[pid] = owner_id
			_payload_keys.erase(pid)
			rec.key = null
			_apply_subject()
		var support_kind: String = pose.support_kind
		var is_boat_owner: bool = owner_id != 0 and support_kind == "boat"
		var owner: Node3D = null
		var boat_owner: Node3D = null
		var owner_transform := Transform3D.IDENTITY
		var owner_glass := false
		var owner_kind := ""
		var in_car := false
		var boat_transform := Transform3D.IDENTITY
		var boat_visible := false
		if owner_id != 0:
			if is_boat_owner:
				boat_owner = _boats.get(owner_id)
				if boat_owner != null:
					var boat_pivot: Node3D = boat_owner.get_meta("pivot")
					boat_transform = boat_pivot.global_transform
					boat_visible = boat_owner.visible
			else:
				owner = models.get(owner_id)
				if owner != null:
					owner_transform = owner.transform
					owner_kind = owner.get_meta("kind")
					in_car = owner_kind == "car"
					if in_car and owner.has_meta("glass"):
						owner_glass = owner.get_meta("glass").visible
		var walk_corr := 0.0
		if walk_on:
			var is_walk_animal: bool = look.animal and animal_walk_on
			var is_walk_person: bool = is_person and person_walk_on
			if is_walk_person or is_walk_animal:
				var has_walk_state: bool = walk_has_any_state and walk_helper.has_state(pid)
				if pose.walking or has_walk_state:
					walked_this_sync += 1
				# Ground-contact correction for the animated path, following the
				# strength the instance actually renders (0 without the walk
				# material: LOD 2, hidden, evicted-and-released, never a holder) and
				# the real walking-bob component from the DTO (with its stop fade),
				# not a recomputed `abs(sin(phase))`. Computed before the skip
				# decision so a pose that stopped changing while the strength kept
				# settling still gets its exact standing height restored.
				if has_walk_state and owner_id == 0:
					var compensate: bool = is_walk_person or (look.bob_compensated and support_kind.is_empty())
					if compensate:
						var rendered: float = walk_helper.rendered_strength(pid, model)
						if rendered > 0.0:
							walk_corr = (look.ground_lift + pose.walk_bob) * rendered
		var key: PayloadKey = rec.key
		var pose_heading: float = pose.heading
		var pose_heading_nan: bool = is_nan(pose_heading)
		if key != null and key.owner_id == owner_id and key.transform == pose.transform and key.hop == pose.hop and key.height == pose.height and key.moving == pose.moving and key.walk_bob == pose.walk_bob and key.walk_corr == walk_corr and key.heading_nan == pose_heading_nan and (pose_heading_nan or key.heading == pose_heading) and key.support_kind == support_kind:
			if owner_id == 0:
				continue
			if is_boat_owner:
				if key.boat_transform == boat_transform and key.boat_visible == boat_visible and key.seat == pose.seat:
					continue
			elif key.owner_transform == owner_transform and key.owner_glass == owner_glass and key.seat == pose.seat:
				continue
		if key == null:
			key = PayloadKey.new()
			_payload_keys[pid] = key
			rec.key = key
		key.transform = pose.transform
		key.heading = pose_heading
		key.heading_nan = pose_heading_nan
		key.height = pose.height
		key.hop = pose.hop
		key.walk_bob = pose.walk_bob
		key.walk_corr = walk_corr
		key.support_kind = support_kind
		key.owner_id = owner_id
		key.moving = pose.moving
		key.owner_transform = owner_transform
		key.owner_glass = owner_glass
		key.boat_transform = boat_transform
		key.boat_visible = boat_visible
		key.seat = pose.seat
		var facing: float = pose.transform.get_rotation() if pose_heading_nan else pose_heading
		if boat_owner != null:
			var frame := _boat_passenger_frame(pose, boat_transform, look.animal)
			frame.origin += frame.basis.y * pose.hop
			model.transform = frame.scaled_local(Vector3.ONE * (Boat.SEAT_FIGURE_SCALE if look.animal else 1.0))
			model.visible = boat_visible
		else:
			var frame := _vehicle_passenger_frame(pose, owner, facing, in_car, owner_kind) if owner != null else _ground_payload_frame(pose, facing, look.ground_lift)
			if owner == null:
				frame.origin.y += pose.hop
				# Ground contact for the animated path only: sink the frame
				# by `walk_corr` (surface lift plus the DTO's real walking
				# bob, scaled by the strength actually rendered; both fully
				# compensated at strength 1, untouched at 0), so a foot
				# touches at stride extremes and at the passing point
				# instead of hovering through the gait. The correction can
				# never sink the frame below the surface height — a plain
				# material figure (LOD 2, hidden) renders with correction
				# 0 and stands at the full lift. The shader adds the
				# rigid-rotation drop; the tap hop and the 2D bob are not
				# touched.
				if walk_corr > 0.0:
					frame.origin.y = maxf(frame.origin.y - walk_corr, pose.height)
			var factor: float = absf(pose.transform.get_scale().x) * (look.car_scale if in_car else 1.0)
			if owner != null and owner_kind == RoadKind.TRUCK: factor = 0.70
			model.transform = frame.scaled_local(Vector3.ONE * factor)
			# Passengers in a car are seen through its transparent windows, near enough for the glass.
			model.visible = not in_car or owner_glass
		if not pose.wish.is_empty():
			_set_wish_bubble_transparency(model, WISH_WALK_TRANSPARENCY if pose.moving else 0.0)
	if payloads.size() != seen_count:
		for id in payloads.keys():
			var swept: PayloadRecord = records.get(id)
			if swept == null or swept.stamp != stamp:
				if _person_walk != null:
					_person_walk.destroy_held_instance(id, payloads[id])
					_person_walk.forget(id)
				payloads[id].queue_free()
				payloads.erase(id)
				_payload_styles.erase(id)
				_payload_owners.erase(id)
				_payload_looks.erase(id)
				_payload_keys.erase(id)
				records.erase(id)
				_payload_pose_pool.erase(id)
				_live_payload_poses.erase(id)
	if (person_mode_changed or animal_mode_changed) and _payload_pose_pool.size() != records.size():
		for id in _payload_pose_pool.keys():
			if not records.has(id):
				_payload_pose_pool.erase(id)
	# One walk pass per sync, after every model is rebuilt and placed: cap
	# selection (release first, then assign), strength ramps and swing
	# writes for all walkers/settlers. Skipped entirely when the previous
	# sync counted nobody walking or settling, so a standing crowd works
	# exactly as with the switch off.
	if walk_on and (_walk_active_count > 0 or _walk_refresh_needed):
		_refresh_walk_slots(walk_dt)
		_walk_refresh_needed = false
	_walk_active_count = walked_this_sync if walk_on else 0


func set_cab_subject(subject: int) -> void:
	_cab_subject = subject
	_apply_subject()


func _apply_subject() -> void:
	# A followed figure in the first person also hides the vehicle or boat it rides in,
	# so the camera never looks into the inside of the body or the mast.
	var figure_owner: int = _cab_owner()
	for id in models:
		var hidden: bool = id == _cab_subject or (figure_owner != 0 and id == figure_owner)
		_set_layers(models[id], 2 if hidden else 1)
		# Brake lights and blinkers sit one level deeper (see Actors.road_lamps).
		if models[id].has_meta("lamps"): actors.lamp_layers(models[id], 2 if hidden else 1)
	for id in payloads:
		var hidden: bool = _cab_subject != 0 and (id == _cab_subject or _payload_owners[id] == _cab_subject)
		_set_layers(payloads[id], 2 if hidden else 1)
	for id in _boats: _apply_boat_subject(id, _boats[id], id == _cab_subject or (figure_owner != 0 and id == figure_owner))
	camera.cull_mask = 1 | (16 if is_instance_valid(lamp_lighting) else 0)


## The vehicle or boat a followed figure rides in, or 0 when the subject is not a figure.
func _cab_owner() -> int:
	return _payload_owners.get(_cab_subject, 0) if _cab_subject != 0 else 0


## Every visual part of a model, including thought bubbles and nested meshes.
func _set_layers(model: Node3D, layer: int) -> void:
	for mesh in model.find_children("*", "VisualInstance3D", true, false):
		mesh.layers = layer
	for child in model.get_children():
		if child is VisualInstance3D: child.layers = layer


## In the view from a boat its hull stays in sight ahead like a bonnet, but the mast,
## sail and pennant would stand right in the middle of the picture: they are hidden.
func _apply_boat_subject(id: int, model: Node3D, hidden: bool) -> void:
	var layer := 2 if hidden else 1
	for part in ["rig", "service"]:
		var mesh: VisualInstance3D = model.get_meta(part)
		mesh.layers = layer


func pose_frame(pose) -> Transform3D:
	# A boat's root carries only its place and heading; the rocking pivot stays out of
	# it, so a camera behind the boat does not sway with the hull.
	if pose.kind == "boat": return boat_frame(pose.transform)
	if pose is State.PayloadPose: return figure_frame(pose)
	return infrastructure.pose_frame(pose)


## Where a figure really is, from its 2D pose: on the ground, or on the seat of its
## vehicle or boat. The tap hop only animates the model, never the camera.
func figure_frame(pose) -> Transform3D:
	var facing: float = pose.transform.get_rotation()
	if not is_nan(pose.heading): facing = pose.heading
	if pose.owner_id != 0:
		var boat_owner: Node3D = _boats.get(pose.owner_id)
		if boat_owner != null:
			var pivot: Node3D = boat_owner.get_meta("pivot")
			return _boat_passenger_frame(pose, pivot.global_transform, pose.kind in ANIMAL_KINDS)
		var owner: Node3D = models.get(pose.owner_id)
		if owner != null:
			return _vehicle_passenger_frame(pose, owner, facing, owner.get_meta("kind") == "car")
	return _ground_payload_frame(pose, facing, 0.0 if pose.kind in ANIMAL_KINDS else 0.04)


func _ground_payload_frame(pose: State.PayloadPose, facing: float, lift: float) -> Transform3D:
	var y := pose.height + lift if pose.support_kind.is_empty() else maxf(pose.height, lift)
	return Transform3D(Basis(Vector3.UP, -facing), point(pose.transform.origin, y))


func _boat_passenger_frame(pose: State.PayloadPose, pivot: Transform3D, on_bench: bool) -> Transform3D:
	# A seated passenger faces the bow whatever its 2D turn is.
	return Transform3D(pivot.basis, pivot * BoatModels.passenger_seat(pose.seat, on_bench))


func _vehicle_passenger_frame(pose: State.PayloadPose, owner: Node3D, facing: float, in_car: bool, owner_kind := "") -> Transform3D:
	var owner_basis: Basis = owner.basis
	var bx_x: float = owner_basis.x.x
	var bx_z: float = owner_basis.x.z
	var angle: float = atan2(bx_z, bx_x)
	var len_xz: float = sqrt(bx_x * bx_x + bx_z * bx_z)
	var cx: float = bx_x / len_xz if len_xz > 1e-6 else cos(angle)
	var cz: float = bx_z / len_xz if len_xz > 1e-6 else sin(angle)
	var owner_pos: Vector3 = owner.position
	var sx: float = pose.transform.origin.x * SCALE - owner_pos.x
	var sz: float = pose.transform.origin.y * SCALE - owner_pos.z
	var local_x: float = sx * cx + sz * cz
	var local_z: float = -sx * cz + sz * cx
	# Car passengers sit closer together, inside the glass.
	var kind_key: String = owner.get_meta("kind") if owner_kind.is_empty() else owner_kind
	var origin: Vector3 = owner.transform * Vector3(local_x * (0.7 if in_car else 1.0), _seat_height(kind_key), local_z)
	return Transform3D(owner_basis * Basis(Vector3.UP, -angle_difference(angle, facing)), origin)


func figure_eye_position(pose: State.PayloadPose, frame: Transform3D) -> Vector3:
	if pose.kind not in ANIMAL_KINDS:
		return frame.origin + Vector3.UP * (0.46 if pose.kind == "person" else 0.44)
	if not _animal_eyes.has(pose.kind):
		_animal_eyes[pose.kind] = AnimalModel.eye_positions(pose.kind)
	var eye: Vector2 = _animal_eyes[pose.kind]
	var model: Node3D = payloads.get(pose.id)
	# Use the model's scale and the seat's full orientation, with a hop-free origin.
	return frame * (Vector3(eye.x, eye.y, 0) * (model.scale.y if model != null else 1.0))


## Where a boat's root node stands, from its 2D pose (the same transform _sync_boats sets).
func boat_frame(transform: Transform2D) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, -transform.get_rotation()), point(transform.origin, options.water_layer_heights[2]))


## Shared glint material for the water overlays (created on first water).
func _moon_glint_shader_material() -> ShaderMaterial:
	if _moon_glint_material == null:
		_moon_glint_material = ShaderMaterial.new()
		_moon_glint_material.shader = MoonGlintShader
		_moon_glint_material.render_priority = 1
	return _moon_glint_material


## Merges every glossy water surface's arrays into ONE glint mesh (one
## draw call in total, not one per lake/stream). Vertices are world
## coordinates; the instance sits 1.5 mm above the water so the twins
## never z-fight, and boats/piers still occlude by depth.
func _build_glint_mesh() -> void:
	_glint_instance = null
	if not _sky_shader_renderer():
		_glint_arrays.clear()
		return
	if _glint_arrays.is_empty():
		return
	var merged: Array = []
	merged.resize(Mesh.ARRAY_MAX)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var offset := 0
	for arrays in _glint_arrays:
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		if verts.is_empty():
			continue
		for v in verts:
			vertices.append(v + Vector3(0, 0.0015, 0))
		var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for i in verts.size():
			normals.append(norms[i] if i < norms.size() else Vector3.UP)
		var cols_raw = arrays[Mesh.ARRAY_COLOR] if arrays.size() > Mesh.ARRAY_COLOR else null
		var cols: PackedColorArray = cols_raw if cols_raw is PackedColorArray else PackedColorArray()
		for i in verts.size():
			colors.append(cols[i] if i < cols.size() else Color.WHITE)
		var idx_raw = arrays[Mesh.ARRAY_INDEX] if arrays.size() > Mesh.ARRAY_INDEX else null
		var idx: PackedInt32Array = idx_raw if idx_raw is PackedInt32Array else PackedInt32Array()
		if idx.is_empty():
			for i in verts.size():
				indices.append(offset + i)
		else:
			for i in idx:
				indices.append(offset + i)
		offset += verts.size()
	_glint_arrays.clear()
	if vertices.is_empty():
		return
	merged[Mesh.ARRAY_VERTEX] = vertices
	merged[Mesh.ARRAY_NORMAL] = normals
	merged[Mesh.ARRAY_COLOR] = colors
	merged[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, merged)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = _moon_glint_shader_material()
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.visible = false
	instance.set_meta("unmerged", true)
	static_root.add_child(instance)
	_glint_instance = instance
	_glint_last_body_updates = -1


## II-E per-frame glint drive: reads the live Moon state from the
## astronomical sky (strength law there; brightness and moonlight now
## fed by the DayLight sample) and shows/hides the single glint mesh.
## Off (day, Moon down, thick weather, classic sky, shader-free
## renderer) means a hidden node — no draw calls, no shader cost.
## Uniforms upload only when the state actually moves.
func _sync_moon_glint() -> void:
	if not is_instance_valid(_glint_instance) or not is_instance_valid(astronomical_sky) or source == null:
		return
	var frozen := source.season == "winter"
	var updates: int = astronomical_sky.body_updates
	var renderer: String = astronomical_sky.renderer_kind
	if updates == _glint_last_body_updates and frozen == _glint_last_frozen and renderer == _glint_last_renderer:
		return
	_glint_last_body_updates = updates
	_glint_last_frozen = frozen
	_glint_last_renderer = renderer
	var glint: Dictionary = astronomical_sky.moon_glint_state(frozen)
	var strength: float = glint.get("strength", 0.0)
	var moon_dir: Vector3 = glint.get("moon_dir", Vector3.UP)
	var ice: float = glint.get("ice", 0.0)
	var show := strength > 0.01
	if _glint_instance.visible != show:
		_glint_instance.visible = show
	if not show:
		_glint_last_strength = 0.0
		return
	if absf(strength - _glint_last_strength) > 0.002 or moon_dir.distance_squared_to(_glint_last_moon_dir) > 1e-6 or absf(ice - _glint_last_ice) > 0.001:
		var material := _moon_glint_shader_material()
		material.set_shader_parameter("moon_dir", moon_dir)
		material.set_shader_parameter("strength", strength)
		material.set_shader_parameter("ice_factor", ice)
		_glint_last_strength = strength
		_glint_last_moon_dir = moon_dir
		_glint_last_ice = ice


## Day/evening window glass: the legacy pale colour, normally shaded.
func _window_day_material() -> StandardMaterial3D:
	if _window_day_mat == null:
		_window_day_mat = StandardMaterial3D.new()
		_window_day_mat.albedo_color = scenery.window_day_color()
	return _window_day_mat


## Warm window emission colour (polish pass): a softer, less
## saturated amber than the legacy unshaded 1.30/0.92/0.44 — still
## dominant at distance against the cold night, but a glowing pane
## up close instead of a flat HDR sticker. With the MULTIPLY
## emission operator below (color x texture x energy; the default
## ADD operator sums color + texture and blows a bright pane
## texture to white — measured in the polish probe), at energy 1
## with the pane texture (~0.9) this renders near (240, 201, 133)
## versus the legacy clip (255, 235, 112): lower brightness and
## saturation, still clearly lit. Static so tests can pin it
## without a view.
static func window_warm_color() -> Color:
	return Color(0.98, 0.82, 0.54)


## The one warm window material (polish pass): shaded glass plus
## warm emission with the mullion/gradient texture below. The shared
## instance's emission energy is the warmth itself; its albedo
## colour is written by `_window_material_for` (day colour at
## warmth 0 crossfading to the dark night tint by warmth 0.5 — see
## there), starting here at the full-Night tint. One material for
## every warmth, so no extra draw calls; values are only written
## when the quantized intensity changes (see `_sync_night_windows`).
func _window_night_material() -> StandardMaterial3D:
	if _window_warm_mat == null:
		_start_window_bake()
		_window_warm_tex = _window_texture_for_step(20)
		_window_warm_mat = StandardMaterial3D.new()
		_window_warm_mat.albedo_color = _window_day_material().albedo_color * window_albedo_factor(1.0)
		_window_warm_mat.albedo_texture = _window_warm_tex
		_window_warm_mat.emission_enabled = true
		_window_warm_mat.emission = window_warm_color()
		_window_warm_mat.emission_texture = _window_warm_tex
		_window_warm_mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		_window_warm_mat.emission_energy_multiplier = 1.0
	return _window_warm_mat


## Albedo multiplier of the warm glass at a warmth: starts at 1.18
## (compensating the pane texture's ~0.85 average, so the first lit
## step keeps full day-glass brightness), smoothstep-crossfades to
## the dark night tint factor 0.14 by warmth 0.5 and stays there.
## The quadric ease-in keeps the diffuse slow to fade while the
## emission ramps up — the same curve family as the emission
## growth — so the effective pane brightness (diffuse + emission,
## texture included) never drops between adjacent warmth steps.
## The tint keeps the diffuse term a faint glass tint even inside
## a street-lamp light pool (the unshaded amber ignored those
## lights; a plain shaded glass blows out to white there).
static func window_albedo_factor(intensity: float) -> float:
	return lerpf(1.18, 0.14, smoothstep(0.0, 0.5, intensity))


## Pattern contrast of the warm pane texture at a warmth (review P2
## round 3): 0 at warmth 0 (a flat texel, so the pane is exactly the
## smooth day glass — flat 1/1.18 cancels the albedo factor's 1.18
## start), rising smoothly to the full mullion/gradient pattern by
## warmth 1. Baking the full pattern in from the first lit step made
## the mullion brightness jump to ~half in one 1/20 step while the
## emission was still at 5 %.
static func window_texture_contrast(intensity: float) -> float:
	return smoothstep(0.0, 1.0, clampf(intensity, 0.0, 1.0))


## Flat pane texel at zero pattern contrast: 1/1.18, so flat texture
## times the warmth-0 albedo factor (1.18) is exactly the day glass.
const WINDOW_FLAT_TEXEL := 0.8475


## Window pane texture for the warm material: a gentle vertical
## gradient (lit pane brighter at the top, dimmer at the sill) with a
## mullion cross. BoxMesh UVs are a six-face atlas (front face u
## 0..1/3, v 0..0.5), so the bars sit at u = 1/6, 1/2, 5/6 and
## v = 1/4, 3/4 — every face centre gets its cross. One texture on the
## existing single MultiMesh batch: no extra draw calls, no lights.
static func _window_pane_image(brightness: float, contrast: float) -> Image:
	var size := 96
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := clampf(contrast, 0.0, 1.0)
	for y in size:
		var v := (float(y) + 0.5) / float(size)
		var grad := lerpf(1.0, 0.76, v)
		for x in size:
			var u := (float(x) + 0.5) / float(size)
			var m := 1.0
			for bu in [1.0 / 6.0, 0.5, 5.0 / 6.0]:
				if absf(u - bu) < 0.016:
					m = 0.52
			for bv in [0.25, 0.75]:
				if absf(v - bv) < 0.020:
					m = minf(m, 0.62)
			var pattern := clampf(grad * m * brightness, 0.0, 1.0)
			# Contrast ramp (review P2 round 3): mix the pattern toward
			# the flat texel, so at warmth 0 the pane is uniform smooth
			# glass and mullion/gradient fade in gradually with warmth.
			# At contrast 1 this is the original full pattern.
			var s := lerpf(WINDOW_FLAT_TEXEL * brightness, pattern, c)
			image.set_pixel(x, y, Color(s, s, s, 1.0))
	image.generate_mipmaps()
	return image


## Per-task result holder: the worker writes `image`, the main
## thread reads it only after `is_task_completed` (WorkerThreadPool
## has no result getter in Godot 4.7; this is the safe hand-off).
class _WindowImageResult extends RefCounted:
	var image: Image


## One worker task's worth of pane pixels (pure, thread-safe: reads
## only constants and its argument, touches no instance state).
static func _bake_window_step_image(step: int) -> Image:
	return _window_pane_image(1.0, window_texture_contrast(float(step) / 20.0))


## Worker entry point: bake into the task's own holder. Bound as a
## static callable (no lambda captures — measured to crash at engine
## shutdown in this Godot build).
static func _bake_window_step_into(step: int, holder: _WindowImageResult) -> void:
	holder.image = _bake_window_step_image(step)


## Start the per-step worker bakes (review P2 round 5): one pool task
## per 1/20 step, launched at the 3D build / first entry — never on
## first warm use mid-transition. Idempotent; results are adopted on
## the main thread by `_poll_window_bake`.
func _start_window_bake() -> void:
	if _window_bake_started:
		return
	_window_bake_started = true
	_window_images = []
	_window_images.resize(21)
	_window_tex_cache = []
	_window_tex_cache.resize(21)
	_window_task_ids = []
	_window_holders = []
	_window_adopted = []
	for step in 21:
		var holder := _WindowImageResult.new()
		_window_holders.append(holder)
		_window_adopted.append(false)
		var job: Callable = _bake_window_step_into
		_window_task_ids.append(WorkerThreadPool.add_task(job.bind(step, holder)))


## Adopt every finished worker image (main thread only; never blocks).
func _poll_window_bake() -> void:
	if not _window_bake_started:
		return
	for step in 21:
		if _window_adopted[step] or step in _window_hold_steps:
			continue
		var tid: int = int(_window_task_ids[step])
		if tid >= 0 and WorkerThreadPool.is_task_completed(tid):
			_window_images[step] = _window_holders[step].image
			_window_adopted[step] = true
			_window_worker_bakes += 1


func _window_pending_tasks() -> int:
	var n := 0
	for step in _window_task_ids.size():
		if int(_window_task_ids[step]) >= 0 and not _window_adopted[step]:
			n += 1
	return n


## Drop pending bake tasks (3D close): the one place a blocking wait
## is allowed — teardown, never the game loop. Resets the cycle so a
## later 3D entry rebakes from scratch.
func _discard_window_bake_tasks() -> void:
	# Wait for EVERY task (adopted ones included): only then does the
	# pool release the bound callables, so their holders can be freed
	# on this thread. Skipping completed tasks left the pool holding
	# them until shutdown, where dropping them crashed (measured).
	for tid in _window_task_ids:
		if int(tid) >= 0:
			WorkerThreadPool.wait_for_task_completion(int(tid))
	_window_task_ids = []
	_window_holders = []
	_window_adopted = []
	_window_images = []
	_window_tex_cache = []
	_window_bake_started = false
	_window_worker_bakes = 0
	_window_main_bakes = 0
	_window_build_bakes = 0
	_window_step_tex_applied = true
	_window_hold_steps = []


func _exit_tree() -> void:
	_discard_window_bake_tasks()


## ImageTexture for a warmth step: uploads the adopted worker image
## once per step, then swaps references only. Until the worker
## finishes the step, the nearest finished step AT OR BELOW it is
## used (`_window_tex_exact` false — less pattern contrast, never
## more); with none finished yet, null — the caller falls back to
## smooth textureless warm glass. No pixel work and no blocking
## wait on the main thread, ever.
func _window_texture_for_step(step: int) -> ImageTexture:
	_start_window_bake()
	_poll_window_bake()
	_window_tex_exact = _window_images[step] != null
	var use_step := step
	if not _window_tex_exact:
		for i in range(step, -1, -1):
			if _window_images[i] != null:
				use_step = i
				break
		if _window_images[use_step] == null:
			return null
	if _window_tex_cache[use_step] == null:
		_window_main_bakes += 1
		_window_tex_cache[use_step] = ImageTexture.create_from_image(_window_images[use_step])
	return _window_tex_cache[use_step]


## One MultiMesh of every house window from the finished build (II-D3D).
## Rebuilt with the static world; the lamp bake only re-layers it.
func _build_window_batch() -> void:
	# Remove the previous batch first (review P3 round 8): rebuilds
	# must not leave orphaned MultiMeshes in static_root.
	if is_instance_valid(_night_windows):
		if _night_windows.get_parent() != null:
			_night_windows.get_parent().remove_child(_night_windows)
		_night_windows.queue_free()
	_night_windows = null
	# Start the pane bakes at the 3D build (review P2 round 5), so the
	# worker pool finishes them during entry, not mid-transition.
	_start_window_bake()
	if scenery == null or scenery._window_transforms.is_empty():
		return
	var window_mesh := BoxMesh.new()
	window_mesh.size = Vector3(0.22, 0.25, 0.04)
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = window_mesh
	multi.instance_count = scenery._window_transforms.size()
	for i in scenery._window_transforms.size():
		multi.set_instance_transform(i, scenery._window_transforms[i])
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = multi
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_windows_intensity_cached = roundi(_windows_intensity() * 20.0) / 20.0
	_windows_night_cached = _windows_intensity_cached >= 0.98
	# Synchronous bakes at the build (review P2 rounds 7-8): the
	# current step (exact texture from the first frame, so no worker
	# delivery can change brightness at this intensity) and ALWAYS
	# step 1 — the lowest nonzero, nearly flat stand-in covering a
	# Day build (intensity 0 needs no texture) that jumps straight
	# to a warm step before the worker delivers: nearest-lower then
	# still finds step 1 with emission at the requested intensity.
	# ~5 ms per 96x96 image on PC; all other steps stay on the
	# worker pool.
	if _window_images[1] == null:
		_window_images[1] = _bake_window_step_image(1)
		_window_build_bakes += 1
	var build_step := clampi(roundi(_windows_intensity_cached * 20.0), 0, 20)
	if build_step >= 1 and _window_images[build_step] == null:
		_window_images[build_step] = _bake_window_step_image(build_step)
		_window_build_bakes += 1
	batch.material_override = _window_material_for(_windows_intensity_cached)
	static_root.add_child(batch)
	_night_windows = batch


## Warm-window intensity (II-D3D + II-C, review P2): the Morning+Night
## blend weight (manual Day/Evening keep the exact legacy glass, weight 0)
## scaled by the DayLight sample's continuous `window_warmth` (follows the
## lamps: fades out as the morning Sun rises past the lights-off threshold).
## Samples without `window_warmth` fall back to the boolean `lights_on`.
func _windows_intensity() -> float:
	if source == null:
		return 0.0
	var lights := bool(source.lights_on) if "lights_on" in source else false
	var warm_weight := 0.0
	if "day_light_sample" in source:
		var live = source.get("day_light_sample")
		if live is Dictionary and not live.is_empty():
			var blend = live.get("phase_blend", {})
			if blend is Dictionary and not blend.is_empty():
				warm_weight = float(blend.get("morning", 0.0)) + float(blend.get("night", 0.0))
			elif live.has("phase"):
				warm_weight = 1.0 if str(live["phase"]) in ["morning", "night"] else 0.0
			if live.has("window_warmth"):
				return clampf(warm_weight * float(live["window_warmth"]), 0.0, 1.0)
			if live.has("lights_on"):
				lights = bool(live["lights_on"])
			return warm_weight if lights else 0.0
	if source.day_phase in ["morning", "night"]:
		warm_weight = 1.0
	return warm_weight if lights else 0.0


## Window material for a warm intensity (polish pass): the exact
## legacy day glass at zero (manual Day/Evening stay pixel-identical),
## and above that the ONE warm material — emission energy equal to
## the intensity, albedo crossfading from the day colour to the
## dark night tint over warmth 0..0.5 (see `window_albedo_factor`),
## so the pane colour walks day-glass → warm glow without ever
## dipping to near-black at low warmth. Full Night included, so
## the auto transition never swaps shading modes and the
## 0.95 -> 1.0 step is just one more 1/20 emission quantum on the
## same glass. Game callers pass the quantized intensity
## (`_sync_night_windows` fires only on a 1/20 step change), so
## these writes never allocate per frame.
func _window_material_for(intensity: float) -> Material:
	if intensity <= 0.02:
		return _window_day_material()
	var warm := _window_night_material()
	var clamped := clampf(intensity, 0.0, 1.0)
	# Pattern contrast ramp (reviews P2 rounds 3-7): the step's pane
	# texture comes from worker-baked images (started at the 3D
	# build, with the build-time step baked synchronously there);
	# on the main thread this only uploads once per step or swaps
	# references — no texel work, no mipmaps, never a blocking wait.
	# While the worker has not finished the step, the nearest
	# finished step AT OR BELOW it stands in (never higher); with
	# none finished yet at the requested step the legacy day glass
	# shows until the first step image lands (`_sync_night_windows`
	# retries). Smooth textureless warm glass is never used: it
	# changed brightness by the flat texel (~15 %) on delivery.
	var step := clampi(roundi(clamped * 20.0), 0, 20)
	var tex := _window_texture_for_step(step)
	if tex == null:
		_window_step_tex_applied = false
		return _window_day_material()
	_window_step_tex_applied = _window_tex_exact
	warm.emission_energy_multiplier = clamped
	warm.albedo_color = _window_day_material().albedo_color * window_albedo_factor(clamped)
	_window_warm_tex = tex
	warm.albedo_texture = tex
	warm.emission_texture = tex
	return warm


## Warm-window swap: fires when the quantized intensity moves.
func _sync_night_windows() -> void:
	if not is_instance_valid(_night_windows) or source == null:
		return
	var intensity := roundi(_windows_intensity() * 20.0) / 20.0
	if is_equal_approx(intensity, _windows_intensity_cached):
		# Worker images may have landed since the fallback was shown:
		# upgrade to the exact step texture once, without waiting.
		if _windows_intensity_cached > 0.02 and not _window_step_tex_applied:
			_poll_window_bake()
			var want := clampi(roundi(_windows_intensity_cached * 20.0), 0, 20)
			if _window_images.size() == 21 and _window_images[want] != null:
				_night_windows.material_override = _window_material_for(_windows_intensity_cached)
		return
	_windows_intensity_cached = intensity
	_windows_night_cached = intensity >= 0.98
	_night_windows.material_override = _window_material_for(intensity)


func _sync_christmas_lights(evening: bool) -> void:
	# II-D3D: deep night burns the decorations a step brighter; evening
	# (and day) keep the exact legacy materials via the night_boost key.
	var night_boost := source != null and source.day_phase == "night"
	for child in static_root.get_children():
		if not child.has_meta("christmas") or not (child is MeshInstance3D) or child.mesh == null: continue
		for surface in child.mesh.get_surface_count():
			var mat := child.mesh.surface_get_material(surface) as StandardMaterial3D
			if mat != null and mat.emission_enabled and not mat.emission_on_uv2:
				child.mesh.surface_set_material(surface, ChristmasModels.light(mat.albedo_color, evening, night_boost))


func _road_markings(geometry: State.Geometry) -> void:
	var marks := SurfaceTool.new()
	marks.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := 0
	for id in infrastructure.road_curves.size():
		var curve: Curve2D = infrastructure.road_curves[id]
		var line := infrastructure.road_polyline(id)
		var offsets: PackedFloat32Array = line.offsets
		var at := 10.0
		while at + 16 < curve.get_baked_length():
			await yield_if_due()
			var center := curve.sample_baked(at + 8)
			var junction := false
			for other in infrastructure.road_curves.size():
				if other == id: continue
				var road: Curve2D = infrastructure.road_curves[other]
				if road.sample_baked(road.get_closest_offset(center)).distance_to(center) < 35:
					junction = true
					break
			# The zebra bars lie above the centre line; leave the gaps between them
			# free of a white line as well.
			var on_zebra := false
			for crossing in geometry.walkway_road_crossings:
				if crossing.road != id: continue
				if at <= crossing.offset + crossing.half + 0.5 and at + 16.0 >= crossing.offset - crossing.half - 0.5:
					on_zebra = true
					break
			if not junction and not on_zebra:
				# The dash lies on the asphalt's chords: sampled by itself it would
				# sink into them at the foot of a ramp and float over its crest.
				var stops: Array[float] = [at]
				var k := offsets.bsearch(at, false)
				while k < offsets.size() and offsets[k] < at + 16:
					stops.append(offsets[k])
					k += 1
				stops.append(at + 16)
				var points := PackedVector2Array()
				var heights := PackedFloat32Array()
				for stop in stops:
					var on := _on_polyline(line, stop)
					points.append(Vector2(on.x, on.y))
					heights.append(on.z)
				_road_strip(marks, points, 1.1 * SCALE, ROAD_MARK_HEIGHT, heights)
				count += 1
			at += 40
	if count > 0: _surface(marks, Color("e5e3ce"))


func pack_meshes(parent: Node3D, textured := false) -> void:
	# Merge rigid local pieces into one mesh coloured per vertex, so a vehicle
	# or building is one draw call. Animated pivots stay separate children.
	var merged := _Merge.new()
	var atlas: StandardMaterial3D = detail_material() if textured else null
	for child in parent.get_children():
		if textured and child is MeshInstance3D:
			SurfaceDetails.apply(child, atlas, child.get_meta("detail_style", "plain"), options.gravel_style)
		if child is MeshInstance3D and child.mesh != null and merged.add(child, child.transform, self, atlas):
			parent.remove_child(child)
			child.queue_free()
	if not merged.is_empty():
		var packed := merged.instance(atlas if textured else vertex_material())
		if textured: packed.set_meta("surface_details", true)
		parent.add_child(packed)


## A model whose rigid parts merge into one mesh, built once per look.
## Looks with separate parts (none today) keep their own assembled model.
func _shared_model(parent: Node3D, look: String, kind: String, color: Color, build: Callable) -> Node3D:
	var key := [look, kind, color]
	if not _model_meshes.has(key):
		var mesh = _recoloured(look, kind, color, build)
		if mesh == null:
			# A look outside the template rules keeps its own assembled model.
			var built: Node3D = build.call(color)
			pack_meshes(built)
			return built
		_model_meshes[key] = mesh
	var model := Node3D.new()
	parent.add_child(model)
	var node := MeshInstance3D.new()
	node.mesh = _model_meshes[key]
	node.material_override = vertex_material()
	model.add_child(node)
	return model


## Builds a look once per kind in two probe colours. Vertices that follow
## the probe (its colour or the darker trim) take the real colour; all other
## vertices must match in both probes. Null when the look breaks the rule.
func _recoloured(look: String, kind: String, color: Color, build: Callable):
	var key := [look, kind]
	if not _templates.has(key):
		var probes := [_template_arrays(build, PROBE_A), _template_arrays(build, PROBE_B)]
		var roles := PackedByteArray()
		var valid: bool = probes[0] != null and probes[1] != null and probes[0][Mesh.ARRAY_COLOR].size() == probes[1][Mesh.ARRAY_COLOR].size()
		if valid:
			var a: PackedColorArray = probes[0][Mesh.ARRAY_COLOR]
			var b: PackedColorArray = probes[1][Mesh.ARRAY_COLOR]
			roles.resize(a.size())
			for i in a.size():
				if _same(a[i], PROBE_A) and _same(b[i], PROBE_B): roles[i] = 1
				elif _same(a[i], PROBE_A.darkened(0.25)) and _same(b[i], PROBE_B.darkened(0.25)): roles[i] = 2
				elif _same(a[i], b[i]): roles[i] = 0
				else:
					valid = false
					break
		_templates[key] = {"arrays": probes[0], "roles": roles} if valid else null
	var template = _templates[key]
	if template == null: return null
	var arrays: Array = template.arrays.duplicate()
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR].duplicate()
	var roles: PackedByteArray = template.roles
	# Same 8-bit colours the per-colour materials would have produced.
	color = Color.html(color.to_html())
	var trim := Color.html(color.darkened(0.25).to_html())
	for i in colors.size():
		if roles[i] == 1: colors[i] = color
		elif roles[i] == 2: colors[i] = trim
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Stored vertex colours keep 8 bits per channel, truncated: one step apart.
static func _same(a: Color, b: Color) -> bool:
	const STEP := 1.1 / 255.0
	return absf(a.r - b.r) < STEP and absf(a.g - b.g) < STEP and absf(a.b - b.b) < STEP and absf(a.a - b.a) < STEP


func _template_arrays(build: Callable, probe: Color):
	var built: Node3D = build.call(probe)
	pack_meshes(built)
	var parts := built.get_children()
	var arrays = null
	if parts.size() == 1 and parts[0] is MeshInstance3D and parts[0].material_override == vertex_material():
		arrays = parts[0].mesh.surface_get_arrays(0)
	built.get_parent().remove_child(built)
	built.queue_free()
	return arrays


## Shared opaque material; each vertex carries its former material colour.
func vertex_material() -> StandardMaterial3D:
	if _vertex_material == null:
		_vertex_material = StandardMaterial3D.new()
		_vertex_material.vertex_color_use_as_albedo = true
		_vertex_material.vertex_color_is_srgb = true
		_vertex_material.roughness = 0.95
		_vertex_material.metallic_specular = 0.15
		_vertex_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		if shadow_compatibility: ShadowCompatibility.configure_opaque(_vertex_material)
	var specular := BaseMaterial3D.SPECULAR_DISABLED if matte_lighting else BaseMaterial3D.SPECULAR_SCHLICK_GGX
	if _vertex_material.specular_mode != specular: _vertex_material.specular_mode = specular
	return _vertex_material


## Shared walk-pilot material, put on a person instance only while it walks
## or settles (see `person_walk.gd`); cached variants follow
## `matte_lighting` exactly like `vertex_material()` specular mode, and the
## PowerVR shadow-workaround flag `vertex_material()` checks.
## The factory itself enforces the VLACKY-5 device gate: on a
## shadow-workaround device without a verified variant it returns null and
## never creates a `Shader`/`ShaderMaterial`, no matter which caller asks
## (the animated path is additionally gated by `_walk_technique`).
## `force` is the explicit opt-in for desktop capture/test tooling that
## needs the variant material on a non-device GPU; game code never passes it.
func person_walk_material(force := false) -> ShaderMaterial:
	if not force and shadow_compatibility and not PersonWalk.POWERVR_VARIANT_VERIFIED:
		return null
	# Integer variant key (matte = 1, PowerVR = 2): this runs per walking
	# figure per sync, so it must not allocate a string.
	var key := (1 if matte_lighting else 0) | (2 if _walk_powervr_variant() else 0)
	if _person_walk_materials.has(key):
		return _person_walk_materials[key]
	var material := _make_person_walk_material(0.0 if matte_lighting else 0.15)
	_person_walk_materials[key] = material
	return material


## True when the walk shader needs the PowerVR alpha-scissor variant: the
## same `shadow_compatibility` flag `vertex_material()` applies through
## `ShadowCompatibility.configure_opaque`, so both materials always pick
## the same compiler path. Tests and the capture tool force the variant on
## a desktop GPU by setting `view.shadow_compatibility = true` before the
## first walk material is created.
func _walk_powervr_variant() -> bool:
	return shadow_compatibility


## The technique that actually draws the walk right now: the single
## capability decision (`PersonWalk.pick_technique`) fed with the
## requested technique from the options and this device's PowerVR flag
## (the same flag `vertex_material()`/`ShadowCompatibility` use). On
## workaround devices a shader/auto request falls back to rigid parts
## (logged once) because the full shader deterministically crashes the
## PowerVR compiler at first use (VLACKY-5, Moto G73); rigid parts need
## no shader and are safe there. No request -> TECHNIQUE_NONE (static).
func _walk_technique() -> int:
	var requested := String(options.person_walk_request)
	if requested == "off" or requested.is_empty():
		# Cheapest answer first: an off request stays off without
		# normalizing the animated limit on this per-sync hot path.
		return PersonWalk.TECHNIQUE_NONE
	if _walk_animated_limit() == 0:
		# A zero animated limit disables the walk entirely (same as
		# request off: no helper state, slots or pivots are created).
		return PersonWalk.TECHNIQUE_NONE
	var technique: int = PersonWalk.pick_technique(requested, shadow_compatibility)
	if technique == PersonWalk.TECHNIQUE_RIGID and requested != PersonWalk.REQUEST_RIGID \
			and shadow_compatibility and not PersonWalk.POWERVR_VARIANT_VERIFIED \
			and not _walk_fallback_logged:
		_walk_fallback_logged = true
		print("Character walk shader blocked on this device: PowerVR shader compiler crash (VLACKY-5), falling back to rigid parts.")
	return technique


## The effective walk mode name driving figures right now: "" (off),
## "shader" or "rigid" (see `_walk_technique`).
func _walk_mode_effective() -> String:
	match _walk_technique():
		PersonWalk.TECHNIQUE_SHADER:
			return "shader"
		PersonWalk.TECHNIQUE_RIGID:
			return "rigid"
	return ""


## The animal twin of `_walk_technique` (VI-C): the same single
## `PersonWalk.pick_technique` fed with `animal_walk_request`, so an
## animal shader/auto request falls back to rigid parts on the same
## workaround devices (logged once). The shared animated limit applies
## here too: at 0 the animals stay static exactly like the persons.
func _animal_walk_technique() -> int:
	var requested := String(options.animal_walk_request)
	if requested == "off" or requested.is_empty():
		# Cheapest answer first, like `_walk_technique`.
		return PersonWalk.TECHNIQUE_NONE
	if _walk_animated_limit() == 0:
		return PersonWalk.TECHNIQUE_NONE
	var technique: int = PersonWalk.pick_technique(requested, shadow_compatibility)
	if technique == PersonWalk.TECHNIQUE_RIGID and requested != PersonWalk.REQUEST_RIGID \
			and shadow_compatibility and not PersonWalk.POWERVR_VARIANT_VERIFIED \
			and not _animal_fallback_logged:
		_animal_fallback_logged = true
		print("Animal walk shader blocked on this device: PowerVR shader compiler crash (VLACKY-5), falling back to rigid parts.")
	return technique


## The effective animal walk mode name: "" (off), "shader" or "rigid".
func _animal_walk_mode_effective() -> String:
	match _animal_walk_technique():
		PersonWalk.TECHNIQUE_SHADER:
			return "shader"
		PersonWalk.TECHNIQUE_RIGID:
			return "rigid"
	return ""


## Shared VI-C animal walk material for one species, put on a walking
## animal instance only while it holds a slot (see `person_walk.gd` /
## `animal_walk.gd`). The factory enforces the same VLACKY-5 device
## gate as `person_walk_material()`: on a shadow-workaround device
## without a verified variant it returns null and creates nothing.
func animal_walk_material(kind: String, force := false) -> ShaderMaterial:
	if not force and shadow_compatibility and not PersonWalk.POWERVR_VARIANT_VERIFIED:
		return null
	var key := kind + "|" + str((1 if matte_lighting else 0) | (2 if _walk_powervr_variant() else 0))
	if _animal_walk_materials.has(key):
		return _animal_walk_materials[key]
	var material := _make_animal_walk_material(kind, 0.0 if matte_lighting else 0.15)
	_animal_walk_materials[key] = material
	return material


func _make_animal_walk_material(kind: String, specular: float) -> ShaderMaterial:
	var shader := Shader.new()
	var alpha_line := "ALPHA = 1.0;\n\tALPHA_SCISSOR_THRESHOLD = 0.0;\n\t" if _walk_powervr_variant() else ""
	var specular_mode := "" if specular > 0.0 else ", specular_disabled"
	shader.code = AnimalRig.shader_code(kind, _walk_powervr_variant()) \
		.replace("%SPECULAR%", "0.15" if specular > 0.0 else "0.0") \
		.replace("%SPECULAR_MODE%", specular_mode) \
		.replace("%ALPHA_LINE%", alpha_line)
	var mat := ShaderMaterial.new()
	mat.shader = shader
	return mat


## GLSL `vec3(...)` literal for a rig pivot constant (shader placeholders).
static func _glsl_vec3(v: Vector3) -> String:
	return "vec3(%s,%s,%s)" % [v.x, v.y, v.z]


func _make_person_walk_material(specular: float) -> ShaderMaterial:
	var shader := Shader.new()
	var alpha_line := "ALPHA = 1.0;\n\tALPHA_SCISSOR_THRESHOLD = 0.0;\n\t" if _walk_powervr_variant() else ""
	# Matte mirrors `SPECULAR_DISABLED` of the standard material with the
	# render mode, not just SPECULAR = 0: the two take different shading
	# paths in Compatibility (masked A/B diff in the pilot notes).
	var specular_mode := "" if specular > 0.0 else ", specular_disabled"
	shader.code = PersonWalk.SHADER_CODE.replace("%SPECULAR%", "0.15" if specular > 0.0 else "0.0").replace("%SPECULAR_MODE%", specular_mode).replace("%ALPHA_LINE%", alpha_line).replace("%LEG_AMP%", str(PersonWalk.LEG_AMPLITUDE)).replace("%ARM_AMP%", str(PersonWalk.Rig.ARM_AMPLITUDE)).replace("%HIP_H%", str(PersonWalk.HIP_HEIGHT)).replace("%HIP_PIVOT_ZPOS%", _glsl_vec3(PersonWalk.Rig.HIP_PIVOT_ZPOS)).replace("%HIP_PIVOT_ZNEG%", _glsl_vec3(PersonWalk.Rig.HIP_PIVOT_ZNEG)).replace("%SHOULDER_PIVOT_ZPOS%", _glsl_vec3(PersonWalk.Rig.SHOULDER_PIVOT_ZPOS)).replace("%SHOULDER_PIVOT_ZNEG%", _glsl_vec3(PersonWalk.Rig.SHOULDER_PIVOT_ZNEG)).replace("%TOE_X%", str(PersonWalk.FOOT_TOE_LEVER)).replace("%DEFORM%", PersonWalk.DEFORM_MIX if _walk_powervr_variant() else PersonWalk.DEFORM_BRANCH)
	var mat := ShaderMaterial.new()
	mat.shader = shader
	return mat


## The effective animated-figure limit: the requested option normalized
## onto the supported steps (0/8/16/32, hard ceiling 32).
func _walk_animated_limit() -> int:
	if options == null:
		return PersonWalk.MAX_ANIMATED_LIMIT
	return PersonWalk.normalize_animated_limit(int(options.person_walk_max_animated))


func _walk_helper():
	if _person_walk == null:
		_person_walk = PersonWalk.new()
	if options != null:
		# VI-A3 gait switches (defaults: cubic profile, no sway).
		# Debug/art choices: a profile change applies immediately
		# (the swing value jumps; deliberately not smoothed), a sway
		# change forces a pose write past the swing epsilon.
		_person_walk.gait_profile = String(options.person_gait_profile)
		_person_walk.torso_sway_deg = float(options.person_torso_sway_deg)
	return _person_walk


func _is_walk_hidden(id: int) -> bool:
	return _cab_subject != 0 and (id == _cab_subject or _payload_owners.get(id, 0) == _cab_subject)


## Called by `ModelLOD.set_character_lod` right after a person mesh/material
## swap. Only marks the slot selection as needed: a camera jump across a
## LOD boundary switches dozens of figures in one pass, and selecting per
## figure would churn materials dozens of times in a single frame. The
## selection runs once when the pass finishes
## (`on_character_lod_pass_finished`, called by `ModelLOD.update`), still
## before the frame draws, so the cap holds in that same frame and a
## figure switched without a slot ends up plain. A switch inside
## `_sync_payloads` is consumed by that sync's own walk pass.
## Whether a walk-mode change is still waiting for the next sync to
## recreate its models (changed while this view was inactive, e.g. in
## the 2D map). The LOD hooks must not select or attach under the new
## settings on the stale models in that state: on return from the map
## the preparation path runs a LOD pass before the first sync, and
## attaching the new technique there would spawn shader instances for
## every stale holder (decaying ones included) before the rebuild —
## past a simultaneously lowered limit. The mode-change rebuild in
## the next sync owns the switch instead.
func _walk_mode_change_pending() -> bool:
	return _walk_mode_effective() != _walk_mode_on or _animal_walk_mode_effective() != _animal_walk_mode_on


func on_character_lod_switched(_model: Node3D) -> void:
	if _person_walk == null or (_walk_mode_effective() == "" and _animal_walk_mode_effective() == ""):
		return
	if _walk_mode_change_pending():
		return
	_walk_refresh_needed = true


## Called once by `ModelLOD.update` after a LOD pass (any slice of it):
## runs the pending slot selection a single time.
func on_character_lod_pass_finished() -> void:
	if not _walk_refresh_needed:
		return
	_walk_refresh_needed = false
	if _person_walk == null or (_walk_mode_effective() == "" and _animal_walk_mode_effective() == ""):
		return
	if _walk_mode_change_pending():
		return
	_refresh_walk_slots(0.0)


## Destroy every held walk instance immediately (freeing its uniform slot)
## before bulk model teardown drops the helper bookkeeping, so queued-free
## instances cannot double-book slots against same-frame assignments.
func _release_held_walk_instances() -> void:
	if _person_walk == null:
		return
	for hid in _person_walk.holder_ids():
		_person_walk.destroy_held_instance(hid, payloads.get(hid))


## The one place that decides which walking figures hold a walk-animation
## slot (at most the effective animated limit, decaying evictees included).
## Order inside one pass: non-candidates (LOD 2, hidden) release their
## material immediately and evicted holders decay toward neutral keeping
## theirs; only then are seats counted and new holders assigned, so the
## cap never breaks mid-pass and a replacement gets its slot only after
## the evictee's decay released it. Candidates are walking/settling
## persons (person request) and animals (VI-C animal request) in
## LOD 0/1, not hidden in first person; current holders keep
## their seat unless a challenger is closer by more than 15% of distance
## (hysteresis) AND the farthest holder has held its slot for at least
## `PersonWalk.MIN_HOLD_SECONDS` (an orbit must not flap slots). Holders
## whose models already vanished (pending free after a rebuild) still
## count against the cap until forgotten, so assignments stay within the
## bound. Distance-collecting buffers are reused members; with at most
## cap candidates no ordering work happens at all, and above the cap each
## fill/displacement step is a linear scan, never a full sort.
## Drives one `PersonWalk.update` per candidate: releases and losers
## first, then winners (assign/swing).
## The walk material for one pose at its technique (null for rigid,
## which never creates a shader). Person poses keep the exact cached
## `person_walk_material()`; animals get their species material.
## Resolved through `_wc_material_for`'s per-pass kind cache, only
## for figures that may need it (winning shader attaches and
## existing/decaying holders); lookups per candidate per pass would
## only build factory work (and the animal species key) for nothing.
func _pose_walk_material(pose, technique: int):
	if technique == PersonWalk.TECHNIQUE_RIGID:
		return null
	if pose.kind in ANIMAL_KINDS:
		return animal_walk_material(pose.kind)
	return person_walk_material()


## The walk material for one pose through this pass's kind cache:
## resolved lazily on first need (a winning shader attach/restore or
## an existing/decaying holder whose fade keeps sending shader
## parameters), then reused for every other figure of the same kind
## in the pass — at most one factory lookup per kind per pass, keyed
## by the pose's own kind string (no per-candidate key building).
## Rigid techniques resolve to null without touching the factories.
func _wc_material_for(pose, technique: int):
	if technique != PersonWalk.TECHNIQUE_SHADER:
		return null
	if _wc_materials.has(pose.kind):
		return _wc_materials[pose.kind]
	var material = _pose_walk_material(pose, technique)
	_wc_materials[pose.kind] = material
	return material


## Resolves the capability decision once for each family and applies
## the resulting techniques through the same selection and cap.
func _refresh_walk_slots(dt: float) -> void:
	walk_refreshes += 1
	var helper = _walk_helper()
	# Rigid mode never creates the walk shader (not even the material):
	# the helper drives node transforms with the plain material instead.
	# Materials are resolved only for a winning shader attach
	# (`_pose_walk_material`), so a person-only or animal-only pass
	# creates nothing for the other kind.
	var technique: int = _walk_technique()
	var animal_technique: int = _animal_walk_technique()
	var plain_mat := vertex_material()
	_wc_dist.resize(0)
	_wc_id.resize(0)
	_wc_nc.resize(0)
	_wc_dec.resize(0)
	_wc_materials.clear()
	for id in _live_payload_poses:
		var pose: State.PayloadPose = _live_payload_poses[id]
		# Persons and animals (VI-C) are candidates of the one joint
		# selection (one shared effective limit in `helper.slot_count()`):
		# each kind only while its own request resolves to a technique.
		var is_animal_pose := pose.kind in ANIMAL_KINDS
		if pose.kind == "person":
			if technique == PersonWalk.TECHNIQUE_NONE:
				continue
		elif is_animal_pose:
			if animal_technique == PersonWalk.TECHNIQUE_NONE:
				continue
		else:
			continue
		if not (pose.walking or helper.has_state(pose.id)):
			continue
		var mnode: Node3D = payloads.get(pose.id)
		if mnode == null:
			continue
		var supported_animal := is_animal_pose and (pose.owner_id != 0 or not pose.support_kind.is_empty())
		if supported_animal or _is_walk_hidden(pose.id) or int(mnode.get_meta("lod_level", 0)) >= 2:
			_wc_nc.append(pose.id)
			continue
		if helper.is_decaying(pose.id):
			# Fading evictee: not a candidate this pass; it keeps occupying
			# its slot in the seat count below until the fade releases it.
			_wc_dec.append(pose.id)
			continue
		_wc_id.append(pose.id)
		_wc_dist.append(mnode.global_position.distance_squared_to(camera.global_position))
	var count := _wc_id.size()
	_wc_win.resize(count)
	# Surviving bytes from a larger previous candidate set must not leak:
	# a stale 1 would hand its seat to whichever candidate now sits at
	# that index and break the cap in the apply pass below.
	_wc_win.fill(0)
	# Release pass, before any assignment: non-candidates that still walk
	# or settle (LOD 2, hidden in first person) release immediately (their
	# strength keeps tracking, so the dt-0 assignment hook can hand the
	# material straight back when they re-enter candidacy), and decaying
	# evictees fade one step — a fade that reaches zero here frees its
	# seat for this very pass.
	for nid in _wc_nc:
		var wpose: State.PayloadPose = _live_payload_poses.get(nid)
		var wmodel: Node3D = payloads.get(nid)
		if wpose != null and wmodel != null:
			var wtech: int = animal_technique if wpose.kind in ANIMAL_KINDS else technique
			helper.update(wpose, wmodel, dt, false, null, plain_mat, true, wtech)
	for did in _wc_dec:
		var dpose: State.PayloadPose = _live_payload_poses.get(did)
		var dmodel: Node3D = payloads.get(did)
		if dpose != null and dmodel != null:
			var dtech: int = animal_technique if dpose.kind in ANIMAL_KINDS else technique
			# A decaying holder keeps fading its shader parameters, so
			# it still needs its material (through the pass cache).
			helper.update(dpose, dmodel, dt, false, _wc_material_for(dpose, dtech), plain_mat, false, dtech)
	# Seats: current holders among candidates keep theirs; everyone still
	# holding (decaying evictees, phantom holders with lingering state)
	# shrinks the seats left for winners.
	var winner_count := 0
	for i in count:
		if helper.is_holder(_wc_id[i]):
			_wc_win[i] = 1
			winner_count += 1
	var limit := _walk_animated_limit()
	var cap := maxi(limit - (helper.slot_count() - winner_count), 0)
	# Defensive trim (a legacy over-cap state must converge, never assign;
	# trimmed holders fade out through the loser pass below). The trim
	# threshold is the limit itself, not the seat count: decaying
	# evictees still occupy slots, and trimming retained holders down
	# to the seat count would evict figures that must stay (and hand
	# their seats back a pass later). Seats for NEW winners are the
	# separate `cap` above, counted from all occupied slots.
	while winner_count > limit:
		var far_i := -1
		var far_d := -1.0
		for i in count:
			if _wc_win[i] == 1 and _wc_dist[i] > far_d:
				far_d = _wc_dist[i]
				far_i = i
		if far_i < 0:
			break
		_wc_win[far_i] = 0
		winner_count -= 1
	# Fill free seats with the nearest walking challengers (linear scans).
	while winner_count < cap:
		var near_i := -1
		var near_d := INF
		for i in count:
			if _wc_win[i] != 0 or _wc_dist[i] >= near_d:
				continue
			var fpose: State.PayloadPose = _live_payload_poses.get(_wc_id[i])
			if fpose == null or not fpose.walking:
				continue
			near_d = _wc_dist[i]
			near_i = i
		if near_i < 0:
			break
		_wc_win[near_i] = 1
		winner_count += 1
	# Hysteresis + minimum hold: a challenger displaces the farthest
	# *eligible* holder only when it is closer by more than 15% of linear
	# distance (factor 0.85^2 = 0.7225 on squared distances) and that
	# holder has held its slot for at least the minimum hold time. The
	# challenger is only marked pending (win = 2): the evicted holder
	# fades out in the loser pass still occupying its slot, and the fill
	# above hands the freed seat to the nearest challenger in the pass
	# where the fade released it — never in this one.
	# Count holders still decaying in `_wc_dec` and pre-mark that many
	# nearest non-holders as pending, so already-decaying holders satisfy
	# waiting closer challengers instead of triggering one extra eviction
	# per frame. Skip eviction while still over the cap (e.g. a live
	# limit decrease).
	var still_decaying := 0
	for did in _wc_dec:
		if helper.is_holder(did):
			still_decaying += 1
	var can_evict: bool = helper.slot_count() <= limit
	if can_evict:
		for _v in still_decaying:
			var pending_i := -1
			var pending_d := INF
			for i in count:
				if _wc_win[i] != 0 or _wc_dist[i] >= pending_d:
					continue
				var ppose: State.PayloadPose = _live_payload_poses.get(_wc_id[i])
				if ppose == null or not ppose.walking:
					continue
				pending_d = _wc_dist[i]
				pending_i = i
			if pending_i < 0:
				break
			_wc_win[pending_i] = 2
	while can_evict:
		var far_i := -1
		var far_d := -1.0
		for i in count:
			if _wc_win[i] != 1 or not helper.is_holder(_wc_id[i]) or _wc_dist[i] <= far_d:
				continue
			var hpose: State.PayloadPose = _live_payload_poses.get(_wc_id[i])
			if hpose == null or not hpose.walking:
				continue
			if helper.hold_time_of(_wc_id[i]) < PersonWalk.MIN_HOLD_SECONDS:
				continue
			far_d = _wc_dist[i]
			far_i = i
		if far_i < 0:
			break
		var near_i := -1
		var near_d := INF
		for i in count:
			if _wc_win[i] != 0 or _wc_dist[i] >= near_d:
				continue
			var npose: State.PayloadPose = _live_payload_poses.get(_wc_id[i])
			if npose == null or not npose.walking:
				continue
			near_d = _wc_dist[i]
			near_i = i
		if near_i < 0 or near_d >= far_d * 0.7225:
			break
		_wc_win[far_i] = 0
		_wc_win[near_i] = 2
	# Apply: losers first (evicted holders start fading, pending
	# challengers and other non-holders track strength only), then
	# winners assign and swing.
	for pass_win in [0, 1]:
		for i in count:
			if (int(_wc_win[i]) == 1) != (pass_win == 1):
				continue
			var cpose: State.PayloadPose = _live_payload_poses.get(_wc_id[i])
			var cmodel: Node3D = payloads.get(_wc_id[i])
			if cpose == null or cmodel == null:
				continue
			var ctech: int = animal_technique if cpose.kind in ANIMAL_KINDS else technique
			# The walk material is dereferenced only by a winning
			# shader attach/restore and by an existing holder fading
			# through the loser pass; both resolve lazily through the
			# per-kind pass cache. Losers without a slot (and every
			# rigid figure) pass null and create nothing.
			var cmaterial = null
			if pass_win == 1 or helper.is_holder(cpose.id):
				cmaterial = _wc_material_for(cpose, ctech)
			helper.update(cpose, cmodel, dt, pass_win == 1, cmaterial, plain_mat, false, ctech)
	# Same-pass height: the frame was placed before this selection (and
	# before a LOD pass that may have swapped the material under us), so
	# reconcile the ground-contact correction with the strength each
	# figure now actually renders — otherwise one frame draws the plain
	# LOD 2 model sunken by the old correction (and vice versa on assign).
	for wid in _wc_id:
		_apply_walk_height_correction(wid)
	for wid in _wc_nc:
		_apply_walk_height_correction(wid)
	for wid in _wc_dec:
		_apply_walk_height_correction(wid)


## Reconcile one payload frame's vertical origin with the walk strength it
## now renders: adjust by the correction delta since the frame was placed
## (`PayloadKey.walk_corr`), never below the surface height.
func _apply_walk_height_correction(id: int) -> void:
	var key: PayloadKey = _payload_keys.get(id)
	var pose: State.PayloadPose = _live_payload_poses.get(id)
	var model: Node3D = payloads.get(id)
	if key == null or pose == null or model == null or _person_walk == null:
		return
	# Passengers never received the correction in their frame (see the
	# placement pass), so there is nothing to reconcile for them —
	# adjusting by the decay delta would lift a seated figure.
	if pose.owner_id != 0:
		return
	if pose.kind in ANIMAL_KINDS and not pose.support_kind.is_empty():
		return
	var look = _payload_looks.get(id)
	var lift: float = look.ground_lift if look != null else 0.0
	# Same compensation as the placement pass: the rabbit keeps its
	# bob (its stored correction stays 0), every other animated kind
	# follows the strength it actually renders.
	var bob: float = pose.walk_bob
	if pose.kind in ANIMAL_KINDS and not AnimalRig.bob_compensated(pose.kind):
		bob = 0.0
	var new_corr: float = (lift + bob) * _person_walk.rendered_strength(id, model)
	if new_corr == key.walk_corr:
		return
	model.transform.origin.y = maxf(model.transform.origin.y + (key.walk_corr - new_corr), pose.height)
	key.walk_corr = new_corr


## After a rebuild: merge every rigid static mesh into a few meshes per
## region. Moving barrier arms are left untouched.
func _merge_static() -> void:
	var regions: Dictionary = {}
	var textured_regions: Dictionary = {}
	var stack: Array = [[static_root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var entry: Array = stack.pop_back()
		await yield_if_due()
		# A node put away meanwhile, or waiting for it, does not belong to the picture.
		if not is_instance_valid(entry[0]) or entry[0].is_queued_for_deletion(): continue
		for child in entry[0].get_children():
			if child.is_queued_for_deletion(): continue
			if child.has_meta("animated") or child.has_meta("merged") or child.has_meta("unmerged"): continue
			var transform: Transform3D = entry[1] * child.transform if child is Node3D else entry[1]
			if child is MeshInstance3D and child.mesh != null:
				var cell := Vector3i(floori(transform.origin.x / MERGE_REGION), floori(transform.origin.z / MERGE_REGION), child.cast_shadow)
				if child.get_meta("surface_details", false):
					if not textured_regions.has(cell): textured_regions[cell] = _Merge.new()
					if textured_regions[cell].add(child, transform, self, detail_material()):
						child.get_parent().remove_child(child)
						child.queue_free()
					continue
				if not regions.has(cell): regions[cell] = _Merge.new()
				if regions[cell].add(child, transform, self):
					child.get_parent().remove_child(child)
					child.queue_free()
			elif child is Node3D and not child is GeometryInstance3D:
				stack.append([child, transform])
	await yield_if_due()
	for cell in regions:
		var node: MeshInstance3D = regions[cell].instance(vertex_material())
		node.cast_shadow = cell.z
		static_root.add_child(node)
	for cell in textured_regions:
		var node: MeshInstance3D = textured_regions[cell].instance(detail_material())
		node.cast_shadow = cell.z
		node.set_meta("surface_details", true)
		static_root.add_child(node)


class _Merge:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var uvs := PackedVector2Array()

	func is_empty() -> bool: return indices.is_empty()

	## Painted-in shading: a darker foot (where the wall meets the ground) and a
	## slightly darker top edge (under the roof's overhang), by the vertex's height
	## within its own mesh. `strength` is Vector2(foot, eaves) in 0..1. The mesh needs
	## vertices at those heights, hence the subdivided wall boxes.
	func _bake_ao(first: int, source: PackedVector3Array, box: AABB, strength: Vector2) -> void:
		if box.size.y <= 0.0001: return
		for i in source.size():
			var t := clampf((source[i].y - box.position.y) / box.size.y, 0.0, 1.0)
			var shade := 1.0 - strength.x * (1.0 - smoothstep(0.0, 0.35, t)) - strength.y * smoothstep(0.82, 1.0, t)
			colors[first + i] = colors[first + i] * Color(shade, shade, shade, 1.0)

	## Appends plain colour surfaces, or the selected shared atlas with its UVs.
	func add(node: MeshInstance3D, transform: Transform3D, view, atlas: StandardMaterial3D = null) -> bool:
		var mesh: Mesh = node.mesh
		for i in mesh.get_surface_count():
			var mat = node.material_override if node.material_override != null else mesh.surface_get_material(i)
			if atlas != null and mat == atlas: continue
			if mat == view.vertex_material(): continue
			if not ShadowCompatibility.is_opaque(mat) or mat.albedo_texture != null or mat.shading_mode != BaseMaterial3D.SHADING_MODE_PER_PIXEL: return false
		var normal_basis := transform.basis.inverse().transposed()
		for i in mesh.get_surface_count():
			if mesh is ArrayMesh and mesh.surface_get_primitive_type(i) != Mesh.PRIMITIVE_TRIANGLES: return false
		for i in mesh.get_surface_count():
			var mat: StandardMaterial3D = node.material_override if node.material_override != null else mesh.surface_get_material(i)
			var arrays: Array = mesh.surface_get_arrays(i)
			var source: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var base := vertices.size()
			vertices.append_array(transform * source)
			if arrays[Mesh.ARRAY_NORMAL] != null:
				for n in Transform3D(normal_basis, Vector3.ZERO) * (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array): normals.append(n.normalized())
			else:
				for v in source: normals.append(Vector3.UP)
			var first_color := colors.size()
			if (mat == view.vertex_material() or (atlas != null and mat == atlas)) and arrays[Mesh.ARRAY_COLOR] != null: colors.append_array(arrays[Mesh.ARRAY_COLOR])
			else:
				var plain := PackedColorArray()
				plain.resize(source.size())
				plain.fill(mat.albedo_color)
				colors.append_array(plain)
			if node.has_meta("bake_ao"): _bake_ao(first_color, source, mesh.get_aabb(), node.get_meta("bake_ao"))
			if atlas != null: uvs.append_array(arrays[Mesh.ARRAY_TEX_UV])
			if arrays[Mesh.ARRAY_INDEX] != null:
				for index in arrays[Mesh.ARRAY_INDEX]: indices.append(base + index)
			else:
				for index in source.size(): indices.append(base + index)
		return true

	func instance(material: Material) -> MeshInstance3D:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		if not uvs.is_empty(): arrays[Mesh.ARRAY_TEX_UV] = uvs
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = material
		return node
