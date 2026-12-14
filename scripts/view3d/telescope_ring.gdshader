shader_type spatial;
// Saturn rings for the telescope (Etapa IV-E2): UV.x of the annulus
// mesh is the radial fraction (0 at the C-ring inner edge,
// 136775 km outer edge at 1.0); the strip texture is sampled
// radially. The two half annuli are layered around the planet disc
// by render priority (far half before, near half after the disc).
// Sampled at LOD 0: the strip is 64 texels tall and constant in V,
// so mipmaps only blurred the radial structure (Cassini division).
render_mode unshaded, cull_disabled, depth_draw_opaque, blend_mix;

uniform sampler2D ring_texture : source_color, repeat_disable, filter_linear;
uniform float brightness = 1.0;
uniform float alpha_scale = 1.0;

void fragment() {
	vec4 tex = textureLod(ring_texture, vec2(UV.x, 0.5), 0.0);
	ALBEDO = tex.rgb * brightness;
	ALPHA = tex.a * alpha_scale;
}
