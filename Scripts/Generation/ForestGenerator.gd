extends Node3D

@export var tree_scene: PackedScene
@export var forest_size: float = 60.0
@export var tree_count: int = 400
@export var terrain_height: float = 3.0
@export var terrain_resolution: int = 120
@export var flatten_radius: float = 8.0
@export var hole_radius: float = 2.0
@export var ground_color: Color = Color(0.16, 0.28, 0.12)

func generate(seed_val: int, entrance_pos: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var noise := FastNoiseLite.new()
	noise.seed = seed_val
	noise.noise_type = FastNoiseLite.TYPE_PERLIN
	noise.frequency = 0.04

	_generate_terrain(noise, entrance_pos)
	_generate_trees(rng, noise, entrance_pos)

func _get_height(noise: FastNoiseLite, x: float, z: float, entrance_pos: Vector3) -> float:
	# Шум от 0 до terrain_height (никогда не уходит под землю)
	var n := noise.get_noise_2d(x, z)
	var h := (n * 0.5 + 0.5) * terrain_height

	# Выравниваем площадку вокруг входа до y = 0
	var dist := Vector2(x - entrance_pos.x, z - entrance_pos.z).length()
	if dist < flatten_radius:
		var t := dist / flatten_radius
		h = lerp(0.0, h, t * t * (3.0 - 2.0 * t))
	return h

func _is_in_hole(x: float, z: float, entrance_pos: Vector3) -> bool:
	return Vector2(x - entrance_pos.x, z - entrance_pos.z).length() < hole_radius

func _generate_terrain(noise: FastNoiseLite, entrance_pos: Vector3) -> void:
	var half := forest_size
	var step := (forest_size * 2.0) / float(terrain_resolution)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var grid_p := []
	for z_idx in range(terrain_resolution + 1):
		var row := []
		for x_idx in range(terrain_resolution + 1):
			var x := -half + x_idx * step
			var z := -half + z_idx * step
			var y := _get_height(noise, x, z, entrance_pos)
			row.append(Vector3(x, y, z))
		grid_p.append(row)

	var index_map := []
	var vertex_index := 0
	for z_idx in range(terrain_resolution + 1):
		var row_idx := []
		for x_idx in range(terrain_resolution + 1):
			var p: Vector3 = grid_p[z_idx][x_idx]
			st.set_uv(Vector2(float(x_idx) / terrain_resolution, float(z_idx) / terrain_resolution))
			st.add_vertex(p)
			row_idx.append(vertex_index)
			vertex_index += 1
		index_map.append(row_idx)

	for z_idx in range(terrain_resolution):
		for x_idx in range(terrain_resolution):
			var p00: Vector3 = grid_p[z_idx][x_idx]
			var p10: Vector3 = grid_p[z_idx][x_idx + 1]
			var p01: Vector3 = grid_p[z_idx + 1][x_idx]
			var p11: Vector3 = grid_p[z_idx + 1][x_idx + 1]
			var center := (p00 + p10 + p01 + p11) * 0.25

			if _is_in_hole(center.x, center.z, entrance_pos):
				continue

			var i0: int = index_map[z_idx][x_idx]
			var i1: int = index_map[z_idx][x_idx + 1]
			var i2: int = index_map[z_idx + 1][x_idx]
			var i3: int = index_map[z_idx + 1][x_idx + 1]

			st.add_index(i0)
			st.add_index(i1)
			st.add_index(i2)

			st.add_index(i1)
			st.add_index(i3)
			st.add_index(i2)

	st.generate_normals()
	var mesh := st.commit()

	var mat := StandardMaterial3D.new()
	mat.albedo_color = ground_color
	mat.roughness = 1.0

	var mesh_instance := MeshInstance3D.new()
	mesh_instance.mesh = mesh
	mesh_instance.material_override = mat
	add_child(mesh_instance)

	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	col.shape = mesh.create_trimesh_shape()
	body.add_child(col)
	add_child(body)

func _generate_trees(rng: RandomNumberGenerator, noise: FastNoiseLite, entrance_pos: Vector3) -> void:
	if tree_scene == null:
		push_error("ForestGenerator: не назначена сцена дерева")
		return

	var temp := tree_scene.instantiate()
	var mesh: Mesh = null
	for c in temp.get_children():
		if c is MeshInstance3D:
			mesh = c.mesh
			break
	temp.queue_free()
	if mesh == null:
		push_error("ForestGenerator: в Tree.tscn нет MeshInstance3D")
		return

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = tree_count

	var placed := 0
	var attempts := 0
	while placed < tree_count and attempts < tree_count * 3:
		attempts += 1
		var x := rng.randf_range(-forest_size * 0.9, forest_size * 0.9)
		var z := rng.randf_range(-forest_size * 0.9, forest_size * 0.9)

		if Vector2(x - entrance_pos.x, z - entrance_pos.z).length() < hole_radius + 1.5:
			continue

		var y := _get_height(noise, x, z, entrance_pos)
		var s := rng.randf_range(0.7, 1.4)
		mm.set_instance_transform(placed, Transform3D(Basis().scaled(Vector3.ONE * s), Vector3(x, y, z)))
		placed += 1

	mm.visible_instance_count = placed
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	add_child(mmi)
