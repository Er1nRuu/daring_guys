extends Node
## Компонент прыжков с инерцией

@export var jump_force := 5.0
@export var max_jumps := 1
@export var coyote_time := 0.1
@export var jump_buffer_time := 0.1
@export var jump_hold_multiplier := 0.5
@export var air_control_multiplier := 0.3   # 30% контроля в воздухе
@export var air_drag := 0.999                # почти нет трения (0.999 = очень слабое)

var jumps_left: int = 0
var coyote_timer: float = 0.0
var jump_buffer_timer: float = 0.0
var is_holding_jump: bool = false

func _ready() -> void:
	jumps_left = max_jumps

func update(delta: float, is_on_floor: bool, velocity: Vector3, gravity: float) -> Vector3:
	# Coyote time
	if is_on_floor:
		coyote_timer = coyote_time
		jumps_left = max_jumps
	else:
		coyote_timer -= delta
		# Слабое сопротивление воздуха (не убивает инерцию)
		velocity.x *= air_drag
		velocity.z *= air_drag
	
	# Jump buffer
	if jump_buffer_timer > 0:
		jump_buffer_timer -= delta
	
	# Прыжок
	if jump_buffer_timer > 0 and (coyote_timer > 0 or jumps_left > 0):
		velocity.y = jump_force
		jumps_left -= 1
		coyote_timer = 0.0
		jump_buffer_timer = 0.0
	
	# Удержание прыжка
	if is_holding_jump and velocity.y > 0:
		velocity.y += gravity * jump_hold_multiplier * delta
	
	return velocity

func on_jump_pressed() -> void:
	jump_buffer_timer = jump_buffer_time
	is_holding_jump = true

func on_jump_released() -> void:
	is_holding_jump = false

func get_air_control() -> float:
	return air_control_multiplier
