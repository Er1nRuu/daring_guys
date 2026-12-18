class_name RunData
extends RefCounted

static var money: int = 0
static var survived: bool = true
static var hotbar_items: Array = []
static var backpack_items: Array = []
static var backpack_equipped: bool = false
static var total_loot_value: int = 0
static var items_count: int = 0


static func reset() -> void:
	money = 0
	survived = true
	hotbar_items = []
	backpack_items = []
	backpack_equipped = false
	total_loot_value = 0
	items_count = 0


static func capture_from_player(player: Node) -> void:
	money = int(player.get("money"))
	survived = not bool(player.get("is_dead"))
	backpack_equipped = bool(player.get("backpack_equipped"))

	hotbar_items = []
	var hb = player.get("hotbar_items")
	if hb is Array:
		for it in hb:
			if it is Dictionary:
				hotbar_items.append(it.duplicate(true))

	backpack_items = []
	var bp = player.get("backpack_items")
	if bp is Array:
		for it in bp:
			if it is Dictionary:
				backpack_items.append(it.duplicate(true))

	total_loot_value = 0
	items_count = 0
	for it in hotbar_items:
		total_loot_value += int(it.get("value", 0))
		items_count += 1
	for it in backpack_items:
		total_loot_value += int(it.get("value", 0))
		items_count += 1
