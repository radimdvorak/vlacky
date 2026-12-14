shader_type spatial;
// Constellation stick figures (Etapa IV-A): one batched ribbon mesh in
// J2000 object directions (built by constellation_layer.gd), rotated by
// the same sidereal Basis as the stars. COLOR.rgb is the line tint,
// COLOR.a the per-segment weight (fade * thin/selected factor baked by
// the builder). Additive and faint by design: the lines connect the
// stars, they never compete with them. Horizon extinction matches the
// starfield shader's smoothstep(0.0, 0.14, dir.y) curve.
// Works in gl_compatibility (OpenGL ES 3.0).
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;

uniform float visibility : hint_range(0.0, 1.0) = 1.0;
uniform float cloud_attenuation : hint_range(0.0, 1.0) = 1.0;

varying vec3 v_color;
varying float v_weight;
varying float v_extinction;

void vertex() {
	vec3 dir_world = normalize((MODEL_MATRIX * vec4(VERTEX, 0.0)).xyz);
	v_extinction = smoothstep(0.0, 0.14, dir_world.y);
	v_color = COLOR.rgb;
	v_weight = COLOR.a;
}

void fragment() {
	ALBEDO = v_color;
	ALPHA = clamp(v_weight * visibility * cloud_attenuation * v_extinction, 0.0, 1.0);
}
