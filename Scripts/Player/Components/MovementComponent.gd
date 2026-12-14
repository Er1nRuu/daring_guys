extends Node
## Компонент движения игрока (WASD + бег + инерция)

@export var walk_speed := 5.0
@export var run_speed := 10.0

var _player: CharacterBody3D
var _jump_comp: Node = null

func _ready() -> void:
	_player = get_parent().get_parent() as CharacterBody3D
	if _player == null:
		_player = owner as CharacterBody3D
	if _player == null:
		push_error("MovementComponent: игрок не найден")
		return
	_jump_comp = _player.get_node_or_null("Components/JumpComponent")

func update(_delta: float, is_dancing: bool, speed_mult := 1.0) -> Vector3:
	if _player == null:
		return Vector3.ZERO
	
	var velocity := _player.velocity
	var is_on_floor := _player.is_on_floor()
	
	if is_dancing:
		velocity.x = move_toward(velocity.x, 0, walk_speed)
		velocity.z = move_toward(velocity.z, 0, walk_speed)
		return velocity
	
	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	var direction := Vector3.ZERO
	if input_dir.y != 0:
		direction = _player.transform.basis.z * input_dir.y
	if input_dir.x != 0:
		direction += _player.transform.basis.x * input_dir.x
	direction = direction.normalized()
	
	var spd: float = (run_speed if Input.is_action_pressed("run") else walk_speed) * speed_mult
	
	# Контроль в воздухе
	var control_mult := 1.0
	if not is_on_floor and _jump_comp and _jump_comp.has_method("get_air_control"):
		control_mult = _jump_comp.get_air_control()
	
	if direction != Vector3.ZERO:
		# Есть ввод — разгоняемся/поворачиваем
		velocity.x = move_toward(velocity.x, direction.x * spd, spd * control_mult)
		velocity.z = move_toward(velocity.z, direction.z * spd, spd * control_mult)
	elif is_on_floor:
		# На земле без ввода — тормозим
		velocity.x = move_toward(velocity.x, 0, spd)
		velocity.z = move_toward(velocity.z, 0, spd)
	# В воздухе без ввода — velocity НЕ трогаем, инерция сохраняется
	
	return velocity
