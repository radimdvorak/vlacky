shader_type spatial;
// Moon glitter on water (II-E): an additive-feeling silver sheen computed
// analytically per fragment on a copy of each glossy water surface (see
// world_view._surface_water). The view reflection about a normal perturbed
// by two travelling sine waves is tested against the true Moon direction
// (uniform, world space): a tight sparkle path plus a broader sheen.
// `ice_factor` (winter) collapses the sparkle to a matte wide glow.
// Strength is driven from astronomical_sky.gd and is exactly zero (the
// overlay nodes hide) by day, below the horizon and in thick weather, so
// the off state costs no draw calls. No SSR, no reflection probes.
// Works in gl_compatibility.
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

uniform vec3 moon_dir = vec3(0.0, 1.0, 0.0);
uniform float strength = 0.0;
uniform float ice_factor = 0.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n = vec3(
		sin(world_pos.x * 26.0 + TIME * 0.9) * 0.045 + sin(world_pos.z * 41.0 - TIME * 1.3) * 0.032 + sin((world_pos.x + world_pos.z) * 7.0 + TIME * 0.5) * 0.030,
		1.0,
		cos(world_pos.x * 34.0 - TIME * 0.8) * 0.040 + sin(world_pos.z * 23.0 + TIME * 1.1) * 0.032 + cos((world_pos.x - world_pos.z) * 9.0 - TIME * 0.6) * 0.028);
	n = normalize(n);
	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - world_pos);
	vec3 reflected = reflect(-view_dir, n);
	float align = max(dot(reflected, moon_dir), 0.0);
	float shininess = mix(240.0, 5.0, ice_factor);
	float spec = pow(align, shininess);
	spec += pow(align, 64.0) * 0.16 * (1.0 - ice_factor);
	spec += pow(align, 3.0) * 0.10 * ice_factor;
	float a = clamp(spec * strength * 1.7, 0.0, 0.85);
	ALBEDO = mix(vec3(0.82, 0.88, 1.0), vec3(0.75, 0.82, 0.95), ice_factor);
	ALPHA = a;
}
