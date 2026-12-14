extends SceneTree
## Reproducible visual set for Astronomical Sky III (Milky Way band,
## planets and shared SkyVisibility): one dense village (track + train
## + station, houses with lit windows and lamps, road + cars, pond lake
## with boat and pier -- the proven tools/asky2_final_capture.gd scene)
## shot at 1600x900 in real window (NEVER --headless: nothing renders
## there and the process hangs). Every 3D shot sets
## view.model_lod_enabled = true (project rule).
##
## Groups (--only=<group>, default all):
##   mw          Fixed locality (49 N, 16 E) and fixed cab camera
##               (azimuth 140 deg, pitch 24 deg up): spring/summer/
##               autumn/winter moonless nights, summer new vs full
##               Moon, summer evening twilight emergence, Milky Way
##               styles A/B/C, plus shader-free (standard) twins shot
##               last in a fresh standard-first scene.
##   planets     Venus morning/evening star, Mars/Jupiter near
##               opposition, Saturn, Mercury at elongation and the
##               2026-06-08 Venus+Jupiter conjunction; the cab is posed
##               on each planet from Planets.all_planets().
##   atmosphere  Rich-world night scenes: summer village + Milky Way,
##               winter night, cab in the village, dense village at
##               full Moon, lake with boats, fog/rain/snow at night.
##   baseline039 Stage III twins of the 0.39.0 comparison (same world,
##               cameras and instants as the TEMP baseline script run
##               against main 7f42449): summer new-Moon overview,
##               evening twilight at Venus, cab at full Moon.
##   timelapse   24 frames across the 2026-07-13 summer evening
##               (Sun +0.5 deg down to -17 deg, Venus evening star and
##               the emerging summer Milky Way in one fixed frame).
##
## Every frame is gated on the effective JD (rejected when over one
## minute off the desired instant) and recorded into metadata.json in
## the output folder: real date/local time, locality, camera text plus
## the numeric camera_pos / camera_forward / camera_pitch_deg /
## camera_yaw_deg read from the live Camera3D, variant,
## renderer, Sun/Moon state and, per shot, all five naked-eye planets
## with id, vmag, alt/az, elongation and the 2D pixel position the
## gallery annotates (Camera3D.unproject_position on the sky sphere).
## Instants were picked with the game's own SunMoon/Planets models
## (2026 new moons 2026-01-18/04-16/07-13, full 2026-07-28; Mars
## opposition 2025-01-16, Jupiter 2026-01-10, Saturn 2025-09-21;
## Venus+Jupiter 1.9 deg apart 2026-06-08 22:00 local).
## Needs a real renderer:
##   godot --path <project> --resolution 1600x900 \
##     --script res://tools/asky3_capture.gd -- \
##     --output=<folder> [--only=mw|planets|atmosphere|baseline039|timelapse]
## Default output: %TEMP%\vlacky-asky3-renders. Renders, timelapse and
## the gallery belong to %TEMP% only, never to the repository: --output
## is validated before the first write (a path inside the project,
## inside user:// or outside %TEMP% is refused with exit code 2).
## Every shot records its own git_revision in metadata.json (for the
## 0.39.0-vs-Etapa-III pairing); a later --only run merges back only
## previous shots of the same revision, never stale shots of another
## revision under the new top-level one. Publication is atomic: shots
## land in <name>.<run_id>.tmp.png files first, and only at the end of
## a completed run are they renamed onto their final names followed by
## metadata.json (via metadata.json.<run_id>.tmp) — an interrupted run
## of another revision never overwrites a live PNG under the still
## published metadata (a stale other-revision metadata.json is removed
## before the first write instead). Every write target is checked
## segment by segment under %TEMP% (DirAccess.is_link: symlinks and
## junctions are refused). Before every non-automatic shot
## DayLight is deterministically resampled (day_auto off + forced
## sample + view sync) so the previous shot can never leak its
## landscape lighting into the next one.

const Main := preload("res://scripts/main.gd")
const Support := preload("res://tests/test_support.gd")
const SunMoon := preload("res://scripts/astronomy/sun_moon.gd")
const Planets := preload("res://scripts/astronomy/planets.gd")
const SkyMath := preload("res://scripts/astronomy/sky_math.gd")
const ConstellationCatalog := preload("res://scripts/astronomy/constellation_catalog.gd")

const LAT := 49.0
const LON := 16.0
## Fixed Milky Way camera (cab pose): azimuth/pitch shared by every mw
## shot so seasons, Moonlight and styles compare directly.
const MW_AZ := 140.0
const MW_PITCH := 24.0
const IMAGE_W := 1600
const IMAGE_H := 900

var destination := ""
var only := ""
var world
var sky_state
## Desired UTC JD of the pinned instant being framed (0 = no gate).
## _shot refuses to save a frame whose effective JD differs by more
## than one minute (paused clock must never freeze a custom instant).
var _desired_jd := 0.0
var _shot_local := ""
var _shot_offset := 60
var _cur_season := "summer"
var _cur_weather := "clear"
var _rejected := 0
## Whether the pinned instant is an explicit automatic pin (set by
## _pin_auto_instant/_pin_auto_jd, cleared by _pin_manual_instant).
## Automatic and timelapse shots keep the live automatic DayLight;
## every other shot deterministically resamples manual DayLight in
## _shot so no previous shot leaks landscape lighting into it.
var _shot_auto := false
## Accumulated metadata.json content (merged with any previous run).
var _meta := {"shots": {}}
## Git revision of this capture run, stamped on every shot record;
## previous runs merge back only when their per-shot revision matches.
var _current_revision := ""
## Normalized %TEMP% root (set by _validate_destination); every write
## target must stay segment-wise under it with no link segment.
var _temp_root := ""
## Per-run folder/suffix for unique final shot paths (`runs/<run_id>/...`)
## and atomic metadata replacement so an interrupted run never touches
## previous PNGs or publishes half-renamed output (review 5).
var _run_id := ""


func _initialize() -> void:
	run.call_deferred()


func _wanted(group: String) -> bool:
	return only.is_empty() or only == group


func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			destination = arg.trim_prefix("--output=")
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
	if destination.is_empty():
		var temp_env := OS.get_environment("TEMP")
		if temp_env.is_empty():
			temp_env = OS.get_environment("TMP")
		destination = temp_env.path_join("vlacky-asky3-renders") if not temp_env.is_empty() else "vlacky-asky3-renders"
	if not _validate_destination():
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(destination)
	_current_revision = _git_revision()
	_ensure_run_id()
	if not _load_metadata():
		quit(1)
		return
	AudioServer.set_bus_mute(0, true)
	world = await Support.fresh_world(self, null)
	root.size = Vector2i(IMAGE_W, IMAGE_H)
	sky_state = world.sky_state
	_populate_village()
	await _frames(8)
	world.set_simulation_paused(true)
	world._set_weather("clear")
	_cur_weather = "clear"
	world._set_season("summer")
	_cur_season = "summer"
	world.world_state.notify_edited()
	print("ASKY3 world: %d tracks, %d trains, %d features, %d cars, %d boats, lakes=%d" % [
		world._tracks.size(), world._trains.size(), world._features.size(),
		world._cars.size(), world._boats.size(), world._streams.lakes.size()])
	if _wanted("mw"):
		await _g_mw()
	if _wanted("planets"):
		await _g_planets()
	if _wanted("atmosphere"):
		await _g_atmosphere()
	if _wanted("baseline039"):
		await _g_baseline039()
	if _wanted("timelapse"):
		await _g_timelapse()
	if _wanted("constellations"):
		await _g_constellations()
	if _wanted("mw") or _wanted("planets"):
		await _standard_session()
	for player in world.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
	world.queue_free()
	await process_frame
	# Atomic metadata publication (review 5): all PNGs of this run were
	# already written to unique final paths under runs/<run_id>/ without
	# overwriting any previous PNG, so publishing metadata.json atomically
	# flips readers from the previous snapshot to the new one.
	_save_metadata()
	print("ASKY3 renders written to ", destination, " rejected=", _rejected)
	quit(1 if _rejected > 0 else 0)


## Refuses any --output that is not a %TEMP% folder: user:// paths,
## paths inside the project checkout and paths outside %TEMP% are
## rejected before the first write (review 2). Relative paths resolve
## against the project directory, so they are refused too unless they
## land in %TEMP%.
func _validate_destination() -> bool:
	if destination.is_empty() or destination.begins_with("user://") or destination.begins_with("res://"):
		push_error("ASKY3 refused --output (empty, user:// or res://): %s" % destination)
		return false
	var temp_raw := OS.get_environment("TEMP")
	if temp_raw.strip_edges().is_empty():
		temp_raw = OS.get_environment("TMP")
	if temp_raw.strip_edges().is_empty():
		push_error("ASKY3 refused --output: neither %%TEMP%% nor %%TMP%% is set")
		return false
	var dest_abs := destination
	if not dest_abs.is_absolute_path():
		dest_abs = ProjectSettings.globalize_path("res://").path_join(dest_abs)
	# Normalize ".." segments (and duplicate separators) BEFORE the
	# containment checks, so a path like %TEMP%\..\project cannot
	# slip past the prefix test in its un-normalized form.
	dest_abs = dest_abs.replace("\\", "/").simplify_path().trim_suffix("/")
	var project_dir := ProjectSettings.globalize_path("res://").replace("\\", "/").simplify_path().trim_suffix("/")
	var temp_dir := temp_raw.replace("\\", "/").simplify_path().trim_suffix("/")
	# Containment compares lowercased copies (Windows paths are
	# case-insensitive); the stored destination keeps its own case.
	var dest_cmp := dest_abs.to_lower()
	var project_cmp := project_dir.to_lower()
	var temp_cmp := temp_dir.to_lower()
	if dest_cmp == project_cmp or dest_cmp.begins_with(project_cmp + "/"):
		push_error("ASKY3 refused --output inside the project checkout: %s (use %%TEMP%%)" % destination)
		return false
	if dest_cmp != temp_cmp and not dest_cmp.begins_with(temp_cmp + "/"):
		push_error("ASKY3 refused --output outside %%TEMP%%: %s" % destination)
		return false
	_temp_root = temp_dir
	# A lexical %TEMP% prefix is not enough: an existing segment below
	# %TEMP% may be a symlink/junction escaping elsewhere (review 4).
	var bad_segment := _link_segment_of(dest_abs, true)
	if not bad_segment.is_empty():
		push_error("ASKY3 refused --output through a symlink/junction under %%TEMP%%: %s (segment %s)" % [destination, bad_segment])
		return false
	destination = dest_abs
	return true


## Unique suffix for this run's temporary files (unix time + tick +
## pid never repeats within a capture session, so two runs in the
## same second still publish disjoint temporary names).
func _ensure_run_id() -> String:
	if _run_id.is_empty():
		_run_id = "%d_%d_%d" % [int(Time.get_unix_time_from_system()), Time.get_ticks_msec(), OS.get_process_id()]
	return _run_id


func _norm_abs(path: String) -> String:
	return path.replace("\\", "/").simplify_path().trim_suffix("/")


## Godot 4.7 API verified against the editor binary: DirAccess.is_link
## is an instance method (DirAccess.open(parent).is_link(path)); it
## detects junctions as reparse points but reports false for a file
## merely reached THROUGH a linked directory — hence the segment walk.
func _is_link_at(path_abs: String) -> bool:
	var parent := DirAccess.open(path_abs.get_base_dir())
	if parent == null:
		return false
	return parent.is_link(path_abs)


## First link segment of `path_abs` at or below %TEMP% (the offending
## prefix), or the path itself when it lies outside %TEMP%, or "" when
## every existing segment is a plain entry. With include_final=false
## the last segment is skipped (used before unlinking that entry).
## Non-existent segments are plain by definition and pass.
func _link_segment_of(path_abs: String, include_final := true) -> String:
	var norm := _norm_abs(path_abs)
	if _temp_root.is_empty():
		return norm
	var norm_cmp := norm.to_lower()
	var root_cmp := _temp_root.to_lower()
	if norm_cmp != root_cmp and not norm_cmp.begins_with(root_cmp + "/"):
		return norm
	var rel := norm.substr(_temp_root.length())
	var parts := rel.split("/", false)
	var probe := _temp_root
	for i in parts.size():
		if i == parts.size() - 1 and not include_final:
			break
		probe = probe + "/" + parts[i]
		if _is_link_at(probe):
			return probe
	return ""


## Gate for EVERY write of this tool (PNG temp files, the publish
## renames and metadata.json): refuses any target outside %TEMP% and
## any target whose existing path below %TEMP% contains a symlink or
## junction segment, including the final file segment itself.
func _check_write_target(path_abs: String) -> bool:
	var bad := _link_segment_of(path_abs, true)
	if not bad.is_empty():
		push_error("ASKY3 refused write through a symlink/junction or outside %%TEMP%%: %s (segment %s)" % [path_abs, bad])
		print("REFUSED WRITE ", path_abs, " segment=", bad)
		return false
	return true


## Full git revision of the project this capture runs against (the
## metadata pairing checks pin the 0.39.0 baseline to main 7f42449).
func _git_revision() -> String:
	var out: Array = []
	var code := OS.execute("git", ["-C", ProjectSettings.globalize_path("res://"), "rev-parse", "HEAD"], out, true)
	if code == 0 and not out.is_empty():
		return str(out[0]).strip_edges()
	return ""


## The one dense village shared by every group (verbatim proven scene
## of tools/asky2_final_capture.gd _populate_village): straight track
## with a train at the west end, a station on the track, two rows of
## houses with lamps between road and track, a road with two cars, and
## a pond lake with a pier and a boat.
func _populate_village() -> void:
	world.record_object_history = false
	var track = Main.Track.new()
	var curve := Curve2D.new()
	curve.add_point(Vector2(250, 640))
	curve.add_point(Vector2(1750, 640))
	track.use_curve(curve, false)
	world._track_layer.add_child(track)
	world._tracks.append(track)
	world._network.refresh()
	world._place_train(Vector2(320, 640))
	world._select_tool(Main.Toolbar.Action.STATION)
	world._begin_station_placement(Vector2(1120, 640))
	world._update_station_preview(Vector2(1120, 640))
	world._finish_station_placement()
	if world._all_stations().is_empty():
		world._select_tool(Main.Toolbar.Action.SMALL_STATION)
		world._begin_station_placement(Vector2(1120, 640))
		world._update_station_preview(Vector2(1120, 640))
		world._finish_station_placement()
	print("ASKY3 stations=", world._all_stations().size())
	world._roads.replace([PackedVector2Array([Vector2(220, 430), Vector2(1780, 430)])])
	world._select_tool(Main.Toolbar.Action.CAR)
	world._place_car(Vector2(660, 430))
	world._place_car(Vector2(1240, 430))
	var lake := PackedVector2Array()
	for i in 28:
		var angle := TAU * float(i) / 28.0
		lake.append(Vector2(1420, 250) + Vector2(cos(angle) * 190.0, sin(angle) * 105.0))
	world._streams.lakes.append(lake)
	world._streams.refresh()
	for pier_at in [Vector2(1420, 362), Vector2(1232, 250), Vector2(1420, 138)]:
		if _kind_count("pier") > 0:
			break
		world._select_tool(Main.Toolbar.Action.PIER)
		world._begin_feature(pier_at)
		print("PIER try at=", pier_at, " valid=", world._feature_valid, " access_empty=", world._feature_preview.access().is_empty())
		world._finish_feature()
	print("ASKY3 piers=", _kind_count("pier"))
	world._place_boat(Vector2(1420, 250))
	for i in 13:
		var x := 560.0 + float(i) * 68.0
		_place(Main.Toolbar.Action.TOWNHOUSE if i % 2 == 0 else Main.Toolbar.Action.COTTAGE, Vector2(x, 585))
		_place(Main.Toolbar.Action.COTTAGE if i % 2 == 0 else Main.Toolbar.Action.TOWNHOUSE, Vector2(x + 34.0, 695))
		if i % 2 == 0:
			_place(Main.Toolbar.Action.LAMP, Vector2(x + 18, 618))
			_place(Main.Toolbar.Action.LAMP, Vector2(x + 48, 662))
	_place(Main.Toolbar.Action.FARM, Vector2(340, 515))
	_place(Main.Toolbar.Action.LAMP, Vector2(480, 465))
	_place(Main.Toolbar.Action.LAMP, Vector2(1330, 465))
	world._select_tool(Main.Toolbar.Action.HAND)
	world.world_state.notify_edited()
	var kinds := {}
	for feature in world._features:
		kinds[feature.kind] = int(kinds.get(feature.kind, 0)) + 1
	print("ASKY3 village kinds=", kinds)


func _place(action: int, at: Vector2) -> void:
	world._select_tool(action)
	world._begin_feature(at)
	world._finish_feature()


func _kind_count(kind: String) -> int:
	var count := 0
	for feature in world._features:
		if feature.kind == kind:
			count += 1
	return count


func _frames(count: int) -> void:
	for i in count:
		await process_frame
		await RenderingServer.frame_post_draw


func _apply_season(season: String) -> void:
	world._set_season(season)
	world.world_state.notify_edited()
	_cur_season = season


func _apply_weather(weather: String) -> void:
	world._set_weather(weather)
	_cur_weather = weather


func _load_metadata() -> bool:
	var path := destination.path_join("metadata.json")
	if not FileAccess.file_exists(path):
		return true
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return true
	var parsed = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary and parsed.get("shots") is Dictionary:
		# Merge back only previous shots stamped with THIS run's
		# revision (review 3): an --only run must never re-publish
		# shots from another revision under the new top-level
		# git_revision written by _save_metadata. Legacy records
		# without a per-shot revision are dropped, not inherited.
		var kept := {}
		var dropped := 0
		for shot_name in (parsed["shots"] as Dictionary).keys():
			var entry = (parsed["shots"] as Dictionary)[shot_name]
			if entry is Dictionary and not _current_revision.is_empty() \
					and str(entry.get("git_revision", "")) == _current_revision:
				kept[shot_name] = entry
			else:
				dropped += 1
		_meta = parsed
		_meta["shots"] = kept
		print("ASKY3 merged ", kept.size(), " previous shots of revision ", _current_revision.substr(0, 7), " (dropped ", dropped, " stale)")
		# Review 4-5: metadata of another revision MUST be removed BEFORE
		# the first write of this run; if removal fails, abort immediately
		# so stale records cannot survive.
		var top_meta = parsed.get("meta")
		var top_revision := str(top_meta.get("git_revision", "")) if top_meta is Dictionary else ""
		var stale := dropped > 0 or (not top_revision.is_empty() and not _current_revision.is_empty() and top_revision != _current_revision)
		if stale:
			if not _discard_stale_metadata(path):
				return false
	return true


## Removes the previous run's metadata.json itself (never through a
## linked parent). Returns true on success; failure aborts the run.
func _discard_stale_metadata(path: String) -> bool:
	var bad := _link_segment_of(path, false)
	if not bad.is_empty():
		push_error("ASKY3 refused removing stale metadata through a link or outside %%TEMP%%: %s (segment %s)" % [path, bad])
		return false
	var err := DirAccess.remove_absolute(path)
	if err == OK:
		print("ASKY3 removed stale metadata.json of another revision before the first write")
		return true
	push_error("ASKY3 could not remove stale metadata.json (%s): error %d" % [path, err])
	return false


## Atomically replaces `final_path` with `tmp_path` without first deleting
## `final_path` (Godot's DirAccess.rename_absolute deletes the target first
## on Windows). Uses OS-atomic MoveFileExW / POSIX rename via Python's
## os.replace; failure leaves the previous metadata.json untouched (review 6).
static func _atomic_replace(tmp_path: String, final_path: String) -> bool:
	var out: Array = []
	var code := OS.execute("python", ["-c", "import os, sys; os.replace(sys.argv[1], sys.argv[2])", tmp_path, final_path], out, true)
	return code == 0


func _save_metadata() -> void:
	if _current_revision.is_empty():
		_current_revision = _git_revision()
	var revision := _current_revision
	_meta["meta"] = {
		"tool": "tools/asky3_capture.gd",
		"git_revision": revision,
		"git_short": revision.substr(0, 7) if revision.length() >= 7 else revision,
		"lat_deg": LAT,
		"lon_deg": LON,
		"image_size": [IMAGE_W, IMAGE_H],
	}
	# Atomic metadata publication (review 4): write the run-scoped
	# temporary file, then rename it over metadata.json in one step —
	# readers only ever see the previous complete file or the new one.
	var final_path := destination.path_join("metadata.json")
	var tmp_path := destination.path_join("metadata.json.%s.tmp" % _ensure_run_id())
	if not _check_write_target(tmp_path) or not _check_write_target(final_path):
		_rejected += 1
		push_error("ASKY3 metadata.json NOT published: unsafe write target")
		return
	var file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		_rejected += 1
		push_error("ASKY3 metadata.json NOT published: cannot open %s" % tmp_path)
		return
	file.store_string(JSON.stringify(_meta, "\t"))
	file.close()
	if not _atomic_replace(tmp_path, final_path):
		_rejected += 1
		push_error("ASKY3 metadata.json NOT published: atomic replace to %s failed" % final_path)


## The paused simulation freezes SkyTime at the pause instant, so the
## capture unfreezes only the sky clock (traffic stays stopped) and
## forces each pin explicitly; _shot verifies the effective JD.
func _unfreeze_sky_clock() -> void:
	sky_state.time.clock_paused = false
	sky_state.time.time_paused = false


func _desired_for(year: int, month: int, day: int, hour: int, minute: int, offset: int) -> float:
	_desired_jd = SkyMath.julian_date(year, month, day, hour, minute, 0.0, offset)
	_shot_local = "%04d-%02d-%02d %02d:%02d" % [year, month, day, hour, minute]
	_shot_offset = offset
	return _desired_jd


func _jd_delta_min() -> float:
	if _desired_jd <= 0.0:
		return 0.0
	return absf(float(sky_state.resolve_jd_utc()) - _desired_jd) * 1440.0


func _pin_manual_instant(phase: String, year: int, month: int, day: int, hour: int, minute: int, offset: int) -> void:
	_shot_auto = false
	world._set_day_phase(phase)
	world.world_state.day_light_sample = {}
	sky_state.sky_mode = "astronomical"
	sky_state.set_custom_datetime(year, month, day, hour, minute, 0.0, offset)
	_desired_for(year, month, day, hour, minute, offset)
	_unfreeze_sky_clock()
	_snap_sky()
	print("PIN manual %s desired_jd=%.5f effective_jd=%.5f delta_min=%.3f" % [phase, _desired_jd, float(sky_state.resolve_jd_utc()), _jd_delta_min()])


func _pin_auto_instant(year: int, month: int, day: int, hour: int, minute: int, offset: int) -> void:
	_shot_auto = true
	sky_state.sky_mode = "astronomical"
	sky_state.set_custom_datetime(year, month, day, hour, minute, 0.0, offset)
	_desired_for(year, month, day, hour, minute, offset)
	_unfreeze_sky_clock()
	world.set_day_auto(true)
	world._refresh_day_light(true)
	_snap_sky()
	print("PIN auto desired_jd=%.5f effective_jd=%.5f delta_min=%.3f phase=%s" % [_desired_jd, float(sky_state.resolve_jd_utc()), _jd_delta_min(), str(world.world_state.day_light_sample.get("phase", "?"))])


## Pin at a UTC JD (twilight scans): civil fields at the given offset.
func _pin_auto_jd(jd_utc: float, offset: int) -> void:
	var f := SkyMath.calendar_from_julian_date(jd_utc + float(offset) / 1440.0)
	_pin_auto_instant(int(f["year"]), int(f["month"]), int(f["day"]), int(f["hour"]), int(f["minute"]), offset)


func _snap_sky() -> void:
	if world.view_mode == null or world.view_mode.view == null:
		return
	sky_state.time.set_clock_events("", {})
	sky_state.time._manual_anchor_jd = 0.0
	world._day_sample_timer = -9999.0
	var sky = world.view_mode.view.astronomical_sky
	if sky != null:
		sky.snap_to(world.world_state)


## First JD on the civil date where the Sun descends to `target`
## altitude (evening scan in 3-minute steps from 15:00 local).
func _jd_sun_eve(year: int, month: int, day: int, offset: int, target: float) -> float:
	var jd := SkyMath.julian_date(year, month, day, 15, 0, 0.0, offset)
	for i in 420:
		if float(SunMoon.sun_state(jd, LAT, LON)["alt_deg"]) <= target:
			return jd
		jd += 3.0 / 1440.0
	return 0.0


## First JD on the civil date where the Sun climbs to `target`
## altitude (morning scan in 3-minute steps from 01:00 local).
func _jd_sun_morn(year: int, month: int, day: int, offset: int, target: float) -> float:
	var jd := SkyMath.julian_date(year, month, day, 1, 0, 0.0, offset)
	for i in 420:
		if float(SunMoon.sun_state(jd, LAT, LON)["alt_deg"]) >= target:
			return jd
		jd += 3.0 / 1440.0
	return 0.0


func _planet_at(jd: float, key: String) -> Dictionary:
	for p in Planets.all_planets(jd, LAT, LON):
		if str(p.get("body_key", "")) == key:
			return p
	return {}


## Forces a manual-mode DayLight sample at the pinned instant.
## _snap_sky cleared the clock events and the manual anchor (so the
## pin resolves through the custom datetime); a bare
## _refresh_day_light(true) would rebuild the anchor from the events
## but keep the stale manual elapsed, resolving anchor+stale ≠ the
## pinned JD (measured: ~1 day off, every manual shot rejected).
## Rebuilding the events for the pinned date and re-anchoring the
## elapsed onto the desired JD first (SkyTime's own
## set_manual_elapsed_for_jd) makes the forced sample — and every
## later resolve this shot — land exactly on the pin.
func _resample_manual_day_light() -> void:
	world.set_day_auto(false)
	world._ensure_day_events()
	var target_jd := _desired_jd if _desired_jd > 0.0 else float(sky_state.resolve_jd_utc())
	sky_state.time.set_manual_elapsed_for_jd(target_jd)
	world._refresh_day_light(true)
	print("DAYLIGHT %s desired_jd=%.5f effective_jd=%.5f delta_min=%.3f" % [
		"manual", _desired_jd, float(sky_state.resolve_jd_utc()), _jd_delta_min()])
	if world.view_mode != null and world.view_mode.view != null:
		world.view_mode.view.sync(0.0)


## Saves the frame (after the JD gate) and records its metadata,
## including per-planet pixel positions projected through the live
## camera onto the sky sphere (the gallery annotates from these,
## without any production planetarium).
func _shot(name: String, group: String, label: String, camera_desc: String, subdir := "") -> void:
	# Deterministic landscape lighting (review 2): except for explicit
	# automatic/timelapse pins, force manual DayLight off-auto and
	# resample it now, then sync the view once — the previous shot
	# (often an automatic pin) must never tint this shot's landscape,
	# so 0.39.0-vs-Etapa-III twins share identical ground light.
	if not _shot_auto and world != null:
		_resample_manual_day_light()
	# Settle: the shader Milky Way visibility fades toward its target
	# (0.55/s) and planet sampling is throttled in real time, so a
	# handful of frames can still show the previous instant's sky.
	await _frames(150)
	if _desired_jd > 0.0 and _jd_delta_min() > 1.0:
		_rejected += 1
		# Never publish stale metadata from an earlier run for a
		# rejected shot (merged _meta would otherwise keep it).
		(_meta["shots"] as Dictionary).erase(name)
		push_error("REJECT %s: effective JD %.5f differs from desired %.5f by %.1f min" % [name, float(sky_state.resolve_jd_utc()), _desired_jd, _jd_delta_min()])
		print("REJECT %s delta_min=%.1f" % [name, _jd_delta_min()])
		return
	var image := root.get_texture().get_image()
	# Unique per-run final path (review 5): never overwrites or deletes any
	# PNG referenced by an earlier metadata.json, so an interrupted run
	# leaves previous published outputs completely intact until _save_metadata
	# atomically swaps metadata.json.
	var rel := "runs/" + _ensure_run_id() + "/" + (subdir + "/" if not subdir.is_empty() else "") + name + ".png"
	var path := destination.path_join(rel)
	if not _check_write_target(path):
		_rejected += 1
		(_meta["shots"] as Dictionary).erase(name)
		push_error("REFUSED WRITE %s: unsafe target under %%TEMP%%" % name)
		print("REFUSED %s unsafe write target" % name)
		return
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var error := image.save_png(path)
	if error != OK:
		# A failed write counts into the exit code and publishes no
		# metadata (and drops any stale merged entry for this shot).
		_rejected += 1
		(_meta["shots"] as Dictionary).erase(name)
		push_error("SAVE FAILED %s: save_png error %d -> %s" % [name, error, path])
		print("%s %s ERROR %d" % [name, image.get_size(), error])
		return
	print("%s %s OK" % [name, image.get_size()])
	_record_meta(name, rel, group, label, camera_desc)


func _record_meta(name: String, rel: String, group: String, label: String, camera_desc: String) -> void:
	var jd: float = sky_state.resolve_jd_utc()
	var sun_state: Dictionary = SunMoon.sun_state(jd, LAT, LON)
	var moon_state: Dictionary = SunMoon.moon_state(jd, LAT, LON)
	var cam = world.view_mode.view.camera
	var cam_pos: Vector3 = cam.global_position
	var fwd: Vector3 = -cam.global_basis.z
	var vp: Vector2 = cam.get_viewport().get_visible_rect().size
	var planets_meta: Array = []
	for p in Planets.all_planets(jd, LAT, LON):
		var dir: Vector3 = p["dir"]
		var dot := fwd.dot(dir)
		var pixel = null
		var in_frame := false
		if dot > 0.05:
			var px: Vector2 = cam.unproject_position(cam_pos + dir * 200.0)
			pixel = {"x": px.x, "y": px.y}
			in_frame = px.x >= 0.0 and px.x < vp.x and px.y >= 0.0 and px.y < vp.y
		planets_meta.append({
			"id": str(p.get("id", "")),
			"body_key": str(p.get("body_key", "")),
			"vmag": float(p.get("vmag", 99.0)),
			"alt_deg": float(p.get("alt_deg", -90.0)),
			"alt_apparent_deg": float(p.get("alt_apparent_deg", -90.0)),
			"az_deg": float(p.get("az_deg", -1.0)),
			"elongation_deg": float(p.get("elongation_deg", -1.0)),
			"elongation_east": bool(p.get("elongation_east", false)),
			"visible_estimate": bool(p.get("visible_estimate", false)),
			"pixel": pixel,
			"in_frame": in_frame,
			"cam_dot": dot,
		})
	var sky_node = world.view_mode.view.astronomical_sky
	var renderer := "n/a"
	if sky_node != null:
		renderer = str(sky_node.get("renderer_kind"))
	if _current_revision.is_empty():
		_current_revision = _git_revision()
	(_meta["shots"] as Dictionary)[name] = {
		"file": rel,
		"git_revision": _current_revision,
		"group": group,
		"scene": "husta vesnice 49N 16E (tools/asky3_capture.gd)",
		"label": label,
		"camera": camera_desc,
		# Real numeric camera pose from the live Camera3D (review 4):
		# the gallery pairs baselines by these values (forward angle
		# <= 0.5 deg), never by the description text alone. Yaw is the
		# compass azimuth of the forward vector (0 = -Z/north,
		# 90 = +X/east); pitch is its elevation above the horizon.
		"camera_pos": [cam_pos.x, cam_pos.y, cam_pos.z],
		"camera_forward": [fwd.x, fwd.y, fwd.z],
		"camera_pitch_deg": rad_to_deg(asin(clampf(fwd.y, -1.0, 1.0))),
		"camera_yaw_deg": fposmod(rad_to_deg(atan2(fwd.x, -fwd.z)), 360.0),
		"local_time": _shot_local,
		"utc_offset_minutes": _shot_offset,
		"desired_jd": _desired_jd,
		"effective_jd": jd,
		"delta_min": _jd_delta_min(),
		"season": _cur_season,
		"weather": _cur_weather,
		"milky_way_style": str(sky_state.get("milky_way_style")),
		"milky_way_variant": str(sky_state.effective_milky_way_variant()),
		"moon_style": str(sky_state.get("moon_style")),
		"renderer": renderer,
		"constellation_lines_mode": str(sky_state.get("constellation_lines_mode")),
		"constellation_art_mode": str(sky_state.get("constellation_art_mode")),
		"constellation_style": str(sky_state.get("constellation_style")),
		"constellation_scope": str(sky_state.get("constellation_scope")),
		"constellation_selected": str(sky_state.get("constellation_selected")),
		"sun_alt_deg": float(sun_state.get("alt_deg", 0.0)),
		"sun_az_deg": float(sun_state.get("az_deg", 0.0)),
		"moon_alt_deg": float(moon_state.get("alt_deg", -90.0)),
		"moon_az_deg": float(moon_state.get("az_deg", -1.0)),
		"moon_k": float(moon_state.get("k", 0.0)),
		"viewport_size": [vp.x, vp.y],
		"planets": planets_meta,
	}
	# No metadata write here (review 4): metadata.json is published
	# atomically at the end of the run, after _publish_pending().
	_debug_sky(name)
	print("META %s jd=%.5f sun_alt=%.1f moon_k=%.3f planets_in_frame=%s" % [
		name, jd, float(sun_state.get("alt_deg", 0.0)), float(moon_state.get("k", 0.0)),
		",".join(planets_meta.filter(func(q): return bool(q["in_frame"])).map(func(q): return str(q["body_key"])))])


## Capture-side evidence for the deep-sky layers at save time (the
## shader Milky Way must show _mw_vis ~1 and a visible layer at a
## moonless night pin; anything else is a production finding).
func _debug_sky(name: String) -> void:
	var sky_node = world.view_mode.view.astronomical_sky
	if sky_node == null:
		print("MWDEBUG %s no sky node" % name)
		return
	var mw_layer = sky_node.get("milky_way_layer")
	var pl_layer = sky_node.get("planet_layer")
	var mw_txt := "layer=null"
	if mw_layer != null:
		var uni = null
		var mat = mw_layer.get("material")
		if mat != null and mat is ShaderMaterial:
			uni = (mat as ShaderMaterial).get_shader_parameter("visibility")
		mw_txt = "kind=%s vis=%.3f node_visible=%s mesh_visible=%s uniform=%s" % [
			str(mw_layer.get("renderer_kind")), float(mw_layer.get("_visibility")),
			str(mw_layer.get("visible")),
			str(mw_layer.mesh_instance.visible) if mw_layer.mesh_instance != null else "null",
			str(uni)]
	var pl_txt := "layer=null"
	if pl_layer != null:
		pl_txt = "kind=%s visible_count=%s" % [str(pl_layer.get("renderer_kind")), str(pl_layer.get("_visible_count"))]
	print("MWDEBUG %s mw_vis=%.3f mw_target=%s | MW %s | PLANETS %s" % [
		name, float(sky_node.get("_mw_vis")),
		str((sky_node.get("_sky_vis") as Dictionary).get("milky_way_visibility", -1.0)), mw_txt, pl_txt])


func _ready_3d() -> void:
	for i in 300:
		await process_frame
		if world.view_mode.active() and not world.view_mode.preparing:
			return
	push_error("3D view did not finish preparing")


## First 3D entry of a switch: force model LOD (project rule for every
## 3D render) and hide the controls for clean shots.
func _enter_3d() -> void:
	world.view_mode.view.model_lod_enabled = true
	world._toolbar.visible = false
	world.view_mode._controls.visible = false


func _to_3d() -> void:
	world.set_view_mode(1)
	await _ready_3d()
	_enter_3d()


## The shared village overview (asky2_final_capture.gd _frame_overview).
func _frame_overview() -> void:
	var mode = world.view_mode
	mode._yaw = -2.97
	mode.landscape_lift = 0.22
	mode._focus = mode.View.point(Vector2(1050, 580), 1.2)
	mode._distance = 15.0
	mode._update_camera(0.0)


## West shore of the pond lake looking across the water toward the
## true Moon azimuth of the pinned instant (the analytic glint path).
func _frame_lake() -> void:
	var jd: float = sky_state.resolve_jd_utc()
	var moon_state = SunMoon.moon_state(jd, LAT, LON)
	print("LAKE frame malt=%.1f maz=%.1f k=%.3f" % [float(moon_state["alt_deg"]), float(moon_state["az_deg"]), float(moon_state["k"])])
	var mode = world.view_mode
	mode._yaw = -deg_to_rad(float(moon_state["az_deg"]))
	mode.landscape_lift = 0.07
	mode._focus = mode.View.point(Vector2(1330, 250), 0.4)
	mode._distance = 9.0
	mode._update_camera(0.0)


func _enter_cab() -> void:
	world._select_tool(Main.Toolbar.Action.HAND)
	await _to_3d()
	var train_id: int = world._trains[0].cars[0].get_instance_id()
	world.view_mode.set_mode(2, train_id)
	await _frames(10)


## Pose the cab camera at a compass azimuth and pitch above horizon.
func _pose_cab(az_deg: float, pitch_deg: float) -> void:
	world.view_mode._look_yaw = deg_to_rad(az_deg) - PI / 2.0 - world.view_mode._cab_angle
	world.view_mode._look_pitch = deg_to_rad(pitch_deg) - world.view_mode._cab_pitch
	world.view_mode._update_camera(0.0)
	print("POSE az=%.1f pitch=%.1f" % [az_deg, pitch_deg])


## Cab pose on a planet: centred on its azimuth, pitched so the
## planet sits in the upper frame with landscape below (low planets
## get a near-level camera).
func _pose_planet(p: Dictionary) -> void:
	var alt := float(p["alt_deg"])
	var drop := 22.0 if alt > 35.0 else (13.0 if alt > 20.0 else 4.0)
	_pose_cab(float(p["az_deg"]), clampf(alt - drop, 0.0, 55.0))


## MW group: one fixed cab camera (azimuth MW_AZ, pitch MW_PITCH)
## over the village for every seasonal/Moon/style comparison. Night
## stills pin the manual "night" phase at the true new/full instants
## (2026-01-18, 04-16, 07-13 new; 07-28 full; autumn 2026-10-10
## 02:30 so the Cygnus-Perseus band stands in the south-east).
## Etapa IV-A/B evidence (2026-12-14): Leo and Orion as stage series
## (stars only -> lines -> artwork styles A/B/C), one hero shot each for
## Velká medvědice, Labuť, Pegas, Velký pes and Drak, one neighbouring-
## constellations common view and one standard-fallback shot. All pins
## sit within days of the 2026 new moons (Apr 17, Jan 18, Jul 14,
## Oct 10) so the Moon does not wash the figures out.
func _g_constellations() -> void:
	await _enter_cab()
	sky_state.milky_way_enabled = true
	sky_state.milky_way_style = "auto"
	await _constellation_series("leo", "Leo", 2026, 4, 15, 23, 0, 120)
	await _constellation_series("orion", "Ori", 2026, 1, 15, 22, 0, 60)
	await _constellation_hero("uma", "UMa", 2026, 4, 15, 23, 0, 120)
	await _constellation_hero("cygnus", "Cyg", 2026, 7, 16, 23, 30, 120)
	await _constellation_hero("pegasus", "Peg", 2026, 10, 11, 22, 0, 120)
	await _constellation_hero("canis_major", "CMa", 2026, 1, 15, 21, 0, 60)
	await _constellation_hero("draco", "Dra", 2026, 7, 16, 23, 30, 120)
	# Neighbouring constellations in one frame: Pegas + Andromeda with
	# kids lines everywhere and all kids artwork (style B).
	await _pin_manual_instant("night", 2026, 10, 11, 22, 0, 120)
	_pose_between(["Peg", "And"])
	_set_constellation_modes("all", "all", "B", "kids", "Peg")
	await _shot("peg_and_common", "constellations", "Pegas a Andromeda v jednom pohledu (dětský scope, spojnice+art B)", "cab společný pohled Pegas/Andromeda")
	# One standard-fallback frame (Leo, style B) on the shader pin.
	await _pin_manual_instant("night", 2026, 4, 15, 23, 0, 120)
	_pose_constellation("Leo")
	var sky_node = world.view_mode.view.astronomical_sky
	sky_state.sky_renderer_request = "standard"
	if sky_node != null:
		sky_node.set_renderer_kind("standard")
	_set_constellation_modes("selected", "selected", "B", "full", "Leo")
	await _shot("leo_standard", "constellations", "Lev styl B, standardní fallback bez shaderu", "cab Lev standard")
	sky_state.sky_renderer_request = "shader"
	if sky_node != null:
		sky_node.set_renderer_kind("shader")
	_set_constellation_modes("off", "off", "B", "kids", "")


## Five-stage series for one constellation at a pinned new-moon night:
## stars only, selected lines, then artwork styles A, B, C (selected
## lines stay on through the art stages).
func _constellation_series(prefix: String, id: String, year: int, month: int, day: int, hour: int, minute: int, offset: int) -> void:
	await _pin_manual_instant("night", year, month, day, hour, minute, offset)
	_pose_constellation(id)
	var name_cs := str(_constellation_catalog().get_entry(id).get("name_cs", id))
	_set_constellation_modes("off", "off", "B", "full", "")
	await _shot(prefix + "_stars", "constellations", "%s jen hvězdy" % name_cs, "cab %s" % id)
	_set_constellation_modes("selected", "off", "B", "full", id)
	await _shot(prefix + "_lines", "constellations", "%s + spojnice" % name_cs, "cab %s" % id)
	for style_v in ["A", "B", "C"]:
		_set_constellation_modes("selected", "selected", style_v, "full", id)
		await _shot(prefix + "_art_" + style_v.to_lower(), "constellations",
			"%s + ilustrace styl %s" % [name_cs, style_v], "cab %s" % id)


## Single hero frame: selected lines + style-B artwork at the pose.
func _constellation_hero(prefix: String, id: String, year: int, month: int, day: int, hour: int, minute: int, offset: int) -> void:
	await _pin_manual_instant("night", year, month, day, hour, minute, offset)
	_pose_constellation(id)
	var name_cs := str(_constellation_catalog().get_entry(id).get("name_cs", id))
	_set_constellation_modes("selected", "selected", "B", "full", id)
	await _shot(prefix + "_hero", "constellations", "%s spojnice + ilustrace B" % name_cs, "cab %s" % id)


## The sky's own loaded constellation catalog (3D already entered).
func _constellation_catalog():
	var sky_node = world.view_mode.view.astronomical_sky
	if sky_node != null and sky_node.constellation_layer != null and sky_node.constellation_layer.catalog != null:
		return sky_node.constellation_layer.catalog
	var catalog = ConstellationCatalog.new()
	catalog.load_catalog()
	return catalog


## Applies a constellation configuration to SkyState (the preference
## source the sky syncs from each frame) and to the live layer.
func _set_constellation_modes(lines: String, art: String, style_v: String, scope_v: String, selected: String) -> void:
	sky_state.constellation_lines_mode = lines
	sky_state.constellation_art_mode = art
	sky_state.constellation_style = style_v
	sky_state.constellation_scope = scope_v
	sky_state.constellation_selected = selected
	var sky_node = world.view_mode.view.astronomical_sky
	if sky_node != null:
		sky_node.set_constellation_lines_mode(lines)
		sky_node.set_constellation_art_mode(art)
		sky_node.set_constellation_style(style_v)
		sky_node.set_constellation_scope(scope_v)
		sky_node.set_constellation_selected(selected)


## Poses the cab camera so the constellation's reference direction
## sits ~16 deg above frame centre (landscape strip stays at the
## bottom edge for orientation).
func _pose_constellation(id: String) -> void:
	var jd: float = sky_state.resolve_jd_utc()
	var basis := SkyMath.j2000_to_world_basis(jd, LAT, LON, true)
	var entry: Dictionary = _constellation_catalog().get_entry(id)
	var dir: Vector3 = (basis * (entry["ref_dir"] as Vector3)).normalized()
	var altaz := SkyMath.world_dir_to_alt_az(dir)
	var alt_deg := rad_to_deg(altaz.x)
	_pose_cab(rad_to_deg(altaz.y), clampf(alt_deg - 16.0, -70.0, 75.0))
	print("CONSTELLATION pose %s alt=%.1f az=%.1f jd=%.5f" % [id, alt_deg, rad_to_deg(altaz.y), jd])


## Poses toward the midpoint direction of several constellations.
func _pose_between(ids: Array) -> void:
	var jd: float = sky_state.resolve_jd_utc()
	var basis := SkyMath.j2000_to_world_basis(jd, LAT, LON, true)
	var catalog = _constellation_catalog()
	var sum := Vector3.ZERO
	for id in ids:
		sum += basis * (catalog.get_entry(str(id))["ref_dir"] as Vector3)
	var dir := sum.normalized()
	var altaz := SkyMath.world_dir_to_alt_az(dir)
	_pose_cab(rad_to_deg(altaz.y), clampf(rad_to_deg(altaz.x) - 14.0, -70.0, 75.0))
	print("CONSTELLATION pose between %s alt=%.1f az=%.1f" % [str(ids), rad_to_deg(altaz.x), rad_to_deg(altaz.y)])


func _g_mw() -> void:
	world.set_day_auto(false)
	_apply_weather("clear")
	sky_state.sky_mode = "astronomical"
	sky_state.moon_style = "B"
	sky_state.milky_way_enabled = true
	sky_state.planets_enabled = true
	sky_state.milky_way_style = ""
	await _enter_cab()
	var cam_desc := "kabina vlaku na západě vesnice, azimut %.0f°, náklon %.0f° nahoru" % [MW_AZ, MW_PITCH]
	var seasons := [
		["mw_spring_new", "spring", [2026, 4, 16, 23, 30, 120], "Jaro — nov 16. 4. 2026 23:30 (protistřední rameno zapadá na SZ, na jihu slabé)"],
		["mw_summer_new", "summer", [2026, 7, 13, 23, 30, 120], "Léto — nov 13. 7. 2026 23:30 (Střelec/Labuť)"],
		["mw_autumn_new", "autumn", [2026, 10, 10, 2, 30, 120], "Podzim — nov 10. 10. 2026 02:30 (Labuť/Perseus na JV)"],
		["mw_winter_new", "winter", [2026, 1, 18, 23, 30, 60], "Zima — nov 18. 1. 2026 23:30 (zimní rameno Orion)"],
	]
	for spec in seasons:
		_apply_season(str(spec[1]))
		await _frames(30)
		var d: Array = spec[2]
		_pin_manual_instant("night", int(d[0]), int(d[1]), int(d[2]), int(d[3]), int(d[4]), int(d[5]))
		_pose_cab(MW_AZ, MW_PITCH)
		await _frames(8)
		await _shot(str(spec[0]), "mw", str(spec[3]), cam_desc)
	# Same season and camera: full Moon washes the band out.
	_apply_season("summer")
	await _frames(30)
	_pin_manual_instant("night", 2026, 7, 28, 23, 30, 120)
	_pose_cab(MW_AZ, MW_PITCH)
	await _frames(8)
	await _shot("mw_summer_full", "mw", "Léto — úplněk 28. 7. 2026 23:30 (stejná kamera jako nov)", cam_desc)
	# Styles A/B/C at the summer new Moon, same instant and camera.
	_pin_manual_instant("night", 2026, 7, 13, 23, 30, 120)
	for style in ["A", "B", "C"]:
		sky_state.milky_way_style = style
		_pose_cab(MW_AZ, MW_PITCH)
		await _frames(10)
		await _shot("mw_summer_style_" + style.to_lower(), "mw", "Léto nov — styl Mléčné dráhy " + style, cam_desc + ", varianta " + style)
	sky_state.milky_way_style = ""
	# Evening twilight emergence on the same camera (automatic time:
	# the real Sun at -13.5 deg, where SkyVisibility gives the band
	# ~0.34 -- emerging, not yet full; at -9 deg it is still 0).
	var jd_twilight := _jd_sun_eve(2026, 7, 13, 120, -13.5)
	print("MW twilight jd=%.5f local=%s" % [jd_twilight, _shot_local])
	_pin_auto_jd(jd_twilight, 120)
	_pose_cab(MW_AZ, MW_PITCH)
	await _frames(8)
	await _shot("mw_summer_twilight", "mw", "Letní večerní soumrak (Slunce −13,5°) — vynořování Mléčné dráhy", cam_desc)
	world.set_day_auto(false)
	world.view_mode.set_mode(0)


## Planets group: automatic pins (twilight follows the real Sun),
## cab posed on each body from Planets.all_planets() at the instant.
## Dates from the game ephemeris probe (see file header).
func _g_planets() -> void:
	_apply_weather("clear")
	sky_state.sky_mode = "astronomical"
	sky_state.milky_way_enabled = true
	sky_state.planets_enabled = true
	await _enter_cab()
	# Venus morning star: 2025-05-10 at Sun -7 deg (western elongation,
	# alt ~7 deg in the east; Saturn ~8 deg away in the same frame).
	_apply_season("spring")
	await _frames(30)
	var jd_morn := _jd_sun_morn(2025, 5, 10, 120, -7.0)
	_pin_auto_jd(jd_morn, 120)
	var venus_m := _planet_at(jd_morn, "venus")
	print("VENUS_MORNING alt=%.1f az=%.1f mag=%.2f elong=%.1f" % [float(venus_m["alt_deg"]), float(venus_m["az_deg"]), float(venus_m["vmag"]), float(venus_m["elongation_deg"])])
	_pose_planet(venus_m)
	await _frames(8)
	await _shot("planets_venus_morning", "planets", "Venuše jako Jitřenka — ranní soumrak 10. 5. 2025 (západní elongace)", "kabina, míří na Venuši (az %.0f°, výška %.0f°)" % [float(venus_m["az_deg"]), float(venus_m["alt_deg"])])
	# Venus evening star + Mercury: 2026-06-15 at Sun -7 deg.
	_apply_season("summer")
	await _frames(30)
	var jd_eve := _jd_sun_eve(2026, 6, 15, 120, -7.0)
	_pin_auto_jd(jd_eve, 120)
	var venus_e := _planet_at(jd_eve, "venus")
	var mercury := _planet_at(jd_eve, "mercury")
	print("EVENING venus alt=%.1f az=%.1f mag=%.2f | mercury alt=%.1f az=%.1f mag=%.2f elong=%.1f" % [
		float(venus_e["alt_deg"]), float(venus_e["az_deg"]), float(venus_e["vmag"]),
		float(mercury["alt_deg"]), float(mercury["az_deg"]), float(mercury["vmag"]), float(mercury["elongation_deg"])])
	_pose_planet(venus_e)
	await _frames(8)
	await _shot("planets_venus_evening", "planets", "Venuše jako Večernice — večerní soumrak 15. 6. 2026 (východní elongace)", "kabina, míří na Venuši (az %.0f°, výška %.0f°)" % [float(venus_e["az_deg"]), float(venus_e["alt_deg"])])
	_pose_planet(mercury)
	await _frames(8)
	await _shot("planets_mercury", "planets", "Merkur za soumraku — východní elongace 15. 6. 2026 nízko na SZ", "kabina, míří na Merkur (az %.0f°, výška %.0f°)" % [float(mercury["az_deg"]), float(mercury["alt_deg"])])
	# Venus+Jupiter conjunction 2026-06-08 22:00 (1.9 deg apart).
	_pin_auto_instant(2026, 6, 8, 22, 0, 120)
	var venus_c := _planet_at(_desired_jd, "venus")
	var jupiter_c := _planet_at(_desired_jd, "jupiter")
	_pose_cab((float(venus_c["az_deg"]) + float(jupiter_c["az_deg"])) * 0.5, clampf((float(venus_c["alt_deg"]) + float(jupiter_c["alt_deg"])) * 0.5 - 4.0, 0.0, 55.0))
	await _frames(8)
	await _shot("planets_conjunction_venus_jupiter", "planets", "Seskupení Venuše + Jupiter (1,9°) — 8. 6. 2026 22:00", "kabina, míří mezi Venuši a Jupiter na SZ")
	# Mars near opposition, Jupiter opposition, Saturn opposition.
	_apply_season("winter")
	await _frames(30)
	_pin_auto_instant(2025, 1, 16, 22, 0, 60)
	var mars := _planet_at(_desired_jd, "mars")
	_pose_planet(mars)
	await _frames(8)
	await _shot("planets_mars", "planets", "Mars u opozice — 16. 1. 2025 22:00 (mag %.1f)" % float(mars["vmag"]), "kabina, míří na Mars (az %.0f°, výška %.0f°)" % [float(mars["az_deg"]), float(mars["alt_deg"])])
	_pin_auto_instant(2026, 1, 10, 22, 0, 60)
	var jupiter := _planet_at(_desired_jd, "jupiter")
	_pose_planet(jupiter)
	await _frames(8)
	await _shot("planets_jupiter", "planets", "Jupiter u opozice — 10. 1. 2026 22:00 (mag %.1f)" % float(jupiter["vmag"]), "kabina, míří na Jupiter (az %.0f°, výška %.0f°)" % [float(jupiter["az_deg"]), float(jupiter["alt_deg"])])
	_apply_season("autumn")
	await _frames(30)
	_pin_auto_instant(2025, 9, 21, 22, 0, 120)
	var saturn := _planet_at(_desired_jd, "saturn")
	_pose_planet(saturn)
	await _frames(8)
	await _shot("planets_saturn", "planets", "Saturn u opozice — 21. 9. 2025 22:00 (mag %.1f)" % float(saturn["vmag"]), "kabina, míří na Saturn (az %.0f°, výška %.0f°)" % [float(saturn["az_deg"]), float(saturn["alt_deg"])])
	world.set_day_auto(false)
	world.view_mode.set_mode(0)


## Atmosphere group on the rich world: landscape-overview night
## scenes (summer Milky Way, winter snow, dense village at full
## Moon), the cab inside the village, the pond lake at full Moon,
## and fog/rain/snow at the summer new Moon (Milky Way attenuation
## against the clear twin atmosphere_summer_mw).
func _g_atmosphere() -> void:
	world.set_day_auto(false)
	_apply_weather("clear")
	sky_state.sky_mode = "astronomical"
	sky_state.moon_style = "B"
	sky_state.milky_way_enabled = true
	sky_state.planets_enabled = true
	sky_state.milky_way_style = ""
	await _to_3d()
	await _frames(20)
	_apply_season("summer")
	await _frames(30)
	_pin_manual_instant("night", 2026, 7, 13, 23, 30, 120)
	_frame_overview()
	await _frames(8)
	await _shot("atmosphere_summer_mw", "atmosphere", "Letní vesnice s Mléčnou dráhou — nov 13. 7. 2026 (přehled)", "3D přehled vesnice (sdílená kamera)")
	_apply_season("winter")
	await _frames(40)
	_pin_manual_instant("night", 2026, 1, 18, 23, 30, 60)
	_frame_overview()
	await _frames(8)
	await _shot("atmosphere_winter", "atmosphere", "Zimní krajina v noci — nov 18. 1. 2026 (přehled)", "3D přehled vesnice (sdílená kamera)")
	_apply_season("summer")
	await _frames(30)
	_pin_manual_instant("night", 2026, 7, 28, 23, 30, 120)
	_frame_overview()
	await _frames(8)
	await _shot("atmosphere_village", "atmosphere", "Hustě zastavěná vesnička v noci — úplněk 28. 7. 2026 (přehled)", "3D přehled vesnice (sdílená kamera)")
	# Cab inside the village at full Moon (east along the track).
	await _enter_cab()
	_pin_manual_instant("night", 2026, 7, 28, 23, 30, 120)
	_pose_cab(95.0, 0.0)
	await _frames(8)
	await _shot("atmosphere_cab", "atmosphere", "Pohled z kabiny vláčku v noci — úplněk 28. 7. 2026", "kabina, azimut 95°, vodorovně na východ do vesnice")
	world.view_mode.set_mode(0)
	# Lake with boat and pier under the full Moon (automatic pin so
	# the live moonlight drives the glint).
	await _to_3d()
	await _frames(20)
	_pin_auto_instant(2026, 7, 28, 23, 30, 120)
	await _frames(10)
	_frame_lake()
	await _frames(8)
	await _shot("atmosphere_lake", "atmosphere", "Jezero s loďkami a molem v noci — úplněk 28. 7. 2026", "3D pohled přes jezírko k azimutu Měsíce")
	world.set_day_auto(false)
	# Night weather at the new Moon (overview): fog/rain keep the
	# summer season, snowfall the winter one.
	_apply_season("summer")
	await _frames(30)
	for spec in [["fog", "summer"], ["rain", "summer"], ["snow", "winter"]]:
		_apply_season(str(spec[1]))
		_apply_weather(str(spec[0]))
		await _frames(40)
		if str(spec[0]) == "snow":
			_pin_manual_instant("night", 2026, 1, 18, 23, 30, 60)
		else:
			_pin_manual_instant("night", 2026, 7, 13, 23, 30, 120)
		_frame_overview()
		await _frames(15)
		await _shot("atmosphere_" + str(spec[0]), "atmosphere", "Noční " + str(spec[0]) + " — útlum hvězd a Mléčné dráhy (přehled)", "3D přehled vesnice (sdílená kamera)")
	_apply_weather("clear")
	_apply_season("summer")
	await _frames(30)


## Baseline group, Stage III side (group baseline039): the exact
## twins the TEMP baseline script shoots against main 0.39.0
## (world, cameras and instants identical; 0.39 has no Milky Way
## band and no planets).
func _g_baseline039() -> void:
	world.set_day_auto(false)
	_apply_weather("clear")
	sky_state.sky_mode = "astronomical"
	sky_state.moon_style = "B"
	sky_state.milky_way_enabled = true
	sky_state.planets_enabled = true
	sky_state.milky_way_style = ""
	await _to_3d()
	await _frames(20)
	_apply_season("summer")
	await _frames(30)
	_pin_manual_instant("night", 2026, 7, 13, 23, 30, 120)
	_frame_overview()
	await _frames(8)
	await _shot("base_summer_new", "baseline039", "Letní vesnice za novu — Etapa III (srovnání s 0.39.0)", "3D přehled vesnice (sdílená kamera)")
	# Evening twilight at Venus (automatic Sun -7 deg, cab on Venus).
	await _enter_cab()
	var jd_eve := _jd_sun_eve(2026, 6, 15, 120, -7.0)
	_pin_auto_jd(jd_eve, 120)
	var venus := _planet_at(jd_eve, "venus")
	_pose_planet(venus)
	await _frames(8)
	await _shot("base_evening_venus", "baseline039", "Večerní soumrak s Venuší — Etapa III (srovnání s 0.39.0)", "kabina, míří na Venuši (az %.0f°, výška %.0f°)" % [float(venus["az_deg"]), float(venus["alt_deg"])])
	world.set_day_auto(false)
	_pin_manual_instant("night", 2026, 7, 28, 23, 30, 120)
	_pose_cab(95.0, 0.0)
	await _frames(8)
	await _shot("base_cab_night", "baseline039", "Kabina v noci při úplňku — Etapa III (srovnání s 0.39.0)", "kabina, azimut 95°, vodorovně na východ do vesnice")
	world.view_mode.set_mode(0)


## Timelapse: 24 frames across the 2026-07-13 summer evening from
## Sun +0.5 deg to -17 deg at a fixed cab pose (azimuth 235 deg,
## pitch 18 deg: Venus evening star west, summer Milky Way rising
## in the south of the same wide frame). Automatic pins only, so
## twilight, stars, planets and the band emerge continuously.
func _g_timelapse() -> void:
	_apply_weather("clear")
	_apply_season("summer")
	sky_state.sky_mode = "astronomical"
	sky_state.milky_way_enabled = true
	sky_state.planets_enabled = true
	sky_state.milky_way_style = ""
	await _enter_cab()
	var jd_a := _jd_sun_eve(2026, 7, 13, 120, 0.5)
	var jd_b := _jd_sun_eve(2026, 7, 13, 120, -17.0)
	print("TIMELAPSE jd_a=%.5f jd_b=%.5f span_min=%.1f" % [jd_a, jd_b, (jd_b - jd_a) * 1440.0])
	for i in 24:
		var jd := lerpf(jd_a, jd_b, float(i) / 23.0)
		_pin_auto_jd(jd, 120)
		_pose_cab(235.0, 18.0)
		await _frames(4)
		await _shot("tl_%02d" % i, "timelapse", "Zrychlený večer → noc, snímek %d/24" % (i + 1), "kabina pevně, azimut 235°, náklon 18°", "timelapse")
	world.set_day_auto(false)
	world.view_mode.set_mode(0)


## Shader-free twins in a fresh scene built with the standard
## renderer from the start (so no Etapa III shader material is ever
## created for them): the summer Milky Way frame and the Jupiter
## opposition frame must both stay readable without shaders.
func _standard_session() -> void:
	var prev_request: String = str(sky_state.sky_renderer_request)
	world = await Support.fresh_world(self, world)
	root.size = Vector2i(IMAGE_W, IMAGE_H)
	sky_state = world.sky_state
	sky_state.sky_renderer_request = "standard"
	_populate_village()
	await _frames(8)
	world.set_simulation_paused(true)
	_apply_weather("clear")
	_apply_season("summer")
	world.world_state.notify_edited()
	sky_state.sky_mode = "astronomical"
	sky_state.moon_style = "B"
	sky_state.milky_way_enabled = true
	sky_state.planets_enabled = true
	sky_state.milky_way_style = ""
	await _enter_cab()
	var sky_node = world.view_mode.view.astronomical_sky
	print("STANDARD fresh-scene renderer_kind=", str(sky_node.renderer_kind))
	if str(sky_node.renderer_kind) != "standard":
		_rejected += 1
		push_error("STANDARD fresh scene did not resolve to standard (got %s)" % str(sky_node.renderer_kind))
	_pin_manual_instant("night", 2026, 7, 13, 23, 30, 120)
	_pose_cab(MW_AZ, MW_PITCH)
	await _frames(10)
	await _shot("mw_summer_standard", "mw", "Léto nov — bez shaderu (standard renderer)", "kabina, azimut %.0f°, náklon %.0f°, standard renderer" % [MW_AZ, MW_PITCH])
	world.set_day_auto(true)
	_pin_auto_instant(2026, 1, 10, 22, 0, 60)
	var jupiter := _planet_at(_desired_jd, "jupiter")
	_pose_planet(jupiter)
	await _frames(10)
	await _shot("planets_jupiter_standard", "planets", "Jupiter u opozice — bez shaderu (standard renderer)", "kabina, míří na Jupiter (az %.0f°, výška %.0f°), standard renderer" % [float(jupiter["az_deg"]), float(jupiter["alt_deg"])])
	world.set_day_auto(false)
	world.view_mode.set_mode(0)
	sky_state.sky_renderer_request = prev_request
	print("STANDARD restored sky_renderer_request=", prev_request)
