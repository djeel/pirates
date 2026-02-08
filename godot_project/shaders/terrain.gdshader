shader_type spatial;

uniform float sand_level = 1.0;
uniform float grass_level = 1.8;
uniform float rock_level = 8.5;
uniform float rock_slope = 0.6;

uniform vec3 sand_color : source_color = vec3(0.85, 0.78, 0.5);
uniform vec3 grass_color : source_color = vec3(0.2, 0.55, 0.1);
uniform vec3 rock_color : source_color = vec3(0.4, 0.42, 0.45);

varying float v_height;
varying vec3 v_normal;

void vertex() {
	v_height = VERTEX.y;
	v_normal = NORMAL;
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
	SPECULAR = 0.2; // A bit more to see the light response
}
