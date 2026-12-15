extends Node3D
class_name LootHighlight

@export_group("Shader")
@export var highlight_shader_path: String = "res://shaders/loot_highlight.gdshader"
@export var outline_shader_path: String = ""
## Если true — цвет подсветки берётся из albedo_color первого материала меша.
@export var auto_color_from_mesh: bool = true
@export var highlight_color: Color = Color(1.0, 0.78, 0.15)

@export_group("Hover Detection")
@export var manual_control: bool = false
@export var max_distance: float = 3.0

@export_group("Animation")
@export var fade_speed: float = 8.0

var _target_root: Node3D = null
var _material: ShaderMaterial = null
var _outline_material: ShaderMaterial = null
var _highlight: float = 0.0
var _target: float = 0.0
var _manual_state: bool = false


func _ready() -> void:
	_target_root = _resolve_target_root()
	_build_materials()
	_apply_to_meshes()
	if auto_color_from_mesh:
		_detect_and_apply_color()


func set_highlighted(value: bool) -> void:
	_manual_state = value


func set_highlight_color(c: Color) -> void:
	highlight_color = c
	_update_color_uniforms()


func _update_color_uniforms() -> void:
	if _material != null:
		_material.set_shader_parameter("highlight_color", highlight_color)
	if _outline_material != null:
		_outline_material.set_shader_parameter("outline_color", highlight_color)
		_outline_material.set_shader_parameter("highlight_color", highlight_color)


func _detect_and_apply_color() -> void:
	if _target_root == null:
		return
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(_target_root, meshes)
	for mi in meshes:
		if mi.material_override is StandardMaterial3D:
			var m := mi.material_override as StandardMaterial3D
			set_highlight_color(m.albedo_color)
			return
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var sm = mi.get_active_material(s)
				if sm is StandardMaterial3D:
					var m2 := sm as StandardMaterial3D
					set_highlight_color(m2.albedo_color)
					return


func _resolve_target_root() -> Node3D:
	if _has_mesh_descendant(self):
		return self
	var p := get_parent()
	if p is Node3D:
		return p as Node3D
	return self


func _has_mesh_descendant(node: Node) -> bool:
	if node is MeshInstance3D:
		return true
	for c in node.get_children():
		if _has_mesh_descendant(c):
			return true
	return false


func _build_materials() -> void:
	var shader := load(highlight_shader_path) as Shader
	if shader == null:
		push_warning("[LootHighlight] Основной шейдер не найден: " + highlight_shader_path)
		return

	_material = ShaderMaterial.new()
	_material.shader = shader
	_material.set_shader_parameter("highlight_color", highlight_color)
	_material.set_shader_parameter("highlight", 0.0)

	var outline_path := outline_shader_path
	if outline_path == "":
		var candidate := "res://shaders/loot_outline.gdshader"
		if ResourceLoader.exists(candidate):
			outline_path = candidate

	if outline_path != "":
		var outline_shader := load(outline_path) as Shader
		if outline_shader != null:
			_outline_material = ShaderMaterial.new()
			_outline_material.shader = outline_shader
			_outline_material.set_shader_parameter("outline_color", highlight_color)
			_outline_material.set_shader_parameter("highlight_color", highlight_color)
			_outline_material.set_shader_parameter("highlight", 0.0)
			_material.next_pass = _outline_material


func _apply_to_meshes() -> void:
	if _target_root == null or _material == null:
		return
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(_target_root, meshes)
	for mi in meshes:
		mi.material_overlay = _material


func _collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for c in node.get_children():
		_collect_meshes(c, out)


func _process(delta: float) -> void:
	if _material == null:
		return

	if manual_control:
		_target = 1.0 if _manual_state else 0.0
	else:
		_target = 1.0 if _is_player_aiming() else 0.0

	if not is_equal_approx(_highlight, _target):
		_highlight = move_toward(_highlight, _target, delta * fade_speed)
		_material.set_shader_parameter("highlight", _highlight)
		if _outline_material != null:
			_outline_material.set_shader_parameter("highlight", _highlight)


func _is_player_aiming() -> bool:
	if _target_root == null:
		return false

	var origin: Vector3
	var dir: Vector3
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		origin = cam.global_position
		dir = -cam.global_transform.basis.z
	else:
		var player := get_tree().get_first_node_in_group("player") as Node3D
		if player == null:
			return false
		origin = player.global_position + Vector3(0, 1.5, 0)
		dir = -player.global_transform.basis.z

	var world := get_world_3d()
	if world == null:
		return false
	var space := world.direct_space_state
	if space == null:
		return false

	var end_point := origin + dir * max_distance
	var query := PhysicsRayQueryParameters3D.create(origin, end_point)
	query.collide_with_areas = true
	query.collide_with_bodies = true

	var player_node := get_tree().get_first_node_in_group("player")
	if player_node is CollisionObject3D:
		query.exclude = [player_node.get_rid()]

	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return false

	var hit_pos: Vector3 = hit.get("position", origin)
	if origin.distance_to(hit_pos) > max_distance + 0.001:
		return false

	var col = hit.get("collider")
	if col is Node:
		return col == _target_root or _target_root.is_ancestor_of(col) or col.is_ancestor_of(_target_root)
	return false
