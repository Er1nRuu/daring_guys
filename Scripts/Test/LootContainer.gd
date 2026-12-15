class_name LootContainer
extends Area3D

@export var container_name: String = "Рюкзак"
@export var is_portable: bool = true
@export var capacity_weight: float = 20.0
@export var max_items: int = 30

var current_weight: float = 0.0
var items: Array[Dictionary] = []
var is_worn: bool = false

var _label: Label3D = null


func _ready() -> void:
	_ensure_visuals()
	_ensure_highlight()
	_update_label()


func _ensure_highlight() -> void:
	if get_node_or_null("LootHighlight") == null:
		var hl := LootHighlight.new()
		hl.name = "LootHighlight"
		hl.auto_color_from_mesh = false
		add_child(hl)
		var c := Color(0.85, 0.6, 0.3) if is_portable else Color(0.65, 0.65, 0.7)
		hl.set_highlight_color(c)


func _ensure_visuals() -> void:
	if get_node_or_null("Mesh") == null:
		var mesh := MeshInstance3D.new()
		mesh.name = "Mesh"
		var box := BoxMesh.new()
		box.size = Vector3(0.6, 0.8, 0.4) if is_portable else Vector3(1.1, 1.0, 1.1)
		mesh.mesh = box
		mesh.position.y = box.size.y * 0.5
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.38, 0.28, 0.18) if is_portable else Color(0.30, 0.26, 0.22)
		mesh.material_override = mat
		add_child(mesh)

	if get_node_or_null("Col") == null:
		var col := CollisionShape3D.new()
		col.name = "Col"
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.8, 0.9, 0.6) if is_portable else Vector3(1.2, 1.1, 1.2)
		col.shape = shape
		col.position.y = shape.size.y * 0.5
		add_child(col)

	if get_node_or_null("Label") == null:
		var label := Label3D.new()
		label.name = "Label"
		label.position = Vector3(0, 1.3, 0)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 22
		add_child(label)
		_label = label
	else:
		_label = get_node("Label") as Label3D


func add_item(item: Dictionary) -> bool:
	var w: float = float(item.get("weight", 0.0))
	if current_weight + w > capacity_weight + 0.001:
		return false
	if items.size() >= max_items:
		return false
	items.append(item.duplicate(true))
	current_weight += w
	_update_label()
	return true


func get_total_value() -> int:
	var total := 0
	for it in items:
		total += int(it.get("value", 0))
	return total


func set_worn(value: bool) -> void:
	is_worn = value
	visible = not value
	if value:
		set_deferred("monitoring", false)
		set_deferred("monitorable", false)
	else:
		set_deferred("monitoring", true)
		set_deferred("monitorable", true)
	_update_label()


func _update_label() -> void:
	if _label == null:
		return
	if is_worn:
		_label.visible = false
		return
	_label.visible = true
	_label.text = "%s\n%.1f / %.1f кг\n$%d" % [
		container_name, current_weight, capacity_weight, get_total_value()
	]
