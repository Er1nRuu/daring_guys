extends CharacterBody3D

@export var walk_speed := 5.0
@export var run_speed := 10.0
@export var gravity := 12
@export var jump_force := 5.0           # сила прыжка
@export var max_jumps := 1              # двойной прыжок
@export var coyote_time := 0.1          # окно после схода с края (сек)
@export var jump_buffer_time := 0.1     # буфер нажатия прыжка (сек)
@export var jump_hold_multiplier := 0.5 # удержание прыжка = выше (0.5 = +50% высоты)
@export var orbit_sensitivity := 0.005
@export var orbit_min_height: float = 0.3

@export var dance_orbit_radius: float = 3.5
@export var orbit_look_at_height: float = 1.6
@export var camera_near: float = 0.001

var mouse_sensitivity := 0.002

var is_paused := false
var is_dancing := false
var is_dead := false
var is_cursor_visible := false
var current_animation := ""

var anim_idle := "mixamo_com_013"
var anim_walk := "mixamo_com_010"
var anim_run := "mixamo_com_011"
var anim_dance := "mixamo_com_014"
var anim_death := "mixamo_com_012"

@onready var fpv_camera: Camera3D = null
@onready var dance_camera: Camera3D = null
@onready var death_camera: Camera3D = null
@onready var dance_music: AudioStreamPlayer3D = null
@onready var dance_spring: SpringArm3D = null

var active_camera: Camera3D = null

@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var anim_player: AnimationPlayer = null
@onready var visuals: Node3D = get_node_or_null("теркель")

var camera_yaw := 0.0
var camera_pitch := 0.0

var orbit_initialized := false
var orbit_yaw: float = 0.0
var orbit_pitch: float = 0.0
const ORBIT_CENTER_HEIGHT := 1.5

# Прыжки
var jumps_left: int = 0
var coyote_timer: float = 0.0
var jump_buffer_timer: float = 0.0
var is_holding_jump: bool = false

var pause_menu_scene = preload("res://UI/PauseMenu.tscn")

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	
	mouse_sensitivity = SettingsManager.sensitivity
	camera_yaw = rotation.y
	camera_pitch = 0.0
	
	fpv_camera = find_child("FPV_Camera", true, false) as Camera3D
	dance_camera = find_child("Dance_Camera", true, false) as Camera3D
	death_camera = find_child("Death_Camera", true, false) as Camera3D
	dance_music = find_child("DanceMusic", true, false) as AudioStreamPlayer3D
	dance_spring = find_child("DanceSpring", true, false) as SpringArm3D
	
	if not fpv_camera and not dance_camera and not death_camera:
		printerr("Камеры не найдены!")
		return
	
	if fpv_camera:
		fpv_camera.near = camera_near
	if dance_camera:
		dance_camera.near = camera_near
	if death_camera:
		death_camera.near = camera_near
	
	anim_player = find_child("AnimationPlayer", true, false) as AnimationPlayer
	setup_animation_loops()
	
	if visuals:
		visuals.visible = false
	
	if dance_music:
		dance_music.finished.connect(_on_music_finished)
	
	if anim_player and anim_idle != "":
		anim_player.play(anim_idle)
		current_animation = anim_idle
	
	if fpv_camera:
		fpv_camera.fov = SettingsManager.fov
	
	jumps_left = max_jumps
	
	switch_camera(fpv_camera)

func _on_music_finished() -> void:
	if dance_music:
		dance_music.play()

func switch_camera(new_camera: Camera3D) -> void:
	if not new_camera:
		return
	if active_camera:
		active_camera.current = false
	active_camera = new_camera
	active_camera.current = true

func setup_animation_loops() -> void:
	if not anim_player:
		return
	var loop_animations = [anim_idle, anim_walk, anim_run, anim_dance]
	for anim_name in loop_animations:
		if anim_name != "" and anim_player.has_animation(anim_name):
			var anim = anim_player.get_animation(anim_name)
			anim.loop = true

func _physics_process(delta: float) -> void:
	if is_dead or is_cursor_visible or is_paused:
		return
	
	# Гравитация
	if not is_on_floor():
		velocity += Vector3.DOWN * gravity * delta
	
	# Coyote time: если на земле — сбрасываем таймер и прыжки
	if is_on_floor():
		coyote_timer = coyote_time
		jumps_left = max_jumps
	else:
		coyote_timer -= delta
	
	# Jump buffer таймер
	if jump_buffer_timer > 0:
		jump_buffer_timer -= delta
	
	# Движение
	if not is_dancing:
		var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
		var direction := Vector3.ZERO
		if input_dir.y != 0:
			direction = transform.basis.z * input_dir.y
		if input_dir.x != 0:
			direction += transform.basis.x * input_dir.x
		direction = direction.normalized()
		
		var spd: float = run_speed if Input.is_action_pressed("run") else walk_speed
		
		if direction != Vector3.ZERO:
			velocity.x = direction.x * spd
			velocity.z = direction.z * spd
		else:
			velocity.x = move_toward(velocity.x, 0, spd)
			velocity.z = move_toward(velocity.z, 0, spd)
	else:
		velocity.x = move_toward(velocity.x, 0, walk_speed)
		velocity.z = move_toward(velocity.z, 0, walk_speed)
	
	# Прыжок: если есть буфер и можно прыгнуть
	if jump_buffer_timer > 0 and (coyote_timer > 0 or jumps_left > 0):
		_do_jump()
		jump_buffer_timer = 0.0
	
	# Удержание прыжка (переменная высота)
	if is_holding_jump and velocity.y > 0:
		velocity.y += gravity * jump_hold_multiplier * delta
	
	move_and_slide()
	update_animations()
	
	if active_camera == fpv_camera:
		fpv_camera.global_rotation.y = rotation.y
		fpv_camera.global_rotation.x = camera_pitch
	
	if is_dancing and dance_camera and dance_spring:
		var center := global_position + Vector3(0, ORBIT_CENTER_HEIGHT, 0)
		var look_target := global_position + Vector3(0, orbit_look_at_height, 0)
		
		if not orbit_initialized:
			var off := dance_camera.global_position - center
			orbit_yaw = atan2(off.x, off.z)
			var horiz := Vector2(off.x, off.z).length()
			orbit_pitch = clamp(atan2(off.y, horiz), deg_to_rad(-89.0), deg_to_rad(89.0))
			orbit_initialized = true
		
		var min_pitch := asin(clamp((orbit_min_height - center.y) / dance_orbit_radius, -1.0, 1.0))
		orbit_pitch = clamp(orbit_pitch, min_pitch, deg_to_rad(89.0))
		
		var cp := cos(orbit_pitch)
		var dir := Vector3(cp * sin(orbit_yaw), sin(orbit_pitch), cp * cos(orbit_yaw))
		var desired := center + dir * dance_orbit_radius
		
		dance_spring.global_position = center
		dance_spring.look_at(desired, Vector3.UP)
		dance_spring.spring_length = dance_orbit_radius
		
		dance_camera.look_at(look_target, Vector3.UP)

func _do_jump() -> void:
	velocity.y = jump_force
	if jumps_left > 0:
		jumps_left -= 1
	coyote_timer = 0.0
	print("🦘 Прыжок! Осталось: ", jumps_left)

func update_animations() -> void:
	if not anim_player:
		return
	var cur_speed: float = velocity.length()
	var is_running: bool = Input.is_action_pressed("run")
	var target_anim := ""
	
	if is_dead:
		target_anim = anim_death
	elif is_dancing:
		target_anim = anim_dance
	elif cur_speed < 0.5:
		target_anim = anim_idle
	elif is_running:
		target_anim = anim_run
	else:
		target_anim = anim_walk
	
	if target_anim != "" and target_anim != current_animation:
		anim_player.play(target_anim)
		current_animation = target_anim

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		toggle_pause()
		return
	
	if is_paused:
		return
	
	if event is InputEventMouseMotion and active_camera == fpv_camera and not is_cursor_visible:
		camera_yaw -= event.relative.x * mouse_sensitivity
		rotation.y = camera_yaw
		camera_pitch -= event.relative.y * mouse_sensitivity
		camera_pitch = clamp(camera_pitch, deg_to_rad(-85.0), deg_to_rad(85.0))
	
	if event is InputEventMouseMotion and is_dancing and not is_cursor_visible:
		orbit_yaw -= event.relative.x * orbit_sensitivity
		orbit_pitch += event.relative.y * orbit_sensitivity
		orbit_pitch = clamp(orbit_pitch, deg_to_rad(-89.0), deg_to_rad(89.0))
	
	# Прыжок: нажатие = буфер, удержание = переменная высота
	if event.is_action_pressed("jump"):
		jump_buffer_timer = jump_buffer_time
		is_holding_jump = true
	if event.is_action_released("jump"):
		is_holding_jump = false
	
	if event.is_action_pressed("dance"):
		toggle_dance()

func toggle_pause() -> void:
	is_paused = !is_paused
	get_tree().paused = is_paused
	
	if is_paused:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		var pm = pause_menu_scene.instantiate()
		pm.name = "PauseMenuInstance"
		add_child(pm)
		pm.resume_requested.connect(toggle_pause)
		pm.quit_to_menu_requested.connect(_on_quit_to_menu)
	else:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		if has_node("PauseMenuInstance"):
			get_node("PauseMenuInstance").queue_free()
		mouse_sensitivity = SettingsManager.sensitivity
		if fpv_camera:
			fpv_camera.fov = SettingsManager.fov
		SettingsManager.apply_audio()

func _on_quit_to_menu() -> void:
	get_tree().paused = false
	is_paused = false
	if has_node("PauseMenuInstance"):
		get_node("PauseMenuInstance").queue_free()
	get_tree().change_scene_to_file("res://UI/Menu.tscn")

func toggle_dance() -> void:
	if is_dead or is_cursor_visible:
		return
	is_dancing = !is_dancing
	
	if is_dancing:
		if visuals:
			visuals.visible = true
		switch_camera(dance_camera)
		play_animation("Dance")
		if dance_music:
			dance_music.play()
	else:
		if visuals:
			visuals.visible = false
		switch_camera(fpv_camera)
		play_animation("Idle")
		orbit_initialized = false
		if dance_music:
			dance_music.stop()

func play_animation(anim_name: String) -> void:
	if not anim_player:
		return
	var real_name := ""
	match anim_name:
		"Idle": real_name = anim_idle
		"Walk": real_name = anim_walk
		"Run": real_name = anim_run
		"Dance": real_name = anim_dance
		"Death": real_name = anim_death
	
	if real_name != "" and anim_player.has_animation(real_name):
		anim_player.play(real_name)
		current_animation = real_name

func die() -> void:
	if is_dead:
		return
	is_dead = true
	is_dancing = false
	if visuals:
		visuals.visible = true
	switch_camera(death_camera)
	collision_shape.disabled = true
	play_animation("Death")
