extends Node

@export var walk_speed: float = 5.0
@export var run_speed: float = 8.0
@export var acceleration: float = 20.0
@export var dance_speed_mult: float = 1.0 # 1.0 = двигаешься в танце с обычной скоростью

var _body: CharacterBody3D

func _ready() -> void:
	var p := get_parent()
	while p != null:
		if p is CharacterBody3D:
			_body = p
			break
		p = p.get_parent()

func update(delta: float, is_dancing: bool = false, speed_mult: float = 1.0) -> Vector3:
	if _body == null:
		return Vector3.ZERO

	# Ввод (WASD + стрелки)
	var input_vec := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if Input.is_key_pressed(KEY_A): input_vec.x -= 1.0
	if Input.is_key_pressed(KEY_D): input_vec.x += 1.0
	if Input.is_key_pressed(KEY_W): input_vec.y -= 1.0
	if Input.is_key_pressed(KEY_S): input_vec.y += 1.0
	input_vec = input_vec.limit_length(1.0)

	# Базис активной камеры (FPV или Dance_Camera)
	var cam := get_viewport().get_camera_3d()
	var basis := cam.global_transform.basis if cam != null else _body.global_transform.basis

	var forward := -basis.z
	forward.y = 0.0
	if forward.length() > 0.001:
		forward = forward.normalized()

	var right := basis.x
	right.y = 0.0
	if right.length() > 0.001:
		right = right.normalized()

	var move_dir := right * input_vec.x + forward * (-input_vec.y)
	if move_dir.length() > 1.0:
		move_dir = move_dir.normalized()

	# Скорость (в танце НЕ блокируем движение)
	var target_speed := walk_speed
	if Input.is_key_pressed(KEY_SHIFT):
		target_speed = run_speed
	if is_dancing:
		target_speed *= dance_speed_mult
	target_speed *= speed_mult

	var cur_vel := _body.velocity
	var new_x := move_toward(cur_vel.x, move_dir.x * target_speed, acceleration * delta)
	var new_z := move_toward(cur_vel.z, move_dir.z * target_speed, acceleration * delta)

	# Обязательно возвращаем Vector3, сохраняя velocity.y (гравитацию/прыжок)
	return Vector3(new_x, cur_vel.y, new_z)
