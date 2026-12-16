extends Control

@onready var main_menu: VBoxContainer = $Main/MainMenu
@onready var play_button: Button = $Main/MainMenu/play_button
@onready var settings_button: Button = $Main/MainMenu/settings_button
@onready var quit_button: Button = $Main/MainMenu/quit_button

var settings_scene = preload("res://UI/SettingsMenu.tscn")
var exit_dialog_scene = preload("res://UI/ExitDialog.tscn")

func _ready() -> void:
	# Сбрасываем возможную паузу и возвращаем курсор
	get_tree().paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	main_menu.visible = true
	
	play_button.pressed.connect(_on_play_pressed)
	settings_button.pressed.connect(_on_settings_pressed)
	quit_button.pressed.connect(_on_quit_pressed)

func _on_play_pressed() -> void:
	get_tree().change_scene_to_file("res://Scenes/test.tscn")

func _on_settings_pressed() -> void:
	main_menu.visible = false
	var settings = settings_scene.instantiate()
	add_child(settings)
	settings.settings_closed.connect(_on_settings_closed)
	settings.settings_applied.connect(_on_settings_applied)

func _on_settings_closed() -> void:
	main_menu.visible = true

func _on_settings_applied() -> void:
	print("Настройки применены в главном меню")

func _on_quit_pressed() -> void:
	var dialog = exit_dialog_scene.instantiate()
	add_child(dialog)
	dialog.exit_confirmed.connect(_on_exit_confirmed)
	dialog.exit_cancelled.connect(_on_exit_cancelled.bind(dialog)) # передаем ссылку на диалог

func _on_exit_confirmed() -> void:
	get_tree().quit()

func _on_exit_cancelled(dialog: Node) -> void:
	if is_instance_valid(dialog):
		dialog.queue_free()

func _on_test_pressed() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	get_tree().change_scene_to_file("res://Scenes/TestWorld.tscn")
