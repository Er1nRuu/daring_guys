class_name LootContainer
extends Area3D

@export var container_name: String = "Контейнер"
@export var is_portable: bool = true
@export var capacity_weight: float = 15.0

var items: Array[Dictionary] = []
var current_weight: float = 0.0
var label3d: Label3D = null
var is_worn: bool = false

func _ready() -> void:
	_ensure_visuals()

func add_item(data: Dictionary) -> bool:
	var w: float = float(data.get("weight", 0.0))
	if current_weight + w > capacity_weight:
		return false
	items.append(data)
	current_weight += w
	_update_label()
	return true

func take_item() -> Dictionary:
	if items.is_empty():
		return {}
	var data: Dictionary = items.pop_back()
	current_weight -= float(data.get("weight", 0.0))
	_update_label()
	return data

func get_total_value() -> int:
	var total := 0
	for it in items:
		total += int(it.get("value", 0))
	return total

func set_worn(worn: bool) -> void:
	is_worn = worn
	monitorable = not worn
	visible = not worn

func _update_label() -> void:
	if label3d != null:
		label3d.text = "%s\n%.1f / %.1f кг" % [
			container_name,
			current_weight,
			capacity_weight
		]

func _ensure_visuals() -> void:
	if get_node_or_null("Mesh") == null:
		var mesh := MeshInstance3D.new()
		mesh.name = "Mesh"
		var box := BoxMesh.new()
		box.size = Vector3(1, 1, 1)
		mesh.mesh = box
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.2, 0.4, 0.8) if is_portable else Color(0.5, 0.4, 0.2)
		mesh.material_override = mat
		add_child(mesh)

	if get_node_or_null("Col") == null:
		var col := CollisionShape3D.new()
		col.name = "Col"
		var shape := BoxShape3D.new()
		shape.size = Vector3(1.1, 1.1, 1.1)
		col.shape = shape
		add_child(col)

	if label3d == null:
		var label := Label3D.new()
		label.name = "Label"
		label.position = Vector3(0, 0.9, 0)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 24
		label.outline_size = 4
		add_child(label)
		label3d = label

	_update_label()
