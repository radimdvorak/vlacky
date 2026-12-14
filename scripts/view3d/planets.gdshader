shader_type spatial;
// Planet points of the astronomical sky (Etapa III-C): one merged
// ArrayMesh of camera-facing billboard quads, at most five (the naked-eye
// planets; Uranus and Neptune stay off by default in PlanetLayer).
// VERTEX carries the planet's equatorial unit vector of date in object
// space, UV the quad corners (-1..1), COLOR.rgb the gentle natural tint
// from Planets.PLANET_COLORS premultiplied by the baked perceptual
// brightness curve (PlanetLayer.planet_brightness, scaled by 0.45 so the
// byte-normalized vertex colour stays inside 0..1) and COLOR.a the visual
// magnitude encoded as (vmag + 5) / 8. The controlling node rotates the
// points by SkyMath.celestial_to_world_basis() between ephemeris samples
// and scales the sphere to radius * 0.992, just inside the Sun/Moon discs,
// so terrain, buildings and the cab occlude planets by natural depth and
// the discs (render priority 2) always paint over them; the stars
// (priority 0) and the Milky Way (-1) stay behind.
//
// Planets do NOT shimmer like stars: there is deliberately no time-based
// term here. Each quad is a sharp bright core over a soft halo, sized and
// brightened by the true visual magnitude, so Venus outshines Jupiter,
// which outshines Sirius, which outshines the fainter planets. Per-object
// visibility mirrors SkyVisibility.object_visibility exactly (magnitude
// factor, horizon extinction over 0..10 degrees, solar glare, lunar
// proximity) plus the smooth planet magnitude-limit fade, all from the
// uniforms the layer writes (cached: steady frames write nothing).
// Works in gl_compatibility (OpenGL ES 3.0).
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;

uniform float visibility : hint_range(0.0, 1.0) = 1.0;
uniform float mag_limit = 9.9;
uniform float brightness_scale : hint_range(0.1, 20.0) = 7.8;
uniform float size_scale : hint_range(0.2, 3.0) = 1.0;
uniform vec3 sun_dir_world = vec3(0.0, -1.0, 0.0);
uniform vec3 moon_dir_world = vec3(0.0, 1.0, 0.0);
uniform float moon_alt_deg = -90.0;
uniform float moon_k : hint_range(0.0, 1.0) = 0.0;

varying vec3 planet_color;
varying float planet_alpha;
varying vec2 corner;

void vertex() {
	vec3 dir_world = normalize((MODEL_MATRIX * vec4(VERTEX, 0.0)).xyz);
	// Vertex colours are byte-normalized in Godot meshes, so the builder
	// stores (vmag + 5) / 8 in COLOR.a; decode it back here.
	float vmag = COLOR.a * 8.0 - 5.0;
	// Per-object visibility, mirroring SkyVisibility.object_visibility
	// (PlanetLayer.object_alpha) term for term.
	float alt_deg = degrees(asin(clamp(dir_world.y, -1.0, 1.0)));
	float horizon_f = pow(smoothstep(0.0, 10.0, alt_deg), 0.65);
	float sun_sep_deg = degrees(acos(clamp(dot(dir_world, normalize(sun_dir_world)), -1.0, 1.0)));
	float glare_f = 0.02 + 0.98 * smoothstep(0.6, 5.0, sun_sep_deg);
	float moon_f = 1.0;
	if (moon_alt_deg > 0.0 && moon_k > 0.0) {
		float moon_sep_deg = degrees(acos(clamp(dot(dir_world, normalize(moon_dir_world)), -1.0, 1.0)));
		float fade = clamp(moon_alt_deg / 15.0, 0.0, 1.0);
		float prox = smoothstep(0.0, 25.0, moon_sep_deg);
		moon_f = 1.0 - 0.55 * clamp(moon_k, 0.0, 1.0) * fade * (1.0 - prox);
	}
	float mag_t = smoothstep(-5.0, 7.0, vmag);
	float mag_f = 1.0 - 0.95 * mag_t;
	float mag_limit_fade = 1.0 - smoothstep(mag_limit - 0.25, mag_limit + 0.45, vmag);
	vec4 mv = VIEW_MATRIX * MODEL_MATRIX * vec4(VERTEX, 1.0);
	float dist = length(mv.xyz);
	// Perceptual size curve (shared with the shader-free fallback):
	// Venus/Jupiter glow at the 0.014 rad cap, Mars/Saturn/Mercury stay
	// near the bright-star sizes, with a 0.0032 rad floor.
	float size_rad = clamp(0.0078 * pow(10.0, -0.09 * (vmag - 1.0)), 0.0032, 0.014) * size_scale;
	float size_world = size_rad * dist;
	vec3 mv_pos = mv.xyz + (vec3(1.0, 0.0, 0.0) * UV.x + vec3(0.0, 1.0, 0.0) * UV.y) * size_world;
	POSITION = PROJECTION_MATRIX * vec4(mv_pos, 1.0);
	planet_color = COLOR.rgb * brightness_scale;
	planet_alpha = visibility * mag_f * horizon_f * glare_f * moon_f * mag_limit_fade;
	corner = UV;
}

void fragment() {
	// Sharp core over a soft halo: a bright point with a gentle glow,
	// never a large disc (and no rings: Saturn is a golden point).
	float d = length(corner);
	float core = 1.0 - smoothstep(0.0, 0.30, d);
	float halo = pow(clamp(1.0 - d, 0.0, 1.0), 2.2);
	float glow = core * 0.62 + halo * 0.38;
	ALBEDO = planet_color.rgb * glow;
	ALPHA = clamp(planet_alpha, 0.0, 1.0);
}
