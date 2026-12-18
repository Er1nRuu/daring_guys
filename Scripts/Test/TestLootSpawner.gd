extends Node3D

const ITEM_COLORS := {
	"Металлолом": Color(0.62, 0.66, 0.72),
	"Провод": Color(0.85, 0.45, 0.2),
	"Магнитола": Color(0.3, 0.65, 0.95),
	"Аккумулятор": Color(0.35, 0.9, 0.45),
	"Золото": Color(1.0, 0.85, 0.15),
}

@export var loot_count: int = 12
@export var portable_container_count: int = 3
@export var stationary_container_count: int = 2
@export var spawn_radius: float = 8.0
@export var spawn_y: float = 0.5


func _ready() -> void:
	_spawn_all()


func _spawn_all() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()

	for i in range(portable_container_count):
		_spawn_container(rng, true)

	for i in range(stationary_container_count):
		_spawn_container(rng, false)

	for i in range(loot_count):
		_spawn_loot(rng)


func _random_pos(rng: RandomNumberGenerator) -> Vector3:
	var angle := rng.randf_range(0.0, TAU)
	var r := rng.randf_range(1.0, spawn_radius)
	var base := global_position
	return Vector3(base.x + cos(angle) * r, spawn_y, base.z + sin(angle) * r)


func _spawn_container(rng: RandomNumberGenerator, portable: bool) -> void:
	var c := LootContainer.new()
	c.container_name = "Рюкзак" if portable else "Ящик"
	c.is_portable = portable
	c.capacity_weight = rng.randf_range(10.0, 20.0) if portable else rng.randf_range(30.0, 50.0)
	add_child(c)
	c.global_position = _random_pos(rng)

	c.add_to_group("container")
	c.set_meta("container_data", {
		"name": c.container_name,
		"is_portable": portable,
		"capacity_weight": c.capacity_weight,
	})

	_ensure_container_visual(c, portable)


func _ensure_container_visual(container: Node3D, portable: bool) -> void:
	if _has_mesh_child(container):
		return

	var mesh_inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	if portable:
		box.size = Vector3(0.6, 0.8, 0.4)
	else:
		box.size = Vector3(1.2, 1.0, 0.8)
	mesh_inst.mesh = box

	var mat := StandardMaterial3D.new()
	if portable:
		mat.albedo_color = Color(0.55, 0.35, 0.2)
	else:
		mat.albedo_color = Color(0.35, 0.45, 0.35)
	mat.roughness = 0.8
	mesh_inst.material_override = mat

	mesh_inst.position = Vector3(0.0, box.size.y * 0.5, 0.0)
	container.add_child(mesh_inst)


func _spawn_loot(rng: RandomNumberGenerator) -> void:
	var item := LootItem.new()
	var names := ["Металлолом", "Провод", "Магнитола", "Аккумулятор", "Золото"]
	var chosen: String = names[rng.randi_range(0, names.size() - 1)]
	item.item_name = chosen
	item.weight = rng.randf_range(0.5, 5.0)
	item.value = rng.randi_range(5, 300)
	item.item_color = ITEM_COLORS.get(chosen, Color(0.8, 0.8, 0.85))

	add_child(item)
	item.global_position = _random_pos(rng)

	item.add_to_group("loot")
	item.set_meta("loot_data", {
		"name": chosen,
		"count": 1,
		"weight": item.weight,
		"value": item.value,
		"color": item.item_color,
	})

	_ensure_loot_visual(item, item.item_color, item.weight)


func _ensure_loot_visual(item: Node3D, color: Color, weight: float) -> void:
	if _has_mesh_child(item):
		return

	var mesh_inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	var s: float = clampf(0.3 + weight * 0.08, 0.3, 0.9)
	box.size = Vector3(s, s, s)
	mesh_inst.mesh = box

	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color * 0.35
	mat.roughness = 0.6
	mesh_inst.material_override = mat

	mesh_inst.position = Vector3(0.0, s * 0.5, 0.0)
	item.add_child(mesh_inst)


func _has_mesh_child(node: Node) -> bool:
	for ch: Node in node.get_children():
		if ch is MeshInstance3D:
			return true
		if _has_mesh_child(ch):
			return true
	return false
