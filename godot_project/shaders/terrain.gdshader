shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;

// Terrain procedural des iles et fond marin (meme shader, meme
// hauteur analytique cote code) : sable sec, sable mouille, sable
// immerge qui s'assombrit avec la profondeur, herbe et jungle selon
// sechresse, roche en strates sur pente forte, chemin et clairiere
// peints dans COLOR. COLOR.r chemin, COLOR.g clairiere, COLOR.b
// variation, COLOR.a sechresse du biome.
// Caustiques simples : deux bruits qui derivent, seulement sur le
// sable immerge peu profond, cout borne et compatible web.

varying vec3 world_pos;
varying vec3 world_normal;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float h = world_pos.y;
	float slope = 1.0 - clamp(world_normal.y, 0.0, 1.0);
	vec2 xz = world_pos.xz;
	float n_big = noise(xz * 0.045);
	float n_mid = noise(xz * 0.22);
	float n_fine = noise(xz * 1.35);
	float grain = noise(xz * 5.5);
	float dry = COLOR.a;

	vec3 sand_dry = vec3(0.93, 0.84, 0.60);
	vec3 sand_wet = vec3(0.72, 0.60, 0.41);
	vec3 sand_shallow = vec3(0.48, 0.63, 0.52);
	vec3 sand_deep = vec3(0.16, 0.34, 0.38);
	vec3 grass_a = vec3(0.10, 0.42, 0.15);
	vec3 grass_b = vec3(0.27, 0.58, 0.19);
	vec3 grass_dry = vec3(0.58, 0.60, 0.29);
	vec3 rock = vec3(0.52, 0.50, 0.47);
	vec3 rock_dark = vec3(0.32, 0.31, 0.30);
	vec3 dirt = vec3(0.55, 0.42, 0.28);

	// Profondeur lisible : le sable immerge passe du turquoise pale
	// du lagon au bleu-vert sombre du fond, sans marche.
	vec3 col = mix(sand_deep, sand_shallow, smoothstep(-9.0, -1.8, h));
	col = mix(col, sand_wet, smoothstep(-2.4, -0.12, h));
	col = mix(col, sand_dry, smoothstep(0.02, 0.65, h));
	// Rides de sable sous l'eau et sur la plage.
	float ripples = sin(dot(xz, vec2(0.8, 0.6)) * 2.6 + n_mid * 5.0);
	col *= 1.0 + ripples * 0.035 * (1.0 - smoothstep(0.4, 1.6, h));
	// Herbe et jungle : patchwork de verts, sec selon le biome.
	vec3 grass = mix(grass_a, grass_b, n_big * 0.65 + n_mid * 0.35);
	grass = mix(grass, grass_dry, dry * 0.55
		+ smoothstep(6.0, 12.0, h) * 0.30
		+ smoothstep(0.62, 0.85, n_mid) * 0.18);
	float grass_w = smoothstep(1.1, 2.6, h)
		* (1.0 - smoothstep(0.38, 0.68, slope));
	col = mix(col, grass, grass_w);
	// Roche et falaise : strates calcaires claires type Cuba et
	// Nassau, assombries pres de l'eau.
	vec3 rock_col = mix(rock_dark, rock, n_mid * 0.65 + grain * 0.35);
	rock_col *= 0.90 + 0.10 * sin(h * 2.1 + n_big * 3.0);
	rock_col = mix(rock_col * vec3(0.72, 0.78, 0.74), rock_col,
		smoothstep(-1.5, 1.2, h));
	float rock_w = smoothstep(0.46, 0.74, slope)
		* smoothstep(-2.6, -0.4, h);
	col = mix(col, rock_col, rock_w);
	// Chemin de terre et clairiere du point d'interet.
	float path_w = COLOR.r * (1.0 - smoothstep(0.32, 0.58, slope))
		* smoothstep(0.15, 0.8, h);
	col = mix(col, dirt * (0.85 + n_fine * 0.3), path_w * 0.85);
	float clear_w = COLOR.g * smoothstep(0.4, 1.2, h)
		* (1.0 - smoothstep(0.3, 0.55, slope));
	col = mix(col, mix(dirt, grass_dry, 0.45) * (0.88 + n_mid * 0.24),
		clear_w * 0.55);
	col *= 0.93 + grain * 0.10 + (COLOR.b - 0.5) * 0.06;
	// Caustiques : reseau clair qui danse sur le sable peu profond,
	// fondu avec la profondeur, absent sur la roche raide.
	float caustic_mask = smoothstep(-4.5, -1.2, h)
		* (1.0 - smoothstep(-0.35, 0.05, h))
		* (1.0 - smoothstep(0.35, 0.65, slope));
	if (caustic_mask > 0.003) {
		float c1 = noise(xz * 0.85 + vec2(TIME * 0.32, TIME * 0.21));
		float c2 = noise(xz * 1.45 - vec2(TIME * 0.26, TIME * 0.38));
		float web = pow(clamp(c1 * c2 * 2.6, 0.0, 1.0), 3.0);
		col += vec3(0.55, 0.78, 0.72) * web * caustic_mask * 0.42;
	}
	// Ligne d'ecume statique au ras de l'eau sur le sable mouille.
	float foam_line = smoothstep(0.22, 0.02, abs(h - 0.06))
		* (0.45 + 0.55 * n_fine);
	col = mix(col, vec3(0.94, 0.97, 0.95), foam_line * 0.5);

	ALBEDO = col;
	ROUGHNESS = 0.96;
	SPECULAR = 0.18;
}
