extends Control

signal settings_closed
signal settings_applied

@onready var sens_slider: HSlider = find_child("SensSlider", true, false)
@onready var sens_value: Label = find_child("SensValue", true, false)
@onready var vol_slider: HSlider = find_child("VolSlider", true, false)
@onready var vol_value: Label = find_child("VolValue", true, false)
@onready var fov_slider: HSlider = find_child("FOVSlider", true, false)
@onready var fov_value: Label = find_child("FOVValue", true, false)
@onready var back_button: Button = find_child("BackButton", true, false)


func _ready() -> void:
	if not sens_slider or not vol_slider or not fov_slider or not back_button:
		printerr("⚠️ Не все узлы настроек найдены!")
		return
	
	# При открытии — показываем сохранённые значения в ползунках
	sens_slider.value = SettingsManager.sensitivity
	vol_slider.value = SettingsManager.master_volume
	fov_slider.value = SettingsManager.fov

	_update_value_labels()

	# Ползунки только обновляют подписи, ничего не применяют
	sens_slider.value_changed.connect(_on_slider_changed)
	vol_slider.value_changed.connect(_on_slider_changed)
	fov_slider.value_changed.connect(_on_slider_changed)
	back_button.pressed.connect(_on_back_pressed)


func _update_value_labels() -> void:
	if sens_value:
		sens_value.text = "%.0f%%" % (sens_slider.value * 10000)
	if vol_value:
		vol_value.text = "%.0f%%" % (vol_slider.value * 100)
	if fov_value:
		fov_value.text = "%.0f" % fov_slider.value


func _on_slider_changed(_value: float) -> void:
	# Никаких SettingsManager.<...> = ... ; только визуальный отклик
	_update_value_labels()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_back_pressed()
		get_viewport().set_input_as_handled()


func _apply_from_sliders() -> void:
	SettingsManager.sensitivity = sens_slider.value
	SettingsManager.master_volume = vol_slider.value
	SettingsManager.fov = fov_slider.value
	SettingsManager.apply_audio()
	SettingsManager.save_settings()
	if SettingsManager.has_signal("settings_changed"):
		SettingsManager.settings_changed.emit()


func _on_back_pressed() -> void:
	# Применяем при закрытии меню
	_apply_from_sliders()
	settings_applied.emit()
	settings_closed.emit()
	queue_free()
