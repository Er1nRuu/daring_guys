# Scripts/Generation/BunkerGenerator.gd
extends Node3D

# --- НАСТРОЙКИ ДНЯ / СЛОЖНОСТИ ---
@export var current_day: int = 1

@export_group("Масштабирование от дня")
@export var base_corridor_count: int = 40
@export var corridors_per_day: int = 10

@export var base_room_count: int = 4
@export var rooms_per_day: int = 2

@export var base_max_room_count: int = 8
@export var max_rooms_per_day: int = 3

@export_group("Лут: комнаты и коридоры")
@export var base_loot_value: int = 500
@export var loot_value_per_day: int = 250
@export_range(0.0, 1.0) var room_loot_share: float = 0.85       # 85% денег лута идёт в комнаты
@export_range(0.0, 1.0) var corridor_loot_chance: float = 0.08  # Маленький шанс лута в клетке коридора
@export var max_loot_per_room: int = 4                         # Сколько предметов макс. в одной комнате

@export_group("Настройки сетки")
@export var grid_size: Vector2i = Vector2i(20, 20)
@export var cell_size: float = 4.0
@export_range(0.05, 0.95) var fill_ratio: float = 0.5
@export var floor_height: float = 0.2
@export var entrance_cell_override: Vector2i = Vector2i(-1, -1)

@export_group("Форма коридоров и комнат")
@export_range(0.0, 1.0) var chance_straight: float = 0.6
@export_range(0.0, 1.0) var chance_turn: float = 0.25
@export_range(0.0, 1.0) var chance_split: float = 0.15
@export_range(0.0, 1.0) var room_side_chance: float = 0.9

@export_group("Ориентация префабов")
## С какой стороны у room_4x4.tscn находится дверь при 0° поворота.
## N = (0, -1), E = (1, 0), S = (0, 1), W = (-1, 0)
@export var room_base_door: Vector2i = Vector2i(0, -1)
## Доп. поворот для коридорных префабов, если они у тебя нарисованы повёрнутыми
@export var corridor_base_offset_deg: float = 0.0

@export_group("Безопасная зона")
@export var safe_radius_from_entrance: int = 4

@export_group("Освещение")
## Префаб лампы (корневой Node3D + внутри OmniLight3D/SpotLight3D и модель лампочки)
@export var lamp_prefab: PackedScene
@export_range(0.0, 1.0) var lamp_room_chance: float = 0.5
@export_range(0.0, 1.0) var lamp_corridor_chance: float = 0.2
@export var lamp_offset: Vector3 = Vector3(0.0, 2.6, 0.0)
@export var enable_light_shadows: bool = true

@export_group("Префабы бункера (7 шт)")
@export var prefab_entrance: PackedScene
@export var prefab_room: PackedScene
@export var prefab_corridor_dead_end: PackedScene
@export var prefab_corridor_straight: PackedScene
@export var prefab_corridor_turn: PackedScene
@export var prefab_corridor_t: PackedScene
@export var prefab_corridor_cross: PackedScene

@export_group("Связи и Тесты")
@export var monster_spawner_path: NodePath
@export var use_random_seed: bool = true
@export var manual_seed: int = 12345
@export var run_test_mode: bool = false
@export var test_iterations: int = 10

var grid: Dictionary = {}               # Vector2i -> "entrance" | "corridor" | "room"
var room_door_dirs: Dictionary = {}     # Vector2i (клетка комнаты) -> Vector2i (направление к коридору)
var loot_items: Array[Dictionary] = []  # Список предметов лута
var lamps_data: Array[Vector2i] = []
var valid_monster_spawns: Array[Vector2i] = []
var entrance_cell: Vector2i = Vector2i.ZERO
var current_seed: int = 0

# Проходимые типы клеток (лут больше НЕ меняет тип клетки)
const PASSABLE: Array[String] = ["corridor", "room", "entrance"]

# Маска соседей: N=1, E=2, S=4, W=8 -> угол для коридорных префабов
const MASK_ROTATION := {
	1: 0.0, 2: -90.0, 4: 180.0, 8: 90.0,
	5: 0.0, 10: 90.0,
	3: 0.0, 6: -90.0, 12: 180.0, 9: 90.0,
	7: 0.0, 14: -90.0, 13: 180.0, 11: 90.0,
	15: 0.0,
}

# --- БАЗА ПРЕДМЕТОВ ---
var loot_db = [
	{"name": "Металлолом", "min_val": 5, "max_val": 20, "weight": 100, "min_day": 1, "color": Color(0.6, 0.6, 0.6)},
	{"name": "Медный провод", "min_val": 30, "max_val": 80, "weight": 60, "min_day": 1, "color": Color(0.8, 0.4, 0.1)},
	{"name": "Ящик с инструментами", "min_val": 80, "max_val": 200, "weight": 40, "min_day": 1, "color": Color(0.4, 0.5, 0.7)},
	{"name": "Магнитола", "min_val": 150, "max_val": 300, "weight": 30, "min_day": 2, "color": Color(0.2, 0.6, 0.9)},
	{"name": "Аккумулятор", "min_val": 400, "max_val": 600, "weight": 15, "min_day": 3, "color": Color(0.1, 0.9, 0.2)},
	{"name": "Золотая цепочка", "min_val": 1000, "max_val": 2500, "weight": 5, "min_day": 4, "color": Color(1.0, 0.9, 0.0)},
]

func _ready() -> void:
	_ensure_prefabs()
	if run_test_mode:
		_run_test_batch()
	else:
		_run_generation()

func _ensure_prefabs() -> void:
	if prefab_entrance == null:
		prefab_entrance = load("res://Prefabs/Bunker/entrance_4x4.tscn")
	if prefab_room == null:
		prefab_room = load("res://Prefabs/Bunker/room_4x4.tscn")
	if prefab_corridor_dead_end == null:
		prefab_corridor_dead_end = load("res://Prefabs/Bunker/corridor_dead_end.tscn")
	if prefab_corridor_straight == null:
		prefab_corridor_straight = load("res://Prefabs/Bunker/corridor_straight.tscn")
	if prefab_corridor_turn == null:
		prefab_corridor_turn = load("res://Prefabs/Bunker/corridor_turn.tscn")
	if prefab_corridor_t == null:
		prefab_corridor_t = load("res://Prefabs/Bunker/corridor_t.tscn")
	if prefab_corridor_cross == null:
		prefab_corridor_cross = load("res://Prefabs/Bunker/corridor_cross.tscn")

func _run_generation() -> void:
	current_seed = randi() if use_random_seed else manual_seed
	generate(current_seed)

func _run_test_batch() -> void:
	print("\n================ ТЕСТИРОВАНИЕ ГЕНЕРАЦИИ ================")
	for i in range(test_iterations):
		var test_seed: int = randi() if use_random_seed else manual_seed + i
		current_day = (i % 5) + 1
		print("\n--- Генерация #", i + 1, " (Сид: ", test_seed, ", День: ", current_day, ") ---")
		generate(test_seed, false)
	print("\n================ ТЕСТ ЗАВЕРШЁН ================\n")

func generate(seed_val: int, spawn_meshes: bool = true) -> void:
	current_seed = seed_val
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	grid.clear()
	room_door_dirs.clear()
	loot_items.clear()
	lamps_data.clear()
	valid_monster_spawns.clear()

	if spawn_meshes:
		_clear_visuals()

	var target_corridors: int = base_corridor_count + (current_day - 1) * corridors_per_day
	var min_rooms: int = base_room_count + (current_day - 1) * rooms_per_day
	var max_rooms: int = base_max_room_count + (current_day - 1) * max_rooms_per_day
	var target_loot_money: int = base_loot_value + (current_day - 1) * loot_value_per_day

	var max_cells: int = int(float(grid_size.x * grid_size.y) * clampf(fill_ratio, 0.05, 0.95))
	target_corridors = mini(target_corridors, int(float(max_cells) * 0.6))

	var entrance: Vector2i = _place_entrance(rng)
	var corridors: Array[Vector2i] = _grow_corridors(entrance, target_corridors, max_cells, rng)
	var rooms: Array[Vector2i] = _place_rooms_beside(corridors, min_rooms, max_rooms, max_cells, rng)

	_generate_loot(corridors, rooms, target_loot_money, entrance, rng)
	_find_monster_spawn_points(rooms, entrance)
	_place_lamps(corridors, rooms, rng)

	_print_grid()
	_validate_connectivity(target_loot_money)

	if spawn_meshes:
		_spawn_visuals()
		_trigger_spawner(entrance)

# --- ВХОД В ЦЕНТРЕ ---
func _place_entrance(_rng: RandomNumberGenerator) -> Vector2i:
	if entrance_cell_override.x >= 0 and entrance_cell_override.y >= 0:
		entrance_cell = Vector2i(
			clampi(entrance_cell_override.x, 1, grid_size.x - 2),
			clampi(entrance_cell_override.y, 1, grid_size.y - 2)
		)
	else:
		entrance_cell = Vector2i(grid_size.x / 2, grid_size.y / 2)
	grid[entrance_cell] = "entrance"
	return entrance_cell

func get_entrance_local_position() -> Vector3:
	return Vector3(entrance_cell.x * cell_size, 0.0, entrance_cell.y * cell_size)

func _shuffle_with_rng(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp

# --- КОРИДОРЫ ---
func _grow_corridors(start: Vector2i, target_count: int, max_cells: int, rng: RandomNumberGenerator) -> Array[Vector2i]:
	var corridors: Array[Vector2i] = []
	var heads: Array[Dictionary] = []

	var initial_dirs: Array[Vector2i] = [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]
	_shuffle_with_rng(initial_dirs, rng)

	for d in initial_dirs:
		if corridors.size() >= target_count or grid.size() >= max_cells:
			break
		var next_pos: Vector2i = start + d
		if _can_place_corridor(next_pos, start):
			grid[next_pos] = "corridor"
			corridors.append(next_pos)
			heads.append({"pos": next_pos, "dir": d})

	while not heads.is_empty() and corridors.size() < target_count and grid.size() < max_cells:
		var next_heads: Array[Dictionary] = []

		for head in heads:
			if corridors.size() >= target_count or grid.size() >= max_cells:
				break

			var pos: Vector2i = head["pos"]
			var dir: Vector2i = head["dir"]
			var next_pos: Vector2i = pos + dir

			if _can_place_corridor(next_pos, pos):
				grid[next_pos] = "corridor"
				corridors.append(next_pos)

				var total_chance: float = chance_straight + chance_turn + chance_split
				if total_chance <= 0.0:
					total_chance = 1.0
				var roll: float = rng.randf() * total_chance

				if roll < chance_straight:
					next_heads.append({"pos": next_pos, "dir": dir})
				elif roll < chance_straight + chance_turn:
					var left_dir := Vector2i(-dir.y, dir.x)
					var right_dir := Vector2i(dir.y, -dir.x)
					var turn_dirs: Array[Vector2i] = [left_dir, right_dir]
					_shuffle_with_rng(turn_dirs, rng)
					next_heads.append({"pos": next_pos, "dir": turn_dirs[0]})
				else:
					var left_dir := Vector2i(-dir.y, dir.x)
					var right_dir := Vector2i(dir.y, -dir.x)
					next_heads.append({"pos": next_pos, "dir": dir})

					var side_dirs: Array[Vector2i] = [left_dir, right_dir]
					_shuffle_with_rng(side_dirs, rng)
					for s_dir in side_dirs:
						var sp: Vector2i = next_pos + s_dir
						if _can_place_corridor(sp, next_pos):
							grid[sp] = "corridor"
							corridors.append(sp)
							next_heads.append({"pos": sp, "dir": s_dir})
							break
			else:
				var left_dir := Vector2i(-dir.y, dir.x)
				var right_dir := Vector2i(dir.y, -dir.x)
				var turn_dirs: Array[Vector2i] = [left_dir, right_dir]
				_shuffle_with_rng(turn_dirs, rng)

				for t_dir in turn_dirs:
					var tp: Vector2i = pos + t_dir
					if _can_place_corridor(tp, pos):
						grid[tp] = "corridor"
						corridors.append(tp)
						next_heads.append({"pos": tp, "dir": t_dir})
						break
		heads = next_heads
	return corridors

func _can_place_corridor(pos: Vector2i, parent: Vector2i) -> bool:
	if not _is_in_bounds(pos) or grid.has(pos):
		return false
	var dirs: Array[Vector2i] = [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]
	for d in dirs:
		var neighbor: Vector2i = pos + d
		if neighbor == parent:
			continue
		if grid.has(neighbor) and grid[neighbor] in ["corridor", "entrance"]:
			return false
	return true

# --- КОМНАТЫ ---
func _count_adjacent_passable(cell: Vector2i) -> int:
	var c := 0
	for d in [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]:
		var n: Vector2i = cell + d
		if grid.has(n) and PASSABLE.has(grid[n]):
			c += 1
	return c

func _get_adjacent_passable_dir(cell: Vector2i) -> Vector2i:
	for d in [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]:
		var n: Vector2i = cell + d
		if grid.has(n) and PASSABLE.has(grid[n]):
			return d
	return Vector2i.ZERO

func _place_rooms_beside(corridors: Array[Vector2i], min_rooms: int, max_rooms: int, _max_cells: int, rng: RandomNumberGenerator) -> Array[Vector2i]:
	var directions: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	var placed_rooms: Array[Vector2i] = []
	var candidates: Array[Vector2i] = []

	for c_pos in corridors:
		var dirs: Array[Vector2i] = directions.duplicate()
		_shuffle_with_rng(dirs, rng)
		for dir in dirs:
			var next: Vector2i = c_pos + dir
			if _is_in_bounds(next) and not grid.has(next):
				candidates.append(next)

	_shuffle_with_rng(candidates, rng)

	for cand in candidates:
		if placed_rooms.size() >= max_rooms:
			break

		# Комната с одной дверью ставится только в тупик (ровно 1 сосед-коридор)
		if _count_adjacent_passable(cand) != 1:
			continue

		var dir_to_corr: Vector2i = _get_adjacent_passable_dir(cand)
		if dir_to_corr == Vector2i.ZERO:
			continue

		if placed_rooms.size() < min_rooms or rng.randf() < room_side_chance:
			grid[cand] = "room"
			room_door_dirs[cand] = dir_to_corr
			placed_rooms.append(cand)

	return placed_rooms

# --- ЛУТ (ОТДЕЛЬНЫЙ СПИСОК, БЕЗ ПЕРЕЗАПИСИ GRID) ---
func _roll_item(available_db: Array, dist_ratio: float, rng: RandomNumberGenerator) -> Dictionary:
	var total_weight := 0.0
	var weighted_db: Array = []

	for item in available_db:
		var w: float = float(item["weight"])
		var max_val: int = int(item["max_val"])
		var min_val: int = int(item["min_val"])
		if max_val < 100:
			w *= lerpf(5.0, 0.1, dist_ratio)
		elif min_val > 300:
			w *= lerpf(0.0, 8.0, dist_ratio)
		else:
			w *= lerpf(1.0, 2.0, dist_ratio)

		if w > 0.01:
			weighted_db.append({"item": item, "w": w})
			total_weight += w

	if total_weight <= 0.0 or weighted_db.is_empty():
		return {}

	var roll: float = rng.randf() * total_weight
	var chosen_item: Dictionary = weighted_db[0]["item"]
	var current_w := 0.0
	for entry in weighted_db:
		current_w += float(entry["w"])
		if roll <= current_w:
			chosen_item = entry["item"]
			break

	var val: int = rng.randi_range(int(chosen_item["min_val"]), int(chosen_item["max_val"]))
	return {
		"val": val,
		"color": chosen_item["color"],
		"name": chosen_item["name"],
	}

func _generate_loot(corridors: Array[Vector2i], rooms: Array[Vector2i], target_money: int, entrance: Vector2i, rng: RandomNumberGenerator) -> void:
	if target_money <= 0:
		return

	var available_db: Array = []
	for item in loot_db:
		if current_day >= int(item["min_day"]):
			available_db.append(item)
	if available_db.is_empty():
		return

	var max_dist: float = 1.0
	for c in corridors:
		var d: float = float(c.distance_to(entrance))
		if d > max_dist:
			max_dist = d

	var current_total_money := 0

	# 1. Основная часть лута — в комнатах (несколько предметов на комнату)
	var room_budget: int = int(float(target_money) * clampf(room_loot_share, 0.0, 1.0))
	if not rooms.is_empty() and room_budget > 0:
		# Слоты: каждая комната даёт до max_loot_per_room позиций со смещением
		var room_slots: Array[Dictionary] = []
		for r in rooms:
			var count: int = rng.randi_range(1, maxi(1, max_loot_per_room))
			for i in range(count):
				var offset := Vector3(
					rng.randf_range(-1.2, 1.2),
					0.0,
					rng.randf_range(-1.2, 1.2)
				)
				room_slots.append({"cell": r, "offset": offset})

		_shuffle_with_rng(room_slots, rng)

		for slot in room_slots:
			if current_total_money >= room_budget:
				break
			var cell: Vector2i = slot["cell"]
			var dist_ratio: float = float(cell.distance_to(entrance)) / max_dist
			var rolled: Dictionary = _roll_item(available_db, dist_ratio, rng)
			if rolled.is_empty():
				continue

			var val: int = int(rolled["val"])
			var remaining: int = room_budget - current_total_money
			if val > remaining:
				val = remaining
			if val <= 0:
				break

			loot_items.append({
				"cell": cell,
				"offset": slot["offset"],
				"val": val,
				"color": rolled["color"],
				"name": rolled["name"],
				"in_room": true,
			})
			current_total_money += val

	# 2. Остаток (малая часть) — в коридорах с маленьким шансом
	var corridor_pool: Array[Vector2i] = corridors.duplicate()
	_shuffle_with_rng(corridor_pool, rng)

	for cell in corridor_pool:
		if current_total_money >= target_money:
			break
		if rng.randf() > corridor_loot_chance:
			continue

		var dist_ratio: float = float(cell.distance_to(entrance)) / max_dist
		var rolled: Dictionary = _roll_item(available_db, dist_ratio, rng)
		if rolled.is_empty():
			continue

		var val: int = int(rolled["val"])
		var remaining: int = target_money - current_total_money
		if val > remaining:
			val = remaining
		if val <= 0:
			break

		loot_items.append({
			"cell": cell,
			"offset": Vector3.ZERO,
			"val": val,
			"color": rolled["color"],
			"name": rolled["name"],
			"in_room": false,
		})
		current_total_money += val

# --- ТОЧКИ СПАВНА МОНСТРОВ ---
func _find_monster_spawn_points(rooms: Array[Vector2i], entrance: Vector2i) -> void:
	valid_monster_spawns.clear()
	for room in rooms:
		if room.distance_squared_to(entrance) >= safe_radius_from_entrance * safe_radius_from_entrance:
			valid_monster_spawns.append(room)

# --- ЗАПУСК СПАВНЕРА ---
func _trigger_spawner(entrance_pos: Vector2i) -> void:
	if monster_spawner_path.is_empty():
		return
	var spawner = get_node_or_null(monster_spawner_path)
	if spawner and spawner.has_method("setup"):
		spawner.setup(valid_monster_spawns, cell_size, floor_height, entrance_pos)

# --- ЛАМПЫ ---
func _place_lamps(corridors: Array[Vector2i], rooms: Array[Vector2i], rng: RandomNumberGenerator) -> void:
	# В комнатах лампа теперь тоже ставится по шансу
	for room in rooms:
		if rng.randf() < lamp_room_chance:
			lamps_data.append(room)
	for corr in corridors:
		if rng.randf() < lamp_corridor_chance:
			lamps_data.append(corr)

func _is_in_bounds(pos: Vector2i) -> bool:
	return pos.x >= 0 and pos.x < grid_size.x and pos.y >= 0 and pos.y < grid_size.y

func _validate_connectivity(target_money: int) -> void:
	var visited := {}
	var queue: Array[Vector2i] = []

	for cell in grid:
		if grid[cell] == "entrance":
			var c: Vector2i = cell
			queue.append(c)
			visited[c] = true
			break
	if queue.is_empty():
		return

	while not queue.is_empty():
		var curr: Vector2i = queue.pop_front()
		for d in [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]:
			var next: Vector2i = curr + d
			if _is_in_bounds(next) and not visited.has(next) and grid.has(next) and PASSABLE.has(grid[next]):
				visited[next] = true
				queue.append(next)

	var total_loot_val := 0
	for data in loot_items:
		total_loot_val += int(data["val"])

	var room_count := 0
	for cell in grid:
		if grid[cell] == "room":
			room_count += 1

	print("УСПЕХ: День ", current_day, " | Комнат: ", room_count, " | Лута: $", total_loot_val, " / $", target_money, " | Предметов: ", loot_items.size(), " | Точек для мобов: ", valid_monster_spawns.size())

func _print_grid() -> void:
	for y in grid_size.y:
		var line := ""
		for x in grid_size.x:
			var pos := Vector2i(x, y)
			if grid.get(pos) == "entrance":
				line += "E"
			elif grid.get(pos) == "corridor":
				line += "C"
			elif grid.get(pos) == "room":
				line += "R"
			else:
				line += "."
		print(line)

# --- ОРИЕНТАЦИЯ ПРЕФАБОВ ---
func _dir_to_yaw_deg(dir: Vector2i) -> float:
	# В Godot локальный "север" (-Z) при повороте на θ даёт (-sin θ, -cos θ)
	return rad_to_deg(atan2(float(-dir.x), float(-dir.y)))

func _get_room_rotation_deg(cell: Vector2i) -> float:
	if not room_door_dirs.has(cell):
		return 0.0
	var desired_dir: Vector2i = room_door_dirs[cell]
	var target_deg: float = _dir_to_yaw_deg(desired_dir)
	var base_deg: float = _dir_to_yaw_deg(room_base_door)
	return target_deg - base_deg

func _get_neighbor_mask(cell: Vector2i) -> int:
	var mask := 0
	if grid.has(cell + Vector2i(0, -1)) and PASSABLE.has(grid[cell + Vector2i(0, -1)]):
		mask |= 1
	if grid.has(cell + Vector2i(1, 0)) and PASSABLE.has(grid[cell + Vector2i(1, 0)]):
		mask |= 2
	if grid.has(cell + Vector2i(0, 1)) and PASSABLE.has(grid[cell + Vector2i(0, 1)]):
		mask |= 4
	if grid.has(cell + Vector2i(-1, 0)) and PASSABLE.has(grid[cell + Vector2i(-1, 0)]):
		mask |= 8
	return mask

func _get_prefab_for_cell(cell_type: String, mask: int) -> PackedScene:
	if cell_type == "entrance":
		return prefab_entrance
	if cell_type == "room":
		return prefab_room
	match mask:
		1, 2, 4, 8:
			return prefab_corridor_dead_end
		5, 10:
			return prefab_corridor_straight
		3, 6, 12, 9:
			return prefab_corridor_turn
		7, 14, 13, 11:
			return prefab_corridor_t
		15:
			return prefab_corridor_cross
		_:
			return prefab_corridor_dead_end

# --- ВИЗУАЛИЗАЦИЯ ---
func _spawn_visuals() -> void:
	# 1. Префабы комнат/коридоров/входа
	for cell in grid:
		var cell_type: String = grid[cell]
		var mask: int = _get_neighbor_mask(cell)
		var prefab: PackedScene = _get_prefab_for_cell(cell_type, mask)

		if prefab != null:
			var inst := prefab.instantiate() as Node3D
			if inst != null:
				add_child(inst)
				inst.position = Vector3(float(cell.x) * cell_size, 0.0, float(cell.y) * cell_size)
				var rot_deg: float = 0.0
				if cell_type == "room":
					rot_deg = _get_room_rotation_deg(cell)
				elif cell_type != "entrance":
					rot_deg = float(MASK_ROTATION.get(mask, 0.0)) + corridor_base_offset_deg
				inst.rotation_degrees = Vector3(0.0, rot_deg, 0.0)

	# 2. Предметы лута
	for item in loot_items:
		var cell: Vector2i = item["cell"]
		var offset: Vector3 = item["offset"]
		var in_room: bool = bool(item["in_room"])
		var loot_val: int = int(item["val"])
		var loot_color: Color = item["color"]

		var mini_mesh := MeshInstance3D.new()
		var mini_box := BoxMesh.new()

		var scale_factor: float = clampf(float(loot_val) / 2000.0, 0.0, 1.0)
		var mini_size: float = lerpf(0.3, 1.2, scale_factor)

		mini_box.size = Vector3(mini_size, mini_size, mini_size)
		mini_mesh.mesh = mini_box

		var y_pos: float = floor_height + mini_size / 2.0
		mini_mesh.position = Vector3(
			float(cell.x) * cell_size + offset.x,
			y_pos,
			float(cell.y) * cell_size + offset.z
		)

		var mini_mat := StandardMaterial3D.new()
		mini_mat.albedo_color = loot_color
		mini_mat.emission_enabled = true
		mini_mat.emission = loot_color * 0.5
		mini_mesh.material_override = mini_mat
		add_child(mini_mesh)

	# 3. Лампы (через префаб, с шансом и тенями)
	for lamp_cell in lamps_data:
		var lamp_pos := Vector3(
			float(lamp_cell.x) * cell_size + lamp_offset.x,
			floor_height + lamp_offset.y,
			float(lamp_cell.y) * cell_size + lamp_offset.z
		)

		if lamp_prefab != null:
			var lamp_inst := lamp_prefab.instantiate() as Node3D
			if lamp_inst != null:
				add_child(lamp_inst)
				lamp_inst.position = lamp_pos
				# Прокидываем настройку теней внутрь префаба
				var lights: Array[Node] = lamp_inst.find_children("*", "Light3D", true, false)
				for node in lights:
					if node is Light3D:
						(node as Light3D).shadow_enabled = enable_light_shadows
		else:
			# Fallback, если префаб лампы ещё не назначен в инспекторе
			var light := OmniLight3D.new()
			light.position = lamp_pos
			light.light_color = Color(1.0, 0.9, 0.6)
			light.light_energy = 2.0
			light.omni_range = cell_size * 1.8
			light.shadow_enabled = enable_light_shadows
			add_child(light)

func _clear_visuals() -> void:
	for child in get_children():
		child.queue_free()
