extends Node
## Компонент танцевальной орбиты

@export var default_sensitivity := 0.005
@export var orbit_min_height: float = 0.3
@export var dance_orbit_radius: float = 3.5
@export var orbit_look_at_height: float = 1.6

var orbit_initialized := false
var orbit_yaw: float = 0.0
var orbit_pitch: float = 0.0
const ORBIT_CENTER_HEIGHT := 1.5

var dance_camera: Camera3D = null
var dance_spring: SpringArm3D = null
var _player: CharacterBody3D


func _ready() -> void:
	_player = get_parent().get_parent() as CharacterBody3D
	if _player == null:
		_player = owner as CharacterBody3D
	if _player == null:
		push_error("DanceOrbitComponent: игрок не найден")
		return
	dance_camera = _player.find_child("Dance_Camera", true, false) as Camera3D
	dance_spring = _player.find_child("DanceSpring", true, false) as SpringArm3D


func _get_sensitivity() -> float:
	var sm := get_node_or_null("/root/SettingsManager")
	if sm != null:
		for prop in ["mouse_sensitivity", "sensitivity", "sens"]:
			if prop in sm:
				return float(sm.get(prop))
	return default_sensitivity


func update(_delta: float, is_dancing: bool, _is_cursor_visible: bool) -> void:
	if not is_dancing or not dance_camera or not dance_spring:
		return

	var center := _player.global_position + Vector3(0, ORBIT_CENTER_HEIGHT, 0)
	var look_target := _player.global_position + Vector3(0, orbit_look_at_height, 0)

	if not orbit_initialized:
		var off := dance_camera.global_position - center
		orbit_yaw = atan2(off.x, off.z)
		var horiz := Vector2(off.x, off.z).length()
		orbit_pitch = clamp(atan2(off.y, horiz), deg_to_rad(-89.0), deg_to_rad(89.0))
		orbit_initialized = true

	# Минимальный угол считаем ОТНОСИТЕЛЬНО центра игрока,
	# а не от мировой высоты center.y — иначе в бункере (y ≈ −10) всё ломается.
	var min_pitch := asin(clamp((orbit_min_height - ORBIT_CENTER_HEIGHT) / dance_orbit_radius, -0.99, 0.99))
	orbit_pitch = clamp(orbit_pitch, min_pitch, deg_to_rad(89.0))

	var cp := cos(orbit_pitch)
	var dir := Vector3(cp * sin(orbit_yaw), sin(orbit_pitch), cp * cos(orbit_yaw))

	dance_spring.global_position = center
	# SpringArm "смотрит" по −Z, а камера сидит на +Z.
	# Поэтому наводим его в противоположную от желаемой позиции камеры сторону.
	dance_spring.look_at(center - dir * dance_orbit_radius, Vector3.UP)
	dance_spring.spring_length = dance_orbit_radius

	dance_camera.look_at(look_target, Vector3.UP)


func on_mouse_motion(event: InputEventMouseMotion, is_dancing: bool, is_cursor_visible: bool) -> void:
	if is_dancing and not is_cursor_visible:
		var sens := _get_sensitivity()
		orbit_yaw -= event.relative.x * sens
		# Мышь вверх (relative.y < 0) — камера поднимается, pitch растёт
		orbit_pitch -= event.relative.y * sens
		orbit_pitch = clamp(orbit_pitch, deg_to_rad(-89.0), deg_to_rad(89.0))


func reset() -> void:
	orbit_initialized = false
