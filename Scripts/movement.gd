extends CharacterBody3D

@export var walk_speed := 4.0
@export var run_speed := 7.0
@export var gravity := 9.8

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

var active_camera: Camera3D = null

@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var anim_player: AnimationPlayer = null
@onready var visuals: Node3D = get_node_or_null("теркель")

var camera_yaw := 0.0
var camera_pitch := 0.0

@export var orbit_sensitivity := 0.005

var orbit_initialized := false
var orbit_start_position: Vector3
var orbit_start_angle: float
var orbit_start_rotation_x: float
var orbit_radius: float
var orbit_height: float
var orbit_angle_offset: float = 0.0

var pause_menu_scene = preload("res://UI/PauseMenu.tscn")

func _ready() -> void:
	# ВАЖНО: чтобы получать ввод даже на паузе
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Устанавливаем начальный поворот персонажа (смотрит вперёд)
	rotation.y = 0.0
	camera_yaw = 0.0
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	
	mouse_sensitivity = SettingsManager.sensitivity
	
	fpv_camera = find_child("FPV_Camera", true, false) as Camera3D
	dance_camera = find_child("Dance_Camera", true, false) as Camera3D
	death_camera = find_child("Death_Camera", true, false) as Camera3D
	dance_music = find_child("DanceMusic", true, false) as AudioStreamPlayer3D
	
	if not fpv_camera and not dance_camera and not death_camera:
		printerr("Камеры не найдены!")
		return
	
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
	
	switch_camera(fpv_camera)
	print("✅ Игрок готов. process_mode = ", process_mode)

func _on_music_finished() -> void:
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

	if not is_on_floor():
		velocity += Vector3.DOWN * gravity * delta
	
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

	move_and_slide()
	update_animations()
	
	if active_camera == fpv_camera:
		fpv_camera.global_rotation.y = rotation.y
		fpv_camera.global_rotation.x = camera_pitch
	
	if is_dancing and dance_camera:
		if not orbit_initialized:
			orbit_start_position = dance_camera.global_position
			orbit_start_rotation_x = dance_camera.global_rotation.x
			var init_center: Vector3 = global_position + Vector3(0, 1.5, 0)
			var offset: Vector3 = orbit_start_position - init_center
			orbit_radius = offset.length()
			orbit_height = orbit_start_position.y
			orbit_start_angle = atan2(offset.z, offset.x)
			orbit_initialized = true
		
		var center: Vector3 = global_position + Vector3(0, 1.5, 0)
		var current_angle: float = orbit_start_angle + orbit_angle_offset
		
		var orbit_pos: Vector3 = Vector3(
			center.x + cos(current_angle) * orbit_radius,
			orbit_height,
			center.z + sin(current_angle) * orbit_radius
		)
		
		dance_camera.global_position = orbit_pos
		dance_camera.look_at(center, Vector3.UP)
		dance_camera.global_rotation.x = orbit_start_rotation_x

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
	# ОТЛАДКА: раскомментируй, если пауза всё ещё не работает
	# print("Ввод получен: ", event)
	
	if event.is_action_pressed("ui_cancel"):
		print("🔴 ESC нажат! is_paused = ", is_paused)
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
		orbit_angle_offset += event.relative.x * orbit_sensitivity

	if event.is_action_pressed("dance"):
		toggle_dance()

func toggle_pause() -> void:
	is_paused = !is_paused
	get_tree().paused = is_paused
	print("⏸️ Пауза: ", is_paused)
	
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
		orbit_angle_offset = 0.0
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
