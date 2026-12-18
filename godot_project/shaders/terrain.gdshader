shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;

// Terrain procedural des iles (passe 3) : sable, sable mouille, herbe,
// roche selon hauteur et pente, chemin et clairiere peints dans COLOR.
// COLOR.r : masque de chemin. COLOR.g : masque de clairiere centrale.
// COLOR.b : variation par sommet. Aucun asset binaire.
// Cout fragment : 4 evaluations de bruit valeur 2D, compatible web.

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

	// Esprit origine poli : sable (0.9, 0.85, 0.65), herbe
	// (0.15, 0.7, 0.1) desaturee, roche (0.45, 0.47, 0.5).
	// Fond immerge turquoise pour la transparence de plage.
	vec3 sand_dry = vec3(0.92, 0.83, 0.60);
	vec3 sand_wet = vec3(0.70, 0.58, 0.40);
	vec3 sand_under = vec3(0.36, 0.58, 0.52);
	vec3 grass_a = vec3(0.13, 0.48, 0.16);
	vec3 grass_b = vec3(0.32, 0.62, 0.20);
	vec3 grass_dry = vec3(0.58, 0.62, 0.30);
	vec3 rock = vec3(0.48, 0.49, 0.50);
	vec3 rock_dark = vec3(0.33, 0.33, 0.34);
	vec3 dirt = vec3(0.55, 0.42, 0.28);

	vec3 col = mix(sand_under, sand_wet, smoothstep(-2.6, -0.15, h));
	col = mix(col, sand_dry, smoothstep(0.02, 0.65, h));
	// Herbe au dessus de la plage, patchwork de verts, sec sur les hauteurs.
	vec3 grass = mix(grass_a, grass_b, n_big * 0.65 + n_mid * 0.35);
	grass = mix(grass, grass_dry, smoothstep(6.0, 12.0, h) * 0.45 + smoothstep(0.62, 0.85, n_mid) * 0.25);
	float grass_w = smoothstep(1.5, 3.1, h) * (1.0 - smoothstep(0.42, 0.72, slope));
	col = mix(col, grass, grass_w);
	// Roche sur pentes fortes et falaises, strates legeres.
	vec3 rock_col = mix(rock_dark, rock, n_mid * 0.7 + grain * 0.3);
	rock_col *= 0.92 + 0.08 * sin(h * 2.4 + n_big * 3.0);
	float rock_w = smoothstep(0.52, 0.80, slope) * smoothstep(0.2, 1.4, h);
	col = mix(col, rock_col, rock_w);
	// Chemin de terre et clairiere, seulement sur sol praticable.
	float path_w = COLOR.r * (1.0 - smoothstep(0.35, 0.6, slope)) * smoothstep(0.25, 0.9, h);
	col = mix(col, dirt * (0.85 + n_fine * 0.3), path_w * 0.85);
	float clear_w = COLOR.g * smoothstep(0.4, 1.2, h) * (1.0 - smoothstep(0.3, 0.55, slope));
	col = mix(col, mix(dirt, grass_dry, 0.45) * (0.88 + n_mid * 0.24), clear_w * 0.55);
	// Grain fin et variation par sommet.
	col *= 0.93 + grain * 0.10 + (COLOR.b - 0.5) * 0.06;
	// Ligne d'ecume statique au ras de l'eau sur le sable mouille.
	float foam_line = smoothstep(0.22, 0.02, abs(h - 0.06)) * (0.45 + 0.55 * n_fine);
	col = mix(col, vec3(0.94, 0.97, 0.95), foam_line * 0.5);

	ALBEDO = col;
	ROUGHNESS = 0.96;
	SPECULAR = 0.18;
}
