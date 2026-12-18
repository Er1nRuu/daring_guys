extends Control

@export var menu_scene: String = "res://Scenes/MainMenu.tscn"


func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_build_ui()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.04, 0.05, 0.04, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.08, 0.07, 0.98)
	style.border_color = Color(0.35, 0.55, 0.3)
	style.set_border_width_all(2)
	style.set_corner_radius_all(2)
	style.content_margin_left = 36
	style.content_margin_right = 36
	style.content_margin_top = 28
	style.content_margin_bottom = 28
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)

	var title := Label.new()
	if RunData.survived:
		title.text = "ЭВАКУАЦИЯ УСПЕШНА"
		title.add_theme_color_override("font_color", Color(0.35, 1.0, 0.45))
	else:
		title.text = "ВЫ НЕ ВЕРНУЛИСЬ"
		title.add_theme_color_override("font_color", Color(1.0, 0.35, 0.3))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	vbox.add_child(title)

	vbox.add_child(HSeparator.new())

	var money_lbl := Label.new()
	money_lbl.text = "Деньги: $%d" % RunData.money
	money_lbl.add_theme_font_size_override("font_size", 20)
	money_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	money_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(money_lbl)

	var loot_lbl := Label.new()
	loot_lbl.text = "Унесено предметов: %d   |   ценность лута: $%d" % [RunData.items_count, RunData.total_loot_value]
	loot_lbl.add_theme_font_size_override("font_size", 16)
	loot_lbl.add_theme_color_override("font_color", Color(0.8, 0.85, 0.75))
	loot_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(loot_lbl)

	var list_title := Label.new()
	list_title.text = "Инвентарь на выходе:"
	list_title.add_theme_font_size_override("font_size", 15)
	list_title.add_theme_color_override("font_color", Color(0.65, 0.7, 0.6))
	vbox.add_child(list_title)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(420, 160)
	vbox.add_child(scroll)

	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 4)
	scroll.add_child(list)

	var all_items: Array = []
	for it in RunData.hotbar_items:
		all_items.append(it)
	for it in RunData.backpack_items:
		all_items.append(it)

	if all_items.is_empty():
		var empty := Label.new()
		empty.text = "— пусто —"
		empty.add_theme_color_override("font_color", Color(0.5, 0.5, 0.45))
		list.add_child(empty)
	else:
		for it in all_items:
			var row := Label.new()
			var nm := str(it.get("name", "?"))
			var w := float(it.get("weight", 0.0))
			var v := int(it.get("value", 0))
			row.text = "  %s   %.1f кг   $%d" % [nm, w, v]
			row.add_theme_font_size_override("font_size", 14)
			row.add_theme_color_override("font_color", Color(0.85, 0.9, 0.8))
			list.add_child(row)

	if RunData.backpack_equipped:
		var bp := Label.new()
		bp.text = "Рюкзак: надет"
		bp.add_theme_font_size_override("font_size", 14)
		bp.add_theme_color_override("font_color", Color(0.55, 0.75, 0.55))
		vbox.add_child(bp)

	var btn := Button.new()
	btn.text = "В ГЛАВНОЕ МЕНЮ"
	btn.custom_minimum_size = Vector2(0, 40)
	btn.pressed.connect(_on_menu_pressed)
	vbox.add_child(btn)


func _on_menu_pressed() -> void:
	RunData.reset()
	if ResourceLoader.exists(menu_scene):
		get_tree().change_scene_to_file(menu_scene)
	else:
		get_tree().change_scene_to_file("res://Scenes/MainMenu.tscn")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("ui_accept"):
		_on_menu_pressed()
