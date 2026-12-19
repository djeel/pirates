shader_type sky;

// Ciel dynamique passe 5 : degrade horizon > zenith, disque et halo du
// soleil, nuages stylises en bruit de valeur projete sur un plan,
// etoiles et lune seulement au crepuscule doux (star_strength pilote
// par main.gd, jamais de nuit noire). Aucun asset binaire.
// Les couleurs viennent de la palette du cycle (logic.gd) via main.gd,
// en coherence avec l'eau de la passe 4 (memes teintes horizon/zenith).

uniform vec3 sky_top : source_color = vec3(0.16, 0.46, 0.98);
uniform vec3 sky_horizon : source_color = vec3(0.42, 0.72, 0.98);
uniform vec3 ground_color : source_color = vec3(0.10, 0.38, 0.62);
uniform vec3 sun_dir = vec3(0.55, 0.62, -0.45);
uniform vec3 sun_color : source_color = vec3(1.0, 0.82, 0.58);
uniform vec3 moon_dir = vec3(-0.45, 0.55, 0.55);
uniform vec3 cloud_lit : source_color = vec3(1.02, 0.97, 0.88);
uniform vec3 cloud_shadow : source_color = vec3(0.64, 0.68, 0.86);
uniform float sky_time = 0.0;
uniform float cloud_coverage = 0.34;
uniform float sun_height = 0.7;
uniform float cloud_scale = 1.35;
uniform float cloud_drift = 0.006;
uniform float star_strength = 0.0;
uniform float energy = 1.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.55;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p = p * 2.13 + vec2(17.3, 9.1);
		a *= 0.52;
	}
	return v;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float h = dir.y;
	vec3 sd = normalize(sun_dir);
	float sun_amount = max(dot(dir, sd), 0.0);

	// Degrade principal : horizon bleu franc, esprit de l'ancien
	// bottom_color (0.0, 0.33, 0.97) poli, qui monte vite vers le
	// zenith. Bande claire fine au ras de l'horizon pour souder
	// ciel et mer sans delaver tout le ciel.
	float grad = pow(clamp(h, 0.0, 1.0), 0.32);
	vec3 col = mix(sky_horizon, sky_top, grad);
	// Bande creme chaude au ras de l'horizon, signature Caraibes :
	// soude ciel et mer sans delaver le bleu au dessus.
	col = mix(col, mix(sky_horizon, vec3(1.0, 0.90, 0.74), 0.55),
		smoothstep(0.14, 0.0, abs(h - 0.012)) * 0.42);
	// Halo du soleil : discret en plein jour, chaud seulement quand
	// le soleil descend. Avant, le voile chaud permanent participait
	// a l'impression de crepuscule constant.
	// Halo dore present meme a midi, il monte quand le soleil descend.
	float warmth = clamp(1.25 - sun_height * 1.35, 0.38, 1.0);
	col += sun_color * (pow(sun_amount, 6.0) * 0.24 + pow(sun_amount, 40.0) * 0.50)
		* (1.0 - clamp(h, 0.0, 1.0) * 0.55) * warmth;
	// Sous l'horizon : mer lointaine sombre, pas de trou noir.
	col = mix(ground_color, col, smoothstep(-0.08, 0.015, h));

	// Etoiles : grille directionnelle hashee, seulement en hauteur et
	// quand star_strength monte (crepuscule doux de la palette).
	if (star_strength > 0.003 && h > 0.04) {
		vec2 sp = dir.xz / (h + 0.35) * 26.0;
		vec2 cell = floor(sp);
		float star = step(0.992, hash(cell));
		float twinkle = 0.65 + 0.35 * sin(sky_time * 2.4 + hash(cell + 4.7) * 40.0);
		float fade = smoothstep(0.04, 0.35, h) * star_strength;
		col += vec3(0.9, 0.94, 1.0) * star * twinkle * fade * 0.85;
		// Lune pale, disque doux et halo, visible au crepuscule.
		float md = max(dot(dir, normalize(moon_dir)), 0.0);
		col += vec3(0.86, 0.90, 0.98) * (smoothstep(0.9993, 0.9997, md) * 0.9
			+ pow(md, 220.0) * 0.16) * star_strength;
	}

	// Nuages : projection plane, derive lente, bords doux. Le dessous
	// prend la couleur d'ombre, le cote soleil se rechauffe.
	if (h > -0.02) {
		vec2 cuv = dir.xz / (abs(h) + 0.16) * cloud_scale
			+ vec2(sky_time * cloud_drift, sky_time * cloud_drift * 0.37);
		float n = fbm(cuv);
		float cover = smoothstep(1.0 - cloud_coverage - 0.16,
			1.0 - cloud_coverage + 0.20, n);
		float horizon_fade = smoothstep(-0.02, 0.10, h);
		float density = cover * horizon_fade;
		if (density > 0.003) {
			float lit = clamp(0.58 + 0.42 * pow(sun_amount, 2.0)
				+ (n - 0.5) * 0.7, 0.0, 1.0);
			vec3 cloud_col = mix(cloud_shadow, cloud_lit, lit);
			cloud_col += sun_color * pow(sun_amount, 10.0) * 0.30 * warmth;
			col = mix(col, cloud_col, density * 0.68);
		}
	}

	// Disque solaire par dessus les nuages fins, bord adouci.
	float disc = smoothstep(0.99955, 0.99985, sun_amount);
	col = mix(col, sun_color * 2.8, disc * 0.92);

	COLOR = col * energy;
}
