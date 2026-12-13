shader_type spatial;
// Moon disc (II-B): one tangent quad shaded as a sphere. The quad frame is
// built by astronomical_sky.gd each frame: local +X screen right, +Y up
// (projected zenith), +Z toward the observer. `sun_dir_local` is the true
// direction to the Sun in that frame, so phase shape and crescent
// orientation come from the geometry (verified against SunMoon k and the
// bright-limb angle chi-q), never from a baked phase picture. The surface
// is the NASA SVS CGI Moon Kit equirectangular colour map (public domain,
// see scripts/astronomy/THIRD_PARTY.md), sampled by the surface normal in
// a celestial-north-aligned frame: `north_roll` is the parallactic angle
// q, so the maria stay fixed to the sky while the disc tilts with it.
// Depth is written (opaque inside the disc) and the quad sits just inside
// the star sphere, so terrain occludes the Moon and no star shines through
// even the earthshine-dark limb. Works in gl_compatibility.
render_mode unshaded, cull_disabled, depth_draw_opaque, blend_mix;

uniform sampler2D surface_texture : source_color, repeat_disable, filter_linear_mipmap;
uniform vec3 sun_dir_local = vec3(0.0, 0.0, 1.0);
uniform float north_roll = 0.0;
uniform float alpha_factor = 1.0;
uniform float day_mix = 0.0;
uniform float horizon_warm = 0.0;
uniform float contrast = 1.0;
uniform float earthshine = 0.055;

varying vec2 quad;

void vertex() {
	quad = vec2(UV.x * 2.0 - 1.0, (1.0 - UV.y) * 2.0 - 1.0);
}

void fragment() {
	vec2 p = quad;
	float r2 = dot(p, p);
	if (r2 > 1.0) {
		discard;
	}
	vec3 n = vec3(p, sqrt(1.0 - r2));
	float nd = dot(n, sun_dir_local);
	float lit = smoothstep(-0.055, 0.055, nd);
	// Celestial tangent components (east_c, north_c) of the surface point:
	// north_c points along celestial north in screen space. The texture's
	// selenographic east runs opposite to celestial east in the observer's
	// view, hence the sign flip on the longitude component.
	// NOTE (review P3): the crescent geometry is exact, but the surface
	// map axis is stylized — it follows celestial north (q), not the true
	// selenographic position angle of the Moon's axis. No position-angle
	// correction is applied; at game disc sizes the maria orientation is
	// decorative. Documented in work/astronomical-sky.md §9.
	float cq = cos(north_roll);
	float sq = sin(north_roll);
	vec2 cel = vec2(n.y * sq - n.x * cq, n.x * sq + n.y * cq);
	vec3 nc = vec3(-cel.x, cel.y, n.z);
	float lon = atan(nc.x, nc.z);
	float lat = asin(clamp(nc.y, -1.0, 1.0));
	vec2 tuv = vec2(0.5 + lon / 6.2831853, 0.5 - lat / 3.14159265);
	vec3 surf = texture(surface_texture, tuv).rgb;
	float lum = dot(surf, vec3(0.2126, 0.7152, 0.0722));
	surf = mix(vec3(lum), surf, 0.72);
	surf = clamp((surf - 0.42) * contrast + 0.42, 0.0, 1.4);
	float diffuse = pow(clamp(nd, 0.0, 1.0), 0.55) * 1.3;
	// The LROC albedo is dark in linear space; the gain keeps a full disc
	// bright silver against the star field without clipping the maria.
	vec3 col = surf * diffuse * vec3(1.02, 1.0, 0.96) * 1.9;
	// Gentle earthshine on the dark limb: the surface ghosts through in
	// blue-grey, just lighter than the night sky, and the disc is opaque.
	col += (surf * vec3(0.32, 0.40, 0.55) + vec3(0.020, 0.025, 0.040)) * (1.0 - lit) * earthshine * 10.0;
	// Gentle limb shading so the disc reads as a ball, not a sticker.
	col *= 0.82 + 0.18 * n.z;
	col = mix(col, col * vec3(1.18, 0.82, 0.58), horizon_warm * 0.65);
	vec3 day_col = vec3(0.58, 0.64, 0.72) * (0.35 + 0.65 * lum) + surf * 0.25;
	col = mix(col, day_col, day_mix * 0.75);
	ALBEDO = col;
	ALPHA = alpha_factor;
}
