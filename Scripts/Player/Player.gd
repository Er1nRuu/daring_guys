extends CharacterBody3D

@export var gravity := 12

var is_paused := false
var is_dancing := false
var is_dead := false
var is_cursor_visible := false

@onready var collision_shape: CollisionShape3D = get_node_or_null("CollisionShape3D") as CollisionShape3D
@onready var visuals: Node3D = get_node_or_null("теркель")
@onready var dance_music: AudioStreamPlayer3D = find_child("DanceMusic", true, false) as AudioStreamPlayer3D

@onready var movement_comp: Node = get_node_or_null("Components/MovementComponent")
@onready var jump_comp: Node = get_node_or_null("Components/JumpComponent")
@onready var camera_comp: Node = get_node_or_null("Components/CameraComponent")
@onready var dance_orbit_comp: Node = get_node_or_null("Components/DanceOrbitComponent")
@onready var animation_comp: Node = get_node_or_null("Components/AnimationComponent")
@onready var crouch_comp: Node = get_node_or_null("Components/CrouchComponent")

var pause_menu_scene = preload("res://UI/PauseMenu.tscn")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	add_to_group("player")

	if visuals:
		visuals.visible = false

	if dance_music:
		dance_music.finished.connect(_on_music_finished)

	call_deferred("_try_place_at_spawn_point")


func _try_place_at_spawn_point() -> void:
	var spawns := get_tree().get_nodes_in_group("player_spawn")
	if spawns.is_empty():
		return
	var spawn := spawns[0] as Node3D
	if spawn == null:
		return
	global_position = spawn.global_position


func _on_music_finished() -> void:
	if dance_music:
		dance_music.play()


func _physics_process(delta: float) -> void:
	if is_dead or is_cursor_visible or is_paused:
		return

	if not is_on_floor():
		velocity += Vector3.DOWN * gravity * delta

	var speed_mult := 1.0
	var crouch_factor := 1.0

	if crouch_comp:
		crouch_comp.update(delta)
		speed_mult = crouch_comp.get_speed_multiplier()
		crouch_factor = crouch_comp.get_crouch_factor()

	if movement_comp:
		velocity = movement_comp.update(delta, is_dancing, speed_mult)
	if jump_comp:
		velocity = jump_comp.update(delta, is_on_floor(), velocity, gravity)

	move_and_slide()

	if animation_comp:
		animation_comp.update(velocity, is_dancing, is_dead)

	if camera_comp:
		camera_comp.update(delta, is_cursor_visible, crouch_factor)

	if dance_orbit_comp:
		dance_orbit_comp.update(delta, is_dancing, is_cursor_visible)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		toggle_pause()
		return

	if is_paused:
		return

	if event is InputEventMouseMotion:
		if camera_comp:
			camera_comp.on_mouse_motion(event, is_cursor_visible)
		if dance_orbit_comp:
			dance_orbit_comp.on_mouse_motion(event, is_dancing, is_cursor_visible)

	if event.is_action_pressed("jump"):
		if jump_comp:
			jump_comp.on_jump_pressed()
	if event.is_action_released("jump"):
		if jump_comp:
			jump_comp.on_jump_released()

	if event.is_action_pressed("crouch"):
		if crouch_comp:
			crouch_comp.set_crouching(true)
	if event.is_action_released("crouch"):
		if crouch_comp:
			crouch_comp.set_crouching(false)

	if event.is_action_pressed("test"):
		if camera_comp:
			if camera_comp.active_camera == camera_comp.death_camera:
				camera_comp.switch_camera(camera_comp.fpv_camera)
				if visuals and not is_dancing:
					visuals.visible = false
			else:
				camera_comp.switch_camera(camera_comp.death_camera)
				if visuals:
					visuals.visible = true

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


func _on_quit_to_menu() -> void:
	get_tree().paused = false
	is_paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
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
		if camera_comp and camera_comp.get("dance_camera") != null:
			camera_comp.switch_camera(camera_comp.dance_camera)
		if animation_comp:
			animation_comp.play_animation("Dance")
		if dance_music:
			dance_music.play()
	else:
		if visuals:
			visuals.visible = false
		if camera_comp and camera_comp.get("fpv_camera") != null:
			camera_comp.switch_camera(camera_comp.fpv_camera)
		if animation_comp:
			animation_comp.play_animation("Idle")
		if dance_orbit_comp:
			dance_orbit_comp.reset()
		if dance_music:
			dance_music.stop()


func die() -> void:
	if is_dead:
		return
	is_dead = true
	is_dancing = false
	if visuals:
		visuals.visible = true
	if camera_comp and camera_comp.get("death_camera") != null:
		camera_comp.switch_camera(camera_comp.death_camera)
	if collision_shape:
		collision_shape.disabled = true
	if animation_comp:
		animation_comp.play_animation("Death")
