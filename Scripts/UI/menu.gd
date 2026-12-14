extends Control

@onready var main_menu: VBoxContainer = $Main/MainMenu

@onready var play_button: Button = $Main/MainMenu/play_button
@onready var settings_button: Button = $Main/MainMenu/settings_button
@onready var quit_button: Button = $Main/MainMenu/quit_button

var settings_scene = preload("res://UI/SettingsMenu.tscn")
var exit_dialog_scene = preload("res://UI/ExitDialog.tscn")

func _ready() -> void:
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
	settings.settings_applied.connect(_on_settings_applied)  # ← ПОДКЛЮЧАЕМСЯ

func _on_settings_closed() -> void:
	main_menu.visible = true

func _on_settings_applied() -> void:
	print("✅ Настройки применены в главном меню")
	# Здесь можно добавить применение настроек к UI меню, если нужно

func _on_quit_pressed() -> void:
	var dialog = exit_dialog_scene.instantiate()
	add_child(dialog)
	dialog.exit_confirmed.connect(_on_exit_confirmed)
	dialog.exit_cancelled.connect(_on_exit_cancelled)

func _on_exit_confirmed() -> void:
	get_tree().quit()

func _on_exit_cancelled() -> void:
	pass


func _on_test_pressed() -> void:
		# Возвращаем захват мыши для игры
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	
	# Загружаем сцену с тестовой генерацией
	# Если твоя тестовая сцена называется иначе, поменяй путь здесь:
	get_tree().change_scene_to_file("res://Scenes/LocationTest.tscn")
