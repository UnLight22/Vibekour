extends Node3D
## Tor testowy: rozbieg na dachu platformy i krawędź 8 m nad ziemią.
## Po starcie przenosi gracza (grupa "player") na początek toru.

@export var teleport_player: bool = true


func _ready() -> void:
	_block(Vector3(0, 7.5, 0), Vector3(8, 1, 60))
	_place_player.call_deferred()


func _block(center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = center
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	mesh.mesh = box_mesh
	body.add_child(mesh)
	add_child(body)


func _place_player() -> void:
	# Czekamy klatkę, żeby generator miasta zdążył ustawić swój spawn.
	await get_tree().process_frame
	var player := get_tree().get_first_node_in_group(&"player") as CharacterBody3D
	if not teleport_player or player == null:
		return
	player.global_position = to_global(Vector3(0, 9.5, 27))
	player.velocity = Vector3.ZERO
	if player.has_method(&"set_look"):
		player.call(&"set_look", 0.0, 0.0)
	player.reset_physics_interpolation()
