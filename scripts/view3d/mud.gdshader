shader_type spatial;
// Mud over a road vehicle: laid on its own mesh as `material_overlay`, so it needs no
// other geometry and a clean vehicle has none. Blended, unshaded and without a depth
// pass on purpose: the PowerVR driver of some phones crashes compiling a lit custom
// shader. The day light is baked into `tone`; `shade` keeps a hint of form.
render_mode unshaded, blend_mix, depth_draw_never, cull_back;

uniform sampler2D blots : repeat_enable, filter_linear_mipmap;  // R soft blots, G fine specks.
uniform float mud = 0.5;
uniform vec3 tone : source_color = vec3(0.49, 0.35, 0.22);
// From the mesh to metres on the vehicle, and how high the mud reaches.
uniform float size = 1.0;
uniform float lift = 0.0;
uniform float tall = 0.5;

varying vec3 at;
varying vec3 side;
varying float bare;
varying float shade;

float is_near(vec3 a, vec3 b) { return step(distance(a, b), 0.025); }

void vertex() {
	// A whisper of hemisphere light, so the top of the mud stays lighter than its sides.
	shade = 0.76 + 0.24 * clamp(NORMAL.y, 0.0, 1.0);
	at = VERTEX * size + vec3(0.0, lift, 0.0);
	side = abs(NORMAL);
	side /= side.x + side.y + side.z;
	// Windows, lamps and snow stay clean: their painted colours of the two kinds of model.
	bare = max(max(is_near(COLOR.rgb, vec3(0.533, 0.714, 0.769)), is_near(COLOR.rgb, vec3(0.475, 0.620, 0.667))),
		max(max(is_near(COLOR.rgb, vec3(1.0, 0.943, 0.747)), is_near(COLOR.rgb, vec3(0.961, 0.988, 1.0))),
		max(is_near(COLOR.rgb, vec3(0.812, 0.380, 0.325)), is_near(COLOR.rgb, vec3(0.725, 0.306, 0.251)))));
}

void fragment() {
	vec2 grain = texture(blots, at.zy * 1.7).rg * side.x + texture(blots, at.xz * 1.7).rg * side.y + texture(blots, at.xy * 1.7).rg * side.z;
	float low = 1.0 - clamp(at.y / tall, 0.0, 1.0);
	float cover = mud * (0.10 + 0.84 * low) + (grain.r - 0.5) * 0.9 - 0.32;
	float body = smoothstep(0.08, 0.16, cover);
	float specks = smoothstep(0.86, 0.92, grain.g + mud * (0.06 + 0.12 * low));
	ALPHA = max(body, specks) * 0.95 * (1.0 - bare);
	ALBEDO = tone * mix(1.12, 0.86, smoothstep(0.1, 0.55, cover)) * shade;
}
