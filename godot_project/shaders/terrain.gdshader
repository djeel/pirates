shader_type spatial;

uniform float sand_level = 1.0;
uniform float grass_level = 1.8;
uniform float rock_level = 8.5;
uniform float rock_slope = 0.6;

uniform vec3 sand_color : source_color = vec3(0.9, 0.85, 0.65);
uniform vec3 grass_color : source_color = vec3(0.15, 0.7, 0.1);
uniform vec3 rock_color : source_color = vec3(0.45, 0.47, 0.5);

uniform float fade : hint_range(0.0, 1.0) = 1.0;

varying float v_height;
varying vec3 v_normal;
varying float v_dist;

void vertex() {
	v_height = VERTEX.y;
	v_normal = NORMAL;
	// Calculate distance from camera
	v_dist = length( (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz );
}

void fragment() {
	float slope = 1.0 - v_normal.y;
	
	// Start with sand/base
	vec3 color = sand_color;
	
	// Blend to grass
	float grass_w = smoothstep(sand_level, grass_level, v_height);
	color = mix(color, grass_color, grass_w);
	
	// Height Rock
	float rock_h_w = smoothstep(rock_level - 1.0, rock_level + 1.0, v_height);
	color = mix(color, rock_color, rock_h_w);
	
	// Slope Rock
	float rock_s_w = smoothstep(rock_slope - 0.1, rock_slope + 0.1, slope);
	color = mix(color, rock_color, rock_s_w);
	
	ALBEDO = color;
	ROUGHNESS = 0.8;
	SPECULAR = 0.2; 
	
	// --- Smoother distance fog ---
	// Start fading later and over a longer distance for stability
	float dist_fade = 1.0 - smoothstep(600.0, 1000.0, v_dist);
	float final_alpha = fade * dist_fade;
	
	// Screen-space dither pattern (4x4)
	float dither_matrix[16] = float[](
		0.0625, 0.5625, 0.1875, 0.6875,
		0.8125, 0.3125, 0.9375, 0.4375,
		0.25, 0.75, 0.125, 0.625,
		1.0, 0.5, 0.875, 0.375
	);
	int dither_x = int(FRAGCOORD.x) % 4;
	int dither_y = int(FRAGCOORD.y) % 4;
	float threshold = dither_matrix[dither_y * 4 + dither_x];
	
	if (final_alpha < threshold) {
		discard;
	}
}
