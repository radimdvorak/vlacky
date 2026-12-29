shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, cull_disabled, fog_disabled;
uniform sampler2D mask : filter_linear_mipmap, repeat_disable;
uniform float pixels = 128.0;
uniform bool raw_uv = false;
uniform float strength = 0.3;
uniform float fog_density = 0.0;
uniform vec2 depth_fade = vec2(0.0);
varying vec3 view_position;
void vertex() {
	view_position = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float view_depth = -view_position.z;
	if (view_depth < depth_fade.x) {
		discard;
	}
	// Distance fog is exponential: interpolating it per vertex biases large tiles under
	// a low camera towards the tile corners. One exp per fragment is cheap and exact.
	float fog_transmission = exp(-fog_density * length(view_position));
	vec2 sample_uv = raw_uv ? UV : (UV * pixels + 1.0) / (pixels + 2.0);
	float coverage = texture(mask, sample_uv).r * fog_transmission;
	if (depth_fade.y > 0.0) {
		coverage *= smoothstep(depth_fade.x, depth_fade.y, view_depth);
	}
	ALBEDO = vec3(1.0) - coverage * strength * vec3(1.0, 0.96, 0.87);
	ALPHA = 1.0;
}
