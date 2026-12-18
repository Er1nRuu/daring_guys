class_name EvacuationPoint
extends Area3D

@export var point_name: String = "Точка эвакуации"
@export var exit_scene_path: String = "res://Scenes/Results.tscn"
@export var require_alive: bool = true

signal evacuated(player: Node)


func _ready() -> void:
	add_to_group("evacuation")
	collision_layer = 1
	collision_mask = 1
	monitoring = true
	monitorable = true
	_ensure_visuals()
	set_meta("evacuation_data", {
		"name": point_name,
		"exit_scene": exit_scene_path
	})


func _ensure_visuals() -> void:
	if get_node_or_null("Mesh") == null:
		var mesh := MeshInstance3D.new()
		mesh.name = "Mesh"
		var cyl := CylinderMesh.new()
		cyl.top_radius = 1.2
		cyl.bottom_radius = 1.2
		cyl.height = 0.15
		mesh.mesh = cyl
		mesh.position.y = 0.08
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.15, 0.6, 0.25)
		mat.emission_enabled = true
		mat.emission = Color(0.1, 0.5, 0.2)
		mat.emission_energy_multiplier = 2.0
		mesh.material_override = mat
		add_child(mesh)

	if get_node_or_null("Col") == null:
		var col := CollisionShape3D.new()
		col.name = "Col"
		var shape := CylinderShape3D.new()
		shape.radius = 1.4
		shape.height = 2.0
		col.shape = shape
		col.position.y = 1.0
		add_child(col)

	if get_node_or_null("Label") == null:
		var label := Label3D.new()
		label.name = "Label"
		label.position = Vector3(0, 2.2, 0)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 28
		label.text = "%s\n[E] эвакуироваться" % point_name
		label.modulate = Color(0.4, 1.0, 0.5)
		add_child(label)

	if get_node_or_null("Beacon") == null:
		var beacon := MeshInstance3D.new()
		beacon.name = "Beacon"
		var box := BoxMesh.new()
		box.size = Vector3(0.25, 3.0, 0.25)
		beacon.mesh = box
		beacon.position.y = 1.5
		var mat2 := StandardMaterial3D.new()
		mat2.albedo_color = Color(0.2, 0.7, 0.3)
		mat2.emission_enabled = true
		mat2.emission = Color(0.15, 0.6, 0.25)
		mat2.emission_energy_multiplier = 3.0
		beacon.material_override = mat2
		add_child(beacon)


func can_evacuate(player: Node) -> bool:
	if require_alive and player.get("is_dead") == true:
		return false
	return true


func evacuate(player: Node) -> void:
	if not can_evacuate(player):
		return

	# Сохраняем результаты ДО смены сцены
	if RunData:
		RunData.capture_from_player(player)
		RunData.survived = true

	evacuated.emit(player)

	# Смену сцены делает игрок / отложенный вызов — без await get_tree()
	call_deferred("_go_to_results")


func _go_to_results() -> void:
	var tree := get_tree()
	if tree == null:
		return

	var path := "res://Scenes/Results.tscn"
	if exit_scene_path != "" and ResourceLoader.exists(exit_scene_path):
		path = exit_scene_path
	elif not ResourceLoader.exists(path):
		path = "res://Scenes/MainMenu.tscn"

	tree.change_scene_to_file(path)
