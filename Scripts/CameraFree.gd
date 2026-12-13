# Scripts/CameraFree.gd
extends Camera3D

@export var move_speed: float = 30.0
@export var fast_multiplier: float = 3.0
@export var mouse_sensitivity: float = 0.002
@export var min_pitch_deg: float = -89.0
@export var max_pitch_deg: float = 89.0

# В инспекторе тут будет просто строка с путем. По умолчанию уже вписана твоя сцена.
@export_file("*.tscn") var pause_menu_path: String = "res://UI/PauseMenu.tscn"

var _pitch: float = 0.0
var _yaw: float = 0.0
var _pause_menu_instance: Node = null

func _ready() -> void:
	_pitch = rotation.x
	_yaw = rotation.y
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _unhandled_input(event: InputEvent) -> void:
	# Проверяем, открыто ли меню. Если оно существует в памяти и не скрыто.
	var is_menu_open = false
	if is_instance_valid(_pause_menu_instance):
		# Проверяем, есть ли у узла свойство visible (Control или CanvasLayer)
		if "visible" in _pause_menu_instance:
			is_menu_open = _pause_menu_instance.visible
		else:
			is_menu_open = true # Если это просто Node, считаем что оно открыто

	# Вращение камеры (только если меню закрыто)
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not is_menu_open:
		_yaw -= event.relative.x * mouse_sensitivity
		_pitch -= event.relative.y * mouse_sensitivity
		_pitch = clamp(_pitch, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
		rotation = Vector3(_pitch, _yaw, 0)

	# Обработка ESC
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if is_menu_open:
			# ЗАКРЫВАЕМ МЕНЮ
			if "visible" in _pause_menu_instance:
				_pause_menu_instance.visible = false
			else:
				_pause_menu_instance.queue_free()
				_pause_menu_instance = null
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		else:
			# ОТКРЫВАЕМ МЕНЮ
			if not is_instance_valid(_pause_menu_instance):
				var scene = load(pause_menu_path)
				if scene:
					_pause_menu_instance = scene.instantiate()
					add_child(_pause_menu_instance)
			
			# Если успешно загрузили — показываем
			if is_instance_valid(_pause_menu_instance):
				if "visible" in _pause_menu_instance:
					_pause_menu_instance.visible = true
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			
		get_viewport().set_input_as_handled()

	# Клик мышкой возвращает захват (если меню закрыто)
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not is_menu_open:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _process(delta: float) -> void:
	# Если меню открыто — камера не двигается
	var is_menu_open = false
	if is_instance_valid(_pause_menu_instance):
		if "visible" in _pause_menu_instance:
			is_menu_open = _pause_menu_instance.visible
		else:
			is_menu_open = true
		
	if is_menu_open:
		return

	var input := Vector3.ZERO
	if Input.is_key_pressed(KEY_W): input.z -= 1
	if Input.is_key_pressed(KEY_S): input.z += 1
	if Input.is_key_pressed(KEY_A): input.x -= 1
	if Input.is_key_pressed(KEY_D): input.x += 1
	if Input.is_key_pressed(KEY_SPACE): input.y += 1
	if Input.is_key_pressed(KEY_CTRL): input.y -= 1

	if input == Vector3.ZERO: return

	var speed := move_speed
	if Input.is_key_pressed(KEY_SHIFT): speed *= fast_multiplier

	var dir := transform.basis * input.normalized()
	global_position += dir * speed * delta
