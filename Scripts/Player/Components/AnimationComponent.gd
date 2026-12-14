extends Node
## Компонент управления анимациями

var anim_idle := "mixamo_com_013"
var anim_walk := "mixamo_com_010"
var anim_run := "mixamo_com_011"
var anim_dance := "mixamo_com_014"
var anim_death := "mixamo_com_012"

var current_animation := ""
var anim_player: AnimationPlayer = null

var _player: CharacterBody3D

func _ready() -> void:
	_player = get_parent().get_parent() as CharacterBody3D
	if _player == null:
		_player = owner as CharacterBody3D
	if _player == null:
		push_error("AnimationComponent: игрок не найден")
		return
	anim_player = _player.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if anim_player == null:
		push_error("AnimationComponent: AnimationPlayer не найден")
		return
	setup_animation_loops()
	if anim_idle != "":
		anim_player.play(anim_idle)
		current_animation = anim_idle

func setup_animation_loops() -> void:
	if not anim_player:
		return
	var loop_animations = [anim_idle, anim_walk, anim_run, anim_dance]
	for anim_name in loop_animations:
		if anim_name != "" and anim_player.has_animation(anim_name):
			var anim = anim_player.get_animation(anim_name)
			anim.loop = true

func update(velocity: Vector3, is_dancing: bool, is_dead: bool) -> void:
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
