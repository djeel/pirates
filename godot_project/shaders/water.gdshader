shader_type spatial;
render_mode specular_schlick_ggx;

uniform vec3 deep_color : source_color = vec3(0.008, 0.10, 0.16);
uniform vec3 shallow_color : source_color = vec3(0.02, 0.30, 0.38);
uniform vec3 foam_color : source_color = vec3(0.92, 0.97, 0.96);
uniform float wave_height = 0.55;
uniform float wave_speed = 1.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x),
		mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * wave_speed;
	float h = sin(wp.x * 0.055 + t * 1.3) * 0.45
		+ sin(wp.z * 0.07 - t * 1.05) * 0.35
		+ sin((wp.x + wp.z) * 0.028 + t * 0.6) * 0.55;
	VERTEX.y += h * wave_height;
	COLOR.r = h;
}

void fragment() {
	vec2 uv = UV * 220.0;
	float t = TIME * wave_speed;
	float n1 = noise(uv + vec2(t * 0.55, t * 0.3));
	float n2 = noise(uv * 2.7 - vec2(t * 0.8, t * 0.45));
	float detail = n1 * 0.65 + n2 * 0.35;
	float crest = smoothstep(0.95, 1.25, COLOR.r + detail * 0.35);
	vec3 col = mix(deep_color, shallow_color, detail * 0.75 + COLOR.r * 0.22);
	col = mix(col, foam_color, crest * 0.55);
	ALBEDO = col;
	ROUGHNESS = 0.28;
	SPECULAR = 0.55;
	METALLIC = 0.0;
	NORMAL_MAP = vec3(n1 - 0.5, n2 - 0.5, 1.0);
	NORMAL_MAP_DEPTH = 0.55;
	ALPHA = 0.96;
}
