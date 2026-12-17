shader_type spatial;
render_mode cull_disabled, diffuse_lambert;

// Toile procedurale : gonflement courbe, coutures, emblème d'equipe,
// bordures aux couleurs, usure legere. Aucun asset binaire.
uniform vec3 cloth_color : source_color = vec3(0.93, 0.87, 0.74);
uniform vec3 stripe_color : source_color = vec3(0.49, 0.23, 0.93);
uniform float belly_amount = 0.85;
// Passe 6 : pilotes par main.gd selon l'allure de chaque navire.
// fullness 1 = voile pleine au portant, 0 = face au vent.
// luff 1 = bordure qui faseye (face au vent), 0 = voile tendue.
uniform float fullness = 1.0;
uniform float luff = 0.0;
uniform float phase_offset = 0.0;
// Passe 7 : 0 voiles intactes, 1 lambeaux. Trous de boulets, trainee
// de suie, toile qui pend plus bas.
uniform float damage = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	// UV.y = 0 en haut de la voile sur PlaneMesh FACE_Z, 1 en bas.
	// Retrecissement vers le haut, comme une vraie voile carree.
	VERTEX.x *= mix(0.78, 1.0, UV.y);
	float belly = sin(UV.x * 3.14159) * pow(sin(UV.y * 3.14159), 0.75);
	// Gonflement selon l'allure : plein au portant, creux face au vent.
	float belly_now = belly_amount * mix(0.18, 1.0, fullness);
	// Faseyement : rapide, fort sur la bordure libre (bas et cotes),
	// seulement quand luff monte (pres et face au vent).
	float edge = pow(abs(UV.x - 0.5) * 2.0, 2.0) * 0.6 + UV.y * UV.y * 0.7;
	float flog = sin(TIME * 17.0 + phase_offset + UV.x * 22.0 + UV.y * 9.0)
		* 0.16 * luff * edge
		+ sin(TIME * 23.0 + phase_offset * 1.7 + UV.y * 30.0) * 0.07 * luff * UV.y;
	float flutter = sin(TIME * 3.1 + UV.x * 9.0) * 0.07 * UV.y * UV.y
		* mix(1.6, 0.5, fullness);
	// Gonflement vers la proue (-z local), le vent vient de l'arriere.
	VERTEX.z -= belly * belly_now + flutter + flog;
	VERTEX.x += flog * 0.35;
	VERTEX.y -= sin(UV.x * 3.14159) * 0.16 * UV.y;
	// Voile dechiree : la bordure basse pend et claque davantage.
	VERTEX.y -= damage * UV.y * UV.y * 0.55;
	VERTEX.z += sin(TIME * 9.0 + phase_offset + UV.x * 14.0) * 0.22 * damage * UV.y;
}

void fragment() {
	vec3 col = cloth_color;
	// Tissage fin et taches d'usure.
	float weave = noise(UV * vec2(160.0, 120.0));
	float stain = noise(UV * vec2(5.0, 4.0) + 7.0);
	col *= 0.94 + weave * 0.09;
	col = mix(col, vec3(0.72, 0.63, 0.48), smoothstep(0.62, 0.92, stain) * 0.35);
	// Coutures horizontales des laizes.
	float seam = smoothstep(0.0, 0.018, fract(UV.y * 6.0)) * smoothstep(1.0, 0.982, fract(UV.y * 6.0));
	col *= mix(0.78, 1.0, seam);
	// Bandes d'equipe en haut et en bas, lisibles de loin.
	float band = step(UV.y, 0.10) + step(0.90, UV.y);
	col = mix(col, stripe_color, clamp(band, 0.0, 1.0) * 0.92);
	// Embleme central : disque d'equipe, anneau clair, losange clair.
	vec2 c = (UV - vec2(0.5, 0.5)) * vec2(1.25, 1.0);
	float d = length(c);
	col = mix(col, stripe_color, smoothstep(0.235, 0.225, d) * 0.95);
	col = mix(col, cloth_color, smoothstep(0.205, 0.195, d) * smoothstep(0.175, 0.185, d));
	float diamond = abs(c.x) + abs(c.y);
	col = mix(col, cloth_color, smoothstep(0.115, 0.105, diamond) * 0.95);
	// Ourlet sombre sur les bords.
	float edge = min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y));
	col *= mix(0.72, 1.0, smoothstep(0.0, 0.025, edge));
	// Passe 7 : dechirures. Bruit a deux echelles, trous francs en
	// alpha-scissor, bords roussis et suie autour des trous.
	float tear = noise(UV * vec2(7.0, 5.0) + phase_offset) * 0.65
		+ noise(UV * vec2(18.0, 13.0) + phase_offset * 2.7) * 0.35;
	float hole = smoothstep(1.0 - damage * 0.52, 1.0 - damage * 0.52 + 0.05, tear);
	col = mix(col, vec3(0.16, 0.12, 0.09), hole * 0.85);
	col *= 1.0 - damage * 0.28 * smoothstep(0.35, 0.85, stain);
	ALBEDO = col;
	ALPHA = 1.0 - step(0.92, hole) * step(0.04, damage);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 0.92;
	SPECULAR = 0.12;
}
