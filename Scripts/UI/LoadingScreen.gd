extends Control

# Экран загрузки: показывает прогресс генерации мира и меняет сцену на карту.

const TARGET_FALLBACK := "res://Scenes/TestWorld.tscn"

@onready var progress: ProgressBar = $Center/VBox/Progress
@onready var status_label: Label = $Center/VBox/StatusLabel
@onready var map_label: Label = $Center/VBox/MapLabel

var _steps: Array[String] = ["Генерация рельефа...", "Посадка леса...", "Постройка бункера...", "Размещение лута...", "Настройка погоды...", "Спавн игрока..."]
var _step_index := 0
var _step_progress := 0.0
var _scene_loaded := false
var _loaded_scene: PackedScene = null


func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().paused = false

	var m := RunData.selected_map()
	map_label.text = "Карта: %s" % str(m.get("name", "?"))
	status_label.text = _steps[0]
	progress.value = 0.0

	var path := str(m.get("scene", TARGET_FALLBACK))
	if not ResourceLoader.exists(path):
		path = TARGET_FALLBACK

	# Асинхронная загрузка ресурса сцены
	var err := ResourceLoader.load_threaded_request(path)
	if err != OK:
		_loaded_scene = load(path)
		_scene_loaded = true


func _process(delta: float) -> void:
	# Прогресс загрузки ресурса
	if not _scene_loaded:
		var status := ResourceLoader.load_threaded_get_status(path_status(), [])
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			_loaded_scene = ResourceLoader.load_threaded_get(path_status())
			_scene_loaded = true
		elif status == ResourceLoader.THREAD_LOAD_FAILED:
			_loaded_scene = load(path_status())
			_scene_loaded = true

	# Имитация шагов генерации (реальная генерация происходит в WorldGenerator._ready)
	_step_progress += delta * 1.4
	if _step_progress >= 1.0 and _step_index < _steps.size() - 1:
		_step_progress = 0.0
		_step_index += 1
		status_label.text = _steps[_step_index]

	var total := float(_step_index + minf(_step_progress, 1.0)) / float(_steps.size())
	progress.value = total * 100.0

	# Переход только когда сцена реально загружена и прогресс дошёл
	if _scene_loaded and total >= 1.0:
		set_process(false)
		progress.value = 100.0
		status_label.text = "Готово!"
		await get_tree().create_timer(0.35).timeout
		get_tree().change_scene_to_packed(_loaded_scene)


func path_status() -> String:
	var m := RunData.selected_map()
	var path := str(m.get("scene", TARGET_FALLBACK))
	if not ResourceLoader.exists(path):
		path = TARGET_FALLBACK
	return path
