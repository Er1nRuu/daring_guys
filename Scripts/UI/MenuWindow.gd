extends Node

signal slot_chosen(index: int, payload: Dictionary)
signal menu_closed()
signal button_pressed(button_name: String)

@export var slots_container_path: NodePath
@export var title_label_path: NodePath
@export var close_button_path: NodePath
## Узел, который нужно скрывать при закрытии меню (заголовок + кнопки).
## Если пусто — скрывается всё, кроме контейнера слотов.
@export var menu_panel_path: NodePath
@export var slot_prefab: PackedScene

var _slots: Array[Node] = []
var _container: Container
var _title_lbl: Label
var _close_btn: BaseButton
var _menu_panel: Node

func _ready() -> void:
	_cache_nodes()
	_connect_all_buttons()

func _cache_nodes() -> void:
	_container = _find_container()
	_title_lbl = _find_title()
	_close_btn = _find_close_btn()

	if not menu_panel_path.is_empty():
		_menu_panel = get_node_or_null(menu_panel_path)

func _connect_all_buttons() -> void:
	var buttons: Array[Node] = find_children("*", "BaseButton", true, false)
	for b_node: Node in buttons:
		if not (b_node is BaseButton):
			continue
		var btn: BaseButton = b_node as BaseButton
		if btn.pressed.is_connected(_on_any_button):
			continue
		btn.pressed.connect(_on_any_button.bind(btn))

func _button_label(btn: BaseButton) -> String:
	var txt: String = btn.text
	if txt == "" and btn.tooltip_text != "":
		txt = btn.tooltip_text
	if txt == "":
		for c: Node in btn.find_children("*", "Label", true, false):
			if c is Label:
				txt = (c as Label).text
				break
	return (String(btn.name) + " " + txt).to_lower()

func _on_any_button(btn: BaseButton) -> void:
	var key: String = _button_label(btn)

	if key.contains("выход") or key.contains("quit") or key.contains("exit_game"):
		get_tree().quit()
		return

	if key.contains("играть") or key.contains("play") or key.contains("продолж") or key.contains("resume") \
		or key.contains("закры") or key.contains("close") or key.contains("назад") or key.contains("back"):
		_on_close_pressed()
		return

	button_pressed.emit(key.strip_edges())

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_close_pressed()
		get_viewport().set_input_as_handled()

func _on_close_pressed() -> void:
	# Скрываем только панель меню (заголовок+кнопки), слоты оставляем видимыми
	if _menu_panel != null and _menu_panel is CanvasItem:
		(_menu_panel as CanvasItem).visible = false
	elif _title_lbl != null and _title_lbl.get_parent() != null:
		var parent_node: Node = _title_lbl.get_parent()
		if parent_node is CanvasItem:
			(parent_node as CanvasItem).visible = false

	# Отключаем обработку Esc, пока меню скрыто, чтобы не срабатывало повторно
	set_process_unhandled_input(false)
	menu_closed.emit()

func open_again() -> void:
	if _menu_panel != null and _menu_panel is CanvasItem:
		(_menu_panel as CanvasItem).visible = true
	set_process_unhandled_input(true)

func _find_container() -> Container:
	if not slots_container_path.is_empty():
		var n: Node = get_node_or_null(slots_container_path)
		if n is Container:
			return n as Container

	var all: Array[Node] = find_children("*", "Container", true, false)
	for c: Node in all:
		var nl: String = String(c.name).to_lower()
		if nl.contains("slot") or nl.contains("inventory") or nl.contains("grid") or nl.contains("list") or nl.contains("content"):
			if c is GridContainer or c is VBoxContainer or c is HFlowContainer:
				return c as Container

	var grids: Array[Node] = find_children("*", "GridContainer", true, false)
	if grids.size() > 0:
		return grids[0] as Container
	var vboxes: Array[Node] = find_children("*", "VBoxContainer", true, false)
	if vboxes.size() > 0:
		return vboxes[vboxes.size() - 1] as Container
	return null

func _find_title() -> Label:
	if not title_label_path.is_empty():
		var n: Node = get_node_or_null(title_label_path)
		if n is Label:
			return n as Label
	for c: Node in find_children("*", "Label", true, false):
		var nl: String = String(c.name).to_lower()
		if nl.contains("title") or nl.contains("header") or nl.contains("inventory"):
			return c as Label
	return null

func _find_close_btn() -> BaseButton:
	if not close_button_path.is_empty():
		var n: Node = get_node_or_null(close_button_path)
		if n is BaseButton:
			return n as BaseButton
	for c: Node in find_children("*", "BaseButton", true, false):
		var nl: String = String(c.name).to_lower()
		if nl.contains("close") or nl.contains("exit") or nl.contains("играть") or nl.contains("play") or nl == "x":
			return c as BaseButton
	return null

func set_title(text: String) -> void:
	if _title_lbl == null:
		_cache_nodes()
	if _title_lbl != null:
		_title_lbl.text = text

func populate_slots(items: Array[Dictionary]) -> void:
	if _container == null:
		_cache_nodes()
	if _container == null:
		return

	var slot_script: Script = load("res://Scripts/UI/MenuSlot.gd")
	_slots.clear()

	for child: Node in _container.get_children():
		if not child.has_method("setup") and slot_script != null:
			child.set_script(slot_script)
			if child.has_method("_cache_nodes"):
				child.call("_cache_nodes")
		if child.has_method("setup"):
			if not child.is_connected("slot_selected", Callable(self, "_on_slot_selected")):
				child.connect("slot_selected", Callable(self, "_on_slot_selected"))
			_slots.append(child)

	if _slots.size() > items.size():
		for i: int in range(items.size(), _slots.size()):
			var extra_node: Node = _slots[i]
			if extra_node is CanvasItem:
				(extra_node as CanvasItem).visible = false
		_slots.resize(items.size())

	if _slots.size() < items.size():
		if slot_prefab == null:
			return
		for i: int in range(items.size() - _slots.size()):
			var inst: Node = slot_prefab.instantiate()
			if slot_script != null and not inst.has_method("setup"):
				inst.set_script(slot_script)
			if inst.has_method("setup"):
				_container.add_child(inst)
				if not inst.is_connected("slot_selected", Callable(self, "_on_slot_selected")):
					inst.connect("slot_selected", Callable(self, "_on_slot_selected"))
				_slots.append(inst)
			else:
				inst.queue_free()

	for i: int in range(mini(items.size(), _slots.size())):
		var s_node: Node = _slots[i]
		if s_node is CanvasItem:
			(s_node as CanvasItem).visible = true
		if s_node.has_method("setup"):
			s_node.call("setup", items[i], i)

func _on_slot_selected(idx: int, data: Dictionary) -> void:
	slot_chosen.emit(idx, data)
