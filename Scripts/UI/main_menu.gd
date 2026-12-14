extends Control

@onready var buttons_container: VBoxContainer = find_child("VBoxContainer", true, false)
@onready var exit_dialog: Control = find_child("ExitDialog", true, false)

var settings_scene = preload("res://UI/SettingsMenu.tscn")

func _ready() -> void:
	# Безопасно скрываем диалог, если он существует
	if exit_dialog:
		exit_dialog.visible = false
	else:
		print("⚠️ Узел ExitDialog не найден в сцене Menu!")

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if exit_dialog and exit_dialog.visible:
			exit_dialog.visible = false
		else:
			if exit_dialog:
				exit_dialog.visible = true
		get_viewport().set_input_as_handled()

func _on_settings_pressed() -> void:
	buttons_container.visible = false
	var settings = settings_scene.instantiate()
	add_child(settings)
	settings.tree_exited.connect(_on_settings_closed)

func _on_settings_closed() -> void:
	buttons_container.visible = true

func _on_play_pressed() -> void:
	get_tree().change_scene_to_file("res://Scenes/test.tscn")

func _on_quit_pressed() -> void:
	get_tree().quit()

func _on_exit_yes_pressed() -> void:
	get_tree().quit()

func _on_exit_no_pressed() -> void:
	if exit_dialog:
		exit_dialog.visible = false
