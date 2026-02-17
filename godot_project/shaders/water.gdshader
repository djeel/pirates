shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_disabled;

// === UNIFORMS ===
uniform vec4 water_color : source_color = vec4(0.15, 0.55, 0.75, 0.85);
uniform vec4 foam_color : source_color = vec4(0.9, 0.95, 1.0, 1.0);
uniform float foam_range : hint_range(0.0, 2.0) = 0.4;

uniform float wave_speed : hint_range(0.0, 2.0) = 0.5;
uniform float wave_height : hint_range(0.0, 1.0) = 0.25;
uniform float wave_freq : hint_range(0.0, 5.0) = 2.0;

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
	// Vertex displacement for local waves
	float h = wave(VERTEX.xz, TIME);
	VERTEX.y += h;
}

// === FRAGMENT ===
void fragment() {
	// 1. Depth Calculation
	float depth = texture(depth_texture, SCREEN_UV).r;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
	vec4 view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view.xyz /= view.w;
	float linear_depth = -view.z;
	float water_depth = linear_depth - (-VERTEX.z);
	
	// Shore transparency fade (Crystal Clear Caribbean look)
	float alpha_shore = smoothstep(0.0, 1.0, water_depth);
	
	// Dynamic Beach Foam (Restored & Optimized)
	// We use a local sine pulse to avoid screen-space banding
	float foam_pulse = sin(TIME * 2.0 - water_depth * 10.0) * 0.4;
	float foam_mask = 1.0 - smoothstep(0.0, 0.15 + foam_pulse, water_depth);
	
	// Fade foam out as we get further from strictly shallow water
	foam_mask *= smoothstep(1.5, 0.2, water_depth);
	
	// Tropical Colors
	vec3 shallow = vec3(0.0, 0.9, 1.0);
	vec3 deep = vec3(0.02, 0.1, 0.4);
	float color_depth = smoothstep(0.0, 12.0, water_depth);
	vec3 base_color = mix(shallow, deep, color_depth);
	
	// Final composition
	ALBEDO = mix(base_color, foam_color.rgb, clamp(foam_mask, 0.0, 1.0));
	ALBEDO += base_color * 0.1; // Sub-surface bloom
	
	ALPHA = water_color.a * alpha_shore;
	ROUGHNESS = 0.05;
	SPECULAR = 0.8;
	NORMAL = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
}
