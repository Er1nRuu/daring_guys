extends CanvasLayer
class_name HotbarUI

var _inventory: Node = null
var _slot_panels: Array[PanelContainer] = []
var _slot_labels: Array[Label] = []
var _slot_number_labels: Array[Label] = []


func _ready() -> void:
	layer = 30
	_build_ui()
	_inventory = get_tree().get_first_node_in_group("player_inventory")
	if _inventory != null and _inventory.has_signal("inventory_changed"):
		_inventory.inventory_changed.connect(_refresh)
	_refresh()


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var bottom := HBoxContainer.new()
	# Растягиваем на всю ширину внизу экрана, иначе HBox шириной 0 и уезжает вправо
	bottom.anchor_left = 0.0
	bottom.anchor_right = 1.0
	bottom.anchor_top = 1.0
	bottom.anchor_bottom = 1.0
	bottom.offset_left = 0
	bottom.offset_right = 0
	bottom.offset_top = -140
	bottom.offset_bottom = -20
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.add_theme_constant_override("separation", 12)
	root.add_child(bottom)

	for i in range(4):
		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(150, 110)
		panel.set_meta("slot_index", i)
		bottom.add_child(panel)
		_slot_panels.append(panel)

		var vbox := VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 4)
		panel.add_child(vbox)

		var num := Label.new()
		num.text = str(i + 1)
		num.add_theme_font_size_override("font_size", 14)
		num.add_theme_color_override("font_color", Color(0.7, 0.7, 0.75))
		vbox.add_child(num)
		_slot_number_labels.append(num)

		var name_label := Label.new()
		name_label.text = ""
		name_label.add_theme_font_size_override("font_size", 16)
		name_label.add_theme_color_override("font_color", Color(0.95, 0.95, 0.95))
		name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
		vbox.add_child(name_label)
		_slot_labels.append(name_label)


func _refresh() -> void:
	if _inventory == null or not is_instance_valid(_inventory):
		_inventory = get_tree().get_first_node_in_group("player_inventory")
		if _inventory == null:
			return

	var slots_variant = _inventory.get("personal_slots")
	var slots: Array = slots_variant if slots_variant is Array else []
	var active_variant = _inventory.get("active_slot")
	var active: int = int(active_variant) if active_variant != null else 0

	for i in range(_slot_panels.size()):
		var panel := _slot_panels[i]
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.05, 0.06, 0.08, 0.88)
		style.corner_radius_top_left = 8
		style.corner_radius_top_right = 8
		style.corner_radius_bottom_left = 8
		style.corner_radius_bottom_right = 8
		style.content_margin_left = 10
		style.content_margin_right = 10
		style.content_margin_top = 6
		style.content_margin_bottom = 6
		if i == active:
			style.border_color = Color(1.0, 0.85, 0.3, 0.95)
			style.border_width_left = 2
			style.border_width_right = 2
			style.border_width_top = 2
			style.border_width_bottom = 2
		else:
			style.border_color = Color(1, 1, 1, 0.08)
			style.border_width_left = 1
			style.border_width_right = 1
			style.border_width_top = 1
			style.border_width_bottom = 1
		panel.add_theme_stylebox_override("panel", style)

		var has_item: bool = false
		var item_dict: Dictionary = {}
		if i < slots.size() and slots[i] is Dictionary:
			var d: Dictionary = slots[i]
			if not d.is_empty():
				has_item = true
				item_dict = d

		if has_item:
			_slot_labels[i].text = "%s\n%.1f кг" % [
				str(item_dict.get("name", "?")),
				float(item_dict.get("weight", 0.0))
			]
			_slot_labels[i].add_theme_color_override("font_color", Color(0.95, 0.95, 0.95))
		else:
			_slot_labels[i].text = "— пусто —"
			_slot_labels[i].add_theme_color_override("font_color", Color(0.5, 0.5, 0.55))
