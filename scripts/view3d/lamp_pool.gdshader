shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float strength = 0.16;
void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float falloff = pow(max(0.0, 1.0 - r), 2.0);
	ALBEDO = vec3(1.0, 0.68, 0.25) * strength;
	ALPHA = falloff;
}
