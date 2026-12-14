extends CanvasLayer

signal resume_requested
signal quit_to_menu_requested

@onready var resume_button: Button = $Control/VBoxContainer/ResumeButton
@onready var settings_button: Button = $Control/VBoxContainer/SettingsButton
@onready var quit_button: Button = $Control/VBoxContainer/QuitButton
@onready var buttons_container: VBoxContainer = $Control/VBoxContainer

var settings_scene = preload("res://UI/SettingsMenu.tscn")

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	resume_button.pressed.connect(_on_resume_pressed)
	settings_button.pressed.connect(_on_settings_pressed)
	quit_button.pressed.connect(_on_quit_pressed)

func _on_resume_pressed() -> void:
	resume_requested.emit()
	visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _on_settings_pressed() -> void:
	buttons_container.visible = false
	var settings = settings_scene.instantiate()
	$Control.add_child(settings)
	settings.settings_closed.connect(_on_settings_closed)
	settings.settings_applied.connect(_on_settings_applied)

func _on_settings_closed() -> void:
	buttons_container.visible = true

func _on_settings_applied() -> void:
	print("Настройки применены в меню паузы")

func _on_quit_pressed() -> void:
	# Только сигнал! Сцена меняется в Player.gd (_on_quit_to_menu)
	quit_to_menu_requested.emit()
