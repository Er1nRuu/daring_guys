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
