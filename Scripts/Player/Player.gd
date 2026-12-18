extends CharacterBody3D

@export var gravity: float = 12.0

var is_paused := false
var is_dancing := false
var is_dead := false
var is_cursor_visible := false
var on_ladder := false
var is_inventory_open := false
var backpack_equipped := false

@export var climb_speed: float = 4.0
@export var max_weight: float = 40.0
@export var pickup_radius: float = 3.0

@export var inventory_prefab: PackedScene
@export var slot_prefab: PackedScene

var money: int = 0

# Ровно 4 слота, без стаков
var hotbar_items: Array = [null, null, null, null]
var backpack_items: Array = []

var hotbar_panels: Array = []

var _inventory_root: Node = null
var _inv_main_title: Label = null
var _inv_left_container: Node = null
var _inv_left_title: Label = null
var _inv_right_title: Label = null
var _inv_right_vbox: Node = null
var _inv_right_hint: Label = null

var _pickup_prompt: Label = null
var _nearest_loot: Node3D = null
var _nearest_container: Node3D = null

const SLOT_MIN_SIZE := Vector2(110.0, 78.0)

@onready var ladder_detector: Area3D = $LadderDetector
@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var visuals: Node3D = get_node_or_null("теркель")
@onready var dance_music: AudioStreamPlayer3D = find_child("DanceMusic", true, false) as AudioStreamPlayer3D

@onready var movement_comp: Node = $Components/MovementComponent
@onready var jump_comp: Node = $Components/JumpComponent
@onready var camera_comp: Node = $Components/CameraComponent
@onready var dance_orbit_comp: Node = $Components/DanceOrbitComponent
@onready var animation_comp: Node = $Components/AnimationComponent
@onready var crouch_comp: Node = $Components/CrouchComponent

var pause_menu_scene: PackedScene = preload("res://UI/PauseMenu.tscn")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

	if visuals:
		visuals.visible = false

	if dance_music:
		dance_music.finished.connect(_on_music_finished)

	if ladder_detector:
		ladder_detector.body_entered.connect(_on_ladder_detector_body_entered)
		ladder_detector.body_exited.connect(_on_ladder_detector_body_exited)

	if inventory_prefab == null and ResourceLoader.exists("res://UI/InventoryUI.tscn"):
		var inv_res: Resource = load("res://UI/InventoryUI.tscn")
		if inv_res is PackedScene:
			inventory_prefab = inv_res as PackedScene

	if slot_prefab == null and ResourceLoader.exists("res://UI/Slot.tscn"):
		var slot_res: Resource = load("res://UI/Slot.tscn")
		if slot_res is PackedScene:
			slot_prefab = slot_res as PackedScene

	_build_hotbar()
	_build_pickup_prompt()


func _on_music_finished() -> void:
	if dance_music:
		dance_music.play()


func _process(_delta: float) -> void:
	_update_pickup_prompt()


func _physics_process(delta: float) -> void:
	if is_dead or is_cursor_visible or is_paused or is_inventory_open:
		return

	if on_ladder:
		velocity.y = Input.get_axis("move_backward", "move_forward") * climb_speed
	else:
		if not is_on_floor():
			velocity += Vector3.DOWN * gravity * delta

	var speed_mult := 1.0
	var crouch_factor := 1.0

	if crouch_comp:
		crouch_comp.update(delta)
		speed_mult = crouch_comp.get_speed_multiplier()
		crouch_factor = crouch_comp.get_crouch_factor()

	velocity = movement_comp.update(delta, is_dancing, speed_mult)
	velocity = jump_comp.update(delta, is_on_floor(), velocity, gravity)

	move_and_slide()

	if animation_comp:
		animation_comp.update(velocity, is_dancing, is_dead)

	if camera_comp:
		camera_comp.update(delta, is_cursor_visible, crouch_factor)

	if dance_orbit_comp:
		dance_orbit_comp.update(delta, is_dancing, is_cursor_visible)


func _unhandled_input(event: InputEvent) -> void:
	if InputMap.has_action("inventory") and event.is_action_pressed("inventory"):
		toggle_inventory()
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("ui_cancel"):
		if is_inventory_open:
			toggle_inventory()
		else:
			toggle_pause()
		get_viewport().set_input_as_handled()
		return

	if is_paused or is_inventory_open:
		return

	# E — подбор лута (или контейнер, если лута рядом нет)
	var interact_pressed: bool = false
	if InputMap.has_action("interact"):
		interact_pressed = event.is_action_pressed("interact")
	if not interact_pressed and event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo and (ke.keycode == KEY_E or ke.physical_keycode == KEY_E):
			interact_pressed = true

	if interact_pressed:
		try_pickup_loot()
		get_viewport().set_input_as_handled()
		return

	# F — взаимодействие с контейнером (надеть рюкзак / продать в ящик)
	var container_pressed: bool = false
	if event is InputEventKey:
		var kf: InputEventKey = event as InputEventKey
		if kf.pressed and not kf.echo and (kf.keycode == KEY_F or kf.physical_keycode == KEY_F):
			container_pressed = true

	if container_pressed:
		try_interact_container()
		get_viewport().set_input_as_handled()
		return

	if event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if camera_comp:
			camera_comp.on_mouse_motion(mm, is_cursor_visible)
		if dance_orbit_comp:
			dance_orbit_comp.on_mouse_motion(mm, is_dancing, is_cursor_visible)

	if event.is_action_pressed("jump"):
		if jump_comp:
			jump_comp.on_jump_pressed()
	if event.is_action_released("jump"):
		if jump_comp:
			jump_comp.on_jump_released()

	if event.is_action_pressed("crouch"):
		if crouch_comp:
			crouch_comp.set_crouching(true)
	if event.is_action_released("crouch"):
		if crouch_comp:
			crouch_comp.set_crouching(false)

	if event.is_action_pressed("test"):
		if camera_comp:
			if camera_comp.active_camera == camera_comp.death_camera:
				camera_comp.switch_camera(camera_comp.fpv_camera)
				if visuals and not is_dancing:
					visuals.visible = false
			else:
				camera_comp.switch_camera(camera_comp.death_camera)
				if visuals:
					visuals.visible = true

	if event.is_action_pressed("dance"):
		toggle_dance()


# ============================================================
# ПАУЗА
# ============================================================

func toggle_pause() -> void:
	if is_inventory_open:
		toggle_inventory()

	is_paused = !is_paused
	get_tree().paused = is_paused

	if is_paused:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		var pm: Node = pause_menu_scene.instantiate()
		pm.name = "PauseMenuInstance"
		add_child(pm)
		if pm.has_signal("resume_requested"):
			pm.resume_requested.connect(toggle_pause)
		if pm.has_signal("quit_to_menu_requested"):
			pm.quit_to_menu_requested.connect(_on_quit_to_menu)
	else:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		if has_node("PauseMenuInstance"):
			get_node("PauseMenuInstance").queue_free()


func _on_quit_to_menu() -> void:
	get_tree().paused = false
	is_paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if has_node("PauseMenuInstance"):
		get_node("PauseMenuInstance").queue_free()
	get_tree().change_scene_to_file("res://UI/Menu.tscn")


# ============================================================
# ВЗАИМОДЕЙСТВИЕ: ЛУТ И КОНТЕЙНЕРЫ
# ============================================================

func _build_pickup_prompt() -> void:
	var canvas := CanvasLayer.new()
	canvas.name = "PickupPromptCanvas"
	canvas.layer = 5
	add_child(canvas)

	_pickup_prompt = Label.new()
	_pickup_prompt.name = "PickupPrompt"
	_pickup_prompt.visible = false
	_pickup_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pickup_prompt.anchor_left = 0.0
	_pickup_prompt.anchor_right = 1.0
	_pickup_prompt.anchor_top = 1.0
	_pickup_prompt.anchor_bottom = 1.0
	_pickup_prompt.offset_left = 0.0
	_pickup_prompt.offset_right = 0.0
	_pickup_prompt.offset_top = -150.0
	_pickup_prompt.offset_bottom = -115.0
	_pickup_prompt.add_theme_font_size_override("font_size", 18)
	canvas.add_child(_pickup_prompt)


func _find_nearest_in_group(group_name: String) -> Node3D:
	var nodes: Array[Node] = get_tree().get_nodes_in_group(group_name)
	if nodes.is_empty():
		return null

	var origin: Vector3 = global_position + Vector3(0.0, 1.0, 0.0)
	var max_dist_sq: float = pickup_radius * pickup_radius
	var closest: Node3D = null
	var closest_d2: float = max_dist_sq

	for n: Node in nodes:
		if not is_instance_valid(n):
			continue
		if n is Node3D:
			var n3d: Node3D = n as Node3D
			if n3d.is_queued_for_deletion():
				continue
			var d2: float = origin.distance_squared_to(n3d.global_position)
			if d2 < closest_d2:
				closest_d2 = d2
				closest = n3d

	return closest


func _update_pickup_prompt() -> void:
	if _pickup_prompt == null:
		return

	if is_dead or is_paused or is_inventory_open:
		_pickup_prompt.visible = false
		_nearest_loot = null
		_nearest_container = null
		return

	_nearest_loot = _find_nearest_in_group("loot")
	_nearest_container = _find_nearest_in_group("container")

	if _nearest_loot == null and _nearest_container == null:
		_pickup_prompt.visible = false
		return

	var parts: Array[String] = []

	if _nearest_loot != null:
		var item_name: String = "Предмет"
		var raw_data: Variant = _nearest_loot.get_meta("loot_data", null)
		if raw_data is Dictionary:
			var d: Dictionary = raw_data as Dictionary
			item_name = str(d.get("name", "Предмет"))
		parts.append("[E] Подобрать: %s" % item_name)

	if _nearest_container != null:
		var c_name: String = "Контейнер"
		var is_portable: bool = false
		var cap: float = 0.0

		var cdata_raw: Variant = _nearest_container.get_meta("container_data", null)
		if cdata_raw is Dictionary:
			var cd: Dictionary = cdata_raw as Dictionary
			c_name = str(cd.get("name", "Контейнер"))
			is_portable = bool(cd.get("is_portable", false))
			cap = float(cd.get("capacity_weight", 0.0))

		if is_portable:
			parts.append("[F] Надеть %s (%.1f кг)" % [c_name, cap])
		else:
			parts.append("[F] %s (продать рюкзак)" % c_name)

	_pickup_prompt.text = "   |   ".join(parts)
	_pickup_prompt.visible = true


func try_pickup_loot() -> void:
	if is_dead or is_paused or is_inventory_open:
		return

	var target: Node3D = _nearest_loot
	if target == null or not is_instance_valid(target):
		target = _find_nearest_in_group("loot")

	if target != null:
		var raw_data: Variant = target.get_meta("loot_data", null)
		var item_dict: Dictionary = {"name": "Предмет", "weight": 1.0, "value": 0}
		if raw_data is Dictionary:
			item_dict = (raw_data as Dictionary).duplicate()

		if _add_item_to_inventory(item_dict):
			target.queue_free()
			_nearest_loot = null
			_refresh_all_ui()
		return

	# Если лута нет — E может взаимодействовать с контейнером
	if _nearest_container != null and is_instance_valid(_nearest_container):
		_interact_container(_nearest_container)


func try_interact_container() -> void:
	if is_dead or is_paused or is_inventory_open:
		return

	var container: Node3D = _nearest_container
	if container == null or not is_instance_valid(container):
		container = _find_nearest_in_group("container")

	if container == null:
		return

	_interact_container(container)


func _interact_container(container: Node3D) -> void:
	var c_name: String = "Контейнер"
	var is_portable: bool = false
	var cap: float = 0.0

	var cdata_raw: Variant = container.get_meta("container_data", null)
	if cdata_raw is Dictionary:
		var cd: Dictionary = cdata_raw as Dictionary
		c_name = str(cd.get("name", "Контейнер"))
		is_portable = bool(cd.get("is_portable", false))
		cap = float(cd.get("capacity_weight", 0.0))

	if is_portable:
		backpack_equipped = true
		if cap > 0.0:
			max_weight = cap
		container.queue_free()
		_nearest_container = null
		_refresh_all_ui()
		print("Надет рюкзак: %s (лимит %.1f кг)" % [c_name, max_weight])
	else:
		# Стационарный ящик = точка продажи содержимого рюкзака
		if backpack_equipped and not backpack_items.is_empty():
			var sold_sum: int = 0
			for it: Variant in backpack_items:
				sold_sum += _item_value(it)
			backpack_items.clear()
			money += sold_sum
			_refresh_all_ui()
			print("Продано из рюкзака на $%d. Всего денег: $%d" % [sold_sum, money])
		else:
			print("%s: нечего продавать (нет рюкзака или он пуст)" % c_name)


# ============================================================
# ИНВЕНТАРЬ (БЕЗ СТАКОВ, С СОХРАНЕНИЕМ VALUE/COLOR)
# ============================================================

func _add_item_to_inventory(item_dict: Dictionary) -> bool:
	var count_raw: Variant = item_dict.get("count", 1)
	var count: int = 1
	if count_raw != null:
		count = int(count_raw)
	if count < 1:
		count = 1

	var all_added: bool = true
	for _i in range(count):
		if not _add_single_item_to_inventory(item_dict):
			all_added = false
			break
	return all_added


func _add_single_item_to_inventory(source_dict: Dictionary) -> bool:
	var item_name: String = str(source_dict.get("name", "?"))
	var weight_one: float = float(source_dict.get("weight", 1.0))
	var value_one: int = int(source_dict.get("value", 0))

	var item_color: Color = Color(0.8, 0.8, 0.85)
	var col_raw: Variant = source_dict.get("color", null)
	if col_raw is Color:
		item_color = col_raw as Color

	var new_item: Dictionary = {
		"name": item_name,
		"weight": weight_one,
		"value": value_one,
		"color": item_color,
	}

	# 1. Первый свободный слот хотбара
	for i in range(hotbar_items.size()):
		if hotbar_items[i] == null:
			hotbar_items[i] = new_item
			return true

	# 2. В рюкзак — ТОЛЬКО если он реально надет
	if backpack_equipped:
		var total_w: float = _get_total_backpack_weight()
		if total_w + weight_one <= max_weight:
			backpack_items.append(new_item)
			return true
		else:
			print("Слишком тяжело: %.1f / %.1f кг" % [total_w + weight_one, max_weight])
			return false

	print("Нет места в хотбаре (рюкзак не надет или полон)")
	return false


# ============================================================
# ВЫБРАСЫВАНИЕ ПРЕДМЕТОВ В МИР
# ============================================================

func _drop_item_to_world(item_dict: Dictionary) -> void:
	if item_dict.is_empty():
		return

	var item_name: String = str(item_dict.get("name", "Предмет"))
	var weight_one: float = float(item_dict.get("weight", 1.0))
	var value_one: int = int(item_dict.get("value", 0))

	var item_color: Color = Color(0.8, 0.8, 0.85)
	var col_raw: Variant = item_dict.get("color", null)
	if col_raw is Color:
		item_color = col_raw as Color

	var node := Node3D.new()
	node.name = "DroppedLoot"
	var parent_node: Node = get_tree().current_scene
	if parent_node == null:
		parent_node = get_parent()
	parent_node.add_child(node)

	var fwd: Vector3 = -global_transform.basis.z
	if camera_comp and camera_comp.active_camera:
		fwd = -camera_comp.active_camera.global_transform.basis.z

	var drop_pos: Vector3 = global_position + Vector3(0.0, 0.2, 0.0) + fwd * 1.2
	drop_pos.y = global_position.y + 0.5
	node.global_position = drop_pos

	node.add_to_group("loot")
	node.set_meta("loot_data", {
		"name": item_name,
		"weight": weight_one,
		"value": value_one,
		"color": item_color,
	})

	var mesh_inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	var s: float = clampf(0.3 + weight_one * 0.08, 0.3, 0.9)
	box.size = Vector3(s, s, s)
	mesh_inst.mesh = box

	var mat := StandardMaterial3D.new()
	mat.albedo_color = item_color
	mat.emission_enabled = true
	mat.emission = item_color * 0.35
	mat.roughness = 0.6
	mesh_inst.material_override = mat

	mesh_inst.position = Vector3(0.0, s * 0.5, 0.0)
	node.add_child(mesh_inst)


# ============================================================
# ПРОДАЖА
# ============================================================

func _item_value(item: Variant) -> int:
	if item == null:
		return 0
	if item is Dictionary:
		var d: Dictionary = item as Dictionary
		return int(d.get("value", 0))
	return 0


func _sell_slot_item(side: String, index: int) -> void:
	var item: Variant = null

	if side == "hotbar":
		if index < 0 or index >= hotbar_items.size():
			return
		item = hotbar_items[index]
		if item == null:
			return
		hotbar_items[index] = null
	elif side == "backpack":
		if index < 0 or index >= backpack_items.size():
			return
		item = backpack_items[index]
		if item == null:
			return
		backpack_items.remove_at(index)
	else:
		return

	var val: int = _item_value(item)
	money += val
	print("Продано за $%d. Всего: $%d" % [val, money])
	_refresh_all_ui()


func _sell_all_backpack() -> void:
	if not backpack_equipped or backpack_items.is_empty():
		return
	var sum: int = 0
	for it: Variant in backpack_items:
		sum += _item_value(it)
	backpack_items.clear()
	money += sum
	print("Продано всё из рюкзака за $%d. Всего: $%d" % [sum, money])
	_refresh_all_ui()


# ============================================================
# ХОТБАР ВНИЗУ (4 СЛОТА)
# ============================================================

func _build_hotbar() -> void:
	if has_node("HotbarCanvas"):
		get_node("HotbarCanvas").queue_free()

	var canvas := CanvasLayer.new()
	canvas.name = "HotbarCanvas"
	canvas.layer = 10
	add_child(canvas)

	var container := HBoxContainer.new()
	container.name = "HotbarContainer"
	canvas.add_child(container)
	container.anchor_left = 0.0
	container.anchor_right = 1.0
	container.anchor_top = 1.0
	container.anchor_bottom = 1.0
	container.offset_left = 0.0
	container.offset_right = 0.0
	container.offset_top = -110.0
	container.offset_bottom = -20.0
	container.alignment = BoxContainer.ALIGNMENT_CENTER
	container.add_theme_constant_override("separation", 8)

	hotbar_panels.clear()
	for i in range(hotbar_items.size()):
		var slot: PanelContainer = _create_slot(i, "hotbar")
		slot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		slot.custom_minimum_size = Vector2(120.0, 84.0)
		container.add_child(slot)
		hotbar_panels.append(slot)

	_refresh_hotbar_ui()


# ============================================================
# ИНВЕНТАРЬ UI
# ============================================================

func toggle_inventory() -> void:
	if is_dead or is_cursor_visible or is_paused:
		return

	is_inventory_open = !is_inventory_open

	if is_inventory_open:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		_build_inventory_panel()
	else:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		_close_inventory_panel()
		if has_node("HotbarCanvas"):
			var hc: CanvasLayer = get_node("HotbarCanvas") as CanvasLayer
			hc.visible = true


func _close_inventory_panel() -> void:
	if has_node("InventoryCanvas"):
		get_node("InventoryCanvas").queue_free()
	_inventory_root = null
	_inv_main_title = null
	_inv_left_container = null
	_inv_left_title = null
	_inv_right_title = null
	_inv_right_vbox = null
	_inv_right_hint = null


func _build_inventory_panel() -> void:
	if has_node("InventoryCanvas"):
		get_node("InventoryCanvas").queue_free()

	var canvas := CanvasLayer.new()
	canvas.name = "InventoryCanvas"
	canvas.layer = 20
	add_child(canvas)

	if inventory_prefab != null:
		var inst: Node = inventory_prefab.instantiate()
		canvas.add_child(inst)
		_inventory_root = inst
		_setup_prefab_inventory(inst)
	else:
		_build_inventory_panel_fallback(canvas)

	_refresh_inventory_panel()


func _setup_prefab_inventory(root_node: Node) -> void:
	var main_title_path: String = "Root/_CenterContainer_70/_PanelContainer_71/_VBoxContainer_72/_Label_73"
	var left_path: String = "Root/_CenterContainer_70/_PanelContainer_71/_VBoxContainer_72/_HBoxContainer_74/_PanelContainer_81/_VBoxContainer_75/_ScrollContainer_79/_VBoxContainer_8"
	var left_title_path: String = "Root/_CenterContainer_70/_PanelContainer_71/_VBoxContainer_72/_HBoxContainer_74/_PanelContainer_81/_VBoxContainer_75/_Label_76"
	var right_title_path: String = "Root/_CenterContainer_70/_PanelContainer_71/_VBoxContainer_72/_HBoxContainer_74/_PanelContainer_88/_VBoxContainer_82/_Label_83"
	var right_vbox_path: String = "Root/_CenterContainer_70/_PanelContainer_71/_VBoxContainer_72/_HBoxContainer_74/_PanelContainer_88/_VBoxContainer_82/_ScrollContainer_86/_VBoxContainer_8"

	_inv_main_title = root_node.get_node_or_null(main_title_path) as Label
	_inv_left_container = root_node.get_node_or_null(left_path)
	_inv_left_title = root_node.get_node_or_null(left_title_path) as Label
	_inv_right_title = root_node.get_node_or_null(right_title_path) as Label
	_inv_right_vbox = root_node.get_node_or_null(right_vbox_path)

	var left_panel: Node = root_node.get_node_or_null("Root/_CenterContainer_70/_PanelContainer_71/_VBoxContainer_72/_HBoxContainer_74/_PanelContainer_81")
	var right_panel: Node = root_node.get_node_or_null("Root/_CenterContainer_70/_PanelContainer_71/_VBoxContainer_72/_HBoxContainer_74/_PanelContainer_88")
	if left_panel is Control:
		var lc: Control = left_panel as Control
		lc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lc.size_flags_stretch_ratio = 1.0
		lc.custom_minimum_size = Vector2(340.0, 0.0)
	if right_panel is Control:
		var rc: Control = right_panel as Control
		rc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rc.size_flags_stretch_ratio = 1.0
		rc.custom_minimum_size = Vector2(340.0, 0.0)

	if _inv_left_container == null:
		_inv_left_container = _find_left_container(root_node)
	if _inv_right_vbox == null:
		_inv_right_vbox = _find_right_vbox(root_node)

	if _inv_right_vbox != null:
		var hint_node: Node = _inv_right_vbox.get_node_or_null("_Label_125")
		if hint_node is Label:
			_inv_right_hint = hint_node as Label


func _find_left_container(root_node: Node) -> Node:
	var best: Node = null
	for c: Node in root_node.find_children("*", "VBoxContainer", true, false):
		if c.name == "_VBoxContainer_8" and c.get_node_or_null("_Label_125") == null:
			var cnt: int = 0
			for ch: Node in c.get_children():
				if ch is PanelContainer:
					cnt += 1
			if cnt >= 4:
				best = c
				break
	return best


func _find_right_vbox(root_node: Node) -> Node:
	for c: Node in root_node.find_children("*", "VBoxContainer", true, false):
		if c.get_node_or_null("_Label_125") != null:
			return c
	return null


func _build_inventory_panel_fallback(canvas: CanvasLayer) -> void:
	var panel := PanelContainer.new()
	panel.name = "InventoryPanel"
	canvas.add_child(panel)
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -480.0
	panel.offset_top = -280.0
	panel.offset_right = 480.0
	panel.offset_bottom = 280.0
	panel.custom_minimum_size = Vector2(960.0, 560.0)

	var main_vbox := VBoxContainer.new()
	panel.add_child(main_vbox)
	main_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_vbox.add_theme_constant_override("separation", 12)

	_inv_main_title = Label.new()
	_inv_main_title.text = "ИНВЕНТАРЬ"
	_inv_main_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_inv_main_title.add_theme_font_size_override("font_size", 24)
	main_vbox.add_child(_inv_main_title)

	var h_box := HBoxContainer.new()
	main_vbox.add_child(h_box)
	h_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	h_box.add_theme_constant_override("separation", 24)

	var left_vbox := VBoxContainer.new()
	h_box.add_child(left_vbox)
	left_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_vbox.size_flags_stretch_ratio = 1.0
	left_vbox.custom_minimum_size = Vector2(420.0, 0.0)

	_inv_left_title = Label.new()
	_inv_left_title.text = "Личные слоты (0/4)"
	_inv_left_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_inv_left_title.add_theme_font_size_override("font_size", 18)
	left_vbox.add_child(_inv_left_title)

	var hotbar_grid := GridContainer.new()
	hotbar_grid.columns = 4
	hotbar_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hotbar_grid.add_theme_constant_override("h_separation", 6)
	hotbar_grid.add_theme_constant_override("v_separation", 6)
	left_vbox.add_child(hotbar_grid)
	_inv_left_container = hotbar_grid

	var right_vbox := VBoxContainer.new()
	h_box.add_child(right_vbox)
	right_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vbox.size_flags_stretch_ratio = 1.0
	right_vbox.custom_minimum_size = Vector2(420.0, 0.0)

	_inv_right_title = Label.new()
	_inv_right_title.text = "Рюкзак не надет"
	_inv_right_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_inv_right_title.add_theme_font_size_override("font_size", 18)
	right_vbox.add_child(_inv_right_title)

	var list_vbox := VBoxContainer.new()
	list_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_vbox.add_theme_constant_override("separation", 4)
	right_vbox.add_child(list_vbox)
	_inv_right_vbox = list_vbox

	_inv_right_hint = Label.new()
	_inv_right_hint.text = "Подойди к рюкзаку и нажми [F], чтобы надеть."
	_inv_right_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_inv_right_hint.add_theme_font_size_override("font_size", 14)
	right_vbox.add_child(_inv_right_hint)


func _refresh_inventory_panel() -> void:
	if not is_inventory_open:
		return
	if _inv_main_title != null:
		_inv_main_title.text = "ИНВЕНТАРЬ   |   $%d" % money
	_refresh_left_slots()
	_refresh_backpack_list()


func _enforce_slot_layout(slot_node: Node) -> void:
	if slot_node is Control:
		var ctrl: Control = slot_node as Control
		ctrl.clip_contents = true
		if ctrl.custom_minimum_size.x < SLOT_MIN_SIZE.x:
			ctrl.custom_minimum_size.x = SLOT_MIN_SIZE.x
		if ctrl.custom_minimum_size.y < SLOT_MIN_SIZE.y:
			ctrl.custom_minimum_size.y = SLOT_MIN_SIZE.y

	var labels: Array[Node] = slot_node.find_children("*", "Label", true, false)
	for l_node: Node in labels:
		if l_node is Label:
			var lbl: Label = l_node as Label
			lbl.clip_text = true
			lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			lbl.custom_minimum_size = Vector2(0.0, 0.0)
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _refresh_left_slots() -> void:
	if _inv_left_container == null:
		return

	var left_slots: Array[Node] = []
	for ch: Node in _inv_left_container.get_children():
		if ch is PanelContainer or ch is Button:
			left_slots.append(ch)

	while left_slots.size() < hotbar_items.size():
		var ns: PanelContainer = _create_slot(left_slots.size(), "hotbar")
		if _inv_left_container is GridContainer:
			ns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_inv_left_container.add_child(ns)
		left_slots.append(ns)

	for i in range(hotbar_items.size()):
		if i >= left_slots.size():
			break
		var slot_node: Node = left_slots[i]
		_enforce_slot_layout(slot_node)
		if _inv_left_container is GridContainer and slot_node is Control:
			(slot_node as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_ensure_slot_connected(slot_node, "hotbar", i)
		_update_slot_visual(slot_node, hotbar_items[i])

	if _inv_left_title != null:
		var used: int = 0
		for it: Variant in hotbar_items:
			if it != null:
				used += 1
		_inv_left_title.text = "Личные слоты (%d/%d)" % [used, hotbar_items.size()]


func _clear_backpack_rows() -> void:
	if _inv_right_vbox == null:
		return
	for ch: Node in _inv_right_vbox.get_children():
		if ch.has_meta("bp_row") or ch.has_meta("bp_sell_all"):
			_inv_right_vbox.remove_child(ch)
			ch.queue_free()


func _refresh_backpack_list() -> void:
	if _inv_right_vbox == null:
		return

	_clear_backpack_rows()

	if not backpack_equipped:
		if _inv_right_title != null:
			_inv_right_title.text = "Рюкзак не надет"
		if _inv_right_hint != null:
			_inv_right_hint.visible = true
			_inv_right_hint.text = "Подойди к рюкзаку и нажми [F], чтобы надеть. ПКМ — выкинуть, Shift+ПКМ — продать."
		return

	var total_weight: float = _get_total_backpack_weight()
	if _inv_right_title != null:
		_inv_right_title.text = "Рюкзак (%.1f / %.1f кг)" % [total_weight, max_weight]
	if _inv_right_hint != null:
		_inv_right_hint.visible = true
		_inv_right_hint.text = "ЛКМ — в слот | ПКМ — выкинуть | Shift+ПКМ — продать"

	for i in range(backpack_items.size()):
		var item: Variant = backpack_items[i]
		if item == null:
			continue

		var item_name: String = "?"
		if item is Dictionary:
			var d: Dictionary = item as Dictionary
			item_name = str(d.get("name", "?"))

		var w: float = _item_weight(item)
		var val: int = _item_value(item)
		var text_line: String = "%s — %.1f кг" % [item_name, w]

		var row := HBoxContainer.new()
		row.name = "BackpackRow_%d" % i
		row.set_meta("bp_row", true)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 6)
		_inv_right_vbox.add_child(row)

		var btn := Button.new()
		btn.flat = true
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.clip_text = true
		btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		btn.custom_minimum_size = Vector2(0.0, 32.0)
		btn.text = text_line
		btn.set_meta("bp_index", i)
		btn.pressed.connect(_on_backpack_row_pressed.bind(i))
		btn.gui_input.connect(_on_backpack_row_gui_input.bind(i))
		row.add_child(btn)

		var sell_btn := Button.new()
		sell_btn.text = "Продать $%d" % val
		sell_btn.custom_minimum_size = Vector2(110.0, 32.0)
		sell_btn.pressed.connect(_on_backpack_row_sell.bind(i))
		row.add_child(sell_btn)

	# Кнопка «Продать всё» внизу рюкзака
	if not backpack_items.is_empty():
		var sell_all_btn := Button.new()
		sell_all_btn.name = "SellAllButton"
		sell_all_btn.text = "Продать всё из рюкзака"
		sell_all_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sell_all_btn.custom_minimum_size = Vector2(0.0, 32.0)
		sell_all_btn.set_meta("bp_sell_all", true)
		sell_all_btn.pressed.connect(_sell_all_backpack)
		_inv_right_vbox.add_child(sell_all_btn)


func _on_backpack_row_pressed(index: int) -> void:
	_move_backpack_item_to_hotbar(index)


func _on_backpack_row_sell(index: int) -> void:
	_sell_slot_item("backpack", index)


func _on_backpack_row_gui_input(event: InputEvent, index: int) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.shift_pressed:
				_sell_slot_item("backpack", index)
			else:
				_drop_item("backpack", index)


func _move_backpack_item_to_hotbar(index: int) -> void:
	if index < 0 or index >= backpack_items.size():
		return
	var item: Variant = backpack_items[index]
	if item == null:
		return

	for j in range(hotbar_items.size()):
		if hotbar_items[j] == null:
			hotbar_items[j] = item
			backpack_items.remove_at(index)
			_refresh_all_ui()
			return


func _drop_backpack_item(index: int) -> void:
	_drop_item("backpack", index)


# ============================================================
# ПЕРЕКЛАДЫВАНИЕ И КЛИКИ ПО СЛОТАМ
# ============================================================

func _ensure_slot_connected(slot_node: Node, side: String, index: int) -> void:
	slot_node.set_meta("side", side)
	slot_node.set_meta("index", index)
	if slot_node is Control:
		var ctrl: Control = slot_node as Control
		ctrl.mouse_filter = Control.MOUSE_FILTER_STOP
		if not slot_node.has_meta("slot_connected"):
			slot_node.set_meta("slot_connected", true)
			if not ctrl.gui_input.is_connected(_on_prefab_slot_gui_input):
				ctrl.gui_input.connect(_on_prefab_slot_gui_input.bind(side, index))


func _on_prefab_slot_gui_input(event: InputEvent, side: String, index: int) -> void:
	if not is_inventory_open:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if not mb.pressed:
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_move_item(side, index)
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.shift_pressed:
				_sell_slot_item(side, index)
			else:
				_drop_item(side, index)


func _on_slot_gui_input(event: InputEvent, slot: PanelContainer) -> void:
	if not is_inventory_open:
		return

	var side_raw: Variant = slot.get_meta("side")
	var index_raw: Variant = slot.get_meta("index")
	var side: String = str(side_raw)
	var index: int = int(index_raw)

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if not mb.pressed:
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_move_item(side, index)
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.shift_pressed:
				_sell_slot_item(side, index)
			else:
				_drop_item(side, index)


func _move_item(side: String, index: int) -> void:
	if side == "backpack":
		_move_backpack_item_to_hotbar(index)
		return

	if side != "hotbar":
		return

	if index < 0 or index >= hotbar_items.size():
		return

	var item: Variant = hotbar_items[index]
	if item == null:
		_refresh_all_ui()
		return

	if not backpack_equipped:
		_refresh_all_ui()
		return

	var new_weight: float = _get_total_backpack_weight() + _item_weight(item)
	if new_weight > max_weight:
		print("Слишком тяжело: %.1f / %.1f кг" % [new_weight, max_weight])
		_refresh_all_ui()
		return

	hotbar_items[index] = null
	backpack_items.append(item)
	_refresh_all_ui()


func _drop_item(side: String, index: int) -> void:
	var item: Variant = null

	if side == "hotbar":
		if index < 0 or index >= hotbar_items.size():
			return
		item = hotbar_items[index]
		if item == null:
			return
		hotbar_items[index] = null
	elif side == "backpack":
		if index < 0 or index >= backpack_items.size():
			return
		item = backpack_items[index]
		if item == null:
			return
		backpack_items.remove_at(index)
	else:
		return

	if item is Dictionary:
		var d: Dictionary = item as Dictionary
		_drop_item_to_world(d)

	_refresh_all_ui()


# ============================================================
# ВЕС И ФОРМАТ
# ============================================================

func _item_weight(item: Variant) -> float:
	if item == null:
		return 0.0
	if item is Dictionary:
		var d: Dictionary = item as Dictionary
		return float(d.get("weight", 1.0))
	return 1.0


func _get_total_backpack_weight() -> float:
	var total: float = 0.0
	for it: Variant in backpack_items:
		total += _item_weight(it)
	return total


func _format_item(item: Variant) -> String:
	if item == null:
		return "— пусто —"
	if item is Dictionary:
		var d: Dictionary = item as Dictionary
		return str(d.get("name", "?"))
	return str(item)


# ============================================================
# ОБНОВЛЕНИЕ UI
# ============================================================

func _refresh_all_ui() -> void:
	_refresh_hotbar_ui()
	_refresh_inventory_panel()


func _refresh_hotbar_ui() -> void:
	if has_node("HotbarCanvas"):
		var canvas: Node = get_node("HotbarCanvas")
		var container: Node = canvas.get_node_or_null("HotbarContainer")
		if container != null:
			for i in range(hotbar_items.size()):
				if i < container.get_child_count():
					var slot_node: Node = container.get_child(i)
					_update_slot_visual(slot_node, hotbar_items[i])


func _update_slot_visual(slot_node: Node, item: Variant) -> void:
	_enforce_slot_layout(slot_node)

	var name_label: Label = slot_node.find_child("NameLabel", true, false) as Label
	var count_label: Label = slot_node.find_child("CountLabel", true, false) as Label

	if name_label != null and count_label != null:
		if item == null:
			name_label.text = ""
			count_label.text = "∅"
		else:
			name_label.text = _format_item(item)
			count_label.text = "%.1f кг" % _item_weight(item)
		return

	var labels: Array[Node] = slot_node.find_children("*", "Label", true, false)
	if labels.size() > 0 and labels[0] is Label:
		var idx_raw: Variant = slot_node.get_meta("index", 0)
		var idx: int = int(idx_raw)
		var side_str: String = "hotbar"
		if slot_node.has_meta("side"):
			side_str = str(slot_node.get_meta("side"))
		if side_str == "hotbar":
			(labels[0] as Label).text = "%d. %s" % [idx + 1, _format_item(item)]
		else:
			(labels[0] as Label).text = _format_item(item)


# ============================================================
# СОЗДАНИЕ СЛОТА
# ============================================================

func _create_slot(index: int, side: String) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = SLOT_MIN_SIZE
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	panel.clip_contents = true
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.name = "Slot_%s_%d" % [side, index]
	panel.set_meta("side", side)
	panel.set_meta("index", index)
	panel.set_meta("slot_connected", true)
	panel.gui_input.connect(_on_slot_gui_input.bind(panel))

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(vbox)

	var name_label := Label.new()
	name_label.name = "NameLabel"
	name_label.text = ""
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.custom_minimum_size = Vector2(0.0, 0.0)
	vbox.add_child(name_label)

	var count_label := Label.new()
	count_label.name = "CountLabel"
	count_label.text = "∅"
	count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	count_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	count_label.clip_text = true
	count_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	count_label.custom_minimum_size = Vector2(0.0, 0.0)
	vbox.add_child(count_label)

	return panel


# ============================================================
# ТЕСТОВЫЕ МЕТОДЫ / ПРОЧЕЕ
# ============================================================

func add_test_item_to_hotbar(item_name: String, count: int = 1, weight: float = 1.0, value: int = 10) -> void:
	for _i in range(count):
		var added: bool = _add_single_item_to_inventory({
			"name": item_name,
			"weight": weight,
			"value": value,
			"color": Color(0.8, 0.8, 0.85),
		})
		if not added:
			print("Не удалось добавить предмет!")
			break
	_refresh_all_ui()


func add_test_item_to_backpack(item_name: String, count: int = 1, weight: float = 1.0, value: int = 10) -> void:
	if not backpack_equipped:
		print("Рюкзак не надет!")
		return
	for _i in range(count):
		if _get_total_backpack_weight() + weight > max_weight:
			print("Слишком тяжело для рюкзака!")
			break
		backpack_items.append({
			"name": item_name,
			"weight": weight,
			"value": value,
			"color": Color(0.8, 0.8, 0.85),
		})
	_refresh_all_ui()


func set_backpack_equipped(equipped: bool) -> void:
	backpack_equipped = equipped
	_refresh_all_ui()


func toggle_dance() -> void:
	if is_dead or is_cursor_visible:
		return
	is_dancing = !is_dancing

	if is_dancing:
		if visuals:
			visuals.visible = true
		if camera_comp and camera_comp.dance_camera:
			camera_comp.switch_camera(camera_comp.dance_camera)
		if animation_comp:
			animation_comp.play_animation("Dance")
		if dance_music:
			dance_music.play()
	else:
		if visuals:
			visuals.visible = false
		if camera_comp and camera_comp.fpv_camera:
			camera_comp.switch_camera(camera_comp.fpv_camera)
		if animation_comp:
			animation_comp.play_animation("Idle")
		if dance_orbit_comp:
			dance_orbit_comp.reset()
		if dance_music:
			dance_music.stop()


func die() -> void:
	if is_dead:
		return
	is_dead = true
	is_dancing = false
	if visuals:
		visuals.visible = true
	if camera_comp and camera_comp.death_camera:
		camera_comp.switch_camera(camera_comp.death_camera)
	if collision_shape:
		collision_shape.disabled = true
	if animation_comp:
		animation_comp.play_animation("Death")


func _on_ladder_detector_body_entered(body: Node) -> void:
	if body.is_in_group("ladder"):
		on_ladder = true


func _on_ladder_detector_body_exited(body: Node) -> void:
	if body.is_in_group("ladder"):
		on_ladder = false
