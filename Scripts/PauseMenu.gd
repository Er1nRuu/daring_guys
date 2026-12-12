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

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_resume_pressed()
		get_viewport().set_input_as_handled()

func _on_resume_pressed() -> void:
	resume_requested.emit()

func _on_settings_pressed() -> void:
	buttons_container.visible = false
	var settings = settings_scene.instantiate()
	$Control.add_child(settings)
	settings.settings_closed.connect(_on_settings_closed)
	settings.settings_applied.connect(_on_settings_applied)  # ← ПОДКЛЮЧАЕМСЯ

func _on_settings_closed() -> void:
	buttons_container.visible = true

func _on_settings_applied() -> void:
	print("✅ Настройки применены в меню паузы")
	# Настройки уже сохранены в SettingsManager, player применит их при снятии паузы

func _on_quit_pressed() -> void:
	quit_to_menu_requested.emit()
