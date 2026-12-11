extends RefCounted
## Shared portraits for passengers in the world and in the character picker.

const Looks := preload("res://scripts/person_looks.gd")
const Outfits := preload("res://scripts/person_outfits.gd")
const BatchCanvas := preload("res://scripts/batch_canvas.gd")
const KINDS := ["", "person", "cat", "dog", "turtle", "deer", "rabbit", "snowman"]
## Seasonal torso layers that overdraw base clothes (membership test only, no allocation).
const COVERING_LAYERS := ["sweater", "jacket", "coat"]
## Benchmark A/B only (`perf_fixes` without O2): draw catalogue looks without the cache.
static var cached_looks := true
## Triangles of a catalogue portrait (shadow included) per [look, dress, tint], recorded
## once without a transform. Saved worlds may carry any clothes colour, so the cache is
## bounded; past the limit it starts again (a re-recorded look has the same triangles).
static var _look_triangles := {}
const LOOK_CACHE_LIMIT := 128


## `christmas` puts a red cap with a white pom-pom on a person (animals stay as they are).
## `look` is the Character Art III catalogue index; look 0 is the original C portrait.
## `dress` is the Character Art V clothing state (`person_outfits.gd`); -1 derives
## it from `christmas` alone (the legacy dresses 0/1), which keeps every existing
## caller pixel-identical while the pilot switch is off.
static func draw_character(canvas, kind: String, tint: Color, christmas := false, look := 0, dress := -1) -> void:
	look = Looks.normalize(look)
	if dress < 0:
		dress = 1 if christmas else 0
	# Looks without a seasonal outfit share the legacy cache entries (like 3D).
	dress = Outfits.normalize_dress(look, dress)
	var christmas_on := Outfits.is_christmas_dress(dress)
	if kind == "person" and look > 0 and cached_looks and canvas is BatchCanvas:
		# A catalogue look costs 3-4x look 0 to tessellate; a walking figure redraws it
		# on every bob step, so replay its recorded triangles under the figure's transform.
		# Saved JSON colours are floats: the 8-bit key (like ModelLOD) keeps rounding noise
		# from filling the cache; the entry draws the colour it was first recorded with.
		var key := [look, dress, Color8(clampi(tint.r8, 0, 255), clampi(tint.g8, 0, 255), clampi(tint.b8, 0, 255), clampi(tint.a8, 0, 255))]
		var triangles = _look_triangles.get(key)
		if triangles == null:
			if _look_triangles.size() >= LOOK_CACHE_LIMIT: _look_triangles.clear()
			var recorder := BatchCanvas.new(canvas.target)
			recorder.draw_circle(Vector2(2, 8), 14, Color(0, 0, 0, 0.14))
			_person_look(recorder, tint, christmas, look, dress)
			triangles = recorder.recorded()
			_look_triangles[key] = triangles
		canvas.append_recorded(triangles)
		return
	canvas.draw_circle(Vector2(2, 8), 14, Color(0, 0, 0, 0.14))
	if kind == "person" and look > 0:
		_person_look(canvas, tint, christmas, look, dress)
		return
	match kind:
		"rabbit":
			var coat := Color("eee0c5")
			canvas.draw_circle(Vector2(12, 9), 5, Color("faf1df"))
			_ellipse(canvas, Vector2(0, 8), Vector2(13, 11), coat)
			for x in [-7, 7]:
				_ellipse(canvas, Vector2(x, -19), Vector2(4, 13), coat)
				_ellipse(canvas, Vector2(x, -20), Vector2(1.8, 9), Color("d5aaa1"))
				_ellipse(canvas, Vector2(x, 17), Vector2(6, 3), Color("faf1df"))
			canvas.draw_circle(Vector2(0, -4), 11, coat)
			_eyes(canvas, -6, 4)
			canvas.draw_circle(Vector2(0, -1), 2, Color("bf8e88"))
		"person":
			var outfit0: Dictionary = Outfits.outfit(0, Outfits.dress_state(dress)) if dress >= 2 else {}
			var knit0 := String(outfit0.get("headwear", "keep")) == "knit"
			var cap0 := knit0 or (christmas_on and dress >= 2)
			var cap_extent0 := 0.75
			var cap_points0 := 4
			if christmas_on and dress >= 2:
				cap_extent0 = 1.3
				cap_points0 = 6
			elif knit0 and String(outfit0.get("knit_style", "pom")) == "beanie":
				cap_extent0 = 1.57
				cap_points0 = 7
			# A covering seasonal layer overdraws the base jacket completely, but
			# only an opaque tint truly hides what is underneath.
			if not (tint.a >= 1.0 and String(outfit0.get("layer", "none")) in COVERING_LAYERS):
				_box(canvas, Rect2(-12, -1, 24, 21), tint, 9)
			_seasonal_2d_torso(canvas, tint, outfit0, 0)
			canvas.draw_circle(Vector2(0, -9), 11, Color("f2ca99"))
			if not cap0:
				canvas.draw_arc(Vector2(0, -10), 10, PI, TAU, 16, Color("80573c"), 5, true)
			else:
				_hair_cap_side_arcs(canvas, Color("80573c"), cap_extent0, cap_points0)
			_eyes(canvas, -9, 4)
			canvas.draw_arc(Vector2(0, -7), 3, 0, PI, 10, Color("a16c54"), 1.2, true)
			_seasonal_2d_scarf(canvas, outfit0)
			if knit0: _knit_2d(canvas, outfit0)
			if christmas_on: _santa_cap(canvas)
		"cat":
			var coat := Color("c89462")
			canvas.draw_arc(Vector2(11, 7), 9, -PI * 0.7, PI * 0.65, 20, coat, 5, true)
			_box(canvas, Rect2(-10, 0, 21, 18), coat, 8)
			for x in [-6, 6]: canvas.draw_circle(Vector2(x, 17), 4, Color("ead0a1"))
			canvas.draw_colored_polygon(PackedVector2Array([Vector2(-12, -9), Vector2(-11, -23), Vector2(-1, -15)]), coat)
			canvas.draw_colored_polygon(PackedVector2Array([Vector2(12, -9), Vector2(11, -23), Vector2(1, -15)]), coat)
			canvas.draw_circle(Vector2(0, -6), 12, coat)
			for side in [-1, 1]:
				canvas.draw_colored_polygon(PackedVector2Array([Vector2(7 * side, -14), Vector2(10 * side, -20), Vector2(11 * side, -12)]), Color("dba9a0"))
				for y in [-3, 1]: canvas.draw_line(Vector2(6 * side, -3), Vector2(17 * side, y), Color("80634c"), 1, true)
			canvas.draw_circle(Vector2(0, -2), 5, Color("f1dfb9"))
			_eyes(canvas, -8, 4)
			canvas.draw_circle(Vector2(0, -4), 1.7, Color("a36e67"))
		"dog":
			var coat := Color("d4b184")
			canvas.draw_polyline(PackedVector2Array([Vector2(9, 9), Vector2(17, 5), Vector2(19, -1)]), coat, 5, true)
			_box(canvas, Rect2(-11, 0, 22, 18), coat, 8)
			for x in [-6, 6]: canvas.draw_circle(Vector2(x, 17), 4, Color("efd5aa"))
			canvas.draw_circle(Vector2(0, -7), 12, coat)
			for x in [-17, 9]: _box(canvas, Rect2(x, -17, 8, 19), Color("8e6b51"), 5)
			canvas.draw_circle(Vector2(0, -1), 7, Color("f1dfbf"))
			_eyes(canvas, -9, 4)
			canvas.draw_circle(Vector2(0, -4), 2.8, Color("56483e"))
			canvas.draw_arc(Vector2(0, 0), 3, 0, PI, 10, Color("967059"), 1.2, true)
		"turtle":
			for x in [-12, 12]:
				for y in [-6, 12]: canvas.draw_circle(Vector2(x, y), 4, Color("9cbf75"))
			canvas.draw_circle(Vector2(0, -15), 7, Color("b4d28c"))
			canvas.draw_circle(Vector2(0, 3), 14, Color("527b51"))
			canvas.draw_circle(Vector2(0, 3), 12, Color("80a967"))
			var shell := PackedVector2Array()
			for i in 7: shell.append(Vector2(0, 3) + Vector2.from_angle(i * TAU / 6) * 6)
			canvas.draw_polyline(shell, Color("527b51"), 1.8, true)
			for i in 6: canvas.draw_line(shell[i], Vector2(0, 3) + Vector2.from_angle(i * TAU / 6) * 11, Color("527b51"), 1.5, true)
			for x in [-2.5, 2.5]: canvas.draw_circle(Vector2(x, -17), 1.1, Color("4d423b"))
		"deer":
			var coat := Color("ba8b61")
			for x in [-8, 7]:
				canvas.draw_line(Vector2(x, 8), Vector2(x, 20), coat, 3.5, true)
				canvas.draw_circle(Vector2(x, 20), 2.4, Color("795f4d"))
			_ellipse(canvas, Vector2(0, 8), Vector2(14, 9), coat)
			canvas.draw_circle(Vector2(-13, 4), 4, Color("eed9b9"))
			canvas.draw_line(Vector2(7, 6), Vector2(7, -7), coat, 10, true)
			canvas.draw_colored_polygon(PackedVector2Array([Vector2(0, -10), Vector2(-8, -22), Vector2(-1, -24), Vector2(6, -10)]), coat)
			canvas.draw_colored_polygon(PackedVector2Array([Vector2(10, -10), Vector2(15, -25), Vector2(21, -22), Vector2(16, -8)]), coat)
			canvas.draw_line(Vector2(0, -15), Vector2(-3, -20), Color("d9b0a1"), 3, true)
			canvas.draw_line(Vector2(15, -15), Vector2(17, -21), Color("d9b0a1"), 3, true)
			canvas.draw_circle(Vector2(7, -7), 9, coat)
			_ellipse(canvas, Vector2(13, -2), Vector2(7, 5), Color("ead2ae"))
			canvas.draw_circle(Vector2(9, -10), 1.5, Color("4d423b"))
			canvas.draw_circle(Vector2(18, -3), 2, Color("604b3e"))
			for spot in [Vector2(-6, 6), Vector2(0, 4), Vector2(2, 10)]: canvas.draw_circle(spot, 2, Color("f3ddbb"))
		"snowman":
			# Snowman Sněhošlápek: two short legs (so he can walk), a snow body and head, chestnut eyes,
			# a carrot nose, a red scarf, a blue knitted cap with a red pom-pom and red mittens.
			var snow := Color("f3f8fb")
			for x in [-5.5, 5.5]: _box(canvas, Rect2(x - 3.6, 13, 7.2, 8.5), Color("6b4a33"), 3)
			_ellipse(canvas, Vector2(0, 4), Vector2(12, 12), snow)
			_ellipse(canvas, Vector2(0, 12), Vector2(10, 3.2), Color("d7e4ee"))
			_ellipse(canvas, Vector2(0, -11), Vector2(10.2, 10.2), snow)
			for x in [-13.5, 13.5]: canvas.draw_circle(Vector2(x, 2.5), 3.4, Color("d8453a"))
			_ellipse(canvas, Vector2(0, -17), Vector2(10.6, 6.6), Color("3f7fc4"))
			_box(canvas, Rect2(-10.3, -12.6, 20.6, 2.6), Color("f4f1ea"), 1)
			canvas.draw_circle(Vector2(0, -25.4), 3.4, Color("d8453a"))
			for side in [-1, 1]:
				canvas.draw_circle(Vector2(4.2 * side, -9), 1.7, Color("8b4a26"))
				canvas.draw_circle(Vector2(4.2 * side + 0.6, -9.6), 0.55, Color("fff6e6"))
			canvas.draw_colored_polygon(PackedVector2Array([Vector2(0.6, -7.0), Vector2(0.6, -4.6), Vector2(9, -5.9)]), Color("f08a2c"))
			canvas.draw_arc(Vector2(-1.6, -5.5), 2.3, 0.25, PI - 0.25, 8, Color("6b3b2a"), 1.1, true)
			_box(canvas, Rect2(-9.8, -1.8, 19.6, 4.2), Color("d8453a"), 2)
			_box(canvas, Rect2(4, 1, 4, 10), Color("d8453a"), 2)


## A compact 2D companion of a catalogue look: the same skin, hair silhouette, clothes
## style, face detail and headwear as the 3D model, as a hint for the world portrait rather
## than a new design. The clothes colour stays on the chest; the smile deepens on darker
## skin so the friendly face reads on every tone.
static func _person_look(canvas, tint: Color, christmas: bool, look: int, dress := -1) -> void:
	if dress < 0:
		dress = 1 if christmas else 0
	var christmas_on := Outfits.is_christmas_dress(dress)
	var outfit: Dictionary = Outfits.outfit(look, Outfits.dress_state(dress)) if dress >= 2 else {}
	var knit_on := String(outfit.get("headwear", "keep")) == "knit"
	# The seasonal Christmas dress (5) replaces the headwear fully; the legacy
	# dress 1 keeps its historic pixels (fingerprints) even where they show.
	var santa_on := christmas_on and dress >= 2
	var cap_on := knit_on or santa_on
	# How far the hair arc ends peek out of the cap dome: the round Santa dome
	# (pom-pom covers the top centre) and the beanie let the arc show almost to
	# the top, the tall knit dome covers it much sooner.
	var cap_extent := 0.75
	var cap_points := 4
	if santa_on:
		cap_extent = 1.3
		cap_points = 6
	elif knit_on and String(outfit.get("knit_style", "pom")) == "beanie":
		# No pom-pom covers the top centre, so the two segments meet there.
		cap_extent = 1.57
		cap_points = 7
	var profile := Looks.look(look)
	var skin := Looks.skin(profile.skin)
	var hair := Looks.hair(profile.hair_color)
	var accent := Looks.accent(profile.accent)
	var clothes: int = profile.clothes
	var cream := Color("f4e8cc")
	var gold := Color("dcae45")
	if Looks.has(look, "backpack"):
		_box(canvas, Rect2(-15, -1, 6, 14), accent.darkened(0.2), 2)
	if int(profile.hair) == 3:
		# Shoulder-length hair behind the head and the neck.
		_box(canvas, Rect2(-12.5, -14, 25, 17), hair.darkened(0.12), 6)
	# Only base primitives the seasonal layer fully overdraws may be skipped,
	# and only under an opaque tint; the rest stays drawn (its ends or sides
	# peek out of the seasonal silhouette). Legacy dresses have no outfit and
	# never skip. The dress skirt flares wider than the coat and always stays.
	var layer_name := String(outfit.get("layer", "none"))
	var covers_torso := tint.a >= 1.0 and layer_name in COVERING_LAYERS
	match clothes:
		1:
			# Sweater: the main box is the seasonal box itself, but the hem and
			# stripe ends peek out of its rounded corners and stay drawn.
			if not covers_torso:
				_box(canvas, Rect2(-12.5, -1, 25, 21), tint, 9)
			_box(canvas, Rect2(-12, 15.5, 24, 4.5), tint.darkened(0.16), 3)
			var stripe := tint.lerp(cream, 0.72)
			_box(canvas, Rect2(-12, 3, 24, 2.2), stripe, 1)
			_box(canvas, Rect2(-12, 11, 24, 2.2), stripe, 1)
		2:
			# Overalls over a striped T-shirt. The tee box, bib insert, pocket and
			# buttons sit fully under the seasonal layer; the tee stripes, the
			# overall bib and hems and the strap tips stay drawn.
			if not covers_torso:
				_box(canvas, Rect2(-12, -1, 24, 21), cream, 9)
			for y in [2.5, 6.5]: _box(canvas, Rect2(-11.5, y, 23, 1.8), accent, 0)
			_box(canvas, Rect2(-11, 9, 22, 11), tint.darkened(0.12), 5)
			if not covers_torso:
				_box(canvas, Rect2(-6.5, 1, 13, 10), tint, 2)
			for x in [-5.0, 5.0]: canvas.draw_line(Vector2(x, 1.5), Vector2(x * 1.5, -1.5), tint.darkened(0.24), 2.2, true)
			if not covers_torso:
				_box(canvas, Rect2(-3, 4, 6, 4.5), tint.darkened(0.12), 1)
				for x in [-4.6, 4.6]: canvas.draw_circle(Vector2(x, 2), 1.1, gold)
			_box(canvas, Rect2(-11, 17, 22, 3), tint.darkened(0.12).lerp(cream, 0.4), 2)
		3:
			# Dress: a fitted bodice, a sash at the waist and a flared skirt over bare legs.
			# The bodice top corners peek out at the neck and the skirt flares
			# wider than the coat, so both stay drawn. The sash, apron and
			# collar circles sit fully under a covering layer. Bare legs stay
			# unless tights or a long coat already cover them.
			if not (covers_torso and (outfit.has("tights") or layer_name == "coat")):
				for x in [-4, 4]: _box(canvas, Rect2(x - 2, 15, 4, 6), skin, 2)
			canvas.draw_colored_polygon(PackedVector2Array([Vector2(-7.5, 8), Vector2(7.5, 8), Vector2(14.5, 18.5), Vector2(-14.5, 18.5)]), tint)
			_box(canvas, Rect2(-14.5, 17, 29, 2.4), cream, 1)
			_box(canvas, Rect2(-9, -2, 18, 12), tint, 6)
			if not covers_torso:
				_box(canvas, Rect2(-8.5, 7, 17, 2.6), accent, 1)
				if Looks.has(look, "apron"):
					canvas.draw_colored_polygon(PackedVector2Array([Vector2(-5, 10), Vector2(5, 10), Vector2(7.5, 17), Vector2(-7.5, 17)]), Color("efe6d4"))
				canvas.draw_circle(Vector2(-4, -1.5), 3, cream)
				canvas.draw_circle(Vector2(4, -1.5), 3, cream)
		4:
			# Waistcoat over a cream shirt. The shirt is wider than the seasonal
			# layer, so its sides stay drawn; waistcoat, V-neck, tie and buttons
			# sit fully under the layer.
			_box(canvas, Rect2(-13, -1, 26, 15), Color("f2ebdc"), 8)
			if not covers_torso:
				_box(canvas, Rect2(-10, -1, 20, 21), tint, 8)
				canvas.draw_colored_polygon(PackedVector2Array([Vector2(-4.5, -1), Vector2(4.5, -1), Vector2(0, 6)]), Color("f2ebdc"))
				canvas.draw_colored_polygon(PackedVector2Array([Vector2(-1.2, -0.5), Vector2(1.2, -0.5), Vector2(1.6, 5.5), Vector2(0, 7), Vector2(-1.6, 5.5)]), accent)
				for y in [9.0, 12.0, 15.0]: canvas.draw_circle(Vector2(0, y), 0.9, gold)
		5:
			# Railway uniform. The shoulder pads peek out of the seasonal top
			# corners and stay drawn; box, belt, buttons and collar are covered
			# (the seasonal layer draws its own collar and centre buttons).
			if not covers_torso:
				_box(canvas, Rect2(-12, -1, 24, 21), tint, 9)
				_box(canvas, Rect2(-12, 12, 24, 2.4), Color("5b3f2c"), 0)
				for x in [-3.0, 3.0]:
					for y in [3.0, 6.5, 10.0]: canvas.draw_circle(Vector2(x, y), 1.0, gold)
				_box(canvas, Rect2(-7, -2.5, 14, 3.5), accent, 2)
			for x in [-11.0, 7.0]: _box(canvas, Rect2(x, -1, 4, 2.4), accent, 1)
		_:
			if not covers_torso:
				# C jacket: placket, buttons and belt.
				_box(canvas, Rect2(-12, -1, 24, 21), tint, 9)
				_box(canvas, Rect2(-1, 0, 2, 12), cream, 0)
				_box(canvas, Rect2(-12, 12, 24, 2.2), Color("5b3f2c"), 0)
				for y in [3.0, 7.0]: canvas.draw_circle(Vector2(0, y), 0.9, gold)
	_seasonal_2d_torso(canvas, tint, outfit, clothes)
	canvas.draw_circle(Vector2(0, -9), 11, skin)
	match int(profile.hair):
		1:
			# Under a seasonal cap the parting is covered by the dome; only the
			# hair arc ends that peek out at the sides stay drawn.
			if not cap_on:
				canvas.draw_arc(Vector2(0, -10), 10, PI, TAU, 16, hair, 5, true)
				canvas.draw_line(Vector2(-5, -18), Vector2(3, -16), hair, 4, true)
			else:
				_hair_cap_side_arcs(canvas, hair, cap_extent, cap_points)
		2:
			if not cap_on:
				canvas.draw_arc(Vector2(0, -10), 10, PI, TAU, 16, hair, 5, true)
			else:
				_hair_cap_side_arcs(canvas, hair, cap_extent, cap_points)
			# Under a knitted cap the messy tufts stay in, like the 3D hair extras;
			# under the seasonal Santa cap they would poke out of the dome sides.
			if not cap_on:
				for x in [-7, 0, 7]: canvas.draw_colored_polygon(PackedVector2Array([Vector2(x - 3, -18), Vector2(x, -24), Vector2(x + 3, -18)]), hair)
		3:
			if not cap_on:
				canvas.draw_arc(Vector2(0, -10), 10, PI, TAU, 16, hair, 5, true)
			else:
				_hair_cap_side_arcs(canvas, hair, cap_extent, cap_points)
			for x in [-10.5, 10.5]: _box(canvas, Rect2(x - 2.5, -12, 5, 13), hair, 2)
		4:
			if not cap_on:
				canvas.draw_arc(Vector2(0, -10), 10, PI, TAU, 16, hair, 5, true)
			else:
				_hair_cap_side_arcs(canvas, hair, cap_extent, cap_points)
			for side in [-1.0, 1.0]:
				_ellipse(canvas, Vector2(14 * side, -6), Vector2(4, 6.5), hair)
				canvas.draw_circle(Vector2(10.5 * side, -11), 2.1, accent)
		5:
			# The bun sits on the crown; under a winter or Christmas cap it drops to the nape.
			if not christmas_on and not knit_on:
				canvas.draw_circle(Vector2(-4, -20.5), 5.5, hair.darkened(0.04))
				canvas.draw_arc(Vector2(-4, -20.5), 5.5, 0.3, 1.2, 6, accent, 1.6, true)
			else:
				canvas.draw_circle(Vector2(-10.5, -5), 4.5, hair.darkened(0.04))
			if not cap_on:
				canvas.draw_arc(Vector2(0, -10), 10, PI, TAU, 16, hair, 5, true)
			else:
				_hair_cap_side_arcs(canvas, hair, cap_extent, cap_points)
		6:
			# A balding crown with grey hair over the ears. Under a cap only the
			# grey side hair near the ears shows; the light crown arc is covered.
			if not cap_on:
				for side in [-1.0, 1.0]: canvas.draw_arc(Vector2(0, -10), 10, PI + (0.0 if side < 0.0 else 2.2), PI + (0.95 if side < 0.0 else PI), 8, hair, 5, true)
				canvas.draw_arc(Vector2(-3, -15), 4, PI * 1.1, PI * 1.6, 6, skin.lightened(0.25), 1.4, true)
			else:
				# The balding arcs never reached the crown, so their side
				# segments stop where the uncapped arcs ended (0.95 rad).
				_hair_cap_side_arcs(canvas, hair, 0.9, 5)
		_:
			if not cap_on:
				canvas.draw_arc(Vector2(0, -10), 10, PI, TAU, 16, hair, 5, true)
			else:
				_hair_cap_side_arcs(canvas, hair, cap_extent, cap_points)
	if Looks.has(look, "scarf") and not bool(outfit.get("scarf", false)):
		_box(canvas, Rect2(-8, -2, 16, 4), accent, 2)
		_box(canvas, Rect2(4, 0, 4, 8), accent, 1)
	_seasonal_2d_scarf(canvas, outfit)
	_eyes(canvas, -9, 4)
	for side in [-1, 1]: canvas.draw_circle(Vector2(4 * side + 0.5, -9.6), 0.5, Color("fff8ec"))
	var brow := hair.darkened(0.2)
	if profile.face >= 1 or int(profile.hair_color) == 4:
		for side in [-1, 1]:
			canvas.draw_line(Vector2(2.6 * side, -13.4), Vector2(6 * side, -14.6 if profile.face == 1 and side > 0 else -13.8), brow, 1.3, true)
	var mouth: Color = [Color("a16c54"), Color("a16c54"), Color("7d3a2c"), Color("4f1f19")][clampi(int(profile.skin), 0, 3)]
	if profile.face == 1: canvas.draw_arc(Vector2(0, -7), 4, 0.15, PI - 0.15, 10, mouth, 1.5, true)
	else: canvas.draw_arc(Vector2(0, -7), 3.2, 0.05, PI - 0.05, 10, mouth, 1.5, true)
	if profile.face == 3:
		_ellipse(canvas, Vector2(0, -1.5), Vector2(7, 3.6), hair.lightened(0.08))
		canvas.draw_arc(Vector2(0, -5.5), 2.4, 0.2, PI - 0.2, 8, mouth, 1.3, true)
	if profile.face == 2 or profile.face == 3:
		var tache := hair.darkened(0.08) if int(profile.hair_color) == 4 else hair.darkened(0.16)
		for side in [-1.0, 1.0]: canvas.draw_line(Vector2(0.4 * side, -5.6), Vector2(4.2 * side, -5.0), tache, 2.2, true)
	if Looks.has(look, "glasses"):
		for x in [-4, 4]: canvas.draw_arc(Vector2(x, -9), 3.4, 0, TAU, 12, Color("3b322c"), 1.2, true)
		canvas.draw_line(Vector2(-1, -9), Vector2(1, -9), Color("3b322c"), 1, true)
	if christmas_on:
		_santa_cap(canvas)
	elif knit_on:
		_knit_2d(canvas, outfit)
	elif Looks.has(look, "hat"):
		_box(canvas, Rect2(-15, -19, 30, 2.4), accent.darkened(0.1), 1)
		_box(canvas, Rect2(-7, -26, 14, 8), accent, 3)
		_box(canvas, Rect2(-7, -21, 14, 2.2), accent.darkened(0.4), 0)
	elif Looks.has(look, "railway_cap"):
		# A conductor's cap: a flat top wider than the band, a black visor and a gold badge.
		_box(canvas, Rect2(-10, -21, 20, 4.5), accent.darkened(0.45), 1)
		_box(canvas, Rect2(-12, -26, 24, 5.5), accent, 2)
		_box(canvas, Rect2(-10, -21.3, 20, 1.1), Color("dcae45"), 0)
		_box(canvas, Rect2(-8, -17.2, 16, 2.6), Color("2a2624"), 1)
		canvas.draw_circle(Vector2(0, -23.4), 1.6, Color("dcae45"))
	elif Looks.has(look, "cap"):
		var dome := PackedVector2Array()
		for i in 11: dome.append(Vector2(0, -17) + Vector2.from_angle(PI + i * PI / 10.0) * 10.5)
		canvas.draw_colored_polygon(dome, accent)
		_box(canvas, Rect2(-11, -18, 22, 3), accent.darkened(0.1), 1)
		_box(canvas, Rect2(6, -17.5, 10, 2.4), accent.darkened(0.3), 1)


## The hair arc ends that peek out from under a seasonal cap dome (the arc
## reaches radius 12.5, the dome only 11.5-11.8): two short side segments with
## few points instead of the whole arc. Covered parts (parting, crown arc) stay out.
static func _hair_cap_side_arcs(canvas, hair: Color, extent: float, points: int) -> void:
	canvas.draw_arc(Vector2(0, -10), 10, PI, PI + extent, points, hair, 5, true)
	canvas.draw_arc(Vector2(0, -10), 10, TAU - extent, TAU, points, hair, 5, true)


## The seasonal torso layer of the pilot (Character Art V): a sweater, jacket or
## coat box in the clothes colour over the base clothes, a darker open-front vest,
## mittens at the sides and tall boots over a dress's legs. No-op without an outfit,
## so the legacy dresses draw pixel-identical portraits.
static func _seasonal_2d_torso(canvas, tint: Color, outfit: Dictionary, clothes: int) -> void:
	if outfit.is_empty():
		return
	var cream := Color("f4e8cc")
	var layer := String(outfit.get("layer", "none"))
	var mittens := bool(outfit.get("mittens", false))
	if layer == "vest":
		var vest: Color = outfit.get("vest_color", tint.darkened(0.15))
		_box(canvas, Rect2(-12, -1, 5, 21), vest, 3)
		_box(canvas, Rect2(7, -1, 5, 21), vest, 3)
		_box(canvas, Rect2(-12, 16, 24, 4), vest.darkened(0.18), 2)
	elif layer in COVERING_LAYERS:
		var bottom := 24.0 if layer == "coat" else 21.0
		_box(canvas, Rect2(-12.5, -1, 25, bottom + 1.0), tint, 9)
		if layer == "coat" and bool(outfit.get("trim", false)):
			_box(canvas, Rect2(-12.5, bottom - 4.0, 25, 4), cream, 3)
		else:
			_box(canvas, Rect2(-12.5, bottom - 4.0, 25, 4), tint.darkened(0.16), 3)
		_box(canvas, Rect2(-12.5, 12, 25, 2.2), Color("5b3f2c"), 0)
		if clothes == 5:
			for by in [3.0, 6.5, 10.0]: canvas.draw_circle(Vector2(0, by), 1.1, Color("dcae45"))
		var collar := cream if bool(outfit.get("trim", false)) else tint.darkened(0.16)
		_box(canvas, Rect2(-7, -2.5, 14, 3.5), collar, 2)
	if mittens:
		var mitten: Color = outfit.get("mitten_color", Color("8a6a9e"))
		for side in [-1, 1]:
			canvas.draw_circle(Vector2(13.5 * side, 12), 3, mitten)
	if clothes == 3 and outfit.has("tights"):
		var tights: Color = outfit.tights
		for x in [-4, 4]:
			_box(canvas, Rect2(x - 2, 13, 4, 8), tights, 2)
	if String(outfit.get("boots", "low")) == "tall" and clothes == 3:
		for x in [-4, 4]:
			_box(canvas, Rect2(x - 2, 16, 4, 5), Color("6b4a33"), 2)


## The seasonal scarf band and front tail (replaces a look's own scarf accessory).
static func _seasonal_2d_scarf(canvas, outfit: Dictionary) -> void:
	if not bool(outfit.get("scarf", false)):
		return
	var colour: Color = outfit.get("scarf_color", Color("8e3b47"))
	_box(canvas, Rect2(-8, -2, 16, 4), colour, 2)
	_box(canvas, Rect2(4, 0, 4, 8), colour, 1)


## A knitted winter cap: a dome in the outfit colour with a darker brim band and
## an optional pom-pom circle.
static func _knit_2d(canvas, outfit: Dictionary) -> void:
	var knit: Color = outfit.get("knit_color", Color("9a7a5a"))
	# The brim band sits high on the forehead, clear of the eyes and glasses.
	if String(outfit.get("knit_style", "pom")) == "beanie":
		var dome_b := PackedVector2Array()
		for i in 13:
			var angle_b := PI + i * PI / 12.0
			dome_b.append(Vector2(0, -10) + Vector2(cos(angle_b) * 11.5, sin(angle_b) * 11.5))
		canvas.draw_colored_polygon(dome_b, knit)
		_box(canvas, Rect2(-12, -15.5, 24, 3.6), knit.darkened(0.22), 2)
		return
	var brim: Color = outfit.get("brim_color", knit.lightened(0.32))
	var dome := PackedVector2Array()
	for i in 13:
		var angle := PI + i * PI / 12.0
		dome.append(Vector2(0, -10.5) + Vector2(cos(angle) * 11.5, sin(angle) * 13.5))
	canvas.draw_colored_polygon(dome, knit)
	_box(canvas, Rect2(-12, -16, 24, 3.4), brim, 2)
	if bool(outfit.get("pom", false)):
		canvas.draw_circle(Vector2(0, -24), 3.4, brim)


## A red cap over the head (its dome covers the hair and stops above the eyes), with a
## white brim and a white pom-pom on top.
static func _santa_cap(canvas) -> void:
	var dome := PackedVector2Array()
	for i in 13: dome.append(Vector2(0, -10) + Vector2.from_angle(PI + i * PI / 12.0) * 11.8)
	canvas.draw_colored_polygon(dome, Color("c8322b"))
	_box(canvas, Rect2(-12.6, -14, 25.2, 3.4), Color("f7f3ee"), 2)
	canvas.draw_circle(Vector2(0, -22.5), 3.4, Color("ffffff"))


static func _eyes(canvas, y: float, spacing: float) -> void:
	for side in [-1, 1]: canvas.draw_circle(Vector2(spacing * side, y), 1.4, Color("4d423b"))


static var _box_styles := {}
static var _box_style_count := 0
## Saved worlds may carry any clothes colour, so the shared styles are bounded;
## past the limit the cache starts again (a rebuilt style draws the same pixels).
const BOX_STYLE_LIMIT := 256


static func _box(canvas, rect: Rect2, color: Color, radius: int) -> void:
	# StyleBoxFlat construction used to allocate 7-11 times per walking figure per
	# frame. Zero-radius rectangles draw directly: an anti-aliased StyleBoxFlat
	# without corners or border gives the same pixels as draw_rect (checked by a 2D
	# render, scaled and rotated, 0 differing pixels). Rounded boxes share one style
	# per radius and colour; reusing a StyleBox draws exactly the same pixels.
	if radius <= 0:
		canvas.draw_rect(rect, color)
		return
	var by_colour: Dictionary = _box_styles.get(radius, {})
	if by_colour.is_empty(): _box_styles[radius] = by_colour
	var style: StyleBoxFlat = by_colour.get(color)
	if style == null:
		if _box_style_count >= BOX_STYLE_LIMIT:
			_box_styles.clear()
			_box_style_count = 0
			by_colour = {}
			_box_styles[radius] = by_colour
		_box_style_count += 1
		style = StyleBoxFlat.new()
		style.bg_color = color
		style.set_corner_radius_all(radius)
		style.anti_aliasing = true
		by_colour[color] = style
	canvas.draw_style_box(style, rect)


static func _ellipse(canvas, center: Vector2, radius: Vector2, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 24: points.append(center + Vector2.from_angle(i * TAU / 24) * radius)
	canvas.draw_colored_polygon(points, color)
