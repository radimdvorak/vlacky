extends RefCounted
## Character Art III: eighteen pre-composed person looks, each a fixed tuple of shared
## parts (hair style, hair colour, skin, clothes, face detail, accessories).
##
## Look 0 is the production C model and must stay bit-identical; person_model.gd keeps its
## original code path for it. Only the other looks use the catalogue. The catalogue is
## append-only: a saved look is an index, so new looks may only be added at the end.
##
## Parts are shared and combined, but the looks are matched by hand: no independent random
## draw of every property. `look_for_seed_v1` assigns a look deterministically from an
## integer seed (world counter, position hash) without touching a global RNG. Its mapping
## is frozen: appending a look must not remap old seeds. Future catalogue entries need a
## new version of the function used only for newly created figures.

const NAMES := [
	"C",
	"kluk",
	"děvče",
	"mladý muž",
	"mladá žena",
	"dědeček",
	"babička",
	"turista",
	"železničář",
	"kluk s batohem",
	"holčička",
	"mladík",
	"slečna",
	"strejda",
	"teta",
	"školák",
	"dívka",
	"pán",
]

## Skin tones: the original C tone first, then three natural shades.
const SKIN := [
	Color("efc695"),
	Color("f3d4ae"),
	Color("d29b6d"),
	Color("9f6a47"),
]

## Hair: brown, dark brown, light, red, silver grey. The two-tone paint is derived from each
## base; the grey is light enough to read as grey on every skin tone.
const HAIR := [
	Color("7a4f33"),
	Color("3e2a1d"),
	Color("c69254"),
	Color("a4542f"),
	Color("b9b4ab"),
]

## Muted accent palette for hats, scarves and backpacks; works next to all TRAIN_COLORS.
const ACCENT := [
	Color("c9584a"),  # brick red
	Color("3f6f8a"),  # petrol blue
	Color("d8a441"),  # mustard
	Color("4f7f64"),  # sage green
	Color("7a5c8f"),  # plum
	Color("efe3c8"),  # cream
	Color("5b4636"),  # dark brown
	Color("2f4f6f"),  # navy
	Color("b9754f"),  # terracotta
]

## hair: 0 short, 1 parted, 2 messy, 3 shoulder-length, 4 pigtails, 5 bun, 6 balding crown
## clothes: 0 C jacket, 1 sweater, 2 overalls, 3 dress, 4 waistcoat, 5 railway uniform
## face: 0 C, 1 raised brows, 2 moustache, 3 short beard
## accessories: any of glasses, cap, hat, backpack, scarf, railway_cap, apron
const LOOKS := [
	{"name": "C", "archetype": "malovaná hračka", "hair": 0, "hair_color": 0, "skin": 0, "clothes": 0, "face": 0, "accessories": [], "accent": 0},
	{"name": "kluk", "archetype": "chlapec", "hair": 1, "hair_color": 2, "skin": 0, "clothes": 1, "face": 1, "accessories": ["cap"], "accent": 0},
	{"name": "děvče", "archetype": "děvče", "hair": 4, "hair_color": 0, "skin": 1, "clothes": 3, "face": 0, "accessories": [], "accent": 2},
	{"name": "mladý muž", "archetype": "mladý muž", "hair": 1, "hair_color": 1, "skin": 2, "clothes": 4, "face": 1, "accessories": [], "accent": 1},
	{"name": "mladá žena", "archetype": "mladá žena", "hair": 3, "hair_color": 1, "skin": 0, "clothes": 3, "face": 0, "accessories": ["scarf"], "accent": 4},
	{"name": "dědeček", "archetype": "dědeček", "hair": 6, "hair_color": 4, "skin": 0, "clothes": 4, "face": 2, "accessories": ["glasses"], "accent": 0},
	{"name": "babička", "archetype": "babička", "hair": 5, "hair_color": 4, "skin": 1, "clothes": 3, "face": 0, "accessories": ["glasses", "scarf", "apron"], "accent": 4},
	{"name": "turista", "archetype": "turista", "hair": 2, "hair_color": 2, "skin": 2, "clothes": 1, "face": 1, "accessories": ["cap", "backpack"], "accent": 3},
	{"name": "železničář", "archetype": "železničář", "hair": 1, "hair_color": 1, "skin": 2, "clothes": 5, "face": 2, "accessories": ["railway_cap"], "accent": 7},
	{"name": "kluk s batohem", "archetype": "školák", "hair": 0, "hair_color": 2, "skin": 1, "clothes": 2, "face": 0, "accessories": ["backpack"], "accent": 8},
	{"name": "holčička", "archetype": "školačka", "hair": 4, "hair_color": 3, "skin": 0, "clothes": 1, "face": 0, "accessories": ["glasses"], "accent": 4},
	{"name": "mladík", "archetype": "mladík", "hair": 2, "hair_color": 1, "skin": 3, "clothes": 2, "face": 1, "accessories": ["cap"], "accent": 1},
	{"name": "slečna", "archetype": "slečna", "hair": 3, "hair_color": 2, "skin": 1, "clothes": 3, "face": 1, "accessories": ["hat"], "accent": 4},
	{"name": "strejda", "archetype": "strejda", "hair": 0, "hair_color": 3, "skin": 2, "clothes": 0, "face": 2, "accessories": [], "accent": 6},
	{"name": "teta", "archetype": "teta", "hair": 5, "hair_color": 0, "skin": 0, "clothes": 1, "face": 0, "accessories": ["scarf"], "accent": 3},
	{"name": "školák", "archetype": "školák", "hair": 1, "hair_color": 0, "skin": 3, "clothes": 0, "face": 0, "accessories": ["cap"], "accent": 7},
	{"name": "dívka", "archetype": "dívka", "hair": 3, "hair_color": 0, "skin": 2, "clothes": 2, "face": 0, "accessories": [], "accent": 8},
	{"name": "pán", "archetype": "pán", "hair": 0, "hair_color": 4, "skin": 3, "clothes": 4, "face": 3, "accessories": ["hat"], "accent": 6},
]

## How often a look appears when a seed is assigned. Quieter everyday looks are a little
## more common; the specific archetypes (railway worker, grandma, gentleman) stay rarer.
## A future v2 assignment may use this table; v1 below keeps its own frozen copy.
const WEIGHTS := [
	3, 2, 3, 1, 2, 1, 1, 2, 1, 2, 1, 1, 1, 1, 1, 1, 2, 1,
]

## Frozen v1 seed map: 18 looks and their weights exactly as first shipped in the prototype.
## Never edit these arrays (except tests/docs that pin the mapping); a new catalogue look
## belongs to a new function version, not to v1.
const SEED_V1_LOOKS := [
	0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17,
]
const SEED_V1_WEIGHTS := [
	3, 2, 3, 1, 2, 1, 1, 2, 1, 2, 1, 1, 1, 1, 1, 1, 2, 1,
]


static func count() -> int:
	return LOOKS.size()


## Any index outside the catalogue is look 0, so invalid saves and prototype callers never
## create duplicate templates or make 2D and 3D disagree.
static func normalize(index: int) -> int:
	return index if index >= 0 and index < LOOKS.size() else 0


static func look(index: int) -> Dictionary:
	return LOOKS[normalize(index)]


static func skin(index: int) -> Color:
	return SKIN[clampi(index, 0, SKIN.size() - 1)]


static func hair(index: int) -> Color:
	return HAIR[clampi(index, 0, HAIR.size() - 1)]


static func accent(index: int) -> Color:
	return ACCENT[clampi(index, 0, ACCENT.size() - 1)]


static func has(look_index: int, accessory: String) -> bool:
	return look(look_index).accessories.has(accessory)


## Version 1 of the stable, pure assignment used by the prototype tool and old-world
## migration. A custom integer hash (no global RNG, no engine hash), then a weighted choice
## over the frozen v1 table. Appending catalogue looks never changes these results; a
## future extension adds `look_for_seed_v2` for newly created figures instead.
static func look_for_seed_v1(seed: int) -> int:
	var h := seed & 0x7fffffff
	h = (h ^ (h >> 16)) & 0x7fffffff
	h = (h * 1103515245 + 12345) & 0x7fffffff
	h = (h ^ (h >> 13)) & 0x7fffffff
	h = (h * 22695477 + 1) & 0x7fffffff
	h = (h ^ (h >> 16)) & 0x7fffffff
	var total := 0
	for weight in SEED_V1_WEIGHTS: total += weight
	var pick := h % total
	for i in SEED_V1_WEIGHTS.size():
		pick -= SEED_V1_WEIGHTS[i]
		if pick < 0: return SEED_V1_LOOKS[i]
	return SEED_V1_LOOKS[SEED_V1_LOOKS.size() - 1]
