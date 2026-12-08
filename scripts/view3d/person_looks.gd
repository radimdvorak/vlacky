extends RefCounted
## Character Art III: eighteen pre-composed person looks, each a fixed tuple of shared
## parts (hair style, hair colour, skin, clothes, face detail, accessories).
##
## Look 0 is the production C model and must stay bit-identical; person_model.gd keeps its
## original code path for it. Only the other looks use the catalogue. The catalogue is
## append-only: a saved look is an index, so new looks may only be added at the end.
##
## Parts are shared and combined, but the looks are matched by hand: no independent random
## draw of every property. `look_for_seed` assigns a look deterministically from an integer
## seed (world counter, position hash) without touching a global RNG.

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

## Hair: brown, dark brown, light, red, grey. The two-tone paint is derived from each base.
const HAIR := [
	Color("7a4f33"),
	Color("3e2a1d"),
	Color("c69254"),
	Color("a4542f"),
	Color("9b958d"),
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

## hair: 0 short, 1 parted, 2 messy, 3 long, 4 pigtails, 5 bun
## clothes: 0 C jacket, 1 sweater, 2 overalls, 3 dress, 4 vest
## face: 0 C, 1 raised brows, 2 moustache, 3 short beard
## accessories: any of glasses, cap, hat, backpack, scarf, railway_cap
const LOOKS := [
	{"name": "C", "archetype": "malovaná hračka", "hair": 0, "hair_color": 0, "skin": 0, "clothes": 0, "face": 0, "accessories": [], "accent": 0},
	{"name": "kluk", "archetype": "chlapec", "hair": 1, "hair_color": 2, "skin": 0, "clothes": 1, "face": 1, "accessories": ["cap"], "accent": 0},
	{"name": "děvče", "archetype": "děvče", "hair": 4, "hair_color": 0, "skin": 1, "clothes": 3, "face": 0, "accessories": [], "accent": 2},
	{"name": "mladý muž", "archetype": "mladý muž", "hair": 1, "hair_color": 1, "skin": 2, "clothes": 4, "face": 1, "accessories": [], "accent": 5},
	{"name": "mladá žena", "archetype": "mladá žena", "hair": 3, "hair_color": 1, "skin": 0, "clothes": 3, "face": 0, "accessories": ["scarf"], "accent": 4},
	{"name": "dědeček", "archetype": "dědeček", "hair": 0, "hair_color": 4, "skin": 0, "clothes": 4, "face": 2, "accessories": ["glasses"], "accent": 5},
	{"name": "babička", "archetype": "babička", "hair": 5, "hair_color": 4, "skin": 1, "clothes": 3, "face": 0, "accessories": ["glasses", "scarf"], "accent": 4},
	{"name": "turista", "archetype": "turista", "hair": 2, "hair_color": 2, "skin": 2, "clothes": 1, "face": 1, "accessories": ["cap", "backpack"], "accent": 3},
	{"name": "železničář", "archetype": "železničář", "hair": 1, "hair_color": 1, "skin": 2, "clothes": 4, "face": 2, "accessories": ["railway_cap"], "accent": 7},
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
const WEIGHTS := [
	3, 2, 3, 1, 2, 1, 1, 2, 1, 2, 1, 1, 1, 1, 1, 1, 2, 1,
]


static func count() -> int:
	return LOOKS.size()


static func look(index: int) -> Dictionary:
	return LOOKS[clampi(index, 0, LOOKS.size() - 1)]


static func skin(index: int) -> Color:
	return SKIN[clampi(index, 0, SKIN.size() - 1)]


static func hair(index: int) -> Color:
	return HAIR[clampi(index, 0, HAIR.size() - 1)]


static func accent(index: int) -> Color:
	return ACCENT[clampi(index, 0, ACCENT.size() - 1)]


static func has(look_index: int, accessory: String) -> bool:
	return look(look_index).accessories.has(accessory)


## The stable, pure assignment used by the prototype tool and the future save format.
## A custom integer hash (no global RNG, no engine hash), then a weighted choice over the
## append-only catalogue. The same seed always returns the same look.
static func look_for_seed(seed: int) -> int:
	var h := seed & 0x7fffffff
	h = (h ^ (h >> 16)) & 0x7fffffff
	h = (h * 1103515245 + 12345) & 0x7fffffff
	h = (h ^ (h >> 13)) & 0x7fffffff
	h = (h * 22695477 + 1) & 0x7fffffff
	h = (h ^ (h >> 16)) & 0x7fffffff
	var total := 0
	for weight in WEIGHTS: total += weight
	var pick := h % total
	for i in LOOKS.size():
		pick -= WEIGHTS[i]
		if pick < 0: return i
	return LOOKS.size() - 1
