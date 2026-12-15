extends Node

const MAX_PERSONAL_SLOTS := 4

var player: CharacterBody3D
var interact_area: Area3D
var personal_slots: Array[Dictionary] = []
var worn_backpack: LootContainer = null

func _ready() -> void:
	add_to_group("player_inventory")
	player = _find_player()
	if player == null:
		push_error("PlayerInventory: игрок не найден")
		return
	if not player.is_in_group("player"):
		player.add_to_group("player")
	_create_interact_area()

func _find_player() -> CharacterBody3D:
	var p := get_tree().get_first_node_in_group("player")
	if p is CharacterBody3D:
		return p as CharacterBody3D
	var root := get_tree().current_scene
	if root != null:
		var found := root.find_children("*", "CharacterBody3D", true, false)
		if found.size() > 0:
			return found[0] as CharacterBody3D
	return null

func _create_interact_area() -> void:
	var area := Area3D.new()
	area.name = "InteractArea"
	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 2.5
	col.shape = shape
	area.add_child(col)
	area.position = Vector3(0, 1.0, 0)
	player.add_child(area)
	interact_area = area

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_E:
			if _is_player_busy():
				return
			_interact()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_Q:
			if _is_player_busy():
				return
			_drop()
			get_viewport().set_input_as_handled()

func _is_player_busy() -> bool:
	if get_tree().paused:
		return true
	if player != null:
		if player.get("is_paused") == true:
			return true
		if player.get("is_dead") == true:
			return true
		if player.get("is_cursor_visible") == true:
			return true
	for t in get_tree().get_nodes_in_group("trader"):
		if t is Trader and t.is_ui_open():
			return true
	return false

func _interact() -> void:
	if interact_area == null:
		return

	# 1. Торговец, если надет рюкзак
	var trader := _get_nearest_trader()
	if trader != null and worn_backpack != null:
		trader.sell(worn_backpack)
		return

	# 2. Предмет на полу -> в личный слот
	var loot := _get_nearest_loot()
	if loot != null:
		if personal_slots.size() >= MAX_PERSONAL_SLOTS:
			print("Личные слоты полны (4/4)")
			return
		var data: Dictionary = loot.get_item_data()
		personal_slots.append(data)
		loot.pick_up()
		print("Поднял в слот: ", data.get("name", "?"), " (", personal_slots.size(), "/4)")
		return

	# 3. Контейнер на полу
	var container := _get_nearest_container()
	if container != null:
		if container.is_portable:
			if not personal_slots.is_empty():
				_transfer_slots_to_container(container)
				return
			if worn_backpack == null:
				_wear_backpack(container)
				return
			print("Уже надет другой рюкзак")
			return
		else:
			_transfer_slots_to_container(container)
			return

	print("Рядом ничего нет")

func _transfer_slots_to_container(container: LootContainer) -> void:
	var moved := 0
	while not personal_slots.is_empty():
		var item: Dictionary = personal_slots.back()
		if container.add_item(item):
			personal_slots.pop_back()
			moved += 1
		else:
			break
	if moved > 0:
		print("Переложил предметов: ", moved)
	else:
		print("Контейнер полон")

func _wear_backpack(container: LootContainer) -> void:
	worn_backpack = container
	container.set_worn(true)
	print("Надел рюкзак: ", container.container_name)

func _drop() -> void:
	if worn_backpack != null:
		var forward: Vector3 = -player.global_transform.basis.z
		var pos: Vector3 = player.global_position + forward * 1.5
		pos.y = player.global_position.y + 0.5
		worn_backpack.set_worn(false)
		worn_backpack.global_position = pos
		print("Снял рюкзак: ", worn_backpack.container_name)
		worn_backpack = null
	else:
		print("Нечего снять")

func _get_nearest_loot() -> LootItem:
	if interact_area == null or player == null:
		return null
	var best: LootItem = null
	var best_dist := INF
	for a in interact_area.get_overlapping_areas():
		if a is LootItem:
			var d: float = player.global_position.distance_squared_to(a.global_position)
			if d < best_dist:
				best_dist = d
				best = a
	return best

func _get_nearest_container() -> LootContainer:
	if interact_area == null or player == null:
		return null
	var best: LootContainer = null
	var best_dist := INF
	for a in interact_area.get_overlapping_areas():
		if a is LootContainer and not a.is_worn:
			var d: float = player.global_position.distance_squared_to(a.global_position)
			if d < best_dist:
				best_dist = d
				best = a
	return best

func _get_nearest_trader() -> Trader:
	if interact_area == null or player == null:
		return null
	var best: Trader = null
	var best_dist := INF
	for a in interact_area.get_overlapping_areas():
		if a is Trader:
			var d: float = player.global_position.distance_squared_to(a.global_position)
			if d < best_dist:
				best_dist = d
				best = a
	return best
