shader_type sky;
render_mode use_half_res_pass;

group_uniforms clouds;

uniform sampler2D cloud_shape_sampler : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cloud_noise_sampler : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cloud_curves;

uniform int clouds_samples : hint_range(8, 32, 8) = 16;
uniform int shadow_sample : hint_range(1, 4, 1) = 4;

uniform float clouds_density : hint_range(0.0, 1.0, 0.1) = 0.3;
uniform float clouds_scale : hint_range(0.5, 1.5, 0.1) = 1.0;
uniform float clouds_smoothness : hint_range(0.01, 0.1, 0.01) = 0.035;
uniform vec3 clouds_light_color : source_color;
uniform float clouds_shadow_intensity : hint_range(0.1, 10.0, 0.1) = 1.0;
uniform float cloud_speed : hint_range(0.0, 0.1, 0.001) = 0.01;
uniform vec2 cloud_direction = vec2(1.0, 1.0);

group_uniforms sky;

uniform vec3 top_color : source_color = vec3(0.35, 0.59, 1.0);
uniform vec3 bottom_color : source_color = vec3(0.0, 0.33, 0.97);
uniform vec3 sun_scatter : source_color = vec3(0.3, 0.3, 0.3);

group_uniforms stars;

uniform float stars_intensity : hint_range(0.0, 5.0, 0.1) = 0.0;

group_uniforms sun_moon;

uniform float sun_size : hint_range(0.01, 0.2) = 0.05;
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.8);
uniform float moon_size : hint_range(0.01, 0.2) = 0.04;
uniform vec3 moon_color : source_color = vec3(0.9, 0.92, 1.0);

// Voronoi for stars - Credit: Inigo Quilez
vec3 hash( vec3 x ){
	x = vec3( dot(x,vec3(127.1,311.7, 74.7)),
			  dot(x,vec3(269.5,183.3,246.1)),
			  dot(x,vec3(113.5,271.9,124.6)));
	return fract(sin(x)*43758.5453123);
}

vec3 voronoi( in vec3 x ){
	vec3 p = floor( x );
	vec3 f = fract( x );
	
	float id = 0.0;
	vec2 res = vec2( 100.0 );
	for( int k=-1; k<=1; k++ )
	for( int j=-1; j<=1; j++ )
	for( int i=-1; i<=1; i++ ) {
		vec3 b = vec3( float(i), float(j), float(k) );
		vec3 r = vec3( b ) - f + hash( p + b );
		float d = dot( r, r );
		if( d < res.x ) {
			id = dot( p+b, vec3(1.0,57.0,113.0 ) );
			res = vec2( d, res.x );
		} else if( d < res.y ) {
			res.y = d;
		}
    }
    return vec3( sqrt( res ), abs(id) );
}

mat3 direction_to_matrix(vec3 direction) {
	vec3 x_axis = normalize(cross(vec3(0.0, 1.0, 0.0), direction));
	vec3 y_axis = normalize(cross(direction, x_axis));
	return mat3(vec3(x_axis.x, y_axis.x, direction.x),
				vec3(x_axis.y, y_axis.y, direction.y),
				vec3(x_axis.z, y_axis.z, direction.z));
}

float cloud_density(vec3 p, float progress){
	vec2 moving_p = p.xy + normalize(cloud_direction) * (TIME * cloud_speed);
	float noise = texture(cloud_noise_sampler, moving_p * 4.0).x * 0.1 + 0.9;
	float clouds_shape = texture(cloud_shape_sampler, moving_p * clouds_scale).x;
	float height_curve = texture(cloud_curves, vec2(progress, 0.0)).x;
	float base_density = 1.0 - clouds_density;
	float density = 
	smoothstep(base_density - clouds_smoothness,
	base_density + clouds_smoothness,
	clouds_shape * noise * height_curve
	);
	return density;
}

vec2 cloud_ray_march(vec3 direction, vec3 sun_direction){
	float density = 0.0;
	float light = 0.0;
	
	float height = 0.03;
	vec3 sample_point = vec3(0.0, 0.0, 2.0);
	
	int loop_offset = clouds_samples * 3;
	
	for(int i = loop_offset; i < clouds_samples + loop_offset; i++) {
		float progress = float(i) / float(clouds_samples);
		sample_point = direction * height * progress;
		float point_density = cloud_density(sample_point, progress);
		density += point_density;
		
		float point_light = 0.0;
		for(int f = 0; f < shadow_sample; f++){
			float shadow_progress = float(f) / float(shadow_sample);
			vec3 shadow_offset = sun_direction * height * shadow_progress;
			point_light += cloud_density(sample_point + shadow_offset, progress);
		}
		light += point_light;
	}
	return vec2(clamp(density, 0.0, 1.0), light / float(shadow_sample * clouds_samples));
}

void sky() {
	float horizon_mask = abs(EYEDIR.y);
	float bottom_mask = smoothstep(0.5, 0.45, SKY_COORDS.y);
	
	// Sky gradient
	vec3 sky_gradient = mix(bottom_color.rgb, top_color.rgb, clamp(EYEDIR.y, 0.0, 1.0));
	vec3 sunset_color = sun_scatter * (1.0 - horizon_mask);
	vec3 sky_color = clamp(sky_gradient + sunset_color, 0.0, 1.0);
	
	// Sun
	vec3 sun_dir = LIGHT0_DIRECTION;
	float sun_dist = length(EYEDIR - sun_dir);
	float sun_disc = 1.0 - smoothstep(sun_size * 0.9, sun_size, sun_dist);
	float sun_glow = exp(-sun_dist * 5.0) * 0.3;
	float sun_visible = smoothstep(-0.05, 0.1, sun_dir.y);
	sky_color += sun_color * (sun_disc + sun_glow) * sun_visible;
	
	// Moon (opposite to sun)
	vec3 moon_dir = -sun_dir;
	float moon_dist = length(EYEDIR - moon_dir);
	float moon_disc = 1.0 - smoothstep(moon_size * 0.9, moon_size, moon_dist);
	float moon_glow = exp(-moon_dist * 8.0) * 0.15;
	float moon_visible = smoothstep(-0.05, 0.1, moon_dir.y) * (1.0 - sun_visible);
	sky_color += moon_color * (moon_disc + moon_glow) * moon_visible;
	
	// Stars (twinkling)
	if(stars_intensity > 0.0){
		vec2 stars = voronoi(EYEDIR * 25.0).xz;
		float twinkle = (1.0 + sin(TIME + stars.y)) / 2.0;
		sky_color += smoothstep(0.025 + twinkle * 0.05, 0.0, stars.x) * stars_intensity;
	}
	
	// Clouds (half resolution pass for performance)
	if (AT_HALF_RES_PASS) {
		vec3 clouds_direction = vec3(EYEDIR.xz / clamp(EYEDIR.y, 0.0, 1.0), 1.0);
		vec2 clouds = EYEDIR.y > 0.0 ? cloud_ray_march(clouds_direction, LIGHT0_DIRECTION) : vec2(0.0);
		
		COLOR = mix(bottom_color, clouds_light_color, exp(-clouds.y * clouds_shadow_intensity));
		ALPHA = (1.0 - exp(-clouds.x * horizon_mask * bottom_mask * 10.0));
	} else {
		COLOR.rgb = mix(sky_color, HALF_RES_COLOR.rgb, HALF_RES_COLOR.a);
	}
}
