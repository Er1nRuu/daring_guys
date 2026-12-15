class_name LootItem
extends Area3D

@export var item_name: String = "Предмет"
@export var weight: float = 1.0
@export var value: int = 10
## Цвет меша и подсветки. Alpha = 0 → авто: золотой при value > 100, иначе светлый серый.
@export var item_color: Color = Color(0, 0, 0, 0)


func _ready() -> void:
	_ensure_visuals()
	_ensure_highlight()


func get_item_color() -> Color:
	if item_color.a > 0.0:
		return item_color
	if value > 100:
		return Color(1.0, 0.8, 0.1)
	return Color(0.75, 0.8, 0.9)


func _ensure_highlight() -> void:
	if get_node_or_null("LootHighlight") == null:
		var hl := LootHighlight.new()
		hl.name = "LootHighlight"
		hl.auto_color_from_mesh = false
		add_child(hl)
		hl.set_highlight_color(get_item_color())


func get_item_data() -> Dictionary:
	return {"name": item_name, "weight": weight, "value": value}


func pick_up() -> void:
	queue_free()


func _ensure_visuals() -> void:
	if get_node_or_null("Mesh") == null:
		var mesh := MeshInstance3D.new()
		mesh.name = "Mesh"
		var box := BoxMesh.new()
		var s: float = clampf(weight / 5.0, 0.2, 0.6)
		box.size = Vector3(s, s, s)
		mesh.mesh = box
		var mat := StandardMaterial3D.new()
		mat.albedo_color = get_item_color()
		mesh.material_override = mat
		add_child(mesh)

	if get_node_or_null("Col") == null:
		var col := CollisionShape3D.new()
		col.name = "Col"
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.6, 0.6, 0.6)
		col.shape = shape
		add_child(col)

	if get_node_or_null("Label") == null:
		var label := Label3D.new()
		label.name = "Label"
		label.position = Vector3(0, 0.5, 0)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 20
		label.text = "%s\n%.1f кг" % [item_name, weight]
		add_child(label)
