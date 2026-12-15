extends Node

enum Mode { AUTO, SPRING_ARM, MOTION_CAST }
@export var mode: Mode = Mode.AUTO
@export var collision_mask: int = 1
@export var margin: float = 0.2
@export var pivot_height: float = 1.5
@export var radius: float = 0.2
@export var look_at_target: bool = false   # камера всегда смотрит на героя

var _cam: Camera3D
var _target: Node3D
var _last_pos: Vector3
var _shape: SphereShape3D
var _use_spring := false

func _ready() -> void:
	_cam = get_parent() as Camera3D
	if _cam == null:
		push_error("CameraCollision: родитель должен быть Camera3D")
		set_process(false)
		return
	process_priority = 100
	_last_pos = _cam.global_position
	_shape = SphereShape3D.new()
	_shape.radius = radius
	
	var p := _cam.get_parent()
	if p is CharacterBody3D:
		_target = p
	
	match mode:
		Mode.SPRING_ARM: _use_spring = true
		Mode.MOTION_CAST: _use_spring = false
		Mode.AUTO: _use_spring = (_target != null)

func _process(_delta: float) -> void:
	if _cam == null:
		return
	if not _cam.current:
		_last_pos = _cam.global_position
		return
	var space := _cam.get_world_3d().direct_space_state
	if space == null:
		return
	if _use_spring and _target:
		_spring_arm(space)
	else:
		_motion_cast(space)
	_last_pos = _cam.global_position
	
	# Наводим на героя ПОСЛЕ коллизии, чтобы прицел не сбивался
	if look_at_target and _target:
		var aim := _target.global_position + Vector3(0, pivot_height, 0)
		if _cam.global_position.distance_to(aim) > 0.01:
			_cam.look_at(aim, Vector3.UP)

func _spring_arm(space: PhysicsDirectSpaceState3D) -> void:
	var pivot := _target.global_position + Vector3(0, pivot_height, 0)
	var desired := _cam.global_position
	var to_cam := desired - pivot
	var full_len := to_cam.length()
	if full_len < 0.0001:
		return
	var dir := to_cam / full_len
	
	var q := PhysicsRayQueryParameters3D.create(pivot, desired, collision_mask)
	if _target is CollisionObject3D:
		q.exclude = [_target.get_rid()]
	var hit: Dictionary = space.intersect_ray(q)
	if hit:
		var hit_pos: Vector3 = hit.position
		var hit_dist := (hit_pos - pivot).length()
		var allowed: float = max(0.05, hit_dist - margin)
		_cam.global_position = pivot + dir * allowed

func _motion_cast(space: PhysicsDirectSpaceState3D) -> void:
	var desired := _cam.global_position
	var motion := desired - _last_pos
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = _shape
	params.transform = Transform3D(Basis.IDENTITY, _last_pos)
	params.motion = motion
	params.collision_mask = collision_mask
	params.collide_with_bodies = true
	params.collide_with_areas = false
	var p := _cam.get_parent()
	if p is CollisionObject3D:
		params.exclude = [p.get_rid()]
	var result := space.cast_motion(params)
	var safe: float = result[0]
	if safe < 1.0:
		var dist := motion.length()
		var allowed: float = max(0.0, safe * dist - margin)
		if dist > 0.0001:
			_cam.global_position = _last_pos + motion.normalized() * allowed
