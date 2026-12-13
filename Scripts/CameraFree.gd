# Scripts/CameraFree.gd
extends Camera3D

@export var move_speed: float = 30.0
@export var fast_multiplier: float = 3.0
@export var mouse_sensitivity: float = 0.002
@export var min_pitch_deg: float = -89.0
@export var max_pitch_deg: float = 89.0

var _pitch: float = 0.0
var _yaw: float = 0.0

func _ready() -> void:
	_pitch = rotation.x
	_yaw = rotation.y
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw -= event.relative.x * mouse_sensitivity
		_pitch -= event.relative.y * mouse_sensitivity
		_pitch = clamp(_pitch, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
		rotation = Vector3(_pitch, _yaw, 0)

	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _process(delta: float) -> void:
	var input := Vector3.ZERO
	if Input.is_key_pressed(KEY_W): input.z -= 1
	if Input.is_key_pressed(KEY_S): input.z += 1
	if Input.is_key_pressed(KEY_A): input.x -= 1
	if Input.is_key_pressed(KEY_D): input.x += 1
	if Input.is_key_pressed(KEY_SPACE): input.y += 1
	if Input.is_key_pressed(KEY_CTRL): input.y -= 1

	if input == Vector3.ZERO:
		return

	var speed := move_speed
	if Input.is_key_pressed(KEY_SHIFT):
		speed *= fast_multiplier

	# Плавное движение с учётом поворота
	var dir := transform.basis * input.normalized()
	global_position += dir * speed * delta
