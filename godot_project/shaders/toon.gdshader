shader_type spatial;
render_mode diffuse_toon, specular_toon;

// === UNIFORMS ===
uniform vec4 base_color : source_color = vec4(0.45, 0.28, 0.12, 1.0);
uniform vec4 shade_color : source_color = vec4(0.25, 0.15, 0.06, 1.0);
uniform vec4 rim_color : source_color = vec4(1.0, 0.9, 0.8, 1.0);

uniform float shade_threshold : hint_range(0.0, 1.0) = 0.5;
uniform float shade_softness : hint_range(0.0, 0.5) = 0.05;

uniform float rim_amount : hint_range(0.0, 1.0) = 0.4;
uniform float rim_threshold : hint_range(0.0, 1.0) = 0.5;

// === FRAGMENT ===
void fragment() {
	ALBEDO = base_color.rgb;
	ROUGHNESS = 0.8;
	METALLIC = 0.0;
}

// === LIGHT ===
void light() {
	// Calculate toon shading
	float NdotL = dot(NORMAL, LIGHT);
	float shade = smoothstep(shade_threshold - shade_softness, shade_threshold + shade_softness, NdotL);
	
	// Rim lighting
	float rim = 1.0 - dot(NORMAL, VIEW);
	rim = smoothstep(rim_threshold - 0.1, rim_threshold + 0.1, rim) * rim_amount;
	
	// Combine colors
	vec3 toon_color = mix(shade_color.rgb, base_color.rgb, shade);
	toon_color += rim_color.rgb * rim;
	
	// Apply light
	DIFFUSE_LIGHT += toon_color * LIGHT_COLOR * ATTENUATION;
}
