shader_type spatial;
// Sun disc (II-B): one tangent quad, SUN_GLOW_EXTENT (1.8) times the
// disc radius across (half-angle). `disc_frac` is the disc radius in
// quad units (1/1.8, written from the const in astronomical_sky.gd);
// the rest is a soft glow
// that widens and warms near the horizon. The controlling node places the
// quad on the true SunMoon direction just inside the star sphere, so
// terrain and buildings occlude it naturally; the disc adds no light to
// the scene (see astronomical_sky.gd). Works in gl_compatibility.
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

uniform float disc_frac = 0.5556;
uniform float strength = 1.0;
uniform float core_strength = 1.0;
uniform float horizon_warm = 0.0;

varying vec2 quad;

void vertex() {
	quad = vec2(UV.x * 2.0 - 1.0, (1.0 - UV.y) * 2.0 - 1.0);
}

void fragment() {
	float d = length(quad);
	float core = 1.0 - smoothstep(disc_frac * 0.93, disc_frac * 1.04, d);
	float glow = pow(clamp(1.0 - d, 0.0, 1.0), 2.4) * (0.16 + horizon_warm * 0.30);
	glow += pow(clamp(1.0 - d * 1.7, 0.0, 1.0), 2.0) * 0.12;
	// Golden yellow (about sRGB 255,205,80 at noon), warming toward
	// the horizon. No channel exceeds 1: a clipped green over the
	// blue sky read lemon-green at partial alpha.
	vec3 core_color = mix(vec3(1.0, 0.80, 0.31), vec3(1.0, 0.60, 0.20), horizon_warm);
	vec3 glow_color = mix(vec3(1.0, 0.78, 0.34), vec3(1.05, 0.55, 0.22), horizon_warm);
	vec3 col = mix(glow_color, core_color, core);
	// The core keeps its own strength (opaque in clear daylight);
	// only the glow takes the softer daylight `strength`.
	float a = clamp(core * core_strength + glow * (1.0 - core) * strength, 0.0, 1.0);
	ALBEDO = col;
	ALPHA = a;
}
