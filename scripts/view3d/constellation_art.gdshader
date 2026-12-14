shader_type spatial;
// Constellation artwork (Etapa IV-B): one subdivided spherical patch per
// shown constellation, textured with its Johan Meuris illustration
// (grayscale on black, Free Art License 1.3) placed by the catalog's
// three-anchor affine map (see constellation_catalog.gd). The artwork is
// pure luminance on black, so additive blending makes the black field
// transparent and the stars shine through everywhere. Horizon extinction
// matches the starfield shader; `fade` carries the smooth appearance on
// selection, `intensity`/`tint` the A/B/C style variants.
// Works in gl_compatibility (OpenGL ES 3.0).
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;

uniform sampler2D art_texture : source_color, filter_linear_mipmap;
uniform float visibility : hint_range(0.0, 1.0) = 1.0;
uniform float cloud_attenuation : hint_range(0.0, 1.0) = 1.0;
uniform float fade : hint_range(0.0, 1.0) = 1.0;
uniform float intensity = 0.62;
uniform vec3 tint = vec3(1.0, 0.98, 0.94);

varying vec3 v_dir_world;

void vertex() {
	v_dir_world = normalize((MODEL_MATRIX * vec4(VERTEX, 0.0)).xyz);
}

void fragment() {
	float extinction = smoothstep(0.0, 0.14, v_dir_world.y);
	vec3 art = texture(art_texture, UV).rgb;
	ALBEDO = art * tint * intensity;
	ALPHA = clamp(fade * visibility * cloud_attenuation * extinction, 0.0, 1.0);
}
