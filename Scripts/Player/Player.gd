extends CharacterBody3D

@export var gravity := 12

@export_group("Ladder")
@export var climb_speed: float = 2.6
@export var climb_snap_speed: float = 4.0
@export var ladder_use_distance: float = 0.85

var is_paused := false
var is_dancing := false
var is_dead := false
var is_cursor_visible := false

var _death_sequence_started := false
var _is_climbing := false
var _climb_zone: Node3D = null

@onready var collision_shape: CollisionShape3D = get_node_or_null("CollisionShape3D") as CollisionShape3D
@onready var visuals: Node3D = get_node_or_null("теркель")
@onready var dance_music: AudioStreamPlayer3D = find_child("DanceMusic", true, false) as AudioStreamPlayer3D
@onready var dance_music1: AudioStreamPlayer3D = find_child("DanceMusic2", true, false) as AudioStreamPlayer3D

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

	_setup_independent_loop(dance_music)
	_setup_independent_loop(dance_music1)

	call_deferred("_try_place_at_spawn_point")


func _setup_independent_loop(ap: AudioStreamPlayer3D) -> void:
	if ap == null:
		return
	ap.max_polyphony = 1
	ap.autoplay = false
	ap.stop()
	if ap.stream == null:
		return
	var s: AudioStream = ap.stream.duplicate()
	if s is AudioStreamWAV:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		if s.loop_end <= 0:
			s.loop_end = int(s.get_length() * s.mix_rate)
	elif s is AudioStreamOggVorbis:
		s.loop = true
	elif s is AudioStreamMP3:
		s.loop = true
	else:
		if s.get("loop") != null:
			s.set("loop", true)
	ap.stream = s


func _try_place_at_spawn_point() -> void:
	var spawns := get_tree().get_nodes_in_group("player_spawn")
	if spawns.is_empty():
		return
	var spawn := spawns[0] as Node3D
	if spawn == null:
		return
	global_position = spawn.global_position


func _physics_process(delta: float) -> void:
	if is_dead or is_cursor_visible or is_paused:
		return

	# --- Лестница ---
	var ladder := _get_nearest_ladder_zone()
	if _is_climbing:
		_update_climbing(delta, ladder)
		return
	if ladder != null and _can_start_climb(ladder):
		_start_climbing(ladder)
		_update_climbing(delta, ladder)
		return

	# --- Обычное движение ---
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


# =========================================================
# ЛЕСТНИЦА
# =========================================================

func _get_nearest_ladder_zone() -> Node3D:
	var best: Node3D = null
	var best_d := INF
	for n in get_tree().get_nodes_in_group("ladder_zone"):
		if n is Node3D:
			var anchor_xz: Vector2 = n.get_meta("anchor_xz", Vector2(n.global_position.x, n.global_position.z))
			var top_y: float = n.get_meta("top_y", n.global_position.y + 2.0)
			var bottom_y: float = n.get_meta("bottom_y", n.global_position.y - 2.0)
			if global_position.y < bottom_y - 0.8 or global_position.y > top_y + 0.6:
				continue
			var dxz := Vector2(global_position.x, global_position.z).distance_to(anchor_xz)
			if dxz <= ladder_use_distance and dxz < best_d:
				best_d = dxz
				best = n
	return best


func _can_start_climb(zone: Node3D) -> bool:
	var up := Input.is_action_pressed("move_forward") or Input.is_action_pressed("jump")
	var down := Input.is_action_pressed("move_backward") or Input.is_action_pressed("crouch")
	if not up and not down:
		return false

	var anchor_xz: Vector2 = zone.get_meta("anchor_xz", Vector2(zone.global_position.x, zone.global_position.z))
	var top_y: float = zone.get_meta("top_y", zone.global_position.y + 2.0)
	var bottom_y: float = zone.get_meta("bottom_y", zone.global_position.y - 2.0)

	var dxz := Vector2(global_position.x, global_position.z).distance_to(anchor_xz)
	if dxz > ladder_use_distance:
		return false

	if global_position.y > top_y + 0.4 or global_position.y < bottom_y - 0.8:
		return false

	# Не начинать карабкаться вверх, если уже на верху (на площадке)
	if up and not down and global_position.y >= top_y - 0.15:
		return false
	# Не начинать вниз, если уже внизу
	if down and not up and global_position.y <= bottom_y + 0.15:
		return false

	return true


func _start_climbing(zone: Node3D) -> void:
	_is_climbing = true
	_climb_zone = zone
	velocity = Vector3.ZERO


func _stop_climbing() -> void:
	_is_climbing = false
	_climb_zone = null


func _update_climbing(delta: float, zone: Node3D) -> void:
	if zone == null:
		_stop_climbing()
		return

	var anchor_xz: Vector2 = zone.get_meta("anchor_xz", Vector2(zone.global_position.x, zone.global_position.z))
	var top_y: float = zone.get_meta("top_y", zone.global_position.y + 2.0)
	var bottom_y: float = zone.get_meta("bottom_y", zone.global_position.y - 2.0)
	var exit_world: Vector3 = zone.get_meta("top_exit_world", zone.global_position)

	var up := Input.is_action_pressed("move_forward") or Input.is_action_pressed("jump")
	var down := Input.is_action_pressed("move_backward") or Input.is_action_pressed("crouch")
	var vertical := 0.0
	if up:
		vertical += 1.0
	if down:
		vertical -= 1.0

	# Подтягиваем XZ к линии лестницы
	global_position.x = move_toward(global_position.x, anchor_xz.x, delta * climb_snap_speed)
	global_position.z = move_toward(global_position.z, anchor_xz.y, delta * climb_snap_speed)

	velocity = Vector3(0.0, vertical * climb_speed, 0.0)
	move_and_slide()

	if animation_comp:
		animation_comp.update(velocity, false, is_dead)
	if camera_comp:
		camera_comp.update(delta, is_cursor_visible, 1.0)
	if dance_orbit_comp:
		dance_orbit_comp.update(delta, false, is_cursor_visible)

	# Выход наверх — на площадку
	if vertical > 0.0 and global_position.y >= top_y:
		_stop_climbing()
		global_position = exit_world
		velocity = Vector3.ZERO
		return

	# Выход внизу — слезаем на пол бункера
	if vertical <= 0.0 and global_position.y <= bottom_y:
		_stop_climbing()
		velocity = Vector3.ZERO
		return

	# Если ничего не нажимает и стоит на полу — слезаем
	if vertical == 0.0 and is_on_floor():
		_stop_climbing()
		return


# =========================================================
# ВВОД
# =========================================================

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_K:
			if not is_dead:
				print("[TEST] K: вызов die()")
				die()
			get_viewport().set_input_as_handled()
			return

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
		if not _is_climbing and jump_comp:
			jump_comp.on_jump_pressed()
	if event.is_action_released("jump"):
		if not _is_climbing and jump_comp:
			jump_comp.on_jump_released()

	if event.is_action_pressed("crouch"):
		if not _is_climbing and crouch_comp:
			crouch_comp.set_crouching(true)
	if event.is_action_released("crouch"):
		if not _is_climbing and crouch_comp:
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
	if is_dead or is_cursor_visible or _is_climbing:
		return
	is_dancing = !is_dancing

	if is_dancing:
		if visuals:
			visuals.visible = true
		if camera_comp and camera_comp.get("dance_camera") != null:
			camera_comp.switch_camera(camera_comp.dance_camera)
		if animation_comp:
			animation_comp.play_animation("Dance")
		if dance_music and not dance_music.playing:
			dance_music.play()
		if dance_music1 and not dance_music1.playing:
			dance_music1.play()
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
		if dance_music1:
			dance_music1.stop()


func die() -> void:
	if is_dead:
		return
	is_dead = true
	is_dancing = false
	_is_climbing = false
	_climb_zone = null

	if dance_music:
		dance_music.stop()
	if dance_music1:
		dance_music1.stop()

	if _death_sequence_started:
		return
	_death_sequence_started = true

	var skull := DeathSkullEffect.new()
	var root := get_tree().current_scene
	if root == null:
		root = self
	root.add_child(skull)
	skull.play_death_sequence()

	await skull.finished

	if visuals:
		visuals.visible = true
	if camera_comp and camera_comp.get("death_camera") != null:
		camera_comp.switch_camera(camera_comp.death_camera)
	if collision_shape:
		collision_shape.disabled = true
	if animation_comp:
		animation_comp.play_animation("Death")

	skull.queue_free()
