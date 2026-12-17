shader_type spatial;
render_mode cull_disabled, diffuse_lambert;

// Pierre procedurale des forts (passe 3) : blocs appareilles, joints,
// usure, mousse pres de l'eau. Projection planaire selon la normale
// dominante, en coordonnees monde : pas de couture d'UV sur les
// geometries fusionnees. Aucun asset binaire.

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
	vec3 an = abs(world_normal);
	vec2 p;
	if (an.x > an.y && an.x > an.z) {
		p = world_pos.zy;
	} else if (an.y > an.z) {
		p = world_pos.xz;
	} else {
		p = world_pos.xy;
	}
	// Assises de blocs decalees une rangee sur deux.
	vec2 bp = vec2(p.x * 0.42, p.y * 0.62);
	bp.x += mod(floor(bp.y), 2.0) * 0.5;
	vec2 cell = floor(bp);
	vec2 f = fract(bp);
	float block_tint = 0.80 + hash(cell) * 0.38;
	float joint = smoothstep(0.0, 0.055, f.x) * smoothstep(1.0, 0.945, f.x)
		* smoothstep(0.0, 0.075, f.y) * smoothstep(1.0, 0.925, f.y);
	float grain = noise(p * 3.4);
	float wear = noise(world_pos.xz * 0.16 + world_pos.y * 0.11);
	vec3 base = vec3(0.56, 0.53, 0.48);
	vec3 col = base * block_tint * (0.86 + grain * 0.26) * (0.90 + wear * 0.18);
	col *= mix(0.52, 1.0, joint);
	// COLOR multiplie : les merlons et chemins de ronde sont plus clairs.
	col *= COLOR.rgb;
	// Mousse et humidite pres de l'eau.
	float moss = smoothstep(2.6, 0.4, world_pos.y) * smoothstep(0.45, 0.75, noise(p * 1.7));
	col = mix(col, vec3(0.24, 0.42, 0.24), moss * 0.55);
	col *= mix(0.72, 1.0, smoothstep(-0.4, 1.1, world_pos.y));
	ALBEDO = col;
	ROUGHNESS = 0.94;
	SPECULAR = 0.16;
}
