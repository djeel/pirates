extends Area3D
## AmmoBox — Refills all weapon ammo for explorers

func _ready():
	# Visuals: A simple wooden crate placeholder
	var crate = MeshInstance3D.new()
	var box = BoxMesh.new()
	box.size = Vector3(0.6, 0.4, 0.4)
	crate.mesh = box
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.4, 0.3, 0.2)
	crate.material_override = mat
	add_child(crate)
	
	# Interaction area
	var collision = CollisionShape3D.new()
	var shape = BoxShape3D.new()
	shape.size = Vector3(1.5, 1.5, 1.5)
	collision.shape = shape
	add_child(collision)
	
	# Label (will be visible via Raycast interaction in Player.gd)
	set_meta("interact_type", "ammo")
	set_meta("interact_text", "Refaire les munitions")

func interact(player: CharacterBody3D):
	if player.has_method("refill_ammo"):
		player.refill_ammo()
		print("AmmoBox: Refilled ammo for ", player.name)
