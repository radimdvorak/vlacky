extends RefCounted
## The colours of tyre tracks and of the path through a field, as small textures that
## the map and the 3D view share. Along U a track goes from gone (0) to fresh (1), across
## V from one edge to the other, so that one coordinate fades it without touching colours.
const Tracks := preload("res://scripts/drive_tracks.gd")
const AGES := 128
const PROFILE := 8
const PATH_PROFILE := 32
## Tyres darken the ground (they multiply it), so they fit any light and any meadow.
const TYRES := {"spring": Color("c3d3a4"), "summer": Color("c8d1a0"), "autumn": Color("d0c19c"), "winter": Color("c2d2e2")}
## What the lying crops of the 3D view and the ground between them are multiplied by.
const BEDS := {"spring": Color("cddab0"), "summer": Color("e0cfa8"), "autumn": Color("dfcbab"), "winter": Color.WHITE}
## Pressed stalks: the bed, and light and dark streaks along the way.
const PATHS := {
	"spring": [Color("9fba70"), Color("c8dc9c"), Color("82a056")],
	"summer": [Color("cdb36a"), Color("e8d48f"), Color("ae8f48")],
	"autumn": [Color("cfae74"), Color("e3c78f"), Color("a88550")],
}

static var _textures: Dictionary = {}


## White where there is no track: to be multiplied with the ground.
static func tyres(season: String) -> ImageTexture:
	if _textures.has(season): return _textures[season]
	var image := Image.create(AGES, PROFILE, false, Image.FORMAT_RGB8)
	for y in PROFILE:
		var middle := 1.0 - absf((y + 0.5) / PROFILE * 2.0 - 1.0)
		for x in AGES: image.set_pixel(x, y, Color.WHITE.lerp(TYRES[season], strength(x) * smoothstep(0.0, 0.55, middle)))
	return _keep(season, image)


## For the ribbon of the 3D view: V 0 to 0.5 is a tyre, 0.5 to 1 the whole width of a bed.
static func ribbon(season: String) -> ImageTexture:
	var key := season + "_ribbon"
	if _textures.has(key): return _textures[key]
	var image := Image.create(AGES, PROFILE * 4, false, Image.FORMAT_RGB8)
	for y in PROFILE * 4:
		var bed := y >= PROFILE * 2
		var middle := 1.0 - absf((y % (PROFILE * 2) + 0.5) / PROFILE - 1.0)
		var color: Color = BEDS[season] if bed else TYRES[season]
		for x in AGES: image.set_pixel(x, y, Color.WHITE.lerp(color, strength(x) * smoothstep(0.0, 0.4 if bed else 0.55, middle)))
	return _keep(key, image)


## The path to be laid over the standing ears of the map.
static func path(season: String) -> ImageTexture:
	var key := season + "_path"
	if _textures.has(key): return _textures[key]
	var colors: Array = PATHS[season]
	var image := Image.create(AGES, PATH_PROFILE, false, Image.FORMAT_RGBA8)
	for y in PATH_PROFILE:
		var middle := 1.0 - absf((y + 0.5) / PATH_PROFILE * 2.0 - 1.0)
		var streak := sin(y * 2.1) * 0.6 + sin(y * 0.9 + 1.0) * 0.4
		var color: Color = colors[0].lerp(colors[1] if streak > 0.0 else colors[2], absf(streak) * 0.8)
		for x in AGES: image.set_pixel(x, y, Color(color, strength(x) * smoothstep(0.0, 0.3, middle) * 0.94))
	return _keep(key, image)


static func _keep(key: String, image: Image) -> ImageTexture:
	image.generate_mipmaps()
	_textures[key] = ImageTexture.create_from_image(image)
	return _textures[key]


## Full until the hold is over, then gently to nothing.
static func strength(column: int) -> float:
	return smoothstep(0.0, Tracks.RISE_SECONDS / Tracks.LIFE, float(column) / (AGES - 1))
