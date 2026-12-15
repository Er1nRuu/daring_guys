extends Node3D

@export var forest_gen: Node3D
@export var bunker_root: Node3D
@export var spawner: Node3D
@export var bunker_entrance: Node3D
@export var player_spawn: Node3D
@export var debug_seed: int = 12345

@export var underground_depth: float = 3.5
@export var hole_radius: float = 2.0
@export var floor_tile_height: float = 0.2
@export var shaft_clearance: float = 2.0 # На сколько метров колодец обрывается выше пола бункера

func _ready() -> void:
	generate_world(debug_seed)

func generate_world(seed_val: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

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

	_build_bunker_entrance(entrance_pos, entrance_pos.y - underground_depth)

	if player_spawn:
		player_spawn.global_position = entrance_pos + Vector3(0.0, 0.6, hole_radius + 2.0)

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

func _build_bunker_entrance(surface_pos: Vector3, floor_y: float) -> void:
	var old := get_node_or_null("BunkerEntranceStructure")
	if old:
		old.queue_free()

	var depth: float = surface_pos.y - floor_y
	if depth <= 0.1:
		return

	var root := Node3D.new()
	root.name = "BunkerEntranceStructure"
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

	# =========================================================
	# 1. ВЕРТИКАЛЬНЫЙ КОЛОДЕЦ (ОБРЫВАЕТСЯ ЗА 2 М ДО ПОЛА)
	# =========================================================
	var shaft_half: float = 0.7
	var shaft_wall_t: float = 0.15

	# Ключевое изменение: дно колодца выше пола на shaft_clearance (2 м)
	var shaft_wall_height: float = maxf(0.4, depth - shaft_clearance)
	var shaft_bottom_y: float = -shaft_wall_height
	var shaft_center_y: float = shaft_bottom_y * 0.5

	# Стены колодца (4 стороны)
	_add_static_box(root, Vector3(0.0, shaft_center_y, -(shaft_half + shaft_wall_t * 0.5)),
		Vector3((shaft_half + shaft_wall_t) * 2.0, shaft_wall_height, shaft_wall_t), dark_concrete)
	_add_static_box(root, Vector3(0.0, shaft_center_y, (shaft_half + shaft_wall_t * 0.5)),
		Vector3((shaft_half + shaft_wall_t) * 2.0, shaft_wall_height, shaft_wall_t), dark_concrete)
	_add_static_box(root, Vector3(-(shaft_half + shaft_wall_t * 0.5), shaft_center_y, 0.0),
		Vector3(shaft_wall_t, shaft_wall_height, (shaft_half + shaft_wall_t) * 2.0), dark_concrete)
	_add_static_box(root, Vector3((shaft_half + shaft_wall_t * 0.5), shaft_center_y, 0.0),
		Vector3(shaft_wall_t, shaft_wall_height, (shaft_half + shaft_wall_t) * 2.0), dark_concrete)

	# =========================================================
	# 2. БЕТОННЫЙ КИОСК (ОГОЛОВОК) НА ПОВЕРХНОСТИ
	# =========================================================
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

	# Северная, Западная, Восточная стены
	_add_static_box(root, Vector3(0.0, kiosk_center_y, -(kiosk_half - kiosk_wall_t * 0.5)),
		Vector3(kiosk_span, kiosk_h, kiosk_wall_t), concrete)
	_add_static_box(root, Vector3(-(kiosk_half - kiosk_wall_t * 0.5), kiosk_center_y, 0.0),
		Vector3(kiosk_wall_t, kiosk_h, kiosk_span), concrete)
	_add_static_box(root, Vector3((kiosk_half - kiosk_wall_t * 0.5), kiosk_center_y, 0.0),
		Vector3(kiosk_wall_t, kiosk_h, kiosk_span), concrete)

	# Южная стена с дверным проёмом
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

	# Крыша-козырёк
	var roof_h: float = 0.18
	var roof_overhang: float = 0.35
	var roof_size: float = (kiosk_half + roof_overhang) * 2.0
	_add_static_box(root, Vector3(0.0, kiosk_base_y + kiosk_h + roof_h * 0.5, 0.0),
		Vector3(roof_size, roof_h, roof_size), concrete)
	_add_static_box(root, Vector3(0.0, kiosk_base_y + kiosk_h + roof_h + 0.08, 0.0),
		Vector3(roof_size + 0.2, 0.12, roof_size + 0.2), dark_concrete)

	# Жалюзи
	_build_louver_grille(root, Vector3(0.0, kiosk_base_y + 1.55, -kiosk_half - 0.02), Vector3(1.35, 1.15, 0.06), rust_metal, dark_concrete, false)
	_build_louver_grille(root, Vector3(kiosk_half + 0.02, kiosk_base_y + 1.55, 0.0), Vector3(0.06, 1.15, 1.35), rust_metal, dark_concrete, true)

	# =========================================================
	# 3. ЛЕСТНИЦА (ИДЁТ ДО САМОГО ПОЛА БУНКЕРА)
	# =========================================================
	_build_vertical_ladder(root, shaft_half, -depth + 0.15, kiosk_base_y + kiosk_h)

	# Свет
	var top_light := OmniLight3D.new()
	top_light.position = Vector3(0.0, kiosk_base_y + kiosk_h - 0.4, 0.0)
	top_light.light_color = Color(0.95, 0.92, 0.8)
	top_light.light_energy = 1.4
	top_light.omni_range = 6.0
	root.add_child(top_light)

	var shaft_light := OmniLight3D.new()
	shaft_light.position = Vector3(0.0, -depth + shaft_clearance * 0.5, 0.0)
	shaft_light.light_color = Color(0.8, 0.88, 1.0)
	shaft_light.light_energy = 2.0
	shaft_light.omni_range = 8.0
	root.add_child(shaft_light)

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

func _build_vertical_ladder(parent: Node3D, shaft_half: float, bottom_y: float, top_kiosk_y: float) -> void:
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

	var top_y: float = 0.95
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
