extends Node3D

@export var forest_gen: Node3D
@export var bunker_root: Node3D
@export var spawner: Node3D
@export var bunker_entrance: Node3D
@export var debug_seed: int = 12345

@export var underground_depth: float = 10.0
@export var hole_radius: float = 2.0
@export var floor_tile_height: float = 1.0
@export var shaft_clearance: float = 2.0

@export_group("Entrance Prefab")
## Префаб надземной части входа (площадка + киоск + крыша + жалюзи + свет киоска).
## Шахта, лестница и свет шахты достраиваются кодом на глубину underground_depth.
@export var entrance_structure_prefab: PackedScene
@export var entrance_structure_name: String = "BunkerEntranceStructure"
## Поворот структуры входа вокруг Y (в радианах). 0 = дверь смотрит на +Z (юг).
@export var entrance_rotation_y: float = 0.0

# =========================================================
# PLAYER SPAWN
# =========================================================

enum SpawnEdge {
	AUTO_NEAREST_TO_ENTRANCE, # ближайший к входу край карты
	OPPOSITE_TO_ENTRANCE,     # самый дальний от входа край
	NORTH_MINUS_Z,            # -Z
	SOUTH_PLUS_Z,             # +Z
	WEST_MINUS_X,             # -X
	EAST_PLUS_X               # +X
}

@export_group("Player Spawn")
## Префаб точки спавна игрока. Если пусто — используется существующая точка в сцене (группа player_spawn).
@export var player_spawn_prefab: PackedScene
## Ставить спавн на краю карты. Если выключить — ставится относительно входа (player_spawn_offset).
@export var spawn_on_map_edge: bool = true
## Какой край карты использовать.
@export var spawn_edge: SpawnEdge = SpawnEdge.AUTO_NEAREST_TO_ENTRANCE
## Отступ внутрь от края карты (в метрах).
@export var edge_margin: float = 5.0
## Отступ вдоль края относительно координаты входа (в метрах).
@export var entrance_offset_along_edge: float = 0.0
## Поднимать точку спавна на высоту поверхности рельефа.
@export var align_spawn_to_surface: bool = true
## На сколько метров выше поверхности ставить спавн.
@export var surface_clearance: float = 0.6
## Резервный размер карты (X — ширина, Y — глубина), если ForestGenerator не сообщает его сам.
@export var fallback_map_size: Vector2 = Vector2(100.0, 100.0)
## Резервный центр карты (X, Z), если ForestGenerator не сообщает его сам.
@export var fallback_map_center: Vector2 = Vector2.ZERO
## Смещение от входа для режима spawn_on_map_edge = false.
@export var player_spawn_offset: Vector3 = Vector3(0.0, 0.6, 4.0)

@export_group("Player")
## Префаб игрока (res://Prefabs/Player.tscn).
@export var player_prefab: PackedScene
## Если в сцене нет узла в группе "player" — создать из player_prefab.
@export var spawn_player_if_missing: bool = true
## Всегда создавать нового игрока (для тестов; старые удаляются).
@export var force_spawn_new_player: bool = false

var _player_spawn_instance: Node3D = null
var _player_spawn_name: String = "PlayerSpawnInstance"
var _player_instance: Node3D = null


func _ready() -> void:
	# Параметры забега из лобби (карта, сид, погода) имеют приоритет над экспортными
	var map_data := RunData.selected_map()
	if not map_data.is_empty():
		debug_seed = int(map_data.get("seed", debug_seed))
		if spawner and "biome" in spawner:
			spawner.set("biome", str(map_data.get("biome", spawner.get("biome"))))
	generate_world(debug_seed)


func generate_world(seed_val: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	# Погода: "random" или неизвестный id -> розыгрыш по таблице карты
	if RunData.weather == "random" or RunData.weather == "" or not GameCatalog.weather_profiles.has(RunData.weather):
		RunData.weather = GameCatalog.roll_weather(RunData.selected_map(), rng)
	if spawner and "weather" in spawner:
		spawner.set("weather", RunData.weather)

	var entrance_pos := Vector3(rng.randf_range(-15.0, 15.0), 0.0, rng.randf_range(-15.0, 15.0))
	if bunker_entrance:
		bunker_entrance.global_position = entrance_pos

	if forest_gen and forest_gen.has_method("generate"):
		forest_gen.generate(seed_val, entrance_pos)

	if bunker_root and bunker_root.has_method("generate"):
		bunker_root.generate(seed_val)

	var entrance_local := _find_bunker_entrance_local(bunker_root)
	print("WorldGenerator: entrance_pos=", entrance_pos, " entrance_local=", entrance_local)

	var tile_h: float = floor_tile_height
	if bunker_root and "floor_height" in bunker_root:
		tile_h = float(bunker_root.get("floor_height"))

	var bunker_origin := Vector3(
		entrance_pos.x - entrance_local.x,
		(entrance_pos.y - underground_depth) - tile_h,
		entrance_pos.z - entrance_local.z
	)

	if bunker_root:
		bunker_root.global_position = bunker_origin
	if spawner:
		spawner.global_position = bunker_origin

	_spawn_entrance_structure(entrance_pos)
	_spawn_player_point(entrance_pos)
	_spawn_and_place_player()

	# Погода и таймер забега — после того как мир собран
	if has_node("/root/WeatherSystem"):
		$"/root/WeatherSystem".apply_for_new_run()
		$"/root/WeatherSystem".bind_world(get_tree().current_scene if get_tree().current_scene else self)
	if has_node("/root/RunTimer"):
		$"/root/RunTimer".start_run()


# =========================================================
# ВХОД В БУНКЕР (префаб + динамическая шахта/лестница)
# =========================================================

func _spawn_entrance_structure(surface_pos: Vector3) -> void:
	var old := get_node_or_null(entrance_structure_name)
	if old:
		old.queue_free()

	if entrance_structure_prefab == null:
		push_warning("[WorldGenerator] entrance_structure_prefab не задан — используется встроенный fallback")
		_build_bunker_entrance(surface_pos, surface_pos.y - underground_depth)
		return

	var instance := entrance_structure_prefab.instantiate()
	instance.name = entrance_structure_name
	add_child(instance)
	instance.global_position = surface_pos
	instance.rotation.y = entrance_rotation_y

	_build_shaft_and_ladder(instance, underground_depth)


# =========================================================
# ДИНАМИЧЕСКАЯ ШАХТА + ЛЕСТНИЦА + СВЕТ ШАХТЫ
# =========================================================

func _create_ladder_zone(parent: Node3D, depth: float, shaft_half: float) -> void:
	var zone := Node3D.new()
	zone.name = "LadderZone"
	zone.add_to_group("ladder_zone")
	parent.add_child(zone)

	var ladder_z := -shaft_half + 0.08
	zone.position = Vector3(0.0, -depth * 0.5, ladder_z)

	var gt := parent.global_transform
	var anchor_world: Vector3 = gt * Vector3(0.0, 0.0, ladder_z)
	var top_y_world: float = (gt * Vector3(0.0, 0.30, ladder_z)).y
	var bottom_y_world: float = (gt * Vector3(0.0, -depth + 0.30, ladder_z)).y
	var exit_world: Vector3 = gt * Vector3(0.0, 0.38, -shaft_half - 0.55)

	zone.set_meta("anchor_xz", Vector2(anchor_world.x, anchor_world.z))
	zone.set_meta("top_y", top_y_world)
	zone.set_meta("bottom_y", bottom_y_world)
	zone.set_meta("top_exit_world", exit_world)


func _build_shaft_and_ladder(parent: Node3D, depth: float) -> void:
	if depth <= 0.1:
		return

	var dark_concrete := StandardMaterial3D.new()
	dark_concrete.albedo_color = Color(0.32, 0.32, 0.34)
	dark_concrete.roughness = 0.9
	dark_concrete.cull_mode = BaseMaterial3D.CULL_DISABLED

	var shaft_half: float = 0.7
	var shaft_wall_t: float = 0.15

	var shaft_wall_height: float = maxf(0.4, depth - shaft_clearance)
	var shaft_bottom_y: float = -shaft_wall_height
	var shaft_center_y: float = shaft_bottom_y * 0.5

	_add_static_box(parent, Vector3(0.0, shaft_center_y, -(shaft_half + shaft_wall_t * 0.5)),
		Vector3((shaft_half + shaft_wall_t) * 2.0, shaft_wall_height, shaft_wall_t), dark_concrete)
	_add_static_box(parent, Vector3(0.0, shaft_center_y, (shaft_half + shaft_wall_t * 0.5)),
		Vector3((shaft_half + shaft_wall_t) * 2.0, shaft_wall_height, shaft_wall_t), dark_concrete)
	_add_static_box(parent, Vector3(-(shaft_half + shaft_wall_t * 0.5), shaft_center_y, 0.0),
		Vector3(shaft_wall_t, shaft_wall_height, (shaft_half + shaft_wall_t) * 2.0), dark_concrete)
	_add_static_box(parent, Vector3((shaft_half + shaft_wall_t * 0.5), shaft_center_y, 0.0),
		Vector3(shaft_wall_t, shaft_wall_height, (shaft_half + shaft_wall_t) * 2.0), dark_concrete)

	_build_vertical_ladder(parent, shaft_half, -depth + 0.15, 0.95)

	var shaft_light := OmniLight3D.new()
	shaft_light.position = Vector3(0.0, -depth + shaft_clearance * 0.5, 0.0)
	shaft_light.light_color = Color(0.8, 0.88, 1.0)
	shaft_light.light_energy = 2.0
	shaft_light.omni_range = 8.0
	parent.add_child(shaft_light)

	_create_ladder_zone(parent, depth, shaft_half)


# =========================================================
# СПАВН ИГРОКА: ТОЧКА + ИНСТАНС ИГРОКА
# =========================================================

func _spawn_player_point(entrance_pos: Vector3) -> void:
	var existing_points := get_tree().get_nodes_in_group("player_spawn")
	var reuse_existing: Node3D = null

	if player_spawn_prefab == null:
		for n in existing_points:
			if n is Node3D and is_instance_valid(n) and n != _player_spawn_instance:
				reuse_existing = n
				break
		if reuse_existing != null:
			_player_spawn_instance = reuse_existing
			for n in existing_points:
				if n != null and is_instance_valid(n) and n != _player_spawn_instance:
					n.queue_free()
		elif _player_spawn_instance == null or not is_instance_valid(_player_spawn_instance):
			push_warning("[WorldGenerator] player_spawn_prefab не задан и точка спавна в сцене не найдена")
			return
	else:
		for n in existing_points:
			if n != null and is_instance_valid(n):
				n.queue_free()
		if _player_spawn_instance != null and is_instance_valid(_player_spawn_instance):
			_player_spawn_instance.queue_free()
			_player_spawn_instance = null

		var instance := player_spawn_prefab.instantiate()
		instance.name = _player_spawn_name
		add_child(instance)
		_player_spawn_instance = instance

	var pos: Vector3
	if spawn_on_map_edge:
		var rect := _get_map_rect_xz()
		var xz := _calculate_edge_spawn_xz(entrance_pos, rect)
		pos = Vector3(xz.x, entrance_pos.y, xz.y)
		print("WorldGenerator: map_rect=", rect, " edge_spawn_xz=", xz)
	else:
		var offset := player_spawn_offset.rotated(Vector3.UP, entrance_rotation_y)
		pos = entrance_pos + offset

	if align_spawn_to_surface:
		var surface_y := _get_surface_y(pos.x, pos.z, entrance_pos.y)
		pos.y = surface_y + surface_clearance

	_player_spawn_instance.global_position = pos
	print("WorldGenerator: player_spawn_pos=", pos)


func _spawn_and_place_player() -> void:
	var player: Node3D = null

	var players := get_tree().get_nodes_in_group("player")
	if not players.is_empty():
		player = players[0] as Node3D
		if force_spawn_new_player and player_prefab != null:
			for p in players:
				if p is Node3D and is_instance_valid(p):
					p.queue_free()
			player = null

	if player == null and spawn_player_if_missing and player_prefab != null:
		var inst := player_prefab.instantiate()
		if inst is Node3D:
			add_child(inst)
			player = inst as Node3D
			_player_instance = player
			if not player.is_in_group("player"):
				player.add_to_group("player")
			print("WorldGenerator: player instantiated from prefab")
		else:
			push_error("[WorldGenerator] player_prefab не является Node3D")
			inst.queue_free()
			return

	if player == null:
		push_warning("[WorldGenerator] Игрок не найден и не создан (player_prefab пуст?)")
		return

	if _player_spawn_instance != null and is_instance_valid(_player_spawn_instance):
		player.global_position = _player_spawn_instance.global_position
		print("WorldGenerator: player placed at ", player.global_position)

	call_deferred("_finalize_player_spawn")


func _finalize_player_spawn() -> void:
	await get_tree().physics_frame

	if _player_spawn_instance == null or not is_instance_valid(_player_spawn_instance):
		return
	if _player_instance == null or not is_instance_valid(_player_instance):
		return

	if align_spawn_to_surface:
		var x := _player_spawn_instance.global_position.x
		var z := _player_spawn_instance.global_position.z
		var surface_y := _get_surface_y(x, z, _player_spawn_instance.global_position.y)
		var corrected := Vector3(x, surface_y + surface_clearance, z)
		_player_spawn_instance.global_position = corrected
		_player_instance.global_position = corrected


func _place_player_at_spawn() -> void:
	if _player_spawn_instance == null or not is_instance_valid(_player_spawn_instance):
		return

	var players := get_tree().get_nodes_in_group("player")
	if players.is_empty():
		return
	var player := players[0] as Node3D
	if player == null:
		return
	player.global_position = _player_spawn_instance.global_position


# =========================================================
# КАРТА: РАЗМЕР, КРАЙ, ОТСТУПЫ
# =========================================================

func _get_map_rect_xz() -> Rect2:
	var size := Vector2.ZERO
	var center := _get_forest_center_xz()

	if forest_gen:
		for m in ["get_map_rect", "get_world_rect", "get_bounds_rect", "get_map_bounds"]:
			var res = _call_noarg_method(forest_gen, m)
			if res is Rect2:
				return res
			if res is AABB:
				return Rect2(res.position.x, res.position.z, res.size.x, res.size.z)

		for m in ["get_map_size", "get_world_size", "get_terrain_size", "get_size"]:
			var res = _call_noarg_method(forest_gen, m)
			var v := _to_vec2(res)
			if v.x > 0.1 and v.y > 0.1:
				size = v
				break

		if size == Vector2.ZERO:
			for p in ["map_rect", "world_rect", "bounds"]:
				if p in forest_gen:
					var v = forest_gen.get(p)
					if v is Rect2:
						return v
					if v is AABB:
						return Rect2(v.position.x, v.position.z, v.size.x, v.size.z)

			for p in ["map_size", "world_size", "terrain_size", "size"]:
				if p in forest_gen:
					var v = _to_vec2(forest_gen.get(p))
					if v.x > 0.1 and v.y > 0.1:
						size = v
						break

	if size == Vector2.ZERO:
		size = fallback_map_size
		push_warning("[WorldGenerator] Не удалось получить размер карты у ForestGenerator — использую fallback_map_size=", size)

	return Rect2(center - size * 0.5, size)


func _get_forest_center_xz() -> Vector2:
	if forest_gen:
		for p in ["map_center", "world_center", "center", "terrain_center"]:
			if p in forest_gen:
				var v = forest_gen.get(p)
				if v is Vector2 or v is Vector2i or v is Vector3:
					return _to_vec2(v)

	if fallback_map_center != Vector2.ZERO:
		return fallback_map_center

	if forest_gen:
		return Vector2(forest_gen.global_position.x, forest_gen.global_position.z)

	return Vector2.ZERO


func _pick_edge_side(entrance_pos: Vector3, r: Rect2) -> SpawnEdge:
	if spawn_edge != SpawnEdge.AUTO_NEAREST_TO_ENTRANCE and spawn_edge != SpawnEdge.OPPOSITE_TO_ENTRANCE:
		return spawn_edge

	var x := entrance_pos.x
	var z := entrance_pos.z
	var sides := [
		[SpawnEdge.WEST_MINUS_X, absf(x - r.position.x)],
		[SpawnEdge.EAST_PLUS_X, absf(r.end.x - x)],
		[SpawnEdge.NORTH_MINUS_Z, absf(z - r.position.y)],
		[SpawnEdge.SOUTH_PLUS_Z, absf(r.end.y - z)]
	]

	var best_side: SpawnEdge = SpawnEdge.NORTH_MINUS_Z
	var best_d: float = -1.0 if spawn_edge == SpawnEdge.OPPOSITE_TO_ENTRANCE else INF

	for pair in sides:
		var side: SpawnEdge = pair[0]
		var d: float = pair[1]
		if spawn_edge == SpawnEdge.OPPOSITE_TO_ENTRANCE:
			if d > best_d:
				best_d = d
				best_side = side
		else:
			if d < best_d:
				best_d = d
				best_side = side

	return best_side


func _calculate_edge_spawn_xz(entrance_pos: Vector3, r: Rect2) -> Vector2:
	var side := _pick_edge_side(entrance_pos, r)
	var max_margin := minf(r.size.x, r.size.y) * 0.5 - 0.01
	var margin := clampf(edge_margin, 0.0, maxf(0.0, max_margin))

	var x := entrance_pos.x
	var z := entrance_pos.z

	match side:
		SpawnEdge.WEST_MINUS_X:
			x = r.position.x + margin
			z = clampf(entrance_pos.z + entrance_offset_along_edge, r.position.y + margin, r.end.y - margin)
		SpawnEdge.EAST_PLUS_X:
			x = r.end.x - margin
			z = clampf(entrance_pos.z + entrance_offset_along_edge, r.position.y + margin, r.end.y - margin)
		SpawnEdge.NORTH_MINUS_Z:
			z = r.position.y + margin
			x = clampf(entrance_pos.x + entrance_offset_along_edge, r.position.x + margin, r.end.x - margin)
		SpawnEdge.SOUTH_PLUS_Z:
			z = r.end.y - margin
			x = clampf(entrance_pos.x + entrance_offset_along_edge, r.position.x + margin, r.end.x - margin)

	return Vector2(x, z)


# =========================================================
# ВЫСОТА ПОВЕРХНОСТИ
# =========================================================

func _get_surface_y(x: float, z: float, fallback_y: float) -> float:
	var h = _query_forest_height(x, z)
	if h != null:
		return float(h)

	var ray_y = _raycast_surface_y(x, z)
	if ray_y != null:
		return float(ray_y)

	push_warning("[WorldGenerator] Не удалось определить высоту поверхности в (%.1f, %.1f) — использую fallback_y=%.1f" % [x, z, fallback_y])
	return fallback_y


func _query_forest_height(x: float, z: float) -> Variant:
	if forest_gen == null:
		return null
	for m in ["get_height_at", "get_surface_y", "get_terrain_height", "sample_height", "get_height"]:
		var res = _call_height_method(forest_gen, m, x, z)
		if res != null and (res is float or res is int):
			return float(res)
	return null


func _call_height_method(obj: Object, method_name: String, x: float, z: float) -> Variant:
	if not obj.has_method(method_name):
		return null
	for m in obj.get_method_list():
		if m["name"] != method_name:
			continue
		var args: Array = m["args"]
		var argc := args.size()
		if argc == 1:
			var t: int = int(args[0].get("type", TYPE_NIL))
			if t == TYPE_VECTOR3:
				return obj.call(method_name, Vector3(x, 0.0, z))
			elif t == TYPE_VECTOR2:
				return obj.call(method_name, Vector2(x, z))
		elif argc == 2:
			return obj.call(method_name, x, z)
	return null


func _raycast_surface_y(x: float, z: float) -> Variant:
	var world := get_world_3d()
	if world == null:
		return null
	var space := world.direct_space_state
	if space == null:
		return null

	var from := Vector3(x, 1000.0, z)
	var to := Vector3(x, -1000.0, z)
	var exclude: Array[RID] = []

	for _i in range(8):
		var q := PhysicsRayQueryParameters3D.create(from, to)
		q.exclude = exclude
		q.collide_with_areas = false
		q.collide_with_bodies = true
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return null
		var col = hit.get("collider")
		if col != null and _should_ignore_surface_collider(col):
			if col is CollisionObject3D:
				exclude.append(col.get_rid())
				continue
		return hit.get("position", Vector3.ZERO).y

	return null


func _should_ignore_surface_collider(col: Object) -> bool:
	var node := col as Node
	if node == null:
		return false
	if node.is_in_group("player") or node.is_in_group("player_spawn") or node.is_in_group("monster"):
		return true
	if bunker_root != null and (node == bunker_root or bunker_root.is_ancestor_of(node)):
		return true
	if spawner != null and (node == spawner or spawner.is_ancestor_of(node)):
		return true
	var ent := get_node_or_null(entrance_structure_name)
	if ent != null and (node == ent or ent.is_ancestor_of(node)):
		return true
	return false


# =========================================================
# ВСПОМОГАТЕЛЬНЫЕ ФУНКЦИИ
# =========================================================

func _to_vec2(v: Variant) -> Vector2:
	if v is Vector2:
		return v
	if v is Vector2i:
		return Vector2(float(v.x), float(v.y))
	if v is Vector3:
		return Vector2(v.x, v.z)
	if v is Vector3i:
		return Vector2(float(v.x), float(v.z))
	if v is AABB:
		return Vector2(v.size.x, v.size.z)
	if v is Rect2:
		return v.size
	if v is float or v is int:
		return Vector2(float(v), float(v))
	return Vector2.ZERO


func _call_noarg_method(obj: Object, method_name: String) -> Variant:
	if obj == null or not obj.has_method(method_name):
		return null
	for m in obj.get_method_list():
		if m["name"] == method_name and m["args"].size() == 0:
			return obj.call(method_name)
	return null


func _find_bunker_entrance_local(bunker: Node3D) -> Vector3:
	if bunker == null:
		return Vector3.ZERO

	if bunker.has_method("get_entrance_local_position"):
		var p: Vector3 = bunker.get_entrance_local_position()
		if p.length_squared() > 0.01:
			return p

	if "grid" in bunker:
		var g = bunker.get("grid")
		if g is Dictionary:
			var cs: float = 4.0
			if "cell_size" in bunker:
				cs = float(bunker.get("cell_size"))
			for cell in g:
				if g[cell] == "entrance":
					return Vector3(float(cell.x) * cs, 0.0, float(cell.y) * cs)

	if "grid_size" in bunker:
		var gs: Vector2i = bunker.get("grid_size")
		var cs2: float = 4.0
		if "cell_size" in bunker:
			cs2 = float(bunker.get("cell_size"))
		return Vector3(float(gs.x / 2) * cs2, 0.0, float(gs.y / 2) * cs2)

	return Vector3.ZERO


# =========================================================
# FALLBACK ВХОДА (если префаб не задан)
# =========================================================

func _build_bunker_entrance(surface_pos: Vector3, floor_y: float) -> void:
	var old := get_node_or_null(entrance_structure_name)
	if old:
		old.queue_free()

	var depth: float = surface_pos.y - floor_y
	if depth <= 0.1:
		return

	var root := Node3D.new()
	root.name = entrance_structure_name
	add_child(root)
	root.global_position = surface_pos

	var concrete := StandardMaterial3D.new()
	concrete.albedo_color = Color(0.56, 0.54, 0.5)
	concrete.roughness = 0.95
	concrete.cull_mode = BaseMaterial3D.CULL_DISABLED

	var dark_concrete := StandardMaterial3D.new()
	dark_concrete.albedo_color = Color(0.32, 0.32, 0.34)
	dark_concrete.roughness = 0.9
	dark_concrete.cull_mode = BaseMaterial3D.CULL_DISABLED

	var rust_metal := StandardMaterial3D.new()
	rust_metal.albedo_color = Color(0.42, 0.26, 0.14)
	rust_metal.roughness = 0.85

	var shaft_half: float = 0.7
	var pad_half: float = 2.3
	var pad_h: float = 0.25
	var pad_y: float = pad_h * 0.5

	var side_pad_w: float = pad_half - shaft_half
	_add_static_box(root, Vector3(0.0, pad_y, -(shaft_half + side_pad_w * 0.5)),
		Vector3(pad_half * 2.0, pad_h, side_pad_w), concrete)
	_add_static_box(root, Vector3(0.0, pad_y, (shaft_half + side_pad_w * 0.5)),
		Vector3(pad_half * 2.0, pad_h, side_pad_w), concrete)
	_add_static_box(root, Vector3(-(shaft_half + side_pad_w * 0.5), pad_y, 0.0),
		Vector3(side_pad_w, pad_h, shaft_half * 2.0), concrete)
	_add_static_box(root, Vector3((shaft_half + side_pad_w * 0.5), pad_y, 0.0),
		Vector3(side_pad_w, pad_h, shaft_half * 2.0), concrete)

	var kiosk_half: float = 1.55
	var kiosk_wall_t: float = 0.22
	var kiosk_h: float = 2.5
	var kiosk_base_y: float = pad_h
	var kiosk_center_y: float = kiosk_base_y + kiosk_h * 0.5
	var kiosk_span: float = kiosk_half * 2.0

	_add_static_box(root, Vector3(0.0, kiosk_center_y, -(kiosk_half - kiosk_wall_t * 0.5)),
		Vector3(kiosk_span, kiosk_h, kiosk_wall_t), concrete)
	_add_static_box(root, Vector3(-(kiosk_half - kiosk_wall_t * 0.5), kiosk_center_y, 0.0),
		Vector3(kiosk_wall_t, kiosk_h, kiosk_span), concrete)
	_add_static_box(root, Vector3((kiosk_half - kiosk_wall_t * 0.5), kiosk_center_y, 0.0),
		Vector3(kiosk_wall_t, kiosk_h, kiosk_span), concrete)

	var door_w: float = 1.15
	var door_h: float = 2.05
	var side_w: float = (kiosk_span - door_w) * 0.5
	var side_center_x: float = door_w * 0.5 + side_w * 0.5

	_add_static_box(root, Vector3(-side_center_x, kiosk_center_y, kiosk_half - kiosk_wall_t * 0.5),
		Vector3(side_w, kiosk_h, kiosk_wall_t), concrete)
	_add_static_box(root, Vector3(side_center_x, kiosk_center_y, kiosk_half - kiosk_wall_t * 0.5),
		Vector3(side_w, kiosk_h, kiosk_wall_t), concrete)
	var lintel_h: float = kiosk_h - door_h
	_add_static_box(root, Vector3(0.0, kiosk_base_y + door_h + lintel_h * 0.5, kiosk_half - kiosk_wall_t * 0.5),
		Vector3(door_w, lintel_h, kiosk_wall_t), concrete)

	var roof_h: float = 0.18
	var roof_overhang: float = 0.35
	var roof_size: float = (kiosk_half + roof_overhang) * 2.0
	_add_static_box(root, Vector3(0.0, kiosk_base_y + kiosk_h + roof_h * 0.5, 0.0),
		Vector3(roof_size, roof_h, roof_size), concrete)
	_add_static_box(root, Vector3(0.0, kiosk_base_y + kiosk_h + roof_h + 0.08, 0.0),
		Vector3(roof_size + 0.2, 0.12, roof_size + 0.2), dark_concrete)

	_build_louver_grille(root, Vector3(0.0, kiosk_base_y + 1.55, -kiosk_half - 0.02), Vector3(1.35, 1.15, 0.06), rust_metal, dark_concrete, false)
	_build_louver_grille(root, Vector3(kiosk_half + 0.02, kiosk_base_y + 1.55, 0.0), Vector3(0.06, 1.15, 1.35), rust_metal, dark_concrete, true)

	var top_light := OmniLight3D.new()
	top_light.position = Vector3(0.0, kiosk_base_y + kiosk_h - 0.4, 0.0)
	top_light.light_color = Color(0.95, 0.92, 0.8)
	top_light.light_energy = 1.4
	top_light.omni_range = 6.0
	root.add_child(top_light)

	_build_shaft_and_ladder(root, depth)


func _build_louver_grille(parent: Node3D, center_pos: Vector3, size: Vector3, frame_mat: Material, dark_mat: Material, along_z: bool) -> void:
	var grille := Node3D.new()
	grille.position = center_pos
	parent.add_child(grille)

	var backing := MeshInstance3D.new()
	var bmesh := BoxMesh.new()
	bmesh.size = size * Vector3(0.92, 0.92, 0.5)
	backing.mesh = bmesh
	backing.material_override = dark_mat
	grille.add_child(backing)

	var frame_t: float = 0.07
	var depth_z: float = 0.08
	if along_z:
		_add_visual_box(grille, Vector3(0.0, size.y * 0.5, 0.0), Vector3(depth_z, frame_t, size.z), frame_mat)
		_add_visual_box(grille, Vector3(0.0, -size.y * 0.5, 0.0), Vector3(depth_z, frame_t, size.z), frame_mat)
		_add_visual_box(grille, Vector3(0.0, 0.0, size.z * 0.5), Vector3(depth_z, size.y, frame_t), frame_mat)
		_add_visual_box(grille, Vector3(0.0, 0.0, -size.z * 0.5), Vector3(depth_z, size.y, frame_t), frame_mat)
		var slat_count: int = 11
		for i in range(slat_count):
			var t: float = float(i) / float(slat_count - 1)
			var y: float = lerpf(-size.y * 0.42, size.y * 0.42, t)
			_add_visual_box(grille, Vector3(0.04, y, 0.0), Vector3(0.06, 0.04, size.z * 0.84), frame_mat)
	else:
		_add_visual_box(grille, Vector3(0.0, size.y * 0.5, 0.0), Vector3(size.x, frame_t, depth_z), frame_mat)
		_add_visual_box(grille, Vector3(0.0, -size.y * 0.5, 0.0), Vector3(size.x, frame_t, depth_z), frame_mat)
		_add_visual_box(grille, Vector3(size.x * 0.5, 0.0, 0.0), Vector3(frame_t, size.y, depth_z), frame_mat)
		_add_visual_box(grille, Vector3(-size.x * 0.5, 0.0, 0.0), Vector3(frame_t, size.y, depth_z), frame_mat)
		var slat_count2: int = 11
		for i in range(slat_count2):
			var t2: float = float(i) / float(slat_count2 - 1)
			var y2: float = lerpf(-size.y * 0.42, size.y * 0.42, t2)
			_add_visual_box(grille, Vector3(0.0, y2, 0.04), Vector3(size.x * 0.84, 0.04, 0.06), frame_mat)


func _build_vertical_ladder(parent: Node3D, shaft_half: float, bottom_y: float, top_y: float) -> void:
	var ladder := Node3D.new()
	ladder.position = Vector3(0.0, 0.0, -shaft_half + 0.08)
	parent.add_child(ladder)

	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.35, 0.37, 0.4)
	steel.metallic = 0.75
	steel.roughness = 0.4

	var rail_t: float = 0.055
	var ladder_w: float = 0.5
	var rail_x: float = ladder_w * 0.5

	var total_h: float = top_y - bottom_y
	var mid_y: float = (top_y + bottom_y) * 0.5

	_add_visual_box(ladder, Vector3(-rail_x, mid_y, 0.0), Vector3(rail_t, total_h, rail_t), steel)
	_add_visual_box(ladder, Vector3(rail_x, mid_y, 0.0), Vector3(rail_t, total_h, rail_t), steel)

	for side in [-rail_x, rail_x]:
		_add_visual_box(ladder, Vector3(side, top_y + 0.22, 0.0), Vector3(rail_t, 0.44, rail_t), steel)
		_add_visual_box(ladder, Vector3(side, top_y + 0.42, 0.16), Vector3(rail_t, rail_t, 0.32), steel)

	var step: float = 0.34
	var y: float = bottom_y + 0.15
	while y < top_y - 0.1:
		_add_visual_box(ladder, Vector3(0.0, y, 0.0), Vector3(ladder_w, 0.038, 0.045), steel)
		y += step

	var bracket_step: float = 1.4
	var by: float = bottom_y + 0.7
	while by < top_y - 0.2:
		for side in [-rail_x, rail_x]:
			_add_visual_box(ladder, Vector3(side, by, -0.08), Vector3(0.04, 0.04, 0.18), steel)
		by += bracket_step


func _add_visual_box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.position = pos
	mesh.material_override = mat
	parent.add_child(mesh)
	return mesh


func _add_static_box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> void:
	var body := StaticBody3D.new()
	body.position = pos

	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = mat
	body.add_child(mesh)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)

	parent.add_child(body)
