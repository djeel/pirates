extends Node3D
## Day/Night Cycle - Controls stylized sky shader

@export var day_duration: float = 120.0
@export var time_of_day: float = 0.3

@onready var sun: DirectionalLight3D = $"../DirectionalLight3D"
@onready var world_env: WorldEnvironment = $"../WorldEnvironment"

var sky_mat: ShaderMaterial

# Day sky colors
const DAY_TOP = Color(0.35, 0.59, 1.0)
const DAY_BOTTOM = Color(0.0, 0.33, 0.97)
const DAY_SCATTER = Color(0.3, 0.3, 0.3)

# Night sky colors
const NIGHT_TOP = Color(0.02, 0.05, 0.12)
const NIGHT_BOTTOM = Color(0.01, 0.02, 0.08)
const NIGHT_SCATTER = Color(0.1, 0.05, 0.2)

# Sunset colors
const SUNSET_TOP = Color(0.4, 0.2, 0.5)
const SUNSET_BOTTOM = Color(0.8, 0.3, 0.1)
const SUNSET_SCATTER = Color(1.0, 0.4, 0.1)

# Sun colors
const DAY_SUN = Color(1.0, 0.95, 0.85)
const SUNSET_SUN = Color(1.0, 0.5, 0.2)

# Ambient
const DAY_AMBIENT = Color(0.6, 0.7, 0.9)
const NIGHT_AMBIENT = Color(0.02, 0.02, 0.05)

# Cloud colors
const DAY_CLOUDS = Color(1.0, 1.0, 1.0)
const SUNSET_CLOUDS = Color(1.0, 0.7, 0.5)
const NIGHT_CLOUDS = Color(0.2, 0.3, 0.5)

func _ready() -> void:
	if not world_env or not world_env.environment:
		push_error("[DayNight] No WorldEnvironment!")
		return
	
	var env = world_env.environment
	if env.sky and env.sky.sky_material is ShaderMaterial:
		sky_mat = env.sky.sky_material as ShaderMaterial
		print("[DayNight] Stylized sky shader ready!")
	else:
		push_error("[DayNight] No ShaderMaterial on sky!")
		
	# --- Shadow Overhaul (Fixed "Black Mess" flickering) ---
	if sun:
		sun.shadow_enabled = true
		# High bias is CRITICAL for 2km scale to avoid self-shadow artifacts
		sun.shadow_bias = 0.1
		sun.shadow_normal_bias = 2.5
		sun.shadow_blur = 1.8
		
		# PSSM Optimization: 4 splits for 2km depth
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun.directional_shadow_max_distance = 1200.0 # Match terrain fog range
		sun.directional_shadow_blend_splits = true
		sun.directional_shadow_fade_start = 0.9
		# Concentrating resolution near the player (radius 1024 world)
		sun.directional_shadow_split_1 = 0.05 # very close detail
		sun.directional_shadow_split_2 = 0.15
		sun.directional_shadow_split_3 = 0.4

func _process(delta: float) -> void:
	if not sun:
		return
	
	# Advance time
	time_of_day += delta / day_duration
	if time_of_day >= 1.0:
		time_of_day -= 1.0
	
	# Sun angle: 0=midnight, 0.25=sunrise, 0.5=noon, 0.75=sunset
	# We invert the angle because in Godot, negative rot.x points the light down
	var sun_angle = time_of_day * TAU - PI / 2.0
	sun.rotation.x = - sun_angle
	
	# Sun height -1 to 1
	var sun_height = sin(sun_angle)
	
	# Day blend (0 = night, 1 = day)
	var day_blend = smoothstep(-0.2, 0.3, sun_height)
	
	# Sunset blend (peaks at horizon)
	var sunset_blend = 1.0 - abs(sun_height) * 2.5
	sunset_blend = clamp(sunset_blend, 0.0, 1.0)
	
	# Sun intensity
	sun.light_energy = clamp(sun_height * 1.5 + 0.5, 0.02, 1.4)
	
	# Sun color
	var sun_color = DAY_SUN.lerp(SUNSET_SUN, sunset_blend)
	sun.light_color = sun_color
	
	# Update sky shader
	if sky_mat:
		# Sky colors - blend night to day
		var top = NIGHT_TOP.lerp(DAY_TOP, day_blend)
		var bottom = NIGHT_BOTTOM.lerp(DAY_BOTTOM, day_blend)
		var scatter = NIGHT_SCATTER.lerp(DAY_SCATTER, day_blend)
		var clouds = NIGHT_CLOUDS.lerp(DAY_CLOUDS, day_blend)
		
		# Add sunset tint
		if sunset_blend > 0.0:
			top = top.lerp(SUNSET_TOP, sunset_blend * 0.5)
			bottom = bottom.lerp(SUNSET_BOTTOM, sunset_blend * 0.7)
			scatter = scatter.lerp(SUNSET_SCATTER, sunset_blend)
			clouds = clouds.lerp(SUNSET_CLOUDS, sunset_blend * 0.5)
		
		sky_mat.set_shader_parameter("top_color", top)
		sky_mat.set_shader_parameter("bottom_color", bottom)
		sky_mat.set_shader_parameter("sun_scatter", scatter)
		sky_mat.set_shader_parameter("clouds_light_color", clouds)
		
		# Stars intensity (visible at night)
		var stars = (1.0 - day_blend) * 3.0
		sky_mat.set_shader_parameter("stars_intensity", stars)
		
		# Cloud density (significantly reduced)
		var cloud_density = lerp(0.1, 0.25, day_blend)
		sky_mat.set_shader_parameter("clouds_density", cloud_density)
	
	# Ambient light & Environment (Minecraft-Shader style)
	if world_env and world_env.environment:
		var env = world_env.environment
		var ambient = NIGHT_AMBIENT.lerp(DAY_AMBIENT, day_blend)
		env.ambient_light_color = ambient
		env.ambient_light_energy = lerp(0.05, 0.5, day_blend)
		
		# --- Stylized Volumetric Fog & AO ---
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = lerp(0.005, 0.012, day_blend)
		env.volumetric_fog_albedo = Color(0.7, 0.85, 0.95).lerp(NIGHT_TOP, 1.0 - day_blend)
		env.volumetric_fog_ambient_inject = 0.5
		
		# Enable high-end effects for that "Shader Pack" look
		env.ssao_enabled = true
		env.ssao_intensity = 2.0
		env.ssao_detail = 0.5
		
		env.ssil_enabled = true # Screen Space Indirect Lighting
		
		env.glow_enabled = true
		env.glow_bloom = 0.3
		env.glow_intensity = 0.8

func smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t = clamp((x - edge0) / (edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
