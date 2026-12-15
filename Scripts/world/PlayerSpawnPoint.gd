extends Node3D
class_name PlayerSpawnPoint

## Точка спавна игрока. Добавляется в группу "player_spawn",
## чтобы Player мог найти её даже если WorldGenerator не успел его переместить.

@export var debug_show: bool = true
@export var debug_color: Color = Color(0.2, 1.0, 0.2, 0.9)
@export var debug_radius: float = 0.25


func _ready() -> void:
	add_to_group("player_spawn")
	if debug_show:
		_create_debug_visual()


func _create_debug_visual() -> void:
	var mesh := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = debug_radius
	sphere.height = debug_radius * 2.0
	mesh.mesh = sphere

	var mat := StandardMaterial3D.new()
	mat.albedo_color = debug_color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true
	mat.emission = debug_color
	mat.emission_energy_multiplier = 1.5
	mesh.material_override = mat

	mesh.name = "DebugVisual"
	add_child(mesh)


func get_spawn_position() -> Vector3:
	return global_position
