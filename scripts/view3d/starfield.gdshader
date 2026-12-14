shader_type spatial;
// Starfield for the astronomical sky: one ArrayMesh of camera-facing quads,
// one per catalog star. VERTEX carries the star's J2000 unit direction in
// object space, UV the quad corners (-1..1), COLOR.rgb the baked B-V colour
// times flux brightness and COLOR.a the magnitude scaled into 0..1 (vertex
// colours are byte-normalized). The controlling node rotates
// the sphere by the sidereal Basis, centres it on the camera and scales it
// just inside camera.far; here every quad is billboarded toward the camera
// with depth testing on and depth writing off, so landscape geometry
// occludes stars exactly at any camera far setting (cab far = 250,
// overview far = max(250, distance * 3); the sphere scales just inside).
// Works in gl_compatibility (OpenGL ES 3.0).
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;

uniform float visibility : hint_range(0.0, 1.0) = 1.0;
uniform float mag_limit = 6.5;
uniform bool twinkle = true;
uniform float brightness_scale : hint_range(0.1, 3.0) = 1.0;
uniform float size_scale : hint_range(0.2, 3.0) = 1.0;
uniform float saturation : hint_range(0.0, 1.5) = 0.52;
uniform float cloud_attenuation : hint_range(0.0, 1.0) = 1.0;
// Telescope stage (IV-E2): 1.0 = constant pixel size at any FOV.
// The angular curve converts at the reference view (1200 px height,
// 60 deg vertical FOV): half-extent px = size_rad * 2078.461, and
// world units follow through the projection focal each frame, so
// zooming never grows the stars.
uniform float pixel_mode : hint_range(0.0, 1.0) = 0.0;
uniform float viewport_height_px = 1200.0;
// Focal length 1/tan(vfov/2) of the rendering camera, written by
// the sky every frame in pixel mode. (PROJECTION_MATRIX[1][1]
// proved unreliable for this in the SubViewport telescope view,
// so the focal travels as a plain uniform instead.)
uniform float pixel_focal = 0.0;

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
	// Perceptual size curve (shared with the standard-material fallback):
	// first-magnitude stars glow at 0.0078-0.0095 rad, constellation stars
	// (mag 1.5-3.2) stay readable at 0.0044-0.0065 rad and the faintest
	// catalog stars keep a 0.0028 rad floor so they never vanish into
	// sub-pixel noise at tablet render scales.
	float size_rad = clamp(0.0078 * pow(10.0, -0.135 * (vmag - 1.0)), 0.0028, 0.0095) * size_scale;
	float size_world = size_rad * dist;
	if (pixel_mode > 0.5) {
		float focal = pixel_focal > 0.5 ? pixel_focal : PROJECTION_MATRIX[1][1];
		size_world = size_rad * 2078.461 * dist
			/ max(1.0, focal * viewport_height_px);
	}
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
	// Additive glow (blend_add, like the standard-material fallback): the
	// soft halo carries the star colour, star_alpha carries visibility,
	// extinction and the magnitude fade — no dark rim against the sky.
	float d = length(corner);
	float core = 1.0 - smoothstep(0.0, 1.0, d);
	float glow = pow(core, 1.8) * 0.8 + (1.0 - smoothstep(0.0, 0.32, d)) * 0.5;
	ALBEDO = star_color.rgb * glow;
	ALPHA = clamp(star_alpha, 0.0, 1.0);
}
