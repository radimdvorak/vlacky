shader_type spatial;
// Milky Way band (Astronomical Sky III-A): one low-poly galactic band mesh
// (|b| <= 55 deg, galactic-frame directions in object space) textured with
// the derived NASA SVS 4851 map (data/astronomy/milky_way.png). The
// controlling node (milky_way_layer.gd) rotates the band by
// SkyMath.galactic_to_world_basis(), which shares the exact precession and
// sidereal rotation of the catalog stars, centres it on the camera and
// scales it just inside camera.far. Additive blending over the sky, drawn
// behind the starfield (render_priority -1, depth writing off), so terrain
// and the opaque Moon occlude it by depth and no star is hidden by it.
// Works in gl_compatibility (OpenGL ES 3.0); no sky radiance invalidation.
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;

uniform sampler2D mw_texture : source_color, repeat_enable, filter_linear_mipmap;
uniform float visibility : hint_range(0.0, 1.0) = 1.0;
uniform float intensity = 1.0;
uniform float contrast = 1.0;
uniform vec3 tint = vec3(1.0, 0.98, 0.94);
uniform vec3 moon_dir_world = vec3(0.0, 1.0, 0.0);
uniform float moon_glare : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_dir_world;
varying float v_moon;

void vertex() {
	vec3 dir_world = normalize((MODEL_MATRIX * vec4(VERTEX, 0.0)).xyz);
	v_dir_world = dir_world;
	// Cheap per-vertex moon glare attenuation: the band dims near a bright
	// Moon (pow^3 falloff, at most 85% down at the Moon direction itself).
	// Mirrored by MilkyWayLayer.moon_attenuation() in the standard fallback.
	float m = clamp(dot(dir_world, normalize(moon_dir_world)), 0.0, 1.0);
	v_moon = 1.0 - moon_glare * pow(m, 3.0) * 0.85;
}

void fragment() {
	// Horizon extinction: strictly 0 at and below the horizon, smoothly
	// faded over the lowest ~9 degrees (dir.y = sin(altitude)).
	float extinction = smoothstep(0.0, 0.16, v_dir_world.y);
	vec3 col = texture(mw_texture, UV).rgb * tint;
	// Luminance contrast that preserves black: contrast > 1 boosts the
	// bright band over a still-zero background (additive-safe).
	float lum = dot(col, vec3(0.2126, 0.7152, 0.0722));
	col *= pow(clamp(lum, 0.0001, 4.0), contrast - 1.0);
	ALBEDO = col * intensity;
	ALPHA = clamp(visibility * extinction * v_moon, 0.0, 1.0);
}
