shader_type sky;

// Day colors
uniform vec3 day_top_color : source_color = vec3(0.25, 0.5, 0.9);
uniform vec3 day_horizon_color : source_color = vec3(0.6, 0.75, 0.95);

// Night colors - much darker
uniform vec3 night_top_color : source_color = vec3(0.0, 0.0, 0.03);
uniform vec3 night_horizon_color : source_color = vec3(0.02, 0.02, 0.06);

// Sunset colors
uniform vec3 sunset_color : source_color = vec3(1.0, 0.5, 0.2);

// Sun
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.8);
uniform float sun_size : hint_range(0.001, 0.1) = 0.02;

// Moon
uniform vec3 moon_color : source_color = vec3(0.8, 0.85, 1.0);
uniform float moon_size : hint_range(0.001, 0.1) = 0.015;

// Blend factor (0 = night, 1 = day)
uniform float day_amount : hint_range(0.0, 1.0) = 1.0;
uniform float sunset_amount : hint_range(0.0, 1.0) = 0.0;

// Sun direction (set from script)
uniform vec3 sun_direction = vec3(0.0, 1.0, 0.0);

void sky() {
	vec3 dir = EYEDIR;
	
	// Sky gradient
	float horizon = smoothstep(-0.2, 0.6, dir.y);
	
	// Blend day/night colors
	vec3 top = mix(night_top_color, day_top_color, day_amount);
	vec3 horiz = mix(night_horizon_color, day_horizon_color, day_amount);
	
	// Add sunset tint
	horiz = mix(horiz, sunset_color, sunset_amount * 0.8);
	top = mix(top, sunset_color * 0.5, sunset_amount * 0.3);
	
	// Sky gradient
	vec3 sky_col = mix(horiz, top, horizon);
	
	// === SUN ===
	vec3 sun_dir = normalize(sun_direction);
	float sun_dist = distance(dir, sun_dir);
	float sun = 1.0 - smoothstep(0.0, sun_size, sun_dist);
	float sun_glow = 1.0 - smoothstep(0.0, sun_size * 6.0, sun_dist);
	sun_glow = pow(sun_glow, 4.0) * 0.4;
	
	float sun_visible = smoothstep(-0.02, 0.05, sun_dir.y);
	vec3 sun_contribution = sun_color * (sun + sun_glow) * sun_visible;
	
	// === MOON (opposite to sun) ===
	vec3 moon_dir = -sun_dir;
	float moon_dist = distance(dir, moon_dir);
	float moon = 1.0 - smoothstep(0.0, moon_size, moon_dist);
	float moon_glow = 1.0 - smoothstep(0.0, moon_size * 4.0, moon_dist);
	moon_glow = pow(moon_glow, 3.0) * 0.2;
	
	float moon_visible = smoothstep(-0.02, 0.05, moon_dir.y) * (1.0 - day_amount);
	vec3 moon_contribution = moon_color * (moon + moon_glow) * moon_visible;
	
	// === STARS (at night) ===
	float stars = 0.0;
	if (day_amount < 0.3 && dir.y > 0.0) {
		// Simple pseudo-random stars
		vec3 star_pos = floor(dir * 100.0);
		float star_rand = fract(sin(dot(star_pos, vec3(12.9898, 78.233, 45.164))) * 43758.5453);
		if (star_rand > 0.995) {
			stars = (1.0 - day_amount * 3.0) * 0.8;
		}
	}
	
	// Ground
	vec3 ground = mix(night_horizon_color * 0.2, day_horizon_color * 0.4, day_amount);
	
	// Final
	if (dir.y < 0.0) {
		COLOR = ground;
	} else {
		COLOR = sky_col + sun_contribution + moon_contribution + vec3(stars);
	}
}
