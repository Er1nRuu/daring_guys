extends Node

const MAX_PERSONAL_SLOTS := 4

@export_group("Interaction")
## Максимальная дистанция рейкаста от камеры.
## Должна совпадать с max_distance в LootHighlight.
@export var interact_max_distance: float = 3.0

@export_group("Inventory UI")
@export var inventory_key: Key = KEY_TAB

signal inventory_changed

var player: CharacterBody3D
var personal_slots: Array[Dictionary] = []
var active_slot: int = 0
var worn_backpack: LootContainer = null
var inventory_ui: InventoryUI = null
var hotbar_ui: HotbarUI = null


func _ready() -> void:
	add_to_group("player_inventory")

	personal_slots.clear()
	for i in range(MAX_PERSONAL_SLOTS):
		personal_slots.append({})

	player = _find_player()
	if player == null:
		push_error("PlayerInventory: игрок не найден")
		return
	if not player.is_in_group("player"):
		player.add_to_group("player")
	_create_inventory_ui()
	_create_hotbar()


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


func _create_inventory_ui() -> void:
	var existing_ui := get_tree().get_first_node_in_group("inventory_ui")
	if existing_ui is InventoryUI:
		inventory_ui = existing_ui
		inventory_ui.toggle_key = inventory_key
		return

	inventory_ui = InventoryUI.new()
	inventory_ui.name = "InventoryUI"
	inventory_ui.toggle_key = inventory_key
	inventory_ui.add_to_group("inventory_ui")

	var root := get_tree().current_scene
	if root == null:
		root = self
	root.add_child.call_deferred(inventory_ui)


func _create_hotbar() -> void:
	var existing_hb := get_tree().get_first_node_in_group("hotbar_ui")
	if existing_hb is HotbarUI:
		hotbar_ui = existing_hb
		return

	hotbar_ui = HotbarUI.new()
	hotbar_ui.name = "HotbarUI"
	hotbar_ui.add_to_group("hotbar_ui")

	var root := get_tree().current_scene
	if root == null:
		root = self
	root.add_child.call_deferred(hotbar_ui)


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
			_drop_action()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_1:
			if not _is_player_busy():
				set_active_slot(0)
		elif event.keycode == KEY_2:
			if not _is_player_busy():
				set_active_slot(1)
		elif event.keycode == KEY_3:
			if not _is_player_busy():
				set_active_slot(2)
		elif event.keycode == KEY_4:
			if not _is_player_busy():
				set_active_slot(3)

	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			if not _is_player_busy():
				set_active_slot((active_slot - 1 + MAX_PERSONAL_SLOTS) % MAX_PERSONAL_SLOTS)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if not _is_player_busy():
				set_active_slot((active_slot + 1) % MAX_PERSONAL_SLOTS)


func _is_player_busy() -> bool:
	if get_tree().paused:
		return true
	if inventory_ui != null and is_instance_valid(inventory_ui) and inventory_ui.is_open():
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


func set_active_slot(i: int) -> void:
	if i < 0 or i >= MAX_PERSONAL_SLOTS:
		return
	if active_slot == i:
		return
	active_slot = i
	inventory_changed.emit()


func get_active_item() -> Dictionary:
	if active_slot < 0 or active_slot >= personal_slots.size():
		return {}
	return personal_slots[active_slot]


func is_active_slot_empty() -> bool:
	return get_active_item().is_empty()


# =========================================================
# ВЗАИМОДЕЙСТВИЕ СТРОГО ПО РЕЙКАСТУ
# =========================================================

func _get_aimed_target() -> Node:
	if player == null:
		return null

	var origin: Vector3
	var dir: Vector3
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		origin = cam.global_position
		dir = -cam.global_transform.basis.z
	else:
		origin = player.global_position + Vector3(0, 1.5, 0)
		dir = -player.global_transform.basis.z

	var world := player.get_world_3d()
	if world == null:
		return null
	var space := world.direct_space_state
	if space == null:
		return null

	var end_point := origin + dir * interact_max_distance
	var query := PhysicsRayQueryParameters3D.create(origin, end_point)
	query.collide_with_areas = true
	query.collide_with_bodies = true
	if player is CollisionObject3D:
		query.exclude = [player.get_rid()]

	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return null

	var hit_pos: Vector3 = hit.get("position", origin)
	if origin.distance_to(hit_pos) > interact_max_distance + 0.001:
		return null

	var col = hit.get("collider")
	if not (col is Node):
		return null

	var cur: Node = col as Node
	while cur != null:
		if cur is Trader or cur is LootContainer or cur is LootItem:
			return cur
		cur = cur.get_parent()
	return null


func _interact() -> void:
	var target := _get_aimed_target()
	if target == null:
		print("Рядом ничего нет (наведи прицел на предмет)")
		return

	if target is Trader:
		var trader := target as Trader
		if worn_backpack != null:
			trader.sell(worn_backpack)
			return
		var crate := trader.get_node_or_null("DepositCrate") as LootContainer
		if crate != null and crate.items.size() > 0:
			trader.sell(crate)
			return
		print("Торговец ждёт хабар (надень рюкзак или положи в ящик)")
		return

	if target is LootItem:
		var loot := target as LootItem
		if not is_active_slot_empty():
			print("Активный слот занят — переключись на пустой (1-4)")
			return
		var data: Dictionary = loot.get_item_data()
		personal_slots[active_slot] = data
		loot.pick_up()
		print("Поднял в слот ", active_slot + 1, ": ", data.get("name", "?"))
		inventory_changed.emit()
		return

	if target is LootContainer:
		var container := target as LootContainer
		if container.is_portable:
			if not is_active_slot_empty():
				var active_item: Dictionary = get_active_item()
				if container.add_item(active_item):
					personal_slots[active_slot] = {}
					print("Положил в рюкзак из слота ", active_slot + 1, ": ", active_item.get("name", "?"))
					inventory_changed.emit()
				else:
					print("Рюкзак полон")
				return

			if worn_backpack == null:
				_wear_backpack(container)
			else:
				print("Уже надет другой рюкзак")
			return
		else:
			_transfer_slots_to_container(container)
			var owner_trader := container.get_parent() as Trader
			if owner_trader == null:
				owner_trader = _find_trader_near(container.global_position)
			if owner_trader != null:
				if container.items.size() > 0:
					owner_trader.sell(container)
				else:
					print("Нечего продавать")
			return


func _find_trader_near(pos: Vector3) -> Trader:
	var best: Trader = null
	var best_dist := INF
	for t in get_tree().get_nodes_in_group("trader"):
		if t is Trader:
			var d: float = t.global_position.distance_squared_to(pos)
			if d < best_dist and d < 25.0:
				best_dist = d
				best = t
	return best


func _transfer_slots_to_container(container: LootContainer) -> int:
	var moved := 0

	for i in range(MAX_PERSONAL_SLOTS):
		if personal_slots[i].is_empty():
			continue
		var item: Dictionary = personal_slots[i]
		if container.add_item(item):
			personal_slots[i] = {}
			moved += 1

	if not container.is_portable and worn_backpack != null and worn_backpack != container:
		for i in range(worn_backpack.items.size() - 1, -1, -1):
			var bp_item: Dictionary = worn_backpack.items[i]
			if container.add_item(bp_item):
				worn_backpack.current_weight -= float(bp_item.get("weight", 0.0))
				worn_backpack.items.remove_at(i)
				moved += 1
			else:
				break
		worn_backpack._update_label()

	if moved > 0:
		print("Переложил предметов: ", moved)
		inventory_changed.emit()
	else:
		print("Контейнер полон")
	return moved


func _wear_backpack(container: LootContainer) -> void:
	worn_backpack = container
	container.set_worn(true)
	print("Надел рюкзак: ", container.container_name)
	inventory_changed.emit()


func _drop_action() -> void:
	if not is_active_slot_empty():
		drop_item_from_slot(active_slot)
		return
	if worn_backpack != null:
		_drop_backpack()
		return
	print("Нечего выбросить/снять")


func _drop_backpack() -> void:
	if worn_backpack == null:
		return
	var forward: Vector3 = -player.global_transform.basis.z
	var pos: Vector3 = player.global_position + forward * 1.5
	pos.y = player.global_position.y + 0.5
	worn_backpack.set_worn(false)
	worn_backpack.global_position = pos
	print("Снял рюкзак: ", worn_backpack.container_name)
	worn_backpack = null
	inventory_changed.emit()


func drop_item_from_slot(index: int) -> void:
	if index < 0 or index >= personal_slots.size():
		return
	if personal_slots[index].is_empty():
		return
	var data: Dictionary = personal_slots[index]
	personal_slots[index] = {}
	_spawn_dropped_item(data)
	print("Выбросил из слота ", index + 1, ": ", data.get("name", "?"))
	inventory_changed.emit()


func drop_item_from_backpack(index: int) -> void:
	if worn_backpack == null:
		return
	if index < 0 or index >= worn_backpack.items.size():
		return
	var data: Dictionary = worn_backpack.items[index]
	worn_backpack.items.remove_at(index)
	worn_backpack.current_weight -= float(data.get("weight", 0.0))
	if worn_backpack.current_weight < 0.0:
		worn_backpack.current_weight = 0.0
	worn_backpack._update_label()
	_spawn_dropped_item(data)
	print("Выбросил из рюкзака: ", data.get("name", "?"))
	inventory_changed.emit()


func move_slot_to_backpack(index: int) -> void:
	if worn_backpack == null:
		print("Нет рюкзака")
		return
	if index < 0 or index >= personal_slots.size():
		return
	if personal_slots[index].is_empty():
		return
	var data: Dictionary = personal_slots[index]
	if worn_backpack.add_item(data):
		personal_slots[index] = {}
		print("Переложил в рюкзак: ", data.get("name", "?"))
		inventory_changed.emit()
	else:
		print("Рюкзак полон")


func move_backpack_to_slot(index: int) -> void:
	if worn_backpack == null:
		return
	if index < 0 or index >= worn_backpack.items.size():
		return
	if not personal_slots[active_slot].is_empty():
		print("Активный слот занят — переключись на пустой (1-4)")
		return
	var data: Dictionary = worn_backpack.items[index]
	worn_backpack.items.remove_at(index)
	worn_backpack.current_weight -= float(data.get("weight", 0.0))
	if worn_backpack.current_weight < 0.0:
		worn_backpack.current_weight = 0.0
	worn_backpack._update_label()
	personal_slots[active_slot] = data
	print("Взял из рюкзака: ", data.get("name", "?"), " → слот ", active_slot + 1)
	inventory_changed.emit()


func _spawn_dropped_item(data: Dictionary) -> void:
	if player == null:
		return
	var item := LootItem.new()
	item.item_name = str(data.get("name", "Предмет"))
	item.weight = float(data.get("weight", 1.0))
	item.value = int(data.get("value", 10))

	var parent: Node = player.get_parent()
	if parent == null:
		parent = get_tree().current_scene
	if parent == null:
		return

	parent.add_child(item)
	var forward := -player.global_transform.basis.z
	var pos := player.global_position + forward * 1.4 + Vector3(0, 0.4, 0)
	item.global_position = pos
