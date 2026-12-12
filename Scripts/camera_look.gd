extends Node3D

@export var mouse_sensitivity := 0.002
@export var min_pitch := -85.0   # Максимальный наклон вниз (градусы)
@export var max_pitch := 85.0    # Максимальный наклон вверх (градусы)

# Ссылка на дочернюю камеру для вертикального поворота
@onready var camera := $"." as Camera3D

func _ready() -> void:
	# Захватываем курсор, чтобы он не вылетал за пределы окна
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

# Mouse handling moved to movement.gd to avoid duplicate input processing
func _unhandled_input(event: InputEvent) -> void:
	pass
