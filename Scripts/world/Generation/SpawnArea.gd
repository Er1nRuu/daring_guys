extends Area3D

# Сигнал для менеджера уровня или игрока
signal player_spawned(player_node)

func spawn_player(player_scene: PackedScene) -> CharacterBody3D:
	var player = player_scene.instantiate()
	# Позиционируем игрока точно в Marker3D
	player.global_transform = $SpawnPoint.global_transform
	get_tree().current_scene.add_child(player)
	player_spawned.emit(player)
	return player

# Опционально: если игрок зашел в зону, можно принудительно телепортировать его на точку (для респауна)
func _on_body_entered(body: Node3D):
	if body.is_in_group("player"):
		body.global_transform = $SpawnPoint.global_transform
		# Сброс скорости, чтобы игрока не "выплюнуло"
		if body is CharacterBody3D:
			body.velocity = Vector3.ZERO
