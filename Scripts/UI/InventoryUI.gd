extends CanvasLayer
class_name InventoryUI

@export var toggle_key: Key = KEY_TAB
@export var bg_color: Color = Color(0.05, 0.06, 0.08, 0.94)
@export var accent_color: Color = Color(1.0, 0.85, 0.3)
@export var text_color: Color = Color(0.95, 0.95, 0.95)
@export var muted_color: Color = Color(0.65, 0.65, 0.7)

var _inventory: Node = null
var _personal_box: VBoxContainer = null
var _backpack_box: VBoxContainer = null
var _personal_title: Label = null
var _backpack_title: Label = null
var _is_open: bool = false


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build_ui()


func _find_inventory() -> Node:
	if _inventory != null and is_instance_valid(_inventory):
		return _inventory
	_inventory = get_tree().get_first_node_in_group("player_inventory")
	return _inventory


func is_open() -> bool:
	return _is_open


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == toggle_key:
			toggle()
			get_viewport().set_input_as_handled()
			return
		if _is_open and event.keycode == KEY_ESCAPE:
			close()
			get_viewport().set_input_as_handled()
			return


func toggle() -> void:
	if _is_open:
		close()
	else:
		open()


func open() -> void:
	if _find_inventory() == null:
		return
	_is_open = true
	visible = true
	_set_player_busy(true)
	_rebuild()


func close() -> void:
	_is_open = false
	visible = false
	_set_player_busy(false)


func _set_player_busy(busy: bool) -> void:
	var inv := _find_inventory()
	if inv != null:
		var player = inv.get("player")
		if player != null:
			player.set("is_cursor_visible", busy)
	if get_tree().paused:
		return
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE if busy else Input.MOUSE_MODE_CAPTURED)


# =========================================================
# ПОСТРОЕНИЕ UI
# =========================================================

func _build_ui() -> void:
	var root := PanelContainer.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var root_style := StyleBoxFlat.new()
	root_style.bg_color = Color(0, 0, 0, 0.35)
	root.add_theme_stylebox_override("panel", root_style)
	add_child(root)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	var main_panel := PanelContainer.new()
	main_panel.custom_minimum_size = Vector2(960, 600)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = bg_color
	panel_style.corner_radius_top_left = 12
	panel_style.corner_radius_top_right = 12
	panel_style.corner_radius_bottom_left = 12
	panel_style.corner_radius_bottom_right = 12
	panel_style.content_margin_left = 24
	panel_style.content_margin_right = 24
	panel_style.content_margin_top = 20
	panel_style.content_margin_bottom = 20
	panel_style.border_color = Color(1, 1, 1, 0.08)
	panel_style.border_width_left = 1
	panel_style.border_width_right = 1
	panel_style.border_width_top = 1
	panel_style.border_width_bottom = 1
	main_panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(main_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	main_panel.add_child(vbox)

	var header := Label.new()
	header.text = "ИНВЕНТАРЬ"
	header.add_theme_font_size_override("font_size", 28)
	header.add_theme_color_override("font_color", accent_color)
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(header)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 24)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(columns)

	var left := _build_column("Личные слоты")
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(left)
	_personal_title = left.get_meta("title_label")
	_personal_box = left.get_meta("content_box")

	var right := _build_column("Рюкзак")
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(right)
	_backpack_title = right.get_meta("title_label")
	_backpack_box = right.get_meta("content_box")

	var hint := Label.new()
	hint.text = "[Tab] Закрыть  ·  [Esc] Закрыть"
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", muted_color)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(hint)


func _build_column(title_text: String) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(1, 1, 1, 0.04)
	style.corner_radius_top_left = 8
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_left = 8
	style.corner_radius_bottom_right = 8
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", style)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = title_text
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", text_color)
	vbox.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 8)
	scroll.add_child(content)

	panel.set_meta("title_label", title)
	panel.set_meta("content_box", content)
	return panel


# =========================================================
# ПЕРЕСТРОЕНИЕ СПИСКОВ
# =========================================================

func _rebuild() -> void:
	var inv := _find_inventory()
	if inv == null:
		return

	_clear_box(_personal_box)
	_clear_box(_backpack_box)

	var slots: Array = inv.get("personal_slots")
	if slots == null:
		slots = []

	var used := 0
	for s in slots:
		if s is Dictionary and not s.is_empty():
			used += 1
	_personal_title.text = "Личные слоты  (%d/4)" % used

	const MAX_SLOTS := 4
	for i in range(MAX_SLOTS):
		if i < slots.size() and slots[i] is Dictionary and not slots[i].is_empty():
			var item: Dictionary = slots[i]
			var idx := i
			var buttons := [
				{"text": "В рюкзак", "callback": func(): _on_move_slot_to_backpack(idx)},
				{"text": "Выбросить", "callback": func(): _on_drop_from_slot(idx)},
			]
			_personal_box.add_child(_make_item_row(item, buttons))
		else:
			_personal_box.add_child(_make_empty_row(i + 1))

	var worn = inv.get("worn_backpack")
	if worn is LootContainer:
		var c: LootContainer = worn
		_backpack_title.text = "Рюкзак: %s  (%.1f / %.1f кг)" % [
			c.container_name, c.current_weight, c.capacity_weight
		]
		if c.items.is_empty():
			_backpack_box.add_child(_make_empty_row("Пусто"))
		else:
			for i in range(c.items.size()):
				var item2: Dictionary = c.items[i]
				var idx2 := i
				var buttons2 := [
					{"text": "В слот", "callback": func(): _on_move_backpack_to_slot(idx2)},
					{"text": "Выбросить", "callback": func(): _on_drop_from_backpack(idx2)},
				]
				_backpack_box.add_child(_make_item_row(item2, buttons2))
	else:
		_backpack_title.text = "Рюкзак не надет"
		var empty := Label.new()
		empty.text = "Подойди к рюкзаку и нажми [E], чтобы надеть."
		empty.add_theme_color_override("font_color", muted_color)
		empty.add_theme_font_size_override("font_size", 14)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_backpack_box.add_child(empty)


func _clear_box(box: VBoxContainer) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


func _make_item_row(item: Dictionary, buttons: Array) -> PanelContainer:
	var row := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(1, 1, 1, 0.06)
	style.corner_radius_top_left = 6
	style.corner_radius_top_right = 6
	style.corner_radius_bottom_left = 6
	style.corner_radius_bottom_right = 6
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	row.add_theme_stylebox_override("panel", style)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	row.add_child(hb)

	var name_label := Label.new()
	name_label.text = str(item.get("name", "?"))
	name_label.add_theme_color_override("font_color", text_color)
	name_label.add_theme_font_size_override("font_size", 16)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(name_label)

	var stats := Label.new()
	stats.text = "%.1f кг · $%d" % [float(item.get("weight", 0.0)), int(item.get("value", 0))]
	stats.add_theme_color_override("font_color", muted_color)
	stats.add_theme_font_size_override("font_size", 13)
	hb.add_child(stats)

	for b in buttons:
		var btn := Button.new()
		btn.text = str(b["text"])
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2(110, 28)
		btn.add_theme_font_size_override("font_size", 13)
		var cb: Callable = b["callback"]
		btn.pressed.connect(cb)
		hb.add_child(btn)

	return row


func _make_empty_row(label_or_index) -> PanelContainer:
	var row := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(1, 1, 1, 0.02)
	style.corner_radius_top_left = 6
	style.corner_radius_top_right = 6
	style.corner_radius_bottom_left = 6
	style.corner_radius_bottom_right = 6
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	row.add_theme_stylebox_override("panel", style)

	var lbl := Label.new()
	if label_or_index is int:
		lbl.text = "  %d. — пусто" % int(label_or_index)
	else:
		lbl.text = str(label_or_index)
	lbl.add_theme_color_override("font_color", muted_color)
	lbl.add_theme_font_size_override("font_size", 14)
	row.add_child(lbl)
	return row


# =========================================================
# ОБРАБОТЧИКИ КНОПОК
# =========================================================

func _on_move_slot_to_backpack(index: int) -> void:
	var inv := _find_inventory()
	if inv != null and inv.has_method("move_slot_to_backpack"):
		inv.move_slot_to_backpack(index)
	_rebuild()


func _on_drop_from_slot(index: int) -> void:
	var inv := _find_inventory()
	if inv != null and inv.has_method("drop_item_from_slot"):
		inv.drop_item_from_slot(index)
	_rebuild()


func _on_move_backpack_to_slot(index: int) -> void:
	var inv := _find_inventory()
	if inv != null and inv.has_method("move_backpack_to_slot"):
		inv.move_backpack_to_slot(index)
	_rebuild()


func _on_drop_from_backpack(index: int) -> void:
	var inv := _find_inventory()
	if inv != null and inv.has_method("drop_item_from_backpack"):
		inv.drop_item_from_backpack(index)
	_rebuild()
