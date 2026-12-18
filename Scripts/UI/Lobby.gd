extends Control

# Лобби: выбор карты, погоды и лимита времени, затем запуск сцены загрузки.

const LOADING_SCENE := "res://Scenes/Loading.tscn"

@onready var map_list: ItemList = $Main/HBox/LeftPanel/VBox/MapList
@onready var map_title: Label = $Main/HBox/RightPanel/VBox/MapTitle
@onready var map_desc: Label = $Main/HBox/RightPanel/VBox/MapDesc
@onready var map_stats: Label = $Main/HBox/RightPanel/VBox/MapStats
@onready var weather_option: OptionButton = $Main/HBox/RightPanel/VBox/WeatherRow/WeatherOption
@onready var time_check: CheckBox = $Main/HBox/RightPanel/VBox/TimeRow/TimeCheck
@onready var time_spin: SpinBox = $Main/HBox/RightPanel/VBox/TimeRow/TimeSpin
@onready var start_button: Button = $Main/HBox/RightPanel/VBox/StartButton
@onready var back_button: Button = $Main/HBox/RightPanel/VBox/BackButton


func _ready() -> void:
	get_tree().paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	_fill_maps()
	_fill_weather()

	map_list.item_selected.connect(_on_map_selected)
	weather_option.item_selected.connect(_on_weather_selected)
	time_check.toggled.connect(_on_time_toggled)
	start_button.pressed.connect(_on_start_pressed)
	back_button.pressed.connect(_on_back_pressed)

	if map_list.item_count > 0:
		map_list.select(0)
		_show_map(0)


func _fill_maps() -> void:
	map_list.clear()
	for m in GameCatalog.maps:
		map_list.add_item(str(m.get("name", "?")))


# OptionButton.add_item принимает только int-id, поэтому id погоды (строка)
# храним в параллельном массиве _weather_ids по индексу пункта.
var _weather_ids: Array[String] = []

func _fill_weather() -> void:
	weather_option.clear()
	_weather_ids.clear()
	_weather_ids.append("random")
	weather_option.add_item("Случайная")
	for id in GameCatalog.weather_names():
		var p: Dictionary = GameCatalog.weather_profiles[id]
		_weather_ids.append(id)
		weather_option.add_item(str(p.get("name", id)))
	weather_option.select(0)


func _on_map_selected(index: int) -> void:
	_show_map(index)


func _show_map(index: int) -> void:
	if index < 0 or index >= GameCatalog.maps.size():
		return
	var m: Dictionary = GameCatalog.maps[index]
	RunData.selected_map_id = str(m.get("id", ""))
	map_title.text = str(m.get("name", "?"))
	map_desc.text = str(m.get("description", ""))

	var limit := float(m.get("time_limit_sec", 600.0))
	var mins := int(limit) / 60
	var secs := int(limit) % 60
	map_stats.text = "Биом: %s   |   Рекомендованное время: %d:%02d" % [m.get("biome", "?"), mins, secs]
	time_spin.value = limit


func _on_weather_selected(index: int) -> void:
	RunData.weather = _weather_ids[index] if index >= 0 and index < _weather_ids.size() else "random"


func _on_time_toggled(on: bool) -> void:
	RunData.time_limit_enabled = on
	time_spin.editable = on
	if on:
		_on_map_selected(map_list.get_selected_items()[0] if not map_list.get_selected_items().is_empty() else 0)


func _on_start_pressed() -> void:
	RunData.time_limit_sec = time_spin.value if time_check.button_pressed else 0.0
	get_tree().change_scene_to_file(LOADING_SCENE)


func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://Scenes/MainMenu.tscn")
