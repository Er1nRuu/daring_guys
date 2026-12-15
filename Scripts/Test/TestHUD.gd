extends CanvasLayer # <-- ИСПРАВЛЕНИЕ 1: Наследуемся сразу от CanvasLayer

var _label: Label
var _inventory: Node

func _ready() -> void:
	# ИСПРАВЛЕНИЕ 2: Убрали всю конструкцию if/else с созданием слоя.
	# Теперь 'self' уже является CanvasLayer, просто добавляем метку к нему.
	
	_label = Label.new()
	_label.position = Vector2(20, 20)
	_label.add_theme_font_size_override("font_size", 16)
	_label.add_theme_color_override("font_color", Color(0.2, 1.0, 0.4))
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_label.add_theme_constant_override("outline_size", 4)
	
	add_child(_label) # Добавляем прямо в текущий узел (CanvasLayer)

func _process(_delta: float) -> void:
	if _inventory == null:
		_inventory = get_tree().get_first_node_in_group("player_inventory")
		if _inventory == null:
			return

	var text := "=== ТЕСТ ЛУТА ===\n"

	text += "\n[ Личные слоты (4) ]\n"
	var slots: Array = _inventory.get("personal_slots")
	if slots == null:
		slots = []
	for i in range(4):
		if i < slots.size():
			var item: Dictionary = slots[i]
			text += "  %d. %s (%.1f кг)\n" % [i + 1, item.get("name", "?"), item.get("weight", 0.0)]
		else:
			text += "  %d. —\n" % (i + 1)

	text += "\n[ Рюкзак ]\n"
	var worn = _inventory.get("worn_backpack")
	
	# Примечание: убедитесь, что у вашего класса рюкзака есть class_name LootContainer
	if worn is LootContainer: 
		var c: LootContainer = worn
		text += "  %s\n" % c.container_name
		text += "  %.1f / %.1f кг\n" % [c.current_weight, c.capacity_weight]
		text += "  Предметов: %d\n" % c.items.size()
	else:
		text += "  не надет\n"

	text += "\n[E] Подобрать / взаимодействовать\n[Q] Снять рюкзак\n"
	_label.text = text
