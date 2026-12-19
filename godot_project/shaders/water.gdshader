shader_type spatial;
render_mode depth_draw_never, diffuse_lambert, specular_schlick_ggx, cull_disabled;

// Eau niveau superieur (passe 4) : 4 vagues de Gerstner directionnelles,
// normales analytiques, ecume de crete, ecume de rive, transparence de
// plage, reflet de ciel approxime par fresnel, speculaire du soleil,
// ecume de coque autour des navires.
//
// CONSTANTES PARTAGEES avec main.gd (wave_height / wave_slope) : toute
// modification ici doit etre reportee la-bas, sinon le tangage des
// navires ne suivra plus la surface visible.
//   directions : (0.943, 0.330) (-0.482, 0.876) (0.800, -0.600) (-0.970, -0.243)
//   longueurs  : 62.0, 31.0, 17.0, 9.5
//   amplitudes : 0.34, 0.22, 0.13, 0.07  (hauteur max cumulee 0.76)
//   raidissement (steepness) : 0.55, 0.50, 0.45, 0.40
//   vitesses   : 9.8, 6.95, 5.15, 3.85  (approx. sqrt(9.8 / k), arrondies)
// Le temps vient de l'uniform wave_time, alimente par main.gd avec le
// meme compteur que wave_height : synchronisation exacte code / shader.
//
// Ecume de rive : approximation analytique, pas de depth texture.
// En GL Compatibility et sur le web, DEPTH_TEXTURE force une copie du
// buffer et son support varie selon les pilotes WebGL2. On passe donc
// les obstacles circulaires du gameplay (uniform shore : x, z, rayon)
// et on calcule la distance signee au rivage le plus proche dans le
// fragment. Meme donnee que la collision, donc ecume toujours alignee
// avec les plages reelles.
//
// Performance web : plan subdivise 256 x 256 cote main.gd (131k
// triangles, 1 draw call), vertex = 4 vagues de Gerstner, fragment =
// 3 bruits valeur + boucle rivage (18 obstacles max) + boucle navires
// (6). Options qualite : baisser la subdivision a 160 (pas de 7.6 m,
// la plus petite vague devient surtout un detail de normale), ou
// detail_strength a 0 pour couper le bruit de normale. Aucun asset.

// Couleurs pilotees par la palette du cycle (logic.gd). Defauts =
// matin clair, esprit de l'ancien shader affiche : shallow
// (0.0, 0.9, 1.0) et deep (0.02, 0.1, 0.4) polis, foam
// (0.9, 0.95, 1.0), alpha 0.85, roughness 0.05, specular 0.8.
uniform vec3 deep_color : source_color = vec3(0.01, 0.23, 0.42);
uniform vec3 shallow_color : source_color = vec3(0.03, 0.58, 0.62);
uniform vec3 foam_color : source_color = vec3(0.96, 0.97, 0.92);
uniform vec3 sky_horizon : source_color = vec3(0.38, 0.70, 1.0);
uniform vec3 sky_zenith : source_color = vec3(0.22, 0.50, 1.0);
uniform vec3 sun_color : source_color = vec3(1.0, 0.88, 0.66);
uniform vec3 sun_dir = vec3(0.55, 0.62, -0.45);
uniform float wave_time = 0.0;
uniform float detail_strength = 0.30;
uniform float foam_strength = 1.0;
uniform vec4 shore[18];
uniform int shore_count = 0;
uniform vec4 ships[6];

varying vec3 world_pos;
varying vec3 wave_normal;
varying float crest;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	vec2 dirs[4];
	dirs[0] = vec2(0.943, 0.330);
	dirs[1] = vec2(-0.482, 0.876);
	dirs[2] = vec2(0.800, -0.600);
	dirs[3] = vec2(-0.970, -0.243);
	float lengths_[4];
	lengths_[0] = 62.0; lengths_[1] = 31.0; lengths_[2] = 17.0; lengths_[3] = 9.5;
	float amps[4];
	amps[0] = 0.34; amps[1] = 0.22; amps[2] = 0.13; amps[3] = 0.07;
	float steeps[4];
	steeps[0] = 0.55; steeps[1] = 0.50; steeps[2] = 0.45; steeps[3] = 0.40;
	float speeds[4];
	speeds[0] = 9.8; speeds[1] = 6.95; speeds[2] = 5.15; speeds[3] = 3.85;

	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 disp = vec3(0.0);
	vec3 tangent = vec3(1.0, 0.0, 0.0);
	vec3 binormal = vec3(0.0, 0.0, 1.0);
	float height_sum = 0.0;
	for (int i = 0; i < 4; i++) {
		float k = 6.2831853 / lengths_[i];
		float phase = k * (dot(dirs[i], wp.xz) - speeds[i] * wave_time);
		float s = sin(phase);
		float c = cos(phase);
		float qa = steeps[i] * amps[i];
		disp.xz += dirs[i] * (qa * c);
		disp.y += amps[i] * s;
		height_sum += amps[i] * s;
		float wa = k * amps[i];
		tangent += vec3(-dirs[i].x * dirs[i].x * steeps[i] * wa * s,
			dirs[i].x * wa * c,
			-dirs[i].x * dirs[i].y * steeps[i] * wa * s);
		binormal += vec3(-dirs[i].x * dirs[i].y * steeps[i] * wa * s,
			dirs[i].y * wa * c,
			-dirs[i].y * dirs[i].y * steeps[i] * wa * s);
	}
	VERTEX += disp;
	world_pos = wp + disp;
	wave_normal = normalize(cross(binormal, tangent));
	crest = height_sum / 0.76;
}

void fragment() {
	vec2 xz = world_pos.xz;
	float t = wave_time;
	// Distance signee au rivage le plus proche (negatif dans l'ile).
	float shore_dist = 1000.0;
	for (int i = 0; i < 18; i++) {
		if (i >= shore_count) { break; }
		float d = length(xz - shore[i].xy) - shore[i].z;
		shore_dist = min(shore_dist, d);
	}
	// Detail de normale par bruit, deux echelles qui derivent.
	float n1 = noise(xz * 0.42 + vec2(t * 0.34, t * 0.21));
	float n2 = noise(xz * 1.25 - vec2(t * 0.52, t * 0.30));
	float n3 = noise(xz * 0.10 - vec2(t * 0.05, t * 0.08));
	// Detail de normale attenue au loin : horizon propre, pas de
	// bruit gris qui mange la couleur. Cout web inchange.
	float cam_dist = length(CAMERA_POSITION_WORLD - world_pos);
	float detail_fade = 1.0 - smoothstep(140.0, 340.0, cam_dist) * 0.75;
	vec3 nrm = normalize(wave_normal
		+ vec3(n1 - 0.5, 0.0, n2 - 0.5) * detail_strength * detail_fade);
	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - world_pos);
	float fresnel = pow(1.0 - max(dot(nrm, view_dir), 0.0), 5.0);
	// Couleur de base : turquoise claire dominante comme l'origine,
	// profond seulement en pleine mer et dans les creux. Avant, le
	// bleu profond terne couvrait presque tout hors rivage.
	float shore_w = clamp(0.85 - shore_dist * 0.045, 0.0, 0.95);
	float shallow_w = 0.42 + shore_w * 0.50 + crest * 0.14
		+ (n3 - 0.5) * 0.16;
	vec3 col = mix(deep_color, shallow_color, clamp(shallow_w, 0.0, 1.0));
	// Diffusion sous la surface sur les cretes face au soleil,
	// esprit du +10 pour cent de l'ancien shader, en plus propre.
	float sss = pow(clamp(dot(-view_dir, normalize(sun_dir)) * 0.5 + 0.5,
		0.0, 1.0), 3.0) * clamp(crest * 0.5 + 0.5, 0.0, 1.0);
	col += mix(shallow_color, sun_color, 0.25) * sss * 0.20;
	// Reflet de ciel par fresnel : faible a la verticale pour laisser
	// vivre le turquoise, fort en rasant vers l'horizon. Avant, un
	// plancher de 0.16 et un plafond de 0.84 laitaient toute la mer.
	vec3 refl_dir = reflect(-view_dir, nrm);
	vec3 sky_refl = mix(sky_horizon, sky_zenith, clamp(refl_dir.y * 1.6, 0.0, 1.0));
	col = mix(col, mix(sky_refl, sun_color, 0.12) * 0.84, clamp(0.03 + fresnel * 0.34, 0.0, 0.40));
	// Scintillement stylise, esprit eau claire d'origine polie :
	// petites facettes qui accrochent le soleil, cassees par le bruit.
	float sparkle = smoothstep(0.86, 0.99, n1 * 0.55 + n2 * 0.45)
		* clamp(dot(refl_dir, normalize(sun_dir)), 0.0, 1.0);
	col += sun_color * sparkle * 0.28 * detail_fade;
	// Ecume de crete, cassee par le bruit pour eviter les plaques blanches.
	float crest_foam = smoothstep(0.58, 0.96, crest + (n2 - 0.5) * 0.42)
		* smoothstep(0.35, 0.75, n1 + n2 * 0.5) * detail_fade;
	// Ecume de rive : bandes qui remontent la plage en boucle.
	float shore_band = smoothstep(5.2, 0.6, shore_dist) * smoothstep(-2.4, -0.2, shore_dist);
	float lap = 0.5 + 0.5 * sin(shore_dist * 2.1 - t * 2.3 + n1 * 4.0);
	float shore_foam = shore_band * smoothstep(0.35, 0.9, lap * 0.65 + n2 * 0.45) * smoothstep(0.28, 0.85, n1 * 0.6 + n2 * 0.6) * 0.85;
	// Ecume de coque : ellipse autour de chaque navire, renforcee a la proue.
	float hull_foam = 0.0;
	for (int i = 0; i < 6; i++) {
		vec2 rel = xz - ships[i].xy;
		float heading = ships[i].z;
		float speed_f = clamp(abs(ships[i].w) / 18.0, 0.0, 1.0);
		vec2 fwd = vec2(sin(heading), -cos(heading));
		vec2 right = vec2(-fwd.y, fwd.x);
		vec2 local = vec2(dot(rel, right), dot(rel, fwd));
		float ell = length(vec2(local.x / 3.6, local.y / 9.2));
		float ring = smoothstep(1.45, 1.02, ell) * smoothstep(0.72, 1.0, ell);
		float bow = smoothstep(0.45, 1.0, local.y / 9.2) * ring;
		hull_foam = max(hull_foam, ring * (0.22 + 0.78 * speed_f) + bow * speed_f * 0.7);
	}
	hull_foam *= smoothstep(0.25, 0.8, n2 + crest * 0.3);
	float foam = clamp((crest_foam * 0.55 + shore_foam + hull_foam) * foam_strength, 0.0, 1.0);
	col = mix(col, foam_color, foam * 0.70);
	// Speculaire du soleil, chemin de lumiere sur l'eau.
	float spec = pow(max(dot(refl_dir, normalize(sun_dir)), 0.0), 180.0);
	float glint = pow(max(dot(refl_dir, normalize(sun_dir)), 0.0), 36.0) * 0.05;
	// Transparence de tablier : le sable immerge, le lagon et les
	// coraux transparaitent loin du rivage, le large reste profond.
	float alpha = mix(0.36, 0.90, smoothstep(-1.2, 15.0, shore_dist));
	alpha = max(alpha, foam * 0.96);
	// Vue par en dessous en plongee : surface claire et lisible,
	// on voit ou remonter, sans plaque opaque au-dessus de la tete.
	if (!FRONT_FACING) {
		col = mix(col, vec3(0.35, 0.78, 0.82), 0.55);
		alpha = 0.42;
	}

	ALBEDO = col;
	EMISSION = sun_color * (spec * 0.95 + glint) * (1.0 - foam * 0.8);
	NORMAL = normalize((VIEW_MATRIX * vec4(nrm, 0.0)).xyz);
	ROUGHNESS = 0.18;
	SPECULAR = 0.45;
	METALLIC = 0.0;
	ALPHA = alpha;
}
