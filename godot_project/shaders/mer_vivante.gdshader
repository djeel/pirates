shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;

// Animation des MultiMesh de la mer vivante, sans squelette ni
// noeuds par individu : battement d'ailes des mouettes selon |x|
// (envergure sur X, bec vers -Z) et ondulation des poissons selon
// z (queue en +Z). phase decale les groupes d'instances pour
// eviter un battement synchrone. Couleurs de sommet de
// assets_mer.gd, aucun asset texture.

uniform float flap_amp = 0.0;
uniform float flap_speed = 7.0;
uniform float wiggle_amp = 0.0;
uniform float wiggle_speed = 9.0;
uniform float phase = 0.0;
uniform float brighten = 1.0;

void vertex() {
	if (flap_amp > 0.001) {
		float w = smoothstep(0.10, 1.05, abs(VERTEX.x));
		float ang = sin(TIME * flap_speed + phase) * flap_amp * w
			* sign(VERTEX.x);
		float c = cos(ang);
		float s = sin(ang);
		VERTEX.xy = mat2(vec2(c, s), vec2(-s, c)) * VERTEX.xy;
	}
	if (wiggle_amp > 0.001) {
		float w = smoothstep(-0.10, 0.46, VERTEX.z);
		VERTEX.x += sin(TIME * wiggle_speed + phase - VERTEX.z * 5.0)
			* wiggle_amp * w;
	}
}

void fragment() {
	ALBEDO = COLOR.rgb * brighten;
	ROUGHNESS = 0.75;
}
