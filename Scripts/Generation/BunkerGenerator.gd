# Scripts/Generation/LocationGenerator.gd
extends Node3D

# --- НАСТРОЙКИ ДНЯ / СЛОЖНОСТИ ---
@export var current_day: int = 1

@export_group("Масштабирование от дня")
@export var base_corridor_count: int = 40            # УМЕНЬШИЛ (было 60, чтобы не было лабиринта)
@export var corridors_per_day: int = 10

@export var base_room_count: int = 4                 # Мин. комнат на 1-й день
@export var rooms_per_day: int = 2                   # +2 комнаты к минимуму за день

@export var base_max_room_count: int = 8             # Макс. комнат на 1-й день
@export var max_rooms_per_day: int = 3               # +3 комнаты к максимуму за день

# --- УПРАВЛЕНИЕ СУММОЙ ЛУТА ---
@export var base_loot_value: int = 500               # Сумма лута на 1-й день
@export var loot_value_per_day: int = 250            # Прибавка к сумме за день
@export_range(0.0, 1.0) var loot_in_room_chance: float = 0.5 # Шанс спавна лута именно в комнате

@export_group("Настройки сетки")
@export var grid_size: Vector2i = Vector2i(20, 20)
@export var cell_size: float = 4.0
@export_range(0.05, 0.95) var fill_ratio: float = 0.5

@export_group("Форма коридоров и комнат")
@export_range(0.0, 1.0) var chance_straight: float = 0.6
@export_range(0.0, 1.0) var chance_turn: float = 0.25
@export_range(0.0, 1.0) var chance_split: float = 0.15
@export_range(0.0, 1.0) var room_side_chance: float = 0.9 # Шанс появления доп. комнат (сверх минимума)

@export_group("Безопасная зона")
@export var safe_radius_from_entrance: int = 4

@export_group("Освещение")
@export_range(0.0, 1.0) var lamp_corridor_chance: float = 0.2
@export var enable_light_shadows: bool = false

@export_group("Связи и Тесты")
@export var monster_spawner_path: NodePath
@export var use_random_seed: bool = true
@export var manual_seed: int = 12345
@export var run_test_mode: bool = false
@export var test_iterations: int = 10

var grid: Dictionary = {}
var loot_data: Dictionary = {}
var lamps_data: Array[Vector2i] = []
var valid_monster_spawns: Array[Vector2i] = []
var current_seed: int = 0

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
	if run_test_mode:
		_run_test_batch()
	else:
		_run_generation()

func _run_generation() -> void:
	current_seed = randi() if use_random_seed else manual_seed
	generate(current_seed)

func _run_test_batch() -> void:
	print("\n================ ТЕСТИРОВАНИЕ ГЕНЕРАЦИИ ================")
	for i in range(test_iterations):
		var test_seed = randi() if use_random_seed else manual_seed + i
		current_day = (i % 5) + 1
		print("\n--- Генерация #", i + 1, " (Сид: ", test_seed, ", День: ", current_day, ") ---")
		generate(test_seed, false)
	print("\n================ ТЕСТ ЗАВЕРШЁН ================\n")

func generate(seed_val: int, spawn_meshes: bool = true) -> void:
	current_seed = seed_val
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	grid.clear()
	loot_data.clear()
	lamps_data.clear()
	valid_monster_spawns.clear()
	
	if spawn_meshes:
		_clear_visuals()

	# Вычисляем цели по формулам
	var target_corridors = base_corridor_count + (current_day - 1) * corridors_per_day
	var min_rooms = base_room_count + (current_day - 1) * rooms_per_day
	var max_rooms = base_max_room_count + (current_day - 1) * max_rooms_per_day
	var target_loot_money = base_loot_value + (current_day - 1) * loot_value_per_day
	
	var max_cells = int(grid_size.x * grid_size.y * clamp(fill_ratio, 0.05, 0.95))
	target_corridors = mini(target_corridors, int(max_cells * 0.6))

	var entrance = _place_entrance(rng)
	var corridors = _grow_corridors(entrance, target_corridors, max_cells, rng)
	
	# Передаем min_rooms и max_rooms
	var rooms = _place_rooms_beside(corridors, min_rooms, max_rooms, max_cells, rng)
	
	_generate_loot(corridors, rooms, target_loot_money, entrance, rng) 
	_find_monster_spawn_points(rooms, entrance)
	_place_lamps(corridors, rooms, rng)

	_print_grid()
	_validate_connectivity(target_loot_money)
	
	if spawn_meshes:
		_spawn_visuals()
		_trigger_spawner(entrance)

# --- ВХОД ---
func _place_entrance(rng: RandomNumberGenerator) -> Vector2i:
	var margin := 2
	var pos := Vector2i(
		rng.randi_range(margin, grid_size.x - 1 - margin),
		rng.randi_range(margin, grid_size.y - 1 - margin)
	)
	grid[pos] = "entrance"
	return pos

# --- КОРИДОРЫ ---
func _grow_corridors(start: Vector2i, target_count: int, max_cells: int, rng: RandomNumberGenerator) -> Array[Vector2i]:
	var corridors: Array[Vector2i] = []
	var heads: Array[Dictionary] = []
	
	var initial_dirs = [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]
	initial_dirs.shuffle()
	heads.append({"pos": start, "dir": initial_dirs[0]})
	
	while not heads.is_empty() and corridors.size() < target_count and grid.size() < max_cells:
		var next_heads: Array[Dictionary] = []
		
		for head in heads:
			if corridors.size() >= target_count or grid.size() >= max_cells: break
				
			var pos: Vector2i = head.pos
			var dir: Vector2i = head.dir
			var next_pos = pos + dir
			
			if _can_place_corridor(next_pos, pos):
				grid[next_pos] = "corridor"
				corridors.append(next_pos)
				
				var total_chance = chance_straight + chance_turn + chance_split
				if total_chance <= 0: total_chance = 1.0
				var roll = rng.randf() * total_chance
				
				if roll < chance_straight:
					next_heads.append({"pos": next_pos, "dir": dir})
				elif roll < chance_straight + chance_turn:
					var left_dir = Vector2i(-dir.y, dir.x)
					var right_dir = Vector2i(dir.y, -dir.x)
					var turn_dirs = [left_dir, right_dir]
					turn_dirs.shuffle()
					next_heads.append({"pos": next_pos, "dir": turn_dirs[0]})
				else:
					var left_dir = Vector2i(-dir.y, dir.x)
					var right_dir = Vector2i(dir.y, -dir.x)
					next_heads.append({"pos": next_pos, "dir": dir})
					
					var side_dirs = [left_dir, right_dir]
					side_dirs.shuffle()
					for s_dir in side_dirs:
						if _can_place_corridor(next_pos + s_dir, next_pos):
							grid[next_pos + s_dir] = "corridor"
							corridors.append(next_pos + s_dir)
							next_heads.append({"pos": next_pos + s_dir, "dir": s_dir})
							break
			else:
				var left_dir = Vector2i(-dir.y, dir.x)
				var right_dir = Vector2i(dir.y, -dir.x)
				var turn_dirs = [left_dir, right_dir]
				turn_dirs.shuffle()
				
				for t_dir in turn_dirs:
					if _can_place_corridor(pos + t_dir, pos):
						grid[pos + t_dir] = "corridor"
						corridors.append(pos + t_dir)
						next_heads.append({"pos": pos + t_dir, "dir": t_dir})
						break
		heads = next_heads
	return corridors

func _can_place_corridor(pos: Vector2i, parent: Vector2i) -> bool:
	if not _is_in_bounds(pos) or grid.has(pos): return false
	var dirs = [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]
	for d in dirs:
		var neighbor = pos + d
		if neighbor == parent: continue
		if grid.has(neighbor) and grid[neighbor] in ["corridor", "entrance", "loot"]:
			return false
	return true

# --- КОМНАТЫ ---
func _place_rooms_beside(corridors: Array[Vector2i], min_rooms: int, max_rooms: int, max_cells: int, rng: RandomNumberGenerator) -> Array[Vector2i]:
	var directions: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	var placed_rooms: Array[Vector2i] = []
	var candidates: Array[Vector2i] = []

	for c_pos in corridors:
		var dirs := directions.duplicate()
		dirs.shuffle()
		for dir in dirs:
			var next: Vector2i = c_pos + dir
			if _is_in_bounds(next) and not grid.has(next):
				candidates.append(next)

	candidates.shuffle()

	for cand in candidates:
		# НЕ проверяем max_cells здесь, чтобы комнаты могли появиться даже в плотном лабиринте
		if placed_rooms.size() >= max_rooms:
			break
			
		if placed_rooms.size() < min_rooms or rng.randf() < room_side_chance:
			grid[cand] = "room"
			placed_rooms.append(cand)
			
	return placed_rooms

# --- ЛУТ ---
func _generate_loot(corridors: Array[Vector2i], rooms: Array[Vector2i], target_money: int, entrance: Vector2i, rng: RandomNumberGenerator) -> void:
	if target_money <= 0: return
		
	var available_db = []
	for item in loot_db:
		if current_day >= item["min_day"]:
			available_db.append(item)
			
	if available_db.is_empty(): return

	var max_dist := 1.0
	for c in corridors:
		var d := c.distance_to(entrance)
		if d > max_dist: max_dist = d

	var corridor_pool: Array[Vector2i] = corridors.duplicate()
	var room_pool: Array[Vector2i] = rooms.duplicate()
	
	var current_total_money := 0
	
	while current_total_money < target_money:
		var use_room := false
		if not room_pool.is_empty() and (corridor_pool.is_empty() or rng.randf() < loot_in_room_chance):
			use_room = true
		elif corridor_pool.is_empty() and room_pool.is_empty():
			break 
			
		var cell: Vector2i
		if use_room:
			var idx = rng.randi_range(0, room_pool.size() - 1)
			cell = room_pool.pop_at(idx)
		else:
			var idx = rng.randi_range(0, corridor_pool.size() - 1)
			cell = corridor_pool.pop_at(idx)
			
		if grid.get(cell) == "loot": continue
		
		var dist_ratio := float(cell.distance_to(entrance)) / max_dist
		var total_weight := 0.0
		var weighted_db := []
		
		for item in available_db:
			var w = item["weight"]
			if item["max_val"] < 100: 
				w *= lerp(5.0, 0.1, dist_ratio)
			elif item["min_val"] > 300: 
				w *= lerp(0.0, 8.0, dist_ratio)
			else:
				w *= lerp(1.0, 2.0, dist_ratio)
				
			if w > 0.01:
				weighted_db.append({"item": item, "w": w})
				total_weight += w
				
		if total_weight <= 0: continue
		
		var roll = rng.randf() * total_weight
		var chosen_item = weighted_db[0]["item"]
		var current_w = 0.0
		for entry in weighted_db:
			current_w += entry["w"]
			if roll <= current_w:
				chosen_item = entry["item"]
				break
				
		var val = rng.randi_range(chosen_item["min_val"], chosen_item["max_val"])
		var remaining = target_money - current_total_money
		if val > remaining: val = remaining
		if val <= 0: break
		
		var offset := Vector3.ZERO
		if use_room:
			offset = Vector3(rng.randf_range(-1.2, 1.2), 0, rng.randf_range(-1.2, 1.2))
			
		grid[cell] = "loot"
		loot_data[cell] = {
			"val": val, 
			"color": chosen_item["color"], 
			"name": chosen_item["name"],
			"in_room": use_room,
			"offset": offset
		}
		current_total_money += val

# --- ТОЧКИ СПАВНА МОНСТРОВ ---
func _find_monster_spawn_points(rooms: Array[Vector2i], entrance: Vector2i) -> void:
	valid_monster_spawns.clear()
	for room in rooms:
		if room.distance_squared_to(entrance) >= safe_radius_from_entrance * safe_radius_from_entrance:
			valid_monster_spawns.append(room)

# --- ЗАПУСК СПАВНЕРА ---
func _trigger_spawner(entrance_pos: Vector2i) -> void:
	if monster_spawner_path.is_empty(): return
	var spawner = get_node_or_null(monster_spawner_path)
	if spawner and spawner.has_method("setup"):
		spawner.setup(valid_monster_spawns, cell_size, 1.2, entrance_pos)

# --- ЛАМПЫ ---
func _place_lamps(corridors: Array[Vector2i], rooms: Array[Vector2i], rng: RandomNumberGenerator) -> void:
	for room in rooms: lamps_data.append(room)
	for corr in corridors:
		if grid.get(corr) != "loot" and rng.randf() < lamp_corridor_chance:
			lamps_data.append(corr)

func _is_in_bounds(pos: Vector2i) -> bool:
	return pos.x >= 0 and pos.x < grid_size.x and pos.y >= 0 and pos.y < grid_size.y

func _validate_connectivity(target_money: int) -> void:
	var passable = ["corridor", "loot", "entrance", "room"]
	var visited = {}
	var queue = []
	
	for cell in grid:
		if grid[cell] == "entrance":
			queue.append(cell)
			visited[cell] = true
			break
	if queue.is_empty(): return

	while not queue.is_empty():
		var curr = queue.pop_front()
		for d in [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]:
			var next = curr + d
			if _is_in_bounds(next) and not visited.has(next) and grid.has(next) and grid[next] in passable:
				visited[next] = true
				queue.append(next)

	var total_loot_val = 0
	for data in loot_data.values(): total_loot_val += data["val"]
	
	var room_count = 0
	for cell in grid:
		if grid[cell] == "room": room_count += 1
		
	print("✅ УСПЕХ: День ", current_day, " | Комнат: ", room_count, " | Лута: $", total_loot_val, " / $", target_money, " | Точек для мобов: ", valid_monster_spawns.size())

func _print_grid() -> void:
	for y in grid_size.y:
		var line := ""
		for x in grid_size.x:
			var pos = Vector2i(x, y)
			if grid.get(pos) == "entrance": line += "E"
			elif grid.get(pos) == "corridor": line += "C"
			elif grid.get(pos) == "loot": line += "$"
			elif grid.get(pos) == "room": line += "R"
			else: line += "."
		print(line)

# --- ВИЗУАЛИЗАЦИЯ ---
func _spawn_visuals() -> void:
	for cell in grid:
		var cell_type: String = grid[cell]
		var height := 0.5
		var color := Color.GREEN

		if cell_type == "entrance":
			height = 1.8; color = Color(0.2, 0.4, 1.0)
		elif cell_type == "room":
			height = 1.2; color = Color(1.0, 0.2, 0.2)
		elif cell_type == "corridor" or cell_type == "loot":
			height = 0.2; color = Color(0.2, 0.8, 0.2)

		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(cell_size, height, cell_size)
		mesh.mesh = box
		mesh.position = Vector3(cell.x * cell_size, height / 2.0, cell.y * cell_size)

		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mesh.material_override = mat
		add_child(mesh)

		if cell_type == "loot":
			var data = loot_data.get(cell)
			if data:
				var loot_val = data["val"]
				var in_room = data.get("in_room", false)
				var offset = data.get("offset", Vector3.ZERO)
				
				var mini_mesh := MeshInstance3D.new()
				var mini_box := BoxMesh.new()
				
				var scale_factor = clamp(float(loot_val) / 2000.0, 0.0, 1.0) 
				var mini_size = lerp(0.3, 1.2, scale_factor)
				
				mini_box.size = Vector3(mini_size, mini_size, mini_size)
				mini_mesh.mesh = mini_box
				
				var y_pos = (1.2 if in_room else 0.2) + mini_size / 2.0
				
				var final_pos = Vector3(
					cell.x * cell_size + offset.x, 
					y_pos, 
					cell.y * cell_size + offset.z
				)
				
				mini_mesh.position = final_pos
				
				var mini_mat := StandardMaterial3D.new()
				mini_mat.albedo_color = data["color"]
				mini_mat.emission_enabled = true
				mini_mat.emission = data["color"] * 0.5
				mini_mesh.material_override = mini_mat
				add_child(mini_mesh)

	for lamp_cell in lamps_data:
		var light := OmniLight3D.new()
		light.position = Vector3(lamp_cell.x * cell_size, 3.0, lamp_cell.y * cell_size)
		light.light_color = Color(1.0, 0.9, 0.6)
		light.light_energy = 2.0
		light.omni_range = cell_size * 1.8
		light.shadow_enabled = enable_light_shadows
		add_child(light)

func _clear_visuals() -> void:
	for child in get_children(): child.queue_free()
