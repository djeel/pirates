extends Area3D
## Banana — Restores 20 HP

func _ready():
	# Visuals: A yellow curved mesh placeholder
	var visual = MeshInstance3D.new()
	var mesh = CylinderMesh.new()
	mesh.top_radius = 0.02
	mesh.bottom_radius = 0.02
	mesh.height = 0.15
	visual.mesh = mesh
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.9, 0.1)
	visual.material_override = mat
	visual.rotation_degrees.z = 45
	add_child(visual)
	
	# Interaction area
	var collision = CollisionShape3D.new()
	var shape = SphereShape3D.new()
	shape.radius = 0.8
	collision.shape = shape
	add_child(collision)
	
	set_meta("interact_type", "food")
	set_meta("interact_text", "Ramasser la banane")

func interact(player: CharacterBody3D):
	if player.has_method("add_banana"):
		player.add_banana(1)
		queue_free() # Remove from world
