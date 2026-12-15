extends Node
## Компонент приседания

@export var crouch_speed_multiplier := 0.5
@export var crouch_scale := 0.5
@export var crouch_transition_speed := 8.0
@export var stand_collision_height := 1.8
@export var crouch_collision_height := 0.9
@export var camera_crouch_factor := 0.5  # камера опускается до 50% высоты

var is_crouching := false
var _current_crouch_scale := 1.0
var _current_collision_height := 1.8
var _current_camera_factor := 1.0  # 1.0 = стоя, 0.5 = присед

var _player: CharacterBody3D
var visuals: Node3D = null
var collision_shape: CollisionShape3D = null

func _ready() -> void:
	_player = get_parent().get_parent() as CharacterBody3D
	if _player == null:
		_player = owner as CharacterBody3D
	if _player == null:
		push_error("CrouchComponent: игрок не найден")
		return
	visuals = _player.get_node_or_null("теркель")
	collision_shape = _player.get_node_or_null("CollisionShape3D") as CollisionShape3D
	_current_collision_height = stand_collision_height

func set_crouching(value: bool) -> void:
	is_crouching = value

func get_speed_multiplier() -> float:
	return crouch_speed_multiplier if is_crouching else 1.0

func get_crouch_factor() -> float:
	return _current_camera_factor

func update(delta: float) -> void:
	# Масштаб модели
	var target_scale := crouch_scale if is_crouching else 1.0
	_current_crouch_scale = lerp(_current_crouch_scale, target_scale, 1.0 - exp(-crouch_transition_speed * delta))
	
	# Коллайдер
	var target_col := crouch_collision_height if is_crouching else stand_collision_height
	_current_collision_height = lerp(_current_collision_height, target_col, 1.0 - exp(-crouch_transition_speed * delta))
	
	# Фактор камеры (для опускания)
	var target_factor := camera_crouch_factor if is_crouching else 1.0
	_current_camera_factor = lerp(_current_camera_factor, target_factor, 1.0 - exp(-crouch_transition_speed * delta))
	
	# Применяем
	if visuals:
		visuals.scale.y = _current_crouch_scale
	if collision_shape and collision_shape.shape:
		collision_shape.shape.height = _current_collision_height
		collision_shape.position.y = _current_collision_height / 2.0
