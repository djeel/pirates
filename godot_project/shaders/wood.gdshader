shader_type spatial;
render_mode cull_disabled, diffuse_lambert;

// Bois procedural : planches, grain, noeuds, usure. Aucun asset binaire.
// COLOR.r porte la hauteur normalisee sur la coque (0 quille, 1 bastingage)
// quand use_bands est actif : bande d'equipe en haut, coque sombre sous
// la flottaison.
uniform vec3 base_color : source_color = vec3(0.36, 0.23, 0.13);
uniform vec3 dark_color : source_color = vec3(0.20, 0.12, 0.07);
uniform vec3 stripe_color : source_color = vec3(0.49, 0.23, 0.93);
uniform vec2 plank_scale = vec2(6.0, 10.0);
uniform float grain_strength = 0.35;
uniform bool use_bands = false;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 puv = UV * plank_scale;
	float plank = floor(puv.y);
	float plank_tint = 0.82 + hash(vec2(plank, 3.7)) * 0.36;
	// Grain le long de la planche (axe u), ondule par le bruit.
	float grain = noise(vec2(puv.x * 2.0, puv.y * 14.0 + noise(puv * vec2(1.5, 3.0)) * 2.0));
	float streak = noise(vec2(puv.x * 0.7, puv.y * 30.0));
	vec3 col = mix(dark_color, base_color, 0.35 + grain * 0.65);
	col *= plank_tint;
	col *= 1.0 - grain_strength * 0.45 * smoothstep(0.55, 0.95, streak);
	// Noeuds rares.
	vec2 cell = vec2(floor(puv.x * 1.5), plank);
	vec2 knot_pos = vec2(hash(cell), 0.5 + (hash(cell + 9.1) - 0.5) * 0.4);
	float knot_d = distance(vec2(fract(puv.x * 1.5), fract(puv.y)), knot_pos);
	float knot = smoothstep(0.16, 0.03, knot_d) * step(0.72, hash(cell + 4.3));
	col = mix(col, dark_color * 0.55, knot * 0.8);
	// Joints entre planches et abouts decales.
	float gap = smoothstep(0.0, 0.045, fract(puv.y)) * smoothstep(1.0, 0.955, fract(puv.y));
	float butt = smoothstep(0.0, 0.012, fract(puv.x * 0.5 + hash(vec2(plank, 1.0))))
		* smoothstep(1.0, 0.988, fract(puv.x * 0.5 + hash(vec2(plank, 1.0))));
	col *= mix(0.45, 1.0, gap) * mix(0.6, 1.0, butt);
	// Usure : grandes taches claires et sombres.
	float wear = noise(UV * vec2(9.0, 5.0));
	col *= 0.88 + wear * 0.24;
	if (use_bands) {
		float h = COLOR.r;
		// Sous la flottaison : bois sombre et verdâtre.
		col = mix(vec3(0.12, 0.18, 0.14), col, smoothstep(0.16, 0.34, h));
		// Liseré clair puis bande d'équipe sous le bastingage.
		col = mix(col, vec3(0.92, 0.85, 0.68), smoothstep(0.74, 0.78, h) * smoothstep(0.86, 0.82, h));
		col = mix(col, stripe_color, smoothstep(0.82, 0.88, h));
	}
	ALBEDO = col;
	ROUGHNESS = 0.72;
	SPECULAR = 0.38;
}
