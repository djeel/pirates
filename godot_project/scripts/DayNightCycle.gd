extends Node3D
## Day/Night Cycle - Uses custom sky shader

@export var day_duration: float = 30.0
@export var time_of_day: float = 0.3

@onready var sun: DirectionalLight3D = $"../DirectionalLight3D"
@onready var world_env: WorldEnvironment = $"../WorldEnvironment"

var sky_shader_mat: ShaderMaterial

# Colors
const DAY_SUN = Color(1.0, 0.95, 0.85)
const SUNSET_SUN = Color(1.0, 0.5, 0.2)
const NIGHT_SUN = Color(0.3, 0.4, 0.6)

const DAY_AMBIENT = Color(0.6, 0.7, 0.9)
const NIGHT_AMBIENT = Color(0.05, 0.05, 0.1)

func _ready() -> void:
	if not world_env or not world_env.environment:
		push_error("[DayNight] No WorldEnvironment!")
		return
	
	# Get the sky shader material
	var env = world_env.environment
	if env.sky and env.sky.sky_material is ShaderMaterial:
		sky_shader_mat = env.sky.sky_material as ShaderMaterial
		print("[DayNight] Sky shader material found!")
	else:
		push_error("[DayNight] No ShaderMaterial on sky!")

func _process(delta: float) -> void:
	if not sun:
		return
	
	# Advance time
	time_of_day += delta / day_duration
	if time_of_day >= 1.0:
		time_of_day -= 1.0
	
	# Sun angle: 0=midnight, 0.25=sunrise, 0.5=noon, 0.75=sunset
	var sun_angle = time_of_day * TAU - PI / 2.0
	sun.rotation.x = sun_angle
	
	# Sun height -1 to 1
	var sun_height = sin(sun_angle)
	
	# Intensity
	sun.light_energy = clamp(sun_height * 1.5 + 0.5, 0.02, 1.3)
	
	# Day/night blend (0 = night, 1 = day)
	var day_blend = clamp((sun_height + 0.2) / 0.5, 0.0, 1.0)
	
	# Sunset blend (peaks at horizon)
	var sunset_blend = 1.0 - abs(sun_height) * 3.0
	sunset_blend = clamp(sunset_blend, 0.0, 1.0)
	
	# Sun color
	var sun_color = NIGHT_SUN.lerp(DAY_SUN, day_blend)
	if sunset_blend > 0.0:
		sun_color = sun_color.lerp(SUNSET_SUN, sunset_blend)
	sun.light_color = sun_color
	
	# Update sky shader
	if sky_shader_mat:
		sky_shader_mat.set_shader_parameter("day_amount", day_blend)
		sky_shader_mat.set_shader_parameter("sunset_amount", sunset_blend)
		sky_shader_mat.set_shader_parameter("sun_color", Vector3(sun_color.r, sun_color.g, sun_color.b))
		sky_shader_mat.set_shader_parameter("sun_direction", -sun.global_transform.basis.z)
	
	# Ambient
	if world_env and world_env.environment:
		var ambient = NIGHT_AMBIENT.lerp(DAY_AMBIENT, day_blend)
		world_env.environment.ambient_light_color = ambient
		world_env.environment.ambient_light_energy = lerp(0.1, 0.4, day_blend)
