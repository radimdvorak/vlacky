extends RefCounted
## Neutrální pole, která mají v JSON světě i ve Zpět/Znovu stejný význam.
## Neukládá svět: WorldStore drží JSON, migrace a indexové vazby, HistoryState
## identitu uzlů, Curve2D a živý stav vozidel. Sdílí se jen převod hodnot.

const Appearance := preload("res://scripts/appearance.gd")
const Cargo := preload("res://scripts/cargo.gd")
const PersonLookAssign := preload("res://scripts/person_look_assign.gd")
const RailFeature := preload("res://scripts/rail_feature.gd")
const RockCluster := preload("res://scripts/rock_cluster.gd")
const Snowman := preload("res://scripts/snowman.gd")
const Station := preload("res://scripts/station.gd")
const WEATHERS := ["clear", "rain", "snow", "fog"]


## `season_auto_remaining` and `day_progress` are deliberately absent:
## they belong to the saved world only, never to an undo snapshot (see
## WorldStore.capture). The saved `evening` bool stays compatible with
## older readers: it is exactly `day_phase != "day"`, even when the live
## `lights_on` differs (automatic Morning with the Sun already up).
static func capture_environment(world) -> Dictionary:
	var phase: String = world._day_phase
	return {"evening": phase != "day", "day_phase": phase, "day_auto": world._day_auto == true,
		"day_auto_minutes": world._day_auto_minutes if world._day_auto_minutes in [10, 20, 40, 60] else 20,
		"season": world._season, "season_auto": world._season_auto,
		"season_auto_minutes": world._season_auto_minutes, "christmas": world._christmas, "weather": world._weather}


static func apply_environment(world, record: Dictionary) -> void:
	# Older records carry only the bool: derive the phase from it. Newer
	# records carry day_phase directly (WorldStore migrates files to v43,
	# so this fallback serves history snapshots and partial records).
	var phase = record.get("day_phase", "")
	var was_season: String = world._season
	var was_auto: bool = world._season_auto
	var was_minutes: int = world._season_auto_minutes
	world._day_phase = phase if phase in ["morning", "day", "evening", "night"] else ("evening" if record.get("evening", false) == true else "day")
	world._day_auto = record.get("day_auto", false) == true
	var day_minutes := int(record.get("day_auto_minutes", 20))
	world._day_auto_minutes = day_minutes if day_minutes in [10, 20, 40, 60] else 20
	if record.has("day_progress") and _number(record.day_progress):
		world._day_progress = fposmod(float(record.day_progress), 1.0)
	world._season = record.get("season", "summer")
	world._season_auto = record.get("season_auto", false) == true
	var minutes := int(record.get("season_auto_minutes", Appearance.SEASON_AUTO_DEFAULT_MINUTES))
	world._season_auto_minutes = minutes if minutes in Appearance.SEASON_AUTO_INTERVALS else Appearance.SEASON_AUTO_DEFAULT_MINUTES
	if record.has("season_auto_remaining") and _number(record.season_auto_remaining):
		world._season_auto_remaining = clampf(float(record.season_auto_remaining), 0.0, float(world._season_auto_minutes) * 60.0)
	world._christmas = record.get("christmas", false)
	world._weather = record.get("weather", "clear")
	# History-only sky source keys (absent in saved world files, whose
	# sky source stays the device preference in graphics_settings):
	# restore them when a snapshot carries them.
	if record.has("sky_time_mode") and world.get("sky_state") != null:
		var sky_mode := str(record["sky_time_mode"])
		if sky_mode in ["game", "real", "custom", "real_date_game_time"]:
			world.sky_state.time_mode = sky_mode
	if record.has("sky_date_offset_days") and world.get("sky_state") != null:
		world.sky_state.time.date_offset_days = int(record["sky_date_offset_days"])
	# World load, reset and undo/redo all land here (HistoryState
	# applies through this function). When the record actually
	# changes the season-date source — the fields differ, or the
	# record is a saved world carrying its own countdown — the day
	# clock's cycle floor resets to the NEW state's seasonal date
	# (review fix3 point 2); an undo that keeps the live season
	# fields leaves the running floor alone.
	if world._season != was_season or world._season_auto != was_auto or world._season_auto_minutes != was_minutes or record.has("season_auto_remaining"):
		world.sky_state.time.reset_cycle_floor(world._season, world._season_auto, world._season_progress_for_sky())
	world._apply_environment()


static func validate_environment(data: Dictionary) -> bool:
	if not data.get("evening") is bool: return false
	if data.has("day_phase"):
		if data.day_phase not in ["morning", "day", "evening", "night"]: return false
		if data.evening != (data.day_phase != "day"): return false
	# v43 choice fields (WorldStore migration supplies the defaults, so a
	# current-version document must carry them validly).
	if not data.get("day_auto") is bool: return false
	var day_minutes = data.get("day_auto_minutes")
	if not (day_minutes is int or day_minutes is float) or not is_finite(float(day_minutes)): return false
	if float(day_minutes) != floorf(float(day_minutes)) or int(day_minutes) not in [10, 20, 40, 60]: return false
	if not _number(data.get("day_progress")): return false
	var progress := float(data.day_progress)
	if progress < 0.0 or progress >= 1.0: return false
	if data.get("season") not in Appearance.SEASONS: return false
	if not data.get("season_auto") is bool: return false
	# JSON numbers arrive as floats in Godot, so accept an integral float.
	var minutes = data.get("season_auto_minutes")
	if not (minutes is int or minutes is float) or not is_finite(float(minutes)): return false
	if float(minutes) != floorf(float(minutes)) or int(minutes) not in Appearance.SEASON_AUTO_INTERVALS: return false
	if not _number(data.get("season_auto_remaining")): return false
	var remaining := float(data.season_auto_remaining)
	if remaining < 0.0 or remaining > float(int(minutes)) * 60.0: return false
	if not data.get("christmas") is bool: return false
	if data.get("weather") not in WEATHERS: return false
	return true


static func capture_station(station) -> Dictionary:
	return {"automatic_departure": station.automatic_departure, "helpers": station.helpers,
		"flag": station.flag, "small": station.small}


static func apply_station(station, record: Dictionary) -> void:
	station.automatic_departure = record.get("automatic_departure", false) == true
	station.helpers = record.get("helpers", false) == true
	station.flag = int(record.get("flag", -1))
	station.small = record.get("small", false) == true


static func validate_station(record: Dictionary) -> bool:
	if not record.get("automatic_departure") is bool or not record.get("small") is bool: return false
	if record.has("helpers") and not record.helpers is bool: return false
	if record.has("flag") and not (record.flag is int or record.flag is float): return false
	return true


## Druhová pole stavby. Při `live_motion` zůstávají živé Vector2 houpačky
## a kolotoče; JSON dostane přesně dnešní klíče a pole.
static func capture_feature(feature, live_motion := false) -> Dictionary:
	if live_motion:
		return {"creates_water": feature.creates_water,
			"open": feature.get("door_open") if feature.kind == "depot" else null,
			"swing": Vector2(feature.swing_angle, feature.swing_speed) if feature.kind == "playground" else Vector2.ZERO,
			"carousel": Vector2(feature.carousel_angle, feature.carousel_speed) if feature.kind == "playground" else Vector2.ZERO,
			"variant": feature.variant if feature.kind in ["rocks", "snowman"] else null,
			"flag": feature.flag,
			"growth": feature.growth.duplicate() if feature.kind == "garden" else []}
	var record := {}
	match feature.kind:
		"bridge": record["creates_water"] = feature.creates_water
		"depot": record["open"] = feature.door_open
		"rocks", "snowman": record["variant"] = feature.variant
		"bus_stop", "bus_terminal", "pier": record["flag"] = feature.flag
		"playground":
			record["swing"] = [feature.swing_angle, feature.swing_speed]
			record["carousel"] = feature.carousel_angle
		"garden": record["growth"] = feature.growth.duplicate()
	return record


static func apply_feature(feature, record: Dictionary, live_motion := false) -> void:
	feature.creates_water = record.get("creates_water", true) == true
	if feature.kind == "depot": feature.door_open = record.get("open", false) == true
	if feature.kind in ["rocks", "snowman"] and record.get("variant") != null:
		feature.variant = int(record.variant)
	if live_motion or feature.kind in ["bus_stop", "bus_terminal", "pier"]:
		feature.flag = int(record.get("flag", -1))
	if feature.kind == "playground":
		var swing = record.get("swing", Vector2.ZERO if live_motion else [0.0, 0.0])
		if swing is Vector2:
			feature.swing_angle = swing.x
			feature.swing_speed = swing.y
		else:
			feature.swing_angle = float(swing[0])
			feature.swing_speed = float(swing[1])
		var carousel = record.get("carousel", Vector2.ZERO if live_motion else 0.0)
		if carousel is Vector2:
			feature.carousel_angle = fposmod(carousel.x, TAU)
			feature.carousel_speed = carousel.y
		else:
			feature.carousel_angle = fposmod(float(carousel), TAU)
		feature.swing_held = false
		feature.carousel_held = false
	if feature.kind == "garden":
		feature.set_growth(record.get("growth", [] if live_motion else [0.0, 0.0]))
	# Vrata jsou odvozená cache živého uzlu; JSON si vystačí s `open` před _ready.
	if live_motion and feature.kind == "depot":
		feature.barrier = 1.0 if feature.door_open else 0.0
		feature.refresh()


static func validate_feature(record: Dictionary) -> bool:
	var kind = record.get("kind")
	if kind == "rocks" and not _index(record.get("variant"), 0, RockCluster.Art.GROUPS.size() - 1): return false
	if kind == "snowman" and not _index(record.get("variant"), 0, Snowman.VARIANTS - 1): return false
	if record.has("flag") and not _number(record.flag): return false
	if kind == "playground":
		if not _vector(record.get("swing")) or absf(record.swing[0]) > 0.65 or absf(record.swing[1]) > 4: return false
		if record.has("carousel") and (not _number(record.carousel) or absf(record.carousel) > TAU): return false
	if kind == "garden" and record.has("growth"):
		if not record.growth is Array or record.growth.size() not in [2, 4]: return false
		for value in record.growth:
			if not _number(value) or value < 0.0 or value > 1.0: return false
	if record.has("creates_water") and not record.creates_water is bool: return false
	if record.has("open") and not record.open is bool: return false
	return true


static func capture_cargo(item, features: Array, stations: Array) -> Dictionary:
	var record := {"character": item.character_kind, "produce": item.produce, "play_time": item.play_time,
		"home": features.find(item.home) if item.home != null else -1,
		"trip": stations.find(item.trip_to) if is_instance_valid(item.trip_to) and item.trip_to is Station else -1,
		"trip_stop": features.find(item.trip_to) if is_instance_valid(item.trip_to) and item.trip_to is RailFeature else -1,
		"journey": item.journey_wish, "arrived": item.arrived}
	# Only people carry a look; older games ignore the optional key and newer ones
	# keep it when a record is restored again.
	if item.is_person: record["look"] = item.look
	return record


## Volá se po `item.place(...)` a po obnovení místa hraní, aby `play_time`
## nepřepsal setter `play_slot`. Neplatné odkazy na dům a cíl vrací na null.
static func apply_cargo(item, record: Dictionary, features: Array, stations: Array, cargo_index := 0) -> void:
	item.character_kind = record.get("character", "")
	# The look belongs to the person, not to the seat, clothing colour or route.
	# A missing key in an older world is migrated from the saved record itself.
	if item.is_person:
		item.look = PersonLookAssign.restored_look(record, cargo_index)
	else:
		item.look = 0
	item.produce = record.get("produce", "")
	item.arrived = record.get("arrived", false) == true
	var journey = record.get("journey", "")
	item.journey_wish = journey if journey is String else ""
	item.play_time = maxf(0.0, float(record.get("play_time", 0.0)))
	item.home = null
	var home_index := int(record.get("home", -1))
	if home_index >= 0 and home_index < features.size(): item.home = features[home_index]
	item.trip_to = null
	var trip := int(record.get("trip", -1))
	if trip >= 0 and trip < stations.size(): item.trip_to = stations[trip]
	var trip_stop := int(record.get("trip_stop", -1))
	if trip_stop >= 0 and trip_stop < features.size(): item.trip_to = features[trip_stop]


static func validate_cargo(record: Dictionary, features: Array) -> bool:
	if record.get("character") not in Cargo.CHARACTER_KINDS: return false
	if not record.get("person") is bool or record.person != (record.character == "person"): return false
	# `look` is deliberately not validated: an unknown or damaged index is
	# normalised to 0 on restore so the world itself is never rejected.
	if record.get("produce", "") not in ["", "carrot", "apple"]: return false
	if record.has("play_time") and (not _number(record.play_time) or record.play_time < 0.0): return false
	if record.has("trip") and not _number(record.trip): return false
	if record.has("trip_stop") and not _number(record.trip_stop): return false
	if record.has("journey") and (not record.journey is String or record.journey not in ["", "playground", "garden", "house", "boat"]): return false
	if record.has("arrived") and not record.arrived is bool: return false
	if record.has("home"):
		if not _index(record.home, -1, features.size() - 1): return false
		var home_index := int(record.home)
		if home_index >= 0:
			if not features[home_index] is Dictionary: return false
			if features[home_index].get("kind") not in RailFeature.HouseArt.KINDS: return false
	return true


static func _number(value) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and absf(float(value)) <= 100000000.0


static func _index(value, low: int, high: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= low and value <= high and value == floorf(value)


static func _vector(value) -> bool:
	return value is Array and value.size() == 2 and _number(value[0]) and _number(value[1])
