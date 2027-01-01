extends RefCounted
## Datový katalog hudby: skladby, licence a seznamy. Přidání skladby nebo seznamu
## nevyžaduje změnu herní logiky; přehrávání čte jen přes funkce níže.

const DIRECTORY := "res://sounds/music/"
const CC0 := "CC0 1.0"
const CC0_URL := "https://creativecommons.org/publicdomain/zero/1.0/legalcode"
const CC_BY := "CC BY 4.0"
const CC_BY_URL := "https://creativecommons.org/licenses/by/4.0/legalcode"
const ORIGINAL_AUTHOR := "Projekt Vláčky"
const ORIGINAL_LICENSE := "MIT (repozitář)"
const SEASONS := ["spring", "summer", "autumn", "winter"]

## Každá skladba má stabilní id (název souboru bez přípony), zobrazovaný název a licenční údaje.
## Originální skladby jsou součástí repozitáře; ostatní jsou převzaté a upravené (Ogg, hlasitost).
const TRACKS := [
	{"id": "little-journey", "title": "Malá cesta", "author": ORIGINAL_AUTHOR, "license": ORIGINAL_LICENSE},
	{"id": "sunny-branch", "title": "Slunečná odbočka", "author": ORIGINAL_AUTHOR, "license": ORIGINAL_LICENSE},
	{"id": "platform-waltz", "title": "Nástupištní valčík", "author": ORIGINAL_AUTHOR, "license": ORIGINAL_LICENSE},
	{"id": "picnic-express", "title": "Výletní expres", "author": ORIGINAL_AUTHOR, "license": ORIGINAL_LICENSE},
	{"id": "evening-lights", "title": "Večerní světla", "author": ORIGINAL_AUTHOR, "license": ORIGINAL_LICENSE},
	{"id": "snow-bells", "title": "Sněhové zvonky", "author": ORIGINAL_AUTHOR, "license": ORIGINAL_LICENSE},
	{"id": "blossom-morning", "title": "Jarní ráno", "author": ORIGINAL_AUTHOR, "license": ORIGINAL_LICENSE},
	{"id": "golden-leaves", "title": "Zlaté listí", "author": ORIGINAL_AUTHOR, "license": ORIGINAL_LICENSE},
	{"id": "first-light-particles", "title": "První světlo", "original_title": "First Light Particles",
		"author": "Yoiyami", "license": CC0, "license_url": CC0_URL,
		"source_url": "https://opengameart.org/content/first-light-particles-%E2%80%93-cc0-atmospheric-pianoambient-track"},
	{"id": "snow-theme", "title": "Sněžná procházka", "original_title": "Snow Theme (Through the Snow)",
		"author": "Cleyton Kauffman", "license": CC0, "license_url": CC0_URL,
		"source_url": "https://opengameart.org/content/snow-theme"},
	{"id": "winter-chimes", "title": "Zimní zvonkohra", "original_title": "Winter Chimes",
		"author": "Kevin MacLeod (incompetech.com)", "license": CC_BY, "license_url": CC_BY_URL,
		"source_url": "https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100009"},
	{"id": "emotional-piano", "title": "Citlivý klavír", "original_title": "Emotional Piano",
		"author": "Centurion_of_war", "license": CC0, "license_url": CC0_URL,
		"source_url": "https://opengameart.org/content/emotional-piano-0"},
	{"id": "its-snowtime", "title": "Čas sněhu", "original_title": "IT'S SNOWTIME: A Free Festive Music Loop",
		"author": "Fablefly Music", "license": CC_BY, "license_url": CC_BY_URL,
		"source_url": "https://fablefly-music.itch.io/its-snowtime"},
	{"id": "jingle-bells-calm", "title": "Rolničky (klidně)", "original_title": "Jingle Bells (Calm)",
		"author": "Kevin MacLeod (incompetech.com)", "license": CC_BY, "license_url": CC_BY_URL,
		"source_url": "https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100188"},
	{"id": "cheerful-christmas-time", "title": "Veselé vánoční chvíle", "original_title": "Cheerful Christmas Time",
		"author": "Tarush Singhal (Faccio)", "license": CC0, "license_url": CC0_URL,
		"source_url": "https://opengameart.org/content/cheerful-christmas-time"},
	{"id": "evening-fall-harp", "title": "Večerní harfa", "original_title": "Evening Fall (Harp)",
		"author": "Kevin MacLeod (incompetech.com)", "license": CC_BY, "license_url": CC_BY_URL,
		"source_url": "https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100236"},
	{"id": "silent-night", "title": "Tichá noc", "original_title": "Silent Night",
		"author": "Kevin MacLeod (incompetech.com)", "license": CC_BY, "license_url": CC_BY_URL,
		"source_url": "https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100075"},
	{"id": "midnight-clear", "title": "Půlnoční koleda", "original_title": "It Came Upon a Midnight Clear",
		"author": "Kevin MacLeod (incompetech.com)", "license": CC_BY, "license_url": CC_BY_URL,
		"source_url": "https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100191"},
	{"id": "oh-holy-night", "title": "Ó svatá noci", "original_title": "Oh Holy Night",
		"author": "Kevin MacLeod (incompetech.com)", "license": CC_BY, "license_url": CC_BY_URL,
		"source_url": "https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100127"},
	{"id": "wish-merry-christmas", "title": "Přejeme veselé Vánoce", "original_title": "We Wish You a Merry Christmas",
		"author": "Kevin MacLeod (incompetech.com)", "license": CC_BY, "license_url": CC_BY_URL,
		"source_url": "https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100369"},
	{"id": "oh-christmas-tree", "title": "Ó, vánoční stromečku", "original_title": "Oh, Christmas Tree",
		"author": "Kevin MacLeod (incompetech.com)", "license": CC_BY, "license_url": CC_BY_URL,
		"source_url": "https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100366"},
	{"id": "deck-the-halls", "title": "Ozdobme síně", "original_title": "Deck the Halls (Christmas Song)",
		"author": "Dizzy Crow", "license": CC_BY, "license_url": CC_BY_URL,
		"source_url": "https://opengameart.org/content/deck-the-halls-christmas-song-203"},
	{"id": "cherry-blossom", "title": "Třešňový květ", "original_title": "Cherry Blossom",
		"author": "Kevin MacLeod (incompetech.com)", "license": CC_BY, "license_url": CC_BY_URL,
		"source_url": "https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100382"},
	{"id": "morning", "title": "Ráno na louce", "original_title": "Morning",
		"author": "Kevin MacLeod (incompetech.com)", "license": CC_BY, "license_url": CC_BY_URL,
		"source_url": "https://incompetech.com/music/royalty-free/index.html?isrc=USUAN2300003"},
	{"id": "water-droplets", "title": "Kapky na řece", "original_title": "Water Droplets on the River",
		"author": "Kevin MacLeod (incompetech.com)", "license": CC_BY, "license_url": CC_BY_URL,
		"source_url": "https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100427"},
	{"id": "ranz-des-vaches", "title": "Pastýřská píseň", "original_title": "Ranz des Vaches",
		"author": "Kevin MacLeod (incompetech.com)", "license": CC_BY, "license_url": CC_BY_URL,
		"source_url": "https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100676"},
	{"id": "forest-and-trees", "title": "Les a stromy", "original_title": "The Forest and the Trees",
		"author": "Kevin MacLeod (incompetech.com)", "license": CC_BY, "license_url": CC_BY_URL,
		"source_url": "https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100766"},
	{"id": "somewhere-sunny", "title": "Někde svítí slunce", "original_title": "Somewhere Sunny (ver 2)",
		"author": "Kevin MacLeod (incompetech.com)", "license": CC_BY, "license_url": CC_BY_URL,
		"source_url": "https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100567"},
	{"id": "sunflower-field", "title": "Slunečnicové pole", "original_title": "Champ de tournesol",
		"author": "Komiku", "license": CC0, "license_url": CC0_URL,
		"source_url": "https://loyaltyfreakmusic.com/music/time-for-adventure-vol-1/"},
	{"id": "red-hair-blue-sky", "title": "Modré nebe", "original_title": "Red Hair, Blue Sky",
		"author": "Monplaisir", "license": CC0, "license_url": CC0_URL,
		"source_url": "https://loyaltyfreakmusic.com/music/relaxing-ukulele/"},
	{"id": "beach-party", "title": "Den na pláži", "original_title": "Beach Party",
		"author": "Kevin MacLeod (incompetech.com)", "license": CC_BY, "license_url": CC_BY_URL,
		"source_url": "https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100613"},
	{"id": "evening", "title": "Podzimní večer", "original_title": "Evening",
		"author": "Kevin MacLeod (incompetech.com)", "license": CC_BY, "license_url": CC_BY_URL,
		"source_url": "https://incompetech.com/music/royalty-free/index.html?isrc=USUAN2300002"},
	{"id": "midnight-tale", "title": "Pohádka u ohně", "original_title": "Midnight Tale",
		"author": "Kevin MacLeod (incompetech.com)", "license": CC_BY, "license_url": CC_BY_URL,
		"source_url": "https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1900004"},
	{"id": "windswept", "title": "Ve větru", "original_title": "Windswept",
		"author": "Kevin MacLeod (incompetech.com)", "license": CC_BY, "license_url": CC_BY_URL,
		"source_url": "https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100757"},
	{"id": "autumn-day", "title": "Podzimní den", "original_title": "Autumn Day",
		"author": "Kevin MacLeod (incompetech.com)", "license": CC_BY, "license_url": CC_BY_URL,
		"source_url": "https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100765"},
	{"id": "clear-air", "title": "Čistý vzduch", "original_title": "Clear Air",
		"author": "Kevin MacLeod (incompetech.com)", "license": CC_BY, "license_url": CC_BY_URL,
		"source_url": "https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100626"},
	{"id": "light-thought", "title": "Lehká myšlenka", "original_title": "Light Thought var 1",
		"author": "Kevin MacLeod (incompetech.com)", "license": CC_BY, "license_url": CC_BY_URL,
		"source_url": "https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1200006"},
	{"id": "country-side", "title": "Den na venkově", "original_title": "Another day in the country side",
		"author": "Komiku", "license": CC0, "license_url": CC0_URL,
		"source_url": "https://loyaltyfreakmusic.com/music/the-adventure-goes-on-vol-2/"},
	{"id": "grand-village", "title": "Velká vesnice", "original_title": "Le Grand Village",
		"author": "Komiku", "license": CC0, "license_url": CC0_URL,
		"source_url": "https://loyaltyfreakmusic.com/music/time-for-adventure-vol-1/"},
	{"id": "heartwarming", "title": "Pro zahřátí", "original_title": "Heartwarming",
		"author": "Kevin MacLeod (incompetech.com)", "license": CC_BY, "license_url": CC_BY_URL,
		"source_url": "https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100207"},
	{"id": "teddy-bear-waltz", "title": "Medvídkův valčík", "original_title": "Teddy Bear Waltz",
		"author": "Kevin MacLeod (incompetech.com)", "license": CC_BY, "license_url": CC_BY_URL,
		"source_url": "https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1700064"},
]

## Seznamy. `tracks` je plochý výběr; `boost` jsou skladby, které se v každém kole hrají navíc
## (sezónní skladba); `groups` drží poměr skupin v každém kole (`per_cycle` z `tracks`).
## Advent: 7 z 10 atmosférických a 3 z 6 koled v každém kole deseti skladeb (~70 % / 30 %).
const PLAYLISTS := [
	{"id": "auto", "title": "Automaticky"},
	{"id": "all_year", "title": "Celoroční", "tracks": ["little-journey", "sunny-branch", "platform-waltz", "picnic-express", "evening-lights", "snow-bells", "blossom-morning", "golden-leaves",
		"clear-air", "light-thought", "country-side", "grand-village", "heartwarming", "teddy-bear-waltz"]},
	{"id": "spring", "title": "Jaro", "tracks": ["blossom-morning", "little-journey", "platform-waltz", "picnic-express",
		"cherry-blossom", "morning", "water-droplets", "ranz-des-vaches", "forest-and-trees",
		"country-side", "heartwarming", "teddy-bear-waltz"], "boost": ["blossom-morning"]},
	{"id": "summer", "title": "Léto", "tracks": ["sunny-branch", "little-journey", "platform-waltz", "picnic-express",
		"somewhere-sunny", "sunflower-field", "red-hair-blue-sky", "beach-party",
		"clear-air", "country-side", "grand-village"], "boost": ["sunny-branch"]},
	{"id": "autumn", "title": "Podzim", "tracks": ["golden-leaves", "evening-lights", "little-journey", "platform-waltz",
		"evening", "midnight-tale", "windswept", "autumn-day",
		"clear-air", "light-thought", "teddy-bear-waltz"], "boost": ["golden-leaves"]},
	{"id": "winter", "title": "Zima", "tracks": ["snow-bells", "first-light-particles", "snow-theme", "winter-chimes", "emotional-piano", "evening-lights"], "boost": ["snow-bells"]},
	{"id": "advent", "title": "Advent / Vánoce", "groups": [
		{"per_cycle": 7, "tracks": ["jingle-bells-calm", "cheerful-christmas-time", "evening-fall-harp", "its-snowtime", "first-light-particles", "snow-theme", "winter-chimes", "emotional-piano", "snow-bells", "evening-lights"]},
		{"per_cycle": 3, "tracks": ["silent-night", "midnight-clear", "oh-holy-night", "wish-merry-christmas", "oh-christmas-tree", "deck-the-halls"]},
	]},
]


static func track(id: String) -> Dictionary:
	for entry in TRACKS:
		if entry.id == id: return entry
	return {}


static func has_track(id: String) -> bool:
	return not track(id).is_empty()


static func path_of(id: String) -> String:
	return DIRECTORY + id + ".ogg"


## Track display title in the effective language (the Czech title is
## the translation key; authors, licences and URLs are never
## translated and stay in the entry data untouched).
static func title_of(id: String) -> String:
	return TranslationServer.translate(str(track(id).get("title", "")))


static func playlist(id: String) -> Dictionary:
	for entry in PLAYLISTS:
		if entry.id == id: return entry
	return {}


static func has_playlist(id: String) -> bool:
	return not playlist(id).is_empty()


static func playlist_ids() -> Array:
	var ids: Array = []
	for entry in PLAYLISTS: ids.append(entry.id)
	return ids


static func playlist_title(id: String) -> String:
	return TranslationServer.translate(str(playlist(id).get("title", "")))


## Roční období se hraje svým seznamem; jiné hodnoty patří k celoročnímu seznamu.
static func season_playlist(season: String) -> String:
	return season if SEASONS.has(season) else "all_year"


## Seznam, který se v daném datu vybere z volby `auto` (advent se hraje celý prosinec v zimě).
static func resolve_playlist(choice: String, season: String, date: Dictionary) -> String:
	if choice != "auto": return choice
	if season == "winter" and int(date.get("month", 0)) == 12: return "advent"
	return season_playlist(season)


static func playlist_contains(playlist_id: String, track_id: String) -> bool:
	var entry := playlist(playlist_id)
	if entry.has("groups"):
		for group in entry.groups:
			if group.tracks.has(track_id): return true
		return false
	return entry.get("tracks", []).has(track_id) or entry.get("boost", []).has(track_id)
