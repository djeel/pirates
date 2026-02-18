extends "res://scripts/player/Weapon.gd"
class_name PistolWeapon

func _ready():
	weapon_name = "pistol"
	stats = WeaponStats.WEAPONS["pistol"]
	super._ready()
	
	_create_visuals()

func _create_visuals():
	# Grip
	var grip = MeshInstance3D.new()
	grip.mesh = BoxMesh.new()
	grip.mesh.size = Vector3(0.04, 0.12, 0.04)
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.3, 0.2, 0.1)
	grip.material_override = mat
	grip.position = Vector3(0, -0.05, 0.05)
	grip.rotation_degrees.x = -15
	add_child(grip)
	
	# Barrel
	var barrel = MeshInstance3D.new()
	barrel.mesh = CylinderMesh.new()
	barrel.mesh.top_radius = 0.02
	barrel.mesh.bottom_radius = 0.025
	barrel.mesh.height = 0.3
	var b_mat = StandardMaterial3D.new()
	b_mat.albedo_color = Color(0.4, 0.4, 0.4)
	b_mat.metallic = 0.6
	barrel.material_override = b_mat
	barrel.rotation_degrees.x = 90
	barrel.position.z = -0.1
	add_child(barrel)
	
	visible = false # Hidden until equipped
