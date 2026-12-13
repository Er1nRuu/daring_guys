extends CanvasLayer

signal resume_requested
signal quit_to_menu_requested

@onready var resume_button: Button = $Control/VBoxContainer/ResumeButton
@onready var settings_button: Button = $Control/VBoxContainer/SettingsButton
@onready var quit_button: Button = $Control/VBoxContainer/QuitButton
@onready var buttons_container: VBoxContainer = $Control/VBoxContainer

var settings_scene = preload("res://UI/SettingsMenu.tscn")

func _ready() -> void:
	# Раз игра не останавливается через get_tree().paused, эта строка не критична, 
	# но пусть будет для надежности работы UI.
	process_mode = Node.PROCESS_MODE_ALWAYS
	
	resume_button.pressed.connect(_on_resume_pressed)
	settings_button.pressed.connect(_on_settings_pressed)
	quit_button.pressed.connect(_on_quit_pressed)

# Я УДАЛИЛ ОТСЮДА _unhandled_input!
# Камера (CameraFree.gd) сама ловит ESC и скрывает/показывает это меню.

func _on_resume_pressed() -> void:
	resume_requested.emit()
	# Скрываем меню
	visible = false
	# Возвращаем захват мыши, чтобы камера снова начала крутиться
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
	# Возвращаем мышку в нормальное состояние перед сменой сцены
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	
	# Загружаем сцену главного меню. 
	# ВАЖНО: Проверь путь! Если твое меню в другой папке, измени его.
	get_tree().change_scene_to_file("res://UI/Menu.tscn") 
