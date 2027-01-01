extends RefCounted
## Static catalog of Celestial Atlas entries (Package 1).
## Pure RefCounted: no positions, no time state, no Node, no preloads from
## view3d. Dynamic state lives in CelestialResolver, keyed strictly by id.

const SkyPicker := preload("res://scripts/astronomy/sky_picker.gd")

## Pleiades (M45) J2000 reference centre and group properties. This is the
## single source of truth for M45's coordinates in production code.
const M45_RA_J2000_DEG := 56.85
const M45_DEC_J2000_DEG := 24.117
const M45_ANGULAR_RADIUS_DEG := 1.0
## Brightest member (Alcyone, mag ~2.87) for naked-eye group visibility.
const M45_BRIGHTEST_VMAG := 2.87
const POLARIS_HR_ID := 424

const _ENTRIES: Array[Dictionary] = [
	{
		"id": "sun",
		"category": "sun_moon",
		"name_key": "sun",
		"solar_order": 0,
		"fact_cs": "Naše nejbližší hvězda.",
		"warning_cs": "Do Slunce se nikdy nedívej dalekohledem bez správného slunečního filtru.",
		"picture": "sun",
		"marker": "sun",
		"telescope": "solar",
		"telescope_field_deg": 1.5,
		"find": true,
		"voice_key": "",
	},
	{
		"id": "planet:mercury",
		"category": "planets",
		"name_key": "mercury",
		"solar_order": 1,
		"fact_cs": "První planeta od Slunce.",
		"warning_cs": "",
		"picture": "mercury",
		"marker": "gold",
		"telescope": "detail",
		"telescope_field_deg": 0.8,
		"find": true,
		"voice_key": "",
	},
	{
		"id": "planet:venus",
		"category": "planets",
		"name_key": "venus",
		"solar_order": 2,
		"fact_cs": "Nejteplejší planeta sluneční soustavy.",
		"warning_cs": "",
		"picture": "venus",
		"marker": "gold",
		"telescope": "detail",
		"telescope_field_deg": 0.8,
		"find": true,
		"voice_key": "",
	},
	{
		"id": "earth",
		"category": "planets",
		"name_key": "earth",
		"solar_order": 3,
		"fact_cs": "Tady žijeme. Náš domov.",
		"warning_cs": "",
		"picture": "earth",
		"marker": "none",
		"telescope": "none",
		"telescope_field_deg": 0.0,
		"find": false,
		"voice_key": "",
	},
	{
		"id": "planet:mars",
		"category": "planets",
		"name_key": "mars",
		"solar_order": 4,
		"fact_cs": "Říkáme mu červená planeta.",
		"warning_cs": "",
		"picture": "mars",
		"marker": "gold",
		"telescope": "detail",
		"telescope_field_deg": 0.8,
		"find": true,
		"voice_key": "",
	},
	{
		"id": "planet:jupiter",
		"category": "planets",
		"name_key": "jupiter",
		"solar_order": 5,
		"fact_cs": "Největší planeta sluneční soustavy.",
		"warning_cs": "",
		"picture": "jupiter",
		"marker": "gold",
		"telescope": "detail",
		"telescope_field_deg": 0.8,
		"find": true,
		"voice_key": "",
	},
	{
		"id": "planet:saturn",
		"category": "planets",
		"name_key": "saturn",
		"solar_order": 6,
		"fact_cs": "Šestá planeta od Slunce. Má nádherné prstence.",
		"warning_cs": "",
		"picture": "saturn",
		"marker": "gold",
		"telescope": "detail",
		"telescope_field_deg": 0.8,
		"find": true,
		"voice_key": "",
	},
	{
		"id": "planet:uranus",
		"category": "planets",
		"name_key": "uranus",
		"solar_order": 7,
		"fact_cs": "Otáčí se téměř na boku.",
		"warning_cs": "",
		"picture": "uranus",
		"marker": "gold",
		"telescope": "detail",
		"telescope_field_deg": 0.8,
		"find": true,
		"voice_key": "",
	},
	{
		"id": "planet:neptune",
		"category": "planets",
		"name_key": "neptune",
		"solar_order": 8,
		"fact_cs": "Nejvzdálenější planeta od Slunce.",
		"warning_cs": "",
		"picture": "neptune",
		"marker": "gold",
		"telescope": "detail",
		"telescope_field_deg": 0.8,
		"find": true,
		"voice_key": "",
	},
	{
		"id": "moon",
		"category": "sun_moon",
		"name_key": "moon",
		"solar_order": 0,
		"fact_cs": "Obíhá kolem Země.",
		"warning_cs": "",
		"picture": "moon",
		"marker": "silver",
		"telescope": "field",
		"telescope_field_deg": 1.5,
		"find": true,
		"voice_key": "",
	},
	{
		"id": "star:hr424",
		"category": "stars",
		"name_key": "hr424",
		"solar_order": 0,
		"fact_cs": "Pomáhá nám najít sever.",
		"warning_cs": "",
		"picture": "polaris",
		"marker": "north",
		"telescope": "field",
		"telescope_field_deg": 1.5,
		"find": true,
		"voice_key": "",
	},
	{
		"id": "cluster:m45",
		"category": "stars",
		"name_key": "m45",
		"solar_order": 0,
		"fact_cs": "Skupinka hvězd, kterým říkáme také Kuřátka.",
		"warning_cs": "",
		"picture": "pleiades",
		"marker": "dashed",
		"telescope": "field",
		"telescope_field_deg": 3.0,
		"find": true,
		"voice_key": "",
	},
]


## All catalog entries in display order as deep copies so callers cannot
## mutate the static catalog.
static func entries() -> Array:
	var out: Array = []
	for item in _ENTRIES:
		out.append((item as Dictionary).duplicate(true))
	return out


## Copy of the entry with the given id, or {} when unknown.
static func entry(id: String) -> Dictionary:
	for item in _ENTRIES:
		if str(item["id"]) == id:
			return (item as Dictionary).duplicate(true)
	return {}


## Entry ids in display order.
static func ids() -> Array[String]:
	var out: Array[String] = []
	for item in _ENTRIES:
		out.append(str(item["id"]))
	return out


## Entry ids belonging to `category` ("sun_moon", "planets", "stars") in
## display order.
static func ids_in(category: String) -> Array[String]:
	var out: Array[String] = []
	for item in _ENTRIES:
		if str(item["category"]) == category:
			out.append(str(item["id"]))
	return out


## Czech month names in order; the translation keys for localized
## date texts (January is "Leden", and so on).
const MONTH_KEYS := ["Leden", "Únor", "Březen", "Duben", "Květen", "Červen", "Červenec", "Srpen", "Září", "Říjen", "Listopad", "Prosinec"]


## Localized month name for a 1-12 month number.
static func month_name(month: int) -> String:
	return TranslationServer.translate(MONTH_KEYS[clampi(month, 1, 12) - 1])


## Short month forms ("Sep") through their own context keys, for
## narrow labels (the atlas good-time pill); Czech good-time labels
## keep the numeric form and never read these.
const SHORT_MONTH_KEYS := ["Leden (krátce)", "Únor (krátce)", "Březen (krátce)", "Duben (krátce)", "Květen (krátce)", "Červen (krátce)", "Červenec (krátce)", "Srpen (krátce)", "Září (krátce)", "Říjen (krátce)", "Listopad (krátce)", "Prosinec (krátce)"]


## Localized short month name for a 1-12 month number.
static func month_short_name(month: int) -> String:
	return TranslationServer.translate(SHORT_MONTH_KEYS[clampi(month, 1, 12) - 1])


## A calendar date in the effective language's natural order: the
## Czech numeric "5. 3. 2027" stays byte-identical, English (British
## order) reads "5 March 2027".
static func date_text(day: int, month: int, year: int) -> String:
	if TranslationServer.get_locale().begins_with("cs"):
		return "%d. %d. %d" % [day, month, year]
	return "%d %s %d" % [day, month_name(month), year]


## Display name from SkyPicker.NAMES for `id` in the effective
## language (the Czech source name is the translation key), or ""
## when unknown.
static func display_name(id: String) -> String:
	for item in _ENTRIES:
		if str(item["id"]) == id:
			return TranslationServer.translate(SkyPicker.display_name(str(item["name_key"])))
	return ""
