extends CanvasLayer
class_name UIManager

signal menu_opened(menu: Node)
signal menu_closed()
signal slot_chosen(index: int, payload: Dictionary)

@export var menu_prefab: PackedScene
@export var slot_prefab: PackedScene
@export_dir var ui_folder: String = "res://UI"
@export var auto_find_prefabs: bool = true
@export var debug_open_on_ready: bool = true
@export var dimmer_path: NodePath

var current_menu: Node = null
var _dimmer: ColorRect

func _ready() -> void:
	add_to_group("ui_manager")
	process_mode = Node.PROCESS_MODE_ALWAYS

	_dimmer = get_node_or_null(dimmer_path) as ColorRect
	if _dimmer != null:
		_dimmer.visible = false

	_resolve_prefabs()
	print("[UIManager] Готов. Menu Prefab = %s | Slot Prefab = %s" % [
		menu_prefab.resource_path if menu_prefab != null else "NULL",
		slot_prefab.resource_path if slot_prefab != null else "NULL"
	])

	if debug_open_on_ready:
		call_deferred("_debug_open_menu")

func _is_local_owner() -> bool:
	var check_node: Node = owner if owner != null else get_parent()
	while check_node != null:
		if check_node.has_method("is_multiplayer_authority"):
			if not check_node.is_multiplayer_authority():
				return false
			return true
		check_node = check_node.get_parent()
	return true

func _debug_open_menu() -> void:
	if not _is_local_owner():
		print("[UIManager] Не локальный владелец, авто-открытие пропущено")
		return

	var test_items: Array[Dictionary] = [
		{"title": "Металлолом", "subtitle": "x1", "color": Color(0.6, 0.6, 0.6)},
		{"title": "Медный провод", "subtitle": "x2", "color": Color(0.8, 0.4, 0.1)},
		{"title": "Аккумулятор", "subtitle": "x1", "color": Color(0.1, 0.9, 0.2)},
	]
	open_menu("Инвентарь", test_items)

func _resolve_prefabs() -> void:
	if menu_prefab != null and slot_prefab != null:
		return
	if not auto_find_prefabs:
		return

	var all_scenes: Array[String] = []
	_scan_dir_recursive(ui_folder, all_scenes)
	print("[UIManager] Найдено .tscn в %s: %d" % [ui_folder, all_scenes.size()])

	if menu_prefab == null:
		for path: String in all_scenes:
			var lower: String = path.get_file().to_lower()
			if lower.contains("menu") or lower.contains("window") or lower.contains("inventory") or lower.contains("panel"):
				var res: Resource = load(path)
				if res is PackedScene:
					menu_prefab = res as PackedScene
					print("[UIManager] Автовыбран Menu Prefab: ", path)
					break

	if slot_prefab == null:
		for path: String in all_scenes:
			var lower: String = path.get_file().to_lower()
			if lower.contains("slot") or lower.contains("item") or lower.contains("entry"):
				var res: Resource = load(path)
				if res is PackedScene:
					slot_prefab = res as PackedScene
					print("[UIManager] Автовыбран Slot Prefab: ", path)
					break

func _scan_dir_recursive(path: String, out: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open(path)
	if dir == null:
		push_warning("[UIManager] Не удалось открыть папку: ", path)
		return
	dir.list_dir_begin()
	var name: String = dir.get_next()
	while name != "":
		if dir.current_is_dir():
			if not name.begins_with("."):
				_scan_dir_recursive(path.path_join(name), out)
		else:
			if name.ends_with(".tscn"):
				out.append(path.path_join(name))
		name = dir.get_next()
	dir.list_dir_end()

func _ensure_menu_script(inst: Node) -> void:
	if inst.has_method("populate_slots"):
		return
	var menu_script: Script = load("res://Scripts/UI/MenuWindow.gd")
	if menu_script != null:
		inst.set_script(menu_script)
		print("[UIManager] Навешен MenuWindow.gd на корень префаба: ", inst.name)

func open_menu(menu_title: String, items: Array[Dictionary]) -> Node:
	close_menu()

	if menu_prefab == null:
		_resolve_prefabs()
	if menu_prefab == null:
		push_warning("[UIManager] Не найден Menu Prefab")
		return null

	var inst: Node = menu_prefab.instantiate()
	_ensure_menu_script(inst)

	if not inst.has_method("populate_slots"):
		push_warning("[UIManager] Корень %s не поддерживает populate_slots" % inst.name)
		inst.queue_free()
		return null

	if inst is CanvasLayer:
		(inst as CanvasLayer).visible = true
	elif inst is CanvasItem:
		(inst as CanvasItem).visible = true

	if inst.get("slot_prefab") == null:
		if slot_prefab == null:
			_resolve_prefabs()
		if inst.has_method("set"):
			inst.set("slot_prefab", slot_prefab)

	add_child(inst)
	inst.process_mode = Node.PROCESS_MODE_ALWAYS
	current_menu = inst

	if inst.has_method("set_title"):
		inst.call("set_title", menu_title)
	if inst.has_method("populate_slots"):
		inst.call("populate_slots", items)

	if inst.has_signal("slot_chosen") and not inst.is_connected("slot_chosen", Callable(self, "_on_slot_chosen")):
		inst.connect("slot_chosen", Callable(self, "_on_slot_chosen"))
	if inst.has_signal("menu_closed") and not inst.is_connected("menu_closed", Callable(self, "_on_menu_closed")):
		inst.connect("menu_closed", Callable(self, "_on_menu_closed"))

	if _dimmer != null:
		_dimmer.visible = true

	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	print("[UIManager] Меню открыто: '%s', слотов: %d" % [menu_title, items.size()])
	menu_opened.emit(inst)
	return inst

func close_menu() -> void:
	if current_menu != null and is_instance_valid(current_menu):
		current_menu.queue_free()
	current_menu = null
	if _dimmer != null:
		_dimmer.visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	menu_closed.emit()

func _on_slot_chosen(index: int, payload: Dictionary) -> void:
	print("[UIManager] Выбран слот %d: %s" % [index, payload])
	slot_chosen.emit(index, payload)

func _on_menu_closed() -> void:
	current_menu = null
	if _dimmer != null:
		_dimmer.visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	menu_closed.emit()
