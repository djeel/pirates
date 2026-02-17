shader_type spatial;
render_mode diffuse_toon, specular_toon, cull_disabled;

uniform vec3 albedo : source_color;
uniform float wind_speed = 1.0;
uniform float wind_strength = 0.05;
uniform float rim_strength = 0.5;

void vertex() {
	// Simple wind sway based on world position
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	
	// Distance-based optimization: Stop wind for distant trees
	// VERTEX in view space is available as VERTEX after projection? No, use MODELVIEW_MATRIX * VERTEX
	vec4 view_pos = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float dist = length(view_pos.xyz);
	float wind_fade = smoothstep(150.0, 100.0, dist);
	
	float sway = sin(TIME * wind_speed + world_pos.x + world_pos.z) * wind_strength * wind_fade;
	
	// Use vertex color alpha as weight (0 = fixed, 1 = floating)
	float weight = COLOR.a;
	sway *= weight;
	
	VERTEX.x += sway;
	VERTEX.z += sway * 0.5;
}

void fragment() {
	ALBEDO = albedo;
	
	// Rim lighting / Fresnel for a soft "cloud" look
	float fresnel = pow(1.0 - dot(NORMAL, VIEW), 3.0);
	ALBEDO += albedo * fresnel * rim_strength;
	
	ROUGHNESS = 0.8;
}
