extends Control

@onready var play_button: Button = $Main/MainMenu/play_button
@onready var settings_button: Button = $Main/MainMenu/settings_button
@onready var quit_button: Button = $Main/MainMenu/quit_button
@onready var main_menu: VBoxContainer = $Main/MainMenu

var settings_scene = preload("res://UI/SettingsMenu.tscn")
var exit_dialog_scene = preload("res://UI/ExitDialog.tscn")

func _ready() -> void:
	get_tree().paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	
	play_button.pressed.connect(_on_play_pressed)
	settings_button.pressed.connect(_on_settings_pressed)
	quit_button.pressed.connect(_on_quit_pressed)

func _on_play_pressed() -> void:
	get_tree().change_scene_to_file("res://Scenes/TestWorld.tscn")

func _on_settings_pressed() -> void:
	main_menu.visible = false
	var settings = settings_scene.instantiate()
	add_child(settings)
	settings.settings_closed.connect(func(): main_menu.visible = true)

func _on_quit_pressed() -> void:
	var dialog = exit_dialog_scene.instantiate()
	add_child(dialog)
	dialog.exit_confirmed.connect(func(): get_tree().quit())
	dialog.exit_cancelled.connect(func(): dialog.queue_free())
