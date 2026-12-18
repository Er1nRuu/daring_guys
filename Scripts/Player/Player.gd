extends CharacterBody3D

@export var gravity: float = 12.0

var is_paused := false
var is_dancing := false
var is_dead := false
var is_cursor_visible := false
var on_ladder := false
var is_inventory_open := false

@export var climb_speed: float = 4.0
@export var max_weight: float = 40.0
@export var pickup_radius: float = 3.0
@export var interact_distance: float = 3.5

@export var inventory_prefab: PackedScene
@export var slot_prefab: PackedScene

var hotbar_items: Array = [null, null, null, null]
var active_slot: int = 0
var backpack_items: Array = []
var backpack_equipped := false
var backpack_max_weight: float = 40.0
var money: int = 0

var hotbar_panels: Array = []
var _pickup_prompt: Label = null
var _look_target: Node3D = null
var _toast: GameToast

## Если true — при смерти лут не засчитывается (используется таймером забега)
var lost_everything := false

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

	_toast = GameToast.new()
	_toast.name = "GameToast"
	add_child(_toast)

	if visuals:
		visuals.visible = false

	if dance_music:
		dance_music.finished.connect(_on_music_finished)

	if ladder_detector:
		ladder_detector.body_entered.connect(_on_ladder_detector_body_entered)
		ladder_detector.body_exited.connect(_on_ladder_detector_body_exited)

	_build_hotbar()
	_build_pickup_prompt()


func notify(text: String, accent: Color = Color(0.78, 0.85, 0.35)) -> void:
	if _toast:
		_toast.push(text, accent)


func _on_music_finished() -> void:
	if dance_music:
		dance_music.play()


func _process(_delta: float) -> void:
	if not is_paused and not is_inventory_open and not is_dead:
		if Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	_update_look_target()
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

	if has_node("/root/WeatherSystem"):
		speed_mult *= $"/root/WeatherSystem".get_speed_multiplier()

	if crouch_comp:
		crouch_comp.update(delta)
		speed_mult *= crouch_comp.get_speed_multiplier()
		crouch_factor = crouch_comp.get_crouch_factor()

	if movement_comp:
		velocity = movement_comp.update(delta, is_dancing, speed_mult)
	if jump_comp:
		velocity = jump_comp.update(delta, is_on_floor(), velocity, gravity)

	move_and_slide()

	if animation_comp:
		animation_comp.update(velocity, is_dancing, is_dead)
	if camera_comp:
		camera_comp.update(delta, is_cursor_visible, crouch_factor)
	if dance_orbit_comp:
		dance_orbit_comp.update(delta, is_dancing, is_cursor_visible)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if not is_paused and not is_inventory_open and not is_dead:
			var mm := event as InputEventMouseMotion
			if camera_comp:
				camera_comp.on_mouse_motion(mm, false)
			if dance_orbit_comp:
				dance_orbit_comp.on_mouse_motion(mm, is_dancing, false)
		return

	if event.is_action_pressed("inventory") or (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB):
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

	if event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			active_slot = (active_slot - 1 + 4) % 4
			_refresh_hotbar_ui()
			get_viewport().set_input_as_handled()
			return
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			active_slot = (active_slot + 1) % 4
			_refresh_hotbar_ui()
			get_viewport().set_input_as_handled()
			return

	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode >= KEY_1 and event.keycode <= KEY_4:
			active_slot = event.keycode - KEY_1
			_refresh_hotbar_ui()
			get_viewport().set_input_as_handled()
			return

	if event.is_action_pressed("interact"):
		try_interact()
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("jump") and jump_comp:
		jump_comp.on_jump_pressed()
	if event.is_action_released("jump") and jump_comp:
		jump_comp.on_jump_released()
	if event.is_action_pressed("crouch") and crouch_comp:
		crouch_comp.set_crouching(true)
	if event.is_action_released("crouch") and crouch_comp:
		crouch_comp.set_crouching(false)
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
	get_tree().change_scene_to_file("res://Scenes/MainMenu.tscn")


# ============================================================
# RAYCAST + ВЗАИМОДЕЙСТВИЕ
# ============================================================

func _get_camera() -> Camera3D:
	if camera_comp and camera_comp.active_camera:
		return camera_comp.active_camera
	return get_viewport().get_camera_3d()


func _update_look_target() -> void:
	_look_target = null
	if is_dead or is_paused or is_inventory_open:
		return
	var cam := _get_camera()
	if cam == null:
		return

	var space := get_world_3d().direct_space_state
	var origin := cam.global_position
	var end := origin + (-cam.global_transform.basis.z) * interact_distance
	var query := PhysicsRayQueryParameters3D.create(origin, end)
	query.collide_with_areas = true
	query.collide_with_bodies = true
	query.exclude = [self]

	var result := space.intersect_ray(query)
	if result.is_empty():
		return

	var collider = result.get("collider")
	if collider == null:
		return

	var node: Node = collider
	for i in range(8):
		if node == null:
			break
		if node.is_in_group("evacuation") or node is EvacuationPoint:
			_look_target = node as Node3D
			return
		if node.is_in_group("trader") or node is Trader:
			_look_target = node as Node3D
			return
		if node.has_meta("loot_data") or node.has_meta("container_data"):
			if node is Node3D:
				_look_target = node as Node3D
			return
		if node is LootContainer or node is LootItem:
			_look_target = node as Node3D
			return
		node = node.get_parent()


func _build_pickup_prompt() -> void:
	if has_node("PickupPromptCanvas"):
		get_node("PickupPromptCanvas").queue_free()
	var canvas := CanvasLayer.new()
	canvas.name = "PickupPromptCanvas"
	canvas.layer = 5
	add_child(canvas)
	_pickup_prompt = Label.new()
	_pickup_prompt.visible = false
	_pickup_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pickup_prompt.anchor_left = 0.0
	_pickup_prompt.anchor_right = 1.0
	_pickup_prompt.anchor_top = 1.0
	_pickup_prompt.anchor_bottom = 1.0
	_pickup_prompt.offset_top = -130.0
	_pickup_prompt.offset_bottom = -100.0
	_pickup_prompt.add_theme_font_size_override("font_size", 16)
	_pickup_prompt.add_theme_color_override("font_color", Color(0.9, 0.9, 0.75))
	canvas.add_child(_pickup_prompt)


func _update_pickup_prompt() -> void:
	if _pickup_prompt == null:
		return
	if is_dead or is_paused or is_inventory_open or _look_target == null:
		_pickup_prompt.visible = false
		return

	var text := ""
	if _look_target.is_in_group("evacuation") or _look_target is EvacuationPoint:
		text = "[E] Эвакуироваться"
	elif _look_target.is_in_group("trader") or _look_target is Trader:
		text = "[E] Сдать ящик торговцу"
	elif _look_target is LootContainer:
		var lc := _look_target as LootContainer
		if not lc.is_portable:
			text = "[E] Положить предмет в ящик"
		else:
			text = "[E] Надеть: %s" % lc.container_name
	elif _look_target.has_meta("container_data"):
		var d = _look_target.get_meta("container_data")
		if d is Dictionary:
			if bool(d.get("is_deposit", false)) or bool(d.get("is_sell_point", false)):
				text = "[E] Положить предмет в ящик"
			elif bool(d.get("is_portable", false)):
				text = "[E] Надеть рюкзак"
	elif _look_target is LootItem:
		text = "[E] Взять: %s" % (_look_target as LootItem).item_name
	elif _look_target.has_meta("loot_data"):
		var d = _look_target.get_meta("loot_data")
		if d is Dictionary:
			var n := str(d.get("name", "Предмет"))
			text = "[E] Надеть: %s" % n if str(d.get("type", "")) == "backpack" else "[E] Взять: %s" % n

	_pickup_prompt.text = text
	_pickup_prompt.visible = text != ""


func try_interact() -> void:
	if is_dead or is_paused or is_inventory_open:
		return
	_update_look_target()
	if _look_target == null or not is_instance_valid(_look_target):
		return

	if _look_target.is_in_group("evacuation") or _look_target is EvacuationPoint:
		_try_evacuate(_look_target)
		return

	if _look_target.is_in_group("trader") or _look_target is Trader:
		_sell_to_trader(_look_target)
		return

	if _look_target is LootContainer:
		var lc := _look_target as LootContainer
		if not lc.is_portable:
			_deposit_held_item(lc)
		else:
			_equip_backpack_from_container(lc)
		return

	if _look_target.has_meta("container_data"):
		var d = _look_target.get_meta("container_data")
		if d is Dictionary and (bool(d.get("is_deposit", false)) or bool(d.get("is_sell_point", false))):
			var lc2 := _find_loot_container(_look_target)
			if lc2:
				_deposit_held_item(lc2)
			return

	if _is_backpack(_look_target):
		_equip_backpack(_look_target)
		return

	if _look_target is LootItem:
		_pickup_loot_item(_look_target as LootItem)
		return

	if _look_target.has_meta("loot_data"):
		_pickup_item(_look_target)


func _try_evacuate(node: Node) -> void:
	var point := node as EvacuationPoint
	if point == null:
		if node.has_method("evacuate"):
			notify("Эвакуация...")
			node.call("evacuate", self)
		return

	if not point.can_evacuate(self):
		notify("Нельзя эвакуироваться", Color(0.9, 0.4, 0.35))
		return

	notify("Эвакуация...")
	point.evacuate(self)


func _is_backpack(node: Node3D) -> bool:
	if node == null:
		return false
	if node.has_meta("loot_data"):
		var d = node.get_meta("loot_data")
		if d is Dictionary and str(d.get("type", "")) == "backpack":
			return true
	if node.has_meta("container_data"):
		var d = node.get_meta("container_data")
		if d is Dictionary and bool(d.get("is_portable", false)):
			return true
	return false


func _sell_to_trader(node: Node) -> void:
	var trader := node as Trader
	if trader == null:
		return

	var deposit := trader.get_deposit()
	if deposit == null or deposit.items.is_empty():
		notify("Ящик пуст", Color(0.9, 0.4, 0.35))
		trader.sell_deposit()
		return

	var lines: Array[String] = []
	var agg: Dictionary = {}
	for item in deposit.items:
		var nm: String = str(item.get("name", "?"))
		var val: int = int(item.get("value", 0))
		if not agg.has(nm):
			agg[nm] = {"count": 0, "total": 0}
		agg[nm]["count"] += 1
		agg[nm]["total"] += val

	for nm in agg.keys():
		var info: Dictionary = agg[nm]
		lines.append("%s x%d — $%d" % [nm, info["count"], info["total"]])

	var total2: int = trader.sell_deposit()
	money += total2
	_refresh_all_ui()

	if _toast:
		_toast.push_sale(lines, total2)
	else:
		notify("Продано на $%d" % total2, Color(1.0, 0.85, 0.3))


func _deposit_held_item(container: LootContainer) -> void:
	var held = hotbar_items[active_slot]
	if held == null:
		notify("Нечего класть", Color(0.9, 0.4, 0.35))
		return
	if container.add_item(held):
		notify("В ящик: %s" % held.get("name", "?"))
		hotbar_items[active_slot] = null
		_refresh_all_ui()
	else:
		notify("Ящик полон", Color(0.9, 0.4, 0.35))


func _equip_backpack(node: Node3D) -> void:
	if backpack_equipped:
		notify("Рюкзак уже надет", Color(0.9, 0.4, 0.35))
		return
	var cap := 40.0
	if node.has_meta("loot_data"):
		var d = node.get_meta("loot_data")
		if d is Dictionary:
			cap = float(d.get("capacity_weight", 40.0))
	elif node.has_meta("container_data"):
		var d = node.get_meta("container_data")
		if d is Dictionary:
			cap = float(d.get("capacity_weight", 40.0))
	backpack_equipped = true
	backpack_max_weight = cap
	max_weight = cap
	node.queue_free()
	_look_target = null
	_refresh_all_ui()
	notify("Рюкзак надет (%.0f кг)" % max_weight)


func _equip_backpack_from_container(lc: LootContainer) -> void:
	if backpack_equipped:
		notify("Рюкзак уже надет", Color(0.9, 0.4, 0.35))
		return
	backpack_equipped = true
	backpack_max_weight = lc.capacity_weight
	max_weight = lc.capacity_weight
	for it in lc.items:
		backpack_items.append(it.duplicate(true))
	lc.queue_free()
	_look_target = null
	_refresh_all_ui()
	notify("Рюкзак надет (%.0f кг)" % max_weight)


func _pickup_item(node: Node3D) -> void:
	var raw = node.get_meta("loot_data", null)
	var item_dict: Dictionary = {"name": "Предмет", "weight": 1.0, "value": 0, "type": "item"}
	if raw is Dictionary:
		item_dict = (raw as Dictionary).duplicate()
	if str(item_dict.get("type", "")) == "backpack":
		_equip_backpack(node)
		return
	if hotbar_items[active_slot] != null:
		notify("Слот занят", Color(0.9, 0.4, 0.35))
		return
	hotbar_items[active_slot] = item_dict
	node.queue_free()
	_look_target = null
	_refresh_all_ui()
	notify("Взято: %s" % item_dict.get("name", "?"))


func _pickup_loot_item(li: LootItem) -> void:
	if hotbar_items[active_slot] != null:
		notify("Слот занят", Color(0.9, 0.4, 0.35))
		return
	hotbar_items[active_slot] = {
		"name": li.item_name,
		"weight": li.weight,
		"value": li.value,
		"type": "item",
		"color": li.get_item_color()
	}
	li.queue_free()
	_look_target = null
	_refresh_all_ui()
	notify("Взято: %s" % li.item_name)


func _find_loot_container(node: Node) -> LootContainer:
	if node is LootContainer:
		return node as LootContainer
	if node.get_parent() is LootContainer:
		return node.get_parent() as LootContainer
	for c in node.get_children():
		if c is LootContainer:
			return c as LootContainer
	return null


# ============================================================
# ХОТБАР
# ============================================================

func _build_hotbar() -> void:
	if has_node("HotbarCanvas"):
		get_node("HotbarCanvas").queue_free()
	var canvas := CanvasLayer.new()
	canvas.name = "HotbarCanvas"
	canvas.layer = 10
	add_child(canvas)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(root)
	var container := HBoxContainer.new()
	container.name = "HotbarContainer"
	container.alignment = BoxContainer.ALIGNMENT_CENTER
	container.add_theme_constant_override("separation", 6)
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(container)
	container.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	container.offset_top = -90
	container.offset_bottom = -18
	container.offset_left = -170
	container.offset_right = 170
	hotbar_panels.clear()
	for i in range(4):
		var slot := _create_ps1_slot(i)
		container.add_child(slot)
		hotbar_panels.append(slot)
	_refresh_hotbar_ui()


func _create_ps1_slot(_index: int) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(72, 72)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.07, 0.09, 0.9)
	style.border_color = Color(0.3, 0.3, 0.35)
	style.set_border_width_all(2)
	style.set_corner_radius_all(1)
	panel.add_theme_stylebox_override("panel", style)
	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(vbox)
	var name_lbl := Label.new()
	name_lbl.name = "NameLabel"
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.add_theme_font_size_override("font_size", 11)
	name_lbl.add_theme_color_override("font_color", Color(0.85, 0.85, 0.78))
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_lbl.text = "—"
	vbox.add_child(name_lbl)
	var weight_lbl := Label.new()
	weight_lbl.name = "WeightLabel"
	weight_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	weight_lbl.add_theme_font_size_override("font_size", 10)
	weight_lbl.add_theme_color_override("font_color", Color(0.55, 0.55, 0.5))
	weight_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(weight_lbl)
	return panel


func _refresh_hotbar_ui() -> void:
	if not has_node("HotbarCanvas"):
		return
	for i in range(4):
		if i >= hotbar_panels.size():
			break
		var panel: PanelContainer = hotbar_panels[i]
		var item = hotbar_items[i]
		var name_lbl: Label = panel.find_child("NameLabel", true, false)
		var weight_lbl: Label = panel.find_child("WeightLabel", true, false)
		var style := StyleBoxFlat.new()
		if i == active_slot:
			style.bg_color = Color(0.14, 0.16, 0.1, 0.95)
			style.border_color = Color(0.78, 0.85, 0.35)
			style.set_border_width_all(3)
		else:
			style.bg_color = Color(0.07, 0.07, 0.09, 0.9)
			style.border_color = Color(0.3, 0.3, 0.35)
			style.set_border_width_all(2)
		style.set_corner_radius_all(1)
		panel.add_theme_stylebox_override("panel", style)
		if item == null:
			name_lbl.text = "—"
			weight_lbl.text = ""
		else:
			name_lbl.text = str(item.get("name", "?"))
			weight_lbl.text = "%.1fкг" % float(item.get("weight", 1.0))


# ============================================================
# ИНВЕНТАРЬ
# ============================================================

func toggle_inventory() -> void:
	if is_dead or is_paused:
		return
	is_inventory_open = !is_inventory_open
	if is_inventory_open:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		_build_inventory_panel()
	else:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		_close_inventory_panel()


func _close_inventory_panel() -> void:
	if has_node("InventoryCanvas"):
		get_node("InventoryCanvas").queue_free()


func _build_inventory_panel() -> void:
	if has_node("InventoryCanvas"):
		get_node("InventoryCanvas").queue_free()
	var canvas := CanvasLayer.new()
	canvas.name = "InventoryCanvas"
	canvas.layer = 20
	add_child(canvas)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(dim)
	var panel := PanelContainer.new()
	canvas.add_child(panel)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -320
	panel.offset_top = -200
	panel.offset_right = 320
	panel.offset_bottom = 200
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.06, 0.08, 0.95)
	style.border_color = Color(0.4, 0.4, 0.35)
	style.set_border_width_all(2)
	style.set_corner_radius_all(2)
	panel.add_theme_stylebox_override("panel", style)
	var main_vbox := VBoxContainer.new()
	panel.add_child(main_vbox)
	main_vbox.add_theme_constant_override("separation", 12)
	var title := Label.new()
	title.name = "InvTitle"
	title.text = "ИНВЕНТАРЬ  |  $%d" % money
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color(0.9, 0.9, 0.75))
	main_vbox.add_child(title)
	var hbox := HBoxContainer.new()
	main_vbox.add_child(hbox)
	hbox.add_theme_constant_override("separation", 20)
	hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left := VBoxContainer.new()
	hbox.add_child(left)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var left_title := Label.new()
	left_title.text = "Слоты"
	left_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	left_title.add_theme_font_size_override("font_size", 14)
	left_title.add_theme_color_override("font_color", Color(0.75, 0.75, 0.65))
	left.add_child(left_title)
	var grid := GridContainer.new()
	grid.name = "InvGrid"
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 6)
	left.add_child(grid)
	var right := VBoxContainer.new()
	hbox.add_child(right)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var right_title := Label.new()
	right_title.name = "BackpackTitle"
	right_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right_title.add_theme_font_size_override("font_size", 14)
	right_title.add_theme_color_override("font_color", Color(0.75, 0.75, 0.65))
	right.add_child(right_title)
	var list := VBoxContainer.new()
	list.name = "BackpackList"
	list.add_theme_constant_override("separation", 4)
	right.add_child(list)
	var hint := Label.new()
	hint.name = "BackpackHint"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", Color(0.55, 0.55, 0.5))
	right.add_child(hint)
	_refresh_inventory_panel()


func _refresh_inventory_panel() -> void:
	if not is_inventory_open or not has_node("InventoryCanvas"):
		return
	var canvas := get_node("InventoryCanvas")
	var title: Label = canvas.find_child("InvTitle", true, false)
	if title:
		title.text = "ИНВЕНТАРЬ  |  $%d" % money
	var grid: GridContainer = canvas.find_child("InvGrid", true, false)
	if grid:
		for c in grid.get_children():
			c.queue_free()
		for i in range(4):
			var slot := _create_ps1_slot(i)
			slot.custom_minimum_size = Vector2(80, 70)
			slot.mouse_filter = Control.MOUSE_FILTER_STOP
			grid.add_child(slot)
			var item = hotbar_items[i]
			var name_lbl: Label = slot.find_child("NameLabel", true, false)
			var weight_lbl: Label = slot.find_child("WeightLabel", true, false)
			if item == null:
				name_lbl.text = "—"
				weight_lbl.text = ""
			else:
				name_lbl.text = str(item.get("name", "?"))
				weight_lbl.text = "%.1fкг" % float(item.get("weight", 1.0))
			slot.gui_input.connect(_on_inv_slot_input.bind(i))

	var bp_title: Label = canvas.find_child("BackpackTitle", true, false)
	var bp_list: VBoxContainer = canvas.find_child("BackpackList", true, false)
	var bp_hint: Label = canvas.find_child("BackpackHint", true, false)
	if bp_list:
		for c in bp_list.get_children():
			c.queue_free()
	if not backpack_equipped:
		if bp_title:
			bp_title.text = "Рюкзак не надет"
		if bp_hint:
			bp_hint.text = "Найди рюкзак и нажми [E]"
		return
	if bp_title:
		bp_title.text = "Рюкзак  %.1f / %.1f кг" % [_get_backpack_weight(), max_weight]
	if bp_hint:
		bp_hint.text = "ЛКМ — в руки  |  ПКМ — выкинуть"
	for i in range(backpack_items.size()):
		var item = backpack_items[i]
		if item == null:
			continue
		var btn := Button.new()
		btn.text = "%s  (%.1f кг)" % [item.get("name", "?"), float(item.get("weight", 1.0))]
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size = Vector2(0, 28)
		btn.pressed.connect(_move_from_backpack_to_hand.bind(i))
		btn.gui_input.connect(_on_backpack_item_input.bind(i))
		bp_list.add_child(btn)


func _on_inv_slot_input(event: InputEvent, index: int) -> void:
	if event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_move_from_hand_to_backpack(index)
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_drop_from_hand(index)


func _on_backpack_item_input(event: InputEvent, index: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_drop_from_backpack(index)


func _move_from_hand_to_backpack(index: int) -> void:
	if not backpack_equipped:
		notify("Рюкзак не надет", Color(0.9, 0.4, 0.35))
		return
	if index < 0 or index >= 4 or hotbar_items[index] == null:
		return
	var item = hotbar_items[index]
	if _get_backpack_weight() + float(item.get("weight", 1.0)) > max_weight:
		notify("Рюкзак полон", Color(0.9, 0.4, 0.35))
		return
	hotbar_items[index] = null
	backpack_items.append(item)
	_refresh_all_ui()


func _move_from_backpack_to_hand(index: int) -> void:
	if index < 0 or index >= backpack_items.size():
		return
	if hotbar_items[active_slot] != null:
		notify("Активный слот занят", Color(0.9, 0.4, 0.35))
		return
	var item = backpack_items[index]
	backpack_items.remove_at(index)
	hotbar_items[active_slot] = item
	_refresh_all_ui()


func _drop_from_hand(index: int) -> void:
	if index < 0 or index >= 4 or hotbar_items[index] == null:
		return
	var item = hotbar_items[index]
	hotbar_items[index] = null
	_spawn_dropped_item(item)
	_refresh_all_ui()


func _drop_from_backpack(index: int) -> void:
	if index < 0 or index >= backpack_items.size():
		return
	var item = backpack_items[index]
	backpack_items.remove_at(index)
	_spawn_dropped_item(item)
	_refresh_all_ui()


func _spawn_dropped_item(item: Dictionary) -> void:
	var node := Node3D.new()
	node.name = "DroppedLoot"
	var parent = get_tree().current_scene
	if parent == null:
		parent = get_parent()
	parent.add_child(node)
	var fwd := -global_transform.basis.z
	var cam := _get_camera()
	if cam:
		fwd = -cam.global_transform.basis.z
	node.global_position = global_position + Vector3(0, 0.6, 0) + fwd * 1.3
	node.add_to_group("loot")
	node.set_meta("loot_data", item.duplicate())
	var body := StaticBody3D.new()
	node.add_child(body)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	var s := clampf(0.25 + float(item.get("weight", 1.0)) * 0.07, 0.25, 0.7)
	shape.size = Vector3(s, s, s)
	col.shape = shape
	body.add_child(col)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(s, s, s)
	mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.7, 0.7, 0.65)
	mat.emission_enabled = true
	mat.emission = Color(0.3, 0.3, 0.25)
	mesh.material_override = mat
	mesh.position.y = s * 0.5
	node.add_child(mesh)


func _get_backpack_weight() -> float:
	var total := 0.0
	for it in backpack_items:
		if it is Dictionary:
			total += float(it.get("weight", 1.0))
	return total


func _refresh_all_ui() -> void:
	_refresh_hotbar_ui()
	_refresh_inventory_panel()


# ============================================================
# ТАНЕЦ / СМЕРТЬ / ЛЕСТНИЦА
# ============================================================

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

	if RunData:
		RunData.capture_from_player(self)
		RunData.survived = false

	var tree := get_tree()
	if tree:
		tree.create_timer(2.5).timeout.connect(_go_to_death_results, CONNECT_ONE_SHOT)


func _go_to_death_results() -> void:
	var tree := get_tree()
	if tree == null:
		return
	if ResourceLoader.exists("res://Scenes/Results.tscn"):
		tree.change_scene_to_file("res://Scenes/Results.tscn")


func _on_ladder_detector_body_entered(body: Node) -> void:
	if body.is_in_group("ladder"):
		on_ladder = true


func _on_ladder_detector_body_exited(body: Node) -> void:
	if body.is_in_group("ladder"):
		on_ladder = false
