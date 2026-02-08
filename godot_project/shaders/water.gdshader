shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_disabled;

// === UNIFORMS ===
uniform vec4 water_color : source_color = vec4(0.15, 0.55, 0.75, 0.85);
uniform vec4 foam_color : source_color = vec4(0.9, 0.95, 1.0, 1.0);
uniform float foam_range : hint_range(0.0, 2.0) = 0.4;

uniform float wave_speed : hint_range(0.0, 2.0) = 0.3;
uniform float wave_height : hint_range(0.0, 0.5) = 0.1;
uniform float wave_freq : hint_range(0.0, 3.0) = 1.0;

uniform sampler2D depth_texture : hint_depth_texture;

// === FUNCTIONS ===
float wave(vec2 pos, float time) {
	float w1 = sin(pos.x * wave_freq + time * wave_speed * 3.0) * 0.5;
	float w2 = sin(pos.y * wave_freq * 0.8 + time * wave_speed * 4.0) * 0.5;
	float w3 = sin((pos.x + pos.y) * wave_freq * 0.5 + time * wave_speed * 2.5) * 0.3;
	return (w1 + w2 + w3) * wave_height;
}

// === VERTEX ===
void vertex() {
	float h = wave(VERTEX.xz * 0.05, TIME);
	VERTEX.y += h;
}

// === FRAGMENT ===
void fragment() {
	// Depth-based foam
	float depth = texture(depth_texture, SCREEN_UV).r;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
	vec4 view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view.xyz /= view.w;
	float linear_depth = -view.z;
	float diff = linear_depth - (-VERTEX.z);
	
	float foam_mask = step(diff, foam_range);
	
	// Blend water and foam
	vec3 final_color = mix(water_color.rgb, foam_color.rgb, foam_mask);
	float final_alpha = mix(water_color.a, foam_color.a, foam_mask);
	
	ALBEDO = final_color;
	ALPHA = final_alpha;
	ROUGHNESS = 0.1;
	SPECULAR = 0.6;
}
