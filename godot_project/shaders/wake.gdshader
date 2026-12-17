shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled;

// Sillage passe 6 : ruban d'ecume construit en code par main.gd.
// UV.x traverse le ruban (0 bord, 0.5 centre, 1 bord), UV.y suit
// l'age (0 poupe, 1 bout de trainee). L'alpha de sommet porte le
// fondu d'age, le bruit casse les bords pour eviter la plaque blanche
// et les carres des anciennes particules.

uniform vec3 foam_color : source_color = vec3(0.93, 0.97, 0.96);
uniform float wake_time = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float across = abs(UV.x - 0.5) * 2.0;
	// Deux bras en V plus brillants, centre plus diffus.
	float arms = smoothstep(0.55, 0.95, across) * 0.55;
	float body = (1.0 - across * across) * 0.75 + arms;
	float n = noise(vec2(UV.x * 7.0, UV.y * 34.0 - wake_time * 0.7))
		* 0.55 + noise(vec2(UV.x * 19.0, UV.y * 85.0)) * 0.45;
	float breakup = smoothstep(0.30, 0.92, n + (1.0 - UV.y) * 0.42);
	breakup *= smoothstep(1.0, 0.72, across);
	float alpha = COLOR.a * body * breakup;
	ALBEDO = foam_color;
	ALPHA = clamp(alpha, 0.0, 0.72);
}
