shader_type spatial;
render_mode cull_disabled, diffuse_lambert;
uniform vec3 cloth_color : source_color = vec3(0.94, 0.89, 0.78);
uniform vec3 stripe_color : source_color = vec3(0.49, 0.23, 0.93);
void vertex() {
	float belly = sin(UV.x * 3.14159) * sin(UV.y * 3.14159);
	VERTEX.z += belly * (0.55 + sin(TIME * 2.2 + UV.y * 4.0) * 0.08);
}
void fragment() {
	float stripe = step(0.82, fract(UV.y * 3.0));
	ALBEDO = mix(cloth_color, stripe_color, stripe * 0.85);
	ROUGHNESS = 0.9;
}
