extends "res://scripts/player/Weapon.gd"
class_name SniperWeapon

func _ready():
	weapon_name = "sniper"
	stats = WeaponStats.WEAPONS["sniper"]
	super._ready()
	
	_create_visuals()

func _create_visuals():
	# Stock/Body
	var stock = MeshInstance3D.new()
	stock.mesh = BoxMesh.new()
	stock.mesh.size = Vector3(0.05, 0.08, 0.45)
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.25, 0.15, 0.05)
	stock.material_override = mat
	stock.position.z = 0.1
	add_child(stock)
	
	# Long Barrel
	var barrel = MeshInstance3D.new()
	barrel.mesh = CylinderMesh.new()
	barrel.mesh.top_radius = 0.012
	barrel.mesh.bottom_radius = 0.018
	barrel.mesh.height = 0.85
	var b_mat = StandardMaterial3D.new()
	b_mat.albedo_color = Color(0.35, 0.35, 0.35)
	b_mat.metallic = 0.7
	barrel.material_override = b_mat
	barrel.rotation_degrees.x = 90
	barrel.position.z = -0.35
	barrel.position.y = 0.02
	add_child(barrel)
	
	# Scope
	var scope = MeshInstance3D.new()
	scope.mesh = CylinderMesh.new()
	scope.mesh.top_radius = 0.016
	scope.mesh.bottom_radius = 0.016
	scope.mesh.height = 0.35
	var s_mat = StandardMaterial3D.new()
	s_mat.albedo_color = Color(0.2, 0.2, 0.2)
	s_mat.metallic = 0.8
	scope.material_override = s_mat
	scope.rotation_degrees.x = 90
	scope.position.y = 0.06
	scope.position.z = -0.05
	add_child(scope)
	
	visible = false # Hidden until equipped

func start_reload():
	super.start_reload()
