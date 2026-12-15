# Scripts/CameraRTS.gd
extends Camera3D

@export var move_speed: float = 20.0            # Скорость перемещения
@export var fast_multiplier: float = 3.0        # Ускорение при Shift
@export var zoom_speed: float = 2.0             # Скорость зума
@export var min_height: float = 5.0             # Мин. высота камеры
@export var max_height: float = 60.0            # Макс. высота камеры
@export var rotate_speed: float = 1.5           # Скорость вращения Q/E
@export var pan_speed: float = 0.05             # Скорость панорамы средней кнопкой
@export var edge_scroll_margin: int = 20        # Прокрутка у края экрана (0 = выкл)
@export var edge_scroll_speed: float = 25.0     # Скорость прокрутки у края

var _yaw: float = 0.0            # Угол поворота вокруг Y
var _current_height: float = 20.0

func _ready() -> void:
	_current_height = clamp(position.y, min_height, max_height)
	_yaw = rotation.y

func _process(delta: float) -> void:
	_handle_movement(delta)
	_handle_rotation(delta)
	_handle_zoom(delta)
	_handle_pan_middle_mouse(delta)
	_handle_edge_scroll(delta)
	_apply_transform()

# --- ДВИЖЕНИЕ WASD ---
func _handle_movement(delta: float) -> void:
	var input := Vector2.ZERO
	if Input.is_action_pressed("ui_right") or Input.is_key_pressed(KEY_D):
		input.x += 1
	if Input.is_action_pressed("ui_left") or Input.is_key_pressed(KEY_A):
		input.x -= 1
	if Input.is_action_pressed("ui_down") or Input.is_key_pressed(KEY_S):
		input.y += 1
	if Input.is_action_pressed("ui_up") or Input.is_key_pressed(KEY_W):
		input.y -= 1

	if input == Vector2.ZERO:
		return

	# Направление движения относительно поворота камеры
	var forward := Vector3(-sin(_yaw), 0, -cos(_yaw))
	var right := Vector3(cos(_yaw), 0, -sin(_yaw))
	var dir := (right * input.x + forward * -input.y).normalized()

	var speed := move_speed
	if Input.is_key_pressed(KEY_SHIFT):
		speed *= fast_multiplier

	position += dir * speed * delta

# --- ВРАЩЕНИЕ Q/E ---
func _handle_rotation(delta: float) -> void:
	if Input.is_key_pressed(KEY_Q):
		_yaw += rotate_speed * delta
	if Input.is_key_pressed(KEY_E):
		_yaw -= rotate_speed * delta

# --- ЗУМ КОЛЕСОМ ---
func _handle_zoom(delta: float) -> void:
	# В Godot 4 события колеса нужно ловить через _input или _unhandled_input.
	# Здесь масштабируем по факту движения мыши — работает без доп. кода.
	pass  # см. _unhandled_input

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.pressed:
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				_current_height = clamp(_current_height - zoom_speed, min_height, max_height)
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_current_height = clamp(_current_height + zoom_speed, min_height, max_height)

# --- ПАНОРАМА СРЕДНЕЙ КНОПКОЙ ---
func _handle_pan_middle_mouse(_delta: float) -> void:
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
		var motion := Input.get_last_mouse_velocity()
		if motion.length() > 0.01:
			var right := Vector3(cos(_yaw), 0, -sin(_yaw))
			var forward := Vector3(-sin(_yaw), 0, -cos(_yaw))
			var pan := (-right * motion.x + forward * motion.y) * pan_speed * 0.001
			position += pan

# --- ПРОКРУТКА У КРАЯ ЭКРАНА ---
func _handle_edge_scroll(delta: float) -> void:
	if edge_scroll_margin <= 0:
		return
	var vp_size := get_viewport().get_visible_rect().size
	var mouse := get_viewport().get_mouse_position()
	var dir := Vector3.ZERO

	if mouse.x < edge_scroll_margin:
		dir.x -= 1
	elif mouse.x > vp_size.x - edge_scroll_margin:
		dir.x += 1
	if mouse.y < edge_scroll_margin:
		dir.y += 1
	elif mouse.y > vp_size.y - edge_scroll_margin:
		dir.y -= 1

	if dir == Vector3.ZERO:
		return

	var right := Vector3(cos(_yaw), 0, -sin(_yaw))
	var forward := Vector3(-sin(_yaw), 0, -cos(_yaw))
	var move := (right * dir.x + forward * dir.y).normalized()
	position += move * edge_scroll_speed * delta

# --- ПРИМЕНЕНИЕ ТРАНСФОРМАЦИИ ---
func _apply_transform() -> void:
	rotation.y = _yaw
	# Наклон вниз, чтобы смотреть на карту сверху под углом
	rotation.x = -deg_to_rad(60)
	position.y = _current_height
