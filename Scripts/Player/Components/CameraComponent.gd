extends Node
## Компонент управления камерами

@export var mouse_sensitivity := 0.002
@export var camera_near: float = 0.001

var camera_yaw := 0.0
var camera_pitch := 0.0
var active_camera: Camera3D = null
var fpv_camera: Camera3D = null
var dance_camera: Camera3D = null
var death_camera: Camera3D = null

var _player: CharacterBody3D
var _fpv_camera_base_y: float = 0.0


func _ready() -> void:
	_player = get_parent().get_parent() as CharacterBody3D
	if _player == null:
		_player = owner as CharacterBody3D
	if _player == null:
		push_error("CameraComponent: игрок не найден")
		return

	fpv_camera = _player.find_child("FPV_Camera", true, false) as Camera3D
	dance_camera = _player.find_child("Dance_Camera", true, false) as Camera3D
	death_camera = _player.find_child("Death_Camera", true, false) as Camera3D

	if fpv_camera:
		fpv_camera.near = camera_near
		_fpv_camera_base_y = fpv_camera.position.y
	if dance_camera:
		dance_camera.near = camera_near
	if death_camera:
		death_camera.near = camera_near

	camera_yaw = _player.rotation.y
	camera_pitch = 0.0

	switch_camera(fpv_camera)

	_apply_settings()
	if has_node("/root/SettingsManager"):
		var sm := get_node("/root/SettingsManager")
		if sm.has_signal("settings_changed") and not sm.settings_changed.is_connected(_apply_settings):
			sm.settings_changed.connect(_apply_settings)


func _apply_settings() -> void:
	if not has_node("/root/SettingsManager"):
		return
	var sm := get_node("/root/SettingsManager")
	mouse_sensitivity = float(sm.sensitivity)
	if fpv_camera != null:
		fpv_camera.fov = float(sm.fov)


func switch_camera(new_camera: Camera3D) -> void:
	if not new_camera:
		return
	if active_camera:
		active_camera.current = false
	active_camera = new_camera
	active_camera.current = true


func update(_delta: float, _is_cursor_visible: bool, crouch_factor: float = 1.0) -> void:
	if active_camera == fpv_camera:
		fpv_camera.global_rotation.y = _player.rotation.y
		fpv_camera.global_rotation.x = camera_pitch
		fpv_camera.position.y = _fpv_camera_base_y * crouch_factor


func on_mouse_motion(event: InputEventMouseMotion, is_cursor_visible: bool) -> void:
	if active_camera == fpv_camera and not is_cursor_visible:
		camera_yaw -= event.relative.x * mouse_sensitivity
		_player.rotation.y = camera_yaw
		camera_pitch -= event.relative.y * mouse_sensitivity
		camera_pitch = clamp(camera_pitch, deg_to_rad(-85.0), deg_to_rad(85.0))
