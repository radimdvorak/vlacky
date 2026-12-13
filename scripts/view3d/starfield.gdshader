shader_type spatial;
// Starfield for the astronomical sky: one ArrayMesh of camera-facing quads,
// one per catalog star. VERTEX carries the star's J2000 unit direction in
// object space, UV the quad corners (-1..1), COLOR.rgb the baked B-V colour
// times flux brightness and COLOR.a the magnitude scaled into 0..1 (vertex
// colours are byte-normalized). The controlling node rotates
// the sphere by the sidereal Basis, centres it on the camera and scales it
// just inside camera.far; here every quad is billboarded toward the camera
// with depth testing on and depth writing off, so landscape geometry
// occludes stars exactly at any camera far setting (250 overview, 12 cab).
// Works in gl_compatibility (OpenGL ES 3.0).
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

uniform float visibility : hint_range(0.0, 1.0) = 1.0;
uniform float mag_limit = 6.5;
uniform bool twinkle = true;
uniform float brightness_scale : hint_range(0.1, 3.0) = 1.0;
uniform float size_scale : hint_range(0.2, 3.0) = 1.0;
uniform float saturation : hint_range(0.0, 1.5) = 0.52;
uniform float cloud_attenuation : hint_range(0.0, 1.0) = 1.0;

varying vec3 star_color;
varying float star_alpha;
varying vec2 corner;

void vertex() {
	vec3 dir_world = normalize((MODEL_MATRIX * vec4(VERTEX, 0.0)).xyz);
	// Natural extinction at the horizon: stars fade out in the lowest
	// ~8 degrees and are gone at and below the horizon line.
	float extinction = smoothstep(0.0, 0.14, dir_world.y);
	// Vertex colours are byte-normalized in Godot meshes, so the builder
	// stores (vmag + 2) / 9 in COLOR.a; decode it back here.
	float vmag = COLOR.a * 9.0 - 2.0;
	float mag_fade = 1.0 - smoothstep(mag_limit - 0.25, mag_limit + 0.45, vmag);
	float tw = 1.0;
	if (twinkle) {
		// Gentle shimmer on the brightest stars only; phase from a hash
		// of the star direction so neighbours do not blink in unison.
		float phase = fract(sin(dot(VERTEX, vec3(12.9898, 78.233, 37.719))) * 43758.5453) * 6.2831;
		float amp = (1.0 - smoothstep(-0.5, 1.5, vmag)) * 0.20;
		tw = 1.0 + amp * sin(TIME * (1.6 + phase * 0.35) + phase * 39.0);
	}
	vec4 mv = VIEW_MATRIX * MODEL_MATRIX * vec4(VERTEX, 1.0);
	float dist = length(mv.xyz);
	float size_rad = 0.0032 * pow(10.0, -0.2 * (vmag - 2.0)) * size_scale;
	float size_world = size_rad * dist;
	vec3 mv_pos = mv.xyz + (vec3(1.0, 0.0, 0.0) * UV.x + vec3(0.0, 1.0, 0.0) * UV.y) * size_world;
	POSITION = PROJECTION_MATRIX * vec4(mv_pos, 1.0);
	// No depth rewrite: the mesh sphere is scaled to the camera far plane
	// by the controlling node (see astronomical_sky.gd), keeping natural
	// perspective depth in gl_compatibility (reversed-Z).
	float lum = dot(COLOR.rgb, vec3(0.2126, 0.7152, 0.0722));
	vec3 tinted = mix(vec3(lum), COLOR.rgb, clamp(saturation / 0.52, 0.0, 2.5));
	star_color = tinted * brightness_scale;
	star_alpha = visibility * cloud_attenuation * extinction * mag_fade * tw;
	corner = UV;
}

void fragment() {
	float d = length(corner);
	float core = 1.0 - smoothstep(0.0, 1.0, d);
	float intensity = pow(core, 1.6) * 0.75 + (1.0 - smoothstep(0.0, 0.35, d)) * 0.45;
	ALBEDO = star_color.rgb;
	ALPHA = clamp(star_alpha * intensity, 0.0, 1.0);
}
