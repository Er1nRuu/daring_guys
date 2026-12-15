extends Control

signal exit_confirmed
signal exit_cancelled

@onready var yes_button: Button = $VBoxContainer/HBoxContainer/ExitYes
@onready var no_button: Button = $VBoxContainer/HBoxContainer/ExitNo

func _ready() -> void:
	yes_button.pressed.connect(_on_yes_pressed)
	no_button.pressed.connect(_on_no_pressed)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_no_pressed()
		get_viewport().set_input_as_handled()

func _on_yes_pressed() -> void:
	exit_confirmed.emit()
	queue_free()

func _on_no_pressed() -> void:
	exit_cancelled.emit()
	queue_free()
