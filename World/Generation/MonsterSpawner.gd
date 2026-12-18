# Scripts/Generation/MonsterSpawner.gd
extends Node3D

@export_group("Окружение и Сложность")
@export var current_day: int = 1
@export_enum("Garages", "Hospital", "Forest", "Factory") var biome: String = "Garages"
@export_enum("Clear", "Rain", "Fog", "Storm") var weather: String = "Clear"

@export_group("Стартовый спавн")
@export var initial_spawn_count: int = 2             # Сколько мобов заспавнить сразу
@export var initial_spawn_delay: float = 3.0         # Через сколько секунд после старта

@export_group("Система Угрозы (Threat)")
@export var base_passive_threat_per_sec: float = 0.8 
@export var threat_decay_per_sec: float = 0.3
@export var initial_delay: float = 5.0               
@export var max_threat_cap: float = 100.0

@export_group("Лимиты Спавна")
@export var max_alive_monsters: int = 15

@export_group("Типы Монстров")
@export var monster_tiers: Array[Dictionary] = [
	{"name": "Крыса-мутант", "cost": 10, "min_day": 1, "allowed_biomes": ["Garages", "Hospital", "Factory"], "color": Color(0.6, 0.4, 0.2), "radius": 0.4},
	{"name": "Топтун", "cost": 25, "min_day": 2, "allowed_biomes": ["Garages", "Forest", "Factory"], "color": Color(1.0, 0.2, 0.0), "radius": 0.7},
	{"name": "Бракен", "cost": 50, "min_day": 4, "allowed_biomes": [], "color": Color(0.5, 0.0, 0.5), "radius": 0.9},
]

var _current_threat: float = 0.0
var _elapsed_time: float = 0.0
var _spawn_points: Array[Vector2i] = []
var _occupied: Dictionary = {}
var _cell_size: float = 4.0
var _floor_y: float = 1.2
var _active: bool = false
var _alive_count: int = 0

signal threat_changed(threat: float, elapsed: float, max_cap: float)

func setup(spawn_points: Array[Vector2i], cell_size: float, floor_y: float, entrance_pos: Vector2i) -> void:
	_clear_monsters()
	
	# Сортируем точки спавна: дальние от входа идут первыми
	spawn_points.sort_custom(func(a, b): 
		return a.distance_squared_to(entrance_pos) > b.distance_squared_to(entrance_pos)
	)
	
	_spawn_points = spawn_points.duplicate()
	_cell_size = cell_size
	_floor_y = floor_y
	_current_threat = 0.0
	_elapsed_time = 0.0
	_occupied.clear()
	_alive_count = 0
	_active = true
	
	print("[Spawner] Активирован. Биом: %s | Погода: %s | День: %d" % [biome, weather, current_day])
	
	# Запускаем стартовый спавн (он асинхронный)
	_start_initial_spawn()

func _start_initial_spawn() -> void:
	if initial_spawn_count <= 0: return
	
	await get_tree().create_timer(initial_spawn_delay).timeout
	if not _active: return
	
	var basic_tier = monster_tiers[0]
	for tier in monster_tiers:
		if tier.cost < basic_tier.cost:
			basic_tier = tier
			
	var spawned = 0
	for i in range(min(initial_spawn_count, _spawn_points.size())):
		var point = _spawn_points[i]
		if not _occupied.has(point):
			_spawn_monster(basic_tier, point)
			spawned += 1
			
	print("[Spawner] Стартовый спавн: %d мобов на краях карты." % spawned)

func _process(delta: float) -> void:
	if not _active: return
	
	_elapsed_time += delta
	threat_changed.emit(_current_threat, _elapsed_time, max_threat_cap)
	
	# Жёсткий блок пассивного накопления в начале
	if _elapsed_time < initial_delay: return
	
	var current_rate = _get_modified_passive_rate()
	var passive_gain = current_rate * delta
	var decay = threat_decay_per_sec * delta
	
	_current_threat = clamp(_current_threat + (passive_gain - decay), 0.0, max_threat_cap)
	_try_spawn()

func _get_modified_passive_rate() -> float:
	var rate = base_passive_threat_per_sec
	rate *= (1.0 + (current_day - 1) * 0.15)
	
	match biome:
		"Factory": rate *= 1.2
		"Garages": rate *= 1.0
		"Hospital": rate *= 0.9
		"Forest": rate *= 1.1
		
	match weather:
		"Storm": rate *= 1.5
		"Fog": rate *= 1.2
		"Rain": rate *= 0.8
		"Clear": rate *= 1.0

	# Погодный множитель из единого профиля GameCatalog/WeatherSystem
	if has_node("/root/WeatherSystem"):
		rate *= $"/root/WeatherSystem".get_threat_multiplier()
	return rate

func add_action_threat(base_amount: float) -> void:
	if not _active: return
	var day_mult = 1.0 + (current_day - 1) * 0.15
	_current_threat = min(_current_threat + (base_amount * day_mult), max_threat_cap)

func _try_spawn() -> void:
	var max_for_day = mini(3 + (current_day - 1), max_alive_monsters)
	if _alive_count >= max_for_day: return
	if _spawn_points.is_empty(): return
	
	var free_points: Array[Vector2i] = []
	for p in _spawn_points:
		if not _occupied.has(p): free_points.append(p)
	if free_points.is_empty(): return
	
	var available: Array = []
	for tier in monster_tiers:
		if current_day < tier.min_day: continue
		if tier.allowed_biomes.size() > 0 and not biome in tier.allowed_biomes: continue
		if _current_threat >= tier.cost: available.append(tier)
			
	if available.is_empty(): return
	
	available.sort_custom(func(a, b): return a.cost > b.cost)
	
	var chosen: Dictionary = available[0]
	if available.size() > 1 and randf() < 0.2:
		chosen = available[1]
		
	_current_threat -= chosen.cost
	_spawn_monster(chosen, free_points.pick_random())

func _spawn_monster(tier: Dictionary, cell: Vector2i) -> void:
	var mesh := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = tier.radius
	sphere.height = tier.radius * 2.0
	mesh.mesh = sphere
	
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tier.color
	mat.emission_enabled = true
	mat.emission = tier.color * 0.4
	mesh.material_override = mat
	
	var y = _floor_y + tier.radius + 0.1
	mesh.position = Vector3(cell.x * _cell_size, y, cell.y * _cell_size)
	mesh.name = "Monster_%s_%d" % [tier.name, int(_elapsed_time)]
	
	_occupied[cell] = true
	_alive_count += 1
	add_child(mesh)
	print("[Spawner] Заспавнен %s (Угроза: %.1f)" % [tier.name, _current_threat])

func _clear_monsters() -> void:
	for child in get_children(): child.queue_free()
	_alive_count = 0
	_occupied.clear()
