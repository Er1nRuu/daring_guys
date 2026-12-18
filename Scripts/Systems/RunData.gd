class_name RunData
extends RefCounted

static var money: int = 0
static var survived: bool = true
static var hotbar_items: Array = []
static var backpack_items: Array = []
static var backpack_equipped: bool = false
static var total_loot_value: int = 0
static var items_count: int = 0

# Выбор лобби (карта / погода) и настройки забега
static var selected_map_id: String = "forest_bunker"
static var weather: String = "random"   # "random" или id из GameCatalog.weather_profiles
static var time_limit_enabled: bool = true
static var time_limit_sec: float = 0.0  # >0 переопределяет лимит карты; 0 = лимит карты
static var death_reason: String = ""    # "", "timeout", ...


static func selected_map() -> Dictionary:
	return GameCatalog.get_map(selected_map_id)


static func effective_time_limit() -> float:
	if not time_limit_enabled:
		return 0.0
	if time_limit_sec > 0.0:
		return time_limit_sec
	return float(selected_map().get("time_limit_sec", 600.0))


static func reset() -> void:
	money = 0
	survived = true
	hotbar_items = []
	backpack_items = []
	backpack_equipped = false
	total_loot_value = 0
	items_count = 0
	death_reason = ""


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
