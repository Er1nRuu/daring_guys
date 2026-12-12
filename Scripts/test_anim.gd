extends Node3D

@onready var anim_player: AnimationPlayer = $"теркель/AnimationPlayer"
@export var anim_name := "mixamo_com_006"  # Имя анимации

func _ready() -> void:
	if anim_player and anim_player.has_animation(anim_name):
		var anim = anim_player.get_animation(anim_name)
		anim.loop = true  # Включаем зацикливание
		anim_player.play(anim_name)
		print("🔁 Анимация зациклена: ", anim_name)
