extends Node
# res://Scripts/Test/PlayerInventory.gd

@export var ui_manager_path: NodePath = ^"../UILayer"
@export var max_slots: int = 20

var ui: UIManager
var items: Array[Dictionary] = [
	{"title": "Металлолом", "subtitle": "x1", "color": Color(0.6, 0.6, 0.6)},
	{"title": "Медный провод", "subtitle": "x1", "color": Color(0.8, 0.4, 0.1)},
	{"title": "Аккумулятор", "subtitle": "x1", "color": Color(0.1, 0.9, 0.2)},
]

func _ready() -> void:
	ui = get_node_or_null(ui_manager_path) as UIManager
	if ui == null:
		ui = get_tree().get_first_node_in_group("ui_manager") as UIManager
	if ui != null and not ui.slot_chosen.is_connected(_on_ui_slot_chosen):
		ui.slot_chosen.connect(_on_ui_slot_chosen)

func _unhandled_input(event: InputEvent) -> void:
	if not is_multiplayer_authority():
		return
	if event is InputEventKey:
		var k: InputEventKey = event as InputEventKey
		if k.pressed and not k.echo and k.keycode == KEY_TAB:
			toggle_inventory()
			get_viewport().set_input_as_handled()

func toggle_inventory() -> void:
	if ui == null:
		return
	if ui.current_menu != null:
		ui.close_menu()
	else:
		ui.open_menu("Инвентарь", items)

func _on_ui_slot_chosen(index: int, payload: Dictionary) -> void:
	if is_multiplayer_authority():
		_request_use_slot.rpc_id(1, index)

@rpc("any_peer", "call_local", "reliable")
func _request_use_slot(slot_index: int) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	print("[Server] Игрок %d использует слот %d" % [sender_id, slot_index])
	# Серверная логика + рассылка подтверждения:
	_confirm_use_slot.rpc(sender_id, slot_index)

@rpc("authority", "call_local", "reliable")
func _confirm_use_slot(player_id: int, slot_index: int) -> void:
	if multiplayer.get_unique_id() != player_id:
		return
	if slot_index >= 0 and slot_index < items.size():
		items.remove_at(slot_index)
	if ui != null and ui.current_menu != null:
		ui.current_menu.populate_slots(items)
