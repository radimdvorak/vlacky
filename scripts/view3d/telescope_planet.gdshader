shader_type spatial;
// Telescope planet disc (Etapa IV-E2): an equirectangular planet
// texture seen as an orthographic glimpse of a sphere. The quad
// carries disc coordinates in UV (-1..1 after the transform in
// vertex()); the fragment rebuilds the sphere point from the
// quad's world axes, so texture longitude/latitude and the phase
// terminator follow the real pole and Sun directions, whatever
// the camera roll. The standard (shader-free) fallback draws
// textured spheres instead and skips the soft terminator.
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

uniform sampler2D albedo_texture : source_color, repeat_enable, filter_linear_mipmap;
uniform vec3 u_right = vec3(1.0, 0.0, 0.0);
uniform vec3 u_up = vec3(0.0, 1.0, 0.0);
uniform vec3 u_toward = vec3(0.0, 0.0, 1.0);
uniform vec3 u_pole = vec3(0.0, 1.0, 0.0);
uniform vec3 u_sun = vec3(0.0, 0.0, 1.0);
uniform float brightness = 1.0;
uniform float alpha_scale = 1.0;

varying vec2 disc_xy;

void vertex() {
	// The quad's top edge (local +Y, u_up) carries UV.y = 0, so the
	// disc y axis is flipped (same convention as moon_disc.gdshader);
	// without the flip every planet showed upside down with a
	// vertically mirrored phase.
	disc_xy = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
}

void fragment() {
	float r2 = dot(disc_xy, disc_xy);
	if (r2 > 1.0) {
		discard;
	}
	vec3 p = normalize(u_right * disc_xy.x + u_up * disc_xy.y
		+ u_toward * sqrt(max(0.0, 1.0 - r2)));
	// Planet east (+longitude) and the sub-observer meridian, both in
	// the equatorial plane. Pole-on (pole parallel to the line of
	// sight) the cross product vanishes: fall back to the disc's right
	// axis BEFORE normalizing (normalize(0) is NaN on most GPUs).
	vec3 east_raw = cross(u_pole, u_toward);
	vec3 east = length(east_raw) < 0.001 ? normalize(u_right - u_pole * dot(u_right, u_pole)) : normalize(east_raw);
	vec3 meridian = cross(east, u_pole);
	float lon = atan(dot(p, east), dot(p, meridian));
	float lat = asin(clamp(dot(p, u_pole), -1.0, 1.0));
	vec2 uv = vec2(lon / 6.2831853 + 0.5, 0.5 - lat / 3.1415927);
	vec4 tex = texture(albedo_texture, uv);
	float lit = smoothstep(-0.18, 0.22, dot(p, u_sun));
	float shade = mix(0.06, 1.0, lit);
	ALBEDO = tex.rgb * shade * brightness;
	ALPHA = tex.a * alpha_scale;
}
