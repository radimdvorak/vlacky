extends RefCounted
## Character Art V (pilot): seasonal outfits for a handful of looks, matched by hand
## per look (like `PersonLooks.LOOKS`), never drawn at random.
##
## Production (V-B): `enabled` is on, so the seasons dress every look. The switch
## stays for the 0.34.0 fingerprint tests: while it is off, `state()` is always
## summer (Christmas stays as it was) and `dress_for()` returns the legacy cap
## flag as a number, restoring the bit-identical production meshes.
##
## `dress` is the whole clothing state that replaces the old Christmas-cap bool in
## shape/variant keys: 0 = plain (today without the cap), 1 = plain with the
## Christmas cap (today's cap=true), then the enabled seasonal states 2..5.
## Seasonal summer is dress 6: only looks with a summer outfit entry keep it
## after normalization, the rest share dress 0 like today.

## Outfit states. Christmas is its own state: it only exists in winter, because
## `WorldState.christmas_active()` already implies winter.
const STATES := ["spring", "summer", "autumn", "winter", "christmas"]
const STATE_SPRING := 0
const STATE_SUMMER := 1
const STATE_AUTUMN := 2
const STATE_WINTER := 3
const STATE_CHRISTMAS := 4

const DRESS_PLAIN := 0
const DRESS_PLAIN_CHRISTMAS := 1
const DRESS_SPRING := 2
const DRESS_AUTUMN := 3
const DRESS_WINTER := 4
const DRESS_CHRISTMAS := 5
## Seasonal summer, only for looks whose summer outfit differs from today's
## look (short sleeves). It must not share the legacy plain key: with the
## switch on, dress 0 builds the dressed summer shape, while dress 0 with the
## switch off must stay bit-identical to 0.34.0 on the same cache instance.
const DRESS_SEASONAL_SUMMER := 6

## The six pilot looks: C, kluk, babička, turista, železničář, holčička.
const PILOT_LOOKS := [0, 1, 6, 7, 8, 10]

## Production switch. On in the game; the 0.34.0 fingerprint tests turn it off
## to verify the legacy meshes stay bit-identical.
static var enabled := true

## Hand-matched outfits per pilot look and state. Fields:
## `layer` none/sweater/vest/jacket/coat (the torso shell, in the clothes colour;
## a vest takes its own contrasting `vest_color` instead),
## `sleeves` short/long, `scarf` + `scarf_color`, `headwear` keep (the look's own
## cap/hat/railway cap stays), knit (a seasonal knitted cap replaces a cap look's
## own, `knit_color` with a lighter folded `brim_color`, `pom`) or santa (the
## Christmas cap replaces every headwear),
## `mittens` + `mitten_color`, `boots` low/tall, `trim` (light hem/collar/cuff trim),
## `lod2_scarf` (whether LOD 2 gets a scarf band within its triangle budget).
## Summer has no entry on purpose: the outfit is today's look, so `outfit()` is {}.
const OUTFITS := {
	0: {
		STATE_SPRING: {"layer": "jacket", "sleeves": "long", "scarf": false, "headwear": "keep", "mittens": false, "boots": "low", "trim": true, "pom": false, "lod2_scarf": true},
		STATE_AUTUMN: {"layer": "none", "sleeves": "long", "scarf": true, "scarf_color": Color("8e3b47"), "headwear": "keep", "mittens": false, "boots": "low", "trim": false, "pom": false, "lod2_scarf": true},
		STATE_WINTER: {"layer": "coat", "sleeves": "long", "scarf": true, "scarf_color": Color("efe3c8"), "headwear": "knit", "knit_color": Color("c9584a"), "mittens": true, "mitten_color": Color("c9584a"), "boots": "tall", "trim": true, "pom": true, "lod2_scarf": true},
	},
	1: {
		STATE_SPRING: {"layer": "sweater", "sleeves": "long", "scarf": false, "headwear": "keep", "mittens": false, "boots": "low", "trim": true, "pom": false, "lod2_scarf": true},
		STATE_AUTUMN: {"layer": "vest", "vest_color": Color("a8743c"), "sleeves": "long", "scarf": false, "headwear": "keep", "mittens": false, "boots": "low", "trim": false, "pom": false, "lod2_scarf": true},
		# Mustard kulich with a cream folded brim, unlike his red summer cap.
		STATE_WINTER: {"layer": "jacket", "sleeves": "long", "scarf": false, "headwear": "knit", "knit_color": Color("d8a441"), "brim_color": Color("efe3c8"), "mittens": true, "mitten_color": Color("c9584a"), "boots": "tall", "trim": true, "pom": true, "lod2_scarf": true},
	},
	6: {
		STATE_SPRING: {"layer": "vest", "vest_color": Color("6e4453"), "sleeves": "short", "scarf": false, "headwear": "keep", "mittens": false, "boots": "low", "trim": false, "pom": false, "lod2_scarf": true},
		STATE_AUTUMN: {"layer": "none", "sleeves": "short", "scarf": true, "scarf_color": Color("9a4a56"), "headwear": "keep", "mittens": true, "mitten_color": Color("6e4f82"), "boots": "low", "trim": false, "pom": false, "lod2_scarf": true},
		STATE_WINTER: {"layer": "coat", "sleeves": "long", "scarf": true, "scarf_color": Color("7a5c8f"), "headwear": "knit", "knit_color": Color("96789a"), "mittens": true, "mitten_color": Color("7a5c8f"), "boots": "tall", "trim": true, "pom": true, "tights": Color("9a5a44"), "lod2_scarf": true},
	},
	7: {
		STATE_SPRING: {"layer": "jacket", "sleeves": "long", "scarf": false, "headwear": "keep", "mittens": false, "boots": "tall", "trim": false, "pom": false, "lod2_scarf": true},
		STATE_AUTUMN: {"layer": "sweater", "sleeves": "long", "scarf": true, "scarf_color": Color("416b54"), "headwear": "keep", "mittens": true, "mitten_color": Color("4f7f64"), "boots": "tall", "trim": true, "pom": false, "lod2_scarf": true},
		STATE_WINTER: {"layer": "jacket", "sleeves": "long", "scarf": true, "scarf_color": Color("416b54"), "headwear": "knit", "knit_color": Color("5d8a6e"), "mittens": true, "mitten_color": Color("4f7f64"), "boots": "tall", "trim": false, "pom": true, "lod2_scarf": true},
	},
	8: {
		# Spring: unchanged uniform, so no entry (an empty outfit is today's look
		# and normalizes to the summer dress instead of duplicating its shapes).
		STATE_AUTUMN: {"layer": "none", "sleeves": "long", "scarf": false, "headwear": "keep", "mittens": false, "boots": "tall", "trim": false, "pom": false, "lod2_scarf": true},
		# Winter: the railway cap stays (variant B of the Christmas choice); the
		# Christmas state below is variant A with the red cap instead.
		STATE_WINTER: {"layer": "coat", "sleeves": "long", "scarf": true, "scarf_color": Color("2f4f6f"), "headwear": "keep", "mittens": true, "mitten_color": Color("2f4f6f"), "boots": "tall", "trim": false, "pom": false, "lod2_scarf": true},
	},
	10: {
		STATE_SPRING: {"layer": "sweater", "sleeves": "long", "scarf": false, "headwear": "keep", "mittens": false, "boots": "low", "trim": true, "pom": false, "lod2_scarf": true},
		STATE_AUTUMN: {"layer": "coat", "sleeves": "long", "scarf": true, "scarf_color": Color("7a5c8f"), "headwear": "keep", "mittens": true, "mitten_color": Color("7a5c8f"), "boots": "low", "trim": false, "pom": false, "lod2_scarf": true},
		STATE_WINTER: {"layer": "coat", "sleeves": "long", "scarf": true, "scarf_color": Color("7a5c8f"), "headwear": "knit", "knit_color": Color("8a6a9e"), "mittens": true, "mitten_color": Color("7a5c8f"), "boots": "tall", "trim": true, "pom": true, "lod2_scarf": true},
	},
	# The rest of the catalogue (V-B): hand-matched per look like the pilot six,
	# varied on purpose (beanie vs pom kulich, coat vs jacket vs sweater vs vest).
	# Looks without a spring entry keep their summer clothes in spring.
	2: {
		STATE_SPRING: {"layer": "sweater", "sleeves": "long", "scarf": false, "headwear": "keep", "mittens": false, "boots": "low", "trim": true, "pom": false, "lod2_scarf": true},
		STATE_AUTUMN: {"layer": "coat", "sleeves": "long", "scarf": true, "scarf_color": Color("d8a441"), "headwear": "keep", "mittens": true, "mitten_color": Color("d8a441"), "boots": "low", "trim": false, "pom": false, "lod2_scarf": true},
		STATE_WINTER: {"layer": "coat", "sleeves": "long", "scarf": true, "scarf_color": Color("d8a441"), "headwear": "knit", "knit_color": Color("d8a441"), "mittens": true, "mitten_color": Color("d8a441"), "boots": "tall", "trim": true, "pom": true, "tights": Color("9a5a44"), "lod2_scarf": true},
	},
	3: {
		STATE_SUMMER: {"layer": "none", "sleeves": "short", "scarf": false, "headwear": "keep", "mittens": false, "boots": "low", "trim": false, "pom": false, "lod2_scarf": true},
		STATE_SPRING: {"layer": "none", "sleeves": "long", "scarf": false, "headwear": "keep", "mittens": false, "boots": "low", "trim": false, "pom": false, "lod2_scarf": true},
		STATE_AUTUMN: {"layer": "sweater", "sleeves": "long", "scarf": false, "headwear": "keep", "mittens": false, "boots": "low", "trim": false, "pom": false, "lod2_scarf": true},
		STATE_WINTER: {"layer": "jacket", "sleeves": "long", "scarf": false, "headwear": "knit", "knit_style": "beanie", "knit_color": Color("3f6f8a"), "mittens": true, "mitten_color": Color("3f6f8a"), "boots": "tall", "trim": true, "pom": false, "lod2_scarf": true},
	},
	4: {
		STATE_SPRING: {"layer": "vest", "vest_color": Color("6e4453"), "sleeves": "short", "scarf": false, "headwear": "keep", "mittens": false, "boots": "low", "trim": false, "pom": false, "lod2_scarf": true},
		STATE_AUTUMN: {"layer": "none", "sleeves": "short", "scarf": true, "scarf_color": Color("8e3b47"), "headwear": "keep", "mittens": true, "mitten_color": Color("6e4f82"), "boots": "low", "trim": false, "pom": false, "lod2_scarf": true},
		STATE_WINTER: {"layer": "coat", "sleeves": "long", "scarf": true, "scarf_color": Color("7a5c8f"), "headwear": "knit", "knit_color": Color("7a5c8f"), "mittens": true, "mitten_color": Color("7a5c8f"), "boots": "tall", "trim": true, "pom": true, "tights": Color("9a5a44"), "lod2_scarf": true},
	},
	5: {
		STATE_SPRING: {"layer": "sweater", "sleeves": "long", "scarf": false, "headwear": "keep", "mittens": false, "boots": "low", "trim": false, "pom": false, "lod2_scarf": true},
		STATE_AUTUMN: {"layer": "vest", "vest_color": Color("5b4636"), "sleeves": "long", "scarf": false, "headwear": "keep", "mittens": false, "boots": "low", "trim": false, "pom": false, "lod2_scarf": true},
		STATE_WINTER: {"layer": "coat", "sleeves": "long", "scarf": true, "scarf_color": Color("c9584a"), "headwear": "knit", "knit_color": Color("c9584a"), "mittens": true, "mitten_color": Color("c9584a"), "boots": "tall", "trim": false, "pom": true, "lod2_scarf": true},
	},
	9: {
		STATE_SUMMER: {"layer": "none", "sleeves": "short", "scarf": false, "headwear": "keep", "mittens": false, "boots": "low", "trim": false, "pom": false, "lod2_scarf": true},
		STATE_SPRING: {"layer": "jacket", "sleeves": "long", "scarf": false, "headwear": "keep", "mittens": false, "boots": "low", "trim": true, "pom": false, "lod2_scarf": true},
		STATE_AUTUMN: {"layer": "sweater", "sleeves": "long", "scarf": true, "scarf_color": Color("b9754f"), "headwear": "keep", "mittens": true, "mitten_color": Color("b9754f"), "boots": "tall", "trim": true, "pom": false, "lod2_scarf": true},
		STATE_WINTER: {"layer": "jacket", "sleeves": "long", "scarf": true, "scarf_color": Color("b9754f"), "headwear": "knit", "knit_color": Color("b9754f"), "mittens": true, "mitten_color": Color("b9754f"), "boots": "tall", "trim": true, "pom": true, "lod2_scarf": true},
	},
	11: {
		STATE_SPRING: {"layer": "sweater", "sleeves": "long", "scarf": false, "headwear": "keep", "mittens": false, "boots": "low", "trim": true, "pom": false, "lod2_scarf": true},
		STATE_AUTUMN: {"layer": "vest", "vest_color": Color("5f6b42"), "sleeves": "long", "scarf": false, "headwear": "keep", "mittens": false, "boots": "low", "trim": false, "pom": false, "lod2_scarf": true},
		STATE_WINTER: {"layer": "jacket", "sleeves": "long", "scarf": false, "headwear": "knit", "knit_color": Color("3f6f8a"), "mittens": true, "mitten_color": Color("3f6f8a"), "boots": "tall", "trim": true, "pom": true, "lod2_scarf": true},
	},
	12: {
		STATE_SPRING: {"layer": "sweater", "sleeves": "long", "scarf": false, "headwear": "keep", "mittens": false, "boots": "low", "trim": true, "pom": false, "lod2_scarf": true},
		STATE_AUTUMN: {"layer": "coat", "sleeves": "long", "scarf": true, "scarf_color": Color("7a5c8f"), "headwear": "keep", "mittens": true, "mitten_color": Color("7a5c8f"), "boots": "low", "trim": false, "pom": false, "lod2_scarf": false},
		STATE_WINTER: {"layer": "coat", "sleeves": "long", "scarf": false, "headwear": "knit", "knit_color": Color("7a5c8f"), "mittens": true, "mitten_color": Color("7a5c8f"), "boots": "tall", "trim": true, "pom": true, "tights": Color("9a5a44"), "lod2_scarf": true},
	},
	13: {
		STATE_AUTUMN: {"layer": "none", "sleeves": "long", "scarf": true, "scarf_color": Color("5b4636"), "headwear": "keep", "mittens": true, "mitten_color": Color("5b4636"), "boots": "low", "trim": false, "pom": false, "lod2_scarf": true},
		STATE_WINTER: {"layer": "jacket", "sleeves": "long", "scarf": false, "headwear": "knit", "knit_style": "beanie", "knit_color": Color("5b4636"), "mittens": true, "mitten_color": Color("5b4636"), "boots": "tall", "trim": false, "pom": false, "lod2_scarf": true},
	},
	14: {
		STATE_AUTUMN: {"layer": "none", "sleeves": "long", "scarf": true, "scarf_color": Color("416b54"), "headwear": "keep", "mittens": true, "mitten_color": Color("4f7f64"), "boots": "low", "trim": false, "pom": false, "lod2_scarf": true},
		STATE_WINTER: {"layer": "jacket", "sleeves": "long", "scarf": false, "headwear": "knit", "knit_color": Color("4f7f64"), "mittens": true, "mitten_color": Color("4f7f64"), "boots": "tall", "trim": true, "pom": true, "lod2_scarf": true},
	},
	15: {
		STATE_SUMMER: {"layer": "none", "sleeves": "short", "scarf": false, "headwear": "keep", "mittens": false, "boots": "low", "trim": false, "pom": false, "lod2_scarf": true},
		STATE_SPRING: {"layer": "jacket", "sleeves": "long", "scarf": false, "headwear": "keep", "mittens": false, "boots": "low", "trim": true, "pom": false, "lod2_scarf": true},
		STATE_AUTUMN: {"layer": "vest", "vest_color": Color("2f4f6f"), "sleeves": "long", "scarf": false, "headwear": "keep", "mittens": false, "boots": "low", "trim": false, "pom": false, "lod2_scarf": true},
		STATE_WINTER: {"layer": "coat", "sleeves": "long", "scarf": true, "scarf_color": Color("2f4f6f"), "headwear": "knit", "knit_color": Color("2f4f6f"), "mittens": true, "mitten_color": Color("2f4f6f"), "boots": "tall", "trim": true, "pom": true, "lod2_scarf": true},
	},
	16: {
		STATE_SPRING: {"layer": "sweater", "sleeves": "long", "scarf": false, "headwear": "keep", "mittens": false, "boots": "low", "trim": true, "pom": false, "lod2_scarf": true},
		STATE_AUTUMN: {"layer": "jacket", "sleeves": "long", "scarf": false, "headwear": "keep", "mittens": true, "mitten_color": Color("b9754f"), "boots": "tall", "trim": true, "pom": false, "lod2_scarf": true},
		STATE_WINTER: {"layer": "coat", "sleeves": "long", "scarf": false, "headwear": "knit", "knit_color": Color("b9754f"), "mittens": true, "mitten_color": Color("b9754f"), "boots": "tall", "trim": false, "pom": true, "lod2_scarf": true},
	},
	17: {
		STATE_SPRING: {"layer": "sweater", "sleeves": "long", "scarf": false, "headwear": "keep", "mittens": false, "boots": "low", "trim": false, "pom": false, "lod2_scarf": true},
		STATE_AUTUMN: {"layer": "coat", "sleeves": "long", "scarf": true, "scarf_color": Color("5b4636"), "headwear": "keep", "mittens": true, "mitten_color": Color("5b4636"), "boots": "low", "trim": false, "pom": false, "lod2_scarf": false},
		STATE_WINTER: {"layer": "coat", "sleeves": "long", "scarf": true, "scarf_color": Color("5b4636"), "headwear": "knit", "knit_color": Color("5b4636"), "mittens": true, "mitten_color": Color("5b4636"), "boots": "tall", "trim": true, "pom": true, "lod2_scarf": true},
	},
}


## The outfit state for a season. Christmas counts only in winter (it always
## implies winter), and while the pilot is off everything is summer, except that
## Christmas itself stays available as a state so callers can ask about it.
static func state(season: String, christmas: bool) -> int:
	if christmas and season == "winter":
		return STATE_CHRISTMAS
	if not enabled:
		return STATE_SUMMER
	match season:
		"spring":
			return STATE_SPRING
		"autumn":
			return STATE_AUTUMN
		"winter":
			return STATE_WINTER
	return STATE_SUMMER


## The `dress` key for a season. While the pilot is off this is exactly today's
## cap flag as a number (the season is ignored, like the old view flag), so the
## production shapes keep their identity. While it is on, the states map to the
## seasonal dresses; summer stays dress 0 because its outfit is today's look.
static func dress_for(season: String, christmas: bool) -> int:
	if not enabled:
		return DRESS_PLAIN_CHRISTMAS if christmas else DRESS_PLAIN
	# The view's Christmas flag outside winter exists only as a manual setting
	# (tests, tools): production geometry never produces it, because
	# `christmas_active()` already implies winter. Keep it on the legacy dress
	# so those paths still show the plain Christmas cap as before.
	if christmas and season != "winter":
		return DRESS_PLAIN_CHRISTMAS
	match state(season, christmas):
		STATE_SPRING:
			return DRESS_SPRING
		STATE_AUTUMN:
			return DRESS_AUTUMN
		STATE_WINTER:
			return DRESS_WINTER
		STATE_CHRISTMAS:
			return DRESS_CHRISTMAS
		STATE_SUMMER:
			return DRESS_SEASONAL_SUMMER
	return DRESS_PLAIN


## The outfit state a `dress` key dresses for. The legacy dresses 0 and 1 are
## summer and Christmas; unknown keys are summer.
static func dress_state(dress: int) -> int:
	match dress:
		DRESS_PLAIN_CHRISTMAS, DRESS_CHRISTMAS:
			return STATE_CHRISTMAS
		DRESS_SPRING:
			return STATE_SPRING
		DRESS_AUTUMN:
			return STATE_AUTUMN
		DRESS_WINTER:
			return STATE_WINTER
	return STATE_SUMMER


static func is_christmas_dress(dress: int) -> bool:
	return dress == DRESS_PLAIN_CHRISTMAS or dress == DRESS_CHRISTMAS


## Whether the look has a (non-empty) outfit entry for a state; Christmas counts
## through its winter outfit. Cheap table lookup, no copy made.
static func has_outfit(look: int, outfit_state: int) -> bool:
	var by_state: Dictionary = OUTFITS.get(look, {})
	if outfit_state == STATE_CHRISTMAS:
		return by_state.has(STATE_WINTER)
	return by_state.has(outfit_state)


## The dress key a look actually needs on the shape caches: anything outside
## 0..5 is plain, and a look with an empty outfit in a seasonal state (outside
## the pilot, and summer) shares the legacy plain/Christmas shapes instead of
## duplicating them under a new key.
static func normalize_dress(look: int, dress: int) -> int:
	if dress < DRESS_PLAIN or dress > DRESS_SEASONAL_SUMMER:
		return DRESS_PLAIN
	if dress < DRESS_SPRING:
		return dress
	if has_outfit(look, dress_state(dress)):
		return dress
	return DRESS_PLAIN_CHRISTMAS if dress == DRESS_CHRISTMAS else DRESS_PLAIN


## The hand-matched outfit of a pilot look in a state, {} when the look keeps
## today's clothes (summer, and every look outside the pilot in every state).
## Christmas reuses the winter outfit with the red cap as its headwear.
static func outfit(look: int, outfit_state: int) -> Dictionary:
	var by_state: Dictionary = OUTFITS.get(look, {})
	if outfit_state == STATE_CHRISTMAS:
		var winter: Dictionary = by_state.get(STATE_WINTER, {})
		if winter.is_empty():
			return {}
		var christmas := winter.duplicate(true)
		christmas["headwear"] = "santa"
		christmas["pom"] = false
		# Looks 2, 4, 9 and 10 at LOD 2 already spend their budget (pigtails /
		# long hair / backpack straps plus the Santa cap), so their scarf band
		# stays out of the far silhouette at Christmas.
		if look == 2 or look == 4 or look == 9 or look == 10:
			christmas["lod2_scarf"] = false
		return christmas
	var found: Dictionary = by_state.get(outfit_state, {})
	return found.duplicate(true)
